-- @suite savestate=kolts_cave slow
-- battle_lrpick.lua -- from the A that picks a row, the boost is the one the
-- list showed (#555), whatever the row is aimed at.
--
-- A row aimed at the party slides the party's status window in before its target
-- select, 17 frames in which R and L used to move the boost and no row priced
-- it: R after A on Cure with 10 MP tried Cure 2, charged nothing and lost the
-- turn.
--
-- Three fights, the enemies stopped: the Kolts cave (TERRA's Cure and Fire,
-- EDGAR's Tool, an item), Esper Mountain (LOCKE's Bestow, a Lore at all allies)
-- and the Ancient Castle's cave (RELM's Makeup, a spell at all allies).  On each
-- row, with one point pending, from a snapshot of its open list:
--   RULE pick: R or L, then A, the battle loop not coming round until 1, 6, 12 or
--     20 frames after it (staged: Ot6Boost skipped); and A, then R or L 1, 2, 5,
--     10, 16 and 24 frames later, nothing staged: the points at the target
--     select, the price and the rows' names are the list's as A picked the row;
--   RULE back: B from that target select, and R on the first frame the list is
--     back: one point more (or the buzz, where the list refuses R);
--   RULE drawn: R on the list and A 0 to 8 frames later, while the rows are drawn
--     anew, then B: the list shows every row at the points there are.
-- Cure is played with 500 MP and with 10, which pays for Cure and not Cure 2.
-- SYNTHETIC (declared writes): BP held at 3, MP at the case's, HP kept up, the
-- monsters stopped, the points a case starts from, STRAGO's Big Guard and Pearl
-- Wind, RELM's Haste2, and the cpu's pc.
-- Mutants (configure.py): lrparty (a row is picked only at its target select) red
-- at RULE pick, lrrest (rows still to be drawn as A picks one never are) at RULE
-- drawn.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local mp = 500
local function st() return H.readByte(MSTATE) end
local function pend(s) return H.readByte(0x3E9D + s * 2) end
local function setPend(s, v) H.writeByte(0x3E9D + s * 2, v) end
local function keep()
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) ~= 0xFF then
      H.writeByte(0x3E9C + s * 2, 3); H.writeWord(0x3C08 + s * 2, mp)
      H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2))
    end
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)
    end
  end
end
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function hold(btn, n) for _ = 1, n do frame({ [btn] = true }) end end
local function press(btn) hold(btn, 4); idle(10) end
local blind = false
do
  local a, rts = H.sym("Ot6Boost"), nil
  for o = 0, 0x200 do if rts == nil and H.readRomByte((a & 0x3FFFFF) + o) == 0x60 then rts = o end end
  emu.addMemoryCallback(function() if blind then emu.setState({ ["cpu.pc"] = (a & 0xFFFF) + rts }) end end,
    emu.callbackType.exec, a, a)
end
local bad, seen = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  H.progress("lrpick case")
  local ok = got == want
  local line = string.format("RULE %s: %s: %s", r, what, tostring(got))
  if not ok then line = line .. string.format(", not %s", tostring(want)); bad[#bad + 1] = line end
  H.log("[lrpick] " .. (ok and "" or "WRONG ") .. line)
end
local function save()
  local req = H.requestSaveState()
  frame({}); frame({})
  H.assertEq(req.ok, true, "control: a snapshot")
  return req.blob
end
local function load(blob) blind = false; H.requestLoadState(blob); frame({}); frame({}) end
local function seatOf(c) for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) == c then return q end end end

local function bring(s, cmd, rest)
  local row
  for r = 0, 3 do if H.readByte(0x202E + s * 12 + r * 3) == cmd then row = r end end
  H.assertEq(row ~= nil, true, string.format("control: slot %d has the command $%02X", s, cmd))
  for _ = 1, 6000 do
    local x = st()
    if H.readByte(MENU) ~= 0 and x == rest and (H.readByte(ACTOR) & 3) == s then idle(16); return end
    if H.readByte(MENU) == 0 or x == 0x01 then frame({})
    elseif (H.readByte(ACTOR) & 3) ~= s then press(x == 0x05 and "x" or "b")
    elseif x == 0x05 then
      local c = H.readByte(0x890F + s) & 3
      press(c == row and "a" or c < row and "down" or "up")
    else press("b") end
  end
  error("the list never came up", 0)
end
-- each kind of list: its command, its browse state, the entry under the cursor, its columns, and an entry's id and targeting
local KIND = {
  magic = { 0x02, 0x0E, function(s) return (H.readByte(0x8913 + s) + H.readByte(0x891B + s)) * 2 + H.readByte(0x8917 + s) end, 2,
    function(s, i) local a = 0x208E + s * 0x13C + (1 + i) * 4 return H.readByte(a), H.readByte(a + 2) end, 54 },
  lore = { 0x0C, 0x1B, function(s) return H.readByte(0x891F + s) + H.readByte(0x8927 + s) end, 1,
    function(s, i) local a = 0x216A + s * 0x13C + i * 4 return H.readByte(a), H.readByte(a + 2) end, 24 },
  item = { 0x01, 0x0A, function(s) return H.readByte(0x8947 + s) + H.readByte(0x894F + s) end, 1,
    function(_, i) local a = 0x2686 + i * 5 return H.readByte(a), H.readByte(a + 2) end, 60 },
  kit = { 0, 0x30, function(s) return H.readByte(0x895F + s) + H.readByte(0x8967 + s) end, 1,
    function(_, i) return H.readByte(0x4005 + i * 3), H.readByte(0x4007 + i * 3) end, 8 },
}
-- BG3's list window as it stands: the text of its lines
local function window()
  local t = {}
  for _, l in ipairs(H.kitRows.shown()) do
    for c = 3, 20 do t[#t + 1] = string.format("%02X", emu.readWord((H.KIT_LINES[l + 1] + c) * 2, emu.memType.snesVideoRam) & 0xFF) end
  end
  return table.concat(t)
end
local function case(name, who, kind, find, o)
  o = o or {}
  local s = seatOf(who)
  H.assertEq(s ~= nil, true, name .. ": its owner is seated")
  local K = KIND[kind]
  mp = o.mp or 500
  bring(s, o.cmd or K[1], K[2])
  local at
  for i = K[6] - 1, 0, -1 do local id, aim = K[5](s, i); if id ~= 0xFF and find(id, aim) then at = i end end
  if at == nil then
    local t = {}
    for i = 0, K[6] - 1 do local id, aim = K[5](s, i); if id ~= 0xFF then t[#t + 1] = string.format("%02X/%02X", id, aim) end end
    H.log("[lrpick] the list (id/aim): " .. table.concat(t, " "))
  end
  H.assertEq(at ~= nil, true, "control: the list has " .. name)
  for _ = 1, 80 do
    local e = K[3](s)
    if e == at then break end
    if e // K[4] ~= at // K[4] then press(e < at and "down" or "up") else press(e < at and "right" or "left") end
  end
  H.assertEq(K[3](s), at, "control: the cursor on " .. name)
  local id, aim = K[5](s, at)
  setPend(s, o.from or 1)
  H.writeByte(0x7E0000 + (H.sym("OT6_RESTAGE") & 0xFFFF), 0x80)
  H.writeByte(0x3204 + s * 2, H.readByte(0x3204 + s * 2) | 0x80)         -- (and the list's prices, as a boost's end asks)
  idle(30)
  -- the points pressed for, not poked: L and R once, so names and prices are the engine's own
  if (o.from or 1) > 0 then press("l"); press("r") end
  idle(20)
  if kind == "item" then press("a") end         -- (Item's first A takes the row up, its second uses it)
  local p = pend(s)
  local need, win = H.kitSideNeed(), window()
  local blob = save()
  local path, party = {}, false
  -- run a case: pads by frame from the snapshot, the loop blind on [b0, b1)
  local function play(pads, b0, b1)
    load(blob)
    local n, last = 0, nil
    for f = 0, 70 do
      blind = b0 ~= nil and f >= b0 and f < b1
      local pad = {}
      for _, q in ipairs(pads) do if f >= q[2] and f < q[2] + q[3] then pad[q[1]] = true end end
      frame(pad)
      if st() == 0x41 or (st() == 0x01 and H.readByte(0x7BC3) == 0x41) then party = true end
    end
    blind = false
    local there = string.format("%02X %d", st(), pend(s))
    local shown = H.kitSideNeed()
    press("b")
    for _ = 1, 60 do if st() == K[2] then break end frame({}) end
    idle(24)
    return string.format("%s, then %d at %s%s", there, pend(s), tostring(H.kitSideNeed()), window() == win and "" or ", other rows")
  end
  local want = string.format("38 %d, then %d at %s", p, p, tostring(need))
  local out = {}
  for _, b in ipairs({ "r", "l" }) do
    H.progress("lrpick side")
    for _, late in ipairs({ 1, 6, 12, 20 }) do
      local r = play({ { b, 2, 2 }, { "a", 5, 3 } }, 2, 6 + late)
      if r ~= want then out[#out + 1] = string.format("%s, A, the loop %d later: %s", b:upper(), late, r) end
    end
    for _, gap in ipairs({ 1, 2, 5, 10, 16, 24 }) do
      local r = play({ { "a", 2, gap < 3 and gap or 3 }, { b, 2 + gap, 3 } })
      if r ~= want then out[#out + 1] = string.format("A, %s %d later: %s", b:upper(), gap, r) end
    end
  end
  rule("pick", #out == 0 and want or table.concat(out, " | "), want, string.format("%s ($%02X, aim $%02X%s), %d pending, %d MP",
    name, id, aim, party and ", through the party's window" or "", p, mp))
  if o.party ~= nil then H.assertEq(party, o.party, "control: " .. name .. (o.party and " goes" or " does not go") .. " through the party's window") end
  -- what R does on the list itself, and on its first frame back
  load(blob); hold("r", 3); idle(30)
  local r0 = pend(s)
  load(blob); hold("a", 3); idle(60); hold("b", 3)
  for _ = 1, 80 do if st() == K[2] then break end frame({}) end
  H.assertEq(st(), K[2], "control: back on the list")
  hold("r", 3); idle(30)
  rule("back", pend(s), r0, name .. ": R on the list's first frame after B")
  -- R taken, and A while the rows are drawn anew
  if r0 > p and o.drawn ~= false then
    load(blob); hold("r", 3); idle(40)
    local win1, need1 = window(), H.kitSideNeed()
    local wrong = {}
    for gap = 0, 8 do
      load(blob)
      for f = 0, gap + 2 do frame({ r = f < 2, a = f >= gap }) end
      idle(60); press("b")
      for _ = 1, 60 do if st() == K[2] then break end frame({}) end
      idle(30)
      -- taken before the A, or dropped with it: the list is the one for the points there are
      local w, n = win1, need1
      if pend(s) == p then w, n = win, need end
      if window() ~= w or H.kitSideNeed() ~= n then wrong[#wrong + 1] = string.format("%d (%d)", gap, pend(s)) end
    end
    rule("drawn", #wrong == 0 and "all" or "not " .. table.concat(wrong, ", "), "all", name .. ": R, A 0 to 8 frames after it, B: the rows at "
      .. "the points there are")
  end
  load(blob)
  mp = 500
end
local function is(id) return function(i) return i == id end end
local ALLIES = function(_, aim) return (aim & 0x40) == 0 and (aim & 0x0C) >= 0x08 end   -- a group or a side, not the enemy's
local function ready()
  for _ = 1, 6000 do if H.readByte(MENU) ~= 0 and st() == 0x05 then break end frame({}) end
  idle(60)
end
local function kolts()
  ready()
  case("Cure", 0x00, "magic", is(0x2D), { party = true, from = 0 })
  case("Cure with 10 MP", 0x00, "magic", is(0x2D), { party = true, from = 0, mp = 10 })
  case("Fire", 0x00, "magic", is(0x00), { party = false })
  case("an item for the party", 0x00, "item", function(id, aim) return id >= 0xE7 and id <= 0xEA end, { party = true })
  case("a Tool", 0x04, "kit", function() return true end, { cmd = 0x09, party = false })
end
local function mountain()
  ready()
  case("Bestow", 0x01, "kit", is(0x58), { cmd = 0x05 })
  case("a Lore at the party", 0x07, "lore", ALLIES, { drawn = false })
end
local function ancient()
  ready()
  case("Makeup", 0x08, "kit", is(0xE9), { cmd = 0x0D })
  case("Haste2, at all allies", 0x08, "magic", is(0x27))
  -- a Magic window whose last two lines hold a spell that boosts into another's name, for RULE drawn
  local head, tbl = {}, H.sym("Ot6FoldTbl") & 0x3FFFFF
  for f = 0, 7 do head[H.readRomByte(tbl + 3 * f)] = true end
  local who, id0
  for q = 0, 3 do
    for i = 4, 7 do
      local id = KIND.magic[5](q, i)
      if who == nil and id ~= 0xFF and head[id] then who, id0 = H.readByte(0x3ED8 + q * 2), id end
    end
  end
  H.assertEq(who ~= nil, true, "a member's Magic list has a boosted name on its third or fourth line")
  case(string.format("spell $%02X, low in the window", id0), who, "magic", is(id0))
end
local function drive(fn, tag)
  local co
  return H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 400000, {
    H.call(function()
      co = co or coroutine.create(fn)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, tag)
end
local steps = { H.waitFrames(20) }
for _, f in ipairs({ { "build/states/kolts_cave.mss.lua", kolts }, { "build/states/wob_esper_mtn_hunt.mss.lua", mountain },
    { "build/states/wor_ancient_hunt.mss.lua", ancient } }) do
  steps[#steps + 1] = H.loadState(f[1])
  steps[#steps + 1] = H.waitFrames(30)
  if f[2] == mountain then
    steps[#steps + 1] = H.call(function()            -- STRAGO knows Big Guard and Pearl Wind, at all allies
      H.writeByte(0x1D29, H.readByte(0x1D29) | 0x40); H.writeByte(0x1D2A, H.readByte(0x1D2A) | 0x01)
    end)
  end
  if f[2] == ancient then
    steps[#steps + 1] = H.call(function() H.writeByte(0x1A6E + 54 * 0x08 + 0x27, 0xFF) end)   -- RELM knows Haste2
  end
  steps[#steps + 1] = H.paceToEncounter(f[1], 0)
  steps[#steps + 1] = drive(f[2], f[1])
end
steps[#steps + 1] = H.release()
steps[#steps + 1] = H.call(function()
  H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("a picked row keeps its boost (%d wrong)", #bad))
  H.assertEq(seen.pick, 10, "control: the cases played for RULE pick")
  H.assertEq(seen.back, 10, "control: the cases played for RULE back")
  H.assertEq((seen.drawn or 0) >= 3, true, "control: lists drawn anew for RULE drawn")
end)
H.run({ maxFrames = 900000 }, steps)
