-- @suite savestate=kolts_cave
-- battle_vanish.lua -- the lib reads Vanish and Image off the stage
-- (#190, H.dodges / H.dodgerUp), and a Fight on a Vanished monster lands
-- nothing.
--
-- gen_fc_alcove's Ninja fades out ("Inviz") and every physical action
-- the party owned resolved for 0 while it hit for 220-839 a round; the
-- generator's gate switched TERRA to Fire 2 while a live monster wore
-- Vanish or Image.  That read now lives in the lib -- STATUS1 bit 4
-- ($3EE4) and STATUS2 bit 2 ($3EE5) of each monster in the formation (entity
-- 4 + slot) -- and the generator is its first caller.
--
-- This is a focused mechanism test and stages with sanctioned expedient
-- writes: the status is POKED onto a monster in the formation (the bit is all
-- the engine's status set leaves for these two), because the Ninja's
-- Inviz is on the Floating Continent and no fixture near a save point
-- draws a Vanish on cue.  The battle is a natural Mt. Kolts cave
-- encounter paced into from kolts_cave.
--
-- Asserted:
--   1. H.dodgerUp answers nil on the untouched stage, the slot and
--      "Vanish" under STATUS1 $10, the slot and "Image" under STATUS2
--      $04, "Vanish" when both stand, and nil again once both are off;
--      a dead slot wearing the bit is skipped;
--   2. with Vanish on the one slot the party's next Fight lands on, the
--      driver's damage watch settles that Fight at 0 -- the miss the
--      generator measured, on this ROM, on cue (DODGE_OFF: the driver's own
--      answer to a faded body is part 3's);
--   3. the driver's answer (#270, Driver:dodgePlan): a Fight aimed at a
--      Vanished body re-aims at a standing one that can be hit, a Fight
--      aimed at a body that can be hit is left alone, and DODGE_OFF leaves
--      the plan as made (the control); with every body faded, each actor's
--      Fight becomes its cast where it has one (logged).
--   4. the reveal's guards and the absorbed-weapon answer (Driver:revealLine, Driver:absorbWeaponPlan; see part 4).
-- Negative control: stub H.dodges to nil and 1 goes red.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/kolts_cave.mss.lua"

local MENU, MSTATE, ACTOR = 0x7BCA, 0x7BC2, 0x62CA
local ST1, ST2, MON_HP, MON_PRESENT = 0x3EE4, 0x3EE5, 0x3BFC, 0x3AA8
local ST_CMD = 0x05

local lines = {}
local rawLog = H.log
H.log = function(msg)
  lines[#lines + 1] = tostring(msg)
  return rawLog(msg)
end

local function map() return H.mapId() & 0x1ff end
local function monAlive(s)
  return H.readWord(MON_HP + s * 2) > 0 and (H.readByte(MON_PRESENT + s * 2) & 1) == 1
end
local function setBit(addr, bit, on)
  local v = H.readByte(addr)
  H.writeByte(addr, on and (v | bit) or (v & ~bit))
end

local F = nil
local vanished, pokeLine = nil, nil

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 90000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(20),
  H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000,
    "field control in cave 96"),
  H.call(function() H.assertEq(map(), 96, "kolts_cave on map 96") end),

  -- pace the auto-detected lane until a natural encounter fires
  (function()
    local battN, waited, lane = 0, 0, nil
    local BACK = { left = "right", right = "left", up = "down", down = "up" }
    return H.driveUntil(function()
      waited = waited + 1
      battN = H.battleLoadStarted() and battN + 1 or 0
      if battN >= 1 then H.setPad({}) return true end
      if map() ~= 96 then error("paced off map 96 (now " .. map() .. ")", 0) end
      return waited >= 8000
    end, 8600, {
      H.call(function()
        if not (H.hasControl() and H.tileAligned()) then H.setPad({}) return end
        local x, y = H.fieldX(), H.fieldY()
        if lane == nil then
          for _, d in ipairs({ "right", "left", "up", "down" }) do
            if H.canStep(x, y, d) then lane = { ax = x, ay = y, out = d, back = BACK[d] } break end
          end
        end
        H.setPad({ [(x == lane.ax and y == lane.ay) and lane.out or lane.back] = true })
      end),
      H.waitFrames(1),
    }, "a cave encounter fires")
  end)(),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 900, "battle armed", 5),
  H.waitFrames(120),

  -- 1. the read, on the live stage
  H.call(function()
    local slots = {}
    for s = 0, 5 do if monAlive(s) then slots[#slots + 1] = s end end
    H.assertEq(#slots >= 1, true, "a monster is in the formation")
    local s = slots[1]
    local e = 4 + s
    H.assertEq(H.dodgerUp(), nil, "the untouched stage: nothing dodges")
    setBit(ST1 + e * 2, 0x10, true)
    local got, what = H.dodgerUp()
    H.assertEq(got, s, "STATUS1 $10 on slot " .. s .. ": H.dodgerUp names the slot")
    H.assertEq(what, "Vanish", "...as Vanish")
    setBit(ST2 + e * 2, 0x04, true)
    got, what = H.dodgerUp()
    H.assertEq(what, "Vanish", "both bits: Vanish is named first")
    setBit(ST1 + e * 2, 0x10, false)
    got, what = H.dodgerUp()
    H.assertEq(got, s, "STATUS2 $04 alone: the slot")
    H.assertEq(what, "Image", "...as Image")
    setBit(ST2 + e * 2, 0x04, false)
    H.assertEq(H.dodgerUp(), nil, "both off: nothing dodges again")
    -- a slot with no body on it is skipped even with the bit set: the
    -- status cells are not cleared between battles (gen_fc_alcove's
    -- stage note), so a stale bit on an empty slot must not read as a
    -- dodger
    local empty = nil
    for s2 = 0, 5 do if not monAlive(s2) then empty = s2; break end end
    if empty ~= nil then
      setBit(ST1 + (4 + empty) * 2, 0x10, true)
      H.assertEq(H.dodgerUp(), nil, "a Vanish bit on empty slot " .. empty .. " is not a dodger")
      setBit(ST1 + (4 + empty) * 2, 0x10, false)
    else
      H.log("[test] every slot is occupied; the empty-slot case is not staged here")
    end
    H.log("[test] H.dodgerUp read Vanish and Image off slot " .. s .. " and nothing off the bare stage")
    -- 2. Vanish on every living slot, so whichever the party's Fight
    -- lands on is a miss (the poke is the bit alone: SetStatus for
    -- Vanish/Image writes nothing else the driver reads)
    for _, s3 in ipairs(slots) do setBit(ST1 + (4 + s3) * 2, 0x10, true) end
    vanished, pokeLine = slots, #lines
    -- part 2 measures the engine's miss, so the driver's own answer to a faded body (part 3) is held off
    DODGE_OFF = true
    F = H.newFightDriver("vanish", { tactical = true, boost = true, bank = 2,
                                     items = true, healPercent = 50 })
  end),

  -- the driver fights until a party Fight has been settled by its damage
  -- watch (the "took N off the monsters" line), or the battle ends
  H.driveUntil(function()
    if not H.battleLoadStarted() then return true end
    for i = pokeLine + 1, #lines do
      if lines[i]:find("'s fight took %d+ off the monsters") then return true end
    end
    return false
  end, 12000, {
    H.call(function() F.frame() end),
    H.waitFrames(1),
  }, "a party Fight settles on the Vanished stage"),

  H.call(function()
    H.setPad({})
    local took = nil
    for i = pokeLine + 1, #lines do
      local n = lines[i]:match("'s fight took (%d+) off the monsters")
      if n then took = tonumber(n); break end
    end
    H.assertEq(took ~= nil, true, "a party Fight settled while every slot wore Vanish")
    H.assertEq(took, 0, "...and it took 0 off the monsters: the miss the generator measured")
    for _, s3 in ipairs(vanished) do setBit(ST1 + (4 + s3) * 2, 0x10, false) end
    H.log("[test] a Fight on a Vanished monster took " .. took .. "; Vanish cleared")
  end),

  -- 3. the driver's answer (#270, Driver:dodgePlan): a Fight aimed at a Vanished body is re-aimed at a
  -- standing one that can be hit; with every standing body faded it becomes the actor's cast when the
  -- actor has one, else stays a Fight; DODGE_OFF leaves it as planned.  Read on the live stage, through
  -- the same driver (F.driver), with the bit poked as above.
  H.call(function()
    DODGE_OFF = nil
    local D = F.driver
    local standing = {}
    for s = 0, 5 do if monAlive(s) then standing[#standing + 1] = s end end
    if #standing >= 2 then
      local a, b = standing[1], standing[2]
      setBit(ST1 + (4 + a) * 2, 0x10, true)
      local p = D:dodgePlan(0, { kind = "fight", row = 0, boostLeft = 0, aim = a })
      H.assertEq(p.kind, "fight", "3. one body of two Vanished: still a Fight")
      H.assertEq(p.aim ~= a and monAlive(p.aim) and p.aim ~= nil, true,
        string.format("3. re-aimed off Vanished slot %d (now %s)", a, tostring(p.aim)))
      DODGE_OFF = true
      local q = D:dodgePlan(0, { kind = "fight", row = 0, boostLeft = 0, aim = a })
      H.assertEq(q.aim, a, "3. DODGE_OFF: the plan stands as made (the control)")
      DODGE_OFF = nil
      local un = D:dodgePlan(0, { kind = "fight", row = 0, boostLeft = 0, aim = b })
      H.assertEq(un.aim, b, "3. a Fight aimed at a body that can be hit is left alone")
      setBit(ST1 + (4 + a) * 2, 0x10, false)
    else
      H.log("[test] one monster stands: the re-aim case is not staged here")
    end
    -- every standing body faded: a cast for an actor with a Magic row and a line, else the Fight
    for _, s in ipairs(standing) do setBit(ST1 + (4 + s) * 2, 0x10, true) end
    local castBy = nil
    for actor = 0, 3 do
      -- the cast this actor has: a Magic row ($202E, command $02) and a line magicOnlyLine would play
      local hasMagic = false
      for row = 0, 3 do if H.readByte(0x202E + actor * 12 + row * 3) == 0x02 then hasMagic = true end end
      local line = hasMagic and (D:magicOnlyLine(actor, 0) or D:revealLine(actor, standing[1])) or nil
      local p = D:dodgePlan(actor, { kind = "fight", row = 0, boostLeft = 0, aim = standing[1] })
      H.log(string.format("[test] every body Vanished: actor %d's Fight becomes %s (Magic row %s, a line %s)", actor,
        p.kind, tostring(hasMagic), line and line.kind or "none"))
      H.assertEq(p.kind, line and line.kind or "fight", string.format(
        "3. every body faded: actor %d's Fight becomes its cast (or its reveal, Driver:revealLine) where it has one, "
        .. "else stays a Fight", actor))
      if p.kind ~= "fight" then castBy = actor end
    end
    H.assertEq(castBy ~= nil, true, "3. every body faded: some actor's Fight became a cast (the case is not vacuous)")
    for _, s in ipairs(standing) do setBit(ST1 + (4 + s) * 2, 0x10, false) end
    H.log(string.format("[test] dodgePlan: re-aim checked on %d standing body(ies); a cast for actor %s when every body "
      .. "faded", #standing, tostring(castBy)))
  end),

  -- 4. the reveal's own guards (v043-wob-zones review): with every body Vanished,
  --   a. Driver:revealLine offers a spell to an actor that can cast one of M.REVEAL_SPELLS, and none once a standing
  --      body is under Reflect (STATUS3 $80, $3EF8): the bounce would land on the party every turn (the control and
  --      the negative, on one actor);
  --   b. a classless skill (Bio Blaster: Ot6WeapClassTbl $00, magic that lands on a Vanished body) is left as
  --      planned, and a classed one (AutoCrossbow: a Ranged hit, a steel bolt that misses) is answered as a Fight is;
  --   c. Driver:absorbWeaponPlan: a Fight with a weapon whose element the aimed body absorbs is not a Fight (the
  --      element and the live absorb byte stubbed through M.weaponElement and M.readByte, since no Kolts body
  --      absorbs the party's weapons); the same Fight is left alone with the stubs off (inert where nothing is
  --      absorbed) and with M.ABSORB_WEAPON_GUARD = false (the control arm).
  H.call(function()
    DODGE_OFF = nil
    local D = F.driver
    local standing = {}
    for s = 0, 5 do if monAlive(s) then standing[#standing + 1] = s end end
    for _, s in ipairs(standing) do setBit(ST1 + (4 + s) * 2, 0x10, true) end
    local caster = nil
    for actor = 0, 3 do if caster == nil and D:revealLine(actor, standing[1]) ~= nil then caster = actor end end
    H.assertEq(caster ~= nil, true, "4a. some actor has a reveal spell on the faded stage (the case is not vacuous)")
    for _, s in ipairs(standing) do setBit(0x3EF8 + (4 + s) * 2, 0x80, true) end
    local r = D:revealLine(caster, standing[1])
    H.log(string.format("[test] 4a. actor %d's reveal under Reflect: %s", caster, r and string.format("spell $%02X",
      r.spell) or "none"))
    H.assertEq(r == nil or not H.spellReflectable(r.spell), true,
      "4a. no reflectable reveal while a standing body is under Reflect")
    for _, s in ipairs(standing) do setBit(0x3EF8 + (4 + s) * 2, 0x80, false) end
    H.assertEq(H.weaponClass(0xA4), 0, "4b. precondition: Bio Blaster ($A4) carries no class")
    H.assertEq(H.weaponClass(0xAA) ~= 0, true, "4b. precondition: AutoCrossbow ($AA) carries a class")
    local bio = { kind = "skill", cmd = 0x09, skill = 0xA4, row = 0, boostLeft = 0, aim = standing[1] }
    H.assertEq(D:dodgePlan(caster, bio), bio, "4b. a classless Tool (Bio Blaster) on the faded stage is left alone")
    local xb = D:dodgePlan(caster, { kind = "skill", cmd = 0x09, skill = 0xAA, row = 0, boostLeft = 0,
      aim = standing[1] })
    H.assertEq(xb.kind ~= "skill", true, "4b. a classed Tool (AutoCrossbow) on the faded stage becomes the caster's "
      .. "cast or reveal")
    for _, s in ipairs(standing) do setBit(ST1 + (4 + s) * 2, 0x10, false) end
    local fight = function() return { kind = "fight", row = 0, boostLeft = 0, aim = standing[1] } end
    H.assertEq(D:absorbWeaponPlan(0, fight()).kind, "fight", "4c. nothing absorbed: the Fight is left alone")
    -- (the absorb byte is the slot's live one, $3BCC + 8 + slot*2, #529: stubbed through H.readByte at those
    -- addresses alone, every standing body absorbing, so there is no body to re-aim at)
    local we, rb = H.weaponElement, H.readByte
    H.weaponElement = function() return 0x02 end
    H.readByte = function(a)
      if a >= 0x3BD4 and a <= 0x3BDE and (a - 0x3BD4) % 2 == 0 then return 0xFF end
      return rb(a)
    end
    local a = D:absorbWeaponPlan(0, fight())
    H.ABSORB_WEAPON_GUARD = false
    local c = D:absorbWeaponPlan(0, fight())
    H.ABSORB_WEAPON_GUARD = nil
    H.weaponElement, H.readByte = we, rb
    H.log(string.format("[test] 4c. absorbed: actor 0's Fight becomes %s (%s); guard off: %s", a.kind,
      tostring(a.reason), c.kind))
    H.assertEq(a.kind ~= "fight", true, "4c. a Fight whose weapon the body absorbs is not a Fight")
    H.assertEq(c.kind, "fight", "4c. M.ABSORB_WEAPON_GUARD = false: the Fight stands (the control)")
  end),
})
