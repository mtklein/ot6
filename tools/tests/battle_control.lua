-- @suite slow
-- battle_control.lua -- RELM's Control, with the Fake Mustache on, played
-- through the command row OT6's Painter owns (the coverage survey's gap 2,
-- build/attempts/coverage-v064/REPORT.md).
--
-- docs/PLAYING.md (Relm): "The Fake Mustache turns Painter into Control, as
-- in FF6.  While Relm wears it she has no list."  Control is in "Actions that
-- take no boost": the points put on it come back unspent.  It has no MP price
-- (Ot6AbilityCost has no $0E arm: vanilla's 0).  OT6 owns command $0D (the
-- Painter's list, ot6_paint.asm); the relic's Sketch -> Control rewrite lands
-- on command $0E, vanilla Control (Cmd_0e, which opens with Ot6CmdNoBoost,
-- #463).  menu_painterpage_wor checks the row reads Control in battle; this
-- suite uses it.
--
-- Played, nothing written: Continue wor-gogo-v1 (TERRA, STRAGO, RELM, GOGO on
-- the World of Ruin's map past the Zone Eater, a Fake Mustache in the bag),
-- put the Mustache on RELM through the Relic menu (H.equipLoadout), and lap
-- two world tiles into random battles.  RELM acts through the real menus
-- (H.kitBattle); the others Defend (care from the bag as needed).  In one
-- battle, as many of RELM's turns as it takes:
--   RULE row: her command rows hold Control ($0E) and no Sketch ($0D);
--   RULE take: Control at one point raised on the command window, at a
--     standing body: Cmd_0e runs its attempt (no controlling bit yet), and
--     when it lands RELM holds the controlling bit ($3EF9 bit $10) and $32B8
--     names that body (a miss is played again on her next turn);
--   RULE noboost: that turn's raised point is dropped (#463): her bank ends
--     where an unboosted turn's does (one pip up, under five), and no MP left
--     her pool (Control is free);
--   RULE list: her next window is the control window (w7e62cc set) and its
--     four rows are the body's MonsterControl record from the ROM, each greyed
--     exactly when its MP price is above the body's MP (SetControlCmd);
--   RULE act: she picks the last row that is not greyed (the body's most
--     special attack it can pay for): Cmd_0e takes its
--     controlled arm and the body itself is dispatched (_c21554, y its entity)
--     with that row's attack; as in FF6 nobody's MP pays for it (the queued
--     action is RELM's $0E, which GetMPCost prices at 0: the grey only gates
--     the pick); RELM's bank again as an unboosted turn's.
-- Mutant cmdnoboost (Ot6CmdNoBoost an rtl: the raised point is charged) is red
-- at "RULE noboost".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local RELM, MUSTACHE = 0x08, 0xD7
local CMD_SKETCH, CMD_CONTROL = 0x0D, 0x0E
local MCTL = H.sym("MonsterControl") & 0x3FFFFF
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF

local function present(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 end
local function live(s) return present(s) and H.readWord(0x3BFC + s * 2) > 0 end
local function monId(s) return H.readWord(0x1FF9 + 8 + s * 2) end
local function cmds(a)
  local t = {}
  for r = 0, 3 do t[r] = H.readByte(0x202E + a * 12 + r * 3) end
  return t
end

local seat, stage, battles, mode, rec, body = nil, 1, 0, nil, nil, nil
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local log = {}       -- what the engine did, per Cmd_0e of RELM's
local ctlList        -- the control window as RELM's window showed it

local watchCtl
local function arm()
  emu.addMemoryCallback(function()
    if seat == nil then return end
    local y = emu.getState()["cpu.y"] & 0xFF
    if y ~= seat * 2 then return end
    local e = seat * 2
    log[#log + 1] = { f = H.frame, controlling = (H.readByte(0x3EF9 + e) & 0x10) ~= 0, b6 = H.readByte(0xB6),
      bank0 = H.readByte(0x3E9C + e), pend = H.readByte(0x3E9D + e), mp0 = H.readWord(0x3C08 + e),
      target = H.readByte(0x32B8 + e) }
  end, emu.callbackType.exec, H.sym("Cmd_0e"), H.sym("Cmd_0e"))
  emu.addMemoryCallback(function()
    local l = log[#log]
    if l == nil or not l.controlling or l.dispatch ~= nil or H.frame - l.f > 2 then return end
    local st = emu.getState()
    local y = st["cpu.y"] & 0xFF
    l.dispatch = { y = y, b6 = H.readByte(0xB6), mp = H.readWord(0x3C08 + y) }
  end, emu.callbackType.exec, H.sym("_c21554"), H.sym("_c21554"))
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    local l = log[#log]
    if l == nil or l.ended or seat == nil or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    l.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
  emu.addEventCallback(function() watchCtl() end, emu.eventType.startFrame)
end

-- the last Cmd_0e of hers, settled 30 frames past its action's end
local function settled()
  local l = log[#log]
  if l == nil or l.judged or l.ended == nil or H.frame <= l.ended + 30 then return nil end
  if l.bank1 == nil then
    local e = seat * 2
    l.bank1, l.mp1 = H.readByte(0x3E9C + e), H.readWord(0x3C08 + e)
    l.held = (H.readByte(0x3EF9 + e) & 0x10) ~= 0
    l.heldTarget = H.readByte(0x32B8 + e)
  end
  return l
end

local function unboosted(l, what)
  local regen = l.bank0 < 5 and 1 or 0
  H.assertEq(l.bank1, l.bank0 + regen, string.format("RULE noboost: %s: the bank ends as an unboosted turn's "
    .. "(%d -> %d, %d pending at the command)", what, l.bank0, l.bank0 + regen, l.pend))
  H.assertEq(l.mp1, l.mp0, string.format("RULE noboost: %s: no MP left RELM's pool (Control is free)", what))
end

-- the control window's rows, read as her window opens (the kit's onList is
-- not called for a command with no list, so read it from the tick below)
local function readCtl(a, s)
  local id = monId(s)
  local mp = H.readWord(0x3C08 + 8 + s * 2)
  local rows = {}
  for r = 0, 3 do
    local atk = H.readByte(0x205E + a * 12 + r * 3)
    local flags = H.readByte(0x205E + a * 12 + r * 3 + 1)
    local rom = H.readRomByte(MCTL + id * 4 + r)
    local cost = rom ~= 0xFF and H.readRomByte(MAGICPROP + rom * 14 + 5) or 0
    rows[r] = { atk = atk, grey = (flags & 0x80) ~= 0, rom = rom, cost = cost }
  end
  return { id = id, mp = mp, rows = rows }
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 12, true, "Control taken and used within 12 battles")
  seat, plan, mode, body, ctlList = nil, {}, "play", nil, nil
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == RELM then seat = s end end
  H.assertEq(seat ~= nil, true, "RELM is seated")
  local c = cmds(seat)
  H.log(string.format("[control] battle %d: RELM seat %d, commands %02X %02X %02X %02X; MP %d bank %d", battles,
    seat, c[0], c[1], c[2], c[3], H.readWord(0x3C08 + seat * 2), H.readByte(0x3E9C + seat * 2)))
  local has = {}
  for r = 0, 3 do has[c[r]] = true end
  H.assertEq(has[CMD_CONTROL] == true and has[CMD_SKETCH] == nil, true,
    "RULE row: with the Mustache RELM's command rows hold Control ($0E) and no Sketch ($0D)")
  local ids = {}
  for s = 0, 5 do
    if live(s) then
      ids[#ids + 1] = string.format("%d:$%03X", s, monId(s))
      body = body or s
    end
  end
  H.log("[control] bodies " .. table.concat(ids, " "))
  if H.readWord(0x3BF4 + seat * 2) == 0 or (H.readByte(0x3EE4 + seat * 2) & 0xE2) ~= 0 then
    mode = "fightout"
    H.log("[control] RELM cannot act: fought out")
    return
  end
  stage = 1
  plan = { { who = RELM, cmd = CMD_CONTROL, boost = 1, bank = 1, slot = body } }
end

-- after each kitBattle pass in the battle: what happened, and the next entry
local function judge()
  local k1 = H.vars.kit[1]
  if stage == 2 and k1 ~= nil and k1.refusedSeen then
    -- her window was not the control window: the control ended before it
    -- (the body hit her, or fell): taken again
    H.log("[control] the control ended before RELM's next window: Control is taken again")
    stage = 1
    plan = { { who = RELM, cmd = CMD_CONTROL, boost = 1, bank = 1, slot = body } }
    if not live(body) then
      for s = 0, 5 do if live(s) then body = s; plan[1].slot = s; break end end
    end
    return true
  end
  local l = settled()
  if l == nil then return false end
  l.judged = true
  if stage == 1 then
    H.assertEq(l.controlling, false, "RULE take: the Control turn ran Cmd_0e's attempt (RELM held no control yet)")
    H.assertEq(l.pend, 1, "RULE take: Control ran with the one point raised on the command window pending")
    unboosted(l, "the Control attempt at 1 BP")
    H.log(string.format("[control] f%d Control on slot %d: %s (bank %d -> %d, MP %d -> %d)", l.f, body,
      l.held and "taken" or "missed", l.bank0, l.bank1, l.mp0, l.mp1))
    if not l.held then
      plan = { { who = RELM, cmd = CMD_CONTROL, boost = 1, bank = 1, slot = body } }
      if not live(body) then
        for s = 0, 5 do if live(s) then body = s; plan[1].slot = s; break end end
      end
      return true
    end
    H.assertEq(l.heldTarget, 8 + body * 2, string.format("RULE take: $32B8 names the body controlled (slot %d)",
      body))
    stage = 2
    plan = { { who = RELM, cmd = CMD_CONTROL, ctlRow = -1, self = true } }
    return true
  elseif stage == 2 then
    if ctlList == nil then
      H.log("[control] the control ended before RELM's next window: Control is taken again")
      stage = 1
      plan = { { who = RELM, cmd = CMD_CONTROL, boost = 1, bank = 1, slot = body } }
      return true
    end
    H.assertEq(l.controlling, true, "RULE act: the turn ran Cmd_0e's controlled arm")
    H.assertEq(l.dispatch ~= nil, true, "RULE act: the controlled body was dispatched (_c21554)")
    H.assertEq(l.dispatch.y, 8 + body * 2, string.format("RULE act: the body acting is the one controlled "
      .. "(entity $%02X)", 8 + body * 2))
    local want = ctlList.rows[ctlList.pick].rom
    H.assertEq(l.dispatch.b6, want, string.format("RULE act: the body uses the row picked, attack $%02X", want))
    unboosted(l, "the controlled turn")
    local cost = ctlList.rows[ctlList.pick].cost
    local mp1 = H.readWord(0x3C08 + l.dispatch.y)
    H.assertEq(mp1, l.dispatch.mp, string.format("RULE act: the body's MP is not charged for the attack's %d MP, as in "
      .. "FF6 (the action queued is RELM's command $0E, which GetMPCost prices at 0; the grey only gates the pick)",
      cost))
    H.log(string.format("[control] f%d the body (slot %d) used attack $%02X under RELM's control; bank %d -> %d, "
      .. "MP %d", l.f, body, l.dispatch.b6, l.bank0, l.bank1, l.mp1))
    stage = 3
    return true
  end
  return false
end

-- RELM's control window, read once as it opens (a tick beside the kit's)
watchCtl = function()
  if stage ~= 2 or ctlList ~= nil or seat == nil then return end
  if H.readByte(0x7BCA) == 0 or (H.readByte(0x62CA) & 3) ~= seat or H.readByte(0x7BC2) ~= 0x05 then return end
  if H.readByte(0x62CC + seat) == 0 then return end
  H.assertEq(live(body), true, "RULE list: the controlled body stands as her control window opens")
  local c = readCtl(seat, body)
  local t = {}
  c.pick = nil
  for r = 0, 3 do
    local w = c.rows[r]
    t[#t + 1] = string.format("%d:$%02X%s(rom $%02X, %d MP)", r, w.atk, w.grey and "/grey" or "", w.rom, w.cost)
    H.assertEq(w.atk, w.rom, string.format("RULE list: row %d is the body's MonsterControl entry $%02X (monster $%03X)",
      r, w.rom, c.id))
    if w.rom ~= 0xFF then
      H.assertEq(w.grey, w.cost > c.mp, string.format("RULE list: row %d is greyed exactly when its %d MP is above "
        .. "the body's %d", r, w.cost, c.mp))
      if not w.grey then c.pick = r end
    end
  end
  H.log(string.format("[control] f%d the control window for monster $%03X (MP %d): %s; picking row %s", H.frame, c.id,
    c.mp, table.concat(t, " "), tostring(c.pick)))
  H.assertEq(c.pick ~= nil, true, "RULE list: a row the body can pay for (its first, the plain attack, costs nothing)")
  c.mp0 = c.mp
  ctlList = c
  plan[1].ctlRow = c.pick
  H.screenshot("control_window")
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

local function relic(ch, s) return H.readByte(0x1600 + 37 * ch + 0x1F + s) end

H.run({ maxFrames = 900000 }, {
  H.bootCheckpoint("wor-gogo-v1"),
  H.waitUntil(function() return H.worldSettled() end, 1200, "world settled", 5),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + RELM) & 7) ~= 0, true, "RELM is in the party (wor-gogo-v1)")
    H.assertEq(H.invCountOf(MUSTACHE) > 0, true, "a Fake Mustache is in the bag (the Zone Eater's chest, wor_belly)")
    H.assertEq(relic(RELM, 4) ~= MUSTACHE and relic(RELM, 5) ~= MUSTACHE, true, "RELM does not wear it yet")
  end),
  H.equipLoadout(RELM, { { 5, MUSTACHE } }, { tag = "RELM: Fake Mustache" }),
  H.waitUntil(function() return H.worldSettled() and H.worldHasControl() end, 1800, "back on the map", 5),
  H.call(function()
    H.assertEq(relic(RELM, 5), MUSTACHE, "RELM wears the Fake Mustache")
    local x, y = H.worldX(), H.worldY()
    home = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if away == nil and H.worldBfs(x + d[1], y + d[2]) then away = { x + d[1], y + d[2] } end
    end
    H.assertEq(away ~= nil, true, "a walkable world tile beside the party")
    arm()
  end),
  H.driveUntil(function() return stage > 2 end, 880000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "control" }), lap(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 900, "battle up", 5),
    H.call(decide),
    H.cond(function() return mode == "fightout" end, { H.fightBattleByMenu(40000) }, {
      H.driveUntil(function() return stage > 2 or not H.battleLoadStarted() end, 120000, {
        (function()
          local kb = H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 30000,
            planDone = function()
              watchCtl()
              local k1 = H.vars.kit[1]
              return settled() ~= nil or (k1 ~= nil and k1.refusedSeen)
            end })
          return kb
        end)(),
        H.call(function()
          if not H.battleLoadStarted() then return end
          if not judge() then H.log("[control] the turn did not settle: played again") end
        end),
      }, "RELM's Control and her controlled turn"),
      H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    }),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "Control taken and used"),
  H.logStep("[control] PASS: with the Fake Mustache RELM's row is Control; it takes a body at no MP and drops the "
    .. "raised point; her window becomes the body's control list from the ROM, and the body acts on her pick"),
})
