-- @suite savestate=chadarnook_entry slow
-- battle_chadarnook.lua -- the demon Chadarnook under the boss contract (docs/design/bosses-wor.md block 11,
-- wt/v052-tg-wor1): his clock's swap to the goddess is his telegraph, and a break holds him on the canvas.
--
-- The demon's script (ai_script.asm AIScript::_328): his turn with his clock run (40 counts) says "The paint runs!"
-- (battle dialogue $A3) and glows, a turn of its own, and on his next turn the swap: the goddess shown, the demon
-- gone (command $24, the entry/exit, dispatched by him).  While it is lit his counter's swap (the fifth hit of his
-- tally) waits on monster switch 0, which the announce sets: the swap that comes is the announced one.  Under the
-- contract (Ot6FuseTbl's row $0148, OT6_FUSE_TIMER | OT6_FUSE_VAR2) a break while it is lit cancels it: switch 0
-- goes, his clock restarts and his tally of hits (battle variable 2 now, vanilla 0) is cleared.  The goddess has no
-- gauge and no row: hitting her is the fight's mistake (Phantasm), so every Fight here is aimed at the demon.
--
-- Boots chadarnook_entry (gen_wor_relm: Chadarnook's battle, event battle 86, as it comes up: the goddess on the
-- canvas; she swaps the demon in on her second turn).  From a snapshot at the battle's open:
--   landed    (M.fuseLanded, lib/ot6.lua) nothing staged and nothing held: the party Defends; the goddess brings the
--             demon in, his clock runs, the line comes and the swap on his next turn: the demon leaves the field.
--   then the three cases from the same snapshot (M.fuseCases, where the cases and the DECLARED staging are written
--   out: the gauge, the row's classes for the breaking Fight, HP held -- his at 12,000, under the 15,360 line of his
--   Flash Rain rotation, the band the landed case's demon (at full HP) does not meet, and the party's at 9,999):
--   unbroken  two aimed Fights on the demon, then the party Defends; the line shows once his clock has run; the
--             lit-fuse mark stands; the swap is dispatched on his next turn, a glow between; the mark goes; the line
--             reads "The paint runs!" where the relocated dialogue table points.
--   broken    two aimed Fights (his tally at 2), the line, then an aimed Fight confirmed once the mark is up breaks
--             him: the cancel fires, the mark goes, switch 0 and his clock read 0 and his tally 0 (or the breaking
--             blow's own 1), no swap on his first turns back, and the line returns only once his clock has run 40
--             counts again; the swap follows.
--   outside   a break with no fuse lit and his clock short of 40: nothing is cancelled and the cells stand, and the
--             fuse then lights and fires.
--   counted   (DECLARED: his clock held at 0, his gauge at 63) aimed Fights alone: each hit's counter adds one to his
--             tally (`add_battle_var 2, 1`), and the fifth sends him off, no line said: `if_battle_var_greater 2, 4` is
--             "at least", but it is read as the counter's script is, before that counter's own add has run.
--   held      (below) the counter's swap held while lit: his tally staged to 4 at the line (DECLARED: the next hit is the
--             fifth), his gauge held at 63 and his next turn held until that hit is counted (DECLARED, M.turnHold), and
--             an aimed Fight in the fuse: the hit is counted, he stays on the canvas, and the swap comes on his next
--             turn, the announced one.
--   across    (DECLARED: his turns held while his clock runs to 70, his tally staged to 4) an aimed Fight sends him
--             off by his counter with his clock run: the swap restarts it, and back on the canvas the "!" shows only
--             once "The paint runs!" has been said (v0.63's World of Ruin audit: a turn of his read behind the
--             goddess announced there, and he came back lit with the line 500 frames later).
-- Mutants (tools/build/mutant_rom.py; build/attempts/wt/v052-tg-wor1/mutants*/): fuse_never (Ot6FuseCancel+3=80) is red
-- at "the break during the fuse cancels it"; chad_no_var2 (his row's flags without OT6_FUSE_VAR2) at "his tally is
-- cleared by the cancel"; chad_no_timer (his row's flags without OT6_FUSE_TIMER) at "his clock restarts at the
-- cancel"; chad_no_hold (the counter's hold reads switch 7) at "held: he stays on the canvas"; chadclock (the
-- counter's swap without its clock's restart, @counterclock=f80300) at "RULE across".  A mechanism test, not
-- play (the landed case writes nothing).
local H = dofile("tools/tests/lib/ot6.lua")
-- the suite's declared writers (M.fuseCases stages the gauge, the row and held HP through them; the held case stages
-- the tally and holds the gauge through the same pair; nothing else)
local WRITE = { byte = function(a, v) H.writeByte(a, v) end, word = function(a, v) H.writeWord(a, v) end }
local STATE = "build/states/chadarnook_entry.mss.lua"

local GODDESS, DEMON, LINE = 0x11E, 0x148, 0xA3
local function present(sp)
  for s = 0, 5 do
    if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x57C0 + s * 2) == sp then return s end
  end
  return nil
end

-- the party's play while the fuse arms: two aimed Fights on the demon (his tally to 2: the fifth hit swaps him), then
-- Defends; the others Defend throughout
local function armTwo(pred, max, W)
  local t0 = nil
  return H.lazy(function()
    t0 = H.frame
    local plan = {}
    for i = 0, 3 do
      local id = H.readByte(0x3ED8 + 2 * i)
      if id ~= 0xFF and #plan < 2 then plan[#plan + 1] = { who = id, cmd = 0x00, boost = 0, slot = W.slot() } end
    end
    return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = max + 600,
      giveUp = function() return pred() or H.frame - t0 >= max end })
  end)
end

-- the two cases about his tally, each from the battle's open.  adds(i): his counters that added to it since command i
local function tallyCases(S)
  local W = H.fuseWatch(DEMON, WRITE)
  local T = H.turnHold(WRITE)
  local C = {}
  local function say(s) H.log(string.format("[chadarnook] f%d %s: %s", H.frame, C.name, s)) end
  local function lineFrom(i) return W.find(0x21, LINE, i) end
  local function swapFrom(i) return W.find(0x24, nil, i) end
  local function adds(i, upTo)
    local n = 0
    for k = i, upTo or #W.cmds do if W.cmds[k].cmd == 0x2E and W.cmds[k].arg == 0x02 and W.cmds[k].retal then n = n + 1 end end
    return n
  end
  -- (DECLARED: his gauge held at 63, so no hit of a case breaks him, and in the counted case his clock at 0)
  emu.addEventCallback(function()
    if not W.on then return end
    local e = W.ent()
    if e == nil then return end
    if H.readByte(0x3E88 + e) == 0 and H.readByte(0x3E38 + e) ~= 63 then WRITE.byte(0x3E38 + e, 63) end
    if C.clock and H.readWord(0x3DC0 + e) ~= 0 then WRITE.word(0x3DC0 + e, 0) end
    -- (the across case: the mark, its lit bit or its cell in VRAM, against his line since he came back)
    if C.watch and (W.litBit() or W.vramMark() == W.FUSE_WORD) then
      if C.markF == nil then
        C.markF = H.frame
        H.screenshot("chadarnook_across_mark")
      end
    end
  end, emu.eventType.endFrame)
  local function open(name, clock)
    return H.seqStep({
      H.fuseRestore(S, "chadarnook " .. name),
      H.call(function()
        C = { name = name, clock = clock }
        T.ent = nil
        W.reset(); W.on = true; W.pin = { party = true }
      end),
    })
  end
  local function fights(n, pred, max)
    return H.lazy(function()
      local plan, t0 = {}, H.frame
      while #plan < n do
        for i = 0, 3 do
          local id = H.readByte(0x3ED8 + 2 * i)
          if id ~= 0xFF and H.readWord(0x3BF4 + 2 * i) > 0 and #plan < n then
            plan[#plan + 1] = { who = id, cmd = 0x00, boost = 0, slotFn = function() return W.slot() end }
          end
        end
      end
      return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = max + 600,
        giveUp = function() return pred() or H.frame - t0 >= max end })
    end)
  end
  local function defend(pred, max) return fights(0, pred, max) end
  return H.seqStep({
    open("counted", true),
    defend(function() return W.ent() ~= nil end, 20000),
    H.call(function()
      H.assertEq(W.ent() ~= nil, true, "counted: the goddess brought the demon in")
      C.from = #W.cmds + 1
      H.assertEq(H.readByte(0x3EB2), 0, "counted: his tally reads 0 as he comes")
    end),
    fights(30, function() return swapFrom(C.from) ~= nil end, 30000),
    H.call(function()
      local sw = swapFrom(C.from)
      H.assertEq(sw ~= nil, true, "counted: his hits sent him off")
      local n = adds(C.from, sw) - 1        -- (the last is the swap's own clear, `set_battle_var 2, 0`)
      say(string.format("the swap at f%d, %s, after %d counted hit(s)", W.cmds[sw].f, W.cmds[sw].retal and "a counter's"
        or "his turn's", n))
      H.assertEq(lineFrom(C.from), nil, "counted: no line was said")
      H.assertEq(W.cmds[sw].retal, true, "counted: the swap is his counter's")
      H.assertEq(n, 5, "RULE tally: the fifth counted hit sends the demon off")
      say("PASS")
    end),
    open("held", false),
    defend(function() return lineFrom(1) ~= nil end, 39000),
    H.call(function()
      local li, lc = lineFrom(1)
      H.assertEq(li ~= nil, true, "held: the demon announced (his clock ran)")
      C.li, C.lc = li, lc
      T.ent = W.ent()
      WRITE.byte(0x3EB2, 4)    -- (DECLARED: his tally staged to 4, so the next hit is the fifth)
      say(string.format("the line on his turn %d (f%d); his tally staged to 4; one aimed Fight follows", lc.turn, lc.f))
    end),
    fights(4, function() return adds(C.li) >= 1 or swapFrom(C.li) ~= nil or W.ent() == nil end, 12000),
    H.call(function()
      H.assertEq(adds(C.li) >= 1, true, "held: a hit was counted in the fuse (his tally now " .. H.readByte(0x3EB2) .. ")")
      T.ent = nil
    end),
    defend(function() return swapFrom(C.li) ~= nil end, 5400),
    H.call(function()
      local sw = swapFrom(C.li)
      H.assertEq(sw ~= nil, true, "held: the announced swap came")
      local l, c = C.lc, W.cmds[sw]
      say(string.format("line f%d (turn %d), the swap f%d (turn %d, %s); his tally then %d", l.f, l.turn, c.f, c.turn,
        c.retal and "a counter's" or "his turn's", H.readByte(0x3EB2)))
      H.assertEq(c.retal, false, "held: the swap that came is his turn's (the announced one), not his counter's: the "
        .. "fifth hit in the fuse did not send him off")
      H.assertEq(c.turn - l.turn, 1, "held: he stays on the canvas, and the swap comes on his next turn after the line")
      W.on = false
      say("PASS")
    end),
    -- across: his clock left running through a counter's swap.  His clock runs to 70 (short of the 80 his line
    -- waits for) with his turns held (DECLARED, M.turnHold: no turn of his reads the script meanwhile), his tally is
    -- staged to 4 (DECLARED) and an aimed Fight sends him off by his counter; the hold ends at the swap, so a turn
    -- of his comes due behind the goddess.  v0.63 kept his clock across that swap: that turn read the script
    -- with the clock run, the announce's `wait` lit the mark, and he came back with the "!" up and "The paint
    -- runs!" some 500 frames later (the World of Ruin audit, wor_relm f10155).  So the counter's swap restarts his
    -- clock, and back on the canvas the mark shows only once his line has been said.
    open("across", false),
    defend(function() return W.ent() ~= nil end, 20000),
    H.call(function()
      H.assertEq(W.ent() ~= nil, true, "across: the goddess brought the demon in")
      T.ent = W.ent()
      C.from = #W.cmds + 1
    end),
    defend(function() return H.readWord(0x3DC0 + T.ent) >= 70 end, 6000),
    H.call(function()
      H.assertEq(H.readWord(0x3DC0 + T.ent) >= 70, true, "across: his clock ran to 70 while his turns were held")
      H.assertEq(lineFrom(C.from), nil, "across: no line yet (his clock short of 80)")
      WRITE.byte(0x3EB2, 4)    -- (DECLARED: his tally staged to 4, so the next hit is the fifth)
      C.ent = T.ent
      say(string.format("his clock at %d; his tally staged to 4; aimed Fights follow", H.readWord(0x3DC0 + C.ent)))
    end),
    fights(4, function()
      local sw = swapFrom(C.from)
      if sw and C.swapClock == nil then
        C.swapClock = H.readWord(0x3DC0 + C.ent)
        C.sw = sw
        T.ent = nil
      end
      return sw ~= nil
    end, 6000),
    H.call(function()
      H.assertEq(C.sw ~= nil, true, "across: his hits sent him off")
      H.assertEq(W.cmds[C.sw].retal, true, "across: the swap is his counter's")
      H.assertEq(lineFrom(C.from), nil, "across: no line before the counter's swap")
      say(string.format("the counter's swap at f%d, his clock %d there", W.cmds[C.sw].f, C.swapClock))
    end),
    defend(function() return W.ent() == nil end, 3000),
    defend(function() return W.ent() ~= nil end, 20000),
    H.call(function()
      H.assertEq(W.ent() ~= nil, true, "across: the goddess brought him back")
      C.back, C.backF = #W.cmds + 1, H.frame
      C.watch = true
      say("back on the canvas; the mark is watched against his line")
    end),
    -- (until his line has been up a second, he has gone, or the mark has stood 1,200 frames)
    defend(function()
      local li = lineFrom(C.back)
      return (li ~= nil and H.frame >= W.cmds[li].f + 60) or W.ent() == nil
        or (C.markF ~= nil and H.frame >= C.markF + 1200)
    end, 9000),
    H.call(function()
      C.watch = false
      H.screenshot("chadarnook_across_line")
      local li = lineFrom(C.back)
      local lf = li and W.cmds[li].f
      say(string.format("back at f%d; the mark first at %s; his line at %s; his clock at the counter's swap %d",
        C.backF, tostring(C.markF), lf and ("f" .. lf) or "none", C.swapClock))
      H.assertEq(C.swapClock < 16, true, string.format("RULE across: his counter's swap restarts his clock (%d at "
        .. "the swap)", C.swapClock))
      -- (his turn's commands run in order: the switch, then the line; the mark's poll can read the `wait` a frame
      -- before the line's dispatch, so the mark may lead it by a few frames, never by a turn's worth)
      H.assertEq(C.markF == nil or (lf ~= nil and lf - C.markF <= 30), true, string.format("RULE across: back on "
        .. "the canvas the \"!\" shows only with his line (the mark at f%s, the line at %s)", tostring(C.markF),
        lf and ("f" .. lf) or "none"))
      H.assertEq(li ~= nil, true, "across: his line came on the canvas, once his clock had run again")
      W.on = false
      say("PASS")
    end),
  })
end

-- his tally (battle variable 2) at each break of the demon (Ot6HitBroke, before the cancel's clears) and two frames
-- after it
local tallyAt = {}
local function tallyWatch()
  emu.addMemoryCallback(function()
    local s = present(DEMON)
    if s and (emu.getState()["cpu.y"] & 0xFF) == 8 + 2 * s then
      tallyAt[#tallyAt + 1] = { f = H.frame, pre = H.readByte(0x3EB2) }
    end
  end, emu.callbackType.exec, H.sym("Ot6HitBroke"), H.sym("Ot6HitBroke"))
  emu.addEventCallback(function()
    local t = tallyAt[#tallyAt]
    if t and t.post == nil and H.frame >= t.f + 2 then t.post = H.readByte(0x3EB2) end
  end, emu.eventType.endFrame)
end

local S = {}
-- The cap: the goddess's two turns and the demon's clock are about 3,000 frames a case, the across case twice that;
-- six cases; 150,000 is about 2x.
H.run({ maxFrames = 150000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.battleActive() end, 3000, "Chadarnook's battle is up", 2),
  H.call(function()
    H.assertEq(present(GODDESS) ~= nil, true, "the goddess stands at the open (chadarnook_entry)")
    H.assertEq(present(DEMON), nil, "the demon is not on the field at the open (the goddess swaps him in)")
    tallyWatch()
  end),
  H.fuseSnap(S),
  H.fuseLanded({
    tag = "chadarnook", species = DEMON, line = LINE, move = { cmd = 0x24 }, turns = 1,
    -- (the swap's animation: the demon is off the field some frames after its dispatch; the first run still read him
    -- present 420 frames on, build/attempts/wt/v052-tg-wor1/dev/dev_battle_chadarnook-1.log)
    settle = 2400, settled = function(W) return present(DEMON) == nil end,
    landed = function(W, l, m)
      H.log(string.format("[chadarnook] landed: the swap dispatched at f%d; the demon %s, the goddess %s", m.f,
        present(DEMON) and "still on the field" or "gone", present(GODDESS) and "on the field" or "gone"))
      H.assertEq(present(DEMON) == nil and present(GODDESS) ~= nil, true, "chadarnook landed: the swap landed (the "
        .. "demon gone, the goddess shown)")
    end,
  }),
  H.fuseRestore(S, "chadarnook"),
  H.fuseCases({
    tag = "chadarnook", species = DEMON, write = WRITE,
    line = LINE, move = { cmd = 0x24 }, turns = 1, glows = 1,
    lineText = "The paint runs!{wait}",
    arm = armTwo, aim = true, plainBreaker = true,
    -- (the outside case's own arming: the party Defends while his clock runs.  His tally counts the blows of a break's
    -- window too -- his counter's swap is a story block -- so the breaking Fight, the window's two and armTwo's two
    -- made five on wt/v052-tg-wor2's review-round replay and swapped him out before his line: "the boss still stands
    -- and the battle is up (outside): got false", build/attempts/wt/v052-tg-wor2/r2/suites/battle_chadarnook-replay-red.log.
    -- The clock alone arms him; the tally is asserted only in the broken case)
    outsideArm = function(pred, max, W)
      local t0 = nil
      return H.lazy(function()
        t0 = H.frame
        return H.kitBattle({}, { idle = "defend", care = false, maxFrames = max + 600,
          giveUp = function() return pred() or H.frame - t0 >= max end })
      end)
    end,
    bossHp = 12000,
    -- the demon on the field, no fuse lit, his clock short of 40 counts
    partway = function(W)
      local c = W.cells()
      return c ~= nil and not W.litBit() and c.timer < 60
    end,
    earned = function(C, W)
      local pre, post = C.brk.pre, C.brk.post
      local var2 = H.readByte(0x3EB2)
      for _, t in ipairs(tallyAt) do if t.f == C.brk.f then C.tally = t end end
      H.log(string.format("[chadarnook] at the break: switches $%02X, clock %d; after: switches $%02X, clock %d; his "
        .. "tally %d now", pre.mvar, pre.timer, post.mvar, post.timer, var2))
      H.assertEq(pre.mvar & 0x01, 0x01, "chadarnook: monster switch 0 (the counter's hold) stood at the break")
      H.assertEq(post.mvar & 0x01, 0, "chadarnook: monster switch 0 is clear after the cancel")
      H.assertEq(post.timer < 16, true, string.format("chadarnook: his clock restarts at the cancel (%d after it)",
        post.timer))
      H.assertEq(C.tally ~= nil and C.tally.pre >= 2, true, string.format("chadarnook: his tally stood at 2 or more at "
        .. "the break (%s)", tostring(C.tally and C.tally.pre)))
      H.assertEq(C.tally.post <= 1, true, string.format("chadarnook: his tally is cleared by the cancel (%d two frames "
        .. "after it: the breaking blow's own count may stand)", C.tally.post))
      local l2 = C.lines[2]
      H.log(string.format("[chadarnook] the second line with his clock at %d", l2.cells.timer))
      H.assertEq(l2.cells.timer >= 80, true, "chadarnook: the line returns only once his clock has run 40 counts again")
    end,
  }),
  tallyCases(S),
  H.logStep("[chadarnook] PASS: the clock's announce, the swap, the cancel that holds him, and the hold of his "
    .. "counter's swap"),
})
