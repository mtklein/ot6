-- @suite savestate=chadarnook_entry
-- battle_nogaugeline.lua -- a body with no gauge says no weakness (v0.63's World of Ruin audit, ot6_weakline.asm).
--
-- A body whose Ot6ShieldTbl row has no shields and no types shows no weakness on its line (#573 point 3: the
-- naked Merchant, gen_sfigaro's nogaugeweak).  The goddess half of Chadarnook's painting is one: the body the fight
-- tells you to leave alone, and her first element hit still said "Weak against fire" (wor_relm f5215).  Now such a
-- hit sets no line ($3401 stays "none"), and what it reveals is banked as before (out of sight with the line).
--
-- Boots chadarnook_entry (gen_wor_relm: Chadarnook's battle as it comes up, the goddess on the canvas).  A seated
-- member casts the spell of an element she is weak to (Fire, Ice or Bolt, one the member knows) at her; the others
-- Defend.  Nothing is written.
--   RULE quiet: no "Weak against <element>" line (attack messages $15-$1C) is set from the open to a second after
--     the spell's hit.
-- Controls: she has no shields and no types; she is weak to an element the spell carries; the spell hit her (her
-- HP fell); the element reads revealed after it.  Mutant nogauge (the old line said) is red at "RULE quiet".
local H = dofile("tools/tests/lib/ot6.lua")
local GODDESS = 0x11E
local SPELLS = { { id = 0x00, bit = 0x01, name = "Fire" }, { id = 0x01, bit = 0x02, name = "Ice" },
  { id = 0x02, bit = 0x04, name = "Bolt" } }
local SPELL_PTR = { [0] = 0x0000, [1] = 0x013C, [2] = 0x0278, [3] = 0x03B4 }
-- the seat's battle spell list: the entry for spell id, its MP cost (nil: not listed, or greyed)
local function spellEntry(seat, id)
  for i = 0, 53 do
    local a = 0x2092 + SPELL_PTR[seat] + i * 4
    if H.readByte(a) == id and (H.readByte(a + 1) & 0x80) == 0 then return i, H.readByte(a + 3) end
  end
  return nil
end
local function slotOf(sp)
  for k = 0, 5 do
    if (H.readByte(0x3AA8 + 2 * k) & 1) == 1 and H.readWord(0x57C0 + 2 * k) == sp then return k end
  end
end
local function ent() local k = slotOf(GODDESS); return k and 8 + 2 * k end

local lines, shotAt, shots = {}, nil, 0
emu.addMemoryCallback(function(_, v)
  if v >= 0x15 and v <= 0x1C then
    lines[#lines + 1] = { f = H.frame, msg = v }
    H.log(string.format("[nogauge] f%d the attack's line set: $%02X (\"Weak against\" an element)", H.frame, v))
  end
end, emu.callbackType.write, 0x7E3401, 0x7E3401)
emu.addEventCallback(function()
  -- (a picture every 30 frames for 360 from the hit: where the banner came up on v0.63)
  if shotAt and H.frame >= shotAt then
    shots = shots + 1
    H.screenshot(string.format("nogauge_hit_%02d", shots))
    shotAt = shots < 12 and H.frame + 30 or math.huge
  end
end, emu.eventType.endFrame)

local C = {}
H.run({ maxFrames = 30000 }, {
  H.loadState("build/states/chadarnook_entry.mss.lua"),
  H.waitUntil(function() return H.battleActive() and slotOf(GODDESS) ~= nil end, 3000, "the goddess is up", 2),
  H.call(function()
    local e = ent()
    C.sh, C.row, C.weak = H.readByte(0x3E39 + e), H.readByte(0x3E9C + e), H.readByte(0x3BE0 + e)
    C.hp0, C.rev0 = H.readWord(0x3BF4 + e), H.readByte(0x3E89 + e)
    H.log(string.format("[nogauge] the goddess in slot %d: shields %d, types $%02X, weak elements $%02X, revealed "
      .. "$%02X, HP %d", slotOf(GODDESS), C.sh, C.row, C.weak, C.rev0, C.hp0))
    H.assertEq(C.sh == 0 and C.row & 0x3F == 0, true, "control: the goddess has no gauge (no shields, no types)")
    for _, sp in ipairs(SPELLS) do
      if C.weak & sp.bit ~= 0 and C.rev0 & sp.bit == 0 and not C.plan then
        for i = 0, 3 do
          local id, mp = H.readByte(0x3ED8 + 2 * i), H.readWord(0x3C08 + 2 * i)
          local at, cost = spellEntry(i, sp.id)
          if not C.plan and id ~= 0xFF and H.readWord(0x3BF4 + 2 * i) > 0 and at and mp >= (cost or 255) then
            C.plan, C.sp, C.who = { { who = id, cmd = 0x02, spell = sp.id, boost = 0, slot = slotOf(GODDESS) } }, sp, id
          end
        end
      end
    end
    H.assertEq(C.plan ~= nil, true, "control: a seated member knows Fire, Ice or Bolt, an element she is weak to "
      .. "and has not shown, with the MP for it")
    H.log(string.format("[nogauge] actor %d casts %s at her", C.who, C.sp.name))
  end),
  H.lazy(function()
    return H.kitBattle(C.plan, { idle = "defend", care = false, maxFrames = 9000, giveUp = function()
      local e = ent()
      return e == nil or H.readWord(0x3BF4 + e) < C.hp0
    end })
  end),
  H.call(function() shotAt = H.frame end),
  -- (the reveal is committed at the action's end, Ot6RevealCommit)
  H.waitUntilSoft(function() local e = ent(); return e == nil or H.readByte(0x3E89 + e) & C.sp.bit ~= 0 end, 1500,
    "the element revealed", 1),
  H.waitFrames(380),
  H.call(function()
    local e = ent()
    H.assertEq(e == nil or H.readWord(0x3BF4 + e) < C.hp0, true, "control: the spell hit her (her HP fell)")
    H.assertEq(e ~= nil and H.readByte(0x3E89 + e) & C.sp.bit ~= 0, true, "control: its element reads revealed (banked "
      .. "as before)")
    H.assertEq(#lines, 0, string.format("RULE quiet: no \"Weak against\" line for a body with no gauge (%s)",
      #lines > 0 and string.format("$%02X at f%d", lines[1].msg, lines[1].f) or "none"))
  end),
  H.logStep("[nogauge] PASS: the goddess says no weakness"),
})
