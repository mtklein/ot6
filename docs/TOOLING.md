# OT6 Tooling

Everything below is working on this machine (macOS arm64).

## The build

The whole game builds from source via the **everything8215/ff6
disassembly** (GPL-3.0), vendored at `ff6/` (upstream 1ea47b5). The
unmodified tree reproduces retail FF3us 1.0 byte-for-byte (CRC32 A27F1C7A),
including retail's incorrect internal SNES checksum. OT6 code lives in the
ordered `ff6/src/battle/ot6_*.asm` modules (emitted by `ot6.asm` into
expanded bank $F0) plus minimal jsl shims in vanilla banks.

`python3 configure.py` writes `build.ninja`; `ninja` builds and tests
everything (qualification), and `ninja release` goes on to the release
preflights and the zip (the patch, the notes and the saves). Any narrower need is a
real output path (`ninja ff6/rom/ff6-en.sfc`,
`ninja build/results/suite/battle_break.ok`). The graph regenerates itself
when `configure.py`, the savestate graph, `VERSION`, or any globbed
directory changes.  A build leaves those directories and its own inputs as
it found them, so `ninja -n` after a green `ninja` has nothing to do, on a
fresh clone too (#426): `configure.py` creates beforehand what the build
would add to a globbed directory (each missing output there, dated 1970 so
its edge still runs, and a `__pycache__` beside any Python), and the
dlg1/dlg2 edge restores the mtime of the json it rewrites when the bytes
come back unchanged.

To run a gate in the background, `sh tools/gate.sh -k 0 [target...]`
passes its arguments to ninja, exits with ninja's status and ends with
the FAILED edges (the log in `build/gate.log`, which opens with the commit
and closes with `rc=`, #424). A wrapper like
`(ninja ...; echo $?)` exits with echo's 0, and a red gate has been read
green that way.

Don't edit `tools/tests/run.sh` or any other shell script while a `ninja`
or `run.sh` is executing it: bash reads scripts incrementally, and the
running instances resume at shifted offsets and fail.

`build/states` is the graph's. A run publishes a state there only from
the generate edge that names it (`OT6_EXPECT_ARTIFACT`); a lab, a hand
run, a suite or an instrument publishes none and says so (`publish: no
graph edge named this run's states`), so a lab script cannot overwrite
its tree's captures (#536, `run.sh --publish-selftest`). To keep a hand
run's states, give it a directory of its own: `OT6_ARTIFACT_DIR=build/lab/x`.
Screenshots still land in `build/states/shots`; `OT6_NO_PUBLISH=1`
publishes nothing at all. Every graph rule that can start an emulator
unsets the lab levers and measuring policies (`OT6_LEVERS`, `OT6_POLICY`,
`OT6_POLICY_FORMS`) first, the generic `sh` rule included
(`build/checks/lever_fence.ok`, #548).

Most checks are narrow: `ninja build/checks/<name>.ok` builds what that
check reads. The checks that read the line's saves or logs (`check_states`,
`audit_equipment`, `audit_party_hp`, `audit_supplies`, `audit_chests`, and
at a release `checkpoint_drift` and `play_current`) depend on every
state's stamp, so asking for one alone plays the whole line first
(`instruments` and `check_mog_gear` need only the states they boot). `break_coverage_ratchet` is not one of them: its
verdict is ROM data, so it runs `audit_break_coverage.py --gate` and reads
no log; the tuning claim is `python3 tools/audit_break_coverage.py` after
the line has played.

### Qualifying from a fresh clone

`sh tools/gate.sh` runs ninja and nothing else, so a fresh clone needs three
things first or the gate goes red at once: `python3 configure.py` (it writes
`build.ninja`; ninja has nothing to run without it), the base ROM
`Final Fantasy III (USA).sfc` (SHA-1 in the README) at the repository root,
and `tools/bin/flips` (the Flips bullet under Installed pieces; the release
patch needs it). A clone also has none of the generated savestates, so its
first gate replays the whole line; a worktree takes them from a sibling with
`sh tools/worktree-setup.sh`.

### One play from power-on, and cuts

A `.mss` belongs to one ROM, so after a ROM change every generated state
regenerates, each from the one before it. The graph plays the game once,
from power-on to the end (`wor_kefka`, which plays Kefka's battle and the
ending to "The End" and saves that savestate, the line's last state; no
save point follows it), with no second copy of any state (#363). Where the play saves -- at a save point, or on the world map,
where the game lets you save anywhere -- the graph has a cut: an entry in
`tools/tests/savestate_graph.py` with both `prev=` and `checkpoint=`, `prev=`
naming the state whose play ends where the save begins. The leg before it
ends by saving there through the real Save UI and asserting the
checkpoint's contract as its exit (`H.saveAtCheckpoint`,
`lib/ot6_contract.lua`); run.sh captures that battery (`OT6_CAPTURE_SRM`)
and the edge seals it into `build/checkpoints/<key>/` against the tracked
manifest's authored fields (its `saved` above all). The leg after it
Continues that capture and asserts the same contract as its entry
(`H.bootCheckpoint`). The suites in `configure.py`'s `TEST_ENV` that
Continue a save Continue the capture too.

Two variants. In the Vector arc the save is made by a separate,
capture-only script booted from `prev`'s savestate rather than by `prev`'s
own run: `cutter=` names it (`gen_post_opera_checkpoint` from blackjack,
`gen_mrf_save_room_checkpoint`, `gen_n024_save_checkpoint`,
`gen_minecart_platform_checkpoint`, `gen_terra_returned_checkpoint` from
n128_won); its capture edge publishes no state and writes
`build/checkpoints/<key>.record` (the ROM, its own sig, the payload, the
stamp of what it booted). And `saves=` marks a run that ends by saving a
checkpoint no cut boots: `crescent-landing-v1` (thamasa_night boots the
savestate), and a new frontier's save until a leg boots it.

So the play is one serial line of runs, and it is the build's critical
path: after a ROM change, an emulator pin change or a `tools/tests/replay.txt`
bump, `ninja` replays it once, from power-on, with the suites, the branches
and the checks running beside it. Everything else that runs an emulator is
in the `side` pool, one short of the machine's emulator slots (below), so
side work in this build cannot take the slot the line's next run needs (run
plain `ninja`, whose default `-j` is cores + 2). That holds only within one
build: the slots are machine-wide, so another tree's build, a lab, or this
build's own emulator-running checks outside the pool (checkpoint_negatives,
retry_negative, instruments) can still hold one; and the pool's depth is
read from `~/.config/ot6/emulator-slots` (else the CPU count) when
`configure.py` runs, so a change to that file re-configures. A
generator edit replays that leg and every run its new bytes reach; a
library edit (`tools/tests/lib/*.lua`) replays nothing and re-runs the
suites (provenance drift, docs/TESTING.md). `ninja chain` is an alias for
the line alone (its last state).

`ninja quick` is the fast lever for a branch that changed the ROM and wants
its late suites' answers early: it runs every suite with each cut leg
booted from its **tracked** checkpoint (`quick_<state>` copies), so the legs
between cuts run at once instead of waiting for the line. A tracked
checkpoint is a save an older build's play made, so a quick result is
never qualification, merge or release evidence (docs/TESTING.md);
nothing in `ninja` or `ninja release` depends on it.

The tracked checkpoints in `tools/tests/checkpoints/` are the committed
copies of the captures: nothing in the graph boots them. They let a hand
run or a lab Continue a save without building the line, `ninja quick`
boots them, and the release's drift gate compares them with today's
captures. Every tracked checkpoint is captured by a run on the graph; the
rest would be named in the graph's `NOT_GATED` with the reason (today
none). Qualification's `checkpoint_coverage` check
(`savestate_ninja.py --coverage`) refuses any other tracked checkpoint, and
a suite that Continues a save no run makes.

A tracked checkpoint drifts from today's play as the route changes above
it. At each capture the edge prints the drift
(`tools/tests/lib/checkpoint_drift.py`), explained in play terms: every
character's level, experience, HP/MP and gear, gil and the bag, story
switches, encounter counters, spells and skills, the OT6 codex, and any
other differing byte by address. `ninja release` fails while any tracked
checkpoint's battery differs from its capture byte for byte (play time and
checksums aside; the play is deterministic), or while a capture is not
today's: made on another ROM, by another generator or emulator pin, or
from a boot that has since moved (a library edit alone does not stale
one). Re-cut at every release, and during a cycle whenever the report
shows a material change:

    ninja
    python3 tools/tests/lib/checkpoint_drift.py --recut <key>...

`--recut` copies the sealed capture over the tracked checkpoint. Since
nothing in the graph boots a tracked checkpoint, a re-cut replays no state
and re-runs no suite that boots one: commit it and run `ninja release`
again. What it does re-run is everything that reads the tracked files: the
`checkpoint_authored` edge of each re-cut key (restat: nothing behind it
moves), checkpoint_saves, checkpoint_negatives (an emulator check),
checkpoint_coverage, the audits that read the tracked bytes, the drift
gate and the release edges (on the Air, 486 s with the drift gate's old
cost, build/attempts/wt/v026-graph/romchange/after-2.ninja_log). The contracts stay light: a suite that needs a
level or an item asserts its own precondition.

### Landing a play-changing branch

A change to a generator, the ROM or anything else the play reaches lands
with a scoped replay and a re-cut of exactly the tracked checkpoints that
moved (#480), not at the next release. Find the scope from the earliest
leg the change can reach:

    python3 tools/tests/lib/downstream.py <leg>        # wor_tower or gen_wor_tower

`downstream.py` reads the graph (`savestate_graph.py`) and `configure.py`'s
suites and prints the states downstream of the leg along the `prev=` chain
(through `checkpoint=` boots), the tracked keys those runs cut, the suites
and instruments that boot any of them, and a ready-to-paste `--recut`
line. A branch leg nothing boots (`wor_thamasa_plain`) prints no keys:
there is nothing to re-cut. Then:

1. `ninja`, which replays what the change reaches (the line, from the
   earliest changed leg). A library edit replays nothing by itself
   (provenance drift, docs/TESTING.md), so a library change that alters
   play first adds a dated line to `tools/tests/replay.txt`, and `ninja`
   replays the whole line under it;
2. `checkpoint_drift.py` on the listed keys, and quote its lines in the
   landing's evidence before the re-cut ("N byte(s) differ" with the
   explanation);
3. `checkpoint_drift.py --recut` the keys that drifted, and quote the
   lines again after ("none");
4. commit the re-cut with the change, or right after it, and push.

Re-cut only the drifted keys; a key whose drift line says "none" is
already today's play. Labs and sweeps run in the meantime boot the graph's
captures in `build/checkpoints/`, not the tracked saves (docs/TESTING.md).
Push your own branch; never force-push. A rebase of a published branch
goes up under a new branch name.

The release zip ships the tracked checkpoints as player saves: `saves/NN -
Title.srm`, one per non-negative checkpoint, numbered in the graph's story
order and named by `TITLES` in `tools/release_saves.py`, plus
`saves/README.txt`. A new checkpoint needs a title there, or the staging
edge fails. Every save holds slot 3 (the slot the harness saves to) with
slots 1 and 2 empty; they ship unchanged, and the README says to load slot
3. `build/checks/release_saves.ok` (part of `ninja release`) checks that the
zip holds every one, 32768 bytes, with the tracked SHA-256, slot 3's
checksum valid by the ROM's own rule, and nothing else under `saves/`.
`python3 tools/release_saves.py list` prints the names.

Once a release is published, its saves join the golden set
(`tools/tests/golden-saves/`, docs/design/save-layout.md "Golden saves"),
which qualification Continues on every later ROM (`ninja golden`, one
`build/results/golden/*.ok` per save):

    gh release download vX.Y -p '*.zip' -D /tmp/ot6-vX.Y
    python3 tools/golden_saves.py add vX.Y /tmp/ot6-vX.Y/ot6-vX.Y.zip \
        kolts-summit-v1 esper-mtn-save-v1 wor-cyan-v1 wor-kt-plates-v1
    python3 configure.py && ninja golden

Commit the new `golden-saves/vX.Y/` and `MANIFEST.json` on main with the
version bump. A golden save that stops loading is a broken promise
(save-layout.md "Compatibility policy"), not a fixture to re-cut.

## The instruction booklet

`python3 tools/manual/build.py` builds the player's manual, a half-letter
booklet in the style of a 1994 cartridge booklet (#391), to
`build/manual/ot6-manual.pdf` and copies it to the tracked
`docs/manual/ot6-manual.pdf`, which README and docs/PLAYING.md link. With
`--booklet` it also writes `docs/manual/ot6-manual-booklet.pdf`, the
printer's version: two pages to a landscape letter sheet in saddle-stitch
order, printed duplex (flip on the short edge), folded and stapled. Once that
file is tracked, every build rewrites it. `--version X.Y` sets the version the
cover prints (default: `VERSION`). `--png 1,9,16` also renders those pages to
`build/manual/pages/`.

Its text is `tools/manual/manual.html` (one `<section class="page">` per
printed page) and `manual.css`; the Esper appendix is read from
docs/PLAYING.md at build time. Every gameplay fact in it comes from
PLAYING.md or the source, and each area tip carries its source in an HTML
comment beside it. The build fails if a page runs off the bottom, if any text
crosses the edge of the box that clips it (`checks.js`), or if the page count
is not a multiple of four; `OT6_MANUAL_DRAFT=1` reports these and builds
anyway, without touching docs/manual.

**The tracked PDF is rebuilt and committed** whenever the manual's sources
(`tools/manual/`) or docs/PLAYING.md change, and at each release with
`--version X.Y`. `docs/manual/ot6-manual.stamp` records a hash of those inputs
and of the PDFs; `python3 tools/manual/build.py --check` compares it with the
tree, needs no browser, and is part of qualification
(`build/checks/manual_pdf.ok`). It goes red when an input changed without a
rebuild, or when a tracked PDF is not the file the stamp records. The version
is recorded but not checked, so main's version bump after a release leaves
the release's booklet standing.

Building needs Pillow and a headless Chromium: `$OT6_CHROME`, a `chromium` or
`google-chrome` on PATH, Chrome in /Applications, or Playwright's cache
(`python3 -m pip install playwright && python3 -m playwright install
chromium-headless-shell`, which is what the mbp has). The fonts are vendored
under `tools/manual/fonts/` with their OFL licences; nothing is fetched at
build time.

The illustrations are emulator screenshots in `tools/manual/img/`, kept at
256x224 (portraits cropped from the main menu) and scaled up with
nearest-neighbour by the build. `python3 tools/manual/shots.py [-j N]
[areas | <suite> | boss_shots | battle_shots | portrait_shots ...]` retakes
them from the graph's own captures with `OT6_NO_PUBLISH=1`: the menu and
battle shots from the suites that take them (run unmodified), the cover,
Celes's and Mog's frames and the portraits from the manual's own scripts in
`tools/manual/*.lua`, the area shots by loading each area's state. Take the
placement claim first, and retake them when the screens they show change;
then rebuild and commit.

**At a release**, on the release commit, after `ninja release`:

    python3 tools/manual/build.py --version X.Y --booklet
    cp docs/manual/ot6-manual.pdf build/release/ot6-vX.Y-manual.pdf

Commit docs/manual/ with the release, and attach `ot6-vX.Y-manual.pdf` to the
GitHub release with the zip and the APK (`gh release create ...
build/release/ot6-vX.Y-manual.pdf`, or `gh release upload vX.Y` afterwards).

## Installed pieces

Homebrew pieces are in the root `Brewfile`; `brew bundle` installs them.
The non-brew pieces need the manual steps at each bullet.

- **cc65** (ca65/ld65) — via Homebrew; the sole production compiler/linker
  path. Any `python3` ≥3.9 works; the asset encoders additionally need
  `python3 -m pip install numpy`.
- **ninja** — via Homebrew.
- **ffmpeg** — via Homebrew; used only by the playthrough recorder
  (`tools/stream/`).
- **Flips CLI** — binary at `tools/bin/flips` (git-ignored). Rebuild:
  clone github.com/Alcaro/Flips, `make CFLAGS=-O2`, copy `flips` in.
- **Mesen** — `tools/Mesen.app` is OT6's build of MesenCE 2.2.1 (OT6's
  Mesen, below) on both Macs; a stock 2.2.1 build is kept at
  `~/mesen-reference/Mesen.app` for build.sh's smoke test, and the 2.1.1
  builds run until 2026-10-01 at `~/mesen-patched/2.1.1-*` (the official
  2.1.1 release at `~/mesen-official/Mesen.app`).
  Debugger has breakpoints/memory watch/trace and ca65 symbol integration;
  the build emits `ff6/rom/ff6-en.dbg` for source-level debugging.
- **sdl2** — via Homebrew; a hard Mesen runtime dependency.
  MesenCore.dylib's only non-system link is
  `/opt/homebrew/opt/sdl2/lib/libSDL2-2.0.0.dylib` (OT6's build's:
  `/opt/homebrew/opt/sdl2-compat/lib/...`, the same keg today), the .app
  bundles no SDL, and the core dylib only exists once the .NET host extracts
  it to `~/Library/Application Support/Mesen2/` — a machine without sdl2
  dies on first launch as DllNotFoundException → Abort trap 6.
- **dotnet@8** — via Homebrew (keg-only); only for building OT6's Mesen
  (`tools/mesen/build.sh` finds it), not for running it.
- **openjdk@21** and **android-commandlinetools** — via Homebrew; only
  for the Android patcher APK (below), which only `ninja release` builds.

## Android patcher

`android/` is OT6 Patcher, a small Android app (plain Java, no libraries)
shipped as `ot6-vX.Y.apk` on each GitHub release so Obtainium can keep a
handheld current. It carries the release's .bps. Setup is one step: the
player grants the folder holding their ROM, and the app finds the ROM there
by size and CRC32 (`RomScan.java`; a 512-byte copier header is stripped),
applies the patch, checks the target CRC32 and writes `OT6.sfc` beside it.
Picking the ROM file is the fallback. After every update a
`MY_PACKAGE_REPLACED` receiver does it again, silently: the remembered ROM
if it still matches, else a fresh scan. That broadcast can't be relied on:
Android does not deliver it to an app that has been force-stopped, put to
sleep by battery management, or hibernated as unused (a v0.49 → v0.58
update three weeks after the last use, 2026-12, recorded no write at all).
So opening the app writes OT6.sfc too, once per opening, when it isn't
known to be this version (no write recorded, another version's, or a
failed one) and the folder is still granted: the same background write as
"Write OT6.sfc again", re-checked under the write lock so a receiver that
just finished isn't repeated (`Freshness.java`, `MainActivity.writeOnOpen`).
A failure is shown with the button and not retried until the next opening;
with no folder, or access lost, nothing happens by itself. Every way a
write can end, an Error included, is recorded as its result. Results go to
the app's settings and logcat (tag `OT6Patcher`), never a notification; the
app asks for no permissions. Installs set up by the first v0.23 build (a picked ROM plus an
output folder) keep working unchanged.

Built with the plain SDK tools by `tools/android/build_apk.sh` (aapt2,
javac, d8, zipalign, apksigner; no Gradle). The pieces, as installed on
this Mac (the release machine) on 2026-10-02:

```sh
brew bundle    # openjdk@21 (21.0.12.1), cask android-commandlinetools
JAVA_HOME=/opt/homebrew/opt/openjdk@21 sdkmanager \
  --sdk_root=/opt/homebrew/share/android-commandlinetools \
  "build-tools;35.0.1" "platforms;android-35"
```

Every release machine carries the same pieces, so any of them can cut a
release. On px13 (Linux, 2026-10-04): `apt-get install openjdk-21-jdk-headless`,
the command-line tools unpacked to `~/android-sdk/cmdline-tools/latest`, and
the same `sdkmanager --sdk_root=$HOME/android-sdk "build-tools;35.0.1"
"platforms;android-35"`; the keystore at `~/.config/ot6/android-release.jks`
and its password in `~/.config/ot6/android-release.pass` (mode 600), which
`build_apk.sh` reads where there is no Keychain.

`tools/android/env.sh` pins those versions (minSdk 26, targetSdk 35) and
finds them through `JAVA_HOME` and `ANDROID_HOME` when set; a missing
piece stops the build with the line above. The ninja edges:

- `build/checks/android_bps.ok` runs the app's BPS code
  (`android/src/.../Bps.java`) on the JVM: the patch must rebuild
  `build/ot6.sfc` from the base ROM byte for byte, and a corrupted patch,
  a wrong ROM and a short ROM must be refused (`android/test/BpsTest.java`).
  It also runs the folder scan: the ROM found by CRC32 among other files,
  a copier-headered copy matched, OT6.sfc never a candidate, wrong-size
  files never read, and nothing chosen when nothing matches. And the
  write-on-open decision (`Freshness.java`): stale means no write, another
  version's, or a failed one; it writes only with the folder granted, at
  most once per opening, never while other work runs.
  It needs a JDK only, and no qualification.
- `build/release/ot6-vX.Y.apk` carries `build/android/ot6.bps`, made by the
  release patch's own flips command from the same two ROMs, so it builds
  without qualification. versionName is VERSION exactly, with no "v":
  Obtainium reconciles a release tag `v0.24` with an installed `0.24` but
  not the other way round (its `reconcileVersionDifferences` takes the
  installed version as the template). versionCode is
  major×1000000 + minor×10000 + patch×100 + (N for `-rcN`, else 99), so
  0.24-rc1 → 240001 < 0.24 → 240099 < 0.24.1 → 240199; another VERSION
  shape fails only this edge, saying so.
- `build/checks/android_apk.ok` (`tools/android/verify_apk.sh`):
  `apksigner verify --print-certs` must show the certificate pinned in
  `android/release-cert.sha256`, `aapt2 dump badging` the package
  `io.github.mtklein.ot6patcher`, the label "OT6 Patcher", the versionCode,
  versionName, minSdk and targetSdk, no permissions and not debuggable (a
  test build fails), and the APK must carry the patch the host check tested.
- `build/checks/android_apk_release.ok`: that patch is byte for byte the
  qualified release .bps (so this one needs qualification).

`ninja release` builds all of them, so a release needs the JDK, the SDK and
the signing key; bare `ninja` builds none of them. Without qualification,
`ninja build/release/ot6-vX.Y.apk build/checks/android_apk.ok` builds and
checks the APK alone.

**The signing key.** Installed copies accept updates signed with one key
only, forever. It lives outside the repo at
`~/.config/ot6/android-release.jks` (PKCS12, alias `ot6`, certificate
SHA-256 `e27bba94…0a9d49`, the full digest in `android/release-cert.sha256`);
its password is the login Keychain item `ot6-android-release` (account
`ot6`), which the build reads with `security find-generic-password -w`.
Back both up. A missing keystore stops the build rather than making a new
key; `tools/android/new_keystore.sh` made the first one and refuses to
replace it.

**Test builds** install beside a player's copy when built with
`OT6_APK_PACKAGE=io.github.mtklein.ot6patcher.test`: their own settings,
their own update broadcasts, and the label "OT6 Patcher TEST". They are
debuggable, so `adb shell run-as io.github.mtklein.ot6patcher.test cat
shared_prefs/ot6.xml` shows the last result.

Only the ROMs, `build/`, `build.ninja`, `tools/Mesen.app`, and `tools/bin`
are git-ignored. Ripped assets are tracked.

## State of the world: tools/status

`tools/status` prints one line per item and exits 1 if any line is a
problem. `ok` lines are healthy, `--` lines are information, and `!!` lines
are problems. It runs in about a second (`--no-fetch` skips `git fetch`).
An unresolvable host takes about 5 s, because mDNS waits that long. It
reports on the main tree of the checkout it runs from:

- **git**: the main tree's uncommitted work, and local `main` against
  `origin/main` after a fetch. Then every worktree, and every `wt/*` branch
  local or on origin, with its commits ahead of `origin/main`, its tip's
  age, and how many of those commits `git cherry` finds missing from main.
  `finished` (none missing) means it can be deleted. Unpushed commits are
  shown too.
- **release**: `VERSION`, the newest `v*` tag, GitHub's latest release and
  its `ot6-vX.Y.zip`/`.apk`, and README's "vX.Y is the current release". A
  `release/*` branch with patches main lacks is shown as well.
- **github**: `gh auth status`, and a `git push --dry-run` of `origin/main`
  onto itself. The dry run authenticates through git's credential helper
  (`gh auth git-credential` for github.com) and writes nothing.
- **issues**: the open issues in the lowest open `vX.Y` milestone.
- **live**: whether live.py answers, which machines it watches, and which
  of them are down.
- **machines**: each host in `tools/machines.txt`, checked over one ssh
  connection each, all in parallel. It shows reachability, AC power
  (`tools/tests/lib/power_source.py`), `~/.config/ot6/emulator-slots`, the
  load, the emulators running, and a pending reboot
  (`/var/run/reboot-required.pkgs`). The probe carries its own code, so the
  far checkout's version does not matter. A machine marked `excluded:` in
  `tools/machines.txt` is shown as excluded and never counts as a problem.
  `--machine HOST` (repeatable) checks other hosts instead.

live.py shows the same problems in a red banner at the top of every page
(`health.json`). Each machine's snapshot carries `local_facts()`, read every
30 s, and the viewer judges it with `judge_machine()`. The viewer also runs
the GitHub and release checks every 10 minutes. A peer whose checkout lacks
`tools/status` sends no facts, so it is judged only on whether it is up and
on its power.

Above the machine lines, the grid page shows the work in flight and the
week's quota, both re-read every 5 minutes by the viewer (never per page
load):

- **Active work**: open issues labelled `active`, grouped under their
  milestones, each linked to GitHub (`gh api`). `live.py --active 428 431`
  labels issues and `--inactive 428` clears the label.
- **Weekly quota**: the account's weekly all-models usage and its reset time,
  from `claude -p /usage --output-format stream-json --verbose`. That is
  Claude Code's own `/usage`, a local command: no model turn, no tokens; its
  `usage_report.rate_limits.limits` entry `weekly_all` carries `percent` and
  `resets_at`. A reading older than 15 minutes shows its age.

## The machine-wide emulator limit

Every `tools/tests/run.sh` takes one of its machine's emulator slots before
its emulator starts and keeps it until the run ends (`tools/tests/lib/emu_slot.py`,
a kernel flock per slot under `~/.cache/ot6/emu-slots/`, dropped when the
holder dies). The slot count is the machine's own, the first integer in
`~/.config/ot6/emulator-slots` (CPU count when absent): mbp 12, the Air 8,
px13 24, mini 8 (2026-10-06). A batch larger than that queues inside run.sh and logs
`[emu-slot] waited Ns for slot k of N`; the wait comes before the load grace
and the wall-clock cap start, so queueing never fails a run. Placement
(`live.py --place`) still says where work should go; the slots are the hard
ceiling on any one machine, whatever a caller launches.
`python3 tools/tests/lib/emu_slot.py --status` prints held and total;
`--selftest` checks the limit on a private pool.

**The line runs on the fast cores.** px13's cores are not alike: four Zen 5
cores (CPUs 0-3 and their SMT siblings 12-15, 5.16 GHz) and eight Zen 5c
(4-11, 16-23, 3.29 GHz), and its kernel doesn't steer work to the fast
ones (amd_pstate's preferred-core ranking is off). The same leg played
1.3-1.4x slower on a Zen 5c core (#396). A qualification's wall time is
its line's (v0.42: the 117 line runs were 12,787 s of 13,060), so run.sh
confines a run of the line (`lib/line_cpus.py`: the generators on the
prev= chain from power-on and the cutters booted from them, by
`OT6_WORKER`) to the CPUs the machine lists in `~/.config/ot6/line-cpus`
(px13: `0-3,12-15`), with `taskset`, until the machine already has one
confined emulator per fast core (several trees replaying at once); a
further line run then goes unconfined. Everything else runs anywhere. A
machine without the file (the Macs) confines nothing. Where a run is
placed never changes what it plays: confined and unconfined runs made
byte-identical savestates.

New work requires a fresh observation that the host is on AC power.
`live.py --place` excludes battery-powered machines and reports the reason
in its output and worker grid; unknown or stale power observations also
exclude a host. macOS uses `pmset`'s current power source, Linux the system
power supplies' `online` flags (not charge percentage or battery status;
peripheral batteries are ignored). Peer checkouts must have the observation
helper to advertise available room. Claims expire normally and do not
promise a machine will remain plugged in.

The slot admission gate rechecks power while waiting and just after taking
its slot. A queued run waits without consuming its execution timeout until
AC returns; an already admitted run continues if the machine is unplugged.
This protects new launches even after an older placement claim or when a
batch bypasses placement. No power settings are changed. Run
`python3 tools/stream/power_scheduling_selftest.py` for synthetic AC/battery,
stale observation, claim, and queued admission checks without emulators.

## The run's heartbeat

`tools/tests/run.sh` bounds a run by progress, not by a wall clock. The lib's
runner prints `[ot6hb] <frame> - <n> <progress frame> <what>` at frame 20,
every 1024 frames, and when progress was made (at most one such line per 128
frames). `n` counts **progress**; run.sh polls the log's tail every 5 s and
kills the run when `n` has not changed for `OT6_HEARTBEAT` seconds (default
120). Frames advancing is not progress (owner, 2026-10-19): a game parked in
the field menu ticks and animates forever.

What counts, through the one hook `H.progress(why)` in `lib/ot6.lua`:

- a top-level step of `H.run`'s list completing; `waitUntil`, `waitUntilSoft`
  or `driveUntil` reaching its goal (not `waitFrames`, and not a step inside
  a looping `driveUntil`);
- a battle action resolving (an ExecCmd entry): a boss fight spends thousands
  of frames on turns that change no HP;
- the game state moving, sampled every 128 frames: the map, the party's
  position, gil, the bag, the roster's stats and gear, the story's switches
  and NPC bits, and every battler's HP and MP.

Per-step budgets, no-progress watchdogs and `maxFrames` stay the script's
own defence against in-game stalls; this is what ends a run that is hung or
idling in a way they do not catch.

A kill is reported as a stall, distinct from the backstop:

    [ot6] KILLED BY A STALL: no verdict, and the run stopped making progress:
    the last milestone (hp) was at frame 1120, 31s before the kill; the newest
    heartbeat was at frame 19456 (window 30s, OT6_HEARTBEAT); ...

The retry policy is unchanged: a stall or backstop kill is retried
`OT6_TIMEOUT_RETRIES` times (default 1). The watch arms at the first
heartbeat, so a script that never runs the lib's runner is bounded by the
backstop alone. The last-resort backstop is `OT6_HARD_CAP` (default 21600 s,
also Mesen's `--timeout`; reported as `KILLED BY THE TIMEOUT`). `OT6_TIMEOUT`,
the old per-run cap, is accepted and ignored: configure.py's `TEST_ENV` and
savestate_ninja.py's `timeout=` still pass it, and can drop it at leisure.

**The window.** `tools/hb_gaps.py` follows one run and records the wall time
between changes of `n`. On px13 (24 threads, nothing else of ours running; the
runs below are the evidence, `build/attempts/wt/v031-heartbeat/`):

| run (px13, 4 of our emulators, load average 2-4) | frames | wall | longest gap between milestones |
|---|---|---|---|
| gen_wor_relm | 299,201 | 656 s | 5 s (HP and steps only), 4 s with actions counted |
| gen_wor_tower (MagiMaster) | 366,063 | 807 s | 40 s with HP and steps only (18,000 frames of shielded turns, frame 265,824); 3 s with battle actions counted |
| same two, 106 frames/s (each on a quarter of one thread: 2 emulators and 2 spinners pinned there) | 366,063; 299,201 | 3113 s; 3327 s | tower 20 s (frame 35,712, a roster change), relm 10 s (frame 193,728) |
| battle_shadowstays (by hand, no cap) | 127,459 | 301 s | 2 s |

A loaded machine emulates about 80-100 frames/s (savestate_ninja.py's
CUTTER_TIMEOUT comment), unloaded about 500, so the loaded figures are the
ones to size from: the longest gap was 20 s, and 120 s is six times that. The
retired caps could not have passed the relm run (3327 s against a 600 s default).

## Uninitialised memory: the power-on fill

The harness powers on with every RAM zeroed (`pin_test_saves.py`), so the
line can never see the game read memory it never wrote; v0.45's junk
Rage and Lore loadouts on an all-ones console were that class. The line is
deterministic, so replaying it with the RAMs filled with something else at
power-on must change nothing a player or a save can see; anything that does
change is a read of unwritten memory.

**The fill.** `OT6_POWERON_FILL=ones|alt|rand:<seed>` (optionally
`@wram,sram,vram,oam,cgram,spc,dsp`; the default is `wram,sram`) makes
compose.py put `tools/tests/lib/poweron_fill.lua` at the very top of the
composed script. Its main chunk runs while the CPU is held before its first
instruction (TestRunner pauses, loads the ROM, breaks the CPU, loads the
script, then resumes), and every fill run's log proves it: `[fill] ...
cpuCycles=0 pc=00FF00 (reset vector $FF00); readback wram ok, ...` and
`[fill] first instruction at $FF00: ... wram[$0000]=FF`. With every RAM
filled `ones`, gen_whelk_poweron's emulated machine at whelk_entry is byte
for byte the one Mesen's own `RamPowerOnState=AllOnes` makes, except the
APU's: the SPC700 has run about nine cycles of its boot ROM by the time
the script loads, so its RAM and the S-DSP registers are filled a few
cycles late (the play is still identical;
`build/attempts/wt/v046-fills/xcheck/`). A battery handed to the run
(`OT6_SRAM_CHECKPOINT`) is not filled: its never-written ranges already hold
the fill of the run that saved it. `rand` is a hash of the seed, the RAM and
the offset, so `tools/fill_diff.py` knows what every byte held at power-on.

**The fence.** A fill run's states are not the line's. compose.py honours
`OT6_POWERON_FILL` only in a fill tree, a clone whose `build/FILL_TREE`
names the mode (`tools/fill_line.py setup`), and there refuses any run that
does not declare it; in any other tree a declared fill is an error, and a
plain run composes byte for byte as before (all 465 scripts in
`tools/tests`, `build/attempts/wt/v046-fills/identity/`). A clone is not a
worktree, so `worktree-setup.sh` never seeds from it. `zero` marks a
reference tree that fills nothing; `lab` a tree where each run declares its
own mode, and a lab mode may fill only some offsets (`ones@wram:1D54+E900-EEFF`)
or all but some (`ones@wram~1F6E`) to bisect a divergence.

**Waivers.** `tools/uninit_waivers.txt`: a `fill` line names offsets a
whole-RAM fill leaves zero, a read already understood (each with its
instruction, its effect, the proposed fix and the evidence), so the
comparison can go on past it; a `read` line is an instruction, and an
`unread` line a range of offsets, whose reads `rbw_report.py` counts but
does not list. The file has two sections: TO FIX (reads that move the
play, and OT6 reads that belong cleared at their init; each goes when the
ROM fixes it) and NO PLAY EFFECT (reads shown not to move the play), so the
detector lists only what is new.

The harness itself must not read the game's state before the game has set
it: on a zeroed console such a read looks like "nothing there", under a
fill it looks like a map, a party or a battle. The tile trace waits for the
game to write the map id, `battleLoadStarted`/`battleActive` for the game to
write the battle's HP table, monster bits and brightness (a state load
counts as written), `partiesLine` names the world map rather than stale
field objects, and nothing is logged from a generator's file scope at frame
0.

**Commands.**

    python3 tools/fill_line.py setup ~/work/ot6-fills/ones --mode ones
    python3 tools/fill_line.py run ~/work/ot6-fills/ones      # the line, serial
    python3 tools/fill_line.py legs ~/work/ot6-fills/ones --ref . --jobs 12
    python3 tools/fill_diff.py . ~/work/ot6-fills/ones        # the comparison
    python3 tools/fill_diff.py --logs REF.log FILL.log...     # runs' logs only
    OT6_RBW=1 OT6_NO_PUBLISH=1 tools/tests/run.sh tools/tests/gen_kolts.lua X.log   # in a lab tree
    python3 tools/rbw_report.py X.log

`run` replays the line from power-on (detach it: `setsid nohup
systemd-inhibit --what=idle --who=ot6 --why=fills ... &`), logs to
`build/fill-run.log` and writes `build/FILL_DONE`. `legs` plays each run
that powers on (the head and every cut leg) alone, Continuing the
reference's capture under the fill, in parallel, and compares its log with
the reference's: a fill reaches the game only at a power-on, so this finds
every power-on's divergence in one wave; the serial run adds what the fill
leaves in the saves. `fill_diff.py` compares every state and capture of two
trees: where the play first parts (the first differing `[ot6]` line; the
harness's own `[tiles]` readings are counted apart), and every differing
byte of WRAM and the battery, split into unwritten (zero in the reference,
the fill pattern in the fill run: no code wrote it), checksum, and computed
from unwritten bytes. The battery is compared outside save-layout.md's
`never` rows and the pages of slots the reference never saved, read from the
doc's table. The instrument `OT6_RBW=1` (`lib/read_before_write.lua`) keeps a
written-since-power-on bit per WRAM and battery byte and logs each
instruction that reads an unwritten one; `rbw_report.py` names its source
line from the ROM's debug file. It costs about 3-5x a plain run and means
what it says only from a power-on (a head or a cut leg).

`ninja` runs `fill_selftest` (the fence, the comparison and the report,
without an emulator); the fill runs themselves are on demand.

**Cost and cadence** (px13, 2026-11-15, `build/attempts/wt/v046-fills/`):
the `legs` wave played 90 power-on legs in about 22 minutes at 12 at a
time, 12,294 emulator-seconds; the serial `run` replayed the whole line, 154
states, in 8,376 s on one emulator, about what a qualification's replay of
the line costs. Worth running: the `legs` wave under `ones` at each release
and whenever a change touches power-on, New Game, a save, a load, or battle
or field initialisation; the serial line once a milestone, or when the wave
finds something, since only it shows what a fill leaves in the saves. A
divergence the wave finds is bisected with lab-tree runs of that one leg
(`ones@wram:<half>`), confirmed with `OT6_RBW=1`, and then fixed in the ROM
or waived with its evidence.

`ones` alone misses a read whose effect is a comparison of two unwritten
words: all ones makes them equal, as zero does. OT6_WALLETSIG/SIGP was that
(the ones wave played the same; under `rand:1@wram,sram,vram,oam,cgram`
seven legs parted, each by a tick in its first battle;
`build/attempts/wt/v046-fills-3/`), so the release wave is
`rand:<seed>@wram,sram,vram,oam,cgram`, and a new seed now and then; the
`ones` line stays the milestone run. The rand wave on px13 (2026-11-15,
12 at a time): 90 legs in 26 minutes, 13,702 emulator-seconds. A WRAM
halving of one leg (eight ranges at a time, then eight inside the guilty
eighth, then the waived offsets one by one) took three rounds, each one leg's time on
eight emulators (gen_narshe_mission: 224 s in the wave).

## A longer NMI

`python3 tools/slow_nmi.py run OUT -j 6 0 12 j30:1 e12` runs every suite on the
ROM as built and on copies whose battle NMI is longer: 12 scanlines more, a
random 0 to 30 a frame, 12 more in its first half. It is there to find a suite
that reads before the game has written, before a release's replay does (v0.59:
two, b6665eee4). One kind of delay is not enough: each of the faults it found
was red on some and green on others. `tally OUT` lists what was not green; a
test name after `--` runs that one. Use it on new suites, and on all of them
when the battle NMI grows.

A red is a suspect. These measure the NMI's own time and are right to notice:
battle_framerate, battle_weakcells (RULE pace), battle_trueknight (the frame
budget), battle_effectlines (frame-for-frame twins). The other red suites, and
why, are in build/attempts/wt/v060-tests/HANDOVER.md (2026-12-11).

Three margins it measured, all on v0.60's first ROM:

- **The menu** turns its windows' HDMA on as its main loop wakes from the NMI.
  The latest it does so is the Equip pages' ($35, $36, $55-$57), 0.6 of a
  scanline before the frame starts; Config's is 1.2, the spell list's 1.4. That
  is FF6's own margin: the unmodified ROM measures the same on every page but
  Config, where it has 1.6 (build/attempts/review-v060-tests/config/menuw.txt).
  A menu NMI longer than the margin breaks the page's picture.
- **The harness's walking on a field map** stopped on some tiles at 4 to 8
  lines more in the field's NMI, up to v0.61: `H.hasControl` sampled the
  movement type and the event interpreter as the frame starts, and on a
  save point, whose trigger fires and returns inside one pass, scanline 0
  fell between the two every frame (`navTo: timeout`). Since v0.62 both are
  read as the field's last pass left them, and those suites arrive at w4 and
  w8 (build/attempts/wt/v062-driver/walk/).
- **On the world map** the party's place is on loan to the pad's reading until
  21 lines before the frame starts. `M.lent` reads the kept copy; up to v0.59
  the harness read x = 0 when a frame started inside the loan.

## Mesen facts the harness depends on

- With no config file, Mesen ignores `--testrunner` and launches the GUI
  setup wizard. Its home folder is `~/Library/Application Support/Mesen2/`;
  an existing `settings.json` (even `{}`) skips the wizard.
- A `{}` profile connects no controller, and `emu.setInput(pad, 0)` is
  inert without a SnesController on port 0. `pin_test_saves.py` forces
  `Snes.Port1.Type = SnesController`; if you drive Mesen yourself outside
  the harness, connect a controller first.
- Move the home folder with `CFFIXED_USER_HOME`, not `$HOME`: Mesen
  resolves it via .NET's `SpecialFolder.ApplicationData` →
  `NSSearchPathForDirectoriesInDomains`, which reads the home from the
  password database and ignores `$HOME`. A `settings.json` beside the
  binary (portable mode) overrides both.
- Mesen is ad-hoc signed but not notarized, so the first GUI launch may
  need right-click → Open, and every new bundle path costs a ~5s
  Gatekeeper scan of the 413MB bundle (`xattr -cr` does not suppress it;
  the trigger is the path). The harness keeps one shared test bundle
  machine-wide for this reason.
- Mesen Lua: `emu.createSavestate`/`loadSavestate` must run inside an exec
  memory callback, not event callbacks. `dofile` and file writes are
  gated by the default-off `Debug.ScriptWindow.AllowIoOsAccess`; the
  harness leaves it off, composes scripts flat, and tunnels artifacts as
  base64 over stdout.
- ca65 width state is inherited across `.include`: declare `.a8/.a16/
  .i8/.i16` at the top of every new asm file.

## Linux worker

`px13` (`ssh px13.local`: Ubuntu 26.04, Ryzen AI 9 HX 370 12c/24t, 29 GB)
runs the same scripts. At the same commit as a Mac it built the same ROM
byte for byte, and its generators and suites played the same games: the same
verdicts, frames and screenshots, log lines differing only in byte counts
and state hashes, and savestates whose emulated machine is byte-identical
(build/attempts/wt/linux-px13/). Its `.mss` files are not byte-identical to
the Macs': the machine stream compresses differently, most likely because
miniz (level 1) takes an x86-only deflate path; that hasn't been confirmed
by compressing the same stream both ways. So a state's artifact hash, the stamps that record it,
and the `sha=` in a log line naming a loaded state differ between the two
machines. Each machine generates its own chain. A copied state still plays
the same (battle_banner on a Mac from px13's battle_entry: same verdict and
screenshots, build/attempts/review-linux-px13/xload-summary.txt), and a
coherent copied set (each `.mss` with its stamp) verifies fresh; mixing a
copied parent into a local chain marks its descendants stale and ninja
regenerates them. To compare a state across
the two, inflate its zlib streams (the screen, then the machine) and compare
those.

- **Packages** (apt): `git cc65 ninja-build python3 python3-numpy
  libsdl2-2.0-0 unzip`. No compiler is needed: nothing in the build or the
  harness compiles C (building OT6's Mesen does; see OT6's Mesen). `ninja release` also wants `tools/bin/flips`, built
  on px13 from the Flips source (the Flips bullet above), plus the
  Android pieces under "Android patcher" and `gh`. Every machine can cut a
  release; none is special.
- **Mesen**: OT6's build (OT6's Mesen, below), one self-contained binary
  at `tools/Mesen-linux/Mesen`, built on px13 by `tools/mesen/build.sh`.
  It needs `libsdl2-2.0-0` and nothing else extra to run. The official
  2.1.1 release binary (`Mesen_2.1.1_Linux_x64.zip`, binary sha256
  `ae43f143...3b41`) is kept at `~/mesen-official/Mesen`. Every run log names the binary that ran (`[emulator] <sha256> ...
  core=<sha256>`, the second the MesenCore it unpacked and loaded), and so
  does every generated fixture's stamp (`emulator <sha256>`, a record, not
  a binding).
- **Settings**: `mkdir -p ~/.config/Mesen2 && echo '{}' >
  ~/.config/Mesen2/settings.json`. That is the source profile
  `pin_test_saves.py` copies, as the Mac's `~/Library/Application
  Support/Mesen2/settings.json` is (which is also `{}`); run.sh refuses to run
  without it.
- **Matching processes over ssh**: `ssh host 'pgrep -f PATTERN'` or
  `pkill -f PATTERN` also matches the remote shell running that very
  command, whose command line contains PATTERN, so a wait loop never ends
  and a kill takes down its own ssh. Match by `pgrep -x` and the process's
  cwd (`readlink /proc/PID/cwd`), or by PID.
- **Detached launches**: a job that must outlive the ssh session starts
  detached with its input closed: `setsid nohup <cmd> > log 2>&1 < /dev/null
  &` on Linux. macOS has no `setsid`; there use `nohup <cmd> > log 2>&1 <
  /dev/null &`. Then head the log (`head log`) to confirm the job really
  started; a launch that failed silently looks the same as one still
  working.
- **Seeding**: clone to `~/ot6`, scp `Final Fantasy III (USA).sfc` into it
  from a Mac, `python3 configure.py`, `ninja build/ot6.sfc`. Savestates come
  from running `ninja` there. A worktree seeds from `~/ot6` with
  `tools/worktree-setup.sh`, as on the Macs.

`mini` (`ssh mini.local`: the owner's GPD Win Mini handheld, Ubuntu 26.04,
Ryzen 7 7840U 8c/16t, 22 GB, battery) is set up the same way, with px13's
Mesen builds copied in (same Ubuntu, same arch). Its gaming setup is
switched off (2026-10-06: hhd, handheld-autotune and steamos-manager-hhd
disabled, idle suspend off, power profile `performance`); a closed lid or
the power button still sleeps it.

What differs from macOS:

- Mesen's home is `$XDG_CONFIG_HOME/Mesen2` (else `~/.config/Mesen2`), so
  each worker gets its own `XDG_CONFIG_HOME` where a Mac gets its own
  `CFFIXED_USER_HOME`. The shared copy is `~/.cache/ot6/Mesen-test/`. The
  native libraries are packed inside the binary, and Mesen unpacks them into
  each fresh home itself (about 0.05 s).
- The official build dies as it loads `MesenCore.so` (`std::bad_cast`
  thrown from a static `std::regex` in `Base6502Assembler.cpp`) once .NET's
  ICU has pulled in the system libstdc++: MesenCore links its own GCC 12
  libstdc++ statically and the two collide. `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`
  keeps ICU out and Mesen runs.
- No `caffeinate`: `systemd-inhibit --what=idle --who=ot6 --why=<job>
  <command>` is what an ssh session is allowed without a password (sleep and
  lid-switch locks need interactive polkit auth). A closed lid still
  suspends the machine. live.py's `--peer px13.local` uses the same wrapper.

## OT6's Mesen

The harness runs OT6's build of MesenCE 2.2.1: tag `ot6-2.2.1-7` of OT6's fork,
github.com/mtklein/mesen, which adds eleven small commits to MesenCE's
`2.2.1` tag. `tools/mesen/EMULATOR` pins the commit and
`tools/mesen/build.sh` builds it (README.md there). The script-only change
stops Mesen's debugger keeping the per-access records only its windows
read (the code/data log, access counters, call stack, event log) when
`MESEN_SCRIPT_ONLY=1`; the screenshot change makes `emu.takeScreenshot`
return the frame just finished instead of sometimes the one before; the
third lets the .NET 10 SDK build it; the fifth to eighth (#394) draw only the
frames a script asks for (`emu.setRenderOnDemand`, `emu.requestRender`;
the harness asks for the few it reads; a frame not drawn still evaluates
the lines that set the PPU's palette-lookup address) and make the
debugger's hot paths test inline whether a script callback could run
before calling into it (README.md there, "Render on demand" and "Script
callbacks, paid per use"); the eleventh (#396) advances the master clock a
whole memory access at a time when its 2-clock steps would only count, and
leaves the same machine state (README.md there, "Batched clock stepping":
33 legs from power-on to the end made the same savestates on px13, and on
the Air; about 1.4x as fast on px13, 1.1x on the Air). On px13 and on the Air the first four played six
legs (the full gen_zozo2_arrival, battle_rage, a cold boot, an SRAM
Continue, an in-game save, wipe_reclass) exactly as a stock 2.2.1 build
did: every log line but `[CPU]`/`[emulator]`, every screenshot, every
`.mss` and the captured `.sram` byte for byte
(build/attempts/wt/mesen-fork/px13/eq/, air/eq/). Until 2026-10-01 the same
two code changes ran on Mesen 2.1.1, about 1.4x as fast as the official
binary (build/attempts/wt/mesen-lean/, build/attempts/wt/mesen-mac/); that
build is the fork's tag `ot6-2.1.1-1`. Stock 2.2.1 plays OT6 a few frames
differently from 2.1.1, because of MesenCE's DMA clock-counting fix
1da6c1ad (build/attempts/mesence-eval/).

- `tools/mesen/EMULATOR` is a regeneration input like the ROM: every
  generate, capture and suite edge depends on it (configure.py), so
  changing it replays the game once from power-on and re-runs every test,
  and the captures then make `checkpoint_drift.py` ask for every cut
  checkpoint to be re-cut. Change it in the same commit as a deployment, and deploy on
  every machine (px13, the Air, this Mac) before regenerating anywhere.
  Builds are deployed per pin (`~/mesen-pins/<commit>/`, README.md
  "Deploying"), so a new pin's deployment leaves trees on the old pin
  running. run.sh refuses to run on a machine whose deployed build is not the pinned
  one (it reads the `<repository> <tag> <commit>` record build.sh packs
  into the executable, `tools/mesen/buildinfo.py`; `OT6_MESEN_APP` is
  exempt), logs that commit on the `[emulator]` line (`commit=`), and each
  stamp records it as `pin <commit>`: `compose.py --check-states` reads a
  fixture made under another pin as stale.
- run.sh exports `MESEN_SCRIPT_ONLY=1` for every run except a coverage run
  (OT6_COVERAGE), which needs the code/data log; a stock build ignores
  the variable.
- Code coverage: `OT6_COVERAGE=1` on any run makes it emit
  `<script>.coverage.cdl` at its end, one bit per PRG-ROM byte the CPU
  executed (the code/data log's Code flag), decoded into the run's
  `shots/` (give each run its own `OT6_ARTIFACT_DIR` to keep them apart).
  `python3 tools/tests/lib/coverage_report.py ff6/rom/ff6-en.map <dirs>`
  unions them into the OT6 routines nothing executed. Off, nothing
  changes; `build/checks/coverage_selftest.ok` holds both.
- `OT6_MESEN_APP=<dir or .app> OT6_MESEN_CACHE=<own cache>` runs another
  emulator for one invocation without touching the shared copy.
- Every OT6 build keeps frame pointers (`-fno-omit-frame-pointer
  -mno-omit-leaf-frame-pointer`, owner 2026-10-01), so a profile can be
  taken any time.
- Building needs a compiler and the .NET SDK (Linux: apt `clang lld zip
  libsdl2-dev zlib1g-dev dotnet-sdk-10.0 dotnet-sdk-aot-10.0`; macOS: the
  Xcode command line tools and the Brewfile's `dotnet@8`); the build ends
  with a smoke test against a stock 2.2.1 build each machine keeps in
  `~/mesen-reference/` (`build.sh --stock`).
- A machine runs the pinned build from `~/mesen-pins/<commit>/` once it is
  deployed there (README.md, "Deploying"), else the main tree's
  `tools/Mesen-linux/Mesen` (`tools/Mesen.app` on a Mac), which still hold
  ot6-2.2.1-1 (px13 executable `b5a407c3...8c54`; the Macs the same
  Air-built bundle, `e96f5fdf...7b37`). ot6-2.2.1-7 is deployed on all
  three, each its own build (README.md lists the shas). The 2.1.1 builds
  are kept in `~/mesen-patched/` as `2.1.1-<sha8>-Mesen[.app]`, with their
  `.buildinfo`.

## Reference docs for the asm work (see research/)

- [battle-code-map.md](research/battle-code-map.md) — verified C2 hook
  addresses for break/BP, status-byte reality.
- [ram-and-rom-space.md](research/ram-and-rom-space.md) — battle RAM map,
  free per-entity bytes, ROM expansion norms.
- [data-formats.md](research/data-formats.md) — monster/item/esper/spell
  record layouts with offsets.
