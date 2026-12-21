-- @suite slow
-- battle_lockewor.lua -- LOCKE's plain Steal at every tier, Filch, Bestow,
-- the Sneak Ring and the ValiantKnife, in the World of Ruin (the coverage
-- survey's gap 14: the line never uses Steal, Filch and Bestow are only
-- staged suites' (battle_steal, battle_thief on figaro_cleared); gap 17: the
-- ValiantKnife held, never wielded).
--
-- docs/PLAYING.md (Locke): Steal 4 MP, "Without a boost, Steal has the odds it
-- has in FF6.  One point makes success and the rare item likelier, two points
-- much likelier.  With three points Locke always steals, and takes the rare
-- item if the enemy has one"; "You pay no extra MP to boost ... Steal";
-- Filch 6 MP a shield, "removes a shield from any enemy and gives Locke 1 BP
-- ... a point for the first shield only", a point more a shield; Bestow 5
-- MP, "gives an ally the points you put on it".  The odds are exact rules in
-- the ROM, so each steal's outcome is predicted from the draw it reads:
-- Ot6StealBoostLevel hands TargetEffect_52 the level (raw at 0 points, +40 at
-- 1, +90 at 2, $FF at 3: certain), then vanilla's sum (level + $33, past 255
-- certain; less the target's level and 1; negative fails, $80 and up
-- succeeds; the Sneak Ring doubles it) against RandA(100) = RNGTbl[$be+1] *
-- 100 >> 8.  The ValiantKnife (weapon effect $0A) adds the wielder's lost HP,
-- max HP less HP, to each hit's damage.
--
-- Played, nothing written: Continue wor-ragnarok-v1 (LOCKE, TERRA, CELES,
-- RELM beside the Falcon south of Narshe), random battles lapped; LOCKE acts
-- through the real menus (H.kitBattle, the thief list), the others Defend.
-- Stages, one counted action each:
--   1-4. Steal at 0, 1, 2, 3 points on a body with loot: RULE price (4 MP, no
--        escalation), RULE level (the level handed for the points), RULE odds
--        (success exactly as the draw predicts; certain at 3), RULE rare (3
--        points take the rare slot when it holds an item);
--   5-6. Filch at 0 and 2 points on a shielded body: RULE filch (1 + points
--        shields taken, as many as it has; 6 MP once a point used; the bank earns the first,
--        spends the points, and an unboosted Filch earns its turn's pip too);
--   7.   Bestow at 2 points on TERRA: RULE bestow (she gains the two points,
--        LOCKE spends them, 5 MP);
--   8.   the Sneak Ring on through the Relic menu, Steal at 0 points: RULE
--        odds with the ring's doubling;
--   9-10. the ValiantKnife in his first hand through the Equip menu, Fight at
--        0 and 1 point: RULE valiant (each hit's damage gains max HP - HP).
-- A stage whose action could not be measured (the body fell, the steal found
-- no loot) is played again.  Mutant stealtier (1 point's +40 made +41) is red
-- at "RULE level".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local LOCKE, TERRA = 0x01, 0x00
local CMD_STEAL, STEAL, FILCH, BESTOW = 0x05, 0x56, 0x57, 0x58
local SNEAK, VALIANT = 0xC7, 0x09
local RNG = H.sym("RNGTbl") & 0x3FFFFF
local function ent(s) return 8 + s * 2 end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end
local function loot(s) return H.readByte(0x3308 + ent(s)) ~= 0xFF or H.readByte(0x3309 + ent(s)) ~= 0xFF end
local function shields(s) return H.readByte(0x3E38 + ent(s)) end
local function gear(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function jslReturn()
  local st = emu.getState()
  local sp = st["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local STAGES = {
  { kind = "steal", b = 0 }, { kind = "steal", b = 1 }, { kind = "steal", b = 2 }, { kind = "steal", b = 3 },
  { kind = "filch", b = 0 }, { kind = "filch", b = 2 }, { kind = "bestow", b = 2 },
  { kind = "steal", b = 0, sneak = true }, { kind = "valiant", b = 0 }, { kind = "valiant", b = 1 },
}
local stage, battles, seat, mode, rec, tseat = 1, 0, nil, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  local function open(kind)
    if seat == nil or rec ~= nil then return end
    if (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    rec = { kind = kind, f = H.frame, bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e),
      mp0 = H.readWord(0x3C08 + e), row = H.readByte(0xB6), target = nil, steals = {}, hits = {} }
    for s = 0, 5 do if rec.target == nil and ((H.readByte(0xB9) >> s) & 1) == 1 then rec.target = s end end
    if rec.target ~= nil then
      rec.sh0, rec.rare0, rec.common0 = shields(rec.target), H.readByte(0x3308 + ent(rec.target)),
        H.readByte(0x3309 + ent(rec.target))
    end
    if tseat ~= nil then rec.tbank0 = H.readByte(0x3E9C + tseat * 2) end
  end
  emu.addMemoryCallback(function() open("steal") end, emu.callbackType.exec, H.sym("Cmd_05"), H.sym("Cmd_05"))
  emu.addMemoryCallback(function() if STAGES[stage].kind == "valiant" then open("fight") end end, emu.callbackType.exec,
    H.sym("Cmd_00"), H.sym("Cmd_00"))
  -- the steal roll: what Ot6StealBoostLevel hands back, the target's level and
  -- the draw RandA will take
  local armed, entry = {}, nil
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended then return end
    local st = emu.getState()
    if (st["cpu.x"] & 0xFF) ~= seat * 2 then return end
    local y = st["cpu.y"] & 0xFF
    entry = { raw = H.readByte(0x3B18 + seat * 2), tlevel = H.readByte(0x3B18 + y), sneak = (H.readByte(0x3C45 +
      seat * 2) & 1) == 1 }
    local ret = jslReturn()
    if not armed[ret] then
      armed[ret] = true
      emu.addMemoryCallback(function()
        if entry == nil or rec == nil then return end
        entry.a = emu.getState()["cpu.a"] & 0xFF
        entry.draw = H.readRomByte(RNG + ((H.readByte(0xBE) + 1) & 0xFF))
        rec.steals[#rec.steals + 1] = entry
        entry = nil
      end, emu.callbackType.exec, ret, ret)
    end
  end, emu.callbackType.exec, H.sym("Ot6StealBoostLevel"), H.sym("Ot6StealBoostLevel"))
  emu.addMemoryCallback(function()
    local s = rec and rec.steals[#rec.steals]
    if s ~= nil and s.landed == nil then s.landed = H.frame end
  end, emu.callbackType.exec, H.sym("Ot6StealSlot"), H.sym("Ot6StealSlot"))
  emu.addMemoryCallback(function(_, v)
    local s = rec and rec.steals[#rec.steals]
    if s ~= nil and s.landed ~= nil and s.item == nil then s.item = v end
  end, emu.callbackType.write, 0x7E2F35, 0x7E2F35)
  -- the ValiantKnife: $11B0 as its effect begins and as it returns
  local AFTER = H.sym("DoAttackerEffect") + 11
  local hit
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    hit = { dmg0 = H.readWord(0x11B0), max = H.readWord(0x3C1C + seat * 2), hp = H.readWord(0x3BF4 + seat * 2) }
    rec.hits[#rec.hits + 1] = hit
  end, emu.callbackType.exec, H.sym("AttackerEffect_0a"), H.sym("AttackerEffect_0a"))
  emu.addMemoryCallback(function()
    if hit == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    hit.dmg1 = H.readWord(0x11B0)
    hit = nil
  end, emu.callbackType.exec, AFTER, AFTER)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
    -- (TERRA's bank as his action ends: read later, her own Defend's pip can land first)
    if tseat ~= nil then rec.tbank1 = H.readByte(0x3E9C + tseat * 2) end
  end, emu.callbackType.exec, ae, ae)
end

local function settled()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 then return false end
  if rec.mp1 == nil then
    local e = seat * 2
    rec.mp1, rec.bank1 = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)
    if rec.target ~= nil then rec.sh1 = shields(rec.target) end
  end
  return true
end

-- vanilla's success test (TargetEffect_52) on the level handed, for a draw
local function predict(s)
  local v = s.a + 0x33
  if v > 0xFF then return true, "certain (the sum carries)" end
  v = v - s.tlevel - 1
  if v < 0 then return false, string.format("the sum %d less the target's level fails", s.a + 0x33) end
  if v >= 0x80 then return true, "certain (the difference is negative as a byte)" end
  if s.sneak then v = (v * 2) & 0xFF end
  local roll = (s.draw * 100) >> 8
  return roll < v, string.format("RandA(100) %d against %d", roll, v)
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 60, true, "the ten stages within 60 battles")
  local st = STAGES[stage]
  seat, tseat, plan, mode, rec = seatOf(LOCKE), seatOf(TERRA), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "LOCKE is seated")
  local e = seat * 2
  local ids = {}
  for s = 0, 5 do
    if live(s) then ids[#ids + 1] = string.format("%d:$%03X%s/sh%d", s, H.readWord(0x57C0 + s * 2), loot(s) and "*" or "",
      shields(s)) end
  end
  H.log(string.format("[lockewor] battle %d, stage %d (%s at %d BP%s): LOCKE seat %d MP %d bank %d; %s", battles, stage,
    st.kind, st.b, st.sneak and ", Sneak Ring" or "", seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e),
    table.concat(ids, " ")))
  -- (a Mantodea pair, $0D2: it cannot be run from, and while the others
  -- Defended for a stage it wore the party down at shift 52 of the first
  -- sweep: the battle is fought out from its first turn, fire and all)
  for s = 0, 5 do
    if live(s) and H.readWord(0x57C0 + s * 2) == 0x0D2 then
      H.log("[lockewor] a Mantodea stands: fought out, the next battle taken")
      return
    end
  end
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 or H.readWord(0x3C08 + e) < 20 then
    H.log("[lockewor] LOCKE cannot act or pay: fought out")
    return
  end
  local pick
  for s = 0, 5 do
    if live(s) then
      local ok = (st.kind ~= "steal" or loot(s)) and (st.kind ~= "filch" or shields(s) >= 1)
      if ok and (pick == nil or H.readWord(0x3BFC + s * 2) > H.readWord(0x3BFC + pick * 2)) then pick = s end
    end
  end
  if st.kind == "bestow" then
    if tseat == nil or H.readWord(0x3BF4 + tseat * 2) == 0 or H.readByte(0x3E9C + tseat * 2) > 3 then
      H.log("[lockewor] TERRA cannot take two points: fought out")
      return
    end
    mode = "play"
    plan = { { who = LOCKE, cmd = CMD_STEAL, row = BESTOW, boost = st.b, bank = st.b, allySeat = tseat } }
    return
  end
  if pick == nil then H.log("[lockewor] no body for the stage: fought out"); return end
  mode = "play"
  -- (no body named: the target select confirms the first live one it can
  -- reach -- formation $03B's four Lobos in slots 2-5 left the walk to a
  -- named slot short on every shift of sweep s6 -- and the body struck is
  -- read from the action's mask; one without what the stage needs is played
  -- again)
  if st.kind == "valiant" then
    plan = { { who = LOCKE, cmd = 0x00, boost = st.b, bank = st.b } }
  else
    plan = { { who = LOCKE, cmd = CMD_STEAL, row = st.kind == "steal" and STEAL or FILCH, boost = st.b, bank = st.b } }
  end
end

local function judge()
  local st, r = STAGES[stage], rec
  local regen = (st.b == 0 and r.bank0 < 5) and 1 or 0
  H.log(string.format("[lockewor] stage %d (%s at %d BP) f%d: MP %d -> %d, bank %d -> %d, target %s shields %s -> %s",
    stage, st.kind, r.pend, r.f, r.mp0, r.mp1, r.bank0, r.bank1, tostring(r.target), tostring(r.sh0),
    tostring(r.sh1)))
  if st.kind ~= "bestow" then
    H.assertEq(r.pend, st.b, string.format("the action ran at the %d point(s) raised", st.b))
  end
  if st.kind == "steal" then
    H.assertEq(r.mp0 - r.mp1, 4, string.format("RULE price: Steal costs 4 MP at %d point(s)", st.b))
    H.assertEq(r.bank1, r.bank0 - st.b + regen, string.format("RULE price: and its %d point(s)", st.b))
    if #r.steals == 0 then
      H.log("[lockewor] no steal roll (the loot was gone): played again")
      return false
    end
    local s = r.steals[1]
    local wantA = st.b == 0 and s.raw or (st.b >= 3 and 0xFF or math.min(0xFF, s.raw + (st.b == 1 and 40 or 90)))
    H.assertEq(s.a, wantA, string.format("RULE level: %d point(s) hand the roll level %d (raw %d)", st.b, wantA, s.raw))
    H.assertEq(s.sneak, st.sneak == true, string.format("the Sneak Ring is %s", st.sneak and "worn" or "not worn"))
    local want, why = predict(s)
    H.log(string.format("[lockewor] steal: level %d, target level %d, draw $%02X: %s -> predicted %s, %s (item %s; "
      .. "rare $%02X common $%02X)", s.a, s.tlevel, s.draw, why, tostring(want), s.landed and "stolen" or "missed",
      s.item and string.format("$%02X", s.item) or "-", r.rare0, r.common0))
    H.assertEq(s.landed ~= nil, want, string.format("RULE odds: the steal %s as the draw predicts (%s)",
      want and "lands" or "misses", why))
    if st.b == 3 then
      H.assertEq(s.landed ~= nil, true, "RULE odds: 3 points always steal")
      local wantItem = r.rare0 ~= 0xFF and r.rare0 or r.common0
      H.assertEq(s.item, wantItem, string.format("RULE rare: 3 points take the rare slot ($%02X) when it holds one",
        r.rare0))
    end
  elseif st.kind == "filch" then
    if r.sh0 == nil or r.sh0 == 0 then H.log("[lockewor] the body struck had no shield: played again"); return false end
    local want = math.min(1 + st.b, r.sh0)
    H.assertEq(r.sh0 - r.sh1, want, string.format("RULE filch: %d shield(s) taken (1 + %d points, of %d)", want, st.b,
      r.sh0))
    -- (docs/PLAYING.md: "Debilitator and Filch, you pay the normal MP once
    -- per point used" -- each point is paid, a shield there or not, as a
    -- reach spell's "even if nobody is left for it")
    H.assertEq(r.mp0 - r.mp1, 6 * (1 + st.b), string.format("RULE filch: 6 MP once per point used, %d",
      6 * (1 + st.b)))
    H.assertEq(r.bank1, math.min(5, r.bank0 - st.b + 1 + regen), string.format("RULE filch: the first shield's point "
      .. "earned, the %d point(s) spent%s", st.b, regen == 1 and ", and the unboosted turn's pip" or ""))
  elseif st.kind == "bestow" then
    H.log(string.format("[lockewor] Bestow: TERRA's bank %s -> %s", tostring(r.tbank0), tostring(r.tbank1)))
    H.assertEq(r.tbank1 - r.tbank0, st.b, string.format("RULE bestow: TERRA gains the %d point(s)", st.b))
    H.assertEq(r.bank1, r.bank0 - st.b, string.format("RULE bestow: LOCKE spends them"))
    H.assertEq(r.mp0 - r.mp1, 5, "RULE bestow: 5 MP")
  elseif st.kind == "valiant" then
    if #r.hits == 0 then H.log("[lockewor] no hit landed: played again"); return false end
    for i, h in ipairs(r.hits) do
      H.log(string.format("[lockewor] ValiantKnife hit %d: damage %d -> %s (HP %d of %d)", i, h.dmg0, tostring(h.dmg1),
        h.hp, h.max))
      H.assertEq(h.dmg1, (h.dmg0 + h.max - h.hp) & 0xFFFF, string.format("RULE valiant: hit %d gains max HP - HP = %d",
        i, h.max - h.hp))
    end
    H.assertEq(#r.hits >= 1 + st.b or not live(r.target), true, string.format("RULE valiant: 1 + %d hit(s) of the "
      .. "knife (fewer only when the target fell)", st.b))
    H.assertEq(r.mp0, r.mp1, "the Fight costs no MP")
  end
  return true
end

-- run from a battle (L+R held), and win it through the menus if it cannot be
-- run from (the engine's can't-run bit, $B1 bit 1, held 60 frames)
local function flee()
  local n, refusedN, F = 0, 0, nil
  return H.withReset(H.driveUntil(function() return not H.battleLoadStarted() end, 40000, {
    H.call(function()
      n = n + 1
      refusedN = ((H.readByte(0x00B1) & 0x02) ~= 0) and refusedN + 1 or 0
      if F == nil and n < 1200 and refusedN < 60 then
        H.setPad({ l = true, r = true })
      else
        if not F then
          F = H.newFightDriver("lockewor-win", { items = true, tactical = true })
          H.log("[lockewor] the run was refused or stalled: the battle is won through the menus")
        end
        F.frame()
      end
    end),
  }, "the battle run from"), function() n, refusedN, F = 0, 0, nil end)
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

local dressed = {}
H.run({ maxFrames = 2500000 }, {
  H.bootCheckpoint("wor-ragnarok-v1"),
  H.waitUntil(function() return H.worldMode() and H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    for _, ch in ipairs({ LOCKE, TERRA }) do
      H.assertEq((H.readByte(0x1850 + ch) & 7) ~= 0, true, string.format("char %d is in the party", ch))
    end
    H.assertEq(H.invCountOf(SNEAK) > 0 and H.invCountOf(VALIANT) > 0, true, "the Sneak Ring and the ValiantKnife are "
      .. "in the bag")
    for _, id in ipairs({ STEAL, FILCH, BESTOW }) do
      H.assertEq(H.lockeKnows(id), true, string.format("LOCKE knows row $%02X", id))
    end
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return stage > #STAGES end, 2450000, {
    H.cond(function() return not H.battleLoadStarted() end, { H.fieldCare({ tag = "lockewor" }) }, {}),
    -- the gear a stage wants, through the menus, once
    H.cond(function() return not H.battleLoadStarted() and STAGES[stage].sneak and not dressed.sneak end, {
      H.equipLoadout(LOCKE, { { 4, SNEAK } }, { tag = "LOCKE: Sneak Ring" }),
      H.call(function()
        H.assertEq(gear(LOCKE, 4), SNEAK, "LOCKE wears the Sneak Ring")
        dressed.sneak = true
      end),
    }, {}),
    H.cond(function() return not H.battleLoadStarted() and STAGES[stage].kind == "valiant" and not dressed.valiant end, {
      H.equipLoadout(LOCKE, { { 0, VALIANT } }, { tag = "LOCKE: ValiantKnife" }),
      H.call(function()
        H.assertEq(gear(LOCKE, 0), VALIANT, "LOCKE holds the ValiantKnife")
        dressed.valiant = true
      end),
    }, {}),
    H.cond(function() return not H.battleLoadStarted() end, { lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        if judge() then
          H.log(string.format("[lockewor] PASSED stage %d", stage))
          stage = stage + 1
        end
        rec = nil
      end),
    }, {}),
    -- the rest of the battle is run from (fought out only when it cannot be
    -- run from): the plain by Narshe's $0D2 pairs wiped the fight-out on two
    -- shifts of the first sweep (build/attempts/wt/v065-abilities/sweep/s4/)
    H.cond(function() return H.battleLoadStarted() and mode == "fightout" end, { H.fightBattleByMenu(40000) }, {}),
    H.cond(function() return H.battleLoadStarted() end, { flee() }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the ten stages"),
  H.logStep("[lockewor] PASS: Steal at 4 MP with each tier's level and the draw's outcome, certain and rare at 3; "
    .. "Filch and Bestow at their points and prices; the Sneak Ring's doubled odds; the ValiantKnife's lost HP"),
})
