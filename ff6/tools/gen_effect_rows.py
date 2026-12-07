#!/usr/bin/env python3
# ------------------------------------------------------------------------------
# gen_effect_rows.py -- which rows of the battlefield an attack's pictures fill
#
# Writes ff6/src/battle/ot6_effect_rows.inc for ot6_raster.asm (#590).  While an
# attack plays, the shield lines' rows are cut out of its bg3, so the NMI has to
# know which rows its pictures reach.  The pictures never change, so this works
# it out once, from the graphics in the built ROM:
#
#   Ot6Bg3Rows   for each bg3 picture of each attack that has any (AttackAnimProp
#                +4), two masks of 32 bits, bit n = 8 pixels of height from the
#                map's top: the rows with a pixel of colour 1 or 2, then the rows
#                with any pixel.  They differ where a picture is only colour 3.
#   Ot6Bg1Rows   for each bg1 picture of those same attacks (+2), one mask: the
#                rows with any pixel.
#   Ot6Bg3Dir, Ot6Bg1Dir
#                graphics number -> its first picture's offset in those, and how
#                many it has; a list the length of the numbers in use.
#
# The first entry of each is "every row", for anything the lists do not name, and
# the second "no row".
#
#   python3 ff6/tools/gen_effect_rows.py          # rewrite the .inc
#   python3 ff6/tools/gen_effect_rows.py --check  # exit 1 if it is stale
#
# stdlib only.  Run from the repository's root, after a build.
# ------------------------------------------------------------------------------
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(HERE, "..", "src", "battle", "ot6_effect_rows.inc")
NAMES = ("AttackAnimProp", "AttackGfxProp", "AttackAnimFrames", "AttackAnimFramesPtrs", "AttackTiles2bpp",
         "AttackGfx2bpp", "AttackTiles3bpp", "AttackGfx3bpp", "BattleEventScriptPtrs")
# bg1 scripts whose tiles are a fighter's own sprite, not the attack's graphics
# (InitAnimProp): every word there is taken as drawn
SPRITE_BG1 = {0x0225, 0x003C, 0x0216, 0x003B}


class Rom:
    def __init__(self):
        self.d = open(os.path.join(ROOT, "build", "ot6.sfc"), "rb").read()
        self.s = {}
        pat = re.compile(r'\bname="(\w+)",.*\bval=0x([0-9A-F]+)')
        for line in open(os.path.join(ROOT, "ff6", "rom", "ff6-en.dbg"), encoding="latin-1"):
            if line.startswith("sym"):
                m = pat.search(line)
                if m and m.group(1) in NAMES and int(m.group(2), 16) > 0xC00000:
                    self.s.setdefault(m.group(1), int(m.group(2), 16))
        missing = [n for n in NAMES if n not in self.s]
        if missing:
            sys.exit("gen_effect_rows: not in the symbols: " + ", ".join(missing))

    def b(self, a):
        return self.d[a & 0x3FFFFF]

    def w(self, a):
        return self.b(a) | self.b(a + 1) << 8

    def bytes(self, a, n):
        a &= 0x3FFFFF
        return self.d[a:a + n]

    # an 8x8 tile of a graphics list: (any pixel, any pixel but colour 3)
    def tile(self, prop, n, two):
        lo, hi = prop & 0xFF, prop >> 8
        base = self.s["AttackTiles2bpp" if two else "AttackTiles3bpp"]
        at = (base & 0xFF0000) | ((base & 0xFFFF) + ((lo >> 6 & 1) << 14 | hi << 6) + 2 * n & 0xFFFF)
        i = self.w(at) & 0x3FFF
        if two:
            g = self.s["AttackGfx2bpp"]
            g = (g & 0xFF0000) | ((g & 0xFFFF) + (i << 4) & 0xFFFF)
            t = self.bytes(g, 16)
            return any(t), any(t[2 * r] ^ t[2 * r + 1] for r in range(8))
        t = self.bytes(self.s["AttackGfx3bpp"] + i * 24, 24)
        return any(t), any(t)

    # the pictures of a graphics number: [(any mask, colour 1-2 mask)]
    def pictures(self, n, two=None, sprite=False):
        p = self.s["AttackGfxProp"] + (n & 0x7FFF) * 6
        prop, first = self.w(p), self.w(p + 2)
        if two is None:
            two = bool(prop & 0x80)
        out = []
        for f in range(prop & 0x3F):
            q = self.s["AttackAnimFramesPtrs"] + (first + f) * 2
            bank = self.s["AttackAnimFrames"] & 0xFF0000
            at, end = self.w(q), self.w(q + 2)
            every = some = 0
            while at != end:
                pos = self.b(bank | at)
                if pos == 0xFF and self.b(bank | at + 1) == 0xFF:
                    break
                t = self.b(bank | at + 1)
                at += 2
                row, c = pos & 15, (t & 7) << 1 | (t & 0x38) << 2
                for half in (0, 1):
                    n8 = c + 16 * (half ^ (t >> 7))
                    a = [(True, True)] if sprite else [self.tile(prop, n8, two), self.tile(prop, n8 + 1, two)]
                    bit = 1 << 2 * row + half
                    every |= bit * any(x[0] for x in a)
                    some |= bit * any(x[1] for x in a)
            out.append((every, some))
        return out


def build():
    r = Rom()
    size = r.s["BattleEventScriptPtrs"] - r.s["AttackAnimProp"]
    attacks = [r.bytes(r.s["AttackAnimProp"] + i * 14, 14) for i in range(size // 14)]
    b3, b1 = set(), set()
    for a in attacks:
        g3, g1 = a[4] | a[5] << 8, a[2] | a[3] << 8
        if g3 != 0xFFFF:
            b3.add(g3 & 0x7FFF)
            if g1 != 0xFFFF:
                b1.add(g1 & 0x7FFF)
    three = {n: r.pictures(n, True) for n in sorted(b3)}
    one = {n: [p[0] for p in r.pictures(n, sprite=n in SPRITE_BG1)] for n in sorted(b1)}
    return three, one, len(attacks)


def words(*masks):
    return ",".join("$%04x,$%04x" % (m & 0xFFFF, m >> 16) for m in masks)


def render():
    three, one, n = build()
    L = ["; generated by ff6/tools/gen_effect_rows.py from the built ROM; do not edit by hand.",
         "; the rows an attack's bg3 and bg1 pictures fill (#590, ot6_raster.asm): %d bg3" % len(three),
         "; graphics (%d pictures), %d bg1 (%d), of the ROM's %d attack animations."
         % (sum(map(len, three.values())), len(one), sum(map(len, one.values())), n),
         "", "; graphics number, its first picture's offset, how many pictures; $ffff ends"]
    for name, d, step in (("Ot6Bg3Dir", three, 8), ("Ot6Bg1Dir", one, 4)):
        L.append(name + ":")
        at = 2 * step
        for k, p in d.items():
            L.append("        .word   $%04x,$%04x,%d" % (k, at, len(p)))
            at += step * len(p)
        L.append("        .word   $ffff")
    L += ["", "; rows with colour 1 or 2, rows with any pixel", "Ot6Bg3Rows:", "        .word   " + words(0xFFFFFFFF, 0xFFFFFFFF), "        .word   " + words(0, 0)]
    for k, p in three.items():
        L.append("; $%03x" % k)
        L += ["        .word   " + words(some, every) for every, some in p]
    L += ["Ot6Bg3RowsEnd:", "", "; rows with any pixel", "Ot6Bg1Rows:", "        .word   " + words(0xFFFFFFFF), "        .word   " + words(0)]
    for k, p in one.items():
        L.append("; $%03x" % k)
        L += ["        .word   " + words(m) for m in p]
    L.append("Ot6Bg1RowsEnd:")
    return "\n".join(L) + "\n"


def main():
    text = render()
    if "--check" in sys.argv[1:]:
        cur = open(OUT).read() if os.path.exists(OUT) else ""
        if cur != text:
            print("ot6_effect_rows.inc is stale: python3 ff6/tools/gen_effect_rows.py")
            return 1
        print("ot6_effect_rows.inc is current")
        return 0
    with open(OUT, "w") as f:
        f.write(text)
    print("wrote " + os.path.relpath(OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
