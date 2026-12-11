-- @suite savestate=kolts_cave
-- battle_arrowcalm.lua -- the boost arrows stop pulsing when the command is chosen.
--
-- While a character chooses, the arrows beside the name pulse yellow and white,
-- eight frames each; once it has chosen they are white until its action begins.
-- The HUD's key for the pulse was "the open window's character has a boost up",
-- and the window stands for some ten frames after the choice: arrows caught
-- yellow stayed yellow until the colour's next turn, up to eight frames, or into
-- the window's closing (v0.59, #593).  And as that window closes the engine draws
-- the names again from its own buffer (w7e5b95), which still had the cell as it was
-- when the window opened: when the nmi sent that before the HUD's tick had put it
-- right, the arrow was the old points for two or three frames (9 of 128 choices,
-- v0.59 too).
--
-- From the cave's first command window, one kept moment: R once by the pad, then
-- Fight and its target by the menu, the second A on each of sixteen frames running,
-- the whole of the pulse.  DECLARED (tools/state_write_waivers.txt): the banks at 3
-- while the fight is reached, the party's HP held, and everyone's
-- gauge but the chooser's emptied, so no other action stops the battle's loop under
-- the measure; and the action chosen held waiting for forty frames (its advance-wait
-- counter, as battle_condemnglow's), so the window closes before it begins.
-- Read from the screen (H.pipCopyWatch, lib/ot6.lua: the name rows' boost cells in
-- whichever of the list's maps is shown, shape and colour in the pixels) on every
-- frame from the choice (the command is in the ring, $2bae, or $32cc) until the
-- action begins:
--   RULE calm: the arrows are yellow on no more than two frames of it, all of them
--     the first;
--   RULE kept: every cell read is the arrows;
--   RULE names: the names' buffer itself has them, from three frames after the choice
--     (whether the nmi falls between the copy and the tick is the draw's: read on the
--     screen, the fault is one choice in fourteen);
--   controls: at the choice they were yellow in some of the sixteen and white in
--     others; white arrows stood there afterwards; every cell read was the one the
--     list holds; the window closed and the names were drawn again.
-- Mutants (configure.py): arrowcalm (the key back) red at RULE calm, pipnames (the
-- names' buffer left as it was staged) at RULE names.
local H = dofile("tools/tests/lib/ot6.lua")
local BOUND = 2
local seat, HOLD, C = nil, false, nil
local W = H.pipCopyWatch()
emu.addEventCallback(function()
  if C then H.requestRender() end
  if C and C.at and H.frame < C.at + 40 then H.writeByte(0x3AB5 + 2 * seat, 0) end   -- the action waits
  if not HOLD or not H.battleActive() then return end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, H.readWord(0x3C1C + 2 * s)) end
    if not seat then H.writeByte(0x3E9C + 2 * s, 3) end
  end
  for e = 0, 9 do
    if seat and e ~= seat and H.readByte(0x3AA0 + 2 * e) & 1 == 1 then H.writeWord(0x3218 + 2 * e, 0x0100) end
  end
end, emu.eventType.startFrame)
local function chosen()
  if H.readByte(0x32CC + 2 * seat) ~= 0xFF then return true end
  for _, a in ipairs({ 0x2BAE, 0x2BB6, 0x2BBE, 0x2BC6 }) do if H.readByte(a) == seat then return true end end
  return false
end
local ec = H.sym("ExecCmd@battle_code")
emu.addMemoryCallback(function()
  if C and emu.getState()["cpu.x"] & 0xFF == seat * 2 and H.readByte(0xB1) & 1 == 0 then C.begun = C.begun or H.frame end
end, emu.callbackType.exec, ec, ec)
-- (the watch's callback runs before this one, so a frame's cell is judged with that
-- frame's state; the arrows' tiles are $68, $6c and $6d, yellow their palette 2)
W.seen = function(_, row, word)
  if not C or C.begun or H.readByte(0x64D6 + row) ~= seat then return end
  local t = word & 0xFF
  if not chosen() then C.before = word; return end
  C.at = C.at or H.frame
  if t ~= 0x68 and t ~= 0x6C and t ~= 0x6D then C.other = (C.other or 0) + 1; return end
  if word >> 10 & 7 == 2 then C.yellow, C.last = C.yellow + 1, H.frame - C.at else C.white = C.white + 1 end
end

-- the names' buffer: the boost cell of menu row r is its row's second line's last word
emu.addEventCallback(function()
  if not C or not C.at or C.begun or H.frame < C.at + 3 then return end
  for r = 0, 3 do
    if H.readByte(0x64D6 + r) == seat then
      local t = H.readByte(0x5B95 + 28 * r + 26)
      if t ~= 0x68 then C.stale = C.stale or string.format("$%02X at +%d", t, H.frame - C.at) end
    end
  end
  if H.readByte(0x7BCA) == 0 or (H.readByte(0x62CA) & 3) ~= seat then C.closed = true end   -- (or another's opened at once)
end, emu.eventType.endFrame)

local snap
local steps = { H.waitFrames(20), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10),
  H.paceToEncounter("arrowcalm", 0), H.call(function() HOLD = true end),
  H.waitUntil(function() return H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05 end, 3000, "the first window", 1),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05, true, "control: a command window is open")
    seat = H.readByte(0x62CA) & 3
    snap = H.requestSaveState()
  end), H.waitFrames(3) }
local function add(s) steps[#steps + 1] = s end
local function tap(b)
  add(H.call(function() H.setPad({ [b] = true }) end)); add(H.waitFrames(5)); add(H.call(function() H.setPad({}) end))
end
local yellow, white, worst = 0, 0, 0
for d = 0, 15 do
  add(H.call(function() C = nil; H.setPad({}); H.requestLoadState(snap.blob) end))
  add(H.waitFrames(6))
  add(H.call(function() C = { yellow = 0, white = 0 } end))
  tap("r"); add(H.waitFrames(12))
  tap("a"); add(H.waitFrames(16 + d))
  tap("a")
  add(H.waitUntil(function() return C.begun end, 900, "choice " .. d .. ": its action begins", 1))
  add(H.call(function()
    local c = C
    C = nil
    H.log(string.format("[arrowcalm] chosen %2d frames on: the cell before it $%04X; yellow on %d frames after (the last +%s), white on %d",
      d, c.before or 0, c.yellow, c.last or "-", c.white))
    if (c.before or 0) >> 10 & 7 == 2 then yellow = yellow + 1 else white = white + 1 end
    worst = math.max(worst, c.yellow)
    H.assertEq((c.before or 0) & 0xFF, 0x68, "control: one point was up, its arrow on the screen")
    H.assertEq(c.white >= 10 and c.closed, true, "control: the arrow stood white, and the window closed, before the action began")
    H.assertEq(c.yellow <= BOUND and (c.last or 0) <= BOUND, true, string.format("RULE calm: the command chosen %d frames on, its "
      .. "arrow is yellow on %d frames after (the last +%s; at most %d)", d, c.yellow, c.last or "-", BOUND))
    H.assertEq(c.other or 0, 0, string.format("RULE kept: the command chosen %d frames on, the cell is its arrow until the action begins", d))
    H.assertEq(c.stale, nil, string.format("RULE names: the command chosen %d frames on, the names' buffer has the arrow ($68)", d))
  end))
end
add(H.call(function()
  H.log(string.format("[arrowcalm] yellow at the choice %d times, white %d; yellow after it on %d frames at most; cells read %d, %d, %d, "
    .. "not the list's %d", yellow, white, worst, W.n[0], W.n[1], W.n[2], W.bad[0] + W.bad[1] + W.bad[2]))
  H.assertEq(yellow >= 4 and white >= 4, true, "control: the choice fell on both halves of the pulse")
  H.assertEq(W.bad[0] + W.bad[1] + W.bad[2], 0, "control: the cells on the screen are the list's: " .. (W.log[1] or ""))
end))
H.run({ maxFrames = 60000 }, steps)
