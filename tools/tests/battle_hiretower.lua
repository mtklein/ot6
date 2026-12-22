-- @suite slow
-- battle_hiretower.lua -- SETZER's Hired Help at 3 BP with SHADOW seated
-- beside him: the fourth hire is Interceptor, who bounds in with his own
-- counterattack (kits.md "Each hire is somebody new"; coverage-v064:
-- Ot6HireMark's fourth-hire arm, Ot6ShadowFielded's yes and Ot6CoinAnim's
-- Interceptor strike ran in no run -- no line fixture seats SHADOW with
-- SETZER, and battle_hirecrew's 3 BP hire reaches the fourth pass only when
-- its target outlives two hires).
--
-- Played: Continue wor-desert-v1 (every character with the party), fly the
-- Falcon to Kefka's Tower (battle_alonerows' flight) and answer its
-- party_menu 3 with SETZER, SHADOW, TERRA and CELES in the first group
-- (LOCKE, then RELM, alone in the others).  Walk a two-tile lap on the
-- tower's first map (334) into its random battles; in each, SETZER Defends
-- twice and plays Hired Help at 3 BP through the real menu
-- (H.setzerBattle) at the monster with the most HP, the others Defending.
-- Every lap step starts from a snapshot taken on its tile; a battle whose
-- hire ran fewer than four passes (its target fell after the first, or the
-- battle ended before the hire) is played again from that snapshot four
-- frames later (the next battle seed: the game clock's frame, $021E, moves
-- once every four frames the field waits), each try logged, at most 60;
-- then the lap goes on to the next encounter.
-- Asserted, through H.hireCrewCheck (the animation's own state, as
-- battle_hirecrew): four passes -- the merchant, the soldier and the Imp
-- walked in, each paid one struck; the fourth Interceptor, SHADOW seated
-- (Ot6ShadowFielded), his counterattack ($FC) asked for with nobody walked
-- in, drawn when a body was left; every swap out of sight with the slot
-- hidden; no tile pinned; SETZER home with his pose.
-- Negative control (configure.py): the mutant hirenofield (Ot6ShadowFielded
-- never answers yes) sends SHADOW himself in as the fourth: red at "the
-- Interceptor comes".  Nothing is written.
-- @checkpoint wor-desert-v1
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local TERRA, LOCKE, SHADOW, CELES, RELM, SETZER = 0, 1, 3, 6, 8, 9
local NAMES = H.SPLIT_NAMES
local HIRE = 0x5A
local TOWER_LANDING = { 137, 198 }
local MAP_TOWER = 334
local VECTAUR, BRONTAUR, OSCAR = 0x080, 0x084, 0x0B7
local ICE, FIRE = 0x01, 0x00
local FIGHT = {}
FIGHT.nuke = function()
  if H.formationHas({ [OSCAR] = true }) then return { FIRE } end
  if H.formationHas({ [VECTAUR] = true, [BRONTAUR] = true }) then return { ICE } end
  return nil
end
H.NAV_REFIRE_HOLD = true
H.careThreshold = 1.0
H.careMagic, H.careCastFirst = true, true
local SPLIT = { { SETZER, SHADOW, TERRA, CELES }, { LOCKE }, { RELM } }

local K = H.worLegKit({ fight = FIGHT, links = {}, names = NAMES })
local map, settled, board, watches = K.map, K.settled, K.board, K.watches
local function still() return not H.battleLoadStarted() and H.hasControl() and H.tileAligned() end

local HC
local S = { retry = false, wait = 0 }
local WAIT_STEP, MAX_WAIT = 4, 4 * 59
local MAX_BATTLES = 12
local battles, recDone = 0, false

-- the lap: two tiles a step apart, from where the party stands
local LAP
local function pickLap()
  local x0, y0 = H.fieldX(), H.fieldY()
  LAP = nil
  for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
    local p = H.bfsPath(x0 + d[1], y0 + d[2])
    if p and #p == 1 then LAP = { { x0, y0 }, { x0 + d[1], y0 + d[2] } }; break end
  end
  H.assertEq(LAP ~= nil, true, string.format("a two-tile lap from map %d (%d,%d)", map(), x0, y0))
end
local function lapDir()
  local x, y = H.fieldX(), H.fieldY()
  local to = (x == LAP[1][1] and y == LAP[1][2]) and LAP[2] or LAP[1]
  local p = H.bfsPath(to[1], to[2])
  return p and p[1]
end

-- one lap step from a snapshot on its tile: a fresh snapshot, or the last
-- one restored with S.wait more frames before the step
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
          H.waitFrames(S.wait),
        })
      end
      return H.seqStep({
        H.waitUntil(still, 6000, "a still tile on the lap", 1),
        H.call(function() S.req = H.requestSaveState() end),
        H.waitFrames(2),
        H.call(function()
          H.checkReq(S.req, "the lap step's snapshot")
          S.blob, S.wait = S.req.blob, 0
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
    -- the step's encounter opens once it is on its tile: wait it out, or 20 calm frames
    H.withReset(H.waitUntil(function()
      calm = still() and calm + 1 or 0
      S.opened = H.battleLoadStarted()
      return S.opened or calm >= 20
    end, 600, "the lap step settles or opens a battle", 1), function() calm = 0 end),
  })
end

local function monHp(s) return H.readWord(0x3BFC + s * 2) end
local function toughest()
  local best, hp = nil, -1
  for s = 0, 5 do
    if H.monStanding(s) and monHp(s) > hp then best, hp = s, monHp(s) end
  end
  return best, hp
end

local function hirePasses(got)
  local n = 0
  if got then for _, p in ipairs(HC.passes) do if p.f >= got.f and p.f <= got.ended then n = n + 1 end end end
  return n
end

local function battleSteps()
  local plan
  return {
    H.waitUntil(function() return H.battleActive() and H.monstersPresent() > 0 end, 1200, "the battle is up", 2),
    H.waitFrames(10),
    H.call(function()
      local slot, hp = toughest()
      -- a hire's fee is 50 a level and its hit twice that, halved while the
      -- body's shields hold: a fourth pass needs a body that outlives two
      local fee = 50 * H.readByte(0x1600 + 37 * SETZER + 8)
      S.hire = hp >= 3 * fee
      H.log(string.format("[hiretower] battle (wait %d): seed $be=%02X from $021E=%d, formation $%03X, type %d; "
        .. "the toughest body slot %d (%d HP, the fee %d): %s", S.wait, S.seed or 0, S.phase or 0,
        H.readWord(0x11E0) & 0x3FF, H.readByte(0x201F), slot, hp, fee, S.hire and "SETZER hires at it"
        or "fought out"))
      plan = { { row = "defend" }, { row = "defend" }, { row = HIRE, boost = 3, slot = slot } }
    end),
    H.lazy(function()
      if S.hire then return H.setzerBattle(plan, {}) end
      local F = H.newFightDriver("hiretower", { tactical = true, boost = true, items = true })
      return H.driveUntil(function() return not H.battleLoadStarted() end, 60000, {
        H.call(function() F.frame() end),
      }, "the battle fought out")
    end),
    H.waitUntil(still, 6000, "back on the map", 1),
    -- the party walks into each battle whole (the line's care: the bag and the spells)
    H.fieldCare({ tag = "care after the battle", threshold = 1.0 }),
    H.call(function()
      if not S.hire then return end
      local got = nil
      for _, rec in ipairs(H.vars.setzer) do if rec.row == HIRE then got = rec end end
      local n = hirePasses(got)
      if got and got.boost == 3 and n == 4 then
        local passes = H.hireCrewCheck(got, "the hire (3 BP)")
        local fourth = H.HIRE_FIG_NAME[(passes[4].mark >> 4) & 7]
        H.assertEq(passes[4].fielded, true, "SHADOW is seated in the battle party (Ot6ShadowFielded's yes)")
        H.assertEq(fourth, "Interceptor", "the fourth hire: the Interceptor comes")
        H.log(string.format("[hiretower] the fourth hire: %s, his counterattack %s", fourth,
          passes[4].dogDrawn and "drawn on the body left" or "asked for, no body left to draw it on"))
        recDone = true
        return
      end
      battles = battles + 1
      H.log(string.format("[hiretower] the hire %s (%d passes); again", got and string.format("ran at %d BP",
        got.boost) or "never ran", n))
      H.assertEq(battles <= MAX_BATTLES, true, string.format("four hires within %d battles", MAX_BATTLES))
      if S.wait < MAX_WAIT then S.retry, S.wait = true, S.wait + WAIT_STEP end
    end),
  }
end

H.run({ maxFrames = 4000000 }, {
  H.bootCheckpoint("wor-desert-v1"),
  watches(),
  H.call(function()
    HC = H.hireCrewArm()
    -- the battle seed InitBattle stores ($021E << 2 into $be), read as it lands
    local at = H.seedStoreAddr()
    emu.addMemoryCallback(function()
      S.seed, S.phase = emu.getState()["cpu.a"] & 0xFF, H.seedPhase()
    end, emu.callbackType.exec, at, at)
    H.assertEq(H.shadowHirable(), true, "SHADOW can be hired ($02E3: the line waited for him)")
  end),
  board(),
  H.waitUntil(function() return H.airshipControl() end, 3000, "the pilot's controls", 5),
  H.flyTo(TOWER_LANDING[1], TOWER_LANDING[2], { what = "the Falcon to Kefka's Tower", entersMap = true, fight = FIGHT,
    maxFrames = 20000 }),
  H.driveUntil(function() return H.readByte(0x0059) ~= 0 and H.readByte(0x26) == 0x2d end, 9000, {
    H.call(function() H.setPad((H.dialogWaiting() and H.frame % 8 < 4) and { "a" } or {}) end),
  }, "the tower's party menu (party_menu 3)"),
  H.waitFrames(20),
  H.partySelect(SPLIT, { tag = "the tower's three groups" }),
  H.advanceStory(function() return map() == MAP_TOWER and settled() end, 12000, { playBattles = "tactical",
    fight = FIGHT }),
  H.call(function()
    for g, ids in ipairs(SPLIT) do
      for _, ch in ipairs(ids) do
        H.assertEq(H.partyOfChar(ch), g, string.format("%s is in party %d", NAMES[ch], g))
      end
    end
    H.assertEq(H.activeParty(), 1, "the first group walks")
    pickLap()
  end),
  H.lazy(function() return H.splitBegin({ shares = { [1] = 4, [2] = 0, [3] = 0 } }) end),
  H.driveUntil(function() return recDone end, 3000000, {
    lapStep(),
    H.cond(function() return S.opened end, battleSteps(), {}),
  }, "the fourth hire"),
  H.call(function() H.log("[hiretower] PASSED: the fourth hire with SHADOW seated is Interceptor") end),
})
