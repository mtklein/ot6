#!/usr/bin/env python3
"""cleanup.py -- clear old build output and finished work after a release.

Run by the coordinator as the last step of a release (.claude/commands/tlm.md,
section 4), and any time disk use grows.  It prints what it would remove;
--yes removes it.

What goes:
  build/attempts/   evidence of every release before the latest one: a top-level
                    or wt/ entry whose name carries a version older than the
                    latest tag (v055-..., wt/v055-..., review-v055-...), and
                    unversioned entries (labs, audits) untouched for --days
  build/test-runs/  per-run scratch older than --days
  build/rel-v*-dl/  release downloads (the golden saves are already taken)
  build/results.*/  results moved aside for a full gate
  build/release/    zips, APKs, PDFs and folders of releases before the latest
                    (they are on GitHub)
  ~/mesen-pins/     emulator builds other than the one tools/mesen/EMULATOR pins
  git               local wt/* and worktree-* branches merged into main or whose
                    version is older than the latest tag; the same remote wt/*
                    branches; worktrees under .claude/worktrees with no running
                    process and a merged or old branch

What stays: everything for the latest release and anything versioned after it
(work in flight), build/states, build/checkpoints and the rest of build/.
"""
import argparse, os, re, shutil, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
B = ROOT / "build"
VER = re.compile(r"v0?(\d)(\d\d)\b|v(\d)\.(\d\d)\b")


def git(*a, check=True):
    return subprocess.run(["git", "-C", str(ROOT), *a], capture_output=True, text=True,
                          check=check).stdout


def latest():
    tags = [t for t in git("tag", "--list", "v*").split() if re.fullmatch(r"v\d+\.\d+", t)]
    best = max(tags, key=lambda t: tuple(int(x) for x in t[1:].split(".")))
    a, b = best[1:].split(".")
    return int(a) * 100 + int(b), best


def version_of(name):
    m = re.search(r"v(\d)(\d\d)(?!\d)", name) or re.search(r"v(\d)\.(\d\d)(?!\d)", name)
    return int(m.group(1)) * 100 + int(m.group(2)) if m else None


def size(p):
    if p.is_file():
        return p.stat().st_size
    n = 0
    for dp, _, fs in os.walk(p):
        for f in fs:
            try:
                n += os.lstat(os.path.join(dp, f)).st_size
            except OSError:
                pass
    return n


def old(p, days):
    try:
        return time.time() - p.stat().st_mtime > days * 86400
    except OSError:
        return False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--yes", action="store_true", help="remove; without it, only print")
    ap.add_argument("--days", type=float, default=2, help="age for scratch and unversioned labs")
    ap.add_argument("--no-remote", action="store_true", help="leave remote branches alone")
    a = ap.parse_args()
    cur, tag = latest()
    print(f"cleanup: keeping {tag} and later; {'removing' if a.yes else 'dry run (--yes removes)'}")
    paths = []

    att = B / "attempts"
    for top in sorted(att.iterdir()) if att.is_dir() else []:
        kids = sorted(top.iterdir()) if top.name == "wt" else [top]
        for p in kids:
            v = version_of(p.name)
            if (v is not None and v < cur) or (v is None and old(p, 14)):
                paths.append(p)
    tr = B / "test-runs"
    paths += [p for p in sorted(tr.iterdir()) if old(p, a.days)] if tr.is_dir() else []
    paths += sorted(B.glob("rel-v*-dl")) + sorted(B.glob("results.*"))
    rel = B / "release"
    paths += [p for p in sorted(rel.iterdir()) if (version_of(p.name) or cur) < cur] if rel.is_dir() else []
    pin = (ROOT / "tools/mesen/EMULATOR").read_text().split()[-1]
    pins = Path.home() / "mesen-pins"
    paths += [p for p in sorted(pins.iterdir()) if p.name != pin] if pins.is_dir() else []

    total = 0
    for p in paths:
        s = size(p)
        total += s
        print(f"  {s / 2**30:7.2f} GB  {p}")
        if a.yes:
            shutil.rmtree(p) if p.is_dir() and not p.is_symlink() else p.unlink()

    # git: worktrees, then local branches, then remote wt/* branches
    busy = subprocess.run(["sh", "-c", "ps -eo args"], capture_output=True, text=True).stdout
    wts = git("worktree", "list", "--porcelain")
    for block in wts.split("\n\n"):
        m = re.search(r"^worktree (.+)$", block, re.M)
        br = re.search(r"^branch refs/heads/(.+)$", block, re.M)
        if not m or ".claude/worktrees" not in m.group(1):
            continue
        wt = m.group(1)
        if wt in busy:
            print(f"  keep worktree {wt} (a process is running in it)")
            continue
        b = br.group(1) if br else None
        v = version_of(b or wt)
        merged = b and not git("log", "--oneline", f"main..{b}").strip()
        if merged or (v is not None and v < cur) or (v is None and old(Path(wt), 14)):
            print(f"  worktree {wt} ({b})")
            if a.yes:
                git("worktree", "remove", "--force", wt, check=False)
    if a.yes:
        git("worktree", "prune")
    for b in git("branch", "--list", "wt/*", "worktree-*", "--format=%(refname:short)").split():
        merged = not git("log", "--oneline", f"main..{b}").strip()
        v = version_of(b)
        if merged or (v is not None and v < cur):
            print(f"  branch {b}")
            if a.yes:
                git("branch", "-D", b, check=False)
    if not a.no_remote:
        git("fetch", "-q", "--prune", "origin", check=False)
        for r in git("branch", "-r", "--list", "origin/wt/*", "--format=%(refname:short)").split():
            b = r.split("/", 1)[1]
            merged = not git("log", "--oneline", f"main..{r}").strip()
            v = version_of(b)
            if merged or (v is not None and v < cur):
                print(f"  remote branch {b}")
                if a.yes:
                    git("push", "-q", "origin", "--delete", b, check=False)
    print(f"cleanup: {total / 2**30:.1f} GB of files {'removed' if a.yes else 'to remove'}")


if __name__ == "__main__":
    sys.exit(main())
