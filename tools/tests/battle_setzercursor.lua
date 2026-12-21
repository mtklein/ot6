-- @suite slow
-- battle_setzercursor.lua -- SETZER's table: the cursor stays on the rows it
-- has.
--
-- The Slot command opens Setzer's table (ot6_setzer.asm Ot6SetzerListOpen):
-- Slot, Coin Toss, Hired Help, and Jackpot once the World of Ruin teaches it
-- (switch $00CA).  Before that the fourth cell is empty, and the v0.63 World
-- of Balance audit found the cursor resting there, the side window reading
-- "0 MP Needed".  The list is kept to its rows as the thief's, Relm's and the
-- Rune Knight's are (Ot6ThiefClamp: at the open, and after each move through
-- Ot6ToolsCursorStore).
--
-- Played: Continue the terra-returned-v1 battery (World of Balance, SETZER
-- seated, Jackpot not learned), step off the Blackjack into a random battle
-- (H.newEncounterDraw),
-- and on SETZER's turn open Slot through the real menu (H.kitBattle; the
-- others Defend).  Nothing is written.  Asserted:
--   1. switch $00CA is clear and the table lists three rows;
--   2. Down, pressed one more time than there are rows, walks the cursor
--      down to the last row and no further (H.kitEntry), the side window's
--      price never 0 on a row with a price (the coins' gil rows read their
--      gil: Ot6NeedLine's mark);
--   3. B and Slot again: the table opens with the cursor on a listed row.
-- Screenshot setzercursor_last (the cursor on the last row after the Downs).
-- Red on main's ROM: build/attempts/wt/v064-wobfix/3-setzercursor/.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local SETZER, CMD_SLOT = 0x09, 0x0F
local MSTATE, ST_TOOLS, ST_CMD = 0x7BC2, 0x30, 0x05
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function seatOf(c)
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end
end
local function rows()
  local n = 0
  for i = 0, 7 do if H.readByte(0x4005 + i * 3) ~= 0xFF then n = n + 1 end end
  return n
end
local function inTable()
  return H.readByte(MSTATE) == ST_TOOLS and H.readByte(0x6168) == 4 and seatOf(SETZER) ~= nil
    and (H.readByte(0x62CA) & 3) == seatOf(SETZER)
end

-- a battle from the pool the party stands on (battle_slotsboot's draw, any formation with a body)
local draw = H.newEncounterDraw({ tag = "setzercursor", minBodies = 1, minHp = 1 })

local function openTable(tag)
  return H.kitBattle({ { who = SETZER, cmd = CMD_SLOT, boost = 0 } }, { idle = "defend", care = false,
    maxFrames = 20000, giveUp = inTable })
end

local n
local steps = {
  -- cold Continue (the checkpoint's $307ff0=3 preselects slot 3): battle_slotsboot's boot
  H.waitFrames(350),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  H.waitFrames(120),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(40) }),
  H.waitFrames(300),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(60) }),
  H.waitUntil(function() return H.worldMode() end, 3000, "cold Continue to the world", 10),
  H.waitUntil(function() return (emu.getState()["ppu.screenBrightness"] or 0) >= 15 end, 900, "fade-in", 10),
  H.waitFrames(60),
  H.call(function() H.assertEntryContract("terra-returned-v1") end),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() end, 3000, "world control", 5),
  H.call(function()
    H.assertEq(sw(0x00CA), 0, "1: switch $00CA clear: Jackpot not learned (the World of Balance)")
  end),
  -- disembark the grounded Blackjack (the Continue puts the party aboard), then a battle the pool deals
  (function()
    local ph2 = 0
    return H.driveUntil(function()
      return (H.readByte(0x11FA) & 3) == 0 and H.readByte(0x11F3) == 0 and H.worldHasControl() and H.worldAligned()
    end, 8000, {
      H.call(function()
        ph2 = ph2 + 1
        H.setPad((ph2 % 45) < 6 and { b = true } or {})
      end),
    }, "disembark the grounded Blackjack")
  end)(),
  H.release(),
  H.waitFrames(30),
  H.repeatN(1, draw.steps()),
  H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2),
  H.waitFrames(30),
  H.call(function() H.assertEq(seatOf(SETZER) ~= nil, true, "SETZER is seated") end),
  openTable("open"),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(inTable(), true, "SETZER's table is open")
    n = rows()
    H.assertEq(n, 3, "1: the table lists Slot, Coin Toss and Hired Help")
    H.assertEq(H.kitEntry(seatOf(SETZER)) < n, true, "the table opens on a listed row")
  end),
}
for i = 1, 4 do
  steps[#steps + 1] = H.pressButtons({ "down" }, 2)
  steps[#steps + 1] = H.waitFrames(14)
  steps[#steps + 1] = H.call(function()
    local at = H.kitEntry(seatOf(SETZER))
    H.log(string.format("[setzercursor] Down %d: entry %d, cell $%02X, side window $%02X", i, at,
      H.readByte(0x4005 + at * 3), H.readByte(0x6178)))
    H.assertEq(at <= n - 1, true, string.format("2: Down %d: the cursor on a listed row (entry %d of %d)", i, at, n))
    H.assertEq(H.readByte(0x4005 + at * 3) ~= 0xFF, true, string.format("2: Down %d: the row under it is not empty", i))
    if at > 0 then
      H.assertEq(H.readByte(0x6178) ~= 0, true, string.format("2: Down %d: the side window names a price", i))
    end
  end)
end
steps[#steps + 1] = H.call(function()
  H.assertEq(H.kitEntry(seatOf(SETZER)), n - 1, "2: four Downs leave the cursor on the last row")
  H.screenshot("setzercursor_last")
end)
steps[#steps + 1] = H.pressButtons({ "b" }, 2)
steps[#steps + 1] = H.waitFrames(30)
steps[#steps + 1] = H.driveUntil(function() return inTable() or not H.battleActive() end, 3000, {
  H.call(function() H.setPad(H.readByte(MSTATE) == ST_CMD and { a = true } or {}) end),
  H.waitFrames(2),
  H.call(function() H.setPad({}) end),
  H.waitFrames(10),
}, "Slot reopened")
steps[#steps + 1] = H.waitFrames(20)
steps[#steps + 1] = H.call(function()
  local at = H.kitEntry(seatOf(SETZER))
  H.assertEq(at <= n - 1, true, string.format("3: reopened, the cursor on a listed row (entry %d)", at))
  H.log("[setzercursor] PASS: the cursor stays on the table's rows")
end)
H.run({ maxFrames = 200000 }, steps)
