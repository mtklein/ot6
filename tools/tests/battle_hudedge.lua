-- @suite savestate=kolts_cave
-- battle_hudedge: the shield lines at the screen's edges (#573 A6).
--
-- A back attack stands monsters at the screen's right edge, and v0.54 drew
-- such a monster's line from its centre with nothing holding it on the
-- screen: the audit saw a Cirpius's line clipped at x=255 in a back attack
-- on Mt. Kolts (opening-audit crops/s_93540.png, sf_ba.png).  The builder
-- holds a line's anchor to columns 2..27 (Ot6BgHudLine @clamp), so all six
-- cells stay on the screen and the emblem clear of the battle screen's
-- masked left 8 pixels.
--
-- The opening's legs meet back and side attacks by the draw, and on round
-- two's ROM none of their monsters stood far enough out (gen_kolts and
-- gen_edgar on the clamp's mutant: 0 violations; a pincer forced on a
-- normal formation lays it out as a front attack).  So this suite stages
-- the edge, a declared unit-test expedient (tools/state_write_waivers.txt):
-- from kolts_cave it paces into whatever the cave deals, twice; as the game
-- decides the type (InitBattleType's entry, right after ChooseBattleType's
-- `stx $201f`) it writes $201f (a back attack, then a front attack), and
-- from the battle's first frame it holds the first shown monster's x
-- ($80c3, from which the game derives the centre $800f a line anchors on)
-- so the centre stands at x=244, then x=12.  The fight is the route's
-- fight driver's.  H.hudScreenWatch holds every drawn frame to the screen
-- invariant (lib/ot6.lua M.hudScreenCheck): no line passes x=255, wraps
-- into the next row or puts its lead under the masked column, each lies
-- under its monster (or at the clamp's held column beside it).
-- Controls, per case: the type the battle really had ($201f), >= 300
-- frames checked, line-frames whose unclamped anchor is outside 1..27.
-- Mutants (configure.py): hudclamp (the upper bound gone) red in the back
-- attack, hudclampmin (the lower bound gone) red in the front attack.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/kolts_cave.mss.lua"
-- { battle type, name, the held monster's centre x }
local CASES = { { 1, "back attack", 244 }, { 0, "front attack", 12 } }

local want = nil              -- the battle type the next InitBattleType gets
local ibt = H.sym("InitBattleType")
emu.addMemoryCallback(function()
  if want == nil then return end
  -- declared staging (tools/state_write_waivers.txt): the battle type
  H.writeByte(0x201f, want)
  want = nil
end, emu.callbackType.exec, ibt, ibt)

local seen, cur = {}, nil   -- per case: line-frames at the edge, the extreme centre
emu.addEventCallback(function()
  if cur == nil or not H.battleActive() then return end
  local s, case = seen[cur], CASES[cur]
  s.form = H.readWord(0x11E0) & 0x3FF
  local shown = H.readByte(0x201e)
  -- declared staging (tools/state_write_waivers.txt): from the battle's
  -- first frame, the first shown monster's x ($80c3, its sprite's left,
  -- from which the game derives $800f, the centre a line anchors on) is
  -- held so its centre sits at the case's edge, the same slot to the end;
  -- the line builder and the screen check both take the monster from these
  -- cells (its body's picture stays where the formation put it)
  if s.slot == nil then
    for k = 0, 5 do
      if (shown >> k) & 1 == 1 then s.slot = k; break end
    end
  end
  if s.slot then
    local k = s.slot
    local half = (H.readByte(0x812f + 2 * k) * 8) // 2
    H.writeByte(0x80c3 + 2 * k, (case[3] - half) & 0xFF)
  end
  for k = 0, 5 do
    if (shown >> k) & 1 == 1 and H.readWord(H.HUD_SHADOW + 14 * k) ~= 0 then
      local cx = H.readByte(0x800f + 2 * k)
      -- an unclamped anchor (centre/8 - 1) past column 27 or before 1
      if (cx >> 3) - 1 > 27 or (cx >> 3) - 1 < 1 then s.edge = s.edge + 1 end
    end
  end
end, emu.eventType.endFrame)

local steps = { H.waitFrames(20), H.call(function() H.hudScreenWatch() end) }
for c, case in ipairs(CASES) do
  local f0, bad0
  steps[#steps + 1] = H.loadState(STATE)
  steps[#steps + 1] = H.waitFrames(10)
  steps[#steps + 1] = H.call(function()
    want = case[1]
    seen[c] = { edge = 0 }; cur = c
    f0, bad0 = H.hudScreen.frames, H.hudScreen.bad
  end)
  steps[#steps + 1] = H.paceToEncounter("hudedge " .. case[2], 0)
  steps[#steps + 1] = H.waitUntil(function() return H.battleActive() end, 900, "battle active", 5)
  steps[#steps + 1] = H.call(function()
    H.assertEq(H.readByte(0x201f), case[1], "control: the staged fight is a " .. case[2] .. " ($201f)")
  end)
  steps[#steps + 1] = H.fightBattleByMenu(30000)
  steps[#steps + 1] = H.call(function() cur = nil end)
  steps[#steps + 1] = H.call(function()
    local S, s = H.hudScreen, seen[c]
    H.log(string.format("[hudedge] formation $%03X", s.form or 0))
    H.log(string.format("[hudedge] %s, slot %s held at centre x=%d: %d battle frames checked, %d with a "
      .. "violation, %d line-frames at the edge (unclamped anchor outside columns 1..27)",
      case[2], tostring(s.slot), case[3], S.frames - f0, S.bad - bad0, s.edge))
    H.assertEq(S.frames - f0 >= 300, true, "control: >= 300 battle frames checked in the " .. case[2])
    H.assertEq(s.edge >= 1, true, "control: a line's monster stood at the screen's edge in the " .. case[2])
    H.assertEq(S.bad - bad0, 0, "INVARIANT: in the " .. case[2] .. " every line stays on the screen, "
      .. "under its monster")
  end)
end
H.run({ maxFrames = 60000 }, steps)
