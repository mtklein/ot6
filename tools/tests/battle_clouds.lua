-- @suite savestate=kolts_cave
-- battle_clouds.lua -- the shield lines read over white clouds (#589).
--
-- On the airship's deck and in the sky where the Air Force is met, the lines
-- stand on white clouds, and the white weakness icons (the six weapon types,
-- wind, the any-weapon sparkle) were lost in them.  On those backgrounds each is
-- drawn with a black edge (Ot6PlateGlyphs, from cells of its own), and nowhere
-- else (Ot6CloudBgTbl).
--
-- Staged from kolts_cave, the declared expedient (tools/state_write_waivers.txt):
-- formation $0B7 on the cave's own background and on each of the four with
-- clouds (written at LoadBattleProp with the formation), one enemy made weak to
-- the six types' first five and wind, one to all six, and every weakness known.
--   RULE edged: over clouds, every lit pixel of a white icon in a line, as VRAM
--     has its tile, has no clear pixel beside it.
--   RULE plain: on the cave's background the icons are the ones every other
--     window uses (Ot6ClassGlyphTbl, Ot6ElemGlyphTbl, the sparkle).
-- Controls: the background the battle has; the cells are in the map.
-- Mutant clouds (configure.py: no background has clouds) red at RULE edged.
local H = dofile("tools/tests/lib/ot6.lua")
local VR = emu.memType.snesVideoRam
local BGS = { { nil, "the cave" }, { 0x07, "the sky" }, { 0x25, "the deck, middle" }, { 0x29, "the deck, World of Ruin" },
  { 0x30, "the deck" } }
local stage
emu.addMemoryCallback(function()
  if not stage then return end
  H.writeWord(0x11E0, 0x0B7)
  if stage.bg then H.writeWord(0x11E2, stage.bg) end
  stage = nil
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
-- (DECLARED: a front attack; the lines' places, and what an effect passes over, are measured in one)
emu.addMemoryCallback(function()
  if H.readByte(0x201F) ~= 0 then H.writeByte(0x201F, 0) end
end, emu.callbackType.exec, H.sym("InitBattleType"), H.sym("InitBattleType"))
local function rom(sym, i) return H.readRomByte((H.sym(sym) & 0x3FFFFF) + i) end

-- the pixels of font cell c: lit ones (colours 2 and 3) with a clear one beside
local function bare(c)
  local v, n, lit = {}, 0, 0
  for r = 0, 7 do
    local w = emu.readWord((0x5800 + c * 8 + r) * 2, VR)
    v[r] = {}
    for x = 0, 7 do v[r][x] = ((w >> (7 - x)) & 1) | ((w >> (15 - x)) & 1) << 1 end
  end
  for r = 0, 7 do
    for x = 0, 7 do
      if v[r][x] >= 2 then
        lit = lit + 1
        for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
          if v[r + d[1]] and v[r + d[1]][x + d[2]] == 0 then n = n + 1; break end
        end
      end
    end
  end
  return n, lit
end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }      -- (or the pictures below are of the last frame drawn, in the cave)
local function add(s) steps[#steps + 1] = s end
for _, b in ipairs(BGS) do
  add(H.loadState("build/states/kolts_cave.mss.lua"))
  add(H.waitFrames(10))
  add(H.call(function() stage = { bg = b[1] } end))
  add(H.paceToEncounter("clouds", 0))
  add(H.waitUntil(function() return H.battleActive() and H.fieldHudPresent() end, 1500, b[2] .. ": the lines are up", 5))
  add(H.call(function()
    for k, t in pairs({ [0] = 0x1F, [1] = 0x3F }) do
      H.writeByte(0x3EA4 + 2 * k, t)            -- types
      H.writeByte(0x3BE8 + 2 * k, 0x10)         -- wind
      H.writeByte(0x3EA5 + 2 * k, 0x3F); H.writeByte(0x3E91 + 2 * k, 0xFF)
    end
  end))
  add(H.waitUntil(function()
    return H.hudLast(0) >= 6 and H.readByte(0x896F) & 0x40 == 0 and H.fieldHudPresent()
  end, 1500, b[2] .. ": the long line is drawn", 5))
  add(H.waitFrames(6))
  add(H.waitUntil(function() return not H.hudVeiled() end, 1500, b[2] .. ": no effect has the layer", 1))
  add(H.call(function()
    if b[1] then H.assertEq(H.readByte(0xECB8), b[1], b[2] .. ": control: the background") end
    local got = {}
    for k, n in pairs({ [0] = 6, [1] = 2 }) do
      local cur = H.hudAt(k)
      for i = 1, n do got[#got + 1] = emu.readWord((cur + i) * 2, VR) & 0xFF end
    end
    local t = {}
    for _, c in ipairs(got) do t[#t + 1] = string.format("%02X", c) end
    H.log(string.format("[clouds] %s (background $%02X): the two lines' icons %s", b[2], H.readByte(0xECB8), table.concat(t, " ")))
    H.screenshot("clouds_" .. (b[1] and string.format("%02X", b[1]) or "cave"))
    H.assertEq(#got, 8, b[2] .. ": control: eight icons read")
    if b[1] then
      for _, c in ipairs(got) do
        local n, lit = bare(c)
        H.assertEq(lit > 0, true, string.format("control: cell $%02X draws something", c))
        H.assertEq(n, 0, string.format("RULE edged: over %s no lit pixel of cell $%02X stands bare", b[2], c))
      end
    else
      -- the one order: Sword, Dagger, Curved, Ranged, Blunt, wind; any weapon, wind
      local want = { rom("Ot6ClassGlyphTbl", 0), rom("Ot6ClassGlyphTbl", 1), rom("Ot6ClassGlyphTbl", 4),
        rom("Ot6ClassGlyphTbl", 3), rom("Ot6ClassGlyphTbl", 2), rom("Ot6ElemGlyphTbl", 4), 0xDF, rom("Ot6ElemGlyphTbl", 4) }
      for i, c in ipairs(want) do H.assertEq(got[i], c, "RULE plain: in the cave icon " .. i .. " is the one the windows use") end
    end
  end))
end
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, steps)
