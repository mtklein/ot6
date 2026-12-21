# WoR bosses, boss by boss

Scope: every boss and event fight of the World of Ruin, from the Figaro
Tentacles to Kefka, in the order the automated line meets them. It is the
World of Ruin counterpart of [bosses-wob.md](bosses-wob.md) and assumes
that document's boss contract. Issue #561. It began as a survey that
changed no ROM byte; **units A, B, C and D of its build order are now built**
(section 1.3: the cancel, the lit-fuse mark, and the fuses of Atma, the Gold
Dragon and Kefka, with the World of Balance's AtmaWeapon; section 1.5: the
Tentacles, Dullahan, Phunbaba's second visit, Chadarnook, Umaro and Tritoch,
with the release and the denied buff; section 1.6: the Storm, Ice and Red
Dragons, with the growing gauge). Section 7.1 settles what each boss of
units E to J gets: five get one thing each, the rest stay vanilla; units E
and F are built (blocks 13 and 18). Each block says what is built, what the vanilla script
offers as a wind-up, and what is proposed.

The owner's rulings on the contract (2026-11-23), written into
bosses-wob.md's contract and assumed below: after a cancel the trigger is
earned again; an announced move always fires unless a break cancels it,
and any roll is made before the announce ("don't announce anything that
won't happen. however, okay to make a roll before that to determine
whether or not to do the whole sequence"); Kefka's telegraph is Goner
("sounds well integrated with the game"); and a break releases whatever
the broken body holds ("definitely breaking a tentacle should free a party
member. if possible same for enemies that swallow party members
temporarily").

Owner's direction for the survey (2026-11-23): "carefully designed boss
fights sounds like the right place to focus. every boss should be
interesting and ideally distinct. telegraphed big moves that a break
cancels sounds right out of octopath." So each boss also gets a **hook**:
one line saying what makes its fight different from every other boss in
the game. Hooks come from the vanilla script first, and from Octopath's
vocabulary only where vanilla offers nothing.

Source lines are cited as `file:line` at f3f644c7 (`ai_script.asm` is
`ff6/src/battle/ai_script.asm`, `ot6_hud.asm` and `ot6_break.asm` are in
`ff6/src/battle/`, `battle_main.asm` likewise). Play is cited as
`build/states/<leg>.log:line`: the main tree's logs of the line played on
2026-11-22 (ROM identity `bb39e5e3d1e2`, `build/states/wor_falcon.stamp`).
One fight a boss is one draw, not a rate; where a route document measured
a rate, its section is cited. The raw lines behind every play number here
are collected in `build/attempts/wt/v051-bosses-wor/raw_lines.md`
(made by `rawlines.py` beside it; `evidence.sh` regenerates the ROM-side
files). "Not measured" means no log shows it.

## 1. The contract in the World of Ruin: what is built

Read from the source before anything was proposed.

- **Every WoR boss has an authored shield row.** `Ot6ShieldTbl`
  (`ot6_hud.asm:2001`) holds a row for each body in section 6 of
  wor-coverage.md and for the final battle (`ot6_hud.asm:2700-3510`). No
  WoR boss has an `Ot6ElemAddTbl` row: that table's three WoR entries are
  the L.20 Magic, the L.70 Magic and the Phase (`ot6_break.asm:297-306`),
  so every boss's elements are vanilla's.
- **No AI script is changed, for any boss in either world.**
  `ai_script.asm` has one commit, the flatten that brought the disassembly
  in (`git log -- ff6/src/battle/ai_script.asm`: `fba50e7f`), and no line
  of it mentions OT6.
- **No telegraph was built, in either world, when this was surveyed**
  (section 1.3 says what is built since). The word appeared in the ROM
  source once, in a comment about Diamond Dust (`battle_main.asm:7084`),
  and in no test or tool.
  bosses-wob.md's telegraph lines ("he giggles and frost crawls the
  ground") are design text; two of its blocks already say so (Rizopas:
  "Nothing about it is a telegraph the AI script honours",
  bosses-wob.md:519-521; Nerapa: "is not in the script", :1150-1151). The
  one WoB fuse a player sees is vanilla's own: AtmaWeapon's "Vast energy
  focused", two glowing turns, then Flare Star (`ai_script.asm:5179-5196`).
- **What is built is the other half of the contract**: a Broken monster
  takes no turn (`Ot6Gate`, `ot6_break.asm:1945`; `Ot6BrokenTurn`, :2302),
  makes no counterattack (`Ot6MayAct`, :1994), and still plays the story
  blocks of its counter with their attacks taken out (`Ot6RetalStory`
  :2111, `Ot6AIBlockStory` :2153, `Ot6AISkip` :2208). The suites are
  `battle_brokendeath`, `battle_vargas`, `battle_ultros1`,
  `battle_ultros4`, `battle_stophead` and `battle_kefka`.

### 1.1 What a break did to a vanilla fuse (before unit A)

Measured since, on the ROM the survey read (f3f644c7), by the fuse suites
run as labs with the cancel's asserts off
(`build/attempts/wt/v051-fuse/measure/`): in all four fights the break
delayed the move and no more. AtmaWeapon's Flare Star and Atma's Ultima
came on the boss's second turn back, the Gold Dragon's Bolt 3 and Kefka's
Goner on the first, none with a new line ("the break DELAYED the fuse",
one line a log). Three Fights on a Broken Gold Dragon took its count from
2 to 5 and lit the charge inside the break (golddrgn.log: "the cells at
recovery: 07 313B 05 01 0 (at the break: 07 313B 02 00 0)"). The reading
below stands, with the one correction marked.

A monster's turn runs its script from the top (`ExecMonsterAction`,
`battle_main.asm:489-509`). `wait` ends the turn and saves where the next
one resumes: the resume address in `$3d0c,x` and the index of the block it
stopped in, in `$3240,x` (`AICmd_fd`, :4417; the reload at
`NextAICmd`, :4487-4503). `end_if` and `end` store `$ff` there, so the next
turn starts its block from the top (`AICmd_fe`, :4428-4432).

A Broken monster's turn is emptied before its script runs
(`Ot6BrokenTurn`), so neither cell moves. Three consequences, read from
the source and **not measured live**:

1. **A break delays a script fuse; it does not cancel it.** AtmaWeapon
   Broken between its two glowing turns resumes at the second glow when it
   recovers. The contract says the opposite ("the charge does not resume
   when the boss recovers, and has to be started again",
   bosses-wob.md:14-17).
2. **Timers run through a break.** The battle and monster timers count
   every 16 frames for every body present (`GlobalCounter_01`,
   `battle_main.asm:15792-15806`), Broken or not; a timer condition reads
   half the count (`AICond_0b`, :4871-4876), so `if_monster_timer 40` is
   about 1,280 frames, less than a break's 2,159 (DESIGN.md "Break"). A
   timed move is due on the boss's first turn back.
3. **A hit counter stops or runs by what else its block holds.** A counter
   block with a story command (a `dlg`, a monster entering or leaving)
   runs while its monster is Broken, attacks removed; any other counter
   block is skipped whole (`Ot6AISkip`). So hits landed in a break window
   do not count toward Dullahan's, Atma's, the Goddess's or the
   Poltrgeist's counters, and do count toward the Gold Dragon's (its
   block holds `dlg $73`), Doom's (`dlg $88`) and the demon Chadarnook's
   (`show_monsters`).

One reading correction that moves several counts by one:
`if_battle_var_greater v, n` is true at **n or more**, not above n
(`AICond_0d`, `battle_main.asm:4884-4889`: `lda $ee / cmp $3a2f`, carry set
at or above). **Measured since, and the count is one more than that
reading gave**: a script's variable commands are queued like its attacks
and run after the script has been read, so a condition in the same block
reads the variable before that run's own `add`. A tally that says "n or
more" after an add is met by the run after the nth: Atma charges on the
**thirteenth** counted hit (`battle_atma`: "the tally climbed from 0 to
13"), the Gold Dragon on the **fifth** Fight (`battle_golddrgn`: "the
count climbed from 0 to 5"), and the demon Chadarnook leaves on the **fifth**
hit (`battle_chadarnook`'s counted case, v0.58). Dullahan's test is in his
turn's script, not his counter's, so every add has run when it is read: his
line comes on his first turn with **eight** counted (`battle_dullahan`: his
turn 9 read 7 and said nothing, his turn 10 read 8 and spoke).

### 1.2 How a telegraph is built

Four pieces, all built by unit A (section 1.3); this is the survey's plan
for them, kept for the reasons.

1. **The fuse block, in the boss's own script, in vanilla's idiom.**
   AtmaWeapon's block is the pattern: a condition, a `dlg`, a glow,
   `wait`, the trigger cleared, the move, `end_if` (vanilla cleared it
   after the move; unit A put the clears first, section 1.4). Six WoR scripts already
   hold one (section 2's "vanilla" telegraphs). The announce rides on a
   turn the boss already takes, so its number of attacks does not change
   (open question 3).
2. **Room for the scripts.** The script block is a fixed `$3950` bytes
   (`ai_script.asm:22`, closed at :8176) and the built ROM leaves fewer
   than ten free (`build/attempts/wt/v051-bosses-wor/ai_block_free.txt`:
   "trailing $ff run: 9 bytes", "highest script pointer $3946 of $3950").
   A `dlg` is 3 bytes, a glow 4, a `wait` 1 (`AICmdSizeTbl`,
   `battle_main.asm:5147`). The block has to move: every read of it is
   long-addressed (`lda f:AIScript,x`: `battle_main.asm:4381, 4405, 4407,
   7805`; `ot6_break.asm:2063, 2084, 2095, 2124, 2166, 2180`) and the
   pointer table holds offsets from the label (`ptr_tbl AIScript`,
   `ai_script.asm:14`), so the `ai_script` segment can load in bank F0
   (`ff6/cfg/ff6-en.cfg:105`, :23) with a larger block.
3. **The lines.** Battle dialogue has 256 slots and 115 of them,
   `$8D`-`$FF`, read "Wait a minute!" (`ff6/src/text/monster_dlg_en.json`;
   `ai_block_free.txt`). A line of fourteen characters or fewer costs no
   text space.
4. **The cancel.** Where a break starts (`Ot6Chip`, `ot6_break.asm:749`;
   `Ot6ClassChip`, :916; the Break spell, `ot6_breakspell.asm:132`), store
   `$ff` in `$3240,y`: the boss's next turn starts its block from the top,
   as after any `end_if`. That restarts a script fuse at its announce.
   For a fuse whose trigger lives in a variable or a timer, a small table
   by species names what the break also clears (a monster switch mask, a
   battle variable, the monster timer). Whether the trigger is cleared is
   open question 1.

The survey expected the HUD to take no part ("Telegraph must be
data-authored", floating-continent-route.md:499-502: the per-frame hook
had no cycles to spare). The lead asked for a sign on the shield line, and
it costs one byte test a frame in a battle with no fuse boss (section 1.3).

### 1.3 What unit A built

`ff6/src/battle/ot6_fuse.asm` (#561); DESIGN.md "Break system" has the
rule in one paragraph.

- **The cancel.** `Ot6FuseTbl` holds one row a fuse: the species, where
  its script resumes while the fuse is lit (or, for a fuse a counter arms,
  the battle switch that is set), and what a break clears. Every take that
  empties a last shield ends in `Ot6HitBroke` (the element and class
  chips, OT6's Break, Filch, Bum Rush, Cleave's strip), and that calls
  `Ot6FuseCancel`: for a lit fuse, `$ff` into `$3240,y` and the row's
  clears. A break while no fuse is lit changes nothing.
- **Earned again.** Each row leaves the script where its own move's last
  commands would: Atma's switch and tally cleared (thirteen hits again),
  the Gold Dragon's switch, turn count and Fight count (five Fights
  again), AtmaWeapon's two switches (its rotation's four turns again),
  Kefka's two battle switches (his HP arms him, so he says the line again
  on his first turn back and Goner needs the turn after it).
- **Hits on a Broken boss wind no fuse.** A counter that only counts was
  already skipped while its monster is Broken; the Gold Dragon's was not,
  because its block speaks a line and a `dlg` made it a story block. A
  fuse's announce is no story now (`Ot6FuseLineTbl`).
- **An announced move always fires.** None of the four vanilla fuses rolls
  between its announce and its move (each move is one attack); `battle_fuse`
  checks every row for it. For telegraphs still to be written there is a
  roll condition, `if_roll <chance in 256>` (AI conditional `$0a`,
  vanilla's unused second "never"). It belongs on the block that arms a
  fuse, a turn before the announce, never on the fuse block: a block's
  conditions are tested again on the turn it resumes.
- **The sign.** While a fuse is lit a yellow **!** stands in the cell
  before the boss's shield emblem, the cell Shadow's dagger and knife use
  (by turns with them, about half a second each, when the boss is also
  Slowed or Stopped). It appears with the announce and goes when the move
  is queued or with the hit that breaks the boss. Screenshots:
  `build/attempts/wt/v051-fuse/shots/`.
- **Room.** The AI script block and its pointer table load in bank `$F1`,
  the block `$6000` bytes (vanilla's `$3950` had under ten free); about
  9,900 are free. `build/attempts/wt/v051-fuse/move/what_moved.txt` shows
  the move byte for byte.
- **The idiom and its worked example.** The fuse block in vanilla's idiom
  is written out at the top of `ot6_fuse.asm`. The CzarDragon's script,
  which no battle deals, carries the example: a clock and a roll arm it on
  an ordinary turn, "CzarDragon draws breath!" (battle dialogue `$8D`, the
  first free slot) announces it on the next, Flare Star follows, and a
  break in between clears the switch and restarts the clock. A new
  telegraph is that block in the boss's script, a label after its `wait`,
  a line in a free slot, and a row in `Ot6FuseTbl`.
- **A release fits the table.** The row's flags have room for "a break
  frees what this body holds", applied at every break, lit or not. The
  release itself is what Discard does (`TargetEffect_44`,
  `battle_main.asm`): four stores on the holder and the member its `$3358`
  names. Built by unit B (section 1.5, `OT6_FUSE_RELEASE`).
- **The suites.** `battle_fuse` (the table against the built scripts, the
  block's home, no roll after an announce, the worked example on a staged
  formation), `battle_atmaweapon`, `battle_atma`, `battle_golddrgn`,
  `battle_goner`. Each boss suite plays its battle three times from one
  snapshot: unbroken (the line, the **!**, the move on vanilla's turn),
  broken in the fuse (the cancel, the **!** gone with the hit, no move on
  the turns back, the trigger earned again in full, then the move after
  the second announce), and broken outside it (nothing cancelled, the
  trigger's cells untouched, Fights in the window counting for nothing).
  `battle_fuse` also breaks the CzarDragon in its fuse with LOCKE's
  Filch, and `battle_atmaweapon` breaks AtmaWeapon in its fuse with
  TERRA's Break spell: both take the last shield through
  `Ot6TakeShields`, entered with 8-bit index registers. They are
  mechanism tests: the gauge is staged for the breaking action and HP is
  held.
- **The driver.** The fight driver reads the same lit bit the **!** is
  drawn from and, when the member whose turn it is can take the boss's
  last shields with a Fight, makes its planned attack that Fight
  (`Driver:fusePlan`). It does not yet hold a last shield for an
  announce, or work a full gauge down inside a fuse. On the line played
  on unit A's ROM (the gate at c44f23b2, `build/attempts/wt/v051-fuse/gate-c44f/`)
  no fuse lit in any of the four fights: the legs' logs hold no `[fuse]`
  line, and the party won each before its boss announced (AtmaWeapon 7,610
  ticks, Atma 7,087, the Gold Dragon 3,727, Kefka 14,506; 6,907, 6,611,
  4,019 and 17,138 on the survey's line, whose play upstream differed). So
  the line does not exercise the cancel; the suites do. Whether a party
  that meets the announce breaks the boss in time is each unit's lab
  (turns to break against the fuse's length).

### 1.4 For the next units

What unit A's review (#561) found that every authored telegraph has to
respect:

- **The clears come before the move.** In the turn that fires, the
  trigger's clears (switches, variables, `reset_monster_timer`) are
  queued before the attack, as the Gold Dragon's vanilla block has them.
  The fuse stops being lit once the firing turn's script has been read;
  a break that lands after the move and before a clear queued behind it
  (a party member's counter to a physical finisher) purges the clear with
  the rest of the turn (`Ot6BrokenTurn`) and no cancel runs, so the boss
  would announce again with nothing earned: the move twice.
  AtmaWeapon's and Atma's vanilla fire turns had their clears after the
  move and were reordered; `battle_fuse` checks the order for every row,
  and the `fuse_old_order` mutant is red there.
- **Lit ends when the firing turn's script is read**, not when the move
  lands. A break during the move's own animation cancels nothing.
- **A row's masks are battle-wide where the cells are.** The battle-switch
  mask (`$3eb0`) and the battle variable 3 flag clear cells every body
  shares, and a switch row (lit by a battle switch) lights every body of
  its species. A species that comes in twos, or shares battle switches
  with its partners, needs its own reading before it gets a row.
- **`mkeep` ANDs the whole `$3dac` byte**: the monster variable and the
  monster switches are one byte, so a row that clears a variable clears
  the switches with it, and one that keeps a switch must keep its bit.
- **Read the earlier blocks and the fuse block's conditions by hand.** An
  earlier block of the turn script whose conditions hold on the move's
  turn takes that turn instead of the resume; a non-roll condition on the
  fuse block (an HP line a heal can cross back) is tested again on the
  move's turn and can drop an announced move. `battle_fuse` pins each
  row's blocks to a reading written beside them (`HAND`), so a new row
  fails until its unit reads its own. Kefka's two HP lines are the known
  case: they flip back only if the party heals him across the line
  between the announce and Goner, and that is not guarded.
- **Guardian's "Vast energy focused" and its Wave Cannon count are not
  fuses as written**: each announces and fires in one turn
  (`ai_script.asm`, the Guardian's switch 3 and 4 blocks), so there is
  nothing to break between them. A telegraph for him needs a `wait`
  between the line and the move.
- **Anything called from `Ot6BgHud_ext` must leave B (the high byte of
  A) zero.** A dirty B there crashed the battle (`Ot6FusePoll` clears it
  after `Ot6FuseLit`'s word loads).

### 1.5 What units B and C built

wt/v052-tg-wor1 (#561): six bosses' telegraphs (blocks 1, 2, 4, 8, 9 and
11, each with its **Built** paragraph and its suite), and two flags in
`Ot6FuseTbl` (`ot6_fuse.asm`), its last free ones:

- **`OT6_FUSE_RELEASE`: a break frees what the body holds.** Every break of
  a body with such a row, lit or not, runs `Ot6FuseRelease`: if the body's
  `$3358` names a member, the body's own Discard on that member is queued as
  a counterattack (`Ot6QueueDiscard`) and runs once the breaking action is
  done, though the body is Broken: vanilla's stores (the holder's seize
  target and the member's seize attacker `$FF`, the holder's switch 7 clear,
  the member's bit back in `$3403`) and vanilla's animation, which carries
  the member's sprite back to its place. The first cut made the four stores
  at the break, and the freed member, acting again, stood drawn in the
  Tentacle's grip (the review round's screenshots,
  `build/attempts/wt/v052-tg-wor1/r2/shots/before_fix/`; after the fix,
  `.../r2/shots/`). The member's turns are the game's own from there. The Tentacles' rows carry it (block 1); no other
  body of this unit holds a member. The Zone Eater's Engulf ends the battle
  and is no hold (section 5).
- **`OT6_FUSE_SETB0`: a cancel can take a buff for the fight.** A cancel of
  such a row also sets battle switch 0, which is Umaro's vanilla "cherry
  eaten" switch, so a break in his fuse is the cherry gone (block 9;
  question 1's answer, "earned again", read as its own example: "Umaro's
  cherry gone").
- **An announce that does not wait in its own block.** Where the block that
  notices the trigger has conditions that can flip between the announce and
  the move (a member's Slow, Umaro's HP line and the cherry fed him,
  Phunbaba's HP line), the announce sets a switch and waits, and a block
  placed first in the script, conditioned on that switch, takes the move's
  turn. Nothing follows the announce's label but its `end_if`: `battle_fuse`
  and `check_fuse_immune` find the fire block (the earlier block conditioned
  on the switch the announce sets) and read it -- its move, its conditions
  and picks for any roll, its clear of that switch before the move -- and
  `battle_fuse`'s `HAND` reading of each such row says so. (The first cut
  left a copy of the move after the label, never reached, for the checkers to
  read; the review round took the copies out: a check must read the block
  that runs. Mutants: a roll planted in Umaro's fire block and Phunbaba's
  clear moved behind his breaths are red in `battle_fuse`, and a Fire planted
  in a Tentacle's fire block is red in `check_fuse_immune --selftest`.)
- **`if_seize_free`: one body a member.** A new AI conditional (`$00`,
  vanilla's unused "never", which no script used; `Ot6SeizeCond`). At a
  Tentacle's announce it continues only if the seat's member can be held
  (present, standing, not dead, stone, a zombie, out of the fight or held
  already: `Ot6SeatHoldable`) and no other standing body that seizes has
  claimed the seat, and then claims it at once (the body's monster switch for
  the seat, set as the turn's script is read, so a body whose turn is read
  next sees it before the announcing turn's commands run). A body that dies
  with a claim claims nothing (the test skips it). At the fire block it
  continues only if the member can still be held; if not, the claim is
  dropped and the turn reads on to the rotation. And the HUD's poll snuffs a
  lit Tentacle's fuse the frame its member can no longer be held
  (`Ot6SeizeFell` -> `Ot6FuseSnuff`): the mark goes out and no Seize follows,
  the one cancel that is not a break, as the body's own death is the one
  loss. The first cut had no claim: several bodies announced on one Slowed
  member, the first Seize held, and the others' announced Seizes did nothing
  (a held member is masked out of targeting by `$3403`): announces of moves
  that could not happen (the review's blocker).
- **Phunbaba's turn fuse, denied by any break.** His second visit (block 4)
  announces on his turn and breathes on his next, the fire block first; his
  row carries `OT6_FUSE_HOLD` (the Whelk's first, until the owner's ruling of
  2026-11-28 made that fight vanilla's again), so every break of him, lit or
  not, sets battle switch 0 (the breath denied for the fight) and clears
  switch 1; his counter ends the battle at his line only once it is denied.
- **The suites' landed case.** Each of the six suites plays one case with
  nothing staged and nothing held (`M.fuseLanded`; the Tentacles' and
  Phunbaba's own): the boss's HP is the game's, the party's own Fights earn
  the trigger (`M.quietArm`: the members whose hands chip nothing on the
  boss's row, so nothing of the case's own breaks it), and the move is seen
  to land. The staged cases then hold HP in a band the landed case did not
  play. `battle_tentacles4` plays the Tentacles' seat 4 with four seated (the
  formation staged from Kefka's Tower: no four-member party meets them on the
  line).

### 1.6 What unit D built

wt/v052-tg-wor2 (#561): the Storm, Ice and Red Dragons' telegraphs (blocks
6, 7 and 14, each with its **Built** paragraph and its suite:
`battle_stormdrgn`, `battle_icedragon`, `battle_reddragon`), three rows of
`Ot6FuseTbl`, and one new mechanism:

- **A gauge that grows** (`Ot6GrowTbl`, `Ot6GaugeGrow`, `ot6_break.asm`):
  a species in the table comes back from each break's recovery with the
  table's step more shields, to its cap, and stays at the cap. The growth is
  made in `Ot6Tick`'s restore and nowhere else, one instruction before the
  count is set to the maximum, so the count the HUD draws (`Ot6ShownGauge`
  reads the count) is the new maximum from the frame the break ends; a break
  Still Life holds on grows nothing until it really ends. The maximum is
  battle-only state, seeded at every battle (`Ot6SeedShields`): no save holds
  it. Every cap is under 64 (the gauge byte's bit 6 is the HUD's dead flag;
  `battle_stormdrgn` reads the table), and a maximum at or above its cap is
  left alone. Only the Storm Dragon has a row (10, 12, 14). The first cut
  compared the body's offset as a 16-bit word and hung every recovery in the
  game: `DecCounters` runs `Ot6Tick` with 8-bit index registers
  (`build/attempts/wt/v052-tg-wor2/dev/gen_wor_storm-brk-hang.log`).
- **The roll on the arming turn, CzarDragon's way.** The Storm and Red
  Dragons' moves were one pick in three in vanilla; a roll of 85 in 256
  (`if_roll`) on the turn that arms the fuse keeps that share, and the fuse
  block (the script's first, conditioned on the switch the arming sets)
  announces on the next turn and fires on the one after, so nothing rolls
  between the line and the move. Each move now comes only announced, never
  more often than vanilla's and never sooner.
- **A fresh clock after a cancel.** The Red Dragon's clock (its monster
  timer) counts while it is Broken, and a break outlasts a 40-count clock,
  so clearing the timer at the cancel would have the burst due on its first
  turn back. Its row sets battle switch 0 at the cancel (`OT6_FUSE_SETB0`)
  and its script's first block, conditioned on that switch, restarts the
  clock on its first turn back.
- **Armed by a status** (the review round's, the Ice Dragon's freeze and
  thaw): four arming blocks, a seat each, `if_status_set CHAR_SLOT_n, FROZEN`
  in the Red Dragon's Eraser idiom, set the switch the fuse block (the
  script's first) waits on; the fuse block reads the switch alone, so a thaw
  after the arming changes nothing, and a thaw before the dragon's turn arms
  nothing.
- **The Ice Dragon immune to Berserk and Mute** (`MonsterProp` splice,
  `battle_main.asm`; `check_fuse_immune`): Absolute 0 costs 20 MP. The Storm
  and Red Dragons were immune already.

The dying-attack rule (question 4) is not in this unit: the Ice Dragon's
dying Surge is vanilla's.

## 2. Hooks at a glance

"Vanilla" in the telegraph column means the announce is already in the
script. Shields are today's; an arrow is a proposal (section 3).

| # | Boss | Hook | Telegraph | Shields |
|---|---|---|---|---|
| 1 | Tentacles x4 | Hostages: a Slowed member is Seized and is out of the fight until its holder is Broken or dead; each body drinks a different element | Entwine (Slow); "It coils to seize!" -> Seize on that member, the body's next turn. **Built** | 5 each |
| 2 | Dullahan | The hit counter: every blow that lands outside a break winds the frost; eight wind it | "Its blade rimes over!" -> Absolute 0. **Built** | 10 |
| 3 | Presenter and its head (the tomb's chest) | The Narshe Whelk grown: the shell is the wrong answer. The same hook on purpose, a callback | a hit on the shell -> Giga Volt (vanilla counter; stays) | 0 / 6 |
| 4 | Phunbaba, the two visits | He ends the fight himself at an HP line. Crossed while Broken, the second visit ends without BabaBreath and nobody is blown out | "He fills his lungs!" under 20,480 HP -> BabaBreath x2 on his next turn; any break denies it. **Built** | 4 / 5 |
| 5 | Phunbaba, TERRA's fight | The roster is whoever BabaBreath left, and her Trance is the key | none proposed | 12 |
| 6 | Storm Drgn | The gauge grows (Octopath): 10 at the open, two more after each break, to 14 | "It swallows the wind!" -> Cyclonic, a roll of one in three a low rotation. **Built** | 10 growing to 14 (was 14) |
| 7 | Ice Dragon | Freeze and thaw: N. Cross freezes members, and fire, its weakness, is also the thaw | a Frozen member arms it; "The air goes still!" -> Absolute 0; a thaw in time arms nothing. **Built** | 6 |
| 8 | Tritoch | It answers the command, not the hit: any skill command draws Cold Dust on its user, fire draws Rasp, plain Fight draws nothing, and defence 254 makes Fight a chip and nothing more | "Frost climbs the cliff!" -> Ice 3. **Built** | 10 |
| 9 | Umaro | The recruit's audition: he Jumps at the third spell, Tackles at fire, and under 10,240 HP eats a Green Cherry | "He digs out a Green Cherry!" -> the cherry; a break denies it. **Built** | 6 |
| 10 | Pugs x3 (Umaro's cave's chest) | A tug of war: each Pug steps forward every turn and stabs when it arrives; three Fights knock it back; a spell draws Pearl | stays vanilla: the steps forward -> Knife | 4 each |
| 11 | Chadarnook | Two bodies in one frame: the demon stands for five of the party's hits or 40 counts; bank on the goddess, spend on him | "The paint runs!" -> the swap. **Built** | 0 / 6 |
| 12 | White Drgn | No weapons and no weakness: in the tower only the Break spell opens it, and every spell cast draws Dispel on the party | stays vanilla | 6 |
| 13 | MagiMaster | Every hit re-rolls his wall and a break freezes it; his death is Ultima | none; his MP can be drained, and he falls at zero. **Built** | 8 |
| 14 | Red Dragon | A clock, not a counter: every 40 counts a fire burst on the party, whatever the party does; a break in the fuse buys a fresh clock | "Its scales turn white!" -> Flare Star, a roll of one in three a clock. **Built** | 8 (was 6) |
| 15 | Doom Gaze | The hunt: he flees on his third turn and keeps his wounds; Broken, he cannot flee | stays vanilla | 8 |
| 16 | SrBehemoth, twice | The fight turns round: the first beast's death brings its corpse in from behind, undead, with its elements inverted | stays vanilla: Hypno Gas (Sleep) -> "4 attacks!!" | 6 + 6 |
| 17 | Hidon | The fuse the party wants: GrandTrain comes only when he stands alone, and STRAGO has to see it | stays vanilla: a glow, GrandTrain | 6 (Hidonites 2) |
| 18 | Dirt Drgn | Fight from the air: Float dodges everything it casts, and it spends turns pulling Float down | "Dirt Dragon got mad!" with 50 Gs -> Quake. **Built** | 6 |
| 19 | Dream Stooges | A trio with jobs: Curley raises the fallen, Larry runs and comes back, and Delta Hit comes only while all three stand | stays vanilla | 4 each |
| 20 | Wrexsoul | He hides inside a party member; only felling the host brings him out | stays vanilla | 6 (SoulSavers 2) |
| 21 | Blue Drgn | The thief of buffs: it Slows itself, then Ripplers its statuses for a Hasted member's | "Blue Dragon eyes your Haste!" with its own Slow -> Rippler. **Built** | 6 |
| 22 | KatanaSoul (the castle's chest) | The mirror duelist: steel is answered with steel, magic with thrown blades and coin | stays vanilla: "KatanaSoul's power up!" | 6 |
| 23 | Master Pug (the cave's chest) | The spell is the tell: its wall turns every 15 counts and the spell it casts names the weakness it wears | stays vanilla: WallChange -> the matching tier-3 spell | 6 |
| 24 | Inferno, Striker, Rough | An arm broken or felled takes two shields off the engine with it; the arms regrow on a clock | none; "Inferno's arm gives way!" at the break. **Built** | 6 (arms 3) |
| 25 | Atma | The charge the party arms: thirteen blows and he stops to gather light for two turns, then Ultima | "Unknown light surrounded Atma!" (vanilla) -> Ultima. **Built** | 10 -> 12 |
| 26 | Gold Drgn | Fights wind it, spells do not: five Fights and it stores energy for two turns | "Gold Dragon begins to store energy!" (vanilla) -> Bolt 3 on all. **Built** | 6 -> 8 |
| 27 | Skull Drgn | A four-beat bar: three beats of Condemned and fire, then Disaster on the fourth, every time | none; says "Skull Dragon lives on magic pwr!" and falls at 0 MP. **Built** | 6 |
| 28 | Guardian | A boss rush in one body: it runs Ultros's, Dadaluma's, the Air Force's and Atma's programs in turn, each ending in that boss's finisher | stays vanilla: "Ran ...'s battle program!" -> Wave Cannon, Flare Star | 10 |
| 29 | Doom | The field closes: each Force Field nulls one more element for both sides, and only the classes stay open | stays vanilla: Targetting -> Demon Rage on the marked member | 10 |
| 30 | Goddess | She borrows the party: Love Token makes a member take her hits, Charm turns one | stays vanilla | 8 -> 10 |
| 31 | Poltrgeist | The executioner: Stop, then Blaster on whoever is Stopped; every hit is answered with Fire 3 | stays vanilla: Stop -> Blaster | 8 -> 10 |
| 32 | The final battle, tiers 1-3 | Kill order: each body's death or last stand is an attack (the Face's Quake, the Hit's ten blows, the Sleep's two deaths), and the Girl raises the Sleep | none; open question 4 | 6-8, the Girl 3 |
| 33 | Kefka | The whole roster's fight: the fallen are replaced in the order the player set | "The end comes...beyond chaos." (vanilla) -> Goner. **Built** | 16 |

Not fights: Phunbaba's first record (TERRA's scripted loss) and the Zone
Eater draw no gauge and get no contract (section 5).

### 2.1 Hooks that read the same

Vanilla reuses a few shapes. Each pair below is flagged with what keeps
the two apart, or with a proposal where nothing does.

| shape | who | kept apart by |
|---|---|---|
| a hit counter arms the big move | Dullahan (8), Atma (13), Doom (8, R.Polarity), Goddess (8, Overcast), Poltrgeist (8, Wave Cannon), Hidon (10), KatanaSoul (6 Fights), Gold Drgn (5 Fights), the demon Chadarnook (5); in the WoB Nerapa and Dadaluma | The counter is the hook for three only: Dullahan teaches it, Atma pays two idle turns for it, the Gold Dragon counts Fights alone. The statues keep their counters as vanilla detail and take other hooks (rows 29-31). **Flag: before this table, six bosses read "hit it N times and something lands".** |
| a status marks the victim, the payoff comes next turn | Tentacles (Slow -> Seize), Poltrgeist (Stop -> Blaster), Doom (Targetting -> Demon Rage), the second SrBehemoth (Sleep -> four attacks) | What the payoff is: a hostage, an execution, a single heavy blow, a flurry. **Flag: the Tentacles and the Poltrgeist are the closest pair in the game** (a status, then a move that removes the member). The Tentacles' answer is to break the holder; the Poltrgeist's is to cure Stop or break him. If that is too close, the Poltrgeist's hook becomes its Fire 3 answer to every hit (few, large actions). |
| a body the party must not hit beside one it must | Whelk (WoB), Presenter (the tomb's chest), Chadarnook's goddess | The Presenter is the Whelk on purpose. Chadarnook's hook is the window (five hits), not the mistake. |
| WallChange | Number 024 (WoB), MagiMaster, Master Pug | What turns the wall: 024 its own turns, MagiMaster the party's hits, the Master Pug a clock, with its spell as the tell. |
| parts that return | Number 128's blades (WoB), Inferno's arms, the Hidonites, the SoulSavers | **Flag: Inferno reads as Number 128** (regrowing arms that change the body's script) with the Cranes' absorb triangle on top. What sets it apart now is that an arm broken or felled takes the body's shields (block 24). The Hidonites are the fuse's switch; the SoulSavers are a trap (fighting them never ends). |
| a self-buff phase | Umaro (Green Cherry), KatanaSoul (power up), Doom (aura): the last two set the same three statuses, Image, Reflect, Haste (`ai_script.asm:5801-5803`, :5908-5910) | Umaro's is the telegraph and can be denied; KatanaSoul's is a clock to beat; Doom's is the door to his real hook. |
| Delta Hit while all three stand | the Stooges and Inferno run the same block (`ai_script.asm:5544-5549`, :4754-4758) | **Flag.** The Stooges' fight is the trio's jobs; Inferno's is its arms, whose breaks count against the body (block 24). |
| a reviver | Curley (Life 2), the Girl (Life 2 when alone), the Magic (Life 3) | The Stooges' is a kill order among three equals; the Girl's is one small body beside one large. Close in shape, and far apart in the game. |
| a member leaves the battle | Chupon's Sneeze (WoB), Phunbaba's BabaBreath | Sneeze cannot be stopped; BabaBreath can, by the break (block 4). |
| Condemned | Nerapa (WoB, once, under a clock), Skull Drgn, the Sleep | The Skull Dragon's hook is the bar's fourth beat, not the count. |
| a timed burst | Red Dragon (40), Blue Drgn (40, CleanSweep), Dirt Drgn (20, 50 Gs), Master Pug (15), KatanaSoul (40) | The clock is the Red Dragon's hook alone. **Flag: the Red and Blue Dragons both fire a party-wide element every 40 counts**; the Blue Dragon's hook is Rippler. |
| a low-HP second rotation | Storm, Red and Blue Drgn, SrBehemoth, the demon, Atma, Goddess, Poltrgeist, Kefka | Every boss has one; it is no one's hook. The Storm Dragon is the dragon vanilla gave nothing else, hence the proposal. |

**The eight dragons**, side by side: a gauge that grows (Storm), freeze and
thaw (Ice), Break-only under Dispel (White), a clock (Red), Float (Dirt),
stolen buffs (Blue), a charge wound by Fights (Gold), a four-beat bar
(Skull). Seven come from the vanilla scripts; the Storm Dragon's is the one
borrowed from Octopath.

## 3. The curve

bosses-wob.md: "No single WoB gauge exceeds 11; 12 and above is reserved
for the WoR" (:130-131). Today's WoR rows, in the line's order. "First
break" is the tick at which the line's one fight first showed 0 shields on
a living body, with its HP then; "never" means the body died or fled
unbroken.

| Boss | L / HP | Shields today | On the line: fight length, first break | Proposed |
|---|---|---|---|---|
| Tentacles x4 | 31-34 / 4,000-7,000 | 5 each | 7,060 ticks; never (lowest 3, 3, 1, 1) | 5 each |
| Whelk head (chest) | 31 / 9,845 | 6 (shell 0) | 6,773; never (lowest 1) | 6 |
| Dullahan | 37 / 23,450 | 10 | 6,622; 4,386 at 12,563 HP | 10 |
| Phunbaba, first visit | 31 / 28,000 | 4 | 4,399; 1,460 | 4 |
| Phunbaba, second visit | 31 / 26,000 | 5 | 2,922; 2,439 | 5 |
| Phunbaba, TERRA's | 31 / 26,000 | **12** | 6,779; 2,858 | 12 |
| Storm Drgn | 74 / 42,000 | **14** | 14,383; 8,027 at 36,202 HP | 10, 12, 14 (built, unit D) |
| Ice Dragon | 74 / 24,400 | 6 | 8,216; 4,577 | 6 (kept, unit D) |
| Tritoch | 62 / 30,000 | 10 | 7,804; 4,905 | 10 |
| Umaro | 33 / 17,200 | 6 | 6,151; 3,533 | 6 |
| Pugs x3 (chest) | 99 / 14,001 | 4 each | 8,065; 1,713 | 4 each |
| Chadarnook (the demon) | 41 / 30,000 | 6 (goddess 0) | 12,576; 10,618 at 4,606 HP | 6 |
| White Drgn | 71 / 18,500 | 6 | 21,014; never (lowest 3) | 6 |
| MagiMaster | 68 / 50,000 | 8 | 31,262; never (lowest 1) | 8 |
| Red Dragon | 67 / 30,000 | 6 | 4,836; never (lowest 1) | 8 (built, unit D) |
| Doom Gaze | 68 / 55,555 | 8 | three meetings; 3,162 in the first | 8 |
| SrBehemoth, then its corpse | 43, 49 / 19,000 each | 6, 6 | 6,737; 1,720 and 5,008 | 6, 6 |
| Hidon | 43 / 25,000 | 6 (Hidonites 2) | 14,937; 5,560 | 6 |
| Dirt Drgn | 53 / 28,500 | 6 | 8,339; never (lowest 2) | 6 (kept, unit F) |
| Curley, Larry, Moe | 47 / 15,000, 10,000, 12,500 | 4 each | 11,616; 534 | 4 each |
| Wrexsoul | 53 / 23,066 | 6 (SoulSavers 2) | 11,162; 9,302 at 3,535 HP | 6 |
| Blue Drgn | 65 / 26,900 | 6 | 3,429; 1,760 | 8 |
| KatanaSoul (chest) | 61 / 37,620 | 6 | 4,037; 2,009 | 6 |
| Master Pug (chest) | 73 / 22,000 | 6 | 3,159; 1,285 | 6 |
| Inferno (Striker, Rough) | 67 / 30,800 | 6 (3, 3) | 8,579; 6,145 | 6 (3, 3) |
| Atma | 67 / 55,000 | 10 | 6,611; 3,183 | 12 |
| Gold Drgn | 62 / 32,400 | 6 | 4,019; 1,934 | 8 |
| Skull Drgn | 62 / 32,800 | 6 | 5,420; 3,847 | 8 |
| Guardian | 67 / 60,000 | 10 | 7,496; 4,252 | 10 |
| Doom | 73 / 63,000 | 10 | 10,754; 5,452 | 10 |
| Goddess | 68 / 44,000 | 8 | 6,242; 4,635 | 10 |
| Poltrgeist | 67 / 58,000 | 8 | 18,367; 6,922 | 10 |
| Short Arm, Long Arm, Face | 73-74 / 27,000-33,000 | 6, 6, 8 | 11,466; the Long Arm at 9,930; the Face never chipped | as today |
| Hit, Tiger, Tools, Magic | 70-73 / 24,000-41,000 | 6, 6, 6, 8 | 32,045; six breaks | as today |
| Girl, Sleep | 58, 71 / 9,999, 40,000 | 3, 8 | 22,948; 3,386 and 10,900 | as today |
| Kefka | 71 / 62,000 | **16** | 17,138; 9,237 at 37,134 HP | 16 |

(Rows: `build/attempts/wt/v051-bosses-wor/rows.txt`, read from
`ot6_hud.asm` and `monster_prop.dat` by `rows.py`. Play: `raw_lines.md`.)

### 3.1 The proposed bands

By the body's role in its fight, not its level:

| band | shields | who |
|---|---|---|
| a part that returns, or a small body beside the boss | 2-3 | Hidonites, SoulSavers, Striker, Rough, the Girl |
| one of several equal bodies | 4-5 | Tentacles, Stooges, Pugs |
| a miniboss, a chest's guard, a fight a script clock ends | 4-6 | Phunbaba's two visits, the Whelk head, Umaro, the demon, both SrBehemoths, Hidon, Wrexsoul, KatanaSoul, Master Pug, Inferno |
| a boss | 8 | Doom Gaze, MagiMaster, the dragons, the final battle's large bodies |
| an arc's capstone, a tower guard, a statue | 10 | Dullahan, Tritoch, Guardian, Doom, Goddess, Poltrgeist |
| the reserved tier | 12 and up | Phunbaba 4 (12), Atma (12), the Storm Drgn (to 14), Kefka (16) |

### 3.2 Rows off the curve

1. **The dragons are 14, 6, 6, 6, 6, 6, 6, 6.** Six is the number the
   generated fallback gives any body of level 32 or more
   (`ot6_break.asm:103-111`: "shields = 2 + level / 8 ... capped at 6").
   The Red Dragon's row kept it ("the floor had already given it 6
   shields", route-wor-locke.md section 4), as did the tower's two ("the
   generated floor stood for each: six shields",
   route-wor-kefka-tower.md section 3). Only the Ice Dragon's 6 was
   chosen by measurement (ten held the break off until Absolute 0 wore
   the party down: route-wor-narshe.md 11.4). On the line the late
   dragons are the shortest boss fights there are (Blue 3,429 ticks,
   Gold 4,019, Red 4,836); route-wor-kefka-tower.md section 6 already
   notes the Gold Dragon "may be too easy for an eighth dragon".
   Proposed: 8 for Red,
   Dirt, Blue, Gold and Skull; the Ice Dragon stays at its measured 6; the
   White Dragon stays at 6 because one spell is its only key. Each change
   is a lab, not an edit. **Unit D (section 1.6)**, by lab: the Storm
   Dragon 10 growing to 14, the Ice Dragon kept at 6, the Red Dragon 8
   (blocks 6, 7, 14). **Unit F**: the Dirt Dragon kept at 6 (block 18). The
   ladder so far: 10-14, 6, 6 (White), 8 (Red), 6 (Dirt), 6 (Blue, unit G,
   block 21), 6 (Skull, unit H, block 27); Gold
   is not labbed.
2. **Atma has fewer shields (10) than the AtmaWeapon it rematches (11).**
   Its row comment calls it "the atmaweapon's row, the rematch"
   (`ot6_hud.asm:3455-3458`). Proposed 12.
3. **The statues are 10, 8, 8**, and the two at 8 equal MagiMaster and
   Doom Gaze, bosses a party meets twenty levels earlier. Proposed 10 each.
   Twelve would put the Warring Triad in the reserved tier; the Poltrgeist
   is already the tower's longest fight (18,367 ticks on the line; a coin
   flip before the bench was levelled, route-wor-kefka-tower.md section 6),
   and one member of its party holds its class key (block 31), so it is
   the row least able to take more.
4. **Phunbaba's last record (12) outranks every Kefka's Tower boss** at
   level 31. It is TERRA's return and she breaks it fast (2,858 ticks, six
   shields in one board step, `wor_terra.log:5415`), so it sits in the
   reserved tier as a set-piece; flagged, no change proposed.
5. **The Storm Dragon's 14** is the game's second gauge, on a dragon the
   line meets at level 35-37. As a flat count it is off any dragon
   ladder; as the growing gauge of row 6 it is that dragon's hook.
6. **The Face's 8 was never chipped on the line** (8 at the open, 8 at
   its death, `raw_lines.md` "final tier 1"): the front four at the plate
   are two blades and two rods, and the rods' hits went elsewhere. Its
   keys are ranged, blunt and fire (`ot6_hud.asm:3480-3482`).
7. **The White Dragon's row is one key** (blunt; `ot6_hud.asm:3006-3009`)
   with no vanilla weakness. In its own fight weapons are off and only the
   Break spell chips it: 21,014 ticks, never broken, lowest 3
   (`wor_tower.log:29339-34519`). The Veldt deals the same formation to a
   party of three whose sixteen Fights never moved the gauge
   (`wor_veldt.log:1125-3469`, shields 6 throughout).

---

## 4. Boss by boss

Each block: what is **built**, the vanilla **script**'s wind-up, the
**hook**, the proposed **telegraph**, the **shields** against the curve,
the **break story** for the party the line brings, and how the fight plays
**on the line**. Parties and levels are read from each fight's outcome line
(`build/attempts/wt/v051-bosses-wor/party.txt`). No block's AI is changed
today; that is said once, in section 1.

## The Solitary Island to the Falcon

### 1. Tentacles — Figaro Castle's engine room

Party: CELES, SABIN, EDGAR (who joins on the spot), level 31
(`wor_edgar.log:24322`, :24451). Formation 454, event group 84.

**Built.** Four rows, 5 shields each, a different class pair on each
(`ot6_hud.asm:2700-2714`). Vanilla elements: `$11B` weak ice and water,
absorbs fire; `$13C` weak fire, absorbs ice and water; `$13D` and `$13E`
no weakness, absorbing bolt and earth with water. route-wor-edgar.md 8.5
(:666-692) wrote the block "in bosses-wob's style" and named Entwine as
the wind-up; nothing was built for it.

**Script** (`ai_script.asm:5384-5426`; the other three bodies are the same
shape). Seize comes before the rotation, on any Slowed member, and Entwine
is one pick in the rotation:

```
5389:         if_monster_switch_clr 7
5390:         if_status_set CHAR_SLOT_1, SLOW
5391:                 attack SEIZE
5392:                 end_if
...
5409:                 reset_monster_timer
5410:                 attack ENTWINE, ENTWINE, SPECIAL
```

A held member is released by Discard after 30 counts of the holder's
timer (:5385-5388) or by its death (:5419-5422).

**Hook.** Hostages. A Slowed member is Seized, cannot act or be healed,
and feeds its holder until the holder is Broken or dead. No other boss
takes a member out of the party's hands and gives them back.

**Telegraph.** Vanilla's, unchanged: Entwine Slows, and that body Seizes
on its next turn. The Slow is the announce; no line is needed. Under the
contract a break costs the body the turn it would Seize on, and the ×2
window is long enough to kill a 4,000-7,000 HP body. **A break on a
holder releases its captive** (the owner, 2026-11-23: "definitely breaking
a tentacle should free a party member"; a contract rule now, to be built
with this block, unit B), the release Discard performs
(`TargetEffect_44`: the holder's switch 7 and `$3358`, the member's
`$3359` and its bit in `$3403`). Without it a Broken holder cannot Discard
either, so the member stays held for the whole break (read from the turn
rule; not measured). Unit A's table has room for the row (section 1.3). Stays verbatim: Seize, the drain, Discard's 30 counts, the
counters, the absorbs, 0 XP.

**Built (wt/v052-tg-wor1, `battle_tentacles`, `battle_tentacles4`).** A
Tentacle's turn that finds a Slowed member (Entwine's, from its rotation)
with no hostage of its own claims that member's seat (`if_seize_free`,
section 1.5: the seat's monster switch, set as the turn is read), says "It
coils to seize!" (dialogue `$A0`) and glows, a turn of its own; on its next
turn a fire block that stands first in its script Seizes that seat, whatever
the member's Slow reads then (section 1.5: the announce block's own
conditions can flip, so the fire block, conditioned on the claim, takes the
move's turn). Vanilla Seized at once, on the first turn of any body that
found a Slowed member: the Seize comes one of the body's turns later than
vanilla's, never sooner. One body a member: no body announces on a seat
another standing body has claimed, or on a member who cannot be held (dead,
stone, a zombie, gone, out of the fight, held already). Seize is not
physical and never misses (`MagicProp` `$C8`: no hit roll), so an announced
Seize holds its member. A break in between cancels it (`Ot6FuseTbl`, a row a
body a seat: the claim goes, `$3240` forgotten), and the body's next turn
that finds a Slowed member announces again; the member falling or leaving
inside the fuse cancels it too (`Ot6SeizeFell`: the mark goes out, no Seize
follows), and a body that dies with a claim claims nothing. Every break of a
Tentacle, lit or not, frees the member it holds by the body's own Discard
(`OT6_FUSE_RELEASE`, `Ot6FuseRelease`, `Ot6QueueDiscard`): the owner's rule,
built, with vanilla's animation carrying the member back. The rotation, the
drain, Discard after 30 counts, the dying Discard (a dying counter,
unchanged: the dying-attack rule is a later unit's) and the counters are
vanilla's. Shields stay 5.
Lab (the review round: one turn of fuse, 5 shields each, CELES, SABIN and
EDGAR from the field below Gerad, keys `$78 $88 $A8 $B8 $D8`;
`build/attempts/wt/v052-tg-wor1/r2/lab/F-tentacles/`; holds counted, not
Seize dispatches): the line's own fighter (gen_wor_edgar's: tactical, Air
Blade, bank 3) WON 5 of 5, with 1-5 lines and 0-5 holds a fight (every
announced Seize that came held its member; on key `$A8` three lines came and
the battle ended before a Seize), no cancel, and 2 releases (key `$88`). A
party that Defends to the first line and then chips that body at its bank
WON 5 of 5, broke the announcing body in the fuse on 1 of 5 (key `$88`, 3
actions after the line), held 2-5 a fight and freed a held member with a
break 4 times over 3 keys. Kept at 5: the release, not the cancel, is the
lever a party reaches.

**Shields.** 5 each, 20 across four gauges: the WoR's opening multi-body
fight, on the band.

**Break story.** SABIN's fists and Blitzes (Blunt) key three bodies, and
EDGAR's Break Blade and CELES's blade (Sword) three; `$13D` answers only
fists and a spear (EDGAR's Drill). The AutoCrossbow (Ranged), SABIN's
claws (Dagger since 2026-11-24) and a curved sword such as CELES's
RegalCutlass (Katana) key none. Elements are a trap: each body drinks one of the
party's three.

**On the line.** Won in 7,060 ticks with no death, and **no body was
Broken**: the gauges' lowest readings were 3, 3, 1, 1
(`wor_edgar.log:22535-24322`; `fights_edgar.txt`). The line banks three
points and spends them on area attacks (the crossbow and Air Blade at ×8),
which chip each body once an action and kill before five. Over draws:
0 of 90 distinct fights lost, "the Seize lottery still decides the losses"
(route-wor-edgar.md 12.7). The break is not part of the winning line
today; the hostage rule would make it one.

### 2. Dullahan — Darill's Tomb

Party: CELES 33, SABIN, EDGAR, SETZER 32 (`wor_falcon.log:5098`, :5171).
Formation 455, event group 85. A loss is a game over.

**Built.** 10 shields; dagger, ranged, blunt (`ot6_hud.asm:2775-2780`);
weak fire, absorbs ice (vanilla). The count is owner-approved
(route-wor-falcon.md section 14, :2472-2475). The telegraph is "proposed"
and open: Absolute 0 (:786-788, :2483-2488).

**Script** (`ai_script.asm:5431-5475`). The wind-up is a counter. Each
action that hits him adds one (:5472-5475) and at eight the next four
turns are the ice combo:

```
5442:         if_battle_var_greater 1, 8
5443:                 attack N_CROSS, SPECIAL, NOTHING
5444:                 wait
5445:                 attack ICE_2, SPECIAL, NOTHING
5446:                 wait
5447:                 attack PEARL_LORE, NOTHING, ABSOLUTE0
5448:                 wait
5449:                 attack ICE_2, ABSOLUTE0, NOTHING
5450:                 set_battle_var 1, 0
```

Absolute 0 is one pick in three on the third turn and on the fourth.
Around it: L? Pearl once at the open (:5432-5435), Cure 2 on himself under
10,240 HP once a rotation (:5436-5441), and a rotation of Ice 3, Ice 2
and Pearl.

**Hook.** The hit counter. The party's own blows wind his big move, and
blows that land while he is Broken do not count: his counter block holds
no story command, so it is skipped whole (section 1.1). Hit him freely in
the window, carefully outside it. He is the first boss the WoR player
meets after the Falcon's party forms, and the place to teach it.

**Telegraph.** "Dullahan's blade rimes over" at the head of the combo
block, on the turn the counter trips; the combo then runs as vanilla
wrote it, Absolute 0 at its end. That is a fuse of two turns, one more
than the contract's, because the move sits two turns into vanilla's own
block. Build: one `dlg` and a `short_glow` before :5443; the cancel store
restarts the block, and the species table zeroes battle variable 1 on a
break so the eight must be earned again (open question 1). To announce a
move that then comes one time in three would teach nothing, so the
proposal makes Absolute 0 certain on the third turn (open question 2).
Stays verbatim: L? Pearl and its gil digit, Cure 2, the answer to Reflect,
the rotation, the counter's Battle.

The alternative, if the owner prefers a one-turn fuse: his Cure 2. "Light
gathers in the wound", a `wait`, then the cure; a break denies the heal.

**Built (wt/v052-tg-wor1, `battle_dullahan`).** Every blow that strikes him
is counted (his counter, now in battle variable 3, vanilla's 1, so that the
cancel can clear it: `OT6_FUSE_VAR3`); on his first turn with eight counted
(vanilla's number) "Its blade rimes over!" (dialogue `$A1`) and a glow
announce it, a turn of its own, and Absolute 0 comes on his next turn. The
count is the fuse block's own condition and only climbs until the move's
turn clears it. A break in between cancels Absolute 0 and clears the count:
eight more blows earn it again. Blows on a Broken Dullahan count nothing.
Not as proposed: vanilla's four-turn combo (N.Cross, Ice 2, then Absolute 0
one time in three on each of two turns) is now the line and one certain
Absolute 0, a one-turn fuse, because nothing may roll between the announce
and the move, and a certain N.Cross and Ice 2 ahead of it would have been
more than vanilla dealt; he no longer uses N.Cross, and Absolute 0 comes
only announced. Absolute 0 took 20-27% of each member's maximum HP, all four
its targets (`build/attempts/wt/v052-tg-wor1/lab/dmg/damage.txt`; 19-28% on the review round's
run, `build/attempts/wt/v052-tg-wor1/r2/lab/dmg/damage.txt`). Shields
stay 10.
Lab (the review round: one turn of fuse, 10 shields, from the grave, keys
`$60 $70 $90 $A0 $C0`; `build/attempts/wt/v052-tg-wor1/r2/lab/F-dullahan/`):
the line's fighter (`DULL_FIGHT`, Runic) broke him before any line and won
on 5 of 5, and so did a party that chips from the open. A party that keeps
its bank for the line -- the line's fighter with its boosts held until his
first line, then as it is (the `bank` policy, the review round's, so that the
race at 10 is measured with the line met) -- met his line on 4 of 5 keys (his
turn 4-5) and broke him in the fuse 1 action after it every time; on key `$90`
it broke him before any line (WON 5 of 5). A party that holds, its arming
Fights only from the members whose hands chip nothing, met the line on his
turn 9-11 on 5 of 5 keys and took Absolute 0 3-5 actions after it (WON 5 of
5). Every run WON. Kept at 10: a party that meets the line with its bank in
hand breaks him in the fuse at once, and one that chips while it counts
breaks him first. (The first round's lab, `build/attempts/wt/v052-tg-wor1/
lab/`: its five chip runs that won are `F-dullahan-chip/`, and
`F-dullahan-chipA/` holds the four first runs that stopped on the lab's own
cursor -- the first round's text had the two swapped; its chip+hold run on
key `$58` LOST, the count never reaching eight.)

**Shields.** 10, the capstone band.

**Break story.** EDGAR's AutoCrossbow and SETZER's darts, cards and dice
are Ranged; SABIN's Blitz is the blow and his claws are Dagger and carry
fire; CELES
holds fire by Maduin and stands on Runic, which five of his spells feed
(route-wor-falcon.md section 5). Every member has a key.

**On the line.** Won in 6,622 ticks, no death; broken once, at tick 4,386
with 12,563 of 23,450 HP left (`wor_falcon.log:4534`, :5098). Over draws:
80 of 80 with the route's policy, and "the hit-counter combo barely fires
(Absolute 0: 0 in `dull/`, 2 in `dullctl/`): the break and the kill come
first" (route-wor-falcon.md 13.6). A telegraph on a move that arrives
twice in 144 fights is the open point; the counter at eight, not nine,
and a party that plays to the hook rather than racing, would see it more.

### 3. The Presenter — the chest beside the tomb's save point

Party: the same four (`wor_falcon.log:2095`). Formation 433, event group
116.

**Built.** The shell `$101` has no gauge; the head `$135` has 6, ranged,
with vanilla fire (`ot6_hud.asm:2781-2788`): "the narshe whelk's rows
grown for the WoR".

**Script** (`ai_script.asm:4329-4345`, :6419-6444). The shell answers
every hit with Giga Volt (:4343-4345). The head hides for 20 counts after
two hits (:6425-6430) and the shell casts Magnitude 8 while it is hidden
(:4330-4332).

**Hook.** The Narshe Whelk, grown: the same lesson on purpose, for a
player who remembers the first boss. Flagged as a deliberate repeat.

**Telegraph.** None proposed; the counter is the lesson.

**On the line.** Won in 6,773 ticks by **killing the shell**
(`wor_falcon.log:2095`: "killed s0:$101"); the head's gauge fell to 1 and
never broke. The wrong answer wins at these levels, three Giga Volts
taken on the way (`fights_states.txt`: "101 cmd0C atkB9: 3"). A tuning
note, not a defect (guidelines: a win is a win).

### 4. Phunbaba, the two visits — Mobliz

Party: CELES 33, SABIN, EDGAR, SETZER 32 (`wor_terra.log:2869`, :4703).
Battles 129 and 130, records `$16B` and `$16C`.

**Built.** 4 and 5 shields, ranged and blunt
(`ot6_hud.asm:2800-2810`); weak poison, absorbs bolt. Six and eight "never
broke in 18 fights" each (route-wor-terra.md section 6). The first record
`$16A`, TERRA alone against an invincible body, has no gauge (:2796-2799).

**Script.** Both fights end at an HP line in the counter
(`ai_script.asm:7819-7823`, :7842-7849):

```
7842:         if_hit
7843:         if_hp SELF, 15360
7844:                 set_target RAND_CHAR
7845:                 attack BABABREATH
7846:                 set_target RAND_CHAR
7847:                 attack BABABREATH
7848:                 end_battle
```

**Hook.** He ends the fight himself, and the break decides how.
`end_battle` is a story command, so the block runs while he is Broken
with its attacks removed: "Phunbaba's `if_hit / if_hp<15360` block ends
the battle without its two BabaBreaths when he is Broken"
(bosses-wob.md:57-59). **This is the one move in the World of Ruin that a
break cancels today.**

**Telegraph.** "Phunbaba fills his lungs", once, on his turn when his HP
is within about 2,500 of the line; the fuse is that band of HP, not a
turn. Build: a block at the head of the turn script (`if_hp` and a
monster switch), nothing else. Stays verbatim: the rotation, the line at
15,360, BabaBreath, the first visit's Escape under 20,480.

**Built (wt/v052-tg-wor1, `battle_phunbaba`): the second visit.** On his
first turn under 20,480 HP (the first visit's own line, 5,120 HP above the
line at 15,360) he says "He fills his lungs!" (dialogue `$A2`) and glows, a
turn of its own, and sets battle switch 1; on his next turn a fire block that
stands first breathes twice and ends the battle, whatever his HP reads then
(he absorbs bolt: a heal above the band cannot take the breath away, nor can
a blow that takes him under 15,360). Every break of him, lit or not, denies
the breath for the fight (`OT6_FUSE_HOLD`: battle switch 0 set, switch 1
cleared; a break in the fuse also cancels it, `$3240` forgotten), as Umaro's
cherry is denied; once it is denied, the blow that takes him under 15,360
ends the battle with no breath (his counter's block, a story block, which
runs while he is Broken) and nobody is blown out. Not denied, that blow ends
nothing: a burst from above 20,480 to under 15,360 between two of his turns
no longer skips the breath (the review round's case: the first cut lit the
fuse with a switch and fired the breath on the crossing blow, and a burst
crossing both lines before his turn in the band ended the fight with no line
and no breath). So the hook holds, now by the break: break him at any point
before he breathes and he leaves without it. The story plays on either way
(`battle_phunbaba`, played through TERRA's fight to the win: after the
breath it opened with three seated, the two the breaths left and TERRA;
denied, with four). His dying BabaBreath is vanilla's (a dying counter; a
later unit's rule). The first visit's two records (`$16A`, `$16B`) and
TERRA's fight (`$16D`) are vanilla's byte for byte (the suite reads them
against vanilla's bytes). Shields stay 4 and 5.
Lab (the review round: 5 shields, from Katarin's room, keys `$16 $2C $4C
$DC $F6`; `build/attempts/wt/v052-tg-wor1/r2/lab/F-phunbaba/`): the line's
fighter (gen_wor_terra's) broke him before any line on 5 of 5 (WON 5; no line
and no BabaBreath: the breath denied by the break). A party whose quiet
members bring him into the band and that chips at the line broke him in no
fuse of 5: the line on his turn 6-10 and the two BabaBreaths 4-5 party
actions after it, every time (WON 5 of 5). Kept at 5: the line's own play
denies the breath by breaking him before any line, and one turn of fuse is
short for the chips.

**Shields.** 4 and 5, set by measurement.

**Break story.** SABIN's Blitz, SETZER's cards and EDGAR's AutoCrossbow
are the class keys, EDGAR's Bio Blaster the vanilla poison; CELES holds none and stands on
Runic against Bolt 2 and Bolt 3 (route-wor-terra.md section 6).

**On the line.** The second visit crossed the line Broken: at f+2700 he
stood at 14,196 HP with 0 shields (`wor_terra.log:4639`), his next action
was the battle's end with no BabaBreath before it (`:4683`: "cmd $30 atk
$02"), and the last fight opened with four seated (`:4751`: "e0 748/1798,
e1 1394/1923, e2 1692/1692, e3 1185/1698") where vanilla leaves TERRA two
companions. First visit: 4,399 ticks, broken at 1,460; second: 2,922
ticks, broken at 2,439; no deaths.

### 5. Phunbaba, TERRA's fight

Party: CELES, SABIN, TERRA 32 (morphed), SETZER (`wor_terra.log:6422`,
:6537). Battle 131, record `$16D`.

**Built.** 12 shields; sword, ranged, blunt
(`ot6_hud.asm:2811-2814`).

**Script** (`ai_script.asm:7855-7868`): the same rotation; a Bolt 2 in
answer to every hit; no line, no counter, no clock.

**Hook.** The roster is whoever BabaBreath left, and TERRA arrives in
Trance. The fight before decides this one's party.

**Telegraph.** None proposed. Vanilla offers no wind-up here, and the
fight's meaning is the one before it.

**Shields.** 12: in the reserved tier at level 31 (section 3.2, 4).

**On the line.** Won in 6,779 ticks, no death; six shields fell in one
board step and he broke at tick 2,858 with 19,492 of 26,000 HP
(`wor_terra.log:5415`).

## The open world

### 6. Storm Drgn — Mt. Zozo

Party: CYAN 35, TERRA 37, SABIN, CELES 36 (`wor_storm.log:5153`, :5185).
Event group 133.

**Built.** 14 shields; sword, katana (`ot6_hud.asm:2860-2864`); weak
bolt, absorbs wind. "Cyan's quadra slam chips four a turn".

**Script** (`ai_script.asm:6966-6984`). No counter, no timer, no line.
Its one change is a second rotation under 15,360 HP:

```
6967:         if_hp SELF, 15360
6968:                 set_target NOTHING
6969:                 attack BATTLE, BATTLE, AERO
6970:                 wait
6971:                 set_target NOTHING
6972:                 attack BATTLE, SPECIAL, CYCLONIC
```

**Hook.** Vanilla gives this dragon nothing of its own, so the proposal
borrows from Octopath: **the gauge grows.** It opens at 10 and returns
from each break with two more, to 14, today's number. The first break is
the cheap one. Build: where `Ot6Tick` refills the gauge
(`ot6_break.asm:2379-2380`), a species entry adds to `OT6_SHIELD_MAX` up
to a cap.

**Telegraph.** "The Storm Dragon swallows the wind" on the first turn
under 15,360, riding on that turn's attack; Cyclonic on the next, certain
(vanilla: one pick in three). Cyclonic cuts every member to a fraction of
their HP (`attacks.txt`: "CYCLONIC ... st=-/nearfatal"). Stays verbatim:
Wind Slash, Rage, the counter's Battle.

**Built (wt/v052-tg-wor2, `battle_stormdrgn`).** Cyclonic is announced, and
the gauge grows. Under 15,360 HP, on a low rotation's first turn, a roll of
one in three (85 in 256, `if_roll`, on the arming block: the CzarDragon's
idiom) arms monster switch 0 with that turn's Battle, Battle or Aero; its next
turn, the fuse block (the script's first), attacks the same way, then says
"It swallows the wind!" (dialogue `$A6`) and glows; the turn after casts
Cyclonic, whatever its HP reads then (CYAN's Tempest heals it across the
line: nothing changes). Unarmed, the low rotation is vanilla's with Battle in
Cyclonic's place, so Cyclonic comes only announced, in a third of the low
rotations as vanilla's did, and never sooner (an armed rotation is a turn
longer). Monster switch 1 marks a low rotation's second turn due, so the roll
is made once a rotation. A break between the line and Cyclonic cancels it
(switch 0 cleared, `$3240` forgotten): the next low rotation rolls again. Not
as proposed: the line comes on the turn after the arming turn, not "on the
first turn under 15,360", because a certain Cyclonic on every low rotation
would be three times vanilla's. The gauge opens at 10 and comes back from each
break with two more, to 14 (`Ot6GrowTbl`, section 1.6); the HUD's count tile
drew the new count 2-3 frames after each recovery (`battle_stormdrgn`'s grows
and cap cases). Cyclonic took a target from 1,382 to 87 HP and another from 51
to 4 (it leaves each target about a sixteenth of its HP: the suite's landed
case, `[storm] effect`).
Lab (one turn of fuse; the final ROM's own fixtures, seven shifts, six distinct
keys `$46 $66 $7E $AC $02 $0A`; `build/attempts/wt/v052-tg-wor2/final/lab/F-storm/`,
the same runs as on the development ROM, `.../d1/lab/F-storm*`): the line's
fighter (`STORM_FIGHT`) broke it from 10 before any line on 5 of 7 and met
Cyclonic on 2 (key `$AC`, both shifts); it WON 6 and LOST 1 (key `$AC`, shift
23: seven deaths in a long fight, the last two after Cyclonic took TERRA to
173 HP; the same key's shift 5 WON). A party that holds to the line and then
chips broke it in the fuse on 5 of 7 (WON 7 of 7); one that keeps its bank for
the line met it on 3 of 7 and broke it in the fuse on 2 (WON 7 of 7). At 14
flat (the variant ROM, `build/attempts/wt/v052-tg-wor2/v1/lab/F-storm*`) the
holding party broke it in the fuse on 2 of 7 and LOST 1 (key `$66`), and the
line's fighter never met the line (WON 7 of 7). Kept at 10 growing to 14: the
first break is cheap, and a party that watches for the line can answer it. On
the review round's ROM (its own fixtures, the same six keys,
`build/attempts/wt/v052-tg-wor2/r2/lab/F-storm/`) 19 of 21 WON; LOST: the line's
fighter on key `$AC` (shift 23, as before) and the holding party on key `$0A`
(shift 35: Cyclonic fired one action after the line, and the party fell after
it).

**Shields.** 10, growing to 14 (was 14 flat; section 3.2, 5).

**Break story.** Three blades: TERRA's and CELES's swords (straight or
curved) and CYAN's katana key it; SABIN's claws did until they became
Dagger (2026-11-24). Bolt is the ThunderBlade's; CYAN's Tempest heals it (route-wor-cyan.md section 6).

**On the line.** Won in 14,383 ticks, no death; broken once, at tick
8,027 with 36,202 of 42,000 HP (`wor_storm.log:3570`, :5153): more than
half the fight passed before the first break. Over draws at level 38-40:
30 of 30, party deaths in 13; at the arrival level 3 of 14 lost
(route-wor-cyan.md 5.1-5.4).

### 7. Ice Dragon — the Narshe cliffs

Party: CYAN, TERRA, CELES, MOG (`wor_narshe.log:22250`). Event group 132;
it walks the cliff and fights on touch.

**Built.** 6 shields; spear, ranged (`ot6_hud.asm:2926-2933`); weak
fire, absorbs ice. Six "not the plan's ten".

**Script** (`ai_script.asm:6922-6940`): a three-turn rotation with no
condition, a Battle in answer to every hit, and Surge at its death.

```
6923:         attack BATTLE, N_CROSS, N_CROSS
6924:         wait
6925:         attack BATTLE, ABSOLUTE0, ABSOLUTE0
6926:         wait
6927:         attack BATTLE, SURGE, ABSOLUTE0
```

**Hook.** Freeze and thaw. N. Cross freezes members (`attacks.txt`:
"N_CROSS ... st=-/-/-/frozen"), a fire hit thaws a frozen member
(vanilla's rule; not measured here), and fire is the dragon's weakness:
the element that breaks it is the one the party has to spend on itself.

**Telegraph.** "The air goes still" on the first beat, riding on that
turn's N. Cross or Battle; Absolute 0 on the second, certain (vanilla:
two picks in three). The rotation is three beats, so the fuse returns
every rotation, as AtmaWeapon's does. Build: one `dlg` at :6923; the
cancel store restarts the bar at its first beat.

**Built (wt/v052-tg-wor2, `battle_icedragon`; redesigned in its review
round).** Freeze and thaw. Its rotation of three (Battle, N. Cross or N.
Cross; Battle, Battle or Surge; Battle, Surge or Battle) casts no Absolute 0
(vanilla rolled it on two beats of three); N. Cross, which freezes those it
hits, keeps its share. On a turn when a seated member is Frozen, one of four
arming blocks (a seat each, `if_status_set CHAR_SLOT_n, FROZEN` with monster
switch 0 clear: the Red Dragon's Eraser idiom) takes the turn with Battle,
Battle or Surge and sets switch 0; its next turn, the fuse block (the
script's first, conditioned on the switch alone, never on the status), says
"The air goes still!" (dialogue `$A7`) and glows, a turn of its own; the turn
after casts Absolute 0. Two answers: thaw the member with fire before the
dragon's turn and nothing arms, or break it in the fuse (switch 0 cleared,
`$3240` forgotten). A member thawed after the arming does not stop the line or
the move. Absolute 0 comes only announced. It is immune to Berserk and Mute
(Absolute 0 costs 20 MP); its counters and its dying Surge are vanilla's
(question 4 is a later unit's). The first build (a line on every rotation's
first beat, Absolute 0 on its second) was Tritoch's fight on the next ledge;
the review round replaced it with this. The suite saw a Fire on a Frozen
member thaw it (seat 1 Frozen, the Fire's caster char `$02`; "thawed: its turn
at f6581 read no one Frozen; at its next (f7035) monster switch 0 0; a line
none") and an arming survive a thaw ("armed: its turn at f13593 read seat(s)
$8 Frozen; the thaw at f13791; the line at f14093, Absolute 0 at f14717"), and
over the suite "43 unarmed turns judged, 6 with a member Frozen; mismatches:
none" (`build/attempts/wt/v052-tg-wor2/r2/suites/battle_icedragon-replay.log`).
In one played hit Absolute 0 took 16-21% of three members' maximum HP and
nothing from MOG, all four its targets (the suite's landed case).
Lab (the review round's ROM, its own fixtures, seven shifts, six distinct keys
`$FE $CA $6A $AE $DA $7A`; `build/attempts/wt/v052-tg-wor2/r2/lab/F-ice/`):
every run WON (21 of 21). The freezes make the line appear in real fights:
the line's fighter (gen_wor_narshe's options, which thaw no one on purpose) met
it on 5 of 7 (1, 0, 1, 0, 2, 4, 4 lines a fight) and broke it in the fuse on
2; a party that Defends and thaws no one met it on 7 of 7 (1-3 a fight) and
broke it in the fuse on 3; one that keeps its bank met it on 7 of 7 and broke
it in the fuse on 4. N. Cross's share stays vanilla's. Kept at 6.

**Shields.** 6 by measurement (route-wor-narshe.md 11.4).

**Break story.** MOG's spear is the only class key; fire is everyone's,
and since v0.37 CELES swings two Flame Sabres at it (13.2).

**On the line.** Won in 8,216 ticks; broken at 4,577 with 18,589 of
24,400 HP; one death, CYAN to Surge from 605 HP
(`wor_narshe.log:21060`, :21349, :22250). Over draws: a member died in 6
of 112 fights with the blades (13.4).

### 8. Tritoch — the cliff's top

Party: CYAN 38, TERRA 39, CELES 38, MOG 36 (`wor_tritoch.log:3808`,
:3852). Battle 119, record `$144`; the two WoB records keep no gauge.

**Built.** 10 shields; sword, spear, katana (`ot6_hud.asm:2919-2925`); weak
fire, absorbs ice, nulls six elements; defence 254.

**Script** (`ai_script.asm:6794-6819`): a rotation of Rasp, Ice 3 and Cold
Dust, and counters keyed on the command used:

```
6805:         if_element FIRE
6806:                 attack NOTHING, NOTHING, RASP
6807:                 end_if
6808:         if_cmd BUSHIDO, TOOLS
6809:                 set_target PREV_ATTACKER
6810:                 attack NOTHING, NOTHING, COLD_DUST
```

and the same for Blitz, Lore, Sketch and Rage.

**Hook.** It answers the command, not the hit. A skill command draws Cold
Dust (Frozen) on its user, fire draws Rasp, plain Fight draws nothing,
and defence 254 makes Fight worth nothing but its chip. Fight is for the
gauge, fire is for the damage: the break system's two halves, split
across two verbs.

**Telegraph.** "Frost creeps up the cliff" on the first beat; Ice 3 on
the second, certain (vanilla: two in three). CELES's Runic eats it, so
the fight has two answers, as TunnelArmor's has. Stays verbatim: the
counters, Rasp.

**Built (wt/v052-tg-wor1, `battle_tritoch`).** The first turn of its
rotation of three says "Frost climbs the cliff!" (dialogue `$A5`), glows and
Rasps (vanilla rolled Rasp, Rasp or Ice 3): the line rides that turn. Ice 3
comes on the second (vanilla rolled Ice 3, Ice 3 or Rasp), and only there:
the third picks Rasp or Cold Dust (vanilla's Rasp, Cold Dust or Ice 3, made
Rasp, Cold Dust or Rasp in the review round, so the line is not taught and
then broken by an unannounced Ice 3). A rotation's count of Ice 3 is one,
where vanilla's averaged 4/3; it never comes on the first turn. A break in
between cancels it (`$3240` forgotten): the rotation starts again from its
first turn, the line with it. Ice 3 struck one member for 12% of its maximum HP on the first round's
damage run (`build/attempts/wt/v052-tg-wor1/lab/dmg/damage.txt`); on the
review round's (`build/attempts/wt/v052-tg-wor1/r2/lab/dmg/damage.txt`) its
line measured a second dispatch inside the suite's staged case and read 0 of 2,329, an artefact; the suite's played hit in the same round took seat 3 from 2,102 to 1,627, about 23% (`landed: Ice 3 on targets $08`). The counters are
vanilla's. Shields stay 10.
Lab (the review round: one turn of fuse, 10 shields, from the ice below it,
keys `$81 $91 $B1 $C1 $E1`; `build/attempts/wt/v052-tg-wor1/r2/lab/F-tritoch/`):
the line's fighter (`BOSS_FIGHT`) WON 5 of 5; the line came on its first turn
every time and Ice 3 4-5 party actions after it, before any break. A party
that Defends to the line and then chips broke it in the fuse on 1 of 5 (key
`$C1`, 2 actions after the line; WON 5 of 5). Kept at 10.

**Shields.** 10, the capstone band.

**Break story.** All four hold a class key; MOG "lands half of Tritoch's
breaks in the arc he joins for" (route-wor-narshe.md 11.4).

**On the line.** Won in 7,804 ticks, no death; broken at 4,905 with
13,714 of 30,000 HP (`wor_tritoch.log:3177`). "Tritoch and Umaro never
threatened the party in 23 fights" (11.4): a fight that needs its hook.

### 9. Umaro — his cave

Party: the same four, 39/39/39/37 (`wor_tritoch.log:9382`). Battle 117,
record `$110` (`$10F` is a duplicate no battle deals,
`ot6_hud.asm:3602-3603`).

**Built.** 6 shields; sword, spear (`ot6_hud.asm:2915-2918`); weak fire
and poison, absorbs ice. "break him before his green cherry".

**Script** (`ai_script.asm:4914-4976`). The wind-up is an HP line with
vanilla's own line on it:

```
4917:         if_hp SELF, 10240
4918:                 set_target SELF
4919:                 use_item GREEN_CHERRY
4920:                 flash_red MONSTER_1
4921:                 dlg $49
4927:                 set_status PROTECT
4928:                 set_status SHELL
4929:                 set_status HASTE
4930:                 set_status REGEN
```

Each Magic command counts (:4968-4970) and at three he Jumps
(:4933-4936); fire draws Tackle or Blizzard (:4971-4973).

**Hook.** The recruit's audition. He reads the party's verbs (a Jump for
spells, a Tackle for fire), and at 10,240 HP he doubles down. Beating him
is how he joins.

**Telegraph.** "Umaro digs out a Green Cherry" with the red flash, a
`wait`, then the cherry and vanilla's "Power 100 times up!". A break in
the fuse and he drops it: the species table sets battle switch 0, the
block's own once-flag, so it is gone for the fight (open question 1).
Eaten, its Haste shortens his later breaks (bosses-wob.md:77-80). Stays
verbatim: the Jump, the counters, the cherry's four statuses.

**Built (wt/v052-tg-wor1, `battle_umaroboss`; `battle_umaro` is UMARO's own
kit).** His first turn under 10,240 HP (vanilla's line) says "He digs out a
Green Cherry!" (dialogue `$A4`) with vanilla's red flash, a turn of its own,
and sets battle switch 2 (his monster variable is his tally of spells and
shares its byte with his monster switches); on his next turn a fire block
that stands first eats the cherry, whatever his HP reads then (he absorbs
ice, and a Green Cherry used on him sets battle switch 1: section 1.5). A
break in between cancels it and the cherry is gone for the fight:
`OT6_FUSE_SETB0` sets battle switch 0, vanilla's "eaten", so neither his
line nor a Green Cherry used on him brings it back (his counter's cherry
block stands behind that switch: read from the ROM by `battle_umaroboss`; no
party on the line carries a Green Cherry to play it with). Nothing follows
the announce's label (section 1.5). Vanilla's cherry set
Protect, Shell, Haste and Regen; Regen does not stand on him (the suite
reads status 3 `$68`), as in vanilla. He is now immune to Berserk (blocked
status 2 `$6B` -> `$7B`: a Berserked monster runs no script). Shields stay
6.
Lab (the review round: one turn of fuse, 6 shields, from below the carving,
keys `$0D $AD $BD $DD $ED`; `build/attempts/wt/v052-tg-wor1/r2/lab/F-umaro/`):
the line's fighter broke him before any line and won on 5 of 5: the line
never meets the cherry. A party whose quiet member (CYAN's katana, no key of
his) brings him under the line and that chips at the line broke him in the
fuse on 2 of 5, the cherry gone, and let him eat it on 3 (WON 5 of 5). Kept
at 6.

**Shields.** 6, a guard's count for the fight that ends in a recruit.

**Break story.** TERRA's and CELES's swords and MOG's spear key him;
CYAN's katana does not. Three cast fire.

**On the line.** Won in 6,151 ticks, no death; broken at 3,533 with
12,002 of 17,200 HP, above the cherry's line
(`wor_tritoch.log:8798`, :9382).

### 10. Pugs — the chest in Umaro's cave

Party: CYAN, TERRA, CELES, MOG (`wor_umaro_box.log:2510`), on a branch leg
nothing boots (wor-coverage.md section 12). Formation 235, three Pugs,
level 99.

**Built.** 4 shields each; katana, ranged (`ot6_hud.asm:2912-2914`).

**Script** (`ai_script.asm:4217-4292`). Each Pug steps forward on its
turn and strikes with Knife when it has stepped eight times; three Fights
on a Pug knock it back a step; any Magic draws Pearl on the caster
(:4289-4291).

```
4226:         if_self_in_slot MONSTER_3
4227:                 move_forward_fast MONSTER_3
4228:                 attack BATTLE
4229:                 add_monster_var 1
```

**Hook.** A tug of war over ground: the Pugs' position on the screen is
the fuse, and Fights push it back.

**Telegraph.** Vanilla's, unchanged: the walk forward is the announce.

**On the line.** Won in 8,065 ticks, no death, four breaks, the first at
1,713 (`wor_umaro_box.log:830`, :2510).

### 11. Chadarnook — Owzer's house

Party: CYAN 40, TERRA 40, CELES 39, SABIN 37 (`wor_relm.log:3982`,
:4105). Formation 456: the goddess `$11E` and, hidden behind her, the
demon `$148`.

**Built.** The goddess has no gauge, the demon 6 with spear and katana
(`ot6_hud.asm:2963-2969`); the demon is weak to fire and holy and absorbs
bolt. So this is not a no-gauge fight: only its wrong body is. Why the
goddess has none: hitting her draws Phantasm and she returns from her own
death (`ai_script.asm:5531-5538`); "hitting her is the fight's mistake".
That ruling is kept.

**Script.** The demon leaves on a clock or on the party's hits, and how
he left sets how long she stays (`ai_script.asm:6874-6879`, :6909-6917,
:5513-5528):

```
6874:         if_monster_timer 40
6875:                 reset_monster_timer
6876:                 set_battle_var 3, 1
6877:                 show_monsters MONSTER_1, CHADARNOOK
6878:                 kill_monsters MONSTER_2, CHADARNOOK
...
6909:         if_hit
6910:                 attack NOTHING, NOTHING, BOLT_2
6911:                 add_battle_var 0, 1
6912:                 if_battle_var_greater 0, 4
```

Gone on his clock (variable 3 at 1) she takes three turns before he
returns; driven off by five hits (variable 3 at 0) she takes one.

**Hook.** Two bodies in one frame, and a window the party sets. The demon
stands for five of the party's hits or 40 counts. Five small hits
waste the window; five boosted ones are the fight. It is the banking
exam: earn on the goddess's turns without touching her, spend on his.

**Telegraph.** "The paint runs" on the turn before he leaves by the
clock; the swap is the move. A break in the fuse holds him on the canvas
for the window, where every hit doubles. His hit counter still counts
while he is Broken, because its block holds `show_monsters`, a story
command (section 1.1), so the fifth hit still sends him off;
route-wor-thamasa.md 5.2 left that as a lab question. Proposed: the
species table zeroes variable 0 at the break, so a break buys five more
hits. Stays verbatim: Phantasm, Doom Kiss, Charm, the demon's Bolt 2
counter, Flash Rain under 15,360.

**Built (wt/v052-tg-wor1, `battle_chadarnook`).** The demon's turn with his
clock run (40 counts) says "The paint runs!" (dialogue `$A3`) and glows, a
turn of its own, and the swap comes on his next turn. While it is lit his
counter's swap (the fifth hit of his tally) waits on monster switch 0, which
the announce sets: the swap that comes is the announced one, and he cannot
leave lit and come back with a stale fuse. A break in between cancels it:
his clock restarts and his tally of hits (now battle variable 2, vanilla's
0) is cleared (`OT6_FUSE_TIMER`, `OT6_FUSE_VAR2`), so the break holds him
out for its window and five more blows. His clock runs out inside the break
(40 counts read as half the global count, which steps every 16 frames: about
1,280 frames, section 1.1 point 2; a break is 2,159 frames, DESIGN.md
"Break"; read from the code, not measured here), so the line can come
again on his first turn back (`battle_chadarnook`'s broken case asserts only
that it comes once his clock has run 40 counts again). The
fifth blow he takes while no line is up still sends him back at once with no
line, as vanilla's did (his counter's swap; the player text says so). The
swap's turn also clears the tally: each visit counts afresh (vanilla kept
it). Since v0.64 the counter's swap restarts his clock too, as the announced
swap does (v0.63's World of Ruin audit, `battle_chadarnook`'s across case): a
turn of his still queued runs while he is behind the goddess, and with his
clock run it read the announce there, so he came back with the "!" lit and
"The paint runs!" some 500 frames later. Everything else is vanilla's.
Shields stay 6.
Lab (the review round: one turn of fuse, 6 shields on the demon, from below
Owzer, keys `$05 $45 $75 $F5`, shifts 11 and 17 sharing `$45`;
`build/attempts/wt/v052-tg-wor1/r2/lab/F-chadarnook/`): the line's fighter
(`BOSS_FIGHT`, its focus on the demon) WON 5 of 5: it broke the demon before
any line on 3 (keys `$05` and `$45` twice), in the fuse on 1 (`$F5`, 3
actions after the line) and let the swap come on 1 (`$75`). A party that
Defends to the line and then chips broke him in the fuse on 4 of 5, 1 action
after the line, and let the swap come on the fifth (WON 5 of 5). Kept at 6.

**Shields.** 6 on the demon.

**Break story.** CYAN's katana keys the demon, and TERRA's or CELES's
curved sword (Katana); their straight swords do not, and since 2026-11-24
neither do SABIN's claws (Dagger). Fire from TERRA and the Ifrit wearer, Pearl
from TERRA; CELES on Runic for Bolt 2 and 3. The demon absorbs bolt.

**On the line.** Won in 12,576 ticks, no death, and broken once, late: at
tick 10,618 with 4,606 of 30,000 HP (`wor_relm.log:3478`). Over draws it
is "attrition ... Doom Kiss, Charm and the demon's Bolt 3 over 8,000 to
67,000 ticks, about two deaths a fight", 89 of 91 won
(route-wor-thamasa.md 12.5). The longest spread of any WoR boss, and the
fight with the most to gain from a designed window.

### 12. White Drgn — the Fanatics' Tower

Party: TERRA 49, CELES 48, RELM, STRAGO 46 (`wor_tower.log:34519`,
:34766). Formation 481, event group 139; magic only (battle switch `$38`).

**Built.** 6 shields; blunt (`ot6_hud.asm:3006-3009`); no weakness,
absorbs holy. "no weakness and no reflect: ot6's break is its key".

**Script** (`ai_script.asm:3253-3266`): Pearl twice a turn, and any Magic
draws Dispel on the whole party.

```
3263:         if_cmd MAGIC
3264:                 set_target ALL_CHARS
3265:                 attack DISPEL, DISPEL, NOTHING
```

**Hook.** No weapons and no weakness. In a tower where only spells work,
every spell is answered with Dispel, and the one thing that opens the
gauge is the Break spell. It is the dragon that asks for one spell by
name.

**Telegraph.** None: **stays vanilla** (section 7.1). Its turn is the same every turn,
and its fight is its counter.

**Shields.** 6 (section 3.2, 7).

**Break story.** TERRA knows Break and the Shoat wearer has a second; a
boosted Break takes four shields (route-wor-thamasa.md 5.3, 5.4). No other key
exists inside the tower.

**On the line.** Won in 21,014 ticks, no death, **never broken**: the
gauge's lowest reading was 3 (`wor_tower.log:29339-34519`; 24 Magic
actions). It is the longest dragon fight on the line by a factor of two.
An earlier lab broke it "twice a fight by TERRA's Break"
(route-wor-thamasa.md 11.4); the line as played does not.

### 13. MagiMaster — the tower's top

Party: the same four (`wor_tower.log:57199`, :57455). Formation 354,
event group 145; magic only.

**Built.** 8 shields; blunt (`ot6_hud.asm:3010-3012`); no weakness of
his own: "his wall's one weakness (wallchange), or ot6's break".

**Script** (`ai_script.asm:3551-3578`). Two things, both in the counter:

```
3571:         if_self_dead
3572:                 set_target NOTHING
3573:                 attack ULTIMA
3574:                 end_if
3575:         if_hit
3576:                 set_target SELF
3577:                 attack WALLCHANGE
```

**Hook.** Every hit re-rolls his wall and a break freezes it: "Broken he
takes no turns and draws no counters, so his wall stands still for the
window" (route-wor-thamasa.md 12.3). One hit a wall outside the window,
every hit on a known wall inside it. And his death is Ultima.

**What it gets, and built** (section 7.1; the owner, 2026-11-27;
`battle_magimaster`): his MP can be attacked. MP damage that empties his pool
is his death, the Ultima he then reaches for cannot be paid for, and the
screen shows "Ultima", then "No MP!", then his fall
(`build/attempts/wt/v058-bosses/magi/drained_strip.png`). Vanilla's record,
counter and refusal do all of it; what OT6 adds:

- the pool, 9,000 MP where vanilla had 50,000 (`MAGIMASTER_MP_OT6`);
- the words: battle message `$28` read "Need MP" and reads "No MP!", for
  every cast that cannot be paid for, a member's or a monster's. A drained
  boss's announced spell says it too;
- one block at the head of his script. Vanilla's flag reads MP damage only,
  so a spell of his own that took the last of it would have left him standing
  at zero. On his next turn at zero he reaches for Ultima, cannot pay, and
  falls, leaving what he carries as from any death.

**The pool, by lab** (the party of `gen_wor_tower` at the top, with Ramuh
taken from EDGAR before the climb; RELM Rasps, TERRA has Osmose; every fight
its own battle key). **Rasp is the tool**: RELM's takes about 210 MP, twice
that for a point of boost, and four times as much while he is Broken (1,866
with one point), so breaking and draining help each other. Osmose takes no
more than its caster lacks (`FixDrainDmg`), so it only finishes or refills.

| line | pool | won | frames, least / median / most | how he fell |
|---|---|---|---|---|
| breaking and HP, as the line plays him | 50,000 | 10 of 10 | 31,867 / 46,467 / 90,483 | HP, and his Ultima on the party |
| breaking and HP | 9,000 | 10 of 10 | 23,591 / 36,109 / 65,208 | HP, and his Ultima; 6,762 MP or more left |
| RELM Rasps, the rest as above | 12,000 | 5 of 5 | 43,327 / 44,511 / 72,196 | MP |
| RELM Rasps | **9,000** | 10 of 10 | 33,311 / 38,027 / 59,095 | MP |
| RELM Rasps | 7,000 | 10 of 10 | 29,540 / 32,291 / 51,583 | MP |

(The first row is from another climb, on v0.57's ROM; the rest are one climb,
so compare those.) At 9,000 the two lines take the same time, and draining spares the party the
Ultima that takes all four to 0 (each HP win ended on Life 3's revival, one
or two members down in two of them; each MP win ended with all four up).
Fourteen to twenty Rasps do it. At 7,000 draining is simply better; at 12,000
it is slower than breaking. He spends 700 to 3,100 MP of his own a fight, so
9,000 is not spent by waiting: against a party that only Defends in Wall
Rings (3 keys, the review's lab) he spent about 1,300 MP in five minutes, then
died to his own rebounding spells and wiped the party with a paid Ultima.

**Not changed.** WallChange on every hit, the spell loop, the dying Ultima
when he can pay for it, and his eight shields (the labs broke him up to five
times a fight, mostly two or three).

**Break story.** Inside the tower no class applies. The keys are the
element his wall shows (Maduin's fire, ice and bolt answer three walls in
eight) and the Break spell, TERRA's and Shoat's (12.3).

**On the line.** Won in 31,262 ticks, the longest single-body fight of
the line, and **never broken** (lowest 1). 201 of its 225 decisions were
a wait for the wall (`fights_states.txt`: "did={'defer': 201, 'magic':
18, 'item': 6}"). His dying Ultima took all four from full HP at once,
and three of them wore Life 3: the "shell=0 life3=0" this survey first
quoted (`wor_tower.log:56900`) was read after the Ultima had spent it; the
reading before it has `life3=1` on e0-e2 and 0 on STRAGO (e3)
(`[end] f250800`, the 2026-11-22 log kept as
`build/attempts/wt/v051-wipe-win/wor_tower.2026-11-22.log.gz`, line
56756). The engine raised the three at an eighth of their HP
("partyhp=448,433,452,0") and the battle was won: no wipe, no retry, and
the driver's `[wipe]` line was wrong, not the verdict (#564; the driver now
says `[allfell]` and `[raised]` there). The labs' median was 60,251 ticks
with the break line and a second Break (12.3).

### 14. Red Dragon — the Phoenix Cave

Party: CELES, RELM, MOG, UMARO, the cave's second party
(`wor_locke.log:2666`). Event group 138.

**Built.** 6 shields; spear (`ot6_hud.asm:3049-3052`); weak ice and
water, absorbs fire. "The floor had already given it 6 shields and
pierce, so the row changes no number of its fight"
(route-wor-locke.md section 4; pierce through v0.50, Spear today).

**Script** (`ai_script.asm:7223-7280`). A clock, ahead of everything else
in the script:

```
7224:         if_monster_timer 40
7225:                 reset_monster_timer
7226:                 attack S_CROSS, L4_FLARE, FLARE_STAR
7227:                 end_if
```

It strips Reflect with Eraser and says so (:7228-7259, "Remove Rflect"),
and under 10,240 HP it turns to Flare (:7260-7267).

**Hook.** A clock, not a counter. Every 40 counts, about 21 seconds, a
fire burst lands on the party whatever the party has done. The fight is
measured in bursts taken.

**Telegraph.** "The Red Dragon's scales turn white" on its turn when the
clock passes 30; the burst at 40, as now. Flare Star for the line's sake;
the pick stays vanilla's one in three unless question 2 says otherwise.
A break does not stop a clock (section 1.1), so the species table resets
the monster timer at the break: the break buys a whole fresh clock.
Build: one block ahead of :7224 with its own switch. Stays verbatim:
Eraser, the Flare phase, the counter.

**Built (wt/v052-tg-wor2, `battle_reddragon`).** Its clock's Flare Star is
announced, and a break buys a fresh clock. On the turn its clock reaches 40 a
roll of one in three (85 in 256, `if_roll`, on the arming block) arms monster
switch 1 with that turn's Fire 2 or Fire Ball; its next turn, the fuse block,
says "Its scales turn white!" (dialogue `$A8`) and glows, a turn of its own;
the turn after restarts the clock and casts Flare Star. Unarmed, the burst is
vanilla's at once, S. Cross or L.4 Flare (L.4 Flare takes Flare Star's place in
the pick: the review round's, so STRAGO meets L.4 Flare at least as often as in
vanilla, 4/9 a clock against 1/3), so Flare Star comes only announced, in a
third of the clocks as vanilla's did, and two turns later. A break between the line and Flare Star
cancels it (switch 1 cleared, `$3240` forgotten) and sets battle switch 0
(`OT6_FUSE_SETB0`): the clock counts through the break, which outlasts a
40-count clock, so the script's first block restarts it on the dragon's first
turn back (with that turn's Fire 2 or Fire Ball). The suite saw the timer read
193 at its first turn back and 15 at its second, and the arming turn at a raw
91 (`if_monster_timer 40` reads half the timer: it is met at 80, about 34
frames a count, so a clock is about 2,700 frames) 6,175 frames after its first
turn back (`build/attempts/wt/v052-tg-wor2/r2/suites/battle_reddragon-pending2.log`);
and an armed and an unarmed clock on any draw ("the roll 123/85 at f56659:
burst $95 at f56665, line none; the roll 56/85 at f69024: burst none, line at
f69839"). Not as proposed: the line is not "when the
clock passes 30" with the burst at 40, because between the two the dragon takes
ordinary turns and a fuse lit by a `wait` cannot span them; the roll arms on the
turn the clock runs out and the line follows, as the CzarDragon's worked
example has it. Eraser and its line, the Flare phase, the rotation and the
counter are vanilla's. Flare Star took 10-27% of a member's maximum HP across the runs read (the review round's gate run: 27% and 23%), all
four its targets (the suite's landed case, `[red]
effect`).
Lab (the review round's ROM and fixtures, 24 shifts, five distinct keys `$02 $08
$32 $42 $72`; `build/attempts/wt/v052-tg-wor2/r2/lab/F-red/` and `F-red-more/`):
the line's fighter (gen_wor_locke's `BOSS_FIGHT`) broke it before any line on
24 of 24 (7-10 party actions) and WON 24 of 24; a party that keeps its bank met
the line on 6 and broke it in the fuse on all 6 (WON 24 of 24). A party that
Defends until the line met it on 4 and never broke it in the fuse, and LOST 18
(keys `$08 $32 $72`: no line in several clocks, and unannounced bursts and its
Fire 2s wore down a party that only Defended). The review round's `low` policy,
which reaches the hook -- MOG's boosted Fights (the one member whose hand keys
the row) take the gauge to 2 before any line, the party holds, and every member
chips at its bank on the line -- met the line on 13 of 24 and broke it in the
fuse on all 13; on 7 (key `$08`) it Defended through the break and saw the
fresh clock in play ("f16533 battle switch 0 clears: the Red Dragon's first
turn back restarts its clock", `F-red-more/race_red_low_true_17.log`), and on
the other 6 (key `$32`) the window's queued hits killed it first. It WON 8 and
LOST 16 (keys `$02 $08 $72`: a party at 2 shields that only Defends, as the hold
policy). So a break in the fuse and the fresh clock both come in play, for a
party that sets the break up and waits for the line. At 6 (the development ROM,
`build/attempts/wt/v052-tg-wor2/d1/lab/F-red/`, keys `$A2 $C2 $C8 $F2`) the
line's fighter broke it before any line on 7 of 7, in 4 actions on 6 of them
(frames 2,667-4,925); at 8 on the first round's ROM in 7-10 (`final/lab/F-red/`,
WON 9 of 9). Raised to 8, the section 3.2 proposal: at 6 it was the line's
shortest boss fight, and at 8 the line still breaks it first every time.

**Shields.** 8 (was 6, the floor's number).

**Break story.** MOG's spear is the only class key in this party; ice is
CELES's. UMARO and RELM hold none unless RELM casts. A party of four with
one class key and one caster's element: thin, and it shows.

**On the line.** Won in 4,836 ticks, no death, **never broken** (lowest
1): eight actions, six Fights and two skills, and it was dead
(`wor_locke.log:1436-2666`).

### 15. Doom Gaze — the sky

Party: CELES, RELM, GOGO, STRAGO (`wor_opera.log:7469`). Formation 463;
met from the Falcon's deck, and its HP carries between meetings.

**Built.** 8 shields; spear, ranged (`ot6_hud.asm:3053-3057`); weak
fire and holy, absorbs ice and poison.

**Script** (`ai_script.asm:5480-5500`). It opens with L5 Doom, and its
third turn is to leave:

```
5486:         attack BATTLE, DOOM, ICE_3
5487:         wait
5488:         attack DOOM, AERO, AERO
5489:         wait
5490:         set_target SELF
5491:         attack NOTHING, ESCAPE, ESCAPE
```

**Hook.** The hunt. He flees on his third turn, two picks in three, and
keeps his wounds for the next meeting. A Broken monster takes no turn, so
**a Broken Doom Gaze cannot flee**: that is true today, by the turn rule
alone. The break is the net.

**Telegraph.** None: **stays vanilla** (section 7.1). The survey proposed a
line before Escape; the hunt is already a trick of its own, and a Broken
Doom Gaze already cannot flee.

**Shields.** 8, the boss band.

**Break story.** No member holds a class key: RELM's brush and the rods
are Blunt, CELES's blade a Sword. Fire and holy from the casters are the
keys.

**On the line.** Three meetings: 7,919 ticks and he escaped (broken once,
at 3,162), 5,214 ticks and he escaped (never broken), 6,141 ticks and he
died (broken at 4,447 with 8,960 HP left)
(`wor_opera.log:7469`, :9251, :11145). GOGO fell to the opening L5 Doom
in all three, 247-257 frames in (`:5528`, `:7996`, `:9605`: "by slot 0
cmd $0C atk $94 (ONE ACTION from >= 80%)"): he is level 45 on this line
(`wor_ebot.log:13088`).
Vanilla's level trick, and it stays. With CELES seated the hunt takes
three to five meetings (route-wor-gogo.md section 4).

### 16. SrBehemoth, twice — the Veldt cave

Party: TERRA 51, CELES 50, RELM 47, GAU 33 (`wor_gau.log:1817`, :2003).
Event battle 82: formation 452, then formation 424.

**Built.** Two rows, 6 shields each, dagger and blunt for the first,
spear and ranged for the second:
`ot6_hud.asm:3076-3081` for the first (`$119`, weak fire and poison,
absorbs ice) and :3314-3317 for the second (`$07F`, weak fire and holy,
absorbs poison). The second row sits under the Colosseum's heading, which
says its bodies "are met nowhere else" (:3301-3305); it is also this
cave's second body (below).

**Script.** The first beast's death is the event
(`ai_script.asm:5338-5348`):

```
5338:         if_monsters_dead MONSTER_1
5340:                 hide_monsters SELF, FADE_HORIZONTAL
5341:                 dlg $7c
5343:                 chars_right_to_left
5344:                 dlg $7d
5346:                 change_battle 424, INSTANT, RESTORE_MONSTERS
```

"Enemy's coming from behind!", the party turns round, and formation 424
is the undead SrBehemoth (`formations.txt`: "424
['SRBEHEMOTH_UNDEAD$07f']"). The second opens on any sleeper with
vanilla's "4 attacks!!" (:4160-4169) and its Special is Hypno Gas
(`specials.txt`).

**Hook.** The fight turns round. The first beast's death brings its
corpse in from behind with its elements inverted: poison hurt the first
and heals the second, and holy now hurts.

**Telegraph.** None: **stays vanilla** (section 7.1). The line "4 attacks!!"
and the four blows come in one turn, as vanilla has them; Sleep on a member
is the warning, a turn ahead.

**Shields.** 6 and 6, guards' counts for a two-stage fight.

**Break story.** On the first body TERRA's dagger is a Dagger, and RELM's
brush and GAU's bare hands are Blunt (#581); no member holds the second body's
Spear or Ranged, so its keys are fire (TERRA's) and holy. GAU's Were-Rat
poison, the first body's vanilla key (:3079), heals the second.

**On the line.** Won in 6,737 ticks, no death; the first broken at 1,720
and the second at 5,008 (`wor_gau.log:602`, :1394, :1817). The outcome
line names formation `$1A8` where the key line names `g01C4`:
route-wor-gau.md finding 6 left that "not explained here"; it is the
`change_battle` above.

### 17. Hidon — Ebot's Rock

Party: STRAGO 53, RELM 53, GOGO 45, TERRA 54 (`wor_ebot.log:12774`,
:13088). Formation 464: Hidon and four Hidonites.

**Built.** Hidon 6, dagger and blunt; the Hidonites 2 each, every one
Blunt, three with a second class (`ot6_hud.asm:3183-3197`). Hidon is weak to fire,
holy and earth and absorbs poison.

**Script** (`ai_script.asm:5731-5789`). Vanilla's own fuse, and its
switch is the adds:

```
5744:         if_monster_switch_clr 0
5745:         if_num_monsters 1
5746:                 short_glow MONSTER_1
5747:                 set_target NOTHING
5748:                 attack GRANDTRAIN
5749:                 clr_battle_switch 0, 0
5750:                 set_monster_switch 0
```

GrandTrain comes only when he stands alone, once, until the Hidonites
return (all four, 80 counts after the last fell, :5732-5739).

**Hook.** The fuse the party wants. GrandTrain is STRAGO's lore and no
other species casts it, so this is the one fight where the right play is
to arm the big move, let it land, and survive it. Killing the four
Hidonites is the arming.

**Telegraph.** None: **stays vanilla** (section 7.1). GrandTrain is the move the
party wants, so nothing is added that invites a break to cancel it.

**Shields.** 6; Hidonites 2.

**Break story.** It is STRAGO's quest and every body takes his rod
(:3159-3162); TERRA's dagger, fire and holy besides.

**On the line.** Won in 14,937 ticks, no death; Hidon broken twice, at
5,560 and 11,335 (`wor_ebot.log:10552`, :11927). STRAGO studies him:
"the party beat it before it cast it, so he keeps his points while it
stands" (route-wor-gogo.md section 4). The line already plays to the
hook.

### 18. Dirt Drgn — the Opera House

Party: CELES, RELM, GOGO, STRAGO (`wor_opera.log:4671`). Event group 134.

**Built.** 6 shields; dagger, blunt (`ot6_hud.asm`); weak
wind and water.

**Script** (`ai_script.asm:6989-7011`). Every turn is earth, and a clock
watches for Float:

```
6990:         if_monster_timer 20
6991:                 reset_monster_timer
6992:                 if_status_set RAND_CHAR, FLOAT
6993:                         set_target ALL_CHARS
6994:                         attack FIFTY_GS
```

**Hook.** Fight from the air. Float dodges everything it casts, and it
spends its turns pulling Float down. Measured: with a Cherub Down on each
member, "the dragon spent 136 actions on 50 Gs ... and its 37 Quakes took
nothing" (route-wor-gogo.md section 4).

**What it gets, and built** (section 7.1; `battle_dirtdrgn`): the fall is
followed by the quake. Every time its clock reaches 20 counts its turn says
"Dirt Dragon got mad!" (battle dialogue `$74`, a vanilla line no script
spoke), glows and casts 50 Gs on the party, and its next turn is Quake,
certain (`Ot6FuseDirt`). Quake comes only so; Magnitude8 and Slide took its
three picks in the rotation. It is the dragon's big move by measure: 1,642
to 1,869 from a member with 4,117 to 4,774 HP, where Magnitude8 takes 600 to
850. Two answers: break it, or be back in the air before its turn comes
(STRAGO's Float on CELES between the two: she loses nothing, RELM loses
1,700). The cancel clears the clock and sets battle switch 0, and its first
turn back restarts the clock, as the Red Dragon's does, since a clock runs
through a break. Stays verbatim: its tusk on a third of the hits, the Float
a Cherub Down gives, which 50 Gs does not take. It was immune to Berserk,
Mute and Imp already.

**Shields.** 6, kept by lab; the survey proposed 8. From the line to Quake
the party gets five or six actions. A party that saves its points and begins
to strike at the line, from a full gauge, broke it in time on 10 of 12
battle keys with six shields and on 8 of 12 with eight; the line's own
driver, which plays to kill and not to break, cancelled a Quake on 5 of 15
keys with six and on none of 15 with eight. The fight is a dozen actions
long, so eight would have taken the break out of most of them. Every lab
fight was won: 12 battle keys (16 runs) on the old script, 15 on the new one,
21 runs with eight shields, the party at levels 45 to 54 with no Float
(`build/attempts/wt/v058-bosses/dirt/lab/`). Those parties were not all
exposed: GOGO, and STRAGO in most runs, wore Gaia Gear, which absorbs Quake,
and two of the six eight-shield runs without STRAGO's still had members fall.
The review ran the shipped six shields with no Gaia Gear: 8 of 8 keys won, a
member fallen in 4 of them (`build/attempts/review-v058-bosses/logs/`, bare6).
No lab has a party below level 45. By the ROM's HP table Quake kills a
grounded level 30 party from full HP and leaves a level 35 one little; FF6's
own script cast the same Quake about as often, without the warning.

**Break story.** The rods and RELM's brush are Blunt and key it (CELES's
blade, a Sword, does not); STRAGO's Aqua Rake is the wind and water.

**On the line.** Won in 8,339 ticks, no death, **never broken** (lowest
2): thirteen actions, seven spells, five lores and an item, no Fight
(`wor_opera.log:2791-4671`). Over draws: 60 of 60 with the Cherub Downs,
0.05 deaths a fight.

### 19. The Dream Stooges — Cyan's dream

Party: CELES 53, RELM 53, TERRA 54; three, since CYAN is the dream's
(`wor_dream.log:9145`, :9233). Formation 460, event battle 90.

**Built.** 4 shields each: Curley katana and ranged, Larry spear and
ranged, Moe sword and blunt (`ot6_hud.asm:3252-3261`). Curley weak to ice and water, Larry to
fire, Moe to nothing; each absorbs another's element.

**Script** (`ai_script.asm:5543-5692`). Three scripts with one shared
block and a job apiece:

```
5544:         if_monsters_alive {MONSTER_1, MONSTER_2, MONSTER_3}
5545:         if_battle_timer 30
5546:                 reset_battle_timer
5547:                 set_target RAND_CHAR
5548:                 attack DELTA_HIT
```

Curley raises the fallen with Life 2 (:5560-5567). Larry runs after four
hits and comes back 30 counts later, each with a line (:5608-5628). Four
Magic commands and each wraps itself in Reflect and bounces its own
tier-3 spell at the party (:5550-5559).

**Hook.** A trio with jobs. Delta Hit (Petrify) is theirs only while all
three stand, Curley undoes any kill, and Larry leaves the field. The
fight is a kill order among three bodies of equal weight.

**Telegraph.** None: **stays vanilla** (section 7.1). 

**Shields.** 4 each, 12 across three gauges.

**Break story.** The two blades and RELM's brush key Moe only. Curley
takes ice and water, Larry fire: the casters' keys.

**On the line.** Won in 11,616 ticks, no death, three breaks, the first
at 534 (`wor_dream.log:6493`, :9145). Over draws: 10 of 10, low point 97%
(route-wor-dreams.md section 4).

### 20. Wrexsoul — Doma's throne, in the dream

Party: CELES 54, RELM 54, TERRA 55 (`wor_doma.log:6114`, :6398).
Formation 462: Wrexsoul and two SoulSavers. Event battle 92.

**Built.** Wrexsoul 6, katana and blunt; the SoulSavers 2, blunt
(`ot6_hud.asm:3262-3268`). All three weak to ice, absorbing fire and
holy.

**Script** (`ai_script.asm:5697-5726`, :7657-7693). He opens by hiding in
a member (Zinger), comes out when the host falls, and goes back in:

```
5703:         if_battle_switch_set 0, 0
5704:                 set_target ALL_REFLECT_MONSTERS
5705:                 attack NOTHING, BOLT_3, BOLT_3
5706:                 wait
5707:                 set_target ALL_REFLECT_MONSTERS
5708:                 attack NOTHING, BOLT_3, BOLT_3
5709:                 wait
5710:                 set_target RAND_CHAR
5711:                 attack NOTHING, ZINGER, ZINGER
```

The SoulSavers restore themselves when they fall (:7681-7690).

**Hook.** He hides inside a party member, and only felling the host
brings him out. Nothing else in the game asks the party to turn on its
own.

**Telegraph.** None: **stays vanilla** (section 7.1). He holds no member a
break could free: while he is inside one he is not on the field.

**Shields.** 6; SoulSavers 2.

**Break story.** RELM's brush keys all three; the two blades key none.
Ice from CELES.

**On the line.** Won in 11,162 ticks. One death, the host's, by the
party's own hand (`wor_doma.log:4925`: "entity 3 char 0 from 41/4383 by
entity 0 char 6 cmd $00 atk $FF (an ally's action)"). Broken once, late:
tick 9,302 with 3,535 of 23,066 HP (`:5686`). Over draws: 11 of 11
(route-wor-dreams.md section 4).

### 21. Blue Drgn — the Ancient Castle

Party: CELES 55, RELM 55, CYAN 44, TERRA 56 (`wor_ancient.log:11511`,
:11552). Event group 137; it walks the queen's east room.

**Built.** 6 shields; spear, katana (`ot6_hud.asm:3286-3288`); weak bolt,
absorbs water.

**Script** (`ai_script.asm:7147-7218`). CleanSweep at the open and every
40 counts of the battle clock (:7148-7155), and this, once a rotation,
for each seat:

```
7157:         if_status_set CHAR_SLOT_1, HASTE
7158:         if_status_clr SELF, HASTE
7159:         if_status_clr SELF, PROTECT
7160:                 set_target SELF
7161:                 attack SLOW
7162:                 set_target CHAR_SLOT_1
7163:                 attack RIPPLER
```

Rippler exchanges the caster's statuses with the target's.

**Hook.** The thief of buffs. It Slows itself on purpose and then trades:
the member's Haste for its Slow, and whatever else that member wears. The
party's own preparation is what it takes.

**What it gets, and built** (section 7.1; `battle_bluedrgn`): the theft is
seen coming. On a turn when a member is Hasted (and it has neither Haste nor
Safe itself, once a rotation: vanilla's conditions) it says "Blue Dragon eyes
your Haste!" (battle dialogue `$A9`), glows and Slows itself; its next turn is
Rippler (`Ot6FuseBlue`). A `wait` alone would have shown a dragon Slowing
itself for no reason, so it speaks. Choices made in the building:

- **Whom it robs.** The first Hasted seat, as vanilla's four blocks picked. If
  nobody is Hasted by then (the member fell, or the party took the Haste off),
  any standing member, so an announced Rippler always comes.
- **After a break** it keeps its Slow and nothing is traded; it runs its
  rotation of two turns before it may try again (the cancel clears monster
  switch 2 and leaves 1, vanilla's "once a rotation").
- **The party's other answers** are vanilla's rules: Dispel takes a stolen
  Haste off it, and a dragon given Haste in between has nothing to take.
- **Rippler can miss**, as in vanilla: it rolls against magic block. In the
  labs 12 of 22 landed, 3 of 10 on CELES behind her shield and 9 of 12 on
  CYAN. Left alone: the hit rules are not this unit's, and the spell is also
  STRAGO's Lore.

It was immune to Berserk, Mute and Imp already. Stays verbatim: CleanSweep's
clock, both rotations, the counter.

**Shields.** 6, kept by lab; the survey proposed 8. Every fight was won, at
ten distinct battle keys an arm, and nobody fell:

| arm | won | frames, least / median / most | broken in the fuse |
|---|---|---|---|
| the script before, nobody Hasted (the line's play) | 10 of 10 | 3,249 / 3,967 / 4,745 | |
| the script before, CELES casting Haste | 10 of 10 | 5,948 / 6,907 / 8,439 | |
| announced, 6 shields, CELES casting Haste | 10 of 10 | 5,730 / 6,572 / 7,507 | 6 |
| announced, 8 shields, the same | 10 of 10 | 6,430 / 7,417 / 9,317 | 2 |

From a full gauge, a party that saves its points and begins at the line broke
it in time on 5 of 10 keys with six shields and on 3 of 10 with eight: its
Slow gives the party four to six actions. The party: CELES 55, RELM 56, CYAN
44, TERRA 56 in the line's gear; nobody absorbs, nulls or halves water, nobody
is immune to Slow, nobody wears a Haste relic
(`build/attempts/wt/v058-bosses2/blue/lab/`).

**Break story.** CYAN's katana keys it; the two swords do not. Bolt from
the Maduin or Tritoch wearer. CYAN returns from his dream with every SwdTech.

**On the line.** Won in 3,429 ticks, no death; broken at 1,760 with
18,953 of 26,900 HP (`wor_ancient.log:11047`, :11511). The shortest boss
fight of the line: six actions. "Not a coin flip; no lab"
(route-wor-dreams.md section 4).

### 22. KatanaSoul — the Ancient Castle's chest

Party: the same four (`wor_ancient_boxes.log:1379`), on a branch leg.
Formation 465, event group 95.

**Built.** 6 shields; spear, katana (`ot6_hud.asm:3296-3300`); weak
poison.

**Script** (`ai_script.asm:5794-5838`). A clock with vanilla's own line,
and two counters:

```
5795:         if_monster_switch_clr 0
5796:         if_battle_timer 40
5797:                 short_glow MONSTER_1
5798:                 dlg $63
5800:                 set_target SELF
5801:                 set_status IMAGE
5802:                 set_status REFLECT
5803:                 set_status HASTE
```

Six Fights draw SlayerEdge (:5813-5817); three Magic or Lore commands
draw a thrown blade and GP Rain (:5806-5812).

**Hook.** The mirror duelist: he answers steel with steel and magic with
blades and coin, and after 40 counts he is Hasted, Imaged and Reflecting.
A duel against a clock.

**Telegraph.** None: **stays vanilla** (section 7.1). "KatanaSoul's power up!"
is vanilla's own line for it.

**On the line.** Won in 4,037 ticks, no death; broken at 2,009
(`wor_ancient_boxes.log:877`, :1379).

### 23. Master Pug — the chest in the castle's cave

Party: the same four (`wor_ancient_boxes.log:4751`). Formation 483, event
group 113.

**Built.** 6 shields; katana, ranged (`ot6_hud.asm:3291-3295`); no
weakness of its own, absorbs water.

**Script** (`ai_script.asm:6488-6542`). WallChange on a clock, and then
the spell opposite the weakness it now wears:

```
6489:         if_monster_timer 15
6490:                 reset_monster_timer
6491:                 attack WALLCHANGE
...
6502:         if_weak_element SELF, ICE
6503:                 set_target NOTHING
6504:                 attack NOTHING, FIRE_3, FIRE_3
```

and so for each of the eight (:6502-6533). Every hit draws Step Mine.

**Hook.** The spell is the tell. Its weakness turns every 15 counts, and
the spell it casts names the element that will break it: Fire 3 means
ice. A weakness that rotates, as Octopath has them, read from vanilla's
own script.

**Telegraph.** None: **stays vanilla** (section 7.1). WallChange is the announce
and the spell the move.

**On the line.** Won in 3,159 ticks, no death; broken at 1,285
(`wor_ancient_boxes.log:4243`, :4751).

## Kefka's Tower

Three parties, each two carriers and two of the bench
(route-wor-kefka-tower.md section 4). Party 1: TERRA, RELM, EDGAR, SETZER.
Party 2: CELES, STRAGO, LOCKE, MOG. Party 3: CYAN, SHADOW, SABIN, GOGO.
Levels at Guardian's save: TERRA 63, CELES 58, CYAN 55, SHADOW 56, RELM
55, STRAGO 54, EDGAR 52, GOGO 46, LOCKE 43, SABIN 41, MOG 40, SETZER 32
(`wor_kt_guardian.log:10615`).

### 24. Inferno, Striker and Rough — the factory

Party 3 (`wor_kt_inferno.log:2607`). Formation 484, event battle 114.

**Built.** Inferno 6, spear and ranged; Striker 3, dagger and katana;
Rough 3, katana and blunt (2026-11-24: party 3's points and SABIN's blows, battle_rejoin_inferno) (`ot6_hud.asm`). A triangle of
elements: Inferno weak to bolt and drinking fire, Striker weak to fire
and drinking ice, Rough weak to ice and drinking bolt.

**Script** (`ai_script.asm:4753-4783`, :6756-6789). Delta Hit on a
30-count clock while all three stand, the Stooges' block
(:4754-4758). One arm down, Bolt 3 or Meteor every turn (:4766-4768);
both down, TekBarrier on itself (:4759-4765). Each arm returns on its own
clock, Rough after 20 counts and Striker after 40:

```
6757:         if_monsters_dead MONSTER_4
6758:         if_monster_timer 20
6759:                 restore_monsters MONSTER_4, FADE_DOWN
```

**Hook.** As vanilla wrote it, this is Number 128 again (arms that regrow
and change the body's script) with the Cranes' wrong-element heal on top:
flagged in 2.1. And the line's party never looked at the arms: it broke the
body and killed it with both at full HP.

**What it gets, and built** (section 7.1; `battle_inferno`,
`battle_infernotake`): **an arm takes shields with it.** The break of
Striker or Rough, or the blow that fells one unbroken (slain outright and
turned to stone count), takes two shields off
Inferno, with "Inferno's arm gives way!" (battle message `$4C`). Its count
falls with the hit on the arm (`Ot6ArmShown`), or, where there is no such hit
to ride (an arm slain or stone, two arms in one attack), as the line comes up
(`Ot6ArmMsg`). In an area attack the arm's line is the one shown, over a
weakness another body taught. The
last one breaks Inferno by the normal rules. A blade that is no key to the body is a key to an arm, so the members
who could only hit Inferno's HP now have a way to its gauge. Everything else is
vanilla's and v0.57's: the scripts, the clocks, 6, 3 and 3 shields, damage.

- *The break and the fall, once between them.* The blow that fells an arm with
  shields left breaks it (`Ot6ArmFell`: 0 HP, wounded or stone, of an arm that
  stood when the attack began), and an arm broken first and felled after has
  paid. With the break alone, an arm felled unbroken took its pay with it and
  left only Bolt 3 and Meteor, vanilla's answer to a fallen arm.
- *Once a break, with nothing to remember.* `Ot6ArmGives` is asked where every
  break passes (`Ot6HitBroke`), and a Broken arm cannot be broken again until
  it recovers, or falls and comes back.
- *Nothing from a body that cannot pay.* Inferno Broken, fallen, absent or at
  0 HP: no shield, no line. The count stops at 0.

**The labs** (party 3 at the factory's save: CYAN 55, SHADOW 55, SABIN 40,
GOGO 46). "The line's gear" has a Ribbon on SHADOW, a Thunder Shield and Gaia
Gear on GOGO and Force Armor on CYAN; "plain" has none of them, and nobody
absorbs, nulls or halves anything. The walk onto the trigger reaches 15 battle
keys and no more, so each was fought four times: the party's first command at
once, and 330, 370 and 410 frames after the open. Sixty fights an arm, on 15
keys. **These are builds from before the merge with v0.58. "Break or
fall" is 7b087470b's ROM, where an arm slain outright (CYAN's Scimitar) or
stone did not yet pay: 26 of 95 arm falls in the line's gear and 13 of 68 in
plain. "v0.57's fight" is that branch with no rule, "the break alone" the build
between.** The shipped rule's own numbers follow.

| arm | gear | won | fell | Inferno broken in |
|---|---|---|---|---|
| v0.57's fight | the line's | 58 of 60 | 90 | 26 of 60 |
| **break or fall, going for the arms** | the line's | 58 of 60 | 65 | 55 of 60 |
| **break or fall, the arms ignored** | the line's | 58 of 60 | 87 | 29 of 60 |
| the break alone, going for the arms | the line's | 56 of 60 | 66 | 54 of 60 |
| the break alone, the arms ignored | the line's | 58 of 60 | 90 | 29 of 60 |
| v0.57's fight | plain | 39 of 60 | 105 | 35 of 60 |
| **break or fall, going for the arms** | plain | 55 of 60 | 59 | 55 of 60 |
| **break or fall, the arms ignored** | plain | 41 of 60 | 105 | 37 of 60 |
| the break alone, going for the arms | plain | 51 of 60 | 64 | 52 of 60 |
| the break alone, the arms ignored | plain | 39 of 60 | 105 | 35 of 60 |

So the party that goes for the arms does at least as well as before in either
gear and breaks Inferno in most fights, not half of them; the one that ignores
them meets much the same fight. On the first fight of each key alone (command
at once) ignoring the arms in plain gear won 13 of 15 to v0.57's 14, with 20
falls to 16; over all sixty it is level. The first break of Inferno comes at
frame 4,657 in the median, not 6,495 (plain: 4,653, not 5,383).

**The shipped rule, on v0.58's merged ROM** (slain and stone pay; the party's
dress and the driver are v0.58's, so these fights are easier than those above
and the two tables are not to be compared). "The rule off" is the same ROM with
one call taken out. Sixty fights an arm, on 15 battle keys at four delays, so
not sixty independent draws:

| arm | gear | won | fell | Inferno broken in |
|---|---|---|---|---|
| the rule off | the line's | 59 of 60 | 47 | 47 of 60 |
| going for the arms | the line's | 59 of 60 | 44 | 59 of 60 |
| the arms ignored | the line's | 60 of 60 | 41 | 48 of 60 |
| the rule off | plain | 50 of 60 | 79 | 46 of 60 |
| going for the arms | plain | 54 of 60 | 44 | 55 of 60 |
| the arms ignored | plain | 50 of 60 | 78 | 47 of 60 |

Going for the arms breaks Inferno in more fights in either gear. In the line's
gear it wins as often; in plain gear it won four more, with 44 falls and not
79. Ignoring the arms is much the same fight as with the rule off.

With the first delay alone, one fight on each of the 15 keys, going for the arms
won 14 of 15 where the rule off won 15 of 15, in both gears. In those fights
Inferno's first break came at frame 4,092 in the median, not 5,581 (plain:
4,017, not 4,155); a fight with no break counts as last in that median.
(`build/attempts/wt/v058-bosses2/inferno3/lab/tables.txt`; cce5f1c9b's ROM.)

**Two shields.** Under the break-alone rule, one fight a key, going for the
arms: one shield won 14 of 15 with 16 falls (plain 15 and 10), two 15 and 9 (15
and 10), three 15 and 8 (15 and 7). Two and three both do; at three the two
arms are the whole gauge and Inferno's own keys count for nothing.
(`build/attempts/wt/v058-bosses2/inferno2/lab/`.)

**Tried first and dropped: the arms guard the engine.** While both arms stood
unbroken nothing could take Inferno's shields, or, in a second version, its
last one. It was a tax. With the last shield guarded and 4, 2 and 2 shields, a
party that read it won 26 of 30 in the line's gear and 19 of 30 in plain; one
that ignored it won 12 of 15 and 3 of 15. The longer fight brought Delta Hit
and its stone. Neither fewer shields nor a milder answer to a fallen arm mended
it. A trick should pay the player who reads it and leave the others where they
were. (`build/attempts/wt/v058-bosses2/inferno/lab/`; the code is 659cfd76a's.)

**Break story.** SABIN's spear and SHADOW's throws (Ranged) key Inferno; CYAN's
katana keys both arms (SABIN's claws did until they became Dagger,
2026-11-24); bolt is SHADOW's Bolt Edge. "SABIN's Fire Knuckle
healed Inferno"
(route-wor-kefka-tower.md section 6): the absorb triangle bites.

**On the line.** Won in 8,579 ticks, no death; Inferno broken at 6,145
with 11,113 of 30,800 HP; the arms' gauges never reached 0
(`wor_kt_inferno.log:1985`, :2607). Over draws: 11 or 12 of 12 (section
6). All before its arms counted.

### 25. Atma — the tower's north

Party 2 (`wor_kt_atma.log:5252`). Formation 482, event battle 112;
optional, with a save point behind him.

**Built.** 10 shields; spear, katana (`ot6_hud.asm:3455-3458`); no
weakness, absorbs five elements. "the atmaweapon's row, the rematch".

**Script** (`ai_script.asm:8103-8154`). Vanilla's longest fuse, armed by
the party's hits:

```
8104:         if_monster_switch_set 0
8105:                 dlg $83
8106:                 short_glow MONSTER_1
8107:                 attack NOTHING
8108:                 wait
8109:                 short_glow MONSTER_1
8110:                 attack NOTHING
8111:                 wait
8112:                 long_glow MONSTER_1
8113:                 set_target NOTHING
8114:                 attack ULTIMA
8115:                 clr_monster_switch 0
```

`dlg $83` is "Unknown light surrounded Atma!". The switch is set by the
thirteenth counter (:8147-8154; measured, section 1.1), and while it is
set he does not counter.

**Hook.** The charge the party arms. Thirteen blows and he stops attacking
for two whole turns to gather light, then Ultima. The AtmaWeapon's fuse
came on his schedule; this one comes on the party's, and it pays two free
turns to whoever is ready for it. Hits in a break window do not count
(section 1.1).

**Telegraph.** Vanilla's, unchanged, and **built** (#561, section 1.3;
`battle_atma`). The **!** stands from the line to Ultima, which comes on
his second turn after it. A break in between cancels it: the script waits
nowhere, monster switch 0 and battle variable 3 read clear, his first
turns back hold no Ultima, and the line returns only after thirteen more
counted hits ("the tally climbed from 0 to 13 before the second line, as
before the first"). Hits on him while he is Broken count for nothing.
Before, a break delayed Ultima to his second turn back
(build/attempts/wt/v051-fuse/measure/atma.log). Nothing in the script
changed.

**Shields.** 10, one under the AtmaWeapon's 11; proposed 12.

**Break story.** MOG's spear is party 2's one class key; CELES's blade,
LOCKE's Wing Edge and STRAGO's rod do not key it. No element helps.

**On the line.** Won in 6,611 ticks, no death; broken at 3,183 with
44,055 of 55,000 HP (`wor_kt_atma.log:4415`, :5252). Fifteen party
actions in all. Whether the light came is not measured: the log names no
monster action. Over draws: 12 of 12, 0 deaths (section 6).

### 26. Gold Drgn — the tower's west

Party 2 (`wor_kt_guardian.log:10446`). Event battle 135.

**Built.** 6 shields; spear, katana (`ot6_hud.asm:3459-3462`); weak
water, absorbs bolt.

**Script** (`ai_script.asm:7047-7118`). **The telegraph already exists in
vanilla, line and all.** Five Fights arm it (measured, section 1.1), in
the counter:

```
7105:         if_cmd FIGHT
7106:         if_battle_switch_clr 0, 0
7107:                 add_monster_var 1
7108:                 if_battle_var_greater 36, 4
7109:                 if_battle_switch_clr 0, 0
7110:                         set_battle_switch 0, 0
7111:                         dlg $73
```

"Gold Dragon begins to store energy!" It then counts two of its own
turns and fires Bolt 3 on the whole party on the third (:7048-7058).
Magic is answered with Bolt instead (:7115-7117), and it wraps itself in
Reflect when a member wears it (:7059-7078).

**Hook.** Fights wind it, spells do not. The player chooses how to hit:
steel is safe four times and the fifth starts the clock, magic is answered
at once and never starts it.

**Telegraph.** Vanilla's, unchanged, and **built** (#561, section 1.3;
`battle_golddrgn`). At three turns it is longer than the contract's one.
The **!** stands from the line (its counter's, on the fifth Fight) to
Bolt 3. A break in between cancels the charge: battle switch 0, the turn
count and the Fight count read clear, its first turns back hold no Bolt 3,
and the line returns only after five more Fights. Its arming block holds a
`dlg`, so before this it ran while the dragon was Broken and Fights in the
window could light the charge on a Broken dragon (section 1.1); a fuse's
announce is no story now, so Fights on a Broken dragon count for nothing,
as hits on a Broken Atma never did.

**Shields.** 6, the floor's number; proposed 8. "It may be too easy for an
eighth dragon" (route-wor-kefka-tower.md section 6).

**Break story.** MOG's spear; CELES's blade and LOCKE's Wing Edge do not key
it. STRAGO's Aqua Rake is its water.

**On the line.** Won in 4,019 ticks, no death; broken at 1,934 with
22,733 of 32,400 HP; nine of the ten actions were Fights
(`wor_kt_guardian.log:9891`, :10446), enough to arm the charge. Whether
Bolt 3 fired is not measured: the log names no monster action.

### 27. Skull Drgn — the tower's east

Party 3 (`wor_kt_guardian.log:3979`). Event battle 136.

**Built.** 6 shields; ranged, blunt (`ot6_hud.asm:3463-3466`); weak
fire and holy, absorbs poison.

**Script** (`ai_script.asm:7123-7142`). A fixed bar of four beats, no
conditions:

```
7125:         attack BATTLE, CONDEMNED, ELF_FIRE
7126:         wait
7128:         attack BATTLE, CONDEMNED, SPECTER
7129:         wait
7131:         attack BATTLE, CONDEMNED, ELF_FIRE
7132:         wait
7133:         set_target RAND_CHAR
7134:         attack DISASTER
```

Disaster is Dark, Imp, Condemned, Mute, Muddle and Float on one member
(`attacks.txt`).

**Hook.** A four-beat bar. The fourth beat is always Disaster, the only
turn in the game's dragons with no dice in it. A player can count it.

**What it gets, and built** (section 7.1; `battle_skulldrgn`): its own lost
line, "Skull Dragon lives on magic pwr!" (battle dialogue `$75`, which no
script spoke), on its first turn, with the first beat of its bar. It is the
second fight whose MP is worth attacking, and the one that says so, before
the party has spent anything. It is true in vanilla: its record holds 1,999 MP
and the flag "dies at 0 MP" (`monster_prop.dat` `$151` +`$0a`, +`$12` bit 0).
The flag reads MP damage only, so one block at the head of its script covers a
pool its own spell empties to zero: it falls on its next turn and leaves what
it carries. Its four beats stay as they are, Disaster unannounced: a player
can count them.

**The pool: vanilla's 1,999, kept by lab.** It was expected to be too small.
It is not, because the fight itself is short. The party: CYAN 55, SHADOW 56,
SABIN 40, GOGO 46. On the drain lines Ramuh comes off EDGAR (party 1: Y, the
menu, Y) and onto SHADOW, and he and GOGO Rasp in place of attacking while
the other two break and hit. SHADOW's Rasp takes 185, 417 with a point of
boost, and 1,604 with a point on a Broken dragon. 14 distinct keys an arm;
every fight was won.

| line | pool | shields | gear | frames, least / median / most | fell to MP | members who fell |
|---|---|---|---|---|---|---|
| breaking and HP | | 6 | the line's | 4,225 / 4,901 / 11,662 | | 7 |
| draining | **1,999** | **6** | the line's | 5,001 / 5,650 / 9,060 | 13 of 14 | 1 |
| draining | 3,000 | 6 | the line's | 5,377 / 6,234 / 13,255 | 4 of 14 | 4 |
| breaking and HP | | 8 | the line's | 4,895 / 7,033 / 11,662 | | 11 |
| draining | 1,999 | 8 | the line's | 6,411 / 7,769 / 13,187 | 4 of 14 | 7 |
| breaking and HP | | 6 | plain | 3,827 / 4,572 / 6,598 | | 3 |
| draining | 1,999 | 6 | plain | 5,015 / 5,930 / 15,655 | 8 of 14 | 4 |

So draining is a little slower and, in the line's gear, safer; breaking helps
it, since a Broken dragon loses four times the MP. At 3,000 the party's other
blows kill it first and the Rasps were for nothing. Its own spells cost it 20
MP at a time, so it never runs dry by waiting. ("Plain" is block 24's: no
Ribbon on SHADOW and nothing that absorbs, nulls or halves. The labs had no
party of strong casters; TERRA's or RELM's Rasp would be faster, and so would
their attacks.) (`build/attempts/wt/v058-bosses2/skull/lab/`.)

**Shields.** 6, kept by the same labs; the survey proposed 8. With eight the
break comes late, the big Rasps with it, and the dragon falls to HP in ten
fights of fourteen: the MP line stops being one.

**Break story.** SABIN's Blitz and fists (Blunt) and SHADOW's throws
(Ranged) key it. Fire is SHADOW's skean and SABIN's; holy is Aura Bolt.

**On the line.** Won in 5,420 ticks, no death; broken at 3,847 with
15,162 of 32,800 HP (`wor_kt_guardian.log:3529`, :3979).

### 28. Guardian — the chamber's middle

Party 2 (`wor_kt_guardian.log:61064`). Battle 140, record `$112`; the
WoB's `$111` keeps no gauge.

**Built.** 10 shields; spear, ranged (`ot6_hud.asm:3439-3443`); weak
bolt and water.

**Script** (`ai_script.asm:3674-3788`). Four programs, each announced and
each ending in another boss's finisher. The third and fourth:

```
3711:                 dlg $80
3713:                 attack TEK_LASER, DIFFUSER, DIFFUSER
3714:                 wait
...
3719:                 dlg $67
3722:                 dlg $3c
3724:                 dlg $45
3726:                 attack WAVECANNON
...
3741:                 dlg $65
3743:                 short_glow MONSTER_1
3746:                 set_target NOTHING
3747:                 attack FLARE_STAR
```

"Ran Air Force's battle program!", three turns, then "Wave Cannon! Count
down!! Count 3! Count 2! Count 1!" and the shot in one turn; "Ran Atma's
battle program!", three turns, "Vast energy focused" and Flare Star in
one turn. Between programs it runs its basic one (:3775-3780).

**Hook.** A boss rush in one body. It plays Ultros, Dadaluma, the Air
Force and Atma in turn, and each program's name tells the player which
finisher is three turns away. A memory test of the World of Balance.

**Telegraph.** None: **stays vanilla** (section 7.1). Each program's name is
said three turns before its finisher.

**Shields.** 10, the capstone band.

**Break story.** MOG's spear and LOCKE's Wing Edge (Ranged); CELES wants
Bolt. STRAGO's Aqua Rake is its water.

**On the line.** Won in 7,496 ticks; broken at 4,252 with 46,711 of
60,000 HP; one death, MOG from full HP in one action
(`wor_kt_guardian.log:59863`, :60228, :61064). Over draws: 11 of 11
(section 6).

### 29. Doom — the west column

Party 3 (`wor_kt_doom.log:23003`). Formation 468, event battle 98.

**Built.** 10 shields; katana, ranged (`ot6_hud.asm:3444-3447`); weak
holy, absorbs ice and poison.

**Script** (`ai_script.asm:5861-5913`). At half his HP, in the counter,
with vanilla's line:

```
5901:                 if_hp SELF, 32640
5902:                 if_monster_switch_clr 1
5903:                         short_glow MONSTER_1
5904:                         short_glow MONSTER_1
5905:                         dlg $88
5907:                         set_target SELF
5908:                         set_status IMAGE
5909:                         set_status REFLECT
5910:                         set_status HASTE
```

"Doom's aura is shaking!" From then on he casts ForceField every 20
counts, up to eight times (:5865-5871), marks a member with Targetting,
and opens his next turn with Demon Rage on the mark (:5862-5864,
:5877-5885).

**Hook.** The field closes. Each Force Field nulls one more element,
chosen at random, for everyone on the field (vanilla's spell, special
effect `$31` in `attacks.txt`; its reach is not measured here); eight
casts and no element lands. His one vanilla weakness, holy, can be shut
by the first cast or the eighth.
The classes stay open: this is the fight where the weapon is the key that
cannot be taken. Octopath's locked weaknesses, from vanilla's own spell.

**Telegraph.** None: **stays vanilla** (section 7.1). Targetting marks a member and
his next turn begins with Demon Rage on the mark.

**Shields.** 10.

**Break story.** CYAN's katana is Katana (SABIN's claws are Dagger since
2026-11-24 and do not key him), SHADOW's throws Ranged; holy is SABIN's Aura Bolt. His phase change runs
even while he is Broken (its block holds a `dlg`), and its Haste shortens
his breaks (bosses-wob.md:77-80).

**On the line.** Won in 10,754 ticks; broken at 5,452 with 25,589 of
63,000 HP; one death, SABIN to Ice 3 holding three points
(`wor_kt_doom.log:21332`, :21618, :23003). Over draws from Guardian's
save: 9 of 9 once the bench is levelled and dressed against ice
(route-wor-kefka-tower.md finding 6).

### 30. Goddess — the east column

Party 1 (`wor_kt_goddess.log:2124`). Formation 469, event battle 99.

**Built.** 8 shields; spear, ranged (`ot6_hud.asm:3448-3450`); no
weakness, absorbs bolt and holy.

**Script** (`ai_script.asm:5918-5956`). Every Fight is answered with Love
Token (:5949-5952), which makes its target take her hits; Charm and
Lullaby sit in her rotation; after eight hits, once, Overcast
(:5919-5925), which turns whoever falls into a Zombie. Under 32,640 HP
the rotation changes, and its third turn is:

```
5933:                 set_target NOTHING
5934:                 attack BOLT_3, QUASAR, QUASAR
```

**Hook.** She borrows the party. Love Token makes the member who struck
her into her shield, Charm turns one against the rest, and Overcast keeps
the fallen. Other bosses have adds; hers are the player's own.

**Telegraph.** None: **stays vanilla** (section 7.1). 

**Shields.** 8; proposed 10.

**Break story.** EDGAR's AutoCrossbow and Drill and SETZER's cards or
darts: two of four hold a key; TERRA's sword and RELM's brush do not. No element helps.

**On the line.** Won in 6,242 ticks, no death; broken once, at tick
4,635 with 19,159 of 44,000 HP (`wor_kt_goddess.log:1686`, :2124). Over
draws: about 7 or 8 of 9 (route-wor-kefka-tower.md finding 6).

### 31. Poltrgeist — the middle column

Party 2 (`wor_kt_poltergeist.log:61829`). Formation 470, event battle
100.

**Built.** 8 shields; ranged, blunt (`ot6_hud.asm:3451-3454`); weak
poison, absorbs fire and wind.

**Script** (`ai_script.asm:5961-6000`). A two-step kill ahead of the
rotation, and a counter on every hit:

```
5966:         if_status_set CHAR_SLOT_1, STOP
5967:                 attack BLASTER
5968:                 end_if
...
5988:         attack BATTLE, SHRAPNEL, STOP
...
5996:         if_hit
5997:                 add_battle_var 3, 1
5998:                 attack NOTHING, FIRE_3, NOTHING
```

Blaster is Death (`attacks.txt`). Eight hits draw Wave Cannon
(:5962-5965).

**Hook.** The executioner: he Stops a member, and his next turn kills
whoever is Stopped. And every hit is answered, one time in three, with
Fire 3. Few large actions, and a Stop to answer inside one turn. Flagged
in 2.1 as the Tentacles' shape; if that is too close, the Fire 3 answer
is the hook.

**Telegraph.** None: **stays vanilla** (section 7.1). Stop is the warning and
Blaster the move, one turn apart.

**Shields.** 8; proposed 10 with care (section 3.2, 3).

**Break story.** The thinnest in the tower. STRAGO's rod (Blunt; the leg
hands him the Pearl Rod for it, route-wor-kefka-tower.md section 5) and
LOCKE's Wing Edge (Ranged) are the party's class keys; CELES and MOG hold
none. Poison is its vanilla weakness, the Tritoch wearer's spell.

**On the line.** Won in 18,367 ticks, no death; broken twice, at 6,922
and 16,611 (`wor_kt_poltergeist.log:58951`, :61313, :61829). It is the
longest tower fight by a factor of two. Over draws it was the tower's
coin flip before the bench was levelled: 6 of 11, three or four deaths in
every win (section 6).

## The final battle

One battle, four formations (`FinalBattleIDTbl`,
`battle_main.asm:12759-12760`: 471, 512, 513, 514); the fallen are
replaced between tiers in the order the player set
(route-wor-the-end.md findings 1-2). On the line the front four are
TERRA, CELES, STRAGO, RELM, and Kefka is finished by CYAN, SHADOW, STRAGO
and RELM (`wor_kefka.log:3839`, :21328).

### 32. The three tiers

**Built.** Short Arm 6, Long Arm 6, Face 8; Hit 6, Tiger 6, Tools 6,
Magic 8; Girl 3, Sleep 8 (`ot6_hud.asm:3473-3504`). Each tier's bodies
between them take every hand.

**Script** (`ai_script.asm:7360-7592`). The moves that decide these tiers
are on deaths and last stands, not on turns:

```
7430:         if_num_monsters 0
7431:         if_self_dead
7432:                 set_target NOTHING
7433:                 attack QUAKE               ; the Face
...
7535:         if_self_dead
7537:                 attack SPECIAL             ; the Hit, then nine Battles
...
7553:         if_num_monsters 1
7554:                 set_target ALL_DEAD_MONSTERS
7555:                 attack LIFE_2              ; the Girl, alone
...
7583:         if_self_dead
7585:                 attack SPECIAL             ; the Sleep: Calmness, twice
```

**Hook.** Kill order as the puzzle, three times over, with a roster
behind it. The Face's death is a Quake; the Long Arm alone answers every
action with three Shock Waves (:7389-7394); the Hit dies swinging ten
times; the Girl raises the Sleep; the Sleep's death kills two.

**Telegraph.** None proposed: these are bodies of one battle, and the
battle's telegraph is Kefka's. Their dying attacks are what open question
4 would touch: "The third tier kills on its way out"
(route-wor-the-end.md finding 3).

**Shields.** On the band; the Face's 8 unchipped on the line (section
3.2, 6).

**On the line.** Tier 1: 11,466 ticks, no death, one break (the Long
Arm). Tier 2: 32,045 ticks, six breaks, no death. Tier 3: 22,948 ticks,
two breaks and five deaths, three of them to the Sleep's Meteo
(`wor_kefka.log:14715`, :15347, :15992: "by slot 3 cmd $0C atk $DF").

### 33. Kefka

**Built.** 16 shields, every hand (`ot6_hud.asm:3505-3510`); no weakness,
nulls poison. Decided (#514): "Kefka holds the most shields of any boss"
(route-wor-the-end.md section 6).

**Script** (`ai_script.asm:6005-6076`). Vanilla gives the last boss a
one-turn fuse with a line:

```
6024:         if_hp SELF, 32640
6025:                 dlg $8c
6027:                 set_battle_switch 0, 0
6028:                 set_battle_switch 0, 1
6029:                 kefka_head MONSTER_1
6030:                 wait
6031:                 set_target NOTHING
6032:                 attack GONER
```

"The end comes...beyond chaos.", his head, and Goner on the next turn;
two turns of attacks follow and the block starts again, so under 32,640
HP the line returns every fourth turn. Above it his first turn is Fallen
One on the whole party with no warning (:6044-6046). Low, a hit draws
HyperDrive or Ultima (:6065-6076), but not while the fuse's switch is
set.

**Hook.** The whole roster's fight: who stands in front is the order the
player chose, and the fallen are replaced from it. And the last boss is
the one vanilla already wrote to the contract.

**Telegraph.** Goner, vanilla's, unchanged (the owner, 2026-11-23: it
"sounds well integrated with the game"), and **built** (#561, section 1.3;
`battle_goner`). The **!** stands from the line to Goner, his next turn.
A break in between cancels it: battle switches 0 and 1 read clear, so his
counters stand again, and since his HP is what arms him he says the line
again on his first turn back; Goner needs the full turn after that. Before,
a break delayed Goner to his first turn back with no new line
(build/attempts/wt/v051-fuse/measure/goner.log). Fallen One, the move that
costs the line its fights (route-wor-the-end.md 5.2-5.4), has no announce
and is not his telegraph.

**Shields.** 16, decided.

**Break story.** Every hand keys him; no element does.

**On the line.** Won in 17,138 ticks; broken once, at tick 9,237 with
37,134 of 62,000 HP, above Goner's line; one death, CYAN from full HP in
one action (`wor_kefka.log:19014`, :19353, :21328). Over draws at 16: 44
of 44 where met, one known open key (route-wor-the-end.md 5.5, section
6).

## 5. Set-pieces and event fights with no contract

| fight | row | why no contract |
|---|---|---|
| Phunbaba, TERRA alone (battle 128, `$16A`) | 0 (`ot6_hud.asm:2796-2799`) | invincible (`ai_script.asm:7789-7792`); her loss is the story (`wor_terra.log:1762`: "LOST after 1729 ticks") |
| Zone Eater (`$171`) | 0 (:3152-3156) | the fight is to be Engulfed |
| the goddess Chadarnook (`$11E`) | 0 (:2963-2965) | the wrong body of block 11 |
| the Presenter's shell (`$101`) | 0 (:2783-2785) | the wrong body of block 3 |
| Owzer's paintings and the house's event fights (formations 287-290) | the species' own rows; Still Life 4 (:2960-2962) | ordinary species met by event |
| the Tzen house's two chests (Pm Stalker x4) and the Veldt cave's chest (Allo Ver) | the species' own rows | ordinary species in a chest (wor-coverage.md section 12) |
| the Colosseum's Siegfried, Chupon and SrBehemoth | :3306-3317 | one fighter, auto-battled |

## 6. The CzarDragon: a ninth dragon

The idea: the unused CzarDragon as an optional superboss once the eight
dragons fall, in the role Octopath's hidden final boss plays. Feasibility,
from the ROM.

**What exists.**

- A monster record, `$137`: level 83, 60,001 HP, 60,000 MP, speed 30,
  attack 13, defence 102, magic defence 153, no weakness, absorb or null,
  0 XP and 0 GP (`monster_prop.dat` row `$137`; `rows.txt`).
- A name, "CzarDragon" (`ff6/src/text/monster_name_en.json:321`).
- A graphic and palette of its own name, `czardragon.4bpp`
  (`ff6/src/gfx/monster_gfx.asm:91`, :535, :746). The Doom Drgn and the
  Blue Drgn wear the same graphic (:833, :1134); the CzarDragon's own
  entry is :1107.
- An entrance line nothing plays, battle dialogue `$4C`: "Mwa, ha ha...
  Humans and their desires! I'm free at last! I bring you destruction...
  I bring you terror... I am Czar... Prepare yourselves!"
  (`monster_dlg_en.json:87`; no `dlg $4c` in `ai_script.asm`).
- A formation, 561, the CzarDragon alone (`formations.txt`).
- Steal and drop slots, empty (`monster_items.asm:1882-1884`); Sketch and
  Control entries (`monster_sketch.asm:322`, `monster_control.asm:337`).
- The count it would hang on: event variable 6, counted down by the
  routine every dragon's death calls (`_cc1f9f`, `event_main.asm:81380`,
  called at :28216, :80362, :80390, :81461, :81471, :84738, :86881,
  :89695), which at the last gives Crusader ("Defeated all 8 dragons...
  Dragon Seal broken!!", :81430-81453).

**What does not.**

- A script: `attack BATTLE / end` (`ai_script.asm:6479-6483`).
- A way in: formation 561 is "in no group" (break-coverage-wob.md:389)
  and no event calls it. Seven event battle groups have no call site and
  could be pointed at it (74, 83, 91, 51, 52, 60, 61:
  `ot6_hud.asm:3602-3623`).
- A gauge: its row is 0, in the table of bodies no battle deals
  (`ot6_hud.asm:3610-3611`); `tools/check_shield_rows.py` holds it there
  until a formation deals it.
- A place, a reward, a reason to come. Crusader is already paid by the
  eighth dragon.

**What it would take.** An event (a hook after `give_genju CRUSADER`, or
a place that opens then), a repointed battle group, a script, a row, a
reward, a leg and a suite. The script needs unit A's room (section 1.2)
and nothing else new. The vanilla tools fit the role: Guardian already
shows how one body runs other bosses' programs by name, so the natural
design is **the eight dragons in one body**, each phase wearing one
dragon's key and ending in its signature (Cyclonic, Absolute 0, Pearl,
Flare Star, Quake, Rippler, the stored Bolt 3, Disaster), with the hooks
this document gives them. That makes it the exam for the eight dragons'
blocks, as Octopath's hidden boss is the exam for its eight. Size: one unit of
the build order, after the dragons are built, plus the owner's answers to
question 12.

## 7. Build order

Units of two to four bosses. Each boss gets a suite named as the WoB's
are (`battle_vargas`, `battle_ultros4`): `battle_<boss>`, booting the
graph's capture before the fight, asserting the announce, the move
landing on its turn unbroken, the move absent after a break in the fuse,
and a negative for each. The row suites (`battle_breakwor_<arc>`) keep
checking rows. Each unit ends with its leg's sweep by distinct battle
key, before and after.

| unit | bosses | what it builds | suites |
|---|---|---|---|
| A (**built**, section 1.3) | Atma, Gold Drgn, Kefka (and the WoB's AtmaWeapon) | the machinery of 1.2 on fuses vanilla already wrote: the script block moved, the cancel store, the species table, the lit-fuse mark, the roll condition. No change to those scripts | `battle_fuse` (the table, the block, the worked example), `battle_atma`, `battle_golddrgn`, `battle_goner`, `battle_atmaweapon` |
| B (**built**, section 1.5) | Tentacles, Dullahan, Phunbaba | the first authored lines; the hostage release; the hit counter cleared by a break | `battle_tentacles`, `battle_dullahan`, `battle_phunbaba` |
| C (**built**, section 1.5) | Chadarnook, Umaro, Tritoch | a window fight, a buff denied, a command-keyed boss | `battle_chadarnook`, `battle_umaroboss` (`battle_umaro` is UMARO's own kit), `battle_tritoch` |
| D (**built**, section 1.6) | Storm, Ice and Red Dragons | the growing gauge; a rotation fuse; a clock reset by the break | `battle_stormdrgn`, `battle_icedragon`, `battle_reddragon` |
| E (**built**, block 13) | MagiMaster (White Drgn and Doom Gaze stay vanilla) | his MP pool, sized by lab; "No MP!" | `battle_magimaster` |
| F (**built**, block 18) | Dirt Drgn (SrBehemoth and Hidon stay vanilla) | 50 Gs announces Quake; its shields by lab | `battle_dirtdrgn` |
| G (**built**, block 21) | Blue Drgn (the Stooges and Wrexsoul stay vanilla) | its Slow announces Rippler; its shields by lab | `battle_bluedrgn` |
| H (**built**, blocks 24 and 27) | Inferno, Skull Drgn (Guardian stays vanilla) | the arms whose breaks count; the Skull Dragon's line, its MP pool and shields by lab | `battle_inferno`, `battle_infernotake`, `battle_skulldrgn` |
| I (**settled**, 2026-12-17) | none (Doom, Goddess and Poltrgeist stay vanilla) | counts kept as they are: Doom 10, Goddess 8, Poltrgeist 8. A lab of 8, 10 and 12 shields on each statue's own leg (12-20 distinct keys each, `build/attempts/wt/v063-statues/`) found every count won 90-100% of the time with no significant change in wins; higher counts only lengthened the Goddess and Poltrgeist fights and raised the Goddess's deaths (28, 43, 61 over 20 keys at 8, 10, 12). The curve's band alone was no reason to make them longer | the row suites |
| J | none (KatanaSoul, Master Pug, Pugs and the Presenter stay vanilla) | nothing | none |
| K | the CzarDragon, if wanted | section 6 | `battle_czardragon` |

A comes first because everything else stands on it and it changes no
script. B is next because it is where a new player meets the contract. I
is late because the statues are the fights closest to a coin flip today.
The dragons' shield changes (section 3.2, 1) ride with D, G and H as
labs.

### 7.1 Units E to J against the gimmick rule

The owner, 2026-11-28: "for fights that already have a gimmick (eg whelk,
vargas, magi master, chupon, tentacles, zone eater, maybe more..) no need
to change it. let's just flesh out boss fights that are less interesting up
to the level of those fights." Each body's script was read again for this
(`ai_script.asm`, by label). The question for each: does vanilla's script
already ask something of the party that no other boss asks? If yes it stays
as it is, shield row aside.

Dying attacks stay as vanilla has them, also when the boss dies Broken
(decided 2026-12-07; question 4): they are those fights' own tricks.

| boss | what vanilla already does | decision |
|---|---|---|
| White Drgn | In a tower where every command is a spell, `if_cmd MAGIC / set_target ALL_CHARS / attack DISPEL, DISPEL, NOTHING`: two spells in three strip the party of everything it has put up | stays vanilla |
| MagiMaster | `if_hit / set_target SELF / attack WALLCHANGE` and `if_self_dead / set_target NOTHING / attack ULTIMA` | his script stays; he gets a pool worth draining (below) |
| Doom Gaze | `attack NOTHING, ESCAPE, ESCAPE` on the third turn, his HP kept between meetings: a hunt over several battles. A break already holds him | stays vanilla |
| SrBehemoth, twice | `dlg $7c` "Enemy's coming from behind!", `chars_right_to_left`, `change_battle 424`: the party turns round and the corpse has the first one's elements inverted. The corpse kills sleepers: `if_status_set CHAR_SLOT_1, SLEEP / dlg $8a` "4 attacks!!" and four blows | stays vanilla |
| Hidon | `if_num_monsters 1 / short_glow MONSTER_1 / attack GRANDTRAIN`: felling his four Hidonites brings the one Lore only he teaches, and `restore_monsters` brings them back | stays vanilla |
| Dirt Drgn | Everything it casts is earth, so Float answers all of it, and `if_status_set RAND_CHAR, FLOAT / attack FIFTY_GS` pulls Float down. But nothing follows the fall: the next turn is the same roll of three as any other (`attack BATTLE, QUAKE, QUAKE`), and to a party on the ground, or one in Cherub Downs, the trick never shows | the fall is followed by Quake, announced (below) |
| Dream Stooges | `if_monsters_alive {1, 2, 3} / attack DELTA_HIT`, `if_monsters_dead MONSTER_2 / attack LIFE_2`, `dlg $5b` "Larry ran away" and `dlg $64` "Larry came back": a kill order among three jobs | stays vanilla |
| Wrexsoul | `attack ZINGER`: he hides in a member and only that member's fall brings him out | stays vanilla |
| Blue Drgn | `attack SLOW` on itself, then `attack RIPPLER` on a Hasted member: a trade of statuses. Both in one turn, so the player sees a Slow and a lost Haste and not the trade | a turn between the two |
| Inferno | `if_monsters_dead MONSTER_4 / if_monster_timer 20 / restore_monsters MONSTER_4`: arms that grow back. Number 128 is that fight already, and the Delta Hit block is the Stooges' own | an arm broken or felled takes two of its shields (block 24) |
| Skull Drgn | Three rolls of three and `attack DISASTER`. No trick a player could name, but a lost line, `$75` "Skull Dragon lives on magic pwr!", 1,999 MP and the flag "dies at 0 MP" | its line, and the MP fight it describes |
| Guardian | `dlg $7e` "Ran Ultros's battle program!" and its three sisters, each ending in that boss's finisher | stays vanilla |
| Doom | `dlg $88` "Doom's aura is shaking!", then ForceField every 20 counts: the elements close one by one; Targetting marks whom he hits next | stays vanilla |
| Goddess | `if_cmd FIGHT / attack NOTHING, NOTHING, LOVE_TOKEN`, Charm, Overcast: she fights with the party's own members | stays vanilla |
| Poltrgeist | `if_status_set CHAR_SLOT_1, STOP / attack BLASTER`: whoever is Stopped dies on his next turn. Stop is the announce | stays vanilla |
| KatanaSoul | `if_battle_timer 40 / dlg $63` "KatanaSoul's power up!"; Fights counted and answered with his Special, spells with thrown blades and `cmd GP_RAIN` | stays vanilla |
| Master Pug | `if_weak_element SELF, ICE / attack NOTHING, FIRE_3, FIRE_3`, one block an element: the spell it casts names its weakness | stays vanilla |
| Pugs | They step forward each turn and stab on arrival; three Fights push one back | stays vanilla |
| the Presenter | `if_hit / attack NOTHING, NOTHING, GIGA_VOLT`: the shell is the wrong target, the Whelk's trick on purpose | stays vanilla |

Five fights get one thing each. No two are alike: a wizard who can be
drained in secret (MagiMaster), a dragon that says it can be drained (Skull
Drgn), a fall and then a quake (Dirt Drgn), a theft to interrupt (Blue
Drgn), two arms whose breaks count (Inferno).

**MagiMaster.** Most of the owner's design is in the game already, unseen.
Vanilla gives his record the flag "dies when MP runs out" (`monster_prop.dat`
`$166` +`$12` bit 0, read by `ApplyDmgMP`, `battle_main.asm`: MP damage that
takes the pool to zero runs the same death as HP damage). The death runs his
counter, `attack ULTIMA`, which costs 80 MP. A cast that cannot be paid for
is refused in `CalcAttackEffect`, a monster's as a character's, and vanilla
shows a message for it: battle message `$28`, "Need MP". What hides all this
is his pool: 50,000 MP, which no party drains. So he needs a smaller pool,
chosen by lab, the message's words, "No MP!", for everyone, and a block of
script for a pool his own last spell empties. No code. A
MagiMaster killed by HP with 80 MP or more left still casts his Ultima; one
left with less cannot pay, whichever way he falls. He is not announced
("No MP!" is what the player earns, the owner's exception to "don't announce
anything that won't happen").

**Dirt Drgn.** Its clock already comes every 20 counts. Today it looks at
one random member and casts 50 Gs if that member floats. It will cast 50 Gs
every time, say "Dirt Dragon got mad!" (`$74`, a vanilla line no script
speaks), and cast Quake on its next turn. Quake leaves its ordinary rotation,
Magnitude8 and Slide taking its picks, so it comes only announced. The party
that never thought of Float is shown every minute or so why it would help, the
party that cast Float has one turn to cast it again, and a break stops the
quake. A clock and a certain move is the Red Dragon's shape; what sets this
one apart is the second answer, which needs no break.

## 8. Open questions for the owner

Each can be answered in a sentence.

1. **After a break cancels a fuse, must the trigger be earned again?**
   Either the boss announces again on its first turn back (one store, no
   table), or the break also clears what armed it: eight more hits on
   Dullahan, a fresh clock for the Red Dragon, Umaro's cherry gone.
   **Answered: earned again** (built, section 1.3). A clock a break
   restarts keeps running through the break, so a clock shorter than a
   break (2,159 frames) is due again on the boss's first turn back; if a
   fresh clock after recovery is wanted for the Red Dragon, unit D resets
   it at the break's end instead.
2. **May a telegraphed move become certain on its turn** where vanilla
   rolled it one time in three or two in three (Absolute 0, Cyclonic,
   Quasar, Doom Gaze's Escape)? **Answered: it must be.** An announced
   move always fires; the roll, if kept, is made before the announce and
   decides whether the sequence starts (`if_roll`, section 1.3).
3. **Does the boss still attack on the turn it announces?** Proposed yes:
   the line rides on a turn it already takes, so vanilla's count of
   attacks is unchanged. Octopath's bosses spend the turn.
4. **Should a boss killed while Broken lose its dying attack?**
   MagiMaster's Ultima, the Sleep's two Calmness, the Hit's ten blows,
   the Face's Quake, the Ice Dragon's Surge. Today a dying counter runs
   in full (bosses-wob.md:55-57). Story on a death (the death animation,
   a scene) would still play. **Answered: no**; they stay as vanilla has
   them (2026-12-07). MagiMaster at zero MP cannot pay for his (7.1).
5. **One telegraph a boss, or one a phase** where vanilla wrote several
   (Guardian's four programs)? **Moot:** Guardian stays vanilla (7.1).
6. **Kefka's telegraph: Goner, which vanilla announces, or Fallen One,**
   which is what the line loses to? **Answered: Goner** (built).
7. **The eight dragons: one shield count or a ladder?** And is the Storm
   Dragon's 14 the dragons' number, or its own hook (the gauge that
   grows)?
   **Settled by lab (2026-12-17): counts kept as they are.** Ice, White,
   Dirt, Blue, Gold and Skull won every key at both 6 and 8; 8 only made
   the fights longer and let fewer breaks cancel a telegraph. The Red
   Dragon wins 14 of 14 at 6 and at 8, 6 being about 6% shorter; it keeps
   its 8. The Storm Dragon's growing gauge is its own hook, not the
   dragons' number: it is the one dragon with teeth (0.89 a key, 0.99
   within two tries), and flat 14 is the longest dragon fight and no
   safer. Evidence: `build/attempts/wt/v063-dragons/`.
8. **Atma under the AtmaWeapon's 11:** raise the rematch to 12?
   **Settled by lab (2026-12-17): no, Atma keeps 10.** At 12 he wins 4 of
   15 keys against 12 of 15 at 10 (sign test p=0.008), with three times the
   falls and almost no breaks; at 10 he already matches "lose once, win the
   second time" (0.80 a key, 0.96 within two). Evidence as above.
9. **The three statues: one count for the Triad (10, or 12), or 10, 8, 8
   as the lanes have them?**
   **Settled by lab (2026-12-17): 10, 8, 8 as they are** (unit I, section 7).
10. **Hooks that need new code, borrowed from Octopath:** the growing
    gauge (Storm Drgn) and the guarding arms (Inferno). Welcome, or
    should every hook be vanilla's? (The guarding arms were tried and
    dropped: block 24.)
11. **Hidon: is GrandTrain a fuse the player is meant to leave alone,**
    so STRAGO learns it? **Moot:** Hidon stays vanilla (7.1).
12. **The CzarDragon:** wanted? If so, where does it wait, and what does
    it pay, now that Crusader is the eighth dragon's prize?
13. **Should a break free a member a Tentacle holds?** **Answered: yes,**
    and the same for any body that holds or swallows a member for a
    while; a contract rule, built with unit B.

## 9. Surprises

1. **No telegraph is built anywhere, WoB included.** bosses-wob.md's
   telegraph lines are prose; `ai_script.asm` is untouched since the
   disassembly was absorbed. The contract's built half is the break's
   effect on turns and counters (section 1).
2. **A break delayed a vanilla fuse and did not cancel it** (section
   1.1): the script resumed where its `wait` left it. Measured since on
   all four fuses, and fixed by unit A (section 1.3).
3. **Vanilla already wrote fuses for six WoR bosses, five with a line:**
   the Gold Dragon's "begins to store energy!", Atma's "Unknown light",
   Kefka's "The end comes...beyond chaos.", Guardian's countdown, the
   second SrBehemoth's "4 attacks!!", and Hidon's glow. Three more
   announce a self-buff (Umaro, KatanaSoul, Doom), and three are a status
   that marks the victim a turn ahead (Entwine, Stop, Targetting).
4. **One WoR big move is already cancelled by a break, and the line does
   it:** Phunbaba's two BabaBreaths, by the story-while-broken rule. The
   line's fourth fight opens with four seated (block 4).
5. **Bosses the line never breaks:** all four Tentacles, the Red Dragon,
   the Dirt Drgn, the White Drgn, MagiMaster, the Whelk head, and the
   Face, whose gauge never moved. None is unbreakable by its party; each
   is killed first, or waited out.
6. **Thin break stories:** the Poltrgeist (two class key-holders in its
   party), the Red Dragon (one), Atma and the Gold Drgn (MOG's spear
   alone), the Goddess (two), and the White Drgn (one spell). The Doom
   Gaze and the second SrBehemoth take no class their party holds;
   elements key them. The Dirt Drgn takes RELM's and STRAGO's rods. None is unbreakable.
7. **The second SrBehemoth is a different species under a heading that
   says otherwise.** `$07F` (formation 424) arrives by `change_battle`
   from the first one's death; its row sits with the Colosseum's bodies
   "met nowhere else" (`ot6_hud.asm:3301-3317`). The row's values are
   right for it. The comment is wrong, and it explains the formation
   mismatch route-wor-gau.md finding 6 left open.
8. **`if_battle_var_greater` is "at least", and a tally still needs one
   more hit than its number**, because the block's own add runs after its
   conditions are read: measured on Atma (13) and the Gold Dragon (5).
   The two route documents' counts were right (section 1.1).
9. **The script block was full:** under ten free bytes. Unit A moved it
   to bank `$F1` with about 9,900 free (section 1.3).
10. **Seven dragons carry 6, the fallback's number**, one of them by
    measurement, and three of the late ones are the line's shortest boss
    fights (section 3.2, 1).
11. **Atma (10) has fewer shields than the AtmaWeapon (11).**
12. **The Presenter was won by killing its shell**, the body with no
    gauge that the fight calls the wrong answer (block 3).
13. **MagiMaster's Ultima took all four from full HP**, and Life 3 raised
    the three who wore it; STRAGO, without it, stayed down. The driver
    logged it as a `[wipe]` before a won outcome (block 13; #564).
14. **GOGO dies to Doom Gaze's opening L5 Doom in every meeting**: level
    45 (block 15).
15. **Doom Gaze cannot flee while Broken**, today, with nothing built for
    it (block 15).
16. **The demon Chadarnook's hit counter runs while he is Broken**, and
    the goddess stays one turn or three by how he left (block 11).

## 10. Evidence

Under `build/attempts/wt/v051-bosses-wor/` in the main tree:

| file | what |
|---|---|
| `raw_lines.md` | for each boss fight on the line: the open, each break's board line, each death, the outcome, with log line numbers (`rawlines.py`) |
| `fights_states.txt`, `fights_edgar.txt` | the same fights summarised: decisions, lowest shield readings, monster actions (`fights.py`) |
| `party.txt` | who fought each boss and at what level (`party.py`) |
| `rows.txt` | each body's shield row with its `ot6_hud.asm` line, and its level, HP and elements from `monster_prop.dat` (`rows.py`) |
| `formations.txt` | the boss formations decoded from `battle_monsters.dat` (`form.py`) |
| `ai_ranges.txt` | each body's script lines in `ai_script.asm` (`ai.py`) |
| `attacks.txt`, `specials.txt` | the signature attacks' records and each body's Special (`atk.py`, `special.py`) |
| `ai_block_free.txt` | the script block's free bytes in the built ROM and the free dialogue slots (`aiblock.py`) |

No emulator was run for this survey. Every play number is one fight of
the line as it stood on 2026-11-22, except where a route document's sweep
is cited by section.
