-- @suite
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_laterhits.lua -- the hit that breaks lands shielded; the later hits of the same action land Broken.
--
-- DESIGN.md "Shielded resistance" (#542): a hit is judged on the body before it, so the hit that takes a monster's
-- last shield lands as a shielded hit, halved (Ot6ShieldedDmg, through its OT6_HITBRK mark) and not doubled
-- (Ot6BrokenDmg clears the mark); the x2 starts with the next hit, the later hits of the same action included.
-- A weapon type the body is weak to chips and adds no damage.  (Written for #571's trial of Octopath's numbers;
-- restated for v0.53's, which the owner kept, 2026-11-30.)
--
-- Continues wor-gau-v1 (SABIN, GAU, TERRA and CELES by Duncan's house), paces two world tiles into a random
-- battle, and plays SABIN's Fight at 1 BP through the real menu (H.kitBattle; the others Defend): his bare fists
-- land two swings (H.fightHits(1, 1)).  Staged, declared (tools/state_write_waivers.txt), as the battle opens:
-- every standing monster at one shield, unbroken, every weapon type a key ($3E9C row $3F) and 9,999 HP, so the
-- first swing breaks its body and the body outlives the second -- no body the route deals breaks inside one
-- Fight and stands for the next swing.
--
-- Asserted on SABIN's volley (H.dmgWatch, every hit of the battle against the library's rule):
--   1. no hit of the battle broke the rule (the first that did names its rule);
--   2. the swing that broke the body: half its amount (the type key adds nothing; no x2) ("RULE breaking-hit");
--   3. the swing after it, in the same action, on the same body: x2 ("RULE broken-x2").
-- Mutants: brk2x (Ot6BrokenDmg's mark test `and OT6_HITBRK` made `and #$00`: the breaking hit doubled) red at
-- "RULE breaking-hit"; nobrk (Ot6BrokenDmg's asl/rol four nops: no Broken x2) red at "RULE broken-x2".
local H = dofile("tools/tests/lib/ot6.lua")

local SABIN = 0x05
local watch, volley, staged = nil, nil, false
local A, B = nil, nil
local function pace(what)
  return H.seqStep({
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 3000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, what),
    H.waitUntil(function() return H.battleActive() end, 1200, what .. ": the battle is up", 2),
  })
end
local function sabinSeat()
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == SABIN then return s end end
end
local function findVolley()
  local seat = sabinSeat()
  local hs = {}
  for _, h in ipairs(watch.hits) do if not h.char and h.x == seat * 2 then hs[#hs + 1] = h end end
  for i = 1, #hs - 1 do
    if hs[i].broke and hs[i + 1].slot == hs[i].slot and hs[i + 1].brk and hs[i + 1].f - hs[i].f <= 2 then
      return { hs[i], hs[i + 1] }
    end
  end
  return nil
end

local plan = { { who = SABIN, cmd = 0x00, boost = 1 } }

H.run({ maxFrames = 200000 }, {
  H.bootCheckpoint("wor-gau-v1"),
  H.call(function()
    H.assertEq(H.readByte(0x1850 + SABIN) & 7, 1, "SABIN is seated (party 1)")
    H.assertEq(H.worldMode(), true, "on the World of Ruin map")
    local x, y = H.worldX(), H.worldY()
    A = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if B == nil and H.worldPassable(x + d[1], y + d[2]) then B = { x + d[1], y + d[2] } end
    end
    H.assertEq(B ~= nil, true, "a passable tile beside the party")
    watch = H.dmgWatch({ tag = "laterhits" })
  end),
  pace("a random battle by Duncan's house"),
  H.waitFrames(60),
  H.call(function()
    -- the declared staging: every standing monster at one shield, unbroken, every type a key, 9,999 HP
    local n = 0
    for m = 0, 5 do
      local y = 8 + m * 2
      if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BF4 + y) > 0 then
        H.writeByte(0x3E38 + y, 1)
        H.writeByte(0x3E88 + y, 0)
        H.writeByte(0x3E9C + y, 0x3F)
        H.writeWord(0x3BF4 + y, 9999)
        n = n + 1
      end
    end
    staged = true
    H.assertEq(n >= 1, true, "a monster stands to stage")
    H.assertEq(H.fightHits(1, 1), 2, "a 1-BP Fight with one armed hand (or bare fists) lands two swings")
    H.log(string.format("[laterhits] %d monster(s) staged; SABIN in seat %d Fights at 1 BP", n, sabinSeat()))
  end),
  H.kitBattle(plan, { untilPlanDone = true, idle = "defend", maxFrames = 20000,
    -- (or a hit off the rule: the brk2x mutant's mark is never cleared inside the action, so no later swing reads
    -- Broken and no volley forms; the battle stops at the first bad hit and the watch names its rule)
    planDone = function() return findVolley() ~= nil or #watch.bad > 0 end }),
  H.call(function()
    H.setPad({})
    volley = findVolley()
    watch.check("the battle")
    H.assertEq(volley ~= nil, true, "SABIN's Fight broke a body with its first swing and landed its second on it")
    local b, l = volley[1], volley[2]
    H.log(string.format("[laterhits] MEASURED: one Fight's swings on slot %d: the breaking swing %d -> %d (x%.3f), the "
      .. "swing after it on the Broken body %d -> %d (x%.3f)", b.slot, b.din, b.dout, b.din > 0 and b.dout / b.din or 0,
      l.din, l.dout, l.din > 0 and l.dout / l.din or 0))
    H.assertEq(b.dout, b.din // 2, "RULE breaking-hit: the swing that breaks lands shielded: halved, the type key "
      .. "adding nothing, no x2")
    H.assertEq(l.dout, math.min(l.din * 2, 0xFFFF), "RULE broken-x2: the later swing of the same action lands on the "
      .. "body Broken: x2")
    H.log("[laterhits] " .. watch.summary())
  end),
  H.kitBattle({}, {}),
  H.call(function() H.log("[laterhits] PASS") end),
})
