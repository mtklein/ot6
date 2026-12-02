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
-- MP) or as the action ends.  The rune itself is untouched.
--
-- Played, no writes: from tunnelarmr_entry LOCKE and CELES step onto the
-- trigger into TunnelArmr, whose rotation casts Bolt, Fire and Poison (the
-- draw picks; the battle's opening lesson has CELES raise Runic first).
-- CELES raises Runic each turn (her list's first row), LOCKE Defends.  Each
-- time the live rune changes to a new element (an arm), the suite follows
-- the frames: the arm, the first write of the attack-name scratch ($57D5,
-- the name box's text: GfxCmd_01/11) after it, and the first frame a damage
-- numeral thread targets CELES (the absorbed MP).  Read from VRAM on every
-- frame (the party window's map cell left of her boost cell, both bands'
-- first, the cell the player sees):
--   RULE early: from the arm until the numeral, the cell never shows the
--     new element's sign;
--   RULE late: within 4 frames of the numeral it shows it, and still does
--     60 frames on (the flush paints one name row a frame); an arm with no
--     numeral on her (a blade row) resolves as its script ends, 30 frames;
--   RULE order: the name was written before the numeral.
-- Then CELES takes her list's first blade row (her own Ice: TunnelArmr
-- casts no Ice, so it is a second element whatever the absorb's was), which
-- arms the blade as her action runs, with no numeral on her: the sign comes
-- as the action's script ends (RULE early/late, the 30-frame slack).
-- Controls: a Runic absorb followed from its arm to its sign (the element is
-- the draw's: Poison and Fire on two ROMs of this branch); a blade row's arm
-- followed to its sign; two elements.
-- Mutant runeseen (configure.py: the sign synced every frame, the v0.55
-- timing) red at RULE early.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, CHID = 0x7BCA, 0x62CA, 0x3ED8
local CELES = 0x06
local RUNE = 0xED8F                 -- OT6_RUNE, by entity offset
local NAMES = { [1] = "fire", [2] = "ice", [4] = "bolt", [8] = "poison", [16] = "wind", [32] = "pearl",
  [64] = "earth", [128] = "water" }
local PAL, GLY = H.sym("Ot6ElemPalTbl") & 0x3FFFFF, H.sym("Ot6ElemGlyphTbl") & 0x3FFFFF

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
local bladePicked = nil             -- the frame CELES took a blade row
local function fail(fmt, ...)
  bad = bad + 1
  if bad <= 20 then H.log("[runesign] VIOLATION " .. string.format(fmt, ...)) end
end
emu.addEventCallback(function()
  if not H.battleActive() then return end
  local s = seat()
  if not s then return end
  local r = H.readByte(RUNE + 2 * s)
  if r ~= last and r ~= 0 and (last == 0 or lowBit(r) ~= lowBit(last)) then
    if cur then fail("an arm at f%d came before the last one's numeral (f%d's)", H.frame, cur.armed) end
    cur = { armed = H.frame, rune = r, want = signWord(r), name = nil, numeral = nil, shown = nil,
      blade = bladePicked ~= nil }
    nameAt = nil
    H.log(string.format("[runesign] f%d the rune armed: %s ($%02X), its sign $%04X", H.frame,
      NAMES[1 << lowBit(r)], r, cur.want))
  end
  last = r
  if not cur then return end
  local vram = signOnScreen(s)
  if nameAt and not cur.name then cur.name = nameAt end
  local busy = H.readByte(0x57BF) ~= 0          -- OT6_SCRIPTBUSY: a battle script runs
  if not cur.numeral then
    for t = 0, 3 do
      if (H.readByte(0x631a + t) & 0x7F) ~= 0 and H.readByte(0x631e + t) == s then
        cur.numeral, cur.kind = H.frame, "numeral"; break
      end
    end
  end
  -- an arm with no numeral on her (a blade row): resolved as the script that
  -- named it ends
  if not cur.numeral and cur.name and cur.busy and not busy then cur.numeral, cur.kind = H.frame, "script end" end
  cur.busy = busy
  if not cur.numeral then
    if vram == cur.want then
      cur.early = (cur.early or 0) + 1
      fail("RULE early: f%d the %s sign shows (VRAM $%04X) before the absorb's numeral (armed f%d, name %s)",
        H.frame, NAMES[1 << lowBit(cur.rune)], vram, cur.armed, tostring(cur.name))
    end
    return
  end
  if vram == cur.want and not cur.shown then cur.shown = H.frame end
  local slack = cur.kind == "numeral" and 4 or 30   -- the script's end to the action's (Ot6ActionEnd)
  if H.frame == cur.numeral + slack and not cur.shown then
    fail("RULE late: f%d the %s sign is not on the screen %d frames after the %s (f%d; VRAM $%04X)",
      H.frame, NAMES[1 << lowBit(cur.rune)], slack, cur.kind, cur.numeral, vram or 0)
  end
  if H.frame == cur.numeral + 60 then
    if vram ~= cur.want then
      fail("RULE late: f%d the %s sign is gone 60 frames after the numeral (VRAM $%04X)", H.frame,
        NAMES[1 << lowBit(cur.rune)], vram or 0)
    end
    if not cur.name or cur.name > cur.numeral then
      fail("RULE order: the %s spell's name (f%s) was not written before the numeral (f%d)",
        NAMES[1 << lowBit(cur.rune)], tostring(cur.name), cur.numeral)
    end
    H.log(string.format("[runesign] the %s arm%s: armed f%d, name f%s, resolved f%d (%s), sign on the screen f%s, "
      .. "%d frame(s) early", NAMES[1 << lowBit(cur.rune)], cur.blade and " (a blade row)" or "", cur.armed,
      tostring(cur.name), cur.numeral, cur.kind, tostring(cur.shown), cur.early or 0))
    arms[#arms + 1] = cur
    cur = nil
  end
end, emu.eventType.endFrame)

-- a Runic absorb followed to its sign (its numeral on her)
local function have()
  for _, a in ipairs(arms) do
    if a.kind == "numeral" then return true end
  end
  return false
end
-- the blade row's arm followed to its sign (no numeral on her: the script's end)
local function haveBlade()
  for _, a in ipairs(arms) do
    if a.kind == "script end" and a.blade then return true end
  end
  return false
end

-- CELES: Runic (down to it, A opens her list, A on its first row, A on the
-- target) until an absorb has been followed, then her list's second row, her
-- first blade (Down on the list); everyone else: Defend (Right turns Fight
-- into Def., A takes it)
local streak, seqn, idx, idle = 0, nil, 1, 0
local function pulse()
  -- no menu: A on every other pulse pages the battle's dialogue (the Runic
  -- lesson, "TunnelArmr!!")
  if H.readByte(MENU) == 0 then
    streak, seqn, idx, idle = 0, nil, 1, idle + 1
    return idle % 2 == 0 and { "a" } or {}
  end
  idle = 0
  streak = streak + 1
  if streak < 4 then return {} end
  if seqn == nil then
    local chid = H.readByte(CHID + H.readByte(ACTOR) * 2)
    if chid ~= CELES then
      seqn = { "right", "a" }
    elseif not have() then
      seqn = { "down", "a", "a", "a" }
    else
      seqn = { "down", "a", "down", "a", "a" }
      bladePicked = H.frame
    end
    idx = 1
  end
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
  H.driveUntil(function() return haveBlade() or not H.battleLoadStarted() or H.partyWipedInBattle() end, 50000, {
    H.call(function() H.setPad(pulse()) end),
    H.waitFrames(6),
    H.call(function() H.setPad({}) end),
    H.waitFrames(6),
  }, "a Runic absorb, then a blade row, followed to their signs"),
  H.call(function()
    H.log(string.format("[runesign] %d arm(s) followed to their sign, %d violation(s)", #arms, bad))
    H.assertEq(bad, 0, "RULE early/late/order: the sign appears as the absorb lands")
    H.assertEq(have(), true, "control: a Runic absorb was followed to its sign")
    H.assertEq(haveBlade(), true, "control: a blade row's arm was followed to its sign (as her action ended)")
    local els = {}
    for _, a in ipairs(arms) do els[lowBit(a.rune)] = true end
    local n = 0
    for _ in pairs(els) do n = n + 1 end
    H.assertEq(n >= 2, true, "control: two elements' signs followed (the absorb's and the blade's)")
  end),
})
