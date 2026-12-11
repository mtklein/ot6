#!/usr/bin/env python3
"""The player's text is written for someone playing OT6 for the first time (#574).

    python3 tools/check_player_text.py            # check the tree
    python3 tools/check_player_text.py --selftest # each rule must catch its mutant

The owner's rules (2026-11-30, .claude/commands/tlm.md): the reader of the
guide, the booklet, the school and the game's own text is playing for the
first time, knows FF6 at most, and has never seen an earlier OT6.  This lint
holds the part of those rules a pattern can hold.  It reads:

    docs/PLAYING.md                the guide
    tools/manual/manual.html       the booklet's source (comments and tags removed)
    ff6/src/text/dlg1_en.json      the Beginner's House, strings $0257-$027D
    README.md                      the part before "## Building"

Rules.  Each is a list below; add to the list, not to the code.

  gil       The game's screens say GP.  "Gil" is the name in later Final
            Fantasy games and appears nowhere in this one.
  change    Words that describe the game as a change from an earlier OT6:
            "no longer", "as before", "as always", "used to", "anymore",
            "previously", "is gone", "has been rewritten", "the ... you
            know", and "now" used of time.  The text says what the game is.
            A difference from FF6 is written "Unlike in FF6, ...".
  version   An OT6 version number ("v0.44").  Allowed only where the text
            is for someone who has a save from an earlier release: the
            guide's "## Saves" section, the README's "### Saves from an
            earlier release" and the booklet's saves note (between the
            <!-- saves-note --> markers).
  internal  The project's own words, which a player has never been taught:
            divine (say ultimate), key and lock for a weakness, chip (say
            "removes a shield"), body (enemy, target), tier, kit, bank,
            "packed from the top", "the rune", pending, RunicBlade,
            Overclock.
  element   The game calls the elements Bolt and Pearl.  "lightning" and
            "holy" may appear only where the text says so once ("Bolt
            (lightning)", "Bolt is lightning; Pearl is holy").
  anchor    A player remembers the Whelk, Kefka, Ultros and Chupon.  Any
            other boss in BOSSES needs a place the player knows the first
            time a section names it: one of the boss's anchor words must
            appear in that section at or before the end of the paragraph
            (or table row) of the first mention.  A section runs from one
            heading to the next, so an area's heading anchors its bosses.
            The lint checks the place; the few words of story beside it are
            the writer's job.
  enemy     The text says "enemy" (owner, 2026-11-30), never "monster",
            except inside quoted screen text ("...", ``...'').  "member"
            likewise: the text says "character".
  ff6       The booklet calls the game FF6, defined once on its "Before you
            begin" page.  "Final Fantasy III" stands only in the product's
            name, "Final Fantasy III (USA)", and on the cover and the legal
            note (ALLOW).
  screen    A name the screen spells short is written as the screen spells
            it (Storm Drgn, GhostTrain, Underpnt., Mstrpiece).  The prose
            spelling may stand only as a gloss in parentheses, or inside
            quoted screen text.
  curved    The weapon type that holds Cyan's katanas and the other curved
            swords is Curved (owner, 2026-12-02: "let's make the category
            called 'katanas' be 'curved swords' of which katanas are a
            subset").  "Katana" named beside another type (Sword, Spear,
            Dagger, Ranged, Blunt) on one line is the type under the wrong
            name.  "katana" for Cyan's own weapons stands.
  straight  The weapon type that holds the other swords is Straight Sword
            (owner, 2026-12-11: "so that swords and curved swords aren't
            confused for a subset relation").  "Sword", or "swords" with
            neither "straight" nor "curved" before it, is the type under its
            old name.  "sword" for the one a character holds stands, and so
            does the icon's name.

ALLOW lists the exceptions, each with its reason.  An allowed line is named
by file and a phrase it contains; the rule is skipped for that line only.
"""

from __future__ import annotations

import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GUIDE, BOOKLET, SCHOOL, README = ("docs/PLAYING.md", "tools/manual/manual.html",
                                  "ff6/src/text/dlg1_en.json", "README.md")
SCHOOL_IDS = range(0x0257, 0x027E)

CHANGE = [
    r"\bno longer\b", r"\bas before\b", r"\bas always\b", r"\bused to\b", r"\banymore\b", r"\bany more\b",
    r"\bpreviously\b", r"\bis gone\b", r"\bhas been rewritten\b", r"\bthe \w+ you know\b", r"\bnow\b",
    r"\balso new\b", r"\bas (?:it|they) always (?:did|were|could)\b", r"\bstill there\b",
]
INTERNAL = [
    r"\bdivines?\b", r"\b(?:a|the|only|is|are) keys?\b", r"\bkeys\b", r"\blocks?\b", r"\bchip(?:s|ped)?\b",
    r"\bbod(?:y|ies)\b", r"\btiers?\b", r"\bkits?\b", r"\bbank(?:s|ed)?\b", r"\bpacked from the top\b",
    r"\bthe rune\b", r"\bpending\b", r"\bRunicBlade\b", r"\bOverclock\b",
]
ELEMENT = [r"\blightning\b", r"\bholy\b"]
# the curved type under the name of its subset, and the other five types (case kept: "sword, lance, dagger,
# katana" names the icons' pictures, not the types)
KATANA_TYPE = r"\bKatanas?\b"
# the straight type by half its name: "Sword", and "swords" of no kind ("sword", the one she holds, is no type)
BARE_SWORD = r"(?<![Ss]traight )(?<![Cc]urved )\b(?:Sword|[Ss]words)\b"
OTHER_TYPES = r"\b(?:Sword|Spear|Dagger|Ranged|Blunt)\b"
ENEMY = [r"\bmonsters?\b", r"\bmembers?\b"]
FF3 = r"Final Fantasy III(?! \(USA\))"
# the prose spelling -> the screen's (monster_name_en.json, ot6_paint.asm's names)
SCREEN = {"Storm Dragon": "Storm Drgn", "Gold Dragon": "Gold Drgn", "Skull Dragon": "Skull Drgn",
          "Blue Dragon": "Blue Drgn", "White Dragon": "White Drgn", "Ghost Train": "GhostTrain",
          "Underpainting": "Underpnt.", "Masterpiece": "Mstrpiece"}
QUOTED = re.compile(r'"[^"]*"|\u201c[^\u201d]*\u201d|``.*?\'\'')
PAREN = re.compile(r"\([^)]*\)")
ELEMENT_GLOSS = [r"Bolt \(lightning\)", r"Pearl \(holy\)", r"Bolt is lightning; Pearl is holy"]

# boss -> the words that place it (any one).  Names that are also a character, an Esper, a spell or a skill
# (Umaro, Ifrit, Shiva, Tritoch, Doom, Still Life) are left out: the lint cannot tell the boss from the other.
BOSSES = {
    r"Marshal": ["Narshe"],
    r"TunnelArmr": ["South Figaro"],
    r"Vargas": ["Kolts", "mountain"],
    r"Telstar": ["camp"],
    r"Ghost ?Train": ["Phantom"],
    r"Rizopas": ["Baren Falls", "falls"],
    r"Dadaluma": ["Zozo"],
    r"Number 024": ["Magitek", "Vector"],
    r"Number 128": ["Magitek", "Vector"],
    r"Cranes?": ["Vector"],
    r"FlameEater": ["Thamasa"],
    r"Air Force": ["Floating Continent"],
    r"MissileBay": ["Floating Continent"],
    r"AtmaWeapon": ["Floating Continent"],
    r"Nerapa": ["Floating Continent"],
    r"Tentacles?": ["Figaro Castle"],
    r"Dullahan": ["Darill"],
    r"Phunbaba": ["Mobliz"],
    r"Chadarnook": ["Owzer"],
    r"Curley": ["dream", "Doma"],
    r"Wrexsoul": ["dream", "Doma"],
    r"Hidon": ["Ebot"],
    r"Storm (?:Dragon|Drgn)": ["Mt. Zozo", "eight dragons"],
    r"Ice (?:Dragon|Drgn)": ["Narshe", "eight dragons"],
    r"Red (?:Dragon|Drgn)": ["Phoenix Cave", "eight dragons"],
    r"Blue (?:Dragon|Drgn)": ["Ancient Castle", "eight dragons"],
    r"White (?:Dragon|Drgn)": ["Fanatics", "eight dragons"],
    r"Gold (?:Dragon|Drgn)": ["Kefka's Tower", "eight dragons"],
    r"Skull (?:Dragon|Drgn)": ["Kefka's Tower", "eight dragons"],
    r"MagiMaster": ["Fanatics", "Magi tower"],
    r"Poltrgeist": ["Kefka's Tower"],
    r"Goddess": ["Kefka's Tower"],
    r"Guardian": ["Kefka's Tower", "Vector"],
    r"Inferno": ["Kefka's Tower"],
    r"Atma(?!Weapon| Weapon)": ["Kefka's Tower"],
}

# (file, rule, a phrase of the line) -> why the line stands
ALLOW = [
    (BOOKLET, "change", "Now magic is stirring again",
     "story prose: the time is the story's, not the release's"),
    (BOOKLET, "element", "ice and lightning. Town by town",
     "story prose: what the Empire's machines shoot, not the name of a weakness"),
    (SCHOOL, "change", "that person is now in your party",
     "vanilla's shop advisor ($0260), kept byte for byte: 'now' is the moment you look at the shop screen"),
    (GUIDE, "internal", "Missiles lock on!", "a boss's own line, quoted from the screen"),
    (BOOKLET, "ff6", "A Final Fantasy III adventure", "the cover's band: the cartridge's name"),
    (BOOKLET, "ff6", "The world of Final Fantasy III", "the cover's subtitle: the cartridge's name"),
    (BOOKLET, "ff6", "Final Fantasy III or Octopath Traveler", "the legal note names the games as sold"),
    (README, "version", "releases/tag", "the link to the latest release"),
    (README, "version", "in development", "which version main is: for someone choosing a download"),
    (SCHOOL, "enemy", "you attack party members", "vanilla's status advisor ($026A), kept byte for byte"),
]


def strip_html(text):
    """manual.html as the words a reader sees, line numbers kept: comments and tags blanked, entities decoded."""
    def blank(m):
        return re.sub(r"[^\n]", " ", m.group(0))
    keep = re.sub(r"<!--\s*/?saves-note\s*-->", lambda m: "\x01" * len(m.group(0)), text)
    keep = re.sub(r"<!--.*?-->", blank, keep, flags=re.S)
    keep = re.sub(r"<svg.*?</svg>", blank, keep, flags=re.S)
    # headings stay findable: mark where a section starts, then drop the tags
    keep = re.sub(r"<(h[123]|section)\b", lambda m: "\x02" + " " * (len(m.group(0)) - 1), keep)
    keep = re.sub(r"<[^>]*>", lambda m: re.sub(r"[^\n]", " ", m.group(0)), keep)
    return html.unescape(keep)


def load(root=ROOT):
    """{file: [(line number, text, section index, in a saves section)]} and {file: [section texts...]}."""
    out = {}
    # the guide
    lines, sec, saves = [], 0, False
    for n, line in enumerate(open(os.path.join(root, GUIDE), encoding="utf8").read().split("\n"), 1):
        if re.match(r"#+ ", line):
            sec += 1
            if re.match(r"## ", line):
                saves = line.strip() == "## Saves"
        lines.append((n, line, sec, saves))
    out[GUIDE] = lines
    # the booklet
    lines, sec, saves = [], 0, False
    for n, line in enumerate(strip_html(open(os.path.join(root, BOOKLET), encoding="utf8").read()).split("\n"), 1):
        if "\x02" in line:
            sec += 1
        if "\x01" in line:
            saves = not saves
        lines.append((n, line.replace("\x01", " ").replace("\x02", " "), sec, saves))
    out[BOOKLET] = lines
    # the school: one string a line, each its own section
    texts = json.load(open(os.path.join(root, SCHOOL), encoding="utf8"))["text"]
    out[SCHOOL] = [(i, texts[i].replace("{page}", " ").replace("{n}", " "), i, False) for i in SCHOOL_IDS]
    # the README's player part
    lines, sec, saves = [], 0, False
    for n, line in enumerate(open(os.path.join(root, README), encoding="utf8").read().split("\n"), 1):
        if line.startswith("## Building"):
            break
        if re.match(r"#+ ", line):
            sec += 1
            saves = bool(re.match(r"#+ Saves\b", line))
        lines.append((n, line, sec, saves))
    out[README] = lines
    return out


def allowed(path, rule, line):
    return any(p == path and r == rule and phrase in line for p, r, phrase, _why in ALLOW)


def where(path, n):
    return "%s:$%04X" % (path, n) if path == SCHOOL else "%s:%d" % (path, n)


def check(files):
    bad = []

    def fail(path, n, rule, what, line):
        if not allowed(path, rule, line):
            bad.append("%s: %s: %s  |  %s" % (where(path, n), rule, what, line.strip()[:110]))

    for path, lines in files.items():
        above = ""
        for n, line, _sec, saves in lines:
            # (a name that wraps: "straight" at the end of the line above)
            kind = re.search(r"\b(?:straight|curved)$", above.rstrip(), re.I)
            m = re.search(BARE_SWORD, (kind.group(0) + " " if kind else "") + line.lstrip())
            if m:
                fail(path, n, "straight", "%r named as a weapon type: the type is Straight Sword" % m.group(0), line)
            above = line
            if re.search(r"\bGil\b", line):
                fail(path, n, "gil", "the game says GP", line)
            for pat in CHANGE:
                m = re.search(pat, line, re.I)
                if m:
                    fail(path, n, "change", repr(m.group(0)), line)
            if not saves:
                m = re.search(r"\bv0\.\d+\b", line)
                if m:
                    fail(path, n, "version", m.group(0) + " outside a Saves section", line)
            for pat in INTERNAL:
                m = re.search(pat, line, re.I if pat.islower() else 0)
                if m:
                    fail(path, n, "internal", repr(m.group(0)), line)
            plain = QUOTED.sub(" ", line)
            for pat in ENEMY:
                m = re.search(pat, plain, re.I)
                if m:
                    fail(path, n, "enemy", "%r: say enemy (or character)" % m.group(0), line)
            if path == BOOKLET:
                m = re.search(FF3, line)
                if m:
                    fail(path, n, "ff6", "the booklet calls the game FF6", line)
            bare = PAREN.sub(" ", plain)
            for prose, screen in SCREEN.items():
                if re.search(r"\b%s\b" % re.escape(prose), bare):
                    fail(path, n, "screen", "%r: the screen says %s" % (prose, screen), line)
            if re.search(KATANA_TYPE, line) and re.search(OTHER_TYPES, line):
                fail(path, n, "curved", "'Katana' named as a weapon type: the type is Curved", line)
            gloss = re.sub("|".join(ELEMENT_GLOSS), "", line)
            for pat in ELEMENT:
                m = re.search(pat, gloss, re.I)
                if m:
                    fail(path, n, "element", "%r: the game says Bolt and Pearl" % m.group(0), line)
        # anchors, a section at a time
        secs = {}
        for n, line, sec, _saves in lines:
            secs.setdefault(sec, []).append((n, line))
        for sec, rows in secs.items():
            for name, anchors in BOSSES.items():
                first = next((k for k, (_n, line) in enumerate(rows) if re.search(r"(?<!\w)%s(?!\w)" % name, line)),
                             None)
                if first is None:
                    continue
                end = first
                if not rows[first][1].lstrip().startswith("|"):     # a paragraph runs to the next blank line
                    while end + 1 < len(rows) and rows[end + 1][1].strip():
                        end += 1
                seen = " ".join(line for _n, line in rows[:end + 1])
                if not any(re.search(re.escape(a), seen, re.I) for a in anchors):
                    fail(path, rows[first][0], "anchor",
                         "%s named with none of %s before the paragraph ends" % (
                             re.search(name, rows[first][1]).group(0), anchors), rows[first][1])
    return bad


def selftest():
    files = load()
    base = check(files)
    if base:
        print("selftest: the tree itself fails, fix that first:")
        print("\n".join(base))
        return 1

    def mutant(path, add_after_heading, text, rule):
        """the tree with one line added to the guide (or the named file) under a heading that matches"""
        f = {k: list(v) for k, v in files.items()}
        rows = f[path]
        k = next(i for i, r in enumerate(rows) if add_after_heading in r[1])
        n, _line, sec, saves = rows[k]
        f[path] = rows[:k + 1] + [(n, "", sec, saves), (n, text, sec, saves), (n, "", sec, saves)] + rows[k + 1:]
        got = check(f)
        ok = any((": %s: " % rule) in g for g in got)
        print("selftest: %-8s %s  <- %r" % (rule, "caught" if ok else "MISSED", text))
        return ok

    ok = all([
        mutant(GUIDE, "### Setzer", "Coin Toss costs Gil.", "gil"),
        mutant(GUIDE, "### Cyan", "The charge gauge is gone.", "change"),
        mutant(GUIDE, "## Espers", "An Esper no longer changes your stats.", "change"),
        mutant(GUIDE, "## Boost Points", "You can now boost with R.", "change"),
        mutant(GUIDE, "## Espers", "Ranks came in v0.44.", "version"),
        mutant(GUIDE, "### Gogo", "Gogo gets the list, divines included.", "internal"),
        mutant(GUIDE, "### Mog", "Mog's spear is a key.", "internal"),
        mutant(BOOKLET, "Boost Points", "A hit that chips a shield earns nothing.", "internal"),
        mutant(GUIDE, "### Sabin", "Aura Bolt is holy.", "element"),
        mutant(GUIDE, "### Shadow", "Dullahan is weak to his throws.", "anchor"),
        mutant(BOOKLET, "Boost Points", "Save your points for MagiMaster.", "anchor"),
        mutant(GUIDE, "### Strago", "Strago learns a Lore when a monster casts it.", "enemy"),
        mutant(BOOKLET, "Boost Points", "Each living party member earns a point.", "enemy"),
        mutant(BOOKLET, "Boost Points", "L and R choose a target, as in Final Fantasy III.", "ff6"),
        mutant(GUIDE, "### Relm", "Masterpiece gives every ally a point.", "screen"),
        mutant(BOOKLET, "Boost Points", "The Storm Dragon on Mt. Zozo absorbs Wind.", "screen"),
        mutant(GUIDE, "### Cyan", "His Troopers break to Sword, Dagger or Katana.", "curved"),
        mutant(BOOKLET, "Boost Points", "The cells: Sword, Spear, Dagger, Katana, Ranged, Blunt.", "curved"),
        mutant(BOOKLET, "Boost Points", "Guards take Straight Sword; his Troopers break to Sword or Dagger.", "straight"),
        mutant(GUIDE, "### Weapon types", 'A message names it, such as "Weak against swords".', "straight"),
        mutant(README, "# ", "The six types are Sword, Spear, Dagger, Curved, Ranged and Blunt.", "straight"),
    ])
    # and each allowed line is in the tree (an allowance nothing uses is a stale one)
    for path, rule, phrase, _why in ALLOW:
        used = any(phrase in line for _n, line, _s, _v in files[path])
        # README's "in development" line is absent in the release commit itself (the tlm skill removes it
        # for the cut and restores it with the next VERSION), so its allowance may rest unused
        rests = (path == README and phrase == "in development")
        print("selftest: allow    %s  <- %s: %r" % ("in use" if used else ("resting" if rests else "STALE"), path, phrase))
        ok = ok and (used or rests)
    # the anchored forms pass: MagiMaster with the owner's own anchor, in a section of its own
    f = {k: list(v) for k, v in files.items()}
    f[GUIDE] = f[GUIDE] + [(9999, "MagiMaster, the boss of the Magi tower where you find Strago", 9999, False)]
    passed = not check(f)
    print("selftest: anchor   %s  <- the owner's example passes" % ("ok" if passed else "WRONGLY CAUGHT"))
    # quoted screen text and a gloss in parentheses pass
    f = {k: list(v) for k, v in files.items()}
    f[GUIDE] = f[GUIDE] + [(9998, 'The screen says "Another monster appeared!" on Mt. Zozo when the Storm Drgn (Storm Dragon) '
                                  'arrives.', 9998, False)]
    quoted = not check(f)
    print("selftest: enemy    %s  <- quoted screen text and a gloss pass" % ("ok" if quoted else "WRONGLY CAUGHT"))
    # the type's own name, and Cyan's katanas in prose, pass
    f = {k: list(v) for k, v in files.items()}
    f[GUIDE] = f[GUIDE] + [(9997, "His Troopers break to Straight Sword, Dagger or Curved; Cyan's katanas are curved swords.",
                            9997, False)]
    curved = not check(f)
    print("selftest: curved   %s  <- the Curved type and Cyan's katanas pass" % ("ok" if curved else "WRONGLY CAUGHT"))
    # the type's own name, in a list, in prose and across a line's end, and the sword a character holds, pass
    f = {k: list(v) for k, v in files.items()}
    f[GUIDE] = f[GUIDE] + [(9995, "Straight Sword breaks it; so do straight swords in Celes's hands, her sword, the straight",
                            9996, False), (9996, "swords of the shop, and Straight Swords.  Edgar's SwordBreaker is a dagger.", 9996, False)]
    straight = not check(f)
    print("selftest: straight %s  <- the Straight Sword type and the sword in a hand pass" % (
        "ok" if straight else "WRONGLY CAUGHT"))
    # the school's own line, with the type's old name put back
    f = {k: list(v) for k, v in files.items()}
    f[SCHOOL] = [(n, t.replace("Straight Sword", "Sword"), s, v) for n, t, s, v in f[SCHOOL]]
    old = any(": straight: " in g for g in check(f))
    print("selftest: straight %s  <- the advisor's list with the old name" % ("caught" if old else "MISSED"))
    return 0 if ok and passed and quoted and curved and straight and old else 1


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    files = load()
    bad = check(files)
    for b in bad:
        print(b)
    n = sum(len(v) for v in files.values())
    if bad:
        print("check_player_text: %d line(s) break the first-time-player rules (%d read)" % (len(bad), n))
        return 1
    print("check_player_text: ok (%d lines of %d files; %d allowed exceptions)" % (n, len(files), len(ALLOW)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
