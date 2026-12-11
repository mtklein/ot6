-- @suite savestate=battle_entry savestate=kolts_cave savestate=atma_entry
-- battle_pipcopy.lua -- every copy of the party list shows the same Boost Points.
--
-- The list of names in battle stands in three maps: the main one, the one beside
-- the command window, and the one an ally is chosen from (Magic's and Item's
-- target window; Row and Def. show it too).  The last was drawn from the names'
-- buffer, as old as the last window, with the active character's colour over the
-- points, and nothing kept it up to date: with R pressed and Cure chosen, TERRA's
-- arrow was an unspent yellow dot, and in the first battle VICKS's arrow stood
-- there long after he had spent it.
--
-- Played by the menus, each window held open; every drawn frame is read in the
-- pixels (M.pipCopyWatch, lib/ot6.lua): each name row that is whole on the screen,
-- in whichever map, has the main list's cell beside it, shape and colour.
--   RULE boost:  TERRA raises a boost, then Cure's window, and Item's;
--   RULE opening: VICKS's boosted beam spent, TERRA's Cure window, at the Guards;
--   RULE sent: the same window opened while a beam plays, when the nmi repaints only
--     a row that changes, with TERRA's boost raised and WEDGE's points moved
--     (DECLARED) since the names were drawn;
--   RULE acts:   LOCKE's boosted Fight confirmed, TERRA's Cure window opened before
--     it begins and held until it is over: his arrow goes while it is open;
--   RULE moves:  with it open, another member gains a point, raises a boost, spends
--     it, and falls (DECLARED, tools/state_write_waivers.txt: the bank and the
--     pending boost, then HP 0 and Wound);
--   RULE defend: Def.'s and Row's windows after a change of points;
--   RULE short:  with Config's Cmd. Set on Short (DECLARED), Def. is a box over the
--     first two names, its right border where their points are: held open by R, with
--     the points under it moving and a six-letter name on the first row (DECLARED),
--     every cell of the box is whole; and Cure's list has the points once it closed.
--     (Short's command window covers the names: its map is not read here);
--   RULE seized: the Tentacles (DECLARED: the formation, and a member Slowed); with a
--     Cure window open that member is held.
-- Controls: each case's window was up for 60 rows or more in the ally list's map,
-- the main list changed under it where the case says so, and no name was lost.
-- DECLARED too: the fights in Config's Active mode, where everyone acts under an
-- open window, and HP and MP held (Cure 2 is a point past what TERRA has).
-- Mutants (configure.py): pipthird (the flush's third map is the second again) red
-- at RULE sent; pipallies (neither the window's buffer, as it is sent, nor the names'
-- own, which it is made from, brought up to date)
-- at RULE sent too; pipdef (Short's box taken for Window's) at RULE short.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, STATE, ACTOR = 0x7BCA, 0x7BC2, 0x62CA
local COMMANDS, MAGIC, ITEMS, PICK, MTEK, DEF, ROW = 0x05, 0x0E, 0x0A, 0x38, 0x2A, 0x27, 0x24
local TERRA, LOCKE, EDGAR = 0x00, 0x01, 0x04

local W = H.pipCopyWatch()
local words, changed, under = {}, 0, 0
W.seen = function(map, r, word)
  if map == 2 then
    if H.readByte(H.HUD_RT_ON) ~= 0 then under = under + 1 end
    if words[r] and words[r] & 0xFF ~= word & 0xFF then changed = changed + 1 end
    words[r] = word
  end
end
emu.addEventCallback(function()
  if H.battleActive() and H.readByte(0xEEFC) ~= 0 then H.requestRender() end
end, emu.eventType.startFrame)
local hold, slowed, form, waits
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  H.writeByte(0x3A8F, 0)                                    -- Config's Active: the fight goes on under an open window
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999); H.writeWord(0x3C08 + 2 * s, 99) end end
  if waits then H.writeByte(0x3AB5 + 2 * waits, 0) end      -- (its advance-wait counter, as battle_lostturn's)
  if slowed then H.writeByte(0x3EF8 + 2 * slowed, H.readByte(0x3EF8 + 2 * slowed) | 0x04) end
  for m = 0, slowed and -1 or 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 9000) end end
end, emu.eventType.startFrame)

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + 2 * s) == c then return s end end end
local function bank(s) return H.readByte(0x3E9C + 2 * s) end
local function pend(s) return H.readByte(0x3E9D + 2 * s) end

-- the menus: one press in twelve frames
local t = 0
local function press(b) t = t + 1; H.setPad(t % 12 < 4 and { [b] = true } or {}) end
-- until done(): the window of seat who() on command cmd, and what to do in each
-- other state; another seat's turn is handed on with X
local function drive(what, who, cmd, done, opts)
  opts = opts or {}
  local ok = 0
  return H.driveUntil(function() ok = done() and ok + 1 or 0; return ok >= (opts.held or 1) end, opts.max or 5000, { H.call(function()
    local st = H.readByte(STATE)
    if done() or H.readByte(MENU) == 0 then H.setPad({}); return end
    local a = H.readByte(ACTOR) & 3
    if st == COMMANDS then
      if a ~= who() then press("x"); return end
      if opts.boost and pend(a) < opts.boost then press("r"); return end
      local at
      for i = 0, 3 do if H.readByte(0x202E + a * 12 + i * 3) == cmd then at = i end end
      local cur = H.readByte(0x890F + a) & 3
      if opts.short then                                      -- (Short: the pad's four ways are the four commands)
        press(({ [0] = "up", "left", "right", "down" })[at]); if cur == at then press("a") end
      elseif opts.side and cur == (at or 0) then press(opts.side)
      elseif cur == at then press("a") else press("down") end
    elseif (st == MAGIC or st == ITEMS) and not opts.noList then press("a")
    elseif opts.confirm and (st == PICK or st == MTEK) then press("a")
    else H.setPad({}) end
  end) }, what)
end
local function back(what)
  return H.driveUntil(function() return H.readByte(MENU) == 0 or H.readByte(STATE) == COMMANDS end, 1500,
    { H.call(function() press("b") end) }, what)
end
local function picking() return H.readByte(STATE) == PICK end

local base
local function begin() return H.call(function() base = { W.n[2], W.bad[0] + W.bad[1] + W.bad[2], #W.log }; words, changed, under = {}, 0, 0 end) end
local function check(rule, what, moved)
  return H.call(function()
    local n, bad = W.n[2] - base[1], W.bad[0] + W.bad[1] + W.bad[2] - base[2]
    H.log(string.format("[pipcopy] %s: %s: %d rows read in the ally list's map, %d changes there; %d rows differ from the main list%s",
      rule, what, n, changed, bad, bad > 0 and W.log[base[3] + 1] and " (" .. W.log[base[3] + 1] .. ")" or ""))
    H.screenshot("pipcopy_" .. rule .. "_" .. what:gsub("%W", ""))
    H.assertEq(bad, 0, "RULE " .. rule .. ": " .. what .. ": every copy of the list has the main one's points")
    H.assertEq(n >= 60, true, "control: " .. what .. ": the window was up, 60 rows or more")
    if moved then H.assertEq(changed >= moved, true, "control: " .. what .. ": the points moved while it was up") end
  end)
end
local function seat(c) return function() return seatOf(c) end end
local function point(s, n) H.writeByte(0x3E9C + 2 * s, n) end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }
local function add(...) for _, s in ipairs({ ... }) do steps[#steps + 1] = s end end

-- seat s's boosted beam, confirmed
local function beam(s)
  local function me() return s end
  return H.seqStep({
    drive("seat " .. s .. "'s beam", me, 0x1D, function() return H.readByte(ACTOR) & 3 == s and H.readByte(STATE) == PICK end, { boost = 1, confirm = true }),
    drive("seat " .. s .. "'s beam confirmed", me, 0x1D, function() return H.readByte(MENU) == 0 or H.readByte(ACTOR) & 3 ~= s end, { confirm = true }),
  })
end

-- the first battle
add(H.loadState("build/states/battle_entry.mss.lua"), H.waitFrames(10), H.enterEncounter(),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the Guards", 5),
  H.call(function() hold = true end), begin())
do
  local vicks = function() return 2 end
  local s0
  add(drive("VICKS's beam raised", vicks, 0x1D, function() return pend(2) > 0 and H.readByte(STATE) ~= COMMANDS end, { boost = 1 }),
    H.call(function() s0 = bank(2) end),
    drive("VICKS's beam confirmed", vicks, 0x1D, function() return H.readByte(MENU) == 0 or H.readByte(ACTOR) & 3 ~= 2 end, { confirm = true }),
    H.waitUntil(function() return pend(2) == 0 and bank(2) < s0 end, 3000, "VICKS's point is spent", 1),
    drive("TERRA's Cure window", seat(TERRA), 0x02, picking, { held = 40 }),
    check("opening", "Cure after VICKS spent his point"), back("closed"), back("TERRA's commands"),
    H.call(function() for s = 0, 2 do point(s, 2) end end),
    beam(1), beam(2),                                       -- (WEDGE's first, so that VICKS's is still to come)
    drive("TERRA's list, a boost raised", seat(TERRA), 0x02, function() return H.readByte(STATE) == MAGIC end, { boost = 1 }), begin(),
    H.waitUntil(function() return H.readByte(H.HUD_RT_ON) ~= 0 end, 3000, "the beam plays", 1),
    H.call(function() point(1, bank(1) == 4 and 3 or 4) end), H.waitFrames(6),
    H.driveUntil(picking, 300, { H.call(function() if H.readByte(STATE) == MAGIC then press("a") else H.setPad({}) end end) }, "the window opens under it"), H.waitFrames(40),
    H.call(function()
      H.log(string.format("[pipcopy] %d rows of the window read while the beam has the layer", under))
      H.assertEq(under >= 15, true, "control: the window was up while the beam played, 15 rows or more")
    end),
    check("sent", "Cure opened while a beam plays"), back("closed again"))
end

-- the cave
add(H.call(function() hold = false end), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10), H.paceToEncounter("pipcopy", 0),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the cave's enemies", 5),
  H.call(function() hold = true end),
  begin(), drive("TERRA's boosted Cure window", seat(TERRA), 0x02, picking, { boost = 1, held = 40 }),
  check("boost", "Cure with a boost raised"), back("Cure's list"), back("TERRA's commands"),
  begin(), drive("TERRA's Item window", seat(TERRA), 0x01, picking, { held = 40 }),
  check("boost", "an item with a boost raised"), back("the items"), back("TERRA's commands again"),
  -- (EDGAR's Fight first in the queue, so that LOCKE's waits)
  drive("EDGAR's Fight", seat(EDGAR), 0x00, function() return H.readByte(ACTOR) & 3 == seatOf(EDGAR) and H.readByte(STATE) == PICK end),
  drive("EDGAR's Fight confirmed", seat(EDGAR), 0x00, function() return H.readByte(MENU) == 0 or H.readByte(ACTOR) & 3 ~= seatOf(EDGAR) end, { confirm = true }),
  begin(), drive("LOCKE's Fight raised", seat(LOCKE), 0x00, function() return H.readByte(ACTOR) & 3 == seatOf(LOCKE) and pend(seatOf(LOCKE)) > 0
    and H.readByte(STATE) == PICK end, { boost = 1 }),
  H.call(function() waits = seatOf(LOCKE) end),             -- (DECLARED: his Fight waits for the window)
  drive("LOCKE's Fight confirmed", seat(LOCKE), 0x00, function() return H.readByte(MENU) == 0 or H.readByte(ACTOR) & 3 ~= seatOf(LOCKE) end, { confirm = true }),
  drive("TERRA's Cure window before he acts", seat(TERRA), 0x02, picking, { held = 10 }), H.call(function() waits = nil end),
  H.waitUntil(function() return pend(seatOf(LOCKE)) == 0 end, 3000, "LOCKE's point is spent", 1), H.waitFrames(40),
  check("acts", "Cure while LOCKE spends his point", 1), begin())
do
  local who
  add(H.call(function() who = seatOf(EDGAR); point(who, 1) end), H.waitFrames(30),
    H.call(function() point(who, 3) end), H.waitFrames(30),
    H.call(function() H.writeByte(0x3E9D + 2 * who, 2) end), H.waitFrames(30),
    H.call(function() H.writeByte(0x3E9D + 2 * who, 0); point(who, 1) end), H.waitFrames(30),
    H.call(function() H.assertEq(H.readByte(STATE), PICK, "control: the window is still up") end),
    H.call(function() H.writeWord(0x3BF4 + 2 * who, 0); H.writeByte(0x3EE4 + 2 * who, H.readByte(0x3EE4 + 2 * who) | 0x80) end), H.waitFrames(40),
    check("moves", "Cure while a member gains, raises, spends and falls", 3), back("Cure's list again"), back("TERRA's commands, third"),
    begin(), H.call(function() point(seatOf(TERRA), 4); point(seatOf(LOCKE), 2) end),
    drive("Def.", seat(TERRA), 0x00, function() return H.readByte(STATE) == DEF end, { side = "right", held = 30 }),
    back("Def. closed"), H.call(function() point(seatOf(TERRA), 2) end),
    drive("Row", seat(TERRA), 0x00, function() return H.readByte(STATE) == ROW end, { side = "left", held = 30 }),
    check("defend", "Def. and Row after a change"), back("Row closed"))
end

-- Short
do
  local rec = 0x1600 + 37 * EDGAR
  local function held(n)                                     -- R held for n frames
    local k = 0
    return H.driveUntil(function() k = k + 1; return k > n end, n + 10, { H.call(function() H.setPad({ r = true }) end) }, "R held")
  end
  add(H.call(function() hold = false end), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10), H.call(function()
      H.writeByte(0x1D4D, H.readByte(0x1D4D) | 0x80)
      H.writeByte(rec + 7, 0x92)                            -- EDGARS
    end), H.paceToEncounter("pipcopy", 0),
    H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the cave again, Short", 5),
    H.call(function()
      hold = true
      H.assertEq(H.readByte(0x2F2E) ~= 0, true, "control: the fight is in Short")
      H.assertEq(H.readByte(0x64D6), seatOf(EDGAR), "control: EDGAR's is the first row")
      for s = 0, 2 do point(s, 3) end
    end),
    H.waitUntil(function() return H.readByte(MENU) ~= 0 and H.readByte(STATE) == COMMANDS end, 3000, "a command window", 1),
    H.call(function() W.covered, W.box = true, true end),
    H.driveUntil(function() return H.readByte(STATE) == DEF end, 600, { H.call(function() H.setPad({ r = true }) end) }, "Short's Def."), held(20),
    H.call(function() point(0, 1); point(1, 5) end), held(20), H.call(function() point(0, 4); point(1, 2) end), held(20),
    H.call(function()
      H.assertEq(H.readByte(STATE), DEF, "control: the box is up still")
      H.screenshot("pipcopy_short_Def")
      H.setPad({})
    end),
    H.waitUntil(function() return H.readByte(STATE) == COMMANDS end, 600, "Def. closed, Short", 1), H.waitFrames(20),
    H.waitUntilSoft(function() return emu.readWord((0x7834) * 2, emu.memType.snesVideoRam) & 0xFF == 0x77 end, 30, "short"),
    H.call(function()
      W.box = false
      H.log(string.format("[pipcopy] short: %d rows of Def.'s box read, %d not whole%s", W.boxed, W.boxbad, W.boxlog and " (" .. W.boxlog .. ")" or ""))
      H.assertEq(W.boxed >= 60, true, "control: the box was up, 60 rows or more")
      H.assertEq(W.boxbad, 0, "RULE short: nothing is painted over Def.'s box")
      H.assertEq(emu.readWord((0x7834) * 2, emu.memType.snesVideoRam) & 0xFF, 0x77, "RULE short: the first row's points are up to date once it closed")
    end),
    begin(), drive("TERRA's Cure window, Short", seat(TERRA), 0x02, function() W.covered = not picking(); return picking() end, { held = 40, short = true }),
    check("short", "Cure after Def."), H.call(function() W.covered = false end))
end

-- the Tentacles, staged as battle_tentacles4 does.  (A battle message waits for the
-- menu to close, so the Seize is announced first, and the window opened before the
-- Tentacle's next turn)
do
  local mage
  local function held() for s = 0, 3 do if H.readByte(0x3359 + 2 * s) < 0x80 then return s end end end
  local function claimed() for m = 0, 5 do if H.readByte(0x3DB4 + 2 * m) & 0x0F ~= 0 then return true end end return false end
  add(H.call(function() hold, form = false, 454 end), H.loadState("build/states/atma_entry.mss.lua"), H.waitFrames(20),
    H.paceToEncounter("pipcopy", 0),
    H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 3000, "the Tentacles", 5),
    H.call(function()
      hold = true
      for s = 3, 0, -1 do for i = 0, 3 do if H.readByte(0x202E + 12 * s + 3 * i) == 0x02 then mage = s end end end
      slowed = mage == 3 and 2 or 3
      point(slowed, 2)
      H.log(string.format("[pipcopy] seat %d opens Magic, seat %d is Slowed", mage, slowed))
    end),
    H.lazy(function()
      return H.kitBattle({}, { idle = "defend", care = false, maxFrames = 20000, untilPlanDone = true, planDone = claimed, giveUp = claimed })
    end),
    H.call(function() H.assertEq(held(), nil, "control: no one is held yet") end), begin(),
    drive("a Cure window", function() return mage end, 0x02, picking),
    H.waitUntil(function() return held() ~= nil end, 6000, "a member is held", 1),
    H.waitFrames(60), H.call(function()
      H.assertEq(H.readByte(STATE), PICK, "control: the window is up when the member is taken")
      slowed = nil
      point(held(), bank(held()) == 4 and 3 or 4)
    end), H.waitFrames(60),
    check("seized", "Cure while a Tentacle takes a member", 1))
end
add(H.call(function()
  H.log(string.format("[pipcopy] in all: rows read %d, %d beside the commands, %d in the ally list's map; %d names not where the scroll has them",
    W.n[0], W.n[1], W.n[2], W.lost))
end))
H.run({ maxFrames = 60000 }, steps)
