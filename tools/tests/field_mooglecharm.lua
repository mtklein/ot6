-- @suite savestate=wor_tritoch
-- field_mooglecharm.lua -- MOG's Moogle Charm, put on through the Relic menu,
-- stops random battles on the World of Ruin's map (the coverage survey's gap
-- 7: held on the line since wor_narshe, never worn).
--
-- As in FF6, the charm zeroes the world's per-step danger (WorldBattleRateTbl
-- by $11DF's relic bits) before OT6 scales what is left (Ot6DangerStep, the
-- halved encounter rate, docs/PLAYING.md "random battles come half as
-- often").  Played, nothing written: wor_tritoch (UMARO, MOG, TERRA and CELES
-- on the map), the charm from the bag onto MOG's second relic slot, two
-- world tiles lapped:
--   RULE charm: 300 steps with the charm on deal no battle;
--   RULE control: his Peace Ring back in the slot, a battle comes within 300
--     steps of the same lap (so the first rule can fail).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_tritoch.mss.lua"

local MOG, CHARM = 0x0A, 0xDE
local STEPS = 300
local function relic(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end

local home, away, kept
local steps, lastPos = 0, nil
local function lap()
  local goal, wplan, idx
  return H.driveUntil(function() return H.battleLoadStarted() or steps >= STEPS end, 60000, {
    H.call(function()
      if not H.worldHasControl() or not H.worldSettled() then wplan = nil; H.setPad({}) return end
      if not H.worldAligned() then return end
      local x, y = H.worldX(), H.worldY()
      if lastPos == nil or lastPos[1] ~= x or lastPos[2] ~= y then steps = steps + 1; lastPos = { x, y } end
      goal = goal or away
      if wplan == nil or idx > #wplan then
        if x == goal[1] and y == goal[2] then goal = (goal == away) and home or away end
        wplan, idx = H.worldBfs(goal[1], goal[2]), 1
        if not wplan or #wplan == 0 then wplan = nil; H.setPad({}) return end
      end
      local dir = wplan[idx]; idx = idx + 1
      H.setPad({ [dir] = true })
    end),
  }, "a lap of the map")
end

H.run({ maxFrames = 200000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000, "world control"),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + MOG) & 7) ~= 0, true, "MOG is in the party (wor_tritoch)")
    H.assertEq(H.invCountOf(CHARM) > 0, true, "a Moogle Charm is in the bag (Narshe's, wor_narshe)")
    kept = relic(MOG, 5)
    H.assertEq(kept ~= 0xFF and kept ~= CHARM, true, "MOG's second relic slot holds a relic to put back")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
  end),
  H.equipLoadout(MOG, { { 5, CHARM } }, { tag = "MOG: Moogle Charm" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(MOG, 5), CHARM, "MOG wears the Moogle Charm")
    steps, lastPos = 0, nil
  end),
  lap(),
  H.release(),
  H.call(function()
    H.log(string.format("[charm] with the Moogle Charm: %d steps, battle %s", steps, tostring(H.battleLoadStarted())))
    H.assertEq(H.battleLoadStarted(), false, string.format("RULE charm: %d steps with the Moogle Charm deal no battle",
      STEPS))
    H.assertEq(steps >= STEPS, true, string.format("RULE charm: and the %d steps were walked", STEPS))
  end),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 600, "standing", 5),
  H.lazy(function() return H.equipLoadout(MOG, { { 5, kept } }, { tag = "MOG: his relic back" }) end),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(MOG, 5), kept, "MOG wears his own relic again")
    steps, lastPos = 0, nil
  end),
  lap(),
  H.release(),
  H.call(function()
    H.log(string.format("[charm] control, the charm off: the first battle after %d steps", steps))
    H.assertEq(H.battleLoadStarted(), true, string.format("RULE control: without the charm a battle comes within %d "
      .. "steps of the same lap", STEPS))
  end),
  H.fightBattleByMenu(40000),
  H.logStep("[charm] PASS: the Moogle Charm stops the World of Ruin's random battles; without it they come"),
})
