-- @suite savestate=chadarnook_entry savestate=wor_chest
-- battle_nogaugeline.lua -- a body with no gauge says no weakness, and takes no other body's (v0.63's World of Ruin
-- audit and #596, ot6_weakline.asm).
--
-- A body whose Ot6ShieldTbl row has no shields and no types shows no weakness on its line (#573 point 3: the
-- naked Merchant, gen_sfigaro's nogaugeweak).  The goddess half of Chadarnook's painting is one: the body the fight
-- tells you to leave alone, and her first element hit still said "Weak against fire" (wor_relm f5215).  Now such a
-- hit sets no line, and what it reveals is banked as before (out of sight with the line).
--
-- single: boots chadarnook_entry (gen_wor_relm: Chadarnook's battle as it comes up, the goddess on the canvas).  A
-- seated member casts the spell of an element she is weak to (Fire, Ice or Bolt, one the member knows) at her; the
-- others Defend.  Nothing is written.
--   RULE quiet: no "Weak against <element>" line (attack messages $15-$1C) is set from the open to a second after
--     the spell's hit.
-- Controls: she has no shields and no types; she is weak to an element the spell carries; the spell hit her (her
-- HP fell); the element reads revealed after it.  Mutant nogauge (the old line said) is red at "RULE quiet".
--
-- multi (#596): the action's line ($3401) is one byte, and the targets are hit from the last down, so up to v0.64 a
-- body with no gauge wrote "no line" over the line a gauged body beside it had just set.  Boots wor_chest
-- (gen_wor_falcon: below Darill's Tomb's monster chest); A on the chest opens its fight, the Presenter (no gauge,
-- weak to fire) in a lower slot than the Whelk Head (a gauge, weak to fire), and SABIN's Fire Dance (fire, every
-- enemy) is the party's first action; the others Defend.  Nothing is written.
--   RULE banner: the Fire Dance's "Weak against fire" (message $15) is queued to show (battle script command $02,
--     _c262bf), once.
-- Controls: the slots, gauges and weaknesses above; fire not yet revealed on the Whelk Head; the Fire Dance hit
-- both (their HP fell) and fire reads revealed on the head after it.  Mutant nobanner (the no-gauge arm stores
-- "no line" again) is red at "RULE banner".
local H = dofile("tools/tests/lib/ot6.lua")
local GODDESS, PRESENTER, WHELK_HEAD = 0x11E, 0x101, 0x135
local SABIN, CMD_BLITZ, FIRE_DANCE, FIRE = 5, 0x0A, 0x60, 0x01
local M = { queued = {} }                       -- the multi case's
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
-- (the line queued to show: battle script command $02, the message in the high byte)
emu.addMemoryCallback(function()
  if not M.armed then return end
  local a = emu.getState()["cpu.a"] & 0xFFFF
  if a & 0xFF == 0x02 then
    M.queued[#M.queued + 1] = { f = H.frame, msg = a >> 8 }
    H.log(string.format("[nogauge] f%d multi: a line queued to show: $%02X", H.frame, a >> 8))
  end
end, emu.callbackType.exec, H.sym("_c262bf"), H.sym("_c262bf"))
emu.addMemoryCallback(function(_, v)
  if not M.armed then return end
  H.log(string.format("[nogauge] f%d multi: the attack's line set: $%02X", H.frame, v))
end, emu.callbackType.write, 0x7E3401, 0x7E3401)
emu.addEventCallback(function()
  -- (a picture every 30 frames for 360 from the hit: where the banner came up on v0.63)
  if shotAt and H.frame >= shotAt then
    shots = shots + 1
    H.screenshot(string.format(M.pe and "nogauge_multi_%02d" or "nogauge_hit_%02d", shots))
    shotAt = (M.pe and shots < 30 and H.frame + 12) or (not M.pe and shots < 12 and H.frame + 30) or math.huge
  end
end, emu.eventType.endFrame)

local C = {}
H.run({ maxFrames = 60000 }, {
  H.call(H.renderAlways),         -- (the pictures are of the frame they are taken on)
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
  H.logStep("[nogauge] the goddess says no weakness"),

  -- ---- multi: the tomb chest's pair, a fire spell on both (#596) ---------------------------------------------------
  H.call(function() shotAt, shots, M = nil, 0, { queued = {} } end),
  H.loadState("build/states/wor_chest.mss.lua"),
  H.faceAndHoldA("up", function() return H.battleLoadStarted() end, 3000, "the monster chest (120,9): face up, A"),
  H.release(),
  H.waitUntil(function() return H.battleActive() and slotOf(PRESENTER) ~= nil and slotOf(WHELK_HEAD) ~= nil
    and H.readByte(0xEEFC) ~= 0 end, 6000, "the Presenter and the Whelk Head are up", 2),
  H.call(function()
    local ps, hs = slotOf(PRESENTER), slotOf(WHELK_HEAD)
    local pe, he = 8 + 2 * ps, 8 + 2 * hs
    M.pe, M.he = pe, he
    M.php0, M.hhp0, M.hrev0 = H.readWord(0x3BF4 + pe), H.readWord(0x3BF4 + he), H.readByte(0x3E89 + he)
    H.log(string.format("[nogauge] multi: the Presenter in slot %d (shields %d, types $%02X, weak $%02X), the Whelk "
      .. "Head in slot %d (shields %d, types $%02X, weak $%02X, revealed $%02X)", ps, H.readByte(0x3E39 + pe),
      H.readByte(0x3E9C + pe), H.readByte(0x3BE0 + pe), hs, H.readByte(0x3E39 + he), H.readByte(0x3E9C + he),
      H.readByte(0x3BE0 + he), M.hrev0))
    H.assertEq(ps < hs, true, "control: multi: the Presenter's slot is below the Whelk Head's (it is hit after it)")
    H.assertEq(H.readByte(0x3E39 + pe) == 0 and H.readByte(0x3E9C + pe) & 0x3F == 0, true,
      "control: multi: the Presenter has no gauge")
    H.assertEq(H.readByte(0x3E39 + he) > 0, true, "control: multi: the Whelk Head has a gauge")
    H.assertEq(H.readByte(0x3BE0 + pe) & FIRE ~= 0 and H.readByte(0x3BE0 + he) & FIRE ~= 0, true,
      "control: multi: both are weak to fire")
    H.assertEq(M.hrev0 & FIRE, 0, "control: multi: fire is not yet revealed on the Whelk Head")
    for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == SABIN then M.seat = i end end
    H.assertEq(M.seat ~= nil, true, "control: multi: SABIN is seated")
    H.assertEq(H.readByte(0x1D28) & 0x08 ~= 0, true, "control: multi: SABIN knows Fire Dance")
    M.armed = true
  end),
  H.lazy(function()
    return H.kitBattle({ { who = SABIN, cmd = CMD_BLITZ, row = FIRE_DANCE, boost = 0, direct = true } },
      { idle = "defend", care = false, maxFrames = 9000, giveUp = function()
        return H.readWord(0x3BF4 + M.pe) < M.php0 or H.readWord(0x3BF4 + M.he) < M.hhp0
          or not H.battleActive()
      end })
  end),
  H.waitUntilSoft(function() return H.readByte(0x3E89 + M.he) & FIRE ~= 0 end, 1500, "fire revealed on the head", 1),
  H.call(function() shotAt = H.frame end),   -- (a picture every 12 frames for 360 from the numerals)
  H.waitFrames(380),
  H.call(function()
    M.armed = false
    H.assertEq(H.readWord(0x3BF4 + M.pe) < M.php0 and H.readWord(0x3BF4 + M.he) < M.hhp0, true,
      "control: multi: the Fire Dance hit both (their HP fell)")
    H.assertEq(H.readByte(0x3E89 + M.he) & FIRE ~= 0, true, "control: multi: fire reads revealed on the Whelk Head")
    local fire = 0
    for _, q in ipairs(M.queued) do if q.msg == 0x15 then fire = fire + 1 end end
    H.assertEq(fire, 1, string.format("RULE banner: the Fire Dance's \"Weak against fire\" is queued to show once "
      .. "(%d queued)", fire))
  end),
  H.logStep("[nogauge] PASS: the goddess says no weakness, and the Presenter takes no line from the Whelk Head"),
})
