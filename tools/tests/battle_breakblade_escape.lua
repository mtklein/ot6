-- @suite savestate=nerapa_entry slow
-- battle_breakblade_escape.lua -- Break Blade is learned in the Floating
-- Continent's statue scene whether or not CELES was in the party there.
--
-- Switch $0266 is Break Blade's grant (ot6_rune.asm, Ot6BreakLearned).  The
-- scene (event_main.asm _cadd1e) sets it at its start only when she was in
-- the party, and reads it to stage her entrance; OT6 sets it again where the
-- two branches join (_cadda2), so a party that left her on the airship, as
-- the line's does (gen_fc_escape: TERRA, LOCKE, EDGAR and SHADOW climb the
-- Continent), has the row from the scene on, in the escape's fights.
--
-- Boots nerapa_entry (gen_fc_escape: the doorstep under the escape clock,
-- after the scene; CELES seated), talks to Nerapa (battle 81, the talk
-- battle_nerapa makes) and, on CELES's first turn, opens RuneKnt through
-- the real menu (H.kitBattle's peek: A on the command, the cells read, B).
-- Nothing is written.  Asserted (2 and 3 after the list is read):
--   1. switch $00A4 is clear (the World of Ruin's grant is not what holds);
--   2. switch $0266 is set;
--   3. the list's last row is Break Blade ($D9) at 99 MP.
-- Screenshot breakblade_escape (the list).  Red on a ROM whose scene sets
-- $0266 on one branch only: build/attempts/wt/v064-wobfix/.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/nerapa_entry.mss.lua"

local CELES, RUNIC = 0x06, 0x0B
local ROW_BREAK, BREAK_MP = 0xD9, 99
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function seated(c)
  local pb = H.readByte(0x1850 + c)
  return (pb & 7) ~= 0 and (pb & 7) == (H.readByte(0x1A6D) & 7)
end

local got = nil
local function onList()
  if got ~= nil then return end
  got = {}
  for i = 0, 7 do
    local id = H.readByte(0x4005 + i * 3)
    if id ~= 0xFF then got[#got + 1] = { id, H.readByte(0x4006 + i * 3) } end
  end
  local s = {}
  for _, r in ipairs(got) do s[#s + 1] = string.format("$%02X:%d", r[1], r[2]) end
  H.log(string.format("[bbe] f%d CELES's list: %s (mode %d)", H.frame, table.concat(s, " "), H.readByte(0x6168)))
  H.screenshot("breakblade_escape")
end

H.run({ maxFrames = 60000 }, {
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(function() return H.hasControl() end, 3000, "field control on Nerapa's doorstep"),
  H.call(function()
    H.assertEq(seated(CELES), true, "CELES is seated (the statue scene adds her: gen_fc_escape)")
    H.log(string.format("[bbe] switches: $0266 %d, $00A4 %d, $01CC %d", sw(0x0266), sw(0x00A4), sw(0x01CC)))
    H.assertEq(sw(0x00A4), 0, "1: $00A4 clear: still the World of Balance")
  end),
  (function()
    -- gen_fc_escape's talk: face right, release, tap A while standing still
    local t = 0
    return H.driveUntil(function()
      t = t + 1
      return H.battleActive() or H.battleLoadStarted()
    end, 4000, {
      H.call(function()
        local c = t % 48
        if c < 4 then H.setPad({ right = true })
        elseif c >= 24 and c < 28 then H.setPad({ a = true })
        else H.setPad({}) end
      end),
    }, "Nerapa engaged")
  end)(),
  H.call(function() H.setPad({}) end),
  H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2),
  H.waitFrames(30),
  H.kitBattle({ { who = CELES, cmd = RUNIC, peek = true } }, { untilPlanDone = true, idle = "defend",
    maxFrames = 20000, onList = onList, planDone = function() return got ~= nil end }),
  H.call(function()
    H.assertEq(got ~= nil, true, "CELES opened her list")
    local last = got[#got]
    H.assertEq(last[1], ROW_BREAK, "3: the list's last row is Break Blade ($D9)")
    H.assertEq(last[2], BREAK_MP, "3: Break Blade's price is 99")
    H.assertEq(sw(0x0266), 1, "2: $0266 set: the statue scene granted Break Blade")
    H.log("[bbe] PASS: Break Blade is on CELES's list in the escape")
  end),
})
