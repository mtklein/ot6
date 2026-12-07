-- @suite savestate=whelk_entry slow
-- battle_hudclobber: a battle dialogue must never leave the under-enemy HUD
-- drawing from blanked glyph tiles, which shows as junk over and around the
-- enemies.
--
-- window_mess_open_init (_c142e4) opens a battle dialog by ClearDlgGfxBuf-ing
-- the whole small font and re-uploading it to vram $5800, which zeroes OT6's
-- borrowed HUD glyph tiles ($64-$79, $eb-$fd, all blank in the vanilla
-- font).  Only the dialog close (_c143b9) re-flags the OT6 re-lay; the open
-- does not, and the window keeps re-uploading as it prints.  So from a
-- dialog opening until its close re-lay finishes, and for the whole fight
-- when the script never issues a close, the HUD map still points at those
-- now-blank tiles, and the shield/break/'?' cells render as junk.
--
-- The fix (Ot6BgHudFlush_ext veil): while a dialog window is up (w7e64d5) or a
-- font re-lay is in flight (OT6_FONTDIRTY), the flush writes vanilla's $01ee
-- fill over the HUD lines instead of their cells, the same veil an entry or
-- exit animation gets, so the HUD is hidden rather than junk and repaints
-- once the tiles are whole.
--
-- The invariant, asserted every frame of a fight that opens a dialogue: no bg3
-- field-map cell may hold an OT6 glyph char whose tile data is, that frame,
-- clobbered (that is, different from its bank-F0 source).  Positive control:
-- the dialogue must have clobbered the tiles (tileDirty frames > 0),
-- otherwise the hazard was never exercised.
--
-- The fight is the Whelk's (whelk_entry), whose opening dialogues are the ones battle_dlgmenu checks the font
-- across.  It was the Narshe flashback's (moogle_entry) until v0.45, when the flashback soldiers became a
-- cutscene body with no shields (break-coverage-wob.md section 18): that fight draws no HUD, so the positive
-- control below could never hold there.
--
--   tools/tests/run.sh tools/tests/battle_hudclobber.lua   (needs whelk_entry.mss)
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/whelk_entry.mss.lua"
local WHELK = { [0x0134] = true }
local VR, ROM = emu.memType.snesVideoRam, emu.memType.snesPrgRom

-- OT6 glyph cells + their rom source: H.ot6FontCells, the one model of what
-- each OT6 cell must hold.  Re-read every scan, because a monster slot's
-- shield-count cell holds the tile for that slot's live count (#292).
local allCells, claimed = {}, {}
local function findRom()
  allCells, claimed = {}, {}
  for c, t in pairs(H.ot6FontCells()) do allCells[c] = t.rom; claimed[c] = true end
  claimed[0xbf]=true                     -- '?' (vanilla's own glyph; a HUD char)
end
local function tileClobbered(cell)
  local rb = allCells[cell]; if not rb then return false end
  for i=0,15 do if emu.read(0xB000+cell*16+i, VR) ~= emu.read(rb+i, ROM) then return true end end
  return false
end
local function fieldBaseW() local r=H.readByte(0x897b); return (r-(r%4))*256 end
-- (junk cells this frame, whether any OT6 tile is clobbered this frame)
local function scan()
  findRom()
  local dirty = {}
  local anyDirty = false
  for c in pairs(allCells) do if tileClobbered(c) then dirty[c]=true; anyDirty=true end end
  if not anyDirty then return 0, false end
  local bw, n = fieldBaseW(), 0
  for w=0,0x3ff do
    local lo,hi = emu.read((bw+w)*2,VR), emu.read((bw+w)*2+1,VR)
    if (hi&0x01)==1 and claimed[lo] and dirty[lo] then n=n+1 end
  end
  return n, true
end

-- scanline instrument: the dialogue's font re-lay slices run on the same
-- NMIs as the veiled line flush, so this fight also exercises the
-- flush-timing invariant, which is asserted below to stay in vblank.
local armed = false
local rec, cur = {}, nil
local function sl() return emu.getState()["ppu.scanline"] end
local function norm(v) if v == nil then return -1 end return (v < 100) and v + 262 or v end
emu.addMemoryCallback(function() if armed then cur = { fe = -1, id = -1 }; rec[#rec+1] = cur end end,
  emu.callbackType.exec, 0xC10BA7, 0xC10BA7)
emu.addMemoryCallback(function() if armed and cur then cur.fe = sl() end end,
  emu.callbackType.exec, 0xC10C1B, 0xC10C1B)
emu.addMemoryCallback(function() if armed and cur then cur.id = sl() end end,
  emu.callbackType.exec, H.sym("Ot6ScreenOn"), H.sym("Ot6ScreenOn"))

local junkFrames, tileDirtyFrames, maxJunk, worstFrame = 0, 0, 0, -1
local hudEverWhole = false     -- some frame drew the HUD from intact tiles
                               -- (the repaint witness)
local worstFe, worstId, spillFrames = 0, 0, 0
local function sample()
  local r = rec[#rec]
  if r then
    local fe, id = norm(r.fe), norm(r.id)
    if fe > worstFe then worstFe = fe end
    if id > worstId then worstId = id end
    if fe > 261 or id > 261 then spillFrames = spillFrames + 1 end
  end
  local j, td = scan()
  if td then tileDirtyFrames = tileDirtyFrames + 1 end
  if not td and j == 0 and H.fieldHudPresent() then hudEverWhole = true end
  if j > 0 then
    junkFrames = junkFrames + 1
    if j > maxJunk then maxJunk, worstFrame = j, H.frame end
    if junkFrames <= 3 then
      H.log(string.format("VIOLATION f=%d %d hud cell(s) render a clobbered tile "
        .. "(w7e64d5=%02x veil=%02x fontdirty=%02x)", H.frame, j,
        H.readByte(0x64d5), H.readByte(0x57be), H.readByte(0x57b9)))
      H.screenshot(string.format("hudclobber_junk_f%d", H.frame))
    end
  end
end

H.run({ maxFrames=24000 }, {
  H.waitFrames(20), H.loadState(STATE), H.waitFrames(10),
  -- battle_dlgmenu's walk onto the Whelk's trigger
  (function()
    local aPhase = 0
    return H.driveUntil(function() return H.battleLoadStarted() and H.formationHas(WHELK) end, 2200, {
      H.call(function()
        aPhase = (aPhase + 1) % 8
        if H.battleLoadStarted() then H.setPad({}); return end
        if H.dialogWaiting() then H.setPad(aPhase < 4 and { "a" } or {}); return end
        if not H.hasControl() or not H.tileAligned() then H.setPad({}); return end
        H.setPad(H.fieldY() <= 5 and { down = true } or { up = true })
      end),
    }, "the Whelk fight starts")
  end)(),
  H.call(function() H.setPad({}) end),
  H.waitUntil(function() return H.battleActive() end, 1200, "battle up", 10),
  H.waitFrames(120),
  H.call(function()
    findRom()
    H.log("[hudclobber] formation " ..
      string.format("%04X %04X %04X %04X %04X %04X", table.unpack(H.formationWords())))
    H.assertEq(H.monstersPresent() > 0, true, "a live formation (enemies present)")
    armed = true
  end),
  -- ride the fight, tapping A to advance its dialogue (which clobbers the
  -- font) and to fire the magitek beams, sampling the invariant every frame
  (function()
    local f=0
    return H.driveUntil(function() f=f+1; return f>5000 end, 5300, {
      H.call(function()
        if H.readByte(0x7bca)~=0 and f%40<4 then H.setPad({"a"})
        elseif H.dialogWaiting() and f%20<3 then H.setPad({"a"}) else H.setPad({}) end
        sample()
      end),
      H.waitFrames(1),
    }, "dialogue fight soak")
  end)(),
  H.call(function()
    armed = false
    H.log(string.format("[hudclobber] frames sampled, tileDirtyFrames=%d junkFrames=%d maxJunk=%d",
      tileDirtyFrames, junkFrames, maxJunk))
    H.log(string.format("[hudclobber] NMI tail: worstFlushEnd=%d worstPostInidisp=%d spillFrames=%d (records=%d)",
      worstFe, worstId, spillFrames, #rec))
    -- the flush and INIDISP stay in vblank even with a re-lay slice on the
    -- same NMI as the veiled line flush
    H.assertEq(#rec >= 500, true, "scanline instrument recorded the fight (got " .. #rec .. ")")
    H.assertEq(spillFrames, 0, string.format(
      "every NMI tail stayed in vblank [<=261] (worstFlushEnd=%d worstPostInidisp=%d)",
      worstFe, worstId))
    -- positive control: the dialogue did blank our tiles, so the hazard was
    -- present
    H.assertEq(tileDirtyFrames > 200, true,
      "the battle dialogue clobbered the OT6 glyph tiles (tileDirtyFrames=" ..
      tileDirtyFrames .. ") -- else this fight never exercised the hazard")
    -- the invariant: never draw the HUD from a clobbered tile
    H.assertEq(junkFrames, 0, string.format(
      "the HUD never rendered break/shield/icon glyphs from blanked tiles "
      .. "(junkFrames=%d, worst %d cells at f%d)", junkFrames, maxJunk, worstFrame))
    H.assertEq(hudEverWhole, true,
      "the HUD rendered from whole tiles at least once during the soak -- " ..
      "a permanent veil or a deleted under-enemy HUD fails here")
    H.screenshot("hudclobber_final")
  end),
})
