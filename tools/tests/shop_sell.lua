-- @suite savestate=wor_leo_pre
-- shop_sell.lua -- selling in a shop, through the real Sell screen (coverage-v064 gap 6).
--
-- Every player sells; nothing on the line ever did.  #591 rewrote the shop's drawing of a price and of the
-- quantity window's item name (Ot6ShopRowPrice, Ot6ShopQtyName), and the Sell screen shares that window.
--
-- Played from wor_leo_pre (the party with GOGO on the world map by Thamasa, a late bag): walk into Thamasa and its
-- weapon shop (menu_elemicons' walk), choose Sell, and sell, each from the bag as it stands:
--   1. a weapon of a stack of two or more, one of it (the Blizzard, an ice sword: its icon after its name);
--   2. a relic, one of a stack (the Wall Ring, else any relic held twice or more; else the last of one);
--   3. a whole stack of one item, by the quantity window's Up (ten more) and Right (one more) to its count, so the
--      bag's slot empties (the Mithril Knives, else the biggest stack of a weapon or an item that sells for gil);
--   4. part of a stack: Down (ten fewer) and Left back from the stack's count to one less than it.
-- Asserted, for each sale:
--   RULE gil:     the purse grows by half the item's price (ItemProp +$1C, FF6's sell price), times the quantity;
--   RULE bag:     the item's count falls by the quantity in its slot, and a stack sold whole leaves the slot empty
--                 ($FF, 0); no other slot of the bag moves;
--   RULE window:  the quantity window shows the item's name as the ROM has it, its element's icon in the cell after
--                 the name's last letter when it has one, the quantity as two digits at (17,7) and the total at
--                 (12,9), seven cells, the number right-aligned, at every quantity the walk passes through;
--   RULE list:    back in the Sell list, the slot's row reads the new count.
-- Nothing is written.
-- Mutants (configure.py): sellfull (the sell price not halved, _c3bb65's lsr gone) red at RULE gil; selltotal
-- (the total drawn two cells left) red at RULE window.
local H = dofile("tools/tests/lib/ot6.lua")
local vr, rom = emu.memType.snesVideoRam, emu.memType.snesPrgRom
local BLIZZARD, WALL_RING, MITHRIL_KNIFE = 0x0E, 0xBB, 0x01
local ZSEL, ZMAX = 0x28, 0x64

local bad, seen = {}, {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  if bad[rule] <= 6 then H.log("[sell] WRONG RULE " .. rule .. ": " .. text) end
end
local function tally(rule) seen[rule] = (seen[rule] or 0) + 1 end

-- ---- the ROM's item data --------------------------------------------------------------------------------------
local ITEMPROP, ITEMNAME = H.sym("ItemProp") & 0x3FFFFF, H.sym("ItemName") & 0x3FFFFF
local function price(id) return emu.read(ITEMPROP + 30 * id + 0x1C, rom) | emu.read(ITEMPROP + 30 * id + 0x1D, rom) << 8 end
local function kind(id) return emu.read(ITEMPROP + 30 * id, rom) & 7 end         -- 0 tool, 1 weapon, ... 5 relic
local function name(id)
  local t = {}
  for k = 0, 12 do t[#t + 1] = emu.read(ITEMNAME + 13 * id + k, rom) end
  return t
end
local ICON = {}
for e = 0, 7 do ICON[emu.read((H.sym("Ot6ElemGlyphTbl") & 0x3FFFFF) + e, rom)] = e end

-- ---- the bag --------------------------------------------------------------------------------------------------
local function bagSnap()
  local b = {}
  for i = 0, 255 do b[i] = { H.readByte(0x1869 + i), H.readByte(0x1969 + i) } end
  return b
end
local function slotOf(id)
  for i = 0, 255 do if H.readByte(0x1869 + i) == id then return i end end
  return nil
end
local function count(id) local s = slotOf(id); return s and H.readByte(0x1969 + s) or 0 end

-- ---- the screen: BG3's map (screen A), a cell's glyph ------------------------------------------------------------
local function cell(x, y) return emu.readWord((0x4000 + y * 32 + x) * 2, vr) & 0xFF end
local function cells(x, y, n)
  local t = {}
  for k = 0, n - 1 do t[#t + 1] = string.format("%02X", cell(x + k, y)) end
  return table.concat(t, " ")
end
-- a number as FF6 draws it: right-aligned in `w` cells, '0' at $B4, blanks $FF
local function numCells(v, w)
  local s = tostring(v)
  local t = {}
  for _ = 1, w - #s do t[#t + 1] = "FF" end
  for k = 1, #s do t[#t + 1] = string.format("%02X", 0xB4 + tonumber(s:sub(k, k))) end
  return table.concat(t, " ")
end

-- ---- the menu, in a coroutine ---------------------------------------------------------------------------------
local function st() return H.menuRunning() and H.readByte(0x26) or -1 end
local function frame(p) coroutine.yield(p or {}) end
local function idle(n) for _ = 1, n do frame() end end
local function press(b, gap) for _ = 1, 3 do frame({ [b] = true }) end idle(gap or 14) end
local function reach(want, btn, what)
  for _ = 1, 20 do
    if st() == want then idle(16); return end
    press(btn, 30)
  end
  H.assertEq(st(), want, what)
end

-- the quantity window, judged at the quantity on screen
local function judgeWindow(id, tag)
  idle(4)
  local q = H.readByte(ZSEL)
  local nm, row = name(id), nil
  -- the item's name, wherever on rows 5-8 its letters start (the first cell is its kind's glyph)
  local last = 13
  while nm[last] == 0xFF do last = last - 1 end
  for y = 5, 8 do
    for x = 0, 31 - last do
      local same = true
      for k = 2, last do if cell(x + k - 1, y) ~= nm[k] then same = false; break end end
      if same then row = { x, y } end
    end
  end
  tally("window")
  if row == nil then
    wrong("window", string.format("%s: the item's name is not on the quantity window's rows (row 7: %s)", tag,
      cells(0, 7, 32)))
  else
    local after = cell(row[1] + last, row[2])
    local e = H.elem.item(id)
    if e ~= 0 then
      if ICON[after] == nil then
        wrong("window", string.format("%s: the cell after the name holds $%02X, not its element's icon", tag, after))
      end
    elseif ICON[after] ~= nil then
      wrong("window", string.format("%s: an icon ($%02X) after a name with no element", tag, after))
    end
  end
  local qty, total = cells(17, 7, 2), cells(12, 9, 7)
  local wq, wt = numCells(q, 2), numCells((price(id) >> 1) * q, 7)
  if qty ~= wq then wrong("window", string.format("%s: the quantity reads %s, not %s (%d)", tag, qty, wq, q)) end
  if total ~= wt then
    wrong("window", string.format("%s: the total reads %s, not %s (%d x %d)", tag, total, wt, price(id) >> 1, q))
  end
  H.log(string.format("[sell] %s: quantity %d: (17,7) %s, (12,9) %s", tag, q, qty, total))
end

-- one sale: the Sell list's cursor to the slot, A, the quantity walked by `keys`, A; then judged
local function sell(id, qtyWant, keys, tag)
  local s = slotOf(id)
  H.assertEq(s ~= nil, true, tag .. ": the bag holds the item")
  local had, gil0, bag0 = count(id), H.gil(), bagSnap()
  H.assertEq(qtyWant >= 1 and qtyWant <= had, true, string.format("%s: %d of %d to sell", tag, qtyWant, had))
  reach(0x29, "b", tag .. ": the Sell list")
  for _ = 1, 600 do
    local at = H.readByte(0x4B)
    if at == s then break end
    press(at < s and "down" or "up", 6)
  end
  H.assertEq(H.readByte(0x4B), s, tag .. ": the Sell list's cursor on the item's slot")
  idle(10)
  press("a", 30)
  H.assertEq(st(), 0x2A, tag .. ": the quantity window")
  H.assertEq(H.readByte(ZMAX), had, tag .. ": the window's most is the count held")
  judgeWindow(id, tag)
  for _, k in ipairs(keys) do
    press(k, 12)
    judgeWindow(id, tag)
  end
  H.assertEq(H.readByte(ZSEL), qtyWant, tag .. ": the quantity walked to")
  press("a", 4)
  -- the sale is made on the A's frame; the thank-you state ($2B) then returns to the list
  for _ = 1, 200 do if st() == 0x29 then break end frame() end
  idle(20)
  local gain = (price(id) >> 1) * qtyWant
  tally("gil")
  if H.gil() - gil0 ~= gain then
    wrong("gil", string.format("%s: the purse grew %d, not %d (%d x %d)", tag, H.gil() - gil0, gain, price(id) >> 1,
      qtyWant))
  end
  tally("bag")
  local now = { H.readByte(0x1869 + s), H.readByte(0x1969 + s) }
  local want = qtyWant == had and { 0xFF, 0 } or { id, had - qtyWant }
  if now[1] ~= want[1] or now[2] ~= want[2] then
    wrong("bag", string.format("%s: slot %d holds $%02X x%d, not $%02X x%d", tag, s, now[1], now[2], want[1], want[2]))
  end
  for i = 0, 255 do
    if i ~= s and (H.readByte(0x1869 + i) ~= bag0[i][1] or H.readByte(0x1969 + i) ~= bag0[i][2]) then
      wrong("bag", string.format("%s: slot %d moved: $%02X x%d -> $%02X x%d", tag, i, bag0[i][1], bag0[i][2],
        H.readByte(0x1869 + i), H.readByte(0x1969 + i)))
    end
  end
  -- the list's row for the slot: its count, two digits, where the name's row is drawn (BG1 or BG3)
  if qtyWant < had then
    tally("list")
    local digits = numCells(had - qtyWant, 2)
    local hit = false
    for _, base in ipairs({ 0x0000, 0x0400, 0x4000, 0x4400 }) do
      for y = 0, 31 do
        local t = {}
        for x = 0, 31 do t[#t + 1] = string.format("%02X", emu.readWord((base + y * 32 + x) * 2, vr) & 0xFF) end
        local line = table.concat(t, " ")
        local nm = name(id)
        local key = string.format("%02X %02X %02X", nm[2], nm[3], nm[4])
        if line:find(key, 1, true) and line:find(digits, 1, true) then hit = true end
      end
    end
    if not hit then wrong("list", string.format("%s: no row of the Sell list names the item with %s", tag, digits)) end
  end
  H.log(string.format("[sell] %s: sold %d of %d $%02X at %d each: gil %d -> %d; slot %d $%02X x%d", tag, qtyWant, had,
    id, price(id) >> 1, gil0, H.gil(), s, now[1], now[2]))
end

-- the quantity keys from 1 to n: Up adds ten (to the most), Right one
local function keysTo(n)
  local t, q = {}, 1
  while q + 10 <= n do t[#t + 1] = "up"; q = q + 10 end
  while q < n do t[#t + 1] = "right"; q = q + 1 end
  return t
end

local function walk()
  reach(0x25, "b", "the shop's options")
  press("right", 14)
  reach(0x29, "a", "the Sell list")
  -- 1. a weapon, one of two or more: the Blizzard (an icon), else any weapon held twice
  local weapon = count(BLIZZARD) >= 2 and BLIZZARD or nil
  for i = 0, 255 do
    local id = H.readByte(0x1869 + i)
    if weapon == nil and id < 0xFF and kind(id) == 1 and H.readByte(0x1969 + i) >= 2 and price(id) >= 2 then weapon = id end
  end
  H.assertEq(weapon ~= nil, true, "the bag holds a weapon twice or more (wor_leo_pre's bag)")
  sell(weapon, 1, {}, "the weapon")
  -- 2. a relic
  local relic = count(WALL_RING) >= 2 and WALL_RING or nil
  for i = 0, 255 do
    local id = H.readByte(0x1869 + i)
    if relic == nil and id < 0xFF and kind(id) == 5 and H.readByte(0x1969 + i) >= 2 and price(id) >= 2 then relic = id end
  end
  H.assertEq(relic ~= nil, true, "the bag holds a relic twice or more")
  sell(relic, 1, {}, "the relic")
  -- 3. a whole stack, walked up to its count
  local whole = count(MITHRIL_KNIFE) >= 12 and MITHRIL_KNIFE or nil
  local best = 0
  for i = 0, 255 do
    local id, n = H.readByte(0x1869 + i), H.readByte(0x1969 + i)
    if whole == nil and id < 0xFF and id ~= weapon and n > best and n >= 12 and price(id) >= 2 then whole, best = id, n end
  end
  H.assertEq(whole ~= nil, true, "the bag holds a stack of twelve or more")
  local n = count(whole)
  sell(whole, n, keysTo(n), "the whole stack")
  -- 4. part of a stack: Up to the most, then Down and Left back to one less than it
  local part, pn = nil, 0
  for i = 0, 255 do
    local id, c = H.readByte(0x1869 + i), H.readByte(0x1969 + i)
    if id < 0xFF and id ~= whole and c >= 13 and c > pn and price(id) >= 2 then part, pn = id, c end
  end
  H.assertEq(part ~= nil, true, "the bag holds another stack of thirteen or more")
  local keys = {}
  for _ = 1, (pn + 9) // 10 + 1 do keys[#keys + 1] = "up" end         -- (past the most: held at it)
  keys[#keys + 1] = "down"                                             -- ten fewer
  local q = pn - 10
  while q < pn - 1 do keys[#keys + 1] = "right"; q = q + 1 end
  keys[#keys + 1] = "left"
  keys[#keys + 1] = "right"
  sell(part, pn - 1, keys, "part of a stack")
  reach(0x25, "b", "the shop's options, at the end")
end

local function run(body, what)
  local co
  return H.seqStep({
    H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 100000, {
      H.call(function()
        co = co or coroutine.create(body)
        local ok, pad = coroutine.resume(co)
        if not ok then error(pad, 0) end
        H.setPad(pad or {})
      end),
    }, what),
    H.release(),
  })
end

H.run({ maxFrames = 200000 }, {
  H.loadState("build/states/wor_leo_pre.mss.lua"),
  H.waitFrames(60),
  H.worldNavTo(251, 230, { maxFrames = 6000, playBattles = "tactical",
    arrive = function() return (H.mapId() & 0x1FF) == 344 and not H.worldMode() end }),
  H.waitUntil(function() return (H.mapId() & 0x1FF) == 344 and H.hasControl() end, 2400, "Thamasa", 1),
  H.crossDoor(14, 37, 345, 10, 47, "Thamasa's weapon shop 344 (14,37) -> 345"),
  H.shopTalk(11, 37, "Thamasa's weapon shop"),
  run(walk, "the sales"),
  H.call(function()
    local t = {}
    for _, r in ipairs({ "gil", "bag", "window", "list" }) do t[#t + 1] = r .. " " .. (seen[r] or 0) end
    H.log("[sell] judged: " .. table.concat(t, ", "))
    for _, r in ipairs({ "gil", "bag", "window", "list" }) do
      H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation")
    end
    H.assertEq((seen.gil or 0) == 4 and (seen.list or 0) >= 3 and (seen.window or 0) >= 10, true,
      "every sale was judged")
    H.log("[sell] PASS")
  end),
})
