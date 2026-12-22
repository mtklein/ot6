-- gen_wob_vector_guardian.lua -- a branch beside the first Vector visit (coverage-v064 gap 11): boot
-- `vector_entry` (VECTOR, map 242 {32,61}, before the sympathizer's sneak) and walk north into the Imperial
-- Castle's gate instead, as a curious player does.  The door at the top of the town, (29,0), leads into the
-- castle antechamber (map 243); on (11,25) a soldier patrols past (_cc972c, $0137=1), and stepping back onto
-- the row before the door (event_trigger.asm: (15,27) and (15..19,28) -> _cc9781) springs the trap:
-- "SOLDIER: Returner scum!" (_cc9798), two Magitek soldiers ride in, and battle group 75 (formation 445, the
-- Guardian $111, both slots: L71, 50000 HP, invincible from its first turn, "No use!" to every Fight) is met.  A
-- wipe is a game over (_ca5ea9); running from it throws the party back out to the castle door, map 242 {29,0},
-- $0138=1.  The party tries a few turns, then runs.  Both triggers are dead once $007B is set (the Blackjack's crash
-- flight), so `vector_crash` and later states cannot reach this scene.  No leg boots what it leaves (the state
-- `wob_vector_guardian`); gen_vector_sneak goes on from vector_entry.
local H = dofile("tools/tests/lib/ot6.lua")
local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end

local function landed(m, n)
  local cnt = 0
  return function()
    local ok = map() == m and H.hasControl() and H.tileAligned() and bright() >= 15
      and not H.battleLoadStarted() and not H.dialogWaiting() and not H.worldMode()
    cnt = ok and cnt + 1 or 0
    return cnt >= (n or 20)
  end
end

-- held walk: dialogs absorbed with A, a battle fought by the library's walk fighter (gen_vector_crash's)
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

-- ride a scene and fight what it deals: A through dialogs, the walk fighter in battle, hands off otherwise
local function rideFight(pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter(what, { care = false })
  return H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({})
    end),
  }, what)
end

-- The castle approach is patrolled (npc_prop.asm NPCProp::_242, behind $062B until the factory escape): two guards
-- sweep row 6 toward the gate column (objects 26/27, x 24..28 and 30..34), two sweep x=24 and x=34 over rows
-- 14..18 (28/29), all four `_cc941e` ("Hey, YOU! You're Returners!!", battle 28), and three soldiers wander the
-- west yards (21, 30, 31: `_cc93e8`, battle 29).  One that walks into the party throws it back to (34,58) after
-- the fight.  A player watches them and slips past: this walker plans each step two tiles clear of every guard and
-- three of every wanderer (re-read each step), steps away from a wanderer closing in, waits where the next step would be beside one, and fights a catch
-- through and tries again.
local PATROL = { 21, 26, 27, 28, 29, 30, 31 }
local WANDER = { [21] = true, [30] = true, [31] = true }
local DXY = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
local function sneak(tx, ty, maxFrames, what)
  local W = H.newWalkFighter(what)
  local ph, step, waits, caught, inEv, lastLog = 0, nil, 0, 0, false, -1000
  return H.driveUntil(function()
    return map() == 243 or (map() == 242 and H.fieldX() == tx and H.fieldY() == ty and H.hasControl() and H.tileAligned())
  end, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      local up = H.battleLoadStarted() or H.eventRunning()
      if (up and not inEv) or (H.frame - lastLog >= 300 and not up) then
        lastLog = H.frame
        local t = {}
        for _, i in ipairs(PATROL) do
          t[#t + 1] = string.format("%d:(%d,%d)", i, H.readWord(0x086a + i * 0x29) >> 4, H.readWord(0x086d + i * 0x29) >> 4)
        end
        H.log(string.format("[sneak] f%d %s at (%d,%d) face %d; patrols %s", H.frame, up and "CAUGHT/EVENT" or "walking",
          H.fieldX(), H.fieldY(), H.readByte(0x087f + H.readWord(0x0803)), table.concat(t, " ")))
      end
      inEv = up
      if W.frame() then step = nil; return end
      if W.fought() > caught then
        caught = W.fought()
        H.log(string.format("[sneak] caught %d time(s); now at (%d,%d)", caught, H.fieldX(), H.fieldY()))
      end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); step = nil; return end
      if map() ~= 242 or not H.hasControl() then H.setPad({}); step = nil; return end
      local x, y = H.fieldX(), H.fieldY()
      if step then
        if x ~= step.fx or y ~= step.fy then
          if H.tileAligned() then step = nil else return end
        else
          step.n = step.n + 1
          if step.n > 24 then step = nil; H.setPad({}); return end
          H.setPad({ [step.dir] = true }); return
        end
      end
      if not H.tileAligned() then return end
      -- keep clear of every patrol: two tiles (Manhattan) from a guard, three from a wanderer
      local avoid, near = {}, 99
      for _, i in ipairs(PATROL) do
        local ox, oy = H.readWord(0x086a + i * 0x29) >> 4, H.readWord(0x086d + i * 0x29) >> 4
        local r = WANDER[i] and 3 or 2
        for dy = -r, r do for dx = -r, r do
          if math.abs(dx) + math.abs(dy) <= r then avoid[(((oy + dy) & 0xFF) << 8) | ((ox + dx) & 0xFF)] = true end
        end end
        if WANDER[i] then near = math.min(near, math.abs(ox - x) + math.abs(oy - y)) end
      end
      -- a wanderer closing in: step to the neighbour farthest from the wanderers
      if near <= 2 then
        local best, bestD = nil, near
        for _, mv in ipairs({ "up", "down", "left", "right" }) do
          if H.canStep(x, y, mv) then
            local nx, ny = x + DXY[mv][1], y + DXY[mv][2]
            local d = 99
            for i in pairs(WANDER) do
              local ox, oy = H.readWord(0x086a + i * 0x29) >> 4, H.readWord(0x086d + i * 0x29) >> 4
              d = math.min(d, math.abs(ox - nx) + math.abs(oy - ny))
            end
            if d > bestD then best, bestD = mv, d end
          end
        end
        if best then
          step = { dir = best, fx = x, fy = y, n = 0 }
          H.setPad({ [best] = true }); return
        end
      end
      local plan = H.bfsPath(tx, ty, nil, avoid)
      if not plan or #plan == 0 then
        waits = waits + 1
        if waits % 600 == 1 then H.log(string.format("[sneak] f%d waiting at (%d,%d): no clear path", H.frame, x, y)) end
        H.setPad({}); return
      end
      local press = H.movePress(plan[1])
      step = { dir = press, fx = x, fy = y, n = 0 }
      H.setPad({ [press] = true })
    end),
  }, what)
end

-- battle screenshots: the opening, the HUD a while in, and the last frame before the battle ends
local B = { n = 0, words = nil, at = nil, shots = {}, wasUp = false }
local function battleShots(tag)
  return H.call(function()
    emu.addEventCallback(function()
      local up = H.battleActive()
      if up and not B.wasUp then
        B.n = B.n + 1; B.at = H.frame
        B.words = H.formationWords()
        H.log(string.format("[%s] battle %d up f%d: formation words %04X %04X %04X %04X %04X %04X, $11E0=%d",
          tag, B.n, H.frame, B.words[1], B.words[2], B.words[3], B.words[4], B.words[5], B.words[6],
          H.readWord(0x11E0)))
        for _, d in ipairs({ 90, 400, 900 }) do
          B.shots[#B.shots + 1] = { f = H.frame + d, tag = string.format("%s_b%d_f%d", tag, B.n, d) }
        end
      elseif not up and B.wasUp then
        H.log(string.format("[%s] battle %d over f%d (%d frames)", tag, B.n, H.frame, H.frame - (B.at or H.frame)))
        B.shots = {}
      end
      B.wasUp = up
      for i = #B.shots, 1, -1 do
        if H.frame >= B.shots[i].f then H.screenshot(B.shots[i].tag); table.remove(B.shots, i) end
      end
    end, emu.eventType.endFrame)
  end)
end

H.run({ maxFrames = 150000 }, {
  H.loadState("build/states/vector_entry.mss.lua"),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(map(), 242, "booted in Vector (map 242; gen_vector_entry's vector_entry)")
    H.assertEq(sw(0x007B), 0, "$007B CLEAR -- the castle's patrol triggers are live (they die at the crash flight)")
    H.assertEq(sw(0x0137) + sw(0x0138), 0, "$0137/$0138 CLEAR -- the patrol and the fight not yet seen")
    H.log(string.format("[guardian] boot map %d (%d,%d)", map(), H.fieldX(), H.fieldY()))
  end),
  battleShots("wob_vector_guardian"),
  H.fieldCare({ tag = "care before the castle", threshold = 0.95 }),
  -- @@setup-end

  -- @@stage gate: up the town to the castle door
  sneak(29, 1, 60000, "sneak up the castle approach to (29,1)"),
  pressWalk("up", function() return map() ~= 242 end, 900, "castle door 242 (29,0) -> 243 (if the sneak did not step in)"),
  H.call(function() H.log(string.format("[guardian] the door led to map %d (%d,%d)", map(), H.fieldX(), H.fieldY())) end),
  H.waitUntil(landed(243, 10), 2400, "the castle antechamber 243", 1),
  H.call(function()
    H.log(string.format("[guardian] in 243 at (%d,%d)", H.fieldX(), H.fieldY()))
    H.screenshot("wob_vector_guardian_243")
  end),

  -- @@stage patrol: (11,25), the soldier's pass
  H.navTo(11, 25, { maxFrames = 6000, playBattles = "tactical", arrive = function() return sw(0x0137) == 1 end }),
  rideFight(function() return sw(0x0137) == 1 and landed(243, 1)() end, 6000, "the patrol's scene ($0137)"),
  H.waitUntil(landed(243, 20), 3000, "control after the patrol", 1),
  H.call(function()
    H.assertEq(sw(0x0137), 1, "$0137 SET -- the patrol passed")
    H.log(string.format("[guardian] after the patrol at (%d,%d)", H.fieldX(), H.fieldY()))
  end),

  -- @@stage trap: back toward the door: "Returner scum!" and the fight
  (function() local ph = 0
    return H.driveUntil(function() return H.dialogWaiting() or H.battleLoadStarted() end, 3000, { H.call(function()
      ph = (ph + 1) % 8
      if map() ~= 243 or H.eventRunning() or not H.hasControl() then H.setPad({}); return end
      H.setPad({ down = true })
    end) }, "held DOWN toward the door, onto the trigger row: the soldier's call") end)(),
  H.release(),
  H.waitFrames(20),
  H.call(function() H.screenshot("wob_vector_guardian_scum") end),
  -- the Guardian (L71, 50000 HP) turns invincible at its first turn ("Won't let you pass!!") and answers every
  -- Fight with "No use!": the party tries it for a while, as a first-time player does, then runs
  rideFight(function()
    return (H.battleActive() and B.at and H.frame >= B.at + 1500) or (map() == 242 and landed(242, 1)())
  end, 12000, "Returner scum! -> battle 75: try it"),
  H.call(function()
    H.log(string.format("[guardian] f%d trying it: Guardian HP %d, party HP %d %d %d %d; can't run: %s", H.frame,
      H.readWord(0x3BF4 + 8), H.readWord(0x3BF4), H.readWord(0x3BF6), H.readWord(0x3BF8), H.readWord(0x3BFA),
      tostring(H.battleActive() and H.cantRunFrom())))
    H.screenshot("wob_vector_guardian_nouse")
  end),
  H.cond(function() return H.battleLoadStarted() end, {
    H.fleeBattle(9000, { onCantRun = "return" }),
    H.call(function()
      H.log(string.format("[guardian] f%d the run: %s", H.frame, tostring(H.fleeOutcome)))
      H.assertEq(H.fleeOutcome, "fled", "the party ran from the Guardian")
    end),
  }, {}),
  rideFight(function() return map() == 242 and landed(242, 1)() end, 20000, "after the Guardian -> thrown out to 242"),
  H.waitUntil(landed(242, 30), 3000, "control back in Vector", 1),
  H.call(function()
    H.assertEq(B.n >= 1, true, "a battle was fought")
    H.assertEq(H.readWord(0x11E0), 445, "the battle was formation 445 (group 75)")
    H.assertEq(B.words[1], 0x111, "its monster is the Guardian $111")
    H.assertEq(H.readByte(0x1dd1) & 0x01, 0, "b-switch $40 clear: the party was not wiped")
    H.assertEq(sw(0x0138), 1, "$0138 SET -- the trap's scene finished")
    H.log(string.format("[guardian] thrown out: map %d (%d,%d)", map(), H.fieldX(), H.fieldY()))
    H.screenshot("wob_vector_guardian_out")
  end),
  -- the Guardian felled members before the run: revive and heal from the bag, as a player does on the spot
  H.fieldCare({ tag = "care after the Guardian", threshold = H.CARE_BEFORE_FIGHTS }),
  H.call(function()
    local pid, t = H.readByte(0x1A6D) & 0x07, {}
    for c = 0, 15 do
      if H.readByte(0x1850 + c) ~= 0 and (H.readByte(0x1850 + c) & 0x07) == pid then
        local base = 0x1600 + 37 * c
        local hp, mx, st = H.readWord(base + 0x09), H.readWord(base + 0x0B) & 0x3FFF, H.readByte(base + 0x14)
        t[#t + 1] = string.format("c%d %d/%d st1 $%02X", c, hp, mx, st)
        H.assertEq(hp > 0 and (st & 0x80) == 0, true, string.format("party member c%d is alive at the leg's end", c))
      end
    end
    H.log("[guardian] the party at the end: " .. table.concat(t, ", "))
  end),
  H.saveState("wob_vector_guardian.mss"),
  H.logStep(function()
    return string.format("wob_vector_guardian generated at frame %d: \"Returner scum!\", the Guardian (formation "
      .. "445) run from, thrown out at 242 (%d,%d)", H.frame, H.fieldX(), H.fieldY())
  end),
})
