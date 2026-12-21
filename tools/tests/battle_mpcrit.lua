-- @suite slow
-- battle_mpcrit.lua -- the Rune Edge and the Punisher, the weapons that spend
-- MP for a critical hit, wielded through the Equip menu in OT6's boosted
-- Fight (the coverage survey's gap 17: held, never wielded).
--
-- Vanilla's weapon effect 7 (AttackerEffect_07: "rune edge, illumina,
-- ragnarok, punisher"): each hit of the weapon takes 12 + (a draw & 7) MP
-- from its wielder, when the wielder has it, and the hit is a critical.
-- OT6's boosted Fight swings the first hand once more a point (docs/
-- PLAYING.md "Fight ... one more hit per point, for no MP"; the weapon's own
-- price is the weapon's, not the boost's), so each extra swing is a hit of
-- the weapon and pays it.  The draw is the battle RNG's next entry
-- (RNGTbl[$be + 1], $be as the effect begins), so every hit's price is
-- predicted, not sampled.
--
-- Played, nothing written: Continue wor-ancient-v1 (TERRA, CYAN, CELES, RELM
-- on the Ancient Castle's save point... on the World of Ruin's map), the
-- Punisher into RELM's first hand and the Rune Edge into TERRA's through the
-- Equip menu, random battles lapped; each Fight through the real menus
-- (H.kitBattle), the others Defending:
--   RULE swings: RELM's Fight at 0 and 2 points, TERRA's at 0 and 1 (her
--     Genji Glove's second hand holds the Break Blade), at the body with the
--     most HP: the weapon's hits are 1 + points, fewer only when the target
--     fell (docs/PLAYING.md: "If that enemy falls, the hits left over are
--     lost"; a boosted case counts once a second hit has landed);
--   RULE price: every hit of the weapon whose wielder holds the price pays
--     12 + (draw & 7) MP exactly, and is critical; a hit she cannot pay for
--     takes nothing; no other MP leaves her pool;
--   RULE nomp: the boost itself costs no MP.
-- Mutant mpcrit (AttackerEffect_07's 12 made 13) is red at "RULE price".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local TERRA, RELM = 0x00, 0x08
local RUNE, PUNISHER = 0x0C, 0x3B
local RNG = H.sym("RNGTbl") & 0x3FFFFF
local AFTER = H.sym("DoAttackerEffect") + 11     -- the instruction after its `jsr (AttackerEffectTbl,x)`
local function gear(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end
local function anyLive() for s = 0, 5 do if live(s) then return true end end return false end

local CASES = { { RELM, 0 }, { RELM, 2 }, { TERRA, 0 }, { TERRA, 1 } }
local case, battles, seat, mode, rec = 1, 0, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    if H.readByte(0xB5) ~= 0x00 then return end
    local e = seat * 2
    local tgt
    for s = 0, 5 do if tgt == nil and ((H.readByte(0xB9) >> s) & 1) == 1 then tgt = s end end
    rec = { f = H.frame, bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e), mp0 = H.readWord(0x3C08 + e),
      hits = {}, target = tgt }
  end, emu.callbackType.exec, H.sym("Cmd_00"), H.sym("Cmd_00"))
  local cur
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local be = H.readByte(0xBE)
    cur = { mp0 = H.readWord(0x3C08 + seat * 2), draw = H.readRomByte(RNG + ((be + 1) & 0xFF)),
      skip = (H.readByte(0xB2) & 0x02) ~= 0 or H.readByte(0x3EC9) == 0 }
    rec.hits[#rec.hits + 1] = cur
  end, emu.callbackType.exec, H.sym("AttackerEffect_07"), H.sym("AttackerEffect_07"))
  emu.addMemoryCallback(function()
    if cur == nil or rec == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    cur.mp1 = H.readWord(0x3C08 + seat * 2)
    cur.crit = (H.readByte(0xB3) & 0x02) == 0
    cur = nil
  end, emu.callbackType.exec, AFTER, AFTER)
  -- each pass of the Fight (lockekit's swing count: _c2299f, the attacker in X)
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.swings = (rec.swings or 0) + 1
    rec.effects = rec.effects or {}
    rec.effects[#rec.effects + 1] = string.format("%02X/%02X", H.readByte(0x11A9), H.readByte(0x3A70))
  end, emu.callbackType.exec, H.sym("_c2299f"), H.sym("_c2299f"))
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
    rec.mp1, rec.bank1 = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)
  end
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 30, true, "the four Fights within 30 battles")
  local who, b = CASES[case][1], CASES[case][2]
  seat, plan, mode, rec = seatOf(who), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, string.format("char %d is seated", who))
  local e = seat * 2
  H.log(string.format("[mpcrit] battle %d, case %d (char %d at %d BP): seat %d MP %d bank %d", battles, case, who, b,
    seat, H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[mpcrit] the member cannot act: fought out")
    return
  end
  -- (the body with the most HP: the boosted swings land before it falls)
  local target
  for s = 0, 5 do
    if live(s) and (target == nil or H.readWord(0x3BFC + s * 2) > H.readWord(0x3BFC + target * 2)) then target = s end
  end
  mode = "play"
  plan = { { who = who, cmd = 0x00, boost = b, bank = b, slot = target } }
end

local function judge()
  local r = rec
  local who, b = CASES[case][1], CASES[case][2]
  local paid, t = 0, {}
  for i, h in ipairs(r.hits) do
    local cost = 12 + (h.draw & 7)
    t[#t + 1] = string.format("hit %d: MP %d -> %s, draw $%02X (price %d), %s%s", i, h.mp0, tostring(h.mp1), h.draw,
      cost, h.crit and "critical" or "not critical", h.skip and " (skipped: no target or no crit)" or "")
  end
  H.log(string.format("[mpcrit] case %d: passes %s, effect/count %s", case, tostring(r.swings),
    table.concat(r.effects or {}, " ")))
  H.log(string.format("[mpcrit] case %d: %s's Fight at %d point(s) f%d: %d weapon hit(s); MP %d -> %d, bank %d -> %d; %s",
    case, who == RELM and "RELM (Punisher)" or "TERRA (Rune Edge)", r.pend, r.f, #r.hits, r.mp0, r.mp1, r.bank0,
    r.bank1, table.concat(t, "; ")))
  H.assertEq(r.pend, b, string.format("the Fight ran at the %d point(s) raised", b))
  -- (docs/PLAYING.md: "Extra hits stay on the enemy you picked.  If that
  -- enemy falls, the hits left over are lost")
  local fell = r.target ~= nil and not live(r.target)
  if not (#r.hits == 1 + b or (#r.hits >= 1 and (fell or not anyLive()))) then
    H.assertEq(#r.hits, 1 + b, string.format("RULE swings: the weapon hits 1 + %d time(s) (its target stands)", b))
  end
  if #r.hits < 1 + b and (b == 0 or #r.hits < 2) then
    -- (a boosted case counts once a boosted swing has hit: the second hit)
    H.log(string.format("[mpcrit] the target fell after %d hit(s): the rest are lost; played again", #r.hits))
    return false
  end
  for i, h in ipairs(r.hits) do
    local cost = 12 + (h.draw & 7)
    if not h.skip then
      if h.mp0 >= cost then
        H.assertEq(h.mp1, h.mp0 - cost, string.format("RULE price: hit %d pays 12 + (draw $%02X & 7) = %d MP", i,
          h.draw, cost))
        H.assertEq(h.crit, true, string.format("RULE price: and hit %d is critical", i))
      else
        H.assertEq(h.mp1, h.mp0, string.format("RULE price: hit %d, unpaid (%d MP < %d), takes nothing", i, h.mp0,
          cost))
      end
      paid = paid + (h.mp0 - h.mp1)
    end
  end
  H.assertEq(r.mp0 - r.mp1, paid, "RULE nomp: no MP left the pool but the weapon's (the boost costs none)")
  local regen = (b == 0 and r.bank0 < 5) and 1 or 0
  H.assertEq(r.bank1, r.bank0 - b + regen, string.format("the %d point(s) were spent", b))
  return #r.hits >= 1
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

H.run({ maxFrames = 1500000 }, {
  H.bootCheckpoint("wor-ancient-v1"),
  H.waitUntil(function() return H.worldMode() and H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    for _, ch in ipairs({ TERRA, RELM }) do
      H.assertEq((H.readByte(0x1850 + ch) & 7) ~= 0, true, string.format("char %d is in the party", ch))
    end
    H.assertEq(H.invCountOf(RUNE) > 0 and H.invCountOf(PUNISHER) > 0, true, "the Rune Edge and the Punisher are in "
      .. "the bag")
  end),
  H.equipLoadout(RELM, { { 0, PUNISHER } }, { tag = "RELM: Punisher" }),
  H.equipLoadout(TERRA, { { 0, RUNE } }, { tag = "TERRA: Rune Edge" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(gear(RELM, 0), PUNISHER, "RELM holds the Punisher in her first hand")
    H.assertEq(gear(TERRA, 0), RUNE, "TERRA holds the Rune Edge in her first hand")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return case > #CASES end, 1450000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "mpcrit" }), lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function() return settled() end }),
      H.call(function()
        if not settled() then rec = nil; return end
        if judge() then
          H.log(string.format("[mpcrit] PASSED case %d", case))
          case = case + 1
        end
        rec = nil
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "the four Fights"),
  H.logStep("[mpcrit] PASS: each hit of the Punisher and the Rune Edge, boosted swings included, pays 12 to 19 MP for "
    .. "a critical, as the draw says"),
})
