-- @suite slow
-- menu_pagehelp.lua -- every page under Skills looks the same whatever page was open
-- before it, its help window above all.
--
-- The window's two lines stand in the same map as the page titles, and the title's row
-- is the lower half of the second line.  Pages that left blanks there cut the next
-- page's second line ("Boost it like Fir" on Celes's page, the second time), the pages
-- that clear the map emptied it on every page after, and a title outlived its page
-- ("Blitzs" after Espers).  Ot6PageLeft lays the map out on the way back to the list.
--
-- One character, every row of the Skills list open.  First each page is opened from a
-- Skills list just entered; then the pages are opened in an order that puts each of the
-- ten after each other one and after itself, with B between.
--   RULE help:  each time, the window and the title box show the same pixels as the
--               first time;
--   RULE page:  and so does the rest of the screen (the Dance page's names took the
--               last colour used; and after the Rage or the Lore page, which had none,
--               no page had its portrait);
--   RULE white: the Dance page's names are white, as the other pages' are, also when
--               it is the first page a character without the RuneKnt row opens.
-- SYNTHETIC (declared writes): CELES's record and the switches are given every spell,
-- Blitz, SwdTech, Lore, Rage, Dance and kit row, and the ten rows' colours are written
-- white on the Skills list, which A reads (a real party needs GOGO for two kits' pages).
-- Mutants (configure.py): pagehelp (the map left as the page left it) at RULE help,
-- pageface (the SwdTech, Rage and Lore pages without their portrait, as Rage and Lore were) at RULE page, dancehue (no colour
-- set for the Dance page) at RULE white.
local H = dofile("tools/tests/lib/ot6.lua")
local SABIN, CELES = 5, 6
local COLOURS = 0x79
local ST_MAIN, ST_CHAR, ST_LIST = 0x05, 0x06, 0x0A
local PAGES = { [0] = "Espers", "Magic", "SwdTech", "Blitz", "Lore", "Rage", "Dance", "TresHnt", "Painter", "RuneKnt" }

local function st() return H.menuRunning() and H.readByte(0x26) or -1 end
local function cur() return H.readByte(0x4B) end
local function frame(p) coroutine.yield(p or {}) end
local function idle(n) for _ = 1, n do frame() end end
local function press(b, n) for _ = 1, 3 do frame({ [b] = true }) end idle(n or 10) end
local function to(ok, b, what)
  for _ = 1, 60 do
    if ok() then return end
    press(b)
  end
  error("not reached: " .. what, 0)
end

-- the help window and the title box, as a hash of their pixels, and the colours in the text's two lines
local function pixels()
  local size, scr = emu.getScreenSize(), emu.getScreenBuffer()
  local k, h, left, right = size.width // 256, 5381, 0, 0
  for y = 8, 56 do
    for x = 8, 247 do
      local c = scr[y * k * size.width + x * k + 1] & 0xFFFFFF
      h = (h * 33 + c) & 0xFFFFFFFF
      if c == 0xFFFFFF or c & 0xF0F0F0 == 0xF0F0F0 then
        if y >= 32 and y < 46 and x < 170 and x > 14 then right = right + 1 elseif y < 30 and y > 14 and x > 14 and x < 240 then left = left + 1 end
      end
    end
  end
  local rest = 5381
  for y = 57, 215 do
    for x = 0, 255 do rest = (rest * 33 + (scr[y * k * size.width + x * k + 1] & 0xFFFFFF)) & 0xFFFFFFFF end
  end
  return string.format("%08X", h), left, right, string.format("%08X", rest)
end

local first, bad, seen, lit = {}, {}, 0, 0
local page, badPage, hues, names = {}, {}, {}, 0
local function look(p, after)
  to(function() return cur() == p end, "down", PAGES[p] .. "'s row")
  for i = 0, 9 do H.writeByte(COLOURS + i, 0x20) end       -- DECLARED: every row open
  press("a", 190)                                          -- (the window types its line)
  H.assertEq(st() ~= ST_LIST, true, PAGES[p] .. " opened")
  H.requestRender()
  idle(1)
  local h, one, two, rest = pixels()
  local tag = after and string.format("%s after %s", PAGES[p], after) or PAGES[p] .. " first"
  seen = seen + 1
  if PAGES[p] == "Dance" then                              -- Wind Song's first letters, by their palette
    for c = 3, 6 do
      for y = 0, 15 do
        local w = H.readWord(0x3849 + c * 2 + y * 64)
        if w & 0xFF >= 0x80 and w & 0xFF < 0xC0 and w >> 8 ~= 0x20 then hues[w >> 8] = true end
        if w & 0xFF >= 0x80 and w & 0xFF < 0xC0 then names = names + 1 end
      end
    end
  end
  if page[p] and rest ~= page[p] then
    badPage[#badPage + 1] = tag
    H.log(string.format("[pagehelp] WRONG RULE page: %s: %s, not %s", tag, rest, page[p]))
    H.screenshot("pagehelp_" .. PAGES[p] .. "_page_after_" .. after) idle(2)
  end
  page[p] = page[p] or rest
  if not first[p] then
    first[p] = h
    if two > 20 then lit = lit + 1 end
    H.log(string.format("[pagehelp] %s: %s, lit pixels %d and %d", tag, h, one, two))
    H.screenshot("pagehelp_" .. PAGES[p]) idle(2)
  elseif h ~= first[p] then
    bad[#bad + 1] = tag
    H.log(string.format("[pagehelp] WRONG RULE help: %s: %s, not %s (lit pixels %d and %d)", tag, h, first[p], one, two))
    H.screenshot("pagehelp_" .. PAGES[p] .. "_after_" .. after) idle(2)
  end
  for _ = 1, 6 do
    press("b", 40)
    if st() == ST_LIST then break end
  end
  H.assertEq(st(), ST_LIST, "B: the Skills list, from " .. PAGES[p])
  H.progress(tag)
end

-- each page after each, itself too: ten pages' cyclic order of pairs (de Bruijn)
local function order()
  local out, a = {}, { 0, 0, 0 }
  local function db(t, p)
    if t > 2 then
      if 2 % p == 0 then for j = 1, p do out[#out + 1] = a[j + 1] end end
      return
    end
    a[t + 1] = a[t - p + 1]
    db(t + 1, p)
    for j = a[t - p + 1] + 1, 9 do a[t + 1] = j; db(t + 1, t) end
  end
  db(1, 1)
  out[#out + 1] = out[1]
  return out
end

local function enter(who)
  who = who or CELES
  to(function() return st() == ST_MAIN end, "x", "the menu")
  idle(20)
  local at
  for s = 0, 3 do if H.readByte(0x69 + s) == who then at = s end end
  H.assertEq(at ~= nil, true, "CELES and SABIN are seated (gen_wor_tomb_b1_hunt)")
  to(function() return cur() == 1 end, "down", "Skills")
  press("a", 40)
  H.assertEq(st(), ST_CHAR, "character select")
  to(function() return cur() == at end, "down", "the character")
  press("a", 60)
  H.assertEq(st(), ST_LIST, "the Skills list")
end
local function leave()
  for _ = 1, 10 do
    if st() == ST_MAIN then idle(20) return end
    press("b", 50)
  end
  error("never back on the main menu", 0)
end

local function walk()
  for p = 0, 9 do enter(); look(p); leave() end
  -- and Dance first for SABIN: the last colour used is the Skills list's last row's, RuneKnt, white for CELES
  local f, p = first[6], page[6]
  first[6], page[6] = nil, nil
  enter(SABIN); look(6); leave()
  first[6], page[6], seen = f, p, seen - 1
  local o = order()
  H.assertEq(#o, 101, "control: a hundred pairs")
  enter()
  for i, p in ipairs(o) do look(p, i > 1 and PAGES[o[i - 1]] or "entering") end
end

local co
H.run({ maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.call(function()                                        -- DECLARED: everything known
    for id = 0, 53 do H.writeByte(0x1A6E + 54 * CELES + id, 0xFF) end
    for _, a in ipairs({ 0x1CF7, 0x1D28, 0x1D29, 0x1D2A, 0x1D2B, 0x1D4C }) do H.writeByte(a, 0xFF) end
    for k = 0, 31 do H.writeByte(0x1D2C + k, 0xFF) end
    for _, sw in ipairs({ 0x001E, 0x001A, 0x0079, 0x008D, 0x00A0, 0x02E8, 0x0240, 0x00BA }) do
      local at = 0x1E80 + (sw >> 3)
      H.writeByte(at, H.readByte(at) | 1 << (sw & 7))
    end
  end),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 110000, {
    H.call(function()
      co = co or coroutine.create(walk)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "the pages read"),
  H.release(),
  H.call(function()
    H.log(string.format("[pagehelp] %d openings read, %d of the ten pages with a second line; %d wrong", seen, lit, #bad))
    H.assertEq(#bad > 0 and table.concat(bad, ", ") or "none", "none", "RULE help: each page shows its help line whole")
    H.assertEq(#badPage > 0 and table.concat(badPage, ", ") or "none", "none", "RULE page: the rest of each page is the same")
    H.assertEq(next(hues), nil, "RULE white: the Dance page's names are white")
    H.assertEq(names > 100, true, "control: the dances' letters were read")
    H.assertEq(seen == 111 and lit >= 3, true, "control: every page after every page, three or more with a second line")
  end),
})
