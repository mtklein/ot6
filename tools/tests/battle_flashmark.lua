-- @suite savestate=moogle_entry
-- battle_flashmark.lua -- a body with no gauge shows no mark (the owner's report from play, 2026-11-28).  Terra's
-- flashback fight (battle 115, three soldiers of species $0179, a scene with no shield rows) holds its soldiers
-- Stopped (status 3 bit $10), and Ot6MarkStage (ot6_pin.asm) staged the Stop mark, Shadow's "pinned" knife, for any
-- live line, shield row or not: each soldier showed the knife floating beside it.  Ot6MarkStage now sends a
-- shieldless, unbroken gauge (Ot6ShownGauge's value & $BF = 0) to no mark, the trap's and the fuse's alike.
--
-- Boots moogle_entry (Narshe, before the flashback's trigger), holds up into the trigger and pages the scene into
-- the fight, then watches it: on every frame of the fight, for each soldier on the field, OT6_MARKCELL is 0 and the
-- VRAM cell two before its line's anchor holds no mark word (the dagger, the knife, the fuse's "!").  Positive
-- controls: every soldier is seen Stopped while watched, and its HUD line is live (an anchor) on some of those
-- frames, so the VRAM read is not vacuous.  The other half, a Stopped body WITH a gauge still shows the knife, is
-- battle_shadowpin's (its pinned cases, read from VRAM).
-- Mutant (tools/build/mutant_rom.py; build/attempts/wt/v053-whelk-vanilla/mutants/): flash_mark (Ot6MarkStage+18=EAEA:
-- the new test's branch made two nops, the bug back) is red at the screen watch's mark rule ("is staged for
-- monster"; configure.py flashmark_nogaugemark): the watch reads the same OT6_MARKCELL on the same frame.
-- Nothing is written: a played fight, read only.
local H = dofile("tools/tests/lib/ot6.lua")
-- #573: the whole fight held to the HUD's screen watch, whose no-gauge rule says a soldier (species $0179, no
-- gauge) shows no line, no mark and no gauge cell on any frame (mutants nogaugelead and nogaugemark, red)
OT6_HUDSCREEN = true
local STATE = "build/states/moogle_entry.mss.lua"

local SOLDIER = 0x179
local STOP = 0x10
local MARKCELL, SHADOWL = 0x7EEF16, 0x7EECF1
local MARK_WORDS = { [0x21D8] = "the dagger", [0x2174] = "the knife", [0x29BE] = "the fuse's !" }

local watching, frames = false, 0
local seen = {}     -- per slot: { stopped = frames Stopped, anchored = frames Stopped with a live anchor }
local function soldierSlots()
  local t = {}
  local alive = H.readByte(0x3A75)
  for s = 0, 5 do
    if (alive >> s) & 1 == 1 and H.readWord(0x57C0 + s * 2) == SOLDIER then t[#t + 1] = s end
  end
  return t
end
local markSeen = nil
emu.addEventCallback(function()
  if not watching then return end
  frames = frames + 1
  for _, s in ipairs(soldierSlots()) do
    seen[s] = seen[s] or { stopped = 0, anchored = 0 }
    local st3 = H.readByte(0x3EF8 + 8 + 2 * s)
    local cell = H.readByte(MARKCELL + s)
    if cell ~= 0 then
      -- the screen watch's mark rule ("a mark ... is staged for monster k ...
      -- which has no gauge") judges this same cell on this same frame and
      -- fails the run at its end; this suite's own copy only names it, so the
      -- run's red line is the watch's (mutant nogaugemark)
      markSeen = markSeen or string.format("f%d: a mark is staged for a soldier (slot %d's OT6_MARKCELL $%02X, "
        .. "status 3 $%02X)", H.frame, s, cell, st3)
      if not H.hudScreen.on then
        H.assertEq(cell, 0, string.format("f%d: no mark is staged for a soldier (slot %d's OT6_MARKCELL, status 3 "
          .. "$%02X)", H.frame, s, st3))
      end
    end
    local cur = H.readWord(SHADOWL + s * 14)
    local anchored = cur ~= 0 and (cur & 0x1F) >= 2
    if anchored then
      local w = emu.readWord((cur - 2) * 2, emu.memType.snesVideoRam)
      if MARK_WORDS[w] then
        -- (the watch's no-gauge rule reads this cell too: "has no gauge, but
        -- its line's cell -2 ... draws"; with the watch on, its line is red)
        markSeen = markSeen or string.format("f%d: a mark tile ($%04X) stands before soldier slot %d's line", H.frame,
          w, s)
        if not H.hudScreen.on then
          H.assertEq(MARK_WORDS[w], nil, string.format("f%d: no mark tile stands before soldier slot %d's line in "
            .. "VRAM (word $%04X)", H.frame, s, w))
        end
      end
    end
    if st3 & STOP ~= 0 then
      seen[s].stopped = seen[s].stopped + 1
      if anchored then seen[s].anchored = seen[s].anchored + 1 end
    end
  end
end, emu.eventType.endFrame)

H.run({ maxFrames = 20000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.driveUntil(function() return H.battleLoadStarted() end, 12000, {
    H.hold({ "up" }), H.waitFrames(12), H.release(), H.waitFrames(2),
    H.pressButtons({ "a" }, 4), H.waitFrames(6),
  }, "the flashback's trigger opens its fight"),
  H.waitUntil(function() return H.battleActive() end, 1200, "the flashback fight is up", 10),
  H.call(function()
    local n = 0
    for _, w in ipairs(H.formationWords()) do if w == SOLDIER then n = n + 1 end end
    H.assertEq(n, 3, "the fight is the flashback's: three soldiers of species $0179")
    watching = true
  end),
  -- the fight plays itself as a scene: A pages its lines and confirms any command window; watched to its end
  (function()
    local g = 0
    return H.driveUntil(function() return not H.battleLoadStarted() end, 6000, {
      H.call(function()
        g = g + 1
        if H.readByte(0x7bca) ~= 0 and g % 40 < 4 then H.setPad({ "a" })
        elseif (H.dialogWaiting() or H.battleKeyWait()) and g % 20 < 3 then H.setPad({ "a" }) else H.setPad({}) end
      end),
    }, "the flashback fight ends")
  end)(),
  H.call(function()
    watching = false
    local n = 0
    for s, v in pairs(seen) do
      n = n + 1
      H.log(string.format("[flashmark] soldier slot %d: Stopped on %d watched frame(s), %d of them with its line "
        .. "anchored", s, v.stopped, v.anchored))
      H.assertEq(v.stopped > 0, true, string.format("soldier slot %d is Stopped in the fight (the positive control)", s))
      H.assertEq(v.anchored > 0, true, string.format("soldier slot %d's line is anchored while Stopped (the VRAM "
        .. "read is not vacuous)", s))
    end
    H.assertEq(n, 3, "all three soldiers were watched")
    if markSeen then H.log("[flashmark] " .. markSeen .. " (the screen watch's mark rule fails the run)") end
    if not markSeen then H.log(string.format("[flashmark] PASS: %d frames of the flashback fight watched; no soldier's mark staged or "
      .. "drawn", frames)) end
  end),
})
