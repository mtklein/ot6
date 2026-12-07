-- @suite savestate=wob_esper_mtn_hunt
-- battle_paintcanvas.lua -- Relm's Painter rows draw their own subject, and
-- no canvas on an ally (#586).
--
-- v0.56 play: "when using Portrait against a group of 5 Slurm, a weird orange
-- shape draws over and around Relm, and flickers."  Her rows play Sketch's
-- animation, which draws the monster whose slot the script names ($b7).  Only
-- Sketch ever wrote it, so a row drew whatever the action before had left
-- there: in this battle $8F, a spell-list cell's address, and graphics id
-- $FFFF, the out-of-range load behind FF6's own Sketch bug.  The shape was
-- that load's tiles.
--
-- From wob_esper_mtn_hunt into a random battle whose formation is staged
-- (declared: $11E0 as LoadBattleProp runs, before any graphics load) as the
-- mountain's own five Slurms (166), and again as one monster alone (170),
-- from the front both times ($201F as InitBattleType runs: on v0.57's line the
-- draw was a side attack, whose monsters stand further right, and a shield
-- line's last cell lay in the part of the screen the pixel check reads,
-- build/attempts/wt/v057-rc/paintcanvas_red.log),
-- RELM plays through her list: Makeup on LOCKE, the same with R
-- pressed (a boost it refuses), and Still Life on a monster.  A row on an ally
-- has its own effect since (ot6_paintfx.asm, battle_paintally).  The last byte
-- the action before left in $b7 is written as $8F as her action begins, so
-- the stale subject is the reported one whatever the draw.  Read on every
-- frame of each action:
--   RULE canvas: on Makeup Sketch's canvas never opens, and nothing is drawn
--     between the monsters and the party (the screen's pixels there, outside
--     every sprite's box, are the frame's before the action);
--   RULE subject: Still Life's canvas shows the monster she painted: the
--     graphics id AnimType_2f loads is her target's;
--   RULE memory: the battle's item list ($2686) and the party's records and
--     items ($1600-$1FFF) are byte for byte what they were (the Sketch bug's
--     damage).
-- Control: Still Life's canvas is seen by the same pixel check.
-- Mutant canvas (configure.py: Makeup plays Sketch's canvas) red at RULE canvas.
local H = dofile("tools/tests/lib/ot6.lua")
local R = H.BATTLE_RELM
local LOCKE, RELM = 0x01, 0x08
local OAM = emu.memType.snesSpriteRam
local X0, X1, Y0, Y1 = 152, 239, 56, 147       -- right of the monsters and their shield lines

local function seatOf(c) for s = 0, 3 do if H.readByte(0x3ED8 + s * 2) == c then return s end end end
local form, front = nil, false
local lb, ibt = H.sym("LoadBattleProp"), H.sym("InitBattleType")
emu.addMemoryCallback(function()
  if front then H.writeByte(0x201F, 0); front = false end
end, emu.callbackType.exec, ibt, ibt)
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, lb, lb)

-- ------------------------------------------------------------- the pixels
local function boxes(mask)
  for i = 0, 111 do
    local x, y = emu.read(i * 4, OAM), emu.read(i * 4 + 1, OAM)
    local hi = (emu.read(512 + i // 4, OAM) >> ((i % 4) * 2)) & 3
    local size = hi >= 2 and 32 or 16
    if (hi & 1) == 1 then x = x - 256 end
    if y < 0xE0 then
      for yy = math.max(Y0, y), math.min(Y1, y + size + 1) do
        for xx = math.max(X0, x - 1), math.min(X1, x + size) do mask[yy * 256 + xx] = true end
      end
    end
  end
end
local function grab()
  local buf, top = emu.getScreenBuffer(), 0
  if #buf >= 256 * 239 then top = 7 end        -- (the buffer's overscan lines)
  local t = {}
  for y = Y0, Y1 do
    for x = X0, X1 do t[y * 256 + x] = buf[(y + top) * 256 + x + 1] end
  end
  return t
end

local W, ref, refMask = nil, nil, nil
local at = H.sym("AnimType_2f")
emu.addMemoryCallback(function()
  if not W then return end
  local p = H.readWord(0x76)
  W.row, W.subject = H.readByte(p + 2), H.readByte(p + 3)
  W.id = H.readWord(0x2001 + 2 * W.subject)
end, emu.callbackType.exec, at, at)
local exec = H.sym("Ot6PaintExec")
emu.addMemoryCallback(function() if W then H.writeByte(0xB7, 0x8F) end end, emu.callbackType.exec, exec, exec)
emu.addEventCallback(function()
  if not H.battleActive() or not W then ref = nil; return end
  local begun = (H.readByte(0xEEF1) >> W.seat) & 1 == 1
  local busy = H.readByte(0x57BF) ~= 0
  if not begun and not W.began then
    ref, refMask = grab(), {}
    boxes(refMask)
    return
  end
  W.began = W.began or H.frame
  if busy then W.busy = true end
  if W.busy and not busy then W.over = W.over or H.frame end
  if W.over then return end
  local now, mask, n = grab(), {}, 0
  boxes(mask)
  for k, v in pairs(now) do
    if v ~= ref[k] and not mask[k] and not refMask[k] then n = n + 1 end
  end
  W.frames = W.frames + 1
  W.most = math.max(W.most, n)
  if n > 0 then
    W.drawn = W.drawn + 1
    if W.drawn == 30 then H.screenshot("paintcanvas_" .. W.tag) end
  end
end, emu.eventType.endFrame)

-- ------------------------------------------------------------- the memory
local function block()
  local t = {}
  for a = 0x2686, 0x2B85 do t[a] = H.readByte(a) end
  for a = 0x1600, 0x1FFF do t[a] = H.readByte(a) end
  return t
end
local PLAY = { [0x1863] = true, [0x1864] = true, [0x1865] = true, [0x1866] = true }   -- the play clock

local function hold()
  for s = 0, 3 do
    H.writeWord(0x3C08 + s * 2, 999)
    if H.readByte(0x3ED8 + s * 2) ~= RELM then H.writeByte(0x3EF8 + s * 2, H.readByte(0x3EF8 + s * 2) | 0x10) end
  end
  for m = 0, 5 do
    if (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then
      H.writeWord(0x3BFC + m * 2, 9999)
      H.writeByte(0x3F00 + m * 2, H.readByte(0x3F00 + m * 2) | 0x10)
    end
  end
end

local steps = { H.call(H.renderAlways), H.waitFrames(20) }
for _, b in ipairs({ { form = 166, n = 5, tag = "slurms" }, { form = 170, n = 1, tag = "one" } }) do
  steps[#steps + 1] = H.loadState("build/states/wob_esper_mtn_hunt.mss.lua")
  steps[#steps + 1] = H.waitFrames(30)
  steps[#steps + 1] = H.call(function()
    form, front = b.form, true
    local sw = R.SW[R.STILL]
    H.writeByte(0x1E80 + (sw >> 3), H.readByte(0x1E80 + (sw >> 3)) | (1 << (sw & 7)))      -- Still Life learned
  end)
  steps[#steps + 1] = H.paceToEncounter(b.tag, 0)
  steps[#steps + 1] = H.call(function()
    local n = #H.formationSpecies()
    H.log(string.format("[canvas] %s: formation %d, %d monster(s)", b.tag, b.form, n))
    if b.n then H.assertEq(n, b.n, "control: the staged formation stands") end
    H.assertEq(H.readByte(0x201F), 0, "control: a front attack")
  end)
  for _, a in ipairs({ { name = "Makeup", row = R.PORTRAIT }, { name = "Makeup, R pressed", row = R.PORTRAIT, listR = 1 },
                       { name = "Still Life", row = R.STILL } }) do
    local plan, mem, target = {}, nil, nil
    steps[#steps + 1] = H.call(function()
      hold()
      H.writeByte(0xEF0E, 0)                        -- no ally holds a gift already
      for s = 0, 3 do H.writeByte(0x3E9D + s * 2, 0) end
      H.writeByte(0x3E9C + seatOf(RELM) * 2, 3)
      for m = 0, 5 do
        if target == nil and (H.readByte(0x3AA8 + m * 2) & 1) == 1 and H.readWord(0x3BFC + m * 2) > 0 then target = m end
      end
      plan[1] = { who = RELM, cmd = R.CMD, row = a.row, boost = 0, listR = a.listR }
      if a.row == R.STILL then plan[1].slot = target else plan[1].allySeat = seatOf(LOCKE) end
      mem = block()
      W = { tag = b.tag .. "_" .. a.name:gsub("%W", ""), seat = seatOf(RELM), frames = 0, most = 0, drawn = 0 }
    end)
    local function over() hold(); return W.over ~= nil and H.frame > W.over + 30 end
    steps[#steps + 1] = H.kitBattle(plan, { untilPlanDone = true, idle = "defend", care = false, maxFrames = 20000,
      planDone = over, giveUp = over })
    steps[#steps + 1] = H.call(function()
      H.log(string.format("[canvas] %s, %s: %s; %d frames, pixels drawn on %d of them, %d at most", b.tag, a.name,
        W.row and string.format("row $%02X, subject $%02X (graphics id $%04X)", W.row, W.subject, W.id) or "no canvas",
        W.frames, W.drawn, W.most))
      local now, bad = block(), 0
      for k, v in pairs(mem) do
        if now[k] ~= v and not PLAY[k] then
          bad = bad + 1
          if bad <= 4 then H.log(string.format("[canvas] $%04X: %02X -> %02X", k, v, now[k])) end
        end
      end
      H.assertEq(W.frames > (a.row == R.STILL and 200 or 100), true, "control: the animation's frames were read")
      if a.row == R.STILL then
        H.assertEq(W.subject, target, "RULE subject: Still Life's canvas names the monster painted")
        H.assertEq(W.id, H.formationSpecies()[1] and H.readWord(0x2001 + 2 * target), "RULE subject: its graphics")
        H.assertEq(W.drawn > 30, true, "control: the pixel check sees a canvas (the painted monster's)")
      else
        H.assertEq(W.drawn, 0, string.format("RULE canvas: %s (%s) draws nothing between the monsters and the party",
          a.name, b.tag))
        H.assertEq(W.row, nil, string.format("RULE canvas: %s (%s) opens no canvas", a.name, b.tag))
      end
      H.assertEq(bad, 0, "RULE memory: the bag and the party's records are untouched")
      W = nil
    end)
  end
end
H.run({ maxFrames = 200000 }, steps)
