-- @suite savestate=airforce_entry slow
-- battle_speck.lua -- the Air Force's Speck: its shield line stays clear of
-- the message box, and it shows the one weakness that works.
--
-- The Speck ($146, formation $1CB slot 3) is not on the field as the battle
-- opens: the Air Force launches it on its turn after the Laser Gun dies
-- (ai_script.asm _275), near the top of the screen, its last row on map row
-- 3.  Its line stood on that row, over the message box (rows 1-4), and hid
-- the middle of "A Speck absorbs magic!" and of every attack name after it
-- (v0.56 and v0.57's audit, fc_landing).  A line's first row is now row 5
-- (Ot6HudPlace @rowtop, @trytop).  And it absorbs every spell cast while it
-- stands, yet it was weak to Bolt and Water: a Bolt gave it HP or MP, took its
-- shield and said "Weak against bolt".
--
-- Boots airforce_entry.  DECLARED (tools/state_write_waivers.txt): the Laser
-- Gun's HP to 1, so one aimed Fight kills it; the party's HP and the body's
-- held, so the fight lasts; and Bolt taught to the caster.  Then by the menus:
-- the Fight, Defends until the Speck's two lines have shown, a Bolt at the
-- Speck, and a Fight at it.
--   RULE top: on every drawn frame the Speck's line is found on the screen
--     clear of the message box (and the whole screen watch, H.hudScreenWatch,
--     finds no line over the box's rows);
--   RULE one cell: the Speck's line holds its gauge and exactly one weakness
--     cell, and no element of its is in the ROM or in battle;
--   RULE bolt: the Bolt takes no shield from it and reveals nothing;
--   RULE weapon: the Fight does (its one shield breaks).
-- Controls: the message box up (its border in the pixels) with the Speck's
-- line on the screen on 60 frames or more; the Bolt ran at the Speck.
-- Mutants (configure.py): toprow red at RULE top, speckweak at RULE one cell.
local H = dofile("tools/tests/lib/ot6.lua")
local GUN, SPECK, BODY, BAY, BOLT = 0x145, 0x146, 0x113, 0x147, 0x02
local function slotOf(sp)
  for k = 0, 5 do
    if (H.readByte(0x3AA8 + 2 * k) & 1) == 1 and H.readWord(0x57C0 + 2 * k) == sp then return k end
  end
end
local function ent(sp) local k = slotOf(sp); return k and 8 + 2 * k end
local function up(k) return k and (H.readByte(0x201E) >> k) & 1 == 1 and (H.readByte(0x3EEC + 2 * k) & 0xC2) == 0 end

local HOLD, S = false, { frames = 0, boxed = 0, over = 0, worst = nil }
emu.addEventCallback(function()
  if not HOLD or not H.battleActive() then return end
  -- declared staging: the fight lasts
  for s = 0, 3 do if H.readWord(0x3BF4 + s * 2) > 0 then H.writeWord(0x3BF4 + s * 2, 9999) end end
  for _, sp in ipairs({ BODY, BAY }) do
    local e = ent(sp)
    if e and H.readWord(0x3BF4 + e) > 0 then H.writeWord(0x3BF4 + e, 3000) end
  end
end, emu.eventType.startFrame)
-- the message box in the pixels: its white top edge on frame-buffer row 15, its
-- blue fill on row 41 and the black under it on row 46, right across
local function boxUp(buf, width)
  for _, x in ipairs({ 20, 60, 200, 236 }) do
    local top, blue, under = buf[15 * width + x + 1] & 0xFFFFFF, buf[41 * width + x + 1] & 0xFFFFFF,
      buf[46 * width + x + 1] & 0xFFFFFF
    if top ~= 0xFFFFFF or under ~= 0 or blue == 0 or (blue & 0xFF) <= 2 * (blue >> 16) + 40 then return false end
  end
  return true
end
emu.addEventCallback(function()
  local sum = H.hudScreen.last
  if not HOLD or not H.battleActive() or not sum or H.hudScreen.lastFrame == S.counted then return end
  S.counted = H.hudScreen.lastFrame
  local k = slotOf(SPECK)
  if not up(k) or not H.frameDrawn() then return end
  local cur = H.readWord(H.HUD_SHADOW + 14 * k)
  if cur == 0 then return end
  local x = ((cur - 1) & 31) * 8
  for _, f in ipairs(sum.leadsFound or {}) do
    -- (the one lead in the Speck's column in the screen's upper third)
    if math.abs(f[1] - x) <= 1 and f[2] < 80 then
      S.frames = S.frames + 1
      local boxed = boxUp(emu.getScreenBuffer(), emu.getScreenSize().width)
      if boxed then S.boxed = S.boxed + 1 end
      if f[2] < 46 then S.over = S.over + 1; S.worst = S.worst or { H.frame, f[2] } end
      if boxed and (S.boxed == 20 or S.boxed == 59) then H.screenshot("speck_box" .. S.boxed) end
    end
  end
end, emu.eventType.endFrame)

local spellAt = nil
emu.addMemoryCallback(function()
  local x = emu.getState()["cpu.x"] & 0xFF
  if x < 8 and H.readByte(0xB5) == 0x02 and H.readByte(0xB6) == BOLT then
    spellAt = { f = H.frame, mons = H.readByte(0xB9) }
  end
end, emu.callbackType.exec, H.sym("ExecCmd@battle_code"), H.sym("ExecCmd@battle_code"))

local function caster()     -- a standing member whose window has Magic
  for s = 0, 3 do
    local id = H.readByte(0x3ED8 + 2 * s)
    if id ~= 0xFF and H.readWord(0x3BF4 + 2 * s) > 0 then
      for c = 0, 3 do if H.readByte(0x202E + s * 12 + c * 3) == 0x02 then return id, s end end
    end
  end
end
local who, seat, before
local function cells(k)     -- the Speck's line: the weakness cells that draw something
  local n, cur = 0, H.readWord(H.HUD_SHADOW + 14 * k)
  for i = 1, 4 do
    local w = emu.readWord((cur + i) * 2, emu.memType.snesVideoRam)
    if w ~= 0x01EE and (w & 0xFF) ~= 0xFF then n = n + 1 end
  end
  return n
end

H.run({ maxFrames = 60000 }, {
  H.waitFrames(20),
  H.call(function() H.hudScreenWatch() end),
  H.loadState("build/states/airforce_entry.mss.lua"),
  H.waitUntil(function() return H.battleActive() end, 3000, "the Air Force's battle is up", 2),
  H.call(function()
    who, seat = caster()
    H.assertEq(who ~= nil, true, "the fixture seats a member with Magic (gen_fc_landing's TERRA)")
    H.assertEq(slotOf(SPECK), nil, "control: the Speck is not on the field as the battle opens")
    HOLD = true
    H.writeWord(0x3BF4 + ent(GUN), 1)
  end),
  H.lazy(function()
    return H.kitBattle({ { who = who, cmd = 0x00, boost = 0, slot = slotOf(GUN) } }, { idle = "defend", care = false,
      maxFrames = 20000, giveUp = function() return S.boxed >= 60 end })
  end),
  H.call(function()
    local k = slotOf(SPECK)
    H.log(string.format("[speck] on the field in slot %s; its line found on %d drawn frames, %d of them with the "
      .. "message box up, %d over the box's rows%s", tostring(k), S.frames, S.boxed, S.over,
      S.worst and string.format(" (first f%d, buffer row %d)", S.worst[1], S.worst[2]) or ""))
    H.assertEq(S.boxed >= 60, true, "control: the message box up with the Speck's line on the screen, 60 frames")
    H.assertEq(S.over, 0, "RULE top: the Speck's line never lies on the message box's rows")
    local prop = H.readRomByte((H.sym("MonsterProp") & 0x3FFFFF) + SPECK * 32 + 25)
    H.log(string.format("[speck] elements $%02X in the ROM, $%02X in battle; weakness cells drawn %d", prop,
      H.readByte(0x3BE0 + ent(SPECK)), cells(k)))
    H.assertEq(prop | H.readByte(0x3BE0 + ent(SPECK)), 0, "RULE one cell: the Speck is weak to no element")
    H.assertEq(cells(k), 1, "RULE one cell: its line shows one weakness, any weapon")
    -- declared staging: Bolt in the caster's list, whatever the play taught
    for i = 0, 53 do
      local at = H.readWord(0x302C + seat * 2) + i * 4 + 4
      if H.readByte(at) == 0xFF and not before then
        H.writeByte(at, BOLT); H.writeByte(at + 1, 0x00); H.writeByte(at + 2, 0x21); H.writeByte(at + 3, 6)
        before = {}
      elseif H.readByte(at) == BOLT then before = {}; break end
    end
  end),
  H.lazy(function()
    local e = ent(SPECK)
    before = { sh = H.readByte(0x3E38 + e), elem = H.readByte(0x3E89 + e), cls = H.readByte(0x3E9D + e) }
    return H.kitBattle({ { who = who, cmd = 0x02, spell = BOLT, boost = 0, slot = slotOf(SPECK) } }, { idle = "defend",
      care = false, maxFrames = 9000, giveUp = function() return spellAt ~= nil and H.frame >= spellAt.f + 240 end })
  end),
  H.call(function()
    local e = ent(SPECK)
    H.assertEq(spellAt ~= nil and (spellAt.mons >> slotOf(SPECK)) & 1 == 1, true, "control: the Bolt ran at the Speck")
    H.log(string.format("[speck] the Bolt: shields %d -> %d, revealed elements $%02X -> $%02X", before.sh,
      H.readByte(0x3E38 + e), before.elem, H.readByte(0x3E89 + e)))
    H.assertEq(H.readByte(0x3E38 + e), before.sh, "RULE bolt: it takes no shield")
    H.assertEq(H.readByte(0x3E89 + e), before.elem, "RULE bolt: and reveals nothing")
  end),
  H.lazy(function()
    return H.kitBattle({ { who = who, cmd = 0x00, boost = 0, slot = slotOf(SPECK) } }, { idle = "defend", care = false,
      maxFrames = 9000, giveUp = function()
        local e = ent(SPECK)
        return e == nil or H.readByte(0x3E38 + e) < before.sh or H.readByte(0x3E88 + e) > 0
      end })
  end),
  H.call(function()
    local e = ent(SPECK)
    H.assertEq(e == nil or H.readByte(0x3E38 + e) < before.sh or H.readByte(0x3E88 + e) > 0, true,
      "RULE weapon: a Fight takes the Speck's shield")
    HOLD = false
  end),
})
