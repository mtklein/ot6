-- gen_wob_banon_yes.lua -- a branch beside gen_banon (coverage-v064 gap 19): from returner_hideout.mss
-- (map 108, the entry hall) through the Returner Hideout exactly as gen_banon walks it (the greeter, the
-- speech, LOCKE, SABIN and EDGAR, the greeter's unlock), but answering "Yes" at BANON's first ask, the
-- answer most first-time players give: "BANON: You will? Really!!", the Gauntlet, and the departure to
-- map 112 (the passage to the Lete River, $0018 set) with TERRA + EDGAR + SABIN + BANON.  Then the
-- Gauntlet is worn through the Relic menu on a member who can wear it with a two-hand-capable weapon
-- (OT6's six weapon classes decide the weapons; ItemProp+19 bit $40 the grip), his off hand emptied
-- through Equip so the grip applies, and the Equip screen shot as it shows that ("L-Hand" gray).
-- Generates one state, which no leg boots: wob_banon_yes.mss on map 112.
-- gen_banon goes on from returner_hideout (three refusals, the Genji Glove).

local H = dofile("tools/tests/lib/ot6.lua")
-- #573: every battle frame of the opening's fights is held to the shield lines'
-- screen invariant (lib/ot6.lua M.hudScreenCheck); a violation fails the leg.
OT6_HUDSCREEN = true
local DOOR = "build/states/returner_hideout.mss.lua"

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end
-- field object i's live tile (object number = the map's NPC record index +
-- 16).  The greeter's own escort moves him from (9,25) to (25,17).
local function objX(i) return H.readWord(0x086a + 0x29 * i) >> 4 end
local function objY(i) return H.readWord(0x086d + 0x29 * i) >> 4 end
local function facing() return H.readByte(0x087f + H.readWord(0x0803)) end

local function where(tag)
  H.log(string.format("[%s] f%d map=%d (%d,%d) $0011=%d $0013=%d $0018=%d " ..
    "$015A=%d $015B=%d $015C=%d $0421=%d $016B=%d " ..
    "| refusals $0014=%d $0015=%d $0016=%d relic $0017=%d",
    tag, H.frame, map(), H.fieldX(), H.fieldY(), sw(0x0011), sw(0x0013),
    sw(0x0018), sw(0x015A), sw(0x015B), sw(0x015C), sw(0x0421), sw(0x016B),
    sw(0x0014), sw(0x0015), sw(0x0016), sw(0x0017)))
end

-- ANTIDOTE is $F2.
local ANTIDOTE = 0xF2
-- the two relics the BANON decision chooses between
local GAUNTLET, GENJI_GLOVE = 0xD0, 0xD1
local GAUNTLET_CH, GAUNTLET_SLOT, SHIELD   -- the wearer, picked from the live records, and his off-hand item
local function roster(tag)
  local out = {}
  for c = 0, 15 do
    if (H.readByte(0x1850 + c) & 0x07) ~= 0 then
      local base = 0x1600 + 37 * c
      out[#out + 1] = string.format("c%d %d/%d hp status1=%02X", c,
        H.readWord(base + 9), H.readWord(base + 11), H.readByte(base + 20))
    end
  end
  H.log(string.format("[roster %s] %s | antidote=%d", tag,
    table.concat(out, "  "), H.invCountOf(ANTIDOTE)))
end

local function seq(steps) return H.cond(function() return true end, steps) end

local function settled(n, extra)
  local cnt = 0
  return function()
    local ok = bright() >= 15 and (not extra or extra())
    cnt = ok and cnt + 1 or 0
    return cnt >= n
  end
end

-- settleField drives past a lingering dialog or encounter without
-- requiring player control ($087C&$0F alternates between 2 and 4 under any
-- async object script).
local function settleField(dstMap, maxF)
  return seq({
    H.waitFrames(90),
    H.advanceStory(settled(20, function()
      return not H.worldMode() and H.tileAligned()
         and not H.battleLoadStarted() and not H.dialogWaiting()
         and (dstMap == nil or map() == dstMap)
    end), maxF or 12000, { playBattles = "tactical" }),
    H.waitFrames(30),
  })
end

local function mapChanged()
  local m0
  return function()
    if m0 == nil then m0 = map() end
    return map() ~= m0
  end
end

-- an ordinary floor-tile entrance: BFS routes straight onto it
local function crossTo(tx, ty, dstMap, what)
  return seq({
    H.logStep(function()
      return string.format("cross %s: (%d,%d) -> (%d,%d) -> map %d",
        what, H.fieldX(), H.fieldY(), tx, ty, dstMap)
    end),
    H.navTo(tx, ty, { maxFrames = 20000, arrive = mapChanged(),
      playBattles = "tactical" }),
    H.release(),
    settleField(dstMap),
    H.call(function()
      H.assertEq(map(), dstMap, what .. ": landed on map " .. dstMap)
      where(what)
    end),
  })
end

-- a door-tile entrance: stage on the neighbour and hold into it, because
-- BFS cannot plan onto a tile that is a wall until CheckDoor opens it
local function crossDoorHold(sx, sy, dir, dstMap, what)
  local aPh = 0
  return seq({
    H.logStep(function()
      return string.format("cross %s: stage (%d,%d) hold %s -> map %d",
        what, sx, sy, dir, dstMap)
    end),
    H.navTo(sx, sy, { maxFrames = 20000, arrive = mapChanged(),
      playBattles = "tactical" }),
    H.release(),
    H.driveUntil(function() return map() ~= 109 and map() ~= 110
                            or map() == dstMap end, 1800, {
      H.call(function()
        aPh = (aPh + 1) % 8
        if H.dialogWaiting() then H.setPad(aPh < 4 and { "a" } or {}); return end
        H.setPad({ [dir] = true })
      end),
    }, what),
    H.release(),
    settleField(dstMap),
    H.call(function()
      H.assertEq(map(), dstMap, what .. ": landed on map " .. dstMap)
      where(what)
    end),
  })
end

local FACE = { up = 0, right = 1, down = 2, left = 3 }
local NEIGHBOURS = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
}
-- EDGAR ($041f) and the guard at (44,14) ($041e) move randomly
-- (npc_prop.asm); LOCKE, SABIN and BANON stand still.  The approach tile is
-- re-resolved at most every 30 frames and facing is computed from the live
-- delta every frame.
local function talkToObj(obj, what, maxF)
  local engaged = false
  local function objAt() return objX(obj), objY(obj) end
  local function adjacent()
    local ox, oy = objAt()
    return math.abs(ox - H.fieldX()) + math.abs(oy - H.fieldY()) == 1
  end
  local apFrame, apPick = -1000, nil
  local function approach()
    if H.frame - apFrame >= 30 then
      apFrame = H.frame
      local ox, oy = objAt()
      apPick = { ox, oy + 1 }
      for _, c in ipairs(NEIGHBOURS) do
        local cx, cy = ox + c[1], oy + c[2]
        if H.bfsPath(cx, cy) then apPick = { cx, cy }; break end
      end
    end
    return apPick
  end
  local function walkStep()
    return H.navTo(function() return approach()[1] end,
                   function() return approach()[2] end, {
      maxFrames = maxF or 20000,
      playBattles = "tactical",
      arrive = function()
        return engaged or (adjacent() and H.hasControl() and H.tileAligned())
      end,
    })
  end
  local function pokeStep(round, budget, hard)
    local started, waited, aPh = 0, 0, 0
    return H.driveUntil(function()
      started = (H.eventRunning() or H.dialogWaiting()) and started + 1 or 0
      if started >= 6 then engaged = true; return true end
      waited = waited + 1
      return not hard and waited > budget
    end, budget + 120, {
      H.call(function()
        aPh = (aPh + 1) % 8
        if waited % 300 == 0 then
          local ox, oy = objAt()
          H.log(string.format("  %s: f%d me=(%d,%d) npc=(%d,%d) adj=%s " ..
            "ctl=%s face=%d", what, H.frame, H.fieldX(), H.fieldY(), ox, oy,
            tostring(adjacent()), tostring(H.hasControl()), facing()))
        end
        if not (H.hasControl() and H.tileAligned() and adjacent()) then
          H.setPad({}); return
        end
        local ox, oy = objAt()
        local dx, dy = ox - H.fieldX(), oy - H.fieldY()
        local dir = dx == 1 and "right" or dx == -1 and "left"
                 or dy == 1 and "down" or "up"
        if facing() ~= FACE[dir] then H.setPad({ [dir] = true }); return end
        H.setPad(aPh < 4 and { "a" } or {})
      end),
    }, string.format("%s: activation round %d", what, round))
  end
  return seq({
    H.call(function() engaged, apFrame, apPick = false, -1000, nil end),
    H.logStep(function()
      local ox, oy = objAt()
      return string.format("%s: obj %d at (%d,%d); party at (%d,%d)",
        what, obj, ox, oy, H.fieldX(), H.fieldY())
    end),
    walkStep(), pokeStep(1, 600, false),
    -- rounds are written out flat: repeatN cannot replay navTo/driveUntil
    -- bodies, because their latched state carries over
    H.cond(function() return not engaged end,
      { walkStep(), pokeStep(2, 900, false) }, {}),
    H.cond(function() return not engaged end,
      { walkStep(), pokeStep(3, 1200, true) }, {}),
    H.release(),
  })
end

-- ride whatever scene just started until `pred` holds on a settled field
local function rideTo(pred, what, maxF)
  return seq({
    H.advanceStory(function()
      return pred() and H.hasControl() and H.tileAligned() and bright() >= 15
         and not H.battleLoadStarted()
    end, maxF or 25000, { playBattles = "tactical" }),
    H.waitFrames(20),
    H.call(function() where(what) end),
  })
end

H.run({ maxFrames = 320000 }, {
  H.loadState(DOOR),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 108, "booted on map 108, the hideout entry hall")
    H.assertEq(H.hasControl(), true, "controllable")
    H.assertEq(sw(0x0011), 0, "$0011 clear -- the speech has not run")
    where("booted")
    roster("booted")
  end),

  -- care stop: a no-op that only logs when nobody needs healing
  H.fieldCare({ tag = "care on arrival", threshold = 0.85 }),

  -- ===================================================================== --
  -- Phase 1: in, past the greeter.  The vestibule on map 109 reaches five
  -- tiles and he is standing on the sixth; the escort is the only way out
  -- of it, and it ends with the party at (22,21).
  -- ===================================================================== --
  crossTo(10, 48, 109, "H1 entry hall -> map 109"),
  H.call(function()
    H.assertEq(sw(0x01F0), 0, "$01F0 clear -- the escort has not run")
    H.assertEq(sw(0x0413), 1, "$0413 set -- the greeter is on the map")
    local p = H.bfsPath(25, 16)
    H.assertEq(p, nil,
      "the vestibule cannot reach door C yet -- the greeter is the wall")
  end),
  talkToObj(16, "the greeter (the escort)"),
  rideTo(function() return map() == 109 and sw(0x01F0) == 1 end,
    "escorted in"),
  H.call(function()
    H.assertEq(sw(0x01F0), 1, "$01F0 set -- the escort ran")
  end),
  -- Control returns before the greeter finishes walking clear of the
  -- corridor, so this waits for the path to open rather than for a frame
  -- count.
  H.waitUntil(function() return H.bfsPath(25, 16) ~= nil end, 3000,
    "the greeter walks clear of door C's approach", 10),
  H.call(function()
    H.log(string.format("greeter now at (%d,%d); (25,16) is %d steps away",
      objX(16), objY(16), #H.bfsPath(25, 16)))
    H.screenshot("wob_banon_yes_escorted")
  end),

  H.navTo(22, 23, { maxFrames = 8000, playBattles = "tactical" }),
  H.release(),
  (function()
    local t, calm = 0, 0
    return H.driveUntil(function()
      t = t + 1
      if H.eventRunning() or not H.hasControl() then calm = 0
      else calm = calm + 1 end
      return calm >= 120
    end, 9000, {
      H.call(function()
        if t % 1200 == 0 then
          H.log(string.format("  [drain] t=%d $E5=%04X calm=%d",
            t, H.readWord(0x00e5), calm))
        end
        H.setPad({})
      end),
    }, "the escort's event tail drains, off the trigger tile")
  end)(),
  H.openChest{ stand = {26, 22}, face = "up", bit = 41, what = "Green Cherry",
               nav = { playBattles = "tactical" } },

  -- ===================================================================== --
  -- PHASE 2: THE SPEECH.  Door C is the only way to Banon's half of map
  -- 110, and it is a door tile, so it is staged rather than planned through.
  -- ===================================================================== --
  crossDoorHold(25, 16, "up", 110, "H2 map 109 -> map 110 EAST (door C)"),
  H.call(function()
    H.assertEq(sw(0x041D), 1, "$041D set -- BANON is here")
    H.assertEq(objX(16), 51, "BANON obj 16 at x=51")
    H.assertEq(objY(16), 50, "BANON obj 16 at y=50")
  end),
  talkToObj(16, "BANON (the speech)"),
  -- the speech reloads map 110 at (21,48): same map id, so $0011 is the
  -- only real arrival signal
  rideTo(function() return map() == 110 and sw(0x0011) == 1 end,
    "after the speech", 40000),
  H.call(function()
    H.assertEq(sw(0x0011), 1, "$0011 set -- the speech ran")
    H.assertEq(sw(0x041D), 0, "$041D clear -- BANON left map 110")
    H.assertEq(sw(0x041F), 1, "$041F set -- EDGAR is an NPC (east)")
    H.assertEq(sw(0x0420), 1, "$0420 set -- LOCKE is an NPC (west)")
    H.assertEq(sw(0x0416), 1, "$0416 set -- SABIN is an NPC on map 109")
    H.log(string.format("the speech left the party at (%d,%d); " ..
      "LOCKE obj 19 at (%d,%d)", H.fieldX(), H.fieldY(), objX(19), objY(19)))
    for _, c in ipairs({ { 27, 49 }, { 27, 47 }, { 26, 48 }, { 28, 48 } }) do
      local p = H.bfsPath(c[1], c[2])
      H.log(string.format("  approach (%d,%d): %s", c[1], c[2],
        p and (#p .. " steps") or "NO PATH"))
    end
    -- TERRA alone: char 0 in, 1/4/5 out
    H.assertEq((H.readByte(0x1850) & 0x07) ~= 0, true, "TERRA in the party")
    H.assertEq((H.readByte(0x1851) & 0x07) ~= 0, false, "LOCKE out")
    H.assertEq((H.readByte(0x1854) & 0x07) ~= 0, false, "EDGAR out")
    H.assertEq((H.readByte(0x1855) & 0x07) ~= 0, false, "SABIN out")
    H.screenshot("wob_banon_yes_speech")
  end),

  -- ===================================================================== --
  -- Phase 3: the three friends.  $015A/$015B/$015C, the lock on _cafa67.
  -- LOCKE is in this room; SABIN is on map 109; EDGAR is back across door C.
  -- ===================================================================== --
  talkToObj(19, "LOCKE ($015A)"),
  rideTo(function() return sw(0x015A) == 1 end, "locke done"),
  H.call(function() H.assertEq(sw(0x015A), 1, "$015A set (LOCKE)") end),

  H.openChest{ stand = {28, 50}, face = "up", bit = 42, what = "Fenix Down",
               item = 0xF0, nav = { playBattles = "tactical" } },

  -- west room -> map 109 by the floor-tile door (22,54)
  crossTo(22, 54, 109, "H3 map 110 WEST -> map 109 (for SABIN)"),
  talkToObj(19, "SABIN ($015B)"),
  rideTo(function() return sw(0x015B) == 1 end, "sabin done"),
  H.call(function() H.assertEq(sw(0x015B), 1, "$015B set (SABIN)") end),

  -- back through door C for EDGAR
  crossDoorHold(25, 16, "up", 110, "H4 map 109 -> map 110 EAST (for EDGAR)"),
  talkToObj(18, "EDGAR ($015C)"),
  rideTo(function() return sw(0x015C) == 1 end, "edgar done"),
  H.call(function()
    H.assertEq(sw(0x015C), 1, "$015C set (EDGAR)")
    where("three of three")
  end),

  H.openChest{ stand = {55, 49}, face = "up", bit = 48, what = "Potion",
               item = 0xE9, nav = { playBattles = "tactical" } },

  -- ===================================================================== --
  -- Phase 4: the greeter unlocks BANON, setting $0421.  Every map load
  -- re-inits NPCs from npc_prop, so the greeter is back on his spawn tile
  -- (9,25); talkToObj tracks him live either way.
  -- ===================================================================== --
  crossTo(42, 45, 109, "H5 map 110 EAST -> map 109 (for the greeter)"),
  talkToObj(16, "the greeter (unlock BANON)"),
  rideTo(function() return sw(0x0421) == 1 end, "banon unlocked"),
  H.call(function()
    H.assertEq(sw(0x0421), 1, "$0421 set -- BANON is waiting on map 108")
  end),

  crossTo(9, 30, 108, "H6 map 109 -> map 108 (to BANON)"),
  H.call(function()
    H.assertEq(objX(16), 14, "BANON obj 16 at x=14")
    H.assertEq(objY(16), 49, "BANON obj 16 at y=49")
    H.assertEq(H.invCountOf(GENJI_GLOVE), 0, "no Genji Glove in the bag yet")
    H.assertEq(H.invCountOf(GAUNTLET), 0, "no Gauntlet in the bag yet")
  end),

  -- ===================================================================== --
  -- THE BRANCH: "Yes" at BANON's first ask.  H.dialogChoice walks the
  -- cursor onto row 0 (Yes) and asserts the landed row; the Yes branch
  -- (_cafb99 and the scene before it) gives the Gauntlet, runs _cafba6
  -- ($0013 set, the friends despawned, the fade) and _cb0080, the same
  -- departure to map 112 the third refusal takes.
  -- ===================================================================== --
  H.call(function() H.screenshot("wob_banon_yes_ask") end),
  talkToObj(16, "BANON (the first ask)"),
  H.dialogChoice(0, { ready = "count", maxFrames = 12000,
    what = "BANON's first ask (option 0 = Yes)", tag = "BANON yes",
    done = function() return H.invCountOf(GAUNTLET) > 0 or sw(0x0013) == 1 end }),
  H.release(),
  (function()
    local shots, waiting = 0, false
    return H.advanceStory(function()
      -- the gift's two pages ("A lucky charm. Take it!", then "Received ``Gauntlet''!"), each shot as it waits
      local w = H.dialogWaiting()
      if w and not waiting and shots < 2 and H.invCountOf(GAUNTLET) > 0 then
        shots = shots + 1
        H.screenshot("wob_banon_yes_received_p" .. shots)
      end
      waiting = w
      return map() == 112 and sw(0x0018) == 1 and H.hasControl()
         and H.tileAligned() and bright() >= 15 and not H.battleLoadStarted()
    end, 60000, { playBattles = "tactical" })
  end)(),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 112, "on map 112 -- the passage to the Lete River")
    H.assertEq(sw(0x0013), 1, "$0013 set -- the YES branch ran (_cafba6)")
    H.assertEq(sw(0x0014), 0, "$0014 clear -- no refusal ran")
    H.assertEq(sw(0x0016), 0, "$0016 clear -- the third refusal never ran")
    H.assertEq(H.invCountOf(GAUNTLET), 1,
      "a Gauntlet is in the bag (give_item GAUNTLET, the Yes branch)")
    H.assertEq(H.invCountOf(GENJI_GLOVE), 0,
      "and no Genji Glove -- the two are exclusive, this is the trade")
    H.assertEq(sw(0x0018), 1, "$0018 set -- _cb059f will let the raft board")
    H.assertEq(H.hasControl(), true, "controllable")
    H.assertEq(H.tileAligned(), true, "tile-aligned")
    H.assertEq((H.readByte(0x1850) & 0x07) ~= 0, true, "TERRA in the party")
    H.assertEq((H.readByte(0x1854) & 0x07) ~= 0, true, "EDGAR back")
    H.assertEq((H.readByte(0x1855) & 0x07) ~= 0, true, "SABIN back")
    H.assertEq((H.readByte(0x185e) & 0x07) ~= 0, true, "BANON joined (char 14)")
    H.assertEq((H.readByte(0x1851) & 0x07) ~= 0, false,
      "LOCKE left (he is off to South Figaro)")
    for c = 0, 15 do
      if (H.readByte(0x1850 + c) & 0x07) ~= 0 then
        local base = 0x1600 + 37 * c
        H.log(string.format("char %2d actor=%02X level=%d hp=%d/%d gear %02X %02X %02X %02X %02X %02X",
          c, H.readByte(base), H.readByte(base + 8),
          H.readWord(base + 9), H.readWord(base + 11), H.readByte(base + 0x1F), H.readByte(base + 0x20),
          H.readByte(base + 0x21), H.readByte(base + 0x22), H.readByte(base + 0x23), H.readByte(base + 0x24)))
      end
    end
    where("banon joined (yes)")
    roster("before the Gauntlet")
    H.screenshot("wob_banon_yes_joined")
  end),

  -- ===================================================================== --
  -- The Gauntlet, worn the way a player tries it: on a member who can wear
  -- it and whose main-hand weapon is two-hand capable (ItemProp+19 bit $40),
  -- picked from the live records; then the off hand emptied, so the grip
  -- applies (CheckHandEffects: Gauntlet, a two-hand-capable weapon, the
  -- other hand empty).  The Equip screen is shot whenever it opens on him
  -- with the Gauntlet on: with a shield still held both hand labels are
  -- teal; with the off hand empty, "L-Hand" is drawn gray (_c39975).
  -- ===================================================================== --
  H.call(function()
    local ip = H.sym("ItemProp") & 0x3FFFFF
    for _, ch in ipairs({ 4, 0, 5, 14 }) do
      local base = 0x1600 + 37 * ch
      local w = H.readByte(base + 0x1F)
      local two = w ~= 0xFF and (H.readRomByte(ip + w * 30 + 19) & 0x40) ~= 0
      H.log(string.format("[gauntlet] char %d: main hand $%02X two-hand capable %s, off hand $%02X, "
        .. "can wear the Gauntlet %s, relics %02X %02X", ch, w, tostring(two), H.readByte(base + 0x20),
        tostring(H.canEquipNow(ch, GAUNTLET)), H.readByte(base + 0x23), H.readByte(base + 0x24)))
      if GAUNTLET_CH == nil and two and H.canEquipNow(ch, GAUNTLET) then GAUNTLET_CH = ch end
    end
    H.assertEq(GAUNTLET_CH ~= nil, true,
      "a party member can wear the Gauntlet with a two-hand-capable weapon in hand")
    local base = 0x1600 + 37 * GAUNTLET_CH
    SHIELD = H.readByte(base + 0x20)
    GAUNTLET_SLOT = H.readByte(base + 0x23) == 0xFF and 4 or (H.readByte(base + 0x24) == 0xFF and 5 or 4)
    H.log(string.format("[gauntlet] wearer char %d, relic slot %d", GAUNTLET_CH, GAUNTLET_SLOT))
    -- the menu's shots (reads only): from the moment the Gauntlet is worn, every menu state the game passes
    -- through is logged and shot 20 frames in (at most 8): the Relic menu, vanilla's "Equipment changed"
    -- notice ($6C, CheckReequip: the Gauntlet is one of the relics that re-equip the hands) and the re-equip
    -- it runs (Optimum, $6D, by default: OT6's EquipOptimum puts the best two-hand-capable weapon in the main
    -- hand and leaves the off hand empty), and the Equip screen with its hand labels
    local seen, n = nil, 0
    emu.addEventCallback(function()
      if n >= 12 or not H.menuRunning() then seen = nil; return end
      local b = 0x1600 + 37 * GAUNTLET_CH
      if H.readByte(b + 0x23) ~= GAUNTLET and H.readByte(b + 0x24) ~= GAUNTLET then return end
      local st = H.readByte(0x26)
      local key = string.format("st%02X_hands%02X%02X", st, H.readByte(b + 0x1F), H.readByte(b + 0x20))
      if seen == nil or seen.key ~= key then seen = { key = key, at = H.frame, shot = false } end
      if not seen.shot and H.frame - seen.at >= 20 then
        seen.shot = true
        n = n + 1
        H.screenshot(string.format("wob_banon_yes_menu_%d_%s", n, key))
        H.log(string.format("[gauntlet] menu shot %d: %s (Config's re-equip: $1D4E bit 4 = %d)", n, key,
          (H.readByte(0x1D4E) >> 4) & 1))
      end
    end, emu.eventType.endFrame)
  end),
  H.lazy(function()
    return H.equipLoadout(GAUNTLET_CH, { { GAUNTLET_SLOT, GAUNTLET } }, { tag = "the Gauntlet on" })
  end),
  -- the rule both ways on the Equip screen: his off-hand item (a shield) taken back in hand, the labels
  -- both teal and Bat.Pwr without the grip; then taken off again, "L-Hand" gray and the grip's Bat.Pwr.
  -- (A member who held nothing in the off hand gets only the second screen.)
  H.lazy(function()
    if SHIELD == 0xFF or H.invCountOf(SHIELD) == 0 then
      return H.call(function() H.log("[gauntlet] no off-hand item to take back in hand") end)
    end
    return H.equipLoadout(GAUNTLET_CH, { { 1, SHIELD } }, { tag = string.format("the off hand ($%02X) back on", SHIELD) })
  end),
  H.lazy(function()
    local off = H.readByte(0x1600 + 37 * GAUNTLET_CH + 0x20)
    if off == 0xFF then return H.call(function() H.log("[gauntlet] the off hand is empty") end) end
    return H.removeEquip(GAUNTLET_CH, 1, { tag = string.format("the off hand ($%02X) off, for the grip", off) })
  end),
  H.waitUntil(function() return H.hasControl() and map() == 112 and bright() >= 15 end, 1800,
    "back on the field after the menus", 5),
  H.waitFrames(30),
  H.call(function()
    local base = 0x1600 + 37 * GAUNTLET_CH
    H.assertEq(H.readByte(base + 0x23) == GAUNTLET or H.readByte(base + 0x24) == GAUNTLET, true,
      "the Gauntlet is worn")
    -- the off hand: the re-equip the Gauntlet set off (Optimum) emptied it, or removeEquip did
    H.assertEq(H.readByte(base + 0x20), 0xFF, "the off hand is empty: the grip applies")
    H.assertEq(H.readByte(base + 0x1F) ~= 0xFF, true, "the main hand still holds its weapon")
    H.log(string.format("[gauntlet] char %d wears it: gear %02X %02X %02X %02X %02X %02X", GAUNTLET_CH,
      H.readByte(base + 0x1F), H.readByte(base + 0x20), H.readByte(base + 0x21), H.readByte(base + 0x22),
      H.readByte(base + 0x23), H.readByte(base + 0x24)))
    H.screenshot("wob_banon_yes_field_after")
  end),

  -- exit care stop: the first moment all four party records are visible
  H.fieldCare({ tag = "care before the raft", threshold = 0.85 }),
  H.call(function()
    roster("wob_banon_yes exit")
    -- H.assertPartyStanding: nobody dead, petrified, zombie, poisoned, or
    -- at/below max HP / 8.
    H.assertPartyStanding("wob_banon_yes exit")
  end),
  H.saveState("wob_banon_yes.mss"),
  H.logStep(function()
    return string.format("wob_banon_yes generated at frame %d", H.frame)
  end),
})
