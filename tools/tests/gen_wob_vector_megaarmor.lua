-- gen_wob_vector_megaarmor.lua -- a branch beside the banquet (coverage-v064 gap 11): boot `vector_crash` (the
-- crash site's world tile, the vector-crash-v1 save just made), walk gen_banquet_done's way into Vector (map 253),
-- through the castle escort (243 (8,18)) and up to the dais, and start the banquet's free time ($007C=1, timer
-- 0).  Then, instead of the line's talk circuit, go straight back down to the castle antechamber (map 243) and
-- talk to the soldier at (12,14) ("I heard you're the strongest of the Returners... so just how strong are
-- you...?", _cc873b): battle group 26, formation 408, one Mega Armor $102 (HP 1000).  Fight it through; the
-- scene's tail scores +1, and +5 more for a clean win (no wipe, no timer, b-switches $40/$44/$45 clear),
-- then "Not bad...pretty strong!" ($022B=1).  The leg ends there, mid-window.  No leg boots what it leaves (the
-- state `wob_vector_megaarmor`); gen_banquet_done goes on from the vector-crash-v1 save.  The navigation is
-- gen_banquet_done's.
local H = dofile("tools/tests/lib/ot6.lua")
local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function var0() return H.readWord(0x1fc2) end
local function timerCount() return H.readWord(0x1189) end

-- gen_banquet_done's world walker (dialogs none, battles fought, replan on drift)
local function worldGrind(tx, ty, what)
  local plan, idx = nil, 1
  local step = nil
  local DW = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
  local W = H.newWalkFighter(what)
  return H.driveUntil(function()
    return H.offWorld() or (H.worldX() == tx and H.worldY() == ty and H.worldHasControl() and H.worldAligned())
  end, 60000, {
    H.call(function()
      if W.frame() then plan = nil; step = nil; return end
      if not H.worldMode() then H.setPad({}); return end
      if not H.worldHasControl() then plan = nil; step = nil; H.setPad({}); return end
      if not H.worldAligned() then return end
      local x, y = H.worldX(), H.worldY()
      if step then
        if x == step.tx and y == step.ty then step = nil; idx = idx + 1
        elseif x ~= step.fx or y ~= step.fy then plan = nil; step = nil
        else
          step.held = step.held + 1
          if step.held > 90 then plan = nil; step = nil; H.setPad({}); return end
          H.setPad({ [step.dir] = true }); return
        end
      end
      if not plan or idx > #plan then
        plan = H.worldBfs(tx, ty); idx = 1
        if not plan then H.setPad({}); return end
      end
      local dir = plan[idx]
      local d = DW[dir]
      step = { dir = dir, fx = x, fy = y, tx = (x + d[1]) & 0xFF, ty = (y + d[2]) & 0xFF, held = 0 }
      H.setPad({ [dir] = true })
    end),
  }, what)
end

local function pressWalk(dir, pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter("pressWalk: " .. what)
  return H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({ [dir] = true })
    end),
  }, what)
end

local function holdUpA(swId, maxFrames, what)
  local n = 0
  return H.driveUntil(function() return sw(swId) == 1 end, maxFrames, {
    H.call(function()
      n = n + 1
      if H.dialogWaiting() then H.setPad(n % 8 < 4 and { "a" } or {}); return end
      H.setPad(n % 8 < 6 and { up = true, a = true } or { up = true })
    end),
  }, what)
end

local function landed(m, n)
  local cnt = 0
  return function()
    local ok = map() == m and H.hasControl() and H.tileAligned() and bright() >= 15
      and not H.battleLoadStarted() and not H.dialogWaiting() and not H.worldMode()
    cnt = ok and cnt + 1 or 0
    return cnt >= (n or 20)
  end
end

-- ride a scene and fight what it deals (the window's fighter: gen_banquet_done's options)
local function rideFight(pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter(what, { care = false, fight = { bank = 1, healPercent = 60 } })
  return H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({})
    end),
  }, what)
end

local B = { n = 0, words = nil, at = nil, shots = {}, wasUp = false }
local function battleShots(tag)
  return H.call(function()
    emu.addEventCallback(function()
      local up = H.battleActive()
      if up and not B.wasUp then
        B.n = B.n + 1; B.at = H.frame
        B.words = H.formationWords()
        H.log(string.format("[%s] battle %d up f%d: formation words %04X %04X %04X %04X %04X %04X, $11E0=%d",
          tag, B.n, H.frame, B.words[1], B.words[2], B.words[3], B.words[4], B.words[5], B.words[6],
          H.readWord(0x11E0)))
        if map() == 243 then
          for _, d in ipairs({ 90, 400, 900 }) do
            B.shots[#B.shots + 1] = { f = H.frame + d, tag = string.format("%s_f%d", tag, d) }
          end
        end
      elseif not up and B.wasUp then
        H.log(string.format("[%s] battle %d over f%d (%d frames)", tag, B.n, H.frame, H.frame - (B.at or H.frame)))
        B.shots = {}
      end
      B.wasUp = up
      for i = #B.shots, 1, -1 do
        if H.frame >= B.shots[i].f then H.screenshot(B.shots[i].tag); table.remove(B.shots, i) end
      end
    end, emu.eventType.endFrame)
  end)
end

local before = nil
H.run({ maxFrames = 120000 }, {
  H.loadState("build/states/vector_crash.mss.lua"),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and bright() >= 15 end, 3000,
    "world control at the crash site", 5),
  H.call(function()
    H.assertEq(sw(0x007C), 0, "$007C CLEAR -- the banquet not begun (gen_vector_crash's vector_crash)")
    H.assertEq(sw(0x022B), 0, "$022B CLEAR -- the Mega Armor soldier not yet fought")
    H.log(string.format("[megaarmor] boot world (%d,%d)", H.worldX(), H.worldY()))
  end),
  battleShots("wob_vector_megaarmor"),
  -- @@setup-end

  -- @@stage vector: the grind to Vector, the escort, the dais
  worldGrind(120, 188, "the world walk -> (120,188)"),
  pressWalk("up", function() return H.offWorld() end, 900, "step onto the Vector trigger (120,187)"),
  H.waitUntil(landed(253, 10), 2400, "Vector 253 (post-attack)", 1),
  H.fieldCare({ tag = "care before the banquet", threshold = 0.95 }),
  H.navTo(28, 2, { maxFrames = 30000, playBattles = "tactical" }),
  pressWalk("up", function() return map() == 243 end, 900, "castle door 253 (28,1) -> 243 (15,29)"),
  H.waitUntil(landed(243, 10), 2400, "castle antechamber 243", 1),
  H.navTo(8, 18, { maxFrames = 12000, calmFrames = 4, playBattles = "tactical" }),
  H.stepOff({ "right", "down", "up" }, 6000, "escort: A through $06A6, step off (8,18)"),
  H.waitUntil(function() return sw(0x013A) == 1 end, 3000, "the escort ran ($013A)", 5),
  H.waitFrames(90),
  H.navTo(15, 9, { maxFrames = 12000, playBattles = "tactical" }),
  pressWalk("up", function() return map() == 250 end, 900, "door 243 (15,8) -> 250 (23,33)"),
  H.waitUntil(landed(250, 10), 2400, "250 first entry", 1),
  H.navTo(23, 30, { maxFrames = 6000, playBattles = "tactical" }),
  pressWalk("up", function() return H.fieldY() <= 28 and H.tileAligned() end, 900,
    "held UP through the {22,29} doorway"),
  H.release(),
  H.waitFrames(30),
  H.navTo(23, 13, { maxFrames = 9000, playBattles = "tactical" }),
  pressWalk("up", function() return (H.fieldX() ~= 23 or H.fieldY() > 20) and H.tileAligned() end, 1200,
    "held UP past (23,12) onto the (23,9) stairs -> (54,34)"),
  H.release(),
  H.waitUntil(landed(250, 10), 3000, "the throne tower (54,34)", 1),
  H.navTo(54, 16, { maxFrames = 20000, playBattles = "tactical" }),
  holdUpA(0x007C, 9000, "dais face-UP+A -> $007C=1"),
  H.release(),
  H.stepOff({ "down", "left", "right" }, 20000, "ride the Gestahl/Cid scene; step off the dais trigger"),
  H.waitUntil(landed(250, 10), 9000, "control with the window live", 1),
  H.call(function()
    H.assertEq(sw(0x007C), 1, "$007C SET -- the window is live")
    H.assertEq(sw(0x013C), 0, "$013C CLEAR -- the window has not expired")
    H.log(string.format("[megaarmor] window live: timer=%d var0=%d f%d", timerCount(), var0(), H.frame))
  end),

  -- @@stage soldier: back down to 243 and the soldier at (12,14)
  H.navTo(53, 34, { maxFrames = 9000, playBattles = "tactical" }),
  (function() local ph = 0
    return H.driveUntil(function() return H.fieldX() < 40 end, 1200, {
      H.call(function()
        ph = (ph + 1) % 8
        if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
        H.setPad({ down = true })
      end),
    }, "held DOWN onto (53,35) -> the corridor")
  end)(),
  H.release(),
  H.waitFrames(45),
  H.navTo(23, 33, { maxFrames = 9000, playBattles = "tactical" }),
  pressWalk("down", function() return map() == 243 end, 1200, "door 250 (23,34) -> 243"),
  H.waitUntil(landed(243, 10), 2400, "243 in the window", 1),
  H.call(function()
    before = var0()
    H.log(string.format("[megaarmor] in 243 at (%d,%d): timer=%d var0=%d", H.fieldX(), H.fieldY(), timerCount(),
      before))
  end),
  H.chaseTalk(0x17, 3000, "the Mega Armor soldier 243 (12,14)", {
    done = function() return H.battleLoadStarted() or sw(0x022B) == 1 end }),
  rideFight(function() return sw(0x022B) == 1 and landed(243, 1)() end, 30000,
    "battle 26 (Mega Armor) and the scene's tail"),
  H.waitUntil(landed(243, 20), 3000, "control after the fight", 1),
  H.call(function()
    H.assertEq(B.n >= 1, true, "a battle was fought")
    H.assertEq(H.readWord(0x11E0), 408, "the battle was formation 408 (group 26)")
    H.assertEq(B.words[1], 0x102, "its monster is the Mega Armor $102")
    local flags = H.readByte(0x1dd1) & 0x31
    H.log(string.format("[megaarmor] after: var0 %d -> %d, b-switches $1dd1&31=%02X, timer=%d, $013C=%d",
      before, var0(), flags, timerCount(), sw(0x013C)))
    H.assertEq(flags & 0x01, 0, "b-switch $40 clear: the party was not wiped")
    H.assertEq(sw(0x022B), 1, "$022B SET -- \"Not bad...pretty strong!\"")
    H.assertEq(var0() - before, flags == 0 and 6 or 1, "the score: +1, and +5 for a clean win")
    H.screenshot("wob_vector_megaarmor_after")
  end),
  H.saveState("wob_vector_megaarmor.mss"),
  H.logStep(function()
    return string.format("wob_vector_megaarmor generated at frame %d: the Mega Armor (formation 408) beaten in the "
      .. "banquet's free time, var0 %d", H.frame, var0())
  end),
})
