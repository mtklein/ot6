-- gen_wor_cid_dies.lua -- a branch beside the World of Ruin's first leg, gen_wor_start (the coverage survey's gap 9,
-- build/attempts/coverage-v064/REPORT.md: Cid's death, about half of first-time players' path): Continue the
-- `wor-island-v1` battery (CELES alone on the Solitary Island's World of Ruin tile, Cid not yet fed) and feed him the
-- way a player who does not know the fish does: the slow ones, the only ones she can catch without a chase (the -4 and
-- the -16, objects $13 and $14, docs/design/wor-start.md "The fish"), each trip back to his bedside, until his health
-- (event var 7, $1FD0) is 30 or less as she walks in (`_caf42d` sets $00B4).  Then his death ("CELES: Granddad."),
-- the cliff on map 399 (the bird, the leap), the beach (map 400) and Locke's bandana, back into the house, Cid's letter
-- by the bed, down the stairs by the stove to the raft, and the voyage to the World of Ruin's landing.
-- No leg boots what it leaves (the state `wor_cid_dies`); gen_wor_start goes on from the same save with Cid saved.
-- Nothing is written; every catch, talk and step is a button press.  The fish policy reads which object a fish is
-- (reading is full power, docs/TESTING.md); the slow fish are also what a person sees swimming slowly.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local CELES = 6
local MAP_HOUSE, MAP_ISLE, MAP_BEACH, MAP_CLIFF, MAP_SHORE = 397, 396, 398, 399, 400
local OBJ_RAFT, OBJ_LETTER = 0x13, 0x16             -- npc_prop 397 records 4 and 7 (the raft, Cid's letter)
local OBJ_BIRD = 0x10                               -- npc_prop 399 record 0 (the bird on the cliff, _ca54ba)
local GFX_FISH = 0x3A
local BAD = { [0x13] = "-4", [0x14] = "-16" }      -- the two fish the policy catches
local TALK_X, TALK_Y = 99, 38
local LANDING_X, LANDING_Y = 146, 212               -- _ca5633's voyage lands where gen_wor_start's does
local CATCH_GIVEUP = 2400
local TRIP_CAP = 30

local function map() return H.mapId() & 0x1ff end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function health() return H.readWord(0x1FD0) end
local function objOn(i) return H.readByte(0x0867 + 0x29 * i) & 0xC0 == 0xC0 end
local function isFish(i) return objOn(i) and H.readByte(0x0879 + 0x29 * i) == GFX_FISH end
local function objMap(x, y) return H.readByte(0x7E2000 + (y & 0xFF) * 256 + (x & 0xFF)) end
local function facing() return H.readByte(0x087f + H.readWord(0x0803)) end
local function cidWell() return sw(0x00B3) == 1 end
local function cidDead() return sw(0x00B4) == 1 end
local function ready()
  return H.hasControl() and H.tileAligned() and bright() >= 15
    and not H.dialogWaiting() and not H.battleLoadStarted()
end
local DIRS = { { "up", 0, -1, 0 }, { "right", 1, 0, 1 }, { "down", 0, 1, 2 }, { "left", -1, 0, 3 } }
local STEP = { up = { 0, -1 }, right = { 1, 0 }, down = { 0, 1 }, left = { -1, 0 } }

local trip, fed, caught = 0, {}, {}
local dialogs = {}
local function noteDialog(tag)
  local d = H.readWord(0x00D0)
  if dialogs[#dialogs] ~= d then
    dialogs[#dialogs + 1] = d
    H.log(string.format("[cid] %s: dialog $%04X at f%d, map %d", tag, d, H.frame, map()))
  end
end

-- walk onto an exit tile and through it (gen_wor_start's)
local function through(x, y, dir, dst, what)
  local d = STEP[dir]
  local from
  return H.seqStep({
    H.call(function() from = map() end),
    H.navTo(x - d[1], y - d[2], { maxFrames = 3000, playBattles = "tactical",
      arrive = function() return map() ~= from end }),
    H.driveUntil(function() return map() ~= from end, 600, {
      H.call(function() H.setPad({ [dir] = true }) end),
    }, what),
    H.release(),
    H.waitUntil(function() return map() == dst and ready() end, 900, what .. ": far side", 1),
  })
end

local function reachable()
  local seen, list, q = {}, {}, { { H.fieldX(), H.fieldY() } }
  seen[H.fieldY() * 256 + H.fieldX()] = true
  local head = 1
  while head <= #q do
    local c = q[head]; head = head + 1
    list[#list + 1] = c
    for _, m in ipairs(DIRS) do
      local nx, ny = c[1] + m[2], c[2] + m[3]
      if nx >= 0 and ny >= 0 and nx < 64 and ny < 64 and not seen[ny * 256 + nx]
         and H.canStep(c[1], c[2], m[1]) then
        seen[ny * 256 + nx] = true; q[#q + 1] = { nx, ny }
      end
    end
  end
  return seen, list
end

-- the beach: catch the slow fish that swim (the -4 and the -16), giving one up after CATCH_GIVEUP frames
local function fishing()
  local seen, list, target, tStart, ph, arrived, present, skip
  local function reset() seen, list, target, tStart, ph, arrived, present, skip = nil, nil, nil, 0, 0, nil, {}, {} end
  reset()
  local function wanted(i) return BAD[i] ~= nil and isFish(i) and not skip[i] end
  local function anyWanted() for i = 0x10, 0x1F do if wanted(i) then return true end end return false end
  local step = H.driveUntil(function()
    if not arrived then return false end
    for i, _ in pairs(present) do
      if not objOn(i) then
        caught[#caught + 1] = BAD[i]
        H.log(string.format("[cid] trip %d: caught the %s fish (obj %02X) %d frames after arriving; health %d",
          trip, BAD[i], i, H.frame - arrived, health()))
        present[i] = nil
        if target == i then target = nil end
      end
    end
    if target and H.frame - tStart > CATCH_GIVEUP then
      H.log(string.format("[cid] trip %d: left fish %02X after %d frames", trip, target, H.frame - tStart))
      skip[target] = true; target = nil
    end
    return not anyWanted()
  end, 12000, {
    H.call(function()
      ph = (ph + 1) % 8
      if not arrived then
        arrived = H.frame
        seen, list = reachable()
        local f = {}
        for i = 0x11, 0x14 do
          if isFish(i) then f[#f + 1] = string.format("%02X", i) end
          if BAD[i] and isFish(i) then present[i] = true end
        end
        H.log(string.format("[cid] trip %d: the beach at f%d, health %d, fish swimming %s", trip, H.frame, health(),
          #f > 0 and table.concat(f, " ") or "none"))
      end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      if not (H.hasControl() and H.tileAligned()) then H.setPad({}); return end
      local px, py = H.fieldX(), H.fieldY()
      for _, d in ipairs(DIRS) do
        local o = objMap(px + d[2], py + d[3])
        if o < 0x80 and wanted(o >> 1) then
          if facing() ~= d[4] then H.setPad({ [d[1]] = true }); return end
          H.setPad(ph < 4 and { a = true, [d[1]] = true } or { [d[1]] = true })
          return
        end
      end
      if not target or not wanted(target) then
        target = nil
        local best
        for i = 0x11, 0x14 do
          if wanted(i) then
            local k = math.abs(H.objX(i) - px) + math.abs(H.objY(i) - py)
            if not best or k < best then target, best = i, k end
          end
        end
        if not target then H.setPad({}); return end
        tStart = H.frame
      end
      local ox, oy = H.objX(target), H.objY(target)
      local path
      for _, d in ipairs(DIRS) do
        local sx, sy = ox - d[2], oy - d[3]
        if seen[sy * 256 + sx] and not (sx == px and sy == py) then
          local p = H.bfsPath(sx, sy)
          if p and (not path or #p < #path) then path = p end
        end
      end
      if not path then
        local bt, bd
        for _, c in ipairs(list) do
          local dd = math.abs(c[1] - ox) + math.abs(c[2] - oy)
          if not bd or dd < bd then bt, bd = c, dd end
        end
        if bt and not (bt[1] == px and bt[2] == py) then path = H.bfsPath(bt[1], bt[2]) end
      end
      if path and #path > 0 then H.setPad({ [H.movePress(path[1])] = true }) else H.setPad({}) end
    end),
  }, "fishing for the slow fish")
  return H.withReset(step, reset)
end

-- face Cid from the bedside and press A (gen_wor_start's), then ride his answer
local function talkCid(tag, budget, engageOnly)
  local ph, calm, n = 0, 0, 0
  local seq = {
    H.call(function() ph, calm, n = 0, 0, 0 end),
    H.navTo(TALK_X, TALK_Y, { maxFrames = 3000, playBattles = "tactical" }),
    H.driveUntil(function()
      n = H.eventRunning() and n + 1 or 0
      return n >= 6
    end, 900, {
      H.call(function()
        ph = (ph + 1) % 8
        if facing() ~= 1 then H.setPad({ right = true }); return end
        H.setPad(ph < 4 and { "a" } or {})
      end),
    }, "Cid: face him from the bedside, A"),
  }
  if engageOnly then return H.seqStep(seq) end
  seq[#seq + 1] = H.driveUntil(function()
      calm = (ready() and not H.eventRunning()) and calm + 1 or 0
      return calm >= 4
    end, budget or 9000, {
      H.call(function()
        ph = (ph + 1) % 16
        if H.dialogWaiting() then
          noteDialog(tag)
          if H.readByte(0x056F) >= 2 then error("a choice prompt in Cid's answers", 0) end
          H.setPad(ph < 4 and { "a" } or {})
          return
        end
        H.setPad({})
      end),
    }, tag)
  return H.seqStep(seq)
end

-- ride a scene: dialogs pressed on, hands off otherwise, until the party is walkable on `want` (or any map when nil)
local function ride(want, budget, what, shots)
  local ph, calm, shot = 0, 0, {}
  return H.seqStep({
    H.call(function() ph, calm, shot = 0, 0, {} end),
    H.driveUntil(function()
      local ok = (H.worldMode() and H.worldHasControl() and H.worldAligned() and bright() >= 15)
        or (not H.worldMode() and ready() and not H.eventRunning())
      calm = (ok and (want == nil or map() == want)) and calm + 1 or 0
      return calm >= 8
    end, budget, {
      H.call(function()
        ph = (ph + 1) % 16
        for _, s in ipairs(shots or {}) do
          if not shot[s.tag] and s.when() then shot[s.tag] = true; H.screenshot(s.tag) end
        end
        if H.dialogWaiting() then
          noteDialog(what)
          if H.readByte(0x056F) >= 2 then error(what .. ": a choice prompt", 0) end
          H.setPad(ph < 4 and { "a" } or {})
          return
        end
        H.setPad({})
      end),
    }, what),
    H.call(function()
      if H.worldMode() then
        H.log(string.format("[cid] %s: control at f%d on world %d (%d,%d)", what, H.frame, H.worldId(), H.worldX(),
          H.worldY()))
      else
        H.log(string.format("[cid] %s: control at f%d on map %d (%d,%d)", what, H.frame, map(), H.fieldX(), H.fieldY()))
      end
    end),
  })
end

local function dlgIs(d) return function() return H.dialogWaiting() and H.readWord(0x00D0) == d end end

local steps = {
  H.bootCheckpoint("wor-island-v1"),
  H.call(function()
    H.log(string.format("[wor] boot f%d: world %d (%d,%d), CELES L%d HP %d/%d, Cid health %d, timer 0 $%02X",
      H.frame, H.worldId(), H.worldX(), H.worldY(), H.readByte(0x1600 + 37 * CELES + 8), H.charHp(CELES),
      H.charMaxHp(CELES), health(), H.readByte(0x1188)))
    H.assertEq(H.worldMode(), true, "booted on the World of Ruin map (wor-island-v1, gen_wor_island)")
    H.assertEq(health() > 30 and health() <= 256 and not cidWell() and not cidDead(), true,
      "wor-island-v1: Cid neither saved nor lost (gen_wor_island's save)")
  end),
  -- @@setup-end
  (function()
    return H.driveUntil(function() return map() == MAP_ISLE and ready() end, 3000, {
      H.call(function()
        if not H.worldMode() then H.setPad({}); return end
        if not (H.worldHasControl() and H.worldAligned()) then H.setPad({}); return end
        H.setPad(H.worldY() < 240 and { down = true } or { up = true })
      end),
    }, "onto the island's entrance (76,240)")
  end)(),

  -- the slow fish, trip after trip, until he is lost
  H.driveUntil(function()
    if cidWell() then error("Cid recovered on the slow fish alone (health " .. health() .. ")", 0) end
    if trip >= TRIP_CAP and not cidDead() then
      error(string.format("Cid not lost after %d trips (health %d)", trip, health()), 0)
    end
    return cidDead()
  end, 200000, {
    H.call(function() trip = trip + 1; caught = {} end),
    H.cond(function() return map() == MAP_HOUSE end,
      { through(100, 46, "down", MAP_ISLE, "the house door -> 396") }, {}),
    through(8, 14, "down", MAP_BEACH, "396 -> the beach 398"),
    fishing(),
    through(4, 1, "up", MAP_ISLE, "the beach -> 396"),
    through(8, 6, "up", MAP_HOUSE, "396 -> the house"),
    H.call(function()
      H.log(string.format("[cid] trip %d: home at f%d, health %d%s", trip, H.frame, health(),
        cidDead() and " -- lost ($00B4: 30 or less entering the house)" or ""))
    end),
    H.cond(function() return not cidDead() end, {
      talkCid("Cid fed"),
      H.call(function()
        fed[#fed + 1] = string.format("%d:{%s}", trip, table.concat(caught, ","))
        H.log(string.format("[cid] trip %d done: fed {%s}, health %d", trip, table.concat(caught, ", "), health()))
      end),
    }, {}),
  }, "feeding Cid the slow fish"),
  H.call(function()
    H.log(string.format("[cid] lost on trip %d at f%d, health %d ($00B3=%d $00B4=%d), fed %s", trip, H.frame,
      health(), sw(0xB3), sw(0xB4), table.concat(fed, " ")))
  end),

  -- his death: the bedside talk, "CELES: Granddad." ($088C), and the scene that carries her to the cliff
  talkCid("Cid's death", nil, true),
}
-- (exploration tail, replaced once the scene is mapped)
steps[#steps + 1] = H.call(function() H.screenshot("wor_cid_dies_after_talk") end)
steps[#steps + 1] = ride(nil, 30000, "the death scene", {
  { tag = "wor_cid_dies_granddad", when = dlgIs(0x088C) },
  { tag = "wor_cid_dies_cid", when = dlgIs(0x088D) },
})
steps[#steps + 1] = H.call(function()
  H.screenshot("wor_cid_dies_cliff")
  H.assertEq(map(), MAP_CLIFF, "the death scene ends on the cliff (map 399)")
  H.log(string.format("[cid] the cliff: bird obj $%02X on=%s at (%d,%d)", OBJ_BIRD, tostring(objOn(OBJ_BIRD)),
    H.objX(OBJ_BIRD), H.objY(OBJ_BIRD)))
end)
steps[#steps + 1] = H.talkToObj(OBJ_BIRD, "the bird on the cliff")
steps[#steps + 1] = ride(nil, 30000, "the leap and the bandana", {
  { tag = "wor_cid_dies_gone", when = dlgIs(0x0894) },
  { tag = "wor_cid_dies_phew", when = dlgIs(0x0895) },
  { tag = "wor_cid_dies_bandana", when = dlgIs(0x0896) },
  { tag = "wor_cid_dies_alive", when = dlgIs(0x0897) },
})
steps[#steps + 1] = H.call(function()
  H.assertEq(map(), MAP_SHORE, "the bandana scene ends on the shore below the cliff (map 400)")
  H.assertEq(sw(0x0372), 1, "Cid's letter is out by the bed ($0372, _ca54ba)")
end)
-- off the shore's north edge onto the island outside the house (396), and in at its door
steps[#steps + 1] = H.navTo(4, 0, { maxFrames = 3000, playBattles = "tactical",
  arrive = function() return map() ~= MAP_SHORE end })
steps[#steps + 1] = H.driveUntil(function() return map() == MAP_ISLE and ready() end, 1200, {
  H.call(function() H.setPad(map() == MAP_SHORE and { up = true } or {}) end),
}, "off the shore's north edge, onto the island (396)")
steps[#steps + 1] = H.release()
steps[#steps + 1] = H.call(function()
  H.log(string.format("[cid] the shore left: map %d (%d,%d) at f%d", map(), H.fieldX(), H.fieldY(), H.frame))
end)
steps[#steps + 1] = through(8, 6, "up", MAP_HOUSE, "396 -> the house")
-- Cid's letter by the bed, as a player reads it
steps[#steps + 1] = H.talkToObj(OBJ_LETTER, "Cid's letter")
steps[#steps + 1] = ride(MAP_HOUSE, 3000, "Cid's letter", { { tag = "wor_cid_dies_letter", when = dlgIs(0x0898) } })
steps[#steps + 1] = H.call(function()
  H.assertEq(dialogs[#dialogs], 0x0898, "the letter read ($0898: \"Find the stairs next to the stove\")")
end)
-- down the stairs by the stove to the raft, and the voyage
steps[#steps + 1] = H.navTo(85, 50, { maxFrames = 6000, playBattles = "tactical" })
steps[#steps + 1] = H.talkToObj(OBJ_RAFT, "the raft")
steps[#steps + 1] = (function()
  local t, lastMap, raftShot = 0, -1, false
  return H.driveUntil(function()
    t = t + 1
    if map() ~= lastMap then
      lastMap = map()
      H.log(string.format("[cid] the voyage: map %d at f%d", lastMap, H.frame))
    end
    return H.worldMode() and H.worldId() == 1 and H.worldHasControl() and bright() >= 15
  end, 20000, {
    H.call(function()
      if not raftShot and map() == MAP_SHORE and bright() >= 15 then raftShot = true; H.screenshot("wor_cid_dies_raft") end
      if H.dialogWaiting() then
        noteDialog("the voyage")
        if H.readByte(0x056F) >= 2 then error("a choice prompt on the raft", 0) end
        H.setPad(t % 16 < 4 and { "a" } or {})
        return
      end
      H.setPad({})
    end),
  }, "the raft to the World of Ruin")
end)()
steps[#steps + 1] = H.waitUntil(function() return H.worldHasControl() and H.worldAligned() end, 600, "landed", 1)
steps[#steps + 1] = H.call(function()
  local t = {}
  for _, d in ipairs(dialogs) do t[#t + 1] = string.format("$%04X", d) end
  H.log(string.format("[cid] landed: world %d at (%d,%d) f%d, CELES HP %d/%d; Cid lost ($00B4=%d), dialogs %s",
    H.worldId(), H.worldX(), H.worldY(), H.frame, H.charHp(CELES), H.charMaxHp(CELES), sw(0xB4), table.concat(t, " ")))
  H.assertEq(H.worldId(), 1, "the World of Ruin map")
  H.assertEq(H.worldX() == LANDING_X and H.worldY() == LANDING_Y, true, "the raft's landing (146,212)")
  H.assertEq(sw(0xB4) == 1 and sw(0xB3) == 0, true, "Cid lost, not recovered")
  local seen = {}
  for _, d in ipairs(dialogs) do seen[d] = true end
  for _, d in ipairs({ 0x088C, 0x0893, 0x0894, 0x0896, 0x0897, 0x0898, 0x0892 }) do
    H.assertEq(seen[d] == true, true, string.format("the scene's dialog $%04X played", d))
  end
  H.screenshot("wor_cid_dies_landed")
end)
steps[#steps + 1] = H.saveState("wor_cid_dies.mss")
steps[#steps + 1] = H.logStep(function()
  return string.format("wor_cid_dies generated: Cid lost on trip %d; CELES landed on the World of Ruin at (%d,%d)",
    trip, H.worldX(), H.worldY())
end)
H.run({ maxFrames = 400000 }, steps)
