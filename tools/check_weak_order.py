#!/usr/bin/env python3
"""One weakness order everywhere a row or the six weapon types are shown (#571).

    python3 tools/check_weak_order.py [--rom build/ot6.sfc] [--dbg ff6/rom/ff6-en.dbg]
    python3 tools/check_weak_order.py --selftest

Octopath shows weaknesses in one fixed order, weapons on the left and
elements on the right: sword, polearm, dagger, axe, bow, staff, fire, ice,
lightning, wind, light, dark.  OT6's fourteen keys take it with Straight Sword
(owner, 2026-12-11: "so that swords and curved swords aren't confused for a
subset relation") as the sword, Curved (the curved swords, katanas among them;
owner, 2026-12-02) as the axe, Ranged as
the bow, Blunt as the staff, Pearl as light and Poison as dark, and FF6's
Earth and Water last (owner, 2026-11-28, #571):

    Straight Sword, Spear, Dagger, Curved, Ranged, Blunt,
    Fire, Ice, Bolt, Wind, Pearl, Poison, Earth, Water

ORDER below is that design, written once.  Held to it:

  rom    the ROM's draw-order table (Ot6WeakOrderTbl, ot6_icons.asm), which
         the battle HUD's weakness cells walk, names the fourteen keys in
         ORDER (keys 0-7 the element bits fire $01 .. water $80, 8-13 the
         type bits Straight Sword $01 .. Spear $20)
  text   in every file of SURFACES (the player docs, the design docs that
         show a row, the booklet's source and the school's dialogue), each
         list of two or more keys -- names joined by ", ", " and ", " or ",
         " / ", " · " -- and each run of table rows (Markdown or HTML) whose
         first cell names a key, names them in ORDER (any subset, ORDER's
         order).  A name may be a synonym (Lightning for Bolt, Holy for Pearl,
         a plural, a lower-case word).

--selftest runs both rules on the real inputs and then on mutants (two keys
swapped in the ROM's table; two names swapped in the advisor's line, in a
Markdown table and in an HTML table), each of which must fail its rule.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# the design: Octopath's order with OT6's keys (#571)
ORDER = ["Straight Sword", "Spear", "Dagger", "Curved", "Ranged", "Blunt",
         "Fire", "Ice", "Bolt", "Wind", "Pearl", "Poison", "Earth", "Water"]
# a key's ROM index: elements by bit index, types 8 + bit index
ELEM_BITS = ["Fire", "Ice", "Bolt", "Poison", "Wind", "Pearl", "Earth", "Water"]
TYPE_BITS = ["Straight Sword", "Dagger", "Blunt", "Ranged", "Curved", "Spear"]
KEY_INDEX = {n: i for i, n in enumerate(ELEM_BITS)}
KEY_INDEX.update({n: 8 + i for i, n in enumerate(TYPE_BITS)})

SYNONYMS = {
    "straight sword": "Straight Sword", "straight swords": "Straight Sword",
    "sword": "Straight Sword", "swords": "Straight Sword",   # the design docs' internal name for the type
    "spear": "Spear", "spears": "Spear",
    "dagger": "Dagger", "daggers": "Dagger", "curved": "Curved", "curved swords": "Curved",
    "katana": "Curved", "katanas": "Curved",   # the design docs' internal name for the type
    "ranged": "Ranged", "blunt": "Blunt", "fire": "Fire", "ice": "Ice",
    "bolt": "Bolt", "lightning": "Bolt", "wind": "Wind", "pearl": "Pearl", "holy": "Pearl",
    "poison": "Poison", "earth": "Earth", "water": "Water",
}
RANK = {n: i for i, n in enumerate(ORDER)}

# the files that show a row or list the types: the player's docs, the design
# docs that state the row's order, the booklet's source, the school's text
SURFACES = ["docs/PLAYING.md", "docs/DESIGN.md", "docs/design/weapon-classes.md",
            "docs/release-notes-next.md", "README.md", "tools/manual/manual.html",
            "ff6/src/text/dlg1_en.json", "docs/design/narshe-school.md", "docs/design/kits.md",
            "docs/design/multi-hit.md", "docs/design/bosses-wor.md"]
# the fewest lists and tables each surface is known to hold (#571 review): a file whose parse finds fewer has
# lost them or stopped parsing, and an empty parse must not read as "in order" (the next-release notes are
# empty right after a release is cut, so their floor is 0, as README's is)
MIN_LISTS = {"docs/PLAYING.md": 1, "docs/DESIGN.md": 1, "docs/design/weapon-classes.md": 1,
             "README.md": 0, "tools/manual/manual.html": 1, "ff6/src/text/dlg1_en.json": 1,
             "docs/release-notes-next.md": 0, "docs/design/narshe-school.md": 1, "docs/design/kits.md": 1,
             "docs/design/multi-hit.md": 1, "docs/design/bosses-wor.md": 1}

NAME = r"(?:%s)" % "|".join(sorted(SYNONYMS, key=len, reverse=True))
SEP = r"(?:,\s+and\s+|,\s+or\s+|,\s+|\s+and\s+|\s+or\s+|\s*/\s*|\s*·\s*|\s*&middot;\s*)"
LIST = re.compile(r"(?<![\w-])(%s)(?:%s(%s))+(?![\w-])" % (NAME, SEP, NAME), re.I)
ITEM = re.compile(r"(?<![\w-])(%s)(?![\w-])" % NAME, re.I)


PREFIXED = {"Aura Bolt"}


def mask(text):
    """text with every key name that begins a longer proper name ("Fire Dance", "Holy Lance", "Ice
    Rod") or is one of PREFIXED ("Aura Bolt") blanked out, offsets kept: those name a skill or an
    item, not a key.  (A monster's name before a key is no compound: "Nautiloids Blunt or Ranged".)"""
    out = list(text)
    for m in ITEM.finditer(text):
        before = re.search(r"([A-Z][\w'-]*) $", text[max(0, m.start() - 24):m.start()])
        after = re.match(r" ([A-Z][\w'-]*)", text[m.end():m.end() + 24])
        joined = (after and after.group(1).lower() not in SYNONYMS) or \
            (before and (before.group(1) + " " + m.group(1)) in PREFIXED)
        if joined:
            out[m.start():m.end()] = "x" * (m.end() - m.start())
    return "".join(out)


def lists_in(text):
    """Each list of two or more key names in text: (offset, [canonical names])."""
    out = []
    for m in LIST.finditer(mask(text)):
        raw = text[m.start():m.end()]
        names = [SYNONYMS[x.lower()] for x in ITEM.findall(m.group(0))]
        out.append((m.start(), names, raw))
    return out


def table_runs(text):
    """Runs of consecutive table rows whose first cell names a key."""
    runs, cur = [], []
    rows = []
    for ln, line in enumerate(text.split("\n")):
        s = line.strip()
        cell = None
        if s.startswith("|"):
            parts = s.strip("|").split("|")
            cell = parts[0] if parts else None
        else:
            m = re.match(r"<tr>\s*<t[dh][^>]*>(.*?)</t[dh]>", s, re.I)
            if m:
                cell = m.group(1)
        if cell is None:
            if cur:
                runs.append(cur)
                cur = []
            continue
        c = re.sub(r"<[^>]+>", "", html.unescape(cell)).strip().strip("*` ")
        key = SYNONYMS.get(c.lower())
        if key is None:
            m = re.match(r"(\w+)", c)
            key = SYNONYMS.get(m.group(1).lower()) if m and len(c.split()) <= 2 else None
        if key:
            cur.append((ln + 1, key))
        elif s.startswith("|") and re.match(r"^\|[\s:|-]+\|?$", s):
            continue            # a Markdown table's rule line
        else:
            if cur:
                runs.append(cur)
            cur = []
    if cur:
        runs.append(cur)
    return [r for r in runs if len(r) >= 2]


def ordered(names):
    ranks = [RANK[n] for n in names]
    return len(set(ranks)) == len(ranks) and ranks == sorted(ranks)


def check_text(path, text, fail):
    if path.endswith(".json"):
        d = json.loads(text)
        items = d.get("text", d) if isinstance(d, dict) else d
        chunks = [(i, t) for i, t in enumerate(items) if isinstance(t, str)]
    else:
        chunks = [(None, text)]
    n = 0
    for idx, t in chunks:
        flat = re.sub(r"\{[^}]*\}", " ", t) if idx is not None else t
        for off, names, raw in lists_in(flat):
            if len(set(names)) < len(names):
                continue        # a repeated name is no list of keys ("Fire 2, Fire 3")
            n += 1
            if not ordered(names):
                where = ("%s text %d" % (path, idx)) if idx is not None else \
                    "%s:%d" % (path, text.count("\n", 0, off) + 1)
                fail("text", "%s lists %s out of the one order (%s): %r"
                     % (where, ", ".join(names), ", ".join(n2 for n2 in ORDER if n2 in names), raw))
        if idx is None:
            for run in table_runs(t):
                n += 1
                names = [k for _, k in run]
                if not ordered(names):
                    fail("text", "%s:%d a table's rows name %s out of the one order (%s)"
                         % (path, run[0][0], ", ".join(names), ", ".join(x for x in ORDER if x in names)))
    return n


def load_syms(dbg_path):
    text = open(dbg_path, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'\bname="([A-Za-z0-9_]+)",[^\n]*\bval=0x([0-9A-Fa-f]+)', text):
        out.setdefault(m.group(1), int(m.group(2), 16) & 0x3FFFFF)
    return out


def check_rom(rom, sym, fail):
    at = sym["Ot6WeakOrderTbl"]
    got = list(rom[at:at + len(ORDER)])
    want = [KEY_INDEX[n] for n in ORDER]
    if got != want:
        inv = {v: k for k, v in KEY_INDEX.items()}
        fail("rom", "Ot6WeakOrderTbl draws %s, not the one order %s"
             % (", ".join(inv.get(k, "$%02X" % k) for k in got), ", ".join(ORDER)))


def run(rom, sym, texts):
    fails = []

    def fail(rule, msg):
        fails.append((rule, msg))
    check_rom(rom, sym, fail)
    n = 0
    for p, t in texts.items():
        k = check_text(p, t, fail)
        if k < MIN_LISTS.get(p, 1):
            fail("count", "%s: %d lists and tables read, fewer than the %d it is known to hold"
                 % (p, k, MIN_LISTS.get(p, 1)))
        n += k
    return fails, n


def read_inputs(args):
    rom = open(args.rom, "rb").read()
    sym = load_syms(args.dbg)
    texts = {p: open(os.path.join(ROOT, p), encoding="utf-8").read() for p in SURFACES}
    return rom, sym, texts


def swap_first(text, a, b):
    """text with the first list naming keys a and b (canonical names) turned round."""
    for off, names, raw in lists_in(text):
        if a in names and b in names:
            toks = {SYNONYMS[t.group(1).lower()]: t for t in ITEM.finditer(raw)}
            pa, pb = sorted([toks[a], toks[b]], key=lambda t: t.start())
            new = raw[:pa.start()] + pb.group(0) + raw[pa.end():pb.start()] + pa.group(0) + raw[pb.end():]
            return text[:off] + new + text[off + len(raw):]
    return None


def selftest(args):
    rom, sym, texts = read_inputs(args)
    fails, n = run(rom, sym, texts)
    ok = True
    if fails:
        print("selftest: the real inputs fail:")
        for r, m in fails:
            print("  %s: %s" % (r, m))
        ok = False
    cases = []
    # the ROM's table with Spear and Dagger turned round
    at = sym["Ot6WeakOrderTbl"]
    r2 = bytearray(rom)
    r2[at + 1], r2[at + 2] = r2[at + 2], r2[at + 1]
    cases.append(("the ROM's table, Spear and Dagger swapped", r2, texts, "rom"))
    # the advisor's line with two types swapped
    t = dict(texts)
    d = t["ff6/src/text/dlg1_en.json"]
    j = d.find("The six weapon types are")
    m = swap_first(d[j:], "Spear", "Dagger") if j >= 0 else None
    if m is None:
        print("selftest: the advisor's line names no Spear-then-Dagger list to mutate")
        ok = False
    else:
        t["ff6/src/text/dlg1_en.json"] = d[:j] + m
        cases.append(("the advisor's line, Spear and Dagger swapped", rom, t, "text"))
    # a Markdown table's rows turned round (PLAYING.md's weapon types)
    t = dict(texts)
    p = t["docs/PLAYING.md"]
    ms = re.search(r"^\| *Straight Sword *\|.*\n", p, re.M)
    mp = re.search(r"^\| *Spear *\|.*\n", p, re.M)
    if not ms or not mp:
        print("selftest: PLAYING.md has no Straight Sword and Spear table rows to mutate")
        ok = False
    else:
        a, b = sorted([ms, mp], key=lambda x: x.start())
        p2 = p[:a.start()] + b.group(0) + p[a.end():b.start()] + a.group(0) + p[b.end():]
        t["docs/PLAYING.md"] = p2
        cases.append(("PLAYING.md's type table, Straight Sword and Spear rows swapped", rom, t, "text"))
    # an HTML table's rows turned round (the booklet's)
    t = dict(texts)
    h = t["tools/manual/manual.html"]
    ms = re.search(r"^\s*<tr><td[^>]*>(?:<[^>]+>)*Straight Sword\b.*\n", h, re.M)
    mp = re.search(r"^\s*<tr><td[^>]*>(?:<[^>]+>)*Spear\b.*\n", h, re.M)
    if not ms or not mp:
        print("selftest: manual.html has no Straight Sword and Spear table rows to mutate")
        ok = False
    else:
        a, b = sorted([ms, mp], key=lambda x: x.start())
        t["tools/manual/manual.html"] = h[:a.start()] + b.group(0) + h[a.end():b.start()] + a.group(0) + h[b.end():]
        cases.append(("manual.html's type table, Straight Sword and Spear rows swapped", rom, t, "text"))
    # an element list turned round in prose
    t = dict(texts)
    for path in ("docs/PLAYING.md", "tools/manual/manual.html"):
        m = swap_first(t[path], "Wind", "Pearl")
        if m:
            t[path] = m
            cases.append(("%s's element list, wind and holy swapped" % path, rom, t, "text"))
            break
    else:
        print("selftest: no element list naming wind before holy to mutate")
        ok = False
    # a surface whose lists are gone (or no longer parse): the count rule, not a silent "in order"
    t = dict(texts)
    t["docs/design/multi-hit.md"] = ""
    cases.append(("multi-hit.md emptied", rom, t, "count"))
    for what, r, tx, rule in cases:
        f, _ = run(r, sym, tx)
        rules = {x for x, _ in f}
        if rule in rules:
            print("  mutant %-55s red: %s" % (what, rule))
        else:
            print("  mutant %-55s GREEN (should fail %s)" % (what, rule))
            ok = False
    print("check_weak_order selftest: %s (%d mutants, %d lists and tables read)"
          % ("ok" if ok else "FAILED", len(cases), n))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rom", default=os.path.join(ROOT, "build/ot6.sfc"))
    ap.add_argument("--dbg", default=os.path.join(ROOT, "ff6/rom/ff6-en.dbg"))
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return selftest(args)
    rom, sym, texts = read_inputs(args)
    fails, n = run(rom, sym, texts)
    for r, m in fails:
        print("check_weak_order: %s: %s" % (r, m))
    if fails:
        print("check_weak_order: %d place(s) out of the one order" % len(fails))
        return 1
    print("check_weak_order: the ROM's draw order and %d lists and tables in %d files name the keys in the one order: %s"
          % (n, len(SURFACES), ", ".join(ORDER)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
