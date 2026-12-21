-- @suite savestate=kefka_tier
-- battle_anyweapon.lua -- a body every weapon type breaks says "Weak against any weapon", once (v0.63's World of
-- Ruin audit, ot6_weakline.asm).
--
-- Kefka's row (Ot6ShieldTbl) is weak to all six types, and his line shows one cell for them, the any-weapon mark
-- (#566).  His first class hit named that blow's type ("Weak against daggers") and revealed it alone, so a blow of
-- another type named its own ("Weak against straight swords") under the same one cell.  Now the first class hit on
-- such a body says "Weak against any weapon" (attack message $4D) and reveals the six together, and no later blow
-- says a type's line.
--
-- Boots kefka_tier (gen_wor_kefka: the battle as Kefka's formation, 514, begins).  Two seated members with a weapon
-- (a Fight of a weapon type) each make one aimed Fight at Kefka, the others Defend; the party's HP is held
-- (DECLARED, the waiver list) so his tier's openers fell no one.  Every class line set in the attack's message
-- ($3401) from the open is read:
--   RULE any: the first class hit's line is "Weak against any weapon", and all six types read revealed after it;
--   RULE once: no other class line is set by any hit after it.
-- Controls: his row is weak to all six; no type was revealed at the open (the codex holds none of Kefka's); two
-- Fights took a shield.  Mutant anyrow (the six not widened) is red at "RULE any".
local H = dofile("tools/tests/lib/ot6.lua")
local WRITE = { word = function(a, v) H.writeWord(a, v) end }
local KEFKA, CLASSES, ANY = 0x12A, 0x3F, 0x4D
-- the class lines: straight swords, daggers, blunt, ranged, curved, spears (Ot6ClassMsgTbl), and any weapon
local CLASS_MSG = { [0x45] = "straight swords", [0x46] = "daggers", [0x47] = "blunt weapons",
  [0x48] = "ranged weapons", [0x4A] = "curved swords", [0x4B] = "spears", [ANY] = "any weapon" }

local function slotOf(sp)
  for k = 0, 5 do
    if (H.readByte(0x3AA8 + 2 * k) & 1) == 1 and H.readWord(0x57C0 + 2 * k) == sp then return k end
  end
end
local function ent() local k = slotOf(KEFKA); return k and 8 + 2 * k end

local lines, pin, shotAt, shots = {}, false, nil, 0
emu.addMemoryCallback(function(_, v)
  if CLASS_MSG[v] then
    lines[#lines + 1] = { f = H.frame, msg = v, revealed = ent() and H.readByte(0x3E9D + ent()) or -1 }
    H.log(string.format("[anyweapon] f%d the attack's line set: $%02X \"Weak against %s\"", H.frame, v, CLASS_MSG[v]))
    if not shotAt then shotAt = H.frame + 30 end
  end
end, emu.callbackType.write, 0x7E3401, 0x7E3401)
emu.addEventCallback(function()
  -- (a picture every 30 frames for 360 after the first line is set: the banner comes up inside them)
  if shotAt and H.frame >= shotAt then
    shots = shots + 1
    H.screenshot(string.format("anyweapon_line_%02d", shots))
    shotAt = shots < 12 and H.frame + 30 or math.huge
  end
  if not pin then return end
  -- (DECLARED: every standing member's HP held at its maximum)
  for i = 0, 3 do
    local hp, mx = H.readWord(0x3BF4 + 2 * i), H.readWord(0x3C1C + 2 * i)
    if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and hp > 0 and hp < mx then WRITE.word(0x3BF4 + 2 * i, mx) end
  end
end, emu.eventType.endFrame)

local C = {}
H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState("build/states/kefka_tier.mss.lua"),
  H.waitFrames(20),
  H.waitUntil(function() return H.battleActive() and slotOf(KEFKA) ~= nil end, 6000, "Kefka's tier is up", 2),
  H.call(function()
    local e = ent()
    H.assertEq(H.readWord(0x11E0), 0x0202, "kefka_tier is the battle at Kefka's formation ($0202)")
    C.row, C.rev0, C.sh0 = H.readByte(0x3E9C + e), H.readByte(0x3E9D + e), H.readByte(0x3E38 + e)
    H.log(string.format("[anyweapon] Kefka in slot %d: types $%02X, revealed $%02X, shields %d", slotOf(KEFKA),
      C.row, C.rev0, C.sh0))
    H.assertEq(C.row & CLASSES, CLASSES, "control: Kefka's row is weak to all six types")
    H.assertEq(C.rev0 & CLASSES, 0, "control: no type of his is revealed at the open (gen_wor_kefka's play hits "
      .. "him first here)")
    -- two seated members with a weapon: the Fight's type is the hand's
    C.plan = {}
    for i = 0, 3 do
      local id = H.readByte(0x3ED8 + 2 * i)
      if id ~= 0xFF and H.readWord(0x3BF4 + 2 * i) > 0 and #C.plan < 2 then
        C.plan[#C.plan + 1] = { who = id, cmd = 0x00, boost = 0, slot = slotOf(KEFKA) }
      end
    end
    H.assertEq(#C.plan, 2, "two members stand to Fight")
    pin = true
  end),
  H.lazy(function()
    return H.kitBattle(C.plan, { idle = "defend", care = false, maxFrames = 12000, giveUp = function()
      local e = ent()
      return e == nil or H.readByte(0x3E38 + e) <= C.sh0 - 2 or H.readByte(0x3E88 + e) > 0
    end })
  end),
  H.waitFrames(120),
  H.call(function()
    pin = false
    local e = ent()
    H.assertEq(e ~= nil and H.readByte(0x3E38 + e) <= C.sh0 - 2, true, string.format("control: two Fights took "
      .. "two shields (%d -> %s)", C.sh0, e and tostring(H.readByte(0x3E38 + e)) or "gone"))
    local t = {}
    for _, l in ipairs(lines) do t[#t + 1] = string.format("f%d $%02X", l.f, l.msg) end
    H.log(string.format("[anyweapon] class lines: %s; revealed now $%02X", table.concat(t, ", "),
      H.readByte(0x3E9D + e)))
    H.assertEq(#lines >= 1, true, "a class hit set a line")
    H.assertEq(lines[1].msg, ANY, string.format("RULE any: the first class hit says \"Weak against any weapon\" "
      .. "(it said \"Weak against %s\")", CLASS_MSG[lines[1].msg]))
    H.assertEq(H.readByte(0x3E9D + e) & CLASSES, CLASSES, "RULE any: the six types read revealed after it")
    H.assertEq(#lines, 1, "RULE once: no later hit says a type's line")
  end),
  H.logStep("[anyweapon] PASS: one line for the six, once"),
})
