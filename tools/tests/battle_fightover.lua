-- @suite savestate=battle_entry savestate=ultros1_entry savestate=kolts_cave savestate=vargas_entry
-- battle_fightover.lua -- once the fight is decided nobody glows and no arrow shows,
-- and points raised and never used are held again.
--
-- R raises points the bank has not paid yet.  A character with some raised as the
-- last enemy fell kept the glow and the arrow: to the fade after the first battle,
-- and on the raft through the whole scene that follows Ultros, about 25 seconds.
-- Ot6FightOver (ot6_boost.asm) returns them where the fight is won or otherwise
-- ends, as a character runs, and when a scene that ends the fight begins.
--
-- By the pad, one character's point raised at the open command window, and another's
-- Fight or beam in the queue behind it (DECLARED, tools/state_write_waivers.txt: the
-- last enemy's HP at 1, so that it ends the fight; Config's Active mode, so that it
-- goes on under the window; the party's HP, and the bank at 3; and
-- that command held waiting until the point is raised):
--   victory  the Guards of the first battle;
--   raft     Ultros, then the scene, its lines paged, to the battle's end;
--   run      in the cave, L and R held until the party is gone (a pincer attack, which no
--            one can run from, staged a front attack: DECLARED);
--   gap      the raft again, with R pressed for as long as the window stands open after
--            the fight was called over;
--   lines    an ending that is a death and no scene: formation $1F9 (DECLARED);
--   hidden   the last enemy hidden for a while and the fight going on (DECLARED: the
--            count of enemies, $3A77, 0 for 400 frames, the enemies not dead, $2F2F, 0
--            as a hide leaves it, and $3A95, which keeps the fight from ending, as the
--            scripts that hide one to bring one back set it: a change of waves that only
--            $3A95 tells from an ending, #593; battle_wavepoints plays real ones);
--   middle   Vargas below 10,880 HP: "Enough!!" and SABIN's coming, and the fight goes
--            on;
--   list     in the cave, the point raised and the Tools (or Blitz) list opened on it, its
--            rows priced at that point, while another's Fight fells the last enemy (#595).
-- Read on every frame from eight frames after the moment it is decided (sixteen for the
-- run and where nobody calls it over: the battle works out what follows before its
-- display ticks again; WinBattle;
-- the scene's command, Cmd_23; that character gone, for the party runs one by one and
-- who is left can still act) to the battle's end:
--   RULE glow:  no character's outline (CGRAM) is one of the glow's colours;
--   RULE arrow: no name row's cell (VRAM) is an arrow;
--   RULE held:  nothing is raised, and the bank is what it was (not in lines and
--     hidden, where nothing has ended the fight: only what is shown changes);
--   RULE wave:  hidden: the arrow shows on every frame from the 17th of the 400 ($3A95 says one
--     is on its way, so this is no ending, #593);
--   RULE back:  hidden: the glow and the arrow show within 30 frames of the enemy;
--   RULE middle: across the scene's command no one's bank or raise moves;
--   RULE list:  list: on every frame the list stands open from eight after it is decided,
--     the window shows what H.kitListCheck reads (the rows, and the side window's price
--     for the row under the cursor) at the boost left, none (it showed the point taken
--     back for about 13 frames, battle_setzergrey at seed shift 52).
-- Controls: the raise, its arrow and its glow seen before; 60 frames or more read.
-- Mutants (configure.py): fightover (Ot6FightOver returns at once) red at RULE held
-- at the victory; scenenone (no scene ends a fight) red at RULE held on the raft;
-- ranaway (nothing returned to who has run) at RULE glow in the run; overraise (R taken
-- after the fight was called over) at RULE held in the gap; nofoe (raised points shown
-- with no enemy left) at RULE glow in the first ending of lines; sceneall (every scene
-- drops them) at RULE middle; noora (Ot6FoeOnWay without its $3A95 term) at RULE wave: hidden;
-- listredraw (a point that goes back asks no list to be drawn again) at RULE list.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, STATE, ACTOR = 0x7BCA, 0x7BC2, 0x62CA
local COMMANDS, PICK, MTEK = 0x05, 0x38, 0x2A
local TERRA, LOCKE, EDGAR = 0x00, 0x01, 0x04
local VR, CG = emu.memType.snesVideoRam, emu.memType.snesCgRam
local ARROW = { [0x68] = true, [0x6C] = true, [0x6D] = true }
local GLOW = {}
do
  local t = H.sym("Ot6AuraOutline") & 0x3FFFFF
  for i = 1, 14 do GLOW[H.readRomWord(t + 2 * i)] = true end
end
local function bank(s) return H.readByte(0x3E9C + 2 * s) end
local function raised(s) return H.readByte(0x3E9D + 2 * s) end
local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + 2 * s) == c then return s end end end
local function glows(s) return GLOW[emu.readWord((0x80 + (4 + s) * 16 + 1) * 2, CG) & 0x7FFF] == true end
local function arrows()
  local n = 0
  for r = 0, 3 do if ARROW[emu.readWord((0x7834 + 64 * r) * 2, VR) & 0xFF] then n = n + 1 end end
  return n
end

local C                                                      -- the case at hand
local hold, last
local waits = {}
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  H.writeByte(0x3A8F, 0)
  for s in pairs(waits) do H.writeByte(0x3AB5 + 2 * s, 0) end      -- (its advance-wait counter, as battle_lostturn's)
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end end
  if last then for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 1 then H.writeWord(0x3BFC + 2 * m, last) end end end
end, emu.eventType.startFrame)
local form
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
local function at(sym, f) emu.addMemoryCallback(f, emu.callbackType.exec, sym, sym) end
-- the run: a pincer attack can't be run from (FF6's rule, with enemies on both sides), and the cave can deal one
-- (main at 497eae904, its kolts_cave: "Can't run away!!"); the case is about who runs, so a pincer is made a
-- front attack (DECLARED, at InitBattleType's entry, as battle_hudrows and battle_weakcells stage the type)
at(H.sym("InitBattleType"), function()
  if C and C.run and H.readByte(0x201F) == 2 then
    H.writeByte(0x201F, 0)
    H.log(string.format("[fightover] %s: DECLARED: a pincer attack made a front attack, so the party can run", C.name))
  end
end)
local function decided(why)
  if C and not C.at and not C.middle then C.at = H.frame; H.log(string.format("[fightover] %s: decided at f%d (%s)", C.name, H.frame, why)) end
end
at(H.sym("WinBattle"), function() decided("won") end)
local before
at(H.sym("Cmd_23"), function()
  local b6 = H.readByte(0xB6)
  H.log(string.format("[fightover] f%d battle event $%02X", H.frame, b6))
  if C and C.scene == b6 then decided("the scene") end
  if C and C.middle == b6 then
    before = {}
    for s = 0, 3 do before[s] = { bank(s), raised(s) } end
  end
end)
-- (the graphics of a script that runs after it: the command has returned)
at(H.sym("ExecBtlGfx"), function()
  if not before or C.across then return end
  C.across = {}
  for s = 0, 3 do C.across[s] = { before[s][1], before[s][2], bank(s), raised(s) } end
end)
emu.addEventCallback(function()
  if not C or not H.battleActive() then return end
  if C.run and not C.at and C.seat and H.readByte(0x3A39) >> C.seat & 1 == 1 then decided("who raised it has run") end
  -- (no one calls it over: from the end of the script the last enemy fell in)
  if C.lines and C.bank0 and not C.at and H.readByte(0x3A77) == 0 and H.readByte(0x57BF) == 0 then decided("no enemy stands") end
  if not C.at or H.frame < C.at + ((C.run or C.lines) and 16 or 8) or C.done then return end
  C.n = C.n + 1
  local g, a, r = 0, H.readByte(0x64D5) == 0 and arrows() or 0, 0
  for s = 0, 3 do
    if H.readByte(0x3ED8 + 2 * s) ~= 0xFF then
      if glows(s) then g = g + 1 end
      if raised(s) ~= 0 then r = r + 1 end
    end
  end
  if g > 0 then C.glow = C.glow + 1; C.gf = C.gf or H.frame end
  if a > 0 then C.arrow = C.arrow + 1; C.af = C.af or H.frame end
  if r > 0 then C.raise = C.raise + 1 end
  if C.seat then C.bank1 = bank(C.seat) end
  if C.n == 60 then H.screenshot("fightover_" .. C.name) end
end, emu.eventType.endFrame)

-- the list case: the kit window ($30) open, the lister's, read from 8 frames in (its rows staged)
local KIT = 0x30
emu.addEventCallback(function()
  if not C or not C.list or not H.battleActive() or H.readByte(MENU) == 0 or H.readByte(STATE) ~= KIT
     or H.readByte(ACTOR) & 3 ~= C.seat then
    if C and C.list and C.at and C.open and not C.shut then
      C.shut = H.frame
      H.log(string.format("[fightover] list: f%d the list is down, %d frames after it was decided (menu %d, state $%02X)",
        H.frame, H.frame - C.at, H.readByte(MENU), H.readByte(STATE)))
    end
    if C then C.open = nil end
    return
  end
  C.open = C.open or H.frame
  if H.frame - C.open < 8 then return end
  local bad = H.kitListCheck()
  if C.at and H.frame >= C.at + 8 then
    C.lread = C.lread + 1
    if #bad > 0 then
      C.lbad = C.lbad + 1
      if C.lbad <= 4 then H.log(string.format("[fightover] list: f%d %s", H.frame, table.concat(bad, "; "))) end
    end
    if C.lread == 1 then H.screenshot("fightover_list_after") end
  elseif not C.at and C.lpre == nil then
    C.lpre = #bad
    H.screenshot("fightover_list_before")
    H.log(string.format("[fightover] list: f%d the list is up, %d raised, %s", H.frame, raised(C.seat),
      #bad == 0 and "as its check reads it" or table.concat(bad, "; ")))
  end
end, emu.eventType.endFrame)

local t = 0
local function press(b) t = t + 1; H.setPad(t % 12 < 4 and { [b] = true } or {}) end
-- seat who()'s command cmd queued at an enemy; then seat up()'s window, a point raised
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
local function raise(up)
  return H.driveUntil(function() return raised(up()) > 0 end, 6000, { H.call(function()
    local st, a = H.readByte(STATE), H.readByte(ACTOR) & 3
    if H.readByte(MENU) == 0 or st ~= COMMANDS then H.setPad({}) elseif a ~= up() then press("x") else press("r") end
  end) }, "a point raised")
end
local function start(c)
  return H.call(function()
    for k, v in pairs({ n = 0, glow = 0, arrow = 0, raise = 0 }) do c[k] = v end
    C, before = c, nil
  end)
end
local function control()
  return H.seqStep({
    H.call(function() H.setPad({}) end),
    H.waitUntil(function() return glows(C.seat) and arrows() > 0 end, 80, "the glow and the arrow are up (the control)", 1),
    H.call(function() C.bank0 = bank(C.seat); if not C.middle then waits = {} end end),
  })
end
local function page() if C.at then press("a") else H.setPad({}) end end
local function over() return not H.battleActive() end
local function judge()
  return H.call(function()
    H.setPad({})
    H.log(string.format("[fightover] %s: %d frames read to the end: a glow on %d%s, an arrow on %d%s, a raise on %d; the bank %d -> %d", C.name, C.n,
      C.glow, C.gf and " (first f" .. C.gf .. ")" or "", C.arrow, C.af and " (first f" .. C.af .. ")" or "", C.raise, C.bank0, C.bank1 or -1))
    H.assertEq(C.n >= 60, true, "control: " .. C.name .. ": 60 frames or more read")
    H.assertEq(C.glow, 0, "RULE glow: " .. C.name .. ": nobody glows once it is decided")
    H.assertEq(C.arrow, 0, "RULE arrow: " .. C.name .. ": no arrow shows")
    if C.lines then C, hold, last = nil, false, nil; return end
    H.assertEq(C.raise, 0, "RULE held: " .. C.name .. ": nothing is raised")
    H.assertEq(C.bank1, C.bank0, "RULE held: " .. C.name .. ": the points are in the bank")
    C, hold, last = nil, false, nil
  end)
end
local function seat(c, s) return H.call(function() C.seat = s or seatOf(c); for i = 0, 3 do H.writeByte(0x3E9C + 2 * i, 3) end end) end
local function up() return C.seat end
local function living() local n = 0; for m = 0, 5 do if H.readByte(0x3AA8 + 2 * m) & 1 == 1 and H.readWord(0x3BFC + 2 * m) > 0 then n = n + 1 end end return n end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }
local function add(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end

-- the first battle: one Guard down, then the other
add(start({ name = "victory" }), H.loadState("build/states/battle_entry.mss.lua"), H.waitFrames(10), H.enterEncounter(),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the Guards", 5),
  seat(nil, 2), H.call(function() hold, last = true, 1 end),
  queue(function() return 1 end, 0x1D), H.waitUntil(function() return living() == 1 end, 4000, "a Guard is down", 1),
  H.call(function() waits[0] = true end), queue(function() return 0 end, 0x1D), raise(up), control(),
  H.driveUntil(over, 6000, { H.call(page) }, "the battle's end"), judge())

-- the raft
add(start({ name = "raft", scene = 0x0A }), H.loadState("build/states/ultros1_entry.mss.lua"),
  H.driveUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 6000, { H.call(function() press("a") end) }, "Ultros"),
  seat(EDGAR), H.call(function() hold = true end),
  H.call(function() waits[seatOf(TERRA)] = true end), queue(function() return seatOf(TERRA) end, 0x00), raise(up), control(), H.call(function() last = 1 end),
  H.driveUntil(over, 9000, { H.call(page) }, "the scene's end"), judge())

-- the raft, and R in the gap
add(start({ name = "gap", scene = 0x0A }), H.loadState("build/states/ultros1_entry.mss.lua"),
  H.driveUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 6000, { H.call(function() press("a") end) }, "Ultros again"),
  seat(EDGAR), H.call(function() hold = true end),
  H.call(function() waits[seatOf(TERRA)] = true end), queue(function() return seatOf(TERRA) end, 0x00), raise(up), control(), H.call(function() last = 1 end),
  H.driveUntil(over, 9000, { H.call(function()
    if C.at and H.readByte(MENU) ~= 0 then C.gap = (C.gap or 0) + 1; press("r") else page() end
  end) }, "the scene's end, R pressed"),
  H.call(function()
    H.log(string.format("[fightover] gap: the window stood open for %d frames after the fight was called over, R pressed", C.gap or 0))
    H.assertEq((C.gap or 0) >= 30, true, "control: gap: R was pressed in an open window, 30 frames or more")
  end), judge())

-- an ending of lines
local function firstTwo()                                    -- the seat that raises, and one that Fights
  local f
  for s = 3, 0, -1 do if H.readByte(0x3ED8 + 2 * s) ~= 0xFF and H.readWord(0x3BF4 + 2 * s) > 0 and H.readByte(0x202E + 12 * s) == 0x00 then C.seat, f = s, C.seat end end
  return f
end
local function ending(c, boot)
  local fighter
  add(start(c), H.call(function() form = c.form end))
  for _, s in ipairs(boot) do add(s) end
  add(H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 6000, c.name .. ": the fight", 5),
    H.call(function()
      hold = true
      fighter = firstTwo()
      H.assertEq(fighter ~= nil, true, "control: " .. c.name .. ": two who can Fight")
      for i = 0, 3 do H.writeByte(0x3E9C + 2 * i, 3) end
      waits[fighter] = true
    end),
    queue(function() return fighter end, 0x00), raise(up), control(), H.call(function() last = 1 end),
    -- (a Fight can miss: again until it does not)
    H.driveUntil(function() return C.at ~= nil end, 9000, { H.call(function()
      if listed(fighter) then H.setPad({}) else choose(function() return fighter end, 0x00)() end
    end) }, c.name .. ": the last enemy fell"),
    H.driveUntil(function() return over() or C.n >= 1500 end, 9000, { H.call(page) }, c.name .. ": its end"), judge())
end
ending({ name = "lines", lines = true, form = 0x1F9 }, { H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10), H.paceToEncounter("fightover", 0) })

-- hidden: the last enemy hidden for a while, $3A95 set as the scripts that hide one to bring
-- one back set it: a change of waves, which shows what is raised (#593)
do
  local n, seen, miss, was = 0, 0, 0, nil
  add(start({ name = "hidden" }), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10), H.paceToEncounter("fightover", 0),
    H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the cave's enemies, hidden", 5),
    seat(TERRA), H.call(function() hold = true end), raise(up), control(), H.call(function() emu.addEventCallback(function()
      if not C or C.name ~= "hidden" or not C.bank0 or n > 400 then return end
      n = n + 1
      if n <= 400 then
        -- (the hidden one out of the enemies not dead, $2F2F, as a hide takes it out: so $3A95 alone says one is
        -- coming, as between kill_monsters_wait and the show; Ot6FoeOnWay's other term reads nothing)
        was = was or H.readByte(0x2F2F)
        H.writeByte(0x3A95, 1); H.writeByte(0x3A77, 0); H.writeByte(0x2F2F, 0)
        if n > 16 then seen = seen + 1; if arrows() == 0 then miss = miss + 1 end end
      else H.writeByte(0x3A95, 0); H.writeByte(0x3A77, 3); H.writeByte(0x2F2F, was); C.done = H.frame end
    end, emu.eventType.startFrame) end),
    H.waitUntil(function() return C.done ~= nil end, 600, "the enemies are back", 1),
    H.waitUntil(function() return glows(C.seat) and arrows() > 0 end, 600, "RULE back: the glow and the arrow show", 1),
    H.call(function()
      H.log(string.format("[fightover] hidden: %d frames read while hidden, no arrow on %d; the glow and the arrow %d frames after the enemies",
        seen, miss, H.frame - C.done))
      H.assertEq(seen >= 300, true, "control: hidden: 300 frames or more read")
      H.assertEq(miss, 0, "RULE wave: hidden: the arrow shows while $3A95 alone says one is on its way")
      H.assertEq(H.frame - C.done <= 30, true, "RULE back: the glow and the arrow show within 30 frames")
      H.assertEq(raised(C.seat), 1, "RULE back: the point is raised still")
      C, hold, last = nil, false, nil
    end))
end

-- a run
add(start({ name = "run", run = true }), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10), H.paceToEncounter("fightover", 0),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the cave's enemies", 5),
  seat(TERRA), H.call(function() hold = true end), raise(up), control(),
  H.driveUntil(over, 9000, { H.call(function() H.setPad({ l = true, r = true }) end) }, "the party is gone"), judge())

-- a scene in the middle
add(start({ name = "middle", middle = 0x07 }), H.loadState("build/states/vargas_entry.mss.lua"),
  H.driveUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 9000, { H.call(function() press("a") end) }, "Vargas"),
  seat(EDGAR), H.call(function() hold = true end),
  H.call(function() waits[seatOf(TERRA)] = true end), queue(function() return seatOf(TERRA) end, 0x00), raise(up), control(),
  -- (a battle message waits for the windows to close: EDGAR and LOCKE confirm a Fight, which
  -- waits, EDGAR's point still raised; and TERRA's goes to Vargas, DECLARED)
  H.call(function() waits[C.seat], waits[seatOf(LOCKE)] = true, true end), queue(up, 0x00), queue(function() return seatOf(LOCKE) end, 0x00),
  H.call(function()
    for m = 0, 5 do if H.readWord(0x57C0 + 2 * m) == 0x0103 then C.vargas = m end end
    -- (the Ipoohs take the blows meant for him until they fall)
    for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, m == C.vargas and 10800 or 1) end end
    waits[seatOf(TERRA)] = nil
  end),
  H.driveUntil(function() return C.across ~= nil end, 12000, { H.call(function()      -- (until one of her Fights hits)
    local s = seatOf(TERRA)
    if listed(s) then H.writeByte(0x3521 + 2 * listed(s), 1 << C.vargas); H.setPad({}) else choose(function() return s end, 0x00)() end
  end) }, "\"Enough!!\""),
  H.call(function()
    local moved, t2 = 0, {}
    for s = 0, 3 do
      local a = C.across[s]
      t2[#t2 + 1] = string.format("%d+%d -> %d+%d", a[1], a[2], a[3], a[4])
      if a[1] ~= a[3] or a[2] ~= a[4] then moved = moved + 1 end
    end
    H.log("[fightover] across the scene's command, bank + raised by seat: " .. table.concat(t2, ", "))
    H.assertEq(C.across[C.seat][2] > 0, true, "control: a point was raised as the scene began")
    H.assertEq(moved, 0, "RULE middle: a scene in the middle of the fight moves no one's points")
  end))

-- the list: a point raised, the kit list opened on it, and the last enemy felled under it (#595)
do
  local fighter, kit
  add(start({ name = "list", list = true, lread = 0, lbad = 0 }), H.loadState("build/states/kolts_cave.mss.lua"),
    H.waitFrames(10), H.paceToEncounter("fightover", 0),
    H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "list: the cave's enemies", 5),
    H.call(function()
      for s = 3, 0, -1 do
        if H.readByte(0x3ED8 + 2 * s) ~= 0xFF then
          for r = 0, 3 do
            local c = H.readByte(0x202E + 12 * s + 3 * r)
            if (c == 0x09 or c == 0x0A) and not C.seat then C.seat, kit = s, c end
          end
        end
      end
      H.assertEq(C.seat ~= nil, true, "control: list: a seated member has Tools or Blitz")
      for s = 0, 3 do
        if s ~= C.seat and H.readByte(0x3ED8 + 2 * s) ~= 0xFF and H.readByte(0x202E + 12 * s) == 0x00 then fighter = s end
      end
      H.assertEq(fighter ~= nil, true, "control: list: another can Fight")
      H.log(string.format("[fightover] list: seat %d opens command $%02X's list, seat %d Fights", C.seat, kit, fighter))
      hold, last = true, 1
      for i = 0, 3 do H.writeByte(0x3E9C + 2 * i, 3) end
    end),
    -- (all but one enemy down first: each at 1 HP, DECLARED, so a Fight fells one)
    H.driveUntil(function() return living() <= 1 end, 9000, { H.call(function()
      if listed(fighter) then H.setPad({}) else choose(function() return fighter end, 0x00)() end
    end) }, "list: one enemy left"),
    H.waitUntil(function() return not listed(fighter) and H.readByte(MENU) ~= 0 end, 3000, "list: a window again", 1),
    H.call(function() waits[fighter] = true end), queue(function() return fighter end, 0x00), raise(up),
    H.driveUntil(function() return C.open ~= nil and H.frame - C.open >= 12 end, 3000,
      { H.call(function() choose(up, kit)() end) }, "list: the list is up, a point on it"),
    H.call(function()
      H.setPad({})
      C.bank0 = bank(C.seat)
      H.assertEq(raised(C.seat) > 0, true, "control: list: a point is raised on the open list")
      waits = {}
    end),
    H.driveUntil(function() return C.at ~= nil end, 3000, { H.call(function() H.setPad({}) end) },
      "list: the last enemy fell under the open list"),
    -- (nothing pressed while the list stands: it closes as the victory begins, and an A would pick its row)
    H.driveUntil(over, 6000, { H.call(function()
      if H.readByte(MENU) ~= 0 then H.setPad({}) else page() end
    end) }, "list: the battle's end"),
    H.call(function()
      H.log(string.format("[fightover] list: %d frames read with the list up from 8 after it was decided, %d wrong",
        C.lread, C.lbad))
      H.assertEq(C.lpre, 0, "control: list: the list read right while the point stood")
      H.assertEq(C.lread >= 1, true, "control: list: the list stood open 8 frames or more after it was decided")
      H.assertEq(C.lbad, 0, "RULE list: the open list shows the prices at the boost left once it is decided")
    end),
    judge())
end
H.run({ maxFrames = 120000 }, steps)
