-- @suite savestate=wob_esper_mtn_hunt
-- battle_halonum: the boost halo keeps clear of the lines a damage numeral
-- bounces over (ot6_aura.asm, Ot6AuraHalo).
--
-- The PPU draws at most 34 slivers (8 pixels of a sprite) and 32 sprites on a
-- line, and drops the rest, the lowest entries' first.  The halo's copies are
-- granted against a count of every sprite on its character's lines, which takes
-- about five frames and stands until the next is done.  A numeral bounces up to
-- 16 lines, twice: through v0.59 one that was in the air as it was counted came
-- down onto lines the halo had filled, and a 16-pixel strip of a monster, or of
-- whatever else stood lowest in OAM there, was out for up to four frames
-- (build/attempts/wt/v060-halonum/).  Unmodified FF6's own sprites pass 34 on
-- some lines of some fights, numerals or not: that is not judged here, only what
-- the halo's copies add.
--
-- A mechanism test, not play (DECLARED, tools/state_write_waivers.txt): three
-- fights from one random battle's start, each formation staged with a front
-- attack: two that crowd a character's lines, and one that does not.  The subject
-- alone gets a window (the others' gauges held), a bank of three, and raises all
-- three points by R.  Then, on two of the enemies' turns, each from a snapshot,
-- the enemy's command is staged: a Fight on a character whose numeral bounces onto
-- the halo's lines (the one two above, whose feet are level with the subject's
-- head, or the one below), a Cure and a Fire on the party (they cannot miss;
-- everyone's HP is held and the party takes no status).  Read off the OAM the PPU
-- was given, on every frame with a numeral up:
--   RULE strip: no line with a numeral on it and any of the halo's copies holds
--     more than 34 slivers or 32 sprites;
--   RULE steady: while nothing has changed for SETTLE frames but how high the
--     numerals are, neither does the number of the halo's copies: the halo gives
--     way for a numeral's whole bounce and does not flicker with it;
--   RULE whole: in the fight with room for both, all nine copies are there on
--     every frame of one character's numeral.
-- Controls: a numeral bounced onto the halo's lines from off them in every case;
-- in the crowded fights the halo had copies with a numeral up, and frames were
-- held to RULE steady while a numeral moved.
-- Mutants (configure.py), each red at its own rule: halonum, the numerals counted
-- like any sprite again (v0.59's), and halorun, a count gone on with after a
-- sprite before it in OAM has gone (a numeral's end slides the rest down past
-- it), both at RULE strip; halobob, a numeral taken to rest where it is this
-- frame, at RULE steady; halogone, no copies at all, at RULE whole.
local H = dofile("tools/tests/lib/ot6.lua")
local FIGHTS = {
  { name = "two beside him", form = 126, slot = 2, hit = 0, crowd = true },
  { name = "three across", form = 257, slot = 1, hit = 2, crowd = true, phases = 5 },
  { name = "room to spare", form = 13, slot = 2, hit = 0 },
}
local CASES = {
  { name = "Fight", cmd = 0x00, id = 0x00 },
  { name = "Cure", cmd = 0x02, id = 0x2D, all = true },
  { name = "Fire", cmd = 0x02, id = 0x00, all = true },
}
-- a numeral's end falls anywhere in a count, which takes some five frames: the Cure again, the count begun anew 0 to 4
-- frames after its first numeral shows
local CURE = CASES[2]
local TURNS, SETTLE, WHOLE = 2, 16, 9            -- 9: Ot6HaloTopN + Ot6HaloBotN at three points
local FLOOR = 0x97                             -- FF6 overfills the lines from here down on purpose
local OAM = emu.memType.snesSpriteRam

local HALO_AT = H.sym("OT6_HALO_AT") & 0xFFFF
local fight, opening, blobs, want, C = nil, nil, {}, nil, nil

-- ---- declared staging --------------------------------------------------------
local lbp, ibt, ec, ch = H.sym("LoadBattleProp"), H.sym("InitBattleType"), H.sym("ExecCmd@battle_code"), H.sym("CheckHit")
emu.addMemoryCallback(function()
  if not fight then opening = emu.createSavestate() end       -- (the pace's last battle)
end, emu.callbackType.exec, lbp, lbp)
emu.addMemoryCallback(function() if fight then H.writeByte(0x201F, 0) end end, emu.callbackType.exec, ibt, ibt)
emu.addMemoryCallback(function()
  if C then H.writeByte(0x11A4, H.readByte(0x11A4) & 0xEF | 0x20) end                -- (no stamina roll; cannot be dodged)
end, emu.callbackType.exec, ch, ch)
emu.addEventCallback(function()
  if not fight or not H.battleActive() then return end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end
    H.writeWord(0x331C + 2 * s, 0); H.writeWord(0x3330 + 2 * s, 0)                    -- every status is blocked
    if s ~= fight.slot then H.writeByte(0x3219 + 2 * s, 0) end                        -- the others' gauges
  end
  for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 60000) end end
end, emu.eventType.startFrame)

-- ---- what the PPU was given ------------------------------------------------
-- numerals up: the four threads' ($631A), and a hit on many's ($7B3E, $7B3F)
local function numerals()
  local n = 0
  for x = 0, 3 do if H.readByte(0x631A + x) & 0x7F ~= 0 then n = n + 1 end end
  if H.readByte(0x7B3E) ~= 0 then for x = 0, 9 do if H.readByte(0x7B3F + x) & 0x7F ~= 0 then n = n + 1 end end end
  return n
end
-- an enemy's turn begins, no numeral up: the snapshot a case starts from
emu.addMemoryCallback(function()
  local x = emu.getState()["cpu.x"] & 0xFF
  if want and not blobs[want] and x >= 8 and x < 20 and numerals() == 0 then blobs[want] = emu.createSavestate() end
end, emu.callbackType.exec, ec, ec)

-- every sprite; a numeral's are the four threads' own tiles ($C0-$CF) in the numerals' two palettes
local function sprites(slot)
  local S, seen, copies = {}, {}, 0
  for i = 0, 127 do
    local hi = emu.read(512 + (i >> 2), OAM) >> ((i & 3) * 2) & 3
    local o = { x = emu.read(i * 4, OAM) | (hi & 1) << 8, y = emu.read(i * 4 + 1, OAM), w = (hi & 2) ~= 0 and 32 or 16,
                t = emu.read(i * 4 + 2, OAM), a = emu.read(i * 4 + 3, OAM) }
    if o.x >= 256 then o.x = o.x - 512 end
    if i >= 8 and o.y < 0xE0 then
      if (o.t == slot * 4 or o.t == slot * 4 + 2) and (o.a & 15) == (8 | slot * 2) then
        if seen[o.t] then o.copy = true; copies = copies + 1 else seen[o.t] = o end
      elseif o.t >= 0xC0 and o.t < 0xD0 and (o.a & 13) == 8 then o.num = true end
    end
    S[i] = o
  end
  return S, seen[slot * 4], copies
end
local function slivers(o)
  if o.x <= -o.w or o.x >= 256 then return 0 end
  return (math.min(o.x + o.w, 256) - math.max(o.x, 0) + 7) // 8
end

emu.addEventCallback(function()
  local c = C
  if not c or not c.live or c.over or not H.battleActive() then return end
  c.n = c.n + 1
  local S, top, copies = sprites(fight.slot)
  -- everything but the halo and the numerals' heights, to know a still frame by
  local still, nums, heights, on = {}, 0, {}, {}
  for i = 0, 127 do
    local o = S[i]
    if o.y < 0xE0 and not o.copy then
      still[#still + 1] = o.num and string.format("n%d,%d", o.x, o.t) or string.format("%d,%d,%d,%d", o.x, o.y, o.w, i < 8 and i or o.t >> 4)
    end
    if o.num then
      nums = nums + 1
      heights[#heights + 1] = o.y
      -- on the rows of his halo, having been off them?
      on[o.t] = top ~= nil and o.y + 15 >= top.y - 2 and o.y <= top.y + 32
      if on[o.t] and c.on[o.t] == false then c.landed = c.landed + 1 end
    end
  end
  c.on = on
  heights = table.concat(heights, " ")
  local key = table.concat(still, " ") .. (H.readByte(0x57BF) ~= 0 and " busy" or "")
  if key == c.key then c.same = c.same + 1 else c.key, c.same = key, 0 end
  if nums > 0 then
    c.seen, c.idle = c.seen + 1, 0
    if c.phase and c.seen == c.phase then H.writeWord(HALO_AT, 0) end
    c.copied = c.copied + (copies > 0 and 1 or 0)
    c.least = math.min(c.least, copies)
    -- RULE steady
    if c.same >= SETTLE and c.last then
      c.held = c.held + (c.lastHeights ~= heights and 1 or 0)
      if copies ~= c.last then
        c.flicker = c.flicker + 1
        c.flickerAt = c.flickerAt or string.format("frame %d: %d copies, %d the frame before", c.n, copies, c.last)
      end
    end
    -- RULE strip
    for l = 0, FLOOR - 1 do
      local all, ours, count, oursN, num = 0, 0, 0, 0, false
      for i = 0, 127 do
        local o = S[i]
        if ((l - o.y) & 0xFF) < o.w then
          local w = slivers(o)
          if w > 0 then
            all, count = all + w, count + 1
            if o.copy then ours, oursN = ours + w, oursN + 1 end
            num = num or o.num
          end
        end
      end
      if num then
        c.most = math.max(c.most, all)
        if ours > 0 and (all > 34 or count > 32) then
          c.bad = c.bad + 1
          c.badAt = c.badAt or string.format("frame %d, line %d: %d slivers, %d of them the halo's", c.n, l, all, ours)
        end
      end
    end
  elseif c.seen > 0 then c.idle = c.idle + 1 end
  c.last, c.lastHeights = copies, heights
  if c.idle > 12 or c.n > 1500 then c.over = true end
end, emu.eventType.endFrame)

-- ---- the play --------------------------------------------------------------
-- load a snapshot and, before an instruction of it runs, stage it
local function restore(blob, stage)
  local req, ref, done = H.requestLoadState(blob), nil, false
  ref = emu.addMemoryCallback(function()
    if done or not req.done then return end
    done = true
    stage()
    emu.removeMemoryCallback(ref, emu.callbackType.exec, 0, 0xFFFFFF)
  end, emu.callbackType.exec, 0, 0xFFFFFF)
end
local steps = { H.call(H.renderAlways), H.waitFrames(20), H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"), H.waitFrames(10),
  H.paceToEncounter("halonum") }
local function add(s) steps[#steps + 1] = s end
local judged = { bad = 0, flicker = 0, held = 0 }
for _, f in ipairs(FIGHTS) do
  local function his() return H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05 and H.readByte(0x62CA) & 3 == f.slot end
  add(H.call(function()
    C, want, blobs = nil, nil, {}
    restore(opening, function() fight = f; H.writeWord(0x11E0, f.form) end)
  end))
  add(H.waitFrames(60))
  add(H.waitUntil(function() return H.battleActive() and his() end, 4000, f.name .. ": the subject's command window", 1))
  add(H.call(function()
    H.assertEq(H.readWord(0x11E0) & 0x3FF, f.form, "control: " .. f.name .. ": the staged formation")
    H.writeByte(0x3E9C + 2 * f.slot, 3)
  end))
  -- R, a press at a time until all three show: one that falls in a stall of the
  -- battle's loop is not read
  add(H.driveUntil(function() return H.readByte(0x3E9D + 2 * f.slot) == 3 end, 900,
    { H.hold({ "r" }), H.waitFrames(6), H.release(), H.waitFrames(14) }, f.name .. ": three points raised by the pad"))
  add(H.release())
  add(H.waitFrames(12))
  for t = 1, TURNS do
    add(H.call(function()
      H.assertEq(H.readByte(0x3E9D + 2 * f.slot), 3, "control: " .. f.name .. ": three points stay raised")
      want = t
    end))
    add(H.waitUntil(function() return blobs[t] ~= nil end, 6000, f.name .. ": an enemy's turn, with no numeral up", 1))
    add(H.call(function() want = nil end))
    add(H.waitFrames(90))
  end
  for t = 1, TURNS do
    local cases = { table.unpack(CASES) }
    for p = 1, t == 1 and f.phases or 0 do cases[#cases + 1] = { name = "Cure, phase " .. p, cmd = CURE.cmd, id = CURE.id, all = true, phase = p } end
    for _, k in ipairs(cases) do
      local c
      add(H.call(function()
        c = { n = 0, idle = 0, seen = 0, on = {}, same = 0, bad = 0, flicker = 0, held = 0, landed = 0, copied = 0, least = 99, most = 0, phase = k.phase }
        C = c
        restore(blobs[t], function()
          H.writeByte(0xB5, k.cmd); H.writeByte(0xB6, k.id)
          H.writeWord(0xB8, k.all and 0x000F or 1 << f.hit)
          c.live = true
        end)
      end))
      add(H.waitUntil(function() return c.over end, 2000, f.name .. ", " .. k.name .. ": played", 1))
      add(H.call(function()
        C = nil
        H.log(string.format("[halonum] %s (formation %d), turn %d, %s: a numeral up on %d frames, onto the halo's lines from off them %d times; "
          .. "copies on %d of them, %s at least; %d slivers the most on its lines; overfull with the halo's on %d line-frames%s; "
          .. "frames held to the last one's copies while it moved %d, changed on %d%s", f.name, f.form, t, k.name, c.seen, c.landed, c.copied,
          tostring(c.least), c.most, c.bad, c.badAt and " (" .. c.badAt .. ")" or "", c.held, c.flicker, c.flickerAt and " (" .. c.flickerAt .. ")" or ""))
        H.assertEq(c.seen >= 60, true, "control: " .. f.name .. ", " .. k.name .. ": a numeral's whole life was seen")
        H.assertEq(c.landed >= 1, true, "control: " .. f.name .. ", " .. k.name .. ": a numeral bounced onto the halo's lines")
        for _, key in ipairs({ "bad", "flicker", "held" }) do judged[key] = judged[key] + c[key] end
        judged.copied = (judged.copied or 0) + (f.crowd and c.copied or 0)
        judged.badAt = judged.badAt or c.badAt and f.name .. ", " .. k.name .. ", " .. c.badAt
        judged.flickerAt = judged.flickerAt or c.flickerAt and f.name .. ", " .. k.name .. ", " .. c.flickerAt
        if not f.crowd and not k.all then judged.least = math.min(judged.least or 99, c.least) end
      end))
    end
  end
end
add(H.call(function()
  H.assertEq(judged.copied > 0, true, "control: the halo had copies with a numeral up, in a crowded fight")
  H.assertEq(judged.held > 0, true, "control: a numeral moved on frames with nothing else changed")
  H.assertEq(judged.bad, 0, "RULE strip: no line a numeral is on is overfull by the halo (" .. tostring(judged.badAt) .. ")")
  H.assertEq(judged.flicker, 0, "RULE steady: the halo does not change as a numeral bounces (" .. tostring(judged.flickerAt) .. ")")
  H.assertEq(judged.least, WHOLE, "RULE whole: with room for both, every copy stays while a character's numeral is up")
end))
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, steps)
