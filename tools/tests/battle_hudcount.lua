-- @suite
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_hudcount.lua -- the shield icon under a monster draws its true
-- count, above 6 too  (#292)
--
-- Boots n024-entry-save-v1 by cold Continue (configure.py TEST_ENV).  By hand:
--   OT6_SRAM_CHECKPOINT=tools/tests/checkpoints/n024-entry-save-v1 \
--     tools/tests/run.sh tools/tests/battle_hudcount.lua <log>
--
-- Before #292 the HUD builder clamped the count to 6 (`cmp #$07 / lda #$06`
-- in Ot6BgHudLine), so NUMBER 024's 7 read 6 and AtmaWeapon's 11 read 6.
-- Now each monster slot owns one font cell, and the HUD uploads the tile for
-- that slot's live count (Ot6ShieldGlyphs, 1..99) into it.
--
-- The run: Continue at the 273 save point, walk the two steps to the
-- NUMBER 024 entry point, face it and press A (battle 72).  The monster with
-- the most shields must have more than 6 (the precondition this test
-- exists for; derived from the battle, not assumed).  Once its HUD line is
-- drawn on the field map, the word there must name that slot's cell and
-- the cell's VRAM tile must be the ROM's tile for the true count, which is
-- not the tile for 6, with the shield emblem in the cell left of it (#397).
-- Screenshot hudcount_<n>.
--
-- Then a SYNTHETIC step (declared in state_write_waivers.txt): the count is
-- written to 11, AtmaWeapon's authored count, which no fixture reaches
-- before the Floating Continent.  It shows the two-numeral tile drawn and
-- exercises the change path (a new count uploads a new tile).  It is a
-- mechanism check of the drawing, not play.  Screenshot hudcount_11_synthetic.
--
-- And a SYNTHETIC one, v0.57's review: uploads are held while a dialogue
-- window is up ($64D5), and the count goes 11, 10, 11 under the hold
-- (declared, as above).  The 10's upload had been asked for and stood; it
-- landed after the hold, and since #583 an unchanged line is not rebuilt, so
-- the monster showed 10 for good.  RULE held: on 60 frames the line shows
-- after the hold, its tile is 11's, and 11 is on the screen.  Mutant
-- shieldwant (configure.py: the wanted count written only when it differs) red
-- there.

local H = dofile("tools/tests/lib/ot6.lua")

local SHADOW = 0xECF1                 -- OT6_SHADOW: 6 lines x 14 bytes
local SHIELD_CUR, SHIELD_MAX = 0x3E40, 0x3E41   -- monster slot s at +s*2
local BROKEN = 0x3E90

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local vr, rom = emu.memType.snesVideoRam, emu.memType.snesPrgRom

local function tileBytes(cell)
  local t = {}
  for i = 0, 15 do t[#t + 1] = emu.read(0xB000 + cell * 16 + i, vr) end
  return t
end
local function romTile(n)
  local base = (H.sym("Ot6ShieldGlyphs") & 0x3FFFFF) + (n - 1) * 16
  local t = {}
  for i = 0, 15 do t[#t + 1] = emu.read(base + i, rom) end
  return t
end
local function hex(t)
  local s = {}
  for _, b in ipairs(t) do s[#s + 1] = string.format("%02x", b) end
  return table.concat(s, " ")
end

-- the boss line: what the shadow says cell 0 is, and whether the field map
-- shows it (not veiled by an animation or a dialog)
local slot
local function line(s)
  local base = SHADOW + s * 14
  local addr = H.readWord(base)
  local word = H.readWord(base + 4)
  local drawn = addr ~= 0 and (emu.read(addr * 2, vr) | (emu.read(addr * 2 + 1, vr) << 8)) or nil
  return addr, word, drawn
end
local function lineDrawn(s)
  local addr, word, drawn = line(s)
  return addr ~= 0 and (word & 0xFF) ~= 0xFF and drawn == word
end

local function check(n, tag)
  local addr, word, drawn = line(slot)
  local cell = word & 0xFF
  local got = tileBytes(cell)
  H.log(string.format("[hudcount] %s: slot %d shields %d/%d, line @%04X cell $%02X "
    .. "(field map word %04X), tile %s", tag, slot, H.readByte(SHIELD_CUR + slot * 2),
    H.readByte(SHIELD_MAX + slot * 2), addr, cell, drawn or 0, hex(got)))
  H.screenshot("hudcount_" .. tag)
  local want = romTile(n)
  H.log(string.format("[hudcount] %s: ROM tile for %d: %s; for 6: %s", tag, n, hex(want),
    hex(romTile(6))))
  H.assertEq(hex(got), hex(want),
    string.format("%s: the drawn shield tile is the ROM's tile for the true count %d", tag, n))
  -- #397: the count is half of a two-cell gauge, the emblem one cell left of
  -- it, both under the gauge attribute (text palette 0, plain white; the
  -- colours themselves are battle_break's colourCheck)
  local lead = emu.read((addr - 1) * 2, vr) | (emu.read((addr - 1) * 2 + 1, vr) << 8)
  H.log(string.format("[hudcount] %s: lead cell %04X, count cell %04X", tag, lead, drawn or 0))
  H.assertEq(lead, (H.HUD_GAUGE_ATTR << 8) | 0x71,
    string.format("%s: the shield emblem stands left of the count, under the gauge attribute", tag))
  H.assertEq(word >> 8, H.HUD_GAUGE_ATTR,
    string.format("%s: the count draws under the gauge attribute", tag))
  H.assertEq(hex(want) ~= hex(romTile(6)), true,
    string.format("%s: the tile for %d is not the tile for 6", tag, n))
end

-- the held case: the count written by frame from the hold's start, the hold
-- (w7e64d5, a dialogue window's latch, which the flush uploads no tile under)
-- over the two changes, then every frame the line shows
local HELD = { on = false, f = 0, n = 0, bad = 0, seen = 0 }
emu.addEventCallback(function() if HELD.on then H.requestRender() end end, emu.eventType.startFrame)
emu.addEventCallback(function()
  if not HELD.on or HELD.n >= 60 then return end
  HELD.f = HELD.f + 1
  local bg3 = (H.readByte(0x898D) & 4) ~= 0
  if HELD.f == 1 then H.writeByte(0x64D5, 1); H.writeByte(SHIELD_CUR + slot * 2, 10)
  elseif HELD.f == 10 then
    HELD.asked = (H.readByte(0xEDCC) >> slot) & 1 == 1 and tostring(H.readByte(0xEDC6 + slot)) or "nothing"
    H.writeByte(SHIELD_CUR + slot * 2, 11)
  elseif HELD.f == 20 then H.writeByte(0x64D5, 0)
  elseif HELD.f > 24 and lineDrawn(slot) and H.frameDrawn() and bg3 and HELD.bg3 then   -- (bg3 on this frame and the last)
    HELD.n = HELD.n + 1
    local addr, word = line(slot)
    if hex(tileBytes(word & 0xFF)) ~= hex(romTile(11)) then HELD.bad = HELD.bad + 1 end
    for _, m in ipairs(H.hudFind(emu.getScreenBuffer(), emu.getScreenSize().width, H.hudTemplate(word), 159)) do
      if math.abs(m[1] - (addr & 31) * 8) <= 1 then HELD.seen = HELD.seen + 1; break end
    end
  end
  HELD.bg3 = bg3
end, emu.eventType.endFrame)

H.run({ maxFrames = 40000 }, {
  H.waitFrames(350),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  H.waitFrames(120),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(40) }),
  H.waitFrames(300),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(60) }),
  H.waitUntilSoft(function()
    return map() == 273 and H.tileAligned() and bright() >= 15
  end, 3000, "landed at the 273 save point"),
  H.waitFrames(60),
  H.call(function() H.assertEntryContract("n024-entry-save-v1") end),
  H.navTo(25, 52, { maxFrames = 6000, playBattles = "tactical" }),
  H.call(function()
    H.assertEq(map(), 273, "on map 273")
    H.assertEq(H.fieldX(), 25, "NUMBER 024 entry point x")
    H.assertEq(H.fieldY(), 52, "NUMBER 024 entry point y")
  end),
  H.hold({ "up" }), H.waitFrames(4), H.release(), H.waitFrames(10),
  H.driveUntil(function() return H.battleLoadStarted() end, 2000, {
    H.pressButtons({ "a" }, 4), H.waitFrames(20),
  }, "battle 72 opens"),
  H.waitUntil(function() return H.battleActive() end, 900, "battle active", 30),
  H.call(function()
    local best
    for s = 0, 5 do
      if (H.readByte(0x3AA8 + s * 2) & 1) == 1 then
        local m = H.readByte(SHIELD_MAX + s * 2)
        if best == nil or m > best then best, slot = m, s end
      end
    end
    H.assertEq(slot ~= nil, true, "a monster is present")
    H.log(string.format("[hudcount] most-shielded monster: slot %d, species $%03X, %d shields",
      slot, H.readWord(0x57C0 + slot * 2), best))
    H.assertEq(best > 6, true, "precondition: a monster here carries more than 6 shields")
    H.assertEq(H.readByte(SHIELD_CUR + slot * 2), best, "precondition: its shields are all up")
  end),
  H.waitUntil(function() return lineDrawn(slot) end, 1800,
    "the boss's HUD line is drawn on the field map", 5),
  H.waitFrames(8),
  H.call(function() check(H.readByte(SHIELD_CUR + slot * 2), tostring(H.readByte(SHIELD_CUR + slot * 2))) end),

  -- SYNTHETIC: two numerals (see the header)
  H.call(function()
    H.log("[hudcount] SYNTHETIC: shields written to 11 (declared expedient)")
    H.writeByte(SHIELD_CUR + slot * 2, 11)
  end),
  H.waitUntil(function()
    return H.readByte(BROKEN + slot * 2) == 0 and lineDrawn(slot)
      and hex(tileBytes(select(2, line(slot)) & 0xFF)) == hex(romTile(11))
  end, 600, "the slot's cell holds the tile for 11", 1),
  H.waitFrames(4),
  H.call(function() check(11, "11_synthetic") end),

  -- SYNTHETIC: a count that changes and changes back while uploads are held
  -- (see the header)
  H.call(function() HELD.on = true end),
  H.waitUntil(function() return HELD.n >= 60 end, 400, "the line read on 60 frames after the hold", 1),
  H.call(function()
    H.log(string.format("[hudcount] held: the count 11, 10, 11 while uploads were held (asked for %s); then the line "
      .. "shown on %d frames, %d of them with another count's tile; 11's digits found on the screen on %d",
      HELD.asked, HELD.n, HELD.bad, HELD.seen))
    H.assertEq(HELD.asked, "10", "control: the change to 10 asked for its tile, and the hold kept it waiting")
    H.assertEq(HELD.bad, 0, "RULE held: no frame after the hold shows another count than the 11 the monster has")
    H.assertEq(HELD.seen, HELD.n, "RULE held: the 11 is on the screen on every one")
  end),
  H.call(function() check(11, "11_held") end),
  H.waitFrames(2),
})
