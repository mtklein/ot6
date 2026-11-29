# OT6 v0.53

OT6 is a Final Fantasy VI ROM hack. This release contains a BPS patch.

## How to play

Use a Final Fantasy III (USA) 1.0 ROM with SHA-1
`4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7`.

Unzip `ot6-v0.53.zip`. Put `Final Fantasy III (USA).bps` beside the ROM and
open the ROM. Mesen, bsnes, Snes9x, and other compatible emulators apply the
patch without changing the ROM. Otherwise, apply the patch with a BPS patcher
such as Flips or beat.

## Changes

The Whelk, Vargas and Chupon no longer announce a move, and fight as they
did before v0.51 (Chupon before v0.52): no line, no **!**. The Whelk's head
hides as it used to, Vargas's Gale Cut and Chupon's Fire Ball come
unannounced in their old turns, and Chupon can again be Berserked and
Muted. The first announced move is now the Marshal's.

The soldiers in Terra's flashback no longer show the knife mark of a stopped
enemy. An enemy with no shield line (the Whelk's shell, for one) now shows no
dagger or knife mark when it is slowed or stopped.

## Saves

Saves from v0.28 and later load in this release. A save from before v0.44
starts with no esper progress. A save from before v0.51 keeps its revealed
weaknesses, each shown as the new type that weakness became for that
monster; a few early enemies show two types or lose one, which is found
again by hitting them.

The zip also holds `ot6-manual.pdf`, an instruction booklet in the style of a
1990s cartridge manual.

The zip has a `saves` folder: saves at points through the story, from
Narshe to the World of Ruin. Each save is in slot 3. `saves/README.txt` says
how to use one.
