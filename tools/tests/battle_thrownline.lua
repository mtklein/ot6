-- @suite savestate=kolts_cave
-- battle_thrownline.lua -- an enemy thrown about by an attack takes only its own
-- shield line with it.
--
-- A body an attack throws or carries off its place, hides or fades out has no line
-- there while it is gone (battle_fled).  The line was dropped by giving its place
-- up, and while an attack has bg3 (#590) the lines' own rows are cut out of it by
-- tables laid out from those places: they were laid out again and the lines' other
-- map filled again, a line a frame, and for eight or nine frames in mid-attack no
-- other enemy had a line either (v0.59, #593: Tiger Break, Spiraler).  The line goes
-- blank where it stands now, and its place is given up when the script is over.
--
-- Three enemies of the cave.  The fight is kept as one of them acts, and as TERRA
-- does, and each attack is played from there (DECLARED, tools/state_write_waivers.txt:
-- the command and the attack, $B5/$B6, as battle_fontrestore's; both sides' HP held):
--   Tiger Break and Riot Blade, on one enemy, who is thrown and comes back;
--   Sneeze, on one, and Spiraler, an enemy's own, who do not come back;
--   Zinger, on one, who fades out and comes back before the script is over.
-- Read in the pixels of every frame, from the command to 30 frames after its script:
--   RULE steady: every other enemy's line is there on every frame (not asked of the
--     Zinger, whose end sets the screen back and every line with it);
--   RULE off:    the body's own is gone M.HUD_FOLLOW frames after it left its place
--     (M.hudOffPlace), and until it is back;
--   RULE fade:   (the Zinger) the line is there while a quarter of the body still is, in
--     the pixels of the body's own box, its line's cells left out, against that box once
--     the body is all gone (the amount the script takes off its colours, w7e88c5, has
--     reached its last, 31, and the field has not been lit again).  From the fade's first
--     frame: the body on bg1 (w7e60ab), added to the field ($2131's copy, $8994);
--   RULE back:   one who is still there has its line again when the 30 are over;
--   RULE check:  the screen check is clean (a body seen again is not without a line).
-- Controls: a body left its place, or faded, with the battlefield divided
-- (OT6_RT_ON), and its line went.
-- Mutants (configure.py): lineclose (the place given up at once) red at RULE steady,
-- fadesoon (a fading body's line gone as the fade starts) at RULE fade.
local H = dofile("tools/tests/lib/ot6.lua")
local CASES = {
  { name = "Tiger Break", side = "party", id = 0xF5 },
  { name = "Riot Blade", side = "party", id = 0xF0 },
  { name = "Sneeze", side = "party", id = 0xCB },
  { name = "Spiraler", side = "enemy", id = 0x63 },
  { name = "Zinger", side = "party", id = 0xDA, fades = true },
}
local TAIL = 30
local hold, want, blobs, C = false, nil, {}, nil
-- the Zinger's body, as battle_fled reads an escape's
local SEEN = 48
local function boxPixels(b, buf, w)
  local t = {}
  for y = b[2], math.min(b[2] + b[4], 150) - 1 do
    for x = b[1], math.min(b[1] + b[3], 248) - 1 do t[#t + 1] = buf[y * w + x + 1] or 0 end
  end
  return t
end
local function bodySeen(b, pic, empty, at)
  local i, n = 0, 0
  for y = b[2], math.min(b[2] + b[4], 150) - 1 do
    for x = b[1], math.min(b[1] + b[3], 248) - 1 do
      i = i + 1
      if not (at and y >= at[2] - 8 and y < at[2] + 10 and x >= at[1] - 16) then
        local p, q = pic[i], empty[i]
        if math.abs((p >> 16 & 255) - (q >> 16 & 255)) >= SEEN or math.abs((p >> 8 & 255) - (q >> 8 & 255)) >= SEEN
            or math.abs((p & 255) - (q & 255)) >= SEEN then n = n + 1 end
      end
    end
  end
  return n
end
emu.addEventCallback(function()
  if C then H.requestRender() end
  if not hold or not H.battleActive() then return end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999); H.writeWord(0x3C08 + 2 * s, 500) end end
end, emu.eventType.startFrame)
local ec = H.sym("ExecCmd@battle_code")
emu.addMemoryCallback(function()
  if not want or blobs[want] then return end
  local x, c = emu.getState()["cpu.x"] & 0xFF, H.readByte(0xB5)
  if want == "enemy" and x >= 8 and x < 20 and c == 0 or want == "party" and x < 8 and c == 2 then blobs[want] = emu.createSavestate() end
end, emu.callbackType.exec, ec, ec)

emu.addEventCallback(function()
  if not C or not C.live then return end
  C.n = C.n + 1
  local busy = H.readByte(0x57BF) ~= 0
  if busy then C.busy = C.n; C.idle = 0 elseif C.busy then C.idle = C.idle + 1 end
  if (C.idle or 0) > TAIL or C.n > 1500 then C.over = true end
  if not H.battleActive() then return end
  local shown = H.hudBodies()
  if not C.mask then
    C.mask, C.rest = shown, {}
    for k = 0, 5 do if shown >> k & 1 == 1 then C.rest[k] = { H.hudSpriteAt(k) } end end
  end
  if not H.frameDrawn() then return end
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  local f = { n = C.n, up = {}, off = {}, on = H.readByte(H.HUD_RT_ON) ~= 0, busy = busy, shown = shown }
  C.f[#C.f + 1] = f
  for k = 0, 5 do
    if C.mask >> k & 1 == 1 then
      local y, x = H.hudSpriteAt(k)
      local function s8(v) v = v & 0xFF; return v > 127 and v - 256 or v end
      f.off[k] = shown >> k & 1 == 0 or math.abs(s8(y - C.rest[k][1])) > 10 or math.abs(s8(x - C.rest[k][2])) > 18
      -- the line's lead at the place it last had, light on dark (an effect tints it)
      local a, lead = H.hudAt(k), H.readWord(H.HUD_LEADS + 2 * k)
      if a ~= 0 and lead & 0xFF ~= 0xFF then C.at[k] = { ((a - 1) & 31) * 8, (((a - 0x5400) >> 5) & 31) * 8 + 6, lead } end
      local p, n, on = C.at[k], 0, 0
      if p then
        for _, q in ipairs(H.hudTemplate(p[3])) do
          local px, want2 = buf[(p[2] + q[2]) * w + p[1] + q[1] + 1] or 0, q[3]
          n = n + 1
          if (px >> 16 & 255) >= (want2 >> 16 & 255) - 8 and (px >> 8 & 255) >= (want2 >> 8 & 255) - 8 and (px & 255) >= (want2 & 255) - 8
              and ((want2 >> 8 & 255) > 80 or (px >> 8 & 255) < 170) then on = on + 1 end
        end
      end
      f.up[k] = n > 0 and on == n
      if C.fades then
        C.box = C.box or {}
        C.box[k] = C.box[k] or { H.readByte(0x80C3 + 2 * k), H.readByte(0x80CF + 2 * k), H.readByte(0x812F + 2 * k) * 8, H.readByte(0x8130 + 2 * k) * 8 }
        f.pic, f.fading, f.taken = f.pic or {}, f.fading or {}, H.readByte(0x88C5)
        f.fading[k] = H.readByte(0x60AB) >> k & 1 == 0 and H.readWord(0x8994) & 0xC102 == 0x0102
        f.pic[k] = boxPixels(C.box[k], buf, w)
      end
    end
  end
end, emu.eventType.endFrame)

local function keep(side, plan)
  return H.seqStep({
    H.call(function() want = side end),
    H.lazy(function()
      local function kept() return blobs[side] ~= nil end
      return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = 20000, untilPlanDone = true, planDone = kept, giveUp = kept })
    end),
  })
end
local steps = { H.call(H.renderAlways), H.waitFrames(20), H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10),
  H.call(function() H.hudScreenWatch() end), H.paceToEncounter("thrownline", 0),
  H.waitUntil(function() return H.battleActive() and H.fieldHudPresent() end, 3000, "the cave's enemies", 5),
  H.call(function() hold = true end), keep("enemy", {}), keep("party", { { who = 0x00, cmd = 0x02, spell = 0x00, boost = 0 } }) }
local function add(s) steps[#steps + 1] = s end
for _, c in ipairs(CASES) do
  local bad0
  add(H.call(function()
    H.setPad({})
    c.n, c.at, c.f = 0, {}, {}
    C, bad0 = c, H.hudScreen.bad
    local ref, done = nil, false
    local req = H.requestLoadState(blobs[c.side])
    ref = emu.addMemoryCallback(function()
      if done or not req.done then return end
      done = true
      H.writeByte(0xB5, 0x02); H.writeByte(0xB6, c.id)
      for m = 0, 5 do if H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 9999) end end
      c.live = true
      emu.removeMemoryCallback(ref, emu.callbackType.exec, 0, 0xFFFFFF)
    end, emu.callbackType.exec, 0, 0xFFFFFF)
  end))
  add(H.waitUntil(function() return c.over end, 2000, c.name .. ": played", 1))
  add(H.call(function()
    C = nil
    -- whose body: the first whose line goes while the script runs and the field is divided, and stays gone longest
    local body, most = nil, 0
    local others = {}
    local first, last = c.f[1], c.f[#c.f]
    for k = 0, 5 do
      if c.mask >> k & 1 == 1 then
        local out, divided = 0, false
        for _, f in ipairs(c.f) do if not f.up[k] then out = out + 1; divided = divided or f.on end end
        if out > most and divided then body, most = k, out end
        others[k] = out
      end
    end
    H.assertEq(body ~= nil and others[body] ~= nil, true, "control: " .. c.name .. ": a body's line went while the field was divided")
    local away, gone, late, missing, went = 0, 0, 0, 0, nil
    for _, f in ipairs(c.f) do
      if f.off[body] then gone = gone + 1; away = away + 1; if gone > H.HUD_FOLLOW and f.up[body] then late = late + 1 end else gone = 0 end
      if not f.up[body] and not went and f.n > 3 then went = f.n end
      for k, up in pairs(f.up) do if k ~= body and not up and f.n > 3 then missing = missing + 1 end end
    end
    others[body] = nil
    H.log(string.format("[thrownline] %s: enemy %d of mask $%02X was off its place or hidden on %d of %d frames; its line went at frame %s and was out on "
      .. "%d; up while it was away %d; the others' lines out on %d line-frames; the screen check: %d", c.name, body, c.mask, away, c.n,
      tostring(went), most, late, missing, H.hudScreen.bad - bad0))
    H.assertEq(c.fades or away > 5, true, "control: " .. c.name .. ": the body was away")
    H.assertEq(next(others) ~= nil and first ~= nil, true, "control: " .. c.name .. ": another enemy stood")
    if not c.fades then
      H.assertEq(missing, 0, "RULE steady: " .. c.name .. ": no other enemy's line is gone on any frame")
    end
    H.assertEq(late, 0, "RULE off: " .. c.name .. ": no line stands where the thrown body was")
    if c.fades then
      local empty, full, short, seen = nil, nil, 0, {}
      for _, f in ipairs(c.f) do if not empty and f.fading[body] and f.taken == 31 then empty = f.pic[body] end end
      H.assertEq(empty ~= nil, true, "control: " .. c.name .. ": the body faded out")
      for _, f in ipairs(c.f) do
        if f.fading[body] and f.taken >= 1 and f.taken < 31 then
          local n = bodySeen(c.box[body], f.pic[body], empty, c.at[body])
          full = full or n
          if n * 4 > full and not f.up[body] then short = short + 1 end
          seen[#seen + 1] = n .. (f.up[body] and "+" or "-")
        end
      end
      H.log(string.format("[thrownline] %s: the body's pixels from the fade's first frame (+ its line up): %s", c.name, table.concat(seen, " ")))
      H.assertEq((full or 0) >= 40, true, "control: " .. c.name .. ": the body was seen as the fade began")
      H.assertEq(short, 0, "RULE fade: " .. c.name .. ": the line is there while a quarter of the body is")
    end
    if last.shown >> body & 1 == 1 then H.assertEq(last.up[body], true, "RULE back: " .. c.name .. ": its line is back") end
    H.assertEq(H.hudScreen.bad - bad0, 0, "RULE check: " .. c.name .. ": the screen check is clean")
    c.f = nil
  end))
end
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, steps)
