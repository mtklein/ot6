-- @suite savestate=battle_entry
-- seed_reroll.lua -- the segment runner's first-battle duplicate check (#208).
--
-- A retry is only worth an attempt if it fights something other than the
-- attempt it replaces.  fc_landing's shifts 0..32 all fought one first
-- battle (the idle was swallowed by a walk and a load that ran on the
-- game's own clock), so v0.17's retries there re-lost a known loss.  The
-- runner now records every attempt's first battle at InitBattle's seed
-- store and re-rolls a replay whose first battle repeats an earlier
-- attempt's, at an untried shift, without spending an attempt.
--
-- The duplicate is a measured one, not a forced one.  This fixture's first
-- battle comes on the game's own clock in 4-frame steps, so most shifts are
-- absorbed; `OT6_SHIFT_PROBE=1 sh tools/tests/run.sh tools/tests/seed_reroll.lua`
-- (v0.46, 2026-11-15, after the power-on clears moved battle_entry)
-- logged `[seedprobe] 60 shift(s) sampled, 15 distinct first battle(s)`,
-- with shift 1 (and 58, 59) on shift 0's key (be80) and shifts 2..5 on be90
-- (build/attempts/wt/v046-land/replay1/seed_probe.log; until then shifts
-- 26..29 were on shift 0's be7C).  v0.49's ROM moved it back: the probe
-- logged `[seedprobe] 60 shift(s) sampled, 8 distinct first battle(s)`, shift
-- 0 on be7C with shifts 26..29 and 55..58, shift 1 on be8C
-- (build/attempts/wt/v049-land/lab/seed_probe.log.gz).  v0.58's is v0.46's again
-- (shifts 1, 58 and 59 on shift 0's be80: build/attempts/wt/v058-rc/repairs/
-- seed_probe.log).  Shift 58 repeats shift 0 in all three, so seedGap = 58
-- puts attempt 2 on attempt 1's first battle.  Attempt 1 raises a `nopath`-shaped message once its
-- battle is up (a message, as segment_retry.lua injects, because the
-- classifier reads messages).  Attempt 2 at shift 58 must be re-rolled at
-- its seed store (to shift 65 today); the re-run attempt 2 then asserts exactly
-- one re-roll, a first battle different from attempt 1's, and three body
-- runs.  A healthy tree reads PASS attempts=2/3.  If shift 58 stops
-- reproducing attempt 1's battle (a changed fixture or walk), the
-- rerollCount assert says so rather than passing vacuously: re-measure
-- with the probe line above and pick a shift from its duplicates.
--
-- Shift 0 only, by design: the ladder above is the runner's own (attempt 2
-- at shift 58), so a run started at another OT6_SEED_SHIFT rebases it and
-- the duplicate is not there to re-roll.  A draw sweep (OT6_SEED_SHIFT or K
-- encounters used up) skips this suite; v036-fragile's shifts 7 and 13
-- failed on that rebased ladder, not on a ROM draw
-- (build/attempts/wt/v036-fragile/results.md).
local H = dofile("tools/tests/lib/ot6.lua")

local STATE = "build/states/battle_entry.mss.lua"
_G.SEED_REROLL_RUNS = (_G.SEED_REROLL_RUNS or 0) + 1
local run = _G.SEED_REROLL_RUNS
local attempt = #H.attemptFailures() + 1

H.run({ maxFrames = 20000, retries = 3, seedGap = 58, watchdog = false }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.enterEncounter(),
  H.call(function()
    local fb = H.firstBattle()
    H.assertEq(fb ~= nil, true, "the first battle was recorded at the seed store")
    H.log(string.format("[seed_reroll] attempt %d (body run %d): first battle "
      .. "shift %d $021e=%d key %s, re-rolls %d", attempt, run, fb.shift,
      fb.phase, fb.key, H.rerollCount()))
    if attempt == 1 then
      error("navTo: no path (1,1)->(2,2) -- injected by seed_reroll.lua once "
        .. "the first battle (key " .. fb.key .. ") was up", 0)
    end
    local prev = H.earlierFirstBattles()[1]
    H.assertEq(prev ~= nil and prev.key ~= nil, true,
      "attempt 1's first battle is on record")
    H.assertEq(H.rerollCount(), 1,
      "attempt 2 at shift 58 fought attempt 1's first battle and was re-rolled once")
    H.assertEq(run, 3, "the body ran three times: attempt 1, attempt 2 at shift "
      .. "58 (re-rolled at its seed store), attempt 2 at the re-rolled shift")
    H.assertEq(fb.key ~= prev.key, true,
      "the re-rolled attempt fights a different first battle")
    H.log("[seed_reroll] a retry that repeated attempt 1's first battle was "
      .. "re-rolled onto a different one")
  end),
})
