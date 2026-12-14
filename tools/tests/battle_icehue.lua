-- @suite savestate=kolts_cave
-- battle_icehue.lua -- Ice's icon in a battle list is the light blue it is in the menus (#593).
--
-- The field menus draw Ice (and Water) in their light blue (Ot6MenuElemPalTbl: menu
-- palette 3, FontPal's $6F60).  The battle's lists drew it in battle text palette 3,
-- a dark blue ($7C00) that #589 gave a light rim so it would show on the window's
-- blue.  The owner prefers the light blue (2026-12-13): battle palette 3's colour 3
-- is the menus' light blue now (ff6/src/gfx/battle_font_pal/pal_0001.pal), the rim
-- kept.  Palette 3 is used by nothing else in battle (Ice and Water only: the lists,
-- the lines under the enemies, the signs beside a name), so Water follows Ice there,
-- as it does in the menus.
--
-- In the Kolts cave, TERRA's battle Magic list open on Ice (DECLARED: she knows Ice),
-- read off the screen on every frame for 60 frames: the cell that holds Ice's icon
-- (BG3's map in VRAM), the palette its attribute names, and that palette's colour 3 in
-- CGRAM:
--   RULE hue: it is the menus' Ice colour, read from the ROM (FontPal, by
--     Ot6MenuElemPalTbl);
--   RULE rim: the cell is Ice's rimmed sign (Ot6SignGlyphTbl), as #589 drew it.
-- Logged: the luminance of the icon's colour against the old dark blue's (the window's blue is the
-- player's Config colour; the screenshot shows it).
-- Mutant (configure.py): icedark (the colour back to $7C00, in BattleFontPal) red at
-- RULE hue.
local H = dofile("tools/tests/lib/ot6.lua")
local VR, CG, ROM = emu.memType.snesVideoRam, emu.memType.snesCgRam, emu.memType.snesPrgRom
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_MAGIC, MAGIC, TERRA, ICE = 5, 0x0E, 0x02, 0, 1
local function st() return H.readByte(MSTATE) end
local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local SIGN = emu.read((H.sym("Ot6SignGlyphTbl") & 0x3FFFFF) + ICE, ROM)
local WANT
do
  local p = emu.read((H.sym("Ot6MenuElemPalTbl") & 0x3FFFFF) + ICE, ROM)
  WANT = H.readRomWord((H.sym("FontPal") & 0x3FFFFF) + 8 * p + 6)
end
local hold = false
emu.addEventCallback(function()
  if not hold or not H.battleActive() then return end
  for s = 0, 3 do if H.readWord(0x3BF4 + 2 * s) > 0 then H.writeWord(0x3BF4 + 2 * s, 999) end end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end, emu.eventType.startFrame)
-- the cell of Ice's icon in the list's lines, or nil
local function iceCell()
  for _, base in ipairs(H.KIT_LINES) do
    for c = 0, 31 do
      local w = emu.readWord((base + c) * 2, VR)
      if w & 0xFF == SIGN then return base + c, w end
    end
  end
end
local t = 0
local function press(b) t = t + 1; H.setPad(t % 12 < 4 and { [b] = true } or {}) end
local n, bad, rim, first, sum = 0, 0, 0, nil, nil
H.run({ maxFrames = 20000 }, {
  H.loadState("build/states/kolts_cave.mss.lua"), H.waitFrames(10),
  H.call(function()
    H.writeByte(0x1A6E + 54 * TERRA + ICE, 0xFF)
    H.log(string.format("[icehue] DECLARED: TERRA knows Ice; the menus' Ice colour is $%04X, the cell $%02X", WANT, SIGN))
  end),
  H.paceToEncounter("icehue", 0),
  H.waitUntil(function() return H.battleActive() and H.readByte(0xEEFC) ~= 0 end, 6000, "the fight", 5),
  H.call(function() hold = true; H.assertEq(seatOf(TERRA) ~= nil, true, "control: TERRA is seated") end),
  H.driveUntil(function() return st() == ST_MAGIC and (H.readByte(ACTOR) & 3) == seatOf(TERRA) end, 6000, { H.call(function()
    local s, a, me = st(), H.readByte(ACTOR) & 3, seatOf(TERRA)
    if H.readByte(MENU) == 0 then H.setPad({})
    elseif s == ST_CMD and a ~= me then press("x")
    elseif s == ST_CMD then
      local row
      for r = 0, 3 do if H.readByte(0x202E + me * 12 + r * 3) == MAGIC then row = r end end
      local cur = H.readByte(0x890F + me) & 3
      press(cur == row and "a" or cur < row and "down" or "up")
    else press("b") end
  end) }, "TERRA's Magic list"),
  H.call(function() H.setPad({}) end), H.waitFrames(20),
  H.driveUntil(function() return iceCell() ~= nil end, 3000, { H.call(function() press("down") end) }, "Ice in view"),
  H.call(function() H.setPad({}) end), H.waitFrames(20),
  H.driveUntil(function() return n >= 60 end, 200, { H.call(function()
    local cell, w = iceCell()
    if not cell then return end
    n = n + 1
    local p = (w >> 10) & 7
    local got = emu.readWord((p * 4 + 3) * 2, CG) & 0x7FFF
    if got ~= WANT then bad = bad + 1 end
    if w & 0xFF ~= SIGN then rim = rim + 1 end
    first = first or string.format("cell $%04X word $%04X palette %d colour $%04X", cell, w, p, got)
    if n == 30 then H.screenshot("icehue_magic") end
  end) }, "60 frames read"),
  H.call(function()
    H.setPad({})
    local function lum(c) local r, g, b = c & 31, (c >> 5) & 31, (c >> 10) & 31; return 0.2126 * r + 0.7152 * g + 0.0722 * b end
    H.log(string.format("[icehue] %s; %d frames read, the colour not the menus' on %d; luminance %.1f against %.1f for the "
      .. "old $7C00 (of 31)", first or "no cell", n, bad, lum(WANT), lum(0x7C00)))
    H.assertEq(n, 60, "control: 60 frames read with Ice in view")
    H.assertEq(bad, 0, "RULE hue: Ice's list icon is the menus' light blue")
    H.assertEq(rim, 0, "RULE rim: the cell is Ice's rimmed sign")
    hold = false
  end),
  H.logStep("[icehue] PASS: Ice is the menus' light blue in a battle list"),
})
