-- @suite slow
-- battle_hirepincer.lua -- SETZER's Hired Help in a pincer, and the fourth
-- hire SHADOW, for hire with SHADOW not in the party (kits.md "Each hire is
-- somebody new"; coverage-v064: Ot6CoinAnim's pincer arms, Ot6HireCoord @y,
-- Ot6HireOut @up, Ot6HireWalk's pincer walk, Ot6HireMark's fourth hire and
-- Ot6ShadowHirable ran in no run).
--
-- A pincer, measured (build/attempts/wt/v065-saves/hire/): InitBattle seeds
-- $be with the game clock's frame times four ($021E << 2), draws 14 + 2 a
-- monster from it before ChooseBattleType (c: 20 for three monsters, 22 for
-- four, on every battle of build/attempts/wt/v065-saves/hire/c.log.gz),
-- and ChooseBattleType's roll is RNGTbl[$be + 1] scaled by the permitted types' rates
-- (RandBitWithRate, RandBitRateTbl+$10).  So a formation that permits a
-- pincer is dealt one only on the clock frames whose seed lands that roll
-- in the pincer's band -- with an odd monster count (c a multiple of four)
-- on none of the 60 (Kefka's Tower's first map, formation $149: 60 seeds
-- tried, none a pincer), with an even count on one.  And a step on the
-- field opens its battle on a four-frame cadence, so a wait before one step
-- reaches every fourth clock frame.
--
-- Played: Continue wor-kt-goddess-v1 (map 354 of Kefka's Tower: TERRA,
-- EDGAR, RELM and SETZER; every formation of the map permits a pincer, two
-- of them with two monsters) and walk a two-tile lap off the save point into
-- the map's random battles.  Every lap step starts from a snapshot taken on
-- its tile.  At each battle's open the suite reads, read-only, the seed, the
-- $be ChooseBattleType starts from and the types it may roll, holds its
-- model of the roll to the arrangement the game dealt (a mismatch fails),
-- and when the formation permits a pincer that was not dealt, asks the model
-- for a clock frame within the step's reach that deals one: found, the
-- step's snapshot is restored and the step waited that many more frames
-- (logged); one off the step's cadence, the step is tried again after the
-- field menu is opened and closed (held open 1, 2 ... 12 frames: the field
-- restarts its cadence as the menu closes); none, the battle is played.  In
-- every battle played SETZER Defends twice and plays Hired Help at 3 BP
-- through the real menu (H.setzerBattle) at a standing monster, the others
-- Defending, and every hire is held to H.hireCrewCheck (the animation's own state, as
-- battle_hirecrew: each pass's figure and its sheet, every swap hidden and
-- out of sight, no tile pinned, SETZER home with his pose).  Until both:
--   * a hire in a pincer: every pass a pincer's; every walked-in figure
--     arrives at SETZER's own screen x and y; every swap at SETZER's x (the
--     walk is up the party's column) with the sprite wholly above the top
--     edge;
--   * a hire with four passes: the fourth is SHADOW (Ot6ShadowHirable: he
--     was recruited and waited for), walked in on his own sheet.
-- Negative controls (configure.py): hireside (Ot6CoinAnim never takes a
-- pincer's axis: the hires walk sideways), red at "swap 1: the slot
-- stands out of sight"; hireghost (Ot6ShadowHirable answers no), red at
-- "pass 4: the Shadow comes".  Nothing is written.
-- @checkpoint wor-kt-goddess-v1
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local HIRE = 0x5A
local MAP = 354
local MAX_BATTLES = 16
local HC
local S = { retry = false, wait = 0 }
local goal = { pincer = false, shadow = false }
local battles = 0
H.careMagic, H.careCastFirst = true, true
local function still() return not H.battleLoadStarted() and H.hasControl() and H.tileAligned() end

-- ------------------------------------------------- the battle type roll --
local function romB(a) return H.readRomByte(a & 0x3FFFFF) end
-- ChooseBattleType's roll, from the $be it starts on and the types it may
-- roll ($F0 bits, as RandBitWithRate gets them): 0 normal, 1 back, 2 pincer, 3 side
local function rollType(be, allowed)
  local rates = H.sym("RandBitRateTbl") + 0x10
  local a, acc, vals = allowed & 0xFF, 0, {}
  for i = 0, 3 do
    local carry = (a & 0x80) ~= 0
    a = (a << 1) & 0xFF
    if carry then acc = (acc + romB(rates + i) + 1) & 0xFF end
    vals[3 - i] = acc
  end
  local r = romB(H.sym("RNGTbl") + ((be + 1) & 0xFF))     -- RandA: inc $be, then the table
  local v = (r * acc) >> 8
  local x = 3
  while x >= 0 and v >= vals[x] do x = x - 1 end
  return x
end

-- --------------------------------------------------------------- the lap --
local LAP
local function pickLap(avoid)
  local x0, y0 = H.fieldX(), H.fieldY()
  LAP = nil
  for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
    local x, y = x0 + d[1], y0 + d[2]
    local p = H.bfsPath(x, y)
    if p and #p == 1 and not (avoid and avoid[1] == x and avoid[2] == y) then LAP = { { x0, y0 }, { x, y } }; break end
  end
  H.assertEq(LAP ~= nil, true, string.format("a two-tile lap on map %d at (%d,%d)", H.mapId() & 0x1FF, x0, y0))
end
local function lapDir()
  local x, y = H.fieldX(), H.fieldY()
  local to = (x == LAP[1][1] and y == LAP[1][2]) and LAP[2] or LAP[1]
  local p = H.bfsPath(to[1], to[2])
  return p and p[1]
end
local function lapStep()
  local x0, y0, dir
  local calm = 0
  return H.seqStep({
    H.lazy(function()
      if S.retry then
        S.retry = false
        return H.seqStep({
          H.call(function() H.setPad({}); S.req = H.requestLoadState(S.blob) end),
          H.waitFrames(2),
          H.call(function() H.checkReq(S.req, "the lap step's snapshot"); H.rearmInputInjection() end),
          -- the field menu opened and closed, held open S.menu frames: the
          -- field's step cadence restarts as it closes, which moves the
          -- clock frames a step can open its battle on
          (S.menu or 0) > 0 and H.seqStep({
            H.driveUntil(function() return H.readByte(0x0059) ~= 0 and H.readByte(0x26) == 0x05 end, 900, {
              H.pressButtons({ "x" }, 4), H.waitFrames(20),
            }, "the field menu open"),
            H.waitFrames(S.menu),
            H.driveUntil(function() return H.readByte(0x0059) == 0 and still() end, 1200, {
              H.pressButtons({ "b" }, 4), H.waitFrames(20),
            }, "the field menu closed"),
          }) or H.call(function() end),
          H.waitFrames(S.wait),
        })
      end
      return H.seqStep({
        H.waitUntil(still, 6000, "a still tile on the lap", 1),
        H.call(function() S.req = H.requestSaveState() end),
        H.waitFrames(2),
        H.call(function()
          H.checkReq(S.req, "the lap step's snapshot")
          S.blob, S.wait, S.menu = S.req.blob, 0, 0
        end),
      })
    end),
    H.call(function() x0, y0, dir = H.fieldX(), H.fieldY(), lapDir() end),
    H.driveUntil(function()
      return H.battleLoadStarted() or ((H.fieldX() ~= x0 or H.fieldY() ~= y0) and still())
    end, 240, {
      H.call(function() H.setPad(dir and { [dir] = true } or {}) end),
    }, "one lap step"),
    H.release(),
    H.withReset(H.waitUntil(function()
      calm = still() and calm + 1 or 0
      S.opened = H.battleLoadStarted()
      return S.opened or calm >= 20
    end, 600, "the lap step settles or opens a battle", 1), function() calm = 0 end),
  })
end

-- -------------------------------------------------------------- a battle --
local function monHp(s) return H.readWord(0x3BFC + s * 2) end
local function toughest()
  local best, hp = nil, -1
  for s = 0, 5 do
    if H.monStanding(s) and monHp(s) > hp then best, hp = s, monHp(s) end
  end
  return best, hp
end
local function within(list, r)
  local t = {}
  for _, v in ipairs(list) do if v.f >= r.f and v.f <= r.ended then t[#t + 1] = v end end
  return t
end

local function checkPincer(r, passes)
  local tag = "the pincer's hire"
  local ex
  for _, e in ipairs(HC.execs) do if e.f == r.f then ex = e end end
  local walked = 0
  for k, p in ipairs(passes) do
    H.assertEq(p.pincer, true, string.format("%s pass %d: a pincer's ($201F = 2)", tag, k))
    if p.arrive then
      walked = walked + 1
      H.assertEq(p.arrive.x, ex.x, string.format("%s pass %d: the %s walked in at SETZER's screen x", tag, k,
        H.HIRE_FIG_NAME[(p.mark >> 4) & 7]))
      H.assertEq(p.arrive.y, ex.y, string.format("%s pass %d: ...and down to SETZER's screen y", tag, k))
    end
  end
  H.assertEq(walked > 0, true, tag .. ": a figure walked in")
  local n = 0
  for _, s in ipairs(within(HC.swaps, r)) do
    n = n + 1
    H.assertEq(s.x, ex.x, string.format("%s swap %d: at SETZER's screen x (%d; the walk is up the column)", tag, n,
      s.x))
    H.assertEq(s.y + s.lift <= -32, true, string.format("%s swap %d: wholly above the top edge (anchor %d)", tag, n,
      s.y + s.lift))
  end
  H.assertEq(n > 0, true, tag .. ": the figures were swapped in")
  goal.pincer = true
  H.log(string.format("[hirepincer] PINCER: %d passes, %d walked in, %d swaps, all up SETZER's column", #passes,
    walked, n))
end

local function battleSteps()
  local plan
  return {
    H.waitUntil(function() return H.battleActive() and H.monstersPresent() > 0 end, 1200, "the battle is up", 2),
    H.waitFrames(10),
    H.lazy(function()
      local t, form = H.readByte(0x201F), H.readWord(0x11E0) & 0x3FF
      local c = (S.beChoose - S.seed) & 0xFF
      local model = rollType(S.beChoose, S.allowed)
      H.log(string.format("[hirepincer] battle (wait %d): seed $be=%02X from $021E=%d, formation $%03X (%d monsters), "
        .. "ChooseBattleType from $be=%02X (c %d), types $%02X: dealt %d (%s), the model %d", S.wait, S.seed,
        S.phase, form, H.monstersPresent(), S.beChoose, c, S.allowed, t, H.BATTLE_TYPES[t] or "?", model))
      H.assertEq(model, t, "the model of ChooseBattleType's roll deals what the game dealt")
      if not goal.pincer and t ~= 2 and (S.allowed & 0x40) ~= 0 then
        local frames = {}
        for p = 0, 59 do
          if rollType((4 * p + c) & 0xFF, S.allowed) == 2 then frames[#frames + 1] = p end
        end
        for _, p in ipairs(frames) do
          if (p - S.phase) % 4 == 0 then
            local j = ((p - S.phase) % 60) // 4
            H.log(string.format("[hirepincer] the clock's frame %d deals this formation a pincer: the step again, "
              .. "%d frames later (menu held %d)", p, S.wait + 4 * j, S.menu or 0))
            S.retry, S.wait = true, S.wait + 4 * j
            return H.call(function() end)
          end
        end
        if #frames > 0 and (S.menu or 0) < 12 then
          -- the frames that deal it are out of this step's reach (a step opens
          -- its battle on every fourth clock frame): move the cadence
          S.retry, S.wait, S.menu = true, 0, (S.menu or 0) + 1
          H.log(string.format("[hirepincer] the clock's frames %s deal this formation a pincer, none of them on "
            .. "this step's cadence (frame %d): the step again after the field menu, held %d frames",
            table.concat(frames, ","), S.phase, S.menu))
          return H.call(function() end)
        end
        H.log(string.format("[hirepincer] %s deals this formation a pincer within the search",
          #frames == 0 and "no clock frame" or "no cadence"))
      end
      local slot, hp = toughest()
      H.log(string.format("[hirepincer] SETZER hires (the toughest body: slot %d, %d HP; the fee %d)", slot, hp,
        50 * H.readByte(0x1600 + 37 * 9 + 8)))
      -- (no slot asked for: by SETZER's turn the toughest may have fallen)
      plan = { { row = "defend" }, { row = "defend" }, { row = HIRE, boost = 3 } }
      return H.seqStep({
        H.lazy(function() return H.setzerBattle(plan, {}) end),
        H.waitUntil(still, 6000, "back on the map", 1),
        -- the party walks into each battle whole (the line's care: the bag and the spells)
        H.fieldCare({ tag = "care after the battle", threshold = 1.0 }),
        H.call(function()
          battles = battles + 1
          local got = nil
          for _, rec in ipairs(H.vars.setzer) do if rec.row == HIRE then got = rec end end
          if got then
            local passes = H.hireCrewCheck(got, string.format("battle %d's hire (%d BP)", battles, got.boost))
            if passes[1] and passes[1].pincer then checkPincer(got, passes) end
            if got.boost == 3 and #passes == 4 then
              H.assertEq(passes[4].fielded, false, "SHADOW is not in the battle party")
              H.assertEq(passes[4].hirable, true, "SHADOW can be hired ($02E3)")
              H.assertEq(H.HIRE_FIG_NAME[(passes[4].mark >> 4) & 7], "Shadow", "the fourth hire is SHADOW")
              goal.shadow = true
            end
          end
          H.log(string.format("[hirepincer] after battle %d: pincer %s, SHADOW %s", battles, tostring(goal.pincer),
            tostring(goal.shadow)))
          H.assertEq(battles <= MAX_BATTLES, true, string.format("a pincer's hire and a fourth hire within %d "
            .. "battles", MAX_BATTLES))
        end),
      })
    end),
  }
end

H.run({ maxFrames = 4000000 }, {
  H.bootCheckpoint("wor-kt-goddess-v1"),
  H.call(function()
    HC = H.hireCrewArm()
    local at = H.seedStoreAddr()
    emu.addMemoryCallback(function()
      S.seed, S.phase = emu.getState()["cpu.a"] & 0xFF, H.seedPhase()
    end, emu.callbackType.exec, at, at)
    local cb = H.sym("ChooseBattleType")
    emu.addMemoryCallback(function() S.beChoose = H.readByte(0xBE) end, emu.callbackType.exec, cb, cb)
    local rb = H.sym("RandBitWithRate")
    emu.addMemoryCallback(function()
      local st = emu.getState()
      if (st["cpu.x"] & 0xFF) == 0x10 then S.allowed = st["cpu.a"] & 0xFF end
    end, emu.callbackType.exec, rb, rb)
    H.assertEq(H.mapId() & 0x1FF, MAP, "the save stands on map 354 of Kefka's Tower")
    local seated = false
    for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == 3 then seated = true end end
    local p = H.activeParty()
    H.assertEq((H.readByte(0x1850 + 9) & 7) == p, true, "SETZER walks in the active group")
    H.assertEq((H.readByte(0x1850 + 3) & 7) == p, false, "SHADOW is not in SETZER's group")
    H.assertEq(H.shadowHirable(), true, "SHADOW can be hired ($02E3: the line waited for him)")
    for c = 0, 13 do
      if (H.readByte(0x1850 + c) & 7) == p then
        for k = 0x23, 0x24 do
          H.assertEq(H.readByte(0x1600 + 37 * c + k) ~= 0xE1, true, "nobody in the group wears the Back Guard")
        end
      end
    end
    S.save = { H.fieldX(), H.fieldY() }
    pickLap(nil)
  end),
  H.fieldCare({ tag = "care before the walk", threshold = 1.0 }),
  -- off the save point (its script re-fires under the party), then the lap
  lapStep(),
  H.call(function() pickLap(S.save) end),
  H.driveUntil(function() return goal.pincer and goal.shadow end, 3500000, {
    lapStep(),
    H.cond(function() return S.opened end, battleSteps(), {}),
  }, "a pincer's hire and the fourth hire"),
  H.call(function() H.log("[hirepincer] PASSED: the hires walk up the column in a pincer; the fourth is SHADOW") end),
})
