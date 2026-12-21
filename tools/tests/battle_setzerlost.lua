-- @suite slow
-- battle_setzerlost.lua -- SETZER's row is played when it runs, not when it is confirmed (#594, the rule
-- battle_kitlost holds H.kitBattle to).
--
-- H.setzerBattle used to count a plan entry done at its confirm.  A SETZER who lost his queued row before it ran
-- (KO'd, Petrified, put to sleep) never got it back, and once the plan was spent the table stopped caring for
-- him (its care serves SETZER only while the plan has an entry to play).  Now a row counts once SETZER's command
-- enters ExecCmd (M.kitActWatch, the kit's watch); one lost before that returns to the plan as the next entry,
-- and the care raises or cures him first.
--
-- Played: Continue the wor-tomb-v1 battery, care to full, SETZER in the party's widest guard (the room's bodies
-- Zombie him; battle_setzergrey's opening), walk Darill's Tomb's east room into a random battle, and snapshot
-- SETZER's first command window.  From it, two arms, each H.setzerBattle with one entry, Coin Toss unboosted
-- (untilPlanDone):
--   1. the table: the Coin Toss is confirmed, and SETZER is KO'd while it waits in his command list; the table
--      must see it lost, its care must raise him (a Fenix Down, by the menus), and the Coin Toss must be entered
--      again and run: RULE care, RULE run.
--   2. the old rule (H.SETZER594_OFF, the table before): the same loss; the Coin Toss never runs again in as many
--      frames (the control the rule is measured against).
-- DECLARED (tools/state_write_waivers.txt), battle_kitlost's staging: the KO is written into the next monster
-- action's "status to set" as its statuses are applied (UpdateStatus; SETZER's immunity to it lifted), and the
-- confirmed row's advance-wait counter is held until then, so the loss finds it waiting; the monsters' HP is held,
-- the living party's topped up and the others kept from Death, Petrify and Zombie, so the fight lasts and nothing
-- else is lost.  Everything after, the raise
-- included, is the engine's and the table's, through the real menu.
-- OT6_LEVERS=SETZER594_OFF runs both arms on the old rule: red at RULE care (the negative by hand).
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")
local SETZER, COIN, SLOT_CMD, FENIX = 9, 0x59, 0x0F, 0xF0
local BUDGET = 9000          -- frames the table's arm may play
-- the old rule's arm plays as long as the table's took and 600 frames more (at least 2,000): long enough that a
-- row the old rule would run again has run, and short of the wipe a party without SETZER's care comes to in a
-- long fight (the sweep's draws on the palette fix's ROM wiped 3,500 to 4,800 frames in, with SETZER down)

local seat, snap, req, W, HOLD = nil, nil, nil, nil, false
local function on(addr, f) emu.addMemoryCallback(f, emu.callbackType.exec, addr, addr) end
local function x() return emu.getState()["cpu.x"] & 0xFF end
local actor = nil
on(H.sym("ExecCmd@battle_code"), function()
  actor = x()
  if not W or actor ~= seat * 2 or (H.readByte(0xB1) & 1) ~= 0 or H.readByte(0xB5) ~= SLOT_CMD then return end
  -- SETZER's table row runs: before the loss (it must not), or after it (RULE run)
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
  H.log(string.format("[setzerlost] f%d the KO lands on SETZER (seat %d) with monster %d's action (his command list "
    .. "$%02X)", H.frame, seat, (actor - 8) // 2, W.listed))
end)
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: the fight lasts, and nobody but SETZER falls (the others are kept from Death, Petrify
  -- and Zombie at the source, their settable statuses: the tomb's Exorays Zombie them, and a party with SETZER
  -- down and nobody caring for it read wiped in the old rule's arm, sweep/ s12-s56)
  for m = 0, 5 do if H.readWord(0x3BFC + m * 2) > 0 then H.writeWord(0x3BFC + m * 2, 30000) end end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
    if s ~= seat and (H.readByte(0x331C + s * 2) & 0xC2) ~= 0 then
      H.writeByte(0x331C + s * 2, H.readByte(0x331C + s * 2) & 0x3D)
    end
  end
  if not W then return end
  -- the row confirmed and in his command list: armed, and held waiting until the KO has landed
  if not W.armed and W.plan[1].confirmedAt ~= nil and H.readByte(0x32CC + seat * 2) ~= 0xFF then
    W.armed = H.frame
    H.log(string.format("[setzerlost] f%d the Coin Toss is in SETZER's command list: armed", H.frame))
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
      H.SETZER594_OFF = old
      W = { name = name, t0 = H.frame, plan = { { row = COIN, boost = 0 } } }
    end),
    H.lazy(function()
      return H.setzerBattle(W.plan, { untilPlanDone = true, maxFrames = BUDGET + 2000,
        giveUp = function()
          -- (under OT6_LEVERS=SETZER594_OFF the table's own arm plays the old rule: 2,000 frames)
          local t = played["the table"]
          local cap = old and math.max(2000, t.frames + 600) or H.lever("SETZER594_OFF") and 2000 or BUDGET
          return W.ranAfter == nil and H.frame - W.t0 > cap
        end })
    end),
    H.call(function()
      local p, r = W.plan[1], (H.vars.setzer or {})[1]
      H.log(string.format("[setzerlost] %s: armed f%s, the KO f%s (list $%02X), fell f%s, raised f%s, the row ran "
        .. "before the KO f%s, after it f%s; the table: confirmed f%s, executed f%s, lost %s, record %s", name,
        tostring(W.armed), tostring(W.landed), W.listed or 0xFF, tostring(W.fell), tostring(W.raised),
        tostring(W.ranBefore), tostring(W.ranAfter), tostring(p.confirmedAt), tostring(p.executedAt),
        tostring(p.lostN), r and string.format("row $%02X exec f%d", r.row, r.f) or "none"))
      H.assertEq(W.landed ~= nil and W.fell ~= nil, true, "control: " .. name .. ": the KO landed on SETZER")
      H.assertEq(W.listed ~= nil and W.listed ~= 0xFF and W.ranBefore == nil, true,
        "control: " .. name .. ": the Coin Toss was waiting in his command list when it landed")
      played[name] = { frames = H.frame - W.t0, ranAfter = W.ranAfter, raised = W.raised, lostN = p.lostN,
        executedAt = p.executedAt, rec = r }
      HOLD = false
      W = nil
    end),
  }
end

local steps = {
  H.bootCheckpoint("wor-tomb-v1"),
  H.fieldCare({ threshold = 1.0, tag = "before the walk" }),
  H.guardOn(SETZER, "SETZER", 0x02, 0x20, { threats = H.ARC_THREATS["wor-falcon"], tag = "SETZER's guard" }),
  H.call(function()
    H.assertEq(H.invCountOf(FENIX) >= 1, true, string.format("the bag holds a Fenix Down for the table's care (%d)",
      H.invCountOf(FENIX)))
  end),
  (function()
    local wp, WPS = 1, { { 124, 26 }, { 120, 11 } }
    return H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
      H.navTo(function() return WPS[wp][1] end, function() return WPS[wp][2] end,
        { maxFrames = 8000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() wp = wp % #WPS + 1 end),
    }, "a random battle in the east room")
  end)(),
  H.call(function() HOLD = true end),
  H.driveUntil(function()
    if H.readByte(0x7BCA) == 0 or H.readByte(0x7BC2) ~= 0x05 then return false end
    local a = H.readByte(0x62CA) & 3
    return H.readByte(0x3ED8 + a * 2) == SETZER
  end, 6000, {
    -- the others' windows, until SETZER's: each Defends (Right, A), as the table's others do
    { tick = function()
      local open = H.readByte(0x7BCA) ~= 0
      local st = H.readByte(0x7BC2)
      if open and st == 0x05 and (H.frame % 12) < 4 then H.setPad({ right = true })
      elseif open and st == 0x27 and (H.frame % 12) < 4 then H.setPad({ a = true })
      elseif not open and H.battleKeyWait() and (H.frame % 12) < 4 then H.setPad({ a = true })
      else H.setPad({}) end
      return "frame"
    end, reset = function() end },
  }, "SETZER's first command window"),
  H.release(),
  H.waitFrames(20),
  H.call(function()
    seat = H.readByte(0x62CA) & 3
    H.assertEq(H.readByte(0x3ED8 + seat * 2), SETZER, "the window is SETZER's")
    H.log(string.format("[setzerlost] formation $%03X, SETZER at seat %d, $be %02X", H.readWord(0x11E0), seat,
      H.readByte(0xBE)))
    snap = H.requestSaveState()
  end),
  H.waitFrames(3),
  H.call(function() H.checkReq(snap, "the snapshot at SETZER's window") end),
}
local function add(t) for _, s in ipairs(t) do steps[#steps + 1] = s end end
add(arm("the table", false))
add({
  H.call(function() HOLD = true; H.setPad({}); req = H.requestLoadState(snap.blob) end),
  H.waitFrames(6),
  H.call(function() H.checkReq(req, "the snapshot at SETZER's window"); H.rearmInputInjection() end),
})
add(arm("the old rule", true))
add({ H.call(function()
  H.SETZER594_OFF = false
  local new, old = played["the table"], played["the old rule"]
  H.assertEq(new.raised ~= nil, true, "RULE care: the table's care raises SETZER, his row lost and not yet run")
  H.assertEq(new.ranAfter ~= nil, true, "RULE run: the lost Coin Toss is entered again and runs")
  H.assertEq(new.lostN == 1 and new.executedAt == new.ranAfter and new.rec ~= nil and new.rec.row == COIN, true,
    "RULE run: the table's entry was lost once, executed when the Coin Toss ran, and its record is the Coin Toss")
  H.assertEq(old.ranAfter, nil, string.format("control: under the old rule the lost Coin Toss never runs again "
    .. "(%d frames played; the table's arm ran it %d frames after its start)", old.frames, new.frames))
  H.assertEq(old.frames >= new.frames, true, "control: and the old rule's arm played at least as long")
  H.log("[setzerlost] PASS: a lost row returns, care first, and it runs")
end) })
H.run({ maxFrames = 200000 }, steps)
