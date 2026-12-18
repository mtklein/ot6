#!/usr/bin/env python3
"""lab_dragons.py -- the World of Ruin boss plan's questions 7 and 8 (#561): the dragons' and Atma's shield counts.

    python3 tools/tests/lab_dragons.py roms                 # the variant ROMs, from build/ot6.sfc
    python3 tools/tests/lab_dragons.py compose              # the lab scripts, from the line's generators
    python3 tools/tests/lab_dragons.py run ARM... [--shifts 0,3,...] [-j 6]
    python3 tools/tests/lab_dragons.py tally [ARM...]

The method and the tool are unit I's (lab_statues.py, branch wt/v063-statues), widened to nine bodies.

An arm is <boss>@<count>: ice@8, red@6, atma@11; the Storm Dragon's arms name the cap of its growing gauge when it
has one (storm@10g14, today's: 10 growing by two at each recovery to 14) and are flat otherwise (storm@8: 8, cap 8,
so the gauge never grows).  A run plays the boss's own leg from its stored parent -- the graph's capture in
build/checkpoints/<key> (Continued), or for the Ice Dragon the graph's state icedragon_field (gen_wor_icedragon's
boot) -- on a ROM that differs from the tree's build/ot6.sfc in that one boss's count byte (Ot6ShieldTbl's row)
and, for the Storm Dragon, its cap in Ot6GrowTbl, with one attempt (OT6_RETRIES=1) at one boot shift
(OT6_SEED_SHIFT).  The leg is the line's: its walk, care, dress and fight driver.  The only addition is a monitor
that reads, never writes: the battle key at every battle's seed store, and while a measured boss's formation is up,
its shields, Broken flag and HP when they change, each seated member's fall, and the party's and the monsters'
actions so far (H.afterActionEnd), as `[lab]` lines.  The run stops (emu.stop, no verdict) once the arm's boss's
battle has closed: nothing after it is measured.

A shield count changes nothing before its boss, so one shift meets the same battle key in every arm of a boss:
the arms pair key by key.  Outcomes are counted by distinct battle key (docs/TESTING.md).

The Gold and Skull Dragons share a leg (gen_wor_kt_guardian: party 3's Skull Dragon, then party 2's Gold Dragon).
Today's ROM measures both in one run (gold@6, which stops after the Gold Dragon); skull@6 reads those runs.

Nothing is published (OT6_NO_PUBLISH); logs go to build/attempts/wt/v063-dragons/runs/<arm>/.
"""
import argparse
import concurrent.futures
import gzip
import hashlib
import math
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EVID = ROOT / "build/attempts/wt/v063-dragons"
LAB = ROOT / "build/lab/v063-dragons"
ROMS = LAB / "rom"
LUA = LAB / "lua"
DBG = ROOT / "ff6/rom/ff6-en.dbg"

# boss -> (generator, its boot: a checkpoint key or "state:<file>", species, formation, today's count)
BOSSES = {
    "storm": ("gen_wor_storm", "wor-mtzozo-v1", 0x14B, 0x16F, 10),
    "ice": ("gen_wor_icedragon", "state:icedragon_field", 0x149, 0x16E, 6),
    "white": ("gen_wor_tower", "wor-tower-v1", 0x024, 0x1E1, 6),
    "red": ("gen_wor_locke", "wor-phoenix-v1", 0x153, 0x174, 8),
    "dirt": ("gen_wor_opera", "wor-ebot-v1", 0x14C, 0x170, 6),
    "blue": ("gen_wor_ancient", "wor-doma-v1", 0x152, 0x173, 6),
    "skull": ("gen_wor_kt_guardian", "wor-kt-atma-v1", 0x151, 0x172, 6),
    "gold": ("gen_wor_kt_guardian", "wor-kt-atma-v1", 0x150, 0x171, 6),
    "atma": ("gen_wor_kt_atma", "wor-kt-inferno-v1", 0x17D, 0x1E2, 10),
}
STORM_TODAY_CAP = 14
TODAY_ARM = {b: (f"{b}@{t}g{STORM_TODAY_CAP}" if b == "storm" else f"{b}@{t}") for b, (_, _, _, _, t) in BOSSES.items()}
# runs shared: today's Skull Dragon is measured in today's Gold Dragon runs (one ROM, one leg, gold after skull)
SHARED = {"skull@6": "gold@6"}

MONITOR = r'''
-- ---- lab_dragons.py's monitor (reads only): every battle's key at its seed store; while a measured boss's formation
-- is up, its shields, Broken flag and HP when they change, each seated member's fall, and the actions so far, party
-- (entity offset < 8) and monsters, counted at Ot6ActionEnd's return (H.afterActionEnd).  Once the arm's own boss's
-- battle has closed, the run stops: nothing after it is measured.
do
  local LAB_BOSSES = { %(bosses)s }
  local LAB_STOP = %(stop)s
  local on, f0, last, pa, ma, gone, sp, slot, hp0 = false, 0, nil, 0, 0, 0, nil, 0, {}
  local seedAt = H.seedStoreAddr()
  emu.addMemoryCallback(function()
    H.log(string.format("[lab] key be%%02X-g%%04X f%%d", emu.getState()["cpu.a"] & 0xff, H.readWord(0x11e0), H.frame))
  end, emu.callbackType.exec, seedAt, seedAt)
  H.afterActionEnd(function(x) if on then if x < 8 then pa = pa + 1 else ma = ma + 1 end end end)
  local function which()
    for s = 0, 5 do
      local w = H.readWord(H.FORMATION + s * 2)
      if LAB_BOSSES[w] then return w, s end
    end
  end
  emu.addEventCallback(function()
    local up = H.battleLoadStarted() and H.formationHas(LAB_BOSSES)
    if up and not on then
      sp, slot = which()
      if not sp then return end
      on, f0, last, pa, ma, gone = true, H.frame, nil, 0, 0, 0
      for i = 0, 3 do hp0[i] = H.readWord(H.BATTLE_HP + i * 2) end
      H.log(string.format("[lab] open f%%d species $%%03X slot %%d shields %%d/%%d hp %%d", H.frame, sp, slot,
        H.readByte(0x3E40 + slot * 2), H.readByte(0x3E41 + slot * 2), H.readWord(0x3BFC + slot * 2)))
    end
    if on and not up then
      gone = gone + 1
      if gone >= 120 then
        on = false
        H.log(string.format("[lab] close species $%%03X f+%%d pa %%d ma %%d", sp, H.frame - f0 - gone, pa, ma))
        if sp == LAB_STOP then
          H.log("[lab] stop: the arm's boss is done; nothing after it is measured (no verdict)")
          emu.stop(0)
        end
      end
      return
    end
    if on then
      gone = 0
      for i = 0, 3 do
        local h = H.readWord(H.BATTLE_HP + i * 2)
        if h == 0 and hp0[i] and hp0[i] > 0 and hp0[i] < 10000 then
          H.log(string.format("[lab] fell f+%%d seat %%d", H.frame - f0, i))
        end
        hp0[i] = h
      end
      local o = slot * 2
      local sh, mx, brk, hp = H.readByte(0x3E40 + o), H.readByte(0x3E41 + o), H.readByte(0x3E90 + o), H.readWord(0x3BFC + o)
      local s = string.format("%%d/%%d/%%d", sh, mx, brk ~= 0 and 1 or 0)
      if s ~= last then
        last = s
        H.log(string.format("[lab] f+%%d shields %%d/%%d broken %%d hp %%d pa %%d ma %%d", H.frame - f0, sh, mx,
          brk ~= 0 and 1 or 0, hp, pa, ma))
      end
    end
  end, emu.eventType.startFrame)
end
'''


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def sym(name):
    m = re.search(r'name="%s",[^\n]*?val=0x([0-9A-F]+)' % re.escape(name), DBG.read_text())
    if not m:
        sys.exit(f"{name}: not in {DBG}")
    return int(m.group(1), 16) & 0x3FFFFF   # HiROM: cpu address -> file offset


def rows(base):
    """species -> file offset of its Ot6ShieldTbl row (word species, byte count, byte flags; $ffff ends it)."""
    at, out = sym("Ot6ShieldTbl"), {}
    for _ in range(4096):
        sp = base[at] | base[at + 1] << 8
        if sp == 0xFFFF:
            return out
        out.setdefault(sp, at)
        at += 4
    sys.exit("Ot6ShieldTbl: no end")


def grow_row(base):
    at = sym("Ot6GrowTbl")
    assert base[at] | base[at + 1] << 8 == BOSSES["storm"][2], "Ot6GrowTbl's first row is not the Storm Dragon's"
    assert base[at + 4] | base[at + 5] << 8 == 0xFFFF, "Ot6GrowTbl has more than the Storm Dragon's row"
    return at


def parse_arm(arm):
    b, n = arm.split("@")
    assert b in BOSSES, arm
    cap = None
    if "g" in n:
        n, cap = n.split("g")
        cap = int(cap)
    n = int(n)
    if b == "storm" and cap is None:
        cap = n                                 # flat: the cap at the count, so the gauge never grows
    assert cap is None or b == "storm", arm
    return b, n, cap


def rom_for(arm):
    return ROMS / f"{arm}.sfc"


def cmd_roms(a):
    base = (ROOT / "build/ot6.sfc").read_bytes()
    rr, g = rows(base), grow_row(base)
    for b, (_, _, sp, _, t) in BOSSES.items():
        if sp not in rr:
            sys.exit(f"{b}: species ${sp:03X} has no row")
        if base[rr[sp] + 2] != t:
            sys.exit(f"{b}: build/ot6.sfc's count is {base[rr[sp] + 2]}, want today's {t}")
    if base[g + 3] != STORM_TODAY_CAP or base[g + 2] != 2:
        sys.exit("the Storm Dragon's growth is not today's (step 2, cap 14)")
    ROMS.mkdir(parents=True, exist_ok=True)
    lines = [f"base build/ot6.sfc {sha(ROOT / 'build/ot6.sfc')}; Ot6ShieldTbl ${sym('Ot6ShieldTbl'):06X}, "
             f"Ot6GrowTbl ${g:06X}"]
    for arm in a.arms:
        bname, n, cap = parse_arm(arm)
        sp = BOSSES[bname][2]
        bb = bytearray(base)
        bb[rr[sp] + 2] = n
        if cap is not None:
            bb[g + 3] = cap
        diff = [i for i in range(len(bb)) if bb[i] != base[i]]
        assert all(i in (rr[sp] + 2, g + 3) for i in diff), diff
        out = rom_for(arm)
        out.write_bytes(bytes(bb))
        lines.append(f"{arm}: {bname} (${sp:03X}) row ${rr[sp]:06X} count {n}"
                     + (f", grow cap {cap}" if cap is not None else "")
                     + f"; {len(diff)} byte(s) differ ({', '.join('$%06X' % i for i in diff) or 'none'}); "
                     f"{out.relative_to(ROOT)} {sha(out)}")
    EVID.mkdir(parents=True, exist_ok=True)
    (EVID / "roms.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


def lua_for(boss):
    """the lab script for a boss: its leg, monitoring every boss the leg meets, stopping after this one."""
    return LUA / f"lab_{BOSSES[boss][0]}_{boss}.lua"


def cmd_compose(a):
    LUA.mkdir(parents=True, exist_ok=True)
    for b, (gen, _, sp, _, _) in BOSSES.items():
        src = (ROOT / f"tools/tests/{gen}.lua").read_text()
        same = [s for (g2, _, s, _, _) in BOSSES.values() if g2 == gen]
        mon = MONITOR % dict(bosses=", ".join(f"[0x{s:03X}] = true" for s in same), stop=f"0x{sp:03X}")
        out, done = [], False
        for line in src.splitlines(keepends=True):
            out.append(line)
            if not done and "dofile(" in line and "lib/ot6.lua" in line:
                out.append(mon)
                done = True
        assert done, gen
        p = lua_for(b)
        p.write_text("".join(out))
        print(f"{p.relative_to(ROOT)} <- tools/tests/{gen}.lua ({sha(ROOT / f'tools/tests/{gen}.lua')[:12]})")


DONE = re.compile(r"^\[ot6\] (PASS \(frame|FAIL: |\[lab\] stop)", re.M)


def run_one(arm, shift):
    b, n, cap = parse_arm(arm)
    gen, boot, _, _, _ = BOSSES[b]
    d = EVID / "runs" / arm
    d.mkdir(parents=True, exist_ok=True)
    log = d / f"s{shift:02d}.log"
    if log.exists() and DONE.search(log.read_text(errors="replace")):
        return f"{arm} s{shift}: kept"
    art = LAB / "art" / arm / f"s{shift:02d}"
    art.mkdir(parents=True, exist_ok=True)
    env = {k: v for k, v in os.environ.items()
           if k not in ("OT6_LEVERS", "OT6_POLICY", "OT6_POLICY_FORMS", "OT6_SRAM_CHECKPOINT")}
    env.update({
        "OT6_ROM": str(rom_for(arm)),
        "OT6_SEED_SHIFT": str(shift),
        "OT6_RETRIES": "1",
        "OT6_NO_PUBLISH": "1",
        "OT6_ARTIFACT_DIR": str(art),
        "OT6_WORKER": f"dragons_{arm.replace('@', '_')}_{shift:02d}",
    })
    if not boot.startswith("state:"):
        env["OT6_SRAM_CHECKPOINT"] = f"build/checkpoints/{boot}"
    with open(d / f"s{shift:02d}.out", "w") as out:
        rc = subprocess.run(["sh", "tools/tests/run.sh", str(lua_for(b).relative_to(ROOT)), str(log)],
                            cwd=ROOT, env=env, stdout=out, stderr=subprocess.STDOUT).returncode
    return f"{arm} s{shift}: rc={rc}"


def cmd_run(a):
    shifts = [int(x) for x in a.shifts.split(",")]
    for arm in a.arms:
        assert arm not in SHARED, f"{arm} is measured in {SHARED[arm]}'s runs"
        assert rom_for(arm).exists(), f"{rom_for(arm)}: run `roms` first"
    jobs = [(arm, k) for arm in a.arms for k in shifts]
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.j) as ex:
        for r in ex.map(lambda t: run_one(*t), jobs):
            print(r, flush=True)


# ------------------------------------------------------------------------------------------------- tally --
KEY = re.compile(r"^\[ot6\] \[lab\] key (be[0-9A-F]{2}-g([0-9A-F]{4}))")
OPEN = re.compile(r"^\[ot6\] \[lab\] open f(\d+) species \$([0-9A-F]{3}) slot (\d) shields (\d+)/(\d+) hp (\d+)")
STEP = re.compile(r"^\[ot6\] \[lab\] f\+(\d+) shields (\d+)/(\d+) broken (\d) hp (\d+) pa (\d+) ma (\d+)")
CLOSE = re.compile(r"^\[ot6\] \[lab\] close species \$([0-9A-F]{3}) f\+(-?\d+) pa (\d+) ma (\d+)")
FELL = re.compile(r"^\[ot6\] \[lab\] fell f\+(\d+) seat (\d)")
OUTCOME = re.compile(r"^\[ot6\] .*\[outcome\] battle \$([0-9A-F]{3}) (\w+(?: \w+)?) after (\d+) ticks")
PASS = re.compile(r"^\[ot6\] PASS \(frame")
FAIL = re.compile(r"^\[ot6\] FAIL: (.*)")


def read_lines(p):
    op = gzip.open if str(p).endswith(".gz") else open
    with op(p, "rt", errors="replace") as f:
        return [ln.rstrip("\n") for ln in f if ln.startswith("[ot6] ")]


def parse_run(p, species, form):
    """One run, one boss: its battle key, how it ended, falls, breaks, the first break, length."""
    r = dict(log=str(p), key=None, result=None, deaths=0, breaks=0, first=None, ticks=None, opened=False,
             verdict=None, why="", min_sh=None, mx=None, frames=None, pa=None, ma=None)
    lastkey, inside, broken = None, False, 0
    for ln in read_lines(p):
        m = KEY.match(ln)
        if m:
            lastkey = (m.group(1), int(m.group(2), 16))
            continue
        m = OPEN.match(ln)
        if m:
            if int(m.group(2), 16) != species:
                inside = False
                continue
            r["opened"], inside, broken = True, True, 0
            r["key"] = lastkey[0] if lastkey and lastkey[1] == form else None
            r["mx"], r["min_sh"] = int(m.group(5)), int(m.group(4))
            continue
        if inside:
            m = STEP.match(ln)
            if m:
                f, sh, mx, brk, hp, pa, ma = map(int, m.groups())
                r["min_sh"] = min(r["min_sh"], sh)
                r["mx"] = max(r["mx"], mx)
                if brk and not broken:
                    r["breaks"] += 1
                    if r["first"] is None:
                        r["first"] = dict(frame=f, pa=pa, ma=ma, hp=hp)
                broken = brk
                continue
            if FELL.match(ln):
                r["deaths"] += 1
                continue
            m = OUTCOME.match(ln)
            if m and int(m.group(1), 16) == form:
                r["result"], r["ticks"] = m.group(2), int(m.group(3))
                continue
            m = CLOSE.match(ln)
            if m:
                inside = False
                r["frames"], r["pa"], r["ma"] = int(m.group(2)), int(m.group(3)), int(m.group(4))
                continue
        if PASS.match(ln):
            r["verdict"] = "PASS"
        m = FAIL.match(ln)
        if m:
            r["verdict"], r["why"] = "FAIL", m.group(1)[:160]
    if r["opened"] and r["result"] is None:
        r["result"] = "LOST" if r["verdict"] == "FAIL" else "?"
    return r


def wilson(k, n, z=1.96):
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def median(xs):
    xs = sorted(xs)
    if not xs:
        return None
    m = len(xs) // 2
    return xs[m] if len(xs) % 2 else (xs[m - 1] + xs[m]) / 2


def mean_ci(xs):
    """mean and a 95% interval (t, normal approximation for n >= 30); '-' when too few."""
    n = len(xs)
    if n < 2:
        return f"{xs[0] if xs else '-'}"
    mu = sum(xs) / n
    sd = math.sqrt(sum((x - mu) ** 2 for x in xs) / (n - 1))
    t = {2: 12.71, 3: 4.30, 4: 3.18, 5: 2.78, 6: 2.57, 7: 2.45, 8: 2.36, 9: 2.31, 10: 2.26, 11: 2.23, 12: 2.20,
         13: 2.18, 14: 2.16, 15: 2.14, 16: 2.13, 17: 2.12, 18: 2.11, 19: 2.10, 20: 2.09}.get(n, 2.05 if n < 30 else 1.96)
    h = t * sd / math.sqrt(n)
    return f"{mu:.1f} [{mu - h:.1f}, {mu + h:.1f}]"


def arm_runs(arm):
    b, _, _ = parse_arm(arm)
    _, _, sp, form, _ = BOSSES[b]
    d = EVID / "runs" / SHARED.get(arm, arm)
    return [parse_run(p, sp, form) for p in sorted(d.glob("s*.log"))] if d.exists() else []


def summarize(arm, runs, out):
    fought = [r for r in runs if r["opened"] and r["key"]]
    nofight = [r for r in runs if not (r["opened"] and r["key"])]
    bykey = {}
    for r in fought:
        bykey.setdefault(r["key"], []).append(r)
    first = {k: v[0] for k, v in bykey.items()}   # one outcome a key: the lowest shift that met it
    won = sum(1 for r in first.values() if r["result"] == "WON")
    nk = len(first)
    lo, hi = wilson(won, nk)
    deaths = [r["deaths"] for r in first.values()]
    brk = [r["breaks"] for r in first.values()]
    fb = [r["first"]["pa"] for r in first.values() if r["first"]]
    fbm = [r["first"]["ma"] for r in first.values() if r["first"]]
    fbf = [r["first"]["frame"] for r in first.values() if r["first"]]
    never = sum(1 for r in first.values() if not r["first"])
    wt = [r["ticks"] for r in first.values() if r["result"] == "WON" and r["ticks"]]
    wf = [r["frames"] for r in first.values() if r["result"] == "WON" and r["frames"]]
    wpa = [r["pa"] for r in first.values() if r["result"] == "WON" and r["pa"] is not None]
    p = won / nk if nk else 0
    out.append(f"{arm}: runs {len(runs)}, fought {len(fought)}, distinct keys {nk} "
               f"(repeats {len(fought) - nk}); no boss met in {len(nofight)}")
    out.append(f"  won {won} of {nk} keys = {p:.2f}, 95% Wilson [{lo:.2f}, {hi:.2f}]; "
               f"win within two attempts (independent draws) {1 - (1 - p) ** 2:.2f} "
               f"[{1 - (1 - lo) ** 2:.2f}, {1 - (1 - hi) ** 2:.2f}]")
    out.append(f"  falls over keys {sum(deaths)} (a fight: mean {mean_ci(deaths)}, max {max(deaths) if deaths else '-'}); "
               f"in won fights {sum(r['deaths'] for r in first.values() if r['result'] == 'WON')}; "
               f"fights with a fall {sum(1 for x in deaths if x)}")
    out.append(f"  breaks a fight: mean {mean_ci(brk)}, total {sum(brk)}; never broken {never} of {nk}")
    out.append(f"  first break: party actions mean {mean_ci(fb)}, median {median(fb)} (range "
               f"{min(fb) if fb else '-'}-{max(fb) if fb else '-'}); boss actions median {median(fbm)}; "
               f"frames median {median(fbf)}")
    out.append(f"  won fights: ticks mean {mean_ci(wt)}, median {median(wt)}; frames median {median(wf)}; "
               f"party actions mean {mean_ci(wpa)}")
    for r in nofight:
        out.append(f"  no fight: {Path(r['log']).name}: {r['verdict']} {r['why']}")
    return dict(arm=arm, keys=first, won=won, nk=nk, p=p)


def sign_p(g, l):
    m = g + l
    if not m:
        return 1.0
    return min(1.0, 2 * sum(math.comb(m, i) for i in range(0, min(g, l) + 1)) / 2 ** m)


def wilcoxon_p(diffs):
    """two-sided Wilcoxon signed-rank p, normal approximation (zeros dropped); None when fewer than 6 nonzero."""
    d = [x for x in diffs if x]
    n = len(d)
    if n < 6:
        return None
    order = sorted(range(n), key=lambda i: abs(d[i]))
    ranks = [0.0] * n
    i = 0
    while i < n:
        j = i
        while j + 1 < n and abs(d[order[j + 1]]) == abs(d[order[i]]):
            j += 1
        for k in range(i, j + 1):
            ranks[order[k]] = (i + j) / 2 + 1
        i = j + 1
    w = sum(r for r, x in zip(ranks, d) if x > 0)
    mu = n * (n + 1) / 4
    sd = math.sqrt(n * (n + 1) * (2 * n + 1) / 24)
    z = (w - mu) / sd
    return math.erfc(abs(z) / math.sqrt(2))


def cmd_tally(a):
    have = sorted(p.name for p in (EVID / "runs").iterdir()) if (EVID / "runs").exists() else []
    arms = a.arms or sorted(set(have) | {k for k, v in SHARED.items() if v in have})
    out, summ = [], {}
    for arm in arms:
        runs = arm_runs(arm)
        summ[arm] = summarize(arm, runs, out)
        out.append("  per run: " + "; ".join(
            f"{Path(r['log']).stem} {r['key'] or '-'} {r['result'] or '-'} d{r['deaths']} b{r['breaks']}"
            + (f" fb{r['first']['pa']}" if r["first"] else " fb-") for r in runs))
        out.append("")
    for arm, x in sorted(summ.items()):
        b, _, _ = parse_arm(arm)
        t = summ.get(TODAY_ARM[b])
        if not t or arm == TODAY_ARM[b]:
            continue
        common = sorted(set(x["keys"]) & set(t["keys"]))
        gain = [k for k in common if x["keys"][k]["result"] == "WON" and t["keys"][k]["result"] != "WON"]
        loss = [k for k in common if x["keys"][k]["result"] != "WON" and t["keys"][k]["result"] == "WON"]
        dd = [x["keys"][k]["deaths"] - t["keys"][k]["deaths"] for k in common]
        both = [k for k in common if x["keys"][k]["result"] == "WON" and t["keys"][k]["result"] == "WON"
                and x["keys"][k]["ticks"] and t["keys"][k]["ticks"]]
        dt = [x["keys"][k]["ticks"] - t["keys"][k]["ticks"] for k in both]
        fbk = [k for k in common if x["keys"][k]["first"] and t["keys"][k]["first"]]
        dfb = [x["keys"][k]["first"]["pa"] - t["keys"][k]["first"]["pa"] for k in fbk]
        wd, wt_, wf = wilcoxon_p(dd), wilcoxon_p(dt), wilcoxon_p(dfb)
        fmt = lambda v: "n/a" if v is None else f"{v:.3f}"
        out.append(f"PAIR {arm} vs {TODAY_ARM[b]}: common keys {len(common)}; wins "
                   f"{sum(1 for k in common if x['keys'][k]['result'] == 'WON')} vs "
                   f"{sum(1 for k in common if t['keys'][k]['result'] == 'WON')}; flips to win {len(gain)} "
                   f"{gain}, to loss {len(loss)} {loss}; sign test p={sign_p(len(gain), len(loss)):.3f}")
        out.append(f"  falls a key: mean difference {mean_ci(dd)} (more {sum(1 for v in dd if v > 0)}, fewer "
                   f"{sum(1 for v in dd if v < 0)}, same {sum(1 for v in dd if v == 0)}); Wilcoxon p={fmt(wd)}")
        out.append(f"  ticks, keys won in both ({len(both)}): mean difference {mean_ci(dt)}; Wilcoxon p={fmt(wt_)}")
        out.append(f"  party actions to the first break, keys broken in both ({len(fbk)}): mean difference "
                   f"{mean_ci(dfb)}; Wilcoxon p={fmt(wf)}")
    text = "\n".join(out) + "\n"
    print(text)
    if not a.arms:
        (EVID / "tally.txt").write_text(text)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("roms")
    r.add_argument("arms", nargs="+")
    sub.add_parser("compose")
    r = sub.add_parser("run")
    r.add_argument("arms", nargs="+")
    r.add_argument("--shifts", default=",".join(str(k) for k in range(0, 60, 3)))
    r.add_argument("-j", type=int, default=6)
    r = sub.add_parser("tally")
    r.add_argument("arms", nargs="*")
    a = ap.parse_args()
    {"roms": cmd_roms, "compose": cmd_compose, "run": cmd_run, "tally": cmd_tally}[a.cmd](a)


if __name__ == "__main__":
    main()
