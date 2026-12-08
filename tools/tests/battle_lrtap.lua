-- @suite savestate=kolts_cave slow
-- battle_lrtap.lua -- a tap of R or L counts once, however short and however
-- busy the battle (the v0.58 audit of the opening).
--
-- The battle loop, which moves the points, comes round every 9 to 18 frames
-- while somebody acts.  It used to look for presses itself, so a tap that began
-- and ended between two of its passes was lost.  They are found in the nmi now
-- (Ot6LrFrames), as the Control Pad's are, and wait for the loop in order.
--
-- Two fights: the game's first (battle_entry) and one in the Kolts cave (and, for
-- SETZER's and CELES's lists, one in Darill's Tomb).  With
-- a command window open, the first enemy action that leaves the loop a gap of
-- GAP frames is replayed from a snapshot of the machine at its start, once for
-- each case.  The pad is real; the points are OT6_BOOST_REVEALED.
--   RULE tap: R and L down 2, 3, 4, 5, 6 and 8 frames, from 21 starting frames
--     in a row around the gap's, and 2, 4 and 8 in a gap of 18 (staged): each is
--     one point, no more;
--   RULE two: inside the gap, R twice, L twice, R then L and L then R, from 0,
--     1 and 3 points: what those presses make in that order;
--   RULE hand: R, then X to the next window, inside the gap: the point is his
--     who was asked, and the next has none;
--   RULE pick: a press on a list and A on the row inside the gap: the boost is
--     the one the list showed as the row was picked (#555), there and after B: R
--     and L on a Tool, R on Fire, R on Coin Toss with a purse for one toss, and L
--     on Jackpot and Break Blade at three points;
--   RULE before: R on the command window and A inside the gap, so that it is
--     taken as or after the list opens: one point, whatever the Tool costs with
--     it, and the list shows it (the Tool's price, Fire as Fire 2);
--   RULE aim: R tapped at that Tool's target select inside the gap: nothing;
--   RULE late: the loop has not come round (staged: Ot6Boost skipped) when the
--     action is confirmed, or the window is taken away: the tap is gone;
--   RULE shut: R tapped with no window up, or while the battle is paused:
--     nothing, then or after; tapped just before the pause: one point;
--   RULE fresh: presses left in memory by another battle are not this one's.
-- SYNTHETIC (declared writes): BP held at 3 and MP at 500 (RULE before: also the
-- Tool's raised price less one), the purse (RULE pick), HP of both sides kept up, the party immune to every status (an
-- Osteosaur made SETZER a Zombie with its first action in v0.58's replay, and his list never came again,
-- build/attempts/wt/v058-rc/repairs/lrtap_zombie.log), the points a case starts
-- from, battle time kept running under an open list, the menu queue byte of a
-- window taken away, the queue's bytes before the battle (RULE fresh), and the
-- cpu's pc (Ot6Boost skipped).
-- Mutants (configure.py), each red at its own rule: lrlatch (no press is kept) at
-- RULE tap, lrsingle (one is) at RULE two, lrlate (a committed action's press
-- counts) at RULE late, lrpause (the pause is not asked) at RULE shut, lrpick (a
-- press waiting as a row is picked counts) at RULE pick, lrcmd (one from the
-- command window is priced by the list's row) and lrstage (the list keeps the
-- rows it drew first) at RULE before.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local EDGAR, TOOLS = 0x04, 0x09
local GAP = 8
local mp = 500
local function st() return H.readByte(MSTATE) end
local function pend(s) return H.readByte(0x3E9D + s * 2) end
local function setPend(s, v) H.writeByte(0x3E9D + s * 2, v) end
local function keep()
  H.writeByte(0x3A8F, 0)                                                    -- battle time runs under a list
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) ~= 0xFF then
      H.writeByte(0x3E9C + s * 2, 3); H.writeWord(0x3C08 + s * 2, mp)
      H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2))
      H.writeWord(0x331C + s * 2, 0); H.writeWord(0x3330 + s * 2, 0)        -- no status lands
    end
  end
  for m = 0, 5 do if H.readWord(0x3BFC + m * 2) > 0 then H.writeWord(0x3BFC + m * 2, 9999) end end
end
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function hold(btn, n) for _ = 1, n do frame({ [btn] = true }) end end
local function press(btn) hold(btn, 4); idle(10) end

-- the loop's passes, and an enemy's action beginning
local pass, enemy, blind, body = {}, nil, false, 0
do
  local a, rts = H.sym("Ot6Boost"), nil
  for o = 0, 0x200 do if rts == nil and H.readRomByte((a & 0x3FFFFF) + o) == 0x60 then rts = o end end
  emu.addMemoryCallback(function()
    pass[#pass + 1] = H.frame
    if blind then emu.setState({ ["cpu.pc"] = (a & 0xFFFF) + rts }) end
  end, emu.callbackType.exec, a, a)
  emu.addMemoryCallback(function() body = body + 1 end, emu.callbackType.exec, a + 3, a + 3)
  local x = H.sym("ExecCmd@battle_code")
  emu.addMemoryCallback(function()
    local e = emu.getState()["cpu.x"] & 0xFF
    if e >= 8 and e < 20 then enemy = H.frame end
  end, emu.callbackType.exec, x, x)
end

local bad, seen = {}, {}
local function rule(r, got, want, what)
  H.progress("lrtap case")          -- (each case replays one action: the harness sees no new one)
  seen[r] = (seen[r] or 0) + 1
  local ok = got == want
  local line = string.format("RULE %s: %s: %s", r, what, tostring(got))
  if not ok then line = line .. string.format(", not %s", tostring(want)); bad[#bad + 1] = line end
  H.log("[lrtap] " .. (ok and "" or "WRONG ") .. line)
end

local function save()
  local req = H.requestSaveState()
  frame({}); frame({})
  H.assertEq(req.ok, true, "control: a snapshot")
  return req.blob
end
local function load(blob)
  local req = H.requestLoadState(blob)
  frame({}); frame({})
  H.assertEq(req.fired and req.ok ~= false, true, "control: the snapshot back")
end
-- the next enemy action whose passes leave a gap of GAP frames, with ready() holding: a snapshot at its start and the
-- gap's first frame, counted from the snapshot's load
local function busy(ready, what)
  for _ = 1, 40 do
    enemy = nil
    for _ = 1, 4000 do
      if enemy ~= nil and ready() then break end
      if enemy ~= nil then enemy = nil end
      frame({})
    end
    H.assertEq(enemy ~= nil, true, "control: an enemy acts " .. what)
    local blob = save()
    load(blob)
    pass = {}
    local f0 = H.frame
    local open = true
    for _ = 1, 150 do frame({}); open = open and ready() end
    local best, at, last = 0, nil, f0
    for _, f in ipairs(pass) do
      if f - last > best and last - f0 >= 12 and last - f0 < 100 then best, at = f - last, last - f0 end
      last = f
    end
    H.log(string.format("[lrtap] %s: an enemy's action, the loop's longest gap %d frames, from %s (window open throughout: %s)",
      what, best, tostring(at), tostring(open)))
    if open and best >= GAP then return blob, at, best end
  end
  error("no enemy action was busy enough: " .. what, 0)
end

local function part(tag)
  -- no window yet: taps of R, none of them down as it opens
  H.writeByte(0x3A8F, 0)
  local s
  for k = 1, 6000 do
    if H.readByte(MENU) ~= 0 then break end
    local safe = H.readByte(0x4001) == 0xFF and H.readByte(0x4002) == 0xFF and H.readByte(0x4003) == 0xFF
      and H.readByte(0x4004) == 0xFF
    frame(safe and k % 6 < 2 and { r = true } or {})
  end
  for _ = 1, 600 do if st() == 0x05 then break end frame({}) end
  idle(20)
  s = H.readByte(ACTOR) & 3
  local sum = 0
  for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) ~= 0xFF then sum = sum + pend(q) end end
  rule("shut", sum, 0, tag .. ": R tapped before the first window, the points pending in it")
  rule("fresh", sum, 0, tag .. ": the presses left in memory before the battle")
  local function cmd() return H.readByte(MENU) ~= 0 and st() == 0x05 and (H.readByte(ACTOR) & 3) == s end
  local blob, at, gap = busy(cmd, tag .. ", the command window open")
  -- the tap grid
  for _, btn in ipairs({ "r", "l" }) do
    for _, n in ipairs({ 2, 3, 4, 5, 6, 8 }) do
      local row = {}
      for o = -10, 10 do
        load(blob)
        local p0 = btn == "r" and 0 or 3
        setPend(s, p0)
        idle(at + o); hold(btn, n); idle(30)
        local d = math.abs(pend(s) - p0)
        row[#row + 1] = d == 1 and "." or d == 0 and "X" or tostring(d)
      end
      rule("tap", table.concat(row), string.rep(".", 21), string.format("%s, gap %d: %s down %d frames", tag, gap, btn:upper(), n))
    end
  end
  -- a gap of 18 frames, the longest seen in play (staged: the loop's passes skipped), and a tap on each frame of it
  for _, btn in ipairs({ "r", "l" }) do
    for _, n in ipairs({ 2, 4, 8 }) do
      local row = {}
      for o = -2, 18 do
        load(blob)
        local p0 = btn == "r" and 0 or 3
        setPend(s, p0)
        for f = 0, at + 60 do
          blind = f >= at and f < at + 18
          frame(f >= at + o and f < at + o + n and { [btn] = true } or {})
        end
        local d = math.abs(pend(s) - p0)
        row[#row + 1] = d == 1 and "." or d == 0 and "X" or tostring(d)
      end
      rule("tap", table.concat(row), string.rep(".", 21), string.format("%s, gap 18: %s down %d frames", tag, btn:upper(), n))
    end
  end
  -- two inside the gap: down 2, up 1, down 2, from the gap's first frame
  local function after(p, b) return b == "r" and math.min(p + 1, 3) or math.max(p - 1, 0) end
  for _, two in ipairs({ { "r", "r" }, { "l", "l" }, { "r", "l" }, { "l", "r" } }) do
    for _, p in ipairs({ 0, 1, 3 }) do
      load(blob)
      setPend(s, p)
      idle(at + 1); hold(two[1], 2); idle(1); hold(two[2], 2); idle(30)
      rule("two", pend(s), after(after(p, two[1]), two[2]), string.format("%s: %s then %s in the gap, from %d", tag,
        two[1]:upper(), two[2]:upper(), p))
    end
  end
  -- R and X in the gap
  do
    load(blob)
    setPend(s, 0)
    local others = 0
    for q = 0, 3 do if q ~= s and H.readByte(0x4001 + q) ~= 0xFF then others = others + 1 end end
    idle(at + 1); hold("r", 2); hold("x", 3)
    for _ = 1, 200 do if H.readByte(MENU) ~= 0 and st() == 0x05 and (H.readByte(ACTOR) & 3) ~= s then break end frame({}) end
    idle(30)
    local a = H.readByte(ACTOR) & 3
    rule("hand", string.format("%d, %d", pend(s), a ~= s and pend(a) or 0), "1, 0", string.format("%s: R then X in the gap, "
      .. "his points and the next window's (%d other(s) waiting, slot %d's is up)", tag, others, a))
  end
  -- paused: a tap in it, and one just before it
  do
    load(blob)
    setPend(s, 0)
    idle(at); hold("start", 4); idle(12)
    local paused = H.readByte(0x62AB)
    hold("r", 4); idle(8); hold("start", 4); idle(40)
    rule("shut", string.format("paused %d, %d", paused, pend(s)), "paused 1, 0", tag .. ": R tapped while paused")
    load(blob)
    setPend(s, 0)
    idle(at + 1); hold("r", 2); frame({}); hold("start", 4); idle(12)
    paused = H.readByte(0x62AB)
    hold("start", 4); idle(40)
    rule("shut", string.format("paused %d, %d", paused, pend(s)), "paused 1, 1", tag .. ": R tapped in the gap, then Start")
  end
  -- the loop not come round when the tap's action is confirmed, or its window taken away
  do
    load(blob)
    setPend(s, 0)
    blind = true
    local b0 = body
    hold("r", 3); idle(4)
    for k = 1, 400 do
      if H.readByte(0x32CC + s * 2) ~= 0xFF then break end
      frame(k % 12 < 4 and { a = true } or {})
    end
    H.assertEq(H.readByte(0x32CC + s * 2) ~= 0xFF and body == b0, true, "control: confirmed, the loop's pass never made")
    local most = 0
    blind = false
    for _ = 1, 60 do frame({}); for q = 0, 3 do most = math.max(most, H.readByte(0x3ED8 + q * 2) ~= 0xFF and pend(q) or 0) end end
    rule("late", most, 0, tag .. ": R tapped, the action confirmed, then the loop: the most points anyone had")
    load(blob)
    setPend(s, 0)
    blind = true
    hold("r", 3); idle(2)
    H.writeByte(0x4001 + s, 0xFF)
    for _ = 1, 200 do if H.readByte(MENU) == 0 or (H.readByte(ACTOR) & 3) ~= s then break end frame({}) end
    blind = false
    most = 0
    for _ = 1, 60 do frame({}); for q = 0, 3 do most = math.max(most, H.readByte(0x3ED8 + q * 2) ~= 0xFF and pend(q) or 0) end end
    rule("late", most, 0, tag .. ": R tapped, the window taken away, then the loop: the most points anyone had")
  end
  load(blob)
end

local function seatOf(c) for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) == c then return q end end end
-- bring up slot s's command window (cmd nil) or the list of its command
local function bring(s, cmd, rest)
  local row
  for r = 0, 3 do if H.readByte(0x202E + s * 12 + r * 3) == cmd then row = r end end
  H.assertEq(s ~= nil and (cmd == nil or row ~= nil), true, string.format("control: slot %s has the command", tostring(s)))
  local function up(x) return H.readByte(MENU) ~= 0 and st() == x and (H.readByte(ACTOR) & 3) == s end
  for _ = 1, 4000 do
    local x = st()
    if up(rest) then break end
    if H.readByte(MENU) == 0 or x == 0x01 then frame({})
    elseif (H.readByte(ACTOR) & 3) ~= s then press(x == 0x05 and "x" or "b")
    elseif x == 0x05 then
      local c = H.readByte(0x890F + s) & 3
      press(c == row and "a" or c < row and "down" or "up")
    else press("b") end
  end
  H.assertEq(up(rest), true, "control: the window is up")
  idle(16)
  return row, function() return up(rest) end
end
local function kitId(s) return H.readByte(0x4005 + (H.readByte(0x895F + s) + H.readByte(0x8967 + s)) * 3) end
local function kitTo(s, id)
  for _ = 1, 12 do
    if kitId(s) == id then idle(6); return end
    local at
    for k = 0, 7 do if H.readByte(0x4005 + k * 3) == id then at = k end end
    H.assertEq(at ~= nil, true, string.format("control: the list has $%02X", id))
    press(H.readByte(0x895F + s) + H.readByte(0x8967 + s) < at and "down" or "up")
  end
  error("the row was not reached", 0)
end
-- btn and then A inside the gap of the next busy enemy action, p points pending: at the target select, and back on the list
local function pick(s, ready, btn, p, what)
  setPend(s, p)
  H.writeByte(H.sym("OT6_RESTAGE") & 0xFFFF | 0x7E0000, 0x80)         -- the rows drawn at those points
  idle(16)
  local need = H.kitSideNeed()
  local blob, at = busy(ready, what)
  load(blob)
  idle(at + 1); hold(btn, 2); hold("a", 3)
  for _ = 1, 60 do if st() == 0x38 then break end frame({}) end
  local there = st()
  idle(30)
  local q = pend(s)
  press("b"); idle(30)
  rule("pick", string.format("state %02X, %d, then %d at %s", there, q, pend(s), tostring(H.kitSideNeed())),
    string.format("state 38, %d, then %d at %s", p, p, tostring(need)), string.format("%s then A, %s, from %d", btn:upper(), what, p))
end
-- the text of Magic cell i in the window
local function magicName(cell)
  local row, col = cell // 2, cell % 2
  local line = H.kitRows.shown()[row + 1]
  local t = {}
  for c = 0, 6 do t[#t + 1] = string.format("%02X", emu.readWord((H.KIT_LINES[line + 1] + 3 + col * 9 + c) * 2,
    emu.memType.snesVideoRam) & 0xFF) end
  return table.concat(t)
end
-- the spell's name as the window draws it, its element's icon in the dot's place (#591)
local function romName(id)
  local a, t = (H.sym("MagicName") & 0x3FFFFF) + id * 7, {}
  for k = 0, 6 do t[#t + 1] = H.readRomByte(a + k) end
  t = H.elem.name(t, H.elem.attack(id), "dot")
  for k = 1, 7 do t[k] = string.format("%02X", t[k]) end
  return table.concat(t, "", 1, 7)
end
local function fireCell(s)
  for i = 0, 7 do if H.readByte(0x208E + s * 0x13C + (1 + i) * 4) == 0x00 then return i end end
end

local function lists()
  local e, t = seatOf(EDGAR), seatOf(0x00)
  local _, tools = bring(e, TOOLS, 0x30)
  local tool = kitId(e)
  local base = H.abilityCost(tool)
  local dear = H.toolPrice(e, base, 1, tool)
  H.log(string.format("[lrtap] the Tool $%02X: %d MP, %d with a point", tool, base, dear))
  pick(e, tools, "r", 0, "a Tool")
  pick(e, tools, "l", 2, "a Tool")
  -- R at the Tool's target select, then B
  setPend(e, 0)
  press("a")
  H.assertEq(st(), 0x38, "control: the Tool's target select")
  local b2, at2 = busy(function() return H.readByte(MENU) ~= 0 and st() == 0x38 and (H.readByte(ACTOR) & 3) == e end,
    "the Tool's target select open")
  load(b2)
  setPend(e, 0)
  idle(at2 + 1); hold("r", 2); hold("b", 3); idle(40)
  rule("aim", string.format("%d, state %02X", pend(e), st()), "0, state 30", "R then B at the Tool's target select in the gap")
  -- Fire
  local _, magic = bring(t, 0x02, 0x0E)
  local cell = fireCell(t)
  H.assertEq(cell ~= nil, true, "TERRA's first four rows hold Fire")
  for _ = 1, 10 do
    local c = (H.readByte(0x8913 + t) + H.readByte(0x891B + t)) * 2 + H.readByte(0x8917 + t)
    if c == cell then break end
    press(c // 2 < cell // 2 and "down" or c // 2 > cell // 2 and "up" or c < cell and "right" or "left")
  end
  pick(t, magic, "r", 0, "Fire")
  -- from the command window, the A some frames after R, so that the list is at each stage of its opening
  for _, c in ipairs({ { e, TOOLS, 0x30, 500 }, { e, TOOLS, 0x30, dear - 1 }, { t, 0x02, 0x0E, 500 } }) do
    local s = c[1]
    local row, up = bring(s, nil, 0x05)
    for r = 0, 3 do if H.readByte(0x202E + s * 12 + r * 3) == c[2] then row = r end end
    for _ = 1, 6 do local k = H.readByte(0x890F + s) & 3; if k == row then break end press(k < row and "down" or "up") end
    mp = c[4]
    setPend(s, 0)
    local blob, at = busy(up, "the command window open")
    local out, want = {}, {}
    for o = -6, 8, 2 do
      load(blob)
      setPend(s, 0)
      idle(at + o); hold("r", 2); hold("a", 3)
      for _ = 1, 120 do if st() == c[3] then break end frame({}) end
      idle(30)
      local shown = c[2] == TOOLS and tostring(H.kitSideNeed()) or (magicName(cell) == romName(0x05) and "Fire 2"
        or magicName(cell) == romName(0x00) and "Fire" or magicName(cell))
      out[#out + 1] = string.format("%d %s", pend(s), shown)
      want[#want + 1] = string.format("1 %s", c[2] == TOOLS and tostring(dear) or "Fire 2")
    end
    -- and the loop not come round until the list is up (staged)
    load(blob)
    setPend(s, 0)
    idle(at); blind = true; hold("r", 2); hold("a", 3)
    for _ = 1, 400 do if st() == c[3] then break end frame({}) end
    local upAt = st()
    idle(6)
    blind = false
    idle(40)
    out[#out + 1] = string.format("late: %02X, %d %s", upAt, pend(s), c[2] == TOOLS and tostring(H.kitSideNeed())
      or magicName(cell) == romName(0x05) and "Fire 2" or "Fire")
    want[#want + 1] = string.format("late: %02X, 1 %s", c[3], c[2] == TOOLS and tostring(dear) or "Fire 2")
    rule("before", table.concat(out, ", "), table.concat(want, ", "), string.format("R then A on %s, with %d MP: the points and "
      .. "what the list shows", c[2] == TOOLS and "Tools" or "Magic", mp))
    mp = 500
  end
end

-- SETZER's and CELES's
local function ultimates()
  for _ = 1, 4000 do if H.readByte(MENU) ~= 0 and st() == 0x05 then break end frame({}) end
  local z, c = seatOf(0x09), seatOf(0x06)
  local function purse(v) H.writeWord(0x1860, v % 0x10000); H.writeByte(0x1862, v // 0x10000) end
  local _, up = bring(z, 0x0F, 0x30)
  kitTo(z, 0x59)
  purse(H.readByte(0x3B18 + z * 2) * 30)
  pick(z, up, "r", 0, "Coin Toss, a purse for one toss")
  kitTo(z, 0x5B)
  pick(z, up, "l", 3, "Jackpot")
  local _, up2 = bring(c, 0x0B, 0x30)
  kitTo(c, 0xD9)
  pick(c, up2, "l", 3, "Break Blade")
end

-- presses of R left over for every slot, as a battle that ended with them unread would leave them
local function leftovers()
  for o, n in pairs({ [0] = "OT6_LRTAIL", [4] = "OT6_LRHEAD" }) do
    local ok, a = pcall(function() return H.sym(n) end)
    if ok then H.writeByte(0x7E0000 + (a & 0xFFFF), o) end
  end
  local ok, q = pcall(function() return H.sym("OT6_LRQ") end)
  if ok then for k = 0, 3 do H.writeByte(0x7E0000 + (q & 0xFFFF) + k, 0x10 + k) end end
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
H.run({ maxFrames = 900000 }, {
  H.waitFrames(20),
  H.loadState("build/states/battle_entry.mss.lua"),
  H.waitFrames(10),
  H.call(leftovers),
  H.enterEncounter(),
  drive(function() part("the first fight") end, "the first fight"),
  H.loadState("build/states/kolts_cave.mss.lua"),
  H.waitFrames(30),
  H.call(leftovers),
  H.paceToEncounter("kolts", 0),
  drive(function() part("the Kolts cave"); lists() end, "the Kolts cave"),
  H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("tomb", 0),
  drive(ultimates, "Darill's Tomb"),
  H.release(),
  H.call(function()
    H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("every press counts once (%d wrong)", #bad))
    for r, n in pairs({ tap = 36, two = 24, hand = 2, shut = 6, late = 4, fresh = 2, pick = 6, before = 3, aim = 1 }) do
      H.assertEq(seen[r], n, "control: the cases played for RULE " .. r)
    end
  end),
})
