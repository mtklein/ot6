-- @suite savestate=wor_kt_factory slow
-- battle_inferno.lua -- Inferno's arms guard its last shield (docs/design/bosses-wor.md block 24, wt/v058-bosses2).
--
-- The rule (Ot6Guarded and Ot6GuardTbl, ot6_break.asm): while Striker (slot 1) and Rough (slot 3) both stand and neither is
-- Broken, nothing takes Inferno's (slot 0) last shield, so it cannot be Broken.  A hit that would have says "Break or fell an arm
-- first!" (battle message $4C) and still does its damage.  Break either arm, or fell it, and the last shield can be taken until that
-- arm recovers or comes back.  Inferno's first turn says "Its arms guard its last shield!" (battle dialogue $AA), once.
-- (The takes that ask for no weakness, Filch's and the Break spell's, are battle_infernotake's.)
--
-- Boots wor_kt_factory (gen_wor_kt_factory: CYAN, SHADOW, SABIN and GOGO on the factory's save point), walks onto Inferno's trigger
-- (event battle 114) and plays from a snapshot at the battle's open, through the real menus.  One member makes every Fight:
-- one whose weapon is a key to Inferno, chosen from what the party holds (SABIN's spear on the line).
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt), the same in every case: HP held (Inferno's at 20,000, the arms' at
-- 30,000, so the Fight that breaks one does not fell it, each member's at 9,999) and the battle timer at 0 (no Delta
-- Hit: it turned the one who Fights to stone) so no draw ends a case; and named at its case: Inferno's gauge to 1, one arm's gauge
-- to 1 and every class a key to it, or its HP to 1.  Every hit, break, fall, return and message is the game's.
--   guarded   both arms up, Inferno's gauge full and untouched: the keyed Fights take its shields down to 1 and no further; the Fight
--             that finds 1 takes none, says so, and does its damage; the weakness is learned.
--   broken    gauge to 1, and a Fight breaks Striker: the next one on Inferno breaks it, with no message.  It is still Broken after
--             Striker has recovered (the guard ends no break), and comes back with its full gauge.
--   shut      gauge to 1, a Fight breaks Striker and the party lets it recover: the Fight on Inferno is refused again.
--   fallen    gauge to 1, and a Fight fells Rough: the next one on Inferno breaks it.
--   back      gauge to 1, a Fight fells Rough and the party lets it come back: the Fight on Inferno is refused again.
--   line      the line came on Inferno's first turn in every case, and once.
--   and over the whole suite: no hit broke Inferno while its arms guarded it.
-- Mutants: build/attempts/wt/v058-bosses2/inferno/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_kt_factory.mss.lua"
local function setByte(a, v) H.writeByte(a, v) end      -- the suite's two declared writers
local function setWord(a, v) H.writeWord(a, v) end

local INFERNO, STRIKER, ROUGH = 0x10C, 0x142, 0x141
local BODY, ARMS = 0, { 1, 3 }                  -- formation 484's slots
local NAME = { [0] = "Inferno", [1] = "Striker", [3] = "Rough" }
local INFERNO_TILE = { 31, 18 }
local LINE, GUARDED = 0xAA, 0x4C
local HP, SH, SHMAX, TICKS, CLASSES, RVCLASS = 0x3BF4, 0x3E38, 0x3E39, 0x3E88, 0x3E9C, 0x3E9D
local ALIVE = 0x3A75

local function E(s) return 8 + 2 * s end
local function up(s) return H.readByte(ALIVE) & (1 << s) ~= 0 end
local function ticks(s) return H.readByte(TICKS + E(s)) end
local function shields(s) return H.readByte(SH + E(s)) end
local function guarding() return up(1) and up(3) and ticks(1) == 0 and ticks(3) == 0 end
local function bodiesUp()
  return H.battleActive() and H.readWord(0x57C0) == INFERNO and H.readWord(0x57C2) == STRIKER and H.readWord(0x57C6) == ROUGH
    and up(0) and up(1) and up(3)
end
-- the member whose Fights the cases make: its right hand a class key to Inferno and drunk by none of the three, and neither hand
-- holding a weapon with a special effect (ItemProp +27: CYAN's blade can slay an arm outright, which would be another case)
local function keyed()
  local row, base = H.speciesClassRow(INFERNO), H.sym("ItemProp") & 0x3FFFFF
  for i = 0, 3 do
    local ch = H.readByte(0x3ED8 + 2 * i)
    if ch ~= 0xFF then
      local r, l = H.readByte(0x1600 + 37 * ch + 0x1F), H.readByte(0x1600 + 37 * ch + 0x20)
      local ok = H.handClass(ch, r) & row ~= 0
      for _, h in ipairs({ r, l }) do
        if H.isWeapon(h) and H.readRomByte(base + 30 * h + 27) ~= 0 then ok = false end
        for _, s in ipairs({ 0, 1, 3 }) do if H.isWeapon(h) and H.absorbedHand(s, h) then ok = false end end
      end
      if ok then return { ch = ch, cls = H.handClass(ch, r) } end
    end
  end
  return nil
end

local acts, msgs, said, infTurns, gen, cur = {}, {}, {}, {}, 0, nil
local stageHp1 = {}                             -- slots whose HP the case has put at 1 (not held meanwhile)
local held = false
local function close()
  if cur == nil then return end
  cur.sh1, cur.hp1, cur.guard1, cur.f1 = shields(BODY), H.readWord(HP + E(BODY)), guarding(), H.frame
  cur.msg = false
  for _, m in ipairs(msgs) do if m.f >= cur.f and m.id == GUARDED then cur.msg = true end end
  if cur.mons ~= 1 << BODY and cur.mons ~= 0 then
    H.log(string.format("[inferno] f%d seat %d command $%02X at monsters $%02X: Striker %d shields, broken %d, HP %d; Rough %d, %d, %d",
      cur.f, cur.seat, cur.cmd, cur.mons, shields(1), ticks(1), H.readWord(HP + E(1)), shields(3), ticks(3), H.readWord(HP + E(3))))
  end
  if cur.mons == 1 << BODY and cur.chars == 0 then
    H.log(string.format("[inferno] f%d seat %d command $%02X on Inferno: shields %d -> %d, HP %d -> %d, the arms %s%s%s", cur.f, cur.seat,
      cur.cmd, cur.sh0, cur.sh1, cur.hp0, cur.hp1, cur.guard0 and "guard it" or "do not guard it",
      cur.guard0 ~= cur.guard1 and (cur.guard1 and " (they do after it)" or " (they do not after it)") or "",
      cur.msg and ", \"Break or fell an arm first!\"" or ""))
  end
  cur = nil
end
local function watch()
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    close()
    local x, cmd, arg = emu.getState()["cpu.x"] & 0xFF, H.readByte(0xB5), H.readByte(0xB6)
    if x < 8 then
      cur = { f = H.frame, gen = gen, seat = x // 2, cmd = cmd, chars = H.readByte(0xB8), mons = H.readByte(0xB9),
        sh0 = shields(BODY), hp0 = H.readWord(HP + E(BODY)), guard0 = guarding(), tick0 = ticks(BODY) }
      acts[#acts + 1] = cur
    elseif x == E(BODY) and cmd == 0x21 then
      said[#said + 1] = { f = H.frame, gen = gen, id = arg, turn = #infTurns }
      H.log(string.format("[inferno] f%d Inferno speaks battle dialogue $%02X on its turn %d", H.frame, arg, #infTurns))
    end
  end, emu.callbackType.exec, d, d)
  local t = H.sym("ExecMonsterAction")
  emu.addMemoryCallback(function()
    if emu.getState()["cpu.x"] & 0xFF == E(BODY) then infTurns[#infTurns + 1] = { f = H.frame, gen = gen } end
  end, emu.callbackType.exec, t, t)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function()
    local id = H.readByte(H.readWord(0x76) + 1)
    msgs[#msgs + 1] = { f = H.frame, gen = gen, id = id }
    if id == GUARDED and not msgs.shot then msgs.shot = H.frame + 24 end
  end, emu.callbackType.exec, show, show)
  emu.addEventCallback(function()
    if msgs.shot == H.frame then H.screenshot("inferno_guarded") end
    if not held or not H.battleActive() then return end
    setWord(0x3A44, 0)
    for i = 0, 3 do
      if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(HP + 2 * i) > 0 then setWord(HP + 2 * i, 9999) end
    end
    if cur == nil or cur.mons ~= 1 << BODY then setWord(HP + E(BODY), 20000) end
    for _, s in ipairs(ARMS) do
      if up(s) and H.readWord(HP + E(s)) > 0 and not stageHp1[s] then setWord(HP + E(s), 30000) end
    end
  end, emu.eventType.endFrame)
end

-- a member's Fight at a body, no boost; its record in A.act once the next action begins (or 600 frames on)
local A = {}
local function fightAt(name, who, slot)
  return H.seqStep({
    H.call(function() A.n0, A.name = #acts, name end),
    H.lazy(function()
      local ch, t0 = who(), H.frame
      local function mine()
        for i = A.n0 + 1, #acts do
          local a = acts[i]
          if H.readByte(0x3ED8 + 2 * a.seat) == ch and a.cmd == 0x00 and a.mons == 1 << slot then return a end
        end
        return nil
      end
      return H.kitBattle({ { who = ch, cmd = 0x00, boost = 0, slot = slot } }, { idle = "defend", care = false, maxFrames = 6600,
        giveUp = function()
          local a = mine()
          if a ~= nil and (a.f1 ~= nil or H.frame - a.f >= 600) then
            if a.f1 == nil then close() end
            A.act = a
            return true
          end
          A.act = nil
          return H.frame - t0 >= 6000
        end })
    end),
    H.call(function()
      H.assertEq(A.act ~= nil, true, string.format("inferno %s: the member's Fight on %s was made", name, NAME[slot]))
    end),
  })
end
local function waitFor(name, pred, max, what)
  return H.seqStep({
    H.lazy(function()
      local t0 = H.frame
      return H.kitBattle({}, { idle = "defend", care = false, maxFrames = max + 600,
        giveUp = function() return pred() or H.frame - t0 >= max end })
    end),
    H.call(function() H.assertEq(pred(), true, string.format("inferno %s: %s", name, what)) end),
  })
end
local KB = nil                                  -- that member
local function refused(name, when)
  return H.seqStep({
    waitFor(name, guarding, 9000, "both arms stand unbroken " .. when),
    fightAt(name, function() return KB.ch end, BODY),
    H.call(function()
      local a = A.act
      H.assertEq(a.guard0 and a.guard1, true, "inferno " .. name .. ": the arms guarded it through the Fight (the precondition)")
      H.assertEq(a.sh0, 1, "inferno " .. name .. ": one shield was left (the precondition)")
      H.assertEq(a.sh1 == 1 and ticks(BODY), 0, "inferno " .. name .. ": the keyed Fight did not take the last shield " .. when)
      H.assertEq(a.hp1 < a.hp0, true, "inferno " .. name .. ": and did its damage")
      H.assertEq(a.msg, true, "inferno " .. name .. ": \"Break or fell an arm first!\" was shown")
    end),
  })
end
local function taken(name, when)
  return H.seqStep({
    fightAt(name, function() return KB.ch end, BODY),
    H.call(function()
      local a = A.act
      H.assertEq(a.guard0, false, "inferno " .. name .. ": no guard stood as the Fight began (the precondition)")
      H.assertEq(a.sh0 == 1 and a.sh1 == 0 and ticks(BODY) > 0, true, "inferno " .. name .. ": the keyed Fight took the last shield "
        .. when .. ": Inferno is Broken")
      H.assertEq(a.msg, false, "inferno " .. name .. ": and the refusal's message was not shown")
    end),
  })
end
local function lastOne(name)
  return H.call(function()
    setByte(SH + E(BODY), 1)
    H.log("[inferno] " .. name .. ": DECLARED: Inferno's gauge to 1")
  end)
end
local function fellRough(name)
  return H.seqStep({
    H.call(function()
      stageHp1[3] = true
      setWord(HP + E(3), 1)
      H.log("[inferno] " .. name .. ": DECLARED: Rough's HP to 1")
    end),
    fightAt(name, function() return KB.ch end, 3),
    -- (its counter raises it and hides it within one action: away for 90 frames on end is down)
    H.call(function() A.away = nil end),
    waitFor(name, function()
      if up(3) then A.away = nil elseif A.away == nil then A.away = H.frame end
      return A.away ~= nil and H.frame - A.away >= 90
    end, 1500, "Rough fell and is away"),
    H.call(function() stageHp1 = {} end),
  })
end
local S = {}
local function case(name)
  return H.seqStep({
    H.fuseRestore(S, "inferno " .. name),
    H.call(function()
      gen = gen + 1; cur = nil; held = true; stageHp1 = {}
      H.log(string.format("[inferno] case %s, from the battle's open; DECLARED: HP and the battle timer held", name))
    end),
  })
end
local function breakArm(name, s)
  return H.seqStep({
    H.call(function()
      setByte(SH + E(s), 1)
      setByte(CLASSES + E(s), 0x3F)
      H.log(string.format("[inferno] %s: DECLARED: %s's gauge to 1, every class a key to it", name, NAME[s]))
    end),
    fightAt(name, function() return KB.ch end, s),
    H.call(function() H.assertEq(ticks(s) > 0, true, "inferno " .. name .. ": the Fight broke " .. NAME[s]) end),
  })
end

-- The cap: 14 keys ended at 16,903 to 20,448 frames (build/attempts/wt/v058-bosses2/inferno/suite/); 60,000 is about 3x.
H.run({ maxFrames = 60000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control on the factory's save point", 1),
  H.absorbSafeArms(nil, { INFERNO, STRIKER, ROUGH }, { tag = "arms for Inferno" }),
  H.fieldCare({ threshold = 1.0, tag = "before Inferno" }),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.navTo(INFERNO_TILE[1], INFERNO_TILE[2], { maxFrames = 6000, playBattles = "tactical", spare = { INFERNO },
    arrive = function()
      return (H.battleLoadStarted() and H.formationHas({ [INFERNO] = true })) or (H.fieldX() == 31 and H.fieldY() == 18)
    end }),
  H.driveUntil(bodiesUp, 12000, {
    H.call(function() H.setPad((H.dialogWaiting() and H.frame % 8 < 4) and { "a" } or {}) end),
  }, "Inferno's trigger, and the three bodies up"),
  H.call(function()
    H.setPad({})
    H.log(string.format("[inferno] battle key $%02X", H.readByte(0xBE)))
    KB = keyed()
    H.assertEq(KB ~= nil, true, "a member's right hand is a key to Inferno, and neither hand's weapon has a special effect")
    H.log(string.format("[inferno] char %d (class $%02X) makes the cases' Fights", KB.ch, KB.cls))
    H.assertEq(shields(BODY), H.readByte(SHMAX + E(BODY)), "Inferno's gauge is full at the open")
    watch()
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  case("guarded"),
  H.call(function() A.seen = {} end),
  (function()
    local steps = {}
    for k = 1, 5 do
      steps[k] = H.cond(function() return shields(BODY) > 1 end, {
        waitFor("guarded", guarding, 9000, "both arms stand unbroken"),
        fightAt("guarded", function() return KB.ch end, BODY),
        H.call(function()
          local a = A.act
          A.seen[#A.seen + 1] = string.format("%d -> %d", a.sh0, a.sh1)
          H.assertEq(a.sh1 >= 1 and a.sh1 < a.sh0, true, "inferno guarded: with shields to spare the Fight took some, and left one")
        end),
      }, {})
    end
    return H.seqStep(steps)
  end)(),
  H.call(function() H.log("[inferno] guarded: from a full gauge: " .. table.concat(A.seen, ", ")) end),
  refused("guarded", "with both arms up"),
  H.call(function()
    H.assertEq(#A.seen >= 1 and H.readByte(RVCLASS + E(BODY)) & KB.cls ~= 0, true, "inferno guarded: the hits taught the weakness")
    H.log("[inferno] PASS guarded")
  end),

  case("broken"),
  lastOne("broken"),
  breakArm("broken", 1),
  taken("broken", "with Striker Broken"),
  waitFor("broken", guarding, 6000, "Striker recovered"),
  H.call(function() H.assertEq(ticks(BODY) > 0, true, "inferno broken: Inferno is still Broken with both arms guarding again") end),
  waitFor("broken", function() return ticks(BODY) == 0 end, 6000, "Inferno's own break ended"),
  H.call(function()
    H.assertEq(shields(BODY), H.readByte(SHMAX + E(BODY)), "inferno broken: it came back with its full gauge")
    H.log("[inferno] PASS broken")
  end),

  case("shut"),
  lastOne("shut"),
  breakArm("shut", 1),
  refused("shut", "once Striker has recovered"),
  H.logStep("[inferno] PASS shut"),

  case("fallen"),
  lastOne("fallen"),
  fellRough("fallen"),
  taken("fallen", "with Rough down"),
  H.logStep("[inferno] PASS fallen"),

  case("back"),
  lastOne("back"),
  fellRough("back"),
  refused("back", "once Rough has come back"),
  H.logStep("[inferno] PASS back"),

  H.call(function()
    held = false
    for g = 1, gen do
      local n, first = 0, nil
      for _, s in ipairs(said) do if s.gen == g and s.id == LINE then n = n + 1; first = first or s end end
      local t1 = nil
      for i, t in ipairs(infTurns) do if t.gen == g then t1 = t1 or i end end
      if t1 ~= nil then
        H.assertEq(n, 1, string.format("inferno line: case %d: \"Its arms guard its last shield!\" came once", g))
        H.assertEq(first.turn, t1, string.format("inferno line: case %d: on Inferno's first turn", g))
      end
    end
    local n, bad = 0, 0
    for _, a in ipairs(acts) do
      if a.f1 and a.mons == 1 << BODY and a.chars == 0 and a.guard0 and a.guard1 and a.tick0 == 0 and a.hp1 < a.hp0 then
        n = n + 1
        if a.sh1 == 0 then bad = bad + 1 end
      end
    end
    H.log(string.format("[inferno] %d hit(s) on a guarded Inferno over the suite, %d broke it", n, bad))
    H.assertEq(n >= 3 and bad, 0, "no hit broke a guarded Inferno (three or more seen)")
  end),
  H.logStep("[inferno] PASS: the last shield guarded, opened by a break and by a fall, and shut again after each"),
})
