# OT6

OT6 is a Final Fantasy VI (Final Fantasy III in the US) ROM hack. It gives
FF6 the battles of Octopath Traveler and keeps FF6's story, world and
characters.

- Every enemy has shields and hidden weaknesses. Hit an enemy with something
  it is weak to and it loses a shield. With no shields left it is broken: it
  cannot act for a while, and your hits do double damage.

  ![A weak hit against a shielded enemy](docs/img/shields.png)

- Your characters earn Boost Points. Spend them on a command to make it
  stronger: more hits, a stronger spell, better odds, more targets or a
  longer effect.

  ![A character's boost aura](docs/img/boost.png)

- Each character has one job and a list of skills of their own.

  ![Locke's skill list](docs/img/skills.png)

- A character can cast the spells of the Esper they have equipped, and earns
  its lasting bonuses by winning battles with it.

  ![A character's equipped Magicite](docs/img/magicite.png)

[The player's guide](docs/PLAYING.md) says how the game plays. The
[instruction booklet](docs/manual/ot6-manual.pdf), a printable PDF, says the
same with pictures.

## Playing

The latest release is [v0.56](https://github.com/mtklein/ot6/releases/tag/v0.56).
`main` is v0.57 in development.

You need a Final Fantasy III (USA) 1.0 ROM with SHA-1
`4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7`. Each release has a BPS patch for
it.

- **Emulator or patcher.** Unzip `ot6-vX.Y.zip`. Put
  `Final Fantasy III (USA).bps` beside the ROM and open the ROM. Mesen, bsnes,
  Snes9x and other compatible emulators apply the patch without changing the
  ROM. Otherwise, apply the patch with a BPS patcher such as Flips or beat.
- **Android.** Install `ot6-vX.Y.apk` (OT6 Patcher) and select the folder
  that holds the ROM. It finds the ROM, applies the patch and writes
  `OT6.sfc` beside it. After an update it does this again.

The zip also has a `saves` folder: saves at points through the story. The
[player's guide](docs/PLAYING.md#saves) says how to use one.

### Saves from an earlier release

- Saves from v0.28 and later load in this release. A save made in a newer
  release is not meant to load in an older one.
- A save from before v0.44 starts with no Esper ranks or Magic Points.
- A save from before v0.51 keeps the weaknesses you had found, shown as the
  six weapon types. A few early enemies lose one; hit them to find it again.
- If Celes is past level 13 in your save, she has Break when you load it,
  and keeps the Imp spell she had learned.

## Building

Put `Final Fantasy III (USA).sfc` (SHA-1
`4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7`) in the repository root, then run
`python3 configure.py` and `ninja`. See [the tooling guide](docs/TOOLING.md).

## Contributing

- [AGENTS.md](AGENTS.md): how to commit, push and share machines.
- [docs/TESTING.md](docs/TESTING.md): what counts as play and as evidence.
- [docs/guidelines.md](docs/guidelines.md): standing guidance on playing,
  designing, testing and releasing.
- [docs/DESIGN.md](docs/DESIGN.md): the design, with the documents in
  [docs/design](docs/design) for each part.
- [docs/TOOLING.md](docs/TOOLING.md): tools, builds and the Android patcher.
- [docs/release-notes-next.md](docs/release-notes-next.md): player-facing
  notes for the next release.

## License

OT6 code is MIT licensed. See [LICENSE](LICENSE). The FF6 disassembly, built
ROM, and release patch are GPL v3.
