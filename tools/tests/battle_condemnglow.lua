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
-- writes it, held at 47) and its bank at 3; then R, by the pad, to one, two
-- and three points.  Read in the pixels, in the digits' 16x8 box over the
-- body (its sprite's place from OAM), on 48 drawn frames at each boost, from
-- 20 frames after the R (the digits are drawn anew every 16):
--   RULE digits: no pixel of the box has one of the glow's colours;
--   controls: the digits there (their near-white fill, 12 pixels or more on
--     every frame); the glow on the body below them;
--   RULE plain: with nothing raised again, the outline is vanilla's.
-- Mutant condemnglow (configure.py: the mask gone) red at RULE digits.
local H = dofile("tools/tests/lib/ot6.lua")
local COUNT = 47
local seat, HOLD, R = nil, false, nil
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

emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: Condemned, its count held; the party lasts
  H.writeByte(0x3EE5 + seat * 2, H.readByte(0x3EE5 + seat * 2) | 0x01)
  H.writeByte(0x3B05 + seat * 2, COUNT)
  for s = 0, 3 do
    if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2)) end
  end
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
  if not R or not H.battleActive() or not H.frameDrawn() or R.n >= 48 then return end
  -- (an attack's picture is not judged: quiet frames only)
  if H.readByte(0x57BF) ~= 0 or H.readByte(0x62BF) ~= 0 then return end
  local x, y = body()
  if not x or y >= 0x90 then return end
  local buf, w = emu.getScreenBuffer(), emu.getScreenSize().width
  local glow, fill, plain, below = 0, 0, 0, 0
  for r = 0, 23 do
    for c = 0, 15 do
      local p = buf[(y + H.HUD_SPRITE_DY + r) * w + x + c + 1] & 0xFFFFFF
      if r < 8 then
        if GLOW[p] then glow = glow + 1 elseif bright(p) then fill = fill + 1 elseif p == PLAIN then plain = plain + 1 end
      elseif GLOW[p] then below = below + 1 end
    end
  end
  R.n = R.n + 1
  R.glow = R.glow + glow
  R.fill = math.min(R.fill, fill)
  R.plain = R.plain + plain
  if below > 0 then R.below = R.below + 1 end
  if glow > 0 then R.bad = R.bad + 1 end
end, emu.eventType.endFrame)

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
}
local function add(s) steps[#steps + 1] = s end
local function look(name, judge)
  add(H.waitFrames(20))
  add(H.call(function() R = { n = 0, glow = 0, fill = 999, plain = 0, below = 0, bad = 0 } end))
  add(H.waitUntil(function() return R.n >= 48 end, 3000, name .. ": 48 quiet frames read", 1))
  add(H.call(function()
    H.log(string.format("[condemnglow] %s (seat %d, count %d, raised %d): %d frames; in the digits' box the fewest fill "
      .. "pixels %d, glow-coloured pixels %d on %d frames, plain-outline pixels %d; the glow on the body on %d frames", name,
      seat, H.readByte(0x202A + seat), H.readByte(0x3E9D + seat * 2), R.n, R.fill, R.glow, R.bad, R.plain, R.below))
    H.screenshot("condemnglow_" .. name:gsub(" ", "_"))
    H.assertEq(R.fill >= 12, true, "control: " .. name .. ": the digits stand over the body")
    judge()
    R = nil
  end))
  add(H.waitFrames(2))
end
local function tap(b)
  add(H.call(function() H.setPad({ [b] = true }) end)); add(H.waitFrames(5))
  add(H.call(function() H.setPad({}) end)); add(H.waitFrames(12))
end
for n = 1, 3 do
  tap("r")
  add(H.call(function() H.assertEq(H.readByte(0x3E9D + seat * 2), n, "control: R raised to " .. n) end))
  look(n .. " raised", function()
    H.assertEq(R.below > 0, true, "control: the body glows at " .. n)
    H.assertEq(R.glow, 0, "RULE digits: none of the glow's colours in the count's box at " .. n .. " raised")
  end)
end
for _ = 1, 3 do tap("l") end
look("none raised", function()
  H.assertEq(H.readByte(0x3E9D + seat * 2), 0, "control: L took them back")
  H.assertEq(R.plain > 0 and R.glow == 0, true, "RULE plain: the count's outline is vanilla's with nothing raised")
end)
H.run({ maxFrames = 40000 }, steps)
