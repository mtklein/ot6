-- @suite slow
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_retort.lua -- what Retort's stance pays for: its counter, and nothing
-- the player picks.
--
-- docs/PLAYING.md: Retort is a counter stance for 2 points and 10 MP; every
-- SwdTech pays its own MP.  The counter is queued by the engine (CheckRetal)
-- through the same pricing a pick takes, so its price is taken off there
-- (Ot6RiposteFree).  A pick made on the very next turn is priced while the
-- stance still stands ($3E4C bit 0: the menu opens at a full gauge, and
-- QueueAction ends the stance only when the picked action comes up), so a rule
-- that read the stance gave that tech away: Retort, then Cleave for 0 MP
-- (build/attempts/review-v065-abilityfix/f1menu_s0.log).  battle_swdtech never
-- met it: CYAN Defends there between his techs.
--
-- Played (one declared staging, state_write_waivers.txt: a SwordBreaker in the
-- bag when the line has none, battle_gogokits'): Continue wor-colosseum-v1
-- beside the Falcon by Maranda, seat GOGO, CYAN, CELES and TERRA in the cabin,
-- the SwordBreaker (a SwdTech weapon) in GOGO's hand, land again, set CYAN's
-- three rows to Dispatch / Retort / Cleave on his Skills page and GOGO's
-- commands to hold SwdTech, and lap random battles.  In each, through the real
-- menus (H.kitBattle), with the bank for both techs filled first and nothing
-- picked between them, for CYAN and then for GOGO:
--   Retort, then Cleave on the next turn;
--   Retort, then Retort on the next turn.
-- A pair whose stance an enemy's hit spent before the second pick (the counter
-- ends it) is not the case and is played again.
--   RULE pick: every SwdTech picked from a window is queued at its own price;
--   RULE pay: and the second tech of a pair, queued with the stance standing,
--     takes that MP from the pool (Cleave 99, Retort 10);
--   RULE riposte: every counter is queued free, and at least one is seen (the
--     pairs go round again until an enemy's hit has drawn it).
-- v0.64's ROM is red at "RULE riposte" (10 MP each), v0.65's first cut
-- (96854cedd) at "RULE pick" (0 MP).  Mutant stancefree (the SwdTech arm prices
-- by the stance bit, that cut's rule) is red at "RULE pick"; mutant ripostecost
-- (Ot6RiposteFree an rtl) at "RULE riposte".
local H = dofile("tools/tests/lib/ot6.lua")

local TERRA, CYAN, CELES, GOGO = 0x00, 0x02, 0x06, 0x0C
local NAMES = { [TERRA] = "TERRA", [CYAN] = "CYAN", [CELES] = "CELES", [GOGO] = "GOGO" }
local CMD = { STEAL = 0x05, SWDTECH = 0x07, BLITZ = 0x0A, MIMIC = 0x12 }
local TECH = { [0] = "Dispatch", "Retort", "Slash", "Quadra Slam", "Empowerer", "Stunner", "Quadra Slice", "Cleave" }
local PRICE = { [0] = 4, 10, 13, 16, 18, 28, 50, 99 }       -- docs/PLAYING.md
local RETORT, CLEAVE = 1, 7
local LOAD = { 0, RETORT, CLEAVE }                          -- the 1-, 2- and 3-point rows
local POINTS = { [0] = 1, [RETORT] = 2, [CLEAVE] = 3 }
local LEARNED, LOADOUT = 0x1CF7, 0x1E1D
local ZMENUSTATE, ZCURSOR, ZCURSORY, ZCHARID = 0x26, 0x4B, 0x4E, 0x69
local ST_MAIN, ST_CHAR, ST_SKILLS, ST_LOADOUT = 0x05, 0x06, 0x0A, 0x7B
local SWORDBREAKER = 0x07
local LANDING = { 69, 183 }                                 -- the Falcon's tile by Maranda (wor-colosseum-v1's)
local MAX_BATTLES, MAX_TRIES = 40, 40
local DANGER = 1 / 3
local FIGHT = {}
H.NAV_REFIRE_HOLD = true

local K = H.worLegKit({ fight = FIGHT, names = NAMES })
local regroup, liftOff, say = K.regroup, K.liftOff, K.say

local function hx(t)
  local s = {}
  for _, v in ipairs(t) do s[#s + 1] = string.format("%02X", v) end
  return table.concat(s, " ")
end
local function word() return H.readByte(LOADOUT) | (H.readByte(LOADOUT + 1) << 8) end
local function slotTech(r) return (word() >> ((r + 1) * 3)) & 7 end     -- page row r = word slot r+1
local function st() return H.menuRunning() and H.readByte(ZMENUSTATE) or -1 end

-- the field configurator: R on a row until it shows LOAD's tech; a tech
-- another row shows is moved off it first (R skips a tech another row shows)
local function configure()
  local presses = 0
  return H.seqStep({
    H.call(function() presses = 0 end),
    H.driveUntil(function() return st() == ST_MAIN end, 1200, { H.pressButtons({ "x" }, 4), H.waitFrames(30) },
      "the main menu"),
    H.waitFrames(20),
    H.driveUntil(function() return st() == ST_MAIN and H.readByte(ZCURSOR) == 1 end, 900,
      { H.pressButtons({ "down" }, 2), H.waitFrames(8) }, "Skills"),
    H.pressButtons({ "a" }, 2),
    H.waitUntil(function() return st() == ST_CHAR end, 300, "character select", 5),
    H.waitFrames(10),
    H.driveUntil(function() return st() == ST_CHAR and H.readByte(ZCHARID + H.readByte(ZCURSOR)) == CYAN end, 900,
      { H.pressButtons({ "down" }, 2), H.waitFrames(8) }, "CYAN"),
    H.pressButtons({ "a" }, 2),
    H.waitUntil(function() return st() == ST_SKILLS end, 300, "his Skills list", 5),
    H.waitFrames(20),
    H.driveUntil(function() return st() == ST_SKILLS and H.readByte(ZCURSOR) == 2 end, 600,
      { H.pressButtons({ "down" }, 4), H.waitFrames(16) }, "the SwdTech row"),
    H.pressButtons({ "a" }, 4),
    H.waitUntil(function() return st() == ST_LOADOUT end, 300, "the SwdTech page", 5),
    H.waitFrames(40),
    H.driveUntil(function()
      local want = LOAD
      for r = 0, 2 do if word() == 0 or slotTech(r) ~= want[r + 1] then return false end end
      return true
    end, 6000, {
      H.call(function()
        local want = LOAD
        presses = presses + 1
        H.assertEq(presses <= 80, true, "the configurator reaches the loadout's techs within 80 presses")
        local target
        for r = 0, 2 do
          if target == nil and (word() == 0 or slotTech(r) ~= want[r + 1]) then
            target = r
            if word() ~= 0 then
              for j = 0, 2 do if j ~= r and slotTech(j) == want[r + 1] then target = j end end
            end
          end
        end
        local cur = H.readByte(ZCURSORY)
        if cur ~= target then
          H.setPad({ [cur < target and "down" or "up"] = true })
        else
          H.setPad({ r = true })
        end
      end),
      H.waitFrames(3),
      H.call(function() H.setPad({}) end),
      H.waitFrames(12),
    }, "the loadout"),
    H.call(function()
      local want = LOAD
      H.log(string.format("[retort] the loadout word $%04X: rows %s / %s / %s", word(),
        TECH[slotTech(0)], TECH[slotTech(1)], TECH[slotTech(2)]))
      for r = 0, 2 do
        H.assertEq(slotTech(r), want[r + 1], string.format("the page's row %d holds %s", r + 1, TECH[want[r + 1]]))
      end
      H.screenshot("retort_page")
    end),
    H.driveUntil(function() return H.worldHasControl() end, 1800, { H.pressButtons({ "b" }, 3), H.waitFrames(30) },
      "out of the menu"),
  })
end

-- ---- GOGO's commands (battle_gogokits' field-menu walk) ----------------------
local REC = 0x1600 + 37 * GOGO
local function gogoCmdByte(row) return H.readByte(REC + 0x16 + row) end
local function gogoCommands(want, what)
  local ph, idx, listLogged = 0, 1, false
  local function st() return H.menuRunning() and H.readByte(0x26) or -1 end
  local function steer(cur, row)
    if cur == row then return { "a" } end
    return { [cur < row and "down" or "up"] = true }
  end
  local function gogoPos()
    local b = H.readByte(0x1850 + GOGO)
    if (b & 7) == H.activeParty() then return (b >> 3) & 3 end
    return nil
  end
  local function allSet()
    for _, w in ipairs(want) do if gogoCmdByte(w[1]) ~= w[2] then return false end end
    return true
  end
  local function ctl() return H.hasControl() or (H.worldMode() and H.worldHasControl()) end
  return H.withReset(H.seqStep({
    H.driveUntil(function() return allSet() and not H.menuRunning() and ctl() end, 9000, {
      H.call(function()
        ph = (ph + 1) % 12
        local s = st()
        local held = {}
        while idx <= #want and gogoCmdByte(want[idx][1]) == want[idx][2] do idx = idx + 1 end
        if allSet() then
          if s ~= -1 then held = { "b" } end
        elseif s == -1 then
          if ctl() then held = { "x" } end
        elseif s == 0x05 then
          held = steer(H.readByte(0x4B), 4)
        elseif s == 0x06 then
          local p = gogoPos()
          if p == nil then error(what .. ": GOGO is not in the active party", 0) end
          held = steer(H.readByte(0x4B), p)
        elseif s == 0x0C then
          held = steer(H.readByte(0x4B), want[idx][1])
        elseif s == 0x6A then
          local n = H.readByte(0x7E9D89)
          if not listLogged then
            local t = {}
            for r = 0, n - 1 do t[#t + 1] = H.readByte(0x7E9D8A + r) end
            H.log(string.format("[retort] %s: GOGO's command list (%d): %s", what, n, hx(t)))
            listLogged = true
          end
          local row = nil
          for r = 0, n - 1 do if H.readByte(0x7E9D8A + r) == want[idx][2] then row = r end end
          if row == nil then error(string.format("%s: command $%02X is not in GOGO's list", what, want[idx][2]), 0) end
          held = steer(H.readByte(0x4B), row)
        end
        if ph < 4 then H.setPad(held) else H.setPad({}) end
      end),
    }, what),
    H.call(function()
      H.log(string.format("[retort] %s: GOGO's commands %02X %02X %02X %02X", what, gogoCmdByte(0),
        gogoCmdByte(1), gogoCmdByte(2), gogoCmdByte(3)))
      H.assertEq(gogoCmdByte(0), CMD.MIMIC, what .. ": GOGO's first command is Mimic")
    end),
  }), function() ph, idx, listLogged = 0, 1, false end)
end


-- ---- the pairs ------------------------------------------------------------------
local CASES = {
  { who = CYAN, first = RETORT, second = CLEAVE },
  { who = CYAN, first = RETORT, second = RETORT },
  { who = GOGO, first = RETORT, second = CLEAVE },
  { who = GOGO, first = RETORT, second = RETORT },
}
local case, tries, battles, seat, watching = 1, 0, 0, nil, false
local passed = 0
local queued, judged, acts = {}, 0, {}     -- every SwdTech a character queues; every one picked that ran
local lastPick = {}                        -- seat -> his last pick's queue record
local counts = { pick = 0, instance = 0, riposte = 0, beside = 0 }
-- the four pairs, and a counter seen at least once (the pairs go round again until one is)
local function finished() return passed >= #CASES and counts.riposte >= 1 end
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local function seatOf(ch) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == ch then return s end end end

-- is queue entry p in the character's chain of pending counters ($32CD,x, linked through $3184)?
local function isCounter(x, p)
  local q = H.readByte(0x32CD + x)
  for _ = 1, 128 do
    if q >= 0x80 then return false end
    if q == p then return true end
    local n = H.readByte(0x3184 + q)
    if n == q then return false end
    q = n
  end
  return false
end

local function arm()
  local function cpu() return emu.getState() end
  local ex = emu.callbackType.exec
  -- a command stored in the queue (CreateAction's last store): its price is read a frame on, once whatever
  -- follows the store has run (a counter's price is taken off after it)
  local rq = H.sym("RecoveryQueueStored")
  emu.addMemoryCallback(function()
    if not watching then return end
    local s = cpu()
    local x, y = s["cpu.x"] & 0xFF, s["cpu.y"] & 0xFF
    if x >= 8 or H.readByte(0x3420 + y) ~= CMD.SWDTECH then return end
    local r = { f = H.frame, who = H.readByte(0x3ED8 + x), x = x, tech = H.readByte(0x3421 + y) - 0x55,
      cost = H.readByte(0x3620 + y), stance = H.readByte(0x3E4C + x) & 1, counter = isCounter(x, y // 2),
      beside = H.readByte(0x32CD + x) < 0x80 }
    queued[#queued + 1] = r
    if not r.counter then lastPick[x] = r end
  end, ex, rq, rq)
  -- it runs: the price staged for it ($3A4C, from its queue entry), the pool before
  local c7 = H.sym("Cmd_07")
  emu.addMemoryCallback(function()
    if not watching then return end
    local x = cpu()["cpu.y"] & 0xFF
    if x >= 8 then return end
    local counter = (H.readByte(0xB1) & 1) ~= 0
    if counter then
      for i = #queued, 1, -1 do
        local r = queued[i]
        if r.counter and r.x == x and r.staged == nil then r.staged = H.readWord(0x3A4C); break end
      end
      return
    end
    local a = { f = H.frame, x = x, tech = H.readByte(0xB6) - 0x55, staged = H.readWord(0x3A4C),
      mp0 = H.readWord(0x3C08 + x), pick = lastPick[x] }
    acts[#acts + 1] = a
  end, ex, c7, c7)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    local x, a = cpu()["cpu.x"] & 0xFF, acts[#acts]
    if a == nil or a.ended or a.x ~= x then return end
    a.ended, a.mp1 = H.frame, H.readWord(0x3C08 + x)
  end, ex, ae, ae)
end

-- every queue entry since the last look, against its price
local function judgeQueue()
  while judged < #queued do
    local r = queued[judged + 1]
    if r.counter and r.staged == nil and H.battleLoadStarted() and H.frame < r.f + 1200 then return end
    judged = judged + 1
    local n = NAMES[r.who] or string.format("$%02X", r.who)
    if r.counter then
      if r.staged ~= nil then
        counts.riposte = counts.riposte + 1
        H.log(string.format("[retort] f%d %s's stance answers a hit: the counter runs at %d MP", r.f, n, r.staged))
        H.assertEq(r.staged, 0, string.format("RULE riposte: f%d the counter of %s's Retort is free", r.f, n))
      end
    else
      counts.pick = counts.pick + 1
      if r.stance == 1 then counts.instance = counts.instance + 1 end
      if r.beside then counts.beside = counts.beside + 1 end
      H.log(string.format("[retort] f%d %s picks %s: queued at %d MP, %s the stance%s", r.f, n, TECH[r.tech] or "?", r.cost,
        r.stance == 1 and "in" or "out of", r.beside and ", a counter of his pending" or ""))
      H.assertEq(r.cost, PRICE[r.tech], string.format("RULE pick: f%d %s's %s, picked %s Retort's stance, is queued at "
        .. "its own %d MP", r.f, n, TECH[r.tech] or "?", r.stance == 1 and "in" or "out of", PRICE[r.tech] or -1))
    end
  end
end

local actsAt = 1
local function secondRun()
  local n = 0
  for i = actsAt, #acts do if acts[i].ended and acts[i].x == seat * 2 then n = n + 1 end end
  return n >= 2 and H.frame > acts[#acts].ended + 30
end
local handed = nil
local function danger()
  if not H.battleActive() then return nil end
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) ~= 0xFF then
      local hp, mx, st1 = H.readWord(0x3BF4 + s * 2), H.readWord(0x3C1C + s * 2), H.readByte(0x3EE4 + s * 2)
      if mx > 0 and mx < 10000 and (hp == 0 or (st1 & 0xC2) ~= 0 or hp < mx * DANGER) then
        return string.format("seat %d at %d/%d HP, status1 $%02X", s, hp, mx, st1)
      end
    end
  end
  return nil
end

local function decide()
  local c = CASES[case]
  tries = tries + 1
  H.assertEq(tries <= MAX_TRIES, true, string.format("the four pairs within %d tries", MAX_TRIES))
  seat = seatOf(c.who)
  H.assertEq(seat ~= nil, true, NAMES[c.who] .. " is seated")
  local mp, need = H.readWord(0x3C08 + seat * 2), PRICE[c.first] + PRICE[c.second]
  actsAt, plan = #acts + 1, {}
  if mp < need then
    handed = string.format("%s holds %d MP of the %d the pair costs", NAMES[c.who], mp, need)
    return
  end
  H.log(string.format("[retort] battle %d, pair %d (try %d): %s's %s, then %s on his next turn; seat %d, MP %d, bank %d",
    battles, case, tries, NAMES[c.who], TECH[c.first], TECH[c.second], seat, mp, H.readByte(0x3E9C + seat * 2)))
  plan = {
    { who = c.who, cmd = CMD.SWDTECH, row = 0x55 + c.first, direct = true, bank = POINTS[c.first] + POINTS[c.second] },
    { who = c.who, cmd = CMD.SWDTECH, row = 0x55 + c.second, direct = true, bank = POINTS[c.second] },
  }
end

local function judgePair()
  judgeQueue()
  local c, mine = CASES[case], {}
  for i = actsAt, #acts do if acts[i].ended and acts[i].x == seat * 2 then mine[#mine + 1] = acts[i] end end
  local a, b = mine[1], mine[2]
  if b == nil then H.log("[retort] the pair did not finish in this battle: played again"); return end
  H.assertEq(a.tech == c.first and b.tech == c.second, true, string.format("the pair ran %s, then %s", TECH[a.tech] or "?",
    TECH[b.tech] or "?"))
  if b.pick == nil or b.pick.stance ~= 1 then
    H.log("[retort] an enemy's hit spent the stance before the second pick: played again")
    return
  end
  H.log(string.format("[retort] %s: %s took MP %d -> %d; %s, picked in the stance, MP %d -> %d", NAMES[c.who],
    TECH[a.tech], a.mp0, a.mp1, TECH[b.tech], b.mp0, b.mp1))
  H.assertEq(a.mp0 - a.mp1, PRICE[c.first], string.format("RULE pay: %s's %s takes its %d MP", NAMES[c.who],
    TECH[c.first], PRICE[c.first]))
  H.assertEq(b.mp0 - b.mp1, PRICE[c.second], string.format("RULE pay: %s's %s on the turn after Retort takes its %d MP",
    NAMES[c.who], TECH[c.second], PRICE[c.second]))
  H.log(string.format("[retort] PASSED pair %d", case))
  passed = passed + 1
  case = case % #CASES + 1
end

local A, B = nil, nil
local function worldBattle(tag)
  return H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 6000,
      tag .. ": world control", 5),
    H.call(function()
      if A ~= nil then return end
      local x, y = H.worldX(), H.worldY()
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
        local bx, by = x + d[1], y + d[2]
        if B == nil and H.worldPassable(bx, by) then A, B = { x, y }, { bx, by } end
      end
      H.assertEq(B ~= nil, true, string.format("%s: a passable world tile beside (%d,%d)", tag, x, y))
      H.log(string.format("[retort] pacing world (%d,%d) <-> (%d,%d)", A[1], A[2], B[1], B[2]))
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 4000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, tag .. ": a random battle on the world map"),
    H.waitUntil(function() return H.battleActive() end, 1200, tag .. ": the battle is up", 2),
  })
end

H.run({ maxFrames = 1500000 }, {
  H.bootCheckpoint("wor-colosseum-v1"),
  H.call(function()
    say("wor", "boot")
    arm()
    H.assertEq(H.readByte(LEARNED) & 0x83, 0x83, "CYAN knows Dispatch, Retort and Cleave ($1CF7)")
    -- (battle_gogokits' staging: the SwordBreaker is the Colosseum's prize for the Assassin, a wager the line can
    -- lose, so a bag without one is staged one: a DECLARED write, tools/state_write_waivers.txt)
    if H.invCountOf(SWORDBREAKER) < 1 then
      local slot = nil
      for i = 0, 255 do if H.readByte(0x1869 + i) == 0xFF then slot = i; break end end
      H.assertEq(slot ~= nil, true, "the bag has an empty slot for the staged SwordBreaker")
      H.writeByte(0x1869 + slot, SWORDBREAKER)
      H.writeByte(0x1969 + slot, 1)
      H.log(string.format("[retort] the bag held no SwordBreaker: one staged in slot %d", slot))
    end
  end),
  regroup({ GOGO, CYAN, CELES, TERRA }),
  H.lazy(function()
    return H.equipWeapon((H.readByte(0x1850 + GOGO) >> 3) & 3, SWORDBREAKER, { tag = "GOGO takes the SwordBreaker" })
  end),
  liftOff(),
  H.waitUntil(function() return H.airshipControl() end, 3000, "the pilot's controls", 5),
  H.flyTo(LANDING[1], LANDING[2], { what = "the Falcon back by Maranda", fight = FIGHT }),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() end, 6000, "world control on the landing", 5),
  H.release(),
  H.waitFrames(10),
  gogoCommands({ { 1, CMD.SWDTECH }, { 2, CMD.STEAL }, { 3, CMD.BLITZ } }, "GOGO's commands"),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  configure(),
  H.driveUntil(finished, 1400000, {
    H.fieldCare({ tag = "retort", threshold = 0.95, mpBand = 0.95 }),
    worldBattle("retort"),
    H.call(function()
      battles, handed, watching = battles + 1, nil, true
      H.assertEq(battles <= MAX_BATTLES, true, string.format("the four pairs within %d battles", MAX_BATTLES))
    end),
    H.driveUntil(function() return finished() or handed ~= nil or not H.battleLoadStarted() end, 200000, {
      H.call(decide),
      H.cond(function() return handed == nil end, {
        H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 60000, planDone = secondRun,
          giveUp = function() handed = handed or danger(); return handed ~= nil end }),
        H.call(judgePair),
      }, {}),
    }, "the pairs in this battle"),
    H.call(function() if handed then H.log("[retort] handed to the fight driver: " .. handed) end end),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(60000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
    H.call(function() watching = false; judgeQueue() end),
  }, "the four pairs"),
  H.call(function()
    H.assertEq(counts.riposte >= 1, true, string.format("RULE riposte: a counter was seen, and free (%d)", counts.riposte))
    H.log(string.format("[retort] PASS: in %d battles %d techs picked, %d of them in Retort's stance (%d with a counter of "
      .. "his pending), each at its own price; %d counters, each free", battles, counts.pick, counts.instance,
      counts.beside, counts.riposte))
  end),
})
