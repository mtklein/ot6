-- @suite savestate=wob_esper_mtn_hunt
-- battle_condemnglow.lua -- a Condemned count stays readable while its
-- character glows with raised Boost Points.
--
-- The count is drawn into the character's own body tiles, over the head, in
-- the body's palette, so its outline took the boost glow's colour: near-white
-- digits ringed in bright yellow (v0.57's audit, Nerapa).  While a boost is
-- pending the digits' outline is drawn in the palette's dark colour 3
-- (Ot6CondemnDigit); with none, in vanilla's colour 1.
--
-- From wob_esper_mtn_hunt into whatever the mountain deals; the first window
-- that opens is the subject's.  DECLARED (tools/state_write_waivers.txt): the
-- subject Condemned (status 2 bit 0 and its count, $3B05, as StartCondemn
-- writes it, held at 47, every tick of it put back) and its bank at 3; none of the statuses whose colour vanilla
-- draws in the outline (UpdateStatusOutlineColor: Reflect, Safe, Shell, Stop, Haste,
-- Slow), so with nothing raised the outline is the plain one (v0.59's replay Hasted
-- STRAGO, and vanilla's Haste outline was there: build/attempts/wt/v059-rc/xfer/);
-- the party's HP topped up; and the
-- subject's Fight, once chosen, held waiting.  From a snapshot at the window,
-- for one, two, three and no points: R by the pad, then Fight by the menu.
-- Read in the pixels on 48 drawn frames after the command is chosen, when the
-- turn's pointer, which covers the count, is another's: the count's two 8x8
-- digits over the body (its sprite's place from OAM), pixel by pixel against
-- the battle's own numeral tiles ($7F:BE00, 32 bytes a digit).  Only the
-- digits' own pixels are judged: what shows through a clear one is the halo or
-- the field behind it.
--   RULE digits: none of the outline's or the fill's pixels has one of the
--     glow's colours;
--   RULE shape: every pixel of the digits' fill is near-white and none of
--     their outline's is, so the count can be read;
--   RULE plain: with nothing raised the outline is vanilla's;
--   controls: the digits' tiles have a fill and an outline; the glow on the
--     body below them.
--     and the count's own ticks, each put back.
-- Mutants (configure.py): condemnglow (the mask gone) red at RULE digits,
-- condemnhigh (the count drawn one high) red at RULE shape.
local H = dofile("tools/tests/lib/ot6.lua")
local COUNT = 47
local seat, HOLD, R, WAIT = nil, false, nil, false
local function rgb(bgr)
  local function f(v) return (v << 3) | (v >> 2) end
  return (f(bgr & 31) << 16) | (f((bgr >> 5) & 31) << 8) | f((bgr >> 10) & 31)
end
local GLOW, PLAIN = {}, nil
do
  local t = H.sym("Ot6AuraOutline") & 0x3FFFFF
  PLAIN = rgb(H.readRomWord(t))                 -- the table's first is the plain outline
  for i = 1, 14 do GLOW[rgb(H.readRomWord(t + 2 * i))] = true end
end
-- the digits' fill: colour 2 of every character's palette (31,31,27), which
-- two and three points brighten a little
local function bright(p) return (p >> 16) >= 0xF8 and ((p >> 8) & 0xFF) >= 0xF8 and (p & 0xFF) >= 0xD8 end

-- the count's shape: colour 1 (outline) and 2 (fill) at [row * 16 + column],
-- from the numeral tiles; the count shown is one less than $202A (DrawCondemnNum)
local function shape(n)
  local t, fill, outline = {}, 0, 0
  for k, d in ipairs({ (n - 1) // 10, (n - 1) % 10 }) do
    for r = 0, 7 do
      local a = 0x1BE00 + 32 * d + 2 * r
      local p0, p1 = emu.read(a, emu.memType.snesWorkRam), emu.read(a + 1, emu.memType.snesWorkRam)
      local p2, p3 = emu.read(a + 16, emu.memType.snesWorkRam), emu.read(a + 17, emu.memType.snesWorkRam)
      for c = 0, 7 do
        local b = 7 - c
        local v = ((p0 >> b) & 1) | ((p1 >> b) & 1) << 1 | ((p2 >> b) & 1) << 2 | ((p3 >> b) & 1) << 3
        assert(v <= 2, "a numeral tile holds a colour past the fill: " .. v)
        if v ~= 0 then t[r * 16 + (k - 1) * 8 + c] = v end
        if v == 2 then fill = fill + 1 elseif v == 1 then outline = outline + 1 end
      end
    end
  end
  return t, fill, outline
end

local function holdCount() H.writeByte(0x3B05 + seat * 2, COUNT) end
-- The count still ticks (DecCounters), and a tick put back only on the next
-- frame can be copied to $202A meanwhile and its digit drawn: a true "45",
-- which then stands until the digits' next turn (16 ticks of the loop) and the
-- body's (8 frames), up to 27 frames in all.  So it is put back as the tick's
-- own store returns, before anything reads it (build/attempts/wt/v060-display/condemn/).
local ticks = 0
do
  local at, found = H.sym("DecCounters") & 0x3FFFFF, {}
  for i = 0, 200 do
    if H.readRomByte(at + i) == 0x9D and H.readRomWord(at + i + 1) == 0x3B05 then found[#found + 1] = i + 3 end
  end
  assert(#found == 1, "DecCounters' one store to $3B05: found " .. #found)
  local pc = H.sym("DecCounters") + found[1]
  emu.addMemoryCallback(function()
    if HOLD and emu.getState()["cpu.x"] & 0xFF == seat * 2 then ticks = ticks + 1; holdCount() end
  end, emu.callbackType.exec, pc, pc)
end
local shown, since = nil, 0         -- $202A, and for how many frames it has stood
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: Condemned, its count held; the party lasts; the Fight waits
  H.writeByte(0x3EE5 + seat * 2, H.readByte(0x3EE5 + seat * 2) | 0x01)
  holdCount()
  if H.readByte(0x3EF8 + seat * 2) & 0xFC ~= 0 then H.writeByte(0x3EF8 + seat * 2, H.readByte(0x3EF8 + seat * 2) & 0x03) end
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
  end
  if WAIT then H.writeByte(0x3AB5 + seat * 2, 0) end
  if R then H.requestRender() end
end, emu.eventType.startFrame)
-- the subject's body: its top sprite's place (DrawCharSprite's tile and palette)
local function body()
  local oam = emu.memType.snesSpriteRam
  for i = 8, 127 do
    local attr = emu.read(i * 4 + 3, oam)
    if emu.read(i * 4 + 2, oam) == seat * 4 and (attr & 0x0F) == (8 | seat * 2) then
      return emu.read(i * 4, oam), emu.read(i * 4 + 1, oam)
    end
  end
end
emu.addEventCallback(function()
  if not seat or not H.battleActive() then return end
  local n = H.readByte(0x202A + seat)
  if n ~= shown then shown, since = n, 0 else since = since + 1 end
  if not R or not H.frameDrawn() or R.n >= 48 then return end
  -- (an attack's picture is not judged, nor the pointer over the subject, nor
  -- a count not yet drawn anew: the digits are, every 16 frames)
  if H.readByte(0x57BF) ~= 0 or H.readByte(0x62BF) ~= 0 or shown == 0 or since < 24 then return end
  if H.readByte(0x7BCA) ~= 0 and (H.readByte(0x62CA) & 3) == seat then return end
  local x, y = body()
  if not x or y >= 0x90 then return end
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  local want, fills, outlines = shape(shown)
  R.fills, R.outlines = math.min(R.fills, fills), math.min(R.outlines, outlines)
  local glow, dim, lit, odd, below = 0, 0, 0, 0, 0
  for r = 0, 23 do
    for c = 0, 15 do
      local p = buf[(y + H.HUD_SPRITE_DY + r) * w + x + c + 1] & 0xFFFFFF
      local v = r < 8 and want[r * 16 + c]
      if v then
        if GLOW[p] then glow = glow + 1 end
        if v == 2 and not bright(p) then dim = dim + 1 end
        if v == 1 and bright(p) then lit = lit + 1 end
        if v == 1 and p ~= PLAIN then odd = odd + 1 end
      elseif r >= 8 and GLOW[p] then below = below + 1 end
    end
  end
  R.n = R.n + 1
  R.glow, R.dim, R.lit, R.odd = R.glow + glow, R.dim + dim, R.lit + lit, R.odd + odd
  if below > 0 then R.below = R.below + 1 end
end, emu.eventType.endFrame)

local snap
local steps = {
  H.waitFrames(20),
  H.loadState("build/states/wob_esper_mtn_hunt.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("condemnglow", 0),
  H.waitUntil(function() return H.readByte(0x7BCA) ~= 0 and H.readByte(0x7BC2) == 0x05 end, 3000,
    "the first command window", 1),
  H.call(function()
    seat = H.readByte(0x62CA) & 3
    HOLD = true
    H.writeByte(0x3E9C + seat * 2, 3)
  end),
  H.waitUntil(function() return H.readByte(0x202A + seat) ~= 0 end, 600, "the count is up", 1),
  H.waitFrames(40),
  H.call(function()
    H.assertEq(H.readByte(0x7BCA) ~= 0 and (H.readByte(0x62CA) & 3) == seat and H.readByte(0x7BC2) == 0x05, true,
      "control: the subject's command window is open")
    snap = H.requestSaveState()
  end),
  H.waitFrames(3),
}
local function add(s) steps[#steps + 1] = s end
for i, n in ipairs({ 1, 2, 3, 0 }) do
  local name = n == 0 and "none raised" or n .. " raised"
  if i > 1 then
    add(H.call(function() H.setPad({}); WAIT = false; H.requestLoadState(snap.blob) end))
    add(H.waitFrames(6))
  end
  for _ = 1, n do
    add(H.call(function() H.setPad({ r = true }) end)); add(H.waitFrames(5))
    add(H.call(function() H.setPad({}) end)); add(H.waitFrames(12))
  end
  add(H.call(function()
    H.assertEq(H.readByte(0x3E9D + seat * 2), n, "control: " .. name .. " by the pad")
    WAIT = true
  end))
  add(H.driveUntil(function() return H.readByte(0x32CC + seat * 2) ~= 0xFF end, 400,
    { H.hold({ "a" }), H.waitFrames(5), H.release(), H.waitFrames(16) }, name .. ": the Fight is in the command list"))
  add(H.release())
  add(H.waitFrames(20))
  add(H.call(function() R = { n = 0, glow = 0, dim = 0, lit = 0, odd = 0, below = 0, fills = 999, outlines = 999 } end))
  add(H.waitUntil(function() return R.n >= 48 end, 6000, name .. ": 48 quiet frames read after the command", 1))
  add(H.call(function()
    H.log(string.format("[condemnglow] %s (seat %d, the count reads %d, raised %d): %d frames; the digits have %d fill and "
      .. "%d outline pixels at least; of them glow-coloured %d, fill not near-white %d, outline near-white %d, outline not "
      .. "vanilla's %d (sums over the frames); the glow on the body on %d frames", name, seat, shown - 1,
      H.readByte(0x3E9D + seat * 2), R.n, R.fills, R.outlines, R.glow, R.dim, R.lit, R.odd, R.below))
    H.screenshot("condemnglow_" .. name:gsub(" ", "_"))
    H.assertEq(R.fills >= 12 and R.outlines >= 12, true, "control: " .. name .. ": the digits' tiles have a fill and an outline")
    H.assertEq(H.readByte(0x3E9D + seat * 2), n, "control: " .. name .. ": still, the Fight waiting")
    if n > 0 then H.assertEq(R.below > 0, true, "control: the body glows at " .. n) end
    H.assertEq(R.glow, 0, "RULE digits: none of the glow's colours in the count's digits with " .. name)
    H.assertEq(string.format("%d dim, %d lit", R.dim, R.lit), "0 dim, 0 lit", "RULE shape: the count's fill is near-white "
      .. "and its outline is not, pixel for pixel, with " .. name)
    if n == 0 then H.assertEq(R.odd, 0, "RULE plain: the count's outline is vanilla's with nothing raised") end
    R = nil
  end))
  add(H.waitFrames(2))
end
add(H.call(function()
  H.assertEq(ticks > 0, true, string.format("control: the count ticked while it was held, and each tick was put back (%d)", ticks))
end))
H.run({ maxFrames = 60000 }, steps)
