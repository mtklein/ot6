#!/usr/bin/env python3
"""lab_statues.py -- unit I of the World of Ruin boss plan (#561): the three statues' shield counts.

    python3 tools/tests/lab_statues.py roms                 # the variant ROMs, from build/ot6.sfc
    python3 tools/tests/lab_statues.py compose              # the lab scripts, from the line's generators
    python3 tools/tests/lab_statues.py run ARM... [--shifts 0,3,...] [-j 6]
    python3 tools/tests/lab_statues.py tally [ARM...]

An arm is <statue>@<count>: doom@10, goddess@8, poltergeist@12.  A run plays the statue's own leg
(gen_wor_kt_doom, _goddess, _poltergeist) from its stored parent, the graph's capture in
build/checkpoints/ (wor-kt-guardian-v1, wor-kt-poltergeist-v1, wor-kt-doom-v1), on a ROM that differs
from the tree's build/ot6.sfc in the three statues' shield bytes only (ot6_hud.asm's rows for $0127,
$0128, $0129), with one attempt (OT6_RETRIES=1) at one boot shift (OT6_SEED_SHIFT).  The leg is the
line's: its walk, its field care, its dress and (the Poltergeist) its bench's training lap, then the
statue with the line's fight driver.  The only addition is a monitor that reads, never writes: once a
frame while a statue's formation is up it logs the statue's shields, its Broken flag and HP when they
change, with the party's and the monsters' actions so far (H.afterActionEnd), as `[statue]` lines.

The shift moves the whole leg (its random battles too), and a shield count changes nothing before the
statue, so one shift meets the same battle key ($be at the open and the formation) in every arm of a
statue: the arms pair key by key.  Outcomes are counted by distinct battle key (docs/TESTING.md).

Nothing is published (OT6_NO_PUBLISH); logs go to build/attempts/wt/v063-statues/runs/<arm>/.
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
EVID = ROOT / "build/attempts/wt/v063-statues"
LAB = ROOT / "build/lab/v063-statues"
ROMS = LAB / "rom"
LUA = LAB / "lua"

# statue -> (generator, the parent checkpoint it Continues, species, formation)
STATUES = {
    "doom": ("gen_wor_kt_doom", "wor-kt-guardian-v1", 0x127, 0x1D4),
    "goddess": ("gen_wor_kt_goddess", "wor-kt-poltergeist-v1", 0x128, 0x1D5),
    "poltergeist": ("gen_wor_kt_poltergeist", "wor-kt-doom-v1", 0x129, 0x1D6),
}
TODAY = {"doom": 10, "goddess": 8, "poltergeist": 8}
# ot6_hud.asm's rows: .word $0127 / .byte 10, flags / .word $0128 / .byte 8, flags / .word $0129 / .byte 8, flags
ROW = re.compile(rb"\x27\x01(.).\x28\x01(.).\x29\x01(.).", re.S)
COUNT_AT = {"doom": 2, "goddess": 6, "poltergeist": 10}   # the count byte's offset from the row's start

MONITOR = r'''
-- ---- lab_statues.py's monitor (reads only): the statue's shields, Broken flag and HP when they change, and the
-- actions so far, party (entity offset < 8) and monsters, counted at Ot6ActionEnd's return (H.afterActionEnd).
do
  local STATUE = { [0x127] = true, [0x128] = true, [0x129] = true }
  local on, f0, last, pa, ma, gone = false, 0, nil, 0, 0, 0
  H.afterActionEnd(function(x) if on then if x < 8 then pa = pa + 1 else ma = ma + 1 end end end)
  emu.addEventCallback(function()
    local up = H.battleLoadStarted() and H.formationHas(STATUE)
    if up and not on then
      on, f0, last, pa, ma, gone = true, H.frame, nil, 0, 0, 0
      H.log(string.format("[statue] open f%d species $%03X shields %d/%d hp %d", H.frame,
        H.readWord(H.FORMATION), H.readByte(0x3E40), H.readByte(0x3E41), H.readWord(0x3BFC)))
    end
    if on and not up then
      gone = gone + 1
      if gone >= 120 then
        on = false
        H.log(string.format("[statue] close f+%d pa %d ma %d", H.frame - f0 - gone, pa, ma))
      end
      return
    end
    if on then
      gone = 0
      local sh, mx, brk, hp = H.readByte(0x3E40), H.readByte(0x3E41), H.readByte(0x3E90), H.readWord(0x3BFC)
      local s = string.format("%d/%d/%d", sh, mx, brk ~= 0 and 1 or 0)
      if s ~= last then
        last = s
        H.log(string.format("[statue] f+%d shields %d/%d broken %d hp %d pa %d ma %d", H.frame - f0, sh, mx,
          brk ~= 0 and 1 or 0, hp, pa, ma))
      end
    end
  end, emu.eventType.startFrame)
end
'''


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def cmd_roms(a):
    base = (ROOT / "build/ot6.sfc").read_bytes()
    ms = list(ROW.finditer(base))
    if len(ms) != 1:
        sys.exit(f"the statues' rows: {len(ms)} matches in build/ot6.sfc, want 1")
    at = ms[0].start()
    have = {s: base[at + COUNT_AT[s]] for s in STATUES}
    if have != TODAY:
        sys.exit(f"build/ot6.sfc's statue counts are {have}, want {TODAY}")
    ROMS.mkdir(parents=True, exist_ok=True)
    lines = [f"base build/ot6.sfc {sha(ROOT / 'build/ot6.sfc')} rows at ${at:06X}"]
    for n in a.counts:
        b = bytearray(base)
        for s in STATUES:
            b[at + COUNT_AT[s]] = n
        diff = [i for i in range(len(b)) if b[i] != base[i]]
        assert all(i - at in COUNT_AT.values() for i in diff), diff
        out = ROMS / f"c{n}.sfc"
        out.write_bytes(bytes(b))
        lines.append(f"c{n}: all three statues at {n}; {len(diff)} byte(s) differ "
                     f"({', '.join('$%06X' % i for i in diff) or 'none'}); {out.relative_to(ROOT)} {sha(out)}")
    EVID.mkdir(parents=True, exist_ok=True)
    (EVID / "roms.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


def cmd_compose(a):
    LUA.mkdir(parents=True, exist_ok=True)
    for s, (gen, _, _, _) in STATUES.items():
        src = (ROOT / f"tools/tests/{gen}.lua").read_text()
        out, done = [], False
        for line in src.splitlines(keepends=True):
            out.append(line)
            if not done and "dofile(" in line and "lib/ot6.lua" in line:
                out.append(MONITOR)
                done = True
        assert done, gen
        p = LUA / f"lab_{gen}.lua"
        p.write_text("".join(out))
        print(f"{p.relative_to(ROOT)} <- tools/tests/{gen}.lua ({sha(ROOT / f'tools/tests/{gen}.lua')[:12]})")


def parse_arm(arm):
    s, n = arm.split("@")
    assert s in STATUES, arm
    return s, int(n)


def run_one(statue, n, shift):
    gen, ckpt, _, _ = STATUES[statue]
    d = EVID / "runs" / f"{statue}@{n}"
    d.mkdir(parents=True, exist_ok=True)
    log = d / f"s{shift:02d}.log"
    if log.exists() and re.search(r"^\[ot6\] (PASS \(frame|FAIL: )", log.read_text(errors="replace"), re.M):
        return f"{statue}@{n} s{shift}: kept"
    art = LAB / "art" / f"{statue}@{n}" / f"s{shift:02d}"
    art.mkdir(parents=True, exist_ok=True)
    env = {k: v for k, v in os.environ.items() if k not in ("OT6_LEVERS", "OT6_POLICY", "OT6_POLICY_FORMS")}
    env.update({
        "OT6_ROM": str(ROMS / f"c{n}.sfc"),
        "OT6_SRAM_CHECKPOINT": f"build/checkpoints/{ckpt}",
        "OT6_SEED_SHIFT": str(shift),
        "OT6_RETRIES": "1",
        "OT6_NO_PUBLISH": "1",
        "OT6_ARTIFACT_DIR": str(art),
        "OT6_WORKER": f"statues_{statue}_{n}_{shift:02d}",
    })
    with open(d / f"s{shift:02d}.out", "w") as out:
        rc = subprocess.run(["sh", "tools/tests/run.sh", str((LUA / f"lab_{gen}.lua").relative_to(ROOT)), str(log)],
                            cwd=ROOT, env=env, stdout=out, stderr=subprocess.STDOUT).returncode
    return f"{statue}@{n} s{shift}: rc={rc}"


def cmd_run(a):
    shifts = [int(x) for x in a.shifts.split(",")]
    jobs = [(s, n, k) for arm in a.arms for (s, n) in [parse_arm(arm)] for k in shifts]
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.j) as ex:
        for r in ex.map(lambda t: run_one(*t), jobs):
            print(r, flush=True)


# ------------------------------------------------------------------------------------------------- tally --
KEY = re.compile(r"^\[ot6\] \[key\] battle key (be[0-9A-F]{2}-g([0-9A-F]{4}))")
OPEN = re.compile(r"^\[ot6\] \[statue\] open f(\d+) species \$([0-9A-F]{3}) shields (\d+)/(\d+) hp (\d+)")
STEP = re.compile(r"^\[ot6\] \[statue\] f\+(\d+) shields (\d+)/(\d+) broken (\d) hp (\d+) pa (\d+) ma (\d+)")
OUTCOME = re.compile(r"^\[ot6\] .*\[outcome\] battle \$([0-9A-F]{3}) (\w+(?: \w+)?) after (\d+) ticks")
DEATH = re.compile(r"^\[ot6\] .*\[death\] f\+(\d+) entity \d+ char (\d+)")
PASS = re.compile(r"^\[ot6\] PASS \(frame")
FAIL = re.compile(r"^\[ot6\] FAIL: (.*)")


def read_lines(p):
    op = gzip.open if str(p).endswith(".gz") else open
    with op(p, "rt", errors="replace") as f:
        return [ln.rstrip("\n") for ln in f if ln.startswith("[ot6] ")]


def parse_run(p, form):
    """One run: the statue's battle key, how it ended, deaths, breaks, first break."""
    r = dict(log=str(p), key=None, result=None, deaths=0, breaks=0, first=None, ticks=None, opened=False,
             verdict=None, why="", min_sh=None, mx=None, hp_at_first=None)
    lastkey, inside, broken = None, False, 0
    for ln in read_lines(p):
        m = KEY.match(ln)
        if m:
            lastkey = (m.group(1), int(m.group(2), 16))
            continue
        m = OPEN.match(ln)
        if m:
            r["opened"], inside, broken = True, True, 0
            r["key"] = lastkey[0] if lastkey and lastkey[1] == form else None
            r["mx"], r["min_sh"] = int(m.group(4)), int(m.group(3))
            continue
        if inside:
            m = STEP.match(ln)
            if m:
                f, sh, mx, brk, hp, pa, ma = map(int, m.groups())
                r["min_sh"] = min(r["min_sh"], sh)
                if brk and not broken:
                    r["breaks"] += 1
                    if r["first"] is None:
                        r["first"] = dict(frame=f, pa=pa, ma=ma, hp=hp)
                broken = brk
                continue
            m = DEATH.match(ln)
            if m:
                r["deaths"] += 1
                continue
            m = OUTCOME.match(ln)
            if m and int(m.group(1), 16) == form:
                r["result"], r["ticks"], inside = m.group(2), int(m.group(3)), False
                continue
            if ln.startswith("[ot6] [statue] close"):
                inside = False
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


def arm_rows(statue, n):
    form = STATUES[statue][3]
    d = EVID / "runs" / f"{statue}@{n}"
    runs = [parse_run(p, form) for p in sorted(d.glob("s*.log"))] if d.exists() else []
    return runs


def summarize(statue, n, runs, out):
    fought = [r for r in runs if r["opened"] and r["key"]]
    nofight = [r for r in runs if not (r["opened"] and r["key"])]
    bykey = {}
    for r in fought:
        bykey.setdefault(r["key"], []).append(r)
    # one outcome a key: the first run (by shift order) that met it; repeats are listed, not counted
    first = {k: v[0] for k, v in bykey.items()}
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
    p = won / nk if nk else 0
    out.append(f"{statue}@{n}: runs {len(runs)}, fought {len(fought)}, distinct keys {nk} "
               f"(repeats {len(fought) - nk}); no statue met in {len(nofight)}")
    out.append(f"  won {won} of {nk} keys = {p:.2f}, 95% Wilson [{lo:.2f}, {hi:.2f}]; "
               f"win within two attempts (independent draws) {1 - (1 - p) ** 2:.2f} "
               f"[{1 - (1 - lo) ** 2:.2f}, {1 - (1 - hi) ** 2:.2f}]")
    out.append(f"  deaths over keys {sum(deaths)} (a fight: median {median(deaths)}, max {max(deaths) if deaths else '-'}); "
               f"in won fights {sum(r['deaths'] for r in first.values() if r['result'] == 'WON')}")
    out.append(f"  breaks a fight: median {median(brk)}, total {sum(brk)}; never broken {never} of {nk}")
    out.append(f"  first break: party actions median {median(fb)} (range {min(fb) if fb else '-'}-{max(fb) if fb else '-'}), "
               f"statue actions median {median(fbm)}, frames median {median(fbf)}")
    out.append(f"  won fights' ticks median {median(wt)}")
    for r in nofight:
        out.append(f"  no fight: {Path(r['log']).name}: {r['verdict']} {r['why']}")
    return dict(statue=statue, n=n, keys=first, won=won, nk=nk, p=p)


def cmd_tally(a):
    arms = a.arms or sorted(p.name for p in (EVID / "runs").iterdir())
    out, summ = [], {}
    for arm in arms:
        s, n = parse_arm(arm)
        runs = arm_rows(s, n)
        summ[(s, n)] = summarize(s, n, runs, out)
        out.append("  per run: " + "; ".join(
            f"{Path(r['log']).stem} {r['key'] or '-'} {r['result'] or '-'} d{r['deaths']} b{r['breaks']}"
            + (f" fb{r['first']['pa']}" if r["first"] else " fb-") for r in runs))
        out.append("")
    # pairs: each arm against the statue's today count, key by key
    for (s, n), x in sorted(summ.items()):
        t = summ.get((s, TODAY[s]))
        if not t or n == TODAY[s]:
            continue
        common = sorted(set(x["keys"]) & set(t["keys"]))
        gain = [k for k in common if x["keys"][k]["result"] == "WON" and t["keys"][k]["result"] != "WON"]
        loss = [k for k in common if x["keys"][k]["result"] != "WON" and t["keys"][k]["result"] == "WON"]
        m = len(gain) + len(loss)
        pv = min(1.0, 2 * sum(math.comb(m, i) for i in range(0, min(len(gain), len(loss)) + 1)) / 2 ** m) if m else 1.0
        out.append(f"PAIR {s}@{n} vs @{TODAY[s]}: common keys {len(common)}; wins {n}: "
                   f"{sum(1 for k in common if x['keys'][k]['result'] == 'WON')}, {TODAY[s]}: "
                   f"{sum(1 for k in common if t['keys'][k]['result'] == 'WON')}; flips to win {len(gain)}, "
                   f"to loss {len(loss)}; sign test p={pv:.3f}")
    text = "\n".join(out) + "\n"
    print(text)
    if not a.arms:
        (EVID / "tally.txt").write_text(text)


def cmd_keep(a):
    """Copy notes written in build/lab/v063-statues/ (PLAN.txt, HANDOVER.md) into the evidence directory."""
    EVID.mkdir(parents=True, exist_ok=True)
    for n in a.names:
        (EVID / n).write_bytes((LAB / n).read_bytes())
        print(f"{LAB / n} -> {EVID / n}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("roms")
    r.add_argument("--counts", type=lambda s: [int(x) for x in s.split(",")], default=[6, 8, 10, 12])
    sub.add_parser("compose")
    r = sub.add_parser("run")
    r.add_argument("arms", nargs="+")
    r.add_argument("--shifts", default=",".join(str(k) for k in range(0, 60, 3)))
    r.add_argument("-j", type=int, default=6)
    r = sub.add_parser("tally")
    r.add_argument("arms", nargs="*")
    r = sub.add_parser("keep")
    r.add_argument("names", nargs="+")
    a = ap.parse_args()
    {"roms": cmd_roms, "compose": cmd_compose, "run": cmd_run, "tally": cmd_tally, "keep": cmd_keep}[a.cmd](a)


if __name__ == "__main__":
    main()
