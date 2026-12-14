-- @suite savestate=wor_ancient_dragon slow
-- battle_bluedrgn.lua -- the Blue Dragon under the boss contract (docs/design/bosses-wor.md block 21, wt/v058-bosses2): the
-- thief of buffs says whose Haste it wants a turn before it takes it, and a break stops the theft.
--
-- Its script (ai_script.asm AIScript::_338): on a turn when a member is Hasted and it has neither Haste nor Safe itself, once a
-- rotation, it says "Blue Dragon eyes your Haste!" (battle dialogue $A9), glows, Slows itself ($19, Magic) and sets monster
-- switches 1 (vanilla's "once a rotation") and 2; its next turn is Rippler ($9E, a Lore: the two bodies trade statuses), on the
-- first Hasted seat, or on any standing member if nobody is Hasted by then.  Under the contract (Ot6FuseTbl's row $0152) a
-- break in between clears switch 2 and leaves switch 1: no theft, and a whole rotation before the next line.
--
-- Boots wor_ancient_dragon (gen_wor_ancient: CELES, RELM, CYAN and TERRA on the queen's floor, dressed and healed for it), walks
-- to it and touches it.  From a snapshot at the battle's open:
--   none      nothing written: nobody is Hasted, the party Defends through eight of its turns; it never speaks the line, never
--             Slows itself and never casts Rippler.
--   trade     nothing written in its first fuse: CELES casts Haste on the seat that dodges magic least; the line, its Slow on itself on the same
--             turn, and Rippler on its next turn, at that seat.  Rippler can miss (vanilla's hit rate, the member's magic block), so
--             the case plays on, up to eight fuses, until one lands: then the member has lost Haste and wears its Slow, and it
--             has the Haste and no Slow.  A fuse whose line or Rippler does not come fails the case there.  The one write
--             (DECLARED): after a fuse whose Rippler was cast and traded nothing (a miss, seen as the member keeping its Haste
--             and the dragon its Slow), each standing member's HP goes back to its maximum before the next fuse, since the
--             party only Defends.  Nothing else writes in the case, and nothing before its first miss.  After the trade
--             the party Defends through two more of its turns: no Rippler and no line.
--   then M.fuseCases' three (the staging is DECLARED there: the gauge, the row's classes for the breaking Fight, HP held):
--   unbroken  the line, the mark, Rippler on its next turn, the mark gone.
--   broken    a Fight in the fuse breaks it: the cancel, switch 2 clear and switch 1 kept, the Haste still the member's and the
--             Slow still its own; no line on its first two turns back (its rotation), then the second line.
--   outside   a break with no fuse lit cancels nothing.
--   unhasted  (DECLARED: HP held) the Haste is taken off again between the line and Rippler: the announced Rippler comes all the
--             same, on a standing member.
--   and over the whole suite: no Rippler without its line.
-- Mutants: configure.py's bluedrgn_* edges (MUTANTS' blue* ROMs), each red at its own assertion; evidence in
-- build/attempts/wt/v061-bluedrgn/ (HANDOVER.md).  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local WRITE = { byte = function(a, v) H.writeByte(a, v) end, word = function(a, v) H.writeWord(a, v) end }
local STATE = "build/states/wor_ancient_dragon.mss.lua"

local BLUE, RIPPLER, LINE = 0x152, 0x9E, 0xA9
local CELES = 6
local MAGIC, LORE = 0x02, 0x0C
local HASTE_SPELL, SLOW_SPELL, DISPEL = 0x1F, 0x19, 0x2C
local ST3, HASTE, SLOW = 0x3EF8, 0x08, 0x04
local MAP_AQUEEN = 408

local function slotOf()
  for s = 0, 5 do
    if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x57C0 + s * 2) == BLUE then return s end
  end
  return nil
end
local function ent() local s = slotOf(); return s and 8 + 2 * s end
local function has(e, bit) return H.readByte(ST3 + e) & bit ~= 0 end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
-- the member a spell of CELES's is for: standing, not CELES herself, the one whose magic block leaves Rippler the best chance
-- ($3B55: the engine's inverted magic block, 255 = none: the largest)
local function mark()
  local best = nil
  for i = 0, 3 do
    if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readByte(0x3ED8 + 2 * i) ~= CELES and H.readWord(0x3BF4 + 2 * i) > 0
       and (best == nil or H.readByte(0x3B55 + 2 * i) > H.readByte(0x3B55 + 2 * best)) then best = i end
  end
  return best
end
-- a standing member who can take a Haste off again, and with what: Dispel (CYAN's Alexandr), or Slow
local function unhaster()
  for _, sp in ipairs({ DISPEL, SLOW_SPELL }) do
    for i = 0, 3 do
      local ch = H.readByte(0x3ED8 + 2 * i)
      if ch ~= 0xFF and H.readWord(0x3BF4 + 2 * i) > 0 and H.knowsSpell(ch, sp) then return ch, sp end
    end
  end
  return nil
end
-- it wanders the queen's east room (408), the one object there
local function dragonObj()
  for o = 0x10, 0x14 do
    if H.objX(o) ~= 0 and H.objY(o) >= 45 and H.objX(o) >= 40 then return o end
  end
  return nil
end

local lines, slows, rips, turns, unannounced, gen = {}, {}, {}, {}, 0, 0
local function inGen(t, from)
  local out = {}
  for _, e in ipairs(t) do if e.gen == gen and e.f >= (from or 0) then out[#out + 1] = e end end
  return out
end
local function watchAll()
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x ~= ent() then return end
    local cmd, arg = H.readByte(0xB5), H.readByte(0xB6)
    local e = { f = H.frame, gen = gen, turn = #turns, seats = H.readByte(0xB8), mons = H.readByte(0xB9) }
    if cmd == 0x21 and arg == LINE then lines[#lines + 1] = e end
    if cmd == MAGIC and arg == SLOW_SPELL then slows[#slows + 1] = e end
    if cmd == LORE and arg == RIPPLER then
      local l = lines[#lines]
      e.told = l ~= nil and l.gen == gen and not l.used
      if l then l.used = true end
      if not e.told then unannounced = unannounced + 1 end
      e.hasted, e.stand, e.own = 0, 0, H.readByte(ST3 + x)
      for i = 0, 3 do
        if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(0x3BF4 + 2 * i) > 0 then
          e.stand = e.stand | (1 << i)
          if has(2 * i, HASTE) then e.hasted = e.hasted | (1 << i) end
        end
      end
      rips[#rips + 1] = e
      H.log(string.format("[blue] f%d Rippler dispatched at seats $%02X (Hasted $%02X, standing $%02X): %s", H.frame, e.seats,
        e.hasted, e.stand, e.told and "its line came since the Rippler before" or "UNANNOUNCED"))
    end
  end, emu.callbackType.exec, H.sym("_dispatcher"), H.sym("_dispatcher"))
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x == ent() then turns[#turns + 1] = { f = H.frame, gen = gen, mvar = H.readByte(0x3DAC + x) } end
  end, emu.callbackType.exec, H.sym("ExecMonsterAction"), H.sym("ExecMonsterAction"))
end

-- the party's part while a fuse arms: CELES casts Haste on the marked seat if it is not Hasted; everyone else Defends.  A dragon
-- that has stolen a Haste wants no other (vanilla's condition), so if a missed try let it, the party takes that off first
local function hasteArm(pred, max)
  local t0 = nil
  return H.lazy(function()
    t0 = H.frame
    local m, plan = mark(), {}
    if has(ent(), HASTE) then
      local who, sp = unhaster()
      H.log(string.format("[blue] f%d it wears a stolen Haste: char %d casts $%02X on it first", H.frame, who, sp))
      plan[1] = { who = who, cmd = MAGIC, boost = 0, spell = sp, slot = slotOf() }
    end
    if not has(2 * m, HASTE) then
      plan[#plan + 1] = { who = CELES, cmd = MAGIC, boost = 0, spell = HASTE_SPELL, allySeat = m }
      H.log(string.format("[blue] f%d CELES's Haste is for seat %d (char %d, $3B55 = %d)", H.frame, m,
        H.readByte(0x3ED8 + 2 * m), H.readByte(0x3B55 + 2 * m)))
    end
    return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = max + 600,
      giveUp = function() return pred() or H.frame - t0 >= max end })
  end)
end

local S, T = {}, {}
-- one fuse of the trade case: the line, the Slow on itself, Rippler on its next turn at the Hasted seat; T.landed if it traded
local function tradeFuse()
  return H.cond(function() return not T.landed end, {
    H.call(function()
      T.n = (T.n or 0) + 1; T.from = H.frame
      -- after a miss, DECLARED: each standing member's HP to its own maximum, as the unhasted case holds it.  The party
      -- only Defends through a fuse (about 6,000 frames of the dragon's turns), so two misses left it too low for a third
      -- (v0.60's replay: two misses at seat 3, $3B55 = 202, and the party fell at f17,088; with this, the third landed).
      -- T.missed is set only where the fuse before saw its Rippler cast and trade nothing; a fuse without its line or
      -- its Rippler fails its own assertions, so no fuse follows it
      H.assertEq(T.n == 1 or T.missed == T.n - 1, true, string.format("blue trade: fuse %d follows a missed Rippler", T.n))
      if T.missed == T.n - 1 then
        H.log(string.format("[blue] trade, fuse %d: after fuse %d's missed Rippler, each standing member's HP to its "
          .. "maximum (DECLARED)", T.n, T.missed))
        for i = 0, 3 do
          if H.readWord(0x3BF4 + 2 * i) > 0 then WRITE.word(0x3BF4 + 2 * i, H.readWord(0x3C1C + 2 * i)) end
        end
      end
    end),
    hasteArm(function()
      local l = inGen(lines, T.from)[1]         -- (or two of its turns past the line with no Rippler)
      return #inGen(rips, T.from) > 0 or (l ~= nil and #turns >= l.turn + 3)
    end, 30000),
    H.call(function()
      local l, s, r = inGen(lines, T.from)[1], inGen(slows, T.from)[1], inGen(rips, T.from)[1]
      for _, x in ipairs(inGen(rips, T.from)) do
        H.assertEq(x.told, true, "blue trade: no Rippler without its line (each has its line since the one before)")
      end
      H.assertEq(l ~= nil, true, "blue trade: the line came with a member Hasted")
      H.assertEq(r ~= nil, true, "blue trade: Rippler came within two of its turns after the line")
      H.assertEq(s ~= nil and s.turn == l.turn and s.mons == 1 << slotOf() and s.seats == 0, true,
        "blue trade: it Slows itself on the turn it speaks")
      H.assertEq(r.turn - l.turn, 1, "blue trade: Rippler comes on its next turn")
      local first = 0
      for i = 3, 0, -1 do if r.hasted & (1 << i) ~= 0 then first = 1 << i end end
      H.assertEq(first ~= 0 and r.seats, first, "blue trade: at the first Hasted seat")
      T.seat = 0
      while first > 1 do first = first >> 1; T.seat = T.seat + 1 end
      H.assertEq(r.own & (SLOW | HASTE), SLOW, "blue trade: it wears its own Slow and no Haste as Rippler "
        .. "is cast")
    end),
    (function()
      local t0
      return H.lazy(function()
        t0 = H.frame
        return H.kitBattle({}, { idle = "defend", care = false, maxFrames = 1200, giveUp = function() return H.frame - t0 >= 420 end })
      end)
    end)(),
    H.call(function()
      local e, m = ent(), 2 * T.seat
      T.landed = has(e, HASTE)
      T.after = #turns
      H.log(string.format("[blue] trade, fuse %d: after Rippler seat %d's status 3 is $%02X and the dragon's $%02X: %s", T.n,
        T.seat, H.readByte(ST3 + m), H.readByte(ST3 + e), T.landed and "LANDED" or "missed"))
      if T.landed then
        H.assertEq(has(m, HASTE), false, "blue trade: the member lost its Haste")
        H.assertEq(has(m, SLOW), true, "blue trade: and wears the dragon's Slow")
        H.assertEq(has(e, SLOW), false, "blue trade: the dragon's Slow is gone")
      else
        H.assertEq(has(m, HASTE) and not has(m, SLOW) and has(e, SLOW), true, "blue trade: a Rippler that misses trades nothing")
        T.missed = T.n
      end
    end),
  }, {})
end
local AW = nil

-- The cap: 22 runs on 13 keys ended at 29,195 to 33,262 frames (build/attempts/wt/v058-bosses2/blue/suite/); 90,000 is 2.7x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 90000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control on the queen's floor", 1),
  H.call(function() H.assertEq(H.mapId() & 0x1FF, MAP_AQUEEN, "the party stands on the queen's floor") end),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.lazy(function()
    local o = dragonObj()
    H.assertEq(o ~= nil, true, "the Blue Dragon wanders the queen's floor")
    return H.touchWanderer(o, 12000, "the Blue Dragon")
  end),
  H.waitUntil(function() return H.battleActive() and slotOf() ~= nil end, 3000, "the Blue Dragon's battle up", 2),
  H.call(function()
    H.setPad({})
    H.log(string.format("[blue] battle key $%02X", H.readByte(0xBE)))
    H.assertEq(seatOf(CELES) ~= nil and H.knowsSpell(CELES, HASTE_SPELL), true, "CELES is seated and knows Haste")
    H.assertEq(unhaster() ~= nil, true, "a member can take a Haste off again (Dispel or Slow)")
    for i = 0, 3 do
      H.assertEq(has(2 * i, HASTE), false, string.format("seat %d is not Hasted at the open (no RunningShoes)", i))
    end
    watchAll()
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  -- ---- none: nobody Hasted, nothing to steal ----
  H.call(function() gen = gen + 1; T.t0 = #turns end),
  H.lazy(function()
    return H.kitBattle({}, { idle = "defend", care = true, maxFrames = 20600,
      giveUp = function() return #turns - T.t0 >= 8 end })
  end),
  H.call(function()
    H.assertEq(#turns - T.t0 >= 8, true, "blue none: eight of its turns were watched")
    H.assertEq(#inGen(lines), 0, "blue none: with nobody Hasted it never speaks the line")
    H.assertEq(#inGen(slows), 0, "blue none: nor Slows itself")
    H.assertEq(#inGen(rips), 0, "blue none: nor casts Rippler")
    H.log("[blue] PASS none")
  end),

  -- ---- trade: the theft as the game deals it ----
  H.fuseRestore(S, "blue trade"),
  H.call(function() gen = gen + 1; T = {} end),
  tradeFuse(), tradeFuse(), tradeFuse(), tradeFuse(), tradeFuse(), tradeFuse(), tradeFuse(), tradeFuse(),
  H.call(function()
    H.assertEq(T.landed, true, string.format("blue trade: a Rippler landed in one of %d fuses", T.n))
  end),
  -- after the trade, two more of its turns with the party Defending: its switch 2 is clear and it wears the Haste, so it
  -- neither speaks nor casts Rippler.  (A Rippler that left switch 2 standing comes again on its next turn, unannounced;
  -- a case that ended at the trade never saw that turn: v0.61's histories, the trade landing in fuse 1)
  H.lazy(function()
    return H.kitBattle({}, { idle = "defend", care = false, maxFrames = 12600,
      giveUp = function() return #turns - T.after >= 2 end })
  end),
  H.call(function()
    H.assertEq(#turns - T.after >= 2, true, "blue trade: two of its turns were watched after the trade")
    for _, x in ipairs(inGen(rips, T.from)) do
      H.assertEq(x.told, true, "blue trade: no Rippler without its line (each has its line since the one before)")
    end
    H.assertEq(#inGen(rips, T.from), 1, "blue trade: one Rippler in the fuse that traded, none after")
    H.assertEq(#inGen(lines, T.from), 1, "blue trade: no line after the trade (it wears the Haste it took)")
    H.log(string.format("[blue] PASS trade (fuse %d)", T.n))
  end),

  H.fuseRestore(S, "blue"),
  H.fuseCases({
    tag = "blue", species = BLUE, write = WRITE,
    line = LINE, move = { cmd = LORE, atk = RIPPLER }, turns = 1, glows = 1,
    lineText = "Blue Dragon eyes your Haste!{wait}",
    arm = hasteArm, aim = true, plainBreaker = true, bossHp = 20000, lineShot = 60,
    onOpen = function() gen = gen + 1 end,
    -- (the outside case's break comes before anybody is Hasted, so no draw can bring the line first)
    outsideArm = function(pred, max, W)
      if #W.breaks > 0 then return hasteArm(pred, max) end
      local t0 = H.frame
      return H.kitBattle({}, { idle = "defend", care = false, maxFrames = max + 600,
        giveUp = function() return pred() or H.frame - t0 >= max end })
    end,
    partway = function(W)
      local c = W.cells()
      -- (its opening CleanSweep done, monster switch 0, and no fuse lit)
      return c ~= nil and not W.litBit() and c.mvar & 0x05 == 0x01
    end,
    earned = function(C, W)
      local pre, post = C.brk.pre, C.brk.post
      H.assertEq(pre.mvar & 0x06, 0x06, "blue: monster switches 1 and 2 stood at the break (what lit the fuse)")
      H.assertEq(post.mvar & 0x04, 0x00, "blue: the cancel cleared switch 2 (the fuse's)")
      H.assertEq(post.mvar & 0x02, 0x02, "blue: the cancel left switch 1 (its rotation first)")
      local back = {}
      for _, t in ipairs(turns) do if t.gen == gen and t.f > C.rec.f and t.f <= C.lines[2].f then back[#back + 1] = t end end
      H.log(string.format("[blue] %d of its turns back to the second line, the line's own the last", #back))
      H.assertEq(#back >= 3, true, "blue: its rotation's two turns came before the second line")
      H.assertEq(#inGen(rips, C.brk.f), 0, "blue: nothing was traded between the break and the second line")
    end,
  }),

  -- ---- unhasted: the Haste gone before Rippler ----
  H.fuseRestore(S, "blue unhasted"),
  H.call(function()
    gen = gen + 1
    AW = H.fuseWatch(BLUE, WRITE)
    AW.reset(); AW.on = true; AW.pin = { boss = 20000, party = "max" }
    H.log("[blue] case unhasted, from the battle's open; DECLARED: its HP held at 20,000 and each member's at its maximum")
  end),
  hasteArm(function() return #inGen(lines) > 0 end, 30000),
  H.lazy(function()
    H.assertEq(#inGen(lines) > 0, true, "blue unhasted: the line came")
    local m, who, spell = nil, unhaster()
    for i = 0, 3 do if has(2 * i, HASTE) then m = i end end
    H.assertEq(m ~= nil and who ~= nil, true, "blue unhasted: a member is Hasted, and one can take it off (Dispel or Slow)")
    H.log(string.format("[blue] f%d char %d casts $%02X on seat %d", H.frame, who, spell, m))
    local t0 = H.frame
    return H.kitBattle({ { who = who, cmd = MAGIC, boost = 0, spell = spell, allySeat = m } }, { idle = "defend", care = false,
      maxFrames = 12600, giveUp = function() return #inGen(rips) > 0 or H.frame - t0 >= 12000 end })
  end),
  H.call(function()
    AW.on = false; AW.pin = nil
    local l, r = inGen(lines)[1], inGen(rips)[1]
    H.assertEq(r ~= nil, true, "blue unhasted: the announced Rippler came")
    H.assertEq(r.hasted, 0, "blue unhasted: nobody was Hasted as it was cast (the case's precondition)")
    H.assertEq(r.turn - l.turn, 1, "blue unhasted: on its next turn")
    H.assertEq(r.seats ~= 0 and r.seats & (r.seats - 1) == 0 and r.seats & r.stand == r.seats, true,
      string.format("blue unhasted: at one standing member (seats $%02X of $%02X)", r.seats, r.stand))
    H.log("[blue] PASS unhasted")
  end),
  H.call(function()
    H.log(string.format("[blue] Rippler dispatched %d time(s) over the suite, %d unannounced", #rips, unannounced))
    H.assertEq(#rips >= 4 and unannounced, 0, "Rippler comes only announced (each has its line since the one before; four or "
      .. "more seen)")
  end),
  H.logStep("[blue] PASS: the line and its Slow, Rippler on its next turn, the trade, the cancel and a rotation first"),
})
