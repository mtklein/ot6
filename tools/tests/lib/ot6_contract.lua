-- ot6_contract.lua -- shared entry/exit contracts for SRAM checkpoint
-- boundaries: the step into a boundary asserts a contract as its exit
-- contract, the step out of the boundary asserts the same table as its
-- entry contract.
--
-- Like lib/ot6_field.lua, this file is not a standalone module: lib/compose.py
-- inlines it as a third chunk after the battle core and the nav half, invoking
-- it with the core's module table (the `local M = ...` below).
--
-- A contract failure names what differed: every field is read, every
-- mismatch is logged as its own "CONTRACT DIFF" line (expected vs read, per
-- field), and the final error carries all of them.
--
-- What a contract can declare (all fields optional):
--   slot     = 3                          -- SRAM $307ff0 last-saved slot, 1..3
--   world    = { x = 137, y = 203 }       -- on the world map at this tile
--                (map = 1 in the table for the World of Ruin; 0 by default)
--   field    = { map = 270, x = 25, y = 10 }  -- on this field map at this tile
--                (a save-point boundary: where a cold Continue of the
--                boundary's checkpoint puts the party, which is the save
--                tile itself)
--   switches = { { id, 0|1, "what" }, ... }   -- story switches $1E80 bits
--   party    = { size = N,                -- count of $1850 party assignments
--                members = { { charId, "NAME" }, ... } }  -- each in party 1
--   ram      = { { addr, mask, byte, "what" }, ... }  -- masked WRAM bytes,
--                for field facts that are not switches (e.g. $1A69 espers)
--   items    = { { itemId, 0|1, "name" }, ... }  -- inventory presence
--                (1) or absence (0): the item id appears in the $1869 list
--                with a nonzero $1969 count. Checks presence rather than
--                slot position, since give_item appends to the first free
--                slot.
--   sram     = { { snesAddr, byte, "what" }, ... }  -- OT6 persistent state,
--                read via emu.memType.snesMemory (bank $31 = the codex bank)
--
-- The pre-boot half, which refuses a checkpoint whose manifest.json
-- persistent_layout the step does not declare support for, lives in
-- lib/sram_checkpoint.py, keyed off the step's "OT6_CHECKPOINT_LAYOUT:"
-- marker comment.  This file is the in-emulator half, covering the case
-- where the checkpoint loaded but its content is not what the step declared.

local M = ...
assert(type(M) == "table",
  "ot6_contract.lua is inlined by lib/compose.py after lib/ot6.lua and "
  .. "lib/ot6_field.lua; it cannot be loaded on its own")

-- ------------------------------------------------------------ the registry --

M.contracts = {}

-- ---- the cuts in the World of Balance chain (tools/tests/savestate_graph.py,
-- prev= with checkpoint=).  The leg before each saves there and asserts the
-- table as its exit (M.saveAtCheckpoint); the leg after Continues it and
-- asserts it as its entry (M.bootCheckpoint).  Each names where the save
-- is, who is in the party, and the story switches the next leg is
-- written against.

-- world-narshe-v1: the World of Balance outside Narshe's south gate, the
-- first world tile (gen_worldmap); gen_figaro walks to Figaro from here.
M.contracts["world-narshe-v1"] = {
  slot = 3,
  world = { x = 84, y = 34 },
  switches = {
    { 0x010B, 1, "the Figaro gate trigger is live" },
    { 0x012E, 1, "the mines' collapse chain has run" },
  },
  party = {
    size = 2,
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
    },
  },
}

-- world-figaro-v1: the Figaro desert where the chapter's chocobo sets the
-- party down (gen_edgar); gen_kolts walks to the South Figaro cave.
M.contracts["world-figaro-v1"] = {
  slot = 3,
  world = { x = 65, y = 77 },     -- where the chocobo lands
  switches = {
    { 0x0108, 1, "the cave guards recognise EDGAR" },
    { 0x001A, 0, "the Lete River not yet run (the cave's map-73 copy)" },
  },
  party = {
    size = 3,
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR" },
    },
  },
}

-- kolts-summit-v1: Mt. Kolts's summit save point, map 103 (57,8), before
-- VARGAS (gen_kolts); gen_vargas walks to his ledge.
M.contracts["kolts-summit-v1"] = {
  slot = 3,
  field = { map = 103, x = 57, y = 8 },
  switches = {
    { 0x010A, 0, "VARGAS has not appeared" },
  },
  party = {
    size = 3,
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR" },
    },
  },
  items = {
    { 0xA4, 1, "BioBlaster" },
    { 0xA3, 1, "NoiseBlaster" },
    { 0xAA, 1, "AutoCrossbow" },
  },
}

-- The scenario hub (map 9): three saves at its save point (8,6), one per
-- scenario still to play.  The hub reduces the party to the SCENARIO_MOG
-- cursor (char 13) and shows one NPC per scenario not yet done.
M.contracts["hub-v1"] = {
  slot = 3,
  field = { map = 9, x = 8, y = 6 },
  switches = {
    { 0x001A, 1, "the Lete River was run" },
    { 0x001E, 0, "LOCKE's scenario not done" },
    { 0x0044, 0, "SABIN's scenario not done" },
    { 0x0021, 0, "TERRA/BANON's scenario not done" },
  },
  party = { size = 1, members = { { 0x0D, "SCENARIO_MOG" } } },
}

-- locke-done-v1: back at the hub after TunnelArmr (gen_tunnelarmr), before
-- gen_sabin_world picks SABIN.
M.contracts["locke-done-v1"] = {
  slot = 3,
  field = { map = 9, x = 8, y = 6 },
  switches = {
    { 0x001E, 1, "LOCKE's scenario done" },
    { 0x0044, 0, "SABIN's scenario not done" },
    { 0x0021, 0, "TERRA/BANON's scenario not done" },
  },
  party = { size = 1, members = { { 0x0D, "SCENARIO_MOG" } } },
}

-- sabin-done-v1: back at the hub after the Nikeah ferry (gen_sabin_trench),
-- before gen_rapids picks TERRA.
M.contracts["sabin-done-v1"] = {
  slot = 3,
  field = { map = 9, x = 8, y = 6 },
  switches = {
    { 0x001E, 1, "LOCKE's scenario done" },
    { 0x0044, 1, "SABIN's scenario done" },
    { 0x0021, 0, "TERRA/BANON's scenario not done" },
  },
  party = { size = 1, members = { { 0x0D, "SCENARIO_MOG" } } },
}

-- falls-done-v1: the World of Balance past the Veldt shore where Baren
-- Falls washes the party up (gen_sabin_falls); gen_sabin_gau walks to
-- Mobliz and the Veldt.
M.contracts["falls-done-v1"] = {
  slot = 3,
  world = { x = 192, y = 105 },   -- the parent tile the route last pushed
  switches = {
    { 0x003B, 1, "the Phantom Train is behind the party" },
    { 0x003F, 1, "GAU met and named" },
    { 0x0044, 0, "SABIN's scenario not done" },
  },
  party = {
    size = 2,
    members = {
      { 0x05, "SABIN" },
      { 0x02, "CYAN" },
    },
  },
}

-- kefka-won-v1: the World of Balance outside Narshe's south gate after the
-- Battle for Narshe and the town's item shop (gen_kefka_won);
-- gen_zozo1_submerge walks to Figaro Castle.
M.contracts["kefka-won-v1"] = {
  slot = 3,
  world = { x = 84, y = 34 },
  switches = {
    { 0x0139, 1, "the Battle for Narshe won" },
    { 0x010B, 1, "Figaro Castle parked EAST" },
    { 0x0048, 1, "the engine-room attendant will offer the ride" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x06, "CELES" },
      { 0x04, "EDGAR" },
      { 0x05, "SABIN" },
    },
  },
}

-- zozo-outside-v1: the World of Balance one tile above Zozo's entrance
-- (22,92), the grind done and Jidoor's shop visited (gen_zozo2_arrival);
-- gen_zozo4_dadaluma walks in.
M.contracts["zozo-outside-v1"] = {
  slot = 3,
  world = { x = 22, y = 91 },
  switches = {
    { 0x010C, 1, "Figaro Castle parked WEST" },
    { 0x034A, 1, "the gentleman waits in Zozo" },
    { 0x0053, 0, "the Ramuh scene has not run" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x06, "CELES" },
      { 0x04, "EDGAR" },
      { 0x05, "SABIN" },
    },
  },
}

-- camp-escaped-v1: the World of Balance after the Magitek escape from the
-- Imperial Camp (gen_sabin_magitek), before gen_sabin_forest walks into
-- the Phantom Forest.
M.contracts["camp-escaped-v1"] = {
  slot = 3,
  world = { x = 179, y = 71 },
  switches = {
    { 0x0037, 1, "the Magitek escape is done" },
    { 0x0044, 0, "SABIN's scenario not done" },
  },
  party = {
    size = 3,
    members = {
      { 0x05, "SABIN" },
      { 0x02, "CYAN" },
      { 0x03, "SHADOW" },
    },
  },
}

-- post-opera-v1: world save at (137,203), slot 3, party LOCKE CELES SABIN
-- EDGAR.  Entry contract for gen_vector_entry (step A->B of the save-point
-- boundary sequence lettered in tools/tests/savestate_graph.py); the exit
-- contract of whatever step cuts this checkpoint is this same table.
--
-- Counting the $1850 entries catches a chain that loses (or never gains) a
-- member, which a story-switch or map-id check alone cannot detect.
M.contracts["post-opera-v1"] = {
  slot = 3,                       -- Continue loaded save slot 3 ($307ff0)
  world = { x = 137, y = 203 },   -- one step west of the Albrook gate
  switches = {
    { 0x034b, 0, "Ultros 2 cleared" },
    { 0x005d, 1, "Setzer bargain complete" },
    { 0x005e, 1, "Blackjack arrival complete" },
    { 0x0246, 0, "Blackjack is active airship" },
    { 0x0079, 0, "CLEAR -- the Vector trigger loads map 242, not 253" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x06, "CELES" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x04, "EDGAR (pierce+Tools)" },
    },
  },
  -- OT6 persistent state: the slot-3 codex page in SRAM bank $31
  -- (ff6/src/battle/ot6_codex.asm; page base $316800 = slot 3).  The bank-31
  -- window's only nonzero bytes are the page magics; the chain has earned
  -- zero codex rows by this point.
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex row (ULTROS2; measured EMPTY, unseeded)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex row (ULTROS2; the opera's fight revealed what its party chips him with: of his Sword|Ranged row (#566) only EDGAR's AutoCrossbow keys him -- LOCKE's daggers, EDGAR's pike and SABIN's knuckles do not; through v0.50 slash|pierce, 0x03)" },
  },
}

-- The Vector-area SRAM checkpoints B-E (the A-F save-point boundary sequence
-- is lettered in tools/tests/savestate_graph.py).
--  * field = the save tile itself: a cold Continue of the checkpoint puts
--    the party exactly there, and the step into the boundary walks onto the
--    same tile to assert its exit.
--  * The area's canonical four are LOCKE CELES SABIN EDGAR until the tube
--    room takes CELES ($02F6=0, event_main.asm:96157); D and E count three
--    and pin $02F6=0.
--  * ram $1A69 is the give_genju receipt (field/event.asm:3238): magicite
--    ownership is a byte rather than a switch.
--  * sram carries the same four bank-$31 checks as post-opera-v1, seeded by
--    the checkpoint generators before their real Save UI drive; a step that
--    boots from a savestate instead sees whatever codex its fixture embeds
--    (battery SRAM rides Mesen savestates; lib/ot6.lua's loadState note).
--    The pre-save exit check below (assertExitContractPreSave) is what the
--    step into a boundary uses because of that.

M.contracts["mrf-save-room-v1"] = {
  slot = 3,
  field = { map = 270, x = 25, y = 10 },   -- the vanilla save room off the alcove
  switches = {
    { 0x01F0, 0, "the sympathizer's distraction flag is CLEAR (§5 A->B exit)" },
    { 0x005F, 1, "Kefka's esper-drain scene has run" },
    { 0x0060, 0, "battle 70 (Ifrit/Shiva) is still ahead" },
    { 0x0646, 1, "the dying Ifrit/Shiva pair still stands on the doors" },
    { 0x0273, 0, "the alcove is not locked (post-fight flag clear)" },
    { 0x0068, 0, "the tube-room set piece is ahead" },
    { 0x0069, 0, "the factory escape has not happened" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x06, "CELES" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x04, "EDGAR (pierce+Tools)" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x01, "RAMUH owned, IFRIT+SHIVA not yet ($1A69 & 7)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

M.contracts["n024-entry-save-v1"] = {
  slot = 3,
  field = { map = 273, x = 26, y = 53 },   -- save point before 024
  switches = {
    { 0x0649, 1, "NUMBER 024 still stands on {25,51} (§5 B->C exit)" },
    { 0x0060, 1, "battle 70 won" },
    { 0x0646, 0, "the dying espers are gone -- the hand-off completed" },
    { 0x0632, 1, "the standing save-sparkle switch (the 273 sparkle rides it)" },
    { 0x0068, 0, "the tube-room set piece is ahead" },
    { 0x02F6, 1, "CELES is still in the roster" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x06, "CELES" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x04, "EDGAR (pierce+Tools)" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA owned -- both magicite (§5)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

M.contracts["minecart-platform-v1"] = {
  slot = 3,
  field = { map = 272, x = 3, y = 55 },    -- the vanilla platform save point
  switches = {
    { 0x0068, 1, "the tube-room set piece has run (§5 C->D exit)" },
    { 0x02F6, 0, "CELES left the roster in the tube room" },
    { 0x0644, 1, "CID is on the platform" },
    { 0x02BC, 0, "`cutscene TRAIN` has not run" },
    { 0x0069, 0, "the escape has not happened" },
  },
  party = {
    size = 3,
    members = {
      { 0x01, "LOCKE" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x04, "EDGAR (pierce+Tools)" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA still owned" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

M.contracts["vector-escape-v1"] = {
  slot = 3,
  field = { map = 240, x = 58, y = 7 },    -- the escape-map save point ($06AE)
  switches = {
    { 0x0069, 1, "the escape happened -- 262 (28,9) now exits to 240 (§5 D->E)" },
    { 0x0666, 1, "escape-scene flag" },
    { 0x06AE, 1, "the 240 (58,7) save-point sparkle is revealed" },
    { 0x006B, 0, "the Setzer reunion is still ahead" },
    { 0x02BC, 0, "`cutscene TRAIN` flag cleared by the escape" },
  },
  party = {
    size = 3,
    members = {
      { 0x01, "LOCKE" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x04, "EDGAR (pierce+Tools)" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA still owned" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- terra-returned-v1: boundary F, the v0.6 stop line (§5), a world SRAM save
-- one takeoff after Terra's return, aboard the grounded Blackjack on the
-- plain south of Zozo.  Saving from the grounded ship is legal ($0201 bit7 =
-- $80; airborne it is $00).  TERRA is available again ($02F0=1) and the
-- active party is LOCKE EDGAR SABIN SETZER.  CELES remains gone ($02F6=0)
-- until her later WoB beat.
M.contracts["terra-returned-v1"] = {
  slot = 3,
  -- Position is pinned through the module-stable save-block cells rather
  -- than worldX/worldY: this boundary's exit is asserted with the save menu
  -- still open, and the menu module overlays $e0/$e2.  $1f60/$1f61 are the
  -- world-position cells the save itself records; $1f65 bit5 is the airship
  -- flag of $1f64.
  ram = {
    { 0x1f60, 0xFF, 24, "world x (save-block cell $1f60): the grounded Blackjack" },
    { 0x1f61, 0xFF, 121, "world y (save-block cell $1f61): south of Zozo" },
    { 0x1f65, 0x20, 0x20, "aboard the airship ($1f64 bit13)" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  switches = {
    { 0x02F0, 1, "TERRA is available again (the v0.6 stop line, §6b)" },
    { 0x0070, 1, "the Blackjack party-swap room is armed" },
    { 0x016F, 1, "the tutorial tail ran (event_main.asm:25671)" },
    { 0x006B, 1, "the Setzer reunion played" },
    { 0x02F9, 1, "SETZER is available" },
    { 0x02F6, 0, "CELES is still out of the roster" },
    { 0x0069, 1, "the factory escape stands" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR (pierce+Tools)" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x09, "SETZER" },
    },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- ===================== the v0.7 Sealed Gate area ==========================
-- Position is pinned through $1f60/$1f61 rather than worldX/worldY.  Both
-- v0.7 boundaries are asserted as exit contracts with the save menu still
-- open, and the menu module overlays $e0/$e2.  $1f60/$1f61 are the
-- world-position cells the save block itself records, stable in every
-- module context, and a cold Continue seeds $e0/$e2 from them (world/init.asm
-- ReloadMap tail), so both ends of the boundary compare the same two bytes.

-- narshe-mission-v1: boundary G.  A world SRAM save at the Narshe exit
-- spawn, world (84,34), taken on foot with the Blackjack parked one tile
-- south at (84,36).  $0076=1: the mission meeting on map 30 has run
-- (event_main.asm:94170) and the ten Imperial-Base soldier NPCs have been
-- withdrawn ($045E-$0467=0), which opens the base entrance for step G->H.
--
-- The party is still the v0.6 four.  Terra is available ($02F0=1) but not
-- active: seating her is step G->H's first act (the Blackjack swap room).
M.contracts["narshe-mission-v1"] = {
  slot = 3,
  world = { x = 84, y = 34 },     -- the Narshe exit spawn (the save tile; bootCheckpoint's boundary)
  ram = {
    { 0x1f60, 0xFF, 84, "world x (save-block cell $1f60): the Narshe exit spawn" },
    { 0x1f61, 0xFF, 34, "world y (save-block cell $1f61)" },
    -- the parked Blackjack rides its own save cells, two south of the party
    { 0x1f62, 0xFF, 84, "parked Blackjack x (save-block cell $1f62)" },
    { 0x1f63, 0xFF, 36, "parked Blackjack y (save-block cell $1f63)" },
    { 0x11FA, 0x03, 0x00, "ON FOOT (not aboard a vehicle)" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  switches = {
    { 0x0076, 1, "the Narshe mission meeting has run (event_main.asm:94170)" },
    { 0x064E, 1, "the meeting-scene flag" },
    { 0x045E, 0, "the Imperial-Base soldiers were withdrawn (:94171-94180)" },
    { 0x0079, 0, "CLEAR -- the Sealed Gate scene is still ahead" },
    { 0x02F0, 1, "TERRA is available (she is seated in step G->H, not here)" },
    { 0x0070, 1, "the Blackjack party-swap room is armed" },
    { 0x02F9, 1, "SETZER is available" },
    { 0x02F6, 0, "CELES is still out of the roster" },
    { 0x007A, 0, "CLEAR -- the airship still flies" },
    { 0x0242, 0, "CLEAR -- the base entrance has not gone silent" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR (pierce+Tools)" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x09, "SETZER" },
    },
  },
  -- #349: the Sealed Gate cave ahead holds the walked WoB route's one
  -- Zombie pool (Zombone, maps 384/385) and no counter sells a cure
  -- between Jidoor and the cave (Nikeah's 15 has none), so the step G->H
  -- leaves with the Zombie cure gen_narshe_mission's Jidoor stop bought.
  items = {
    { 0xF1, 1, "Revivify (the Zombie cure for the cave's Zombones, #349)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- water-rondo-v1: the World of Balance detour that teaches MOG Water Rondo
-- (#428, gen_water_rondo): the Lone Wolf chase resolved in MOG's favour
-- ($02FA, $029F; the Gold Hairpin given up), the Nikeah chocobo to Barren
-- Falls, the leap to the Veldt, the Serpent Trench dive from Crescent
-- Mountain with MOG in the party, and back at Nikeah.  A world save on
-- foot on the Blackjack's tile outside Nikeah, (116,61).  The step G->H
-- state is otherwise narshe-mission-v1's: TERRA is seated next, in the
-- swap room.
M.contracts["water-rondo-v1"] = {
  slot = 3,
  world = { map = 0, x = 116, y = 61 },
  ram = {
    { 0x1f62, 0xFF, 116, "the Blackjack parked at x 116 (save-block cell $1f62)" },
    { 0x1f63, 0xFF, 61, "the Blackjack parked at y 61 (save-block cell $1f63)" },
    { 0x11FA, 0x03, 0x00, "ON FOOT (not aboard a vehicle)" },
    { 0x1D4C, 0x20, 0x20, "MOG knows Water Rondo ($1D4C bit 5), learned in the trench" },
  },
  switches = {
    { 0x02FA, 1, "MOG is available (_ccd5df)" },
    { 0x029F, 1, "MOG met in the World of Balance (the WoR meeting reads it, _cc396c)" },
    { 0x023F, 1, "the Lone Wolf chase is over (_ccd52d)" },
    { 0x0076, 1, "the Narshe mission meeting has run (event_main.asm:94170)" },
    { 0x045E, 0, "the Imperial-Base soldiers were withdrawn (:94171-94180)" },
    { 0x0079, 0, "CLEAR -- the Sealed Gate scene is still ahead" },
    { 0x02F0, 1, "TERRA is available (she is seated in step G->H)" },
    { 0x0070, 1, "the Blackjack party-swap room is armed" },
    { 0x02F9, 1, "SETZER is available" },
    { 0x007A, 0, "CLEAR -- the airship still flies" },
  },
  party = {
    size = 4,
    members = {
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR (pierce+Tools)" },
      { 0x05, "SABIN (bludgeon)" },
      { 0x0A, "MOG" },
    },
  },
  items = {
    { 0xF1, 1, "Revivify (the Zombie cure for the cave's Zombones, #349)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- gate-cave-save-v1: boundary H, the vanilla save point on map 386 at
-- (74,53), the only interior save in the v0.7 area, reached off map 384
-- (64,10).  The 385 timed-floor crossing is handled by lib/ot6_field.lua's
-- M.phaseWalk (the rewrite-window mechanism).
--
-- The Imperial Base entrance refuses passage to any party without TERRA in
-- the active four (_cb25d6, event_main.asm:44004-44016) and returns it to
-- world (164,194), so the roster is asserted member by member and counted,
-- and SETZER's absence is asserted too since he is the one the swap benched.
M.contracts["gate-cave-save-v1"] = {
  slot = 3,
  field = { map = 386, x = 74, y = 53 },   -- the vanilla save point
  switches = {
    { 0x0076, 1, "the Narshe mission meeting still stands (the G->H entry)" },
    { 0x0172, 1, "the base's 'No Imperial soldiers…' beat has played" },
    { 0x0173, 1, "the (62,11) switch stands -- 384's save-room door is open" },
    { 0x0079, 0, "CLEAR -- the Sealed Gate scene is still ahead" },
    { 0x0242, 0, "CLEAR -- the base entrance has not gone silent" },
    { 0x007A, 0, "CLEAR -- the airship still flies (the crash is step H->I)" },
    { 0x02F0, 1, "TERRA is available" },
    { 0x02F6, 0, "CELES is still out of the roster" },
  },
  party = {
    size = 4,
    members = {
      { 0x00, "TERRA (the base entrance's hard gate)" },
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR (pierce+Tools)" },
      { 0x05, "SABIN (bludgeon)" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- vector-crash-v1: boundary I, the crash-site world SRAM save.  The party
-- stands on the dead Blackjack's world tile (83,238), on foot, because that
-- is where the map-7 hatch (_caf4b1) drops them after the crash.
--
-- $007A=1 and $0246=0: the airship is dead, and every later step plans
-- around it.  The wreck's cells $1F62/63 still read (83,238), so the ship
-- has a position even though it cannot be flown.  The party is still the
-- gate four (TERRA LOCKE EDGAR SABIN, SETZER benched by the G->H swap):
-- battle_event $15 rewrites only the on-screen roster for the deck scene,
-- and the field party comes back intact.
M.contracts["vector-crash-v1"] = {
  slot = 3,
  ram = {
    { 0x1f60, 0xFF, 83, "world x (save-block cell $1f60): the crash site" },
    { 0x1f61, 0xFF, 238, "world y (save-block cell $1f61): on the wreck tile" },
    { 0x1f62, 0xFF, 83, "dead Blackjack x (save-block cell $1f62)" },
    { 0x1f63, 0xFF, 238, "dead Blackjack y (save-block cell $1f63)" },
    { 0x11FA, 0x03, 0x00, "ON FOOT (the wreck is scenery, not a vehicle)" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  switches = {
    { 0x0079, 1, "the Sealed Gate scene ran (event_main.asm:46316)" },
    { 0x0471, 1, "the gate-scene tail flag (:46313)" },
    { 0x007A, 1, "THE AIRSHIP IS DEAD (:44451) -- no step after I may fly" },
    { 0x007B, 1, "Vector's soldier machinery stands down (:44453)" },
    { 0x01BA, 1, "the crash flag (:44452)" },
    { 0x0242, 1, "the base entrance went silent forever (:44351)" },
    { 0x0246, 0, "no active airship" },
    { 0x0172, 1, "the base's no-soldiers beat stands" },
    { 0x0173, 1, "384's save-room door switch (persistent) stands" },
    { 0x0174, 1, "384's x=76 column switch (persistent) -- the traverse ran" },
    { 0x0076, 1, "the Narshe mission meeting stands" },
    { 0x02F0, 1, "TERRA is available" },
    { 0x02F6, 0, "CELES is still out of the roster" },
  },
  party = {
    size = 4,
    members = {
      { 0x00, "TERRA (still the gate four -- the deck scene never leaks)" },
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR (pierce+Tools)" },
      { 0x05, "SABIN (bludgeon)" },
    },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- banquet-done-v1: boundary J, the post-banquet world SRAM save, cut at the
-- Vector world exit's landing tile (120,188), the first world tile after the
-- banquet block.
--
-- The banquet tail forces the active party to TERRA+LOCKE and rewrites
-- availability wholesale (event_main.asm:99058-99067, :99079-99101).  The
-- >=67 tier holds across the whole playable chain from this boundary on: all
-- three reward switches pay and neither reward item does (var0 itself is
-- zeroed by the messenger), and the Doma / South Figaro world-state flips
-- carry into every later step.
M.contracts["banquet-done-v1"] = {
  slot = 3,
  world = { x = 120, y = 188 },   -- the Vector exit (the save tile; bootCheckpoint's boundary)
  ram = {
    { 0x1f60, 0xFF, 120, "world x (save-block cell $1f60): the Vector exit" },
    { 0x1f61, 0xFF, 188, "world y (save-block cell $1f61)" },
    { 0x1f62, 0xFF, 83, "dead Blackjack x -- the wreck never moves" },
    { 0x1f63, 0xFF, 238, "dead Blackjack y" },
    { 0x11FA, 0x03, 0x00, "ON FOOT" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
    { 0x1fc2, 0xFF, 0x00, "score var 0 lo zeroed by the messenger (:99261)" },
    { 0x1fc3, 0xFF, 0x00, "score var 0 hi zeroed" },
  },
  switches = {
    { 0x0238, 1, "the messenger paid -- the banquet block is CLOSED (:99262)" },
    { 0x007D, 1, "the banquet tail ran -- Albrook's port stands down (:99133)" },
    { 0x0276, 1, "South Figaro withdrawal (always paid)" },
    { 0x0277, 1, "Doma withdrawal (>=50 -- the tier receipt starts here)" },
    { 0x0278, 1, "Imperial-base weapons unlock (>=67)" },
    { 0x0512, 0, "cleared with the Doma withdrawal (:99228)" },
    { 0x0079, 1, "the Sealed Gate scene stands" },
    { 0x007A, 1, "the airship is still dead -- J->K is on foot and by boat" },
    { 0x007B, 1, "Vector's soldier machinery stands down" },
    { 0x0242, 1, "the base entrance is silent" },
    { 0x0246, 0, "no active airship" },
    -- the forced availability rewrite (:99058-99067), pinned wholesale
    { 0x02F0, 1, "TERRA available (forced)" },
    { 0x02F1, 1, "LOCKE available (forced)" },
    { 0x02F2, 1, "CYAN available (forced)" },
    { 0x02F4, 1, "EDGAR available (forced; benched + stripped)" },
    { 0x02F5, 1, "SABIN available (forced; benched + stripped)" },
    { 0x02F9, 1, "SETZER available (forced; benched + stripped)" },
    { 0x02F6, 0, "CELES unavailable until the Albrook pier" },
    { 0x02F3, 0, "SHADOW unavailable until the Crescent landing" },
    { 0x02F7, 0, "STRAGO unavailable" },
    { 0x02F8, 0, "RELM unavailable" },
  },
  party = {
    size = 2,
    members = {
      { 0x00, "TERRA (the envoy)" },
      { 0x01, "LOCKE (the escort)" },
    },
  },
  -- The tier is checked both ways: the >=67 tier ships, so the base-weapons
  -- unlock pays and the two higher rewards do not.
  items = {
    { 0xE5, 0, "Tintinabar -- the >=77 reward, NOT earned at this tier" },
    { 0xDF, 0, "Charm Bangle -- the >=90 reward, NOT earned at this tier" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- crescent-landing-v1: boundary K, a world SRAM save on the Crescent Island
-- landing tile (232,150), where the voyage's landing sail puts the party
-- (event_main.asm:69188), on foot and controllable.
--
-- SHADOW joins at the landing (`char_party SHADOW, 1` + `$02F3=1` +
-- `norm_lvl`, :69154-69163), so the roster is TERRA LOCKE SHADOW.  The
-- airship stays dead ($007A=1, $0246=0) and the wreck's save cells still
-- read the crash site.
--
-- $02FB: GAU stays available.  The port trigger's guard
-- (`set_case PARTY_CHARS`, :67906) reads the char objects' party fields
-- (EventCmd_de, ff6/src/field/event.asm:4308-4348); the banquet tail forced
-- the party to TERRA+LOCKE with `char_party GAU, 0` (:99089), and no script
-- between the banquet and the pier ever puts GAU back in party 1, so the
-- refusal at :67906 cannot fire on this chain.
M.contracts["crescent-landing-v1"] = {
  slot = 3,
  ram = {
    { 0x1f60, 0xFF, 232, "world x (save-block cell $1f60): the Crescent landing" },
    { 0x1f61, 0xFF, 150, "world y (save-block cell $1f61)" },
    { 0x1f62, 0xFF, 83, "dead Blackjack x -- the wreck never moves" },
    { 0x1f63, 0xFF, 238, "dead Blackjack y" },
    { 0x11FA, 0x03, 0x00, "ON FOOT" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  switches = {
    { 0x007D, 1, "the banquet tail stands -- the port opened (:99133)" },
    { 0x0083, 1, "'Right...let's go' -- the voyage began (:68379)" },
    { 0x0086, 1, "the second sail arrived (:69018)" },
    { 0x0089, 1, "Leo's split briefing was given (:69030)" },
    { 0x0087, 1, "the Albrook night was slept (:91497)" },
    { 0x0084, 1, "the night window opened (:68350; no writer ever clears it)" },
    { 0x0085, 1, "the night window opened (:68351; no writer ever clears it)" },
    { 0x0079, 1, "the Sealed Gate scene stands" },
    { 0x007A, 1, "THE AIRSHIP IS STILL DEAD -- v0.8 is on foot" },
    { 0x0246, 0, "no active airship" },
    { 0x02F3, 1, "SHADOW available -- joined at the landing (:69160)" },
    { 0x02E3, 1, "SHADOW initialized (:69158)" },
    { 0x02F6, 0, "CELES still out of the roster (no writer in the voyage)" },
    { 0x02FB, 1, "GAU still available -- the port refusal cannot fire on "
      .. "this chain (see the header note; corrects the survey)" },
    { 0x009D, 0, "the v0.8 area tail is ahead (:77992)" },
  },
  party = {
    size = 3,                     -- TERRA LOCKE SHADOW
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x03, "SHADOW (joined at the landing)" },
    },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- thamasa-night-v1: checkpoint L, a world SRAM save just outside Thamasa on
-- the same south long-entrance strip the town was entered through
-- (long_entrance.dat map-343 block, src (19,48) len 6, landing world
-- (249,128)).  NOT the Memento Ring: map 349's "upstairs" is WoR
-- Gungho/Ebot's Rock content sharing the map id, not reachable from the WoB
-- house's ground floor.
--
-- $008D=1 (Strago engaged) is set at Strago's FIRST line.  It does NOT mean
-- the scene, the fire, or the join have happened: $008E (fire) and $0090
-- (FlameEater down) are asserted clear, and the roster is unchanged from K
-- (Strago's `char_party` join is segment 3, past the burning house).
M.contracts["thamasa-night-v1"] = {
  slot = 3,
  ram = {
    -- the south exit lands the party back on the same staging tile the town
    -- was approached from (249,128), not the long_entrance.dat DestX/DestY
    -- (250,129) -- that record's dest is read at the map edge, one tile
    -- short of where a held press actually releases control on the world map.
    { 0x1f60, 0xFF, 249, "world x (save-block cell $1f60): outside Thamasa" },
    { 0x1f61, 0xFF, 128, "world y (save-block cell $1f61)" },
    { 0x1f62, 0xFF, 83, "dead Blackjack x -- the wreck never moves" },
    { 0x1f63, 0xFF, 238, "dead Blackjack y" },
    { 0x11FA, 0x03, 0x00, "ON FOOT" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  switches = {
    { 0x008D, 1, "Strago engaged (:69854) -- NOT scene-complete, see header" },
    { 0x008E, 0, "no fire yet (:70635)" },
    { 0x0090, 0, "FlameEater not fought (:72129)" },
    { 0x02E7, 0, "Strago not yet joined (:71796, segment 3)" },
    { 0x02F7, 0, "Strago not yet available (:71797, segment 3)" },
    { 0x007A, 1, "the airship is still dead -- v0.13 is on foot" },
    { 0x0246, 0, "no active airship" },
    { 0x02F3, 1, "SHADOW available -- unchanged since K (:69160)" },
    { 0x02E3, 1, "SHADOW initialized (:69158)" },
    { 0x02FB, 1, "GAU still available (unchanged since K)" },
    { 0x009D, 0, "the v0.13 area tail is ahead (:77992)" },
  },
  party = {
    size = 3,                     -- TERRA LOCKE SHADOW
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x03, "SHADOW" },
    },
  },
  items = {
    { 0xFB, 1, "Echo Screen -- town chest bit 246" },
    { 0xF8, 1, "Green Cherry -- town chest bit 247" },
    { 0xF4, 1, "Soft -- town chest bit 248" },
    { 0xF3, 1, "Eyedrop -- town chest bit 249" },
    { 0xF0, 1, "Fenix Down -- town chest bit 250" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- fire-out-v1: checkpoint M, a world SRAM save outside Thamasa on the same
-- south long-entrance strip as L (world (249,128), same staging tile).
--
-- $0090/$0091/$0092: FlameEater beaten, the morning-after resolved, Shadow's
-- goodbye played.  $008D stays 1 (unchanged since L); $008E (the fire) is
-- deliberately NOT asserted either way -- town 343's burning retile is gated
-- `$008E && !$0090` (thamasa-route.md hazard 4), so once $0090=1 the raw
-- value of $008E no longer describes what the player sees.
M.contracts["fire-out-v1"] = {
  slot = 3,
  ram = {
    { 0x1f60, 0xFF, 249, "world x (save-block cell $1f60): outside Thamasa" },
    { 0x1f61, 0xFF, 128, "world y (save-block cell $1f61)" },
    { 0x1f62, 0xFF, 83, "dead Blackjack x -- the wreck never moves" },
    { 0x1f63, 0xFF, 238, "dead Blackjack y" },
    { 0x11FA, 0x03, 0x00, "ON FOOT" },
    { 0x11F3, 0xFF, 0x00, "not forced aboard the airship" },
  },
  switches = {
    { 0x008D, 1, "Strago engaged (unchanged since L)" },
    { 0x0090, 1, "FlameEater beaten (:72129)" },
    { 0x0091, 1, "the morning-after resolved (:73000)" },
    { 0x0092, 1, "Shadow's goodbye played (:73302)" },
    { 0x02E7, 1, "STRAGO joined (:71796)" },
    { 0x02F7, 1, "STRAGO available (:71797)" },
    { 0x02F3, 0, "SHADOW unavailable (left at the inn night, :70653)" },
    { 0x007A, 1, "the airship is still dead -- v0.13 is on foot" },
    { 0x0246, 0, "no active airship" },
    { 0x009D, 0, "the v0.13 area tail is ahead (:77992)" },
  },
  party = {
    size = 3,                     -- TERRA LOCKE STRAGO; SHADOW is gone
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x07, "STRAGO" },
    },
  },
  items = {
    { 0xFB, 1, "Echo Screen -- town chest bit 246 (carried from L)" },
    { 0xF8, 1, "Green Cherry -- town chest bit 247 (carried from L)" },
    { 0xF4, 1, "Soft -- town chest bit 248 (carried from L)" },
    { 0xF3, 1, "Eyedrop -- town chest bit 249 (carried from L)" },
    { 0xF0, 1, "Fenix Down -- town chest bit 250 (carried from L)" },
    { 0x35, 1, "Fire Rod -- map 351 chest bit 104" },
    -- worn by STRAGO ($07), not sitting in the bag. it[4]=0x07 allows either.
    { 0x36, 1, "Ice Rod -- map 351 chest bit 105", 0x07 },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- esper-mtn-save-v1: checkpoint N, the vanilla save point on the mountain
-- exterior at map 375 (8,44), seven tiles east of the 371 west door (2,45).
-- A FIELD save-point boundary: a cold Continue of the captured battery puts
-- the party on the save tile itself.
--
-- The roster is unchanged from M (TERRA LOCKE STRAGO; SHADOW gone), and this
-- boundary sits BEFORE the statues: $0097=0 (statue lore not seen), $0095=0
-- (Ultros III not fought), $0099=0 (the massacre chain not started).  It is
-- the last save reachable before the statue room.  $0090/$0091/$0092 carry
-- from M (FlameEater beaten, morning-after resolved, Shadow's goodbye
-- played); $0632 is the standing save-sparkle switch the 375 (8,44) sparkle
-- rides.
M.contracts["esper-mtn-save-v1"] = {
  slot = 3,
  field = { map = 375, x = 8, y = 44 },     -- the vanilla mountain save point
  switches = {
    { 0x0632, 1, "the standing save-sparkle switch (the 375 (8,44) sparkle rides it)" },
    { 0x008D, 1, "Strago engaged (unchanged since L)" },
    { 0x0090, 1, "FlameEater beaten (carried from M, :72129)" },
    { 0x0091, 1, "the morning-after resolved (carried from M, :73000)" },
    { 0x0092, 1, "Shadow's goodbye played (carried from M, :73302)" },
    { 0x0097, 0, "the statue lore is NOT seen yet (:74019) -- pre-statues" },
    { 0x0095, 0, "Ultros III is NOT fought yet (:73801)" },
    { 0x0099, 0, "the massacre chain has NOT started (:75156)" },
    { 0x02E7, 1, "STRAGO joined (:71796)" },
    { 0x02F7, 1, "STRAGO available (:71797)" },
    { 0x02F3, 0, "SHADOW unavailable (left at the inn night, :70653)" },
    { 0x02E8, 0, "RELM not joined yet (:73700, segment 5 statue room)" },
    { 0x009D, 0, "the v0.13 area tail is ahead (:77992)" },
  },
  party = {
    size = 3,                     -- TERRA LOCKE STRAGO; SHADOW is gone
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x07, "STRAGO" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  -- no chest is opened this segment, so the bag is M's, carried through.
  items = {
    { 0xF0, 1, "Fenix Down -- town chest bit 250 (carried from M)" },
    { 0x35, 1, "Fire Rod -- map 351 chest bit 104 (carried from M)" },
    { 0x36, 1, "Ice Rod -- map 351 chest bit 105 (carried from M)", 0x07 },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- ultros-won-v1: checkpoint O, the SAME vanilla save point on the mountain
-- exterior at map 375 (8,44), on its SECOND visit -- after the statue-lore
-- scene and the Ultros III fight.
--
-- The window O lives in is narrow: $0095=1 (Ultros beaten, :73801) AND
-- $0099=0 (the massacre chain has NOT started, :75156).  O must be cut
-- between the Ultros win and the massacre trigger.  RELM is now in the party
-- ($02E8/$02F8, :73700-73701); the statue lore is seen ($0096/$0097,
-- :74018-74019); everything else carries from N.
M.contracts["ultros-won-v1"] = {
  slot = 3,
  field = { map = 375, x = 8, y = 44 },     -- the same vanilla save point
  switches = {
    { 0x0632, 1, "the standing save-sparkle switch (the 375 (8,44) sparkle rides it)" },
    { 0x008D, 1, "Strago engaged (unchanged since L)" },
    { 0x0090, 1, "FlameEater beaten (carried from M, :72129)" },
    { 0x0091, 1, "the morning-after resolved (carried from M, :73000)" },
    { 0x0092, 1, "Shadow's goodbye played (carried from M, :73302)" },
    { 0x0096, 1, "the statue lore IS seen now (:74018)" },
    { 0x0097, 1, "the statue lore IS seen now (:74019)" },
    { 0x0095, 1, "Ultros III IS beaten now (:73801)" },
    { 0x0099, 0, "the massacre chain has NOT started (:75156) -- O's window" },
    { 0x02E7, 1, "STRAGO joined (:71796)" },
    { 0x02F7, 1, "STRAGO available (:71797)" },
    { 0x02F3, 0, "SHADOW unavailable (left at the inn night, :70653)" },
    { 0x02E8, 1, "RELM joined in the Ultros scene (:73700)" },
    { 0x02F8, 1, "RELM available (:73701)" },
    { 0x009D, 0, "the v0.13 area tail is ahead (:77992)" },
  },
  party = {
    size = 4,                     -- STRAGO TERRA LOCKE RELM; SHADOW is gone
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x07, "STRAGO" },
      { 0x08, "RELM" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  -- no chest is opened this segment, so the bag is N's carried through.
  -- The Fire Rod is WORN by STRAGO ($07) in place of his Ice Rod; both
  -- it[4] checks find the weapon on its wearer rather than in the $1869
  -- bag.  The fled run carried a spare ThunderBlade that TERRA took in
  -- prep; the fighting run's ONE ThunderBlade rides LOCKE's Genji main
  -- hand from the banquet kit -- unless the Sealed Gate's strongest-first
  -- ladder already put it in an empty-handed TERRA's hand (a run whose bag
  -- lacked the Blizzard: gen_gate_cave_save "[kit] TERRA gear after:  0F
  -- FF 6A 84", then the banquet's "LOCKE banquet kit slot 0: $0F not in
  -- this run's bag"), so the prep leaves TERRA's weapon alone (gen_ultros
  -- conds on the bag) and the blade is found on LOCKE or TERRA.
  items = {
    { 0xF0, 1, "Fenix Down -- town chest bit 250 (carried from N)" },
    { 0x35, 1, "Fire Rod -- map 351 chest bit 104 (worn by STRAGO in prep)", 0x07 },
    { 0x0F, 1, "ThunderBlade -- worn by LOCKE (Genji main hand since the banquet) or TERRA (the gate's ladder)", { 0x01, 0x00 } },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- thamasa-done-v1: checkpoint P, the v0.13 route TERMINAL.  Control returns
-- on the WoB world map at (249,128), one tile from the repaired Blackjack
-- (parked (249,127)).
--
-- P's window: $0099=$009B=$009C=$009D=1 (the whole massacre chain and the
-- area tail ran) with the party restored to TERRA LOCKE STRAGO RELM
-- (WEDGE/Leo out, $02F3=0 Shadow still unavailable).
M.contracts["thamasa-done-v1"] = {
  slot = 3,
  world = { x = 249, y = 128 },     -- the stop line, beside the Blackjack
  switches = {
    { 0x008D, 1, "Strago engaged (carried from O)" },
    { 0x0090, 1, "FlameEater beaten (carried, :72129)" },
    { 0x0091, 1, "the morning-after resolved (carried, :73000)" },
    { 0x0092, 1, "Shadow's goodbye played (carried, :73302)" },
    { 0x0096, 1, "the statue lore seen (carried, :74018)" },
    { 0x0097, 1, "the statue lore seen (carried, :74019)" },
    { 0x0095, 1, "Ultros III beaten (carried, :73801)" },
    { 0x0099, 1, "the massacre chain started -- back in town (:75156)" },
    { 0x018A, 1, "Kefka's Magitek entrance ran (:76337)" },
    { 0x009B, 1, "Leo fell (:76598)" },
    { 0x009C, 1, "the burial ran (:77313)" },
    { 0x009D, 1, "the v0.13 area tail ran (:77992)" },
    { 0x02E7, 1, "STRAGO joined (:71796)" },
    { 0x02F7, 1, "STRAGO available (:71797)" },
    { 0x02E8, 1, "RELM joined (:73700)" },
    { 0x02F8, 1, "RELM available (:73701)" },
    { 0x02F3, 0, "SHADOW unavailable (:70653; never restored, :77990)" },
  },
  party = {
    size = 4,                     -- TERRA LOCKE STRAGO RELM; Leo (WEDGE) is gone
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x07, "STRAGO" },
      { 0x08, "RELM" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  -- the bag carries from O across the whole massacre chain (no chest on the
  -- route -- audit_chests stays exact at 58).
  items = {
    { 0xF0, 1, "Fenix Down -- town chest bit 250 (carried from O)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
    { 0x316810 + 0x012d, 0x00, "bank-31 element-codex witness (ULTROS2; fighting run: no elem chip on him yet)" },
    { 0x316990 + 0x012d, function() return M.speciesClassRow(0x012d) & M.weaponClass(M.AUTOCROSSBOW) end, "bank-31 class-codex witness (ULTROS2; the Ranged of his row, revealed by EDGAR's AutoCrossbow at the opera and carried by the codex, #566)" },
  },
}

-- fc-landing-v1: checkpoint Q, the Floating Continent landing.  The IAF
-- gauntlet (six Sky Armor / Spit Fire waves, Ultros IV + Chupon, the Air
-- Force) is behind the party; the Blackjack set them down on map 394 at
-- (4,8) and they saved at the vanilla SavePoint 394 (7,12)
-- (event_trigger.asm:1960).  The deck's party select forced a trio:
-- TERRA LOCKE EDGAR (docs/design/floating-continent-route.md s2/s3a).
--
-- Q's window: $009E=1 (the FC-discovery cutscene ran, event_main.asm:14057),
-- $00A0=1 (the IAF chain armed, :13446), $02F3=0 (SHADOW is still out of
-- the roster -- his NPC stands at 394 (10,16) and gen_fc_alcove talks him
-- in), $035F=1 (AtmaWeapon's NPC stands, cleared only by his defeat :32686).
M.contracts["fc-landing-v1"] = {
  slot = 3,
  field = { map = 394, x = 7, y = 12 },   -- the landing SavePoint
  switches = {
    { 0x009D, 1, "the v0.13 area tail ran (carried from P)" },
    { 0x009E, 1, "the FC-discovery cutscene ran (:14057)" },
    { 0x00A0, 1, "the IAF chain armed (:13446)" },
    { 0x02F3, 0, "SHADOW still unavailable (joins at 394 (10,16))" },
    { 0x035F, 1, "AtmaWeapon stands at 394 (60,15)" },
  },
  party = {
    size = 3,                     -- TERRA LOCKE EDGAR: the IAF three
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x04, "EDGAR" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  items = {},
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- fc-alcove-v1: checkpoint R, the continent's encounter-free save alcove.
-- The descent across 394 is behind the party -- the stair reveals, the
-- (40,6)/(67,39)/(40,24) chutes, the (82,30) reveal and the (90,43) drop
-- into map 358 (event_trigger.asm:1962, which sets $01B5) -- and they saved
-- at the alcove's vanilla SavePoint 358 (8,10) (event_trigger.asm:1753).
-- SHADOW was talked in at the landing (394 (10,16), _cad9a7 :32586).
--
-- R's window: $01B5=1 (the (70,29) "return?" prompt is dead: its event
-- self-gates on it), $02F3=1 (SHADOW available, :32627), $035F=1 (AtmaWeapon
-- still stands: the escape is gen_fc_escape's).
M.contracts["fc-alcove-v1"] = {
  slot = 3,
  field = { map = 358, x = 8, y = 10 },   -- the alcove's SavePoint tile
  switches = {
    { 0x009E, 1, "the FC-discovery cutscene ran (carried from Q)" },
    { 0x01B5, 1, "the alcove entry flagged (:32517) -- (70,29) is dead" },
    { 0x02F3, 1, "SHADOW available again (:32627)" },
    { 0x035F, 1, "AtmaWeapon still stands at 394 (60,15)" },
  },
  party = {
    size = 4,                     -- TERRA LOCKE EDGAR SHADOW
    members = {
      { 0x00, "TERRA" },
      { 0x01, "LOCKE" },
      { 0x03, "SHADOW" },
      { 0x04, "EDGAR" },
    },
  },
  ram = {
    { 0x1A69, 0x07, 0x07, "RAMUH+IFRIT+SHIVA magicite still owned" },
  },
  items = {},
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-island-v1: the World of Ruin's first save, on the Solitary Island's
-- own tile of the World of Ruin map (map 1), (76,239), before Cid is fed.
-- Cid's clock (timer 0, FIELD_ONLY) is saved with the game ($1FA8,
-- menu/save.asm PushTimers) and runs again once Celes walks back in.
-- Neither Cid outcome has happened; CELES is alone (the opening reset the
-- roster, event_main.asm:12431).
M.contracts["wor-island-v1"] = {
  slot = 3,
  world = { map = 1, x = 76, y = 239 },    -- the island's tile, off 396's west edge
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00B3, 0, "Cid not yet recovered (_ca5713)" },
    { 0x00B4, 0, "Cid not lost (_caf461)" },
  },
  party = {
    size = 1,                     -- CELES alone
    members = {
      { 0x06, "CELES" },
    },
  },
  ram = {
    { 0x1188, 0xFF, 0x80, "Cid's clock: timer 0 armed, FIELD_ONLY (:12448)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-start-v1: the first save after the Solitary Island, the World of
-- Ruin's boot.  Cid recovered ($00B3, _ca5713) and gave Celes the raft;
-- the voyage set her down on the World of Ruin map (map 1) at (146,212)
-- (_ca5633: load_map 1, {146, 212}), and she saved there through the real
-- Save UI.  She is alone: the opening reset the roster ($02F0-$02FD = 0,
-- event_main.asm:12431) and put her in party 1 (docs/design/wor-start.md).
M.contracts["wor-start-v1"] = {
  slot = 3,
  world = { map = 1, x = 146, y = 212 },   -- the raft's landing
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00B3, 1, "Cid recovered (_ca5713)" },
    { 0x00B4, 0, "Cid was not lost (_caf461)" },
  },
  party = {
    size = 1,                     -- CELES alone
    members = {
      { 0x06, "CELES" },
    },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-tzen-door-v1: the last save before Tzen's timed house, on the World
-- of Ruin map one step east of Tzen's door (130,179), off the desert south
-- and west of it (the Black Drgn's pool; docs/design/route-wor-sabin.md
-- sections 2.3 and 7).  CELES alone, Cid recovered, and nothing of Tzen's
-- story run yet: the Light of Judgment ($027D), the house scene ($028C),
-- the child ($028B) and Sabin's joining ($028A) all clear, Sabin shown
-- holding up the house ($066C), and no event timer counting (the house's
-- 6:00 is timer 0, started only at (16,9) inside the town).
M.contracts["wor-tzen-door-v1"] = {
  slot = 3,
  world = { map = 1, x = 131, y = 179 },   -- one step east of Tzen's door
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00B3, 1, "Cid recovered (_ca5713)" },
    { 0x00B4, 0, "Cid was not lost (_caf461)" },
    { 0x027D, 0, "Tzen's Light of Judgment not yet seen (_cc583e)" },
    { 0x028C, 0, "the house scene not started (_cc58ff)" },
    { 0x028B, 0, "the child not yet rescued (_cc5958)" },
    { 0x028A, 0, "Sabin not yet joined (_cc5980)" },
    { 0x066C, 1, "Sabin shown holding up the house" },
  },
  party = {
    size = 1,                     -- CELES alone
    members = {
      { 0x06, "CELES" },
    },
  },
  ram = {
    -- the four event timers' counters ($1189/$118F/$1195/$119B, words):
    -- none counting (lib/ot6_field.lua M.eventTimerLive)
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-sabin-v1: the first save after Sabin joins, on the World of Ruin map
-- outside Tzen at (131,179), where leaving the town returns the party (its
-- parent map; the door is (130,179)).  The Light of Judgment ($027D), the
-- house scene ($028C), the child ($028B) and Sabin's joining ($028A,
-- $02F5) have all run, Sabin no longer holds up the house ($066C clear),
-- and the house's timer 0 was stopped as the party came out with the
-- child (stop_timer 0, _cc5980): no event timer counts.  CELES and SABIN
-- in party 1 (docs/design/route-wor-sabin.md sections 2.6-2.7 and 11).
M.contracts["wor-sabin-v1"] = {
  slot = 3,
  world = { map = 1, x = 131, y = 179 },   -- outside Tzen, where its exit returns
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00B3, 1, "Cid recovered (_ca5713)" },
    { 0x027D, 1, "Tzen's Light of Judgment seen (_cc583e)" },
    { 0x028C, 1, "the house scene started (_cc58ff)" },
    { 0x028B, 1, "the child rescued (_cc5958)" },
    { 0x028A, 1, "Sabin joined (_cc5980, :90262)" },
    { 0x02F5, 1, "Sabin's joining finished (:90282)" },
    { 0x066C, 0, "Sabin no longer shown holding up the house (:90267)" },
  },
  party = {
    size = 2,                     -- CELES and SABIN
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    -- the four event timers' counters: none counting (timer 0 stopped)
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-nikeah-v1: the World of Ruin map one step east of Nikeah's door,
-- (148,76), after the walk north from Tzen (docs/design/route-wor-edgar.md
-- sections 2.2 and 7).  Sabin's joining has run; Nikeah's story has not:
-- the thieves still sit in its cafe ($0374), none of them has talked
-- ($00A7-$00AA), Gerad is not yet in the street ($0376) and the ship has
-- not sailed ($00AC).  CELES and SABIN in party 1, no event timer.
M.contracts["wor-nikeah-v1"] = {
  slot = 3,
  world = { map = 1, x = 148, y = 76 },    -- one step east of Nikeah's door (147,76)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x028A, 1, "Sabin joined (_cc5980, :90262)" },
    { 0x02F5, 1, "Sabin's joining finished (:90282)" },
    { 0x0374, 1, "the thieves in Nikeah's cafe (:13005)" },
    { 0x0376, 0, "Gerad not yet in Nikeah's street (_ca91b1)" },
    { 0x0378, 0, "Gerad's talks in Nikeah not done (_ca921a)" },
    { 0x00AC, 0, "the thieves' ship not yet sailed (_ca9282)" },
    { 0x037A, 1, "the thieves in South Figaro (:13007)" },
  },
  party = {
    size = 2,                     -- CELES and SABIN
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-south-figaro-v1: the World of Ruin map outside South Figaro, where
-- the town's exit returns the party (one step south of the parent tile the
-- thieves' ship set, (113,95); docs/design/route-wor-edgar.md sections 2.3-2.4 and 7).
-- Nikeah's story has run -- the thieves talked ($00A7-$00AA), Gerad dropped his act and the ship
-- sailed ($00AC; the ride clears $0378 again, :22290) -- and Gerad in South Figaro's
-- inn has sent the thieves to the cave ($037F, $0398); the turtle
-- ($0383) and the castle ($00C6) are ahead.  CELES and SABIN, no timer.
M.contracts["wor-south-figaro-v1"] = {
  slot = 3,
  world = { map = 1, x = 113, y = 96 },    -- one step south of the door (113,95), measured
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x028A, 1, "Sabin joined (_cc5980, :90262)" },
    { 0x00A7, 1, "Nikeah's first thief talked (_ca9189)" },
    { 0x00A8, 1, "Nikeah's second thief talked (_ca9193)" },
    { 0x00A9, 1, "Nikeah's third thief talked (_ca919d)" },
    { 0x00AA, 1, "Nikeah's fourth thief talked (_ca91a7)" },
    { 0x00AC, 1, "the thieves' ship has sailed (_ca9282)" },
    { 0x037E, 0, "Gerad no longer waits in South Figaro's inn (_ca808d)" },
    { 0x037F, 1, "the thieves are bound for the cave (_ca808d)" },
    { 0x0398, 1, "Siegfried waits at the cave's mouth (_ca808d)" },
    { 0x0383, 0, "the turtle scene not yet seen (_ca76e1)" },
    { 0x00C6, 0, "the Tentacles not yet fought (_ca6a48)" },
  },
  party = {
    size = 2,                     -- CELES and SABIN
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-edgar-v1: the World of Ruin map outside Figaro Castle, surfaced by
-- South Figaro, after EDGAR joined and the Tentacles fell in the engine
-- room (docs/design/route-wor-edgar.md sections 2.7-2.8 and 7).  The turtle
-- ($0383 cleared again by Gerad's basement scene), Edgar's joining ($02F4),
-- the Tentacles ($00C6) and the surfacing ($00C7, $0106) have run; the
-- castle's run to Kohlingen ($00DC) is v0.24's.  CELES, SABIN and EDGAR.
M.contracts["wor-edgar-v1"] = {
  slot = 3,
  world = { map = 1, x = 81, y = 86 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00AC, 1, "the thieves' ship has sailed (_ca9282)" },
    { 0x026E, 1, "Gerad's basement scene ran (_ca6a2c)" },
    { 0x02F4, 1, "Edgar's joining ran (:15934)" },
    { 0x00C6, 1, "the Tentacles are beaten (:16121)" },
    { 0x00C7, 1, "the castle surfaced (_ca69fd)" },
    { 0x0106, 1, "the castle stands by South Figaro (_ca69fd)" },
    { 0x00DC, 0, "the castle has not yet sailed for Kohlingen" },
  },
  party = {
    size = 3,                     -- CELES, SABIN and EDGAR
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-figaro-sweep-v1: the World of Ruin map outside Figaro Castle again
-- (the castle's exit tile, as wor-edgar-v1), after the South Figaro
-- continent's side leg: the basement passage's chests by both ways in
-- (Duncan's house and the rich man's), and the Hero Ring through the Figaro
-- cave's other door (#322; docs/design/route-wor-falcon.md sections 2.2, 7
-- and 10), the finds worn (the lib's relic rule, H.dressRelics: CELES wears
-- the Ribbon).  The boot for the Kohlingen leg: the castle has not sailed
-- ($00DC), and the Regal Crown (the Kohlingen leg's) is still closed.
-- CELES, SABIN and EDGAR.
M.contracts["wor-figaro-sweep-v1"] = {
  slot = 3,
  world = { map = 1, x = 81, y = 86 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02F4, 1, "Edgar's joining ran (:15934)" },
    { 0x00C6, 1, "the Tentacles are beaten (:16121)" },
    { 0x00C7, 1, "the castle surfaced (_ca69fd)" },
    { 0x0106, 1, "the castle stands by South Figaro (_ca69fd)" },
    { 0x00DC, 0, "the castle has not yet sailed for Kohlingen" },
  },
  party = {
    size = 3,                     -- CELES, SABIN and EDGAR
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
    },
  },
  ram = {
    { 0x1E40 + (0x013 >> 3), 1 << (0x013 & 7), 1 << (0x013 & 7),
      "the Hero Ring's chest is open (treasure bit $013, map 90 (52,14))" },
    { 0x1E40 + (0x0FC >> 3), 1 << (0x0FC & 7), 1 << (0x0FC & 7),
      "the Hyper Wrist's chest is open (treasure bit $0FC, map 89 (110,49), the rich man's way)" },
    { 0x1E40 + (0x0FE >> 3), 1 << (0x0FE & 7), 1 << (0x0FE & 7),
      "the Ribbon's chest is open (treasure bit $0FE, map 89 (101,43), Duncan's way)" },
    { 0x1E40 + (0x100 >> 3), 1 << (0x100 & 7), 1 << (0x100 & 7),
      "the RunningShoes' chest is open (treasure bit $100, map 89 (120,53), the rich man's way)" },
    { 0x1E40 + (0x09A >> 3), 1 << (0x09A & 7), 0,
      "the Regal Crown's chest is closed (treasure bit $09A; the Kohlingen leg's)" },
    { 0x1600 + 37 * 6 + 0x24, 0xFF, 0xCA,
      "CELES wears the Ribbon (relic 2; the relic rule gives the widest guard to the party's caster)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kohlingen-v1: the World of Ruin map outside Kohlingen, where the
-- town's south edge returns the party, after the castle's ride to Kohlingen
-- ($00DC, $0106 cleared) and SETZER's joining at the inn ($00CA, $02F9;
-- $067F cleared), dressed from the bag and the town's shops
-- (docs/design/route-wor-falcon.md sections 2.3-2.4, 7 and 11).  The
-- Regal Crown's chest (#322) is open.  The tomb ($00CB) and the Falcon
-- ($00CC, $00CD) are ahead.  CELES, SABIN, EDGAR and SETZER, no timer.
M.contracts["wor-kohlingen-v1"] = {
  slot = 3,
  world = { map = 1, x = 40, y = 45 },   -- east of the door (38,45), the walk in's side
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00C6, 1, "the Tentacles are beaten (:16121)" },
    { 0x00C7, 1, "the castle surfaced (_ca69fd)" },
    { 0x00DC, 1, "the castle stands by Kohlingen (_ca6908, :15690)" },
    { 0x0106, 0, "the castle no longer stands by South Figaro (_ca6908)" },
    { 0x00CA, 1, "SETZER joined (_cc3bf8, :85777)" },
    { 0x02F9, 1, "SETZER is available (:85766)" },
    { 0x067F, 0, "SETZER no longer waits in Kohlingen's inn (:85775)" },
    { 0x00CB, 0, "the tomb's door not yet opened (_ca3f83)" },
    { 0x00CC, 0, "the Falcon not yet risen (_ca4502)" },
    { 0x00CD, 0, "the Falcon not yet risen (_ca4502)" },
  },
  party = {
    size = 4,                     -- CELES, SABIN, EDGAR and SETZER
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
      { 0x09, "SETZER" },
    },
  },
  ram = {
    { 0x1E40 + (0x09A >> 3), 1 << (0x09A & 7), 1 << (0x09A & 7),
      "the Regal Crown's chest is open (treasure bit $09A, map 66 (3,53))" },
    { 0x1600 + 37 * 5 + 0x21, 0xFF, 0x7B,
      "SABIN wears the Regal Crown (his helmet slot; the crown goes to whichever of EDGAR and SABIN it improves most)" },
    { 0x1600 + 37 * 9 + 0x1E, 0xFF, 0x17, "SETZER holds UNICORN (esper 23)" },
    { 0x1600 + 37 * 6 + 0x24, 0xFF, 0xCA,
      "CELES wears the Ribbon (relic 2; from wor-figaro-sweep-v1, the side trip on the chain)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-tomb-v1: Darill's Tomb's save point, B3's east room (map 300
-- (122,14)), after the door opened for SETZER ($00CB) and the switches and
-- the turtles brought the party down to it ($02B1 the B2 switch, $02B3 the
-- water, $02B8 the wall switch, $02B5/$02B6 the B3 turtle moved and ridden)
-- (docs/design/route-wor-falcon.md sections 2.5-2.6, 7 and 12).  Dullahan
-- ($02B2) and the monster chest beside the save point (treasure bit $0A1)
-- are ahead: this is their retry point.  CELES, SABIN, EDGAR and SETZER,
-- no timer.
M.contracts["wor-tomb-v1"] = {
  slot = 3,
  field = { map = 300, x = 122, y = 14 },   -- the vanilla save point ($0632)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00CA, 1, "SETZER joined (_cc3bf8, :85777)" },
    { 0x00CB, 1, "the tomb's door opened for SETZER (_ca3f83)" },
    { 0x02B1, 1, "B2's switch opened (28,38) (_ca41a3)" },
    { 0x02B3, 1, "the water switch filled the turtle's channel (_ca41c3)" },
    { 0x02B8, 1, "the wall switch opened (79,3) (_ca4216)" },
    { 0x02B6, 1, "the B3 turtle carried the party to the far landing (_ca4299)" },
    { 0x02B2, 0, "Dullahan not yet fought (_ca42f1)" },
    { 0x00CC, 0, "the Falcon not yet risen (_ca4502)" },
    { 0x00CD, 0, "the Falcon not yet risen (_ca4502)" },
  },
  party = {
    size = 4,                     -- CELES, SABIN, EDGAR and SETZER
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
      { 0x09, "SETZER" },
    },
  },
  ram = {
    { 0x1E40 + (0x0A1 >> 3), 1 << (0x0A1 & 7), 0,
      "the monster chest (120,9) is closed (treasure bit $0A1)" },
    { 0x1600 + 37 * 6 + 0x24, 0xFF, 0xCA,
      "CELES wears the Ribbon (relic 2; from wor-figaro-sweep-v1, the side trip on the chain)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-falcon-v1: the World of Ruin map, on foot beside the landed Falcon,
-- after Dullahan ($02B2), SETZER's flashback (its $01F0-$01F3 are the
-- scene's own temporaries: measured 0 again at the landing) and the Falcon's
-- rising ($00CC, $00CD; Palidor shown, $039B) (docs/design/route-wor-falcon.md
-- sections 2.7, 7 and 13).  The monster chest beside the tomb's save point
-- is open.  The party is on foot ($11FA = 0) and not aboard ($1F64 bit 13
-- clear), with the Falcon parked on the party's tile ($1F62/$1F63): the hub
-- the World of Ruin arcs boot from.  CELES, SABIN, EDGAR and SETZER, no
-- timer.
M.contracts["wor-falcon-v1"] = {
  slot = 3,
  world = { map = 1, x = 25, y = 160 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00CA, 1, "SETZER joined (_cc3bf8, :85777)" },
    { 0x00CB, 1, "the tomb's door opened for SETZER (_ca3f83)" },
    { 0x02B2, 1, "Dullahan is beaten (_ca42f1, :10550)" },
    { 0x00CC, 1, "the Falcon has risen (_ca4502, :11257)" },
    { 0x00CD, 1, "the Falcon has risen (_ca4502, :11258)" },
    { 0x039B, 1, "Palidor shown on the Solitary Island (_ca4502, :11276)" },
  },
  party = {
    size = 4,                     -- CELES, SABIN, EDGAR and SETZER
    members = {
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
      { 0x09, "SETZER" },
    },
  },
  ram = {
    { 0x1E40 + (0x0A1 >> 3), 1 << (0x0A1 & 7), 1 << (0x0A1 & 7),
      "the monster chest (120,9) is open (treasure bit $0A1)" },
    { 0x1F62, 0xFF, 25, "the Falcon parked at x 25 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 160, "the Falcon parked at y 160 (save-block cell $1F63)" },
    { 0x1F65, 0x20, 0x00, "on foot, not aboard the airship ($1F64 bit 13)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-terra-v1: the World of Ruin map, on foot beside the Falcon parked
-- outside Mobliz (238,135), after Palidor from the Solitary Island's beach
-- (_ca55e9), Phunbaba's two visits (event battles 128-131, _cc4990 and
-- _cc4c1b: $00BF), Fenrir (_cc4abd: $02D7) and TERRA rejoining, and the
-- party regrouped aboard to TERRA, CELES, SABIN and EDGAR
-- (docs/design/route-wor-terra.md sections 2, 7 and 9).  No timer.
M.contracts["wor-terra-v1"] = {
  slot = 3,
  world = { map = 1, x = 238, y = 135 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00CD, 1, "the Falcon has risen (_ca4502, :11258)" },
    { 0x0291, 1, "Phunbaba driven off the first time (_cc4990)" },
    { 0x02D7, 1, "Fenrir handed over (_cc4abd)" },
    { 0x00BE, 1, "Katarin's flight seen (_cc4af0)" },
    { 0x00BF, 1, "Phunbaba beaten, TERRA rejoined (_cc4c1b)" },
  },
  party = {
    size = 4,                     -- TERRA, CELES, SABIN and EDGAR
    members = {
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
      { 0x04, "EDGAR" },
    },
  },
  ram = {
    { 0x1A69 + (9 >> 3), 1 << (9 & 7), 1 << (9 & 7), "Palidor owned ($1A69 bit 9, give_genju _ca55e9)" },
    { 0x1A69 + (24 >> 3), 1 << (24 & 7), 1 << (24 & 7), "Fenrir owned ($1A69 bit 24, give_genju _cc4abd)" },
    { 0x1600 + 0x1E, 0xFF, 0x18, "TERRA wears Fenrir" },
    { 0x1F62, 0xFF, 238, "the Falcon parked at x 238 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 135, "the Falcon parked at y 135 (save-block cell $1F63)" },
    -- ($1F64 bits 12-13 are the facing direction (field-ram.txt "--ddnzpm"),
    -- not an aboard flag: the landing's own heading sets them, $2401 here)
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-mtzozo-v1: Mt. Zozo's save point (179 (40,15)), the Storm Dragon's
-- retry point: Lola's letters read and the reply sent by carrier pigeon
-- ($0298), the Rust-Rid bought ($01DB) and Zozo's rusted door opened ($0356
-- cleared), CYAN joined on the cliff ($00D2), his key and chest ($0297,
-- $01D9), Lola again with him ($029C, $029D), and the party regrouped to
-- CYAN, TERRA, CELES and SABIN, CYAN wearing Palidor; the Storm Dragon not
-- yet fought ($029A) (docs/design/route-wor-cyan.md).  No timer.
M.contracts["wor-mtzozo-v1"] = {
  slot = 3,
  field = { map = 179, x = 40, y = 15 },   -- the vanilla save point ($0632)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00BF, 1, "Phunbaba beaten, TERRA rejoined (_cc4c1b)" },
    { 0x0298, 1, "Lola's reply flown by carrier pigeon (_cc3f12)" },
    { 0x01DB, 1, "the Rust-Rid bought (_ca951d)" },
    { 0x0356, 0, "Zozo's rusted door dissolved (_ca95be)" },
    { 0x00D2, 1, "CYAN joined (_cc3fa7)" },
    { 0x0297, 1, "the key to CYAN's chest (_cc4355)" },
    { 0x01D9, 1, "CYAN's chest opened (_cc42c9)" },
    { 0x029C, 1, "Lola met CYAN (_cc3e45)" },
    { 0x029D, 1, "CYAN exchanged the letters (_cc3eef)" },
    { 0x029A, 0, "the Storm Dragon not yet fought (_cc43cd)" },
  },
  party = {
    size = 4,                     -- CYAN, TERRA, CELES and SABIN
    members = {
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    { 0x1600 + 37 * 2 + 0x1E, 0xFF, 9, "CYAN wears Palidor" },
    { 0x1F62, 0xFF, 45, "the Falcon parked at x 45, beside Zozo (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 130, "the Falcon parked at y 130 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-cyan-v1: the World of Ruin map, on foot beside the Falcon parked
-- outside Jidoor (36,156), after the Storm Dragon on Mt. Zozo (event battle
-- 133, _cc43cd: $029A), the walk down and Jidoor's item counter; CYAN,
-- TERRA, CELES and SABIN (docs/design/route-wor-cyan.md).  No timer.
M.contracts["wor-cyan-v1"] = {
  slot = 3,
  world = { map = 1, x = 36, y = 156 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D2, 1, "CYAN joined (_cc3fa7)" },
    { 0x029D, 1, "CYAN exchanged the letters (_cc3eef)" },
    { 0x029A, 1, "the Storm Dragon beaten (_cc43cd)" },
  },
  party = {
    size = 4,                     -- CYAN, TERRA, CELES and SABIN
    members = {
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 36, "the Falcon parked at x 36 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 156, "the Falcon parked at y 156 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-narshe-cliffs-v1: the cliffs above Narshe, map 34's save point (25,5),
-- the retry point for the Ice Dragon, Tritoch and Umaro's cave: MOG met in
-- his room (his first meeting, _cc3a4c: $02FA) and in the party with CYAN,
-- TERRA and CELES; Tritoch not yet freed ($029E) and Umaro not yet met
-- ($027A) (docs/design/route-wor-narshe.md).  No timer.
M.contracts["wor-narshe-cliffs-v1"] = {
  slot = 3,
  field = { map = 34, x = 25, y = 5 },   -- the vanilla save point (34 NPC_1)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x029A, 1, "the Storm Dragon beaten (_cc43cd)" },
    { 0x02FA, 1, "MOG available (_cc396c)" },
    { 0x029F, 1, "MOG met in the World of Balance (#428): his WoR meeting's second branch" },
    { 0x029E, 0, "Tritoch not yet freed (_cc3719)" },
    { 0x027A, 0, "Umaro's carving not yet touched (_ccd709)" },
  },
  party = {
    size = 4,                     -- CYAN, TERRA, CELES and MOG
    members = {
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x0A, "MOG" },
    },
  },
  ram = {
    { 0x1D4C, 0x20, 0x20, "MOG knows Water Rondo ($1D4C bit 5), from the World of Balance trench (#428)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-narshe-v1: the World of Ruin map, on foot beside the Falcon parked
-- on the plain south of Narshe's gate (115,38), after the Ice Dragon (event battle 132,
-- _cc36df: $0695 cleared), Tritoch (119, _cc3719: $029E, given), Umaro's
-- carving (117, _ccd709: $027A, Terrato given) and UMARO's join (_ccd793:
-- $02FD), the party regrouped to UMARO, MOG, TERRA and CELES
-- (docs/design/route-wor-narshe.md).  No timer.
M.contracts["wor-narshe-v1"] = {
  slot = 3,
  world = { map = 1, x = 115, y = 38 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02FA, 1, "MOG available (_cc396c)" },
    { 0x0695, 0, "the Ice Dragon beaten (_cc36df)" },
    { 0x029E, 1, "Tritoch freed (_cc3719)" },
    { 0x027A, 1, "Terrato taken, Umaro beaten (_ccd709)" },
    { 0x02FD, 1, "UMARO available (_ccd793)" },
  },
  party = {
    size = 4,                     -- UMARO, MOG, TERRA and CELES
    members = {
      { 0x0D, "UMARO" },
      { 0x0A, "MOG" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
    },
  },
  ram = {
    { 0x1D4C, 0x20, 0x20, "MOG knows Water Rondo ($1D4C bit 5), from the World of Balance trench (#428)" },
    { 0x1F62, 0xFF, 115, "the Falcon parked at x 115 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 38, "the Falcon parked at y 38 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-owzer-v1: Owzer's basement, map 207's save point (87,41), the retry
-- point for Chadarnook: the lady's portrait and Still Life fought ($0252,
-- $0254), Chadarnook not yet ($0253), RELM not yet joined ($02F8); CYAN,
-- TERRA, CELES and SABIN seated (#509; RELM then waits aboard)
-- (docs/design/route-wor-thamasa.md).  The basement's turning doors run on
-- timers 1-3 (_cb4987), so no timer is pinned.
M.contracts["wor-owzer-v1"] = {
  slot = 3,
  field = { map = 207, x = 87, y = 41 },   -- the vanilla save point (207 NPC_6)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02FD, 1, "UMARO available (_ccd793)" },
    { 0x0252, 1, "the lady's portrait fought (_cb47ae)" },
    { 0x0254, 1, "Still Life fought (_cb4c47)" },
    { 0x0253, 0, "Chadarnook not yet fought (_cb4cfa)" },
    { 0x02F8, 0, "RELM not yet joined (_cb4dc6)" },
  },
  party = {
    size = 4,                     -- CYAN, TERRA, CELES and SABIN
    members = {
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x05, "SABIN" },
    },
  },
  ram = {
    { 0x1D4C, 0x20, 0x20, "MOG knows Water Rondo ($1D4C bit 5), from the World of Balance trench (#428)" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-tower-v1: the World of Ruin map, on foot beside the Falcon parked one
-- tile south of the Fanatics' Tower's door (160,127): Chadarnook beaten
-- ($0253), Starlet given ($0240), RELM and STRAGO joined ($02F8, $02F7),
-- MagiMaster not yet ($02DB); TERRA, CELES, RELM and STRAGO seated.  The
-- retry point for the climb, the Holy Dragon and MagiMaster (the tower has
-- no save point; docs/design/route-wor-thamasa.md).  No timer.
M.contracts["wor-tower-v1"] = {
  slot = 3,
  world = { map = 1, x = 160, y = 127 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x0253, 1, "Chadarnook beaten (_cb4cfa)" },
    { 0x0240, 1, "Starlet given (_cb4dc6)" },
    { 0x02F8, 1, "RELM joined (_cb4dc6)" },
    { 0x02F7, 1, "STRAGO joined (_cc5275)" },
    { 0x02DB, 0, "MagiMaster not yet beaten (_cc544b)" },
  },
  party = {
    size = 4,                     -- TERRA, CELES, RELM and STRAGO
    members = {
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x07, "STRAGO" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 160, "the Falcon parked at x 160 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 127, "the Falcon parked at y 127 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
    { 0x118F, 0xFF, 0x00, "timer 1 counter low" },
    { 0x1190, 0xFF, 0x00, "timer 1 counter high" },
    { 0x1195, 0xFF, 0x00, "timer 2 counter low" },
    { 0x1196, 0xFF, 0x00, "timer 2 counter high" },
    { 0x119B, 0xFF, 0x00, "timer 3 counter low" },
    { 0x119C, 0xFF, 0x00, "timer 3 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-thamasa-v1: the World of Ruin map, on foot beside the Falcon at the
-- Fanatics' Tower (160,127), after the climb: the Holy Dragon beaten
-- ($0694 cleared, _cc558b) and MagiMaster ($02DB, _cc544b); TERRA, CELES,
-- RELM and STRAGO seated (docs/design/route-wor-thamasa.md).  No timer.
M.contracts["wor-thamasa-v1"] = {
  slot = 3,
  world = { map = 1, x = 160, y = 127 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x0240, 1, "Starlet given (_cb4dc6)" },
    { 0x02F8, 1, "RELM joined (_cb4dc6)" },
    { 0x02F7, 1, "STRAGO joined (_cc5275)" },
    { 0x0694, 0, "the Holy Dragon beaten (_cc558b)" },
    { 0x02DA, 1, "the Gem Box taken (_cc5440)" },
    { 0x02DB, 1, "MagiMaster beaten (_cc544b)" },
  },
  party = {
    size = 4,                     -- TERRA, CELES, RELM and STRAGO
    members = {
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x07, "STRAGO" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 160, "the Falcon parked at x 160 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 127, "the Falcon parked at y 127 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-phoenix-v1: the Phoenix Cave's save point, map 315 (37,28), with the
-- party split in two (`party_menu 2`, EnterPhoenixCave): party 1 (TERRA,
-- STRAGO, SABIN, CYAN) walking on the save point, party 2 (CELES, RELM, MOG,
-- UMARO) beside the lava switch it pulled (315 (20,11)).  The rocks raised
-- ($02A8), the passage north cleared ($02AA), the lava drained ($02D0);
-- the Red Dragon ($069C shown) and LOCKE ($00D7) still ahead.  The retry
-- point for the dragon and the cave's second half
-- (docs/design/split-party.md).  No timer.
M.contracts["wor-phoenix-v1"] = {
  slot = 3,
  field = { map = 315, x = 37, y = 28 },   -- the vanilla save point (315 NPC_2)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02DB, 1, "MagiMaster beaten (_cc544b)" },
    { 0x02BF, 1, "inside the Phoenix Cave (EnterPhoenixCave)" },
    { 0x01CE, 1, "party switching on (_cc2090)" },
    { 0x02A8, 1, "the rocks raised (313 (40,38), _cc288a)" },
    { 0x02AA, 0, "the passage north cleared (313 (46,16), _cc2934)" },
    { 0x02D0, 1, "the lava drained (315 (19,10), _cc2a1f)" },
    { 0x069C, 1, "the Red Dragon shown, not fought (_cc2048)" },
    { 0x00D7, 0, "LOCKE not yet found (_cc2b43)" },
  },
  party = {
    size = 8,
    members = {
      { 0x00, "TERRA", 1 }, { 0x07, "STRAGO", 1 }, { 0x05, "SABIN", 1 }, { 0x02, "CYAN", 1 },
      { 0x06, "CELES", 2 }, { 0x08, "RELM", 2 }, { 0x0A, "MOG", 2 }, { 0x0D, "UMARO", 2 },
    },
  },
  parties = { [2] = { map = 315, x = 20, y = 11 } },
  walking = 1,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-locke-v1: the World of Ruin map outside Kohlingen, on foot on the
-- tile east of its door (40,45), after the Phoenix Cave: the Red Dragon
-- beaten ($069C cleared, _cc2048), LOCKE joined (_cc2b43, _cc3178) and the
-- party one again; LOCKE, TERRA, CELES and RELM seated after the Falcon's
-- cabin, Kohlingen's inn and counters (docs/design/route-wor-locke.md).
-- No timer.
M.contracts["wor-locke-v1"] = {
  slot = 3,
  world = { map = 1, x = 40, y = 45 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02DB, 1, "MagiMaster beaten (_cc544b)" },
    { 0x069C, 0, "the Red Dragon beaten (_cc2048)" },
    { 0x00D7, 1, "LOCKE found (_cc2b43)" },
    { 0x02F1, 1, "LOCKE available ($02F0 + 1)" },
    { 0x01CE, 0, "party switching off: one party again (_cc3178)" },
  },
  party = {
    size = 4,                     -- LOCKE, TERRA, CELES and RELM
    members = {
      { 0x01, "LOCKE" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-ragnarok-v1: the World of Ruin map, on foot beside the Falcon parked
-- on the plain south of Narshe's gate (115,38), after LOCKE's locks in
-- Narshe (map 32, $06C0-$06C5 cleared, _cc0a9e-_cc0aee): the treasure room,
-- the weapon shop's back room (Ragnarok taken as the stone, _cc0b1e:
-- $00B6), the relic shop, the Cursed Shld (_cc0b70: $00B8), the item
-- counter and the inn; LOCKE, TERRA, CELES and RELM seated
-- (docs/design/route-wor-narshe.md section 12).  No timer.
M.contracts["wor-ragnarok-v1"] = {
  slot = 3,
  world = { map = 1, x = 115, y = 38 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D7, 1, "LOCKE found (_cc2b43)" },
    { 0x00B6, 1, "Ragnarok taken (_cc0b1e)" },
    { 0x00B8, 1, "the Cursed Shld given (_cc0b70)" },
    { 0x06C0, 0, "the inn's lock picked (_cc0a9e)" },
    { 0x06C1, 0, "the weapon shop's lock picked (_cc0aae)" },
    { 0x06C2, 0, "the relic shop's lock picked (_cc0abe)" },
    { 0x06C3, 0, "the treasure room's lock picked (_cc0ace)" },
    { 0x06C4, 0, "the Cursed Shld door's lock picked (_cc0ade)" },
    { 0x06C5, 0, "the item shop's lock picked (_cc0aee)" },
  },
  party = {
    size = 4,                     -- LOCKE, TERRA, CELES and RELM
    members = {
      { 0x01, "LOCKE" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 115, "the Falcon parked at x 115 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 38, "the Falcon parked at y 38 (save-block cell $1F63)" },
    { 0x1A6B, 0x01, 0x01, "Ragnarok owned (esper bit 16, $1A69 + 2)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-veldt-cave-v1: the Veldt cave's save point, map 353 (57,44), after
-- the Veldt (GAU joined after a battle: MiscAIEffect_03 sets $1EDF bit 3)
-- and the cave's first half: the dog (_cb799f: $0195), the three chests,
-- the wall (_cb79e6: $016E).  The dog's master and the SrBehemoth
-- (_cb7a18: $0199), the father's house and Duncan's are ahead.  TERRA,
-- CELES, RELM and GAU seated (docs/design/route-wor-gau.md).  The retry
-- point for the SrBehemoth.  No timer.
M.contracts["wor-veldt-cave-v1"] = {
  slot = 3,
  field = { map = 353, x = 57, y = 44 },   -- the vanilla save point (353 NPC_1)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x0195, 1, "the dog met in the cave (_cb799f)" },
    { 0x016E, 1, "the cave's wall open (_cb79e6)" },
    { 0x0199, 0, "the dog's master not yet found (_cb7a18)" },
  },
  party = {
    size = 4,                     -- TERRA, CELES, RELM and GAU
    members = {
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x0B, "GAU" },
    },
  },
  ram = {
    { 0x1EDF, 0x08, 0x08, "GAU available ($1EDF bit 3, MiscAIEffect_03)" },
    { 0x1E57, 0x80, 0x80, "the Rage Ring's chest open (treasure bit $0BF)" },
    { 0x1E58, 0x03, 0x03, "the monster chest and the Striker's open (treasure bits $0C0, $0C1)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-gau-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Duncan's house north-east of Narshe (139,21), after the Veldt cave: the
-- SrBehemoth beaten and SHADOW carried to Strago's house (_cb7a18 ..
-- _cb7ccf: $0199), the Memento Ring, Thamasa's item counter, SHADOW gone to
-- the Colosseum as the party left the town (_cb7d69: $019F), the father's
-- house (_cb6527 ..: $0245, $0249) and Duncan's (_cc0bd8: $02AF, Bum Rush).
-- SABIN, GAU, TERRA and CELES seated (docs/design/route-wor-gau.md).  No
-- timer.
M.contracts["wor-gau-v1"] = {
  slot = 3,
  world = { map = 1, x = 139, y = 21 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x0199, 1, "the dog's master found, the SrBehemoth beaten (_cb7a18)" },
    { 0x019F, 1, "SHADOW left Thamasa for the Colosseum (_cb7d69)" },
    { 0x0245, 1, "GAU's father found (_cb6527)" },
    { 0x0249, 1, "the father's scene done, GAU back (_cb6639 ..)" },
    { 0x02AF, 1, "Duncan's Bum Rush taught (_cc0bd8)" },
  },
  party = {
    size = 4,                     -- SABIN, GAU, TERRA and CELES
    members = {
      { 0x05, "SABIN" },
      { 0x0B, "GAU" },
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 139, "the Falcon parked at x 139 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 21, "the Falcon parked at y 21 (save-block cell $1F63)" },
    { 0x1EDF, 0x08, 0x08, "GAU available ($1EDF bit 3)" },
    { 0x1D28, 0x80, 0x80, "SABIN knows Bum Rush ($1D28 bit 7, give_blitz)" },
    { 0x1E5C, 0x08, 0x08, "the Memento Ring's chest open (treasure bit $0E3)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-belly-v1: the Zone Eater's belly's save point, map 279 (24,4), after
-- Triangle Island (the Zone Eater's Engulf: battle_main.asm @4807,
-- VehicleEvent_05) and the bridge (276: the conductors, the jumps, the door
-- (21,33)).  The crushing room and GOGO (_cb81c6: $00D4) are ahead.  TERRA,
-- CELES, RELM and STRAGO seated (docs/design/route-wor-gogo.md).  The retry
-- point for the crushing room.  No timer: the room's starts as the party
-- enters it.
M.contracts["wor-belly-v1"] = {
  slot = 3,
  field = { map = 279, x = 24, y = 4 },   -- the vanilla save point (279 NPC_1)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D4, 0, "GOGO not yet met (_cb81c6)" },
  },
  party = {
    size = 4,                     -- TERRA, CELES, RELM and STRAGO
    members = {
      { 0x00, "TERRA" },
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x07, "STRAGO" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-gogo-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Thamasa (250,229), after the crushing room, GOGO (_cb81c6: $00D4), the
-- Warp Stone out, the cabin (STRAGO, RELM, GOGO, TERRA), GOGO's commands,
-- Thamasa's item counter and Gungho's door (_cb75bf/_cb75d5: $019A, Ebot's
-- Rock's mouth open).  Ebot's Rock and Hidon are ahead
-- (docs/design/route-wor-gogo.md).  No timer.
M.contracts["wor-gogo-v1"] = {
  slot = 3,
  world = { map = 1, x = 250, y = 229 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D4, 1, "GOGO met (_cb81c6)" },
    { 0x019A, 1, "Gungho's door: Ebot's Rock open (_cb75d5)" },
    { 0x019C, 0, "Hidon not yet beaten (_cb71d2)" },
  },
  party = {
    size = 4,                     -- STRAGO, RELM, GOGO and TERRA
    members = {
      { 0x07, "STRAGO" },
      { 0x08, "RELM" },
      { 0x0C, "GOGO" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 250, "the Falcon parked at x 250 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 229, "the Falcon parked at y 229 (save-block cell $1F63)" },
    { 0x1617 + 37 * 12, 0xFF, 0x0C, "GOGO's second command Lore" },
    { 0x1618 + 37 * 12, 0xFF, 0x09, "GOGO's third command Tools" },
    { 0x1619 + 37 * 12, 0xFF, 0x01, "GOGO's fourth command Item" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-ebot-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Thamasa (250,231, where Hidon's scene parks it), after Ebot's Rock: the coral, the hungry chest fed
-- ($01F9 is a map switch; the chest's door stays open: $055D clear), Hidon
-- beaten (_cb71d2: $019C), the scene in Strago's house, and Thamasa's item
-- counter.  The Opera House and Doom Gaze are ahead
-- (docs/design/route-wor-gogo.md).  No timer.
M.contracts["wor-ebot-v1"] = {
  slot = 3,
  world = { map = 1, x = 250, y = 231 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D4, 1, "GOGO met (_cb81c6)" },
    { 0x019C, 1, "Hidon beaten (_cb71d2)" },
    { 0x0387, 1, "the Dirt Dragon still on the Opera House's stage" },
  },
  party = {
    size = 4,                     -- STRAGO, RELM, GOGO and TERRA
    members = {
      { 0x07, "STRAGO" },
      { 0x08, "RELM" },
      { 0x0C, "GOGO" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 250, "the Falcon parked at x 250 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 231, "the Falcon parked at y 231 (save-block cell $1F63; Hidon's scene, :54632)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-opera-v1: the World of Ruin map, on foot on the Falcon's tile by the
-- Opera House (30,182), after the Dirt Dragon (event battle 134: $0387
-- clear) and Doom Gaze (DoomGazeDefeated: $1DD2 bit 0, Bahamut).  CELES,
-- RELM, GOGO and STRAGO seated (docs/design/route-wor-gogo.md).  The Gogo
-- arc's end and the next arc's boot.  No timer.
M.contracts["wor-opera-v1"] = {
  slot = 3,
  world = { map = 1, x = 30, y = 182 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00D4, 1, "GOGO met (_cb81c6)" },
    { 0x019C, 1, "Hidon beaten (_cb71d2)" },
    { 0x0387, 0, "the Dirt Dragon gone from the stage (_cab6d6)" },
  },
  party = {
    size = 4,                     -- CELES, RELM, GOGO and STRAGO
    members = {
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x0C, "GOGO" },
      { 0x07, "STRAGO" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 30, "the Falcon parked at x 30 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 182, "the Falcon parked at y 182 (save-block cell $1F63)" },
    { 0x1DD2, 0x01, 0x01, "Doom Gaze beaten ($1DD2 bit 0: world/ctrl.asm @6ee8 no longer draws it)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-dream-v1: the save point in the dream's Doma (map 126 (8,8), shown on
-- the arrival: $0548), inside CYAN's dream (Doma Castle's bed, _cb82b1):
-- after the dreamscape and the three Dream Stooges (event battle 90:
-- _cb8bd1, $0179), the dream's train (the scene at (88,8): _cb9335, $0197;
-- the first car's check: _cb8ec1, $017A) and the cave below its engine
-- (Magitek armor, off on the drop: _cb94e7).  CELES, RELM and TERRA walk it;
-- CYAN is the dream's.  Wrexsoul is ahead (docs/design/route-wor-dreams.md).
-- No timer.
M.contracts["wor-dream-v1"] = {
  slot = 3,
  field = { map = 126, x = 8, y = 8 },   -- the dream's save point (126 NPC_4)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x0179, 1, "the Dream Stooges beaten (_cb8bd1)" },
    { 0x0197, 1, "the dream's train: the scene at (88,8) seen (_cb9335)" },
    { 0x017A, 1, "the dream's train: the first car's check passed (_cb8ec1)" },
    { 0x00DA, 0, "CYAN's dream not yet ended (_cb97d6)" },
  },
  party = {
    size = 3,                     -- CELES, RELM and TERRA (CYAN is the dream's)
    members = {
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-doma-v1: the World of Ruin map, on foot on the Falcon's tile by Doma
-- Castle (170,75), after CYAN's dream: Wrexsoul (event battle 92), the wake
-- in the King's room ($00DA, every SwdTech: give_bushido) and the Magicite
-- Alexandr (_cb9a7a).  CELES, RELM, CYAN and TERRA seated.  The Ancient
-- Castle is ahead (docs/design/route-wor-dreams.md).  No timer.
M.contracts["wor-doma-v1"] = {
  slot = 3,
  world = { map = 1, x = 170, y = 75 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00DA, 1, "CYAN's dream ended (_cb97d6)" },
    { 0x0549, 0, "Alexandr taken from the King's room (_cb9a7a)" },
    { 0x02DF, 0, "the Ancient Castle not yet entered (_cc1a60)" },
  },
  party = {
    size = 4,                     -- CELES, RELM, CYAN and TERRA
    members = {
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 170, "the Falcon parked at x 170 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 75, "the Falcon parked at y 75 (save-block cell $1F63)" },
    { 0x1CF7, 0xFF, 0xFF, "CYAN knows every SwdTech ($1CF7: give_bushido)" },
    { 0x1A6A, 0x40, 0x40, "Alexandr owned (esper 14: $1A69 + 1, bit 6)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-ancient-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Figaro Castle on the Kohlingen side (49,58), after the Ancient Castle: the
-- flashback ($02DF), Odin, the queen's statue (Raiden: $02DD), the Blue
-- Dragon (event battle 137: $06A1 clear), and the castle's two rides back
-- to the Kohlingen side ($00DC).  CELES, RELM, CYAN and TERRA seated.  The
-- Dreams arc's end and the next arc's boot (docs/design/route-wor-dreams.md).
-- No timer.
M.contracts["wor-ancient-v1"] = {
  slot = 3,
  world = { map = 1, x = 49, y = 58 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x00DA, 1, "CYAN's dream ended (_cb97d6)" },
    { 0x02DF, 1, "the Ancient Castle's flashback seen (_cc1a60)" },
    { 0x02DD, 1, "the queen's statue: Odin became Raiden (_cc1f49)" },
    { 0x06A1, 0, "the Blue Dragon gone from the queen's floor (_cc205b)" },
    { 0x00DC, 1, "Figaro Castle on the Kohlingen side (_ca6931)" },
  },
  party = {
    size = 4,                     -- CELES, RELM, CYAN and TERRA
    members = {
      { 0x06, "CELES" },
      { 0x08, "RELM" },
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 49, "the Falcon parked at x 49 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 58, "the Falcon parked at y 58 (save-block cell $1F63)" },
    { 0x1A6A, 0x50, 0x50, "Raiden and Alexandr owned (espers 12 and 14: $1A69 + 1, bits 4 and 6)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-colosseum-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Maranda, after the Colosseum: the Striker wagered against SHADOW himself,
-- who joined ($02F3: _cb78d9), and the wagers after it; the cabin seated
-- SHADOW, CELES, CYAN and TERRA, and Maranda's weapon counter sold SHADOW his
-- skeans and edges.  The Colosseum & Shadow arc's end and the next arc's boot
-- (docs/design/route-wor-colosseum.md).  No timer.
M.contracts["wor-colosseum-v1"] = {
  slot = 3,
  world = { map = 1, x = 69, y = 183 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02F3, 1, "SHADOW recruited at the Colosseum (_cb78d9)" },
    { 0x01EF, 0, "SHADOW no longer waits at the Colosseum (_cb78d9)" },
  },
  party = {
    size = 4,                     -- SHADOW, CELES, CYAN and TERRA
    members = {
      { 0x03, "SHADOW" },
      { 0x06, "CELES" },
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 69, "the Falcon parked at x 69 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 183, "the Falcon parked at y 183 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-desert-v1: the World of Ruin map, on foot on the Falcon's tile by
-- Maranda again (69,183), where the line left it, after the dinosaur
-- forest's grind and the Cactrot desert (world group 111) south of the
-- town: SHADOW, CELES, CYAN and TERRA seated.  The second grind before
-- Kefka's Tower, and its boot (docs/design/route-wor-side-trips.md).  No
-- timer.
M.contracts["wor-desert-v1"] = {
  slot = 3,
  world = { map = 1, x = 69, y = 183 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02F3, 1, "SHADOW recruited at the Colosseum (_cb78d9)" },
  },
  party = {
    size = 4,                     -- SHADOW, CELES, CYAN and TERRA
    members = {
      { 0x03, "SHADOW" },
      { 0x06, "CELES" },
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 69, "the Falcon parked at x 69 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 183, "the Falcon parked at y 183 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-factory-v1: Kefka's Tower, the factory's save point, map 410
-- (37,17), beside Inferno (event battle 114, not yet fought), with the three
-- parties in the tower: party 3 walking on the save point, parties 1 and 2
-- where EnterKefkasTower set them down on map 334 (docs/design/
-- route-wor-kefka-tower.md section 5).  Inferno's retry point.  No timer.
M.contracts["wor-kt-factory-v1"] = {
  slot = 3,
  field = { map = 410, x = 37, y = 17 },   -- the factory's save point (410 NPC_2)
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x01CE, 1, "party switching on (EnterKefkasTower)" },
    { 0x02BE, 1, "inside Kefka's Tower (EnterKefkasTower; cleared by _cc0f7d)" },
    { 0x00BD, 0, "Inferno not yet fought (_cc1872)" },
  },
  party = {
    size = 12,
    members = {
      { 0x00, "TERRA", 1 }, { 0x08, "RELM", 1 }, { 0x04, "EDGAR", 1 }, { 0x09, "SETZER", 1 },
      { 0x06, "CELES", 2 }, { 0x07, "STRAGO", 2 }, { 0x01, "LOCKE", 2 }, { 0x0A, "MOG", 2 },
      { 0x02, "CYAN", 3 }, { 0x03, "SHADOW", 3 }, { 0x05, "SABIN", 3 }, { 0x0C, "GOGO", 3 },
    },
  },
  parties = { [1] = { map = 334, x = 9, y = 16 }, [2] = { map = 334, x = 43, y = 21 } },
  walking = 3,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-inferno-v1: Kefka's Tower, the factory's save point again, map 410
-- (37,17), after Inferno (event battle 114: $00BD set, _cc1872), the three
-- parties in the tower as wor-kt-factory-v1 left them (docs/design/
-- route-wor-kefka-tower.md section 6).  No timer.
M.contracts["wor-kt-inferno-v1"] = {
  slot = 3,
  field = { map = 410, x = 37, y = 17 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x01CE, 1, "party switching on (EnterKefkasTower)" },
    { 0x02BE, 1, "inside Kefka's Tower (EnterKefkasTower; cleared by _cc0f7d)" },
    { 0x00BD, 1, "Inferno beaten (_cc1872)" },
  },
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 334, x = 9, y = 16 }, [2] = { map = 334, x = 43, y = 21 } },
  walking = 3,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-atma-v1: Kefka's Tower, the save point behind Atma, map 331
-- (76,51), after Atma (event battle 112: the save point shown, $06BE,
-- _cc18b4): party 2 walking there, party 3 on the factory's save point after
-- Inferno, party 1 on its landing (docs/design/route-wor-kefka-tower.md
-- section 6).  No timer.
M.contracts["wor-kt-atma-v1"] = {
  slot = 3,
  field = { map = 331, x = 76, y = 51 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x01CE, 1, "party switching on (EnterKefkasTower)" },
    { 0x02BE, 1, "inside Kefka's Tower (EnterKefkasTower; cleared by _cc0f7d)" },
    { 0x00BD, 1, "Inferno beaten (_cc1872)" },
    { 0x06BE, 1, "Atma beaten: the save point behind him shown (_cc18b4)" },
  },
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 334, x = 9, y = 16 }, [3] = { map = 410, x = 37, y = 17 } },
  walking = 2,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-guardian-v1: Kefka's Tower, Guardian's save point, map 291
-- (12,12), after Guardian (event battle 140: $00BC, _cc1827): party 2
-- walking there, party 1 on the chamber's east plate (355 (43,6)), party 3
-- on its west plate (355 (35,6)); both dragons beaten, the locked door and
-- the chamber's north door open (docs/design/route-wor-kefka-tower.md
-- sections 2 and 5).  No timer.
M.contracts["wor-kt-guardian-v1"] = {
  slot = 3,
  field = { map = 291, x = 12, y = 12 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x01CE, 1, "party switching on (EnterKefkasTower)" },
    { 0x02BE, 1, "inside Kefka's Tower (EnterKefkasTower; cleared by _cc0f7d)" },
    { 0x00BD, 1, "Inferno beaten (_cc1872)" },
    { 0x06BE, 1, "Atma beaten (_cc18b4)" },
    { 0x0080, 1, "337's locked door open (_cc14cd)" },
    { 0x0067, 1, "the chamber's north door open (_cc15f8)" },
    { 0x00BC, 1, "Guardian beaten (_cc1827)" },
    { 0x06B3, 0, "the Gold Dragon beaten: its show-switch clear (_cc18d9)" },
    { 0x06B4, 0, "the Skull Dragon beaten: its show-switch clear (_cc1906)" },
  },
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 355, x = 43, y = 6 }, [3] = { map = 355, x = 35, y = 6 } },
  walking = 2,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-doom-v1: Kefka's Tower, Doom's save point, map 355 (64,11), after
-- Doom (event battle 98: $0072, _cc16d6): party 3 walking there; party 2 on
-- 337 (8,6), where it opened the cell doors ($00D0, _cc16ac); party 1 on
-- the chamber's east plate as wor-kt-guardian-v1 left it (docs/design/
-- route-wor-kefka-tower.md sections 2 and 5).  No timer.
M.contracts["wor-kt-doom-v1"] = {
  slot = 3,
  field = { map = 355, x = 64, y = 11 },
  switches = (function()
    local t = {}
    for _, sw in ipairs(M.contracts["wor-kt-guardian-v1"].switches) do t[#t + 1] = sw end
    t[#t + 1] = { 0x00D0, 1, "the cell doors open (337 (8,6), _cc16ac)" }
    t[#t + 1] = { 0x0072, 1, "Doom beaten (_cc16d6)" }
    return t
  end)(),
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 355, x = 43, y = 6 }, [2] = { map = 337, x = 8, y = 6 } },
  walking = 3,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- The switches every tower save after Doom's holds (wor-kt-doom-v1's) and
-- `more`, a fresh list for each contract below
M.ktAfterDoom = function(more)
  local t = {}
  for _, sw in ipairs(M.contracts["wor-kt-doom-v1"].switches) do t[#t + 1] = sw end
  for _, sw in ipairs(more) do t[#t + 1] = sw end
  return t
end

-- wor-kt-poltergeist-v1: Kefka's Tower, 412's save point (82,47), after
-- the Poltergeist (event battle 100: $0074, _cc174f): party 2 walking there
-- (from 337 (8,6), north through the chamber); party 1 on the chamber's east
-- plate, party 3 on Doom's save point as wor-kt-doom-v1 left them
-- (docs/design/route-wor-kefka-tower.md sections 2 and 5).  No timer.
M.contracts["wor-kt-poltergeist-v1"] = {
  slot = 3,
  field = { map = 412, x = 82, y = 47 },
  switches = M.ktAfterDoom({
    { 0x0074, 1, "the Poltergeist beaten (_cc174f)" },
  }),
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 355, x = 43, y = 6 }, [3] = { map = 355, x = 64, y = 11 } },
  walking = 2,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-goddess-v1: Kefka's Tower, the Goddess's save point, map 354
-- (12,31), after the Goddess (event battle 99: $0073, _cc1716): party 1
-- walking there, party 2 on 412's save point, party 3 on Doom's (docs/design/
-- route-wor-kefka-tower.md sections 2 and 5).  No timer.
M.contracts["wor-kt-goddess-v1"] = {
  slot = 3,
  field = { map = 354, x = 12, y = 31 },
  switches = M.ktAfterDoom({
    { 0x0074, 1, "the Poltergeist beaten (_cc174f)" },
    { 0x0073, 1, "the Goddess beaten (_cc1716)" },
  }),
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [2] = { map = 412, x = 82, y = 47 }, [3] = { map = 355, x = 64, y = 11 } },
  walking = 1,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-kt-plates-v1: Kefka's Tower, 412's save point (82,47) again, the
-- three statues beaten, party 1 on 411's right plate (115,42) and party 3 on
-- its left (103,43), each holding its bit (_cc193f: $02C6, $02CE; only the
-- tower's exit, _cc0f7d, clears them), party 2 walking on the save point,
-- its bit ($02CA) clear: the third party's step onto the middle plate starts
-- FinalBattle (#274), and Kefka's fight boots from here (docs/design/
-- route-wor-kefka-tower.md sections 2 and 5).  No timer.
M.contracts["wor-kt-plates-v1"] = {
  slot = 3,
  field = { map = 412, x = 82, y = 47 },
  switches = M.ktAfterDoom({
    { 0x0074, 1, "the Poltergeist beaten (_cc174f)" },
    { 0x0073, 1, "the Goddess beaten (_cc1716)" },
    { 0x02C6, 1, "party 1 on a plate of 411 (_cc193f)" },
    { 0x02CE, 1, "party 3 on a plate of 411 (_cc193f)" },
    { 0x02CA, 0, "party 2 not yet on a plate of 411: its step starts FinalBattle" },
  }),
  party = M.contracts["wor-kt-factory-v1"].party,
  parties = { [1] = { map = 411, x = 115, y = 42 }, [3] = { map = 411, x = 103, y = 43 } },
  walking = 2,
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- wor-dino-v1: the World of Ruin map, on foot on the Falcon's tile by the
-- dinosaur forest north of Gau's father's house (195,46), after the grind
-- there (world group 54) until the four stood at Kefka's Tower's target
-- level: SHADOW, EDGAR, CYAN and TERRA seated (EDGAR in CELES's seat: the
-- leveling plan's move 2, docs/design/level-curve.md).  The first grind before
-- Kefka's Tower, and the desert's boot (docs/design/route-wor-side-trips.md).
-- No timer.
M.contracts["wor-dino-v1"] = {
  slot = 3,
  world = { map = 1, x = 195, y = 46 },
  switches = {
    { 0x00A4, 1, "the World of Ruin (:12423)" },
    { 0x02F3, 1, "SHADOW recruited at the Colosseum (_cb78d9)" },
  },
  party = {
    size = 4,                     -- SHADOW, EDGAR, CYAN and TERRA
    members = {
      { 0x03, "SHADOW" },
      { 0x04, "EDGAR" },
      { 0x02, "CYAN" },
      { 0x00, "TERRA" },
    },
  },
  ram = {
    { 0x1F62, 0xFF, 195, "the Falcon parked at x 195 (save-block cell $1F62)" },
    { 0x1F63, 0xFF, 46, "the Falcon parked at y 46 (save-block cell $1F63)" },
    { 0x1189, 0xFF, 0x00, "timer 0 counter low" },
    { 0x118A, 0xFF, 0x00, "timer 0 counter high" },
  },
  sram = {
    { 0x316800, 0x4f, "slot 3 codex magic 'O'" },
    { 0x316801, 0x39, "slot 3 codex magic '9'" },
  },
}

-- ------------------------------------------------------------- the checker --

local function switchVal(id)
  return (M.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1
end

local function partyOf(charId)
  -- $1850+charId is verbbppp (ff6/notes/field-ram.txt:928); the low three
  -- bits are the party the character belongs to, 0 for nobody's.
  -- char_party writes it (field/event.asm:563-585) and RemoveChar zeroes it
  -- (battle_main.asm:11927).
  return M.readByte(0x1850 + charId) & 0x07
end

-- Read every declared field and return the list of mismatches, each already
-- formatted "label: expected X, read Y".  Reads every field before judging,
-- so a failure names all differing fields rather than only the first.
function M.contractDiffs(c)
  local diffs, held = {}, 0
  local function field(label, want, got, hex)
    if type(want) == "function" then want = want() end   -- #566: a value the ROM's tables give
    local fmt = hex and function(v) return string.format("0x%02X", v) end
                     or tostring
    if got == want then
      held = held + 1
      M.log("ok: " .. label .. " = " .. fmt(got))
    else
      diffs[#diffs + 1] =
        string.format("%s: expected %s, read %s", label, fmt(want), fmt(got))
    end
  end

  if c.slot then
    -- $307ff0 is the SRAM last-saved-slot marker, stable in every module
    -- context.  $021f is not used: that cell is wSaveSlotToLoad only while
    -- the menu module owns the $0200 region, and the world module
    -- block-restores its own variable there after any menu closes, so a
    -- contract read through it holds only until the first menu open after
    -- boot.
    field("save slot (SRAM $307ff0)", c.slot,
      emu.read(0x307ff0, emu.memType.snesMemory))
  end
  if c.world then
    -- map 0 is the World of Balance (the default), map 1 the World of Ruin
    field("on the world map (mapId & 0x1ff)", c.world.map or 0, M.mapId() & 0x1ff)
    field("world x", c.world.x, M.worldX())
    field("world y", c.world.y, M.worldY())
  end
  if c.field then
    field("field map (mapId & 0x1ff)", c.field.map, M.mapId() & 0x1ff)
    field("field x", c.field.x, M.fieldX())
    field("field y", c.field.y, M.fieldY())
  end
  if c.switches then
    for _, s in ipairs(c.switches) do
      field(string.format("switch $%04X (%s)", s[1], s[3]), s[2], switchVal(s[1]))
    end
  end
  if c.ram then
    for _, r in ipairs(c.ram) do
      field(string.format("ram $%04X & $%02X (%s)", r[1], r[2], r[4]),
        r[3], M.readByte(r[1]) & r[2], true)
    end
  end
  if c.party then
    if c.party.size then
      local n = 0
      for charId = 0, 15 do
        if partyOf(charId) ~= 0 then n = n + 1 end
      end
      field("party size (COUNTED $1850 assignments, #21)", c.party.size, n)
    end
    if c.party.members then
      -- m[3]: the member's party number in a split dungeon (default 1)
      for _, m in ipairs(c.party.members) do
        field(string.format("%s (char %02X) in party %d", m[2], m[1], m[3] or 1),
          m[3] or 1, partyOf(m[1]))
      end
    end
  end
  -- A split dungeon's save (the Phoenix Cave, Kefka's Tower): where each
  -- party that is not walking stands, its leader's object (M.partyWhere),
  -- which a Continue puts back from the save block's $1F81/$1FD3 copies.
  -- The walking party is the field block above.
  if c.parties then
    for p, w in pairs(c.parties) do
      local m, x, y = M.partyWhere(p)
      field(string.format("party %d stands on map", p), w.map, m or -1)
      field(string.format("party %d stands at x", p), w.x, x or -1)
      field(string.format("party %d stands at y", p), w.y, y or -1)
    end
    field("the walking party ($1A6D)", c.walking or 1, M.readByte(0x1A6D) & 0x07)
  end
  if c.items then
    for _, it in ipairs(c.items) do
      local have = 0
      for i = 0, 255 do
        if M.readByte(0x1869 + i) == it[1] and M.readByte(0x1969 + i) > 0 then
          have = 1
          break
        end
      end
      -- it[4], optional: a charId this item is also allowed to be WORN by
      -- rather than sitting in the bag -- a pickup a route deliberately
      -- equips (a rod on a fighter, say) is still "held", just not in the
      -- $1869 array the plain scan above reads.  Checks the character's
      -- six equip slots ($1600+37*charId+$1F..$24: w/sh/he/ar/r1/r2).
      -- A table of charIds allows any of them (a weapon the route's
      -- kit ladders hand to whoever the draw left it with).
      -- With no wearer named, an item the contract expects held counts on the equip slots of any member who
      -- has joined (event switch $02F0 + c, the party menu's roster): the gear baseline every save holds (#524)
      -- dresses the party from the bag, so a pickup the rule ranks is worn by whoever it suits ("item $35 (Fire
      -- Rod ...) in inventory: expected 1, read 0" at fire-out-v1 on its first replay).  A named wearer (it[4])
      -- stays the only one that counts.
      local wearers = it[4]
      if wearers == nil and it[2] == 1 then
        wearers = {}
        for ch = 0, 13 do
          local sw = 0x02F0 + ch
          if (M.readByte(0x1E80 + (sw >> 3)) >> (sw & 7)) & 1 == 1 then wearers[#wearers + 1] = ch end
        end
      end
      if have == 0 and wearers then
        for _, who in ipairs(type(wearers) == "table" and wearers or { wearers }) do
          local base = 0x1600 + 37 * who
          for slot = 0x1F, 0x24 do
            if M.readByte(base + slot) == it[1] then have = 1; break end
          end
          if have == 1 then break end
        end
      end
      field(string.format("item $%02X (%s) %s inventory", it[1], it[3],
        it[2] == 1 and "in" or "NOT in"), it[2], have)
    end
  end
  if c.sram then
    for _, b in ipairs(c.sram) do
      field(string.format("sram $%06X (%s)", b[1], b[3]),
        b[2], emu.read(b[1], emu.memType.snesMemory), true)
    end
  end
  return diffs, held
end

-- Assert a registered contract; `side` is "entry" or "exit", so the failure
-- says which end of which boundary disagreed.  All diffs are logged as their
-- own lines first (one per field, greppable), then the error line repeats
-- them, so the [ot6] FAIL verdict names what differed.
local function judge(c, key, side)
  local diffs, held = M.contractDiffs(c)
  if #diffs == 0 then
    M.log(string.format("contract %s (%s): all %d fields hold", key, side, held))
    return
  end
  for _, d in ipairs(diffs) do
    M.log("CONTRACT DIFF [" .. key .. "] " .. d)
  end
  error(string.format("contract %s (%s) VIOLATED -- %d field(s) differ: %s",
    key, side, #diffs, table.concat(diffs, "; ")), 0)
end

local function lookup(key)
  local c = M.contracts[key]
  if not c then
    error("unknown contract: " .. tostring(key)
      .. " -- declare it in tools/tests/lib/ot6_contract.lua", 0)
  end
  return c
end

function M.assertContract(key, side) judge(lookup(key), key, side) end

-- The entry contract is the BOOT POINT of a checkpoint-booted segment:
-- the cold Continue has landed and the run is standing where the boundary
-- says it should.  M.bootMark tells the segment runner (lib/ot6.lua), which
-- idles this attempt's seed shift here before the route walks on; on a
-- savestate-booted segment M.loadState marks it instead.
--
-- Before the fields are read, the run must have booted from something:
-- a savestate (M.lastState, whose SRAM rides it) or the SRAM checkpoint
-- run.sh installed (the OT6_SRAM_CHECKPOINT preamble global, lib/compose.py).
-- Which checkpoint is not checked here: checkpoint_negatives.sh hands
-- gen_vector_entry a perturbed copy under another name on purpose, and the
-- fields are what judge a checkpoint's content.  A by-hand
-- run.sh without its configure.py TEST_ENV boots an empty battery (run.sh
-- wipes every .srm before launch), the title's Continue drive starts a New
-- Game instead, and every field then differs for a reason no field names --
-- battle_hudcount's 16-field "save slot expected 3, read 0" (2026-09-29).
local function assertBootedFor(key)
  if M.lastState ~= nil then return end
  local ck = rawget(_G, "OT6_SRAM_CHECKPOINT")
  if ck == nil or ck == "" then
    error(string.format("entry contract %s: this run booted neither a savestate "
      .. "nor an SRAM checkpoint (OT6_SRAM_CHECKPOINT is unset), so the Continue "
      .. "read an empty battery -- run it through ninja, or by hand with "
      .. "OT6_SRAM_CHECKPOINT=tools/tests/checkpoints/%s (configure.py TEST_ENV)",
      key, key), 0)
  end
end

function M.assertEntryContract(key)
  assertBootedFor(key)
  M.assertContract(key, "entry")
  M.bootMark("checkpoint " .. tostring(key))
end
function M.assertExitContract(key)  M.assertContract(key, "exit")  end

-- The pre-save exit check, for the step into a boundary.  That step walks
-- onto the save tile and asserts the boundary table before its final
-- saveState.  The `sram` kind declares properties of the boundary save
-- itself: the bank-$31 codex row checks are what the checkpoint generator
-- seeds and the Save UI then writes into SRAM.  A savestate-booted step
-- carries its fixture's codex bytes instead (battery SRAM rides Mesen
-- savestates; lib/ot6.lua's loadState note), which need not match the
-- boundary SRAM, so the step into a boundary asserts everything else here.
-- The full table, sram included, is asserted at both real boundary moments:
-- by the checkpoint generator after its save (assertExitContract), and by
-- the step out after its cold Continue (assertEntryContract).  `slot` stays
-- in the pre-save set: $307ff0 rides Mesen savestates and proves the chain
-- descends from a slot-3 SRAM load.
function M.assertExitContractPreSave(key)
  local c, pre = lookup(key), {}
  for k, v in pairs(c) do
    if k ~= "sram" then pre[k] = v end
  end
  judge(pre, key, "exit pre-save; sram checked at the boundary save")
end

-- ------------------------------------------ what the battery actually holds --
-- The save SLOT's own copy of the field state, read back out of SRAM.
--
-- CopyGameDataToSRAM (ff6/src/menu/save.asm:42) copies WRAM $1600-$1FFF
-- into $306000 + SRAMSlotPtrs[slot] ($0000 / $0a00 / $1400), so the saved
-- map word is the slot's copy of $1F64, the saved field tile the slot's
-- copy of $1FC0/$1FC1, and the saved world tile its copy of $1F60/$1F61.
-- $307ff0 names the slot the save went to.
--
-- #218: a story generator that means to save at a save point, but whose
-- save step is skipped or lands somewhere else, leaves the battery holding
-- an OLDER save -- and the `gen_seed_*` cutter that lifts the battery, and
-- the manifest that names it, are none the wiser.  Both checkpoints that
-- happened to are re-cut against these reads.  The same three numbers are
-- declared in the checkpoint's manifest.json ("saved") and re-checked from
-- the payload bytes by lib/sram_checkpoint.py, so the claim survives the
-- emulator exiting.
local SLOT_PTR = { [1] = 0x0000, [2] = 0x0a00, [3] = 0x1400 }

function M.savedSlot(slot)
  slot = slot or emu.read(0x307ff0, emu.memType.snesMemory)
  local ptr = SLOT_PTR[slot]
  if ptr == nil then
    error(string.format("savedSlot: $307ff0 reads %s, not a save slot 1..3",
      tostring(slot)), 0)
  end
  local base = 0x306000 + ptr
  local function by(a) return emu.read(base + (a - 0x1600), emu.memType.snesMemory) end
  local word = by(0x1f64) | (by(0x1f65) << 8)
  return {
    slot = slot,
    mapWord = word,
    map = word & 0x1ff,
    x = by(0x1fc0), y = by(0x1fc1),
    worldX = by(0x1f60), worldY = by(0x1f61),
  }
end

-- Assert the slot the game last saved to holds a FIELD save on `map` at
-- (x,y).  Called right after M.saveGame in the generator that cuts a
-- checkpoint, so the run fails at the save rather than three hours later
-- in a lifter.
function M.assertSavedSlot(map, x, y, what, slot)
  local s = M.savedSlot(slot)
  M.log(string.format("[saved] %s: slot %d holds map %d ($%04X) tile (%d,%d), "
    .. "world tile (%d,%d)", what or "the battery", s.slot, s.map, s.mapWord,
    s.x, s.y, s.worldX, s.worldY))
  M.assertEq(s.map, map, (what or "the battery") .. ": saved map")
  M.assertEq(s.x, x, (what or "the battery") .. ": saved tile x")
  M.assertEq(s.y, y, (what or "the battery") .. ": saved tile y")
end

-- ------------------------------------------------------ the ends of a cut --
-- A cut (tools/tests/savestate_graph.py: prev= with checkpoint=) splits the
-- chain at a save.  The leg before it ends with M.saveAtCheckpoint: save
-- there through the real Save UI and assert the checkpoint's contract as
-- its exit.  The leg after it starts with M.bootCheckpoint: Continue that
-- save from the title and assert the same contract as its entry.  In
-- qualification the save it Continues is the tracked checkpoint; in the
-- chain from power-on it is the one the leg before it just made.

local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function onSaveTile(x, y)
  return M.fieldX() == x and M.fieldY() == y
     and (M.readByte(0x1E80 + (0x01BF >> 3)) >> (0x01BF & 7)) & 1 == 1
end

-- Standing on the contract's save tile (field) or world tile, at rest.
local function atBoundary(c)
  if c.world then
    return M.worldMode() and (M.mapId() & 0x1ff) == (c.world.map or 0)
       and M.worldX() == c.world.x and M.worldY() == c.world.y
  end
  -- (the load screen's "This data?" preview holds the slot's map and tile in
  -- the cells read here while the menu module runs: measured on the
  -- wor-dream-v1 Continue, where the A presses stopped on the preview and
  -- the confirm sat unanswered, build/attempts/wt/v035-wor-dreams/lab/gdo1_s0)
  return not M.worldMode() and not M.menuRunning() and (M.mapId() & 0x1ff) == c.field.map
     and M.fieldX() == c.field.x and M.fieldY() == c.field.y
end

-- Walk onto a field save point at (x,y): straight there when the map's
-- BFS reaches it, else to a neighbour the party can reach and a held step
-- onto it, since the save point's sparkle object blocks the BFS.  The
-- neighbour is the tile below it when that one is reachable, else the
-- first reachable of left, right and above, read where the party stands
-- (Darill's Tomb's save point, 300 (122,14), is walled below and above and
-- entered from (121,14)); opts.from = {x, y, dir} names one instead.
-- $01BF (the shared SavePoint script's switch) is the arrival witness.
local SAVE_SIDES = { { 0, 1, "up" }, { -1, 0, "right" }, { 1, 0, "left" }, { 0, -1, "down" } }
function M.stepOntoSavePoint(x, y, opts)
  opts = opts or {}
  local from = opts.from
  local nav = { maxFrames = opts.maxFrames or 8000, playBattles = "tactical" }
  local ph, calm = 0, 0
  local function pickFrom()
    if from then return from end
    if not M.hasControl() then return nil end   -- picked only on a walkable, loaded map
    for _, s in ipairs(SAVE_SIDES) do
      if M.bfsPath(x + s[1], y + s[2]) ~= nil then
        from = { x + s[1], y + s[2], s[3] }
        break
      end
    end
    from = from or { x, y + 1, "up" }
    M.log(string.format("[save point] (%d,%d): approached from (%d,%d), pressing %s", x, y,
      from[1], from[2], from[3]))
    return from
  end
  -- Both choices read the map, so both are made with control (M.hasControl:
  -- the map loaded).  After a menu helper the step runner's reload gate
  -- (M.menuStep) already holds this step until then; the wait here covers
  -- a step reached any other way (a story stretch ending in a battle's
  -- reload), and the approach side is picked only with control, as
  -- M.crossDoor's staging tile (build/attempts/wt/walker-after-menu/).
  return M.seqStep({
    M.call(function() from = opts.from end),
    M.waitUntil(function() return M.hasControl() end, 1200,
      string.format("the save point (%d,%d): a loaded map to plan on", x, y), 1),
    M.cond(function() return M.bfsPath(x, y) ~= nil end,
      { M.navTo(x, y, nav) },
      { M.navTo(function() local p = pickFrom(); return p and p[1] end,
                function() local p = pickFrom(); return p and p[2] end, nav),
        M.withReset(M.driveUntil(function()
          calm = (onSaveTile(x, y) and M.tileAligned()
                  and not M.dialogWaiting()) and calm + 1 or 0
          return calm >= 8
        end, 3000, {
          M.call(function()
            ph = (ph + 1) % 32
            if M.dialogWaiting() then
              M.setPad(ph % 8 < 4 and { "a" } or {}); return
            end
            if onSaveTile(x, y) then M.setPad({}); return end
            M.setPad(ph < 8 and { [from[3]] = true } or {})
          end),
        }, string.format("onto the save point (%d,%d)", x, y)),
        function() ph, calm = 0, 0 end) }),
    M.waitFrames(30),
    M.call(function()
      M.assertEq(onSaveTile(x, y), true, string.format(
        "on the save point (%d,%d) with $01BF set", x, y))
      -- where the save point is, for the care's Tent rule in a split
      -- dungeon (careKernel's tentUsable)
      M.savePointAt = { map = M.mapId() & 0x1ff, x = x, y = y }
    end),
  })
end

-- The producing leg's last steps: save at the checkpoint's place (a field
-- contract walks onto its save point first; a world contract saves where
-- the leg stands, which must be its tile), check the battery holds that
-- save, and assert the whole contract as the exit.
function M.saveAtCheckpoint(key, opts)
  opts = opts or {}
  local c = lookup(key)
  local slot = c.slot or 3
  -- the gear baseline (#524) before the save point: on its tile the SavePoint script re-fires (and the first
  -- save point's tutorial runs), so the dress is made beside it and the save asserts it
  local steps = { M.gearBaseline({ tag = key .. " save: gear baseline", threats = opts.threats, absorbs = opts.absorbs }) }
  if c.field then
    steps[#steps + 1] = M.stepOntoSavePoint(c.field.x, c.field.y)
  else
    steps[#steps + 1] = M.call(function()
      M.assertEq(atBoundary(c), true, string.format(
        "%s: on world %d tile (%d,%d), where the save is made (standing on "
        .. "world=%s map %d (%d,%d))", key, c.world.map or 0, c.world.x,
        c.world.y, tostring(M.worldMode()), M.mapId() & 0x1ff, M.worldX(),
        M.worldY()))
    end)
  end
  steps[#steps + 1] = M.saveGame({ slot = slot, tag = key .. " save", baseline = "assert", threats = opts.threats,
    absorbs = opts.absorbs })
  steps[#steps + 1] = M.call(function()
    if c.field then
      M.assertSavedSlot(c.field.map, c.field.x, c.field.y, key, slot)
    else
      M.assertSavedSlotWorld(c.world.x, c.world.y, key, slot, c.world.map)
    end
    M.assertExitContract(key)
  end)
  return M.seqStep(steps)
end

-- The consuming leg's boot: Continue the battery run.sh installed
-- (OT6_SRAM_CHECKPOINT) from the title, pressing A (only while the screen
-- is lit and the party is not yet on the checkpoint's tile) until it stands
-- there or 1200 frames pass, then wait for control wherever the load
-- landed and assert the contract as the entry, which is what names a
-- checkpoint that landed somewhere else.
function M.bootCheckpoint(key, opts)
  opts = opts or {}
  local c = lookup(key)
  local ph, n = 0, 0
  -- one frame of control is enough: on a save point tile the SavePoint
  -- script re-fires under the party every ~30 frames, so control there
  -- comes and goes
  local function control()
    if M.worldMode() then return M.worldHasControl() end
    return M.hasControl() and M.tileAligned()
  end
  -- The A presses stop once the party stands on the checkpoint's tile, or
  -- after 1200 frames when it never does (a checkpoint for somewhere else;
  -- a Continue lands in 245-351 frames, and the runner's no-progress
  -- watchdog fires at 1800); then the entry contract names what differs
  -- rather than a timeout.
  local SOFT = opts.maxFrames or 1200
  return M.seqStep({
    M.waitFrames(350),
    M.repeatN(5, { M.pressButtons({ "start" }, 8), M.waitFrames(25) }),
    M.waitFrames(120),
    M.withReset(M.driveUntil(function()
      n = n + 1
      return (atBoundary(c) and bright() >= 15) or n > SOFT
    end, SOFT + 60, {
      M.call(function()
        ph = (ph + 1) % 48
        if atBoundary(c) or bright() < 15 then M.setPad({}); return end
        M.setPad(ph < 8 and { "a" } or {})
      end),
    }, "Continue " .. key .. " -> its save tile"), function() ph, n = 0, 0 end),
    M.release(),
    M.waitUntil(function() return control() and bright() >= 15 end, 1800,
      "Continue " .. key .. ": control after the load", 1),
    M.waitFrames(30),
    M.call(function() M.assertEntryContract(key) end),
  })
end

-- From the title (a power-on, or the caller's console Reset, which is its
-- own declared write: a person's button the pad cannot carry), Continue
-- save slot `slot` (1-3) through the load menu: Start until the load
-- menu's slot list (menu state $21) is up, the cursor ($4B) walked to the
-- slot, A, and Yes on "This data?" (state $23, $4B = 0), until the
-- title's Continue hook (Ot6EsperContinue) has run with the slot; then
-- control wherever the save stands, lit.  bootCheckpoint Continues the
-- slot the load menu's cursor starts on (the one last saved); this names
-- the slot.  opts.tag.
function M.continueSlot(slot, opts)
  opts = opts or {}
  local tag = opts.tag or ("Continue slot " .. slot)
  local ZMENUSTATE, ZCURSOR = 0x26, 0x4B
  local seen = { menu = 0, continue = 0 }
  local ph = 0
  local function control()
    if M.worldMode() then return M.worldHasControl() end
    return M.hasControl() and M.tileAligned()
  end
  return M.seqStep({
    M.call(function()
      if not M.continueSlotHooked then
        M.continueSlotHooked = {}
        local g, c = M.sym("GameLoadMenu"), M.sym("Ot6EsperContinue")
        emu.addMemoryCallback(function()
          local s = M.continueSlotHooked.seen
          if s then s.menu = s.menu + 1 end
        end, emu.callbackType.exec, g, g)
        emu.addMemoryCallback(function()
          local s = M.continueSlotHooked.seen
          if s then s.continue = s.continue + 1; s.slot = emu.getState()["cpu.a"] & 0xFF end
        end, emu.callbackType.exec, c, c)
      end
      seen.menu, seen.continue, seen.slot = 0, 0, nil
      M.continueSlotHooked.seen = seen
    end),
    M.waitFrames(350),
    -- the title takes Start or A (battle_newgameloadouts); once the load
    -- menu has started, nothing more is pressed until its slot list is up
    M.driveUntil(function() return seen.menu > 0 end, 3000, {
      M.pressButtons({ "start" }, 6), M.waitFrames(14), M.pressButtons({ "a" }, 6), M.waitFrames(14),
    }, tag .. ": the load menu (GameLoadMenu)"),
    M.release(),
    M.waitUntil(function() return M.readByte(ZMENUSTATE) == 0x21 end, 1200,
      tag .. ": the load menu's slot list", 1),
    M.withReset(M.driveUntil(function() return seen.continue > 0 end, 2400, {
      M.call(function()
        ph = (ph + 1) % 24
        local st, cur = M.readByte(ZMENUSTATE), M.readByte(ZCURSOR)
        local want
        if st == 0x21 then
          want = cur == slot and "a" or (cur < slot and "down" or "up")
        elseif st == 0x23 then
          want = cur == 0 and "a" or "up"           -- "This data?": Yes
        end
        M.setPad((want and ph < 6) and { [want] = true } or {})
      end),
    }, tag .. ": the slot chosen and confirmed"), function() ph = 0 end),
    M.release(),
    M.call(function()
      M.assertEq(seen.slot, slot, tag .. ": the title's Continue loaded the slot")
    end),
    M.waitUntil(function() return control() and bright() >= 15 end, 1800,
      tag .. ": control after the load", 1),
    M.waitFrames(30),
  })
end

-- The world-save form: the map word reads the world (0 the World of
-- Balance, the default; `world` = 1 the World of Ruin) and the tile lives
-- in $1F60/$1F61.
function M.assertSavedSlotWorld(x, y, what, slot, world)
  local s = M.savedSlot(slot)
  M.log(string.format("[saved] %s: slot %d holds map %d ($%04X) world tile "
    .. "(%d,%d)", what or "the battery", s.slot, s.map, s.mapWord,
    s.worldX, s.worldY))
  M.assertEq(s.map, world or 0, (what or "the battery") .. ": saved on the world map")
  M.assertEq(s.worldX, x, (what or "the battery") .. ": saved world x")
  M.assertEq(s.worldY, y, (what or "the battery") .. ": saved world y")
end
