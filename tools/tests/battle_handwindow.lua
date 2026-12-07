-- @suite savestate=battle_entry
-- battle_handwindow.lua -- the R-Hand/L-Hand window and the shield lines' second
-- map keep out of each other's way (#590).
--
-- In battle, Item and then Up past the list's first row opens a window with the
-- character's two hands.  Its heading ("R-Hand", "L-Hand") is sent to the menu
-- map's second screen once, as the battle starts, and its names when it opens.
-- While an attack plays the lines are shown from rows of that same screen, and
-- the first version of them used the window's: the heading was cleared for good,
-- the lines stood inside the window, and the weapons' names stood on the field
-- during the next attack, from the game's first fight on.
--
-- The opening's two Guards, by the menus: the window opened and closed; a beam
-- that kills a Guard (DECLARED, tools/state_write_waivers.txt: its HP at 1, the
-- party's and the other's held), so the lines are laid out again; the window
-- again; and another beam.  Read in the pixels (on the field by shape, light on
-- dark: a beam's colour math tints what it passes over), of every frame:
--   RULE window: both times, the open window shows "Hand" twice and both hands'
--     names, and no shield;
--   RULE field: while either beam plays, no "Hand" and no hand's name stands on the
--     battlefield, and a shield does.
-- Controls: the two Guards' lines are up before; one Guard fell; frames with the
-- lines' rows cut out of the beam, 60 or more each time.
-- Mutants (configure.py): rasterhand (the lines' rows back on the window's) red at
-- RULE window; rasternames (the lines' scanlines shown from the names' rows) at
-- RULE field.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, STATE, ACTOR, CURSOR = 0x7BCA, 0x7BC2, 0x62CA, 0x890F
local ITEMS, HANDS, COMMANDS, TARGET, MTEK = 0x0A, 0x0C, 0x05, 0x38, 0x2A
local VR = emu.memType.snesVideoRam
local EMBLEM = 0x2171

local weak, hold = nil, false
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end end
  for m = 0, 5 do
    if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, m == weak and 1 or 9000) end
  end
end, emu.eventType.startFrame)

-- a run of map words found on the screen, 8 pixels apart: how many times, and
-- in which buffer rows ("lo" to "hi")
local function runs(buf, w, words, lo, hi)
  local n = 0
  for _, p in ipairs(H.hudFind(buf, w, H.hudTemplate(words[1]), hi)) do
    if p[2] >= lo then
      local ok = true
      for i = 2, #words do
        local t = H.hudTemplate(words[i])
        for _, q in ipairs(t) do
          local px = buf[(p[2] + q[2]) * w + p[1] + (i - 1) * 8 + q[1] + 1]
          if px == nil or px & 0xFFFFFF ~= q[3] then ok = false; break end
        end
        if not ok then break end
      end
      if ok then n = n + 1 end
    end
  end
  return n
end
-- the same on the battlefield, by shape: every light pixel of the cells light, and
-- every dark one darker than them all.  Text stands on the map's 8-pixel columns
local shapes = {}
local function shape(words)
  local key = table.concat(words, ",")
  if not shapes[key] then
    local s = { light = {}, dark = {} }
    for i, w in ipairs(words) do
      for _, q in ipairs(H.hudTemplate(w)) do
        local g = q[3] >> 8 & 255
        local l = g >= 180 and s.light or g < 80 and s.dark or nil
        if l then l[#l + 1] = { q[1] + 8 * (i - 1), q[2] } end
      end
    end
    shapes[key] = s
  end
  return shapes[key]
end
local function onField(buf, w, words)
  local s, n = shape(words), 0
  if #s.light == 0 or #s.dark == 0 then return 0 end
  for y = 40, 150 do
    for x = 0, w - 8 * #words, 8 do
      local low, ok = 255, true
      for _, q in ipairs(s.light) do
        local g = buf[(y + q[2]) * w + x + q[1] + 1] >> 8 & 255
        if g < 170 then ok = false; break end
        if g < low then low = g end
      end
      if ok then
        for _, q in ipairs(s.dark) do
          if (buf[(y + q[2]) * w + x + q[1] + 1] >> 8 & 255) > low - 30 then ok = false; break end
        end
        if ok then n = n + 1 end
      end
    end
  end
  return n
end
local HAND = { 0x2187, 0x219A, 0x21A7, 0x219D }           -- "Hand" in the battle font

-- the names the window shows: the first four letters of each hand's, as the map
-- has them in the window's rows (letters only: $80 on)
local names = {}
local function readNames()
  names = {}
  for _, x in ipairs({ 0, 16 }) do
    for r = 18, 19 do
      local t = {}
      for c = x, x + 15 do
        local v = emu.readWord((0x7C00 + r * 32 + c) * 2, VR)
        if v & 0xFF >= 0x80 and v & 0xFF < 0xD4 then t[#t + 1] = v elseif #t > 0 then break end
      end
      if #t >= 4 then names[#names + 1] = { t[1], t[2], t[3], t[4] } end
    end
  end
end

local function look(tag)
  return H.call(function()
    local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
    if #names == 0 then readNames() end
    local hand, sh, nm = runs(buf, w, HAND, 159, 230), #H.hudFind(buf, w, H.hudTemplate(EMBLEM), 230), 0
    for _, p in ipairs(H.hudFind(buf, w, H.hudTemplate(EMBLEM), 230)) do if p[2] < 159 then sh = sh - 1 end end
    for _, t in ipairs(names) do nm = nm + (runs(buf, w, t, 159, 230) > 0 and 1 or 0) end
    H.log(string.format("[hand] %s: \"Hand\" %d times in the window, %d of %d names, %d shields", tag, hand, nm, #names, sh))
    H.screenshot("handwindow_" .. tag:gsub(" ", "_"))
    H.assertEq(hand, 2, "RULE window: " .. tag .. ": the heading reads R-Hand and L-Hand")
    H.assertEq(#names > 0 and nm == #names, true, "RULE window: " .. tag .. ": the hands' names are there")
    H.assertEq(sh, 0, "RULE window: " .. tag .. ": no shield stands in the window")
  end)
end

-- the menus, one press in ten frames
local t, still, last = 0, 0, nil
local function press(b) t = t + 1; H.setPad(t % 12 < 4 and { [b] = true } or {}) end
local function toWindow(what)
  local open = 0
  return H.driveUntil(function()
    open = H.readByte(STATE) == HANDS and open + 1 or 0
    return open >= 40
  end, 4000, { H.call(function()
    local st = H.readByte(STATE)
    still, last = st == last and still + 1 or 0, st
    if H.readByte(MENU) == 0 then H.setPad({}); return end
    if st == COMMANDS then
      local r = H.readByte(CURSOR + (H.readByte(ACTOR) & 3)) & 3
      local item
      for i = 0, 3 do if H.readByte(0x202E + (H.readByte(ACTOR) & 3) * 12 + i * 3) == 0x01 then item = i end end
      if r == item then press("a") else press("down") end
    elseif st == ITEMS then press("up")
    elseif st == MTEK or st == TARGET or still > 30 then press("b")      -- (a window the last turn left open, as Def.'s)
    else H.setPad({}) end
  end) }, what)
end
local function toField(what)
  return H.driveUntil(function() return H.readByte(STATE) == COMMANDS or H.readByte(MENU) == 0 end, 2000, { H.call(function()
    local st = H.readByte(STATE)
    if st == HANDS then press("down") elseif st == ITEMS then press("b") else H.setPad({}) end
  end) }, what)
end

-- a beam, and what stands on the field while it plays
local watch
emu.addEventCallback(function() if watch then H.requestRender() end end, emu.eventType.startFrame)
emu.addEventCallback(function()
  if not watch or not H.battleActive() or not H.frameDrawn() or H.readByte(H.HUD_RT_ON) == 0 then return end
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  watch.n = watch.n + 1
  local text = onField(buf, w, HAND)
  for _, q in ipairs(names) do text = text + onField(buf, w, q) end
  if text > 0 then watch.name = watch.name + 1; watch.first = watch.first or H.frame end
  if onField(buf, w, { EMBLEM }) > 0 then watch.shield = watch.shield + 1 end
  if watch.n == 30 then H.screenshot("handwindow_beam_" .. watch.tag:gsub(" ", "_")) end
end, emu.eventType.endFrame)
local function beam(tag, slot)
  return H.seqStep({
    H.call(function() watch = { n = 0, name = 0, shield = 0, tag = tag } end),
    H.lazy(function()
      local s = slot()
      local f0 = nil
      local function over()
        if watch.n > 60 and H.readByte(H.HUD_RT_ON) == 0 and H.readByte(0x57BF) == 0 then f0 = f0 or H.frame end
        return f0 ~= nil and H.frame > f0 + 60
      end
      return H.kitBattle({ { who = 0x00, cmd = 0x1D, mtek = 0, boost = 0, slot = s } }, { idle = "defend", care = false,
        maxFrames = 9000, untilPlanDone = true, planDone = over, giveUp = over })
    end),
    H.call(function()
      local r = watch
      watch = nil
      H.log(string.format("[hand] the beam %s the window: %d frames with the lines' rows cut out; the window's text on the field on "
        .. "%d%s, a shield on %d", tag, r.n, r.name, r.first and " (first f" .. r.first .. ")" or "", r.shield))
      H.assertEq(r.n >= 60, true, "control: the beam played, the lines' rows cut out of it, 60 frames")
      H.assertEq(r.name, 0, "RULE field: none of the window's text stands on the battlefield (the beam " .. tag .. ")")
      H.assertEq(r.shield * 10 >= r.n * 8, true, "RULE field: a shield does (the beam " .. tag .. ")")
    end),
  })
end
local function guards()
  local g = {}
  for m = 0, 5 do if (H.readByte(0x3AA8 + 2 * m) & 1) == 1 and H.readWord(0x3BFC + 2 * m) > 0 then g[#g + 1] = m end end
  return g
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState("build/states/battle_entry.mss.lua"),
  H.waitFrames(10),
  H.enterEncounter(),
  H.waitUntil(function() return H.battleActive() and H.fieldHudPresent() end, 3000, "the Guards' lines are up", 5),
  H.call(function()
    hold = true
    H.assertEq(#guards(), 2, "control: two Guards stand")
  end),
  toWindow("the hands' window"),
  H.call(H.requestRender), H.waitFrames(1),
  look("at first"),
  toField("the window closed"),
  H.call(function() weak = guards()[1] end),
  beam("after", function() return weak end),
  H.waitUntil(function() return #guards() == 1 end, 900, "a Guard fell", 1),
  H.call(function() weak = nil end),
  H.waitFrames(60),
  toWindow("the hands' window again"),
  H.call(H.requestRender), H.waitFrames(1),
  look("after a Guard fell"),
  toField("the window closed again"),
  beam("after the second look at", function() return guards()[1] end),
})
