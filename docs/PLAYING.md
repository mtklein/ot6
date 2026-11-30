# Playing OT6

OT6 is Final Fantasy VI (Final Fantasy III in the US) with the battle system
of Octopath Traveler. The story, world, characters and maps are FF6's. This
guide is for someone who knows FF6 and has not played OT6. To patch the game,
see the [README](../README.md).

Narshe's Beginner's House teaches the basics in play. This guide covers the
rest. The same material, with pictures and tips for each area, is in the
[instruction booklet](manual/ot6-manual.pdf), a printable PDF.

## What is different at a glance

- Enemies have shields and hidden weaknesses. Hitting a weakness removes a
  shield and does 1.3x damage. At zero shields an enemy is broken: it loses
  its turns, and the hits after the one that broke it do double damage.
- Each character has Boost Points. Pressing the R Button while choosing a
  command spends points to make an action stronger, surer, wider or longer.
- Every character has one job and a kit of up to eight skills. Most skills
  cost MP, including Blitz, Tools, SwdTech, Steal, Dance and Rage.
- Spells you cast with an Esper equipped are lent, not learned. The Esper
  also gives lasting bonuses, earned with Magic Points.
- Random battles come half as often and pay double Exp. and GP. A level-up
  fully restores HP and MP.
- Everything else is FF6: the story, the dungeons, the commands, and the old
  bugs. The original Sketch bug is still there, and a missed Sketch can
  corrupt inventory or a save. Save before you Sketch.

## Shields, weaknesses and Break

### Reading the display

Under each enemy is one line:

- a shield icon and a number: how many shields the enemy has left;
- then one cell for each weakness. A grey **?** is a weakness you have not
  found. Once you hit it, the cell shows the icon of the element or weapon
  type. The line shows up to four weaknesses, always in one order, weapon
  types first: Sword, Spear, Dagger, Katana, Ranged, Blunt, then Fire, Ice,
  Bolt, Wind, Pearl, Poison, Earth, Water (Octopath's order). An enemy with
  more than four has them all the same. An enemy that any weapon breaks
  shows one cell for it: a sparkle, once a weapon has hit.

Damage follows Octopath's numbers:

- a hit on a weakness of an enemy that is not broken does 1.3x damage;
- any other hit on an enemy that is not broken does normal damage, shields
  or not;
- every hit on a broken enemy does 2x damage, on a weakness or not (no 1.3x
  on top).

Each hit that matches a weakness removes one shield. A hit that matches both
an element and a weapon type removes two, and an attack that strikes several
times removes a shield per hit. At zero the enemy breaks: its shield icon is
drawn cracked, and it cannot act for a while. The hit that breaks it is still
a hit on an enemy that is not broken, so it does 1.3x; in an attack that
strikes several times, the strikes after the break do 2x. When it recovers,
its shields come back.

The shield count, the break's flash and sound, and a newly found weakness
change as the hit that caused them lands, one strike at a time.

A weakness you find is remembered for every enemy of that kind, in later
battles and in your save. Scan reveals all of a kind's weaknesses at once.

A few enemies have no shields and show no line.

### A boss's big move

Some bosses announce their biggest move before they use it with a line of
text, and some also glow. From then until the move a yellow **!** stands
in front of the boss's shield icon. Break the boss while the **!** is up and
the move is cancelled. When the boss recovers it does not pick the move up
where it left off: it has to earn it again the way it did the first time.
For most bosses that means several more turns or hits. Kefka's move comes
from how hurt he is, so he announces it again on his first turn back and
uses it on the turn after. A move that has been announced always comes unless
you break the boss first (or the boss falls, or you drain away the MP the
move needs). AtmaWeapon's Flare Star, Atma's Ultima, the Gold
Dragon's Bolt 3 and Kefka's Goner work this way. So do the early bosses: the
Marshal ("Strike as one!"), Ultros at the Lete River ("Squirm, BANON!"),
TunnelArmr ("Laser charges!"), Telstar ("It radios in!"), the GhostTrain
("Whistle blows!", two turns ahead), Rizopas ("Waters swell!"), Kefka at
Narshe ("Frost creeps!"), Dadaluma ("He crouches!", after three spells cast
at him), Ultros at the opera ("Imp! Pal! Buddy!"), Ifrit and Shiva ("It
inhales!"), Number 024 ("Its wall glows!"; his wall holds until the spell),
Number 128 ("Its core heats!", when one of his blades falls), each of the
Cranes ("Deck groans!"), Ultros at Esper Mountain ("He looms over you!",
once he has crept all the way forward; enough hits push him back a step
until he holds the edge),
FlameEater ("It swells with flame!"), the Air Force's
MissileBay ("Missiles lock on!", once it is badly damaged; breaking the bay
stops it, breaking the Air Force does not), AtmaWeapon once it is badly hurt ("Vast energy
focused" again, one turn ahead this time) and Nerapa ("The wheel turns!",
after you have used Fight on it six times). In the World of Ruin: the
Tentacles in Figaro Castle ("It coils to seize!", a turn before that
Tentacle Seizes a member who is Slowed; only one Tentacle goes for each
member, and none goes for a member who is down, out of the fight or
already held; if that member falls first, the **!** goes out and no Seize
follows), Dullahan ("Its blade rimes over!", after he has been hit eight
times), Phunbaba on his return to Mobliz ("He fills his lungs!", on his
turn once he has lost about a fifth of his HP; his two BabaBreaths come on
his next turn, and he leaves), Chadarnook's demon ("The paint runs!", a
turn before he hands the painting back to the goddess when his time on
the canvas is up; outside that warning, the fifth blow he takes still
sends him back at once, with no line), Umaro ("He digs out a Green Cherry!") and Tritoch ("Frost
climbs the cliff!", with a Rasp, a turn before Ice 3; it casts Ice 3 at
no other time). Where a boss counts what you do to earn its move
(Dadaluma your spells, Nerapa your Fights, Dullahan your hits), a break starts the count over. Breaking Phunbaba at any time before
he breathes takes his breath away for the fight: when you drive him off,
he leaves without it. Breaking the demon while the **!** is up keeps him
out for the break, and the count of blows that sends him back starts over.
Breaking Umaro while the **!** is up costs him the cherry for the rest of
the fight (a Green Cherry you use on him then does nothing for him either).
Breaking a Tentacle, at any time, frees the member it holds.
Three of the dragons work this way too. The Storm Dragon, once it is badly
hurt, sometimes says "It swallows the wind!" and uses Cyclonic on its next
turn; it never uses Cyclonic without the line. The Ice Dragon gets ready
when one of your members is Frozen at its turn: it says "The air goes
still!" on its next turn and uses Absolute 0 on the turn after, and at no
other time. Thawing the member with fire (a Fire spell, for one) before its turn stops it getting
ready; once it is ready, only a break stops Absolute 0. The Red Dragon's clock still brings a
burst of fire every so often; when the burst is to be Flare Star it says
"Its scales turn white!" first, and Flare Star comes on its next turn.
Breaking the Red Dragon while the **!** is up restarts its clock from the
start when it recovers. The Storm Dragon's shields grow: it starts with 10,
and each time it recovers from a break it comes back with two more, up to 14.
A boss that announces a move cannot be Berserked, and cannot be Muted or
turned into an Imp when that would stop its move. Not every big move is announced.

### Weapon types

There are six weapon types. A weapon's icon shows its type, and the item
menu names it. Fight uses the type of the weapon in hand; an empty hand is a
fist, which is Blunt.

| Type | Icon | Weapons | Skills |
|---|---|---|---|
| Sword | FF6's sword icon | swords, but the five curved ones | Edgar's Chain Saw |
| Spear | FF6's lance icon | spears and lances | Edgar's Drill |
| Dagger | FF6's dagger icon | daggers, ninja blades; the claws (Mithril Claw, Poison Claw, Dragon Claw, Tiger Fangs); Gau's fangs | Locke's Trickshot and Dismantle |
| Katana | FF6's katana icon | katanas; the curved swords (RegalCutlass, Flame Sabre, Falchion, Soul Sabre, Scimitar) | Cyan's Dispatch, Slash, Quadra Slam, Stunner and Cleave |
| Ranged | FF6's throwing star | Shuriken and the other thrown stars; Darts; Cards, Trump and Dice; boomerangs, the Hawk Eye and the other thrown rings | Edgar's AutoCrossbow and Air Anchor; TekMissile; Shadow's skeans; Setzer's Coin Toss |
| Blunt | FF6's rod icon, its head white | bare fists; MetalKnuckle, Kaiser and Fire Knuckle; rods, brushes; the Flail, Morning Star and Bone Club | Sabin's Pummel, Suplex and Bum Rush; Umaro's Charge and Throw |

Skills have a type of their own: Edgar's AutoCrossbow is Ranged and his
Chain Saw a Sword hit, whatever he holds. A weapon with an element hits the
weapon's type and its element at once. The first hit on a weapon weakness you
had not found says which it was: "Weak against swords", spears, daggers,
katanas, ranged or blunt.

Each character has a type of their own, and most can equip a second:

| Character | Own type | Can also equip | Skills with a type |
|---|---|---|---|
| Terra | Sword, or Katana with a curved sword | Dagger (Dirk, MithrilKnife, Man Eater, Graedus); Blunt (Flail, Morning Star) | TekMissile, in Magitek armor: Ranged |
| Locke | Dagger | Sword (MithrilBlade, Blizzard, ThunderBlade, Drainer, Excalibur, Illumina, Ragnarok, Atma Weapon); Katana (Flame Sabre, Falchion, Soul Sabre); Ranged (Boomerang, Full Moon, Rising Sun, Hawk Eye, Sniper, Wing Edge) | Trickshot, Dismantle: Dagger. Mug uses his weapon's type |
| Edgar | Spear | Sword (every straight sword); Katana (the five curved swords); Dagger (Dirk, MithrilKnife, Man Eater, Graedus) | AutoCrossbow, Air Anchor: Ranged. Drill: Spear. Chain Saw: Sword |
| Sabin | Blunt (bare fists; MetalKnuckle, Kaiser, Fire Knuckle) and Dagger (Mithril Claw, Poison Claw, Dragon Claw, Tiger Fangs) | none | Pummel, Suplex, Bum Rush: Blunt |
| Cyan | Katana (his katanas) | none | Dispatch, Slash, Quadra Slam, Stunner, Cleave: Katana |
| Shadow | Dagger (ninja blades, daggers) | none | Throw: stars Ranged, skeans Ranged and their element; a thrown weapon keeps its type |
| Celes | Sword, or Katana with a curved sword | Dagger and Blunt, as Terra | none |
| Setzer | Ranged (Cards, Trump, Dice, Darts, Doom Darts) | Dagger (Dirk, MithrilKnife, Man Eater, Graedus) | Coin Toss: Ranged. Hired Help: a type the target is weak to |
| Strago | Blunt (rods; Flail, Morning Star) | Dagger (Dirk, MithrilKnife, Air Lancet, Man Eater, SwordBreaker, Graedus) | none |
| Relm | Blunt (brushes, rods; Flail, Morning Star) | Dagger, as Strago | none |
| Mog | Spear | Dagger (Dirk, MithrilKnife, Graedus) | none |
| Gau | Dagger (his fangs: bare hands, and his Fight in a rage) | none | none |
| Umaro | Blunt (bare fists, Bone Club) | none | Charge, Throw: Blunt |
| Gogo | Blunt (rods; Flail, Morning Star) | Dagger, as Strago | those of the command he uses |

The Fixed Dice and the Heal Rod take no shields. With the Genji Glove each
hand hits with its own weapon's type.

The Dragoon Boots let the wearer equip any spear, Gau and Gogo included
(not Umaro, who keeps his club). Take the boots off and the spear comes
off with them: the menu re-equips the character, as it does for the Genji
Glove, Gauntlet and Merit Award.

### Elements

Fire, ice, lightning, wind, holy, poison, earth and water. A spell hits the
weakness of its element, and the Magic list shows each spell's element as
an icon. On an enemy, an elemental weakness does the 1.3x above, not FF6's
usual double; a party member hit on a weakness still takes FF6's double.

A few attacks take shields without needing a weakness: the Break spell,
Locke's Filch, Sabin's Bum Rush and Cyan's Cleave on a boss.

## Boost Points

### Earning and spending

- Every character starts a battle with 1 Boost Point (BP).
- A character gains 1 BP after each action, up to 5. An action that was
  boosted earns none.
- While choosing a command, the R Button adds a point (up to 3, and no more
  than you hold). The L Button takes one back. Arrows and a glow show how
  many are pending, and the dots after each name show the bank.
- In a list, R adds no point the character's MP cannot pay for on the row
  under the cursor.
- Once a spell or skill is picked from its list, its boost is the one the
  list showed. At the target choice L and R spread a spell over a group, as
  in FF6, and leave the boost alone. An action picked straight from the
  command window, like Fight, can still be boosted there.
- The arrows stay after the command is chosen, until the action starts; then
  the dots show the bank without the points it is spending. The point gained
  after an action shows when that character's next turn comes.
- The points are spent when the action happens.
- A Mimic copies the action but pays nothing, and the boost buys what it
  buys on the copied action.

### What a point buys

| Kind of action | Examples | A point buys |
|---|---|---|
| Fight | Fight, Mug, Capture | one more hit with a weapon in hand. With the Genji Glove and two weapons, both hands swing again. No MP. |
| Spell families | Fire, Ice, Bolt, Poison, Cure, Life, Slow, Haste; Celes's Fire, Ice, Bolt and Poison blades | the next spell of the line: one point casts Fire 2, two points Fire 3. A third point adds nothing. You pay the MP of the spell cast. |
| Damage or healing | Blitz, Tools, Lores, Dances, Esper summons, Drain, Pearl, Quake, Merton, Ultima, items that heal a number | double damage for 1 point, 4x for 2, 8x for 3 |
| Chance | Steal, Slot, Rage, a Dance's start (the stumble and the first step) | better odds; the third point removes the gamble |
| Duration | Runic, Morph | more of the character's own turns, or more time |
| None | anything a boost would do nothing for | R is refused, and points raised earlier are kept |
| Reach | Safe, Shell, Rflect, Vanish (on your party), Bserk, Regen, Antdot, Remedy, Mute, Sleep, Muddle, Stop, Imp, Dispel; Shadow's smoke and exit | one more target per point |
| Shields | the Break spell, Filch | one more shield per point |
| Steps | Dismantle, Debilitator | one more application per point |
| Reading | Scan, Appraise | every enemy at one point or more |
| SwdTech | Cyan's techs | the tech itself (see Cyan) |

Reach spells also cover as many bodies as there are points, skipping anyone
the spell would not change. Each point costs the spell's MP again, even if
nobody is left for it.

Extra hits stay on the enemy you picked. A boosted Fight, Pummel, Hired
Help or Jackpot on one enemy stops when that enemy falls, and the hits left over are
lost, so boost only as far as that enemy needs. An action that hits every
enemy, like Coin Toss, keeps going until they are all down.

Some characters have an ultimate, offered only at 3 BP. It can be used again
whenever the bank holds three.

### What a boost costs in MP

- An action whose damage or healing is multiplied pays 2.5 times its MP per
  point: 1 point 2.5x, 2 points about 6x, 3 points about 16x. The price never
  goes above 99 and never below the unboosted price.
- Fight, Capture, Steal, Rage and Slot are not charged extra for a boost.
  Spells that move up a tier and SwdTech pay for the tier or tech you get.
- Reach spells, Debilitator and Filch pay their base price once per point
  used.
- The Magic list shows the name and price of the spell as you press R. Skills
  you cannot pay for are greyed.

### Actions that take no boost

On these, R does nothing, or a boost raised earlier is dropped before it
costs anything:

- Def., Row, Leap, Revert, Control and Possess;
- spells with no damage or healing number to raise: Doom, X-Zone, Demi,
  Quartr, W Wind, Float, Warp and Quick;
- items that heal a fraction or cure a status: Fenix Down, X-Potion,
  X-Ether, Elixir, Megalixir, Tent, Sleeping Bag, Antidote, Eyedrop, Soft,
  Remedy, Green Cherry, Echo Screen, Smoke Bomb and Warp Stone, and the
  Gravity Rod used as an item;
- Lores with no number: Condemned, Roulette, Big Guard, L.5 Doom, L.3 Muddle,
  Reflect???, ForceField, Dischord, Sour Mouth, Pep Up and Rippler; and
  Revenge, Blow Fish, Pearl Wind, Step Mine and Exploder, whose damage is set
  by something else;
- summons with no damage number, such as Hope Song and Life Guard;
- Edgar's NoiseBlaster, Sabin's Mantra, and MagiTek Confuser and X-fer.

A Sketch that draws an attack with no number to raise drops the boost.

## The characters

Skills come from FF6's own ways of learning, kept for each character. Prices
are in MP. Every character's first skill is theirs from the day they join.

### Terra, Mage (sword, fire)

- **Spells by level.** Fire and Cure from the start; Drain at 12, Life at 18,
  Break at 24, Pearl at 30, Merton at 33. Boost turns Fire into Fire 2 and
  Fire 3, Cure into Cure 2 and 3, and Life into Life 2 and 3.
- **Break** takes no damage and sets no status. It removes one shield, plus
  one per point (four at 3 BP), ignoring weakness. It costs 25 MP at any
  boost.
- **Morph** is learned in Zozo. Each point adds time to it.
- **Ultimate: Trance.** Morph at 3 BP lasts until the battle ends or she
  reverts.
- **Ultima.** After Terra returns in the World of Ruin (Mobliz), casting
  Fire with 3 BP casts Ultima, for 80 MP.
- **Economizer.** Won at the Colosseum with the Gem Box. Every spell its
  wearer casts costs 1 MP at any boost.
- **Sword or Katana.** A curved sword (the RegalCutlass, Flame Sabre,
  Falchion, Soul Sabre and Scimitar) is Katana. The first, the
  RegalCutlass, is in South Figaro's weapon shop beside the MithrilBlade.

### Locke, Treasure Hunter (dagger)

| Skill | MP | Effect | Learned |
|---|---|---|---|
| Steal | 4 | steals; a boost makes it likelier | from the start |
| Filch | 6 a shield | takes a shield, ignoring weakness, and turns it into 1 BP for Locke | from the start |
| Bestow | 5 | gives an ally the BP pending (1 to 3) | from the start |
| Mug | 4 | a Fight whose hits each steal; a boost adds hits | South Figaro escape |
| Trickshot | 4 | a thrown coin that ignores defense; a boost multiplies it | Lete River |
| Dismantle | 8 | corrodes defense, then stabs; a boost corrodes more | Sealed Gate |
| Appraise | 3 | reads one enemy's weaknesses; a boost reads all | Thamasa, after Strago joins |
| **Master's Mark** | 99 | robs and reads every enemy (3 BP) | Floating Continent (the Air Force battle) |

Steal by boost: with 0 points it is FF6's Steal, unchanged. One point makes
the steal likelier and the rare item likelier. Two points make both a lot
likelier. Three points always succeed and take the rare item if there is one,
the common item if not. A boost never makes up an item the enemy lacks.
Only the first shield Filch takes becomes a point for Locke. His skills are
in the list behind Steal, the ones he has learned packed from the top in this
table's order, down the left column and then the right. In the field menu,
the Skills list's TresHnt row (the name his battle command shows) opens the
Treasure Hunter page: all eight in the same order, with the ones still to
learn marked locked. The window at the top says what the row under the
cursor does, or where it is learned. The Thief Glove turns Steal into Capture, as in FF6,
and he has no list while it is on, so the row is greyed out then.

### Edgar, Machinist (spear)

Tools are found or bought, as in FF6, and cost MP each use.

| Tool | MP | Learned |
|---|---|---|
| AutoCrossbow | 4 | from the start. Hits every enemy once. Ranged. |
| NoiseBlaster | 6 | Figaro shop. Takes no boost. |
| Bio Blaster | 8 | Figaro shop. Poison. |
| Flash | 6 | Figaro's tool merchant and South Figaro's shop |
| Drill | 16 | Figaro Castle, after the sand dive. Two hits, Spear. |
| Chain Saw | 18 | Zozo chest. Sword. |
| Debilitator | 10 | Vector's weapon shop, during the banquet. Gives an enemy a new weakness and shows it; a boost adds one more per point. |
| **Overclock** | up to 99 | Magitek factory, after the Espers' scene. |

Overclock: a Tool boosted with 3 BP fires twice, each time at 8x. It costs
both firings, up to 99.

### Sabin, Monk (fists and claws)

Blitzes are chosen from a list; there are no button codes. Sabin learns them
by level, as in FF6.

| Blitz | MP | Level |
|---|---|---|
| Pummel | 4 | from the start. Two hits. |
| Aura Bolt | 10 | 6. Holy. |
| Suplex | 13 | 10 |
| Fire Dance | 17 | 15. Fire. |
| Mantra | 16 | 23. Takes no boost. |
| Air Blade | 28 | 30. Wind. |
| Spiraler | 50 | 42 |
| **Bum Rush** | 99 | 70, or from Duncan |

Bare fists and the knuckles are Blunt, and so are Pummel, Suplex and Bum Rush
whatever he wears. The claws make his Fight Dagger, so with a claw on he
holds two types. Aura Bolt, Fire Dance and Air Blade hit their elements.
**Bum Rush** is offered only at 3 BP. It is four blows, each at
8x. Each blow removes a shield whatever the enemy is weak to.

### Cyan, Samurai (katana)

The charge gauge is gone. SwdTech opens a list of three techs, for 1, 2 and 3
BP. The three are Cyan's best learned techs, weakest first, so the list
moves up as he learns more. In the field menu, Skills > SwdTech lets you pick
which techs sit in the three slots, or return them to automatic.

| Tech | MP | Level |
|---|---|---|
| Dispatch | 4 | from the start |
| Retort | 10 | 6. A counter stance. |
| Slash | 13 | 12 |
| Quadra Slam | 16 | 15. Four Katana hits. |
| Empowerer | 18 | 24. Drains; two hits. |
| Stunner | 28 | 34. Hits all enemies. |
| Quadra Slice | 50 | 44. Four wind hits. |
| **Cleave** | 99 | the Phantom Train farewell |

**Cleave** is the 3 BP slot once learned. It strikes every enemy: each one
that can die, dies. A boss loses four shields and takes a very heavy cut.

### Celes, Rune Knight (sword, ice)

- **Spells by level.** Ice from the start; Cure at 4, Break at 13, Scan at
  18, Safe at 22, Haste at 32. (Break takes the place of Imp. If your save
  already has her past level 13, she has Break when you load it, and keeps
  her Imp.)
- **RuneKnt** is her command, and it opens a list.
- **Runic**, its first row, is hers from the start. It absorbs the next spell
  as MP and gives Celes 1 BP. As in FF6 it also absorbs spells her allies
  cast. Boosted, it stays up for 1, 2 or 3 of her turns, and she acts
  normally in them. The BP from absorbing is limited to one per round. Once
  she has turned on Kefka in the Magitek factory, Runic with 3 BP also sends
  each absorbed spell back at its caster (RunicBlade).
- **The rune.** When Runic absorbs a spell with an element, that element
  stays on her blade for the rest of the battle; a later one replaces it.
  Her weapon's hits then carry it onto any enemy that is weak to it: the
  weakness's 1.3x (2x once it is broken), and a shield with every hit. On an enemy that is not weak to it
  the rune does nothing, so it never heals an enemy or wastes a hit. An
  ally's spell works as well as an enemy's: cast Fire at a monster while
  her Runic is up and her blade takes the fire.
- **Blade rows** (Fire Blade, Ice Blade, Bolt Blade and so on) put an
  element on her blade directly. She has one for each element she can cast:
  Ice by herself, and whatever her Esper lends her. A blade costs her turn
  and the MP of her cheapest spell of that element. Boost it as you would
  the spell: one point makes Fire Blade a Fire 2 Blade, two a Fire 3 Blade,
  for that spell's MP. A stronger blade hits harder where it bites (1.5x on
  top for Fire 2, 2x on top for Fire 3: 1.95x and 2.6x on an enemy that is
  not broken, 3x and 4x on a broken one); it still takes one shield a hit. A spell Runic absorbs leaves a blade of its own strength.
  Blades of spells with no stronger form (Pearl, Quake) take no boost.
  Muted, she cannot arm a blade or Break Blade (Runic still works, and a
  blade she already holds keeps biting).
- **What you see.** The element's icon stands beside her name while her
  blade holds it, and her swing is drawn in the element's colour when it
  bites.
- **Ultimate: Break Blade**, her Break spell on the blade, learned on the
  Floating Continent when Celes turns her sword on Kefka. At 3 BP, for 99
  MP: for three of her turns every hit of her weapon takes a shield,
  whatever the enemy's weaknesses, with no limit a turn: two weapons, a
  Genji Glove or an Offering multiply it. Her rune comes back when it ends.

In the field menu, Skills > RuneKnt lists the rows she has now, with their
MP and a line of help for each: Runic, a blade for each element she can
cast, and Break Blade, shown locked until she learns it. RuneKnt is greyed
out while she holds no weapon that allows Runic (a Flail, a Morning Star,
the Atma Weapon or bare hands), as her command is in battle.

- **Sword or Katana.** As Terra, she holds Katana with a curved sword.

### Gau, Beast Tamer (fangs)

- **Rage.** Gau learns rages on the Veldt, without limit. Under Skills > Rage
  you choose the eight he can use in battle.
- Choosing a rage costs 8 MP once, and he stays possessed for the battle. On
  each turn the beast either attacks or uses its special, half the time each.
- **Boost** changes the odds of the special: 3 in 4 with 1 point, 15 in 16
  with 2, every turn with 3. It adds no damage.
- **Leap.** On the Veldt, Leap replaces Fight. It is free and takes no boost.
- Gau can wear Espers. He has no ultimate.

### Setzer, Gambler (cards and dice)

Slot opens a short list.

| Skill | Cost | Effect |
|---|---|---|
| Slot | free | the reels. Boost: 1 point removes the rigged miss; 2 points tilt the reels your way; 3 points guarantee a triple of the icon you stop first. |
| Coin Toss | level x 30 Gil | throws Gil at every enemy. A boost adds a toss per point. |
| Hired Help | level x 50 Gil | one hired blow that uses the type the target is weak to. A boost adds a hire per point. |
| **Jackpot** | 99 MP | throws the Fixed Dice twice at one enemy (3 BP). Each roll lands a triple, and a low roll does little. Learned when Setzer rejoins in the World of Ruin, at Kohlingen. |

Coin Toss and Hired Help take Gil, not MP. Coin Toss is Ranged, like his
cards, dice and darts. Each hire walks in as a different figure.

### Strago, Scholar (rod)

- **Lore.** Strago learns lores by watching monsters cast them, and he equips
  five of them, chosen under Skills > Lore. Aqua Rake, once learned, is in his
  Lore list every battle in addition to the five.
- **Scan** is his from the day he joins, for 3 MP. It marks every weakness of
  a kind of monster, not only one. A boost reads every enemy.
- **Ultimate: Study.** Scan with 3 BP costs 99 MP and teaches Strago every
  lore any monster in the battle could cast, learned at the victory.
- **Bserk.** He learns it the first time a monster berserks someone while he
  is in the battle and standing at the end. The Insecares on Esper Mountain
  and the L.50 Magic in the Fanatics' Tower can teach it.
- Pearl Wind can be learned from the Sprinters in the wood west of the plain
  north-west of Jidoor. Strago learns GrandTrain from Hidon at Ebot's Rock.

### Relm, Painter (brush)

Relm supports the party. Her Painter command opens a list, with Sketch as
the first row. Brushes are Blunt, like rods.

| Row | MP | What it does | Learned |
|---|---|---|---|
| Sketch | 0 | as in FF6; a boost applies to whatever the sketch draws, and is dropped if the attack has no number | on joining |
| Portrait | 12 | gives an ally one free point for their next boosted action; it shows as a pending point and works with an empty bank; refuses a boost | on joining |
| Tint | 10 | pick one of the eight elements: for four of the ally's turns their weapon attacks carry it, with its weakness damage and its shield chip (an enemy that absorbs or nulls it does so) | level 18 |
| Varnish | 14 | the next enemy attack that would hit the ally misses | level 24 |
| Still Life | 24 | the enemy's break, this one or its next, lasts twice as long | Owzer's mansion |
| Underpainting | 28 | the next weakness hit on the enemy takes two shields | level 36 |
| Gesture | 30 | the ally's turn comes up now (not on herself, and not from a turn a Gesture gave) | level 42 |
| Masterpiece | 99 | with 3 BP: every other ally gets Portrait's point | Strago's return |

A boost on Tint, Varnish, Still Life, Underpainting or Gesture reaches one
more body per point, each paying the price again. A green shield count marks
an enemy Underpainting waits on, and a green shield one Still Life waits on
or holds. Two banked points and a Portrait make a divine.

In the field menu, Skills > Painter shows all eight rows in the same order,
with their prices, and the ones still to learn marked locked. The window at
the top says what the row under the cursor does, or how it is learned.

Wearing the Fake Mustache turns her Painter command into Control, as in FF6,
and she has no list while it is on. Skills > Painter is greyed out while she wears
it.

Save before you Sketch: a missed Sketch can still corrupt your inventory or a
save, as it always could.

### Shadow, Assassin (thrown blades)

Shadow's skill is Throw. He throws the item you pick, and it is used up. A
boost multiplies a damaging throw.

Every throw that hits an enemy slows it. A throw at an enemy that is already
slowed, by anything, stops it for about two of its turns instead, and the
slow is used up, so it takes another two throws to stop it again. A throw at
a stopped enemy only does damage. A broken enemy is slowed but never stopped.
Enemies that ignore Slow or Stop still do. A dagger before an enemy's shield
means it is slowed, by a throw or a spell; a knife in the same place means it
is stopped. Each appears with the hit that causes it and goes when the status
ends. (A boss with a big move pending shows a yellow **!** there; if it is
also slowed or stopped the two take turns.) Gogo's Throw and a Mimic of a throw work the same way, so Shadow can
slow an enemy and Gogo can stop it.

| Item | Where | Effect |
|---|---|---|
| Shuriken | the merchant at the house where Shadow joins, Kohlingen, Albrook, the Phantom Train; Thamasa in the World of Ruin | Ranged |
| Ninja Star | Thamasa weapon shop, World of Ruin | Ranged |
| Tack Star | Colosseum | Ranged |
| Fire Skean, Water Edge, Bolt Edge | Narshe's item shop after Vector, Kohlingen, Jidoor, Albrook; Maranda in the World of Ruin (the Phantom Train sells Fire Skeans) | Ranged and the element, to every enemy |
| Shadow Edge | the merchant at the house where Shadow joins, Jidoor; Maranda in the World of Ruin | casts Image on the thrower |
| Inviz Edge | the merchant at the house where Shadow joins, Kohlingen; Maranda in the World of Ruin | casts Vanish on the thrower |

A boosted smoke or exit covers one more ally per point, so 3 points cover a
party of four. Anyone who throws one gets this.

**Ultimate: Assassinate.** With 3 BP, a hit of his that breaks an enemy kills
it, and so does a hit on an enemy that is already broken. A boss is only
broken. Interceptor blocks and counters physical attacks half the time, as
in FF6.

### Mog, Dancer (spear)

Mog learns his eight Dances by fighting on each dance's terrain, as in FF6.
His Dance list in battle shows the ones he knows, packed from the top in this
table's order.

| Dance | Terrain | Rare step |
|---|---|---|
| Wind Song | plains and the Veldt | Cokatrice |
| Forest Suite | forests | Wombat |
| Desert Aria | deserts | Kitty |
| Love Sonata | towns and buildings | Tapir |
| Earth Blues | mountains | Whump |
| Water Rondo | underwater | Wild Bear |
| Dusk Requium | caves | Pois. Frog |
| Snowman Jazz | snowfields | Ice Rabbit |

Dances cost 8 MP, 20 with 1 point, 50 with 2 and 99 with 3, and a boost
multiplies every step. Off its own terrain a Dance may stumble, as in FF6: it
fails half the time. 1 point cuts that to one in four, 2 points to one in 16,
and 3 points to never. A stumble costs no MP, but the points are spent.

Each Dance has four steps, and Mog dances one of them each turn. The rare
step comes one turn in 16, as in FF6. A boosted Dance is more likely to open
on it: the first step is the rare one 1 time in 4 with 1 point, 1 in 2 with
2, and always with 3. The steps after the first keep the usual odds. Mog has
no ultimate.

### Umaro, Berserker (club, fists)

Umaro takes no orders. Each turn he picks Fight, Charge, Throw (with the Rage
Ring) or Storm (with the Blizzard Orb). His Fight, Charge and Throw are
Blunt, and Storm is ice on every enemy. Umaro banks a point each turn,
and when he has been hurt, he spends the bank on his next action. With 3
points he always Storms, with or without the Blizzard Orb, at 8x. He has no
MP and cannot wear Espers.

### Gogo, Mime

Gogo joins in the Zone Eater. His Mimic is free, and a boost buys what it
buys on the action he copies. Where it would buy nothing, the points are
kept. Gogo cannot wear Espers.

Each command you give Gogo brings its owner's whole kit, with the rows the
owner has learned:

- Slot opens Setzer's list: Coin Toss, Hired Help and Jackpot.
- Tools: a 3 BP Tool fires twice (Overclock).
- RuneKnt opens Celes's list: Runic (at 3 BP it sends spells back), a blade
  row for each element Gogo can cast, and Break Blade.
- Throw: a 3 BP Throw kills the enemy it breaks (Assassinate).
- Magic: Fire at 3 BP is Ultima once Terra has rejoined.
- Lore: Strago's lores. With Magic among his commands too, he also has
  Strago's Scan, and Bserk once Strago has learned it; Scan at 3 BP
  studies, as Strago's does.
- TresHnt, Painter, Blitz, SwdTech, Rage and Dance open Locke's, Relm's,
  Sabin's, Cyan's, Gau's and Mog's lists, divines included.

Morph and Leap stay Terra's and Gau's.

## Espers

Equip an Esper under Skills > Espers, as in FF6. While it is
equipped, the wearer can cast its spells and summon it once a battle. Take
it off and both go. Nobody learns the spells. An Esper no longer raises or
lowers stats while worn.

The Magic list, in battle and under Skills, shows only the spells the
character can cast now, packed from the top in the spell order chosen in
Config; an Esper's spells sit in their usual places among the wearer's own.

### Magic Points and ranks

- A won battle that pays Magic Points gives them to each living party member,
  for the Esper that member wears. Random battles pay double. A few story
  battles pay none. Characters outside the party earn nothing.
- Each Esper has five ranks per character, at 10, 30, 75, 200 and 500 Magic
  Points. The ranks give lasting stat points and effects. Once reached, a rank
  stays with that character whatever they wear later.
- Odin and Raiden share one count. Umaro and Gogo cannot wear Espers.
- The victory screen shows the points and any new rank. Under Skills >
  Espers, an Esper's page shows the selected character's rank, points and
  what each rank gives. Move the cursor right onto the ranks to read each
  one. A rank whose effect the character already has from another rank says
  "Already held". Max HP and max MP bonuses do not add up; the largest
  applies.
- Magic Points are kept in your save. Loading an older save loses any earned
  since.

### Every Esper

Ranks 1, 2 and 4 are stat points. Ranks 3 and 5 are effects.

| Esper | Spells while worn | Rank 1 (10) | Rank 2 (30) | Rank 3 (75) | Rank 4 (200) | Rank 5 (500) |
|---|---|---|---|---|---|---|
| Ramuh | Bolt, Rasp | Raises Stamina by 1 | Raises Mag.Pwr by 1 | Protects against Dark | Raises Stamina by 2 | Bolt cuts 2 shields on weak foes |
| Ifrit | Fire, Drain | Raises Vigor by 1 | Raises Stamina by 1 | Raises max HP by 1/8 | Raises Vigor by 2 | Raises Fight damage by 1/4 |
| Shiva | Ice, Osmose, Shell | Raises Mag.Pwr by 1 | Raises Speed by 1 | Protects against Seizure | Raises Mag.Pwr by 2 | Halves the MP spells cost |
| Siren | Mute, Sleep, Bserk | Raises Speed by 1 | Raises Mag.Pwr by 1 | Protects against Sleep | Raises Speed by 2 | Blocks Berserk and Muddle |
| Terrato | Quake, Quartr | Raises Mag.Pwr by 1 | Raises Stamina by 1 | Sometimes counters an attack | Raises Mag.Pwr by 2 | Raises max HP by 1/2 |
| Shoat | Break, Doom | Raises Speed by 1 | Raises Stamina by 1 | Protects against Petrify | Raises Speed by 2 | Blocks instant death, Condemned |
| Maduin | Fire, Ice, Bolt | Raises Mag.Pwr by 1 | Raises Stamina by 1 | Raises max MP by 1/8 | Raises Mag.Pwr by 2 | Raises magic damage by 1/4 |
| Bismark | Haste, Slow | Raises Vigor by 1 | Raises Stamina by 1 | Casts Safe when HP is low | Raises Vigor by 2 | Raises max HP by 1/4 |
| Stray | Muddle, Imp | Raises Mag.Pwr by 1 | Raises Speed by 1 | Protects against Imp | Raises Mag.Pwr by 2 | Raises the success rate of Steal |
| Palidor | Float, Slow | Raises Speed by 1 | Raises Vigor by 1 | Walks faster outside battle | Raises Speed by 2 | Float in every battle |
| Tritoch | Ice, Bolt, Poison | Raises Mag.Pwr by 1 | Raises Speed by 1 | Raises Speed by 1 | Raises Mag.Pwr by 2 | No Dark or Petrify; max MP +1/2 |
| Odin / Raiden | Meteor, Bserk (Raiden also Quick) | Raises Vigor by 1 | Raises Speed by 1 | Fight always hits | Raises Vigor by 2 | Haste in every battle |
| Bahamut | Flare, W Wind | Raises Mag.Pwr by 1 | Raises Vigor by 1 | Raises max HP by 1/4 | Raises Mag.Pwr by 2 | Damage dealt can pass 9999 |
| Alexandr | Dispel, Safe, Shell | Raises Stamina by 1 | Raises Vigor by 1 | Protects against instant death | Raises Stamina by 2 | Safe in every battle |
| Crusader | Merton, Meteor | Raises all four stats by 1 | Raises all four stats by 1 | Raises max HP by 1/4 | Raises all four stats by 1 | Gauntlet and Genji Glove effects |
| Ragnarok | Ultima, Warp | Raises Vigor by 1 | Raises Mag.Pwr by 1 | Raises max MP by 1/4 | Raises Vigor by 2 | Fight and magic damage +1/4 |
| Kirin | Cure, Regen | Raises Mag.Pwr by 1 | Raises Stamina by 1 | Protects against Poison | Raises Mag.Pwr by 2 | Regen in every battle |
| ZoneSeek | Shell, Haste | Raises Mag.Pwr by 1 | Raises Stamina by 1 | Protects against Mute | Raises Mag.Pwr by 2 | Shell in every battle |
| Carbunkl | Rflect, Safe | Raises Stamina by 1 | Raises Mag.Pwr by 1 | Casts Shell when HP is low | Raises Stamina by 2 | 2 Boost Points at battle start |
| Phantom | Vanish, Demi | Raises Speed by 1 | Raises Mag.Pwr by 1 | No back or pincer attacks | Raises Speed by 2 | Starts every battle with Image |
| Sraphim | Cure, Life | Raises Stamina by 1 | Raises Mag.Pwr by 1 | Healing done is 25% stronger | Raises Stamina by 2 | Revives allies at full HP |
| Golem | Safe | Raises Stamina by 1 | Raises Vigor by 1 | Protects against Muddle | Raises Stamina by 2 | Covers weak allies while healthy |
| Unicorn | Pearl, Remedy | Raises Stamina by 1 | Raises Mag.Pwr by 1 | Protects against Zombie | Raises Stamina by 2 | Blocks Dark, Zombie and Poison |
| Fenrir | Stop, X-Zone | Raises Speed by 1 | Raises Mag.Pwr by 1 | Raises preemptive attack rate | Raises Speed by 2 | Blocks Stop and Slow |
| Starlet | Cure, Regen, Remedy | Raises Mag.Pwr by 1 | Raises Speed by 1 | Protects against Berserk | Raises Mag.Pwr by 2 | Raises max MP by 1/4 |
| Phoenix | Life, Antdot | Raises Stamina by 1 | Raises Speed by 1 | Blocks Condemned and Zombie | Raises Stamina by 2 | Starts every battle with Life 3 |

Notes on the ranks:

- Boosting a spell lent by an Esper works as for any spell: Fire becomes
  Fire 2 and Fire 3, and so on.
- Ramuh's top rank adds a shield when a lightning spell hits an enemy weak to
  lightning.
- Crusader's top rank gives the Gauntlet's two-handed grip and the Genji
  Glove's second weapon, with neither worn, and without the Genji Glove's
  damage penalty on a single weapon.
- Sraphim's healing bonus covers Cure, Life, a Blitz, Lore or Dance that
  heals, healing items, and Regen ticks the wearer receives. It does not cover
  MP.
- Bahamut's top rank lets everything that character deals do up to 42,069
  damage instead of 9999: attacks, spells, throws, summons and counters.
  Healing still stops at 9999.
- Sraphim, Golem and ZoneSeek are optional.

## Encounters, Exp. and Gil

- Random battles come half as often.
- Random battles pay double Exp. and GP, so a stretch of walking pays about
  what it did in FF6. Event and boss battles pay as before.
- A level-up fully restores HP and MP.
- The Cursed Shield counts a won random battle twice toward becoming the
  Paladin Shield.

## Things you can miss

- **Mog's Water Rondo.** Mog learns it by fighting underwater. In the World
  of Balance that is the Serpent Trench, reached from Crescent Mountain on
  the Veldt. Mog must be in the party.
- **Mog or the Gold Hairpin.** Mog is recruited during the Lone Wolf chase
  near Narshe. The wolf's ledge holds the Gold Hairpin. Only one of the two
  can be taken.
- **Shadow.** On the Floating Continent, choose "Wait!!" at the ledge until
  Shadow arrives. If you jump before he does, he is gone for the rest of
  the game. Otherwise he stays in the party until the story removes him. If
  you saved him, he is waiting at the Colosseum in the World of Ruin.
- **Umaro** joins in the World of Ruin only if Mog is in your active party
  when you reach the Narshe cliffs.
- **Optional Espers.** Sraphim (a man in the woods near Tzen), Golem and
  ZoneSeek (the Jidoor auction).
- **Gau's rages and Strago's lores** are learned only by meeting the monster.
  Gau learns a rage by Leaping into the Veldt and returning. Strago learns a
  lore by being in the battle when a monster casts it.

## Saves

Saves from v0.28 and later load in the current release. A save from before
v0.44 starts with no Esper progress. A save from before v0.51, when there
were four weapon types, keeps the weaknesses it had revealed, each shown as
the new type that weakness became for that monster. A save made in a newer
release is not meant to load in an older one.

The release zip has a `saves` folder: saves at points through the story,
from Narshe to the World of Ruin, in story order. Each is in slot 3. To use
one:

1. Back up your own save file.
2. Copy the `.srm` next to the patched ROM and name it after the ROM:
   `OT6.srm` for the Android patcher, or `Final Fantasy III (USA).srm` when an
   emulator applies the patch.
3. Start the game, choose Continue, and load slot 3.
