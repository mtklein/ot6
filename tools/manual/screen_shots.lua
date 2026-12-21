-- tools/manual/screen_shots.lua: the annotated battle screen on the booklet's
-- "The Battle Screen" page.  Not a test; tools/manual/shots.py runs it with
-- OT6_NO_PUBLISH=1.
--
-- Boots vargas_won (EDGAR, LOCKE, TERRA and SABIN on a Kolts ledge) and paces
-- into a battle.  It writes how many Boost Points each character holds, a
-- different number for each, and shows the Trilium's two weapon weaknesses
-- found (an illustration, staged: nothing here is evidence), then waits for
-- LOCKE's command window and presses the R Button
-- twice, so that he alone is boosting: his arrows and glow are the real ones,
-- and the other three show their dots.  Takes "screen_<k>" every 4 frames,
-- k = 1..16, as the glow pulses.
local H = dofile("tools/tests/lib/ot6.lua")
local LOCKE = 1
local HOLDS = { [0] = 5, [1] = 3, [2] = 1, [3] = 4 }      -- by character slot
local function bp(slot) return 0x3e9c + slot * 2 end
local function pending(slot) return H.readByte(0x3e9d + slot * 2) end
local function windowOf(slot)
  return H.readByte(0x7bca) ~= 0 and H.readByte(0x7bc2) == 0x05 and H.readByte(0x62ca) == slot
end

local shots, k = {}, 0
for _ = 1, 16 do
  shots[#shots + 1] = H.call(function() k = k + 1; H.screenshot("screen_" .. k) end)
  shots[#shots + 1] = H.waitFrames(4)
end

local t = 0
H.run({ maxFrames = 40000 }, {
  H.loadState("build/states/vargas_won.mss.lua"),
  H.waitFrames(55),     -- this wait draws a normal formation and a quiet moment, the glow bright at screen_1 (v0.64: at 43 a
                        -- blow lands on LOCKE in screen_1; v0.61: at 47 EDGAR was hit); 30 draws a back attack
  H.paceToEncounter("manual", 0),
  H.waitUntil(function() return H.battleActive() end, 900, "battle armed", 5),
  H.call(function()
    for slot, n in pairs(HOLDS) do H.writeByte(bp(slot), n) end
    -- the Trilium's two weapon weaknesses shown found (staged, as the holds are): the page's marker 2, "A weakness
    -- you have found", points at the second cell of its line.  v0.61's play had found both by vargas_won; since
    -- v0.62 the line has found one ($01 of its row $03), and the cell read "?"
    for m = 0, 5 do
      if H.readWord(0x57C0 + 2 * m) == 0x032 then
        H.writeByte(0x3EA5 + 2 * m, H.readByte(0x3EA5 + 2 * m) | (H.readByte(0x3EA4 + 2 * m) & 0x7F))
      end
    end
  end),
  -- X passes the turn to the next character whose gauge is full
  H.driveUntil(function()
    if windowOf(LOCKE) then H.setPad({}) return true end
    return false
  end, 3000, {
    H.call(function()
      t = t + 1
      local open = H.readByte(0x7bca) ~= 0 and H.readByte(0x7bc2) == 0x05
      H.setPad(open and t % 24 < 4 and { x = true } or {})
    end),
    H.waitFrames(1),
  }, "LOCKE's command window"),
  H.waitFrames(30),
  H.call(function() H.setPad({ r = true }) end), H.waitFrames(6),
  H.call(function() H.setPad({}) end), H.waitFrames(12),
  H.call(function() H.setPad({ r = true }) end), H.waitFrames(6),
  H.call(function() H.setPad({}) end), H.waitFrames(30),
  H.call(function()
    for slot = 0, 3 do
      H.log(string.format("[screen] slot %d holds %d, boosting %d", slot, H.readByte(bp(slot)), pending(slot)))
      H.assertEq(pending(slot), slot == LOCKE and 2 or 0, "only LOCKE is boosting, with two points")
    end
  end),
  H.repeatN(1, shots),
})
