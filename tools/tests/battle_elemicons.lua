-- @suite slow
-- battle_elemicons.lua -- an element's icon beside what carries it, in the
-- battle's lists (#591; the rules are in ff6/src/battle/ot6_elemicon.asm).
--
-- Read off the screen's map: the list window's lines in view (BG3, by the
-- scroll of each scanline: H.kitRows.shown), whole rows, letters and colours,
-- against rows built here from the ROM's names and data (H.elem), on every
-- frame a list is up and still, every frame of a scroll among them.
--   RULE spell:  all 54 spells in CELES's list: an element's icon in the dot's
--                place, in its colour; any other spell keeps its dot; Merton's
--                second icon after its name; and the same with 1 and 2 points
--                pending ("Fire 3") and on grey rows;
--   RULE weapon: every weapon with an element in the Item list: its type icon,
--                its name, the element's icon;
--   RULE after:  in every list but Magic, an icon stands in the cell right
--                after a name's last letter, however short the name: no blank
--                between (the Item, Throw, hand and summon windows, the blades,
--                the Blitzes, the Tools' weapon types, the Lores);
--   RULE none:   a weapon without one has none, whatever it casts at random;
--   RULE armour: armour has none;
--   RULE cast:   the Skeans and the Bio Blaster have their attack's;
--   RULE full:   a name that fills its thirteen cells has it in the colon's;
--   RULE row:    the count, a blank, and the kind's name (8 letters at the most, STRAIGHT);
--   RULE scroll: the same on every frame while Up is held through the list;
--   RULE hand:   the hand window, either hand, in the window's edges;
--   RULE throw:  SHADOW's Throw list, as the Item list;
--   RULE esper:  each of the 27 Espers in the summon window;
--   RULE kit:    CELES's blades, SABIN's Blitzes, EDGAR's Tools, CYAN's SwdTechs; a
--                Blitz or a SwdTech without an element has its weapon type's (#592);
--   RULE lore:   STRAGO's Lores, Aqua Rake's two icons;
--   RULE rim:    the Ice and Water icons are the rimmed ones (made for a dark blue on a blue
--                window), and every icon's tile in VRAM is its art;
--   RULE speed:  no frame is dropped there.
-- SYNTHETIC (declared writes): the bag, the spells, the Blitzes, the SwdTechs
-- and the Lores are written in the field before the battle; BP, MP and the monsters' HP are held and the
-- monsters stopped; the hands' and the worn Esper's ids, and for the grey
-- rows each spell's "cannot" bit, are written in battle before their window
-- opens (its draw reads them).
-- Mutants (configure.py): elemspell, elemrandom (the spell a weapon casts read
-- for its element), elemarmour, elemrow (the cell after a name not taken from
-- the row), signblue (Ice's icon under the enemies, unrimmed),
-- elemtool (a tool without its weapon type), kittype (nor a Blitz), elemgap (an icon in the name
-- field's last cell, blanks before it).
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local CELES, SABIN, EDGAR, SHADOW, STRAGO = 6, 5, 4, 3, 7
local MAGIC, ITEM, TOOLS, BLITZ, RUNIC, THROW, LORE = 0x02, 0x01, 0x09, 0x0A, 0x0B, 0x08, 0x0C
local SWDTECH = 0x07
local ST_CMD, ST_ITEM, ST_MAGIC, ST_HAND, ST_ESPER, ST_LORE, ST_KIT, ST_THROW = 5, 0x0A, 0x0E, 0x0C, 0x16, 0x1B, 0x30, 0x2D
local vr, rom = emu.memType.snesVideoRam, emu.memType.snesPrgRom
local WHITE, GREY = 0x21, 0x25
-- the window's colours under the enemies: palette bits by element (fire red, ice light blue, bolt yellow, poison green,
-- wind white, pearl yellow, earth grey, water light blue), spelled out here
local PAL = { [0] = 7, 3, 2, 6, 0, 2, 1, 3 }

local grey
local function keep()
  for s = 0, 3 do
    H.writeByte(0x3E9C + s * 2, 3)
    H.writeWord(0x3C08 + s * 2, 999)
  end
  for i = 1, grey and 54 or 0 do
    local at = 0x208E + grey * 0x13C + i * 4 + 1
    H.writeByte(at, H.readByte(at) | 0x80)
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end

local bad, seen, count = {}, {}, {}
local function wrong(rule, text)
  if not bad[rule] then bad[rule] = {} end
  if #bad[rule] < 4 then H.log("[elemicons] WRONG RULE " .. rule .. ": " .. text) end
  bad[rule][#bad[rule] + 1] = text
end
local function tally(rule, key)
  seen[rule] = seen[rule] or {}
  if not seen[rule][key] then seen[rule][key] = true; count[rule] = (count[rule] or 0) + 1 end
end

-- ---- the rows as they must read ----------------------------------------------------------------------------------
local NAMES = { ItemName = H.sym("ItemName"), ItemTypeName = H.sym("ItemTypeName"), MagicName = H.sym("MagicName"),
  GenjuName = H.sym("GenjuName"), AttackName = H.sym("AttackName") }
local function romName(sym, size, rec)
  local t, base = {}, (NAMES[sym] & 0x3FFFFF) + size * rec
  for k = 0, size - 1 do t[#t + 1] = emu.read(base + k, rom) end
  return t
end
-- a row is 32 words; text(t, col, cells, attr) lays a name, its element glyphs in their colours
local function elemOf(glyph)
  for e = 0, 7 do if emu.read((H.sym("Ot6SignGlyphTbl") & 0x3FFFFF) + e, rom) == glyph then return e end end
end
local function lay(row, col, cells, attr)
  for k, v in ipairs(cells) do
    local e = elemOf(v)
    row[col + k - 1] = v == 0xFF and 0xFF or v | (e and ((attr & 0xE3) | PAL[e] << 2) or attr) << 8
  end
end
local function hexRow(row, a, b)
  local t = {}
  for c = a, b do t[#t + 1] = string.format("%04X", row[c] or 0xFF) end
  return table.concat(t, " ")
end
local function lineWords(base)
  local row = {}
  for c = 0, 31 do
    local w = emu.readWord((base + c) * 2, vr)
    if w & 0xFF == 0xFF or w & 0xFF == 0xEE then w = 0xFF end      -- a blank, whatever its colour
    row[c] = w
  end
  return row
end
local function same(got, want, a, b)
  for c = a, b do if got[c] ~= (want[c] or 0xFF) then return false, c end end
  return true
end
local itemNames, typeNames = {}, {}
local function itemRow(id, qty, attr)
  local row = {}
  local name = itemNames[id]
  if not name then
    name = H.elem.name(romName("ItemName", 13, id), H.elem.item(id), "after")
    itemNames[id] = name
  end
  if id == 0xFF then return row end
  lay(row, 4 + 13, { 0xC1 }, attr)
  lay(row, 4, name, attr)                                 -- (a fourteenth cell is the icon's, over the colon)
  lay(row, 18, { qty >= 10 and 0xB4 + qty // 10 or 0xFF, 0xB4 + qty % 10 }, attr)
  if name[1] ~= 0xFF then
    local k = name[1] - 0xD8
    typeNames[k] = typeNames[k] or romName("ItemTypeName", 8, k)
    lay(row, 21, typeNames[k], attr)
  end
  return row
end
local function letters13(id) return romName("ItemName", 13, id)[13] ~= 0xFF end
local function ruleOfItem(id)
  if H.elem.item(id) == 0 then return (id >= 0x5A and id < 0xA3) and "armour" or "none" end
  if letters13(id) then return "full" end
  return id < 0x5A and "weapon" or "cast"
end
-- the icons after a name: no blank before one.  `first` is the name's own first column (a blade's sword, a tool's
-- wrench and a weapon's type stand there)
local TYPE = {}
for k = 0, 5 do TYPE[emu.read((H.sym("Ot6ClassGlyphTbl") & 0x3FFFFF) + k, rom)] = true end
local function judgeAfter(got, first, last, where)
  local n = 0
  for c = first + 1, last do
    local g = got[c] & 0xFF
    if elemOf(g) or (TYPE[g] and where ~= "hand") then
      n = n + 1
      if got[c - 1] == 0xFF then
        wrong("after", string.format("%s: the icon $%02X at column %d has a blank before it: %s", where, g, c,
          hexRow(got, first, last)))
      end
    end
  end
  if n > 0 then tally("after", where .. hexRow(got, first, last)) end
end

-- one line of an Item or Throw list: id and qty from the game's own list row
local function judgeItem(got, id, qty, where, throw)
  where = where or "Item"
  local attr = WHITE
  for c = 4, 16 do if got[c] ~= 0xFF and not elemOf(got[c] & 0xFF) then attr = got[c] >> 8; break end end
  if attr ~= WHITE and attr ~= GREY then attr = WHITE end
  local want = itemRow(id, qty, attr)
  local ok, c = same(got, want, 0, 29)
  local rule = throw and "throw" or ruleOfItem(id)
  if not ok then
    if c >= 18 and not throw then rule = "row" end
    wrong(rule, string.format("%s: item $%02X (elements %02X): column %d: %s, not %s", where, id, H.elem.item(id), c,
      hexRow(got, 4, 28), hexRow(want, 4, 28)))
  end
  judgeAfter(got, 4, 17, where)
  tally(rule, id)
end

-- ---- the frame's check -------------------------------------------------------------------------------------------
local drops, scrolling = 0, false
local listWas, listSince = nil, 0
local function shownLines(first, judge)
  local lines = H.kitRows.shown()
  if #lines ~= 4 then return false end                     -- a scroll under way: the next check is at its rest
  for i, line in ipairs(lines) do judge(lineWords(H.KIT_LINES[line + 1]), first + i - 1) end
  return true
end
local function check()
  local s = H.readByte(MSTATE)
  local a = H.readByte(ACTOR) & 3
  if s ~= listWas then listWas, listSince = s, H.frame end
  if H.frame - listSince < 8 then return end
  if s == ST_MAGIC then
    local r = H.kitRows.check(0x0E, a)
    if r then wrong("spell", r) end
  end
end

local function frame(pad) keep(); coroutine.yield(pad or {}); check() end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn, gap) for _ = 1, 4 do frame({ [btn] = true }) end idle(gap or 12) end
local function st() return H.readByte(MSTATE) end
local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function pend(s) return H.readByte(0x3E9D + s * 2) end
local function out() return (st() == ST_HAND or st() == ST_ESPER) and "down" or "b" end
local function open(slot, cmd, rest)
  local row
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == cmd then row = r end end
  H.assertEq(row ~= nil, true, string.format("slot %d has the command $%02X", slot, cmd))
  for _ = 1, 20000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= 0x01 then
      if (H.readByte(ACTOR) & 3) ~= slot then press(s == ST_CMD and "x" or out())
      elseif s == rest then idle(20); return
      elseif s == ST_CMD then
        local cur = H.readByte(0x890F + slot) & 3
        press(cur == row and "a" or cur < row and "down" or "up")
      else press(out()) end
    else frame({}) end
  end
  error(string.format("the list $%02X never came up (state $%02X)", cmd, st()), 0)
end
local function close() for _ = 1, 20 do if st() == ST_CMD then return end press(out()) end end

-- ---- the lists ---------------------------------------------------------------------------------------------------
-- a Magic window's four rows against the caster's cells: names, icons, colours
local function judgeSpells(slot, tag)
  local top, base = H.readByte(0x8913 + slot), 0x208E + slot * 0x13C
  shownLines(top, function(got, row)
    local want, ids = {}, {}
    for k = 0, 1 do                                         -- two to a row
      local at = base + (1 + 2 * row + k) * 4
      local id = 2 * row + k < 54 and H.readByte(at) or 0xFF
      if id ~= 0xFF then
        local n = pend(slot)
        for f = 0, 7 do                                     -- the boosted tier's name
          local fold = (H.sym("Ot6FoldTbl") & 0x3FFFFF) + 3 * f
          if n > 0 and emu.read(fold, rom) == id then id = emu.read(fold + math.min(n, 2), rom); break end
        end
        local attr = got[(k == 0 and 3 or 12) + 1] >> 8
        if attr ~= GREY then attr = WHITE end
        local name = H.elem.name(romName("MagicName", 7, id), H.elem.attack(id), "dot")
        lay(want, k == 0 and 3 or 12, name, attr)
        ids[#ids + 1] = { id, attr }
      end
    end
    local ok, c = same(got, want, 0, 28)
    if not ok then
      wrong("spell", string.format("%s, row %d, column %d: %s, not %s", tag, row, c, hexRow(got, 3, 19),
        hexRow(want, 3, 19)))
    end
    for _, v in ipairs(ids) do tally("spell", v[1]); tally("spell " .. (v[2] == GREY and "grey" or "white"), v[1]) end
  end)
end
local function walkMagic(slot, tag)
  open(slot, MAGIC, ST_MAGIC)
  local last = -1
  for _ = 1, 40 do
    judgeSpells(slot, tag)
    local at = H.readByte(0x8913 + slot) * 8 + H.readByte(0x891B + slot)
    if at == last then break end
    last = at
    press("down", 20)
  end
end
-- back on Cure (or the order's first spell): a spell whose boost buys a tier takes the point
local function topSpell(slot)
  for _ = 1, 60 do
    if H.readByte(0x8913 + slot) == 0 and H.readByte(0x891B + slot) == 0 then return end
    press("up", 8)
  end
end
local function boostTo(slot, n)
  for _ = 1, 8 do
    if pend(slot) == n then idle(12); return end
    press(pend(slot) < n and "r" or "l")
  end
  H.assertEq(pend(slot), n, "the boost is raised to " .. n)
end

-- an Item list, held down from the top; every frame it rests its four rows are read
local function bagRow(row) local at = 0x2686 + 5 * row; return H.readByte(at), H.readByte(at + 3) end
local function walkItems(slot, want)
  open(slot, ITEM, ST_ITEM)
  for _ = 1, 300 do
    shownLines(H.readByte(0x8947 + slot), function(got, row) judgeItem(got, bagRow(row)) end)
    local left = 0
    for id in pairs(want) do if not (seen[ruleOfItem(id)] or {})[id] then left = left + 1 end end
    if left == 0 then break end
    press("down", 10)
  end
  -- back up with Up held: on each of those frames, a scroll's own among them, the lines in view are rows of the bag in
  -- order, icons and all, from the scroll's row or a neighbour (BG3 moves a frame after the scroll is taken)
  local frames, lines = 0, 0
  for _ = 1, 3000 do
    scrolling = true
    frame({ up = true })
    scrolling = false
    local top, shown, fits = H.readByte(0x8947 + slot), H.kitRows.shown(), false
    if top == 0 then break end
    local got = {}
    for i, line in ipairs(shown) do got[i] = lineWords(H.KIT_LINES[line + 1]) end
    for base = math.max(0, top - 1), top + 1 do
      local all = true
      for i = 1, #got do
        local id, qty = bagRow(base + i - 1)
        all = all and (same(got[i], itemRow(id, qty, GREY), 0, 29) or same(got[i], itemRow(id, qty, WHITE), 0, 29))
        if not all then break end
      end
      fits = fits or all
    end
    frames, lines = frames + 1, lines + #got
    if not fits then
      wrong("scroll", string.format("scrolling, at row %d: the first line is %s", top, hexRow(got[1], 4, 28)))
    end
  end
  H.log(string.format("[elemicons] Up held through the Item list: %d frames, %d lines read", frames, lines))
  H.assertEq(frames > 300, true, "control: the list scrolled")
  for id in pairs(want) do
    H.assertEq(((seen[ruleOfItem(id)] or {})[id] or (seen.row or {})[id]) ~= nil, true,
      string.format("control: item $%02X was in view in the list", id))
  end
end

local function walk1()
  local ce, sa, ed = seatOf(CELES), seatOf(SABIN), seatOf(EDGAR)
  H.assertEq(ce ~= nil and sa ~= nil and ed ~= nil, true, "CELES, SABIN and EDGAR are seated (gen_wor_tomb_b1_hunt)")
  -- the tiles: each icon's art in its cell, Ice's and Water's the rimmed
  H.glyphCanary()
  for e = 0, 7 do
    local g = emu.read((H.sym("Ot6SignGlyphTbl") & 0x3FFFFF) + e, rom)
    local art = (e == 1 or e == 7) and (H.sym("Ot6PlateGlyphs") & 0x3FFFFF) + 16 * (e == 1 and 8 or 9)
      or (H.sym("Ot6FontIcons") & 0x3FFFFF) + 16 * e
    for k = 0, 15 do
      if emu.read(0xB000 + g * 16 + k, vr) ~= emu.read(art + k, rom) then
        wrong("rim", string.format("element %d's list icon is cell $%02X, whose tile is not its %s art", e, g,
          (e == 1 or e == 7) and "rimmed" or "own"))
        break
      end
    end
    tally("rim", e)
  end
  -- CELES's Magic: every spell, then boosted, then with no MP to pay
  walkMagic(ce, "54 spells")
  for n = 1, 2 do topSpell(ce); boostTo(ce, n); walkMagic(ce, n .. " point(s)") end
  H.screenshot("elemicons_spells")
  topSpell(ce); boostTo(ce, 0)
  close()
  grey = ce; idle(8)                                       -- (each cell's "cannot" bit, which the MP check sets)
  open(ce, MAGIC, ST_MAGIC); topSpell(ce)
  walkMagic(ce, "grey")
  H.screenshot("elemicons_spells_grey")
  close()
  grey = nil; idle(30)
  -- the bag
  local want = {}
  for id = 0, 0xAF do want[id] = true end
  walkItems(ce, want)
  H.screenshot("elemicons_items")
  close()
  -- the hand window: an icon after the name in either hand, a full name in both
  local pairsOf = { { 0x0F, 0x57 }, { 0x57, 0x0F }, { 0x55, 0x11 }, { 0x1A, 0x55 }, { 0x21, 0x5A } }
  local eq = (H.sym("CharEquipPtrs") & 0x3FFFFF)
  for _, p in ipairs(pairsOf) do
    open(ce, ITEM, ST_ITEM)
    local at = emu.read(eq + ce, rom)
    local r0, l0 = H.readByte(0x2B86 + at), H.readByte(0x2B9A + at)
    H.writeByte(0x2B86 + at, p[1]); H.writeByte(0x2B9A + at, p[2])
    for _ = 1, 300 do
      if st() == ST_HAND then break end
      press("up")
    end
    idle(30)
    local row = {}
    lay(row, 2, H.elem.name(romName("ItemName", 13, p[1]), H.elem.item(p[1]), "after"), WHITE)
    lay(row, 16, H.elem.name(romName("ItemName", 13, p[2]), H.elem.item(p[2]), "after"), WHITE)
    local got = lineWords(0x7E60)
    local ok, c = same(got, row, 0, 29)
    if not ok then
      wrong("hand", string.format("$%02X and $%02X: column %d: %s, not %s", p[1], p[2], c, hexRow(got, 2, 29),
        hexRow(row, 2, 29)))
    end
    judgeAfter(got, 2, 29, "hand")
    tally("hand", p[1] * 256 + p[2])
    H.screenshot(string.format("elemicons_hand_%02X_%02X", p[1], p[2]))
    press("down"); close()
    H.writeByte(0x2B86 + at, r0); H.writeByte(0x2B9A + at, l0)
  end
  -- the kits: the window's rows against the names with their icons (H.kitRows.names)
  -- (SwdTech, DECLARED: CYAN is not here, so SABIN is given his command, every tech learned)
  for _, k in ipairs({ { ce, RUNIC, "blades" }, { sa, BLITZ, "blitz" }, { ed, TOOLS, "tools" }, { sa, SWDTECH, "swdtech" } }) do
    if k[2] == SWDTECH then
      for r = 0, 3 do
        if H.readByte(0x202E + sa * 12 + r * 3) == BLITZ then H.writeByte(0x202E + sa * 12 + r * 3, SWDTECH) end
      end
    end
    open(k[1], k[2], ST_KIT)
    local lastRow = -1
    for _ = 1, 16 do
      idle(10)
      local r = H.kitRows.check(H.readByte(0x6168), k[1])
      if r then wrong("kit", k[3] .. ": " .. r) end
      for _, line in ipairs(H.kitRows.shown()) do judgeAfter(lineWords(H.KIT_LINES[line + 1]), 3, 19, k[3]) end
      local mode = H.readByte(0x6168)
      for i = 0, 7 do
        local id = H.readByte(0x4005 + 3 * i)
        if id ~= 0xFF then
          local bits = mode == 0 and H.elem.item(id) or mode == 7 and (id >= 0xD1 and id <= 0xD8 and 1 or 0)
            or H.elem.attack(id)
          if bits ~= 0 then tally("kit", k[3] .. id) end
          if bits == 0 and (mode == 1 or mode == 2) and H.elem.typeGlyph(id) then tally("kit type", id) end
        end
      end
      local at = H.readByte(0x895F + k[1]) * 8 + H.readByte(0x8967 + k[1])
      if at == lastRow then break end
      lastRow = at
      press("down")
    end
    H.screenshot("elemicons_" .. k[3])
    close()
  end
  -- each Esper in EDGAR's summon window
  local cell = 0x208E + ed * 0x13C
  local own = H.readByte(cell)
  for esper = 0, 26 do
    open(ed, MAGIC, ST_MAGIC)
    H.writeByte(cell, esper)
    for _ = 1, 100 do
      if st() == ST_ESPER then break end
      press("up")
    end
    idle(20)
    local row = {}
    lay(row, 9, H.elem.name(romName("GenjuName", 8, esper), H.elem.attack(0x36 + esper), "after"), WHITE)
    local got = lineWords(0x7BA0)
    local ok, c = same(got, row, 9, 20)
    local attr = got[9] >> 8
    if not ok and attr == GREY then
      row = {}
      lay(row, 9, H.elem.name(romName("GenjuName", 8, esper), H.elem.attack(0x36 + esper), "after"), GREY)
      ok, c = same(got, row, 9, 20)
    end
    -- the price behind it: its last digit where the row puts it
    if ok and not (got[26] & 0xFF >= 0xB4 and got[26] & 0xFF <= 0xBD) then ok, c = false, 26 end
    if not ok then
      wrong("esper", string.format("%d: column %d: %s, not %s", esper, c, hexRow(got, 9, 28), hexRow(row, 9, 28)))
    end
    judgeAfter(got, 9, 20, "esper")
    tally("esper", esper)
    if esper == 10 or esper == 14 then H.screenshot("elemicons_esper_" .. esper) end
    press("down"); close()
  end
  H.writeByte(cell, own)
end

-- SHADOW's Throw list
local function walk2()
  local sh = seatOf(SHADOW)
  H.assertEq(sh ~= nil, true, "SHADOW is seated (gen_wor_kt_gauntlet's third party)")
  open(sh, THROW, ST_THROW)
  local last = -1
  for _ = 1, 60 do
    local top = H.readByte(0x8953 + sh)
    shownLines(top, function(got, row)
      local at = 0x4005 + 3 * row
      judgeItem(got, H.readByte(at), H.readByte(at + 1), "Throw", true)
    end)
    local at = top * 8 + H.readByte(0x895B + sh)
    if at == last then break end
    last = at
    press("down", 16)
  end
  H.screenshot("elemicons_throw")
  close()
end

-- STRAGO's Lores
local function walk3()
  local s = seatOf(STRAGO)
  H.assertEq(s ~= nil, true, "STRAGO is seated (gen_wob_esper_mtn_hunt)")
  open(s, LORE, ST_LORE)
  local last = nil
  for _ = 1, 12 do
    for _, line in ipairs(H.kitRows.shown()) do
      local got = lineWords(H.KIT_LINES[line + 1])
      for id = 0, 23 do
        local name, hit = romName("AttackName", 10, 58 + id), true
        for k = 1, 10 do
          local g = got[2 + k] & 0xFF
          if name[k] ~= g and not (name[k] == 0xFF and elemOf(g)) then hit = false; break end
        end
        if hit then
          H.elem.name(name, H.elem.attack(0x8B + id), "after")
          judgeAfter(got, 3, 19, "lore")
          local row, attr = {}, got[3] >> 8
          lay(row, 3, name, attr == GREY and GREY or WHITE)
          local ok, c = same(got, row, 3, 14)
          if not ok then
            wrong("lore", string.format("Lore %d: column %d: %s, not %s", id, c, hexRow(got, 3, 14), hexRow(row, 3, 14)))
          end
          tally("lore", id)
        end
      end
    end
    local at = H.frame
    if last == at then break end
    last = at
    press("down")
  end
  H.screenshot("elemicons_lore")
  close()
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
-- the bag: the items given, one of each but the first, and nothing else (DECLARED)
local function bag(list)
  for i = 0, 255 do
    local id = list[i + 1]
    H.writeByte(0x1869 + i, id or 0xFF); H.writeByte(0x1969 + i, id and (i == 0 and 12 or 1 + i % 20) or 0)
  end
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 400000 }, {
  H.waitFrames(20),
  H.call(function()                                        -- a dropped frame (battle_framerate's reading at BattleNMI)
    local nmi = H.sym("BattleNMI")
    emu.addMemoryCallback(function()
      if scrolling and (H.readByte(0x46) ~= 0 or H.readByte(0x47) == 0) then drops = drops + 1 end
    end, emu.callbackType.exec, nmi, nmi)
  end),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    for id = 0, 53 do H.writeByte(0x1A6E + 54 * CELES + id, 0xFF) end
    H.writeByte(0x1CF7, 0xFF); H.writeByte(0x1D28, 0xFF)
    local t = {}
    for id = 0, 0xAF do t[#t + 1] = id end
    bag(t)
  end),
  H.paceToEncounter("tomb", 0),
  run(walk1, "the lists read"),
  H.loadState("build/states/wor_kt_gauntlet.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("gauntlet", 0),
  run(walk2, "the Throw list read"),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.call(function()                                        -- CleanSweep, Aqua Rake, Aero, L? Pearl and two more
    H.writeByte(0x1D29, 0x1D); H.writeByte(0x1D2A, 0x21); H.writeByte(0x1D2B, 0)
    for i, id in ipairs({ 2, 4, 13, 0, 8 }) do H.writeByte(0x1E27 + i - 1, id + 1) end
  end),
  H.paceToEncounter("esper mountain", 0),
  run(walk3, "the Lore list read"),
  H.call(function()
    local t = {}
    for r, n in pairs(count) do t[#t + 1] = r .. " " .. n end
    table.sort(t)
    H.log("[elemicons] read: " .. table.concat(t, ", "))
    for _, r in ipairs({ "rim", "after", "row", "spell", "armour", "none", "weapon", "cast", "full", "hand", "kit", "esper",
        "throw", "lore", "scroll" }) do
      local b = bad[r]
      H.assertEq(b and string.format("RULE %s: %s", r, b[1]) or "none", "none",
        string.format("RULE %s (%d wrong)", r, b and #b or 0))
    end
    H.log("[elemicons] frames dropped while the Item list scrolled: " .. drops)
    H.assertEq(drops, 0, "RULE speed: no frame is dropped while the Item list scrolls")
    H.assertEq(count.spell, 54, "control: every spell was read")
    H.assertEq((count["spell grey"] or 0) >= 54, true, "control: every spell was read on a grey row")
    H.assertEq(count.weapon + count.full, 20, "control: the weapons with an element")
    H.assertEq(count.full, 2, "control: ThunderBlade and Fire Knuckle fill their field")
    H.assertEq(count.cast, 4, "control: three Skeans and the Bio Blaster")
    H.assertEq(count.armour, 0x49, "control: the armour")
    H.assertEq(count.esper, 27, "control: the Espers")
    H.assertEq(count.hand, 5, "control: the hand window")
    H.assertEq(count.after >= 40, true, "control: the names with an icon after them")
    H.assertEq(count.lore >= 4, true, "control: the Lores")
    H.assertEq(count.throw >= 8, true, "control: the Throw list")
    H.assertEq(count.kit >= 7, true, "control: blades, Blitzes, Tools and SwdTechs with an element")
    H.assertEq((count["kit type"] or 0) >= 5, true, "control: Blitzes and SwdTechs with a weapon type and no element")
  end),
})
