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
    the field (the species' MonsterOverlap seed is a sprite-priority bias,
    not a place, and is not added)
  - its anchor column      = check_hud_columns.py's, held to 2..27

and fails, naming the formation, the battle type, the slot and the monster,
if any formation the game can deal (check_shield_rows.py's reachability
walk) puts a gauged monster's line

  - below the last field row (FIELD_ROWS: row 19 on is behind the windows),
  - or onto another gauged monster's line (two lines on one row closer than
    six cells: each is a lead cell and five more),
  - or more than three rows from its own sprite's last row (OFF_ROWS: the
    farthest the clear-row search moves a line; past that a line reads as
    another monster's: the seeded row put Number 128's upper blade's line
    seven rows down, by its body).

A body with no gauge (its Ot6ShieldTbl row 0 shields and no classes) has no
line and is skipped.  A formation nothing deals is listed, not failed.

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
LINE_GAP = 7            # the lead cell, five more, and the mark cell before the lead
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
    def __init__(self, rom, sym):
        super().__init__(rom, sym)
        self.overlap = off(sym["MonsterOverlap"])
        self.shields = off(sym["Ot6ShieldTbl"])
        self._nogauge = None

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

    def row(self, bottom, seed):
        """the ROM's rule (Ot6BgHudLine @rowfit): the sprite's own last row,
        rounded up to a whole row, else the field's last row; the seed is
        not a place and is not added"""
        r = ((bottom & 0xFF) + 7 & 0xF8) >> 3
        return min(r, FIELD_ROWS - 1)

    def placed(self, battle):
        """[(type, slot, monster, bottom, row, anchor column)] for every
        gauged placement, each battle type's lines placed in slot order the
        way the builder places them (Ot6BgHudLine @try)"""
        r = self.rom
        f = self.formations + battle * 15
        vmap = r[f] >> 4
        out, taken = [], {}
        for t, s, m, x, w, col in self.lines(battle):
            if self.nogauge(m):
                continue
            y = (r[f + 8 + s] & 0x0F) << 3
            bottom = y + self.height(m, vmap, s) * 8 - 8
            own = self.row(bottom, r[self.overlap + m])
            col = min(max(col, 2), 27)
            row = self.clear(own, col, taken.setdefault(t, []))
            taken[t].append(row * 32 + col)
            out.append((t, s, m, bottom, row, col))
        return out

    def clear(self, own, col, lower):
        """the first try clear of every lower slot's anchor, else the own row"""
        for d in TRIES:
            row = own + d
            if 0 <= row < FIELD_ROWS and all(abs(row * 32 + col - a) >= LINE_GAP for a in lower):
                return row
        return own


def model_problems(rom):
    bad = []
    for (b, s), (bottom, row) in sorted(LIVE.items()):
        got = [(bt, rw) for t, ls, m, bt, rw, col in rom.placed(b) if t == "normal" and ls == s]
        if got != [(bottom, row)]:
            bad.append("battle $%03X slot %d: the live HUD had bottom %d row %d, the model %s"
                       % (b, s, bottom, row, got or "no such line"))
    return bad


def problems(rom, battles):
    bad = []
    for b in battles:
        by_type = {}
        for p in rom.placed(b):
            by_type.setdefault(p[0], []).append(p)
        for t, ps in by_type.items():
            for i, (_, s, m, bottom, row, col) in enumerate(ps):
                if row >= FIELD_ROWS:
                    bad.append("battle $%03X %s slot %d monster $%03X: bottom %d, shield line on row %d, "
                               "behind the windows (field rows 0-%d)" % (b, t, s, m, bottom, row, FIELD_ROWS - 1))
                elif abs(row - min((bottom & 0xFF) + 7 >> 3, FIELD_ROWS - 1)) > OFF_ROWS:
                    bad.append("battle $%03X %s slot %d monster $%03X: bottom %d, shield line on row %d, "
                               "more than %d rows off its sprite's last row" % (b, t, s, m, bottom, row, OFF_ROWS))
                for _, s2, m2, _, row2, col2 in ps[i + 1:]:
                    if abs((row2 * 32 + col2) - (row * 32 + col)) < LINE_GAP:
                        bad.append("battle $%03X %s slots %d and %d (monsters $%03X, $%03X): shield lines on "
                                   "row %d at columns %d and %d overlap" % (b, t, s, s2, m, m2, row, col, col2))
    return bad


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
                          "MonsterStencil", "MonsterVRAMMapPtrs", "MonsterOverlap", "Ot6ShieldTbl"])
    rom = Rom(data, sym)
    src = read_sources(a.root)
    count = len(src["bm"]) // 15
    reach = sorted(f for f in reachable_formations(src) if f < count)
    if a.list:
        for b in range(count):
            for t, s, m, bottom, row, col in rom.placed(b):
                print("battle $%03X %-6s slot %d monster $%03X bottom %3d seed %2d row %2d column %2d%s"
                      % (b, t, s, m, bottom, data[rom.overlap + m], row, col,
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
        # 2. the v0.55 placement (no clear row sought): lines overlap
        keep = Rom.clear
        Rom.clear = lambda self, own, col, lower: own
        got = problems(rom, reach)
        Rom.clear = keep
        print("selftest no clear row sought: %s (%d overlap(s); %s)"
              % ("red, as it must be" if got else "GREEN: the overlap test is blind", len(got),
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
    bad = model_problems(rom) + problems(rom, reach)
    for p in bad:
        print("check_hud_rows:", p)
    if bad or fails:
        sys.exit(1)
    n = sum(len(rom.placed(b)) for b in reach)
    low = max((row, b) for b in reach for *_, row, col in rom.placed(b))
    unreached = problems(rom, [f for f in range(count) if f not in reach])
    print("check_hud_rows: %d gauged placements over %d reachable formations, lowest line on row %d "
          "(battle $%03X; field rows 0-%d), no two lines overlap, none more than %d rows off its sprite; "
          "the live table agrees (%d lines); "
          "%d problem(s) in unreached formations%s"
          % (n, len(reach), low[0], low[1], FIELD_ROWS - 1, OFF_ROWS, len(LIVE), len(unreached),
             (": " + "; ".join(unreached)) if unreached else ""))


if __name__ == "__main__":
    main()
