-- @suite slow savestate=figaro_cleared
-- battle_thief.lua -- Locke's kit: the thief submenu behind the Steal row,
-- and the two merchant verbs in it.

-- Locke's four command rows are FIGHT, STEAL, MAGIC, ITEM; Steal opens the
-- Tools-window shell with Steal, Filch and Bestow in it, and the row rides
-- the queued action's attack byte ($2bb0 -> $3a7b -> $b6).
-- $2bb0 + slot*8 is NOT where a write callback sees that byte land: phase 5
-- measured a confirmed, paid-for Bestow with the watch silent.  Nothing
-- below drives on it.
-- Phase 5's capped Bestow follows #556's live verdict: with another standing
-- member under the cap it is taken and paid for as a no-op; with every other
-- member at the cap the confirm refuses it and nothing is paid.

local H = dofile("tools/tests/lib/ot6.lua")
local P = H.newPacer({ tag = "desert" })   -- one pool's row (#306)
local STATE = "build/states/figaro_cleared.mss.lua"

local MENU, ACTOR, MSTATE, CMDROW = 0x7BCA, 0x62CA, 0x7BC2, 0x890F
local ST_CMD, ST_THIEF, ST_ITEM, ST_TGT, ST_TRANS = 0x05, 0x30, 0x0A, 0x38, 0x01
local CMD_STEAL, CMD_ITEM = 0x05, 0x01
local KITMODE = 0x6168                  -- w7e6168: 0 tools, 1 blitz, 2 bushido, 3 thief
local ILIST = 0x4005                    -- wItemList: Index +0, Qty +1, Flags +2
local BP = 0x3E9C                       -- OT6_BP_CLASS (character rows)
local SHIELD = 0x3E38                   -- OT6_SHIELD_CUR
local PEND = 0x3E9D
local TCURSOR = 0x7B7D                  -- target cursor's CHARACTER mask
local KCOL, KROW = 0x8963, 0x8967       -- the kit list's own cursor (read!)
local WHITE, GREY = 0x21, 0x25
local NONE = 0xFF
local TONIC, POTION = 0xE8, 0xE9
local function ENT_C(s) return s * 2 end
local function ENT_M(s) return 8 + s * 2 end

local ID_STEAL, ID_FILCH, ID_BESTOW = 0x56, 0x57, 0x58
local COST_STEAL, COST_FILCH, COST_BESTOW = 4, 6, 5
-- the whole plan's MP, every priced row it drives: the Bestow that spends the
-- bank to 0 (phase 2), the Filch and the Bestow (3, 4), and the capped Filch
-- and Bestow (5).  Phase 2 spent the bank with a boosted Steal until #350,
-- which cost 12 (37 -> 25, 31 -> 19 measured) and made the plan 34: LOCKE's
-- pool at L7, not at the L6 (31 MP) the #350 line's figaro_cleared holds.
local PLAN_MP = COST_BESTOW + COST_FILCH + COST_BESTOW + COST_FILCH + COST_BESTOW

local function glyphs(s)
  local t = {}
  for i = 1, #s do
    local c = s:sub(i, i)
    t[i] = (c >= "A" and c <= "Z") and (0x80 + c:byte() - ("A"):byte())
                                    or  (0x9a + c:byte() - ("a"):byte())
  end
  return t
end
local NM = {
  Steal  = glyphs("Steal"),
  Filch  = glyphs("Filch"),
  Bestow = glyphs("Bestow"),
}
local function findName(seq)
  local vr = emu.memType.snesVideoRam
  for w = 0x6000, 0x7FF0 do
    local hit = true
    for i = 1, #seq do
      if (emu.readWord((w + i - 1) * 2, vr) & 0xFF) ~= seq[i] then hit = false break end
    end
    if hit then return w end
  end
  return nil
end
local function attrOf(seq)
  local w = findName(seq)
  if not w then return nil end
  return emu.read(w * 2 + 1, emu.memType.snesVideoRam)
end

local locke, ally
local function bp(slot) return H.readByte(BP + ENT_C(slot)) end
local function mp() return H.readWord(0x3C08 + locke*2) end
local function hp(slot) return H.readWord(0x3BF4 + slot*2) end
local function maxHp(slot) return H.readWord(0x3C1C + slot*2) end

local HP_FLOOR = 0.5
local function keepAlive()
  for _, slot in ipairs({ locke, ally }) do
    if slot then
      local h, m = hp(slot), maxHp(slot)
      if m > 0 and h > 0 and h < m * HP_FLOOR then H.writeWord(0x3BF4 + slot*2, m) end
    end
  end
end
local function cmdRowOf(slot, cmd)
  for r = 0, 3 do
    if H.readByte(0x202E + slot*12 + r*3) == cmd then return r end
  end
  return nil
end
local function bagIdxOf(ids)
  for i = 0, 251 do
    local id = H.readByte(0x2686 + i*5)
    for _, w in ipairs(ids) do
      if id == w and H.readByte(0x2686 + i*5 + 3) > 0 then return i end
    end
  end
  return nil
end
local function shieldSum()
  local n = 0
  for s = 0, 5 do n = n + H.readByte(SHIELD + ENT_M(s)) end
  return n
end
local function monsterHpSum()
  local n = 0
  for s = 0, 5 do n = n + H.readWord(0x3BFC + s * 2) end
  return n
end
local function row(i)
  local o = ILIST + i * 3
  return H.readByte(o), H.readByte(o + 1), H.readByte(o + 2)
end
-- Since v0.19 an unaffordable kit row is refused AT THE CONFIRM: it buzzes
-- and the list stays open (Ot6KitConfirmMP, mp-economy.md ruling 2).  A
-- driver that keeps pressing A at such a row therefore never commits and
-- never times out on its own -- the run's only symptom is the step's
-- watchdog, which says nothing about why.  So every step below that drives
-- a priced row states the pool it needs first, and fails with the number.
local function affords(cost, what)
  H.assertEq(mp() >= cost, true, string.format(
    "%s: the pool affords the row (%d MP, needs %d) -- an unaffordable row "
    .. "is refused at the confirm and the drive below would only time out",
    what, mp(), cost))
end

-- ------------------------------------------------------ the menu drive --
-- One driver, selected by mode:
--   "defer"      -- this slot X-defers (never acts)
--   "item"       -- one item turn (Tonic/Potion, default target)
--   "kit:<row>"  -- open the thief submenu, pick row, confirm target
--   "boostkit:<row>" -- R once first (pending 1), then kit row
--   "park"       -- open the thief submenu and stop there (for the reads)
local mf = 0
local modeOf = {}                        -- slot -> mode
local target = nil                       -- character-target slot for Bestow
local tc = H.targetCursor({ mask = TCURSOR,
                            dirs = { "down", "up", "left", "right" } })
-- a window opening or closing: 1, and $41 and $40 as the party's side of target select opens and closes
local function passing(st) return st == ST_TRANS or st == 0x41 or st == 0x40 end
local function decide()
  keepAlive()
  if H.readByte(MENU) == 0 then
    return (H.frame % 8 < 4) and { a = true } or {}
  end
  tc.observe()
  mf = mf + 1
  local act = H.readByte(ACTOR) & 3
  local st = H.readByte(MSTATE)
  if passing(st) then return {} end
  local mode = modeOf[act] or "defer"
  local slow = (st == ST_ITEM)
  if slow then
    if (mf - 1) % 30 >= 6 then return {} end
  else
    if (mf - 1) % 8 >= 4 then return {} end
  end
  local btn
  if mode == "defer" then
    btn = (st == ST_CMD) and "x" or "b"
  elseif mode == "item" then
    if st == ST_CMD then
      local want = cmdRowOf(act, CMD_ITEM)
      local cur = H.readByte(CMDROW + act) & 3
      if cur == want then btn = "a"
      else btn = (cur < want) and "down" or "up" end
    elseif st == ST_ITEM then
      local want = bagIdxOf({ TONIC, POTION })
      if want == nil then error("bank ran out of items", 0) end
      local cur = H.readByte(0x8947 + act) + H.readByte(0x894F + act)
      if cur < want then btn = "down"
      elseif cur > want then btn = "up"
      else btn = "a" end
    elseif st == ST_TGT then btn = "a"
    else btn = "b" end
  else
    local kitRow = tonumber(mode:match(":(%d)"))
    local boost = mode:sub(1, 5) == "boost"
    local park = mode == "park"
    if st == ST_CMD then
      if boost and H.readByte(PEND + ENT_C(act)) < 1 then btn = "r"
      else
        local want = cmdRowOf(act, CMD_STEAL)
        local cur = H.readByte(CMDROW + act) & 3
        if cur == want then btn = "a"
        else btn = (cur < want) and "down" or "up" end
      end
    elseif st == ST_THIEF then
      if park then btn = nil                  -- sit still for the reads
      else
        local cur = H.readByte(KCOL + act) + H.readByte(KROW + act) * 2
        -- the kit list is one left column: cursor row is KROW, col 0
        local curRow = H.readByte(KROW + act)
        if H.readByte(KCOL + act) ~= 0 then btn = "left"
        elseif curRow < kitRow then btn = "down"
        elseif curRow > kitRow then btn = "up"
        else btn = "a" end
      end
    elseif st == ST_TGT then
      btn = tc.steer(target, mf)
    else btn = "b" end
  end
  return btn and { [btn] = true } or {}
end

-- run the driver until pred; modes are set by the caller
local function driveTo(pred, maxF, tag)
  return H.driveUntil(pred, maxF, {
    H.call(function() H.setPad(decide()) end),
  }, tag)
end
-- wait for LOCKE's window in "park" mode at the submenu
local function parkAtSubmenu(_, tag)
  return H.repeatN(1, {
    H.call(function() modeOf[locke] = "park" end),
    driveTo(function()
      return (H.readByte(ACTOR) & 3) == locke and H.readByte(MSTATE) == ST_THIEF
    end, 20000, tag),
    H.call(function() H.setPad({}) end),
    H.waitFrames(20),
  })
end

H.kitListWatch()     -- #573: the one-column kit window's layout, every frame it rests open
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
-- LOCKE's last action end (Ot6ActionEnd back at its caller: the boost charged or the point gained), and the step that
-- waits for the one after what a drive has just seen land, however long the action's script still plays
local lockeEnded = 0
H.afterActionEnd(function(x) if locke ~= nil and x == locke * 2 then lockeEnded = H.frame end end)
local function pastHisActionEnd(what)
  local from
  return H.seqStep({
    H.call(function() from = H.frame end),
    H.waitUntil(function() return lockeEnded >= from end, 900, what .. ": LOCKE's action is over"),
    H.waitFrames(60),             -- (and anything that should not come, a second chip or point, has the time)
  })
end

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 120000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.hold({ "b" }),
  H.driveUntil(function() return H.readByte(0x11fa) & 3 == 0 end, 900, {
    H.waitFrames(1) }, "chocobo dismount"),
  H.release(),
  H.waitFrames(120),
  -- pace one pool's stretch of the dismount row, not the clock (#306)
  H.waitUntil(function() return H.worldSettled() end, 1500, "the world map settled", 5),
  H.call(function() P.plan() end),
  H.driveUntil(function() return H.battleLoadStarted() end, 25000, {
    H.call(function() H.setPad(P.pad()) end),
  }, "desert encounter"),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 900, "battle active", 30),
  H.waitFrames(90),
  H.call(function()
    P.assertGroup("the desert encounter")
    for slot = 0, 3 do
      local id = H.readByte(0x3ED8 + slot*2)
      if id == 0x01 then locke = slot end
      if id == 0x00 then ally = slot end          -- TERRA, the ledger's ally
    end
    H.assertEq(locke ~= nil, true, "LOCKE is really in this party")
    H.assertEq(ally ~= nil, true, "TERRA (the ally) is really in this party")
    H.assertEq(bp(locke), 1, "Locke opens with Ot6InitBP's 1")
    H.assertEq(bp(ally), 1, "so does the ally (her ledger starts here)")
    H.vars.sh0 = shieldSum()
    H.assertEq(H.vars.sh0 >= 2, true,
      "the species seeded real shields (Ot6SeedShields) -- enough to filch")
    H.log(string.format("locke slot %d (mp %d), ally slot %d, shield sum %d",
      locke, mp(), ally, H.vars.sh0))
    H.assertEq(mp() >= PLAN_MP, true, string.format("precondition: LOCKE's pool covers the plan's priced rows "
      .. "(%d MP at L%d, the plan spends %d; Steal, Filch and Bestow have no refund in battle and the bag has no "
      .. "Ether this early)", mp(), H.readByte(0x1600 + 37 * 1 + 8), PLAN_MP))
  end),

  -- 1/2/3: the submenu opens on the real kit; rows, prices, names ----------
  parkAtSubmenu(locke, "his real thief submenu opens"),
  H.call(function() H.screenshot("thief_submenu") end),
  H.call(function()
    H.assertEq(H.readByte(KITMODE), 0x03,
      "thief mode raised (w7e6168 == 3) -- Steal opened a list, not the target cursor")
    local i0, q0, f0 = row(0)
    local i1, q1, f1 = row(1)
    local i2, q2, f2 = row(2)
    H.log(string.format("rows: [$%02x %d MP $%02x] [$%02x %d MP $%02x] [$%02x %d MP $%02x]",
      i0, q0, f0, i1, q1, f1, i2, q2, f2))
    H.assertEq(i0, ID_STEAL,  "row 0 is the Steal id ($56, an AttackName pad slot)")
    H.assertEq(i1, ID_FILCH,  "row 1 is the Filch id ($57)")
    H.assertEq(i2, ID_BESTOW, "row 2 is the Bestow id ($58)")
    H.assertEq(q0, COST_STEAL,
      "Steal draws 4 MP -- Ot6StealCost's number, VISIBLE (#52)")
    H.assertEq(q1, COST_FILCH,  "Filch draws 6 MP (Ot6ThiefCostTbl)")
    H.assertEq(q2, COST_BESTOW, "Bestow draws 5 MP (Ot6ThiefCostTbl)")
    H.assertEq(f0, 0x43, "Steal targets an enemy (MANUAL|ONE_SIDE|ENEMY)")
    H.assertEq(f1, 0x43, "Filch targets an enemy")
    H.assertEq(f2, 0x03, "Bestow targets the PARTY side (MANUAL|ONE_SIDE)")
    H.assertEq(H.readByte(ILIST + 9), 0xFF, "row 3 is empty ($ff): one entry per row since #573")
    H.assertEq(findName(NM.Steal) ~= nil, true, "the Steal row draws its name")
    H.assertEq(findName(NM.Filch) ~= nil, true, "the Filch row draws its name")
    H.assertEq(findName(NM.Bestow) ~= nil, true, "the Bestow row draws its name")
    -- 4a, the free half: at his real 1-bp bank Bestow is white
    H.assertEq(attrOf(NM.Bestow), WHITE,
      "at 1 real bp Bestow is white -- the grey is not unconditional")
    H.log("PASSED phase 1: the submenu, its three priced rows, their names")
  end),

  -- 4: Bestow greys at 0 BP; the bank is spent there rather than written ---
  -- A Bestow at 1 BP hands the pip to the ally and skips Locke's regen:
  -- 1-1=0, at 5 MP (a boosted Steal did it for 12, more than the L6 pool
  -- leaves for the rest of the plan).  The ally banks the pip: her ledger
  -- below starts at 2.
  H.call(function()
    affords(COST_BESTOW, "phase 2, the bestow that spends the bank")
    target = ally
    modeOf[locke] = "kit:2"
  end),
  driveTo(function() return bp(locke) == 0 end, 20000,
    "a Bestow at 1 BP spends the bank to 0 (regen skipped)"),
  H.call(function() modeOf[locke] = "defer"; target = nil end),
  parkAtSubmenu(locke, "his next window's submenu, at a 0 bank"),
  H.call(function() H.screenshot("thief_bestow_grey") end),
  H.call(function()
    local aS, aF, aB = attrOf(NM.Steal), attrOf(NM.Filch), attrOf(NM.Bestow)
    H.log(string.format("0 BP -> attr Steal=%s Filch=%s Bestow=%s",
      tostring(aS), tostring(aF), tostring(aB)))
    H.assertEq(aB, GREY,  "at 0 BP Bestow is grey -- there is no pip to hand over")
    H.assertEq(aS, WHITE, "Steal has no BP precondition: still white")
    H.assertEq(aF, WHITE, "Filch has no BP precondition: still white")
    H.assertEq(aB - aS, 0x04, "grey - white == $04, magic's own disabled-bit delta")
  end),
  H.call(function() modeOf[locke] = "item" end),         -- +1: bank 1
  driveTo(function() return bp(locke) == 1 end, 20000,
    "one real item turn banks the pip back"),
  parkAtSubmenu(locke, "and the submenu again, at 1"),
  H.call(function()
    H.assertEq(attrOf(NM.Bestow), WHITE,
      "at 1 BP Bestow is white -- the grey tracks the bank, it is not unconditional")
    H.log("PASSED phase 2: Bestow's grey is its own BP reason and tracks the bank")
  end),

  -- 5: Filch takes one shield off the target and puts one pip into Locke ----
  -- the chip check sums the enemy side, catching a double chip
  H.call(function()
    H.vars.shA = shieldSum()
    H.vars.hpA = monsterHpSum()
    H.vars.bA = bp(locke)
    H.assertEq(H.vars.bA, 1, "the ledger: bank reads 1 before the filch")
    affords(COST_FILCH, "phase 3, the filch")
    modeOf[locke] = "kit:1"
  end),
  driveTo(function() return shieldSum() == H.vars.shA - 1 end, 20000,
    "the filch lands: exactly one shield comes off the enemy side"),
  H.call(function() modeOf[locke] = "defer" end),
  pastHisActionEnd("the filch"),
  H.call(function()
    local sh, b = shieldSum(), bp(locke)
    H.log(string.format("after filch: shield sum %d (was %d), locke bp %d (was %d)",
      sh, H.vars.shA, b, H.vars.bA))
    H.assertEq(sh, H.vars.shA - 1, "exactly ONE shield came off -- Filch is a single chip")
    H.assertEq(b, H.vars.bA + 2,
      "Locke banked 2: the filched pip + Ot6ActionEnd's unboosted regen -- the "
      .. "only way in the game to gain two in a turn")
    H.assertEq(monsterHpSum(), H.vars.hpA,
      "Filch deals no damage: enemy HP is untouched")
    H.log("PASSED phase 3: Filch moves a shield into a boost point")
  end),

  -- 6: Bestow moves a pip from Locke to the never-acted ally ---------------
  H.call(function()
    H.assertEq(bp(locke), 3, "the ledger: Locke holds 3 (1+2)")
    H.assertEq(bp(ally), 2,
      "the ledger: the deferred ally holds her opening 1 and phase 2's pip")
    affords(COST_BESTOW, "phase 4, the bestow")
    target = ally
    modeOf[locke] = "kit:2"
  end),
  driveTo(function() return bp(ally) >= 3 end, 20000,
    "the bestow lands: the ally's bank goes up"),
  H.call(function() modeOf[locke] = "defer"; target = nil end),
  pastHisActionEnd("the bestow"),
  H.call(function()
    local a, t = bp(locke), bp(ally)
    H.log(string.format("after bestow: locke bp %d (was 3), ally bp %d (was 2)", a, t))
    H.assertEq(t, 3, "the ally banked exactly one pip")
    H.assertEq(a, 2,
      "Locke is down to 2: Ot6ActionEnd charged the pending 1 AND skipped his "
      .. "regen, so the transfer is not free")
    H.log("PASSED phase 4: Bestow moves a boost point from Locke to an ally")
  end),

  -- Both banks to the cap on ITEM turns, which is what this step always
  -- said it did.  Locke used to walk his on kit:0 -- a 4 MP Steal per turn
  -- -- and the loop does not end until the ALLY's gauge has also filled
  -- three more times, so how many Steals Locke paid for was decided by how
  -- the two gauges interleaved: luck, standing in for the precondition the
  -- capped Filch and Bestow below actually need, which is a pool that can
  -- pay for them.  Measured: 5 Steals, 37 MP down to 2, and the 6 MP Filch
  -- was then correctly refused at the confirm (v0.19, Ot6KitConfirmMP) --
  -- the window held open and the driver pressed A at the greyed row until
  -- the watchdog fired (4844 buzzed confirms; build/attempts/repro).  On
  -- item turns the whole test's spend is fixed at PLAN_MP (27), whatever
  -- the gauges do.
  H.call(function() modeOf[locke] = "item"; modeOf[ally] = "item" end),
  -- (5 or more: a bank past the cap is the next check's to find, not this drive's to walk on from)
  driveTo(function() return bp(locke) >= 5 and bp(ally) >= 5 end, 60000,
    "interleaved item turns walk both banks to the cap"),
  H.call(function() modeOf[ally] = "defer" end),
  (function()
    local turns0
    return H.repeatN(1, {
      H.call(function() H.vars.mpCap = mp() end),
      H.call(function()
        modeOf[locke] = "item"
        local i = bagIdxOf({TONIC, POTION})
        turns0 = i and H.readByte(0x2686 + i*5 + 3) or -1
      end),
      driveTo(function()
        local i = bagIdxOf({TONIC, POTION})
        return i ~= nil and H.readByte(0x2686 + i*5 + 3) ~= turns0
      end, 20000, "an item turn at the cap"),
      pastHisActionEnd("the item turn at the cap"),
      H.call(function()
        H.assertEq(bp(locke), 5,
          "the cap: a regen at 5 banks nothing (Ot6ActionEnd's clamp)")
      end),
    })
  end)(),
  H.call(function()
    H.vars.shB = shieldSum()
    H.log(string.format("at the cap: locke mp %d (was %d before the item "
      .. "turn), bank %d", mp(), H.vars.mpCap, bp(locke)))
    affords(COST_FILCH, "phase 5, the capped filch")
    modeOf[locke] = "kit:1"
  end),
  driveTo(function() return shieldSum() == H.vars.shB - 1 end, 20000,
    "a filch at the cap still chips"),
  H.call(function() modeOf[locke] = "defer" end),
  pastHisActionEnd("the filch at the cap"),
  H.call(function()
    H.assertEq(bp(locke), 5,
      "a Filch at 5 BP still takes the shield and banks NOTHING (the cap)")
    H.assertEq(bp(ally), 5, "ally at the cap (banked by her own real turns)")
    affords(COST_BESTOW, "phase 5, the capped bestow")
    target = ally
    modeOf[locke] = "kit:2"
    H.vars.bC = bp(locke)
    -- #556 (Ot6BestowAnyAlly): Bestow is taken only while some other standing member's bank has room; with every
    -- one of them at the cap the confirm refuses it.  Whether a third member is under the cap here is the draw's
    -- (the line's play moved under #567 and EDGAR reached it: build/attempts/wt/v051-dragoon-spear/qual2/
    -- suite_battle_thief.log, 4894 refused confirms on "pool 9/31, bank 5"), so the verdict is read live.
    -- And it can change while Locke's window is awaited (#580's build: room at this step, the third member's own
    -- turn took her to the cap before his confirm, and 4882 refused confirms ran the drive out;
    -- build/attempts/wt/v057-playtest/logs/battle_thief_red.log), so the drive below reads it again at the confirm.
    local function room()
      local stand = H.readWord(0x3A74)
      for s = 0, 3 do
        if s ~= locke and (H.readWord(0x3018 + s * 2) & stand) ~= 0 and bp(s) < 5 then return true end
      end
      return false
    end
    H.vars.roomNow = room
    H.vars.ref0 = H.refusals.n
    H.log(string.format("capped bestow: another standing member has room: %s", tostring(room())))
  end),
  -- The no-op bestow: none of the numbers this phase asserts on is supposed
  -- to move, so the drive needs a signal of its own.  It used to wait on a
  -- write to $2bb0 + slot*8, the queued action's attack byte -- and that
  -- write never arrives here.  Measured twice: the drive burned its whole
  -- 20000-frame budget while the pool went 8 -> 3, so the row was confirmed
  -- and paid for with the watch silent (build/attempts/fix1), and again with
  -- the watch widened to $2bb0..$2bb5 so it also covered set_target_data's
  -- second arm at $2bb3,y (btlgfx_main.asm:17285) -- still `queue=false`
  -- beside a pool that had paid.  Whatever this test believed about where
  -- the id lands, the drive was waiting on a signal that does not come.
  --
  -- So drive on the ROM's own receipt for the row instead: the pool moving
  -- by exactly Bestow's price.  Ot6ActionEnd charges it, so the debit also
  -- means the action resolved, which is what the settle below waits for
  -- anyway, and it is asserted afterwards rather than assumed.  The queue
  -- watch stays as an observation and the log reports it.
  (function()
    local sawQ, mp0 = false, nil
    return H.repeatN(1, {
      H.call(function()
        mp0 = mp()
        local q = 0x7E2BB0 + locke*8
        emu.addMemoryCallback(function()
          sawQ = true
        end, emu.callbackType.write, q, q + 5)
      end),
      driveTo(function()
        if sawQ or mp() <= mp0 - COST_BESTOW then H.vars.bestowRoom = true; return true end
        if H.refusals.n > H.vars.ref0 then
          H.vars.bestowRoom = false
          H.assertEq(H.vars.roomNow(), false, "Bestow is refused only with every other member at the cap (#556)")
          return true
        end
        return false
      end, 20000, "the capped bestow is queued and paid for (or, with nobody under the cap, refused)"),
      H.call(function()
        H.log(string.format("capped bestow signal: queue=%s pool %d -> %d",
          tostring(sawQ), mp0, mp()))
        modeOf[locke] = "defer"; target = nil
      end),
      H.waitFrames(400),
      H.call(function()
        if H.vars.bestowRoom then
          H.assertEq(mp() <= mp0 - COST_BESTOW, true,
            "the capped bestow really was confirmed: the pool paid its 5 MP")
        else
          H.assertEq(mp(), mp0, "with every other member at the cap the confirm refused Bestow (#556): no MP paid")
        end
      end),
    })
  end)(),
  H.call(function()
    H.log(string.format("capped bestow: locke bp %d (was %d), ally bp %d",
      bp(locke), H.vars.bC, bp(ally)))
    H.assertEq(bp(ally), 5, "a Bestow to a capped ally leaves her at the cap")
    H.assertEq(bp(locke), H.vars.bC,
      "...and is a no-op that costs Locke nothing")
    H.log("PASSED phase 5: the caps and the no-regen rule are Runic's, unchanged")
    H.screenshot("thief_done")
  end),
})
