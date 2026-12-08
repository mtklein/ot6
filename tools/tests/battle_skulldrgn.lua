-- @suite savestate=skulldrgn_entry slow
-- battle_skulldrgn.lua -- the Skull Dragon lives on its MP, and says so (docs/design/bosses-wor.md block 27, wt/v058-bosses2).
--
-- What the ROM holds: vanilla's flag "dies when MP runs out" in its record (MonsterProp $151 +$12 bit 0, read by ApplyDmgMP), a pool
-- of 1,999 (+$0A, vanilla's, kept by lab), the line vanilla wrote for it and no script spoke ("Skull Dragon lives
-- on magic pwr!", battle dialogue $75) on its first turn, and one block of script for a pool its own last spell empties
-- (AIScript::_337's first).  Its bar of four beats, the fourth always Disaster, is vanilla's.
--
-- Boots skulldrgn_entry (gen_wor_kt_guardian: CYAN, SHADOW, SABIN and GOGO two tiles below it, map 354).  Nobody in the party takes MP on
-- the line, so the suite fetches Ramuh as a player does: Y to party 1, EDGAR takes a stone nobody wears, Y back, and SHADOW puts
-- Ramuh on (Rasp).  Then the talk (event battle 136), and from a snapshot at the battle's open (every staging DECLARED at its case;
-- the menus, the casts and everything it does are the game's):
--   record    its pool and flag as the battle loaded them.
--   bar       HP held: the line on its first turn, once in nine turns; Disaster on its fourth turn and its eighth, and on no other.
--   drained   its MP held at 40 until SHADOW casts, its HP left whole: his Rasp takes the 40, and it falls on that cast with its HP
--             whole; the battle is won and the dragon is gone from the map.
--   short     its MP 5, HP held: its Disaster is refused with "No MP!", and it stands.
--   spent     its MP 0 with no drain (what a spell of its own that takes the last of it leaves): it falls on its next turn, having done
--             nothing else; the battle is won.
-- Mutants: build/attempts/wt/v058-bosses2/skull/mutants.txt.  A mechanism test, not play.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/skulldrgn_entry.mss.lua"
local function setWord(a, v) H.writeWord(a, v) end      -- the suite's one declared writer

local SKULL, SHADOW, EDGAR, RAMUH = 0x151, 3, 4, 0
local MAGIC, LORE, RASP, DISASTER = 0x02, 0x0C, 0x1A, 0xD6
local LINE, NO_MP = 0x75, 0x28
local POOL = 1999               -- vanilla's, kept by lab (bosses-wor.md block 27)
local HP, MP, MAXMP = 0x3BF4, 0x3C08, 0x3C30
local SHOWN = 0x06B4            -- the dragon stands on the map (its event clears it once it is beaten)

local function slotOf()
  for s = 0, 5 do
    if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x57C0 + s * 2) == SKULL then return s end
  end
  return nil
end
local function ent() local s = slotOf(); return s and 8 + 2 * s end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function pos(ch) return (H.readByte(0x1850 + ch) >> 3) & 3 end
local function party() return string.format("%d %d %d %d", H.readWord(HP), H.readWord(HP + 2), H.readWord(HP + 4), H.readWord(HP + 6)) end

local E, C = nil, nil           -- its entity offset (kept: it is gone from the field when it falls); the case in play
local function ev(kind, id)
  if C == nil then return end
  local t = { kind = kind, id = id, f = H.frame, turn = C.turns, mp = H.readWord(MP + E), hp = H.readWord(HP + E), party = party() }
  C.ev[#C.ev + 1] = t
  H.log(string.format("[skull] %s f%d turn %d %s%s: its HP %d MP %d; party %s", C.name, H.frame, C.turns, kind,
    id and string.format(" $%02X", id) or "", t.hp, t.mp, t.party))
end
local function all(kind, id)
  local out = {}
  for _, e in ipairs(C.ev) do if e.kind == kind and (id == nil or e.id == id) then out[#out + 1] = e end end
  return out
end
local function watch()
  local d = H.sym("_dispatcher")
  emu.addMemoryCallback(function()
    if C == nil then return end
    local x, cmd, arg = emu.getState()["cpu.x"] & 0xFF, H.readByte(0xB5), H.readByte(0xB6)
    if x == E and H.readByte(0xB1) & 1 == 0 then
      if cmd == 0x21 then ev("speaks", arg)
      elseif cmd == MAGIC or cmd == LORE or cmd == 0x00 then ev("acts", arg) end
    elseif x < 8 and cmd == MAGIC then ev("a member casts", arg) end
  end, emu.callbackType.exec, d, d)
  local t = H.sym("ExecMonsterAction")
  emu.addMemoryCallback(function()
    if C and emu.getState()["cpu.x"] & 0xFF == E then C.turns = C.turns + 1 end
  end, emu.callbackType.exec, t, t)
  local show = H.sym("GetAttackMsgPtr")
  emu.addMemoryCallback(function()
    ev("message", H.readByte(H.readWord(0x76) + 1))
  end, emu.callbackType.exec, show, show)
  emu.addEventCallback(function()
    if C == nil or not H.battleActive() then return end
    if C.name == "bar" and not C.shot and #all("speaks", LINE) > 0 and H.frame - all("speaks", LINE)[1].f == 60 then
      C.shot = true
      H.screenshot("skull_line")
    end
    if C.hold and not C.fell then C.hold() end
    if not C.fell and H.readByte(0x3EE4 + E) & 0x80 ~= 0 then C.fell = true; ev("it falls") end
  end, emu.eventType.endFrame)
end
local function holdHp()
  setWord(HP + E, 30000)
  for i = 0, 3 do
    if H.readByte(0x3ED8 + 2 * i) ~= 0xFF and H.readWord(HP + 2 * i) > 0 then setWord(HP + 2 * i, 9999) end
  end
end

local S = {}
local function case(name, declared, stage, plan, done, max)
  return H.seqStep({
    H.call(function() C = nil end),
    H.fuseRestore(S, "skull " .. name),
    H.call(function()
      C = { name = name, ev = {}, turns = 0, fell = false }
      stage()
      H.log(string.format("[skull] case %s, from the battle's open; DECLARED: %s", name, declared))
    end),
    H.lazy(function()
      local t0 = H.frame
      return H.kitBattle(plan, { idle = "defend", care = false, maxFrames = max + 600,
        giveUp = function() return done() or H.frame - t0 >= max end })
    end),
  })
end
local function won(name)
  return H.seqStep({
    H.driveUntil(function() return sw(SHOWN) == 0 and not H.battleLoadStarted() and H.hasControl() end, 9000, {
      H.call(function() H.setPad((H.frame % 8 < 4) and { "a" } or {}) end),
    }, "skull " .. name .. ": the battle is won and the dragon is gone from the map ($06B4 clear)"),
    H.call(function() H.setPad({}); H.log("[skull] PASS " .. name) end),
  })
end

-- The cap: 14 keys ended at 12,058 to 14,010 frames (build/attempts/wt/v058-bosses2/skull/suite/); 45,000 is about 3x.
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 45000 }, {
  H.loadState(STATE),
  H.waitUntil(function() return H.hasControl() end, 600, "control below the Skull Dragon", 1),
  H.switchParty(1),
  H.lazy(function()
    H.assertEq(H.readByte(0x1600 + 37 * EDGAR + 0x1E), RAMUH, "EDGAR wears Ramuh (the line's stones)")
    local spare = nil
    for e = 1, 26 do
      local free = (H.readByte(0x1A69 + (e >> 3)) >> (e & 7)) & 1 == 1
      for c = 0, 13 do if H.readByte(0x1600 + 37 * c + 0x1E) == e then free = false end end
      if free then spare = spare or e end
    end
    H.assertEq(spare ~= nil, true, "the party owns a stone nobody wears")
    return H.equipEsper(function() return pos(EDGAR) end, spare, { tag = "another stone for EDGAR" })
  end),
  H.switchParty(3),
  H.equipEsper(function() return pos(SHADOW) end, RAMUH, { tag = "Ramuh for SHADOW" }),
  H.call(function() H.assertEq(H.knowsSpell(SHADOW, RASP), true, "SHADOW has Rasp from Ramuh") end),
  -- @@idle (a grid's idle frames go here: they move the game clock, and so the battle's key)
  H.lazy(function()
    local o = nil
    for ob = 0x10, 0x3F do if H.objX(ob) == 82 and H.objY(ob) == 33 then o = o or ob end end
    H.assertEq(o ~= nil, true, "the Skull Dragon stands on 354 (82,33)")
    return H.fuseEngage(function() return H.talkToObj(o, "the Skull Dragon", nil, function() return H.battleLoadStarted() end) end,
      SKULL, "the Skull Dragon")
  end),
  H.waitUntil(function() return H.battleActive() and slotOf() ~= nil end, 3000, "its battle up", 2),
  H.call(function()
    H.setPad({})
    E = ent()
    H.log(string.format("[skull] battle key $%02X; its HP %d, MP %d of %d", H.readByte(0xBE), H.readWord(HP + E), H.readWord(MP + E),
      H.readWord(MAXMP + E)))
    H.assertEq(H.readWord(MP + E), POOL, "skull record: its pool as the battle opens")
    H.assertEq(H.readByte(0x3C95 + E) & 1, 1, "skull record: the flag \"dies when MP runs out\" ($3C95 bit 0)")
    watch()
  end),
  H.fuseSnap(S),
  H.waitFrames(3),

  case("bar", "its HP held at 30,000 and the party's at 9,999", function() C.hold = holdHp end, {},
    function() return C.turns >= 10 end, 30000),
  H.call(function()
    H.assertEq(C.turns >= 10, true, "skull bar: nine of its turns were seen whole")
    local l = all("speaks", LINE)
    H.assertEq(#l, 1, "skull bar: \"Skull Dragon lives on magic pwr!\" came once")
    H.assertEq(l[1].turn, 1, "skull bar: on its first turn")
    local t = {}
    for _, e in ipairs(all("acts", DISASTER)) do if e.turn <= 9 then t[#t + 1] = e.turn end end
    H.assertEq(table.concat(t, " "), "4 8", "skull bar: Disaster on its fourth turn and its eighth, and on no other of nine")
    H.log("[skull] PASS bar")
  end),

  case("drained", "its MP held at 40 until SHADOW casts", function()
    setWord(MP + E, 40)
    C.hold = function() if #all("a member casts", RASP) == 0 then setWord(MP + E, 40) end end
  end, { { who = SHADOW, cmd = MAGIC, boost = 0, spell = RASP, slot = 0 } }, function() return C.fell end, 12000),
  H.call(function()
    local r, f = all("a member casts", RASP)[1], all("it falls")[1]
    H.assertEq(r ~= nil and f ~= nil, true, "skull drained: it falls to SHADOW's Rasp")
    H.assertEq(f.f - r.f <= 1 and f.mp, 0, "skull drained: as the Rasp that takes the last of its MP is worked out")
    H.assertEq(r.hp > 20000, true, string.format("skull drained: with most of its HP left (%d as he cast)", r.hp))
  end),
  won("drained"),

  case("short", "its MP 5, its HP held at 30,000 and the party's at 9,999", function() setWord(MP + E, 5); C.hold = holdHp end, {},
    function()
      local d = all("acts", DISASTER)[1]
      return d ~= nil and H.frame - d.f >= 400
    end, 20000),
  H.call(function()
    local d, m = all("acts", DISASTER)[1], nil
    H.assertEq(d ~= nil, true, "skull short: it reached for Disaster")
    for _, e in ipairs(all("message", NO_MP)) do if e.f >= d.f then m = m or e end end
    H.assertEq(m ~= nil, true, "skull short: \"No MP!\" was shown for it")
    H.assertEq(C.fell, false, "skull short: it stands (5 MP is not none)")
    H.assertEq(H.readWord(MP + E), 5, "skull short: the refused spells took nothing from its pool")
    H.log("[skull] PASS short")
  end),

  case("spent", "its MP 0, with no drain", function() setWord(MP + E, 0); C.p0 = party() end, {},
    function() return C.fell or C.turns >= 2 end, 12000),
  H.call(function()
    H.assertEq(C.fell and C.turns, 1, "skull spent: at 0 MP it falls on its next turn")
    H.assertEq(#all("acts") + #all("speaks"), 0, "skull spent: having done nothing else")
    H.assertEq(all("it falls")[1].party, C.p0, "skull spent: and nobody lost HP")
  end),
  won("spent"),
  H.logStep("[skull] PASS: the line and the bar, drained, short and spent"),
})
