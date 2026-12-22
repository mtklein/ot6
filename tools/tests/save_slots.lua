-- @suite slow
-- save_slots.lua -- save slots 1 and 2: each keeps its own codex page, esper
-- ranks and game, and no slot's pages bleed into another's
-- (coverage-v064 risk 1: the line saves and loads only slot 3, so
-- Ot6CodexSaveAs's slot 1/2 arms, Ot6EsperSaveAs's and
-- Ot6EsperCopySlotToLive's slot 1/2 loops and Ot6CodexLoaded's slot 1/2
-- arms ran in no play).
--
-- Played: Continue thamasa-done-v1 (slot 3; TERRA, LOCKE and STRAGO wear
-- espers) on the World of Balance outside Thamasa, whose battles pay Magic
-- Points (Narshe's first formations pay none: narshe-mission-v1's eight
-- battles there moved no esper count).  Then, through the real Save
-- UI, the title's Continue and random battles fought out:
--   1. save into slot 1 (Save As 3 -> 1);
--   2. battles until one pays an esper-wearer (the live page now ahead of
--      slot 1's), then save into slot 2 (Save As 1 -> 2);
--   3. battles again, until the live page is ahead of slot 2's (progress
--      never saved);
--   4. the console's Reset, the title, Continue slot 1, save it again
--      into slot 1 (a player's everyday save: Ot6CodexSaveAs copies
--      nothing), one battle;
--   5. the console's Reset, the title, Continue slot 2, save it again
--      into slot 2, one battle;
--   6. from that game, save into slot 3 (2 -> 3), then slot 2 (3 -> 2, the
--      game now slot 3's), then slot 1 (2 -> 1): with steps 1, 2 and 4
--      (3 -> 1, 1 -> 2, 1 -> 3), every Save As arm between two slots.
-- Asserted at every save: the destination's codex page is the source's
-- (magic and both tables), its reserves zero; its esper page is the live
-- page, signed; the other two slots' pages hold what they held.  At every
-- Continue: Ot6CodexLoaded ran with the slot, the codex page it ensured is
-- the slot's, the live esper page is that slot's word for word (and not
-- the other's, nor the progress never saved), and the game is the slot's
-- (its gil).  In every battle: Ot6CodexEnsure is handed only the loaded
-- slot's page.  And every write into the OT6 battery bank ($316000-$317FFF)
-- is held to its moment: a save writes only its destination's two pages, a
-- battle only the active codex page and the live esper page, a Continue
-- only the live page (and its own codex page).
-- Negative controls (configure.py): mutants that load slot 1's esper page
-- for slot 2 (slot2load), slot 2's for slot 1 (slot1load), save slot 2's
-- esper page into slot 1's (slot2save), copy a codex page meant for slot 1
-- into slot 2's (codex1), and ensure page 1 for a slot 2 load (loadarm2).
-- Writes: the console's Reset (twice); tools/state_write_waivers.txt.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local CODEX, ESPER = 0x316000, 0x317000
local STRIDE, LIVE = 0x400, 0x317C00
local CODEX_USED = 0x310               -- magic + elements + classes
local ESPER_COPY = 0x2B4               -- magic + reserve + 13 rows of 26 words
local ESPER_CTR = 0x10
local NCTR = 13 * 26

local function sram(a) return emu.read(a, emu.memType.snesMemory) end
local function sramW(a) return sram(a) | (sram(a + 1) << 8) end
local function codexPage(s) return CODEX + (s - 1) * STRIDE end
local function esperPage(s) return ESPER + (s - 1) * STRIDE end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function gil() return H.readByte(0x1860) | (H.readByte(0x1861) << 8) | (H.readByte(0x1862) << 16) end

local function snap(base, n)
  local t = {}
  for i = 0, n - 1 do t[i] = sram(base + i) end
  return t
end
local function counters(base)
  local t = {}
  for i = 0, NCTR - 1 do t[i] = sramW(base + ESPER_CTR + i * 2) end
  return t
end
local function same(a, b, n) for i = 0, n - 1 do if a[i] ~= b[i] then return false end end return true end
local function firstDiff(a, b, n) for i = 0, n - 1 do if a[i] ~= b[i] then return i end end return nil end

-- ------------------------------------------------------------ the hooks --
local hits = { loaded = {}, saved = nil }
local ensures = {}                     -- the pages Ot6CodexEnsure was handed this phase
local phase, writes = "boot", {}       -- the battery-bank writes this phase, by page
local function region(a)
  if a >= LIVE then return "live" end
  if a >= ESPER then return "esper" .. ((a - ESPER) // STRIDE + 1) end
  local p = (a - CODEX) // STRIDE + 1
  return p == 4 and "codex-new" or ("codex" .. p)
end
local function arm()
  local l = H.sym("Ot6CodexLoaded")
  emu.addMemoryCallback(function()
    hits.loaded[#hits.loaded + 1] = emu.getState()["cpu.a"] & 0xFF
  end, emu.callbackType.exec, l, l)
  local e = H.sym("Ot6CodexEnsure")
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFFFF
    ensures[x] = (ensures[x] or 0) + 1
  end, emu.callbackType.exec, e, e)
  local s = H.sym("CopyGameDataToSRAM")
  emu.addMemoryCallback(function() hits.saved = emu.getState()["cpu.a"] & 0x03 end, emu.callbackType.exec, s, s)
  emu.addMemoryCallback(function(addr)
    local r = region(addr & 0xFFFFFF)
    writes[r] = (writes[r] or 0) + 1
  end, emu.callbackType.write, CODEX, 0x317FFF)
end
local function begin(name)
  return H.call(function() phase, writes, ensures = name, {}, {} end)
end
-- every write this phase landed in one of `allowed`
local function onlyWrote(tag, allowed)
  local ok = {}
  for _, r in ipairs(allowed) do ok[r] = true end
  local seen = {}
  for r, n in pairs(writes) do
    seen[#seen + 1] = r .. "=" .. n
    H.assertEq(ok[r] == true, true, string.format("%s: no write lands in %s's page (%d did)", tag, r, n))
  end
  table.sort(seen)
  H.log(string.format("[slots] %s: battery-bank writes %s", tag, #seen > 0 and table.concat(seen, " ") or "none"))
end
local function onlyEnsured(tag, s)
  local seen = {}
  for x, n in pairs(ensures) do
    seen[#seen + 1] = string.format("$%04X=%d", x, n)
    H.assertEq(x, (s - 1) * STRIDE, string.format("%s: Ot6CodexEnsure is handed slot %d's page", tag, s))
  end
  H.log(string.format("[slots] %s: Ot6CodexEnsure pages %s", tag, table.concat(seen, " ")))
  return #seen
end

-- ----------------------------------------------------- the world's walk --
local A, B
local function lanes()
  return H.call(function()
    local x, y = H.worldX(), H.worldY()
    local function plain(tx, ty) return (H.worldTileProp(tx, ty) & 0x50) == 0x40 end
    A, B = { x, y }, nil
    for _, d in ipairs({ { -1, 0 }, { 0, -1 }, { 0, 1 }, { 1, 0 } }) do
      if B == nil and plain(x + d[1], y + d[2]) then B = { x + d[1], y + d[2] } end
    end
    H.assertEq(plain(x, y) and B ~= nil, true, "two plain world tiles that roll random battles")
  end)
end
local function pace(what)
  return H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
    H.worldNavTo(function() return B[1] end, function() return B[2] end,
      { maxFrames = 3000, arrive = function() return H.battleLoadStarted() end }),
    H.call(function() A, B = B, A end),
  }, what)
end
local function settled(what)
  local calm = 0
  return H.waitUntil(function()
    local ok = not H.battleLoadStarted() and H.worldMode() and H.worldHasControl() and H.worldAligned()
      and bright() >= 15
    calm = ok and calm + 1 or 0
    return calm >= 30
  end, 6000, what, 1)
end
local function battle(tag)
  local F
  return H.seqStep({
    pace(tag .. ": a random battle"),
    H.waitUntil(function() return H.battleActive() end, 1200, tag .. ": the battle is up", 2),
    H.call(function() F = H.newFightDriver("slotsfight", { tactical = true, boost = true, items = true }) end),
    H.driveUntil(function() return not H.battleLoadStarted() end, 40000, {
      H.call(function() F.frame() end),
    }, tag .. ": the battle fought out"),
    settled(tag .. ": back on the world map"),
    H.fieldCare({ tag = tag .. ": care" }),
  })
end
-- battles until the live esper page is ahead of `ref` (at most eight)
local function earn(tag, ref)
  local n = 0
  return H.driveUntil(function()
    return not same(counters(LIVE), ref(), NCTR) and not H.battleLoadStarted() and H.worldHasControl()
  end, 400000, {
    H.call(function()
      n = n + 1
      H.assertEq(n <= 8, true, tag .. ": a battle that pays an esper-wearer within eight")
    end),
    battle(tag .. ": battle"),
  }, tag)
end

-- --------------------------------------------------------- the Continue --
-- the console's Reset, then the title's Continue of slot `s` (H.continueSlot)
local function continueSlot(s, tag)
  return H.seqStep({
    H.call(function()
      hits.loaded = {}
      H.expectTitle("save_slots: the console's Reset before Continuing slot " .. s)
      emu.reset()
    end),
    begin(tag),
    H.continueSlot(s, { tag = tag }),
    H.call(function()
      H.assertEq(H.worldMode(), true, tag .. ": the save stands on the world map")
      H.assertEq(#hits.loaded, 1, tag .. ": Ot6CodexLoaded ran once")
      H.assertEq(hits.loaded[1], s, tag .. ": Ot6CodexLoaded was handed the slot")
      onlyEnsured(tag .. ": the load", s)
      onlyWrote(tag, { "live", "codex" .. s })
    end),
  })
end

-- ----------------------------------------------------------- the save --
local kept = {}                        -- what each slot's pages held at its last save
local function keep(s)
  kept[s] = { codex = snap(codexPage(s), CODEX_USED), esper = counters(esperPage(s)), gil = gil() }
end
local function saveInto(s, from, tag)
  local src
  local others = {}
  return H.seqStep({
    H.call(function()
      src = snap(codexPage(from), CODEX_USED)
      for o = 1, 3 do
        if o ~= s then others[o] = { codex = snap(codexPage(o), 0x400), esper = snap(esperPage(o), 0x400) } end
      end
      hits.saved = nil
    end),
    settled(tag .. ": settled before the save"),
    begin(tag),
    H.saveGame({ slot = s, tag = tag, baseline = false }),
    H.call(function()
      H.assertEq(hits.saved, s, tag .. ": CopyGameDataToSRAM saved the slot")
      local cp, ep = codexPage(s), esperPage(s)
      H.assertEq(sramW(cp), 0x394F, tag .. ": the slot's codex page is signed 'O9'")
      local now = snap(cp, CODEX_USED)
      local d = firstDiff(now, src, CODEX_USED)
      H.assertEq(d, nil, string.format("%s: the slot's codex page is slot %d's (first difference at +$%03X)",
        tag, from, d or 0))
      for o = 2, 0xF do H.assertEq(sram(cp + o), 0, string.format("%s: codex reserve +$%03X zero", tag, o)) end
      for o = CODEX_USED, 0x3FF do
        H.assertEq(sram(cp + o), 0, string.format("%s: codex reserve +$%03X zero", tag, o))
      end
      H.assertEq(sramW(ep), 0x3145, tag .. ": the slot's esper page is signed 'E1'")
      local live, saved = counters(LIVE), counters(ep)
      for i = 0, NCTR - 1 do
        H.assertEq(saved[i], live[i], string.format("%s: esper count %d (actor %d, esper slot %d) is the live page's",
          tag, i, i // 26, i % 26))
      end
      for o = ESPER_COPY, 0x3FF do
        H.assertEq(sram(ep + o), 0, string.format("%s: esper reserve +$%03X zero", tag, o))
      end
      for o, was in pairs(others) do
        H.assertEq(same(snap(codexPage(o), 0x400), was.codex, 0x400), true,
          string.format("%s: slot %d's codex page is as it was", tag, o))
        H.assertEq(same(snap(esperPage(o), 0x400), was.esper, 0x400), true,
          string.format("%s: slot %d's esper page is as it was", tag, o))
      end
      onlyWrote(tag, { "codex" .. s, "esper" .. s })
      keep(s)
      local sum = 0
      for i = 0, NCTR - 1 do sum = sum + kept[s].esper[i] end
      H.log(string.format("[slots] %s: slot %d holds gil %d, esper total %d", tag, s, kept[s].gil, sum))
    end),
  })
end

-- after a Continue of slot s: the live page, the game, and nobody else's
local unsaved
local function assertLoaded(tag, s, other)
  return H.call(function()
    local live = counters(LIVE)
    H.assertEq(sramW(LIVE), 0x3145, tag .. ": the live esper page is signed")
    for i = 0, NCTR - 1 do
      H.assertEq(live[i], kept[s].esper[i], string.format(
        "%s: the live count %d (actor %d, esper slot %d) is slot %d's", tag, i, i // 26, i % 26, s))
    end
    H.assertEq(same(live, kept[other].esper, NCTR), false, string.format("%s: ...not slot %d's", tag, other))
    H.assertEq(same(live, unsaved, NCTR), false, tag .. ": ...nor the progress never saved")
    H.assertEq(gil(), kept[s].gil, tag .. ": the game is the slot's (its gil)")
    H.assertEq(same(snap(codexPage(s), CODEX_USED), kept[s].codex, CODEX_USED), true,
      tag .. ": the slot's codex page is as its save left it (the load wrote nothing there)")
  end)
end
-- one battle in a game loaded from slot s: the codex page every lookup is handed
local function battleIn(s, tag)
  return H.seqStep({
    lanes(),
    begin(tag),
    battle(tag),
    H.call(function()
      H.assertEq(onlyEnsured(tag, s) > 0, true, tag .. ": the battle looked up its codex page")
      onlyWrote(tag, { "live", "codex" .. s })
    end),
  })
end

H.run({ maxFrames = 900000 }, {
  H.bootCheckpoint("thamasa-done-v1"),
  H.call(function()
    arm()
    H.assertEq(sram(0x307FF0), 3, "the battery last saved slot 3")
    H.assertEq(sramW(esperPage(3)), 0x3145, "slot 3's esper page is signed")
    keep(3)
    local sum = 0
    for i = 0, NCTR - 1 do sum = sum + kept[3].esper[i] end
    H.assertEq(sum > 0, true, "slot 3's esper page holds progress (the line's)")
    H.assertEq(same(counters(LIVE), kept[3].esper, NCTR), true, "the boot's Continue copied slot 3's page live")
    local wear = 0
    for c = 0, 11 do
      if (H.readByte(0x1850 + c) & 0x07) == (H.readByte(0x1A6D) & 0x07) and (H.readByte(0x1850 + c) & 0x40) ~= 0
         and H.readByte(0x161E + c * 37) ~= 0xFF then wear = wear + 1 end
    end
    H.assertEq(wear > 0, true, "someone in the party wears an esper (thamasa-done-v1: three do)")
  end),
  lanes(),
  H.fieldCare({ tag = "care before the saves" }),
  -- 1. Save As 3 -> 1
  saveInto(1, 3, "save 1 (3 -> 1)"),
  -- 2. progress past slot 1's, then Save As 1 -> 2
  lanes(),
  begin("play in slot 1"),
  earn("play in slot 1", function() return kept[1].esper end),
  H.call(function()
    onlyEnsured("play in slot 1", 1)
    onlyWrote("play in slot 1", { "live", "codex1" })
  end),
  saveInto(2, 1, "save 2 (1 -> 2)"),
  H.call(function()
    H.assertEq(same(kept[1].esper, kept[2].esper, NCTR), false,
      "slot 2's esper ranks are ahead of slot 1's (the battles paid)")
  end),
  -- 3. progress never saved
  lanes(),
  begin("play in slot 2"),
  earn("play in slot 2", function() return kept[2].esper end),
  H.call(function()
    onlyEnsured("play in slot 2", 2)
    onlyWrote("play in slot 2", { "live", "codex2" })
    unsaved = counters(LIVE)
    -- the codex pages as play left them: a reveal is written into the
    -- active slot's page as it is made, not at a save
    kept[1].codex = snap(codexPage(1), CODEX_USED)
    kept[2].codex = snap(codexPage(2), CODEX_USED)
  end),
  -- 4. Continue slot 1, save 1 -> 1, one battle, Save As 1 -> 3
  continueSlot(1, "Continue slot 1"),
  assertLoaded("Continue slot 1", 1, 2),
  saveInto(1, 1, "save 1 again (1 -> 1)"),
  battleIn(1, "a battle in slot 1"),
  saveInto(3, 1, "save 3 (1 -> 3)"),
  -- 5. Continue slot 2, save 2 -> 2, one battle
  continueSlot(2, "Continue slot 2"),
  assertLoaded("Continue slot 2", 2, 1),
  saveInto(2, 2, "save 2 again (2 -> 2)"),
  battleIn(2, "a battle in slot 2"),
  -- 6. the other Save As arms: 2 -> 3, 3 -> 2, 2 -> 1
  saveInto(3, 2, "save 3 (2 -> 3)"),
  saveInto(2, 3, "save 2 (3 -> 2)"),
  saveInto(1, 2, "save 1 (2 -> 1)"),
  H.call(function()
    H.log("[slots] PASS: slots 1 and 2 keep their own codex, esper ranks and game, and nothing bleeds")
  end),
})
