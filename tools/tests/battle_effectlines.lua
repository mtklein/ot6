-- @suite savestate=battle_entry savestate=kolts_cave
-- battle_effectlines.lua -- the shield lines stay up while an attack plays, and
-- the attack looks and lasts as it did (#590).
--
-- The lines are bg3 cells, and an attack's animation takes bg3 whether or not it
-- draws there.  While it has the layer, hdma gives each line's eight scanlines to
-- a map of the lines' own, until the effect's picture reaches them
-- (ot6_raster.asm).
--
-- Three stages: the opening's Guards, with TERRA's Magitek; three enemies of the
-- cave, with TERRA's Fire; and the same with an enemy acting.  In each the fight
-- is played to the moment the command is carried out (ExecCmd) and kept; every
-- attack is then played from there by its number (DECLARED,
-- tools/state_write_waivers.txt: $B5/$B6, the command and the attack, as
-- battle_fontrestore's), twice:
--   as it is;
--   and its twin, the same to the cycle but for the lines: each frame, once the
--   nmi has chosen the rows (Ot6RasterDone), every row's span of the hdma tables,
--   hdma #4's too, is pointed back at the effect, and bg3's window is the effect's.
-- Both are read in the pixels, frame N against frame N:
--   RULE same: outside the lines' own cells no pixel differs, on any frame;
--   RULE shown: the lines are there (the two differ in a line's cells) on so much
--     of the animation, on the target's and on all;
--   RULE steady: a line the effect has hidden comes back once at most;
--   RULE length: the attack runs as long as its twin, frame for frame (the lines cost
--     it no frame), and the animation, InitAnimType to its last end (_c1b085), takes no
--     longer than v0.57's, which hid the lines and did nothing else (LENGTH:
--     measured on v0.57's code from this same stage; a few frames to spare, for
--     it varies by that with the frame the command comes on);
--   RULE tint: a line drawn while the attack plays is drawn as at rest: its glyph
--     pixels, decoded from VRAM on the last frame drawn before InitAnimType, are
--     those of that frame on every frame of the animation that shows it with the
--     same cells, bg3 on the main screen and the screen at full brightness (an effect that adds bg3 to the screen behind it, the beams and
--     Engulf, added the lines too: the font's shadow went; Ot6RasterMath);
--   RULE redo: the effect's colour math written again after the nmi has cleared
--     the lines' rows' bit (staged, DECLARED: as a mid-frame SetColorMathHDMA
--     would, on every eighth frame of Fire Beam) tints the lines on that frame
--     and on no other;
--   RULE line39 and RULE give: line 39, which the message window's lines end on
--     and the first row begins on, keeps the window's $81 when the nmi gives the
--     rows line 0's $85 back, and the row's other lines get it (staged once at
--     rest after the opening's beams, DECLARED);
--   RULE width: a line is copied to the second map at the width it stands with on
--     the field, whatever the builder is about to ask for (DECLARED: the width
--     asked for, OT6_LINEW, raised by three cells for the length of each copy, and
--     every slot's asked for, OT6_RT_COPY).
-- DECLARED too: the cave's formation, and both sides' HP and MP held.
-- Controls: the attack ran 40 frames or more; the lines' rows were cut
-- out of the effect on some frame of each case; the twin has no line then.
-- Mutants (configure.py): rasteroff red at RULE shown, rastercut and rasterblack
-- at RULE same, rasterblink at RULE steady, rasterslow at RULE length, rasterwide
-- at RULE width, rastertint at RULE tint, nogive at RULE same, line39 at RULE line39.
local H = dofile("tools/tests/lib/ot6.lua")
local VR = emu.memType.snesVideoRam
local LINEW, WIDE, RT2, RT3, RT6, W34 = 0xEF88, 0xEFBE, 0xF066, 0xF091, 0xF0BC, 0xEF43
local FORM = 0x01D                                         -- three of the cave's
local STAGES = {
  { name = "the opening", state = "build/states/battle_entry.mss.lua", npc = true, cmd = 0x1D, plan = { who = 0x00, cmd = 0x1D, mtek = 0, boost = 0 },
    cases = {
      { 0x83, "Fire Beam", shown = 85, all = 80, tint = 100, redo = true },
      { 0x84, "Bolt Beam", shown = 80, all = 75, tint = 100 },
      { 0x85, "Ice Beam", shown = 85, all = 80, tint = 100 },
    } },
  { name = "the cave", state = "build/states/kolts_cave.mss.lua", cmd = 0x02, plan = { who = 0x00, cmd = 0x02, spell = 0x00, boost = 0 }, width = true,
    cases = {
      { 0x00, "Fire", shown = 95, all = 95 },
      { 0x3A, "Terrato", steady = true, length = 401 },
      { 0x36, "Ramuh", steady = true }, { 0x37, "Ifrit", steady = true },
      { 0x45, "Crusader", steady = true }, { 0x46, "Ragnarok", steady = true },
      { 0x4D, "Unicorn", steady = true }, { 0x42, "Raiden", steady = true },
      { 0xB6, "Diffuser", steady = true, length = 165 },
      { 0x67, "Rage (a dance step)", length = 236 },
      -- (X-fer adds bg3: v0.59's shadow fix (Ot6RasterMath, in the nmi) makes it longer, by 3 frames from v0.58's cave state
      -- (331 on v0.58, 334 on v0.59) and by 9 from v0.59's (332 and 341): build/attempts/wt/v059-rc/xfer/.  Accepted as
      -- that fix's price (owner, 2026-12-09), so 9 more here; Crusader, the other that grew (693 -> 698, 681 -> 686), has no
      -- length of v0.57's to hold to, and Diffuser's one frame is inside its margin)
      { 0x89, "X-fer", length = 331, shadow = 9 },
    } },
  { name = "an enemy's turn", state = "build/states/kolts_cave.mss.lua", enemy = true, cmd = 0x02, plan = nil,
    cases = { { 0xD5, "Engulf", steady = true, tint = 100 } } },
}

local st, want, blob, trial, hold, form
local tgt                                                   -- the stage's target, for RULE tint's count
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
-- (DECLARED: a front attack; the lines' places, and what an effect passes over, are measured in one)
emu.addMemoryCallback(function()
  if H.readByte(0x201F) ~= 0 then H.writeByte(0x201F, 0) end
end, emu.callbackType.exec, H.sym("InitBattleType"), H.sym("InitBattleType"))
emu.addEventCallback(function()
  if trial then H.requestRender() end
  if not hold or not H.battleActive() then return end
  for c = 0, 3 do if H.readWord(0x3BF4 + 2 * c) > 0 then H.writeWord(0x3BF4 + 2 * c, 999); H.writeWord(0x3C08 + 2 * c, 500) end end
  for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 30000) end end
end, emu.eventType.startFrame)
local function at(sym, f) emu.addMemoryCallback(f, emu.callbackType.exec, sym, sym) end
at(H.sym("ExecCmd@battle_code"), function()
  if not want or blob then return end
  local x, c = emu.getState()["cpu.x"] & 0xFF, H.readByte(0xB5)
  if st.enemy and x >= 8 and x < 20 and c == 0 or not st.enemy and x < 8 and c == st.cmd then
    blob = emu.createSavestate()
    H.log(string.format("[effectlines] %s: kept at f%d, actor %d, command %02X attack %02X, formation %03X", st.name, H.frame, x, c,
      H.readByte(0xB6), H.readWord(0x11E0) & 0x3FF))
  end
end)
at(H.sym("InitAnimType"), function() if trial and trial.live then trial.f0 = trial.f0 or #trial.fr end end)
at(H.sym("_c1b085"), function() if trial and trial.live then trial.f1 = #trial.fr end end)

-- the twin: no row is its line's (and its colour math the effect's)
local back = {}                                             -- the $2131 bytes it changed, as the nmi had left them
at(H.sym("Ot6RasterDone"), function()
  if not trial or not trial.live or trial.pass ~= 2 then return end
  for r = 0, H.readByte(H.HUD_RT_ROWS) - 1 do
    local x = (H.readByte(H.HUD_RT_ROW + r) & 15) * 3
    H.writeWord(RT2 + 1 + x, 0x4AF5); H.writeWord(RT3 + 1 + x, 0xEF82); H.writeWord(RT6 + 1 + x, 0x897B)
    local n = H.readByte(H.HUD_RT_ROW + r) >> 4             -- and the colour math the effect's: hdma
    local v0 = H.readByte(0x8995)                             --   #4's $2131 on the row as on line 0
    for i = (H.HUD_FIELD_TOP + n) * 8 - 1, (H.HUD_FIELD_TOP + n) * 8 + 6 do
      local a = 0x8993 + 4 * i + 2
      if H.readByte(a) | 4 == v0 then
        if H.readByte(a) ~= v0 then back[a] = H.readByte(a) end
        H.writeByte(a, v0)
      end
    end
  end
  H.writeByte(0x2124, H.readByte(W34))
end)
-- once the beam has passed, the nmi's next look at those bytes finds what the attack's finds, but where the game has
-- written them since: a row already clear is passed over, and the twin's, never clear, cost each of its nmis two rows'
-- clearing (v0.65's replay: Ice Beam's twin missed a frame the attack made, 633 frames for 631)
at(H.sym("Ot6RasterMath"), function()
  for a, v in pairs(back) do H.writeByte(a, v) end
  back = {}
end)
emu.addMemoryCallback(function(a) back[a & 0xFFFF] = nil end, emu.callbackType.write, 0x7E8993, 0x7E8BFF)

-- RULE redo, staged (DECLARED): on every eighth frame of the animation, once the
-- nmi has cleared the lines' rows' bit, the effect's $2131 is written back over
-- the battlefield's lines as a mid-frame SetColorMathHDMA (AnimCmd_d4's) would
at(H.sym("Ot6RasterDone"), function()
  if not trial or not trial.live or trial.pass ~= 3 or not trial.f0 or trial.f1 or #trial.fr % 8 ~= 0 then return end
  local v0 = H.readByte(0x8995)
  if v0 & 4 == 0 then return end
  for i = H.HUD_FIELD_TOP * 8 - 1, 150 do
    local a = 0x8993 + 4 * i + 2
    if H.readByte(a) | 4 == v0 then H.writeByte(a, v0) end
  end
  trial.staged = trial.staged or {}
  trial.staged[#trial.fr + 1] = true
end)

-- RULE line39, staged (DECLARED), once, at rest: the effect's $2131 made $85
-- on line 0, and the message window's $81 on lines 8-39 as InitMsgWindowHDMA
-- writes it, with lines 40-46 (the first row's others) $81 too, as rows the
-- nmi had cleared; once the nmi has given the rows back, line 39 is still the
-- window's and lines 40-46 are line 0's.  Every byte is put back at once.
local l39 = nil
at(H.sym("Ot6ScreenOn"), function()
  if not l39 or l39.saved then return end
  l39.saved = {}
  for i = 0, 46 do l39.saved[i] = H.readByte(0x8995 + 4 * i) end
  H.writeByte(0x8995, 0x85)
  for i = 1, 46 do H.writeByte(0x8995 + 4 * i, i >= 8 and 0x81 or 0x85) end
end)
at(H.sym("Ot6RasterMathOff"), function()
  if not l39 or not l39.saved or l39.got then return end
  l39.got = { H.readByte(0x8995 + 4 * 39) }
  for i = 40, 46 do l39.got[#l39.got + 1] = H.readByte(0x8995 + 4 * i) end
  for i = 0, 46 do H.writeByte(0x8995 + 4 * i, l39.saved[i]) end
end)

-- RULE width: while the copy runs, the builder wants three cells more
local widen
at(H.sym("Ot6RasterCopy"), function()
  if not widen or widen.old then return end
  widen.old = {}
  for k = 0, 5 do
    widen.old[k] = H.readWord(LINEW + 2 * k)
    H.writeWord(LINEW + 2 * k, math.max(12, H.readWord(WIDE + 28 * k + 26)) + 6)
  end
  widen.n = widen.n + 1
end)
at(H.sym("Ot6ScreenOn"), function()
  if not widen or not widen.old then return end
  for k = 0, 5 do H.writeWord(LINEW + 2 * k, widen.old[k]) end
  widen.old = nil
end)

local FMT = ("<I4"):rep(256)
local function rows(prev)
  local buf, t = emu.getScreenBuffer(), {}
  for y = 0, 238 do
    local s = string.pack(FMT, table.unpack(buf, y * 256 + 1, y * 256 + 256))
    if prev and prev[y] == s then s = prev[y] end
    t[y] = s
  end
  return t
end
local function places()
  local t = {}
  for k = 0, 5 do
    for o = 0, 2, 2 do                                    -- where it stands, and where the field's map has it
      local a = H.readWord(H.shadowLine(k) + o)
      if a ~= 0 and (H.readByte(0x201E) >> k) & 1 == 1 then t[#t + 1] = { k, ((a - 0x5400) >> 5) & 31, a & 31, math.max(H.hudLast(k), H.readWord(LINEW + 2 * k) // 2 - 2) } end
    end
  end
  return t
end
-- frame n of the twin against frame n of the attack: the pixels outside every
-- line's cells, and each line's that differ
local function differ(a, before, r)
  local out, seen = 0, {}
  for y = 0, 238 do
    if a.r[y] ~= r[y] then
      local p, q = { string.unpack(FMT, a.r[y]) }, { string.unpack(FMT, r[y]) }
      for x = 0, 255 do
        if p[x + 1] ~= q[x + 1] then
          local hit
          for _, f in ipairs({ a, before }) do
            for _, l in ipairs(f.ln) do
              if y >= l[2] * 8 + 6 and y < l[2] * 8 + 14 and x >= (l[3] - 2) * 8 and x < (l[3] + l[4] + 1) * 8 then hit = l[1] end
            end
          end
          if hit then seen[hit] = (seen[hit] or 0) + 1 else out = out + 1 end
        end
      end
    end
  end
  return out, seen
end
-- RULE tint: a line drawn while the effect plays is drawn as it was at rest.
-- Its glyph pixels (decoded from VRAM and CGRAM on the rest frame, the last
-- drawn before InitAnimType) on the rest frame and on each drawn frame of the
-- animation that shows the line, from the field's map or the lines' own, with
-- the same cells as at rest; a frame whose cells changed is not judged.
local CG = emu.memType.snesCgRam
local function rgb(bgr)
  local r5, g5, b5 = bgr & 31, (bgr >> 5) & 31, (bgr >> 10) & 31
  return (((r5 << 3) | (r5 >> 2)) << 16) | (((g5 << 3) | (g5 >> 2)) << 8) | ((b5 << 3) | (b5 >> 2))
end
local function cells(at, last) local t = {} for i = -2, last do t[#t + 1] = emu.readWord((at + i) * 2, VR) end return table.concat(t, ",") end
local function glyphs(k, dx, dy)
  local at, last, t = H.hudAt(k), math.max(H.hudLast(k), H.readWord(LINEW + 2 * k) // 2 - 2), {}
  local row, col = ((at - 0x5400) >> 5) & 31, at & 31
  for i = -2, last do
    local w = emu.readWord((at + i) * 2, VR)
    local ch, pal = w & 0x3FF, (w >> 10) & 7
    for r = 0, 7 do
      local p0, p1 = emu.read(0xA000 + ch * 16 + 2 * r, VR), emu.read(0xA000 + ch * 16 + 2 * r + 1, VR)
      for c = 0, 7 do
        local v = ((p0 >> (7 - c)) & 1) | (((p1 >> (7 - c)) & 1) << 1)
        if v ~= 0 then t[#t + 1] = { (col + i) * 8 + c + dx, row * 8 + r + dy, rgb(emu.readWord((pal * 4 + v) * 2, CG) & 0x7FFF) } end
      end
    end
  end
  return t, last
end
local function px(buf, x, y) return (buf[y * 256 + x + 1] or 0) & 0xFFFFFF end
-- on each drawn frame before the animation: the lines as they stand (the last
-- of these is the rest frame's); placed on its pixels once the animation starts
local function tintTake(buf)
  local t = { buf = buf, ln = {} }
  for k = 0, 5 do
    if H.hudAt(k) ~= 0 and (H.readByte(0x201E) >> k) & 1 == 1 and not H.hudVeiled() and H.readByte(H.HUD_RT_ON) == 0 then
      local g, last = glyphs(k, 0, 0)
      t.ln[k] = { g = g, last = last, at = H.hudAt(k), cells = cells(H.hudAt(k), last) }
    end
  end
  return t
end
local function tintRest(r)
  local t = {}
  for k, l in pairs(r.ln) do
    for dy = 0, 15 do
      local ok = #l.g > 0
      for _, p in ipairs(l.g) do if px(r.buf, p[1], p[2] + dy) ~= p[3] then ok = false; break end end
      if ok then
        local g = {}
        for _, p in ipairs(l.g) do g[#g + 1] = { p[1], p[2] + dy, p[3] } end
        t[k] = { g = g, last = l.last, at = l.at, cells = l.cells, buf = r.buf }
        break
      end
    end
    if not t[k] then H.log(string.format("[effectlines] %s: line %d not found on the rest frame", trial.name, k)) end
  end
  return t
end
local function tintCheck(buf)
  -- (only while bg3 is on the battlefield's main screen, $212c as hdma #7 has it,
  -- and the screen at full brightness: a dance's new ground takes bg3 off it)
  if H.readByte(0x898D) & 4 == 0 or (emu.getState()["ppu.screenBrightness"] or 15) < 15 then return end
  for k, l in pairs(trial.tint) do
    local at = H.hudAt(k) == l.at and (H.hudEffectRow(k) or (H.readByte(H.HUD_RT_ON) == 0 and not H.hudVeiled() and l.at)) or nil
    if at and cells(at, l.last) == l.cells then
      local d, first = 0, nil
      for _, p in ipairs(l.g) do
        local a, b = px(l.buf, p[1], p[2]), px(buf, p[1], p[2])
        if a ~= b then d = d + 1; first = first or string.format("%06X>%06X at %d,%d", a, b, p[1], p[2]) end
      end
      trial.tj = (trial.tj or 0) + 1
      if k == trial.target then trial.tjt = (trial.tjt or 0) + 1 end
      if d > 0 then
        trial.tinted = trial.tinted or {}
        trial.tinted[#trial.fr + 1] = true
        trial.tbad = (trial.tbad or 0) + 1
        trial.tfirst = trial.tfirst or string.format("frame %d, line %d: %d of its %d pixels (%s)", #trial.fr, k, d, #l.g, first)
      end
    end
  end
end

emu.addEventCallback(function()
  if not trial or not trial.live then return end
  if trial.pass ~= 2 and H.frameDrawn() then
    if not trial.f0 then trial.rest = tintTake(emu.getScreenBuffer())
    elseif trial.rest and not trial.tint then trial.tint = tintRest(trial.rest); trial.rest = nil end
    if trial.tint and trial.f0 and not trial.f1 then tintCheck(emu.getScreenBuffer()) end
  end
  local n = #trial.fr + 1
  local f = { on = H.readByte(H.HUD_RT_ON) ~= 0, veil = H.hudVeiled(), ln = places(), live = {} }
  for k = 0, 5 do f.live[k] = H.readWord(0x3BFC + 2 * k) > 0 end        -- (a killed enemy's line is empty)
  trial.fr[n] = f
  if H.frameDrawn() then
    if trial.pass == 1 then
      f.r = rows(trial.fr[n - 1] and trial.fr[n - 1].r)
      if f.on and not trial.shot and n % 30 == 0 then trial.shot = true; H.screenshot("effectlines_" .. trial.name:gsub("%W", "")) end
    elseif trial.pass == 2 then
      local a = trial.twin.fr[n]
      if a and a.r then
        f.out, f.seen = differ(a, trial.twin.fr[n - 1] or a, rows())
        a.r = nil
      end
    end
  end
  if trial.f1 and H.readByte(0x57BF) == 0 then trial.tail = (trial.tail or 0) + 1 end
  if (trial.tail or 0) > 30 or n > 1500 then trial.over = true end
end, emu.eventType.endFrame)

local function play(c, pass, twin)
  return H.seqStep({
    H.call(function()
      H.setPad({})
      trial = { pass = pass, twin = twin and twin(), fr = {}, name = c[2], target = tgt }
      local me, ref, done = trial, nil, false
      local req = H.requestLoadState(blob)
      ref = emu.addMemoryCallback(function()
        if done or not req.done then return end
        done = true
        H.writeByte(0xB5, st.enemy and 0x02 or st.cmd); H.writeByte(0xB6, c[1])
        me.live = true
        emu.removeMemoryCallback(ref, emu.callbackType.exec, 0, 0xFFFFFF)
      end, emu.callbackType.exec, 0, 0xFFFFFF)
    end),
    H.waitUntil(function() return trial.over end, 2200, c[2] .. ": played", 1),
  })
end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }
local function add(s) steps[#steps + 1] = s end
for _, s in ipairs(STAGES) do
  local target
  add(H.call(function() hold, want, blob, trial, st = false, false, nil, nil, s; form = not s.npc and FORM or nil end))
  add(H.loadState(s.state))
  add(H.waitFrames(10))
  add(s.npc and H.enterEncounter() or H.paceToEncounter("effectlines", 0))
  add(H.waitUntil(function() return H.battleActive() end, 3000, s.name .. ": the battle is up", 5))
  add(H.lazy(function()
    hold, want = true, true
    for m = 5, 0, -1 do if H.readWord(0x3BFC + 2 * m) > 0 and (H.readByte(0x3AA8 + 2 * m) & 1) == 1 then target = m end end
    tgt = target
    local p = {}
    for k, v in pairs(s.plan or STAGES[2].plan) do p[k] = v end
    p.slot = target
    local function kept() return blob ~= nil end
    return H.kitBattle({ p }, { idle = "defend", care = false, maxFrames = 20000, untilPlanDone = true, planDone = kept, giveUp = kept })
  end))
  if s.width then
    add(H.waitUntil(function() return H.readByte(H.HUD_RT_STATE) == 2 and H.readByte(H.HUD_RT_COPY) == 0 end, 900, "the second map is ready", 1))
    add(H.call(function() widen = { n = 0 }; H.writeByte(H.HUD_RT_COPY, 0xBF) end))
    add(H.waitFrames(2))
    add(H.waitUntil(function() return H.readByte(H.HUD_RT_COPY) == 0 and H.readByte(H.HUD_RT_STATE) == 2 end, 900, "the lines are copied again", 1))
    add(H.call(function()
      H.assertEq(widen.n, 7, "control: the map was cleared and six slots copied")
      widen = nil
      local n, cells, bad = 0, {}, nil
      for k = 0, 5 do
        local a = H.hudAt(k)
        for b = 0, H.readByte(H.HUD_RT_ROWS) - 1 do
          if a ~= 0 and H.readByte(H.HUD_RT_ROW + b) >> 4 == (((a - 0x5400) >> 5) & 31) - H.HUD_FIELD_TOP then
            n = n + 1
            local at = H.HUD_RT_MAP + 32 * b + (a & 31)
            for i = -2, math.max(4, H.readWord(WIDE + 28 * k + 26) // 2 - 2) do cells[at + i] = true end
          end
        end
      end
      for a = H.HUD_RT_MAP, H.HUD_RT_MAP + 6 * 32 - 1 do
        local v = emu.readWord(a * 2, VR)
        if not cells[a] and v ~= 0x0101 then bad = bad or string.format("$%04X has %04X", a, v) end
      end
      H.log(string.format("[effectlines] %d lines copied with three cells more asked for: outside their own cells, %s", n, bad or "all empty"))
      H.assertEq(n > 0, true, "control: lines were copied")
      H.assertEq(bad, nil, "RULE width: a line's copy is as wide as the line on the field")
    end))
  end
  for _, c in ipairs(s.cases) do
    local A
    add(play(c, 1))
    add(H.call(function() A = trial; trial = nil end))
    add(play(c, 2, function() return A end))
    add(H.call(function()
      local B = trial
      trial = nil
      local on, off, first, ghost, up, shown, tup, tshown, back = 0, 0, nil, 0, 0, 0, 0, 0, 0
      local was = {}
      for n = 3, math.min(#A.fr, #B.fr) do
        local a, b = A.fr[n], B.fr[n]
        if a.on then on = on + 1 end
        if b.out then
          if b.out > 0 then off = off + 1; first = first or string.format("frame %d, %d pixels", n, b.out) end
          local here = {}
          for _, l in ipairs(a.ln) do if a.live[l[1]] then here[l[1]] = true end end
          for k in pairs(here) do
            -- in the field's own map, or different from the twin, which has none
            local there = not a.veil or (b.seen[k] or 0) >= 60
            if n >= (A.f0 or 0) and n <= (A.f1 or 0) then
              up = up + 1; if there then shown = shown + 1 end
              if k == target then tup = tup + 1; if there then tshown = tshown + 1 end end
            end
            if there and was[k] == false then was[k .. "n"] = (was[k .. "n"] or 0) + 1; back = math.max(back, was[k .. "n"]) end
            was[k] = there
          end
        end
      end
      local len = (A.f1 or 0) - (A.f0 or 0)
      local pt, pa = 100 * tshown / math.max(1, tup), 100 * shown / math.max(1, up)
      H.log(string.format("[effectlines] %02X %s: %d frames of animation (%d and %d in all), the rows cut out on %d; the target's line up on "
        .. "%.0f%%, all lines %.0f%%; a line came back %d times at most; frames that differ outside the lines: %d%s", c[1], c[2], len,
        #A.fr, #B.fr, on, pt, pa, back, off, first and " (first " .. first .. ")" or ""))
      H.assertEq(len >= 40, true, c[2] .. ": control: the attack played, 40 frames or more")
      -- (the rules in this order, each before what its mutant also breaks: a slower nmi makes the twins of different lengths, or
      -- a frame apart, and with the rows never cut out no line is judged for its tint; v0.59, build/attempts/wt/v059-rc/effectlines/)
      if c.length then
        H.assertEq(len <= c.length + 8 + (c.shadow or 0), true, string.format("RULE length: %s: %d frames, v0.57's %d%s", c[2], len,
          c.length, c.shadow and string.format(" (and %d for the shadow fix)", c.shadow) or ""))
      end
      -- (#593: the twin is the attack to the cycle but for the lines, so an attack longer than its twin is the lines
      -- costing it frames, RULE length's own property: rasterslow, the nmi's raster work slowed, made Bolt Beam three
      -- frames longer than its twin on v0.62's tip before any case with a length of v0.57's came, 748 and 745,
      -- build/attempts/wt/v062-display/stack/; a case with no such length is held to its twin)
      H.assertEq(#A.fr, #B.fr, "RULE length: " .. c[2] .. ": as long as its twin, the same to the cycle but for the lines")
      H.assertEq(off, 0, "RULE same: " .. c[2] .. ": outside the lines it is the picture it has without them")
      if c.shown then
        H.assertEq(pt >= c.shown, true, string.format("RULE shown: %s: the target's line is up on %d%% of it or more (%.0f%%)", c[2], c.shown, pt))
        H.assertEq(pa >= c.all, true, string.format("RULE shown: %s: every line is, on %d%% (%.0f%%)", c[2], c.all, pa))
      end
      H.log(string.format("[effectlines] %02X %s: RULE tint judged %d frames of a line (%d of the target's), %d differ from the rest frame%s",
        c[1], c[2], A.tj or 0, A.tjt or 0, A.tbad or 0, A.tfirst and " (first " .. A.tfirst .. ")" or ""))
      H.assertEq(A.tbad or 0, 0, "RULE tint: " .. c[2] .. ": a line drawn while it plays is drawn as at rest")
      if c.tint then H.assertEq((A.tj or 0) >= c.tint, true, string.format("%s: control: RULE tint judged %d frames of a line or more (%d)", c[2], c.tint, A.tj or 0)) end
      if c.steady then H.assertEq(back <= 1, true, string.format("RULE steady: %s: a hidden line does not come and go (back %d times)", c[2], back)) end
      H.assertEq(on > 0, true, c[2] .. ": control: the lines' rows were cut out of it on some frame")
      A = nil
      collectgarbage()
    end))
    if c.redo then
      add(play(c, 3))
      add(H.call(function()
        local R = trial
        trial = nil
        local st, hit, late, stray = 0, 0, 0, 0
        for n in pairs(R.staged or {}) do st = st + 1; if R.tinted and R.tinted[n] then hit = hit + 1 end end
        for n in pairs(R.tinted or {}) do
          if not (R.staged and R.staged[n]) then
            if R.staged and R.staged[n - 1] then late = late + 1 else stray = stray + 1 end
          end
        end
        H.log(string.format("[effectlines] %02X %s: RULE redo: the effect's $2131 written back on %d frames after the nmi; the lines tinted on %d of them, "
          .. "on %d frames after one, on %d others", c[1], c[2], st, hit, late, stray))
        H.assertEq(hit > 0, true, c[2] .. ": control: a staged write tints the lines on its frame")
        H.assertEq(late + stray, 0, "RULE redo: " .. c[2] .. ": a write of the effect's colour math after the nmi tints the lines for that frame only")
        collectgarbage()
      end))
    end
  end
  if s.npc then
    add(H.waitUntil(function() return H.readByte(H.HUD_RT_ON) == 0 and H.readByte(0x8995) & 4 == 0 end, 600, "at rest", 1))
    add(H.call(function() l39 = {} end))
    add(H.waitUntil(function() return l39.got ~= nil end, 30, "the staged message window, given back by the nmi", 1))
    add(H.call(function()
      local g = l39.got
      local rest = {}
      for i = 2, #g do rest[#rest + 1] = string.format("%02X", g[i]) end
      H.log(string.format("[effectlines] RULE line39: line 0 $85, lines 8-46 $81: after the nmi line 39 is $%02X, lines 40-46 %s", g[1], table.concat(rest, " ")))
      for i = 2, #g do H.assertEq(g[i], 0x85, "RULE give: the nmi gives the first row's lines 40-46 line 0's value back") end
      H.assertEq(g[1], 0x81, "RULE line39: line 39 keeps the message window's $81")
      l39 = nil
    end))
  end
end
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 200000 }, steps)
