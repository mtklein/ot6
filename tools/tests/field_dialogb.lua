-- @suite
-- field_dialogb.lua -- B goes on with a Narshe NPC's text box as A does, and
-- a choice keeps FF6's behaviour: B picks nothing (v0.59).
--
-- Cold Continue of the narshe-mission-v1 battery (world (84,34), the Narshe
-- exit spawn), into Narshe, as school.lua walks it.
--
-- 1. The door advisor below the Beginner's House (obj $2A, dialog $0257, four
--    pages, each a plain wait: $ba = 1, $d3 = 1).  One snapshot with page 1
--    waiting, four branches:
--      none   100 frames, no button: page 1 still waits;
--      A      every page taken with A: four waits, the box closes, the party
--             can walk; A's frames from press to the page going on, LA;
--      B      every page taken with B: four waits (RULE b-new: each goes on
--             LA frames after the press), the box closes, the party walks;
--      Bheld  B pressed on page 1 and kept down: page 1 goes on, page 2 draws
--             with B down and still waits 100 frames on (RULE b-held); B let
--             go 4 frames and pressed again: page 2 goes on in LA frames
--             (RULE b-repress).
-- 2. The magicite ghost in the hall (obj $14, dialog $0273: "Seems you have a
--    piece of Magicite." then "Want to learn about Espers?" with Yes and No,
--    $056F = 2 options, the cursor $056E).  Page 1 is taken with B.  One
--    snapshot with the choice waiting, three branches:
--      A      A on Yes: the lesson ($0274) plays;
--      B      B pressed three times: the choice still waits 60 frames on,
--             the cursor on Yes, the dialog $0273 (RULE choice); then A on
--             Yes: the lesson plays, as in A's branch;
--      Bno    the cursor moved to No, B pressed three times: the same (RULE
--             choice); then A on No: the box closes and no lesson plays.
-- B did nothing at a choice before v0.59 and does nothing still; on the
-- candidate ROM part 1's RULE b-new fails and part 2 holds.
-- Reads and presses only; every branch restores one complete snapshot.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function dlgId() return H.readWord(0x00d0) & 0x1fff end
local function settled(m)
  return function()
    return map() == m and H.hasControl() and H.tileAligned() and bright() >= 15
  end
end
local function choiceWaits() return H.dialogWaiting() and H.readByte(0x056f) >= 2 end

-- school.lua's walk: hold a direction onto a door or exit tile until pred
-- holds; a battle on the way is fought, a dialog paged with A
local function pressWalk(dir, pred, maxFrames, what)
  local ph = 0
  local W = H.newWalkFighter("field_dialogb: " .. what)
  return H.withReset(H.driveUntil(pred, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if W.frame() then return end
      if H.dialogWaiting() then H.setPad(ph < 4 and { "a" } or {}); return end
      H.setPad({ [dir] = true })
    end),
  }, what), function() ph = 0 end)
end

local steps = {}
local function add(s) steps[#steps + 1] = s end
local function addAll(list) for _, s in ipairs(list) do add(s) end end

local snap = {}
local function save(key)
  add(H.call(function() snap[key .. "req"] = H.requestSaveState() end))
  add(H.waitFrames(2))
  add(H.call(function() H.checkReq(snap[key .. "req"], key .. " snapshot"); snap[key] = snap[key .. "req"].blob end))
end
local function restore(key, pad)
  add(H.call(function() snap.lr = H.requestLoadState(snap[key]) end))
  add(H.waitFrames(2))
  add(H.call(function() H.checkReq(snap.lr, key .. " reload"); H.setPad(pad or {}) end))
end

-- press btn (with `under` held throughout) while the box waits, and take the
-- frames until $d3 leaves 1 (cap 120)
local LA
local tp
local function press(btn, under, rule, what)
  add(H.call(function()
    H.assertEq(H.dialogWaiting(), true, what .. ": the box waits before the press")
    tp = H.frame
  end))
  add(H.driveUntil(function() return H.readByte(0x00d3) ~= 1 or H.frame - tp >= 120 end, 130, {
    H.call(function()
      local p = {}
      for _, b in ipairs(under or {}) do p[#p + 1] = b end
      if H.frame - tp < 4 then p[#p + 1] = btn end
      H.setPad(p)
    end),
  }, what))
  add(H.call(function()
    local lat = H.frame - tp
    H.setPad(under or {})
    if H.readByte(0x00d3) == 1 then
      error(string.format("%s %s: the box still waits %d frames after the press", rule, what, lat), 0)
    end
    if rule == "A" then
      LA = LA or lat
      H.assertEq(lat, LA, what .. ": A goes on as many frames after the press as on page 1")
    else
      H.assertEq(lat, LA, string.format("%s %s: the box goes on as many frames after the press as with A", rule, what))
    end
  end))
end
local function stays(n, rule, what, id, page)
  add(H.waitFrames(n))
  add(H.call(function()
    if not (H.dialogWaiting() and dlgId() == id and (page == nil or page())) then
      error(string.format("%s %s: the box went on with no press", rule, what), 0)
    end
    H.log(string.format("%s: still waiting %d frames on (dialog $%04X)", what, n, id))
  end))
end
-- page through a box with one button, counting its waits
local function pages(btn, rule, id, want, what)
  local n = 0
  for k = 1, want do
    add(H.waitUntil(function() return H.dialogWaiting() end, 900, string.format("%s: page %d waits", what, k), 1))
    add(H.call(function()
      n = n + 1
      H.assertEq(dlgId(), id, string.format("%s: page %d is dialog $%04X", what, k, id))
    end))
    add(H.waitFrames(12))
    press(btn, nil, rule, string.format("%s: page %d", what, k))
  end
  add(H.waitUntil(function() return H.hasControl() and not H.dialogWaiting() end, 900,
    what .. ": the box closes and the party can walk", 1))
  add(H.call(function() H.assertEq(n, want, what .. ": pages waited on") end))
end

-- ------------------------------------------------------------------ boot --
addAll({
  H.waitFrames(350),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  H.waitFrames(120),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(40) }),
  H.waitFrames(300),
  H.repeatN(3, { H.pressButtons({ "a" }, 8), H.waitFrames(60) }),
  H.waitUntil(function() return H.worldMode() end, 3000,
    "cold Continue to the narshe-mission world entry point", 10),
  H.waitUntil(function() return bright() >= 15 end, 900, "cold Continue fade-in", 10),
  H.waitFrames(60),
  H.call(function()
    H.assertEntryContract("narshe-mission-v1")
    H.assertEq(H.readByte(0x1e80 + (0xA4 >> 3)) >> (0xA4 & 7) & 1, 0,
      "switch $00A4 clear: the door advisor plays $0257")
  end),
  pressWalk("up", function() return not H.worldMode() and map() == 20 end,
    20000, "world (84,34) up into Narshe"),
  H.waitUntil(settled(20), 1800, "Narshe control", 5),
  H.waitFrames(30),
  H.talkToObj(0x2A, "the door advisor obj $2A (dlg $0257)"),
  H.waitUntil(function() return H.dialogWaiting() and dlgId() == 0x0257 end, 900,
    "the door advisor's page 1 waits", 1),
  H.call(function() H.setPad({}) end),
  H.waitFrames(20),
})

-- --------------------------------------------- 1. the door advisor's box --
save("door")
add(H.call(function() H.assertEq(H.readByte(0x056f), 0, "door: $0257 has no choice") end))
stays(100, "BASE", "door: no button", 0x0257)
restore("door")
pages("a", "A", 0x0257, 4, "door A")
restore("door")
press("b", { "b" }, "RULE b-new:", "door Bheld: page 1 with B, then B kept down")
add(H.waitUntil(function() return H.dialogWaiting() end, 900, "door Bheld: page 2 waits, B down", 1))
stays(100, "RULE b-held:", "door Bheld: page 2 with B down since it went on from page 1", 0x0257)
add(H.call(function() H.setPad({}) end))
add(H.waitFrames(4))
press("b", nil, "RULE b-repress:", "door Bheld: page 2, B let go and pressed again")
restore("door")
pages("b", "RULE b-new:", 0x0257, 4, "door B")

-- ------------------------------------------------- 2. the ghost's choice --
addAll({
  H.navTo(33, 55, { maxFrames = 6000, playBattles = true }),
  pressWalk("up", function() return map() == 104 end, 1200, "Narshe (33,54) -> the Beginner's House"),
  H.waitUntil(settled(104), 1800, "the hall: control", 5),
  H.waitFrames(20),
  H.talkToObj(0x14, "the magicite ghost obj $14 (dlg $0273)"),
  H.waitUntil(function() return H.dialogWaiting() and dlgId() == 0x0273 end, 900,
    "the ghost's page 1 waits", 1),
  H.call(function()
    H.setPad({})
    H.assertEq(H.readByte(0x056f), 0, "ghost: page 1 has no choice on it")
  end),
  H.waitFrames(12),
})
press("b", nil, "RULE b-new:", "ghost: page 1 with B")
add(H.waitUntil(choiceWaits, 900, "ghost: the choice waits", 1))
add(H.call(function()
  H.assertEq(dlgId(), 0x0273, "ghost: the choice is dialog $0273")
  H.assertEq(H.readByte(0x056f), 2, "ghost: two options")
  H.assertEq(H.readByte(0x056e), 0, "ghost: the cursor rests on Yes")
end))
add(H.waitFrames(12))
save("choice")

local function choiceB(row, what)
  add(H.repeatN(3, { H.pressButtons({ "b" }, 4), H.waitFrames(8) }))
  add(H.waitFrames(60))
  add(H.call(function()
    if not choiceWaits() or dlgId() ~= 0x0273 or H.readByte(0x056e) ~= row then
      error(string.format("RULE choice: %s: B took the choice (waits=%s dlg=$%04X cursor=%d)",
        what, tostring(choiceWaits()), dlgId(), H.readByte(0x056e)), 0)
    end
    H.log(string.format("%s: three B presses, the choice still waits with the cursor on row %d", what, row))
  end))
end
local function takeA(lesson, what)
  add(H.pressButtons({ "a" }, 4))
  add(H.waitUntil(function() return not choiceWaits() end, 300, what .. ": A takes the choice", 1))
  add(H.waitUntil(function()
    return (H.dialogWaiting() and dlgId() == 0x0274) or (H.hasControl() and not H.dialogWaiting())
  end, 900, what .. ": the lesson, or control", 1))
  add(H.call(function()
    local got = H.dialogWaiting() and dlgId() == 0x0274
    H.assertEq(got, lesson, what .. ": the Espers lesson ($0274) plays")
  end))
end

-- A on Yes
takeA(true, "choice A")
-- B on Yes, then A
restore("choice")
choiceB(0, "choice B on Yes")
takeA(true, "choice B on Yes, then A")
-- the cursor on No, B, then A
restore("choice")
add(H.pressButtons({ "down" }, 4))
add(H.waitFrames(12))
add(H.call(function() H.assertEq(H.readByte(0x056e), 1, "choice: the cursor moved to No") end))
choiceB(1, "choice B on No")
takeA(false, "choice B on No, then A")

add(H.call(function()
  H.log(string.format("field_dialogb: A's frames to go on: %d", LA or -1))
end))
H.run({ maxFrames = 120000 }, steps)
