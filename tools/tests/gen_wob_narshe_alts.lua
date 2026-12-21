-- gen_wob_narshe_alts.lua -- a branch beside the Battle for Narshe (WoB): the two raider fights the game deals
-- one time in four that the line never meets.  Each raider's `battle 22/23, DEFAULT, COLLISION` is a field
-- EventBattle (field/event.asm): UpdateBattleGrpRng steps $1fa2 (on its wrap $1fa3 += $17) and reads
-- v = RNGTbl[$1fa2] + $1fa3; v >= $C0 deals the group's second formation:
--   group 22 (NPC_10-15, objects $19-$1E): 91 Trooper x4, or 92 Bounty Man + Trooper x2 (a species no run met);
--   group 23 (NPC_17-21, objects $20-$24): 89, or 88 HeavyArmor + Trooper x2;
--   group 24 (NPC_16, object $1F): 87 either way.
-- Every collision battle on the map, whichever party it meets, takes one draw, so the formation a raider deals
-- depends on how many fights came before it.  The policy reads the counter and the table (reading is full
-- power) and plays it the way an informed player would: party 1 (TERRA, EDGAR, CELES) holds its place in the
-- line ({20,10}) and steps out to meet raiders on the upper slope (rows <= 18), any raider when the next draw
-- is a first-slot one, and only a raider of a group still owed when the next draw is >= $C0; a raider within
-- three rows of BANON is met whatever the draw.  A raider that bumps a party on its own takes its draw too, and
-- the plan is re-read after every fight.  (A hunt down the whole hill left {20,10} open and let raiders through
-- to BANON twice in the lab.)  Each fight is played by the library's driver with the line's descent table
-- (gen_narshe_battle).  A raider beaten once is set back down the hill and marches again; beaten twice it is
-- gone.  The leg ends when both formations have been fought and won.  On v0.64's narshe_battle the draws are
-- A0 A8 B0 B8 14 98 DF AC 2D 5D F0: fight 7 met a group-23 raider (88) and fight 11 a group-22 one (92).
-- Boots `narshe_battle` (gen_narshe_battle: the defense live, parties at {20,10}/{18,10}/{22,10}).
-- No leg boots what it leaves (the state `wob_narshe_alts`).
local H = dofile("tools/tests/lib/ot6.lua")

local function map() return H.mapId() & 0x1ff end
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end

local GROUP = { [0x19] = 22, [0x1A] = 22, [0x1B] = 22, [0x1C] = 22, [0x1D] = 22, [0x1E] = 22, [0x1F] = 24,
  [0x20] = 23, [0x21] = 23, [0x22] = 23, [0x23] = 23, [0x24] = 23 }
local ALT = { [22] = 92, [23] = 88 }          -- the slot-2 formations owed
local KEFKA_OBJ = 0x10
-- The line holds: party 1 meets raiders only near the top, so the gap it leaves at {20,10} is short (a hunt
-- down the hill let raiders through to BANON twice in the lab), and it goes back to its place between fights.
local THREAT_Y = 13          -- a raider this close to BANON ({20,7}) is met at once, whatever the draw
local HUNT_Y = 18            -- party 1 goes out no further than this row
local GUARD = { 20, 10 }     -- party 1's place in the line
local DESCENT = { tactical = true, boost = true, bank = 2, items = true,
  healer = 0, healPercent = 70, tool = H.AUTOCROSSBOW }

local RNG = H.sym("RNGTbl") & 0x3FFFFF
local function nextDraw()
  local a, b = (H.readByte(0x1fa2) + 1) & 0xFF, H.readByte(0x1fa3)
  if a == 0 then b = (b + 0x17) & 0xFF end
  return (H.readRomByte(RNG + a) + b) & 0xFF
end
local function visible(o) return (H.readByte(0x0867 + 0x29 * o) & 0x80) ~= 0 end

local won, met, fights = {}, {}, 0
local function owed()
  local t = {}
  for g, f in pairs(ALT) do if not won[f] then t[g] = true end end
  return t
end
local function allWon() return won[88] and won[92] end

-- one fight: walk out and meet the raider the plan names (or take the one that meets the party), play the
-- battle, and come back to control
local D = nil
local function huntOne(k)
  local battN, wipeN, bt, phase = 0, 0, nil, "field"
  local hb, plan = -600, nil
  local avoid = {}
  local kx, ky = H.objX(KEFKA_OBJ), H.objY(KEFKA_OBJ)
  for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do avoid[((ky + d[2]) << 8) | (kx + d[1])] = true end
  local function lost(what)
    error(string.format("[alts] THE PARTY IS WIPED -- %s in battle #%s at f%d", what, bt and tostring(bt.n) or "?",
      H.frame), 0)
  end
  return H.driveUntil(function()
    return phase == "done"
  end, 30000, {
    H.call(function()
      D = D or H.newFightDriver("alts", DESCENT)
      wipeN = H.partyWipedInBattle() and wipeN + 1 or 0
      if wipeN >= 90 then lost("the battle table read wiped for 90 frames") end
      if (H.gameOverFired or 0) > 0 then lost("the run canary counted a game over") end
      if map() ~= 22 and not H.battleLoadStarted() then
        error(string.format("[alts] left map 22 outside a battle (map %d f%d): a raider reached BANON", map(),
          H.frame), 0)
      end
      battN = H.battleLoadStarted() and battN + 1 or 0
      if H.frame % 300 == 0 and battN == 0 then
        local t = {}
        for o = 0x19, 0x24 do
          if visible(o) then t[#t + 1] = string.format("$%02X(%d,%d)", o, H.objX(o), H.objY(o)) end
        end
        H.log(string.format("[alts] f%d raiders: %s; party %d at (%d,%d) ctl=%s", H.frame, table.concat(t, " "),
          H.readByte(0x1a6d), H.fieldX(), H.fieldY(), tostring(H.hasControl())))
      end
      if battN >= 3 then
        if battN == 3 then
          fights = fights + 1
          local f = H.readWord(0x11e0)
          bt = { n = fights, f0 = H.frame, form = f, party = H.readByte(0x1a6d) }
          met[f] = (met[f] or 0) + 1
          local w = H.formationWords()
          H.log(string.format("[alts] battle #%d up f%d: party %d, formation %d (%04X %04X %04X %04X %04X %04X), "
            .. "$1fa2=%02X $1fa3=%02X, planned %s", fights, H.frame, bt.party, f, w[1], w[2], w[3], w[4], w[5], w[6],
            H.readByte(0x1fa2), H.readByte(0x1fa3), plan and string.format("obj $%02X (group %d, draw $%02X)",
            plan.o, GROUP[plan.o], plan.v) or "none (met on its own)"))
          if ALT[22] == f or ALT[23] == f then H.screenshot(string.format("wob_narshe_alts_f%d_up", f)) end
          phase = "battle"
        end
        if bt and battN == 900 and (ALT[22] == bt.form or ALT[23] == bt.form) then
          H.screenshot(string.format("wob_narshe_alts_f%d_mid", bt.form))
        end
        D.frame()
        return
      end
      D.idle()
      if phase == "battle" then
        H.log(string.format("[alts] battle #%d (formation %d, party %d) WON at f%d, %d frames", bt.n, bt.form,
          bt.party, H.frame, H.frame - bt.f0))
        if ALT[22] == bt.form or ALT[23] == bt.form then won[bt.form] = true end
        phase = "after"
      end
      if H.dialogWaiting() then H.setPad(H.frame % 8 < 4 and { "a" } or {}); return end
      if not (H.hasControl() and H.tileAligned()) then
        if phase ~= "walk" then H.setPad({}) end
        return
      end
      if phase == "after" then H.setPad({}); phase = "done"; return end
      -- plan: the raider to meet
      local v = nextDraw()
      local want = v >= 0xC0 and owed() or { [22] = true, [23] = true, [24] = true }
      local px, py = H.fieldX(), H.fieldY()
      -- BANON first: a raider within THREAT_Y rows of the top is met whatever the draw (one that reaches him is
      -- the GameOver, `_cccbaa`); the draw it takes moves the plan along
      local threat = false
      for o, _ in pairs(GROUP) do
        if visible(o) and H.objY(o) <= THREAT_Y then threat = true end
      end
      local best, bestPath, bestLen = nil, nil, 1e9
      for o, g in pairs(GROUP) do
        if visible(o) and ((threat and H.objY(o) <= THREAT_Y) or (not threat and want[g] and H.objY(o) <= HUNT_Y)) then
          local ox, oy = H.objX(o), H.objY(o)
          if math.abs(ox - px) + math.abs(oy - py) == 1 then
            best, bestPath, bestLen = o, { ox > px and "right" or ox < px and "left" or oy > py and "down" or "up" }, 0
          else
            for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
              local p = H.bfsPath(ox + d[1], oy + d[2], nil, avoid)
              if p and #p < bestLen and #p > 0 then best, bestPath, bestLen = o, p, #p end
            end
          end
        end
      end
      if H.frame - hb >= 300 then
        hb = H.frame
        H.log(string.format("[alts] f%d at (%d,%d): next draw $%02X (%s), owed %s, target %s", H.frame, px, py, v,
          v >= 0xC0 and "slot 2" or "slot 1", (won[92] and "" or "92 ") .. (won[88] and "" or "88"),
          best and string.format("$%02X g%d (%d,%d) %d steps", best, GROUP[best], H.objX(best), H.objY(best),
          bestLen) or "none: hold"))
      end
      if not best then
        -- nothing to meet on this draw: stand guard in party 1's own place below BANON
        plan, phase = nil, "field"
        local p = (px ~= GUARD[1] or py ~= GUARD[2]) and H.bfsPath(GUARD[1], GUARD[2], nil, avoid) or nil
        if p and #p > 0 then phase = "walk"; H.setPad({ [H.movePress(p[1]) or p[1]] = true }) else H.setPad({}) end
        return
      end
      plan = { o = best, v = v }
      phase = "walk"
      H.setPad({ [H.movePress(bestPath[1]) or bestPath[1]] = true })
    end),
  }, string.format("hunt #%d: meet a raider and win", k))
end

local steps = {
  H.loadState("build/states/narshe_battle.mss.lua"),
  H.waitFrames(10),
  H.call(function()
    H.assertEq(map(), 22, "booted on map 22 (gen_narshe_battle's narshe_battle)")
    H.assertEq(sw(0x0132), 1, "the defense is live, $0132 (gen_narshe_battle's narshe_battle)")
    H.assertEq(H.readByte(0x1a6d), 1, "party 1 active (gen_narshe_battle's narshe_battle)")
    for o, g in pairs(GROUP) do
      H.assertEq(visible(o), true, string.format("raider object $%02X (group %d) on the field", o, g))
    end
    local a, b, t = H.readByte(0x1fa2), H.readByte(0x1fa3), {}
    for i = 1, 16 do
      a = (a + 1) & 0xFF; if a == 0 then b = (b + 0x17) & 0xFF end
      t[#t + 1] = string.format("%02X", (H.readRomByte(RNG + a) + b) & 0xFF)
    end
    H.log(string.format("[alts] boot: $1fa2=%02X $1fa3=%02X; the next 16 event-battle draws: %s", H.readByte(0x1fa2),
      H.readByte(0x1fa3), table.concat(t, " ")))
    H.screenshot("wob_narshe_alts_boot")
  end),
}
for k = 1, 30 do
  steps[#steps + 1] = H.lazy(function()
    if allWon() then return H.call(function() end) end
    return H.seqStep({
      huntOne(k),
      H.release(),
      H.waitFrames(10),
      H.fieldCare({ tag = string.format("care after hunt #%d", k), threshold = 0.7, mpFloor = 0.4 }),
    })
  end)
end
steps[#steps + 1] = H.call(function()
  local t = {}
  for f, n in pairs(met) do t[#t + 1] = string.format("%d x%d", f, n) end
  table.sort(t)
  H.log(string.format("[alts] %d fights; formations met: %s", fights, table.concat(t, ", ")))
  H.assertEq(won[92] == true, true, "formation 92, Bounty Man + Trooper x2 (group 22's second slot), fought and won")
  H.assertEq(won[88] == true, true, "formation 88, HeavyArmor + Trooper x2 (group 23's second slot), fought and won")
  H.assertPartyStanding("wob_narshe_alts")
  H.screenshot("wob_narshe_alts_done")
end)
steps[#steps + 1] = H.saveState("wob_narshe_alts.mss")
steps[#steps + 1] = H.logStep(function()
  return string.format("wob_narshe_alts generated: %d fights, 92 and 88 won, party 1 at (%d,%d)", fights,
    H.fieldX(), H.fieldY())
end)

H.run({ maxFrames = 400000, allowGameOver = true }, steps)
