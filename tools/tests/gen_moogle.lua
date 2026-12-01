-- gen_moogle.lua -- from moogle_entry.mss (TERRA in Magitek armor at
-- (55,12), map 50, one south of the collapse trigger): step onto (55,11)
-- and ride the whole opening set-piece chain to its far side, generating two
-- states on the way:

--   moogle_defense.mss  -- the three-party Moogle defense, first player-
--                          controlled frame (map 51, party 1 = LOCKE+3
--                          moogles at (14,14), Marshal waiting at (15,40))
--   moogle_cleared.mss  -- the far side: LOCKE leads TERRA on the Narshe
--                          streets (map 20), defense won, control returned,
--                          MOG's Mithril Pike and Mithril Shld in the bag
--                          (#143: he is stripped before the Marshal)

-- Sequence (all one event, _cca2e5, event_trigger.asm map 50 {55,11},
-- body event_main.asm:102027-103283):
--   * bridge collapse choreography; TERRA falls (map 51 mosaic scene)
--   * Kefka slave-crown flashback (map 250), then the scripted Magitek
--     flashback fight `battle 115` (map 5): plain soldiers, won with real
--     input by tap-A (TERRA's beams one-shot them)
--   * Gestahl rally (map 244), TERRA wakes in the caves (map 51)
--   * Arvis recruits LOCKE (map 30): dialogs, then `name_menu LOCKE`, the
--     one beat advanceStory cannot tap ($0059 flips as the menu opens;
--     START commits the default name)
--   * moogle cave scenes; choice dialog $0036 (A picks "Yes", the extra
--     info page $0037 is harmless); 11 moogles join LOCKE across three
--     parties
--   * defense setup: switches $0631=1 $060A..$0610=1 $012E=1 $0003=1,
--     map 51 loads with STARTUP_EVENT (its map-init starts the six guard
--     marches), fade in, player_ctrl_on

-- Switch -> RAM derivations (event bitfield base $1E80, bit = switch&7):
--   $012E -> $1EA5 mask $40      $0631 -> $1F46 mask $02
--   $0609..$060F -> $1F41 masks $02,$04..$80    $0610 -> $1F42 mask $01
--   $012F -> $1EA5 mask $80      $01CC -> $1EB9 mask $10
--   $0003 -> $1E80 mask $08
local H = dofile("tools/tests/lib/ot6.lua")
-- #573: every battle frame of the opening's fights is held to the shield lines'
-- screen invariant (lib/ot6.lua M.hudScreenCheck); a violation fails the leg.
OT6_HUDSCREEN = true
local ENTRY = "build/states/moogle_entry.mss.lua"

local function collapseStarted()        -- $012E: set as the defense goes live
  return (H.readByte(0x1ea5) & 0x40) ~= 0
end
local function defenseWon()             -- $0631 cleared ONLY by the win path
  return (H.readByte(0x1f46) & 0x02) == 0
end

-- n consecutive calm frames (control, at rest), optionally an extra pred
local function calm(n, extra)
  local cnt = 0
  return function()
    local ok = H.hasControl() and H.tileAligned() and (not extra or extra())
    cnt = ok and cnt + 1 or 0
    return cnt >= n
  end
end

local function eventFor(n)
  local cnt = 0
  return function()
    cnt = H.eventRunning() and cnt + 1 or 0
    return cnt >= n
  end
end

-- name every fight once on its 3rd consecutive loading frame, with the
-- party number that is fighting it (collision battles auto-engage the
-- collided squad; $1A6D says which).  Registered outside the step
-- machine so whichever phase is driving, the formation gets logged;
-- read-only.
local fightN = 0
emu.addEventCallback(function()
  fightN = H.battleLoadStarted() and fightN + 1 or 0
  if fightN == 3 then
    local w = H.formationWords()
    H.log(string.format("fight up f%d map=%d party=%d (%04X %04X %04X %04X %04X %04X)",
      H.frame, H.mapId(), H.readByte(0x1a6d), w[1], w[2], w[3], w[4], w[5], w[6]))
  end
end, emu.eventType.startFrame)

local aPhase = 0

-- ---------------------------------------------------------- the squads --
-- rosters as character ids (char block $1600 + 37*c: +$09 cur HP, +$0B
-- max), and each squad leader's object offset ($0803 after a Y-switch):
-- P1 = LOCKE(1) KUPEK(2) KUPOP(3) KUMAMA(4), leader obj 1
-- P2 = MOG(10) KUKU(5) KUTAN(6) KUPAN(7),    leader obj 10
-- P3 = KUSHU(8) KURIN(9) KURU(11) KAMOG(12), leader obj 8
local PARTY = { [1] = { 1, 2, 3, 4 }, [2] = { 10, 5, 6, 7 },
                [3] = { 8, 9, 11, 12 } }
local LEADER_OFF = { [1] = 0x0029, [2] = 0x019A, [3] = 0x0148 }

local function poolOf(p)
  local cur = 0
  for _, c in ipairs(PARTY[p]) do cur = cur + H.readWord(0x1609 + 37 * c) end
  return cur
end

local function logPools(tag)
  return H.logStep(function()
    return string.format("%s f%d pools P1=%d P2=%d P3=%d $1F41=%02X", tag,
      H.frame, poolOf(1), poolOf(2), poolOf(3), H.readByte(0x1f41))
  end)
end

-- tap Y until the leader offset says squad p is active.  CheckChangeParty
-- needs Y seen UP then DOWN, control, alignment; the 6-frame press and
-- 40-frame release below satisfy the latch, and a press eaten by the
-- switch fade just gets retried.  The switch has 1800 frames of its own.
-- A wave that collides with a parked squad during the deployment opens
-- its battle mid-switch (wt/v044-moogle's lab: eight switches of 700 took
-- 1805-2489 frames, each with a wave fought inside it), so a battle is
-- fought by the fight driver the waves use (H.climbFights: tactical,
-- boost, items), not blind A-taps, and its frames are the battle's, not
-- the switch's: the driveUntil's own cap only bounds a battle that never
-- ends.  The presses resume once the field has control again.
local SWITCH_FRAMES = 1800
local function ySwitchTo(p)
  local n, own = 0, 0
  local fights = H.climbFights("Y-switch to party " .. p)
  return H.withReset(H.driveUntil(function()
    return H.readWord(0x0803) == LEADER_OFF[p]
  end, SWITCH_FRAMES + 40000, {
    H.call(function()
      if fights() then n = 0; return end
      own = own + 1
      if own > SWITCH_FRAMES then
        error(string.format("Y-switch to party %d: %d frames outside battle without the switch", p,
          SWITCH_FRAMES), 0)
      end
      if H.dialogWaiting() then
        aPhase = (aPhase + 1) % 8
        H.setPad(aPhase < 4 and { "a" } or {})
        n = 0
        return
      end
      if not H.hasControl() then H.setPad({}); n = 0; return end
      n = n % 46 + 1
      H.setPad(n <= 6 and { "y" } or {})
    end),
  }, "Y-switch to party " .. p), function() n, own = 0, 0 end)
end

-- ------------------------------------------------- MOG's gear (#143) --
-- MOG enters wearing a Mithril Pike and a Mithril Shld (char_prop.asm
-- MOG: set_char_prop_equip MITHRIL_PIKE, MITHRIL_SHLD, no fixed_equip;
-- the guest moogles are fixed_equip) and the win path drops him from the
-- party with no control in between (_ccadbf: char_party MOG, 0), so
-- whatever he still wears then is gone.  The menu is open to the player
-- throughout the defense: CheckMenu (field/menu.asm:205) refuses only on
-- $1EB8 & $04 (event bit $01C2), which no event writes, and it opened on
-- the first controllable frame and between waves when pressed
-- (build/attempts/wt/mog-gear/lab/mog_gear/probe_moogle_menu.log, the
-- retained copy).  Equip -> MOG -> Empty is
-- the one-press strip (H.emptyEquip, lib/ot6_field.lua).
local MITHRIL_PIKE, MITHRIL_SHLD = 0x1D, 0x5C
local MOG = 10
local MOG_BASE = 0x1600 + 37 * MOG
local DANCES = 0x1D4C

local function mogGear()
  return string.format("%02X %02X %02X %02X", H.readByte(MOG_BASE + 0x1F),
    H.readByte(MOG_BASE + 0x20), H.readByte(MOG_BASE + 0x21),
    H.readByte(MOG_BASE + 0x22))
end
local function mogRow() return (H.readByte(0x1850 + MOG) >> 3) & 0x03 end
local function bagLine()
  return string.format("bag pike=%d shield=%d", H.invCountOf(MITHRIL_PIKE),
    H.invCountOf(MITHRIL_SHLD))
end

-- With MOG's party active and calm: the bag before, the Empty walk, and
-- the bag after (one more of each piece).
local function stripMog()
  local tag = "strip MOG"
  local pikeBefore, shieldBefore = 0, 0
  return H.cond(function() return true end, {
    H.call(function()
      pikeBefore, shieldBefore = H.invCountOf(MITHRIL_PIKE), H.invCountOf(MITHRIL_SHLD)
      H.log(string.format("%s: f%d gear %s %s $1EB8=%02X row=%d dances=$%02X", tag,
        H.frame, mogGear(), bagLine(), H.readByte(0x1eb8), mogRow(), H.readByte(DANCES)))
    end),
    H.emptyEquip(MOG, { tag = tag, check = function()
      H.log(string.format("%s: f%d after Empty gear %s %s", tag, H.frame, mogGear(), bagLine()))
      H.assertEq(H.invCountOf(MITHRIL_PIKE), pikeBefore + 1, tag .. ": one more Mithril Pike in the bag")
      H.assertEq(H.invCountOf(MITHRIL_SHLD), shieldBefore + 1, tag .. ": one more Mithril Shld in the bag")
    end }),
  })
end

-- the Marshal's post: npc_prop.asm map 51 NPC_3, {15,40}, static
local MX, MY = 15, 40

-- the squads in the order they take the Marshal
local MARSHAL_ORDER = { 1, 3, 2 }

local function marshalAdjacent()
  local dx, dy = MX - H.fieldX(), MY - H.fieldY()
  return math.abs(dx) + math.abs(dy) == 1
end

-- one activation attempt: while adjacent, cycle 2 frames facing-press /
-- 4 frames A / 2 neutral until a battle loads (3-frame debounce
-- on monsters-present: the load signal lives in field-written RAM) or
-- the defense is already won.  `round` only names the log line.
local function pokeStep(round)
  local battN = 0
  return H.driveUntil(function()
    battN = (H.battleLoadStarted() and H.monstersPresent() > 0)
        and battN + 1 or 0
    return defenseWon() or battN >= 3
  end, 900, {
    H.call(function()
      aPhase = (aPhase + 1) % 8
      if not (H.hasControl() and marshalAdjacent()) then H.setPad({}); return end
      local dx, dy = MX - H.fieldX(), MY - H.fieldY()
      local dir = dx == 1 and "right" or dx == -1 and "left"
               or dy == 1 and "down" or "up"
      if aPhase < 2 then H.setPad({ [dir] = true })
      elseif aPhase < 6 then H.setPad({ "a" })
      else H.setPad({}) end
    end),
  }, "battle 6 engages [attempt " .. round .. "]")
end

-- The lib fight driver's battle-open and [death] lines (newFightDriver,
-- lib/ot6.lua) for a fight this file drives itself, so tools/audit_boost.py
-- sees the pips a member held when they fell and tools/audit_fenix.py the
-- fight a Fenix Down answered (#220).  Ticks count from the first frame the
-- battle table is live with monsters present; no monster action is
-- attributed.
local function newDeathWatch(tag)
  local W = {}
  function W.reset()
    W.tick, W.opened, W.hp, W.said = 0, false, {}, {}
  end
  W.reset()
  function W.frame()
    if not H.battleLoadStarted() then W.reset(); return end
    if not W.opened and H.monstersPresent() == 0 then return end
    W.tick = W.tick + 1
    local pbp = {}
    for p = 0, 3 do pbp[#pbp + 1] = tostring(H.readByte(0x3E9C + p * 2)) end
    local party_bp = table.concat(pbp, ",")
    if not W.opened then
      W.opened = true
      local hp = {}
      for e = 0, 3 do hp[#hp + 1] = tostring(H.readWord(0x3BF4 + e * 2)) end
      H.log(string.format("[%s] battle f+%d partyhp=%s party_bp=%s monsters=%d",
        tag, W.tick, table.concat(hp, ","), party_bp, H.monstersPresent()))
    end
    for e = 0, 3 do
      local hp, maxhp = H.readWord(0x3BF4 + e * 2), H.readWord(0x3C1C + e * 2)
      local last = W.hp[e]
      if last ~= nil and last ~= 0xFFFF and last > 0 and hp == 0 and maxhp > 0
         and not W.said[e] then
        W.said[e] = true
        local bp = H.readByte(0x3E9C + e * 2)
        H.log(string.format("[%s] [death] f+%d entity %d char %d from %d/%d by "
          .. "nobody (no monster action attributed) bp=%d party_bp=%s%s", tag,
          W.tick, e, H.readByte(0x3ED8 + e * 2), last, maxhp, bp, party_bp,
          bp >= 3 and string.format(" -- died holding %d BP", bp) or ""))
      elseif hp > 0 and hp ~= 0xFFFF then
        W.said[e] = nil
      end
      W.hp[e] = hp
    end
  end
  return W
end

-- the input-driven battle-6 driver: R raises the active character's pending
-- boost (characters open with 1 bp and regen 1 per unboosted turn;
-- Ot6InitBP/Ot6ActionEnd), then three edge-tapped A's confirm the
-- boosted Fight and page victory text.  Once the battle module reads as
-- gone (a win's teardown, or a wipe, which zeroes the HP table), keep
-- tapping A: a loss parks on the Annihilated screen until a keypress.
-- Ends on the won-switch or on 240 settled no-battle frames.
local function marshalFight(maxFrames)
  local phase, calmN = 0, 0
  local watch = newDeathWatch("marshal")
  return H.driveUntil(function()
    calmN = (not H.battleLoadStarted()) and calmN + 1 or 0
    return defenseWon() or calmN >= 240
  end, maxFrames, {
    H.call(function()
      phase = (phase + 1) % 32
      watch.frame()
      if not H.battleLoadStarted() then
        H.setPad(phase % 8 < 4 and { "a" } or {})
        return
      end
      if phase < 4 then H.setPad({ "r" })
      elseif phase < 6 then H.setPad({})
      elseif phase < 10 then H.setPad({ "a" })
      elseif phase < 12 then H.setPad({})
      elseif phase < 16 then H.setPad({ "a" })
      elseif phase < 18 then H.setPad({})
      elseif phase < 22 then H.setPad({ "a" })
      else H.setPad({}) end
    end),
  }, "Marshal fight (boosted Fights)")
end

-- post-attempt settle: on a win $0631 clears early in _ccadbf; on a loss
-- the squad is revived at 1 HP on (14,11) and control returns.  A-taps
-- ride the Annihilated screen and any dialog either way.
local function settleStep()
  local dlgN = 0
  return H.driveUntil(function()
    return defenseWon() or (H.hasControl() and H.tileAligned())
  end, 2400, {
    H.call(function()
      aPhase = (aPhase + 1) % 8
      dlgN = H.dialogWaiting() and dlgN + 1 or 0
      if not H.hasControl() then H.setPad(aPhase < 4 and { "a" } or {})
      else H.setPad({}) end
    end),
  }, "post-attempt settle")
end

-- one full Marshal attempt by squad p: activate it, top it up from what
-- is left in the bag, walk beside the Marshal, poke, fight boosted,
-- settle.  Written flat: cond/driveUntil/navTo steps carry no reset(),
-- so repeated bodies replay latched state.
local function attempt(p, round)
  return H.cond(function() return defenseWon() end, {}, {
    logPools("attempt " .. round .. " (P" .. p .. ")"),
    ySwitchTo(p),
    H.fieldCare({ threshold = 0.9, reserve = {}, magic = false,
                  tag = "care before the Marshal (P" .. p .. ")" }),
    H.navTo(MX, MY - 1, {
      arrive = function()
        return defenseWon()
            or (marshalAdjacent() and H.hasControl() and H.tileAligned())
      end,
      maxFrames = 15000, playBattles = true,
    }),
    pokeStep(round),
    marshalFight(30000),
    settleStep(),
  })
end

H.run({ maxFrames = 200000 }, {
  H.loadState(ENTRY),
  H.waitFrames(10),
  H.waitUntil(function() return H.hasControl() end, 300, "entry point control", 5),
  H.call(function()
    H.assertEq(H.mapId(), 50, "boot map is the mines chase map (50)")
    H.assertEq(H.fieldX() == 55 and H.fieldY() == 12, true,
      "at the moogle entry point (55,12)")
    H.assertEq(collapseStarted(), false, "collapse switch $012E clear")
  end),

  -- ===================================================================== --
  -- Phase 1: the deliberate step onto (55,11).  A random encounter on the
  -- step is fought inline by the same edge-tapped A.  The trigger fires
  -- as soon as the party stands on the tile, so the terminator is a
  -- sustained event.
  -- ===================================================================== --
  H.driveUntil(eventFor(30), 4000, {
    H.call(function()
      aPhase = (aPhase + 1) % 8
      if H.battleLoadStarted() then
        H.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      if H.dialogWaiting() then H.setPad(aPhase < 4 and { "a" } or {}); return end
      if not H.hasControl() then H.setPad({}); return end
      if not H.tileAligned() then H.setPad({}); return end
      H.setPad(H.fieldY() <= 11 and { down = true } or { up = true })
    end),
  }, "collapse trigger fires"),
  H.logStep(function()
    return string.format("collapse event running at frame %d", H.frame)
  end),

  H.advanceStory((function()
    local cnt = 0
    return function()
      local quiet = H.mapId() == 30 and not H.hasControl()
        and not H.eventRunning() and not H.dialogWaiting()
        and not H.battleLoadStarted()
      cnt = quiet and cnt + 1 or 0
      return cnt >= 120
    end
  end)(), 35000, { playBattles = true }),
  H.logStep("naming menu open (field module suspended); committing LOCKE"),
  H.call(function() H.screenshot("moogle_naming") end),
  -- START commits the default name (name_change.asm exits on START unless
  -- the name is blank).  It is pressed repeatedly until the event engine
  -- resumes, because a single press during any residual menu fade would
  -- be lost
  H.driveUntil(eventFor(10), 1200, {
    H.pressButtons({ "start" }, 8),
    H.waitFrames(12),
  }, "naming committed, event resumed"),

  -- ===================================================================== --
  -- Phase 3: the rest of the recruitment + moogle scenes to the defense.
  -- Done = calm control on map 51 with $012E set: the switch lands three
  -- event commands before player_ctrl_on, so calm plus the switch means
  -- the defense is live and controllable.
  -- ===================================================================== --
  H.advanceStory(calm(30, function()
    return H.mapId() == 51 and collapseStarted()
  end), 25000, { playBattles = true }),
  H.call(function()
    H.assertEq(H.mapId(), 51, "on the defense map (51)")
    H.assertEq(collapseStarted(), true, "defense-live switch $012E set")
    H.assertEq(defenseWon(), false, "defense not yet won ($0631 still set)")
    H.assertEq(H.readByte(0x1f41) & 0xFC, 0xFC,
      "all six guard switches $060A..$060F set")
    H.log(string.format("defense live: party 1 at (%d,%d), frame %d",
      H.fieldX(), H.fieldY(), H.frame))
    -- log the field objects the fight cares about (Marshal = NPC_3 =
    -- object 18, guards NPC_4..9 = 19..24, TERRA-down = 25; object i's
    -- pixel coords live at $086A/$086D + $29*i, tiles = >>4)
    for i = 16, 25 do
      local ox = H.readWord(0x086a + 0x29 * i) >> 4
      local oy = H.readWord(0x086d + 0x29 * i) >> 4
      H.log(string.format("object %d at (%d,%d)", i, ox, oy))
    end
    H.screenshot("moogle_defense")
  end),
  H.saveState("moogle_defense.mss"),

  -- The deployment keeps LOCKE's squad, the first to take the Marshal, out
  -- of the waves.  The six guards' marches (_ccab6f) start up the x=15
  -- column from (15,34..39) and end on (14,13) beside TERRA:
  --   NPC_4, NPC_9  east, through (20,20), then along y=18
  --   NPC_5, NPC_6  the middle, up x=15 from (15,23)
  --   NPC_7, NPC_8  west, through (10,21), then along y=19 to (15,19)
  -- so (15,19) is on four marches and (20,20) on the other two.  MOG's
  -- squad, the strongest and the last to take the Marshal (#143), holds
  -- (15,19) for four waves; KUSHU's holds (20,20) for two; LOCKE's stands
  -- on (14,14), the last tile before TERRA, where it meets only a guard
  -- that beat a squad, and takes the Marshal at full HP.
  -- Lab, wt/v044-moogle (build/attempts/wt/v044-moogle/): with two waves
  -- a squad (the old deployment) LOCKE's squad met the Marshal with 122-401
  -- of its 478 HP (most draws 26-30%) and lost him on 9 of 18 distinct
  -- fights.  Four waves on MOG's squad fought by blind A-taps left MOG down
  -- on 1 in 31 distinct wave draws, and the Equip menu refuses a wounded
  -- member (CheckSkillValid), so his gear was lost (#143); four on KUSHU's
  -- squad at (15,18) were annihilating on 10 of 32 draws; three and three from the fork at (15,31) needs MOG's
  -- squad on (12,28) before NPC_6, and it arrives late.  The waves are
  -- fought by the library's fight driver below, not blind A-taps.
  H.navTo(15, 15, { maxFrames = 2500, playBattles = true }),
  ySwitchTo(3),
  H.navTo(20, 20, { maxFrames = 4000, playBattles = true }),
  ySwitchTo(2),
  H.navTo(15, 19, { maxFrames = 4000, playBattles = true }),
  ySwitchTo(1),
  H.navTo(14, 14, { maxFrames = 2500, playBattles = true }),
  logPools("deployed"),

  -- ===================================================================== --
  -- Phase 4b: the waves.  No positioning input is needed: each march
  -- collides with the squad on its arm, the collision auto-engages that
  -- squad, the fight driver (playBattles = "tactical": kill order, boost,
  -- items) wins the wave (Vomammoth + Lobo), and the win path despawns
  -- the guard, so $060A..$060F clear one by one: four waves on MOG's
  -- squad, two on KUSHU's.
  -- ===================================================================== --
  -- reserve = {}: the care after each wave serves the squad that fought
  -- and spends the bag down to nothing here -- the Marshal is this
  -- event's last fight and there is no shop before it (#143, owner's
  -- ruling; the route's reserve floor holds everywhere else).
  H.advanceStory(function()
    return (H.readByte(0x1f41) & 0xFC) == 0
  end, 60000, { playBattles = "tactical", reserve = {} }),
  H.logStep(function()
    return string.format("all six wave guards down at frame %d; corridor open",
      H.frame)
  end),
  logPools("waves complete"),
  H.waitUntil(calm(30), 1800, "post-storm calm"),

  -- the storm over and the Marshal still standing is the last moment MOG
  -- is in a party with the field under control (#143)
  ySwitchTo(2),
  H.waitUntil(calm(30), 1800, "party 2 active and calm"),
  stripMog(),
  -- (15,19) is on the x=15 corridor every squad walks to the Marshal:
  -- MOG's squad steps off it, back to the west arm
  H.navTo(10, 21, { maxFrames = 4000, playBattles = true }),

  -- ===================================================================== --
  -- Phase 4c: the Marshal, up to three input-driven attempts, by the
  -- armed squads first and MOG's stripped squad last (#143, owner's
  -- ruling: a bare-handed MOG does not lead the last fight).  Battle 6's
  -- loss path revives the loser at 1 HP on (14,11) and the Marshal still
  -- stands, so retrying with the next squad is what a player would do.
  -- Attempts 2 and 3 are no-ops when an earlier one already cleared it.
  -- ===================================================================== --
  attempt(MARSHAL_ORDER[1], 1),
  attempt(MARSHAL_ORDER[2], 2),
  attempt(MARSHAL_ORDER[3], 3),
  H.call(function()
    H.assertEq(defenseWon(), true, "defense won (switch $0631 cleared)")
    H.log(string.format("Marshal down at frame %d; riding the epilogue", H.frame))
  end),

  -- ===================================================================== --
  -- Phase 5: the epilogue chain (Thanks-Moogles, the mine switch, TERRA's
  -- amnesia dialogs, the secret entrance) ends with player_ctrl_on and
  -- $01CC=1 on map 20; no menus, so advanceStory rides all of it.
  -- ===================================================================== --
  H.advanceStory(calm(60, function()
    return H.mapId() == 20 and (H.readByte(0x1eb9) & 0x10) ~= 0
  end), 30000, { playBattles = true }),

  -- ===================================================================== --
  -- Phase 6: assert the far side and generate.  Roster: char_party TERRA,1 /
  -- LOCKE,1 and every moogle-bearing slot zeroed; party bytes live at
  -- $1850+char (low 3 bits = party).
  -- ===================================================================== --
  H.call(function()
    H.assertEq(H.mapId(), 20, "far side is the Narshe streets (map 20)")
    H.assertEq(defenseWon(), true, "defense-won switch state")
    H.assertEq(H.readByte(0x1f41) & 0xFE, 0,
      "guard/moogle switches $0609..$060F clear")
    H.assertEq((H.readByte(0x1ea5) & 0x80) ~= 0, true,
      "secret-entrance switch $012F set")
    H.assertEq(H.readByte(0x1850) & 0x07, 1, "TERRA in party 1")
    H.assertEq(H.readByte(0x1851) & 0x07, 1, "LOCKE in party 1")
    for c = 2, 12 do
      H.assertEq(H.readByte(0x1850 + c) & 0x07, 0,
        string.format("char %d out of party", c))
    end
    -- TERRA per script: max_hp + and_status NONE; char block $1600:
    -- +$09 cur HP, +$0B max HP
    local hp, maxhp = H.readWord(0x1609), H.readWord(0x160b)
    H.assertEq(hp > 0 and hp == (maxhp & 0x3fff), true,
      string.format("TERRA at full HP (%d/%d)", hp, maxhp & 0x3fff))
    H.assertEq(H.invCountOf(MITHRIL_PIKE) >= 1, true, "MOG's Mithril Pike is in the bag")
    H.assertEq(H.invCountOf(MITHRIL_SHLD) >= 1, true, "MOG's Mithril Shld is in the bag")
    H.log(string.format("cleared: map=%d (%d,%d) frame=%d %s",
      H.mapId(), H.fieldX(), H.fieldY(), H.frame, bagLine()))
    H.screenshot("moogle_cleared")
  end),
  H.saveState("moogle_cleared.mss"),
  H.logStep(function()
    return string.format("moogle_cleared generated at frame %d", H.frame)
  end),
})
