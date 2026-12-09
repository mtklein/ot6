"""map_battles.py -- the event battles each field map's scripts can start: from its objects' events (NPCProp), its floor triggers
(EventTrigger) and its entry event (MapInitEvent), through every label the code reaches (calls, jumps, branches, fall-through)"""
import re
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
LABEL = re.compile(r'^([A-Za-z_][A-Za-z0-9_:]*):')
EV = ROOT / 'ff6/src/event'


def code():
    """{label: [lines]} of event_main.asm, each label's lines up to the next label, and the label that follows it"""
    blocks, order, cur = {}, [], None
    for line in (EV / 'event_main.asm').read_text(errors='replace').split('\n'):
        m = LABEL.match(line)
        if m:
            cur = m[1]
            blocks[cur] = []
            order.append(cur)
            rest = line[m.end():]
            if rest.strip():
                blocks[cur].append(rest)
        elif cur is not None:
            blocks[cur].append(line.split(';')[0])
    nxt = {a: b for a, b in zip(order, order[1:])}
    return blocks, nxt


def reach(blocks, nxt, starts):
    """the event battles, and the labels, reached from starts"""
    seen, todo, battles = set(), list(starts), set()
    while todo:
        a = todo.pop()
        if a in seen or a not in blocks:
            continue
        seen.add(a)
        ended = False
        for line in blocks[a]:
            t = line.split()
            if not t:
                continue
            if t[0] == 'battle':
                battles.add(int(t[1].rstrip(','), 0))
            for tok in re.findall(r'[A-Za-z_][A-Za-z0-9_]*', ' '.join(t[1:])):
                if tok in blocks:
                    todo.append(tok)
            # (an indented `end` closes an object script, not the event)
            ended = t[0] in ('return', 'jump', 'exit') and line.startswith('        ') and not line.startswith('                ')
        if not ended and a in nxt:
            todo.append(nxt[a])
    return battles, seen


def starts_by_map():
    """{map: the labels its objects, triggers and entry event start}"""
    out = {}
    for f, head, ref in (('npc_prop.asm', r'^NPCProp::_(\d+):', r'set_npc_event\s+(\w+)'),
                         ('event_trigger.asm', r'^EventTrigger::_(\d+):', r'make_event_trigger\s+\{[^}]*\},\s*(\w+)')):
        m = None
        for line in (EV / f).read_text(errors='replace').split('\n'):
            h = re.match(head, line)
            if h:
                m = int(h[1])
                continue
            r = re.search(ref, line)
            if r and m is not None:
                out.setdefault(m, set()).add(r[1])
    for line in (EV / 'map_init_event.asm').read_text(errors='replace').split('\n'):
        r = re.match(r'\s+map_init_ptr\s+(\w+)\s*;.*//\s*(\d+)', line)
        if r:
            out.setdefault(int(r[2]), set()).add(r[1])
    return out


def battles_by_map():
    blocks, nxt = code()
    return {m: reach(blocks, nxt, s)[0] for m, s in starts_by_map().items()}


