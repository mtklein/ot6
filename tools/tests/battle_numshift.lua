-- @suite savestate=kolts_cave
-- battle_numshift.lua -- a body that moves down a few rows while a damage
-- numeral is up takes its shield line with it (#593, v0.62).
--
-- v0.59's numeral hold (battle_numhold) keeps a drawn line's place while a
-- numeral is up, if that place is still one of the line's rows.  Up to v0.61
-- "one of its rows" was up to three rows below the body's own or up to three
-- above it, so a body that moved one to three rows down on a quiet tick kept
-- its line at the old place, now on the body's lower rows, for the rest of the
-- hold.  Now a body that has stood on another row at a quiet tick since its
-- line was placed has that line searched again (OT6_LK_ROWMOVED, Ot6HudPlace's
-- @rowmoved); the band of three rows either way stands for the rest, so a line
-- placed above its own row beside a lower slot's keeps its place when that
-- line goes (formation $10F, build/attempts/review-v062-display/).
--
-- Nothing in the game was seen to move a body so; the move is staged
-- (DECLARED): on the first quiet tick of the battle loop (OT6_SCRIPTBUSY clear)
-- with a damage numeral up, the body of the lowest slot with a line is moved
-- down two rows (its w7e80cf, the top row every sprite row of it is drawn from;
-- MoveMonsterDown's cell).  That slot's line has no lower slot's line to keep
-- clear of, so its own row is the place the builder wants for it.
-- Formation $00B (DECLARED), in Mt. Kolts' cave, a front attack (DECLARED);
-- every monster's HP held (DECLARED); EDGAR's AutoCrossbow hits them all.
--   RULE shift: from the HUD's follow (M.HUD_FOLLOW frames) after the builder
--     took the body's new row (OT6_LK_POS) to the numerals' end, the line is on
--     or below the body's own row, every frame;
--   control: the builder took the new row while a numeral was up, and a
--     numeral stayed up for at least 10 frames after the follow.
-- The screen check (M.hudScreenWatch) runs throughout.  Mutant (configure.py):
-- numshift (@rowmoved's beq a bra: the old place kept while it is within
-- three rows of the body's new one, as up to v0.61), red at RULE shift.
local H = dofile("tools/tests/lib/ot6.lua")
local FORM, EDGAR = 0x00B, 0x04
local LK_POS, SCRIPTBUSY = 0xEF50, 0x57BF
local ROWS = 2

local form = FORM
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
emu.addMemoryCallback(function()
  if H.readByte(0x201F) ~= 0 then H.writeByte(0x201F, 0) end
end, emu.callbackType.exec, H.sym("InitBattleType"), H.sym("InitBattleType"))

local held = false
emu.addEventCallback(function()
  if not held or not H.battleActive() then return end
  for c = 0, 3 do if H.readWord(0x3BF4 + 2 * c) > 0 then H.writeWord(0x3BF4 + 2 * c, 999); H.writeWord(0x3C08 + 2 * c, 500) end end
  for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 30000) end end
end, emu.eventType.startFrame)

local function drawn(k) return H.readWord(H.HUD_SHADOW + 14 * k + 2) end
local function rowOf(a) return ((a - 0x5400) >> 5) & 31 end
-- the row the builder starts a line's search from (Ot6HudPlace: the sprite's
-- last row rounded up, within the field)
local function ownRow(k)
  local r = (H.readByte(LK_POS + 2 * k + 1) + 7) & 0xF8
  if r >= H.HUD_FIELD_ROWS * 8 then r = (H.HUD_FIELD_ROWS - 1) * 8 end
  if r < H.HUD_FIELD_TOP * 8 then r = H.HUD_FIELD_TOP * 8 end
  return r // 8
end
local function numeralUp()
  return (H.readByte(0x631a) | H.readByte(0x631b) | H.readByte(0x631c) | H.readByte(0x631d)) & 0x7F ~= 0
end

local s, W = nil, nil
emu.addEventCallback(function()
  if not W or not H.battleActive() then return end
  local live = numeralUp()
  if not W.moved then
    if live and H.readByte(SCRIPTBUSY) == 0 then
      W.moved, W.pos0, W.row0 = H.frame, H.readWord(LK_POS + 2 * s), ownRow(s)
      H.writeWord(0x80CF + 2 * s, (H.readWord(0x80CF + 2 * s) + 8 * ROWS) & 0xFFFF)
      H.log(string.format("[numshift] f%d monster %d moved down %d rows (its line at $%04X, row %d; its own row %d)",
        H.frame, s, ROWS, drawn(s), rowOf(drawn(s)), W.row0))
    end
    return
  end
  if not W.took and H.readWord(LK_POS + 2 * s) ~= W.pos0 then
    W.took, W.tookLive = H.frame, live
    H.log(string.format("[numshift] f%d the builder took monster %d's new row: own row %d (a numeral %s)", H.frame, s,
      ownRow(s), live and "up" or "gone"))
  end
  local d = drawn(s)
  H.log(string.format("[numshift] f%d line $%04X row %d, own row %d, numeral %s", H.frame, d, rowOf(d), ownRow(s),
    live and "up" or "-"))
  if W.took and not W.over then
    if not live then
      W.over = H.frame
    elseif H.frame >= W.took + H.HUD_FOLLOW then
      W.after = (W.after or 0) + 1
      if rowOf(d) < ownRow(s) and not W.bad then
        W.bad = string.format("f%d: line on row %d, above its body's own row %d", H.frame, rowOf(d), ownRow(s))
      end
    end
  end
end, emu.eventType.endFrame)

H.run({ maxFrames = 40000 }, {
  H.call(H.hudScreenWatch),
  H.loadState("build/states/kolts_cave.mss.lua"),
  H.waitFrames(10),
  H.paceToEncounter("numshift", 0),
  H.waitUntil(function() return H.battleActive() end, 3000, "the battle is up", 5),
  H.waitUntil(function()
    local n = 0
    for k = 0, 5 do if drawn(k) ~= 0 then n = n + 1 end end
    return n >= 2
  end, 1800, "the lines drawn", 5),
  H.waitFrames(60),
  H.lazy(function()
    H.assertEq(H.readWord(0x11E0) & 0x3FF, FORM, "control: the formation is $00B")
    local found = {}
    for k = 0, 5 do
      local d = drawn(k)
      found[#found + 1] = string.format("%d:$%04X row %d own %d", k, d, d ~= 0 and rowOf(d) or -1, ownRow(k))
      if d ~= 0 and not s then s = k end
    end
    H.log("[numshift] the lines: " .. table.concat(found, ", "))
    H.assertEq(s ~= nil, true, "control: a line is drawn")
    H.assertEq(rowOf(drawn(s)), ownRow(s), "control: the lowest slot's line stands on its body's own row")
    H.assertEq(ownRow(s) + ROWS < H.HUD_FIELD_ROWS, true, "control: the body's own row two rows down is on the field")
    held = true
    W = {}
    return H.kitBattle({ { who = EDGAR, cmd = 0x09, row = 0xAA, boost = 0 } },
      { idle = "defend", care = false, maxFrames = 6000, untilPlanDone = true })
  end),
  H.driveUntil(function() return W.over ~= nil end, 900, { H.waitFrames(1) }, "the numerals gone", 1),
  H.waitFrames(2),
  H.call(function()
    H.log(string.format("[numshift] moved f%s, taken f%s (numeral %s), numerals gone f%s; %d frames judged", tostring(W.moved),
      tostring(W.took), tostring(W.tookLive), tostring(W.over), W.after or 0))
    H.assertEq(W.took ~= nil and W.tookLive, true, "control: the builder took the body's new row while a numeral was up")
    H.assertEq((W.after or 0) >= 10, true, "control: a numeral stayed up 10 frames past the follow")
    H.assertEq(W.bad == nil, true, "RULE shift: the line is on or below its body's own row" ..
      (W.bad and (" (" .. W.bad .. ")") or ""))
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
  end),
})
