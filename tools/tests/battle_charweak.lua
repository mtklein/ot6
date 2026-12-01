-- @suite
-- battle_charweak.lua -- a party member's weakness is vanilla's x2, and a shielded monster takes a hit off its
-- weaknesses halved (DESIGN.md "Shielded resistance").
--
-- #571 tried Octopath's numbers (an unbroken monster's weakness x1.3, Broken x2 flat, no shielded x0.5, and
-- vanilla's x2 left to the party alone); the owner kept v0.53's (2026-11-30).  This suite, written for the trial,
-- holds the two rules of v0.53's that the trial's party side shared and took away: a member struck on an element
-- he is weak to takes vanilla's x2 (Ot6WeakDouble through Ot6RuneWeakMul, saturating, #550), and a monster that
-- holds shields takes a hit off its weaknesses x0.5 (Ot6ShieldedDmg).  The rule is the library's (H.dmgOwed /
-- H.dmgWatch).
--
-- Boots battle_entry (the first battle: TERRA, VICKS and WEDGE in MagiTek armor
-- against two Guards) and walks into it.  Played: TERRA Fire Beams the default
-- target, a Guard (two shields; fire is no weakness of a Guard), every turn of
-- hers; VICKS and WEDGE Defend; the Guards attack.  Staged, declared
-- (tools/state_write_waivers.txt): every member is made weak to fire ($3BE0 +
-- 2*seat), and a Guard's blow on a member is made a fire hit ($11A1 = fire as
-- CalcTargetDmg starts on it): no monster early on strikes a member with an
-- element he is weak to (MagiTek beams cannot be aimed at the party), and the
-- element block's x2 is the property, not how the element got there.
--
-- Asserted (H.dmgWatch on every hit of the battle):
--   1. no hit of the battle broke the rule (the first that did names its rule);
--   2. a Guard's fire blow on a fire-weak member: the element block doubled it
--      (the amount at Ot6HitJoin is twice the amount CalcDmgMod made, or $FFFF),
--      it did not heal, and no state factor touched it after ("RULE char-weak");
--   3. TERRA's Fire Beam on a Guard with shields, unbroken, off its weaknesses:
--      the hit is halved, half the amount CalcDmgMod made ("RULE shielded-half").
-- Mutants: weakoff (Ot6RuneWeakMul returns at once: nobody's weakness is doubled) is red at "RULE char-weak";
-- halfoff (Ot6ShieldedMulW $10, the identity: no shielded halving) at "RULE shielded-half".
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"

local ST_CMD, ST_DEF = 0x05, 0x27
local MENU_STATE, MENU_OPEN, ACTOR = 0x7BC2, 0x7BCA, 0x62CA
local TERRA = 0x00
local FIRE = 0x01

local terra
local watch
local charHit, wholeHit = nil, nil

-- the menu policy: TERRA Fire Beams the default target (A on MagiTek, A on Fire Beam, A on the target); everyone
-- else Defends
local seq, beat = nil, 0
local function policy()
  if H.readByte(MENU_OPEN) == 0 then seq = nil; H.setPad({}); return end
  local st, act = H.readByte(MENU_STATE), H.readByte(ACTOR)
  beat = beat + 1
  if beat % 8 >= 4 then H.setPad({}); return end
  if st == ST_CMD then
    seq = act == terra and "beam" or "defend"
    H.setPad(seq == "beam" and { a = true } or { right = true })
    return
  end
  if st == ST_DEF then H.setPad({ a = true }); return end
  if seq == "beam" then H.setPad({ a = true }); return end
  H.setPad({ b = true })
end

H.run({ maxFrames = 30000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.enterEncounter(),
  H.waitFrames(120),
  H.call(function()
    for s = 0, 3 do
      local c = H.readByte(0x3ED8 + s * 2)
      if c == TERRA then terra = s end
      if c ~= 0xFF then
        -- the declared staging: every member weak to fire, and to nothing that absorbs, nulls or halves it
        local y = s * 2
        H.writeByte(0x3BE0 + y, H.readByte(0x3BE0 + y) | FIRE)
        H.assertEq((H.readByte(0x3BCC + y) | H.readByte(0x3BCD + y) | H.readByte(0x3BE1 + y)) & FIRE, 0,
          string.format("the member in seat %d neither absorbs, nulls nor halves fire", s))
      end
    end
    H.assertEq(terra ~= nil, true, "TERRA stands in the first battle")
    -- the declared staging: a Guard's blow on a member carries fire (where CalcTargetDmg starts on it)
    emu.addMemoryCallback(function()
      local st = emu.getState()
      if (st["cpu.x"] & 0xFF) >= 8 and (st["cpu.y"] & 0xFF) < 8 then
        H.writeByte(0x11A1, FIRE)
      end
    end, emu.callbackType.exec, H.sym("CalcTargetDmg"))
    watch = H.dmgWatch({ tag = "charweak" })
  end),
  H.driveUntil(function()
    for _, h in ipairs(watch.hits) do
      if h.char and (h.elem & FIRE) ~= 0 and not h.heal and charHit == nil then charHit = h end
      if not h.char and h.sh > 0 and not h.brk and not h.broke and not h.heal and (h.elem & h.weak) == 0
        and (h.cls & h.bpcls) == 0 and wholeHit == nil then wholeHit = h end
    end
    return charHit ~= nil and wholeHit ~= nil
  end, 20000, { H.call(policy), H.waitFrames(1) }, "a Guard's fire blow on a member, and TERRA's beam on a "
    .. "shielded Guard off its weaknesses"),
  H.call(function()
    H.setPad({})
    watch.check("the battle")
    H.log("[charweak] " .. watch.summary())
    local h = charHit
    H.log(string.format("[charweak] MEASURED: a Guard's fire blow on the fire-weak member in seat %d: base %d, "
      .. "element block %d (x%.3f), out %d", h.slot, h.base, h.din, h.base > 0 and h.din / h.base or 0, h.dout))
    H.assertEq(h.din, math.min(h.base * 2, 0xFFFF), string.format("RULE char-weak: a member struck on his "
      .. "weakness takes vanilla's x2 (base %d, after the element block %d)", h.base, h.din))
    H.assertEq(h.dout, h.din, "RULE char-weak: no state factor touched the hit on a member")
    local g = wholeHit
    H.log(string.format("[charweak] MEASURED: a Fire Beam on a Guard with %d shield(s), off its weaknesses: base %d, "
      .. "out %d (x%.3f)", g.sh, g.base, g.dout, g.base > 0 and g.dout / g.base or 0))
    H.assertEq(g.dout, g.base // 2, "RULE shielded-half: a hit on a shielded monster off its weaknesses is halved "
      .. "(Ot6ShieldedMulW $08)")
  end),
  H.waitFrames(60),
  H.call(function() H.log("[charweak] PASS") end),
})
