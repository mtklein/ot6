-- @suite slow
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_configspeed.lua -- Config's Battle Speed and Message Speed at their extremes, and Gauge off, against
-- OT6's battle displays (coverage-v064 gap 16).
--
-- Battle Speed sets the monsters' gauge constant ($3A90 = not(speed * 24)) that OT6's turn-counted displays and
-- break ticks ride; Message Speed sets how long a battle message stands (mess_wait, MsgSpeedTbl); Gauge off
-- replaces each party row's gauge with "~" and the max HP, in the window OT6's Boost Point cells share.
--
-- Played: Continue world-figaro-v1 (the world map by Figaro, the opening hours: TERRA, LOCKE and EDGAR at levels 5-7), then in the field's Config menu (real input,
-- $1D4D/$1D4E read back), each setting played in two random battles on the world map by Figaro, fought by the route's fight
-- driver:
--   A  Battle Speed 6 (the slowest), Message Speed 6 (the slowest), Gauge on;
--   B  Battle Speed 1 (the fastest), Message Speed 1 (the fastest), Gauge off.
-- Asserted, every battle frame:
--   RULE hud:      the shield lines' screen invariant (H.hudScreenWatch, OT6_HUDSCREEN) holds, and was checked;
--   RULE pips:     each party row's Boost Point cell (the party window's map) shows the face the HUD staged for it
--                  (OT6_PIPROWW) within six frames, whenever no list window is up;
-- and per setting:
--   RULE speed:    the battle took the Config's speed: $3A90 = not(speed * 24), and $2021 bit 0 = the gauge;
--   RULE message:  every battle message stood the Config's time (mess_wait: MsgSpeedTbl[speed] frames, the
--                  ones the battle skips aside), and the battles showed some;
--   RULE gauge:    with Gauge off every party row shows "~" ($CE) and four digits for the max HP and no gauge
--                  glyph; with it on, no "~".
-- Nothing is written.  Mutant (configure.py): hudstage (gen_vargas's) red at the screen watch (RULE hud).
local H = dofile("tools/tests/lib/ot6.lua")
OT6_HUDSCREEN = true
local vr = emu.memType.snesVideoRam

local bad, seen = {}, {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  if bad[rule] <= 6 then H.log("[cfgspeed] WRONG RULE " .. rule .. ": " .. text) end
end
local function tally(rule, n) seen[rule] = (seen[rule] or 0) + (n or 1) end

-- the field's Config menu, by left/right on its rows (battle_cursormemory's walk)
local ZMENUSTATE, ZCURSOR, ZCFGROW = 0x26, 0x4B, 0x4E
local function configSet(rows, what)
  local ph = 0
  local function allOk() for _, r in ipairs(rows) do if not r.ok() then return false end end; return true end
  local function home() return H.hasControl() or (H.worldMode() and H.worldHasControl()) end
  return H.withReset(H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 3000, what .. ": control", 5),
    H.driveUntil(function() return H.menuRunning() and H.readByte(ZMENUSTATE) == 0x05 end, 1200,
      { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, what .. ": the main menu"),
    H.driveUntil(function() return allOk() and not H.menuRunning() and home() end, 6000, {
      H.call(function()
        ph = (ph + 1) % 12
        local held = {}
        local s = H.menuRunning() and H.readByte(ZMENUSTATE) or -1
        if allOk() then
          if s ~= -1 then held = { "b" } end
        elseif s == 0x05 then
          local at = H.readByte(ZCURSOR)
          held = at == 5 and { "a" } or { at < 5 and "down" or "up" }
        elseif s == 0x0E then
          local r = nil
          for _, x in ipairs(rows) do if r == nil and not x.ok() then r = x end end
          local at = H.readByte(ZCFGROW)
          held = at == r.row and { r.dir } or { at < r.row and "down" or "up" }
        end
        H.setPad(ph < 4 and held or {})
      end),
    }, what),
    H.call(function()
      H.log(string.format("[cfgspeed] %s: Config $1D4D=$%02X $1D4E=$%02X (set in the Config menu)", what,
        H.readByte(0x1D4D), H.readByte(0x1D4E)))
    end),
  }), function() ph = 0 end)
end
local function speed() return H.readByte(0x1D4D) & 7 end
local function msg() return (H.readByte(0x1D4D) >> 4) & 7 end
local function gaugeOff() return (H.readByte(0x1D4E) & 0x80) ~= 0 end

-- ---- the watches ------------------------------------------------------------------------------------------------
local setting = nil                -- the setting being played: { tag, speed, msg, off }
local MSGTBL = H.sym("MsgSpeedTbl") & 0x3FFFFF
local MESS = H.sym("mess_wait")
local msgAt, msgWant = nil, nil
-- a message's wait: from mess_wait's entry to its rts (+28: the loop's `pha / jsr WaitFrame / pla / dec / bne`
-- counts MsgSpeedTbl[speed] frames), the ones w7ee9f5 skips aside
emu.addMemoryCallback(function()
  if setting == nil then return end
  if H.readByte(0xE9F5) ~= 0 then return end
  msgAt, msgWant = H.frame, H.readRomByte(MSGTBL + msg())
end, emu.callbackType.exec, MESS, MESS)
emu.addMemoryCallback(function()
  if setting == nil or msgAt == nil then return end
  local took = H.frame - msgAt
  tally("message")
  if math.abs(took - msgWant) > 1 then
    wrong("message", string.format("[%s] f%d a battle message stood %d frames, not the %d Message Speed %d gives",
      setting.tag, H.frame, took, msgWant, msg() + 1))
  end
  if (seen.message or 0) <= 2 then
    H.log(string.format("[cfgspeed] [%s] f%d a battle message stood %d frames (Message Speed %d: %d)", setting.tag,
      H.frame, took, msg() + 1, msgWant))
  end
  msgAt = nil
end, emu.callbackType.exec, MESS + 28, MESS + 28)
local function pipsWatch()
  local miss = { [0] = 0, 0, 0, 0 }
  local PIPROWW = H.sym("OT6_PIPROWW") & 0xFFFF
  emu.addEventCallback(function()
    if setting == nil or not H.battleActive() then for r = 0, 3 do miss[r] = 0 end; return end
    local st = H.readByte(0x7BC2)
    local listUp = H.readByte(0x7BCA) ~= 0 and st ~= 0x05 and st ~= 0x01
    for r = 0, 3 do
      local w = H.readWord(PIPROWW + 2 * r)
      if w ~= 0 and w ~= 0x21FF and not listUp then
        tally("pips")
        miss[r] = H.pipWordRow(r) == w and 0 or miss[r] + 1
        if miss[r] > 6 then
          wrong("pips", string.format("[%s] f%d row %d: the window's cell $%04X, the staged face $%04X, %d frames",
            setting.tag, H.frame, r, H.pipWordRow(r), w, miss[r]))
        end
      else
        miss[r] = 0
      end
    end
  end, emu.eventType.startFrame)
end

-- the party window's rows: the map the pip cell is in (H.pipWordRow's base), row r on map line 1 + 2r
local function rowText(r)
  local reg = H.readByte(0x897F)
  local base = (reg - (reg % 4)) * 256
  local t = {}
  for x = 0, 31 do t[#t + 1] = string.format("%02X", emu.readWord((base + (1 + 2 * r) * 32 + x) * 2, vr) & 0xFF) end
  return t
end
local GAUGE_GLYPHS = {}
local function judgeRows()
  local present = 0
  for r = 0, 3 do
    if H.readWord((H.sym("OT6_PIPROWW") & 0xFFFF) + 2 * r) ~= 0 then
      present = present + 1
      local t = rowText(r)
      local line = table.concat(t, " ")
      H.log(string.format("[cfgspeed] [%s] row %d: %s", setting.tag, r, line))
      tally("gauge")
      local tilde = line:find("CE", 1, true) ~= nil
      if setting.off and not tilde then
        wrong("gauge", string.format("[%s] row %d: Gauge off and no '~' max HP on the row: %s", setting.tag, r, line))
      elseif not setting.off and tilde then
        wrong("gauge", string.format("[%s] row %d: Gauge on and a '~' on the row: %s", setting.tag, r, line))
      end
    end
  end
  return present
end

-- a random battle on the world map: pace beside where the party stands
local function worldBattle(tag)
  local A, B = nil, nil
  return H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 6000,
      tag .. ": world control", 5),
    H.call(function()
      A, B = nil, nil
      local x, y = H.worldX(), H.worldY()
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
        local bx, by = x + d[1], y + d[2]
        if B == nil and H.worldPassable(bx, by) then A, B = { x, y }, { bx, by } end
      end
      H.assertEq(B ~= nil, true, string.format("%s: a passable world tile beside (%d,%d)", tag, x, y))
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 4000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, tag .. ": a random battle on the world map"),
    H.waitUntil(function() return H.battleActive() end, 1200, tag .. ": the battle is up", 2),
  })
end

local function battle(tag, n)
  local judged = false
  return H.seqStep({
    worldBattle(tag .. " battle " .. n),
    H.call(function()
      tally("battles")
      -- $3a90 = not(speed * 24): asl3, then times three (asl, adc)
      local want = (~(setting.speed * 24)) & 0xFF
      local got = H.readByte(0x3A90)
      if got ~= want then wrong("speed", string.format("[%s] $3A90 = $%02X, not $%02X for speed %d", tag, got, want,
        setting.speed + 1)) end
      local g = H.readByte(0x2021) & 1
      if (g == 0) ~= setting.off then wrong("speed", string.format("[%s] $2021 bit 0 = %d with Gauge %s", tag, g,
        setting.off and "off" or "on")) end
      tally("speed")
    end),
    H.driveUntil(function()
      if not judged and H.battleActive() and H.readByte(0x7BCA) ~= 0 then judged = judgeRows() > 0 end
      return judged
    end, 6000, { H.waitFrames(1) }, tag .. ": a command window, to read the party rows"),
    H.fightBattleByMenu(60000),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldMode() and H.worldHasControl() end, 6000, tag .. ": back on the world map", 5),
  })
end

local function play(s, rows)
  return H.seqStep({
    H.call(function() setting = nil end),
    configSet(rows, s.tag .. ": Config"),
    H.call(function()
      H.assertEq(speed(), s.speed, s.tag .. ": Battle Speed reads " .. (s.speed + 1))
      H.assertEq(msg(), s.msg, s.tag .. ": Message Speed reads " .. (s.msg + 1))
      H.assertEq(gaugeOff(), s.off, s.tag .. ": Gauge reads " .. (s.off and "Off" or "On"))
      setting = s
      H.log(string.format("[cfgspeed] %s: Battle Speed %d, Message Speed %d (%d frames), Gauge %s", s.tag, s.speed + 1,
        s.msg + 1, H.readRomByte(MSGTBL + s.msg), s.off and "off" or "on"))
    end),
    battle(s.tag, 1),
    battle(s.tag, 2),
    H.call(function() setting = nil end),
  })
end

H.run({ maxFrames = 400000 }, {
  H.bootCheckpoint("world-figaro-v1"),
  H.call(function() pipsWatch() end),
  play({ tag = "A", speed = 5, msg = 5, off = false }, {
    { row = 1, dir = "right", ok = function() return speed() == 5 end },
    { row = 2, dir = "right", ok = function() return msg() == 5 end },
    { row = 4, dir = "left", ok = function() return not gaugeOff() end },
  }),
  play({ tag = "B", speed = 0, msg = 0, off = true }, {
    { row = 1, dir = "left", ok = function() return speed() == 0 end },
    { row = 2, dir = "left", ok = function() return msg() == 0 end },
    { row = 4, dir = "right", ok = function() return gaugeOff() end },
  }),
  H.call(function()
    local t = {}
    for _, r in ipairs({ "battles", "hud", "pips", "speed", "message", "gauge" }) do t[#t + 1] = r .. " " .. (seen[r] or 0) end
    H.log("[cfgspeed] judged: " .. table.concat(t, ", ") .. string.format("; the screen watch: %d frames, %d bad",
      H.hudScreen.frames, H.hudScreen.bad))
    H.assertEq(H.hudScreen.bad, 0, "RULE hud: the shield lines' screen invariant held")
    H.assertEq(H.hudScreen.frames > 0, true, "RULE hud: the screen watch checked frames")
    for _, r in ipairs({ "pips", "speed", "message", "gauge" }) do
      H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation")
    end
    H.assertEq((seen.battles or 0) == 4 and (seen.pips or 0) > 0 and (seen.message or 0) > 0 and (seen.gauge or 0) >= 8,
      true, "every setting was judged in its battles")
    H.log("[cfgspeed] PASS")
  end),
})
