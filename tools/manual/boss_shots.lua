-- tools/manual/boss_shots.lua: the manual's cover frame, a boss whose shield
-- line shows weaknesses being found.  Not a test; tools/manual/shots.py runs
-- it with OT6_NO_PUBLISH=1.
--
-- Boots the graph's ultros2_entry (the Opera House rafters), rides the scene
-- into the Ultros battle, and has EDGAR fire his AutoCrossbow at it through the
-- real menu (H.kitBattle; Ultros 2's row is Sword and Ranged, and the crossbow
-- is Ranged), the others Defending.  Each time the number of Ultros's weaknesses on show grows,
-- it takes "boss_rev<N>" (N = weaknesses revealed), and "boss_rev<N>_late"
-- 30 frames on, once the hit's message and numbers have settled.  Ultros's HP is held (a declared write, for
-- the picture) until the cover's frame is taken: the menu driver's Fights killed it before any reveal on
-- #571's draw and again on v0.53's numbers ("[boss] done: 0 weaknesses shown at most",
-- build/attempts/wt/v055-order-icons/figures/boss_shots.log).
local H = dofile("tools/tests/lib/ot6.lua")
local DOOR = "build/states/ultros2_entry.mss.lua"
local ULTROS2 = 0x012d

local function RVE(s) return 0x3E89 + (8 + s * 2) end   -- revealed elements
local function RVC(s) return 0x3E9D + (8 + s * 2) end   -- revealed weapon types
local function SH(s) return 0x3E38 + (8 + s * 2) end    -- current shields
local function bits(v) local n = 0; while v > 0 do n = n + (v & 1); v = v >> 1 end; return n end

local slot, best, late, aPh = nil, 0, nil, 0
local holdHp, covered = nil, false

local function watch()
  if slot == nil then
    for s = 0, 5 do
      if H.readWord(0x57C0 + s * 2) == ULTROS2 and (H.readByte(0x3aa8 + s * 2) & 1) ~= 0 then slot = s end
    end
    if slot == nil then return end
  end
  -- the hold (declared staging for a picture, not play; #571 review): the party's unkeyed Fights kill Ultros
  -- before it reveals a weakness ("[boss] done: 0 weaknesses shown at most"), so its HP is held at its value as
  -- the fight opened until the cover's frame (one revealed, 30 frames on) is taken
  holdHp = holdHp or H.readWord(0x3BFC + slot * 2)
  if not covered and H.readWord(0x3BFC + slot * 2) < holdHp then H.writeWord(0x3BFC + slot * 2, holdHp) end
  local n = bits(H.readByte(RVE(slot))) + bits(H.readByte(RVC(slot)))
  if n > best then
    best = n
    H.log(string.format("[boss] f%d: %d weaknesses shown, %d shields", H.frame, n, H.readByte(SH(slot))))
    H.screenshot("boss_rev" .. n)
    late = { at = H.frame + 30, tag = "boss_rev" .. n .. "_late" }   -- (v0.63: at 40 EDGAR shows red, as he did at 50-70)
  end
  if late and H.frame >= late.at then
    H.screenshot(late.tag)
    if late.tag == "boss_rev1_late" then covered = true end
    late = nil
  end
end

H.run({ maxFrames = 60000 }, {
  H.loadState(DOOR),
  H.waitFrames(30),
  H.driveUntil(function() return H.battleLoadStarted() end, 20000, {
    H.call(function()
      aPh = (aPh + 1) % 8
      H.setPad(aPh < 4 and { "a" } or {})
    end),
  }, "the rafter scene reaches the Ultros battle"),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 3000, "Ultros up", 10),
  H.call(function() emu.addEventCallback(function() if H.battleLoadStarted() then watch() end end, emu.eventType.endFrame) end),
  H.lazy(function()
    local plan = {}
    for k = 1, 4 do plan[#plan + 1] = { who = 0x04, cmd = 0x09, row = 0xAA, boost = 0 } end
    return H.kitBattle(plan, { idle = "defend", untilPlanDone = true, maxFrames = 30000,
      giveUp = function() return covered end })
  end),
  H.waitFrames(60),
  H.call(function() H.log(string.format("[boss] done: %d weaknesses shown at most", best)) end),
})
