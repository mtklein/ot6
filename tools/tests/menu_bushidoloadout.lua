-- @suite savestate=cyan_defence
-- menu_bushidoloadout.lua -- the field Skills->SwdTech configurator, run
-- against a real Cyan from the cyan_defence fixture, with no state writes.
-- CYAN's own record carries BUSHIDO; the learned set $1cf7 and the loadout
-- word $1e1d are read, not written.
--
-- Storage is a 16-bit little-endian word at $1e1d..$1e1e: slot s occupies
-- bits s*3..s*3+2, and word 0 = AUTO.  The page has three rows (1x/2x/3x),
-- and menu row i edits word slot i+1; word slot 0 is retired and mirrors
-- slot 1 when written.
--
-- Seeding from AUTO is implicit: entering while AUTO writes nothing (the word
-- stays 0), and each drawn row computes its auto tech on the fly through
-- Ot6LoadoutSlotTech.  Assign: the first edit (R shoulder) freezes the whole
-- auto window into the word, so the untouched slots keep their auto techs,
-- then cycles the cursored slot.  The window, per Ot6LoadoutAutoTech: ceiling
-- c = highest learned tech, base b = max(0, c-2), slot s (1..3) shows
-- min(c, b+s-1).  Revert: Y writes $0000 (AUTO); the display recomputes.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/cyan_defence.mss.lua"

local ZMENUSTATE = 0x26                     -- direct-page menu vars
local ZCURSOR = 0x4B                        -- generic menu selection cursor
local ZCURSORY = 0x4E                       -- Ot6Loadout*'s row cursor
local LEARNED, LOADOUT = 0x1CF7, 0x1E1D
local ST_MAIN, ST_CHARSEL, ST_SKILLS = 0x05, 0x06, 0x0A
local ST_LOADOUT = 0x7B
local ZCHARID = 0x69                        -- zCharID::Slot1 (menu_ram.inc)
local CHAR_CYAN = 0x02                      -- CHAR::CYAN (const.inc)
local CMD_BUSHIDO = 0x07                    -- BATTLE_CMD::BUSHIDO (const.inc)

local function word()      return H.readByte(LOADOUT) | (H.readByte(LOADOUT + 1) << 8) end
local function slot(s)     return (word() >> (s * 3)) & 0x07 end   -- s = 0..3

local t1, t2, t3 = nil, nil, nil            -- window techs for rows 1x/2x/3x
local wantWord = nil                        -- {t1, t1+1, t2, t3} packed
local cyanSlot = nil                        -- CYAN's menu slot, found not assumed

H.run({ maxFrames = 20000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(function() return H.hasControl() end, 400, "field control", 5),

  H.call(function()
    local L = H.readByte(LEARNED)
    local n = 0
    while (L >> n) & 1 == 1 do n = n + 1 end
    H.log(string.format("$1cf7 = $%02x as saved: %d techs learned", L, n))
    H.assertEq(L, (1 << n) - 1,
      "Cyan's real learned set is contiguous from tech 0 (level-derived)")
    H.assertEq(n >= 2, true,
      "at least two techs learned, so the R cycle below has somewhere to go")
    -- Ot6LoadoutAutoTech: ceiling c, base max(0, c-2), row s -> min(c, b+s-1)
    local c = n - 1
    local b = math.max(0, c - 2)
    t1, t2, t3 = math.min(c, b), math.min(c, b + 1), math.min(c, b + 2)
    wantWord = t1 | ((t1 + 1) << 3) | (t2 << 6) | (t3 << 9)
    H.log(string.format("derived: window {%d,%d,%d}, post-edit word $%04x",
      t1, t2, t3, wantWord))
    H.assertEq(word(), 0,
      "the loadout word is $0000 as saved -- no real save has ever configured "
      .. "one, so AUTO is the arrival state and nothing needs zeroing")
  end),

  -- $59 is the field's own menu-opening flag, readable while the field still
  -- owns the zero page; ZMENUSTATE only means anything once the menu module
  -- has taken over.
  H.driveUntil(function() return H.readByte(0x59) ~= 0 end, 600, {
    H.pressButtons({ "x" }, 4), H.waitFrames(30),
  }, "menu opening ($59, field-side check)"),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == ST_MAIN end,
    400, "main menu", 5),
  H.waitFrames(30),
  -- zCharID is only valid while the menu module owns the zero page.
  H.call(function()
    local ids = {}
    for s = 0, 3 do
      local id = H.readByte(ZCHARID + s)
      ids[#ids + 1] = string.format("slot %d = char $%02x", s, id)
      if id == CHAR_CYAN and cyanSlot == nil then cyanSlot = s end
    end
    H.log("party: " .. table.concat(ids, ", "))
    H.assertEq(cyanSlot ~= nil, true,
      "cyan_defence's party contains CYAN -- he IS this fixture; without him "
      .. "this test is not testing the thing it exists to test")
    local rec = 0x1600 + 37 * CHAR_CYAN     -- CharPropPtrs stride (menu_init.asm)
    local has = false
    for i = 0, 3 do
      if H.readByte(rec + 0x16 + i) == CMD_BUSHIDO then has = true end
    end
    H.assertEq(has, true,
      "CYAN's own record carries BATTLE_CMD::BUSHIDO -- the SwdTech row is "
      .. "enabled by the character, not by this test")
  end),
  H.driveUntil(function()
    return H.readByte(ZMENUSTATE) == ST_MAIN and H.readByte(ZCURSOR) == 1
  end, 600, {
    H.pressButtons({ "down" }, 4), H.waitFrames(16),
  }, "main-menu cursor on Skills"),
  H.pressButtons({ "a" }, 4),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == ST_CHARSEL end,
    300, "character select", 5),
  H.waitFrames(10),
  H.driveUntil(function() return H.readByte(ZCURSOR) == cyanSlot end, 900,
    { H.pressButtons({ "down" }, 2), H.waitFrames(8) }, "cursor onto CYAN"),
  H.pressButtons({ "a" }, 4),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == ST_SKILLS end,
    600, "skills submenu", 5),
  -- row 2 = SwdTech (Genju, Magic, SwdTech, ...)
  H.driveUntil(function()
    return H.readByte(ZMENUSTATE) == ST_SKILLS and H.readByte(ZCURSOR) == 2
  end, 600, {
    H.pressButtons({ "down" }, 4), H.waitFrames(16),
  }, "skills cursor on SwdTech"),
  H.pressButtons({ "a" }, 4),
  H.waitUntil(function() return H.readByte(ZMENUSTATE) == ST_LOADOUT end,
    300, "loadout configurator", 5),
  H.waitFrames(60),
  H.call(function() H.screenshot("bushido_loadout_field") end),

  H.call(function()
    H.assertEq(H.readByte(ZMENUSTATE), ST_LOADOUT, "configurator state is live ($7b)")
    H.assertEq(word(), 0, "still AUTO after opening -- Open seeds nothing (word $0000)")
    H.assertEq(H.readByte(ZCURSORY), 0, "Open put the cursor on the top row")
    H.log(string.format(
      "SEED: entering AUTO left the word at $0000; the display computes {%d,%d,%d}",
      t1, t2, t3))
  end),

  -- The exact step count per press depends on the menu's own key repeat, so
  -- this samples the cursor over a walk instead of pinning one press to one
  -- row.
  H.call(function()
    _G.__maxrow = 0
    emu.addEventCallback(function()
      if H.readByte(ZMENUSTATE) == ST_LOADOUT then
        local c = H.readByte(ZCURSORY)
        if c > _G.__maxrow then _G.__maxrow = c end
      end
    end, emu.eventType.startFrame)
  end),
  H.repeatN(8, { H.pressButtons({ "down" }, 2), H.waitFrames(8) }),
  H.call(function()
    H.log("highest cursor row seen over the walk: " .. _G.__maxrow)
    H.assertEq(_G.__maxrow, 2,
      "the cursor never leaves the three-row page -- row 3 is unreachable (#38)")
    H.assertEq(word(), 0, "walking the cursor wrote nothing")
  end),
  H.driveUntil(function()
    return H.readByte(ZMENUSTATE) == ST_LOADOUT and H.readByte(ZCURSORY) == 0
  end, 600, {
    H.pressButtons({ "up" }, 2), H.waitFrames(10),
  }, "cursor walked back to row 0"),
  H.waitFrames(10),
  H.call(function()
    H.assertEq(H.readByte(ZCURSORY), 0, "cursor parked on row 0 (1x) for the edit")
  end),

  -- R cycles the cursored row 0 (word slot 1) to the next learned tech.
  H.pressButtons({ "r" }, 3),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(word() ~= 0, true, "the first edit flipped the loadout to MANUAL (word nonzero)")
    -- #592: the next learned tech no other row shows; if every one is shown, the next, swapped with its row
    local want = H.pickNext({ t1, t2, t3 }, 1, 1, 8, function(t) return t and H.readByte(LEARNED) >> t & 1 == 1 and t ~= 7 end, t1)
    H.assertEq(slot(0), t1,
      "the RETIRED slot 0 holds the seed's mirror of slot 1 (" .. t1 .. ")")
    H.assertEq(slot(1), want[1], string.format(
      "R cycled row 0 = slot 1x from auto tech %d to %d (H.pickNext)", t1, want[1]))
    H.assertEq(slot(2), want[2], "slot 2x: " .. want[2])
    H.assertEq(slot(3), want[3], "slot 3x: " .. want[3])
    H.assertEq(want[1] ~= t1, true, "control: R changed the row")
    H.screenshot("bushido_loadout_edited")
    H.log(string.format(
      "ASSIGN: first edit froze the auto window then cycled slot 1x (word $%04x, MANUAL)",
      word()))
  end),

  H.pressButtons({ "y" }, 3),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(word(), 0, "Y reverted the loadout to AUTO (word $0000)")
    H.log("REVERT: Y cleared the word to $0000; the display recomputes the window")
    H.log("PASSED: field configurator seeds implicitly, assigns (packs the word), and reverts -- for a REAL CYAN, nothing staged")
  end),
})
