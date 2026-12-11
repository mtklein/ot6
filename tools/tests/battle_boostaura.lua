-- @suite savestate=kolts_cave
-- battle_boostaura: a pending boost shows as an aura on the boosting
-- character (#445, ot6_aura.asm), growing with the boost, through an open
-- list and the boosted action, and gone once the charge lands.
--
-- The aura is two things, both measured here from what the PPU is given:
--   * the glow: the character's sprite palette (obj palette 4 + slot) has its
--     outline colour (colour 1) replaced from Ot6AuraOutline's row for the
--     level, stepping through the row (the pulse);
--   * the halo: copies of the character's two body sprites (tiles slot*4 +
--     0/2, palette 4 + slot): at most 4/6/9 at 1/2/3 BP (Ot6HaloTopN +
--     Ot6HaloBotN), fewer where the battle's other sprites crowd the
--     booster's scanlines.  How many is not a constant: Ot6AuraHalo grants
--     copies against a per-16-line-band sliver budget (fullest band + 2n <=
--     34; lines from $97 down are left alone), so what a frame owes depends
--     on the draw (which monsters, where they stand, who is in the party).
--     The ROM counts the bands a few sprites a frame (#583) and draws by the
--     last finished count, so this suite computes the owed count from each
--     frame's own OAM by the rule (expectedCopies), keeps the last SPAN
--     frames' (two counts: at most 33 groups of sprites, 3 a frame), and
--     asserts that a frame never has more copies than the rule granted on
--     one of them, has exactly the rule's count once the sprites have stood
--     still that long with no battle script running (one that runs keeps a
--     copy's room free a half) and no damage numeral up (the count leaves a
--     numeral out, and the halo gives way to it apart: battle_halonum), and that the copies never take a line above $97 past
--     34 slivers on any frame of the menu's, nor in the action but for one
--     sprite thrown there between two counts;
--     battle_auraband is the mechanism test that crowds the lines on
--     purpose.
-- With no boost pending both are absent: two body sprites, and colour 1 is
-- the character's unaltered colour (w7e81ad, the copy UpdateCharPal restores
-- from).
--
-- A real fight: a kolts_cave encounter, the first character whose menu opens
-- banks 3 BP by Defending (right, A), raises the boost with R, opens a list,
-- then Fights with it.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/kolts_cave.mss.lua"
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local OAM, CG = emu.memType.snesSpriteRam, emu.memType.snesCgRam
local PRISTINE = 0x7E81AD                  -- w7e81ad: unaltered char palettes
local FLOOR = 0x97                      -- the budget stops here (FF6 overflows lines below it on purpose)
local TOPN, BOTN = { 2, 3, 6 }, { 2, 3, 3 } -- Ot6HaloTopN, Ot6HaloBotN: copies a half wants at 1/2/3 BP
local actor
local stillSeen = 0                        -- frames held to the rule's exact count: some must be
local copiesSeen = 0                       -- halo copies seen over the run: the halo must show somewhere
local function pend(s) return H.readByte(0x3e9d + s * 2) end
-- the actor's Fight row, and a menu step that presses `btn()` (tapped: 4
-- frames down, 12 up) until `done()` holds, reading the menu each time
local function fightRow()
  for r = 0, 3 do if H.readByte(0x202E + actor * 12 + r * 3) == 0x00 then return r end end
  error("precondition: the actor's command list has Fight", 0)
end
-- the first of the actor's commands that opens a list window (Item, Magic,
-- Steal, SwdTech, Throw, Tools, Blitz, Lore): not Morph or Defend, which
-- would commit the boosted action from the command window
local LISTCMD = { [0x01] = true, [0x02] = true, [0x05] = true, [0x07] = true, [0x08] = true, [0x09] = true,
  [0x0A] = true, [0x0C] = true }
local function listRow()
  for r = 0, 3 do
    local c = H.readByte(0x202E + actor * 12 + r * 3)
    if LISTCMD[c] and (H.readByte(0x202E + actor * 12 + r * 3 + 1) & 0x80) == 0 then return r end
  end
  error("precondition: the actor has a command that opens a list", 0)
end
local function menuTo(done, btn, what)
  local ph = 0
  return H.driveUntil(done, 600, {
    H.call(function()
      ph = ph + 1
      H.setPad(ph % 16 < 4 and { [btn()] = true } or {})
    end),
  }, what)
end
local function bp(s) return H.readByte(0x3e9c + s * 2) end
local function map() return H.mapId() & 0x1ff end

-- body sprites of `slot` in the PPU's OAM, and the leftmost/rightmost x
local function bodies(slot)
  local n, xs = 0, {}
  for i = 0, 127 do
    local t, a = emu.read(i * 4 + 2, OAM), emu.read(i * 4 + 3, OAM)
    local y = emu.read(i * 4 + 1, OAM)
    if (t & 0xf0) == 0 and (t >> 2) == slot and (a & 0x0f) == 8 + slot * 2
        and y < 0xe0 then
      n = n + 1
      xs[#xs + 1] = emu.read(i * 4, OAM)
    end
  end
  return n, xs
end
local function colour1(slot) return emu.readWord(((12 + slot) * 16 + 1) * 2, CG) end
local function pristine1(slot) return H.readWord(PRISTINE + slot * 32 + 2) end
local function outlineRow(level)
  local base, row = H.sym("Ot6AuraOutline") & 0x3FFFFF, {}
  for i = 0, 4 do row[H.readRomWord(base + ((level - 1) * 5 + i) * 2)] = true end
  return row
end

-- ---- the budget rule, read off the frame's own OAM ----------------------
-- (ot6_aura.asm, Ot6AuraHalo / Ot6HaloHalf.)  The halo's character is the
-- only one boosting here.  Its bodies are the first OAM entry of tile
-- slot*4 and of slot*4+2 in the slot's palette; later entries of the same
-- tile and palette are its copies.  Every other entry that touches the
-- halo's rows (it starts above the window's end and its last row reaches the
-- window's start) puts its slivers (16x16: 2, 32x32: 4) into the 16-line
-- bands it touches (a small one a second band only when its y is off a band
-- edge, a large one a third); a half gets n copies while its fullest band +
-- 2n <= 34, and its copies' slivers join the bands before the next half.
local function oam()
  local e = {}
  for i = 0, 127 do
    e[i] = { x = emu.read(i * 4, OAM), y = emu.read(i * 4 + 1, OAM),
             t = emu.read(i * 4 + 2, OAM), a = emu.read(i * 4 + 3, OAM),
             hb = (emu.read(512 + (i >> 2), OAM) >> ((i & 3) * 2)) & 3 }
  end
  return e
end
local function split(e, slot)
  local top, bot, copy = nil, nil, {}
  for i = 0, 127 do
    local o = e[i]
    if (o.t & 0xf1) == 0 and (o.t >> 2) == slot and (o.a & 0x0f) == 8 + slot * 2 and o.y < 0xe0 then
      if (o.t & 2) == 0 and not top then top = i
      elseif (o.t & 2) ~= 0 and not bot then bot = i
      else copy[i] = true end
    end
  end
  return top, bot, copy
end
-- a damage numeral's sprite (btlgfx _c2e394, _c2e398: tiles $C0-$CF, or on five
-- targets at once $60-$6F, $80-$8F and $A0-$A7, in the numerals' two palettes)
local function isNumeral(o)
  return (o.a & 0x0d) == 8 and o.t >= 0x60 and o.t < 0xd0 and (o.t & 0x10) == 0 and o.y < 0xe0
end
-- the copies a half owes (top, bottom) for `slot` at boost `level`, or nil
-- when the two bodies are not both in OAM
local function expectedCopies(e, slot, level)
  local top, bot, copy = split(e, slot)
  if not top or not bot then return nil end
  if level == 0 then return 0, 0 end
  local wlo = math.max(e[top].y - 2, 0)
  local whi = math.min(e[bot].y + 0x11, FLOOR)
  local hist = {}
  for b = 0, 15 do hist[b] = 0 end
  for i = 0, 127 do
    local o = e[i]
    if not copy[i] and not isNumeral(o) and o.y < whi then
      local large = (o.hb & 2) ~= 0
      if o.y + (large and 31 or 15) >= wlo then
        local b, sl = o.y >> 4, large and 4 or 2
        hist[b] = hist[b] + sl
        if large or (o.y & 15) ~= 0 then hist[b + 1] = hist[b + 1] + sl end
        if large and (o.y & 15) ~= 0 then hist[b + 2] = hist[b + 2] + sl end
      end
    end
  end
  local function half(lo, hi, nmax)
    if hi >= FLOOR then hi = FLOOR - 1 end
    local b0, b1 = lo >> 4, math.min(hi >> 4, 11)
    local full = 0
    for b = b0, b1 do full = math.max(full, hist[b]) end
    local n = math.min(nmax, math.max(34 - full, 0) // 2)
    for b = b0, b1 do hist[b] = hist[b] + 2 * n end
    return n
  end
  local nt = half(wlo, wlo + 0x11, TOPN[level])
  local nb = half(e[bot].y, e[bot].y + 0x10, BOTN[level])
  return nt, nb
end
-- slivers on each line above the floor (16x16 / 32x32, x clipped to the
-- screen: the PPU's own count), all entries and without `slot`'s copies
local function lineSlivers(e, copy)
  local all, own = {}, {}
  for l = 0, FLOOR - 1 do all[l], own[l] = 0, 0 end
  for i = 0, 127 do
    local o = e[i]
    local x = o.x - ((o.hb & 1) ~= 0 and 256 or 0)
    local w = (o.hb & 2) ~= 0 and 32 or 16
    if x > -w and x < 256 then
      local sl = (math.min(x + w, 256) - math.max(x, 0) + 7) // 8
      for dy = 0, w - 1 do
        local l = (o.y + dy) & 0xff
        if l < FLOOR then
          all[l] = all[l] + sl
          if not copy[i] then own[l] = own[l] + sl end
        end
      end
    end
  end
  return all, own
end
-- one frame: the actor's body+copy count, what the rule owes, and whether
-- the copies kept every line above the floor inside the PPU's 34 slivers
-- (a line the other sprites alone overfill is theirs, not the halo's)
local function snap()
  local e = oam()
  local level = pend(actor)
  local nt, nb = expectedCopies(e, actor, level)
  local top, bot, copy = split(e, actor)
  local n = (top and 1 or 0) + (bot and 1 or 0)
  local ncopy = 0
  for _ in pairs(copy) do ncopy = ncopy + 1 end
  local all, own = lineSlivers(e, copy)
  local worst, wl = 0, -1
  for l = 0, FLOOR - 1 do
    local over = all[l] - math.max(34, own[l])
    if over > worst then worst, wl = over, l end
  end
  local others, numeral = 0, false         -- the frame's own sprites ($71's count)
  for i = 8, 111 do
    if not copy[i] and e[i].y < 0xe0 then others = others + 1; numeral = numeral or isNumeral(e[i]) end
  end
  return { n = n + ncopy, want = nt and (2 + nt + nb) or nil, level = level,
           over = worst, overLine = wl, others = others, 
           busy = H.readByte(0x57BF) ~= 0 or numeral }  -- OT6_SCRIPTBUSY
end

-- the last SPAN frames' owed counts at the boost now pending, newest last:
-- what a standing count may have been made from
local SPAN = 24
local recent, cur = {}, nil
emu.addEventCallback(function()
  if actor == nil or not H.battleActive() or pend(actor) == 0 then recent, cur = {}, nil return end
  cur = snap()
  if recent[1] and recent[1].level ~= cur.level then recent = {} end
  recent[#recent + 1] = cur
  if #recent > SPAN then table.remove(recent, 1) end
  local top, steady = 0, true
  for _, f in ipairs(recent) do
    top = math.max(top, f.want or 0)
    if f.want ~= cur.want or f.others ~= cur.others or f.busy then steady = false end
  end
  cur.top, cur.steady = top, steady and #recent == SPAN
end, emu.eventType.endFrame)
-- does a frame's count follow the rule?  (nil: a body is out of OAM)
local function granted(f)
  if f.want == nil then return nil end
  return f.n <= f.top and (not f.steady or f.n == f.want)
end

-- sample `n` frames; returns per-frame body counts and colour-1 values
local samples
local function sample(n)
  return H.repeatN(n, {
    H.call(function()
      local f = cur or snap()
      samples[#samples + 1] = { n = f.n, want = f.want, over = f.over, overLine = f.overLine,
        top = f.top or 2, steady = f.steady, c1 = colour1(actor), pend = pend(actor), bp = bp(actor) }
    end),
    H.waitFrames(1),
  })
end
local function startSample() return H.call(function() samples = {} end) end
-- and on, every frame judged with the rest, until a steady one is among them (#569: at shift 13 a monster's turn ran
-- through all four windows' 32 frames and none was steady; 1,800 frames at most, the last assertion's precondition)
local function sampleToSteady()
  return H.driveUntil(function()
    for _, s in ipairs(samples) do if s.steady then return true end end
    return #samples >= 1800
  end, 1900, { sample(1) }, "a steady frame among the sampled")
end

-- press R until the pending boost reads `level`, as a player who sees the
-- press not take presses again.  Ot6Boost samples the held buttons once per
-- battle main-loop tick, and the main loop can stall for several frames
-- (an enemy's turn being worked out), so a single short press can fall
-- inside a stall and be missed: kolts_cave's regenerated fight did that to
-- a 6-frame press (qualification, v0.32 #445).  Each attempt is a 6-frame
-- hold and a 10-frame release; the boost is only ever raised one step.
local function raiseTo(level)
  local ph = 0
  return H.driveUntil(function() return pend(actor) == level end, 600, {
    H.call(function()
      if pend(actor) > level then
        error(string.format("R raised the boost past %d (now %d)", level, pend(actor)), 0)
      end
      H.setPad(ph % 16 < 6 and { r = true } or {})
      ph = ph + 1
    end),
  }, "R raises the boost to " .. level)
end

local function checkLevel(level, what)
  return H.call(function()
    local row, seen, distinct = nil, {}, 0
    local lo, hi, short, still = 99, 0, 0, 0
    for k, s in ipairs(samples) do
      H.assertEq(s.pend, level, what .. ": pending boost held (frame " .. k .. ")")
      H.assertEq(s.want ~= nil, true, string.format("%s: both body sprites are in OAM (frame %d)", what, k))
      H.assertEq(granted(s), true, string.format("%s: body sprites + halo copies at %d BP as the scanline "
        .. "budget grants them (frame %d: %d; this frame's OAM grants %d, the last %d frames' up to %d, %s)",
        what, level, k, s.n, s.want, SPAN, s.top, s.steady and "steady" or "moving"))
      if s.steady then still = still + 1 end
      H.assertEq(s.over, 0, string.format("%s: the copies keep every line above $%02X inside 34 slivers "
        .. "(frame %d, line %d)", what, FLOOR, k, s.overLine))
      copiesSeen = copiesSeen + (s.n - 2)
      lo, hi = math.min(lo, s.n), math.max(hi, s.n)
      if s.want < 2 + TOPN[level] + BOTN[level] then short = short + 1 end
      row = row or outlineRow(level)
      if not row[s.c1] then
        error(string.format("%s: colour 1 $%04x is not on Ot6AuraOutline's %d BP row (frame %d)",
          what, s.c1, level, k), 0)
      end
      if not seen[s.c1] then seen[s.c1] = true; distinct = distinct + 1 end
    end
    if distinct < 2 then
      error(string.format("%s: the glow does not pulse at %d BP (one colour over %d frames)",
        what, level, #samples), 0)
    end
    stillSeen = stillSeen + still
    H.log(string.format("[aura] %s: %d BP, %d..%d sprites (within the budget every frame, exactly its count on "
      .. "the %d steady ones; %d of %d frames trimmed from the uncrowded %d), %d outline colours",
      what, level, lo, hi, still, short, #samples, 2 + TOPN[level] + BOTN[level], distinct))
  end)
end

H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(20),
  H.waitUntil(function() return H.hasControl() and H.tileAligned() end, 3000, "field control"),
  H.call(function() H.assertEq(map(), 96, "kolts_cave on map 96") end),
  (function()
    local waited, lane = 0, nil
    local BACK = { left = "right", right = "left", up = "down", down = "up" }
    return H.driveUntil(function()
      waited = waited + 1
      if H.battleLoadStarted() then H.setPad({}) return true end
      if map() ~= 96 then error("paced off map 96 (now " .. map() .. ")", 0) end
      return waited >= 8000
    end, 8600, {
      H.call(function()
        if not (H.hasControl() and H.tileAligned()) then H.setPad({}) return end
        local x, y = H.fieldX(), H.fieldY()
        if lane == nil then
          for _, d in ipairs({ "right", "left", "up", "down" }) do
            if H.canStep(x, y, d) then lane = { ax = x, ay = y, out = d, back = BACK[d] } break end
          end
        end
        H.setPad({ [(x == lane.ax and y == lane.ay) and lane.out or lane.back] = true })
      end),
      H.waitFrames(1),
    }, "a cave encounter fires")
  end)(),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 900, "battle armed", 5),
  H.waitFrames(240),
  -- every menu that opens Defends (right, A) until the first character to
  -- open one holds 3 BP (1 at the open + 1 per unboosted action) with its
  -- command window up again
  (function()
    local ph = 0
    return H.driveUntil(function()
      if H.readByte(MENU) == 0 then return false end
      local a = H.readByte(ACTOR) & 3
      if actor == nil then actor = a; H.log("boosting slot " .. a) end
      return a == actor and bp(a) >= 3 and H.readByte(MSTATE) == 0x05
    end, 20000, {
      H.call(function()
        ph = ph + 1
        if H.readByte(MENU) == 0 then
          H.setPad(ph % 8 < 4 and { a = true } or {})
        else
          local step = ph % 40
          if step < 4 then H.setPad({ right = true })
          elseif step >= 20 and step < 24 then H.setPad({ a = true })
          else H.setPad({}) end
        end
      end),
    }, "the first actor banks 3 BP by Defending")
  end)(),
  H.release(),
  H.waitFrames(30),
  -- the loop's last A can land as the window comes up and open Fight's
  -- target select (kolts_cave at shift 57: state $38 here); back out to the
  -- command window
  menuTo(function()
    return H.readByte(MENU) ~= 0 and (H.readByte(ACTOR) & 3) == actor and H.readByte(MSTATE) == 0x05
  end, function() return "b" end, "the actor's command window up"),
  H.waitFrames(8),

  -- no boost: two body sprites, the unaltered outline colour
  startSample(), sample(32),
  H.call(function()
    local _, xs = bodies(actor)
    for _, x in ipairs(xs) do
      if x < 3 or x > 252 then error("precondition: the actor stands inside x 3..252 (x=" .. x .. ")", 0) end
    end
    for k, s in ipairs(samples) do
      H.assertEq(s.pend, 0, "no boost pending yet (frame " .. k .. ")")
      H.assertEq(s.n, 2, "no boost: the two body sprites only (frame " .. k .. ")")
      H.assertEq(s.c1, pristine1(actor), "no boost: colour 1 unaltered (frame " .. k
        .. "; a status glow on the actor would also move it)")
    end
    H.log(string.format("[aura] no boost: 2 sprites, colour 1 $%04x for %d frames",
      pristine1(actor), #samples))
  end),

  -- R, R, R: each level's aura, sampled over 32 frames (the 1-BP pulse is
  -- 32 frames, so every level shows at least two outline colours)
  raiseTo(1), H.waitFrames(12), startSample(), sample(32), checkLevel(1, "command window"),
  raiseTo(2), H.waitFrames(12), startSample(), sample(32), checkLevel(2, "command window"),
  raiseTo(3), H.waitFrames(12), startSample(), sample(32), checkLevel(3, "command window"),

  -- a list open: the first list command's window (Item, Magic, Tools...).
  -- Every step reads the menu it acts on (the cursor row $890F, the window
  -- state $7BC2) rather than pressing blind: on ee275f7e's kolts_cave a
  -- blind B / up / A / A sequence committed something other than the Fight,
  -- and the boost was charged 13 frames into the sample ("only 13 frames
  -- with 3 BP pending"), and at another draw the Fight never went in
  -- (build/attempts/wt/v036-boost/round3/)
  H.call(function()
    local t = {}
    for r = 0, 3 do
      t[#t + 1] = string.format("%02X/%02X", H.readByte(0x202E + actor * 12 + r * 3),
        H.readByte(0x202E + actor * 12 + r * 3 + 1))
    end
    H.log(string.format("[aura] slot %d commands %s, cursor row %d, menu state $%02X, list row %d", actor,
      table.concat(t, " "), H.readByte(0x890F + actor) & 3, H.readByte(MSTATE), listRow()))
  end),
  menuTo(function() return (H.readByte(0x890F + actor) & 3) == listRow() end,
    function() return (H.readByte(0x890F + actor) & 3) > listRow() and "up" or "down" end,
    "the cursor on a command that opens a list"),
  H.pressButtons({ a = true }, 4), H.waitFrames(30),
  H.call(function()
    local st = H.readByte(MSTATE)
    H.log(string.format("[aura] list open: menu state $%02x", st))
    if st == 0x05 then error("precondition: a list window opened over the command window", 0) end
  end),
  startSample(), sample(32), sampleToSteady(), checkLevel(3, "list open"),
  menuTo(function() return H.readByte(MSTATE) == 0x05 end, function() return "b" end,
    "the list closed, the command window back"),
  menuTo(function()
    return H.readByte(MSTATE) == 0x05 and (H.readByte(0x890F + actor) & 3) == fightRow()
  end, function() return (H.readByte(0x890F + actor) & 3) > fightRow() and "up" or "down" end,
    "the cursor on Fight"),
  H.call(function() H.assertEq(pend(actor), 3, "the boost still raised on the command window") end),

  -- Fight with the 3-BP boost: the aura holds through the action until the
  -- charge (bp drops by 3), then goes
  menuTo(function() return H.readByte(MSTATE) == 0x38 end, function() return "a" end,
    "Fight picked: the target window up"),
  menuTo(function() return H.readByte(MENU) == 0 or (H.readByte(ACTOR) & 3) ~= actor
      or H.readByte(MSTATE) ~= 0x38 end,
    function() return "a" end, "the target confirmed"),
  startSample(),
  H.driveUntil(function() return bp(actor) == 0 end, 1200, {
    H.call(function()
      local f = cur or snap()
      samples[#samples + 1] = { n = f.n, want = f.want, over = f.over, overLine = f.overLine,
        top = f.top or 2, steady = f.steady, c1 = colour1(actor), pend = pend(actor) }
    end),
  }, "the boosted Fight charges its 3 BP"),
  H.call(function()
    local held, exact, bad, late = 0, 0, nil, 0
    for k, s in ipairs(samples) do
      if s.pend == 3 then
        held = held + 1
        -- an attack can throw a sprite onto the halo's lines between two
        -- counts (measured: one 16x16, 2 slivers, 6 frames in 54,000): at
        -- most that, for at most one count's frames
        local passing = not s.steady and s.over == 2 and s.want ~= nil and late < SPAN // 2
        if passing then late = late + 1 end
        if granted(s) and (s.over == 0 or passing) then exact = exact + 1
        else bad = bad or string.format("frame %d: %d sprites, the budget grants %s (up to %d over %d frames), "
          .. "%d slivers over on line %d", k, s.n, tostring(s.want), s.top, SPAN, s.over or -1, s.overLine or -1) end
      end
    end
    H.log(string.format("[aura] boosted Fight: %d frames with 3 BP pending, %d of them with "
      .. "copies the budget grants", held, exact))
    if held < 30 then error(string.format("only %d frames with 3 BP pending in the boosted action", held), 0) end
    -- (a frame with an actor body out of OAM -- want nil -- is not a halo frame: the pose the
    -- engine draws in the middle of the swing; those are counted out, not forgiven)
    local scored = 0
    for _, s in ipairs(samples) do if s.pend == 3 and s.want ~= nil then scored = scored + 1 end end
    if scored < held // 2 then error(string.format("the action's frames mostly lack the body sprites (%d of %d)", scored, held), 0) end
    if exact < scored then
      error(string.format("the halo did not hold the budget through the boosted action (%d of %d frames; %s)",
        exact, scored, bad), 0)
    end
  end),
  H.waitFrames(8),
  startSample(), sample(16),
  H.call(function()
    for k, s in ipairs(samples) do
      H.assertEq(s.pend, 0, "the charge cleared the pending boost (frame " .. k .. ")")
      H.assertEq(s.n, 2, "after the charge: the halo is gone (frame " .. k .. ")")
      H.assertEq(s.c1, pristine1(actor), "after the charge: colour 1 restored (frame " .. k .. ")")
    end
    H.log("[aura] after the charge: 2 sprites, colour 1 restored")
  end),
  H.call(function()
    -- some frame of the run wore a halo: a build with no halo owes the same 2 sprites only
    -- where every line is crowded, and no draw crowds every level's lines for the whole run
    H.assertEq(copiesSeen > 0, true, "the halo shows: copies were drawn in some frame of the run")
    H.assertEq(stillSeen > 0, true, "some level frames stood still long enough to hold the count to the rule exactly")
    H.log(string.format("[aura] %d halo copies seen over the run's level frames", copiesSeen))
  end),
})
