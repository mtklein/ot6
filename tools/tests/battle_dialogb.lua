-- @suite
-- battle_dialogb.lua -- B goes on with a text box as A does (v0.59), in the
-- opening, at the Whelk's door and in the Whelk's battle dialogue.
--
-- Three boxes, each from one snapshot taken just before the box opens, in
-- branches that differ only in the pad:
--   1. the opening march, VICKS and WEDGE's first box (dialog $0001, power-on
--      New Game).  It ends in {key:24}: six seconds or a press, whichever
--      comes first (field $d3 = 1 with the $056b timer running), so a press
--      is told from the timeout by when it lands;
--   2. the mines, "We won't hand over the Esper!!" (field event dialog $0B6E,
--      whelk_entry stepped onto the trigger): a box that waits for a press
--      with no timer;
--   3. the Whelk's battle, WEDGE's first line (battle dialogue, {key}:
--      btlgfx DlgTextCmd_07, which spins one pass a frame while it waits).
-- In each, four branches:
--   none   no button for 100 frames: the box still waits (the baseline);
--   A      A pressed: the box goes on, LA frames after the press;
--   Bnew   B pressed (not held before): it goes on, LA frames after the press
--          (RULE b-new: as fast as A);
--   Bheld  B held from before the box opened, for 100 frames into the wait:
--          the box still waits (RULE b-held); B let go for 4 frames and
--          pressed again: it goes on, as fast as A (RULE b-repress).
-- A's branch is the same assertion on any ROM (vanilla's A, and the frame it
-- lands on); the B rules fail on v0.59's candidate, which has no B.  The
-- choice keeps its behaviour in field_dialogb (the Beginner's House).
--
-- Field box waiting: $ba = 1 and $d3 = 1 (H.dialogWaiting); gone on: $d3
-- leaves 1.  Battle box waiting: DlgTextCmd_07's first instruction ran this
-- frame (an exec watch on the symbol, which both ROMs carry), with the text
-- pointer ($48, IncTextPtr's) parked on the {key}; gone on: $48 moves past
-- it.  Reads and presses only; every branch restores one complete snapshot.
local H = dofile("tools/tests/lib/ot6.lua")

local WHELK = { [0x0134] = true }
local function whelk() return H.battleLoadStarted() and H.formationHas(WHELK) end
local function dlgId() return H.readWord(0x00d0) & 0x1fff end
local function boxOpen() return H.readByte(0x00ba) ~= 0 end

-- the battle dialogue's wait, frame by frame
local KEYWAIT = H.sym("DlgTextCmd_07")
local passes, bwait = 0, false
emu.addMemoryCallback(function() passes = passes + 1 end, emu.callbackType.exec,
  KEYWAIT, KEYWAIT)
emu.addEventCallback(function() bwait = passes > 0; passes = 0 end,
  emu.eventType.endFrame)

-- One box, four branches.  kind.waiting() says the box waits; kind.mark()
-- what the wait is parked on; kind.moved(m) that it went on.
local FIELD = {
  waiting = function() return H.dialogWaiting() end,
  mark = function() return dlgId() end,
  moved = function() return H.readByte(0x00d3) ~= 1 end,
}
local BATTLE = {
  waiting = function() return bwait end,
  mark = function() return H.readWord(0x0048) end,
  moved = function(m) return H.readWord(0x0048) ~= m end,
}

local LAT = {}      -- [box] = A's frames from press to the box going on
local function box(name, kind, setup)
  local steps, blob, req, mark, tp, t1 = {}, nil, nil, nil, nil, nil
  local function add(s) steps[#steps + 1] = s end
  local function from(pre, what)
    add(H.call(function() req = H.requestLoadState(blob) end))
    add(H.waitFrames(2))
    add(H.call(function() H.checkReq(req, name .. ": " .. what .. " reload"); H.setPad(pre) end))
    if setup then add(setup()) end
    add(H.waitUntil(function() return kind.waiting() end, 2400, name .. ": " .. what .. ": the box waits", 1))
    add(H.call(function() mark, t1 = kind.mark(), H.frame end))
  end
  -- press `btn` and take the frames until the box goes on (cap: 120)
  local function press(btn, rule, what)
    add(H.call(function()
      H.assertEq(kind.waiting(), true, name .. ": " .. what .. ": the box waits before the press")
      tp = H.frame
      H.setPad({ btn })
    end))
    add(H.driveUntil(function() return kind.moved(mark) or H.frame - tp >= 120 end, 130, {
      H.call(function() H.setPad(H.frame - tp < 4 and { btn } or {}) end),
    }, name .. ": " .. what))
    add(H.call(function()
      local moved, lat = kind.moved(mark), H.frame - tp
      H.setPad({})
      if not moved then
        error(string.format("%s %s: %s: the box still waits %d frames after the press",
          rule, name, what, lat), 0)
      end
      if rule == "A" then
        LAT[name] = lat
        H.log(string.format("%s: A: the box went on %d frame(s) after the press", name, lat))
      else
        H.assertEq(lat, LAT[name], string.format(
          "%s %s: %s: the box goes on as many frames after the press as with A", rule, name, what))
      end
    end))
  end
  -- hold the pad for n frames; the box must still wait on the same mark
  local function stays(n, rule, what)
    add(H.waitFrames(n))
    add(H.call(function()
      if not (kind.waiting() and not kind.moved(mark)) then
        error(string.format("%s %s: %s: the box went on with no press (waited from f%d, now f%d)",
          rule, name, what, t1, H.frame), 0)
      end
      H.log(string.format("%s: %s: still waiting %d frames on", name, what, H.frame - t1))
    end))
  end

  add(H.call(function() req = H.requestSaveState() end))
  add(H.waitFrames(2))
  add(H.call(function() H.checkReq(req, name .. ": snapshot"); blob = req.blob end))
  -- none
  from({}, "none")
  stays(100, "BASE", "no button")
  -- A
  from({}, "A")
  add(H.waitFrames(20))
  press("a", "A", "A pressed")
  -- Bnew
  from({}, "Bnew")
  add(H.waitFrames(20))
  press("b", "RULE b-new:", "B pressed")
  -- Bheld
  from({ "b" }, "Bheld")
  stays(100, "RULE b-held:", "B held since before the box opened")
  add(H.call(function() H.setPad({}) end))
  add(H.waitFrames(4))
  press("b", "RULE b-repress:", "B let go and pressed again")
  return steps
end

local function flat(list)
  local out = {}
  for _, s in ipairs(list) do
    if s.tick then out[#out + 1] = s
    else for _, t in ipairs(flat(s)) do out[#out + 1] = t end end
  end
  return out
end

local ph = 0
local function stepOntoTrigger(pad)
  return H.driveUntil(function() return boxOpen() and dlgId() == 0x0B6E end, 2200, {
    H.call(function()
      if not H.hasControl() or not H.tileAligned() then H.setPad(pad or {}); return end
      local p = { up = true }
      for _, b in ipairs(pad or {}) do p[b] = true end
      H.setPad(p)
    end),
  }, "the Whelk's door: $0B6E opens")
end

H.run({ maxFrames = 60000 }, flat({
  -- 1. the opening march: power-on, New Game, ride the intro until $0001
  H.waitFrames(355),
  H.repeatN(5, { H.pressButtons({ "start" }, 8), H.waitFrames(25) }),
  H.waitUntil(function() return boxOpen() and dlgId() == 0x0001 end, 16000,
    "the march's first box ($0001) opens", 1),
  H.call(function()
    H.assertEq(H.readByte(0x00d3), 0, "march: the snapshot is before the box waits")
  end),
  box("march", FIELD),

  -- 2. the mines: whelk_entry, one step up onto the trigger
  H.loadState("build/states/whelk_entry.mss.lua"),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(H.mapId() & 0x1ff, 41, "whelk_entry: the Narshe mines (map 41)")
  end),
  H.call(function() local r = H.requestSaveState(); H.vars.door = r end),
  H.waitFrames(2),
  H.call(function() H.checkReq(H.vars.door, "door snapshot") end),
  -- B held from before the step: the box opens with B down
  stepOntoTrigger({ "b" }),
  H.waitUntil(function() return H.dialogWaiting() end, 600, "door: $0B6E waits (B held)", 1),
  H.waitFrames(100),
  H.call(function()
    if not (H.dialogWaiting() and dlgId() == 0x0B6E) then
      error("RULE b-held: door: B held through the walk onto the trigger went on with $0B6E", 0)
    end
    H.log("door: B held as $0B6E opened: still waiting 100 frames on")
    H.setPad({})
  end),
  H.call(function() local r = H.requestLoadState(H.vars.door.blob); H.vars.dl = r end),
  H.waitFrames(2),
  H.call(function() H.checkReq(H.vars.dl, "door snapshot reload") end),
  stepOntoTrigger(),
  box("door", FIELD),
  -- 3. the Whelk's battle: from where the door's last branch left it, page on
  --    with A to the battle's load
  H.driveUntil(function() return whelk() end, 3000, {
    H.call(function()
      ph = (ph + 1) % 8
      H.setPad(H.dialogWaiting() and ph < 4 and { "a" } or {})
    end),
  }, "the Whelk's battle loads"),
  H.call(function() H.assertEq(bwait, false, "whelk: the snapshot is before the dialogue waits") end),
  box("whelk", BATTLE),
  H.call(function()
    H.log(string.format("battle_dialogb: A's frames to go on: march %d, door %d, whelk %d",
      LAT.march or -1, LAT.door or -1, LAT.whelk or -1))
  end),
}))
