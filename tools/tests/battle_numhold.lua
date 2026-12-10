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
-- The screen check (M.hudScreenWatch) runs throughout, with its rule that no
-- drawn line moves under a numeral.  Mutant (configure.py): numhold (the
-- numerals' test masked to nothing), red at RULE hold.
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
  end),
})
