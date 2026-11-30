-- @suite slow
-- battle_bumrush.lua -- SABIN's divine, Bum Rush (#388): what a full boost buys him.
--
-- kits.md ("Divines", "Sabin"): the Blitz list's eighth row, taught by Duncan in the World of Ruin.  Its one gate
-- is three points pending (Ot6BushidoRowGrey's blitz arm greys it under three and the A button refuses it, the
-- grey Master's Mark and Jackpot take); at three it is the row at the full boost: four blunt blows
-- (Ot6HitCountTbl: the multi-attack counter $3a70 set to 3), each at Ot6BoostDmg's x8, for 99 MP.  Blitz commits
-- from the list (no target select), so a pick is never taken back; the command's own check (Ot6BlitzTake) turns
-- a copy read under three points (a Gogo's Mimic) into Pummel, and a random Blitz (Muddle, Charm, the
-- Colosseum) never picks it (Ot6RandBlitzBits, checked here in the built ROM).
--
-- Played: Continue wor-gau-v1 (SABIN, GAU, TERRA and CELES by Duncan's house, Bum Rush just taught), pace two
-- world tiles into a random battle, and play SABIN's turns through the real menu (H.kitBattle; Defends bank the
-- points, everyone else Defends).  Nothing is written.  Per battle, SABIN able to act and holding 99 MP:
--   1. the row at 2 BP: drawn at 99 MP, refused at the list (it buzzes, the list stays up); then at 3 BP,
--      confirmed: the command ran Bum Rush (Ot6BlitzTake left $b6 at $64) at 3 BP pending, set the multi-attack
--      counter to 3 (four blows) and landed at least one (Ot6HitJoin), cost 99 MP and the bank's three points;
--   2. a second Bum Rush in the next battle SABIN can afford one: the same (a divine is not once a battle, and the
--      bank, not a flag, paces it).
-- In each, every landed blow (Ot6HitJoin) on an unbroken body with a shield left took exactly one, whatever its
-- keys (#388's second call: Ot6BumRushTake, keyless; a body that keys blunt loses it to the class chip
-- instead), and the body is Broken exactly when the blows took its last.  The monsters by Duncan's house all key
-- blunt, so main's ROM passes here (the class chip takes the same one); the bumrush_double mutant (two a blow)
-- is red: build/attempts/wt/v041-divines-2/mx/mx3/.  The keyless take's behavioural red, a body that does not
-- key blunt losing one shield a landed blow, is battle_bumrushmimic's (a staged body in the factory's battles).
-- (#554) The script plays the Bum Rush animation once: each blow after the first is a folded strike (command $04,
-- Ot6GfxCmdFold: no animation, a beat), and each landed blow has its numeral; v0.49's ROM plays it once a blow.
-- MP is a soft precondition, topped up the way a player would (field care between battles), and asserted at each
-- battle's start.  A battle SABIN cannot act in, or one that ends before the action resolves, is fought out and
-- not counted.
-- Old-ROM red and mutants: build/attempts/wt/v041-cleave-bumrush/bumrush/mx/ (main's ROM fails at load, its symbols
-- lacking Ot6BlitzTake; each mutant fails at run time on the assertion it moves).
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local SABIN, CMD_BLITZ = 0x05, 0x0A
local BUMRUSH, PUMMEL = 0x64, 0x5D
local BUMRUSH_MP = 99
local SH_CUR, BRK_TICKS, BP_CLASS = 0x3E38, 0x3E88, 0x3E9C   -- OT6_SHIELD_CUR, OT6_BROKEN_TICKS, OT6_BP_CLASS
local BLUNT = 0x04                                             -- Bum Rush's class (Ot6SkillClassTbl: Blunt, #566; bludgeon until then)

local seat, rec, recs, stage, battles, mode = nil, nil, {}, 1, 0, nil
local dmg, laterBroken = nil, 0   -- #571: every blow against the damage rule; blows landing on a body Broken earlier in the action
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })
local function sabinX() return (emu.getState()["cpu.x"] & 0xFF) == seat * 2 end
local function sabinY() return (emu.getState()["cpu.y"] & 0xFF) == seat * 2 end

local function arm()
  -- #571: each blow of the measured action, judged by the library's rule (H.dmgWatch): the blow that breaks
  -- a body lands unbroken (x1.3 where it keys blunt), the blows after it in the same action on a Broken body, x2
  dmg = H.dmgWatch({ tag = "bumrush-dmg", filter = function(h)
    if rec == nil or rec.ran == nil or rec.ended or h.char then return false end
    h.stage = stage
    return true
  end })
  -- the queue: Ot6AbilityCost prices SABIN's Blitz (cmd $0a in $3a7a, the row in $3a7b); the record opens here,
  -- before any charge, with the pool and the bank as the player left them
  local ac = H.sym("Ot6AbilityCost")
  emu.addMemoryCallback(function()
    if seat == nil or rec ~= nil or not sabinX() or H.readByte(0x3A7A) ~= CMD_BLITZ then return end
    local e = seat * 2
    rec = { row = H.readByte(0x3A7B), mp0 = H.readWord(0x3C08 + e), bank0 = H.readByte(0x3E9C + e),
      f = H.frame, sets = {}, hits = 0, blows = {} }
  end, emu.callbackType.exec, ac, ac)
  -- the command: Ot6BlitzTake's entry (A = the blitz's id, y = the attacker), what it leaves in $b6 at
  -- Ot6HitCount's entry, and the pending boost the gate reads
  local take, hc = H.sym("Ot6BlitzTake"), H.sym("Ot6HitCount")
  emu.addMemoryCallback(function()
    if rec == nil or rec.cmdId ~= nil or not sabinY() then return end
    rec.cmdId = emu.getState()["cpu.a"] & 0xFF
    rec.pend = H.readByte(0x3E9D + seat * 2)
  end, emu.callbackType.exec, take, take)
  emu.addMemoryCallback(function()
    if rec == nil or rec.cmdId == nil or rec.ran ~= nil then return end
    rec.ran = H.readByte(0xB6)
  end, emu.callbackType.exec, hc, hc)
  emu.addMemoryCallback(function(_, v)
    if rec == nil or rec.ran == nil or rec.ended then return end
    if v ~= 0xFF then rec.sets[#rec.sets + 1] = v end
  end, emu.callbackType.write, 0x7E3A70, 0x7E3A70)
  -- each landed blow (Ot6HitJoin, y = the body it lands on): the body's shields, Broken timer and whether it keys
  -- blunt, read as the blow enters the join (before any take)
  local join = H.sym("Ot6HitJoin")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ran == nil or rec.ended then return end
    rec.hits = rec.hits + 1
    local e = emu.getState()["cpu.y"] & 0xFF
    if e >= 8 and e < 0x14 then
      rec.blows[#rec.blows + 1] = { e = e, sh = H.readByte(SH_CUR + e), br = H.readByte(BRK_TICKS + e) ~= 0,
        keyed = (H.readByte(BP_CLASS + e) & BLUNT) ~= 0 }
    end
  end, emu.callbackType.exec, join, join)
  -- #554: the battle script the action queued, read as BtlGfx_04 starts to play it (the first after the
  -- command ran: ExecCmd plays it once the attack loop is done)
  local b4 = H.sym("BtlGfx_04")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ran == nil or rec.script ~= nil then return end
    local n = { name = 0, anim = 0, fold = 0, num = 0, codes = {} }
    for i = 0, 63 do
      local c, b1 = H.readByte(0x2D6E + i * 4), H.readByte(0x2D6F + i * 4)
      if c == 0xFF then break end
      n.codes[#n.codes + 1] = string.format("%02X", c)
      if c == 0x01 then n.name = n.name + 1
      elseif c == 0x06 and b1 == CMD_BLITZ then n.anim = n.anim + 1
      elseif c == 0x04 then n.fold = n.fold + 1
      elseif c == 0x0B then n.num = n.num + 1 end
    end
    rec.script = n
  end, emu.callbackType.exec, b4, b4)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if rec == nil or rec.ended or seat == nil or not sabinX() or rec.ran == nil then return end
    rec.ended = H.frame
    rec.after = {}
    for _, b in ipairs(rec.blows) do
      rec.after[b.e] = { sh = H.readByte(SH_CUR + b.e), br = H.readByte(BRK_TICKS + b.e) ~= 0 }
    end
  end, emu.callbackType.exec, ae, ae)
end
local function closed()
  if rec == nil or rec.ended == nil or H.frame <= rec.ended + 30 then return false end
  if rec.mp1 == nil then
    local e = seat * 2
    rec.mp1, rec.bank1 = H.readWord(0x3C08 + e), H.readByte(0x3E9C + e)
  end
  return true
end

local function judge()
  local r = rec
  H.log(string.format("[bumrush] stage %d: queued $%02X (f%d), command $%02X at %d BP pending, ran $%02X; $3a70 "
    .. "set to {%s}; %d Ot6HitJoin pass(es); MP %d -> %d, bank %d -> %d", stage, r.row, r.f, r.cmdId or 0,
    r.pend or -1, r.ran or 0, table.concat(r.sets, ","), r.hits, r.mp0, r.mp1, r.bank0, r.bank1))
  if stage == 1 then
    local k = H.vars.kit
    H.assertEq(k[1] ~= nil and k[1].refusedSeen, true, "at 2 BP the Bum Rush row was refused at the list")
  end
  H.assertEq(r.row, BUMRUSH, "the queue holds Bum Rush ($64)")
  H.assertEq(r.cmdId, BUMRUSH, "the command entered with Bum Rush")
  H.assertEq(r.pend, 3, "at three points pending")
  H.assertEq(r.ran, BUMRUSH, "and ran Bum Rush, not the Pummel fallback (Ot6BlitzTake)")
  H.assertEq(#r.sets >= 1 and r.sets[1] == 3, true, "the multi-attack counter was set to 3: four blows "
    .. "(Ot6HitCountTbl)")
  H.assertEq(r.hits >= 1, true, "the blows landed (Ot6HitJoin)")
  -- the take (#388): each landed blow on an unbroken body with a shield left takes one, keyed or not; the blow
  -- that takes the last breaks it, and the blows after land on a Broken body
  local want, first = {}, {}
  for _, b in ipairs(r.blows) do
    local w = want[b.e]
    if w == nil then
      w = { sh = b.sh, br = b.br, keyed = b.keyed, n = 0 }
      want[b.e], first[#first + 1] = w, b.e
    end
    w.n = w.n + 1
    if not w.br and w.sh > 0 then
      w.sh = w.sh - 1
      if w.sh == 0 then w.br = true end
    end
  end
  for _, e in ipairs(first) do
    local w, b0, got = want[e], nil, r.after[e]
    for _, b in ipairs(r.blows) do if b.e == e then b0 = b; break end end
    H.log(string.format("[bumrush] stage %d: slot %d (%s blunt): %d blow(s) landed on %d shield(s)%s -> %d "
      .. "shield(s)%s (want %d%s)", stage, (e - 8) // 2, w.keyed and "keys" or "does not key", w.n, b0.sh,
      b0.br and " Broken" or "", got.sh, got.br and " Broken" or "", w.sh, w.br and " Broken" or ""))
    H.assertEq(got.sh, w.sh, string.format("slot %d: each landed blow took one shield, whatever its keys (%s)",
      (e - 8) // 2, w.keyed and "it keys blunt" or "it does not key blunt"))
    H.assertEq(got.br, w.br, string.format("slot %d: Broken exactly when the blows took its last shield", (e - 8) // 2))
  end
  -- #554: one animation per use.  Every blow stays a pass (the takes above); the script plays the Bum Rush
  -- animation once, each later blow as a folded strike (command $04: no animation, a beat), with a numeral each.
  -- One body, so each landed blow is one pass's numeral.
  local n = r.script
  H.assertEq(n ~= nil, true, "the action's battle script was read as BtlGfx_04 played it")
  H.log(string.format("[bumrush] stage %d: script [%s]: %d name, %d Blitz animation(s), %d folded strike(s), "
    .. "%d numeral(s), %d blow(s) landed", stage, table.concat(n.codes, " "), n.name, n.anim, n.fold, n.num, r.hits))
  H.assertEq(n.anim, 1, "the script plays the Bum Rush animation ONCE (#554: once per blow before)")
  H.assertEq(n.fold, r.hits - 1, "each blow after the first is a folded strike: no animation")
  H.assertEq(n.num, r.hits, "and each landed blow has its numeral")
  -- #571: the blows against the damage rule; a blow on a body this action broke is x2 (its later hits)
  dmg.check(string.format("Bum Rush stage %d", stage))
  local brokeHere = {}
  for _, h in ipairs(dmg.hits) do
    if h.stage == stage then
      if h.broke then brokeHere[h.slot] = true
      elseif h.brk and brokeHere[h.slot] then
        laterBroken = laterBroken + 1
        H.log(string.format("[bumrush] stage %d: a later blow on slot %d, Broken by an earlier blow of this action: "
          .. "base %d -> %d (x%.2f)", stage, h.slot, h.din, h.dout, h.din > 0 and h.dout / h.din or 0))
        H.assertEq(h.dout, math.min(h.din * 2, 0xFFFF), "RULE broken-flat: a later blow of the action that broke "
          .. "the body lands on it Broken: x2")
      end
    end
  end
  H.assertEq(r.mp0 - r.mp1, BUMRUSH_MP, "Bum Rush cost 99 MP")
  H.assertEq(r.bank1, r.bank0 - 3, "the bank paid the full boost")
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 16, true, "the two Bum Rushes within 16 battles")
  seat, plan, mode, rec = nil, {}, "play", nil
  for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == SABIN then seat = s end end
  H.assertEq(seat ~= nil, true, "SABIN is seated")
  local e = seat * 2
  local mp = H.readWord(0x3C08 + e)
  H.log(string.format("[bumrush] battle %d, stage %d: SABIN seat %d MP %d bank %d", battles, stage, seat, mp,
    H.readByte(0x3E9C + e)))
  H.assertEq(mp >= BUMRUSH_MP, true, "SABIN holds 99 MP at the battle's start (the field care before it)")
  local can = H.readWord(0x3BF4 + e) > 0 and (H.readByte(0x3EE4 + e) & 0xE2) == 0
    and (H.readByte(0x3EE5 + e) & 0x18) == 0
  if not can then
    mode = "fightout"
    H.log("[bumrush] SABIN cannot act here: this battle is fought out and the next one taken")
    return
  end
  if stage == 1 then
    -- (the refused entry is not `direct`: kitBattle closes a direct entry at its first A, refused or not)
    plan = { { who = SABIN, cmd = CMD_BLITZ, row = BUMRUSH, boost = 2, refused = "list" },
             { who = SABIN, cmd = CMD_BLITZ, row = BUMRUSH, boost = 3, direct = true } }
  else
    plan = { { who = SABIN, cmd = CMD_BLITZ, row = BUMRUSH, boost = 3, direct = true } }
  end
end

local function onList(p)
  if p.boost ~= 2 or p.refused ~= "list" then return end
  -- the list packs the learned blitzes in ladder order (Ot6BlitzListOpen), so Bum Rush is the last cell drawn
  local cell = nil
  for i = 0, 7 do if H.readByte(0x4005 + i * 3) == BUMRUSH then cell = i end end
  H.assertEq(cell ~= nil, true, "the list draws Bum Rush ($64)")
  H.assertEq(H.readByte(0x4006 + cell * 3), BUMRUSH_MP, "it draws 99 MP")
  H.screenshot("bumrush_grey")
end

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

-- the random Blitz's mask, in the built ROM: RandBlitz's first instruction is a jsl to Ot6RandBlitzBits, which
-- loads the known blitzes and clears bit 7 (Bum Rush) before RandBit picks
local function randBlitzCheck()
  local rb = H.sym("RandBlitz") & 0x3FFFFF
  local bits = H.sym("Ot6RandBlitzBits")
  H.assertEq(H.readRomByte(rb), 0x22, "RandBlitz opens with a jsl")
  local to = H.readRomByte(rb + 1) | (H.readRomByte(rb + 2) << 8) | (H.readRomByte(rb + 3) << 16)
  H.assertEq(to, bits, "to Ot6RandBlitzBits")
  local b = bits & 0x3FFFFF
  local got = {}
  for i = 0, 6 do got[#got + 1] = string.format("%02X", H.readRomByte(b + i)) end
  H.log("[bumrush] Ot6RandBlitzBits: " .. table.concat(got, " "))
  H.assertEq(table.concat(got, " "), "7B AD 28 1D 29 7F 6B",
    "Ot6RandBlitzBits is tdc / lda $1d28 / and #$7f / rtl: the known blitzes but Bum Rush")
end

H.run({ maxFrames = 600000 }, {
  H.bootCheckpoint("wor-gau-v1"),
  H.call(function()
    arm()
    randBlitzCheck()
    H.assertEq(H.readByte(0x1850 + SABIN) & 7, 1, "SABIN is seated (party 1)")
    H.assertEq(H.readByte(0x1D28) & 0x80, 0x80, "SABIN knows Bum Rush ($1D28 bit 7: Duncan, gen_wor_gau)")
    H.assertEq(H.worldMode(), true, "on the World of Ruin map")
    local x, y = H.worldX(), H.worldY()
    A = { x, y }
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      if B == nil and H.worldPassable(x + d[1], y + d[2]) then B = { x + d[1], y + d[2] } end
    end
    H.assertEq(B ~= nil, true, "a passable tile beside the party")
  end),
  H.driveUntil(function() return stage > 2 end, 550000, {
    H.cond(function() return not H.battleActive() end, {
      H.fieldCare({ threshold = 1.0, tag = "bumrush" }),
      pace("a random battle by Duncan's house"),
    }, {}),
    H.call(decide),
    H.cond(function() return mode == "fightout" end, { H.kitBattle({}, {}) }, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 60000, onList = onList,
        planDone = closed }),
      H.call(function()
        if not closed() then
          H.log("[bumrush] the battle ended before the action resolved: not counted")
          return
        end
        if judge() then
          H.log(string.format("[bumrush] PASSED stage %d", stage))
          recs[#recs + 1] = rec
          stage = stage + 1
        end
      end),
      H.cond(function() return H.battleLoadStarted() end, { H.kitBattle({}, {}) }, {}),
    }),
  }, "the two Bum Rushes"),
  H.call(function()
    H.log(string.format("[bumrush] MEASURED: %d later blow(s) of a Bum Rush landed on a body it had broken, each x2 "
      .. "(#571); every blow %s", laterBroken, dmg.summary()))
    H.log("[bumrush] PASS: under three points Bum Rush is refused at the list; at three it runs as four blows for "
      .. "99 MP and the full bank, again in a later battle; a random Blitz never picks it")
  end),
})
