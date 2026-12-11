-- @suite savestate=kolts_cave
-- battle_fled.lua -- an enemy's shield line goes with its body, however it leaves.
--
-- An enemy that runs away is hidden by its own animation (AnimCmd_e1 clears its bit
-- of w7e61ab) some twenty frames before the battle drops it from the "shown" mask,
-- $201e, which is what the lines went by.  v0.57 hid every line for the length of an
-- animation; with the lines up (#590) a Doberman's stood on the bare ground after it
-- had gone.  The sprites are drawn by both masks, and so is a line now.  The screen
-- check (M.hudScreenCheck) took $201e for the body too, and never saw it.
-- An Escape fades its enemy out first, and clears that bit a dozen frames after the
-- last of the body can be seen: the line stood there through v0.59, and no check that
-- asks the masks could see it.  So this suite asks the picture where the body is.
--
-- Three enemies of the cave.  The fight is kept as one of them acts, and as TERRA
-- does, and each way out is played from there (DECLARED, tools/state_write_waivers.txt:
-- the command and the attack, $B5/$B6, as battle_fontrestore's; the party's HP held;
-- and the enemies' immunities off and the hit made sure, for the spells):
--   Escape, the enemy's own; Sneeze, on one enemy; X-Zone, on one; and a Fire that
--   kills (its HP at 1), for which nothing changes.
-- Read in the pixels of every frame, from the command to the end of its script:
--   RULE line:  no line's lead stands where a body was, past M.HUD_FOLLOW frames after
--     the frame it was last drawn (both masks);
--   RULE bare:  no line's lead stands M.HUD_FOLLOW frames after the last frame with a
--     twentieth of the body's pixels left;
--   RULE fade:  (the Escape) the line is there while a quarter of them are;
--   RULE check: the screen check is clean, and it saw the body go;
--   RULE rest:  the other enemies' lines are back within 30 frames.
--   A fade adds the body to the field behind it, so against the cave's bright sky it
--   cannot be seen from the fade's first frame, whatever the line does: there RULE bare
--   asks that the line goes as far into the fade as it does over ordinary ground (the
--   fade's first frame is the game's own: the body on bg1, w7e60ab, added to the field,
--   $8994; where the body is, and whether a line stands there, is read in the pixels).  Two
--   of the enemies escape, so one of them at least has ordinary ground behind it
--   (half its pixels or more on a field no brighter than 159 of 255).
-- Controls: the body went; its line was up while it stood; an escape over ordinary
--   ground was judged.
-- Mutants (configure.py): fledline ($201e alone) red at RULE line on the Escape,
-- fadeline (a faded body keeps its line) at RULE bare, fadesoon (a line gone as the
-- fade starts) at RULE fade.
local H = dofile("tools/tests/lib/ot6.lua")
local CASES = {
  { name = "Escape", side = "enemy", id = 0xC2, fades = true },
  { name = "Escape, another's", side = "other", id = 0xC2, fades = true },
  { name = "Sneeze", side = "party", id = 0xCB, sure = true },
  { name = "X-Zone", side = "party", id = 0x12, sure = true },
  { name = "a kill", side = "party", id = 0x00, kill = true },
}
local hold, want, blobs, C = false, nil, {}, nil
local actor, ground, sky = nil, nil, {}       -- whose moment was kept first; the escapes' frames into the fade
-- The body itself, in the pixels of its own box (its line's cells left out): what is
-- there on each frame, against the same box at the case's end, when it has gone.  A
-- pixel shows the body when one of its channels is 48 of 255 or more off the field's.
local SEEN = 48
local function boxOf(k)
  local x, y = H.readByte(0x80C3 + 2 * k), H.readByte(0x80CF + 2 * k)
  return { x, y, H.readByte(0x812F + 2 * k) * 8, H.readByte(0x8130 + 2 * k) * 8 }
end
local function boxPixels(b, buf, w)
  local t = {}
  for y = b[2], math.min(b[2] + b[4], 150) - 1 do
    for x = b[1], math.min(b[1] + b[3], 248) - 1 do t[#t + 1] = buf[y * w + x + 1] or 0 end
  end
  return t
end
local function bodySeen(c, pic, last, at)
  local b, i, n = c.box[c.gone], 0, 0
  for y = b[2], math.min(b[2] + b[4], 150) - 1 do
    for x = b[1], math.min(b[1] + b[3], 248) - 1 do
      i = i + 1
      if not (at and y >= at[2] - 8 and y < at[2] + 10 and x >= at[1] - 16) then
        local p, q = pic[i], last[i]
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
  if (want == "enemy" or want == "other" and x ~= actor) and x >= 8 and x < 20 and c == 0 or want == "party" and x < 8 and c == 2 then
    blobs[want] = emu.createSavestate()
    actor = actor or x
  end
end, emu.callbackType.exec, ec, ec)
-- (DECLARED: the spells of the cases marked sure cannot miss, the record's own bits for that: X-Zone's stamina roll off
-- ($11A4 bit 4) and "can't dodge" on (bit 5).  On v0.58's replay it missed: build/attempts/wt/v058-rc/repairs/fled_red.log)
local ch = H.sym("CheckHit")
emu.addMemoryCallback(function()
  if C and C.live and C.sure then H.writeByte(0x11A4, H.readByte(0x11A4) & 0xEF | 0x20) end
end, emu.callbackType.exec, ch, ch)
local function drawn() return H.readByte(0x201E) & H.readByte(0x61AB) end

emu.addEventCallback(function()
  if not C or not C.live then return end
  C.n = C.n + 1
  if H.readByte(0x57BF) ~= 0 then C.busy = true; C.idle = 0 elseif C.busy then C.idle = (C.idle or 0) + 1 end
  if (C.idle or 0) > 60 or C.n > 1500 then C.over = true end
  local mask = H.battleActive() and drawn() or 0
  if not C.mask then
    C.mask = mask
    C.at, C.box, C.pics = {}, {}, {}
    for k = 0, 5 do if mask >> k & 1 == 1 then C.box[k] = boxOf(k) end end
  end
  if not H.frameDrawn() or not H.battleActive() then return end
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  local pic = { n = C.n, up = {}, fading = {} }
  C.pics[#C.pics + 1] = pic
  for k = 0, 5 do
    if C.mask >> k & 1 == 1 then
      pic[k] = boxPixels(C.box[k], buf, w)
      -- its sprite off and bg1, where it is now, added to the field (w7e60ab; $2131's copy, $8994)
      pic.fading[k] = H.readByte(0x60AB) >> k & 1 == 0 and H.readWord(0x8994) & 0xC102 == 0x0102
      local here = mask >> k & 1 == 1
      if not here and not C.gone then C.gone, C.goneF = k, C.n end
      -- the line's lead at the place it last had, light on dark (an effect tints it)
      local a = H.hudAt(k)
      if a ~= 0 then C.at[k] = { ((a - 1) & 31) * 8, (((a - 0x5400) >> 5) & 31) * 8 + 6, H.readWord(H.HUD_LEADS + 2 * k) } end
      local p, n, on = C.at[k], 0, 0
      if p then
        for _, q in ipairs(H.hudTemplate(p[3])) do
          local px = buf[(p[2] + q[2]) * w + p[1] + q[1] + 1] or 0
          local want2 = q[3]
          n = n + 1
          if (px >> 16 & 255) >= (want2 >> 16 & 255) - 8 and (px >> 8 & 255) >= (want2 >> 8 & 255) - 8 and (px & 255) >= (want2 & 255) - 8
              and ((want2 >> 8 & 255) > 80 or (px >> 8 & 255) < 170) then on = on + 1 end
        end
      end
      local up = n > 0 and on == n
      pic.up[k] = up
      if k == C.gone then
        if up and C.n > C.goneF + H.HUD_FOLLOW then C.left = C.left + 1; C.leftF = C.leftF or C.n - C.goneF end
      elseif here then
        if not C.gone and up then C.was[k] = true end
        if C.gone and C.was[k] then
          C.out[k] = up and 0 or (C.out[k] or 0) + 1
          C.worst = math.max(C.worst, C.out[k])
        end
      end
    end
  end
  if C.gone and C.n == C.goneF + 12 then H.screenshot("fled_" .. C.name:gsub("%W", "")) end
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
  H.call(function() H.hudScreenWatch() end), H.paceToEncounter("fled", 0),
  H.waitUntil(function() return H.battleActive() and H.fieldHudPresent() end, 3000, "the cave's enemies", 5),
  H.call(function() hold = true end), keep("enemy", {}), keep("other", {}), keep("party", { { who = 0x00, cmd = 0x02, spell = 0x00, boost = 0 } }) }
local function add(s) steps[#steps + 1] = s end
for _, c in ipairs(CASES) do
  local bad0
  add(H.call(function()
    H.setPad({})
    for k, v in pairs({ n = 0, left = 0, worst = 0 }) do c[k] = v end
    c.was, c.out, c.at = {}, {}, {}
    C, bad0 = c, H.hudScreen.bad
    local ref, done = nil, false
    local req = H.requestLoadState(blobs[c.side])
    ref = emu.addMemoryCallback(function()
      if done or not req.done then return end
      done = true
      H.writeByte(0xB5, 0x02); H.writeByte(0xB6, c.id)
      for m = 0, 5 do
        if c.sure then
          H.writeWord(0x331C + 8 + 2 * m, 0xFFFF)           -- no status is blocked
          H.writeByte(0x3AA1 + 8 + 2 * m, H.readByte(0x3AA1 + 8 + 2 * m) & 0xFB)      -- nor instant death
        end
        if c.kill and H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 1) end
      end
      c.live = true
      emu.removeMemoryCallback(ref, emu.callbackType.exec, 0, 0xFFFFFF)
    end, emu.callbackType.exec, 0, 0xFFFFFF)
  end))
  add(H.waitUntil(function() return c.over end, 2000, c.name .. ": played", 1))
  add(H.call(function()
    C = nil
    H.log(string.format("[fled] %s: enemy %s's body went at frame %s of %d; its line stood after it on %d frames%s; another's was out %d at most; "
      .. "the screen check: %d", c.name, tostring(c.gone), tostring(c.goneF), c.n, c.left, c.leftF and " (from " .. c.leftF .. " after)" or "", c.worst,
      H.hudScreen.bad - bad0))
    H.assertEq(c.gone ~= nil, true, "control: " .. c.name .. ": a body went")
    -- the body as the player sees it
    local last, full, unseen, bare, short = c.pics[#c.pics][c.gone], nil, 0, 0, 0
    for _, p in ipairs(c.pics) do
      p.seen = bodySeen(c, p[c.gone], last, c.at[c.gone])
      if p.up[c.gone] then full = full or p.seen end
      if full and p.seen * 20 > full then unseen = p.n end        -- the last frame with a twentieth of it
    end
    -- over ordinary ground, or the sky?  and the line, from the fade's first frame
    local lit, dark = 0, 0
    for i, v in ipairs(c.pics[1][c.gone]) do
      local q = last[i]
      local r, g, b = q >> 16 & 255, q >> 8 & 255, q & 255
      if math.max(math.abs((v >> 16 & 255) - r), math.abs((v >> 8 & 255) - g), math.abs((v & 255) - b)) >= SEEN then
        if math.max(r, g, b) <= 159 then dark = dark + 1 else lit = lit + 1 end
      end
    end
    local open = c.fades and lit > dark
    local start, went                                           -- (the fade's first frame, as the game has it)
    for _, p in ipairs(c.pics) do if not start and p.fading[c.gone] then start = p.n end end
    for _, p in ipairs(c.pics) do if start and p.n >= start and not went and not p.up[c.gone] then went = p.n - start end end
    local trail = {}
    for _, p in ipairs(c.pics) do
      if p.n > unseen + H.HUD_FOLLOW and p.up[c.gone] then bare = bare + 1 end
      if c.fades and full and p.n < unseen and p.seen * 4 > full and not p.up[c.gone] then short = short + 1 end
      if p.n >= unseen - 30 and p.n <= unseen + 20 then trail[#trail + 1] = p.seen .. (p.up[c.gone] and "+" or "-") end
    end
    H.log(string.format("[fled] %s: %d pixels of the body at first, the last twentieth of them seen at frame %d; its line on the "
      .. "bare field on %d frames past %d; down with a quarter of the body still there on %d; seen by frame (+ the line up) from %d: %s",
      c.name, full or 0, unseen, bare, H.HUD_FOLLOW, short, unseen - 30, table.concat(trail, " ")))
    if c.fades then H.assertEq(start ~= nil, true, "control: " .. c.name .. ": the body was put on bg1 and added to the field") end
    if c.fades then H.log(string.format("[fled] %s: %d of its pixels on ordinary ground, %d on a bright field; the fade begins at frame %s, its line is "
      .. "gone %s frames on", c.name, dark, lit, tostring(start), tostring(went))) end
    c.pics = nil
    H.assertEq(c.left, 0, "RULE line: " .. c.name .. ": no line is left where the body was")
    H.assertEq(H.hudScreen.bad - bad0, 0, "RULE check: " .. c.name .. ": the screen check is clean")
    H.assertEq(c.worst <= 30, true, string.format("RULE rest: %s: the others' lines are back within 30 frames (%d)", c.name, c.worst))
    H.assertEq((full or 0) >= 100, true, "control: " .. c.name .. ": the body was seen, its line up")
    if open then sky[#sky + 1] = { c.name, went }
    else H.assertEq(bare, 0, "RULE bare: " .. c.name .. ": no line stands where the body is no longer seen") end
    if c.fades and not open then ground = went end
    H.assertEq(short, 0, "RULE fade: " .. c.name .. ": the line is there while a quarter of the body is")
  end))
end
add(H.call(function()
  H.assertEq(ground ~= nil, true, "control: an enemy over ordinary ground escaped")
  for _, e in ipairs(sky) do
    H.assertEq(e[2] ~= nil and math.abs(e[2] - ground) <= H.HUD_FOLLOW, true, string.format("RULE bare: %s, before a bright field: its line goes %s "
      .. "frames into the fade, over ground %d", e[1], tostring(e[2]), ground))
  end
end))
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, steps)
