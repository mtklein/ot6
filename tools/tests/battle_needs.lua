-- @suite slow
-- battle_needs.lua -- what a grey row of a kit list is short of (#592): the side
-- window names the Boost Points when they are what is missing ("1 BP Needed").
--
-- The rows with a price in points: SwdTech's three (1, 2 and 3 of the bank), Bestow (1
-- of it), and the five ultimates, which take three raised with R: Bum Rush, Master's
-- Mark, Jackpot, Masterpiece, Break Blade.  Every other row costs MP alone.
--
-- Read from the window's map and its tiles, and the row's colour from the list's, with
-- the cursor on each of those rows:
--   RULE points: at each bank (SwdTech, Bestow) or boost raised (the ultimates) short
--                of it, with MP enough, the row is grey and the line is "  n BP ", n the
--                whole price; with the points, it is white and the line is its MP;
--   RULE mp:     short of the points and of the MP, the line is the MP: points come
--                back by themselves; a row short of the MP alone, and a row that takes
--                no points, is its MP at any bank; Break Blade under Mute is its MP;
--   RULE gift:   LOCKE and GOGO with Makeup's free point and an empty bank: Bestow is grey
--                and short of 1 BP (the free point is not handed on); with one of their
--                own it is white; the first SwdTech is white either way;
--   RULE moves:  it follows the cursor, R and L: the line is the row's, whole, six
--                frames after the cursor or the boost moved, and never part of two;
--   RULE font:   the B the line is made of is the menu font's;
--   RULE buzz:   A on a row grey for its points answers as FF6's own list does on a
--                spell there is no MP for: the same sound and no other, the list still
--                open, nothing chosen, no point or MP taken.
-- SYNTHETIC (declared writes, state_write_waivers.txt): one character of the Tomb's
-- party is given each kit's command in turn, the techs and Blitzes are learned and the
-- switches that teach the last rows set; the bank, MP and statuses are the cases'.
-- Mutants (configure.py): needpoints (the points never named) red at RULE points,
-- needgift (the free point counted for Bestow) at RULE gift, needmp (the points named first) at RULE mp, needfont (H in B's place) at RULE font,
-- needsound (the "chosen" sound after the buzz) at RULE buzz.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local CELES, SETZER = 6, 9
local ST_CMD, ST_KIT, ST_MAGIC = 0x05, 0x30, 0x0E
local vr = emu.memType.snesVideoRam
-- the rows: the kit's command, the row's id, the points, whether of the bank, the MP
local KITS = {
  { "SwdTech", 0x07, { { 0x5A, 1, true, 28 }, { 0x5B, 2, true, 50 }, { 0x5C, 3, true, 99 } } },
  { "TresHnt", 0x05, { { 0x58, 1, true, 5 }, { 0xE4, 3, false, 99 }, { 0x56, 0, false, 4 } } },
  { "Blitz", 0x0A, { { 0x64, 3, false, 99 }, { 0x5E, 0, false, 10 } } },
  { "Slot", 0x0F, { { 0x5B, 3, false, 99 } }, SETZER },
  { "Painter", 0x0D, { { 0xEF, 3, false, 99 }, { 0xEA, 0, false, 10 } } },
  { "RuneKnt", 0x0B, { { 0xD9, 3, false, 99 } } },
}

local bank, mp, mute, cannot, me = 3, 500, false, false, nil
local function keep()
  for i = 1, cannot and 54 or 0 do                         -- each spell's "cannot" bit, which the MP check sets
    local at = 0x208E + me * 0x13C + i * 4 + 1
    H.writeByte(at, H.readByte(at) | 0x80)
  end
  H.writeWord(0x1860, 0x967F); H.writeByte(0x1862, 0x98)
  for s = 0, 3 do
    H.writeByte(0x3E9C + s * 2, s == me and bank or 3)
    H.writeWord(0x3C08 + s * 2, s == me and mp or 500)
    H.writeByte(0x3EE5 + s * 2, s == me and mute and 0x08 or 0)
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end

local bad, seen = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  if got == want then return end
  bad[r] = bad[r] or {}
  bad[r][#bad[r] + 1] = string.format("%s: \"%s\", not \"%s\"", what, got, want)
  if #bad[r] < 8 then H.log("[needs] WRONG RULE " .. r .. ": " .. bad[r][#bad[r]]) end
end

-- the side window's line as a person reads it
local LETTER = { [0x0213] = "B", [0x0219] = "M", [0x021A] = "P", [0x021B] = "G", [0x00FF] = " " }
local function line()
  local t = {}
  for i = 0, 6 do
    local w = emu.readWord((0x6AF7 + i) * 2, vr)
    t[#t + 1] = w >= 0x0208 and w <= 0x0211 and string.char(48 + w - 0x0208) or LETTER[w] or string.format("<%04X>", w)
  end
  return table.concat(t)
end
local watching, lines = false, {}
local function frame(pad)
  keep()
  coroutine.yield(pad or {})
  if watching then lines[line()] = true end
end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn, n) for _ = 1, 4 do frame({ [btn] = true }) end idle(n or 12) end
local function st() return H.readByte(MSTATE) end
local function pend() return H.readByte(0x3E9D + me * 2) end
local function entry() return H.readByte(0x895F + me) + H.readByte(0x8967 + me) end
local function open(cmd, rest)
  for _ = 1, 6000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= 0x01 then
      if H.readByte(ACTOR) & 3 ~= me then press(s == ST_CMD and "x" or "b")
      elseif s == rest then idle(20); return
      elseif s == ST_CMD then
        local row
        for r = 0, 3 do if H.readByte(0x202E + me * 12 + r * 3) == cmd then row = r end end
        local cur = H.readByte(0x890F + me) & 3
        press(cur == row and "a" or cur < row and "down" or "up")
      else press("b") end
    else frame({}) end
  end
  error(string.format("the list $%02X never came up (state $%02X)", cmd, st()), 0)
end
local function close() for _ = 1, 20 do if st() == ST_CMD then idle(20) return end press("b") end end
local function entryOf(r)
  for i = 0, 7 do if H.readByte(0x4005 + i * 3) == r[1] then return i end end
end
local function cursorTo(e)
  for _ = 1, 20 do
    if entry() == e then return end
    press(entry() < e and "down" or "up")
  end
  error("the cursor never reached entry " .. e, 0)
end
local function boostTo(n)
  for _ = 1, 10 do
    if pend() == n then return end
    press(pend() < n and "r" or "l")
  end
  error("the boost is not " .. n, 0)
end
-- the cursor's row: its colour, white or grey, off the list's map
local function colour()
  local L = H.kitRows.shown()
  local l = L[H.readByte(0x8967 + me) + 1]
  for c = 3, 12 do
    local w = emu.readWord((H.KIT_LINES[l + 1] + c) * 2, vr)
    local g = w & 0xFF
    if g >= 0x80 and g <= 0xB3 then return ({ [0x21] = "white", [0x25] = "grey" })[w >> 8] or string.format("$%02X", w >> 8) end
  end
  return "nothing"
end
-- the list drawn anew for a bank or MP just written: closed and opened
local function case(cmd, b, m)
  bank, mp = b, m
  idle(4)
  close()
  open(cmd, ST_KIT)
end
local function mpLine(v) return string.format("%3d MP ", v) end
local function bpLine(n) return string.format("  %d BP ", n) end

-- what A sends to the sound chip: each write to its ports from the press on
local sounds = {}
emu.addMemoryCallback(function(a, v) if sounds.on then sounds[#sounds + 1] = string.format("%X:%02X", a & 0xFFFF, v) end end,
  emu.callbackType.write, 0x2140, 0x2143)
local function buzz(tag)
  idle(30)
  local s0, b0, p0, e0 = st(), H.readByte(0x3E9C + me * 2), pend(), H.readByte(0x95)
  sounds = { on = true }
  press("a", 30)
  sounds.on = false
  local t = table.concat(sounds, " ")
  rule("buzz", string.format("%02X %d %d", st(), H.readByte(0x3E9C + me * 2), pend()), string.format("%02X %d %d", s0, b0, p0),
    tag .. ": the list's state, the bank and the boost after A")
  return t
end

local function walk()
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == CELES then me = s end end
  H.assertEq(me ~= nil, true, "CELES is seated (gen_wor_tomb_b1_hunt)")
  local row
  for r = 0, 3 do if H.readByte(0x202E + me * 12 + r * 3) == 0x0B then row = r end end
  H.assertEq(row ~= nil, true, "CELES has the Rune Knight's command")
  open(0x0B, ST_KIT)
  for _, f in ipairs({ { 0x13, 0x81 }, { 0x19, 0x8C }, { 0x1A, 0x8F } }) do     -- the line's B, M and P
    local font, same = (H.sym("SmallFontGfx") & 0x3FFFFF) + f[2] * 16, true
    for k = 0, 15 do same = same and emu.read((0x4000 + f[1] * 16) * 2 + k, vr) == H.readRomByte(font + k) end
    rule("font", tostring(same), "true", string.format("the window font's tile $%02X is the letter $%02X", f[1], f[2]))
  end
  close()
  -- FF6's own: a spell there is no MP for
  cannot = true; idle(8)
  open(0x02, ST_MAGIC)
  local own = buzz("a grey spell")
  H.log("[needs] A on a grey spell: " .. own)
  H.assertEq(#own > 0, true, "control: a sound was sent")
  cannot = false; close(); idle(30)
  for _, k in ipairs(KITS) do
    local cmd = k[2]
    local home = me
    if k[4] then for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == k[4] then me = s end end     -- SETZER's own
    else H.writeByte(0x202E + me * 12 + row * 3, cmd) end                                       -- DECLARED: this kit's command
    for _, r in ipairs(k[3]) do
      bank, mp = 3, 500
      idle(4); close(); open(cmd, ST_KIT)
      local e = entryOf(r)
      H.assertEq(e ~= nil, true, string.format("%s lists the row $%02X", k[1], r[1] or 0))
      local price = r[4]
      local tag = string.format("%s entry %d", k[1], e)
      cursorTo(e); idle(8)
      H.log(string.format("[needs] %s: id $%02X, %d MP, %d point(s)%s", tag, H.readByte(0x4005 + 3 * e), price, r[2],
        r[3] and " of the bank" or ""))
      for b = 0, r[2] > 0 and 3 or 0 do
        if r[3] then case(cmd, b, 500); cursorTo(e) else boostTo(b) end
        do
          idle(10)
          local want = b < r[2] and bpLine(r[2]) or mpLine(price)
          rule(r[2] > 0 and "points" or "mp", colour() .. " " .. line(), (b < r[2] and "grey " or "white ") .. want,
            string.format("%s at %d point(s)", tag, b))
          if b < r[2] and (b == 0 or not r[3]) then H.screenshot(string.format("needs_%s_%d_%d", k[1], e, b)) idle(2) end
          if b == 0 and r[2] > 0 then
            rule("buzz", buzz(tag), own, tag .. ": the sound A makes")
            H.assertEq(entry(), e, "control: the cursor is where it was")
          end
          H.progress(string.format("%s at %d", tag, b))
        end
      end
      if not r[3] then boostTo(0) end
      -- no MP either, and no MP alone
      if price > 0 then
        local m = math.max(0, price - 1)
        case(cmd, r[3] and 0 or 3, m); cursorTo(e); idle(10)
        rule("mp", colour() .. " " .. line(), "grey " .. string.format("%3d MP ", price), tag .. " short of points and MP")
        case(cmd, 3, m); cursorTo(e); idle(10)
        if r[3] then rule("mp", colour() .. " " .. line(), "grey " .. string.format("%3d MP ", price), tag .. " short of MP alone") end
        case(cmd, 3, 500); cursorTo(e)
      end
    end
    -- the cursor down the list and back, R and L, every frame's line: each a whole line of a row's
    bank, mp = cmd == 0x07 and 0 or 3, 500
    case(cmd, bank, 500); cursorTo(0); idle(10)
    local function settle(what)                            -- six frames from the press's last, the row's own line
      local e, id = entry(), H.readByte(0x4005 + 3 * entry())
      local n, of, price
      for _, r in ipairs(k[3]) do if entryOf(r) == e then n, of, price = r[2], r[3], r[4] end end
      if not n or n == 0 and pend() > 0 then return end
      local have = of and bank or pend()
      local want = have < n and bpLine(n) or mpLine(price)
      rule("moves", line(), want, string.format("%s, %s: entry %d ($%02X)", k[1], what, e, id))
    end
    lines, watching = {}, true
    for _, b in ipairs({ "down", "down", "down", "down", "down", "down", "down", "up", "up", "up", "up", "up", "up", "up" }) do
      for _ = 1, 4 do frame({ [b] = true }) end
      idle(6)
      settle(b)
      idle(6)
    end
    local last = entryOf(k[3][#k[3] > 1 and cmd ~= 0x07 and cmd ~= 0x0D and cmd ~= 0x0A and 2 or 1])
    if cmd ~= 0x07 then
      cursorTo(last)
      for _, b in ipairs({ "r", "r", "r", "l", "l", "l" }) do
        for _ = 1, 4 do frame({ [b] = true }) end
        idle(6)
        settle(b)
        idle(6)
      end
    end
    watching = false
    for l in pairs(lines) do
      rule("moves", tostring(l:match("^[ %d][ %d]%d MP $") ~= nil or l:match("^  [123] BP $") ~= nil
        or l:match("^[%d ]+%d ?GP$") ~= nil), "true", k[1] .. ": a frame's line \"" .. l .. "\" is one whole line")
    end
    close()
    H.progress(k[1] .. " read")
    me = home
  end
  -- Break Blade under Mute: grey for that, and its price stands
  mute = true; idle(10)
  case(0x0B, 3, 500)
  local e
  for i = 0, 7 do if H.readByte(0x4005 + i * 3) == 0xD9 then e = i end end
  cursorTo(e); idle(10)
  rule("mp", colour() .. " " .. line(), "grey  99 MP ", "Break Blade under Mute")
  mute = false
  close()
end

-- Makeup's free point (DECLARED: the gift and its raise, as Ot6GiftRaise leaves them).  It is a point and never a pip
-- (kit-relm.md): it pays a SwdTech, and Bestow does not hand it on, so with an empty bank Bestow is grey and short of 1
local function gifts(char, name)
  return function()
    me, bank, mp, mute, cannot = nil, 3, 500, false, false
    for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == char then me = s end end
    H.assertEq(me ~= nil, true, name .. " is seated")
    local gift = H.sym("OT6_GIFT") & 0xFFFF
    local own
    for r = 0, 3 do if H.readByte(0x202E + me * 12 + r * 3) == 0x05 then own = r end end
    for _, c in ipairs({ { 0x05, 0x58, 5 }, { 0x07, nil, nil } }) do
      for _ = 1, 3000 do if H.readByte(MENU) ~= 0 and st() == ST_CMD then break end frame() end
      H.writeByte(0x202E + me * 12 + (own or 1) * 3, c[1]); H.writeByte(0x202F + me * 12 + (own or 1) * 3, 0)
      for b = 0, 1 do
        bank = b
        close()
        for _ = 1, 400 do if H.readByte(ACTOR) & 3 == me and st() == ST_CMD then break end press(st() == ST_CMD and "x" or "b") end
        H.writeByte(gift, H.readByte(gift) | 1 << me); H.writeByte(0x3E9D + 2 * me, 1)
        open(c[1], ST_KIT)
        local e = 0
        for i = 0, 7 do if c[2] and H.readByte(0x4005 + i * 3) == c[2] then e = i end end
        cursorTo(e); idle(10)
        H.assertEq(H.readByte(gift) >> me & 1, 1, "control: the free point is held")
        local tag = string.format("%s, the free point and %d of the bank: %s", name, b, c[2] and "Bestow" or "the first SwdTech")
        if c[2] then
          rule("gift", colour() .. " " .. line(), b == 0 and "grey " .. bpLine(1) or "white " .. mpLine(5), tag)
          H.screenshot(string.format("needs_gift_%s_%d", name, b)) idle(2)
        else
          rule("gift", colour() .. " " .. line():sub(5, 6), "white MP", tag)
        end
        H.progress(tag)
      end
    end
    close()
  end
end
local function drive(body, what)
  local co
  return H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 60000, {
    H.call(function()
      co = co or coroutine.create(body)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, what)
end

local co
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.call(function()                                        -- DECLARED: the kits whole
    H.writeByte(0x1CF7, 0xFF); H.writeByte(0x1D28, 0xFF)
    for _, sw in ipairs({ 0x001E, 0x001A, 0x0079, 0x008D, 0x00A0, 0x02E8, 0x0240, 0x00BA }) do
      local at = 0x1E80 + (sw >> 3)
      H.writeByte(at, H.readByte(at) | 1 << (sw & 7))
    end
  end),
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
  H.call(function() me = nil end),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30), H.call(function() H.writeByte(0x1CF7, 0xFF) end),
  H.paceToEncounter("mountain", 0), drive(gifts(1, "LOCKE"), "LOCKE with the free point"), H.release(),
  H.loadState("build/states/wor_ebot_hunt.mss.lua"),
  H.waitFrames(30), H.call(function() H.writeByte(0x1CF7, 0xFF) end),
  H.paceToEncounter("ebot", 0), drive(gifts(12, "GOGO"), "GOGO with the free point"), H.release(),
  H.call(function()
    local t = {}
    for _, r in ipairs({ "font", "points", "mp", "gift", "moves", "buzz" }) do t[#t + 1] = r .. " " .. (seen[r] or 0) end
    H.log("[needs] read: " .. table.concat(t, ", "))
    for _, r in ipairs({ "font", "points", "mp", "gift", "moves", "buzz" }) do
      H.assertEq(bad[r] and bad[r][1] or "none", "none", string.format("RULE %s: (%d wrong)", r, bad[r] and #bad[r] or 0))
    end
    H.assertEq((seen.points or 0) >= 36 and (seen.buzz or 0) >= 18, true, "control: nine rows with a price in points")
  end),
})
