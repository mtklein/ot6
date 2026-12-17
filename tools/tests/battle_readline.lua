-- @suite savestate=tentacles_entry slow
-- battle_readline.lua -- #565's reading of a new boss's line (Driver:scanPlan, lib/ot6.lua): the Scan, the probe,
-- and their negative controls.
--
-- The rule.  In an event battle, a standing body with M.SCAN_SHIELDS (5) or more shields whose line shows fewer
-- keys than it will once read (its weak classes; its weak elements less what it absorbs, OT6_WEAKLATE applied) is
-- Scanned once by the first member with Scan in its list and a Fight row; a body vanilla will not let anyone Scan
-- ($3c80 bit 4) is instead tried once with each member's weapon class (a 0-BP Fight, once a battle a member, only
-- while one or two bodies stand).  The levers SCAN_OFF and PROBE_OFF (OT6_LEVERS, or the M fields) are the driver
-- before #565, and are this suite's negative controls.
--
-- What it asserts, each arm from its own fixture, nothing staged (the party, its gear, levels and MP are the
-- line's own; the fights are the generators' fighters' shape):
--   1. scan, on   tentacles_entry (wor_edgar's capture as the Tentacles' battle opens: CELES, who knows Scan,
--                 SABIN and EDGAR; four bodies of 5 shields, all '?' on a first meeting): within the first
--                 3,000 frames the rule plans a Scan, a party Scan ($02/$18) executes, and 300 frames after it
--                 every standing gauged body's line shows every key it has (the reveal).
--   2. scan, off  the same entry with SCAN_OFF: no Scan planned or executed in the same frames, the party acts
--                 (three actions or more), and a body still shows a '?' (so arm 1's reveal was the Scan's).
--   3. probe, on  kefka_entry (narshe_battle's capture one tile from KEFKA, $14A: vanilla will not scan him):
--                 within 4,000 frames of the battle's opening at least one probe, at most one per member, every
--                 one on $14A, and no Scan planned at him.
--   4. probe, off the same with PROBE_OFF: no probe, and the party acts.
-- Mutants (the control arms are the rule switched off): arm 2 and arm 4 are the red cases of arms 1 and 3.

local H = dofile("tools/tests/lib/ot6.lua")
local TENT = "build/states/tentacles_entry.mss.lua"
local KEFKA_ENTRY = "build/states/kefka_entry.mss.lua"
local KEFKA = 0x014A

local C = { scans = 0, acts = 0 }
local function watch()
  local a = H.sym("ExecCmd@battle_code")
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xffff
    local cmd, atk = H.readByte(0xB5), H.readByte(0xB6)
    if x < 8 and x % 2 == 0 and cmd ~= 0x2E and cmd ~= 0x2F then
      C.acts = C.acts + 1
      if cmd == 0x02 and atk == 0x18 then
        C.scans = C.scans + 1
        C.scanAt = C.scanAt or H.frame
      end
    end
  end, emu.callbackType.exec, a, a)
end
local function reset() C.scans, C.acts, C.scanAt, C.log0 = 0, 0, nil, #H.r565Log end
local function planned(kind)
  local t = {}
  for i = C.log0 + 1, #H.r565Log do if H.r565Log[i].kind == kind then t[#t + 1] = H.r565Log[i] end end
  return t
end
-- the keys a standing gauged body's line does not show yet: classes, elements
local function unshown(s)
  local row = H.readByte(0x3EA4 + s * 2) & 0x3F
  if row == 0x3F then row = 0 end
  return row & ~H.readByte(0x3EA5 + s * 2) & 0x3F, H.shownWeakElems(s) & ~H.readByte(0x3E91 + s * 2) & 0xFF
end
local function gauged(s)
  return H.monStanding(s) and H.readByte(0x3E41 + s * 2) >= H.SCAN_SHIELDS
end

-- the line's own fighters: gen_wor_edgar's at the Tentacles (tactical, Air Blade, bank 3), battle_kefka's at KEFKA
local TENT_FIGHT = { tactical = true, boost = true, bank = 3, items = true, blitz = 0x62 }
local KEFKA_FIGHT = { tactical = true, boost = true, bank = 2, items = true, cure = false, runic = true, healer = 0,
  healPercent = 70, tool = H.AUTOCROSSBOW }

local function fight(tag, opts, frames)
  local F, n = nil, 0
  return H.seqStep({
    H.call(function() F = H.newFightDriver(tag, opts); n = 0 end),
    H.driveUntil(function() n = n + 1; return n >= frames end, frames + 10, {
      H.call(function()
        if H.battleLoadStarted() then F.frame() else F.idle() end
      end),
    }, tag .. ": the fight's first frames"),
  })
end

local function engage()
  return H.seqStep({
    H.hold({ "down" }), H.waitFrames(4), H.release(), H.waitFrames(8),
    H.driveUntil(function() return H.battleLoadStarted() end, 2000, {
      H.hold({ "a" }), H.waitFrames(8), H.release(), H.waitFrames(8),
    }, "clean A into KEFKA"),
    H.waitUntil(function() return H.battleActive() end, 3000, "KEFKA's battle up", 10),
  })
end

H.run({ maxFrames = 40000 }, {
  H.call(function() watch() end),
  -- 1. scan, on
  H.loadState(TENT),
  H.waitUntil(function() return H.battleActive() end, 3000, "the Tentacles' battle is up", 2),
  H.call(function()
    H.SCAN_OFF, H.PROBE_OFF = false, false
    reset()
    local q = 0
    for s = 0, 5 do if gauged(s) and (select(1, unshown(s)) ~= 0) then q = q + 1 end end
    H.assertEq(q >= 1, true, "1. a Tentacle's line shows a '?' at the open (a first meeting: tentacles_entry)")
  end),
  fight("readline-scan", TENT_FIGHT, 3000),
  H.call(function()
    local sc = planned("scan")
    H.log(string.format("[readline] scan on: %d Scan plan(s), %d party Scan(s) executed, %d party action(s)", #sc,
      C.scans, C.acts))
    H.assertEq(#sc >= 1, true, "1. the rule plans a Scan at the Tentacles")
    H.assertEq(C.scans >= 1, true, "1. a party Scan ($02/$18) executes")
  end),
  H.lazy(function()
    return H.waitUntil(function() return C.scanAt ~= nil and H.frame - C.scanAt >= 300 end, 400, "300 frames after the Scan", 1)
  end),
  H.call(function()
    for s = 0, 5 do
      if gauged(s) then
        local c, e = unshown(s)
        H.assertEq(c | e, 0, string.format("1. slot %d ($%03X)'s line shows every key after the Scan (class $%02X, "
          .. "element $%02X unshown)", s, H.readWord(0x57C0 + s * 2), c, e))
      end
    end
  end),
  -- 2. scan, off (the control)
  H.loadState(TENT),
  H.waitUntil(function() return H.battleActive() end, 3000, "the Tentacles' battle is up again", 2),
  H.call(function() H.SCAN_OFF = true; reset() end),
  fight("readline-scan-off", TENT_FIGHT, 3000),
  H.call(function()
    H.log(string.format("[readline] scan off: %d Scan plan(s), %d party Scan(s), %d party action(s)",
      #planned("scan"), C.scans, C.acts))
    H.assertEq(#planned("scan"), 0, "2. control: with SCAN_OFF no Scan is planned")
    H.assertEq(C.scans, 0, "2. control: with SCAN_OFF no party Scan executes")
    H.assertEq(C.acts >= 3, true, "2. control: the party acted (the control is not vacuous)")
    local q = 0
    for s = 0, 5 do if gauged(s) then local c, e = unshown(s); if c | e ~= 0 then q = q + 1 end end end
    H.assertEq(q >= 1, true, "2. control: a body still shows a '?' without the Scan")
    H.SCAN_OFF = false
  end),
  -- 3. probe, on
  H.loadState(KEFKA_ENTRY),
  H.waitFrames(30),
  engage(),
  H.call(function()
    reset()
    local s = nil
    for i = 0, 5 do if H.readWord(0x57C0 + i * 2) == KEFKA and H.monStanding(i) then s = i end end
    H.assertEq(s ~= nil, true, "3. KEFKA $14A stands (formation 505)")
    H.assertEq(H.readByte(0x3C80 + 8 + s * 2) & 0x10, 0x10, "3. vanilla will not let him be Scanned ($3c80 bit 4)")
  end),
  fight("readline-probe", KEFKA_FIGHT, 4000),
  H.call(function()
    local pr, per = planned("probe"), {}
    H.log(string.format("[readline] probe on: %d probe(s), %d Scan plan(s), %d party action(s)", #pr,
      #planned("scan"), C.acts))
    H.assertEq(#pr >= 1, true, "3. the rule probes KEFKA")
    for _, p in ipairs(pr) do
      per[p.actor] = (per[p.actor] or 0) + 1
      H.assertEq(p.species, KEFKA, string.format("3. actor %d's probe is on KEFKA", p.actor))
    end
    for a, k in pairs(per) do H.assertEq(k, 1, string.format("3. actor %d probes once a battle", a)) end
    H.assertEq(#planned("scan"), 0, "3. no Scan is planned at a body vanilla will not scan")
  end),
  -- 4. probe, off (the control)
  H.loadState(KEFKA_ENTRY),
  H.waitFrames(30),
  engage(),
  H.call(function() H.PROBE_OFF = true; reset() end),
  fight("readline-probe-off", KEFKA_FIGHT, 4000),
  H.call(function()
    H.log(string.format("[readline] probe off: %d probe(s), %d party action(s)", #planned("probe"), C.acts))
    H.assertEq(#planned("probe"), 0, "4. control: with PROBE_OFF no probe")
    H.assertEq(C.acts >= 3, true, "4. control: the party acted (the control is not vacuous)")
    H.PROBE_OFF = false
    H.log("[readline] PASS")
  end),
})
