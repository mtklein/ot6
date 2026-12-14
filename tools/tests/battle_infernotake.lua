-- @suite savestate=atma_entry slow
-- battle_infernotake.lua -- an arm broken by a take or by an element takes shields off Inferno too (docs/design/bosses-wor.md block 24,
-- wt/v058-bosses2; the weapon hits and the rule's edges are battle_inferno's).
--
-- Every break passes Ot6HitBroke, which asks Ot6ArmGives; Filch (and the Break spell, Bum Rush, Break Blade, Cleave's strip) comes to it
-- through Ot6TakeShields with 8-bit index registers, and Ot6ArmGives calls Ot6TakeShields again for the body.  The party that meets
-- Inferno on the line holds none of them, so this suite deals the fight to the one that does: atma_entry (gen_wor_kt_atma: CELES,
-- STRAGO, LOCKE and MOG below Atma, in Kefka's Tower), a random battle whose formation is staged to Inferno's (484), the real menus.
-- DECLARED SYNTHETIC SETUP (tools/state_write_waivers.txt): the formation; HP held (Inferno's at 20,000, the arms' at 30,000, each
-- member's at 9,999) and the battle timer at 0 (no Delta Hit); LOCKE's points to 1 before his Filch; the arm's gauge to 1;
-- no member counters (the Black Belt's bit cleared: a counter's Fight on the other arm broke it mid-case on some draws).
--   filch     LOCKE Filches Striker's last shield: Striker is Broken, Inferno goes from 6 to 4, LOCKE keeps one point beside the
--             turn's own, and "Inferno's arm gives way!" is shown.
--   ice       CELES's Ice, Rough's weakness, takes its last shield: the same.
--   slain     her Ice carries a Death that takes (DECLARED: the pending status $3DD4 as UpdateStatus begins, where CYAN's Scimitar puts
--             its own): Rough, its shields on and HP left, is slain outright; Inferno goes from 6 to 4, once, with the line, and its
--             shield line draws the loss by the time the line is up.  It is back and has stood 600 frames: nothing more was taken.
--   stone     the same with Petrify.
--   paid      Rough Broken first (DECLARED: its gauge 0 and its break running), then slain: nothing is taken and nothing said.
--   area      her Ice lands on all three (DECLARED: its targets; Ice a weakness of each, unknown; both arms' gauges 1): two arms give way in
--             one attack and a third body teaches "Weak against ice".  The line shown is the arms', Inferno has lost two for each arm and
--             one for the Ice, and its shield line draws it by the time the line is up.
--   mug       (#593, first, from the same snapshot) LOCKE's Mug on Striker (DECLARED: its HP to 1 as the Mug begins): the
--             blow fells it, and RULE stole: the steal's own line ($01-$03: nothing to take, a miss, "Stole ...") is shown,
--             and "Inferno's arm gives way!" after it.  v0.60 showed the arm's line alone.
-- Mutants: build/attempts/wt/v058-bosses2/inferno3/mutants.txt; stealmsg (configure.py: no steal line queued) red at
-- RULE stole: mug.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/atma_entry.mss.lua"
local function setByte(a, v) H.writeByte(a, v) end      -- the suite's two declared writers
local function setWord(a, v) H.writeWord(a, v) end

local FORMATION, INFERNO, LOCKE, CELES, FILCH_ROW, MUG_ROW, ICE = 484, 0x10C, 1, 6, 0x57, 0xE0, 0x01
local ARM_LINE = 0x4C
local HP, SH, TICKS, BP = 0x3BF4, 0x3E38, 0x3E88, 0x3E9C
local function E(s) return 8 + 2 * s end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
local function up(s) return H.readByte(0x3A75) & (1 << s) ~= 0 end

local staged, held, acts, msgs, cur = false, false, {}, {}, nil
local curse, gives, area = nil, 0, false             -- a status to land on Rough in the next cast; arms that gave way
local mugArm, mugLow = false, false                  -- Striker's HP to 1 as LOCKE's Mug begins, and held there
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
      if area and cur.cmd == 0x02 and cur.seat == seatOf(CELES) then area = false; setByte(0xB9, 0x0B) end
      if mugArm and cur.cmd == 0x05 and cur.seat == seatOf(LOCKE) then mugArm, mugLow = false, true; setWord(HP + E(1), 1) end
    end
  end, emu.callbackType.exec, d, d)
  -- (Ot6MsgShown_ext is the routine's first call: watched past it, at the pointer's read, the gauge reads as it is drawn)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function()
    msgs[#msgs + 1] = { f = H.frame, id = H.readByte(H.readWord(0x76) + 1),
      drawn = H.readByte(0x7EEE4D) & 1 == 1 and H.readByte(0x7EEE41) or H.readByte(SH + 8), live = H.readByte(SH + 8) }
  end, emu.callbackType.exec, show + 5, show + 5)
  local us = H.sym("UpdateStatus")
  emu.addMemoryCallback(function()
    if curse and cur and cur.cmd == 0x02 and cur.seat == seatOf(CELES) then
      setByte(0x3DD4 + E(3), H.readByte(0x3DD4 + E(3)) | curse)
      curse = nil
    end
  end, emu.callbackType.exec, us, us)
  local g = H.sym("Ot6ArmGives")
  emu.addMemoryCallback(function() if emu.getState()["cpu.y"] & 0xFF ~= 8 then gives = gives + 1 end end, emu.callbackType.exec, g, g)
  emu.addEventCallback(function()
    if not held or not H.battleActive() then return end
    setWord(0x3A44, 0)
    -- no one counters (the Black Belt's bit, $3C58 bit 1; DECLARED): on battle keys $3D and $ED STRAGO's answer to
    -- Striker's blow breaks Striker, rightly, in the middle of a case about the other arm (#593: paid and area went
    -- red on those keys, on v0.60's ROM too; build/attempts/wt/v061-display/item5/)
    for i = 0, 3 do setByte(0x3C58 + 2 * i, H.readByte(0x3C58 + 2 * i) & 0xFD) end
    for i = 0, 3 do
      if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(HP + 2 * i) > 0 then setWord(HP + 2 * i, 9999) end
    end
    setWord(HP + E(0), 20000)
    for _, s in ipairs({ 1, 3 }) do if up(s) and H.readWord(HP + E(s)) > 0 then setWord(HP + E(s), (mugLow and s == 1) and 1 or 30000) end end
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
-- her Ice with a status that takes Rough outright; then Rough back on the field, and 600 frames more
local function lethal(name, status, broken)
  local ice = { who = CELES, cmd = 0x02, spell = ICE, boost = 0, slot = 3 }
  return H.seqStep({
    H.fuseRestore(S, "take " .. name),
    H.call(function()
      cur, curse, gives, msgs = nil, status, 0, {}
      H.log(string.format("[take] %s: DECLARED: status 1 $%02X lands on Rough with the cast%s", name, status,
        broken and "; Rough Broken first (gauge 0, its break running)" or ""))
      if broken then setByte(SH + E(3), 0); setByte(TICKS + E(3), 14) end
    end),
    act(name, ice),
    H.lazy(function()
      local t0, down, back = H.frame, false, nil
      return H.kitBattle({}, { idle = "defend", care = false, maxFrames = 9600, giveUp = function()
        if not up(3) then down, back = true, nil elseif down and back == nil then back = H.frame end
        A.back = back ~= nil and H.frame - back >= 600
        return A.back or H.frame - t0 >= 9000
      end })
    end),
    H.call(function()
      local a, n = A.act, 0
      H.assertEq(curse == nil and A.back, true, "take " .. name .. ": Rough went down and came back, and 600 frames passed")
      for _, m in ipairs(msgs) do
        if m.id == ARM_LINE then
          n = n + 1
          H.assertEq(m.drawn, m.live, "take " .. name .. ": Inferno's shield line draws the loss by the time the line is up")
        end
      end
      local want = broken and 0 or 1
      H.log(string.format("[take] %s: gave way %d time(s), the line %d; Inferno's shields %d at the cast, %d now", name, gives, n,
        a.sh0, H.readByte(SH + 8)))
      H.assertEq(gives, want, "take " .. name .. ": the arm gave way " .. (broken and "no second time" or "once"))
      H.assertEq(n, want, "take " .. name .. ": \"Inferno's arm gives way!\" was shown " .. (broken and "no time" or "once"))
      H.assertEq(a.sh0 - H.readByte(SH + 8), 2 * want, "take " .. name .. ": " .. (broken and "nothing" or "two shields") .. " left Inferno")
      H.log("[take] PASS " .. name)
    end),
  })
end

-- The cap: 14 keys ended at 13,722 to 17,107 frames (build/attempts/wt/v058-bosses2/inferno3/suite/); 60,000 is about 3x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, {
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
  -- a Mug that fells an arm: its steal's line and the arm's, each its own message (#593)
  H.fuseRestore(S, "take mug"),
  H.call(function()
    cur, curse, gives, msgs, mugArm = nil, nil, 0, {}, true
    H.log("[take] mug: DECLARED: Striker's HP to 1 as LOCKE's Mug begins, so that it fells it")
  end),
  act("mug", { who = LOCKE, cmd = 0x05, row = MUG_ROW, boost = 0, slot = 1 }),
  H.call(function()
    mugLow = false
    local t, steal, arm = {}, nil, nil
    for i, m in ipairs(msgs) do
      if m.f < A.act.f then goto next end
      t[#t + 1] = string.format("$%02X f%d", m.id, m.f)
      if m.id >= 0x01 and m.id <= 0x03 and not steal then steal = i end
      if m.id == ARM_LINE and not arm then arm = i end
      ::next::
    end
    H.log(string.format("[take] mug: messages %s; Striker's HP %d; Inferno's shields %d -> %d", table.concat(t, ", "),
      H.readWord(HP + E(1)), A.act.sh0, A.act.sh1))
    H.assertEq(gives, 1, "take mug: control: the Mug felled Striker, which gave way")
    H.assertEq(A.act.sh0, 6, "take mug: control: Inferno had all six as the Mug began")
    H.assertEq(arm ~= nil, true, "RULE stole: mug: \"Inferno's arm gives way!\" is shown")
    H.assertEq(steal ~= nil, true, "RULE stole: mug: the steal's own line is shown too")
    H.assertEq(steal < arm, true, "RULE stole: mug: the steal's line comes first")
    H.log("[take] PASS mug")
  end),


  H.fuseRestore(S, "take filch"),                    -- (the mug case ran from the snapshot first)
  H.call(function() cur, gives, msgs = nil, 0, {} end),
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
  end),

  lethal("slain", 0x80, false),
  lethal("stone", 0x40, false),
  lethal("paid", 0x80, true),

  H.fuseRestore(S, "take area"),
  H.call(function()
    cur, curse, gives, msgs, area = nil, nil, 0, {}, true
    for _, s in ipairs({ 0, 1, 3 }) do
      setByte(0x3BE0 + E(s), 0x02); setByte(0x3BCC + E(s), 0); setByte(0x3E89 + E(s), 0)
    end
    setByte(SH + E(1), 1); setByte(SH + E(3), 1)
    H.log("[take] area: DECLARED: Ice on all three bodies, a weakness of each and not yet known; both arms' gauges to 1")
  end),
  act("area", { who = CELES, cmd = 0x02, spell = ICE, boost = 0, slot = 3 }),
  H.call(function()
    local n, t = 0, {}
    for _, m in ipairs(msgs) do
      t[#t + 1] = string.format("$%02X", m.id)
      if m.id == ARM_LINE then
        n = n + 1
        H.assertEq(m.drawn, m.live, "take area: Inferno's shield line draws the loss by the time the line is up")
      end
    end
    H.log(string.format("[take] area: the arms gave way %d times; messages %s; Inferno's shields %d -> %d", gives, table.concat(t, " "),
      A.act.sh0, A.act.sh1))
    H.assertEq(gives, 2, "take area: both arms gave way")
    H.assertEq(string.format("%d %d", A.act.sh0, A.act.sh1), "6 1", "take area: two shields for each arm and one for the Ice")
    H.assertEq(n, 1, "take area: the line shown for the attack is \"Inferno's arm gives way!\"")
    H.log("[take] PASS area")
  end),

  H.call(function() held = false end),
  H.logStep("[take] PASS: a take, an element, a death, stone, an area hit and a Mug on an arm each take shields off Inferno once"),
})
