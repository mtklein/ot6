-- @suite slow
-- menu_elemicons.lua -- an element's icon beside what carries it, in the field
-- menus (#591; the rules are in ff6/src/battle/ot6_elemicon.asm).
--
-- Read off the screens the PPU draws (BG1's and BG3's maps, tiles and colours
-- in VRAM and CGRAM), against names and elements read from the ROM here
-- (H.elem).  Wherever a name under test is on the page, the cells from its
-- first letter to the one after its field are what they should be; an icon's
-- dots are its art's (Ot6FontIcons, the icons under the enemies) and their
-- colours its own, whichever layer it is on.
--   RULE spell:  the Magic page, all 54 spells: the icon in the dot's place, a
--                dot where there is no element, Merton's second icon;
--   RULE after:  on every page but Magic's and an Esper's, an icon stands in the
--                cell right after a name's last letter, however short the name;
--   RULE esper:  the Espers list, all 27, and the spells on an Esper's page;
--   RULE item:   the Item list: every weapon, every piece of armour (none), the
--                Skeans and the Bio Blaster; a full name's icon in the colon's
--                cell, the count behind it;
--   RULE kind:   in the Item list, a shop's sell list and the Colosseum's, the
--                name of an item's kind behind its count, whole (STRAIGHT has 8
--                letters, the most) and nothing after it, whatever scrolled by;
--   RULE equip:  the Equip page's weapon list, both hands above it, and the
--                party's overview;
--   RULE stale:  a ThunderBlade taken off leaves no icon behind;
--   RULE shop:   a shop's buy list, quantity window and sell list;
--   RULE price:  a price of five digits is whole behind a name that fills its
--                field (Fire Knuckle), which goes without its icon there;
--   RULE colosseum: the wager's name;
--   RULE kit:    the Blitz page, the Rune Knight page, the Lore page;
--   RULE colour: each icon's dots and colours.
-- SYNTHETIC (declared writes): the bag, the spells, the Espers and the Lores
-- are written before the menu opens; the shop's number at its options window
-- (shop 52 sells both full names, Fire Knuckle at five digits).
-- Mutants (configure.py): menuspell, menustale (the cell after the field not
-- cleared), menuhue (BG1's icons without their colour's bits), menuprice (the
-- icon over the price), menugap (an icon in the name field's last cell),
-- kindmenu (a kind's name of FF6's 7 letters).
local H = dofile("tools/tests/lib/ot6.lua")
local vr, rom, cg = emu.memType.snesVideoRam, emu.memType.snesPrgRom, emu.memType.snesCgRam
local CELES, SABIN = 6, 5
local THUNDER, KNUCKLE, CUTLASS = 0x0F, 0x57, 0x0B
-- each element's colour in the menus, by bit: red, light blue, yellow, green, white, yellow, white, light blue
local HUE = { [0] = 0x001F, 0x6F60, 0x03BF, 0x03E0, 0x7FFF, 0x03BF, 0x7FFF, 0x6F60 }
local EDGE = { [0x0000] = true, [0x39CE] = true }           -- the menu text's own edge and shade

local bad, seen, count = {}, {}, {}
local function wrong(rule, text)
  bad[rule] = bad[rule] or {}
  if #bad[rule] < 4 then H.log("[elemicons] WRONG RULE " .. rule .. ": " .. text) end
  bad[rule][#bad[rule] + 1] = text
end
local function tally(rule, key)
  seen[rule] = seen[rule] or {}
  if not seen[rule][key] then seen[rule][key] = true; count[rule] = (count[rule] or 0) + 1 end
end

local function verdict(r)
  local b = bad[r]
  H.assertEq(b and string.format("RULE %s: %s", r, b[1]) or "none", "none",
    string.format("RULE %s (%d wrong)", r, b and #b or 0))
end

-- ---- the screens -------------------------------------------------------------------------------------------------
local NAMES = { ItemName = H.sym("ItemName"), MagicName = H.sym("MagicName"), GenjuName = H.sym("GenjuName"),
  AttackName = H.sym("AttackName"), RuneName = H.sym("Ot6RuneName") }
local function romName(sym, size, rec)
  local t, base = {}, (NAMES[sym] & 0x3FFFFF) + size * rec
  for k = 0, size - 1 do t[#t + 1] = emu.read(base + k, rom) end
  return t
end
local ICON = {}
for e = 0, 7 do ICON[emu.read((H.sym("Ot6ElemGlyphTbl") & 0x3FFFFF) + e, rom)] = e end
-- BG1's and BG3's maps, screens A and B, as rows of 32 words
local function screens()
  local out = {}
  for _, bg in ipairs({ 1, 3 }) do
    for s = 0, 1 do
      for y = 0, 31 do
        local row = { bg = bg }
        for x = 0, 31 do row[x] = emu.readWord(((bg == 1 and 0x0000 or 0x4000) + s * 0x400 + y * 32 + x) * 2, vr) end
        out[#out + 1] = row
      end
    end
  end
  return out
end
-- the icons after a name: no blank before one, on the rows of one layer
local function judgeAfter(scr, where)
  for _, row in ipairs(scr) do
    for x = 1, 31 do
      local g, b = row[x] & 0xFF, row[x - 1] & 0xFF
      if ICON[g] then
        if b == 0xFF or b == 0x00 then
          wrong("after", string.format("%s, BG%d: the icon $%02X at column %d has a blank before it", where, row.bg, g, x))
        end
        tally("after", where .. g .. "/" .. b)
      end
    end
  end
end
-- an icon's eight by eight dots as the PPU draws them
local judged = {}
local function judgeColour(bg, w, e, where)
  local key = bg * 0x10000 + w
  if judged[key] then return end
  judged[key] = true
  local tile, pal, art = w & 0x3FF, (w >> 10) & 7, (H.sym("Ot6FontIcons") & 0x3FFFFF) + 16 * e
  local at = bg == 1 and 0xA000 + tile * 32 or 0xC000 + tile * 16
  local hue = 0
  for y = 0, 7 do
    for x = 0, 7 do
      local b = 7 - x
      local function bit(a) return (emu.read(a, vr) >> b) & 1 end
      local c = bit(at + 2 * y) | bit(at + 2 * y + 1) << 1
      if bg == 1 then c = c | bit(at + 16 + 2 * y) << 2 | bit(at + 17 + 2 * y) << 3 end
      local want = (emu.read(art + 2 * y, rom) >> b) & 1 | ((emu.read(art + 2 * y + 1, rom) >> b) & 1) << 1
      local colour = c ~= 0 and emu.readWord((pal * (bg == 1 and 16 or 4) + c) * 2, cg) or nil
      if (c == 0) ~= (want == 0) then
        wrong("colour", string.format("%s: element %d on BG%d: dot (%d,%d) is %s", where, e, bg, x, y,
          c == 0 and "clear" or "drawn"))
        return
      end
      if colour then
        if want == 3 and colour == HUE[e] then hue = hue + 1
        elseif want == 3 or not EDGE[colour] then
          wrong("colour", string.format("%s: element %d on BG%d (word %04X): dot (%d,%d) is colour %04X, not %04X", where,
            e, bg, w, x, y, colour, HUE[e]))
          return
        end
      end
    end
  end
  if hue == 0 then wrong("colour", string.format("%s: element %d on BG%d has none of its colour", where, e, bg)) end
  tally("colour", e + (bg == 1 and 0 or 8))
end
local function hexes(row, x, n)
  local t = {}
  for k = 0, n - 1 do t[#t + 1] = string.format("%02X", (row[x + k] or 0) & 0xFF) end
  return table.concat(t, " ")
end
-- every place a name is on the screens: `name` as the ROM has it, `want` as it is to be drawn (with the cell after
-- its field, tail: what that cell may be without an icon), from the cell its letters start on
local function find(scr, rule, key, name, want, tail, where)
  local first = 1                                           -- a spell's dot, an item's kind: not a letter to find it by
  if name[1] == 0xFF or name[1] >= 0xD0 or name[1] < 0x80 then first = 2 end
  local last = #name
  while name[last] == 0xFF do last = last - 1 end
  local hits = 0
  for _, row in ipairs(scr) do
    for x = 0, 32 - #name do
      local same = true
      for k = first, last do if (row[x + k - 1] & 0xFF) ~= name[k] then same = false; break end end
      if same and first == 2 and rule ~= "spell" and rule ~= "granted" and (row[x] & 0xFF) ~= name[1] then same = false end
      if rule == "esper" and x ~= 3 and x ~= 17 then same = false end      -- (the list's columns, not who is worn)
      -- (a longer name that begins with this one: Fire in Fire 2)
      if same and last < #name then
        for k = last + 2, #name do
          local g = (row[x + k - 1] or 0xFF) & 0xFF
          if g ~= 0xFF and not ICON[g] then same = false end
        end
        if not ICON[(row[x + last] or 0xFF) & 0xFF] and (row[x + last] or 0xFF) & 0xFF ~= 0xFF then same = false end
      end
      if same then
        hits = hits + 1
        for k = 1, #name + 1 do
          local g = row[x + k - 1] and row[x + k - 1] & 0xFF
          local w = want[k] or (k > #name and tail) or 0xFF
          if g and g ~= w and not (k > #name and not want[k] and (g == 0xFF or g == 0x00 or (tail and g == tail) or tail == "any")) then
            wrong(rule, string.format("%s: %s at column %d: %s", where, key, x, hexes(row, x, #name + 2)))
            break
          end
          if g and want[k] and ICON[w] then judgeColour(row.bg, row[x + k - 1], ICON[w], where) end
        end
      end
    end
  end
  if hits > 0 then tally(rule, key) end
  return hits
end
local function drawn(name, bits, how)
  local t = {}
  for k, v in ipairs(name) do t[k] = v end
  return H.elem.name(t, bits, how, "icon")
end
local itemN = {}
for id = 0, 0xAF do local n = romName("ItemName", 13, id); itemN[id] = { n, drawn(n, H.elem.item(id), "after") } end
local function items(rule, ids, tail, where)
  local scr, hits = screens(), 0
  judgeAfter(scr, where)
  for _, id in ipairs(ids) do
    hits = hits + (find(scr, rule, string.format("item $%02X", id), itemN[id][1], itemN[id][2], tail, where) > 0 and 1 or 0)
  end
  return hits
end
-- the name of an item's kind (cells 20 to 27 of its row), between blanks
local KINDS = H.sym("ItemTypeName") & 0x3FFFFF
local function kinds(where)
  for _, row in ipairs(screens()) do
    for id = 0, row.bg == 1 and 0xAF or -1 do
      local n, same = itemN[id][1], true
      local last = #n
      while n[last] == 0xFF do last = last - 1 end
      for k = 1, last do if (row[2 + k] & 0xFF) ~= n[k] then same = false; break end end
      if same and (last == #n or ICON[row[3 + last] & 0xFF] or (row[3 + last] & 0xFF) == 0xFF) then
        local want = {}
        for k = 0, 7 do want[k] = n[1] == 0xFF and 0xFF or emu.read(KINDS + (n[1] - 0xD8) * 8 + k, rom) end
        want[-1], want[8], want[9] = 0xFF, 0xFF, 0xFF
        for k = -1, 9 do
          local g = row[20 + k] & 0xFF
          if g ~= want[k] and not (want[k] == 0xFF and g == 0x00) then
            wrong("kind", string.format("%s: item $%02X, column %d: %s", where, id, 20 + k, hexes(row, 19, 11)))
            break
          end
        end
        tally("kind", where .. n[1])
      end
    end
  end
end
local ALL, ELEM = {}, {}
for id = 0, 0xAF do
  ALL[#ALL + 1] = id
  if H.elem.item(id) ~= 0 then ELEM[#ELEM + 1] = id end
end

-- ---- the menu ----------------------------------------------------------------------------------------------------
local function st() return H.menuRunning() and H.readByte(0x26) or -1 end
local function cur() return H.readByte(0x4B) end
local function frame(p) coroutine.yield(p or {}) end
local function idle(n) for _ = 1, n do frame() end end
local function press(b, gap) for _ = 1, 3 do frame({ [b] = true }) end idle(gap or 14) end
local function main()
  for _ = 1, 80 do
    if st() == 0x05 then idle(10); return end
    press(st() == -1 and "x" or "b", 24)
  end
  error("the main menu never came up", 0)
end
local function seat(c)
  local party = H.readByte(0x1A6D) & 7
  for p = 0, 3 do
    local pb = H.readByte(0x1850 + c)
    if pb & 7 == party and (pb >> 3) & 3 == p then return p end
  end
end
local function to(n) for _ = 1, 20 do if cur() == n then return end press("down", 8) end end
local function page(row, c, want, sub)
  main(); to(row); press("a", 24)
  if c then to(seat(c)); press("a", 40) end
  if sub then to(sub); press("a", 50) end
  H.assertEq(st(), want, string.format("main menu row %d, sub row %s: the page is up", row, tostring(sub)))
end
local function shot(t) H.screenshot("menuicons_" .. t); idle(3) end
local function list(rule, want, read, tail)               -- walk a list down until every want was read
  for _ = 1, 260 do
    read()
    if (count[rule] or 0) >= want then return end
    press(tail or "down", 12)
  end
end

local function walkPages()
  H.assertEq(seat(CELES) ~= nil and seat(SABIN) ~= nil, true, "CELES and SABIN are seated (gen_wor_tomb_b1_hunt)")
  -- Magic
  page(1, CELES, 0x1A, 1)
  local spells = {}
  for id = 0, 53 do
    local n = romName("MagicName", 7, id)
    spells[id] = { n, drawn(n, H.elem.attack(id), "dot") }
  end
  list("spell", 54, function()
    local scr = screens()
    for id = 0, 53 do find(scr, "spell", "spell " .. id, spells[id][1], spells[id][2], "any", "Magic") end
  end)
  shot("magic")
  -- Espers: the list, and Ramuh's page
  page(1, CELES, 0x1E, 0)
  list("esper", 27, function()
    local scr = screens()
    judgeAfter(scr, "Espers")
    for k = 0, 26 do
      local n = romName("GenjuName", 8, k)
      find(scr, "esper", "Esper " .. k, n, drawn(n, H.elem.attack(0x36 + k), "after"), 0xC7, "Espers")
    end
  end)
  shot("espers")
  for _ = 1, 40 do press("up", 6) end
  press("a", 60)
  H.assertEq(st(), 0x4D, "an Esper's page")
  local scr = screens()
  for id = 0, 53 do find(scr, "granted", "spell " .. id, spells[id][1], spells[id][2], "any", "an Esper's page") end
  shot("esper")
  -- the kits
  page(1, CELES, 0x32, 9)
  scr = screens()
  judgeAfter(scr, "Rune Knight")
  for e = 0, 7 do
    local n = romName("RuneName", 12, 9 + e)
    find(scr, "kit", "blade " .. e, n, drawn(n, 1 << e, "after"), "any", "Rune Knight")
  end
  shot("rune")
  page(1, SABIN, 0x33, 3)
  scr = screens()
  judgeAfter(scr, "Blitz")
  local TYPE, SKILL = H.sym("Ot6ClassGlyphTbl") & 0x3FFFFF, H.sym("Ot6SkillClassTbl") & 0x3FFFFF
  for _, row in ipairs(scr) do
    for id = 0x5D, 0x64 do
      local n, len, same = romName("AttackName", 10, id - 0x51), 10, true
      while n[len] == 0xFF do len = len - 1 end
      for k = 1, len do if (row[2 + k] & 0xFF) ~= n[k] then same = false end end
      if row.bg == 1 and same then
        -- right after the last letter the element's icon, else the weapon type's, else nothing; then blanks to the price
        local want = H.elem.glyphs(H.elem.attack(id), "icon")[1]
        for k = 0, 30, 2 do
          if want == nil and emu.read(SKILL + k, rom) == 0xFF then break end
          if want == nil and emu.read(SKILL + k, rom) == id then
            local b, cls = 0, emu.read(SKILL + k + 1, rom)
            while cls & (1 << b) == 0 do b = b + 1 end
            want = emu.read(TYPE + b, rom)
          end
        end
        local x = 3 + len
        for c = x, 15 do
          local g = row[c] & 0xFF
          local ok = c == x and want and g == want or (c > x or not want) and (g == 0xFF or g == 0x00)
          if not ok then wrong("kit", string.format("Blitz $%02X: column %d holds $%02X", id, c, g)) break end
        end
        if want and ICON[want] then judgeColour(1, row[x], ICON[want], "Blitz") end
        tally("kit", "blitz " .. id)
      end
    end
  end
  shot("blitz")
  -- Item
  page(0, nil, 0x08)
  list("item", #ALL, function() items("item", ALL, 0xC1, "Item"); kinds("Item") end)
  for i = 0, 255 do                                         -- the count behind a full name
    local id = H.readByte(0x1869 + i)
    if id == THUNDER then
      for _ = 1, 260 do if cur() == i then break end press(cur() < i and "down" or "up", 6) end
      idle(20)
      local qty, ok = H.readByte(0x1969 + i), false
      for _, row in ipairs(screens()) do
        if row.bg == 1 and (row[4] & 0xFF) == itemN[id][1][2] and (row[15] & 0xFF) == itemN[id][1][13] then
          local t, u = row[17] & 0xFF, row[18] & 0xFF
          ok = ok or (t == 0xFF and 0 or t - 0xB4) * 10 + u - 0xB4 == qty
        end
      end
      if not ok then wrong("item", "ThunderBlade's count does not stand behind its icon") end
    end
  end
  shot("item")
  -- Equip: the list, then a ThunderBlade on and off in the right hand
  local function wear(id, hand)
    page(2, CELES, 0x36); press("a", 24)
    for _ = 1, 8 do if cur() == hand then break end press("down", 8) end
    press("a", 30)
    H.assertEq(st(), 0x57, "the weapon list is up")
    for _ = 1, 120 do
      items("equip", ALL, nil, "Equip")
      if H.readByte(0x1869 + H.readByte(0x7E9D8A + cur())) == id then break end
      press("down", 10)
    end
    shot(string.format("equip_%02X", id))
    press("a", 40)
    H.assertEq(H.readByte(0x1600 + 37 * CELES + 31 + hand), id, string.format("item $%02X is in the hand", id))
    return screens()
  end
  local s1 = wear(THUNDER, 0)
  local top = {}
  for _, row in ipairs(s1) do if row.bg == 3 then top[#top + 1] = row end end    -- the hands are BG3's, the list BG1's
  verdict("after")                                          -- (said before a control the same fault would trip)
  H.assertEq(find(top, "equip", "ThunderBlade, worn", itemN[THUNDER][1], itemN[THUNDER][2], nil, "Equip") >= 1, true,
    "control: ThunderBlade shows in a hand")
  shot("equip_worn")
  -- the same page, the hand's line alone redrawn
  press("a", 30)
  H.assertEq(st(), 0x57, "the weapon list is up again")
  for _ = 1, 120 do
    if H.readByte(0x1869 + H.readByte(0x7E9D8A + cur())) == CUTLASS then break end
    press("down", 10)
  end
  press("a", 40)
  for _, row in ipairs(screens()) do
    if row.bg == 3 and (row[10] & 0xFF) == itemN[CUTLASS][1][2] and (row[21] & 0xFF) == itemN[CUTLASS][1][13] then
      tally("stale", CUTLASS)
      if (row[22] & 0xFF) ~= 0xFF and (row[22] & 0xFF) ~= 0x00 then wrong("stale", string.format("the cell after RegalCutlass holds $%02X", row[22] & 0xFF)) end
    end
  end
  shot("equip_after")
  wear(THUNDER, 0)
  -- the party's overview (Equip, Left, A)
  main(); to(2); press("a", 24); press("left", 12); press("a", 70)
  H.assertEq(st(), 0x39, "the party's overview")
  H.assertEq(items("equip", ELEM, nil, "the overview") >= 1, true, "control: a weapon with an element is worn")
  shot("overview")
  main()
end

local function walkLore()
  page(1, 7, 0x80, 4)
  local scr = screens()
  judgeAfter(scr, "Lore")
  for id = 0, 23 do
    local n = romName("AttackName", 10, 58 + id)
    find(scr, "kit", "lore " .. id, n, drawn(n, H.elem.attack(0x8B + id), "after"), "any", "Lore")
  end
  shot("lore")
  main()
end

local function reach(want, btn, what)
  for _ = 1, 12 do
    if st() == want then idle(20); return end
    press(btn, 40)
  end
  H.assertEq(st(), want, what)
end
local function walkShop()
  for _ = 1, 300 do if st() == 0x25 then break end idle(2) end
  idle(20)
  H.writeByte(0x0201, 52)
  reach(0x26, "a", "the buy list")
  local full = string.format("item $%02X", KNUCKLE)
  local scr = screens()
  for _, id in ipairs(ELEM) do
    if id ~= KNUCKLE then find(scr, "shop", string.format("item $%02X", id), itemN[id][1], itemN[id][2], "any", "buy") end
  end
  for _, row in ipairs(scr) do
    if row.bg == 3 and (row[3] & 0xFF) == itemN[KNUCKLE][1][2] and (row[14] & 0xFF) == itemN[KNUCKLE][1][13] then
      local s = hexes(row, 15, 5)
      if s ~= "B5 B4 B4 B4 B4" then wrong("price", "Fire Knuckle's price reads " .. s .. ", not 10000") end
      tally("price", full)
    end
  end
  shot("shop")
  for k = 0, 7 do if H.readByte(0x7E9D89 + k) == KNUCKLE then to(k) end end
  reach(0x27, "a", "the quantity window")
  H.assertEq(items("shop", { KNUCKLE }, nil, "quantity") >= 1, true, "control: Fire Knuckle's quantity window")
  shot("shop_quantity")
  reach(0x25, "b", "the shop's options")
  press("right", 14)
  reach(0x29, "a", "the sell list")
  list("sell", #ELEM, function() items("sell", ELEM, 0xC1, "sell"); kinds("sell") end)
  shot("shop_sell")
end

local function walkColosseum()
  for _ = 1, 600 do if st() == 0x72 then break end press("a", 10) end
  idle(30)
  local want = THUNDER
  for _ = 1, 260 do
    local id = H.readByte(0x1869 + cur())
    if id == want then break end
    press("down", 6)
  end
  H.assertEq(items("colosseum", { want }, 0xC1, "the wager list") >= 1, true, "control: ThunderBlade is in the list")
  kinds("Colosseum")
  shot("colosseum_list")
  press("a", 140)
  H.assertEq(st() == 0x76 or st() == 0x75, true, "the match's page")
  local hits = 0
  for _, row in ipairs(screens()) do
    if row.bg == 3 and (row[18] & 0xFF) == itemN[want][1][2] and (row[29] & 0xFF) == itemN[want][1][13] then
      hits = hits + 1
      if (row[30] & 0xFF) ~= itemN[want][2][14] then
        wrong("colosseum", string.format("the cell after ThunderBlade holds $%02X", row[30] & 0xFF))
      else judgeColour(3, row[30], 2, "the Colosseum") end
    end
  end
  H.assertEq(hits, 1, "control: the wager's name is on the page")
  shot("colosseum")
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
local function bag()
  for i = 0, 255 do
    H.writeByte(0x1869 + i, i <= 0xAF and i or 0xFF); H.writeByte(0x1969 + i, i <= 0xAF and 1 + i % 20 or 0)
  end
end

H.run({ maxFrames = 400000 }, {
  H.waitFrames(20),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    for id = 0, 53 do H.writeByte(0x1A6E + 54 * CELES + id, 0xFF) end
    for i = 0, 3 do H.writeByte(0x1A69 + i, i == 3 and 0x07 or 0xFF) end
    bag()
  end),
  run(walkPages, "the pages read"),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.call(function()                                        -- CleanSweep, Aqua Rake, Aero, L? Pearl and two more
    H.writeByte(0x1D29, 0x1D); H.writeByte(0x1D2A, 0x21); H.writeByte(0x1D2B, 0)
    for i, id in ipairs({ 2, 4, 13, 3, 8 }) do H.writeByte(0x1E27 + i - 1, id + 1) end
  end),
  run(walkLore, "the Lore page read"),
  H.loadState("build/states/wor_leo_pre.mss.lua"),
  H.waitFrames(60),
  H.call(bag),
  H.worldNavTo(251, 230, { maxFrames = 6000, playBattles = "tactical",
    arrive = function() return (H.mapId() & 0x1FF) == 344 and not H.worldMode() end }),
  H.waitUntil(function() return (H.mapId() & 0x1FF) == 344 and H.hasControl() end, 2400, "Thamasa", 1),
  H.crossDoor(14, 37, 345, 10, 47, "Thamasa's weapon shop 344 (14,37) -> 345"),
  H.shopTalk(11, 37, "Thamasa's weapon shop"),
  run(walkShop, "the shop read"),
  H.loadState("build/states/wor_colosseum_in.mss.lua"),
  H.waitFrames(60),
  H.call(bag),
  H.talkToObj(0x19, "the Colosseum's guard"),
  run(walkColosseum, "the Colosseum read"),
  H.call(function()
    local t = {}
    for r, n in pairs(count) do t[#t + 1] = r .. " " .. n end
    table.sort(t)
    H.log("[elemicons] read: " .. table.concat(t, ", "))
    for _, r in ipairs({ "after", "spell", "granted", "esper", "item", "kind", "equip", "stale", "shop", "price", "sell", "colosseum", "kit",
        "colour" }) do verdict(r) end
    H.assertEq(count.spell, 54, "control: every spell was read")
    H.assertEq(count.esper, 27, "control: every Esper")
    H.assertEq(count.item, #ALL, "control: every weapon, piece of armour, tool and Skean")
    H.assertEq(#ELEM, 24, "control: twenty weapons with an element, three Skeans and the Bio Blaster")
    local every = {}
    for id = 0, 0xAF do every[itemN[id][1][1]] = true end
    for glyph in pairs(every) do H.assertEq(seen.kind["Item" .. glyph], true, string.format("control: kind $%02X in the Item list", glyph)) end
    for _, w in ipairs({ "sell", "Colosseum" }) do
      H.assertEq(seen.kind[w .. 0xD9], true, "control: a straight sword in the list, " .. w)
    end
    H.assertEq(count.sell, #ELEM, "control: each of them in the sell list")
    H.assertEq(count.shop, 6, "control: shop 52's six weapons with an element")
    H.assertEq(count.price, 1, "control: Fire Knuckle's price")
    H.assertEq(count.after >= 20, true, "control: the names with an icon after them")
    H.assertEq(count.stale, 1, "control: RegalCutlass in the hand ThunderBlade left")
    H.assertEq(count.colour >= 12, true, "control: the icons' colours, all eight on BG1 and most on BG3")
  end),
})
