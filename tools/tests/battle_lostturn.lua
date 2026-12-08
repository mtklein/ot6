-- @suite slow savestate=wob_esper_mtn_hunt
-- battle_lostturn.lua -- a character who loses the turn with Boost Points
-- raised gets them back: no glow, no arrow, and the next window opens with
-- nothing raised.
--
-- R at the open command window raises points the bank has not paid yet
-- (Ot6ActionEnd charges it as the action ends).  A character felled there
-- never acted, and nothing took the raise back: the body on the ground kept
-- the glow and the arrow, and after a Fenix Down the next command opened
-- already boosted (v0.57's audit, STRAGO at Esper Mountain; a Zombie did the
-- same).  Ot6LostTurn (ot6_boost.asm) returns them where vanilla closes the
-- window of a character who cannot act.
--
-- From wob_esper_mtn_hunt into whatever the mountain deals; the first window
-- that opens is the subject's.  From a snapshot there, per case, R by the
-- pad, then the loss.  DECLARED (tools/state_write_waivers.txt): the loss is
-- written into the next monster action's "status to set" as its statuses are
-- applied (UpdateStatus; the subject's immunity to it lifted), or the subject's bit into "can't be targeted"
-- ($2F4C, what a Sneeze sets); the monsters' HP is held and the party's
-- topped up, so the fight lasts, and the queued case's Fight is held waiting.  Everything after is the engine's.
--   fell, stone, zombie, asleep, muddled, berserk, removed: nothing chosen;
--   queued: a boosted Fight confirmed, felled before its turn came;
--   acting: felled inside the subject's own boosted Fight.
-- Read on each:
--   RULE back: once the action is over the raise is 0 and the bank is what it
--     was (acting: the bank is one less, the Fight was bought);
--   RULE arrow: the name row's cell (VRAM) shows the bank's pips, no arrow;
--   RULE glow: the subject's outline (CGRAM) is none of the glow's colours;
--   RULE revive (fell, queued): an ally's Fenix Down raises the subject, whose
--     next window opens with nothing raised and the same bank.
-- Controls: the raise, its arrow and its glow seen before the loss; the loss
-- landed (seen on the subject after the action that brought it, and still there when judged, but for Sleep and Muddle: the
-- next monster's blow wakes its target, as it did in v0.58's replay, build/attempts/wt/v058-rc/repairs/lostturn_woken.log);
-- the Fight of the queued case was in the command list.
-- Mutants (configure.py): lostturn (Ot6LostTurn returns at once) red at RULE
-- back on the first fall; lostbegun (the begun test dropped) red at RULE back
-- in the subject's own Fight, a boost for nothing.
local H = dofile("tools/tests/lib/ot6.lua")
local CASES = {
  { name = "fell", set = 0x0080, revive = true },
  { name = "stone", set = 0x0040 },
  { name = "zombie", set = 0x0002 },
  { name = "asleep", set = 0x8000 },
  { name = "muddled", set = 0x2000 },
  { name = "berserk", set = 0x1000 },
  { name = "removed", gone = true },
  { name = "queued", set = 0x0080, commit = true, revive = true },
  { name = "acting", set = 0x0080, commit = true, own = true },
}
local PIP = { [0x72] = 0, [0x73] = 1, [0x75] = 2, [0x76] = 3, [0x77] = 4, [0x79] = 5 }
local ARROW = { [0x68] = 1, [0x6C] = 2, [0x6D] = 3 }
local vram, cgram = emu.memType.snesVideoRam, emu.memType.snesCgRam

local seat, snap, W, HOLD = nil, nil, nil, false
local function bank() return H.readByte(0x3E9C + seat * 2) end
local function raised() return H.readByte(0x3E9D + seat * 2) end
local function window() return H.readByte(0x7BCA) ~= 0 and (H.readByte(0x62CA) & 3) == seat end
local function status() return H.readWord(0x3EE4 + seat * 2) end
-- the subject's name row's cell in the party window, as VRAM has it
local function cell()
  for r = 0, 3 do
    if H.readByte(0x64D6 + r) == seat then return emu.readWord((0x7834 + 64 * r) * 2, vram) & 0xFF end
  end
  return 0xFF
end
-- the glow's outline colours, from the ROM (its first is the plain outline); the
-- subject's outline
local GLOW = {}
do
  local t = H.sym("Ot6AuraOutline") & 0x3FFFFF
  for i = 1, 14 do GLOW[H.readRomWord(t + 2 * i)] = true end
end
local function glows() return GLOW[emu.readWord((0x80 + (4 + seat) * 16 + 1) * 2, cgram) & 0x7FFF] == true end

local function on(addr, f) emu.addMemoryCallback(f, emu.callbackType.exec, addr, addr) end
local function x() return emu.getState()["cpu.x"] & 0xFF end
-- the action now resolving, by whom (ExecCmd's x)
local actor = nil
on(H.sym("ExecCmd@battle_code"), function()
  actor = x()
  if W and W.armed and actor == seat * 2 and (H.readByte(0xB1) & 1) == 0 then W.began = W.began or H.frame end
end)
on(H.sym("UpdateStatus"), function()
  if not W or not W.armed or W.landed then return end
  if W.c.own then
    if not W.began or actor ~= seat * 2 then return end
  elseif actor == nil or actor < 8 or W.began then return end
  -- declared staging: the loss lands with this action
  if W.c.gone then H.writeByte(0x2F4C, H.readByte(0x2F4C) | (1 << seat))
  else
    H.writeWord(0x331C + seat * 2, H.readWord(0x331C + seat * 2) | W.c.set)   -- whatever the subject's gear blocks
    H.writeWord(0x3DD4 + seat * 2, H.readWord(0x3DD4 + seat * 2) | W.c.set)
  end
  W.landed = H.frame
  W.listed = H.readByte(0x32CC + seat * 2)
  W.begunThen = W.began ~= nil      -- (read now: the fallen subject's emptied turn passes ExecCmd later)
end)
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: the fight lasts
  for m = 0, 5 do if H.readWord(0x3BFC + m * 2) > 0 then H.writeWord(0x3BFC + m * 2, 30000) end end
  -- and a Fight chosen waits (its advance-wait counter held) for the monster
  -- that fells its character
  if W and W.armed and W.c.commit and not W.c.own and not W.landed then H.writeByte(0x3AB5 + seat * 2, 0) end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
  end
end, emu.eventType.startFrame)
emu.addEventCallback(function()
  if not W or not W.landed then return end
  if W.c.set and (status() & W.c.set) == W.c.set then W.took = true end
  -- the action's script ran and ended: the engine has settled it
  if H.readByte(0x57BF) ~= 0 then W.busy = true elseif W.busy then W.over = W.over or H.frame end
  -- the window that opens after the revive, on its first frame
  if W.judged and not W.reopened and window() and (status() & 0x80) == 0 then
    W.reopened = { f = H.frame, raised = raised(), bank = bank() }
  end
end, emu.eventType.endFrame)

local function tap(b)
  return H.seqStep({ H.call(function() H.setPad({ [b] = true }) end), H.waitFrames(5),
    H.call(function() H.setPad({}) end), H.waitFrames(14) })
end

local steps = {
  H.waitFrames(20),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("lostturn", 0),
  H.call(function() HOLD = true end),
  H.waitUntil(function() return H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05 end, 3000,
    "the first command window", 1),
  H.waitFrames(20),
  H.call(function()
    seat = H.readByte(0x62CA) & 3
    H.log(string.format("[lostturn] formation $%03X, the subject: seat %d, character %d, bank %d", H.readWord(0x11E0),
      seat, H.readByte(0x3ED8 + seat * 2), bank()))
    H.assertEq(bank() >= 1, true, "control: the subject holds a point to raise")
    snap = H.requestSaveState()
  end),
  H.waitFrames(3),
}
local function add(s) steps[#steps + 1] = s end
local judged = 0
for i, c in ipairs(CASES) do
  if i > 1 then
    add(H.call(function() H.setPad({}); W = nil; H.requestLoadState(snap.blob) end))
    add(H.waitFrames(6))
  end
  add(tap("r"))
  add(H.call(function()
    W = { c = c, bank = bank() }
    H.assertEq(raised(), 1, "control: " .. c.name .. ": R raised one point")
    H.assertEq(ARROW[cell()], 1, "control: " .. c.name .. ": and its arrow shows")
  end))
  -- (the glow's colour is refreshed every fourth frame and pulses)
  add(H.waitUntil(function() return glows() end, 80, c.name .. ": the glow is up (the control)", 1))
  if c.commit then
    -- Fight, at the monster the cursor opens on
    add(H.driveUntil(function() return H.readByte(0x32CC + seat * 2) ~= 0xFF end, 400,
      { H.hold({ "a" }), H.waitFrames(5), H.release(), H.waitFrames(16) }, c.name .. ": the Fight is in the command list"))
    add(H.release())
  end
  add(H.call(function() W.armed = true end))
  add(H.waitUntil(function() return W.over ~= nil end, 6000, c.name .. ": an action lands the loss", 1))
  add(H.waitFrames(40))
  add(H.call(function()
    local st = status()
    H.log(string.format("[lostturn] %s: landed f%d (command list $%02X), over f%d; bank %d -> %d, raised %d, cell $%02X, "
      .. "status $%04X", c.name, W.landed, W.listed, W.over, W.bank, bank(), raised(), cell(), st))
    if c.set then
      H.assertEq(W.took, true, "control: " .. c.name .. ": the loss landed")
      if c.set & 0xA000 == 0 then H.assertEq(st & c.set, c.set, "control: " .. c.name .. ": and stands") end
    end
    if c.gone then H.assertEq(H.readByte(0x3AA0 + seat * 2) & 1, 0, "control: removed: out of the fight") end
    if c.commit and not c.own then
      H.assertEq(W.listed ~= 0xFF and not W.begunThen, true, "control: queued: the Fight was waiting in the command list")
    end
    -- (asleep, muddled, berserk: the lost turn can earn its regen point
    -- within these frames, as any unboosted turn does)
    local lo = W.bank - (c.own and 1 or 0)
    local hi = lo + ((c.set or 0) & 0xB000 ~= 0 and 1 or 0)
    H.assertEq(raised(), 0, "RULE back: " .. c.name .. ": nothing is raised once the turn is lost")
    H.assertEq(bank() >= lo and bank() <= hi, true, string.format("RULE back: %s: the bank is %d (it held %d)%s", c.name,
      bank(), W.bank, c.own and ", the Fight's point charged" or ""))
    W.judged, W.glow, W.arrows, W.n = true, 0, 0, 0
  end))
  add(H.driveUntil(function() return W.n >= 64 end, 300, { H.call(function()
    W.n = W.n + 1
    if glows() then W.glow = W.glow + 1 end
    if ARROW[cell()] then W.arrows = W.arrows + 1 end
  end), H.waitFrames(1) }, c.name .. ": the cell and the outline read on 64 frames"))
  add(H.call(function()
    H.assertEq(W.arrows, 0, "RULE arrow: " .. c.name .. ": no arrow beside the name on any of 64 frames")
    if not c.gone then
      H.assertEq(PIP[cell()] ~= nil, true, string.format("RULE arrow: %s: the cell shows pips ($%02X)", c.name, cell()))
    end
    H.assertEq(W.glow, 0, "RULE glow: " .. c.name .. ": no glow on any of 64 frames")
    judged = judged + 1
    H.screenshot("lostturn_" .. c.name)
  end))
  add(H.waitFrames(2))
  if c.revive then
    -- the others' care raises the subject with a Fenix Down, by the menus
    add(H.lazy(function()
      return H.kitBattle({ { who = H.readByte(0x3ED8 + seat * 2), cmd = 0x00, boost = 0 } },
        { idle = "defend", maxFrames = 12000, giveUp = function() return W.reopened ~= nil end })
    end))
    add(H.call(function()
      local r = W.reopened
      H.assertEq(r ~= nil, true, "control: " .. c.name .. ": the subject was raised and its window opened")
      H.log(string.format("[lostturn] %s: raised, the window open at f%d: raised %d, bank %d", c.name, r.f, r.raised, r.bank))
      H.assertEq(r.raised, 0, "RULE revive: " .. c.name .. ": the next window opens with nothing raised")
      H.assertEq(r.bank, W.bank, "RULE revive: " .. c.name .. ": and the bank it fell with")
    end))
  end
end
add(H.call(function() H.assertEq(judged, #CASES, "every case judged") end))
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, steps)
