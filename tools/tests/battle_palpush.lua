-- @suite slow
-- battle_palpush.lua -- a break flash keeps no hold on a monster's colours
-- once it is over, whatever the animations around it save and put back
-- (v0.64, the World of Balance audit of v0.63).
--
-- v0.63's Kefka at Narshe: a break flash parked him on obj palette 3 (the
-- flash's white) in w7e80db for each white phase; Celes's Runic began inside
-- one, and its PushMonsterPalID saved that palette 3; the flash ended
-- (handing back his own palette), and the Runic's PopMonsterPalID, 40 frames
-- later, put palette 3 back.  Nothing handed it back again, and he was drawn
-- in whatever palette 3 held for the rest of the fight
-- (build/attempts/wob-audit-v063/, build/attempts/wt/v064-palette/).  Since
-- v0.64 the flash's white is drawn as the NMI builds the sprite
-- (Ot6MonObjPal) and w7e80db is never written.
--
-- Staged (declared, tools/state_write_waivers.txt): on every battle frame each
-- living monster whose flash is idle gets a new one, as Ot6BreakStart starts
-- it (the tick at the full count, the painter woken, its own palette bits
-- banked for the hand-back the ROMs before v0.64 made; palette 3 is not
-- refilled white), so every push comes inside a flash; a body pushed inside a
-- white phase gets no new flash until the next pop, so the flash runs out
-- before a pop that comes later (the Kefka case).  A push alone does not
-- give it: most animations push again after their damage, and only the last
-- push before a pop is put back (one save area).  And a pending flash (the
-- tick at $ff, the damage frame still to come) is staged on the drawings of
-- an idle body, every other one: as the NMI enters Ot6MonObjPal for it, its tick is $ff, and
-- it is put back to idle as the drawing returns, so only that drawing sees it
-- (the main loop, which would fire it, never does).  Played: Continue
-- esper-mtn-save-v1, pace beside the save point into random battles, fought
-- out by the driver; the actions' animations push and pop as they come.  A
-- run moves through battles until two pushes inside a white phase have had
-- their pop after the flash, at most MAXBATTLES.
--
-- Read, per monster each time the NMI builds its sprite (one_mon_obj_set's
-- `stz $3c`, the same offset on every ROM: the attribute bits in A, the slot
-- in X), and every write to w7e80db with the writer's bank (a palette 3 that
-- bank $F0 wrote, carried through a push and its pop, is the flash's):
--   RULE staged  at least two pushes inside a white phase, the last before
--                their pop, popped after the flash (the overlap) were played;
--   RULE own     a monster with no flash live is drawn on w7e80db's palette,
--                and that palette is not a palette 3 the flash put there;
--                a pending one ($ff, staged) among them, at least 24 times;
--   RULE flash   a monster on a white phase of its flash is drawn on palette 3.
-- v0.62's ROM is red at RULE own; the mutants palnowhite (no white phase) and
-- palstuck (the white drawn with no flash live) at RULE flash and RULE own;
-- palpend (the pending test gone: $ff's phase bit drawn white) at RULE own.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local BRKTICK = 0xED76          -- OT6_BRKTICK, by slot offset 0,2..10
local BRKPAL = 0xED82           -- OT6_BRKPAL (read only by the ROMs before v0.64)
local BRKLIVE = 0xED75          -- OT6_BRKLIVE
local FLASH = 0x18              -- OT6_BREAK_FLASH
local SPR = 0x7E80DB            -- w7e80db, by slot offset
local MAXBATTLES = 8
local WANT = 2

local function tick(s) return H.readByte(BRKTICK + s * 2) end
local function present(s) return (H.readByte(0x3AA8 + s * 2) & 1) == 1 end
local function alive(s)
  return present(s) and (H.readByte(0x3EEC + s * 2) & 0xC2) == 0 and H.readWord(0x3BFC + s * 2) > 0
end
local function live(t) return t ~= 0 and t ~= 0xFF end
local function white(t) return live(t) and (t & 0x04) ~= 0 end

local staging = false
local taint, savedTaint = {}, {}           -- palette 3 the flash wrote, per slot
local pushedWhite, held = {}, {}           -- the last push came inside this slot's white phase; no new flash
local S = { staged = 0, overlaps = 0, pushes = 0, pushWhite = 0, own = 0, ownBad = 0, flash = 0, flashBad = 0,
            battles = 0, slots = 0, pend = 0, pendBad = 0 }
local pendAt, pendOdd = {}, {}             -- the slots whose drawing has a staged $ff tick; the alternation
local overlapAt = {}                       -- the pushes counted, by frame
local firstOwn, firstFlash

local function arm()
  local push, pop = H.sym("PushMonsterPalID"), H.sym("PopMonsterPalID")
  local popEnd = pop + 13
  local obj = H.sym("one_mon_obj_set") + 24          -- stz $3c: A = the attribute bits, X = the slot offset
  H.assertEq(H.readRomByte(obj & 0x3FFFFF), 0x64, "one_mon_obj_set+24 is the `stz $3c` after the attribute bits")
  emu.addMemoryCallback(function(a, v)
    if (a - SPR) % 2 ~= 0 then return end
    local s = (a - SPR) // 2
    local pc = emu.getState()["cpu.pc"]
    local k = emu.getState()["cpu.k"]
    local p3 = (v & 0x0E) == 0x06
    if k == 0xC1 and (k * 0x10000 + pc) >= pop and (k * 0x10000 + pc) <= popEnd then
      taint[s] = p3 and savedTaint[s] or false
    else
      taint[s] = p3 and k == 0xF0
    end
  end, emu.callbackType.write, SPR, SPR + 10)
  emu.addMemoryCallback(function()
    if not staging then return end
    S.pushes = S.pushes + 1
    -- one save area: the last push before a pop is what the pop puts back
    for s = 0, 5 do
      savedTaint[s] = taint[s] or false
      pushedWhite[s] = nil
      if present(s) and white(tick(s)) then
        pushedWhite[s], held[s] = H.frame, true
        S.pushWhite = S.pushWhite + 1
      end
    end
  end, emu.callbackType.exec, push, push)
  emu.addMemoryCallback(function()
    if not staging then return end
    for s = 0, 5 do
      held[s] = nil
      if pushedWhite[s] and not live(tick(s)) then
        S.slots = S.slots + 1
        if not overlapAt[pushedWhite[s]] then overlapAt[pushedWhite[s]], S.overlaps = true, S.overlaps + 1 end
        H.log(string.format("[palpush] f%d slot %d: the push at f%d came inside its white phase, the pop after the "
          .. "flash (w7e80db %02X, saved %02X)", H.frame, s, pushedWhite[s], H.readByte(SPR + s * 2),
          H.readByte(0x7E810B + s * 2)))
        pushedWhite[s] = nil      -- (a second pop of the same save is not another overlap)
      end
    end
  end, emu.callbackType.exec, pop, pop)
  -- the pending stage: an idle body's tick is $ff for this drawing only
  local mop = H.sym("Ot6MonObjPal")
  emu.addMemoryCallback(function()
    if not staging then return end
    local x = emu.getState()["cpu.x"] & 0xFFFF
    if x > 10 or x % 2 ~= 0 then return end
    -- every other idle drawing of a slot, so the idle ones are read too (palstuck)
    if tick(x // 2) == 0 and present(x // 2) then
      pendOdd[x // 2] = not pendOdd[x // 2]
      if pendOdd[x // 2] then
        H.writeByte(BRKTICK + x, 0xFF)
        pendAt[x // 2] = true
      end
    end
  end, emu.callbackType.exec, mop, mop)
  emu.addMemoryCallback(function()
    local st = emu.getState()
    local x = st["cpu.x"] & 0xFFFF
    if x > 10 or x % 2 ~= 0 then return end
    local s = x // 2
    local staged = pendAt[s]
    if staged then pendAt[s] = nil end
    if not staging then
      if staged then H.writeByte(BRKTICK + x, 0) end
      return
    end
    local drawn = ((st["cpu.a"] & 0xFF) >> 1) & 7
    local t = tick(s)
    if staged then
      H.writeByte(BRKTICK + x, 0)
      S.pend = S.pend + 1
    end
    -- what vanilla's own bytes draw: (w7e80db | w7e80db+1) & w7e80e7+1
    local own = (((H.readByte(SPR + x) | H.readByte(SPR + 1 + x)) & H.readByte(0x7E80E8 + x)) >> 1) & 7
    if white(t) then
      S.flash = S.flash + 1
      if drawn ~= 3 then
        S.flashBad = S.flashBad + 1
        firstFlash = firstFlash or string.format("f%d slot %d drawn on palette %d on a white phase (tick %02X)",
          H.frame, s, drawn, t)
      end
    elseif not live(t) then
      S.own = S.own + 1
      if drawn ~= own or taint[s] then
        S.ownBad = S.ownBad + 1
        if staged then S.pendBad = S.pendBad + 1 end
        if not firstOwn then
          firstOwn = string.format("f%d slot %d drawn on palette %d, w7e80db's is %d%s, no flash live (tick %02X%s)",
            H.frame, s, drawn, own, taint[s] and " (a palette 3 the flash wrote, through a push and its pop)" or "", t,
            staged and ", staged pending" or "")
          H.log("[palpush] RULE own first broken: " .. firstOwn)
        end
      end
    end
  end, emu.callbackType.exec, obj, obj)
  -- the staging: on every battle frame a flash on each living body whose
  -- flash is idle, as Ot6BreakStart starts one (its tick at the full count,
  -- the painter woken, the body's own palette bits banked for the hand-back
  -- the ROMs before v0.64 made; palette 3 is not refilled), so every push
  -- comes inside one; a body pushed inside a white phase is let be (no new
  -- flash) until a pop, so its flash runs out before the pop that comes
  -- after it.  A body on palette 3 is not staged (Ot6BreakStart refuses it).
  emu.addEventCallback(function()
    if not staging or not H.battleActive() then return end
    for s = 0, 5 do
      local b = H.readByte(SPR + s * 2) & 0x0E
      if alive(s) and tick(s) == 0 and b ~= 0x06 and not held[s] then
        H.writeByte(BRKPAL + s * 2, b)
        H.writeByte(BRKTICK + s * 2, FLASH)
        H.writeByte(BRKLIVE, FLASH)
        S.staged = S.staged + 1
      end
    end
  end, emu.eventType.endFrame)
end

local function battle()
  return H.seqStep({
    H.call(function()
      S.battles = S.battles + 1
      taint, savedTaint, pushedWhite, held = {}, {}, {}, {}
      staging = true
      H.log(string.format("[palpush] battle %d: formation $%03X, seed $%02X", S.battles,
        H.readWord(0x11E0) & 0x3FF, H.readByte(0xBE)))
    end),
    H.kitBattle({}, {}),
    H.call(function()
      staging = false
      H.log(string.format("[palpush] after battle %d: %d pushes, %d inside a white phase, %d popped after the flash; "
        .. "own %d/%d drawn right (pending %d/%d), white %d/%d", S.battles, S.pushes, S.pushWhite, S.overlaps,
        S.own - S.ownBad, S.own, S.pend - S.pendBad, S.pend, S.flash - S.flashBad, S.flash))
    end),
  })
end

H.run({ maxFrames = 600000 }, {
  H.bootCheckpoint("esper-mtn-save-v1"),
  H.call(arm),
  H.paceToEncounter("palpush"),
  H.driveUntil(function() return S.ended and (S.overlaps >= WANT or S.battles >= MAXBATTLES or S.ownBad > 0) end, 500000, {
    H.call(function() S.ended = false end),
    H.cond(function() return not H.battleLoadStarted() end, { H.paceToEncounter("palpush", 0) }, {}),
    battle(),
    H.call(function() S.ended = true end),
  }, "the staged overlaps"),
  H.call(function()
    H.log(string.format("[palpush] %d battles: %d pushes, %d inside a white phase, %d popped after the flash "
      .. "(%d bodies); RULE own %d of %d drawings right; RULE flash %d of %d", S.battles, S.pushes, S.pushWhite,
      S.overlaps, S.slots,
      S.own - S.ownBad, S.own, S.flash - S.flashBad, S.flash))
    H.assertEq(S.ownBad, 0, "RULE own: a monster with no flash live is drawn on its own palette, not one the "
      .. "flash left (" .. tostring(S.ownBad) .. " drawings; first " .. tostring(firstOwn) .. ")")
    H.assertEq(S.pend >= 24, true, string.format("RULE own: a pending flash ($ff, staged) was drawn %d times "
      .. "(want 24 or more)", S.pend))
    H.assertEq(S.flash >= 24 and S.flashBad == 0, true, string.format("RULE flash: a monster on a white phase is "
      .. "drawn on palette 3 (%d of %d drawings; first %s)", S.flash - S.flashBad, S.flash, tostring(firstFlash)))
    H.assertEq(S.overlaps >= WANT, true, string.format("RULE staged: %d pushes inside a white phase popped after "
      .. "the flash, in %d battles (want %d)", S.overlaps, S.battles, WANT))
    H.log("[palpush] PASS")
  end),
})
