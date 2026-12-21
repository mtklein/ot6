#!/bin/sh
# coverage_selftest.sh: OT6_COVERAGE (lib/ot6.lua coverageFlush) records,
# and changes nothing when off.
#
#   sh tools/tests/lib/coverage_selftest.sh
#
# Runs lib/coverage_selftest.lua (power-on, 900 frames, then a digest of
# WRAM, VRAM and CGRAM) twice:
#   off: no coverage blob or coverage line in the log, and run.sh asked for
#        the script-only emulator as for any run;
#   on:  a coverage.cdl of one bit per PRG-ROM byte, with the reset handler's
#        first byte and some OT6 segment's code marked, and not every byte;
# and the two runs' digests equal: the switch changes nothing the game sees.
# Output: build/states/coverage_selftest_{off,on}.log, the bitmap in
# build/coverage-selftest/shots/.
set -u
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"
OUT="$ROOT/build/states"
ART="$ROOT/build/coverage-selftest"
mkdir -p "$OUT"
rm -rf "$ART"; mkdir -p "$ART"
fail() { echo "coverage-selftest: FAIL -- $1"; exit 1; }
off="$OUT/coverage_selftest_off.log"; on="$OUT/coverage_selftest_on.log"
env -u OT6_COVERAGE OT6_NO_PUBLISH=1 OT6_WORKER=coverage_selftest_off \
  sh tools/tests/run.sh tools/tests/lib/coverage_selftest.lua "$off" >/dev/null 2>&1 ||
  fail "the plain run failed ($off)"
OT6_COVERAGE=1 OT6_ARTIFACT_DIR="$ART" OT6_WORKER=coverage_selftest_on \
  sh tools/tests/run.sh tools/tests/lib/coverage_selftest.lua "$on" >/dev/null 2>&1 ||
  fail "the coverage run failed ($on)"
grep -q 'coverage\.cdl\|coverage:' "$off" && fail "the run with coverage off emitted coverage ($off)"
grep -q '^\[emulator\].*MESEN_SCRIPT_ONLY requested=1' "$off" ||
  fail "the run with coverage off did not ask for the script-only emulator ($off)"
grep -q '^\[emulator\].*MESEN_SCRIPT_ONLY requested=0' "$on" ||
  fail "the coverage run asked for the script-only emulator, which keeps no log ($on)"
d_off=$(grep -o 'coverage_selftest: frame .*' "$off" | head -1)
d_on=$(grep -o 'coverage_selftest: frame .*' "$on" | head -1)
[ -n "$d_off" ] || fail "no digest in $off"
[ "$d_off" = "$d_on" ] || fail "coverage changed the game: off '$d_off', on '$d_on'"
python3 - "$ART/shots/coverage_selftest.coverage.cdl" build/ot6.sfc ff6/rom/ff6-en.map <<'PY' || fail "the bitmap is wrong (above)"
import re, sys
cdl = open(sys.argv[1], "rb").read()
rom = open(sys.argv[2], "rb").read()
mp = open(sys.argv[3]).read()
assert len(cdl) * 8 == len(rom), f"{len(cdl)} bytes for a {len(rom)}-byte ROM"
ran = lambda off: (cdl[off >> 3] >> (off & 7)) & 1
reset = rom[0xFFFC] | rom[0xFFFD] << 8           # HiROM: bank $00 is PRG 0
assert ran(reset), f"the reset handler (${reset:04X}) is not marked"
n = sum(bin(b).count("1") for b in cdl)
assert 1000 < n < len(rom) // 2, f"{n} bytes marked"
segs = re.findall(r"^(ot6\w*)\s+([0-9A-F]{6})\s+([0-9A-F]{6})\s", mp, re.M)
ot6 = sum(ran(o & 0x3FFFFF) for _, a, b in segs
          for o in range(int(a, 16), int(b, 16) + 1))
assert ot6 > 0, "no OT6 segment byte marked"
print(f"coverage-selftest: bitmap {len(cdl)} bytes, {n} PRG bytes executed, "
      f"{ot6} of them in OT6 segments")
PY
echo "coverage-selftest: digests equal ($d_on)"
echo "coverage-selftest: PASS"
