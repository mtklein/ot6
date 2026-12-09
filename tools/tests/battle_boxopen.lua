-- @suite savestate=wob_esper_mtn_hunt
-- battle_boxopen.lua -- the shield lines stay on the screen while an attack's
-- name or message box goes up, and nothing of the box shows before it.
--
-- Vanilla turns bg1 and bg3 off while it makes the top box, and the shield
-- lines, bg3 cells, blinked off for about 12 frames at every attack's name
-- (#573 fixed the same at the box's close).  bg3 stays on; the name, drawn
-- before its box shows, is hidden until then (Ot6NameBoxOpen_ext, the split
-- hdma table's text rows).
--
-- From wob_esper_mtn_hunt, three fights, the formation DECLARED
-- (tools/state_write_waivers.txt) at LoadBattleProp: the mountain's five
-- Slurms ($0A6), six Vectaurs ($227), and Tritoch (487), a boss.  In each, by
-- the menus, TERRA casts Fire three times (STRAGO and the others Defend), the
-- monsters acting as they will; the monsters' HP is held and the party's
-- too, at 9999 (a Vectaur is level 59: its special felled TERRA from full HP in v0.58's replay, and her second Fire never
-- came, build/attempts/wt/v058-rc/repairs/boxopen_felled.log), its MP topped up (Tritoch's Rasp emptied TERRA's, and her second Fire was
-- never cast), and no weakness of theirs is known at the open (declared), so the
-- fight lasts and a first Fire on one is announced.  H.boxOpenWatch reads every box in
-- the pixels on every frame from its command's start.
--   RULE lines: no line that was up before a box is off the screen on any
--     frame of its making;
--   RULE early: nothing shows in the box's place before the box does;
--   RULE whole: a name box's first frame has its name, in its place.
--   Controls: three name boxes or more in each fight, with every line of the
--     formation up before one; two message boxes or more; boxes judged for
--     RULE early (no sprite in the box's place).
-- Mutants (configure.py): boxlayers (both opens' layers back to $12) red at
-- RULE lines, boxhide (the name never hidden) at RULE early.
local H = dofile("tools/tests/lib/ot6.lua")
local TERRA, FIRE = 0x00, 0x00
local FIGHTS = { { 0x0A6, 5, "five Slurms" }, { 0x227, 6, "six Vectaurs" }, { 487, 1, "Tritoch" } }
local form, HOLD = nil, false
emu.addMemoryCallback(function() if form then H.writeWord(0x11E0, form); form = nil end end, emu.callbackType.exec,
  H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  for m = 0, 5 do if H.readWord(0x3BFC + m * 2) > 0 then H.writeWord(0x3BFC + m * 2, 30000) end end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, 9999) end
    H.writeWord(0x3C08 + s * 2, H.readWord(0x3C30 + s * 2))
  end
end, emu.eventType.startFrame)

local steps, messages, judged = { H.waitFrames(20), H.call(function() H.boxOpenWatch() end) }, 0, 0
local function add(s) steps[#steps + 1] = s end
for _, F in ipairs(FIGHTS) do
  local done = 0
  add(H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"))
  add(H.waitFrames(30))
  add(H.call(function() HOLD, form, H.boxOpen.log = false, F[1], {} end))
  add(H.paceToEncounter(F[3], 0))
  add(H.waitUntil(function() return H.battleActive() end, 900, "battle active", 5))
  add(H.call(function()
    HOLD = true
    -- (no weakness known yet, whatever the play found: the first Fire on one is announced, a message box)
    for m = 0, 5 do H.writeByte(0x3E91 + m * 2, 0) end
    H.assertEq(H.readWord(0x11E0) & 0x3FF, F[1], "control: the staged fight is " .. F[3])
  end))
  add(H.lazy(function()
    local plan = {}
    for i = 1, 3 do plan[i] = { who = TERRA, cmd = 0x02, spell = FIRE, boost = 0 } end
    return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = 12000, untilPlanDone = true,
      planDone = function()
        local n = 0
        for _, c in ipairs(H.boxOpen.log) do if c.kind ~= "message" then n = n + 1 end end
        if n >= 3 then done = done + 1 end
        return done >= 300
      end })
  end))
  add(H.call(function()
    local n = { n = 0, gone = 0, early = 0, torn = 0, most = 0 }
    for kind, k in pairs(H.boxOpenTotals()) do
      H.log(string.format("[boxopen] %s: %d %s box(es), %d with lines up before (the most %d), lines gone on %d frames, "
        .. "early on %d, torn %d; %d judged for early", F[3], k.n, kind, k.withLines, k.most, k.gone, k.early, k.torn, k.judged))
      if kind == "message" then messages = messages + k.n else n.n = n.n + k.n end
      judged = judged + k.judged
      n.gone, n.early, n.torn, n.most = n.gone + k.gone, n.early + k.early, n.torn + k.torn, math.max(n.most, k.most)
    end
    H.assertEq(n.n >= 3, true, "control: " .. F[3] .. ": three name boxes or more")
    H.assertEq(n.most, F[2], "control: " .. F[3] .. ": every line was up before one")
    H.assertEq(n.gone, 0, "RULE lines: " .. F[3] .. ": no line leaves the screen while a box goes up")
    H.assertEq(n.early, 0, "RULE early: " .. F[3] .. ": nothing shows in the box's place before the box")
    H.assertEq(n.torn, 0, "RULE whole: " .. F[3] .. ": a name box's first frame has its name in place")
  end))
end
add(H.call(function()
  H.assertEq(messages >= 2, true, "control: two message boxes or more (" .. messages .. ")")
  H.assertEq(judged >= 6, true, "control: six boxes or more judged for RULE early (" .. judged .. ")")
end))
H.run({ maxFrames = 90000 }, steps)
