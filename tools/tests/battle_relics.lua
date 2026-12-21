-- @suite slow
-- battle_relics.lua -- two rule-changing relic sets, put on through the Relic
-- menu and used in play (the coverage survey's gap 7, build/attempts/
-- coverage-v064/REPORT.md: held on the line, never worn).
--
-- Each meets an OT6 rule (the Moogle Charm, MOG's alone, is field_mooglecharm's):
--   * the Gold Hairpin: half MP, through OT6's price authority (Ot6SpellMP:
--     "(cost + 1) / 2" of the tier a boost folds into, the number the list
--     draws and the charge takes; docs/PLAYING.md "you pay the MP of the
--     spell you cast");
--   * the DragoonBoots and the Dragon Horn: Jump in place of Fight, and the
--     horn's extra landings (Cmd_16: one more always, a second below draw
--     $40, a third below $10), each a hit Ot6BoostDmg multiplies by the
--     points raised (docs/PLAYING.md: "An attack ... with a number: double
--     the number for 1 point"; Jump is in no gate and costs no MP).
--
-- Played, nothing written: Continue wor-desert-v1 (TERRA, CYAN, SHADOW, CELES
-- on the World of Ruin's map by Maranda), the relics from the bag through the
-- Relic menu (H.equipLoadout), random battles by lapping two tiles; the
-- planned member acts through the real menus (H.kitBattle), the others Defend.
--   RULE hairpin: CELES wears the Gold Hairpin; Ice at 0, 1 and 2 points
--     (Ice, Ice 2, Ice 3) is charged (cost + 1) / 2 of the tier cast, its
--     MagicProp price, and the list draws the same number;
--   RULE jump: SHADOW wears the DragoonBoots and the Dragon Horn; his Fight
--     row is Jump ($16); a Jump at 0 points and one at 1 point: Cmd_16 runs
--     for his seat, the landing passes are the horn's ($3A70: 2 to 4, read
--     from Cmd_16's own draw), no MP is charged, the points are spent, and
--     every landing hit's damage is multiplied by 2^points.
-- Mutant hairhalf (Ot6SpellMP's hairpin arm takes the table cost whole) is
-- red at "RULE hairpin".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local TERRA, CYAN, SHADOW, CELES = 0x00, 0x02, 0x03, 0x06
local HAIRPIN, BOOTS, HORN = 0xCD, 0xBF, 0xD9
local CMD_MAGIC, CMD_JUMP = 0x02, 0x16
local ICE = { [0] = 0x01, 0x06, 0x0A }
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local RNG = H.sym("RNGTbl") & 0x3FFFFF
local function cost(spell) return H.readRomByte(MAGICPROP + spell * 14 + 5) end
local function relic(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end
local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function live(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 and H.readWord(0x3BFC + s * 2) > 0 end

local stage, sub, battles, seat, mode, rec = "hairpin", 0, 0, nil, nil, nil
local who = nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function jslReturn()
  local st = emu.getState()
  local sp = st["cpu.sp"] & 0xFFFF
  local function rb(o) return emu.read(sp + o, emu.memType.snesMemory) end
  return ((rb(3) << 16) | (rb(2) << 8) | rb(1)) + 1
end

local function arm()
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
  -- an action of the planned member's: opened at its command's handler
  local function open(kind)
    if seat == nil or rec ~= nil then return end
    if (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    rec = { kind = kind, f = H.frame, b6 = H.readByte(0xB6), bank0 = H.readByte(0x3E9C + e),
      pend = H.readByte(0x3E9D + e), mp0 = H.readWord(0x3C08 + e), calcs = {}, charged = 0, be = H.readByte(0xBE) }
  end
  emu.addMemoryCallback(function() if stage == "hairpin" then open("magic") end end, emu.callbackType.exec,
    H.sym("Cmd_02"), H.sym("Cmd_02"))
  emu.addMemoryCallback(function()
    if stage ~= "jump" then return end
    open("jump")
    if rec ~= nil and rec.kind == "jump" and rec.passes == nil then rec.jumpAt = H.frame end
  end, emu.callbackType.exec, H.sym("Cmd_16"), H.sym("Cmd_16"))
  -- the horn's passes, as Cmd_16 hands the landing to ExecAttack
  emu.addMemoryCallback(function()
    if rec == nil or rec.kind ~= "jump" or rec.jumpAt == nil or rec.passes ~= nil or rec.jumpAt ~= H.frame then return end
    rec.passes = H.readByte(0x3A70)
  end, emu.callbackType.exec, H.sym("ExecAttack"), H.sym("ExecAttack"))
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.charged = rec.charged + H.readWord(0x3A4C)
  end, emu.callbackType.exec, site, site)
  local armed = {}
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.calcs[#rec.calcs + 1] = { dmg = H.readWord(0x11B0), pend = H.readByte(0x3E9D + seat * 2) }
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
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    rec.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
end

local function settled()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 then return false end
  if rec.bank1 == nil then
    local e = seat * 2
    rec.bank1, rec.mp1 = H.readByte(0x3E9C + e), H.readWord(0x3C08 + e)
  end
  return true
end

local listPrice = nil
local function onList(p, a)
  if stage ~= "hairpin" or p.listSeen then return end
  p.listSeen = true
  -- the Magic list's drawn number for the row under the cursor ($6178, the
  -- side window's price, as H.kitListCheck reads it)
  listPrice = H.readByte(0x6178)
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 30, true, "the relic stages within 30 battles")
  seat, plan, mode, rec, listPrice = seatOf(who), {}, "fightout", nil, nil
  H.assertEq(seat ~= nil, true, string.format("char %d is seated", who))
  local e = seat * 2
  H.log(string.format("[relics] battle %d, %s %d: seat %d MP %d bank %d", battles, stage, sub, seat,
    H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[relics] the member cannot act: fought out")
    return
  end
  local target
  for s = 0, 5 do if target == nil and live(s) then target = s end end
  mode = "play"
  if stage == "hairpin" then
    plan = { { who = CELES, cmd = CMD_MAGIC, spell = ICE[0], boost = sub, bank = sub, slot = target } }
  else
    local rows = {}
    for r = 0, 3 do rows[#rows + 1] = string.format("%02X", H.readByte(0x202E + seat * 12 + r * 3)) end
    H.log("[relics] SHADOW's rows " .. table.concat(rows, " "))
    H.assertEq(H.readByte(0x202E + seat * 12), CMD_JUMP, "RULE jump: with the DragoonBoots his Fight row is Jump ($16)")
    plan = { { who = SHADOW, cmd = CMD_JUMP, boost = sub, bank = sub, slot = target } }
  end
end

local function judge()
  local r = rec
  if stage == "hairpin" then
    local tier = ICE[sub]
    local want = (cost(tier) + 1) // 2
    H.log(string.format("[relics] Ice at %d point(s): cast $%02X, charged %d (the list drew %s), MP %d -> %d, bank %d "
      .. "-> %d; %s's price %d, half %d", sub, r.b6, r.charged, tostring(listPrice), r.mp0, r.mp1, r.bank0, r.bank1,
      ({ [0] = "Ice", "Ice 2", "Ice 3" })[sub], cost(tier), want))
    H.assertEq(r.pend, sub, string.format("Ice ran at the %d point(s) raised", sub))
    H.assertEq(r.b6, tier, string.format("RULE hairpin: %d point(s) cast spell $%02X", sub, tier))
    H.assertEq(r.charged, want, string.format("RULE hairpin: charged (%d + 1) / 2 = %d MP", cost(tier), want))
    H.assertEq(r.mp0 - r.mp1, want, "RULE hairpin: and the pool fell by it")
    if listPrice ~= nil then
      H.assertEq(listPrice, want, "RULE hairpin: the Magic list drew the same price")
    end
  else
    local landings = #r.calcs
    local draw = H.readRomByte(RNG + ((r.be + 1) & 0xFF))
    local t = {}
    for _, c in ipairs(r.calcs) do t[#t + 1] = string.format("%d->%s", c.dmg, tostring(c.out)) end
    H.log(string.format("[relics] Jump at %d point(s) f%d: passes %s, damage calcs %s, charged %d, MP %d -> %d, bank %d "
      .. "-> %d ($be $%02X at Cmd_16)", sub, r.f, tostring(r.passes), table.concat(t, " "), r.charged, r.mp0, r.mp1,
      r.bank0, r.bank1, r.be))
    H.assertEq(r.passes ~= nil and r.passes >= 1 and r.passes <= 3, true, string.format("RULE jump: the horn's extra "
      .. "landings, 1 to 3 more ($3A70 = %s)", tostring(r.passes)))
    H.assertEq(r.charged, 0, "RULE jump: Jump costs no MP")
    local regen = (sub == 0 and r.bank0 < 5) and 1 or 0
    H.assertEq(r.bank1, r.bank0 - sub + regen, string.format("RULE jump: the %d point(s) are spent", sub))
    H.assertEq(landings >= 1, true, "RULE jump: the landing hits")
    for i, c in ipairs(r.calcs) do
      H.assertEq(c.out, math.min(c.dmg * (1 << sub), 0xFFFF), string.format("RULE jump: landing hit %d is x%d (%d -> %s)",
        i, 1 << sub, c.dmg, tostring(c.out)))
    end
  end
  return true
end

local home, away
local steps, lastPos = 0, nil
local function lap(countSteps)
  local goal, wplan, idx
  return H.driveUntil(function() return H.battleLoadStarted() or (countSteps and steps >= 300) end, 60000, {
    H.call(function()
      if not H.worldHasControl() or not H.worldSettled() then wplan = nil; H.setPad({}) return end
      if not H.worldAligned() then return end
      local x, y = H.worldX(), H.worldY()
      if lastPos == nil or lastPos[1] ~= x or lastPos[2] ~= y then steps = steps + 1; lastPos = { x, y } end
      goal = goal or away
      if wplan == nil or idx > #wplan then
        if x == goal[1] and y == goal[2] then goal = (goal == away) and home or away end
        wplan, idx = H.worldBfs(goal[1], goal[2]), 1
        if not wplan or #wplan == 0 then wplan = nil; H.setPad({}) return end
      end
      local dir = wplan[idx]; idx = idx + 1
      H.setPad({ [dir] = true })
    end),
  }, "a lap of the map")
end

local function battleSteps()
  return {
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000, onList = onList,
        planDone = function() return settled() end }),
      H.call(function()
        if not H.battleLoadStarted() and not settled() then rec = nil; return end
        if not settled() then rec = nil; return end
        judge()
        rec = nil
        sub = sub + 1
        if stage == "hairpin" and sub > 2 then stage, sub = "jumpdress", 0 end
        if stage == "jump" and sub > 1 then stage = "done" end
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }
end

H.run({ maxFrames = 2000000 }, {
  H.bootCheckpoint("wor-desert-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    for _, ch in ipairs({ TERRA, SHADOW, CELES }) do
      H.assertEq((H.readByte(0x1850 + ch) & 7) ~= 0, true, string.format("char %d is in the party", ch))
    end
    for _, id in ipairs({ HAIRPIN, BOOTS, HORN }) do
      H.assertEq(H.invCountOf(id) > 0, true, string.format("relic $%02X is in the bag", id))
    end
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.equipLoadout(CELES, { { 5, HAIRPIN } }, { tag = "CELES: Gold Hairpin" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(CELES, 5), HAIRPIN, "CELES wears the Gold Hairpin")
    steps, lastPos, who = 0, nil, CELES
  end),
  -- 2. the Gold Hairpin
  H.driveUntil(function() return stage ~= "hairpin" end, 600000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "relics" }), lap(false), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.seqStep(battleSteps()),
  }, "the Gold Hairpin's three casts"),
  -- 3. the DragoonBoots and the Dragon Horn
  H.fieldCare({ tag = "relics" }),
  H.equipLoadout(SHADOW, { { 4, BOOTS }, { 5, HORN } }, { tag = "SHADOW: DragoonBoots and Dragon Horn" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(SHADOW, 4) == BOOTS and relic(SHADOW, 5) == HORN, true, "SHADOW wears the boots and the horn")
    stage, sub, who = "jump", 0, SHADOW
  end),
  H.driveUntil(function() return stage == "done" end, 600000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "relics" }), lap(false), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.seqStep(battleSteps()),
  }, "two Jumps"),
  H.logStep("[relics] PASS: the Gold Hairpin halves each tier's price, and the boots' Jump lands the horn's extra "
    .. "hits, each multiplied by its points"),
})
