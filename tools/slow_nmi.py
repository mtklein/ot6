#!/usr/bin/env python3
"""Run the suites on a ROM whose NMI is a little longer.

    slow_nmi.py rom OUT.sfc DELAY
    slow_nmi.py run OUTDIR [-j N] [--rom ROM] DELAY... -- [test...]
    slow_nmi.py tally OUTDIR

A suite that reads RAM or the screen before the game has finished writing it
passes for as long as the write happens to come first.  v0.59's slightly
longer battle NMI turned two such suites red (b6665eee4) after a whole replay.
This finds them without one: it lengthens the NMI and asks every suite again.

DELAY is N, N scanlines more in every battle NMI (262 to a frame), or jN:SEED,
from 0 to N more, drawn per frame from SEED.  0 is the ROM as built, for the
comparison.  The time is spent at the NMI's end, after everything it sends to
the screen, so it takes from the main loop only: the main thread's every write
lands a little later within its frame, or in the next one.  A prefix puts it
elsewhere:
    e30, ej30:1   in the battle's NMI right after the screen, before it moves
                  the menus, the sprites and the pad's presses
    m1            at the field menu's NMI's end.  Its main loop turns the
                  windows' HDMA on as it wakes, at the latest 0.6 of a line
                  before the frame starts (the Equip pages), as the unmodified
                  game does, so the pictures themselves break: Config's at 2
    w8, wj8:1     on the field, at its NMI's end, and on the world map as its
                  main loop wakes.  This one tries the library's walking,
                  which reads the game at the frame's start: at 4 to 8 lines
                  some suites never arrive (control looks lost on a tile whose
                  trigger runs every frame), at 12 and 20 they do
The stub is in an empty bank and each site's `jsl` is repointed, so every
symbol stays where ff6-en.dbg has it and every saved state still loads.

`run` runs each test (a name or a .lua's path; default: every suite of
build.ninja, with its edge's environment) on each delay.  It publishes nothing.  Logs go to
OUTDIR/<delay>/<test>.log; a line per run to OUTDIR/<delay>.txt; a run already
there is not run again.  `tally` prints the tests not green on every delay.

A red here is a suspect and not yet a fault.  The frame the party acts on
moves, so fights are drawn differently too, and a suite that measures the
NMI's own length is right to notice.  Read the log, and find the frame the
value was written on and the frame it was read on.
"""

import argparse
import os
import random
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DBG = "ff6/rom/ff6-en.dbg"
STUB = 0xF20000         # an empty bank of the expanded ROM
TABLE = 0xF21000        # the delay per frame, in loops: 1024 words
PER_LINE = 44           # loops of dex / bne to a scanline (fast ROM, less the refresh)


def off(a):
    return a & 0x3FFFFF


def build(out, delay, src="build/ot6.sfc"):
    rom = bytearray(open(src, "rb").read())
    if delay == "0":
        open(out, "wb").write(rom)
        return
    text = open(DBG, encoding="utf-8").read()

    def sym(name):
        v = {int(x, 16) for x in re.findall(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % name, text)}
        if len(v) != 1:
            raise SystemExit(f"slow_nmi: {name} has {len(v)} addresses in {DBG}")
        return v.pop()

    if set(rom[off(STUB):off(STUB) + 0x10000]) != {0xFF}:
        raise SystemExit(f"slow_nmi: bank ${STUB >> 16:02X} is no longer empty")
    game_time, time_ext, battle_bg = sym("IncGameTime"), sym("IncGameTime_ext"), sym("UpdateBattleBG")
    world_ctrl = sym("UpdateCtrlField_ext")
    where, delay = (delay[0], delay[1:]) if delay[0] in "emw" else ("", delay)
    early, nmi = where == "e", sym("BattleNMI")
    # (from, to, the routine whose jsl is repointed, how many)
    sites = {"": [(nmi, nmi + 0x1A4, battle_bg, 1)],
             "m": [(game_time - 0x47, game_time, game_time, 1)],
             "e": [(nmi, nmi + 0x1A4, sym("Ot6RasterPost_ext"), 1)],
             "w": [(sym("FieldNMI"), sym("FieldNMI") + 0xE0, time_ext, 1),
                   (0xEE0000, 0xEEFFFF, world_ctrl, 3)]}[where]          # (the world's three loops)
    at = STUB
    for lo, hi, target, want in sites:
        t = target.to_bytes(3, "little")
        stub = (bytes.fromhex("08c230" "48da")              # php / longai / pha / phx
                + bytes.fromhex("af1d027e" "29033f" "eb")   # the clock: seconds & 3, frame
                + bytes.fromhex("0aaa") + b"\xbf" + TABLE.to_bytes(3, "little")     # lda f:TABLE,x
                + bytes.fromhex("f004" "aa" "cad0fd")       # beq :+ / tax / dex / bne
                + bytes.fromhex("fa6828"))                  # plx / pla / plp
        stub = b"\x22" + t + stub + b"\x6b" if early else stub + b"\x5c" + t     # jsl, the delay, rtl; or the delay, jml
        rom[off(at):off(at) + len(stub)] = stub
        n, i = 0, rom.find(b"\x22" + t, off(lo), off(hi))
        while i >= 0:
            rom[i + 1:i + 4] = at.to_bytes(3, "little")
            n, i = n + 1, rom.find(b"\x22" + t, i + 4, off(hi))
        if n != want:
            raise SystemExit(f"slow_nmi: {n} calls of ${target:06X} in ${lo:06X}-${hi:06X}, not {want}")
        at += 0x40
    m = re.fullmatch(r"(j?)(\d+)(?::(\d+))?", delay)
    if not m or bool(m[1]) != bool(m[3]):
        raise SystemExit(f"slow_nmi: {delay}: a delay is N or jN:SEED")
    top, rng = int(m[2]) * PER_LINE, random.Random(int(m[3] or 0))
    for k in range(1024):
        w = rng.randint(0, top) if m[1] else top
        rom[off(TABLE) + 2 * k:off(TABLE) + 2 * k + 2] = w.to_bytes(2, "little")
    open(out, "wb").write(rom)


def suites():
    """every suite edge of build.ninja and its environment"""
    e = {}
    for m in re.finditer(r"^build build/results/suite/(\S+)\.ok: .*\n((?:  .*\n)+)", open("build.ninja").read(), re.M):
        v = re.search(r"^  env = (.*)$", m[2], re.M)
        e[m[1]] = dict(kv.split("=", 1) for kv in v[1].split()) if v else {}
    return e


def run(a):
    known = suites()
    tests = a.tests or sorted(known)
    jobs = []
    for d in a.delays:
        name = d.replace(":", "s")
        out = os.path.abspath(os.path.join(a.outdir, name))
        os.makedirs(out, exist_ok=True)
        rom = out + ".sfc"
        build(rom, d, a.rom)
        done = set()
        if os.path.exists(out + ".txt"):
            done = {l.split()[0] for l in open(out + ".txt")}
        jobs += [(t, out, rom) for t in tests if os.path.basename(t).removesuffix(".lua") not in done]

    def one(j):
        script, out, rom = j
        t = os.path.basename(script).removesuffix(".lua")
        env = {k: v for k, v in os.environ.items() if k not in ("OT6_LEVERS", "OT6_POLICY", "OT6_POLICY_FORMS")}
        env.update(known.get(t, {}), OT6_ROM=rom, OT6_DBG=DBG, OT6_NO_PUBLISH="1",
                   OT6_WORKER="slow_" + os.path.basename(out) + "_" + t)
        log, t0 = os.path.join(out, t + ".log"), time.time()
        rc = subprocess.call(["nice", "tools/tests/run.sh", script if "/" in script else f"tools/tests/{t}.lua", log], env=env,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        v = re.findall(r"^\[ot6\] ((?:PASS \(|FAIL:).*)$", open(log, errors="replace").read(), re.M) \
            if os.path.exists(log) else []
        with open(out + ".txt", "a") as f:
            f.write("%-34s rc=%d %5.0fs %s\n" % (t, rc, time.time() - t0, v[-1][:300] if v else "no verdict"))

    with ThreadPoolExecutor(a.jobs) as ex:
        list(ex.map(one, jobs))
    return tally(a.outdir)


def tally(outdir):
    got = {}
    for f in sorted(os.listdir(outdir)):
        if f.endswith(".txt"):
            for l in open(os.path.join(outdir, f)):
                t, rc, _, v = l.split(None, 3)
                got.setdefault(t, {})[f[:-4]] = (rc == "rc=0", v.strip())
    bad = {t: r for t, r in sorted(got.items()) if not all(ok for ok, _ in r.values())}
    for t, r in bad.items():
        print(t + ("   (red on the ROM as built too)" if "0" in r and not r["0"][0] else ""))
        for d, (ok, v) in r.items():
            print("    %-8s %s" % (d, "green" if ok else re.sub(r"\.{3}\S*composed_live\.lua:", "", v)))
    print(f"{len(got)} tests, {len(bad)} not green on every delay")
    return 0


def main():
    os.chdir(ROOT)
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest="do", required=True)
    q = s.add_parser("rom")
    q.add_argument("out")
    q.add_argument("delay")
    q = s.add_parser("run")
    q.add_argument("outdir")
    q.add_argument("-j", dest="jobs", type=int, default=4)
    q.add_argument("--rom", default="build/ot6.sfc")
    q.add_argument("delays", nargs="+")
    q = s.add_parser("tally")
    q.add_argument("outdir")
    argv, tests = sys.argv[1:], []
    if "--" in argv:
        i = argv.index("--")
        argv, tests = argv[:i], argv[i + 1:]
    a = p.parse_args(argv)
    a.tests = tests
    if a.do == "rom":
        return build(a.out, a.delay) or 0
    return run(a) if a.do == "run" else tally(a.outdir)


if __name__ == "__main__":
    sys.exit(main())
