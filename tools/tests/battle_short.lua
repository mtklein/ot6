-- @suite savestate=battle_entry
-- battle_short.lua -- Config's Cmd. Set on Short: the command window whole, and the
-- choosing character's Boost Points in it (#592).
--
-- Short draws the commands in a wide window over the names, in the map at $7900.
-- The party list's cells there (a name's sixth and the points) are its third
-- command's last letter and its right edge, and both were painted: "Magi", a broken
-- edge, SETZER's R.  The points of who is choosing now stand at the window's top
-- right, the one corner without a command.
--
-- Read from the map on every frame the command window is up (state $05), in a walk
-- through all four characters of the Tomb's party: a boost raised to three and taken
-- back, X to the next, Magic, Item and a kit's list and back, an ally chosen, Row,
-- Def., and a boosted Fight confirmed; then in the first battle with beams playing.
--   RULE whole:  every cell of the window is what FF6 draws there: the four commands'
--                letters where Short has them, blanks everywhere else;
--   RULE points: but one: at the top right the cell of the character who is choosing,
--                the face the HUD has staged for its row (OT6_PIPROWW), shape and
--                colour (it pulses with it), never more than two frames behind
--                (#593: while the window is up the rows wait, and this cell has every
--                other turn of the flush; up to v0.61 the rows that changed went first,
--                one a frame, and it trailed by up to 16 frames);
--   RULE box:    with Row's or Def.'s box over it (the same window in the map at
--                $7A00), every cell outside the box is the same, and Row's box has
--                the points, never more than four frames behind;
--   RULE list:   the party list, when the window has gone, shows everyone's points as
--                the banks and boosts have them;
--   RULE fresh:  out of the window, each row of the party list ($7800) shows the face the
--                HUD staged for it, never more than four frames behind (#593: the rows
--                wait while the window is up, every row is marked again when it goes,
--                and the flush paints them one a frame).
-- DECLARED: Config's setting is written in the field; the banks, MP, the party's HP
-- and the monsters' are held, the monsters stopped.
-- Mutants (configure.py): shortmap (the rows painted into $7900 too) red at RULE
-- whole, shortrow (the points of the next row), shortbeam (no turn for
-- them while an attack has the lines' layer) and shorthold (the rows that changed
-- painted first again, #593) at RULE points, shortstale (the rows not marked again
-- when the window goes, #593) at RULE fresh, pipdef (Row's and
-- Def.'s boxes taken for Window's) and shortlive (no points in Row's box) at RULE box.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, STATE, ACTOR = 0x7BCA, 0x7BC2, 0x62CA
local CMD, ROW, DEF, PICK = 0x05, 0x24, 0x27, 0x38
local FIGHT, ITEM, MAGIC = 0x00, 0x01, 0x02
local vr = emu.memType.snesVideoRam
local NAMES = H.sym("BattleCmdName") & 0x3FFFFF
-- where Short draws the four commands, by the window's order: up, left, right, down
local AT = { { 8, 1 }, { 4, 3 }, { 15, 3 }, { 8, 5 } }
local PX, PY = 17, 1

local hold = {}
local function keep()
  for s = 0, 3 do
    if hold[s] then H.writeByte(0x3E9C + s * 2, hold[s]) end
    H.writeWord(0x3C08 + s * 2, 500)
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end
local function st() return H.readByte(STATE) end
local function cell(map, x, y) return emu.readWord((map + y * 32 + x) * 2, vr) end

local bad, seen = {}, { whole = 0, points = 0, box = 0, list = 0, fresh = 0 }
local function wrong(r, text)
  bad[r] = bad[r] or {}
  if #bad[r] < 5 then H.log("[short] WRONG RULE " .. r .. ": " .. text) end
  bad[r][#bad[r] + 1] = text
end

-- the window as FF6 draws it for character a, in a map, outside columns skip0 to skip1 of rows 0-3: the first wrong cell
local function window(map, a, skip0, skip1)
  local want = {}
  for i, at in ipairs(AT) do
    local c = H.readByte(0x202E + a * 12 + (i - 1) * 3)
    for k = 0, 6 do
      local g = c == 0xFF and 0xFF or H.readRomByte(NAMES + c * 7 + k)
      want[at[2] * 32 + at[1] + k] = g
    end
  end
  for y = 0, 7 do
    for x = 2, 20 do
      if not (x == PX and y == PY) and not (skip0 and y < 4 and x >= skip0 and x <= skip1) then
        local g, w = cell(map, x, y) & 0xFF, want[y * 32 + x] or 0xFF
        if g ~= w then
          return string.format("frame %d, character %d: cell {%d,%d} holds $%02X, not $%02X", H.frame, a, x, y, g, w)
        end
      end
    end
  end
end
-- every frame it is up
local lag, worst, pulses, last = 0, 0, {}, nil
local FRESH = 4
local boxes, since, under, quick, boxlag = {}, 0, 0, 0, 0
local fresh, freshWorst = { [0] = 0, 0, 0, 0 }, 0
local function watch()
  local a, s = H.readByte(ACTOR) & 3, st()
  -- RULE fresh (#593): out of the window, each row of the party list ($7800) has the face the HUD staged for it
  -- within FRESH frames (the rows wait while the window is up, then go one a frame)
  local hid = H.readByte(MENU) ~= 0 and s == CMD
  for r = 0, 3 do
    local w = H.readWord((H.sym("OT6_PIPROWW") & 0xFFFF) + 2 * r)
    if w ~= 0 and w ~= 0x21FF and H.readByte(0x2F2E) ~= 0 then
      fresh[r] = (hid or cell(0x7800, 20, 1 + 2 * r) == w) and 0 or fresh[r] + 1
      freshWorst = math.max(freshWorst, fresh[r])
      if fresh[r] > FRESH then
        wrong("fresh", string.format("frame %d, row %d: the list has $%04X and the row's staged face $%04X, %d frames now",
          H.frame, r, cell(0x7800, 20, 1 + 2 * r), w, fresh[r]))
      end
      if not hid then seen.fresh = seen.fresh + 1 end
    end
  end
  since = s == last and since + 1 or 0
  if H.readByte(MENU) ~= 0 and (s == ROW or s == DEF) and since > 2 then
    local r = window(0x7A00, a, s == ROW and 2 or 13, s == ROW and 8 or 19)
    if r then wrong("box", (s == ROW and "Row: " or "Def.: ") .. r) end
    local pip = cell(0x7A00, PX, PY) & 0xFF
    local n, b = H.readByte(0x3E9D + 2 * a), H.readByte(0x3E9C + 2 * a)     -- the arrows of a boost, else the bank's dots
    local want = n > 0 and H.readRomByte((H.sym("Ot6ArrowCellTbl") & 0x3FFFFF) + math.min(3, n) - 1)
      or H.readRomByte((H.sym("Ot6PipCellTbl") & 0x3FFFFF) + math.min(5, b))
    boxlag = (s == ROW and pip ~= want) and boxlag + 1 or 0
    if boxlag > 4 then
      wrong("box", string.format("frame %d: Row's window has $%02X for the points, not $%02X, %d frames now", H.frame, pip, want,
        boxlag))
    end
    boxes[s] = (boxes[s] or 0) + 1
    seen.box = seen.box + 1
  end
  if H.readByte(MENU) == 0 or s ~= CMD then last = s; return end
  local r = window(0x7900, a)
  if r then wrong("whole", r) end
  seen.whole = seen.whole + 1
  local row
  for r = 0, 3 do if H.readByte(0x64D6 + r) == a then row = r end end
  -- (#593: the face the HUD has staged for the row, OT6_PIPROWW: while this window is up the list itself is not on
  -- the screen, and its rows are painted in turn)
  local main, got = H.readWord((H.sym("OT6_PIPROWW") & 0xFFFF) + 2 * row), cell(0x7900, PX, PY)
  pulses[main] = true
  lag = got == main and 0 or lag + 1
  if last ~= s then last, lag = s, math.min(lag, 1) end
  worst = math.max(worst, lag)
  if lag > 2 then
    wrong("points", string.format("frame %d, character %d: the window has $%04X and the row's staged face $%04X, %d frames now", H.frame,
      a, got, main, lag))
  end
  seen.points = seen.points + 1
  if H.readByte(H.HUD_RT_ON) ~= 0 then under = under + 1 end
end

local early = false
emu.addMemoryCallback(function()
  if not early then return end
  H.writeByte(H.sym("OT6_SHORTROW") & 0xFFFF, 0)
  for i = 0, 7 do H.writeByte((H.sym("OT6_PIPROWW") & 0xFFFF) + i, 0) end
end, emu.callbackType.exec, H.sym("Ot6PipDef_ext"), H.sym("Ot6PipDef_ext"))
local function frame(pad) keep(); coroutine.yield(pad or {}); watch() end
local function idle(n) for _ = 1, n do frame() end end
local function press(b, n) for _ = 1, 4 do frame({ [b] = true }) end idle(n or 16) end
local function pend(s) return H.readByte(0x3E9D + 2 * s) end
local function commands(slot, what)
  for _ = 1, 4000 do
    if H.readByte(MENU) ~= 0 and st() == CMD and H.readByte(ACTOR) & 3 == slot then idle(12); return end
    if H.readByte(MENU) == 0 or st() == 0x01 then frame()
    elseif st() == CMD then press("x", 30)
    else press((st() == 0x0C or st() == 0x16) and "down" or st() == ROW and "right" or st() == DEF and "left" or "b") end
  end
  error(string.format("no command window for character %d (%s; state $%02X)", slot, what, st()), 0)
end
-- Short: the four ways are the four commands
local WAY = { "up", "left", "right", "down" }
local function choose(slot, cmd)
  for i = 1, 4 do
    if H.readByte(0x202E + slot * 12 + (i - 1) * 3) == cmd then
      for _ = 1, 4 do frame({ [WAY[i]] = true }) end
      for _ = 1, 4 do frame({ [WAY[i]] = true, a = true }) end
      idle(50)
      return st()
    end
  end
  error(string.format("character %d has no command $%02X", slot, cmd), 0)
end

-- the party list once the window has gone: each row's cell is its bank's, in every map it stands in
local PIPS = { [0] = 0, 1, 2, 3, 4, 5 }
local function list(tag)
  local t = {}
  for r = 0, 3 do
    local s = H.readByte(0x64D6 + r)
    if s ~= 0xFF and pend(s) == 0 then
      local want = H.readRomByte((H.sym("Ot6PipCellTbl") & 0x3FFFFF) + PIPS[H.readByte(0x3E9C + 2 * s)])
      local got = cell(0x7800, 20, 1 + 2 * r) & 0xFF
      t[#t + 1] = string.format("%02X", got)
      if got ~= want then wrong("list", string.format("%s: row %d shows $%02X, not $%02X", tag, r, got, want)) end
      seen.list = seen.list + 1
    end
  end
  H.log("[short] " .. tag .. ": the list's cells " .. table.concat(t, " "))
end

local function walk()
  H.assertEq(H.readByte(0x2F2E) ~= 0, true, "control: the fight is in Short")
  for s = 0, 3 do hold[s] = s + 2 > 5 and 5 or s + 2 end
  for s = 0, 3 do
    commands(s, "its turn to choose")
    idle(20)
    H.screenshot("short_" .. s)
    idle(2)
    for n = 1, 3 do press("r", 24); if pend(s) == 1 and n == 1 then H.screenshot("short_boost_" .. s) idle(2) end end
    H.assertEq(pend(s) >= 1, true, "control: R raised character " .. s .. "'s boost")
    for _ = 1, 3 do press("l", 12) end
    H.assertEq(pend(s), 0, "control: L took it back")
    press("up"); press("left"); press("right"); press("down")
    for i = 0, 3 do                                        -- every list its commands open, and back
      local c = H.readByte(0x202E + s * 12 + i * 3)
      if c ~= 0xFF and c ~= FIGHT then
        local to = choose(s, c)
        H.log(string.format("[short] character %d's command $%02X: state $%02X", s, c, to))
        commands(s, "back from a list")
        H.progress(string.format("character %d, command %02X", s, c))
      end
    end
  end
  -- an ally chosen from Magic, with a boost up
  local who
  for s = 0, 3 do for i = 0, 3 do if H.readByte(0x202E + s * 12 + i * 3) == ITEM then who = who or s end end end
  commands(who, "for an item")
  press("r", 16)
  choose(who, ITEM)
  press("a", 40)
  H.log(string.format("[short] an item: state $%02X", st()))
  H.screenshot("short_item") idle(2)
  commands(who, "back from the item")
  press("l")
  -- Row and Def.: L and R held (a point up, so that the points' cell moves)
  for _, b in ipairs({ "l", "r" }) do
    for _ = 1, 60 do frame({ [b] = true }) end
    H.log(string.format("[short] %s held: state $%02X", b, st()))
    H.screenshot("short_held_" .. b) idle(2)
    commands(who, "back from Row or Def.")
  end
  -- Row as soon as it can be opened: k frames after Def. has closed, and after X has brought a window up.  In a busy
  -- fight the HUD's tick that finds whose window it is can come after the box (a random player met it once): DECLARED,
  -- what that tick leaves is taken away as the box is sent
  for _, first in ipairs({ "def", "x" }) do
    for k = 0, 9 do
      commands(who, "before Row at once")
      if first == "def" then
        for _ = 1, 80 do if st() == DEF then break end frame({ r = true }) end
        H.assertEq(st(), DEF, "control: Def.'s box is up")
      else
        for _ = 1, 4 do frame({ x = true }) end
      end
      for _ = 1, 80 do if st() ~= CMD and (first == "x" or st() ~= DEF) then break end frame() end
      for _ = 1, 120 do if st() == CMD then break end frame() end
      for _ = 1, k do frame() end
      early = true
      for _ = 1, 60 do if st() == ROW then break end frame({ l = true }) end
      if st() == ROW then
        quick = quick + 1
        for _ = 1, 8 do frame({ l = true }) end
        local a = H.readByte(ACTOR) & 3                     -- DECLARED: a point gained under the box
        hold[a] = H.readByte(0x3E9C + 2 * a) < 5 and H.readByte(0x3E9C + 2 * a) + 1 or 4
        for _ = 1, 12 do frame({ l = true }) end
        hold[a] = nil
      end
      early = false
      H.progress(string.format("Row %d frames after %s", k, first))
    end
  end
  H.log(string.format("[short] Row's box opened at once: %d times", quick))
  H.assertEq(quick, 20, "control: Row's box opened each time")
  commands(who, "after the boxes")
  for _ = 1, 6 do if pend(who) > 0 then press("l") end end
  -- a boosted Fight confirmed: the window goes, the list is there
  hold = {}
  press("r", 16)
  H.assertEq(pend(who), 1, "control: a boost for the Fight")
  choose(who, FIGHT)
  press("a", 4)
  for _ = 1, 3 do if H.readByte(ACTOR) & 3 == who and H.readByte(MENU) ~= 0 then press("a", 20) end end
  local shut = false
  for _ = 1, 4000 do
    if H.readByte(MENU) ~= 0 and st() ~= 0x01 and st() ~= CMD then press("a", 8)
    elseif H.readByte(MENU) ~= 0 and st() == CMD then
      choose(H.readByte(ACTOR) & 3, FIGHT); press("a", 8)
    else
      frame()
      if H.readByte(MENU) == 0 then shut = true end
      if shut and pend(0) + pend(1) + pend(2) + pend(3) == 0 and H.readByte(MENU) == 0 then break end
    end
  end
  H.log(string.format("[short] the end: menu %d, state $%02X, boosts %d %d %d %d", H.readByte(MENU), st(), pend(0), pend(1),
    pend(2), pend(3)))
  H.assertEq(shut and H.readByte(MENU) == 0, true, "control: no window is open")
  idle(12)
  if H.readByte(MENU) == 0 then list("no window open"); H.screenshot("short_closed"); idle(2) end
end

-- the first battle: WEDGE's and VICKS's beams while TERRA's window stands open.  An attack that has the shield lines'
-- layer to itself leaves the flush one job, this window's points
local function beams()
  hold = {}
  H.assertEq(H.readByte(0x2F2E) ~= 0, true, "control: the opening's fight is in Short")
  under = 0
  for _ = 1, 6000 do
    local s = st()
    if under >= 90 then break end
    if H.readByte(MENU) == 0 or s == 0x01 then frame()
    elseif H.readByte(ACTOR) & 3 == 0 then
      if s ~= CMD then press("b", 8)
      elseif under % 40 < 20 then frame({ r = H.frame % 24 < 4 }) else frame({ l = H.frame % 24 < 4 }) end
      if s == CMD and H.readByte(H.HUD_RT_ON) == 0 and H.frame % 240 == 0 then press("x", 20) end
    elseif s == CMD then choose(H.readByte(ACTOR) & 3, 0x1D)
    else press("a", 8) end
  end
  H.log(string.format("[short] TERRA's window up with a beam playing: %d frames", under))
  H.screenshot("short_beam") idle(2)
  H.assertEq(under >= 90, true, "control: the window was up under a beam, 90 frames or more")
end

local co
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.call(function() H.writeByte(0x1D4D, H.readByte(0x1D4D) | 0x80) end),        -- Cmd. Set: Short (DECLARED)
  H.paceToEncounter("tomb", 0),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 100000, {
    H.call(function()
      co = co or coroutine.create(walk)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "Short's windows read"),
  H.release(),
  H.loadState("build/states/battle_entry.mss.lua"),
  H.waitFrames(10),
  H.call(function() H.writeByte(0x1D4D, H.readByte(0x1D4D) | 0x80); co = nil end),
  H.enterEncounter(),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the Guards", 5),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 20000, {
    H.call(function()
      co = co or coroutine.create(beams)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "Short's window under a beam"),
  H.release(),
  H.call(function()
    local n = 0
    for _ in pairs(pulses) do n = n + 1 end
    H.log(string.format("[short] read: %d frames of the window, %d cells of the list; the points %d frames behind at most, "
      .. "%d faces seen", seen.whole, seen.list, worst, n))
    H.log(string.format("[short] fresh: %d row-frames of the list out of the window, %d frames behind at most",
      seen.fresh, freshWorst))
    for _, r in ipairs({ "whole", "points", "box", "list", "fresh" }) do
      H.assertEq(bad[r] and bad[r][1] or "none", "none", string.format("RULE %s: (%d wrong)", r, bad[r] and #bad[r] or 0))
    end
    H.assertEq((boxes[ROW] or 0) > 10 and (boxes[DEF] or 0) > 10, true, "control: Row's box and Def.'s were up")
    H.assertEq(seen.whole > 1000 and seen.list >= 3 and n >= 8 and seen.fresh > 1000, true,
      "control: the window, the list, the points' faces, the list out of the window")
  end),
})
