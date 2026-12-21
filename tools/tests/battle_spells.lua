-- @suite slow
-- battle_spells.lua -- a sample of the spells the line never casts, one per
-- boost family (the coverage survey's category 5: 26 spell ids never cast,
-- most of them single-target statuses), each through the Magic window with
-- the Esper that teaches it worn.
--
-- docs/PLAYING.md's table: a spell with a number (Flare) doubles it a point
-- at 2.5x the MP a point; "A status or protective spell (... Mute, ... Stop,
-- ... Regen ...) one more target per point", paying "the normal MP once per
-- point used ... even if nobody is left for it"; "spells with no damage or
-- healing number: Doom, X-Zone, Demi, Quartr, W Wind, Float, Warp and Quick"
-- take no boost (R does nothing).  battle_boostreach holds the reach walk on
-- Safe and Imp, battle_spellboost the tiers; this suite casts the others.
--
-- Played, nothing written: Continue wor-desert-v1 (TERRA, CYAN, SHADOW, CELES
-- on the World of Ruin's map by Maranda), random battles lapped.  The stone
-- goes on SHADOW through Skills > Espers (H.equipEsper) before each case; he
-- casts through the real menus (H.kitBattle), the others Defending.  Cases:
--   Flare (Bahamut) at 1 point; Mute (Siren) at 1 at a monster; Slow (Bismark)
--   at 1 at a monster, which casts Slow 2, and Haste (ZoneSeek) at 1 on an
--   ally, which casts Haste2 ("Slow, Haste ... the next stronger spell");
--   Regen (Kirin) at 1 on an ally; Stop (Fenrir) at 0; W Wind (Bahamut, wind)
--   and Quick (Raiden) with R pressed on the row.
--   RULE spell: Cmd_02 runs the spell picked;
--   RULE price: Flare round(x2.5 a point); Slow and Haste at 1 point Slow 2's
--     and Haste2's price; a reach spell its price x (1 + points), up to 99; a
--     spell without a number flat;
--   RULE number: Flare's damage calcs x2^points;
--   RULE reach: the reach spell's target mask (Ot6Oblivion's entry) holds one
--     to 1 + points bodies, all on the side aimed at;
--   RULE noboost: R on W Wind's and Quick's row leaves the pending boost
--     where it was, and the bank ends as an unboosted turn's.
--   RULE tier: Haste at 1 point, aimed at one ally, casts Haste2 on every
--     body of the party it can reach (the mask holds each standing one), and
--     each is hasted (one Slowed before it has its Slow taken instead); Slow
--     (Bismark) at 1 point, aimed at one monster, casts Slow 2 on every
--     standing monster: boost-rewards.md, vanilla's second tier of a
--     single-target status "is the same status on every body".  F3
--     (build/attempts/wt/v065-abilities/HANDOVER.md): the fold kept the head's
--     one body (mask $0002); v0.65 spreads it (Ot6TierSpread).
-- Mutant reachprice (Ot6PerPointPrice's 1 + points made the base alone) is
-- red at "RULE price"; mutant tierone (Ot6TierSpread spreads nothing) is red
-- at "RULE tier".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local SHADOW = 0x03
local BAHAMUT, SIREN, BISMARK, ZONESEEK, KIRIN, FENRIR, RAIDEN = 13, 3, 7, 18, 17, 24, 12
local ESPER = { [13] = "Bahamut", [3] = "Siren", [7] = "Bismark", [18] = "ZoneSeek", [17] = "Kirin", [24] = "Fenrir",
  [12] = "Raiden" }
-- { esper, spell, name, points, kind (num / reach / none), side (mon / ally / self) }
local CASES = {
  { BAHAMUT, 0x0F, "Flare", 1, "num", "mon" },
  { BAHAMUT, 0x16, "W Wind", 0, "none", "self" },   -- (every enemy: its target select confirmed as it opens)
  { SIREN, 0x1B, "Mute", 1, "reach", "mon" },
  { BISMARK, 0x19, "Slow", 1, "fold", "mon", 0x28 },        -- (a family: one point casts Slow 2)
  { ZONESEEK, 0x1F, "Haste", 1, "fold", "ally", 0x27 },   -- (a family: one point casts Haste2)
  { KIRIN, 0x34, "Regen", 1, "reach", "ally" },
  { FENRIR, 0x20, "Stop", 0, "reach", "mon" },
  { RAIDEN, 0x2B, "Quick", 0, "none", "self" },
}
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local function base(sp) return H.readRomByte(MAGICPROP + sp * 14 + 5) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end
-- the allies a party-side cast can reach: present, and not fallen, Petrified
-- or a Zombie (CheckTargetsPresent's test for a character)
local function standingParty()
  local m = 0
  for s = 0, 3 do
    if (H.readByte(0x3AA0 + s * 2) & 1) == 1 and H.readWord(0x3BF4 + s * 2) > 0
       and (H.readByte(0x3EE4 + s * 2) & 0xC2) == 0 then m = m | (1 << s) end
  end
  return m
end
-- the monsters a monster-side cast can reach: standing, and not Hidden
local function standingMonsters()
  local m = 0
  for s = 0, 5 do
    if live(s) and (H.readByte(0x3EF9 + 8 + s * 2) & 0x20) == 0 then m = m | (1 << s) end
  end
  return m
end
local function bits(v) local n = 0 while v ~= 0 do n = n + (v & 1); v = v >> 1 end return n end
local function jslReturn()
  local st = emu.getState()
  local sp = st["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local case, battles, seat, mode, rec, dressed = 1, 0, nil, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    -- (a counter -- his Interceptor's bite rides command $02, $FC/$FD -- is no cast: $B1 bit 0)
    if H.readByte(0x3A7C) ~= 0x02 or (H.readByte(0xB1) & 0x01) ~= 0 then return end
    local e = seat * 2
    rec = { f = H.frame, b6 = H.readByte(0xB6), bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e),
      mp0 = H.readWord(0x3C08 + e), calcs = {}, charged = 0, hasted0 = 0, slowed0 = 0 }
    for s = 0, 3 do
      if (H.readByte(0x3EF8 + s * 2) & 0x08) ~= 0 then rec.hasted0 = rec.hasted0 | (1 << s) end
      if (H.readByte(0x3EF8 + s * 2) & 0x04) ~= 0 then rec.slowed0 = rec.slowed0 | (1 << s) end
    end
  end, emu.callbackType.exec, H.sym("Cmd_02"), H.sym("Cmd_02"))
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or rec.mask ~= nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.mask = H.readWord(0xB8)
    rec.standing, rec.standingMon = standingParty(), standingMonsters()
  end, emu.callbackType.exec, H.sym("Ot6Oblivion"), H.sym("Ot6Oblivion"))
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
    rec.hasted1 = 0
    for s = 0, 3 do if (H.readByte(0x3EF8 + s * 2) & 0x08) ~= 0 then rec.hasted1 = rec.hasted1 | (1 << s) end end
  end
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 34, true, "the eight spells within 34 battles")
  local c = CASES[case]
  seat, plan, mode, rec = seatOf(SHADOW), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "SHADOW is seated")
  local e = seat * 2
  H.log(string.format("[spells] battle %d, case %d: %s (%s) at %d point(s); SHADOW seat %d MP %d bank %d", battles, case,
    c[3], ESPER[c[1]], c[4], seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[spells] SHADOW cannot act: fought out")
    return
  end
  local target
  for s = 0, 5 do if target == nil and live(s) then target = s end end
  mode = "play"
  local p = { who = SHADOW, cmd = 0x02, spell = c[2], boost = c[4], bank = c[4] }
  if c[6] == "mon" then p.slot = target elseif c[6] == "ally" then
    -- an ally beside him (the first seat that is not his), so the reach has others to walk to
    for s = 0, 3 do
      if p.allySeat == nil and s ~= seat and H.readWord(0x3BF4 + s * 2) > 0 and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then
        p.allySeat = s
      end
    end
  else p.self = true end
  if c[5] == "none" then p.listR = 1 end
  plan = { p }
end

local function judge()
  local r, c = rec, CASES[case]
  local n = c[4]
  local want
  if c[5] == "num" then want = n == 0 and base(c[2]) or math.min(99, math.floor(base(c[2]) * 2.5 ^ n + 0.5))
  elseif c[5] == "reach" then want = math.min(99, base(c[2]) * (1 + n))
  elseif c[5] == "fold" then want = base(c[7])
  else want = base(c[2]) end
  local t = {}
  for _, x in ipairs(r.calcs) do t[#t + 1] = string.format("%d->%s", x.dmg, tostring(x.out)) end
  local k = H.vars.kit[1]
  H.log(string.format("[spells] %s at %d point(s) f%d: Cmd_02 $%02X at %d pending; charged %d (base %d, want %d); MP %d "
    .. "-> %d, bank %d -> %d; mask $%04X; calcs %s", c[3], n, r.f, r.b6, r.pend, r.charged, base(c[2]), want, r.mp0,
    r.mp1, r.bank0, r.bank1, r.mask or 0, #t > 0 and table.concat(t, " ") or "none"))
  local cast = c[5] == "fold" and c[7] or c[2]
  H.assertEq(r.b6, cast, string.format("RULE spell: Cmd_02 ran %s ($%02X)%s", c[3], cast,
    c[5] == "fold" and string.format(", the tier %d point(s) buy", n) or ""))
  H.assertEq(r.charged, want, string.format("RULE price: %s at %d point(s) is charged %d", c[3], n, want))
  local regen = r.bank0 < 5 and 1 or 0
  if c[5] == "num" then
    H.assertEq(r.pend, n, "it ran at the points raised")
    H.assertEq(r.bank1, r.bank0 - n + (n == 0 and regen or 0), "its points spent")
    H.assertEq(#r.calcs >= 1, true, "RULE number: Flare computed its damage")
    for i, x in ipairs(r.calcs) do
      H.assertEq(x.out, math.min(x.dmg * (1 << n), 0xFFFF), string.format("RULE number: calc %d is x%d", i, 1 << n))
    end
  elseif c[5] == "reach" then
    H.assertEq(r.pend, n, "it ran at the points raised")
    H.assertEq(r.bank1, r.bank0 - n + (n == 0 and regen or 0), "its points spent")
    local m = r.mask or 0
    local onMon = (m >> 8) ~= 0
    H.assertEq(onMon, c[6] == "mon", string.format("RULE reach: %s's targets are on the %s side", c[3],
      c[6] == "mon" and "monsters'" or "party's"))
    H.assertEq(bits(m) >= 1 and bits(m) <= 1 + n, true, string.format("RULE reach: %d body(ies) in the mask, one to %d",
      bits(m), 1 + n))
  elseif c[5] == "fold" then
    local tier = c[7] == 0x27 and "Haste2" or "Slow 2"
    H.assertEq(r.pend, n, "it ran at the points raised")
    H.assertEq(r.bank1, r.bank0 - n, "RULE price: its points spent on the tier")
    if c[6] == "ally" then
      -- (standing as the cast picked its bodies; hasted read on those still
      -- standing after it)
      local standing, still = r.standing or 0, standingParty()
      H.log(string.format("[spells] %s: party hasted $%X -> $%X (slowed $%X, standing $%X), the cast's mask $%04X", tier,
        r.hasted0, r.hasted1, r.slowed0, standing, r.mask or 0))
      H.assertEq(r.mask or 0, standing, string.format("RULE tier: %s's mask $%04X holds every standing ally ($%X)", tier,
        r.mask or 0, standing))
      for s = 0, 3 do
        if ((standing & still) >> s) & 1 == 1 and ((r.slowed0 >> s) & 1) == 0 then
          H.assertEq((r.hasted1 >> s) & 1, 1, string.format("RULE tier: seat %d is hasted", s))
        end
      end
    else
      local standing = r.standingMon or 0
      H.log(string.format("[spells] %s: standing monsters $%02X, the cast's mask $%04X", tier, standing, r.mask or 0))
      H.assertEq(r.mask or 0, standing << 8, string.format("RULE tier: %s's mask $%04X holds every standing monster "
        .. "($%02X)", tier, r.mask or 0, standing))
    end
  else
    H.assertEq(k ~= nil and k.listR1 == k.listR0, true, string.format("RULE noboost: R on %s's row is refused "
      .. "(pending %s -> %s)", c[3], tostring(k and k.listR0), tostring(k and k.listR1)))
    H.assertEq(r.bank1, r.bank0 + regen, "RULE noboost: the bank ends as an unboosted turn's")
    for i, x in ipairs(r.calcs) do H.assertEq(x.out, x.dmg, string.format("RULE noboost: calc %d not multiplied", i)) end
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

H.run({ maxFrames = 2000000 }, {
  H.bootCheckpoint("wor-desert-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + SHADOW) & 7) ~= 0, true, "SHADOW is in the party (wor-desert-v1)")
    for esp, name in pairs(ESPER) do
      H.assertEq((H.readByte(0x1A69 + (esp >> 3)) >> (esp & 7)) & 1, 1, name .. " is owned")
    end
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return case > #CASES end, 1980000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "spells" }) }, {}),
    H.cond(function() return not H.battleLoadStarted() and dressed ~= CASES[case][1] end, {
      H.lazy(function()
        return H.equipEsper(function() return (H.readByte(0x1850 + SHADOW) >> 3) & 3 end, CASES[case][1],
          { tag = ESPER[CASES[case][1]] .. " -> SHADOW" })
      end),
      H.call(function()
        H.assertEq(H.readByte(0x1600 + 37 * SHADOW + 0x1E), CASES[case][1], "SHADOW wears " .. ESPER[CASES[case][1]])
        dressed = CASES[case][1]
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
          H.log(string.format("[spells] PASSED %s", CASES[case][3]))
          case = case + 1
        end
        rec = nil
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the eight spells"),
  H.logStep("[spells] PASS: Flare multiplied at 2.5x a point; Mute, Regen and Stop reach a body a point at their "
    .. "price a point; Slow and Haste cast Slow 2 and Haste2 on the whole side; W Wind and Quick refuse the boost"),
})
