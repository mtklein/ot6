#!/usr/bin/env python3
"""leg_species.py -- the species each leg of the line can be dealt, from the ROM, for the route's area dress (#566, #568;
tools/tests/lib/ot6_field.lua M.gearDressPlan).

Two steps, so that no draw is in the table:

  the ground    leg_ground.txt, beside this file: for each generator, where its legs can be attacked -- the field maps it
                walks that deal battles, the world map's battle cells it walks (a WorldBattleGroup index: the sector, 32 x
                32 tiles, and the terrain), and the event battles it fights (an EventBattleGroup index).  That is the
                route's geography: it changes when a route does.
                In the World of Ruin a field map also deals every event battle its own scripts can start there
                (map_battles.py: its objects' events, its floor triggers and its entry event, wherever that world's
                switches can send them).  There the order is free and some bosses wander, so which leg meets one is a
                draw (v0.59: the Ice Dragon of the Narshe cliffs, map 34, was fought in gen_wor_tritoch's leg; every play
                before had met him in gen_wor_narshe's).  `sky=1` is a leg that flies there while Doom Gaze lives: the
                world engine starts him, not a script (ctrl.asm, "check for doom gaze"), wherever the ship crosses one of
                two cells drawn anew at every take-off.  The World of Balance's are the story's: every play fights the
                same ones in the same legs, so `event=` has them all, and reading them from the maps as well would list
                the fights the story has used up or not come to yet (260 species over 67 legs).
  the species   M.LEG_SPECIES, written into ot6_field.lua between the "-- BEGIN leg_species" and "-- END leg_species"
                markers: every formation the built ROM's pools hold for that ground (each group's four words, variants
                included; both formations of an event battle; the battles a boss's script changes to), and their
                species.  A leg's dress prepares for the leg and the one after it in the line's order (a save's dress at a
                leg's end arms the next), so each entry is the union of the leg's species and its successor's -- the next
                run ON THE LINE (the chain from power-on to the graph's end), never a branch leg nothing boots, so the
                line's dress does not move for a branch (wt/v065-nextleg); a branch takes the line leg after it.  The Veldt
                is left out: it deals any formation met before, which is every class, so it says nothing about what to
                wear, and it would drown the ground around it.

    leg_species.py --write             the table from the ground and the ROM
    leg_species.py --check             the table is what --write would write (qualification)
    leg_species.py --covers LOGDIR     every species the play's logs could be, and were, dealt is in the table: exit 1
                                       when one is not, or when a leg has no log or no [tiles] line to judge
                                       (qualification, on the replayed line's logs)
    leg_species.py --survey LOGDIR     add the ground LOGDIR's legs walked to leg_ground.txt (a route changed), then --write

The table used to be read from play: the sectors walked and the formations met.  It changed with every draw, the dress
changed with it, and the next replay met something new, so its check could only be a report (#568).  It also read the
wrong byte for the world map (the sector alone, where the game's index is the sector and the terrain), and took what
the trace recorded in battles and menus there for ground walked: the World of Ruin's legs were dressed for the World of
Balance's first fields.
Run from the repository root; needs the built ROM.
"""
import argparse
import glob
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(ROOT / "tools"))
import map_battles  # noqa: E402
import route_data  # noqa: E402
import savestate_party  # noqa: E402
import stages  # noqa: E402

LIB = ROOT / "tools/tests/lib/ot6_field.lua"
GROUND = Path(__file__).resolve().parent / "leg_ground.txt"
TILES = re.compile(r"^\[ot6\] \[tiles\] map=(\d+) n=\d+ xy=(\S*)")
TENT_MAP = 3       # the world map's Tent, a map the party never walks (ot6_field.lua M.TENT_MAP)
KEYS = re.compile(r"^\[ot6\] .*\[keys\] form=\$([0-9A-F]+) ")
VELDT = 0xFF
COLOSSEUM = 575    # the Colosseum's formation: its one body is the wager's opponent, put in as the match loads


class Pools:
    """the built ROM's formations, by ground"""

    def __init__(self):
        self.d = route_data.Data()
        self.tilemap = {w: self.d.world_tilemap(w) for w in (0, 1)}
        self.events = {}
        n = (ROOT / "ff6/src/field/event_battle_group.dat").stat().st_size // 4
        for g in range(n):
            for f in self.d.event_battle(g):
                self.events.setdefault(f, set()).add(g)
        self.to = self.changes()
        self.ruin_events = map_battles.battles_by_map(1)
        line = generators()
        self.ruin_legs = {g for _s, g in line[[s for s, _g in line].index("wor_island"):]}

        # Doom Gaze's event battle group: the word `ldx`ed just before EventBattleGroup is read, four bytes a group
        ctrl = (ROOT / "ff6/src/world/ctrl.asm").read_text().split("; check for doom gaze")[1]
        self.sky = int(re.search(r"ldx +#\$(\w+)\s+lda +f:EventBattleGroup,x", ctrl)[1], 16) // 4

    def ruin(self, g):
        """are a generator's legs played in the World of Ruin?"""
        return g in self.ruin_legs

    def group(self, g):
        out = set()
        for w in self.d.group_words(g):
            f = w & 0x1FF
            out |= set(range(f, f + 4)) if w & 0x8000 else {f}
        return out

    def field(self, m):
        """a field map's pool, or nothing where it has no random battles (MapProp +5 bit 7)"""
        return self.group(self.d.field_group(m)) if self.d.b(self.d.at("MapProp", m * 33 + 5)) & 0x80 else set()

    def scripted(self, m):
        """the formations of every event battle a field map's scripts can start in the World of Ruin, with what they
        change to"""
        out = set()
        for e in self.ruin_events.get(m, ()):
            for f in self.d.event_battle(e):
                out |= self.change(f)
        return out

    def cell(self, i):
        g = self.d.b(self.d.at("WorldBattleGroup", i))
        return g, set() if g == VELDT else self.group(g)

    def cell_at(self, world, x, y):
        """the battle cell under a world tile, or None where the party cannot be attacked: no battles on the tile, or none
        at its sector's rate"""
        pr = self.d.world_prop(world, self.tilemap[world][y * 256 + x])
        if not pr & 0x40:
            return None
        i, _g, rate = self.d.world_group(world, x, y, (pr >> 8) & 7)
        return None if rate == 3 else i

    def bodies(self, f):
        """every species a formation holds, those a script shows later among them (the demon Chadarnook, Chupon)"""
        if f == COLOSSEUM:
            return []
        r = self.d.rom[self.d.at("BattleMonsters", f * 15):][:15]
        return [r[2 + s] | ((r[14] >> s) & 1) << 8 for s in range(6)
                if r[1] >> s & 1 or (r[2 + s] != 0xFF and r[2 + s] | ((r[14] >> s) & 1) << 8 < 384)]

    def changes(self):
        """{a formation, or ("body", species): the formations a script changes the battle to} (AI $F2: mode, formation
        word): by the formation where the block asks for it (`if_battle_id`, condition $1B: the statues' tiers, whose
        script is no body's of theirs), else by the body whose script it is"""
        d, out = self.d, {}
        for sp in range(384):
            at, i, ends, where = d.at("AIScript") + d.w(d.at("AIScriptPtrs", sp * 2)), 0, 0, None
            while ends < 2 and i < 4096:
                op = d.b(at + i)
                if op == 0xFC and d.b(at + i + 1) == 0x1B:
                    where = d.w(at + i + 2) & 0x3FF
                elif op == 0xF2:
                    out.setdefault(("body", sp) if where is None else where, set()).add(d.w(at + i + 2) & 0x3FF)
                elif op in (0xFE, 0xFF):
                    where = None
                ends += op == 0xFF
                i += d.AI_LEN[op] if op >= 0xF0 else 1
        return out

    def change(self, f):
        """f and every formation the battle can be changed to from it"""
        seen, todo = set(), [f]
        while todo:
            f = todo.pop()
            if f not in seen:
                seen.add(f)
                todo += self.to.get(f, set()).union(*(self.to.get(("body", sp), set()) for sp in self.bodies(f)))
        return seen

    def forms(self, ground, ruin):
        """(the formations a ground deals, in the World of Ruin or not, whether it is Veldt)"""
        out, veldt = set(), False
        for kind, i in ground:
            if kind == "map":
                out |= self.field(i) | (self.scripted(i) if ruin else set())
            elif kind == "world":
                g, fs = self.cell(i)
                out |= fs
                veldt = veldt or g == VELDT
            else:
                for f in self.d.event_battle(self.sky if kind == "sky" else i):
                    out |= self.change(f)
        return out, veldt

    def species(self, forms):
        return {s for f in forms for s in self.bodies(f)}


def walks(tiles):
    """the tiles of a walk: runs of three or more that touch.  Before v0.58 the trace also recorded, on the world map, what
    a battle or a menu keeps in the party's two coordinate bytes ($E0, $E2): lone tiles, and rows and columns 0-8, which
    no route walks"""
    todo, out = {(x, y) for x, y in tiles if x > 8 and y > 8}, set()
    while todo:
        run, edge = set(), [todo.pop()]
        while edge:
            x, y = edge.pop()
            run.add((x, y))
            near = {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)} & todo
            todo -= near
            edge += near
        if len(run) >= 3:
            out |= run
    return out


def doom_gaze_dead(path):
    """is Doom Gaze beaten ($1DD2 bit 0) in the state a leg's log made?"""
    raw = savestate_party.biggest_stream(path[:-len(".log")] + ".mss")
    at = savestate_party.find_char_block(raw) if raw else None
    if at is None:
        raise SystemExit("leg_species: no state beside %s to read $1DD2 from" % path)
    return bool(raw[at - savestate_party.CHAR_BLOCK + 0x1DD2] & 1)


def survey(p, path, ruin):
    """(the ground one leg's log walked or flew over, the formations it opened)"""
    ground, met, world, flew = set(), set(), {0: set(), 1: set()}, False
    for line in open(path, errors="replace"):
        flew = flew or line.startswith("[ot6] [fly] ")
        m = TILES.match(line)
        if m:
            mp = int(m.group(1))
            if mp in (0, 1):
                world[mp] |= {tuple(int(v) for v in xy.split(":")) for xy in m.group(2).split(",") if ":" in xy}
            elif mp < 415 and mp != TENT_MAP and (p.field(mp) or (ruin and p.ruin_events.get(mp))):
                ground.add(("map", mp))
            continue
        m = KEYS.match(line)
        if m:
            met.add(int(m.group(1), 16) & 0x3FF)
    for w, tiles in world.items():
        long = walks(tiles)
        for x, y in tiles:
            c = p.cell_at(w, x & 255, y & 255) if x > 8 and y > 8 else None
            # (on the Veldt a short run counts too: gen_wor_veldt hunts there a step or two at a time, by its draws, and
            # what it meets is in no other pool)
            if c is not None and ((x, y) in long or p.cell(c)[0] == VELDT):
                ground.add(("world", c))
    # (dead at the leg's end and met in it: he lived as it took off)
    if ruin and flew and (met & set(p.d.event_battle(p.sky)) or not doom_gaze_dead(path)):
        ground.add(("sky", 1))
    return ground, met


def generators():
    """the line's states in order, each with its generator"""
    gen_of, state = {}, None
    for line in open(ROOT / "build.ninja"):
        m = re.match(r"build build/states/(\w+)\.mss\.lua .*: generate", line)
        if m:
            state = m.group(1)
            continue
        m = re.match(r"\s+gen = (\w+)", line)
        if m and state:
            gen_of[state] = m.group(1)
            state = None
    return [(s, gen_of[s]) for s in stages.line_order(str(ROOT / "build.ninja")) if s in gen_of]


def read_ground():
    out = {}
    for line in GROUND.read_text().splitlines() if GROUND.exists() else ():
        if not line or line.startswith("#"):
            continue
        leg, _, rest = line.partition(":")
        out[leg] = {(k, int(v)) for w in rest.split() for k, v in [w.split("=")]}
    return out


def write_ground(g):
    head = ["# leg_ground.txt -- where each generator's legs can be attacked (leg_species.py --survey; #568):",
            "# map=N a field map that deals battles, world=N a WorldBattleGroup index (world * 256 + sector * 4 + terrain",
            "# group), event=N an EventBattleGroup index, sky=1 the World of Ruin's air",
            "# while Doom Gaze lives.  Routes, not draws: add to it when a route changes."]
    order = {"map": 0, "world": 1, "event": 2, "sky": 3}
    GROUND.write_text("\n".join(head + ["%s: %s" % (leg, " ".join("%s=%d" % e for e in sorted(
        g[leg], key=lambda e: (order[e[0]], e[1])))) for leg in sorted(g)]) + "\n")


def line_states():
    """the line's states: the chain from the graph's end (end=True) back along each run's `prev` to power-on, with
    every state a line run publishes (`also`).  A state off that chain is a branch leg: nothing on the line boots it."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("savestate_graph", ROOT / "tools/tests/savestate_graph.py")
    g = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(g)
    by = {}
    for e in g.STATES:
        for s in [e["state"]] + list(e["also"] or []):
            by[s] = e
    ends = [e for e in g.STATES if e.get("end")]
    assert len(ends) == 1, "the graph names %d line ends, not one" % len(ends)
    out, cur = set(), ends[0]["state"]
    while cur:
        e = by[cur]
        out.add(e["state"])
        out.update(e["also"] or [])
        cur = e["prev"]
    return out


def table(p, ground):
    """{generator: its species and the next line leg's}.  The next leg is the next run on the line in the line's
    order, for a line leg and a branch alike: no line leg's dress reads a branch's ground (wt/v065-nextleg; until
    then gen_kolts was dressed for gen_kolts_pool's ground, gen_sabin_camp for gen_wob_camp_telstar's, ...)."""
    line, out, on = generators(), {}, line_states()
    own = {g: p.forms(ground.get(g, ()), p.ruin(g))[0] for _s, g in line}
    for i, (_s, g) in enumerate(line):
        j = i + 1
        while j < len(line) and line[j][0] not in on:
            j += 1
        nxt = own[line[j][1]] if j < len(line) else set()
        out.setdefault(g, set()).update(p.species(own[g] | nxt))
    return {g: v for g, v in out.items() if v}


def in_lib():
    text = LIB.read_text()
    a, b = text.find("-- BEGIN leg_species"), text.find("-- END leg_species")
    assert a >= 0 and b > a, "no leg_species markers in " + str(LIB)
    got = {m.group(1): {int(v, 16) for v in m.group(2).split(", ") if v}
           for m in re.finditer(r"^  (\w+) = \{ ([^}]*) \},$", text[a:b], re.M)}
    return text, a, b + len("-- END leg_species\n"), got


def block(t):
    return "\n".join(["-- BEGIN leg_species (tools/six_classes/leg_species.py --write; do not edit by hand)",
                      "M.LEG_SPECIES = {   -- generator (OT6_SCRIPT) -> the species its legs and the next ones can be dealt"]
                     + ["  %s = { %s }," % (g, ", ".join("0x%03X" % s for s in sorted(t[g]))) for g in sorted(t)]
                     + ["}", "-- END leg_species"]) + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    how = ap.add_mutually_exclusive_group(required=True)
    how.add_argument("--write", action="store_true")
    how.add_argument("--check", action="store_true")
    how.add_argument("--covers", metavar="LOGDIR")
    how.add_argument("--survey", metavar="LOGDIR")
    args = ap.parse_args()
    p, ground = Pools(), read_ground()

    if args.survey:
        added = 0
        for s, g in generators():
            path = os.path.join(args.survey, s + ".log")
            if not os.path.exists(path):
                continue
            walked, met = survey(p, path, p.ruin(g))
            have = ground.setdefault(g, set())
            forms, veldt = p.forms(have | walked, p.ruin(g))
            # a battle no pool on this ground holds is an event's: every event group that deals it
            for f in met - forms:
                if not (veldt and f < 512):
                    walked |= {("event", e) for e in p.events.get(f, ())}
            added += len(walked - have)
            have |= walked
        write_ground({g: v for g, v in ground.items() if v})
        print("leg_species: %d places added to %s" % (added, GROUND.relative_to(ROOT)))

    text, a, b, old = in_lib()
    if args.covers:
        bad = unread = 0
        for s, g in generators():
            path = os.path.join(args.covers, s + ".log")
            if not os.path.exists(path) or not any(TILES.match(x) for x in open(path, errors="replace")):
                unread += 1
                print("leg_species: %s (%s): %s" % (g, s, "no [tiles] line in its log" if os.path.exists(path) else "no log"))
                continue
            walked, met = survey(p, path, p.ruin(g))
            forms, veldt = p.forms(walked | ground.get(g, set()), p.ruin(g))
            if veldt:         # (the Veldt's battles: formations 0-511, whatever was met before, GetVeldtBattle)
                met = {f for f in met if f >= 512}
            dealt = p.species(forms | met) - old.get(g, set())
            if dealt:
                bad += 1
                new = sorted("%s=%d" % e for e in walked - ground.get(g, set()))
                print("leg_species: %s (%s) could be dealt %s, which M.LEG_SPECIES does not list; ground not in "
                      "leg_ground.txt: %s" % (g, s, " ".join("$%03X" % x for x in sorted(dealt)), " ".join(new) or "none"))
        if bad:
            print("leg_species: %d leg(s) not covered: --survey %s and commit it.  The table is in the library, which every "
                  "leg is played under, so a release then needs a dated line in tools/tests/replay.txt and a full replay"
                  % (bad, args.covers))
        if unread:
            print("leg_species: %d leg(s) cannot be judged: play them" % unread)
        if not bad and not unread:
            print("leg_species: the table covers " + args.covers)
        return 1 if bad or unread else 0

    new = text[:a] + block(table(p, ground)) + text[b:]
    if args.check:
        print("leg_species: the table %s" % ("is the ROM's for leg_ground.txt" if new == text
                                             else "is not what --write would write: run it"))
        return 0 if new == text else 1
    LIB.write_text(new)
    _t, _a, _b, got = in_lib()
    print("leg_species: %d generators, %d species-generator pairs" % (len(got), sum(len(v) for v in got.values())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
