#!/usr/bin/env python3
"""coverage_report.py -- union per-run code bitmaps and report OT6 blind spots.

Mesen keeps a Code/Data Log (CDL) per emulator process: one flag byte per
PRG-ROM offset, bit0 (Code) set once that byte is fetched as an opcode or
operand.  When OT6_COVERAGE is set, the lib (tools/tests/lib/ot6.lua,
coverageFlush) emits that Code bit for the whole PRG ROM at each run's
teardown as `coverage.cdl`: bit (off % 8) of byte off // 8.  Because the CDL
is per process, one bitmap covers only what one run executed; this script
unions the bitmaps of a coverage run and maps them back to the OT6 routines
the link map exports, so it can report which routines nothing executed.

    coverage_report.py <ff6-en.map> <path> [<path> ...]

Each <path> is a *coverage.cdl bitmap or a directory to search for them.  The
report goes to stdout; exit status is 0 unless no bitmaps were found.

A routine spans from its export to the next export in the same ot6* segment
(the last to the segment's end), so a data table that follows a routine is
counted with it; for instruction-level answers (which lines, which branches)
map the bitmap through ff6-en.dbg instead.
"""
import os
import re
import sys


def parse_map(map_path):
    """OT6 segments [(name, cpu_start, cpu_end_excl)] and their exports."""
    text = open(map_path, encoding="utf-8", errors="replace").read()
    seg = re.search(r"Segment list:(.*?)\n\n", text, re.S)
    if not seg:
        sys.exit("coverage_report: no 'Segment list' in map")
    segs = []
    for name, start, end in re.findall(
            r"^(ot6\w*)\s+([0-9A-F]{6})\s+([0-9A-F]{6})\s", seg.group(1), re.M):
        segs.append((name, int(start, 16), int(end, 16) + 1))
    m = re.search(r"Exports list by value:(.*?)Imports list:", text, re.S)
    if not m:
        sys.exit("coverage_report: no 'Exports list by value' section in map")
    entries = re.findall(r"([A-Za-z0-9_]+)\s+([0-9A-Fa-f]{6})\s+RLA", m.group(1))
    routines = []
    for sname, lo, hi in segs:
        here = sorted({(int(a, 16), n) for n, a in entries if lo <= int(a, 16) < hi})
        for i, (addr, name) in enumerate(here):
            nxt = here[i + 1][0] if i + 1 < len(here) else hi
            routines.append((addr, name, nxt - addr, sname))
    return segs, routines


def prg_offset(cpu):
    """HiROM: the PRG offset of a CPU address in banks $C0-$FF."""
    return cpu & 0x3FFFFF


def load_union(paths):
    """Bit-OR every *coverage.cdl under the given paths."""
    files = []
    for p in paths:
        if os.path.isdir(p):
            for root, _, names in os.walk(p):
                files += [os.path.join(root, n) for n in names
                          if n.endswith("coverage.cdl")]
        elif p.endswith("coverage.cdl"):
            files.append(p)
        else:
            sys.exit(f"coverage_report: not a coverage bitmap or directory: {p}")
    files = sorted(set(files))
    union, size = 0, None
    for f in files:
        data = open(f, "rb").read()
        if size is not None and len(data) != size:
            sys.exit(f"coverage_report: {f} is {len(data)} bytes, the others "
                     f"{size} -- bitmaps of different ROMs")
        size = len(data)
        union |= int.from_bytes(data, "little")
    union = union.to_bytes(size or 0, "little")
    return union, files


def main(argv):
    if len(argv) < 3:
        sys.exit("usage: coverage_report.py <ff6-en.map> <path> [<path> ...]")
    map_path, paths = argv[1], argv[2:]
    segs, routines = parse_map(map_path)
    union, files = load_union(paths)
    if not files:
        sys.exit("coverage_report: no coverage.cdl bitmaps found under the "
                 "given path(s) -- run with OT6_COVERAGE=1 set first")

    def ran(cpu):
        off = prg_offset(cpu)
        return (union[off >> 3] >> (off & 7)) & 1

    hit_r, missed = 0, []
    for addr, name, size, sname in routines:
        # max(size, 1): an alias at the same address as the routine it names
        # spans nothing; test its entry byte.
        if any(ran(addr + k) for k in range(max(size, 1))):
            hit_r += 1
        else:
            missed.append((addr, name, size, sname))

    print("OT6 code coverage -- executed-code union across the runs")
    print("  metric: a byte counts once the CPU fetched it as code (CDL 0x01);")
    print("          a routine counts once any byte of its span did.")
    print(f"  bitmaps unioned : {len(files)}")
    print(f"  routines        : {hit_r}/{len(routines)} executed "
          f"({len(missed)} never)")
    for sname, lo, hi in segs:
        n = sum(ran(a) for a in range(lo, hi))
        print(f"  {sname:<18}: {n}/{hi - lo} bytes executed")
    print()
    if missed:
        print("Never executed by any run (blind spots):")
        width = max(len(n) for _, n, _, _ in missed)
        for addr, name, size, sname in missed:
            print(f"  {addr:06X}  {name:<{width}}  {size:5d} bytes  {sname}")
    else:
        print("Every OT6 export was executed at least once.")
    print()
    print("Contributing bitmaps:")
    for f in files:
        print(f"  {f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
