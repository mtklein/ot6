-- @suite savestate=kolts_cave
-- battle_numhold.lua -- a shield line that stands drawn keeps its place while a
-- damage numeral is up (v0.59, wt/v059-numeral).
--
-- gen_kolts' South Figaro fight (formation $00B) stopped on the screen check:
-- a monster's line had been placed a row off its own, clear of a neighbour's;
-- the neighbour died, and on the first quiet tick the builder put the line back
-- on its own row, under the numeral resting above it.  The numeral's lift holds
-- it above the line where the line stands, but its sprite reaches the screen a
-- frame after the flush has moved the line: for that frame the line covered the
-- numeral (build/attempts/wt/v059-numeral/).  Now, with a numeral up, a drawn
-- line keeps its place while that is still one of its rows and clear, and is
-- placed again once no numeral is up (Ot6BgHudTick @quiet, Ot6HudPlace).
--
-- Formation $00B (DECLARED), in Mt. Kolts' cave, a front attack (DECLARED).
-- The line placed off its own row, b, and the lower slot's line beside it, a,
-- are found from the lines as they stand.  a's HP is made 1 and everyone else's
-- held (DECLARED); EDGAR's AutoCrossbow hits them all through the menus.
--   RULE hold: b's line does not move on a frame a damage numeral is up;
--   RULE back: once none is, b is on its own row again (within 900 frames);
--   control: a died, and the builder held b's place for a numeral (OT6_LK_PLACE
--     bit 2) on some frame.
--   RULE return (v0.65): a line placed while its body's numeral is already at
--     rest comes up with the numeral above it.  With the next AutoCrossbow
--     confirmed, b's body is taken off the screen (DECLARED: its bit of
--     w7e61ab), so its line closes on a quiet tick, and shown again once the
--     hit is worked out and its script runs, as a monster brought on by one
--     script and hit by the next, no quiet tick between them.  The line comes
--     back on the first quiet tick, which is the numeral's frame 18 to 21 of 64
--     here, its bounce not quite over; a hit with a second swing to come is
--     later.  So the scripts' flag (OT6_SCRIPTBUSY) is held as each HUD tick
--     begins (DECLARED): up until the numeral is at rest, then down.  While the
--     line is drawn the numeral's digits in OAM are above it.  Control: the
--     lift before the line's first picture ran with no line and the numeral at
--     rest where vanilla has it, on the line to come.
-- The screen check (M.hudScreenWatch) runs throughout, with its rule that no
-- drawn line moves under a numeral.  Mutants (configure.py): numhold (the
-- numerals' test masked to nothing), red at RULE hold; numreturn (a numeral
-- whose body has no line left at vanilla's place), red at RULE return.
local H = dofile("tools/tests/lib/ot6.lua")
local FORM, EDGAR = 0x00B, 0x04
local LK_POS, LK_PLACE = 0xEF50, 0xEF5F

local form = FORM
emu.addMemoryCallback(function()
  if form then H.writeWord(0x11E0, form); form = nil end
end, emu.callbackType.exec, H.sym("LoadBattleProp"), H.sym("LoadBattleProp"))
emu.addMemoryCallback(function()
  if H.readByte(0x201F) ~= 0 then H.writeByte(0x201F, 0) end
end, emu.callbackType.exec, H.sym("InitBattleType"), H.sym("InitBattleType"))

local victim, held = nil, false
emu.addEventCallback(function()
  if not held or not H.battleActive() then return end
  for c = 0, 3 do if H.readWord(0x3BF4 + 2 * c) > 0 then H.writeWord(0x3BF4 + 2 * c, 999); H.writeWord(0x3C08 + 2 * c, 500) end end
  for m = 0, 5 do if m ~= victim and H.readWord(0x3BFC + 2 * m) > 0 then H.writeWord(0x3BFC + 2 * m, 30000) end end
end, emu.eventType.startFrame)

local function drawn(k) return H.readWord(H.HUD_SHADOW + 14 * k + 2) end
local function rowOf(a) return ((a - 0x5400) >> 5) & 31 end
-- the row the builder starts a line's search from (Ot6HudPlace: the sprite's
-- last row rounded up, within the field)
local function ownRow(k)
  local r = (H.readByte(LK_POS + 2 * k + 1) + 7) & 0xF8
  if r >= H.HUD_FIELD_ROWS * 8 then r = (H.HUD_FIELD_ROWS - 1) * 8 end
  if r < H.HUD_FIELD_TOP * 8 then r = H.HUD_FIELD_TOP * 8 end
  return r // 8
end
local function numeralUp()
  return (H.readByte(0x631a) | H.readByte(0x631b) | H.readByte(0x631c) | H.readByte(0x631d)) & 0x7F ~= 0
end

-- RULE return's body and what its numeral did
local ret = nil
local function numeralOf(k)      -- a numeral thread on body k and its frame, or nil
  for i = 0, 3 do
    if H.readByte(0x631a + i) & 0x7F ~= 0 and H.readByte(0x631e + i) == 4 + k then
      return i, H.readByte(0x6322 + i)
    end
  end
end
emu.addEventCallback(function()
  if not ret or not H.battleActive() then return end
  local busy = H.readByte(0x57BF) ~= 0
  if ret.phase == "wait" and ret.confirmed and H.frame >= ret.confirmed + 6 then
    ret.phase = "hide"
  end
  if ret.phase == "hide" and ret.closed and busy and ret.hit then
    ret.phase, ret.shownAt = "shown", H.frame
    H.writeByte(0x61AB, H.readByte(0x61AB) | (1 << ret.k))
    H.log(string.format("[numhold] f%d body %d shown again, the script running", H.frame, ret.k))
  elseif ret.phase == "hide" then
    H.writeByte(0x61AB, H.readByte(0x61AB) & ~(1 << ret.k) & 0xFF)
  end
end, emu.eventType.startFrame)
local REST = 40                  -- a numeral's frames, its bounce over (DmgNumBounceTbl: 38)
local script = 0                 -- the flag as the scripts have it
emu.addMemoryCallback(function() script = 1 end, emu.callbackType.exec, H.sym("Ot6ScriptBegin_ext"),
  H.sym("Ot6ScriptBegin_ext"))
emu.addMemoryCallback(function() script = 0 end, emu.callbackType.exec, H.sym("Ot6ScriptEnd_ext"),
  H.sym("Ot6ScriptEnd_ext"))
emu.addMemoryCallback(function()
  if not ret or ret.phase ~= "shown" or ret.over then return end
  local i, n = numeralOf(ret.k)
  if ret.back then
    ret.over = true
    H.writeByte(0x57BF, script)
  else
    H.writeByte(0x57BF, (i and n >= REST) and 0 or 1)
  end
end, emu.callbackType.exec, H.sym("Ot6BgHud_ext"), H.sym("Ot6BgHud_ext"))
emu.addMemoryCallback(function()
  if not ret or ret.phase ~= "shown" or H.readByte(0x3A) ~= 4 + ret.k then return end
  if H.readWord(H.HUD_SHADOW + 14 * ret.k) == 0 then
    ret.bare = { f = H.frame, y = H.readByte(0x38) - H.readByte(0x3C) }
  end
end, emu.callbackType.exec, H.sym("Ot6NumLift_ext"), H.sym("Ot6NumLift_ext"))
emu.addEventCallback(function()
  if not ret or not H.battleActive() then return end
  local k = ret.k
  if ret.fight and H.readWord(0x3BFC + 2 * k) < 30000 then ret.hit = true end   -- (the AutoCrossbow's hit worked out)
  if ret.phase == "hide" and drawn(k) == 0 and H.readWord(H.HUD_SHADOW + 14 * k) == 0 and not ret.closed
      and H.readByte(0x57BF) == 0 then
    ret.closed = H.frame
    H.log(string.format("[numhold] f%d body %d's line closed", H.frame, k))
  end
  if ret.phase ~= "shown" then return end
  local at, i = drawn(k), numeralOf(k)
  if at ~= 0 and not ret.back then
    ret.back, ret.top, ret.num = H.frame, rowOf(at) * 8 - 11, i ~= nil
    H.log(string.format("[numhold] f%d body %d's line back at $%04X (row %d)%s; the last lift with no line f%s, "
      .. "vanilla's place y %s, the line lets it no lower than %d", H.frame, k, at, rowOf(at),
      i and ", its numeral up" or "", ret.bare and ret.bare.f or "-", ret.bare and ret.bare.y or "-", ret.top))
  end
  if at == 0 or not i then return end
  local oam, T = emu.memType.snesSpriteRam, H.readRomByte((H.sym("_c2e394") & 0x3FFFFF) + i)
  for o = 0, 127 do
    local y, t = emu.read(o * 4 + 1, oam), emu.read(o * 4 + 2, oam)
    if y < 224 and (t == T or t == T + 2) and emu.read(o * 4 + 3, oam) & 1 == 0 then
      ret.seen = (ret.seen or 0) + 1
      if y > rowOf(at) * 8 - 11 and not ret.bad then
        ret.bad = string.format("f%d y %d, its line on row %d lets it no lower than %d", H.frame, y, rowOf(at),
          rowOf(at) * 8 - 11)
        H.log("[numhold] body " .. k .. "'s numeral on its line: " .. ret.bad)
      end
    end
  end
end, emu.eventType.endFrame)

local b, watch = nil, nil
emu.addEventCallback(function()
  if not watch or not H.battleActive() then return end
  local a = drawn(b)
  if H.readByte(LK_PLACE) & 4 ~= 0 then watch.held = (watch.held or 0) + 1 end
  if a ~= watch.at and a ~= 0 then
    watch.moves[#watch.moves + 1] = { f = H.frame, from = watch.at, to = a, num = numeralUp() }
    H.log(string.format("[numhold] f%d line %d moved from $%04X (row %d) to $%04X (row %d)%s", H.frame, b, watch.at,
      rowOf(watch.at), a, rowOf(a), numeralUp() and ", a numeral up" or ""))
    watch.at = a
  end
  if H.readWord(0x3BFC + 2 * victim) == 0 and not watch.died then watch.died = H.frame end
end, emu.eventType.endFrame)

H.run({ maxFrames = 40000 }, {
  H.call(H.hudScreenWatch),
  H.loadState("build/states/kolts_cave.mss.lua"),
  H.waitFrames(10),
  H.paceToEncounter("numhold", 0),
  H.waitUntil(function() return H.battleActive() end, 3000, "the battle is up", 5),
  H.waitUntil(function()
    local n = 0
    for k = 0, 5 do if drawn(k) ~= 0 then n = n + 1 end end
    return n >= 2
  end, 1800, "the lines drawn", 5),
  H.waitFrames(60),
  H.lazy(function()
    H.assertEq(H.readWord(0x11E0) & 0x3FF, FORM, "control: the formation is $00B")
    -- b: a line off its own row; a: a lower slot's line on the row b's own
    local found = {}
    for k = 0, 5 do
      local d = drawn(k)
      found[#found + 1] = string.format("%d:$%04X row %d own %d", k, d, d ~= 0 and rowOf(d) or -1, ownRow(k))
      if d ~= 0 and not b and rowOf(d) ~= ownRow(k) then
        for j = 0, k - 1 do
          local e = drawn(j)
          if e ~= 0 and rowOf(e) == ownRow(k) then b, victim = k, j end
        end
      end
    end
    H.log("[numhold] the lines: " .. table.concat(found, ", "))
    H.assertEq(b ~= nil, true, "control: a line stands off its own row beside a lower slot's line")
    H.log(string.format("[numhold] line %d stands on row %d, its own %d, by line %d's: monster %d made to die", b,
      rowOf(drawn(b)), ownRow(b), victim, victim))
    H.writeWord(0x3BFC + 2 * victim, 1)
    held = true
    watch = { at = drawn(b), moves = {} }
    return H.kitBattle({ { who = EDGAR, cmd = 0x09, row = 0xAA, boost = 0 } },
      { idle = "defend", care = false, maxFrames = 6000, untilPlanDone = true })
  end),
  H.driveUntil(function() return rowOf(drawn(b)) == ownRow(b) end, 900, { H.waitFrames(1) },
    "the line back on its own row", 1),
  H.waitFrames(2),
  H.call(function()
    local bad
    for _, m in ipairs(watch.moves) do if m.num and not bad then bad = m end end
    H.log(string.format("[numhold] monster %d died at f%s; line %d held for a numeral on %d frames; moved %d times",
      victim, tostring(watch.died), b, watch.held or 0, #watch.moves))
    H.assertEq(watch.died ~= nil, true, "control: the monster beside it died")
    H.assertEq(bad == nil, true, string.format("RULE hold: line %d does not move while a damage numeral is up%s", b,
      bad and string.format(" (f%d, $%04X to $%04X)", bad.f, bad.from, bad.to) or ""))
    H.assertEq(rowOf(drawn(b)), ownRow(b), "RULE back: the line is on its own row again")
    H.assertEq((watch.held or 0) > 0, true, "control: the builder held the line's place for a numeral")
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
    watch = nil
    ret = { k = b, phase = "wait" }
  end),
  H.lazy(function()
    ret.fight = true
    return H.kitBattle({ { who = EDGAR, cmd = 0x09, row = 0xAA, boost = 0,
        confirmWhen = function() ret.confirmed = H.frame; return true end } },
      { idle = "defend", care = false, maxFrames = 6000, untilPlanDone = true })
  end),
  H.waitUntil(function() return ret.back ~= nil end, 1800, "the body's line back", 1),
  H.waitFrames(8),
  H.call(function()
    H.assertEq(ret.bare ~= nil and ret.num and ret.back - ret.bare.f <= 2 and ret.bare.y > ret.top, true,
      "control: the line came back under a numeral at rest where vanilla has it, on the line")
    H.assertEq((ret.seen or 0) > 0, true, "control: the numeral seen in OAM with the line drawn")
    H.assertEq(ret.bad == nil, true, "RULE return: the numeral stands above the line that comes back under it ("
      .. tostring(ret.bad) .. ")")
    H.assertEq(H.hudScreen.bad, 0, "the screen check: no violation")
  end),
})
