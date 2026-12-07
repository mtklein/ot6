-- @suite slow
-- battle_class.lua -- M3 acceptance: weapon-class chip -> reveal -> break.

--   tools/tests/run.sh tools/tests/battle_class.lua

-- The entry-point guards are authored Ranged-weak (Ot6ShieldTbl carries a
-- class byte; #566: six classes, the guards' v0.50 pierce became Ranged $08,
-- TekMissile's class, the Magitek party's one key), so the seed itself is
-- under test before any pokes.  The
-- magitek party has no Fight command, so this borrows battle_hits's
-- driver: rewrite the live command lists to Fight-only and berserk the
-- party (RandCharAction -> Cmd_00 -> FightAttack, with no menus).  The class
-- read is the live $3ca8 hand item, so poking a hand mid-battle swaps the
-- probe class without touching damage stats, and each phase re-arms the
-- party with a different weapon and watches the shield counter:

--   0. seed: shields 2/2, class-weak $08 (authored: the ROM's row),
--      revealed-class 0 (fresh codex init after self-clean)
--   1. sword phase (MithrilBlade $0a): swings land, nothing chips
--   1b. dagger phase (Dirk $00, #566): the knife was the guards' key while
--      pierce was one class; under six it is another class than theirs and
--      chips nothing, reveals nothing
--   5. null-break phase (Fixed Dice $52 = class $88, Ranged with the
--      null-break bit, on the authored row): swings land, nothing chips,
--      nothing revealed.  (Numbered as before #566, when this phase and the
--      next ran after the recovery on guards re-poked special-weak: the dice
--      are Ranged now, the guards' own class, so the null-break negative
--      has to come before the first Ranged chip reveals the class.)
--   2. ranged phase (Dice $51 = class $08): chip + reveal ($3ea9 bit $08)
--      + class codex byte learned
--   3. keep swinging: shields 0 -> broken timer
--   4. recovery: shields restore and the revealed class survives
--   6. a second class, staged (guards re-poked spear-weak, Mithril Pike
--      $1d): the chip fires and reveals $20
--   7. heal-reversal phase: sword-weak guards absorb fire and swings carry
--      fire (hand element poked), so every hit resolves as a heal, and a
--      resolved heal must chip nothing (the $f2 bit-0 gate; the per-frame HP
--      watcher shows heals landed, so the assert is not empty)
--   8. flagged-skill phase (TekMissile $8a, flags3 $20 "can't dodge"):
--      terra is un-berserked, her real commands restored, and her menu
--      driven to TekMissile.  A flags3-nonzero classed skill must chip a
--      ranged-weak guard.  The drive traverses terra's magitek list, so
--      its rendered rows also carry the ability-list assert: TekMissile
--      (elementless, Ot6SkillClassTbl ranged) wears the ranged class icon
--      after its name, where elemental abilities wear their element icon
--   9. tools-list phase (staged, since no fixture reaches a Tools user):
--      three tool items are poked into the battle inventory ($2686
--      stride 5: id / usage flags, bit $40 = the tools-window scan bit /
--      targeting / qty) and terra's command slot 0 becomes Tools ($09).
--      opening it renders the tools list through ListTextCmd_0e +
--      Ot6ToolListIcon_ext: Chain Saw wears sword, Drill wears spear
--      (each replacing the name field's trailing blank), NoiseBlaster
--      (classless, and a full-width 13-char name) keeps its last letter

-- The under-enemy HUD is asserted around phases 0-2: an authored-ranged
-- guard with no element weakness shows [shield]['?'] before any probe,
-- and the '?' becomes the ranged class icon ($de, white like the '?')
-- once the class is revealed, because the class slots use the same
-- revealed-versus-'?' code the element slots use.

-- Element weaknesses are zeroed on both guards at setup so the magitek
-- holder's stale beams and poison DoT cannot move shields: every shield
-- transition below is the class path or a bug.

-- Entity map (same fight as battle_break): guards in monster slots 2/3
-- -> entities $0c/$0e. shields $3E44/$3E46 - timers $3E94/$3E96 -
-- revealed classes $3EA9/$3EAB - class weak $3EA8/$3EAA - weak elems
-- $3BEC/$3BEE - absorbed elems $3BD8/$3BDA - HP $3C00/$3C02. party
-- entities 0/2/4: right-hand item $3CA8/$3CAA/$3CAC, right-hand element
-- $3B90/$3B92/$3B94. species stash $57C4 (slot 2). class codex sram
-- $316190+species. live attack class byte $57B8 (logged, not asserted:
-- monster actions legitimately zero it).

local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"

-- the six classes (ot6_class.asm, #566) this suite names
local SWORD, DAGGER, RANGED, SPEAR = 0x01, 0x02, 0x08, 0x20
local NULLBRK = 0x80
-- a revealed class's HUD/list word: Ot6ClassGlyphTbl's cell in the white row
local ICON_SWORD, ICON_RANGED, ICON_SPEAR = 0x21D9, 0x21DE, 0x21DA

local function sram(addr) return emu.read(addr, emu.memType.snesMemory) end
local function codexBase()
  local slot = H.readByte(0x021f) -- wSaveSlotToLoad: 0 transient, 1..3 saved
  if slot < 1 or slot > 3 then return 0x316c00 end
  return 0x316000 + (slot - 1) * 0x400
end
local function shields() return H.readByte(0x3E44), H.readByte(0x3E46) end
local function timers() return H.readByte(0x3E94), H.readByte(0x3E96) end
local function classWeak() return H.readByte(0x3EA8), H.readByte(0x3EAA) end
local function classRev() return H.readByte(0x3EA9), H.readByte(0x3EAB) end

local function report(tag)
  return H.call(function()
    local s1, s2 = shields()
    local t1, t2 = timers()
    local w1, w2 = classWeak()
    local r1, r2 = classRev()
    H.log(string.format(
      "%s shields=%d,%d timers=%02X,%02X cweak=%02X,%02X crev=%02X,%02X " ..
      "atkclass=%02X hp=%04X,%04X",
      tag, s1, s2, t1, t2, w1, w2, r1, r2,
      H.readByte(0x57B8), H.readWord(0x3C00), H.readWord(0x3C02)))
  end)
end

-- arm every party right hand with one item id (class probe swap); left
-- hands stay untouched, since a single swing always picks the right hand
local function armRightHands(item)
  return H.call(function()
    for _, a in ipairs({ 0x3CA8, 0x3CAA, 0x3CAC }) do H.writeByte(a, item) end
    H.log(string.format("armed right hands with item %02x", item))
  end)
end

-- 5000 hp: a break window's x2 fights (~100/hit) cannot wound a guard
-- between re-pokes; a wounded guard would never chip again, by design,
-- and would starve the later phases
-- Bump the berserk party's ATB fill constant ($3ac8,x, 16-bit, stride 2,
-- normally set by CalcSpeed from Speed) so a gauge that is allowed to run
-- fills in ~16 frames instead of ~770.  This uses the engine's own path: it
-- still runs the overflow -> queue-action -> reset cycle and a character still
-- only acts when idle (the swing animation gates the real rate), so every
-- counted swing is a resolved Fight; only the wait on a slow gauge is removed.
-- (Clearing $3aa0.3, the gauge-stop bit, to skip the ~700f per-phase spin-up
-- does not work: it races the action-commit cycle and no Fight ever resolves,
-- so that spin-up is left intact.)
local ATB_FAST = 0x1000
local function bumpAtb()
  for slot = 0, 3 do H.writeWord(0x3AC8 + slot * 2, ATB_FAST) end
end

local function repokeHp()
  H.writeWord(0x3C00, 5000)
  H.writeWord(0x3C02, 5000)
  bumpAtb()
end

-- one berserk-driven step: keep the guards alive, let time pass
local driveStep = {
  H.call(repokeHp),
  H.waitFrames(30),
}

-- party keepalive for the long late phases: top anyone low up before the
-- wound bit can land (re-poking hp does not revive the dead)
local function pinParty()
  for c = 0, 2 do
    local a = 0x3BF4 + c * 2
    if H.readWord(a) < 100 then H.writeWord(a, 300) end
  end
  bumpAtb()
end

local s1c, s2c -- shield snapshot for the no-chip phases
local terra    -- terra's party slot (char id 0)
local terraCmds, terraSt1 = {}, nil  -- her pre-lab commands + status 1

-- under-enemy HUD: the first weakness-slot word of each live hud line whose
-- shield gauge is on the bg3 field map.  A line is [lead][count][weakness
-- x4] from its anchor minus one (#397): the lead cell is the emblem ($71) or,
-- while broken, the slot's broken-shield tile, and the first weakness slot
-- is the word after the anchor.  Read where the shadow puts the line
-- (OT6_SHADOW, 6 lines x 14 bytes, +0 the anchor), so a line counts only
-- while its gauge is really drawn there.
local SHIELDG = {[0x65]=1,[0x66]=1,[0x67]=1,[0x69]=1,[0x6a]=1,[0x6b]=1,[0x71]=1}
local function hudSlotWords()
  local vr = emu.memType.snesVideoRam
  local t = {}
  for l = 0, 5 do
    local addr = H.readWord(0xECF1 + l * 14)
    if addr ~= 0 then
      local lead = emu.readWord((addr - 1) * 2, vr)
      local attr = lead >> 8
      if (attr == H.HUD_GAUGE_ATTR or attr == H.HUD_BROKEN_ATTR) and SHIELDG[lead & 0xFF] then
        t[#t + 1] = emu.readWord((addr + 1) * 2, vr)
      end
    end
  end
  return t
end

-- battle menu map: word address of a rendered glyph sequence (or nil)
local function findName(seq)
  local vr = emu.memType.snesVideoRam
  for w = 0x6000, 0x7FF0 do
    local hit = true
    for i = 1, #seq do
      if (emu.readWord((w + i - 1) * 2, vr) & 0xFF) ~= seq[i] then
        hit = false
        break
      end
    end
    if hit then return w end
  end
  return nil
end

-- the watcher that keeps the negative phases from passing on an empty run:
-- record every value the attack-class byte ($57b8) is loaded with, so the
-- no-chip phases can show swings of the expected class resolved while they ran
local classWrites, classRef = {}, nil
local function watchClasses(on)
  return H.call(function()
    if on then
      classWrites = {}
      classRef = emu.addMemoryCallback(function(addr, value)
        classWrites[value] = (classWrites[value] or 0) + 1
      end, emu.callbackType.write, 0x7E57B8, 0x7E57B8)
    else
      emu.removeMemoryCallback(classRef, emu.callbackType.write,
        0x7E57B8, 0x7E57B8)
      local parts = {}
      for v, n in pairs(classWrites) do
        parts[#parts + 1] = string.format("%02x:%d", v, n)
      end
      table.sort(parts)
      H.log("class byte writes seen: " .. table.concat(parts, " "))
    end
  end)
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 90000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),

  H.driveUntil(function() return H.battleLoadStarted() end, 4000, {
    H.hold({ "up" }), H.waitFrames(20), H.release(), H.waitFrames(2),
    H.pressButtons({ "a" }, 4),
  }, "battle load from entry point"),
  H.waitUntil(function() return H.battleActive() end, 900,
    "battle active", 30),
  H.waitFrames(240),

  -- 0. seeding: authored shields and the authored class row
  H.call(function()
    local s1, s2 = shields()
    H.assertEq(s1, 2, "guard 1 shields seeded")           -- GUESS(seed-2)
    H.assertEq(s2, 2, "guard 2 shields seeded")
    local w1, w2 = classWeak()
    local row = H.speciesClassRow(H.readWord(0x57C4))
    H.assertEq(w1, row, "guard 1 seeded with its authored class row (Ot6ShieldTbl)")
    H.assertEq(w2, row, "guard 2 seeded with its authored class row (Ot6ShieldTbl)")
    -- the premise the phases below are written for: the guards answer to
    -- Ranged alone (TekMissile's class, the Magitek party's one key), so a
    -- sword and the knife chip nothing and the dice do
    H.assertEq(row, RANGED, "the guards' authored row is Ranged alone ($08)")
    -- the hands the phases arm, by the ROM's own table
    H.assertEq(H.weaponClass(0x0A), SWORD, "MithrilBlade $0a is a sword")
    H.assertEq(H.weaponClass(0x00), DAGGER, "Dirk $00 is a dagger")
    H.assertEq(H.weaponClass(0x1D), SPEAR, "Mithril Pike $1d is a spear")
    H.assertEq(H.weaponClass(0x51), RANGED, "Dice $51 are ranged")
    H.assertEq(H.readRomByte((H.sym("Ot6WeapClassTbl") & 0x3FFFFF) + 0x52), RANGED | NULLBRK,
      "Fixed Dice $52 are ranged with the null-break bit ($88)")
    H.assertEq(H.skillClass(0x8A), RANGED, "TekMissile $8a is a ranged skill")
    local r1, r2 = classRev()
    H.assertEq(r1, 0, "guard 1 opens with no class revealed")
    H.assertEq(r2, 0, "guard 2 opens with no class revealed")
  end),
  report("seeded"),

  -- hud: guards carry no element weakness, so each line's first slot is
  -- the class slot, showing '?' until a probe reveals it (the entry-point
  -- fixture is generated from a cold boot, so its codex is empty)
  H.waitUntil(function() return #hudSlotWords() >= 2 end, 300,
    "both guard hud lines up", 10),
  H.call(function()
    local slots = hudSlotWords()
    for i, w in ipairs(slots) do
      H.assertEq(w, (H.HUD_QMARK_ATTR << 8) | 0xBF,
        string.format("hud line %d: unprobed class shows the '?' slot, in the '?' grey", i))
    end
    H.screenshot("class_hud_qmark")
  end),

  -- lab setup: no element chip possible, tough guards, berserk Fight.
  -- Terra's real commands and status are saved first, and phase 8 restores
  -- them to drive her menu to TekMissile.
  H.call(function()
    H.writeByte(0x3BEC, 0)                 -- guards lose their element
    H.writeByte(0x3BEE, 0)                 -- weaknesses: class only below
    repokeHp()
    for slot = 0, 3 do
      if H.readByte(0x3ED8 + slot * 2) == 0 then terra = slot end
    end
    H.assertEq(terra ~= nil, true, "terra found in the party")
    for i = 0, 3 do
      terraCmds[i] = H.readByte(0x202E + terra * 12 + i * 3)
    end
    terraSt1 = H.readByte(0x3EE4 + terra * 2)
    local holder = H.readByte(0x62CA)      -- slot with the open menu
    for slot = 0, 3 do                     -- entries are [cmd,d,d] x4
      H.writeByte(0x202E + slot * 12, 0x00)
      H.writeByte(0x2031 + slot * 12, 0xFF)
      H.writeByte(0x2034 + slot * 12, 0xFF)
      H.writeByte(0x2037 + slot * 12, 0xFF)
      local st2 = 0x3EE5 + slot * 2
      H.writeByte(st2, H.readByte(st2) | 0x10)          -- berserk
      if slot ~= holder then
        -- magitek status routes berserk to random beams; clear it so
        -- berserk picks Fight.  The holder keeps replaying its stale
        -- staged beam (battle_hits's C1-staging quirk), which is
        -- harmless here, because beams have no class and no element weakness
        local st1 = 0x3EE4 + slot * 2
        H.writeByte(st1, H.readByte(st1) & 0xF7)
      end
    end
    H.log(string.format("berserk fight party, terra slot %d, menu holder slot %d",
      terra, holder))
  end),

  -- 1. sword phase: wrong class, no chip
  armRightHands(0x0A),                     -- MithrilBlade: a sword
  H.call(function() s1c, s2c = shields() end),
  watchClasses(true),
  H.driveUntil(function() return (classWrites[SWORD] or 0) >= 2 end,
    2000, driveStep, "two sword swings to resolve"),
  watchClasses(false),
  report("sword-phase"),
  H.call(function()
    H.assertEq((classWrites[SWORD] or 0) >= 2, true,
      "two sword swings actually resolved during the phase")
    local s1, s2 = shields()
    H.assertEq(s1, s1c, "sword swings never chip a ranged-weak guard")
    H.assertEq(s2, s2c, "sword swings never chip a ranged-weak guard (2)")
    local r1, r2 = classRev()
    H.assertEq(r1 | r2, 0, "and reveal nothing")
  end),

  -- 1b. dagger phase (#566): the knife, another of pierce's children, is no
  -- key to a ranged-weak guard
  armRightHands(0x00),                     -- Dirk: a dagger
  H.call(function() s1c, s2c = shields() end),
  watchClasses(true),
  H.driveUntil(function() return (classWrites[DAGGER] or 0) >= 2 end,
    2000, driveStep, "two dagger swings to resolve"),
  watchClasses(false),
  report("dagger-phase"),
  H.call(function()
    H.assertEq((classWrites[DAGGER] or 0) >= 2, true,
      "two dagger swings actually resolved during the phase")
    local s1, s2 = shields()
    H.assertEq(s1, s1c, "dagger swings never chip a ranged-weak guard")
    H.assertEq(s2, s2c, "dagger swings never chip a ranged-weak guard (2)")
    local r1, r2 = classRev()
    H.assertEq(r1 | r2, 0, "and reveal nothing")
  end),

  -- 5. null-break phase, on the authored row: Fixed Dice teach nothing
  armRightHands(0x52),                     -- Fixed Dice: ranged + null-break
  H.call(function() s1c, s2c = shields() end),
  watchClasses(true),
  -- The same guard as the sword phase: require two null-break Fights
  -- to resolve before accepting "nothing chips", or fail.
  H.driveUntil(function() return (classWrites[RANGED | NULLBRK] or 0) >= 2 end,
    2000, driveStep, "two null-break ranged swings to resolve"),
  watchClasses(false),
  report("nullbreak-phase"),
  H.call(function()                        -- GUESS(dice)
    H.assertEq((classWrites[RANGED | NULLBRK] or 0) >= 2, true,
      "two null-break ranged swings actually resolved during the phase")
    local s1, s2 = shields()
    H.assertEq(s1, s1c, "fixed dice never chip")
    H.assertEq(s2, s2c, "fixed dice never chip (2)")
    local r1, r2 = classRev()
    H.assertEq((r1 | r2) & RANGED, 0, "and never reveal the class")
  end),

  -- 2. ranged phase: ordinary dice chip the guards' class: chip + reveal + codex
  armRightHands(0x51),                     -- Dice: ranged, chips
  H.driveUntil(function()
    local r1, r2 = classRev()
    return ((r1 | r2) & RANGED) == RANGED
  end, 15000, driveStep, "a ranged chip to reveal the class"),  -- GUESS(dice)
  report("ranged-chip"),
  H.call(function()
    local s1, s2 = shields()
    H.assertEq(s1 < 2 or s2 < 2, true, "the revealing hit also chipped")
    local species = H.readWord(0x57C4)
    H.log(string.format("guard species=%d", species))
    H.assertEq(sram(codexBase() + 0x190 + species) & RANGED, RANGED,
      "class codex learned the ranged class")
  end),

  -- hud: the revealed class replaces its '?' with the ranged icon ($de,
  -- white, the same glyph the menus use for thrown and shot weapons).  This
  -- uses waitUntil because the revealing swing's animation can contest bg3
  -- for a few dozen frames.
  H.waitUntil(function()
    for _, w in ipairs(hudSlotWords()) do
      if w == ICON_RANGED then return true end
    end
    return false
  end, 600, "revealed ranged icon in the hud row", 10),
  -- (the tag keeps its v0.50 name: tools/manual/shots.py's "shields" shot reads it)
  H.call(function() H.screenshot("class_hud_pierce") end),

  -- 3. keep swinging until a break
  H.driveUntil(function()
    local t1, t2 = timers()
    return t1 > 0 or t2 > 0
  end, 15000, driveStep, "a guard to break on class chip"),
  H.release(),
  report("broken"),
  H.call(function()
    local s1, s2 = shields()
    local t1, t2 = timers()
    local broke = (t1 > 0) and 1 or 2
    H.assertEq(broke == 1 and s1 or s2, 0, "broken guard shields at 0")
    H.screenshot("class_broken")
    -- every store to the broken guard's shield cell from here on, in order:
    -- the recovery (Ot6Tick: OT6_SHIELD_MAX -> OT6_SHIELD_CUR) is the first,
    -- and the berserk party's next spear chip can follow it within frames
    -- (#566: a 30-frame poll read 1 after the restore to 2 and a chip)
    local cell = broke == 1 and 0x3E44 or 0x3E46
    H.vars.brokeCell, H.vars.shStores = cell, {}
    H.vars.shRef = emu.addMemoryCallback(function(_, value)
      H.vars.shStores[#H.vars.shStores + 1] = value
    end, emu.callbackType.write, 0x7E0000 + cell, 0x7E0000 + cell)
  end),

  -- 4. recovery: shields restore, the revealed class survives.
  -- (This uses driveUntil rather than waitUntil because the re-pokes must
  -- keep running, or the x2 break window kills the guards, and wound-dead
  -- monsters never chip again, which is what the first live run showed.)
  H.driveUntil(function()
    local t1, t2 = timers()
    return t1 == 0 and t2 == 0 and #H.vars.shStores > 0
  end, 15000, driveStep, "broken guard to recover"),
  H.waitFrames(30),
  report("recovered"),
  H.call(function()
    emu.removeMemoryCallback(H.vars.shRef, emu.callbackType.write,
      0x7E0000 + H.vars.brokeCell, 0x7E0000 + H.vars.brokeCell)
    local r1, r2 = classRev()
    local max = H.readByte(H.vars.brokeCell + 1)       -- OT6_SHIELD_MAX
    H.assertEq(max, 2, "the broken guard's max is its authored 2")
    H.assertEq(H.vars.shStores[1], max,
      "shields restored to max (the first store to the broken guard's gauge after the break)")
    H.assertEq((r1 | r2) & RANGED, RANGED, "revealed class survives recovery")
  end),

  -- 6. a second class, staged: spear-weak guards, the pike chips and reveals
  H.call(function()
    -- guards now spear-weak only, on clean gauges with no timer running (as phase 7 stages them): the
    -- dice went on chipping after the recovery, and a guard caught Broken here would read 0 below
    for _, a in ipairs({ 0x3EA8, 0x3EAA }) do H.writeByte(a, SPEAR) end
    for a, v in pairs({ [0x3E44] = 2, [0x3E46] = 2, [0x3E94] = 0, [0x3E96] = 0 }) do H.writeByte(a, v) end
  end),
  armRightHands(0x1D),                     -- Mithril Pike: a spear
  H.call(function() s1c, s2c = shields() end),
  H.driveUntil(function()
    local r1, r2 = classRev()
    return ((r1 | r2) & SPEAR) == SPEAR
  end, 15000, driveStep, "a spear chip to reveal the staged class"),
  report("spear-chip"),
  H.call(function()
    local s1, s2 = shields()
    local r1, r2 = classRev()
    H.assertEq(s1 < s1c or s2 < s2c, true, "the spear reveal also chipped")
    H.assertEq((r1 | r2) & RANGED, RANGED, "and the ranged class stays revealed beside it")
    H.screenshot("class_spear")
  end),

  -- 7. heal-reversal phase: a hit that resolves as a heal must not chip.
  -- Sword-weak guards absorb fire, and the right hands are swords whose
  -- pre-baked hand element ($3b90) is poked to fire, so every landed swing
  -- heals the guard (CalcTargetDmg's absorb path flips $f2 bit 0) and the
  -- class gate must skip it.  The per-frame HP watcher shows heals landed:
  -- a heal clamps the poked 5000 hp down to the guard's natural max.
  H.call(function()
    H.writeByte(0x3E44, 2); H.writeByte(0x3E46, 2)   -- stage shields clean
    H.writeByte(0x3E94, 0); H.writeByte(0x3E96, 0)   -- no timers running
    H.writeByte(0x3EA8, SWORD)             -- guards sword-weak
    H.writeByte(0x3EAA, SWORD)
    H.writeByte(0x3BD8, 0x01)              -- and fire-ABSORBING
    H.writeByte(0x3BDA, 0x01)
    for _, a in ipairs({ 0x3B90, 0x3B92, 0x3B94 }) do
      H.writeByte(a, 0x01)                 -- right-hand element: fire
    end
    repokeHp()
    H.vars.healSeen = false
    H.log("heal-reversal lab: sword-weak fire-absorbing guards, fire swords")
  end),
  armRightHands(0x0A),                     -- MithrilBlade: a sword
  H.call(function() s1c, s2c = shields() end),
  watchClasses(true),
  -- Drive until at least one swing has resolved as a heal and two sword
  -- Fights have resolved.  Both are hard preconditions for the "no chip"
  -- negative below, so a too-short window now times out and fails rather than
  -- passing without testing anything.  This replaces a flat 1500-frame
  -- budget.
  H.driveUntil(function()
    return H.vars.healSeen and (classWrites[SWORD] or 0) >= 2
  end, 2500, {
    H.call(function()
      pinParty()
      for _, a in ipairs({ 0x3C00, 0x3C02 }) do
        local hp = H.readWord(a)
        if hp ~= 5000 then
          -- a heal clamps 5000 down to the natural max, which is small; a
          -- stray damage hit takes only a little.  Either way, re-pin.
          if hp < 1000 or hp > 5000 then H.vars.healSeen = true end
          H.writeWord(a, 5000)
        end
      end
    end),
    H.waitFrames(1),
  }, "a heal to land and two sword swings to resolve"),
  watchClasses(false),
  report("heal-reversal"),
  H.call(function()
    H.assertEq((classWrites[SWORD] or 0) >= 2, true,
      "two sword swings actually resolved during the phase")
    H.assertEq(H.vars.healSeen, true,
      "at least one swing resolved as a heal (absorb reversal ran)")
    local s1, s2 = shields()
    H.assertEq(s1, s1c, "healing hits never chip a sword-weak guard")
    H.assertEq(s2, s2c, "healing hits never chip a sword-weak guard (2)")
    local r1, r2 = classRev()
    H.assertEq((r1 | r2) & SWORD, 0, "and reveal nothing")
  end),

  -- 7b. edge case: a resolved heal is never scaled by the shielded-resistance
  -- multiplier.  Ot6ShieldedDmg gates on $f2 bit 0 as the chip
  -- procs do, so an absorbed hit, which flips that bit, must add the same
  -- hp whether the target still holds shields or not.  This is a same-guard
  -- comparison (guard 1 is the reliably-swung target; berserk rarely picks
  -- guard 2): two windows on guard 1, shielded then shieldless, both
  -- fire-absorbing from phase 7 so every fire sword swing heals it.  A high max hp
  -- keeps the heal off the clamp.  While shielded the heal survives only via
  -- the $f2 gate; if that gate were broken the shielded window's heal would
  -- come back at about half the shieldless window's, far under the 0.75x
  -- floor.  (The shieldless-damage half of this, that 0 shields takes full
  -- unattenuated damage, is covered in battle_break: the breaking hit
  -- lands at broken x2 with the shields already at 0, and its ~4x ratio
  -- only holds because that 0-shield hit is not attenuated.)
  -- The metric is the average hp per absorbed hit rather than the largest:
  -- the vanilla heal roll (224..255/256 of the formula) makes the maximum a
  -- noisy one-sample estimate, but the per-hit mean over a window
  -- converges to the same value regardless of shield state, unless the
  -- shielded window's heals were scaled, which would halve its mean.
  H.call(function()
    H.writeByte(0x3E94, 0)                        -- guard 1 not broken
    H.writeByte(0x3EA8, 0)                         -- no class weak: shields stay put
    H.writeWord(0x3C28, 10000)                    -- guard 1 max hp: heal headroom
    H.vars.sumsh, H.vars.cntsh = 0, 0
    H.vars.sumno, H.vars.cntno = 0, 0
  end),
  -- adaptive windows: drive each state until it has banked enough heals
  -- (guard 1's berserk hit-rate drifts across the fight, so a fixed frame
  -- count under-samples one window).  12 heals each keeps the mean stable.
  -- window 1: shielded (the heal survives whole only via the $f2 gate)
  H.call(function()
    H.writeByte(0x3E44, 2)
    H.writeWord(0x3C00, 3000); H.vars.ph = 3000
    -- the property itself, per hit: Ot6ShieldedDmg's entry and its one
    -- exit (`done: rts`, the byte before Ot6SkillClass) on guard
    -- 1 (entity $0C) with a resolved heal ($F2 bit 0) and shields up.  The
    -- window means below mix whichever berserk ally swung (2026-10-13,
    -- qual2: 62.0 vs 83.8 over 12 heals each, no attenuation involved), so
    -- the gate is read where it acts.
    local sd = H.sym("Ot6ShieldedDmg")
    local sdEnd = H.sym("Ot6SkillClass") - 1
    H.assertEq(H.readRomByte(sdEnd & 0x3FFFFF), 0x60, "the byte before Ot6SkillClass is Ot6ShieldedDmg's rts")
    H.vars.shHeal, H.vars.shOpen = {}, nil
    emu.addMemoryCallback(function()
      local st = emu.getState()
      if (st["cpu.y"] & 0xFF) ~= 0x0C or (H.readByte(0xF2) & 1) == 0 or H.readByte(0x3E44) == 0 then return end
      H.vars.shOpen = H.readWord(0xF0)
    end, emu.callbackType.exec, sd, sd)
    emu.addMemoryCallback(function()
      if H.vars.shOpen == nil then return end
      H.vars.shHeal[#H.vars.shHeal + 1] = { inp = H.vars.shOpen, out = H.readWord(0xF0) }
      H.vars.shOpen = nil
    end, emu.callbackType.exec, sdEnd, sdEnd)
  end),
  H.driveUntil(function() return H.vars.cntsh >= 12 end, 15000, {
    H.call(function()
      pinParty()
      local h = H.readWord(0x3C00)
      if h > H.vars.ph then
        H.vars.sumsh = H.vars.sumsh + (h - H.vars.ph)
        H.vars.cntsh = H.vars.cntsh + 1
      end
      if h > 8000 or h < 1000 then h = 3000; H.writeWord(0x3C00, 3000) end
      H.vars.ph = h
    end),
    H.waitFrames(1),
  }, "12 heals on the shielded guard"),
  -- window 2: shieldless (the heal passes the $3e38==0 gate instead)
  H.call(function()
    H.writeByte(0x3E44, 0)
    H.writeWord(0x3C00, 3000); H.vars.ph = 3000
  end),
  H.driveUntil(function() return H.vars.cntno >= 12 end, 15000, {
    H.call(function()
      pinParty()
      local h = H.readWord(0x3C00)
      if h > H.vars.ph then
        H.vars.sumno = H.vars.sumno + (h - H.vars.ph)
        H.vars.cntno = H.vars.cntno + 1
      end
      if h > 8000 or h < 1000 then h = 3000; H.writeWord(0x3C00, 3000) end
      H.vars.ph = h
    end),
    H.waitFrames(1),
  }, "12 heals on the shieldless guard"),
  H.call(function()
    local avgsh = H.vars.sumsh / H.vars.cntsh
    local avgno = H.vars.sumno / H.vars.cntno
    H.log(string.format("guard 1 mean heal/hit: shielded=%.1f (n=%d) shieldless=%.1f (n=%d)",
      avgsh, H.vars.cntsh, avgno, H.vars.cntno))
    -- unattenuated: the means match within the roll spread.  A 0.5x
    -- attenuation of the shielded window would drop its mean to about half,
    -- far under this floor (0.8x).
    local n, kept = #H.vars.shHeal, 0
    for _, r in ipairs(H.vars.shHeal) do if r.out == r.inp then kept = kept + 1 end end
    H.log(string.format("guard 1 shielded heals through Ot6ShieldedDmg: %d, %d left whole%s", n, kept,
      n > 0 and string.format(" (first %d -> %d)", H.vars.shHeal[1].inp, H.vars.shHeal[1].out) or ""))
    H.assertEq(n >= 4, true, "at least four resolved heals reached Ot6ShieldedDmg on the shielded guard")
    H.assertEq(kept, n, "every resolved heal on the shielded guard left Ot6ShieldedDmg unscaled")
  end),

  H.call(function()
    H.writeByte(0x3EA8, RANGED); H.writeByte(0x3EAA, RANGED)  -- ranged-weak (the authored row)
    H.writeByte(0x3BD8, 0); H.writeByte(0x3BDA, 0)        -- absorb off
    H.writeByte(0x3E44, 2); H.writeByte(0x3E46, 2)        -- shields staged
    H.writeByte(0x3E94, 0); H.writeByte(0x3E96, 0)
    repokeHp()
    for i = 0, 3 do
      H.writeByte(0x202E + terra * 12 + i * 3, terraCmds[i])
    end
    H.writeByte(0x3EE4 + terra * 2, terraSt1)             -- magitek back
    local st2 = 0x3EE5 + terra * 2
    H.writeByte(st2, H.readByte(st2) & 0xEF)              -- un-berserk
    H.vars.tplan, H.vars.tpf = nil, 1
    H.log("tek lab: terra's menu restored; berserkers keep swinging swords at air")
  end),
  watchClasses(true),
  H.driveUntil(function()
    local s1, s2 = shields()
    return s1 < 2 or s2 < 2
  end, 25000, {
    H.call(function()
      repokeHp()
      pinParty()
      local menu = H.readByte(0x7bca)
      if menu == 0 or H.readByte(0x62CA) ~= terra then
        H.vars.tplan = nil
        H.setPad({})
        return
      end
      local p = H.vars.tplan
      if p == nil or H.vars.tpf > #p then
        p = {}
        local function tap(btn, on, off)
          for _ = 1, on do p[#p + 1] = { btn } end
          for _ = 1, off do p[#p + 1] = {} end
        end
        tap("b", 6, 16); tap("b", 6, 16)   -- converge to the root menu
        tap("a", 6, 40)                    -- MagiTek -> list (long settle:
                                           --   input during window-open
                                           --   stalls the staged rows)
        for _ = 1, 3 do tap("down", 6, 16) end
        tap("right", 6, 16)                -- bottom-right: TekMissile
        tap("a", 6, 20)                    -- pick the cell
        tap("a", 6, 60)                    -- confirm the default target
        for _ = 1, 90 do p[#p + 1] = {} end
        H.vars.tplan, H.vars.tpf = p, 1
      end
      H.setPad(p[H.vars.tpf])
      H.vars.tpf = H.vars.tpf + 1
    end),
  }, "a TekMissile chip moves a guard's shields"),
  H.call(function() H.setPad({}) end),
  H.waitFrames(30),
  watchClasses(false),
  report("tek-chip"),
  H.call(function()
    H.assertEq((classWrites[RANGED] or 0) >= 1, true,
      "a ranged skill load resolved -- with swords in every hand, " ..
      "only TekMissile ($8a) stores $08")
    local s1, s2 = shields()
    H.assertEq(s1 < 2 or s2 < 2, true,
      "the flags3-$20 skill chipped a ranged-weak guard")
    local species = H.readWord(0x57C4)
    H.assertEq(sram(codexBase() + 0x190 + species) & RANGED, RANGED,
      "class codex holds the ranged class after the skill chip")
    -- ability list: the drive rendered Terra's magitek list on the way
    -- to TekMissile, and rendered rows persist in the menu map (the
    -- battle_break precedent).  TekMissile is elementless, so its icon
    -- column must carry the Ot6SkillClassTbl ranged glyph in white,
    -- where Fire Beam carries its red element icon.
    local tek = findName({0x93,0x9e,0xa4,0x8c,0xa2,0xac,0xac,0xa2,0xa5,0x9e})
    H.assertEq(tek ~= nil, true, "TekMissile row rendered in the menu map")
    H.assertEq(emu.readWord((tek + 10) * 2, emu.memType.snesVideoRam), ICON_RANGED,
      "ranged class icon right of TekMissile in the magitek list")
    H.screenshot("class_tek")
  end),

  -- 9. tools-list phase: stage the cheapest reachable Tools render.
  -- No fixture carries a Tools user (the magitek intro party), so the
  -- inventory and command list are poked: battle items $2686 stride 5
  -- gain Chain Saw, Drill and NoiseBlaster with the $40 tools-scan flag
  -- (LoadItemProp derives it from item type 0; here it is poked directly),
  -- and all of Terra's command slots become Tools ($09).  The in-battle
  -- command cursor persists across turns (phase 8 left it on the MagiTek
  -- cell), so poking only slot 0 would let the drive's 'a' open the wrong
  -- window; with every slot Tools, whatever cell the cursor rests on
  -- opens the tools window (menu state $2e), whose rows render through
  -- ListTextCmd_0e and Ot6ToolListIcon_ext.

  -- The battle tools window is a two-column grid and only its first row
  -- is on-screen (verified live: a third tool lands in an unrendered
  -- second row).  So the two asserted tools sit in slots 0 and 1, Chain Saw
  -- (col 0, a sword) and Drill (col 1, a spear), and both wear their
  -- class icon after the name, where a magitek skill wears its
  -- element icon.  NoiseBlaster fills slot 2, the hidden row, so
  -- the list has the 3-entry shape that renders cleanly.
  H.call(function()
    local inv = { 0xa6, 0xa8, 0xa3 }   -- Chain Saw, Drill, NoiseBlaster
    for i, id in ipairs(inv) do
      local a = 0x2686 + (i - 1) * 5
      H.writeByte(a, id)
      H.writeByte(a + 1, 0x40)         -- tools flag
      H.writeByte(a + 2, 0x01)         -- targeting (render-only phase)
      H.writeByte(a + 3, 1)            -- qty
    end
    for i = 0, 3 do H.writeByte(0x202E + terra * 12 + i * 3, 0x09) end
    H.vars.tplan, H.vars.tpf = nil, 1
    H.log("tools lab: inventory staged, terra commands = Tools")
  end),
  H.driveUntil(function()
    -- the first row is drawn once Chain Saw (col 0) renders
    return findName({0x82,0xa1,0x9a,0xa2,0xa7}) ~= nil   -- "Chain"
  end, 20000, {
    -- the same scripted-lap approach the TekMissile drive (phase 8) uses:
    -- when Terra holds the menu, converge to the root command list, then
    -- one 'a' opens Tools (every slot is Tools).  The long idle tail lets
    -- the rows render before the predicate fires; input during window-open
    -- stalls the staged rows, so the settle after 'a' is long.
    H.call(function()
      repokeHp()
      pinParty()
      if H.readByte(0x7bca) == 0 or H.readByte(0x62CA) ~= terra then
        H.vars.tplan = nil
        H.setPad({})
        return
      end
      local p = H.vars.tplan
      if p == nil or H.vars.tpf > #p then
        p = {}
        local function tap(btn, on, off)
          for _ = 1, on do p[#p + 1] = { btn } end
          for _ = 1, off do p[#p + 1] = {} end
        end
        tap("b", 6, 16); tap("b", 6, 16)   -- converge to the root menu
        tap("a", 6, 60)                    -- open Tools (any slot -> $2e)
        for _ = 1, 120 do p[#p + 1] = {} end
        H.vars.tplan, H.vars.tpf = p, 1
      end
      H.setPad(p[H.vars.tpf])
      H.vars.tpf = H.vars.tpf + 1
    end),
  }, "the tools window renders its rows"),
  H.release(),
  H.waitFrames(20),
  H.call(function()
    -- both first-row tools wear their class glyph in the name field's
    -- last column ({tool} leading icon plus name, then the class icon), so
    -- findName lands on the letters and the glyph sits at +11, the
    -- same column the '{tool}Chain Saw' and '{tool}Drill' names leave blank.
    -- Chain Saw (col 0): a sword -> the sword icon $d9.
    local saw = findName({0x82,0xa1,0x9a,0xa2,0xa7})       -- "Chain"
    H.assertEq(saw ~= nil, true, "Chain Saw row rendered")
    H.assertEq(emu.readWord((saw + 11) * 2, emu.memType.snesVideoRam), ICON_SWORD,
      "sword class icon after Chain Saw in the tools list")
    -- Drill (col 1): a spear -> the spear icon $da.
    local drill = findName({0x83,0xab,0xa2,0xa5,0xa5})     -- "Drill"
    H.assertEq(drill ~= nil, true, "Drill row rendered")
    H.assertEq(emu.readWord((drill + 11) * 2, emu.memType.snesVideoRam), ICON_SPEAR,
      "spear class icon after Drill in the tools list")
    H.screenshot("class_tools")
  end),

  H.call(function() H.vars.nmi0 = H.readByte(0x0098) end),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.readByte(0x0098) ~= H.vars.nmi0, true,
      "the battle NMI is still running after the tools window rendered")
  end),
})
