-- @suite savestate=tunnelarmr_entry
-- battle_runesign: the sign of Celes's rune appears as the absorb lands, not
-- as the battle decides it (v0.56).
--
-- v0.55 play: "when celes absorbs something like poison, her spellblade
-- icon shows up too early, before the spell even announces".  A Runic
-- absorb arms her blade (Ot6RuneArm) as the enemy's spell is computed, and
-- the party window drew the element's sign beside her name from that frame,
-- before the spell's name box and its animation.  The sign is now drawn
-- from what the player has seen (OT6_RUNESEEN, ot6_rune.asm Ot6RuneSeen):
-- it takes the blade's state on the action's first numeral (the absorbed
-- MP), as a blade row's swing is drawn (#582), or as the action ends.  The
-- rune itself is untouched.
--
-- Played, no writes: from tunnelarmr_entry LOCKE and CELES step onto the
-- trigger into TunnelArmr, whose rotation casts Bolt, Fire and Poison (the
-- draw picks; the battle's opening lesson has CELES raise Runic first).
-- CELES raises Runic each turn (her list's first row), LOCKE Defends, or
-- gives an item (a Fenix Down to a fallen member, a Potion to one under
-- three quarters of their HP).  The fight has to outlast its draw: a stance
-- is down from the start of her turn until she raises it again, and a spell
-- cast in that gap is not absorbed.  On the battle key be14-g01B4 TunnelArmr
-- opens with two physical turns and lands TekLaser, Bolt and Fire in the
-- gaps; a party that only Defended was dead at f6466 with no absorb, and the
-- first red was the Def. window's control
-- (build/attempts/wt/v065-poweron/runesign/).  Each
-- time the live rune changes to a new element (an arm), the suite follows
-- the frames: the arm, the first write of the attack-name scratch ($57D5,
-- the name box's text: GfxCmd_01/11) after it, and the first frame a damage
-- numeral thread targets CELES (the absorbed MP).  Read from VRAM on every
-- frame (the party window's map cell left of her boost cell, both bands'
-- first, the cell the player sees):
--   RULE early: from the arm until the numeral, the cell never shows the
--     new element's sign;
--   RULE late: within 4 frames of the numeral it shows it, and still does
--     60 frames on, or at the next arm if that comes sooner (the flush
--     paints one name row a frame);
--   RULE blade: a blade row's arm lands between its banner and its hit: the
--     cell shows the sign no sooner than her weapon is drawn for the swing
--     (Ot6SwingPal_ext), within 4 frames of it, and before the swing's
--     numeral appears on the enemy;
--   RULE order: the name was written before the numeral.
--   RULE colour: wherever a name row's cell holds an element's icon, it is in
--     the element's colour: the party window's two bands and the third the
--     Def. and Row windows show (+$200 words), where the engine's colouring
--     of the names left it white (LOCKE's Def. window stands open with a
--     sign up on every turn after the first arm).  She takes her blade row only once that window has opened four times with
--     a sign up: on the mutant the white stands for a few frames, at eight openings of ten, and one opening was no test
--     (build/attempts/wt/v058-rc/replay1-stopped.log, runesign_signwhite).
-- Then CELES takes her list's first blade row (her own Ice: TunnelArmr
-- casts no Ice, so it is a second element whatever the absorb's was), which
-- arms the blade as her action runs, and swings it at TunnelArmr.
-- Controls: a Runic absorb followed from its arm to its sign (the element is
-- the draw's: Poison and Fire on two ROMs of this branch); a blade row's arm
-- followed to its sign; two elements.
-- Mutant runeseen (configure.py: the sign synced every frame, the v0.55
-- timing) red at RULE early; mutant bladesign (no sign as the swing is drawn)
-- at RULE blade: the sign comes with the hit's numeral; mutant signwhite (the
-- names coloured, the signs not put back) at RULE colour.
--   RULE rim (#589): Ice's and Water's signs are blue on the window's blue, so
--     no blue pixel of either touches the window (her Ice row shows Ice's;
--     Water's tile is read too).  Mutant signblue (the list's Ice icon) red.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, CHID = 0x7BCA, 0x62CA, 0x3ED8
local CELES = 0x06
local RUNE = 0xED8F                 -- OT6_RUNE, by entity offset
local NAMES = { [1] = "fire", [2] = "ice", [4] = "bolt", [8] = "poison", [16] = "wind", [32] = "pearl",
  [64] = "earth", [128] = "water" }
local PAL, GLY = H.sym("Ot6ElemPalTbl") & 0x3FFFFF, H.sym("Ot6SignGlyphTbl") & 0x3FFFFF
-- #589: a sign's blue pixels with the window beside them (colour 3 next to a
-- clear pixel), as VRAM has the tile
local function bareBlue(cell)
  local v, n = {}, 0
  for r = 0, 7 do
    local w = emu.readWord((0x5800 + cell * 8 + r) * 2, emu.memType.snesVideoRam)
    v[r] = {}
    for x = 0, 7 do v[r][x] = ((w >> (7 - x)) & 1) | ((w >> (15 - x)) & 1) << 1 end
  end
  for r = 0, 7 do
    for x = 0, 7 do
      if v[r][x] == 3 then
        for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
          local q = v[r + d[1]] and v[r + d[1]][x + d[2]]
          if q == nil or q == 0 then n = n + 1; break end
        end
      end
    end
  end
  return n
end

local function seat()
  for s = 0, 3 do if H.readByte(CHID + 2 * s) == CELES then return s end end
end
local function lowBit(v)
  for i = 0, 7 do if (v >> i) & 1 == 1 then return i end end
end
local function signWord(rune)
  local e = lowBit(rune)
  return ((H.readRomByte(PAL + e) | 0x21) << 8) | H.readRomByte(GLY + e)
end
local function signOnScreen(s)
  for row = 0, 3 do
    if H.readByte(0x64D6 + row) == s then
      return emu.readWord((0x7834 + row * 0x40 - 1) * 2, emu.memType.snesVideoRam)
    end
  end
end

-- the name scratch's writes (the name box's text)
local nameAt = nil
emu.addMemoryCallback(function(_, v)
  if v ~= 0 then nameAt = H.frame end
end, emu.callbackType.write, 0x7E57D5, 0x7E57D5)

local arms, cur, last, bad = {}, nil, 0, 0
local bladePicked = nil             -- the element bit of the blade row CELES took, until it arms
local numeralOn, hitOn = {}, {}     -- per numeral thread: active on her, or on a monster, the frame before
local drawnAt = nil                 -- the frame a weapon was last drawn for a swing of hers
emu.addMemoryCallback(function()
  if (H.readByte(0x2C6E) & 0x80) == 0 and (H.readByte(0x2C6F) & 3) == seat() then drawnAt = H.frame end
end, emu.callbackType.exec, H.sym("Ot6SwingPal_ext"), H.sym("Ot6SwingPal_ext"))
local badColour, defSeen, iconOf = 0, 0, {}      -- RULE colour; the third band's signs seen; icon tile -> element
for e = 0, 7 do iconOf[H.readRomByte(GLY + e)] = e end
local badBlade = 0                  -- (bad: the others)
local function fail(fmt, ...)
  if cur and cur.blade then badBlade = badBlade + 1 else bad = bad + 1 end
  if bad + badBlade <= 20 then H.log("[runesign] VIOLATION " .. string.format(fmt, ...)) end
end
-- an arm's follow-up is over: 60 frames past its numeral, or at the next arm
-- if that comes sooner (#583: with fewer dropped frames an action can follow
-- 56 frames on); `vram` is the cell then
local function close(vram)
  if cur.blade and not (cur.shown and cur.hit and cur.shown < cur.hit) then
    fail("RULE blade: the sign (f%s) was not on the screen before the swing's numeral (f%s)", tostring(cur.shown),
      tostring(cur.hit))
  end
  if vram ~= cur.want then
    fail("RULE late: f%d the %s sign is gone %d frames after the %s (VRAM $%04X)", H.frame,
      NAMES[1 << lowBit(cur.rune)], H.frame - cur.numeral, cur.kind, vram or 0)
  end
  if not cur.name or cur.name > cur.numeral then
    fail("RULE order: the %s spell's name (f%s) was not written before the numeral (f%d)",
      NAMES[1 << lowBit(cur.rune)], tostring(cur.name), cur.numeral)
  end
  H.log(string.format("[runesign] the %s arm%s: armed f%d, name f%s, landed f%d (%s), sign on the screen f%s%s, "
    .. "followed to f%d, %d frame(s) early", NAMES[1 << lowBit(cur.rune)], cur.blade and " (a blade row)" or "",
    cur.armed, tostring(cur.name), cur.numeral, cur.kind, tostring(cur.shown),
    cur.blade and ", the swing's numeral f" .. tostring(cur.hit) or "", H.frame, cur.early or 0))
  arms[#arms + 1] = cur
  cur = nil
end
emu.addEventCallback(function()
  if not H.battleActive() then return end
  local s = seat()
  if not s then return end
  local r = H.readByte(RUNE + 2 * s)
  if r ~= last and r ~= 0 and (last == 0 or lowBit(r) ~= lowBit(last)) then
    -- (a new arm does not move the sign until it lands, so the cell still
    -- shows the last one's)
    if cur and cur.numeral then close(signOnScreen(s)) end
    if cur then fail("an arm at f%d came before the last one's numeral (f%d's)", H.frame, cur.armed) end
    -- the blade row's arm is its element after her pick (a Runic stance
    -- still up from her last turn can absorb a spell in between: that arm
    -- is an absorb)
    local blade = bladePicked ~= nil and (r & bladePicked) ~= 0
    if blade then bladePicked = nil end
    cur = { armed = H.frame, rune = r, want = signWord(r), name = nil, numeral = nil, shown = nil,
      blade = blade }
    nameAt, drawnAt = nil, nil
    H.log(string.format("[runesign] f%d the rune armed: %s ($%02X), its sign $%04X", H.frame,
      NAMES[1 << lowBit(r)], r, cur.want))
  end
  last = r
  -- (every frame, so a thread already running when an arm comes is not new)
  local newNumeral, newHit = false, false
  for t = 0, 3 do
    local on = (H.readByte(0x631a + t) & 0x7F) ~= 0 and H.readByte(0x631e + t) == s
    if on and not numeralOn[t] then newNumeral = true end
    numeralOn[t] = on
    local mon = (H.readByte(0x631a + t) & 0x7F) ~= 0 and H.readByte(0x631e + t) >= 4
    if mon and not hitOn[t] then newHit = true end
    hitOn[t] = mon
  end
  for row = 0, 3 do
    for band = 0, 2 do
      local w = emu.readWord((0x7834 + row * 0x40 - 1 + band * 0x100) * 2, emu.memType.snesVideoRam)
      local e = iconOf[w & 0xFF]
      if e and H.readByte(0x64D6 + row) == s then
        if band == 2 then defSeen = defSeen + 1 end
        if w ~= signWord(1 << e) then
          badColour = badColour + 1
          if badColour <= 3 then
            H.log(string.format("[runesign] VIOLATION RULE colour: f%d the %s sign is $%04X in band %d, not $%04X", H.frame,
              NAMES[1 << e], w, band, signWord(1 << e)))
          end
        end
      end
    end
  end
  if not cur then return end
  local vram = signOnScreen(s)
  if nameAt and not cur.name then cur.name = nameAt end
  -- an absorb's numeral: a numeral thread that starts on her after the arm
  -- (one still running from an earlier hit is not this arm's)
  if not cur.numeral and not cur.blade and newNumeral then cur.numeral, cur.kind = H.frame, "numeral" end
  -- the blade row's lands as her weapon is drawn for its swing
  if not cur.numeral and cur.blade and drawnAt then cur.numeral, cur.kind = drawnAt, "swing drawn" end
  if cur.blade and newHit and not cur.hit then cur.hit = H.frame end
  if not cur.numeral then
    if vram == cur.want then
      cur.early = (cur.early or 0) + 1
      fail("RULE %s: f%d the %s sign shows (VRAM $%04X) before the arm lands (armed f%d, name %s)",
        cur.blade and "blade" or "early", H.frame, NAMES[1 << lowBit(cur.rune)], vram, cur.armed, tostring(cur.name))
    end
    return
  end
  if vram == cur.want and not cur.shown then cur.shown = H.frame end
  local slack = 4
  if H.frame == cur.numeral + slack and not cur.shown then
    fail("RULE %s: f%d the %s sign is not on the screen %d frames after the %s (f%d; VRAM $%04X)",
      cur.blade and "blade" or "late", H.frame, NAMES[1 << lowBit(cur.rune)], slack, cur.kind, cur.numeral, vram or 0)
  end
  if H.frame == cur.numeral + 60 then close(vram) end
end, emu.eventType.endFrame)

-- a Runic absorb followed to its sign (its numeral on her)
local function have()
  for _, a in ipairs(arms) do
    if a.kind == "numeral" then return true end
  end
  return false
end
-- the Def. window sent with a sign followed before
local defSent = 0
emu.addMemoryCallback(function() if have() then defSent = defSent + 1 end end, emu.callbackType.exec, H.sym("Ot6PipDef_ext"),
  H.sym("Ot6PipDef_ext"))
local function ready() return have() and defSent >= 4 end
-- the blade row's arm followed to its sign
local function haveBlade()
  for _, a in ipairs(arms) do
    if a.blade then return true end
  end
  return false
end

-- CELES, read and steered (the command and kit cursors persist from the
-- play that made the fixture: on the gate's tunnelarmr_entry her list's
-- cursor stood on her Ice blade, and a blind "down, A, A, A" took the blade,
-- not Runic): the command window's cursor ($890F) to the Runic command
-- ($0B), A; in the list (cells at $4005 + 3i) the kit cursor (H.kitStep) to
-- Runic ($D0) until an absorb has been followed, then to her first blade
-- row ($D1-$D8) she has the MP for (Runic again while she has not: an
-- absorb pays her), A; at target select ($38) A.  The list is open while
-- the window's mode ($6168) is 7, the Rune Knight's: its input state is
-- $30 for a frame and then the menus' shared idle $01, so $7BC2 alone
-- reads the open list as the command window (the v0.56 line's red: every
-- A went to the list's cursor, which stood on Runic).  The blade is tried
-- on at most BLADE_TURNS of her turns.  Everyone else: an item when one is
-- due (carePlan), else Defend (Right turns Fight into Def., A takes it).
local RUNIC_CMD, ROW_RUNIC = 0x0B, 0xD0
local BLADE_TURNS = 4
local bladeTurns = 0
local streak, seqn, idx, idle = 0, nil, 1, 0
local function celesPress(a)
  local st = H.readByte(0x7BC2)
  if st == 0x38 then return { "a" } end
  if st == 0x30 or H.readByte(0x6168) == 7 then
    local want, runic
    local mp = H.readWord(0x3C08 + 2 * a)
    for i = 0, 7 do
      local id = H.readByte(0x4005 + i * 3)
      if id == ROW_RUNIC then runic = runic or i end
      if ready() and not want and id > ROW_RUNIC and id < ROW_RUNIC + 9
          and H.readByte(0x4006 + i * 3) <= mp then
        want = i
      end
    end
    want = want or runic
    H.assertEq(want ~= nil, true, "CELES's list holds Runic ($D0)")
    local step = H.kitStep(a, want)
    if step then return { step } end
    if ready() and want ~= runic then
      bladeTurns = bladeTurns + 1
      bladePicked = 1 << (H.readByte(0x4005 + want * 3) - ROW_RUNIC - 1)
      H.log(string.format("[runesign] f%d CELES takes her list's row %d ($%02X)", H.frame, want,
        H.readByte(0x4005 + want * 3)))
    end
    return { "a" }
  end
  local row
  for r = 0, 3 do if H.readByte(0x202E + a * 12 + r * 3) == RUNIC_CMD then row = r end end
  H.assertEq(row ~= nil, true, "CELES's command list holds Runic ($0B)")
  local cur = H.readByte(0x890F + a) & 3
  if cur ~= row then return { cur < row and "down" or "up" } end
  return { "a" }
end
-- LOCKE's items: a Fenix Down for a fallen member, else the first of these
-- the bag holds for the member lowest under three quarters of their HP
-- (TekLaser takes 231 of about 310 from a member who is not Defending)
local BAG, FENIX, HEALS = 0x2686, 0xF0, { 0xE9, 0xEA, 0xE8 }      -- Potion, X-Potion, Tonic
local CMD_ITEM, ST_CMD, ST_ITEM, ST_TGT = 0x01, 0x05, 0x0A, 0x38
local cares, plan, planner = 0, nil, nil
local function bagRow(id)
  for i = 0, 251 do
    if H.readByte(BAG + i * 5) == id and H.readByte(BAG + i * 5 + 3) > 0 then return i end
  end
end
local function carePlan()
  local worst, low = nil, 3 / 4
  for s = 0, 3 do
    local hp, max = H.readWord(0x3BF4 + 2 * s), H.readWord(0x3C1C + 2 * s)
    if H.readByte(CHID + 2 * s) ~= 0xFF and max > 0 then
      if hp == 0 and bagRow(FENIX) then return { item = FENIX, target = s } end
      if hp > 0 and hp / max < low then worst, low = s, hp / max end
    end
  end
  for _, id in ipairs(worst and HEALS or {}) do
    if bagRow(id) then return { item = id, target = worst } end
  end
end
-- the item's row, then its target, one press at a time from what the menus show
local function carePress(a)
  local st = H.readByte(0x7BC2)
  if st == ST_CMD then
    local row
    for r = 0, 3 do if H.readByte(0x202E + a * 12 + r * 3) == CMD_ITEM then row = r end end
    H.assertEq(row ~= nil, true, "the healer's command list holds Item")
    local cur = H.readByte(0x890F + a) & 3
    if cur ~= row then return { cur < row and "down" or "up" } end
    return { "a" }
  elseif st == ST_ITEM then
    local want, cur = bagRow(plan.item), H.readByte(0x8947 + a) + H.readByte(0x894F + a)
    if want == nil then plan = nil; return { "b" } end
    if cur ~= want then return { cur < want and "down" or "up" } end
    return { "a" }
  elseif st == ST_TGT then
    local at = lowBit(H.readByte(0x7B7D))
    if at == nil then return { "right" } end                     -- on the monsters' side
    if at ~= plan.target then return { at < plan.target and "down" or "up" } end
    cares = cares + 1
    H.log(string.format("[runesign] f%d item $%02X on member %d (%d HP)", H.frame, plan.item, plan.target,
      H.readWord(0x3BF4 + 2 * plan.target)))
    plan = nil
    return { "a" }
  end
  return {}
end
local function pulse()
  -- no menu: A on every other pulse pages the battle's dialogue (the Runic
  -- lesson, "TunnelArmr!!")
  if H.readByte(MENU) == 0 then
    streak, seqn, idx, idle, planner = 0, nil, 1, idle + 1, nil
    return idle % 2 == 0 and { "a" } or {}
  end
  idle = 0
  streak = streak + 1
  if streak < 4 then return {} end
  local a = H.readByte(ACTOR)
  if H.readByte(CHID + a * 2) == CELES then planner = nil; return celesPress(a) end
  if planner ~= a then planner, plan, seqn = a, carePlan(), nil end
  if plan then return carePress(a) end
  if seqn == nil then seqn, idx = { "right", "a" }, 1 end
  if idx <= #seqn then idx = idx + 1; return { seqn[idx - 1] } end
  seqn = nil
  return { "b" }
end

local ph = 0
H.run({ maxFrames = 60000 }, {
  H.waitFrames(20),
  H.loadState("build/states/tunnelarmr_entry.mss.lua"),
  H.waitFrames(60),
  H.driveUntil(function() return H.battleLoadStarted() end, 6000, {
    H.call(function()
      ph = (ph + 1) % 8
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      if not H.hasControl() then H.setPad({}); return end
      H.setPad({ down = true })
    end),
  }, "onto the (47,38) trigger: TunnelArmr"),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 6000, "TunnelArmr up", 10),
  H.call(function()
    H.assertEq(H.formationHas({ [0x0104] = true }), true, "control: the fight is TunnelArmr ($0104)")
    H.assertEq(seat() ~= nil, true, "control: CELES is in the party (tunnelarmr_entry)")
  end),
  H.driveUntil(function()
    return haveBlade() or (bladeTurns > BLADE_TURNS and not cur) or not H.battleLoadStarted()
      or H.partyWipedInBattle()
  end, 50000, {
    H.call(function() H.setPad(pulse()) end),
    H.waitFrames(6),
    H.call(function() H.setPad({}) end),
    H.waitFrames(6),
  }, "a Runic absorb, then a blade row, followed to their signs"),
  H.call(function()
    H.log(string.format("[runesign] %d arm(s) followed to their sign, %d violation(s)", #arms, bad + badBlade))
    H.assertEq(bad, 0, "RULE early/late/order: the sign appears as the absorb lands")
    H.assertEq(badBlade, 0, "RULE blade: a blade row's sign appears as its swing is drawn, before the hit")
    H.log(string.format("[runesign] %d item(s) given; the fight followed to f%d", cares, H.frame))
    H.log(string.format("[runesign] the Def. window's band held a sign on %d frame(s); %d cell(s) in a wrong colour",
      defSeen, badColour))
    H.assertEq(badColour, 0, "RULE colour: a sign is always in its element's colour")
    H.assertEq(H.partyWipedInBattle(), false, "control: the party stood until the signs were followed")
    H.assertEq(defSeen > 0, true, "control: the Def. window's band held a sign")
    H.assertEq(defSent >= 4, true, "control: the Def. window opened four times or more with a sign up")
    H.assertEq(have(), true, "control: a Runic absorb was followed to its sign")
    H.log(string.format("[runesign] CELES took a blade row on %d turn(s) (bound %d)", bladeTurns, BLADE_TURNS))
    H.assertEq(haveBlade(), true, "control: a blade row's arm was followed to its sign")
    local els = {}
    for _, a in ipairs(arms) do els[lowBit(a.rune)] = true end
    local n = 0
    for _ in pairs(els) do n = n + 1 end
    for _, e in ipairs({ 1, 7 }) do
      local c = H.readRomByte(GLY + e)
      H.log(string.format("[runesign] the %s sign's cell $%02X: %d blue pixels against the window", NAMES[1 << e], c, bareBlue(c)))
      H.assertEq(bareBlue(c), 0, "RULE rim: the " .. NAMES[1 << e] .. " sign is blue only inside its rim")
    end
    H.assertEq(n >= 2, true, "control: two elements' signs followed (the absorb's and the blade's)")
  end),
})
