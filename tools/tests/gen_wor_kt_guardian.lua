-- gen_wor_kt_guardian.lua -- Kefka's Tower, from Atma's save point to Guardian's (docs/design/route-wor-kefka-tower.md
-- sections 2 and 5): Continue the `wor-kt-atma-v1` battery (party 2 on the save point behind Atma, 331 (76,51);
-- party 3 on the factory's after Inferno; party 1 on its landing), then
--   party 3: 293, 334's south (the Rainbow Brsh, the Megalixir), the sparkle (34,53) that opens party 1's door
--            (30,50), 293's north door, 354's east half, the Skull Dragon (event battle 136), the east plate of 337;
--   party 2: the hole (331 (81,60)) to 329, 409, 334's south-west (the Force Shld, the Force Armor), 292's right
--            room (the Ribbon; the switch (87,12) that opens party 1's passage, pressed before party 2 holds a
--            plate: _cc1447 refuses while $02C8 is set), 294, 335, the Gold Dragon (event battle 135), 354's west
--            half, the west plate of 337: with both plates held the locked door (8,11) opens for good ($0080);
--   party 1: 303, 304 (the Fixed Dice), 334's west, 292's left room and the passage, 352, 295, the door party 3
--            opened, the Tack Star, 337's corridor and the chamber (355);
--   the chamber: its gate switches shut each column behind the party that enters, so party 1 takes the east column
--            and drops the east weight (party 3's hole), party 3 comes through and takes the west column and drops
--            the west weight (party 2's hole), party 2 comes through to the middle; the three plates held at once
--            open the north door ($0067);
--   party 2 north to Guardian (291 (12,14): event battle 140; a game over when lost: the runner retries from the
--            save), and Save on the save point it guarded (291 (12,12)): the `wor-kt-guardian-v1` battery.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local NAMES = H.SPLIT_NAMES
local CELES, RIBBON, WALL_RING, GENJI_GLOVE = 6, 0xCA, 0xBB, 0xD1
local EDGAR, RELM, SETZER, GAU, UMARO = 4, 8, 9, 11, 13
local BARRIER_RING, MEMENTO_RING = 0xB7, 0xDB
-- a ward from the bag onto a relic slot that holds no Exp. Egg, Ribbon or Genji Glove (slot 5 when slot 4 does).
-- A hard input (#480, asserted at the leg's boot: wardsHeld): the bag holds it, or the wearer wears it already
local KEEP_RELIC = { [0xE4] = true, [0xCA] = true, [GENJI_GLOVE] = true }
local function ward(ch, item, what)
  return H.lazy(function()
    for s = 4, 5 do
      if H.readByte(0x1600 + 37 * ch + 0x1F + s) == item then return H.logStep("[ward] " .. what .. ": worn already") end
    end
    H.assertEq(H.invCountOf(item) >= 1, true, "[ward] " .. what .. ": the bag holds one (the boot asserted it)")
    H.assertEq(H.relicMenuRefuses(ch), false, what .. ": the wearer stands (the Relic menu refuses a fallen member)")
    local slot = KEEP_RELIC[H.readByte(0x1600 + 37 * ch + 0x23)] and 5 or 4
    return H.seqStep({
      H.keepGear(ch, what, H.equipKit(ch, { { slot, item } }, { tag = what })),
      H.call(function()
        H.assertEq(H.readByte(0x1600 + 37 * ch + 0x1F + slot), item, what .. ": on")
      end),
    })
  end)
end
-- the wards party 1's lane takes and where each comes from upstream: the Barrier Rings from Thamasa's relic counter
-- (shop 75), bought to two at gen_wor_kt_factory's stop before the tower (the line's earlier two were the Harvesters'
-- rare drop in gen_wor_cyan, which a replay can miss), the Memento Ring from Thamasa's chest (gen_wor_gau: 349
-- (56,16), $0E3)
local WARDS = { { EDGAR, BARRIER_RING, "Barrier Ring" }, { SETZER, BARRIER_RING, "Barrier Ring" },
  { RELM, MEMENTO_RING, "Memento Ring" } }
local function wears(ch, item)
  for s = 4, 5 do
    if H.readByte(0x1600 + 37 * ch + 0x1F + s) == item then return true end
  end
  return false
end
-- every ward is worn by its wearer already, or the bag holds one for each ward still to go on
local function wardsHeld()
  local need, name = {}, {}
  for _, w in ipairs(WARDS) do
    name[w[2]] = w[3]
    if not wears(w[1], w[2]) then need[w[2]] = (need[w[2]] or 0) + 1 end
  end
  for item, n in pairs(need) do
    H.assertEq(H.invCountOf(item) >= n, true, string.format("the bag holds %d %s(s) for party 1's lane (it holds %d; "
      .. "upstream sources at WARDS)", n, name[item], H.invCountOf(item)))
  end
  H.log(string.format("[deps] wards: Barrier Rings in the bag %d, Memento Rings %d; EDGAR %s, SETZER %s, RELM %s",
    H.invCountOf(BARRIER_RING), H.invCountOf(MEMENTO_RING), wears(EDGAR, BARRIER_RING) and "wears one" or "none",
    wears(SETZER, BARRIER_RING) and "wears one" or "none", wears(RELM, MEMENTO_RING) and "wears one" or "none"))
end
-- a member L.5 Doom kills: its level a multiple of five, and no death guard (the Memento Ring, the Safety Bit) in a
-- relic slot
local DEATH_GUARDS = { [MEMENTO_RING] = true, [0xDC] = true }
local function atFive(ch)
  if H.readByte(0x1600 + 37 * ch + 8) % 5 ~= 0 then return false end
  for s = 4, 5 do
    if DEATH_GUARDS[H.readByte(0x1600 + 37 * ch + 0x1F + s)] then return false end
  end
  return true
end
-- The lap past the fives fights on 292's floor, where the Dueller casts L.5 Doom too (cmd $0C atk $94).  v0.56's
-- replay lost the leg to it: TERRA at L65 fell from full to the Dueller's L.5 Doom over and over in formation 415
-- (the Dueller with a Fortis), "[death] ... entity 0 char 0 from 5840/5840 by slot 0 cmd $0C atk $94 (ONE ACTION
-- from >= 80%)", and party 1 wiped in two attempts of three (one of the old leg's six seed shifts passed:
-- final/kt_guardian/old).  A player who has read L.5 Doom does two things there:
--  * dresses the bag's spare death guard on a member at a five who can wear it (the Memento Ring past RELM's;
--    TERRA cannot wear it, "$DB is not in this character's list"), run before the lap and after every battle of it
--    (the levels a battle moves are the ones the next battle meets); the ring stays on once on;
--  * runs from the Dueller while a member stands at a five unguarded (fivesFlee), and fights the rest of the pool.
local function guardFives(why)
  return H.lazy(function()
    local steps = {}
    local bag = { [MEMENTO_RING] = H.invCountOf(MEMENTO_RING), [0xDC] = H.invCountOf(0xDC) }
    for _, ch in ipairs(H.partyRoster(H.activeParty())) do
      if atFive(ch) and H.charHp(ch) > 0 then
        local g = nil
        for _, id in ipairs({ MEMENTO_RING, 0xDC }) do
          if g == nil and bag[id] > 0 and H.canEquipNow(ch, id) then g = id end
        end
        if g == nil then
          H.log(string.format("[ward] %s: %s at L%d, a five, and no death guard in the bag the member can wear", why,
            NAMES[ch],
            H.readByte(0x1600 + 37 * ch + 8)))
        else
          bag[g] = bag[g] - 1
          steps[#steps + 1] = ward(ch, g, string.format("%s: the %s on %s (L%d, a five)", why,
            g == MEMENTO_RING and "Memento Ring" or "Safety Bit", NAMES[ch], H.readByte(0x1600 + 37 * ch + 8)))
        end
      end
    end
    if #steps == 0 then return H.call(function() end) end
    return H.seqStep(steps)
  end)
end
local DUELLER = 0x0D9
local function fivesFlee()
  local t = {}
  for _, ch in ipairs(H.partyRoster(H.activeParty())) do
    if atFive(ch) then t[#t + 1] = string.format("%s L%d", NAMES[ch], H.readByte(0x1600 + 37 * ch + 8)) end
  end
  if #t == 0 then return {} end
  if H.formationHas({ [DUELLER] = true }) then
    H.log("[run] the Dueller's L.5 Doom with " .. table.concat(t, ", ") .. " unguarded at a five: running")
  end
  return { DUELLER }
end
local GUARDIAN_SAVE = { 12, 12 }
local SKULL, GOLD, GUARDIAN = 0x151, 0x150, 0x112
-- the tower's species whose vanilla weakness a player who knows the tower reads (gen_wor_kt_factory's)
local VECTAUR, BRONTAUR, OSCAR = 0x080, 0x084, 0x0B7
local MACHINES = { [0x0FD] = true, [0x0D9] = true, [0x0EA] = true, [0x0ED] = true, [0x0F6] = true, [0x105] = true,
  [0x0FC] = true, [0x0A1] = true }
local FIRE, ICE, BOLT, PEARL = 0x00, 0x01, 0x02, 0x0E
local OUTSIDER, DOOM_DRGN, ULTIMA = 0x0BD, 0x025, 0x14
local FIGHT = {}
-- formation 428 (the Madam with two Outsiders, 304 and 354): the Outsiders' thrown blades take a member of the
-- bench a throw, and the Madam heals and raises them and answers every hit on her with Meteor.  The Outsiders are
-- weak to holy, so whoever holds Pearl (SETZER's Unicorn) casts it while one stands (hall3: the Madam killed first,
-- the party took her Meteor on every hit, "partyhp=4627,4664,1508,1432 roundcost=1213,1156,1146,1108", and formation
-- 428 was won 4 of 12).  Pearl alone won it 5 of 13 (hall4), so RELM's Ultima (Ragnarok) goes first, Pearl next,
-- TERRA's Fire after; the same Ultima on the Doom Dragons of 295, which wiped party 1 too (hall4: "wipe in 0025 0025")
FIGHT.nuke = function()
  if H.formationHas({ [OUTSIDER] = true }) then return { ULTIMA, PEARL, FIRE } end
  if H.formationHas({ [DOOM_DRGN] = true }) then return { ULTIMA, FIRE } end
  if H.formationHas({ [OSCAR] = true }) then return { FIRE } end
  if H.formationHas(MACHINES) then return { BOLT } end
  if H.formationHas({ [VECTAUR] = true, [BRONTAUR] = true }) then return { ICE } end
  return nil
end
-- the Dueller first where it stands: it is the one that casts L.5 Doom and L.4 Flare on the party (the deaths above);
-- elsewhere the kill order the formation's scripts plan (nil)
FIGHT.focus = function()
  if H.battleActive() and H.formationHas({ [DUELLER] = true }) then return { { species = DUELLER } } end
  return nil
end
local BOSS_FIGHT = KT_BOSS_FIGHT or {}
H.NAV_REFIRE_HOLD = true
H.careThreshold = 1.0
H.careMagic, H.careCastFirst = true, true

local K = H.worLegKit({ fight = FIGHT, links = {}, names = NAMES })
local map, sw, settled, say, watches = K.map, K.sw, K.settled, K.say, K.watches
local T = H.kefkaTowerKit(K, FIGHT)
local walk, door, chest = T.walk, T.door, T.chest

-- party 1's training: a two-tile lap by its landing (334 (9,16)-(9,19); lab_tower_split's lap, where plan M's party 1
-- won 60 of 60 under the rows: section 7.1), the walker fighting what comes and the care after each battle, until
-- every member of party 1 stands at TRAIN_LEVEL, at most TRAIN_BATTLES battles.  TRAIN_LEVEL is the Goddess leg's
-- bench level (gen_wor_kt_goddess's TRAIN_LEVEL), so party 1 does its training here and none in 355's east lane,
-- whose Scullion (half that pool) opens with Condemned and outlasts party 1's kill: there party 1 lost a member in 6
-- of 10 Scullion battles in the line at 62a8b621 (6 of its leg's 7 Fenix Downs; 11 of 15 at 3eb65922).  This leg
-- over 16 runs a grid (route-wor-kefka-tower.md 7.6, #521): trained to L40, 131 deaths in 547 random battles, 8.2 a
-- run, before the Goddess leg's lap; trained to L46, 80 in 945, 5.0 a run, with that lap's levels already in hand.
-- TRAIN_BATTLES bounds the lap at what it needs now that the dinosaur forest seats EDGAR (level-curve.md, the
-- leveling plan's move 2): he arrives at L52 and the lap is SETZER's alone, from L32 under the Exp. Egg, 25 battles in
-- the replay at 4f550744 ("party 1 after 25 battles by its landing: TERRA L66, RELM L59, EDGAR L56, SETZER L46"), where
-- it was 45 with EDGAR at L34; 60 before
local TRAIN_LEVEL, TRAIN_BATTLES = 46, 40
local function trainParty1()
  local lap, wp, n0 = { { 9, 16 }, { 9, 19 } }, 1, 0
  local function low()
    local t = {}
    for _, ch in ipairs(H.partyRoster(1)) do
      if H.readByte(0x1600 + 37 * ch + 8) < TRAIN_LEVEL then t[#t + 1] = NAMES[ch] end
    end
    return t
  end
  local function levels()
    local t = {}
    for _, ch in ipairs(H.partyRoster(1)) do
      t[#t + 1] = string.format("%s L%d", NAMES[ch], H.readByte(0x1600 + 37 * ch + 8))
    end
    return table.concat(t, ", ")
  end
  return H.seqStep({
    H.call(function()
      n0 = #H.outcomes
      say("train", "party 1 before its lane: " .. levels())
    end),
    H.driveUntil(function()
      local calm = not H.battleLoadStarted() and H.hasControl() and H.tileAligned()
      return calm and (#low() == 0 or #H.outcomes - n0 >= TRAIN_BATTLES)
    end, 2900000, {
      H.navTo(function() return lap[wp][1] end, function() return lap[wp][2] end,
        { maxFrames = 20000, playBattles = "tactical", fight = FIGHT }),
      H.call(function() wp = wp % 2 + 1 end),
      H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "care on party 1's lap" }) }, {}),
    }, "party 1's training by its landing"),
    H.call(function()
      say("train", string.format("party 1 after %d battles by its landing: %s", #H.outcomes - n0, levels()))
      H.assertEq(#low(), 0, string.format("party 1 stands at L%d within %d battles by its landing", TRAIN_LEVEL,
        TRAIN_BATTLES))
    end),
  })
end

-- a boss touched as an NPC: from two tiles below it, the care, absorb-safe arms, the talk and the fight until its
-- show-switch reads clear (the dragon's event clears it after the fight: _cc18d9 $06B3, _cc1906 $06B4; lib
-- T.touchBoss: a random battle can open on the talk's step)
local function npcBoss(x, y, species, mapId, shown, what, entry)
  return H.seqStep({
    walk(x, y + 2, what .. ": two tiles below it"),
    H.absorbSafeArms(nil, { species }, { tag = "arms for " .. what }),
    H.fieldCare({ threshold = 1.0, tag = "before " .. what }),
    H.call(function() say("boss", "before " .. what) end),
    -- (entry: a state saved here, before the talk -- golddrgn_entry, battle_golddrgn's fixture, and
    -- skulldrgn_entry, battle_skulldrgn's; also= in the graph)
    entry and H.saveState(entry) or H.call(function() end),
    T.touchBoss(x, y, mapId, function() return sw(shown) == 0 end, what, BOSS_FIGHT),
  })
end
-- a weight in a chamber cell: facing down, A, until its switch reads set
local function weight(id, what)
  return H.seqStep({
    H.faceAndHoldA("down", function() return sw(id) == 1 end, 1800, what .. ": face down, A"),
    H.release(),
    H.advanceStory(function() return sw(id) == 1 and settled() end, 3000, { playBattles = "tactical", fight = FIGHT }),
    H.call(function() say("route", what .. string.format(" dropped ($%04X)", id)) end),
  })
end

H.run({ maxFrames = 3000000 }, {
  H.bootCheckpoint("wor-kt-atma-v1"),
  watches(),
  -- ---- 0. what the plan depends on (#480) -------------------------------------------------------------------
  -- The entry contract holds the story (Inferno and Atma beaten, the three parties in the tower, party 2 on Atma's
  -- save point).  Asserted here: party 1 and party 3 where the legs before left them, since each walk starts
  -- there.  Soft, fixed here: HP and MP (the care), the arms (absorbSafeArms before each boss).
  H.call(function()
    say("tower", "boot")
    local m1, x1, y1 = H.partyWhere(1)
    local m3, x3, y3 = H.partyWhere(3)
    H.assertEq(string.format("%d (%d,%d)", m1, x1, y1), "334 (9,16)", "party 1 on its landing (gen_wor_kt_factory)")
    H.assertEq(string.format("%d (%d,%d)", m3, x3, y3), "410 (37,17)",
      "party 3 on the factory's save point (gen_wor_kt_inferno)")
    wardsHeld()
    -- GAU and UMARO stayed on the Falcon at the split (gen_wor_kt_factory): neither wears a Ribbon
    for _, ch in ipairs({ GAU, UMARO }) do
      H.assertEq(wears(ch, RIBBON), false, NAMES[ch] .. " (left on the Falcon at the split) wears no Ribbon")
    end
  end),
  -- @@setup-end

  -- ---- 1. party 3: the sparkle, the Skull Dragon, the east plate -------------------------------------------
  -- @@stage skull
  H.splitBegin({ shares = { [1] = 1, [2] = 1, [3] = 1 } }),
  H.switchParty(3),
  door(29, 28, 293, "party 3: 410 (29,28) -> 293 (29,47)"),
  door(29, 58, 334, "party 3: 293 (29,58) -> 334 (43,39)"),
  chest(37, 45, 0x0DB, "Rainbow Brsh (334 (37,45))"),
  chest(48, 48, 0x0DE, "Megalixir (334 (48,48))"),
  walk(34, 53, "party 3 onto the sparkle's tile (334 (34,53))"),
  H.faceAndHoldA("left", function() return sw(0x007F) == 1 end, 1200, "the sparkle (334 (34,53)): face left, A"),
  H.release(),
  H.advanceStory(function() return sw(0x007F) == 1 and settled() end, 3000, { playBattles = "tactical", fight = FIGHT }),
  H.call(function() say("route", "the door (334 (30,50)) opened for party 1 ($007F)") end),
  door(37, 51, 293, "party 3: 334 (37,51) -> 293 (52,14)"),
  door(52, 2, 354, "party 3: 293 (52,2) -> 354 (82,42)"),
  npcBoss(82, 33, SKULL, 354, 0x06B4, "the Skull Dragon (354 NPC_2)", "skulldrgn_entry.mss"),
  door(63, 41, 337, "party 3: 354 (63,41) -> 337 (11,27)"),
  walk(12, 12, "party 3 onto the east plate (337 (12,12))"),
  H.waitUntil(function() return sw(0x02CC) == 1 and settled() end, 1200, "the east plate held ($02CC)", 1),
  H.saveState("wor_kt_guardian_skull.mss"),

  -- ---- 2. party 2: the switch, the Gold Dragon, the west plate -----------------------------------------------
  -- @@stage gold
  H.switchParty(2),
  door(81, 60, 329, "party 2: the hole (331 (81,60)) down to 329"),
  door(109, 8, 409, "party 2: 329 (109,8) -> 409 (12,10)"),
  door(0, 7, 334, "party 2: 409 (0,7) -> 334 (17,35)"),
  chest(11, 39, 0x0D9, "Force Shld (334 (11,39))"),
  chest(5, 51, 0x0DA, "Force Armor (334 (5,51))"),
  door(17, 50, 292, "party 2: 334 (17,50) -> 292 (89,7)"),
  chest(89, 12, 0x0D8, "Ribbon (292 (89,12))", true),
  -- on at once, as a player does: party 2 wore one, and three Innocs muddled CELES and LOCKE into killing themselves
  -- and MOG in the chamber (hall5/ult_k0_s8: "entity 0 char 6 from 5539/5539 by entity 0 char 6 ... (a MUDDLED
  -- member's action)")
  -- ribbonsOnSeated keeps every relic party 2 wears ("no seated member can take the bag's Ribbon": CELES's Genji
  -- Glove and Wall Ring, LOCKE's Hero Ring and Back Guard, MOG's Hyper Wrist and Black Belt), and a muddled CELES
  -- killed herself (hall6/leg_s8), so the Ribbon goes over CELES's Wall Ring, the carrier's
  H.lazy(function()
    H.assertEq(H.partyOfChar(CELES), 2, "CELES is in party 2 (the 292 Ribbon's wearer)")
    if wears(CELES, RIBBON) then return H.logStep("[ribbons] CELES wears one") end
    H.assertEq(H.invCountOf(RIBBON) >= 1, true, "the bag holds the 292 Ribbon for CELES (the chest above)")
    -- over her Wall Ring where she wears one, else over the relic that is not her Genji Glove: over the Glove the
    -- Relic menu's re-equip takes her second blade, and no gear-back can return it (on the line after v0.42 she wore
    -- the Glove and the Economizer, and the Ribbon over the Glove left "gear back ... slot 1 item $13 ... 4 A presses
    -- on the target were not taken", build/attempts/wt/polish-kefka/px13/lab/attr_main_guardian)
    local r1, r2 = H.readByte(0x1600 + 37 * CELES + 0x23), H.readByte(0x1600 + 37 * CELES + 0x24)
    local slot = (r2 == WALL_RING or r1 == GENJI_GLOVE) and 5 or 4
    return H.seqStep({
      H.keepGear(CELES, "the 292 Ribbon onto CELES", H.equipKit(CELES, { { slot, RIBBON } },
        { tag = "the 292 Ribbon onto CELES" })),
      H.call(function()
        H.assertEq(H.readByte(0x1600 + 37 * CELES + 0x1F + slot), RIBBON, "CELES wears the 292 Ribbon")
      end),
    })
  end),
  walk(87, 12, "party 2 onto the switch (292 (87,12)): party 1's passage"),
  H.waitUntil(function() return sw(0x0062) == 1 and settled() end, 1200, "the passage opened ($0062)", 1),
  door(90, 7, 334, "party 2: 292 (90,7) -> 334 (18,50)"),
  door(23, 47, 294, "party 2: 334 (23,47) -> 294 (52,14)"),
  door(52, 2, 335, "party 2: 294 (52,2) -> 335 (82,42)"),
  npcBoss(82, 33, GOLD, 335, 0x06B3, "the Gold Dragon (335 NPC_1)", "golddrgn_entry.mss"),
  door(77, 31, 354, "party 2: 335 (77,31) -> 354 (51,44)"),
  door(55, 41, 337, "party 2: 354 (55,41) -> 337 (5,27)"),
  walk(4, 12, "party 2 onto the west plate (337 (4,12))"),
  H.waitUntil(function() return sw(0x0080) == 1 and settled() end, 1200, "the locked door open ($0080)", 1),
  H.call(function() say("route", "both plates held: the locked door (337 (8,11)) is open") end),
  H.saveState("wor_kt_guardian_plates.mss"),

  -- ---- 3. party 1's lane to the chamber ---------------------------------------------------------------------
  -- @@stage lane
  H.switchParty(1),
  -- party 1's two of the bench level by its landing first, on 334's own pool (route-wor-kefka-tower.md 7.4: its lane,
  -- 303, 304 and the machines' hall, wiped it in 11 of 24 runs at EDGAR L34, SETZER L33; the bench under L40 is the
  -- liability, #496), as the owner plays it: the bench levels in the tower
  trainParty1(),
  -- wards for party 1's lane, from the bag, as a player dresses for it: a Barrier Ring (auto Shell) on EDGAR and
  -- SETZER, the two with the least HP (S. Cross and Flare Star are magic: MagicProp +2 bit $01 clear), and the
  -- Memento Ring (a Death guard; RELM and SHADOW wear it) on RELM against the Sky Base's Doom, L.5 Doom and Blaster
  -- in 352.  The arms one at a time (route-wor-kefka-tower.md 7.5): the back row was already set for both; the
  -- Barrier Rings 20 of 24; with the Memento Ring 22 of 24, formation 413 "met 17, won 17"
  -- the care first: the training can end on a battle a member fell in, and the Relic menu refuses a fallen member
  -- (final/leg_s14: "EDGAR L40 0/2543", then "equip options: 4 A presses on the target were not taken")
  H.fieldCare({ threshold = 1.0, tag = "party 1 after its training" }),
  ward(EDGAR, BARRIER_RING, "a Barrier Ring on EDGAR"),
  ward(SETZER, BARRIER_RING, "a Barrier Ring on SETZER"),
  H.overlayOn("Barrier Rings"),
  ward(RELM, MEMENTO_RING, "the Memento Ring on RELM"),
  door(18, 20, 303, "party 1: 334 (18,20) -> 303 (14,14)"),
  door(21, 19, 304, "party 1: 303 (21,19) -> 304 (40,45)"),
  chest(33, 35, 0x0D7, "Fixed Dice (304 (33,35))"),
  door(32, 51, 334, "party 1: 304 (32,51) -> 334 (11,33)"),
  door(7, 48, 292, "party 1: 334 (7,48) -> 292 (81,7)"),
  -- The Sky Base in 352 (formation 413, with four IronHitmen) opens with L.5 Doom, which kills every member whose
  -- level is a multiple of five and who wears no death guard: at L40 the training left EDGAR there (TERRA at L65),
  -- 68 deaths in its 29 meetings over 16 runs, every battle won; killing the Sky Base first did not help (71 in 29),
  -- its L.5 Doom comes before the party's first turn (route-wor-kefka-tower.md 7.6).  A player who reads its script
  -- levels past the five at 352's door, here on 292's floor: the levels it reads are the ones that meet the Sky Base
  -- (the battles from the landing to here move them; RELM entered 352 at L60 in the replay at c601661e)
  guardFives("before the lap past the fives"),
  -- (cap: the Duellers the lap runs from count among its battles, about half of 292's pool: 6 of the 13 in the old
  -- leg's passing shift, final/kt_guardian/old/s4.log)
  T.trainLap("party 1 past L.5 Doom's multiples of five before 352", 1, { also = atFive, cap = 40,
    fleeSpecies = fivesFlee, between = function() return guardFives("on the lap past the fives") end }),
  door(85, 19, 352, "party 1: 292 (85,19) -> 352 (3,28)"),
  door(31, 27, 295, "party 1: 352 (31,27) -> 295 (52,57)"),
  -- the two Doom Dragons (formation 226) beat party 1 whatever it wore: 0 of 4 with the rows, 0 of 3 with the
  -- Barrier Rings, 2 of 4 with the Memento Ring too (gear_rows, gear_shell, gear_death); S. Cross and Flare Star on
  -- the whole party take the bench.  A player runs from a random the party cannot win (the Brachosaur's precedent,
  -- route-wor-side-trips.md finding 4); the single Doom Dragon is fought
  H.navTo(57, 55, { maxFrames = 20000, playBattles = "tactical", fight = FIGHT,
    fleeSpecies = function()
      local n = 0
      for s = 0, 5 do if H.readWord(0x57C0 + s * 2) == DOOM_DRGN then n = n + 1 end end
      if n >= 2 then
        H.log("[run] two Doom Dragons in 295: running")
        return { DOOM_DRGN }
      end
      return {}
    end,
    arrive = function() return map() == 334 end }),
  H.waitUntil(function() return map() == 334 and settled() end, 1200, "party 1: 295 (57,55) -> 334 (27,53)", 1),
  H.call(function() say("route", "party 1: 295 (57,55) -> 334 (27,53)") end),
  chest(23, 41, 0x0DC, "Tack Star (334 (23,41))"),
  door(29, 36, 337, "party 1: 334 (29,36) -> 337 (8,29)"),
  door(8, 11, 355, "party 1: 337 (8,11) -> the chamber, 355 (39,19)"),

  -- ---- 4. the chamber ------------------------------------------------------------------------------------------
  -- @@stage chamber
  H.switchParty(2),
  walk(4, 13, "party 2 off the west plate"),
  H.switchParty(3),
  walk(12, 13, "party 3 off the east plate"),
  H.switchParty(1),
  walk(43, 9, "party 1 onto the east gate's switch (355 (43,9)): into the east column"),
  door(43, 18, 337, "party 1: the east column (43,18) -> 337's east cell (12,6)"),
  weight(0x0064, "the east weight (337 (12,7)): party 3's hole"),
  door(12, 5, 355, "party 1: the east cell (12,5) -> the east column (43,17)"),
  H.switchParty(3),
  door(8, 11, 355, "party 3: through the east hole and the corridor -> the chamber (39,19)"),
  walk(35, 9, "party 3 onto the west gate's switch (355 (35,9)): into the west column"),
  door(35, 18, 337, "party 3: the west column (35,18) -> 337's west cell (4,6)"),
  weight(0x0063, "the west weight (337 (4,7)): party 2's hole"),
  door(4, 5, 355, "party 3: the west cell (4,5) -> the west column (35,17)"),
  H.switchParty(2),
  door(8, 11, 355, "party 2: through the west hole and the corridor -> the chamber (39,19)"),
  walk(39, 9, "party 2 onto the middle plate (355 (39,9))"),
  H.switchParty(1),
  walk(43, 6, "party 1 onto the east plate (355 (43,6))"),
  H.switchParty(3),
  walk(35, 6, "party 3 onto the west plate (355 (35,6))"),
  H.advanceStory(function() return sw(0x0067) == 1 and settled() end, 6000, { playBattles = "tactical", fight = FIGHT }),
  H.call(function() say("route", "the chamber's north door open ($0067)") end),
  H.saveState("wor_kt_guardian_chamber.mss"),

  -- ---- 5. Guardian ---------------------------------------------------------------------------------------------
  -- @@stage guardian
  H.switchParty(2),
  door(39, 4, 291, "party 2: the north door (355 (39,4)) -> 291 (12,16)"),
  H.absorbSafeArms(nil, { GUARDIAN }, { tag = "arms for Guardian" }),
  H.fieldCare({ threshold = 1.0, tag = "before Guardian" }),
  H.call(function() say("boss", "before Guardian") end),
  -- the walk fights a random on the way as usual; only Guardian's own battle (his species in the formation) ends it
  H.navTo(12, 14, { maxFrames = 6000, playBattles = "tactical", fight = FIGHT, spare = { GUARDIAN },
    arrive = function()
      return (H.battleLoadStarted() and H.formationHas({ [GUARDIAN] = true })) or (H.fieldX() == 12 and H.fieldY() == 14)
    end }),
  H.advanceStory(function() return sw(0x00BC) == 1 and map() == 291 and settled() end, 300000,
    { playBattles = "tactical", fight = BOSS_FIGHT }),
  H.call(function() say("boss", "Guardian beaten") end),

  -- @@stage save
  H.stepOntoSavePoint(GUARDIAN_SAVE[1], GUARDIAN_SAVE[2]),
  H.fieldCare({ threshold = 1.0, tag = "on Guardian's save point" }),
  H.call(function()
    say("tower", "on Guardian's save point")
    for _, l in ipairs(H.splitReport()) do H.log(l) end
  end),
  H.saveAtCheckpoint("wor-kt-guardian-v1"),
  H.splitEnd(),
  H.saveState("wor_kt_guardian.mss"),
  H.logStep(function()
    return string.format("wor_kt_guardian generated: %s, saved in slot 3", H.partiesLine())
  end),
})
