-- @suite savestate=atma_entry slow
-- battle_infernotake.lua -- an arm broken by a take or by an element takes shields off Inferno too (docs/design/bosses-wor.md block 24,
-- wt/v058-bosses2; the weapon hits and the rule's edges are battle_inferno's).
--
-- Every break passes Ot6HitBroke, which asks Ot6ArmGives; Filch (and the Break spell, Bum Rush, Break Blade, Cleave's strip) comes to it
-- through Ot6TakeShields with 8-bit index registers, and Ot6ArmGives calls Ot6TakeShields again for the body.  The party that meets
-- Inferno on the line holds none of them, so this suite deals the fight to the one that does: atma_entry (gen_wor_kt_atma: CELES,
-- STRAGO, LOCKE and MOG below Atma, in Kefka's Tower), a random battle whose formation is staged to Inferno's (484), the real menus.
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt): the formation; HP held (Inferno's at 20,000, the arms' at 30,000, each
-- member's at 9,999) and the battle timer at 0 (no Delta Hit); LOCKE's points to 1 before his Filch; the arm's gauge to 1.
--   filch     LOCKE Filches Striker's last shield: Striker is Broken, Inferno goes from 6 to 4, LOCKE keeps one point beside the
--             turn's own, and "Inferno's arm gives way!" is shown.
--   ice       CELES's Ice, Rough's weakness, takes its last shield: the same.
-- Mutants: build/attempts/wt/v058-bosses2/inferno2/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/atma_entry.mss.lua"
local function setByte(a, v) H.writeByte(a, v) end      -- the suite's two declared writers
local function setWord(a, v) H.writeWord(a, v) end

local FORMATION, INFERNO, LOCKE, CELES, FILCH_ROW, ICE = 484, 0x10C, 1, 6, 0x57, 0x01
local ARM_LINE = 0x4C
local HP, SH, TICKS, BP = 0x3BF4, 0x3E38, 0x3E88, 0x3E9C
local function E(s) return 8 + 2 * s end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
local function up(s) return H.readByte(0x3A75) & (1 << s) ~= 0 end

local staged, held, acts, msgs, cur = false, false, {}, {}, nil
local function close()
  if cur then cur.sh1, cur.bp1, cur.f1 = H.readByte(SH + 8), H.readByte(BP + 2 * cur.seat), H.frame; cur = nil end
end
local function watch()
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    close()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x < 8 then
      cur = { f = H.frame, seat = x // 2, cmd = H.readByte(0xB5), mons = H.readByte(0xB9), sh0 = H.readByte(SH + 8),
        bp0 = H.readByte(BP + x) }
      acts[#acts + 1] = cur
    end
  end, emu.callbackType.exec, d, d)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function() msgs[#msgs + 1] = { f = H.frame, id = H.readByte(H.readWord(0x76) + 1) } end,
    emu.callbackType.exec, show, show)
  emu.addEventCallback(function()
    if not held or not H.battleActive() then return end
    setWord(0x3A44, 0)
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
      for _, m in ipairs(msgs) do if m.f >= a.f and m.id == ARM_LINE then a.msg = true end end
      H.log(string.format("[take] %s: f%d char %d command $%02X at slot %d: Inferno's shields %d -> %d, points %d "
        .. "-> %d%s", name, a.f, entry.who, a.cmd, entry.slot, a.sh0, a.sh1, a.bp0, a.bp1,
        a.msg and ", \"Inferno's arm gives way!\"" or ""))
    end),
  })
end
local S = {}

-- The cap: 14 keys ended under 2,900 frames (build/attempts/wt/v058-bosses2/inferno2/suite/); 10,000 is about 3x.
H.run({ maxFrames = 10000 }, {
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

  H.call(function() setByte(SH + E(1), 1); H.log("[take] filch: DECLARED: Striker's gauge to 1") end),
  act("filch", { who = LOCKE, cmd = 0x05, row = FILCH_ROW, boost = 0, slot = 1 }),
  H.call(function()
    local a = A.act
    H.assertEq(H.readByte(TICKS + E(1)) > 0, true, "take filch: LOCKE's Filch broke Striker")
    H.assertEq(string.format("%d %d", a.sh0, a.sh1), "6 4", "take filch: and two shields left Inferno with it")
    H.assertEq(H.readByte(TICKS + 8), 0, "take filch: Inferno is not Broken")
    H.assertEq(a.bp1 - a.bp0, 2, "take filch: LOCKE kept the one he took as a point, beside the turn's own")
    H.assertEq(a.msg, true, "take filch: \"Inferno's arm gives way!\" was shown")
    H.log("[take] PASS filch")
  end),

  H.fuseRestore(S, "take ice"),
  H.call(function()
    cur = nil; setByte(SH + E(3), 1); H.log("[take] ice: DECLARED: Rough's gauge to 1")
    H.assertEq(seatOf(CELES) ~= nil and H.knowsSpell(CELES, ICE), true, "CELES is seated and knows Ice")
  end),
  act("ice", { who = CELES, cmd = 0x02, spell = ICE, boost = 0, slot = 3 }),
  H.call(function()
    local a = A.act
    H.assertEq(H.readByte(TICKS + E(3)) > 0, true, "take ice: CELES's Ice broke Rough")
    H.assertEq(string.format("%d %d", a.sh0, a.sh1), "6 4", "take ice: and two shields left Inferno with it")
    H.assertEq(a.msg, true, "take ice: \"Inferno's arm gives way!\" was shown")
    H.log("[take] PASS ice")
    held = false
  end),
  H.logStep("[take] PASS: Filch and Ice on an arm take shields off Inferno"),
})
