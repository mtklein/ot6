-- @suite slow
-- battle_cointoss.lua -- SETZER's Coin Toss (#319, kits.md "Setzer"): the
-- Slot row's table, and its second row thrown twice, unboosted and at 1 BP.
--
-- Played, not staged: Continue the wor-tomb-v1 battery (CELES, SABIN,
-- EDGAR and SETZER on Darill's Tomb's B3 save point; SETZER back in the
-- World of Ruin, so his Jackpot is learned), walk the east room into
-- random battles (field group 151: a Mad Oscar; a Mad Oscar and an Exoray;
-- a PowerDemon and two Exorays), and play SETZER's turns through the real
-- menu (H.setzerBattle) in the battles that deal a crowd -- two or more
-- monsters, one weak to the coins' class by its row in the ROM (Ranged,
-- #566: the Exorays and the PowerDemon; special, the PowerDemon alone, under
-- four classes) -- so a toss splits across bodies and chips
-- the ranged-weak one, asserted (coverage), since a lone Mad Oscar dealt
-- first had quietly stopped both from running.  Any other battle is fought
-- out by the route's fight driver and followed by field care
-- (H.setzerCrowdBattles).  The budget is decoded from the room's pool and
-- the ROM's class rows: the most encounters any encounter-counter state
-- needs to the next crowd (H.setzerCrowdBudget logs it and fails by name
-- when the room deals none), per crowd the throws need -- at most two, since each crowd
-- battle gives at least one throw.  Every other assertion is derived from
-- the battle's own state.
--
-- What it holds, per throw (the action's own edges: Ot6SetzerExec's entry
-- and SETZER's Ot6ActionEnd):
--   * the table: Slot $5C, Coin Toss $59, Hired Help $5A, Jackpot $5B down
--     the left column, Jackpot priced 99 MP and the rest unpriced, Coin
--     Toss targeting the enemy side ($6A, GP Rain's), mode 4;
--   * the tosses: 1 + boost of them (the boost buys tosses, owner
--     2026-10-02), one pass of the action each, each that finds a body
--     paying level x 30 (TakeGil), none past the last standing body, and
--     the purse falling by exactly those;
--   * no MP; the bank: +1 unboosted, -1 at 1 BP;
--   * every toss replayed from the opening state (H.setzerReplay): twice
--     its gil over the bodies it hit, each share halved while shields hold,
--     doubled once Broken (a toss's own chip can break it), capped at 9,999
--     and the HP; the class Ranged ($08: the coins', #566; special under four classes) on every hit, a shield off a
--     ranged-weak body that stood shielded and unbroken -- held against
--     every body's HP and shields at the end.
-- It tests the toss, not whether four characters live through the room, so two
-- dangers of the room are staged away (DECLARED, tools/state_write_waivers.txt):
--   * SETZER cannot be made a Zombie or Muddled while a battle is up (the two bits of
--     $331C, what can land on him).  Between his confirm and his throw either one
--     makes the engine turn the toss on his own side (below), and as a Zombie he
--     fights them: on one draw in fifteen (v0.60, the same battle key won a frame
--     later on v0.59) he killed the party;
--   * the party's HP is put back at each frame's start, whoever still has some.
-- The enemies' HP, the gil and the chips are the battle's own.
-- Mutants (configure.py), each red at its own assertion: coinrate (a toss at level
-- x 31), coinclass (the coins a Dagger's class), cointhrows (the boost buys no toss).
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local taken                                -- frames SETZER was one of them all the same: none

-- the draw this suite needs (kit-setzer round 4: a lone Mad Oscar had
-- crept in, and the split across bodies and the ranged chip stopped
-- running): at least one toss over two or more bodies, and at least one
-- chip on a ranged-weak body
local function coverage(all, tag)
  local split, chip = 0, 0
  for _, ps in ipairs(all) do
    for _, p in ipairs(ps) do
      if #p.hits >= 2 then split = split + 1 end
      for _, h in ipairs(p.hits) do if h.chip then chip = chip + 1 end end
    end
  end
  H.log(string.format("[%s] coverage: %d toss(es) split over two or more bodies, %d ranged chip(s)", tag, split, chip))
  H.assertEq(split > 0, true, tag .. ": a toss split across two or more bodies (the draw deals a crowd)")
  H.assertEq(chip > 0, true, tag .. ": a toss chipped a ranged-weak body")
end

local SETZER, NOT_HIS = 9, 0x2002          -- status 1 bit 1, Zombie; status 2 bit 5, Muddle
emu.addEventCallback(function()
  if not H.battleActive() then return end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, H.readWord(0x3C1C + 2 * s)) end
    if H.readByte(0x3ED8 + 2 * s) == SETZER then
      H.writeWord(0x331C + 2 * s, H.readWord(0x331C + 2 * s) & ~NOT_HIS & 0xFFFF)
      if H.readWord(0x3EE4 + 2 * s) & NOT_HIS ~= 0 then taken = (taken or 0) + 1 end
    end
  end
end, emu.eventType.startFrame)

local COIN = 0x59
local RANGED = 0x08     -- OT6_RANGED: the coins' class (OT6_CLS_COIN; special $08 until #566)

local function checkList(l)
  local want = { [0] = 0x5C, 0x59, 0x5A, 0x5B, 0xFF, 0xFF, 0xFF, 0xFF }   -- one entry per row since #573
  for i = 0, 7 do
    H.assertEq(l.ids[i], want[i], string.format("the table's cell %d", i))
  end
  H.assertEq(l.mode, 4, "the Tools shell is in setzer mode ($6168 = 4)")
  H.assertEq(l.qty[3], 99, "Jackpot is priced at 99 MP")
  H.assertEq(l.qty[1] + l.qty[2], 0, "Coin Toss and Hired Help are priced at no MP")
  H.assertEq(l.flags[1], 0x6A, "Coin Toss targets the enemy side (GP Rain's $6A)")
  H.assertEq(l.flags[2], 0x43, "Hired Help targets one enemy ($43)")
end

-- A Zombie on the party side does not move SETZER's aim; SETZER Zombied
-- or Muddled himself does (#433, vanilla: InitPlayerAction clears a queued
-- action's targets when its actor's status changed after his confirm, and
-- Retarget aims a Zombie's multi-target row at both sides, one kept at
-- random -- the wor-tomb-v1 draw that sent a toss onto CELES, SABIN and
-- EDGAR, build/attempts/wt/v031-robust/433/).  H.setzerBattle sets such a
-- row aside and plays the plan entry again, and its care cures a Zombied
-- ally with a Revivify before SETZER's next throw; every throw checked
-- below ran on SETZER's own aim.
local function checkThrow(r, i)
  return H.setzerCheckCoins(r, i, 30, function() return RANGED end, "cointoss")
end

local WANT = { { row = COIN, boost = 1 }, { row = COIN, boost = 0 } }
local function crowdWalk(tag, want)
  return H.setzerCrowdBattles({
    tag = tag, want = want, wps = { { 124, 26 }, { 120, 11 } },
    setzerOpts = { onList = checkList, shot = "cointoss_table" },
    check = function(rec, i)
      H.assertEq(rec.row, COIN, string.format("record %d is a Coin Toss", i))
      H.assertEq(rec.boost, want[i].boost, string.format("record %d ran at its planned boost", i))
      return checkThrow(rec, i)
    end,
  })
end
local walk, S = crowdWalk("cointoss", WANT)
-- A crowd is chosen as it opens (two or more bodies, one ranged-weak and
-- shielded), and the ranged-weak body can be dead before SETZER's first
-- toss: the v0.33 qualification's wor-tomb-v1 draw Zombied him three times
-- in crowd battle 1 while the others fought, and both his tosses found it
-- at 0 HP ("slot 0: HP 0 -> 0, shields 3 -> 3"; build/attempts/wt/
-- v033-wor-gau/q1).  Such a draw gives no chip to count, so up to two more
-- crowds are taken, one Coin Toss each, until a toss chips one; the
-- coverage below then holds over every toss played.
local EXTRA = 2
local extras = {}
for e = 1, EXTRA do
  local w, s2 = crowdWalk("cointoss extra " .. e, { { row = COIN, boost = 0 } })
  extras[e] = { walk = w, S = s2 }
end
local function chips(alls)
  local n = 0
  for _, all in ipairs(alls) do
    for _, ps in ipairs(all) do
      for _, p in ipairs(ps) do for _, h in ipairs(p.hits) do if h.chip then n = n + 1 end end end
    end
  end
  return n
end
local function played()
  local alls = { S.all }
  for _, x in ipairs(extras) do if #x.S.done > 0 then alls[#alls + 1] = x.S.all end end
  return alls
end
local extraSteps = {}
for e = 1, EXTRA do
  extraSteps[#extraSteps + 1] = H.cond(function() return chips(played()) == 0 end, {
    H.call(function()
      H.log(string.format("[cointoss] no toss so far chipped a ranged-weak body (the crowd's died before SETZER's "
        .. "tosses reached it): crowd %d more, one Coin Toss", e))
    end),
    extras[e].walk,
  }, {})
end

H.run({ maxFrames = 1200000 }, {
  H.bootCheckpoint("wor-tomb-v1"),
  H.call(function()
    H.assertEq(H.kitClass("coin"), RANGED, "the coins' class is Ranged (Ot6KitClassTbl +1)")
  end),
  walk,
  H.cond(function() return true end, extraSteps),
  H.call(function()
    H.assertEq(#S.done, #WANT, "two Coin Tosses resolved")
    local all = {}
    for _, a in ipairs(played()) do for _, r in ipairs(a) do all[#all + 1] = r end end
    coverage(all, "cointoss")
    H.assertEq(taken, nil, "control: SETZER was never a Zombie nor Muddled (frames)")
    H.log(string.format("[cointoss] PASSED: %d throws over %d battle(s), %d of them crowds", #S.done, S.battles,
      S.crowds))
  end),
})
