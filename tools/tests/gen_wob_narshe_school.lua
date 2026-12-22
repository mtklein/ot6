-- gen_wob_narshe_school.lua -- a branch beside the opening (coverage-v064 gap 10): boot `moogle_cleared`
-- (LOCKE and TERRA on the Narshe streets, map 20, just after the moogles' defence: the first moment a player
-- can walk into the Beginner's House; during the escape, narshe_streets, TERRA is on the cliffs and the town
-- below is out of reach) and do what a curious first-time player does there: talk to the door advisor (who
-- unlocks the door, $0257), go in, read the practice dare beside the monster chest ($025D), open the monster
-- box (map 107 (54,28), treasure bit 138, event battle group 0: formation 0, one Lobo $019) and win it, and
-- open the school's three item chests (107 (61,28) bit 141 Tincture, 106 (54,28) bit 139 Sleeping Bag,
-- 105 (54,28) bit 140 Tonic), then walk back out onto the streets.  Doors and NPCs are school.lua's
-- (docs/design/narshe-school.md).  No leg boots what it leaves (the state `wob_narshe_school`);
-- gen_worldmap goes on from moogle_cleared.
local H = dofile("tools/tests/lib/ot6.lua")

local TERRA, LOCKE = 0, 1
local NAMES = { [TERRA] = "TERRA", [LOCKE] = "LOCKE" }
local TWO = { TERRA, LOCKE }
local MAP_STREETS, MAP_HALL, MAP_LEFT, MAP_MID, MAP_RIGHT = 20, 104, 105, 106, 107
local TONIC, TINCTURE, SLEEPING_BAG = 0xE8, 0xEB, 0xF6
local FIGHT = { tactical = true, boost = true, items = true, healPercent = 50 }
local K = H.worLegKit({ fight = FIGHT, links = {}, names = NAMES })
local map, say, kitLine, settled, bright = K.map, K.say, K.kitLine, K.settled, K.bright

local function settledOn(m)
  return function() return map() == m and H.hasControl() and H.tileAligned() and bright() >= 15 end
end

-- hold a direction onto a door tile until the map changes (school.lua's pressWalk)
local function pressWalk(dir, pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter("school: " .. what)
  return H.withReset(H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({ [dir] = true })
    end),
  }, what), function() ph = 0 end)
end

-- the hall's north doors at y=45, x=93/99/108: a walk to one keeps off the other two (school.lua)
local HALL_DOORS = { 93, 99, 108 }
local function otherHallDoors(x)
  local out = {}
  for _, dx in ipairs(HALL_DOORS) do if dx ~= x then out[#out + 1] = { dx, 45 } end end
  return out
end
local function door(x, y, dir, dest, what, avoid)
  return H.seqStep({
    H.navTo(x, y, { maxFrames = 6000, playBattles = "tactical", fight = FIGHT, avoid = avoid }),
    pressWalk(dir, function() return map() == dest end, 1200, what),
    H.waitUntil(settledOn(dest), 1800, what .. ": control", 5),
    H.waitFrames(20),
    H.call(function() say("route", what) end),
  })
end

-- talk to an advisor and page his box with real presses; each page is screenshotted 12 frames into its wait
local function readAdvisor(obj, id, what)
  local pages, waitAt, ph, done = 0, nil, 0, false
  return H.seqStep({
    H.talkToObj(obj, what),
    H.withReset(H.driveUntil(function() return done end, 6000, {
      H.call(function()
        ph = (ph + 1) % 8
        if H.dialogWaiting() then
          if not waitAt then
            waitAt = H.frame
            pages = pages + 1
            H.assertEq(H.readWord(0x00d0) & 0x1fff, id, string.format("%s: the box on screen is $%04X (page %d)",
              what, id, pages))
          end
          local age = H.frame - waitAt
          if age == 12 then H.screenshot(string.format("wob_narshe_school_%04X_p%d", id, pages)) end
          H.setPad((age > 16 and ph < 4) and { "a" } or {})
          return
        end
        H.setPad({})
        waitAt = nil
        if pages > 0 and H.hasControl() then done = true end
      end),
    }, what .. ": page the box"), function() pages, waitAt, ph, done = 0, nil, 0, false end),
    H.call(function() H.log(string.format("[school] %s: dlg $%04X, %d page(s) read", what, id, pages)) end),
    H.waitFrames(10),
  })
end

-- the box's fight on screen: a few frames into it, and as the party's first turn waits
local shotBattle = false
local function battleShots()
  return H.call(function()
    if shotBattle then return end
    shotBattle = true
    local at, n = nil, 0
    emu.addEventCallback(function()
      if not H.battleActive() then at = nil; return end
      at = at or H.frame
      local age = H.frame - at
      if n < 3 and (age == 90 or age == 300 or age == 600) then
        n = n + 1
        H.screenshot(string.format("wob_narshe_school_box_fight_f%d", age))
      end
    end, emu.eventType.endFrame)
  end)
end

local won
local before = {}
local function bag(tag)
  H.log(string.format("[school] bag %s: Tonic %d, Tincture %d, Sleeping Bag %d", tag, H.invCountOf(TONIC),
    H.invCountOf(TINCTURE), H.invCountOf(SLEEPING_BAG)))
end

H.run({ maxFrames = 200000 }, {
  H.loadState("build/states/moogle_cleared.mss.lua"),
  K.watches(),
  H.waitUntil(function() return H.hasControl() end, 300, "streets control", 5),
  H.call(function()
    H.assertEq(map(), MAP_STREETS, "booted on the Narshe streets (map 20; gen_moogle's moogle_cleared)")
    H.assertEq(K.partyOf(TERRA), 1, "TERRA in party 1 (gen_moogle's moogle_cleared)")
    H.assertEq(K.partyOf(LOCKE), 1, "LOCKE in party 1 (gen_moogle's moogle_cleared)")
    for _, b in ipairs({ 138, 139, 140, 141 }) do
      H.assertEq(H.chestOpen(b), false, string.format("the school's chest bit %d is still closed", b))
    end
    before = { tonic = H.invCountOf(TONIC), tincture = H.invCountOf(TINCTURE), bag = H.invCountOf(SLEEPING_BAG) }
    say("school", "boot")
    bag("at the boot")
    H.log("[kit] " .. kitLine(TWO))
  end),
  battleShots(),
  -- @@setup-end

  -- @@stage door
  -- the door advisor below the door (obj $2A at (33,56), shown while $06A2 is set) speaks $0257 and walks in
  readAdvisor(0x2A, 0x0257, "the door advisor"),
  door(33, 55, "up", MAP_HALL, "Narshe (33,54) -> the Beginner's House"),
  H.call(function() H.screenshot("wob_narshe_school_hall") end),

  -- @@stage right
  door(108, 46, "up", MAP_RIGHT, "hall door x=108 -> right room", otherHallDoors(108)),
  readAdvisor(0x14, 0x025D, "the practice dare beside the monster chest"),
  K.monsterBox({ x = 54, y = 28, bit = 138, form = 0, species = 0x019, what = "the Lobo box (107 (54,28))",
    done = function(line) won = line end }),
  H.call(function() H.screenshot("wob_narshe_school_box_open") end),
  K.chestAt(61, 28, 141, "Tincture", TINCTURE),
  door(57, 35, "down", MAP_HALL, "right room -> hall"),

  -- @@stage middle
  door(99, 46, "up", MAP_MID, "hall door x=99 -> middle room", otherHallDoors(99)),
  K.chestAt(54, 28, 139, "Sleeping Bag", SLEEPING_BAG),
  door(57, 35, "down", MAP_HALL, "middle room -> hall"),

  -- @@stage left
  door(93, 46, "up", MAP_LEFT, "hall door x=93 -> left room", otherHallDoors(93)),
  K.chestAt(54, 28, 140, "Tonic", TONIC),
  door(57, 35, "down", MAP_HALL, "left room -> hall"),

  -- @@stage out
  door(108, 52, "down", MAP_STREETS, "the Beginner's House -> Narshe"),
  H.call(function()
    for _, b in ipairs({ 138, 139, 140, 141 }) do
      H.assertEq(H.chestOpen(b), true, string.format("the school's chest bit %d is open", b))
    end
    H.assertEq(H.invCountOf(TONIC), before.tonic + 1, "the Tonic chest gave one Tonic")
    H.assertEq(H.invCountOf(TINCTURE), before.tincture + 1, "the Tincture chest gave one Tincture")
    H.assertEq(H.invCountOf(SLEEPING_BAG), before.bag + 1, "the Sleeping Bag chest gave one Sleeping Bag")
    H.assertEq(won ~= nil, true, "the Lobo box's fight was won")
    bag("on the way out")
    H.log("[kit] " .. kitLine(TWO))
    H.screenshot("wob_narshe_school_out")
  end),
  H.saveState("wob_narshe_school.mss"),
  H.logStep(function()
    return string.format("wob_narshe_school generated: map %d (%d,%d), TERRA L%d LOCKE L%d, the Lobo box: %s",
      map(), H.fieldX(), H.fieldY(), K.lv(TERRA), K.lv(LOCKE), tostring(won))
  end),
})
