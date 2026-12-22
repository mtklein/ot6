-- @suite slow
-- battle_runicblade.lua -- Celes's RunicBlade: a 3-BP Runic sends back what it
-- absorbs (#378).
--
-- kits.md "Divines": a divine's one gate is a full 3-BP boost.  RunicBlade is
-- CELES's, learned at the Magitek factory (event switch $0068): a Runic she
-- raises with all three points stands for three of her turns, as any 3-BP
-- Runic, absorbs as Runic does (the MP, the once-a-round BP), and every
-- spell it absorbs goes back at its caster as her own free cast of it
-- (Ot6BladeRaise / Ot6BladeAbsorb / Ot6BladeBounce, through vanilla's
-- counterattack queue).  A Runic raised under three points absorbs only.
--
-- Played: Continue the wor-tomb-v1 battery (EDGAR wears Ramuh: Bolt; CELES
-- L33; the factory long behind them), walk Darill's Tomb's east room into
-- a random battle, and play through the real menu (H.kitBattle); everyone
-- else Defends.  Nothing is written.  In one battle (one that ends before
-- all three is left, and the next starts them over, up to BATTLES):
--   1. CELES raises Runic at 2 BP; EDGAR casts Bolt at a monster: CELES
--      absorbs it (RunicEffect enrols her: Ot6RunicBP runs for her) and
--      nothing comes back;
--   2. CELES raises Runic at 3 BP; EDGAR casts Bolt: absorbed (the absorb
--      arms her blade with the spell's element, OT6_RUNE $04: #563), and CELES
--      casts Bolt at EDGAR as a counter ($b1 bit 0) at no MP, which no
--      Runic stance absorbs (her own stands: Ot6BladeNoRunic) and which
--      lands on him;
--   3. EDGAR casts Bolt again inside the same stance: absorbed and sent back
--      again.
-- The battle is whatever the tomb deals.  A Defending party can be taken
-- apart while the steps run (#469's replay: PowerDemon and two Exorays wiped
-- it in the first battle, build/attempts/wt/boost-rewards-2/), so the steps
-- run only while the party holds: once a seated member falls or drops under
-- a third of max HP, the battle is handed to the route's fight driver,
-- which fights it out, and the next battle starts the steps over
-- (battle_overclock's hand-over, #468).
-- So is a battle whose stance is over before EDGAR's Bolt: a Runic raised at
-- N BP stands through N more turns of CELES's, and an EDGAR Imped, muted or
-- asleep can be longer than that about his cast (battle 3 of shift 0, a 2-BP
-- Runic: her turns at f14918, f18605 and f19563, his Bolt at f19908:
-- build/attempts/wt/v065-runicblade/diag/red.log).  How long it should stand
-- is counted here, from her own turns and her statuses (stanceWatch), not
-- read from the ROM's count or its stance bit: a ROM that drops the stance
-- early fails the step, it does not start it over.  The start-overs share
-- BATTLES, and running out of battles is a failure.
-- Recorded at every $3410 write (the spell an attack pass is using) with
-- the command, the counter flag and the target mask, and the two MP pools
-- around each cast.  Mutants, by tools/build/mutant_rom.py's edits, and the
-- rule each is red at: build/attempts/wt/v065-runicblade/mutants.txt (the
-- first matrix, build/attempts/wt/v027-kits/final-matrix/, is lost).
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local CELES, EDGAR, RUNIC, CMD_MAGIC, BOLT = 0x06, 0x04, 0x0B, 0x02, 0x02
local RUNE = 0xED8F                  -- OT6_RUNE (ot6_memory.inc): a seat's rune, stride 2

local celes, edgar = nil, nil
local casts = {}   -- every $3410 <- Bolt: { counter, b8, cmd, celesMp, f }
local absorbs = 0  -- Ot6RunicBP entered for CELES: RunicEffect enrolled her as absorbing
-- The stance as FF6's rules and the boost have it, whatever the ROM's own cells
-- say: raised as CELES's Runic runs (Cmd_0b) with the points she had pending,
-- it stands through that many of her turns (QueueAction) and is over at the
-- next.  In its last turn it is vanilla's, over with the one spell it
-- absorbs; and a runic-able spell that finds her asleep, stopped, frozen,
-- hidden, fallen or petrified ends it unabsorbed, as in FF6 (RunicEffect).
-- stance = { n, boost, left, turns, over = why it is over, or nil }
local stance, raises = nil, 0
local function cannotAbsorb()
  local e = celes * 2
  local s1, s2, s3, s4 = H.readByte(0x3EE4 + e), H.readByte(0x3EE5 + e), H.readByte(0x3EF8 + e), H.readByte(0x3EF9 + e)
  if (s1 & 0xC0) ~= 0 or (s2 & 0x80) ~= 0 or (s3 & 0x10) ~= 0 or (s4 & 0x22) ~= 0 then
    return string.format("CELES could not absorb (status %02X %02X %02X %02X)", s1, s2, s3, s4)
  end
end
local function over(why)
  stance.over = why
  H.log(string.format("[blade] f%d the stance of Runic %d (%d BP) is over: %s (the ROM's: $3E4C $%02X, turns left %d)",
    H.frame, stance.n, stance.boost, why, H.readByte(0x3E4C + celes * 2), H.readByte(0xED8E + celes * 2)))
end
local function stanceWatch()
  local raise, turn, effect = H.sym("Cmd_0b"), H.sym("QueueAction"), H.sym("RunicEffect")
  emu.addMemoryCallback(function()
    if celes == nil or (emu.getState()["cpu.y"] & 0xff) ~= celes * 2 then return end
    raises = raises + 1
    local boost = H.readByte(0x3E9D + celes * 2)
    stance = { n = raises, boost = boost, left = boost, turns = {} }
    H.log(string.format("[blade] f%d CELES raises Runic %d at %d BP", H.frame, raises, boost))
  end, emu.callbackType.exec, raise, raise)
  emu.addMemoryCallback(function()
    if celes == nil or stance == nil or stance.over or (emu.getState()["cpu.x"] & 0xff) ~= celes * 2 then return end
    stance.turns[#stance.turns + 1] = "f" .. H.frame
    if stance.left > 0 then stance.left = stance.left - 1; return end
    over("her turns since the raise: " .. table.concat(stance.turns, ", "))
  end, emu.callbackType.exec, turn, turn)
  emu.addMemoryCallback(function()
    if celes == nil or stance == nil or stance.over or (H.readByte(0x11A3) & 0x08) == 0 then return end
    -- (a bounce of hers is no stance's to absorb: Ot6BladeNoRunic)
    if (H.readByte(0xB1) & 1) == 1 and (emu.getState()["cpu.x"] & 0xff) == celes * 2 then return end
    local why = cannotAbsorb()
    if why then over(why)
    elseif stance.left == 0 then over(string.format("spell $%02X spent its last turn", H.readByte(0xB6))) end
  end, emu.callbackType.exec, effect, effect)
end
local function arm()
  stanceWatch()
  local rb = H.sym("Ot6RunicBP")
  emu.addMemoryCallback(function()
    if celes ~= nil and (emu.getState()["cpu.y"] & 0xff) == celes * 2 then
      absorbs = absorbs + 1
      local c = casts[#casts]
      if c and H.readByte(0xB6) == BOLT then c.absorbed, c.absorbF = true, H.frame end
      H.log(string.format("[blade] f%d CELES absorbs (%d)", H.frame, absorbs))
    end
  end, emu.callbackType.exec, rb, rb)
  -- #563: the absorb arms her blade with the spell's element (Ot6RuneAbsorb,
  -- inside Ot6RunicBP).  Ot6BladeAbsorb is Ot6RunicBP's next call, so the rune
  -- read at its entry is the one this absorb left ($b6 = the absorbed spell)
  local ba = H.sym("Ot6BladeAbsorb")
  emu.addMemoryCallback(function()
    if celes == nil or (emu.getState()["cpu.y"] & 0xff) ~= celes * 2 then return end
    local c = casts[#casts]
    if c ~= nil and H.readByte(0xB6) == BOLT then c.rune = H.readByte(RUNE + celes * 2) end
    H.log(string.format("[blade] f%d the absorb of spell $%02X leaves OT6_RUNE $%02X at CELES's seat", H.frame,
      H.readByte(0xB6), H.readByte(RUNE + celes * 2)))
  end, emu.callbackType.exec, ba, ba)
  emu.addMemoryCallback(function(_, v)
    if v ~= BOLT or celes == nil or H.readByte(0x3A7C) ~= CMD_MAGIC then return end
    casts[#casts + 1] = { counter = (H.readByte(0xB1) & 1) == 1, b8 = H.readByte(0xB8), b9 = H.readByte(0xB9),
      cmd = H.readByte(0x3A7C), celesMp = H.readWord(0x3C08 + celes * 2), edgarMp = H.readWord(0x3C08 + edgar * 2),
      edgarHp = H.readWord(0x3BF4 + edgar * 2), f = H.frame, stance = stance,
      lapsed = stance and stance.over or cannotAbsorb() }
    local c = casts[#casts]
    H.log(string.format("[blade] f%d Bolt: counter=%s targets chars $%02X mons $%02X, cmd $%02X, CELES MP %d, "
      .. "EDGAR MP %d", c.f, tostring(c.counter), c.b8, c.b9, c.cmd, c.celesMp, c.edgarMp))
  end, emu.callbackType.write, 0x7E3410, 0x7E3410)
  -- #423: what felled CELES, when a step finds her fallen -- the attack
  -- in flight ($b6), its command ($3A7C) and whether it was a counter
  -- ($b1 bit 0), at the write that took her HP to 0
  local down = false
  emu.addMemoryCallback(function(a, v)
    local o = (a & 0xFFFF) - 0x3BF4
    if celes == nil or o // 2 ~= celes then return end
    -- a battle's set-up and tear-down write these cells too: only a live
    -- battle with CELES still in her seat counts
    if not H.battleActive() or H.readByte(0x3ED8 + celes * 2) ~= CELES then return end
    -- the word as this write leaves it (the callback may run before the
    -- byte lands)
    local base = 0x3BF4 + celes * 2
    local hp = (o & 1) == 0 and ((H.readByte(base + 1) << 8) | v) or ((v << 8) | H.readByte(base))
    if hp ~= 0 then down = false; return end
    if down then return end
    down = true
    H.log(string.format("[blade] f%d CELES's HP fell to 0: attack $%02X, command $%02X, counter=%s, status "
      .. "%02X %02X %02X %02X", H.frame, H.readByte(0xB6), H.readByte(0x3A7C), tostring((H.readByte(0xB1) & 1) == 1),
      H.readByte(0x3EE4 + celes * 2), H.readByte(0x3EE5 + celes * 2), H.readByte(0x3EF8 + celes * 2),
      H.readByte(0x3EF9 + celes * 2)))
  end, emu.callbackType.write, 0x7E3BF4, 0x7E3BFB)
end
local function bounces(from)
  local n = 0
  for i = from, #casts do
    local c = casts[i]
    if c.counter and c.b8 == (1 << edgar) and c.b9 == 0 then n = n + 1 end
  end
  return n
end
-- every bounce reached EDGAR: no stance absorbed it, and his HP fell.  A
-- bounce that finds him already fallen (the monsters' turns go on between
-- the absorb and the bounce) has nothing to land on: the step is not
-- counted, and the battle is fought out and the next one taken.
local function landed(from)
  for i = from, #casts do
    local c = casts[i]
    if c.counter and c.edgarHp == 0 then
      H.log(string.format("[blade] the bounce at f%d found EDGAR fallen: not counted", c.f))
      return false
    end
  end
  for i = from, #casts do
    local c = casts[i]
    if c.counter then
      local after = casts[i + 1] and casts[i + 1].edgarHp or H.readWord(0x3BF4 + edgar * 2)
      H.log(string.format("[blade] the bounce at f%d: absorbed=%s, EDGAR HP %d -> %d", c.f, tostring(c.absorbed),
        c.edgarHp, after))
      H.assertEq(c.absorbed, nil, "the bounce was not absorbed by a Runic stance (Ot6BladeNoRunic)")
      H.assertEq(after < c.edgarHp, true, "the bounced Bolt landed on EDGAR")
      local mpAfter = casts[i + 1] and casts[i + 1].celesMp or H.readWord(0x3C08 + celes * 2)
      H.assertEq(mpAfter >= c.celesMp, true, string.format("the bounce cost CELES no MP (%d -> %d)", c.celesMp,
        mpAfter))
    end
  end
  return true
end

local function walkToBattle()
  local wp = 1
  local WPS = { { 124, 26 }, { 120, 11 } }
  return H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.navTo(function() return WPS[wp][1] end, function() return WPS[wp][2] end,
      { maxFrames = 8000, arrive = function() return H.battleLoadStarted() end }),
    H.call(function() wp = wp % #WPS + 1 end),
  }, "a random battle in the east room")
end

local mark = {}
local function inBattle() return H.battleLoadStarted() end
-- EDGAR's own Bolt: a Magic cast at the monsters, not a counter (a monster's
-- Bolt aims at the party)
local function ownBolt(from)
  for i = from, #casts do
    local c = casts[i]
    if not c.counter and c.b9 ~= 0 and c.b8 == 0 then return c end
  end
end
-- why step n cannot be judged in this battle, or nil: its Bolt came, or can
-- now only come, with the step's own Runic (step 3's is step 2's) not standing
local function spoiled(n)
  local c, own = ownBolt(mark[n].casts + 1), mark[n == 3 and 2 or n].raises + 1
  if c ~= nil and (c.stance == nil or c.stance.n < own) then
    return string.format("step %d: EDGAR's Bolt came before the step's Runic", n)
  end
  local why = c and c.lapsed
  if c == nil and stance ~= nil and stance.n >= own then why = stance.over end
  if why then
    return string.format("step %d: the stance was over %s EDGAR's Bolt: %s", n, c and "at" or "before", why)
  end
end
-- a step whose Bolt is never cast (EDGAR made an Imp or muted before his
-- turn came) ends 1500 frames after its last pick; the battle is fought out
-- and the next starts the steps over
--
-- Each step's plan is played again in every battle the steps start over in;
-- kitBattle clears what it learned about an entry in the battle before
-- (M.freshKitEntries, #470: a Mute in battle 3 of 24 had greyed EDGAR's
-- entry for battles 4-24, #468, build/attempts/wt/v036-fragile/A/logs/
-- battle_runicblade__s13__k0.log.gz)
-- why the party can no longer Defend through the steps, or nil: a seated
-- member down (Wound or Petrify, or 0 HP) or under a third of max HP; or
-- CELES or EDGAR a Zombie, who then takes no command, so the steps cannot be
-- played.  Another member's Zombie is no danger by itself: it is out of the
-- menu, and what it does to the party shows in their HP (#469 review: a
-- Zombie SETZER at full HP handed battle 2 over for nothing)
local handed = nil
local function danger()
  if not H.battleLoadStarted() then return nil end
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) ~= 0xFF then
      local hp, mx, st1 = H.readWord(0x3BF4 + s * 2), H.readWord(0x3C1C + s * 2), H.readByte(0x3EE4 + s * 2)
      local zombie = (st1 & 0x02) ~= 0 and (s == celes or s == edgar)
      if hp == 0 or (st1 & 0xC0) ~= 0 or zombie or (mx > 0 and hp < mx / 3) then
        return string.format("seat %d at %d/%d HP, status1 $%02X", s, hp, mx, st1)
      end
    end
  end
  return nil
end
-- the route's fight driver fights the battle out from wherever it stands
local function fightOut(tag)
  local F = nil
  return H.withReset(H.driveUntil(function() return not H.battleLoadStarted() end, 60000, {
    H.call(function()
      if F == nil then
        F = H.newFightDriver(tag, { tactical = true, boost = true, items = true, bank = 0, healPercent = 55,
          setzer = false })
      end
      F.frame()
    end),
  }, tag .. ": the battle fought out"), function() if F then F.idle() end; F = nil end)
end
local function step(n, plan, doneFn)
  return {
    H.call(function()
      mark[n] = { casts = #casts, raises = raises }
    end),
    H.cond(function() return handed == nil and inBattle() end, {
      (function()
        local ended = false
        return H.withReset(H.driveUntil(function()
          if ended then return true end
          handed = handed or danger() or spoiled(n)
          return handed ~= nil
        end, 70000, {
          H.kitBattle(plan, { untilPlanDone = true, idle = "defend", maxFrames = 60000, planDone = function()
            if doneFn() then return true end
            local last = H.vars.kit[#H.vars.kit]
            if last ~= nil and ownBolt(mark[n].casts + 1) == nil and H.frame > last.frame + 1500 then
              H.log(string.format("[blade] f%d step %d: no Bolt of EDGAR's in 1500 frames since the last pick",
                H.frame, n))
              return true
            end
            return false
          end }),
          H.call(function() ended = true end),
        }, "step " .. n .. ", or the party in danger"), function() ended = false end)
      end)(),
    }, {}),
  }
end

-- the three steps, in one battle; a battle that ends before them (or is
-- handed to the fight driver, danger() above) is left and the next starts
-- them over, up to BATTLES.  Measured at 54d4955d (#469's second review) on
-- the tracked wor-tomb-v1, over 0-15 encounters used up first (PACE_BURN),
-- with the hand-over in place: the battle each burn passed at was 3, 2, 1, 7,
-- 6, 5, 4, 3, 2, 1, 5, 4, 1, 2, 1, 1 (build/attempts/wt/boost-rewards-4/
-- labs/blade_b*/), every battle before it handed over with a member down.
-- That is 48 battles but not 48 draws: the pass is close to a function of
-- the absolute encounter index (the passing battle + the burn), so encounter
-- 3 covers burns 0-2, encounter 10 burns 3-9, and so on.  Counted by
-- encounter, about 5 passes in 16 distinct encounters; dependence widens the
-- interval rather than narrowing it, so the bound is taken on 5 of 16: its
-- one-sided 95% (Clopper-Pearson) lower bound is 0.132, and BATTLES = 66
-- misses with 0.868^66 = 8.8e-5, under 1e-4.
local BATTLES = 66
local battles, ok = 0, false
local body = {
  H.cond(function() return not inBattle() end, {
    H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "control before the walk", 5),
    H.fieldCare({ tag = "blade: care before the walk", threshold = 0.95 }),
    walkToBattle(),
    H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2),
    H.waitFrames(30),
  }, {}),
  H.call(function()
    battles = battles + 1
    H.assertEq(battles <= BATTLES, true, string.format("the three steps within %d battles", BATTLES))
    celes, edgar = nil, nil
    for s = 0, 3 do
      local id = H.readByte(0x3ED8 + s * 2)
      if id == CELES then celes = s elseif id == EDGAR then edgar = s end
    end
    H.assertEq(celes ~= nil and edgar ~= nil, true, "CELES and EDGAR are seated")
    for _, e2 in ipairs({ celes, edgar }) do
      H.assertEq(H.readWord(0x3BF4 + e2 * 2) > 0 and (H.readByte(0x3EE4 + e2 * 2) & 0xC2) == 0, true,
        string.format("seat %d stands (no Wound, Petrify or Zombie: the care before the walk saw to it)", e2))
    end
    handed, stance = nil, nil
    H.log(string.format("[blade] battle %d: CELES seat %d (MP %d), EDGAR seat %d (MP %d)", battles, celes,
      H.readWord(0x3C08 + celes * 2), edgar, H.readWord(0x3C08 + edgar * 2)))
  end),
}
local function add(t) for _, s in ipairs(t) do body[#body + 1] = s end end
-- a step's checks run only while the battle is up and CELES stands (a
-- fallen CELES holds no stance: the step is not counted, and the battle is
-- fought out and the next one taken)
local function live(n, fn)
  return H.call(function()
    if not inBattle() or handed ~= nil then return end
    handed = spoiled(n)
    if handed ~= nil then return end
    if H.readWord(0x3BF4 + celes * 2) == 0 then
      local e = celes * 2
      H.log(string.format("[blade] CELES has fallen: this step is not counted (f%d: HP %d/%d, status %02X %02X "
        .. "%02X %02X, MP %d)", H.frame, H.readWord(0x3BF4 + e), H.readWord(0x3C1C + e), H.readByte(0x3EE4 + e),
        H.readByte(0x3EE5 + e), H.readByte(0x3EF8 + e), H.readByte(0x3EF9 + e), H.readWord(0x3C08 + e)))
      return
    end
    fn()
  end)
end
-- a step can be judged once EDGAR's Bolt has been absorbed and its bounce has
-- come or 900 frames have passed since the absorb (the bounce is CELES's
-- counter, queued behind the turns already waiting: 556 frames after the
-- absorb in one run); one never absorbed, 1500 frames after the cast.  Step 1
-- waits as long for the bounce that must not come: judged 120 frames after
-- the Bolt, it passed a ROM whose 2-BP Runic bounces, and step 2 counted that
-- bounce for its own (build/attempts/wt/v065-runicblade/mut/, rb_blade2_main_8)
local function judged(n)
  return function()
    local c = ownBolt(mark[n].casts + 1)
    if c == nil then return false end
    if not c.absorbed then return H.frame > c.f + 1500 end
    return bounces(mark[n].casts + 1) >= 1 or H.frame > c.absorbF + 900
  end
end
-- 1. the control: Runic at 2 BP absorbs and sends nothing back
add(step(1, { { who = CELES, cmd = RUNIC, boost = 2, self = true }, { who = EDGAR, cmd = CMD_MAGIC, spell = BOLT } },
  judged(1)))
add({ H.waitFrames(120), live(1, function()
  if ownBolt(mark[1].casts + 1) == nil then return end
  H.assertEq(ownBolt(mark[1].casts + 1).stance.boost, 2, "1. the Runic was raised at 2 BP")
  H.assertEq(ownBolt(mark[1].casts + 1).absorbed, true, "1. CELES absorbed it (RunicEffect enrolled her: Ot6RunicBP)")
  H.assertEq(bounces(mark[1].casts + 1), 0, "1. a Runic raised at 2 BP sends nothing back")
  mark.one = true
end) })
-- 2. the divine: Runic at 3 BP absorbs and sends the Bolt back at EDGAR
add(step(2, { { who = CELES, cmd = RUNIC, boost = 3, self = true }, { who = EDGAR, cmd = CMD_MAGIC, spell = BOLT } },
  judged(2)))
add({ H.waitFrames(120), live(2, function()
  if ownBolt(mark[2].casts + 1) == nil then return end
  H.assertEq(ownBolt(mark[2].casts + 1).stance.boost, 3, "2. the Runic was raised at 3 BP")
  H.assertEq(ownBolt(mark[2].casts + 1).absorbed, true, "2. CELES absorbed EDGAR's Bolt")
  H.assertEq(ownBolt(mark[2].casts + 1).rune, 0x04, "2. the absorbed Bolt armed CELES's blade with its element "
    .. "(OT6_RUNE at her seat = $04, bolt: #563, Ot6RuneAbsorb)")
  H.assertEq(bounces(mark[2].casts + 1), 1, "2. the 3-BP Runic (RunicBlade) sent EDGAR's Bolt back at him, as "
    .. "CELES's counter")
  if landed(mark[2].casts + 1) then mark.two = true end
end) })
-- 3. again, inside the same stance
add(step(3, { { who = EDGAR, cmd = CMD_MAGIC, spell = BOLT } },
  judged(3)))
add({ H.waitFrames(120), live(3, function()
  if ownBolt(mark[3].casts + 1) == nil then return end
  H.assertEq(ownBolt(mark[3].casts + 1).absorbed, true, "3. CELES absorbed the second Bolt")
  H.assertEq(bounces(mark[3].casts + 1), 1, "3. a second Bolt inside the stance went back too")
  if landed(mark[3].casts + 1) and mark.one and mark.two then ok = true end
end) })
add({
  H.call(function()
    if ok then
      H.log(string.format("[blade] PASS: a 2-BP Runic absorbs only; a 3-BP Runic absorbs and sends the spell back, "
        .. "again (battle %d)", battles))
    elseif handed ~= nil then
      H.log(string.format("[blade] battle %d handed to the fight driver (%s): the next", battles, handed))
      mark.one, mark.two = nil, nil
    else
      H.log(string.format("[blade] battle %d ended before the three steps: the next", battles))
      mark.one, mark.two = nil, nil
    end
  end),
  H.cond(function() return not ok and inBattle() and handed ~= nil end, { fightOut("blade: handed over") }, {}),
  H.cond(function() return not ok and inBattle() and handed == nil end, { H.kitBattle({}, {}) }, {}),
})

local steps = {
  H.bootCheckpoint("wor-tomb-v1"),
  H.call(function()
    arm()
    H.assertEq((H.readByte(0x1E80 + (0x68 >> 3)) >> (0x68 & 7)) & 1, 1,
      "switch $0068 is set: the Magitek factory's way out has opened (RunicBlade learned)")
  end),
  -- PACE_BURN (a lab's global, 0 here): flee that many encounters first, to
  -- vary the encounter history (lib's M.paceToEncounter has the same lever)
  (function()
    local burned, burn = 0, type(PACE_BURN) == "number" and PACE_BURN or 0
    return H.driveUntil(function() return burned >= burn end, 400000, {
      walkToBattle(),
      H.waitUntil(function() return H.battleActive() end, 1200, "a battle to burn is up", 2),
      H.fleeBattle(9000, { onCantRun = "fight" }),
      H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "control after the burn", 5),
      H.fieldCare({ tag = "blade: care after a burned encounter", threshold = 0.95 }),
      H.call(function() burned = burned + 1; H.log(string.format("[blade] burned encounter %d of %d", burned, burn)) end),
    }, "the encounters PACE_BURN uses up")
  end)(),
  H.driveUntil(function() return ok end, 900000, body, "the three steps in one battle"),
}
H.run({ maxFrames = 1000000 }, steps)
