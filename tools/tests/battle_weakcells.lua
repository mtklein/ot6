-- @suite savestate=atmaweapon_entry savestate=kolts_cave savestate=battle_entry slow
-- battle_weakcells.lua -- every weakness an enemy has gets a cell of its line
-- (#572).
--
-- A shield line showed at most four weaknesses, so 18 species had one or more
-- that could never appear: AtmaWeapon (Sword, Dagger, Fire, Ice, Bolt) took a
-- Bolt, "Weak against bolt" came up, and no cell opened.  A line is now as
-- long as its enemy's list (Ot6BgHudLine), placed clear of the others and of
-- the screen's edge at that length (Ot6HudPlace), and a long one is sent by
-- dma (Ot6BgHudFlush_ext).
--
-- Every drawn frame of every case is held to the screen watch
-- (H.hudScreenWatch; its #572 rule counts each line's weakness cells in the
-- map against battle RAM).
--   atma    boots atmaweapon_entry and talks to it.  RULE atma: its line
--           shows five cells, the fifth unknown; a Bolt by the menus opens the
--           fifth, as bolt, and no other.
--   wide    formation $0B7 (two Brainpans, a Misfit and an Apokryphos: 6, 5
--           and 6 weaknesses).  RULE cells: the line of each is that long.
--           Then a Brainpan walks 48 pixels left, and its line moves with it.  RULE tail: none of the cells it had is left in the map.
--   edge    formation $0B6 in a back attack (an Apokryphos, 6 weaknesses, at the
--           screen's right edge).  RULE edge: the screen watch is clean,
--           and that line's last cell stands in the last column shown.
--   absorb  formation $103 (four Anemones: weak to fire and bolt, and they
--           absorb bolt).  RULE absorb: no cell for an element that heals it.
--   busy    the opening's field, formation $227, six Vectaurs weak to every
--           element, 10 weaknesses each, and every window answered with a beam
--           for 1800 frames.  RULE nmi: the battle NMI's display work ends
--           inside vblank (line 261) on every frame.  RULE pace: no more of the
--           frames are dropped than battle_framerate allows six short lines.
-- DECLARED (tools/state_write_waivers.txt): the formations, written at
-- LoadBattleProp, and the battle types; the party's HP and the enemies' held;
-- the Brainpan's new place, held; Bolt put in the caster's list if the play had
-- not taught it, what is known of AtmaWeapon cleared, and no Black Belt at
-- work in his fight; in "busy" the Vectaurs' weaknesses.
-- Mutants (configure.py), each red at its own rule: fourcells (RULE atma),
-- widetail (RULE tail), wideclamp (RULE edge), absorbcell (RULE absorb),
-- veilonce (the hidden lines' fill written on every NMI, as until v0.57, when
-- six lines of four weaknesses ran past vblank on 10 of the 1800 frames: RULE
-- nmi).
local H = dofile("tools/tests/lib/ot6.lua")
local VR = emu.memType.snesVideoRam
local ATMA, BOLT = 0x117, 0x02
local BOLT_GLYPH = H.readRomByte((H.sym("Ot6ElemGlyphTbl") & 0x3FFFFF) + 2)
local QMARK = 0xBF

-- ------------------------------------------------------------- the staging
local form, btype, pin, slide = nil, nil, nil, nil
local lbp, ibt = H.sym("LoadBattleProp"), H.sym("InitBattleType")
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, lbp, lbp)
emu.addMemoryCallback(function()
  if btype then H.writeByte(0x201F, btype); btype = nil end
end, emu.callbackType.exec, ibt, ibt)
emu.addEventCallback(function()
  -- (not while a script plays: the builder places no line then, OT6_SCRIPTBUSY, as in every battle, and no script
  -- drags a body across the field under its line.  An enemy that acted during the walk left its line behind,
  -- build/attempts/wt/v058-rc/suites-1/battle_weakcells.log)
  if slide and H.readByte(0x57BF) == 0 then
    slide.x = math.max(slide.to, slide.x - 1)
    H.writeByte(slide.at, slide.x)
  end
  if not pin or not H.battleActive() then return end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 9999) end end
  for m = 0, 5 do
    if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 30000) end
    if pin == "weak" then H.writeByte(0x3BE8 + 2 * m, 0xFF); H.writeByte(0x3BD4 + 2 * m, 0) end
  end
end, emu.eventType.startFrame)

-- ------------------------------------------------------------- the reading
local function slotOf(sp)
  for k = 0, 5 do
    if (H.readByte(0x3AA8 + 2 * k) & 1) == 1 and H.readWord(0x57C0 + 2 * k) == sp then return k end
  end
end
-- line k's weakness cells as the map has them: the words that draw something
local function cells(k)
  local t, cur = {}, H.readWord(H.shadowLine(k))
  if cur == 0 then return t end
  for i = 1, H.HUD_WEAK_MAX do
    if (cur & 31) + i > 31 then break end
    local w = emu.readWord((cur + i) * 2, VR)
    if w == 0x01EE or (w & 0xFF) == 0xFF then break end
    t[#t + 1] = w & 0xFF
  end
  return t
end
local function text(t)
  local o = {}
  for _, g in ipairs(t) do o[#o + 1] = g == QMARK and "?" or string.format("%02X", g) end
  return table.concat(o, " ")
end
-- the lines are drawn: a frame on which every shown enemy's lead was found
local function settled(n)
  local run, seen = 0, nil
  return function()
    local S = H.hudScreen
    if S.lastFrame == seen or not S.last then return false end
    seen = S.lastFrame
    local on, live = 0, S.last.live or 0
    for _ in pairs(S.last.found or {}) do on = on + 1 end
    run = (live > 0 and on >= live and not S.last.why) and run + 1 or 0
    return run >= n
  end
end
local bad0
local function screenFrom() return H.call(function() bad0 = H.hudScreen.bad end) end
local function screenClean(rule)
  return H.call(function()
    H.log(string.format("[weakcells] %s: %d frames with a violation (%s)", rule, H.hudScreen.bad - bad0,
      H.hudScreen.bad > bad0 and tostring(H.hudScreen.firstWhy) or "none"))
    H.assertEq(H.hudScreen.bad - bad0, 0, rule .. ": the screen watch is clean")
  end)
end

-- ------------------------------------------------------------- 1. AtmaWeapon
local steps = { H.waitFrames(20), H.call(function() H.hudScreenWatch() end) }
local function add(s) steps[#steps + 1] = s end
local who, seat, before, boltAt
emu.addMemoryCallback(function()
  local x = emu.getState()["cpu.x"] & 0xFF
  if x < 8 and H.readByte(0xB5) == 0x02 and H.readByte(0xB6) == BOLT then boltAt = H.frame end
end, emu.callbackType.exec, H.sym("ExecCmd@battle_code"), H.sym("ExecCmd@battle_code"))
add(H.loadState("build/states/atmaweapon_entry.mss.lua"))
add(H.waitFrames(20))
add(H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "control on AtmaWeapon's doorstep"))
add(H.lazy(function()
  local face, t = H.fieldY() == 16 and "up" or "down", 0
  return H.driveUntil(function() t = t + 1; return H.battleActive() or H.battleLoadStarted() end, 4000, {
    H.call(function()
      local c = t % 48
      if c < 4 then H.setPad({ [face] = true }) elseif c >= 24 and c < 28 then H.setPad({ a = true }) else H.setPad({}) end
    end) }, "AtmaWeapon engaged")
end))
add(H.waitUntil(function() return H.battleActive() and slotOf(ATMA) ~= nil end, 3000, "AtmaWeapon's battle is up", 2))
add(screenFrom())
add(H.call(function()
  local e = 8 + 2 * slotOf(ATMA)
  H.writeByte(0x3E89 + e, 0); H.writeByte(0x3E9D + e, 0)        -- nothing known of it yet
  -- no one counters (the Black Belt's bit, $3C58 bit 1): the party only Defends while the Bolt is on its way, and a
  -- Black Belt's answer to AtmaWeapon opens a weapon's cell, rightly, on the draws where he hits its wearer first
  for s = 0, 3 do H.writeByte(0x3C58 + 2 * s, H.readByte(0x3C58 + 2 * s) & 0xFD) end
  for s = 0, 3 do
    local id = H.readByte(0x3ED8 + 2 * s)
    if not who and id ~= 0xFF and H.readWord(0x3BF4 + 2 * s) > 0 then
      for c = 0, 3 do if H.readByte(0x202E + s * 12 + c * 3) == 0x02 then who, seat = id, s end end
    end
  end
  H.assertEq(who ~= nil, true, "the fixture seats a member with Magic")
  local at
  for i = 0, 53 do
    local a = H.readWord(0x302C + seat * 2) + i * 4 + 4
    if H.readByte(a) == BOLT then at = nil; break end
    if H.readByte(a) == 0xFF and not at then at = a end
  end
  if at then H.writeByte(at, BOLT); H.writeByte(at + 1, 0x00); H.writeByte(at + 2, 0x21); H.writeByte(at + 3, 6) end
  pin = true
end))
add(H.waitUntil(settled(20), 4000, "AtmaWeapon's line on the screen", 1))
add(H.call(function()
  before = cells(slotOf(ATMA))
  H.log("[weakcells] atma: the line shows " .. text(before))
  H.screenshot("weakcells_atma_before")
  H.assertEq(#before, 5, "RULE atma: the line shows a cell for each of its five weaknesses")
  H.assertEq(before[5], QMARK, "RULE atma: the fifth is unknown")
end))
add(H.lazy(function()
  return H.kitBattle({ { who = who, cmd = 0x02, spell = BOLT, boost = 0, slot = slotOf(ATMA) } }, { idle = "defend",
    care = false, maxFrames = 20000, giveUp = function() return boltAt ~= nil and H.frame >= boltAt + 420 end })
end))
add(H.waitUntil(settled(10), 2000, "the line on the screen after the Bolt", 1))
add(H.call(function()
  local now = cells(slotOf(ATMA))
  H.log(string.format("[weakcells] atma: the Bolt ran at f%s; the line shows %s", tostring(boltAt), text(now)))
  H.screenshot("weakcells_atma_after")
  H.assertEq(boltAt ~= nil, true, "control: the Bolt ran")
  H.assertEq(#now, 5, "RULE atma: five cells after the Bolt")
  H.assertEq(now[5], BOLT_GLYPH, "RULE atma: the fifth cell opened as bolt")
  for i = 1, 4 do H.assertEq(now[i], before[i], "RULE atma: cell " .. i .. " did not change") end
  pin = nil
end))
add(screenClean("RULE atma"))

-- ------------------------------------------------------------- the staged formations
local function staged(tag, f, t)
  add(H.loadState("build/states/kolts_cave.mss.lua"))
  add(H.waitFrames(10))
  add(H.call(function() form, btype, pin = f, t, nil end))
  add(H.paceToEncounter(tag, 0))
  add(H.waitUntil(function() return H.battleActive() end, 900, tag .. ": battle active", 5))
  add(screenFrom())
  add(H.call(function()
    pin = true
    H.assertEq(H.readWord(0x11E0) & 0x3FF, f, tag .. ": control: the staged formation")
    H.assertEq(H.readByte(0x201F), t, tag .. ": control: the staged battle type")
  end))
  add(H.waitUntil(settled(20), 3000, tag .. ": every line on the screen", 1))
end

staged("wide", 0x0B7, 0)
local victim, span
add(H.call(function()
  local n = 0
  for k = 0, 5 do
    if (H.readByte(0x201E) >> k) & 1 == 1 then
      local got, want = cells(k), H.hudWeakCells(k)
      H.log(string.format("[weakcells] wide: slot %d species $%03X has %d weaknesses; the line shows %s", k,
        H.readWord(0x57C0 + 2 * k), want, text(got)))
      H.assertEq(want > 4, true, "control: the enemy has more than four weaknesses")
      H.assertEq(#got, want, "RULE cells: a cell for each weakness")
      n = n + 1
    end
  end
  H.screenshot("weakcells_wide")
  H.assertEq(n, 4, "control: the four enemies of $0B7 stand")
  victim = slotOf(0x04A)
  local cur = H.readWord(H.shadowLine(victim))
  span = { cur - 1, cur + H.hudWeakCells(victim) }
  -- the Brainpan walks 48 pixels left, a pixel a frame
  local x = H.readByte(0x80C3 + 2 * victim)
  slide = { at = 0x80C3 + 2 * victim, x = x, to = x - 48 }
end))
add(H.waitUntil(function()
  local cur = H.readWord(H.shadowLine(victim))
  return slide.x == slide.to and span[1] - cur >= 4 and H.readWord(H.shadowLine(victim) + 2) == cur
end, 1500, "its line moves", 1))
add(H.call(function()
  local left = {}
  for a = span[1], span[2] do
    local mine = false        -- (a neighbour's line may have taken the cell since)
    for k = 0, 5 do
      local c = H.readWord(H.shadowLine(k))
      if c ~= 0 and a >= c - 2 and a <= c + H.hudLast(k) then mine = true end
    end
    local w = emu.readWord(a * 2, VR)
    if not mine and w ~= 0x01EE and (w & 0xFF) ~= 0xFF then left[#left + 1] = string.format("$%04X=$%04X", a, w) end
  end
  H.log(string.format("[weakcells] tail: the moved Brainpan's line was at $%04X-$%04X; left in the map: %s", span[1],
    span[2], #left > 0 and table.concat(left, " ") or "nothing"))
  H.screenshot("weakcells_tail")
  H.assertEq(#left, 0, "RULE tail: none of a moved line's cells is left in the map")
  slide = nil
end))
add(screenClean("RULE cells"))

staged("edge", 0x0B6, 1)
add(H.call(function()
  local far, at = 0, nil
  for k = 0, 5 do
    local cur = H.readWord(H.shadowLine(k))
    if cur ~= 0 and (cur & 31) + #cells(k) > far then far, at = (cur & 31) + #cells(k), k end
  end
  H.log(string.format("[weakcells] edge: the last cell furthest right is slot %s's, in column %d", tostring(at), far))
  H.screenshot("weakcells_edge")
end))
add(screenClean("RULE edge"))
add(H.call(function()
  local far = 0
  for k = 0, 5 do
    local cur = H.readWord(H.shadowLine(k))
    if cur ~= 0 then far = math.max(far, (cur & 31) + H.hudWeakCells(k)) end
  end
  H.assertEq(far, 30, "RULE edge: a line is held to the last column the screen shows")
end))

staged("absorb", 0x103, 0)
add(H.call(function()
  for k = 0, 5 do
    if (H.readByte(0x201E) >> k) & 1 == 1 then
      local weak, abs = H.readByte(0x3BE8 + 2 * k), H.readByte(0x3BD4 + 2 * k)
      local types, n = H.readByte(0x3EA4 + 2 * k) & 0x3F, 0
      for b = 0, 7 do n = n + ((types >> b) & 1) + (((weak & ~abs) >> b) & 1) end
      H.log(string.format("[weakcells] absorb: slot %d weak $%02X absorbs $%02X types $%02X; the line shows %s", k,
        weak, abs, types, text(cells(k))))
      H.assertEq(weak & abs, 0x04, "control: an Anemone is weak to bolt and absorbs it")
      H.assertEq(#cells(k), n, "RULE absorb: no cell for the element it absorbs")
    end
  end
  H.screenshot("weakcells_absorb")
end))
add(screenClean("RULE absorb"))

-- ------------------------------------------------------------- six long lines, and the party acting
local FRAMES, BOUND = 1800, 21.0
local N = nil
local nmi = H.sym("BattleNMI")
local function line() return emu.getState()["ppu.scanline"] end
emu.addMemoryCallback(function()
  if not N then return end
  N.frames = N.frames + 1
  if H.readByte(0x46) ~= 0 or H.readByte(0x47) == 0 then N.dropped = N.dropped + 1 end
end, emu.callbackType.exec, nmi, nmi)
-- the points battle_banner reads (bank C1): the flush's call and return, and
-- the first instruction after the INIDISP write (Ot6RasterPost_ext)
for key, a in pairs({ flush = 0xC10C1B, show = H.sym("Ot6ScreenOn") }) do
  emu.addMemoryCallback(function()
    if not N then return end
    local v = line()
    N[key .. "n"] = (N[key .. "n"] or 0) + 1
    if v < 225 or v > 261 then N.late = (N.late or 0) + 1; N.first = N.first or string.format("f%d %s line %d", H.frame, key, v) end
    if v >= 225 then N[key] = math.max(N[key] or 0, v) end
  end, emu.callbackType.exec, a, a)
end
local exec = H.sym("ExecCmd@battle_code")
emu.addMemoryCallback(function()
  if N and H.readByte(0xB5) == 0x1D then N.beams = N.beams + 1 end
end, emu.callbackType.exec, exec, exec)
local function window() return H.readByte(0x7BCA) ~= 0 end
local ph, away = 0, 0
local function beam()         -- battle_framerate's input: each window's first beam at its default target
  if not (window() and H.readByte(0x7BC2) == 0x05) then
    away = window() and away + 1 or 0
    if away >= 90 and away % 90 < 6 then H.setPad({ b = true }); return end
    local st = H.readByte(0x7BC2)
    H.setPad((window() and (st == 0x2A or st == 0x38) and away % 16 >= 10) and { a = true } or {})
    ph = 0
    return
  end
  away, ph = 0, ph + 1
  H.setPad(ph % 24 >= 18 and { a = true } or {})
end
add(H.loadState("build/states/battle_entry.mss.lua"))
add(H.waitFrames(10))
add(H.call(function() form, btype, pin = 0x227, 0, nil end))
add(H.driveUntil(function() return H.battleLoadStarted() end, 4000, {
  H.hold({ "up" }), H.waitFrames(20), H.release(), H.waitFrames(2), H.pressButtons({ "a" }, 4),
}, "busy: the battle loads"))
add(H.waitUntil(function() return H.battleActive() end, 900, "busy: battle active", 5))
add(H.waitFrames(60))
add(H.call(function() pin = "weak" end))
add(H.waitUntil(settled(20), 4000, "busy: six lines on the screen", 1))
add(H.waitFrames(20))
add(screenFrom())
add(H.call(function()
  for k = 0, 5 do H.assertEq(#cells(k), 10, "busy: control: line " .. k .. " shows ten weaknesses") end
  H.screenshot("weakcells_busy")
  N = { frames = 0, dropped = 0, beams = 0, f0 = H.frame }
end))
add(H.driveUntil(function() return H.frame - N.f0 >= FRAMES end, FRAMES + 60, { H.call(beam) }, "busy: the sample"))
local R
add(H.call(function()
  R, N = N, nil
  H.setPad({})
  local pct = 100 * R.dropped / R.frames
  H.log(string.format("[weakcells] busy: %d frames, %d beams; worst flush end line %d, worst INIDISP line %d, %d past "
    .. "vblank (%s); %d frames dropped (%.1f%%, bound %.0f%%)", R.frames, R.beams, R.flush or 0, R.show or 0, R.late or 0,
    tostring(R.first), R.dropped, pct, BOUND))
  H.assertEq(R.frames >= FRAMES - 2 and (R.shown or 0) >= FRAMES * 0.6, true, "busy: control: the NMIs were seen")
  H.assertEq(R.beams >= 2, true, "busy: control: the party acts")
  H.assertEq(R.late or 0, 0, "RULE nmi: the display work ends inside vblank on every frame")
  H.assertEq(pct <= BOUND, true, "RULE pace: no more frames dropped than six short lines are allowed")
end))
add(screenClean("RULE busy"))
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, steps)
