#!/usr/bin/env python3
"""The field Treasure Hunter, Painter and Rune Knight pages' help lines (#549,
#563): one table, the generated includes, and the build check that the ROM
carries them.

Each page (skills.asm DrawThiefMenu, menu/ot6_painter_page.asm,
menu/ot6_runeknt_page.asm) shows the
help line of the row under the cursor in the help window at the top of the
screen, as the vanilla Skills pages and the esper rank page do: a learned
row says what the move does, a row not learned yet says how it is learned.
The lines are drawn in the menu's variable-width font, as the esper page's
are (tools/esper_ladder.py DESC), so the same width rule holds: the first
line fits DESC_WIDTH pixels.  A second line ({n}) sits under the page's
title box, which covers the help window's second line from its left edge
(x = 8 * the box's first column): the shared seven-tile box at column 22 on
the Painter page and Celes's, Locke's own fifteen-tile box at column 14 on
his, so each page has its own second-line width.

  python3 tools/kit_pages.py --write      write ff6/src/battle/ot6_kitpage_desc.inc
                                          and ot6_runepage_desc.inc
  python3 tools/kit_pages.py              check build/ot6.sfc against the table
  python3 tools/kit_pages.py --selftest   the check on the real ROM plus mutants

Sabin's Blitz page (skills.asm Ot6BlitzPageDraw) keeps vanilla's BlitzDesc
line for a learned row; a row not learned yet takes the BLITZ table's line,
which names the level BlitzLevelTbl (field/event.asm) teaches it at.

The check requires sixteen lines on Locke's page and on Relm's (eight rows
learned, eight locked), none empty, none over two lines, each line within
its width; a locked line for a row learned by level names the level
Ot6PaintRowTbl holds; and the ROM's strings, through its pointer tables, to
be the table's, row for row.

Celes's page lists rows that come and go with what she can cast, so its
lines are indexed by the row's id less $d0 (ot6_rune.asm: Runic, the eight
blade rows in element bit order, Break Blade), then one for Break Blade
not learned yet and one for Runic once its 3-BP bounce is learned: twelve.  Her rows are checked against
ot6_rune.asm: the names in Ot6RuneName's order, a blade line naming its own
element, and a boost promised on exactly the OT6_RUNE_LINES elements that
have a spell line to climb.
"""
from __future__ import annotations

import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import esper_ladder as el  # noqa: E402  the font, the codec, the dbg reader

DESC_WIDTH = el.DESC_WIDTH          # 223: the widest vanilla help line
# the second line runs from the help window's text start (x = 16) to the
# title box's left frame: x = 176 on the Painter page (the shared box), 112 on
# Locke's (his own wide box); a 161-pixel line touched the Painter box's frame
# (build/attempts/wt/v049-painter/help2/shots/painterpage_wor_help_row4.png)
LINE2_WIDTH = {"load": 150, "thief": 94, "paint": 150, "rune": 150, "blitz": 150}

# Rows in each page's order (Ot6ThiefRowTbl, Ot6PaintRowTbl): (learned, locked).
THIEF = [
    ("Steal", "Steals an item; boost: likelier", "Known from the start"),
    ("Filch", "Takes a shield; Locke gains 1 BP", "Known from the start"),
    ("Bestow", "Gives an ally the points you put{n}on it (1 to 3)", "Known from the start"),
    ("Mug", "A Fight that steals on each hit", "Learned escaping South Figaro"),
    ("Trickshot", "A thrown coin; ignores defense", "Learned on the Lete River"),
    ("Dismantle", "Corrodes defense, then stabs", "Learned at the Sealed Gate"),
    ("Appraise", "Reads weaknesses; boost: all", "Learned in Thamasa"),
    ("Master's Mark", "With 3 BP: robs and reads{n}every enemy",
     "Learned on Floating Continent"),
]
PAINT = [
    ("Sketch", "Draws an enemy's attack{n}Can glitch: save first", "Known from the start"),
    ("Makeup", "Ally's next boost: 1 free point{n}Refuses a boost", "Learned when Relm joins"),
    ("Tint", "Ally's weapon gets an element{n}4 turns; +1 ally/point", "Learned at level 18"),
    ("Varnish", "The next enemy hit on an ally{n}misses; +1 ally a point", "Learned at level 24"),
    ("Still Life", "A break lasts twice as long{n}Boost: +1 foe a point", "Learned at Owzer's mansion"),
    ("Underpainting", "Next weakness hit: 2 shields{n}Boost: +1 foe a point", "Learned at level 36"),
    ("Gesture", "An ally's turn comes up now{n}Boost: +1 ally a point", "Learned at level 42"),
    ("Masterpiece", "With 3 BP: each other ally{n}gets a free point", "Learned when Strago returns"),
]
# Celes's rows by id from $d0 (ot6_rune.asm): (name, the row's line, locked).
# Only Break Blade is ever shown locked: a blade row is listed when she can
# cast its element and not otherwise, and Runic comes with the command.
RUNE_BOOST, RUNE_NO_BOOST = "Boost it like %s", "Takes no boost"
RUNE = [
    ("Runic", "Absorbs a spell: MP, 1 BP and its{n}element on the blade", None),
    ("Fire", "Sword gets fire; swings once{n}" + RUNE_BOOST % "Fire", None),
    ("Ice", "Sword gets ice; swings once{n}" + RUNE_BOOST % "Ice", None),
    ("Bolt", "Sword gets bolt; swings once{n}" + RUNE_BOOST % "Bolt", None),
    ("Poison", "Sword gets poison; swings once{n}" + RUNE_BOOST % "Poison", None),
    ("Wind", "Sword gets wind; swings once{n}" + RUNE_NO_BOOST, None),
    ("Pearl", "Sword gets pearl; swings once{n}" + RUNE_NO_BOOST, None),
    ("Earth", "Sword gets earth; swings once{n}" + RUNE_NO_BOOST, None),
    ("Water", "Sword gets water; swings once{n}" + RUNE_NO_BOOST, None),
    ("Break Blade", "With 3 BP: for 3 turns, hits take{n}a shield, weak or not",
     "Learned on Floating Continent"),
]
# Runic's line once the Magitek factory has taught its 3-BP bounce (switch
# $0068, ot6_runicblade.asm): the page's twelfth line, after Break Blade's
# locked one (Ot6RunePageRows puts it in Runic's row then).
RUNIC_BOUNCE = "Absorbs spell: MP, 1 BP, element{n}3 BP: sends it back"
# Sabin's field Blitz page: a learned row's line is vanilla's (BlitzDesc, the
# blitz_desc text asset); a row not learned yet says how it is learned, as on
# Locke's and Relm's pages (the v0.62 opening audit: those rows were blank).
# The level is BlitzLevelTbl's (field/event.asm), checked below.  (name, None, locked)
BLITZ = [
    ("Pummel", None, "Known from the start"),
    ("AuraBolt", None, "Learned at level 6"),
    ("Suplex", None, "Learned at level 10"),
    ("Fire Dance", None, "Learned at level 15"),
    ("Mantra", None, "Learned at level 23"),
    ("Air Blade", None, "Learned at level 30"),
    ("Spiraler", None, "Learned at level 42"),
    ("Bum Rush", None, "Learned at level 70"),
]
# The three pages where the player picks a set (#592): Cyan's SwdTechs, Gau's
# rages, Strago's Lores.  A line for what is in the slot under the cursor, and the
# button under it: how to change it, or, once the set is the player's own, how to
# go back.  The words for the buttons are the same on all three.  In
# Ot6LoadoutHelpLine's order: the techs (BushidoName's), a rage and no rage, the
# Lores (AttackName's from record 58) and no Lore; then all of them again with the
# way back.
LOAD_AUTO, LOAD_OWN = "L or R: another %s", "Y: automatic again"
TECHS = [
    ("Dispatch", "One strong Curved cut"),
    ("Retort", "Waits, then answers a blow"),
    ("Slash", "Damage: half the enemy's HP"),
    ("Quadra Slam", "Four Curved cuts"),
    ("Empowerer", "Drains an enemy's HP and MP"),
    ("Stunner", "Cuts all enemies, may stop them"),
    ("Quadra Slice", "Four Wind cuts"),
    ("Cleave", "Kills every enemy that can die"),
]
RAGES = [("a rage", "Fights like this enemy"), ("no rage", "No rage in this row")]
LORES = [
    ("Condemned", "Starts an enemy's countdown"),
    ("Roulette", "Kills where the cursor stops"),
    ("CleanSweep", "Water hits all enemies"),
    ("Aqua Rake", "Wind and Water hit all enemies"),
    ("Aero", "Wind hits all enemies"),
    ("Blow Fish", "1000 damage, ignores defense"),
    ("Big Guard", "Safe and Shell on the party"),
    ("Revenge", "Damage: the HP the user lost"),
    ("Pearl Wind", "Heals all by the user's max HP"),
    ("L.5 Doom", "Kills if 5 divides the level"),
    ("L.4 Flare", "Hits if 4 divides the level"),
    ("L.3 Muddle", "Muddles if 3 divides the level"),
    ("Reflect???", "Ails enemies that have Rflect"),
    ("L? Pearl", "Pearl, by your GP's last digit"),
    ("Step Mine", "Hits harder the more you walk"),
    ("ForceField", "Nulls one element at random"),
    ("Dischord", "Halves an enemy's level"),
    ("Sour Mouth", "Many ailments on one enemy"),
    ("Pep Up", "The user leaves to heal an ally"),
    ("Rippler", "Swaps status with an enemy"),
    ("Stone", "Hurts and muddles an enemy"),
    ("Quasar", "Hits all, ignores defense"),
    ("GrandTrain", "Hits all hard, ignores defense"),
    ("Exploder", "The user dies to hurt an enemy"),
    ("no Lore", "No Lore in this row"),
]
LOAD = [(n, t + "{n}" + LOAD_AUTO % w, t + "{n}" + LOAD_OWN)
        for rows, w in ((TECHS, "tech"), (RAGES, "rage"), (LORES, "Lore")) for n, t in rows]
# ... and Dispatch while it is the only tech Cyan knows: there is no other to put there
LOAD.append(("Dispatch alone", TECHS[0][1], None))
PAGES = {"load": ("Ot6LoadPageDescPtrs", "Ot6LoadPageDescStr", LOAD),
         "thief": ("Ot6ThiefPageDescPtrs", "Ot6ThiefPageDescStr", THIEF),
         "paint": ("Ot6PaintPageDescPtrs", "Ot6PaintPageDescStr", PAINT),
         "rune": ("Ot6RunePageDescPtrs", "Ot6RunePageDescStr", RUNE),
         "blitz": ("Ot6BlitzPageDescPtrs", "Ot6BlitzPageDescStr", BLITZ)}
ROWS = {"load": 36, "thief": 8, "paint": 8, "rune": 10, "blitz": 8}
BATTLE = os.path.join(ROOT, "ff6", "src", "battle")
# Celes's lines go in an include of their own, read after ot6_rune.asm, so the
# first file's bytes and every bank-F0 symbol after it stay where they were.
OUTS = [(os.path.join(BATTLE, "ot6_kitpage_desc.inc"), ["thief", "paint"],
         ["; generated by tools/kit_pages.py --write from its THIEF and PAINT tables",
          "; (the field Treasure Hunter and Painter pages' help lines, #549); do not edit.",
          "; Sixteen lines a page: rows 0-7 learned, then rows 0-7 not learned yet."]),
        (os.path.join(BATTLE, "ot6_runepage_desc.inc"), ["rune"],
         ["; generated by tools/kit_pages.py --write from its RUNE table (the field",
          "; Rune Knight page's help lines, #563); do not edit.  Twelve lines: the",
          "; rows' ids $d0-$d9 in order, Break Blade not learned yet, and Runic once",
          "; its 3-BP bounce is learned."]),
        (os.path.join(BATTLE, "ot6_loadpage_desc.inc"), ["load"],
         ["; generated by tools/kit_pages.py --write from its LOAD table (the field",
          "; SwdTech, Rage and Lore pages' help lines, #592); do not edit.  Seventy-one lines:",
          "; a set the game picks, then the same rows with the player's own."]),
        (os.path.join(BATTLE, "ot6_blitzpage_desc.inc"), ["blitz"],
         ["; generated by tools/kit_pages.py --write from its BLITZ table (the field",
          "; Blitz page's lines for a row not learned yet); do not edit.  Eight lines,",
          "; one a Blitz in BlitzLevelTbl's order.  A learned row's line is BlitzDesc's."])]


def paint_levels():
    """Ot6PaintRowTbl's records (ot6_paint.asm): row -> the level that teaches it, or None."""
    src = open(os.path.join(ROOT, "ff6", "src", "battle", "ot6_paint.asm")).read()
    blk = src[src.index("Ot6PaintRowTbl:"):src.index("Ot6PaintCostTbl:")]
    out = []
    for m in re.finditer(r"\.byte\s+OT6_PAINT_\w+,\s*\$\w+,\s*(.+)", blk):
        args = [a.strip() for a in m.group(1).split(";")[0].split(",")]
        out.append(int(args[0]) if len(args) == 2 and args[1] == "0" and args[0] != "0" else None)
    return out


def blitz_levels():
    """BlitzLevelTbl (field/event.asm): the level each Blitz is learned at, in order."""
    src = open(os.path.join(ROOT, "ff6", "src", "field", "event.asm")).read()
    blk = src[src.index("BlitzLevelTbl:"):]
    return [int(x) for x in re.search(r"\.byte\s+([0-9, ]+)", blk).group(1).split(",")]


def rune_rows():
    """ot6_rune.asm: Ot6RuneName's names for ids $d0-$d9, and OT6_RUNE_LINES."""
    src = open(os.path.join(BATTLE, "ot6_rune.asm")).read()
    blk = src[src.index("Ot6RuneName:"):src.index("OT6_RUNE_BANLEN")]
    names = [m.group(1).replace("(sword)", "")
             for m in re.finditer(r"^\s+\.byte\s+[^;\n]*;\s*(\S[^\n]*?)\s*$", blk, re.M)]
    return names[0xd0 - 0xc8:], int(re.search(r"^OT6_RUNE_LINES\s*=\s*(\d+)", src, re.M).group(1))


def lore_names():
    """The Lores' names as the game prints them: attack_name_en.json's records 58-81."""
    import json
    t = json.load(open(os.path.join(ROOT, "ff6", "src", "text", "attack_name_en.json")))["text"]
    return [re.sub(r"\{[^}]*\}", "", x).strip() for x in t[58:82]]


def lines(page, pages=None):
    """The page's strings: each row's own line, then the locked lines there are
    (Locke's page and Relm's: rows 0-7 learned, then rows 0-7 locked)."""
    rows = (pages or PAGES)[page][2]
    out = [r[1] for r in rows if r[1] is not None] + [r[2] for r in rows if r[2] is not None]
    if page == "rune":
        out.append(RUNIC_BOUNCE)
    return out


def problems(dc, pages=None):
    pages = pages or PAGES
    widths = el.font_widths()
    out = []
    for page, (_, _, rows) in pages.items():
        if len(rows) != ROWS[page]:
            out.append("%s: %d rows, not %d" % (page, len(rows), ROWS[page]))
        for i, row in enumerate(rows):
            for kind, text in (("learned", row[1]), ("locked", row[2])):
                what = "%s row %d (%s) %s" % (page, i, row[0], kind)
                if text is None and (page == "rune" or row[0] == "Dispatch alone"
                                     or (page == "blitz" and kind == "learned")):
                    continue            # a row that is never shown locked (checked below)
                if text is None or not text.strip():
                    out.append("%s: no line" % what)
                    continue
                parts = text.split("{n}")
                if len(parts) > 2:
                    out.append("%s: more than two lines" % what)
                for k, part in enumerate(parts):
                    w = el.desc_width(dc, widths, part)
                    lim = DESC_WIDTH if k == 0 else LINE2_WIDTH[page]
                    if w > lim:
                        out.append("%s: line %d is %d pixels wide, over %d: %r" % (what, k + 1, w, lim, part))
                for b in el.desc_bytes(dc, text)[:-1]:
                    if 0x1c <= b <= 0x1f:
                        out.append("%s: byte $%02x is a LoadBigText control code" % (what, b))
    if "paint" in pages:
        for i, lv in enumerate(paint_levels()):
            if lv is not None and i < len(pages["paint"][2]):
                text = pages["paint"][2][i][2]
                if "level %d" % lv not in text:
                    out.append("paint row %d (%s) locked: Ot6PaintRowTbl teaches it at level %d, the line says %r"
                               % (i, pages["paint"][2][i][0], lv, text))
    if "blitz" in pages:
        for i, lv in enumerate(blitz_levels()):
            if i < len(pages["blitz"][2]):
                text = pages["blitz"][2][i][2] or ""
                want = "Known from the start" if lv <= 1 else "level %d" % lv
                if want not in text:
                    out.append("blitz row %d (%s) locked: BlitzLevelTbl teaches it at level %d, the line says %r"
                               % (i, pages["blitz"][2][i][0], lv, text))
    if "load" in pages:
        for i, n in enumerate(lore_names()):
            row = pages["load"][2][len(TECHS) + len(RAGES) + i]
            if row[0] != n:
                out.append("load: Lore %d is %r in AttackName, the table says %r" % (i, n, row[0]))
    if "rune" in pages:
        bounce = lines("rune", pages)[-1]
        for k, part in enumerate(bounce.split("{n}")):
            wd = el.desc_width(dc, widths, part)
            if wd > (DESC_WIDTH if k == 0 else LINE2_WIDTH["rune"]):
                out.append("rune: Runic's bounce line, line %d is %d pixels wide: %r" % (k + 1, wd, part))
        if "3 BP" not in bounce or len(bounce.split("{n}")) > 2:
            out.append("rune: Runic's bounce line does not name 3 BP in two lines: %r" % bounce)
        rows = pages["rune"][2]
        names, nlines = rune_rows()
        for i, row in enumerate(rows):
            if i < len(names) and row[0] != names[i]:
                out.append("rune row %d: Ot6RuneName's row $%02x is %r, the table says %r"
                           % (i, 0xd0 + i, names[i], row[0]))
            if (row[2] is not None) != (i == len(rows) - 1):
                out.append("rune row %d (%s): only Break Blade, the last row, has a locked line" % (i, row[0]))
            if 1 <= i <= 8 and row[1]:
                if "gets %s;" % row[0].lower() not in row[1]:
                    out.append("rune row %d (%s): the blade line does not name its element: %r" % (i, row[0], row[1]))
                want = RUNE_BOOST % row[0] if i <= nlines else RUNE_NO_BOOST
                if not row[1].endswith("{n}" + want):
                    out.append("rune row %d (%s): OT6_RUNE_LINES is %d, so its line ends %r, not %r"
                               % (i, row[0], nlines, want, row[1].split("{n}")[-1]))
    return out


def write():
    dc = el.desc_codec()
    bad = problems(dc)
    if bad:
        raise SystemExit("\n".join(bad))
    for path, pages, header in OUTS:
        out = list(header)
        for page in pages:
            ptrs, strs, _ = PAGES[page]
            texts = lines(page)
            out += ["", ptrs + ":"]
            off = 0
            for t in texts:
                out.append("        .word   $%04x   ; %s" % (off, t))
                off += len(el.desc_bytes(dc, t))
            out.append(strs + ":")
            for t in texts:
                out.append("        .byte   " + ",".join("$%02x" % x for x in el.desc_bytes(dc, t)) + "   ; " + t)
        open(path, "w").write("\n".join(out) + "\n")
        print("wrote", path)


def check_rom(rom, dbg_text, dc, pages=None):
    out = problems(dc, pages)
    for page, (ptrs, strs, _) in (pages or PAGES).items():
        tp = el.rom_off(el.sym(dbg_text, ptrs))
        ts = el.rom_off(el.sym(dbg_text, strs))
        for i, t in enumerate(lines(page, pages)):
            off = rom[tp + 2 * i] | (rom[tp + 2 * i + 1] << 8)
            end = rom.index(b"\0", ts + off)
            if list(rom[ts + off:end + 1]) != el.desc_bytes(dc, t):
                out.append("%s line %d: the ROM's help line is not %r" % (page, i, t))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--rom", default=os.path.join(ROOT, "build", "ot6.sfc"))
    ap.add_argument("--dbg", default=os.path.join(ROOT, "ff6", "rom", "ff6-en.dbg"))
    a = ap.parse_args()
    if a.write:
        write()
        return 0
    rom = open(a.rom, "rb").read()
    dbg_text = open(a.dbg).read()
    dc = el.desc_codec()
    bad = check_rom(rom, dbg_text, dc)
    if bad:
        print("\n".join(bad))
        print("kit_pages: FAIL")
        return 1
    if a.selftest:
        miss = 0
        ts = el.rom_off(el.sym(dbg_text, "Ot6PaintPageDescStr"))
        tp = el.rom_off(el.sym(dbg_text, "Ot6ThiefPageDescPtrs"))
        rp = el.rom_off(el.sym(dbg_text, "Ot6RunePageDescPtrs"))
        lp = el.rom_off(el.sym(dbg_text, "Ot6LoadPageDescPtrs"))
        bp = el.rom_off(el.sym(dbg_text, "Ot6BlitzPageDescPtrs"))
        rom_mutants = [
            ("a Painter line's first letter changes", ts, rom[ts] ^ 0x01, "paint line 0"),
            ("Mug's learned line points at its locked line", tp + 2 * 3, rom[tp + 2 * 11], "thief line 3"),
            ("Break Blade's line points at its locked line", rp + 2 * 9, rom[rp + 2 * 10], "rune line 9"),
            ("Runic's bounce line points at Runic's", rp + 2 * 11, rom[rp + 2 * 0], "rune line 11"),
            ("the Ice Blade's line points at the Fire Blade's", rp + 2 * 2, rom[rp + 2 * 1], "rune line 2"),
            ("Aero's line points at Aqua Rake's", lp + 2 * 14, rom[lp + 2 * 13], "load line 14"),
            ("AuraBolt's locked line points at Suplex's", bp + 2 * 1, rom[bp + 2 * 2], "blitz line 1"),
        ]
        for what, off, val, needle in rom_mutants:
            m = bytearray(rom)
            m[off] = val
            got = check_rom(bytes(m), dbg_text, dc)
            ok = any(needle in p for p in got)
            print("mutant %-52s %s" % (what, "red" if ok else "MISSED"))
            miss += not ok

        def edited(page, i, col, text):
            p = {k: (v[0], v[1], [list(r) for r in v[2]]) for k, v in PAGES.items()}
            p[page][2][i][col] = text
            return p
        table_mutants = [
            ("Gesture's line is missing", edited("paint", 6, 1, ""), "paint row 6 (Gesture) learned: no line"),
            ("Tint's locked line names the wrong level", edited("paint", 2, 2, "Learned at level 20"),
             "teaches it at level 18"),
            ("Steal's line runs past the window", edited("thief", 0, 1, THIEF[0][1] + " and rarer"),
             "thief row 0 (Steal) learned: line 1 is"),
            ("a Painter second line runs under the title box", edited("paint", 2, 1,
             "Ally's weapon gets an element{n}for four of the ally's turns"), "line 2 is"),
            ("a line of three", edited("thief", 7, 1, "a{n}b{n}c"), "more than two lines"),
            ("the Earth Blade's line promises a boost", edited("rune", 7, 1,
             "Sword gets earth; swings once{n}" + RUNE_BOOST % "Earth"), "rune row 7 (Earth): OT6_RUNE_LINES is"),
            ("the Ice Blade's line names fire", edited("rune", 2, 1, RUNE[1][1]),
             "rune row 2 (Ice): the blade line does not name its element"),
            ("the Rune Knight's rows leave Ot6RuneName's order",
             {**PAGES, "rune": PAGES["rune"][:2] + ([RUNE[0], RUNE[2], RUNE[1]] + RUNE[3:],)},
             "Ot6RuneName's row $d1 is 'Fire'"),
            ("Runic's second line runs under the title box", edited("rune", 0, 1,
             "Absorbs a spell: MP, 1 BP and its{n}element stays on the blade"),
             "rune row 0 (Runic) learned: line 2 is"),
            ("two Lores change places", {**PAGES, "load": PAGES["load"][:2] + (LOAD[:10] + [LOAD[11], LOAD[10]] + LOAD[12:],)},
             "Lore 0 is 'Condemned' in AttackName"),
            ("a Lore's line runs past the window", edited("load", 16, 1, LOAD[16][1].replace("party", "whole party too")),
             "load row 16 (Big Guard) learned: line 1 is"),
            ("Suplex's locked line names the wrong level", edited("blitz", 2, 2, "Learned at level 12"),
             "BlitzLevelTbl teaches it at level 10"),
            ("a Blitz row has no locked line", edited("blitz", 5, 2, ""), "blitz row 5 (Air Blade) locked: no line"),
            ("Break Blade has no locked line", edited("rune", 9, 2, None),
             "only Break Blade, the last row, has a locked line"),
        ]
        for what, p, needle in table_mutants:
            got = problems(dc, p)
            ok = any(needle in x for x in got)
            print("mutant %-52s %s" % (what, "red" if ok else "MISSED"))
            miss += not ok
        if miss:
            print("kit_pages selftest: FAIL")
            return 1
        print("kit_pages selftest: OK")
        return 0
    print("kit_pages: OK -- %d help lines, each in the ROM and within the window"
          % sum(len(lines(p)) for p in PAGES))
    return 0


if __name__ == "__main__":
    sys.exit(main())
