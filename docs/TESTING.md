# Testing policy

Owner-approved, 2026-09-06. This is the canonical testing-method guideline for
OT6 contributors and coding models. It supersedes conflicting older wording
in session memory, coordinator prompts, source comments, and historical docs.

> Start from a legitimately reached state. Advance the game through
> human-executable inputs. Freely snapshot, restore, inspect, and branch
> that state for experiments.

## Legal play, accelerated experiments

“Play like a human” applies to what happens within a played attempt. It does
not require a human-speed test setup, replaying the approach every time, or
using only the game's save points.

- Read emulated memory freely for observation, diagnosis, assertions, menu
  navigation, and precise acknowledgment of inputs and command execution.
- Capture and restore complete emulator snapshots aggressively, including
  mid-battle and inside menus. Restore a coherent machine state (CPU, memory,
  timers, RNG and relevant emulator state), not selected RAM cells.
- Branch one legitimately reached snapshot into many experiments. Compare
  actions, controller implementations, and policies from exactly the same
  starting state. Repeated identical seeds are desirable for controlled A/B
  comparisons; varied seeds and entry states answer robustness questions.
- Fast-forward emulation and use feedback-driven controller inputs. The
  resulting action sequence must be executable through the game's normal
  controls; bypassing menus or injecting commands directly is not play.
- Retain and reuse legitimate checkpoints. A successful explored branch can
  supply a later checkpoint, provided its ancestry and selection are recorded.
  Reachability does not imply a typical or first-try result.

Restoring a snapshot restarts an experiment. Restoring only HP, MP, inventory,
status, a cursor, an event flag, or RNG while retaining the rest of the current
attempt manufactures a different continuation. Such edits, forced kills, and
resources replenished by the harness are not permitted as gameplay evidence.

## Match the evidence to the question

**Execution debugging:** repeat a local checkpoint as often as useful. Inspect
all memory and distinguish plans, button attempts, accepted commands, and
resolved actions. A controller failure is not evidence that combat is too hard.

**Strategy discovery:** explore alternatives and replay branches freely. Keep
the failures and report how a successful route was selected. A discovered
winning continuation establishes possibility, not its success probability.

**Balance and robustness:** evaluate a declared policy from appropriate fresh
attempts and varied states/seeds, retaining all outcomes. Do not splice chosen
successful branches into an apparent uninterrupted clear, first-try win, or
inflated success rate. Test the discovered strategy separately from its search.

**Reading is full power; writing is human (owner, 2026-09-30).** A policy
may read anything: memory, the ROM's data, hidden HP, weaknesses, AI
scripts, encounter tables, what an experienced player would know. It may
act only through inputs a person could make on the controller; any other
write to emulated state is a declared unit-test expedient (see the waiver
list), never part of play. A measured rate describes the policy that
produced it, so say what an informed policy read when you quote its rate.

Cold boots, in-game save/load checks, long-route runs, and uninterrupted clears
remain useful for the properties they exercise. They are not prerequisites for
every local experiment. Name which kind of run supports a release claim.

## Provenance and compatibility

Preserve the original capture provenance: ROM identity, emulator/state format,
producer and ancestor records, and any branch selection. Separately establish
whether the snapshot is compatible with the experiment consuming it.

A change to logging, assertions, or controller policy does not by itself make
a legitimately reached snapshot illegitimate or require replaying its ancestry.
Changed ROM code/layout can invalidate a machine snapshot. A verified complete
battery save loaded through Continue can be a suitable cross-build entry point
when its persistent layout remains compatible; test that compatibility rather
than assuming it.

The Ninja graph and stamp checker implement that separation. Each generated
fixture's stamp records the ROM it was captured on (its identity: the ROM
with its version fields masked, `tools/build/rom_version.py`, so the release
commit's VERSION bump alone stales nothing), its generator's own
signature, the emulator build it was made with (the commit
`tools/mesen/EMULATOR` pins), its artifact and ancestor bindings
(compatibility), and the signature and per-file hashes of the shared harness
sources that produced it (provenance). A fixture is stale when the ROM, the
emulator pin or its generator changed or a binding fails; a change to the shared harness sources alone is reported as
provenance drift and regenerates nothing. A stamp written before ROM identity
was recorded stays on the older conservative whole-signature rule until its
fixture is regenerated, or until `compose.py --adopt-stamps` proves the
missing lines from the tree's own records (the current sources still hash to
the recorded signature, the artifact verifies, and ninja's build log shows
the ROM copy-if-changed step last ran before the generate edge with its copy equal
to the current ROM) and appends them; no ROM identity is invented for it,
and a fixture the records cannot prove is refused. This describes
the implementation, not an additional owner restriction. Improve
dependency/compatibility handling when needed; do not forge stamps, discard
provenance, or silently disable checks. Use `H.requestSaveState`,
`H.requestLoadState`, `H.saveState`, and `H.loadState` for coherent
snapshots, and the versioned SRAM checkpoint path for battery saves. Prefer
these existing supported paths during iteration.

### What each build target counts as

The graph plays the game once from power-on (#363, docs/TOOLING.md "One
play from power-on, and cuts"): each leg boots what the run before it made,
and at a save point it Continues the battery that run saved and the build
captured, never an older tracked copy.

- **`ninja`** (bare) is qualification: every generated state on that one
  line from power-on, every suite, audit and selftest, all on the tree's
  ROM and emulator pin. A green `ninja` from a clean git tree is merge and
  release evidence. A state played under an older test library on the
  same ROM, generator and emulator pin counts (provenance drift, above):
  a library-only change re-runs the suites and replays no state. Nothing
  else bounds how old that play is: it was last replayed at the last
  change to the ROM, the emulator pin, a generator it reaches, or
  `tools/tests/replay.txt`.
- **`ninja release`** is `ninja` plus the release preflights, among them:
  every state was played under the release's own library (no provenance
  drift, `compose.py --play-current`; the remedy is a dated line in
  `tools/tests/replay.txt`, one replay of the line), and the drift gate:
  every tracked checkpoint is byte for byte the save the qualified play
  made (re-cut with `checkpoint_drift.py --recut`, which replays nothing).
- **`ninja quick`** is a development lever, not evidence of any kind for a
  merge or a release: each leg after a save point boots the tracked
  checkpoint, a save an older build's play made, so a branch that changed
  the ROM hears from its late suites without waiting for the line. A
  quick failure is worth reading; a quick pass is not qualification.
- A suite run by hand, a lab or a sweep is evidence for the question it
  was run to answer (see "Match the evidence to the question"), with the
  boot it names. A lab or sweep boots the graph's own captures: the
  `build/states/` state, or the `build/checkpoints/<key>` capture the run
  before it made, never a tracked save, which is a copy an older build's
  play made and may have drifted (#480). The `-- @checkpoint` and
  `OT6_SRAM_CHECKPOINT` lines name the capture for the same reason.

A branch that changes play lands with its replay scoped and its tracked
saves re-cut (a library change that alters play bumps
`tools/tests/replay.txt`, since a library edit alone replays nothing):
replay from the earliest section the change can reach, then
`checkpoint_drift.py --recut` exactly the keys that moved, quoting the
`checkpoint drift` lines before the re-cut and after it ("none") in the
landing's evidence. `python3 tools/tests/lib/downstream.py <leg>` states
the scope: the states downstream of the leg, the tracked keys they cut, the
suites that boot them, and the `--recut` line (docs/TOOLING.md "Landing a
play-changing branch").

Evidence must outlive the tree it was produced in. Write evidence you will
cite under `build/attempts/<branch>/` and cite it by that path. In an agent
worktree, `tools/worktree-setup.sh` makes `build/attempts` a link to the
main tree's, so the file lands in the main tree as it is written and the
cited path is the same in both trees; nothing needs copying when the
worktree is removed. Scratch output (`build/lab/`, `build/sweeps/`) stays in
the worktree; for anything cited from there, run `python3
tools/retain_evidence.py <worktree> <branch>` before `git worktree remove`
and cite the retained path. A citation whose log was lost says so at the
citation rather than dropping the number.

## Tests that survive any draw

A fight's in-battle randomness starts from the game clock's frame
(InitBattle: `lda $021e / asl2 / sta $be`), so there are few starting
seeds, and different waits or seed shifts often land on the same one
(shifts 4k+2 and 4k+3 share a frame; `BattleLoop` also advances `$be`, so
a seed alone doesn't fix the fight). Count a fight's outcomes by distinct
battle key (`$be` at the open plus the formation), not by runs: repeated
keys aren't independent draws, and a sweep that reports "N of 60" usually
covers fewer distinct fights. Varying the encounter history (K encounters
used up) remains the main way to vary what the party meets.

A test, generator or driver must cope with every encounter, formation and
draw the game can deal at its point in the route, not the one its fixture
happens to hold. Every ROM change regenerates the fixture chain, and with it
the RNG, the encounter history, levels, MP and what earlier fights taught or
inflicted. Derive choices from the fixture's live state and the ROM's data;
assert the true precondition early, with a message that names it. A
precondition the fixture holds only by its play's luck (who wears which
relic, a level, an MP pool, the first battle's formation) is staged or
topped up by the suite itself; four suites broke on that in one week
when upstream play moved (field_relicspare, battle_thief,
battle_zombiecure and the tomb's Setzer suites, 2026-11-03). No
hardcoded formation ids, draw indices, "the Nth battle", levels, or
knowledge an earlier fight happened to produce. Take a baseline at the
moment the property under test begins, and attribute a change (an MP
charge, a hit, a revive) to the action that made it rather than to the
first change seen.

A seed shift does not re-draw encounters. `OT6_SEED_SHIFT` moves in-battle
RNG only. When an encounter comes and which formation it is are fixed by
the fixture: by the WRAM counters at `$1fa1`-`$1fa5` in a savestate, and on
a Continue by SRAM's random seed `$307ff1`, which the load advances and
copies into all five counters (the formation pick then advances once per
encounter). So replays and retries from one fixture meet the same
formations. To vary the draw, use up
encounters before the body (fight or run them), not idle frames or seeds.
Budgets for "within N encounters" come from the map's decoded pool odds, not
from one run.

A leg's dependencies come in two kinds, sorted by who can satisfy them.
A **hard** dependency only an earlier leg can supply: a character who
joined, a unique item, a story flag, enough gil. The leg asserts it at its
start, with a message that names the upstream leg that should have
supplied it (`gen_wor_tritoch`'s armForFire guard), so a lost dependency
fails where it is needed, not three legs later. A **soft** dependency the
leg can fix the way a player would: fewer Potions than expected, a buyable
weapon, low HP or MP. The leg tops those up itself in its own segment (a
shop, field care; the Tzen Sabre buy) and asserts only what it cannot fix.
Each new assert ships with a negative: a boot without the dependency goes
red.

The canon playthrough, the line from power-on, is the middle path: what a
competent player does on the way, not the most thorough one. A hunt for
coverage (every formation, every drop, a level more than the route needs)
goes on a branch leg that nothing boots, or rides a grind the route already
does and stops at that grind's own level target, so the line's play, and
every save downstream of it, does not move for the hunt.

A step runs as a frame starts, and the game does not stop there: the battle's
main loop and even its NMI can be in the middle of their work. So read a value
where it is known to be written, not some frames after the thing that leads to
it. Wait on the value itself, or read in a callback at the routine's return
(`H.afterActionEnd` for what an action's end charges or gains). When one cell
tells you to look at another, wait for both. Read sprites from OAM, which is
what the screen shows, not from the game's buffer. `tools/slow_nmi.py` runs the
suites on a ROM whose NMI is a little longer, which turns a read that is only
just in time red ([TOOLING.md](TOOLING.md#a-longer-nmi)).

A new or changed test is ready to merge when its evidence shows:
1. the old version failing where the draw or history moves (when fixing
   fragility), by varying encounters, not only seeds;
2. the new version passing across those variations;
3. a negative control or mutant proving each changed assertion can fail
   (a price off by one, the rule switched off, the reviver dead);
4. no widened timeout, re-rolled seed, weakened or log-only assertion
   standing in for the property.

## Synthetic mechanism tests

Explicitly isolated mechanism tests may retain declared state-write waivers
for fault injection or synthetic setup. They establish the narrow property
under test, not legal play, balance, or ordinary player experience. They may
produce isolated unit fixtures, but those fixtures and their descendants must
never enter the legitimate gameplay/checkpoint history. The waiver registry
is not a ban on complete snapshot restoration and is not a mandatory countdown
to zero. This policy adds no authorization to fabricate gameplay state.

See [the harness guide](../tools/tests/README.md) for commands and
[headless play](playing-headless.md) for navigation and checkpoint mechanics.

## Scripts that stay in the tree

A script stays in `tools/tests` only if it is a measuring instrument
someone will run again, and qualification proves it still composes and
starts. A one-off probe or lab answers its question and goes: its
findings belong in the commit message that deletes it (and in the design
doc where they are used), and git history keeps the script. Future work
takes its context from the design docs, the suites and the library, which
qualification keeps true, not from old experiments.
