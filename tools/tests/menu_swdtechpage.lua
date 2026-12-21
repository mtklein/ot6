-- @suite savestate=cyan_defence
-- menu_swdtechpage.lua -- Cyan's page under Skills > SwdTech (#592): what it
-- shows, read from video memory.  (menu_bushidoloadout: what L, R and Y store.)
--
-- The page has a title, a row for each of the three techs the battle list will
-- have, with the Boost Points it takes, its name, its icon and its MP; the techs
-- he has learned; who picked the three; and in the help window what the tech
-- under the cursor does and the button that changes it.
--
--   RULE title:  the title box reads the command's name, and no letter of it is left
--                on the Skills list after B (the help window's own cells there, on the
--                next page opened: menu_pagehelp);
--   RULE words:  "1 BP", "2 BP" and "3 BP", "Learned", and "Automatic" until the
--                first L or R, "Your choice" from then until Y, with nothing left
--                of the longer word;
--   RULE slot:   each slot's tech (Ot6LoadoutAutoTech's three: c = the highest
--                learned, b = max(0, c - 2), row s shows min(c, b + s - 1); with
--                Cleave learned and his max MP at its price, Cleave on row 3 and
--                b = max(0, c - 1) for the other two (Ot6CleaveReady); or
--                $1e1d's when the set is his own), all of its field: the name's
--                letters, its element's icon or else its weapon type's right
--                after them, blanks to the price, "nn MP" from Ot6AbilityCostTbl
--                with no leading zero;
--   RULE pool:   every tech learned, in two columns of four, and no other;
--   RULE help:   the help window's line is the table's for the tech under the
--                cursor (tools/kit_pages.py, LOAD), with the second line that goes
--                with who picked the set, at each slot, after R, L and Y; no button
--                for a Cyan who knows one tech;
--   RULE once:   R and L give the row the next tech no other row shows, or, every one
--                shown, swap the next with the row showing it (H.pickNext; Cleave only
--                in the 3 BP row);
--   RULE drawn:  the same line shows the same pixels whether the cursor came to
--                it or L and R changed it under a still cursor;
--   RULE rows:   nothing on an even tilemap row, which this window shows four
--                scanlines of, below row 15 or in the border's columns, and the
--                two columns under the cursor empty.
--
-- Fixture: cyan_defence, a real Cyan, alone at Doma, with the two or three techs his
-- level gives him (with two, 3 BP shows the second again).  Declared writes: the
-- last phases have all eight learned ($1cf7 = $ff; tech 8 is level 68), and one, for the full
-- pool and the longest name beside a two-digit price; one of them has his max MP at 99, the
-- price at which Cleave takes the 3 BP row.
-- Mutants (configure.py): swdwords at RULE words, swdhelp at RULE help, swdicon
-- at RULE slot, swddrawn at RULE drawn, pickswd (a tech in two rows) at RULE once, swdone (the button for one tech too) at RULE help.
local H = dofile("tools/tests/lib/ot6.lua")

local ZMENUSTATE, ZCURSOR, ZCHARID = 0x26, 0x4b, 0x69
local LEARNED, LOADOUT = 0x1cf7, 0x1e1d
local CYAN, BUSHIDO = 0x02, 0x07
local ST_MAIN, ST_CHAR, ST_SKILLS, ST_PAGE = 0x05, 0x06, 0x0a, 0x7b
local VR = emu.memType.snesVideoRam
local BG1A, BG3B = 0x0000, 0x4400
local NAMES, COSTS = H.sym("BushidoName") & 0x3FFFFF, H.sym("Ot6AbilityCostTbl") & 0x3FFFFF
local CMDS, CURSORS = H.sym("BattleCmdName") & 0x3FFFFF, H.sym("Ot6LoadoutCursorPos") & 0x3FFFFF
local PTRS, STRS = H.sym("Ot6LoadPageDescPtrs") & 0x3FFFFF, H.sym("Ot6LoadPageDescStr") & 0x3FFFFF

local function st() return H.menuRunning() and H.readByte(ZMENUSTATE) or -1 end
local function word() return H.readByte(LOADOUT) | H.readByte(LOADOUT + 1) << 8 end
local function vcell(base, x, y) return emu.readWord((base + y * 32 + x) * 2, VR) & 0xFF end
-- a cell as a character: a space for a blank, <xx> for an icon
local function ch(b)
  if b == 0xFF or b == 0x00 then return " " end
  if b >= 0x80 and b <= 0x99 then return string.char(65 + b - 0x80) end
  if b >= 0x9A and b <= 0xB3 then return string.char(97 + b - 0x9A) end
  if b >= 0xB4 and b <= 0xBD then return string.char(48 + b - 0xB4) end
  return string.format("<%02X>", b)
end
local function run(base, x0, x1, y)
  local s = ""
  for x = x0, x1 do s = s .. ch(vcell(base, x, y)) end
  return s
end

local seen, bad = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  if got == want then return end
  bad[#bad + 1] = string.format("RULE %s: %s reads \"%s\", not \"%s\"", r, what, got, want)
  H.log("[swdpage] WRONG " .. bad[#bad])
end

local function cost(tech)
  for k = 0, 400, 2 do
    local id = H.readRomByte(COSTS + k)
    if id == 0xFF then break end
    if id == 0x55 + tech then return H.readRomByte(COSTS + k + 1) end
  end
  error("no price for tech " .. tech, 0)
end
-- a tech's name with its icon, in a field of w cells
local function named(tech, w)
  local t = {}
  for i = 0, 11 do t[i + 1] = H.readRomByte(NAMES + tech * 12 + i) end
  while t[#t] == 0xFF do t[#t] = nil end
  t[#t + 1] = H.elem.glyphs(H.elem.attack(0x55 + tech), "icon")[1] or H.elem.typeGlyph(0x55 + tech)
  local s = ""
  for i = 1, w do s = s .. ch(t[i] or 0xFF) end
  return s
end
local function learned()
  local t = {}
  for k = 0, 7 do if H.readByte(LEARNED) >> k & 1 == 1 then t[#t + 1] = k end end
  return t
end
-- CYAN's max MP as the status screen shows it: his record's word, base | boost tier
local function maxMP()
  local w = H.readWord(0x1600 + 2 * 37 + 0x0F)
  local b = w & 0x3FFF
  return b + ({ [0] = 0, b >> 2, b >> 1, b >> 3 })[w >> 14]
end
-- Cleave on the 3 BP row: learned, and his max MP reaches its price (Ot6CleaveReady)
local function cleaveReady()
  return H.readByte(LEARNED) & 0x80 ~= 0 and maxMP() >= H.abilityCost(0x5C)
end
local function slots()
  local w = word()
  if w ~= 0 then return { w >> 3 & 7, w >> 6 & 7, w >> 9 & 7 } end
  local n = 0
  for k = 0, 6 do n = n + (H.readByte(LEARNED) >> k & 1) end
  local c = math.max(0, n - 1)                              -- the run's ceiling, Cleave apart
  if cleaveReady() then
    local b = math.max(0, c - 1)
    return { math.min(c, b), math.min(c, b + 1), 7 }
  end
  local b = math.max(0, c - 2)
  return { math.min(c, b), math.min(c, b + 1), math.min(c, b + 2) }
end

local function page(tag)
  H.assertEq(st(), ST_PAGE, tag .. ": on the page")
  local own, set, pool = word() ~= 0, slots(), learned()
  local name = ""
  for i = 0, 6 do name = name .. ch(H.readRomByte(CMDS + BUSHIDO * 7 + i)) end
  H.assertEq(name, "SwdTech", "control: the command's name")
  rule("title", run(BG3B, 23, 29, 5), name, tag .. ": the title box")
  for i = 1, 3 do
    local y = 2 * i - 1
    rule("words", run(BG1A, 3, 7, y), i .. " BP ", string.format("%s: slot %d's label", tag, i))
    rule("slot", run(BG1A, 8, 26, y), named(set[i], 14) .. string.format("%2d MP", cost(set[i])),
      string.format("%s: slot %d", tag, i))
  end
  rule("words", run(BG1A, 3, 16, 7), "Learned       ", tag .. ": the pool's caption")
  rule("words", run(BG1A, 17, 29, 7), own and "Your choice  " or "Automatic    ", tag .. ": who picked the set")
  for n = 0, 7 do
    local x0, x1 = n < 4 and 3 or 17, n < 4 and 16 or 29
    rule("pool", run(BG1A, x0, x1, 9 + n % 4 * 2), pool[n + 1] and named(pool[n + 1], x1 - x0 + 1)
      or string.rep(" ", x1 - x0 + 1), string.format("%s: pool cell %d", tag, n))
  end
  for y = 0, 27 do
    if y % 2 == 0 or y > 15 then
      rule("rows", run(BG1A, 0, 31, y), string.rep(" ", 32), string.format("%s: row %d", tag, y))
    end
  end
  for y = 1, 15, 2 do
    rule("rows", run(BG1A, 30, 31, y), "  ", string.format("%s: row %d's border columns", tag, y))
    rule("rows", run(BG1A, 0, 2, y), "   ", string.format("%s: row %d's cursor columns", tag, y))
  end
  for n = 0, 2 do                                          -- a 16-wide sprite at x stands on columns x/8 and x/8 + 1
    H.assertEq(H.readRomByte(CURSORS + n * 2) // 8, 1, "the cursor stands on columns 1 and 2")
    H.assertEq(H.readRomByte(CURSORS + n * 2 + 1), 116 + 12 * n, "the cursor points at slot " .. n + 1)
  end
end

-- the help window's text ($7e9ec9) against the table's line
local function help(tag)
  local cur, own = H.readByte(0x4E), word() ~= 0
  local idx = slots()[cur + 1] + (own and 36 or 0)
  if not own and #learned() == 1 then idx = 35 end         -- Dispatch alone: no other tech to offer
  local off = H.readRomByte(PTRS + idx * 2) | H.readRomByte(PTRS + idx * 2 + 1) << 8
  local want, got, k, b = {}, {}, 0, nil
  repeat
    b = H.readRomByte(STRS + off + k)
    want[#want + 1], got[#got + 1] = string.format("%02X", b), string.format("%02X", H.readByte(0x9EC9 + k))
    k = k + 1
  until b == 0 or k > 120
  H.assertEq(k > 15 and b == 0, true, "control: line " .. idx .. " is in the table")
  rule("help", table.concat(got, " "), table.concat(want, " "), string.format("%s: the help window at slot %d (line %d)",
    tag, cur + 1, idx))
  return idx
end

-- the help window's pixels, as a hash
local function pixels()
  local size, scr = emu.getScreenSize(), emu.getScreenBuffer()
  local k, h, ink, n = size.width // 256, 5381, {}, 0
  for y = 12, 60 do
    for x = 12, 160 do
      local c = scr[y * k * size.width + x * k + 1] & 0xFFFFFF
      h = (h * 33 + c) & 0xFFFFFFFF
      if not ink[c] then ink[c], n = true, n + 1 end
    end
  end
  H.assertEq(n > 3, true, "control: the window is drawn (" .. n .. " colours)")
  return string.format("%08X", h)
end

local function frame(p) coroutine.yield(p or {}) end
local function idle(n) for _ = 1, n do frame() end end
local function press(b, n) for _ = 1, 3 do frame({ [b] = true }) end idle(n or 20) end
local shown = {}
local function look(tag, shot)
  idle(168)                                                -- the help window types its line
  H.requestRender()
  idle(1)
  local px = pixels()
  page(tag)
  local idx = help(tag)
  if shown[idx] then rule("drawn", px, shown[idx], string.format("%s: the pixels of line %d", tag, idx)) end
  shown[idx] = shown[idx] or px
  H.progress(tag)
  if shot then H.screenshot(shot) idle(2) end
end
local function to(want, btn, what)
  for _ = 1, 60 do
    if want() then return end
    press(btn, 12)
  end
  error("not reached: " .. what, 0)
end

-- R or L: the row's next tech, as H.pickNext says (Cleave only in the 3 BP row)
local function pick(b)
  local own, set, cur = word() ~= 0, slots(), H.readByte(0x4E) + 1
  local function ok(t, r) if t == nil then return false end
    return H.readByte(LEARNED) >> t & 1 == 1 and (t ~= 7 or (r or cur) == 3) end
  local stored = own and (word() >> (3 * cur) & 7) or set[cur]
  local want = H.pickNext(set, cur, b == "r" and 1 or 7, 8, ok, stored)
  press(b)
  local got = slots()
  for i = 1, 3 do
    rule("once", tostring(got[i]), tostring(want[i]), string.format("%s on row %d: row %d", b, cur, i))
  end
end

local function walk()
  H.assertEq(#learned() >= 2 and H.readByte(LEARNED) == (1 << #learned()) - 1, true,
    "his techs, at least two, from the first on")
  H.assertEq(word(), 0, "the set is automatic as saved")
  to(function() return st() == ST_MAIN end, "x", "the menu")
  idle(30)
  local at
  for s = 0, 3 do if H.readByte(ZCHARID + s) == CYAN then at = s end end
  H.assertEq(at ~= nil, true, "CYAN is in the party")
  to(function() return H.readByte(ZCURSOR) == 1 end, "down", "Skills")
  press("a", 40)
  H.assertEq(st(), ST_CHAR, "character select")
  to(function() return H.readByte(ZCURSOR) == at end, "down", "CYAN")
  press("a", 50)
  H.assertEq(st(), ST_SKILLS, "the Skills list")
  to(function() return H.readByte(ZCURSOR) == 2 end, "down", "SwdTech")
  press("a", 30)
  look("as saved", "swdtech_page_player_path")
  press("down") look("the second slot")
  press("down") look("the third slot", "swdtech_page_cursor_bottom")
  press("up") press("up")
  pick("r")
  H.assertEq(word() ~= 0, true, "R made the set his own")
  look("after R", "swdtech_page_manual")
  press("down") look("his own, the second slot")
  press("up") look("his own, back on the first")           -- the line R drew, by the cursor
  pick("l") look("after L")
  press("down") press("up") look("after L, by the cursor")
  press("y")
  H.assertEq(word(), 0, "Y made the set automatic")
  look("after Y", "swdtech_page_reverted")
  press("b", 60)
  H.assertEq(st(), ST_SKILLS, "B: the Skills list")
  rule("title", run(BG3B, 23, 29, 5):gsub("<%x%x>", " "), "       ", "the title box's letters after B")
  H.writeByte(LEARNED, 0xFF)                               -- DECLARED: all eight learned
  press("a", 30)
  H.assertEq(maxMP() < H.abilityCost(0x5C), true, string.format("control: his max MP here (%d) is short of "
    .. "Cleave's %d, so the 3 BP row is no Cleave", maxMP(), H.abilityCost(0x5C)))
  look("all eight", "swdtech_page_full_pool")
  press("b", 60)
  local mp = H.readWord(0x1600 + 2 * 37 + 0x0F)
  H.writeWord(0x1600 + 2 * 37 + 0x0F, (mp & 0xC000) | 99)  -- DECLARED: his max MP at Cleave's price
  H.assertEq(cleaveReady(), true, "control: max MP 99 (or more, with his tier) puts Cleave in reach")
  press("a", 30)
  look("all eight, max MP 99", "swdtech_page_full_cleave")
  press("b", 60)
  H.writeWord(0x1600 + 2 * 37 + 0x0F, mp)                  -- (put back)
  H.writeByte(LEARNED, 0x01)                               -- DECLARED: one tech
  press("a", 30)
  look("Dispatch alone", "swdtech_page_one")
  press("b", 60)
  H.writeByte(LEARNED, 0xFF)
  press("a", 30)
  for i = 1, 8 do pick("r") look("all eight, R " .. i, i == 1 and "swdtech_page_full_own" or nil) end
end

local co
H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState("build/states/cyan_defence.mss.lua"),
  H.waitFrames(10),
  H.waitUntil(function() return H.hasControl() end, 400, "field control", 5),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 36000, {
    H.call(function()
      co = co or coroutine.create(walk)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "the page read"),
  H.release(),
  H.call(function()
    H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("the page as it should read (%d wrong)", #bad))
    H.assertEq((seen.once or 0) >= 30, true, "control: R and L read")
    H.log(string.format("[swdpage] read: title %d, words %d, slot %d, pool %d, help %d, drawn %d, rows %d", seen.title,
      seen.words, seen.slot, seen.pool, seen.help, seen.drawn, seen.rows))
    H.assertEq(seen.drawn >= 4, true, "control: lines seen again")
  end),
})
