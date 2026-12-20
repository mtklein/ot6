#!/usr/bin/env python3
"""live.py -- watch a headless run while it happens.  No video anywhere:
the harness's own stdout stream is the broadcast.

    tools/tests/run.sh tools/tests/<x>.lua &               # the run
    python3 tools/stream/live.py                           # the viewer

Follows the newest (or the named) run workspace under build/test-runs/ by
tailing its growing run.log:

  [ot6shot] <f> <b64>   the live screenshot stream (every 128 frames by
                        default; on in EVERY run.sh run -- no off switch)
  [b64:<tag>] <chunk>   milestone screenshot blobs, shown as frames too
  [ot6pad] <f> <pad>    the live frame counter and held buttons
  [ot6note] <f> <text>  the driver's notes
  [ot6] <text>          every other log line, shown as notes too

Serves one page on --port (default 8611), to this machine only unless
--bind 0.0.0.0 (then a phone on the same Wi-Fi opens http://px13:8611/).  Latency is Mesen's stdout block
buffering: bursts every second or so.

More machines: `--peer air.local` (repeatable; `host:path` when the repo is
not at ~/ot6 there) adds that machine's workers, load and route progress to
the same pages.  The viewer runs `ssh <host> python3 - --emit` with this very
file on stdin: the far side scans its own run logs with the code below and
prints one JSON snapshot a second, and exits when the connection drops.
Nothing is installed or left running there and no port is opened.  The local
machine goes through the same snapshot path, minus the ssh.

Throughput and placement.  Each machine's line shows its emulated frames per
second, summed over its active emulators across the last 30 s.  Placement is
fixed, not learned: each machine's room is its emulator slots (run.sh's hard
ceiling, ~/.config/ot6/emulator-slots; tools/tests/lib/emu_slot.py) less the
emulators it runs now and live claims, filled px13 first, then the Air, then
the Pro (tools/stream/placement.py).  That is placement.json, the hollow dots
on the page (one per emulator of room), and:

    python3 tools/stream/live.py --place 8     # where the next 8 should go
    python3 tools/stream/live.py --place 8 --claim wt/foo   # and hold them
"""
import argparse
import base64
import collections
import glob
import hashlib
import json
import os
import re
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import importlib.machinery
import importlib.util
import runpy
import threading
import time
import zlib
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

# OT6_ROOT is set by the --emit transport, where this file arrives on stdin
# and has no path of its own.
ROOT = os.path.abspath(os.environ.get("OT6_ROOT") or os.path.dirname(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
# Emitters load the same observation code as the local admission gate.
# Older peer checkouts fail closed until their tools are updated.
try:
    _power_spec = importlib.util.spec_from_file_location(
        "power_source", os.path.join(ROOT, "tools/tests/lib/power_source.py"))
    _power = importlib.util.module_from_spec(_power_spec)
    _power_spec.loader.exec_module(_power)
except (OSError, ImportError):
    _power = None
# tools/status's checks, shared with the health banner: each emitter adds its
# machine's local_facts() to its snapshots, and the viewer judges them with
# judge_machine() and runs infra_checks() every INFRA_SEC.  A peer checkout
# without tools/status sends no facts; it is then judged on up/down and
# power alone.
try:
    _status_loader = importlib.machinery.SourceFileLoader(
        "ot6status", os.path.join(ROOT, "tools/status"))
    _status = importlib.util.module_from_spec(
        importlib.util.spec_from_loader("ot6status", _status_loader))
    _status_loader.exec_module(_status)
except Exception:
    _status = None
FACTS_SEC = 30      # how often an emitter re-reads its machine's facts
INFRA_SEC = 600     # how often the viewer checks GitHub auth and releases
ACTIVE_SEC = 300    # how often it re-reads active issues and the weekly quota
ACTIVE_LABEL = "active"   # an open issue with this label has an agent on it
HOST = socket.gethostname().split(".")[0].lower()   # this machine's label

# Runs happen in every git worktree of this repo (agents and the release
# qualification each get their own), not only under ROOT, and in plain clones
# parked where agent worktrees live (.claude/worktrees/ of the main tree) or
# anywhere a running worker's command line points (<clone>/build/test-runs/).
# The worker grid, the progress view and the newest-workspace picker all look
# through the same list, refreshed every 5s, so the owner sees what is
# actually running.  "main" is the main tree: its workers carry no tag.
_TREES = {"ts": 0.0, "roots": [ROOT], "branch": {}, "main": ROOT}


RUNNING_TREE = re.compile(r"(/\S+?)/build/test-runs/[^/\s]+/")


def _refresh_trees():
    roots, branch, main = [], {}, None
    try:
        out = subprocess.run(["git", "-C", ROOT, "worktree", "list",
                              "--porcelain"], capture_output=True,
                             text=True, timeout=5).stdout
        cur = None
        for line in out.splitlines():
            if line.startswith("worktree "):
                cur = line[len("worktree "):].strip()
                main = main or cur
                if cur and cur not in roots and os.path.isdir(cur):
                    roots.append(cur)
            elif line.startswith("branch ") and cur:
                branch[cur] = line[len("branch "):].replace("refs/heads/", "", 1)
            elif line == "detached" and cur:
                branch[cur] = "(detached)"
    except Exception:
        pass
    main = main or ROOT
    if ROOT not in roots:
        roots.insert(0, ROOT)
    extra = set(glob.glob(os.path.join(main, ".claude/worktrees/*")))
    running = set()
    try:   # clones anywhere else, found through their running workers' argv
        ps = subprocess.run(["ps", "-Ao", "command"], capture_output=True,
                            text=True, timeout=5).stdout
        running = set(RUNNING_TREE.findall(ps))
    except Exception:
        pass
    for d in sorted(extra | running):
        # a tree with a running worker counts without a .git: a comparison of
        # releases plays an exported copy (2026-12-08)
        if d in roots or not (d in running and os.path.isdir(d)
                              or os.path.exists(os.path.join(d, ".git"))):
            continue
        roots.append(d)   # a plain clone or an export: not in the worktree list
        try:
            branch[d] = subprocess.run(
                ["git", "-C", d, "branch", "--show-current"],
                capture_output=True, text=True, timeout=5).stdout.strip() or "?"
        except Exception:
            branch[d] = "?"
    _TREES.update(roots=roots, branch=branch, main=main, ts=time.time())


def worktree_roots():
    if time.time() - _TREES["ts"] > 5:
        _refresh_trees()
    return _TREES["roots"]


def run_logs():
    """Every build/test-runs/<ws>/run.log across the worktrees."""
    logs = []
    for r in worktree_roots():
        logs += glob.glob(os.path.join(r, "build/test-runs/*/run.log"))
    return logs


def log_tree(log):
    """(tag, branch) of the tree a run log lives in; tag is a short label
    for the worktree ("" for the main tree)."""
    best = ""
    for r in worktree_roots():
        if log.startswith(r + os.sep) and len(r) > len(best):
            best = r      # the longest match: agent trees live under the main one
    tag = "" if best in ("", _TREES["main"]) else os.path.basename(best)
    return tag, _TREES["branch"].get(best, "?")



# The default landing: a worker grid of EVERY active run worker,
# one tile per live workspace, growing/shrinking as workers start and finish.
# Data comes from grid.json (Board.write); each tile's screenshot is a cached
# PNG under build/live/grid/.  At the top, the week's quota and the active
# issues by milestone (Board._active_loop).  Above the tiles, one line per machine: up or
# unreachable, load, active and frozen counts, and which branch/worktree each
# of its workers belongs to.  A tile click opens the single-worker detail
# (live1.html) for that worker.
GRID_PAGE = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>OT6 workers</title>
<body style="margin:0;background:#111;color:#cdc;font:13px ui-monospace,monospace">
<div style="display:flex;justify-content:space-between;gap:10px;padding:10px 14px">
<span id=quota style="color:#8a8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis"></span>
<a href="progress.html" style="color:#8ac;white-space:nowrap;flex-shrink:0">route &rarr;</a></div>
<div id=active style="padding:0 14px 8px;line-height:1.5"></div>
<div id=machines style="padding:0 14px 10px;line-height:1.6"></div>
<div id=grid style="display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:10px;padding:0 14px 18px"></div>
<div id=starting style="color:#575;padding:0 14px 14px;font-size:11px;line-height:1.7"></div>
<div id=empty style="color:#575;padding:2px 14px">waiting for workers…</div>
<script>
const $=id=>document.getElementById(id);
const nf=n=>(n==null?'\\u2014':Number(n).toLocaleString());
const esc=t=>String(t==null?'':t).replace(/[&<>]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;'}[c]));
async function tick(){ try{
  const j = await (await fetch('grid.json?'+Date.now())).json();
  const all = j.workers||[]; const grid=$('grid');
  grid.style.setProperty('--top', grid.getBoundingClientRect().top+scrollY+'px');
  // A worker that has not emitted a screenshot yet has nothing to show, and a
  // black tile reading "frame —" is worse than nothing: at 32 workers the
  // handful that ARE playing get lost in a wall of them.  Those are listed by
  // name underneath instead, and promote themselves into the grid the moment
  // they have a frame.
  const ws = all.filter(w=>w.shot);
  const starting = all.filter(w=>!w.shot);
  $('empty').style.display = all.length ? 'none' : 'block';
  // Live processes whose first screenshot has not landed yet.  There is no
  // second case any more: OT6_LIVE is gone and every run broadcasts, so a
  // worker without a picture is booting rather than mute, and it promotes
  // itself into the grid as soon as it has a frame.  Its latest log line is
  // shown meanwhile, since that is all it has.
  let html = '';
  if(starting.length) html += '<div>' + starting.length
    + ' booting, no frame yet</div>';
  starting.forEach(w=>{ html += '<div style="margin-top:3px">'
    + '<span style="color:#7a7">' + esc(w.machine) + ' \u00b7 ' + esc(w.name) + '</span>'
    + (w.frame!=null ? ' · frame '+nf(w.frame) : '')
    + (w.last ? '<div style="color:#687;padding-left:14px;white-space:nowrap;'
      + 'overflow:hidden;text-overflow:ellipsis">' + esc(w.last) + '</div>' : '')
    + '</div>'; });
  $('starting').innerHTML = html;
  const hm=t=>new Date(t*1000).toLocaleTimeString([], {hour:'2-digit',minute:'2-digit'});
  // Active work, from GitHub (open issues labelled "active", re-read every
  // few minutes): each milestone, and under it its issues, all linked.
  const ago=t=>{ const s=Date.now()/1000-t; return s<90?Math.round(s)+'s'
    : s<5400?Math.round(s/60)+'m' : s<172800?Math.round(s/3600)+'h'
    : Math.round(s/86400)+'d'; };
  const lk=(u,t,c)=>u ? '<a href="'+esc(u)+'" style="color:'+c
    + ';text-decoration:none">'+t+'</a>' : t;
  const one='white-space:nowrap;overflow:hidden;text-overflow:ellipsis';
  const A = j.active||{};
  $('active').innerHTML = (A.milestones||[]).map(m=>
      '<div style="'+one+'">'+lk(m.url,'<b>'+esc(m.title)+'</b>','#cdc')+'</div>'
      + m.issues.map(i=>'<div style="'+one+';padding-left:14px">'
        + lk(i.url,'<span style="color:#8ac">#'+i.n+'</span> '+esc(i.title),'#9a9')
        + '</div>').join('')).join('')
    + (A.err ? '<div style="color:#d9a24b;'+one+'">issues: '+esc(A.err)
      + (A.ts?' (as of '+ago(A.ts)+' ago)':'')+'</div>' : '');
  // Weekly usage, all models, as Claude Code's /usage reports it.
  const Q = j.quota||{};
  if(Q.percent!=null){
    const p=Math.max(0,Math.min(100,Q.percent)), n=8, f=Math.round(p*n/100);
    // to the minute: the endpoint says 22:59:59.5 as often as 23:00:00
    const r = new Date(Math.round(Date.parse(Q.resets_at)/60000)*60000);
    // Colored by pace, not by level: at this week's rate so far, when would
    // the quota run out, against the reset?  Blue: it won't (under 90% used
    // at the reset); green: about on pace (out within half a day of it);
    // yellow: out a day or two early; red: faster than that.
    const day=864e5, left=r-Date.now(), gone=7*day-left;
    const ahead = p>0 && gone>0 ? (left - gone*(100-p)/p)/day : -Infinity;
    const atReset = gone>0 ? p*7*day/gone : 0;
    const col = atReset<90 ? '#6aa8e0' : ahead<=0.5 ? '#8c8'
              : ahead<=2 ? '#e0c040' : '#e06060';
    $('quota').title = isFinite(ahead) ? (atReset<100
      ? 'on this pace, '+Math.round(atReset)+'% used by the reset'
      : 'on this pace, out '+ahead.toFixed(1)+' day(s) before the reset') : '';
    $('quota').innerHTML = 'week <span style="color:'+col+'">'
      + '\u2588'.repeat(f)+'</span><span style="color:#354">'
      + '\u2588'.repeat(n-f)+'</span> <span style="color:'+col+'">'+p+'%</span>'
      + ' to '+r.toLocaleDateString([], {weekday:'short'})+' '
      + r.toLocaleTimeString([], r.getMinutes() ? {hour:'numeric',
        minute:'2-digit'} : {hour:'numeric'}).replace(' ','').toLowerCase()
      + (Date.now()/1000-Q.ts>900 || Q.err ? ' <span style="color:#d9a24b">('
        + ago(Q.ts)+' old)</span>' : '');
  } else $('quota').innerHTML = Q.err ? '<span style="color:#d9a24b">quota: '
    + esc(Q.err).slice(0,60)+'</span>' : '';
  // One line per machine, in columns: name, frames/s right-justified to
  // four digits, then a filled dot per emulator running (red if frozen)
  // and a hollow dot per one more it has room for, trailing off the right.
  const ms = j.machines||[];
  const w = Math.max(0, ...ms.map(m=>m.name.length)) + 1;
  $('machines').innerHTML = ms.map(m=>{
    const nm = '<b>'+esc(m.name.padEnd(w))+'</b>';
    if(!m.up && m.away) return '<div style="white-space:pre">'+nm
      + '<span style="color:#687">away</span></div>';
    if(!m.up) return '<div style="white-space:pre">'+nm+'<span style="color:#d9a24b">'
      + (m.err==='connecting' ? 'connecting…' : 'offline since '+hm(m.down_since))
      + '</span></div>';
    const fps = String(Math.min(9999, Math.round(m.fps||0))).padStart(4);
    const ok = Math.max(0, m.active - m.frozen);
    const dots = '<span style="color:#e06060">'+'●'.repeat(m.frozen)+'</span>'
      + '<span style="color:#8c8">'+'●'.repeat(ok)+'</span>'
      + '<span style="color:#465">'+'○'.repeat(m.room||0)+'</span>';
    return '<div style="white-space:pre;overflow:hidden">'+nm
      + '<span style="color:#687">'+fps+' fps  </span>'
      + '<span style="letter-spacing:1px">'+dots+'</span>'
      + (m.blocked ? ' <span style="color:#d9a24b">'+esc(m.blocked)+'</span>' : '')
      + '</div>'; }).join('');
  const seen = new Set();
  ws.forEach(w=>{
    seen.add(w.id);
    let t = document.getElementById('t-'+w.id);
    if(!t){
      t = document.createElement('a');
      t.id = 't-'+w.id;
      t.href = 'live1.html?w='+encodeURIComponent(w.id);
      // no wider than lets its whole screen fit under the header (8:7,
      // plus the two caption lines): a lone tile otherwise spans the page
      // and runs off the bottom in landscape
      t.style.cssText = 'position:relative;display:block;text-decoration:none;'
        + 'color:inherit;border:2px solid #2a322c;border-radius:6px;'
        + 'overflow:hidden;background:#181c19;width:100%;justify-self:center;'
        + 'max-width:max(220px,calc((100vh - var(--top,0px) - 64px)*8/7))';
      t.innerHTML = '<img style="width:100%;display:block;'
        + 'image-rendering:pixelated;aspect-ratio:8/7;background:#000">'
        + '<span class=badge style="position:absolute;top:5px;right:5px;'
        + 'font-size:10px;font-weight:bold;padding:1px 5px;border-radius:3px"></span>'
        + '<span class=mc style="position:absolute;top:5px;left:5px;'
        + 'font-size:10px;padding:1px 5px;border-radius:3px;'
        + 'background:#000a;color:#cdc"></span>'
        + '<div style="padding:5px 7px">'
        + '<div class=nm style="white-space:nowrap;overflow:hidden;'
        + 'text-overflow:ellipsis"></div>'
        + '<div class=fr style="color:#8a8;font-size:11px"></div></div>';
      grid.appendChild(t);
    }
    const img = t.querySelector('img');
    // a load that fails clears the mark, so the next tick asks again
    if(!img.onerror) img.onerror = ()=>img.removeAttribute('data-s');
    if(w.shot && img.getAttribute('data-s')!==w.shot){
      img.setAttribute('data-s', w.shot); img.src = w.shot; }
    t.querySelector('.nm').textContent = w.name;
    t.querySelector('.mc').textContent = w.machine;
    t.querySelector('.fr').textContent = 'frame '+nf(w.frame);
    const badge = t.querySelector('.badge');
    // a frozen worker gets a red rim and badge; every other a plain rim
    if(w.stuck){ t.style.borderColor='#d24b4b';
      badge.textContent='\\u26A0 FROZEN'; badge.style.background='#d24b4b';
      badge.style.color='#fff'; }
    else { t.style.borderColor='#2a322c'; badge.textContent=''; }
  });
  // reflow: drop tiles whose worker vanished
  [...grid.children].forEach(t=>{ if(!seen.has(t.id.slice(2))) t.remove(); });
}catch(e){ $('empty').textContent='waiting for run…';
  $('empty').style.display='block'; } }
tick(); setInterval(tick, 1000);
</script>"""

# The single-worker DETAIL view (was index.html; now live1.html).  With no
# query it follows the server-tailed workspace (the classic big screenshot +
# live notes, sourced from status.json).  With ?w=<id> it "follows by name":
# any grid worker's big screenshot, frame, stuck flag and latest notes,
# sourced from grid.json.
DETAIL_PAGE = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>OT6 live</title>
<body style="margin:0;background:#111;color:#cdc;display:grid;place-items:center;min-height:100vh;font:14px ui-monospace,monospace">
<div style="text-align:center;padding:12px">
<div style="font-size:16px;padding-bottom:6px"><span id=who style="color:#cdc"></span></div>
<img id=f src="latest.png" style="image-rendering:pixelated;display:block;margin:0 auto;width:min(768px,95vw,calc((100vh - 120px)*8/7));outline:none">
<div style="padding:8px 0;font-size:18px"><span id=frame>-</span> <span id=pad style="color:#8ac"></span></div>
<div id=notes style="text-align:left;max-width:min(768px,95vw);margin:0 auto;color:#9a9;white-space:pre-wrap;word-break:break-all"></div>
<div id=s style="color:#575;padding-top:6px">connecting…</div>
<div style="padding-top:4px">
<a href="index.html" style="color:#8ac">&larr; workers</a> ·
<a href="progress.html" style="color:#8ac">route progress &rarr;</a></div>
</div>
<script>
const $=id=>document.getElementById(id);
const wid = new URLSearchParams(location.search).get('w');
let seen=-1, curShot=null;
async function tick(){
  let st=null, grid=null;
  try{ st = await (await fetch('status.json?'+Date.now())).json(); }catch(e){}
  try{ grid = (await (await fetch('grid.json?'+Date.now())).json()).workers||[]; }catch(e){}
  const followed = st ? st.test : null;
  // resolve the target: explicit ?w means THAT worker (and only it -- no
  // silent fall-back to the followed one when it has finished); no ?w means
  // the server-followed worker
  let tgt = null;
  // (status.json streams a worker on THIS machine: a same-named worker on
  // another machine is not it)
  // With no ?w and the tailed worker not live, follow the first worker with
  // a picture on any machine, rather than wait for one here.
  if(grid){ tgt = wid ? (grid.find(w=>w.id===wid) || null)
                      : (grid.find(w=>w.local && w.test===followed)
                         || grid.find(w=>w.shot) || null); }
  const targetName = tgt ? tgt.name : (wid ? null : followed);
  const isFollowed = !!st && !!followed
    && (tgt ? (tgt.local && tgt.test===followed) : !wid);
  $('who').textContent = (targetName || (wid ? '('+wid+')' : '(waiting)'))
    + (tgt ? ' \u00b7 ' + tgt.machine
       + (tgt.branch ? ' \u00b7 ' + tgt.branch : '') : '');
  if(isFollowed && st){
    // rich path: the server streams this worker frame-by-frame + notes
    $('frame').textContent=(st.exact?'frame ':'frame ~')+nf(st.frame);
    $('pad').textContent=st.pad==='-'?'':('['+st.pad+']');
    $('notes').textContent=(st.notes||[]).join('\\n');
    $('s').textContent=st.test+' · live · shot #'+st.shots+' ('+st.shot_tag+') · '
      +new Date().toLocaleTimeString();
    if(st.shots!==seen){ seen=st.shots; const u='latest.png?'+seen;
      const t=new Image(); t.onload=()=>{ $('f').src=u; }; t.src=u; }
  } else if(tgt){
    // grid path: a worker the server isn't streaming in detail
    $('frame').textContent='frame '+nf(tgt.frame);
    $('pad').textContent='';
    $('notes').textContent=(tgt.notes||[]).join('\\n');
    $('s').textContent=tgt.name+' on '+tgt.machine+(tgt.stuck?' · \\u26A0 frozen':'');
    if(tgt.shot && tgt.shot!==curShot){ curShot=tgt.shot; const u=tgt.shot;
      const t=new Image(); t.onload=()=>{ $('f').src=u; }; t.src=u; }
  } else {
    $('s').textContent = wid ? ('worker '+wid+' is no longer active')
                             : 'waiting for run…';
  }
  $('f').style.outline = (tgt && tgt.stuck) ? '3px solid #d24b4b' : 'none';
}
function nf(n){ return n==null ? '\\u2014' : Number(n).toLocaleString(); }
tick(); setInterval(tick, 400);
</script>"""

# The route: every graph edge in order, eight to a row, snaking.
PROGRESS_PAGE = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>OT6 route</title>
<body style="margin:0;background:#111;color:#cdc;font:13px ui-monospace,monospace">
<div style="max-width:1000px;margin:0 auto;padding:16px">
<div style="display:flex;justify-content:space-between;align-items:baseline;gap:12px">
<b style="font-size:17px">the route</b>
<span id=hdr style="color:#8a8"></span></div>
<svg id=map viewBox="0 0 1000 100" width="100%" style="display:block;margin:auto"></svg>
<div id=cur style="color:#9ac;padding-top:4px"></div>
<div id=pick style="color:#aca;min-height:1.2em"></div>
<div id=legend style="color:#687;font-size:11px"></div>
<div style="color:#575;padding-top:6px"><a href="index.html" style="color:#8ac">&larr; live view</a></div>
</div>
<script>
const COLS = 8, DX = 120, DY = 74, R0 = 6;
const SAVE_POINT = '__SAVE_POINT__';   // the game's save point sprite
let last = null;
const svg = document.getElementById('map');
svg.addEventListener('click', ev=>{
  const n = ev.target.getAttribute && ev.target.getAttribute('data-name');
  const e = n && last ? last.edges.find(x=>x.name===n) : null;
  document.getElementById('pick').textContent = e ? tip(e) : (n || ''); });
function esc(s){ return s.replace(/&/g,'&amp;').replace(/</g,'&lt;'); }
// done on any machine: green; running on any: amber.  e.on names the
// machines, in the tooltip.
function tip(e){ return e.name + (e.on && e.on.length
  ? ' \u2014 ' + e.status + ' on ' + e.on.join(', ') : ''); }
function render(j){
  renderGrid(j);
  document.getElementById('hdr').textContent =
    `${j.done}/${j.total} segments · ${j.elapsed_min} min elapsed · ~${j.eta_min} min left`;
  document.getElementById('cur').textContent =
    j.running.length ? ('now playing: ' + j.running.join(', ')) : '';
  document.getElementById('legend').innerHTML =
    `<span style="color:#3f9d63">\u25cf</span> done \u00b7 `
    + `<span style="color:#e0a93e">\u25cf</span> running (machine named above;`
    + ` click a node for where it ran) · `
    + `<img src="${SAVE_POINT}" width="14" height="14" style="image-rendering:pixelated;vertical-align:-3px">`
    + ` starts by Continuing the in-game save the segment before it made`
    + ` (a checkpoint), not from its emulator snapshot`;
}
function renderGrid(j){
  const rows = Math.ceil(j.edges.length / COLS);
  svg.setAttribute('viewBox', `0 0 1000 ${rows*DY+40}`);
  let out = '', px=null, py=null;
  j.edges.forEach((e,i)=>{
    const r = Math.floor(i/COLS), c = i%COLS;
    const x = 60 + (r%2 ? (COLS-1-c) : c)*DX, y = 30 + r*DY;
    if(px!==null) out += `<path d="M${px} ${py} L${x} ${y}" stroke="#333" stroke-width="3" fill="none"/>`;
    px=x; py=y;
  });
  px=null;
  j.edges.forEach((e,i)=>{
    const r = Math.floor(i/COLS), c = i%COLS;
    const x = 60 + (r%2 ? (COLS-1-c) : c)*DX, y = 30 + r*DY;
    const rad = R0 + Math.min(14, Math.sqrt(e.dur||30));
    const col = e.status==='done' ? '#3f9d63' : e.status==='running' ? '#e0a93e' : '#3a423c';
    const pulse = e.status==='running' ? `<animate attributeName="r" values="${rad};${rad+4};${rad}" dur="1.2s" repeatCount="indefinite"/>` : '';
    // segments that Continue a checkpoint save rather than boot the
    // played chain's savestate wear a save point at the shoulder
    const sp = e.ckpt ? `<image href="${SAVE_POINT}" x="${x+rad*.7-9}" y="${y-rad*.7-9}"
      width="18" height="18" style="image-rendering:pixelated;pointer-events:none"/>` : '';
    out += `<circle cx="${x}" cy="${y}" r="${rad}" fill="${col}" data-name="${esc(e.name)}" style="cursor:pointer"><title>${esc(tip(e))}</title>${pulse}</circle>` + sp
        + `<text x="${x}" y="${y+rad+12}" fill="${e.status==='pending'?'#565':'#aca'}" font-size="9" text-anchor="middle">${esc(e.name)}</text>`;
  });
  svg.innerHTML = out;
}
let lastS = null;
async function tick(){ try{
  const t = await (await fetch('progress.json?'+Date.now())).text();
  if(t===lastS) return;   // unchanged: keep the DOM (and its animations) still
  lastS = t; last = JSON.parse(t); render(last);
}catch(e){} }
tick(); setInterval(tick, 2000);
</script>"""

def _load_stream_module(name):
    spec = importlib.util.spec_from_file_location(
        name, os.path.join(ROOT, f"tools/stream/{name}.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# Keep the screen on while a page is shown (the Screen Wake Lock API), e.g.
# a laptop's display left showing the grid.  A browser drops the lock when
# the tab is hidden, and some want a user gesture first, so it is asked for
# again on return, on any click, and once a minute.
WAKE_JS = """<script>
(function () {
  if (!('wakeLock' in navigator)) return;
  let lock = null;
  async function hold() {
    if (lock || document.visibilityState !== 'visible') return;
    try {
      lock = await navigator.wakeLock.request('screen');
      lock.addEventListener('release', () => { lock = null; });
    } catch (e) { lock = null; }
  }
  document.addEventListener('visibilitychange', hold);
  document.addEventListener('click', hold);
  setInterval(hold, 60000);
  hold();
})();
</script>"""


# Unhealthy infrastructure, on top of every page: health.json (Board.write)
# lists tools/status's problems -- machines unreachable, on battery, without
# an emulator-slots file or waiting on a reboot; GitHub auth (gh and git push)
# and release drift -- and the banner shows while there are any.
HEALTH_JS = """<script>
(function () {
  const box = document.createElement('div');
  box.style.cssText = 'display:none;background:#5a1414;color:#fdd;'
    + 'border-bottom:2px solid #e05050;padding:8px 14px;'
    + 'font:bold 14px ui-monospace,monospace;line-height:1.5';
  document.body.insertBefore(box, document.body.firstChild);
  const esc = t => String(t).replace(/[&<>]/g,
    c => ({'&':'&amp;','<':'&lt;','>':'&gt;'}[c]));
  async function tick() {
    try {
      const h = await (await fetch('health.json?' + Date.now())).json();
      const p = h.problems || [];
      box.style.display = p.length ? 'block' : 'none';
      box.innerHTML = p.map(t => '<div>\\u26A0 ' + esc(t) + '</div>').join('');
    } catch (e) {}
  }
  tick(); setInterval(tick, 5000);
})();
</script>"""


def write_pages(webroot):
    # index.html is the worker grid (default landing); the classic
    # single-worker detail moves to live1.html
    with open(os.path.join(webroot, "index.html"), "w") as f:
        f.write(GRID_PAGE + WAKE_JS + HEALTH_JS)
    with open(os.path.join(webroot, "live1.html"), "w") as f:
        f.write(DETAIL_PAGE + WAKE_JS + HEALTH_JS)
    with open(os.path.join(webroot, "progress.html"), "w") as f:
        f.write(PROGRESS_PAGE.replace("__SAVE_POINT__", save_point_png())
                + WAKE_JS + HEALTH_JS)


def save_point_png():
    """The field's save point (its third animation frame, the bright star),
    decoded from the game's own sprite and palette as a data: URI; "" when
    the files cannot be read, so the page shows no marker."""
    try:
        gfx = open(os.path.join(ROOT, "ff6/src/gfx/map_sprite_gfx/save_point.4bpp"), "rb").read()
        pal = open(os.path.join(ROOT, "ff6/src/gfx/map_sprite_pal/rainbow.pal"), "rb").read()
    except OSError:
        return ""
    rgb = []
    for i in range(16):
        v = pal[2 * i] | pal[2 * i + 1] << 8
        rgb.append(bytes((c & 31) * 255 // 31 for c in (v, v >> 5, v >> 10)))
    rows = [bytearray() for _ in range(16)]
    for k in range(4):   # tiles 9-12: frame 3, top-left, top-right, bottom-left, bottom-right
        t = gfx[32 * (9 + k):32 * (10 + k)]
        for y in range(8):
            row = rows[8 * (k // 2) + y]
            for x in range(8):
                b = 7 - x
                c = sum(((t[o] >> b) & 1) << n for n, o in
                        enumerate((2 * y, 2 * y + 1, 16 + 2 * y, 17 + 2 * y)))
                row += rgb[c] + (b"\xff" if c else b"\x00")
    raw = b"".join(b"\0" + bytes(r) for r in rows)
    def chunk(tag, data):
        return (len(data).to_bytes(4, "big") + tag + data
                + (zlib.crc32(tag + data) & 0xffffffff).to_bytes(4, "big"))
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", (16).to_bytes(4, "big") * 2 + bytes((8, 6, 0, 0, 0)))
           + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
    return "data:image/png;base64," + base64.b64encode(png).decode()


# ---- the worker grid: one tile per active run worker ----------------------
SHOT_B = re.compile(rb"^\[ot6shot\] (\d+) (\S+)")   # bytes, for tail scans
PAD_B = re.compile(rb"^\[ot6pad\] (\d+)")
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
PNG_END = b"IEND\xaeB`\x82"   # the IEND chunk and its CRC, a PNG's last 8 bytes


def _safe_id(s):
    return re.sub(r"[^A-Za-z0-9_.-]", "_", s)


def _last_note(data):
    """The newest ordinary [ot6] line in a log tail, for a worker that has no
    picture to show.  A non-streaming run is not silent, it just is not
    drawing, and its last line is the most useful thing it has."""
    for line in reversed(data.splitlines()):
        if line.startswith(b"[ot6] ") and not line.startswith(b"[ot6] [watch]"):
            try:
                return line[6:].decode("utf-8", "replace")[:150]
            except Exception:
                return None
    return None


def _last_notes(data, n):
    """The newest n ordinary [ot6] lines in a log tail, oldest first: the
    notes any worker's detail page shows."""
    out = []
    for line in reversed(data.splitlines()):
        if line.startswith(b"[ot6] ") and not line.startswith(b"[ot6] [watch]"):
            out.append(line[6:].decode("utf-8", "replace")[:300])
            if len(out) >= n:
                break
    return out[::-1]


def _tail_bytes(path, n):
    with open(path, "rb") as f:
        f.seek(0, 2)
        size = f.tell()
        f.seek(max(0, size - n))
        return f.read()


def scan_worker(data, shots_stuck, frames_stuck):
    """Parse a run.log tail once -> (frame, png_bytes|None, hash8|None, stuck).

    frame is the latest [ot6pad] counter (falls back to the last shot's
    frame).  png_bytes is the newest [ot6shot] payload that decodes to a
    whole PNG, magic through IEND (a partial trailing line is skipped).  stuck folds in
    stuck_detector's freeze rule: a trailing run of >= shots_stuck identical
    screenshots spanning >= frames_stuck advancing frames.
    """
    shots, last_pad = [], None
    for line in data.splitlines():
        m = SHOT_B.match(line)
        if m:
            shots.append((int(m.group(1)), m.group(2)))
            continue
        p = PAD_B.match(line)
        if p:
            last_pad = int(p.group(1))
    if not shots:
        return (last_pad, None, None, False)
    frame = last_pad if last_pad is not None else shots[-1][0]
    # newest payload that is a whole PNG (guards a truncated tail line)
    png, h = None, None
    for _fr, payload in reversed(shots[-3:]):
        try:
            raw = base64.b64decode(payload)
        except Exception:
            continue
        # whole means it ends with the IEND chunk: a line still being
        # written decodes too, with the magic, and shows as a broken image
        if raw[:8] == PNG_MAGIC and raw.endswith(PNG_END):
            png = raw
            h = hashlib.md5(payload).hexdigest()[:8]
            break
    # freeze verdict: unbroken trailing block of identical shot payloads
    stuck = False
    if len(shots) >= shots_stuck and last_pad is not None:
        last_payload = shots[-1][1]
        trailing = 0
        for _fr, payload in reversed(shots):
            if payload == last_payload:
                trailing += 1
            else:
                break
        if trailing >= shots_stuck:
            stuck = (last_pad - shots[-trailing][0]) >= frames_stuck
    return (frame, png, h, stuck)


# ---- throughput: frames emulated per second, and one record per run -------
FRAME_B = re.compile(rb"^\[ot6(?:shot|pad|note)\] (\d+) ")
FRAME_LINE = re.compile(rb"^\[ot6(?:shot|pad|note)\] \d+ ", re.M)
FPS_WINDOW = 30.0      # seconds the per-machine frames/s figure averages over


def run_progress(data):
    """(latest frame, verdict) from a run.log tail.  The frame is M.frame on
    the newest complete [ot6shot]/[ot6pad]/[ot6note] line: the harness's own
    count of frames it has advanced, reset to 0 when an attempt restarts.  A
    partial trailing line is skipped, since a half-written number would read
    as a reset.  verdict is "pass", "fail" or None."""
    lines = data.split(b"\n")[:-1]
    frame = None
    for line in reversed(lines):
        m = FRAME_B.match(line)
        if m:
            frame = int(m.group(1))
            break
    verdict = None
    p, f = data.rfind(b"\n[ot6] PASS (frame "), data.rfind(b"\n[ot6] FAIL: ")
    if max(p, f) >= 0:
        verdict = "pass" if p > f else "fail"
    return frame, verdict


def _ended(data):
    """True when a run.log tail ends in its run's verdict: no screenshot,
    pad or note line after the last "[ot6] PASS (frame" / "[ot6] FAIL:".
    A sweep or a retry ladder logs a verdict and plays on; only the last
    word ends the run."""
    v = max(data.rfind(b"\n[ot6] PASS (frame "), data.rfind(b"\n[ot6] FAIL: "))
    if v < 0:
        return False
    return FRAME_LINE.search(data[v + 1:].split(b"\n", 1)[-1]) is None


def _run_start(ws):
    """(start time, script name) of a run workspace: run.sh writes
    composed_live.lua once, just before it launches the emulator, and its
    third line names the script (compose.py's OT6_SCRIPT)."""
    try:
        path = os.path.join(ws, "composed_live.lua")
        with open(path, "rb") as f:
            head = f.read(400)
        m = re.search(rb'^OT6_SCRIPT = "([^"]+)"', head, re.M)
        return os.path.getmtime(path), (m.group(1).decode() if m else None)
    except OSError:
        return None, None


def _emu_slots():
    """This machine's emulator slot count, run.sh's hard ceiling
    (tools/tests/lib/emu_slot.py): ~/.config/ot6/emulator-slots, else the
    CPU count."""
    try:
        with open(os.path.expanduser("~/.config/ot6/emulator-slots")) as f:
            for tok in f.read().split():
                if tok.isdigit() and int(tok) > 0:
                    return int(tok)
    except OSError:
        pass
    return os.cpu_count() or 1


RUN_START_GRACE = 5    # seconds from a run dir appearing to its emulator (a tile shows late, never dead)


def _live_run_dirs():
    """Run directories (realpaths) that a running emulator has open: each
    Mesen testrunner is started on <run dir>/composed_live.lua.  None when
    ps can't be read (then nothing is filtered)."""
    try:
        out = subprocess.run(["ps", "-axo", "args"], capture_output=True,
                             text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    dirs = set()
    for line in out.splitlines():
        if "--testrunner" not in line:
            continue
        for tok in line.split():
            if tok.endswith("/composed_live.lua"):
                dirs.add(os.path.realpath(os.path.dirname(tok)))
    return dirs


class Scanner:
    """This machine's view, one JSON-able snapshot per call: every active run
    worker (build/test-runs/*/run.log touched within ACTIVE_SEC -- the same
    live-worker mtime filter stuck_detector uses) with its frame, stuck flag,
    latest notes and tree/branch; the load average; and, whenever a new one
    is ready (about every 5s), the route progress (build_progress).  A worker's decoded screenshot rides along in
    "pngs" only when it changed since the previous snapshot.

    The local grid ingests snapshots directly; another machine's viewer gets
    them over ssh from --emit.  Both go through Board.ingest."""

    def __init__(self, live_ref=None):
        try:   # stuck_detector's tuning, so freeze thresholds stay single-source
            sd = _load_stream_module("stuck_detector")
            self.tuning = (sd.ACTIVE_SEC, sd.TAIL_BYTES,
                           sd.SHOTS_STUCK, sd.FRAMES_STUCK)
        except Exception:
            self.tuning = (40, 200_000, 8, 2000)
        self.sent = {}         # worker id -> hash8 of the PNG last handed out
        self.sent_ts = {}      # worker id -> when that PNG was last handed out
        self.live_ref = live_ref
        self.prog = None       # progress inputs, loaded on first use
        self.route_ts = 0      # commit time of ROOT's HEAD: the route's age
        self.memo, self.memo_fp = {}, None   # stamp verdicts, and their inputs
        self.fresh = None      # a progress payload not yet handed out
        self.t0 = time.time()
        self.runs = {}         # worker id -> what one run has done so far
        self.recorded = set()  # worker ids already finished and reported
        self.incs = collections.deque()   # (ts, frames) advanced, all workers
        self.facts, self.facts_ts = None, 0.0   # tools/status local_facts()
        # the stamp checks take seconds, so the route has its own thread and
        # never holds up the 1s worker scan
        threading.Thread(target=self._progress_loop, daemon=True).start()

    def _progress_loop(self):
        while True:
            self.fresh = self.progress()
            time.sleep(5)

    def progress(self):
        try:
            if self.prog is None:
                states = runpy.run_path(os.path.join(
                    ROOT, "tools/tests/savestate_graph.py"))["STATES"]
                # freshness check: compose.py's own stamp verification
                # (signature over generator+libs+extras, artifact hash,
                # ancestor chain).  A fresh stamp is what ninja will not
                # re-run -- except for a ROM-content change, which the graph
                # tracks separately and a mid-gate page can ignore honestly.
                spec = importlib.util.spec_from_file_location(
                    "compose", os.path.join(ROOT, "tools/tests/lib/compose.py"))
                compose = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(compose)
                from pathlib import Path
                self.prog = (states, compose, Path(ROOT))
                try:   # which machine's route is newest, for merge_progress
                    self.route_ts = int(subprocess.run(
                        ["git", "-C", ROOT, "log", "-1", "--format=%ct"],
                        capture_output=True, text=True, timeout=5).stdout)
                except (ValueError, OSError, subprocess.SubprocessError):
                    self.route_ts = 0
            live_test = (self.live_ref or {}).get("test")
            # The stamp checks cost seconds of CPU a pass (a whole core on
            # px13), so their verdicts are kept until a file they read
            # changes: the ROM, a state or stamp, or anything under
            # tools/tests (generators, lib, the stamp tool, checkpoints).
            fp = route_inputs()
            if fp != self.memo_fp:
                self.memo, self.memo_fp = {}, fp
            return dict(build_progress(*self.prog, self.t0, live_test,
                                       self.memo), route_ts=self.route_ts)
        except Exception as e:
            return {"error": f"{type(e).__name__}: {e}"[:200]}

    def snapshot(self):
        active_sec, tail_n, s_stuck, f_stuck = self.tuning
        now = time.time()
        workers, pngs, active = [], {}, set()
        real_seen = set()
        # a run counts only while its emulator runs: a killed run (an agent's
        # load test, a stopped batch) leaves a fresh log behind but no work,
        # and the mtime window alone showed ~100 such dead tiles on px13
        # (2026-10-05).  A run gets RUN_START_GRACE to start its emulator.
        live_dirs = _live_run_dirs()
        for log in run_logs():
            # one run, once: a tree whose build/test-runs is a symlink into
            # another's (an agent's mutant copies) would show every run again
            # under each tree's name.  The run belongs to the tree that holds
            # its directory.
            real = os.path.realpath(log)
            if real in real_seen:
                continue
            real_seen.add(real)
            log = real
            try:
                mtime = os.path.getmtime(log)
                if now - mtime > active_sec:
                    continue
                rdir = os.path.dirname(log)
                if (live_dirs is not None and rdir not in live_dirs
                        and now - os.path.getctime(rdir) > RUN_START_GRACE):
                    continue
                dirname = os.path.basename(rdir)
                data = _tail_bytes(log, tail_n)
            except OSError:
                continue
            tag, branch = log_tree(log)
            wid = _safe_id((tag + "_" if tag else "") + dirname)
            frame, png, h, stuck = scan_worker(data, s_stuck, f_stuck)
            self._track(wid, log, tag, branch, data, mtime, now)
            active.add(wid)
            # a run that spoke its verdict and has gone quiet is over: it
            # leaves the grid now, not when its log ages out (its tile would
            # linger with "frame --" and a last, stale picture)
            if _ended(data) and now - mtime > 3:
                continue
            # a changed screen goes out at once; an unchanged one again
            # every PNG_RESEND_SEC, so a snapshot the viewer lost (a dropped
            # line, a reconnect) can't leave its tile without a picture
            if png is not None and h is not None and (
                    self.sent.get(wid) != h
                    or now - self.sent_ts.get(wid, 0) > PNG_RESEND_SEC):
                pngs[wid] = png
                self.sent[wid], self.sent_ts[wid] = h, now
            rec = {"id": wid, "test": dirname.split(".")[0], "tree": tag,
                   "branch": branch, "frame": frame, "h": self.sent.get(wid),
                   "stuck": bool(stuck), "notes": _last_notes(data, 8)}
            if not rec["h"]:
                # nothing to draw YET -- the broadcast is unconditional, so
                # this worker is booting and will fill in.  Offer its latest
                # log line meanwhile, which is all it has.
                rec["last"] = _last_note(data)
            workers.append(rec)
        for wid in list(self.sent):
            if wid not in active:
                del self.sent[wid]
                self.sent_ts.pop(wid, None)
        try:
            load = [round(x, 2) for x in os.getloadavg()]
        except OSError:
            load = None
        done = self._settle(active, len(workers), load, now)
        snap = {"host": HOST, "ts": now, "load": load, "ncpu": os.cpu_count(),
                "slots": _emu_slots(),
                "power": _power.observe() if _power else None,
                "workers": workers, "pngs": pngs, "fps": self._fps(now)}
        if done:
            snap["done"] = done
        if _status is not None:
            if now - self.facts_ts > FACTS_SEC:
                try:
                    self.facts = _status.local_facts()
                except Exception as e:
                    self.facts = {"facts_err": f"{type(e).__name__}: {e}"[:120]}
                self.facts_ts = now
            snap["facts"] = self.facts
        fresh, self.fresh = self.fresh, None
        if fresh is not None:
            snap["progress"] = fresh
        return snap

    def _track(self, wid, log, tag, branch, data, mtime, now):
        """Fold one scan of one worker into its run: frames advanced since
        the last scan (a drop in M.frame is a restart or a state restore:
        nothing is counted for that scan, since a restore lands mid-game and
        the frames since it are unknown) and the newest log mtime, which is
        where the run ends."""
        r = self.runs.get(wid)
        if r is None:
            if wid in self.recorded:   # a retained failed workspace, touched
                return
            ws = os.path.dirname(log)
            start, script = _run_start(ws)
            label = os.path.basename(ws).split(".")[0]
            # a run is whole when it began after this scanner did, so every
            # frame it advanced was seen; only whole runs are recorded
            whole = start is not None and start >= self.t0 - 2
            r = self.runs[wid] = {
                "test": script or label, "label": label, "tree": tag,
                "branch": branch, "start": start, "end": mtime, "whole": whole,
                "last": None if not whole else 0, "frames": 0, "verdict": None,
                "n": 0, "conc": 0.0, "load": 0.0, "busy": 0.0}
        frame, verdict = run_progress(data)
        if frame is not None:
            if r["last"] is not None:
                inc = frame - r["last"] if frame >= r["last"] else 0
                r["frames"] += inc
                self.incs.append((now, inc))
            r["last"] = frame
        r["end"] = max(r["end"], mtime)
        r["verdict"] = verdict or r["verdict"]

    def _settle(self, active, n_active, load, now):
        """Sample the concurrency every live run is seeing, and turn the runs
        that stopped (workspace deleted on a pass, or gone quiet) into
        records."""
        load1 = load[0] if load else 0.0
        busy = max(n_active, load1)
        done = []
        for wid in list(self.runs):
            r = self.runs[wid]
            if wid in active:
                r["n"] += 1
                r["conc"] += n_active
                r["load"] += load1
                r["busy"] += busy
                continue
            del self.runs[wid]
            self.recorded.add(wid)
            wall = r["end"] - (r["start"] or r["end"])
            if not r["whole"] or not r["n"] or r["frames"] <= 0 or wall <= 0:
                continue
            n = r["n"]
            done.append({
                "ts": int(r["end"]), "id": wid, "test": r["test"],
                "label": r["label"], "tree": r["tree"], "branch": r["branch"],
                "frames": r["frames"], "wall": round(wall, 1),
                "fps": round(r["frames"] / wall, 1),
                "conc": round(r["conc"] / n, 2), "busy": round(r["busy"] / n, 2),
                "load": round(r["load"] / n, 2), "ncpu": os.cpu_count(),
                "verdict": r["verdict"]})
        return done

    def _fps(self, now):
        """Frames per second advanced by all of this machine's emulators over
        the last FPS_WINDOW seconds (less while the scanner is younger)."""
        while self.incs and self.incs[0][0] < now - FPS_WINDOW:
            self.incs.popleft()
        span = min(FPS_WINDOW, now - self.t0)
        if span < 5:
            return None
        return round(sum(i for _t, i in self.incs) / span, 1)


PEER_STALE_SEC = 20   # a peer silent this long is shown unreachable
PNG_RESEND_SEC = 15   # an unchanged screenshot is sent again this often
PNG_GRACE_SEC = 60    # a worker's picture outlives its last listing this long

# ---- placement: where the next emulators should go ------------------------
# Slots, claims and fill order are tools/stream/placement.py;
# only the viewer and --place need it, never a peer's emitter.
def _placement():
    return _load_stream_module("placement")


class Board:
    """Every machine's latest snapshot, merged into grid.json (tiles plus a
    per-machine summary) and progress.json (the route, from all machines).
    Machine 0 is this one; the rest are --peer hosts, in flag order."""

    def __init__(self, webroot, names):
        self.webroot, self.names = webroot, list(names)
        self.gdir = os.path.join(webroot, "grid")
        os.makedirs(self.gdir, exist_ok=True)
        self.lock = threading.Lock()
        t = time.time()
        # name -> {"snap", "progress", "ok_ts", "down_since", "err"}
        self.m = {n: {"snap": None, "progress": None, "ok_ts": None,
                      "down_since": t, "err": "connecting"} for n in names}
        self.pngs = {n: set() for n in names}   # PNG files on disk per machine
        self.png_seen = {}                      # machine -> worker id -> last listed
        self.procs = {}   # name -> its live ssh child (peer_thread)
        # Claims live in the main tree, like build/attempts, so every viewer
        # (whichever tree it runs from) reads one set.
        worktree_roots()
        self.claims = os.path.join(_TREES["main"], "build",
                                   "placement-claims.jsonl")
        self.pl = _placement()
        self.cfg = _status.load_config(ROOT) if _status else None
        self.infra = []     # infra_checks() problems, as banner lines
        if _status is not None:
            threading.Thread(target=self._infra_loop, daemon=True).start()
        # active issues by milestone, and the weekly quota: each keeps its
        # last good reading (with its time) when a fetch fails
        self.active = {"milestones": [], "ts": None, "err": None}
        self.quota = {"ts": None, "err": None}
        threading.Thread(target=self._active_loop, daemon=True).start()

    def _active_loop(self):
        while True:
            for attr, fn in (("active", active_issues), ("quota", weekly_quota)):
                cur = getattr(self, attr)
                try:
                    got = fn()
                    new = ({"milestones": got} if attr == "active" else got)
                    setattr(self, attr, dict(new, ts=int(time.time()), err=None))
                except Exception as e:
                    setattr(self, attr, dict(
                        cur, err=f"{type(e).__name__}: {e}"[:200]))
            time.sleep(ACTIVE_SEC)

    def _infra_loop(self):
        while True:
            try:
                self.infra = [f"{label}: {text}" for lv, label, text
                              in _status.infra_checks(ROOT) if lv == _status.PROBLEM]
            except Exception as e:
                self.infra = [f"status checks failed: {type(e).__name__}: {e}"[:200]]
            time.sleep(INFRA_SEC)

    def health(self, m):
        """Banner lines: tools/status's judgment of every watched machine
        (excluded ones skipped), pool machines this viewer does not watch,
        and the latest infra_checks()."""
        out = []
        cfg = self.cfg or {"machines": [], "excluded": set()}
        for n in self.names:
            if n in cfg["excluded"]:
                continue
            st, snap = m[n], m[n]["snap"]
            if snap is None:
                if st["err"] != "connecting":
                    out.append(f"{n}: unreachable since "
                               + time.strftime("%H:%M", time.localtime(st["down_since"]))
                               + (f" ({st['err']})" if st["err"] else ""))
                continue
            if _status is None:
                continue
            facts = dict(snap.get("facts") or {})
            facts.pop("error", None)
            if isinstance(snap.get("power"), dict):
                facts["power"] = snap["power"].get("source")
            out += [f"{n}: {text}" for lv, text in _status.judge_machine(facts)
                    if lv == _status.PROBLEM]
        for mc in cfg["machines"]:
            if not mc["excluded"] and mc["name"] not in self.names:
                out.append(f"{mc['name']}: not watched (live.py --peer {mc['host']})")
        return out + list(self.infra)

    def _png(self, name, wid):
        return os.path.join(self.gdir, _safe_id(f"{name}_{wid}") + ".png")

    def ingest(self, name, snap):
        for wid, png in (snap.get("pngs") or {}).items():
            if isinstance(png, str):
                png = base64.b64decode(png)
            try:
                tmp = os.path.join(self.gdir, "." + _safe_id(name + wid) + ".tmp")
                with open(tmp, "wb") as f:
                    f.write(png)
                os.replace(tmp, self._png(name, wid))
                self.pngs[name].add(wid)
            except OSError:
                pass
        live = {w["id"] for w in snap.get("workers", [])}
        now = time.time()
        seen = self.png_seen.setdefault(name, {})
        for wid in live:
            seen[wid] = now
        # a worker gone from one snapshot keeps its picture a while: it is
        # deleted only after PNG_GRACE_SEC unseen, so a tile never points at
        # a file a moment ago deleted
        for wid in list(self.pngs[name] - live):
            if now - seen.get(wid, 0) > PNG_GRACE_SEC:
                self._drop_png(name, wid)
                seen.pop(wid, None)
        with self.lock:
            st = self.m[name]
            st["snap"] = dict(snap, pngs=None)
            if snap.get("progress") is not None:
                st["progress"] = snap["progress"]
            if st["down_since"] is not None:   # a transition: say when
                print(f"live: {time.strftime('%H:%M:%S')} {name} up "
                      f"(down since {time.strftime('%H:%M:%S', time.localtime(st['down_since']))})",
                      file=sys.stderr, flush=True)
                # settling is for a peer that came back (a laptop's brief
                # wake), not for this viewer's own first connection
                if st["err"] != "connecting":
                    st["up_since"] = time.time()
            st.update(ok_ts=time.time(), down_since=None, err=None)

    def _drop_png(self, name, wid):
        try:
            os.remove(self._png(name, wid))
        except OSError:
            pass
        self.pngs[name].discard(wid)

    def _away(self, name):
        """Why tools/machines.txt excludes this machine (it is expected to be
        offline, and nothing warns about it), or None."""
        for mc in (self.cfg or {}).get("machines", []):
            if mc["name"] == name:
                return mc["excluded"]
        return None

    def down(self, name, err):
        with self.lock:
            st = self.m[name]
            if st["down_since"] is None:
                st["down_since"] = st["ok_ts"] or time.time()
                if not self._away(name):   # an excluded machine is expected to be off
                    print(f"live: {time.strftime('%H:%M:%S')} {name} down: {err}",
                          file=sys.stderr, flush=True)
            st.update(snap=None, progress=None, err=err)
        for wid in list(self.pngs[name]):
            self._drop_png(name, wid)

    def write(self):
        now = time.time()
        with self.lock:
            for n, st in self.m.items():   # a wedged stream reads as down
                if st["snap"] and now - st["ok_ts"] > PEER_STALE_SEC:
                    st.update(down_since=st["ok_ts"], snap=None, progress=None,
                              err=f"no data for {int(now - st['ok_ts'])}s")
                    p = self.procs.get(n)
                    if p is not None:
                        p.kill()     # and peer_thread reconnects
            m = {n: dict(st) for n, st in self.m.items()}
        workers, machines = [], []
        for n in self.names:
            st, snap = m[n], m[n]["snap"]
            mine = []
            for w in (snap or {}).get("workers", []):
                rec = {k: v for k, v in w.items() if k != "h"}
                rec.update(
                    id=_safe_id(f"{n}_{w['id']}"), machine=n, local=(n == HOST),
                    name=w["test"] + (f" @{w['tree']}" if w["tree"] else ""),
                    # only a picture the viewer has on disk: a tile never
                    # points at a file that isn't there
                    shot=(f"grid/{_safe_id(n + '_' + w['id'])}.png?{w['h']}"
                          if w.get("h") and os.path.exists(self._png(n, w["id"]))
                          else None))
                mine.append(rec)
            # two runs of one test in one tree are told apart by their run id
            names = collections.Counter(w["name"] for w in mine)
            for w in mine:
                if names[w["name"]] > 1:
                    w["name"] += " #" + w["id"].rsplit(".", 1)[-1][:4]
            mine.sort(key=lambda w: (w["name"], w["id"]))
            workers += mine
            trees = {}
            for w in mine:
                trees.setdefault((w["branch"], w["tree"]), []).append(w["test"])
            machines.append({
                "name": n, "local": n == HOST, "up": snap is not None,
                "up_since": None if n == HOST else st.get("up_since"),
                "down_since": st["down_since"], "err": st["err"],
                "away": self._away(n),
                "load": (snap or {}).get("load"), "ncpu": (snap or {}).get("ncpu"),
                "fps": (snap or {}).get("fps"), "slots": (snap or {}).get("slots"),
                "power": (snap or {}).get("power"),
                "active": len(mine), "frozen": sum(w["stuck"] for w in mine),
                "trees": [{"branch": b, "tree": t, "tests": sorted(ts)}
                          for (b, t), ts in sorted(trees.items())]})
        pl = self.pl
        place = pl.placement(machines, pl.read_claims(self.claims, now), now)
        for mc, pm in zip(machines, place["machines"]):
            mc.update({k: pm[k] for k in ("room", "peak", "blocked") if k in pm})
        out = {"workers": workers, "count": len(workers), "ts": int(now),
               "machines": machines, "local": HOST,
               "active": self.active, "quota": self.quota}
        out["health"] = self.health(m)
        self._dump("grid.json", out)
        self._dump("health.json", {"problems": out["health"], "ts": int(now)})
        self._dump("placement.json", place)
        prog = self.merge_progress(m)
        if prog is not None:
            self._dump("progress.json", prog)

    def merge_progress(self, m):
        """One route from every machine: the route definition (edges, coords,
        ETA) of whichever machine's tree has the newest commit, every
        machine's running and done folded in by edge name.  No machine is
        special: each edge's "on" lists the machines it is running or done
        on, and the map colours done as done wherever it happened."""
        per_p = {n: m[n]["progress"] for n in self.names
                 if m[n]["progress"] and "edges" in m[n]["progress"]}
        if not per_p:
            return None
        # max() keeps the first of equals, so ties go to flag order
        base = per_p[max(per_p, key=lambda n: per_p[n].get("route_ts") or 0)]
        out = dict(base, edges=[dict(e) for e in base["edges"]], local=HOST)
        per = {n: {e["name"]: e["status"] for e in p["edges"]}
               for n, p in per_p.items()}
        running = []
        for e in out["edges"]:
            run = [n for n in self.names if per.get(n, {}).get(e["name"]) == "running"]
            done = [n for n in self.names if per.get(n, {}).get(e["name"]) == "done"]
            e["status"] = "running" if run else "done" if done else "pending"
            e["on"] = run or done
            if run:
                running.append(f"{e['name']} ({', '.join(run)})")
        out["running"] = running
        out["done"] = sum(e["status"] == "done" for e in out["edges"])
        if all("deps" in e for e in out["edges"]):
            # time left from the merged statuses, not the base tree's own: a
            # segment done on any machine is done.  The suite phase is the
            # least any machine that has run the suites has left.
            rem = sum((e["dur"] or 60) for e in out["edges"]
                      if e["status"] != "done")
            suite = min((p.get("suite_s") or 0.0 for p in per_p.values()
                         if p.get("suites")), default=0.0)
            eta = max(critical_path(out["edges"]),
                      (rem + suite) / (base.get("par") or 1))
            out["eta_min"] = int(eta / 60)
        return out

    def _dump(self, fname, obj):
        tmp = os.path.join(self.webroot, "." + fname + ".tmp")
        with open(tmp, "w") as f:
            json.dump(obj, f)
        os.replace(tmp, os.path.join(self.webroot, fname))


def local_thread(board, stop, live_ref=None):
    """This machine: a Scanner snapshot into the Board every second, then
    rewrite grid.json/progress.json from every machine's latest."""
    sc = Scanner(live_ref)
    while not stop.is_set():
        try:
            board.ingest(HOST, sc.snapshot())
        except Exception as e:   # a bad scan must not stop the viewer
            print(f"live: local scan failed: {e}", file=sys.stderr)
        board.write()
        stop.wait(1.0)


# The peer's keep-awake wrapper, chosen on the peer.  macOS: caffeinate -is
# (idle sleep, and system sleep on AC).  Linux: systemd-inhibit --what=idle,
# which logind grants an ssh session without authentication; sleep and
# lid-switch locks need interactive polkit auth, so a closed lid still
# suspends there.  Neither available: run unwrapped rather than not at all.
def awake(cmd):
    """A remote shell line running cmd under the peer's keep-awake wrapper."""
    return ("if command -v caffeinate >/dev/null 2>&1; then exec caffeinate -is "
            f"{cmd}; elif systemd-inhibit --what=idle --who=ot6 --why=probe true"
            " >/dev/null 2>&1; then exec systemd-inhibit --what=idle --who=ot6"
            f" --why='live.py is watching' {cmd}; else exec {cmd}; fi")


def peer_thread(board, peer, stop):
    """Another machine: ssh there, feed it this file on stdin as --emit, and
    ingest its snapshot lines.  The emitter runs under awake(), so
    the peer stays awake for as long as
    this viewer watches it, and may sleep again once it stops.  Any failure (asleep, off the network, no
    repo) marks it down with the last diagnostic line and retries in 10s;
    ssh keepalives notice a peer that vanished mid-stream."""
    host, _, path = peer.partition(":")
    name = host.split(".")[0].lower()
    path = path or "ot6"
    if path.startswith("~/"):
        path = path[2:]      # ssh starts in $HOME; a quoted ~ would not expand
    cmd = ["ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5",
           "-o", "ServerAliveInterval=5", "-o", "ServerAliveCountMax=2", host,
           f"cd {shlex.quote(path)} && export OT6_ROOT=\"$PWD\" && "
           + awake("python3 - --emit 2>&1")]
    with open(os.path.abspath(__file__), "rb") as f:
        src = f.read()
    while not stop.is_set():
        err = "connection closed"
        try:
            p = subprocess.Popen(cmd, stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT)
            board.procs[name] = p
            try:
                try:
                    p.stdin.write(src)
                    p.stdin.close()
                except BrokenPipeError:
                    pass    # ssh already quit: its own reason is on stdout
                for line in p.stdout:
                    if line.startswith(b"{"):
                        try:
                            board.ingest(name, json.loads(line))
                            continue
                        except ValueError:
                            pass
                    line = line.decode("utf-8", "replace").strip()
                    err = line[:200] if line else err
            finally:
                if p.poll() is None:
                    p.kill()
                p.wait()
                board.procs.pop(name, None)
        except Exception as e:
            err = f"{type(e).__name__}: {e}"[:200]
        board.down(name, err)
        stop.wait(10)


def peer_name(peer):
    return peer.partition(":")[0].split(".")[0].lower()


EMIT_STALL_SEC = 30   # a snapshot this long unwritten: the viewer is gone


def emit():
    """--emit: one Scanner snapshot a second on stdout, PNGs base64'd, until
    the reader goes away: the ssh connection closed (BrokenPipe), or cut
    without a close (a laptop carried off the network), which shows here
    only as a write that never finishes once the buffers fill.  A watchdog
    ends the emitter then, and with it the caffeinate or systemd-inhibit
    keeping this machine awake."""
    sc = Scanner()
    writing = [None]    # when the write in progress began

    def watchdog():
        while True:
            time.sleep(5)
            t = writing[0]
            if t is not None and time.time() - t > EMIT_STALL_SEC:
                os._exit(0)
    threading.Thread(target=watchdog, daemon=True).start()
    try:
        while True:
            snap = sc.snapshot()
            snap["pngs"] = {k: base64.b64encode(v).decode("ascii")
                            for k, v in snap["pngs"].items()}
            writing[0] = time.time()
            sys.stdout.write(json.dumps(snap) + "\n")
            sys.stdout.flush()
            writing[0] = None
            time.sleep(1.0)
    except (BrokenPipeError, KeyboardInterrupt):
        os._exit(0)


B64 = re.compile(r"^\[b64:([^\]]+)\] (\S+)\s*$")
SHOT = re.compile(r"^\[ot6shot\] (\d+) (\S+)\s*$")
PAD = re.compile(r"\[ot6pad\] (\d+) (\S+)")
NOTE = re.compile(r"\[ot6note\] (\d+) (.*)")
PLAIN = re.compile(r"^\[ot6\] (.*)")
# frame hints inside ordinary notes ("story f31113", "frame=2614",
# "at frame 6623") -- the counter's source when no [ot6pad] taps flow
HINT = re.compile(r"(?:\bframe[= ]|[ (]f)(\d{3,})\b")


def route_inputs():
    """(path, mtime, size) of every file a stamp check reads, as one hash."""
    h = hashlib.sha1()
    tops = [os.path.join(ROOT, "build/ot6.sfc")]
    try:
        tops += [e.path for e in os.scandir(os.path.join(ROOT, "build/states"))
                 if e.is_file() and not e.name.endswith(".log")]
    except OSError:
        pass
    for d, _dirs, files in os.walk(os.path.join(ROOT, "tools/tests")):
        tops += [os.path.join(d, f) for f in files]
    for p in sorted(tops):
        try:
            st = os.stat(p)
            h.update(f"{p} {st.st_mtime_ns} {st.st_size}\n".encode())
        except OSError:
            pass
    return h.hexdigest()


def build_progress(states, compose, rootp, t0, live_test, memo=None):
    """One progress.json payload: every graph edge's status (done when its
    stamp passes compose's freshness check, running when a live workspace
    bears its name, pending otherwise), a
    whole-build time-left ETA (the savestate critical path plus the parallel
    suite phase) from the ninja log's durations, and which single
    edge is on the live view.

    live_test is the state name of the workspace follow() is tailing -- the
    ONE segment streaming on index.html.  It is distinct from `running`,
    which can hold several edges at once under -j parallelism; only this one
    is on the live view.  Its name may be an edge's primary state or one of
    its `also` artifacts, so the marked node is the primary edge either way.
    """
    memo = {} if memo is None else memo
    verdicts = memo.setdefault("fresh", {})
    # compose's own memo, shared across the pass: each stamp's ancestors
    # are checked once, not again for every descendant (a pass was
    # quadratic in the chain: 300-400 s on the peers)
    chain = memo.setdefault("stamp", {})
    stale = (compose.STALE, compose.UNBOUND, compose.UNVERIFIED)

    def fresh(x):   # compose's verdict, remembered while its inputs stand
        if x not in verdicts:
            try:
                verdicts[x] = (compose.stamp_status(x, rootp, chain)[0]
                               not in stale)
            except Exception:
                # A check that raised (a checkpoint extra gone missing) is
                # not fresh, and the in-progress marks it left in compose's
                # memo would read as "nothing to check" next time: drop
                # them.
                for k in [k for k, v in chain.items() if v is None]:
                    del chain[k]
                verdicts[x] = False
        return verdicts[x]

    dur, qdur = {}, {}
    try:
        with open(os.path.join(ROOT, "build/ninja/.ninja_log")) as f:
            for line in f:
                q = line.rstrip("\n").split("\t")
                if len(q) < 5:
                    continue
                o, secs = q[3], (int(q[1]) - int(q[0])) / 1000
                if o.startswith("build/states/") and o.endswith(".mss"):
                    dur[o[13:-4]] = secs          # savestate generate edge
                elif o.startswith("build/results/suite/") and o.endswith(".ok"):
                    qdur[o[20:-3]] = secs          # a parallel suite test edge
    except OSError:
        pass
    running = set()
    for ws in run_logs():
        try:
            if time.time() - os.path.getmtime(ws) < 45:
                running.add(os.path.basename(os.path.dirname(ws)).split(".")[0])
        except OSError:
            pass
    edges, done = [], 0
    for e in states:
        n = e["state"]
        names = [n] + list(e.get("also") or [])
        cost = max((dur.get(x, 0.0) for x in names), default=0.0)
        # a live workspace takes priority over content freshness: artifacts
        # from a superseded edge can pass the stamp check while their
        # replacement run is mid-flight
        st = "pending"
        if running & set(names):
            st = "running"
        else:
            try:
                if all(os.path.exists(
                           os.path.join(ROOT, f"build/states/{x}.stamp"))
                       and fresh(x) for x in names):
                    st = "done"
            except Exception:
                pass
        if st == "done":
            done += 1
        ed = {"name": n, "dur": cost, "status": st,
              "ckpt": bool(e.get("checkpoint")),
              # what it waits on, so merge_progress can redo the ETA.  A
              # cut (prev= with checkpoint=, savestate_graph.py) boots its
              # tracked checkpoint in qualification and waits on no prev.
              "deps": [d for d in (None if e.get("checkpoint") else e.get("prev"),
                                   e.get("seed"), e.get("after"))
                       if d]}
        if live_test and live_test in names:
            ed["live"] = True   # the one node on index.html's live view
        edges.append(ed)
    # remaining critical path: longest chain of not-done edges (file order is
    # play order; prev links carry the real topology)
    owner = {}
    for e in states:
        for x in [e["state"]] + list(e.get("also") or []):
            owner[x] = e["state"]
    for ed in edges:
        ed["deps"] = [owner[d] for d in ed["deps"] if d in owner]
    eta = critical_path(edges)
    # `eta` so far is the savestate critical path -- the serial savestate
    # chain.  A full build has a phase the chain does not see: the suite
    # tests, many of which run in parallel once the ROM is built and their
    # state deps are done.  Count it so the figure reads as whole-build
    # time-left, not just savestate-generation time.  A suite is still-to-run
    # when its .ok is missing or older than the ROM's identity copy (the one
    # a suite depends on: a VERSION bump moves build/ot6.sfc, not the copy,
    # and re-runs no suite but the version ones); these run in parallel, so
    # divide by an effective worker count (heavy emulator workers -> about
    # half the logical cores).
    # During a plain run nothing rebuilds the ROM, every .ok stays fresh, and
    # this term is zero, so the run ETA is unchanged.
    try:
        rom_m = os.path.getmtime(os.path.join(ROOT, "build/ninja/src/build/ot6.sfc"))
    except OSError:
        rom_m = 0.0
    rem_state = sum((e["dur"] or 60) for e in edges if e["status"] != "done")
    rem_suite = 0.0
    for name, secs in qdur.items():
        ok = os.path.join(ROOT, f"build/results/suite/{name}.ok")
        try:
            passed = os.path.exists(ok) and os.path.getmtime(ok) >= rom_m
        except OSError:
            passed = False
        if not passed:
            rem_suite += secs
    par = max((os.cpu_count() or 4) // 2, 1)
    eta = max(eta, (rem_state + rem_suite) / par)
    return {"edges": edges, "done": done, "total": len(edges),
            "running": sorted(running & set(owner)),
            # the live node's PRIMARY edge name (owner maps `also` -> primary),
            # or None when nothing is on the live view
            "live": owner.get(live_test) if live_test else None,
            "elapsed_min": int((time.time() - t0) / 60),
            "eta_min": int(eta / 60), "suite_s": rem_suite, "par": par,
            # suites this tree's ninja log knows: 0 means it never ran them,
            # so its suite_s of 0 says nothing
            "suites": len(qdur)}


def critical_path(edges):
    """Seconds left on the longest chain of not-done edges: each edge's
    ninja-log duration (60 s when it has none), after the edges it waits
    on (its "deps")."""
    by = {e["name"]: e for e in edges}
    fin = {}

    def finish(n):
        if n not in fin:
            fin[n] = 0.0                        # a cycle reads as no wait
            e = by[n]
            b = max((finish(d) for d in e.get("deps", []) if d in by),
                    default=0.0)
            fin[n] = b + (0.0 if e["status"] == "done" else (e["dur"] or 60))
        return fin[n]
    return max((finish(n) for n in by), default=0.0)


def _mtime(p):
    """p's mtime, 0 when it went away since it was listed (a cleanup, a pass)."""
    try:
        return os.path.getmtime(p)
    except OSError:
        return 0.0


def newest_workspace():
    """The workspace with the newest run.log, or None when there is none."""
    logs = run_logs()
    if not logs:
        return None
    return os.path.dirname(max(logs, key=_mtime))


def follow(log_path, webroot, test, stop, hop=False, live_ref=None):
    state = {"frame": 0, "pad": "-", "notes": [], "test": test,
             "shots": 0, "shot_tag": "-", "exact": False}
    blob_tag, blob = None, []
    pos = 0
    quiet = 0.0

    def finish_blob():
        nonlocal blob_tag, blob
        if blob_tag and blob_tag.endswith(".png"):
            try:
                data = base64.b64decode("".join(blob))
                tmp = os.path.join(webroot, ".f.tmp")
                with open(tmp, "wb") as f:
                    f.write(data)
                os.replace(tmp, os.path.join(webroot, "latest.png"))
                state["shots"] += 1
                state["shot_tag"] = blob_tag
            except Exception:
                pass
        blob_tag, blob = None, []

    while not stop.is_set():
        try:
            if not log_path:
                raise OSError("no run yet")
            with open(log_path, errors="replace") as f:
                f.seek(pos)
                chunk = f.read()
                pos = f.tell()
        except OSError:
            chunk = ""
        changed = bool(chunk)
        for line in chunk.splitlines():
            m = SHOT.match(line)
            if m:
                finish_blob()
                try:
                    data = base64.b64decode(m.group(2))
                    tmp = os.path.join(webroot, ".f.tmp")
                    with open(tmp, "wb") as f:
                        f.write(data)
                    os.replace(tmp, os.path.join(webroot, "latest.png"))
                    state["shots"] += 1
                    state["shot_tag"] = "live"
                    state["frame"] = int(m.group(1))
                    state["exact"] = True
                except Exception:
                    pass
                continue
            m = B64.match(line)
            if m:
                if m.group(1) != blob_tag:
                    finish_blob()
                    blob_tag = m.group(1)
                blob.append(m.group(2))
                continue
            finish_blob()
            m = PAD.search(line)
            if m:
                state["frame"], state["pad"] = int(m.group(1)), m.group(2)
                state["exact"] = True
                continue
            if line.startswith("[ot6action] "):
                try:
                    e = json.loads(line[len("[ot6action] "):])
                    note = (f'action #{e["id"]} actor {e["actor"]}: '
                            f'{e["kind"]} {e["event"]} +{e["elapsed_frames"]}f')
                    if "reason" in e:
                        note += " — " + e["reason"]
                    if "hp_net" in e:
                        note += " HP net [" + e["hp_net"] + "]"
                    state["frame"] = max(state["frame"], e["frame"])
                    state["notes"] = (state["notes"] + [note])[-8:]
                except (ValueError, KeyError, TypeError):
                    pass  # a partial/bad trace must not stop the live viewer
                continue
            m = NOTE.search(line)
            if m:
                state["frame"] = max(state["frame"], int(m.group(1)))
                state["notes"] = (state["notes"] + [m.group(2)])[-8:]
                continue
            m = PLAIN.match(line)
            if m:
                state["notes"] = (state["notes"] + [m.group(1)])[-8:]
                if not state["exact"]:
                    h = None
                    for h in HINT.finditer(line):
                        pass
                    if h:
                        state["frame"] = int(h.group(1))
        if changed:
            quiet = 0.0
            tmp = os.path.join(webroot, ".status.tmp")
            with open(tmp, "w") as f:
                json.dump(state, f)
            os.replace(tmp, os.path.join(webroot, "status.json"))
        else:
            quiet += 0.25
            # channel-hop: this run went quiet; if a newer run is live,
            # follow it instead (started without a named workspace only)
            if hop and quiet > 10.0:
                ws = newest_workspace()
                nl = ws and os.path.join(ws, "run.log")
                if nl and nl != log_path:
                    log_path, pos, quiet = nl, 0, 0.0
                    state["test"] = os.path.basename(ws).split(".")[0]
                    # tell progress.json the live view moved segments
                    if live_ref is not None:
                        live_ref["test"] = state["test"]
                    state["frame"], state["pad"] = 0, "-"
                    state["exact"] = False
                    state["notes"] = [f"— hopped to {state['test']} —"]
        time.sleep(0.25)


def active_issues():
    """Open issues labelled ACTIVE_LABEL, grouped by milestone: the list of
    {"title", "url", "issues": [{"n", "title", "url"}]} the grid page shows
    at its top.  Read with `gh api` (its own login) from the viewer's slow
    loop, never per page load."""
    r = subprocess.run(
        ["gh", "api", "repos/{owner}/{repo}/issues?state=open&per_page=100"
         f"&labels={ACTIVE_LABEL}"],
        cwd=ROOT, capture_output=True, text=True, timeout=60)
    if r.returncode:
        raise RuntimeError((r.stderr or r.stdout).strip()[:200])
    groups = {}
    for i in json.loads(r.stdout):
        if "pull_request" in i:
            continue
        m = i.get("milestone") or {}
        g = groups.setdefault(m.get("title") or "", {
            "title": m.get("title") or "no milestone",
            "url": m.get("html_url"), "issues": []})
        g["issues"].append({"n": i["number"], "title": i["title"],
                            "url": i["html_url"]})
    # v0.29 before v0.30 before "no milestone"
    key = lambda t: (t == "", [int(x) if x.isdigit() else x
                               for x in re.split(r"(\d+)", t)])
    out = [groups[t] for t in sorted(groups, key=key)]
    for g in out:
        g["issues"].sort(key=lambda i: i["n"])
    return out


def weekly_quota():
    """The account's weekly all-models usage, as Claude Code's own /usage
    reports it: `claude -p /usage` is a local command (no model turn, no
    tokens) whose stream-json carries the plan-usage endpoint's structured
    limits.  Returns {"percent", "resets_at", "session_percent",
    "session_resets_at"}."""
    # A systemd unit's PATH has neither the Linux installer's ~/.local/bin
    # nor Homebrew's bin; look in both.
    exe = shutil.which("claude") or next(
        (p for p in (os.path.expanduser("~/.local/bin/claude"),
                     "/opt/homebrew/bin/claude") if os.path.exists(p)),
        "claude")
    # Without the CLAUDE* variables of the session that started live.py: a
    # child of a session reports no limits once that session moves on (the
    # banner read "16 hrs old" on 2026-11-07 while a clean run read 75%).
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE")}
    r = subprocess.run([exe, "-p", "/usage", "--output-format", "stream-json",
                        "--verbose"], cwd=ROOT, capture_output=True, text=True,
                       timeout=90, stdin=subprocess.DEVNULL, env=env)
    for line in r.stdout.splitlines():
        try:
            j = json.loads(line)
        except ValueError:
            continue
        lim = {l.get("kind"): l for l in
               ((j.get("usage_report") or {}).get("rate_limits") or {})
               .get("limits", [])}
        if "weekly_all" in lim:
            w, s = lim["weekly_all"], lim.get("session") or {}
            return {"percent": w.get("percent"), "resets_at": w.get("resets_at"),
                    "session_percent": s.get("percent"),
                    "session_resets_at": s.get("resets_at")}
    raise RuntimeError(f"no weekly_all limit in claude -p /usage "
                       f"(rc {r.returncode}): {r.stderr.strip()[:160]}")


def label_active(numbers, on):
    """--active / --inactive: add or remove ACTIVE_LABEL on these issues."""
    rc = 0
    for n in numbers:
        r = subprocess.run(["gh", "issue", "edit", str(n),
                            "--add-label" if on else "--remove-label",
                            ACTIVE_LABEL], cwd=ROOT)
        rc = rc or r.returncode
    return rc


def place(n, port, who=None):
    """--place N [--claim WHO]: the running viewer's placement.json, read for
    N emulators.  With --claim, the N are also held for WHO (placement.py's
    CLAIM_SEC, or until they show up running), so a parallel --place does
    not hand out the same room."""
    import urllib.request
    try:
        with urllib.request.urlopen(
                f"http://127.0.0.1:{port}/placement.json", timeout=5) as r:
            p = json.load(r)
    except Exception as e:
        sys.exit(f"no placement: is live.py running on port {port}? ({e})")
    if who:
        worktree_roots()
        take = _placement().claim(os.path.join(
            _TREES["main"], "build", "placement-claims.jsonl"), p, n, who)
    else:
        take = _placement().fill(p["machines"])["order"][:n]
    counts = collections.Counter(take)   # keeps the fill order
    got = ", ".join(f"{m} {c}" for m, c in counts.items()) or "nowhere"
    print(f"place {n}: {got}  (fill order {', '.join(p['prefer'])}"
          + (f"; claimed for {who}" if who else "") + ")")
    if n > len(take):
        print(f"  only {len(take)} have room now; the other {n - len(take)} "
              "would only queue for a slot: start them later or elsewhere")
    for m in p["machines"]:
        if "room" not in m:
            print(f"  {m['name']}: {'down' if not m['up'] else 'no slots'}")
            continue
        reason = _placement().power_source.blocked(m.get("power"), time.time())
        if reason:
            print(f"  {m['name']}: room 0 ({reason}; {m['active']} running)")
            continue
        if "settling" in m:    # back from sleep: no room until it stays up
            print(f"  {m['name']}: room 0 (settling, {m['settling']} s more)")
            continue
        held = f" - claimed {m['claimed']}" if "claimed" in m else ""
        print(f"  {m['name']}: room {m['room']} = slots {m['peak']} - "
              f"{m['active']} running{held} (load {m['load1']}, "
              f"{m['ncpu']} cores)")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("workspace", nargs="?", help="a build/test-runs/<ws> dir "
                    "(default: the one with the newest run.log)")
    ap.add_argument("--port", type=int, default=8611)
    ap.add_argument("--bind", default="127.0.0.1", metavar="ADDR",
                    help="address to serve on; 0.0.0.0 lets a phone on the "
                    "same network open http://<this mac>.local:PORT/")
    ap.add_argument("--peer", action="append", default=[], metavar="HOST[:PATH]",
                    help="also show this machine's workers, over ssh (repo at "
                    "~/ot6 there unless :PATH); repeatable")
    ap.add_argument("--place", type=int, metavar="N",
                    help="ask the running viewer (on --port) where the next N "
                    "emulators should go, and exit")
    ap.add_argument("--claim", metavar="WHO",
                    help="with --place: hold those emulators for WHO for a "
                    "couple of minutes, so parallel callers do not double-book; "
                    "a repeat --claim by the same WHO replaces its hold")
    ap.add_argument("--active", type=int, nargs="+", metavar="ISSUE",
                    help=f"label these issues '{ACTIVE_LABEL}' (an agent is on "
                    "them; the grid page lists them) and exit")
    ap.add_argument("--inactive", type=int, nargs="+", metavar="ISSUE",
                    help=f"remove the '{ACTIVE_LABEL}' label and exit")
    ap.add_argument("--emit", action="store_true", help=argparse.SUPPRESS)
    args = ap.parse_args()
    if args.active or args.inactive:
        return (label_active(args.active or [], True)
                or label_active(args.inactive or [], False))
    if args.emit:     # the far end of a --peer connection
        return emit()
    if args.place is not None:
        return place(args.place, args.port, args.claim)

    ws = os.path.abspath(args.workspace) if args.workspace else newest_workspace()
    log = os.path.join(ws, "run.log") if ws else None
    test = os.path.basename(ws).split(".")[0] if ws else None

    # The webroot is stable, outside any run workspace: workspaces are
    # deleted when their run succeeds, and a server rooted inside one dies
    # with it.
    webroot = os.path.join(ROOT, "build", "live")
    os.makedirs(webroot, exist_ok=True)
    write_pages(webroot)

    stop = threading.Event()
    # shared so the progress scan can flag the one edge follow() is tailing
    # (updated on channel-hop); starts on the workspace main() picked
    live_ref = {"test": test}
    threading.Thread(target=follow,
                     args=(log, webroot, test, stop, args.workspace is None,
                           live_ref),
                     daemon=True).start()
    board = Board(webroot, [HOST] + [peer_name(p) for p in args.peer])
    threading.Thread(target=local_thread, args=(board, stop, live_ref),
                     daemon=True).start()
    for p in args.peer:
        threading.Thread(target=peer_thread, args=(board, p, stop),
                         daemon=True).start()

    # The grid asks for every tile's picture at once.  socketserver's listen
    # backlog is 5, so a burst of 25 connections reset most of them and the
    # tiles showed broken images (reproduced in Chromium: 14 of 24 tiles
    # broken, 221 ERR_CONNECTION_RESET / ERR_SOCKET_NOT_CONNECTED in 60 s).
    class Server(ThreadingHTTPServer):
        request_queue_size = 256
        daemon_threads = True
    class Handler(SimpleHTTPRequestHandler):
        protocol_version = "HTTP/1.1"   # keep-alive: fewer connections
        def log_message(self, *a):      # quiet: one line per tile per second
            pass
    httpd = Server((args.bind, args.port), partial(Handler, directory=webroot))
    # a plain kill runs the cleanup below too (the ssh children)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    url_host = (socket.gethostname().split(".")[0] + ".local"
                if args.bind == "0.0.0.0" else args.bind)
    print(f"live: http://{url_host}:{args.port}/  (test {test}, log {log}, "
          f"machines {', '.join(board.names)})")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop.set()
        for p in list(board.procs.values()):   # the ssh children
            p.kill()


if __name__ == "__main__":
    sys.exit(main())
