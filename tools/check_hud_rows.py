"""Build gate (v0.56 Gold Bear): every gauged monster's shield line lands on a field row.

v0.55 play: in the South Figaro cave the Gold Bear ($0F5, battle $178)
showed no shield line at all.  Its line was drawn, but nine rows under the
bear, behind the command windows: the builder (`Ot6BgHudLine`, ot6_hud.asm)
placed the line from the sprite's bottom PLUS the species' sprite-priority
seed (MonsterOverlap, $48 for the bear), which is a sorting bias, not a
position.

This reads every formation from the built ROM and places each line the way
the builder does (the model is the ROM's own rule, mirrored below; the row
half of it is checked against live battle RAM by LIVE):

  - the sprite's last row  = y + height*8 - 8, y = (BattleMonsters+8,slot
    & $0f) << 3, height = the stencil's rows up to the first empty one,
    capped by the formation's vram-map box (InitStencil); the Ghost Train
    ($106) is $0e
  - the line's row         = that bottom, rounded up to a whole row, held to
    the rows a line may use (the species' MonsterOverlap seed is a
    sprite-priority bias, not a place, and is not added)
  - its cells              = the lead, the count and a cell a weakness (its
    Ot6ShieldTbl or floor weapon types, one cell for all six, and the
    elements it is weak to, MonsterProp's and Ot6ElemAddTbl's, less those it
    absorbs), six at least (#572)
  - its anchor column      = check_hud_columns.py's, held to 2..(32 less its
    cells): column 31 is behind the screen's masked right 8 pixels

A formation also holds monsters that are not standing as the battle opens:
an ai script brings them in (the Air Force's Speck, slot 3 of $1CB, whose
line was drawn over the message box until v0.57).  Bodies die and leave too,
and each change places the others' lines again.  So every set of a
formation's monsters is placed, the kept-back ones among them, not only the
opening's.  And a Debilitator adds an element a firing, until the body is weak
to all eight: every set is also placed with each one of its bodies, and with
all of them, weak to everything a Debilitator can add.

It fails, naming the formation, the battle type, the slot and the monster,
if any formation the game can deal (check_shield_rows.py's reachability
walk) puts a gauged monster's line, with any of its monsters standing,

  - above the first field row (TOP_ROW: the message box is rows 1-4, and a
    line is drawn over it),
  - below the last field row (FIELD_ROWS: row 19 on is behind the windows),
  - or onto another gauged monster's line (two lines on one row closer than
    the left one's cells),
  - or more than three rows from its own sprite's last row (OFF_ROWS: the
    farthest the clear-row search moves a line; past that a line reads as
    another monster's: the seeded row put Number 128's upper blade's line
    seven rows down, by its body).

A body with no gauge (its Ot6ShieldTbl row 0 shields and no classes) has no
line and is skipped.  A formation nothing deals is listed, not failed.

Monsters of one kind that stand on one spot (#593: formation $10F's four Vectaurs) share one
line, the line of one of them (Ot6StackHide): each set is placed with each one of them keeping it, and
it fails if two bodies on one spot are placed two lines.

It fails too if the ROM's line has fewer weakness cells (Ot6BgHudLine
@weakcap) than some species can come to show, or if a species nulls an
element it is weak to (the line leaves out the absorbed ones only).

    python3 tools/check_hud_rows.py [--rom R] [--dbg D] [--list]
    python3 tools/check_hud_rows.py --selftest     mutants, each red
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_shield_rows import read_sources, reachable_formations  # noqa: E402
from check_hud_columns import Rom as ColumnRom, symbols, off, word  # noqa: E402

# the last bg3 map row of the battlefield a line can use: the windows' top
# border is screen row 151 (frame f32000 of the v0.55 South Figaro escape,
# build/attempts/wt/v056-missing-line/before/), so map row 19 (y 152-159)
# is behind them and row 18 (y 144-151) is the last one shown whole
FIELD_ROWS = 19
# the first one: the message box (attack names, battle text) covers screen
# rows 8-39, map rows 1-4 (frame f60672 of v0.57's fc_landing,
# build/attempts/wt/v057-stretch/1-speck/)
TOP_ROW = 5
LINE_MIN = 6            # a line's fewest cells: the lead, the count, four weaknesses
LAST_COLUMN = 30        # the last bg3 column the battle screen shows whole
TRIES = (0, 1, -1, 2, -2, 3, -3)   # Ot6RowTryTbl, in rows
OFF_ROWS = 3            # the farthest a line stands from its sprite's last row

# (battle, slot): (sprite bottom $804b - $8057, line row) as a lab read them
# live (build/attempts/wt/v056-missing-line/rows/, takeover/placement/): the
# model must agree
LIVE = {
    (0x178, 0): (104, 13),      # the Gold Bear, South Figaro cave (seed $48)
    (0x178, 2): (128, 16),      # the Primordite beside it
    # Number 128 (seed 0) and its blades (seeds $40, $30), staged from
    # battle_entry: the lower blade a row down, clear of the body's line, the
    # upper on its own last row (takeover/placement/live_v1.log)
    (0x1BA, 0): (128, 16),
    (0x1BA, 1): (128, 17),
    (0x1BA, 3): (88, 11),
}


class Rom(ColumnRom):
    top = TOP_ROW       # the rule's own first row (a mutant's is 0)

    def __init__(self, rom, sym):
        super().__init__(rom, sym)
        self.overlap = off(sym["MonsterOverlap"])
        self.shields = off(sym["Ot6ShieldTbl"])
        self._nogauge = None
        self.floor = off(sym["OT6_FLOOR_CLASS"])
        self.mprop = off(sym["MonsterProp"])
        self.weak_max = rom[off(sym["@weakcap"]) + 1] // 2
        self.adds = {}
        at = off(sym["Ot6ElemAddTbl"])
        while word(rom, at) != 0xFFFF:
            self.adds.setdefault(word(rom, at), rom[at + 2])
            at += 4
        self.rows = {}
        at = self.shields
        while word(rom, at) != 0xFFFF:
            self.rows.setdefault(word(rom, at), rom[at + 3])
            at += 4
        self._weak = {}

    def height(self, monster, vmap, slot):
        r = self.rom
        if monster == 0x106:
            return 0x0E
        g = self.gfx + monster * 5
        large = r[g + 2] & 0x80
        mapno = r[g + 4]
        bank = self.stencil & 0xFF0000
        box = (self.vrammaps & 0xFF0000) | word(r, self.vrammaps + vmap * 2)
        cap = r[box + slot * 4 + 3]
        if large:
            at = bank | (word(r, self.stencil + 2) + mapno * 32)
            rows = [r[at + 2 * i] << 8 | r[at + 2 * i + 1] for i in range(16)]
        else:
            at = bank | (word(r, self.stencil) + mapno * 8)
            rows = [r[at + i] for i in range(8)] + [0] * 8
        n = 0
        for row in rows:
            if row == 0:
                break
            n += 1
        return min(n, cap)

    def nogauge(self, monster):
        if self._nogauge is None:
            self._nogauge = {}
            at = self.shields
            while word(self.rom, at) != 0xFFFF:
                sp = word(self.rom, at)
                if sp not in self._nogauge:
                    self._nogauge[sp] = self.rom[at + 2] == 0 and self.rom[at + 3] == 0
                at += 4
        return self._nogauge.get(monster, False)

    def weak(self, monster):
        """(weapon type cells, elements weak and not absorbed, all the
        elements a Debilitator can bring it to, elements weak and nulled)"""
        if monster not in self._weak:
            types = self.rows.get(monster, self.rom[self.floor + monster]) & 0x3F
            p = self.mprop + monster * 32
            elems = self.rom[p + 25] | self.adds.get(monster, 0)
            absorbed, nulled = self.rom[p + 23], self.rom[p + 24]
            # (a Debilitator adds an element the body is not weak to, and
            # takes it off what the body absorbs and nulls)
            full = 0xFF & ~(elems & absorbed)
            self._weak[monster] = (1 if types == 0x3F else bin(types).count("1"), elems & ~absorbed & 0xFF, full,
                                   elems & nulled)
        return self._weak[monster]

    def cells(self, monster, full=False):
        """its line's cells, with the weaknesses it has or (full) every one
        Debilitators can add"""
        types, elems, every, _ = self.weak(monster)
        n = types + bin(every if full else elems).count("1")
        return max(2 + min(n, self.weak_max), LINE_MIN)

    def row(self, bottom, seed):
        """the ROM's rule (Ot6HudPlace @rowfit, @rowtop): the sprite's own
        last row, rounded up to a whole row, held to the rows a line may use;
        the seed is not a place and is not added"""
        r = ((bottom & 0xFF) + 7 & 0xF8) >> 3
        return max(min(r, FIELD_ROWS - 1), self.top)

    def bodies(self, battle, slots):
        """{type: [(slot, monster, bottom, own row, anchor column before it
        is held to the screen)]}, the gauged monsters of the mask in slot
        order"""
        r = self.rom
        f = self.formations + battle * 15
        vmap = r[f] >> 4
        out = {}
        for t, s, m, x, w, col in self.lines(battle, slots):
            if self.nogauge(m):
                continue
            y = (r[f + 8 + s] & 0x0F) << 3
            bottom = y + self.height(m, vmap, s) * 8 - 8
            out.setdefault(t, []).append(
                (s, m, bottom, self.row(bottom, r[self.overlap + m]), col))
        return out

    def spots(self, battle):
        """{(type, slot): (the sprite's last row, its centre column in pixels, the monster)}: where
        each of the battle's monsters stands and what it is, as Ot6StackHide compares them ($804b
        less $8057, $800f, and OT6_SPECIES: one kind on one spot is one body; the Air Force's
        MissileBay stands on its body's spot, in $1CB, another picture with a line of its own)"""
        r = self.rom
        f = self.formations + battle * 15
        vmap = r[f] >> 4
        out = {}
        for t, s, m, x, w, col in self.lines(battle, self.seats(battle)):
            y = (r[f + 8 + s] & 0x0F) << 3
            out[(t, s)] = ((y + self.height(m, vmap, s) * 8 - 8) & 0xFF, (x + w * 4) & 0xFF, m)
        return out

    def stacks(self, battle, t, bodies):
        """#593: the ways a standing set's lines stand.  Bodies on one spot share one line, the line of
        one of them (the one in front, the next once it dies, the one the cursor is on: any of them), so
        each way keeps one body of each spot, in slot order"""
        spot = self.spots(battle)
        groups = {}
        for p in bodies:
            groups.setdefault(spot[(t, p[0])], []).append(p)
        ways = [[]]
        for g in groups.values():
            ways = [w + [p] for w in ways for p in g]
        return [sorted(w) for w in ways]

    def hold(self, col, cells):
        """the anchor's column, held to the screen (Ot6HudPlace @clamp,
        @wideclamp)"""
        return max(2, min(col, LAST_COLUMN + 2 - cells))

    def place(self, bodies, full=()):
        """[(slot, monster, bottom, row, anchor column, cells)]: the lines of
        the bodies standing, placed in slot order the way the builder places
        them (Ot6HudPlace @try); the slots in full weak to all a Debilitator
        can add"""
        out, taken = [], []
        for s, m, bottom, own, col in bodies:
            cells = self.cells(m, s in full)
            col = self.hold(col, cells)
            row = self.clear(own, col, cells, taken)
            taken.append((row * 32 + col, cells))
            out.append((s, m, bottom, row, col, cells))
        return out

    def placed(self, battle):
        """[(type, slot, monster, bottom, row, anchor column, cells)] with every
        monster the battle opens with standing"""
        return [(t,) + p for t, bs in self.bodies(battle, self.opening(battle)).items() for p in self.place(bs)]

    def clear(self, own, col, cells, lower):
        """the first try clear of every lower slot's line, else the own row"""
        for d in TRIES:
            row = own + d
            if self.top <= row < FIELD_ROWS and not any(
                    close(row * 32 + col, cells, a, n) for a, n in lower):
                return row
        return own


def close(a, n, a2, n2):
    """are two anchors (map offsets), their lines n and n2 cells, too close:
    no more than the left line's cells apart (its cells, and the mark cell
    before the right line's lead)"""
    return a2 - a <= n if a2 > a else a - a2 <= n2


def model_problems(rom):
    bad = []
    for (b, s), (bottom, row) in sorted(LIVE.items()):
        got = [(bt, rw) for t, ls, m, bt, rw, col, n in rom.placed(b) if t == "normal" and ls == s]
        if got != [(bottom, row)]:
            bad.append("battle $%03X slot %d: the live HUD had bottom %d row %d, the model %s"
                       % (b, s, bottom, row, got or "no such line"))
    return bad


def standing(rom, battle):
    """(type, the bodies standing) for every set of the battle's gauged
    monsters, the ones a script brings in among them"""
    for t, bs in rom.bodies(battle, rom.seats(battle)).items():
        for mask in range(1, 1 << len(bs)):
            yield t, [p for i, p in enumerate(bs) if mask >> i & 1]


def weak_problems(rom, species):
    bad = []
    for m in species:
        types, elems, full, nulled = rom.weak(m)
        n = types + bin(full).count("1")
        if n > rom.weak_max:
            bad.append("monster $%03X can come to %d weaknesses (%d weapon type cells), and a line has room for %d"
                       % (m, n, types, rom.weak_max))
        if nulled:
            bad.append("monster $%03X nulls element(s) $%02X it is weak to: a '?' that can never open" % (m, nulled))
    return bad


def ways(bodies):
    """the Debilitator cases of a standing set: nobody, each one, everybody"""
    slots = [p[0] for p in bodies]
    out = [()] + [(s,) for s in slots]
    return out + [tuple(slots)] if len(slots) > 1 else out


def problems(rom, battles):
    bad = {}
    for b in battles:
        spot = rom.spots(b)
        for t, bodies, full in ((t, w, f) for t, bs in standing(rom, b) for w in rom.stacks(b, t, bs)
                                for f in ways(w)):
            ps = rom.place(bodies, full)
            # #593: two lines for bodies on one spot (they share one, as they share one body)
            for i, p in enumerate(ps):
                for q in ps[i + 1:]:
                    if spot[(t, p[0])] == spot[(t, q[0])]:
                        bad.setdefault("battle $%03X %s slots %d and %d (monsters $%03X, $%03X) stand on one spot "
                                       "and are placed two lines" % (b, t, p[0], q[0], p[1], q[1]))
            for i, (s, m, bottom, row, col, cells) in enumerate(ps):
                if not 2 <= col or col + cells - 2 > LAST_COLUMN:
                    bad.setdefault("battle $%03X %s slot %d monster $%03X: a line of %d cells at column %d runs off "
                                   "the screen's columns (1-%d)" % (b, t, s, m, cells, col, LAST_COLUMN))
                who = "battle $%03X %s slot %d monster $%03X: bottom %d, " % (b, t, s, m, bottom)
                if row >= FIELD_ROWS:
                    bad.setdefault(who + "shield line on row %d, behind the windows (field rows %d-%d)"
                                   % (row, TOP_ROW, FIELD_ROWS - 1))
                elif row < TOP_ROW:
                    bad.setdefault(who + "shield line on row %d, over the message box (field rows %d-%d)%s"
                                   % (row, TOP_ROW, FIELD_ROWS - 1,
                                      "" if rom.opening(b) >> s & 1 else "; a script brings it in"))
                elif abs(row - min((bottom & 0xFF) + 7 >> 3, FIELD_ROWS - 1)) > OFF_ROWS:
                    bad.setdefault(who + "shield line on row %d, more than %d rows off its sprite's last row"
                                   % (row, OFF_ROWS))
                for s2, m2, _, row2, col2, cells2 in ps[i + 1:]:
                    if close(row * 32 + col, cells, row2 * 32 + col2, cells2):
                        bad.setdefault("battle $%03X %s slots %d and %d (monsters $%03X, $%03X): shield lines on "
                                       "row %d at columns %d and %d overlap (%d and %d cells)"
                                       % (b, t, s, s2, m, m2, row, col, col2, cells, cells2))
    return list(bad)


def species_of(rom, battles):
    """every gauged monster the battles hold"""
    return sorted({p[1] for b in battles for bs in rom.bodies(b, rom.seats(b)).values() for p in bs})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default="build/ot6.sfc")
    ap.add_argument("--dbg", default="ff6/rom/ff6-en.dbg")
    ap.add_argument("--root", default=".")
    ap.add_argument("--list", action="store_true", help="print every gauged placement's row")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    data = bytearray(open(a.rom, "rb").read())
    sym = symbols(a.dbg, ["BattleMonsters", "BattleProp", "MonsterGfxProp",
                          "MonsterStencil", "MonsterVRAMMapPtrs", "MonsterOverlap", "Ot6ShieldTbl",
                          "OT6_FLOOR_CLASS", "MonsterProp", "Ot6ElemAddTbl", "@weakcap"])
    rom = Rom(data, sym)
    src = read_sources(a.root)
    count = len(src["bm"]) // 15
    reach = sorted(f for f in reachable_formations(src) if f < count)
    if a.list:
        for b in range(count):
            # (every monster it holds at once)
            for t, bs in rom.bodies(b, rom.seats(b)).items():
                for s, m, bottom, row, col, cells in rom.place(bs):
                    print("battle $%03X %-6s slot %d monster $%03X bottom %3d seed %2d row %2d column %2d cells %2d%s%s"
                          % (b, t, s, m, bottom, data[rom.overlap + m], row, col, cells,
                             "" if rom.opening(b) >> s & 1 else "  (a script brings it in)",
                             "" if b in reach else "  (no call deals it)"))
    fails = 0
    if a.selftest:
        # 1. the v0.55 row (bottom + seed, unheld): the Gold Bear's row 22
        keep = Rom.row
        Rom.row = lambda self, bottom, seed: (((bottom + seed) & 0xFF) + 7 & 0xF8) >> 3
        got = problems(rom, reach)
        Rom.row = keep
        print("selftest the v0.55 row rule: %s (%d line(s); %s)"
              % ("red, as it must be" if got else "GREEN: the check is blind", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 1b. the seed re-applied while it stays on the field (the rule this
        # branch first had): Number 128's upper blade's line seven rows down
        Rom.row = lambda self, bottom, seed: (
            (((bottom + seed) & 0xFF) + 7 & 0xF8) >> 3 if (((bottom + seed) & 0xFF) + 7 & 0xF8) >> 3 < FIELD_ROWS
            else min(((bottom & 0xFF) + 7 & 0xF8) >> 3, FIELD_ROWS - 1))
        got = problems(rom, reach)
        Rom.row = keep
        print("selftest the seeded row held to the field: %s (%d line(s); %s)"
              % ("red, as it must be" if got else "GREEN: the off-sprite test is blind", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 1c. v0.56's rule, no first row: lines over the message box, the
        # Air Force's Speck among them, which only a script brings in
        Rom.top = 0
        got = [p for p in problems(rom, reach) if "over the message box" in p]
        Rom.top = TOP_ROW
        speck = [p for p in got if "$1CB" in p and "a script brings it in" in p]
        print("selftest no first row: %s (%d line(s); %s)"
              % ("red, as it must be" if speck else "GREEN: the Speck's line is not seen", len(got),
                 speck[0] if speck else "the Speck not flagged"))
        fails += not speck
        # 2. the v0.55 placement (no clear row sought): lines overlap
        keep = Rom.clear
        Rom.clear = lambda self, own, col, cells, lower: own
        got = problems(rom, reach)
        Rom.clear = keep
        print("selftest no clear row sought: %s (%d overlap(s); %s)"
              % ("red, as it must be" if got else "GREEN: the overlap test is blind", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 2b. (#572) wide lines placed as if they had six cells
        keep = Rom.clear
        Rom.clear = lambda self, own, col, cells, lower: keep(self, own, col, LINE_MIN, [(a, LINE_MIN) for a, _ in lower])
        got = problems(rom, reach)
        Rom.clear = keep
        print("selftest wide lines placed as six cells: %s (%d overlap(s); %s)"
              % ("red, as it must be" if got else "GREEN: the widths are not seen", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 2c. (#572) a wide line held to the column six cells are
        keep = Rom.hold
        Rom.hold = lambda self, col, cells: keep(self, col, LINE_MIN)
        got = [p for p in problems(rom, reach) if "runs off" in p]
        Rom.hold = keep
        print("selftest a wide line held as six cells: %s (%d line(s); %s)"
              % ("red, as it must be" if got else "GREEN: the right edge is not seen", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 2d. (#572) the four-cell line of v0.57
        mut = bytearray(data)
        mut[off(sym["@weakcap"]) + 1] = 8
        got = weak_problems(Rom(mut, sym), species_of(rom, reach))
        print("selftest four weakness cells: %s (%d species; %s)"
              % ("red, as it must be" if got else "GREEN: the cap is not seen", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 2e. (#593) bodies on one spot each with a line, as up to v0.61: formation $10F's four Vectaurs
        keep = Rom.stacks
        Rom.stacks = lambda self, battle, t, bodies: [bodies]
        got = [p for p in problems(rom, reach) if "one spot" in p]
        Rom.stacks = keep
        print("selftest a line for each stacked body: %s (%d set(s); %s)"
              % ("red, as it must be" if got else "GREEN: stacks are not seen", len(got),
                 got[0] if got else "nothing flagged"))
        fails += not got
        # 3. the model against the live HUD: every height one row short
        keep = Rom.height
        Rom.height = lambda self, *args: max(1, keep(self, *args) - 1)
        got = model_problems(rom)
        Rom.height = keep
        print("selftest height off by one: %s (%d live line(s) disagree)"
              % ("red, as it must be" if got else "GREEN: the live table is blind", len(got)))
        fails += not got
    kinds = species_of(rom, reach)
    bad = model_problems(rom) + weak_problems(rom, kinds) + problems(rom, reach)
    for p in bad:
        print("check_hud_rows:", p)
    if bad or fails:
        sys.exit(1)
    n = sum(len(bs) for b in reach for _, bs in standing(rom, b))
    late = sorted((b, s) for b in reach for s in range(6)
                  if (rom.seats(b) & ~rom.opening(b)) >> s & 1)
    rows = [(p[3], b) for b in reach for _, bs in standing(rom, b) for p in rom.place(bs)]
    natural = sorted(((rom.weak(m)[0] + bin(rom.weak(m)[1]).count("1"), m) for m in kinds), reverse=True)
    most = max((rom.weak(m)[0] + bin(rom.weak(m)[2]).count("1"), m) for m in kinds)
    unreached = problems(rom, [f for f in range(count) if f not in reach])
    print("check_hud_rows: %d gauged placements over %d reachable formations, every set of their monsters "
          "standing (%d slots in %d formations a script brings in), lines on rows %d (battle $%03X) to %d "
          "(battle $%03X) of field rows %d-%d, no two lines overlap, none more than %d rows off its sprite; "
          "the live table agrees (%d lines); "
          "%d species have more than four weaknesses, the most %d ($%03X), and with Debilitators %d ($%03X; a line "
          "has room for %d); "
          "%d problem(s) in unreached formations%s"
          % (n, len(reach), len(late), len({b for b, _ in late}), *min(rows), *max(rows), TOP_ROW, FIELD_ROWS - 1,
             OFF_ROWS, len(LIVE), sum(n > 4 for n, _ in natural), *natural[0], *most, rom.weak_max, len(unreached), (": " + "; ".join(unreached)) if unreached else ""))


if __name__ == "__main__":
    main()
