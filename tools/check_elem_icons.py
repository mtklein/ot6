#!/usr/bin/env python3
"""check_elem_icons.py -- the data the element icons count on (#591).

ff6/src/battle/ot6_elemicon.asm draws an element's icon beside what carries
it: in a spell's dot's place, after a weapon's, a Skean's or an Esper's name.
Its layout rests on facts of the ROM's data, checked here in the built ROM, so
that a later data edit which breaks one fails the build with its name:

  weapons   items $00-$59 are the weapons and nothing else is; each has at
            most one element (one icon fits after a full name);
  spells    a spell with an element is black magic (its icon takes the black
            dot's place and still says so), and has at most two;
  casts     Ot6ItemCastTbl's items carry the names of their attacks;
  room      an Esper's icons fit in its name's field and the two cells the
            lists give up after it; a Blitz has at most one element; a Lore's
            second icon has a blank last cell to stand in.

    python3 tools/check_elem_icons.py [--rom ROM] [--dbg DBG] [--selftest]
"""

import argparse
import re
import sys

BLACK_DOT = 0xE9
WEAPONS = 0x5A


class Rom:
    def __init__(self, data, dbg):
        self.d = bytearray(data)
        self.dbg = dbg
        self.cache = {}

    def sym(self, name):
        if name not in self.cache:
            m = re.search(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % re.escape(name), self.dbg)
            if not m:
                raise SystemExit(f"check_elem_icons: no symbol {name}")
            self.cache[name] = int(m.group(1), 16) & 0x3FFFFF
        return self.cache[name]

    def name(self, table, size, rec):
        at = self.sym(table) + size * rec
        return bytes(self.d[at:at + size])

    def magic(self, k):
        return self.d[self.sym("MagicProp") + 14 * k + 1]

    def item(self, k, off):
        return self.d[self.sym("ItemProp") + 30 * k + off]


def bits(b):
    return bin(b).count("1")


def letters(n):
    return len(n.rstrip(b"\xff"))


def check(r):
    bad = []
    for k in range(255):
        weapon = r.item(k, 0) & 7 == 1
        if weapon != (k < WEAPONS):
            bad.append(f"weapons: item ${k:02X} is {'a' if weapon else 'no'} weapon; the icon's code takes $00-$59")
        if k < WEAPONS and bits(r.item(k, 15)) > 1:
            bad.append(f"weapons: item ${k:02X} has {bits(r.item(k, 15))} elements; one icon fits after a name")
    for k in range(54):
        e = r.magic(k)
        if e and r.name("MagicName", 7, k)[0] != BLACK_DOT:
            bad.append(f"spells: spell ${k:02X} has an element and no black dot for its icon to replace")
        if bits(e) > 2:
            bad.append(f"spells: spell ${k:02X} has {bits(e)} elements; two icons fit")
    at = r.sym("Ot6ItemCastTbl")
    while at < r.sym("Ot6ItemCastEnd"):
        item, attack = r.d[at], r.d[at + 1]
        a = r.name("ItemName", 13, item)[1:].rstrip(b"\xff")
        b = r.name("AttackName", 10, attack - 0x51).rstrip(b"\xff")
        # (Bio Blaster casts Bio Blast; a space is $fe in one table, $ff or $fe in the other)
        if not a.replace(b"\xfe", b"\xff").startswith(b.replace(b"\xfe", b"\xff")):
            bad.append(f"casts: item ${item:02X} is not named as its attack ${attack:02X}")
        if not r.magic(attack):
            bad.append(f"casts: attack ${attack:02X} has no element")
        at += 2
    for k in range(27):
        if letters(r.name("GenjuName", 8, k)) + bits(r.magic(0x36 + k)) > 10:
            bad.append(f"room: Esper {k}'s icons run past the two cells after its name")
    for k in range(0x5D, 0x65):
        if bits(r.magic(k)) > 1:
            bad.append(f"room: Blitz ${k:02X} has {bits(r.magic(k))} elements; its column holds one icon")
    for k in range(24):
        n = bits(r.magic(0x8B + k))
        if n > 2 or n == 2 and letters(r.name("AttackName", 10, 58 + k)) > 9:
            bad.append(f"room: Lore {k} has {n} elements and no blank last cell")
    return bad


def selftest(r):
    """each rule, broken in a copy, is the one reported"""
    cases = (
        ("weapons", r.sym("ItemProp") + 30 * 0x55 + 15, 0x21),
        ("weapons", r.sym("ItemProp") + 30 * 0x5A, 0x01),
        ("spells", r.sym("MagicProp") + 14 * 0x2D + 1, 0x20),
        ("casts", r.sym("Ot6ItemCastTbl") + 1, 0x83),
        ("room", r.sym("MagicProp") + 14 * (0x36 + 14) + 1, 0xE0),
        ("room", r.sym("MagicProp") + 14 * 0x5E + 1, 0x21),
        ("room", r.sym("MagicProp") + 14 * (0x8B + 2) + 1, 0x90),
    )
    for rule, at, v in cases:
        m = Rom(r.d, r.dbg)
        m.cache = r.cache
        m.d[at] = v
        got = check(m)
        if not got or not all(g.startswith(rule + ":") for g in got):
            raise SystemExit(f"check_elem_icons: selftest: {rule} broken at ${at:06X}, reported {got}")
    print(f"check_elem_icons: selftest: {len(cases)} edits, each caught by its own rule")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default="build/ot6.sfc")
    ap.add_argument("--dbg", default="ff6/rom/ff6-en.dbg")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    r = Rom(open(a.rom, "rb").read(), open(a.dbg, encoding="utf-8").read())
    if a.selftest:
        selftest(r)
        return 0
    bad = check(r)
    for b in bad:
        print("check_elem_icons: " + b)
    if not bad:
        w = sum(1 for k in range(WEAPONS) if r.item(k, 15))
        s = sum(1 for k in range(54) if r.magic(k))
        print(f"check_elem_icons: OK: {w} weapons and {s} spells with an element")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
