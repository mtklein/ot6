# OT6 v0.58

OT6 is a Final Fantasy VI ROM hack. This release contains a BPS patch.

## How to play

Use a Final Fantasy III (USA) 1.0 ROM with SHA-1
`4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7`.

Unzip `ot6-v0.58.zip`. Put `Final Fantasy III (USA).bps` beside the ROM and
open the ROM. Mesen, bsnes, Snes9x, and other compatible emulators apply the
patch without changing the ROM. Otherwise, apply the patch with a BPS patcher
such as Flips or beat.

## Changes

- Shields and weaknesses stay in view while most attacks play. Some effects still hide them, including Haste, Slow, Ultima, the Bio Blaster and most Esper summons.
- The line under an enemy shows every weakness it has, even five or more.
- Spells, weapons, Espers, Blitzes, Lores and Celes's blades show their element with the icon you see under an enemy: a flame before Fire, a star after Kaiser.
- Quick taps of R and L register while an enemy is acting, and no other button raises a Boost Point by mistake. Holding L and R to run leaves your points as they were.
- Once you pick a skill or spell, its boost stays as the list showed it.
- When a battle ends, nobody keeps glowing.
- Setzer's Coin Toss and Hired Help show their price in GP, with your boost counted in.
- The Dirt Dragon, at the Opera House, says "Dirt Dragon got mad!", pulls everyone to the ground, and casts Quake on its next turn. Break it or cast Float again in time.
- The Blue Dragon, in the Ancient Castle, says "Blue Dragon eyes your Haste!" a turn before it tries to take it. Break it in time and you keep the Haste.
- MagiMaster, at the top of the Fanatics' Tower, has far less MP than in FF6, so attacking his MP is worth a try. Ramuh's Rasp does it.
- The Skull Dragon, in Kefka's Tower, tells you that it lives on magic power. Take its MP and it falls.
- Breaking or felling one of Inferno's arms, in Kefka's Tower, also takes two shields off Inferno.

## Saves

Saves from v0.28 and later load in this release. A save from before v0.44
starts with no Esper ranks or Magic Points. A save from before v0.51 keeps
the weaknesses you had found, shown as the six weapon types. A few early
enemies lose one; hit them to find it again.

The zip also holds `ot6-manual.pdf`, an instruction booklet in the style of a
1990s cartridge manual.

The zip has a `saves` folder: saves at points through the story, from
Narshe to the World of Ruin. Each save is in slot 3. `saves/README.txt` says
how to use one.
