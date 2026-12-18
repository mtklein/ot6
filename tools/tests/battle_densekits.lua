-- @suite slow
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_densekits.lua -- MOG's Dance list and LOCKE's thief list are packed
-- (#541's sequel): each lists exactly what its owner knows, from the top,
-- with no blank cell in the middle, and neither cursor rests past the last
-- entry.
--
-- Played from water-rondo-v1 (cold Continue on the Blackjack's tile outside
-- Nikeah: LOCKE, EDGAR, SABIN and MOG): the party walks into a world-map
-- encounter.  There MOG knows three dances of eight (Wind Song, Water Rondo,
-- Dusk Requiem: vanilla cells 0, 5 and 6), and LOCKE five rows of eight
-- (Steal, Filch, Bestow and Mug down the left, Trickshot at the top of the
-- right).  EDGAR and SABIN pass their turns (X).
--
-- What is asserted:
--   * the Dance list ($267E, the window's own cells) is the dances known,
--     in id order, then empty; the window shows one dance per line, in
--     Lore's look (#573), and its side window says the highlighted dance's
--     price (H.kitListWatch, every frame the list rests open);
--   * the thief list ($4005, the tools shell's cells) is the learned rows in
--     the table's order, down the left column and then the right, then
--     empty (the at-join three, then the story's rows as their event
--     switches say);
--   * on every listed entry of either window (one column each since #573),
--     each of Right and Down lands on the next entry, and on the last entry
--     at the list's end; every frame either window is up, the cursor is on a
--     listed cell;
--   * the window's open moves a remembered cursor that points past a
--     shorter list onto its last entry before the window's first frame
--     (the open clamp; see the two synthetic arms);
--   * A on the Dance list's last cell stages that dance ($7A85) or buzzes;
--   * RULE thief-scroll: a list that shrank under a scrolled window opens
--     scrolled no further than its end (no blank row; mutant thiefscroll);
--   * RULE dance-raise: R in the seven-dance list is priced for the dance
--     under the cursor (refused one MP short of its raised price, taken at
--     the price) on the third, the last and the sixth with the list
--     scrolled (mutant danceraise: vanilla's row * 2 + column cell).
-- Two SYNTHETIC arms (declared writes, state_write_waivers.txt): the story
-- never takes a row back, so LOCKE's list cannot lose a middle row or shrink
-- under his cursor in play.  With the thief list closed and its cursor on
-- Trickshot, Mug's event switch ($001E) is cleared: the list reopens as
-- Steal, Filch, Bestow, Trickshot down the left, the right column empty, and
-- the cursor (Trickshot's old cell, now past the end) is on Trickshot's new
-- one from the first frame.  MOG's Dance cursor is written past the list
-- (scroll 4, row 3: entry 7) before his window reopens: it opens on his last
-- dance.
-- Mutants (build/attempts/wt/v046-dense-2/): the ROM before the change, a
-- vanilla dance loop, the clamp returning at once, the open clamps removed.
local H = dofile("tools/tests/lib/ot6.lua")

local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_TRANS, ST_DANCE, ST_TOOLS = 0x05, 0x01, 0x21, 0x30
local CMD_STEAL, CMD_DANCE = 0x05, 0x13
local LOCKE, MOG = 0x01, 0x0A
local DLIST, DCOL, DROW = 0x267E, 0x8937, 0x893B
local TLIST, TCOL, TROW = 0x4005, 0x8963, 0x8967
local KITMODE = 0x6168                  -- w7e6168: 3 = the thief list
local STAGED = 0x7A85
local L = { STEAL = 0x56, FILCH = 0x57, BESTOW = 0x58, MUG = 0xE0, TRICK = 0xE1, DIS = 0xE2, APP = 0xE3,
  MARK = 0xE4 }
local THIEF_ORDER = { L.STEAL, L.FILCH, L.BESTOW, L.MUG, L.TRICK, L.DIS, L.APP, L.MARK }
local MUG_SW = 0x001E
local DANCENAME = H.sym("DanceName") & 0x3FFFFF

local function st() return H.readByte(MSTATE) end
local function hx(t)
  local s = {}
  for _, v in ipairs(t) do s[#s + 1] = string.format("%02x", v) end
  return table.concat(s, " ")
end
local function slotOf(actor)
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == actor then return s end end
  return nil
end
local function cmdRow(slot, cmd)
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == cmd then return r end end
  return nil
end

-- the lists, expected from the save's own sources and read from the cells
local function expectedDances()
  local out, mask = {}, H.readByte(0x1D4C)
  for id = 0, 7 do if (mask >> id) & 1 == 1 then out[#out + 1] = id end end
  return out
end
-- the thief cells: the k-th learned row at cell k (one entry per row, #573)
local function expectedThief()
  local cells, k = {}, 0
  for _, id in ipairs(THIEF_ORDER) do
    if H.lockeKnows(id) then cells[k] = id; k = k + 1 end
  end
  return cells, k
end
local function danceCells()
  local t = {}
  for i = 0, 7 do t[#t + 1] = H.readByte(DLIST + i) end
  return t
end
local function thiefCells()
  local t = {}
  for i = 0, 7 do t[#t + 1] = H.readByte(TLIST + i * 3) end
  return t
end

-- per list: the cursor cells, the cell's entry, and the reading order (the
-- index of a cell in the list's order, and back)
local KIND = {
  dance = { st = ST_DANCE, cmd = CMD_DANCE, col = DCOL, row = DROW,   -- DCOL: the scroll since #573
    entry = function(cell) return H.readByte(DLIST + cell) end,
    index = function(col, row) return col + row end,
    cellOf = function(i) return i end, oneCol = true,
    at = H.danceEntry, step = H.danceStep },
  thief = { st = ST_TOOLS, cmd = CMD_STEAL, col = TCOL, row = TROW,
    entry = function(cell) return H.readByte(TLIST + cell * 3) end,
    index = function(col, row) return row end,       -- one column since #573
    cellOf = function(i) return i end, oneCol = true,
    at = H.kitEntry, step = H.kitStep },
}
local function up(k)
  return st() == k.st and (k ~= KIND.thief or H.readByte(KITMODE) == 3)
end
local function cursor(k, slot)
  if k.oneCol then local e = k.at(slot); return 0, e, e end
  local col, row = H.readByte(k.col + slot), H.readByte(k.row + slot)
  return col, row, row * 2 + col
end

-- ---------------------------------------------------------------- VRAM text
local VR = emu.memType.snesVideoRam
local LINES = { 0x7C20, 0x7C60, 0x7CA0, 0x7CE0, 0x7D20 }
local function lineBytes(line)
  local t = {}
  for c = 0, 31 do t[#t + 1] = emu.read((line + c) * 2, VR) end
  return t
end
local function findOn(bytes, pat)
  for c = 1, #bytes - #pat + 1 do
    local ok = true
    for j = 1, #pat do if bytes[c + j - 1] ~= pat[j] then ok = false; break end end
    if ok then return c end
  end
  return nil
end
local function danceName6(id)
  local t = {}
  for j = 0, 5 do t[#t + 1] = H.readRomByte(DANCENAME + 12 * id + j) end
  return t
end
-- dance `id` is shown on a line of the Dance window by itself (one dance a
-- row since #573), its name from column 3 (Lore's: the cursor's three
-- columns before it)
local function danceLineShown(id, known)
  for _, line in ipairs(LINES) do
    local b = lineBytes(line)
    local c = findOn(b, danceName6(id))
    if c then
      local other = false
      for _, o in ipairs(known) do
        if o ~= id and findOn(b, danceName6(o)) then other = true end
      end
      return not other and c - 1 == 3
    end
  end
  return false
end

-- ------------------------------------------------ the every-frame watch
-- while either window is up, the cursor is on a listed cell
local watch = { frames = 0, bad = 0, first = nil }
local function watchFrame()
  for name, k in pairs(KIND) do
    if up(k) and H.readByte(MENU) ~= 0 then
      local slot = H.readByte(ACTOR) & 3
      local col, row, cell = cursor(k, slot)
      local any = k.entry(k.cellOf(0)) ~= 0xFF
      watch.frames = watch.frames + 1
      if any and k.entry(cell) == 0xFF then
        watch.bad = watch.bad + 1
        watch.first = watch.first or string.format("f%d %s slot %d at col %d row %d (cell %d, empty)", H.frame,
          name, slot, col, row, cell)
      end
    end
  end
end

-- Each monster's HP is held at 30,000 (DECLARED): a member who acts unasked or counters wins the battle
-- under the walk, and the game closes the list it was reading (shifts 5 and 22, build/attempts/wt/v058-tests/dk_dbg/:
-- $7BCB told the window to close, no command of the party's queued).
emu.addEventCallback(function()
  if not H.battleActive() then return end
  for e = 8, 18, 2 do
    local hp = H.readWord(0x3BF4 + e)
    if (H.readByte(0x3AA0 + e) & 1) == 1 and hp > 0 and hp < 30000 then H.writeWord(0x3BF4 + e, 30000) end
  end
end, emu.eventType.endFrame)

-- ------------------------------------------------------- the walk (coroutine)
local function frame(pad) coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn) for _ = 1, 4 do frame({ [btn] = true }) end idle(10) end
-- R and L: held until the battle loop has read them (OT6_LASTLR), as it reads
-- them once a pass, and a pass that loads an ally's or a monster's animation
-- takes up to seven frames: a four-frame press fell inside one
-- a Down or Up that should move the cursor: pressed again when nothing moved (a four-frame press can fall inside such a
-- pass, shift 5's did: build/attempts/wt/v058-tests/mpline_grid2/), so where it lands is the one press the list read
local function pressMove(btn, read)
  local was = read()
  for _ = 1, 3 do
    press(btn)
    if read() ~= was then return end
    H.log("[densekits] a " .. btn .. " press moved nothing: pressed again")
  end
end
local LASTLR, LRHEAD, LRTAIL = H.sym("OT6_LASTLR") & 0xFFFF, H.sym("OT6_LRHEAD") & 0xFFFF, H.sym("OT6_LRTAIL") & 0xFFFF
local function pressLR(btn)
  local bit, n = btn == "r" and 0x10 or 0x20, 0
  repeat frame({ [btn] = true }); n = n + 1 until (H.readByte(LASTLR) & bit) ~= 0 or n == 60
  H.assertEq((H.readByte(LASTLR) & bit) ~= 0, true, "control: the battle loop read " .. btn:upper())
  -- (the press is seen each frame; the battle loop moves the point when it comes round, OT6_LRTAIL)
  repeat frame({}); n = n + 1 until ((H.readByte(LASTLR) & bit) == 0 and H.readByte(LRHEAD) == H.readByte(LRTAIL)) or n == 120
  idle(10)
end

-- bring up `slot`'s window for `k`; other members pass their turns
local function openWindow(k, slot, tag, onFirst)
  local row = cmdRow(slot, k.cmd)
  H.assertEq(row ~= nil, true, string.format("%s: slot %d's command list has command $%02X", tag, slot, k.cmd))
  for _ = 1, 20000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= ST_TRANS then
      local act = H.readByte(ACTOR) & 3
      if act ~= slot then
        press(s == ST_CMD and "x" or "b")
      elseif up(k) then
        if onFirst then onFirst() end
        idle(30)
        return
      elseif s == ST_CMD then
        local cur = H.readByte(0x890F + slot) & 3
        if cur == row then
          -- A, then wait frame by frame for the window (onFirst reads its
          -- first frame)
          for _ = 1, 4 do frame({ a = true }) end
          for _ = 1, 60 do
            if up(k) then break end
            frame({})
          end
        else
          press(cur < row and "down" or "up")
        end
      else
        press("b")
      end
    else
      frame({})
    end
  end
  error(tag .. ": the window never came up", 0)
end
local function closeWindow(k)
  for _ = 1, 40 do
    if not up(k) then return end
    press("b")
  end
end

-- steer the cursor onto cell `want`, along the list's own order: the row
-- first in a list read across the rows (the Dance list), the column first in
-- one read down the columns (the thief list), so no step crosses an empty
-- cell short of the target (a step onto one lands on the last entry)
local function steerTo(k, slot, want, tag)
  if k.oneCol then
    for _ = 1, 24 do
      local step = k.step(slot, want)
      if not step then return end
      press(step)
    end
    H.assertEq(k.at(slot), want, tag .. ": the cursor reaches entry " .. want)
    return
  end
  local rowsFirst = k == KIND.dance
  for _ = 1, 24 do
    local col, row = cursor(k, slot)
    if col == want % 2 and row == want // 2 then return end
    if (rowsFirst and row ~= want // 2) or (not rowsFirst and col == want % 2) then
      press(row < want // 2 and "down" or "up")
    else
      press(col < want % 2 and "right" or "left")
    end
  end
  local col, row = cursor(k, slot)
  H.assertEq(row * 2 + col, want, tag .. ": the cursor reaches cell " .. want)
end

-- where vanilla's GetCursorInput takes a press: Right steps across a row and
-- wraps to the next one's left; Down steps down; the bottom row goes nowhere
local function vanillaMove(col, row, btn)
  if btn == "right" then
    if col == 0 then return 1, row end
    if row == 3 then return nil end
    return 0, row + 1
  end
  if row == 3 then return nil end
  return col, row + 1
end

-- every listed cell: its entry, then Right and Down from it
local function walkMoves(k, slot, want, n, tag)
  local last = k.cellOf(n - 1)
  for i = 0, n - 1 do
    local cell = k.cellOf(i)
    for _, btn in ipairs({ "right", "down" }) do
      steerTo(k, slot, cell, tag)
      H.assertEq(k.entry(cell), want[cell], string.format("%s: cell %d (entry %d) holds $%02X", tag, cell, i,
        want[cell]))
      local vc, vr = vanillaMove(cell % 2, cell // 2, btn)
      press(btn)
      local col, row, now = cursor(k, slot)
      if k.oneCol then
        -- one column (#573): Right steps as Down (Item's list's way), and
        -- past the last entry the cursor rests on the last
        vc = nil
        H.assertEq(now, math.min(cell + 1, n - 1), string.format("%s: %s from entry %d lands on entry %d",
          tag, btn, cell, math.min(cell + 1, n - 1)))
      end
      H.assertEq(k.entry(now) ~= 0xFF, true, string.format("%s: %s from cell %d lands on a listed cell (col %d row %d)",
        tag, btn, cell, col, row))
      if vc ~= nil and k.entry(vr * 2 + vc) == 0xFF then
        H.assertEq(now, last, string.format("%s: %s from cell %d, onto empty cell %d, rests on the last entry "
          .. "(cell %d)", tag, btn, cell, vr * 2 + vc, last))
      elseif vc ~= nil then
        H.assertEq(now, vr * 2 + vc, string.format("%s: %s from cell %d lands on cell %d", tag, btn, cell, vr * 2 + vc))
      end
    end
  end
end

local function checkCells(got, want, what)
  local exp = {}
  for i = 0, 7 do exp[#exp + 1] = want[i] or 0xFF end
  H.log(string.format("[densekits] %s: cells %s", what, hx(got)))
  H.assertEq(hx(got), hx(exp), what .. ": the list's cells are the expected entries, packed, then empty")
end

local function thiefArm(slot)
  local k = KIND.thief
  local want, n = expectedThief()
  H.log(string.format("[densekits] LOCKE (slot %d) knows %d rows", slot, n))
  openWindow(k, slot, "thief")
  checkCells(thiefCells(), want, "thief")
  H.screenshot("battle_densekits_thief")
  walkMoves(k, slot, want, n, "thief")
  -- leave the cursor on the last row, then close the list
  steerTo(k, slot, k.cellOf(n - 1), "thief")
  local keepCol, keepRow = cursor(k, slot)
  closeWindow(k)
  -- SYNTHETIC: Mug's switch cleared, so the list loses a middle row (the
  -- story never does this; the reopen's packing and open clamp are the
  -- mechanism under test)
  H.assertEq(H.lockeKnows(L.MUG), true, "the synthetic arm needs Mug learned (its switch set)")
  H.assertEq(n >= 5, true, "the synthetic arm needs a row after Mug, so Mug is a middle row")
  local a = 0x1E80 + (MUG_SW >> 3)
  H.writeByte(a, H.readByte(a) & ~(1 << (MUG_SW & 7)) & 0xFF)
  local want2, n2 = expectedThief()
  H.assertEq(n2, n - 1, "Mug's switch cleared: one row fewer")
  local firstCol, firstRow, firstScroll
  local keepScroll = H.readByte(0x895F + slot)
  openWindow(k, slot, "thief, Mug cleared", function()
    firstCol, firstRow = cursor(k, slot)
    firstScroll = H.readByte(0x895F + slot)
  end)
  checkCells(thiefCells(), want2, "thief, Mug cleared")
  H.screenshot("battle_densekits_thief_mugless")
  local lastCell = k.cellOf(n2 - 1)
  H.log(string.format("[densekits] thief reopened: the cursor left at col %d row %d (index %d of %d); first "
    .. "frame col %d row %d", keepCol, keepRow, k.index(keepCol, keepRow), n2, firstCol, firstRow))
  H.assertEq(k.index(keepCol, keepRow) >= n2, true,
    "the remembered cursor points past the shorter list (the open clamp's precondition)")
  H.assertEq(k.index(firstCol, firstRow), lastCell, string.format("the reopened list's first frame has the cursor on "
    .. "its last row (cell %d), not the remembered col %d row %d", lastCell, keepCol, keepRow))
  -- the list shrank under a scrolled window (LOCKE's five rows scroll once to
  -- show the last; four need none): the open pulls the scroll back, so no
  -- row of the window is blank (v0.55 RC review: Ot6ThiefClamp moved the
  -- cursor only)
  H.log(string.format("[densekits] thief reopened: scroll %d when closed, %d on the first frame (%d rows listed)",
    keepScroll, firstScroll, n2))
  H.assertEq(firstScroll, math.max(0, n2 - 4), string.format("RULE thief-scroll: the shrunk list (%d rows) opens "
    .. "scrolled no further than its end (scroll %d), no blank row", n2, math.max(0, n2 - 4)))
  walkMoves(k, slot, want2, n2, "thief, Mug cleared")
  closeWindow(k)
end

local function danceArm(slot)
  local k = KIND.dance
  local ids = expectedDances()
  local want, n = {}, #ids
  for i, id in ipairs(ids) do want[i - 1] = id end
  H.log(string.format("[densekits] MOG (slot %d) knows %d dances: %s", slot, n, hx(ids)))
  H.assertEq(n >= 2 and n <= 7, true, "MOG knows some dances, not all eight (a list that can have a gap)")
  local gap = false
  for i, id in ipairs(ids) do if id ~= i - 1 then gap = true end end
  H.assertEq(gap, true, "MOG's dances are not 0..n-1 (vanilla's cells would show a gap)")
  openWindow(k, slot, "dance")
  checkCells(danceCells(), want, "dance")
  for r = 0, math.min(n, 4) - 1 do
    H.assertEq(danceLineShown(want[r], ids), true, string.format("dance: the window shows dance %d alone on a line, "
      .. "from column 3", want[r]))
  end
  H.screenshot("battle_densekits_dance")
  walkMoves(k, slot, want, n, "dance")
  closeWindow(k)
  -- SYNTHETIC: the cursor written past the list (scroll 4, row 3: entry 7)
  -- before the window reopens
  H.writeByte(DCOL + slot, 4)
  H.writeByte(DROW + slot, 3)
  local first
  openWindow(k, slot, "dance, cursor past the list", function()
    first = H.danceEntry(slot)
  end)
  H.assertEq(first, n - 1, string.format("the reopened Dance list's first frame has the cursor on its last dance "
    .. "(entry %d), not entry 7 (got %d)", n - 1, first))
  closeWindow(k)
  -- SYNTHETIC (#573): the scroll.  MOG knows three dances here, which fit
  -- the window's four rows; the list's cells are written to seven dances
  -- (0-6, then empty) before the window reopens, and the walk goes down to
  -- the last and back up: Down at the last row scrolls one dance into view
  -- while dances lie below, the list never scrolls past its end (scroll 3:
  -- dances 3-6 shown), Up at the first row scrolls back, and every frame the
  -- side window's price is the highlighted dance's (H.kitListWatch).  The
  -- cells are put back, and the cursor on the last real dance, before A.
  local keep = danceCells()
  for i = 0, 7 do H.writeByte(DLIST + i, i < 7 and i or 0xFF) end
  H.writeByte(DCOL + slot, 0)
  H.writeByte(DROW + slot, 0)
  openWindow(k, slot, "dance, seven listed")
  local maxScroll = 0
  for e = 1, 6 do
    pressMove("down", function() return H.danceEntry(slot) end)
    H.assertEq(H.danceEntry(slot), e, string.format("dance, seven listed: Down lands on entry %d", e))
    maxScroll = math.max(maxScroll, H.readByte(DCOL + slot))
    H.assertEq(danceLineShown(e, { 0, 1, 2, 3, 4, 5, 6 }), true, string.format("dance, seven listed: dance %d is "
      .. "on the screen once the cursor is on it", e))
  end
  H.screenshot("battle_densekits_dance_scrolled")
  for _ = 1, 3 do press("down") end       -- (three, so that one missed is not the proof)
  H.assertEq(H.danceEntry(slot), 6, "dance, seven listed: Down at the list's end stays on the last dance")
  H.assertEq(maxScroll, 3, "dance, seven listed: the list scrolls to its end and no further (scroll 3)")
  for e = 5, 0, -1 do
    pressMove("up", function() return H.danceEntry(slot) end)
    H.assertEq(H.danceEntry(slot), e, string.format("dance, seven listed: Up lands on entry %d", e))
  end
  H.assertEq(H.readByte(DCOL + slot), 0, "dance, seven listed: back at the top, the scroll is 0")
  -- R with the list up: the side window's number is the boosted price once
  -- the rows are restaged (the list is re-drawn with the boost's prices)
  local base = H.readRomByte((H.sym("Ot6DanceCost") & 0x3FFFFF) + 1)
  local b0 = H.readByte(0x3E9D + slot * 2)
  press("r")
  idle(12)
  local b1 = H.readByte(0x3E9D + slot * 2)
  H.log(string.format("[densekits] dance, R in the list: pending %d -> %d, the side window says %d MP Needed",
    b0, b1, H.readByte(0x6178)))
  H.assertEq(b1, b0 + 1, "dance: R in the Dance list raises a boost")
  H.assertEq(H.readByte(0x6178), H.boostPrice(base, b1), "dance: the side window says the boosted price after R")
  H.assertEq(H.kitSideNeed(), H.boostPrice(base, b1), "dance: the screen's side window shows the boosted price after R")
  press("l")
  idle(12)
  H.assertEq(H.readByte(0x6178), H.boostPrice(base, b0), "dance: L takes it back, and the side window's price")
  H.assertEq(H.kitSideNeed(), H.boostPrice(base, b0), "dance: L takes it back, and the screen's side window's price")
  H.log(string.format("[densekits] dance, seven listed: down to entry 6 (scroll %d) and back up to 0", maxScroll))
  -- RULE dance-raise (v0.55 RC review): R prices the dance under the
  -- cursor, the entry scroll + row (Ot6RaiseUnpaid's @ldance), not vanilla's
  -- two-column cell row * 2 + scroll.  On the third dance (scroll 0), the
  -- last (scroll 3, row 3: the old cell 9, past the list) and the sixth
  -- with the list scrolled to its end (scroll 3, row 2: the old cell 7, the
  -- empty one), R is tried twice.  SYNTHETIC: MOG's battle MP ($3C08) is
  -- written to the raised price less one (R refused: the pool cannot pay it)
  -- and then to the price itself (R raises), and put back after.
  -- (the side window's MP line is the party window's text, which a write to
  -- $3C08 does not redraw: the screen check's MP line is waived while the
  -- written pool stands)
  local function setMp(v)
    H.writeByte(0x3C08 + slot * 2, v & 0xFF)
    H.writeByte(0x3C09 + slot * 2, (v >> 8) & 0xFF)
    H.kitList.mpWaive = true
  end
  local mp0 = H.readWord(0x3C08 + slot * 2)
  local function raiseAt(e)
    for _ = 1, 12 do
      local step = H.danceStep(slot, e)
      if not step then break end
      press(step)
    end
    H.assertEq(H.danceEntry(slot), e, string.format("dance-raise: the cursor reaches entry %d", e))
    local pb = H.readByte(0x3E9D + slot * 2)
    local price = H.boostPrice(base, pb + 1)
    local tag = string.format("entry %d (scroll %d, row %d; dance %d)", e, H.readByte(DCOL + slot),
      H.readByte(DROW + slot), H.readByte(DLIST + e))
    setMp(price - 1)
    pressLR("r")
    idle(12)
    local refused = H.readByte(0x3E9D + slot * 2)
    H.log(string.format("[densekits] dance-raise: %s, MP %d, pending %d, R -> pending %d (raised price %d)", tag,
      price - 1, pb, refused, price))
    H.assertEq(refused, pb, string.format("RULE dance-raise: on %s R is refused with %d MP, one short of the "
      .. "dance's raised price %d", tag, price - 1, price))
    setMp(price)
    pressLR("r")
    idle(12)
    local raised = H.readByte(0x3E9D + slot * 2)
    H.log(string.format("[densekits] dance-raise: %s, MP %d, R -> pending %d, the side window says %d MP Needed",
      tag, price, raised, H.readByte(0x6178)))
    H.assertEq(raised, pb + 1, string.format("RULE dance-raise: on %s R raises with exactly the raised price "
      .. "(%d MP)", tag, price))
    pressLR("l")
    idle(12)
    H.assertEq(H.readByte(0x3E9D + slot * 2), pb, "dance-raise: L takes the raise back")
    setMp(mp0)
    H.kitList.mpWaive = "settle"       -- until the screen's MP line shows the pool again
    for _ = 1, 600 do if H.kitList.mpWaive then idle(1) end end
    H.mpLineRule("MOG's list, the pool put back after entry " .. e, { covers = true })  -- price-1 and price stood with the list open: one is not the pool
  end
  raiseAt(2)
  raiseAt(6)
  raiseAt(5)
  closeWindow(k)
  for i = 0, 7 do H.writeByte(DLIST + i, keep[i + 1]) end
  H.writeByte(DCOL + slot, 0)
  H.writeByte(DROW + slot, n - 1)
  openWindow(k, slot, "dance, the cells put back")
  H.assertEq(H.danceEntry(slot), n - 1, "dance: the cursor back on the last real dance")
  -- A on the last cell stages its dance, or buzzes (a price the pool cannot pay)
  local before = H.readByte(STAGED)
  press("a")
  idle(8)
  if up(k) and (H.readByte(ACTOR) & 3) == slot then
    H.log(string.format("[densekits] dance: A on cell %d refused (greyed); nothing staged", n - 1))
  else
    H.assertEq(H.readByte(STAGED), want[n - 1], string.format("dance: A on cell %d stages dance %d (was %02x)", n - 1,
      want[n - 1], before))
  end
end

local function walks()
  local ls, ms = slotOf(LOCKE), slotOf(MOG)
  H.assertEq(ls ~= nil and ms ~= nil, true, "LOCKE and MOG are seated (water-rondo-v1's party)")
  thiefArm(ls)
  danceArm(ms)
end

-- ---- the world: walk two tiles until an encounter fires (battle_waterrondo's)
local W = nil
local function walkIn()
  local wp = 1
  return H.seqStep({
    H.call(function()
      local x, y = H.worldX(), H.worldY()
      for _, d in ipairs({ { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        if W == nil and H.worldPassable(x + d[1], y + d[2]) and H.worldPassable(x + 2 * d[1], y + 2 * d[2]) then
          W = { { x + 2 * d[1], y + 2 * d[2] }, { x + d[1], y + d[2] } }
        end
      end
      assert(W, "two walkable tiles in a line beside the save tile, away from Nikeah")
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
      H.call(function()
        if H.battleLoadStarted() or not H.worldHasControl() or not H.worldAligned() then
          if not H.worldHasControl() then H.setPad({}) end
          return
        end
        local x, y = H.worldX(), H.worldY()
        if x == W[wp][1] and y == W[wp][2] then wp = wp % 2 + 1 end
        local tx, ty = W[wp][1], W[wp][2]
        local dir = tx > x and "right" or tx < x and "left" or ty > y and "down" or "up"
        H.setPad({ [dir] = true })
      end),
      H.waitFrames(1),
    }, "a world-map encounter fires"),
    H.release(),
    H.waitUntil(function() return H.battleActive() end, 1200, "battle armed", 5),
    H.waitFrames(30),
  })
end

local co
H.kitListWatch()     -- #573: the thief list and the Dance list in Lore's look, the side window's price
H.run({ maxFrames = 200000 }, {
  H.waitFrames(20),
  H.bootCheckpoint("water-rondo-v1"),
  -- MOG must take his own turns: an Imp's command rows other than Fight and Item are greyed (UpdateCmdList),
  -- Dance among them, and the cursor skips a greyed row, so his window never comes up.  Imp outlasts a battle and
  -- the save can carry it: the line saved water-rondo-v1 with MOG an Imp and no cure in the bag ("status1=20 ...
  -- remedy=0", Green Cherry 0).  A player pitches a Tent here (the world map offers it; its rest clears Imp)
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control at Nikeah"),
  H.fieldCare({ tag = "a Tent for MOG's Imp", statusTent = true }),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control after the care"),
  H.call(function()
    local c = nil
    for r = 0, 15 do if c == nil and H.readByte(0x1600 + 37 * r) == MOG then c = r end end
    H.assertEq(c ~= nil, true, "MOG has a character record")
    H.assertEq(H.charStatus1(c) & 0x20, 0, string.format("MOG is not an Imp before the walk (status1 $%02X): an "
      .. "Imp's Dance row is greyed and skipped; a Tent clears it (water-rondo-v1 can be saved with MOG an Imp)",
      H.charStatus1(c)))
  end),
  walkIn(),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 150000, {
    H.call(function()
      if co == nil then co = coroutine.create(walks) end
      watchFrame()
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "the two windows walked"),
  H.release(),
  H.call(function()
    H.log(string.format("[densekits] watch: %d window frames, %d with the cursor on an empty cell%s", watch.frames,
      watch.bad, watch.first and (" (first: " .. watch.first .. ")") or ""))
    H.assertEq(watch.bad, 0, "every frame either window is up, the cursor is on a listed cell")
  end),
})
