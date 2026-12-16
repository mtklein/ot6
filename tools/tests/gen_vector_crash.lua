-- gen_vector_crash.lua -- the generator that cuts battery checkpoint I,
-- `vector-crash-v1`.

-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- ^ run.sh refuses, before boot, any OT6_SRAM_CHECKPOINT whose manifest
--   declares a different persistent_layout.
local H = dofile("tools/tests/lib/ot6.lua")

local ZMENUSTATE = 0x26
local saveArg = nil
local SAVE_SELECT = 0x14
local ULTROS2 = 0x012d
local TEMP_ELEM = 0x316c10 + ULTROS2
local TEMP_CLASS = 0x316d90 + ULTROS2
local DUMMY = 0x017b            -- the gate set pieces' one formation word

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function partyOf(c) return H.readByte(0x1850 + c) & 0x07 end

-- gen_vector_entry's grind-and-replan world walker.  It ends at the tile,
-- or off the world map for a field map (H.offWorld), not in the Tent's
-- interior (map 3): the walk's own field care can pitch a Tent after a
-- battle, and read as "left the world" the Tent ended the walk wherever it
-- stood (#522, gen_voyage; #528).
local function worldGrind(tx, ty, what)
  local plan, idx, ph = nil, 1, 0
  local W = H.newWalkFighter(what or string.format("worldGrind (%d,%d)", tx, ty))
  return H.driveUntil(function()
    return H.offWorld() or (H.worldX() == tx and H.worldY() == ty
      and H.worldHasControl() and H.worldAligned())
  end, 30000, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then plan = nil; return end
      if not H.worldMode() then H.setPad({}); return end
      if not H.worldHasControl() then plan = nil; H.setPad({}); return end
      if not H.worldAligned() then return end
      if not plan or idx > #plan then plan = H.worldBfs(tx, ty); idx = 1 end
      if not plan then H.setPad({}); return end
      local dir = plan[idx]; idx = idx + 1
      H.setPad({ [dir] = true })
    end),
  }, what or string.format("worldGrind (%d,%d)", tx, ty))
end

-- unconditional held walk (dialogs absorbed, battles fought -- #183); for
-- trigger tiles and scripted stretches where control flickers
local function pressWalk(dir, pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter("pressWalk: " .. what)
  return H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({ [dir] = true })
    end),
  }, what)
end

local tapLever, stepOff = H.tapLever, H.stepOff

local function landed(m, n)
  local cnt, hb = 0, -600
  return function()
    local ok = map() == m and H.hasControl() and H.tileAligned()
           and bright() >= 15 and not H.battleLoadStarted()
           and not H.dialogWaiting() and not H.worldMode()
    cnt = ok and cnt + 1 or 0
    if not ok and H.frame - hb >= 600 then
      hb = H.frame
      H.log(string.format("landed(%d) f%d: map=%d ctl=%s dlg=%s (%d,%d)",
        m, H.frame, map(), tostring(H.hasControl()),
        tostring(H.dialogWaiting()), H.fieldX(), H.fieldY()))
    end
    return cnt >= (n or 20)
  end
end

local function assertGateParty(where)
  H.assertEq(partyOf(0x00), 1, "TERRA in party 1 -- " .. where)
  H.assertEq(partyOf(0x01), 1, "LOCKE in party 1 -- " .. where)
  H.assertEq(partyOf(0x04), 1, "EDGAR in party 1 -- " .. where)
  H.assertEq(partyOf(0x05), 1, "SABIN in party 1 -- " .. where)
end

-- ------------------------------------------------------------ TERRA's kit --
-- The `gate-cave-save-v1` checkpoint this step cold-boots carries TERRA with
-- all five equipment bytes at $FF, because it was cut before
-- gen_gate_cave_save gained its equip stop.  So the same stop runs again
-- here, on the same items out of the same bag, and it is a no-op the day
-- that checkpoint is re-cut -- the guards below skip a slot that is already
-- filled.  The reasoning for the items is in gen_gate_cave_save's header:
-- $0E Blizzard is slash and ice, which is the Sealed Gate area's class key
-- (65.63 % of draws, against pierce's 0.00 %) and an element nothing there
-- absorbs (break-coverage-sealed-gate.md section 5); $6A and $84 are the
-- bag's spare hat and armour, and it holds no spare shield.
local EMPTY = 0xFF
local CH_TERRA = 0
local function gear(c, off) return H.readByte(0x1600 + 37 * c + off) end
local function ordOf(c) return (H.readByte(0x1850 + c) >> 3) & 0x03 end

local function fill(c, pos, slot, id, tag)
  return H.cond(function()
    return gear(c, 0x1F + slot) == EMPTY and H.invCountOf(id) > 0
  end, { H.equipWeapon(pos, id, { slot = slot, tag = tag }) }, {})
end

H.run({ maxFrames = 260000 }, {
  H.waitFrames(350),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  H.waitFrames(120),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(40) }),
  H.waitFrames(300),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(60) }),
  -- The boot tile is the SavePoint trigger: a cold Continue stands the
  -- party on 386 (74,53) and the trigger re-enters every frame, so
  -- hasControl() never settles there.  This is the stood-on-trigger class,
  -- where a trigger tile's script re-fires every frame.
  -- Gate on map, alignment and brightness only; the contract assert is
  -- read-only, and the escape below is an unconditional held press.
  (function() local cnt = 0
    return H.waitUntil(function()
      local ok = map() == 386 and H.tileAligned() and bright() >= 15
             and not H.dialogWaiting() and not H.battleLoadStarted()
      cnt = ok and cnt + 1 or 0
      return cnt >= 10
    end, 3000, "cold Continue to the map-386 save tile (boundary H)", 10)
  end)(),
  H.waitFrames(60),
  H.call(function()
    H.assertEntryContract("gate-cave-save-v1")
    assertGateParty("the H boot")
  end),

  -- ---- 1. out of the save room -------------------------------------------
  pressWalk("down", function()
    return H.fieldY() >= 55 and H.tileAligned()
  end, 1200, "held DOWN off the save-point re-entry tile"),
  H.navTo(73, 58, { playBattles = "tactical", maxFrames = 9000 }),

  -- ---- 1b. TERRA's kit ---------------------------------------------------
  -- Here rather than on the boot tile: the boot tile is the save point's
  -- own trigger and it re-enters every frame, so H.hasControl() never
  -- settles there and H.equipWeapon's back-out drive could not finish.
  -- (73,58) is off the trigger, still inside the save room, and still
  -- before the drop into map 384, which is the first map of the cave
  -- proper.  The char-select row is asserted rather than assumed: the row
  -- is the party's order field ($1850 bits 3-4), so a differently ordered
  -- party would dress the wrong character.
  H.call(function()
    H.assertEq(ordOf(CH_TERRA), 0, "TERRA is char-select row 0")
    H.log(string.format("[kit] TERRA gear before: %02X %02X %02X %02X",
      gear(CH_TERRA, 0x1F), gear(CH_TERRA, 0x20), gear(CH_TERRA, 0x21),
      gear(CH_TERRA, 0x22)))
  end),
  fill(CH_TERRA, 0, 0, 0x0E, "TERRA Blizzard"),
  fill(CH_TERRA, 0, 2, 0x6A, "TERRA Hair Band"),
  fill(CH_TERRA, 0, 3, 0x84, "TERRA LeatherArmor"),
  H.waitUntil(landed(386, 10), 2400,
    "save-room control back after the equip stop", 1),
  H.call(function()
    -- The exit contract for the kit.  Without it an equip stop that
    -- silently did nothing and one that worked report the same green.
    H.assertEq(gear(CH_TERRA, 0x1F) ~= EMPTY, true,
      "TERRA leaves the save room holding a weapon")
    H.log(string.format("[kit] TERRA gear after:  %02X %02X %02X %02X",
      gear(CH_TERRA, 0x1F), gear(CH_TERRA, 0x20), gear(CH_TERRA, 0x21),
      gear(CH_TERRA, 0x22)))
  end),

  pressWalk("down", function() return map() == 384 end, 1200,
    "held DOWN off 386 (73,59) -> 384 (64,12)"),
  H.waitUntil(landed(384, 10), 2400, "384 re-entry", 1),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.fieldX(), 64, "384 re-entry x (short entrance 386 (73,59))")
    H.assertEq(H.fieldY(), 12, "384 re-entry y")
  end),

  H.navTo(58, 18, { playBattles = "tactical", maxFrames = 20000 }),
  (function() local ph, W = 0, H.newWalkFighter("face-UP+A on 384 (58,18)")
    return H.driveUntil(function() return sw(0x01F9) == 1 end, 3000, {
      H.call(function()
        ph = (ph + 1) % 8
        if W.frame() then return end
        if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
        H.setPad(ph < 4 and { up = true, a = true } or { up = true })
      end),
    }, "face-UP+A on (58,18) -> $01F9 (the west span); scripted descent")
  end)(),
  H.waitUntil(landed(384, 15), 3600, "control back after the span descent", 5),
  H.waitFrames(30),
  H.openChest{ stand = { 46, 11 }, face = "right", bit = 125,
               what = "Genji Glove",
               nav = { playBattles = "tactical", maxFrames = 25000 } },

  -- ---- 2. the west traverse: two levers, one teleport ---------------------
  H.navTo(71, 15, { playBattles = "tactical", maxFrames = 20000 }),
  tapLever(0x0174, 900, "tap-once UP+A on (71,15) -> $0174 (the x=76 column)"),
  stepOff({ "down", "left", "right", "up" }, 2400,
    "step off the (71,15) re-entry trigger"),
  H.openChest{ stand = { 71, 31 }, face = "up", bit = 128, what = "Ether",
               nav = { playBattles = "tactical", maxFrames = 25000 } },
  H.openChest{ stand = { 89, 23 }, face = "left", bit = 126, what = "Elixir",
               nav = { playBattles = "tactical", maxFrames = 25000 } },
  H.navTo(104, 17, { playBattles = "tactical", maxFrames = 30000 }),
  tapLever(0x01F5, 900, "tap-once UP+A on (104,17) -> $01F5 (the tower)"),
  H.release(),
  stepOff({ "down", "left", "right" }, 2400,
    "step off the (104,17) toggle (a further A press would toggle it back)"),
  H.openChest{ stand = { 114, 6 }, face = "left", bit = 127, what = "Magicite",
               nav = { playBattles = "tactical", maxFrames = 25000 } },
  H.navTo(121, 22, { playBattles = "tactical", maxFrames = 20000 }),
  pressWalk("down", function()
    return H.fieldX() <= 8 and H.tileAligned()
  end, 2400, "held DOWN onto the (121,23) teleport -> (4,37)"),
  H.waitUntil(landed(384, 10), 3600, "west side after the teleport", 1),
  H.waitFrames(30),
  H.call(function()
    H.screenshot("step_hi_westside")
    H.log(string.format("[west] (%d,%d)", H.fieldX(), H.fieldY()))
  end),

  -- ---- 3. the gate door and the scene -------------------------------------
  -- the door row (9..11,27) is approached from the south (survey G: the
  -- x=9..11 column below it is the only walkway; (12,27) is not walkable),
  -- so the entry point is (10,28), the same tile the scene exits onto
  H.navTo(10, 28, { playBattles = "tactical", maxFrames = 20000 }),
  H.call(function()
    assertGateParty("the gate entry point (field side, before the scene)")
    H.assertEq(sw(0x0079), 0, "$0079 CLEAR at the entry point")
    H.screenshot("step_hi_gate_entry")
  end),
  pressWalk("up", function() return map() == 391 end, 1200,
    "held UP onto the door row (10,27) -> SEALED GATE (391)"),
  H.advanceStory(function()
    return map() == 384 and sw(0x0079) == 1 and H.hasControl()
       and H.tileAligned() and bright() >= 15
  end, 90000, { playBattles = "tactical", spare = { DUMMY } }),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(map(), 384, "back on 384 after the gate scene")
    H.assertEq(H.fieldX(), 10, "scene exit x (load_map 384 {10,28})")
    H.assertEq(H.fieldY(), 28, "scene exit y")
    H.assertEq(sw(0x0079), 1, "$0079 SET -- the gate scene ran")
    H.assertEq(sw(0x0471), 1, "$0471 SET (the scene tail)")
    H.assertEq(sw(0x064D), 1, "$064D SET (the scene tail)")
    assertGateParty("after the gate scene (Terra restored, :46202)")
    H.screenshot("step_hi_post_gate")
  end),

  -- ---- 4. the shortcut out -------------------------------------------------
  H.navTo(5, 42, { playBattles = "tactical", maxFrames = 20000,
    arrive = function() return map() == 382 end }),
  pressWalk("down", function() return map() == 382 end, 1200,
    "held DOWN onto the (5,43) shortcut -> 382 (31,41)"),
  H.waitUntil(landed(382, 10), 2400, "382 via the shortcut", 1),
  -- the mouth is the (25,37)/(25,38) pair: (25,37) is the world entry's
  -- landing, (25,38) the exit tile (short-entrance decode); approach the
  -- landing tile and step DOWN out
  H.navTo(25, 37, { playBattles = "tactical", maxFrames = 15000,
    arrive = function() return H.worldMode() end }),
  pressWalk("down", function() return H.worldMode() end, 1200,
    "held DOWN onto the mouth exit (25,38) -> world (169,194)"),
  H.waitUntil(function()
    return H.worldHasControl() and H.worldAligned() and bright() >= 15
       and H.worldX() ~= 0
  end, 2400, "the world pocket", 5),
  H.waitFrames(30),

  -- ---- 5. the base re-cross, battle 123, the crash -------------------------
  worldGrind(167, 194, "pocket walk -> (167,194)"),
  H.call(function()
    -- the held LEFT below enters the base from this tile and no other (#528)
    H.assertEq(H.worldMode() and H.worldX() == 167 and H.worldY() == 194, true,
      string.format("the pocket walk ends at (167,194), east of the base, on the world map (at (%d,%d), map %d)",
        H.worldX(), H.worldY(), map()))
  end),
  pressWalk("left", function() return not H.worldMode() and map() == 377 end,
    900, "(166,194) -> IMPERIAL BASE east door (30,13)"),
  H.waitUntil(landed(377, 10), 2400, "base east landing", 1),
  H.call(function()
    assertGateParty("the base re-cross (field side, before battle 123)")
  end),
  -- walk west toward the trigger row; _cb280f drives everything from there
  -- to the crash: the scene, $0242=1, the deck, battle 123, the flight,
  -- and control back on map 6 at (16,6) with parent world (83,239)
  H.navTo(9, 17, { playBattles = "tactical", maxFrames = 20000 }),
  pressWalk("left", function() return not H.hasControl() or map() ~= 377 end,
    2400, "held LEFT into the west trigger row -> _cb280f"),
  H.advanceStory(function()
    return map() == 6 and sw(0x007A) == 1 and H.hasControl()
       and H.tileAligned() and bright() >= 15
  end, 120000, { playBattles = "tactical", spare = { DUMMY } }),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(map(), 6, "control back on the wrecked Blackjack (map 6)")
    H.assertEq(sw(0x007A), 1, "$007A SET -- the airship is dead")
    H.assertEq(sw(0x007B), 1, "$007B SET (Vector stands down)")
    H.assertEq(sw(0x01BA), 1, "$01BA SET (crash latch)")
    H.assertEq(sw(0x0242), 1, "$0242 SET -- the base entrance went silent")
    H.assertEq(sw(0x0246), 0, "$0246 CLEAR -- no active airship")
    assertGateParty("after the crash (field side -- battle_event $15's "
      .. "deck roster never leaks out)")
    H.screenshot("step_hi_wreck_deck")
  end),

  -- ---- the airship-dead check: the wheel does not respond -------------------
  -- On a live chain, facing-LEFT+A on the wheel (14,6) opens the $052A
  -- lift-off choice ($0170 is set on this chain).  With the airship dead
  -- ($007A=1, $0176=0), _caf532 EventReturns before any dialog
  -- (event_main.asm:36118-36127).  300 frames of LEFT+A edges must therefore
  -- open nothing.
  H.navTo(14, 6, { playBattles = "tactical", maxFrames = 6000, calmFrames = 8 }),
  -- (the presses are meant to move nothing: the no-effect watchdog stands down for them.  Up to v0.61 the wheel's
  -- script, which returns at once, read as running on some frame starts and passed for an effect; v0.62's replay
  -- read it on none: build/attempts/wt/v062-driver/legs/vector_crash.log)
  H.call(function() H.watchQuiet(420, "300 frames of LEFT+A on the dead wheel, which must open nothing") end),
  (function() local n = 0
    return H.driveUntil(function() n = n + 1; return n >= 300 end, 400, {
      H.call(function()
        H.setPad(n % 8 < 4 and { "a", left = true } or { left = true })
      end),
    }, "300 frames of LEFT+A on the dead wheel")
  end)(),
  H.release(),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 6, "still on map 6 -- the dead wheel opened nothing")
    H.assertEq(H.dialogWaiting(), false,
      "no lift-off choice -- $007A gates the wheel (_caf532)")
    H.assertEq(H.readByte(0x59), 0, "no menu/vehicle takeover")
  end),

  -- ---- 6. off the wreck: deck -> interior -> the hatch ---------------------
  pressWalk("right", function() return map() == 7 end, 1800,
    "held RIGHT along the deck -> door (20,6) -> map 7"),
  H.waitUntil(landed(7, 10), 2400, "map 7 landing", 1),
  -- the hatch (8,36) is reached through the interior stair-teleports
  -- (short-entrance decode): (40,18) -> (50,51), then (50,62) -> (10,30)
  H.navTo(40, 17, { playBattles = "tactical", maxFrames = 9000 }),
  pressWalk("down", function()
    return H.fieldY() >= 45 and H.tileAligned()
  end, 900, "stairs (40,18) -> (50,51)"),
  H.waitFrames(30),
  H.navTo(50, 61, { playBattles = "tactical", maxFrames = 9000 }),
  pressWalk("down", function()
    return H.fieldY() <= 35 and H.tileAligned()
  end, 900, "stairs (50,62) -> (10,30)"),
  H.waitFrames(30),
  H.navTo(8, 36, { playBattles = "tactical", maxFrames = 20000,
    arrive = function() return H.worldMode() end }),
  pressWalk("up", function() return H.worldMode() end, 1200,
    "held UP onto the hatch (8,36) -> world, on foot (_caf4b1)"),
  H.waitUntil(function()
    return H.worldHasControl() and H.worldAligned() and bright() >= 15
       and H.worldX() ~= 0
  end, 3600, "world at the crash site", 5),
  H.waitFrames(45),
  H.call(function()
    H.log(string.format("[crash site] world (%d,%d) ship cells $1F62/63 = "
      .. "(%d,%d) $11FA=%02X $11F3=%02X $1F60/61=(%d,%d)",
      H.worldX(), H.worldY(),
      H.readByte(0x1F62), H.readByte(0x1F63),
      H.readByte(0x11FA), H.readByte(0x11F3),
      H.readByte(0x1F60), H.readByte(0x1F61)))
    H.assertEq(H.worldX(), 83, "crash-site x -- standing on the wreck")
    H.assertEq(H.worldY(), 238, "crash-site y")
    H.assertEq(H.readByte(0x11FA) & 3, 0, "ON FOOT at the crash site")
    H.screenshot("step_hi_crash_site")
  end),

  -- ---- 7. the world battery save at the crash site, boundary I ------------
  -- every save holds the party at its gear baseline (#524, H.gearBaseline)
  H.gearBaseline({ tag = "vector-crash-v1 save: gear baseline" }),
  H.call(function()
    H.assertExitContractPreSave("vector-crash-v1")
    H.assertEq(H.chestOpen(125), true, "Genji Glove bit 125 open (384 (47,11))")
    H.assertEq(H.chestOpen(126), true, "Elixir bit 126 open (384 (88,23))")
    H.assertEq(H.chestOpen(127), true, "Magicite bit 127 open (384 (113,6))")
    H.assertEq(H.chestOpen(128), true, "Ether bit 128 open (384 (71,30))")
    H.screenshot("step_hi_i_tile")
  end),
  H.saveState("vector_crash.mss"),

  -- ---- the real Save UI, slot 3 --------------------------------------------
  (function() local calm, ph = 0, 0
    return H.driveUntil(function()
      calm = (H.readByte(0x59) ~= 0) and calm + 1 or 0
      return calm >= 30
    end, 1800, {
      H.call(function()
        ph = (ph + 1) % 48
        if H.readByte(0x59) ~= 0 then H.setPad({}); return end
        H.setPad(ph < 6 and { "x" } or {})
      end),
    }, "world menu open at the crash site")
  end)(),
  H.waitFrames(30),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == 0x05 end, 600,
    "main menu state", 5),
  H.call(function()
    H.assertEq((H.readByte(0x0201) & 0x80) ~= 0, true,
      "menu-flags $0201 bit7 SET -- the save-enable flow reached the menu")
    local entry = H.sym("CopyGameDataToSRAM")
    emu.addMemoryCallback(function()
      saveArg = emu.getState()["cpu.a"] & 0xff
    end, emu.callbackType.exec, entry, entry)
  end),
  H.driveUntil(function()
    return H.readByte(ZMENUSTATE) == 0x05 and H.readByte(0x4b) == 6
  end, 600, {
    H.pressButtons({ "up" }, 4), H.waitFrames(16),
  }, "main-menu cursor on Save"),
  H.pressButtons({ "a" }, 4),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == SAVE_SELECT end,
    600, "save-slot selection", 5),
  H.driveUntil(function()
    return H.readByte(ZMENUSTATE) == SAVE_SELECT and H.readByte(0x4b) == 2
  end, 600, {
    H.pressButtons({ "down" }, 4), H.waitFrames(16),
  }, "save cursor on slot 3"),
  H.driveUntil(function()
    return saveArg == 3
       and emu.read(0x307ff0, emu.memType.snesMemory) == 3
  end, 1800, {
    H.pressButtons({ "a" }, 4), H.waitFrames(20),
  }, "save confirmed -- CopyGameDataToSRAM ran for slot 3 (exec hook)"),
  H.waitFrames(120),
  H.call(function()
    H.assertEq(emu.read(0x307ff0, emu.memType.snesMemory), 3,
      "SRAM $307ff0 records slot 3")
    H.assertEq(saveArg, 3, "CopyGameDataToSRAM ran for persistent slot 3")
    H.log(string.format("codex witness cells (earned): elem=%02X class=%02X",
      emu.read(0x316810 + ULTROS2, emu.memType.snesMemory),
      emu.read(0x316990 + ULTROS2, emu.memType.snesMemory)))
    H.assertExitContract("vector-crash-v1")
    H.screenshot("step_hi_saved")
  end),
  H.logStep(function()
    return string.format("vector-crash-v1 saved via the real Save UI at "
      .. "frame %d -- the crash-site world save; boundary I of the v0.7 range",
      H.frame)
  end),
})
