-- @suite savestate=battle_entry
-- battle_framerate: the battle loop keeps up with the screen, six enemies and
-- a boost aura included (#583).
--
-- The battle engine works once a frame: WaitVblank (btlgfx_main.asm) sets
-- $47 and waits for the battle NMI to clear it.  A tick whose work is still
-- going when the next NMI comes ($47 already 0 at BattleNMI's entry), or an
-- NMI that comes while the last one is still running ($46), is a dropped
-- frame: animations, gauges and menus all run that much slower.  v0.56
-- rebuilt every shield line on every tick, and with six enemies up dropped
-- two frames in five, and every other one while a list was open.
--
-- Three fights from the opening's field state, each the same staged battle
-- (a mechanism test, tools/state_write_waivers.txt): formation $227, six
-- Vectaurs, written at LoadBattleProp, a front attack, both sides' HP held so
-- the six stand for the whole sample; what is sampled is the game's own loop
-- under ordinary input:
--   list    the first window's Magitek list opened and left open, 900 frames
--           with the battle waiting behind it
--   fight   every window answered with a beam, 1800 frames
--   boost   the same, each beam raised to 3 BP first (the bank held at 5), so
--           an aura stands for the whole sample
-- Bounds, as the share of frames dropped, over 8 distinct battle keys ($BE
-- as the battle loads; build/attempts/wt/v057-framerate/README.txt), and the
-- boost case over 15 (build/attempts/wt/v060-halonum/time.txt).  Vanilla
-- is the unmodified base ROM driven from its own power-on into the same
-- staged formation by the lab recorded there; its list case, 3600 frames:
--            vanilla        this ROM       v0.56          bound
--   list     0.0%           0.0%           33.2-50.0%     1%
--   fight    12.6-13.9%     15.0-16.8%     39.1-41.0%     21%
--   boost    (has none)     24.1-27.4%     55.1-56.1%     30%
-- Vanilla's own drops are its loads: an attack's graphics are unpacked in one
-- tick, which no display of ours can make shorter.
-- Controls: the six are shown and their six shield lines are up, as many
-- beams went in as the sample needs, and the aura's fight had a boost
-- pending on most frames.
-- Mutants (configure.py): linerebuild, every line rebuilt and placed on every
-- tick again, red at the list (40.2-50.0%; the fight 40.6-41.8%); halowhole,
-- the halo's budget counted whole on every frame again, red at the boost
-- (34.2-38.9%).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"
local FORMATION, SIX = 0x227, 0x3F
local CASES = {
  { name = "list", frames = 900, bound = 1.0 },
  { name = "fight", frames = 1800, bound = 21.0, beams = 2 },
  { name = "boost", frames = 1800, bound = 30.0, beams = 2, boost = 3 },
}

local case, armed, stage, front, hold, key
local n = {}
local nmi = H.sym("BattleNMI")
emu.addMemoryCallback(function()
  if not armed then return end
  n.frames = n.frames + 1
  if H.readByte(0x46) ~= 0 or H.readByte(0x47) == 0 then n.dropped = n.dropped + 1 end
  for c = 0, 2 do
    if H.readByte(0x3e9d + 2 * c) ~= 0 then n.aura = n.aura + 1 break end
  end
end, emu.callbackType.exec, nmi, nmi)

-- the party's beams, as the battle carries them out (command $1D, MagiTek)
local exec = H.sym("ExecCmd@battle_code")
emu.addMemoryCallback(function()
  if armed and H.readByte(0xb5) == 0x1D then n.beams = n.beams + 1 end
end, emu.callbackType.exec, exec, exec)

-- declared staging (tools/state_write_waivers.txt): the formation, the front
-- attack, and both sides' HP (and the boost case's bank) held
local lbp, ibt = H.sym("LoadBattleProp"), H.sym("InitBattleType")
emu.addMemoryCallback(function()
  if stage then H.writeWord(0x11E0, FORMATION); stage, key = false, H.readByte(0xbe) end
end, emu.callbackType.exec, lbp, lbp)
emu.addMemoryCallback(function()
  if front then H.writeByte(0x201f, 0); front = false end
end, emu.callbackType.exec, ibt, ibt)
emu.addEventCallback(function()
  if not hold then return end
  for c = 0, 2 do
    for _, a in ipairs({ 0x3c1c, 0x3bf4 }) do H.writeWord(a + 2 * c, 9999) end
    if case.boost then H.writeByte(0x3e9c + 2 * c, 5) end
  end
  for m = 0, 5 do
    if H.readWord(0x3bfc + 2 * m) > 0 then H.writeWord(0x3bfc + 2 * m, 60000) end
  end
end, emu.eventType.startFrame)

local function window() return H.readByte(0x7bca) ~= 0 end
local function commands() return window() and H.readByte(0x7bc2) == 0x05 end

-- one tick of the sample's input: a beam from each command window (Magitek,
-- the list's first row, its default target), or the list opened and left.
-- A window that has left the commands and stood for 90 frames is backed out
-- of (an A that fell in a window's closing frames).
local function play()
  local ph, away = 0, 0
  return function()
    if not commands() then
      if case.name == "list" then H.setPad({}) return end
      away = window() and away + 1 or 0
      if away > 0 and away % 90 < 6 and away >= 90 then H.setPad({ b = true }) return end
      local st = H.readByte(0x7bc2)
      -- $2A the Magitek list, $38 the target select
      H.setPad((window() and (st == 0x2A or st == 0x38) and away % 16 >= 10) and { a = true } or {})
      ph = 0
      return
    end
    away, ph = 0, ph + 1
    local actor = H.readByte(0x62ca) & 3
    if H.readByte(0x3e9d + 2 * actor) < (case.boost or 0) then
      H.setPad(ph % 12 < 5 and { r = true } or {})
    else
      H.setPad(ph % 24 >= 18 and { a = true } or {})
    end
  end
end

local steps = { H.waitFrames(20) }
local function add(s) steps[#steps + 1] = s end
for _, c in ipairs(CASES) do
  add(H.loadState(STATE))
  add(H.waitFrames(10))
  add(H.call(function() case, stage, front = c, true, true end))
  add(H.driveUntil(function() return H.battleLoadStarted() end, 4000, {
    H.hold({ "up" }), H.waitFrames(20), H.release(), H.waitFrames(2), H.pressButtons({ "a" }, 4),
  }, c.name .. ": the battle loads"))
  add(H.waitUntil(function() return H.battleActive() end, 900, c.name .. ": battle active", 5))
  add(H.waitFrames(60))
  add(H.call(function()
    hold = true
    H.assertEq(H.readWord(0x11E0) & 0x3FF, FORMATION, c.name .. ": control: the staged fight is formation $227")
  end))
  add(H.waitUntil(commands, 1500, c.name .. ": the first command window", 1))
  add(H.waitFrames(30))
  if c.name == "list" then
    add(H.pressButtons({ "a" }, 5))
    add(H.waitUntil(function() return H.readByte(0x7bc2) == 0x2A end, 120, "the Magitek list open", 1))
    -- the battle waits while a list is open (Config's Wait, the default), once
    -- the action under way has played out: the sample is the waiting screen
    local still = 0
    add(H.waitUntil(function()
      still = H.readByte(0x57BF) == 0 and still + 1 or 0       -- OT6_SCRIPTBUSY
      return still >= 30
    end, 1200, "no battle script for 30 frames behind the open list", 1))
  end
  local tick, f0
  add(H.call(function()
    n = { frames = 0, dropped = 0, aura = 0, beams = 0 }
    tick, f0, armed = play(), H.frame, true
  end))
  add(H.driveUntil(function() return H.frame - f0 >= c.frames end, c.frames + 60, {
    H.call(function() tick() end) }, c.name .. ": the sample"))
  add(H.call(function()
    armed = false
    H.setPad({})
    local lines = 0
    for k = 0, 5 do if H.readWord(H.SHADOW + 14 * k) ~= 0 then lines = lines + 1 end end
    local pct = 100 * n.dropped / n.frames
    H.log(string.format("[framerate] %s: %d of %d frames dropped (%.1f%%, bound %.0f%%); %d beams, a boost pending "
      .. "on %d frames, %d shield lines up; key $BE=%02X", c.name, n.dropped, n.frames, pct, c.bound, n.beams, n.aura,
      lines, key))
    H.assertEq(H.readByte(0x201e) & SIX, SIX, c.name .. ": control: the six Vectaurs are shown")
    H.assertEq(lines, 6, c.name .. ": control: six shield lines are up")
    H.assertEq(n.frames >= c.frames - 2, true, c.name .. ": control: every frame's NMI was seen")
    if c.beams then
      H.assertEq(n.beams >= c.beams, true, string.format("%s: control: the party acts (>= %d beams)", c.name, c.beams))
    end
    H.assertEq(n.aura * 2 > n.frames, c.boost ~= nil, c.name .. ": control: an aura stands on most frames, or on none")
    H.assertEq(pct <= c.bound, true, string.format("%s: at most %.0f%% of the frames dropped (%.1f%%)",
      c.name, c.bound, pct))
    hold = false
  end))
end
H.run({ maxFrames = 30000 }, steps)
