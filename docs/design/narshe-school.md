# Narshe school — teaching what OT6 changes

The Narshe Beginner's House rewritten to explain OT6's new rules, in
plain words, instead of vanilla trivia. **Scope:** this change touches
the school's tutorial rooms only, and no story scenes or dialog
elsewhere.

Diff discipline: where an advisor's vanilla lesson is still true in OT6,
the vanilla text is kept byte for byte. Twelve dialog ids differ from
vanilla (ten advisors rewritten, $0274's Esper pages, which were vanilla
and are false in OT6, and $026F's Runic and Morph pages); everything else
in the school is untouched.

> **The v0.55 release audit (owner, 2026-11-30).** The school says
> "enemy", never "monster" (shorter, and the word the guide and booklet
> use), $025D's vanilla first page included. $0267, the basic shields
> advisor, keeps its three shield and break pages; the yellow ! and the
> slow and stop marks move to an advisor of their own, $0266 (the middle
> room's pincer warning, "Damage is more severe when caught in a pincer
> attack! Use care when running!", the least needed lesson in the room
> where shields are taught). $0264 loses its page about bare fists,
> Pummel and the AutoCrossbow (four pages). $026F's Runic line is the
> owner's: "Late in the story, Runic with 3 points throws the spell
> back.", on a page of its own, since it does not fit under the Runic
> heading with the first sentence.

> **The first-time-player rewrite (v0.55, #574; owner, 2026-11-30).** The
> reader is playing for the first time and has never seen an earlier OT6;
> a difference from FF6 is said as "Unlike in FF6, ..."; whoever acts is
> the subject of the sentence; extra information is a cost. So: the door
> advisor ($0257), whom every visitor must speak to, gives the basics in
> four short boxes (a weakness hit removes a shield; a broken monster
> cannot act and takes double damage; Boost Points, R and L) where he
> said "what OT6 changes" and "Also new:"; the random-battle and level-up
> facts moved to the hall advisor $0271; $0264 went from seven pages to
> five (the item menu names every weapon's type, so the pages on what
> counts as each type are cut to "Bare fists are
> Blunt" and the skills line) and its codex page says "for every monster
> of that kind"; $0267 gained the yellow ! and the slow and stop marks,
> which no advisor explained; $026F's Runic page states the send-back's
> condition ("Later in the story"); $0276 went from seven pages to four
> (Shadow's and Setzer's pages are cut: the guide and the booklet have
> them; Locke's Filch, which a first-hour player holds, is added); $0274's
> OT6 pages carry the owner's Esper sentence. Sections below written
> before this rewrite quote the text of their day.

> Weapon classes: v0.51 replaced the four classes this document was
> written under (slash, pierce, bludgeon, special ¤) with six: Sword,
> Spear, Dagger, Katana, Ranged, Blunt
> ([weapon-classes.md](weapon-classes.md)). $0264 teaches the six
> ("The six weapon types", below). Quoted logs and dated measurements
> keep the words they were recorded in: slash is now Sword or Katana,
> pierce Spear, Dagger or Ranged, bludgeon Ranged or Blunt, special
> Ranged or Blunt.

## The vanilla school (inventory, from source)

Four maps. Doors and NPCs from `ff6/src/field/trigger/short_entrance.dat`
(map offsets in `include/field/short_entrance.inc`),
`ff6/src/event/npc_prop.asm` (`NPCProp::_104` … `_107`), scripts in
`ff6/src/event/event_main.asm` (`_cc339c` … `_cc36b9`), chests in
`ff6/src/field/trigger/treasure_prop.dat`.

- **Map 104 — front hall.** Entered from Narshe town at {33,54} (WoB
  map 20; WoR map 32 via the `_cc3940` trigger — same doorway). Three
  doors on the north wall: x=93 → map 105, x=99 → map 106, x=108 →
  map 107. NPCs: greeter (`_cc339c`, dlg $0257 WoB / $0258 WoR),
  recovery-spring lecturer ($0259) + the spring itself (`_cc33ae`),
  "go get experience" ($0271), Wait-mode advisor ($0261), and the
  magicite ghost ($0273/$0274, appears once you carry magicite). The
  WoR door-opener outside (`_cc33b8`, NPCProp::_20) reuses dlg $0257.
- **Map 105 — left room** (vanilla: statuses & esoterica). Ten
  advisors: $0269/$026A statuses, $026B undead-vs-cure, $026C Life 3 /
  Regen, $026D 3-way attack, $026E Rflect fades, $026F
  Runic/Morph/Dance/Rage, $0270 Image, $0272 near-fatal skills, $0275
  SwdTech names, $0276 Rflect bounce trick. Chest: Tonic.
- **Map 106 — middle room** (vanilla: battle basics). Eight advisors:
  $0262 run (hold L+R), $0263 ATB meter / pass turn, $0264 L/R
  multi-target, $0265 Row/Defense, $0266 pincer, $0267 damage
  numerals, $0268 back row, $0277–$027D status-color demo. Chest:
  Sleeping Bag.
- **Map 107 — right room** (vanilla: items & the world). Save point
  (+$025A/$06D4), $025B pots, $025C curative items, $025D
  monsters-in-chests, $025E/$06D2 relics, $025F buttons, $0260
  equip-shop arrows, chocobo advisor (`_ccd2ee`, shared $03A5/$03A6).
  Chests: a **monster-in-a-box** at {54,28} (event battle group 0 =
  formation 0, one Lobo: its record's present mask is `$01`) and a
  Tincture.

Dialog id = index into `ff6/src/text/dlg1_en.json` ($0257 = entry 599).

## Lesson-to-advisor mapping

The owner's guideline ([guidelines.md](../guidelines.md), "Teach OT6
plainly, out of character"): the school explains what is new relative to
vanilla FF6, in plain words, out of character where that helps ("OT6
..."), with no mystery; each key OT6 mechanic a World of Balance player
meets is explained once and only once. Every advisor says what the rule
is, what the screen shows and which button to press, in the words the
game's own screens use (the shield and '?' cells under each monster, the
dots after each name, the R and L Buttons, the Magic list, and the six
weapon types by the names the item menu's type column shows: Sword,
Spear, Dagger, Katana, Ranged, Blunt). The 2026-09-28 rewrite (#289)
replaced the first version's lore voice ("Strike NOW!", "Greed loses",
the deserter's riddle about the Empire's plates), which players could
not follow.

| Key mechanic (WoB) | Advisor | Room |
|---|---|---|
| The basics: a weakness hit removes a shield; broken (cannot act, double damage); Boost Points, R and L | $0257 greeter | outside the door, and the hall |
| Level-ups restore HP/MP; half as many random battles, double Exp./GP | $0271 | hall |
| Shields, half damage while shielded, breaking (can't act, ×2 damage on the hits after the breaking one), recovery | $0267 | middle (106) |
| The yellow ! (a boss's announced move, cancelled by a break); the slow and stop marks | $0266 | middle (106) |
| Weaknesses: '?' cells, the codex (remembered for every enemy of that kind), elements and weapon types, the weapon icons, the element icons on spells and weapons, the six types by name | $0264 | middle (106) |
| Boost Points: 1 at the start, +1 a turn (shown at the next turn), cap 5; R adds (up to 3; arrows until the action starts), L takes back; no point on a boosted turn | $026D | left (105) |
| What a boost buys: Fight's extra hits (free; twice as many with two weapons); ×2/×4/×8 damage on other skills, Dance included; MP ×2.5 a point, capped at 99 and never below the unboosted price; a status spell's reach, one more target a point at its MP again | $0270 | left (105) |
| Stronger spells: Fire → Fire 2 → Fire 3 and the other families, at the cast spell's MP; the Magic list previews | $026E | left (105) |
| Skills that differ from FF6: MP on Blitz/Tools/SwdTech/Steal/Dance/Rage; Locke's TresHnt list and Filch; Steal/Slot/Rage odds (Steal certain at 3); SwdTech's three rows | $0276 | left (105), far corner |
| Runic earns a Boost Point; its 3-point send-back comes later in the story | $026F page 1 | left (105) |
| Espers: spells only while equipped; equipping changes no stat by itself; bonuses earned by winning battles with it equipped and kept for good; where to see them (the Esper's page under Skills) | $0274 pages 4-6 | hall (the magicite ghost) |
| A practice fight | $025D page 2 | right (107), beside the monster chest |

Not taught here (each is shown where it is used, or is a detail of one
character's menu): Locke's Bestow (named in his TresHnt list), Shadow's
slowing throws and break kill, Setzer's list (the guide and the booklet
have them), the boosted Runic stance, the True Knight cover's Boost Point, the Rage,
Lore and SwdTech loadout pages in the field menu, and allies the game
steers spending their points when hurt. Sabin's Blitz list is taught at
the Vargas fight, where the player first uses it (battle dialog $54-$56 and
$D4-$D8: choose Blitz, pick from the list, press A), and only there: $0276
used to repeat it (#301).

The player enters at the bottom-right; the door advisor speaks $0257
and unlocks the door, and the hall greeter repeats it. There is no forced
order (vanilla had none). The replaced advisors carried the most
expendable vanilla lessons: $0267 (numeral colors), $0264 (L/R
multi-target, now misleading, since R/L in battle menus boosts), $026D
(3-way attack trivia), $0270 (Image), $026E (Rflect fade), $0276
(Rflect bounce). $0274's "Learning Magic" pages were vanilla and are
false in OT6 (learn rates are all 0; `ot6_progression.asm`, M5), so they
are replaced; its first three pages (equipping and summoning an Esper)
are still true and kept byte for byte. The $025D advisor stands beside
the live monster chest (event battle group 0: one Lobo), so his
second page points at a fight the player can take immediately.

## The copy (final)

Conventions are vanilla's: ```` `` '' ```` for quoted terms, `_` = …,
`{n}` hard line break, `{page}` next box (shown below as *(next box)*);
the renderer word-wraps automatically (see constraints below). No page
runs past four lines, measured in game (`tools/tests/school.lua`, below;
`tools/six_classes/dlg_fit.py` gives the same count without an emulator).

**$0257 — greeter (spoken by the door advisor outside in both worlds, and by the hall greeter in the World of Balance): the basics in four short boxes:**

> This is a classroom for beginners. Here are the basics. Our advisors inside explain the rest.
>
> *(next box)*
>
> Hit an enemy with something it is weak to and it loses a shield.
>
> *(next box)*
>
> With no shields left it breaks: it can't act for a while, and it takes double damage.
>
> *(next box)*
>
> The dots after a name are Boost Points. Press R on a command to spend one and make it stronger. L undoes it.

**$0271 — random battles and level-ups (hall; vanilla's line was "go get some experience"):**

> Unlike in FF6, random battles come half as often and give double Exp. and GP. A level-up restores all your HP and MP.

**$0267 — shields and breaking (middle room):**

> Under each enemy is a shield icon with a number: its shields. While it has shields, it takes half damage.
>
> *(next box)*
>
> Hit its weakness and it loses a shield. At zero it breaks: it can't act for a while, and your next hits do double damage.
>
> *(next box)*
>
> A broken enemy's shield icon is drawn cracked. When it recovers, its shields come back.

**$0266 — the yellow ! and the slow and stop marks (middle room, the advisor at (60,28); vanilla's line was the pincer warning):**

> A yellow ! before a boss's shield means it has announced its big move. Break the boss in time and you cancel the move.
>
> *(next box)*
>
> A small dagger before an enemy's shield means it is slowed. A blade pointing down means it is stopped.

**$0264 — weaknesses: the ? marks, the codex, elements and weapon types (middle room):**

> The ? marks next to the shield are weaknesses you haven't found yet. A weakness is an element or a weapon type.
>
> *(next box)*
>
> Hit a weakness and its ? turns into an icon. The game remembers it for every enemy of that kind.
>
> *(next box)*
>
> The six weapon types are Sword, Spear, Dagger, Curved, Ranged and Blunt.
>
> *(next box)*
>
> A weapon's icon shows its type. Fight uses your weapon's type.
>
> *(next box)*
>
> The Magic list shows a spell's element as an icon. If a weapon has an element, its icon follows the name.

**$026D — Boost Points and the R/L Buttons (left room):**

> The dots after each name in battle are Boost Points.
>
> *(next box)*
>
> A character starts each battle with 1 and gains 1 after each turn, up to 5.
>
> *(next box)*
>
> While you choose a command, press the R Button to put a point on it: up to 3, if you have them. Arrows show how many.
>
> *(next box)*
>
> Press the L Button to take one back. You spend the points when the action happens. A boosted turn gains no point.

**$0270 — what a boost buys: Fight, damage skills, the MP price, status spells (left room):**

> Boost Fight and you hit once more for each point, at no cost in MP.
>
> *(next box)*
>
> Boost a Blitz, Tool, Dance, Lore, Esper, or a damage spell with no stronger form: 2x damage for 1 point, 4x for 2, 8x for 3.
>
> *(next box)*
>
> You pay more MP for those: 2.5x for each point, never over 99.
>
> *(next box)*
>
> Boost a status spell such as Sleep, Mute or Safe and you cast it on one more target per point, for its MP each time.

**$026E — stronger spells from a boost (left room):**

> Boost Fire, Ice, Bolt, Poison, Cure, Life, Slow or Haste and you cast a stronger spell instead.
>
> *(next box)*
>
> With 1 point, Fire becomes Fire 2. With 2 points, Fire 3. A 3rd point adds nothing.
>
> *(next box)*
>
> You pay the MP of the spell you cast. The Magic list shows its name and cost as you press the R Button.

**$026F — Runic, Morph, Dance and Rage (left room; the third page is vanilla's):**

> ``Runic'' / Turns the next spell into MP and a Boost Point.
>
> *(next box)*
>
> Late in the story, Runic with 3 points throws the spell back.
>
> *(next box)*
>
> ``Morph'' / Raises Attack and Magic. Each Boost Point adds time; with 3 it lasts the battle.
>
> *(next box)*
>
> ``Dance'' and ``Rage'' / Once selected, will continue until the battle is over.

**$0276 — skills that differ from FF6 (left room, far corner):**

> Unlike in FF6, Blitz, Tools, SwdTech, Steal, Dance and Rage cost MP. A skill you can't pay for is greyed out.
>
> *(next box)*
>
> Locke's TresHnt command opens a list. Filch takes a shield from any enemy and gives Locke a Boost Point.
>
> *(next box)*
>
> Boost Steal, Slot or Rage and you improve the odds, not the damage. With 3 points Steal always works.
>
> *(next box)*
>
> Unlike in FF6, Cyan's SwdTech has no gauge to wait for. It lists three skills, for 1, 2 and 3 Boost Points.

**$025D — the practice fight (right room, beside the monster chest):**

> Ha! / Sometimes enemies lurk inside of treasure chests!
>
> *(next box)*
>
> The chest beside me has an enemy in it. Open it to practice what you learned here.

**$0274 — Espers (the magicite ghost in the hall; first three pages vanilla):**

> To use an Esper it must be equipped. Choose ``Skills'' from the menu, then select ``Espers.''
>
> *(next box)*
>
> During battle, select Magic, and press up on the Control Pad. Press the A Button to use the Esper.
>
> *(next box)*
>
> Remember, an Esper can only be used once per battle.
>
> *(next box)*
>
> Unlike in FF6, nobody learns an Esper's spells. You can cast them only while the Esper is equipped.
>
> *(next box)*
>
> Equipping an Esper doesn't change your stats by itself. You earn its bonuses by winning battles with it equipped.
>
> *(next box)*
>
> Once earned, a bonus stays with that character for good. Under Skills, an Esper's page shows them.

Every claim was checked against the code (2026-09-28):

- Shields and breaking: the shield cell under each monster draws the
  count beside a white shield emblem (any count 1-99: the battle font's
  numeral up to 9, two small numerals from 10; #292, #397) and a cracked shield (grey
  body, red rim, its right half dropped a row: `gen_shield_glyphs.py`'s
  tile 100) while broken (`ot6_hud.asm`, the BG3 cells under each sprite;
  the monster itself keeps its colours, #543). Every
  damaging hit on a shielded, unbroken monster is ×0.5, on or off
  weakness (`Ot6ShieldedDmg`, `Ot6ShieldedMulW = $0008`); a hit on a
  weakness chips 1 (`Ot6Chip`, `Ot6ClassChip`; a hit matching both an
  element and a class chips 2); at 0 the broken timer (`OT6_BREAK_TICKS`
  = $10, about 36 s of battle time) stops new actions (`Ot6Gate`) and
  doubles damage (`Ot6BrokenDmg`) on every hit after the breaking one:
  the hit that empties the last shield is judged shielded (`OT6_HITBRK`,
  #542); recovery refills the shields.
- Boost Points (#540): the point a character earns after an action is
  shown when that character's next turn comes, and the points put on a
  command show as arrows until the action starts.
- Weaknesses: '?' until chipped, then the element or class icon; the
  reveal is written to the save's codex at once and pre-revealed in later
  battles (`ot6_codex.asm`, `ot6_break.asm`). Element icons on
  spells and weapons, in battle and in the menus: `ot6_elemicon.asm`
  (`battle_elemicons`, `menu_elemicons`). Weapon types: `Ot6WeapClassTbl`
  ([weapon-classes.md](weapon-classes.md)); the six-type pages are
  checked line by line in "The six weapon types", below.
- Boost Points: open at 1 (`Ot6InitBP`), +1 at the end of an unboosted
  action, cap 5, the pending points subtracted and no +1 on a boosted
  one (`Ot6ActionEnd`); R raises the pending boost to at most 3 and never
  past the bank, L lowers it (`ot6_hud.asm`, the boost input handler).
- What a boost buys: Fight/Capture swings (`Ot6FightBoost`); ×2/×4/×8
  on every other damage verb outside the gate list (`Ot6BoostDmg`); the
  MP price `max(base, min(99, round(base × 2.5^boost)))` on exactly
  those (`Ot6BoostPriceFor`, [mp-economy.md](mp-economy.md)): capped at
  99, and a spell already dearer than 99 (Phoenix, 110) keeps its price.
  Dance is in $0270's list because a boosted Dance multiplies every step
  of that dance (#294, `Ot6DanceStartGate`).  Fight's swings: two a point,
  alternating hands, so one weapon lands one more hit and a Genji Glove
  pair two.  A single-target status spell's boost buys reach, each point
  at the spell's MP again (#469, [boost-rewards.md](boost-rewards.md)).
- Stronger spells: `Ot6FoldTbl` (Fire, Ice, Bolt, Poison, Cure, Life,
  Slow, Haste), `Ot6FoldSteps` clamps a boost of 3 to two tiers, the
  cast tier's own MP (`Ot6QueueFold` → `Ot6SpellMP`), and the Magic
  list's live names and prices (`Ot6PreviewList_ext`, `Ot6FoldPrices`).
- Skills: prices and greys ([mp-economy.md](mp-economy.md),
  `Ot6KitConfirmMP`); SwdTech's three
  rows at 1/2/3 BP over Cyan's top three techs (`ot6_bushido.asm`);
  Steal/Slot/Rage odds (`ot6_steal.asm`, `ot6_slot.asm`, `ot6_rage.asm`);
  Shadow's break kill (`ot6_divine.asm`, death-immune targets only
  broken).
- Outside battle: `Ot6LevelUpHeal`; `Ot6DangerMulW = $0008` (half the
  encounter rate) and `Ot6RewardMulW = $0020` (double Exp. and GP, random
  battles only).
- Espers (rewritten for v0.44's ladder, 2026-11-14): learn rates 0 and the
  while-worn spell grant (`Ot6EsperSpellKnown`; the summon is vanilla's,
  pages 1-3); a won battle pays its Magic Points to each living seated
  member's counter for the stone worn (`ot6_esper.asm`, plan A of
  [esper-rework.md](esper-rework.md)); the rungs at 10 / 30 / 75 / 200 /
  500 (`OT6_RUNG1`..`OT6_RUNG5`) hold stat points and relic-style or new
  effects, folded into every equip recalculation whatever is worn
  (`Ot6EsperFold`); the victory screen's "Got N Magic Point(s)" and
  "reached rank" messages (`Ot6EsperMsg`) and the Skills > Espers page's
  rank, points and rungs, with a line on what the highlighted rung does
  (`DrawEsperDetailMenu`, `Ot6RungDescText`). The old pages said Espers
  change stats while worn (`Ot6EsperStatTbl`, retired by the ladder).

## The six weapon types (v0.51, #566)

(v0.55, #574: of the four pages this section describes, two remain: the
names of the six, and "Bare fists are Blunt" with the skills line. The
rest is here as the record of what was checked.)

$0264's third page said "swords and claws slash, spears and knives pierce,
rods bludgeon": three of the four classes, and false once the six replaced
them. Four pages replace it; the advisor's other three pages are unchanged,
so the dialog runs seven pages where it ran four.

What the pages have to carry is the part a player cannot read off a weapon:
the item menu shows every weapon's icon and type word, so the names of the
six and the rule "Fight uses your weapon's type" are one page; the two
classes that are not a kind of blade (Ranged, Blunt) get a page saying what
counts; the places a guess goes wrong (claws are not Blunt, ninja blades
are not Katana, Gau's bare hand is not Blunt, a curved sword is not Sword)
get a page; and one page
says a skill can have a type whatever is held.

Each claim against `ff6/src/battle/ot6_class.asm`:

- Blunt: rods `$34`-`$3C`, brushes `$3D`-`$40`, the knuckles (MetalKnuckle
  `$53`, Kaiser `$55`, Fire Knuckle `$57`), the empty hand `$FF`; also the
  Flail, the Morning Star and the Bone Club, which the page does not name.
- Ranged: the AutoCrossbow's bolts `$AA`, the stars `$41`-`$43`, cards and
  dice `$4D`-`$52` (the Fixed Dice chip nothing), and the darts and
  boomerangs, which the page covers with "anything shot or thrown".
- Claws: Mithril Claw `$54`, Poison Claw `$56`, Dragon Claw `$58`, Tiger
  Fangs `$59` are Dagger (owner, 2026-11-24). Ninja blades `$25`-`$2A` are
  Dagger. Gau's bare hand, and either hand while he rages, is
  `OT6_CLS_FANG`, Dagger. The curved swords, RegalCutlass `$0B` (the one
  the page names: South Figaro's shop sells it), Flame Sabre `$0D`,
  Falchion `$15`, Soul Sabre `$16` and Scimitar `$19`, are Katana.
- Skills: Pummel `$5D` Blunt (`Ot6SkillClassTbl`), the AutoCrossbow Ranged
  (its item row), Trickshot Dagger (`OT6_CLS_THIEF`). SwdTech is not the
  example: five of Cyan's eight are Katana, Retort and Empowerer have no
  type and Quadra Slice is wind.

Fit, by `python3 tools/six_classes/dlg_fit.py 0264` (the field's own wrap:
the pen starts at 4, a word that would reach 224 starts a new line; every
other school page it measures comes to four lines or fewer, as school.lua
counts in game):

| page | lines | widest line, pixels |
|---|---|---|
| The six weapon types are ... | 4 | 214 |
| Blunt is rods, brushes ... | 4 | 223 |
| Claws and ninja blades are Dagger ... | 4 | 224 |
| Some skills carry their own type ... | 4 | 196 |

(A width counts the line's trailing space; vanilla-era pages here reach
228.)

Not measured in game: no emulator was used for this change. The lead's replay
should capture `school_0264_p3` through `school_0264_p6` (school.lua
screenshots every page it waits on) and one battle message of each type the
practice fight can show ("Weak against daggers", and "Weak against fire").

**The practice chest.** Its one Lobo has 27 HP and three shields, and takes
Spear, Dagger and fire (opening.md). TERRA's and LOCKE's daggers and her
Fire all turn a '?', which is the lesson the advisor points at; the Lobo
dies before its third shield goes, so the chest does not show a break.
opening.md proposes one shield.

**The battle's words.** The messages read "Weak against straight swords", "daggers",
"spears", "katanas", "blunt" and "ranged" (`attack_msg_en.json` `$45`-`$48`,
`$4A`, `$4B`). The school uses the type names as the item menu shows them;
opening.md proposes "blunt attacks" and "ranged attacks" for the two that
read as cut short.

**school.lua.** `tools/tests/school.lua` pins $0264's bytes and its page
count; both are out of date until `python3 tools/tests/school_bytes.py`
regenerates the block (the dialog is seven pages, was four). Its walk is
unchanged: the same advisor, three more key presses.

## Kept vanilla (lesson still true)

$0258 WoR greeter, $0259 spring, $025A/$06D4 save point, $025B pots,
$025C curatives, $025E/$06D2 relics ($06D2 is shared with a WoR scene,
so it is out of scope anyway), $025F buttons, $0260 equip arrows, $0261 Wait
mode, $0262 run, $0263 ATB/pass, $0265 Row/Defense,
$0268 back row, $0269/$026A statuses, $026B undead, $026C Life 3/Regen,
$0272 near-fatal, $0273 the Esper prompt, $0274's
first three pages, $0275 SwdTech names (this line never mentioned the
charge gauge), $0277–$027D color demo, $03A5/$03A6
chocobo (shared with stables).

## $026F names the Boost Point

Runic absorbs the next spell for MP **and** +1 BP (Ot6RunicBP,
ff6/src/battle/ot6.asm, hooked into vanilla's RunicEffect), so $026F
(Runic/Morph/Dance/Rage) says so, and since v0.27 the two pages say what
a full 3-BP boost does to them (RunicBlade and Trance, kits.md
"Divines"; since v0.29 Morph takes any boost and each point buys time,
#427); the Dance/Rage page is untouched:

> ``Runic''
> Turns magic attacks into MP and a Boost Point. At 3 points, sends them
> back.
>
> ``Morph''
> Raises Attack and Magic. Each Boost Point adds time; with 3 it lasts
> the battle.

"Boost Point" is the term $026D teaches, so these lines reuse vocabulary
the player has already seen instead of introducing a new one.  Each page
is held to four lines by school.lua's page count.

## Text-machine constraints (measured)

- **Source of truth:** `ff6/src/text/dlg1_en.json` (3084 entries,
  entry index = dialog id). `make text_en` runs `fix_dlg.py split` →
  `encode_text.py` (romtools) on both halves → `fix_dlg.py combine`;
  `romtools.encode_text` regenerates `include/text/dlg1_en.inc` /
  `dlg2_en.inc` offset includes itself (the same path already verified
  for `attack_msg`). Identical strings dedup automatically.
- **Encoding:** char tables `dialog_en` + `dialog_escape` + `dte`.
  DTE pairs compress ~1.6:1; the encoder greedy-longest-matches. The
  ROM's DTE table (`dte_tbl_en.dat`) already agrees with the codec's
  `dte.json`. Do **not** run `make dte`: it re-derives the table from
  the corpus and would churn every string.
- **Wrapping:** the field renderer word-wraps automatically. x starts
  at 4, and a word that would reach x=$e0 (224) wraps
  (`src/field/text.asm` InitDlgText `lda #$e0 / sta $c8`,
  UpdateDlgTextOneLine `cmp $c8`). ~220px/line, proportional font
  (FontWidth, `src/gfx/font_gfx.asm`: lowercase mostly 7-8px, space
  5px). A page shows 4 lines; a 5th line auto-pauses for a keypress
  mid-page (vanilla's own long entries do this), but all-new pages
  here are written to wrap ≤4 lines. `{n}` only for structure.
  `tools/tests/school.lua` checks this in game: the number of pages the
  window waits on must equal the text's `{page}` count + 1, so a page
  that ran to a 5th line (one more wait) fails it.
- **Capacity:** dialog block = `fixed_block $01f100` (127,232 B) at
  cd/0000 (`src/text/text_main.asm:96`). The *checked-in* .dat files
  total 126,907 B, but they are ripped Square-original bytes; the
  repo encoder re-encodes the same text to ~118.5 KB, because Square's
  tool was not greedy. The first json edit rebuilds both banks, so ROM
  dialog bytes churn wholesale. That is harmless, since everything
  reaches dialog data through DlgPtrs, cc/e602. Built after the
  plain-words rewrite (#289): 65,540 + 54,043 = 119,583 B, slack 7,649;
  with the six weapon types (#566): 65,558 + 55,159 = 120,717 B, slack
  6,515;
  the bank split lands at id 1684 (`Dlg1::ARRAY_LENGTH` → DlgBankInc).
- **Element glyphs in dialog:** the dialog charset maps $76–$7E to
  {fire}-style escapes, but no vanilla string uses them and the M2
  icons live in battle-font cells $eb–$ef/$fb–$fd only. Unverified in
  the field font, so the copy uses words rather than icons.
