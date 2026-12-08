-- @suite savestate=kolts_cave slow
-- battle_padread.lua -- the battle reads the pad whole: no button turns into
-- another, and none is let go, whenever the read falls (the v0.58 audit: A
-- raised a Boost Point with R never touched).
--
-- The console shifts the pads into $4218-$421B over the first three scanlines
-- of vblank.  A read made meanwhile has the buttons some places down: A three
-- places early is R.  The battle nmi reads them as its last work, and in a busy
-- battle that falls a frame after it began, on those lines (about one read in
-- 4,000 of the audit's fight).  The read now waits for the shift to end
-- (Ot6CtrlRead1, menu/ctrl.asm).
--
-- In the Kolts cave, a command window open and the enemies stopped, the nmi is
-- held at the door of its pad read (staged: the cpu spins on a `bra` to itself)
-- until a chosen scanline and clock, one frame in each case, at POINTS places from
-- the line before the shift to the line after it.  The pad is real.
--   RULE true: with each button held, and with L+A, R+Down and L+R, what the
--     engine has after that read ($0A-$0B) is what is held;
--   RULE ghost: with each button but L and R tapped, no point moves;
--   RULE once: R held ten frames is one point, L one the other way, and A held
--     ten frames with the read held in the middle is one A (one list opened, its
--     first row not picked);
--   RULE pair: L and R held together over it are still a run;
--   RULE bound: a shift that never ends (staged: $4212 reads busy) does not hang
--     the battle.
-- Controls: some held reads began inside the shift, and the wait's longest is
-- logged, in scanlines.
-- And the real thing, no read held: the same taps while the enemies act:
--   RULE busy: no point moves without L or R.
-- SYNTHETIC (declared writes): BP held at 3, HP of both sides kept up, the
-- monsters' turns stopped (not in RULE busy), the points a case starts from,
-- and the cpu's pc.
-- Mutants (configure.py): padwait (no wait for the shift) red at RULE true,
-- padagain (a shift that began under the read is not looked for) at RULE true,
-- padbound (the wait has no end) at RULE bound.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local BIT = { a = 0x80, x = 0x40, l = 0x20, r = 0x10, b = 0x8000, y = 0x4000, select = 0x2000, start = 0x1000, up = 0x800,
  down = 0x400, left = 0x200, right = 0x100 }
local stopped = true
local function st() return H.readByte(MSTATE) end
local function pend(s) return H.readByte(0x3E9D + s * 2) end
local function setPend(s, v) H.writeByte(0x3E9D + s * 2, v) end
local function keep()
  for s = 0, 3 do
    if H.readByte(0x3ED8 + s * 2) ~= 0xFF then
      H.writeByte(0x3E9C + s * 2, 3)
      H.writeWord(0x3BF4 + s * 2, H.readWord(0x3C1C + s * 2))
    end
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      if stopped then H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10) end
    end
  end
end
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function pads(...) local t = {} for _, b in ipairs({ ... }) do t[b] = true end return t end

-- the nmi held at UpdateCtrl's first instruction until a scanline and a clock of it
local CTRL = H.sym("UpdateCtrl@btlgfx_code")
local SPIN
for o = 0, 0x3FFFFE do         -- any two such bytes of the ROM (banks $C0 up)
  if o % 0x10000 < 0xFFF0 and H.readRomByte(o) == 0x80 and H.readRomByte(o + 1) == 0xFE then SPIN = 0xC00000 + o break end
end
local hold_, held, began, longest, reads, jam = nil, nil, 0, 0, 0, false
local skip = 0
local function where() local s = emu.getState() return s["ppu.scanline"], s["memoryManager.hClock"], s end
emu.addMemoryCallback(function()
  if hold_ == nil or not H.battleActive() then return end
  held, hold_ = hold_, nil
  -- the spins there is no need to look at: a `bra` to itself is 3 cycles, at most 24 clocks
  local l, c = where()
  skip = math.max(0, ((held[1] - l) % 262 * 1364 + held[2] - c) // 24 - 40)
  emu.setState({ ["cpu.pc"] = SPIN & 0xFFFF, ["cpu.k"] = SPIN >> 16 })
end, emu.callbackType.exec, CTRL, CTRL)
emu.addMemoryCallback(function()
  if skip > 0 then skip = skip - 1 return end
  if held == nil then return end
  local l, c = where()
  if (l == held[1] and c >= held[2]) or (l > held[1] and l < held[1] + 20) then
    held = nil
    emu.setState({ ["cpu.pc"] = CTRL & 0xFFFF, ["cpu.k"] = CTRL >> 16 })
  end
end, emu.callbackType.exec, SPIN, SPIN)
-- the first look at the pads after a hold, and the nmi's way out of the read
local CB = H.sym("UpdateCtrlBattle_ext")
local into = nil
emu.addMemoryCallback(function()
  local l, c = where()
  into = { l, c }
  reads = reads + 1
  if l >= 225 and l <= 228 and (emu.read(0x4212, emu.memType.snesDebug) & 1) == 1 then began = began + 1 end
end, emu.callbackType.exec, CB, CB)
local out = CTRL
do                                 -- the plb after UpdateCtrl's jsl
  local o = CTRL & 0x3FFFFF
  for k = 0, 40 do if H.readRomByte(o + k) == 0x22 then out = CTRL + k + 4 break end end
end
emu.addMemoryCallback(function()
  if into == nil then return end
  local l = where()
  longest = math.max(longest, (l - into[1]) % 262)
  into = nil
end, emu.callbackType.exec, out, out)
-- $4212 busy for good
emu.addMemoryCallback(function(_, v) if jam then return v | 1 end end, emu.callbackType.read, 0x4212, 0x4212)

local bad, seen = {}, {}
local function rule(r, got, want, what)
  seen[r] = (seen[r] or 0) + 1
  H.progress("padread case")
  local ok = got == want
  local line = string.format("RULE %s: %s: %s", r, what, tostring(got))
  if not ok then line = line .. string.format(", not %s", tostring(want)); bad[#bad + 1] = line end
  H.log("[padread] " .. (ok and "" or "WRONG ") .. line)
end
local POINTS = {}
for l = 224, 228 do for c = 0, 1280, 160 do POINTS[#POINTS + 1] = { l, c } end end
local function save()
  local req = H.requestSaveState()
  frame({}); frame({})
  H.assertEq(req.ok, true, "control: a snapshot")
  return req.blob
end
local function load(blob)
  hold_, held = nil, nil
  H.requestLoadState(blob); frame({}); frame({})
end
local function names(v)
  local t = {}
  for k, b in pairs(BIT) do if v & b ~= 0 then t[#t + 1] = k end end
  table.sort(t)
  local rest = v
  for _, b in pairs(BIT) do rest = rest & ~b end
  if rest ~= 0 then t[#t + 1] = string.format("$%04X", rest) end
  return #t > 0 and table.concat(t, "+") or "none"
end

local ALL = { "a", "b", "x", "y", "l", "r", "select", "start", "up", "down", "left", "right" }
local function walk()
  for _ = 1, 6000 do if H.readByte(MENU) ~= 0 and st() == 0x05 then break end frame({}) end
  idle(40)
  local s = H.readByte(ACTOR) & 3
  setPend(s, 1)
  local blob = save()
  -- what the engine has after a read at each place
  local sets = { { "l", "a" }, { "r", "down" }, { "l", "r" } }
  for _, b in ipairs(ALL) do sets[#sets + 1] = { b } end
  for _, set in ipairs(sets) do
    local want = 0
    for _, b in ipairs(set) do want = want | BIT[b] end
    local wrong, n = {}, 0
    for _, p in ipairs(POINTS) do
      load(blob)
      for _ = 1, 3 do frame(pads(table.unpack(set))) end
      hold_ = p
      local got
      for _ = 1, 4 do
        frame(pads(table.unpack(set)))
        local v = H.readWord(0x0A)
        if v ~= want then got = v end
      end
      if got ~= nil then n = n + 1; wrong[names(got)] = (wrong[names(got)] or 0) + 1 end
    end
    local t = {}
    for k, c in pairs(wrong) do t[#t + 1] = string.format("%s %d", k, c) end
    table.sort(t)
    rule("true", #t > 0 and table.concat(t, ", ") or "nothing else", "nothing else", string.format("%s held, the read held at %d "
      .. "places: the engine also had", table.concat(set, "+"), #POINTS))
  end
  -- a tap of each, the read held on its second frame
  for _, b in ipairs(ALL) do
    if b ~= "l" and b ~= "r" then
      local moved = 0
      for _, p in ipairs(POINTS) do
        load(blob)
        frame(pads(b)); frame(pads(b))
        hold_ = p
        frame(pads(b)); frame(pads(b)); idle(12)
        local sum = 0
        for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) ~= 0xFF then sum = sum + pend(q) end end
        if sum ~= 1 then moved = moved + 1 end
      end
      rule("ghost", moved, 0, string.format("%s tapped, the read held at %d places: taps that moved a point", b, #POINTS))
    end
  end
  for _, c in ipairs({ { "r", 2 }, { "l", 0 } }) do
    local t = {}
    for _, p in ipairs(POINTS) do
      load(blob)
      for k = 1, 10 do if k == 5 then hold_ = p end frame(pads(c[1])) end
      idle(12)
      t[pend(s)] = (t[pend(s)] or 0) + 1
    end
    rule("once", string.format("%d of %d", t[c[2]] or 0, #POINTS), string.format("%d of %d", #POINTS, #POINTS), string.format(
      "%s held ten frames from one point ends at %d", c[1]:upper(), c[2]))
  end
  do
    -- A on a command that opens a list (EDGAR's Tools, or any list the window has)
    local opened, picked = 0, 0
    for _, p in ipairs(POINTS) do
      load(blob)
      for k = 1, 10 do if k == 5 then hold_ = p end frame(pads("a")) end
      idle(40)
      if st() ~= 0x05 then opened = opened + 1 end
      -- one A is the command; a second is the target or the row
      if H.readByte(0x32CC + s * 2) ~= 0xFF or H.readByte(MENU) == 0 then picked = picked + 1 end
    end
    rule("once", string.format("%d taken, %d taken twice", opened, picked), string.format("%d taken, 0 taken twice", #POINTS),
      "A held ten frames on the command window")
  end
  do
    local stand = 0
    for _, p in ipairs(POINTS) do
      load(blob)
      for _ = 1, 3 do frame(pads("r")) end
      for k = 1, 24 do if k == 8 then hold_ = p end frame(pads("l", "r")) end
      idle(12)
      if pend(s) == 1 then stand = stand + 1 end
    end
    rule("pair", string.format("%d of %d", stand, #POINTS), string.format("%d of %d", #POINTS, #POINTS),
      "R, then L and R held 24 frames, from one point: the points are back at one")
  end
  H.log(string.format("[padread] %d reads of the pad, %d begun inside the shift, the longest took %d scanline(s)", reads, began, longest))
  H.assertEq(began > 0, true, "control: some reads began inside the shift")
  do
    load(blob)
    jam = true
    local n0 = reads
    for _ = 1, 20 do frame({}) end
    local n = reads - n0
    jam = false
    idle(10)
    rule("bound", n >= 15, true, string.format("$4212 busy for good: the battle goes on (%d reads in 20 frames)", n))
  end
  -- nothing held, the enemies acting
  load(blob)
  stopped = false
  for m = 0, 5 do H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) & ~0x10) end
  local moved, taps = 0, 0
  local b0 = began
  for k = 1, 400 do
    for _ = 1, 60 do if H.readByte(MENU) ~= 0 and st() ~= 0x01 then break end frame({}) end
    for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) ~= 0xFF then setPend(q, 0) end end
    frame({})
    local b = ({ "a", "down", "b", "up", "x", "right", "y", "left", "a", "b", "select" })[k % 11 + 1]
    for _ = 1, 4 do frame(pads(b)) end
    idle(3 + k % 7)
    taps = taps + 1
    for q = 0, 3 do if H.readByte(0x3ED8 + q * 2) ~= 0xFF and pend(q) > 0 then moved = moved + 1 end end
    if not H.battleActive() then break end
    if k % 40 == 0 then H.progress("padread busy") end
  end
  rule("busy", moved, 0, string.format("%d taps without L or R in a fight (%d reads begun inside the shift): points moved", taps,
    began - b0))
end

local co
H.run({ maxFrames = 600000 }, {
  H.waitFrames(20),
  H.loadState("build/states/kolts_cave.mss.lua"),
  H.waitFrames(30),
  H.paceToEncounter("kolts", 0),
  H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 500000, {
    H.call(function()
      co = co or coroutine.create(walk)
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, "the pad read"),
  H.release(),
  H.call(function()
    H.assertEq(#bad > 0 and bad[1] or "none", "none", string.format("every read is the pad's (%d wrong)", #bad))
    for r, n in pairs({ ["true"] = 15, ghost = 10, once = 3, pair = 1, bound = 1, busy = 1 }) do
      H.assertEq(seen[r], n, "control: the cases played for RULE " .. r)
    end
  end),
})
