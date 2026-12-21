-- gen_wob_moogle_lost.lua -- a branch beside the Moogle defense (Narshe's mines, the opening hour): a wave LOST,
-- then the line broken.  Boots `moogle_defense` (gen_moogle: map 51, LOCKE's three moogle squads parked, the
-- six guard marches walking, $012E set, the Marshal waiting at (15,40)) and plays hands-off: no step and no
-- battle command, so each wave that reaches a squad wins its collision battle.
--   * The wave loss path OT6 edited (event_main.asm `_ccaaba`, f51105eb2): the four slots back at 1 HP with no
--     status, the squad benched at (14,11), and -- OT6's two bytes -- `fade_in` / `wait_fade`, so the field is
--     lit again after the Annihilated screen (vanilla left it black while the defense played on).  Read on every
--     frame after each loss: the screen's brightness and the party's control.
--   * A guard through to TERRA: `_cccb82` ("LOCKE: Couldn't hold out...?!") and the GameOver script, played to
--     the screen `restore_save` leaves the player on.
-- No leg boots what it leaves (the state `wob_moogle_lost`): gen_moogle goes on from its own run.
local H = dofile("tools/tests/lib/ot6.lua")

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end

local GO = H.sym("GameOver")
local goEntered, goFrame = false, nil
emu.addMemoryCallback(function()
  local pc = H.readByte(0x00e5) | (H.readByte(0x00e6) << 8) | (H.readByte(0x00e7) << 16)
  if (pc == GO or pc == GO + 1) and not goEntered then goEntered, goFrame = true, H.frame end
end, emu.callbackType.read, GO, GO)
local TITLE = H.sym("TitleScreen")
local titleAt = nil
emu.addMemoryCallback(function()
  if goEntered and not titleAt then titleAt = H.frame end
end, emu.callbackType.exec, TITLE, TITLE)

-- The defense played hands-off.  Each loss: the idle squad falls (the run canary counts the wipe), the body
-- answers it as the scripted loss it is, A through the Annihilated screen, then the field's brightness and
-- control are read on every frame until both are back (or the window runs out: a black field is the fault
-- f51105eb2 fixed).
local losses, fights, dialogs = {}, 0, 0
local function hold()
  local battN, ph, cur, wipeN = 0, 0, nil, 0
  local lastF = -1000
  return H.driveUntil(function()
    return goEntered
  end, 120000, {
    H.call(function()
      -- the canary counts a wipe only once LoseBattle's bit or 1800 frames say so; a person sees the
      -- Annihilated banner first (every seat at 0 HP) and presses on: whichever comes first is the loss
      if (H.gameOverFired or 0) > 0 and not goEntered then
        H.scriptedLossAnswered("gen_wob_moogle_lost: a wave's collision battle, lost hands-off")
        H.thawPad()
      end
      -- A wiped table reads as no battle to M.battleLoadStarted (#163), and the lib's wipe verdict does not
      -- read a squad of moogles (their actor bytes are past 15): the Annihilated banner is the battle table
      -- gone quiet for 120 frames with the field not handed back.  The banner holds until a press; the loss
      -- path's bench, (14,11), says the field is back.
      local live = H.battleLoadStarted()
      battN = live and battN + 1 or 0
      if battN == 3 then
        fights = fights + 1
        local w = H.formationWords()
        H.log(string.format("[lost] battle #%d up f%d party %d at (%d,%d), $1fa2=%02X, formation %04X %04X %04X %04X "
          .. "%04X %04X (pick %d)", fights, H.frame, H.readByte(0x1a6d), H.fieldX(), H.fieldY(),
          H.readByte(0x1fa2), w[1], w[2], w[3], w[4], w[5], w[6], H.readWord(0x11e0)))
        if fights == 1 then H.screenshot("wob_moogle_lost_battle1") end
        cur = { n = fights, up = H.frame }
      end
      local inBattle = live
      if cur and not cur.wiped and not live then
        wipeN = H.hasControl() and 0 or wipeN + 1
        inBattle = not H.hasControl()
        if wipeN >= 120 then
          cur.wiped = H.frame
          H.log(string.format("[lost] battle #%d: the squad fell, the Annihilated banner up at f%d", cur.n, H.frame))
          if cur.n == 1 then H.screenshot("wob_moogle_lost_annihilated") end
        end
      end
      if cur and cur.wiped and not cur.back and not live then
        inBattle = not (H.fieldX() == 14 and H.fieldY() == 11)
      end
      if inBattle then
        if cur and cur.wiped then ph = (ph + 1) % 8; H.setPad(ph < 4 and { "a" } or {}) else H.setPad({}) end
        return
      end
      if cur and cur.wiped and not cur.back then
        cur.back = H.frame
        cur.trace = {}
      end
      if cur and cur.back and not cur.done then
        local b = bright()
        local tr = cur.trace
        if #tr == 0 or tr[#tr].b ~= b then tr[#tr + 1] = { b = b, f = H.frame - cur.back } end
        if b >= 15 and not cur.lit then cur.lit = H.frame - cur.back end
        if H.hasControl() and not cur.ctl then cur.ctl = H.frame - cur.back end
        if not cur.bench and H.fieldX() == 14 and H.fieldY() == 11 then cur.bench = H.readByte(0x1a6d) end
        if (cur.lit and cur.ctl) or H.frame - cur.back >= 900 or H.battleLoadStarted() then
          cur.done = true
          H.screenshot(string.format("wob_moogle_lost_back%d", cur.n))
          local t = {}
          for _, e in ipairs(tr) do t[#t + 1] = string.format("+%d:%d", e.f, e.b) end
          H.log(string.format("[lost] battle #%d's loss path (_ccaaba): field back f%d; brightness by frame %s; lit "
            .. "at %s, control at %s; benched party %s; party %d at (%d,%d)", cur.n, cur.back, table.concat(t, " "),
            tostring(cur.lit), tostring(cur.ctl), tostring(cur.bench), H.readByte(0x1a6d), H.fieldX(), H.fieldY()))
          losses[#losses + 1] = cur
        end
      end
      if H.dialogWaiting() then
        if H.frame - lastF > 60 then
          dialogs = dialogs + 1
          H.log(string.format("[lost] dialog %d at f%d (%d,%d) party %d", dialogs, H.frame, H.fieldX(), H.fieldY(),
            H.readByte(0x1a6d)))
          H.screenshot(string.format("wob_moogle_lost_dialog%d", dialogs))
        end
        lastF = H.frame
        ph = (ph + 1) % 16
        H.setPad(ph < 4 and { "a" } or {})
        return
      end
      H.setPad({})
    end),
  }, "the defense, hands-off, to the GameOver script")
end

-- After GameOver: the rest-in-peace scene on map 5, then `restore_save` (RestartGame -> LoadSavedGame_ext): the
-- battery's last save is loaded and the field handed back, or, with no save in the battery, the title.  A person
-- presses A on the dialog; the canary froze the pad as the script was entered, and the body thaws it: this run
-- means the loss.
local backAt = nil
local function afterGameOver()
  local ph, n = 0, 0
  return H.driveUntil(function()
    if not backAt and ((map() ~= 5 and map() ~= 51 and H.hasControl() and bright() >= 15) or titleAt) then
      backAt = n
    end
    return backAt ~= nil and n >= backAt + 240
  end, 4000, {
    H.call(function()
      n = n + 1
      if n == 1 then
        H.thawPad()
        H.log(string.format("[lost] the GameOver script entered at f%d (map %d)", goFrame or -1, map()))
      end
      for _, at in ipairs({ 200, 330 }) do
        if n == at then H.screenshot("wob_moogle_lost_over" .. at) end
      end
      if n % 60 == 0 then
        H.log(string.format("[lost] +%d f%d map=%d br=%d dlg=%s ev=%s ctl=%s title=%s", n, H.frame, map(), bright(),
          tostring(H.dialogWaiting()), tostring(H.eventRunning()), tostring(H.hasControl()), tostring(titleAt)))
      end
      if titleAt then H.thawPad(); H.setPad({}); return end
      if H.dialogWaiting() then ph = (ph + 1) % 16; H.setPad(ph < 4 and { "a" } or {}) else H.setPad({}) end
    end),
  }, "the game over, to the screen it leaves")
end

H.run({ maxFrames = 200000, allowGameOver = true }, {
  H.loadState("build/states/moogle_defense.mss.lua"),
  H.waitFrames(10),
  H.call(function()
    H.assertEq(map(), 51, "booted on map 51 (gen_moogle's moogle_defense)")
    H.assertEq(sw(0x012E), 1, "the defense is live, $012E (gen_moogle's moogle_defense)")
    H.assertEq(sw(0x0631), 1, "the defense is not won, $0631 (gen_moogle's moogle_defense)")
    H.screenshot("wob_moogle_lost_boot")
  end),
  hold(),
  H.call(function()
    H.log(string.format("[lost] %d battle(s), %d lost; the GameOver script entered at f%d", fights, #losses,
      goFrame or -1))
    H.assertEq(#losses > 0, true, "at least one wave battle was lost before the GameOver")
    for _, l in ipairs(losses) do
      H.assertEq(l.lit ~= nil, true, string.format("battle #%d's loss path lit the field again (_ccaaba's fade_in)",
        l.n))
      H.assertEq(l.ctl ~= nil, true, string.format("battle #%d's loss path handed the party back", l.n))
    end
  end),
  afterGameOver(),
  H.call(function()
    H.log(string.format("[lost] after the game over: %s; map %d (%d,%d), brightness %d, field control %s",
      titleAt and string.format("the title at f%d", titleAt) or "the last save reloaded", map(), H.fieldX(),
      H.fieldY(), bright(), tostring(H.hasControl())))
    H.screenshot("wob_moogle_lost_after")
  end),
  H.saveState("wob_moogle_lost.mss"),
  H.logStep(function()
    return string.format("wob_moogle_lost generated: %d battles, %d lost, GameOver at f%d", fights, #losses,
      goFrame or -1)
  end),
})
