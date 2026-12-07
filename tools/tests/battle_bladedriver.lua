-- @suite savestate=wor_tomb_hunt slow
-- battle_bladedriver.lua -- the fight driver's use of CELES's blades (#582;
-- Driver:celesBlade, fightChips' reading of the element on her blade).
--
-- From wor_tomb_hunt, one random battle a case, fought by the real driver with
-- the others Defending (opts.holdFor).  Staged (declared): every body at
-- 20,000 HP and nine shields, its turns stopped, no weapon class of hers in
-- its keys, weak to ice, and that weakness shown or not.
--   RULE blade: once she has measured a hit, with the weakness showing, her
--     Fight becomes the Ice row ($D2), once: the blade holds ice from then on
--     and her next turns are Fights, each taking shields;
--   RULE unseen: the weakness not shown: no blade, as a player who has not
--     found it would play;
--   RULE off: CELES_BLADE_OFF (the labs' control arm): no blade.
local H = dofile("tools/tests/lib/ot6.lua")
local CELES, RUNIC, FIGHT, ICE, ICE_ROW = 0x06, 0x0B, 0x00, 0x02, 0xD2
local ACTIONS = 5
local CASES = { { rule = "blade", shown = ICE }, { rule = "unseen", shown = 0 }, { rule = "off", shown = ICE, off = true } }

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function bodies(fn)
  for m = 0, 5 do
    if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then fn(8 + m * 2) end
  end
end
local W
local function shields()
  local n = 0
  bodies(function(e) n = n + H.readByte(0x3E38 + e) end)
  return n
end
local function reg(r) return emu.getState()["cpu." .. r] & 0xFF end
emu.addMemoryCallback(function()
  if W == nil or reg("x") ~= W.seat * 2 or (H.readByte(0xB1) & 1) == 1 or W.cur then return end
  W.cur = { cmd = H.readByte(0xB5), atk = H.readByte(0xB6), sh = shields() }
end, emu.callbackType.exec, H.sym("Ot6BpBegin"), H.sym("Ot6BpBegin"))
emu.addMemoryCallback(function()
  if W == nil or W.cur == nil or reg("x") ~= W.seat * 2 then return end
  W.cur.sh = W.cur.sh - shields()
  W.acts[#W.acts + 1], W.cur = W.cur, nil
end, emu.callbackType.exec, H.sym("Ot6ActionEnd"), H.sym("Ot6ActionEnd"))
local function stage()
  bodies(function(e)
    if #W.acts == 0 and W.cur == nil then
      H.writeWord(0x3BF4 + e, 20000)
      H.writeByte(0x3E9D + e, 0); H.writeByte(0x3E89 + e, W.case.shown)   -- the codex's reveal: class, element
    end
    H.writeByte(0x3EF8 + e, H.readByte(0x3EF8 + e) | 0x10)            -- Stop
    if W.cur == nil then H.writeByte(0x3E38 + e, 9); H.writeByte(0x3E39 + e, 9) end
    H.writeByte(0x3E9C + e, 0); H.writeByte(0x3BE0 + e, ICE)          -- no weapon class; weak to ice
    H.writeByte(0x3BCC + e, 0); H.writeByte(0x3BCD + e, 0); H.writeByte(0x3BE1 + e, 0)
  end)
end

local steps, got = { H.waitFrames(20) }, {}
for i, c in ipairs(CASES) do
  local F = nil
  steps[#steps + 1] = H.loadState("build/states/wor_tomb_hunt.mss.lua")
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function() W, F = nil, nil end)
  steps[#steps + 1] = H.paceToEncounter("case " .. i, 0, { { 100, 26 }, { 100, 28 } })
  steps[#steps + 1] = H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2)
  steps[#steps + 1] = H.call(function()
    W = { seat = seatOf(CELES), acts = {}, case = c }
    H.assertEq(W.seat ~= nil, true, "CELES is seated (gen_wor_tomb_hunt's party)")
    CELES_BLADE_OFF = c.off
  end)
  steps[#steps + 1] = H.driveUntil(function() return #W.acts >= ACTIONS end, 30000, { H.call(function()
    stage()
    if F == nil then
      F = H.newFightDriver("bladedriver " .. c.rule, { tactical = true, boost = true, items = true, bank = 0,
        healPercent = 55, setzer = false, holdFor = function(id) return id ~= CELES end })
    end
    F.frame()
  end) }, "case " .. i .. ": CELES's actions")
  steps[#steps + 1] = H.call(function()
    F.idle()
    CELES_BLADE_OFF = nil
    local t, blades, at, after = {}, 0, nil, 0
    for k, a in ipairs(W.acts) do
      t[#t + 1] = string.format("$%02X/$%02X -%d", a.cmd, a.atk, a.sh)
      if a.cmd == RUNIC then blades, at = blades + 1, at or k end
      if at ~= nil and k > at and a.cmd == FIGHT and a.sh > 0 then after = after + 1 end
    end
    H.log(string.format("[bladedriver] %s: her actions (command/attack, shields taken) %s; the blade holds $%02X", c.rule,
      table.concat(t, ", "), H.readByte(0xED8F + W.seat * 2)))
    got[i] = { blades = blades, at = at, after = after, row = at and W.acts[at].atk, took = at and W.acts[at].sh }
    W = nil
  end)
end
steps[#steps + 1] = H.call(function()
  local b = got[1]
  H.assertEq(b.blades, 1, "RULE blade: one blade row in her five actions")
  H.assertEq(b.row, ICE_ROW, "RULE blade: the Ice row")
  H.assertEq(b.took > 0, true, "RULE blade: its own swing took a shield")
  H.assertEq(b.at < ACTIONS and b.after == ACTIONS - b.at, true, "RULE blade: every turn after it is a Fight that takes "
    .. "shields")
  H.assertEq(got[2].blades, 0, "RULE unseen: no blade at a weakness not shown")
  H.assertEq(got[3].blades, 0, "RULE off: no blade with CELES_BLADE_OFF")
end)
H.run({ maxFrames = 200000 }, steps)
