-- @suite savestate=gau_joined slow
-- battle_gaufight.lua -- Gau has a free action in both territories.
--
-- Gau carries FIGHT / RAGE / MAGIC / ITEM, and Leap shares the Fight row:
--
--      on the Veldt:     LEAP  / RAGE / MAGIC / ITEM
--      everywhere else:  FIGHT / RAGE / MAGIC / ITEM
--
-- The mechanism: Ot6VeldtRow (battle_main.asm), called from InitCmdList's own
-- row loop; the row it writes is $11, which is in InitCmdIDTbl, so Leap's own
-- vanilla availability test (InitCmd_01) runs on it without extra code.
--
-- Battle A is natural, on the Veldt.  Battle B tests the off-Veldt verdict:
-- gau_joined's entire walkable component is Veldt sectors (WorldBattleGroup
-- reads $ff for all of it), so an off-Veldt battle cannot be reached by
-- geography from this fixture.  Battle B uses a labeled isolation arm
-- instead: an exec callback on InitCmdList clears $11e4 bit 1 at the moment
-- the code under test reads it (asserting the bit was set first, so it
-- cannot pass without testing anything), and the bit is restored as soon as
-- the lists are read.
--
-- Asserted:
--   1a. the save record, unpoked: $00 $10 $02 $01, that is FIGHT / RAGE /
--      MAGIC / ITEM, read from the character record at $1616+$3010[slot].
--   1b. the built list, on the Veldt (battle A, natural).  Row 0 is LEAP,
--      the shared row, asserted as the rule: LEAP when $11e4 bit 1 is set,
--      else FIGHT.  Row 1 RAGE, row 2 MAGIC's own vanilla verdict (removed,
--      no spells), row 3 ITEM.
--   1c. the negative control: SABIN and CYAN keep FIGHT in row 0 and carry
--      LEAP nowhere, so the substitution is gated on CHAR::GAU.
--   1d. the built list, off the Veldt (battle B, the isolation arm).  Row 0
--      is FIGHT, rows 1-3 are unchanged, and the save record is re-read and
--      byte-identical to 1a: the same data with a different verdict, which
--      is what a shared row means.
--   2. Fight executes and carries a real weapon class (battle B, where row
--      0 is Fight): picked through the live $7BC2 menu, with the target
--      steered onto the monster side and the bench deferred with X, so every
--      monster HP drop is Gau's.  One bench member, the foil (the first whose
--      main hand's class is neither 0 nor Blunt: CYAN's katana on gau_joined),
--      first Fights himself, his cursor on his own seat, so the swing filter
--      has another entity's swing to tell from Gau's in every draw; his hit
--      moves no monster's HP or shield.  OT6_ATKCLASS ($57b8) reads Gau's own
--      class and only that for Gau's swings: Gau equips nothing at join, and
--      his body is his weapon -- Blunt $04 (OT6_CLS_FANG, loaded by
--      Ot6WeaponClass for his empty hand; #581, Dagger in v0.51-v0.56) -- so
--      his bare hand is a Blunt probe, through the same per-swing hand lookup
--      as everyone else.
--   3. the shield ledger agrees with the class: the body he hit is measured
--      (whoever lost HP), and its shield counter moves iff its class-
--      weakness byte carries his class, checked both ways.
--   4. rage possession is unaffected (battle A): rage is started from row 1 of
--      the real menu, the window's cursor is steered to entry 0 by d-pad
--      against the live cursor cells with no pokes, the RAGE status is set,
--      at least one autonomous Gau action dispatches, and the X-cycled focus
--      never lands on Gau, so CheckPlayerAction's STATUS34
--      {DANCE, HIDE, RAGE} gate holds.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/gau_joined.mss.lua"

local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_TGT = 0x05, 0x38
local GAU = 0x0B
local CMD_FIGHT, CMD_RAGE, CMD_ITEM, CMD_NONE = 0x00, 0x10, 0x01, 0xFF
local CMD_MAGIC = 0x02
local CMD_LEAP = 0x11
local VELDT = 0x11E4                  -- bit 1 = the flag InitCmd_01 reads
local ATKCLASS = 0x57B8               -- OT6_ATKCLASS (ot6_memory.inc:85)
local OT6_FANG = 0x04                -- OT6_CLS_FANG = OT6_BLUNT (ot6_class.asm, #581): GAU's bare hand
local OTHER_CLASSES = { 0x01, 0x02, 0x08, 0x10, 0x20 }   -- sword, dagger, ranged, katana, spear
local function onlyFang(seen)         -- his body's class was loaded, and no other class was
  if not seen[OT6_FANG] then return false end
  for _, c in ipairs(OTHER_CLASSES) do if seen[c] then return false end end
  return true
end
local ST_RAGE = 0x1E                  -- the rage window's battle menu state

local function CMDROW(slot, row) return 0x202E + slot * 12 + row * 3 end
local function MHP(m)   return 0x3BFC + m * 2 end
local function ST4(e)   return 0x3EF9 + e end
local function SHIELD(e) return 0x3E38 + e end   -- OT6_SHIELD_CUR
local function CLSWEAK(e) return 0x3E9C + e end  -- authored class weakness
local function CURMP(s) return 0x3C08 + s * 2 end

local gauSlot, msPresent = nil, {}
local classWrites, cmd10Hits, gauDispatches, gauMenus = {}, 0, 0, 0
-- the swinging entity (+1 for a left hand) Ot6WeaponClass was entered with, and Gau's own swings' class writes:
-- a bench member's turn can come before the X defers it (#524's replay: CYAN's blade (class $01 on the four-class ROM) landed first on
-- the regenerated gau_joined's key be04-g0035, and the arm read his damage as Gau's), so the class arm reads the
-- writes Gau's own swings made
local swingEntity, gauClassWrites = nil, {}
-- the foil (header, arm 2): the bench member whose own Fight, on himself, gives the swing filter's mutant something to read
local foil, foilQueued, foilPending, foilSide = nil, false, false, false
local foilTaps = 0    -- the foil's target cursor: taps toward the party's side so far, this way
-- every swing's class write with the entity that swung, and which entities are Gau's (a function of its own so
-- the mutant below can switch it).  The HP and shield baseline is taken at Gau's own first class write, so the
-- damage the arm reads is what came after his swing began (#524 review: an HP drop from any body passed it)
local swings, gauBase = {}, nil
local function isGauSwing(entity) return (entity >> 1) == gauSlot end
local rideN = 0                       -- trance-ride iterations
local RIDE_TURNS = 3                  -- the possessed turns the ride needs
local saveRecA = nil                  -- battle A's read of the save record
local veldtCleared = 0                -- battle B: times the instrument fired

-- Gau's four command bytes as the save holds them (InitCmdList's own two
-- lines: `ldy $3010,x` then `lda $1616,y`).
local function saveRecord(slot)
  local ptr = H.readWord(0x3010 + slot * 2)
  local r = {}
  for i = 0, 3 do r[i] = H.readByte(0x1616 + ptr + i) end
  return r
end

local function rowsOf(slot)
  local r = {}
  for i = 0, 3 do r[i] = H.readByte(CMDROW(slot, i)) end
  return r
end

local function tap(btn, gap)
  return H.repeatN(1, {
    H.pressButtons({ btn }, 4),
    H.waitFrames(gap or 16),
  })
end

-- alternate left/right at tile boundaries until the world's own encounter
-- roll wins.
local function walkIntoEncounter(what)
  local flip = false
  return {
    H.waitUntil(function()
      return H.worldMode() and H.worldHasControl() and H.worldAligned()
    end, 6000, what .. ": world control on the Veldt"),
    H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
      H.call(function()
        if H.battleLoadStarted() then H.setPad({}) return end
        if not H.worldHasControl() then H.setPad({}) return end
        if not H.worldAligned() then return end
        flip = not flip
        H.setPad({ [flip and "left" or "right"] = true })
      end),
    }, what .. ": a Veldt encounter fires"),
    H.call(function() H.setPad({}) end),
    H.waitUntil(function() return H.battleActive() end, 1200,
      what .. ": battle armed", 5),
    -- 90 frames is after InitChars and InitCmdList and before the first
    -- command window opens.
    H.waitFrames(90),
  }
end

-- resolve an unwanted battle: flee (L+R), falling back to winning it through
-- the real menus if flight stalls (an unrunnable set-piece formation).
local function resolveBattle(tag)
  -- The single-run Veldt pool carries every formation the playthrough
  -- has seen, armor draws included, so the fallback fights with the full
  -- kit (items, heals, revives, tactical skills) -- an unarmed tap-fighter
  -- wiped here against an M-TekArmor draw.  $b1 bit 1 is the engine's own
  -- can't-run verdict; 60 held frames of it hands the fight to the driver
  -- instead of donating free rounds until a 1200-frame cap.
  local n, refusedN, F = 0, 0, nil
  return H.repeatN(1, {
    H.driveUntil(function() return not H.battleLoadStarted() end, 30000, {
      H.call(function()
        n = n + 1
        refusedN = ((H.readByte(0x00B1) & 0x02) ~= 0) and refusedN + 1 or 0
        if F == nil and n < 1200 and refusedN < 60 then
          H.setPad({ l = true, r = true })
        else
          if not F then
            -- one healer (CYAN), or every actor heals and the fight
            -- heal-locks; SABIN fights tactically, GAU's Veldt rows are
            -- outside the driver's repertoire and X-defer
            F = H.newFightDriver(tag .. "-win",
              { items = true, tactical = true, healer = 2 })
            H.log(tag .. ": flee refused/stalled -- winning it through "
              .. "the menus instead (full kit)")
          end
          F.frame()
        end
      end),
    }, tag .. ": unwanted battle resolved"),
    H.call(function() H.setPad({}) end),
    H.waitFrames(30),
  })
end

-- find Gau, enumerate the bodies.  Shared by both battles.  Reads only.
local function surveyBattle()
  gauSlot, msPresent = nil, {}
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == GAU then gauSlot = s end
  end
  assert(gauSlot, "GAU is in the battle party (the s2/sabin chain seats him)")
  for m = 0, 5 do
    if H.readByte(0x3AA8 + m * 2) % 2 == 1 then msPresent[#msPresent + 1] = m end
  end
  assert(#msPresent > 0, "the encounter has monsters")
end

local function monsterHpTotal()
  local t = 0
  for _, m in ipairs(msPresent) do t = t + H.readWord(MHP(m)) end
  return t
end

-- X-defer any non-Gau menu (vanilla's turn-cycling key); nothing else.
local function deferBench()
  if H.readByte(MENU) ~= 0 and (H.readByte(ACTOR) & 3) ~= gauSlot then
    if H.readByte(MSTATE) == ST_CMD then H.setPad({ x = true })
    else H.setPad({ b = true }) end
    return true
  end
  return false
end

-- The ride's bench, which cares rather than idles (#465 follow-up): at each
-- bench window, a Potion (else a Tonic) on the most hurt member under 60% of
-- max HP, Gau included, else a Defend.  An idle bench let the monsters take
-- the party: on the regenerated gau_joined's five-body group $0045 the ride
-- ended "still possessed ... got false" with party HP 0,0,0,0 (shift 0;
-- build/attempts/wt/v036-boost/gaufight/).  The menu gate is still tested
-- the same way: any window the four-row menu opened for a possessed Gau
-- would be counted (gauMenus), whatever the bench does with its own.
local POTION, TONIC = 0xE9, 0xE8
local function bagIdx(id)
  for i = 0, 251 do
    if H.readByte(0x2686 + i * 5) == id and H.readByte(0x2686 + i * 5 + 3) > 0 then return i end
  end
end
local benchPlan = {}
local function careBench()
  if H.readByte(MENU) == 0 or (H.readByte(ACTOR) & 3) == gauSlot then return false end
  local a, st = H.readByte(ACTOR) & 3, H.readByte(MSTATE)
  local p = benchPlan[a]
  if st == ST_CMD then
    local worst, wpct
    for slot = 0, 3 do
      local hp, mx = H.readWord(0x3BF4 + slot * 2), H.readWord(0x3C1C + slot * 2)
      if mx > 0 and mx < 0xFFFF and hp > 0 and hp * 100 < mx * 60 then
        local pct = hp * 100 // mx
        if wpct == nil or pct < wpct then worst, wpct = slot, pct end
      end
    end
    local item = (bagIdx(POTION) and POTION) or (bagIdx(TONIC) and TONIC)
    local row
    for r = 0, 3 do if H.readByte(CMDROW(a, r)) == CMD_ITEM then row = r end end
    if worst and item and row then
      p = { item = item, target = worst }
      if not (benchPlan[a] and benchPlan[a].target == worst) then
        H.log(string.format("[ride] f%d bench slot %d: item $%02X on slot %d at %d%%", H.frame, a, item, worst, wpct))
      end
    else
      p = { defend = true }
    end
    benchPlan[a] = p
    if p.defend then H.setPad({ right = true }) return true end
    local cur = H.readByte(0x890F + a) & 3
    H.setPad(cur == row and { a = true } or (cur < row and { down = true } or { up = true }))
    return true
  end
  if st == 0x27 then H.setPad({ a = true }) return true end          -- the Def. window
  if st == 0x0A then                                                    -- the Item list
    local want = p and p.item and bagIdx(p.item)
    if not want then H.setPad({ b = true }) return true end
    local cur = H.readByte(0x8947 + a) + H.readByte(0x894F + a)
    H.setPad(cur == want and { a = true } or (cur < want and { down = true } or { up = true }))
    return true
  end
  if st == ST_TGT then
    if not (p and p.target) then H.setPad({ b = true }) return true end
    local lit = H.readByte(0x7B7D)
    if lit == (1 << p.target) then H.setPad({ a = true })
    elseif lit == 0 then H.setPad({ right = true })                    -- back to the party side
    else H.setPad({ down = true }) end
    return true
  end
  H.setPad({ b = true })
  return true
end

-- wait for Gau's own menu, X-cycling the bench out of the way.
local function menuForGau(what)
  local ph = 0
  return H.driveUntil(function()
    return H.readByte(MENU) ~= 0 and (H.readByte(ACTOR) & 3) == gauSlot
  end, 20000, {
    H.call(function()
      ph = ph + 1
      if ph % 8 < 4 then
        if not deferBench() then H.setPad({}) end
      else
        H.setPad({})
      end
    end),
    H.waitFrames(2),
  }, what)
end

local hpPre, shieldPre = {}, {}

local steps = {}
local function add(list) for _, s in ipairs(list) do steps[#steps + 1] = s end end

add({
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(H.worldX(), 214, "fixture parked at world x=214")
    H.assertEq(H.worldY(), 149, "fixture parked at world y=149")
  end),
})

-- ============================================================== battle A ==
-- Entirely natural, on the Veldt.  The draw is chosen for the trance: the
-- ride needs the fight alive for at least 3 possessed turns, so a draw under
-- 500 total monster HP is resolved and re-walked.  Nothing is poked in any
-- draw; the selection is done by playing.
--
-- The draw budget comes from the Veldt's own list.  GetVeldtBattle
-- (field/battle.asm) keeps the fought formations as a bit list at $1ddd,
-- moves its pointer $1fa5 one nonzero byte (a group of eight formations)
-- per encounter, and picks inside the group with UpdateBattleGrpRng, a
-- counter at $1fa2/$1fa3.  All three live in the save data, so from a given
-- fixture the draws are fixed and the boot seed does not change them (an
-- 8-seed sweep drew the same formations every time).  One pass over the
-- list's nonzero bytes visits every group once, and two passes bound the
-- search.  A fixed count of six depended on where the fixture's counters
-- happened to sit: #145's regeneration of gau_joined moved them, and the
-- first six draws are now 54, 184, 142, 410, 420 and 107 HP.  The seventh
-- reaches group 6, whose only formation is CrassHopper x3 (729 HP).
local VELDT_LIST, MAX_DRAWS = 0x1DDD, 128   -- two passes over all 64 bytes
-- Lever, for evidence only (the suite runs 0; a lab sets the global
-- GAUFIGHT_SKIP ahead of the file): resolve that many suitable draws first,
-- so the trance is ridden against a later formation (TESTING.md: vary the
-- encounters, not seeds)
local SKIP = type(GAUFIGHT_SKIP) == "number" and GAUFIGHT_SKIP or 0
local skipped = 0
-- Battle A's attempts (draw, checks, ride): a draw whose fight fells Gau
-- before the ride's possessed turns cannot answer and is resolved, and the
-- next attempt draws again (the lone failure: gau_joined of the 5642a784
-- chain at GAUFIGHT_SKIP 5, shift 4, group $0045's five bodies, "still
-- possessed after riding the trance: got false" with Gau at 0 HP,
-- build/attempts/wt/v036-boost/round4/e/).
local A_TRIES = 3
local rideWatched = false
local function battleA(attempt)
  local seq = {}
  local function addA(t) for _, st in ipairs(t) do seq[#seq + 1] = st end end
  addA({ H.call(function()
    H.vars.suitable = false
    local groups = 0
    for i = 0, 63 do
      if H.readByte(VELDT_LIST + i) ~= 0 then groups = groups + 1 end
    end
    H.vars.drawCap = math.min(2 * groups + SKIP, MAX_DRAWS)
    H.log(string.format("battle A: the Veldt list holds %d formation groups; "
      .. "draw budget %d (two passes)", groups, H.vars.drawCap))
  end) })
  for n = 1, MAX_DRAWS do
    local w = {}
    for _, s in ipairs(walkIntoEncounter("battle A draw " .. n)) do w[#w + 1] = s end
    w[#w + 1] = H.call(function()
      surveyBattle()
      local total = monsterHpTotal()
      H.vars.suitable = (#msPresent >= 2 and total >= 500)
      if H.vars.suitable and skipped < SKIP then skipped, H.vars.suitable = skipped + 1, false end
      H.log(string.format("battle A draw %d: %d bodies, %d total HP -> %s",
        n, #msPresent, total, H.vars.suitable and "FIGHT" or "resolve"))
    end)
    w[#w + 1] = H.cond(function() return not H.vars.suitable end,
      { resolveBattle("battle A draw " .. n),
        -- recover OUTSIDE combat before the next draw, gen_sabin_gau's own
        -- between-battles doctrine: top off and Fenix Down through the world
        -- menu so the next fight starts whole instead of bleeding turns into
        -- the bag mid-battle
        H.cond(function() return H.worldMode() end, {
          H.fieldCare({ tag = "between draws " .. n, threshold = 0.9,
                        maxFrames = 12000 }),
        }, {}) }, {})
    if n == 1 then addA(w)
    else
      addA({ H.cond(function()
        return not H.vars.suitable and n <= H.vars.drawCap
      end, w, {}) })
    end
  end
  addA({
    H.call(function()
      H.assertEq(H.vars.suitable, true,
        "the Veldt dealt a trance-sized formation within two passes of its list")
    end),
  })

  -- -------- 1a/1b/1c. the save record, the Veldt list, and the Gau gate -----
  addA({
    H.call(function()
      local onVeldt = (H.readByte(VELDT) & 0x02) ~= 0
      local rows = rowsOf(gauSlot)
      saveRecA = saveRecord(gauSlot)
      H.log(string.format("[battle A / gau slot %d] save record = %02X %02X %02X "
        .. "%02X", gauSlot, saveRecA[0], saveRecA[1], saveRecA[2], saveRecA[3]))
      H.log(string.format("[battle A / gau slot %d] rows = %02X %02X %02X %02X  "
        .. "MP=%d  $11e4=%02X (veldt=%s)", gauSlot, rows[0], rows[1], rows[2],
        rows[3], H.readWord(CURMP(gauSlot)), H.readByte(VELDT), tostring(onVeldt)))

      -- 1a. the per-save data itself, unpoked
      H.assertEq(saveRecA[0], CMD_FIGHT,
        "save record slot 0 is FIGHT -- the free action Gau never had (#47), "
        .. "copied into the character record by his own join event; pre-#47 this "
        .. "byte was $10 RAGE and the record held no $00 anywhere")
      H.assertEq(saveRecA[1], CMD_RAGE, "save record slot 1 is RAGE")
      H.assertEq(saveRecA[2], CMD_MAGIC,
        "save record slot 2 is MAGIC -- and it STAYS magic in the record; the "
        .. "sharing is a runtime verdict on the FIGHT row, not a rewrite of the "
        .. "save")
      H.assertEq(saveRecA[3], CMD_ITEM, "save record slot 3 is ITEM")

      -- 1b. the built list, on the Veldt.  The rule, not a constant.
      H.assertEq(onVeldt, true,
        "positive control: the fixture really is standing on a Veldt sector, so "
        .. "the substitution below is exercised rather than merely not-fired "
        .. "($11e4 |= $02, field/battle.asm:141)")
      H.assertEq(rows[0], onVeldt and CMD_LEAP or CMD_FIGHT, string.format(
        "row 0 is the SHARED row and follows the rule, not a constant: the Veldt "
        .. "flag $11e4 reads $%02X, so this row belongs to %s",
        H.readByte(VELDT), onVeldt and "LEAP" or "FIGHT"))
      H.assertEq(rows[1], CMD_RAGE, "row 1 is RAGE -- the kit verb keeps a row")
      H.assertEq(rows[2], CMD_NONE,
        "row 2 is MAGIC's own untouched vanilla verdict -- removed ($ff), "
        .. "because this Gau knows no spells and InitCmd_03 is back to exact "
        .. "vanilla")
      H.assertEq(rows[3], CMD_ITEM, "row 3 is ITEM -- the free floor is intact")

      -- 1c. the negative control: the substitution is gated on CHAR::GAU.
      for s = 0, 3 do
        local id = H.readByte(0x3ED8 + s * 2)
        if id ~= 0xFF and s ~= gauSlot then
          local other = rowsOf(s)
          H.log(string.format("[slot %d] actor $%02X rows = %02X %02X %02X %02X",
            s, id, other[0], other[1], other[2], other[3]))
          H.assertEq(other[0], CMD_FIGHT, string.format(
            "actor $%02X still leads with FIGHT -- his row 0 was NOT substituted "
            .. "even though we are standing on the Veldt", id))
          local anyLeap = false
          for i = 0, 3 do if other[i] == CMD_LEAP then anyLeap = true end end
          H.assertEq(anyLeap, false, string.format(
            "actor $%02X got Gau's Veldt Leap on NO row", id))
        end
      end
    end),
  })

  -- ----------------------------------- 4. rage possession is unaffected --
  addA({
    H.waitFrames(60),
    menuForGau("gau_menu_for_rage"),
    H.waitFrames(30),
    H.call(function()
      H.assertEq(H.readWord(CURMP(gauSlot)) >= 8, true, string.format(
        "positive control: Gau's own save MP can afford the flat-8 trance "
        .. "(got %d)", H.readWord(CURMP(gauSlot))))
      H.assertEq(H.readByte(0x3A9A) > 0, true,
        "positive control: the fixture's Gau has learned at least one rage")
      if not rideWatched then            -- once, whatever the attempt
        rideWatched = true
        emu.addMemoryCallback(function() cmd10Hits = cmd10Hits + 1 end,
          emu.callbackType.exec, H.sym("Cmd_10"), H.sym("Cmd_10"))
        emu.addMemoryCallback(function()
          local x = emu.getState()["cpu.x"] & 0xFF
          if x == gauSlot * 2 and (H.readByte(ST4(gauSlot * 2)) & 0x01) ~= 0 then
            gauDispatches = gauDispatches + 1
          end
        end, emu.callbackType.exec, H.sym("ExecCmd@battle_code"),
          H.sym("ExecCmd@battle_code"))
      end
    end),
    tap("down", 24),                  -- row 0 (the shared row) -> row 1 Rage
    H.driveUntil(function() return H.readByte(MSTATE) == ST_RAGE end, 1500, {
      H.call(function() H.setPad({ a = true }) end),
      H.waitFrames(2),
      H.call(function() H.setPad({}) end),
      H.waitFrames(14),
    }, "the rage window opens from row 1"),
    -- Steer the rage window's cursor to entry 0 with the d-pad against the
    -- live cursor cells (scroll $892b, col $892f, row $8933, indexed by the
    -- actor slot; _c18438).
    H.driveUntil(function()
      return H.readByte(MSTATE) == ST_RAGE
         and H.readByte(0x892B + gauSlot) + H.readByte(0x8933 + gauSlot) == 0
         and H.readByte(0x892F + gauSlot) == 0
    end, 1500, {
      H.call(function()
        if H.readByte(MSTATE) ~= ST_RAGE then H.setPad({}); return end
        if H.readByte(0x892F + gauSlot) > 0 then H.setPad({ left = true })
        elseif H.readByte(0x892B + gauSlot) + H.readByte(0x8933 + gauSlot) > 0
          then H.setPad({ up = true })
        else H.setPad({}) end
      end),
      H.waitFrames(2),
      H.call(function() H.setPad({}) end),
      H.waitFrames(8),
    }, "rage cursor steered to entry 0 (d-pad, no pokes)"),
    H.call(function() cmd10Hits, gauMenus = 0, 0 end),
    H.driveUntil(function()
      return (H.readByte(ST4(gauSlot * 2)) & 0x01) ~= 0
    end, 4000, {
      H.call(function()
        -- press A on any window Gau still has open: the rage list ($1e) hands
        -- off to a follow-up state ($38) that also waits on a confirm.
        H.setPad((H.readByte(MENU) ~= 0 and (H.readByte(ACTOR) & 3) == gauSlot)
                 and { a = true } or {})
      end),
      H.waitFrames(3),
      H.call(function() H.setPad({}) end),
      H.waitFrames(16),
    }, "the RAGE status is set (Cmd_10 ran)"),
    H.call(function() gauMenus, gauDispatches, rideN = 0, 0, 0 end),
                                        -- count openings/actions from the trance on
    -- ride the trance: the bench cares or Defends (careBench), and if the
    -- four-row menu ever offered a possessed Gau a window, the counter below
    -- would catch it.  The ride lasts
    -- RIDE_TURNS of Gau's own possessed turns (each one a turn the gate had
    -- to refuse a menu on), capped at 700 iterations, about 6300 frames.
    -- It does not sit out the whole cap: every frame past the turns it needs
    -- is the monsters' damage, and the #214 gau_joined drew a pair that wiped
    -- the then-idle party 4450 frames in (f15743).
    H.driveUntil(function()
      return gauDispatches >= RIDE_TURNS or rideN >= 700
    end, 8000, {
      H.call(function()
        rideN = rideN + 1
        if H.readByte(MENU) ~= 0 and (H.readByte(ACTOR) & 3) == gauSlot then
          gauMenus = gauMenus + 1
        end
        if not careBench() then H.setPad({}) end
      end),
      H.waitFrames(3),
      H.call(function() H.setPad({}) end),
      H.waitFrames(6),
    }, "the trance ridden for " .. RIDE_TURNS .. " possessed Gau turns"),
    H.call(function()
      H.log(string.format("[trance] cmd10=%d gau dispatches=%d menu openings=%d "
        .. "raging=%s monstersLeft=%d ride=%d iterations partyhp=%d,%d,%d,%d",
        cmd10Hits, gauDispatches, gauMenus,
        tostring((H.readByte(ST4(gauSlot * 2)) & 0x01) ~= 0),
        H.monstersPresent(), rideN, H.readWord(0x3BF4), H.readWord(0x3BF6),
        H.readWord(0x3BF8), H.readWord(0x3BFA)))
      H.assertEq(gauMenus, 0,
        "the four-row menu did not give a possessed Gau a menu, over the "
        .. "possessed turns this ride saw")
      -- the precondition the draw could not promise: the fight keeps Gau
      -- standing for RIDE_TURNS possessed turns.  A draw that fells him first
      -- ends the possession by the fight, not by the code under test: it is
      -- resolved, and the next suitable draw taken (at most A_TRIES).
      local gauHp = H.readWord(0x3BF4 + gauSlot * 2)
      local gauSt = H.readByte(0x3EE4 + gauSlot * 2)
      if gauDispatches < RIDE_TURNS and (gauHp == 0 or (gauSt & 0xC2) ~= 0) then
        H.log(string.format("[trance] attempt %d: the fight felled Gau (HP %d, STATUS1 $%02X) after %d "
          .. "of %d possessed turns: this draw cannot answer; resolving it and drawing again",
          attempt, gauHp, gauSt, gauDispatches, RIDE_TURNS))
        return
      end
      H.assertEq((H.readByte(ST4(gauSlot * 2)) & 0x01) ~= 0, true,
        "still possessed after riding the trance")
      H.assertEq(gauDispatches >= 1, true, string.format(
        "the trance really dispatched a Gau action on its own "
        .. "(ExecCmd saw %d) -- Cmd_10 is only the possession setup and "
        .. "therefore is not a per-turn counter", gauDispatches))
      H.assertEq(gauMenus, 0,
        "the four-row menu did not give a possessed Gau a menu: "
        .. "CheckPlayerAction's STATUS34 {DANCE,HIDE,RAGE} gate still refuses to "
        .. "open one, so his command list -- the shared row included -- is "
        .. "IRRELEVANT mid-trance, which is what 'unaffected' has to mean")
      H.screenshot("gau_veldt_row")
      H.vars.rideAnswered = true
    end),
    H.cond(function() return not H.vars.rideAnswered end, {
      resolveBattle("battle A attempt " .. attempt .. " after Gau fell"),
      H.cond(function() return H.worldMode() end, {
        H.fieldCare({ tag = "after attempt " .. attempt, threshold = 0.9, maxFrames = 12000 }),
      }, {}),
    }, {}),
  })
  return seq
end
add({ H.call(function() H.vars.rideAnswered = false end) })
for attempt = 1, A_TRIES do
  add({ H.cond(function() return not H.vars.rideAnswered end, battleA(attempt), {}) })
end
add({ H.call(function()
  H.assertEq(H.vars.rideAnswered, true, string.format("battle A: a draw kept Gau standing for the "
    .. "ride's %d possessed turns within %d attempts", RIDE_TURNS, A_TRIES))
end) })

-- ============================================================== battle B ==
-- The labeled isolation arm; see the header.  Fresh load, with one bit
-- instrumented at the moment the code under test reads it.
add({
  H.loadState(STATE),
  H.waitFrames(20),
  H.call(function()
    veldtCleared = 0
    emu.addMemoryCallback(function()
      local v = H.readByte(VELDT)
      if (v & 0x02) ~= 0 then
        H.writeByte(VELDT, v & 0xFD)          -- THE arm's write (header)
        veldtCleared = veldtCleared + 1
      end
    end, emu.callbackType.exec, H.sym("InitCmdList"), H.sym("InitCmdList"))
    H.log("[isolation arm] battle B armed: $11e4 bit 1 cleared at "
      .. "InitCmdList's entry")
  end),
})
add(walkIntoEncounter("battle B"))

-- --------------------- 1d. the built list, off the Veldt ------------------
add({
  H.call(function()
    surveyBattle()

    local rows = rowsOf(gauSlot)
    local rec = saveRecord(gauSlot)
    H.log(string.format("[battle B / gau slot %d] rows = %02X %02X %02X %02X  "
      .. "$11e4=%02X  instrument fired %d time(s)", gauSlot, rows[0], rows[1],
      rows[2], rows[3], H.readByte(VELDT), veldtCleared))

    H.assertEq(veldtCleared > 0, true,
      "the instrument actually did something: $11e4 bit 1 was SET when "
      .. "InitCmdList ran (a Veldt sector, exactly as in battle A) and this "
      .. "callback cleared it.  Without this count arm 1d would pass vacuously")
    H.assertEq(H.readByte(VELDT) & 0x02, 0,
      "and the bit is still clear now, so the list below was built off-Veldt")

    for i = 0, 3 do
      H.assertEq(rec[i], saveRecA[i], string.format(
        "the save record is byte-identical to battle A at slot %d ($%02X): the "
        .. "SAME data, and only the verdict on it changes", i, rec[i]))
    end

    H.assertEq(rows[0], CMD_FIGHT,
      "row 0 is FIGHT off the Veldt -- the free action, in the territory "
      .. "where Leap would have been refused by InitCmd_01 anyway.  Battle A "
      .. "read $11 LEAP out of this same save byte, one Veldt bit ago")
    H.assertEq(rows[1], CMD_RAGE, "row 1 is still RAGE")
    H.assertEq(rows[2], CMD_NONE, "row 2 is still MAGIC's own vanilla verdict")
    H.assertEq(rows[3], CMD_ITEM, "row 3 is still ITEM")

    -- restore the bit: from here on this is an ordinary Veldt battle again,
    -- and arms 2/3 do not care either way.
    H.writeByte(VELDT, H.readByte(VELDT) | 0x02)

    -- arms 2 and 3 observe through the real menu now: no berserk, no row
    -- blanking, no ATB hurry, no bench wounds.  The class byte watch:
    emu.addMemoryCallback(function(_, v)
      classWrites[#classWrites + 1] = v
      if swingEntity ~= nil then
        swings[#swings + 1] = { e = swingEntity, v = v }
        if isGauSwing(swingEntity) then
          gauClassWrites[#gauClassWrites + 1] = v
          if gauBase == nil and msPresent then
            gauBase = { hp = {}, sh = {} }
            for _, m in ipairs(msPresent) do
              gauBase.hp[m] = H.readWord(MHP(m))
              gauBase.sh[m] = H.readByte(SHIELD(8 + m * 2))
            end
          end
        end
      end
      swingEntity = nil
    end, emu.callbackType.write, 0x7E0000 + ATKCLASS, 0x7E0000 + ATKCLASS)
    emu.addMemoryCallback(function()
      swingEntity = emu.getState()["cpu.x"] & 0xFF
    end, emu.callbackType.exec, H.sym("Ot6WeaponClass"), H.sym("Ot6WeaponClass"))
  end),
})

-- ------------------------- 2/3. Fight swings, chips, and carries a class --
add({
  H.call(function()
    hpPre, shieldPre = {}, {}
    for _, m in ipairs(msPresent) do
      local e = 8 + m * 2
      hpPre[m] = H.readWord(MHP(m))
      shieldPre[m] = H.readByte(SHIELD(e))
    end
    classWrites, gauClassWrites, swings, gauBase = {}, {}, {}, nil
    -- no one counters (the Black Belt's bit, $3C58 bit 1): a claw is Blunt, as Gau's empty hand is, so a SABIN who
    -- answers an enemy before Gau's turn loads Gau's own class: the class arm could not tell whose swing it read,
    -- and the mutant below passed it (v0.60's replay: entity 0, claw $53, countering at f5225)
    for s = 0, 3 do H.writeByte(0x3C58 + 2 * s, H.readByte(0x3C58 + 2 * s) & 0xFD) end
    -- battle B is a single natural draw with no formation criterion, so
    -- nothing guarantees a dagger-weak body, and Gau's swing goes where
    -- the target cursor's own default lands.  So every present body that
    -- is not already dagger-weak gains OT6_FANG in its class-weak mask
    -- here, before the swing, so whatever body the swing hits is a positive
    -- case for the chip arm.  (Until #252 this pinned only when NO body was
    -- weak: on a mixed draw the default could land on an unpinned body and
    -- "at least one hit body is dagger-weak" failed on the cursor's pick.)
    -- The poke never touches shields, HP or the class window under test.
    local pinned = {}
    for _, m in ipairs(msPresent) do
      local e = 8 + m * 2
      if (H.readByte(CLSWEAK(e)) & OT6_FANG) == 0 then
        H.writeByte(CLSWEAK(e), H.readByte(CLSWEAK(e)) | OT6_FANG)
        pinned[#pinned + 1] = tostring(m)
      end
    end
    H.log(string.format("[pre-fight] bodies not dagger-weak by the draw, pinned |= "
      .. "OT6_FANG (labeled positive-arm poke): {%s}", table.concat(pinned, ",")))
    H.log(string.format("[pre-fight] bodies=%d gau slot %d fights from the "
      .. "real menu", #msPresent, gauSlot))
    -- the foil: a standing bench member with a Fight row and a main hand whose class is not Gau's (an empty hand is
    -- the fist's, Blunt as his body is), so a swing filter that took his swing for Gau's would see a class not Gau's
    foil, foilQueued, foilPending = nil, false, false
    local said = {}
    for s = 0, 3 do
      local c = H.readByte(0x3ED8 + s * 2)
      if s ~= gauSlot and c ~= 0xFF and H.readWord(0x3BF4 + s * 2) > 0 then
        local hand, row = H.readByte(0x3CA8 + s * 2), nil
        local cls = H.handClass(c, hand)
        for r = 0, 3 do if H.readByte(CMDROW(s, r)) == CMD_FIGHT then row = r end end
        said[#said + 1] = string.format("slot %d char %d hand $%02X class $%02X Fight row %s", s, c, hand, cls, tostring(row))
        if foil == nil and row ~= nil and cls ~= 0 and cls ~= OT6_FANG then foil = { slot = s, ch = c, row = row, cls = cls } end
      end
    end
    H.log("[pre-fight] the bench: " .. table.concat(said, "; "))
    H.assertEq(foil ~= nil, true, "a standing bench member Fights with a main hand whose class is not Blunt (the foil: "
      .. "gau_joined's party, from the s2/sabin chain, carries CYAN's katana)")
    H.log(string.format("[pre-fight] the foil is slot %d (char %d, class $%02X): he Fights himself first", foil.slot,
      foil.ch, foil.cls))
  end),
  -- Gau's Fight, picked from the real four-row menu: cursor to row 0, A,
  -- then the target cursor steered onto the monster side before confirming
  -- ($7b7e is the monster-side target mask the cursor state exposes).
  -- The foil's Fight comes first: his menu is driven to his Fight row and his cursor onto his own seat ($7b7d, the
  -- party-side mask); Gau's menu is X-deferred until the foil's command is in, so the foil's swing is queued ahead of
  -- Gau's.
  H.driveUntil(function()
    if gauBase == nil then return false end
    local foilSwung = false
    for _, w in ipairs(swings) do if (w.e >> 1) == foil.slot then foilSwung = true end end
    if not foilSwung then return false end
    for _, m in ipairs(msPresent) do
      if H.readWord(MHP(m)) < gauBase.hp[m] then return true end
    end
    return false
  end, 12000, {
    H.call(function()
      local open, actor, st = H.readByte(MENU) ~= 0, H.readByte(ACTOR) & 3, H.readByte(MSTATE)
      if foilPending then
        -- the A on his own seat was taken once his target window is gone
        foilPending = false
        if not (open and actor == foil.slot and st == ST_TGT) then
          foilQueued = true
          H.log(string.format("[pre-fight] f%d the foil's Fight on himself is in", H.frame))
        end
      end
      if not open then H.setPad({}); return end
      if actor == foil.slot and not foilQueued then
        if st == ST_CMD then
          local cur = H.readByte(0x890F + foil.slot) & 3
          H.setPad(cur == foil.row and { a = true } or (cur < foil.row and { down = true } or { up = true }))
        elseif st == ST_TGT then
          local lit = H.readByte(0x7B7D)
          if lit == (1 << foil.slot) then H.setPad({ a = true }); foilPending = true
          elseif lit == 0 then                                                -- to the party side: on the right, or
            -- on the left in a back attack.  A tap every other frame, one way for eight taps (the cursor
            -- may stand on the far monster of five: v0.62's gate, formation $045), then the other way; a
            -- press each frame, the ways alternating, rocked the cursor between two monsters for good
            foilTaps = foilTaps + 1
            if foilTaps > 16 then foilTaps, foilSide = 1, not foilSide end
            H.setPad(foilTaps % 2 == 1 and (foilSide and { left = true } or { right = true }) or {})
          else H.setPad({ down = true }) end
        else
          H.setPad({ b = true })
        end
        return
      end
      if deferBench() then return end
      if not foilQueued then
        H.setPad(st == ST_CMD and { x = true } or { b = true })          -- Gau waits for the foil
        return
      end
      if st == ST_CMD then
        local cur = H.readByte(0x890F + gauSlot) & 3
        H.setPad(cur == 0 and { a = true } or { up = true })
      elseif st == ST_TGT then
        H.setPad(H.readByte(0x7B7E) ~= 0 and { a = true } or { left = true })
      else
        H.setPad({})
      end
    end),
    H.waitFrames(3),
    H.call(function() H.setPad({}) end),
    H.waitFrames(6),
  }, "the foil's Fight on himself, then Gau's real-menu Fight lands damage on a monster"),
  H.waitFrames(60),                 -- let the chip/reveal frame settle
  H.call(function()
    local seen = {}
    for _, v in ipairs(gauClassWrites) do seen[v] = true end
    local hit = {}
    for _, m in ipairs(msPresent) do
      local e = 8 + m * 2
      local dmg = gauBase.hp[m] - H.readWord(MHP(m))
      local sh = H.readByte(SHIELD(e))
      H.log(string.format("[post-fight] body %d: dmg=%d since Gau's swing (%d since the menu) shield %d->%d "
        .. "clsweak=%02X", m, dmg, hpPre[m] - H.readWord(MHP(m)), gauBase.sh[m], sh, H.readByte(CLSWEAK(e))))
      if dmg > 0 then hit[#hit + 1] = m end
    end
    local vals, gvals = {}, {}
    for _, v in ipairs(classWrites) do vals[#vals + 1] = string.format("%02X", v) end
    for _, v in ipairs(gauClassWrites) do gvals[#gvals + 1] = string.format("%02X", v) end
    H.log(string.format("[post-fight] atkclass writes=%d: %s; Gau's swings' writes: %s", #classWrites,
      table.concat(vals, " "), table.concat(gvals, " ")))

    H.assertEq(#hit > 0, true,
      "Gau's Fight actually dealt damage -- an out-of-MP Gau now has a turn, "
      .. "and the HP read from his own swing's class write on")
    H.assertEq(H.kitClass("fang"), OT6_FANG, "GAU's own body is Blunt in the ROM's own table (Ot6KitClassTbl +4)")
    H.assertEq(H.handClass(0x0B, 0xFF), OT6_FANG, "and the harness's hand model agrees for his empty hand")
    H.assertEq(seen[OT6_FANG] or false, true,
      "the swing resolved a REAL weapon class: OT6_ATKCLASS took OT6_CLS_FANG "
      .. "($04, Blunt: Ot6WeaponClass's answer for GAU's empty hand)")
    H.assertEq(#gauClassWrites > 0 and onlyFang(seen), true,
      "and his swings resolved ONLY his own class (none of the other five classes): the swing filter took the "
      .. "foil's swing for nobody's but the foil's")
    -- the mutant: the swing filter switched to any entity but Gau's reads the foil's swing, and the arm must not
    -- pass on it.  With no other entity's swing it would read nothing and pass without testing anything, so the
    -- foil's swing must be there (his Fight, above, puts it there in every draw)
    do
      local mseen, mn, fn = {}, 0, 0
      for _, w in ipairs(swings) do
        if (w.e >> 1) ~= gauSlot then mseen[w.v] = true; mn = mn + 1 end
        if (w.e >> 1) == foil.slot and w.v ~= OT6_FANG then fn = fn + 1 end
      end
      H.assertEq(fn > 0, true, string.format("the mutant has a swing to read: the foil's (slot %d) Fight loaded a "
        .. "class not Gau's (%d of the %d other-entity writes)", foil.slot, fn, mn))
      local mutantPasses = mn > 0 and onlyFang(mseen)
      H.assertEq(mutantPasses and true or false, false, string.format("the mutant (the swing filter on every entity "
        .. "but Gau's: %d write(s)) does not pass the class arm", mn))
      H.assertEq(isGauSwing(gauSlot * 2) and isGauSwing(gauSlot * 2 + 1) and not isGauSwing(((gauSlot + 1) % 4) * 2),
        true, "the swing filter takes both of Gau's hands and no other entity")
    end

    -- Require the draw to have produced at least one dagger-weak hit
    -- body, so the positive arm of the agreement below is always exercised.
    local anyWeak = false
    for _, m in ipairs(hit) do
      if (H.readByte(CLSWEAK(8 + m * 2)) & OT6_FANG) ~= 0 then
        anyWeak = true
      end
    end
    H.assertEq(anyWeak, true,
      "at least one hit body is dagger-weak -- the chip arm below has " ..
      "a positive case to prove, not just absences to agree with")
    -- the ledger and the class must agree, both ways, on the body he hit
    for _, m in ipairs(hit) do
      local e = 8 + m * 2
      local weak = H.readByte(CLSWEAK(e))
      local chipped = H.readByte(SHIELD(e)) < gauBase.sh[m]
      H.assertEq(chipped, (weak & OT6_FANG) ~= 0, string.format(
        "body %d's shield ledger agrees with the class: class-weakness $%02X, "
        .. "shield %d -> %d.  A dagger probe chips a dagger-weak body "
        .. "and nothing else (Ot6ClassChip, ot6_break.asm)",
        m, weak, gauBase.sh[m], H.readByte(SHIELD(e))))
    end
    H.screenshot("gau_fight")
  end),
})

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 300000 }, steps)
