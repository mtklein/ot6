-- @suite slow savestate=wob_esper_mtn_hunt
-- battle_allytarget.lua -- a Painter skill or a Bestow on an ally is aimed at
-- that ally: no monster is counted as its target, and none counters it.
--
-- Painter's rows ride Sketch's command and Bestow rides Steal's, commands that
-- aim at an enemy, and ExecAttack picks an action's targets again by the
-- command's rules.  Sketch may not be aimed at the party, so a row on an ally
-- was given a monster drawn at random in the ally's place (found on
-- wt/v057-makeup's first commit): the monster was noted as Sketched and ran
-- its counter script, and a Mimic's copy, which takes the last action's
-- targets, went to the monster.  Ot6AllyTargets (ot6_paint.asm) aims them.
--
-- From wob_esper_mtn_hunt into a random battle staged (declared) as Tritoch's
-- (formation 487), alone, so a re-picked target could only be him.  His counter
-- script answers a Sketch with Cold Dust (ai_script.asm _324: if_cmd SKETCH,
-- RAGE), and Painter's rows are Sketch to it.  Through the real menus:
--   RELM's Makeup, Tint (one ally; three), Varnish, Gesture and Masterpiece;
--   Makeup from TERRA, whose Magic is made Painter, as a GOGO who picked it;
--   TERRA's Mimic (her Morph made Mimic) of RELM's Makeup, of her Tint and of
--   LOCKE's Bestow; LOCKE's Bestow; Makeup and Bestow on an ally who falls as
--   the action begins; Makeup and Bestow on an ally in the Retort stance.
-- Read on each action:
--   RULE counter: no counterattack is made by anyone (CreateRetalAction), and
--     no monster runs its counter script (ExecAIRetal);
--   RULE target: the targets the engine settles on (Ot6PassTargeted, after
--     ChooseTarget) are exactly the allies the skill was for, or no one when
--     the ally fell;
--   RULE reach: those allies, and no one else, hold what the skill gives;
--   RULE monster: Tritoch's own bytes the rows could reach (what is known of
--     him, his last attacker and command) are untouched.
-- Control, last: RELM's Sketch on Tritoch is aimed at him and runs his counter
-- script, vanilla's way.
-- Mutants (configure.py): repick (Ot6AllyTargets returns at once) red at RULE
-- counter on the first Makeup; bestowpick (only Bestow's call dropped) red on
-- Bestow.
local H = dofile("tools/tests/lib/ot6.lua")
local R = H.BATTLE_RELM
local TERRA, LOCKE, STRAGO, RELM = 0x00, 0x01, 0x07, 0x08
local STEAL, MIMIC, BESTOW = 0x05, 0x12, 0x58
local TINT, TINTELEM, GIFT, VARNISH, GESTURED = 0xEEFE, 0xEF06, 0xEF0E, 0xEF0F, 0xEF11
local TRITOCH = 324

-- gives: what the skill leaves on an ally.  to: who is to hold it.
local ACTS = {
  { name = "Makeup", who = RELM, row = R.PORTRAIT, ally = LOCKE, to = { LOCKE }, gives = "gift" },
  { name = "a Mimic of Makeup", who = TERRA, mimic = true, to = { LOCKE }, gives = "gift" },
  { name = "Fire Tint", who = RELM, row = R.TINT, row2 = R.COLOUR, ally = STRAGO, to = { STRAGO }, gives = "tint" },
  { name = "a Mimic of Fire Tint", who = TERRA, mimic = true, to = { STRAGO }, gives = "tint" },
  { name = "Fire Tint on three", who = RELM, row = R.TINT, row2 = R.COLOUR, ally = LOCKE, boost = 2,
    to = { LOCKE, STRAGO, RELM }, gives = "tint" },
  { name = "Varnish", who = RELM, row = R.VARNISH, ally = TERRA, to = { TERRA }, gives = "coat" },
  { name = "Gesture", who = RELM, row = R.GESTURE, ally = LOCKE, to = { LOCKE }, gives = "turn" },
  { name = "Masterpiece", who = RELM, row = R.MASTER, boost = 3, self = true, to = { TERRA, LOCKE, STRAGO },
    gives = "gift" },
  { name = "Makeup from TERRA's hand", who = TERRA, row = R.PORTRAIT, ally = STRAGO, to = { STRAGO }, gives = "gift" },
  { name = "Makeup on an ally in Retort", who = RELM, row = R.PORTRAIT, ally = LOCKE, to = { LOCKE }, gives = "gift",
    retort = true },
  { name = "Bestow", who = LOCKE, cmd = STEAL, row = BESTOW, ally = STRAGO, to = { STRAGO }, gives = "pip" },
  { name = "a Mimic of Bestow", who = TERRA, mimic = true, to = { STRAGO }, gives = "pip" },
  { name = "Bestow on an ally in Retort", who = LOCKE, cmd = STEAL, row = BESTOW, ally = STRAGO, to = { STRAGO },
    gives = "pip", retort = true },
  -- (the fallen stay down: these two last, each on its own ally)
  { name = "Makeup, the ally falls", who = RELM, row = R.PORTRAIT, ally = STRAGO, to = {}, falls = true, gives = "gift" },
  { name = "Bestow, the ally falls", who = LOCKE, cmd = STEAL, row = BESTOW, ally = TERRA, to = {}, falls = true },
  { name = "Sketch", who = RELM, row = R.SKETCH, sketch = true },
}

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function slot()
  for m = 0, 5 do if (H.readByte(0x3AA8 + m * 2) & 1) == 1 then return m end end
end

-- ------------------------------------------------------------ the staging
local form, caster, HOLD, W = nil, RELM, false, nil
local function on(addr, f) emu.addMemoryCallback(f, emu.callbackType.exec, addr, addr) end
on(H.sym("LoadBattleProp"), function() if form then H.writeWord(0x11E0, form); form = nil end end)
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  for s = 0, 3 do
    H.writeWord(0x3C08 + s * 2, 999)
    if H.readByte(0x3ED8 + s * 2) ~= caster then H.writeWord(0x3218 + s * 2, 0x0100) end
  end
  local m = slot()
  if m then H.writeWord(0x3BFC + m * 2, 30000); H.writeWord(0x3220 + m * 2, 0x0100) end
end, emu.eventType.startFrame)

-- --------------------------------------------------------------- the watch
local function x() return emu.getState()["cpu.x"] & 0xFF end
on(H.sym("ExecCmd@battle_code"), function()
  if not W or W.exec or x() ~= W.seat * 2 then return end
  W.exec = H.frame
  if W.a.falls then
    local s = seatOf(W.a.ally)
    H.writeWord(0x3BF4 + s * 2, 0)
    H.writeByte(0x3EE4 + s * 2, H.readByte(0x3EE4 + s * 2) | 0x80)
    H.writeByte(0x3A74, H.readByte(0x3A74) & ~(1 << s))
  end
end)
on(H.sym("Ot6PassTargeted"), function()
  if W and W.exec and not W.target then W.target = { H.readByte(0xB8), H.readByte(0xB9) } end
end)
on(H.sym("CreateRetalAction"), function()
  if W and W.exec then W.retal = W.retal + 1; W.retalBy = W.retalBy or x() end
end)
on(H.sym("ExecAIRetal"), function() if W and W.exec and x() >= 8 then W.script = W.script + 1 end end)
emu.addEventCallback(function()
  if not W or not W.exec then return end
  if H.readByte(0x57BF) ~= 0 then W.busy = true elseif W.busy then W.ended = W.ended or H.frame end
end, emu.eventType.endFrame)

-- what each ally holds of what the skill gives
local function holds(gives)
  local t = {}
  for _, c in ipairs({ TERRA, LOCKE, STRAGO, RELM }) do
    local s = seatOf(c)
    local has
    if gives == "gift" then has = (H.readByte(GIFT) >> s) & 1 == 1
    elseif gives == "coat" then has = (H.readByte(VARNISH) >> s) & 1 == 1
    elseif gives == "turn" then has = (W.gestured >> s) & 1 == 1
    elseif gives == "tint" then has = H.readByte(TINT + s * 2) > 0 and H.readByte(TINTELEM + s * 2) == 0x01
    elseif gives == "pip" then has = c ~= W.a.who and H.readByte(0x3E9C + s * 2) > W.bank[s]
    end
    if has then t[#t + 1] = string.format("%02X", c) end
  end
  return table.concat(t, " ")
end
on(H.sym("CheckRetal"), function() if W and W.exec then W.gestured = W.gestured or H.readByte(GESTURED) end end)
local function monster()
  local e = 8 + slot() * 2
  return string.format("%02X %02X %02X %02X", H.readByte(0x3E9D + e), H.readByte(0x3E9C + e), H.readByte(0x3290 + e),
    H.readByte(0x3D48 + e))
end

local played = 0
local steps = {
  H.waitFrames(20),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    form = 487
    for _, id in ipairs({ R.PORTRAIT, R.MASTER }) do
      local sw = R.SW[id]
      H.writeByte(0x1E80 + (sw >> 3), H.readByte(0x1E80 + (sw >> 3)) | (1 << (sw & 7)))
    end
    H.writeByte(0x1608 + 37 * RELM, 42)                 -- Tint, Varnish, Gesture
    for c = 0, 3 do                                     -- TERRA: Morph is Mimic, Magic is Painter
      local at = 0x1616 + 37 * TERRA + c
      if H.readByte(at) == 0x03 then H.writeByte(at, MIMIC) elseif H.readByte(at) == 0x02 then H.writeByte(at, R.CMD) end
    end
  end),
  H.paceToEncounter("tritoch", 0),
  H.call(function()
    HOLD = true
    H.assertEq(H.readWord(0x57C0 + slot() * 2), TRITOCH, "control: the staged fight is Tritoch's")
    H.assertEq(#H.formationSpecies(), 1, "control: and he is alone")
    for _, c in ipairs({ TERRA, LOCKE, STRAGO, RELM }) do
      H.assertEq(seatOf(c) ~= nil, true, string.format("the fixture seats character $%02X (gen_esper_mtn's party)", c))
    end
  end),
}
for _, a in ipairs(ACTS) do
  local plan = {}
  steps[#steps + 1] = H.call(function()
    caster = a.who
    for m = GIFT, GESTURED do H.writeByte(m, 0) end     -- no one holds a gift, a coat, a Tint or a Gestured turn
    for s = 0, 3 do
      H.writeByte(TINT + s * 2, 0)
      H.writeByte(0x3E9D + s * 2, 0)
      H.writeByte(0x3E9C + s * 2, H.readByte(0x3ED8 + s * 2) == a.who and 3 or 1)
      H.writeByte(0x3E4C + s * 2, H.readByte(0x3E4C + s * 2) & 0xFE)
    end
    if a.retort then
      local s = seatOf(a.ally)
      H.writeByte(0x3E4C + s * 2, H.readByte(0x3E4C + s * 2) | 0x01)
    end
    plan[1] = { who = a.who, cmd = a.mimic and MIMIC or a.cmd or R.CMD, row = a.row, row2 = a.row2, boost = a.boost or 0,
      self = a.self or a.mimic }
    if a.ally then plan[1].allySeat = seatOf(a.ally) end
    if a.sketch then plan[1].slot = slot() end
    W = { a = a, seat = seatOf(a.who), retal = 0, script = 0, before = monster(), bank = {} }
    for s = 0, 3 do W.bank[s] = H.readByte(0x3E9C + s * 2) end
  end)
  local function over() return W.ended ~= nil and H.frame >= W.ended + (a.sketch and 200 or 40) end
  steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 9000,
    planDone = over, giveUp = over })
  steps[#steps + 1] = H.call(function()
    local want, mask = {}, 0
    for _, c in ipairs(a.to or {}) do want[#want + 1] = string.format("%02X", c); mask = mask | 1 << seatOf(c) end
    local got = a.gives and holds(a.gives) or ""
    H.log(string.format("[allytarget] %s: targets allies $%02X monsters $%02X, counterattacks made %d, monster counter "
      .. "scripts run %d, held by {%s}, Tritoch %s -> %s", a.name, W.target[1], W.target[2], W.retal, W.script, got,
      W.before, monster()))
    if a.sketch then
      H.assertEq(W.target[1] == 0 and W.target[2] == 1 << slot(), true, "control: a Sketch on Tritoch is aimed at him")
      H.assertEq(W.script > 0, true, "control: and runs his counter script")
    else
      H.assertEq(W.script, 0, "RULE counter: " .. a.name .. ": Tritoch does not run his counter script")
      H.assertEq(W.retal, 0, string.format("RULE counter: %s: no one counters it (entity %s)", a.name, tostring(W.retalBy)))
      H.assertEq(W.target[2], 0, "RULE target: " .. a.name .. ": no monster is its target")
      H.assertEq(W.target[1], mask, "RULE target: " .. a.name .. ": the allies it is for are")
      if a.gives then H.assertEq(got, table.concat(want, " "), "RULE reach: " .. a.name .. ": who holds what it gives") end
      H.assertEq(monster(), W.before, "RULE monster: " .. a.name .. ": Tritoch's bytes are untouched")
    end
    W, played = nil, played + 1
  end)
end
steps[#steps + 1] = H.call(function() H.assertEq(played, #ACTS, "every action of the list played") end)
H.run({ maxFrames = 120000 }, steps)
