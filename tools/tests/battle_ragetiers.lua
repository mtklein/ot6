-- @suite savestate=gau_joined slow
-- battle_ragetiers.lua -- GAU's Rage at each boost tier in organic Veldt
-- battles: the price and the trance's coin, every possessed turn (the
-- coverage survey's gap 3: "Rage only in suites; the line's Gau never rages";
-- battle_rage checks the coin on a staged battle, battle_ragedriver the price
-- at the driver's one boost).
--
-- docs/PLAYING.md (Gau): "Choosing a rage costs 8 MP, and Gau keeps it for
-- the whole battle.  Each turn he either attacks or uses the rage's special
-- move, half the time each.  A boost makes the special likelier: 3 turns in 4
-- with 1 point, 15 in 16 with 2, every turn with 3.  It adds no damage."  And
-- "You pay no extra MP to boost ... Rage".  The rule in the ROM
-- (Ot6RageCoin, ot6_rage.asm): the start records its tier (OT6_RAGETIER, per
-- seat); every possessed turn's RandRage coin is then
--   tier 0   vanilla's coin (RandCarry), no extra draw          1/2
--   tier 1   the special unless the next RNGTbl draw < $40      3/4
--   tier 2   the special unless the next RNGTbl draw < $10    15/16
--   tier 3   the special, no draw                                 1
-- so each turn's coin is predicted from the draw it reads (RNGTbl[$be + 1],
-- $be as Ot6RageCoin begins): an exact check of the rule on every draw the
-- battles deal, not a sample of the odds.
--
-- Played, nothing written: gau_joined (SABIN, CYAN and GAU on the Veldt), the
-- world map walked left and right into Veldt encounters.  For each tier 0-3
-- in turn, GAU banks the points with real Defends and starts the first rage
-- of his battle list through the real menus (H.kitBattle: R on the command
-- window, Rage, the rage); SABIN and CYAN Defend while he rages, then fight
-- the battle out.  The three are level 14: a formation of four bodies or more
-- is run from.
--   RULE price: the start costs 8 MP at every tier, the possessed turns
--     nothing;
--   RULE bank: the start spends the points raised (an unboosted start earns
--     the turn's pip);
--   RULE tier: his OT6_RAGETIER cell holds the points the start was bought
--     with;
--   RULE coin: every possessed turn's coin is the tier's (two or more turns
--     a tier, over as many battles as it takes; a rage is started only on two
--     or three bodies, where the trance has turns to play).
-- Mutant ragecoin (Ot6RageCoin an rtl: vanilla's coin at every tier) is red at
-- "RULE coin".
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/gau_joined.mss.lua"

local GAU, CMD_RAGE = 0x0B, 0x10
local PRICE = 8                                  -- docs/PLAYING.md
local RAGETIER = H.sym("OT6_RAGETIER") & 0xFFFF
local RNG = H.sym("RNGTbl") & 0x3FFFFF
local NEED = 2                                   -- possessed turns checked a tier

local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function raging(s) return (H.readByte(0x3EF9 + s * 2) & 0x01) ~= 0 end

local tier, battles, seat, mode = 0, 0, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local start = nil        -- this battle's rage start, from the engine
local checked = { [0] = 0, 0, 0, 0 }
local tally = { [0] = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } }

local function jslReturn()
  local st = emu.getState()
  local sp = st["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    if start == nil and not raging(seat) then
      local e = seat * 2
      start = { f = H.frame, mp0 = H.readWord(0x3C08 + e), bank0 = H.readByte(0x3E9C + e),
        pend = H.readByte(0x3E9D + e) }
    end
  end, emu.callbackType.exec, H.sym("Cmd_10"), H.sym("Cmd_10"))
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if start == nil or start.ended or seat == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    start.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
  local armed, entry = {}, nil
  emu.addMemoryCallback(function()
    if seat == nil or start == nil or start.mp1 == nil then return end
    local st = emu.getState()
    if (st["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local be = H.readByte(0xBE)
    entry = { f = H.frame, cin = st["cpu.ps"] & 1, tier = H.readByte(RAGETIER + seat * 2), be = be,
      draw = H.readRomByte(RNG + ((be + 1) & 0xFF)) }
    local ret = jslReturn()
    if not armed[ret] then
      armed[ret] = true
      emu.addMemoryCallback(function()
        if entry == nil then return end
        local e = entry
        entry = nil
        e.cout = emu.getState()["cpu.ps"] & 1
        local want
        if e.tier == 0 then want = e.cin
        elseif e.tier >= 3 then want = 1
        else want = e.draw >= (e.tier == 1 and 0x40 or 0x10) and 1 or 0 end
        H.log(string.format("[ragetiers] f%d possessed turn at tier %d: vanilla coin %d, $be $%02X, draw $%02X -> coin "
          .. "%d (the rule's %d)", e.f, e.tier, e.cin, e.be, e.draw, e.cout, want))
        H.assertEq(e.tier, tier, "RULE tier: the possessed turn reads the tier the start bought")
        H.assertEq(e.cout, want, string.format("RULE coin: tier %d's coin on draw $%02X (vanilla's %d)", e.tier,
          e.draw, e.cin))
        checked[e.tier] = checked[e.tier] + 1
        tally[e.tier][e.cout + 1] = tally[e.tier][e.cout + 1] + 1
      end, emu.callbackType.exec, ret, ret)
    end
  end, emu.callbackType.exec, H.sym("Ot6RageCoin"), H.sym("Ot6RageCoin"))
end

local function settle()
  if start == nil or start.ended == nil or start.mp1 ~= nil or H.frame <= start.ended + 30 then return end
  local e = seat * 2
  start.mp1, start.bank1, start.tier = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e), H.readByte(RAGETIER + e)
  H.log(string.format("[ragetiers] f%d rage start at %d BP pending: MP %d -> %d, bank %d -> %d, tier cell %d", start.f,
    start.pend, start.mp0, start.mp1, start.bank0, start.bank1, start.tier))
  H.assertEq(start.pend, tier, string.format("the start ran at the %d BP planned", tier))
  H.assertEq(start.mp0 - start.mp1, PRICE, string.format("RULE price: the start cost %d MP at %d BP", PRICE, tier))
  local regen = (tier == 0 and start.bank0 < 5) and 1 or 0
  H.assertEq(start.bank1, start.bank0 - tier + regen, string.format("RULE bank: the start spent its %d point(s)%s",
    tier, regen == 1 and " and earned the unboosted turn's pip" or ""))
  H.assertEq(start.tier, tier, string.format("RULE tier: OT6_RAGETIER holds %d", tier))
  start.mpRage = start.mp1
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 30, true, "the four tiers within 30 Veldt battles")
  seat, plan, mode, start = seatOf(GAU), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "GAU is seated")
  local e = seat * 2
  local first = H.readByte(0x257E)
  H.log(string.format("[ragetiers] battle %d, tier %d: GAU seat %d MP %d bank %d; first rage $%02X (%d listed)",
    battles, tier, seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e), first, H.readByte(0x3A9A)))
  H.assertEq(first ~= 0xFF, true, "GAU's battle Rage list holds a rage")
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 or H.readWord(0x3C08 + e) < PRICE then
    H.log("[ragetiers] GAU cannot act or pay: fought out")
    return
  end
  local alive = 0
  for s = 0, 5 do if (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 then alive = alive + 1 end end
  if alive > 3 then
    -- the three are level 14: a formation of four bodies or more is run from,
    -- as a careful player would, and the next taken
    mode = "flee"
    H.log(string.format("[ragetiers] %d bodies: run from", alive))
    return
  end
  if alive < 2 then
    -- one body falls to the trance's first turn: the rage is started where
    -- it has turns to play (two or three bodies), and this one fought out
    H.log("[ragetiers] one body: fought out")
    return
  end
  mode = "play"
  plan = { { who = GAU, cmd = CMD_RAGE, rage = first, boost = tier, bank = tier } }
end

local function afterBattle()
  if mode ~= "play" then return end
  if start ~= nil and start.mpRage ~= nil and start.mp1 ~= nil then
    -- the possessed turns are free: his MP since the start's charge
    H.log(string.format("[ragetiers] tier %d: %d possessed turn(s) checked so far", tier, checked[tier]))
  end
  if checked[tier] >= NEED then
    H.log(string.format("[ragetiers] PASSED tier %d: coins %d attack, %d special", tier, tally[tier][1],
      tally[tier][2]))
    tier = tier + 1
  end
end

-- run from a battle (L+R held), and win it through the menus if it cannot be
-- run from (the engine's can't-run bit, $B1 bit 1, held 60 frames)
local function flee()
  local n, refusedN, F = 0, 0, nil
  return H.driveUntil(function() return not H.battleLoadStarted() end, 30000, {
    H.call(function()
      n = n + 1
      refusedN = ((H.readByte(0x00B1) & 0x02) ~= 0) and refusedN + 1 or 0
      if F == nil and n < 1200 and refusedN < 60 then
        H.setPad({ l = true, r = true })
      else
        if not F then
          F = H.newFightDriver("ragetiers-win", { items = true, tactical = true, healer = 2 })
          H.log("[ragetiers] the run was refused or stalled: the battle is won through the menus")
        end
        F.frame()
      end
    end),
  }, "a battle run from")
end

local flip = false
local function encounter()
  return H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.call(function()
      if H.battleLoadStarted() or not H.worldHasControl() then H.setPad({}); return end
      if not H.worldAligned() then return end
      flip = not flip
      H.setPad({ [flip and "left" or "right"] = true })
    end),
  }, "a Veldt encounter fires")
end

H.run({ maxFrames = 2000000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control on the Veldt"),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + GAU) & 7) ~= 0, true, "GAU is in the party (gau_joined)")
    arm()
  end),
  H.driveUntil(function() return tier > 3 end, 1980000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "ragetiers" }), encounter(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 5),
    H.waitFrames(30),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 60000,
        planDone = function()
          settle()
          -- (the possessed turns: until enough are checked, or he falls out of the trance)
          return start ~= nil and start.mp1 ~= nil
            and (checked[tier] >= NEED or not raging(seat) or H.readWord(0x3BF4 + seat * 2) == 0)
        end }),
      H.call(function()
        if start ~= nil and start.mp1 ~= nil and H.battleLoadStarted() and raging(seat) then
          H.assertEq(H.readWord(0x3C08 + seat * 2), start.mpRage, "RULE price: the possessed turns cost nothing")
        end
      end),
    }, {}),
    H.cond(function() return mode == "flee" end, { flee() }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
    H.call(afterBattle),
  }, "the four tiers"),
  H.call(function()
    for t = 0, 3 do
      H.log(string.format("[ragetiers] tier %d: %d turns, %d attack, %d special", t, checked[t], tally[t][1],
        tally[t][2]))
    end
  end),
  H.logStep("[ragetiers] PASS: a rage start costs 8 MP and its points at every tier, the tier is kept, and every "
    .. "possessed turn's coin is the tier's: vanilla's, 3 in 4, 15 in 16, always"),
})
