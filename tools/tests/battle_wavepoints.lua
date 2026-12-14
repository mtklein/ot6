-- @suite savestate=kolts_cave
-- battle_wavepoints.lua -- between two sets of enemies a raised point still shows (#593).
--
-- While the battle counts no enemy in the fight ($3A77), nothing raised is shown
-- (OT6_NOFOE's bit 0, battle_fightover): an ending of lines and a death calls nothing
-- over until it ends.  But a change of waves counts none too, for as long as the next
-- set takes to come in, and a point raised then was hidden until the count was back.
-- The game says which it is: $3A95, set by the scripts that hide the last enemy to
-- bring one back (kill_monsters_wait) and obeyed by CheckBattleEnd, and $2F2F, the
-- enemies not dead, which a restore or a show sets as its script begins
-- (Ot6NoFoeSet, Ot6FoeComing, ot6_hud.asm).
--
-- In the Kolts cave, a random battle's formation staged (DECLARED), one character's
-- point raised at its open command window (Config's Active mode, so the fight goes on
-- under it):
--   school  the Piranhas of Baren Falls (formation 79): two members' Fights, queued and
--           held behind the window (DECLARED), take the last two; the school's counter
--           brings two or three back, or Rizopas up from the water;
--   swap    Ifrit and Shiva (formation 439): Ifrit's tally of blows at 6 (DECLARED,
--           battle variable 3), so his next turn fades him out and brings Shiva in;
--   sink    the bridge Ultros (formation 387): his monster switch 1 set and 0 clear (DECLARED),
--           so his next turn is his sink: hidden by kill_monsters_wait, four steps back as
--           scripts of their own, shown again.  For most of the gap only $3A95 says he is
--           coming (control: 100 frames or more), where the swap has 8.
-- From the first frame on which the battle counts no enemy and one is coming ($3A95 or
-- $2F2F) to the frame its count is back, read on every frame:
--   RULE wave: from the frame after the battle loop's first tick in the gap (Ot6PipStage:
--     nothing can be staged while the loop stands, as it does for a few frames while the
--     entrance's graphics load), the raiser's name row shows the arrow on every frame
--     (VRAM), and the raiser glows (CGRAM) within every 32 frames, one point's pulse, whose
--     dark step is the outline's own colour;
--   RULE held: the point is still raised when the count is back.
-- Controls: the arrow and the glow are up before; the gap is 30 frames or more; the
-- count went to 0 with one coming.  battle_fightover keeps the endings (RULE glow: lines).
-- DECLARED (tools/state_write_waivers.txt): the formation; the party's HP held and the
-- bank at 3; the enemies' HP at 1 in the school; the queued Fights held; Ifrit's tally;
-- Ultros's switches.
-- Mutants (configure.py): wavebusy (Ot6FoeComing's bne made nops, so a script under way
-- shows nothing) red at RULE wave: school; wavehide (Ot6NoFoeSet's bne made nops: the tick
-- between scripts never asks) and noora (Ot6FoeOnWay without its $3A95 term) red at RULE
-- wave: sink.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, STATE, ACTOR = 0x7BCA, 0x7BC2, 0x62CA
local COMMANDS, PICK, MTEK = 0x05, 0x38, 0x2A
local VR, CG = emu.memType.snesVideoRam, emu.memType.snesCgRam
local ARROW = { [0x68] = true, [0x6C] = true, [0x6D] = true }
local PULSE = 32                                             -- frames: one point's slow pulse, its dark step included
local GLOW = {}
do
  local t = H.sym("Ot6AuraOutline") & 0x3FFFFF
  for i = 1, 14 do GLOW[H.readRomWord(t + 2 * i)] = true end
end
local function bank(s) return H.readByte(0x3E9C + 2 * s) end
local function raised(s) return H.readByte(0x3E9D + 2 * s) end
local function glows(s) return GLOW[emu.readWord((0x80 + (4 + s) * 16 + 1) * 2, CG) & 0x7FFF] == true end
local function arrowOn(s)
  -- the seat's row in the party window (the menu row that shows it)
  for r = 0, 3 do
    if H.readByte(0x64D6 + r) == s then return ARROW[emu.readWord((0x7834 + 64 * r) * 2, VR) & 0xFF] == true end
  end
  return false
end
local function coming() return H.readByte(0x2F2F) ~= 0 or H.readByte(0x3A95) ~= 0 end

local C                                                      -- the case at hand
local hold, last
local waits = {}
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  H.writeByte(0x3A8F, 0)
  for s in pairs(waits) do H.writeByte(0x3AB5 + 2 * s, 0) end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end end
  if last then for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 1 then H.writeWord(0x3BFC + 2 * m, last) end end end
end, emu.eventType.startFrame)
local form
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))

-- every frame of the case, from the control on: the count, the signal, what is shown, and how often the
-- boost cells were staged (Ot6PipStage, the battle loop's tick)
local NOFOE, staged = H.sym("OT6_NOFOE"), 0
emu.addMemoryCallback(function() staged = staged + 1 end, emu.callbackType.exec, H.sym("Ot6PipStage"), H.sym("Ot6PipStage"))
emu.addEventCallback(function()
  local k = staged
  staged = 0
  if not C or not C.on or not H.battleActive() or C.t1 then return end
  local n, c = H.readByte(0x3A77), coming()
  local a, g = arrowOn(C.seat), glows(C.seat)
  if not C.t0 and n == 0 and c then C.t0 = H.frame end
  if C.t0 and n > 0 then C.t1 = H.frame; C.raised1 = raised(C.seat) end
  if C.t0 then
    C.rows[#C.rows + 1] = string.format("f%d n=%d 3a95=%02X 2f2f=%02X nofoe=%02X busy=%d staged=%d arrow=%s glow=%s", H.frame,
      n, H.readByte(0x3A95), H.readByte(0x2F2F), H.readByte(NOFOE), H.readByte(0x57BF), k, a and 1 or 0, g and 1 or 0)
    if H.readByte(0x3A95) ~= 0 and H.readByte(0x2F2F) & ~H.readByte(0x3A3A) & 0xFF == 0 then C.only = C.only + 1 end
    if g then C.lastg = H.frame end
    if not C.tick and H.frame > C.t0 and k > 0 then C.tick = H.frame end
    if C.tick and H.frame > C.tick then
      C.read = C.read + 1
      if not a then C.noarrow = C.noarrow + 1; C.af = C.af or H.frame end
      if H.frame - (C.lastg or C.t0) >= PULSE then C.noglow = C.noglow + 1; C.gf = C.gf or H.frame end
    end
    if H.frame == C.t0 + 12 then H.screenshot("wavepoints_" .. C.name) end
  end
end, emu.eventType.endFrame)

local t = 0
local function press(b) t = t + 1; H.setPad(t % 12 < 4 and { [b] = true } or {}) end
local function listed(s) local i = H.readByte(0x32CC + 2 * s); return i ~= 0xFF and i or nil end
local function choose(who, cmd)
  return function()
    local st, a = H.readByte(STATE), H.readByte(ACTOR) & 3
    if H.readByte(MENU) == 0 then H.setPad({})
    elseif st == COMMANDS and a ~= who() then press("x")
    elseif st == COMMANDS then
      local cur = H.readByte(0x202E + a * 12 + 3 * (H.readByte(0x890F + a) & 3))
      if cur == cmd then press("a") else press("down") end
    elseif a == who() and (st == PICK or st == MTEK) then press("a")
    else H.setPad({}) end
  end
end
local function queue(who, cmd)
  return H.driveUntil(function() return listed(who()) end, 6000, { H.call(choose(who, cmd)) }, "a command in the queue")
end
local function up() return C.seat end
local function raise()
  return H.driveUntil(function() return raised(up()) > 0 end, 6000, { H.call(function()
    local st, a = H.readByte(STATE), H.readByte(ACTOR) & 3
    if H.readByte(MENU) == 0 or st ~= COMMANDS then H.setPad({}) elseif a ~= up() then press("x") else press("r") end
  end) }, "a point raised")
end
local function control()
  return H.seqStep({
    H.call(function() H.setPad({}) end),
    H.waitUntil(function() return glows(C.seat) and arrowOn(C.seat) end, 80, "the glow and the arrow are up (the control)", 1),
    H.call(function() C.on = true end),
  })
end
-- the seats that can Fight, live: the last one raises, the others Fight
local function seats()
  local f = {}
  for s = 0, 3 do
    if H.readByte(0x3ED8 + 2 * s) ~= 0xFF and H.readWord(0x3BF4 + 2 * s) > 0 and H.readByte(0x202E + 12 * s) == 0x00 then f[#f + 1] = s end
  end
  return f
end
local function judge()
  return H.call(function()
    H.setPad({})
    for _, r in ipairs(C.rows) do H.log("[wave] " .. C.name .. " " .. r) end
    H.log(string.format("[wave] %s: the count was 0 with one coming from f%d to f%d (%d frames); the battle loop's first "
      .. "tick after it f%d; after that tick, no arrow on %d%s, no glow for %d frames running on %d%s, of %d", C.name,
      C.t0 or -1, C.t1 or -1, (C.t1 or 0) - (C.t0 or 0), C.tick or -1, C.noarrow, C.af and " (first f" .. C.af .. ")" or "",
      PULSE, C.noglow, C.gf and " (first f" .. C.gf .. ")" or "", C.read))
    H.log(string.format("[wave] %s: %d frames of the gap had $3A95 alone to say one was coming", C.name, C.only))
    if C.onlyAtLeast then
      H.assertEq(C.only >= C.onlyAtLeast, true, string.format("control: %s: %d frames or more with $3A95 alone", C.name, C.onlyAtLeast))
    end
    H.assertEq(C.t0 ~= nil and C.t1 ~= nil, true, "control: " .. C.name .. ": the count went to 0 with one coming, and came back")
    H.assertEq(C.t1 - C.t0 >= 30, true, "control: " .. C.name .. ": the gap is 30 frames or more")
    H.assertEq(C.noarrow, 0, "RULE wave: " .. C.name .. ": the raiser's arrow shows on every frame of the gap")
    H.assertEq(C.noglow, 0, "RULE wave: " .. C.name .. ": the raiser glows in every " .. PULSE .. " frames of the gap")
    H.assertEq(C.raised1 ~= nil and C.raised1 > 0, true, "RULE held: " .. C.name .. ": the point is raised still")
    C, hold, last, waits = nil, false, nil, {}
  end)
end
local function start(c)
  return H.call(function()
    for k, v in pairs({ read = 0, noarrow = 0, noglow = 0, only = 0, rows = {} }) do c[k] = v end
    C, waits = c, {}
    form = c.form
  end)
end
local function boot(c)
  return H.seqStep({
    start(c),
    H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10),
    -- @@history (a sweep's encounter history goes here)
    H.paceToEncounter("wave", 0),
    H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 6000, c.name .. ": the fight", 5),
    H.call(function()
      H.assertEq(H.readWord(0x11E0) & 0x3FF, c.form, c.name .. ": the staged formation")
      hold = true
      for i = 0, 3 do H.writeByte(0x3E9C + 2 * i, 3) end
      H.log(string.format("[wave] %s: battle key $%02X, formation %d", c.name, H.readByte(0xBE), c.form))
    end),
  })
end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }
local function add(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end

-- the school: two Fights queued and held, a point raised, the Fights let go
local F = {}
add(boot({ name = "school", form = 79 }),
  H.call(function()
    local f = seats()
    H.assertEq(#f >= 3, true, "control: school: three who can Fight")
    C.seat, F = f[#f], { f[1], f[2] }
    last = 1
    for _, s in ipairs(F) do waits[s] = true end
  end),
  queue(function() return F[1] end, 0x00), queue(function() return F[2] end, 0x00),
  raise(), control(),
  H.call(function() waits = {} end),
  H.waitUntil(function() return C.t1 ~= nil end, 3000, "school: the next set is counted", 1),
  H.waitFrames(30), judge())

-- the sink: the bridge Ultros at the edge, his next turn his sink back to the start (kill_monsters_wait, four steps
-- back, show): for most of it nothing but $3A95 says he is coming back
add(boot({ name = "sink", form = 387, onlyAtLeast = 100 }),
  H.call(function()
    local f = seats()
    H.assertEq(#f >= 1, true, "control: sink: one who can Fight")
    C.seat = f[#f]
    H.assertEq(H.readWord(0x57C0) == 0x12E, true, "control: sink: the bridge Ultros in slot 0")
  end),
  raise(), control(),
  H.call(function()
    H.writeByte(0x3DAC + 8, (H.readByte(0x3DAC + 8) | 0x02) & 0xFE)
    H.log("[wave] sink: DECLARED: Ultros's monster switch 1 set (he holds the edge) and 0 clear, so his next turn is the sink")
  end),
  H.waitUntil(function() return C.t1 ~= nil end, 6000, "sink: Ultros is counted again", 1),
  H.waitFrames(30), judge())

-- the swap: Ifrit's sixth blow taken as read, a point raised, his turn
add(boot({ name = "swap", form = 439 }),
  H.call(function()
    local f = seats()
    H.assertEq(#f >= 1, true, "control: swap: one who can Fight")
    C.seat = f[#f]
  end),
  raise(), control(),
  H.call(function() H.writeByte(0x3EB3, 6); H.log("[wave] swap: DECLARED: battle variable 3 (Ifrit's tally) to 6") end),
  H.waitUntil(function() return C.t1 ~= nil end, 6000, "swap: Shiva is counted", 1),
  H.waitFrames(30), judge())

add(H.logStep("[wave] PASS: a raised point shows between two sets of enemies"))
H.run({ maxFrames = 40000 }, steps)
