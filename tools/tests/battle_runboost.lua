-- @suite savestate=wor_tomb_b1_hunt_b1 slow
-- battle_runboost.lua -- L and R held together run and leave the Boost Points
-- as they were; every other press of them moves a point at once (#589).
--
-- R raises a point and L takes one back, each on the main loop's first read of
-- it, the other button down or not.  A pair that stays down FRAMES frames was a
-- run: the points go back to before its first press when the second came within
-- JOIN frames of it, else to before the second.  (Both times are the ROM's:
-- Ot6Boost, ot6_hud.asm, with their reasons.)
--
-- From wor_tomb_b1_hunt_b1 (EDGAR, SABIN, CELES, SETZER), one battle to each of
-- two parts, and from battle_entry, the game's first fight, TERRA and two
-- soldiers in Magitek armor.  The pad is real; the boost is OT6_BOOST_REVEALED.
--   RULE roll: one button rolled into the other, and one tapped with the other
--     kept down: every press counts.  Each row is the table v0.57's ROM gives;
--   RULE act: the second press of a pair acts on the read it lands on;
--   RULE run: 0-3 points pending, both on one frame and either first by 1, 2,
--     3, 5 and 8 frames: the points are back within FRAMES and 3 more frames of
--     both being down (both on one frame never move them), and stay after the
--     buttons are let go; on the command
--     window, in a list (SETZER's) and in the first fight's two windows;
--   RULE edge: let go one frame short of it, the pair was no run;
--   RULE long: the first down 12, 20 and 60 frames before the second: its point
--     stands, the second's goes back;
--   RULE open: both held from before the first window opens: no point moves;
--   RULE exit: a press at a list's target select or during the reels' spin
--     starts no pair: with L from there still down, R on the list raises, and
--     a run from there goes back to before that R;
--   RULE other: R raised SETZER's point, his window gave way to another's (X)
--     with R still down, and L joins it: the points of both stand;
--   RULE unseen: a pair let go and pressed again while the loop read nothing
--     (staged: its reads skipped) takes nothing back of the pair before;
--   RULE alone: R alone raises one and L alone takes one back on read 1, held
--     or tapped.
-- SYNTHETIC (declared writes): every member's BP held at 3 and MP at 500, the
-- pending points a case starts from, the monsters' HP at 9,999 and their turns
-- stopped, and the run's difficulty at its highest, so the party is still there
-- for the next case; for RULE unseen, Ot6Boost returns at once (the cpu's pc).
-- Mutants (configure.py), each red at its own rule: runraise (both on one read
-- act) at RULE run, runopen (both held as a window opens are a press) at RULE
-- open, runkeep (a pair is never a run) at RULE run, runsoon (a run after 5
-- frames) at RULE roll, runfar (any first press is the pair's) at RULE long,
-- runstale (target select keeps the pair) at RULE exit, rununseen (the nmi does
-- not end a pair) at RULE unseen.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local SETZER, SLOTCMD, COIN = 0x09, 0x0F, 0x59
local FRAMES, JOIN = 15, 8
local GAPS = { 0, 1, 2, 3, 5, 8 }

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
local body = 0
local blind = false        -- RULE unseen: Ot6Boost returns at once, as if the loop had not come round
do
  local a = H.sym("Ot6Boost")
  local rts
  emu.addMemoryCallback(function() body = body + 1 end, emu.callbackType.exec, a + 3, a + 3)
  for o = 0, 0x200 do if H.readRomByte((a & 0x3FFFFF) + o) == 0x60 then rts = rts or o end end
  emu.addMemoryCallback(function()
    if not blind then return end
    local cs = emu.getState()
    emu.setState({ ["cpu.pc"] = (a & 0xFFFF) + rts, ["cpu.k"] = cs["cpu.k"] })
  end, emu.callbackType.exec, a, a)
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

local OTHER = { l = "r", r = "l" }
local hasPair, PAIR = pcall(function() return H.sym("OT6_LRPAIR") end)        -- (a ROM from before the rule has no such byte)
if not hasPair then PAIR = nil end
local function pairByte() return PAIR and tostring(H.readByte(0x7E0000 + (PAIR & 0xFFFF))) or "-" end
local function up() local x = st(); return x == 0x05 or x == 0x30 or x == 0x2A end
-- the points a press of btn leaves from p (v0.57's rule: 0 to 3, R and L at once)
local function after(p, btn) return btn == "r" and math.min(p + 1, 3) or math.max(p - 1, 0) end
-- one button, the other `gap` frames later, both held; then let go
local function pair(slot, p, first, gap, want, r, what)
  stage(slot, p)
  hold({ [first] = true }, gap)
  local back = nil
  local acted = gap == 0 and p or after(after(p, first), OTHER[first])
  local shown = false
  for f = 1, FRAMES + 14 do
    frame({ l = true, r = true })
    if pend(slot) == acted then shown = true end
    if pend(slot) ~= want then back = nil elseif back == nil then back = f end
  end
  local held = pend(slot)
  hold({ [first] = true }, 3)
  idle(10)
  rule(r, string.format("%d held, %d after, in time %s", held, pend(slot), tostring(back ~= nil and back <= (gap == 0 and 1 or FRAMES + 3))),
    string.format("%d held, %d after, in time true", want, want), what .. string.format(" (back on frame %s)", tostring(back)))
  if gap > 0 and r == "run" then
    seen.act = (seen.act or 0) + 1
    if not shown then
      bad[#bad + 1] = string.format("RULE act: %s: the second press never showed %d", what, acted)
      H.log("[runboost] WRONG " .. bad[#bad])
    end
  end
  H.assertEq(up(), true, "control: the window is still up")
end
local function running(slot, where, ps)
  for _, p in ipairs(ps or { 0, 1, 2, 3 }) do
    for _, gap in ipairs(GAPS) do
      for _, first in ipairs(gap == 0 and { "l" } or { "l", "r" }) do
        pair(slot, p, first, gap, p, "run", string.format("%s, %d pending, %s", where, p, gap == 0 and "both at once"
          or string.format("%s first by %d frame(s)", first:upper(), gap)))
      end
    end
  end
  stage(slot, 0)
end
-- a sequence of { buttons, frames }: the points at the end of each step and at rest
local function steps_(slot, p, seq)
  stage(slot, p); idle(10)
  local out = {}
  for _, e in ipairs(seq) do
    local pad = {}
    for c in e[1]:gmatch("[lr]") do pad[c] = true end
    hold(pad, e[2])
    out[#out + 1] = pend(slot)
  end
  idle(12)
  out[#out + 1] = pend(slot)
  return table.concat(out, " ")
end
-- the table v0.57's ROM gives (build/attempts/wt/v058-menus/logs/old_battle_runboost2.log)
local ROLLS = {
  { "L rolled into R", 0, { { "l", 5 }, { "lr", 3 }, { "r", 5 } }, "0 1 1 1" },
  { "R rolled into L", 3, { { "r", 5 }, { "lr", 3 }, { "l", 5 } }, "3 2 2 2" },
  { "R rolled into L", 1, { { "r", 5 }, { "lr", 3 }, { "l", 5 } }, "2 1 1 1" },
  { "L rolled into R", 2, { { "l", 5 }, { "lr", 3 }, { "r", 5 } }, "1 2 2 2" },
  { "R kept down, L tapped twice", 2, { { "r", 6 }, { "lr", 5 }, { "r", 5 }, { "lr", 5 }, { "r", 5 } }, "3 2 2 1 1 1" },
  { "L kept down, R tapped three times", 0, { { "l", 6 }, { "lr", 5 }, { "l", 5 }, { "lr", 5 }, { "l", 5 }, { "lr", 5 } },
    "0 1 1 2 2 3 3" },
  { "R to L to R", 1, { { "r", 5 }, { "lr", 3 }, { "l", 5 }, { "lr", 3 }, { "r", 5 } }, "2 1 1 2 2 2" },
  { "L rolled into R, overlapping 6", 0, { { "l", 3 }, { "lr", 6 }, { "r", 4 } }, "0 1 1 1" },
  { "R rolled into L, overlapping 6", 3, { { "r", 3 }, { "lr", 6 }, { "l", 4 } }, "3 2 2 2" },
  { "L kept down, R held 9 frames twice", 0, { { "l", 4 }, { "lr", 9 }, { "l", 3 }, { "lr", 9 }, { "l", 3 } },
    "0 1 1 2 2 2" },
  { "R kept down, L held 9 frames twice", 3, { { "r", 4 }, { "lr", 9 }, { "r", 3 }, { "lr", 9 }, { "r", 3 } },
    "3 2 2 1 1 1" },
  { "L let go and pressed again under R", 3, { { "r", 4 }, { "lr", 6 }, { "r", 2 }, { "lr", 6 } }, "3 2 2 1 1" },
}
local function rolling(slot, where)
  for _, e in ipairs(ROLLS) do
    rule("roll", steps_(slot, e[2], e[3]), e[4], string.format("%s: %s from %d", where, e[1], e[2]))
  end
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

local function part1()
  local shots = {}
  -- both held since before any window opened
  local slot
  local worst = 0
  for _ = 1, 6000 do
    frame({ l = true, r = true })
    for q = 0, 3 do worst = math.max(worst, pend(q)) end
    if H.readByte(MENU) ~= 0 and st() == 0x05 then slot = slot or (H.readByte(ACTOR) & 3); shots.n = (shots.n or 0) + 1 end
    if (shots.n or 0) >= 30 then break end
  end
  H.assertEq(slot ~= nil, true, "control: a window opened with L and R held")
  H.screenshot("runboost_open")
  idle(10)
  rule("open", worst, 0, "the most points pending with both held as the first window opens (slot " .. slot .. "'s)")
end
-- L seen down in one window, which closes on its owner's Fight; R joins it with no window up; the next opens
local function part1b()
  part1()
  local s = H.readByte(ACTOR) & 3
  stage(s, 0)
  hold({ l = true }, 4)
  for k = 1, 400 do
    if H.readByte(MENU) == 0 then break end
    frame({ l = true, a = k % 16 < 4 })
  end
  H.assertEq(H.readByte(MENU), 0, "control: the window closed with L down")
  H.assertEq(H.readByte(0x57D2), 0x20, "control: the loop last read L alone (OT6_LASTLR)")
  local n, at, worst = 0, nil, 0
  for _ = 1, 3000 do
    frame({ l = true, r = true })
    for q = 0, 3 do worst = math.max(worst, pend(q)) end       -- from the open's first frame, before the window is drawn
    if H.readByte(MENU) ~= 0 and (st() == 0x05 or n > 0) then
      at = at or (H.readByte(ACTOR) & 3)
      n = n + 1
    end
    if n >= 30 then break end
  end
  H.assertEq(at ~= nil, true, "control: another window opened")
  idle(10)
  rule("open", worst, 0, "the most points pending as slot " .. tostring(at) .. "'s window opens, R having joined L with no window up")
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
  rolling(sz, "command window")
  -- one frame short of a run
  rule("edge", steps_(sz, 0, { { "l", 3 }, { "lr", FRAMES - 1 }, { "", 10 } }), "0 1 1 1", "a pair let go early, L first from 0")
  rule("edge", steps_(sz, 3, { { "r", 3 }, { "lr", FRAMES - 1 }, { "", 10 } }), "3 2 2 2", "a pair let go early, R first from 3")
  for _, gap in ipairs({ 12, 20, 60 }) do
    pair(sz, 1, "r", gap, 2, "long", string.format("R down %d frames, then L, one pending", gap))
    pair(sz, 2, "l", gap, 1, "long", string.format("L down %d frames, then R, two pending", gap))
  end
  -- the line itself: JOIN frames is the pair's (RULE run), one more is not
  pair(sz, 0, "r", JOIN + 1, 1, "long", string.format("R down %d frames, then L, none pending", JOIN + 1))
  -- a run after taps: only the run's own presses go back
  stage(sz, 0)
  press("r"); press("r")
  hold({ l = true, r = true }, FRAMES + 8); idle(10)
  rule("run", pend(sz), 2, "two taps of R, then both at once")
  hold({ r = true }, 2); hold({ l = true, r = true }, FRAMES + 8); idle(10)
  rule("run", pend(sz), 2, "and R first by 2")
  -- the pair of a roll let go and a new pair pressed, the loop reading nothing between
  stage(sz, 0)
  hold({ l = true }, 4); hold({ l = true, r = true }, 4)
  H.assertEq(pend(sz), 1, "control: L rolled into R is one up")
  blind = true
  local body0 = body
  idle(6)
  H.assertEq(body, body0, "control: the loop made no pass while they were let go (Ot6Boost past its first instruction)")
  hold({ l = true, r = true }, 4)
  blind = false
  hold({ l = true, r = true }, FRAMES + 8)
  local kept = pend(sz)
  idle(10)
  rule("unseen", string.format("%d, then %d", kept, pend(sz)), "1, then 1", "a roll let go unseen, then both held")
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
  hold({ r = true }, 6); hold({ l = true, r = true }, FRAMES + 8); idle(10)
  rule("other", string.format("%d and %d", pend(sz), pend(other)), "1 and 2", "SETZER's point and the next window's")
  H.writeByte(0x3E9D + other * 2, 0)
  stage(sz, 0)
  commandWindow(sz)
  coinRow(sz)
  running(sz, "SETZER's list")
  rolling(sz, "SETZER's list")
  -- L pressed at Coin Toss's target select and kept down through the B back; R on the list
  local function toTarget(p)
    stage(sz, p)
    press("r")
    press("a"); idle(20)
    H.assertEq(st(), 0x38, "control: Coin Toss's target select")
    hold({ l = true }, 4)
    hold({ l = true, b = true }, 4); hold({ l = true }, 30)
    H.assertEq(st(), 0x30, "control: back on the list, L still down")
  end
  toTarget(0)
  hold({ l = true, r = true }, 8)
  local tapped = pend(sz)
  hold({ l = true }, 4); idle(10)
  rule("exit", string.format("%d, then %d", tapped, pend(sz)), "2, then 2", "target select: R tapped on the list after it")
  toTarget(0)
  hold({ l = true, r = true }, FRAMES + 8); idle(10)
  rule("exit", pend(sz), 1, "target select: R held with L after it")
  -- R raised on the list and kept down into the target select; L joins there, and they come back
  stage(sz, 0)
  hold({ r = true }, 2); hold({ r = true, a = true }, 4)
  for _ = 1, 40 do if st() == 0x38 then break end frame({ r = true }) end
  H.assertEq(st() == 0x38 and pend(sz), 1, "control: at target select with R's point")
  hold({ l = true, r = true }, FRAMES + 8)
  rule("exit", pend(sz), 1, "target select: L joins R there: the list's boost stands")
  hold({ l = true, r = true, b = true }, 4); hold({ l = true, r = true }, FRAMES + 20); idle(10)
  rule("exit", pend(sz), 1, "target select: and back on the list with both held")
  -- L rolled into R on the list and A at once: the row is picked at that boost, which no run takes back there or after
  stage(sz, 0)
  hold({ l = true }, 3); hold({ l = true, r = true }, 3); hold({ l = true, r = true, a = true }, 4)
  for _ = 1, 40 do if st() == 0x38 then break end frame({ l = true, r = true }) end
  H.assertEq(st(), 0x38, "control: at target select")
  local picked = pend(sz)
  hold({ l = true, r = true }, FRAMES + 8)
  local there = pend(sz)
  hold({ l = true, r = true, b = true }, 4); hold({ l = true, r = true }, FRAMES + 20)
  rule("exit", string.format("%d, %d, then %d", picked, there, pend(sz)), "1, 1, then 1", "target select: a pair carried through it")
  idle(10)
  -- the reels: R raised on the command window, the spin begun, L pressed in it
  stage(sz, 0)
  for _ = 1, 20 do
    local e = H.readByte(0x895F + sz) + H.readByte(0x8967 + sz)
    if H.readByte(0x4005 + e * 3) == 0x5C then break end
    press("up")
  end
  stage(sz, 1)
  press("a")
  for _ = 1, 400 do if st() == 0x08 then break end frame({}) end
  H.assertEq(st(), 0x08, "control: the reels are up")
  idle(20)
  hold({ r = true }, 3)
  local inSpin, before = pend(sz), pairByte()   -- the spin has not begun: R counts
  for _ = 1, 4 do frame({ r = true, a = true }) end
  for _ = 1, 60 do if H.readByte(0x7B92) ~= 0 then break end frame({ r = true }) end
  H.assertEq(H.readByte(0x7B92) ~= 0, true, "control: the spin has begun")
  hold({ r = true }, 2)
  local pairAt = pairByte()
  hold({ l = true, r = true }, FRAMES + 8)
  rule("exit", string.format("%d, then %d, pair %s, then %s", inSpin, pend(sz), before, pairAt),
    PAIR and "2, then 2, pair 1, then 0" or "2, then 2, pair -, then -",
    "the reels: L joins R after the first stop: the spin's boost stands")
end

-- the first fight: both held as its first window opens, then TERRA's command window and MagiTek list
local function part3()
  part1()
  local t = seatOf(0x00)
  H.assertEq(t ~= nil, true, "TERRA is seated (battle_entry)")
  commandWindow(t)
  running(t, "the first fight's command window", { 0, 1, 3 })
  rolling(t, "the first fight's command window")
  for _ = 1, 20 do if st() == 0x2A then break end press("a") end
  H.assertEq(st(), 0x2A, "control: the MagiTek list is up")
  running(t, "the MagiTek list (Fire Beam)", { 0, 1, 3 })
  rolling(t, "the MagiTek list (Fire Beam)")
end

local function part(fn, tag, first)
  local co
  return {
    H.loadState(first and "build/states/battle_entry.mss.lua" or "build/states/wor_tomb_b1_hunt_b1.mss.lua"),
    H.waitFrames(first and 10 or 30),
    first and H.enterEncounter() or H.paceToEncounter(tag, 0),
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
for _, p in ipairs({ { part1b, "held as the window opens" }, { part2, "on an open window" },
    { part3, "the first fight", true } }) do
  for _, s in ipairs(part(p[1], p[2], p[3])) do steps[#steps + 1] = s end
end
steps[#steps + 1] = H.call(function()
  H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("the points stand through every run (%d wrong)", #bad))
  for r, n in pairs({ run = (2 * 4 + 2 * 3) * 11 + 2, act = (2 * 4 + 2 * 3) * 10, roll = 4 * #ROLLS, edge = 2, long = 7, open = 3,
      exit = 6, other = 1, unseen = 1, alone = 11 }) do
    H.assertEq(seen[r], n, "control: the cases played for RULE " .. r)
  end
end)
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 300000 }, steps)
