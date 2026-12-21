-- @suite savestate=wor_tritoch slow
-- battle_dances.lua -- every Dance MOG knows, danced by name: the steps it
-- plays are that dance's, at its price, and a stumble (the coverage survey's
-- gap 15: no dance on the line, and the dance suites do not name the dance
-- they play).
--
-- docs/PLAYING.md (Mog): the eight dances and their terrains; "A Dance costs
-- 8 MP: 20 with 1 point, 50 with 2, 99 with 3"; "Away from its own terrain a
-- Dance fails half the time, as in FF6 ... A failed Dance costs no MP, but you
-- lose the points"; "Each Dance has four steps, and Mog dances one each turn."
-- The steps are DanceProp's four attacks a dance (dance_prop.asm), read from
-- the ROM; the odds of each tier are battle_danceodds' and
-- battle_danceopener's, the multiplier battle_danceboost's.  This suite names
-- the dance.
--
-- Played, nothing written: wor_tritoch (UMARO, MOG, TERRA and CELES on the
-- World of Ruin's map; MOG knows the dances $1D4C holds), the map walked left
-- and right into encounters.  One battle a dance, in id order, each started
-- through the real menus (H.kitBattle: R on the command window to the tier,
-- Dance, the dance) at tier (n mod 4) for the n-th dance; TERRA and CELES
-- Defend while MOG dances.  Each start:
--   RULE start: Cmd_13 starts the dance chosen ($32E1 on his seat);
--   RULE price: a dance that starts is charged 8 / 20 / 50 / 99 MP at
--     CalcAttackEffect for 0-3 points; a stumble ("Stumbled!!",
--     Ot6DanceStumble) is charged nothing and spends its points;
--   RULE steps: the start's opener and every step he dances after it in that
--     battle are among the dance's four DanceProp attacks (each logged by name
--     and step); at 3 points the opener is the rare step, the fourth;
-- A dance that stumbled is danced again in the next battle.  At least one
-- stumble must be seen: if the dances gave none, an off-terrain dance is
-- started at 0 points until one stumbles (at most eight battles: 1/2 each).
-- Mutant dancestep (RandDance reads the wrong dance's row: DanceProp+4) is red
-- at "RULE steps".
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_tritoch.mss.lua"

local MOG, CMD_DANCE = 0x0A, 0x13
local KNOWN = 0x1D4C
local NAMES = { [0] = "Wind Song", "Forest Suite", "Desert Aria", "Love Sonata", "Earth Blues", "Water Rondo",
  "Dusk Requium", "Snowman Jazz" }
local PRICE = { [0] = 8, 20, 50, 99 }                -- docs/PLAYING.md
local DANCEPROP = H.sym("DanceProp") & 0x3FFFFF
local BGDANCE = H.sym("BattleBGDance") & 0x3FFFFF
local function step(d, i) return H.readRomByte(DANCEPROP + d * 4 + i) end

local function seatOf(ch)
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) == ch and (H.readByte(0x3AA0 + s * 2) & 1) == 1 then return s end
  end
end
local function dancing(s) return (H.readByte(0x3EF8 + s * 2) & 0x01) ~= 0 end

local queue = {}             -- the dances still to dance, in id order
local n, battles, seat, mode, cur = 0, 0, nil, nil, nil
local stumbles, hunting = 0, false
local danced = {}            -- danced[d] = steps seen
local plan = {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function()
    if seat == nil or cur == nil or (emu.getState()["cpu.y"] & 0xFF) ~= seat * 2 then return end
    local e = seat * 2
    if not dancing(seat) and cur.start == nil then
      cur.start = { f = H.frame, pend = H.readByte(0x3E9D + e), bank0 = H.readByte(0x3E9C + e),
        mp0 = H.readWord(0x3C08 + e), b6 = H.readByte(0xB6) }
    else
      cur.steps[#cur.steps + 1] = { f = H.frame, b6 = H.readByte(0xB6), dance = H.readByte(0x32E1 + e) }
    end
  end, emu.callbackType.exec, H.sym("Cmd_13"), H.sym("Cmd_13"))
  -- the start's dance, once Cmd_13 has fixed it (Ot6DanceTerrain runs right after)
  emu.addMemoryCallback(function()
    if cur == nil or cur.start == nil or cur.start.dance ~= nil then return end
    cur.start.dance = H.readByte(0x32E1 + seat * 2)
    cur.start.bg = H.readByte(0x11E2)
  end, emu.callbackType.exec, H.sym("Ot6DanceTerrain"), H.sym("Ot6DanceTerrain"))
  emu.addMemoryCallback(function()
    if cur == nil or cur.start == nil or cur.start.ended then return end
    cur.start.stumbled = H.frame
  end, emu.callbackType.exec, H.sym("Ot6DanceStumble"), H.sym("Ot6DanceStumble"))
  -- the start's charge, read where it is paid (battle_rage's reading of CalcAttackEffect)
  local CAE = H.sym("CalcAttackEffect")
  local site
  for i = 0, 0x400 do
    local a = (CAE & 0x3FFFFF) + i
    if H.readRomByte(a) == 0xAD and H.readRomWord(a + 1) == 0x3A4C and H.readRomByte(a + 3) == 0xF0
       and H.readRomByte(a + 5) == 0x38 and H.readRomByte(a + 6) == 0xBD and H.readRomWord(a + 7) == 0x3C08
       and H.readRomByte(a + 9) == 0xED and H.readRomWord(a + 10) == 0x3A4C then
      site = CAE + i
      break
    end
  end
  H.assertEq(site ~= nil, true, "found CalcAttackEffect's `lda $3a4c / ... / sbc $3a4c` charge")
  emu.addMemoryCallback(function()
    if cur == nil or cur.start == nil or cur.start.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    cur.start.charged = (cur.start.charged or 0) + H.readWord(0x3A4C)
  end, emu.callbackType.exec, site, site)
  local ae = H.sym("Ot6ActionEnd")
  emu.addMemoryCallback(function()
    if cur == nil or cur.start == nil or cur.start.ended or (emu.getState()["cpu.x"] & 0xFF) ~= seat * 2 then return end
    cur.start.ended = H.frame
  end, emu.callbackType.exec, ae, ae)
end

local function startSettled()
  local s = cur and cur.start
  if s == nil or s.ended == nil or H.frame <= s.ended + 30 then return false end
  if s.bank1 == nil then
    local e = seat * 2
    s.bank1, s.mp1 = H.readByte(0x3E9C + e), H.readWord(0x3C08 + e)
  end
  return true
end

local function decide()
  battles = battles + 1
  H.assertEq(battles <= 40, true, "every dance and a stumble within 40 battles")
  seat, plan, mode, cur = seatOf(MOG), {}, "fightout", nil
  H.assertEq(seat ~= nil, true, "MOG is seated")
  local e = seat * 2
  local bg = H.readByte(0x11E2)
  local native = H.readRomByte(BGDANCE + bg)
  H.log(string.format("[dances] battle %d: MOG seat %d MP %d bank %d; background $%02X (its dance %s)", battles, seat,
    H.readWord(0x3C08 + e), H.readByte(0x3E9C + e), bg, NAMES[native] or string.format("$%02X", native)))
  if H.readWord(0x3BF4 + e) == 0 or (H.readByte(0x3EE4 + e) & 0xE2) ~= 0 then
    H.log("[dances] MOG cannot act: fought out")
    return
  end
  local d, tier
  if #queue > 0 then
    d, tier = queue[1], n % 4
  else
    -- the stumble hunt: a dance off this background's, at 0 points
    hunting = true
    for _, k in ipairs(danced.order) do if d == nil and k ~= native then d = k end end
    tier = 0
    if d == nil then H.log("[dances] every known dance is this background's: fought out"); return end
  end
  H.assertEq(H.readWord(0x3C08 + e) >= PRICE[tier], true, string.format("MOG holds the %d MP a tier-%d dance needs",
    PRICE[tier], tier))
  cur = { dance = d, tier = tier, steps = {}, native = native }
  mode = "play"
  plan = { { who = MOG, cmd = CMD_DANCE, dance = d, boost = tier, bank = tier } }
  H.log(string.format("[dances] dancing %s (%d) at %d point(s)%s", NAMES[d], d, tier,
    d == native and " (its own terrain)" or ""))
end

local function judge()
  local s = cur.start
  if s == nil or s.bank1 == nil then
    H.log("[dances] the start did not settle before the battle ended: danced again")
    return
  end
  H.assertEq(s.dance, cur.dance, string.format("RULE start: Cmd_13 started %s ($32E1 = %d)", NAMES[cur.dance],
    cur.dance))
  H.assertEq(s.pend, cur.tier, string.format("RULE start: at the %d point(s) raised", cur.tier))
  if s.stumbled then
    stumbles = stumbles + 1
    H.log(string.format("[dances] f%d %s STUMBLED at %d point(s): charged %d MP, bank %d -> %d, MP %d -> %d",
      s.f, NAMES[cur.dance], cur.tier, s.charged or 0, s.bank0, s.bank1, s.mp0, s.mp1))
    H.assertEq(cur.dance ~= cur.native, true, "RULE start: a dance on its own terrain never stumbles")
    H.assertEq(s.charged or 0, 0, "RULE price: a stumble is charged no MP")
    H.assertEq(s.mp1, s.mp0, "RULE price: and the pool is untouched")
    local regen = (cur.tier == 0 and s.bank0 < 5) and 1 or 0
    H.assertEq(s.bank1, s.bank0 - cur.tier + regen, string.format("RULE price: a stumble spends its %d point(s)%s",
      cur.tier, cur.tier == 0 and " (unboosted: the turn's pip)" or " (and earns no pip)"))
    if hunting then queue = {} end
    return
  end
  H.assertEq(s.charged or 0, PRICE[cur.tier], string.format("RULE price: %s at %d point(s) is charged %d MP",
    NAMES[cur.dance], cur.tier, PRICE[cur.tier]))
  -- the start's own turn dances the opener (Ot6DanceOpener, at the menu's
  -- confirm): one of the four, and at 3 points the rare one, the fourth
  local opener
  for i = 0, 3 do if step(cur.dance, i) == s.b6 then opener = i end end
  H.assertEq(opener ~= nil, true, string.format("RULE steps: the start's opener $%02X is one of %s's four steps", s.b6,
    NAMES[cur.dance]))
  if cur.tier == 3 then
    H.assertEq(opener, 3, "RULE steps: at 3 points the dance opens on its rare step, the fourth")
  end
  local t = { string.format("opener $%02X(step %d)", s.b6, opener + 1) }
  for _, st in ipairs(cur.steps) do
    local which
    for i = 0, 3 do if step(cur.dance, i) == st.b6 then which = i end end
    t[#t + 1] = string.format("f%d $%02X(step %s)", st.f, st.b6, tostring(which and which + 1))
    H.assertEq(st.dance, cur.dance, string.format("RULE steps: the step at f%d is %s's ($32E1)", st.f,
      NAMES[cur.dance]))
    H.assertEq(which ~= nil, true, string.format("RULE steps: attack $%02X at f%d is one of %s's four steps "
      .. "($%02X $%02X $%02X $%02X)", st.b6, st.f, NAMES[cur.dance], step(cur.dance, 0), step(cur.dance, 1),
      step(cur.dance, 2), step(cur.dance, 3)))
  end
  H.log(string.format("[dances] %s at %d point(s): started f%d, charged %d MP, steps %s", NAMES[cur.dance], cur.tier,
    s.f, s.charged or 0, table.concat(t, " ")))
  if #cur.steps == 0 then
    H.log("[dances] no step was danced: danced again")
    return
  end
  danced[cur.dance] = #cur.steps
  if not hunting then
    table.remove(queue, 1)
    n = n + 1
  end
end

local flip = false
local function encounter()
  return H.driveUntil(function() return H.battleLoadStarted() end, 40000, {
    H.call(function()
      if H.battleLoadStarted() or not H.worldHasControl() then H.setPad({}); return end
      if not H.worldAligned() then return end
      flip = not flip
      H.setPad({ [flip and "left" or "right"] = true })
    end),
  }, "a world-map encounter fires")
end

H.run({ maxFrames = 2400000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() end, 6000,
    "world control"),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + MOG) & 7) ~= 0, true, "MOG is in the party (wor_tritoch)")
    local k, names = H.readByte(KNOWN), {}
    danced.order = {}
    for d = 0, 7 do
      if (k >> d) & 1 == 1 then
        queue[#queue + 1] = d
        danced.order[#danced.order + 1] = d
        names[#names + 1] = NAMES[d]
      end
    end
    H.log(string.format("[dances] MOG knows %d dance(s), $1D4C = $%02X: %s", #queue, k, table.concat(names, ", ")))
    H.assertEq(#queue >= 2, true, "MOG knows two dances or more")
    arm()
  end),
  H.driveUntil(function() return #queue == 0 and (stumbles > 0) end, 2380000, {
    H.cond(function() return not H.battleLoadStarted() end,
      { H.fieldCare({ tag = "dances" }), encounter(), H.release() }, {}),
    H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 5),
    H.waitFrames(30),
    H.call(decide),
    H.cond(function() return mode == "play" end, {
      H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 40000,
        planDone = function()
          if not startSettled() then return false end
          if cur.start.stumbled then return true end
          return #cur.steps >= 3 or not dancing(seat)
        end }),
      H.call(function()
        startSettled()
        judge()
      end),
    }, {}),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      "back on the world map", 5),
  }, "every dance he knows, and a stumble"),
  H.call(function()
    for _, d in ipairs(danced.order) do
      H.log(string.format("[dances] %s: %d step(s) seen", NAMES[d], danced[d] or 0))
      H.assertEq((danced[d] or 0) >= 1, true, NAMES[d] .. " was danced")
    end
    H.log(string.format("[dances] stumbles seen: %d", stumbles))
  end),
  H.logStep("[dances] PASS: every dance MOG knows started by name at its price, its steps its own four, and a "
    .. "stumble that cost no MP and spent its points"),
})
