-- gen_wob_camp_dobermans.lua -- a branch beside SABIN's scenario (coverage survey v0.64, gap 1): the
-- Imperial Camp's sealed-chest gag (_cb0dbe, "Urrgh! The top won't open.", Kick it -> `battle 42`, a
-- sentry and his dogs) dealt in its 3/4 slot: formation 62, Doberman x3.  Group 42 is (62, 46): slot 1 when
-- the group draw (UpdateBattleGrpRng, $1FA2/$1FA3 into RNGTbl, field/battle.asm) is under $C0, slot 2
-- (46, Doberman x2) otherwise.  The line kicks the chest on the draw after the commander's battle 46 and
-- meets formation 46 (camp_intro.log; v0.64's survey: 62 never met).  So here, as a player would, SABIN
-- fights the camp's patrolling soldiers (_cb0d9b, `battle 16`, Soldier x2 + M-TekArmor) until the next
-- draw is under $C0 (read from the counters and the ROM's table: reading is full power), then kicks.
-- (The Templar x2 / Doberman x3 `battle 12` block after _cb0ed6's `return`, event_main.asm:40273-40278,
-- has no label and no caller: dead in vanilla, so group 12 is not a fight a player can meet.)
--
-- Boots `cyan_defence` (CYAN on map 120, before the commander), plays the commander as gen_sabin_camp
-- does (that file's fighter and rides, copied), and ends after the kicked chest's fight with the party
-- back in control on map 117: the state `wob_camp_dobermans`, which nothing boots.
local H = dofile("tools/tests/lib/ot6.lua")
local DOOR = "build/states/cyan_defence.mss.lua"

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end
local function objX(i) return H.readWord(0x086a + 0x29 * i) >> 4 end
local function objY(i) return H.readWord(0x086d + 0x29 * i) >> 4 end
local function facing() return H.readByte(0x087f + H.readWord(0x0803)) end
local function inParty(c) return (H.readByte(0x1850 + c) & 0x07) ~= 0 end
local function seq(steps) return H.cond(function() return true end, steps) end

local NAME_MENU = 0x0200
local function monSpecies(i) return H.readWord(0x57c0 + i * 2) end
local function monHp(i) return H.readWord(0x3bfc + i * 2) end
local function monShields(i) return H.readByte(0x3e40 + i * 2) end
local function monPresent(i) return H.readByte(0x3aa8 + i * 2) % 2 == 1 end
local function monCount()
  local n = 0
  for i = 0, 5 do if monPresent(i) then n = n + 1 end end
  return n
end

-- So scan all four slots -- but VALIDATE THE WHOLE TABLE, not just "some
-- slot looks like HP".  A first attempt that returned true on any single
-- plausible word fired on map 123 while the CYAN name menu was open:
--     $3BF4=FF00 $3BF6=0020 $3BF8=FF00 $3BFA=0020
-- ($3BF6 = 32 reads perfectly like a hit point).  That is OpenMenu_ext
-- scribbling on the same RAM while the field module is suspended, and
-- taking it for a battle made the driver write-clear and mash A at the name
-- menu instead of pressing START -- a new stall in place of the old one.
-- A LOADED battle party table only ever holds a real HP, or 0 / $FFFF for
-- a slot nobody is in; $FF00 is neither, and one impossible word condemns
-- the table.
local function inBattle()
  local any = false
  for i = 0, 3 do
    local hp = H.readWord(0x3bf4 + i * 2)
    if hp == 0xFFFF or hp == 0 then                 -- empty slot: no opinion
    elseif hp < 10000 then any = true               -- a real party member
    else return false end                           -- impossible: not a table
  end
  return any
end

local FACE = { up = 0, right = 1, down = 2, left = 3 }
local NEIGHBOURS = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
}

local function talkToObj(obj, what, maxF)
  local engaged = false
  local function objAt()
    local o = type(obj) == "function" and obj() or obj
    return objX(o), objY(o)
  end
  local function adjacent()
    local ox, oy = objAt()
    return math.abs(ox - H.fieldX()) + math.abs(oy - H.fieldY()) == 1
  end
  local apFrame, apPick = -1000, nil
  local function approach()
    if H.frame - apFrame >= 30 then
      apFrame = H.frame
      local ox, oy = objAt()
      apPick = { ox, oy + 1 }
      for _, c in ipairs(NEIGHBOURS) do
        local cx, cy = ox + c[1], oy + c[2]
        if H.bfsPath(cx, cy) then apPick = { cx, cy }; break end
      end
    end
    return apPick
  end
  local function walkStep()
    return H.navTo(function() return approach()[1] end,
                   function() return approach()[2] end, {
      maxFrames = maxF or 20000, playBattles = "tactical",
      arrive = function()
        return engaged or (adjacent() and H.hasControl() and H.tileAligned())
      end,
    })
  end
  local function pokeStep(round, budget, hard)
    local started, waited, aPh = 0, 0, 0
    return H.driveUntil(function()
      started = (H.eventRunning() or H.dialogWaiting()) and started + 1 or 0
      if started >= 6 then engaged = true; return true end
      waited = waited + 1
      return not hard and waited > budget
    end, budget + 120, {
      H.call(function()
        aPh = (aPh + 1) % 8
        if not (H.hasControl() and H.tileAligned() and adjacent()) then
          H.setPad({}); return
        end
        local ox, oy = objAt()
        local dx, dy = ox - H.fieldX(), oy - H.fieldY()
        local dir = dx == 1 and "right" or dx == -1 and "left"
                 or dy == 1 and "down" or "up"
        if facing() ~= FACE[dir] then H.setPad({ [dir] = true }); return end
        H.setPad(aPh < 4 and { "a" } or {})
      end),
    }, string.format("%s: activation round %d", what, round))
  end
  return seq({
    H.call(function() engaged, apFrame, apPick = false, -1000, nil end),
    walkStep(), pokeStep(1, 600, false),
    H.cond(function() return not engaged end,
      { walkStep(), pokeStep(2, 900, true) }, {}),
    H.release(),
  })
end

local CHOICES = { { want = 0 }, { want = 0 } }
-- the segment's choices through H.newChoice (lib/ot6_field.lua), on this
-- file's own battle reading: nothing read while inBattle(), nothing steered
-- before the dialog waits, a prompt past CHOICES raises, and every landed
-- row is asserted when its window closes
local CH = H.newChoice(CHOICES, { tag = "camp", inBattle = inBattle })
local nameMenus, battles = 0, {}

local MENU, ACTOR = 0x7BCA, 0x62CA
local BP = 0x3E9C                       -- banked boost points, +slot*2
local fightTier = 1
local mStreak, mSeq, mIdx, mTick, mStall = 0, nil, 1, 0, 0
local lost = nil                        -- set by the loss watch
local wipeN = 0                         -- consecutive wiped frames (#163)
local bt = nil                          -- live-fight bookkeeping
local function partyLine()
  local p = {}
  for e = 0, 3 do
    p[#p + 1] = string.format("%d/%d", H.readWord(0x3bf4 + e * 2),
      H.readWord(0x3c1c + e * 2))
  end
  return table.concat(p, " ")
end
-- CLOSED-LOOP (2nd pass): the seq machine assumed full-HP parties, and
-- the first input-driven generation of the chain proved fights now carry
-- damage forward between steps (SABIN entered the courtyard at 46/231).  So
-- the fighter reads the engine's own cursor state ($890F/$8947 + actor, the
-- $7BC2 menu state) and steers by pad: boost-and-Fight as before, plus a
-- SELF-HEAL branch under 50% HP funded from the real bag (Potion when >=150
-- HP is missing, else Tonic; battle inventory $2686 stride 5, count at +3
-- -- a zero-count row is never picked).  Item targets default to self, so
-- no target steering is needed here.
local MSTATE = 0x7BC2
local ST_CMD, ST_ITEM, ST_TGT, ST_TOOLS = 0x05, 0x0A, 0x38, 0x30
local CMD_ITEM = 0x01
local CMDTBL, CMDROW = 0x202E, 0x890F
local ITEMSCR, ITEMROW = 0x8947, 0x894F
local function itemIdxOf(a)
  return H.readByte(ITEMSCR + a) + H.readByte(ITEMROW + a)
end
local BATTINV = 0x2686
local TONIC, POTION = 0xE8, 0xE9
local function pHPf(e) return H.readWord(0x3BF4 + e * 2) end
local function pMaxHPf(e) return H.readWord(0x3C1C + e * 2) end
local function battItemIdx(id)
  for i = 0, 251 do
    if H.readByte(BATTINV + i * 5) == id
       and H.readByte(BATTINV + i * 5 + 3) > 0 then return i end
  end
  return nil
end
local function cmdRowOf(actor, cmdId)
  for i = 0, 3 do
    if H.readByte(CMDTBL + actor * 12 + i * 3) == cmdId then return i end
  end
  return nil
end
local fPlan, fPlanActor, fBtn = nil, nil, nil
local fTick, fStreak = 0, 0
local function makeFightPlan(actor)
  local hp, mx = pHPf(actor), pMaxHPf(actor)
  local itemRow = cmdRowOf(actor, CMD_ITEM)
  if mx > 0 and hp > 0 and hp * 10 < mx * 6 and itemRow then
    local id = nil
    if mx - hp >= 100 and battItemIdx(POTION) then id = POTION
    elseif battItemIdx(TONIC) then id = TONIC
    elseif battItemIdx(POTION) then id = POTION end
    if id then
      H.log(string.format("camp: heal f%d e%d %s (hp %d/%d) [%s]",
        H.frame, actor, id == TONIC and "TONIC" or "POTION", hp, mx,
        partyLine()))
      return { kind = "item", item = id, row = itemRow }
    end
  end
  local bp = H.readByte(BP + actor * 2)
  local boost = bp >= 1 and math.min(bp, 3) or 0
  H.log(string.format("camp: cast f%d e%d boost=%d tier=%d [%s]",
    H.frame, actor, boost, fightTier, partyLine()))
  return { kind = "fight", boostLeft = boost }
end
local function fightButton()
  local st = H.readByte(MSTATE)
  local actor = H.readByte(ACTOR)
  if fPlan == nil or fPlanActor ~= actor then
    if st ~= ST_CMD then
      if st == ST_TOOLS or st == ST_ITEM or st == ST_TGT
         or st == 0x24 or st == 0x27 then   -- Row/Def. side windows
        return { "b" }
      end
      return nil
    end
    fPlan, fPlanActor = makeFightPlan(actor), actor
    return nil
  end
  local plan = fPlan
  if st == ST_CMD then
    if plan.kind == "fight" then
      if plan.boostLeft > 0 then
        plan.boostLeft = plan.boostLeft - 1
        return { "r" }
      end
      local cur = H.readByte(CMDROW + actor) & 3
      if cur ~= 0 then return { "up" } end
      return { "a" }
    end
    local cur = H.readByte(CMDROW + actor) & 3
    if cur == plan.row then return { "a" } end
    -- UP and DOWN only: LEFT/RIGHT on the command window open the Row and
    -- Def. side windows ($24/$27), which this fighter would then sit in
    -- (#366, gen_sabin_train's b68Button); a row never reached fails by
    -- name (12 steering pulses on one plan) instead of running to the frame cap
    plan.rowStall = (plan.rowStall or 0) + 1
    if plan.rowStall > 12 then
      error(string.format("fight: the command steer is stuck -- actor %d's cursor " ..
        "on row %d after %d steering pulses wanting row %d", actor, cur, plan.rowStall, plan.row), 0)
    end
    return { cur < plan.row and "down" or "up" }
  end
  if st == ST_ITEM and plan.kind == "item" then
    local want = battItemIdx(plan.item)
    if want == nil then return { "b" } end
    local cur = itemIdxOf(actor)
    if cur < want then return { "down" } end
    if cur > want then return { "up" } end
    return { "a" }
  end
  if st == ST_TGT then
    fPlan, fPlanActor = nil, nil
    return { "a" }          -- item: default self; Fight: default enemy
  end
  if st == ST_TOOLS or st == 0x24 or st == 0x27 then return { "b" } end  -- Row/Def. too
  return nil
end
-- The lib fight driver's battle-open and [death] lines (newFightDriver,
-- lib/ot6.lua) for a fight this file drives itself, so tools/audit_boost.py
-- sees the pips a member held when they fell and tools/audit_fenix.py the
-- fight a Fenix Down answered (#220).  Ticks count from the first frame the
-- battle table is live with monsters present; no monster action is
-- attributed.
local function newDeathWatch(tag)
  local W = {}
  function W.reset()
    W.tick, W.opened, W.hp, W.said = 0, false, {}, {}
  end
  W.reset()
  function W.frame()
    if not H.battleLoadStarted() then W.reset(); return end
    if not W.opened and H.monstersPresent() == 0 then return end
    W.tick = W.tick + 1
    local pbp = {}
    for p = 0, 3 do pbp[#pbp + 1] = tostring(H.readByte(0x3E9C + p * 2)) end
    local party_bp = table.concat(pbp, ",")
    if not W.opened then
      W.opened = true
      local hp = {}
      for e = 0, 3 do hp[#hp + 1] = tostring(H.readWord(0x3BF4 + e * 2)) end
      H.log(string.format("[%s] battle f+%d partyhp=%s party_bp=%s monsters=%d",
        tag, W.tick, table.concat(hp, ","), party_bp, H.monstersPresent()))
    end
    for e = 0, 3 do
      local hp, maxhp = H.readWord(0x3BF4 + e * 2), H.readWord(0x3C1C + e * 2)
      local last = W.hp[e]
      if last ~= nil and last ~= 0xFFFF and last > 0 and hp == 0 and maxhp > 0
         and not W.said[e] then
        W.said[e] = true
        local bp = H.readByte(0x3E9C + e * 2)
        H.log(string.format("[%s] [death] f+%d entity %d char %d from %d/%d by "
          .. "nobody (no monster action attributed) bp=%d party_bp=%s%s", tag,
          W.tick, e, H.readByte(0x3ED8 + e * 2), last, maxhp, bp, party_bp,
          bp >= 3 and string.format(" -- died holding %d BP", bp) or ""))
      elseif hp > 0 and hp ~= 0xFFFF then
        W.said[e] = nil
      end
      W.hp[e] = hp
    end
  end
  return W
end
local fightWatch = newDeathWatch("camp")
local fHeld, fHb = 0, -300
local function fightPulse(_)
  if H.readByte(MENU) == 0 then
    fPlan, fPlanActor, fStreak, fHeld = nil, nil, 0, 0
    fTick = fTick + 1
    H.setPad(fTick % 8 < 4 and { "a" } or {})
    return
  end
  fStreak = fStreak + 1
  if fStreak < 4 then H.setPad({}); return end
  fTick = fTick + 1
  -- the fighter's own heartbeat: menu state, cursor cells, plan -- the
  -- numbers a stall diagnosis needs (300-frame cadence)
  if H.frame - fHb >= 300 then
    fHb = H.frame
    local a = H.readByte(ACTOR)
    H.log(string.format("camp: fmenu f%d st=%02X actor=%d row=%d itm=%d " ..
      "plan=%s held=%d [%s]", H.frame, H.readByte(MSTATE), a,
      H.readByte(CMDROW + a) & 3, itemIdxOf(a),
      fPlan and fPlan.kind or "-", fHeld, partyLine()))
  end
  -- stall recovery: a plan that cannot finish in 40 pulses is backed out
  -- (B) and rebuilt from whatever the cursor shows -- progress over
  -- elegance, the house idiom
  local ph = fTick % 30
  if ph == 0 then
    if fPlan ~= nil then
      fHeld = fHeld + 1
      if fHeld > 40 then
        H.log(string.format("camp: plan stalled 40 pulses (st=%02X) -- " ..
          "backing out", H.frame and H.readByte(MSTATE) or 0))
        fPlan, fPlanActor, fHeld = nil, nil, 0
        fBtn = { "b" }
        H.setPad(fBtn)
        return
      end
    else
      fHeld = 0
    end
    fBtn = fightButton()
  end
  H.setPad(ph < 6 and fBtn or {})
end
-- the loss watch: the lib's wipe predicate (every sane battle-HP word 0
-- with the battle table live) held 90 straight frames (past any mid-round
-- revive), or the run canary having counted a game over.  Sets `lost` for
-- the ladder; never raises mid-fight.
-- #163: runs EVERY frame of a ride, not behind the inBattle() gate.  A
-- wipe zeroes every battle-HP word, which inBattle() reads as "no
-- battle", so the old gate (battN >= 3, then `if bt`) hid the one state
-- the watch existed for and a lost battle 46 idled to the 29000-frame
-- deadline (gen_sabin_falls, #159, had the same shape).  The lib's canary
-- now counts the same wipe as a game over at 300 frames and freezes the
-- pad; allowGameOver on the run keeps it alive for the reload, and the
-- counter is a loss here too.
local function lossWatch(tag)
  local wiped = H.partyWipedInBattle()
  wipeN = wiped and wipeN + 1 or 0
  if (H.gameOverFired or 0) > 0 and not lost then
    lost = string.format("%s: GAME OVER counted by the canary at f%d (tier %d) [%s]",
      tag, H.frame, fightTier, partyLine())
    H.log("camp: LOST -- " .. lost)
  end
  if wipeN >= 90 and not lost then
    lost = string.format("%s: party down at f%d (fight up f%s, tier %d) [%s]",
      tag, H.frame, bt and tostring(bt.f0) or "?", fightTier, partyLine())
    H.log("camp: LOST -- " .. lost)
    H.screenshot("camp_lost")
  end
end

local function rideUntil(pred, what, budget)
  local phase, battN, dlgN, quiet, hb = 0, 0, 0, 0, -900
  return H.driveUntil(pred, budget or 40000, {
    H.call(function()
      phase = (phase + 1) % 8
      -- THE MAP IS IN THE HEARTBEAT.  Run 1's log had everything except
      -- the one field that would have explained it.
      if H.frame - hb >= 900 then
        hb = H.frame
        H.log(string.format("camp f%d map=%d (%d,%d) face=%d ctl=%s dlg=%s " ..
          "batt=%s ev=%s br=%d menu=%d/%d $02E2=%d | evpc=%02X%02X%02X " ..
          "$0084=%02X $087C=%02X $00BA=%02X $00D3=%02X $0026=%02X " ..
          "$0027=%02X hp0=%04X mon=%d",
          H.frame, map(), H.fieldX(), H.fieldY(), facing(),
          tostring(H.hasControl()), tostring(H.dialogWaiting()),
          tostring(inBattle()), tostring(H.eventRunning()),
          bright(), H.readByte(NAME_MENU), H.readByte(0x0059), sw(0x02E2),
          H.readByte(0x00e7), H.readByte(0x00e6), H.readByte(0x00e5),
          H.readByte(0x0084), H.readByte(0x087c + H.readWord(0x0803)),
          H.readByte(0x00ba), H.readByte(0x00d3), H.readByte(0x0026),
          H.readByte(0x0027), H.readWord(0x3bf6), monCount()))
      end

      -- #163: the loss watch runs before the battle gate, every frame
      lossWatch(what)
      fightWatch.frame()
      if lost then H.setPad({}); return end

      battN = inBattle() and battN + 1 or 0
      dlgN  = H.dialogWaiting() and dlgN + 1 or 0

      if CH.frame(phase) then quiet = 0; return end

      if battN >= 3 then
        quiet = 0
        if battN == 3 then
          local w = H.formationWords()
          battles[#battles + 1] = string.format("map%d:%04X/%d",
            map(), w[1], monCount())
          bt = { f0 = H.frame, dead = 0 }
          H.log(string.format("camp: battle up f%d map=%d present=%d " ..
            "(%04X %04X %04X %04X %04X %04X) php=%04X %04X %04X %04X",
            H.frame, map(), monCount(), w[1], w[2], w[3], w[4], w[5], w[6],
            H.readWord(0x3bf4), H.readWord(0x3bf6), H.readWord(0x3bf8),
            H.readWord(0x3bfa)))
          for i = 0, 5 do
            if monPresent(i) then
              H.log(string.format("   slot %d species $%04X hp=%d shields=%d",
                i, monSpecies(i), monHp(i), monShields(i)))
            end
          end
        end
        -- A SCRIPT BATTLE (zero monsters present) has nothing to fight
        -- and ends on its character-AI script's own schedule.  Hands off
        -- for 300 frames, then edge-tap A to advance its text.
        if monCount() == 0 then
          H.setPad(battN > 300 and phase < 4 and { "a" } or {})
          return
        end
        -- a REAL fight: play it (boosted Fights); the loss watch above
        -- already ran this frame
        if bt and battN % 300 == 0 then
          H.log(string.format("camp: fight f%d party [%s] vs $%04X hp=%d",
            H.frame, partyLine(), monSpecies(0), monHp(0)))
        end
        fightPulse(phase)
        return
      end
      if bt then bt = nil end

      if dlgN >= 3 then quiet = 0; H.setPad(phase < 4 and { "a" } or {}); return end

      -- THE NAME MENU, detected on the MENU MODULE'S OWN STATE.  $0200 == 1
      -- is event command $98's marker (field/event.asm:3607) but goes stale
      -- the moment the menu closes, and $0059 ~= 0 is true of a good deal
      -- more than menus -- it read 82 mid-cutscene on map 120 in run 2 of
      -- this file.  The precise term is zMenuState/zNextMenuState == $5F
      -- (menu_ram.inc:112-113 at direct-page $26/$27; $5F is what
      -- MenuState_5d parks in, name_change.asm:60-61).  Either byte serves:
      -- during the menu's fade-in the state is still FADE_IN and only
      -- zNextMenuState reads $5F.
      if H.readByte(NAME_MENU) == 1 and H.readByte(0x0059) ~= 0
         and (H.readByte(0x0026) == 0x5F or H.readByte(0x0027) == 0x5F) then
        quiet = quiet + 1
        if quiet >= 30 then
          if quiet == 30 then
            nameMenus = nameMenus + 1
            H.log(string.format("camp: NAME MENU #%d at f%d (map %d) -- START",
              nameMenus, H.frame, map()))
          end
          H.setPad(phase < 4 and { "start" } or {})
          return
        end
        H.setPad({})
        return
      end
      quiet = 0

      H.setPad({})
    end),
  }, what)
end

local function landedField(m, n)
  local cnt, hb = 0, -600
  return function()
    local ok = map() == m and H.hasControl() and H.tileAligned()
           and bright() >= 15 and not inBattle()
    cnt = ok and cnt + 1 or 0
    if not ok and H.frame - hb >= 600 then
      hb = H.frame
      H.log(string.format("landed(%d): map=%d ctl=%s algn=%s br=%d batt=%s",
        m, map(), tostring(H.hasControl()), tostring(H.tileAligned()),
        bright(), tostring(inBattle())))
    end
    return cnt >= n
  end
end

-- ------------------------------------------------------ the retry sweep --
-- One commander attempt: (attempt 2+) reload the checkpoint with a small
-- stagger, reset the fighter to the escalated tier, poke the commander, and
-- ride the fight + interlude tail back to the camp.  `lost` short-circuits
-- the ride so the next attempt starts promptly instead of timing out at the
-- parked event PC.
local cmdBlob, cmdWon = nil, false
local function cmdAttempt(n)
  local ldReq
  return H.cond(function() return not cmdWon end, {
    H.cond(function() return n > 1 end, {
      H.logStep(function()
        return string.format("camp: ATTEMPT %d -- reloading the commander " ..
          "checkpoint after a loss (%s)", n, tostring(lost))
      end),
      H.call(function() ldReq = H.requestLoadState(cmdBlob) end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(ldReq, "attempt " .. n .. ": reload")
        -- the restored snapshot restarts the experiment: the canary's
        -- count (and its pad freeze, which the reload thaws) belong to
        -- the lost attempt
        H.gameOverFired = 0
      end),
      H.waitFrames(60 + (n - 1) * 17),  -- the stagger shifts every later roll
    }, {}),
    H.call(function()
      lost, fightTier, wipeN = nil, n, 0
      H.gameOverFired = 0
    end),
    talkToObj(16, "the Imperial commander (_cb9eb5, battle 46)", 20000),
    (function()
      local landedPred = function()
        return map() == 117 and sw(0x02E2) == 1 and H.hasControl()
           and H.tileAligned() and bright() >= 15
      end
      local frames = 0
      return rideUntil(function()
        frames = frames + 1
        if frames > 29000 and lost == nil then
          lost = string.format("attempt %d deadline (29000 frames) with no " ..
            "win and no wipe seen -- a genuine stall, see #159/#163 [%s]",
            n, partyLine())
          H.log("camp: LOST -- " .. lost)
        end
        return lost ~= nil or landedPred()
      end, "back in the camp as SABIN (attempt " .. n .. ")", 30000)
    end)(),
    H.release(),
    H.waitFrames(30),
    H.call(function()
      if lost == nil then
        cmdWon = true
        H.log(string.format("camp: attempt %d WON battle 46", n))
      end
    end),
  }, {})
end

-- allowGameOver: the two retry sweeps below (battle 46, battle 42)
-- deliberately survive a lost fight (#163); rideUntil's loss watch reads
-- H.gameOverFired as a loss and the next attempt reloads.
local RNG = H.sym("RNGTbl") & 0x3FFFFF
-- the group draw the next event (or random) battle will take: UpdateBattleGrpRng's next value
local function nextDraw()
  local c, d = H.readByte(0x1fa2), H.readByte(0x1fa3)
  local i = (c + 1) & 0xff
  if i == 0 then d = (d + 0x17) & 0xff end
  return (H.readRomByte(RNG + i) + d) & 0xff, i
end
local function drawLine()
  local v, i = nextDraw()
  return string.format("$1FA2=%02X $1FA3=%02X: the next group draw is $%02X (index %02X, %s)", H.readByte(0x1fa2),
    H.readByte(0x1fa3), v, i, v >= 0xC0 and "slot 2" or "slot 1")
end
-- every battle's formation as it loads ($11E0, set by the event or the random pick)
local forms, inB, bAt = {}, false, nil
emu.addEventCallback(function()
  local b = H.battleLoadStarted()
  if b and inB and bAt and forms[#forms] == 62 then
    for _, d in ipairs({ 240, 330, 420, 700 }) do
      if H.frame == bAt + d then H.screenshot("wob_camp_dobermans_fight_f" .. d) end
    end
  end
  if b and not inB then
    bAt = H.frame
    forms[#forms + 1] = H.readWord(0x11E0) & 0x1FF
    H.log(string.format("[form] f%d battle %d: formation %d (map %d)", H.frame, #forms, forms[#forms], map()))
  end
  inB = b
end, emu.eventType.endFrame)
local function objShown(o) return (H.readByte(0x0867 + 0x29 * o) & 0x80) ~= 0 end
-- the camp's patrolling soldiers (NPCProp::_117: $0400, $0401, $0402, $0406, each _cb0d9b -> battle 16)
local SOLDIERS = { 16, 17, 18, 22 }
local function nearestSoldier()
  local best, bd = nil, 1e9
  for _, o in ipairs(SOLDIERS) do
    if objShown(o) then
      local dd = math.abs(objX(o) - H.fieldX()) + math.abs(objY(o) - H.fieldY())
      if dd < bd then best, bd = o, dd end
    end
  end
  return best
end
local soldierFights, soldierObj = 0, nil
local function soldierFight(n)
  return H.cond(function() return nextDraw() >= 0xC0 end, {
    H.call(function()
      soldierObj = nearestSoldier()
      H.assertEq(soldierObj ~= nil, true, "a camp soldier (_cb0d9b) is on map 117 to fight: " .. drawLine())
      H.log(string.format("camp: soldier fight %d: obj %d at (%d,%d); %s", n, soldierObj, objX(soldierObj),
        objY(soldierObj), drawLine()))
      lost, fightTier, wipeN = nil, 2, 0
    end),
    talkToObj(function() return soldierObj end, "a camp soldier (_cb0d9b, battle 16)", 20000),
    rideUntil(function()
      return lost ~= nil or (map() == 117 and H.hasControl() and H.tileAligned() and bright() >= 15
        and not inBattle())
    end, "the soldier's fight settled (" .. n .. ")", 20000),
    H.release(),
    H.waitFrames(30),
    H.call(function()
      H.assertEq(lost, nil, "the camp soldier's fight was won")
      soldierFights = soldierFights + 1
    end),
  }, {})
end

H.run({ maxFrames = 150000, allowGameOver = true }, {
  H.loadState(DOOR),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 120, "booted on map 120, CYAN's defence of Doma (gen_sabin_camp's cyan_defence)")
    H.assertEq(inParty(2), true, "CYAN is the party")
    H.assertEq(sw(0x04EE), 1, "$04EE set -- the sealed-chest gag is still on the camp's chest")
    H.log("[dobermans] boot: " .. drawLine())
  end),
  -- 1. THE COMMANDER, as gen_sabin_camp plays him
  (function()
    local ckReq
    return seq({
      H.call(function() ckReq = H.requestSaveState() end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(ckReq, "commander checkpoint")
        cmdBlob = ckReq.blob
      end),
    })
  end)(),
  cmdAttempt(1),
  cmdAttempt(2),
  cmdAttempt(3),
  H.call(function()
    if not cmdWon then
      error(string.format("camp: CYAN lost battle 46 on all 3 attempts -- last loss: %s", tostring(lost)), 0)
    end
  end),
  H.navTo(36, 5, { maxFrames = 4000, playBattles = "tactical" }),
  rideUntil(landedField(117, 10), "camp control settled off the trigger", 6000),
  H.waitFrames(30),
  H.call(function()
    H.log("[dobermans] back in the camp as SABIN: " .. drawLine())
    H.screenshot("wob_camp_dobermans_camp")
  end),
  -- 2. THE DRAW: soldiers until the kick's draw is slot 1
  soldierFight(1), soldierFight(2), soldierFight(3), soldierFight(4),
  H.call(function()
    H.assertEq(nextDraw() < 0xC0, true, "four soldier fights moved the draw under $C0: " .. drawLine())
    H.log(string.format("[dobermans] %d soldier fight(s); the kick takes %s", soldierFights, drawLine()))
  end),
  -- 3. THE KICK
  H.call(function()
    lost, fightTier, wipeN = nil, 2, 0
    H.gameOverFired = 0
  end),
  talkToObj(29, "the sealed-chest gag (_cb0dbe, Kick it -> battle 42)", 20000),
  rideUntil(function()
    return lost ~= nil
       or (sw(0x04EE) == 0 and map() == 117 and H.hasControl()
           and H.tileAligned() and bright() >= 15 and not inBattle())
  end, "the kicked chest settled", 20000),
  H.release(),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(lost, nil, "the sentry's dogs were beaten (battle 42)")
    H.assertEq(sw(0x04EE), 0, "$04EE clear -- the gag NPC is off the chest")
    H.assertEq(forms[#forms], 62, "the kick's battle 42 dealt formation 62, Doberman x3 (formations met: "
      .. table.concat(forms, " ") .. ")")
    H.log("[camp] battles seen: " .. table.concat(battles, " "))
    for c = 0, 15 do
      if inParty(c) then
        local base = 0x1600 + 37 * c
        H.log(string.format("char %2d level=%d hp=%d/%d", c, H.readByte(base + 8), H.readWord(base + 9),
          H.readWord(base + 11)))
      end
    end
    H.screenshot("wob_camp_dobermans_after")
  end),
  H.saveState("wob_camp_dobermans.mss"),
  H.logStep(function()
    return string.format("wob_camp_dobermans generated: map %d (%d,%d) f%d, %d soldier fight(s), formations %s",
      map(), H.fieldX(), H.fieldY(), H.frame, soldierFights, table.concat(forms, " "))
  end),
})
