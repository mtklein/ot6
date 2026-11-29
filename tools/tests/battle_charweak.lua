-- @suite
-- battle_charweak.lua -- a party member's weakness is still vanilla's x2 (#571).
--
-- #571 (Octopath's numbers, a release to try) took vanilla's elemental-weakness
-- x2 away from monsters (an unbroken monster's weakness is x1.3, a Broken one's
-- x2 flat, Ot6StateDmg) and left it to the party: a member struck on an element
-- he is weak to takes vanilla's x2 (Ot6WeakHit, saturating, #550).  The rule is
-- the library's (H.dmgOwed / H.dmgWatch: DESIGN.md "Damage by state").
--
-- Boots battle_entry (the first battle: TERRA, VICKS and WEDGE in MagiTek
-- armor), walks into it, and stages one precondition, declared
-- (tools/state_write_waivers.txt): the member the beam will strike is made
-- weak to fire ($3BE0 + 2*seat, the byte vanilla's element block reads).  No
-- early fixture puts a fire-weak member where an ally's Fire Beam reaches him.
-- Played: TERRA opens MagiTek, picks Fire Beam (the list's first row), and
-- moves the target cursor onto that member with the d-pad (H.targetCursor);
-- everyone else Defends.
--
-- Asserted, on every hit of the battle (H.dmgWatch: the element block and the
-- state factor against the library's rule, member and monster alike):
--   1. the Fire Beam on the fire-weak member: the element block doubled it
--      (the amount at Ot6HitJoin is twice the amount CalcDmgMod made, or
--      $FFFF), it did not heal, and no state factor touched it after;
--   2. TERRA's later beams at the default target, a Guard with shields that
--      fire is no weakness of: the hit is whole, the amount CalcDmgMod made
--      (no shielded reduction since #571);
--   3. no hit of the battle broke the rule (a Guard struck by a beam, a
--      member struck by a Guard).
-- Mutants: octcharweak (Ot6WeakHit returns at once: nobody's weakness is
-- doubled) is red at 1's rule, "RULE char-weak"; octhalf (the shielded x0.5
-- back) at 2's, "RULE unbroken-whole".
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"

local ST_CMD, ST_DEF, ST_TGT = 0x05, 0x27, 0x38
local MENU_STATE, MENU_OPEN, ACTOR = 0x7BC2, 0x7BCA, 0x62CA
local TERRA = 0x00
local FIRE = 0x01

local terra, victim
local watch
local beamed, beamHit, wholeHit = false, nil, nil
local Tc = H.targetCursor({ mask = 0x7B7D, dirs = { "down", "up", "left", "right" } })
local mf, tapNo, tapAt = 0, -1, 0
local function aim(want)
  mf = mf + 1
  local edge = (mf - 1) % 8 < 4
  if Tc.mask == nil then return {} end
  local btn = Tc.steer(want, mf)
  if btn == "a" then
    if not edge then btn = nil else beamed = true end
  else
    if btn ~= nil and Tc.press ~= tapNo then tapNo, tapAt = Tc.press, mf end
    btn = (tapNo >= 0 and mf - tapAt < 4) and Tc.dir or nil
  end
  return btn and { [btn] = true } or {}
end

-- the menu policy: TERRA's first turn is the beam (A on MagiTek, A on Fire Beam, then the cursor to the victim);
-- her later turns Fire Beam the default target, a Guard; everyone else Defends
local seq, beat = nil, 0
local function policy()
  Tc.observe()
  if H.readByte(MENU_OPEN) == 0 then seq = nil; H.setPad({}); return end
  local st, act = H.readByte(MENU_STATE), H.readByte(ACTOR)
  beat = beat + 1
  if st == ST_TGT and seq == "beam" then H.setPad(aim(victim)); return end
  if beat % 8 >= 4 then H.setPad({}); return end
  if st == ST_CMD then
    if act == terra then
      seq = beamed and "beam2" or "beam"   -- the first at the member, the rest at the default target (a Guard)
      H.setPad({ a = true })
    else
      seq = "defend"
      H.setPad({ right = true })
    end
    return
  end
  if st == ST_DEF then H.setPad({ a = true }); return end
  if seq == "beam" or seq == "beam2" then H.setPad({ a = true }); return end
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
      if c == TERRA then terra = s elseif c ~= 0xFF and victim == nil and H.readWord(0x3BF4 + s * 2) > 0 then
        victim = s
      end
    end
    H.assertEq(terra ~= nil and victim ~= nil, true, "TERRA and another member stand in the first battle")
    -- the declared staging: the victim is weak to fire, and to nothing that absorbs, nulls or halves it
    local y = victim * 2
    H.writeByte(0x3BE0 + y, H.readByte(0x3BE0 + y) | FIRE)
    H.assertEq((H.readByte(0x3BCC + y) | H.readByte(0x3BCD + y) | H.readByte(0x3BE1 + y)) & FIRE, 0,
      "the victim neither absorbs, nulls nor halves fire")
    H.log(string.format("[charweak] TERRA in seat %d beams the member in seat %d ($%02X), staged fire-weak",
      terra, victim, H.readByte(0x3ED8 + y)))
    watch = H.dmgWatch({ tag = "charweak" })
  end),
  H.driveUntil(function()
    for _, h in ipairs(watch.hits) do
      if h.char and h.slot == victim and (h.elem & FIRE) ~= 0 then beamHit = h end
      if not h.char and h.sh > 0 and not h.brk and not h.broke and not h.heal and h.owed == h.din
        and (h.elem & h.weak) == 0 then wholeHit = h end
    end
    return beamHit ~= nil and wholeHit ~= nil
  end, 20000, { H.call(policy), H.waitFrames(1) }, "TERRA's Fire Beam lands on the fire-weak member, and a "
    .. "later one on a shielded Guard off its weaknesses"),
  H.call(function()
    H.setPad({})
    local h = beamHit
    H.log(string.format("[charweak] MEASURED: the Fire Beam on the fire-weak member: base %d, element block %d "
      .. "(x%.3f), out %d", h.base, h.din, h.base > 0 and h.din / h.base or 0, h.dout))
    H.assertEq(h.heal, false, "the beam on the member did not heal")
    H.assertEq(h.din, math.min(h.base * 2, 0xFFFF), string.format("RULE char-weak: a member struck on his "
      .. "weakness takes vanilla's x2 (base %d, after the element block %d)", h.base, h.din))
    H.assertEq(h.dout, h.din, "no state factor touched the hit on a member")
    local g = wholeHit
    H.log(string.format("[charweak] MEASURED: a Fire Beam on a Guard with %d shield(s), off its weaknesses: base %d, "
      .. "out %d (x%.3f)", g.sh, g.base, g.dout, g.base > 0 and g.dout / g.base or 0))
    H.assertEq(g.dout, g.din, "RULE unbroken-whole: a hit on a shielded monster off its weaknesses is whole (no "
      .. "shielded reduction, #571)")
    watch.check("the battle")
    H.log("[charweak] " .. watch.summary())
  end),
  H.waitFrames(60),
  H.call(function() H.log("[charweak] PASS") end),
})
