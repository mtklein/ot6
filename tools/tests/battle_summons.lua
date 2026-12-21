-- @suite slow
-- battle_summons.lua -- a sample of the Espers' summons the line never casts
-- (the coverage survey's category 5: 23 of 27 summons never cast), one a
-- battle, each through Skills > Espers and the battle's Magic window.
--
-- docs/PLAYING.md: an equipped Esper is summoned "once a battle"; "An attack
-- or cure with a number: ... an Esper summon ... double the number for 1
-- point, 4x for 2, 8x for 3", priced "2.5 times the MP for each point ...
-- You never pay more than 99 MP"; "summons with no damage number, such as
-- Hope Song and Life Guard" take no boost: the points put on the command come
-- back.  The summon's record is MagicProp's (esper + $36); its price is the
-- record's (+5).
--
-- Played, nothing written: Continue wor-desert-v1 (TERRA, CYAN, SHADOW, CELES
-- on the World of Ruin's map by Maranda; SHADOW wears no Esper), random
-- battles lapped.  Before each case the stone goes on SHADOW through the
-- Skills menu (H.equipEsper); in the battle he summons it through the real
-- menus (H.kitBattle: Magic, Up to the Esper's row, A, its target), the
-- others Defending.  Cases:
--   Ifrit (fire) at 1 point; Bismark (water) at 2 (its price capped at 99);
--   Sraphim (a cure with a number) at 1; Siren (Hope Song, no number) and
--   Golem (Life Guard, no number) with a point raised on the command window.
--   RULE summon: Cmd_19 runs the stone's summon (MagicProp index esper + $36);
--   RULE price: charged its record's price, round(x2.5 a point) up to 99 for
--     one with a number, flat for one without;
--   RULE boost: with a number each damage or heal calc is x2^points; without,
--     the raised point is dropped (the bank ends as an unboosted turn's) and
--     nothing is multiplied.
-- Mutant lorex3 (Ot6BoostPriceFor's x5 made x3) is red at "RULE price".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local SHADOW = 0x03
local NAMES = { [1] = "Ifrit", [3] = "Siren", [7] = "Bismark", [21] = "Sraphim", [22] = "Golem" }
-- { esper, points, a number? }
local CASES = { { 1, 1, true }, { 7, 2, true }, { 21, 1, true }, { 3, 1, false }, { 22, 1, false } }
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local function base(e) return H.readRomByte(MAGICPROP + (0x36 + e) * 14 + 5) end
local function price(b0, n)
  if n == 0 then return b0 end
  return math.min(99, math.floor(b0 * 2.5 ^ n + 0.5))
end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function jslReturn()
  local st = emu.getState()
  local sp = st["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local case, battles, seat, mode, rec, dressed = 1, 0, nil, nil, nil, 0
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    rec = { f = H.frame, b6 = H.readByte(0xB6), bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e),
      mp0 = H.readWord(0x3C08 + e), calcs = {}, charged = 0 }
  end, emu.callbackType.exec, H.sym("Cmd_19"), H.sym("Cmd_19"))
  local CAE = H.sym("CalcAttackEffect")
  local site
  for i = 0, 0x400 do
    local a = (CAE & 0x3FFFFF) + i
    if H.readRomByte(a) == 0xAD and H.readRomWord(a + 1) == 0x3A4C and H.readRomByte(a + 3) == 0xF0
       and H.readRomByte(a + 5) == 0x38 and H.readRomByte(a + 6) == 0xBD and H.readRomWord(a + 7) == 0x3C08
       and H.readRomByte(a + 9) == 0xED and H.readRomWord(a + 10) == 0x3A4C then
      site = CAE + i
      break
    end
  end
  H.assertEq(site ~= nil, true, "found CalcAttackEffect's `lda $3a4c / ... / sbc $3a4c` charge")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.charged = rec.charged + H.readWord(0x3A4C)
  end, emu.callbackType.exec, site, site)
  local armed = {}
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.calcs[#rec.calcs + 1] = { dmg = H.readWord(0x11B0) }
    local ret = jslReturn()
    if not armed[ret] then
      armed[ret] = true
      emu.addMemoryCallback(function()
        if rec == nil or rec.ended then return end
        local c = rec.calcs[#rec.calcs]
        if c ~= nil and c.out == nil then c.out = H.readWord(0x11B0) end
      end, emu.callbackType.exec, ret, ret)
    end
  end, emu.callbackType.exec, H.sym("Ot6BoostDmg"), H.sym("Ot6BoostDmg"))
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
end

local function settled()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 then return false end
  if rec.mp1 == nil then
    local e = seat * 2
    rec.mp1, rec.bank1 = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)
  end
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 30, true, "the five summons within 30 battles")
  local esp, n, num = CASES[case][1], CASES[case][2], CASES[case][3]
  seat, plan, mode, rec = seatOf(SHADOW), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "SHADOW is seated")
  local e = seat * 2
  H.log(string.format("[summons] battle %d, case %d: %s at %d point(s); SHADOW seat %d MP %d bank %d, wears $%02X",
    battles, case, NAMES[esp], n, seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e),
    H.readByte(0x1600 + 37 * SHADOW + 0x1E)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[summons] SHADOW cannot act: fought out")
    return
  end
  H.assertEq(H.readWord(0x3C08 + e) >= price(base(esp), num and n or 0), true, string.format("SHADOW holds the %d MP "
    .. "it costs", price(base(esp), num and n or 0)))
  mode = "play"
  -- (a summon strikes its whole side: its target select is confirmed where it opens)
  plan = { { who = SHADOW, cmd = 0x02, summon = true, boost = n, bank = n, self = true } }
end

local function judge()
  local r = rec
  local esp, n, num = CASES[case][1], CASES[case][2], CASES[case][3]
  local want = num and price(base(esp), n) or base(esp)
  local t = {}
  for _, c in ipairs(r.calcs) do t[#t + 1] = string.format("%d->%s", c.dmg, tostring(c.out)) end
  H.log(string.format("[summons] %s at %d point(s) raised f%d: Cmd_19 $%02X at %d pending; charged %d (base %d, want "
    .. "%d); MP %d -> %d, bank %d -> %d; calcs %s", NAMES[esp], n, r.f, r.b6, r.pend, r.charged, base(esp), want, r.mp0,
    r.mp1, r.bank0, r.bank1, #t > 0 and table.concat(t, " ") or "none"))
  H.assertEq(r.b6, 0x36 + esp, string.format("RULE summon: Cmd_19 ran %s's summon ($%02X)", NAMES[esp], 0x36 + esp))
  H.assertEq(r.charged, want, string.format("RULE price: %s at %d point(s) is charged %d", NAMES[esp], n, want))
  local regen = r.bank0 < 5 and 1 or 0
  if num then
    H.assertEq(r.bank1, r.bank0 - n, string.format("RULE boost: its %d point(s) spent", n))
    H.assertEq(#r.calcs >= 1, true, "RULE boost: the summon computed its number")
    for i, c in ipairs(r.calcs) do
      H.assertEq(c.out, math.min(c.dmg * (1 << n), 0xFFFF), string.format("RULE boost: calc %d is x%d", i, 1 << n))
    end
  else
    H.assertEq(r.bank1, r.bank0 + regen, "RULE boost: no number: the raised point dropped, the bank an unboosted turn's")
    for i, c in ipairs(r.calcs) do
      H.assertEq(c.out, c.dmg, string.format("RULE boost: calc %d is not multiplied", i))
    end
  end
  return true
end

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

H.run({ maxFrames = 1800000 }, {
  H.bootCheckpoint("wor-desert-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + SHADOW) & 7) ~= 0, true, "SHADOW is in the party (wor-desert-v1)")
    -- every case's stone is owned and nobody wears it
    for _, c in ipairs(CASES) do
      local esp = c[1]
      H.assertEq((H.readByte(0x1A69 + (esp >> 3)) >> (esp & 7)) & 1, 1, NAMES[esp] .. " is owned")
      for ch = 0, 15 do
        H.assertEq(H.readByte(0x1600 + 37 * ch + 0x1E) ~= esp, true, string.format("%s is worn by nobody", NAMES[esp]))
      end
    end
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return case > #CASES end, 1780000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "summons" }) }, {}),
    H.cond(function() return not H.battleLoadStarted() and dressed ~= case end, {
      H.lazy(function()
        return H.equipEsper(function() return (H.readByte(0x1850 + SHADOW) >> 3) & 3 end, CASES[case][1],
          { tag = NAMES[CASES[case][1]] .. " -> SHADOW" })
      end),
      H.call(function()
        H.assertEq(H.readByte(0x1600 + 37 * SHADOW + 0x1E), CASES[case][1], "SHADOW wears " .. NAMES[CASES[case][1]])
        dressed = case
      end),
      H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
    }, {}),
    H.cond(function() return not H.battleLoadStarted() end, { lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        if judge() then
          H.log(string.format("[summons] PASSED %s", NAMES[CASES[case][1]]))
          case = case + 1
        end
        rec = nil
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the five summons"),
  H.logStep("[summons] PASS: each summon runs as its stone's, at its price; one with a number multiplies at 2.5x the "
    .. "MP a point, capped at 99; one without drops the raised point"),
})
