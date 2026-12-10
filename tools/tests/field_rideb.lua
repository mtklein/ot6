-- @suite savestate=figaro_matron
-- field_rideb.lua -- the chocobo ride out of Figaro goes on when its boxes are
-- closed with B, as with A (v0.59).
--
-- The ride (event_main.asm, after the courtyard guard's submerge): three
-- ASYNC boxes ($00A1, $00A2, $00A6), each followed by a wait.  Vanilla waited
-- with `loop 255 / wait 1 / loop_until $01B4` -- switch $01B4 is the A button,
-- and loop_until loops with no count -- for the A press that closes the box;
-- closed with B, the scene stood still until A was pressed (the opening
-- played with B, build/attempts/dialogb-opening/runs/edgar_page_trace).  Since
-- v0.59 the three waits are `wait_dlg` (Ot6RideWait1-3): the box closing.
--
-- figaro_matron, then gen_edgar's phases 6-9 and the courtyard guard (its own
-- code, copied), the guard's scene and its battle paged with A, then one
-- snapshot as the ride's first box ($00A0) opens and two branches, the same
-- driver with one button (the battle is kept out of them: which button was
-- last pressed before a battle moves its timing by a few frames, vanilla's
-- controller code, not the boxes):
--   A   every box paged with A, to control on the world map: FA frames after
--       the snapshot;
--   B   the same with B for A at every field box: the ride must not stand
--       still (RULE ride: the event parked on one of the three waits, no box
--       open, 300 frames), and must reach the world map FA frames after
--       the snapshot too (RULE ride-same).
-- Red on 0e7fdadc's ROM (v0.59's candidate) and on each of the mutants
-- ridewait1-3, which put one vanilla loop back, at RULE ride naming its wait.
-- Reads and presses only.
local H = dofile("tools/tests/lib/ot6.lua")
-- #573: every battle frame of the opening's fights is held to the shield lines'
-- screen invariant (lib/ot6.lua M.hudScreenCheck); a violation fails the leg.

-- event switch id -> live bit (event bitfield base $1E80, bit = id & 7)
local function sw(id) return (H.readByte(0x1e80 + (id >> 3)) >> (id & 7)) & 1 end
-- field object i's live tile (pixel coords >> 4, block stride $29)
local function objX(i) return H.readWord(0x086a + 0x29 * i) >> 4 end
local function objY(i) return H.readWord(0x086d + 0x29 * i) >> 4 end
-- map compares stay masked: loaders leave flag bits in $1F64's high byte
local function map() return H.mapId() & 0x1ff end
local function gil()
  return H.readByte(0x1860) + H.readByte(0x1861) * 256 + H.readByte(0x1862) * 65536
end
local function invCount(id)
  for i = 0, 255 do
    if H.readByte(0x1869 + i) == id then return H.readByte(0x1969 + i) end
  end
  return 0
end
-- a menu module owns the CPU (the field's own "menu opening" flag; safe
-- here because no battle happens anywhere in the castle to alias it)
local function menuUp() return H.readByte(0x0059) ~= 0 end

local function calm(n, extra)
  local cnt = 0
  return function()
    local ok = H.hasControl() and H.tileAligned() and (not extra or extra())
    cnt = ok and cnt + 1 or 0
    return cnt >= n
  end
end

-- calm()'s world-module twin, for after the submerge: the overworld is a
-- separate engine with its own position and control registers.  The
-- submerge cutscene visits the world map briefly partway through, with
-- worldHasControl() true on a black screen; requiring a lit screen too
-- rejects that transient, which is why the brightness term is required
-- and n is 120 rather than 30.
local function worldCalm(n)
  local cnt = 0
  return function()
    local ok = H.worldMode() and H.worldHasControl() and H.worldAligned()
      and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
    cnt = ok and cnt + 1 or 0
    return cnt >= n
  end
end

local function where(tag)
  H.log(string.format(
    "[%s] f%d map=%d (%d,%d) $0004=%d $0005=%d $0006=%d $0308=%d $0311=%d " ..
    "$0313=%d $0315=%d $01F0=%d $01F1=%d $01F8=%d gil=%d party=%d%d%d%d%d%d",
    tag, H.frame, map(), H.fieldX(), H.fieldY(), sw(0x0004), sw(0x0005),
    sw(0x0006), sw(0x0308), sw(0x0311), sw(0x0313), sw(0x0315), sw(0x01F0),
    sw(0x01F1), sw(0x01F8), gil(),
    H.readByte(0x1850) & 7, H.readByte(0x1851) & 7, H.readByte(0x1852) & 7,
    H.readByte(0x1853) & 7, H.readByte(0x1854) & 7, H.readByte(0x1855) & 7))
end

-- crossDoor/talkTo/buy expand to several steps; H.cond with an always-true
-- predicate wraps a list into a single step object (a bare list can't be
-- spliced into a step list).
local function seq(steps) return H.cond(function() return true end, steps) end

local aPhase = 0



-- Cross the entrance whose source tile is (sx,sy), landing on map dm at
-- (dx,dy).  The door tile is a wall until CheckDoor opens it, so BFS
-- cannot plan through it: the crossing is navTo to a neighbouring tile
-- plus one continuous hold into the door, with the staging tile and hold
-- direction derived by BFS-ing each neighbour and taking the first one
-- reachable right now.  The neighbour set is all eight (not four) because
-- a door at the head of a staircase can only be entered diagonally; a
-- diagonal candidate must also be a move the engine would actually
-- produce there (H.canStep).
local DIAGSTAGE = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
  { -1, 1, "upright" }, { -1, -1, "downright" },
  { 1, -1, "downleft" }, { 1, 1, "upleft" },
}
local function crossDoor(sx, sy, dm, dx, dy, what, fixed)
  local pick, startMap
  local function stage()
    if not pick then
      pick = fixed
      if not pick then
        for _, c in ipairs(DIAGSTAGE) do
          local cx, cy, move = sx + c[1], sy + c[2], c[3]
          local press = H.movePress(move)
          if H.bfsPath(cx, cy)
             and (press == move or H.canStep(cx, cy, move)) then
            pick = { cx, cy, press }; break
          end
        end
      end
      pick = pick or { sx, sy + 1, "up" }
      H.log(string.format("%s: staging (%d,%d), hold %s into (%d,%d)",
        what, pick[1], pick[2], pick[3], sx, sy))
    end
    return pick
  end
  local settled = calm(20)
  return seq({
    H.call(function() pick, startMap = nil, map() end),
    -- A staircase entrance sits on an ordinary walkable tile, so BFS may
    -- route straight across it before the hold starts; a map change
    -- counts as arrival, and the far-side assert below still checks it
    -- was the right map.
    H.navTo(function() return stage()[1] end, function() return stage()[2] end,
      { maxFrames = 9000, playBattles = "tactical",
        arrive = function() return map() ~= startMap end }),
    H.driveUntil(function()
      return map() ~= startMap or (H.fieldX() == dx and H.fieldY() == dy)
    end, 1800, {
      H.call(function()
        aPhase = (aPhase + 1) % 8
        if H.dialogWaiting() then H.setPad(aPhase < 4 and { "a" } or {}); return end
        H.setPad({ [stage()[3]] = true })
      end),
    }, what),
    H.release(),
    H.waitUntil(settled, 1800, what .. ": far-side control"),
    H.waitUntil(function()
      return (emu.getState()["ppu.screenBrightness"] or 0) >= 15
    end, 900, what .. ": fade-in", 10),
    H.waitFrames(30),
    H.call(function()
      H.assertEq(map(), dm, what .. ": landed on the right map")
      H.log(string.format("%s: DONE (%d,%d) frame=%d", what,
        H.fieldX(), H.fieldY(), H.frame))
    end),
  })
end

-- Talk to object `obj`.  CheckNPCs activates whatever the object map
-- holds one tile in the party's facing direction while A is held.  A
-- short directional tap does not turn the party; the drive holds the
-- direction until the facing byte reads the wanted value, then edge-taps
-- A.  Facing: 0 up, 1 right, 2 down, 3 left.
local FACE = { up = 0, right = 1, down = 2, left = 3 }

local function talkTo(obj, what, maxFrames)
  local engaged = false
  local function objAt() return objX(obj), objY(obj) end
  local function adjacent()
    local ox, oy = objAt()
    return math.abs(ox - H.fieldX()) + math.abs(oy - H.fieldY()) == 1
  end
  local function facing()
    return H.readByte(0x087f + H.readWord(0x0803))
  end
  -- first adjacent tile BFS can currently reach; re-resolved at most every
  -- 30 frames because NPCs wander
  local apFrame, apPick = -1000, nil
  local function approach()
    if H.frame - apFrame >= 30 then
      apFrame = H.frame
      local ox, oy = objAt()
      local cand = { { ox, oy + 1 }, { ox, oy - 1 }, { ox - 1, oy }, { ox + 1, oy } }
      apPick = cand[1]
      for _, c in ipairs(cand) do
        if H.bfsPath(c[1], c[2], NAV.blocked) then apPick = c; break end
      end
    end
    return apPick
  end
  local function walkStep()
    return H.navTo(function() return approach()[1] end,
                   function() return approach()[2] end, {
      arrive = function()
        return engaged or (adjacent() and H.hasControl() and H.tileAligned())
      end,
      maxFrames = maxFrames or 9000, playBattles = "tactical",
    })
  end
  -- One activation attempt.  Soft rounds give up without failing (the NPC
  -- wandered off; walk back and try again); the last round raises.
  local function pokeStep(round, budget, hard)
    local started, waited, aPh = 0, 0, 0
    return H.driveUntil(function()
      started = (H.eventRunning() or H.dialogWaiting() or menuUp())
        and started + 1 or 0
      if started >= 8 then engaged = true; return true end
      waited = waited + 1
      return not hard and waited > budget
    end, budget + 120, {
      H.call(function()
        aPh = (aPh + 1) % 8
        if waited % 300 == 0 then
          local ox, oy = objAt()
          H.log(string.format("  %s: f%d me=(%d,%d) npc=(%d,%d) adj=%s ctl=%s face=%d",
            what, H.frame, H.fieldX(), H.fieldY(), ox, oy, tostring(adjacent()),
            tostring(H.hasControl()), facing()))
        end
        if not (H.hasControl() and adjacent()) then H.setPad({}); return end
        local ox, oy = objAt()
        local dx, dy = ox - H.fieldX(), oy - H.fieldY()
        local dir = dx == 1 and "right" or dx == -1 and "left"
                 or dy == 1 and "down" or "up"
        if facing() ~= FACE[dir] then H.setPad({ [dir] = true }); return end
        H.setPad(aPh < 4 and { "a" } or {})
      end),
    }, string.format("%s: activation round %d", what, round))
  end
  return seq({
    H.logStep(function()
      local ox, oy = objAt()
      return string.format("%s: object %d at (%d,%d); party at (%d,%d) f%d",
        what, obj, ox, oy, H.fieldX(), H.fieldY(), H.frame)
    end),
    walkStep(), pokeStep(1, 600, false),
    -- round 2, written out flat: repeatN cannot replay navTo/driveUntil
    -- bodies (their latched state carries over)
    H.cond(function() return not engaged end,
      { walkStep(), pokeStep(2, 900, true) }, {}),
    H.logStep(function()
      return string.format("%s: engaged at frame %d", what, H.frame)
    end),
  })
end

-- the three waits, Ot6RideWait1-3 (the same addresses on the candidate's ROM,
-- whose loops have the same size): bank $CA, $646C, $6485, $64A7, 7 bytes each
local WAITS = { 0xCA646C, 0xCA6485, 0xCA64A7 }
local function rideWait()
  local pc = H.readByte(0x00e7) * 65536 + H.readByte(0x00e6) * 256 + H.readByte(0x00e5)
  for i, a in ipairs(WAITS) do if pc >= a and pc < a + 8 then return i, pc end end
  return nil, pc
end

local snap, req = nil, nil
local RIDEW = H.newWalkFighter("field_rideb: the submerge")
local FA
local function ride(btn)
  local W = H.newWalkFighter("field_rideb: " .. btn)
  local ph, parked, done = 0, 0, worldCalm(120)
  local stuck, boxes, closedBy = nil, 0, 0
  local wasOpen, t0 = false, 0
  return {
    H.call(function() ph, parked, stuck, boxes, wasOpen, t0 = 0, 0, nil, 0, false, H.frame end),
    H.driveUntil(function()
      if done() then return true end
      local i, pc = rideWait()
      local open = H.readByte(0x00ba) ~= 0 and not H.battleLoadStarted()
      if open ~= wasOpen then
        if open then boxes = boxes + 1 end
        H.log(string.format("[ride %s] +%d box %s dlg $%04X", btn, H.frame - t0, open and "opens" or "closes",
          H.readWord(0x00d0) & 0x1fff))
      end
      wasOpen = open
      parked = (i and not open) and parked + 1 or 0
      if parked >= 300 then stuck = { i, pc }; return true end
      return false
    end, 60000, {
      H.call(function()
        ph = (ph + 1) % 8
        if W.frame() then return end
        -- B for A at field boxes only: a battle's text is paged with A in both
        if H.dialogWaiting() then
          H.setPad(ph < 4 and { H.battleLoadStarted() and "a" or btn } or {})
          return
        end
        H.setPad({})
      end),
    }, "the ride, paged with " .. btn),
    H.call(function()
      H.setPad({})
      if stuck then
        error(string.format("RULE ride: paged with %s, the ride stands still at wait %d (event PC $%06X), " ..
          "no box open, 300 frames (f%d)", btn, stuck[1], stuck[2], H.frame), 0)
      end
      H.assertEq(H.worldMode() and H.worldHasControl(), true, btn .. ": control on the world map")
      H.assertEq(H.readByte(0x11fa) & 3, 2, btn .. ": riding a chocobo ($11FA&3=2)")
      H.log(string.format("field_rideb: paged with %s, the world map %d frames after the snapshot, %d field box(es) opened on the way",
        btn, H.frame - t0, boxes))
      if btn == "a" then FA = H.frame - t0
      else H.assertEq(H.frame - t0, FA, "RULE ride-same: paged with B, the ride reaches the world map as many frames after the snapshot as with A") end
    end),
  }
end

local function flat(list)
  local out = {}
  for _, s in ipairs(list) do
    if s.tick then out[#out + 1] = s
    else for _, t in ipairs(flat(s)) do out[#out + 1] = t end end
  end
  return out
end

H.run({ maxFrames = 200000 }, flat({
  H.loadState("build/states/figaro_matron.mss.lua"),
  H.waitFrames(10),
  -- ==================================================================== --
  -- PHASE 6: back to the throne.  The west arc is a dead end, so the
  -- return re-crosses the chamber staircase (K3) from the other side;
  -- it's reachable only up-left from (65,43).
  -- ==================================================================== --
  crossDoor(67, 28, 55, 12, 28, "K1 matron's room -> WEST RING"),
  crossDoor(23, 31, 59, 66, 49, "K2 west ring -> west wing"),
  crossDoor(64, 42, 59, 49, 59, "K3 west wing -> west chamber (stair)"),
  crossDoor(47, 61, 55, 23, 26, "K4 west chamber -> inner courtyard"),
  crossDoor(28, 13, 59, 27, 28, "K5 inner courtyard -> throne hall"),
  crossDoor(27, 13, 58, 102, 55, "K6 throne hall -> THRONE ROOM"),
  H.call(function() where("second audience") end),

  -- ==================================================================== --
  -- PHASE 7: Kefka.  Talking to EDGAR now triggers his arrival; the party
  -- becomes EDGAR alone and control returns in the courtyard.
  -- ==================================================================== --
  talkTo(16, "EDGAR (second audience)", 9000),
  H.advanceStory(calm(30, function()
    return map() == 55 and sw(0x0311) == 1
  end), 30000, { playBattles = "tactical" }),
  H.call(function()
    H.assertEq(sw(0x0311), 1, "Kefka scene ran ($0311 set)")
    H.assertEq(sw(0x0315), 0, "$0315 cleared by the scene")
    H.assertEq(map(), 55, "control returns in the courtyard")
    where("Kefka arrived")
    H.screenshot("figaro_kefka")
  end),

  -- ==================================================================== --
  -- PHASE 8: the confrontation, then LOCKE's regroup.  Both troopers'
  -- switches are map-local and don't survive a door, so both must be
  -- talked to here, after Kefka arrives, or the confrontation is a
  -- silent no-op.
  -- ==================================================================== --
  talkTo(21, "trooper east", 9000),
  H.advanceStory(calm(20, function() return sw(0x01F0) == 1 end), 9000,
    { playBattles = "tactical" }),
  H.call(function() H.assertEq(sw(0x01F0), 1, "$01F0 set (east trooper)") end),
  talkTo(22, "trooper west", 9000),
  H.advanceStory(calm(20, function() return sw(0x01F1) == 1 end), 9000,
    { playBattles = "tactical" }),
  H.call(function() H.assertEq(sw(0x01F1), 1, "$01F1 set (west trooper)") end),
  talkTo(20, "KEFKA", 9000),
  H.advanceStory(calm(30, function()
    return map() == 55 and sw(0x0006) == 1
  end), 30000, { playBattles = "tactical" }),
  H.call(function()
    H.assertEq(sw(0x0006), 1, "confrontation done ($0006 set)")
    where("Kefka done")
  end),
  talkTo(27, "LOCKE (regroup)", 9000),
  H.advanceStory(calm(30, function()
    return map() == 55 and sw(0x0313) == 1
  end), 30000, { playBattles = "tactical" }),
  H.call(function()
    H.assertEq(sw(0x0313), 1, "$0313 set (guest-room LOCKE armed)")
    H.assertEq(sw(0x0315), 1, "$0315 set (courtyard guard re-armed)")
    H.assertEq(sw(0x01FF), 1, "$01FF set (regroup done)")
    where("regrouped")
  end),

  -- ==================================================================== --
  -- PHASE 9: the burning night.  The guest-room LOCKE runs the whole
  -- night scene; he's on the east arc, so this crossing uses the map-60
  -- route the west leg never needed.
  -- ==================================================================== --
  crossDoor(33, 24, 60, 103, 29, "K7 inner courtyard -> map 60"),
  crossDoor(96, 26, 59, 81, 11, "K8 map 60 -> east wing (diagonal stair)"),
  crossDoor(80, 18, 55, 33, 33, "K9 east wing -> EAST RING"),
  crossDoor(44, 26, 59, 79, 52, "K10 east ring -> guest wing"),
  talkTo(19, "LOCKE (guest room)", 9000),
  H.advanceStory(calm(30, function()
    return map() == 55 and sw(0x01F8) == 1
  end), 40000, { playBattles = "tactical" }),
  H.call(function()
    H.assertEq(sw(0x01F8), 1, "the burning night ran ($01F8 set)")
    H.assertEq(map(), 55, "back on map 55, at night")
    where("burning night")
    H.screenshot("figaro_night")
  end),

  -- ==================================================================== --
  -- PHASE 10: the submerge.  The courtyard guard triggers the chocobo
  -- ride out onto the world map; from there it is world-module RAM, not
  -- field RAM, so the settle predicate changes too.
  -- ==================================================================== --
  talkTo(19, "courtyard guard (submerge)", 9000),

  -- the guard's scene: the submerge and its battle, paged with A, up to the
  -- ride's first box ($00A0, LOCKE's "This is great!"); there, one snapshot,
  -- two branches (the battle before it is left out of them: the buttons
  -- pressed before a battle change its timing, A or B)
  H.withReset(H.driveUntil(function()
    return H.readByte(0x00ba) ~= 0 and not H.battleLoadStarted() and (H.readWord(0x00d0) & 0x1fff) == 0x00A0
  end, 30000, {
    H.call(function()
      aPhase = (aPhase + 1) % 8
      if RIDEW.frame() then return end
      H.setPad(H.dialogWaiting() and aPhase < 4 and { "a" } or {})
    end),
  }, "the submerge, to the ride's first box"), function() aPhase = 0 end),
  H.call(function() req = H.requestSaveState() end),
  H.waitFrames(2),
  H.call(function() H.checkReq(req, "the submerge snapshot"); snap = req.blob end),
  ride("a"),
  H.call(function() req = H.requestLoadState(snap) end),
  H.waitFrames(2),
  H.call(function() H.checkReq(req, "the submerge snapshot reload") end),
  ride("b"),
}))
