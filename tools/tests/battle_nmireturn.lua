-- @suite savestate=battle_entry
-- battle_nmireturn.lua -- the battle goes on when a shield line grows while an effect plays.
--
-- While an effect has bg3 the lines stand on rows of their own (#590, OT6_RT_ON).  If a line changes its width then, one tick
-- asks for its copy (OT6_RT_COPY) and for the rows to be laid out again, and the next NMI's HUD flush does two things: it gives
-- bg3 back whole, asking for hdma #3 and #6 to be set again (w7e7b95, w7e7b97), and, the copy still waiting, it reads the v
-- counter.  It came back from that with the counter's open bus in B.  _c102fa, vanilla's, runs next: asked for an update it does
-- `tay` with an 8-bit A and counts Y up to exactly 5, so it ran through 64K, wrote over RAM, and the battle hung on a black
-- screen.  (M.nmiReturnWatch, on in every run, holds every hook of the NMI to its register contract.)
--
-- The opening's field, formation $227, six Vectaurs, the party's beams (battle_framerate's staging, DECLARED,
-- tools/state_write_waivers.txt).  DECLARED too: when the rows have been on for six frames, one enemy gains an element's weakness,
-- as a Debilitator gives one, up to twelve times.
--   RULE on:  the battle's NMI and its loop are still running at the end, and the beams went on.
-- Controls: lines grew eight times or more, and on four NMIs or more the flush asked for the update with a copy waiting.
-- Mutants (configure.py): highzero (the flush's B not cleared) and needhigh (the price line's, Ot6NeedLine) red at the library's
-- RULE nmi-return.  With that watch off, highzero hangs: build/attempts/wt/v058-rc/repairs/grow_*.log.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"
local FORMATION, SIX = 0x227, 0x3F
local CASES = { { name = "forced", frames = 3600, beams = 4 } }

local COPY, ON = H.sym("OT6_RT_COPY") & 0xFFFF, H.sym("OT6_RT_ON") & 0xFFFF
local grown, both, lastNmi = 0, 0, 0
local hdma = H.sym("_c102fa")

local case, armed, stage, front, hold, key
local n = {}
local nmi = H.sym("BattleNMI")
local rows = 0
emu.addEventCallback(function()
  rows = armed and H.readByte(ON) ~= 0 and rows + 1 or 0
  if rows ~= 6 or grown >= 12 then return end
  local m = grown % 6
  H.writeByte(0x3BE8 + 2 * m, H.readByte(0x3BE8 + 2 * m) | (grown < 6 and 0x03 or 0x0C))
  H.writeByte(0x3BD4 + 2 * m, 0)                        -- (and absorbs nothing: an absorbed element has no cell)
  grown = grown + 1
end, emu.eventType.endFrame)
emu.addMemoryCallback(function()
  if armed and H.readByte(0x7B95) ~= 0 and H.readByte(COPY) ~= 0 then both = both + 1 end
end, emu.callbackType.exec, hdma, hdma)
emu.addMemoryCallback(function()
  lastNmi = H.frame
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
    H.log(string.format("[nmireturn] a line grew %d times while an effect played; on %d NMIs the flush asked for the update with a copy "
      .. "waiting; %d frames, %d beams, %d shield lines up; key $BE=%02X", grown, both, n.frames, n.beams, lines, key))
    H.assertEq(H.readByte(0x201e) & SIX, SIX, "control: the six Vectaurs are shown")
    H.assertEq(grown >= 8, true, "control: lines grew while an effect played, eight times or more")
    H.assertEq(both >= 4, true, "control: the update met a waiting copy on four NMIs or more")
    H.assertEq(H.frame - lastNmi <= 2, true, "RULE on: the battle's NMI still runs")
    H.assertEq(n.beams >= c.beams, true, string.format("RULE on: the battle went on (%d beams or more)", c.beams))
    hold = false
  end))
end
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 30000 }, steps)
