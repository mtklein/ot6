-- @suite
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- ctrl_poweron.lua -- the pad is read through the standard button map from
-- power-on, whatever the console's RAM held.
--
-- InitCtrl (menu/ctrl.asm) sets the button map ($0220-$0223) from the
-- controller configuration: bit 6 of $1D54 picks the player's own map,
-- $1D50-$1D53.  The reset path runs it before a New Game or a Continue has
-- set either, so on a console that powers on with that bit set the field
-- module read the pad through junk from the first frames to the load menu
-- (measured on main b888cc46f under this suite's fill: $FFFF $FFFF from f20
-- to f652).  Vanilla's read.  Ot6PowerOnClear zeroes the five bytes ahead of
-- it.  The load menu itself was never read through junk: OpenMenu runs
-- InitSaveSlot, which sets the standard map, before that menu's own InitCtrl
-- (build/attempts/wt/v065-poweron/poweron/).  Under a fill the junk moved the
-- opening's play by a frame (tools/uninit_waivers.txt, v0.65).
--
-- Boots under OT6_RAM_POWERON=AllOnes (configure.py's TEST_ENV: $1D54 is $FF,
-- so bit 6 is set, and the map it would pick is $FF $FF $FF $FF) with a
-- golden save's battery, slot 3.  Played, one button at a time:
--   RULE map: at every InitCtrl from power-on to the load menu bit 6 is
--     clear, and on every frame after the first the map is the standard one
--     (Ot6PowerOnClear made to return without zeroing them: red);
--   RULE pad: the load menu answers Up, Down, A (the slot's confirm screen),
--     B (back to the list) and A as pressed;
--   RULE continue: the Continue gives the game the slot's own configuration,
--     byte for byte;
--   RULE reset: the console's Reset out of that game clears the five bytes
--     again;
--   RULE new: the load menu's New Game row starts a game with the standard map
--     and bit 6 clear.
-- Writes: the console's Reset, once (tools/state_write_waivers.txt).
local H = dofile("tools/tests/lib/ot6.lua")
local CONFIG, MAP = 0x1D50, 0x0220              -- $1D50-$1D53 the player's map, $1D54 the settings
local STANDARD = "12 34 56 06"
local ZMENUSTATE, ZCURSOR = 0x26, 0x4B
local LIST, CONFIRM = 0x21, 0x23

local function hex(at, n, read)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.format("%02X", (read or H.readByte)(at + i)) end
  return table.concat(t, " ")
end
local function sram(a) return emu.read(a, emu.memType.snesMemory) end

local inits, menu, newgame, cleared = {}, false, 0, 0
local watched, wrong, firstWrong = 0, 0, nil
local function hook(at, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, at, at) end
hook(H.sym("Ot6PowerOnClear"), function()
  cleared = cleared + 1
  inits, menu = {}, false
end)
hook(H.sym("InitCtrl"), function()
  if not menu then inits[#inits + 1] = { frame = H.frame, config = hex(CONFIG, 5), bit6 = H.readByte(CONFIG + 4) & 0x40 } end
end)
hook(H.sym("GameLoadMenu"), function() menu = true end)
hook(H.sym("Ot6CodexNewGame"), function() newgame = newgame + 1 end)
emu.addEventCallback(function()
  -- (from the frame after the boot's InitCtrl, to the load menu)
  if menu or #inits == 0 or H.frame <= inits[1].frame then return end
  watched = watched + 1
  local m = hex(MAP, 4)
  if m ~= STANDARD then
    wrong = wrong + 1
    firstWrong = firstWrong or string.format("f%d: %s", H.frame, m)
  end
end, emu.eventType.endFrame)

local function mapRule(tag)
  return H.call(function()
    for _, i in ipairs(inits) do
      H.log(string.format("[ctrl] %s: InitCtrl at f%d, $1D50-$1D54 = %s", tag, i.frame, i.config))
    end
    H.log(string.format("[ctrl] %s: the button map on %d frame(s) to the load menu, %d not the standard one%s", tag, watched,
      wrong, firstWrong and " (first " .. firstWrong .. ")" or ""))
    H.assertEq(#inits > 0 and watched > 60, true, tag .. ": control: the boot's InitCtrl and the title were watched")
    for _, i in ipairs(inits) do
      H.assertEq(i.bit6, 0, "RULE map: " .. tag .. ": InitCtrl finds no custom button map before the load menu")
    end
    H.assertEq(wrong, 0, "RULE map: " .. tag .. ": the pad is read through the standard map up to the load menu")
  end)
end
-- the title's Start and A (H.continueSlot's), to the load menu's slot list
local function toList(tag)
  return H.seqStep({
    H.waitFrames(350),
    H.driveUntil(function() return menu end, 3000, {
      H.pressButtons({ "start" }, 6), H.waitFrames(14), H.pressButtons({ "a" }, 6), H.waitFrames(14),
    }, tag .. ": Start and A open the load menu"),
    H.release(),
    H.waitUntil(function() return H.readByte(ZMENUSTATE) == LIST end, 1200, tag .. ": the slot list is up", 1),
    H.waitFrames(10),
  })
end
-- one press of `button`, and what the menu shows within a second
local function press(button, ok, what)
  return H.seqStep({
    H.pressButtons({ button }, 6),
    H.waitUntil(ok, 60, "RULE pad: " .. button .. ": " .. what, 1),
    H.logStep("[ctrl] " .. button .. ": " .. what),
    H.waitFrames(20),
  })
end
local function list(cursor)
  return function() return H.readByte(ZMENUSTATE) == LIST and H.readByte(ZCURSOR) == cursor end
end

local saved
H.run({ maxFrames = 12000 }, {
  H.call(function()
    H.assertEq(sram(0x307FF0), 3, "the battery last saved slot 3")
    saved = hex(0x306000 + 0x1400 + CONFIG - 0x1600, 5, sram)
    H.log("[ctrl] slot 3's $1D50-$1D54 = " .. saved)
  end),
  toList("power-on"),
  mapRule("power-on"),
  H.call(function() H.assertEq(H.readByte(ZCURSOR), 3, "the list opens on slot 3") end),
  press("up", list(2), "the cursor on slot 2"),
  press("down", list(3), "the cursor back on slot 3"),
  press("a", function() return H.readByte(ZMENUSTATE) == CONFIRM end, "the slot's confirm screen"),
  press("b", list(3), "back to the list"),
  press("a", function() return H.readByte(ZMENUSTATE) == CONFIRM end, "the confirm screen again"),
  H.pressButtons({ "a" }, 6),
  H.waitUntil(function() return H.worldMode() and H.worldHasControl() end, 1800, "the Continue: control on the world map", 1),
  H.call(function()
    H.assertEq(hex(CONFIG, 5), saved, "RULE continue: the game has slot 3's controller configuration")
    H.assertEq(cleared, 1, "control: Ot6PowerOnClear ran once, at power-on")
    watched, wrong, firstWrong = 0, 0, nil
    H.expectTitle("ctrl_poweron: the console's Reset out of the loaded game")
    emu.reset()
  end),
  toList("reset"),
  mapRule("reset"),
  H.call(function()
    H.assertEq(cleared, 2, "control: Ot6PowerOnClear ran again, at the Reset")
    H.assertEq(inits[1].config, "00 00 00 00 00", "RULE reset: the boot's InitCtrl finds the five bytes zero")
  end),
  press("up", list(2), "the cursor on slot 2"),
  press("up", list(1), "the cursor on slot 1"),
  press("up", list(0), "the cursor on New Game"),
  press("a", function() return newgame == 1 end, "a New Game"),
  H.waitFrames(120),
  H.call(function()
    H.assertEq(hex(CONFIG, 5), STANDARD .. " 00", "RULE new: the New Game has the standard map, and bit 6 clear")
    H.assertEq(hex(MAP, 4), STANDARD, "RULE new: the pad is read through the standard map")
  end),
})
