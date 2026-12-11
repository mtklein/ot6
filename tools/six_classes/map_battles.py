#!/usr/bin/env python3
"""map_battles.py -- the event battles each field map's scripts can start, in each world

    map_battles.py MAP...     what each map can start, and the way there
    map_battles.py --selftest

A map's scripts are its objects' events (NPCProp), its floor triggers (EventTrigger) and its entry event (MapInitEvent).
Each is followed through the event source: calls, jumps, branches, choices and fall-through, wherever a test can send it.

What a test can find is worked out for each world by itself.  A world begins with its switches known: a New Game's
(InitNPCSwitch, the rest clear), and for the World of Ruin those of the save the line makes as it begins
(checkpoints/wor-island-v1).  From there a switch can also hold whatever some script the world can run sets it to, and
an object stands there only when its own switch can be set; that is repeated until nothing more can change.  So a
battle the story used up in the World of Balance is not in the World of Ruin (its boss's switch is clear and nothing
sets it again), and one that comes with the World of Ruin is not in the World of Balance.  The sixteen switches a map's
load clears can hold only what the map's own scripts, or one that loads the map and plays on, set them to.  Within a
world it is an upper bound: every battle of the world that a map's scripts hold is listed, fought already or not, so it does not
matter which leg's play happened to meet it.

The last battle is not listed: the game does not come back from it, so it is the last leg's alone, whatever other leg
stops on its map (Kefka's, on map 411, where the leg before saves).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EV = ROOT / "ff6/src/event"
RUIN = 0x00A4           # 1 in the World of Ruin: carried along the way, since the scene that ends the World of Balance sets it
BOTH = {0, 1}
# the switches the engine itself writes ($1eb4-$1ebf, $1ed7-$1ed9, $1edc-$1edf: who is here, which way they face, what was
# pressed): they can always be either.  $01cc is always clear (init.asm's clr_switch, and no script sets it): the scripts'
# plain jump is a test of it
ENGINE = (set(range(0x1A0, 0x1F0)) | set(range(0x2B8, 0x2D0)) | set(range(0x2E0, 0x300))) - {0x1CC}
TEMP = range(0x1F0, 0x200)      # cleared as a map loads (init.asm's `stz $1ebe`, `stz $1ebf`)
LABEL = re.compile(r"^(?:\.proc\s+)?(?:::)?([A-Za-z_]\w*)(?::+|\s*$)(.*)")
SWITCH = re.compile(r"\$([0-9A-Fa-f]{4})=([01])")
WORD = re.compile(r":[+-]+|[A-Za-z_]\w*")


def number(rest):
    """a statement's first operand, in decimal or $hex"""
    return int(re.match(r"\$?\w+", rest)[0].replace("$", "0x"), 0)


class Script:
    """event_main.asm as a list of statements (op, operands), and {label: its index}"""

    def __init__(self, text):
        self.ops, self.at, self.anon = [], {}, []
        for line in text.split("\n"):
            line = line.split(";")[0].rstrip()
            m = LABEL.match(line)
            if m and (line.startswith(".proc") or ":" in line):
                self.at.setdefault(m[1], len(self.ops))
                line = m[2]
            elif line.startswith(":"):
                self.anon.append(len(self.ops))
                line = line[1:]
            t = line.strip()
            if t and t[0] != "." and not t.startswith("::_"):
                op, _, rest = t.partition(" ")
                self.ops.append((op, rest))

    def targets(self, i, rest):
        """the statements an operand names"""
        for w in WORD.findall(rest):
            if w[0] == ":":
                n = w.count("+") or -w.count("-")
                near = [a for a in self.anon if a > i] if n > 0 else [a for a in self.anon if a <= i]
                yield near[n - 1 if n > 0 else n]
            elif w in self.at:
                yield self.at[w]

    def reach(self, starts, world, can):
        """{event battle: one way to it} from the labels `starts`, in a world (0 Balance, 1 Ruin), where `can` is {switch:
        the values it can have}; a way that leaves the world ends there.  self.sets: the values the scripts gave switches;
        self.loads: {map: the statements after one that loads it}.  A start is a label or a statement"""
        came, todo, out, self.sets, self.loads = {}, [], {}, set(), {}

        def go(i, frm):
            if i < len(self.ops) and i not in came:
                came[i] = frm
                todo.append(i)

        def says(s, v):
            """what a test can answer"""
            s = int(s, 16)
            return {int(v) == x for x in ({world} if s == RUIN else BOTH if s in ENGINE else can.get(s, BOTH))}

        for s in starts:
            go(s if isinstance(s, int) else self.at[s], None)
        while todo:
            i = todo.pop()
            op, rest = self.ops[i]
            if op == "battle" and "FINAL_BATTLE" not in rest:
                out.setdefault(number(rest), i)
            if op in ("if_any", "if_all"):              # its tests, then `goto LABEL`
                j, tests = i + 1, []
                while self.ops[j][0] == "switch":
                    tests += [says(*x) for x in SWITCH.findall(self.ops[j][1])]
                    j += 1
                q = any if op == "if_any" else all
                if q(True in x for x in tests):
                    for t in self.targets(j, self.ops[j][1]):
                        go(t, i)
                if not q(False not in x for x in tests):
                    go(j + 1, i)
                continue
            m = SWITCH.match(rest)
            if m and op == "switch":
                s, v = int(m[1], 16), int(m[2])
                if s != RUIN or v == world:
                    self.sets.add((s, v))
                    go(i + 1, i)
                continue
            if m and op == "if_switch":
                a = says(*m.groups())
                if True in a:
                    for t in self.targets(i, rest):
                        go(t, i)
                if False in a:
                    go(i + 1, i)
                continue
            if op == "load_map":
                self.loads.setdefault(number(rest), set()).add(i + 1)
            for t in self.targets(i, rest):
                go(t, i)
            if op not in ("return", "restore_game"):
                go(i + 1, i)
        self.came = came
        return out

    def way(self, i):
        """the labels passed on the way to a statement"""
        names, out = {i: n for n, i in self.at.items()}, []
        while i is not None:
            if i in names:
                out.append(names[i])
            i = self.came[i]
        return out[::-1]


def starts_by_map():
    """{map: {(label, the switch its object needs or None)}} of its objects, triggers and entry event.  (A map with none
    shares the next one's place in the source: the last label above a block owns it.)"""
    out, here, need = {}, None, None
    for f in ("npc_prop.asm", "event_trigger.asm"):
        for line in (EV / f).read_text(errors="replace").split("\n"):
            line = line.split(";")[0]
            m = re.match(r"(?:NPCProp|EventTrigger)::_(\d+):", line)
            if m:
                here = int(m[1])
            m = re.match(r"\s+make_(?:special_)?npc\s+\{[^}]*\}(?:,\s*\$(\w+))?", line)
            if m:
                need = int(m[1], 16) if m[1] else None
            m = re.search(r"set_npc_event\s+(\w+)", line)
            if m and here is not None:
                out.setdefault(here, set()).add((m[1], need))
            m = re.search(r"make_event_trigger\s+\{[^}]*\},\s*(\w+)", line)
            if m:
                out.setdefault(here, set()).add((m[1], None))
    for line in (EV / "map_init_event.asm").read_text(errors="replace").split("\n"):
        r = re.match(r"\s+map_init_ptr\s+(\w+)\s*;.*//\s*(\d+)", line)
        if r:
            out.setdefault(int(r[2]), set()).add((r[1], None))
    return out


def begins(world):
    """the switches as a world begins ($1e80-$1f5f)"""
    if world == 0:
        npc = (ROOT / "ff6/src/field/init_npc_switch.dat").read_bytes()
        return (bytes(0x60) + npc).ljust(0xE0, b"\0")
    sram = (ROOT / "tools/tests/checkpoints/wor-island-v1/wor-island.sram").read_bytes()
    return sram[2 * 0xA00 + 0x880:][:0xE0]          # slot 3's copy


class World:
    """what the scripts can do in one world"""

    def __init__(self, world, script=None, starts=None, first=None):
        self.w, self.s = world, script or Script((EV / "event_main.asm").read_text(errors="replace"))
        self.starts = starts if starts is not None else starts_by_map()
        first = begins(world) if first is None else first
        self.can = {i: {first[i >> 3] >> (i & 7) & 1} for i in range(len(first) * 8)}
        while True:
            self.s.reach({a for m in self.starts for a in self.of(m)}, world, self.can)
            new = [(i, v) for i, v in self.s.sets if v not in self.can.get(i, BOTH)]
            if not new:
                break
            for i, v in new:
                self.can[i].add(v)

        self.loads = self.s.loads

    def of(self, m):
        """the labels a map's scripts can start at"""
        return {a for a, need in self.starts.get(m, ()) if need is None or need in ENGINE or 1 in self.can[need]}

    def battles(self, m):
        can = {**self.can, **{i: {0} for i in TEMP}}
        while True:
            self.s.reach(self.of(m) | self.loads.get(m, set()), self.w, can)
            new = {(i, v) for i, v in self.s.sets if i in TEMP and v not in can[i]}
            if not new:
                return self.s.reach(self.of(m), self.w, can)
            for i, v in new:
                can[i] = can[i] | {v}


def battles_by_map(world):
    """{map: its event battles} in a world"""
    w = World(world)
    return {m: set(w.battles(m)) for m in w.starts}


# a boss who leaves as the world ends, one who comes with it, a chain of switches, the plain jump and the tests of two
TEST = """
BOSS:   battle 1
        switch $0301=0
        switch $0002=1
        return
DRAGON: battle 2
        return
DOOR:   if_switch $0002=0, :+
        battle 3
:       if_any
                switch $0003=1
                switch $00A4=1
                goto RUIN
        if_all
                switch $0002=1
                switch $0003=1
                goto NEVER
        if_switch $01CC=0, OUT
NEVER:  battle 4
OUT:    return
RUIN:   battle 5
        call F
        battle 6
        return
.proc F
        obj_script SLOT_1
                move UP, 1
                end
        choice DRAGON, OUT
        return
.endproc  ; F
END:    if_switch $0002=0, OUT
        switch $00A4=1
        switch $0302=1
        battle 7
        restore_game
        battle 8
"""


def selftest():
    s, bad = Script(TEST), 0
    starts = {1: {("BOSS", 0x301)}, 2: {("DRAGON", 0x302)}, 3: {("DOOR", None)}, 4: {("END", None)}}

    def check(what, got, want):
        nonlocal bad
        bad += got != want
        print("%s  %s%s" % ("ok  " if got == want else "FAIL", what, "" if got == want else ": got %s, want %s" % (got, want)))

    def switches(*on):
        b = bytearray(0xE0)
        for i in on:
            b[i >> 3] |= 1 << (i & 7)
        return bytes(b)

    balance, ruin = World(0, s, starts, switches(0x301)), World(1, s, starts, switches(0x302, 0x002, 0x0A4))
    for what, w, want in (("in the first world: the boss, and the battle his fall opens; the dragon not yet, and nothing "
                           "past the world's end", balance, ({1}, set(), {3}, set())),
                          ("in the second: the dragon, the boss gone, the ways only the Ruin takes", ruin,
                           (set(), {2}, {2, 3, 5, 6}, {7}))):
        check(what, tuple(set(w.battles(m)) for m in (1, 2, 3, 4)), want)
    wob, wor = battles_by_map(0), battles_by_map(1)
    for m, b, what, want in ((209, 147, "the Nightshade in Owzer's house", (False, True)),
                             (221, 69, "Dadaluma in Zozo", (True, False)),
                             (22, 57, "Kefka at the Narshe battle", (True, False)),
                             (411, 101, "the last battle", (False, False))):
        check("%s (map %d, battle %d): %s" % (what, m, b, "the World of Ruin's alone" if want[1] else
                                              "the World of Balance's alone" if want[0] else "no map's"), (b in wob[m], b in wor[m]), want)
    return 1 if bad else 0


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        sys.exit(selftest())
    for world in (World(0), World(1)):
        for arg in sys.argv[1:]:
            for b, at in sorted(world.battles(int(arg)).items()):
                print("map %s world %d battle %d: %s" % (arg, world.w, b, " ".join(world.s.way(at))))
