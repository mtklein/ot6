-- @suite slow savestate=wob_esper_mtn_hunt
-- battle_kitlost.lua -- the kit's entry is played when its action runs, not when it is confirmed (#594).
--
-- H.kitBattle used to count a plan entry done at its confirm.  A character who lost the queued action before
-- it ran (Petrified, KO'd, put to sleep) never got it back, and once the plan was spent the kit stopped caring
-- for the party, so the bag's cures went unused (battle_shadowpin's group 3 on the replay of 7e8c2ab57: CYAN's
-- Stop confirmed, CYAN Petrified before the cast, 16 Softs unused, the try played out its 9,000 frames).  Now
-- an entry counts once its command enters ExecCmd; one lost before that returns to the plan, and the kit's care,
-- which serves the entry's character while it has an entry to play, cures it first.
--
-- From wob_esper_mtn_hunt into whatever the mountain deals; the first window that opens is the subject's.  From
-- a snapshot there, two arms, each H.kitBattle with one entry, the subject's Fight (idle Defend, untilPlanDone):
--   1. the kit: the Fight is confirmed, and the subject is KO'd while it waits in the command list; the kit
--      must see it lost, its care must raise the subject (a Fenix Down, by the menus), and the Fight must be
--      entered again and run: RULE run.
--   2. the old rule (H.KIT594_OFF, the kit before): the same loss; the Fight never runs again in as many
--      frames (the control: the negative the rule is measured against).
-- DECLARED (tools/state_write_waivers.txt), battle_lostturn's staging: the KO is written into the next monster
-- action's "status to set" as its statuses are applied (UpdateStatus; the subject's immunity to it lifted), and
-- the confirmed Fight's advance-wait counter is held until then, so the loss finds it waiting; the monsters' HP
-- is held and the living party's topped up, so the fight lasts and nothing else is lost.  Everything after,
-- the raise included, is the engine's and the kit's, through the real menu.
-- OT6_LEVERS=KIT594_OFF runs both arms on the old rule: red at RULE run (the negative by hand).
local H = dofile("tools/tests/lib/ot6.lua")
local FENIX = 0xF0
local BUDGET = 9000          -- frames an arm may play

local seat, who, snap, req, W, HOLD = nil, nil, nil, nil, nil, false
local function on(addr, f) emu.addMemoryCallback(f, emu.callbackType.exec, addr, addr) end
local function x() return emu.getState()["cpu.x"] & 0xFF end
local actor = nil
on(H.sym("ExecCmd@battle_code"), function()
  actor = x()
  if not W or actor ~= seat * 2 or (H.readByte(0xB1) & 1) ~= 0 or H.readByte(0xB5) ~= 0x00 then return end
  -- the subject's Fight runs: before the loss (it must not), or after it (RULE run)
  if W.landed then W.ranAfter = W.ranAfter or H.frame else W.ranBefore = H.frame end
end)
on(H.sym("UpdateStatus"), function()
  if not W or not W.armed or W.landed then return end
  if actor == nil or actor < 8 then return end
  -- declared staging: the KO lands with this monster's action
  H.writeWord(0x331C + seat * 2, H.readWord(0x331C + seat * 2) | 0x0080)
  H.writeWord(0x3DD4 + seat * 2, H.readWord(0x3DD4 + seat * 2) | 0x0080)
  W.landed = H.frame
  W.listed = H.readByte(0x32CC + seat * 2)
  H.log(string.format("[kitlost] f%d the KO lands on seat %d with monster %d's action (its command list $%02X)",
    H.frame, seat, (actor - 8) // 2, W.listed))
end)
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: the fight lasts, and nobody but the subject falls
  for m = 0, 5 do if H.readWord(0x3BFC + m * 2) > 0 then H.writeWord(0x3BFC + m * 2, 30000) end end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
  end
  if not W then return end
  -- the Fight confirmed and in the command list: armed, and held waiting until the KO has landed
  if not W.armed and H.vars.kit and H.vars.kit[1] and H.readByte(0x32CC + seat * 2) ~= 0xFF then
    W.armed = H.frame
    H.log(string.format("[kitlost] f%d the Fight is in seat %d's command list: armed", H.frame, seat))
  end
  if W.armed and not W.landed then H.writeByte(0x3AB5 + seat * 2, 0) end
  if W.landed and (H.readByte(0x3EE4 + seat * 2) & 0x80) ~= 0 then W.fell = W.fell or H.frame end
  if W.fell and (H.readByte(0x3EE4 + seat * 2) & 0x80) == 0 and H.readWord(0x3BF4 + seat * 2) > 0 then
    W.raised = W.raised or H.frame
  end
end, emu.eventType.startFrame)

local played = {}
local function arm(name, old)
  return {
    H.call(function()
      H.setPad({})
      H.KIT594_OFF = old
      H.vars.kit = {}
      W = { name = name, t0 = H.frame }
    end),
    H.lazy(function()
      return H.kitBattle({ { who = who, cmd = 0x00, boost = 0 } }, { idle = "defend", untilPlanDone = true,
        maxFrames = BUDGET + 2000, planDone = function() return W.ranAfter ~= nil end,
        giveUp = function() return H.frame - W.t0 > BUDGET end })
    end),
    H.call(function()
      local r = H.vars.kit[1]
      H.log(string.format("[kitlost] %s: armed f%s, the KO f%s (list $%02X), fell f%s, raised f%s, the Fight ran "
        .. "before the KO f%s, after it f%s; the kit's record: confirmed f%s, executed %s, lost %s", name,
        tostring(W.armed), tostring(W.landed), W.listed or 0xFF, tostring(W.fell), tostring(W.raised),
        tostring(W.ranBefore), tostring(W.ranAfter), tostring(r and r.frame), tostring(r and r.executed),
        tostring(r and r.lost)))
      H.assertEq(W.landed ~= nil and W.fell ~= nil, true, "control: " .. name .. ": the KO landed on the subject")
      H.assertEq(W.listed ~= nil and W.listed ~= 0xFF and W.ranBefore == nil, true,
        "control: " .. name .. ": the Fight was waiting in the command list when it landed")
      played[name] = { frames = H.frame - W.t0, ranAfter = W.ranAfter, raised = W.raised, rec = r }
      HOLD = false
      W = nil
    end),
  }
end

local steps = {
  H.waitFrames(20),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.invCountOf(FENIX) >= 1, true, string.format("the bag holds a Fenix Down for the kit's care (%d)",
      H.invCountOf(FENIX)))
  end),
  H.paceToEncounter("kitlost", 0),
  H.call(function() HOLD = true end),
  H.waitUntil(function() return H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05 end, 3000,
    "the first command window", 1),
  H.waitFrames(20),
  H.call(function()
    seat = H.readByte(0x62CA) & 3
    who = H.readByte(0x3ED8 + seat * 2)
    H.log(string.format("[kitlost] formation $%03X, the subject: seat %d, character %d", H.readWord(0x11E0), seat, who))
    snap = H.requestSaveState()
  end),
  H.waitFrames(3),
  H.call(function() H.checkReq(snap, "the snapshot at the subject's window") end),
}
local function add(t) for _, s in ipairs(t) do steps[#steps + 1] = s end end
add(arm("the kit", false))
add({
  H.call(function() HOLD = true; H.setPad({}); req = H.requestLoadState(snap.blob) end),
  H.waitFrames(6),
  H.call(function() H.checkReq(req, "the snapshot at the subject's window"); H.rearmInputInjection() end),
})
add(arm("the old rule", true))
add({ H.call(function()
  H.KIT594_OFF = false
  local new, old = played["the kit"], played["the old rule"]
  H.assertEq(new.raised ~= nil, true, "RULE care: the kit's care raises the subject, its entry lost and not yet run")
  H.assertEq(new.ranAfter ~= nil, true, "RULE run: the lost Fight is entered again and runs")
  H.assertEq(new.rec ~= nil and new.rec.lost == 1 and new.rec.executed == new.ranAfter, true,
    "RULE run: the kit's record says the entry was lost once and executed when the Fight ran")
  H.assertEq(old.ranAfter, nil, string.format("control: under the old rule the lost Fight never runs again "
    .. "(%d frames played; the kit's arm ran it %d frames after its start)", old.frames, new.frames))
  H.assertEq(old.frames >= new.frames, true, "control: and the old rule's arm played at least as long")
  H.log("[kitlost] PASS: a lost entry returns, care first, and its action runs")
end) })
H.run({ maxFrames = 120000 }, steps)
