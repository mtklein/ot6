-- @suite savestate=battle_entry savestate=kolts_cave
-- battle_effectlines.lua -- the shield lines stay up while an attack plays
-- (#590).
--
-- v0.57 play: "shields and weaknesses disappear temporarily when attacks are
-- happening".  The lines are bg3 cells, and an attack's animation takes bg3
-- (16x16 tiles, its own scroll) whether or not it draws there, so every line
-- was hidden for its length: 163 of a Fire Beam's 339 frames.  Now hdma gives
-- each line's eight scanlines to a map of the lines' own while an effect has
-- the layer, except on the frames the effect's bg3 picture reaches them
-- (ot6_raster.asm).
--
-- Each case is played twice from the same state with the same input, the second
-- time with the lines hidden as they were (DECLARED, state_write_waivers.txt:
-- OT6_RT_STATE held at 3, "no line stands"); every frame from InitAnimType to
-- the animation's end (_c1b085) is read in the pixels:
--   RULE shown: the target's line is found on the screen on most of the frames
--     it is on the field for, and so are all the lines together;
--   RULE same: everything on the battlefield but the lines' own cells is the
--     picture the attack has with them hidden, frame by frame and 8 scanlines
--     at a time (the twin is looked for up to six frames either way: a dropped
--     frame shifts the effect against the rest).
-- The cases: the opening's beams, the first attacks a player makes, TERRA's
-- Fire Beam, Bolt Beam and Ice Beam at a Guard (bg1, bg3 and sprites, bg3
-- scrolled); and TERRA's Fire at a Cirpius (no bg3 picture at all).
-- DECLARED too: both sides' HP held, so that every attack leaves its target up.
-- Controls: the attack ran, for 40 frames or more; with the lines hidden none is
-- found; and the beams' bg3 picture did take a line's row on some frame.
-- Mutants (configure.py): rasteroff (the battlefield never divided) red at RULE
-- shown; rastercut (no picture is ever seen to reach a row) at RULE same.
local H = dofile("tools/tests/lib/ot6.lua")
local CASES = {
  { name = "Fire Beam", state = "build/states/battle_entry.mss.lua", npc = true, shown = 85, all = 75, picture = true,
    plan = { who = 0x00, cmd = 0x1D, mtek = 0, boost = 0 } },
  { name = "Bolt Beam", state = "build/states/battle_entry.mss.lua", npc = true, shown = 80, all = 70, picture = true,
    plan = { who = 0x00, cmd = 0x1D, mtek = 1, boost = 0 } },
  { name = "Ice Beam", state = "build/states/battle_entry.mss.lua", npc = true, shown = 85, all = 75, picture = true,
    plan = { who = 0x00, cmd = 0x1D, mtek = 2, boost = 0 } },
  { name = "Fire", state = "build/states/kolts_cave.mss.lua", shown = 75, all = 75,
    plan = { who = 0x00, cmd = 0x02, spell = 0x00, boost = 0 } },
}

local hold, hidden, rec, acting = false, false, nil, false
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end end
  for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 9000) end end
  if hidden then H.writeByte(H.HUD_RT_STATE, 3) end
  if rec and rec.on then H.requestRender() end
end, emu.eventType.startFrame)

-- the attack: the plan's own command, as the battle carries it out, then its
-- animation's frames (the last one it plays, past a caster's flourish)
local cur
emu.addMemoryCallback(function()
  local x = emu.getState()["cpu.x"] & 0xFF
  acting = cur ~= nil and x < 8 and H.readByte(0x3ED8 + x) == cur.plan.who and H.readByte(0xB5) == cur.plan.cmd
end, emu.callbackType.exec, H.sym("ExecCmd@battle_code"), H.sym("ExecCmd@battle_code"))
emu.addMemoryCallback(function()
  if acting then rec = { on = true, frames = {} } end
end, emu.callbackType.exec, H.sym("InitAnimType"), H.sym("InitAnimType"))
emu.addMemoryCallback(function()
  if rec and rec.on then rec.on = false end
end, emu.callbackType.exec, H.sym("_c1b085"), H.sym("_c1b085"))

-- one frame: which lines' leads are on the screen at their place, and a hash of
-- every 8-pixel band of the battlefield less the lines' cells
local function read()
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  local f = { found = {}, live = {}, hash = {} }
  local cut = {}
  for k = 0, 5 do
    local a = H.hudAt(k)
    if a ~= 0 and (H.readByte(0x201E) >> k) & 1 == 1 then
      local row, col = ((a - 0x5400) >> 5) & 31, a & 31
      f.live[k] = true
      cut[#cut + 1] = { row * 8 + 4, row * 8 + 16, (col - 2) * 8, (col + H.hudLast(k) + 1) * 8 }
      -- the lead's shape: every pixel of it at its place, one brightness over
      -- the field's (an effect's colour math tints the line)
      local n, on = 0, 0
      local word = H.readWord(H.HUD_LEADS + 2 * k)
      for _, p in ipairs(H.hudTemplate(word)) do
        local px = buf[(row * 8 + 6 + p[2]) * w + (col - 1) * 8 + p[1] + 1] or 0
        n = n + 1
        local r, g, b = px >> 16 & 255, px >> 8 & 255, px & 255
        local tr, tg, tb = p[3] >> 16 & 255, p[3] >> 8 & 255, p[3] & 255
        if r >= tr - 8 and g >= tg - 8 and b >= tb - 8 then on = on + 1 end
      end
      if n > 0 and on == n then f.found[k] = true end
    end
  end
  for band = 1, 18 do
    local h = 17
    for y = band * 8 + 7, band * 8 + 14 do
      for x = 8, 247 do
        local skip = false
        for _, c in ipairs(cut) do if y >= c[1] and y < c[2] and x >= c[3] and x < c[4] then skip = true end end
        if not skip then h = (h * 31 + (buf[y * w + x + 1] & 0xFFFFFF)) & 0xFFFFFFFFFFFF end
      end
    end
    f.hash[band] = h
  end
  return f
end
local taken = false
emu.addEventCallback(function()
  if not rec or not rec.on or not H.battleActive() or not H.frameDrawn() then return end
  rec.frames[#rec.frames + 1] = read()
  if H.readByte(H.HUD_RT_ON) ~= 0 then
    local n = H.readByte(H.HUD_RT_ROWS)
    if n > 0 and H.readByte(H.HUD_RT_SHOWN) & ((1 << n) - 1) ~= (1 << n) - 1 then taken = true end
  end
  if #rec.frames == 45 then H.screenshot("effectlines_" .. cur.name:gsub("%W", "") .. (hidden and "_hidden" or "")) end
end, emu.eventType.endFrame)

local steps = { H.waitFrames(20) }
local function add(s) steps[#steps + 1] = s end
for _, c in ipairs(CASES) do
  local runs, target = {}, nil
  for pass = 1, 2 do
    add(H.loadState(c.state))
    add(H.waitFrames(10))
    add(H.call(function() cur, rec, hidden, hold, taken, acting = c, nil, pass == 2, false, pass == 2 and taken, false end))
    add(c.npc and H.enterEncounter() or H.paceToEncounter("effectlines", 0))
    add(H.waitUntil(function() return H.battleActive() end, 1500, c.name .. ": the battle is up", 2))
    add(H.lazy(function()
      hold = true
      for m = 5, 0, -1 do
        if (H.readByte(0x3AA8 + 2 * m) & 1) == 1 and H.readWord(0x3BFC + 2 * m) > 0 then target = m end
      end
      local p = {}
      for k, v in pairs(c.plan) do p[k] = v end
      p.slot = target
      local function over() return rec ~= nil and not rec.on and H.readByte(0x57BF) == 0 end
      return H.kitBattle({ p }, { idle = "defend", care = false, maxFrames = 12000, untilPlanDone = true,
        planDone = over, giveUp = over })
    end))
    add(H.call(function() hold = false; runs[pass] = rec.frames; cur = nil end))
  end
  add(H.call(function()
    local a, b = runs[1], runs[2]
    local live, all, mine, bare, ghost = 0, 0, 0, 0, 0
    for _, f in ipairs(a) do
      for k in pairs(f.live) do live = live + 1; if f.found[k] then all = all + 1 end end
      if f.live[target] then bare = bare + 1; if f.found[target] then mine = mine + 1 end end
    end
    for i, f in ipairs(b) do if i > 5 then for _ in pairs(f.found) do ghost = ghost + 1 end end end
    local off, first = 0, nil
    for i, f in ipairs(a) do
      local same = true
      for band = 1, 18 do
        local twin = false
        for d = -6, 6 do if b[i + d] and b[i + d].hash[band] == f.hash[band] then twin = true; break end end
        if not twin then same = false; break end
      end
      if not same then off = off + 1; first = first or i end
    end
    local pm, pa = 100 * mine / math.max(1, bare), 100 * all / math.max(1, live)
    H.log(string.format("[effectlines] %s: %d frames of animation (%d with the lines hidden); the target's line on the "
      .. "screen on %.0f%% of them, all lines %.0f%%; a picture took a line's row: %s; frames that differ: %d%s; lines "
      .. "found in the hidden run: %d", c.name, #a, #b, pm, pa, tostring(taken), off,
      first and " (first " .. first .. ")" or "", ghost))
    H.assertEq(#a >= 40 and #b >= 40, true, c.name .. ": control: the attack played, 40 frames or more")
    H.assertEq(ghost, 0, c.name .. ": control: no line is found while they are hidden")
    H.assertEq(off, 0, "RULE same: " .. c.name .. ": the picture outside the lines is the one it has with them hidden")
    H.assertEq(pm >= c.shown, true, string.format("RULE shown: %s: the target's line is up on %d%% of the animation or more "
      .. "(%.0f%%)", c.name, c.shown, pm))
    H.assertEq(pa >= c.all, true, string.format("RULE shown: %s: every line is, on %d%% (%.0f%%)", c.name, c.all, pa))
    if c.picture then H.assertEq(taken, true, c.name .. ": control: its bg3 picture took a line's row on some frame") end
  end))
end
H.run({ maxFrames = 60000 }, steps)
