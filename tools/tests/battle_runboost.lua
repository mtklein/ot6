-- @suite savestate=wor_tomb_b1_hunt_b1 slow
-- battle_runboost.lua -- L and R together run, and move no Boost Point (#589).
--
-- R raises a point and L takes one back; both held is the run.  A person's two
-- hands never land on one tick, and the run is often held before the window
-- opens.  Each way, the boost must stand as it did before the hands went down.
-- L or R alone acts as it does without this rule: on the tick it lands.
--
-- From wor_tomb_b1_hunt_b1 (EDGAR, SABIN, CELES, SETZER), one battle to each
-- of the two parts.  The pad is real; the boost is OT6_BOOST_REVEALED.
--   RULE run: with 0, 1, 2 and 3 points pending, both on one frame, and either
--     first by 1, 2, 3, 5, 8 and 20 frames; on the command window and in a
--     list (SETZER's, on Coin Toss): the points are what they were, while both
--     are held and after they are let go;
--   RULE open: both held from before the first window opens: no point raised;
--   RULE again: L let go and pressed again with R still down, and both pressed
--     after either was tapped: no point moved;
--   RULE other: R raised SETZER's point, his window gave way to another's (X)
--     with R still down, and L joins it: the points of both stand;
--   RULE alone: R alone raises one and L alone takes one back, each on the
--     tick the main loop first reads it, held or tapped; R tapped and L tapped
--     after it is one up and one down; R held 60 frames is one point.
-- SYNTHETIC (declared writes): every member's BP held at 3 and MP at 500, the
-- pending points a case starts from, the monsters' HP at 9,999 and their turns
-- stopped, and the run's difficulty at its highest, so the party is still there
-- for the next case.
-- Mutants (configure.py): runraise (a press that leaves both held acts as it
-- would alone) red at RULE open, runkeep (it does nothing, and the first one's
-- move stands) at RULE run.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local SETZER, SLOTCMD, COIN = 0x09, 0x0F, 0x59
local GAPS = { 0, 1, 2, 3, 5, 8, 20 }

local function keep()
  for s = 0, 3 do
    H.writeByte(0x3E9C + s * 2, 3); H.writeWord(0x3C08 + s * 2, 500)
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop
    end
  end
end
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function hold(pad, n) for _ = 1, n do frame(pad) end end
local function press(btn) hold({ [btn] = true }, 4); idle(12) end
local function st() return H.readByte(MSTATE) end
local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function pend(s) return H.readByte(0x3E9D + s * 2) end

local bad, seen = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  local line = string.format("RULE %s: %s: %s", r, what, tostring(got))
  if got ~= want then
    line = line .. string.format(", not %s", tostring(want))
    bad[#bad + 1] = line
  end
  H.log("[runboost] " .. (got ~= want and "WRONG " or "") .. line)
end

-- the main loop's reads of the pad (Ot6Boost's entry, with the window open):
-- the tick a press is first read on, and the boost's change counted from it
local ticks, reads = 0, {}
do
  local a = H.sym("Ot6Boost")
  emu.addMemoryCallback(function()
    ticks = ticks + 1
    reads[ticks] = H.readByte(0x0A) & 0x30
  end, emu.callbackType.exec, a, a)
end
-- the party never gets away: the run's difficulty at its highest and the counter at 0 as each member tries
do
  local a = H.sym("CheckRunAway")
  emu.addMemoryCallback(function()
    H.writeByte(0x3A3B, 0xFF)
    for s = 0, 3 do H.writeByte(0x3D70 + s * 2, 0) end
  end, emu.callbackType.exec, a, a)
end
local moved = {}
emu.addMemoryCallback(function(addr, v)
  if (addr - 0x7E3E9D) % 2 == 0 then moved[#moved + 1] = { slot = (addr - 0x7E3E9D) // 2, tick = ticks, v = v } end
end, emu.callbackType.write, 0x7E3E9D, 0x7E3EA3)

local function commandWindow(slot)
  for _ = 1, 20000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= 0x01 then
      if s ~= 0x05 then press("b")
      elseif (H.readByte(ACTOR) & 3) ~= slot then press("x")
      else idle(8); return end
    else frame({}) end
  end
  error("the command window never came up", 0)
end
local function coinRow(slot)
  local row
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == SLOTCMD then row = r end end
  for _ = 1, 200 do
    if st() == 0x05 then
      local cur = H.readByte(0x890F + slot) & 3
      press(cur == row and "a" or cur < row and "down" or "up")
    elseif st() == 0x30 then
      local e = H.readByte(0x895F + slot) + H.readByte(0x8967 + slot)
      if H.readByte(0x4005 + e * 3) == COIN then idle(8); return end
      press(H.readByte(0x4005 + e * 3) == 0x5C and "down" or "up")
    else frame({}) end
  end
  error("Coin Toss was never highlighted", 0)
end
local function stage(slot, p) H.writeByte(0x3E9D + slot * 2, p); idle(4) end

-- first down at once, the other `gap` frames later, both held, then let go one
-- after the other
local function chord(first, gap)
  local other = first == "l" and "r" or "l"
  hold({ [first] = true }, gap)
  hold({ l = true, r = true }, 14)
end
local function running(slot, where)
  for p = 0, 3 do
    for _, gap in ipairs(GAPS) do
      for _, first in ipairs(gap == 0 and { "l" } or { "l", "r" }) do
        stage(slot, p)
        chord(first, gap)
        local held = pend(slot)
        hold({ [first] = true }, 3)
        idle(10)
        rule("run", string.format("%d while held, %d after", held, pend(slot)), string.format("%d while held, %d after",
          p, p), string.format("%s, %d pending, %s", where, p, gap == 0 and "both at once"
          or string.format("%s first by %d frame(s)", first:upper(), gap)))
        H.assertEq(st() == 0x05 or st() == 0x30, true, "control: the window is still up")
      end
    end
  end
  stage(slot, 0)
end

-- one button alone: the change, and how many of the loop's reads it took
local function alone(slot, btn, n, p, want, what)
  stage(slot, p)
  moved = {}
  local t0 = ticks
  hold({ [btn] = true }, n)
  idle(10)
  local first
  for t = t0 + 1, ticks do if reads[t] ~= 0 and first == nil then first = t end end
  local at = {}
  -- what each read left (Ot6RaiseUnpaid prices the raised boost by storing it and putting it back)
  local now = p
  for i, m in ipairs(moved) do
    if m.slot == slot and (moved[i + 1] == nil or moved[i + 1].tick ~= m.tick) and m.v ~= now then
      now = m.v
      at[#at + 1] = string.format("%d on read %d", m.v, m.tick - first + 1)
    end
  end
  rule("alone", table.concat(at, ", "), want == p and "" or string.format("%d on read 1", want), what)
  H.assertEq(pend(slot), want, what .. ": the points pending")
end

local shots = {}
local function part1()
  -- both held since before any window opened
  local slot
  for _ = 1, 6000 do
    frame({ l = true, r = true })
    if H.readByte(MENU) ~= 0 and st() == 0x05 then slot = slot or (H.readByte(ACTOR) & 3); shots.n = (shots.n or 0) + 1 end
    if (shots.n or 0) >= 30 then break end
  end
  H.assertEq(slot ~= nil, true, "control: a window opened with L and R held")
  H.screenshot("runboost_open")
  local held = {}
  for s = 0, 3 do held[#held + 1] = pend(s) end
  idle(10)
  rule("open", table.concat(held, " "), "0 0 0 0", "the points pending with both held as the first window opens (slot "
    .. slot .. "'s)")
end
local function part2()
  local sz = seatOf(SETZER)
  H.assertEq(sz ~= nil, true, "SETZER is seated (gen_wor_tomb_b1_hunt's party)")
  commandWindow(sz)
  running(sz, "command window")
  for p = 0, 2 do alone(sz, "r", 4, p, p + 1, string.format("R tapped with %d pending", p)) end
  for p = 1, 3 do alone(sz, "l", 4, p, p - 1, string.format("L tapped with %d pending", p)) end
  alone(sz, "r", 60, 0, 1, "R held a second")
  alone(sz, "l", 60, 3, 2, "L held a second")
  alone(sz, "r", 4, 3, 3, "R at three points")
  alone(sz, "l", 4, 0, 0, "L at none")
  stage(sz, 1)
  hold({ r = true }, 4); hold({}, 2)
  local up = pend(sz)
  hold({ l = true }, 4); idle(10)
  rule("alone", string.format("%d, then %d", up, pend(sz)), "2, then 1", "R tapped, then L tapped, one pending")
  -- L let go and pressed again, R down throughout
  for p = 0, 3 do
    stage(sz, p)
    hold({ l = true, r = true }, 10); hold({ r = true }, 6); hold({ l = true, r = true }, 10); idle(10)
    rule("again", pend(sz), p, string.format("L pressed twice under R, %d pending", p))
  end
  -- an earlier tap, let go, is not the run's: both on one frame after it
  for _, btn in ipairs({ "l", "r" }) do
    stage(sz, 1)
    press(btn)
    local p = pend(sz)
    hold({ l = true, r = true }, 10); idle(10)
    rule("again", pend(sz), p, string.format("both at once after %s was tapped", btn:upper()))
  end
  -- R for SETZER, X to the next window with R still down, then L
  stage(sz, 0)
  hold({ r = true }, 6)
  H.assertEq(pend(sz), 1, "control: R raised SETZER's point")
  hold({ r = true, x = true }, 4)
  for _ = 1, 600 do
    if (H.readByte(ACTOR) & 3) ~= sz and st() == 0x05 then break end
    frame({ r = true })
  end
  local other = H.readByte(ACTOR) & 3
  H.assertEq(other ~= sz, true, "control: X gave the window to another")
  H.writeByte(0x3E9D + other * 2, 2)
  hold({ r = true }, 6); hold({ l = true, r = true }, 12); idle(10)
  rule("other", string.format("%d and %d", pend(sz), pend(other)), "1 and 2", "SETZER's point and the next window's")
  H.writeByte(0x3E9D + other * 2, 0)
  stage(sz, 0)
  commandWindow(sz)
  coinRow(sz)
  running(sz, "SETZER's list")
end

local function part(fn, tag)
  local co
  return {
    H.loadState("build/states/wor_tomb_b1_hunt_b1.mss.lua"),
    H.waitFrames(30),
    H.paceToEncounter(tag, 0),
    H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 100000, {
      H.call(function()
        co = co or coroutine.create(fn)
        local ok, pad = coroutine.resume(co)
        if not ok then error(pad, 0) end
        H.setPad(pad or {})
      end),
    }, tag),
    H.release(),
  }
end
local steps = { H.waitFrames(20) }
for _, p in ipairs({ { part1, "held as the window opens" }, { part2, "on an open window" } }) do
  for _, s in ipairs(part(p[1], p[2])) do steps[#steps + 1] = s end
end
steps[#steps + 1] = H.call(function()
  H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("the points stand through every run (%d wrong)", #bad))
  for r, n in pairs({ run = 2 * 4 * 13, open = 1, again = 6, other = 1, alone = 11 }) do
    H.assertEq(seen[r], n, "control: the cases played for RULE " .. r)
  end
end)
H.run({ maxFrames = 200000 }, steps)
