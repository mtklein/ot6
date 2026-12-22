-- gen_wob_trench_actaneon.lua -- a branch beside SABIN's scenario (wt/v065-branches; the coverage survey's gap 1,
-- build/attempts/coverage-v064/REPORT.md section 3): the Serpent Trench's slot-2 fight, formation 67 (Actaneon x3 +
-- Aspik x2), which the line's dive never draws.  Boot `gau_joined` (SABIN, CYAN, GAU on the world at Crescent
-- Mountain's door), walk gen_sabin_trench's Crescent Mountain route to the helmet scene, and dive.
--
-- The draw.  The dive's `battle 21, UNDERWATER` (event_main.asm, met twice on the LEFT-held mainline) is a VEHICLE
-- command, VehicleCmd_ca (world/event.asm): slot 2 when the game clock's frame of the second ($021e, 1-60) is >= $2d as
-- the command runs, 16 frames of 60.  Each battle 21 comes after a battle 20 and a fixed run of the script, on which
-- nothing takes input but the arrows, so the frame it lands on is set by when battle 20 is left: by the A that closes
-- its last victory message, which a player may press when they like.  So the wait is worked out, not guessed.  On the
-- dive's victory messages the pad presses A at one value of the clock only (`aim`); the clock's advance from that press
-- to the battle 21 command is measured the first time each of the two is reached, and from then on the battle before it
-- is left at the value that lands the command mid-window (AIM_AT).  The first dive presses at clock 1 and
-- measures both; the next one deals 67.  (Measured on b888cc46f's ROM at 12 arrival clocks: 15 or 16 to the first
-- command and 50 to the second, so clock 1 already lands the second at 51 and the first dive deals 67 there;
-- build/attempts/wt/v065-poweron/trench/.)  (Until v0.65 the leg tried twelve fixed waits before the scene, before the fights
-- whose length scrambles them, and one line's twelve all dealt slot 1: 24 deals of 24,
-- build/attempts/wt/v065-saves/gate2.log.)
--
-- A snapshot is cut before the talk to GAU at (25,18).  A dive that meets slot 1 at both battle 21s, or loses, is
-- restarted from it (an experiment restarted, docs/TESTING.md), each after its own wait before the walk so that a lost
-- fight is not replayed; the kept play is the first dive whose battle 21 deals formation 67 and that wins it and lands
-- in Nikeah.  How many dives that took, and every wait, are in the log (`[trench67]`).  A battle-21 deal is read at the
-- battle's load from $11E0 (the formation VehicleCmd_ca stored).
--
-- Leaves `wob_trench_actaneon` on the Nikeah dock (map 187).  Nothing boots it; gen_sabin_trench goes on from
-- gau_joined.
local H = dofile("tools/tests/lib/ot6.lua")
local DOOR = "build/states/gau_joined.mss.lua"

local function mapIdx() return H.readWord(0x1f64) & 0x3FF end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end
local function inParty(c) return (H.readByte(0x1850 + c) & 0x07) ~= 0 end
local function monPresent(i) return H.readByte(0x3aa8 + i * 2) % 2 == 1 end
local CH_SEL, CH_MAX = 0x056E, 0x056F
local TONIC, POTION, FENIX_DOWN = 0xE8, 0xE9, 0xF0
local ANTIDOTE, REMEDY = 0xF2, 0xF5
local SHOP_PROP = H.sym("ShopProp") & 0x3FFFFF   -- shop_prop.dat: 9 bytes per shop, items at +1
local function shopRow(shop, row) return H.readRomByte(SHOP_PROP + shop * 9 + 1 + row) end
local function inBattle()
  for i = 0, 3 do
    local hp = H.readWord(0x3bf4 + i * 2)
    if hp == 0xFFFF or hp == 0 then
    elseif hp < 10000 then return true
    else return false end
  end
  return false
end

local function settle(toMap, what, budget)
  local phase = 0
  return H.cond(function() return true end, {
    H.driveUntil(function()
      return mapIdx() == toMap and H.hasControl() and H.tileAligned()
         and bright() >= 15
    end, budget or 6000, {
      H.call(function()
        phase = (phase + 1) % 8
        H.setPad(H.dialogWaiting() and phase < 4 and { "a" } or {})
      end),
    }, what),
    H.waitFrames(20),
    H.call(function()
      H.log(string.format("[trench] %s: map=%d (%d,%d)", what, mapIdx(),
        H.fieldX(), H.fieldY()))
    end),
  }, {})
end

-- ---- leaving a dive's battle on a chosen frame of the clock --------------------------------------------------------
-- The clock ($021e, 1-60) as VehicleCmd_ca reads it at each of the dive's two battle 21s: slot 2 from 45 to 60.
local CLOCK, SLOT2_FROM, AIM_AT = 0x021E, 45, 53
local gap = {}                      -- [1], [2]: clock from the leaving A to that battle 21's command, once measured
local fight = { fought = false, press = nil }     -- the battle on screen, and the clock at its last A on the messages
local n21cmd = 0                    -- battle 21 commands run this dive
local function clockAfter(c, n) return (c + n - 1) % 60 + 1 end
local function aim() return gap[n21cmd + 1] and clockAfter(AIM_AT, -gap[n21cmd + 1]) or 1 end
-- once every monster is down and no menu is up, A only at `aim` (four frames), once a second
local function leaveOnTime()
  for s = 0, 5 do if H.monStanding(s) then fight.fought, fight.press = true, nil; return end end
  if not fight.fought or H.readByte(0x7BCA) ~= 0 then return end
  local late = (H.readByte(CLOCK) - aim()) % 60
  if late == 0 then fight.press = H.readByte(CLOCK) end
  H.setPad((fight.press and late < 4) and { a = true } or {})
end

-- ride driver with choice steering and trench battle handling: the
-- library fighter plays every battle
-- Set when the ride-scoped wipe canary fires; every ride() pred also
-- exits on it so a lost dive ends the attempt rather than the run.
local rideLost = nil
local rideWipeN = 0

local function ride(dir, pred, what, budget, choiceWant)
  local phase, hb, battN = 0, -900, 0
  -- a choice window, only ever polled at the one site below that runs off
  -- the ride map (the ride map's field cells read garbage): H.newChoice
  -- (lib/ot6_field.lua), owning the pad only while the dialog waits, the
  -- landed row asserted when the window closes
  local C = H.newChoice(choiceWant or 0, { ready = "pass", tag = what })
  -- Kill order: the Aspiks first (docs/design/trench-dive.md).  The dive's
  -- three formations are Actaneon x3, Anguiform+Actaneon+Aspik, and
  -- Actaneon x3 + Aspik x2, and Aspik is the only one of the three whose
  -- retaliation script answers a hit that is NOT a Fight with Giga Volt
  -- (`if_cmd FIGHT -> attack BATTLE / end_if / if_hit -> attack GIGA_VOLT`,
  -- ai_script.asm `; aspik`).  Giga Volt is lightning, power 110, and it
  -- was measured taking 363 off a 363/363 SABIN -- a one-shot from full,
  -- and SABIN's auto-targeted Pummel is what draws it: over a 30-run
  -- spread, 524 party Fights into an Aspik formation drew none and 123
  -- Blitzes drew 34.  Aspik is also the flimsiest thing on the stage (220
  -- HP against Actaneon's 230, 2 battle power against 13), so putting the
  -- party's Fights on it first shortens the window in which the Pummel can
  -- land on one.  Measured over six seeds: 19 party deaths, 3 wipes and 9
  -- Fenix Downs become 5, 1 and 2.  The focus is inert on the formations
  -- that carry no Aspik (focusSlots resolves nothing and the driver picks
  -- its own target), including the Crescent Mountain walk this driver
  -- also plays.
  local ASPIK = 0x0059
  local F = H.newFightDriver("trench " .. what, { tactical = true,
    boost = true, bank = 3, items = true, healPercent = 60, cadence = 12,
    focus = { { species = ASPIK } } })
  return H.driveUntil(function()
    return rideLost ~= nil or pred()
  end, budget or 30000, {
    H.call(function()
      phase = (phase + 1) % 8
      -- inBattle() cannot see a wipe in an underwater battle: its loop
      -- skips all-zero HP entries, so a dead party reads b=false and the
      -- driver holds LEFT at the Game Over indefinitely.  That consumed
      -- three 60000-frame budgets.
      -- probe_trench_arrows showed how close even the surviving line
      -- runs: it reached Nikeah at 28/0/0.  The signature is the same
      -- one the gau walk uses: every party slot showing a plausible max
      -- (0 < max < 1000; module garbage reads tens of thousands)
      -- with zero HP, debounced 90 frames, ride map only.
      -- #163: the field-map rides this driver also serves (the helmet
      -- scene's talk, with its fought-out or fled encounters) were
      -- covered by nothing but the deadline, so the lib's wipe predicate
      -- (M.partyWipedInBattle, the run canary's own) is read on EVERY
      -- frame alongside the ride-map signature, and the canary's count is
      -- a loss too: it now counts a 300-frame battle-side wipe as a game
      -- over and freezes the pad, and allowGameOver on the run keeps the
      -- sweep alive for the reload.
      if not rideLost then
        local wiped = H.partyWipedInBattle()
        if not wiped and mapIdx() == 2 then
          local sane, alive = 0, 0
          for e = 0, 2 do
            local mx = H.readWord(0x3c1c + e * 2)
            if mx > 0 and mx < 1000 then
              sane = sane + 1
              if H.readWord(0x3bf4 + e * 2) > 0 then alive = alive + 1 end
            end
          end
          wiped = sane >= 3 and alive == 0
        end
        rideWipeN = wiped and rideWipeN + 1 or 0
        if (H.gameOverFired or 0) > 0 then
          rideLost = string.format("GAME OVER counted by the canary at f%d " ..
            "during %s (map=%d)", H.frame, what, mapIdx())
          H.log("[trench] LOST -- " .. rideLost)
          H.setPad({})
          return
        end
        if rideWipeN >= 90 then
          rideLost = string.format("wiped mid-ride at f%d during %s (map=%d)",
            H.frame, what, mapIdx())
          H.log("[trench] LOST -- " .. rideLost)
          H.setPad({})
          return
        end
      end
      if H.frame - hb >= 900 then
        hb = H.frame
        H.log(string.format(
          "[trench:%s] f%d map=%d (%d,%d) ctl=%s $ed=%04X b=%s dlg=%s "..
          "ch=%d/%d $01B7=%d $0041=%d $0044=%d", what, H.frame, mapIdx(),
          H.fieldX(), H.fieldY(), tostring(H.hasControl()),
          H.readWord(0xed), tostring(inBattle()),
          tostring(H.dialogWaiting()), H.readByte(CH_SEL),
          H.readByte(CH_MAX), (H.readByte(0x1EB6) >> 7) & 1, sw(0x41),
          sw(0x44)))
      end
      if inBattle() or H.battleLoadStarted() then
        -- Fought with the library fighter (#158's upstream regen): on the
        -- v0.17 ROM the flee-then-tap-A handler wiped all three staggered
        -- dives (build/attempts/sabin_done-attempt1-taplA.log: "formation
        -- would not run for 900 frames -- fighting it (tap-A)" then
        -- "LOST -- wiped mid-ride"), and a person fights these.
        if battN == 0 then
          H.log(string.format("[trench:%s] battle up f%d -- fighting it",
            what, H.frame))
        end
        battN = battN + 1
        F.frame()
        if mapIdx() == 2 then leaveOnTime() end
        return
      end
      if battN > 0 then F.idle() end
      battN = 0
      -- On the ride map, hold the direction and read no field-owned
      -- cells.  Five driver variants failed this ride in five different
      -- ways (the record is in dc07c44) before probe_trench_arrows and
      -- the source settled the mechanism:

      --   * show_arrows is non-blocking (VehicleCmd_da,
      --     world/event.asm:589, sets $E8 bits 1|2 and returns); the
      --     script runs `show_arrows / wait N / lock_arrows /
      --     hide_arrows / if_switch $01B7`, which is a timed sample
      --     rather than a modal window (event_main.asm:21212, :21253).
      --   * The sample (world/move.asm:403-425) reads the held pad
      --     cell $05 every arrows-shown frame, level-triggered: LEFT
      --     held -> $1EB6 |= $80, RIGHT held -> &= $7F.  There is no press
      --     edge and no confirm.  Holding LEFT is all that is required.
      --   * probe_trench_arrows rode this same upstream to Nikeah
      --     (map 187 at f15950) holding LEFT with only the battle
      --     branch above; $1EB6 bit 7 stayed set the entire way,
      --     and the one 618-frame $00ED pause ended on its own
      --     (a long scripted beat, not a wait for input).

      -- What broke the five gen runs: this function read
      -- H.dialogWaiting() and CH_MAX/CH_SEL mid-ride.  Those are field
      -- module cells (hazard 1: the value at a module-owned address is
      -- only meaningful while that module owns the RAM), and they read
      -- garbage on the vehicle map.  The heartbeats logged ch=124/0 and
      -- dlg flicker, so the driver sent phantom A-taps into the ride,
      -- which the probe never did.  The choice and dialog branches below
      -- remain for the field maps this driver also serves (the helmet
      -- scene, the ferry clerk); the ride map never reaches them.
      if mapIdx() == 2 and dir then
        H.setPad({ [dir] = true })
        return
      end
      if C.frame(phase) then return end
      if H.dialogWaiting() then H.setPad(phase < 4 and { "a" } or {}); return end
      H.setPad(dir and { [dir] = true } or {})
    end),
  }, what)
end

-- ---- the dive, tried after different waits until battle 21 deals formation 67 -------------------------------------
local GROUP21_SLOT1, GROUP21_SLOT2 = 83, 67
local GROUP21 = 21
-- a different wait before the walk each dive, so that a dive lost in its fights is not the same dive again
local WAITS = { 5, 11, 17, 23, 31, 37, 43, 53, 59, 71, 83, 97 }
local diveBlob, diveDone = nil, false
local deal = { n21 = 0, got67 = false, won67 = false, forms = {} }
local wasLoading = false
-- every battle the dive deals, read as it loads ($11E0, the formation VehicleCmd_ca stored), and the end of a
-- formation-67 fight with the party standing (read at the battle's close)
local function dealWatch()
  local ca = H.sym("VehicleCmd_ca")
  emu.addMemoryCallback(function()
    local bank, at = H.readWord(0xEA) | H.readByte(0xEC) << 16, H.readWord(0xED)
    if mapIdx() ~= 2 or emu.read(bank + at, emu.memType.snesMemory) ~= GROUP21 then return end
    n21cmd = n21cmd + 1
    local now = H.readByte(CLOCK)
    if fight.press == nil then return end
    local g = (now - fight.press) % 60
    H.log(string.format("[trench67] f%d battle 21 command %d at clock %d: the last battle was left at clock %d, %d before "
      .. "(mod 60)%s", H.frame, n21cmd, now, fight.press, g,
      gap[n21cmd] and string.format("; planned for clock %d", AIM_AT) or "; measured"))
    gap[n21cmd] = g
  end, emu.callbackType.exec, ca, ca)
  emu.addEventCallback(function()
    local loading = H.battleLoadStarted()
    if loading and not wasLoading then
      fight.fought, fight.press = false, nil
      local f = H.readWord(0x11E0) & 0x1FF
      deal.forms[#deal.forms + 1] = f
      if f == GROUP21_SLOT1 or f == GROUP21_SLOT2 then
        deal.n21 = deal.n21 + 1
        H.log(string.format("[trench67] f%d battle 21 deal %d: formation %d (%s); $021e at the load %d", H.frame, deal.n21, f,
          f == GROUP21_SLOT2 and "slot 2, Actaneon x3 + Aspik x2" or "slot 1", H.readByte(0x021E)))
        if f == GROUP21_SLOT2 then
          deal.got67 = true
          deal.shot67 = H.frame + 240
        elseif deal.n21 >= 2 and not deal.got67 and rideLost == nil then
          -- the mainline's last battle 21 dealt slot 1: this dive cannot meet formation 67
          rideLost = string.format("both battle 21 deals were slot 1 (formations %s)", table.concat(deal.forms, ","))
        end
      end
    end
    if deal.shot67 and H.frame >= deal.shot67 then
      deal.shot67 = nil
      H.screenshot("wob_trench_actaneon_fight")
    end
    wasLoading = loading
  end, emu.eventType.endFrame)
end

local function diveCheckpoint()
  local ckReq
  return H.cond(function() return true end, {
    H.call(function() ckReq = H.requestSaveState() end),
    H.waitFrames(2),
    H.call(function()
      H.checkReq(ckReq, "dive checkpoint")
      diveBlob = ckReq.blob
      H.log(string.format("[trench67] dive snapshot cut before the (25,18) talk, f%d, clock %d", H.frame,
        H.readByte(CLOCK)))
    end),
  }, {})
end

local function diveAttempt(n)
  local ldReq
  return H.cond(function() return not diveDone end, {
    H.cond(function() return n > 1 end, {
      H.logStep(function()
        return string.format("[trench67] dive %d: restarting from the snapshot (%s)", n, tostring(rideLost))
      end),
      H.call(function() ldReq = H.requestLoadState(diveBlob) end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(ldReq, "dive attempt " .. n)
        H.gameOverFired = 0
      end),
    }, {}),
    H.call(function()
      rideLost, rideWipeN = nil, 0
      H.gameOverFired = 0
      deal.n21, deal.got67, deal.forms = 0, false, {}
      n21cmd, fight.fought, fight.press = 0, false, nil
      H.log(string.format("[trench67] dive %d: the party waits %d frames before walking to GAU", n, WAITS[n]))
    end),
    H.waitFrames(WAITS[n]),
    H.navTo(25, 18, { maxFrames = 12000, playBattles = "tactical", arrive = function()
      return sw(0x41) == 1 or (H.fieldX() == 25 and H.fieldY() == 18
         and H.hasControl() and H.tileAligned()) end }),
    ride("up", function()
      return sw(0x41) == 1 and (mapIdx() == 2 or (H.hasControl() and H.tileAligned()))
    end, "helmet scene d" .. n, 25000),
    (function()
      local frames = 0
      return ride("left", function()
        frames = frames + 1
        if frames > 55000 and rideLost == nil then
          rideLost = string.format("dive %d deadline (55000 frames, map=%d)", n, mapIdx())
        end
        return mapIdx() == 187
      end, "the trench ride d" .. n, 60000)
    end)(),
    H.call(function()
      H.log(string.format("[trench67] dive %d: formations dealt %s; formation 67 %s; %s", n,
        table.concat(deal.forms, ","), deal.got67 and "MET" or "not met",
        rideLost and ("ended: " .. rideLost) or ("landed on map " .. mapIdx())))
      if rideLost == nil and mapIdx() == 187 and deal.got67 then
        diveDone = true
        H.log(string.format("[trench67] KEPT dive %d (wait %d frames): formation 67 fought and won, Nikeah f%d", n,
          WAITS[n], H.frame))
      elseif rideLost == nil then
        rideLost = mapIdx() == 187 and "landed without formation 67" or string.format("ended off-Nikeah (map %d)",
          mapIdx())
      end
    end),
  }, {})
end

-- allowGameOver: a lost dive restarts from the snapshot (as gen_sabin_trench's sweep does)
H.run({ maxFrames = 400000, allowGameOver = true }, {
  H.loadState(DOOR),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.worldMode(), true, "boot on the world at Crescent's door")
    H.assertEq(inParty(11), true, "GAU aboard -- the helmet scene's gate")
    H.assertEq(sw(0x41), 0, "$0041 clear -- trench not yet open")
  end),

  -- step into Crescent Mountain
  H.worldNavTo(214, 148, { maxFrames = 4000, playBattles = "tactical",
    arrive = function() return not H.worldMode() end }),
  settle(167, "Crescent 167"),

  -- up into (12,22): the helmet scene (GAU + the diving helmet, $0041)
  H.call(function()
    H.log(string.format("[trench] gates: $0184=%d $01AB(par)=%s", sw(0x184),
      tostring(inParty(11))))
    local MOVES = { "up", "down", "left", "right" }
    local DELTA = { up = {0,-1}, down = {0,1}, left = {-1,0}, right = {1,0} }
    local sx, sy = H.fieldX(), H.fieldY()
    local seen = { [sy * 256 + sx] = true }
    local q, qi = { { sx, sy } }, 1
    while qi <= #q and qi <= 2000 do
      local x, y = q[qi][1], q[qi][2]
      qi = qi + 1
      for _, dir in ipairs(MOVES) do
        if H.canStep(x, y, dir) then
          local d = DELTA[dir]
          local k = (y + d[2]) * 256 + (x + d[1])
          if not seen[k] then seen[k] = true; q[#q+1] = { x+d[1], y+d[2] } end
        end
      end
    end
    local rows = {}
    for k in pairs(seen) do
      local y, x = k >> 8, k & 0xFF
      rows[y] = rows[y] or {}
      rows[y][#rows[y]+1] = x
    end
    local ys = {}
    for y in pairs(rows) do ys[#ys+1] = y end
    table.sort(ys)
    for _, y in ipairs(ys) do
      table.sort(rows[y])
      H.log(string.format("  167 y=%d x=%s", y,
        table.concat(rows[y], ",")))
    end
  end),
  H.navTo(12, 23, { maxFrames = 8000, playBattles = "tactical" }),
  -- (12,22) runs a preliminary beat (GAU runs ahead and the party is
  -- re-parked at (12,17)); the $0041 helmet scene itself is _cbc5fb's
  -- tail, triggered at (25,17)
  (function()
    local sceneSeen = false
    return ride("up", function()
      if not H.hasControl() then sceneSeen = true end
      return sceneSeen and H.hasControl() and H.tileAligned()
         and mapIdx() == 167
    end, "the (12,22) beat", 15000)
  end)(),
  -- Top up before the dive.  The ride's three underwater battles are the
  -- step's HP constraint: probe_trench_arrows reached Nikeah at
  -- 28/0/0, and the losing timelines wipe.  The party arrives
  -- from gau_joined carrying ~20 Tonics and the field menu works here;
  -- one care stop is the difference between diving at half HP and
  -- diving at full.
  H.fieldCare({ tag = "pre-dive care", threshold = 0.95 }),
  H.call(dealWatch),
  diveCheckpoint(),
  diveAttempt(1),
  diveAttempt(2),
  diveAttempt(3),
  diveAttempt(4),
  diveAttempt(5),
  diveAttempt(6),
  diveAttempt(7),
  diveAttempt(8),
  diveAttempt(9),
  diveAttempt(10),
  diveAttempt(11),
  diveAttempt(12),
  H.call(function()
    if not diveDone then
      error(string.format("trench: no dive of %d dealt formation 67 and won it -- last: %s", #WAITS,
        tostring(rideLost)), 0)
    end
  end),
  settle(187, "Nikeah", 8000),
  H.call(function()
    H.assertEq(mapIdx(), 187, "landed in Nikeah")
    H.log(string.format("[trench67] Nikeah at (%d,%d)", H.fieldX(), H.fieldY()))
    H.screenshot("wob_trench_actaneon_nikeah")
  end),
  H.saveState("wob_trench_actaneon.mss"),
  H.logStep(function()
    return string.format("wob_trench_actaneon generated at frame %d: formation 67 fought and won in the Serpent Trench",
      H.frame)
  end),
})
