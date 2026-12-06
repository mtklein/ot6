-- @suite savestate=wob_esper_mtn_hunt slow
-- battle_mainhand.lua -- a boosted Fight's added swings are the first hand's
-- (#587; owner, 2026-12-04: "boost the first hand, but the shield hand
-- doesn't get boosts").
--
-- With two weapons (a Genji Glove, or Crusader's rank 5: the same equip bit,
-- battle_espercrusader) FF6's Fight swings each hand once.  A boost adds one
-- swing a point, all from the weapon in the first (right) hand; the one in
-- the shield (left) hand keeps its one.  Which weapon is which is the
-- player's, by the hand they equip it in.  A weapon held alone takes the
-- boost in either hand, and the Offering's eight swings (four a hand) gain
-- one a point from the first.
--
-- From wob_esper_mtn_hunt, one random battle a case.  LOCKE's hands, relics
-- and second command are staged in his record before the encounter
-- (declared), so the battle loads them as it loads any gear; the monsters'
-- HP is held at 60,000 until the swing, their shields, weaknesses and evasion
-- cleared and their turns stopped, so every swing lands and the damage is the
-- swings' own.  LOCKE acts through the menu (H.kitBattle).  Counted in the
-- engine: each pass's hand (Ot6WeaponClass's x) and whether it swung
-- (Ot6PassTargeted, after ChooseTarget: a hand sitting out never gets there).
--   RULE main-hand: right 1 + boost, left 1 (the table below), boosts 0-3;
--   RULE hands: the hands swapped, the other weapon takes the boost;
--   RULE lone: a weapon alone in the left hand takes it there;
--   RULE offering: 4 + boost and 4;
--   RULE thief: the Thief Knife tries its steal on its own swings: in the left
--     hand once a Fight at any boost, in the right 1 + boost times;
--   RULE mug: LOCKE's Mug, boosted, the same, a steal tried on each swing;
--   RULE mimic: a Mimic of a Fight, boosted by the mimic, the same with the
--     mimic's own hands.
-- Every case logs its damage: the same cases on v0.56's ROM are the
-- comparison in docs/design/boost-rewards.md.
-- Mutant offhand (configure.py: the off hand takes the boost too, v0.56's
-- rule) red at RULE main-hand.
local H = dofile("tools/tests/lib/ot6.lua")
local TERRA, LOCKE = 0x00, 0x01
local SWORD, KNIFE, THIEF, EMPTY = 0x0A, 0x01, 0x04, 0xFF      -- MithrilBlade, MithrilKnife, Thief Knife
local GENJI, OFFERING = 0xD1, 0xD3
local CASES = {
  { rule = "main-hand", r = SWORD, l = KNIFE, boost = 0, want = { 1, 1 } },
  { rule = "main-hand", r = SWORD, l = KNIFE, boost = 1, want = { 2, 1 } },
  { rule = "main-hand", r = SWORD, l = KNIFE, boost = 2, want = { 3, 1 } },
  { rule = "main-hand", r = SWORD, l = KNIFE, boost = 3, want = { 4, 1 } },
  { rule = "hands", r = KNIFE, l = SWORD, boost = 3, want = { 4, 1 } },
  { rule = "lone", r = EMPTY, l = SWORD, boost = 2, want = { 0, 3 } },
  { rule = "lone", r = SWORD, l = EMPTY, boost = 2, want = { 3, 0 } },
  { rule = "offering", r = SWORD, l = KNIFE, boost = 2, relic2 = OFFERING, want = { 6, 4 } },
  { rule = "thief", r = SWORD, l = THIEF, boost = 3, want = { 4, 1 }, steals = { 0, 1 } },
  { rule = "thief", r = THIEF, l = SWORD, boost = 3, want = { 4, 1 }, steals = { 4, 0 } },
  { rule = "mug", r = SWORD, l = KNIFE, boost = 2, row = 0xE0, want = { 3, 1 }, steals = { 3, 1 } },
  { rule = "mimic", r = SWORD, l = KNIFE, boost = 2, mimic = true, want = { 3, 1 } },
}

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local W, hand = nil, nil
local function on(sym, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, sym, sym) end
on(H.sym("Ot6WeaponClass"), function()
  if not W or W.over then return end
  local x = emu.getState()["cpu.x"] & 0xFF
  hand = (x >> 1) == W.seat and (x & 1) or nil
end)
on(H.sym("Ot6PassTargeted"), function()
  if not W or W.over or hand == nil or (emu.getState()["cpu.x"] & 0xFF) ~= W.seat * 2 then return end
  W.swings[hand] = W.swings[hand] + 1
  -- a steal rides this swing: the Thief Knife's own (special effect $01) or Mug's ($52)
  if H.readByte(0x11A9) == 0x02 or H.readByte(0x11A9) == 0xA4 then W.steals[hand] = W.steals[hand] + 1 end
  hand = nil
end)

on(H.sym("Ot6PassesDone"), function() hand = nil end)     -- (a last pass its hand sat out)

local HP = 60000
local function hold()
  for s = 0, 3 do
    H.writeWord(0x3C08 + s * 2, 999)
    if not W or H.readByte(0x3ED8 + s * 2) ~= LOCKE then H.writeByte(0x3E9C + s * 2, 1) end
  end
  for m = 0, 5 do
    local e = 8 + m * 2
    if (H.readByte(0x3AA0 + e) & 1) == 1 and H.readWord(0x3BF4 + e) > 0 then
      if not (W and W.began) then H.writeWord(0x3BF4 + e, HP) end
      H.writeByte(0x3EF8 + e, H.readByte(0x3EF8 + e) | 0x10)            -- Stop
      H.writeByte(0x3E38 + e, 0); H.writeByte(0x3E39 + e, 0)            -- no shields
      H.writeByte(0x3E9C + e, 0); H.writeByte(0x3BE0 + e, 0)            -- no weaknesses
    end
  end
end
emu.addEventCallback(function()
  if not W or not H.battleActive() then return end
  local begun = (H.readByte(0xEEF1) >> W.seat) & 1 == 1
  if W.armed and begun and not W.began then
    W.began = H.frame
    W.hp0 = H.readWord(0x3BFC + W.target * 2)
  end
  if W.began and not begun and not W.over then
    W.over = H.frame
    W.damage = 0
    for m = 0, 5 do
      local hp = H.readWord(0x3BFC + m * 2)
      if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and hp > 0 then W.damage = W.damage + HP - hp end
    end
  end
end, emu.eventType.endFrame)

local steps, results = { H.waitFrames(20) }, {}
for i, c in ipairs(CASES) do
  local plan = {}
  steps[#steps + 1] = H.loadState("build/states/wob_esper_mtn_hunt.mss.lua")
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function()
    W = nil
    local rec = 0x1600 + 37 * LOCKE
    H.writeByte(rec + 0x1F, c.r)
    H.writeByte(rec + 0x20, c.l)
    H.writeByte(rec + 0x23, GENJI)
    H.writeByte(rec + 0x24, c.relic2 or EMPTY)
    if c.mimic then H.writeByte(rec + 0x17, 0x12) end                    -- his second command: Mimic
    H.writeByte(0x1E80 + (0x1E >> 3), H.readByte(0x1E80 + (0x1E >> 3)) | (1 << (0x1E & 7)))     -- Mug learned
  end)
  steps[#steps + 1] = H.paceToEncounter("case " .. i, 0)
  steps[#steps + 1] = H.call(function()
    local s = seatOf(LOCKE)
    H.assertEq(H.readByte(0x3CA8 + s * 2) == c.r and H.readByte(0x3CA9 + s * 2) == c.l, true, string.format(
      "case %d: the battle loaded LOCKE's hands $%02X / $%02X", i, c.r, c.l))
    hold()
    local target
    for m = 0, 5 do
      if target == nil and (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then target = m end
    end
    H.writeByte(0x3E9C + s * 2, 3)
    if c.mimic then plan[#plan + 1] = { who = TERRA, cmd = 0x00, boost = 0, slot = target } end
    plan[#plan + 1] = { who = LOCKE, cmd = c.mimic and 0x12 or c.row and 0x05 or 0x00, row = c.row, boost = c.boost,
      slot = not (c.mimic or c.relic2) and target or nil, self = c.mimic }    -- (the Offering aims at all of them)
    W = { seat = s, target = target, swings = { [0] = 0, [1] = 0 }, steals = { [0] = 0, [1] = 0 } }
    H.vars.kit = {}
  end)
  local function over()
    if not W.over then hold() end
    if #(H.vars.kit or {}) >= #plan then W.armed = true end
    return W.over ~= nil
  end
  steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 20000,
    planDone = over, giveUp = over })
  steps[#steps + 1] = H.call(function()
    local s = W.swings
    H.log(string.format("[mainhand] %-9s R $%02X L $%02X%s%s, %d BP: right %d, left %d; steals tried right %d, left %d; "
      .. "damage %d", c.rule, c.r, c.l, c.relic2 and " +Offering" or "", c.mimic and " (Mimic)" or c.row and " (Mug)" or "",
      c.boost, s[0], s[1], W.steals[0], W.steals[1], W.damage))
    results[i] = { r = s[0], l = s[1], sr = W.steals[0], sl = W.steals[1] }
    W = nil
  end)
end
steps[#steps + 1] = H.call(function()
  for i, c in ipairs(CASES) do
    local g = results[i]
    H.assertEq(string.format("right %d, left %d", g.r, g.l), string.format("right %d, left %d", c.want[1], c.want[2]),
      string.format("RULE %s: case %d (R $%02X, L $%02X, %d BP)", c.rule, i, c.r, c.l, c.boost))
    if c.steals then
      H.assertEq(string.format("%d/%d", g.sr, g.sl), string.format("%d/%d", c.steals[1], c.steals[2]),
        string.format("RULE %s: case %d's steals tried, right/left", c.rule, i))
    end
  end
end)
H.run({ maxFrames = 400000 }, steps)
