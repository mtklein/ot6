-- @suite savestate=wor_tomb_b1_hunt_b1 slow
-- battle_listwords.lua -- what SETZER's and CELES's lists say (#589).
--
-- SETZER's Coin Toss and Hired Help are paid in gil: level x 30 or x 50 for
-- each toss or hire, one and one more a pending Boost Point.  The list's side
-- window names that price ("930 GP"), the number the grey and the purse go
-- by; every other row's is "nn MP".  CELES's ultimate is named Break Blade in
-- her list, not "Break", the spell in her Magic list, and shows that it needs
-- three points as SETZER's Jackpot does: greyed under three, white at three.
--
-- From wor_tomb_b1_hunt_b1 (EDGAR, SABIN, CELES, SETZER) into a random
-- battle.  Read off the screen's maps: the side window's price line (seven
-- words at $6AF7) and the rows' letters and colour (BG3, M.KIT_LINES; $21
-- white, $25 grey).  The boost is raised with R and taken back with L.
--   RULE gil: each gil row's line at 0-3 points is its price in gil;
--   RULE wide: at level 99 a four-hire crew's 19,800 fits the line whole;
--   RULE mp: Slot's line reads 0 MP and Jackpot's 99 MP once its three points are
--     raised, what it is short of until then (3 BP: #592, battle_needs), and after a list
--     was closed on a gil row, CELES's list and the Magic list price in MP;
--   RULE purse: with one gil short a gil row is grey, and with the price in
--     the purse it is white;
--   RULE name: CELES's last row reads (sword)Break Blade;
--   RULE three: Jackpot and Break Blade are grey at 0-2 points, white at 3.
-- SYNTHETIC (declared writes): every member's BP held at 3 and MP at 500, the
-- monsters' HP at 9,999 and their turns stopped; SETZER's battle level for
-- RULE wide; the purse for RULE purse and, elsewhere, held full.
-- Mutants (configure.py): gilmp (the gil rows keep their MP price, 0) and
-- gilone (one toss's price whatever the boost) red at RULE gil, gilwide (the
-- fifth digit dropped) at RULE wide, breakname (the row reads "Break") at RULE
-- name.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local SETZER, CELES = 0x09, 0x06
local SLOTCMD, RUNIC, MAGIC = 0x0F, 0x0B, 0x02
local COIN, HIRE, JACKPOT, SLOT, BREAK = 0x59, 0x5A, 0x5B, 0x5C, 0xD9
local RATE = { [COIN] = 30, [HIRE] = 50 }
local FULL = 9999999
local vr = emu.memType.snesVideoRam

local purse = FULL
local function keep()
  H.writeWord(0x1860, purse % 0x10000); H.writeByte(0x1862, purse // 0x10000)
  for s = 0, 3 do H.writeByte(0x3E9C + s * 2, 3); H.writeWord(0x3C08 + s * 2, 500) end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn) for _ = 1, 4 do frame({ [btn] = true }) end idle(12) end
local function st() return H.readByte(MSTATE) end
local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function pend(s) return H.readByte(0x3E9D + s * 2) end

-- what was found wrong, by rule; every case is read before the first failure is raised
local bad, seen = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  local line = string.format("RULE %s: %s: \"%s\"", r, what, got)
  if got ~= want then
    line = line .. string.format(", not \"%s\"", want)
    bad[#bad + 1] = line
  end
  H.log("[listwords] " .. (got ~= want and "WRONG " or "") .. line)
end

local function open(slot, cmd, rest)
  local row
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == cmd then row = r end end
  H.assertEq(row ~= nil, true, string.format("slot %d has the command $%02X", slot, cmd))
  for _ = 1, 20000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= 0x01 then
      if (H.readByte(ACTOR) & 3) ~= slot then press(s == 0x05 and "x" or "b")
      elseif s == rest then idle(20); return
      elseif s == 0x05 then
        local cur = H.readByte(0x890F + slot) & 3
        press(cur == row and "a" or cur < row and "down" or "up")
      else press("b") end
    else frame({}) end
  end
  error("the list never came up", 0)
end
local function close() for _ = 1, 20 do if st() == 0x05 then return end press("b") end end

-- the side window's price line as a person reads it; a word it has no
-- business holding is spelled in hex
local function priceLine()
  local t = {}
  for i = 0, 6 do
    local w = emu.readWord((0x6AF7 + i) * 2, vr)
    if w == 0x00FF then t[#t + 1] = " "
    elseif w >= 0x0208 and w <= 0x0211 then t[#t + 1] = string.char(48 + w - 0x0208)
    else t[#t + 1] = ({ [0x0213] = "B", [0x0219] = "M", [0x021A] = "P", [0x021B] = "G" })[w] or string.format("<%04X>", w) end
  end
  return table.concat(t)
end
-- ... and the tiles those words name: the window font's copies of the menu font's letters
local function tileIs(tile, letter)
  local font = (H.sym("SmallFontGfx") & 0x3FFFFF) + letter * 16
  for k = 0, 15 do
    if emu.read((0x4000 + tile * 16) * 2 + k, vr) ~= H.readRomByte(font + k) then return false end
  end
  return true
end
local function entry(slot) return H.readByte(0x895F + slot) + H.readByte(0x8967 + slot) end
local function cursorTo(slot, id)
  for _ = 1, 20 do
    local e, at = entry(slot), nil
    for i = 0, 7 do if H.readByte(0x4005 + i * 3) == id then at = i end end
    H.assertEq(at ~= nil, true, string.format("the list has the row $%02X", id))
    if e == at then idle(4); return end
    press(e < at and "down" or "up")
  end
  error("the cursor never reached the row", 0)
end
local function boostTo(slot, n)
  for _ = 1, 8 do
    if pend(slot) == n then idle(8); return end
    press(pend(slot) < n and "r" or "l")
  end
  H.assertEq(pend(slot), n, "the boost is raised to " .. n)
end
-- the highlighted row on the screen: its text (columns 3-19) and its colour
local function rowShown(slot)
  local line = H.kitRows.shown()[H.readByte(0x8967 + slot) + 1]
  local s, attr = "", nil
  for c = 3, 19 do
    local w = emu.readWord((H.KIT_LINES[line + 1] + c) * 2, vr)
    local b = w & 0xFF
    if b >= 0x80 and b <= 0x99 then s = s .. string.char(65 + b - 0x80)
    elseif b >= 0x9A and b <= 0xB3 then s = s .. string.char(97 + b - 0x9A)
    elseif b == 0xD9 then s = s .. "(sword)"
    elseif b == 0xFF or b == 0xEE then s = s .. " "
    else s = s .. string.format("<%02X>", b) end
    if b ~= 0xFF and b ~= 0xEE then
      if attr == nil then attr = w >> 8 elseif attr ~= w >> 8 then attr = -1 end
    end
  end
  s = s:gsub(" +$", "")
  return s, ({ [0x21] = "white", [0x25] = "grey" })[attr] or string.format("attribute %s", tostring(attr))
end
local function gilText(v) return string.format(v > 9999 and "%5dGP" or "%4d GP", v) end

local function walk()
  local sz, ce = seatOf(SETZER), seatOf(CELES)
  H.assertEq(sz ~= nil and ce ~= nil, true, "SETZER and CELES are seated (gen_wor_tomb_b1_hunt's party)")
  local lv = H.readByte(0x3B18 + sz * 2)
  open(sz, SLOTCMD, 0x30)
  cursorTo(sz, SLOT)
  rule("mp", priceLine(), "  0 MP ", "Slot's price")
  H.assertEq(tileIs(0x08, 0xB4) and tileIs(0x19, 0x8C) and tileIs(0x1A, 0x8F), true,
    "control: the window font's 0, M and P")
  for _, id in ipairs({ COIN, HIRE }) do
    cursorTo(sz, id)
    local name, tag = id == COIN and "Coin Toss" or "Hired Help", id == COIN and "coin" or "hire"
    for b = 0, 3 do
      boostTo(sz, b)
      rule("gil", priceLine(), gilText(lv * RATE[id] * (1 + b)), string.format("%s at level %d and %d point(s)", name,
        lv, b))
      H.screenshot(string.format("listwords_%s_%d", tag, b))
    end
    -- the purse a gil short of the price at the boost pending, and holding it
    for _, b in ipairs({ 2, 0 }) do
      boostTo(sz, b)
      for _, short in ipairs({ 1, 0 }) do
        purse = lv * RATE[id] * (1 + b) - short
        idle(4)
        press(b == 0 and "r" or "l"); press(b == 0 and "l" or "r")     -- a boost draws the rows anew
        local _, colour = rowShown(sz)
        rule("purse", colour, short == 1 and "grey" or "white", string.format("%s at %d point(s) with %d gil", name, b,
          purse))
        if short == 1 and b == 2 then H.screenshot("listwords_poor_" .. tag) end
      end
      purse = FULL
    end
    boostTo(sz, 0)
  end
  rule("gil", tostring(tileIs(0x1B, 0x86)), "true", "the window font's tile $1B is the G")
  cursorTo(sz, JACKPOT)
  for b = 0, 3 do
    boostTo(sz, b)
    local _, colour = rowShown(sz)
    rule("three", colour, b == 3 and "white" or "grey", string.format("Jackpot at %d point(s)", b))
    rule("mp", priceLine(), b == 3 and " 99 MP " or "  3 BP ", string.format("Jackpot's price at %d point(s)", b))
  end
  boostTo(sz, 0)
  -- five digits: a level 99 SETZER
  H.writeByte(0x3B18 + sz * 2, 99)
  cursorTo(sz, HIRE)
  for b = 1, 3 do
    boostTo(sz, b)
    rule("wide", priceLine(), gilText(99 * 50 * (1 + b)), string.format("Hired Help at level 99 and %d point(s)", b))
  end
  H.screenshot("listwords_wide")
  H.writeByte(0x3B18 + sz * 2, lv)
  boostTo(sz, 0)
  -- closed on a gil row; the next lists price in MP
  close()
  open(ce, RUNIC, 0x30)
  cursorTo(ce, BREAK)
  for b = 0, 3 do
    boostTo(ce, b)
    local text, colour = rowShown(ce)
    rule("name", text, "(sword)Break Blade", string.format("CELES's last row at %d point(s)", b))
    rule("three", colour, b == 3 and "white" or "grey", string.format("Break Blade at %d point(s)", b))
    rule("mp", priceLine(), b == 3 and " 99 MP " or "  3 BP ", string.format("Break Blade's price at %d point(s)", b))
    H.screenshot("listwords_break_" .. b)
  end
  boostTo(ce, 0)
  close()
  open(sz, SLOTCMD, 0x30)
  cursorTo(sz, COIN)
  close()
  open(ce, MAGIC, 0x0E)
  rule("mp", priceLine():sub(4), " MP ", "the Magic list after a gil row")
  -- the price bytes every Magic and Lore cell can hand the side window, the empty ones too, against the gil marks
  local top, empty = 0, 0
  for s = 0, 3 do
    for c = 0, 78 do
      local at = 0x208E + s * 0x13C + c * 4
      top = math.max(top, H.readByte(at + 3))
      if H.readByte(at) == 0xFF then empty = math.max(empty, H.readByte(at + 3)) end
    end
  end
  H.log(string.format("[listwords] the highest price byte in the Magic and Lore lists $%02X, in an empty cell $%02X", top, empty))
  H.assertEq(top < 0xFE, true, "no Magic or Lore cell's price byte is a gil row's mark ($FE, $FF)")
  H.screenshot("listwords_magic")
  close()
end

local co
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("tomb", 0),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 100000, {
    H.call(function()
      co = co or coroutine.create(walk)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "the lists read"),
  H.release(),
  H.call(function()
    H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("every line as it should read (%d wrong)", #bad))
    for r, n in pairs({ gil = 9, wide = 3, mp = 10, purse = 8, name = 4, three = 8 }) do
      H.assertEq(seen[r], n, "control: the cases read for RULE " .. r)
    end
  end),
})
