-- @suite
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_multipad.lua -- Config's Controller: Multiple, with a second pad (coverage-v064 gap 16).
--
-- With Controller on Multiple, Config's character page gives each party row to controller 1 or 2 ($1D4F), and in
-- battle the menu reads the pad of the character whose window is up (UpdateCtrlBattle, w0201; OT6's
-- Ot6CtrlRead1/2 read both pads whole, the v0.58 pad fix).  OT6's own readers of L and R (Ot6LrFrames, the boost
-- and the L+R run, #589) run from the battle's UpdateCtrl.
--
-- Played: Continue world-figaro-v1 with a second controller connected (OT6_PORT2=1: lib/pin_test_saves.py), set
-- Controller to Multiple in the Config menu and give the second party row to controller 2 on its page, then walk
-- into random battles on the world map by Figaro.  At each command window of the second row's character (seat 1) and of
-- another's, asserted:
--   RULE owner:   the window answers its own pad: controller 2's Down moves seat 1's command cursor, controller 1's
--                 does not; and the other way round for a seat on controller 1;
--   RULE boost:   R on the owner's pad raises the seat's pending boost a point and L takes it back;
--   RULE foreign: R on the other pad leaves the seat's pending boost alone.  Fixed in v0.65 (wt/v065-cursor):
--                 v0.64's Ot6LrFrames read $0A, which UpdateCtrl fills with both pads' buttons (z04, pad 1 | pad 2:
--                 what vanilla's L+R run reads, kept), so either player's R or L moved the boost of whoever's window
--                 was up; it now reads z06, the window's own pad, as the menu's other buttons do.  FOREIGN_FAULT =
--                 true held the old ROM;
--   RULE back:    a list opened with the owner's A (Item) closes with the owner's B, not the other pad's.
-- Every seat then Fights with its own pad until the battle ends.  Nothing is written.
-- Mutants (configure.py): multisingle (the battle reads controller 1 whatever the Config says) red at RULE owner;
-- lrforeign (Ot6LrFrames reads both pads again, v0.64's) red at RULE foreign.
local H = dofile("tools/tests/lib/ot6.lua")
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_DEF, ST_TGT = 0x05, 0x27, 0x38
local CMD_ITEM = 0x01
local PAD2_SLOT = 1
local LISTS = { [0x0A] = true, [0x0E] = true, [0x30] = true, [0x1B] = true, [0x1E] = true, [0x21] = true, [0x2D] = true,
  [0x2A] = true, [0x24] = true }
-- The fault this suite found (v0.65): OT6's L and R reader takes both pads (FOREIGN_FAULT, RULE foreign)
local FOREIGN_FAULT = false

-- controller 2's buttons, pushed at every input poll (the lib's own callback pushes controller 1's)
local pad2 = {}
-- (Mesen's setInput reads its port from the third argument here: LuaApi::SetInput pops the subport, then the port,
-- from a stack padded to four, so `(pad, 1)` lands on port 0; `(pad, 1, 1)` is port 1 whichever way it is read)
emu.addEventCallback(function() emu.setInput(pad2, 1, 1) end, emu.eventType.inputPolled)
local function setPad2(t)
  pad2 = {}
  for _, b in ipairs(t) do pad2[b] = true end
end

local bad, seen = {}, {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  if bad[rule] <= 6 then H.log("[multipad] WRONG RULE " .. rule .. ": " .. text) end
  -- a window its own pad cannot move leaves the battle unplayable from here: say so now
  if rule == "owner" then H.assertEq(text, "none", "RULE owner") end
end
local function tally(rule) seen[rule] = (seen[rule] or 0) + 1 end

-- ---- the Config: Controller Multiple, row 1 on controller 2 ------------------------------------------------
local function cfgStep()
  local ph = 0
  local function done() return (H.readByte(0x1D54) & 0x80) ~= 0 and (H.readByte(0x1D4F) & 0x0F) == (1 << PAD2_SLOT) end
  local function home() return H.hasControl() or (H.worldMode() and H.worldHasControl()) end
  return H.withReset(H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 3000, "control", 5),
    H.driveUntil(function() return H.menuRunning() and H.readByte(0x26) == 0x05 end, 1200,
      { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, "the main menu"),
    H.driveUntil(function() return done() and not H.menuRunning() and home() end, 9000, {
      H.call(function()
        ph = (ph + 1) % 12
        local held = {}
        local s = H.menuRunning() and H.readByte(0x26) or -1
        local multi = (H.readByte(0x1D54) & 0x80) ~= 0
        if done() then
          if s ~= -1 then held = { "b" } end
        elseif s == 0x05 then
          local at = H.readByte(0x4B)
          held = at == 5 and { "a" } or { at < 5 and "down" or "up" }
        elseif s == 0x0E then
          local at = H.readByte(0x4E)
          if at ~= 8 then held = { at < 8 and "down" or "up" }
          elseif not multi then held = { "right" }
          else held = { "a" } end
        elseif s == 0x4C then
          local at = H.readByte(0x4B)
          local want = nil
          for r = 0, 3 do
            local on2 = (H.readByte(0x1D4F) >> r) & 1
            if want == nil and on2 ~= (r == PAD2_SLOT and 1 or 0) then want = r end
          end
          if want == nil then held = { "b" }
          elseif at ~= want then held = { at < want and "down" or "up" }
          else held = { ((H.readByte(0x1D4F) >> want) & 1) == 1 and "left" or "right" } end
        end
        H.setPad(ph < 4 and held or {})
      end),
    }, "Config: Controller Multiple, row 1 on controller 2"),
    H.call(function()
      H.log(string.format("[multipad] Config $1D54=$%02X $1D4F=$%02X (set in the Config menu)", H.readByte(0x1D54),
        H.readByte(0x1D4F)))
    end),
  }), function() ph = 0 end)
end

-- ---- the battle ------------------------------------------------------------------------------------------------
-- a press on one pad, the other idle: 3 frames down, then 9 up
local press = nil
local function tapOn(pad, b) press = { pad = pad, b = b, n = 0 } end
local function pump()
  if press == nil then return false end
  press.n = press.n + 1
  local down = press.n <= 3
  if press.pad == 1 then H.setPad(down and { press.b } or {}); setPad2({})
  else setPad2(down and { press.b } or {}); H.setPad({}) end
  if press.n >= 12 then press = nil end
  return true
end
local function seatChar(a) return H.readByte(0x3ED8 + a * 2) end
local function padOf(a) return a == PAD2_SLOT and 2 or 1 end
local function other(p) return p == 1 and 2 or 1 end
local function pend(a) return H.readByte(0x3E9D + a * 2) end
local function bank(a) return H.readByte(0x3E9C + a * 2) end
-- each seat's checks: a queue of { do = fn(a) -> button press or nil, check = fn(a) }
local probes = {}
local function plan(a)
  local own, foe = padOf(a), other(padOf(a))
  local q, mem = {}, {}
  local function add(p, b, check) q[#q + 1] = { pad = p, b = b, check = check } end
  -- RULE owner: the other pad's Down moves nothing; the owner's moves the cursor
  add(foe, "down", function()
    tally("owner")
    if H.readByte(0x890F + a) ~= mem.cur0 then
      wrong("owner", string.format("seat %d (controller %d): controller %d's Down moved its command cursor %d -> %d", a,
        own, foe, mem.cur0, H.readByte(0x890F + a)))
    end
  end)
  add(own, "down", function()
    tally("owner")
    if H.readByte(0x890F + a) == mem.cur0 then
      wrong("owner", string.format("seat %d (controller %d): its own Down did not move the command cursor", a, own))
    end
  end)
  add(own, "up", nil)
  -- RULE boost / foreign
  add(foe, "r", function()
    tally("foreign")
    if pend(a) ~= mem.pend0 then
      wrong("foreign", string.format("seat %d (controller %d): controller %d's R moved its pending boost %d -> %d", a,
        own, foe, mem.pend0, pend(a)))
    end
  end)
  add(own, "l", nil)        -- (back to the boost the window opened with, should the foreign R have moved it)
  add(own, "r", function()
    tally("boost")
    if pend(a) ~= mem.pend0 + 1 then
      wrong("boost", string.format("seat %d (controller %d): its own R left the pending boost at %d (was %d, bank %d)",
        a, own, pend(a), mem.pend0, bank(a)))
    end
  end)
  add(own, "l", function()
    tally("boost")
    if pend(a) ~= math.max(0, mem.pend0 - 1) then
      wrong("boost", string.format("seat %d (controller %d): its own L left the pending boost at %d (was %d)", a, own,
        pend(a), mem.pend0))
    end
  end)
  probes[a] = { q = q, k = 1, mem = mem, own = own, foe = foe, phase = "probe" }
end
local function stepBattle()
  if H.frame % 600 == 0 then
    local p = probes[H.readByte(ACTOR) & 3]
    H.log(string.format("[multipad] f%d menu %02X state %02X actor %d phase %s", H.frame, H.readByte(MENU),
      H.readByte(MSTATE), H.readByte(ACTOR) & 3, p and p.phase or "-"))
  end
  if pump() then return end
  H.setPad({}); setPad2({})
  if not H.battleLoadStarted() then return end
  if H.readByte(MENU) == 0 then
    -- a message waiting for its key, and the victory's: read from the pad of the seat the battle last had up
    -- (UpdateCtrlBattle's w0201), so both pads page them
    if H.battleKeyWait() or H.frame % 16 == 0 then tapOn((H.frame // 16) % 2 + 1, "a") end
    return
  end
  local st, a = H.readByte(MSTATE), H.readByte(ACTOR) & 3
  local own = padOf(a)
  local p = probes[a]
  if st == ST_CMD and p ~= nil and p.phase == "probe" then
    if p.k == 1 and p.mem.cur0 == nil then
      -- the cursor on row 0, the bank at least one point (a Defend first if not)
      if H.readByte(0x890F + a) ~= 0 then tapOn(own, "up"); return end
      if bank(a) < 1 then p.phase = "defend0"; tapOn(own, "right"); return end
      p.mem.cur0, p.mem.pend0 = 0, pend(a)
    end
    local e = p.q[p.k]
    if e == nil then p.phase = "item"; return end
    if e.pressed and e.waited and e.waited >= 6 then
      if e.check then e.check() end
      p.k = p.k + 1
      p.mem.cur0 = H.readByte(0x890F + a)
      p.mem.pend0 = pend(a)
      return
    end
    if e.pressed then e.waited = (e.waited or 0) + 1; return end
    e.pressed = true
    tapOn(e.pad, e.b)
    return
  end
  if st == ST_CMD and p ~= nil and p.phase == "item" then
    -- RULE back: Item opened with the owner's A
    local row = nil
    for r = 0, 3 do if H.readByte(0x202E + a * 12 + r * 3) == CMD_ITEM then row = r end end
    if row == nil then p.phase = "fight"; return end
    if H.readByte(0x890F + a) ~= row then tapOn(own, H.readByte(0x890F + a) < row and "down" or "up"); return end
    p.phase = "itemopen"
    tapOn(own, "a")
    return
  end
  if p ~= nil and (p.phase == "itemopen" or p.phase == "itemfoe") and st ~= ST_CMD then
    if p.phase == "itemopen" then
      -- the list's own state, once it has stood 20 frames (past the opening's transition states)
      if st ~= p.lastSt then p.lastSt, p.stood = st, 0 else p.stood = (p.stood or 0) + 1 end
      if p.stood < 20 or st == 0x01 then return end
      p.listSt = st
      p.phase = "itemfoe"
      p.wait = 0
      tapOn(p.foe, "b")
      return
    end
    p.wait = (p.wait or 0) + 1
    if p.wait < 20 then return end
    tally("back")
    if st ~= p.listSt then
      wrong("back", string.format("seat %d (controller %d): controller %d's B left the list (state $%02X -> $%02X)", a,
        own, p.foe, p.listSt, st))
    end
    p.phase = "itemown"
    tapOn(own, "b")
    return
  end
  if p ~= nil and p.phase == "itemown" then
    if st == ST_CMD then p.phase = "fight"; tally("back"); return end
    p.ownWait = (p.ownWait or 0) + 1
    if p.ownWait > 60 then
      wrong("back", string.format("seat %d (controller %d): its own B did not close the list (state $%02X)", a, own, st))
      p.phase = "fight"
    elseif p.ownWait % 15 == 0 then tapOn(own, "b") end
    return
  end
  if st == ST_CMD and p ~= nil and p.phase == "defend0" then p.phase = "probe"; return end
  -- everything else: Fight with the seat's own pad (Defend while a probe waits for its bank)
  if st == ST_CMD then
    if p ~= nil and p.phase == "probe" then tapOn(own, "right"); return end
    if H.readByte(0x890F + a) ~= 0 then tapOn(own, "up"); return end
    tapOn(own, "a")
    return
  end
  if st == ST_DEF or st == ST_TGT then
    if p ~= nil and p.phase == "fight" then p.phase = "done" end
    tapOn(own, "a")
    return
  end
  -- a list no probe opened: back out with the seat's own pad (the transition states are left alone)
  if LISTS[st] then tapOn(own, "b") end
end

-- a random battle on the world map: pace beside where the party stands
local function worldBattle(tag)
  local A, B = nil, nil
  return H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 6000,
      tag .. ": world control", 5),
    H.call(function()
      A, B = nil, nil
      local x, y = H.worldX(), H.worldY()
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
        local bx, by = x + d[1], y + d[2]
        if B == nil and H.worldPassable(bx, by) then A, B = { x, y }, { bx, by } end
      end
      H.assertEq(B ~= nil, true, string.format("%s: a passable world tile beside (%d,%d)", tag, x, y))
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 4000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, tag .. ": a random battle on the world map"),
    H.waitUntil(function() return H.battleActive() end, 1200, tag .. ": the battle is up", 2),
  })
end

local function battle(n)
  return H.seqStep({
    worldBattle("battle " .. n),
    H.call(function()
      probes = {}
      for a = 0, 3 do if seatChar(a) ~= 0xFF and (a == PAD2_SLOT or not seen.other) then plan(a) end end
      seen.other = true
      H.log(string.format("[multipad] battle %d: seats %02X %02X %02X %02X, seat %d on controller 2", n, seatChar(0),
        seatChar(1), seatChar(2), seatChar(3), PAD2_SLOT))
    end),
    H.driveUntil(function() return not H.battleLoadStarted() end, 60000, {
      { tick = function() stepBattle(); return "frame" end, reset = function() end },
    }, "battle " .. n .. ": every seat on its own pad"),
    H.call(function() H.setPad({}); setPad2({}) end),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldMode() and H.worldHasControl() end, 6000, "back on the world map", 5),
  })
end

H.run({ maxFrames = 200000 }, {
  H.bootCheckpoint("world-figaro-v1"),
  H.call(function()
    H.assertEq(H.readByte(0x1D54) & 0x80, 0, "the save's Controller reads Single")
  end),
  cfgStep(),
  battle(1),
  battle(2),
  H.call(function()
    local t = {}
    for _, r in ipairs({ "owner", "boost", "foreign", "back" }) do t[#t + 1] = r .. " " .. (seen[r] or 0) end
    H.log("[multipad] judged: " .. table.concat(t, ", "))
    for _, r in ipairs({ "owner", "boost", "back" }) do
      H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation")
    end
    if FOREIGN_FAULT then
      H.assertEq((bad.foreign or 0) > 0, true, "the known fault (FOREIGN_FAULT): the other pad's R still moves a seat's "
        .. "boost (fixed? set FOREIGN_FAULT = false)")
      H.log("[multipad] KNOWN FAULT reproduced: on Multiple, the other controller's R raises the window's boost")
    else
      H.assertEq(bad.foreign or 0, 0, "RULE foreign: no violation")
    end
    H.assertEq((seen.owner or 0) >= 6 and (seen.boost or 0) >= 6 and (seen.foreign or 0) >= 3, true,
      "seat 1 and another seat were probed, in two battles")
    H.log("[multipad] PASS")
  end),
})
