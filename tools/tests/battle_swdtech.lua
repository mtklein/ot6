-- @suite slow
-- battle_swdtech.lua -- every one of CYAN's SwdTechs fired at every boost tier
-- it can take, the loadout set through Skills > SwdTech (the coverage
-- survey's gap 4: no SwdTech on the line, five of eight techs nowhere).
--
-- docs/PLAYING.md (Cyan): "SwdTech opens a list of three techs: one for 1 BP,
-- one for 2 and one for 3 ... In the field menu, Skills > SwdTech ... lets you
-- choose the three yourself: L or R puts another tech in the row"; the techs
-- and their MP (Dispatch 4, Retort 10, Slash 13, Quadra Slam 16, Empowerer 18,
-- Stunner 28, Quadra Slice 50, Cleave 99); "For a spell that becomes a
-- stronger spell, and for SwdTech, you pay for the spell or tech you get";
-- Cleave is the 3-BP row only (Ot6CleaveSlot).  kits.md: the row is the
-- boost (row i banks i+1 points), its own price is the charge, and SwdTech is
-- in Ot6BoostDmg's gate (the points bought the tech, not damage).
--
-- Played, nothing written: Continue wor-desert-v1 (TERRA, CYAN, SHADOW, CELES
-- on the World of Ruin's map by Maranda; CYAN knows all eight, $1CF7 = $FF),
-- lap two world tiles into random battles.  Eight rounds: before each, the
-- loadout's three rows are set in the field configurator with R (the word at
-- $1E1D read back), then CYAN fires row 1, row 2 and row 3 in turn through the
-- real menus (H.kitBattle; his bank filled by real Defends), the others
-- Defending.  Rounds 1-7 put techs i, i+1, i+2 (mod 7) on the three rows, so
-- each of Dispatch..Quadra Slice is fired once from each row; round 8 puts
-- Cleave on the 3-BP row.  Each firing:
--   RULE list: the SwdTech list's three rows are the loadout's techs, each
--     priced its MP;
--   RULE tech: Cmd_07 runs the row's tech ($55 + tech) at the row's points;
--   RULE price: the tech's own MP is charged, flat (no escalation), read at
--     CalcAttackEffect's charge (Empowerer's drain refills the pool after);
--   RULE bank: the row's points are spent;
--   RULE nomult: no Ot6BoostDmg call of the action multiplies anything;
--   RULE effect: what the tech does -- Retort toggles his counter stance
--     ($3E4C bit 0); Stunner strikes every standing body; Cleave fells every
--     body it strikes that is not immune to death; each other tech takes HP
--     from a body (Empowerer also its drain, which vanilla caps at the HP he
--     is missing: at full HP it takes none); Quadra Slam and Quadra Slice
--     strike four times.
-- And whenever an enemy's hit finds him in the stance:
--   RULE riposte: the counter it answers with ($B1 bit 0, Cmd_07 $B6 $56) is
--     charged nothing: the stance paid for it (F1 in
--     build/attempts/wt/v065-abilities/HANDOVER.md, fixed in v0.65:
--     Ot6RiposteFree).  Whether a hit comes before his next turn ends the
--     stance is the draw's; the count is logged at the end.  He Defends
--     between his techs here; a tech picked while the stance stands is
--     battle_retort's.
-- Mutant swdmult (SwdTech multiplied: Ot6BoostDmg's gate loses command $07) is
-- red at "RULE nomult"; mutant swdprice (the row priced as escalated) is red
-- at "RULE price"; mutant ripostecost (Ot6RiposteFree an rtl) is red at
-- "RULE riposte".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local CYAN, CMD = 0x02, 0x07
local NAMES = { [0] = "Dispatch", "Retort", "Slash", "Quadra Slam", "Empowerer", "Stunner", "Quadra Slice", "Cleave" }
local PRICE = { [0] = 4, 10, 13, 16, 18, 28, 50, 99 }   -- docs/PLAYING.md
local LEARNED, LOADOUT = 0x1CF7, 0x1E1D
local ZMENUSTATE, ZCURSOR, ZCURSORY, ZCHARID = 0x26, 0x4B, 0x4E, 0x69
local ST_MAIN, ST_CHAR, ST_SKILLS, ST_LOADOUT = 0x05, 0x06, 0x0A, 0x7B

local ROUNDS = {}
for i = 0, 6 do ROUNDS[#ROUNDS + 1] = { i, (i + 1) % 7, (i + 2) % 7 } end
ROUNDS[#ROUNDS + 1] = { 0, 1, 7 }

local function word() return H.readByte(LOADOUT) | (H.readByte(LOADOUT + 1) << 8) end
local function slotTech(r) return (word() >> ((r + 1) * 3)) & 7 end     -- page row r = word slot r+1
local function st() return H.menuRunning() and H.readByte(ZMENUSTATE) or -1 end
local function present(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 end
local function live(s) return present(s) and H.readWord(0x3BFC + s * 2) > 0 end

local round, fired = 1, 0           -- the round, and how many of its rows have been fired
local seat, battles, mode, rec = nil, 0, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local done = {}                     -- done[tech][row] = true
local misses = 0                    -- firings in a row whose damage tech took no HP
local nextBattle = false            -- this battle is fought out, the firing taken in the next
local ripostes = 0                  -- counters Retort's stance answered with

local function jslReturn()
  local s = emu.getState()
  local sp = s["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    H.log(string.format("[swdtech] f%d Cmd_07 for CYAN: $b6 $%02X, $b1 $%02X, MP %d, bank %d+%d%s", H.frame,
      H.readByte(0xB6), H.readByte(0xB1), H.readWord(0x3C08 + e), H.readByte(0x3E9C + e), H.readByte(0x3E9D + e),
      rec ~= nil and " (not counted: a firing is being measured)" or ""))
    -- (a counter -- Retort's riposte, $B1 bit 0 -- is not a firing)
    if (H.readByte(0xB1) & 0x01) ~= 0 then
      if H.readByte(0xB6) == 0x56 then ripostes = ripostes + 1 end
      return
    end
    if rec ~= nil then return end
    rec = { f = H.frame, b6 = H.readByte(0xB6), bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e),
      mp0 = H.readWord(0x3C08 + e), hp0 = H.readWord(0x3BF4 + e), hpmax = H.readWord(0x3C1C + e),
      stance0 = H.readByte(0x3E4C + e) & 1, mons0 = {}, calcs = {} }
    for s = 0, 5 do rec.mons0[s] = live(s) and H.readWord(0x3BFC + s * 2) or nil end
  end, emu.callbackType.exec, H.sym("Cmd_07"), H.sym("Cmd_07"))
  local armed = {}
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.calcs[#rec.calcs + 1] = { dmg = H.readWord(0x11B0), b5 = H.readByte(0xB5) }
    -- the bodies the attack strikes, as its damage is computed (ChooseTarget's mask)
    rec.targets = (rec.targets or 0) | H.readByte(0xB9)
    local ret = jslReturn()
    if not armed[ret] then
      armed[ret] = true
      emu.addMemoryCallback(function()
        if rec == nil or rec.ended then return end
        local c = rec.calcs[#rec.calcs]
        if c ~= nil and c.out == nil then c.out = H.readWord(0x11B0) end
      end, emu.callbackType.exec, ret, ret)
    end
  end, emu.callbackType.exec, H.sym("Ot6BoostDmg"), H.sym("Ot6BoostDmg"))
  -- CalcAttackEffect's universal charge, `lda $3a4c / beq / sec / lda $3c08,x
  -- / sbc $3a4c`, found by opcode (battle_rage's reading): the MP the action
  -- pays, read where it is paid (Empowerer's drain refills the pool after)
  local CAE = H.sym("CalcAttackEffect")
  local site
  for i = 0, 0x400 do
    local a = (CAE & 0x3FFFFF) + i
    if H.readRomByte(a) == 0xAD and H.readRomWord(a + 1) == 0x3A4C and H.readRomByte(a + 3) == 0xF0
       and H.readRomByte(a + 5) == 0x38 and H.readRomByte(a + 6) == 0xBD and H.readRomWord(a + 7) == 0x3C08
       and H.readRomByte(a + 9) == 0xED and H.readRomWord(a + 10) == 0x3A4C then
      site = CAE + i
      break
    end
  end
  H.assertEq(site ~= nil, true, "found CalcAttackEffect's `lda $3a4c / ... / sbc $3a4c` charge")
  emu.addMemoryCallback(function()
    if seat == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    local cost = H.readWord(0x3A4C)
    if (H.readByte(0xB1) & 0x01) ~= 0 and H.readByte(0xB5) == CMD then
      H.assertEq(cost, 0, string.format("RULE riposte: f%d Retort's counter is charged nothing (the stance paid for it)",
        H.frame))
    end
    if cost == 0 then return end
    if rec ~= nil and not rec.ended then
      rec.charged = (rec.charged or 0) + cost
    else
      H.log(string.format("[swdtech] f%d CYAN charged %d MP outside a measured firing ($b5 $%02X $b6 $%02X, $b1 $%02X)",
        H.frame, cost, H.readByte(0xB5), H.readByte(0xB6), H.readByte(0xB1)))
    end
  end, emu.callbackType.exec, site, site)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
end

local function settled()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 then return false end
  if rec.mp1 == nil then
    local e = seat * 2
    rec.mp1, rec.bank1, rec.hp1 = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e), H.readWord(0x3BF4 + e)
    rec.stance1 = H.readByte(0x3E4C + e) & 1
    rec.mons1 = {}
    for s = 0, 5 do rec.mons1[s] = present(s) and H.readWord(0x3BFC + s * 2) or 0 end
  end
  return true
end

-- a body immune to death (a boss): $3AA1 bit 2, Ot6CleaveMark's own test
local function deathImmune(s) return (H.readByte(0x3AA1 + 8 + s * 2) & 0x04) ~= 0 end

local function judge(row)
  local r = rec
  local want = ROUNDS[round][row + 1]
  local tech = r.b6 - 0x55
  local struck, lost, felled, mask = 0, 0, 0, 0
  for s = 0, 5 do
    if r.mons0[s] ~= nil then
      if r.mons1[s] < r.mons0[s] then lost = lost + 1; mask = mask | (1 << s) end
      if r.mons1[s] == 0 then felled = felled + 1 end
    end
  end
  local mult = {}
  for _, c in ipairs(r.calcs) do mult[#mult + 1] = string.format("%d->%s", c.dmg, tostring(c.out)) end
  H.log(string.format("[swdtech] round %d row %d (%d BP): %s ($%02X) f%d: MP %d -> %d, bank %d -> %d, HP %d -> %d, "
    .. "stance %d -> %d; bodies hit %d (mask $%02X), felled %d; damage calcs %s", round, row + 1, r.pend,
    NAMES[tech] or "?", r.b6, r.f, r.mp0, r.mp1, r.bank0, r.bank1, r.hp0, r.hp1, r.stance0, r.stance1, lost, mask,
    felled, table.concat(mult, " ")))
  H.assertEq(tech, want, string.format("RULE tech: row %d fired the loadout's %s ($%02X)", row + 1, NAMES[want],
    0x55 + want))
  H.assertEq(r.pend, row + 1, string.format("RULE tech: row %d ran at %d point(s)", row + 1, row + 1))
  H.assertEq(r.charged or 0, PRICE[tech], string.format("RULE price: %s was charged its %d MP, flat", NAMES[tech],
    PRICE[tech]))
  if tech ~= 4 then
    H.assertEq(r.mp0 - r.mp1, PRICE[tech], string.format("RULE price: and the pool fell by it (%d -> %d)", r.mp0, r.mp1))
  end
  H.assertEq(r.bank1, r.bank0 - (row + 1), string.format("RULE bank: the row's %d point(s) were spent", row + 1))
  for i, c in ipairs(r.calcs) do
    H.assertEq(c.out, c.dmg, string.format("RULE nomult: damage calc %d of %s is not multiplied by its %d point(s)",
      i, NAMES[tech], row + 1))
  end
  if tech == 1 then
    H.assertEq(r.stance1, 1 - r.stance0, "RULE effect: Retort toggles his counter stance ($3E4C bit 0)")
  elseif tech == 7 then
    for s = 0, 5 do
      if r.mons0[s] ~= nil and (((r.targets or 0) >> s) & 1) == 1 and not deathImmune(s) then
        H.assertEq(r.mons1[s], 0, string.format("RULE effect: Cleave fells body %d (not immune to death)", s))
      end
    end
  elseif tech == 4 and lost == 0 and r.hp0 == r.hpmax then
    -- Empowerer drains: vanilla caps a character's drain at the HP he is
    -- missing (FixDrainDmg), so at full HP it takes nothing.  The firing's
    -- price and points are checked above; the draw left him unhurt
    H.log(string.format("[swdtech] Empowerer at full HP (%d): its drain is capped at the HP he is missing, so it "
      .. "takes none (FixDrainDmg)", r.hp0))
  else
    if lost == 0 then
      -- (a miss: Slash and the rest can be evaded) the firing's price and
      -- points are checked above; its effect is played again
      -- (SwdTech has no target select: a body the tech cannot touch -- Slash
      -- halves HP, which some bodies shrug off -- would be struck again in the
      -- same battle, so the firing is taken again in the next battle)
      misses = misses + 1
      H.assertEq(misses <= 6, true, string.format("RULE effect: %s takes HP from a body (6 firings in a row, over "
        .. "as many battles, took none)", NAMES[tech]))
      H.log(string.format("[swdtech] %s took no HP: fired again in the next battle", NAMES[tech]))
      nextBattle = true
      return false
    end
    misses = 0
    if tech == 5 then
      for s = 0, 5 do
        if r.mons0[s] ~= nil then
          H.assertEq(((r.targets or 0) >> s) & 1, 1, string.format("RULE effect: Stunner strikes body %d (every standing "
            .. "body)", s))
        end
      end
    end
    if tech == 3 or tech == 6 then
      H.assertEq(#r.calcs >= 4 or felled >= 1, true, string.format("RULE effect: %s strikes four times (%d damage "
        .. "calcs; fewer only when a body fell first)", NAMES[tech], #r.calcs))
    end
  end
  done[tech] = done[tech] or {}
  done[tech][row + 1] = true
  return true
end

-- the field configurator: R on a row until it shows the round's tech; a tech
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
      local want = ROUNDS[round]
      for r = 0, 2 do if word() == 0 or slotTech(r) ~= want[r + 1] then return false end end
      return true
    end, 6000, {
      H.call(function()
        local want = ROUNDS[round]
        presses = presses + 1
        H.assertEq(presses <= 80, true, "the configurator reaches the round's techs within 80 presses")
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
    }, "the round's loadout"),
    H.call(function()
      local want = ROUNDS[round]
      H.log(string.format("[swdtech] round %d: the loadout word $%04X: rows %s / %s / %s", round, word(),
        NAMES[slotTech(0)], NAMES[slotTech(1)], NAMES[slotTech(2)]))
      for r = 0, 2 do
        H.assertEq(slotTech(r), want[r + 1], string.format("the page's row %d holds %s", r + 1, NAMES[want[r + 1]]))
      end
      H.screenshot(string.format("swdtech_page_%d", round))
    end),
    H.driveUntil(function() return H.worldHasControl() end, 1800, { H.pressButtons({ "b" }, 3), H.waitFrames(30) },
      "out of the menu"),
  })
end

local function onList(p, a)
  if p.listSeen then return end
  p.listSeen = true
  local want = ROUNDS[round]
  local t = {}
  for i = 0, 2 do
    local id, qty = H.readByte(0x4005 + i * 3), H.readByte(0x4006 + i * 3)
    t[#t + 1] = string.format("%d:$%02X/%d", i, id, qty)
    H.assertEq(id, 0x55 + want[i + 1], string.format("RULE list: row %d is %s", i + 1, NAMES[want[i + 1]]))
    H.assertEq(qty, PRICE[want[i + 1]], string.format("RULE list: row %d is priced %d MP", i + 1, PRICE[want[i + 1]]))
  end
  H.log("[swdtech] the SwdTech list: " .. table.concat(t, " "))
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 80, true, "the eight rounds within 80 battles")
  seat, mode, rec, plan, nextBattle = nil, "play", nil, {}, false
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == CYAN then seat = s end end
  H.assertEq(seat ~= nil, true, "CYAN is seated")
  local e = seat * 2
  local mp = H.readWord(0x3C08 + e)
  H.log(string.format("[swdtech] battle %d, round %d row %d: CYAN seat %d MP %d bank %d", battles, round, fired + 1,
    seat, mp, H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    mode = "fightout"
    H.log("[swdtech] CYAN cannot act: fought out")
    return
  end
  local tech = ROUNDS[round][fired + 1]
  H.assertEq(mp >= PRICE[tech], true, string.format("CYAN has the %d MP %s needs (soft: he holds %d)", PRICE[tech],
    NAMES[tech], mp))
  plan = { { who = CYAN, cmd = CMD, row = 0x55 + tech, direct = true, bank = fired + 1 } }
end

local home, away
local function lap()
  local goal, wplan, idx
  return H.driveUntil(function() return H.battleLoadStarted() end, 30000, {
    H.call(function()
      if not H.worldHasControl() or not H.worldSettled() then wplan = nil; H.setPad({}) return end
      if not H.worldAligned() then return end
      local x, y = H.worldX(), H.worldY()
      goal = goal or away
      if wplan == nil or idx > #wplan then
        if x == goal[1] and y == goal[2] then goal = (goal == away) and home or away end
        wplan, idx = H.worldBfs(goal[1], goal[2]), 1
        if not wplan or #wplan == 0 then wplan = nil; H.setPad({}) return end
      end
      local dir = wplan[idx]; idx = idx + 1
      H.setPad({ [dir] = true })
    end),
  }, "a random encounter")
end

local needConfig = true
H.run({ maxFrames = 2500000 }, {
  H.bootCheckpoint("wor-desert-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + CYAN) & 7) ~= 0, true, "CYAN is in the party (wor-desert-v1)")
    H.assertEq(H.readByte(LEARNED), 0xFF, "CYAN knows all eight techs ($1CF7 = $FF: his dream, gen_wor_doma)")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return round > #ROUNDS end, 2450000, {
    -- (care first: the Skills menu will not open a fallen or petrified member's page)
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "swdtech" }) }, {}),
    H.cond(function() return needConfig and not H.battleLoadStarted() end, {
      configure(),
      H.call(function() needConfig = false end),
    }, {}),
    H.cond(function() return not H.battleLoadStarted() end, { lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.driveUntil(function() return round > #ROUNDS or needConfig or nextBattle or not H.battleLoadStarted() end,
        200000, {
        H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000, onList = onList,
          planDone = function() return settled() end }),
        H.call(function()
          if not H.battleLoadStarted() or not settled() then
            if H.battleLoadStarted() then H.log("[swdtech] the firing did not settle: played again") end
            rec = nil
            return
          end
          local counted = judge(fired)
          rec = nil
          if counted then fired = fired + 1 end
          if fired == 3 then
            H.log(string.format("[swdtech] PASSED round %d", round))
            fired, round, needConfig = 0, round + 1, true
            return
          end
          local tech = ROUNDS[round][fired + 1]
          plan = { { who = CYAN, cmd = CMD, row = 0x55 + tech, direct = true, bank = fired + 1 } }
        end),
      }, "the round's firings in this battle"),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the eight rounds"),
  H.call(function()
    H.log(string.format("[swdtech] Retort's stance answered %d hit(s) with its counter, each charged nothing", ripostes))
    for t = 0, 7 do
      local rows = {}
      for r = 1, 3 do if done[t] and done[t][r] then rows[#rows + 1] = tostring(r) end end
      H.log(string.format("[swdtech] %s fired from row(s) %s", NAMES[t], table.concat(rows, ",")))
      if t < 7 then
        H.assertEq(#rows, 3, NAMES[t] .. " was fired from each of the three rows")
      else
        H.assertEq(done[7] and done[7][3], true, "Cleave was fired from the 3-BP row")
      end
    end
  end),
  H.logStep("[swdtech] PASS: every tech from every row it can take: the row's points, the tech's own flat price, no "
    .. "multiplier, and what each tech does"),
})
