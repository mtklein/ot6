#!/usr/bin/env python3
"""The six weapon classes' tables in the built ROM, against the design (#566).

    python3 tools/check_six_classes.py [--rom build/ot6.sfc] [--dbg ff6/rom/ff6-en.dbg]
    python3 tools/check_six_classes.py --selftest
    python3 tools/check_six_classes.py --rom build/mutants/sixpike.sfc --red weapon

The design is written once, below (DESIGN, FAMILIES, SKILLS, KIT, ART), from
the issue and the owner's grouping of 2026-11-23 (tools/six_classes/REGROUP.md;
claws to Dagger and the curved swords to Katana on 2026-11-24),
not copied from the tables or from tools/six_classes/classes.py, which writes
them: six classes, Sword $01, Dagger $02, Blunt $04, Ranged $08, Katana $10,
Spear $20, and a null-break property $80.  Read from the ROM through
ff6-en.dbg's symbols and held to it, rule by rule:

  weapon  every item id's byte in Ot6WeapClassTbl (256 of them: a weapon's
          family, the four classed Tools, the empty hand, and $00 for
          everything else)
  icon    the icon each classed hand weapon's name wears (ItemName's first
          byte) is its class's glyph; the Heal Rod wears the classless
          mark and the Tools the tool icon; the Inviz and Shadow Edges,
          which deal no damage and have no class, wear the classless mark,
          not the skeans' icon (that would read RANGED)
  type    the word the item menu draws for that icon (ItemTypeName[icon -
          $D8], menu/item.asm LoadItemTypeName) is the class's, and the
          skeans' is Ranged's; the classless mark's is "-----"
  glyph   Ot6ClassGlyphTbl, the HUD's cell for each class bit, is the same
          six cells, all different, and all white (Ot6ElemPalTbl 8..13)
  font    those six cells' art in the ROM's small font differs pairwise, and
          is vanilla FF6's own item-type icon for each (ART, #571)
  skill   Ot6SkillClassTbl holds exactly the design's (ability, class) rows
  kit     Ot6KitClassTbl: a thief's hit, the coins, Umaro's club, a hire,
          Gau's own body (Blunt, #581)
  fang    Ot6WeaponClass gives Gau's own body its class: it tests
          the swinging character against Gau, and loads his body's class
          byte (the routine's bytes; its behaviour in a battle is
          tools/tests/battle_sixgau.lua)
  msg     Ot6ClassMsgTbl names each class's attack message, and that
          message's text in the ROM is "Weak against <the class>"

No emulator.  --selftest runs every rule against the built ROM with one
byte changed (a mutant per rule: each must fail its own rule and no other
rule's mutant may pass unnoticed), and the unchanged ROM, which must pass.
--red RULE is the negative on a mutant ROM file (tools/build/mutant_rom.py):
exit 0 only when that ROM fails, and fails RULE.
A battle on a body weak to each class is tools/tests/battle_sixchip.lua;
the HUD's cells drawn in a battle are tools/tests/battle_sixhud.lua.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SWORD, DAGGER, BLUNT, RANGED, KATANA, SPEAR, NULLBRK = 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x80

# class bit -> (name, the font cell its glyph is, the item menu's type word,
# its attack message, that message's text), in bit order
DESIGN = [
    (SWORD, "sword", 0xD9, "STRAIGHT", 0x45, "Weak against straight swords"),
    (DAGGER, "dagger", 0xD8, "DAGGER", 0x46, "Weak against daggers"),
    (BLUNT, "blunt", 0xDC, "BLUNT", 0x47, "Weak against blunt weapons"),
    (RANGED, "ranged", 0xDE, "RANGED", 0x48, "Weak against ranged weapons"),
    (KATANA, "curved", 0xDB, "CURVED", 0x4A, "Weak against curved swords"),
    (SPEAR, "spear", 0xDA, "SPEAR", 0x4B, "Weak against spears"),
]
GLYPH = {bit: cell for bit, _, cell, _, _, _ in DESIGN}
NAME = {bit: name for bit, name, _, _, _, _ in DESIGN}
WORD = {cell: word for _, _, cell, word, _, _ in DESIGN}
NOCLASS_ICON, TOOL_ICON, SCROLL_ICON = 0xE0, 0xE5, 0xE6
WORD[NOCLASS_ICON], WORD[TOOL_ICON] = "-----", "TOOL"
# the three damaging skeans (Fire Skean, Water Edge, Bolt Edge) and the icon
# their names wear; their throws are Ranged (SKILLS: spells $51-$53)
SKEANS, SKEAN_ICON = (0xAB, 0xAC, 0xAD), SCROLL_ICON
# the Inviz Edge and the Shadow Edge: thrown for their status, no damage and
# no class (Ot6WeapClassTbl $00; docs/design/kits.md, Shadow's list), so they
# wear the classless mark, whose word is "-----"
EDGES = (0xAE, 0xAF)


def ids(*parts):
    out = []
    for p in parts:
        out += list(range(p[0], p[1] + 1)) if isinstance(p, tuple) else [p]
    return out


# the families: every item id that carries a class (everything else is $00)
FAMILIES = {
    # daggers; ninja blades; the claws (Mithril Claw, Poison Claw, Dragon Claw,
    # Tiger Fangs; owner 2026-11-24: "claws just feels like daggers")
    DAGGER: ids((0x00, 0x09), (0x25, 0x2A), 0x54, 0x56, 0x58, 0x59),
    # the straight swords
    SWORD: ids(0x0A, 0x0C, 0x0E, 0x0F, (0x10, 0x14), 0x17, 0x18, (0x1A, 0x1C)),
    # spears
    SPEAR: ids((0x1D, 0x24)),
    # katanas; the curved swords (RegalCutlass, Flame Sabre, Falchion, Soul
    # Sabre, Scimitar; owner 2026-11-24)
    KATANA: ids((0x2B, 0x32), 0x0B, 0x0D, 0x15, 0x16, 0x19),
    # rods (not the Heal Rod), brushes; the Flail, Morning Star, Bone Club;
    # the knuckles (MetalKnuckle, Kaiser, Fire Knuckle)
    BLUNT: ids((0x34, 0x40), 0x44, 0x46, 0x4A, 0x53, 0x55, 0x57),
    # the thrown stars; the boomerang family and the Hawk Eye; cards, Trump,
    # dice; darts
    RANGED: ids((0x41, 0x43), 0x45, 0x47, 0x48, 0x49, 0x4B, 0x4C, 0x4D, 0x50, 0x51, 0x4E, 0x4F),
}
FIXED_DICE, HEAL_ROD, EMPTY_HAND = 0x52, 0x33, 0xFF
# the classed Tools: Chain Saw; Drill; Air Anchor, AutoCrossbow
TOOLS = {0xA6: SWORD, 0xA8: SPEAR, 0xA9: RANGED, 0xAA: RANGED}
LAST_HAND_WEAPON = 0x59

# ability id -> class (Ot6SkillClassTbl's rows, all of them)
SKILLS = {
    0x55: KATANA, 0x57: KATANA, 0x58: KATANA, 0x5A: KATANA, 0x5C: KATANA,   # SwdTech
    0x5D: BLUNT, 0x5F: BLUNT, 0x64: BLUNT,                                  # Pummel, Suplex, Bum Rush
    0x8A: RANGED,                                                           # TekMissile
    0x51: RANGED, 0x52: RANGED, 0x53: RANGED,                               # the three damaging skeans
}
# Ot6KitClassTbl: a thief's hit, the coins, Umaro's club, what a hire may
# swing, Gau's own body (his empty hand, and either hand while he rages; #581)
KIT = [("a thief's hit", DAGGER), ("the coins", RANGED), ("Umaro's club", BLUNT),
       ("a hire's swing", SWORD | DAGGER | BLUNT | RANGED | KATANA | SPEAR), ("Gau's own body", BLUNT)]
GAU = 0x0B

# the six icons (' ' 0 clear, '.' 1 shadow, 'o' 2 grey, '#' 3 white): since #571 each is FF6's
# own item-type icon nearest Octopath's (owner, 2026-11-28: "use the preexisting game weapon type
# icon that most closely resembles the octopath one"; Ranged: "let's stick with shuriken"), the
# vanilla font's cells (the rod's head raised from grey to white, below).  v0.51-v0.53 redrew the spear, dagger and blunt cells and mirrored
# the katana (build/attempts/wt/v051-six-classes/glyphs-v3.png); the old and new rows side by side
# are build/attempts/wt/v054-octopath/icons/old-new.png.  The katana stays mirrored (owner, 2026-11-30).
ART = {
    SWORD: [  # $D9, the sword
        "#o      ",
        "#oo     ",
        ".#oo    ",
        " .#oo # ",
        "  .#oo #",
        "   .#o# ",
        "   #.## ",
        "   .# .#"],
    SPEAR: [  # $DA, the lance
        "#o      ",
        "o##     ",
        ".#o #   ",
        " ..#    ",
        "  #.o   ",
        " ...oo  ",
        "    .oo ",
        "     .oo"],
    DAGGER: [  # $D8, the dagger
        "        ",
        "        ",
        "  #o    ",
        "  .#o   ",
        "   .#o  ",
        "    ..o ",
        "    .ooo",
        "     .oo"],
    KATANA: [  # $DB, the katana: vanilla's mirrored left to right, so it leans the other way from the
        # sword (owner, 2026-11-30: "i like that you made katanas point the other way. let's keep that
        # axis swap for katana")
        "       #",
        "      o#",
        "     o#.",
        "    o#. ",
        " # o#.  ",
        "  #..   ",
        " o.#    ",
        "#. .    "],
    RANGED: [  # $DE, a drawn bow and arrow (owner, 2026-12-18): FF6's shuriken read as a
        "### ### ",  # letter X after a name ("TekMissileX", "AutoCrossbowX"; the v0.62 opening
        " o.# ## ",  # audit).  The tips at the top left and bottom right, the grey string the
        "  o # # ",  # straight diagonal between them, the bow curving away to the top right,
        "   # #  ",  # and the arrow from the lower left through the string, square to it, its
        "  # o # ",  # wide head in the top-right corner past the curve (the owner's pick of three).
        " # . o# ",  # Column 7 is blank: an item's name follows the icon, and the head
        "# .   # ",  # ran into its first letter
        " .      "],
    BLUNT: [  # $DC, the rod: vanilla's drew it in grey alone, the '?' grey; its head is raised to the white
        " ###    ",  # stroke the other five are drawn in, so a revealed Blunt does not read as an unrevealed
        "####    ",  # weakness (#397's rule: the gauge and the types white, the '?' grey)
        "##.##   ",
        ".#.##   ",
        " ...oo  ",
        "    .oo ",
        "     .oo",
        "      .."],
}


def load_syms(dbg_path):
    text = open(dbg_path, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'\bname="([A-Za-z0-9_]+)",[^\n]*\bval=0x([0-9A-Fa-f]+)', text):
        out.setdefault(m.group(1), int(m.group(2), 16) & 0x3FFFFF)
    return out


def char_table():
    t = {}
    for name in ("text_en", "small_symbols_en"):
        d = json.load(open(os.path.join(ROOT, "ff6", "tools", "char_table", name + ".json"), encoding="utf-8"))
        for k, v in d.items():
            t[int(k, 16)] = v[0] if isinstance(v, list) else v
    return t


def decode(b, table):
    out = []
    for c in b:
        if c == 0x00:
            break
        out.append(" " if c in (0xFE, 0xFF) else table.get(c, "{%02X}" % c))
    return "".join(out).rstrip()


def tile(rom, font, cell):
    t = rom[font + cell * 16: font + cell * 16 + 16]
    return ["".join(" .o#"[((t[2 * r] >> (7 - c)) & 1) | (((t[2 * r + 1] >> (7 - c)) & 1) << 1)]
                    for c in range(8)) for r in range(8)]


def want_weapon_byte(item):
    for cls, members in FAMILIES.items():
        if item in members:
            return cls
    if item == FIXED_DICE:
        return RANGED | NULLBRK
    if item == EMPTY_HAND:
        return BLUNT
    return TOOLS.get(item, 0x00)


def check(rom, sym, table):
    """-> list of (rule, message) failures."""
    bad = []

    def fail(rule, msg):
        bad.append((rule, msg))

    # weapon: all 256 bytes
    wt = sym["Ot6WeapClassTbl"]
    for item in range(256):
        got, want = rom[wt + item], want_weapon_byte(item)
        if got != want:
            fail("weapon", "item $%02X: Ot6WeapClassTbl has $%02X, the design $%02X" % (item, got, want))

    # icon and type: the name each classed hand weapon wears, and its word
    names, types = sym["ItemName"], sym["ItemTypeName"]

    def icon(item):
        return rom[names + item * 13]

    def word(cell):
        return decode(rom[types + (cell - 0xD8) * 8: types + (cell - 0xD8) * 8 + 8], table)
    for item in range(LAST_HAND_WEAPON + 1):
        cls = want_weapon_byte(item) & 0x7F
        want = GLYPH[cls] if cls else NOCLASS_ICON
        nm = decode(rom[names + item * 13 + 1: names + item * 13 + 13], table)
        if icon(item) != want:
            fail("icon", "item $%02X %s wears icon $%02X, its class's (%s) is $%02X"
                 % (item, nm, icon(item), NAME.get(cls, "none"), want))
        elif word(want) != WORD[want]:
            fail("type", "item $%02X %s: the item menu's word for icon $%02X is %r, the design's %r"
                 % (item, nm, want, word(want), WORD[want]))
    # the skeans: thrown, so their throw is Ranged (SKILLS $51-$53), and the
    # word beside their icon says so, as the Shuriken's does (the v0.63 World
    # of Balance audit: "SKEAN" beside "RANGED")
    for item in SKEANS:
        nm = decode(rom[names + item * 13 + 1: names + item * 13 + 13], table)
        if icon(item) != SKEAN_ICON:
            fail("icon", "skean $%02X %s wears icon $%02X, not the skean icon $%02X" % (item, nm, icon(item), SKEAN_ICON))
        elif word(SKEAN_ICON) != WORD[GLYPH[RANGED]]:
            fail("type", "skean $%02X %s: the item menu's word for icon $%02X is %r, Ranged's %r"
                 % (item, nm, SKEAN_ICON, word(SKEAN_ICON), WORD[GLYPH[RANGED]]))
    for item in EDGES:
        nm = decode(rom[names + item * 13 + 1: names + item * 13 + 13], table)
        if want_weapon_byte(item) != 0:
            fail("weapon", "edge $%02X %s: the design gives it a class" % (item, nm))
        if icon(item) != NOCLASS_ICON:
            fail("icon", "edge $%02X %s wears icon $%02X (%r), not the classless mark $%02X"
                 % (item, nm, icon(item), word(icon(item)), NOCLASS_ICON))
        elif word(NOCLASS_ICON) != WORD[NOCLASS_ICON]:
            fail("type", "edge $%02X %s: the item menu's word for icon $%02X is %r, not %r"
                 % (item, nm, NOCLASS_ICON, word(NOCLASS_ICON), WORD[NOCLASS_ICON]))
    for item in TOOLS:
        if icon(item) != TOOL_ICON:
            fail("icon", "tool $%02X wears icon $%02X, not the tool icon $%02X" % (item, icon(item), TOOL_ICON))

    # glyph: the HUD's cells, their palette rows
    gt, pt = sym["Ot6ClassGlyphTbl"], sym["Ot6ElemPalTbl"]
    cells = [rom[gt + i] for i in range(6)]
    for i, (bit, name, cell, _, _, _) in enumerate(DESIGN):
        if cells[i] != cell:
            fail("glyph", "Ot6ClassGlyphTbl[%d] (%s) is $%02X, the design's cell $%02X" % (i, name, cells[i], cell))
        if rom[pt + 8 + i] != 0:
            fail("glyph", "Ot6ElemPalTbl[%d] (%s) is $%02X, not white ($00)" % (8 + i, name, rom[pt + 8 + i]))
    if len(set(cells)) != 6:
        fail("glyph", "Ot6ClassGlyphTbl's six cells are not six different cells: %s"
             % " ".join("$%02X" % c for c in cells))

    # font: the six cells' art
    font = sym["SmallFontGfx"]
    art = {bit: tile(rom, font, cell) for bit, _, cell, _, _, _ in DESIGN}
    for i, (a, an, _, _, _, _) in enumerate(DESIGN):
        for b, bn, _, _, _, _ in DESIGN[i + 1:]:
            if art[a] == art[b]:
                fail("font", "the %s and %s glyphs are the same picture" % (an, bn))
        if not any(c != " " for r in art[a] for c in r):
            fail("font", "the %s glyph is blank" % an)
    for bit, rows in ART.items():
        if art[bit] != rows:
            fail("font", "the %s glyph (cell $%02X) is not the design's art:\n%s"
                 % (NAME[bit], GLYPH[bit], "\n".join("      |%s|  want |%s|" % (g, w) for g, w in zip(art[bit], rows))))

    # skill: exactly the design's rows
    st, got = sym["Ot6SkillClassTbl"], {}
    for i in range(64):
        a = rom[st + i * 2]
        if a == 0xFF:
            break
        if a in got:
            fail("skill", "Ot6SkillClassTbl lists ability $%02X twice" % a)
        got[a] = rom[st + i * 2 + 1]
    else:
        fail("skill", "Ot6SkillClassTbl has no $FF end in 64 rows")
    for a in sorted(set(got) | set(SKILLS)):
        if got.get(a) != SKILLS.get(a):
            fail("skill", "ability $%02X: Ot6SkillClassTbl has %s, the design %s" % (
                a, "$%02X" % got[a] if a in got else "no row", "$%02X" % SKILLS[a] if a in SKILLS else "no row"))

    # kit
    kt = sym["Ot6KitClassTbl"]
    for i, (what, want) in enumerate(KIT):
        if rom[kt + i] != want:
            fail("kit", "Ot6KitClassTbl[%d] (%s) is $%02X, the design $%02X" % (i, what, rom[kt + i], want))

    # fang: Ot6WeaponClass tests the swinging character against Gau (cmp #GAU
    # after lda $3ed8,x) and loads the fangs' class (lda #class) on that path
    wc = sym["Ot6WeaponClass"]
    body = bytes(rom[wc: wc + 0x50])
    at = body.find(bytes([0xBD, 0xD8, 0x3E, 0xC9]))
    if at < 0 or body[at + 4] != GAU:
        fail("fang", "Ot6WeaponClass does not compare the swinging character ($3ED8,x) with Gau ($%02X): %s"
             % (GAU, "the compare is against $%02X" % body[at + 4] if at >= 0 else "no such compare"))
    fang = body.find(bytes([0x68, 0xFA, 0xA9]))            # pla / plx / lda #class: the @fang arm
    if fang < 0 or body[fang + 3] != KIT[4][1]:
        fail("fang", "Ot6WeaponClass's fang arm loads %s, the design $%02X (Blunt)"
             % ("$%02X" % body[fang + 3] if fang >= 0 else "nothing found", KIT[4][1]))

    # msg: the table, and the text of the message it names
    mt, ptrs, base = sym["Ot6ClassMsgTbl"], sym["AttackMsgPtrs"], sym["AttackMsg"] & 0xFF0000
    for i, (bit, name, _, _, msg, text) in enumerate(DESIGN):
        got = rom[mt + i]
        if got != msg:
            fail("msg", "Ot6ClassMsgTbl[%d] (%s) is message $%02X, the design's $%02X" % (i, name, got, msg))
        p = base | rom[ptrs + msg * 2] | (rom[ptrs + msg * 2 + 1] << 8)
        said = decode(rom[p: p + 40], table)
        if said != text:
            fail("msg", "attack message $%02X reads %r, the design's %r" % (msg, said, text))
    return bad


def load(rom_path, dbg_path):
    return bytearray(open(rom_path, "rb").read()), load_syms(dbg_path), char_table()


def selftest(rom_path, dbg_path):
    rom, sym, table = load(rom_path, dbg_path)
    ok = True
    bad = check(rom, sym, table)
    if bad:
        ok = False
        print("  SELFTEST FAIL: the built ROM does not pass (%d): %s" % (len(bad), bad[0][1]))
    font = sym["SmallFontGfx"]
    sword = bytes(rom[font + 0xD9 * 16: font + 0xD9 * 16 + 16])
    # one byte (or one tile) changed per mutant: (what, offset, new bytes, the rule that must go red)
    wc = sym["Ot6WeaponClass"]
    gau_cmp = bytes(rom[wc: wc + 0x50]).find(bytes([0xBD, 0xD8, 0x3E, 0xC9])) + 4
    fang_lda = bytes(rom[wc: wc + 0x50]).find(bytes([0x68, 0xFA, 0xA9])) + 3
    mutants = [
        ("the Mithril Pike a sword", sym["Ot6WeapClassTbl"] + 0x1D, [SWORD], "weapon"),
        ("the Imperial (a ninja blade) a katana", sym["Ot6WeapClassTbl"] + 0x25, [KATANA], "weapon"),
        ("the Mithril Claw (a claw) a katana", sym["Ot6WeapClassTbl"] + 0x54, [KATANA], "weapon"),
        ("the RegalCutlass (a curved sword) a sword", sym["Ot6WeapClassTbl"] + 0x0B, [SWORD], "weapon"),
        ("the MetalKnuckle a katana", sym["Ot6WeapClassTbl"] + 0x53, [KATANA], "weapon"),
        ("the Mithril Rod ranged", sym["Ot6WeapClassTbl"] + 0x34, [RANGED], "weapon"),
        ("the Hawk Eye a dagger", sym["Ot6WeapClassTbl"] + 0x49, [DAGGER], "weapon"),
        ("the AutoCrossbow a spear", sym["Ot6WeapClassTbl"] + 0xAA, [SPEAR], "weapon"),
        ("the Heal Rod blunt", sym["Ot6WeapClassTbl"] + HEAL_ROD, [BLUNT], "weapon"),
        ("the Fixed Dice without null-break", sym["Ot6WeapClassTbl"] + FIXED_DICE, [RANGED], "weapon"),
        ("a helmet with a class", sym["Ot6WeapClassTbl"] + 0x6A, [BLUNT], "weapon"),
        ("the empty hand classless", sym["Ot6WeapClassTbl"] + EMPTY_HAND, [0x00], "weapon"),
        ("the Ashura's name wearing the sword", sym["ItemName"] + 0x2B * 13, [0xD9], "icon"),
        ("the Dirk's name wearing the spear", sym["ItemName"] + 0x00 * 13, [0xDA], "icon"),
        ("the Shuriken's name wearing the dagger", sym["ItemName"] + 0x41 * 13, [0xD8], "icon"),
        ("the blunt icon's word misspelt", sym["ItemTypeName"] + 4 * 8, [0x80], "type"),
        ("the Inviz Edge's name wearing the skeans' icon", sym["ItemName"] + 0xAE * 13, [SKEAN_ICON], "icon"),
        ("the Shadow Edge's name wearing the skeans' icon", sym["ItemName"] + 0xAF * 13, [SKEAN_ICON], "icon"),
        ("the skeans' word not Ranged's", sym["ItemTypeName"] + (SKEAN_ICON - 0xD8) * 8, [0x80], "type"),
        ("katana drawing the sword's cell", sym["Ot6ClassGlyphTbl"] + 4, [0xD9], "glyph"),
        ("spear in a colour", sym["Ot6ElemPalTbl"] + 13, [0x04], "glyph"),
        ("the katana cell holding the sword's picture", font + 0xDB * 16, list(sword), "font"),
        ("one pixel of the mallet", font + 0xDC * 16, [rom[font + 0xDC * 16] ^ 0x01], "font"),
        ("SwdTech Dispatch a sword", sym["Ot6SkillClassTbl"] + 1, [SWORD], "skill"),
        ("TekMissile a spear", sym["Ot6SkillClassTbl"] + 17, [SPEAR], "skill"),
        ("a skill row's ability moved", sym["Ot6SkillClassTbl"] + 16, [0x8B], "skill"),
        ("the table ended early", sym["Ot6SkillClassTbl"] + 22, [0xFF], "skill"),
        ("a thief's hit a spear", sym["Ot6KitClassTbl"], [SPEAR], "kit"),
        ("a hire four classes wide", sym["Ot6KitClassTbl"] + 3, [0x0F], "kit"),
        ("Gau's hands dagger, in the kit table", sym["Ot6KitClassTbl"] + 4, [DAGGER], "kit"),
        ("the fang test against Sabin", wc + gau_cmp, [0x05], "fang"),
        ("the fang arm loading dagger", wc + fang_lda, [DAGGER], "fang"),
        ("katana showing the sword's line", sym["Ot6ClassMsgTbl"] + 4, [0x45], "msg"),
        ("the spears' line one letter off", (sym["AttackMsg"] & 0xFF0000)
         | rom[sym["AttackMsgPtrs"] + 0x4B * 2] | (rom[sym["AttackMsgPtrs"] + 0x4B * 2 + 1] << 8), [0x80], "msg"),
    ]
    for what, off, new, rule in mutants:
        m = bytearray(rom)
        if bytes(m[off: off + len(new)]) == bytes(new):
            ok = False
            print("  SELFTEST FAIL: mutant '%s' changes nothing" % what)
            continue
        m[off: off + len(new)] = bytes(new)
        rules = sorted({r for r, _ in check(m, sym, table)})
        if rule not in rules:
            ok = False
            print("  SELFTEST FAIL: mutant '%s' (ROM $%06X) did not fail rule '%s' (failed: %s)"
                  % (what, off, rule, ", ".join(rules) or "nothing"))
        else:
            print("  mutant %-46s red: %s" % (what, ", ".join(rules)))
    print("check_six_classes selftest: " + ("ok (%d mutants)" % len(mutants) if ok else "FAILED"))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=os.path.join(ROOT, "build", "ot6.sfc"))
    ap.add_argument("--dbg", default=os.path.join(ROOT, "ff6", "rom", "ff6-en.dbg"))
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--red", metavar="RULE", help="the ROM must fail this rule (a mutant ROM's negative)")
    args = ap.parse_args()
    if args.selftest:
        return selftest(args.rom, args.dbg)
    rom, sym, table = load(args.rom, args.dbg)
    bad = check(rom, sym, table)
    if args.red:
        hit = [m for r, m in bad if r == args.red]
        if not hit:
            print("six classes: FAIL -- %s must fail rule '%s' and %s" % (args.rom, args.red, "failed only: "
                  + ", ".join(sorted({r for r, _ in bad})) if bad else "passed"))
            return 1
        print("six classes: %s is red as it must be: FAIL %s %s" % (os.path.relpath(args.rom, ROOT), args.red, hit[0]))
        return 0
    if bad:
        print("six classes: %d failure(s) in %s" % (len(bad), args.rom))
        for rule, msg in bad:
            print("  FAIL %-6s %s" % (rule, msg))
        return 1
    n = sum(len(v) for v in FAMILIES.values())
    print("six classes: %s holds the design -- 256 item bytes (%d classed weapons, the Fixed Dice, %d Tools, the "
          "empty hand), each weapon's icon and type word, 6 HUD glyph cells and their art, %d skill rows, %d kit "
          "bytes, 6 messages" % (os.path.relpath(args.rom, ROOT), n, len(TOOLS), len(SKILLS), len(KIT)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
