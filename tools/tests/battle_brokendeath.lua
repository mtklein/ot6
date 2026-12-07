-- @suite savestate=ifrit_entry slow
-- battle_brokendeath.lua -- the Broken turn gate: that it holds, and where it
-- may sit.

-- Two execution-time gates: Ot6BrokenTurn (ot6_break.asm, #291) consumes at
-- ExecAction a turn a monster queued before it broke -- no AI script, no
-- command -- and Ot6MayAct refuses a Broken monster's counterattack.  This
-- fight is where the first one is seen: IFRIT and SHIVA soak their breaks,
-- so one of them reaches ExecAction with its timer running about once a run
-- (the verdict counts it and asserts no script ran on it).
--
-- Ot6MayAct (ot6_break.asm) refuses a Broken monster's counterattack at
-- execution time.  Its one call site is inside CheckRetal (battle_main.asm), and
-- CheckRetal is not only the counterattack path: an AI script's
-- `if_self_dead` block reaches it too, through the `bit $3a56`
-- died-branch ($3a56 is "characters/monsters that have died",
-- set at battle_main.asm:11859-11863).

-- Ifrit and Shiva do not end by dying.  They end by a script in that block:
-- three dlg lines around a restore_monsters, then end_battle (Shiva's at
-- ai_script.asm:4546-4557, Ifrit's at :4595-4606), and a break's x2 makes dying
-- while Broken the ordinary way that block is reached.  So a Broken gate
-- placed at the top of CheckRetal, which assembles cleanly and reads
-- tidily, strands the ending and soft-locks the boss.  This test kills a
-- Broken boss in battle 70 and requires the fight to end anyway.

-- The assertion is on ExecAIRetal running (not merely on the battle
-- ending, since killing the only on-stage monster is an ordinary victory
-- either way), and on the kill landing while Broken (otherwise the test
-- degrades to checking that the boss dies, which passes with no gate at
-- all).  Shields read 6/6 at battle start (seeded from level, not
-- pre-cleared) and both HP totals read their authored 3300 and 3000.

-- The guarded property is monster-agnostic, so the assertions bind to
-- whichever of the pair dies first: both siblings end the fight through
-- the same if_self_dead ending, the break multiplier makes dying
-- mid-break the ordinary path for either, and the gate placement mistake
-- strands either one equally.

-- Monster slot note: the live monsters sit in battle slots 0 (Ifrit, on
-- stage from the fly-in) and 1 (Shiva, hidden until the tag); the
-- formation table $57c0 repeats both species at slots 2/3 with dead
-- entities behind them, so the slot scan below prefers the lowest slot per
-- species.
local H = dofile("tools/tests/lib/ot6.lua")
-- An attempt counts only when it shows BOTH the mid-break kill and #291's
-- window (a standing monster's queued turn meeting its break), and that is a
-- property of the draw AND of the driver that plays it.  The ladder was four
-- rungs ten phases apart, a budget read off a map of which phases count that
-- was measured with one driver (build/attempts/wt/suite-honesty/
-- brokendeath/round2/: 22 of 32 drawn phases counting); the care-items
-- driver, which holds a heal in flight, plays the same draws differently, and
-- at 0a9a8446 the chain's run found no counting rung in four ("rungs ...:
-- 1:0w/0sk 2:0w/0sk 3:0w/0sk 4:1w/0s", build/attempts/wt/care-items/r3/).
-- So the budget is the map itself, not a measurement of it.  What a rung can
-- draw (measured there): rung 1 draws its base minus 3; a later rung's
-- target falls, in runs of four, on a phase q = 3 mod 4 or q + 1, one of
-- the pair per run.  Sixty phases are fifteen runs of four, so rung 1 and
-- one target in each of the fifteen runs visit every phase this door can
-- draw; a stride of 28 (seven runs, coprime with fifteen) spreads the early
-- rungs over the period.  The ladder stops at the first counting rung, so a
-- driver whose map is dense pays one or two rungs and a sparse one pays
-- more, and failing means no phase this fight can draw shows both, which
-- is a finding about the driver or the gates, not the draw.  A rung that
-- draws a seed an earlier rung drew is the same fight again: it is fought
-- (the property is asserted over every rung that ran) but cannot count.
local ATTEMPTS, GAP = H.SEED_PERIOD // 4 + 1, 28
local L = H.newSeedSweep("battle 70", { attempts = ATTEMPTS, gap = GAP })
local rungs = {}   -- per attempt: { n, windows, scripts, kill } (the verdict's record)

local STATE = "build/states/ifrit_entry.mss.lua"
local IFRIT, SHIVA = 0x0109, 0x0108
local EDGAR, CELES = 0x04, 0x06

local function eoff(m) return 8 + m * 2 end
local function shields(m) return H.readByte(0x3E38 + eoff(m)) end
local function ticks(m)   return H.readByte(0x3E88 + eoff(m)) end
local function mhp(m)     return H.readWord(0x3BFC + m * 2) end
local function onfield(m) return H.readByte(0x3AA8 + m * 2) & 1 end
local function species(m) return H.readWord(0x57C0 + m * 2) end
local function chp(s)     return H.readWord(0x3BF4 + s * 2) end
local function partyAlive()
  for c = 0, 3 do if chp(c) > 0 then return true end end
  return false
end

local retals, detectorArmed = {}, false
local cmds, execs = {}, {}   -- the leak detector's raw entries, see below
local fightBlob = nil
local won = nil    -- the winning attempt's observation, once one produces it

-- a bare step list cannot be spliced into a step list; H.cond with an
-- always-true predicate is the library's public way to wrap one into a step
local function seq(steps) return H.cond(function() return true end, steps) end

-- "the battle ended" is not the discriminating observation, and taking it as
-- one produced a wrong conclusion: with the gate misplaced the fight still
-- ended, sooner, because killing the only on-stage monster is an ordinary
-- victory.  What must be asserted is that the script ran: CheckRetal sets
-- command $1f and CreateRetalAction queues it (battle_main.asm:12753-12755),
-- ExecRetal dispatches it through ExecAIRetal (:12616), and that is where
-- `if_self_dead` is evaluated.  So: count ExecAIRetal entries for the dead
-- monster after the kill.  Armed once; frame numbers only rise across the
-- ladder's reloads, so entries from a lost attempt can never satisfy the
-- winning attempt's `f >= deathFrame` filter.

-- What that is worth asserting on is the command dispatch, not the queue
-- entry: Ot6MayAct lets the turn be consumed and thrown away, so bare
-- ExecAction/ExecRetal entries with the timer up still happen and are not the
-- defect.  So hook `_dispatcher` (battle_main.asm:3120, the battle ExecCmd's
-- unique alias; the bare name `ExecCmd` is defined twice in ff6-en.dbg and
-- H.sym refuses it) and require zero dispatches by an entity whose broken
-- timer is running.

-- Classifying them by reading $3a56 at the dispatch does not work, which cost
-- a run to find out: ExecAIRetal clears the entity's died bit on entry
-- (`trb $3a56`, battle_main.asm:12682) before it runs a line of script, and
-- carrying a flag from ExecAIRetal does not work either, because the block's
-- four commands drain one per ExecRetal call (:12662-12668 re-arms $3407 and
-- the next BattleLoop iteration re-enters), so there is no single turn to
-- scope the flag to.  A frame bound needs neither.

-- Its positive control is the same hook's other tally: monsters must be seen
-- dispatching commands while unbroken, inside the same window.  Without that,
-- "no broken dispatches" and "the hook never fired" report the same green.
local function armRetalDetector()
  if detectorArmed then return end
  detectorArmed = true
  local a = H.sym("ExecAIRetal")
  emu.addMemoryCallback(function()
    local e = emu.getState()["cpu.x"] & 0xff
    retals[#retals + 1] = { f = H.frame, ent = e,
      tk = e <= 0x12 and H.readByte(0x3E88 + e) or 0,
      hp = e <= 0x12 and H.readWord(0x3BF4 + e) or 0 }
  end, emu.callbackType.exec, a, a)
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    local e = emu.getState()["cpu.x"] & 0xff
    cmds[#cmds + 1] = { f = H.frame, ent = e, tk = H.readByte(0x3E88 + e),
                        cmd = H.readByte(0x00B5) }
  end, emu.callbackType.exec, d, d)
  for _, name in ipairs({ "ExecAction", "ExecRetal" }) do
    local s = H.sym(name)
    emu.addMemoryCallback(function()
      local e = emu.getState()["cpu.x"] & 0xff
      execs[#execs + 1] = { f = H.frame, ent = e, tk = H.readByte(0x3E88 + e),
                            kind = name,
                            up = (H.readByte(0x3EE4 + (e & 0x1F)) & 0xC0) == 0 }
    end, emu.callbackType.exec, s, s)
  end
  local ms = H.sym("ExecMonsterAction")
  emu.addMemoryCallback(function()
    local e = emu.getState()["cpu.x"] & 0xff
    execs[#execs + 1] = { f = H.frame, ent = e, tk = H.readByte(0x3E88 + e),
                          kind = "ExecMonsterAction" }
  end, emu.callbackType.exec, ms, ms)
  H.log(string.format("detectors armed: ExecAIRetal $%06X, ExecCmd $%06X, "
    .. "ExecAction $%06X, ExecRetal $%06X", a, d,
    H.sym("ExecAction"), H.sym("ExecRetal")))
end

-- One attempt, flat (driveUntil bodies replay latched state, so every
-- attempt builds fresh closures).  Attempt 1 runs in place, since the live
-- timeline is the blob's timeline; later attempts reload the entry-point blob
-- and shift the RNG phase.  An attempt records into `won` only when a boss
-- died with its broken timer running and the break was observed happening.
local function attempt(n)
  local loadReq
  local ISLOT, SSLOT = nil, nil
  local sawBreak = {}              -- [slot] = first frame shields 0 + timer up
  local deathSlot, deathFrame, deathTicks = nil, nil, nil
  local startFrame = nil           -- first frame of THIS attempt's battle
  local hb = 0
  -- CELES chips IFRIT with Ice (the b70 design: ice + a pierce child is his row; #566),
  -- so the break lands before the kill.  Under the one-care-per-round
  -- driver the party attacks harder, and without a chip key IFRIT died
  -- through his shields unbroken -- the ladder then had no observation.
  --
  -- tactical = FALSE, for the same reason gen_ifrit_magicite.lua turns it
  -- off on this fight (#235).  Either sibling can take the killing blow,
  -- so the test needs a key on BOTH gauges or the rung is a coin flip.
  -- With the tactical kit on, EDGAR spends his turn on AutoCrossbow
  -- (Ranged; pierce under four classes) and SABIN on Pummel (Blunt), and neither
  -- reaches SHIVA's six sword shields: only CELES's sword chips her, one a turn, while
  -- four characters pour damage into her 3000 HP -- so SHIVA reliably
  -- died UNBROKEN and the attempt produced nothing (measured: 2 of the 3
  -- rungs at the default shift ended that way both before and after
  -- #235's fix, build/lab/fight-swings/brokendeath/).  With it off,
  -- EDGAR's MithrilBlade is a sword Fight like CELES's (under four classes
  -- SABIN's MetalKnuckle was slash too, three keys; under six a knuckle is
  -- Blunt and SHIVA has two keys on her), while IFRIT keeps the keys his
  -- row gives LOCKE's dagger pair, and CELES's Ice.  The gate under test is untouched; what changes
  -- is that the observation stops depending on which sibling the tag-team
  -- happens to leave standing.
  local F = H.newFightDriver("brokendeath", { tactical = false, boost = true,
    bank = 3, items = true, healPercent = 60, cadence = 12,
    magic = { [6] = { spell = 1, boost = false } } })
  local function mname(m)
    return m == ISLOT and "IFRIT" or m == SSLOT and "SHIVA" or ("slot " .. m)
  end
  return H.cond(function() return won ~= nil end, {}, {
    H.logStep(function()
      return string.format("battle 70 attempt %d at f%d", n, H.frame)
    end),
    n > 1 and seq({
      H.call(function() loadReq = H.requestLoadState(fightBlob) end),
      H.waitFrames(2),
      H.call(function() H.checkReq(loadReq, "entry-point blob reload") end),
      H.waitFrames(90),
      H.call(function()
        H.assertEq(H.hasControl(), true, "reloaded controllable at the entry point")
      end),
    }) or seq({}),
    L.spread(n),                        -- spread the battle RNG phase (#83)

    -- one real A-press into battle 70
    H.driveUntil(function() return H.battleLoadStarted() end, 4000, {
      H.pressButtons({ "a" }, 4), H.waitFrames(6),
    }, "one A-press -> battle 70"),
    H.waitUntil(function() return H.battleActive() end, 900,
      "battle 70 active", 30),

    H.call(function()
      H.assertEq(H.formationHas({ [IFRIT] = true, [SHIVA] = true }), true,
        "battle 70: IFRIT and SHIVA in the formation")
      local slotOf = {}
      for s = 0, 3 do
        local id = H.readByte(0x3ED8 + s * 2)
        if id ~= 0xFF then slotOf[id] = s end
      end
      H.assertEq(slotOf[CELES] ~= nil, true, "CELES present (#21 roster)")
      H.assertEq(slotOf[EDGAR] ~= nil, true,
        "EDGAR present (#21 roster; his sword is one of SHIVA's keys)")
      for m = 5, 0, -1 do                -- lowest live slot wins (header)
        if species(m) == IFRIT then ISLOT = m end
        if species(m) == SHIVA then SSLOT = m end
      end
      H.assertEq(ISLOT ~= nil, true, "an IFRIT slot resolved")
      H.assertEq(SSLOT ~= nil, true, "a SHIVA slot resolved")
      -- both gauges seed full and both HP words read their authored values
      H.assertEq(shields(ISLOT), 7, "ifrit opens with his authored 7 shields (6 before wt/v052-tg-wob2)")
      H.assertEq(shields(SSLOT), 6, "shiva opens with her authored 6 shields")
      H.assertEq(mhp(ISLOT), 3300, "ifrit opens at his authored 3300 HP (no clamp)")
      H.assertEq(mhp(SSLOT), 3000, "shiva opens at her authored 3000 HP (no clamp)")
      H.assertEq(ticks(ISLOT), 0, "ifrit is NOT pre-broken")
      H.assertEq(ticks(SSLOT), 0, "shiva is NOT pre-broken")
      startFrame = H.frame
      armRetalDetector()
    end),

    H.waitUntil(function() return onfield(ISLOT) == 1 end, 3600,
      "ifrit takes the stage", 10),
    H.waitFrames(90),

    -- the input-driven fight: the library fighter, with gauges logged around
    -- it.  Its menu==0 branch also pages the recognition scene's dialogs and
    -- the victory teardown, so this one drive carries the battle from fly-in
    -- to field, or through the Annihilated screen on a loss.
    H.driveUntil(function() return not H.battleLoadStarted() end, 60000, {
      H.call(function()
        hb = hb + 1
        if hb % 600 == 0 then
          H.log(string.format(
            "f%d ifr hp=%d sh=%d tk=%d fld=%d | shv hp=%d sh=%d tk=%d | party %d/%d/%d/%d",
            H.frame, mhp(ISLOT), shields(ISLOT), ticks(ISLOT), onfield(ISLOT),
            mhp(SSLOT), shields(SSLOT), ticks(SSLOT),
            chp(0), chp(1), chp(2), chp(3)))
        end
        for _, m in ipairs({ ISLOT, SSLOT }) do
          if not sawBreak[m] and shields(m) == 0 and ticks(m) ~= 0 then
            sawBreak[m] = H.frame
            H.log(string.format("%s BROKEN at f%d: shields 0, timer %d -- "
              .. "six real chips did this", mname(m), H.frame, ticks(m)))
          end
          if not deathFrame and mhp(m) == 0 then
            deathSlot, deathFrame, deathTicks = m, H.frame, ticks(m)
            H.log(string.format("%s hp hit 0 at f%d with a broken timer of %d",
              mname(m), deathFrame, deathTicks))
          end
        end
        F.frame()
      end),
    }, "battle 70 fought to the script's own ending"),

    -- evaluate: this attempt counts as the observation only if a boss died
    -- with its broken timer running, the break was observed first, and #291's
    -- window happened in it (a standing monster's queued turn reached
    -- ExecAction with its broken timer running).  Every rung's broken-timer
    -- script turns are recorded for the verdict whether it counts or not.
    H.call(function()
      H.setPad({})
      local upto = deathFrame or H.frame
      -- the same seed as an earlier rung is the same fight: not a new draw
      local again = nil
      for m = 1, n - 1 do
        if L.seeds[m] and L.seeds[n] and L.seeds[m].seed == L.seeds[n].seed then again = m end
      end
      local nWin, nScr = 0, 0
      for _, r in ipairs(execs) do
        if r.f >= (startFrame or 0) and r.f <= upto and r.ent >= 0x08
           and r.ent <= 0x12 and r.ent % 2 == 0 and r.tk ~= 0 then
          if r.kind == "ExecAction" and r.up then nWin = nWin + 1 end
          if r.kind == "ExecMonsterAction" then nScr = nScr + 1 end
        end
      end
      local kill = deathFrame and deathTicks ~= 0 and sawBreak[deathSlot]
      rungs[#rungs + 1] = { n = n, windows = nWin, scripts = nScr,
                            kill = kill and true or false, again = again,
                            seed = L.seeds[n] and L.seeds[n].seed,
                            phase = L.seeds[n] and L.seeds[n].phase,
                            startFrame = startFrame, upto = upto }
      H.log(string.format("attempt %d: %d window(s), %d broken-timer script "
        .. "turn(s) f%d..f%d", n, nWin, nScr, startFrame, upto))
      if again then
        H.log(string.format("attempt %d drew $be=$%02X, the seed attempt %d drew: the same "
          .. "fight again, fought but not counted", n, L.seeds[n].seed, again))
      elseif kill and nWin == 0 then
        H.log(string.format("attempt %d: %s killed mid-break (tk=%d) but no "
          .. "queued turn met a break in this timeline -- no observation of "
          .. "#291's window; retrying", n, mname(deathSlot), deathTicks))
      elseif kill then
        won = { slot = deathSlot, name = mname(deathSlot),
                deathFrame = deathFrame, deathTicks = deathTicks,
                breakFrame = sawBreak[deathSlot], endFrame = H.frame,
                startFrame = startFrame,
                partyAlive = partyAlive(),
                battleOver = not H.battleActive() }
        H.log(string.format("attempt %d: %s killed mid-break (tk=%d) -- "
          .. "the observation this test exists for", n, won.name, deathTicks))
      elseif deathFrame then
        H.log(string.format("attempt %d: %s died but NOT broken (tk=0) -- "
          .. "no observation; retrying", n, mname(deathSlot)))
      else
        H.log(string.format("attempt %d: no boss died (party %d/%d/%d/%d) -- "
          .. "a wipe; retrying", n, chp(0), chp(1), chp(2), chp(3)))
      end
    end),
  })
end

-- The cap (#336).  The longest legal run fights every rung: a lab copy
-- whose rungs never count (build/lab/v026/mk_worst.py brokendeath-nocount)
-- fought all 16 and ended at f185,970 and f188,138 (seed shifts 0 and 8,
-- build/attempts/wt/v026-suites/r/worstb/), 11.6k frames a rung on
-- average.  120000 + 16000 x 16 = 376,000 is 2.0x the longest of those.
-- (The run's wall clock is configure.py's OT6_TIMEOUT, whose comment still
-- derives it from the old four-rung ladder; at its 80.7 frames/s, 188k
-- frames is ~2,330 s against its 1,800.)
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 + 16000 * ATTEMPTS }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.hasControl() end, 600, "field control", 5),

  -- 1. the player's prep, all through real menus: preserve this fixture's
  --    actual named kit, then top up HP with the bag's own items
  --    (H.fieldCare).  The old arm asked this independent run for the
  --    checkpoint run's two ThunderBlades; neither exists in this save,
  --    so that was a fixture fabrication disguised as menu input.  EDGAR's
  --    MithrilBlade supplies the sword, while the daggers and Tools cover the dagger, ranged and spear keys.
  -- Best-effort, like the wave-4 kits: each slot conds on the bag
  -- (present -> worn, absent -> keep current gear, logged).  LOCKE wears
  -- the Genji Glove, so his left hand is a DAGGER ladder, never a shield
  -- -- the { 1, $5A } this kit used to force stuffed a Buckler over his
  -- dual-wield whenever the bag held one.  EDGAR and CELES have no
  -- glove; their shields stay, skipping when the bag runs out.
  (function()
    local KITS = {
      { 1, "LOCKE", { { 0, 0x0F }, { 1, 0x00 }, { 1, 0x01 }, { 1, 0x02 },
                      { 2, 0x69 }, { 3, 0x84 } } },
      { 4, "EDGAR", { { 0, 0x0A }, { 1, 0x5A }, { 2, 0x69 }, { 3, 0x84 } } },
      { 5, "SABIN", { { 0, 0x53 }, { 2, 0x69 }, { 3, 0x86 } } },
      { 6, "CELES", { { 0, 0x01 }, { 1, 0x5A }, { 2, 0x6A }, { 3, 0x84 } } },
    }
    local steps = {}
    for _, kit in ipairs(KITS) do
      local char, name, pairs_ = kit[1], kit[2], kit[3]
      for _, p in ipairs(pairs_) do
        local slot, item = p[1], p[2]
        local tag = string.format("%s battle-70 kit slot %d", name, slot)
        steps[#steps + 1] = H.cond(
          function() return H.invSlotOf(item) ~= nil end,
          { H.equipLoadout(char, { { slot, item } }, { tag = tag }) },
          { H.logStep(string.format(
              "%s: $%02X not in this run's bag; keeping current gear",
              tag, item)) })
      end
    end
    return H.cond(function() return true end, steps)
  end)(),
  H.fieldCare({ tag = "care before battle 70", threshold = 0.95 }),

  -- 2. capture the prepared entry point as the retry sweep's reload blob
  (function()
    local req
    return seq({
      H.call(function() req = H.requestSaveState() end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(req, "entry-point retry blob")
        fightBlob = req.blob
        H.log(string.format("retry blob captured: %d bytes", #fightBlob))
      end),
    })
  end)(),

  -- 3. the fight, on the phase-spread sweep
  L.watch(),
  (function()
    local steps = {}
    for n = 1, ATTEMPTS do steps[#steps + 1] = attempt(n) end
    return seq(steps)
  end)(),
  -- the sweep's own check: every rung that took a phase drew a seed (the
  -- watcher's positive control); a repeat is allowed here and is not counted
  -- above, where L.report would refuse it
  H.call(function()
    for _, g in ipairs(rungs) do
      H.assertEq(g.seed ~= nil, true, string.format("attempt %d drew a battle seed "
        .. "(the seed watcher fired after its spread)", g.n))
    end
  end),

  -- 4. The property under test: a mid-break kill happened, and the
  -- `if_self_dead` script still ran and ended the fight.
  H.call(function()
    local allScripts, ran = 0, {}
    for _, r in ipairs(rungs) do
      allScripts = allScripts + r.scripts
      ran[#ran + 1] = string.format("%d:%dw/%ds%s", r.n, r.windows, r.scripts,
        r.kill and "k" or "")
    end
    H.log("rungs (attempt:windows/broken scripts, k = mid-break kill): "
      .. table.concat(ran, " "))
    -- the observed map: the phase each rung drew, and what it showed
    local map = {}
    for _, r in ipairs(rungs) do
      map[#map + 1] = string.format("%d@%s%s%s%s", r.n, tostring(r.phase),
        r.kill and "k" or "", r.windows > 0 and "w" or "", r.again and "=" .. r.again or "")
    end
    H.log(string.format("the map this run observed (attempt@phase, k kill, w window, =m a repeat): %s; "
      .. "%d of the %d rungs the ladder allows were fought", table.concat(map, " "), #rungs, ATTEMPTS))
    H.assertEq(allScripts, 0,
      "no Broken monster ran its AI script in ANY rung that was fought "
      .. "(#291: a turn queued before the break is consumed at ExecAction)")
    H.assertEq(won ~= nil, true, string.format(
      "a rung within %d attempts showed both a mid-break kill and #291's "
      .. "window -- without them this test cannot say anything about either "
      .. "gate", ATTEMPTS))
    H.assertEq(won.breakFrame <= won.deathFrame, true,
      "the break was OBSERVED before the kill: " .. won.name
      .. "'s shields chipped 6 -> 0 by real hits, timer seeded by the engine")
    H.assertEq(won.deathTicks ~= 0, true,
      "the kill landed while " .. won.name .. " was still BROKEN "
      .. "(otherwise this test says nothing about the gate)")
    for _, r in ipairs(retals) do
      H.log(string.format("  ExecAIRetal f%-6d ent=$%02X%s", r.f, r.ent,
        (r.f >= won.deathFrame and r.ent == eoff(won.slot))
          and ("   <<== post-kill, the dead " .. won.name) or ""))
    end
    local postKill = 0
    for _, r in ipairs(retals) do
      if r.f >= won.deathFrame and r.ent == eoff(won.slot) then
        postKill = postKill + 1
      end
    end
    H.assertEq(won.battleOver, true, "the battle ended")
    H.assertEq(won.partyAlive, true,
      "the party survived on REAL HP -- the battle ended by script, not by "
      .. "a wipe (and nobody's HP was ever pinned to make that true)")
    H.assertEq(postKill > 0, true,
      "the dead Broken " .. won.name .. "'s AI script RAN "
      .. "(ExecAIRetal after the kill) -- this is `if_self_dead`, the "
      .. "recognition scene and end_battle; a Broken gate placed above "
      .. "CheckRetal's $3a56 died-branch skips it and the fight degrades "
      .. "to an ordinary kill")
    H.log(string.format("battle ended at f%d, %d frames after the Broken kill; "
      .. "%d post-kill AI-retal entries for the dead %s",
      won.endFrame, won.endFrame - won.deathFrame, postKill, won.name))
    H.screenshot("brokendeath_end")
  end),

  H.call(function()
    -- Entities are $00..$12 in steps of 2.  ExecCmd's third caller, "execute
    -- immediate action" (battle_main.asm:5778-5797), is entered with A = a
    -- command-list pointer and X left as it was, so those arrivals carry no
    -- entity and are counted separately rather than attributed to whatever X
    -- happened to hold.  A baseline run produced four of them at x=$ff, whose
    -- $3e88+$ff read lands outside the broken-timer table entirely.
    local function isEntity(e) return e <= 0x12 and e % 2 == 0 end
    -- A turn that reached ExecAction after its monster broke is consumed
    -- there (Ot6BrokenTurn, #291): ExecAction takes vanilla's removed-action
    -- branch, which dispatches its own placeholder, command $12 --
    -- CmdNoEffect, an rts.  A monster never mimics, so on a monster that
    -- dispatch is the turn being thrown away, not taken, and it is counted
    -- as consumed rather than as a leak.
    -- Every rung that was fought is checked, not only the one that counts:
    -- each rung's fight window runs from its battle's start to its kill (or
    -- to the battle's end, for a rung with no death), and a dispatch after
    -- a rung's kill is that rung's `if_self_dead` ending.
    local function rungOf(f)
      for _, g in ipairs(rungs) do
        if f >= g.startFrame and f <= g.upto then return g end
      end
    end
    local first = rungs[1].startFrame
    local leaks, ending, charCmds, noEntity = {}, {}, 0, {}
    local consumed = {}
    for _, g in ipairs(rungs) do g.monsterCmds, g.leaks = 0, 0 end
    for _, r in ipairs(cmds) do
      if r.f >= first then
        local g = rungOf(r.f)
        if not isEntity(r.ent) then noEntity[#noEntity + 1] = r
        elseif not g then
          if r.ent >= 0x08 and r.tk ~= 0 then ending[#ending + 1] = r end
        elseif r.ent < 0x08 then charCmds = charCmds + 1
        elseif r.tk == 0 then g.monsterCmds = g.monsterCmds + 1
        elseif r.cmd == 0x12 then consumed[#consumed + 1] = r
        else leaks[#leaks + 1] = r; g.leaks = g.leaks + 1 end
      end
    end
    local byKind, winList = {}, {}
    for _, r in ipairs(execs) do
      local g = rungOf(r.f)
      if g and isEntity(r.ent) and r.ent >= 0x08 and r.tk ~= 0 then
        byKind[r.kind] = (byKind[r.kind] or 0) + 1
        -- #291's window: a standing monster's turn, queued before its
        -- break, reaching ExecAction with the timer running
        if r.kind == "ExecAction" and r.up then winList[#winList + 1] = { r = r, g = g } end
        H.log(string.format("  consumed and dropped: %-18s f%-6d ent=$%02X "
          .. "timer=%d%s (attempt %d)", r.kind, r.f, r.ent, r.tk,
          r.kind == "ExecAction" and (r.up and " standing" or " down") or "", g.n))
      end
    end
    local monsterCmds = 0
    for _, g in ipairs(rungs) do monsterCmds = monsterCmds + g.monsterCmds end
    for _, r in ipairs(ending) do
      H.log(string.format("  after the kill: ExecCmd f%-6d ent=$%02X cmd=$%02X "
        .. "timer=%d (the `if_self_dead` ending, outside the window)",
        r.f, r.ent, r.cmd, r.tk))
    end
    for _, r in ipairs(consumed) do
      H.log(string.format("  consumed: ExecCmd f%-6d ent=$%02X cmd=$12 "
        .. "(CmdNoEffect, the turn thrown away) timer=%d", r.f, r.ent, r.tk))
    end
    for _, r in ipairs(leaks) do
      H.log(string.format("  LEAK: ExecCmd f%-6d ent=$%02X cmd=$%02X "
        .. "timer=%d", r.f, r.ent, r.cmd, r.tk))
    end
    for _, r in ipairs(noEntity) do
      H.log(string.format("  no entity: ExecCmd f%-6d x=$%02X cmd=$%02X "
        .. "(the immediate-action caller; not attributable)", r.f, r.ent, r.cmd))
    end
    local per = {}
    for _, g in ipairs(rungs) do
      per[#per + 1] = string.format("%d:f%d..f%d %d unbroken/%d leaks", g.n,
        g.startFrame, g.upto, g.monsterCmds, g.leaks)
    end
    H.log(string.format("%d rung(s) checked (%s): %d command dispatches by "
      .. "monsters (%d by characters); %d of the monster ones had a broken "
      .. "timer running, %d more were a turn consumed ($12).  "
      .. "%d turns began with the timer up "
      .. "(%d ExecAction, %d ExecRetal), %d of them after running the "
      .. "monster's AI script (#291 owes a zero here).  "
      .. "%d dispatches by a broken actor after a kill (the ending), "
      .. "%d not attributable to an entity.",
      #rungs, table.concat(per, ", "), monsterCmds + #leaks, charCmds, #leaks,
      #consumed, (byKind.ExecAction or 0) + (byKind.ExecRetal or 0),
      byKind.ExecAction or 0, byKind.ExecRetal or 0,
      byKind.ExecMonsterAction or 0, #ending, #noEntity))
    -- The positive control, per rung.  Without it, a detector that never
    -- fired and a gate that works report the same green.
    for _, g in ipairs(rungs) do
      H.assertEq(g.monsterCmds > 0, true, string.format("control: inside "
        .. "attempt %d's window the ExecCmd detector saw monsters dispatch "
        .. "commands while unbroken, so a count of zero below means the gate "
        .. "held rather than that nothing was watching", g.n))
    end
    -- #329's block rule.  IFRIT's and SHIVA's counter scripts hold a story
    -- command (the if_self_dead ending), so a Broken one's counter is
    -- queued on every hit; their living blocks (`if_hit` / `if_cmd MAGIC`:
    -- an attack and a battle variable) hold none, so each is skipped whole.
    -- Run, their variable command would be dispatched above as a leak.
    -- The count is the rule's positive control (14 in the #329 run; with
    -- every block taken as a story block, the leaks below were Shiva's
    -- variable command, $2E, fifteen times, one per such counter).
    local brokenRetals = 0
    for _, r in ipairs(retals) do
      local g = rungOf(r.f)
      if g and r.f < g.upto and r.ent >= 0x08
         and r.ent <= 0x12 and r.tk ~= 0 and r.hp > 0 then
        brokenRetals = brokenRetals + 1
      end
    end
    H.log(string.format("%d counter(s) of a Broken, living boss ran in the "
      .. "rungs' windows (their story-less blocks skipped: the leak count "
      .. "below)", brokenRetals))
    H.assertEq(brokenRetals > 0, true, "control: a Broken, living boss's "
      .. "counter ran in a window, so the zero leaks below cover #329's "
      .. "block rule (a counter block with no story command is skipped)")
    H.assertEq(#leaks, 0,
      "no monster dispatched a command while its broken timer was running, "
      .. "in any rung (issue #66: Ot6Gate answers at queue time, and before "
      .. "Ot6MayAct nothing re-checked between the queue entry and the turn)")
    -- #291's window, from the trace: every standing monster's turn that met
    -- its break at ExecAction must be thrown away there -- that monster's
    -- next dispatch is the removed-action placeholder, $12 (CmdNoEffect),
    -- with its timer still running, in the same frame, and no AI script
    -- turn between.  Counted over every rung; the counting rung owes at
    -- least one (it was chosen for having one, so that alone proves
    -- nothing -- the match below is what can fail).
    local matched, wonWin, wonMatched = 0, 0, 0
    for _, w in ipairs(winList) do
      local r, nextCmd, script = w.r, nil, false
      for _, c in ipairs(cmds) do
        if not nextCmd and c.ent == r.ent and c.f >= r.f then nextCmd = c end
      end
      for _, q in ipairs(execs) do
        if q.kind == "ExecMonsterAction" and q.ent == r.ent and q.f >= r.f
           and (nextCmd == nil or q.f <= nextCmd.f) then script = true end
      end
      local ok = nextCmd ~= nil and nextCmd.cmd == 0x12 and nextCmd.tk ~= 0
                 and nextCmd.f == r.f and not script
      if ok then matched = matched + 1 end
      if w.g.startFrame == won.startFrame then
        wonWin = wonWin + 1
        if ok then wonMatched = wonMatched + 1 end
      end
      H.log(string.format("  window f%d ent=$%02X (attempt %d): next dispatch "
        .. "%s%s -- %s", r.f, r.ent, w.g.n,
        nextCmd and string.format("f%d cmd=$%02X timer=%d", nextCmd.f,
          nextCmd.cmd, nextCmd.tk) or "none",
        script and ", an AI script turn first" or "",
        ok and "consumed" or "NOT CONSUMED"))
    end
    H.log(string.format("#291's windows: %d in all rungs, %d consumed; the "
      .. "counting attempt's %d, %d consumed", #winList, matched, wonWin,
      wonMatched))
    H.assertEq(matched, #winList, "every window, in every rung, was consumed "
      .. "at ExecAction: the monster's next dispatch was $12 (CmdNoEffect) "
      .. "with its timer running, in the same frame, and no AI script ran")
    H.assertEq(wonWin >= 1 and wonMatched == wonWin, true,
      "the counting attempt's own trace holds #291's window, consumed")
    -- what became of each window's monster: its next turn with the timer
    -- down (ExecAction, then a real dispatch).  Logged, not asserted: the
    -- fight often ends before a consumed monster's break does
    for _, w in ipairs(winList) do
      local r = w.r
      do
        local nextTurn, nextCmd = nil, nil
        for _, q in ipairs(execs) do
          if not nextTurn and q.kind == "ExecAction" and q.ent == r.ent
             and q.f > r.f and q.tk == 0 then nextTurn = q.f end
        end
        for _, c in ipairs(cmds) do
          if not nextCmd and c.ent == r.ent and c.f > r.f and c.tk == 0 then
            nextCmd = c
          end
        end
        H.log(string.format("  window f%d ent=$%02X: next turn with the timer "
          .. "down %s, next dispatch %s", r.f, r.ent,
          nextTurn and ("f" .. nextTurn) or "none before the log ends",
          nextCmd and string.format("f%d cmd=$%02X", nextCmd.f, nextCmd.cmd)
            or "none before the log ends"))
      end
    end
    -- #291.  This count was once bounded at <= 3 and called load-bearing:
    -- #85's two attempts (a break-time queue purge, a skipped queue add)
    -- were reverted when KEFKA at Narshe (battle 57) did not end on some
    -- timeline, and both left the monster's command list standing.  A turn
    -- consumed at ExecAction runs vanilla's removed-action path to its end
    -- instead (Ot6BrokenTurn), so the channel closes; battle_kefka is the
    -- guard that battle 57 still ends.
    H.assertEq(byKind.ExecMonsterAction or 0, 0,
      "no Broken monster ran its AI script: a turn it queued before it broke "
      .. "was consumed at ExecAction (#291)")
  end),
})
