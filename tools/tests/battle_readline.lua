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
--                 SABIN and EDGAR; four bodies of 5 shields, all '?' on a first meeting): the rule plans a Scan
--                 at the first turn of its Scanner that it may take (every earlier turn of that member was one
--                 the rule leaves alone, Driver.scanSkips: a care spend, a press, an aimed plan), a party Scan
--                 ($02/$18) executes carrying the plan's boost, and once its action ends (H.afterActionEnd)
--                 every standing gauged body the cast reads shows every key it has (the reveal): at a point or
--                 more every body, at none the target's species (ot6_analyze.asm).  How many turns come first, the boost the bank allows
--                 and how long the queue holds the cast are the draw's (the replay of 7e8c2ab57 dealt CELES a
--                 care spend first, her Scan at 0 BP planned f2942 and cast f4599, where the builder's had 1 BP
--                 and read every body), so the arm plays until the reveal, up to SCAN_BUDGET frames, not a
--                 fixed 3,000, and judges the bodies the cast read.
--   2. scan, off  the same entry with SCAN_OFF: no Scan planned or executed in as many frames as arm 1 played
--                 (3,000 at least), the party acts (three actions or more), and a body still shows a '?' (so
--                 arm 1's reveal was the Scan's).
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
        if C.scanAt == nil then
          -- the cast's targets as ExecCmd takes them ($b8 characters, $b9 monsters) and the pending boost
          C.scanAt, C.scanMons, C.scanBoost, C.scanX = H.frame, H.readByte(0xB9), H.readByte(0x3E9D + x), x
          H.log(string.format("[readline] f%d party Scan by entity %d: monsters $%02X, characters $%02X, %d BP "
            .. "pending", H.frame, x // 2, C.scanMons, H.readByte(0xB8), C.scanBoost))
          C.capture()
        end
      end
    end
  end, emu.callbackType.exec, a, a)
  -- the reveal commits at the cast's end (Ot6ActionEnd runs Ot6RevealCommit, ot6_analyze.asm), after Scan's text:
  -- on the replay of 7e8c2ab57 some 400-500 frames after ExecCmd, past the 300 this arm once waited
  H.afterActionEnd(function(x)
    if C.scanAt ~= nil and C.scanEnd == nil and x == C.scanX then C.scanEnd = H.frame end
  end)
end
local function reset() C.scans, C.acts, C.scanAt, C.scanEnd, C.log0 = 0, 0, nil, nil, #H.r565Log end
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
-- at the cast's ExecCmd: what each standing gauged body's line does not show yet (the reveal is judged against it)
function C.capture()
  C.pre = {}
  for s = 0, 5 do if gauged(s) then local c, e = unshown(s); C.pre[s] = c | e end end
end

-- the line's own fighters: gen_wor_edgar's at the Tentacles (tactical, Air Blade, bank 3), battle_kefka's at KEFKA
local TENT_FIGHT = { tactical = true, boost = true, bank = 3, items = true, blitz = 0x62 }
local KEFKA_FIGHT = { tactical = true, boost = true, bank = 2, items = true, cure = false, runic = true, healer = 0,
  healPercent = 70, tool = H.AUTOCROSSBOW }

local SCAN_BUDGET = 16000   -- the latest cast of the 0-60 sweep came at f10851 (shift 36)
-- OT6_SEED_SHIFT moves each arm's draw: each arm loads its own snapshot, which carries its RNG, so the shift the
-- harness spends at the boot point is gone by then, and a sweep over shifts would replay one draw.  Arms 1 and 2
-- (a snapshot inside the battle) pause 8 frames a shift at the first command window, touching nothing: the
-- clock runs at that window, the monsters act meanwhile, and the turns interleave otherwise (a pause before
-- the window changes nothing: the battle opens the same way, measured on wt/v063-fixmain).  Arms 3 and 4 pause
-- that many frames before the walk into KEFKA (on top of their 30), which moves the frame his battle opens on.
local SHIFT = type(OT6_SEED_SHIFT) == "number" and OT6_SEED_SHIFT or 0
local function openPause()
  return H.seqStep({
    H.waitUntil(function() return H.readByte(0x7BCA) ~= 0 end, 3000, "the first command window", 1),
    H.lazy(function() H.setPad({}); return H.waitFrames(1 + 8 * SHIFT) end),
  })
end
local C1 = { calls = {}, frames = 3000, t0 = 0 }   -- arm 1: every scanPlan call ({ actor, skips, frame, ... }), its length
-- frames: a count, or a function of the frames played that says when to stop (then up to SCAN_BUDGET);
-- onDriver(D) sees the fight's driver before its first frame
local function fight(tag, opts, frames, onDriver)
  local F, n = nil, 0
  local limit = type(frames) == "number" and frames or SCAN_BUDGET
  return H.seqStep({
    H.call(function() F = H.newFightDriver(tag, opts); n = 0; if onDriver then onDriver(F.driver) end end),
    H.driveUntil(function()
      n = n + 1
      if type(frames) == "number" then return n >= frames end
      return frames(n) or n >= limit
    end, limit + 10, {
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

H.run({ maxFrames = 60000 }, {   -- arms 1 and 2 may play up to SCAN_BUDGET each
  H.call(function() watch() end),
  -- 1. scan, on
  H.loadState(TENT),
  H.waitUntil(function() return H.battleActive() end, 3000, "the Tentacles' battle is up", 2),
  openPause(),
  H.call(function()
    H.SCAN_OFF, H.PROBE_OFF = false, false
    reset()
    local q = 0
    for s = 0, 5 do if gauged(s) and (select(1, unshown(s)) ~= 0) then q = q + 1 end end
    H.assertEq(q >= 1, true, "1. a Tentacle's line shows a '?' at the open (a first meeting: tentacles_entry)")
  end),
  fight("readline-scan", TENT_FIGHT, function(n)
    C1.frames = n
    return C.scanEnd ~= nil and H.frame - C.scanEnd >= 2
  end, function(D)
    C1.t0 = H.frame
    local orig = D.scanPlan
    D.scanPlan = function(self, actor, plan)
      local out = orig(self, actor, plan)
      C1.calls[#C1.calls + 1] = { actor = actor, skips = D.scanSkips(plan) and true or false, frame = H.frame,
        kind = plan and plan.kind, reason = plan and plan.reason }
      return out
    end
  end),
  H.call(function()
    local sc = planned("scan")
    H.log(string.format("[readline] scan on: %d Scan plan(s), %d party Scan(s) executed, %d party action(s), "
      .. "%d frames", #sc, C.scans, C.acts, C1.frames))
    H.assertEq(#sc >= 1, true, string.format("1. the rule plans a Scan at the Tentacles (within %d frames)",
      SCAN_BUDGET))
    -- the Scanner's turns before its Scan: each one the rule leaves alone
    local first = sc[1]
    for _, c in ipairs(C1.calls) do
      if c.actor == first.actor and c.frame < first.frame then
        H.log(string.format("[readline] actor=%d's turn at f%d before its Scan: %s (%s)", c.actor, c.frame,
          tostring(c.kind), tostring(c.reason)))
        H.assertEq(c.skips, true, string.format("1. actor %d's turn at f%d (a %s, reason %s) is one the rule "
          .. "leaves alone: the Scan comes at its Scanner's first turn it may take", c.actor, c.frame,
          tostring(c.kind), tostring(c.reason)))
      end
    end
    H.assertEq(C.scans >= 1, true, string.format("1. a party Scan ($02/$18) executes (within %d frames)",
      SCAN_BUDGET))
    H.assertEq(C.scanEnd ~= nil, true, string.format("1. the Scan's action ends (cast f%d, ended f%s)", C.scanAt,
      tostring(C.scanEnd)))
  end),
  H.call(function()
    -- what the Scan reads (ot6_analyze.asm): at a point or more pending every enemy on the field, else its target
    -- and every slot of the target's species.  The plan's boost is the driver's (a point when the field holds two
    -- species or more and the bank has one), so the cast must carry its plan's (the last made before it: a plan
    -- whose window closed under it is made again)
    local cast
    for _, p in ipairs(planned("scan")) do if p.frame <= C.scanAt then cast = p end end
    H.assertEq(C.scanBoost >= 1, (cast.boost or 0) >= 1, string.format("1. the Scan carries its plan's boost "
      .. "(%d planned at f%d, %d pending at the cast)", cast.boost or 0, cast.frame, C.scanBoost))
    local species = {}
    for s = 0, 5 do
      if (C.scanMons >> s) & 1 == 1 then species[H.readWord(0x57C0 + s * 2)] = true end
    end
    H.assertEq(C.scanBoost >= 1 or next(species) ~= nil, true, "1. the Scan at no boost has a monster target")
    local read, hidden = 0, 0
    for s = 0, 5 do
      if gauged(s) and (C.scanBoost >= 1 or species[H.readWord(0x57C0 + s * 2)]) then
        local c, e = unshown(s)
        read = read + 1
        if (C.pre[s] or 0) ~= 0 then hidden = hidden + 1 end
        H.assertEq(c | e, 0, string.format("1. slot %d ($%03X)'s line shows every key after the Scan at %d BP "
          .. "(class $%02X, element $%02X unshown)", s, H.readWord(0x57C0 + s * 2), C.scanBoost, c, e))
      end
    end
    H.assertEq(read >= 1, true, "1. the Scan read a standing gauged body")
    -- the reveal is the Scan's: between its ExecCmd and its end no other action commits
    H.assertEq(hidden >= 1, true, "1. a body the Scan read showed a '?' as it was cast (the reveal is the Scan's)")
  end),
  -- 2. scan, off (the control)
  H.loadState(TENT),
  H.waitUntil(function() return H.battleActive() end, 3000, "the Tentacles' battle is up again", 2),
  openPause(),
  H.call(function() H.SCAN_OFF = true; reset() end),
  -- as long as arm 1 played to its Scan's plan, and 600 frames more: the same play up to there (the same snapshot
  -- and pause), then the Scanner's turn the rule would have given the Scan
  H.lazy(function()
    local p = planned("scan")[1]
    return fight("readline-scan-off", TENT_FIGHT, math.max(3000, (p and p.frame - C1.t0 or 0) + 600))
  end),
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
  H.lazy(function() return H.waitFrames(30 + SHIFT) end),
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
  H.lazy(function() return H.waitFrames(30 + SHIFT) end),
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
