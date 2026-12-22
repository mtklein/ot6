-- @suite slow
-- battle_numsteady: a damage numeral at rest keeps its row while its monster is
-- shaken by the next swing (v0.65, wt/v065-numflicker).
--
-- A numeral rests above its monster's shield line, and above a neighbour's line one
-- to three rows up if its digits would lie on that (Ot6NumLift_ext).  A weapon's
-- strike shakes the monster it hits a pixel to its side and back, on every other
-- frame, and the numeral of the swing before, still up, goes with it, as in
-- unmodified FF6.  Up to v0.64 a numeral whose edge stood just off a neighbour's line
-- went in and out of that line's columns with each step and jumped a row or two up and
-- back with it, up to eight frames at the end of its rest (formation $13F, monster 2,
-- a four-digit hit: 8 pixels; build/attempts/wt/v065-numflicker/).
--
-- Played, nothing written: Continue wor-desert-v1 (the World of Ruin's map by
-- Maranda), lap two world tiles into random battles.  In a battle where a monster
-- stands beside a neighbour's line so (found from the lines and the monsters as they
-- stand, for a three- or four-digit hit; two of the plain's formations, $13F and $143,
-- have one), everyone in turn Fights it with a point spent, for a second swing; any
-- other battle is only fought out.  Until the case has been met on MET frames, within
-- BATTLES battles.
--   RULE steady (lib/ot6.lua M.numSteadyWatch, every monster's numeral in every battle
--     here, in OAM on every frame): a numeral at rest does not change its row while
--     the lines and its monster's place are the same;
--   the screen check (M.hudScreenWatch): no numeral lies on a line.
-- Control: MET frames of a numeral at rest whose shaken place and own place are on
-- different sides of a neighbour's line's edge, so a lift that looks where the
-- numeral stands gives two rows.  Mutant (configure.py): numsway, that lift.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")
local MET, BATTLES = 6, 60

-- the lowest y the digits may have with their left edge at x: Ot6NumLift_ext's own
-- search, looking only where the digits stand
local function wide(k)
  local w = H.readWord((H.sym("OT6_WIDE") & 0xFFFF) + 2 * k)
  return w == 0 and 12 or w
end
local function rowOf(a) return ((a - 0x5400) >> 5) & 31 end
local function top(k, x)
  local a = H.hudAt(k)
  if a == 0 then return nil end
  local R = rowOf(a)
  local t, by = R * 8 - 11, nil
  for r = R - 1, math.max(R - 3, 0), -1 do
    if r * 8 + 7 >= t and r * 8 - 7 <= t then
      for j = 0, 5 do
        local b = H.hudAt(j)
        if b ~= 0 and rowOf(b) == r then
          local left = (b & 31) * 8 - 8
          if x + 31 >= left and x <= left + 7 + 4 * wide(j) then t, by = math.max(r * 8 - 11, 0), j; break end
        end
      end
    end
  end
  return t, by
end

-- frames of a monster's numeral at rest with the case met, and where
local met, where = 0, {}
emu.addEventCallback(function()
  if not H.battleActive() then return end
  for i = 0, 3 do
    local k = H.readByte(0x631e + i) - 4
    if H.readByte(0x631a + i) & 0x7F ~= 0 and k >= 0 and k < 6 and H.readByte(0x6322 + i) >= H.NUM_REST then
      local half = H.readByte(0x6326 + i)
      local own, now = H.hudLkPos(k) & 0xFF, H.readByte(0x800f + 2 * k)
      local a, b = top(k, own - half), top(k, now - half)
      if own ~= now and math.abs(own - now) <= H.NUM_SWAY and a ~= b then
        met = met + 1
        local key = string.format("$%03X monster %d (%d wide, rows for y %d and %d)", H.readWord(0x11E0) & 0x3FF, k,
          2 * half, math.max(a, b), math.min(a, b))
        if not where[key] then where[key] = 0; H.log(string.format("[numsteady] f%d the case met: %s", H.frame, key)) end
        where[key] = where[key] + 1
      end
    end
  end
end, emu.eventType.endFrame)

-- a standing monster beside a neighbour's line so that a pixel's shake either way
-- crosses its edge, for a hit of three or four digits; or nil
local function pick()
  local best
  for k = 0, 5 do
    if H.monStanding(k) and H.hudAt(k) ~= 0 then
      for n = 3, 4 do
        local x = H.readByte(0x800f + 2 * k) - 4 * n
        local t = top(k, x)
        if top(k, x - 1) ~= t or top(k, x + 1) ~= t then best = k end
      end
    end
  end
  return best
end

local plan, battles, target = {}, 0, nil
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local home, away
local function lap()
  local goal, wplan, idx
  return H.driveUntil(function() return H.battleLoadStarted() end, 30000, {
    H.call(function()
      if not H.worldHasControl() or not H.worldSettled() then wplan = nil; H.setPad({}) return end
      if not H.worldAligned() then return end
      local x, y = H.worldX(), H.worldY()
      goal = goal or away
      if wplan == nil or idx > #wplan then
        if x == goal[1] and y == goal[2] then goal = (goal == away) and home or away end
        wplan, idx = H.worldBfs(goal[1], goal[2]), 1
        if not wplan or #wplan == 0 then wplan = nil; H.setPad({}) return end
      end
      local dir = wplan[idx]; idx = idx + 1
      H.setPad({ [dir] = true })
    end),
  }, "a random encounter")
end

H.run({ maxFrames = 1200000 }, {
  H.call(H.hudScreenWatch),
  H.bootCheckpoint("wor-desert-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
  end),
  H.driveUntil(function() return met >= MET and not H.battleLoadStarted() end, 1150000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "numsteady" }) }, {}),
    H.cond(function() return not H.battleLoadStarted() end, { lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.driveUntil(function()
      for k = 0, 5 do if H.hudAt(k) ~= 0 then return true end end
      return not H.battleLoadStarted()
    end, 1200, { H.waitFrames(1) }, "the lines placed", 1),
    H.waitFrames(30),
    H.call(function()
      battles = battles + 1
      H.assertEq(battles <= BATTLES, true, string.format("the case met within %d battles (%d frames of it so far)",
        BATTLES, met))
      target, plan = pick(), {}
      if target then
        for s = 0, 3 do
          local who = H.readByte(0x3ED8 + s * 2)
          if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x3BF4 + s * 2) > 0 then
            plan[#plan + 1] = { who = who, cmd = 0x00, boost = 1, slot = target }
          end
        end
      end
      H.log(string.format("[numsteady] battle %d, formation $%03X: %s", battles, H.readWord(0x11E0) & 0x3FF,
        target and "monster " .. target .. " stands beside a neighbour's line" or "no monster stands so"))
    end),
    H.cond(function() return target ~= nil end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 20000,
        giveUp = function() return met >= MET or not H.monStanding(target) and H.frame % 240 == 0 end }),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "a numeral at rest beside a line, its monster shaken"),
  H.call(function()
    local S = H.hudScreen
    for key, n in pairs(where) do H.log(string.format("[numsteady] %s: %d frames", key, n)) end
    H.log(string.format("[numsteady] %d battles; the case met on %d frames; numerals at rest %d frames, %d with the "
      .. "monster shaken, %d judged", battles, met, S.steady.rest, S.steady.sway, S.steady.judged))
    H.assertEq(met >= MET, true, "control: a numeral at rest shaken across a neighbour's line's edge")
    H.assertEq(S.steady.moves, 0, "RULE steady: every monster's numeral at rest kept its row ("
      .. tostring(S.steady.first) .. ")")
    H.assertEq(S.bad, 0, "the screen check: no violation (" .. tostring(S.firstWhy) .. ")")
  end),
})
