# OT6 v0.55

OT6 is a Final Fantasy VI ROM hack. This release contains a BPS patch.

## How to play

Use a Final Fantasy III (USA) 1.0 ROM with SHA-1
`4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7`.

Unzip `ot6-v0.55.zip`. Put `Final Fantasy III (USA).bps` beside the ROM and
open the ROM. Mesen, bsnes, Snes9x, and other compatible emulators apply the
patch without changing the ROM. Otherwise, apply the patch with a BPS patcher
such as Flips or beat.

## Changes

- The weakness icons under an enemy, and every list of weapon types and
  elements in the game and the booklet, follow one order: Sword, Spear,
  Dagger, Katana, Ranged, Blunt, then Fire, Ice, Bolt, Wind, Pearl, Poison,
  Earth, Water. An enemy with more than four weaknesses shows the first
  four.
- Scan lists an enemy's weak elements in the same order.
- The six weapon-type icons are the game's own item icons: the sword, the
  lance, the dagger, the katana (leaning the other way from the sword), the
  throwing star and the rod. They show under enemies in battle and before
  every weapon's name.
- An enemy's shields and weaknesses stay under it while it attacks. During
  a large attack animation they all hide for a moment.
- An enemy at the edge of the screen keeps all its shield icons on screen,
  in back attacks too.
- Damage numbers on enemies appear just above their shield icons, so a
  number never reads as a shield count.
- Each skill list (Tools, Blitz and the rest) shows one skill per row, with
  your MP and the highlighted skill's cost beside it.
- Edgar's Debilitator names the weakness it adds as the rest of the game
  does: "Now weak against bolt!", "pearl" and "earth".
- The Beginner's House in Narshe explains shields, breaking and boosting in
  a few short lessons, and at the start of the Whelk fight Vicks tells you
  to boost with R.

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
