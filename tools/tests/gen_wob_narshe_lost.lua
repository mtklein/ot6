-- gen_wob_narshe_lost.lua -- a branch beside the Battle for Narshe (WoB): the defense LOST, the way a player who
-- lets the raiders through loses it.  Boots `narshe_battle` (gen_narshe_battle: parties assigned, the twelve
-- raiders marching, $0132 set, party 1 at {20,10}, parties 2 and 3 parked at {18,10} and {22,10}) and plays
-- hands-off: no step is taken and no battle command is entered, so each raider that reaches a party wins its
-- collision battle.
--   * The collision loss path (event_main.asm `_ccc8e7`, reached from every raider's `battle 22/23/24,
--     COLLISION` when the party falls): HP 1 and no status for the four slots, the fallen party benched at the
--     {25,5} save point, the default party restored.  Read per frame after each loss: the screen's brightness
--     (the field must come back lit -- the Moogle defense's twin, `_ccaaba`, did not until f51105eb2) and the
--     party's control.
--   * A raider through to BANON: `_cccbaa` ("BANON: Couldn't hold out!?") and the GameOver script, played to
--     the screen it leaves the player on.
-- No leg boots what it leaves (the state `wob_narshe_lost`): gen_narshe_battle goes on from narshe_battle.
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

-- The defense played hands-off.  Each loss: the idle party falls (the run canary counts the wipe), the body
-- answers it as the scripted loss it is, A through the Annihilated screen, then the field's brightness and
-- control are read on every frame until both are back (or the window runs out: a black field is a fault).
local losses, fights, dialogs = {}, 0, 0
local function hold()
  local battN, ph, cur = 0, 0, nil
  local lastF = -1000
  return H.driveUntil(function()
    return goEntered
  end, 120000, {
    H.call(function()
      battN = H.battleLoadStarted() and battN + 1 or 0
      if battN == 3 then
        fights = fights + 1
        local w = H.formationWords()
        H.log(string.format("[lost] battle #%d up f%d party %d at (%d,%d), $1fa2=%02X, formation %04X %04X %04X %04X "
          .. "%04X %04X (group pick %s)", fights, H.frame, H.readByte(0x1a6d), H.fieldX(), H.fieldY(),
          H.readByte(0x1fa2), w[1], w[2], w[3], w[4], w[5], w[6], tostring(H.readWord(0x11e0))))
        if fights == 1 then H.screenshot("wob_narshe_lost_battle1") end
        cur = { n = fights, up = H.frame }
      end
      if (H.gameOverFired or 0) > 0 and cur and not cur.wiped then
        cur.wiped = H.frame
        H.log(string.format("[lost] battle #%d: the party fell at f%d", cur.n, H.frame))
        if cur.n == 1 then H.screenshot("wob_narshe_lost_annihilated") end
        H.scriptedLossAnswered("gen_wob_narshe_lost: a raider's collision battle, lost hands-off")
        H.thawPad()
      end
      if H.battleLoadStarted() then
        if cur and cur.wiped then ph = (ph + 1) % 8; H.setPad(ph < 4 and { "a" } or {}) else H.setPad({}) end
        return
      end
      -- off the battle: after a loss, watch the field come back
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
        if (cur.lit and cur.ctl) or H.frame - cur.back >= 900 or H.battleLoadStarted() then
          cur.done = true
          H.screenshot(string.format("wob_narshe_lost_back%d", cur.n))
          local t = {}
          for _, e in ipairs(tr) do t[#t + 1] = string.format("+%d:%d", e.f, e.b) end
          H.log(string.format("[lost] battle #%d's loss path: field back f%d; brightness by frame %s; lit at %s, "
            .. "control at %s; party %d at (%d,%d)", cur.n, cur.back, table.concat(t, " "), tostring(cur.lit),
            tostring(cur.ctl), H.readByte(0x1a6d), H.fieldX(), H.fieldY()))
          losses[#losses + 1] = cur
        end
      end
      if H.dialogWaiting() then
        if H.frame - lastF > 60 then
          dialogs = dialogs + 1
          H.log(string.format("[lost] dialog %d at f%d (%d,%d) party %d", dialogs, H.frame, H.fieldX(), H.fieldY(),
            H.readByte(0x1a6d)))
          H.screenshot(string.format("wob_narshe_lost_dialog%d", dialogs))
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

-- After GameOver: the rest-in-peace scene on map 5, then `restore_save` (RestartGame -> LoadSavedGame_ext):
-- the battery's last save is loaded and the player has the field again.  A person presses A on the dialog; the
-- canary froze the pad as the script was entered, and the body thaws it: this run means the loss.
local backAt = nil
local function afterGameOver()
  local ph, n = 0, 0
  return H.driveUntil(function()
    if not backAt and map() ~= 5 and map() ~= 22 and H.hasControl() and bright() >= 15 then backAt = n end
    return backAt ~= nil and n >= backAt + 120
  end, 4000, {
    H.call(function()
      n = n + 1
      if n == 1 then
        H.thawPad()
        H.log(string.format("[lost] the GameOver script entered at f%d (map %d)", goFrame or -1, map()))
      end
      for _, at in ipairs({ 200, 330 }) do
        if n == at then H.screenshot("wob_narshe_lost_over" .. at) end
      end
      if n % 60 == 0 then
        H.log(string.format("[lost] +%d f%d map=%d br=%d dlg=%s ev=%s ctl=%s", n, H.frame, map(), bright(),
          tostring(H.dialogWaiting()), tostring(H.eventRunning()), tostring(H.hasControl())))
      end
      if H.dialogWaiting() then ph = (ph + 1) % 16; H.setPad(ph < 4 and { "a" } or {}) else H.setPad({}) end
    end),
  }, "the game over, to the reloaded save")
end

H.run({ maxFrames = 200000, allowGameOver = true }, {
  H.loadState("build/states/narshe_battle.mss.lua"),
  H.waitFrames(10),
  H.call(function()
    H.assertEq(map(), 22, "booted on map 22 (gen_narshe_battle's narshe_battle)")
    H.assertEq(sw(0x0132), 1, "the defense is live, $0132 (gen_narshe_battle's narshe_battle)")
    H.screenshot("wob_narshe_lost_boot")
  end),
  hold(),
  H.call(function()
    H.log(string.format("[lost] %d battle(s), %d lost; the GameOver script entered at f%d", fights, #losses,
      goFrame or -1))
    H.assertEq(#losses > 0, true, "at least one collision battle was lost before the GameOver")
    for _, l in ipairs(losses) do
      H.assertEq(l.lit ~= nil, true, string.format("battle #%d's loss path lit the field again", l.n))
      H.assertEq(l.ctl ~= nil, true, string.format("battle #%d's loss path handed the party back", l.n))
    end
  end),
  afterGameOver(),
  H.call(function()
    H.log(string.format("[lost] after the game over: the last save reloaded, map %d (%d,%d), brightness %d, "
      .. "field control %s, party %d", map(), H.fieldX(), H.fieldY(), bright(), tostring(H.hasControl()),
      H.readByte(0x1a6d)))
    H.assertEq(sw(0x0132), 0, "the reloaded save is from before the defense ($0132 clear)")
    H.screenshot("wob_narshe_lost_reloaded")
  end),
  H.saveState("wob_narshe_lost.mss"),
  H.logStep(function()
    return string.format("wob_narshe_lost generated: %d battles, %d lost, GameOver at f%d", fights, #losses,
      goFrame or -1)
  end),
})
