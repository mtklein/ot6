-- @suite slow
-- battle_landshow.lua -- what an action changes on the screen changes as it
-- lands, not as the battle computes it (#580).
--
-- v0.56 play: "debilitator has the same issue that celes did, showing the new
-- vulnerability at the beginning of the animation sequence rather than when
-- it logically is added towards the end."  The battle computes an action
-- hundreds of frames before its animation ends.  Hits (#539) and Celes's sign
-- (v0.56) already waited; a weakness the Debilitator adds, the point a Filch
-- or a Bestow banks, the arrow of Relm's Makeup and Masterpiece, and the
-- green of her Still Life and Underpainting did not.
--
-- Three fixtures, each into a random battle on its map, where a script of
-- actions is played through the menus (H.kitBattle), one at a time, everyone
-- else Defending.  For each, every monster's shield line (lead, count and its
-- uploaded tile, the weakness cells) and every party row's boost cell
-- are read from VRAM on every frame from the action's beginning:
--   RULE early: until the action lands (its first numeral, its message, a
--     Painter effect's star (Ot6PaintLands; battle_paintally holds the star
--     itself to the frame), or its script's end, whichever is first) no cell
--     shows anything but what it showed before (or nothing, while an effect
--     hides the layer);
--   RULE late: 40 frames after its script ends, the change it makes is shown.
-- The Debilitator's is also shown by the time its message is up (30 frames).
-- The audit's other displays run under the same rule: Scan's reveal, a
-- first hit's reveal, the shield the Break spell takes, Tint and Varnish (no
-- cell of their own).
-- SYNTHETIC (declared writes), so each action has something to show: the
-- monsters' HP held at 9,999 and their turns stopped, the party's MP at 999,
-- the
-- allies stopped while Relm's gift lands; the first monster's shields, weaknesses and what is known of them set
-- before each action, the party's points set to 1 before the first, and
-- Relm's rows and Terra's Break learned.
-- Mutants (configure.py): landweak, landpip, landgift, landpaint, each red at
-- RULE early on its own action; widegrow at RULE late on the fifth weakness.
local H = dofile("tools/tests/lib/ot6.lua")
local R = H.BATTLE_RELM
local TERRA, LOCKE, EDGAR, STRAGO, RELM = 0x00, 0x01, 0x04, 0x07, 0x08
local VR = emu.memType.snesVideoRam

-- what: "line" (a monster's line must change), "pip" (a party row's cell
-- must), or nil (nothing the player sees need change).  stage: the first
-- monster's { shields, classes, elements, known classes, known elements }.
local FIXTURES = {
  { state = "build/states/wor_tomb_b1_hunt_b1.mss.lua", tag = "tomb", acts = {
    { name = "Debilitator", who = EDGAR, cmd = 0x09, row = 0xA7, stage = { 5, 0x01, 0x01, 0x01, 0x01 }, what = "line",
      msg = true },
    -- #572: the line is full at four cells, and the fifth opens with the message too, the line placed again while
    -- the script still runs (the target's types and Fire come first in the order, so the added one is the fifth)
    { name = "Debilitator, a fifth weakness", who = EDGAR, cmd = 0x09, row = 0xA7,
      stage = { 5, 0x07, 0x01, 0x07, 0x01 }, what = "line", msg = true },
  } },
  { state = "build/states/wob_esper_mtn_hunt.mss.lua", tag = "mountain", acts = {
    { name = "Filch", who = LOCKE, cmd = 0x05, row = 0x57, stage = { 5, 0x01, 0x01, 0, 0 }, what = "pip", line = true },
    { name = "Bestow", who = LOCKE, cmd = 0x05, row = 0x58, ally = TERRA, what = "pip", pays = true },
    { name = "Scan", who = STRAGO, cmd = 0x02, spell = 0x18, stage = { 5, 0x01, 0x03, 0, 0 }, what = "line" },
    { name = "Fire, a first hit", who = TERRA, cmd = 0x02, spell = 0x00, stage = { 5, 0x01, 0x03, 0, 0 },
      what = "line" },
    { name = "Break", who = TERRA, cmd = 0x02, spell = 0x0C, stage = { 5, 0x01, 0x01, 0x01, 0x01 }, what = "line" },
  } },
  { state = "build/states/wor_ancient_hunt.mss.lua", tag = "ancient", acts = {
    { name = "Makeup", who = RELM, cmd = 0x0D, row = R.PORTRAIT, ally = TERRA, what = "pip", still = true },
    { name = "Masterpiece", who = RELM, cmd = 0x0D, row = R.MASTER, boost = 3, self = true, what = "pip",
      bank = 3, still = true },
    { name = "Still Life", who = RELM, cmd = 0x0D, row = R.STILL, stage = { 5, 0x3F, 0x01, 0x3F, 0x01 }, what = "line" },
    { name = "Underpainting", who = RELM, cmd = 0x0D, row = R.UNDER, stage = { 9, 0x3F, 0x01, 0x3F, 0x01 },
      what = "line" },
    { name = "the Fight that spends it", who = TERRA, cmd = 0x00, what = "line", pays = true },
    { name = "Tint", who = RELM, cmd = 0x0D, row = R.TINT, row2 = R.COLOUR, ally = TERRA },
    { name = "Varnish", who = RELM, cmd = 0x0D, row = R.VARNISH, ally = TERRA },
  } },
}

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local function firstMonster()
  for m = 0, 5 do
    if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then return m end
  end
end

-- ------------------------------------------------------------- the screen
-- { key = word }: "m<slot>:<cell>" a line's cells (-1 the lead, 0 the count
-- with the tile uploaded for it, 1 on the weaknesses), "p<row>" a boost cell.
-- While the lines are hidden (OT6_VEILED) their cells are blank, or hold what
-- the effect draws there itself
local function screen()
  local t = {}
  local veiled = H.hudVeiled()
  for m = 0, 5 do
    local a = H.readWord(H.shadowLine(m))
    if a ~= 0 then
      for c = -1, H.hudLast(m) do t["m" .. m .. ":" .. c] = veiled and 0x01EE or emu.readWord((a + c) * 2, VR) end
      t["m" .. m .. ":tile"] = H.readByte(0xEDC0 + m)
    end
  end
  for r = 0, 3 do
    if H.readByte(0x64D6 + r) ~= 0xFF then t["p" .. r] = emu.readWord((0x7834 + r * 0x40) * 2, VR) & 0xFF end
  end
  return t
end
local function blank(w) local lo = w & 0xFF; return lo == 0xEE or lo == 0xFF end
-- a cell as it was before the action: one past the fourth weakness that the
-- line did not have then (#572) was blank
local function was(t, k)
  if t[k] == nil and (tonumber(k:match("^m%d:(%d+)$")) or 0) > 4 then return 0x01EE end
  return t[k]
end

local numS, numM, msgAt, starAt = 0, 0, nil, nil
emu.addMemoryCallback(function() starAt = H.frame end, emu.callbackType.exec, H.sym("Ot6PaintLands"))
emu.addMemoryCallback(function() msgAt = H.frame end, emu.callbackType.exec, H.sym("GetAttackMsgPtr"))

local W = nil         -- the action watched: { p, seat, before, began, landed, how, over }
-- a boost cell that moves for a reason of its own: the actor's gives up the
-- points it pays as the action begins (a boost's; the one Bestow hands over,
-- p.pays; the gift a Fight spends), and the point a turn earned shows when its character's next window
-- opens (OT6_BPMARK's high nibble, #540)
local PIPS = H.sym("Ot6PipCellTbl") & 0x3FFFFF
local function pipAfter(w)          -- the cell with one point more
  for i = 0, 4 do if H.readRomByte(PIPS + i) == w then return H.readRomByte(PIPS + i + 1) end end
end
local owed, paidAt = 0, {}          -- OT6_BPMARK's owed points a frame ago; when a seat's was last shown
local function otherPip(k, w)
  if k:sub(1, 1) ~= "p" then return false end
  local seat = H.readByte(0x64D6 + tonumber(k:sub(2)))
  if seat == W.seat and ((W.p.boost or 0) > 0 or W.p.pays) then return true end
  -- the owed point shown: that one step of the cell, once; what the cell
  -- shows from then on is what the action's change is held against (a window
  -- that opened in the action used to excuse the cell for good, and Bestow's
  -- pip, seen on the merge with #583, was never counted).  A window that
  -- opened up to eight frames before the action began counts too: the party
  -- window's cell follows it by a few frames (v0.57's merge: RELM's opened at
  -- f5538, TERRA's Fire began at f5541, RELM's cell changed at f5542)
  if paidAt[seat] and paidAt[seat] >= W.began - 8 and w == pipAfter(W.before[k]) then
    paidAt[seat] = nil
    W.before[k] = w
    return true
  end
  return false
end
local done = 0
local last = nil      -- the screen a frame ago
emu.addEventCallback(function()
  if not H.battleActive() then last = nil; return end
  local now = screen()
  local mark = H.readByte(0xEEF1) >> 4
  for s = 0, 3 do if (owed & ~mark) >> s & 1 == 1 then paidAt[s] = H.frame end end
  owed = mark
  local s, m = H.readByte(0x632E), H.readByte(0x7B3D)
  local numeral = (s ~= numS and s ~= 0) or (m ~= numM and m ~= 0)
  numS, numM = s, m
  local busy = H.readByte(0x57BF) ~= 0
  if W and W.armed and not W.began and (H.readByte(0xEEF1) >> W.seat) & 1 == 1 then
    W.began, W.before, msgAt, starAt, W.busy = H.frame, last, nil, nil, false
    if W.p.still and W.p.ally and H.readByte(0x32CC + 2 * seatOf(W.p.ally)) ~= 0xFF then W.queued = true end
  end
  if W and W.began and not W.over then
    if W.busy == nil then W.busy = false end
    if W.p.msg and (H.frame == W.began + 30 or (W.landed and H.frame == W.landed + 20)) then
      H.screenshot("landshow_" .. W.p.name:gsub("%W", "") .. (W.landed and "_lands" or "_begins"))
    end
    if not W.landed then
      if numeral then W.landed, W.how = H.frame, "numeral"
      elseif msgAt then W.landed, W.how = H.frame, "message"
      elseif starAt then W.landed, W.how = H.frame, "star"
      elseif W.busy and not busy then W.landed, W.how = H.frame, "script end" end
    end
    if not W.landed then
      W.frames = (W.frames or 0) + 1
      for k, w in pairs(now) do
        local b = was(W.before, k)
        if b and w ~= b and not otherPip(k, w) and not (k:sub(1, 1) == "m" and not k:find("tile") and (blank(w))) then
          W.early = (W.early or 0) + 1
          if W.early <= 2 then
            H.log(string.format("[landshow] f%d VIOLATION %s: %s shows $%04X (was $%04X) %d frames into the action, "
              .. "before it lands", H.frame, W.p.name, k, w, b, H.frame - W.began))
            if W.early == 1 then H.screenshot("landshow_early_" .. W.p.name:gsub("%W", "")) end
          end
          break
        end
      end
    end
    -- the change the action makes, seen
    if not W.shown and W.p.what then
      for k, w in pairs(now) do
        local b = was(W.before, k)
        if b and w ~= b and k:sub(1, 1) == (W.p.what == "line" and "m" or "p") and not blank(w) and not otherPip(k, w)
        then W.shown, W.key = H.frame, k end
      end
    end
    if W.busy and not busy then W.ended = W.ended or H.frame end
    W.busy = busy
    if W.ended and H.frame >= W.ended + 40 then W.over = true end
  end
  last = now
end, emu.eventType.endFrame)

-- ------------------------------------------------------------- the staging
-- still: the others stopped too, so the gift finds an ally with no action
-- queued (a committed one's boost is frozen, and shows no arrow); the two
-- gifts come first in their battle, before any ally has been given a turn
local stopped = nil
local function hold(p)
  if p.still then
    for s = 0, 3 do
      if H.readByte(0x3ED8 + s * 2) ~= p.who then
        H.writeByte(0x3EF8 + s * 2, H.readByte(0x3EF8 + s * 2) | 0x10)
        H.writeWord(0x3218 + s * 2, 0x0100)     -- and its gauge empty ($3219 is 0 once full): a draw that fills it first
      end                                       --   (an early turn) queued the ally's Defend
    end
  end
  if not p.still and stopped then               -- the gifts are done: the allies move again
    for s = 0, 3 do H.writeByte(0x3EF8 + s * 2, H.readByte(0x3EF8 + s * 2) & 0xEF) end
  end
  stopped = p.still
  for s = 0, 3 do H.writeWord(0x3C08 + s * 2, 999) end
  for m = 0, 5 do
    if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3EF8 + 8 + m * 2, H.readByte(0x3EF8 + 8 + m * 2) | 0x10)        -- Stop
    end
  end
end
local function stage(t)
  local e = 8 + firstMonster() * 2
  H.writeByte(0x3E38 + e, t[1])                 -- shields, and the most it has
  H.writeByte(0x3E39 + e, t[1])
  H.writeByte(0x3E88 + e, 0)                    -- not broken
  H.writeByte(0x3E9C + e, t[2])                 -- type weaknesses
  H.writeByte(0x3BE0 + e, t[3])                 -- element weaknesses
  H.writeByte(0x3BE1 + e, 0)                    -- none halved, absorbed or nulled
  H.writeWord(0x3BCC + e, 0)
  H.writeByte(0x3E9D + e, t[4])                 -- what is known of each
  H.writeByte(0x3E89 + e, t[5])
end

local steps = { H.waitFrames(20) }
for _, f in ipairs(FIXTURES) do
  steps[#steps + 1] = H.loadState(f.state)
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function()
    for _, sw in ipairs({ R.SW[R.PORTRAIT], R.SW[R.STILL], R.SW[R.MASTER] }) do
      H.writeByte(0x1E80 + (sw >> 3), H.readByte(0x1E80 + (sw >> 3)) | (1 << (sw & 7)))
    end
    H.writeByte(0x1A6E + 54 * TERRA + 0x0C, 0xFF)               -- TERRA knows Break
    H.writeByte(0x1608 + 37 * RELM, math.max(H.readByte(0x1608 + 37 * RELM), 42))
  end)
  steps[#steps + 1] = H.paceToEncounter(f.tag, 0)
  steps[#steps + 1] = H.call(function() for s = 0, 3 do H.writeByte(0x3E9C + s * 2, 1) end end)
  for _, p in ipairs(f.acts) do
    local plan = {}
    steps[#steps + 1] = H.call(function()
      hold(p)
      if p.stage then stage(p.stage) end
      if p.bank then H.writeByte(0x3E9C + seatOf(p.who) * 2, p.bank) end
      local m = firstMonster()
      plan[1] = { who = p.who, cmd = p.cmd, row = p.row, row2 = p.row2, spell = p.spell, boost = p.boost or 0,
        self = p.self, slot = not (p.self or p.ally) and m or nil }
      if p.ally then plan[1].allySeat = seatOf(p.ally) end
      W = { p = p, seat = seatOf(p.who) }
      H.vars.kit = {}
    end)
    steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 30000,
      planDone = function()
        hold(p)
        if #(H.vars.kit or {}) > 0 then W.armed = true end
        return W.over
      end, giveUp = function() hold(p); if #(H.vars.kit or {}) > 0 then W.armed = true end; return W.over end })
    steps[#steps + 1] = H.call(function()
      H.assertEq(W.over, true, p.name .. ": played, and followed past its script's end")
      H.assertEq(W.queued == nil, true, p.name .. ": precondition: the ally it is given to has no action queued")
      H.log(string.format("[landshow] %s: began f%d, landed f%d (%s), script end f%d, its change shown %s (%s); %d "
        .. "frames watched before it landed, %d early", p.name, W.began, W.landed, W.how, W.ended, tostring(W.shown),
        tostring(W.key), W.frames or 0, W.early or 0))
      H.screenshot("landshow_" .. p.name:gsub("%W", ""))
      H.assertEq(W.early or 0, 0, string.format("RULE early: %s changes nothing on the screen before it lands", p.name))
      if p.what then
        H.assertEq(W.shown ~= nil, true, string.format("RULE late: %s's change is shown by 40 frames after its "
          .. "script ends", p.name))
      end
      if p.msg then
        H.assertEq(W.how, "message", p.name .. ": it lands on its message")
        H.assertEq(W.shown <= W.landed + 30, true, string.format("RULE late: %s's change is on the screen with its "
          .. "message (f%d, shown f%d)", p.name, W.landed, W.shown))
      end
      H.assertEq((W.frames or 0) > 30, true, "control: frames were watched between its beginning and its landing")
      for s = 0, 3 do H.writeByte(0x3EF8 + s * 2, H.readByte(0x3EF8 + s * 2) & 0xEF) end
      done = done + 1
    end)
  end
end
steps[#steps + 1] = H.call(function()
  local n = 0
  for _, f in ipairs(FIXTURES) do n = n + #f.acts end
  H.assertEq(done, n, "every action of the list played")
end)
H.run({ maxFrames = 400000 }, steps)
