-- @suite savestate=wor_opera_switch slow
-- battle_dirtdrgn.lua -- the Dirt Dragon under the boss contract (docs/design/bosses-wor.md block 18, wt/v058-bosses):
-- the fall is followed by the quake, a break stops the quake, and so does going back up in the air.
--
-- Its script (ai_script.asm AIScript::_332): each time its clock reaches 20 counts (40 raw) its turn says "Dirt Dragon got
-- mad!" (battle dialogue $74), glows and casts 50 Gs ($C3) on the party, and its next turn restarts the clock and casts
-- Quake ($15, Magic).  Quake comes only so.  Under the contract (Ot6FuseTbl's row $014C, OT6_FUSE_TIMER and
-- OT6_FUSE_SETB0) a break while it is lit cancels it and sets battle switch 0; the clock runs through the break, so its
-- first turn back restarts it (the script's first block) and clears the switch: the next line needs a whole fresh clock.
--
-- Boots wor_opera_switch (gen_wor_opera: the party at the catwalk's switch, in Cherub Downs, whose Float 50 Gs does not
-- take).  CELES and RELM take theirs off for a relic from the bag, through the menu, so two members stand on the ground
-- and two (GOGO, STRAGO) float; then the switch, the drop and the battle.  From a snapshot at its open:
--   landed    nothing written: the party Defends; the line, 50 Gs on its own turn, Quake on its next; every member who
--             stood on the ground loses HP and nobody who floated does (floaters may gain: the Gaia Gear drinks earth).
--   then M.fuseCases' three (the staging is DECLARED there: the gauge, the row's classes for the breaking Fight, HP held):
--   unbroken  the line, the mark, Quake on its next turn, the mark gone.
--   broken    a Fight in the fuse breaks it: the cancel, battle switch 0 set and the clock at 0, no Quake on its first
--             turns back; its first turn back restarts the clock and clears the switch, and the second line comes a whole
--             clock later.
--   outside   a break with no fuse lit cancels nothing.
--   aloft     (DECLARED: HP held until Quake) after 50 Gs lands, STRAGO casts Float on CELES, who stands on the ground:
--             Quake then takes nothing from her and still takes HP from RELM.
--   and over the whole suite: no Quake without its line.
-- Mutants (tools/build/mutant_rom.py; build/attempts/wt/v058-bosses/dirt/mutants/).  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local WRITE = { byte = function(a, v) H.writeByte(a, v) end, word = function(a, v) H.writeWord(a, v) end }
local STATE = "build/states/wor_opera_switch.mss.lua"

local DIRT, QUAKE, FIFTY_GS, LINE = 0x14C, 0x15, 0xC3, 0x74
local CELES, STRAGO, RELM = 6, 7, 8
local FLOAT_SPELL, CHERUB_DOWN = 0x22, 0xBC
local MAGIC = 0x02

local function slotOf()
  for s = 0, 5 do
    if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x57C0 + s * 2) == DIRT then return s end
  end
  return nil
end
local function ent() local s = slotOf(); return s and 8 + 2 * s end
-- Float is status 4's bit 7 ($3EF9; the relic's included)
local function floats(i) return H.readByte(0x3EF9 + 2 * i) & 0x80 ~= 0 end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
-- a member Quake can hurt on the ground: earth ($40) neither drunk nor nulled
local function groundable(i) return (H.readByte(0x3BCC + 2 * i) | H.readByte(0x3BCD + 2 * i)) & 0x40 == 0 end

local lines, quakes, gs, unannounced, gen = {}, {}, {}, 0, 0
local turns = {}
local AW = nil                  -- the aloft case's watch (its HP hold ends as Quake is dispatched)
local function watchAll()
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x < 8 and H.readByte(0xB5) == MAGIC then
      H.log(string.format("[dirt] f%d seat %d casts $%02X, targets $%02X/$%02X", H.frame, x // 2, H.readByte(0xB6),
        H.readByte(0xB8), H.readByte(0xB9)))
    end
    if x < 8 or x > 18 or H.readWord(0x57C0 + (x - 8)) ~= DIRT then return end
    local cmd, arg = H.readByte(0xB5), H.readByte(0xB6)
    if cmd == 0x21 and arg == LINE then lines[#lines + 1] = { f = H.frame, gen = gen, used = false } end
    if cmd == 0x0C and arg == FIFTY_GS then gs[#gs + 1] = { f = H.frame, gen = gen } end
    if cmd == MAGIC and arg == QUAKE then
      local q = { f = H.frame, gen = gen, hp = {}, up = {} }
      for i = 0, 3 do q.hp[i], q.up[i] = H.readWord(0x3BF4 + 2 * i), floats(i) end
      local l = lines[#lines]
      q.told = l ~= nil and l.gen == gen and not l.used
      if l then l.used = true end
      if AW and AW.on then AW.pin = nil end
      if not q.told then unannounced = unannounced + 1 end
      quakes[#quakes + 1] = q
      H.log(string.format("[dirt] f%d Quake dispatched: %s", H.frame, q.told and "its line came since the Quake before"
        or "UNANNOUNCED (no line since the Quake before)"))
    end
  end, emu.callbackType.exec, H.sym("_dispatcher"), H.sym("_dispatcher"))
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFF
    if x ~= ent() then return end
    turns[#turns + 1] = { f = H.frame, timer = H.readWord(0x3DC0 + x), bsw = H.readByte(0x3EB0), gen = gen }
  end, emu.callbackType.exec, H.sym("ExecMonsterAction"), H.sym("ExecMonsterAction"))
end
-- what the last Quake did, against who floated as it was cast: the Quake, and { seat = HP lost }
local function effect(what)
  local q, t, lost = quakes[#quakes], {}, {}
  for i = 0, 3 do
    if H.readByte(0x3ED8 + 2 * i) ~= 0xFF then
      lost[i] = q.hp[i] - H.readWord(0x3BF4 + 2 * i)
      t[#t + 1] = string.format("char $%02X %s: %d -> %d", H.readByte(0x3ED8 + 2 * i), q.up[i] and "in the air" or
        "on the ground", q.hp[i], H.readWord(0x3BF4 + 2 * i))
    end
  end
  H.log(string.format("[dirt] %s: Quake on the party: %s", what, table.concat(t, "; ")))
  return q, lost
end

local S = {}
-- The cap: 15 keys ended at 21,505 to 24,123 frames (build/attempts/wt/v058-bosses/dirt/suite/); 60,000 is 2.5x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control at the catwalk's switch", 1),
  H.lazy(function()
    -- two relics from the bag, one for each of the two who come down (any that is no Cherub Down: equipKit asserts the
    -- member wears it, and the battle's open asserts the member on the ground)
    local pick = {}
    for _, id in ipairs({ 0xC9, 0xCA, 0xD2, 0xB4, 0xB5, 0xC0, 0xC1, 0xB1, 0xB2 }) do
      for _ = 1, H.invCountOf(id) do pick[#pick + 1] = id end
    end
    H.assertEq(#pick >= 2, true, "two relics in the bag for CELES and RELM to wear in place of their Cherub Downs")
    H.log(string.format("[dirt] CELES takes $%02X and RELM $%02X for their Cherub Downs", pick[1], pick[2]))
    local st = {}
    for k, ch in ipairs({ CELES, RELM }) do
      for slot = 4, 5 do
        if H.readByte(0x1600 + 37 * ch + 0x1F + slot) == CHERUB_DOWN then
          st[#st + 1] = H.equipKit(ch, { { slot, pick[k] } }, { tag = "char " .. ch .. ": down from the air" })
        end
      end
    end
    H.assertEq(#st, 2, "CELES and RELM each wore a Cherub Down at the switch (gen_wor_opera's dragonKit)")
    return H.seqStep(st)
  end),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.faceAndHoldA("up", function() return (H.mapId() & 0x1FF) ~= 232 or H.battleLoadStarted() end, 900,
    "the catwalk's switch: face up, A"),
  H.release(),
  H.driveUntil(function() return H.battleActive() and slotOf() ~= nil end, 6000, {
    H.call(function() H.setPad((H.dialogWaiting() and H.frame % 8 < 4) and { "a" } or {}) end),
  }, "the drop, and the Dirt Dragon's battle up"),
  H.call(function()
    H.setPad({})
    H.log(string.format("[dirt] battle key $%02X", H.readByte(0xBE)))
    local at = H.aiAttacks(DIRT, QUAKE)
    H.assertEq(#at, 1, "the Dirt Dragon's turn script names Quake once: the fuse's move (not its rotation's)")
    watchAll()
  end),
  H.fuseSnap(S),
  H.call(function() gen = gen + 1 end),
  H.fuseLanded({
    tag = "dirt", species = DIRT, line = LINE, move = { cmd = MAGIC, atk = QUAKE }, turns = 1,
    landed = function(_, l, m)
      local g = nil
      for _, x in ipairs(gs) do if x.gen == gen and x.f > l.f and x.f < m.f then g = g or x end end
      H.assertEq(g ~= nil, true, "dirt landed: 50 Gs came between the line and Quake")
      local q, lost = effect("landed")
      local down, up = 0, 0
      for i, n in pairs(lost) do
        if q.up[i] then
          up = up + 1
          H.assertEq(n <= 0, true, string.format("dirt landed: seat %d, in the air (a Cherub Down keeps its Float through "
            .. "50 Gs), lost nothing to Quake", i))
        elseif groundable(i) and q.hp[i] > 0 then
          down = down + 1
          H.assertEq(n > 0, true, string.format("dirt landed: seat %d, on the ground, lost HP to Quake", i))
        end
      end
      H.assertEq(down >= 1 and up >= 1, true, "dirt landed: a member on the ground and one in the air were both there")
    end,
  }),
  H.fuseRestore(S, "dirt"),
  H.fuseCases({
    tag = "dirt", species = DIRT, write = WRITE,
    line = LINE, move = { cmd = MAGIC, atk = QUAKE }, turns = 1, glows = 1,
    lineText = "Dirt Dragon got mad!{wait}",
    arm = "idle", aim = true, plainBreaker = true, bossHp = 20000, lineShot = 60,
    onOpen = function() gen = gen + 1 end,
    -- no fuse lit, early in a clock (under 20 raw counts of its 40)
    partway = function(W)
      local c = W.cells()
      return c ~= nil and not W.litBit() and c.timer < 20
    end,
    earned = function(C)
      local pre, post = C.brk.pre, C.brk.post
      H.assertEq(pre.timer >= 40, true, "dirt: its clock stood at 20 counts or more at the break (what lit the fuse)")
      H.assertEq(post.timer < 2, true, string.format("dirt: the cancel cleared its clock (it reads %d)", post.timer))
      H.assertEq(post.bsw & 0x01, 0x01, "dirt: battle switch 0 is set after the cancel (its first turn back restarts the "
        .. "clock)")
      H.assertEq(post.blk, 0xFF, "dirt: the script waits nowhere after the cancel ($3240 = $FF)")
      local back = {}
      for _, t in ipairs(turns) do if t.gen == gen and t.f > C.rec.f then back[#back + 1] = t end end
      H.assertEq(#back >= 2, true, "dirt: two of its turns back were read by the second line")
      H.log(string.format("[dirt] its first turn back at f%d: timer %d, battle switches $%02X; its second at f%d: timer %d, "
        .. "battle switches $%02X; the second line at f%d", back[1].f, back[1].timer, back[1].bsw, back[2].f,
        back[2].timer, back[2].bsw, C.lines[2].f))
      H.assertEq(back[1].bsw & 0x01, 0x01, "dirt: battle switch 0 still stood as its first turn back was read")
      H.assertEq(back[2].bsw & 0x01, 0, "dirt: battle switch 0 is clear by its second turn back (the restart's clear)")
      H.assertEq(back[2].timer < back[1].timer, true, string.format("dirt: its first turn back restarted its clock (the "
        .. "timer read %d there and %d at its second)", back[1].timer, back[2].timer))
      -- (the turn that says the second line is the last read at or before it)
      local say = nil
      for _, t in ipairs(back) do if t.f <= C.lines[2].f then say = t end end
      H.assertEq(say ~= nil and say ~= back[1] and say.timer >= 40, true, string.format("dirt: the second line came on a "
        .. "later turn than its first back, a whole clock after the restart (the timer read %d)", say and say.timer or -1))
    end,
  }),
  -- ---- aloft: Float cast again between 50 Gs and Quake ----
  H.fuseRestore(S, "dirt aloft"),
  H.call(function()
    gen = gen + 1
    AW = H.fuseWatch(DIRT, WRITE)
    AW.reset(); AW.on = true; AW.pin = { boss = 20000, party = "max" }
    H.assertEq(H.knowsSpell(STRAGO, FLOAT_SPELL), true, "STRAGO holds Float (Palidor, gen_wor_opera's stones)")
    H.log("[dirt] case aloft, from the battle's open; DECLARED: its HP held at 20,000 and each member's at its maximum, "
      .. "until Quake is dispatched")
  end),
  H.lazy(function()
    local function fell() return gs[#gs] ~= nil and gs[#gs].gen == gen and H.frame - gs[#gs].f >= 200 end
    local t0 = H.frame
    return H.kitBattle({ { who = STRAGO, cmd = MAGIC, boost = 0, spell = FLOAT_SPELL, allySeat = seatOf(CELES),
      openWhen = fell } }, {
      idle = "defend", care = false, maxFrames = 20600,
      giveUp = function()
        local q = quakes[#quakes]
        return (q ~= nil and q.gen == gen and H.frame - q.f >= 420) or H.frame - t0 >= 20000
      end })
  end),
  H.call(function()
    AW.on = false; AW.pin = nil
    local q, lost = effect("aloft")
    H.assertEq(q ~= nil and q.gen == gen, true, "dirt aloft: Quake came")
    local up, down = nil, nil
    for _, ch in ipairs({ CELES, RELM }) do
      local i = seatOf(ch)
      if q.up[i] then up = i else down = i end
    end
    H.assertEq(up ~= nil and down ~= nil, true, "dirt aloft: STRAGO's Float took one of CELES and RELM back up before "
      .. "Quake, and the other stayed on the ground")
    H.assertEq(lost[up], 0, "dirt aloft: the member back in the air lost nothing to Quake")
    H.assertEq(lost[down] > 0, true, "dirt aloft: the member on the ground lost HP to Quake")
  end),
  H.call(function()
    H.log(string.format("[dirt] Quake dispatched %d time(s) over the suite, %d unannounced", #quakes, unannounced))
    H.assertEq(#quakes >= 4 and unannounced, 0, "Quake comes only announced (each has its line since the one before; four "
      .. "or more seen)")
  end),
  H.logStep("[dirt] PASS: the line and 50 Gs, Quake on its next turn, the cancel and a whole fresh clock, Float's answer"),
})
