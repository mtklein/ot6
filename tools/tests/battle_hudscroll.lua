-- @suite savestate=kolts_cave
-- battle_hudscroll: the shield lines never ride a critical hit's scroll of the
-- battlefield's text layer (#573, A1).
--
-- A critical hit's flash scrolls bg3 (h $FF28, v $FFAA) in 8x8 mode, so the
-- flush's 16x16 test (battle_hudanim16) does not see it: the lines are placed
-- for the resting scroll and would ride it 40 px right and 86 px up.  The
-- flush takes them out of that map while either scroll is nonzero
-- (Ot6BgHudFlush_ext, @flushscroll), and they are shown from a map of their own,
-- at rest (#590, ot6_raster.asm).
--
-- The mutant hudscroll (the two loads dropped) used to be held red on the
-- Vargas leg, whose fights show the scroll only when the draw deals a
-- critical hit: on v0.57's line it dealt none and the mutant passed
-- (build/attempts/wt/v057-rc/vargas_hudscroll_green.log).  Here every hit is
-- critical: from kolts_cave, EDGAR holds a Rune Edge, which spends MP for a
-- critical hit.  DECLARED writes (state_write_waivers.txt): the Rune Edge in
-- his hand before the encounter, his MP and the monsters' HP in the battle.
-- Everyone Fights; every frame is held to the screen's invariant
-- (H.hudScreenWatch) through three critical hits.
-- Controls: each scrolled the layer, in 8x8 mode, under a live line.
local H = dofile("tools/tests/lib/ot6.lua")
local EDGAR, RUNE_EDGE = 0x04, 0x0C
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local crits, flashes, inFlash, frames = 0, 0, false, 0

-- a swing drawn with the critical flag ($2C6E.5) by a character
emu.addMemoryCallback(function()
  if (H.readByte(0x2C6E) & 0xA0) == 0x20 then crits = crits + 1 end
end, emu.callbackType.exec, H.sym("Ot6SwingPal_ext"), H.sym("Ot6SwingPal_ext"))
emu.addEventCallback(function()
  if not H.battleActive() then return end
  local live = false
  for s = 0, 5 do live = live or H.readWord(H.shadowLine(s)) ~= 0 end
  local on = live and ((H.readByte(0x4AF5) | H.readByte(0x4AF7)) ~= 0) and (H.readByte(0x896F) & 0x40) == 0
    and (H.readByte(0x898D) & 0x04) ~= 0
  if on then frames = frames + 1 end
  if on and not inFlash then flashes = flashes + 1 end
  inFlash = on
end, emu.eventType.endFrame)

local ph = 0
H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState("build/states/kolts_cave.mss.lua"),
  H.waitFrames(20),
  H.call(function()
    H.writeByte(0x1600 + 37 * EDGAR + 0x1F, RUNE_EDGE)
    H.hudScreenWatch()
  end),
  H.paceToEncounter("hudscroll", 0),
  H.call(function()
    local e
    for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == EDGAR then e = s end end
    H.assertEq(e ~= nil and H.readByte(0x3CA8 + e * 2), RUNE_EDGE, "EDGAR is seated with the Rune Edge")
  end),
  H.driveUntil(function() return crits >= 3 and flashes >= 3 and not inFlash end, 20000, {
    H.call(function()
      for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == EDGAR then H.writeWord(0x3C08 + s * 2, 99) end end
      for s = 0, 5 do if H.monStanding(s) then H.writeWord(0x3BFC + s * 2, 30000) end end
      ph = (ph + 1) % 12
      local st = H.readByte(MSTATE)
      if H.readByte(MENU) == 0 or ph >= 4 or st == 0x01 then H.setPad({}); return end
      -- Fight: up to the top of the command window, A, A at the target
      local row = H.readByte(0x890F + (H.readByte(ACTOR) & 3)) & 3
      local btn = "b"
      if st == 0x38 then btn = "a" elseif st == 0x05 then btn = row > 0 and "up" or "a" end
      H.setPad({ [btn] = true })
    end),
  }, "three critical hits"),
  H.release(),
  H.waitFrames(30),
  H.call(function()
    local S = H.hudScreen
    H.log(string.format("[hudscroll] %d critical swing(s), the layer scrolled %d time(s) in 8x8 mode under a live line, "
      .. "%d frames; %d battle frames checked, %d with a violation", crits, flashes, frames, S.frames, S.bad))
    H.assertEq(frames >= 30, true, "control: the critical hits scrolled bg3 in 8x8 mode under a live line")
    H.assertEq(S.bad, 0, "RULE scroll: no shield line moves with the field's text layer")
  end),
})
