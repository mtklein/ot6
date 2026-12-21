-- @suite savestate=wor_ancient_boxes slow
-- battle_offering.lua -- the Offering, put on through the Relic menu, in a
-- boosted Fight (the coverage survey's gap 7: held only in a branch, worn by
-- nothing logged; battle_mainhand stages it in the record).
--
-- The Offering's four swings a hand (vanilla) meet OT6's boost: "Fight ... one
-- more hit per point" (docs/PLAYING.md), all from the first hand
-- (battle_mainhand's RULE offering: 4 + boost and 4).  RELM holds one weapon
-- (her Magus Rod; a Genji Shld in the other hand), so her Fight is 4 swings
-- and one more a point, each a pass that reaches Ot6PassTargeted.
--
-- Played, nothing written: wor_ancient_boxes (TERRA, CYAN, CELES, RELM in the
-- Ancient Castle's save room, a branch nothing boots), the Offering from the
-- bag into RELM's second relic slot (H.equipLoadout), through the room's door
-- into the cave (401), random battles paced there (H.paceToEncounter); RELM Fights through the real menus
-- (H.kitBattle) at 0 and then 2 points, the others Defending:
--   RULE swings: 4 + points passes of hers (fewer only when no body stands:
--     the Offering picks its targets at random, so the swings go on while one
--     does);
--   RULE price: no MP, and the points spent.
-- Mutant offerboost (Ot6FightBoost adds no swing: an rtl) is red at "RULE
-- swings".
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_ancient_boxes.mss.lua"

local RELM, OFFERING = 0x08, 0xD3
local CASES = { 0, 2 }
local function relic(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end
local function anyLive() for s = 0, 5 do if live(s) then return true end end return false end

local case, battles, seat, mode, rec = 1, 0, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    if H.readByte(0xB5) ~= 0x00 then return end
    local e = seat * 2
    rec = { f = H.frame, bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e), mp0 = H.readWord(0x3C08 + e),
      passes = 0 }
  end, emu.callbackType.exec, H.sym("Cmd_00"), H.sym("Cmd_00"))
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.passes = rec.passes + 1
  end, emu.callbackType.exec, H.sym("Ot6PassTargeted"), H.sym("Ot6PassTargeted"))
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
  H.assertEq(battles <= 20, true, "the two Fights within 20 battles")
  local b = CASES[case]
  seat, plan, mode, rec = seatOf(RELM), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "RELM is seated")
  local e = seat * 2
  H.log(string.format("[offering] battle %d: RELM's Fight at %d point(s); seat %d bank %d", battles, b, seat,
    H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[offering] RELM cannot act: fought out")
    return
  end
  local target
  for s = 0, 5 do if target == nil and live(s) then target = s end end
  mode = "play"
  -- (the Offering picks its targets: the target select is confirmed where it opens)
  plan = { { who = RELM, cmd = 0x00, boost = b, bank = b, self = true } }
end

local function judge()
  local r, b = rec, CASES[case]
  H.log(string.format("[offering] f%d RELM's Fight at %d pending: %d pass(es); MP %d -> %d, bank %d -> %d", r.f, r.pend,
    r.passes, r.mp0, r.mp1, r.bank0, r.bank1))
  H.assertEq(r.pend, b, string.format("the Fight ran at the %d point(s) raised", b))
  if r.passes < 4 + b then
    H.assertEq(anyLive(), false, string.format("RULE swings: 4 + %d swings, fewer only when no body stands (%d)", b,
      r.passes))
    H.log("[offering] the battle ended in the swings: played again")
    return false
  end
  H.assertEq(r.passes, 4 + b, string.format("RULE swings: the Offering's 4, and %d more for the points", b))
  H.assertEq(r.mp1, r.mp0, "RULE price: no MP")
  local regen = (b == 0 and r.bank0 < 5) and 1 or 0
  H.assertEq(r.bank1, r.bank0 - b + regen, string.format("RULE price: the %d point(s) spent", b))
  return true
end

H.run({ maxFrames = 1200000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.hasControl() end, 1200, "field control", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + RELM) & 7) ~= 0, true, "RELM is in the party (wor_ancient_boxes)")
    H.assertEq(H.invCountOf(OFFERING) > 0, true, "the Offering is in the bag (the Master Pug's drop)")
  end),
  H.equipLoadout(RELM, { { 5, OFFERING } }, { tag = "RELM: Offering" }),
  H.waitUntil(function() return H.hasControl() end, 1800, "back on the map", 5),
  H.call(function() H.assertEq(relic(RELM, 5), OFFERING, "RELM wears the Offering") end),
  -- the save room (402) deals no random battles: through its door (22,42)
  -- into the cave (401), which does
  H.navTo(22, 42, { maxFrames = 3000, arrive = function() return (H.mapId() & 0x1FF) == 401 end }),
  H.release(),
  H.waitUntil(function() return (H.mapId() & 0x1FF) == 401 and H.hasControl() and H.tileAligned() end, 1800,
    "the cave (401)", 5),
  H.call(function() arm() end),
  H.driveUntil(function() return case > #CASES end, 1150000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.paceToEncounter("offering", 0) }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        if judge() then
          H.log(string.format("[offering] PASSED the Fight at %d point(s)", CASES[case]))
          case = case + 1
        end
        rec = nil
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.hasControl() end, 6000, "back in the castle", 5),
  }, "the two Fights"),
  H.logStep("[offering] PASS: with the Offering RELM's Fight swings four times and once more a point, for no MP"),
})
