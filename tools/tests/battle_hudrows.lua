-- @suite savestate=kolts_cave
-- battle_hudrows: a gauged monster always has its shield line, on a field
-- row, clear of every other line (v0.56 Gold Bear).
--
-- v0.55 play: in the South Figaro cave (formation $178, the Gold Bear and a
-- Primordite) the bear showed no line at all, from the fight's open to its
-- end, alone or not.  The builder placed a line from the sprite's bottom
-- plus the species' sprite-priority seed (MonsterOverlap, $48 for the
-- bear), and the bear's line stood on bg3 row 22, behind the command
-- windows.  Ot6BgHudLine now keeps a line on the field's rows (0-18) and
-- clear of every lower slot's line (@rowfit, @try).
--
-- The cave fight is staged, a declared unit-test expedient
-- (tools/state_write_waivers.txt): from kolts_cave the party paces into
-- whatever the cave deals, twice; at LoadBattleProp the formation word
-- ($11E0) is written to $178, and as the game decides the type
-- (InitBattleType's entry) $201f is written: a front attack, then a back
-- attack (the formation allows both).  Everything after is play: the
-- route's fight driver, its kill order the Primordite first, so the bear
-- also stands alone.  H.hudScreenWatch holds every drawn frame to the
-- screen invariant (lib/ot6.lua M.hudScreenCheck), whose v0.56 Gold Bear arm fails a
-- frame where a shown, living, gauged monster has no line, a line behind
-- the windows, or a line sharing cells with another.
-- Controls, per case: the formation and type the battle really had; frames
-- on which the bear's line lead was FOUND on the screen under it (the
-- pixel search, lib M.hudFind) beside the Primordite, and with the bear
-- alone, >= 30 each.
-- Mutant hudrows (configure.py: the v0.55 row and placement) red at the
-- invariant.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/kolts_cave.mss.lua"
local FORMATION = 0x178
local BEAR, PRIMORDITE = 0x0F5, 0x094
local CASES = { { 0, "front attack" }, { 1, "back attack" } }

local want, stage = nil, false
local ibt, lbp = H.sym("InitBattleType"), H.sym("LoadBattleProp")
emu.addMemoryCallback(function()
  if not stage then return end
  -- declared staging (tools/state_write_waivers.txt): the formation
  H.writeWord(0x11E0, FORMATION)
  stage = false
end, emu.callbackType.exec, lbp, lbp)
emu.addMemoryCallback(function()
  if want == nil then return end
  -- declared staging (tools/state_write_waivers.txt): the battle type
  H.writeByte(0x201f, want)
  want = nil
end, emu.callbackType.exec, ibt, ibt)

-- per case: drawn frames with the bear's lead found beside the Primordite,
-- and with the bear alone
local seen, cur = {}, nil
local function slotOf(sp)
  for k = 0, 5 do
    if (H.readByte(0x3aa8 + 2 * k) & 1) == 1 and H.readWord(0x57c0 + 2 * k) == sp then return k end
  end
end
emu.addEventCallback(function()
  if cur == nil or not H.battleActive() then return end
  local S, s = H.hudScreen, seen[cur]
  -- the screen watch's summary of the last drawn frame (its callback may run
  -- after this one: the frame before), each counted once
  if not S.last or S.lastFrame == s.counted or S.lastFrame < H.frame - 1 then return end
  s.counted = S.lastFrame
  local b, p = slotOf(BEAR), slotOf(PRIMORDITE)
  if not b then return end
  local alive = function(k)
    return k and (H.readByte(0x201e) >> k) & 1 == 1 and (H.readByte(0x3eec + 2 * k) & 0xC2) == 0
  end
  if not alive(b) then return end
  if S.last.found and S.last.found[b] then
    if alive(p) then s.both = s.both + 1 else s.alone = s.alone + 1 end
  end
end, emu.eventType.endFrame)

local steps = { H.waitFrames(20), H.call(function() H.hudScreenWatch() end) }
for c, case in ipairs(CASES) do
  local f0, bad0
  steps[#steps + 1] = H.loadState(STATE)
  steps[#steps + 1] = H.waitFrames(10)
  steps[#steps + 1] = H.call(function()
    want, stage = case[1], true
    seen[c] = { both = 0, alone = 0 }; cur = c
    f0, bad0 = H.hudScreen.frames, H.hudScreen.bad
  end)
  steps[#steps + 1] = H.paceToEncounter("hudrows " .. case[2], 0)
  steps[#steps + 1] = H.waitUntil(function() return H.battleActive() end, 900, "battle active", 5)
  steps[#steps + 1] = H.call(function()
    H.assertEq(H.readWord(0x11E0) & 0x3FF, FORMATION, "control: the staged fight is formation $178")
    H.assertEq(H.readByte(0x201f), case[1], "control: the staged fight is a " .. case[2] .. " ($201f)")
    H.assertEq(slotOf(BEAR) ~= nil and slotOf(PRIMORDITE) ~= nil, true,
      "control: the Gold Bear and the Primordite stand")
  end)
  local F = nil
  steps[#steps + 1] = H.call(function()
    F = H.newFightDriver("hudrows", { items = true,
      focus = { { species = PRIMORDITE }, { species = BEAR } } })
  end)
  steps[#steps + 1] = H.driveUntil(function() return not H.battleLoadStarted() end, 30000, {
    H.call(function() F.frame() end),
  }, "the cave fight, the Primordite first")
  steps[#steps + 1] = H.call(function() cur = nil end)
  steps[#steps + 1] = H.call(function()
    local S, s = H.hudScreen, seen[c]
    H.log(string.format("[hudrows] %s: %d battle frames checked, %d with a violation; the bear's line seen "
      .. "under it on %d frames beside the Primordite, %d alone", case[2], S.frames - f0, S.bad - bad0,
      s.both, s.alone))
    H.assertEq(S.bad - bad0, 0, "INVARIANT: in the " .. case[2] .. " every gauged monster has its line, "
      .. "on the field, clear of the others")
    H.assertEq(s.both >= 30, true, "control: the bear's line seen beside the Primordite (>= 30 frames)")
    H.assertEq(s.alone >= 30, true, "control: the bear's line seen with the bear alone (>= 30 frames)")
  end)
end
H.run({ maxFrames = 80000 }, steps)
