-- @suite
-- battle_stolengil.lua -- gil a thief stole comes back as it was taken, and only the monsters' own gold is scaled
-- (v0.63's World of Ruin audit, ot6_stolengil.asm).
--
-- A gil thief's Steal (an Ursus's: TargetEffect_11, battle_main.asm @3a09) takes gil from the party (TakeGil, $1860)
-- and adds it to the thief's own gold ($3d98 + its entity); a party that kills the thief wins it back in WinBattle's
-- gil sum.  A random battle's reward is scaled (Ot6RewardScale_ext, x Ot6RewardMulW / 16): v0.63 scaled the theft
-- with it ("8724 GP was stolen!!", then "Got 27448 GP" where the formation pays 10000).  Now the gil a body holds
-- above its species' own (MonsterProp+14) stays out of the scale and is paid back exactly.
--
-- Played: Continue post-opera-v1 (the world map below the opera house) and pace beside the save tile into a random
-- battle.  At its open the theft is staged (DECLARED, the waiver list): K gil out of the party's purse and onto one
-- monster's gold, the two stores the thief's Steal makes (no thief stands by the opera house, and a thief's Steal
-- lands on the 1-in-4 its roll gives, and it runs on its next turn).  The driver fights the battle out; the win must
-- pay floor(own x Ot6RewardMulW / 16) + K, where own is the ROM gold of the bodies WinBattle counts (read at the
-- scale, Ot6RewardScale_ext's entry), and K comes back only when the body that holds it is one of them.  A Cat Hood
-- doubles the whole purse after it (vanilla's).  Mutant stolentake (the take read as 0) is red at "RULE stolen".
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

-- the suite's declared writers (the staged theft: the party's purse and one monster's gold; nothing else)
local WRITE = { byte = function(a, v) H.writeByte(a, v) end, word = function(a, v) H.writeWord(a, v) end }

local MONSTER_PROP = H.sym("MonsterProp") & 0x3FFFFF
local MUL = H.readRomByte(H.sym("Ot6RewardMulW") & 0x3FFFFF)
local function gil() return H.readWord(0x1860) | (H.readByte(0x1862) << 16) end
local function romGold(sp) return H.readRomWord(MONSTER_PROP + sp * 32 + 14) end

local A, B = nil, nil
local B0 = nil          -- the battle: { form, rand, slot, k, purse }
local scaleAt = nil     -- at Ot6RewardScale_ext's entry: { own, counted = {slot = true}, sum }
local gpLine, shotAt, shots = nil, nil, 0
local function arm()
  -- the victory's "Got <v1> GP" (battle message $26): its number, and pictures of it
  local sm = H.sym("ShowMsg")
  emu.addMemoryCallback(function()
    if not B0 or emu.getState()["cpu.a"] & 0xFF ~= 0x26 then return end
    gpLine = H.readWord(0x2F38) | (H.readByte(0x2F3A) << 16)
    shotAt = H.frame + 20
  end, emu.callbackType.exec, sm, sm)
  emu.addEventCallback(function()
    if shotAt and H.frame >= shotAt then
      shots = shots + 1
      H.screenshot(string.format("stolengil_got_%d", shots))
      shotAt = shots < 4 and H.frame + 40 or nil
    end
  end, emu.eventType.endFrame)
  local rs = H.sym("Ot6RewardScale_ext")
  emu.addMemoryCallback(function()
    if not B0 or scaleAt then return end
    local own, counted = 0, {}
    for s = 0, 5 do
      -- (WinBattle's own test: status 1 zombie, petrify or wound)
      if H.readByte(0x3EEC + 2 * s) & 0xC2 ~= 0 then
        counted[s] = true
        local sp, g = H.readWord(0x57C0 + 2 * s), H.readWord(0x3DA0 + 2 * s)
        own = own + math.min(g, romGold(sp))
      end
    end
    scaleAt = { own = own, counted = counted,
      sum = H.readWord(0x2F3E) | (H.readByte(0x2F40) << 16) }
  end, emu.callbackType.exec, rs, rs)
end

local function pace(what)
  return H.seqStep({
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 3000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, what),
    H.waitUntil(function() return H.battleActive() end, 1200, what .. ": the battle is up", 2),
    -- (the bodies stand: their gold cells are filled at the load)
    H.waitUntil(function()
      for s = 0, 5 do if H.readByte(0x3AA8 + 2 * s) & 1 == 1 then return true end end
      return false
    end, 600, what .. ": a monster stands", 2),
    H.call(function()
      B0 = { form = H.readWord(0x3ED4), rand = H.readByte(0x57BD) }
      H.assertEq(B0.rand, 1, "the battle paced into on the world map is a random one (OT6_RANDBTL)")
      -- the thief: the standing body whose gold has room for K
      local purse = gil()
      local k = math.min(purse, 3000)
      H.assertEq(k >= 500, true, string.format("the purse holds 500 gil or more to be stolen (%d)", purse))
      for s = 5, 0, -1 do
        if B0.slot == nil and H.readByte(0x3AA8 + 2 * s) & 1 == 1 and H.readWord(0x3DA0 + 2 * s) + k <= 0xFFFF then
          B0.slot = s
        end
      end
      H.assertEq(B0.slot ~= nil, true, "a standing monster's gold has room for the take")
      local s = B0.slot
      local sp, g = H.readWord(0x57C0 + 2 * s), H.readWord(0x3DA0 + 2 * s)
      H.assertEq(g, romGold(sp), string.format("the body's gold is its species' own ($%03X: %d)", sp, romGold(sp)))
      -- (DECLARED: the theft's two stores, as TakeGil and TargetEffect_11 make them)
      local left = purse - k
      WRITE.word(0x1860, left & 0xFFFF)
      WRITE.byte(0x1862, left >> 16)
      WRITE.word(0x3DA0 + 2 * s, g + k)
      B0.k, B0.purse = k, left
      H.log(string.format("[gil] formation $%03X: %d gil stolen onto slot %d ($%03X, its own %d); the purse %d -> %d",
        B0.form, k, s, sp, g, purse, left))
    end),
  })
end

H.run({ maxFrames = 200000 }, {
  H.bootCheckpoint("post-opera-v1"),
  H.call(function()
    arm()
    H.assertEq(H.worldMode(), true, "on the world map")
    local x, y = H.worldX(), H.worldY()
    A = { x, y }
    -- a plain tile that rolls random battles (property $40) and is walkable ($10 clear): never an entrance
    local function plain(tx, ty) return (H.worldTileProp(tx, ty) & 0x50) == 0x40 end
    H.assertEq(plain(x, y), true, "the save tile rolls random battles")
    for _, d in ipairs({ { -1, 0 }, { 0, -1 }, { 0, 1 }, { 1, 0 } }) do
      if B == nil and plain(x + d[1], y + d[2]) then B = { x + d[1], y + d[2] } end
    end
    H.assertEq(B ~= nil, true, "a plain tile that rolls random battles beside the party")
  end),
  pace("a random battle by the opera house"),
  H.fightBattleByMenu(40000),
  H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
    "back on the world map", 2),
  H.call(function()
    H.assertEq(scaleAt ~= nil, true, "the battle was won (WinBattle reached the reward's scale)")
    local cat = false
    for i = 0, 3 do
      local c = H.readByte(0x3ED8 + 2 * i)
      -- (WinBattle's Cat Hood test: relic effects 4 bit 4, a member alive at the win)
      if c ~= 0xFF and H.readByte(0x3C59 + 2 * i) & 0x10 ~= 0 and H.readWord(0x3BF4 + 2 * i) > 0 then cat = true end
    end
    local back = scaleAt.counted[B0.slot] and B0.k or 0
    local want = math.min(scaleAt.own * MUL // 16, 0xFFFFFF) + back
    if cat then want = want * 2 end
    want = math.min(want, 0xFFFFFF)
    local got = gil() - B0.purse
    H.log(string.format("[gil] won: own gold %d (x%d/16 = %d), the take %d %s, Cat Hood %s; the sum at the scale %d; "
      .. "paid %d, want %d", scaleAt.own, MUL, scaleAt.own * MUL // 16, B0.k, scaleAt.counted[B0.slot] and
      "back (its holder counted)" or "gone (its holder not counted)", tostring(cat), scaleAt.sum, got, want))
    H.assertEq(scaleAt.counted[B0.slot] == true, true, "the take's holder is counted at the win (it was killed)")
    H.assertEq(got, want, "RULE stolen: the win pays the monsters' own gold scaled, and the stolen gil exactly")
    H.assertEq(gpLine, got, "the victory's line says \"Got <the gil paid> GP\"")
  end),
  H.logStep("[gil] PASS: the stolen gil came back as it was taken"),
})
