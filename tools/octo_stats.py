#!/usr/bin/env python3
"""octo_stats.py BEFORE AFTER [--bosses] [--legs] -- two plays of the line, battle by battle (#571).

BEFORE and AFTER are directories of leg logs (build/states/<state>.log copies; suite_, quick_, last_run,
negatives and dotted names skipped).  Only the "[ot6] " copy of each line is read (not the [ot6note] echo).
A battle runs from a driver's "[open] party HP as the battle opens" line to its "[outcome] battle $FFF
<RESULT> after N ticks" line; between them:

  [board] n=.. mons=s<slot>:hp/max/shields,...   one a party action: the actions, and a break when a slot's
                                                  shields fall from above 0 to 0 (a break by the battle's
                                                  last action is not seen -- the same in both plays)
  [death]                                          a party member down
A battle is a boss fight when it pays an event reward (not "random reward") and a body in it has 4+ shields
or 2000+ max HP at some board.  Per leg and in total: battles, wins, losses, deaths, breaks a battle, party
actions and ticks a battle, the share of won battles with no break seen; --bosses lists each boss fight:
the party action that first saw a break, actions in all, ticks, breaks, deaths, result.

How far two plays differ by luck (LUCK below, printed with the totals).  v0.58's line had 127 deaths against
v0.57's 74: luck and our own saves, not the game.  Measured then: the 88 legs that boot a save, six
seeds each, one ROM, one driver and one set of saves at a time, 528 runs an arm; a play of the line drawn from them
10,000 times, a wiped leg tried again as a replay does (build/attempts/wt/v058-rc/octo/broad/: DESIGN.txt,
RESULT-ABC.txt, RESULT-D.txt, SPREAD.txt).
  Deaths on those legs, the middle 95% of plays: v0.58 under its own driver 65 to 104, mean 84; v0.57 57 to 98,
    mean 76.  The legs that boot no save had a quarter more on top in both lines (16 on 58, 27 on 100), so about 80
    to 130 for a whole play of v0.58 (scaled, not measured).
  Two plays from the same saves: up to 1.5 times apart in deaths, in 95% of pairs.
  Wipes, each one a leg retried: 0 to 4.  The arm with v0.58's driver gave 0 to 1, but its line had 3 in these legs:
    six seeds a leg miss a leg's rare disasters, so the widest arm is the one to read against.
What it leaves out: in a real play levels, gear and supplies carry over from leg to leg; here every leg starts from
the same save.  The two releases' saves, on one ROM and driver, were 1.24 times apart.  That is one look only, but
with it two real plays can be about 1.75 times apart.  It holds for the line and the driver of v0.58; a leg added or a
driver that plays otherwise moves it.
"""
import glob
import os
import re
import sys

OPEN = re.compile(r"^\[ot6\] (.*?)\[open\] party HP as the battle opens")
OUT = re.compile(r"^\[ot6\] (.*?)\[outcome\] battle \$([0-9A-F]+) (.+?) after (\d+) ticks(.*)$")
BOARD = re.compile(r"^\[ot6\] (.*?)\[board\] n=(\d+) .*mons=(\S*)")
DEATH = re.compile(r"^\[ot6\] .*\[death\] ")
PASS = re.compile(r"^\[ot6\] PASS \(frame (\d+)\)")
FAIL = re.compile(r"^\[ot6\] \[retry\] attempt \d+/\d+ FAILED class=(\S+) frame=(\d+)")
SKIP = ("suite_", "quick_", "last_run", "checkpoint_negative", "callback_negative")


def legs(tree):
    for p in sorted(glob.glob(os.path.join(tree, "*.log"))):
        name = os.path.basename(p)[:-4]
        if name.startswith(SKIP) or "." in name:
            continue
        yield name, p


def read(tree):
    out = {}
    for name, p in legs(tree):
        L = dict(battles=[], frames=0, passed=False, fails=[], deaths=0)
        cur = None
        for line in open(p, errors="replace"):
            if not line.startswith("[ot6] "):
                continue
            m = PASS.match(line)
            if m:
                L["frames"] += int(m.group(1))
                L["passed"] = True
            m = FAIL.match(line)
            if m:
                L["fails"].append(m.group(1))
                L["frames"] += int(m.group(2))
            if DEATH.match(line):
                L["deaths"] += 1
                if cur is not None:
                    cur["deaths"] += 1
            m = OPEN.match(line)
            if m:
                cur = dict(tag=m.group(1).strip(), actions=0, breaks=0, first=None, sh={}, maxsh=0, maxhp=0, deaths=0)
                continue
            m = BOARD.match(line)
            if m and cur is not None:
                cur["actions"] += 1
                for part in m.group(3).split(","):
                    q = re.match(r"s(\d):(\d+)/(\d+)/(\d+)$", part)
                    if not q:
                        continue
                    s, mx, shn = q.group(1), int(q.group(3)), int(q.group(4))
                    cur["maxhp"] = max(cur["maxhp"], mx)
                    cur["maxsh"] = max(cur["maxsh"], shn)
                    if cur["sh"].get(s, 0) > 0 and shn == 0:
                        cur["breaks"] += 1
                        if cur["first"] is None:
                            cur["first"] = cur["actions"]
                    cur["sh"][s] = shn
                continue
            m = OUT.match(line)
            if m and cur is not None:
                cur.update(form=m.group(2), result=m.group(3), ticks=int(m.group(4)),
                           event="random reward" not in m.group(5))
                cur["boss"] = cur["event"] and (cur["maxsh"] >= 4 or cur["maxhp"] >= 2000)
                L["battles"].append(cur)
                cur = None
        out[name] = L
    return out


def summary(t, keys, sel=lambda b: True):
    B = [b for k in keys for b in t[k]["battles"] if sel(b)]
    won = [b for b in B if b["result"] == "WON"]
    lost = [b for b in B if b["result"] != "WON" and "LEFT" not in b["result"] and "ESCAPED" not in b["result"]]
    n = len(B)
    return dict(legs=len(keys), battles=n, won=len(won), lost=len(lost), other=n - len(won) - len(lost),
                deaths=sum(t[k]["deaths"] for k in keys), bdeaths=sum(b["deaths"] for b in B),
                retries=sum(len(t[k]["fails"]) for k in keys), frames=sum(t[k]["frames"] for k in keys),
                breaks=sum(b["breaks"] for b in B), actions=sum(b["actions"] for b in B),
                ticks=sum(b["ticks"] for b in B), nobreak=sum(1 for b in won if b["breaks"] == 0),
                gauged_won=sum(1 for b in won if b["maxsh"] > 0),
                nobreak_gauged=sum(1 for b in won if b["breaks"] == 0 and b["maxsh"] > 0),
                results=sorted(set(b["result"] for b in B)))


def fmt(s):
    n = max(1, s["battles"])
    return ("legs %d; battles %d (won %d, lost %d, other %d; results %s); deaths %d (%d inside a battle); leg retries "
            "%d; leg frames %d; breaks %d (%.2f a battle); party actions %d (%.2f a battle); ticks %d (%.0f a battle); "
            "won with no break seen %d of %d (%.1f%%), of those with a gauged body %d of %d (%.1f%%)" % (
                s["legs"], s["battles"], s["won"], s["lost"], s["other"], "/".join(s["results"]), s["deaths"],
                s["bdeaths"], s["retries"], s["frames"], s["breaks"], s["breaks"] / n, s["actions"], s["actions"] / n,
                s["ticks"], s["ticks"] / n, s["nobreak"], s["won"], 100.0 * s["nobreak"] / max(1, s["won"]),
                s["nobreak_gauged"], s["gauged_won"], 100.0 * s["nobreak_gauged"] / max(1, s["gauged_won"])))


LUCK = ("== luck alone (v0.58's measurement, see this file's head): two plays of one game are up to 1.5 times apart in "
        "deaths from the same saves,\n   about 1.75 times with gear and levels carried over; 0 to 4 legs wiped and "
        "retried. Only a number well outside asks for a closer look.")


def main():
    a, b = read(sys.argv[1]), read(sys.argv[2])
    both = sorted(k for k in a if k in b and a[k]["passed"] and b[k]["passed"])
    print("== legs: A %d (%d passed), B %d (%d passed); passed in both %d" % (
        len(a), sum(r["passed"] for r in a.values()), len(b), sum(r["passed"] for r in b.values()), len(both)))
    print("== not passed in A: %s" % sorted(k for k in a if not a[k]["passed"]))
    print("== not passed in B: %s" % sorted(k for k in b if not b[k]["passed"]))
    for lbl, sel in (("all", lambda x: True), ("random", lambda x: not x["event"]), ("event", lambda x: x["event"]),
                     ("boss", lambda x: x["boss"])):
        print("== A (before) %-6s: %s" % (lbl, fmt(summary(a, both, sel))))
        print("== B (after)  %-6s: %s" % (lbl, fmt(summary(b, both, sel))))
    da, db = (summary(t, both)["deaths"] for t in (a, b))
    print(LUCK)
    print("   here: deaths %d and %d%s" % (
        da, db, ", %.2f times apart" % (max(da, db) / min(da, db)) if min(da, db) else ""))
    if "--legs" in sys.argv:
        for k in both:
            sa, sb = summary(a, [k]), summary(b, [k])
            print("%-28s battles %3d -> %3d  deaths %2d -> %2d  retries %d -> %d  breaks/b %.2f -> %.2f  actions/b "
                  "%.1f -> %.1f  ticks/b %5.0f -> %5.0f  nobreak %d/%d -> %d/%d  frames %7d -> %7d" % (
                      k, sa["battles"], sb["battles"], sa["deaths"], sb["deaths"], sa["retries"], sb["retries"],
                      sa["breaks"] / max(1, sa["battles"]), sb["breaks"] / max(1, sb["battles"]),
                      sa["actions"] / max(1, sa["battles"]), sb["actions"] / max(1, sb["battles"]),
                      sa["ticks"] / max(1, sa["battles"]), sb["ticks"] / max(1, sb["battles"]),
                      sa["nobreak"], sa["won"], sb["nobreak"], sb["won"], sa["frames"], sb["frames"]))
    if "--bosses" in sys.argv:
        def d(x):
            if x is None:
                return "%-70s" % "-"
            return "%-70s" % ("$%s %s %s: 1st break act %s, %d acts, %d ticks, %d brk, %d dead" % (
                x["form"], x["tag"][:14], x["result"], x["first"], x["actions"], x["ticks"], x["breaks"], x["deaths"]))
        for k in both:
            ba = [x for x in a[k]["battles"] if x["boss"]]
            bb = [x for x in b[k]["battles"] if x["boss"]]
            for i in range(max(len(ba), len(bb))):
                print("%-22s %s | %s" % (k, d(ba[i] if i < len(ba) else None), d(bb[i] if i < len(bb) else None)))


if __name__ == "__main__":
    main()
