-- @suite savestate=gau_joined slow
-- battle_ragelist.lua -- GAU's battle Rage list says what a rage costs.
--
-- The v0.63 World of Balance audit: the two-column Rage window showed no
-- price, and under 8 MP every name went grey with nothing to say why.  The
-- list now opens in Lore's window, as Dance's does (ot6_dense.asm
-- Ot6RageRowBuild and its neighbours): one rage a row, Lore's cursor, and the
-- side window with GAU's MP and "8 MP Needed", the flat price a Rage start
-- pays (Ot6RageCost, which is Ot6DanceCost's literal: read from the ROM).
--
-- Boots gau_joined (SABIN, CYAN and GAU on the Veldt), walks into a Veldt
-- battle and opens GAU's Rage through the real menu (H.kitBattle, the others
-- Defend).  Asserted, from video memory and the list's cells:
--   1. the side window's price line reads the price, and the line under it
--      "Needed" (map words $6AF7, $6B37: M.kitSideNeed's reading);
--   2. the list's text lines (M.KIT_LINES) hold one name each, from column
--      3, and nothing from column 17 on (no second column);
--   3. Down walks every listed rage one row at a time (H.rageEntry, scroll +
--      row), the price line the same on each, and stops at the last;
--   4. B closes the list; GAU's MP held under the price (DECLARED: $3C08, the
--      battle's current MP, a mechanism expedient for the grey), the list
--      reopened greys its names and the side window still names the price.
-- Screenshots ragelist_open, ragelist_short.
-- Red on main's ROM (the two-column window, no side window):
-- build/attempts/wt/v064-wobfix/6-ragelist/.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/gau_joined.mss.lua"

local GAU, CMD_RAGE = 0x0B, 0x10
local MSTATE, ST_RAGE = 0x7BC2, 0x1E
local PRICE = H.readRomByte((H.sym("Ot6DanceCost") & 0x3FFFFF) + 1)   -- `lda #imm`
local vr = emu.memType.snesVideoRam

local function seatOf(c)
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end
end
local function n() return math.min(H.readByte(0x3A9A), 8) end
local function lineText(k)
  local t = {}
  for c = 0, 31 do t[c] = emu.read((H.KIT_LINES[k] + c) * 2, vr) end
  return t
end
local function letter(b) return b >= 0x80 and b <= 0xD7 end
local function label()
  local t = {}
  for i = 0, 6 do t[#t + 1] = emu.readWord((0x6B37 + i) * 2, vr) & 0xFF end
  return t
end
-- the list's look: the price, "Needed" (the side window's own tiles $16-$18, as the Magic window draws
-- it: a blank, then N e e d e d), one name a line
local NEEDED = { 0xFF, 0x16, 0x17, 0x17, 0x18, 0x17, 0x18 }
local function look(tag)
  H.assertEq(H.readByte(MSTATE), ST_RAGE, tag .. ": the Rage list is up")
  H.assertEq(H.kitSideNeed(), PRICE, string.format("%s: the side window's price line reads %d (the Rage price)", tag,
    PRICE))
  local l, hit = label(), true
  for j = 1, 7 do if l[j] ~= NEEDED[j] then hit = false end end
  H.assertEq(hit, true, tag .. ": the line under it reads \"Needed\"")
  local named = 0
  for k = 1, #H.KIT_LINES do
    local t, has = lineText(k), false
    for c = 3, 16 do if letter(t[c]) then has = true end end
    if has then named = named + 1 end
    for c = 17, 31 do
      H.assertEq(letter(t[c]), false, string.format("%s: text line %d, column %d: no second column", tag, k - 1, c))
    end
  end
  H.assertEq(named >= math.min(4, n()), true, string.format("%s: %d text lines hold a name, one a line (%d listed)",
    tag, named, n()))
end

local attrOpen, attrShort
local function nameAttr()                -- the first name's first letter's attribute, on any line
  for k = 1, #H.KIT_LINES do
    for c = 3, 16 do
      local w = emu.readWord((H.KIT_LINES[k] + c) * 2, vr)
      if letter(w & 0xFF) then return w >> 8 end
    end
  end
end

local function openRage(tag)
  return H.kitBattle({ { who = GAU, cmd = CMD_RAGE, boost = 0 } }, { idle = "defend", care = false, maxFrames = 20000,
    giveUp = function() return H.readByte(MSTATE) == ST_RAGE end })
end

local flip = false
H.run({ maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control on the Veldt"),
  H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.call(function()
      if H.battleLoadStarted() or not H.worldHasControl() then H.setPad({}); return end
      if not H.worldAligned() then return end
      flip = not flip
      H.setPad({ [flip and "left" or "right"] = true })
    end),
  }, "a Veldt encounter fires"),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 5),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(seatOf(GAU) ~= nil, true, "GAU is seated")
    H.assertEq(n() >= 2, true, string.format("GAU has at least two rages listed (%d)", n()))
    H.assertEq(H.readWord(0x3C08 + seatOf(GAU) * 2) >= PRICE, true, "GAU can pay a Rage as the battle opens")
  end),
  openRage("open"),
  H.waitFrames(30),
  H.call(function()
    look("open")
    attrOpen = nameAttr()
    H.screenshot("ragelist_open")
  end),
  (function()
    local steps = {}
    for i = 1, 8 do
      steps[#steps + 1] = H.pressButtons({ "down" }, 2)
      steps[#steps + 1] = H.waitFrames(16)
      steps[#steps + 1] = H.call(function()
        local at, want = H.rageEntry(seatOf(GAU)), math.min(i, n() - 1)
        H.assertEq(at, want, string.format("Down %d: on entry %d (one a row, %d listed)", i, want, n()))
        H.assertEq(H.kitSideNeed(), PRICE, string.format("Down %d: the side window still reads %d", i, PRICE))
        if i <= 3 or at == n() - 1 then look("down " .. i) end
      end)
    end
    return H.seqStep(steps)
  end)(),
  H.pressButtons({ "b" }, 2),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.readByte(MSTATE) ~= ST_RAGE, true, "B closed the Rage list")
    H.writeWord(0x3C08 + seatOf(GAU) * 2, PRICE - 3)     -- DECLARED: GAU's MP under the price, for the grey
  end),
  H.driveUntil(function() return H.readByte(MSTATE) == ST_RAGE or not H.battleActive() end, 3000, {
    H.call(function() H.setPad(H.readByte(MSTATE) == 0x05 and { a = true } or {}) end),
    H.waitFrames(2),
    H.call(function() H.setPad({}) end),
    H.waitFrames(10),
  }, "Rage reopened from the command window"),
  H.waitFrames(30),
  H.call(function()
    look("short")
    attrShort = nameAttr()
    H.assertEq(attrShort ~= attrOpen, true, string.format("short of %d MP the names grey (attribute $%02X, $%02X with "
      .. "the MP)", PRICE, attrShort, attrOpen))
    H.screenshot("ragelist_short")
    H.log(string.format("[ragelist] PASS: %d rages, one a row; the side window reads %d MP Needed, open and short",
      n(), PRICE))
  end),
})
