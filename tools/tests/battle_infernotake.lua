-- @suite savestate=atma_entry slow
-- battle_infernotake.lua -- Inferno's arms guard its last shield from the takes that ask for no weakness, too (docs/design/bosses-wor.md
-- block 24, wt/v058-bosses2; the hits are battle_inferno's).
--
-- Filch, the Break spell, Bum Rush, Break Blade and Cleave's strip take shields through one leaf, Ot6TakeShields, which asks
-- Ot6Guarded; Filch asks it before it banks the point it keeps.  The party that meets Inferno on the line holds none of them, so this
-- suite deals the fight to the one that does: atma_entry (gen_wor_kt_atma: CELES, STRAGO, LOCKE and MOG below Atma, in Kefka's
-- Tower), a random battle whose formation is staged to Inferno's (484), and LOCKE's Filch through the menu.
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt): the formation; HP held (Inferno's at 20,000, the arms' at 30,000, each
-- member's at 9,999) and the battle timer at 0 (no Delta Hit); LOCKE's points to 1 before each Filch; Inferno's
-- gauge to 1, or 2, but in the first case; and in the third Striker's gauge to 1 and every class a key to it for the Fight that breaks it.
--   spare     both arms up, a full gauge: Filch takes one shield and keeps a point.
--   guarded   both arms up, one shield left: Filch takes nothing and keeps no point (LOCKE gains the turn's own), and "Break or fell an arm first!"
--             is shown.
--   boosted   both arms up, two shields left: a Filch boosted one point, which takes two, takes one and leaves the last.
--   bolt      both arms up, one shield left: CELES's Bolt, its weakness, is refused the same way and does its damage.
--   open      Striker Broken by a Fight: the same Filch takes the last shield, Inferno is Broken, LOCKE keeps a point, and the message is
--             not shown.
-- Mutants: build/attempts/wt/v058-bosses2/inferno/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/atma_entry.mss.lua"
local function setByte(a, v) H.writeByte(a, v) end      -- the suite's two declared writers
local function setWord(a, v) H.writeWord(a, v) end

local FORMATION, INFERNO, LOCKE, CELES, FILCH_ROW, BOLT = 484, 0x10C, 1, 6, 0x57, 0x02
local GUARDED = 0x4C
local HP, SH, TICKS, CLASSES, BP = 0x3BF4, 0x3E38, 0x3E88, 0x3E9C, 0x3E9C
local function E(s) return 8 + 2 * s end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
local function up(s) return H.readByte(0x3A75) & (1 << s) ~= 0 end

local staged, held, acts, msgs, cur = false, false, {}, {}, nil
local function close()
  if cur then cur.sh1, cur.bp1, cur.f1 = H.readByte(SH + 8), H.readByte(BP + 2 * cur.seat), H.frame
    cur.hit = cur.hit or (H.readWord(HP + 8) < 20000); cur = nil end
end
local function watch()
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    close()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x < 8 then
      cur = { f = H.frame, seat = x // 2, cmd = H.readByte(0xB5), mons = H.readByte(0xB9), sh0 = H.readByte(SH + 8),
        bp0 = H.readByte(BP + x), tick = H.readByte(TICKS + E(1)) }
      acts[#acts + 1] = cur
    end
  end, emu.callbackType.exec, d, d)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function() msgs[#msgs + 1] = { f = H.frame, id = H.readByte(H.readWord(0x76) + 1) } end,
    emu.callbackType.exec, show, show)
  emu.addEventCallback(function()
    if not held or not H.battleActive() then return end
    setWord(0x3A44, 0)
    if cur and H.readWord(HP + 8) < 20000 then cur.hit = true end
    for i = 0, 3 do
      if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(HP + 2 * i) > 0 then setWord(HP + 2 * i, 9999) end
    end
    setWord(HP + E(0), 20000)
    for _, s in ipairs({ 1, 3 }) do if up(s) and H.readWord(HP + E(s)) > 0 then setWord(HP + E(s), 30000) end end
  end, emu.eventType.endFrame)
end
local A = {}
-- one member's action at a slot; its record in A.act once it is over (the next action begun, or 600 frames)
local function act(name, entry)
  return H.seqStep({
    H.lazy(function()
      local n0, t0 = #acts, H.frame
      A.act = nil
      if entry.cmd == 0x05 then
        setByte(BP + 2 * seatOf(LOCKE), 1)
        H.log("[take] " .. name .. ": DECLARED: LOCKE's points to 1")
      end
      return H.kitBattle({ entry }, { idle = "defend", care = false, maxFrames = 6600, giveUp = function()
        for i = n0 + 1, #acts do
          local a = acts[i]
          if H.readByte(0x3ED8 + 2 * a.seat) == entry.who and a.cmd == entry.cmd and a.mons == 1 << entry.slot
             and (a.f1 or H.frame - a.f >= 600) then
            if not a.f1 then close() end
            A.act = a
            return true
          end
        end
        return H.frame - t0 >= 6000
      end })
    end),
    H.call(function()
      local a = A.act
      H.assertEq(a ~= nil, true, "take " .. name .. ": the action was made")
      a.msg = false
      for _, m in ipairs(msgs) do if m.f >= a.f and m.id == GUARDED then a.msg = true end end
      H.log(string.format("[take] %s: f%d char %d command $%02X at slot %d (Striker's break %d): Inferno's shields %d -> %d, points %d "
        .. "-> %d%s", name, a.f, entry.who, a.cmd, entry.slot, a.tick, a.sh0, a.sh1, a.bp0, a.bp1,
        a.msg and ", \"Break or fell an arm first!\"" or ""))
    end),
  })
end
local FILCH = { who = LOCKE, cmd = 0x05, row = FILCH_ROW, boost = 0, slot = 0 }
local S = {}

-- The cap: 14 keys ended under 10,000 frames (build/attempts/wt/v058-bosses2/inferno/suite/); 30,000 is 3x.
H.run({ maxFrames = 30000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "field control below Atma", 1),
  H.call(function()
    local lb = H.sym("LoadBattleProp")
    emu.addMemoryCallback(function()
      if staged then return end
      staged = true
      H.log(string.format("[take] f%d DECLARED: the battle's formation $%03X -> %d (Inferno and its arms)", H.frame,
        H.readWord(0x11E0) & 0x7FFF, FORMATION))
      H.writeWord(0x11E0, FORMATION)
    end, emu.callbackType.exec, lb, lb)
  end),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.paceToEncounter("take", 0),
  H.call(function()
    H.log(string.format("[take] battle key $%02X", H.readByte(0xBE)))
    H.assertEq(H.readWord(0x57C0) == INFERNO and up(0) and up(1) and up(3), true, "Inferno and both arms stand")
    H.assertEq(seatOf(LOCKE) ~= nil, true, "LOCKE is seated (gen_wor_kt_atma's party 2)")
    watch()
    held = true
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  act("spare", FILCH),
  H.call(function()
    local a = A.act
    H.assertEq(a.sh0 - a.sh1, 1, "take spare: with shields to spare Filch took one, both arms up")
    H.assertEq(a.bp1 - a.bp0, 2, "take spare: and LOCKE kept it as a point beside the turn's own")
    H.assertEq(a.msg, false, "take spare: no refusal was shown")
    H.log("[take] PASS spare")
  end),

  H.fuseRestore(S, "take guarded"),
  H.call(function() cur = nil; setByte(SH + 8, 1); H.log("[take] guarded: DECLARED: Inferno's gauge to 1") end),
  act("guarded", FILCH),
  H.call(function()
    local a = A.act
    H.assertEq(a.tick, 0, "take guarded: Striker was not Broken (the precondition)")
    H.assertEq(a.sh1, a.sh0, "take guarded: Filch did not take the last shield")
    H.assertEq(a.bp1 - a.bp0, 1, "take guarded: LOCKE gained the turn's own point and kept none")
    H.assertEq(a.msg, true, "take guarded: \"Break or fell an arm first!\" was shown")
    H.log("[take] PASS guarded")
  end),

  H.fuseRestore(S, "take boosted"),
  H.call(function() cur = nil; setByte(SH + 8, 2); H.log("[take] boosted: DECLARED: Inferno's gauge to 2") end),
  act("boosted", { who = LOCKE, cmd = 0x05, row = FILCH_ROW, boost = 1, slot = 0 }),
  H.call(function()
    local a = A.act
    H.assertEq(a.sh0 == 2 and a.sh1, 1, "take boosted: a Filch for two took one and left the last")
    H.assertEq(a.msg, true, "take boosted: \"Break or fell an arm first!\" was shown")
    H.log("[take] PASS boosted")
  end),

  H.fuseRestore(S, "take bolt"),
  H.call(function()
    cur = nil; setByte(SH + 8, 1); H.log("[take] bolt: DECLARED: Inferno's gauge to 1")
    H.assertEq(seatOf(CELES) ~= nil and H.knowsSpell(CELES, BOLT), true, "CELES is seated and knows Bolt")
  end),
  act("bolt", { who = CELES, cmd = 0x02, spell = BOLT, boost = 0, slot = 0 }),
  H.call(function()
    local a = A.act
    H.assertEq(a.sh0 == 1 and a.sh1, 1, "take bolt: the weakness did not take the last shield")
    H.assertEq(a.hit, true, "take bolt: and did its damage")
    H.assertEq(a.msg, true, "take bolt: \"Break or fell an arm first!\" was shown")
    H.log("[take] PASS bolt")
  end),

  H.fuseRestore(S, "take open"),
  H.lazy(function()
    cur = nil
    setByte(SH + E(1), 1)
    setByte(CLASSES + E(1), 0x3F)
    setByte(SH + 8, 1)
    H.log("[take] open: DECLARED: Inferno's gauge to 1; Striker's to 1, every class a key to it")
    -- (the breaker: a standing member but LOCKE, neither hand's weapon with a special effect)
    local base, who = H.sym("ItemProp") & 0x3FFFFF, nil
    for i = 0, 3 do
      local ch = H.readByte(0x3ED8 + 2 * i)
      if ch ~= 0xFF and ch ~= LOCKE and who == nil then
        local ok = true
        for o = 0x1F, 0x20 do
          local h = H.readByte(0x1600 + 37 * ch + o)
          if H.isWeapon(h) and (H.readRomByte(base + 30 * h + 27) ~= 0 or H.absorbedHand(1, h)) then ok = false end
        end
        if ok then who = ch end
      end
    end
    H.assertEq(who ~= nil, true, "a member's plain weapon can break Striker")
    return act("open", { who = who, cmd = 0x00, boost = 0, slot = 1 })
  end),
  H.call(function() H.assertEq(H.readByte(TICKS + E(1)) > 0, true, "take open: the Fight broke Striker") end),
  act("open", FILCH),
  H.call(function()
    local a = A.act
    H.assertEq(a.tick > 0, true, "take open: Striker was Broken as LOCKE Filched (the precondition)")
    H.assertEq(a.sh0 == 1 and a.sh1 == 0 and H.readByte(TICKS + 8) > 0, true, "take open: Filch took the last shield: Inferno is Broken")
    H.assertEq(a.bp1 - a.bp0, 2, "take open: LOCKE kept it as a point beside the turn's own")
    H.assertEq(a.msg, false, "take open: the refusal's message was not shown")
    H.log("[take] PASS open")
    held = false
  end),
  H.logStep("[take] PASS: Filch and Bolt refused by the arms, and Filch paid once one is Broken"),
})
