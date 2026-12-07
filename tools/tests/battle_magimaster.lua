-- @suite savestate=wor_tower_magimaster slow
-- battle_magimaster.lua -- MagiMaster's MP can be drained (docs/design/bosses-wor.md block 13, wt/v058-bosses; the owner,
-- 2026-11-27: he dies at once when his MP reaches zero, and the Ultima he threatens as he falls fizzles with "No MP!").
--
-- What the ROM holds: vanilla's flag "dies when MP runs out" in his record (MonsterProp $166 +$12 bit 0, read by
-- ApplyDmgMP), a pool a party can drain (+$0A, MAGIMASTER_MP_OT6; vanilla's was 50,000), vanilla's counter on his death
-- (Ultima, 80 MP), vanilla's refusal of a cast that cannot be paid for (CalcAttackEffect) with its message $28, now "No
-- MP!", and one block of script for a pool his own last spell empties (AIScript::_358's first).
--
-- Boots wor_tower_magimaster (gen_wor_tower: the party at the tower's top, dressed for him, TERRA on Shiva for Osmose),
-- walks onto his tile, and plays from a snapshot at the battle's open (every staging DECLARED at its case; the menus, the
-- casts and everything he does are the game's):
--   record    his pool and flag as the battle loaded them.
--   paid      his HP held at 1 and his MP left alone; the next hit fells him (TERRA's Drain, or a spell of his own off a
--             Wall Ring): his Ultima is paid for (80 MP), every standing member loses HP, and "No MP!" is not shown.  The
--             control for the three below.
--   drained   his MP held at 40 until she casts, his HP left whole; TERRA's Osmose takes the 40: he falls on that cast, reaches for Ultima
--             once, is refused, "No MP!" is shown, nobody loses HP, and the battle is won.
--   short     his MP staged to 5: his next spell is refused with "No MP!", and he stands.
--   spent     his MP staged to 0 with no drain (what a spell of his own that takes the last of it leaves): on his next turn
--             he reaches for Ultima, is refused, "No MP!", and falls; nobody loses HP, and the battle is won.
-- Mutants: build/attempts/wt/v058-bosses/magi/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/wor_tower_magimaster.mss.lua"
local function setWord(a, v) H.writeWord(a, v) end      -- the suite's one declared writer

local MAGIMASTER, TERRA = 0x166, 0
local MAGIC, ULTIMA, DRAIN, OSMOSE = 0x02, 0x14, 0x04, 0x29
local POOL = 9000               -- MAGIMASTER_MP_OT6 (battle_main.asm), chosen by lab (bosses-wor.md block 13)
local NO_MP = 0x28              -- the battle message a refused cast shows
local E = 8                     -- his entity offset (formation 354: slot 1, alone)
local HP, MP, MAXHP, MAXMP = 0x3BF4, 0x3C08, 0x3C1C, 0x3C30

local function standing()
  return H.battleActive() and H.readByte(0x3AA0 + E) & 1 == 1 and H.readWord(0x57C0) == MAGIMASTER
end
local function seatOf(ch)
  for i = 0, 3 do if H.readByte(0x3ED8 + 2 * i) == ch then return i end end
  return nil
end
local function beaten() return (H.readByte(0x1E80 + (0x2DB >> 3)) >> (0x2DB & 7)) & 1 == 1 end
local function partyHp() local t = {}; for i = 0, 3 do t[i] = H.readWord(HP + 2 * i) end; return t end
local function hpLine(t) return string.format("%d %d %d %d", t[0], t[1], t[2], t[3]) end
-- an attack message's text in the ROM, as letters
local function msgText(id)
  local ptrs, base = H.sym("AttackMsgPtrs") & 0x3FFFFF, H.sym("AttackMsg") & 0x3F0000
  local p, out = base | H.readRomWord(ptrs + id * 2), {}
  for i = 0, 40 do
    local b = H.readRomByte(p + i)
    if b == 0 then break end
    if b >= 0x80 and b <= 0x99 then out[#out + 1] = string.char(65 + b - 0x80)
    elseif b >= 0x9A and b <= 0xB3 then out[#out + 1] = string.char(97 + b - 0x9A)
    elseif b == 0xFF then out[#out + 1] = " " elseif b == 0xBE then out[#out + 1] = "!"
    else out[#out + 1] = string.format("<%02X>", b) end
  end
  return table.concat(out)
end

-- the case in play: what happened in it, in order
local C = nil
local function ev(kind, t)
  if C == nil then return end
  t = t or {}
  t.kind, t.f, t.mp, t.hp, t.party = kind, H.frame, H.readWord(MP + E), H.readWord(HP + E), partyHp()
  C.ev[#C.ev + 1] = t
  H.log(string.format("[magi] %s f%d %s%s: his HP %d MP %d; party %s", C.name, H.frame, kind, t.id and
    string.format(" $%02X", t.id) or "", t.hp, t.mp, hpLine(t.party)))
end
local function find(kind, id, after)
  for i = (after or 0) + 1, #C.ev do
    if C.ev[i].kind == kind and (id == nil or C.ev[i].id == id) then return C.ev[i], i end
  end
  return nil
end
local function count(kind, id)
  local n = 0
  for _, e in ipairs(C.ev) do if e.kind == kind and (id == nil or e.id == id) then n = n + 1 end end
  return n
end
local function watch()
  local disp = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    local x, cmd, arg = emu.getState()["cpu.x"] & 0xFF, H.readByte(0xB5), H.readByte(0xB6)
    if cmd ~= MAGIC then return end
    if x == E then ev("he casts", { id = arg })
    elseif x < 8 then ev("a member casts", { id = arg }) end
  end, emu.callbackType.exec, disp, disp)
  -- CalcAttackEffect's refusal of a cast that cannot be paid for (its one hook, a member's and a monster's)
  local ref = H.sym("Ot6FizzleDropBoost")
  emu.addMemoryCallback(function()
    if emu.getState()["cpu.x"] & 0xFF == E then ev("his cast is refused") end
  end, emu.callbackType.exec, ref, ref)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function()
    local id = H.readByte(H.readWord(0x76) + 1)
    ev("message", { id = id })
    if C and id == NO_MP and C.shotAt == nil then C.shotAt = H.frame + 24 end
  end,
    emu.callbackType.exec, show, show)
  emu.addEventCallback(function()
    if C and C.shotAt and H.frame == C.shotAt then H.screenshot("magi_" .. C.name) end
    if C == nil or C.fell or not H.battleActive() then return end
    if C.hold then C.hold() end
    if H.readByte(0x3EE4 + E) & 0x80 ~= 0 then C.fell = true; ev("he falls") end
  end, emu.eventType.endFrame)
end

local S = {}
-- a case from the battle's open: stage() writes what it declares; TERRA's spell, if any; until done() or 12,000 frames
local function case(name, declared, stage, spell, done)
  return H.seqStep({
    H.fuseRestore(S, "magi " .. name),
    H.call(function()
      C = { name = name, ev = {}, fell = false }
      stage()
      H.log(string.format("[magi] case %s, from the battle's open; DECLARED: %s", name, declared))
    end),
    H.lazy(function()
      local t0, plan = H.frame, {}
      if spell then plan[1] = { who = TERRA, cmd = MAGIC, boost = 0, spell = spell, slot = 0 } end
      return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = 12600,
        giveUp = function() return done() or H.frame - t0 >= 12000 end })
    end),
  })
end
-- his fall, the Ultima he reaches for, its refusal and the message, in the order given; nobody hurt by it; the win
local function fizzled(name)
  return H.seqStep({
    H.driveUntil(function() return beaten() and not H.battleLoadStarted() end, 6000, {
      H.call(function() H.setPad((H.frame % 8 < 4) and { "a" } or {}) end),
    }, "magi " .. name .. ": the battle is over and he is beaten (switch $02DB)"),
    H.call(function()
      H.setPad({})
      local u, i = find("he casts", ULTIMA)
      H.assertEq(u ~= nil and count("he casts", ULTIMA), 1, "magi " .. name .. ": he reaches for Ultima once")
      local r, j = find("his cast is refused", nil, i)
      H.assertEq(r ~= nil, true, "magi " .. name .. ": his Ultima is refused (no MP to pay for it)")
      local m = find("message", NO_MP, j)
      H.assertEq(m ~= nil, true, "magi " .. name .. ": the refusal shows the message \"No MP!\"")
      local last = C.ev[#C.ev].party
      for k = 0, 3 do
        H.assertEq(m.party[k] >= u.party[k], true, string.format("magi %s: seat %d lost nothing between his reach for Ultima "
          .. "and the message (%d, then %d)", name, k, u.party[k], m.party[k]))
      end
      H.log(string.format("[magi] %s: the party at the end: %s", name, hpLine(last)))
      H.assertEq(C.fell, true, "magi " .. name .. ": he fell")
    end),
  })
end

-- The cap: 15 keys ended at 6,008 to 7,256 frames (build/attempts/wt/v058-bosses/magi/suite/); 25,000 is over 3x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 25000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control at the tower's top", 1),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.navTo(8, 8, { maxFrames = 3000, arrive = function() return H.battleLoadStarted() end }),
  H.driveUntil(standing, 6000, {
    H.call(function() H.setPad((H.dialogWaiting() and H.frame % 8 < 4) and { "a" } or {}) end),
  }, "his tile, and MagiMaster's battle up"),
  H.call(function()
    H.setPad({})
    H.log(string.format("[magi] battle key $%02X; his HP %d of %d, MP %d of %d", H.readByte(0xBE), H.readWord(HP + E),
      H.readWord(MAXHP + E), H.readWord(MP + E), H.readWord(MAXMP + E)))
    H.assertEq(H.readWord(MP + E), POOL, "his pool as the battle opens")
    H.assertEq(H.readByte(0x3C95 + E) & 1, 1, "his record's flag \"dies when MP runs out\" ($3C95 bit 0)")
    H.assertEq(msgText(NO_MP), "No MP!", "the refused cast's message reads")
    H.assertEq(seatOf(TERRA) ~= nil and H.knowsSpell(TERRA, OSMOSE) and H.knowsSpell(TERRA, DRAIN), true,
      "TERRA is seated with Osmose (Shiva) and Drain (gen_wor_tower's stones for him)")
    watch()
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  -- ---- paid: killed by HP, his Ultima lands ----
  case("paid", "his HP held at 1 until he falls (his own spells come back off the Wall Rings, and his wall may drink one), "
    .. "TERRA's HP 500 under her maximum (Drain takes no more than its caster lacks)", function()
    local t = seatOf(TERRA)
    setWord(HP + E, 1)
    C.hold = function() if H.readWord(HP + E) > 1 then setWord(HP + E, 1) end end
    setWord(HP + 2 * t, H.readWord(MAXHP + 2 * t) - 500)
  end, DRAIN, function()
    local u = find("he casts", ULTIMA)
    return u ~= nil and H.frame - u.f >= 500
  end),
  H.call(function()
    local u, i = find("he casts", ULTIMA)
    H.assertEq(u ~= nil, true, "magi paid: felled by HP, he casts Ultima")
    H.assertEq(find("his cast is refused", nil, i) == nil and find("message", NO_MP, i) == nil, true,
      "magi paid: it is not refused, and \"No MP!\" is not shown")
    H.assertEq(u.mp - H.readWord(MP + E), 80, "magi paid: it cost him 80 MP")
    local now = partyHp()
    H.log(string.format("[magi] paid: his Ultima took the party from %s to %s", hpLine(u.party), hpLine(now)))
    for k = 0, 3 do
      if u.party[k] > 0 then
        H.assertEq(now[k] < u.party[k], true, string.format("magi paid: seat %d lost HP to his Ultima", k))
      end
    end
  end),

  -- ---- drained: the last of his MP taken ----
  case("drained", "his MP held at 40 until TERRA casts (his own spells cost him 20 and more), TERRA's MP 200 under her "
    .. "maximum (Osmose takes no more than its caster lacks)", function()
    local t = seatOf(TERRA)
    setWord(MP + E, 40)
    C.hold = function() if find("a member casts", OSMOSE) == nil then setWord(MP + E, 40) end end
    setWord(MP + 2 * t, H.readWord(MAXMP + 2 * t) - 200)
  end, OSMOSE, function() return C.fell end),
  H.call(function()
    local o = find("a member casts", OSMOSE)
    local f = find("he falls")
    H.assertEq(o ~= nil and f ~= nil, true, "magi drained: he falls to TERRA's Osmose")
    H.assertEq(o.hp > 20000, true, string.format("magi drained: with most of his HP left (%d as she cast)", o.hp))
    H.assertEq(f.f - o.f <= 1 and f.mp, 0, "magi drained: he falls as the Osmose that takes the last of his MP is worked out")
  end),
  fizzled("drained"),

  -- ---- short: too little for his spell, and he stands ----
  case("short", "his MP 5", function() setWord(MP + E, 5) end, nil, function()
    local r = find("his cast is refused")
    return r ~= nil and H.frame - r.f >= 400
  end),
  H.call(function()
    local r, i = find("his cast is refused")
    H.assertEq(r ~= nil, true, "magi short: his spell is refused (5 MP pays for none)")
    H.assertEq(find("message", NO_MP, i) ~= nil, true, "magi short: the refusal shows \"No MP!\"")
    H.assertEq(C.fell, false, "magi short: he stands (5 MP is not none)")
    H.assertEq(H.readWord(MP + E), 5, "magi short: the refused spell took nothing from his pool")
  end),

  -- ---- spent: his own last spell emptied it ----
  case("spent", "his MP 0, with no drain", function() setWord(MP + E, 0) end, nil, function()
    return find("message", NO_MP) ~= nil
  end),
  H.call(function()
    local u = find("he casts")
    H.assertEq(u ~= nil and u.id, ULTIMA, "magi spent: on his next turn, at 0 MP, he reaches for Ultima and nothing else")
  end),
  fizzled("spent"),
  H.logStep("[magi] PASS: paid for, drained, short and spent"),
})
