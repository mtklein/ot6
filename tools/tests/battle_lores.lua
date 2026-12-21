-- @suite slow
-- battle_lores.lua -- STRAGO's lores beyond Aqua Rake, each cast through his
-- battle Lore list (the coverage survey's category 5: "Strago casts 1 of 14
-- learned lores", only Aqua Rake on the line).
--
-- docs/PLAYING.md: "Lore ... double the number for 1 point, 4x for 2, 8x for
-- 3", priced 2.5x the MP a point (about 6x for 2, never past 99), and the
-- lores that take no boost ("Lores with no number: ... Dischord, ...
-- Rippler; and Revenge, Blow Fish, Pearl Wind, Step Mine and Exploder, whose
-- damage comes from something else"): on those a raised point is dropped,
-- never charged.  Under Skills > Lore he takes five into battle, "Aqua Rake,
-- once learned, is always in his list as a sixth" (battle_lore holds the
-- loadout; this suite casts what it offers).
--
-- Played, nothing written: Continue wor-gogo-v1 (TERRA, STRAGO, RELM, GOGO on
-- the World of Ruin's map past the Zone Eater), random battles lapped; STRAGO
-- casts through the real menus (H.kitBattle: Lore, the row, its target), the
-- others Defend.  One lore a battle, every lore his list offers, Exploder last
-- (it fells its caster); a lore with a number at 1 point (Aqua Rake at 2), a
-- lore without one (Dischord, Rippler) with a point raised on the command
-- window:
--   RULE lore: Cmd_0C runs the lore picked ($B6, $8B + its index);
--   RULE price: charged at CalcAttackEffect: its MagicProp price, x2.5 a point
--     rounded (Ot6BoostPriceFor) for a lore with a number, flat for one
--     without; the list draws the same;
--   RULE boost: a lore with a number multiplies each damage calc by 2^points;
--     one without spends no point (the raised one dropped: the bank ends as an
--     unboosted turn's) and multiplies no damage calc; and one whose number
--     its own effect writes (Revenge: his max HP less HP; Pearl Wind: his max
--     HP, #388) deals that number, the point raised or not.
-- Every lore without a number is cast with a point raised (Exploder, which
-- fells him, last and at none).  F2 (build/attempts/wt/v065-abilities/
-- HANDOVER.md): Revenge's and Pearl Wind's calc was doubled under the dropped
-- point (75 -> 150) and then overwritten by their effect; v0.65 multiplies no
-- number an attack throws away (Ot6CalcDiscarded).
-- Mutant lorex3 (Ot6BoostPriceFor's x5 made x3: every boosted price) is red at
-- "RULE price"; mutant calckept (Ot6CalcDiscarded answers "kept") is red at
-- "RULE boost".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local STRAGO, CMD_LORE = 0x07, 0x0C
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local NAMES = { [0] = "Condemned", "Roulette", "CleanSweep", "Aqua Rake", "Aero", "Blow Fish", "Big Guard", "Revenge",
  "Pearl Wind", "L.5 Doom", "L.4 Flare", "L.3 Muddle", "Reflect???", "L.Pearl", "Step Mine", "ForceField", "Dischord",
  "Sour Mouth", "Pep Up", "Rippler", "Stone", "Quasar", "GrandTrain", "Exploder" }
-- docs/PLAYING.md's lores that take no boost
local NOBOOST = { [0] = true, [1] = true, [6] = true, [9] = true, [11] = true, [12] = true, [15] = true, [16] = true,
  [17] = true, [18] = true, [19] = true, [7] = true, [5] = true, [8] = true, [14] = true, [23] = true }
local function base(atk) return H.readRomByte(MAGICPROP + atk * 14 + 5) end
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

local queue = nil        -- the cases: { lore index, points }
local battles, seat, mode, rec, cur, listPrice = 0, nil, nil, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    rec = { f = H.frame, b6 = H.readByte(0xB6), bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e),
      mp0 = H.readWord(0x3C08 + e), calcs = {}, charged = 0 }
  end, emu.callbackType.exec, H.sym("Cmd_0c"), H.sym("Cmd_0c"))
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
  -- the number the attack deals, as DoAttackerEffect leaves it (its own effect
  -- has written it by then: AttackerEffectNone is that routine's rts), and
  -- what that effect's formula gives for the caster
  local aen = H.sym("AttackerEffectNone")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    local e, fx = seat * 2, H.readByte(0x11A9) >> 1
    rec.dealt = H.readWord(0x11B0)
    if fx == 0x3D then rec.own = H.readWord(0x3C1C + e) - H.readWord(0x3BF4 + e)
    elseif fx == 0x1B then rec.own = H.readWord(0x3C1C + e) end
  end, emu.callbackType.exec, aen, aen)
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

-- the row's price as the list holds it (its fourth byte), read as the list is up
local function onList(p, a)
  if p.listSeen then return end
  p.listSeen = true
  for i = 0, 23 do
    if H.readByte(0x216A + a * 0x13C + i * 4) == p.lore then listPrice = H.readByte(0x216D + a * 0x13C + i * 4) end
  end
end

local function offered(a)
  local t = {}
  for i = 0, 23 do
    -- (a row: the lore's index, its targeting, ..., its price)
    local id = H.readByte(0x216A + a * 0x13C + i * 4)
    if id < 24 then t[#t + 1] = id end
  end
  return t
end

local function decide()
  battles = battles + 1
  seat, plan, mode, rec, listPrice = seatOf(STRAGO), {}, "fightout", nil, nil
  H.assertEq(seat ~= nil, true, "STRAGO is seated")
  local e = seat * 2
  if queue == nil then
    local list = offered(seat)
    local names = {}
    for _, l in ipairs(list) do names[#names + 1] = NAMES[l] end
    H.log(string.format("[lores] STRAGO's battle Lore list: %s", table.concat(names, ", ")))
    H.assertEq(#list >= 3, true, "STRAGO's list offers three lores or more")
    queue = {}
    local last
    for _, l in ipairs(list) do
      local n = 0
      -- (a point raised on every lore without a number too: it is dropped)
      if l == 3 then n = 2 else n = 1 end
      if l == 23 then last = { l, 0 } else queue[#queue + 1] = { l, n } end
    end
    if last then queue[#queue + 1] = last end
  end
  H.assertEq(battles <= 30, true, "every lore within 30 battles")
  if #queue == 0 then return end
  cur = queue[1]
  H.log(string.format("[lores] battle %d: %s at %d point(s); STRAGO seat %d MP %d bank %d", battles, NAMES[cur[1]],
    cur[2], seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[lores] STRAGO cannot act: fought out")
    return
  end
  mode = "play"
  plan = { { who = STRAGO, cmd = CMD_LORE, lore = cur[1], boost = cur[2], bank = cur[2] } }
end

local function judge()
  local r, l, n = rec, cur[1], cur[2]
  local atk = 0x8B + l
  local nob = NOBOOST[l] == true
  local want = nob and base(atk) or price(base(atk), n)
  local t = {}
  for _, c in ipairs(r.calcs) do t[#t + 1] = string.format("%d->%s", c.dmg, tostring(c.out)) end
  H.log(string.format("[lores] %s ($%02X) at %d point(s) raised f%d: ran $%02X at %d pending; charged %d (list %s, "
    .. "base %d, want %d); MP %d -> %d, bank %d -> %d; damage calcs %s", NAMES[l], atk, n, r.f, r.b6, r.pend, r.charged,
    tostring(listPrice), base(atk), want, r.mp0, r.mp1, r.bank0, r.bank1, #t > 0 and table.concat(t, " ") or "none"))
  H.assertEq(r.b6, atk, string.format("RULE lore: Cmd_0C ran %s ($%02X)", NAMES[l], atk))
  H.assertEq(r.charged, want, string.format("RULE price: %s at %d point(s) is charged %d", NAMES[l], n, want))
  if listPrice ~= nil and not nob then
    H.assertEq(listPrice, want, "RULE price: the list drew the same")
  end
  local regen = r.bank0 < 5 and 1 or 0
  if nob then
    H.assertEq(r.bank1, r.bank0 + regen, string.format("RULE boost: %s takes no boost: the bank ends as an unboosted "
      .. "turn's", NAMES[l]))
    for i, c in ipairs(r.calcs) do
      H.assertEq(c.out, c.dmg, string.format("RULE boost: %s's damage calc %d is not multiplied", NAMES[l], i))
    end
    if r.own ~= nil then
      H.log(string.format("[lores] %s deals %s (its effect's own number: %d)", NAMES[l], tostring(r.dealt), r.own))
      H.assertEq(r.dealt, r.own, string.format("RULE boost: %s deals its own effect's number, %d", NAMES[l], r.own))
    end
  else
    H.assertEq(r.pend, n, string.format("%s ran at its %d point(s)", NAMES[l], n))
    H.assertEq(r.bank1, r.bank0 - n + (n == 0 and regen or 0), string.format("RULE boost: its %d point(s) spent", n))
    for i, c in ipairs(r.calcs) do
      H.assertEq(c.out, math.min(c.dmg * (1 << n), 0xFFFF), string.format("RULE boost: %s's damage calc %d is x%d", NAMES[l],
        i, 1 << n))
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
  H.bootCheckpoint("wor-gogo-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + STRAGO) & 7) ~= 0, true, "STRAGO is in the party (wor-gogo-v1)")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return queue ~= nil and #queue == 0 end, 1780000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "lores" }), lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000, onList = onList,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        if judge() then
          H.log(string.format("[lores] PASSED %s", NAMES[cur[1]]))
          table.remove(queue, 1)
        end
        rec = nil
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "every lore in his list"),
  H.logStep("[lores] PASS: every lore STRAGO's list offers runs as picked at its price; a lore with a number "
    .. "multiplies at 2.5x the MP a point, one without drops the raised point"),
})
