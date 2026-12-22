-- @suite slow
-- battle_gembox.lua -- the Gem Box, put on through the Relic menu: X Magic's
-- two casts in one turn, each at its own price (the coverage survey's gap 7:
-- held from wor_tower, never worn; wagered away at the Colosseum).
--
-- As in FF6, the Gem Box turns Magic into X Magic (command $17): two spells
-- from the Magic list, one after the other, in the one turn.  Under OT6 every
-- spell costs MP through the price authority (Ot6MagicPrice: the number the
-- list draws, the confirm and the charge), so each cast is charged its own
-- price where CalcAttackEffect charges it.
--
-- Played, nothing written: Continue wor-ancient-v1 (TERRA, CYAN, CELES, RELM
-- on the World of Ruin's map by Maranda), the Gem Box into CELES's second
-- relic slot, random battles lapped; CELES's X Magic through the real menus
-- (H.kitBattle: X Magic, Ice and its target, then Bolt and its target), the
-- others Defending:
--   RULE row: her command rows hold X Magic ($17) and no Magic ($02);
--   RULE casts: the turn casts Ice and then Bolt, each through Cmd_02;
--   RULE price: each cast is charged its own price at CalcAttackEffect (Ice's,
--     then Bolt's, MagicProp +5), and the pool falls by the two together.
-- Mutant gemone (GetMPCost's X Magic arm gone, so the second cast, queued as
-- command $17, is free) is red at "RULE price".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local CELES, GEMBOX = 0x06, 0xD8
local ICE, BOLT = 0x01, 0x02
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local function base(sp) return H.readRomByte(MAGICPROP + sp * 14 + 5) end
local function relic(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end

local done, battles, seat, mode, rec = false, 0, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 or (H.readByte(0xB1) & 1) ~= 0 then return end
    if rec == nil then
      local e = seat * 2
      rec = { f = H.frame, mp0 = H.readWord(0x3C08 + e), casts = {}, charges = {} }
    end
    rec.casts[#rec.casts + 1] = { f = H.frame, b6 = H.readByte(0xB6), cmd = H.readByte(0x3A7C) }
  end, emu.callbackType.exec, H.sym("Cmd_02"), H.sym("Cmd_02"))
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
    if rec == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.charges[#rec.charges + 1] = { f = H.frame, cost = H.readWord(0x3A4C), b6 = H.readByte(0xB6) }
  end, emu.callbackType.exec, site, site)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
end

local function settled()
  if rec == nil or rec.ended == nil or #rec.casts < 2 or H.frame <= rec.ended + 30 then return false end
  if rec.mp1 == nil then rec.mp1 = H.readWord(0x3C08 + seat * 2) end
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 15, true, "the X Magic turn within 15 battles")
  seat, plan, mode, rec = seatOf(CELES), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "CELES is seated")
  local e = seat * 2
  local rows, has = {}, {}
  for r = 0, 3 do
    local c = H.readByte(0x202E + seat * 12 + r * 3)
    rows[#rows + 1] = string.format("%02X", c)
    has[c] = true
  end
  H.log(string.format("[gembox] battle %d: CELES seat %d MP %d; rows %s", battles, seat, H.readWord(0x3C08 + e),
    table.concat(rows, " ")))
  H.assertEq(has[0x17] == true and has[0x02] == nil, true, "RULE row: with the Gem Box her rows hold X Magic ($17), "
    .. "no Magic")
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[gembox] CELES cannot act: fought out")
    return
  end
  local target
  for s = 0, 5 do if target == nil and live(s) then target = s end end
  mode = "play"
  -- two entries for her one turn: the second picks from the list X Magic
  -- reopens (cont: the kit does not take it for a stray window)
  plan = { { who = CELES, cmd = 0x17, spell = ICE, slot = target },
           { who = CELES, cmd = 0x17, spell = BOLT, slot = target, cont = true } }
end

local function judge()
  local r = rec
  local t, c = {}, {}
  for _, x in ipairs(r.casts) do t[#t + 1] = string.format("f%d $%02X (queued cmd $%02X)", x.f, x.b6, x.cmd) end
  for _, x in ipairs(r.charges) do c[#c + 1] = string.format("f%d %d MP ($b6 $%02X)", x.f, x.cost, x.b6) end
  H.log(string.format("[gembox] X Magic f%d: casts %s; charges %s; MP %d -> %d (Ice %d, Bolt %d)", r.f,
    table.concat(t, ", "), table.concat(c, ", "), r.mp0, r.mp1, base(ICE), base(BOLT)))
  H.assertEq(#r.casts, 2, "RULE casts: the turn cast two spells")
  H.assertEq(r.casts[1].b6, ICE, "RULE casts: Ice first")
  H.assertEq(r.casts[2].b6, BOLT, "RULE casts: Bolt second")
  local paid = {}
  for _, x in ipairs(r.charges) do if x.cost > 0 then paid[#paid + 1] = x.cost end end
  H.assertEq(#paid, 2, "RULE price: two charges, one a cast")
  H.assertEq(paid[1], base(ICE), string.format("RULE price: Ice charged its %d MP", base(ICE)))
  H.assertEq(paid[2], base(BOLT), string.format("RULE price: Bolt charged its %d MP", base(BOLT)))
  H.assertEq(r.mp0 - r.mp1, base(ICE) + base(BOLT), "RULE price: the pool fell by the two together")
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

H.run({ maxFrames = 800000 }, {
  H.bootCheckpoint("wor-ancient-v1"),
  H.waitUntil(function() return H.worldMode() and H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + CELES) & 7) ~= 0, true, "CELES is in the party (wor-ancient-v1)")
    H.assertEq(H.invCountOf(GEMBOX) > 0, true, "the Gem Box is in the bag (the Fanatics' Tower's, wor_tower)")
  end),
  H.equipLoadout(CELES, { { 5, GEMBOX } }, { tag = "CELES: Gem Box" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(CELES, 5), GEMBOX, "CELES wears the Gem Box")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return done end, 780000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "gembox" }), lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        judge()
        done = true
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the X Magic turn"),
  H.logStep("[gembox] PASS: the Gem Box gives CELES X Magic: Ice and Bolt in one turn, each charged its own price"),
})
