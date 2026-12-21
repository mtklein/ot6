-- @suite slow
-- battle_denselists.lua -- the battle Magic, Lore and Rage lists are packed
-- (#541): each caster's Magic window lists exactly the spells he can cast
-- right now, in the Config's Magic Order with an esper's or a shield's spells
-- in their places among them, with no blank cells and no blank rows to scroll
-- through; Strago's Lore window lists exactly the lores his loadout offers,
-- one to a row from the top; and no window's cursor or scroll can rest past
-- its last entry.
--
-- Six fixtures, each into a real random battle (paced on the map it stands
-- on): worldmap_narshe (TERRA early: Cure and Fire, nothing else), fc_landing
-- (three wearers of three stones), wor_ancient_hunt (TERRA late, CELES, CYAN,
-- RELM, each with a stone), wob_esper_mtn_hunt (STRAGO's first lores),
-- wor_gogo (GOGO, who casts whatever the others can, and STRAGO with six
-- lores, so his window scrolls) and wor_gau (GAU's Rage list).  Nothing is
-- written: the stones and gear are what the play put on them.
--
-- What is asserted, per seated member with a list:
--   * the list's rows (the window's own cells, $208e + slot*$13c) are the
--     expected spells in order and then empty, the expected set computed
--     here from the learned table, the worn stone's GenjuProp row, the worn
--     items' Ot6ItemGrantTbl rows and STRAGO's Analyze (GOGO: the union of the
--     others'), the order from the Config's Magic Order; $3cf8 holds the count;
--   * walking the window from its first cell with Right (Lore: Down) visits
--     every cell in order and each step lands on a listed entry; the line the
--     cursor sits on is in the window's BG3 text (VRAM) with that row's names;
--   * past the last entry Right and Down move nothing, and the scroll is never
--     past the packed list's top;
--   * Up from the first cell opens the stone's summon window when one is worn,
--     the side box then reading the esper's price (on the label's row, the
--     two above under the summon window), and Down closes it onto the list,
--     the label "Needed" back;
--   * A on each enabled row stages that row's spell (or lore, or rage) as the
--     action ($7a85), backed out with B (a row that commits at once, with
--     nothing to target, ends the walk for that member).
-- A member who falls, or is petrified or zombied, while his list's cells are walked has the walk started over once
-- the others' care (H.newSpinnerCare: a Fenix Down, the cure for his status) has given him his window back, at most
-- three times over; until then the other windows are passed on, or taken by that care.
-- Mutants: the v0.45 ROM (lists unpacked) fails the first rows check; a ROM
-- whose Ot6ListClamp returns at once fails the walk past the last entry.
local H = dofile("tools/tests/lib/ot6.lua")

local FIXTURES = {
  { state = "build/states/worldmap_narshe.mss.lua", tag = "early", kind = "magic" },
  { state = "build/states/fc_landing.mss.lua", tag = "stones", kind = "magic" },
  { state = "build/states/wor_ancient_hunt.mss.lua", tag = "late", kind = "magic" },
  { state = "build/states/wob_esper_mtn_hunt.mss.lua", tag = "lore", kind = "lore" },
  { state = "build/states/wor_gogo.mss.lua", tag = "gogo", kind = "magic" },
  { state = "build/states/wor_gau.mss.lua", tag = "rage", kind = "rage" },
}

local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_TRANS, ST_MAGIC, ST_ESPER, ST_LORE, ST_RAGE = 0x05, 0x01, 0x0E, 0x16, 0x1B, 0x1E
local CMD_MAGIC, CMD_XMAGIC, CMD_LORE, CMD_RAGE = 0x02, 0x17, 0x0C, 0x10
local LISTPTR = { [0] = 0x208E, [1] = 0x21CA, [2] = 0x2306, [3] = 0x2442 }
local STAGED = 0x7A85
local GOGO, STRAGO, ANALYZE = 0x0C, 0x07, 0x18
local MAGICNAME = H.sym("MagicName") & 0x3FFFFF
local ATTACKNAME = H.sym("AttackName") & 0x3FFFFF

local function st() return H.readByte(MSTATE) end
-- the side window's rows as video memory has them (seven map words from w0): the number on one, and its words
local VR = emu.memType.snesVideoRam
local function sideWords(w0)
  local t = {}
  for i = 0, 6 do t[#t + 1] = string.format("%04X", emu.readWord((w0 + i) * 2, VR)) end
  return table.concat(t, " ")
end
local function sideRow(w0)
  local cur = nil
  for i = 0, 6 do
    local lo = emu.readWord((w0 + i) * 2, VR) & 0xFF
    if lo >= 0x08 and lo <= 0x11 then cur = (cur or 0) * 10 + (lo - 0x08) end
  end
  return cur
end
local NEEDED = "00FF 0216 0217 0217 0218 0217 0218"   -- the Magic window's "Needed"
local function hx(t)
  local s = {}
  for _, v in ipairs(t) do s[#s + 1] = string.format("%02x", v) end
  return table.concat(s, " ")
end

-- the Config's Magic Order (CalcMagicOrder's MagicOrderTbl, InitSpellList's
-- three offset tables): black $00-$17, effect $18-$2c, white $2d-$35
local GROUPS = { black = { 0x00, 0x17 }, effect = { 0x18, 0x2C }, white = { 0x2D, 0x35 } }
local ORDERS = {
  [0] = { "white", "black", "effect" }, [1] = { "white", "effect", "black" },
  [2] = { "black", "effect", "white" }, [3] = { "black", "white", "effect" },
  [4] = { "effect", "white", "black" }, [5] = { "effect", "black", "white" },
}
local function ordered(set)
  local out = {}
  for _, g in ipairs(ORDERS[H.readByte(0x1D54) & 0x07]) do
    for id = GROUPS[g][1], GROUPS[g][2] do
      if set[id] then out[#out + 1] = id end
    end
  end
  return out
end

-- what a seated member can cast, from the save's own sources
local function knownSet(slot)
  local actor, c = H.readByte(0x3ED8 + slot * 2), H.readByte(0x3ED9 + slot * 2)
  local set = {}
  if actor >= 0x0C then return set end
  H.assertEq(H.charActor(c), actor, string.format("slot %d's record %d is its actor", slot, c))
  for id = 0, 0x35 do if H.knowsSpell(c, id) then set[id] = true end end
  if actor == STRAGO then set[ANALYZE] = true end
  return set
end
local function expectedMagic(slot)
  local actor = H.readByte(0x3ED8 + slot * 2)
  if actor ~= GOGO then return ordered(knownSet(slot)) end
  local set = {}
  for s = 0, 3 do
    local a = H.readByte(0x3ED8 + s * 2)
    if s ~= slot and a < 0x0C then
      for id in pairs(knownSet(s)) do set[id] = true end
    end
  end
  return ordered(set)
end
local function expectedLores()
  local out = {}
  for y = 0, 23 do
    if H.readByte(0x306A + y) == y + 0x8B then out[#out + 1] = y end
  end
  return out
end
local function expectedRages()
  local out = {}
  for i = 0, 255 do
    local r = H.readByte(0x257E + i)
    if r == 0xFF then break end
    out[#out + 1] = r
  end
  return out
end

local function cmdRow(slot, cmd)
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == cmd then return r end end
  return nil
end
-- why a member's command row cannot be opened now, or nil: the row greyed (bit 7 of its second byte, the bit
-- battle_doom's hasRow reads; the cursor skips such a row), or, for Magic, the member Muted ($3EE5 bit 3, which
-- UpdateCmd_05 greys it for)
local ST2_MUTE = 0x08
local function rowBlocked(slot, cmd)
  local r = cmdRow(slot, cmd)
  if r == nil then return "no row" end
  local flags = H.readByte(0x202E + slot * 12 + r * 3 + 1)
  if (flags & 0x80) ~= 0 then return string.format("its row %d is greyed (flags $%02X)", r, flags) end
  if (cmd == CMD_MAGIC or cmd == CMD_XMAGIC) and (H.readByte(0x3EE5 + slot * 2) & ST2_MUTE) ~= 0 then
    return "it is Muted"
  end
  return nil
end

-- the rows check: a segment's cells are `want`, then empty
local function checkRows(slot, first, count, want, what)
  local got = {}
  for r = 0, count - 1 do got[#got + 1] = H.readByte(LISTPTR[slot] + (first + r) * 4) end
  local exp = {}
  for r = 1, count do exp[r] = want[r] or 0xFF end
  H.log(string.format("[dense] %s: rows %s", what, hx(got)))
  H.assertEq(hx(got), hx(exp), what .. ": the list's rows are the expected entries, packed, then empty")
end

-- ---------------------------------------------------------------- VRAM text
local VR = emu.memType.snesVideoRam
local LINES = { 0x7C20, 0x7C60, 0x7CA0, 0x7CE0, 0x7D20 }   -- _c18291's five, text half
local function cells(line, col, n)
  local t = {}
  for k = 0, n - 1 do t[#t + 1] = emu.read((line + col + k) * 2, VR) end
  return t
end
local function nameBytes(base, size, rec)
  local t = {}
  for k = 0, size - 1 do t[#t + 1] = H.readRomByte(base + size * rec + k) end
  return t
end
local BLANK7 = { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF }
-- (#591: a spell's element stands in its dot's place)
local function spellCells(id)
  return { table.unpack(H.elem.name(nameBytes(MAGICNAME, 7, id), H.elem.attack(id), "dot"), 1, 7) }
end
local function magicLineShown(left, right)
  local L = hx(spellCells(left))
  local R = right and hx(spellCells(right)) or hx(BLANK7)
  for _, line in ipairs(LINES) do
    if hx(cells(line, 3, 7)) == L and hx(cells(line, 12, 7)) == R then return true end
  end
  return false
end
local function textShown(bytes)
  local want = hx(bytes)
  for _, line in ipairs(LINES) do
    for col = 0, 32 - #bytes do
      if hx(cells(line, col, #bytes)) == want then return true end
    end
  end
  return false
end

-- ------------------------------------------------------- the walk (coroutine)
local function frame(pad) coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn) for _ = 1, 4 do frame({ [btn] = true }) end idle(10) end

-- the other members' windows while a walk waits for its member: passed on (X), unless care has work for one -- a
-- Fenix Down for the walk's member when he has fallen, a cure for his taken control, a Potion under half HP
-- (H.newSpinnerCare, the Slot suites' party) -- so a member who falls before or during his walk is raised and gets
-- his window back (the v0.51 landing's rage draw: two Mantodea, GAU at 0 HP from 1799 with his Rage window open,
-- build/attempts/wt/v051-land/)
local walkSlot = nil
local care = H.newSpinnerCare({ spinner = function() return walkSlot end, name = "the walk's member" })
local careActor = nil
local function careFrame(act)
  careActor = act
  care.window()
  coroutine.yield(false)        -- the pad is care's this frame
end

-- per kind: list state, command, cursor cells, columns, step button
local KIND = {
  magic = { st = ST_MAGIC, cmd = CMD_MAGIC, scroll = 0x8913, cols = 2, step = "right" },
  lore = { st = ST_LORE, cmd = CMD_LORE, scroll = 0x891F, cols = 1, step = "down" },
  rage = { st = ST_RAGE, cmd = CMD_RAGE, scroll = 0x892B, cols = 1, step = "down" },   -- one a row, Lore's window
}
local function cursorIndex(k, slot)
  local sc, col, row = H.readByte(k.scroll + slot), H.readByte(k.scroll + 4 + slot), H.readByte(k.scroll + 8 + slot)
  return (sc + row) * k.cols + (k.cols == 2 and col or 0), sc
end
local function topOf(k, n)
  local rows = (k.cols == 2) and (n + 1) // 2 or n
  return math.max(0, rows - 4)
end

-- bring up `slot`'s window for `k`; false if the member never gets a turn
local function openWindow(k, slot, tag)
  local row, moves = cmdRow(slot, k.cmd), 0
  for _ = 1, 12000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= ST_TRANS then
      local act = H.readByte(ACTOR) & 3
      if act ~= slot then
        if careActor ~= act then careActor = nil; care.reset() end
        if careActor == act or (s == ST_CMD and care.wants(act)) then careFrame(act)
        else press(s == ST_CMD and "x" or "b") end
      elseif s == k.st then
        careActor = nil
        care.reset()
        idle(30)
        return true
      elseif s == ST_CMD then
        -- a row that went grey with the window open (a status landed) is one the cursor skips: say so and stop,
        -- rather than walk Up and Down past it until the battle's clock has worn the party down (the v0.50
        -- line's fc_landing draw: EDGAR's Magic row greyed, 914 Downs and 912 Ups, one monster wiping the party
        -- over some 33,000 frames; suites/battle_denselists_gate2_red.log.gz)
        local why = rowBlocked(slot, k.cmd)
        if why ~= nil then return false, why end
        local cur = H.readByte(0x890F + slot) & 3
        if cur == row then press("a") else
          moves = moves + 1
          if moves > 16 then
            error(string.format("%s: slot %d's cursor took %d presses and has not reached row %d (on row %d)", tag,
              slot, moves, row, cur), 0)
          end
          press(cur < row and "down" or "up")
        end
      else
        press("b")
      end
    else
      if H.readByte(MENU) == 0 then careActor = nil; care.reset() end
      frame({})
    end
  end
  error(tag .. ": the member's " .. k.st .. " window never came up", 0)
end
-- per fixture: a worn stone seen on a member's magic walk, the Up checks made, the walks a lost control ended
local stoneSeen, upChecked, lostMid = {}, {}, {}
-- per fixture: walks opened, by list ("tag:kind"), and walks skipped (a lost control, a greyed or Muted row)
local walked, skipped = {}, {}
local function closeWindow(k, slot)
  for _ = 1, 40 do
    if st() ~= k.st and st() ~= ST_ESPER then return end
    press("b")
  end
end

local MAX_REOPEN = 3
local function walk(kindName, slot, want, tag)
  local k = KIND[kindName]
  local n = #want
  walkSlot = slot
  -- the member's control, read before each cell is judged: a member who falls (or is petrified or zombied) with
  -- his window open keeps it for a few presses before the engine closes it (#510), and what it shows then is not
  -- his list's walk.  The walk starts over once care has given him his window back, at most MAX_REOPEN times
  local function lost() return (H.readByte(0x3EE4 + slot * 2) & 0xC2) ~= 0 end
  local i
  for try = 1, MAX_REOPEN + 1 do
    local opened, why = openWindow(k, slot, tag)
    if opened == false then
      H.log(string.format("[dense] %s slot %d: its %s window cannot be opened (%s): the walk is skipped", tag, slot,
        kindName, why))
      skipped[tag] = (skipped[tag] or 0) + 1
      walkSlot = nil
      return nil
    end
    H.screenshot(string.format("battle_denselists_%s_%s_slot%d", tag, kindName, slot))
    -- every cell in order, from the first
    for _ = 1, 64 do
      local j, sc = cursorIndex(k, slot)
      if (j == 0 and sc == 0) or lost() then break end
      press(k.cols == 2 and "left" or "up")
    end
    local fell = nil
    if lost() then fell = -1 else
      i = cursorIndex(k, slot)
      H.assertEq(i, 0, tag .. ": the cursor reaches the first cell")
      for step = 0, n - 1 do
        if lost() then fell = step break end
        i = cursorIndex(k, slot)
        H.assertEq(i, step, string.format("%s: step %d lands on cell %d", tag, step, step))
        if kindName == "magic" then
          local r = step // 2
          H.assertEq(magicLineShown(want[2 * r + 1], want[2 * r + 2]), true,
            string.format("%s: the window shows row %d as %s / %s", tag, r, hx({ want[2 * r + 1] }),
              want[2 * r + 2] and hx({ want[2 * r + 2] }) or "blank"))
        elseif kindName == "lore" then
          H.assertEq(textShown({ table.unpack(nameBytes(ATTACKNAME, 10, want[step + 1] + 0x8B - 0x51), 1, 6) }),
            true, string.format("%s: the window shows lore %d's name on its row", tag, want[step + 1]))
        end
        if step < n - 1 then press(k.step) end
      end
    end
    if fell == nil then break end
    H.log(string.format("[dense] %s slot %d lost control during its %s walk's cells (%s; status1 $%02X, "
      .. "HP %d, menu state $%02X): try %d of %d; the walk starts over once he has his window back", tag, slot,
      kindName, fell < 0 and "before the first cell" or ("at cell " .. fell), H.readByte(0x3EE4 + slot * 2), H.readWord(0x3BF4 + slot * 2), st(), try, MAX_REOPEN + 1))
    lostMid[tag] = (lostMid[tag] or 0) + 1
    closeWindow(k, slot)
    H.assertEq(try <= MAX_REOPEN, true, string.format("%s slot %d: the %s walk's cells were walked with the member "
      .. "in control within %d tries", tag, slot, kindName, MAX_REOPEN + 1))
  end
  walked[tag .. ":" .. kindName] = (walked[tag .. ":" .. kindName] or 0) + 1
  -- past the last entry nothing moves, and the scroll stays inside the list
  for _, b in ipairs({ k.step, "right", "down", "down", "right" }) do
    press(b)
    -- a member who lost control here leaves the walk to the check below (#567's replay: LOCKE's magic walk on
    -- wob_esper_mtn_hunt, a monster's action between two presses, and the next Right read cell 0)
    if (H.readByte(0x3EE4 + slot * 2) & 0xC2) ~= 0 then
      H.log(string.format("[dense] %s slot %d lost control past its last entry (status1 $%02X, menu state $%02X)",
        tag, slot, H.readByte(0x3EE4 + slot * 2), st()))
      break
    end
    local j, sc = cursorIndex(k, slot)
    H.assertEq(j, n - 1, string.format("%s: %s past the last entry stays on it (cell %d of %d)", tag, b, j, n))
    H.assertEq(sc <= topOf(k, n), true, string.format("%s: scroll %d within the top %d", tag, sc, topOf(k, n)))
  end
  H.screenshot(string.format("battle_denselists_%s_%s_slot%d_end", tag, kindName, slot))
  -- back to the first cell; Up there opens the summon when a stone is worn
  for _ = 1, 64 do
    local j, sc = cursorIndex(k, slot)
    if j == 0 and sc == 0 then break end
    press(k.cols == 2 and "left" or "up")
  end
  -- a member who lost control during the walk (Petrify, Zombie or Death: the same mask the walks test at a
  -- member's start) keeps a window the engine closes at the next press (v0.50 line's wob_esper_mtn_hunt capture:
  -- STRAGO petrified while his list was walked, "st 0E ... s1 40", and Up took the menu to $14, $01, $0F;
  -- build/attempts/wt/v050-line-deaths/suites/): its walk ends there, said, and the fixture's other members
  -- carry the summon check (asserted per fixture below)
  if (H.readByte(0x3EE4 + slot * 2) & 0xC2) ~= 0 then
    H.log(string.format("[dense] %s slot %d lost control during its %s walk (status1 $%02X): the rest of its walk "
      .. "is the engine's window, not the list's; ended here", tag, slot, kindName, H.readByte(0x3EE4 + slot * 2)))
    lostMid[tag] = (lostMid[tag] or 0) + 1
    if kindName == "magic" and H.readByte(LISTPTR[slot]) ~= 0xFF then stoneSeen[tag] = true end
    closeWindow(k, slot)
    return 0
  end
  if kindName == "magic" and H.readByte(LISTPTR[slot]) ~= 0xFF then
    stoneSeen[tag] = true
    upChecked[tag] = (upChecked[tag] or 0) + 1
    press("up")
    idle(10)
    -- the summon window comes up through the menu's transition state ($01), and how long that takes is the
    -- battle's: 8 frames from Up's first frame on most presses, up to 25 when the battle is busy (160 Up presses
    -- on wor_ancient_hunt's battle, build/attempts/wt/v051-six-classes/suites4/dense/uplab_b0.log), so a fixed
    -- settle read $01 on the v0.51 line's gate10 draw ("late: Up from the first cell opens the worn stone's
    -- summon: got 1 ($1), want 22 ($16)").  The transition is waited out; what it ends in is the assertion
    for _ = 1, 120 do
      if st() ~= ST_TRANS then break end
      frame({})
    end
    H.assertEq(st(), ST_ESPER, tag .. ": Up from the first cell opens the worn stone's summon")
    -- the summon window covers the side window's MP and price lines; the price goes to the label's row
    -- ($6B37) and is the esper row's (row 0's +3), and "Needed" comes back there in the list (v0.63 WoB audit)
    idle(12)
    local want = H.readByte(LISTPTR[slot] + 3)
    H.assertEq(sideRow(0x6B37), want, string.format("%s: under the summon window the side box reads the esper's "
      .. "price (%d MP)", tag, want))
    press("down")             -- the summon window closes with Down or Right
    for _ = 1, 60 do if st() == k.st then break end frame({}) end
    H.assertEq(st(), k.st, tag .. ": Down from the summon returns to the list")
    idle(12)
    H.assertEq(sideWords(0x6B37), NEEDED, tag .. ": back in the list, the label under the price reads \"Needed\"")
  end
  -- A on each enabled row stages that row's entry
  local confirmed = 0
  for c = 0, n - 1 do
    for _ = 1, 64 do
      local j = cursorIndex(k, slot)
      if j == c then break end
      press(j < c and k.step or (k.cols == 2 and "left" or "up"))
    end
    H.assertEq(cursorIndex(k, slot), c, string.format("%s: back on cell %d to confirm it", tag, c))
    local rowAddr = nil         -- the rage list has no flags byte
    if kindName ~= "rage" then rowAddr = LISTPTR[slot] + ((kindName == "lore") and (55 + c) or (1 + c)) * 4 end
    local greyed = rowAddr and (H.readByte(rowAddr + 1) & 0x80) ~= 0
    if not greyed then
      local before = H.readByte(STAGED)
      press("a")
      idle(8)
      if kindName == "rage" and st() == k.st and (H.readByte(ACTOR) & 3) == slot then
        -- the rage window greys a row its MP cannot pay (Ot6RageConfirmMP);
        -- its A buzzes and stays
        H.log(string.format("[dense] %s: rage cell %d refused (greyed)", tag, c))
        goto nextcell
      end
      for _ = 1, 40 do              -- settle: targeting, or committed at once
        if st() ~= ST_TRANS and st() ~= k.st then break end
        frame({})
      end
      local got = H.readByte(STAGED)
      H.assertEq(got, want[c + 1], string.format("%s: A on cell %d stages %02x (was %02x)", tag, c, want[c + 1], before))
      confirmed = confirmed + 1
      if H.readByte(MENU) == 0 or (H.readByte(ACTOR) & 3) ~= slot or st() == ST_CMD then
        H.log(string.format("[dense] %s: cell %d committed at once; the walk ends here", tag, c))
        return confirmed
      end
      for _ = 1, 20 do
        if st() == k.st then break end
        press("b")
      end
      if st() ~= k.st then
        -- some targetings back out to the command window, not the list
        -- (vanilla's): open the list again and go on from the next cell
        H.log(string.format("[dense] %s: B from cell %d's targeting left the list (state %02x); reopening",
          tag, c, st()))
        openWindow(k, slot, tag)
      end
    else
      H.log(string.format("[dense] %s: cell %d is greyed (not confirmed)", tag, c))
    end
    ::nextcell::
  end
  closeWindow(k, slot)
  return confirmed
end

local function checkBattle(tag)
  local seen = {}
  for slot = 0, 3 do
    local actor = H.readByte(0x3ED8 + slot * 2)
    if actor < 0x10 then
      local want = expectedMagic(slot)
      seen[#seen + 1] = string.format("slot %d actor %02x: %d spells %s", slot, actor, #want, hx(want))
      checkRows(slot, 1, 54, want, string.format("%s slot %d (actor %02x) magic", tag, slot, actor))
      H.assertEq(H.readByte(0x3CF8 + slot * 2), #want, string.format("%s slot %d: $3cf8 counts its spells", tag, slot))
      checkRows(slot, 55, 24, actor > GOGO and {} or expectedLores(),
        string.format("%s slot %d lores", tag, slot))
    end
  end
  for _, s in ipairs(seen) do H.log("[dense] " .. tag .. " " .. s) end
end

local function walks(tag, first)
  -- a member out of control (Death, Petrify, Zombie) or whose row cannot be opened is skipped, said and counted;
  -- the fixture's own list must still be walked by someone (asserted per fixture)
  local function ready(slot, kindName, cmd)
    if cmdRow(slot, cmd) == nil then return false end
    local s1 = H.readByte(0x3EE4 + slot * 2)
    local why = (s1 & 0xC2) ~= 0 and string.format("out of control, status1 $%02X", s1) or rowBlocked(slot, cmd)
    if why ~= nil then
      H.log(string.format("[dense] %s slot %d: its %s walk is skipped (%s)", tag, slot, kindName, why))
      skipped[tag] = (skipped[tag] or 0) + 1
      return false
    end
    return true
  end
  local function walkMagic(slot, actor)
    if ready(slot, "magic", CMD_MAGIC) then
      local want = expectedMagic(slot)
      if #want > 0 then
        local c = walk("magic", slot, want, tag)
        if c ~= nil then
          H.log(string.format("[dense] %s slot %d magic: %d cells walked, %d confirmed", tag, slot, #want, c))
        end
      end
    end
  end
  local function walkLore(slot)
    if ready(slot, "lore", CMD_LORE) then
      local want = expectedLores()
      local c = walk("lore", slot, want, tag)
      if c ~= nil then
        H.log(string.format("[dense] %s slot %d lore: %d rows walked, %d confirmed", tag, slot, #want, c))
      end
    end
  end
  local function walkRage(slot)
    if ready(slot, "rage", CMD_RAGE) then
      local want = expectedRages()
      H.assertEq(H.readByte(0x3A9A), #want, tag .. ": the rage count is the packed list's length")
      local c = walk("rage", slot, want, tag)
      if c ~= nil then
        H.log(string.format("[dense] %s slot %d rage: %d cells walked, %d confirmed", tag, slot, #want, c))
      end
    end
  end
  local by = { magic = walkMagic, lore = walkLore, rage = walkRage }
  -- the fixture's own list first, every seat, then the rest seat by seat: the
  -- battle's clock runs while lists are walked, and the member the fixture is
  -- for can fall before his turn comes (v0.50's replay: GAU at 0 HP by the time
  -- the rage fixture reached him, 'rage slot 1: its rage walk is skipped (out of
  -- control, status1 $80)', build/attempts/wt/v050-multihit-anim/
  -- qual8_battle_denselists_red.log)
  local done = {}
  if first and by[first] then
    for slot = 0, 3 do
      local actor = H.readByte(0x3ED8 + slot * 2)
      if actor < 0x10 then by[first](slot, actor); done[slot] = true end
    end
  end
  for slot = 0, 3 do
    local actor = H.readByte(0x3ED8 + slot * 2)
    if actor < 0x10 then
      -- (each read again after the walk before it: a member petrified during one has no window for the next)
      for _, kind in ipairs({ "magic", "lore", "rage" }) do
        if not (done[slot] and kind == first) then by[kind](slot, actor) end
      end
    end
  end
end

-- into a random battle: the field's pace, or on the world map a pace
-- between the party's tile and a walkable neighbour
local function worldPace(tag)
  local A, B
  return H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
    H.call(function()
      if A ~= nil then return end
      local x0, y0 = H.worldX(), H.worldY()
      -- a straight pace over tiles with random battles ($40) and no
      -- entrance on them: a town's tile has no $40, so a pace never walks in
      local function fights(x, y) return (H.worldTileProp(x, y) & 0x0050) == 0x0040 end
      for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 }, { 0, 2 }, { 2, 0 }, { 0, -2 }, { -2, 0 } }) do
        local ok = fights(x0, y0)
        local sx, sy = (d[1] > 0 and 1) or (d[1] < 0 and -1) or 0, (d[2] > 0 and 1) or (d[2] < 0 and -1) or 0
        for k = 1, math.abs(d[1]) + math.abs(d[2]) do ok = ok and fights(x0 + sx * k, y0 + sy * k) end
        if ok then A, B = { x0, y0 }, { x0 + d[1], y0 + d[2] }; break end
      end
      H.assertEq(A ~= nil, true, tag .. ": a walkable pace on the world map")
    end),
    H.worldNavTo(function() return B[1] end, function() return B[2] end,
      { maxFrames = 8000, arrive = function() return H.battleLoadStarted() end }),
    H.call(function() A, B = B, A end),
  }, tag .. ": a random battle on the world map")
end

local steps = { H.waitFrames(20) }
for _, f in ipairs(FIXTURES) do
  local co
  steps[#steps + 1] = H.loadState(f.state)
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.cond(function() return H.worldMode() end, {
    H.waitUntil(function() return H.worldHasControl() end, 3000, f.tag .. ": world control", 5),
    worldPace(f.tag),
    H.release(),
    H.waitUntil(function() return H.battleActive() end, 1200, f.tag .. ": battle up", 2),
    H.waitFrames(30),
  }, { H.paceToEncounter(f.tag, 0) })
  steps[#steps + 1] = H.call(function() checkBattle(f.tag) end)
  steps[#steps + 1] = H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 200000, {
    H.call(function()
      if co == nil then co = coroutine.create(function() walks(f.tag, f.kind) end) end
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      if pad ~= false then H.setPad(pad or {}) end      -- false: care set this frame's pad
    end),
  }, f.tag .. ": the windows walked")
  steps[#steps + 1] = H.call(function()
    H.assertEq((walked[f.tag .. ":" .. f.kind] or 0) >= 1, true, string.format("%s: the %s list this fixture is "
      .. "for was walked at least once (%d walk(s) skipped)", f.tag, f.kind, skipped[f.tag] or 0))
    if stoneSeen[f.tag] then
      H.assertEq((upChecked[f.tag] or 0) >= 1, true, string.format("%s: the summon's Up was checked on a member "
        .. "wearing a stone (%d check(s); %d walk(s) ended by a lost control)", f.tag, upChecked[f.tag] or 0,
        lostMid[f.tag] or 0))
    end
  end)
  steps[#steps + 1] = H.release()
end

H.run({ maxFrames = 1500000 }, steps)
