# OT6 test harness (Mesen 2 headless testrunner)

Automated, GUI-free tests that boot `build/ot6.sfc`, drive the game with
scripted input, assert on RAM, and capture screenshots/savestates.

## Quick start

```sh
ninja build/ot6.sfc                                   # build the ROM
tools/tests/run.sh tools/tests/battle_smoke.lua       # run one test raw
ninja build/results/suite/battle_break.ok             # run one suite test (and what it needs)
ninja build/states/vargas_entry.mss.lua               # generate one savestate (and its chain)
ninja                                                 # everything (qualification)
ninja quick                                           # dev lever: late suites from tracked checkpoints, never evidence

python3 tools/tests/lib/compose.py --check-states     # is this red test a stale fixture?
python3 tools/tests/lib/compose.py --adopt-stamps     # upgrade legacy stamps the tree's records can prove
```

Run `--check-states` when a fixture-related test fails unexpectedly. It
names what moved and gives regeneration commands. A fixture is **STALE**
when the ROM this tree builds is not the ROM it was captured on, when its
own generator (or the checkpoint it boots from) changed, or when its
artifact/ancestor bindings fail, or when a state it grew from is itself
stale or unbound (transitively: `STALE via dadaluma_entry <- zozo_arrival`
names the chain down to the link that moved); **UNBOUND** when its bytes are not the
ones its stamp records; **UNVERIFIED** when the tree has no built ROM
to compare against. A change to the shared lib halves alone (`ot6.lua`,
`ot6_field.lua`, `ot6_contract.lua`) is reported as *provenance drift*:
informational, exit 0, the fixture stays a valid snapshot. That is the
separation [the canonical testing policy](../../docs/TESTING.md) asks for;
do not infer a product bug or an obligation to replay the whole route from
staleness alone. A stamp written before ROM identity was recorded has no
`rom` line and is held to the older conservative whole-sig rule (any lib
edit stales it) until its fixture is regenerated; the report counts these.

Run `--adopt-stamps` **before** the first lib edit after a regeneration run
that left legacy stamps: it upgrades each one to the full format in place,
but only when the tree's own records prove what the missing lines would
say, and refuses (saying why, per fixture) otherwise. The proof is: the
stamp's sig still equals the current sig over generator + lib halves (so the
`generator` and `lib` lines are the current hashes); the `.mss` still
matches its `artifact` line; and ninja's build log (`build/ninja/.ninja_log`)
shows the ROM copy step `build/ninja/src/build/ot6.sfc` last ran before the
state's generate edge started while its copy has the ROM identity of
`build/ot6.sfc` (the copy's mtime moves only when the identity changes, and
every generate edge depends on it, so the state was generated on a ROM with
the current identity). Nothing is invented: a stamp whose sig already moved, whose ROM copy
ran after the generate, whose artifact moved, or which has no ninja record is
left as it is. The original sig line is kept; children bound by `ancestor`
to the parent's old bytes are rebound to its new bytes; every rewrite keeps
the stamp's mtime so ninja sees no generation. Run it with no ninja alive in
the tree, and re-run `--check-states` afterwards.

## The savestate graph

The graph of generated savestates is data: `tools/tests/savestate_graph.py`,
one entry per state. `configure.py` embeds it into `build.ninja` (via
`lib/savestate_ninja.py`). A generated link's scheduling inputs are its
compatibility inputs: the ROM bytes, the emulator pin, its generator
`gen_*.lua`, `tools/tests/replay.txt` (the scheduled-replay lever), and what
it boots: its `prev=` state, or, for a leg that starts at a save point (a
cut), the capture of the battery the run before it saved
(`build/checkpoints/<key>/`, sealed against the tracked manifest's authored
fields). The game is played once, from power-on; the tracked checkpoints in
`tools/tests/checkpoints/` are the committed copies of the captures, booted
by nothing in the graph but `ninja quick` (docs/TOOLING.md "One play from
power-on, and cuts"). Every one is a declared ninja dependency routed through a
copy-if-changed edge (`cmp || cp` with `restat = 1`), so staleness is decided
by content: a rebuild that bumps timestamps without moving bytes regenerates
nothing; a changed input re-runs every transitive dependent. A generator is
compared as its Lua token stream (`lib/lua_fingerprint.py`: comments and
whitespace dropped, strings kept verbatim), so a comment-only or
re-indenting edit regenerates nothing. Editing one generator's code
regenerates the states its new bytes reach (through a capture too); a ROM
content change or an emulator pin change replays the whole line once. The three lib halves `lib/compose.py` inlines
(`ot6.lua`, `ot6_field.lua`, `ot6_contract.lua`) are **not** generate-edge
inputs: editing one re-runs every suite test, audit and selftest that
depends on it, and regenerates no fixture (docs/TESTING.md: a change to
logging, assertions, or controller policy does not by itself make a
legitimately reached snapshot illegitimate). `lib/savestate_ninja_selftest.sh`
checks those semantics against real ninja on a mock tree in seconds, with no
emulator.

`lib/savestate_stamp.sh` covers provenance and compatibility: each
generation stamps `build/states/<state>.stamp` with

    sha256(GATE_CONTRACT ++ generator ++ ot6.lua ++ ot6_field.lua ++
           ot6_contract.lua ++ extras) <generator> [extras]
    rom <identity of the ROM the run booted>
    generator <sha256(GATE_CONTRACT ++ generator ++ extras)>
    lib <path> <sha256 of that lib half's token stream>  (one per half)
    artifact <sha256 of build/states/<state>.mss>
    ancestor <path> <sha256 of that file>

The ROM identity is `tools/build/rom_version.py identity`: the sha256 of
the ROM with its version fields set to zero, `Ot6VersionText` (c0/ffa0, 16
bytes: 15 cells holding "OT6 v<VERSION>" centered and blank-padded, then a
$00; the Config screen and the boot splash draw all 15 cells), the
header title (c0/ffc0, 21 bytes, "OT6 V<VERSION>") and the header checksum
(c0/ffdc, 4 bytes). `link_rom.sh` stamps both fields from `VERSION` after the
link. The ROM's ninja copy (`build/ninja/src/build/ot6.sfc`) is
`copy_if_rom_identity_changed`: it takes the new bytes but keeps its mtime
when the identity did not move, so a VERSION bump regenerates and re-runs
nothing that binds to the ROM, while any other byte change does
(`lib/savestate_ninja_selftest.sh` checks both). The suites about the fields
themselves (`menu_configversion`, `title_version`; `VERSION_TESTS` in
configure.py) also depend on `build/ot6.sfc` and `VERSION`, and compare what
the screen shows against the tree's VERSION (compose.py injects it as
`OT6_VERSION`).

Every `.lua` input above is hashed as its Lua token stream
(`lib/lua_fingerprint.py`, the one definition `savestate_stamp.sh`,
`compose.py` and the ninja copy rule all use): `--` and `--[[ ]]` /
`--[==[ ]==]` comments and whitespace are dropped, string literals are kept
byte for byte, and a `-- OT6_NAME:` harness directive is kept. A comment
edit leaves every stamp valid; a code edit, including one inside a string,
stales the fixture and its chain.

The `rom`, `generator`, `artifact` and `ancestor` lines decide freshness;
the sig and `lib` lines record exactly which harness sources produced the
fixture and are reported as drift when they move. `lib/compose.py`
re-verifies all of it at consume time (the same `stamp_status()` behind
`--check-states`), so the whole chain is verifiable transitively from files
on disk, and the ninja graph and the checker agree on what is stale.
`GATE_CONTRACT` (`ot6-provenance/v2`, one constant in `savestate_stamp.sh`)
is a fixed input to both sigs: bumping it deliberately stales every stamp
in the checker (the graph does not track it; regenerate by hand). v1
hashed `.lua` inputs as bytes; `lib/migrate_fingerprints.py` re-stamps a
v1 stamp that still verifies under v1 as v2, regenerating nothing, and
`--check-states` names it when a tree still carries v1 stamps.

The scenario split is played on **one pinned playthrough** — Locke, then Sabin,
then Terra — the way a single player with one cartridge plays it: scenario
choice is order, not branching.  Each scenario's generators run exactly once;
Sabin's opener boots `locke_done`, Terra's boots `sabin_done`, and Terra's
closer (`gen_terra_done`), booted with all three completions carried in,
rides the reunion cutscene and generates `reunion_ready` directly.  A
generator that emits several states along one run declares them with
`also=[...]` in the graph: one edge, one play-through, all its artifacts
(`compose.py`'s `OT6_STACK` prefix machinery survives for experiments that
replay a route from a foreign boot, but the graph no longer uses it).

## run.sh

```sh
Mesen --testrunner --timeout=$OT6_HARD_CAP --enableStdout build/ot6.sfc <composed.lua>
```

run.sh captures all output to a log (second arg; default
`build/states/last_run.log`), decodes `[b64:...]` artifacts, and exits:

| exit | meaning                                    |
|------|--------------------------------------------|
| 0    | pass                                       |
| 1    | assertion failure / Lua error              |
| 2    | global frame budget exceeded (see `H.run`) |

### Parallel runs

Every `run.sh` invocation creates a unique directory under
`build/test-runs/`; `OT6_WORKER=<id>` is only a readable label, never an
isolation key. Mesen's config home, saves, composed script, working log,
and decoded artifacts live in that directory; completed logs, screenshots
and artifacts are atomically published from it. A state lands in
`build/states/` only from the graph's generate edge that names it; any
other run publishes no state unless it names a directory of its own with
`OT6_ARTIFACT_DIR` (#536; docs/TOOLING.md "The build"). Failed workspaces are retained and reported; `OT6_KEEP_RUNS=1`
retains successful ones.

No worker owns a copy of the emulator. Every worker execs one shared
read-only bundle at `~/Library/Caches/ot6/Mesen-test.app`, cloned from
`tools/Mesen.app` once per machine with its `settings.json` stripped, and
each gets its own `CFFIXED_USER_HOME`, so nothing is written inside the app.
On Linux the same shape is `~/.cache/ot6/Mesen-test/` cloned from
`tools/Mesen-linux/`, with a per-worker `XDG_CONFIG_HOME`
([docs/TOOLING.md](../../docs/TOOLING.md#linux-worker)).
`OT6_MESEN_CACHE` relocates that cache (`lib/shared_emulator_selftest.sh`
provisions into a scratch one). Many workers arriving at a cold cache build
it exactly once -- the builder looks again under the lock before the
destructive step -- and every one is handed the finished bundle (#242;
`build/checks/shared_emulator.ok` guards it).
Two properties this depends on:

* A `settings.json` beside the binary puts Mesen in portable mode with one
  shared `SaveDataFolder` for every worker to race on; the shared copy must
  never grow one. (`tools/Mesen.app` itself has one — the manual-play
  profile — which is why the copy exists.)
* Mesen is ad-hoc signed, not notarized, so every new bundle path costs a
  multi-second Gatekeeper scan of all 413MB; one stable machine-wide path
  avoids it.

## Writing a test

**The testing rule** is [docs/TESTING.md](../../docs/TESTING.md). The
harness enforces its selective-edit half mechanically:
`tools/check_state_writes.py` checks write tokens against
`tools/state_write_waivers.txt` (a registry of declared mechanism-test
uses), `check_playthrough_honest.py` checks story generators, and for a
script with no waivers `lib/compose.py` arms a runtime write gate on the
raw `emu` write surface. The library's snapshot helpers are not writes.

A test is a list of steps handed to `H.run`:

```lua
local H = dofile("tools/tests/lib/ot6.lua")

H.run({ maxFrames = 60000 }, {              -- frame budget failsafe -> exit 2
  H.waitFrames(60),
  H.pressButtons({ "start" }, 8),           -- hold 8 frames, release
  H.hold({ "up" }), H.waitFrames(20), H.release(),
  H.waitUntil(function() return H.battleLoadStarted() end, 5000, "battle"),
  H.call(function()
    H.assertEq(H.readByte(0x7E3E44), 2, "guard shields")
    H.screenshot("my_tag")                  -- -> build/states/shots/my_tag.png
    H.saveState("my_state.mss")             -- -> $OT6_ARTIFACT_DIR/my_state.mss
  end),
})
```

`H.log()` goes to stdout (`[ot6]` prefix); plain `print()` also works.

Reference savestates relative to the tree, as
`H.loadState("build/states/x.mss.lua")`, never by absolute path: compose.py
resolves every reference against the running tree's own `build/states/` and
refuses one that resolves only outside the tree.

**Registering it.** A test opts into the suite with a first-line marker in
its own file: `-- @suite` (plain), `-- @suite slow` (a long-runner), or
`-- @suite savestate=<fixture>` (asserts on a generated story fixture).
`configure.py` turns each marker into a `build/results/suite/<test>.ok`
edge whose dependencies include the fixture and its chain. Hand-run
instruments are marked `-- @manual`; `gen_`/`probe`/`shot_` files carry
their status in the name.

**Instruments.** A script stays in `tools/tests` only if it is a measuring
instrument someone will run again ([docs/TESTING.md](../../docs/TESTING.md),
"Scripts that stay in the tree"); a one-off probe or lab answers its
question and goes, its findings in the commit that deletes it. Every
`-- @manual` file is an instrument, and `ninja build/checks/instruments.ok`
(`tools/check_instruments.py`, in qualification) proves each one still
composes and starts: a `-- @manual standalone: lua ...` file runs under
`lua`; any other must load only fixtures the graph makes, compose, and
reach its own boot point in the emulator (it is stopped 600 frames later,
or passes first); a `-- @manual splice: <host> [with <lua>]` file is a chunk
its runner inserts into a host script after the host's lib line, and is
checked spliced into that host. The instruments today:

| instrument | what it measures |
|---|---|
| `battle_smoke.lua` | the harness end to end: `first_battle` loads, the battle RAM is live, a monster carries seeded shields |
| `metrics_battle.lua` | one fight played by policy, per-side actions, damage, BP and breaks ([balance-metrics.md](../../docs/design/balance-metrics.md)) |
| `parts_selftest.lua` | the multi-part reader and planner against the built ROM's formations (no emulator) |
| `slot_selftest.lua` | the driver's reel arithmetic (#353: stop rule, drift window, result, aim) against the built ROM's SlotReelTbl, SlotRateTbl, SlotAttackTbl and MagicProp (no emulator) |
| `recovery_trace_selftest.lua` | the recovery-trace ledger (no emulator) |
| `fight_drops_selftest.lua` | every plan drop goes through `Driver:dropPlan` (no emulator) |
| `care_race_selftest.lua` | the care race (#415): the old care rules' cases as race states, and the score's order (no emulator) |
| `field_care_selftest.lua` | an `H.fieldCare` step a loop resets cares on every visit: the reset rebuilds its kernel (#409; no emulator) |
| `care_stock_selftest.lua` | `H.careStockPotions` past L43: the reserve stops at the Potion band's cap (79) and the target at the stack's 99, where the old body raised (#419; no emulator) |
| `throw_key_selftest.lua` | which star or skean the driver throws as a key (#565); each check failed by its own mutant (no emulator) |
| `noline_floor_selftest.lua` | the no-line fallback spends from above the bag's care floor and dips below only when nothing is left (#443), and a Muted seat whose only attack is Magic is cured with the cheapest Mute cure (#444); each assertion failed by its own mutant (no emulator) |
| `counter_selftest.lua` | the counter rule's readers (#372): the AI walker over retaliation scripts and the magical/physical damage models, against the built ROM and hand-checked numbers, each assertion failed by its own mutant (no emulator) |
| `raise_threat_selftest.lua` | what the raise rule's bar is made of (#508): the attack classes from the built ROM's MagicProp (Wound, fraction, heal) and a Special's byte, a Wound attack's landing kept out of the hit ledger whatever command carries it, a fraction kept out of the raise's columns and priced on the raise's own HP, each assertion failed by its own mutant (no emulator) |
| `plan_gate_selftest.lua` | when the fight driver may plan (#510): an open command window whose member stands (M.planGate, M.actorDown), a plan held through its actor's fall backed out (M.planBackOut), Driver:button on stubbed RAM at a fallen member's window (held, or handed on with X when another member is queued), what a fallen member's window gets in every driver (#511, M.downStep: X to the queue's front, a hold bounded by M.DOWN_HOLD_CAP and then a Defend, B out of a list or side window, A to finish a started Slot spin), M.kitBattle and M.setzerBattle on stubbed RAM at a fallen member's window (no entry recorded or steered, an opened entry and SETZER's aim reset, a fresh hold when the window reopens, the log naming what the gate does), Driver:button confirming the cap's Def. window, and the cure line's order among zombies (M.zombieOrder: landing tick, tie, the -1 fallback, actor first, other places untouched), each assertion failed by its own mutant (no emulator) |
| `rewind_search.lua` (+ `rewind_search.py`) | a lab: at a character's battle decisions, every option the command window offers, each played out from a whole-machine snapshot with the script's Lua heap rolled back alongside, scored across draws (#375); never route or balance evidence |

### Library reference (abridged)

Step constructors:

- `H.run(opts, steps)` — runner + frame budget (`opts.maxFrames`, default 60000).
- `H.waitFrames(n)`; `H.waitUntil(pred, maxFrames, what [, pollEvery])`
  (raises on timeout); `H.waitUntilSoft(...)` (records in `H.vars` instead).
- `H.pressButtons(buttons, frames)`, `H.hold(buttons)`, `H.release()`.
  Buttons: `a b x y l r start select up down left right`.
- `H.call(fn)`, `H.logStep(msgOrFn)`, `H.repeatN(n, steps)`,
  `H.driveUntil(pred, maxFrames, steps, what)`, `H.cond(pred, then, else)`.
  Steps close over their state and carry a `reset()` that puts them back
  as built; `repeatN` resets its body after every pass, `driveUntil` after
  every body cycle, and `seqStep`/`cond` forward a reset to their children
  (#196). The library's state (a fold's pass count, a drive's frame count,
  a navigator's plan and walk budget, a shop drive's "bought" flag) is
  the library's to clear; a test's own counters are the test's, cleared in
  the body's first `H.call`. A constructor with closure state of its own
  names it through `H.withReset(step, fn)`. `step_reset.lua` pins the
  shapes that once ran once and passed instantly on every later pass.
- `H.attemptFailures()` — the run's earlier attempts' failures, oldest
  first (`{ attempt, class, msg, frame }`), empty on attempt 1.

Plain functions:

- `H.readByte/readWord(addr)` — WRAM; `H.writeByte/writeWord`,
  `H.readRomByte/readRomWord` (PRG ROM file offsets).
- `H.assertEq(got, want, what)` — logs and raises on mismatch.
- `H.sym("Name")` — the ca65 symbol's 24-bit SNES CPU address, derived from
  `ff6/rom/ff6-en.dbg` at compose time (string literals only). Mask
  `& 0x3FFFFF` for a file offset. A name the linker emits more than once is
  a compose-time error; qualify with the ca65 segment:
  `H.sym("ExecCmd@battle_code")`. Segment names come from
  `ff6/cfg/ff6-en.cfg`.
- `H.saveState(name)` / `H.loadState(sidecarPath)`.
- `H.screenshot(tag)` — emits PNG via stdout; run.sh writes the file.
- `H.setPad(buttons)` — immediate raw input set.
- Battle signals: `H.monsterIds()`, `H.monstersPresent()`, `H.partyHp()`,
  `H.battleLoadStarted()`, `H.battleActive()`, `H.screenLooksAlive()`.
  `monsterIds()`, `monstersPresent()` and `H.formationSpecies()` read the
  formation's OPENING line-up ($3F45, copied once at load); treat
  `monstersPresent() > 0` as "battle has occupants", nothing finer. What
  stands in the formation now (alive, presence bit $3AA8 set, with the live
  absorb/null/Reflect bytes) is `H.activeSlots()` (#177). To identify a
  specific fight, match formation species words at $57C0 via
  `H.formationHas`, conditioned on `battleLoadStarted()`.
- Field navigation (`H.fieldX/Y`, `H.hasControl`, `H.tileAligned`,
  `H.dialogWaiting`, `H.canStep`, `H.movePress`, `H.bfsPath`, `H.navTo`,
  `H.clearBattle`): see `docs/playing-headless.md`.
- World-map navigation (`H.worldMode`, `H.worldId`, `H.worldX/Y`,
  `H.worldAligned`, `H.worldPassable/worldCanStep`, `H.worldBfs`,
  `H.worldHasControl`, `H.worldNavTo`, `H.route`): see
  `docs/research/world-map-nav.md`.
- `H.phaseWalk(tx, ty, spec)` — crosses a timed-tilemap room by planning
  over (x,y,phase) nodes; `H.chaseTalk(objIdx, maxFrames, what)` — talk to
  a wandering NPC. Both documented at their definitions in
  `lib/ot6_field.lua`.
- `H.saveGame(opts)` — save through the real Save UI;
  `H.savedSlot([slot])`, `H.assertSavedSlot(map, x, y, what)` and
  `H.assertSavedSlotWorld(x, y, what)` read back the save **the battery
  actually holds** (the slot's own copy of `$1F64` and `$1FC0/$1FC1` or
  `$1F60/$1F61`). A generator that cuts a checkpoint asserts one right
  after its `H.saveGame`, so a skipped or misplaced save fails at the save
  instead of being lifted later as the checkpoint it is not (#218). The
  same three numbers go in the checkpoint's `manifest.json` under `saved`,
  where `lib/sram_checkpoint.py` re-checks them from the payload bytes —
  see [headless play](../../docs/playing-headless.md).

**The environment a script can see.** Mesen's Lua sandbox has no `os`, so
`os.getenv` is nil and a script cannot read the environment: every knob
`run.sh` is given is injected by `lib/compose.py` as a global in the
composed preamble (`OT6_SCRIPT`, `OT6_RETRIES`, `OT6_SEED_SHIFT`,
`OT6_WATCHDOG`, `OT6_SHIFT_PROBE`, `OT6_ACTION_TRACE`, `OT6_COVERAGE`,
`OT6_STATES`, `OT6_SYMS`, and — for a script that boots differently with
and without one — `OT6_SRAM_CHECKPOINT`). A `pcall(os.getenv, ...)` reads
as "unset" on every run, which is how `gen_thamasa_arrive` silently loaded
a savestate on a checkpoint re-cut (#217); a dual-boot script reads the
global and asserts which boot actually ran (`H.lastState` is set by
`H.loadState` and by nothing else).

## Mesen 2.1.1 Lua API facts (verified on this binary)

- Runner: `Mesen --testrunner <rom> <script.lua>`; process exit code is the
  integer passed to `emu.stop(code)`.
- Lua 5.4. `print()` -> stdout. `emu.log()` -> the script log, which no
  headless process reads. `io`/`os` are nil and `dofile()`/`loadfile()`
  raise unless `Debug.ScriptWindow.AllowIoOsAccess` is enabled; the harness
  leaves it off and composes scripts flat.
- Memory: `emu.read(addr, emu.memType.X)`, `emu.readWord`, `emu.write*`.
  Useful memTypes: `snesWorkRam`, `snesPrgRom`, `snesMemory` (CPU bus),
  `snesDebug` (bus, side-effect-free).
- Events: `emu.addEventCallback(fn, emu.eventType.startFrame)`; also `nmi
  irq endFrame reset scriptEnded inputPolled stateLoaded stateSaved`.
- Memory callbacks: `emu.addMemoryCallback(fn,
  emu.callbackType.read|write|exec, startAddr [, endAddr] ...)`. Exec
  callbacks use CPU-bus addresses (bank C1/C2/F0 all fire); PRG-file-offset
  forms do not. Callbacks survive `emu.loadSavestate()`.
- Input: `emu.setInput(input, port)` inside an `inputPolled` callback,
  re-pushed every poll. The game polls once per frame; 4+ frame holds are
  reliably seen. Dialog advancing is edge-triggered (4 on / 4 off).
- Savestates: `emu.createSavestate()`/`emu.loadSavestate(blob)` may only be
  called inside an exec memory callback for the main CPU; the lib wraps
  them in a one-shot trampoline (`H.requestSaveState`/`H.requestLoadState`).
- Screenshots: `emu.takeScreenshot()` works headless, returns a 256x224 RGB
  PNG string; empty during the first ~100 frames.
- Render on demand (#394, tools/mesen/README.md): under `H.run` the
  emulator draws only the frames the lib asks for, so a frame's pixels
  exist only if it was asked for a callback ahead.  `H.screenshot` handles
  it (a frame not drawn is shot on the next one); a script that reads
  pixels itself (`emu.takeScreenshot`, `emu.getScreenBuffer`) calls
  `H.renderAlways()` first, or `H.requestRender()` the callback before the
  read.  A read of a frame that was not drawn raises.
- `emu.getState()` returns a flat dotted-key table: `s["ppu.scanline"]`,
  `s["cpu.pc"]`; `s.ppu` is nil, and indexing it inside a callback throws
  silently, skipping the rest of that invocation.
- Reading $2137/$213D via `emu.read` does not trigger the H/V latch; sample
  `getState()["ppu.scanline"]` from Lua.

### Getting binary data out

Scripts cannot write files. The harness base64-encodes blobs to stdout as
`[b64:<tag>] <chunk>` lines (`H.emitBlob`); run.sh reassembles them:
`*.mss` tags -> `<tag>` plus a `<tag>.lua` sidecar, in `build/states/`
from the generate edge that names them, in `OT6_ARTIFACT_DIR` from any
other run that sets it, nowhere otherwise; anything else ->
`build/states/shots/<tag>` (or `$OT6_ARTIFACT_DIR/shots/`).

## Determinism (by construction)

Runs are bit-reproducible: identical scripts pass at identical frames with
byte-identical artifacts, serial or parallel. The pinned settings:

- `pin_test_saves.py`: `Snes.RamPowerOnState = "AllZeros"` (FF6 reads
  uninitialized RAM), `Snes.DisableFrameSkipping = true`,
  `Snes.Port1.Type = SnesController`, `Debug.ScriptWindow.ScriptTimeout = 30`,
  `Preferences.EnableRewind = false`, and `Preferences.EnableAutoSaveState =
  false` (Mesen's 5-minute auto-save could land mid-frame and fail a run
  under render on demand, #458).
- `run.sh` wipes `<saves>/*.srm` before every launch; tests that need a
  save inject it (SRM sidecars).

Battery SRAM (the OT6 codex banks $30/$31 included) rides along in Mesen
savestates, so post-load SRAM is a pure function of the fixture's bytes.
Scripts key off RAM signals rather than absolute frame numbers.

## The segment runner: retries, watchdogs, seed sweeps (#178)

Runs are bit-reproducible, so a purely additive route change upstream
(buying more Potions, one more grind lap) reshuffles every later
encounter, NPC walk and back-attack roll; a segment that passed on its one
seed then turns that edit into a red build (#179, #185). `H.run` therefore
runs every script through the **segment runner** at the bottom of
`lib/ot6.lua`:

- **Retry from the boot snapshot.** compose.py wraps everything after the
  `local H = dofile(...)` line in `H.segmentBody(function() ... end)`. The
  runner snapshots the machine on the body's first frame (after a
  fixture load, when the body starts with one) and, on a **seed-dependent**
  failure -- a wipe (the canary), a story loss the body raises as
  `LOST: ...` (class `lost`: a branch the game plays on without the
  player's goal, e.g. Cid dying in `gen_wor_start`, which a person answers
  by reloading the save, as after a wipe), a `navTo`/`worldNavTo` "no
  path", a step timeout, or a watchdog trip -- restores it, re-executes
  the body from source (fresh locals, fresh step objects; the previous
  attempt's emu callbacks go inert through an epoch guard), and replays
  with the seed moved by idle frames at the **boot point** (`H.bootMark`:
  the fixture load, or `assertEntryContract` after a cold Continue; a body
  whose draw is read somewhere the boot point's idle cannot reach marks
  its own, as `gen_wor_start` does on the fishing beach). The idle starts
  on the boot frame itself: whatever the body presses later in that same
  tick is held back until the idle ends, and the idle lasts until the game
  clock (`$021e`) has moved the shift's number of ticks, not a frame count
  (#208: `fc_landing`'s held RIGHT was registered on the boot frame, the walk
  into Thamasa and its clock-stopped load ran on the game's own clock, and
  shifts 0..59 all fought one first battle). Default 3
  attempts for a `gen_*` script, 1 for everything else; `opts.retries`
  per script, `OT6_RETRIES=<n>` in the environment overrides both. A
  contract failure (`assertEq`, a checkpoint contract, a Lua error) is a
  bug and fails at once. Generators with their own ladders keep them: a
  ladder runs with `allowGameOver`, so its wipes never reach the canary,
  and its exhaustion message classifies as `other`. A run whose ladder
  covers only an early fight ends the permission after it with
  `H.setAllowGameOver(false, why)` (gen_sabin_train after battle 47), so a
  later wipe is the canary's, class `wipe`. Under `allowGameOver`
  the canary's battle-wipe count leaves the pad live (the GameOver-read
  and TitleScreen watches still freeze it): a scripted loss moves on only
  with the press a person makes at the Annihilated screen (#205). A
  no-effect, no-progress or timeout that follows a counted game over the
  body never answered with a snapshot restore files as `wipe`, with its
  context line; `wipe_reclass.lua` (suite, `PASS attempts=2/2`) is that
  rule's negative control, a solo LOCKE loss to the gate soldier nobody
  presses through. `H.battleLoadStarted()` reads true through the
  Annihilated screen (the seat table's wipe shape, `M.wipeVerdict`), so a
  driver keeps its `frame()` and a solo loss gets its `[death]` and
  `[wipe]` lines.
- **The first battle.** Every attempt logs
  `[seed] first battle: attempt n/N shift S f... boot+... $021e=.. $be=$.. group $.... key K`
  at InitBattle's seed store. The key is the battle seed, the battle group
  and the random-encounter RNG cells (`$1FA1-$1FA4`); the field Rand index
  `$1F6D` is logged beside it. Two attempts with one key fight the same
  first battle, i.e. are one sample. A retry whose first battle repeats an
  earlier attempt's is re-rolled on the spot (`[retry] reroll: ...`, the
  attempt re-run at an untried shift 7 further on, not counted), and a
  segment no shift moves fails as `other` after 8 re-rolls.
  `seed_reroll.lua` (suite, `PASS attempts=2/3`) is the control: on
  `battle_entry` shift 26 measurably fights shift 0's first battle, so its
  attempt 2 must be re-rolled once onto a different one.
  `H.firstBattle()`, `H.earlierFirstBattles()` and `H.rerollCount()` are
  the read-only views.
- **The count.** Every failed attempt logs
  `[retry] attempt n/N FAILED class=<c> frame=... shift=... phase=... screenshot=<png>: <message>`
  (plus a `wipe context:` line naming the formation and every seat's
  HP/BP), the verdict is `PASS (frame F) attempts=n/N`, and
  `python3 tools/audit_retries.py [logs|dirs]` lists every log that spent
  more than one attempt, by class, so each class becomes an issue. A
  retried pass is a pass with its count; it is not a first-try claim.
- **Watchdogs (look at the screen).** Every 16 frames the runner samples a
  hash of the frame buffer, the control cells (map/position/menu/dialog on
  the field; menu byte, menu state, target masks and cursors in a battle),
  the progress cells (those plus monster HP, party HP and the inventory)
  and the held pad, and keeps a ring of 24. `no-effect`: the pad has been
  down 25% of the last 192 frames (~3 s) at an open control and no control
  cell has read anything new (#185's LEFT into a back-attack target cursor
  trips here in seconds instead of after the 9000-frame budget). A held
  L+R in a battle is the run mechanic, answered in the escape cells
  (`$2F45`, the run counters `$3D70,x`, `$3A38`/`$3A39`) rather than the
  menu: it counts as answered while those cells moved within the last 600
  frames (measured 128-160 apart per character), and as a real no-effect
  only when the formation cannot be run from (`$B1` bit 1, `$2F4B` bit 0)
  or the cells have gone still. The escape cells are progress cells too.
  A battle list being scrolled is answered in the list windows' cursor
  block (`$890F..$896E`, one byte per actor indexed by `$62CA`: each
  list's scroll offset, column and in-window row; btlgfx_ram.inc), which
  is in the battle signature and, like the escape cells, judged on
  identity sample to sample rather than novelty (the same actor walking
  the same rows to the same Potion on its next turn is the list
  answering). Measured 2026-09-16 (`probe_list_scroll.lua` (deleted in bd50a973; last version at 6346bb5c)): the scroll
  offset moves once per press through every row of the item, magic,
  throw and rage lists, and once a list has hit its end nothing in the
  block moves under a DOWN still pressed, so that still trips no-effect
  at 300 frames.  Both exemptions have a negative control in the suite
  (#200): `watchdog_cantrun.lua` holds L+R at the Whelk, whose formation
  cannot be run from, and `watchdog_listend.lua` presses DOWN past the
  end of the item list on `vargas_entry`; each spends attempt 1 on the
  dead press and attempt 2 asserting, through `H.attemptFailures()`,
  that attempt 1 fell to `no-effect` with the expected message, so a
  healthy tree reads `PASS attempts=2/2` and a widened exemption is a red
  suite the same day.
  `no-progress`: neither a progress cell nor the screen has shown anything
  new for 1800 frames (~30 s). Both fail fast with a screenshot named in
  the FAIL line and the ring dumped to the log, and both are seed-dependent
  classes, so they are retried. `H.waitFrames(n >= 240)` stands the
  watchdogs down for its own length; a cutscene step can call
  `H.watchQuiet(frames, why)`. Every run ends with a
  `[watch] ... max quiet: ctl=.. prog=.. screen=..` line, which is how the
  thresholds are measured rather than guessed. Enabled by default for
  `gen_*` scripts, observation-only elsewhere; `opts.watchdog` and
  `OT6_WATCHDOG=1/0` override. `H.recoveryCount(tag, key)` is the
  recovery cap for a driver that drops its plan and backs out: past 3
  drops of the same plan in one battle it fails fast the same way (the
  fight driver calls it at both of its plan-drop sites).
- **Seed sweep.** `python3 tools/tests/seed_sweep.py <state> --seeds K
  [--jobs N]` regenerates one state K times with K different boot seeds
  (`OT6_SEED_SHIFT`, spread over the 60-frame seed period), retries off,
  into `build/sweeps/<state>-<stamp>/` (nothing is published to
  `build/states`), and prints a per-seed table: verdict, frames, failure
  class, first-battle key and message, then one
  `seed k duplicates seed j's first battle` line per repeated key and
  the count of distinct samples beside the pass count; a duplicate stays
  in the table and gets a replacement seed at an unused shift
  (`--replace-duplicates ROUNDS`, default 2). This is how a
  segment's brittleness is found before a route change exposes it.
  `--probe [--stride N]` measures instead of playing: the generator runs
  to its first battle only, once per shift across the 60-frame period
  (`OT6_SHIFT_PROBE`, the runner's own replay from the boot snapshot),
  and the table lists each shift's key, `$021e`, seed and frame with
  duplicates marked, plus `[seedprobe] trace` lines in the log (clock,
  control and idle transitions after the boot point).
- **Encounters used up (`PACE_BURN`).** A lab varies a kit suite's
  encounter history by setting the global `PACE_BURN = K` ahead of the
  lib: `H.paceToEncounter` then flees K encounters (fighting out one it
  cannot run) before the suite's own battle. Its limit: the burn waits
  3000 frames for field control after each burned battle, and a battle
  that ends into an event stalls it. battle_runicmonster's first burned
  battle is formation $16E (no running; won, `event reward due`), and
  "control after the burn" timed out at every K and shift
  (`build/attempts/wt/v036-fragile/results.md`). Such a suite is varied
  by a burn block after its boot step instead. `seed_reroll` is skipped
  by draw sweeps: it is shift-0-only by design (its header).

`tools/tests/segment_retry.lua` (suite) proves the replay: a `nopath`
raised on attempt 1 passes on attempt 2 with rebuilt locals and steps;
`lib/retry_negative.sh` (`ninja build/checks/retry_negative.ok`) runs
`lib/retry_negative.lua` through run.sh and asserts the red verdict a
suite cannot expect: an assert failing on attempt 1 of 3, no `attempt
2/3` line, and a FAIL that names `class=assert` as not seed-dependent.
`H.attemptFailures()` returns the earlier attempts' `{ attempt, class,
msg, frame }` records, which is how a suite asserts on attempt 1 from
attempt 2.

An error raised inside an `emu.addMemoryCallback` / `addEventCallback`
callback never reaches the script (Mesen swallows it), so the library's
callback shim catches it, keeps the first one with its traceback, and
fails the run at the next frame (`class=other`, no replay): an `assertEq`
in a callback is a real assertion (#438).
`lib/callback_negative.sh` (`ninja build/checks/callback_negative.ok`)
proves it with a callback that asserts falsely.

## Dense screenshots and the HUD's screen watch (#573)

`OT6_SHOT_WINDOWS="5200-5800 8000-8200"` takes the live screenshot on every
frame inside those frame windows (the lib's interval elsewhere), for any
suite or leg: `OT6_SHOT_WINDOWS=... tools/tests/run.sh tools/tests/gen_vargas.lua
out.log`, then pull the `[ot6shot]` lines out of the log.
`OT6_HUDSCREEN=1` (or `OT6_HUDSCREEN = true` in a script; the opening's
generators set it) runs `H.hudScreenWatch()` over every battle: each drawn
frame's pixels are held to the shield lines' screen invariant
(`M.hudScreenCheck`: each line under its monster, on the screen, whole or
hidden; no numeral on its target's line; no boost cell on an empty party
row), each violation is logged as `[hudscreen] f<frame> ...`, each fight
ends with a `[hudscreen] fight ended` line (frames checked, violations,
frames with bg3 scrolled, leads seen) and a `lines hidden from a shown
monster` line by reason, and the run fails if any frame broke it.
`OT6_HUDSCREEN_SHOTS=1` also screenshots the failing frames.
Each hide of a living monster's line is printed as `[hudhide]` with its
reason (`bg3-16x16`, `entry-exit`, `dialog`, `font-relay`, `bg3-scroll`,
`bg3-off`: vanilla's attack-name box took bg3 off the battlefield,
`line-off`, `map-blank`, `sprite-over`, `unseen`), and a frame where some
lines hide while others show as `[hudsplit]`; `OT6_HUDHIDE_MAX=N` raises
the 400 episodes printed. A line hidden alone because its map cells are
blank (`map-blank`) or its builder switched it off (`line-off`) while others
show is a violation (#573: the builder's rebuild met by the flush), and the
run total counts every line-frame hidden alone by reason. A body with no gauge (its shield row 0 shields,
no classes: Terra's flashback soldiers, Tritoch) must show no line cell,
no mark and no lead on any frame (`battle_flashmark` runs the watch).

The kit window (#573: Tools, Blitz, SwdTech, TresHnt, Slot, Painter, RuneKnt)
and Mog's Dance list open in Lore's window: one column of names, the
caster's MP and the highlighted entry's price in vanilla's side window.
`H.kitListWatch()` holds them every frame one rests open (menu state $30 or
$21): `H.kitListCheck()` fails on list text outside columns 3-19, a digit on
a row, or a side-window price ($6178) that is not the highlighted Tool's,
Blitz's or dance's (H.abilityCost, escalated by H.toolPrice under a pending
boost; a dance's Ot6DanceCost, escalated by H.boostPrice), judged on the
frame the cursor moves (the menu update sets it, as vanilla's Lore does)
once a boost has held 8 frames. `[kitlist]` lines name each violation; the
run fails at its end on any, or when the window was never seen. The kit
cursor is `H.kitEntry(slot)` (scroll + row) and `H.kitStep(slot, entry)` the
button toward an entry; the Dance cursor `H.danceEntry(slot)` ($8937 the
scroll, $893B the row) and `H.danceStep`. `battle_walletmp`, the kit suites,
`battle_densekits` and the Dance suites run it.

## Retaining a worktree's evidence

```sh
python3 tools/retain_evidence.py <worktree> <branch>      # BEFORE git worktree remove
```

`build/attempts/`, `build/lab/` and `build/sweeps/` are where a run, a lab
and a sweep leave the logs a merge message or a design doc then quotes.
They are gitignored and they live in the worktree the work was done in, so
`git worktree remove` takes the cited lines with them (#222: three design
docs carry citations that resolve nowhere). Run the script first: it copies
`build/attempts/` to the same path in the main tree, so a citation of
`build/attempts/<x>` resolves as written (#248), and `build/lab/` and
`build/sweeps/` under `build/attempts/<branch>/`, relative paths preserved;
cite those by the retained path. A worktree made by
`tools/worktree-setup.sh` writes `build/attempts/` into the main tree's
already, and the script skips it.

Text evidence only — logs, tables, traces, the one-off script copies a lab
ran, screenshots under `--max-bytes` — never savestates, ROMs or archives,
which the graph regenerates; the skips are tallied per extension rather than
silent. Running it twice copies nothing the second time, and a retained file
whose bytes differ stops the whole copy and is named, until `--force` says
to overwrite. `--dry-run` plans without writing, `--selftest` is the check
(`ninja build/checks/retain_evidence_selftest.ok`).

## Failure signatures

- `KILLED BY A STALL` means run.sh's heartbeat watch killed the run: no
  script-level progress (a top-level step done, a goal reached, the map,
  position, gil, bag, roster or any HP changing) for `OT6_HEARTBEAT` seconds
  (default 120), whatever the frames did; the report names the last
  progress frame and the seconds since (docs/TOOLING.md "The run's
  heartbeat"). `KILLED BY THE TIMEOUT` is the last-resort backstop
  (`OT6_HARD_CAP`, default 21600 s); a 255 exit with truncated stdout is
  that backstop, not a mystery crash. `OT6_TIMEOUT` is accepted and
  ignored. Any error at script load has the same no-callbacks signature:
  the emulator free-runs and the load-grace check kills it.
- Script errors are invisible headless: `--enableStdout` mirrors the
  emulator message log, not the script log. `print()` is the only channel
  out of a script; a test that goes quiet has told you nothing.
- stdout carries `[CPU] Uninitialized memory read` debug spam from the
  testrunner's force-enabled debugger; filter for `[ot6]`.
- Do not delete `~/Library/Application Support/Mesen2/settings.json`
  (`~/.config/Mesen2/settings.json` on Linux):
  run.sh feeds it to `pin_test_saves.py` as the base config and aborts
  (exit 2) if it cannot be read.

## Recovery action trace

For a diagnostic run, set `OT6_ACTION_TRACE=1` when composing/running a script,
or pass `actionTrace=true` to `H.newFightDriver`. Tracing is off by default;
it adds read-only CPU observers and does not change tactical policy or pad
timing. An already-composed script must be recomposed to change the flag.

Example: replay the existing Ifrit/Shiva route from its tracked battery save
(no long upstream regeneration):

```sh
OT6_ACTION_TRACE=1 OT6_SRAM_CHECKPOINT=tools/tests/checkpoints/mrf-save-room-v1 \
  tools/tests/run.sh tools/tests/gen_ifrit_magicite.lua build/states/ifrit-actions.log
python3 tools/action_trace.py build/states/ifrit-actions.log
python3 tools/action_trace.py --json build/states/ifrit-actions.log
```

The run log carries one canonical `[ot6action] {JSON}` line per event; the
existing live viewer displays these as short action notes. Each recovery plan
has a run-unique ID and records its actor **battle slot** (0–3), requested
spell/item ID, target slot, intended boost, all-target intent, and reason.
Every plan the driver turns into a command is traced (`heal`, `item`,
`fight`, `magic`, `skill`, `summon`, `throw`, `lore`; the first version traced
only `heal`/`item`); `requested` is the spell/item/skill/lore id, 0 for a
Fight or a summon.

- `plan`: the policy chose recovery.
- `confirm`: the controller intends a target-confirm press. Repeated attempts
  are separate events, not separate actions. Backstop presses after the driver
  clears its plan are not counted here.
- `submit`: the engine consumed the pending user command, observed at
  `GetPlayerTargets`. Raw command/attack and target mask are preserved.
- `start`: normal command dispatch at `ExecCmd`, with the actual attack ID
  after spell folding. Queue latency is separate from menu navigation time.
- `resolve`: the normal command returned from execution, observed at
  `SaveForMimic`. A miss, intercepted spell, or zero-effect action can resolve.
- `drop`: a plan was abandoned before any observed submission, with its reason
  and elapsed frames. `new_plan` can mean speculative replanning during a
  menu handoff; it does not by itself establish lost combat time.
- `unresolved`: a submitted/started action lacked a matching completion before
  battle end, driver replacement, state reload, or run end. An abruptly cut
  log is reported as incomplete by the summary instead.
- `death`: a party member's HP reached 0 (#175), outside any plan's
  lifecycle: the entity, the HP the killing action found them at, the pips
  they held (`bp`) and the party's (`party_bp`), and the killer's slot,
  command and attack bytes. The summary lists these; they carry no plan id.

Whether or not the trace is on, the driver logs the same record as a
`[death]` line and one `[wipe]` line per battle with the party's pips and a
classification ("one-shot early" / "died with N BP banked");
`tools/audit_boost.py` (also run by `audit_fenix.py`) tabulates them over
run logs.

The driver also logs one `[layout]` line per battle once the command window
is up: the type of battle the engine set (`$201F`: normal / back attack /
pincer / side attack) and the target group (`$7ACE`), with the directions
the target cursor crosses by -- every steer press is derived from that
reading (`H.battleLayout`), not from a fixed side.  A steer press that
moves none of the target window's cells twice is not pressed again, and
when no derived direction moves the cursor the driver raises `FIGHT
DRIVER STUCK: ...` (with a `fightdriver_stuck` screenshot); a plan dropped
and re-planned in the same menu state is counted by `H.recoveryCount` and
fails fast past three, instead of re-planning until the party dies.

Submission and completion are engine evidence, not inferred from a disappearing
menu or rising HP. Accepted recovery commands remain queued independently of
new speculative plans for the same actor. Matching is by actor and command,
FIFO among traced accepted commands; exotic cancellation/replacement or
non-normal dispatch paths need further instrumentation before drawing balance
conclusions. Retaliations are not independently traced.

`hp_net` is the four party slots' **net HP change across execution**, not an
attributed healing amount: caps, interception, damage, and counter-effects can
all matter. MP/BP deltas cover the same interval; costs paid earlier at queue
time are outside that interval. Requested and executed IDs/targets are both
retained so folding or target fallback is visible. Frame totals describe each
plan's lifetime and may overlap other actors/animations; do not sum them into
"seconds of battle wasted."

A run with missing outcomes or repeated execution failures is diagnostic
material, not clean balance evidence. A log with no plans proves nothing about
execution reliability. The summary consumes **one run log**, not concatenated
runs with colliding IDs.

Fast recovery-trace and parser checks (the standalone recovery-trace check
needs Lua 5.4 or newer):

```sh
lua tools/tests/recovery_trace_selftest.lua
python3 tools/action_trace.py --selftest
```
