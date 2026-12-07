-- @suite savestate=wor_tomb_hunt slow
-- battle_bladeswing.lua -- a blade row arms CELES's sword and swings it once
-- in the same action (#582; owner, 2026-12-06: "one swing sounds right to
-- me"; ot6_rune.asm, Ot6BladeSwing; battle_main.asm, Ot6BladeCmd).
--
-- The swing is an ordinary unboosted Fight: one a hand that holds a weapon
-- (#587's rule with two), the Offering's four a hand, at the enemy the player
-- picks, and it carries the element just armed.  A boost makes the blade
-- stronger (x2, x3, x4 on a body weak to it) and adds no swing.  Break Blade
-- swings too, and that hit takes its shield.  A refused row swings nothing.
--
-- From wor_tomb_hunt, one random battle a case.  Staged (declared): CELES's
-- hands and relics in her record before the encounter, EDGAR's second command
-- (Mimic) and hands for the mimic case; in the battle the monsters' HP held
-- at 60,000 until her action, their turns stopped, their shields at nine and
-- their weaknesses the case's own, MP and points set; Mute, Bserk or the
-- aimed body's death as her action begins, where the case is about that.  The
-- rows are picked through the menu (H.kitBattle).  Counted in the engine: each
-- pass's hand and whether it swung (battle_mainhand's hooks), each hit's
-- element, damage before and after the weakness's multiplier and body.
--   RULE swing: an unboosted Ice Blade, one sword: armed, one swing, at the
--     body picked, carrying ice, x2, one shield; the row's MP;
--   RULE plain: the same on a body not weak to ice: one ordinary swing;
--   RULE boost: at one and two points the hit is x3 and x4, and still one swing;
--   RULE hands: with a Genji Glove one a hand, at two points too;
--   RULE offering: four a hand, at two points too;
--   RULE again: ice already on the sword: armed again, one swing;
--   RULE break: Break Blade: one swing, one shield off a body with no key;
--   RULE mute: Muted as her action begins: nothing armed, charged or swung;
--   RULE fallen: the body picked falls before her turn: the swing goes to
--     another enemy, as a Fight's does;
--   RULE mimic: a Mimic of the row arms the mimic's weapon and swings it once
--     at the same body, for nothing;
--   RULE berserk: under Bserk she Fights, arming nothing; the sword's element
--     stays on it (the enemy is the engine's own draw, so its shields are read
--     on the body hit);
--   RULE pace: an unboosted blade's turn (case 1) is a Fight's (the Bserk
--     case's: one sword, one hit, the same weakness) and at most 60 frames;
--   RULE paid: the row's MP is gone before its first hit;
--   RULE answer: a monster's record of what hit it says Fight (the byte its
--     counterattack script reads, $3D48), and the actor's action is still the
--     row at its end (what a Mimic copies).
-- Mutants (configure.py): bladenoswing (the swing dropped) red at RULE swing,
-- bladeboost (the boost adds swings) at RULE boost, bladenorune (the swing
-- without the element) at RULE swing's element, blademute (a refused row
-- swings) at RULE mute.
local H = dofile("tools/tests/lib/ot6.lua")
local CELES, EDGAR = 0x06, 0x04
local SWORD, KNIFE, EMPTY = 0x0A, 0x01, 0xFF      -- MithrilBlade, MithrilKnife: neither has an element
local GENJI, OFFERING = 0xD1, 0xD3
local RUNIC, FIGHT, MIMIC = 0x0B, 0x00, 0x12
local ICE_ROW, BREAK_ROW, ICE = 0xD2, 0xD9, 0x02
local RUNE, RUNETIER, BREAKBLADE = 0xED8F, 0xEE3A, 0xEDA2
local ICE_MP = H.readRomByte((H.sym("MagicProp") & 0x3FFFFF) + 14 + 5)

local CASES = {
  { rule = "swing", boost = 0, weak = ICE, want = { 1, 0 }, mul = 2 },
  { rule = "plain", boost = 0, weak = 0, want = { 1, 0 }, mul = 1 },
  { rule = "boost", boost = 1, weak = ICE, want = { 1, 0 }, mul = 3 },
  { rule = "boost", boost = 2, weak = ICE, want = { 1, 0 }, mul = 4 },
  { rule = "hands", boost = 0, weak = ICE, l = KNIFE, relic = GENJI, want = { 1, 1 }, mul = 2 },
  { rule = "hands", boost = 2, weak = ICE, l = KNIFE, relic = GENJI, want = { 1, 1 }, mul = 4 },
  { rule = "offering", boost = 2, weak = ICE, l = KNIFE, relic = GENJI, relic2 = OFFERING, want = { 4, 4 }, mul = 4 },
  { rule = "again", boost = 0, weak = ICE, again = true, want = { 1, 0 }, mul = 2 },
  { rule = "break", boost = 3, weak = 0, row = BREAK_ROW, want = { 1, 0 }, mul = 1 },
  { rule = "mute", boost = 0, weak = ICE, mute = true, want = { 0, 0 } },
  { rule = "fallen", boost = 0, weak = ICE, fall = true, want = { 1, 0 }, mul = 2 },
  { rule = "mimic", boost = 0, weak = ICE, mimic = true, want = { 1, 0 }, mul = 2 },
  { rule = "berserk", boost = 0, weak = ICE, berserk = true, want = { 1, 0 }, mul = 2 },
}

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function standing(m)
  return (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0
    and (H.readByte(0x3EEC + m * 2) & 0xC0) == 0
end
local function on(sym, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, sym, sym) end
local function reg(r) return emu.getState()["cpu." .. r] & 0xFF end
local W, hand, hit = nil, nil, nil          -- the case; the hand of the pass; the target being hit
local function mine() return W ~= nil and W.act ~= nil and not W.act.over end

-- the measured action: the plan's last entry's, from its begin to its end
on(H.sym("Ot6BpBegin"), function()
  if W == nil or W.act ~= nil or not W.armed or reg("x") ~= W.seat * 2 or (H.readByte(0xB1) & 1) == 1 then return end
  local c, e = W.case, W.seat * 2
  local a = { f0 = H.frame, cmd = H.readByte(0xB5), atk = H.readByte(0xB6), mp0 = H.readWord(0x3C08 + e),
    rune0 = H.readByte(RUNE + e), tier0 = H.readByte(RUNETIER + e), arms = 0, swings = { [0] = 0, [1] = 0 }, hits = {} }
  if c.mute then H.writeByte(0x3EE5 + e, H.readByte(0x3EE5 + e) | 0x08) end
  if c.fall then
    -- the body she aimed at has fallen (Wound, no HP) as her turn comes
    H.writeWord(0x3BFC + W.target * 2, 0)
    H.writeByte(0x3EEC + W.target * 2, H.readByte(0x3EEC + W.target * 2) | 0x80)
  end
  W.act = a
end)
on(H.sym("Ot6RuneArm"), function() if mine() and reg("y") == W.seat * 2 then W.act.arms = W.act.arms + 1 end end)
on(H.sym("Ot6WeaponClass"), function()
  if not mine() then return end
  local x = reg("x")
  hand = (x >> 1) == W.seat and (x & 1) or nil
end)
on(H.sym("Ot6PassTargeted"), function()
  if not mine() or hand == nil or reg("x") ~= W.seat * 2 then return end
  W.act.swings[hand] = W.act.swings[hand] + 1
  hand = nil
end)
on(H.sym("Ot6PassesDone"), function() hand = nil end)
on(H.sym("Ot6TargetPre"), function()
  hit = nil
  if not mine() or reg("x") ~= W.seat * 2 or reg("y") < 8 then return end
  hit = { y = reg("y"), sh = H.readByte(0x3E38 + reg("y")) }
end)
on(H.sym("Ot6RuneWeakMul"), function() if hit then hit.pre = H.readWord(0xF0) end end)
on(H.sym("Ot6HitJoin"), function()
  if not hit or not mine() or reg("y") ~= hit.y then return end
  hit.el, hit.dmg, hit.mp = H.readByte(0x11A1), H.readWord(0xF0), H.readWord(0x3C08 + W.seat * 2)
  W.act.hits[#W.act.hits + 1] = hit
  hit = nil
end)
on(H.sym("Ot6ActionEnd"), function()
  if not mine() or reg("x") ~= W.seat * 2 then return end
  local a, e = W.act, W.seat * 2
  a.over, a.mp1, a.cmd1, a.atk1 = H.frame, H.readWord(0x3C08 + e), H.readByte(0x3A7C), H.readByte(0x3A7D)
  a.rune1, a.tier1, a.mons = H.readByte(RUNE + e), H.readByte(RUNETIER + e), {}
  a.bb1 = H.readByte(BREAKBLADE + e)
  for m = 0, 5 do a.mons[m] = { sh = H.readByte(0x3E40 + m * 2), by = H.readByte(0x3D50 + m * 2) } end
end)

local HP = 60000
local function hold()
  if W.act ~= nil then return end
  for s = 0, 3 do
    H.writeWord(0x3C08 + s * 2, 500)
    H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2))
  end
  for m = 0, 5 do
    local e = 8 + m * 2
    if (H.readByte(0x3AA0 + e) & 1) == 1 and H.readWord(0x3BF4 + e) > 0 then
      H.writeWord(0x3BF4 + e, HP)
      H.writeByte(0x3EF8 + e, H.readByte(0x3EF8 + e) | 0x10)            -- Stop
      H.writeByte(0x3E38 + e, 9); H.writeByte(0x3E39 + e, 9)            -- nine shields
      H.writeByte(0x3E9C + e, 0)                                        -- no weapon class
      H.writeByte(0x3BE0 + e, W.case.weak)                              -- weak to ice, or to nothing,
      H.writeByte(0x3E89 + e, W.case.weak)                              --   and known (no message for the find)
      H.writeByte(0x3BCC + e, 0); H.writeByte(0x3BCD + e, 0); H.writeByte(0x3BE1 + e, 0)
      H.writeByte(0x3D48 + e, 0xFF)                                     -- hit by nothing yet
    end
  end
  if W.case.berserk and W.armed then
    H.writeByte(0x3EE5 + W.seat * 2, H.readByte(0x3EE5 + W.seat * 2) | 0x10)
  end
end

local steps, results = { H.waitFrames(20) }, {}
for i, c in ipairs(CASES) do
  local plan = {}
  steps[#steps + 1] = H.loadState("build/states/wor_tomb_hunt.mss.lua")
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function()
    W = nil
    for _, who in ipairs(c.mimic and { CELES, EDGAR } or { CELES }) do
      local rec = 0x1600 + 37 * who
      H.writeByte(rec + 0x1F, SWORD)
      H.writeByte(rec + 0x20, c.l or EMPTY)
      H.writeByte(rec + 0x23, c.relic or EMPTY)
      H.writeByte(rec + 0x24, c.relic2 or EMPTY)
    end
    if c.mimic then H.writeByte(0x1600 + 37 * EDGAR + 0x17, MIMIC) end    -- his second command
  end)
  steps[#steps + 1] = H.paceToEncounter("case " .. i, 0, { { 100, 26 }, { 100, 28 } })    -- (100,29 is a door)
  steps[#steps + 1] = H.call(function()
    local celes = seatOf(CELES)
    H.assertEq(celes ~= nil, true, "CELES is seated (gen_wor_tomb_hunt's party)")
    H.assertEq(H.readByte(0x3CA8 + celes * 2) == SWORD and H.readByte(0x3CA9 + celes * 2) == (c.l or EMPTY), true,
      string.format("case %d: the battle loaded CELES's hands $%02X / $%02X", i, SWORD, c.l or EMPTY))
    local live, target = 0, nil
    for m = 0, 5 do if standing(m) then live, target = live + 1, target or m end end
    W = { seat = c.mimic and seatOf(EDGAR) or celes, target = target, case = c, live = live }
    for s = 0, 3 do H.writeByte(0x3E9C + s * 2, 3) end
    hold()
    if c.again or c.berserk then
      plan[#plan + 1] = { who = CELES, cmd = RUNIC, row = ICE_ROW, boost = 0, slot = target }
    end
    if not c.berserk then
      plan[#plan + 1] = { who = CELES, cmd = RUNIC, row = c.row or ICE_ROW, boost = c.boost,
        slot = c.relic2 == nil and target or nil }        -- (the Offering names all of them)
    end
    if c.mimic then plan[#plan + 1] = { who = EDGAR, cmd = MIMIC, boost = 0, self = true } end
    H.vars.kit = {}
  end)
  local shot
  local function over()
    if not shot and c.relic2 and H.readByte(0x7BC2) == 0x38 then
      shot = true
      H.log(string.format("[bladeswing] case %d: the cursor names monsters $%02X", i, H.readByte(0x7B7E)))
      H.screenshot("bladeswing_offering_aim")
    end
    hold()
    -- the plan's last pick is made: the action that follows it is the one measured (under Bserk, the one after
    -- her blade's)
    if #(H.vars.kit or {}) >= #plan and (not c.berserk
        or (H.readByte(RUNE + W.seat * 2) == ICE and (H.readByte(0xEEF1) >> W.seat) & 1 == 0)) then
      W.armed = true
    end
    return W.act ~= nil and W.act.over ~= nil and H.frame > W.act.over + 4
  end
  steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 20000,
    planDone = over, giveUp = over })
  steps[#steps + 1] = H.call(function()
    local a, t = W.act, {}
    H.assertEq(a ~= nil and a.over ~= nil, true, string.format("case %d (%s): the measured action came", i, c.rule))
    for _, h in ipairs(a.hits) do
      t[#t + 1] = string.format("slot %d el %02X %s%d", (h.y - 8) // 2, h.el, h.pre and (h.pre .. ">") or "", h.dmg)
    end
    H.log(string.format("[bladeswing] case %d %-8s %d BP: command $%02X/$%02X, armed %d time(s), element %02X/%d -> "
      .. "%02X/%d, MP %d -> %d; right %d, left %d swing(s); hits [%s]; slot %d (of %d) shields %d, hit by command "
      .. "$%02X; the action at its end $%02X/$%02X, Break Blade %d; %d frames", i, c.rule, c.boost, a.cmd, a.atk, a.arms, a.rune0,
      a.tier0, a.rune1, a.tier1, a.mp0, a.mp1, a.swings[0], a.swings[1], table.concat(t, ", "), W.target, W.live,
      a.mons[W.target].sh, a.mons[W.target].by, a.cmd1, a.atk1, a.bb1, a.over - a.f0))
    results[i] = { a = a, target = W.target, live = W.live }
    W = nil
  end)
end
steps[#steps + 1] = H.call(function()
  local blade, fight = results[1].a, results[#CASES].a
  local over = (blade.over - blade.f0) - (fight.over - fight.f0)
  H.log(string.format("[bladeswing] an unboosted blade's turn is %d frames, the same Fight's %d: %d over",
    blade.over - blade.f0, fight.over - fight.f0, over))
  for i, c in ipairs(CASES) do
    local g = results[i]
    local a, n = g.a, c.want[1] + c.want[2]
    if c.berserk and a.hits[1] then g.target = (a.hits[1].y - 8) // 2 end   -- Bserk picks the body
    local function rule(r, got, want, what)
      H.assertEq(got, want, string.format("RULE %s: case %d (%s, %d BP): %s", r, i, c.rule, c.boost, what))
    end
    rule(c.rule, string.format("right %d, left %d", a.swings[0], a.swings[1]),
      string.format("right %d, left %d", c.want[1], c.want[2]), "the swings, a hand")
    if c.berserk then
      rule("berserk", a.cmd, FIGHT, "she Fights")
      rule("berserk", string.format("%d %02X", a.arms, a.rune1), string.format("0 %02X", ICE),
        "nothing armed, and ice still on the sword")
    elseif c.mute then
      rule("mute", string.format("%d armed, %d MP, %d hit(s)", a.arms, a.mp0 - a.mp1, #a.hits), "0 armed, 0 MP, 0 hit(s)",
        "nothing happens")
    elseif c.row == BREAK_ROW then
      rule("break", a.mp0 - a.mp1, 99, "its price")
      rule("break", a.bb1, 4, "Break Blade runs (this action's end counts one down)")
    else
      rule(c.rule, a.arms, 1, "the element armed once")
      rule(c.rule, string.format("%02X tier %d", a.rune1, a.tier1), string.format("%02X tier %d", ICE,
        math.min(c.boost, 2) + 1), "what the sword holds")
      if c.mimic then rule("mimic", a.mp0 - a.mp1, 0, "a Mimic is free")
      elseif c.boost == 0 then rule(c.rule, a.mp0 - a.mp1, ICE_MP, "Ice's price") end
      if c.again then rule("again", a.rune0, ICE, "ice was on the sword already") end
    end
    -- the hits: one a swing (none is dodged: the monsters are Stopped), each with the element where it bites
    if n > 0 then
      rule(c.rule, #a.hits, n, "every swing landed")
      rule("paid", a.hits[1].mp, a.mp1, "her MP at the first hit is her MP at the end")
      local el, mul, at = 0, 0, 0
      for _, h in ipairs(a.hits) do
        if (h.el & ICE) ~= 0 then el = el + 1 end
        if (c.mul == 1 and h.pre == nil) or (h.pre ~= nil and h.dmg == math.min(h.pre * c.mul, 0xFFFF)) then mul = mul + 1 end
        if h.y == 8 + g.target * 2 then at = at + 1 end
      end
      rule(c.rule, el, c.weak == ICE and n or 0, "the hits that carried ice (a body weak to it)")
      rule(c.rule, mul, n, string.format("the hits at x%d", c.mul))
      if c.fall then
        H.assertEq(g.live >= 2, true, "control: RULE fallen: another enemy stood")
        rule("fallen", at, 0, "the hits on the fallen body")
      elseif not c.relic2 then
        rule(c.rule, at, n, "the hits on the body picked")
        rule(c.rule, 9 - a.mons[g.target].sh, (c.weak == ICE or c.row == BREAK_ROW) and n or 0, "the shields it lost")
        rule("answer", a.mons[g.target].by, FIGHT, "what the monster was hit by (its counterattack's byte)")
      end
    end
    if not c.berserk then
      rule("answer", string.format("%02X/%02X", a.cmd1, a.atk1), string.format("%02X/%02X", RUNIC, c.row or ICE_ROW),
        "the action a Mimic would copy")
    end
  end
  H.assertEq(over >= 0 and over <= 60, true, "RULE pace: an unboosted blade's turn is a Fight's and at most 60 frames")
end)
H.run({ maxFrames = 500000 }, steps)
