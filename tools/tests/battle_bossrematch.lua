-- @suite slow
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_bossrematch.lua -- a boss lost once, the game over, the reload, and the rematch won (coverage-v064 gap 20).
--
-- The owner's difficulty target: lose a boss once, win the second time.  The line never loses one; a game over
-- reloads the last save through LoadSavedGame, which runs Ot6CodexLoaded (the slot's esper page goes live, its
-- codex page is ensured); save-layout.md: the codex is written in place, so a reveal made in the lost fight stays.
--
-- Played: Continue n024-entry-save-v1 (the save point beside NUMBER 024 in the Magitek facility), the two steps to
-- him, and A: battle 72.  The first turn's character Fights once, then no command is given and the party falls.
-- Through the Annihilated screen with A, as a person would, to the reloaded save.  Then the field care and the
-- rematch, fought by the route's fight driver (gen_esper_tubes' kit: tactical, the boost bank, items); a rematch
-- lost is answered the same way, up to three.
-- Asserted:
--   RULE loss:    the first fight was battle 72 and ended in the game over the canary counts;
--   RULE reload:  the reload ran Ot6CodexLoaded and put the save back: the save point's map and tile, NUMBER 024
--                 unfought ($0649 set), the gil, the bag, every character's level, experience, HP, MP and gear
--                 the Continue gave, and the live esper page the slot's;
--   RULE codex:   the active codex page after the reload holds every reveal it held as the fight was lost;
--   RULE rematch: a rematch is won ($0649 clear) within three, on the reloaded game.
-- Nothing is written.  Mutant (configure.py): reloadcodex (Ot6CodexLoaded returns at once) red at RULE reload.
local H = dofile("tools/tests/lib/ot6.lua")
local N024 = 0x010A
local LIVE = 0x317C00
local function map() return H.mapId() & 0x1FF end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function sram(a) return emu.read(a, emu.memType.snesMemory) end

local bad = {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  if bad[rule] <= 8 then H.log("[rematch] WRONG RULE " .. rule .. ": " .. text) end
end

-- the game the Continue gave: everything a reload must give back
local function snapshot()
  local s = { map = map(), x = H.fieldX(), y = H.fieldY(), gil = H.gil(), bag = {}, chars = {}, esper = {} }
  for i = 0, 255 do s.bag[i] = H.readByte(0x1869 + i) * 256 + H.readByte(0x1969 + i) end
  for c = 0, 13 do
    local t = {}
    for k = 0, 36 do t[#t + 1] = H.readByte(0x1600 + 37 * c + k) end
    s.chars[c] = t
  end
  for i = 0, 12 * 26 * 2 + 0x10 - 1 do s.esper[i] = sram(LIVE + i) end
  return s
end
local function compare(a, b, tag)
  if a.map ~= b.map or a.x ~= b.x or a.y ~= b.y then
    wrong("reload", string.format("%s: at map %d (%d,%d), not the save's map %d (%d,%d)", tag, b.map, b.x, b.y, a.map,
      a.x, a.y))
  end
  if a.gil ~= b.gil then wrong("reload", string.format("%s: gil %d, not the save's %d", tag, b.gil, a.gil)) end
  for i = 0, 255 do
    if a.bag[i] ~= b.bag[i] then
      wrong("reload", string.format("%s: bag slot %d is %04X, not the save's %04X", tag, i, b.bag[i], a.bag[i]))
    end
  end
  for c = 0, 13 do
    for k = 1, 37 do
      if a.chars[c][k] ~= b.chars[c][k] then
        wrong("reload", string.format("%s: character %d's record byte +$%02X is $%02X, not the save's $%02X", tag, c,
          k - 1, b.chars[c][k], a.chars[c][k]))
      end
    end
  end
  for i, v in pairs(a.esper) do
    if b.esper[i] ~= v then
      wrong("reload", string.format("%s: the live esper page's byte +$%03X is $%02X, not the save's $%02X", tag, i,
        b.esper[i], v))
      break
    end
  end
end
-- the active codex page (slot 3: OT6_CODEX + $800, $300 bytes)
local CODEX = H.sym("OT6_CODEX")
local function codexPage()
  local t = {}
  for i = 0, 0x2FF do t[i] = sram(CODEX + 0x800 + i) end
  return t
end

local loaded = 0
-- (counted inside the call, where it hands the slot's esper page on: Ot6EsperLoaded, which only Ot6CodexLoaded calls)
emu.addMemoryCallback(function() loaded = loaded + 1 end, emu.callbackType.exec, H.sym("Ot6EsperLoaded"),
  H.sym("Ot6EsperLoaded"))

local saved, lostPage, rematches, won = nil, nil, 0, false
local function intoN024(what)
  return H.seqStep({
    H.navTo(25, 52, { maxFrames = 6000, playBattles = "tactical" }),
    H.driveUntil(function() return H.battleLoadStarted() end, 6000, {
      H.hold({ "a", "up" }), H.waitFrames(4), H.hold({ "up" }), H.waitFrames(4),
    }, what .. ": A into NUMBER 024"),
    H.release(),
    H.waitUntil(function() return H.battleActive() end, 900, what .. ": battle 72 is up", 30),
    H.call(function()
      H.assertEq(H.formationHas({ [N024] = true }), true, what .. ": the battle is NUMBER 024's")
    end),
  })
end
-- through the Annihilated screen with A, to the reloaded save
local function throughGameOver(what)
  local ph = 0
  return H.seqStep({
    H.call(function() loaded = 0 end),
    H.withReset(H.driveUntil(function()
      -- the save point's map under control again (whether the reload ran Ot6CodexLoaded is RULE reload's)
      return map() == 273 and not H.worldMode() and H.hasControl() and H.tileAligned() and not H.battleLoadStarted()
        and (H.gameOverFired or 0) > 0
    end, 30000, {
      H.call(function() ph = (ph + 1) % 48; H.setPad(ph < 8 and { "a" } or {}) end),
    }, what .. ": through the game over to the reloaded save"), function() ph = 0 end),
    H.release(),
    H.waitFrames(60),
    -- the game answered the loss itself (the GameOver script, then the last save loaded): the canary's counts of
    -- it are cleared and the pad thawed (H.gameOverReloadAnswered), the reload judged by the body after
    H.call(function() H.gameOverReloadAnswered(what) end),
  })
end

H.run({ maxFrames = 600000, allowGameOver = true }, {
  H.bootCheckpoint("n024-entry-save-v1"),
  H.call(function()
    H.assertEq(sw(0x0649), 1, "NUMBER 024 has not been fought ($0649, n024-entry-save-v1)")
    saved = snapshot()
    H.log(string.format("[rematch] the Continue: map %d (%d,%d), gil %d", saved.map, saved.x, saved.y, saved.gil))
  end),
  -- 1. the loss
  intoN024("the first fight"),
  (function()
    local fought = false
    local ph = 0
    return H.withReset(H.driveUntil(function() return (H.gameOverFired or 0) > 0 end, 200000, {
      H.call(function()
        ph = (ph + 1) % 16
        lostPage = codexPage()
        -- the first window: one Fight (A on Fight, A on the target), then nothing more
        if not fought and H.readByte(0x7BCA) ~= 0 then
          local st = H.readByte(0x7BC2)
          if st == 0x05 and H.readByte(0x890F + (H.readByte(0x62CA) & 3)) == 0 then
            H.setPad(ph < 4 and { "a" } or {})
          elseif st == 0x38 then
            H.setPad(ph < 4 and { "a" } or {})
            if ph == 3 then fought = true end
          else H.setPad({}) end
          return
        end
        H.setPad({})
      end),
    }, "the first fight: one Fight, then no command until the party falls"), function() fought, ph = false, 0 end)
  end)(),
  H.call(function()
    H.assertEq((H.gameOverFired or 0) > 0, true, "RULE loss: the first fight ends in the game over")
    H.log(string.format("[rematch] the party fell to NUMBER 024 at f%d", H.frame))
  end),
  throughGameOver("the first fight's loss"),
  H.call(function()
    H.log(string.format("[rematch] reloaded: Ot6CodexLoaded ran %d; map %d (%d,%d), gil %d", loaded, map(),
      H.fieldX(), H.fieldY(), H.gil()))
    if loaded == 0 then wrong("reload", "the reload did not run Ot6CodexLoaded") end
    if sw(0x0649) ~= 1 then wrong("reload", "NUMBER 024 reads fought after the reload ($0649 clear)") end
    compare(saved, snapshot(), "after the reload")
    local now = codexPage()
    for i = 0, 0x2FF do
      if (now[i] & lostPage[i]) ~= lostPage[i] then
        wrong("codex", string.format("the codex page's byte +$%03X lost bits: $%02X as the fight was lost, $%02X now",
          i, lostPage[i], now[i]))
      end
    end
    H.assertEq(bad.reload or 0, 0, "RULE reload: no violation")
    H.assertEq(bad.codex or 0, 0, "RULE codex: no violation")
  end),
  -- 2. the rematch: care, then the route's fighter; a loss answered the same way (three at most)
  H.driveUntil(function() return won end, 900000, {
    H.call(function()
      rematches = rematches + 1
      H.assertEq(rematches <= 3, true, "RULE rematch: NUMBER 024 beaten within three rematches")
    end),
    H.fieldCare({ tag = "care before the rematch", threshold = 0.95 }),
    intoN024("rematch"),
    H.lazy(function()
      local F = H.newFightDriver("rematch", { tactical = true, boost = true, bank = 3, items = true, healPercent = 60,
        cadence = 12 })
      return H.driveUntil(function()
        return (H.gameOverFired or 0) > 0 or (not H.battleLoadStarted() and not H.partyWipedInBattle())
      end, 90000, { H.call(function() F.frame() end) }, "the rematch, played")
    end),
    H.cond(function() return (H.gameOverFired or 0) > 0 end, {
      H.call(function() H.log(string.format("[rematch] rematch %d LOST", rematches)) end),
      throughGameOver("rematch " .. rematches .. "'s loss"),
    }, {
      (function()
        local n, ph = 0, 0
        return H.withReset(H.driveUntil(function() n = n + 1; return sw(0x0649) == 0 or n > 3000 end, 3200, {
          H.call(function() ph = (ph + 1) % 8; H.setPad((not H.hasControl() and ph < 4) and { "a" } or {}) end),
        }, "the fight's tail clears $0649"), function() n, ph = 0, 0 end)
      end)(),
      H.call(function()
        H.setPad({})
        won = sw(0x0649) == 0
        H.log(string.format("[rematch] rematch %d %s", rematches, won and "WON" or "not won"))
      end),
    }),
  }, "the rematches"),
  H.call(function()
    H.assertEq(won, true, "RULE rematch: NUMBER 024 beaten")
    H.log(string.format("[rematch] PASS: lost once, reloaded, won on rematch %d", rematches))
  end),
})
