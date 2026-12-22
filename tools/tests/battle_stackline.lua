-- @suite slow
-- battle_stackline.lua -- monsters FF6 stands on one spot share one shield line, as they share one visible
-- body (#593, v0.62).
--
-- Formation $10F, four Vectaurs in Kefka's Tower, the one formation of 468 that stands monsters on exactly
-- the same spot (build/attempts/review-v062-display/holdscan.txt): up to v0.61 each had its own line,
-- searched onto the rows around the one body, four lines under it.  Now the shown bodies whose places are
-- equal share one line (Ot6StackHide, ot6_hud.asm): the one drawn in front's (the first of them in the
-- sprites' draw order, w7e7a1f's list), the next one's once that one dies and its body goes, and while the
-- battle menu's target cursor is on one of them (menu state $38, w7e7b7e), that one's.
--
-- Played: Continue wor-kt-atma-v1 (party 1, TERRA RELM EDGAR SETZER, on Kefka's Tower's landing, map 334,
-- whose pool deals $10F one encounter in 3.2: route_data.py pool field 334) and pace there, running from
-- every battle until a front attack of $10F comes (40 encounters at most: about 1 in 4.3 is one); the
-- arrangement is the draw's, kept only when it is a front attack, where the target cursor opens on a body
-- behind the one in front (the right-most list's first, reversed: the last slot), which is what the rule
-- for the cursor needs.  Then, through the real menu (M.kitBattle), everyone else Defending:
--   RULE top: once the lines stand (a quiet tick, no cursor up), the stack has one line and it is the line
--     of the body in front: its count shows that body's shields;
--   RULE death: the body in front made to die (DECLARED: its HP 1) by EDGAR's AutoCrossbow, which hits all
--     four; from its body leaving the screen (or from an attack's raster ending, if one is up then: while
--     OT6_RT_ON the lines stand as they are), within DEATH_BOUND HUD ticks (M.hudTicks: the ticks wait while
--     the main loop does other work) the stack's line is the line of the next body in front, drawn on the place
--     the stack's line stood;
--   RULE vanish: the body in front made to vanish (DECLARED: its bit of $2F44 set, as Vanish's SetStatus_04
--     does; the game then draws it no more, w7ee9e6): within VANISH_BOUND HUD ticks of its body going (an
--     attack's raster aside, as for the death) the stack's line is the line of the body now drawn in front,
--     on the place the stack's line stood; the bit cleared again, the first one's line is back as soon;
--   RULE target: an ice spell, then a Fight, aimed where the cursor opens (a body behind the one in front);
--     within TARGET_BOUND HUD ticks of the cursor coming onto that body (counted from the cursor's move, a
--     raster up or not: the line stays where it stands and only whose it is changes, so nothing waits for an
--     attack's raster) the line is that body's, and within GLYPH_FRAMES its count shows that body's shields
--     (after the spell, one fewer than the body in front's: a different glyph), on the screen's map, or
--     while an attack's raster is up in the raster's own map, where the screen takes the line's row from;
--     once the cursor is gone, within TARGET_BOUND HUD ticks the line is the front body's again.  The
--     Fight's window is opened and its target confirmed while an enemy's attack has the raster up (the
--     cursor's move onto the stack and off it, both inside a raster: control asserts);
--   RULE numswap (v0.65): the cursor moved on and off the stack while a hit's numeral stands on the body it moves
--     onto, and the NMI come while the line is being handed to that body (DECLARED: the scanline Ot6StackSwap
--     waits by; the note at NUM_WANT): on the frames after, the numeral in OAM is above the stack's line.  Up to
--     v0.64 it stood on the line for a frame (wor_kt_poltergeist f208205);
--   RULE numgone (v0.65): the body in front made to die by the AutoCrossbow again, the others' numerals at rest as
--     it leaves, and the NMI come after the tick has closed its line and before it has placed the next one's
--     (DECLARED: the tick held at Ot6HudPlace's first instruction, by a branch to itself, until that NMI has drawn
--     its sprites): on the frames after, the numerals in OAM are above the stack's line;
--   RULE numshut (v0.65): the cursor leaving a body whose numeral is at rest, that body's line one the tick will not
--     hand over but closes (DECLARED: its OT6_LK_GR made OT6_LK_BLANK, a line blanked where it stands, which
--     @skpairs refuses), and the NMI come right after the closing (DECLARED: the tick held at Ot6RasterStale, as
--     above): on the frames after, the numeral in OAM is above the stack's line.
-- The party's HP and every other monster's are held (DECLARED), so no draw ends the battle or a case.  The
-- screen check (M.hudScreenWatch) runs throughout, with its rule that a stack shows one line (#593).
-- Screenshots: stackline_before (the stack, its front body standing), stackline_after (the next one's line
-- after the death), stackline_target (the cursor on a body behind, its line shown).
-- Mutants (configure.py): stackback (the line of the body drawn last, behind), red at RULE top; stackaim
-- (the cursor's state never matched), red at RULE target; stackdead (a blanked line on the stack's place left
-- standing when the next body's line comes up while a script runs), red at RULE death; stacklift (a stacked
-- body's numeral left at vanilla's place, on the stack's line), red at the screen check; stackrthold (the
-- lines held for an attack's raster whatever the cursor did, v0.62's first cut), red at RULE target;
-- stackvanish (the body in front chosen among bodies under Vanish too), red at RULE vanish; numswap (the numeral's
-- lift not told of a line being handed over, v0.64's), red at RULE numswap; numgone (a stacked numeral at vanilla's
-- place while the stack has no line), red at RULE numgone; numshut (the lift not told of a body whose line was just
-- closed for another's), red at RULE numshut.
-- A lab's levers BURN1-BURN8 (OT6_LEVERS) use up as many encounters first (PACE_BURN).
-- @checkpoint wor-kt-atma-v1
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local FORM = 0x10F
local TERRA, RELM, EDGAR, SETZER = 0, 8, 4, 9
local AUTOCROSSBOW = 0xAA
local ICE = { 0x01, 0x06, 0x0A }        -- Ice, Ice 2, Ice 3: the Vectaur is weak to ice
local BUDGET = 40
-- (the bounds count the HUD's ticks begun, M.hudTicks: the first tick to begin after the change makes it, and
-- the NMI after that tick draws it; a tick waits while the battle's main loop does other work, so frames
-- would measure that work)
local DEATH_BOUND, TARGET_BOUND, VANISH_BOUND = 2, 2, 2
-- the count's glyph after the line is the body's: its tile's upload (one slot an NMI, OT6_SHPEND) on the
-- screen's map, and while an attack's raster is up the line's copy into the raster's map, one job an NMI with
-- vblank to spare (the screen check's own bound for that copy, M.HUD_RTCOPY_MAX)
local GLYPH_FRAMES, GLYPH_FRAMES_RT = 3, H.HUD_RTCOPY_MAX
local SHIELD_CUR = 0x3E40
local vr, rom = emu.memType.snesVideoRam, emu.memType.snesPrgRom
-- (OT6_STACKHIDE, logged only: a ROM before v0.62 has none)
-- (H.sym must be called with the name written out: compose.py injects only the names it finds so)
local STACKHIDE = false
local function stackHide()
  if STACKHIDE == false then
    local ok, a = pcall(function() return H.sym("OT6_STACKHIDE") end)
    STACKHIDE = ok and (a & 0xFFFF) or nil
  end
  return STACKHIDE and H.readByte(STACKHIDE) or 0
end

local function shown(k) return (H.hudBodies() >> k) & 1 == 1 end
local function place(k)
  return H.readByte(0x800f + 2 * k) | (((H.readByte(0x804b + 2 * k) - H.readByte(0x8057 + 2 * k)) & 0xFF) << 8)
end
-- the stack: the shown bodies on the most crowded spot, slot order
local function stack()
  local by = {}
  for k = 0, 5 do
    if shown(k) and (H.readByte(0x3aa8 + 2 * k) & 1) == 1 then
      local p = place(k)
      by[p] = by[p] or {}
      table.insert(by[p], k)
    end
  end
  local best = {}
  for _, t in pairs(by) do if #t > #best then best = t end end
  return best
end
-- the bodies the game draws (w7ee9e6: not one under Vanish)
local function drawn(k) return (H.readByte(0xE9E6) >> k) & 1 == 1 end
-- the draw order's first of the bodies in set (w7e7a1f+2: 0-3 characters, 4-9 monsters), of those drawn
-- if any is
local function front(set)
  local in_, any = {}, false
  for _, k in ipairs(set) do in_[k] = true; any = any or drawn(k) end
  for e = 0, 9 do
    local n = H.readByte(0x7a21 + 4 * e) - 4
    if n >= 0 and n < 6 and in_[n] and (drawn(n) or not any) then return n end
  end
  return nil
end
local function aiming()
  return H.readByte(0x7bca) ~= 0 and H.readByte(0x7bc2) == 0x38
end
-- the line the stack shows: the members' lines in the map (M.hudAt: the flush's record, OT6_SHADOW + 2, or
-- the builder's anchor for a line not drawn yet; under a veil, as while an attack's raster is up, the flush
-- draws nothing into the field's map and its record stands still, and the line is the raster's map's)
local function drawnOf(k) return H.hudAt(k) end
local function lines(set)
  local t = {}
  for _, k in ipairs(set) do
    if drawnOf(k) ~= 0 and not H.hudOff(k) then t[#t + 1] = k end
  end
  return t
end
-- the body the stack's line should be now: the cursor's first, or the front one's
local function want(set)
  if aiming() then
    local t = {}
    for _, k in ipairs(set) do if (H.readByte(0x7b7e) >> k) & 1 == 1 then t[#t + 1] = k end end
    if #t > 0 then return front(t), true end
  end
  return front(set), false
end
-- line k's count cell in the raster's map (#590: the n-th field row with a line on the n-th of its rows),
-- whether or not the effect lets its row be seen this frame, or nil
local function rtCell(k)
  local cur = drawnOf(k)
  if cur == 0 then return nil end
  local row = (((cur - ((H.readByte(0x897b) & 0xFC) << 8)) >> 5) & 31) - H.HUD_FIELD_TOP
  for b = 0, H.readByte(H.HUD_RT_ROWS) - 1 do
    if H.readByte(H.HUD_RT_ROW + b) >> 4 == row then return H.HUD_RT_MAP + 32 * b + (cur & 31) end
  end
  return nil
end
-- the glyph the count cell of line k shows (its font cell's 16 bytes in VRAM) against the ROM's for n: in
-- the screen's map, or while an attack's raster is up in the raster's map
local function glyphOk(k, n)
  local at = drawnOf(k)
  if H.readByte(H.HUD_RT_ON) ~= 0 then at = rtCell(k) or at end
  local w = emu.readWord(at * 2, vr)
  local base = (H.sym("Ot6ShieldGlyphs") & 0x3FFFFF) + (n - 1) * 16
  for i = 0, 15 do
    if emu.read(0xB000 + (w & 0xFF) * 16 + i, vr) ~= emu.read(base + i, rom) then return false, w end
  end
  return true, w
end
-- the count a line of body k draws (Ot6ShownGauge): while an action holds its gauge (OT6_HOLD, #539: the hit
-- shows with its numeral) the held one, OT6_SHOWN, else the live one
local function held(k) return (H.readByte(H.sym("OT6_HOLD") & 0xFFFF) >> k) & 1 == 1 end
-- an attack's raster is down (OT6_RT_ON): while it is up the lines stand as they are, by design (Ot6StackHide: a
-- line closed then lays the raster out again, and every line goes for those frames), so the bounds count from
-- the first tick after it
local function rasterClear() return H.readByte(H.HUD_RT_ON) == 0 end
local rtRun = 0   -- frames the raster has been up
local function shields(k)
  if held(k) then return H.readByte((H.sym("OT6_SHOWN") & 0xFFFF) + 2 * k) & 0x3F end
  return H.readByte(SHIELD_CUR + 2 * k)
end

-- DECLARED: the party's HP and the monsters' held (the body in front's let go for its death)
local hold, victim = false, nil
local numHold = false   -- (RULE numswap: held at 30,000, so no hit of its Fights kills)
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  for c = 0, 3 do
    local hp = H.readWord(0x3BF4 + 2 * c)
    if hp > 0 and hp < H.readWord(0x3C1C + 2 * c) then H.writeWord(0x3BF4 + 2 * c, H.readWord(0x3C1C + 2 * c)) end
  end
  for m = 0, 5 do
    if m ~= victim then
      local hp, mx = H.readWord(0x3BFC + 2 * m), H.readWord(0x3C24 + 2 * m)
      if numHold and hp > 0 then H.writeWord(0x3BFC + 2 * m, 30000)
      elseif hp > 0 and hp < mx then H.writeWord(0x3BFC + 2 * m, mx) end
    end
  end
end, emu.eventType.startFrame)

-- the per-frame record of the stack's line
local R = { on = false, frames = 0, log = {} }
local function note(s)
  if #R.log < 400 then H.log(string.format("[stack] f%d %s", H.frame, s)) end
  R.log[#R.log + 1] = s
end
local lastSig
emu.addEventCallback(function()
  if not R.on or not H.battleActive() then return end
  R.frames = R.frames + 1
  rtRun = rasterClear() and 0 or rtRun + 1
  local set = stack()
  local ls = lines(set)
  local w, aimed = want(set)
  local sig = string.format("stack %s lines %s want %s%s busy %d rt %d hide $%02X", table.concat(set, ","),
    table.concat(ls, ","), tostring(w), aimed and " (cursor)" or "", H.readByte(0x57BF),
    H.readByte(H.HUD_RT_ON), stackHide())
  if sig ~= lastSig then note(sig); lastSig = sig end
  -- the death: the frame the front body's leaves the screen, then the frame the next one's line is drawn
  local D = R.death
  if D then
    if not D.gone and not shown(D.k) then
      D.gone, D.goneT = H.frame, H.hudTicks; D.wanted = front(set); note("the front body's left")
    end
    if D.gone and not D.fromT and rasterClear() then D.fromT = H.hudTicks end
    if D.gone and not D.got and #set >= 1 and #ls == 1 and ls[1] == front(set) then
      D.got, D.gotT, D.at = H.frame, H.hudTicks, drawnOf(ls[1])
      D.shot = H.frame + 2
    end
    if D.shot and H.frame == D.shot then H.screenshot("stackline_after") end
  end
  -- the vanish: the frame the front body's leaves the screen (vanilla draws it no more), the frame the next
  -- one's line is drawn; then the bit cleared, the frame it is drawn again and the frame its line is back
  local V = R.vanish
  if V then
    if not V.gone and not drawn(V.k) then
      V.gone, V.goneT, V.wanted = H.frame, H.hudTicks, front(set); note("the front body vanished")
    end
    if V.gone and not V.fromT and rasterClear() then V.fromT = H.hudTicks end
    if V.gone and not V.got and #ls == 1 and ls[1] == front(set) and ls[1] ~= V.k then
      V.got, V.gotT, V.at = H.frame, H.hudTicks, drawnOf(ls[1])
      V.shot = H.frame + 2
    end
    if V.shot and H.frame == V.shot then H.screenshot("stackline_vanish") end
    if V.cleared and not V.seen and drawn(V.k) then V.seen, V.seenT = H.frame, H.hudTicks end
    if V.seen and not V.seenFromT and rasterClear() then V.seenFromT = H.hudTicks end
    if V.seen and not V.back and #ls == 1 and ls[1] == V.k then V.back, V.backT, V.backAt = H.frame, H.hudTicks,
      drawnOf(V.k) end
  end
  -- the cursor: each rest on a body behind, the frame its line came, and the frame the front one's came back
  local T = R.target
  if T then
    if aimed and w ~= front(set) then
      if not T.cur then
        T.cur = { f = H.frame, t = H.hudTicks, k = w, rt = not rasterClear() }
        T.rests[#T.rests + 1] = T.cur
        note(string.format("the cursor on body %d, behind body %d%s", w, front(set),
          T.cur.rt and " (an attack's raster up)" or ""))
      end
      local c = T.cur
      if not c.got and #ls == 1 and ls[1] == w then
        c.got, c.gotT, c.n, c.frontN, c.gotRt = H.frame, H.hudTicks, shields(w), shields(front(set)), not rasterClear()
        note(string.format("body %d's line, its count %d (want %d have %d, the shown gauge $%02X, held $%02X), the "
          .. "front body's %d", w, c.n,
          H.readByte((H.sym("OT6_SHWANT") & 0xFFFF) + w), H.readByte((H.sym("OT6_SHHAVE") & 0xFFFF) + w),
          H.readByte((H.sym("OT6_SHOWN") & 0xFFFF) + 2 * w), H.readByte(H.sym("OT6_HOLD") & 0xFFFF), c.frontN))
      end
      if c.got and not c.glyphF and H.frame - c.got <= GLYPH_FRAMES_RT + 1 then
        local ok, word = glyphOk(w, shields(w))
        if ok then
          c.glyphF, c.glyphRt, c.n = H.frame, not rasterClear(), shields(w)
          note(string.format("body %d's count %d in its line's cell ($%04X, %s map)", w, c.n, word,
            c.glyphRt and "the raster's" or "the screen's"))
          if T.shoot and c.n ~= c.frontN then T.shoot = false; c.shot = H.frame + 2 end
        end
      end
      if c.shot and H.frame == c.shot then H.screenshot(c.glyphRt and "stackline_target_raster" or "stackline_target") end
    elseif aimed then
      T.onFront = (T.onFront or 0) + 1
    elseif T.cur then
      local c = T.cur
      if not c.left then
        c.left, c.leftT, c.leftRt = H.frame, H.hudTicks, not rasterClear()
        note(string.format("the cursor gone%s", c.leftRt and " (an attack's raster up)" or ""))
      end
      if #ls == 1 and ls[1] == front(set) then c.back, c.backT = H.frame, H.hudTicks; T.cur = nil
      elseif H.frame - c.left > 600 then T.cur = nil end
    end
  end
end, emu.eventType.endFrame)

local met, found = 0, false
local function encounter()
  return H.seqStep({
    H.lazy(function() return H.paceToEncounter("stackline", met > 0 and 0 or nil) end),
    H.call(function()
      met = met + 1
      local f, t = H.readWord(0x11E0) & 0x3FF, H.readByte(0x201F)
      found = f == FORM and t == 0
      H.log(string.format("[stackline] encounter %d of %d: formation $%03X, arrangement %d%s", met, BUDGET, f, t,
        found and ": a front attack of $10F" or ": run from"))
    end),
    H.cond(function() return not found end, {
      H.fleeBattle(9000, { onCantRun = "fight" }),
      H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "control after the run", 5),
    }, {}),
  })
end

-- the cursor's rest done: its body's line came and its count was seen 8 frames ago (and, with diff, its count
-- differs from the front body's; with rt, an attack's raster is up), or 240 frames have passed (the rule then
-- fails), or it never rested behind (the control fails)
local function rested(diff, rt)
  return function()
    local T = R.target
    if not T.cur then return (T.onFront or 0) > 30 end
    local c = T.cur
    if c.glyphF and H.frame >= c.glyphF + 8 and (not diff or c.n ~= c.frontN) and (not rt or not rasterClear()) then
      return true
    end
    return H.frame - c.f > (rt and 1200 or 240)
  end
end
-- the Fight's window opened as an enemy's attack has just put its raster up, so the cursor comes onto the stack
-- inside it (or after 30000 frames without one: the control then fails).  A Vectaur's attack seldom takes bg3:
-- on some draws none comes for 4000 frames and more (build/attempts/wt/v062-display/rv/, s0 h1 and h4)
local openRt = nil
local function rasterFresh()
  openRt = openRt or H.frame
  return (not rasterClear() and rtRun >= 2 and rtRun <= 12) or H.frame - openRt > 30000
end

-- RULE numswap (v0.65): the target cursor moved on and off the stack while a hit's numeral stands on the body it
-- moves onto, until the battle's NMI has come inside NUM_WANT of the hand-overs: the HUD tick has given that body
-- the line (its bit of OT6_STACKHIDE gone) and has yet to move the line's anchor (Ot6StackSwap), and the numeral's
-- lift (Ot6NumLift_ext) runs then.  It comes so when the tick reaches the move past scanline 192, where it waits
-- for the next picture (@vclear); wor_kt_poltergeist's f208203 did, at scanline 200, and no draw promises it.  So
-- DECLARED: with a numeral up on the body the line goes to, the scanline @vclear reads ($213D, outside the NMI) is
-- 200 until that NMI has drawn its sprites.  N.gaps: each such lift whose numeral would be on the line at vanilla's place
local NUM_WANT, NUM_FRAMES = 3, 20000
local N = { on = false, gaps = {}, lifts = 0, swaps = 0 }
local function numThreads(k)     -- the numeral threads live on body k
  local t = {}
  for i = 0, 3 do
    if H.readByte(0x631a + i) & 0x7F ~= 0 and H.readByte(0x631e + i) == 4 + k then t[#t + 1] = i end
  end
  return t
end
local late, high = false, false     -- the scanline held; the next read of $213D is its bit 8
local swapProc
do
  local ok, a = pcall(function() return H.sym("Ot6StackSwap") end)     -- (a ROM before v0.62 has none)
  swapProc = ok and a or nil
end
if swapProc then
  emu.addMemoryCallback(function()
    if not N.on or not H.battleActive() then return end
    local bits = H.readByte(H.sym("OT6_STACKSWAP") & 0xFFFF)
    N.swaps = N.swaps + 1
    for k = 0, 5 do if (bits >> k) & 1 == 1 and #numThreads(k) > 0 then late, high = true, false end end
  end, emu.callbackType.exec, swapProc, swapProc)
end
emu.addMemoryCallback(function() if late and H.readByte(0x46) == 0 then high = false end end,
  emu.callbackType.read, 0x213F, 0x213F)
emu.addMemoryCallback(function()
  if not late or H.readByte(0x46) ~= 0 then return end
  high = not high
  return high and 200 or 0
end, emu.callbackType.read, 0x213D, 0x213D)
-- (the NMI's sprites are drawn, the lifts run: whether or not the numeral was still up, the tick goes on)
emu.addMemoryCallback(function() late = false end, emu.callbackType.exec, H.sym("Ot6FramePost_ext"),
  H.sym("Ot6FramePost_ext"))
emu.addMemoryCallback(function()
  if not N.on or not H.battleActive() then return end
  local k = H.readByte(0x3A) - 4
  if k < 0 or k > 5 then return end
  N.lifts = N.lifts + 1
  if H.readWord(H.HUD_SHADOW + 14 * k) ~= 0 or (stackHide() >> k) & 1 == 1 then return end
  for j = 0, 5 do
    local at = H.readWord(H.HUD_SHADOW + 14 * j)
    if j ~= k and at ~= 0 and H.hudLkPos(j) == H.hudLkPos(k) then
      -- the digits' top sits no lower than eleven lines above the line's row (Ot6NumLift_ext)
      local top = (((at - ((H.readByte(0x897b) & 0xFC) << 8)) >> 5) & 31) * 8 - 11
      local y = H.readByte(0x38) - H.readByte(0x3C)
      if y > top then
        N.gaps[#N.gaps + 1] = { f = H.frame, k = k, top = top, threads = numThreads(k) }
        H.log(string.format("[stackline] f%d the NMI inside a hand-over, body %d's line to body %d, whose numeral is "
          .. "up: vanilla's place y %d, the line lets it no lower than %d", H.frame, j, k, y, top))
      end
      return
    end
  end
end, emu.callbackType.exec, H.sym("Ot6NumLift_ext"), H.sym("Ot6NumLift_ext"))
-- RULE numgone: the tick held where it is to place the next body's line (Ot6HudPlace's first two bytes made a
-- branch to itself in the emulated ROM), armed as each tick groups the bodies with the dead one gone, until the NMI
-- has drawn its sprites; its lifts of the others' numerals, no line of the stack standing, are G.gaps
-- RULE numshut, the same: S, armed as a tick groups the bodies with the cursor gone from body S.k, its line standing
-- and its numeral at rest; the tick held at Ot6RasterStale, the end of that line's closing
local G, S = { gaps = {} }, { gaps = {} }
local saved = nil
local function stall(sym)
  local at = sym & 0x3FFFFF
  saved = { at, H.readRomByte(at), H.readRomByte(at + 1) }
  emu.write(at, 0x80, rom); emu.write(at + 1, 0xFE, rom)
end
local function lineTop(at)      -- the lowest a numeral's top may sit over the line at anchor at
  return (((at - ((H.readByte(0x897b) & 0xFC) << 8)) >> 5) & 31) * 8 - 11
end
local BOUNCE_END = 38           -- a numeral's frames of bounce (DmgNumBounceTbl)
if swapProc then
  local a = H.sym("Ot6StackHide")
  emu.addMemoryCallback(function()
    if saved or not H.battleActive() then return end
    if G.on and #G.gaps == 0 and not shown(G.k) then stall(H.sym("Ot6HudPlace")) end
    if S.on and #S.gaps == 0 and not aiming() and rasterClear() then
      local f = front(stack())
      for k = 0, 5 do
        local at, rest = H.readWord(H.HUD_SHADOW + 14 * k), false
        for _, i in ipairs(numThreads(k)) do
          local n = H.readByte(0x6322 + i)
          rest = rest or (n > BOUNCE_END and n < 0x3C)
        end
        if f and k ~= f and at ~= 0 and rest and not saved then
          S.k, S.top = k, lineTop(at)
          H.writeByte(H.HUD_LK_GR + 2 * k, 2)
          stall(H.sym("Ot6RasterStale"))
        end
      end
    end
  end, emu.callbackType.exec, a, a)
end
emu.addMemoryCallback(function()
  if saved then emu.write(saved[1], saved[2], rom); emu.write(saved[1] + 1, saved[3], rom); saved = nil end
end, emu.callbackType.exec, H.sym("Ot6FramePost_ext"), H.sym("Ot6FramePost_ext"))
emu.addMemoryCallback(function()
  local k = H.readByte(0x3A) - 4
  if not saved or k < 0 or k > 5 then return end
  local G = S.on and S or G
  if not G.on or (G == S) ~= (k == G.k) then return end
  for j = 0, 5 do if H.readWord(H.HUD_SHADOW + 14 * j) ~= 0 then return end end
  local y = H.readByte(0x38) - H.readByte(0x3C)
  if y > G.top then
    G.gaps[#G.gaps + 1] = { f = H.frame, k = k, top = G.top, threads = numThreads(k) }
    H.log(string.format("[stackline] f%d the NMI with no line of the stack standing, body %d's numeral up: vanilla's "
      .. "place y %d, the line to come lets it no lower than %d", H.frame, k, y, G.top))
  end
end, emu.callbackType.exec, H.sym("Ot6NumLift_ext"), H.sym("Ot6NumLift_ext"))
local function judge(N, g)
  if not g or H.frame > g.f + 2 then return end
  local oam, tiles = emu.memType.snesSpriteRam, {}
  for _, i in ipairs(g.threads) do
    local T = H.readRomByte((H.sym("_c2e394") & 0x3FFFFF) + i)
    tiles[T], tiles[T + 2] = true, true
  end
  for i = 0, 127 do
    local y = emu.read(i * 4 + 1, oam)
    if y < 224 and tiles[emu.read(i * 4 + 2, oam)] and emu.read(i * 4 + 3, oam) & 1 == 0 then
      g.seen = true
      if y > g.top and not N.bad then
        N.bad = string.format("f%d body %d's numeral at y %d, its line lets it no lower than %d (the lift at f%d)",
          H.frame, g.k, y, g.top, g.f)
        H.log("[stackline] " .. N.bad)
      end
    end
  end
end
emu.addEventCallback(function()
  if N.on then judge(N, N.gaps[#N.gaps]) end
  for _, g in ipairs(G.gaps) do judge(G, g) end
  for _, g in ipairs(S.gaps) do judge(S, g) end
end, emu.eventType.endFrame)
-- the menus for it, by the pad: whoever's window is up opens Fight, where the cursor is on the stack, and
-- confirms it when no hit of the party's is on its way; else the cursor goes on and off (A, B).  The presses'
-- period changes, so they meet every phase of the tick
local fightAt, hit, beat, nextAt, press = nil, false, 0, 0, {}
local function numeralUp()
  for k = 0, 5 do if #numThreads(k) > 0 then return true end end
  return false
end
local function onOff()
  if H.frame < nextAt then return H.setPad(H.frame < nextAt - 4 and press or {}) end
  local up = numeralUp()
  if fightAt and ((hit and not up) or H.frame - fightAt > 1500) then fightAt, hit = nil, false end
  if fightAt and up then hit = true end
  press = {}
  if H.readByte(0x7bca) ~= 0 then
    local st = H.readByte(0x7bc2)
    if st == 0x38 and not fightAt then press = { a = true }; fightAt = H.frame
    elseif st == 0x38 then press = { b = true }
    elseif st == 0x05 then press = { a = true }
    elseif st ~= 0x01 then press = { b = true } end
  end
  beat = beat + 1
  nextAt = H.frame + 7 + beat % 5
  H.setPad(press)
end

-- the pad's part of a stage above over: any target cursor backed out of (B), so the kit's battle does not find one
-- open and confirm it for its own (shift 20: EDGAR's Fight confirmed for his AutoCrossbow, no body killed)
local function cursorOut()
  local calm, at = 0, 0
  return H.waitUntil(function()
    calm = aiming() and 0 or calm + 1
    if calm > 20 then H.setPad({}); return true end
    at = at + 1
    H.setPad(aiming() and at % 8 < 4 and { b = true } or {})
    return false
  end, 1200, "no target cursor up", 1)
end

for h = 1, 8 do if H.lever("BURN" .. h) then PACE_BURN = h end end

local caster
H.run({ maxFrames = 400000 }, {
  H.call(H.hudScreenWatch),
  H.bootCheckpoint("wor-kt-atma-v1"),
  H.call(function()
    local m, x, y = H.partyWhere(1)
    H.assertEq(m, 334, "party 1 stands on Kefka's Tower's landing, map 334 (gen_wor_kt_factory)")
    H.assertEq(H.invCountOf(AUTOCROSSBOW) >= 1, true, "the bag holds EDGAR's AutoCrossbow (gen_figaro_castle)")
    for _, c in ipairs({ TERRA, RELM, SETZER, EDGAR }) do
      for _, s in ipairs(ICE) do
        if caster == nil and H.partyOfChar(c) == 1 and H.knowsSpell(c, s) then caster = { c = c, spell = s } end
      end
    end
    H.assertEq(caster ~= nil, true, "someone in party 1 casts an ice spell (TERRA and RELM learn them)")
    H.log(string.format("[stackline] party 1 at 334 (%d,%d); the ice: character %d's spell $%02X", x, y, caster.c,
      caster.spell))
  end),
  H.switchParty(1),
  H.driveUntil(function() return found or met >= BUDGET end, 380000, { encounter() }, "a front attack of $10F"),
  H.call(function()
    H.assertEq(found, true, string.format("a front attack of $10F within %d encounters on 334", BUDGET))
  end),
  H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2),
  H.call(function() hold = true; R.on = true end),
  -- RULE top: the lines placed, a quiet tick, no cursor
  H.waitUntil(function()
    local set = stack()
    local ls = lines(set)
    return #set >= 2 and H.readByte(0x57BF) == 0 and not aiming() and #ls >= 1 and not H.hudVeiled()
      and H.readWord(H.HUD_SHADOW + 14 * ls[1]) == H.readWord(H.HUD_SHADOW + 14 * ls[1] + 2)
  end, 3000, "the stack's line drawn in the field's map, no script running", 1),
  H.waitFrames(H.HUD_FOLLOW + 2),
  H.call(function()
    local set = stack()
    local ls = lines(set)
    local f = front(set)
    H.log(string.format("[stackline] f%d the stack: bodies %s, lines %s, the front body %s (shields %d)", H.frame,
      table.concat(set, ","), table.concat(ls, ","), tostring(f), shields(f)))
    H.assertEq(#set, 4, "control: the four Vectaurs stand on one spot")
    H.assertEq(#ls, 1, string.format("RULE top: the stack shows one line (lines of bodies %s)", table.concat(ls, ",")))
    H.assertEq(ls[1], f, "RULE top: the line is the body's in front")
    local ok, w = glyphOk(f, shields(f))
    H.assertEq(ok, true, string.format("RULE top: its count shows the front body's %d shields (cell $%04X)",
      shields(f), w))
    R.stackAt = drawnOf(f)
    H.screenshot("stackline_before")
    -- RULE vanish
    R.vanish = { k = f }
    H.writeByte(0x2F44, H.readByte(0x2F44) | (1 << f))
    H.log(string.format("[stackline] f%d body %d (in front) made to vanish: $2F44 bit %d (DECLARED)", H.frame, f, f))
  end),
  H.waitUntil(function() return R.vanish.gone ~= nil and (R.vanish.got ~= nil or H.frame - R.vanish.gone > 600) end,
    1200, "the front body vanished, and the next one's line or 600 frames", 1),
  H.waitFrames(8),
  H.call(function()
    local V = R.vanish
    H.writeByte(0x2F44, H.readByte(0x2F44) & ~(1 << V.k) & 0xFF)
    V.cleared = H.frame
    H.log(string.format("[stackline] f%d body %d drawn again: $2F44 bit %d clear (DECLARED)", H.frame, V.k, V.k))
  end),
  H.waitUntil(function() return R.vanish.seen ~= nil and (R.vanish.back ~= nil or H.frame - R.vanish.seen > 600) end,
    1200, "the first body drawn again, and its line or 600 frames", 1),
  H.call(function()
    local V = R.vanish
    H.log(string.format("[stackline] the vanish: body %d's gone f%s, body %s's line drawn f%s at $%04X; body %d "
      .. "drawn again f%s, its line back f%s at $%04X (the stack's line stood at $%04X)", V.k, tostring(V.gone),
      tostring(V.wanted), tostring(V.got), V.at or 0, V.k, tostring(V.seen), tostring(V.back), V.backAt or 0,
      R.stackAt))
    H.assertEq(V.gone ~= nil, true, "control: the body in front vanished (vanilla draws it no more)")
    H.assertEq(V.wanted ~= nil and V.wanted ~= V.k, true, "control: another body of the stack is drawn")
    H.assertEq(V.got ~= nil and V.fromT ~= nil and V.gotT - V.fromT <= VANISH_BOUND, true, string.format("RULE "
      .. "vanish: the body now drawn in front has the stack's line within %d HUD ticks, an attack's raster aside "
      .. "(%s)", VANISH_BOUND, V.got and V.fromT and string.format("%d ticks, %d frames", V.gotT - V.fromT,
      V.got - V.gone) or "never"))
    H.assertEq(V.at, R.stackAt, "RULE vanish: its line stands where the stack's stood")
    H.assertEq(V.back ~= nil and V.seenFromT ~= nil and V.backT - V.seenFromT <= VANISH_BOUND, true, string.format(
      "RULE vanish: the first body, drawn again, has the line back within %d HUD ticks, an attack's raster aside "
      .. "(%s)", VANISH_BOUND, V.back and V.seenFromT and string.format("%d ticks, %d frames",
      V.backT - V.seenFromT, V.back - V.seen) or "never"))
    H.assertEq(V.backAt, R.stackAt, "RULE vanish: the first body's line stands where the stack's stood")
    R.vanish = nil
    local f = V.k
    victim = f
    H.writeWord(0x3BFC + 2 * f, 1)
    R.death = { k = f }
    H.log(string.format("[stackline] f%d body %d (in front) made to die: HP 1 (DECLARED)", H.frame, f))
  end),
  H.waitFrames(4),
  -- RULE death
  H.kitBattle({ { who = EDGAR, cmd = 0x09, row = AUTOCROSSBOW, boost = 0 } },
    { idle = "defend", care = false, maxFrames = 12000, untilPlanDone = true }),
  H.waitUntil(function() return R.death.gone ~= nil and (R.death.got ~= nil or H.frame - R.death.gone > 600) end,
    3000, "the front body gone, and the next one's line or 600 frames", 1),
  H.waitFrames(4),
  H.call(function()
    local D = R.death
    H.log(string.format("[stackline] the death: body %d's left the screen f%s, body %s's line drawn f%s at $%04X "
      .. "(the stack's line stood at $%04X)", D.k, tostring(D.gone), tostring(D.wanted), tostring(D.got), D.at or 0,
      R.stackAt))
    H.assertEq(D.gone ~= nil, true, "control: the body in front died and left the screen")
    H.assertEq(#stack() >= 2, true, "control: two or more bodies still stand on the spot")
    H.assertEq(D.got ~= nil and D.fromT ~= nil and D.gotT - D.fromT <= DEATH_BOUND, true, string.format("RULE death: "
      .. "the next body's line within %d HUD ticks of the front one's leaving, an attack's raster aside (%s)",
      DEATH_BOUND, D.got and D.fromT and string.format("%d ticks, %d frames", D.gotT - D.fromT, D.got - D.gone)
      or "never"))
    H.assertEq(D.at, R.stackAt, "RULE death: the next body's line stands where the stack's stood")
    victim = nil
    R.target = { rests = {}, shoot = true }
  end),
  -- RULE target: the ice, then a Fight, each aimed where the cursor opens
  H.lazy(function()
    return H.kitBattle({ { who = caster.c, cmd = 0x02, spell = caster.spell, boost = 0, confirmWhen = rested(false) } },
      { idle = "defend", care = false, maxFrames = 12000, untilPlanDone = true })
  end),
  H.waitUntil(function() return R.target.cur == nil end, 1200, "the cursor gone, the front body's line back", 1),
  -- (the ice lands: the body it was aimed at loses a shield, so the next rest's count differs from the front's)
  H.waitUntil(function()
    local c = R.target.rests[1]
    return c == nil or c.n == nil or (shields(c.k) ~= c.n and not held(c.k))
  end, 2400, "the ice on the body behind took a shield, its hit shown", 1),
  H.kitBattle({ { who = EDGAR, cmd = 0x00, boost = 0, openWhen = rasterFresh, confirmWhen = rested(true, true) } },
    { idle = "defend", care = false, maxFrames = 40000, untilPlanDone = true }),
  H.waitUntil(function() return R.target.cur == nil end, 1200, "the cursor gone, the front body's line back", 1),
  H.call(function()
    local T = R.target
    H.assertEq(T.onFront or 0, 0, "control: the target cursor opens on a body behind the one in front (a front "
      .. "attack's right-most list)")
    H.assertEq(#T.rests >= 2, true, string.format("control: the cursor rested on a body behind twice (%d)", #T.rests))
    local differs, rtMove, rtLeave = false, false, false
    for i, c in ipairs(T.rests) do
      H.log(string.format("[stackline] cursor rest %d: body %d from f%d%s, its line f%s (count %s, the front's %s, "
        .. "its glyph f%s%s), the cursor gone f%s%s, the front body's line back f%s", i, c.k, c.f,
        c.rt and " (raster up)" or "", tostring(c.got), tostring(c.n), tostring(c.frontN), tostring(c.glyphF),
        c.glyphRt and " in the raster's map" or "", tostring(c.left), c.leftRt and " (raster up)" or "",
        tostring(c.back)))
      H.assertEq(c.got ~= nil and c.gotT - c.t <= TARGET_BOUND, true, string.format("RULE target: rest %d, body "
        .. "%d's line within %d HUD ticks of the cursor coming onto it%s (%s)", i, c.k, TARGET_BOUND,
        c.rt and ", an attack's raster up" or "", c.got and string.format("%d ticks, %d frames", c.gotT - c.t,
        c.got - c.f) or "never"))
      local gb = c.gotRt and GLYPH_FRAMES_RT or GLYPH_FRAMES
      H.assertEq(c.glyphF ~= nil and c.glyphF - c.got <= gb, true, string.format("RULE target: rest %d, the line's "
        .. "count shows body %d's %d shields within %d frames of its line (%s)", i, c.k, c.n or -1, gb,
        c.glyphF and string.format("%d frames", c.glyphF - c.got) or "never"))
      H.assertEq(c.back ~= nil and c.backT - c.leftT <= TARGET_BOUND, true, string.format(
        "RULE target: rest %d, the front body's line within %d HUD ticks of the cursor leaving%s (%s)", i,
        TARGET_BOUND, c.leftRt and ", an attack's raster up" or "", c.back and string.format("%d ticks, %d frames",
        c.backT - c.leftT, c.back - c.left) or "never"))
      differs = differs or c.n ~= c.frontN
      rtMove = rtMove or (c.rt and c.got ~= nil and c.gotRt)
      rtLeave = rtLeave or c.leftRt
    end
    H.assertEq(rtMove, true, "control: on a rest the cursor came onto the stack, and its line was the body's, "
      .. "while an attack's raster was up")
    H.assertEq(rtLeave, true, "control: on a rest the cursor left the stack while an attack's raster was up")
    H.assertEq(differs, true, "control: on a rest the body behind had other shields than the front one (the ice "
      .. "took one)")
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
    R.target = nil     -- (its rests are judged; the cursor's quick turns below are not rests)
    N.on, N.from, numHold = true, H.frame, true
  end),
  { tick = function()
      if not H.battleActive() or (#N.gaps >= NUM_WANT and H.frame > N.gaps[#N.gaps].f + 4) or H.frame - N.from > NUM_FRAMES then
        H.setPad({})
        return "done"
      end
      onOff()
      return "frame"
    end },
  H.call(function()
    N.on = false
    local seen = 0
    for _, g in ipairs(N.gaps) do if g.seen then seen = seen + 1 end end
    H.log(string.format("[stackline] the numerals under a hand-over: %d of %d monster lifts in %d frames (%d "
      .. "hand-overs) came inside one with the numeral at its rest, %d seen in OAM", #N.gaps, N.lifts,
      H.frame - N.from, N.swaps, seen))
    H.assertEq(#N.gaps >= NUM_WANT and seen == #N.gaps, true, string.format("control: the NMI came inside %d "
      .. "hand-overs of the line to a body with its numeral up", NUM_WANT))
    H.assertEq(N.bad == nil, true, "RULE numswap: a body's numeral rests above the stack's line while the line is "
      .. "being handed to it (" .. tostring(N.bad) .. ")")
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
  end),
  cursorOut(),
  H.call(function()
    local set = stack()
    local k = front(set)
    H.assertEq(#set >= 2, true, "control: two or more bodies still stand on the spot")
    local at = 0
    for _, j in ipairs(set) do if at == 0 then at = drawnOf(j) end end
    H.assertEq(at ~= 0, true, "control: the stack's line stands")
    G.top = lineTop(at)
    G.k, G.on, victim = k, true, k
    H.writeWord(0x3BFC + 2 * k, 1)
    H.log(string.format("[stackline] f%d body %d (in front) made to die: HP 1 (DECLARED)", H.frame, k))
  end),
  H.waitFrames(4),
  H.kitBattle({ { who = EDGAR, cmd = 0x09, row = AUTOCROSSBOW, boost = 0 } },
    { idle = "defend", care = false, maxFrames = 12000, untilPlanDone = true }),
  H.waitUntil(function() return not shown(G.k) end, 3000, "the front body gone", 1),
  H.waitFrames(8),
  H.call(function()
    local seen = 0
    for _, g in ipairs(G.gaps) do if g.seen then seen = seen + 1 end end
    H.assertEq(#G.gaps >= 1 and seen == #G.gaps, true, string.format("control: the NMI came with the front body's "
      .. "line closed, the next one's to come and a numeral at rest on the stack (%d, %d seen)", #G.gaps, seen))
    H.assertEq(G.bad == nil, true, "RULE numgone: the stack's numerals rest above the line to come while it has none "
      .. "(" .. tostring(G.bad) .. ")")
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
    H.assertEq(#stack() >= 2, true, "control: two bodies still stand on the spot")
    G.on, fightAt, hit = false, nil, false
    S.on, S.from = true, H.frame
  end),
  { tick = function()
      if not H.battleActive() or (#S.gaps > 0 and H.frame > S.gaps[1].f + 4) or H.frame - S.from > NUM_FRAMES then
        H.setPad({})
        return "done"
      end
      onOff()
      return "frame"
    end },
  H.call(function()
    S.on = false
    H.assertEq(#S.gaps == 1 and S.gaps[1].seen == true, true, "control: the NMI came right after the closing of the "
      .. "line of a body whose numeral is at rest")
    H.assertEq(S.bad == nil, true, "RULE numshut: the numeral of a body whose line was just closed rests above the "
      .. "line to come (" .. tostring(S.bad) .. ")")
    -- the frame the tick is held on ends with the old line closed and the new one not placed: the screen check says
    -- so, rightly, and it is this staging's doing.  That frame alone is taken out (it was clean before the stage)
    local W = H.hudScreen
    if W.bad == 1 and W.first == S.gaps[1].f - 1 and (W.firstWhy or ""):find("shown with a gauge, has no line", 1, true) then
      H.log(string.format("[stackline] the screen check's f%d is the staged hold's own: %s", W.first, W.firstWhy))
      W.bad, W.first, W.firstWhy = 0, nil, nil
    end
    H.log(string.format("[stackline] %d frames of the stack recorded; the screen check: %d frames, %d with a "
      .. "violation", R.frames, H.hudScreen.frames, H.hudScreen.bad))
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
    H.log("[stackline] PASSED")
  end),
})
