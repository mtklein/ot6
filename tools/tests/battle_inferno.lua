-- @suite savestate=wor_kt_factory slow
-- battle_inferno.lua -- breaking one of Inferno's arms takes shields off Inferno (docs/design/bosses-wor.md block 24, wt/v058-bosses2).
--
-- The rule (Ot6ArmGives and Ot6ArmTbl, ot6_break.asm): the break of Striker (slot 1) or Rough (slot 3) takes two shields from Inferno
-- (slot 0), with "Inferno's arm gives way!" (battle message $4C).  The last one taken breaks Inferno by the normal rules.  It comes
-- once a break: again only once the arm has recovered, or has fallen and come back.  The blow that fells an arm with shields left
-- breaks it (Ot6ArmFell), so a fall pays as a break does; an arm broken first and felled after has paid.  And where there is nothing to take (Inferno Broken, fallen or absent) nothing happens and nothing is said.
-- (The other routes to an arm's break, Filch and an element, are battle_infernotake's.)
--
-- Boots wor_kt_factory (gen_wor_kt_factory: CYAN, SHADOW, SABIN and GOGO on the factory's save point), walks onto Inferno's trigger
-- (event battle 114) and plays from a snapshot at the battle's open, through the real menus.  One member makes every Fight: one with
-- no weapon special in either hand and no element an arm drinks (SABIN on the line).
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt), the same in every case: HP held (Inferno's at 20,000, the arms' at
-- 30,000, so the Fight that breaks one does not fell it, each member's at 9,999) and the battle timer at 0 (no Delta Hit to turn the
-- one who Fights to stone); every class a key to the arms, and an arm's gauge to 1 before the Fight that is to break it; and
-- named at its case: Inferno's gauge, its break, or Rough's HP to 1.  Every hit, break, take, fall, return and message is the game's.
--   arm       a full gauge: the break of Striker takes Inferno from 6 to 4, once, with the line.  More Fights on the Broken arm take
--             nothing.  Once it has recovered, breaking it again takes two more.
--   last      one shield left: the break of Rough takes it, the count stops at 0, and Inferno is Broken; it comes back with all six.
--   spent     Inferno Broken already: the break of an arm leaves its count and its break alone, and says nothing.
--   felled    Rough's HP to 1: the Fight that fells it, its three shields on, takes two from Inferno, once though the Fight goes on
--             swinging; once it is back, its break takes two again.
--   once      Striker broken, then its HP to 1: the Fight that fells it Broken takes nothing more.
--   drawn     each time the line came up, Inferno's shield line already drew the loss (Ot6ArmShown), a break with it.
--   unfit     as Striker's break asks for the body, Inferno reads absent, then wounded, then with no HP (each DECLARED, for that one
--             question, and put back at the frame's end): nothing is taken, nothing breaks, nothing is said.
-- Mutants: build/attempts/wt/v058-bosses2/inferno2/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_kt_factory.mss.lua"
local function setByte(a, v) H.writeByte(a, v) end      -- the suite's two declared writers
local function setWord(a, v) H.writeWord(a, v) end

local INFERNO, STRIKER, ROUGH = 0x10C, 0x142, 0x141
local NAME, TAKES, ARM_LINE = { [0] = "Inferno", [1] = "Striker", [3] = "Rough" }, 2, 0x4C
local HP, SH, SHMAX, TICKS, CLASSES, PRESENT, ST1 = 0x3BF4, 0x3E38, 0x3E39, 0x3E88, 0x3E9C, 0x3AA0, 0x3EE4
local function E(s) return 8 + 2 * s end
local function up(s) return H.readByte(0x3A75) & (1 << s) ~= 0 end
local function ticks(s) return H.readByte(TICKS + E(s)) end
local function shields(s) return H.readByte(SH + E(s)) end

local acts, msgs, cur, held, frail, doctor, C = {}, {}, nil, false, false, nil, {}
local function close()
  if cur then cur.sh1, cur.tk1, cur.f1 = shields(0), ticks(0), H.frame; cur = nil end
end
local function watch()
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    close()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x < 8 then
      cur = { f = H.frame, seat = x // 2, cmd = H.readByte(0xB5), mons = H.readByte(0xB9), sh0 = shields(0), tk0 = ticks(0) }
      acts[#acts + 1] = cur
    end
  end, emu.callbackType.exec, d, d)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function()
    local id = H.readByte(H.readWord(0x76) + 1)
    msgs[#msgs + 1] = { f = H.frame, id = id }
    if id == ARM_LINE then
      -- what Inferno's shield line draws as the line comes up: the held gauge (OT6_SHOWN) while slot 0 is held (OT6_HOLD), else the
      -- live one
      msgs[#msgs].drawn = H.readByte(0x7EEE4D) & 1 == 1 and H.readByte(0x7EEE41) or (ticks(0) > 0 and 0x80 or shields(0))
      msgs[#msgs].live = ticks(0) > 0 and 0x80 or shields(0)
      if not C.shot then C.shot = H.frame + 24 end
    end
  end, emu.callbackType.exec, show, show)
  local g = H.sym("Ot6ArmGives")
  emu.addMemoryCallback(function() if emu.getState()["cpu.y"] & 0xFF ~= E(0) then C.gives = (C.gives or 0) + 1 end end,
    emu.callbackType.exec, g, g)
  emu.addMemoryCallback(function() if doctor and doctor.was == nil then doctor.was = doctor.put() end end, emu.callbackType.exec, g, g)
  emu.addEventCallback(function()
    if C.shot == H.frame then H.screenshot("inferno_arm") end
    if doctor and doctor.was and not doctor.back then doctor.back = true; doctor.undo(doctor.was) end
    if not held or not H.battleActive() then return end
    setWord(0x3A44, 0)
    for i = 0, 3 do
      if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(HP + 2 * i) > 0 then setWord(HP + 2 * i, 9999) end
    end
    setWord(HP + E(0), 20000)
    for _, s in ipairs({ 1, 3 }) do
      setByte(CLASSES + E(s), 0x3F)
      if up(s) and H.readWord(HP + E(s)) > 0 and frail ~= s then setWord(HP + E(s), 30000) end
    end
  end, emu.eventType.endFrame)
end
local function fighter()
  local base = H.sym("ItemProp") & 0x3FFFFF
  for i = 0, 3 do
    local ch, ok = H.readByte(0x3ED8 + 2 * i), true
    if ch ~= 0xFF then
      for o = 0x1F, 0x20 do
        local h = H.readByte(0x1600 + 37 * ch + o)
        if H.isWeapon(h) and (H.readRomByte(base + 30 * h + 27) ~= 0 or H.absorbedHand(1, h) or H.absorbedHand(3, h)) then ok = false end
      end
      if ok then return ch end
    end
  end
  return nil
end
local KB, A = nil, nil
-- (from the frame an arm was staged frail: a member's counter may fell it before the Fight that was planned for it)
local function frailNow(name, s)
  C.gives, C.f0, C.sh0, frail = 0, H.frame, shields(0), s
  setWord(HP + E(s), 1)
  H.log("[inferno] " .. name .. ": DECLARED: " .. NAME[s] .. "'s HP to 1")
end
local function saidSince()
  local n = 0
  for _, m in ipairs(msgs) do if m.f >= C.f0 and m.id == ARM_LINE then n = n + 1 end end
  return n
end
local function fightAt(name, slot)
  return H.seqStep({
    H.lazy(function()
      local n0, t0 = #acts, H.frame
      A = nil
      return H.kitBattle({ { who = KB, cmd = 0x00, boost = 0, slot = slot } }, { idle = "defend", care = false, maxFrames = 6600,
        giveUp = function()
          for i = n0 + 1, #acts do
            local a = acts[i]
            if H.readByte(0x3ED8 + 2 * a.seat) == KB and a.cmd == 0 and a.mons == 1 << slot and (a.f1 or H.frame - a.f >= 600) then
              if not a.f1 then close() end
              A = a
              return true
            end
          end
          return H.frame - t0 >= 6000
        end })
    end),
    H.call(function()
      H.assertEq(A ~= nil, true, "inferno " .. name .. ": the Fight on " .. NAME[slot] .. " was made")
      A.said = 0
      for _, m in ipairs(msgs) do if m.f >= A.f and m.id == ARM_LINE then A.said = A.said + 1 end end
      H.log(string.format("[inferno] %s f%d Fight on %s (shields %d, broken %d after it): Inferno's shields %d -> %d, broken %d -> %d%s",
        name, A.f, NAME[slot], shields(slot), ticks(slot), A.sh0, A.sh1, A.tk0, A.tk1, A.said > 0 and ", the line" or ""))
    end),
  })
end
local function breakArm(name, s)
  return H.seqStep({
    H.call(function() setByte(SH + E(s), 1); H.log("[inferno] " .. name .. ": DECLARED: " .. NAME[s] .. "'s gauge to 1") end),
    fightAt(name, s),
    H.call(function() H.assertEq(ticks(s) > 0, true, "inferno " .. name .. ": the Fight broke " .. NAME[s]) end),
  })
end
local function waitFor(name, pred, max, what)
  return H.seqStep({
    H.lazy(function()
      local t0 = H.frame
      return H.kitBattle({}, { idle = "defend", care = false, maxFrames = max + 600,
        giveUp = function() return pred() or H.frame - t0 >= max end })
    end),
    H.call(function() H.assertEq(pred(), true, "inferno " .. name .. ": " .. what) end),
  })
end
local S = {}
local function case(name)
  return H.seqStep({
    H.call(function() held = false; frail = false; doctor = nil; cur = nil end),
    H.fuseRestore(S, "inferno " .. name),
    H.call(function() held = true; H.log("[inferno] case " .. name .. ", from the battle's open; DECLARED: HP and the battle timer held") end),
  })
end
local function tookTwo(name, what)
  return H.call(function()
    H.assertEq(A.sh0 - A.sh1, TAKES, "inferno " .. name .. ": " .. what .. " took two shields from Inferno")
    H.assertEq(A.said, 1, "inferno " .. name .. ": \"Inferno's arm gives way!\" was shown once")
    H.assertEq(A.tk1, 0, "inferno " .. name .. ": Inferno is not Broken")
  end)
end
-- over the suite: every time the line came up, Inferno's shield line already drew what the arm had cost it
local function drawnWithIt()
  return H.call(function()
    local n, t = 0, {}
    for _, m in ipairs(msgs) do
      if m.id == ARM_LINE then
        n = n + 1
        t[n] = string.format("$%02X/$%02X", m.drawn, m.live)
      end
    end
    H.log("[inferno] Inferno's gauge as the line came up, drawn/live: " .. table.concat(t, " "))
    for _, m in ipairs(msgs) do
      if m.id == ARM_LINE then H.assertEq(m.drawn, m.live, "inferno: its shields are drawn gone by the time the line comes up") end
    end
    H.assertEq(n >= 6, true, "inferno: the line came six times or more over the suite")
  end)
end
local function tookNone(name, what)
  return H.call(function()
    H.assertEq(A.sh1, A.sh0, "inferno " .. name .. ": " .. what .. " took nothing from Inferno")
    H.assertEq(A.said, 0, "inferno " .. name .. ": and the line was not shown")
  end)
end
local function unfit(name, put, undo)
  return H.seqStep({
    case(name),
    H.call(function() doctor = { put = put, undo = undo }; H.log("[inferno] " .. name .. ": DECLARED: Inferno reads so for one question") end),
    breakArm(name, 1),
    H.call(function() H.assertEq(doctor.was ~= nil and doctor.back, true, "inferno " .. name .. ": the question was asked") end),
    tookNone(name, "an arm's break"),
    H.call(function() H.assertEq(A.tk1, 0, "inferno " .. name .. ": and nothing Broke"); H.log("[inferno] PASS " .. name) end),
  })
end
local function cell(addr, change)
  return function() local v = H.readByte(addr); setByte(addr, change(v)); return v end, function(v) setByte(addr, v) end
end

-- The cap: 14 keys ended at 15,558 to 21,845 frames (build/attempts/wt/v058-bosses2/inferno2/suite/); 60,000 is under 3x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control on the factory's save point", 1),
  H.absorbSafeArms(nil, { INFERNO, STRIKER, ROUGH }, { tag = "arms for Inferno" }),
  H.fieldCare({ threshold = 1.0, tag = "before Inferno" }),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.navTo(31, 18, { maxFrames = 6000, playBattles = "tactical", spare = { INFERNO },
    arrive = function()
      return (H.battleLoadStarted() and H.formationHas({ [INFERNO] = true })) or (H.fieldX() == 31 and H.fieldY() == 18)
    end }),
  H.driveUntil(function()
    return H.battleActive() and H.readWord(0x57C0) == INFERNO and H.readWord(0x57C2) == STRIKER and H.readWord(0x57C6) == ROUGH
      and up(0) and up(1) and up(3)
  end, 12000, { H.call(function() H.setPad((H.dialogWaiting() and H.frame % 8 < 4) and { "a" } or {}) end) },
    "Inferno's trigger, and the three bodies up"),
  H.call(function()
    H.setPad({})
    H.log(string.format("[inferno] battle key $%02X", H.readByte(0xBE)))
    KB = fighter()
    H.assertEq(KB ~= nil, true, "a member's hands hold no weapon special and no element an arm drinks")
    H.assertEq(string.format("%d %d %d", shields(0), shields(1), shields(3)), "6 3 3", "Inferno's, Striker's and Rough's shields")
    watch()
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  case("arm"),
  breakArm("arm", 1),
  tookTwo("arm", "Striker's break"),
  fightAt("arm", 1),
  H.call(function() H.assertEq(ticks(1) > 0, true, "inferno arm: Striker was still Broken (the precondition)") end),
  tookNone("arm", "a Fight on the Broken arm"),
  waitFor("arm", function() return ticks(1) == 0 end, 6000, "Striker recovered"),
  breakArm("arm", 1),
  tookTwo("arm", "Striker's second break"),
  H.logStep("[inferno] PASS arm"),

  case("last"),
  H.call(function() setByte(SH + E(0), 1); H.log("[inferno] last: DECLARED: Inferno's gauge to 1") end),
  breakArm("last", 3),
  H.call(function()
    H.assertEq(A.sh0 == 1 and A.sh1, 0, "inferno last: Rough's break took the one shield left, and the count stopped at 0")
    H.assertEq(A.tk0 == 0 and A.tk1 > 0, true, "inferno last: Inferno is Broken")
    H.assertEq(A.said, 1, "inferno last: the line was shown")
  end),
  waitFor("last", function() return ticks(0) == 0 end, 6000, "Inferno recovered"),
  H.call(function()
    H.assertEq(shields(0), H.readByte(SHMAX + E(0)), "inferno last: with its full gauge")
    H.log("[inferno] PASS last")
  end),

  case("spent"),
  H.call(function() setByte(SH + E(0), 1); H.log("[inferno] spent: DECLARED: Inferno's gauge to 1") end),
  breakArm("spent", 3),
  H.call(function() H.assertEq(ticks(0) > 0, true, "inferno spent: Inferno is Broken (the precondition)") end),
  breakArm("spent", 1),
  tookNone("spent", "an arm's break with Inferno Broken"),
  H.call(function()
    H.assertEq(A.tk1 <= A.tk0 and A.tk0 > 0, true, "inferno spent: its break ran on and did not start over")
    H.log("[inferno] PASS spent")
  end),

  case("felled"),
  H.call(function() frailNow("felled", 3) end),
  fightAt("felled", 3),
  -- (two or more: a Fight's second blow, its arm fallen, can land on Inferno and chip it as any keyed hit does)
  H.call(function()
    H.assertEq(C.sh0 - A.sh1 >= TAKES, true, "inferno felled: the blow that felled Rough took two shields from Inferno")
    H.assertEq(C.gives, 1, "inferno felled: the arm gave way once")
    H.assertEq(saidSince(), 1, "inferno felled: \"Inferno's arm gives way!\" was shown")
    C.away = nil
  end),
  -- (its counter raises it and hides it within one action: away for 90 frames on end is down)
  waitFor("felled", function()
    if up(3) then C.away = nil elseif C.away == nil then C.away = H.frame end
    return C.away ~= nil and H.frame - C.away >= 90
  end, 1500, "Rough fell and is away"),
  H.call(function() frail = false end),
  waitFor("felled", function() return up(3) end, 9000, "Rough came back"),
  -- (the case's own blows may have chipped Inferno near its last: from a full gauge, two taken is two)
  H.call(function() setByte(SH + E(0), 6); H.log("[inferno] felled: DECLARED: Inferno's gauge back to 6") end),
  breakArm("felled", 3),
  tookTwo("felled", "the break of an arm that came back"),
  H.logStep("[inferno] PASS felled"),

  case("once"),
  breakArm("once", 1),
  tookTwo("once", "Striker's break"),
  H.call(function() frailNow("once", 1) end),
  fightAt("once", 1),
  H.call(function()
    H.assertEq(C.gives, 0, "inferno once: felled while Broken, Striker gave way no second time")
    H.assertEq(saidSince(), 0, "inferno once: and the line was not shown again")
  end),
  H.lazy(function()
    C.away = nil
    return waitFor("once", function()
      if up(1) then C.away = nil elseif C.away == nil then C.away = H.frame end
      return C.away ~= nil and H.frame - C.away >= 90
    end, 1500, "Striker fell and is away")
  end),
  H.logStep("[inferno] PASS once"),

  unfit("absent", cell(PRESENT + E(0), function(v) return v & 0xFE end)),
  unfit("wounded", cell(ST1 + E(0), function(v) return v | 0x80 end)),
  unfit("no HP", function() local v = H.readWord(HP + E(0)); setWord(HP + E(0), 0); return v end, function(v) setWord(HP + E(0), v) end),

  drawnWithIt(),
  H.logStep("[inferno] PASS: an arm's break takes two, once a break, stops at zero, and asks nothing of a body that cannot pay"),
})
