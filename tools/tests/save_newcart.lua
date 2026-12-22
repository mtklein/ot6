-- @suite newcart
-- save_newcart.lua -- a new cartridge's first boot: the New Game's codex
-- page and live esper page are made before the first battle reads them,
-- and nothing reads the battery's power-on contents (coverage-v064 risk 2).
--
-- Why the line never runs Ot6CodexEnsure's fresh-page wipe: every New Game
-- passes the load menu before its first battle.  On a battery with no FF6
-- save the title's Start leads to the intro, and the game start event's
-- load_menu (event_main.asm, after `cutscene INTRO`) runs GameLoadMenu,
-- whose CheckSRAM fails (no $E41B validity word): ClearSRAM, then the
-- "sram invalid" path (menu_common.asm) runs Ot6CodexNewGame, which zeroes
-- and signs the New Game's page (page four, OT6_CODEX_TEMP) and clears and
-- signs the live esper page (measured: the load menu at frame 15,562 of
-- this run, Ot6CodexNewGame the frame after, about 1,000 frames before the
-- first battle).  The load menu's New Game row on a battery with saves
-- runs the same call (field_menu.asm MenuState_21).  So a New Game's first
-- battle finds its page signed on any battery; the wipe is for a slot page
-- no OT6 save wrote, loaded from a save made before the codex
-- (golden-saves/junk/v0.50-kolts-unsigned, and its mutant `nowipe`, in
-- `ninja golden`).  ClearSRAM zeroes only the vanilla 8 KiB
-- ($306000-$307FFF); OT6's bank $31 keeps whatever the battery held.
--
-- The harness powers on with every RAM zeroed (lib/pin_test_saves.py,
-- RamPowerOnState=AllZeros), the battery included; a real new cartridge's
-- battery, and Mesen's own default (Random), are not zero.  configure.py
-- runs this suite on a zeroed console and on an all-ones one
-- (OT6_RAM_POWERON=AllOnes: every RAM, the battery too, $FF at power-on).
--
-- Played: power-on, Start at the title (gen_battle_state's presses), the
-- opening, and up the Narshe cliff with A pressed until the first battle.
-- Asserted as the first battle stands up, before any command:
--   * GameLoadMenu ran and then Ot6CodexNewGame, once; the battle's every
--     codex lookup was handed the New Game's page ($0C00), and the
--     fresh-page wipe and the O7 migration never ran;
--   * the New Game's page is signed 'O9' with both tables zero, and the
--     live esper page signed 'E1' with every count and pending line zero;
--   * no monster starts with a weakness or a class revealed (a page of
--     power-on junk read as knowledge would draw them);
--   * the three slots' codex and esper pages, and the rest of bank $31,
--     hold the power-on fill byte for byte, and no write reached a slot's
--     page;
--   * the vanilla battery ($306000-$307FEF) reads zero (ClearSRAM).
-- A New Game's first save is codex_saveas's (into each slot); the line's
-- play from power-on to its first save under a fill is tools/fill_line.py's
-- (build/attempts/wt/v065-saves/HANDOVER.md).
-- Negative control: the mutant ngwipe (Ot6CodexNewGame signs its page
-- without zeroing it) goes red on the all-ones console.
local H = dofile("tools/tests/lib/ot6.lua")

local CODEX, ESPER = 0x316000, 0x317000
local TEMP, LIVE = 0x316C00, 0x317C00

local function sram(a) return emu.read(a, emu.memType.snesMemory) end
local function sramW(a) return sram(a) | (sram(a + 1) << 8) end

local n = { newgame = 0, fresh = 0, legacy = 0, seed = 0, loadmenu = 0 }
local ensures = {}
local fill
local writes = {}

-- the battery's OT6 bank, split by what owns each byte; "the New Game's"
-- ranges are the two pages Ot6CodexNewGame writes
local function owner(a)
  if a >= TEMP and a < TEMP + 0x400 then return "newgame-codex" end
  if a >= LIVE then return "live-esper" end
  return "slot"
end

H.run({ maxFrames = 60000 }, {
  H.call(function()
    -- the power-on battery: one fill over bank $31 (zero, or $FF on an
    -- all-ones console); read before the game has run a frame of its own
    fill = sram(CODEX)
    for a = CODEX, 0x317FFF, 0x40 do
      H.assertEq(sram(a), fill, string.format("the power-on battery is one fill ($%06X)", a))
    end
    H.log(string.format("[newcart] power-on battery bank $31 holds $%02X", fill))
    -- (H.sym takes a literal name: compose.py injects the symbols it sees)
    local function hook(at, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, at, at) end
    hook(H.sym("GameLoadMenu"), function() n.loadmenu = n.loadmenu + 1; n.menuFrame = n.menuFrame or H.frame end)
    hook(H.sym("Ot6CodexNewGame"), function()
      n.newgame = n.newgame + 1
      n.ngFrame = n.ngFrame or H.frame
      n.ngMenus = n.loadmenu
    end)
    hook(H.sym("Fresh"), function() n.fresh = n.fresh + 1 end)
    hook(H.sym("Legacy"), function() n.legacy = n.legacy + 1 end)
    hook(H.sym("Ot6SeedShields"), function() n.seed = n.seed + 1 end)
    hook(H.sym("Ot6CodexEnsure"), function()
      local x = emu.getState()["cpu.x"] & 0xFFFF
      ensures[x] = (ensures[x] or 0) + 1
    end)
    emu.addMemoryCallback(function(addr)
      local o = owner(addr & 0xFFFFFF)
      writes[o] = (writes[o] or 0) + 1
    end, emu.callbackType.write, CODEX, 0x317FFF)
  end),
  -- 1. the title: Start until the New Game begins (the invalid battery's
  -- path runs Ot6CodexNewGame); an all-ones console takes its button later
  H.waitFrames(355),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  -- 2. the opening plays itself (gen_battle_state: about 15,000 frames)
  H.waitUntil(function() return H.frame >= 15500 end, 16000, "the opening to finish"),
  -- 3. up the cliff with A for the dialogs, to the first battle
  H.driveUntil(function() return H.battleLoadStarted() end, 15000, {
    H.hold({ "up" }), H.waitFrames(20), H.release(), H.waitFrames(2),
    H.pressButtons({ "a" }, 4),
  }, "the first battle"),
  H.release(),
  H.waitUntil(function() return H.battleActive() and H.monstersPresent() > 0 and n.seed > 0 end, 900,
    "the first battle stands up (Ot6SeedShields ran)", 5),
  H.waitFrames(30),
  H.call(function()
    H.log(string.format("[newcart] the load menu (GameLoadMenu) began at f%s; Ot6CodexNewGame ran at f%s",
      tostring(n.menuFrame), tostring(n.ngFrame)))
    H.assertEq(n.newgame, 1, "Ot6CodexNewGame ran once, at the New Game")
    H.assertEq(n.ngMenus, 1, "...from the title's load menu (GameLoadMenu ran first), whose battery check failed")
    H.assertEq(H.readByte(0x021F), 0, "the game is a New Game (wSaveSlotToLoad 0): its page is page four")
    local seen = {}
    for x, k in pairs(ensures) do
      seen[#seen + 1] = string.format("$%04X=%d", x, k)
      H.assertEq(x, 0x0C00, "every codex lookup is handed the New Game's page")
    end
    H.log("[newcart] Ot6CodexEnsure pages: " .. table.concat(seen, " "))
    H.assertEq(#seen > 0, true, "the battle looked up its codex page")
    H.assertEq(n.fresh, 0, "the New Game's page was signed before the battle (no fresh-page wipe)")
    H.assertEq(n.legacy, 0, "no O7 migration on a new cartridge")
    -- the New Game's pages
    H.assertEq(sramW(TEMP), 0x394F, "the New Game's codex page is signed 'O9'")
    local junk = 0
    for a = TEMP + 0x10, TEMP + 0x30F do if sram(a) ~= 0 then junk = junk + 1 end end
    H.assertEq(junk, 0, "the new game's codex page holds nothing: both tables zero")
    H.assertEq(sramW(LIVE), 0x3145, "the live esper page is signed 'E1'")
    local live = 0
    for a = LIVE + 0x10, LIVE + 0x305 do if sram(a) ~= 0 then live = live + 1 end end
    H.assertEq(live, 0, "the live esper page holds no progress and no pending line")
    -- the battle's view: nothing revealed at the start
    local mask = H.readByte(H.MONSTER_PRESENT) & 0x3F
    for i = 0, 5 do
      if (mask >> i) & 1 == 1 then
        local y = 8 + i * 2
        H.assertEq(H.readByte(0x3E89 + y), 0, string.format("monster %d starts with no weakness revealed", i))
        H.assertEq(H.readByte(0x3E9D + y), 0, string.format("monster %d starts with no class revealed", i))
      end
    end
    -- nothing else in bank $31 was written
    local off = 0
    for a = CODEX, 0x317FFF do
      local o = owner(a)
      local mine = (o == "newgame-codex" and ((a >= TEMP and a < TEMP + 2) or (a >= TEMP + 0x10 and a < TEMP + 0x310)))
        or (o == "live-esper" and (a < LIVE + 2 or (a >= LIVE + 0x10 and a < LIVE + 0x306)))
      if not mine and sram(a) ~= fill then
        off = off + 1
        if off <= 4 then H.log(string.format("[newcart] $%06X reads $%02X, not the fill", a, sram(a))) end
      end
    end
    H.assertEq(off, 0, "every other byte of bank $31 (the slots' pages, the reserves) holds the power-on fill")
    H.assertEq(writes.slot, nil, "nothing wrote a slot's page")
    local vanilla = 0
    for a = 0x306000, 0x307FEF do if sram(a) ~= 0 then vanilla = vanilla + 1 end end
    H.assertEq(vanilla, 0, "the vanilla battery reads zero (CheckSRAM's ClearSRAM)")
    H.log(string.format("[newcart] PASS on a $%02X battery: the New Game's pages made before its first battle "
      .. "(codex writes %d, live esper writes %d), the slots untouched", fill, writes["newgame-codex"] or 0,
      writes["live-esper"] or 0))
  end),
})
