-- @suite slow
-- battle_leap.lua -- GAU's Leap on the Veldt, played: he leaps, learns the
-- formation's rages, and comes back (the coverage survey's gap 3,
-- build/attempts/coverage-v064/REPORT.md: Leap had nothing at all).
--
-- docs/PLAYING.md (Gau): "On the Veldt, Leap replaces Fight.  It costs nothing
-- and takes no boost"; "Gau learns a rage by Leaping on the Veldt and
-- returning."  OT6 writes the Veldt row (Ot6VeldtRow: Leap shares the Fight
-- row, battle_gaufight), drops a boost raised for it (Ot6CmdNoBoost, #463)
-- and prices it at nothing (Ot6AbilityCost has no $11 arm).  The leap itself,
-- the learning (BattleEnd_02 -> LearnRage) and the return (character AI $0A
-- at a Veldt battle's end, InitParty) are vanilla's.
--
-- Played, nothing written: Continue wor-gau-v1 (SABIN, GAU, TERRA and CELES
-- on the Falcon's tile by Duncan's house), board, lift off from the wheel and
-- land on the Veldt (gen_wor_veldt's landing, (199,85)); the world map walked
-- left and right into Veldt encounters.  GAU acts through the real menus
-- (H.kitBattle), the others Defend, then fight.  (gau_joined's SABIN and CYAN
-- at level 14 could not carry the battles after he leaps: the Veldt's
-- five-body formation $045, which cannot be run from, wiped them on 5 of 16
-- shifts, build/attempts/wt/v065-abilities/sweep/gau/.)
--   RULE row: on the Veldt GAU's first row is Leap ($11), not Fight;
--   RULE leap: Leap at one point raised on the command window: Cmd_11 runs
--     for his seat and the leap lands (TargetEffect_54: status 4's Hide, $20,
--     on his seat and the end-of-battle event 2, $3A6E = $04, as the action
--     ends); a
--     formation that will not be leapt is fought out and the next
--     taken;
--   RULE noboost: that turn's raised point is dropped: his bank ends as an
--     unboosted turn's and no MP left his pool (Leap is free);
--   RULE learn: once the battle is won he is out of the party and off the
--     roster's available bits ($1EDF bit 3), and every monster of the
--     formation with an index below 256 is a learned rage ($1D2C);
--   RULE return: the three fight on across the Veldt until GAU comes back
--     (he joins a party of three or fewer at a won Veldt battle's end, 5/8 of
--     the time: at most 40 battles): he is in the party again, available, the
--     leap's rages still learned, and in the next Veldt battle his first row
--     is Leap again.
-- Mutant cmdnoboost (Ot6CmdNoBoost an rtl) is red at "RULE noboost".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")
local VELDT_LANDING = { 199, 85 }          -- gen_wor_veldt's
local FIGHT = {}
H.NAV_REFIRE_HOLD = true
local K = H.worLegKit({ fight = FIGHT })

local GAU = 0x0B
local CMD_FIGHT, CMD_LEAP, CMD_RAGE = 0x00, 0x11, 0x10

local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function rows(a)
  local t = {}
  for r = 0, 3 do t[r] = H.readByte(0x202E + a * 12 + r * 3) end
  return t
end
local function learned(id) return (H.readByte(0x1D2C + (id >> 3)) >> (id & 7)) & 1 == 1 end
local function inParty() return (H.readByte(0x1850 + GAU) & 7) ~= 0 end
local function available() return (H.readByte(0x1EDF) & 0x08) ~= 0 end

local stage, battles, seat, mode = "leap", 0, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local rec = nil          -- the Leap turn, from the engine
local learnIds = nil     -- the formation's monster indexes as LearnRage read them
local leapBattle = nil

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or stage ~= "leap" then return end
    if (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    rec = { f = H.frame, bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e), mp0 = H.readWord(0x3C08 + e) }
  end, emu.callbackType.exec, H.sym("Cmd_11"), H.sym("Cmd_11"))
  emu.addMemoryCallback(function()
    if rec == nil or rec.effect then return end
    rec.effect = H.frame
  end, emu.callbackType.exec, H.sym("TargetEffect_54"), H.sym("TargetEffect_54"))
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or seat == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
    -- the leap's marks, as the action ends: the status TargetEffect_54
    -- queued ($3DE9 bit $20, status 4's Hide) applied to his seat ($3EF9),
    -- and the battle's end event 2 ($3A6E = $04, BattleEnd_02)
    rec.leapt = (H.readByte(0x3EF9 + seat * 2) & 0x20) ~= 0 and H.readByte(0x3A6E) == 0x04
    H.log(string.format("[leap] f%d his action ends: status 4 $%02X, $3A6E $%02X, effect at f%s", H.frame,
      H.readByte(0x3EF9 + seat * 2), H.readByte(0x3A6E), tostring(rec.effect)))
  end, emu.callbackType.exec, ae, ae)
  emu.addMemoryCallback(function()
    if stage ~= "leap" or rec == nil then return end
    learnIds = {}
    for s = 0, 5 do learnIds[#learnIds + 1] = H.readWord(0x2001 + s * 2) end
  end, emu.callbackType.exec, H.sym("LearnRage"), H.sym("LearnRage"))
end

local function settle()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 or rec.bank1 ~= nil then return end
  local e = seat * 2
  rec.bank1, rec.mp1 = H.readByte(0x3E9C + e), H.readWord(0x3C08 + e)
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 50, true, "the leap and the return within 50 Veldt battles")
  seat, plan, mode = seatOf(GAU), {}, "fightout"
  local ids = {}
  for s = 0, 5 do
    if (H.readByte(0x3AA8 + s * 2) & 1) == 1 then ids[#ids + 1] = string.format("%d:$%03X", s, H.readWord(0x57C0 + s * 2)) end
  end
  H.log(string.format("[leap] battle %d (%s): GAU seat %s; bodies %s", battles, stage, tostring(seat),
    table.concat(ids, " ")))
  local alive = 0
  for s = 0, 5 do if (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 then alive = alive + 1 end end
  if stage == "leap" then
    H.assertEq(seat ~= nil, true, "GAU is seated for the leap")
    local r = rows(seat)
    H.log(string.format("[leap] GAU's rows %02X %02X %02X %02X", r[0], r[1], r[2], r[3]))
    H.assertEq(r[0], CMD_LEAP, "RULE row: on the Veldt GAU's first row is Leap ($11)")
    local fight = false
    for i = 0, 3 do if r[i] == CMD_FIGHT then fight = true end end
    H.assertEq(fight, false, "RULE row: and no Fight row")
    if H.readWord(0x3BF4 + seat * 2) == 0 or (H.readByte(0x3EE4 + seat * 2) & 0xE2) ~= 0 then
      H.log("[leap] GAU cannot act: fought out")
      return
    end
    rec, learnIds, mode = nil, nil, "play"
    plan = { { who = GAU, cmd = CMD_LEAP, boost = 1, bank = 1, self = true } }
  elseif stage == "again" then
    H.assertEq(seat ~= nil, true, "RULE return: GAU is seated in the next Veldt battle")
    local r = rows(seat)
    H.log(string.format("[leap] GAU's rows after his return %02X %02X %02X %02X", r[0], r[1], r[2], r[3]))
    H.assertEq(r[0], CMD_LEAP, "RULE return: his first row is Leap again")
    H.assertEq(r[1], CMD_RAGE, "RULE return: and his second Rage")
    stage = "done"
  end
end

local function afterLeapBattle()
  if stage ~= "leap" or rec == nil then return end
  H.assertEq(rec.bank1 ~= nil, true, "the Leap turn settled before the battle ended")
  H.log(string.format("[leap] f%d Leap at %d BP pending: bank %d -> %d, MP %d -> %d, %s", rec.f, rec.pend, rec.bank0,
    rec.bank1, rec.mp0, rec.mp1, rec.leapt and "he leapt" or "no leap"))
  if not rec.leapt then
    H.log("[leap] the formation would not be leapt (or he was alone): the next battle is taken")
    rec = nil
    return
  end
  H.assertEq(rec.pend, 1, "RULE leap: Leap ran with the one point raised on the command window pending")
  H.assertEq(rec.effect ~= nil, true, "RULE leap: the leap's special effect ran (TargetEffect_54)")
  local regen = rec.bank0 < 5 and 1 or 0
  H.assertEq(rec.bank1, rec.bank0 + regen, string.format("RULE noboost: the bank ends as an unboosted turn's (%d -> %d)",
    rec.bank0, rec.bank0 + regen))
  H.assertEq(rec.mp1, rec.mp0, "RULE noboost: no MP left his pool (Leap is free)")
  H.assertEq(inParty(), false, "RULE learn: after the battle GAU is out of the party")
  H.assertEq(available(), false, "RULE learn: and off the available roster ($1EDF bit 3)")
  H.assertEq(learnIds ~= nil, true, "RULE learn: LearnRage ran at the battle's end")
  local got = {}
  for _, id in ipairs(learnIds) do
    if id < 0x100 then
      got[#got + 1] = string.format("$%02X", id)
      H.assertEq(learned(id), true, string.format("RULE learn: the formation's monster $%02X is a learned rage", id))
    end
  end
  H.log("[leap] rages from the leap: " .. table.concat(got, " "))
  leapBattle = { ids = learnIds }
  stage = "return"
end

local home, away
local function encounter()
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
  }, "a Veldt encounter fires")
end

H.run({ maxFrames = 2000000 }, {
  H.bootCheckpoint("wor-gau-v1"),
  H.call(function()
    H.assertEq(inParty(), true, "GAU is in the party (wor-gau-v1)")
  end),
  K.board(),
  H.withReset((function()
    local ph = 0
    return H.driveUntil(function() return K.map() == 11 and K.settled() end, 2400, {
      H.call(function()
        ph = (ph + 1) % 16
        H.setPad((H.airshipControl() and ph < 4) and { "x" } or {})
      end),
    }, "X: to the Falcon's deck (map 11)")
  end)(), function() end),
  K.liftOff(),
  H.flyTo(VELDT_LANDING[1], VELDT_LANDING[2], { what = "the Falcon down on the Veldt", fight = FIGHT }),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control on the Veldt"),
  H.call(function()
    H.assertEq(available(), true, "GAU is on the available roster")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable Veldt tile beside the landing")
    arm()
  end),
  H.driveUntil(function() return stage == "done" end, 1980000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "leap" }), encounter(), H.release() },
      {}),
    H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 5),
    H.waitFrames(30),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 30000,
        planDone = function() settle(); return rec ~= nil and rec.bank1 ~= nil end }),
      H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    }, {
      H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    }),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
    H.call(function()
      afterLeapBattle()
      if stage == "return" and inParty() then
        H.assertEq(available(), true, "RULE return: GAU is back on the available roster")
        for _, id in ipairs(leapBattle.ids) do
          if id < 0x100 then
            H.assertEq(learned(id), true, string.format("RULE return: the leap's rage $%02X is still learned", id))
          end
        end
        H.log(string.format("[leap] GAU came back after battle %d", battles))
        stage = "again"
      end
    end),
  }, "the leap and the return"),
  H.logStep("[leap] PASS: on the Veldt Leap is GAU's first row; he leaps free, the raised point dropped; the battle's "
    .. "rages are learned and he is gone, and he comes back with them to Leap again"),
})
