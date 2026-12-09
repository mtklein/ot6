-- @suite slow
-- battle_listscroll.lua -- a list scrolled with a boost being pressed shows
-- its entries in order, each once (#579).
--
-- v0.56 play: "scrolling in a menu like tools or blitz when hitting boost
-- buttons sometimes draws wrong, showing the same ability twice in a row."
-- The list window's five map lines are a ring that each scroll walks one line
-- on; R or L re-draws the four rows in place (OT6_RESTAGE), and did so onto
-- the ring's first four lines, where an unscrolled list's rows are.  After
-- one scroll down the window shows lines 1-4, so it drew entries 2, 3, 4, 4.
--
-- Four fixtures, each into a random battle on the map it stands on: LOCKE's
-- thief list, EDGAR's Tools, SABIN's Blitz, CELES's Rune Knight list,
-- SETZER's table, CYAN's SwdTech, MOG's Dance, RELM's Painter list, and
-- Magic (the same re-draw).  On each list, read from the screen on every
-- frame it is up, a scroll's frames included (H.kitRows.check: the window's
-- map lines by BG3's own scroll, each line's text against the entry's name):
--   RULE rows: the window shows entries scroll .. scroll+3, in order.
-- The presses, down the list and up it, at every place the list scrolls:
--   * the cursor to each end and back, R and then L with the list scrolled;
--   * R (then L) pressed 0-5 frames before and after the Down (Up) that
--     scrolls, so the re-draw starts before, on and after the scroll's frame;
--   * R and L pressed every few frames with Down (Up) held.
-- SYNTHETIC (declared writes): a list of four entries or fewer does not
-- scroll.  EDGAR's battle bag is given the eight Tools (a play that visits
-- every shop and chest has them), SABIN's and CYAN's techniques, MOG's
-- dances and LOCKE's event switches are set to the whole list before the
-- window opens.  Every seated member's BP is kept at 3 and MP at 999 and the
-- monsters' HP at 9,999 and their turns stopped (Stop): the property is the
-- drawing.
-- (SETZER's table and the SwdTech loadout are four rows at most: held to the same rule, they
-- never scroll.)
-- Controls: each other list scrolled with a boost accepted while it was scrolled.
-- Mutant listring (configure.py: the re-draw onto lines 0-3, the v0.56
-- placing) red at RULE rows.
local H = dofile("tools/tests/lib/ot6.lua")

local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local CMD = { tools = 0x09, blitz = 0x0A, bushido = 0x07, thief = 0x05, setzer = 0x0F, paint = 0x0D, rune = 0x0B,
  dance = 0x13, magic = 0x02 }
local FIXTURES = {
  { state = "build/states/wor_tomb_b1_hunt_b1.mss.lua", tag = "tomb", lists = { "tools", "blitz", "rune", "setzer" } },
  { state = "build/states/wor_umaro_hunt.mss.lua", tag = "umaro", lists = { "bushido", "dance", "magic" } },
  { state = "build/states/wor_ancient_hunt.mss.lua", tag = "ancient", lists = { "paint" } },
  { state = "build/states/wob_esper_mtn_hunt.mss.lua", tag = "mountain", lists = { "thief" } },
}

local SHORT = { setzer = true, bushido = true }
local function st() return H.readByte(MSTATE) end

-- ------------------------------------------------ the every-frame watch
local W = { list = nil, frames = 0, moving = 0, bad = 0, since = nil, stats = {} }
local prevBoost
emu.addEventCallback(function()
  local s = st()
  if not W.list or not H.battleActive() or H.readByte(MENU) == 0 then W.since = nil; return end
  local mode = W.list == "dance" and 0xDA or W.list == "magic" and 0x0E or H.readByte(0x6168)
  local rest = W.list == "dance" and 0x21 or W.list == "magic" and 0x0E or 0x30
  local scrolling = s == 0x17 or s == 0x18
  if not (s == rest or (scrolling and W.since)) then W.since = nil; return end
  W.since = W.since or H.frame
  local a = H.readByte(ACTOR) & 3
  local S = W.stats[W.list]
  local b = H.readByte(0x3E9D + a * 2)
  local scroll = H.readByte((mode == 0xDA and 0x8937 or mode == 0x0E and 0x8913 or 0x895F) + a)
  if prevBoost and b ~= prevBoost then
    S.boosts = S.boosts + 1
    if scroll > 0 then S.scrolledBoosts = S.scrolledBoosts + 1 end
  end
  prevBoost = b
  S.frames = S.frames + 1
  if scrolling then S.moving = S.moving + 1 end
  S.maxScroll = math.max(S.maxScroll, scroll)
  local bad = H.kitRows.check(mode, a, scrolling and (s == 0x17 and "down" or "up") or nil)
  if bad then
    S.bad = S.bad + 1
    W.bad = W.bad + 1
    if S.bad <= 4 then
      H.log(string.format("[listscroll] f%d %s: VIOLATION %s", H.frame, W.list, bad))
      if S.bad == 1 then H.screenshot("battle_listscroll_bad_" .. W.list) end
    end
  end
end, emu.eventType.endFrame)

-- ------------------------------------------------------------- the staging
local TOOLS = { 0xAA, 0xA4, 0xA3, 0xA5, 0xA6, 0xA7, 0xA8, 0xA9 }
local function keep()
  for s = 0, 3 do
    H.writeByte(0x3E9C + s * 2, 3)                      -- OT6's BP bank
    H.writeWord(0x3C08 + s * 2, 999)                    -- battle MP
  end
  for m = 0, 5 do
    if H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)     -- Stop (status 3)
    end
  end
end
local function stageLists()
  -- the Tools: cells of the battle bag ($2686, five bytes each: id, flags,
  -- targeting, quantity, equip), the AutoCrossbow's own record copied
  local rec
  for i = 0, 255 do
    if H.readByte(0x2686 + i * 5) == TOOLS[1] then rec = i end
  end
  if rec then
    local have, free = {}, {}
    for i = 0, 255 do
      local id = H.readByte(0x2686 + i * 5)
      have[id] = true
      if id == 0xFF then free[#free + 1] = i end
    end
    for _, id in ipairs(TOOLS) do
      if not have[id] then
        local i = table.remove(free, 1)
        for b = 1, 4 do H.writeByte(0x2686 + i * 5 + b, H.readByte(0x2686 + rec * 5 + b)) end
        H.writeByte(0x2686 + i * 5, id)
      end
    end
  end
  H.writeByte(0x1CF7, 0xFF)                             -- SwdTechs
  H.writeByte(0x1D28, 0xFF)                             -- Blitzes
  for i = 0, 7 do H.writeByte(0x267E + i, i) end        -- Dances (the window's cells)
  for _, sw in ipairs({ 0x1E, 0x1A, 0x79, 0x8D, 0xA0 }) do  -- the thief's later rows
    H.writeByte(0x1E80 + (sw >> 3), H.readByte(0x1E80 + (sw >> 3)) | (1 << (sw & 7)))
  end
end

-- ------------------------------------------------------- the walk (coroutine)
local function frame(pad) keep(); coroutine.yield(pad or {}) end
local function idle(n) for _ = 1, n do frame({}) end end
local function press(btn) for _ = 1, 4 do frame({ [btn] = true }) end idle(8) end
local function up(list)
  local rest = list == "dance" and 0x21 or list == "magic" and 0x0E or 0x30
  return st() == rest
end
local function openList(list, slot)
  local row
  for r = 0, 3 do if H.readByte(0x202E + slot * 12 + r * 3) == CMD[list] then row = r end end
  H.assertEq(row ~= nil, true, string.format("%s: slot %d has the command $%02X", list, slot, CMD[list]))
  for _ = 1, 20000 do
    local s = st()
    if H.readByte(MENU) ~= 0 and s ~= 0x01 then
      if (H.readByte(ACTOR) & 3) ~= slot then press(s == 0x05 and "x" or "b")
      elseif up(list) then idle(20); return
      elseif s == 0x05 then
        local cur = H.readByte(0x890F + slot) & 3
        press(cur == row and "a" or cur < row and "down" or "up")
      else press("b") end
    else frame({}) end
  end
  error(list .. ": the window never came up", 0)
end
local function scrollOf(list, slot)
  return H.readByte((list == "dance" and 0x8937 or list == "magic" and 0x8913 or 0x895F) + slot)
end
-- the pending boost back to 0
local function unboost(slot)
  for _ = 1, 6 do
    if H.readByte(0x3E9D + slot * 2) == 0 then return end
    press("l")
  end
end
local function toEnd(dir, n) for _ = 1, n do press(dir) end end

local function walkList(list, slot, n)
  local S = W.stats[list]
  openList(list, slot)
  W.list, prevBoost = list, nil
  -- every entry down to the end and back, a boost raised and taken back at each
  for _, dir in ipairs({ "down", "up" }) do
    for _ = 1, n do
      press(dir)
      press("r"); press("l")
    end
    H.progress(list .. ": every row, " .. dir)
  end
  -- R k frames before or after the Down (Up) that scrolls
  for _, dir in ipairs({ "down", "up" }) do
    for k = -5, 5 do
      for _, btn in ipairs({ "r", "l" }) do
        -- park on the window's last (first) row with a scroll to come
        toEnd(dir == "down" and "up" or "down", n)
        toEnd(dir, 3)
        if btn == "l" then press("r") end
        for f = math.min(0, k), math.max(0, k) + 4 do
          local pad = {}
          if f >= 0 and f < 4 then pad[dir] = true end
          if f >= k and f < k + 4 then pad[btn] = true end
          frame(pad)
        end
        idle(10)
        unboost(slot)
        H.progress(string.format("%s: %s, %s at %d", list, dir, btn, k))     -- (a case done, of 44 a list)
      end
    end
    -- the direction held through the list, R and L pulsed under it
    for _, gap in ipairs({ 3, 5, 7 }) do
      toEnd(dir == "down" and "up" or "down", n)
      local f = 0
      for _ = 1, 110 do
        local pad = { [dir] = true }
        local phase = (f // gap) % 4
        if phase == 0 then pad.r = true elseif phase == 2 then pad.l = true end
        frame(pad)
        f = f + 1
      end
      idle(10)
      unboost(slot)
      H.progress(string.format("%s: %s held, %d", list, dir, gap))
    end
  end
  toEnd("up", n); toEnd("down", 4); press("r")
  H.screenshot("battle_listscroll_" .. list)
  press("l")
  H.log(string.format("[listscroll] %s (slot %d, %d rows): %d frames read (%d of them scrolling), furthest scroll %d, "
    .. "%d boost changes, %d with the list scrolled, %d frame(s) wrong", list, slot, n, S.frames, S.moving,
    S.maxScroll, S.boosts, S.scrolledBoosts, S.bad))
  W.list = nil
  for _ = 1, 20 do if not up(list) then break end press("b") end
end

local function rowsOf(list, slot)
  local n = 0
  if list == "magic" then
    for i = 0, 53 do if H.readByte(0x208E + slot * 0x13C + (1 + i) * 4) ~= 0xFF then n = n + 1 end end
    return (n + 1) // 2
  end
  for i = 0, 7 do
    if (list == "dance" and H.readByte(0x267E + i) or H.readByte(0x4005 + i * 3)) ~= 0xFF then n = n + 1 end
  end
  return n
end

local function walks(f)
  stageLists()
  for _, list in ipairs(f.lists) do
    local slot
    for s = 0, 3 do
      if H.readByte(0x3ED8 + s * 2) < 0x0C then
        for r = 0, 3 do
          if H.readByte(0x202E + s * 12 + r * 3) == CMD[list]
              and (slot == nil or (list == "magic" and rowsOf(list, s) > rowsOf(list, slot))) then slot = s end
        end
      end
    end
    H.assertEq(slot ~= nil, true, f.tag .. ": a member has the list: " .. list)
    W.stats[list] = { frames = 0, moving = 0, bad = 0, boosts = 0, scrolledBoosts = 0, maxScroll = 0 }
    openList(list, slot)
    local n = rowsOf(list, slot)
    if not SHORT[list] then H.assertEq(n > 4, true, string.format("control: the %s list is longer than its window (%d rows)", list, n)) end
    walkList(list, slot, n)
  end
end

local steps = { H.waitFrames(20) }
for _, f in ipairs(FIXTURES) do
  local co
  steps[#steps + 1] = H.loadState(f.state)
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.paceToEncounter(f.tag, 0)
  steps[#steps + 1] = H.driveUntil(function() return co ~= nil and coroutine.status(co) == "dead" end, 200000, {
    H.call(function()
      if co == nil then co = coroutine.create(function() walks(f) end) end
      local ok, pad = coroutine.resume(co)
      if not ok then error(pad, 0) end
      H.setPad(pad or {})
    end),
  }, f.tag .. ": the lists walked")
  steps[#steps + 1] = H.release()
end
steps[#steps + 1] = H.call(function()
  for _, f in ipairs(FIXTURES) do
    for _, list in ipairs(f.lists) do
      local S = W.stats[list]
      H.assertEq(S.bad, 0, string.format("RULE rows: the %s list shows entries scroll..scroll+3 on every frame", list))
      H.assertEq(S.boosts > 0 and (SHORT[list] or (S.moving > 0 and S.scrolledBoosts > 0)), true, string.format("control: the %s list scrolled, and a "
        .. "boost moved with it scrolled (%d scrolling frames, %d boosts)", list, S.moving, S.scrolledBoosts))
    end
  end
end)
H.run({ maxFrames = 600000 }, steps)
