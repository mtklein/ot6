#!/usr/bin/env python3
"""A mutant ROM for a negative.

    mutant_rom.py IN.sfc DBG OUT.sfc EDIT...

EDIT is PROC, which gets an `rts` ($60) as its first byte so a routine
called with jsr does nothing, or SYMBOL=HEX, whose bytes at SYMBOL are
replaced by HEX (a seam the source labels for this: Ot6SaveSign's VerCheck
and SlotAt), or SYMBOL+OFF=HEX, OFF bytes past SYMBOL (decimal or $hex:
an operand inside a routine, e.g. Ot6LeoBattleRow+4=E0FFFF).  A name that labels
more than one place (a local @label two procs use) is refused; PROC@label names
the one inside PROC (Ot6BgHudLine@nogauge).  SYMBOL is a name in DBG (ff6-en.dbg).  HEX may
hold {NAME}: that symbol's address, low word, little-endian (a jsr's or a
jmp's operand: LoadEnsure=20{Ot6CodexSix} calls another routine of the
same bank), or {NAME+OFF}, OFF bytes past it (decimal or $hex: a jsr to
code a mutant puts in free bytes after a symbol, which moves with the build).  SYMBOL..END/OLD=NEW replaces every occurrence of the bytes OLD
from SYMBOL up to END (another symbol) with NEW, the same length, and
fails when there is none: an operand a routine names many times
(Ot6NumLift_ext..@liftend/09ee7e=aaed7e, its scratch's address).  Only for the
negatives that prove a suite notices the change (#389); every symbol stays
where the real build put it, so the real ff6-en.dbg still describes the
mutant.
"""

import re
import sys


def main(argv):
    if len(argv) < 4:
        print(__doc__)
        return 2
    src, dbg, out, procs = argv[0], argv[1], argv[2], argv[3:]
    rom = bytearray(open(src, "rb").read())
    text = open(dbg, encoding="utf-8").read()
    def sym(name):
        m = re.search(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % re.escape(name), text)
        if not m:
            raise SystemExit(f"mutant_rom: no symbol {name} in {dbg}")
        return int(m.group(1), 16) & 0x3FFFFF

    for e in procs:
        if ".." in e.partition("=")[0]:
            rng, _, new = e.partition("=")
            rng, _, old = rng.partition("/")
            a, _, b = rng.partition("..")
            lo, hi = sym(a), sym(b)
            old, new = bytes.fromhex(old), bytes.fromhex(new)
            if len(old) != len(new) or not old or not lo < hi:
                print(f"mutant_rom: {e}: OLD and NEW must be the same length, the range non-empty")
                return 1
            n, i = 0, rom.find(old, lo, hi)
            while i >= 0:
                rom[i:i + len(new)] = new
                n, i = n + 1, rom.find(old, i + len(new), hi)
            print(f"mutant_rom: {rng} ${lo:06X}-${hi:06X}: {old.hex()} -> {new.hex()}, {n} times")
            if n == 0:
                return 1
            continue
        p, _, hx = e.partition("=")
        p, _, off = p.partition("+")
        off = int(off[1:], 16) if off.startswith("$") else int(off or "0")
        if "@" in p[1:]:
            # PROC@label: the local label of that name inside PROC (a name two procs use, as @nogauge
            # in Ot6BgHudLine and Ot6ElemMsg_ext since v0.64)
            proc, _, lab = p.partition("@")
            pm = re.search(r'^sym\tid=(\d+),name="%s",[^\n]*\bval=0x' % re.escape(proc), text, re.M)
            m = pm and re.search(r'^sym\tid=\d+,name="@%s",[^\n]*\bparent=%s,[^\n]*\bval=0x([0-9A-Fa-f]+)'
                                 % (re.escape(lab), pm.group(1)), text, re.M)
        else:
            ms = re.findall(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % re.escape(p), text)
            if len(set(ms)) > 1:
                print(f"mutant_rom: {p} names {len(set(ms))} places in {dbg}; say whose, as PROC{p}")
                return 1
            m = re.search(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % re.escape(p), text)
        if not m:
            print(f"mutant_rom: no symbol {p} in {dbg}")
            return 1
        base = int(m.group(1), 16) & 0x3FFFFF
        if base >> 16 != (base + off) >> 16:
            print(f"mutant_rom: {e.partition('=')[0]} is in the next bank from {p}")
            return 1
        off = base + off

        def addr(g):
            t = re.search(r'\bname="%s",[^\n]*\bval=0x([0-9A-Fa-f]+)' % re.escape(g.group(1)), text)
            if not t:
                raise SystemExit(f"mutant_rom: no symbol {g.group(1)} in {dbg}")
            k = g.group(2) or ""
            k = int(k[1:], 16) if k.startswith("$") else int(k or "0")
            return ((int(t.group(1), 16) + k) & 0xFFFF).to_bytes(2, "little").hex()

        hx = re.sub(r"\{(\w+)(?:\+(\$?[0-9A-Fa-f]+))?\}", addr, hx)
        new = bytes.fromhex(hx) if hx else b"\x60"
        print(f"mutant_rom: {e.partition('=')[0]} at ROM ${off:06X}: {rom[off:off + len(new)].hex()} -> {new.hex()}")
        if off >> 16 != (off + len(new) - 1) >> 16:
            print(f"mutant_rom: {e.partition('=')[0]}: ${off:06X} + {len(new)} bytes runs into the next bank")
            return 1
        rom[off:off + len(new)] = new
    open(out, "wb").write(rom)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
