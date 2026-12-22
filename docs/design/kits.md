# Character kits & learn schedules

Scope: World of Balance (kits complete or nearly so by its end; WoR
deepens via magicite, not new lists). Locked items are marked ✦.

## The organizing principles

**Native learning verbs.** FF6 gives each character a way of learning.
OT6 keeps each verb and reshapes the lists to exactly 8:

| Verb | Characters | Vanilla precedent |
|---|---|---|
| **By level** | Sabin (Blitz), Cyan (SwdTech), Terra & Celes (natural magic — the vanilla table, largely verbatim) | preserved |
| **By item** | Edgar (Tools are objects you find/buy) | preserved |
| **By deed** | Mog (dance per terrain), Strago (lore by observation), Gau (rage by hunting) | preserved |
| **By story** | every signature (free at join ✦) and most divines | — |

**No JP, probably ✦-leaning.** The native verbs may carry the entire
schedule, and everything below is scriptable with zero menu-bank work.
That reproduces Octopath's early-game arc (develop one job, feel it
complete, then branch into subjobs and open up): kits fill through the
WoB, then magicite arrives late-WoB/WoR as the breadth layer. JP
returns only if playtesting shows a pacing knob is needed.

**Curated kits (the Ochette/Hikari model).** Two characters learn
more than 8 and equip a curated subset: Strago (~5 slots) and Gau
(8, `kit-gau.md`). Everyone else's 8 are fixed. Curating is part of
their identity: same verb family, different collection method.

**Row-sharing rule: Leap shares the FIGHT row.** On the Veldt Gau's four
rows are **LEAP / RAGE / MAGIC / ITEM**; everywhere else
**FIGHT / RAGE / MAGIC / ITEM**. Leap is the reason to bring Gau to the
Veldt, so Fight and Leap are the redundant pair there and sharing them
costs nothing. Magic is the row a player may want in both places, so
Magic is never the row sacrificed. `Ot6VeldtRow` (`battle_main.asm`) runs
in `InitCmdList`'s own row loop rather than hooking `InitCmd_03/04`,
because FIGHT (`$00`) has no init function. It therefore runs before the
relic pass, so Dragoon Boots cannot replace a Veldt Leap with Jump, and
the `$11` it writes is picked up by Leap's own vanilla availability test
without extra code.

What a boost buys on every action, kit or not, and proposals for the
actions where it buys nothing yet, are in [boost-rewards.md](boost-rewards.md)
(#469). Built so far: a single-target status or cure (Safe, Shell, Rflect,
Vanish on the party, Bserk, Regen, Antdot, Remedy, Mute, Sleep, Muddle,
Stop, Imp, Dispel) reaches one more body per point, each point paying the
spell's price again; Debilitator's weaknesses, Filch's shields and Bestow's pips (below).
**Def. stays unboostable** (owner, 2026-11-13): a boost raised for it is
dropped, never charged, as before. NoiseBlaster, MagiTek Confuser and X-fer
and the Gravity Rod used from Item refuse a boost, and a Sketch that draws an
attack with no number (a sketched Imp, Slow or Break among them: their other payoffs are Magic's) drops it.

Boost-tier folding means kits list **base spells only**: Fire is a
kit entry, and Fire 2/3 are what boosting does to it. Terra's and
Celes's tables below are the natural magic the ROM ships ("join" is
level 1): `tools/check_spell_grants.py` fails the build when
`NaturalMagic` differs from them (#305).

Physical chip classes are **Sword / Spear / Dagger / Katana / Ranged /
Blunt** (see weapon-classes.md; through v0.50 they were slashing,
piercing, bludgeoning and special ¤). The weapon sets Fight's
class while abilities carry their own. Some attacks are
**null-break**: they deal large damage but chip nothing, which is
the physical equivalent of non-elemental magic.

Chip is per hit, and excess hits after a break convert to the broken ×2
rather than being wasted. `design/multi-hit.md` is the full survey of what
the engine can express. A ×N in the Chip column below means the ability
strikes the same body N times and therefore chips up to N shields per use;
its power is divided by N to pay for that. Six abilities carry one: Pummel
×2, Bum Rush ×4, Drill ×2, Quadra Slam ×4, Quadra Slice ×4, Empowerer ×2.
Breadth is a different thing and is written out in words: AutoCrossbow hits
every body once, which is four chips against a four-stack and one against a
boss.

## Divines

**A divine's one gate is a full 3-BP boost** (owner, 2026-10-11), as in
Octopath Traveler.  Each character's kit slot 8 is what spending all three
points buys, and nothing else gates it: no once-a-battle limit and no other
condition (the Broken-enemy condition Cleave and Trance used to carry is
gone).  *Reason (the owner's): these are things a Final Fantasy player
expects to use freely, and no further complications should be added.*  A
divine can be used again in the same battle whenever the bank holds three.
The bank itself paces it: points come one a turn and none on a boosted
turn, so from an empty bank a divine is every fourth turn at most, and
each divine's MP does the rest.

With fewer than three points pending, a divine is not offered: its row
greys and the A button buzzes (Jackpot), or the command does what it
does at that boost (Morph lasts a shorter span; Cleave is only ever the
SwdTech window's 3-BP row;
Tools under three points are their plain selves; Break Blade's row greys;
Shadow's hit under three points is a hit).  A divine picked at three and then taken
back to fewer (L during target select) falls back at execution and charges
nothing it did not deliver.  Each divine is tuned to be worth a full boost
and to be used more than once a fight; each entry below gives its reason.
Mimic copies a divine's action, not its price, but the gate is the boost:
a Gogo's copy takes the full boost from Gogo's own bank where the copy reads
it (a Jackpot; a Bum Rush, which under three of Gogo's points is Pummel at
the boost he has; since #547 an Overclock, an Assassinate on a Throw, and
the two folds, Terra's Ultima and Celes's RunicBlade, which answer for
Gogo as for their owners; since #563 a Break Blade), and is free where it does not (a Cleave: the boost is kept, #461,
and a copy on a boss strips its four shields too).  Gogo's own commands
open the same divines: [kit-gogo.md](kit-gogo.md).

| Character | Divine | What three points buy | Built |
|---|---|---|---|
| Terra | Trance | her Morph (esper form: magic x2, damage taken halved) until the battle ends or she reverts; under 3 BP Morph lasts a shorter span | yes (`ot6_trance.asm`) |
| Celes | Break Blade | the RuneKnt list's last row at three points pending only: for three of her turns every hit of her weapon takes a shield, whatever the body's keys, 99 MP | yes (`ot6_rune.asm`, #563) |
| Edgar | Overclock | the Tool fires twice, at the boost's x8 each, priced as the two firings | yes (`ot6_overclock.asm`) |
| Cyan | Cleave | the SwdTech window's 3-BP row, from the Phantom Train farewell on: it strikes every enemy; each killable one dies, each death-immune one loses four shields (Break's 3-BP ceiling) and takes a power-255 cut | yes (`ot6_divine.asm`, learned by story since #379; the strip and every body read #388) |
| Setzer | Jackpot | a throw of two triple rolls, 99 MP | yes (`ot6_setzer.asm`) |
| Shadow | Assassinate | his 3-BP action: a hit of it that breaks a non-boss, or lands on a Broken one, kills it (the effect, not a gate) | yes (`ot6_divine.asm`) |
| Sabin | Bum Rush | the Blitz list's eighth row at three points pending only: four Blunt blows, each at the boost's x8 and each taking a shield whatever the body's keys, 99 MP | yes (`ot6_divine.asm`, #388) |
| Locke | Master's Mark | every enemy robbed (its rare item, else its common, no roll) and read, 99 MP | yes (`ot6_thief.asm`) |
| Mog | (open: none of his dances stands above the others, owner 2026-10-26, #478) | — | no |
| Umaro | Storm | a dump of all three points: Storm, ice on every enemy at x8, with or without the Blizzard Orb | yes (`ot6_umaro.asm`) |
| Strago | Study | his Scan at 3 BP: reads every enemy and learns every lore any monster present could cast, 99 MP | yes (`ot6_analyze.asm`) |
| Relm | Masterpiece | every other ally's next boosted action counts one point higher (Portrait's gift), 99 MP | yes (`ot6_paint.asm`, #538) |
| Gau | (none: a varied set of rages needs no divine, owner 2026-11-15; kit-gau.md §9) | — | no |

Terra's Ultima is a fold, not a divine, but it too is what a full boost buys
(Fire at 3 BP, after her World of Ruin return; see Terra below).  So is
Celes's RunicBlade since #563 (her Runic row at 3 BP, after the Magitek
factory): it was her divine through v0.50, and Break Blade took the slot
when Runic became the first row of her list.  `$3ecb`,
the once-a-battle flag (`OT6_DIVINE_USED`), is retired.
Suites: `battle_divines` and `battle_cleave` (Cleave), `battle_bumrush` and `battle_bumrushmimic`, `battle_jackpot`,
`battle_assassinate`, `battle_trance` and `battle_morphrandom`, `battle_spellblade` (Break Blade; the
fold is `battle_runicblade`'s),
`battle_overclock`, `battle_umaro`, `battle_mastersmark`, each with its gate
(under 3 BP no divine), and an old-ROM red; the menu divines also with a
second use in one battle.

The engine picks a command for a character the player is not driving
(Muddle, Charm, the Colosseum, Berserk) and spends no boost doing it, so
every divine closes that path: a random SwdTech's range stops short of
Cleave (`Ot6RandBushidoTop`), a random Blitz never picks Bum Rush
(`Ot6RandBlitzBits`), a Runic the engine chose is the bare stance, never a
row of her list (`RandCharAction` queues attack byte `$00`, which is no
row's id: `Ot6RuneExec`), a Morph the engine chose takes
the 0-BP span, whatever is pending (`Ot6MorphTake`), and Umaro's Storm is his only on a dump of all
three points, which only being hurt makes (`Ot6UmaroArm`).

---

## The constrained three

### Edgar — Machinist (Spear; his tools Sword, Spear and Ranged)

The 8 Tools, verbatim ✦, learned by acquisition.

| # | Tool | MP | Chip | Source (WoB) |
|---|---|---|---|---|
| 1 | AutoCrossbow ✦ | 4 | Ranged, whole side (one hit per body) | join (signature) |
| 2 | NoiseBlaster | 6 | — (confuse; takes no boost) | Figaro shop |
| 3 | Bio Blaster | 8 | poison | Figaro shop |
| 4 | Flash | 6 | — (blind) | Figaro's tool merchant (shop 82), restocked at South Figaro (shop 5) |
| 5 | Drill | 16 | Spear ×2 | Figaro castle, after the sand dive |
| 6 | Chain Saw | 18 | Sword | Zozo chest (vanilla) |
| 7 | Debilitator | 10 a weakness | adds + reveals a random weakness, one more a point ✦ | Vector's weapon shop (shop 27), open during the banquet |
| 8 | **Overclock** ✦ (divine) | Σ | the Tool's own, twice | Magitek factory (story: switch `$0068`) |

The MP column is mp-economy.md's "scaled by tier 3–20" (AutoCrossbow 3–4,
Drill/Chain Saw 12–20, Debilitator 8–12): gil buys the tool once, and MP is
the per-use operating cost. It lives in `Ot6AbilityCostTbl` keyed by **tool
item id** ($a3–$aa, the same keying ot6_class.asm uses for tool classes).
The mid-kit gag Air Anchor ($a9, the findable
harpoon) is costed 14 alongside them. **Overclock** fires two tools, so it has
no single price; its cost is the **sum (Σ)** of the two it fires.

- Divine ✦: **Overclock**, two tools' worth in one action.  Once EDGAR has
  learned it (event switch `$0068`, set where Cid opens the tube room's way
  out after the espers' scene, and never cleared), a Tool he boosts with all
  three points fires twice: two whole passes, each at the boost's x8, so
  Drill's two strikes become four.  Its price is the two firings, each at
  the 3-BP price (x15.625), capped at 99 as every price is: AutoCrossbow 63
  becomes 99.  The drawn number, the grey, the confirm, the charge and the
  passes all ask `Ot6Overclocks` (`ot6_overclock.asm`).  *Reason: the Tools
  shell picks one row and the engine runs one item record per action, so
  "two tools" is the row the player picked, fired twice: one press, the
  tool's own animation twice, and a price that says what it bought.  Under
  the full-boost rule it is worth the boost by construction (twice a 3-BP
  Tool), and its 99 MP bounds the repeat: two uses empty a L27 Edgar's 201.*
  `battle_overclock` plays it.  Air Anchor stays a findable *item* mid-kit
  gag rather than the capstone.
- **Flash and Debilitator are sold where this table says** (shop
  overrides in `ff6/src/menu/shop.asm`): Flash from Figaro's tool merchant
  in the World of Balance and at South Figaro, Debilitator at Vector's
  weapon shop during the banquet.  **Debilitator reveals the weakness it
  adds**: vanilla's effect adds one element the body is not weak to, and the
  break system reads the weak byte live, so it is a chip trigger at once;
  `Ot6DebilReveal` banks the added bit as a pending reveal, so the HUD draws
  its glyph instead of '?', and keeps it out of the species codex (the
  weakness is this body's, for this battle).  `battle_debilitator`.
  **A boost adds one more weakness a point** (#469, the steps family), each
  revealed as the first, until the body has none left to take, and each is
  its own firing's price: 10 / 20 / 30 / 40, 80 overclocked
  (`Ot6DebilSteps`, `Ot6ToolPrice`; `battle_boostreach`).  NoiseBlaster
  takes no boost: its Confuse lands at a tool's hit rate of 255 wherever an
  immunity does not stop it, so there is no certainty left to buy, and R is
  refused on its row (`Ot6ToolNoBoost`).  Air Anchor's hit (power 128,
  Ranged) takes the multiplier as the other damaging Tools do.
- AutoCrossbow's Ranged clears waves: one chip per body across a
  whole side, and exactly one chip against a solo boss. Drill answers armored
  bosses (Spear, as his pike). Chain Saw is Sword, so Edgar alone spans
  three physical classes through tools: Sword, Spear and Ranged.

### Sabin — Monk (Blunt: fists, knuckles; claws buy Dagger)

The 8 Blitzes, verbatim ✦, with the vanilla level table preserved ✦,
selected from a menu. Fists are
the core of the **Blunt** class (fists, knuckles, rods, flails, clubs).
Equipping a claw (Mithril Claw, Poison Claw, Dragon Claw, Tiger Fangs)
switches his *Fight* to Dagger ✦ (owner, 2026-11-24: "claws just feels
like daggers"), but blitz classes are immutable: Pummel with claws on
is still Blunt. His ability list sets his first class and his weapon slot sets his second, as slash and
bludgeon were through v0.50 (owner, 2026-11-23: he "has been very
versatile for having slashing and pummel"). The three knuckles
(MetalKnuckle, Kaiser, Fire Knuckle) strike, so they are Blunt like his
bare fists.

Levels below are `BlitzLevelTbl` (`field/event.asm:1240`).

| # | Blitz | MP | Chip | Level |
|---|---|---|---|---|
| 1 | Pummel ✦ | 4 | Blunt ×2 | 1 (has it at join) |
| 2 | AuraBolt | 10 | holy | 6 |
| 3 | Suplex | 13 | Blunt | 10 |
| 4 | Fire Dance | 17 | fire | 15 |
| 5 | Mantra | 16 | — (heal) | 23 |
| 6 | Air Blade | 28 | wind | 30 |
| 7 | Spiraler | 50 | — | 42 |
| 8 | **Bum Rush** (divine, 3 BP) | **99** | Blunt ×4 | 70 / Duncan |

The MP column lives in `Ot6AbilityCostTbl` keyed by attack id $5d–$64.

- **Bum Rush is the divine** (#388, the TLM's call on the owner's direction
  of 2026-11-09: make learning it pay in a specific fight without making
  it essential).  The list draws it at every boost and greys it under three
  points pending; the A button buzzes there (`Ot6BushidoRowGrey`'s blitz
  arm, Master's Mark's grey).  At three it is the row at the full boost:
  four Blunt blows (`Ot6HitCountTbl`), each at `Ot6BoostDmg`'s x8, for
  99 MP; each landed blow takes a shield whatever the body's keys
  (`Ot6BumRushTake`, keyless like OT6's Break; a body that keys Blunt
  loses it to the class chip instead, so a blow never takes two), so one
  Bum Rush breaks a body at four or fewer shields and the blows after the
  break land Broken.  *Reason (#388's second call, the TLM's on the owner's
  direction, 2026-11-10; shipped by design): at a boss whose shields take no
  blow (Doom) the keyed 3-BP Fight out-earned it.  The owner's call is that it
  ships without a measured win in the line's play, where the harness already
  wins without the extra power; measured in wor-coverage.md 13.11: at Doom
  `br` won 26 of 30 distinct fights to the banking hold's 24 (2 gains, 0
  losses, p = 0.5), and it landed on 12 of the 30.*  A Blitz commits from the list with no target select, so a pick is
  never taken back, and no queue-side rewrite is needed (#388's first
  build had one, `Ot6BumRushQueue`, which nothing could reach; removed).  A
  copy whose boost is read at execution under three (a Gogo's Mimic) runs as
  Pummel at that boost, and is free as every Mimic is (`Ot6BlitzTake` at the
  command).  *Reason: as a row at any boost it was four blows for 99 MP that
  a boosted Pummel or Fight out-earned (wor-coverage.md 13.8); at the full
  boost its four blows each carry the x8.*  `battle_bumrush` (the list's
  gate, the four blows and a shield a blow), `battle_bumrushmimic` (the
  Mimic's Pummel, and the keyless take on a staged body that does not key
  Blunt: six shields to two).
Bum Rush is Sabin's ultimate and is
fixed at **99**, which is 13.0% of his L70 pool of 760 and the same fraction
Cleave is of Cyan's pool; both are pinned there so the fractions match. Mantra
is priced under Fire Dance because it is a utility option rather than a damage
tier. The full per-row derivation, and the baseline it is measured against,
are in mp-economy.md's "The baseline".

### Cyan — Samurai (Katana)

The 8 SwdTechs priced in BP ✦ (charge gauge deleted ✦). Katana is
a class of its own since v0.51 (it lived inside slashing with swords).
Cyan is its *specialist*, with multi-hit Katana chips nobody else matches;
he is not the only Katana key: the five curved swords (RegalCutlass,
Flame Sabre, Falchion, Soul Sabre, Scimitar) are Katana, so Terra and
Celes hold it by their choice of sword (owner, 2026-11-24). Vanilla
level schedule kept.

Names below are the ones the game prints (`BushidoName`, the table the SwdTech
window renders from). The internal disassembly labels `Bushido*`, `Fang` and
`Oblivion` stay as they are, because renaming code symbols creates churn
against upstream for something a comment already handles.

| # | Tech | BP | MP | Chip | Level |
|---|---|---|---|---|---|
| 1 | Dispatch ✦ | 1 | 4 | Katana | join |
| 2 | Retort | 1 | 10 | — (counter stance) | 6 |
| 3 | Slash | 1 | 13 | Katana | 12 |
| 4 | Quadra Slam | 2 | 16 | Katana ×4 | 15 |
| 5 | Empowerer | 2 | 18 | — (drain; strikes ×2 at quarter power) | 24 |
| 6 | Stunner | 3 | 28 | Katana, all enemies | 34 |
| 7 | Quadra Slice | 3 | 50 | wind ×4 | 44 |
| 8 | **Cleave** (divine) | 3 | **99** | — (instant death; a boss loses four shields and takes a power-255 cut) | Phantom Train farewell (story, #379) |

SwdTech prices at **parity with the Blitz row of the same index**. This is a
level claim rather than an index coincidence: `BlitzLevelTbl` is
1/6/10/15/23/30/42/70 and `BushidoLevelTbl` 1/6/12/15/24/34/44/70
(`ff6/src/field/event.asm:1236-1240`), so row *n* of either kit lands at the
same stage against nearly the same pool. **Cyan pays both currencies.** If
parity plus the 1-BP floor leaves him starved, adjust BP seed and regen rather
than the floor or this column.

One deviation from parity: **Empowerer is 18 rather than Mantra's 16**,
because this column must stay monotonic with the tech index. The boost window
offers techs weakest→strongest and *the cursor row is the boost level*
(below), so a 2× row costing more than the 3× row would read as a bug.

Dispatch is the cheapest row of any kit at 4 MP (the "free-to-learn is not
free-to-use" floor), which is 6.9% of the pool Cyan
joins with, against the 8–21% a vanilla spell costs at the level it is learned.
Cleave is the most expensive at **99, the shared ceiling**: each character with
an ultimate pays 99 for it.  Learned at level 70 it was 13.0% of that pool
(762).  Learned at the Phantom Train farewell (#379), it is just past his
pool when he learns it: the play has him at level 14 with 96 MP there
(falls-done-v1, the save after the train), 148 at level 19 (banquet-done-v1)
and 205 at 24 (fc-alcove-v1), so the price, not the level, decides when he
first swings it, and from the late World of Balance on it is one swing a bar.
*Reason the price stays 99: the shared ceiling, and a guaranteed kill of any
killable body is worth a full bar.*  99 is also the largest number any OT6 price cell can render,
so it is the top of the table's range and not only its current maximum.
Per-row measurement, and the baseline, are in mp-economy.md's "The baseline";
checked by `tools/tests/battle_costtable.lua`.

These numbers live in `Ot6AbilityCostTbl` (ff6/src/battle/ot6_boost.asm)
(see mp-economy.md).

**Every number in these tables is a base price for the rows that
escalate.** Since #219, boosting an ability whose damage the boost
multiplies costs escalating MP: the row's price becomes
`max(base, min(99, floor(base * 2.5^boost + 0.5)))` (`Ot6BoostPriceFor`),
i.e. x1 / x2.5 / x6.25 / x15.625 for pending boost 0/1/2/3, capped at 99 and
never below the base (Phoenix's 110 stays 110).

Who pays it is one test: **a price escalates exactly when `Ot6BoostDmg`
multiplies it.** Blitz, Tools and Dance escalate, because their commands are
outside `Ot6BoostDmg`'s gate and the boost buys them x2/x4/x8. Everything in
that gate is flat, for its own reason: SwdTech, because the boost was already
spent picking the row and the row is charged at its own price; Fight and
Capture, because the boost buys swings; Filch and Bestow, because the boost
buys them nothing at all; and **Steal, Rage and Slot**, the chance verbs,
because the boost on them buys certainty across a spread of outcomes rather
than magnitude, and the BP it costs is what pays for that (owner,
2026-09-17). So Steal is 4 at every level and Rage is 8 at every level, while
Dance — which shares Rage's base price of 8 — pays 8 / 20 / 50 / 99.

The one arithmetic authority is `Ot6BoostPriceFor`
(ff6/src/battle/ot6_boost.asm), which the drawn number, the grey, the confirm
and the charge all reach, so they cannot disagree. The rule, the whole
resulting table and the rulings behind it (the 99 cap flattening dear rows;
an unaffordable boost greyed and refused) are in mp-economy.md's "Boosting
costs MP".

`Ot6BushidoTier` (ff6/src/battle/ot6_bushido.asm)
replaces the charge gauge's clock in `UpdateMenuState_37`; the window, its
numerals, the grey-out of unlearned techs, the A press that stops the gauge,
`FixPlayerAttack`'s `+$55` and `Cmd_07` are all vanilla and untouched. Boost
1/2/3 selects a **moving window**: Cyan's top *learned* techs, weakest →
strongest. There is no 0× tier: `Ot6BushidoTech` clamps a stray 0 up, and the
menu never offers one.  Techs 1-7 come by level, in order, so what he knows of
them is a run 0..`ceiling`; Cleave comes by story at the Phantom Train farewell
(#379), ahead of the run's end, and stands apart from it.  `ceiling` is
vanilla's own `$2020` (techs known − 1, the value that used to cap the bar)
less Cleave, capped at 6 (`Ot6BushidoCeil`; `Ot6LoadoutCeil` is the field's
twin, off `$1cf7`).  One leaf, `Ot6BushidoPick`, makes the pick for the battle
and the configurator: before Cleave, the window is three wide, `base =
max(0, ceiling−2)` and boost picks `min(base+boost−1, ceiling)`; with Cleave,
the 3-BP row is Cleave and the 1- and 2-BP rows are the run's top two, `base =
max(0, ceiling−1)`.  This is arithmetic only, with no table.

| techs known | window (BP 1 / 2 / 3) | retired |
|---|---|---|
| ≤ 3, before the farewell | all of them, in learn order | — (every learned tech reachable) |
| Dispatch + Cleave | Dispatch / — / **Cleave** | — (the 2-BP row would repeat Dispatch, so it is blank) |
| Dispatch, Retort + Cleave | Dispatch / Retort / **Cleave** | — |
| through Quadra Slam + Cleave | Slash / Quadra Slam / **Cleave** | Dispatch, Retort |
| through Empowerer + Cleave | Quadra Slam / Empowerer / **Cleave** | Dispatch…Slash |
| through Stunner + Cleave | Empowerer / Stunner / **Cleave** | Dispatch…Quadra Slam |
| 8 (full kit) | Stunner / Quadra Slice / **Cleave** | Dispatch…Empowerer |

The window never skips a middle
tech of the run; only the weakest retire, as Cyan outgrows them.

Three rulings, documented in `Ot6BushidoTier`'s header:

- **Utility techs retire with the window.** Retort's counter stance and
  Empowerer's
  drain become unavailable once Cyan out-levels them, which costs him utility
  and not only damage.
  Ruling: no special-casing of utility in the auto-window. A player who wants
  a utility tech pins it in a slot with the player-chosen **loadout**.
- **No affordable floor.** The 1× slot is always the cheapest tech *in the
  window*, so it gets pricier as Cyan levels. This is accepted, because his
  MP pool grows on the same schedule.
- **Cleave is the window's 3-BP row** from the Phantom Train farewell on, the
  divine's one gate (see "Divines").  *Reason for the farewell (#379): it is
  the moment his story turns, and a divine comes by story; at level 70 it was
  out of reach of any playthrough that does not grind for it.*  The farewell
  script teaches it with event command `$9e` (`give_bushido_tech`, which
  vanilla left unused), and `BushidoLevelTbl`'s eighth entry is 255, a level
  nobody reaches; Cyan's World of Ruin dream still teaches every tech.  A
  manual loadout may not put it on the 1- or
  2-BP row: `Ot6CleaveSlot` (one leaf for the battle read, the
  configurator's draw and its cycle) refuses it there, and a stored one
  falls back to the auto window for that slot.  A random SwdTech (a
  Muddled or Charmed Cyan, the Colosseum) spends no boost, so its pick
  ranges over the run he knows and never Cleave (`Ot6RandBushidoTop`:
  vanilla's 0..`$2020` would also have reached a tech he does not know,
  since Cleave sits ahead of the run).  The record strikes the whole enemy side
  (SwdTech has no target select, and ChooseTarget's pick for its targeting
  is every monster).  At resolution `Ot6Oblivion` reads every body it
  strikes (#388's second call; before it, only the primary, and the bodies
  beside it took the record as it stood): each killable one takes a
  guaranteed Death (`Ot6CleaveMark`; no Broken condition any more); each
  death-immune one (a boss) takes the heaviest single cut a record can
  carry, power 255 with its damage recomputed (`Ot6CleaveDmg`; CalcDmg runs
  before the target is known, so the old fallback's power of 70 landed
  nothing at all), whole on each body rather than split across them.  *Reason for the cut: a full boost must pay against a boss too, and
  a single 70 was less than the 2-BP Quadra Slice row; 255 is the most one
  hit can carry, about Quadra Slice's four strikes.*  Since #388 a
  death-immune body it strikes also loses four shields first, Break's
  3-BP ceiling, whatever its keys (`Ot6CleaveStrip`, through
  `Ot6TakeShields`, the leaf OT6's Break takes shields with); a body that
  breaks takes the cut Broken.  *Reason (the TLM's call on the owner's
  direction, 2026-11-09): at a boss the one cut and one class chip were
  less than a keyed 3-BP Fight earns (wor-coverage.md 13.8), so learning
  Cleave paid nowhere against a boss; four shields is what a full boost
  buys OT6's Break.*  Measured since (wor-coverage.md 13.9): the strip
  does not yet pay at Doom or Inferno, nor did a strip of every shield;
  what would is open.  It can be used again
  in the same battle.  *The second call (the TLM's on the owner's
  direction, 2026-11-10; shipped by design): every body read, so a group of
  killable monsters ends on CYAN's turn and a boss with adds loses its
  guard.  The owner's call is that it ships without a measured win in the
  line's play; measured in wor-coverage.md 13.11, it went off on 9 of 28
  distinct Inferno fights and 3 of 84 lap fights, and wins did not move (26
  of 28 at Inferno with or without it, 84 of 84 on the laps).*
  `battle_divines` checks the rows, the
  loadout, one Cleave killing every unbroken soldier with no shield taken,
  two boss cuts in one battle, the first taking exactly four shields and
  the second the rest, breaking him, and a boss beside a killable add (the
  add the primary target): the add dies, the boss loses four shields and
  takes the whole cut; `battle_cleave`
  the learned Cleave and the window from the play past the farewell;
  `battle_bushidoloadout` the windows beside a short run.

**BP is read, never written.** `Ot6ActionEnd` consumes the spend and skips that
turn's regen exactly as for any other action, and the ≤3 / never-past-bank caps
stay `Ot6Boost`'s. SwdTech is excluded from `Ot6BoostDmg`'s multiplier for the
same reason folded spells are: the points bought the tech, so they must not also
buy damage. Spend the window cannot use (three points at L1 still buys Dispatch)
is spent rather than refunded, the same terms a mage already accepts for a third
point on Fire.

**The SwdTech menu UI is a name + cost submenu.** SwdTech does not
open the vanilla numeral gauge; `OpenCmdMenuTbl[7]` is repointed to a tools-shell
submenu (the same route Blitz takes) that lists the three moving-window techs by
name + MP cost, greyed when the caster can't afford the MP *or* the BP, and
**refused at the confirm** for either reason: `Ot6KitConfirmMP` (the same
gate Blitz, Tools and the thief submenu take, mp-economy.md ruling 2) refuses
the MP reason and, since #232, the BP reason as well, reading the row's grey
from the same `Ot6BushidoRowGrey` that coloured it; `Ot6BushidoConfirm`'s
own bank test is the backstop. Either way it
buzzes and leaves the list open, so a row the window draws as unreachable
costs nothing to
try. The side window names what is short (#592, `ot6_needs.asm`): the points
("1 BP Needed") when the MP is there, for SwdTech, Bestow and the ultimates
alike, and the MP when both are short, since a point comes back each turn by
itself and MP does not. It reuses the Tools window shell,
`Ot6CostFor`, and `Ot6AbilityGrey`. SwdTech's rows do **not**
take #219's 2.5x escalation, for the reason the row already exists: the boost
is the row, so the row's own price is the escalation (`Ot6KitRowCost`'s
bushido arm, and `Ot6AbilityCost`'s). The thief window's three rows do not
escalate either, for the chance-verb reason above, so Blitz is the only kit
window `Ot6KitRowCost` prices through `Ot6PendPrice`. The **cursor row is the boost
level** (row 0 = boost 1× … row 2 = boost 3×), so picking a stronger tech spends
more BP. That keeps the numeral gauge's trade of BP for a stronger cut and
makes it readable. Confirm banks `$3e9d = r` and reuses `Ot6BushidoTier` to store the
base+r tech; a row the caster lacks the BP for is greyed and refuses on confirm.
`SwdTech`'s names render from `BushidoName` (not `AttackName`, whose $55–$5c slots
are empty pad).

**The loadout is player-configurable.** By default the three boost
slots are the auto-window (top-three learned, weakest→strongest), but
the player can choose which learned techs occupy 1×/2×/3× and in what order,
from a **field-menu configurator**: X-menu → Skills → SwdTech opens it (bank C3),
showing the three boost slots ("1 BP" to "3 BP", name, icon, MP cost) over the learned
pool, with the tech's line and the button that changes it in the help window (#592,
`tools/kit_pages.py`'s SWD table); Up/Down pick
a slot, L/R cycle its tech (to the next learned one no other row shows; with
every one shown, the next, swapped with its row: #592, the same on the Rage and
Lore pages), Y reverts to auto, B exits. The mechanic is the same
either way, but the player picks the three instead of the scheme picking three
and retiring the rest. The config UI is a **thin C3 shim over bank F0**: every
decision (seed-from-auto, per-slot validated tech, assign, revert, write-back) is a
`jsl` into OT6 F0 procs (`Ot6Loadout*`), so OT6 stays nearly-all-F0 despite its
first menu-bank presence; costs price through `Ot6CostFor` (built for menu-bank
callers), the learned set/ceiling derive from `$1cf7` (not battle-only `$2020`).

Storage is **per-save**: a single 16-bit word at `$1E1D..$1E1E`, inside FF6's
`$1600–$1FFD` save block that round-trips per slot and sits in the save checksum,
so a loadout persists per file and validates automatically. Cyan has exactly 8
SwdTechs (index 0–7 = 3 bits), so the four boost slots pack into 12 bits: slot 0
= bits 0–2, slot 1 = bits 3–5, slot 2 = bits 6–8, slot 3 = bits 9–11 (top 4 bits
unused). **`$0000` = auto**: an all-zero word decodes to "all four slots = tech 0",
a degenerate config no player sets on purpose, and it reads 0 on every existing
save. The word therefore doubles as the auto sentinel, and old saves and new
games default to the auto-window with no migration and no separate mode flag.
Revert-to-auto writes `$0000`. The battle read is a single branch at the top
of `Ot6BushidoTech` — the shared leaf both the list and the confirm/damage path
call — so manual mode governs display, fire, and damage together; a stored tech
that is no longer learned (`$1cf7` bit clear) falls back to the auto window for
that slot.

The Chip column is what ships (#379): `Ot6SkillClassTbl` (`ot6_class.asm`)
marks Dispatch, Slash, Quadra Slam, Stunner and Cleave Katana; Retort (a
counter stance) and Empowerer (a drain) are classless and chip nothing; and
Quadra Slice is wind, its MagicProp element (battle_main.asm's override 7),
which also moves its damage as any wind attack's (double on a wind-weak body,
nothing on an immune one).  No monster casts Quadra Slice, so no monster's
behaviour moves.  `battle_swdtechclass` reads both from the built ROM.

**On the route** (v0.35, route-wor-dreams.md): CYAN sits out his own dream
(the party of four is three in it) and wakes in Doma's King's room with
every tech (`give_bushido`: `$1CF7` = `$FF`, asserted by `gen_wor_doma`) at
L40, the katana Aura beside his Strato, the dream train's Genji Glove (the
relic rule hands the spare two-weapon relic to the main boost-Fighter
without one) and the stone Alexandr (its stat package is a front-liner's,
magicite.md).  The Ancient Castle's bodies wear Reflect behind mdef 250, and
his katana keys every one of them (`battle_breakwor_dreams`: "CYAN alone (the
Ancient Castle) keys 12 of 12").

Test: `tools/tests/battle_bushido.lua`.

---

## The middle three

### Terra — Esper mage (Sword, fire lean)

Her weapon is Sword, or Katana when she holds a curved sword (the
RegalCutlass from South Figaro's shop on; weapon-classes.md).

Vanilla's natural-magic table, trimmed to base tiers with the levels
compressed so the list completes late-WoB. Vanilla makes her the
game's only natural raise-learner (Life at 18), which is kept, so in the
World of Balance revival lives on Terra, Fenix Downs, and Sraphim, and
nowhere else. The World of Ruin adds Phoenix's Life (magicite.md, #327).

| # | Spell | Level |
|---|---|---|
| 1 | Fire ✦ (hides Ultima — see below) | join (vanilla 3) |
| 2 | Cure | join (vanilla 1) |
| 3 | Drain | 12 (vanilla) |
| 4 | Life | 18 (vanilla) |
| 5 | Break | 24 |
| 6 | Pearl | 30 |
| 7 | Merton | 33 |
| 8 | **Trance** (divine) | Zozo awakening (story) |

- **Ultima is the fourth fold rather than a slot ✦.** Vanilla's table
  already teaches Terra Ultima at level 99, a level almost no player
  reaches. OT6 makes it reachable without spending a menu row: after a
  very-late story unlock -- her World of Ruin return at Mobliz, event
  switch `$00BF` -- Terra casting Fire at 3 BP folds past Fire 3 into
  **Ultima** (`Ot6FoldSteps` gives her a third step, `Ot6FoldTier` folds
  Fire's row to Ultima on it). It does not appear in her list until the
  fold preview renders it. The fold is the boost's purchase, as every
  fold's is: the cast is priced as Ultima (its own 80 MP) and takes no
  damage multiplier (`Ot6QueueFold` marks it, `OT6_ULTIMAFOLD`). It is
  FF6's Ultima in everything else ("ultima should be ultima", the owner,
  2026-12-21): the fold casts it on the whole side her Fire was aimed at
  (`Ot6TierSpread`), as the list does, by vanilla's unchanged record, so it
  ignores defense and Reflect and deals half on two or more bodies. Before the
  unlock, and for everyone else, Fire at 3 BP is Fire 3. Everyone else gets
  Ultima by equipping Ragnarok, and that Ultima is a multiplier spell like
  any other. `battle_ultimafold`.
- **Morph takes any boost, and the boost buys its duration; Trance, her
  divine, is Morph at 3 BP** (#427, owner 2026-10-12).  Morph is vanilla's
  esper form (magic x2, damage taken halved), learned at the Zozo
  awakening (battle switch `$42`).  Under 3 BP it lasts a fixed span, in
  battle ticks (two frames of running battle time, `$3A3E`): 596 at 0 BP,
  800 at 1, 993 at 2 (`OT6_MORPH_SPEED` 110/82/66: the morph counter runs
  from `$FFFF` down by that much a tick, and the gauge shows it).  At 3 BP
  she stays morphed until the battle ends or she reverts: vanilla's
  permanent-morph path (the Phunbaba battle's), no morphed character in
  `$3EE2` and nothing clocked (`Ot6MorphSpan`, in UpdateMorph).  The boost
  is read at Cmd_03's head (`Ot6MorphTake`, `OT6_MORPHBOOST`), so a pick
  taken back at target select gets the span of what it pays.  Revert stays
  free, so she can morph again in the same battle; it buys nothing, so a
  boost raised on it is dropped at Cmd_04's head, before anything charges
  it (`Ot6RevertTake`, #430), and the turn regens a point like any
  unboosted one.
  Vanilla's cross-battle gauge is gone: `$1CF6` (filled by magicite
  points after battles, drained by each morph, saved) no longer sets the
  duration, greys the command (`UpdateCmd_00`) or gates a random pick
  (`RandMorph`), and SaveMorphCounter is deleted; vanilla's doubling after
  the Phunbaba battle went with it.  `$1CF6` is still filled after battles
  and read by nothing.
  Every engine path that starts a Morph: Muddle, Charm and the Colosseum
  pick it through RandCharAction (Berserk's table has no Morph), and that
  pick buys nothing, so its pending byte is dropped and it takes the 0-BP
  span (`Ot6MorphTake`, `OT6_UNCTL`); Mimic and Control never reach it
  (`BattleCmdProp[$03]` has neither GOGO nor MIMIC, and a Controlled
  monster uses its own attacks).  Only a real 3-BP pick is permanent.
  *Reason (the owner's): boost pays once, and the payoff is time; a divine's
  one gate is the full boost.*  The spans were set by measurement
  (build/attempts/wt/v029-kits/): TERRA L26 on the Floating Continent acts
  about every 260 ticks (her Defends at ticks 1917, 2195, 2456, 2714, r3),
  so the 0-BP span covers two of her turns after the one Morph cost (the
  first cut, 400, covered one or two: "3 of TERRA's turns inside it",
  counting a queued Defend, r1); an AtmaWeapon fight played by the route's
  driver runs about 2,100-3,200 ticks (atma1, new_none), so 2 BP is a
  third to a half of a long boss fight (the first cut, 1599, was half to
  three quarters).  Balance check, the same fight with TERRA's Morph at
  3 BP at the open (atma1, two distinct draws each): on main's ROM the
  gauge ($1CF6 = $BE) gave 1,691 ticks and ran out before AtmaWeapon fell
  in one of the two; on this ROM she stayed morphed to the end in both.
  The fight was won every time, and her share of the damage moves little:
  3,900 and 4,812 (this ROM) against 6,438 and 4,956 (main) and 2,020 and
  3,290 unmorphed, over one to three of her attacking turns.
  `battle_trance` (each span, permanence at 3, the take-back, and a 2-BP
  Revert after a 3-BP Morph: it reverts and charges nothing),
  `battle_morphrandom` (the engine's pick).
- **Break (level 24, and Shoat's) takes shields** (#398): no damage and no
  status; one shield off its one target, ignoring class and element, plus
  one per boost point (four at 3 BP, the ceiling Quadra Slice and Bum Rush
  reach), at its flat 25 MP (the boost buys shields, never a tier or the
  multiplier).  It reveals nothing (Filch's rule).  It is a character's
  own cast: Magic or X-Magic (Terra, Shoat, a Mimic of one) or the Break
  Blade's on-hit spell (one shield: the swing's boost bought swings).  A
  monster's Break, and Control, Sketch and a Rage, which cast as the monster
  does, keep vanilla's petrify -- the Life 3 precedent (magicite.md):
  characters' casts get OT6's behaviour, monsters keep vanilla's.  It works
  on bosses: shields are the boss's own break system.  `Ot6BreakOurs`,
  `Ot6BreakProps` (the vanilla record, edited as it loads for OT6's cast)
  and `Ot6BreakSpell`; `battle_breakspell` (0 and 1 BP), `battle_breakfour`
  (four at 3 BP, on a five-shield body), `battle_breakblade` (the Break
  Blade's one, with 3 BP pending), `battle_breakmonster` (a monster's, and a
  Break in Rage's or Sketch's context, staged).
- **The Economizer is hers** (World of Ruin, from the Colosseum's Gem Box
  wager; #272, owner 2026-10-26).  Every spell its wearer casts costs 1 MP
  at any boost, a fold, a multiplied cast or a summon alike
  (`Ot6MagicPrice`).  Of the party that wins it (SHADOW, CELES, CYAN,
  TERRA) she has learned the most spells (7 to CELES's 6; SHADOW and CYAN
  none), and hers is the Fire ladder, whose top fold is Ultima at 80 MP;
  CELES refills her own pool with Runic.  The relic rule does not rank it,
  so it stays where the route puts it (route-wor-colosseum.md section 5).

### Locke — Thief (Dagger)

Story-verb learner. His kit covers more than repeated stealing: he
probes, redistributes and corrodes, with some merchant work as well
(he'd say TREASURE HUNTER).

| # | Skill | Effect | Source |
|---|---|---|---|
| 1 | Steal ✦ (4 MP) | vanilla steal; boost buys certainty | join |
| 2 | Mug (4 MP) | Capture: a swing that steals on each hit; boost buys swings | South Figaro escape (`$001E`) |
| 3 | Trickshot (4 MP, escalates) | a thrown coin: Dagger class, past defense; boost multiplies | Lete River (`$001A`) |
| 4 | Filch ✦ (6 MP a shield) | take one shield, class-blind, and bank it as 1 BP; boost takes one more shield a point | join (was: Opera house) |
| 5 | Bestow ✦ (5 MP) | give an ally 1 BP; boost hands as many as are pending | join (was: Vector) |
| 6 | Dismantle (8 MP) | defense corrode, then a Dagger stab; boost buys steps | Sealed Gate (`$0079`) |
| 7 | Appraise (3 MP) | Scan's read of one enemy; boost reads them all | Thamasa, Strago met (`$008D`) |
| 8 | **Master's Mark** (divine, 3 BP, 99 MP) | every enemy robbed and read | Floating Continent, the Air Force (`$00A0`) |

- Filch and Bestow move BP around: take from enemies, give to
  allies. Tactically he supplies tempo as well as loot.

**The thief submenu.** Steal is tier one of this list rather than
a verb of its own, so the list sits behind the Steal row:
`OpenCmdMenuTbl[$05]` opens the Tools-window shell with the kit in it
(`Ot6ThiefListOpen`), two columns of four: Steal, Filch, Bestow and Mug down
the left, Trickshot, Dismantle, Appraise and Master's Mark down the right
(`Ot6ThiefRowTbl`), a row blank until it is learned, priced, with
unaffordable rows greyed. The field Skills page lists the same eight in the
same order, read a column at a time, with the Blitz page's locked marker on a
row not learned yet; its row in the Skills list reads his battle command's
name (`BattleCmdName`, "TresHnt", in the list's vanilla seven columns), and a
worn Thief Glove greys it, since his command is then Capture with no list
(#549, `menu_thiefpage`); the page's help window shows each row's line, or
how it is learned, from `tools/kit_pages.py`'s table. This
arrangement is forced, because **Locke has no spare command slot.**
`char_prop.asm:160`
records FIGHT, STEAL, MAGIC, ITEM; the apparently blank third row is MAGIC
removed at runtime by `InitCmd_03` (`battle_main.asm:14112`) for a character who
knows no spell and holds no esper, and the battle
menu is still hard-wired to four rows. When Locke equips an esper the row
comes back as Magic, which this doc's row-sharing rule says is never the row to
sacrifice.

**Filch cannot be a BP steal, because an enemy has no BP.**
`OT6_BP_CLASS` (`$3e9c`) is a *split*
table: character rows hold boost points, **monster rows hold the species'
authored class-weakness mask**, seeded at battle init by `Ot6SeedShields`
(`ot6_break.asm:36` authored, `:51` generated floor). There is no monster BP to
take, and decrementing that byte would corrupt what the break system thinks the
monster is weak to. The alternative reading, where Filch *hands* Locke a
pip, does not work either: `Ot6ActionEnd` already pays +1 BP for any turn a
character did not boost through (`ot6_boost.asm:171-175`), so an ability whose
whole effect is +1 BP is strictly worse than Fight.

Filch instead takes the resource the enemy does have: **one shield, which Locke
keeps as a boost point.** The chip is **class-blind and
element-blind**, whereas `Ot6ClassChip` only fires when the attack's class matches
the target's weakness row, so Locke's dagger does nothing against anything
not weak to Dagger. Filch is the party's only weakness-independent shield
remover. It reveals nothing (it takes the shield without teaching the row, so it
complements Debilitator rather than replacing it) and deals no damage. A landed
Filch gives Locke **+2 BP on the turn**, the filched pip plus his own unboosted
regen, which nothing else in the game does. Against an already-Broken or
shieldless target it is a no-op. A boost takes one more shield a point
(#469, Break's ladder: four at three points), class-blind as the first;
only the first banks a pip, and each shield is its own Filch's price,
6 / 12 / 18 / 24, level with Break's 25 for four. A boosted Filch earns no
regen pip, so it nets the filched pip less the points (`battle_boostkeep`).

Bestow is the sketch verbatim. Its debit rides `OT6_BOOST_REVEALED` so that
`Ot6ActionEnd` does the subtraction, which is the only BP charge path in the game
and is what stops Bestow being free: if it were charged inline, Ot6ActionEnd would
still pay Locke his regen and Bestow would yield a pip a turn for 5 MP. The
pips handed over are the whole charge: a Bestow hands as many pips as are
pending (one at 0 or 1 point, two at two, three at three), as many as the
ally can hold, and Locke is charged exactly those (#469), so a Locke with
three banked can bring an ally's divine a turn closer. At 0 BP
the row greys and, since #232, the confirm refuses it (`Ot6KitConfirmMP` reads
the same `Ot6BushidoRowGrey` that coloured it), so the turn and the 5 MP stay
with the player; a self-target and an ally already at the 5 cap are still
refused at execution, charging no pip. `battle_bestowrefuse` is the suite;
`battle_boostkeep` holds the boosted cases.

**Break class: none of the first three takes one** (Mug's is his weapon's;
Trickshot and Dismantle are Dagger). Steal and Bestow deal no damage,
and Filch deals none either. A class glyph on Filch's row would be wrong about
the property that matters: it chips whatever the row says.

**Story gating: Filch and Bestow at join; the other five by story.** Filch
and Bestow are Steal's rows and Steal is granted at join, so they arrive with
him (the later ruling; the table's Opera house and Vector beats are retired).
The five that came after (#382) are each taught by the beat in the table, and
the gate needed no learned-set byte after all: each beat already sets an
event switch once and nothing clears it, so `Ot6ThiefRowTbl` keys each row on
its switch (`$1E80 + n/8`, bit `n & 7`), and a save past the beat has the row
whatever it did on the way. The Floating Continent's landing sets no switch
of its own; the Air Force gauntlet's `$00A0` (set as its first wave falls,
and never without the landing following, since a loss there is a Game Over)
stands in. Thamasa's first arrival sets none either; Strago's `$008D` does,
on the route's first visit. In story order: Trickshot (the Lete River ride,
while Locke is in South Figaro, so he has it when the player next takes him),
Mug, Dismantle, Appraise, Master's Mark.

**The later rows (#382).** The names are not in AttackName (no pad slot is
left there): the ids are `$E0`-`$E4`, free under command `$05`, and the list
draws them from `Ot6ThiefName` (`Ot6KitListName`, which also took over the
SwdTech names' C1 arm), the banner from `Ot6ThiefBanner` through attack name
type 3, unused in vanilla. The list prints the divine as "Mstr.Mark" (nine
letters, so its price keeps a gap); the banner prints "Master's Mark".

- **Mug** is vanilla's Capture as a row (FF3-US prints the Thief Glove's
  verb as Capture): `Ot6MugCheck` sends the action to `Cmd_06`, so it is a
  Fight swing with his weapon's class (a Sword-type hit with a sword, a Dagger-type hit
  with a dagger) whose landing hits
  each run Steal's effect, and the boost buys swings, two a point, as a
  Fight's does. The boost pays once: the steal on a Capture's or Mug's hit
  rolls vanilla's odds whatever is pending (`Ot6StealBoostLevel`,
  `Ot6StealSlot`; a boosted Thief Glove Capture used to buy both). 4 MP,
  Steal's price: the swing is the Fight he would take anyway.
- **Trickshot** is one thrown coin by Fight's own formula at battle power
  40, whatever he holds, physical, ignoring defense (and with it the
  target's row and Defend), class Dagger. It runs under GP Rain's animation
  command `$18`, which `Ot6BoostDmg` does not gate, so the boost multiplies
  it x2/x4/x8 and its 4 MP escalates with it (`Ot6ThiefCharge`,
  `Ot6ThiefRowCost`): the one test, a price escalates exactly when the boost
  multiplies. It is the Dagger key a sword-holding Locke still has, and a
  hit that defense does not blunt.
- **Dismantle** corrodes first, then stabs: each step takes a quarter of the
  target's defense (`$3BB8`, at least one point), for the rest of the
  battle, and the boost buys steps (one at 0 BP, four at 3 BP, about a third
  of the defense left). The stab (power 20, class Dagger) stays under Steal's
  gated command, so the boost buys no multiplier and 8 MP is flat. The
  corrode is for the party's physical hits that follow.
- **Appraise** is Strago's Scan read (`Ot6AnalyzeOne`): the target's weak
  elements and classes onto the HUD and into the codex, nothing chipped; a
  point or more reads every enemy. 3 MP, Analyze's price, flat (no
  multiplier under command `$05`). With the target the only body standing
  the point reads nothing more and is spent: only the resolve could tell
  (#463).
- **Master's Mark**, the divine, at three points pending: every standing
  body read as Appraise reads it and robbed as a 3-BP Steal robs (its rare
  item, else its common, no roll; nothing from a body already robbed), each
  item straight into the battle's obtained-items queue (BtlGfx `$05`), since
  the attacker's one `$32F4` slot holds a single item. 99 MP, the divines'
  ceiling. Greyed and refused under three; picked at three and taken back,
  it does nothing and costs nothing: no MP (`Ot6ThiefCharge` prices it at 0)
  and no points (`Ot6MastersMark` clears the pending boost, as
  `Ot6JackpotDice` does, so the turn banks an unboosted turn's pip).

Suites: `battle_lockekit` (fire-out-v1: the list, Mug, Trickshot at 0 and 1
BP, Dismantle at 2 BP, Appraise at 0 and 1 BP), `battle_mastersmark`
(fc-alcove-v1: the refusal at 2 BP, the robbery at 3, the take-back),
`menu_thiefpage` (the field page's eight rows). The play driver uses them
(`Driver:lockeLine`, `Driver:lockeMug`): Mug in place of his Fight on a body
that still carries loot, in event battles only (each landing hit shows its
steal message, so a Mug in every battle cost the legs 5-7% more frames for
loot that random battles do not need); Appraise on a body the HUD cannot key yet, in an
event battle or with 1,500 HP or more; Dismantle once a body in an event
battle with 3,000 HP and 64 defense or more; Trickshot on a Dagger-weak body
his Fight keys nothing on; Master's Mark in an event battle with loot on the
field, or a random one with three bodies carrying it.

**Prices** are on mp-economy.md's baseline (8-20% of the real pool at the
level the ability arrives) against Locke's 31 MP at LV6: Steal 4 (12.9%),
Bestow 5 (16.1%), Filch 6 (19.4%). These are **not** monotonic with the tier
numbering above. Only SwdTech must be monotonic, because there the row *is* the
boost level; this is a free-choice menu like Blitz, which already ships Mantra
under Fire Dance. Filch sits at the top of the baseline range because it is the
strongest thing in the slice and five casts from a full LV6 pool is the scarcity
`mp-economy.md` asks for. `Ot6ThiefCostTbl` is a **second** keyed table, not new
rows in `Ot6AbilityCostTbl`: the row ids are AttackName pad slots `$56-$58`,
which sit inside SwdTech's `$55-$5c` key range, and that shared table's single
scan is built on its three key ranges being disjoint. The command gate is what
keeps the two tables apart. Test: `tools/tests/battle_thief.lua`.

**Boost-tiered Steal.** Steal is the party's first *chance verb*:
it rolls dice, so BP buys certainty rather than potency (DESIGN.md's canon rule,
"on chance verbs boost guarantees"). Each point tilts both axes of the vanilla
gamble, the success chance and the common-vs-rare pick, monotonically, and the
full spend removes the roll:

| BP | Success | Item pick |
|----|---------|-----------|
| 0 | **vanilla, to the byte**: level+50−targetLevel, Sneak Ring doubles it | vanilla: 1/8 rare, 7/8 common; an empty picked slot still yields nothing |
| 1 | +40 to the effective level (a hard steal → a coin flip; a coin flip → a near-lock) | 3/8 rare when both present; never "nothing" on a hit (takes whichever slot is filled) |
| 2 | +90 (level parity now auto-succeeds) | 3/4 rare when both present; same fallback |
| 3 | **guaranteed** (the level clamps to $ff, so the roll is skipped entirely) | **rare if present, else the common**, taken outright with no roll |

Rulings that fall out of the vanilla math (see `tools/tests/battle_steal.lua`):

- **Sneak Ring** keeps helping the un-boosted and partial tiers: it doubles the
  residual success chance at 0–2 BP exactly as in vanilla. At 3 BP it has no
  effect, because the level clamp overflows *before* the chance value is ever
  formed, so the ring is never consulted; it has nothing to add to a steal that
  is already guaranteed.
- **Boost never creates loot.** An enemy with nothing to steal, or one already
  looted (both slots cleared), yields vanilla's "nothing" at every tier, because
  the $ffff top-check drops out before the tier logic runs. 3 BP guarantees a
  steal *if there is something to steal*, and "rare if present" falls back to the
  common when there is no rare.
- **No damage, no multiplier.** Steal deals no damage, and the Ot6BoostDmg command
  gate ($05) keeps boost from adding any: a chance verb takes the
  guarantee, not the ×2/×4/×8 a damage verb takes. That keeps the two
  axes separate.

### Celes — Rune Knight (Sword, ice lean)

Her weapon is Sword, or Katana with a curved sword, as Terra's.

A spellblade, as FF5's Mystic Knight is (owner, 2026-11-23, #563): her
command is a list, **RuneKnt**, whose rows put magic on her sword.  Runic,
the stance, is its first row; a blade row arms her weapon with an element
she can cast; the divine is Break Blade.  Her natural magic is vanilla's
table nearly verbatim (sensing, warding, hastening), set against Terra's
fire/life/transcendence; both share Cure.

The list (`ot6_rune.asm`; the Tools shell, as Locke's and Relm's):

| # | Row | What it does | MP | Boost | Learned |
|---|---|---|---|---|---|
| 1 | Runic ✦ | the stance: absorbs the next spell as MP and **+1 BP** ✦; arms her blade with the spell's element | 0 | **turns** ✦ (1/2/3 of her own); at 3 BP **RunicBlade**, a fold | join |
| 2+ | a blade row, drawn as the sword icon and the element (Fire, Ice, Bolt, Wind, Pearl, Poison, Earth, Water) | arms her blade with that element for the rest of the battle, and swings it once in the same action ✦ (#582) | the cheapest spell of it she holds | **the spell line's tier**, as in the Magic list: Fire, Fire 2, Fire 3 at each tier's MP (Poison to Bio); an element with no line refuses | one row per element she can cast now |
| last | **Break Blade** with the sword icon (divine) | her Break spell on the blade: one swing, and for three more of her turns every hit of her weapon takes a shield, whatever the body's keys | 99 | three points only | the Floating Continent (switch `$0266`, or `$00A4`) |

Her eight slots: the command and her natural magic (vanilla's levels), with
the divine in the eighth:

| # | Spell/Skill | Level |
|---|---|---|
| 1 | Runic ✦ (the RuneKnt list: the stance, the blade rows) | join |
| 2 | Ice | join (vanilla 1) |
| 3 | Cure | 4 (vanilla) |
| 4 | Break | 13 (was Imp, #563) |
| 5 | Scan | 18 (vanilla) |
| 6 | Safe | 22 (vanilla) |
| 7 | Haste | 32 (vanilla) |
| 8 | **Break Blade** (divine) | the Floating Continent (story: switch `$0266`, else `$00A4`) |

- **Break at 13, where vanilla has Imp** (owner, 2026-11-23: "let's get one
  of break/osmose/drain onto her spell list natively. what value does imp
  have really on the list?").  Imp is refused by most of the roster: 299 of
  `monster_prop.dat`'s 384 records carry the Imp immunity bit (status
  immunity byte 1, bit `$20`), and an Imped caster stops casting, which
  starves Runic.  Of the three offered, Drain is already Terra's natural
  spell and Osmose duplicates what Runic pays her in MP; OT6's Break (a
  shield whatever the keys, one more a point, `ot6_breakspell.asm`) suits a
  rune knight and makes Break Blade the blade of a spell she owns, as her
  other blades come from what she can cast.  Stray still lends Imp to
  whoever wears it.  A save from before the change has her past 13 with Imp
  learned and Break not: the three spell-known hooks grant her Break by her
  level (`Ot6CelesBreak`, as they grant Strago's Analyze) and write nothing,
  so the load leaves the save's block as the file has it (the golden saves);
  such a save keeps the Imp it learned.
- **The rune.**  Her blade holds one element (or none) for the rest of the
  battle (`OT6_RUNE`, per character; armed only through `Ot6RuneArm`, which
  takes a character, an element and a tier).  Two things arm it:
  - a **Runic absorb** of a spell that carries an element (`MagicProp`'s
    element byte, read at the absorb: `Ot6RuneAbsorb`, from `Ot6RunicBP`).
    An enemy's spell or an ally's: vanilla's ally-spell quirk is kept on
    purpose, and here it is the two-character combo (Terra's Fire into her
    stance is a Fire Blade and her MP back).  Her own spell caught by her
    own standing stance arms it too.  A spell without an element leaves the
    rune as it was.
  - a **blade row**.
  A later arming replaces it, element and tier together.  Nothing else
  clears it: it stays through her
  fall and her return (the simplest rule that reads: the rune is the
  blade's, and a wipe ends the battle), and `InitBP` zeroes it for the next
  battle.  It is separate from the stance's bit (`$3e4c.2`), which comes and
  goes with her turns.  A spell with two elements would be kept whole and
  each element judged on its own at the swing; none of the 20 elemental
  spells Runic can absorb carries two.  One player spell does: Merton is
  fire and wind (and is the only wind a player casts: W Wind carries no
  element), so a caster whose only fire spell is Merton has a fire row and
  a wind row, each at Merton's price and each arming its own element.
- **What it does: weak-only** (owner, 2026-11-23: "hurting more than helping
  is no good").  Her weapon's swings — Fight and each of its boosted swings,
  either hand of a Genji Glove, a counter, Mug and Capture, Jump; every pass
  through `_magicpunch` — carry the rune's element onto a **monster that is
  weak to it** (vanilla's weak byte with `Ot6ElemAddTbl`'s rows) **and
  neither absorbs, nulls nor halves it**, nor has it nulled by a ForceField
  (`Ot6RuneBites`, judged per target in `Ot6TargetPre`).  There the hit
  truly carries the element: vanilla's weakness doubles it and `Ot6Chip`
  takes a shield and reveals the weakness, once a hit.  On any other body
  the rune does nothing, so it never turns her Fight into an element a body
  drinks; measured before the rule was set, the caster of an absorbable
  elemental spell itself absorbs that element in 73 of 240 (monster, spell)
  pairs (#563).  That is its difference from Relm's Tint, a colour the
  player picked, which lands on a body that drinks it.  The weapon's own
  element and a Tint on her apply as before, OR'd in.  A thrown weapon is
  not a swing (as for Tint), nor is the spell her weapon casts by itself (a
  ThunderBlade's Bolt).  Halving is refused with absorbing and nulling
  because a halved hit also hurts more than it helps.
- **The rune's tier buys damage, not shields** (owner and lead,
  2026-11-23).  A rune is tier 1, 2 or 3: the place of the spell that armed
  it in its line (`Ot6FoldTbl`: Fire 2, Ice 2, Bolt 2 and Bio are tier 2,
  the 3s tier 3, every other spell tier 1; `Ot6RuneTierOf`).  A blade row
  boosted climbs its line as the Magic list's row does, so one point on the
  Fire row is a Fire 2 Blade and two a Fire 3 Blade, at the tier's own MP,
  the row showing the tier's name and price as R is pressed; R adds no
  point her MP cannot pay for (#555), a third point adds nothing, and the
  boost is spent as any boosted action's is (no point earned that turn).
  Whether she "knows" the tier is the Magic list's rule: boost reaches up
  from the line's head.  Pearl, Quake, Merton and the other spells that head
  no line take no boost (R is refused, `Ot6RuneNoBoost`, and a boost raised
  on the command window first is dropped before it costs anything,
  `Ot6KeepBoost`).  An absorb takes the tier of the spell absorbed: Fire 3
  caught is a tier-3 fire rune.  On a body the rune bites, the hit's
  weakness multiplier is x2 at tier 1 (vanilla's), x3 at tier 2 and x4 at
  tier 3 (`Ot6RuneWeakMul`); the chip stays one a hit at every tier.
- **Blade rows follow what she can cast.**  A row is listed for each element
  some spell in her battle Magic list carries (`Ot6BladeCost` walks the list
  the Magic window draws: her natural spells and the ones her worn esper
  lends), so the rows follow an esper swap with no save data: Ifrit gives a
  Fire Blade, Ramuh a Bolt Blade, Maduin all three; with no esper she has
  Ice (and Break, which carries no element and so has no row but the
  divine's).  The worn shields that grant a spell count too.  The price is
  the cheapest such spell's own (through a Gold Hairpin or Economizer), or
  its line's tier at the boost pending.  **Mute** (owner, 2026-11-24: "it's a spell
  blade, so she must be casting some sort of spell to enable it.  it
  wouldn't remove an existing spell blade, but should stop applying it"):
  while she is Muted every blade row and Break Blade greys in the list and
  its A buzzes, as a Muted caster's spells do (`Ot6RuneRowGrey`), and one
  picked before Mute landed does nothing at its action and charges nothing,
  the boost kept, as Break Blade short of three does (`Ot6RuneExec`).
  Runic stays usable, as vanilla's is (Mute greys only Magic, Lore and
  X-Magic, `UpdateCmd_03`-`05`), and its absorb still arms the rune: the
  absorb is no cast of hers, and vanilla's Runic absorbs while Muted (its
  gate, `RunicEffect`, refuses only Death, Petrify, Sleep, Stop, Frozen and
  Hide).  A rune or a Break Blade already on the blade stays and keeps
  working.  The same holds for Gogo's list.  `battle_spellblade` check 13;
  an Imp's command window turns
  Runic into Fight, as vanilla's does.  Like Runic itself, the command
  greys without a runic weapon in hand (vanilla's `UpdateCmd_01`), and the
  list with it.
- **A blade row swings** (#582; owner, 2026-12-06: "one swing sounds right
  to me").  Her turn arms the blade and then swings it once, at the body the
  player picks: the row's target cursor is Fight's (`Ot6BladeAim`: an enemy
  first, any body may be picked; with an Offering all the enemies, as
  Fight's), where through v0.56 it was her own, like Runic's, which keeps
  it.  On screen: the banner, the element's sign beside her name as her
  weapon is drawn (`Ot6SwingPal_ext`), the hit; no raised sword, and the
  banner stands 32 frames whatever the message speed (`Ot6NameWait_c1`), so
  an unboosted blade turn is a Fight and about 50 frames (124 against 73
  with one sword at TunnelArmr, 211 against 156 with two in
  Darill's Tomb, and 247 at two points, which took 293 before #583;
  `build/attempts/wt/v057-rc/logs/len_late_rc.log`).  The swing is
  an ordinary unboosted Fight (`Ot6BladeCmd` joins `FightAttack` past its
  boost; `Ot6BladeSwing` gives it a fresh Fight's state): one a hand with
  two weapons (#587), the Offering's four a hand, a new target if the one
  picked has fallen, the weapon's own on-hit effects, and a monster that
  answers a Fight answers it.  The boost buys the tier and no swing ("boost
  pays once").  A refused row (Mute, short MP, Break Blade short of three)
  swings nothing.  Bserk and Muddle never pick a blade: she Fights, or
  raises the plain stance.  `battle_bladeswing`; the sign's timing,
  `battle_runesign`.
  Measured, one action on a shielded body, damage / shields taken, the mean
  of eight (staged bodies, her own gear; `build/attempts/wt/v057-celes/`
  `lab_early.txt`, `lab_late.txt`).  Early is TunnelArmr, level 13, one
  MithrilBlade; late is Darill's Tomb, level 33, two swords.  Through v0.56
  every blade cell was 0 / 0.

  | | early, weak | early, not weak | late, weak | late, not weak |
  |---|---|---|---|---|
  | Fight, 0 / 1 / 2 / 3 points | 37/0, 72/0, 110/0, 150/0 | 36/0, 72/0, 110/0, 156/0 | 419/0, 655/0, 876/0, 1171/0 | 422/0, 648/0, 886/0, 1094/0 |
  | Ice Blade, 0 / 1 / 2 points | 71/1, 105/1, 162/1 | 36/0, 35/0, 40/0 | 875/2, 1357/2, 1710/2 | 394/0, 461/0, 481/0 |
  | Fight with ice on, 0 / 1 / 2 / 3 | 74/1, 146/2, 221/3, 302/4 | as Fight | 824/2, 1300/3, 1740/4, 2290/5 | as Fight |
  | Break Blade | | | 460/2 | 464/2 |

  Arming pays its turn on a weak body (two turns, a blade then a 2-point
  Fight: 292 damage and 4 shields early, against 147 and none for Fights
  alone and 221 and 3 in v0.56), and boosted Fight stays the better use of
  points everywhere the element does not bite, and the way to take shields
  once it is on.
- **The window has eight cells** (the Tools shell does not scroll): Runic,
  Break Blade and six blades.  Celes never has more (Ice and one esper's
  spells); a Gogo whose seated party holds all seven elements player magic
  has is not offered the last in element order.
- **Break Blade** (kit slot 8, the divine; owner, 2026-11-23): her Break
  spell on the blade.  Offered
  only with three points pending (the row greys and the A button buzzes
  under three; a list pick's boost cannot be lowered at target select,
  #555, and a Mimic's copy short of three does nothing and costs nothing),
  99 MP.  It swings once as it is cast, under its own rule (#582), and for
  three of her turns after the cast (`OT6_BREAKBLADE`, counted
  down as each of her actions ends, the span a 3-BP Runic stands for; a
  fallen Celes takes no turns, so it waits on her; a counter of hers is
  not a turn: `ExecRetal` ends at `EndAction` without `Ot6ActionEnd`, the
  one place the count is spent, so a Black Belt's counters swing under it
  for free; no suite checks the counter case) **every landed hit of her
  weapon takes one shield**, whatever the body's keys, on top of its damage
  (`Ot6BreakBladeTake`, Bum Rush's kind of take: a body that keys her
  weapon's class or the hit's element loses that hit's shield to the chip
  instead, which also reveals the key, so a hit never takes two).  The
  elemental rune waits while it runs and applies again when it ends.
  Learned on the Floating Continent, where she turns her sword on Kefka:
  switch `$0266` is set in that scene when she is in the party there, and a
  party that left her on the airship has the row from the World of Ruin's
  first scene (`$00A4`); no save can be made between the two, so a save past
  the beat has the row whatever version wrote it.  Vanilla has a sword of
  the same name, the one that casts Break; it keeps it (owner, 2026-11-23:
  "don't worry about the name clash"; "Shatter" was tried for an hour and
  dropped), and the two do not interact beyond the sword being a weapon she
  can swing.  No other row's name is an item's, a spell's or an attack's:
  the blade rows' banners ("Fire Blade", "Bolt 2 Blade", "Bio Blade") match
  nothing in the item, magic, attack, esper-attack or monster-special name
  tables (the nearest are the sword ThunderBlade and Sabin's Air Blade), and
  their list rows are a spell's name behind the sword icon on purpose.
- **RunicBlade is a fold now, not the divine** (#563): what a full boost
  buys on the Runic row once she has learned it (switch `$0068`, the Magitek
  factory), as Ultima is what one buys on Terra's Fire.  It is unchanged:
  the stance stands for three of her turns and sends every spell it absorbs
  back at its caster as her own free cast of it, through vanilla's
  counterattack queue (`Ot6BladeRaise` / `Ot6BladeAbsorb` /
  `Ot6BladeBounce`).  The bounce is the absorbed spell, not a stronger one,
  and no Runic stance absorbs it again (`Ot6BladeNoRunic`).  An ally's spell
  she absorbs goes back at the ally, and a spell of her own that her stance
  catches goes nowhere.  Only player magic ($00-$35) bounces; a counter is
  not countered back, and a battle with counters off bounces nothing.  The
  bounce waits in the counter queue behind turns already waiting, so its
  caster can fall first; it then lands nothing (#423).  It arms the rune as
  any Runic absorb does.  `battle_runicblade` (an ally's Bolt),
  `battle_runicmonster` (a monster's spell).
- **Runic's absorb becomes MP and banks 1 BP** (`Ot6RunicBP`, ot6_boost.asm,
  hooked into vanilla's `RunicEffect`). Rulings, all covered by `battle_runic.lua`:
  an absorb at a full bank is **capped, never wrapped**; the
  no-regen-after-boost rule does not gate it, because that rule
  governs a turn's own end-of-action tick while the absorb is paid
  during the *caster's* action, so boosting on the turn she raises Runic
  still pays for what she catches; and only the Runic *command*
  pays, not the separate "enemy runic" stance a raging Gau can carry (which
  arms no rune either).
  Vanilla's own gate is untouched: what Runic can absorb is still set by the
  spell's `MagicProp` absorb flag, which excludes every esper and every
  MagiTek beam. The Narshe school's $026F now names the BP.
- **Boosted Runic: on reactive verbs, boost buys duration.**
  This is the third canon category, stated in DESIGN.md because future reactive
  verbs inherit it. 1/2/3 BP = **1/2/3 of Celes's own turns** during which
  the stance stands and **she acts normally**. There is no tier that buys
  the free turns without the duration: vanilla ends the stance in
  `QueueAction` (battle_main.asm:511) *because* she acted, so the only way
  she can act without dropping it is for the stance to outlive her action.
  Rulings:
  - **The duration is counted in turns, not absorbs.** A player can read a
    turn count off the fight ("three turns of shield"), while an absorb
    count depends on the enemy's script. A turn count also bounds the
    economy without extra work.
  - **The BP earn is once per round** (`OT6_RUNICPAID`), the same cap
    True Knight takes. Without the cap, the earn would scale with absorbs and
    with how many things are casting; with it, the earn does not scale.
  - **The MP half stays per absorb and uncapped.** Only the BP earn is
    rationed. Vanilla's restore is the reason a rune knight benefits from a
    caster boss, and rationing it would delete the ability's own reward.
  - **Vanilla's ally-spell quirk is kept.**
    Runic absorbs a *friendly* cast as readily as a hostile one, and a stance
    that stands for three turns will absorb a lot of Terra's Cures. That is
    the constraint that stops a standing shield from being strictly good,
    so it is documented rather than patched; since #563 it is also how an
    ally hands her an element.
  - Known edge: a spell that arrives while Celes is stopped/asleep clears
    the stance bit at `RunicEffect`:8671 without absorbing (vanilla's own
    `CheckStatus` gate), and the bit only comes back at her next turn. The
    duration is not shortened, but that spell is not absorbed. Left as vanilla.
- **What the player sees.**
  - *The swing's colour.*  A swing at a body the rune bites is drawn in the
    element's colours, the weapon's sprite and the hit on the target both
    (`Ot6SwingPal_ext`, at `InitWeaponAnim`'s palette load): the Flame
    Sabre's, the Blizzard's, the ThunderBlade's and the Illumina's own
    palettes for fire, ice, bolt and pearl, and the nearest existing ones
    for wind, poison, earth and water (no palette data added); a Break Blade
    swing has its own, violet.  A swing at any other body keeps the weapon's
    colours, so the colour comes with the doubled number and the shield
    lost, and a red swing never lands on a body that shrugs fire off.  (An
    action's passes are all computed before its script plays them, so the
    colour is judged at the animation, from the pass's own target, by the
    rule the hit was judged by.)
  - *The standing sign.*  The rune's element icon, in its colour (the
    weakness strip's), stands in the sixth cell of her name in the party
    window, against her boost cell; a running Break Blade shows the sword
    there (`Ot6RuneSignStage`, written with the boost cells).  The name row
    is full (six of name, the boost cell, four of HP, six of gauge), so a
    six-letter name shows no sign; CELES, GOGO and LEO are shorter.
  - *The banner* at a blade row or Break Blade: its name, with the tier
    ("Fire 3 Blade").  The sign has one cell, so it does not show the tier.
  - *The list* draws a blade row as the item lists' sword icon and the
    element, or the line's spell at the boost pending ("Fire 3").  Break
    Blade is spelled out: "Break" is the spell in her Magic list.
- **Gogo** opens the same list with his Runic pick (#547): the stance (a
  RunicBlade at 3 BP), a blade row for each element *he* can cast (his
  Magic list is the seated party's), and Break Blade once the party has
  learned it; his Runic's absorbs arm his blade.  **Mimic** copies the
  action, and the action is self-targeted (a copy of Runic has always
  raised the copier's own stance), so his copy of a blade row arms his own
  weapon with that element, free, and his copy of Break Blade takes three
  of his own points, as his copies of the other divines do.
- **Engine-chosen turns** (Muddle, Charm, the Colosseum) never reach the
  list: `RandCharAction` queues Runic with attack byte `$00`, which is no
  row's id, so it is the bare stance (no blade, no Break Blade; a boost is
  never spent by the engine).  Berserk only Fights, with whatever her blade
  holds.
- **Balance, measured and not tuned** (#563).  With a rune that suits the
  body, each swing chips, so a 3-BP Fight is four chips and doubled hits
  (eight with a Genji Glove's two weapons: a 1-BP Fight by a two-weapon
  CELES chipped four, `build/attempts/wt/v051-spellblade/suite/`).  That is
  what Tint already gives any fighter for four turns at 10 MP and Relm's
  turn; the rune costs Celes's own turn and 4-6 MP (or nothing, from an
  absorb), lasts the battle, is hers alone, and cannot backfire.  The
  tiers, on a body staged weak to fire with its shields up, a two-weapon
  CELES at level 33 (`build/attempts/wt/v051-spellblade/tier/`): a 0-BP
  Fight's two hits took 575 and 598 HP with a tier-1 rune and about 1,144
  with a tier-3 one (the hits read 1,164 and 1,124 before the shield's
  half), where they take about 290 with no rune; Fire 3 cast at the same
  body took 2,986 and 2,820.  A Fire 3 Blade costs Fire 3's 51 MP, so it
  has repaid one cast of Fire 3 after about ten hits over a tier-1 blade
  (4 MP) and seven over a bare one: five unboosted two-weapon Fights, or
  little more than one at 3 BP (eight hits), and every hit also chips.  It
  is a long fight's purchase, not a random battle's.  Break
  Blade, from a bank of five and through the real menu in Darill's Tomb's
  random battles (a two-weapon CELES, nothing staged): on the ROM before
  the final merge, six uses over two seeds took 4, 4, 4, 4, 6 and 4 shields
  from 41 landed hits (`build/attempts/wt/v051-spellblade/balance/`); on
  the final ROM, two distinct draws gave four uses, 4, 7, 6 and 4 shields
  from 31 hits (`build/attempts/wt/v051-spellblade/final/labs/`: bal0's
  one use before its controller failed, and bal2's three; bal1 replayed
  bal2's draw exactly and is not counted).  Most uses ended with nothing
  standing unbroken: those formations hold four to seven shields, so the
  formation, not the blade, set the number.  The blade itself has no cap:
  one shield a landed hit of her weapon for three of her turns, so 6 a use
  with one weapon from a full bank (2 BP, 0, 1), 9 with two, about 27
  with a Genji Glove and an Offering (not measured); 4 and 7 from a bank of
  exactly three (#587: a boost's swings are the first hand's).  That is intended (owner, 2026-11-24: "let's allow
  offering and genji glove being crazy. that's true to the original.").  Bum Rush takes four in one turn for the same 99 MP, and
  Cleave four from every death-immune body at once.
- **The field page** (#563, the owner 2026-11-23: "the full treatment"):
  Skills > RuneKnt, the list's tenth row, under Painter.  The row reads
  BattleCmdName's record, as the TresHnt and Painter rows do; the Status
  screen's command box and Gogo's picker already read the same record
  (`menu_runeknt`), which is all the Status screen shows of Locke's and
  Relm's kits too.  The page lists the rows the battle list would offer
  now, in its order: Runic (free, no price drawn); a blade row for each
  element of which the field Magic list has a spell for the character,
  priced at the cheapest such spell as that list prices it (Gold Hairpin
  and Economizer included); and Break Blade last, its name and 99 once
  learned and the other pages' locked marker until then.  The battle list
  reads the caster's battle Magic list; the field has none, so the page
  asks the field Magic list's own test of each spell (`_c350a2`:
  `Ot6FieldSpellKnown`'s learned spells, Break by her level, the worn
  esper's spells and worn items' grants), and the two follow an esper put
  on or taken off together.  For a Gogo carrying the command that test is
  the seated party's union, as his field Magic list has it (and his own
  stone's spells once he is revealed as Leo with Summon picked), which is
  what his battle list holds.  Six blades at most, the battle shell's eight
  cells less Runic and Break Blade; the cursor walks only the rows there
  are.  The help window shows a line a row (`tools/kit_pages.py`'s RUNE
  table, eleven lines by row id: a blade's line names its element and
  says "Boost it like Fire" on the four elements with a spell line, "Takes
  no boost" on the rest; Break Blade not learned says where it is learned).
  The row is white for whoever carries the command **and holds a weapon
  that allows Runic**, and grey otherwise: no relic rewrites command `$0B`,
  but battle still greys it when neither hand's weapon carries the runic
  property (vanilla's `UpdateCmd_01`; for Celes a Flail, a Morning Star,
  the Atma Weapon or bare hands), and the field menu offers no page where
  the battle offers no list, as under a Thief Glove or a Fake Mustache
  (`ot6_runeknt_page.asm`; `Ot6RunePageRows` and `Ot6RunePageOpens` in
  `ot6_runepage.asm`; `menu_runekntpage`, `menu_runekntpage_wob`).  In the
  built ROM Merton carries fire and wind and W Wind no element, so Merton
  alone gives a Fire row and a Wind row at its 85 MP.
- Suites: `battle_spellblade` (the list, arming from an ally's spell,
  replacement, persistence, the weak-only rule with absorbing, nulling and
  halving bodies, each hit of a boosted Fight, the tiers' prices and
  multipliers, the colours and the sign, the divine's gate, count, take and
  the rune's return, the switch, the engine's pick), `battle_spellblade_esper` (the rows follow her esper),
  `battle_runicmonster` (an enemy's spell arms it), `battle_gogokits` and
  `battle_gogomimic` (Gogo's list and copies, the rows with no line),
  `save_celesbreak` (an old save's Celes has Break by her level, nothing
  written), `menu_runeknt` (the command's name in the three windows that
  draw it), `menu_runekntpage` and `menu_runekntpage_wob` (the field page:
  its rows against a model, following her esper, Gogo's, the weapon rule,
  Break Blade learned and locked), `battle_runic`, `battle_runicblade`.
  Mutants, one an arm:
  `build/attempts/wt/v051-spellblade/mutants/mutants.py`, and the page's in
  `build/attempts/wt/v051-spellblade/sb4/mutants.py`.

### Setzer — Gambler/Merchant (Ranged: cards, dice, darts)

Slot ✦ is the signature; Coin Toss and Hired Help carry the merchant house
(paid in gil, not MP); the divine is **Jackpot**, a Fixed-Dice triple
payoff, never Slot itself ✦. His cards, Trump, Dice and Darts chip Ranged on Fight;
the Fixed Dice are null-break (large numbers, no chip, row ignored, vanilla
behaviour preserved ✦). Decisions below were made as the TLM's delegate
for #319 (2026-10-02), each with its reason.

| # | Ability | Price | Chip | Boost buys | Source |
|---|---|---|---|---|---|
| 1 | Slot ✦ | free | the reel's attack | the rig's certainty (see Steal's ladder; `ot6_slot.asm`) | join |
| 2 | Coin Toss | level × 30 gil a toss | Ranged, one per body a toss (every enemy) | another toss a point (1 + boost tosses, each its own gil, hit and chip) | join |
| 3 | Hired Help | level × 50 gil a hire | a class the target is weak to (its row's lowest bit: Sword $01, Dagger $02, Blunt $04, Ranged $08, Katana $10, Spear $20), one a hire | another hire a point (1 + boost hires, each its own fee, hit and chip) | join |
| 4 | **Jackpot** (divine) | 99 MP, at 3 BP | null-break | the divine itself: the full boost buys a throw of two rolls, each its own gamble and its own hit | his World of Ruin return (Kohlingen, switch `$00CA`) |

**The table behind Slot.** Setzer's rows are FIGHT, SLOT, MAGIC, ITEM and
the menu is four rows, so like Locke he has no spare slot, and his third
row is the Magic an Esper gives him. The ladder goes behind the row he has:
`OpenCmdMenuTbl[$0f]` opens a Tools-shell list (mode `$6168 = 4`) whose
first row is Slot itself; Slot's row closes the list and opens the reels
exactly as the command window did, so the reels, their boost ladder and
their charge are unchanged. *Reason: Locke's thief list is the precedent,
and it keeps Magic.* A Coin Toss relic still turns Slot into GP Rain (no
table), as a Thief Glove turns Steal into Capture; a Gogo with Slot opens
the same table (#547, [kit-gogo.md](kit-gogo.md)). The row ids are the
last AttackName pad slots: Coin Toss `$59`, Hired Help `$5a`, Jackpot
`$5b`, Slot `$5c` (Slot never queues, and `$5c` is the id Ot6Oblivion keys
Cleave on). `ot6_setzer.asm` has the machinery.

**Coin Toss is GP Rain as a kit row.** It runs vanilla's GP Rain effect:
it takes level × 30 gil and deals twice that, ignoring defense, split over
the targets (the enemy side). *Reason: the relic named Coin Toss already
is this verb in FF6; the kit row makes it Setzer's own without a relic
slot.* Coins are Ranged, like his cards and dice, so it chips one shield on each
body whose row holds Ranged: the wide key the guideline asks for ("Special is
a common key", written when the class was special ¤). **Boost buys tosses**
(owner, 2026-10-02: boost pays
through more hits, never a bigger one, so no point is lost to the 9,999 cap
on one hit -- at L50 one doubled toss already capped on a lone unshielded
target): 1 + boost tosses, one pass of the action each (`Ot6SetzerEffect`
adds the boost to the attack count), each at level × 30 gil, each its own
hit on every body and its own Ranged chip on every Ranged-weak one. Three
points are
four tosses and four chips a body. A toss after a body falls splits over
the bodies left (`battle_passretarget`). Once the tosses have felled them
all, the tosses left are not thrown (#545, the owner's trial; see
[multi-hit.md](multi-hit.md) §6). A toss or a hire that finds no body
standing pays nothing (`Ot6CoinPrice`, `battle_hirerefund`). The Coin Toss relic's GP Rain buys
tosses the same way (`Ot6RainPasses` in Cmd_18); before #319 its boost
bought nothing (Ot6BoostDmg's multiplier runs before GP Rain's effect
overwrites the damage). (Earlier the same day the boost doubled the coins,
×2 gil and ×2 damage a point; set aside for the cap.)

**Hired Help is a sellsword whose weapon fits the target.** One enemy; a
hire costs level × 50 gil and lands twice its fee, and its break class is
the first class in the target's weakness row by bit (Sword $01, Dagger $02,
Blunt $04, Ranged $08, Katana $10, Spear $20: the row's bits, not the one
order the HUD draws); a target with none takes an unkeyed hit.
*Reason: the merchant buys the key the party lacks; it is priced in the
resource a WoR party has a lot of, but a player feels (1,550 gil a hire at
L31).* Through v0.50 it was never special ¤ (Coin Toss's and the cards');
under six classes a hire swings Ranged where that is the first class in
the row (`Ot6HireClass` takes the row's lowest bit). It reveals
the class it chips, as any chip does. **Boost buys hires** (owner,
2026-10-02: boost pays through more hits, so it never runs into the 9,999
cap on one hit): 1 + boost hires, one pass of the action each
(`Ot6SetzerEffect` adds the boost to the attack count Ot6HitCount uses),
each paying its own fee, landing its own hit and chipping its own shield.
Three points are four hires, four chips and 6,200 gil at L31; a hire
lands 3,100 there (1,550 shielded, 6,200 on a Broken body), and its fee
never passes 4,950 (L99), so the damage cannot wrap (the old one-hire x8
fee wrapped from L82) and a hire that meets the cap on a Broken body still
leaves every point its own hit. A hire stays on the body it was sent
at: once that body falls the hires left are not paid or sent to another
monster, as with every pass OT6 adds to a single-target action (#545, the
owner's trial; `Ot6PassSpent`, [multi-hit.md](multi-hit.md) §6). The next
figure walks in, finds no one and walks off, so Setzer comes home; it
pays nothing.

**Each hire is somebody new** (owner, 2026-10-02: a growing crew, not the
same guy again). Setzer walks out of sight, and each hire walks in where
he stood, swings the weapon that fits the target and walks off: the 0 BP
hire is a merchant, and each point brings the next, tougher figure, an
Imperial soldier, then an Imp (owner, 2026-11-17: in place of General Leo,
who is not to be seen before Gogo's reveal nor beside him after it,
[leo-reveal.md](leo-reveal.md)). The fourth hire (3 BP) depends on
Shadow (owner, 2026-10-02):
- **Shadow**, FF6's own mercenary for hire, when he is there to hire:
  recruited and not left on the Floating Continent (event switch
  `$02E3`: his recruitment sets it, and the escape's Jump without him
  clears it), so a Shadow who made the airship is for hire in the World
  of Ruin before he rejoins;
- **Interceptor** while Shadow is in the battle's party, standing or KO'd
  (he can't walk in from outside it, so his dog takes the job and bounds
  in with his counterattack); with no body left to hit, the dog's pass
  draws nothing;
- **a Phantom Train ghost** when Shadow can't be hired (never recruited,
  or left behind on the Floating Continent): the ghosts who joined Sabin's
  party on the train are FF6's other hired hands, and their battle sprite
  set is in the ROM.

Where they walk: in a front, back or side attack, off the screen edge
behind the party (away from the enemies, the way the turn's step back
goes); in a pincer, where the party stands mid-screen between the two
sides, up the party's column and off the top edge, the slot hidden
whenever a tile would be pinned to y = 151 (Float's bob and magitek's
lift counted). Every swap of the slot's graphics happens with the slot
hidden and out of sight, and
Setzer's pose is put back after the last hire as it was before the first.
*Reason: the boost buys hires, and a hire should look hired. The figures
are the ROM's own full battle sprite sets (Locke's disguises, the Imp
status's, Shadow, the train's ghosts), drawn in Setzer's own slot: no VRAM and no new art;
each figure's palette is loaded into Setzer's slot's palette while it
stands in.* The weapon is a fixed one a figure and class (merchant: Dirk,
Regal Cutlass or Mithril Rod; soldier: Mithril Blade, Mithril Pike or
Morning Star; Imp: Imp Halberd or Morning Star; Shadow: Kodachi,
Ashura or Flail; ghost: Dirk, Mithril Blade, Mithril Pike or Bone Club);
it is a picture only, the class is the hire's. A hire that finds no body
still walks in, and leaves without a swing. The animation draws no Rand
and leaves `$be` as it was; the longer action shifts the frame clock and
ATB timing, so later draws and later battles' keys move (the review
measured the next battle's key: `$be` 60 against E0, build/attempts/wt/
hire-sprite-review/). (`Ot6CoinAnim`, `Ot6HireMark`, `Ot6ShadowHirable`;
`battle_hiredhelp` (1 BP, 0 BP) and `battle_hirecrew` (3 BP, 2 BP) hold
every pass, swap, strike and the restore to the animation's own state,
and count every tile of Setzer's slot the engine pins on any frame of a
hire; the ghost, Interceptor and the pincer (a floating Setzer's too)
are played in labs. Evidence and negative controls: build/attempts/wt/
hire-sprite/round2/, round3_main/ (the v0.24 merge) and round4/.)

**Jackpot (divine): the Fixed Dice come up a triple.** One enemy, by
vanilla's dice arithmetic: face³ × level × 2 for the three dice, times the
face again for the triple (saturating at 65,535 as vanilla's loop does),
then the hit as any hit lands: halved while the target's shields hold,
doubled once it is Broken, capped at 9,999. Null-break: the Fixed Dice
are the outliers, so it chips nothing and ignores the row. **It is a
divine, so its one gate is the full 3-BP boost, and that boost buys a
throw of two rolls** (owner, 2026-10-11; `OT6_JACKPOT_ROLLS`): each roll a
face 1-6 at near-even odds, 42-44 of 256 a face, consistent with the
measurement below (one battle Rand, drawn again past 251, mod 6; the redraw
takes the table's next byte, a fixed successor), each its own triple and
its own hit.  Under three points the row greys and is refused; a throw
whose boost was taken back after the pick rolls nothing and pays nothing.
A roll whose target fell to the roll before is not rolled (#545): the
throw ends there, with no triple, no dice and no draw. What one
roll lands (the means at even odds; the 42-44 weights move them by under
2%):

| face | L31 shielded | L31 unshielded | L31 Broken | L50 shielded | L50 unshielded |
|---|---|---|---|---|---|
| 1 | 31 | 62 | 124 | 50 | 100 |
| 2 | 496 | 992 | 1,984 | 800 | 1,600 |
| 3 | 2,511 | 5,022 | 9,999 | 4,050 | 8,100 |
| 4 | 7,936 | 9,999 | 9,999 | 9,999 | 9,999 |
| 5 | 9,999 | 9,999 | 9,999 | 9,999 | 9,999 |
| 6 | 9,999 | 9,999 | 9,999 | 9,999 | 9,999 |
| a roll's mean | 5,162 | 6,012 | 7,017 | 5,816 | 6,633 |

so a throw's mean is twice the roll's, about 10,300 shielded at L31.
**Re-justified for repeated use** (the owner removed the once-a-battle
limit): it was priced at 99 MP for up to four 9,999 hits *because* it came
once a battle.  Now a throw can come every fourth turn, so the throw is two
rolls, half the old ceiling, and the price stays 99, the shared ultimate
ceiling: a third of his L31 pool (297), so a full pool buys three throws a
fight, about 31,000 expected shielded at L31 over a dozen turns.  That is
the strongest damage in his kit and worth the full boost (a 3-BP boosted
Fight lands a few thousand), and it is a gamble: a sixth of rolls are a
face 1 (31 damage), so a throw can whiff.  Two rolls rather than one keep a
whole throw from being a single dud.  (The earlier "1 + boost rolls" and
the once-a-battle flag are retired with the rule.)
The labs that measured the faces (`build/attempts/wt/kit-setzer/
jackpot-dist/`, `labs-r3/`): a fight, dice included, is fixed by its
battle key and the inputs, and from the grave the key takes 16 values, so
runs repeat throws and the labs count each distinct throw once. Played
throws at 3 BP, the fight varied by 15 keys and six in-battle stands: 30
distinct throws of 96, 120 rolls, faces 1-6 14 / 24 / 19 / 27 / 19 / 17,
chi2 5.6 (5 df; 11.07 is p = .05). The earlier fault-injected lab's 3-BP
fives (34 of 320, chi2 14.0) were in part repeats: 64 distinct throws of
80, 256 rolls, 43 / 54 / 50 / 36 / 30 / 43, chi2 9.1. Nothing else is
bought: no multiplier (cmd `$0f` is in Ot6BoostDmg's gate) and the MP is
flat.  **Learned on his World of Ruin return** (switch `$00CA`, set when
he rejoins in Kohlingen's inn). *Reason: divines come by story, and his arc
is the tomb and the Falcon; in the WoB his L16-25 Jackpot would land
9,999s against bosses of 5-10k HP, so it waits for the WoR, where it makes
him a recruit that matters at once.*  **Mimic copies the throw**, and the
gate is the copier's own boost (the dice read it at execution): a Gogo with
three points pending throws two rolls free; one without throws nothing.

**Prices.** Slot stays free. Coin Toss and Hired Help cost gil only (the
side window names what the whole action takes at the pending boost,
"1920 GP", where the other rows have "nn MP", `Ot6GilLine`, `battle_listwords`;
the row greys and is refused when the purse cannot pay the
price at the pending boost, `Ot6SetzerRowGrey`, the same grey the confirm
reads). Jackpot greys for MP or once spent. One authority each:
`Ot6SetzerCost` (MP, flat, Ot6AbilityCost's `@slot` arm, which charges a Jackpot only at
the full boost) and `Ot6CoinGil`
(gil a throw or a hire; `Ot6CoinTotal` the whole action's, which the grey
reads). Tests: `battle_cointoss`, `battle_hiredhelp`, `battle_jackpot`,
`battle_setzergrey` (the purse's grey and refusal), `battle_gprain` (the
Coin Toss relic's GP Rain), `battle_hirerefund` (a hire past the last
body pays nothing) and `battle_passretarget` (a hire, roll or swing whose
body fell ends its action and moves to no other body, and a toss re-splits
over the survivors). The
coin suites throw in the battles that deal a
Ranged-weak crowd (the engine's alive mask, so a petrified body is out)
and assert that a toss split and chipped; the other battles are fought out
by the route's fight driver with field care after, within a budget decoded
from the room's pool (the worst encounter-counter state's encounters to
the next crowd, 19 here, per crowd the throws need). `battle_jackpot`
holds every roll to the draw rule, and a bounded search over grave waits,
in-battle stands, Defends and the others' Fight or Defend (128 throws at
most, 99 of them distinct here; a throw redraws with p = 6.1%, so a miss is
0.939^99 = 0.2%) finds a draw whose early kill leaves a pass empty and one
that redraws past 251, or fails by name;
`battle_setzergrey` prices two, three and four throws against the purse,
step 5 from the purse step 4 left. Negative controls: the mutant ROMs
(`mutants5.py`, same-size edits for the savestate suite) and the no-edit
control built by the same pipeline, in
`build/attempts/wt/kit-setzer/m7/` (and `m8/`, battle_jackpot's revised search); the earlier `px13/m2/` set that
c9fccbd6 cites (the floor curve's mutants) was lost with px13's worktree
before it was copied, and the curve it tested is gone.

**The route's driver plays the table** (`Driver:setzerLine`, lib/ot6.lua;
#353), reading what an informed player would: Jackpot, when the bank holds
three, priced as the gamble it is, by a roll's expected landed damage (the
six faces after the shields' halving or the Broken double, capped at 9,999
and the target's HP), when the throw's two rolls are expected to land 4,000
on a target of 4,000 HP or more; Slot
at 3 BP in a random battle against two or more (a chosen triple); Coin
Toss when its revealed Ranged chips two or more bodies, with a toss a point up
to the most shields among them; Hired Help when the
target's revealed row holds a physical class his own Fight does not key,
with a hire a point up to the shields left (bank and purse allowing).
Gil is spent only above a 20,000 reserve, and only in event battles (a
boss, a monster chest): measured, Hired Help in the World of Balance grind
cost some 30,000 gil a run against the control and bought no fewer deaths
(route-wor-falcon.md 13.12), so random battles get his free Fight. `opts.setzer = false` is the
old behaviour (the control arm of the Falcon arc's labs,
route-wor-falcon.md 13.10).

### Shadow — Assassin (Dagger: ninja blades, daggers; Ranged: Throw) (#383)

Learned by acquisition, as Edgar's Tools are: his eight skills are the
eight throwing items, all behind Throw, his signature, and the divine is
Assassinate on a full boost (below, "Sketches").  Throw also takes any
weapon in the bag, as in vanilla.

| # | Skill | Effect | Break key | Source |
|---|---|---|---|---|
| ✦ | Throw | the signature verb: throws the item picked, which is spent; boost multiplies a damaging throw x2/x4/x8 | the item's | join |
| 1 | Shuriken | a thrown star | Ranged | World of Balance weapon counters (Kohlingen, shop 17; Albrook, 25; the Phantom Train's ghost merchant, 85; and shop 39), then the World of Ruin's Thamasa arsenal (72); ten in the bag at `wor-ancient-v1` |
| 2 | Ninja Star | a thrown star | Ranged | the World of Ruin's Thamasa arsenal (shop 72) |
| 3 | Tack Star | a thrown star | Ranged | the Colosseum (the Ninja Star's prize, against the Chaos Drgn) |
| 4 | Fire Skean | fire on every enemy | Ranged and fire | World of Balance counters (Kohlingen, shop 17; Jidoor, 20; Albrook, 25; the Phantom Train's ghost merchant, 85; and shop 44), then the World of Ruin's Maranda (80) |
| 5 | Water Edge | water on every enemy | Ranged and water | the same, less the ghost merchant |
| 6 | Bolt Edge | bolt on every enemy | Ranged and bolt | the same, less the ghost merchant |
| 7 | Shadow Edge, the smoke | Image (a double that turns physical hits aside) on the thrower; boost reaches allies | none | Jidoor (shop 20), shop 39, Maranda (80) |
| 8 | Inviz Edge, the exit | Vanish (physical hits miss) on the thrower; boost reaches allies | none | Kohlingen (shop 17), shop 39, Maranda (80) |
| divine | **Assassinate** (3 BP) | a hit of his that breaks a non-boss, or lands on a Broken one, kills it | — | join |

Interceptor is his passive (vanilla's: a physical attack on him is blocked
and countered half the time).

**The trap: throws that hobble and pin (#546).**  Built
([kit-shadow-pin.md](kit-shadow-pin.md)).  Octopath's Leghold Trap, as FF6's
Slow and Stop, keyed on Throw itself (command `$08` by a character), so it
works in the World of Balance with whatever is in the bag: every throw that
lands on a monster hobbles it (Slow); a throw at a monster already Slowed,
by anything, pins it (Stop for `OT6_PIN_TICKS` = 8 status ticks, about two
of its turns; every other Stop keeps vanilla's 18) and uses up the hobble; a
throw at a pinned monster deals its damage and nothing else; a Broken monster
is hobbled if free and never pinned; vanilla's Slow and Stop immunities
stand.  Gogo's Throw and a Mimic of a throw get the same rule, so Shadow
hobbles and Gogo's Mimic pins.  The smoke and the exit, a throw at an ally,
Umaro's Throw, Interceptor and Assassinate are untouched, and the boost keeps
buying the damage multiplier.  A Stopped monster's turn queued before the
Stop landed and not yet begun (its command list's head is the AI's turn,
command `$1f`) is consumed, as a Broken one's is (`Ot6BrokenTurn`); commands
a turn already in progress had queued are left to vanilla, held until the
Stop ends.  A mark
before the shield emblem shows the state: the font's dagger while a monster
is Slowed, a knife standing point-down while it is Stopped, from any
source; it changes with the hit's numeral and clears when the status ends
(`Ot6Pin`, `Ot6StopTicks`, `Ot6MarkStage`, `ot6_pin.asm`).
`battle_shadowpin` (Inferno's battle, party 3), `battle_shadowpin_immune`
(the Ghost Train) and `battle_shadowkit` (the skean and the tricks) play it.
The driver throws for it in event battles only (`M.shadowPolicy`,
`shadowpin_policy_selftest`).

**The skeans are Ranged (#383; pierce through v0.50).**  A Fire Skean,
Water Edge or Bolt Edge
resolves as its spell (`$51`-`$53`: `ThrowToolsOffsetTbl` maps the items
`$AB`-`$AD` there), and `Ot6SkillClassTbl` gives those spells the Ranged
class, so a thrown skean chips a Ranged-weak body by its class (Ot6ClassChip)
and an element-weak one by its element (Ot6Chip): both on a body weak to
both, as a Flame Knife chips both.  *Reason: a thrown edge is a thrown
edge (weapon-classes.md: what is thrown is Ranged), and before
this the skeans
were the one damaging throw that taught no class.*  The stars already had
their class through `Ot6WeapClassTbl` (a thrown weapon takes its item's class,
`Ot6ItemClass`: a thrown sword is Sword, a thrown ninja blade Dagger).

**The smoke and exit tricks: boost buys reach.**  The Shadow Edge (Image)
and the Inviz Edge (Vanish) deal no damage, so the multiplier bought
nothing on them.  Now each boost point covers one more ally, taken in
battle order after the thrower and wrapping (`Ot6TrickReach`,
`ot6_shadow.asm`, between the item path's target mask and ExecAttack): 0 BP
is vanilla, the thrower alone; three points cover a party of four.  An ally
the throw cannot land on is passed over for the next: one under Vanish (a
thrown item is a physical hit, and a physical hit misses a vanished body)
and, for the smoke, one already doubled.  A point beyond the allies left
finds nobody and is spent, as a Scan's boost is with one body standing.
A boosted trick takes the targeting `$0A`, since `ChooseTarget` answers
vanilla's `$02` by putting the thrower alone back in the mask.  Anyone who
Throws a trick gets the reach (Gogo's Mimic copies the action and reads the
copier's own pending, as the copied Jackpot does).  *Reason: a smoke screen
that hides the whole party is the assassin's way of covering a retreat, and
targets are what a boost on a status item can buy.*

`battle_shadowkit` (the leg's end state, `wor_colosseum`): a thrown Fire
Skean's class chip on a body keyed to it; the smoke at 0 BP covers SHADOW
alone; the exit at 1 BP SHADOW and the next ally, each vanished; the smoke
at 2 BP SHADOW and the next two allies it can land on (the vanished ally
passed over), each doubled.  Red on main and on three mutants (no reach;
no skean rows; vanilla targeting): route-wor-colosseum.md section 5.

**The driver.**  SHADOW's Fight (Dagger: his ninja blade) and the elemental
skean line (a skean whose element a revealed weakness takes) stand.  A
sweep line (a skean when two or more standing bodies show its class, pierce
then) was
measured and kept out: on the plain by Maranda the Crawler trio took a
median 3101 ticks with it and 2856 without (15 and 14 keys; route-wor-
colosseum.md section 5).  The tricks have no driver line yet (section 8
there).

---

## Sketches (join order, WoB)

- **Shadow — Assassin (Dagger in hand, Ranged thrown)**: built (#383); see "Shadow"
  below for the throwing kit and the smoke and exit tricks.  Throw ✦
  signature; divine **Assassinate** (built).  Its one gate is the
  rule's: an action of his boosted with all three points (no once-a-battle
  limit; a counterattack, Interceptor's, is no action of his and carries no
  divine).  The three points need not be the player's: a berserked or
  muddled Shadow who has been hit dumps his bank on his next Fight
  (`Ot6Retaliate`, #236), and a dump of three opens the divine (measured in
  `battle_assassinate`'s own play: SHADOW berserked in the fight, "written 3
  by Ot6Retaliate", two kills, #464).  Its effect: a hit of that action
  that breaks an enemy kills it outright on that hit -- break it and it
  dies -- and so does such a hit on
  an enemy someone else already Broke; a hit that breaks nothing is a hit.
  The break is what the divine does, not a condition on using it.  A boss
  is only Broken (owner ruling, #239).
  *Reason it is worth three points: a kill of any non-boss the party can
  break, every fourth turn.*  `battle_assassinate`.  Interceptor is a
  passive.
- **Setzer — Gambler/Merchant**: built; see "Setzer" above (#319).
- **Relm — Painter (Blunt: brushes)**: built (#538); see "Relm" below.
- **Mog — Dancer (Spear)**: the 8 Dances verbatim ✦,
  learned by fighting on each dance's terrain ✦, vanilla's rule.  No divine
  for now (owner, 2026-10-26, #478): none of his dances stands above the
  others, so Water Rondo is an ordinary dance, learned (the Serpent
  Trench's battles, [route-water-rondo.md](route-water-rondo.md)), priced,
  boosted and rolled like the other seven, and a random Dance (Muddle,
  Charm, the Colosseum) can draw it.  From #380 to #478 it was his divine,
  gated on a full boost.  `battle_waterrondo` checks it at the points where
  it used to differ: its row white and its confirm taken under three
  points, a one- or two-point start rolled on the ladder below and settled
  like any dance's, and a random Dance drawn from every known dance.

  **The stumble ladder (#473).** Off its own terrain a Dance start stumbles
  on vanilla's coin: Cmd_13 rolls `RandCarry`, and an even draw (carry
  clear) stumbles.  RNGTbl is a permutation of 0-255, so the coin is
  exactly 1/2 (128 of its 256 entries are even); on its own terrain there
  is no roll.  That is the same 1/2 coin Rage's special rides
  ([kit-gau.md](kit-gau.md) §6), so the chance-verb family's ladder carries
  over unchanged, each point roughly quartering the stumble odds and the
  third removing them:

  | BP | the roll (`Ot6DanceTerrain`) | stumble | starts |
  |---|---|---|---|
  | 0 | vanilla's `RandCarry`, untouched (no extra draw) | 1/2 | 1/2 |
  | 1 | a fresh draw below $40 stumbles | 1/4 | 3/4 |
  | 2 | a fresh draw below $10 stumbles | 1/16 | 15/16 |
  | 3 | never | 0 | 1 |

  The thresholds are `Ot6DanceStumbleOdds`.  The tier is the start's
  (`OT6_DANCETIER`), so a locked-in step that meets another dancer's
  background rolls on the same odds.  A dance that starts off its terrain
  turns the background to its own, as vanilla's does.  A stumble spends the
  boost (Ot6ActionEnd finds it pending: no regen pip) and charges no MP
  (`Ot6DanceStumble`, #313): the boost bought the odds and the roll was
  taken; the MP buys the dance's magnitude, which never began.  This is
  still one payoff: the boost buys the dance at that tier, and starting is
  part of it.  `battle_danceodds` checks the rule on every draw it meets at
  each level and the thresholds as odds over RNGTbl; `battle_dancestumble`
  the settlement; `battle_dancestep` MOG's locked-in steps on GOGO's
  background, each predicted from the tier MOG's start bought.

  **The opener (owner, 2026-11-23: "definitely have boosted dances
  guarantee the 1/16th move as a starter. that feels like a powerful
  reward").** Each dance has four steps (`DanceProp`), and vanilla's
  `RandDance` picks one a turn from one draw against `DanceRateTbl` (`$10,
  $30, $90`, C2/05CE in the retail ROM): the fourth step below `$10`, the
  third below `$30`, the second below `$90`, else the first.  Over RNGTbl
  that is exactly 16, 32, 96 and 112 draws in 256: 1/16, 1/8, 3/8, 7/16.
  The fourth is the rare step:

  | Dance | first (7/16) | second (3/8) | third (1/8) | rare (1/16) |
  |---|---|---|---|---|
  | Wind Song | Wind Slash | Sun Bath | Plasma | Cokatrice |
  | Forest Suite | Rage | Harvester | Elf Fire | Wombat |
  | Desert Aria | Sand Storm | Antlion | Wind Slash | Kitty |
  | Love Sonata | Elf Fire | Specter | Snare | Tapir |
  | Earth Blues | Land Slide | Sonic Boom | Sun Bath | Whump |
  | Water Rondo | El Nino | Plasma | Specter | Wild Bear |
  | Dusk Requium | Cave In | Snare | Elf Fire | Pois. Frog |
  | Snowman Jazz | Snowball | Surge | Snare | Ice Rabbit |

  The boost a start is bought with loads that roll for the turn the dance
  starts, and only that turn (`Ot6DanceOpener`, called where the menu's
  start picks its first step, FixPlayerAttack's cmd-$13 arm):

  | BP | the opener's row | rare | third | second | first |
  |---|---|---|---|---|---|
  | 0 | vanilla's `RandDance`, untouched | 16/256 | 32 | 96 | 112 |
  | 1 | `$40, $59, $A6` | 64/256 (1/4) | 25 | 77 | 90 |
  | 2 | `$80, $91, $C4` | 128/256 (1/2) | 17 | 51 | 60 |
  | 3 | no row: the rare step, whatever the draw | 256/256 | 0 | 0 | 0 |

  The rows are `Ot6DanceOpenerOdds`.  *Why this ladder:* it is the Chance
  family's shape (the third point removes the gamble), and the lower points
  each at least double the rare step's odds (x4, then x2, then x2) while
  leaving a real gamble for the third point to remove: a coin at 2 BP, where
  Rage's ladder (the miss quartered each point) would have made 2 BP 15 in
  16 and left the 99 MP start almost nothing to buy.  Steal's rare pick
  climbs the same way (1/8, 3/8, 3/4, then certain).  At 1 and 2 BP the
  three common steps share what is left in vanilla's own proportions
  (7 : 6 : 2), to the nearest 256th.  Every level takes the one draw
  `RandDance` takes (at 3 BP it is taken and not read), so a boosted start
  changes which step opens and leaves the battle RNG where vanilla's would.

  The opener is the step the menu queues, so it is danced only if the start
  lands: off its terrain the stumble ladder above still applies at 1 and 2
  BP (a rare opener 3/16 and 15/32 of the time there), and at 3 BP neither
  roll can miss.  The boost's multiplier covers the opener as it covers
  every step, as it did before (`Ot6BoostLevel`; `battle_danceboost`).
  Every later step is `RandDance`'s at vanilla's odds, and so is a dance
  the engine starts on its own (Muddle, the Colosseum: `RandCharAction`
  calls `RandDance` directly and never reaches the hook).  This is a boost
  reward, not a divine: Mog's divine stays open.  GOGO's Dance takes the
  same ladder from his own pending boost.  His Mimic of a Dance copies
  the action, as every Mimic does (`mimicreplace` copies the saved command
  and attack): the step that was last danced, with no roll of its own,
  whatever his boost, which buys the copy the multiplier and the stumble
  ladder as before.  So a boosted Mimic does not buy the rare step; a
  Mimic of a rare opener is the rare step again, free.  `battle_danceopener`
  predicts every start's opener from its draw at 0-3 BP for MOG and GOGO, a
  3-BP start on every dance MOG knows, the stumble, the later steps, a
  boosted Mimic of a Dance and an engine start, and reads the rows and
  their odds from the ROM.
- **Umaro — Berserker (Blunt: club, fists)**: see "Umaro" below
  (#380).

## Relm — Painter (Blunt: brushes) (#538)

Design, rulings and the owner's notes: [kit-relm.md](kit-relm.md).  Her
kit buffs the party through OT6's own systems (boost points, shields,
Break, the turn gauge), and it is a list behind her command, **Painter**
(command `$0d`, vanilla's Sketch; the owner, 2026-11-21: the command
window and the Skills list read Painter, and Sketch is the list's first
row, as Steal is TresHnt's), the shape Locke's is behind Steal:
`OpenCmdMenuTbl[$0d]` opens the Tools-shell list
(`Ot6PaintListOpen`, mode `w7e6168` = 5), the rows she has learned packed
down the left column, then the right, each with its price and its own
targeting byte; the confirm's row id rides `$3a7b` under command `$0d`, a
free byte there, and `Cmd_0d`'s head runs it (`Ot6PaintExec`), Sketch's row
falling through to vanilla.

| # | Row (list) | MP | What it does | A boost point buys | Learned |
|---|---|---|---|---|---|
| 1 | Sketch ✦ | 0 | vanilla Sketch, bug and all | what the sketched attack's boost buys | join |
| 2 | Portrait | 12 | the gift: the ally's next boosted action is charged one point less (`OT6_GIFT`); the ally's pending boost is raised by one at once, so it shows as an arrow and can be used with an empty bank | refuses the boost (R buzzes on the row; a point raised before is dropped, never charged) | recruitment (`$02E8`) |
| 3 | Tint | 10 a body | a second list of the eight elements (mode 6, ids `$f0`-`$f7`): for four of the ally's turns their weapon swings (Fight, its boosted swings, Mug, Capture, Jump) carry that element, OR'd onto the weapon's own (`Ot6TintSwing`, `$11a1`): vanilla's weakness ×2, absorb and null apply, and a weakness chips (`Ot6Chip`) | one more ally, in battle order | level 18 |
| 4 | Varnish | 14 a body | the next enemy action that would land on the ally misses, judged after CheckHit's own verdict (`Ot6VarnishGate`), every hit of that action on her | one more ally | level 24 |
| 5 | Still Life (StillLife) | 24 a body | the body's break, this one or its next, lasts a second break's length (`OT6_STILL_TICKS` = 16 more ticks, decided at the break's end, `Ot6StillHold`); a break is lengthened once: a mark laid during the hold waits for the next break | one more enemy | Owzer's mansion after Chadarnook (`$0240`) |
| 6 | Underpainting (Underpnt.) | 28 a body | the next weakness chip on the body (element or class, Tint's included) takes one more shield (`Ot6Underpaint`, beside Ramuh's Conductor) | one more enemy | level 36 |
| 7 | Gesture | 30 a body | fills the ally's gauge: their turn comes at the next tick (`$3218` = `$ffff`); the turn it gives cannot Gesture (`OT6_GESTURED`: the row greys and refuses, a Mimic's copy does nothing) | one more ally | level 42 |
| 8 | **Masterpiece** (Mstrpiece, divine, 3 BP) | 99 | every other ally standing (not Umaro) receives Portrait's gift | the divine itself: greyed and refused under three; taken back to fewer, nothing done and nothing charged | Strago's return (`$00BA`) |

- **The named body must take the row**, else nobody does and nothing is
  charged (no MP, the boost kept): a Gesture aimed at an ally whose turn is
  full or queued, a Portrait on a gifted ally, a second Varnish coat, a
  Still Life or Underpainting mark already laid.  A boost's further bodies
  walk on from it, passing over the ones that cannot take it.
- **The gift** is a mark, not a pip.  `Ot6ActionEnd`'s charge takes one
  point less from a gifted actor and spends the mark (`Ot6GiftSpend`);
  R's cap is the bank plus the gift (`Ot6BankGift`); a gift still held is
  pending again at the end of each action (`Ot6GiftRaise`).  The three-point
  cap stands, so two banked and a gift make a divine.  The engine's own
  turns (Muddle, Berserk) spend nothing of it (`Ot6UnctlGift`), Bestow hands
  only paid pips, and a refused boost keeps it.
- **Display.**  A gift is an arrow in the ally's pip cell.  The shield line
  draws Relm's paint green (text palette 6): the count while Underpainting
  waits on the body, the emblem while Still Life waits, the broken shield
  while Still Life waits on or holds the break.
- **What plays.**  A row on a monster plays Sketch's canvas, which shows that
  monster (#586).  A row on an ally plays its own effect of one to one and a
  half seconds (owner, 2026-12-06: "a 3 second pause with nothing happening
  will feel like a bug"; `ot6_paintfx.asm`, `battle_paintally`): the brush
  stroke of Sketch's animation, the ally's sprite washed in paint (Makeup
  rose, gold and sky; Tint its element's colour; Varnish white; Gesture gold;
  Masterpiece four colours on every ally at once), and the X-Potion's star,
  with the gift's arrow and glow showing as the star does.  A row that touched
  nobody is the stroke alone.
- **Whom it targets.**  A row on an ally (and Locke's Bestow) is the engine's
  action on that ally alone: no monster is counted as its target, so none
  counters it (Tritoch answers a Sketch), an ally in the Retort stance does not
  answer it, and a Mimic copies it onto the same allies (`Ot6AllyTargets`,
  `battle_allytarget`).  Sketch itself keeps vanilla's aim.
- **Tint's colour is the player's** (owner, 2026-11-15): Relm picks it from
  the second list, so it can land on a body that absorbs or nulls it, and
  vanilla's rules apply.  It is OR'd onto a weapon that has an element, so
  the paint never takes a key away.
- **GOGO** with Painter opens her list with the rows Relm has learned, as
  his Steal opens Locke's (#547, [kit-gogo.md](kit-gogo.md)).  The Fake
  Mustache's Painter → Control
  rewrite keeps vanilla Control and no list, as a gloved Locke's Capture
  does: confirmed as intended (owner, 2026-11-16: "more of a commitment to
  use").
- **The field page** (#549): Skills > Painter, the list's ninth row, lists
  the same eight in the same order, read a column at a time, with their
  prices and the locked marker on a row not learned yet, as Locke's page
  does.  The row reads BattleCmdName's record (`Ot6SkillsCmdRow`), the
  command window's own string, as Locke's TresHnt row does, so the two
  cannot drift.  It is white for whoever carries Painter and greyed while a
  worn piece turns it into Control, so the field menu offers no page
  where the battle offers no list (`ot6_painter_page.asm`,
  `menu_painterpage`, `menu_painterpage_wor`).

Battle RAM (`ot6_memory.inc`, cleared by `Ot6InitBP`, the monster masks
also per slot by `Ot6SeedShields`): `OT6_TINT`, `OT6_TINTELEM` (per
character), `OT6_GIFT`, `OT6_VARNISH`, `OT6_VARNISHING`, `OT6_GESTURED`,
`OT6_STILLMARK`, `OT6_STILLHELD`, `OT6_UNDERPAINT`, `$eefe`-`$ef14`.

Suites: `battle_relmkit` (ultros-won-v1: the list, Sketch from it,
Portrait's gift, Tint's colour), `battle_relmwor` (wor-gogo-v1: the eight
rows, Masterpiece, Varnish, Gesture and its limit, GOGO's list,
Underpainting, Still Life); `relm_policy_selftest` (the driver's policy).

The play driver (`Driver:relmLine`, `M.relmPolicy`), event battles only, in
order: Masterpiece at three banked when a body is Broken or two allies hold
two; Still Life on a Broken body with more than half its break left;
Underpainting on a body at four shields or more whose weakness is revealed;
Gesture while a body is Broken, on the strongest ally under half a gauge;
Portrait while a body is Broken, on the ally with the most banked; Tint on
the strongest ally whose weapon lacks a colour the target is weak to;
Varnish when no ally holds a coat, on the lowest max HP; else her Fight.
Each leaves 20 MP, and logs what it read (`[fight] actor=n RELM ...`).

## Umaro — Berserker (Blunt: club, fists) (#380)

Umaro takes no orders: the game refuses him a command window by name, and
each turn his chooser (`_163b`) rolls one of four arms.  His kit is those
arms, not a list of eight, and what OT6 adds is what each one breaks and
what a full boost buys.

| Arm | When the roll can pick it | Chip | What the boost buys |
|---|---|---|---|
| Fight | always | his weapon's class: Bone Club or bare fists, both Blunt | swings (`Ot6FightBoost`) |
| Charge | always | Blunt | the damage multiplier |
| Throw | with the Rage Ring | Blunt (an ally hurled as a club) | one more throw per point (`Ot6ThrowBoost`) |
| Storm | with the Blizzard Orb | ice, every enemy | the damage multiplier |
| **Storm** (divine) | a dump of all three points, relic or not | ice, every enemy | x8 |

- **Charge and Throw are Blunt** (`Ot6UmaroCharge`, `Ot6UmaroThrow`, the
  last writes before each runs ExecAttack).  Each loads the classless
  "battle" record and swings no weapon, so before #380 neither chipped
  anything (measured: class `$00` at every Charge pass,
  build/attempts/wt/v028-kits/umaro/r1_battle_umaro.out).  A body
  slammed or an ally hurled is a club's blow; Fight and Storm load their own
  class or element over it, as before.
- **The boost** is the retaliation dump (#236/#237, `Ot6UmaroRetaliate`): he
  banks a point a turn, and when he has been hurt since his last turn he
  spends the bank, up to three points, on his next action.
- **His divine: a dump of all three points is Storm.**  With three points
  pending at his chooser the roll is not made; he Storms, ice on every enemy
  at the boost's x8, with or without the Blizzard Orb.  Its one gate is the
  rule's full boost: only a dump spends three, and only being hurt makes him
  dump, so a Muddled, Charmed or Colosseum turn of his never reaches it
  without them.  *Reason: a full boost on a character the player cannot aim
  should buy the arm that needs no aim, and an ice key on a whole
  formation.*  He has no MP (mp-economy.md: Umaro 0), so the price is the
  three points alone.
- **On arrival** (Narshe, World of Ruin, v0.29, with Mog): Blunt on
  every arm but Storm, and ice on Storm, which his first full dump brings
  whatever relics he wears.  Where the route picks up the Blizzard Orb and
  the Rage Ring, and whether Blunt and ice are keys the party lacks in
  Narshe's mines and his cave, is the v0.29 route's to settle: neither relic
  is on v0.29 (the Rage Ring is in the Cave in the Veldt, the Blizzard Orb in
  the Ancient Castle; route-wor-narshe.md 6.3).

`battle_umaro` (a synthetic mechanism test: one seat of battle 67 staged as
him, as `battle_retaliate_umaro` does) checks the divine and the class.

## Gogo — Mime (no weapon of his own: Mimic's keys are the party's) (#270, #547)

Gogo joins in the Zone Eater's belly (World of Ruin, v0.34) with Mimic and
three empty rows; the Status menu fills them from the commands the party
has met (measured, `wor-gogo-v1`'s play: Fight, Magic, Item, Steal,
SwdTech, Throw, Tools, Blitz, Runic, Lore, Painter, Slot, Dance, Rage).  He
joins at the party's level less a few (L42 against TERRA and CELES's L49-50,
route-wor-gogo.md section 0, finding 4).

- **Each command opens its owner's whole kit** (#547, owner 2026-11-15:
  "we basically want to let him have access to everything cool about each
  character"; [kit-gogo.md](kit-gogo.md) is the survey and the engine
  limits).  Slot opens Setzer's table (Coin Toss, Hired Help, Jackpot);
  Tools overclock, Runic opens Celes's list (the stance, a RunicBlade at
  3 BP; a blade row for each element he can cast; Break Blade), his Throw
  assassinates and his Fire folds into Ultima at 3 BP; carrying Lore he has Strago's Scan and
  Bserk on his Magic row and studies with Scan at 3 BP; Steal, Painter,
  Blitz, SwdTech, Rage and Dance open Locke's, Relm's, Sabin's, Cyan's,
  Gau's and Mog's lists as they did.  Morph and Leap stay Terra's and Gau's
  (engine limits, kit-gogo.md section 3).
- **Mimic is free** (mp-economy.md; the guidelines): the copy keeps the
  copied action's price at 0 and its boost buys what the copied action's
  boost buys (`Ot6MimicFold`, `battle_mimic`); a boost the copy cannot
  use (a SwdTech, Filch, Bestow, a reel result, a Steal with nothing to
  take, an Item or spell that moves no number) is kept, not spent
  (`Ot6KeepBoost`, `battle_mimicboost`, #461, #463).
  So Gogo's best turn is the
  party's best turn again, at no MP: a keyed boosted strike that broke a
  shield, a lore, a tier spell.
- **The arc's three rows: Lore, Tools, Item.**  Gogo's own stats are a
  caster's (vigor 20, magic power 33 at L42), so the rows are the commands
  that do not scale with his arm: Tools (Edgar's devices, by the bag's
  tools), Lore (Strago's, at Gogo's magic), and Item, which makes him a
  medic between his copies.  Fight is left off: his weapons (daggers and
  rods) and his vigor make a weak swing that the Mimic of a strong one
  outdoes.
- **His keys** are the party's, through Mimic: the arc gives him no weapon
  (he has no Fight row to swing one), so his own turn keys nothing a copy
  does not.

The driver (`Driver:mimicLine`, `lib/ot6.lua`): at his window Gogo mimics
when the party's last action (SaveForMimic's `$3F20`-`$3F23`) is a command
Mimic copies (`M.MIMIC_COPY`: Fight, Magic, SwdTech, Throw, Tools, Blitz,
Lore, X-Magic), aimed at a monster still standing, not a heal, and not an
element a standing target drinks or nulls; else his Tools take Edgar's line,
else the bag.  Mimic opens no list; the target select that follows its
confirm is latched on his own seat and is confirmed as it stands.
`battle_mimicdriver` checks it against the engine from the `wor_opera`
leg's snapshot at the Opera House's catwalk switch (`wor_opera_switch`:
the Dirt Dragon's fight; mimicreplace runs for his seat, the copy is free,
the pips pending are the plan's) with `MIMIC_OFF` as the control.
`battle_gogokits` plays his kits.

## Curated kits (the Ochette/Hikari pair)

Both learn an open-ended collection and equip a curated subset, so the
player prunes the kit all game. Same model, different collection verbs:

- **Gau — Beast Tamer (Blunt, bare-handed or raging)**: `kit-gau.md`.
- **Strago — Scholar (Blunt: rod)**: Lores by observation ✦
  (Cyrus/Hikari). Aqua Rake free ✦; **Analyze** cheap and early ✦
  (full weakness reveal, the party's scouting tool). Learns every lore
  he sees cast, **equips 5**: his lores are one verb inside an 8-row
  kit that also carries Analyze and Aqua Rake, so his curation slice is
  smaller than Gau's kit-length list. Machinery: `OT6_LORELOAD`, the
  third loadout configurator (ot6_lore.asm / ot6_lore_page.asm).
  - **Aqua Rake is the free row** (built, #381): once learned it is in his
    battle Lore list every battle, outside the five, and never a slot's
    lore (`Ot6LoreSlottable`: AUTO's window, the page's L/R cycle and a
    stored slot pass over it).  Its price is the lore's own 22 MP
    (mp-economy.md: free at join, priced like any lore).
  - **Analyze is the Scan spell** (built, #381, `ot6_analyze.asm`).  Magic
    names hold six letters, so the game prints "Scan", FF's own name for
    it.  Strago always knows it: the stone-grant hooks
    (`Ot6EsperSpellKnown`, `Ot6UnionEspers`, `Ot6FieldSpellKnown`) grant
    it to him whatever he wears, so his Magic row is there from the day he
    joins.  A character's Scan puts every weak element and weak class of
    its target's species on the HUD and in the save's codex, as chips
    would, without chipping; vanilla's text still runs, and a body vanilla
    will not scan stays unread.  The boost buys breadth: a point or more
    reads every enemy on the field (one payoff).  3 MP, on the boost
    ladder every spell pays (8 at one point).  CELES
    learns Scan at 18 (her natural table above), and it does the same for
    her.  It is a Magic-row spell, so the Fanatics' Tower keeps it (#420
    removes the kit rows, not Magic).  `battle_analyze`, `battle_lore`
    and `menu_lorepage` check the two.
  - **Study, his full boost** (built, #432, owner 2026-10-13): his Scan
    with all three points pending reads every enemy and learns every lore
    any monster on the field could cast, without being hit by it.  Each
    present body's row of `Ot6StudyTbl` (the lores its AI script names,
    main or counter section; `tools/check_study_table.py` builds it and
    checks it against the scripts at build time) goes into $3A84, vanilla's
    "lores learned this battle", less what he knows, and the victory
    teaches them.  The full boost is the only gate; under it Scan is Scan.
    99 MP, the shared ceiling (`Ot6MagicPrice`).  An engine pick spends no
    boost, so it never studies; a Gogo's copy studies when he carries Lore (#547),
    else it is a plain Scan.  It rides the
    Magic row, so it works in the Fanatics' Tower, where no species casts a
    lore.  *Placement: the Lore window's 24 records are one per lore id, so
    it takes no extra row; Analyze is his row and Study its top rung, the
    shape Cleave has on the SwdTech window.*  `battle_study`.
    The driver (#388): `opts.strago.study` plans it at three banked points
    on a body that can teach a lore he lacks, aimed past any body in
    Reflect; `studyHold` keeps his points unspent while that body stands,
    for a teacher the party would otherwise kill first (Hidon, GrandTrain's
    only one: wor-coverage.md section 13).
  - **Bserk, by watching** (`ot6_blue.asm`, owner 2026-10-27: Berserk
    "available in a few ways", blue magic and a caster whose spell list
    was thin among them).  The first battle in which a monster inflicts
    Berserk while he is present and able (vanilla's lore test) teaches him
    Bserk at the victory, if he is standing then, and he keeps it: a
    Magic-row spell in his own learned-spell table, the first in it (before
    it his Magic row held only his stone's spells).  An ally's Bserk, a Rage
    and a lore (Rippler, Pep Up) teach nothing.  A monster RELM Controls is
    still the attacker, so its Bserk teaches him, as Control teaches lores
    in vanilla (read from `Ot6BlueWatch`'s attacker test, not played).  The World of
    Balance's Insecares on Esper Mountain teach it, and so does the L.50
    Magic's counter in the Fanatics' Tower, where his Lore row is gone and
    his Magic row is not.  It is a spell rather than a lore because the
    lore id space is full (24 records and 24 learned bits), and it sits
    outside the five, as Analyze does.  Study does not teach it (Study
    learns lores).  The sources and the reasons: magicite.md "Berserk".
    `battle_bserk`.

- **Relm — Painter (Blunt: brush)**: Sketch ✦ signature (bug
  preserved ✦: it corrupts a save now and then, and that is canon —
  the full owner ruling is in `vanilla-destructive-bugs.md`).  Built
  (#538, v0.47): the party's supporter, a list behind her Painter command
  (Sketch its first row) of
  Portrait, Tint, Varnish, Still Life, Underpainting, Gesture and the divine
  Masterpiece, learned by story beats and level.
  [kit-relm.md](kit-relm.md) is the canonical Relm document.

## The World of Ruin: Espers and the magic-only tower (#384)

The World of Ruin adds no new lists to these kits; its twelve Espers are
the breadth layer.  Their spell lists, stat packages and the milestone
that grants each are in [magicite.md](magicite.md) ("World of Ruin
Espers", "When each stone arrives"): Palidor and Fenrir at v0.27, Terrato,
Tritoch at v0.29, Starlet with Golem and ZoneSeek
at v0.30, Phoenix and Ragnarok at v0.32, Bahamut at v0.34, Odin/Raiden and Alexandr at
v0.35, Crusader at v0.38.

One stop bears on every kit: the Fanatics' Tower (v0.30) is magic-only.
`battle_main.asm` @5354 turns Fight into Magic and removes every command
but Magic, Item and Mimic, so Blitz, SwdTech, Tools, Slot, Lore, Rage,
Painter, Dance, Steal, Runic and Throw, and any divine that lives on one of
those rows, are off for its randoms, MagiMaster and the Holy Dragon.  A kit verb planned for those fights needs either a
Magic-row form or an explicit exception in that rewrite.
