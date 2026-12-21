-- @suite slow
-- battle_setzergrey.lua -- SETZER's gil rows grey and refuse what the purse
-- cannot pay (#319, kits.md "Setzer"; Ot6SetzerRowGrey, read by the row's
-- colour and by Ot6KitConfirmMP's refusal alike).
--
-- One declared unit-test expedient (tools/state_write_waivers.txt): the
-- party's gil is written to PURSE before the walk, because the battery
-- carries a quarter of a million and no route shop empties it on cue.
-- Everything after is played: Continue the wor-tomb-v1 battery (SETZER L31),
-- care to full and SETZER in the party's widest guard (H.guardOn: the
-- room's bodies Zombie him, and a Zombied SETZER takes no command while the
-- others Defend for his plan; v0.38's wor-tomb-v1 wiped here,
-- build/attempts/wt/v038-tomb-suites/),
-- walk Darill's Tomb's east room into a random battle, and play SETZER's
-- table through the real menu (H.setzerBattle): two Defends first (the
-- bank to 3), then the steps.  A boost buys one more throw or hire at the
-- same price (Ot6CoinTotal: one, two, three or four of them), and at L31 a
-- throw is 930 gil and a hire 1,550, so with 2,000 in the purse:
--   1. Coin Toss at 3 BP (four throws, 3,720): refused, the list stays up;
--   2. Coin Toss at 2 BP (three, 2,790): refused;
--   3. Hired Help at 1 BP (two hires, 3,100): refused;
--   4. Coin Toss at 1 BP (two, 1,860): taken -- the purse falls to 140;
--   5. Coin Toss unboosted: its expectation is derived from the purse step
--      4 actually left -- 140 (930 > 140): refused; or, when step 4's first
--      throw fells the last body and the second pays nothing, 1,070: taken
--      in the next battle, and the purse falls to 140.
-- A refusal is asked at the boost its row was picked at: when the others
-- fell the last body while SETZER pressed it, the fight's end took that
-- boost back (Ot6FightOver) and the row re-greyed at 0 BP, which the purse
-- pays; H.setzerBattle then leaves the step unsettled (it asserts that only
-- the fight's end moved the boost) and the next battle plays it (seed shift
-- 52 before: step 2's confirm reached target select at f8720,
-- build/attempts/wt/v064-setzergrey/).
-- The prices are derived from the battle's own level, so the arithmetic is
-- asserted rather than assumed; a battle that ends before all five is
-- followed by another (two Defends again first), at most four -- including
-- a battle that ends before SETZER's table opens (the route's levels and
-- the foe's draw decide how long a fight lasts; v0.32's chain ended the
-- first one at the second Defend).
-- Negative controls (build/attempts/wt/kit-setzer/): a grey that ignores
-- the purse takes step 1; Ot6CoinTotal's four-pass arm priced as two
-- throws (1,860) takes step 1, its three-pass arm priced as two takes
-- step 2.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local COIN, HIRE = 0x59, 0x5A
local PURSE = 2000

-- the party's gil (3 bytes at $1860): the one declared expedient
local function setPurse(v)
  H.writeWord(0x1860, v % 0x10000)
  H.writeByte(0x1862, v // 0x10000)
end

local function walkToBattle()
  local wp = 1
  local WPS = { { 124, 26 }, { 120, 11 } }
  return H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.navTo(function() return WPS[wp][1] end, function() return WPS[wp][2] end,
      { maxFrames = 8000, arrive = function() return H.battleLoadStarted() end }),
    H.call(function() wp = wp % #WPS + 1 end),
  }, "a random battle in the east room")
end

local WANT = {
  { row = COIN, boost = 3, refused = true },
  { row = COIN, boost = 2, refused = true },
  { row = HIRE, boost = 1, refused = true },
  { row = COIN, boost = 1 },
  { row = COIN, boost = 0, refused = true },
}
local DEFENDS = 2
local k, battles, took = 1, 0, {}
local plan

H.kitListWatch()     -- #573: the one-column kit window's layout, every frame it rests open
H.run({ maxFrames = 200000 }, {
  H.bootCheckpoint("wor-tomb-v1"),
  -- SETZER has to take every turn the plan needs, and the room's bodies
  -- Zombie him (route-wor-falcon.md section 1, item 5): the party, cared to
  -- full, hands him its widest guard before the walk
  H.fieldCare({ threshold = 1.0, tag = "before the walk" }),
  H.guardOn(9, "SETZER", 0x02, 0x20, { threats = H.ARC_THREATS["wor-falcon"], tag = "SETZER's guard" }),
  H.call(function()
    setPurse(PURSE)
    local lv = H.readByte(0x1600 + 37 * 9 + 8)
    H.log(string.format("[grey] SETZER L%d; the purse set to %d (declared expedient)", lv, PURSE))
    H.assertEq(lv * 30 * 4 > PURSE and lv * 30 * 3 > PURSE and lv * 50 * 2 > PURSE and lv * 30 * 2 <= PURSE
      and PURSE - lv * 30 * 2 < lv * 30 and lv * 30 * 2 <= PURSE, true,
      string.format("L%d prices put the five steps where this suite says (throw %d, hire %d)", lv, lv * 30, lv * 50))
  end),
  H.driveUntil(function() return k > #WANT end, 160000, {
    H.call(function()
      battles = battles + 1
      H.assertEq(battles <= 4, true, "the five steps within four battles")
      plan = {}
      for _ = 1, DEFENDS do plan[#plan + 1] = { row = "defend" } end
      for i = k, #WANT do
        local c = {}
        for kk, v in pairs(WANT[i]) do c[kk] = v end
        plan[#plan + 1] = c
      end
    end),
    H.call(function()
      -- A battle that ended before the step it was for still paid out its
      -- gil, so the purse a later battle opens with is no longer the one
      -- the steps are priced against.  The same declared expedient puts it
      -- back: PURSE before step 4 takes it, and what step 4 left (the
      -- purse step 5's expectation was derived from) after.
      local want = k <= 4 and PURSE or took[#took].gil1
      local have = H.readWord(0x1860) + 0x10000 * H.readByte(0x1862)
      H.log(string.format("[grey] battle %d (step %d next): the purse is %d, put back to %d (declared expedient)",
        battles, k, have, want))
      setPurse(want)
    end),
    -- field care to full before each battle: the party Defends while
    -- SETZER plays, so a battle the table does not end wears it down, and
    -- a person heals before walking into the next (the economizer branch's
    -- qualification: the second battle opened with e0 down and e1-e3 at
    -- 54, 112 and 65 HP, and wiped)
    H.fieldCare({ threshold = 1.0, tag = "before the battle" }),
    walkToBattle(),
    (function()
      local step
      return { tick = function()
        -- untilPlanDone: the battle's step ends once its last row is spent
        -- (a taken row run), not only when the fight does; what the others
        -- meet after that is no part of the claim (eight encounters fled
        -- first, the formation's Power Demon came on after its three
        -- bodies fell and outlasted the 40,000 frames, after all five steps
        -- had settled: build/attempts/wt/v064-setzergrey/sweep-try1/)
        step = step or H.setzerBattle(plan, { shot = "grey_table", untilPlanDone = true })
        local r = step:tick()
        if r == "done" then
          -- step 1 is the first battle's first entry, and SETZER's first
          -- turn reaches it: its refusal is asserted here, by name (and
          -- H.setzerBattle fails at once if a refused entry's confirm goes
          -- through to target select)
          -- The refusal can only be asserted once SETZER's table opened this
          -- battle: a fight that ends under the two Defends (the party can
          -- clear it first when the route left it strong or the foes weak)
          -- never reaches step 1, and the next battle takes its place.
          -- So can one that ends while the refusal is being pressed: the
          -- entry needs four A presses with the list still up to settle (a
          -- confirm that went through would have reached target select,
          -- which H.setzerBattle refuses at once), and the v0.33
          -- qualification's wor-tomb-v1 draw ended battle 1 after two
          -- (the others killed the crowd while SETZER sat in the list:
          -- "[refused] f7934 ... the confirm buzzed", then "no monster stands"
          -- at f7980; build/attempts/wt/v033-wor-gau/q1).
          local opened = #(H.vars.setzerList or {}) > 0
          local p1 = plan[DEFENDS + 1]
          local unsettled = k == 1 and opened and not p1.refusedSeen and ((p1.presses or 0) <= 3 or p1.boostGone)
          H.log(string.format("[grey] battle %d: SETZER's table %s (%d list opening(s))%s", battles,
            opened and "opened" or "never opened -- the fight ended under the Defends", #(H.vars.setzerList or {}),
            unsettled and string.format("; the fight ended %d A press(es) into step 1's refusal, before it settled",
              p1.presses or 0) or ""))
          if k == 1 and opened and not unsettled then
            H.assertEq(plan[DEFENDS + 1].refusedSeen == true, true, string.format("step 1: Coin Toss at 3 BP (four "
              .. "throws, %d) with %d in the purse is refused at the list", 4 * H.readByte(0x1600 + 37 * 9 + 8) * 30,
              PURSE))
          end
          -- the steps this battle settled, in order
          local n, ti = 0, 0
          for _, p in ipairs(plan) do
            if p.row == "defend" then
              -- the bank's Defends, not steps
            elseif p.refused then
              if not p.refusedSeen then
                if p.boostGone then
                  H.log(string.format("[grey] battle %d: step %d (row $%02X at %d BP) left unsettled: the fight was "
                    .. "decided with it in the list, which took its boost back; the next battle plays it", battles, k,
                    p.row, p.boost))
                end
                break
              end
              H.log(string.format("[grey] step %d: row $%02X at %d BP refused at the list", k, p.row, p.boost))
            else
              local rec = H.vars.setzer[ti + 1]
              if rec == nil then break end
              ti = ti + 1
              took[#took + 1] = rec
              H.log(string.format("[grey] step %d: row $%02X at %d BP taken, purse %d -> %d", k, p.row, p.boost,
                rec.gil0, rec.gil1))
              if k == 4 then
                -- step 5's expectation, from the purse step 4 left
                WANT[5].refused = rec.gil1 < rec.level * 30 or nil
                H.log(string.format("[grey] step 4 left %d in the purse: step 5 (one throw, %d) is %s", rec.gil1,
                  rec.level * 30, WANT[5].refused and "refused" or "taken"))
                for _, q in ipairs(plan) do
                  if q.row == COIN and q.boost == 0 then q.refused = WANT[5].refused end
                end
              end
            end
            if p.row ~= "defend" then k, n = k + 1, n + 1 end
          end
          step = nil
        end
        return r
      end, reset = function() step = nil end }
    end)(),
  }, "the five steps settle"),
  H.call(function()
    local r = took[1]
    H.assertEq(r ~= nil and r.row, COIN, "step 4's taken row is Coin Toss")
    H.assertEq(r.gil0, PURSE, "with the whole purse in hand")
    H.assertEq(r.boost, 1, "at 1 BP")
    H.assertEq(#r.costs >= 1 and #r.costs <= 2, true,
      "one or two throws paid (two, unless the first felled the last body)")
    H.assertEq(r.gil0 - r.gil1, r.level * 30 * #r.costs, string.format("it took %d throw(s)' gil", #r.costs))
    -- #589: the price the side window showed for that row and boost is what its two throws take
    local shown = (H.kitList.gil or {})["59/1"]
    H.log(string.format("[grey] the side window's price for Coin Toss at 1 BP: %s GP; %d throw(s) took %d", tostring(shown),
      #r.costs, r.gil0 - r.gil1))
    H.assertEq(shown ~= nil and shown * #r.costs // 2, r.gil0 - r.gil1, "the screen's price is what was charged, a throw "
      .. "for each half of it")
    local want5 = r.gil1 >= r.level * 30
    H.assertEq(#took, want5 and 2 or 1, string.format("step 4 left %d: step 5 (%d) %s", r.gil1, r.level * 30,
      want5 and "is taken too" or "is refused, so one row was taken"))
    if want5 then
      local r5 = took[2]
      H.assertEq(r5.row == COIN and r5.boost == 0, true, "step 5 is Coin Toss unboosted")
      H.assertEq(r5.gil0, r.gil1, "with what step 4 left")
      H.assertEq(r5.gil0 - r5.gil1, r5.level * 30, "one throw's gil")
    end
    H.log("[grey] PASSED: a row the purse cannot pay at the pending boost is refused; one it can is taken")
  end),
})
