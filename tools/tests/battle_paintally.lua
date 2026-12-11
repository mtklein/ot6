-- @suite slow savestate=wob_esper_mtn_hunt
-- battle_paintally.lua -- a Painter skill on an ally plays its own short
-- effect: the brush, a wash of paint over the ally, and a star, with what the
-- skill did showing as the star appears (ot6_paintfx.asm).
--
-- After #586 an ally's row drew nothing for about three seconds (owner,
-- 2026-12-06: "a 3 second pause with nothing happening will feel like a bug").
--
-- From wob_esper_mtn_hunt into three random battles whose formation and type
-- are staged (declared): the mountain's five Slurms from the front and in a
-- back attack, and one monster alone.  RELM plays her ally rows through her
-- list, on one, three and four bodies, herself among them, and once on an ally
-- who falls as the action begins; LOCKE plays one, his Steal made Painter, as
-- a GOGO who picked the command does (the effect asks nothing of who holds
-- the brush).  Read on every frame, from the effect's
-- first (Ot6PaintAnim) to 12 frames past its script's end:
--   RULE stray: no pixel outside a sprite's box differs from the frame before
--     the effect, between the monsters and the party (battle_paintcanvas's
--     check), and no sprite of the effect's palette is anything but a brush
--     tile within 48 pixels of the painter or a star tile within 48 of a painted ally;
--   RULE tiles: the sprite tiles drawn are the ROM's, whole (Sketch's brush,
--     the X-Potion's star), on every frame one is on the screen;
--   RULE wash: the painted allies, and no one else, wear the wash, in the
--     skill's colours (Tint's is its element's);
--   RULE glint: on every frame a star tile is on the screen the animation's
--     palette is the star's own (AttackPal's, by the skill), not a wash: with five
--     Slurms the stars went by the frame and came out before it was loaded, the
--     first of them in the ally's wash for one to three frames (v0.59);
--   RULE palette: after the script ends every character wears their own sprite
--     palette again, and all 64 of its colours are what they were before the
--     action (the pending boosts cleared first: their glow is the aura's);
--   RULE place: the painter and the allies stand where they stood;
--   RULE length: its script ends within BOUND frames of the effect's first;
--   RULE star: from the moment the battle computes the action no boost cell but
--     the painter's changes until the first star is on the screen, and on Makeup and
--     Masterpiece every gifted ally's has within LATE frames of it;
--   RULE vblank: the battle NMI's screen-on write stays inside the vblank;
--   and the shield lines' screen check (H.hudScreenWatch) over every battle.
-- Controls: a star, a brush and a wash were seen in every effect (the brush
-- alone when the ally fell), and the battles staged are the battles fought.
-- Mutants (configure.py): paintkeep (the sprite never takes its palette back)
-- red at RULE palette, landgift (the arrow as the battle computes it) and
-- paintlate (at the script's end) at RULE star, paintlong at RULE length,
-- painttiles (the brush loaded over the star) at RULE tiles, starclock (the
-- stars do not wait for their palette) at RULE glint, canvas (Sketch's
-- canvas opened on an ally) at RULE stray.
local H = dofile("tools/tests/lib/ot6.lua")
local R = H.BATTLE_RELM
local TERRA, LOCKE, STRAGO, RELM = 0x00, 0x01, 0x07, 0x08
local OAM, CG, VR = emu.memType.snesSpriteRam, emu.memType.snesCgRam, emu.memType.snesVideoRam
local X0, X1, Y0, Y1 = 152, 239, 56, 147       -- right of the monsters and their shield lines
local LATE = 8
-- measured over this suite's battles (build/attempts/wt/v057-makeup/logs/
-- battle_paintally.log, paintally_shift*.log): 57-84 frames on one ally, 87-97
-- on three or four
local BOUND, BOUND_ALL = 95, 112

-- wash: the colours worn (Ot6WashPal's rows)
local BATTLES = {
  { tag = "slurms", form = 166, kind = 0, n = 5, acts = {
    { name = "Makeup", row = R.PORTRAIT, ally = TERRA, gift = true, wash = { 8, 2, 1 } },
    { name = "Makeup, R pressed", row = R.PORTRAIT, ally = LOCKE, listR = 1, gift = true, wash = { 8, 2, 1 } },
    { name = "Fire Tint", row = R.TINT, row2 = R.COLOUR, ally = LOCKE, wash = { 0 } },
    { name = "Ice Tint on three", row = R.TINT, row2 = R.COLOUR + 1, ally = LOCKE, boost = 2, bodies = 3, wash = { 1 } },
    { name = "Varnish", row = R.VARNISH, ally = STRAGO, wash = { 5 } },
    { name = "Gesture", row = R.GESTURE, ally = LOCKE, wash = { 2 }, starless = true },
    { name = "Masterpiece", row = R.MASTER, self = true, boost = 3, bodies = 3, gift = true, wash = { 8, 2, 3, 1 } },
    { name = "Makeup, the ally falls", row = R.PORTRAIT, ally = STRAGO, falls = true, bodies = 0, wash = {} },
  } },
  { tag = "back", form = 166, kind = 1, n = 5, acts = {
    { name = "Makeup", row = R.PORTRAIT, ally = STRAGO, gift = true, wash = { 8, 2, 1 } },
    { name = "Bolt Tint on four", row = R.TINT, row2 = R.COLOUR + 2, ally = TERRA, boost = 3, bodies = 4, wash = { 2 } },
    { name = "Varnish", row = R.VARNISH, ally = LOCKE, wash = { 5 } },
  } },
  { tag = "one", form = 170, kind = 0, n = 1, acts = {
    { name = "Makeup", row = R.PORTRAIT, ally = LOCKE, gift = true, wash = { 8, 2, 1 } },
    { name = "Makeup from LOCKE's hand", who = LOCKE, row = R.PORTRAIT, ally = RELM, gift = true, wash = { 8, 2, 1 } },
    { name = "Poison Tint on herself", row = R.TINT, row2 = R.COLOUR + 3, ally = RELM, wash = { 3 } },
  } },
}

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end

-- ------------------------------------------------------------ the staging
local form, kind, HOLD, fell = nil, nil, false, nil
local caster = RELM
local lb, ibt = H.sym("LoadBattleProp"), H.sym("InitBattleType")
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, lb, lb)
emu.addMemoryCallback(function()
  if kind then H.writeByte(0x201F, kind); kind = nil end
end, emu.callbackType.exec, ibt, ibt)
-- everyone but the painter is kept from a turn by an empty gauge (a Stop would
-- colour them), no monster falls, and the MP lasts
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  for s = 0, 3 do
    H.writeWord(0x3C08 + s * 2, 999)
    if H.readByte(0x3ED8 + s * 2) ~= caster then H.writeWord(0x3218 + s * 2, 0x0100) end
  end
  for m = 0, 5 do
    if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeWord(0x3220 + m * 2, 0x0100)
    end
  end
end, emu.eventType.startFrame)

-- -------------------------------------------------------- the ROM's tiles
-- what Ot6PaintLoad puts in sprite tiles $40-$7F (the star, AttackGfxProp's
-- $01FD) and $80-$9F (the brush, $0072): a 3bpp tile map's entries, unpacked
local function romTiles(prop, first, count)
  local P = emu.memType.snesPrgRom
  local rec = (H.sym("AttackGfxProp") & 0x3FFFFF) + prop * 6
  local map = H.readRomByte(rec + 1) + 256 * ((H.readRomByte(rec) >> 6) & 1)
  local at = (H.sym("AttackTiles3bpp") & 0x3FFFFF) + map * 64
  local gfx = H.sym("AttackGfx3bpp") & 0x3FFFFF
  local t = {}
  local function flip(b) local r = 0; for i = 0, 7 do r = r | ((b >> i) & 1) << (7 - i) end; return r end
  for k = 0, count - 1 do
    local e = emu.readWord(at + k * 2, P)
    local g, bytes = gfx + (e & 0x3FFF) * 24, {}
    for y = 0, 7 do
      local from = (e & 0x8000) ~= 0 and 7 - y or y
      local a, b, c = emu.read(g + from * 2, P), emu.read(g + from * 2 + 1, P), emu.read(g + 16 + from, P)
      if (e & 0x4000) ~= 0 then a, b, c = flip(a), flip(b), flip(c) end
      bytes[y * 2], bytes[y * 2 + 1], bytes[16 + y * 2], bytes[17 + y * 2] = a, b, c, 0
    end
    t[first + k] = bytes
  end
  return t
end
local TILES = romTiles(0x01FD, 0x40, 0x40)
for k, v in pairs(romTiles(0x0072, 0x80, 0x20)) do TILES[k] = v end
local WASH = H.sym("Ot6WashPal") & 0x3FFFFF
-- the star's palette, by the row as the battle has it (Tint's is its colour's)
local ATTACKPAL, TINTGLINT = H.sym("AttackPal") & 0x3FFFFF, H.sym("Ot6TintGlintTbl") & 0x3FFFFF
local function glintOf(a)
  if a.row2 then return H.readRomByte(TINTGLINT + a.row2 - R.COLOUR) end
  return ({ [R.PORTRAIT] = 0xBB, [R.VARNISH] = 0x52, [R.MASTER] = 0xDF })[a.row]
end

-- -------------------------------------------------------------- the screen
local function sprites()
  local t = {}
  for i = 0, 111 do
    local x, y = emu.read(i * 4, OAM), emu.read(i * 4 + 1, OAM)
    local tile, attr = emu.read(i * 4 + 2, OAM), emu.read(i * 4 + 3, OAM)
    local hi = (emu.read(512 + i // 4, OAM) >> ((i % 4) * 2)) & 3
    if (hi & 1) == 1 then x = x - 256 end
    if y < 0xE0 then
      t[#t + 1] = { x = x, y = y, size = hi >= 2 and 32 or 16, tile = tile, pal = (attr >> 1) & 7, page = attr & 1 }
    end
  end
  return t
end
local function grab()
  local buf, top = emu.getScreenBuffer(), 0
  if #buf >= 256 * 239 then top = 7 end        -- (the buffer's overscan lines)
  local t = {}
  for y = Y0, Y1 do for x = X0, X1 do t[y * 256 + x] = buf[(y + top) * 256 + x + 1] end end
  return t
end
local function boxes(sp)
  local mask = {}
  for _, s in ipairs(sp) do
    for yy = math.max(Y0, s.y), math.min(Y1, s.y + s.size + 1) do
      for xx = math.max(X0, s.x - 1), math.min(X1, s.x + s.size) do mask[yy * 256 + xx] = true end
    end
  end
  return mask
end
-- sprite palettes 4-7, the characters': every value each colour takes while
-- no one acts (a status the fixture's party wears may pulse its wearer's
-- outline, as STRAGO's does)
local rest = nil
emu.addEventCallback(function()
  if not rest then return end
  for c = 192, 255 do rest[c] = rest[c] or {}; rest[c][emu.readWord(c * 2, CG)] = true end
end, emu.eventType.endFrame)
local function pips()
  local t = {}
  for r = 0, 3 do
    local seat = H.readByte(0x64D6 + r)
    if seat ~= 0xFF then t[seat] = emu.readWord((0x7834 + r * 0x40) * 2, VR) & 0xFF end
  end
  return t
end
local function at(seat) return H.readWord(0x8033 + seat * 2), H.readWord(0x803B + seat * 2) end   -- its middle
local function near(s, seat)
  local x, y = at(seat)
  return math.abs(s.x + 8 - x) <= 48 and math.abs(s.y + 8 - y) <= 48
end
local function place(seat)
  local o = seat * 32
  return string.format("%04X %04X %04X %02X", H.readWord(0x61D4 + o), H.readWord(0x61C5 + o), H.readWord(0x61C7 + o),
    H.readByte(0x61AE + seat))
end

-- ------------------------------------------------------------- the watch
local W, ref, refMask = nil, nil, nil
local pa, pe = H.sym("Ot6PaintAnim"), H.sym("Ot6PaintExec")
emu.addMemoryCallback(function()
  if W and not W.first then
    W.first = H.frame
    W.mask = H.readByte(H.readWord(0x76) + 3)
  end
end, emu.callbackType.exec, pa, pa)
-- the battle computes the action; an ally who falls does it here, before the
-- action looks for its bodies
emu.addMemoryCallback(function()
  if W then W.computed = true end
  if not fell then return end
  H.writeWord(0x3BF4 + fell * 2, 0)
  H.writeByte(0x3EE4 + fell * 2, H.readByte(0x3EE4 + fell * 2) | 0x80)
  H.writeByte(0x3A74, H.readByte(0x3A74) & ~(1 << fell))
  fell = nil
end, emu.callbackType.exec, pe, pe)
emu.addMemoryCallback(function()                -- the instruction after the NMI's INIDISP write
  if not W or not W.first then return end
  local line = emu.getState()["ppu.scanline"]
  if line < 225 or line > 261 then W.late = (W.late or 0) + 1 end
  W.post = math.max(W.post, line)
end, emu.callbackType.exec, H.sym("Ot6ScreenOn"), H.sym("Ot6ScreenOn"))

local function say(rule, fmt, ...)
  W.bad[rule] = (W.bad[rule] or 0) + 1
  if W.bad[rule] <= 2 then
    H.log(string.format("[paintally] f%d VIOLATION %s, RULE %s: " .. fmt, H.frame, W.name, rule, ...))
    if W.bad[rule] == 1 then H.screenshot("paintally_" .. rule .. "_" .. W.name:gsub("%W", "")) end
  end
end

emu.addEventCallback(function()
  if not H.battleActive() or not W then ref = nil; return end
  local sp = sprites()
  if not W.computed then W.before = pips() end
  if W.over then return end
  for seat, w in pairs(pips()) do
    if w ~= W.before[seat] and seat ~= W.seat then W.shown[seat] = W.shown[seat] or H.frame end
  end
  if not W.first then
    ref, refMask = grab(), boxes(sp)
    return
  end
  local k = H.frame - W.first
  if H.readByte(0x57BF) == 0 then W.ended = W.ended or H.frame end
  if W.ended and H.frame >= W.ended + 12 then W.over = H.frame end
  -- the sprites of the animation's palette
  local star, brush = false, false
  for _, s in ipairs(sp) do
    if s.pal == 3 and s.page == 0 and s.tile >= 0x40 then
      if s.tile < 0x80 then
        star = true
        local ok = false
        for seat = 0, 3 do if (W.mask >> seat) & 1 == 1 and near(s, seat) then ok = true end end
        if not ok then say("stray", "a star tile $%02X at %d,%d, by no ally painted (mask $%02X)", s.tile, s.x, s.y, W.mask) end
      else
        brush = true
        if s.tile >= 0xA0 or not near(s, W.seat) then
          say("stray", "a brush tile $%02X at %d,%d, the painter at %d,%d", s.tile, s.x, s.y, at(W.seat))
        end
      end
      for _, t in ipairs({ s.tile, s.tile + 1, s.tile + 16, s.tile + 17 }) do
        local want, off = TILES[t], nil
        for b = 0, 31 do
          if not want or emu.read(0x4000 + t * 32 + b, VR) ~= want[b] then off = b; break end
        end
        if off then say("tiles", "sprite tile $%02X is not the ROM's at byte %d", t, off) end
      end
    elseif s.pal == 3 and s.page == 0 then
      W.washed[s.tile // 4] = true              -- a character's two tiles: the seat's
      W.hues[emu.readWord((128 + 3 * 16 + 8) * 2, CG)] = true
    end
  end
  if star then
    W.star = W.star or H.frame; W.stars = W.stars + 1
    for c = 1, W.glint and 15 or 0 do
      local is, want = emu.readWord((128 + 3 * 16 + c) * 2, CG), H.readRomWord(ATTACKPAL + W.glint * 16 + 2 * (c % 8))
      if is ~= want then
        say("glint", "frame %d of the star: colour %d of its palette is $%04X, its own is $%04X", W.stars, c, is, want)
        break
      end
    end
  end
  if brush then W.brushes = W.brushes + 1 end
  -- the pixels around them
  local now, mask, n = grab(), boxes(sp), 0
  for p, v in pairs(now) do
    if v ~= ref[p] and not mask[p] and not refMask[p] then n = n + 1 end
  end
  if n > 0 then say("stray", "%d pixels outside every sprite differ, %d frames in", n, k) end
end, emu.eventType.endFrame)

-- -------------------------------------------------------------- the actions
local played = 0
local steps = { H.call(H.renderAlways), H.call(H.hudScreenWatch), H.waitFrames(20) }
for _, b in ipairs(BATTLES) do
  steps[#steps + 1] = H.call(function() HOLD = false end)
  steps[#steps + 1] = H.loadState("build/states/wob_esper_mtn_hunt.mss.lua")
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function()
    form, kind = b.form, b.kind
    for _, id in ipairs({ R.PORTRAIT, R.MASTER }) do
      local sw = R.SW[id]
      H.writeByte(0x1E80 + (sw >> 3), H.readByte(0x1E80 + (sw >> 3)) | (1 << (sw & 7)))
    end
    H.writeByte(0x1608 + 37 * RELM, 42)                 -- Tint, Varnish, Gesture
    for c = 0, 3 do                                     -- LOCKE's Steal, his Painter
      if H.readByte(0x1616 + 37 * LOCKE + c) == 0x05 then H.writeByte(0x1616 + 37 * LOCKE + c, R.CMD) end
    end
  end)
  steps[#steps + 1] = H.paceToEncounter(b.tag, 0)
  steps[#steps + 1] = H.call(function()
    HOLD = true
    local n = #H.formationSpecies()
    H.log(string.format("[paintally] %s: formation %d, battle type %d, %d monster(s)", b.tag, b.form,
      H.readByte(0x201F), n))
    H.assertEq(n, b.n, "control: the staged formation stands")
    H.assertEq(H.readByte(0x201F), b.kind, "control: the staged battle type")
    for _, c in ipairs({ TERRA, LOCKE, STRAGO, RELM }) do
      H.assertEq(seatOf(c) ~= nil, true, string.format("the fixture seats character $%02X (gen_esper_mtn's party)", c))
    end
  end)
  for _, a in ipairs(b.acts) do
    local plan = {}
    steps[#steps + 1] = H.call(function()
      caster = a.who or RELM
      for m = 0xEF0E, 0xEF11 do H.writeByte(m, 0) end   -- no gift, coat or Gestured turn held already
      for s = 0, 3 do H.writeByte(0x3E9D + s * 2, 0) end
      H.writeByte(0x3E9C + seatOf(caster) * 2, 3)
    end)
    steps[#steps + 1] = H.waitFrames(12)                -- the last glow off
    steps[#steps + 1] = H.call(function() rest = {} end)
    steps[#steps + 1] = H.waitFrames(130)               -- (two of the slowest pulse, 64 frames)
    steps[#steps + 1] = H.call(function()
      plan[1] = { who = caster, cmd = R.CMD, row = a.row, row2 = a.row2, boost = a.boost or 0, listR = a.listR,
        self = a.self }
      if not a.self then plan[1].allySeat = seatOf(a.ally) end
      W = { name = b.tag .. ", " .. a.name, seat = seatOf(caster), bad = {}, washed = {}, hues = {}, shown = {},
        stars = 0, brushes = 0, glint = glintOf(a), post = 0, colours = rest, places = {} }
      rest = nil
      for s = 0, 3 do W.places[s] = place(s) end
      fell = a.falls and seatOf(a.ally) or nil
    end)
    local function over() return W.over ~= nil end
    steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 8000,
      planDone = over, giveUp = over })
    steps[#steps + 1] = H.call(function() for s = 0, 3 do H.writeByte(0x3E9D + s * 2, 0) end end)
    steps[#steps + 1] = H.waitFrames(12)
    steps[#steps + 1] = H.call(function()
      local want, got = {}, {}
      for s = 0, 3 do
        if (W.mask >> s) & 1 == 1 then want[#want + 1] = s end
        if W.washed[s] then got[#got + 1] = s end
      end
      local length = W.ended - W.first
      local shown = {}
      for _, s in ipairs(want) do shown[#shown + 1] = W.shown[s] and W.star and W.shown[s] - W.star or "-" end
      H.log(string.format("[paintally] %s: allies $%02X, %d frames, brush on %d, star on %d from "
        .. "+%s, washed seats {%s}, arrows {%s} frames after the star, worst post-INIDISP line %d", W.name, W.mask & 0x0F,
        length, W.brushes, W.stars, W.star and W.star - W.first or "-", table.concat(got, ","),
        table.concat(shown, ","), W.post))
      H.assertEq(W.bad.stray or 0, 0, "RULE stray: " .. W.name .. " draws nothing but its brush and its stars")
      H.assertEq(W.bad.tiles or 0, 0, "RULE tiles: " .. W.name .. " draws the ROM's own tiles")
      H.assertEq(W.bad.glint or 0, 0, "RULE glint: " .. W.name .. ": the star is in its own colours on every frame of it")
      H.assertEq(W.glint ~= nil, not a.starless, "control: " .. W.name .. ": the star's palette is known")
      H.assertEq(W.brushes > 4, true, "control: " .. W.name .. ": the brush was on the screen")
      H.assertEq(#want, a.bodies or 1, "control: " .. W.name .. ": the allies painted")
      H.assertEq(W.stars > 10, #want > 0 and not a.starless, "control: " .. W.name .. ": a star was on the screen")
      H.assertEq(table.concat(got, ","), table.concat(want, ","), "RULE wash: " .. W.name .. ": who wore the wash")
      local pal = {}
      for s = 0, 3 do pal[#pal + 1] = (H.readByte(0x61BC + s * 32) >> 1) & 7 end
      H.assertEq(table.concat(pal, ","), "4,5,6,7", "RULE palette: " .. W.name .. ": everyone wears their own again")
      for c = 192, 255 do
        local v = emu.readWord(c * 2, CG)
        H.assertEq(W.colours[c][v] == true, true, string.format("RULE palette: %s: seat %d's colour %d ($%04X) is what it "
          .. "was", W.name, (c - 192) // 16, c % 16, v))
      end
      local ok = {}
      for _, c in ipairs(a.wash) do ok[H.readRomWord(WASH + c * 32 + 16)] = false end
      for c in pairs(W.hues) do
        H.assertEq(ok[c] ~= nil, true, string.format("RULE wash: %s: the colour $%04X worn is the skill's", W.name, c))
        ok[c] = true
      end
      for c, seen in pairs(ok) do
        H.assertEq(seen, true, string.format("RULE wash: %s: its colour $%04X was worn", W.name, c))
      end
      for s = 0, 3 do
        H.assertEq(place(s), W.places[s], string.format("RULE place: %s: seat %d stands where it stood", W.name, s))
      end
      H.assertEq(length <= (#want > 1 and BOUND_ALL or BOUND), true, string.format("RULE length: %s is over in %d "
        .. "frames (at most %d, %d on several)", W.name, length, BOUND, BOUND_ALL))
      for s, f in pairs(W.shown) do
        H.assertEq(W.star ~= nil and f >= W.star, true, string.format("RULE star: %s: nothing shows before the star "
          .. "(seat %d's cell changed %d frames into the effect)", W.name, s, f - W.first))
      end
      if a.gift then
        for _, s in ipairs(want) do
          H.assertEq(W.shown[s] ~= nil and W.shown[s] <= W.star + LATE, true, string.format("RULE star: %s: seat %d's "
            .. "arrow is up within %d frames of it (%s)", W.name, s, LATE, tostring(W.shown[s] and W.shown[s] - W.star)))
        end
      end
      H.assertEq(W.late or 0, 0, "RULE vblank: " .. W.name .. ": the screen-on write (worst line " .. W.post .. ")")
      W, played = nil, played + 1
    end)
  end
end
steps[#steps + 1] = H.call(function()
  local n = 0
  for _, b in ipairs(BATTLES) do n = n + #b.acts end
  H.assertEq(played, n, "every action of the list played")
end)
H.run({ maxFrames = 200000 }, steps)
