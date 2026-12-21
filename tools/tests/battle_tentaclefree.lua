-- @suite savestate=atma_entry slow
-- battle_tentaclefree.lua -- a Tentacle that holds a member, broken by every other road, and the two deaths around a
-- hold (#569; docs/design/bosses-wor.md block 1; battle_tentacles breaks the holder with a Fight).
--
-- Every break of a Tentacle frees the member it holds (OT6_FUSE_RELEASE, Ot6FuseRelease queues its Discard), by
-- whatever took the last shield: each road enters Ot6HitBroke from its own place, with its own register widths and its
-- own action half done.  And Seize is queued by the body's turn and runs later: the member can die in between.
--
-- The formation is STAGED (battle_tentacles4's way): the party walks into a random battle and LoadBattleProp is handed
-- 454, the Tentacles.  Two parties: atma_entry's (LOCKE, CELES, STRAGO, MOG) and gau_joined's (SABIN, CYAN, GAU),
-- whose CYAN has Cleave.  Each case plays from a snapshot at its battle's open.  One member, who is not the case's
-- actor, is the only one Slowed (DECLARED), so one body announces on that seat, Seizes and holds; then:
--   filch     LOCKE's Filch takes the holder's last shield;
--   break     CELES's Break does;
--   tick      a poison tick on a body weak to poison does (DECLARED: the weakness and the Poison), with no one's action;
--   strip     CYAN's Cleave does, on a death-immune holder (DECLARED: the immunity; $11B has it, the others do not),
--             before its cut lands;
--   killed    a Fight takes the last shield and the last HP at once (DECLARED: 1 HP).
--   cleaved   (no break) CYAN's Cleave kills a holder open to Death (DECLARED: $11B's immunity cleared): the body's own
--             dying Discard, vanilla's, frees the member.
-- In each: the break is the holder's, Ot6FuseRelease ran for it with the member held, the member is freed (its seize
-- attacker and its bit in $3403) within 900 frames, no seat's hold names the broken body, and the freed member then
-- takes a turn of his own.
--   queued    the announced member dies after the fire block has passed him (Ot6SeizeCond says "can still be held") and
--             before the Seize is dispatched (DECLARED: HP 0 and Wound written as that test returns): no one is held,
--             neither the dead member nor anyone the line did not name, the claim is gone, and the body takes turns
--             again.
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt): the formation; every body's gauge held at 63 but the
-- holder's, staged to 1 with every class a key; each standing member's HP at 9,999 and the actor's MP at 999;
-- the Slow; and the writes named above.  A mechanism test, not play.
-- Mutant: tentrelease (every Tentacle row's RELEASE flag off) is red at "RULE freed".
local H = dofile("tools/tests/lib/ot6.lua")
local WRITE = { byte = function(a, v) H.writeByte(a, v) end, word = function(a, v) H.writeWord(a, v) end }

local SPECIES = { 0x11B, 0x13C, 0x13D, 0x13E }
local SEIZE, FORMATION = 0xC8, 454
local LOCKE, CYAN, CELES = 0x01, 0x02, 0x06
local function rb(a) return H.readByte(a) end
local Ws = {}
for _, sp in ipairs(SPECIES) do Ws[#Ws + 1] = H.fuseWatch(sp, WRITE) end
local S, C = {}, { name = "-" }
local staged, on = false, false
local acts, releases = {}, {}
local function say(s) H.log(string.format("[tentaclefree] f%d %s: %s", H.frame, C.name, s)) end
local function up() return H.battleLoadStarted() end
local function heldBy(seat) return rb(0x3359 + 2 * seat) end
local function seatOf(id) for i = 0, 3 do if rb(0x3ED8 + 2 * i) == id then return i end end end
local function holder()
  for _, W in ipairs(Ws) do if W.ent() and heldBy(C.seat) == W.ent() then return W end end
end

local function watchers()
  local lb = H.sym("LoadBattleProp")
  emu.addMemoryCallback(function()
    if staged then return end
    staged = true
    H.log(string.format("[tentaclefree] f%d the battle's formation $%03X -> %d (the Tentacles), staged at "
      .. "LoadBattleProp", H.frame, H.readWord(0x11E0) & 0x7FFF, FORMATION))
    WRITE.word(0x11E0, FORMATION)
  end, emu.callbackType.exec, lb, lb)
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x < 8 then acts[#acts + 1] = { f = H.frame, seat = x // 2, cmd = rb(0xB5) } end
  end, emu.callbackType.exec, H.sym("_dispatcher"), H.sym("_dispatcher"))
  emu.addMemoryCallback(function()
    local y = emu.getState()["cpu.y"] & 0xFF
    releases[#releases + 1] = { f = H.frame, ent = y, held = rb(0x3358 + y) }
  end, emu.callbackType.exec, H.sym("Ot6FuseRelease"), H.sym("Ot6FuseRelease"))
  -- the fire block's test, as it returns "can still be held" (Ot6AICondSeize's rts): the queued case's moment
  local pend
  emu.addMemoryCallback(function()
    pend = { ent = emu.getState()["cpu.y"] & 0xFF, seat = rb(0x3A2E) - 1, mode = rb(0x3A2F) }
  end, emu.callbackType.exec, H.sym("Ot6SeizeCond"), H.sym("Ot6SeizeCond"))
  local ret = H.sym("Ot6AICondSeize") + 4
  emu.addMemoryCallback(function()
    local t = pend
    pend = nil
    if t == nil or t.mode ~= 1 or (emu.getState()["cpu.ps"] & 1) == 0 then return end
    if on and C.name == "queued" and t.seat == C.seat and C.killF == nil then
      C.killF, C.killEnt = H.frame, t.ent
      WRITE.word(0x3BF4 + 2 * C.seat, 0)
      WRITE.byte(0x3EE4 + 2 * C.seat, rb(0x3EE4 + 2 * C.seat) | 0x80)      -- (DECLARED: the engine's corpse shape)
      say(string.format("the fire block of the body at $%02X passed; seat %d's member felled before the Seize runs",
        t.ent, C.seat + 1))
    end
  end, emu.callbackType.exec, ret, ret)
  emu.addEventCallback(function()
    if not on or not up() then return end
    for _, W in ipairs(Ws) do
      local e = W.ent()
      if e and e ~= C.breaking and rb(0x3E88 + e) == 0 and rb(0x3E38 + e) ~= 63 then WRITE.byte(0x3E38 + e, 63) end
    end
    for i = 0, 3 do
      if rb(0x3ED8 + 2 * i) ~= 0xFF then
        local s3 = rb(0x3EF8 + 2 * i)
        -- (the member's Slow until a body holds him; no one else's, so no other seat is claimed)
        local want = (i == C.seat and C.slow) and (s3 | 0x04) or (s3 & 0xFB)
        if want ~= s3 then WRITE.byte(0x3EF8 + 2 * i, want) end
      end
    end
    if C.actorSeat then WRITE.word(0x3C08 + 2 * C.actorSeat, 999) end
    -- (CYAN's record max MP at Cleave's price, so his 3-BP row is Cleave: Ot6CleaveReady)
    if H.readWord(0x1659) & 0x3FFF < 999 then WRITE.word(0x1659, 999) end
  end, emu.eventType.endFrame)
end

local function defendUntil(pred, max)
  return H.lazy(function()
    local t0 = H.frame
    return H.kitBattle({}, { idle = "defend", care = false, maxFrames = max + 600,
      giveUp = function() return not up() or pred() or H.frame - t0 >= max end })
  end)
end
local function open(name, who)
  return H.seqStep({
    H.fuseRestore(S, name),
    H.call(function()
      C = { name = name, slow = true }
      acts, releases = {}, {}
      if who then
        C.actorSeat = seatOf(who)
        H.assertEq(C.actorSeat ~= nil, true, string.format("%s: character $%02X is seated (the fixture's party)", name,
          who))
      end
      for i = 0, 3 do if C.seat == nil and rb(0x3ED8 + 2 * i) ~= 0xFF and i ~= C.actorSeat then C.seat = i end end
      for _, W in ipairs(Ws) do W.reset(); W.on = true; W.pin = { party = true } end
      on = true
      say(string.format("from the battle's open; seat %d's member (char $%02X) is the one Slowed", C.seat + 1,
        rb(0x3ED8 + 2 * C.seat)))
    end),
    -- (TENTFREE_IDLE, a lab's global: idle frames here, so each case's draws fall otherwise; unset in the suite)
    H.waitFrames(rawget(_G, "TENTFREE_IDLE") or 0),
  })
end
-- the writes that stage a holder, undone if he lets go by his own script before the case's break comes
local function stage(kind, at, v)
  C.undo[#C.undo + 1] = { kind, at, kind == "word" and H.readWord(at) or rb(at) }
  WRITE[kind](at, v)
end
local function toHold()
  return H.seqStep({
    defendUntil(function() return holder() ~= nil end, 40000),
    H.call(function()
      C.W, C.undo = holder(), {}
      H.assertEq(C.W ~= nil, true, C.name .. ": a Tentacle holds the Slowed member (the case's precondition)")
      C.slow = false
      C.breaking = C.W.ent()
      C.nBreaks, C.relAt = #C.W.breaks, #releases
      say(string.format("$%03X holds seat %d; its gauge staged to 1, every class a key", C.W.species, C.seat + 1))
      stage("byte", 0x3E9C + C.breaking, 0x3F)
      stage("byte", 0x3E38 + C.breaking, 1)
    end),
  })
end
local function down(e)
  return (rb(0x3AA0 + e) & 1) == 0 or H.readWord(0x3BF4 + e) == 0 or (rb(0x3EE4 + e) & 0xC2) ~= 0
end
-- after the break (or the kill): the member freed, and a turn of his own
local function freed(road)
  return H.seqStep({
    -- (the break's frame can end between Ot6HitBroke and the release: wait for the release itself, or the fall)
    H.waitUntilSoft(function()
      if C.kills then return down(C.breaking) end
      for k = C.relAt + 1, #releases do if releases[k].ent == C.breaking then return true end end
    end, 60, "released"),
    H.call(function()
      C.actsAt = #acts
      if C.kills then
        H.assertEq(down(C.breaking), true, string.format("%s: %s killed the holder", C.name, road))
        H.assertEq(#C.W.breaks, C.nBreaks, C.name .. ": and broke nothing")
        C.brkF = H.frame
        return
      end
      H.assertEq(#C.W.breaks > C.nBreaks, true, string.format("%s: %s took the holder's last shield", C.name, road))
      C.brkF = C.W.breaks[#C.W.breaks].f
      local r
      for k = C.relAt + 1, #releases do if releases[k].ent == C.breaking then r = releases[k] end end
      H.assertEq(r ~= nil and r.held == 2 * C.seat, true, C.name .. ": the release ran for the broken body, which held "
        .. "the member")
    end),
    defendUntil(function() return heldBy(C.seat) == 0xFF end, 900),
    H.call(function()
      H.assertEq(heldBy(C.seat), 0xFF, "RULE freed: " .. C.name .. ": the member's seize attacker is cleared")
      H.assertEq(rb(0x3403) & (1 << C.seat), 1 << C.seat, "RULE freed: " .. C.name .. ": the member's bit is back in "
        .. "$3403")
      for i = 0, 3 do
        if rb(0x3ED8 + 2 * i) ~= 0xFF then
          H.assertEq(heldBy(i) ~= C.breaking, true, string.format("RULE freed: %s: seat %d is not held by the broken "
            .. "body", C.name, i + 1))
        end
      end
      C.freeF = H.frame
      say(string.format("freed %d frames after the %s", C.freeF - C.brkF, C.kills and "kill" or "break"))
    end),
    defendUntil(function()
      for k = C.actsAt + 1, #acts do if acts[k].seat == C.seat and acts[k].f > C.freeF then return true end end
      return false
    end, 6000),
    H.call(function()
      local a
      for k = C.actsAt + 1, #acts do
        if a == nil and acts[k].seat == C.seat and acts[k].f > C.freeF then a = acts[k] end
      end
      H.assertEq(a ~= nil, true, "RULE acts: " .. C.name .. ": the freed member takes a turn of his own")
      say(string.format("PASS (%s): the freed member dispatched command $%02X %d frames later", road, a.cmd,
        a.f - C.brkF))
    end),
  })
end
-- `entry`: the actor's plan entry, aimed at the holder; before(): the case's own staging, once the member is held.
-- A hold ends by itself when the body's script Discards, and how soon the actor's turn comes is the draw's: a holder who
-- let go first is put back as he was, and the next hold is waited for, HOLDS of them at most.
local HOLDS = 8
local function ended() return #C.W.breaks > C.nBreaks or (C.kills and down(C.breaking)) end
local function broke(name, road, entry, before, kills)
  local try = H.seqStep({
    toHold(),
    H.call(function() C.kills = kills; if before then before() end end),
    H.lazy(function()
      local plan, t0 = {}, H.frame
      if entry then
        -- (the same action again should one miss: Filch and Break take no hit roll, a Fight's can fail)
        for k = 1, 6 do
          plan[k] = { who = entry.who, cmd = entry.cmd, row = entry.row, spell = entry.spell, direct = entry.direct,
            boost = entry.boost or 0, slot = not entry.direct and C.W.slot() or nil }
        end
      end
      return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = 20600,
        giveUp = function()
          return not up() or ended() or heldBy(C.seat) ~= C.breaking or H.frame - t0 >= 20000
        end })
    end),
    H.call(function()
      C.tries = (C.tries or 0) + 1
      if ended() or heldBy(C.seat) == C.breaking then C.ready = true return end
      say(string.format("hold %d: $%03X let go by itself before %s came; the next hold is waited for", C.tries,
        C.W.species, road))
      H.assertEq(C.tries < HOLDS, true, string.format("%s: %s came while the member was held, within %d holds", name, road,
        HOLDS))
      for k = #C.undo, 1, -1 do WRITE[C.undo[k][1]](C.undo[k][2], C.undo[k][3]) end
      C.breaking, C.slow = nil, true
    end),
  })
  return H.seqStep({
    open(name, entry and entry.who),
    H.driveUntil(function() return C.ready end, 400000, { try }, name .. ": " .. road .. " comes while the member is held"),
    freed(road),
  })
end
local queued = H.seqStep({
  open("queued"),
  defendUntil(function() return C.killF ~= nil end, 40000),
  H.call(function()
    H.assertEq(C.killF ~= nil, true, "queued: a fire block passed the member before he fell (the case's precondition)")
    C.slow = false
    for _, W in ipairs(Ws) do if W.ent() == C.killEnt then C.W = W end end
    C.turnAt = #C.W.turns
  end),
  defendUntil(function() return #C.W.turns >= C.turnAt + 2 end, 12000),
  H.call(function()
    local W, n = C.W, 0
    for _, c in ipairs(W.cmds) do
      if c.f >= C.killF and c.cmd == 0x0C and c.arg == SEIZE then
        n = n + 1
        say(string.format("its Seize was dispatched at f%d, targets $%02X", c.f, c.tchars))
      end
    end
    if n == 0 then say("its Seize was not dispatched") end
    for i = 0, 3 do
      if rb(0x3ED8 + 2 * i) ~= 0xFF then
        H.assertEq(heldBy(i) ~= C.killEnt, true, string.format("RULE queued: seat %d (%s) is not held by the body whose "
          .. "member died", i + 1, i == C.seat and "the dead member" or "a member the line did not name"))
      end
    end
    H.assertEq(rb(0x3403) & (1 << C.seat), 1 << C.seat, "RULE queued: the dead member is not seized ($3403)")
    H.assertEq(rb(0x3DAC + C.killEnt) & 0x8F, 0, "RULE queued: the body holds no one (switch 7) and its claim is gone")
    H.assertEq(#W.turns >= C.turnAt + 2, true, "RULE queued: the body takes turns again")
    say("PASS")
  end),
})

local function boot(load)
  return H.seqStep({
    H.call(function() on = false; staged = false; for _, W in ipairs(Ws) do W.on = false end end),
    H.waitFrames(20),
    load,
    H.waitFrames(30),
  })
end
local function snapped()
  return H.seqStep({
    H.waitUntil(function() return H.battleActive() end, 3000, "the staged battle is up", 2),
    H.call(function()
      H.assertEq(staged, true, "the formation was staged at LoadBattleProp")
      for _, W in ipairs(Ws) do
        H.assertEq(W.slot() ~= nil, true, string.format("the Tentacle $%03X stands", W.species))
      end
    end),
    H.fuseSnap(S),
    H.waitFrames(2),
  })
end
local flip = false
H.run({ maxFrames = 400000 }, {
  H.call(watchers),
  boot(H.loadState("build/states/atma_entry.mss.lua")),
  H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "field control in Kefka's Tower"),
  H.paceToEncounter("tentaclefree", 0),
  snapped(),
  broke("filch", "LOCKE's Filch", { who = LOCKE, cmd = 0x05, row = 0x57 }),
  broke("break", "CELES's Break", { who = CELES, cmd = 0x02, spell = 0x0C }),
  broke("tick", "a poison tick", nil, function()
    local e = C.breaking
    stage("byte", 0x3BE0 + e, rb(0x3BE0 + e) | 0x08)           -- (DECLARED: weak to poison, and neither absorbs nor
    stage("byte", 0x3BCC + e, rb(0x3BCC + e) & 0xF7)           --   nullifies nor halves it)
    stage("byte", 0x3BCD + e, rb(0x3BCD + e) & 0xF7)
    stage("byte", 0x3BE1 + e, rb(0x3BE1 + e) & 0xF7)
    stage("byte", 0x3EE4 + e, rb(0x3EE4 + e) | 0x04)           -- (DECLARED: Poison)
    say("the holder made weak to poison and Poisoned")
  end),
  broke("killed", "the killing Fight", { who = LOCKE, cmd = 0x00 }, function()
    stage("word", 0x3BF4 + C.breaking, 1)                     -- (DECLARED: the holder's HP to 1)
  end),
  queued,
  boot(H.loadState("build/states/gau_joined.mss.lua")),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control on the Veldt"),
  H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.call(function()
      if H.battleLoadStarted() or not H.worldHasControl() then H.setPad({}) return end
      if not H.worldAligned() then return end
      flip = not flip
      H.setPad({ [flip and "left" or "right"] = true })
    end),
  }, "a Veldt encounter fires"),
  H.call(function() H.setPad({}) end),
  snapped(),
  broke("strip", "CYAN's Cleave", { who = CYAN, cmd = 0x07, row = 0x5C, direct = true, boost = 3 }, function()
    stage("byte", 0x3AA1 + C.breaking, rb(0x3AA1 + C.breaking) | 0x04)   -- (DECLARED: death-immune)
  end),
  broke("cleaved", "CYAN's Cleave", { who = CYAN, cmd = 0x07, row = 0x5C, direct = true, boost = 3 }, function()
    stage("byte", 0x3AA1 + C.breaking, rb(0x3AA1 + C.breaking) & 0xFB)   -- (DECLARED: open to Death)
    stage("byte", 0x3E38 + C.breaking, 63)                            -- (and no break rides the cut)
  end, true),
  H.logStep("[tentaclefree] PASS: a held member is freed whatever breaks or kills the holder, and a Seize whose member "
    .. "died holds no one"),
})
