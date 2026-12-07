-- @suite savestate=kolts_cave
-- battle_hudanim16: the under-enemy hud must never render while the
-- battlefield BG3 is in 16x16 tile mode.
--
-- Battle animation inits flip the battlefield's $2105 shadow ($896F) to
-- 16x16 BG3 tiles while an effect uses BG3 as its canvas or color-math mask.
-- Vanilla clears the field map first and its $01EE fill is priority-clear,
-- so it is invisible under the battle bg, but OT6's hud cells are
-- priority-set, and a 16x16 map cell renders at doubled size and position,
-- pulling three neighbor tiles.  Any live hud line inside the effect's
-- scroll window becomes doubled break-icon blocks flanked by neighbor junk.
--
-- The fix (Ot6BgHudFlush_ext): while $896F bit $40 is up, the flush veils
-- every live line with vanilla's $01EE fill, the same veil entry and exit
-- effects and dialogue windows get, and repaints as soon as the mode
-- comes back.
--
-- kolts_cave's natural pool is Cirpius x3: pace into the fight, let the
-- entry finish, then run ~2 player turns with Terra casting (her spells
-- carry the 16x16-with-priority anims) under a per-frame watch, the
-- Cirpii's HP raised to 30,000 as it opens (declared, #571 review: a draw
-- where her spells end the fight inside it leaves no line to watch):
--   * invariant: on every mid-fight frame with $896F bit6 set and BG3 on
--     the battlefield main screen, no live hud line cell in vram holds a
--     painted OT6 glyph (attr $21 plus a claimed char).
--   * positive controls: >= 24 such 16x16 frames sampled, at
--     least one with a live veiled line ($01EE at cur, which shows the veil
--     painted rather than the lines being disabled); the dialogue latch
--     $64D5 stays 0 the whole run, which is the no-dialogue clause; the
--     hud is present before and after; glyphCanary at the end.
--
-- And the frame the mode flips in.  The main loop writes $896F at any moment,
-- and the field's hdma loads $2105 at line 0 and again at line 100, so a flip
-- above line 100 drew the rest of that frame doubled with the lines still in
-- the map: the Tentacles' second body's line stood at x=224 on the last field
-- row for a frame (battle_tentacles on v0.57's candidate, f22297).  The hdma
-- reads the copy the flush takes (OT6_BGMODE).  DECLARED: after the watch, on
-- a quiet field, bit 6 is written into $896F between the flush and line 100
-- (at Ot6FramePost_ext, which the NMI reaches after it), as an animation's
-- init writes it, and taken out three frames later; four times.
--   RULE flip: the frame the flip lands in shows every line's lead where the
--     frame before had it, and no other (read in the pixels, H.hudFind), and
--     so does the frame after, the first in 16x16 tiles (#590: the lines' rows
--     are cut out of the effect's bg3).
--   Controls: the write above line 100 or in the vblank before it; a line's
--     lead below line 100.
-- Mutant bgmode (configure.py: the hdma's two loads of $896F itself) red there.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/kolts_cave.mss.lua"
local VR  = emu.memType.snesVideoRam
local ROM = emu.memType.snesPrgRom
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local CHARIX = 0x3ED9
local CMDTBL = 0x202E
local ST_SPELL, ST_TGT = 0x0e, 0x38

local function map() return H.mapId() & 0x1ff end

-- OT6-claimed glyph chars, read from rom
local claimed = nil
local function claimedCharSet()
  return H.ot6ClaimedChars()     -- from the ROM's cell tables (#397)
end

-- ------------------------------------------------------------- watcher --
local frames16, veiled16, violations, dlgSeen = 0, 0, 0, 0
local violShots = 0
local function watchFrame()
  if H.readByte(0x64d5) ~= 0 then dlgSeen = dlgSeen + 1 end
  if H.readByte(0x57be) ~= 0 then return end          -- entry/exit veil: not ours
  local m2105 = H.readByte(0x896f)
  local main = H.readByte(0x898d)
  if m2105 % 128 < 64 or (main % 8) < 4 then return end
  frames16 = frames16 + 1
  for s = 0, 5 do
    local cur = H.readWord(H.shadowLine(s))
    if cur ~= 0 then
      local lineVeiled = true
      for k = 0, 4 do
        local lo = emu.read((cur + k) * 2, VR)
        local hi = emu.read((cur + k) * 2 + 1, VR)
        if (hi & 0x21) == 0x21 and claimed[lo] then
          violations = violations + 1
          if violations <= 6 then
            H.log(string.format(
              "VIOLATION: 16x16 frame (2105=%02x main=%02x) but hud line %d "
              .. "cell +%d at %04x holds painted glyph %02x", m2105, main, s,
              k, cur + k, lo))
          end
          if violShots < 3 then
            violShots = violShots + 1
            H.screenshot(string.format("hudanim16_viol%d", violShots))
          end
        end
        if not (hi == 0x01 and lo == 0xee) then lineVeiled = false end
      end
      if lineVeiled then veiled16 = veiled16 + 1 end
    end
  end
end

-- --------------------------------------------------------- menu driver --
-- Terra casts her first spell every turn; everyone else Fights.  The command
-- cursor skips blank ($ff) rows.  12-frame cadence: hold 4, release 8.
local function bcmd(slot, i) return H.readByte(CMDTBL + slot*12 + i*3) end
local lastSt, lastActor, phase = -1, -1, 0
local function driveMenus()
  if H.readByte(MENU) == 0 then lastSt, lastActor, phase = -1, -1, 0 return nil end
  local st = H.readByte(MSTATE)
  local actor = H.readByte(ACTOR)
  if st ~= lastSt or actor ~= lastActor then lastSt, lastActor, phase = st, actor, 0 end
  phase = phase + 1
  local step = math.floor((phase - 1) / 12) + 1
  if ((phase - 1) % 12) >= 4 then return nil end
  if H.readByte(CHARIX + actor*2) == 0x00 then
    if st == ST_SPELL or st == ST_TGT then return {"a"} end
    local downs, seen = nil, 0
    for i = 0, 3 do
      local c = bcmd(actor, i)
      if c == 0x02 then downs = seen end
      if c ~= 0xff then seen = seen + 1 end
    end
    if downs == nil then return {"a"} end
    if step <= downs then return {"down"} end
    return {"a"}
  end
  return {"a"}
end

-- --------------------------------------------- the frame a flip lands in --
local FL = { log = {} }
emu.addMemoryCallback(function()
  if FL.want == "on" then
    -- declared staging (tools/state_write_waivers.txt): an animation's flip
    H.writeByte(0x896f, H.readByte(0x896f) | 0x40)
    FL.want, FL.line = nil, emu.getState()["ppu.scanline"]
  elseif FL.want == "off" then
    H.writeByte(0x896f, H.readByte(0x896f) & 0xBF)
    FL.want = nil
  end
end, emu.callbackType.exec, H.sym("Ot6FramePost_ext"), H.sym("Ot6FramePost_ext"))
-- every shield emblem on the screen, as "x,y" words
local function leads()
  local t, low = {}, false
  for _, m in ipairs(H.hudFind(emu.getScreenBuffer(), emu.getScreenSize().width, H.hudTemplate(0x2171), 159)) do
    t[#t + 1] = m[1] .. "," .. m[2]
    if m[2] >= 108 then low = true end    -- (the buffer is the picture 7 rows down)
  end
  table.sort(t)
  return table.concat(t, " "), low
end
local quiet = 0
emu.addEventCallback(function() if FL.on then H.requestRender() end end, emu.eventType.startFrame)
emu.addEventCallback(function()
  if not FL.on or not H.frameDrawn() then return end
  if FL.state == nil then
    local busy = H.readByte(0x57BF) ~= 0 or H.readByte(0x57BE) ~= 0 or H.readByte(0x896f) ~= 0x09
    quiet = busy and 0 or quiet + 1
    if quiet >= 12 then
      FL.before, FL.low = leads()
      if FL.before ~= "" then FL.want, FL.line, FL.state = "on", nil, 0 end
    end
    return
  end
  if not FL.line then return end                       -- the write has not come yet
  FL.state = FL.state + 1
  if FL.state == 1 then FL.f, FL.seen = H.frame, (leads())
  elseif FL.state == 2 then FL.after = (leads())
  elseif FL.state == 3 then FL.want = "off"
  elseif FL.state == 8 then
    FL.log[#FL.log + 1] = { at = FL.line, f = FL.f, before = FL.before, seen = FL.seen, after = FL.after, low = FL.low }
    FL.state, quiet = nil, 0
    if #FL.log >= 4 then FL.on = false end
  end
end, emu.eventType.endFrame)
local function flips()
  return H.seqStep({
    H.call(function() H.setPad({}); FL.on = true end),
    H.waitUntil(function() return #FL.log >= 4 end, 4000, "four flips on a quiet field", 1),
    H.call(function()
      for i, r in ipairs(FL.log) do
        H.log(string.format("[hudanim16] flip %d at line %d: the leads before {%s}, on the flip's frame f%d {%s}, the "
          .. "frame after {%s}", i, r.at, r.before, r.f, r.seen, r.after))
        H.assertEq(r.at >= 225 or r.at < 100, true, "control: the flip came after the flush and above line 100")
        H.assertEq(r.low, true, "control: a line's lead stands below line 100")
        H.assertEq(r.seen, r.before, "RULE flip: the frame the flip lands in shows every line where it was")
        H.assertEq(r.after, r.before, "RULE flip: and so does the next one, in 16x16 tiles")
      end
    end),
  })
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(20),
  H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000,
    "field control in cave 96"),
  H.call(function() H.assertEq(map(), 96, "kolts_cave on map 96") end),

  -- pace the auto-detected lane until an encounter loads
  (function()
    local battN, waited, lane = 0, 0, nil
    local BACK = { left = "right", right = "left", up = "down", down = "up" }
    return H.driveUntil(function()
      waited = waited + 1
      battN = H.battleLoadStarted() and battN + 1 or 0
      if battN >= 1 then H.setPad({}) return true end
      if map() ~= 96 then error("paced off map 96 (now " .. map() .. ")", 0) end
      return waited >= 8000
    end, 8600, {
      H.call(function()
        if not (H.hasControl() and H.tileAligned()) then H.setPad({}) return end
        local x, y = H.fieldX(), H.fieldY()
        if lane == nil then
          for _, d in ipairs({ "right", "left", "up", "down" }) do
            if H.canStep(x, y, d) then lane = { ax = x, ay = y, out = d, back = BACK[d] } break end
          end
        end
        H.setPad({ [(x == lane.ax and y == lane.ay) and lane.out or lane.back] = true })
      end),
      H.waitFrames(1),
    }, "a cave encounter fires")
  end)(),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 900, "battle armed", 5),
  H.call(function() claimed = claimedCharSet() end),

  -- let the entry (and its veil) finish; the hud must be up before the watch
  H.waitUntil(function()
    return H.readByte(0x57be) == 0 and H.fieldHudPresent()
  end, 1200, "entry done, hud painted", 5),

  -- ~2 player rounds under the per-frame watch, the whole 2600 frames.  On a
  -- draw where Terra's spells end the fight inside them (#571's trial of
  -- Octopath's numbers dealt one) the repaint below has no line to repaint:
  -- so each Cirpius's HP is raised to 30,000 as the watch opens (DECLARED,
  -- tools/state_write_waivers.txt), and the watch is whole on every draw.
  -- The flush is what is watched, not the kill.
  (function()
    local n, held = 0, false
    local function hold()
      if held then return end
      held = true
      for s = 0, 5 do
        if H.monStanding(s) then H.writeWord(0x3BFC + s * 2, 30000) end
      end
      H.log("[hudanim16] every standing Cirpius's HP := 30000 as the watch opens (declared)")
    end
    return H.driveUntil(function()
      n = n + 1
      return n >= 2600
    end, 3200, {
      H.call(function()
        hold()
        watchFrame()
        local b = driveMenus()
        if b then H.setPad(b) else H.setPad({}) end
      end),
      H.waitFrames(1),
    }, "watched rounds")
  end)(),
  H.call(function() H.setPad({}) end),

  H.call(function()
    H.log(string.format("[hudanim16] frames16=%d veiled16=%d violations=%d dlgSeen=%d",
      frames16, veiled16, violations, dlgSeen))
    H.assertEq(dlgSeen, 0,
      "no dialogue window all run -- this is the no-dialogue reproduction")
    H.assertEq(frames16 >= 24, true,
      "sampled >= 24 mid-fight bg3-16x16 frames (got " .. frames16 ..
      ") -- else the invariant never ran")
    H.assertEq(violations, 0,
      "no hud cell rendered from a painted glyph during bg3-16x16 frames (" ..
      violations .. " violations)")
    H.assertEq(veiled16 >= 1, true,
      "at least one live line read veiled ($01EE) inside the window -- the " ..
      "veil painted, the lines were not merely disabled")
  end),

  -- the hud must come back once the effect ends
  H.waitUntil(function()
    return H.readByte(0x896f) % 128 < 64 and H.fieldHudPresent()
  end, 900, "hud repaints after the effect", 5),
  H.call(function()
    H.glyphCanary()
    H.screenshot("hudanim16_settled")
  end),

  -- the frame a flip lands in
  flips(),
})
