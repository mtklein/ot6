-- gen_wob_minecart_roaders.lua -- a branch beside the Magitek Research Facility's minecart (wt/v065-branches; the
-- coverage survey's gap 1, build/attempts/coverage-v064/REPORT.md section 3): the ride's slot-2 fights, formation 117
-- (Mag Roader x2, group 41) and 407 (Mag Roader x4, group 144), which the line never draws.  Mag Roader ($0AF) is a
-- species no run had fought.
--
-- The draw (vanilla, read in lab build/lab/f4/p2 with exec callbacks on the train commands).  TrainCmd_e0/e1
-- (world/train_script.asm) are commented as reading the field's random byte $1F6D, but they run with the data bank at
-- $7F, so `lda $1f6d` reads $7F:1F6D: slot 2 when RNGTbl[$7F1F6D] >= $c0.  That byte lies in the battle's character
-- graphics buffer: LoadCharGfx (btlgfx_main.asm) copies battle slot 1's sprite to $7F0000-$7F1FFF at every battle's
-- load, and $7F1F6D is byte 13 of its tile 251 (source offset _c2c745[251] into CharGfxPtrs[sprite]).  So the first
-- fight draws on whatever the buffer held before the ride, and every later fight on the sprite of the party's FIRST
-- member: EDGAR's byte is $00 (RNGTbl $07, slot 1 every time: the line's party order), LOCKE's $C0 ($1E, slot 1),
-- SABIN's $E0 ($EE, slot 2).  A player's lever is the party's order.  This leg boots `minecart_entry`, computes each
-- member's byte from the ROM, puts a member whose byte deals slot 2 first through the Order screen (an A on him, an A
-- on slot 1: the swap), and rides with gen_n128's preparation, fighter and retry sweep through NUMBER 128 to control
-- on map 240.  Fights 2-5 then deal Mag Roader x4, x2, x4, x4.
--
-- Leaves `wob_minecart_roaders` on map 240 after the ride.  Nothing boots it; gen_n128 goes on from the platform save.
local H = dofile("tools/tests/lib/ot6.lua")
local L = H.newSeedSweep("minecart ride")

local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function settled()
  return H.hasControl() and H.tileAligned() and bright() >= 15
     and not H.dialogWaiting() and not H.battleLoadStarted() and not H.worldMode()
end

local MAP_TITLE_PTRS, MAP_TITLE = 0x268400, 0x0EF100
local function mapTitleHere()
  local p = H.readRomWord(MAP_TITLE_PTRS + H.readByte(0x0520) * 2)
  local a, s = MAP_TITLE + p, ""
  for _ = 1, 24 do
    local c = H.readRomByte(a)
    if c == 0 then break end
    if     c >= 0x20 and c <= 0x39 then s = s .. string.char(65 + c - 0x20)
    elseif c >= 0x3A and c <= 0x53 then s = s .. string.char(97 + c - 0x3A)
    elseif c >= 0x54 and c <= 0x5D then s = s .. string.char(48 + c - 0x54)
    elseif c == 0x65 then s = s .. "."
    elseif c == 0x7F then s = s .. " "
    else s = s .. string.format("<%02X>", c) end
    a = a + 1
  end
  return s
end

local CHARS = { "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR", "SABIN",
                "CELES", "STRAGO", "RELM", "SETZER", "MOG", "GAU",
                "GOGO", "UMARO" }
local function partyReport(tag)
  local party, raw = {}, {}
  local cur = H.readByte(0x1A6D)
  for c = 0, 13 do
    local b = H.readByte(0x1850 + c)
    raw[#raw + 1] = string.format("%s=%02X", CHARS[c + 1], b)
    if (b & 0x07) == cur and b ~= 0 then
      local base = 0x1600 + 37 * c
      party[#party + 1] = string.format("%s(order %d, L%d, weapon %02X)",
        CHARS[c + 1], (b >> 3) & 3, H.readByte(base + 0x08),
        H.readByte(base + 0x1F))
    end
  end
  return string.format("[party @ %s] party#%d = %s   | $1850: %s | $1EDE=%02X $1EDF=%02X",
    tag, cur, table.concat(party, ", "), table.concat(raw, " "),
    H.readByte(0x1EDE), H.readByte(0x1EDF))
end

local DELTA = { up = { 0, -1 }, right = { 1, 0 }, down = { 0, 1 }, left = { -1, 0 } }
-- pairs() order is seeded per Lua state; the survey floods in this fixed order (#441)
local DIRS = { "up", "right", "down", "left" }

local function survey(tag, targets)
  local sx, sy = H.fieldX(), H.fieldY()
  local xm, ym = H.readByte(0x0086), H.readByte(0x0087)
  local seen, q, qi = { [(sy & ym) * 256 + (sx & xm)] = true }, { { sx, sy } }, 1
  while qi <= #q and qi <= 3000 do
    local x, y = q[qi][1], q[qi][2]; qi = qi + 1
    for _, d in ipairs(DIRS) do local v = DELTA[d]
      if H.canStep(x, y, d) then
        local nx, ny = (x + v[1]) & xm, (y + v[2]) & ym
        local k = ny * 256 + nx
        if not seen[k] then seen[k] = true; q[#q + 1] = { nx, ny } end
      end
    end
  end
  H.log(string.format("[survey %s] from (%d,%d) on map %d: %d tiles reachable",
    tag, sx, sy, map(), #q))
  for _, t in ipairs(targets or {}) do
    local p = H.bfsPath(t[1], t[2])
    H.log(string.format("[survey %s] -> (%d,%d) %-34s : %s", tag, t[1], t[2],
      t[3] or "", p and (#p .. " steps: " .. table.concat(p, " ")) or "NO PATH"))
  end
end

-- a bare step list cannot be spliced into a step list; H.cond with an
-- always-true predicate is the library's public way to wrap one into a step
local function seq(steps) return H.cond(function() return true end, steps) end

-- What the party is carrying and what it has left to spend, read at the
-- start of every fight on the ride.  There is no field access between the
-- six fights, so the bag and the MP pools are a fixed supply and this is
-- the record of how fast the ride burns them.
local BATTINV = 0x2686                 -- battle inventory, 5 bytes/entry
local function bagCount(id)
  for i = 0, 251 do
    if H.readByte(BATTINV + i * 5) == id then
      return H.readByte(BATTINV + i * 5 + 3)
    end
  end
  return 0
end
local function supplyReport(tag)
  local who = {}
  for e = 0, 3 do
    local maxhp = H.readWord(0x3C1C + e * 2)
    if maxhp > 0 then
      who[#who + 1] = string.format("e%d char%d %d/%d hp %d/%d mp bp%d",
        e, H.readByte(0x3ED8 + e * 2), H.readWord(0x3BF4 + e * 2), maxhp,
        H.readWord(0x3C08 + e * 2), H.readWord(0x3C30 + e * 2),
        H.readByte(0x3E9C + e * 2))
    end
  end
  H.log(string.format("[supply %s] tonic=%d potion=%d fenix=%d | %s",
    tag, bagCount(0xE8), bagCount(0xE9), bagCount(0xF0),
    table.concat(who, " | ")))
end

-- What each attempt's boss fight looked like, so a lost ladder reports a
-- measurement instead of "got false, want true".  One row per attempt: what
-- the party brought into fight 6 and how far down the body got.
local fight6 = {}
local function fight6Row()
  local r = fight6[#fight6]
  if r == nil then return "fight 6 never reached" end
  return string.format("in %d/%d/%d hp, %d tonic %d potion %d fenix; "
    .. "body $010B %d/3276 sh%d at its lowest",
    r.hp[1], r.hp[2], r.hp[3], r.tonic, r.potion, r.fenix, r.low, r.lowSh)
end

local fights, rideStart = {}, nil
local function rideDriver(pred, lostRef, maxFrames, what)
  local ph, hb, battN, wipeN = 0, 0, 0, 0

  -- healer is SABIN on both drivers: his Pummel is bludgeoning against a
  -- pierce-weak body and slash-weak blades, so his turn is the one to
  -- spend on healing.  EDGAR's boosted AutoCrossbow (500-750 damage, up
  -- to three shields per action) is the one never to spend.  The Roader
  -- threshold is 95% (the five Roader fights are the only chance to
  -- heal, with no field access between the six); the boss threshold 85%.
  local SABIN, LOCKE, BOLT = 0x05, 0x01, 0x02
  local Ftrash = H.newFightDriver("n128 trash", { tactical = true,
    boost = true, bank = 1, items = true, healer = SABIN,
    healPercent = 95, cadence = 12 })
  -- Fight 6 steers every single-target confirm onto the body: the
  -- driver reads the formation's scripts (#189, readParts) -- the body's
  -- death ends the fight, each blade restores itself on its own -- and
  -- plans the kill order {0} that this file used to author as a mask.

  -- LOCKE's Bolt is on this driver and not on the trash one: Ramuh's
  -- grant is spent on the fight whose element row it was chosen for.
  -- boost=false because the point is the chip rather than the damage: a
  -- boosted cast is charged the higher tier's MP, and one landed hit
  -- chips one axis whatever tier it was, so the cheap tier buys more
  -- chips out of the same pool against a body carrying seven shields.
  local Fboss = H.newFightDriver("n128 boss", { tactical = true,
    boost = true, bank = 1, items = true, healer = SABIN,
    healPercent = 85, cadence = 12,
    magic = { [LOCKE] = { spell = BOLT, boost = false } } })
  local wipedN = 0
  return H.driveUntil(function() return lostRef.lost or pred() end, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      hb = hb + 1
      -- #163: the loss watch runs before the battle gate, on EVERY frame.
      -- A wipe zeroes every battle-HP word, which battleLoadStarted()
      -- reads as "no battle", so the in-fight check below (inside battN
      -- >= 3) never saw the one state it existed for and a lost ride
      -- idled to its budget (gen_sabin_falls, #159, had the same shape).
      -- The lib's wipe predicate held 120 straight frames (this file's
      -- own debounce) is the loss; so is the run canary's count (it now
      -- counts a 300-frame battle-side wipe as a game over and freezes
      -- the pad -- allowGameOver on the run keeps the sweep alive for
      -- the reload).
      wipedN = H.partyWipedInBattle() and wipedN + 1 or 0
      if not lostRef.lost and (H.gameOverFired or 0) > 0 then
        lostRef.lost = true
        H.log(string.format("[ride] GAME OVER counted by the canary in " ..
          "fight %d at f%d", #fights, H.frame))
      end
      if not lostRef.lost and wipedN >= 120 then
        lostRef.lost = true
        H.log(string.format("[ride] PARTY WIPED in fight %d at f%d " ..
          "(the lib's wipe predicate, outside the battle gate)",
          #fights, H.frame))
      end
      if lostRef.lost then Ftrash.idle(); Fboss.idle(); H.setPad({}); return end
      if hb % 600 == 0 then
        local mhp = {}
        if H.battleLoadStarted() then
          for m = 0, 5 do
            local id = H.readWord(0x57C0 + m * 2)
            if id ~= 0xFFFF and id ~= 0 then
              mhp[#mhp + 1] = string.format("%04X:%d/sh%d", id,
                H.readWord(0x3BFC + m * 2), H.readByte(0x3E40 + m * 2))
            end
          end
        end
        H.log(string.format("ride f%d map=%d (%d,%d) ctl=%s batt=%s "
          .. "fights=%d party %d/%d/%d | %s", H.frame, map(),
          H.fieldX(), H.fieldY(), tostring(H.hasControl()),
          tostring(H.battleLoadStarted()), #fights,
          H.readWord(0x3BF4), H.readWord(0x3BF6), H.readWord(0x3BF8),
          table.concat(mhp, " ")))
      end
      battN = H.battleLoadStarted() and battN + 1 or 0
      if battN == 3 then
        local w = H.formationWords()
        fights[#fights + 1] = w
        H.log(string.format("[ride battle %d] f%d formation = "
          .. "%04X %04X %04X %04X %04X %04X", #fights, H.frame,
          w[1], w[2], w[3], w[4], w[5], w[6]))
        supplyReport("fight " .. #fights .. " start")
        if #fights == 6 then
          H.assertEq(w[1], 0x010b,
            "fight 6 puts NUMBER 128 in monster slot 0, the body the "
            .. "driver's parts plan steers to")
          fight6[#fight6 + 1] = {
            hp = { H.readWord(0x3BF4), H.readWord(0x3BF6), H.readWord(0x3BF8) },
            tonic = bagCount(0xE8), potion = bagCount(0xE9),
            fenix = bagCount(0xF0),
            low = H.readWord(0x3BFC), lowSh = H.readByte(0x3E40),
          }
        end
      end
      if battN >= 3 then
        -- a wipe never sets $0069; catch it here so the sweep can act.
        -- Debounced 120 frames: the HP table can read zero for a moment
        -- while a battle deals the party in.
        local alive = false
        for e = 0, 3 do
          if H.readWord(0x3BF4 + e * 2) > 0 then alive = true end
        end
        wipeN = (not alive) and wipeN + 1 or 0
        if wipeN >= 120 and not lostRef.lost then
          lostRef.lost = true
          H.log(string.format("[ride] PARTY WIPED in fight %d at f%d",
            #fights, H.frame))
        end
        local F = (#fights >= 6) and Fboss or Ftrash
        if #fights >= 6 and fight6[#fight6] then
          local r, hp = fight6[#fight6], H.readWord(0x3BFC)
          if hp < r.low then r.low, r.lowSh = hp, H.readByte(0x3E40) end
        end
        F.frame()
        return
      end
      if #fights > 0 and map() == 272
         and H.fieldX() == 3 and H.fieldY() == 55 and not lostRef.lost then
        lostRef.lost = true
        H.log(string.format("[ride] LOSS: the Game Over Continue landed on "
          .. "the boot save tile after fight %d, f%d", #fights, H.frame))
      end
      if battN > 0 then Ftrash.idle(); Fboss.idle(); H.setPad({}); return end
      Ftrash.idle(); Fboss.idle()
      H.setPad(ph < 4 and { "a" } or {})
    end),
  }, what)
end

local rideBlob, rideWon = nil, false

-- One attempt, flat (driveUntil bodies replay latched state, so every
-- attempt builds fresh closures).  Attempt 1 runs in place; later attempts
-- reload the prepared CID entry point and shift the RNG phase.  The outcome
-- is the ride's own terminator: control on map 240 with $0069 set.
local function rideAttempt(n)
  local loadReq
  local lostRef = { lost = false }
  return H.cond(function() return rideWon end, {}, {
    H.logStep(function()
      return string.format("minecart ride attempt %d at f%d", n, H.frame)
    end),
    n > 1 and seq({
      H.call(function()
        fights = {}                    -- a lost attempt's record is void
        loadReq = H.requestLoadState(rideBlob)
      end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(loadReq, "ride entry point reload")
        -- the restored snapshot restarts the experiment: the canary's
        -- count (and its pad freeze, which the reload thaws) belong to
        -- the lost attempt
        H.gameOverFired = 0
      end),
      H.waitFrames(90),
      H.call(function()
        H.assertEq(map(), 272, "reloaded onto map 272")
        H.assertEq(H.fieldX() == 9 and H.fieldY() == 52, true,
          "reloaded beside CID")
      end),
    }) or seq({}),
    L.spread(n),                        -- spread the battle RNG phase
    -- A into CID -> _cc8022 -> ... -> `cutscene TRAIN`
    (function() local ph = 0
      return H.driveUntil(function() return sw(0x02BC) == 1 end, 20000, {
        H.call(function() ph = (ph + 1) % 8
          if H.dialogWaiting() or not settled() then
            H.setPad(ph < 4 and { "a" } or {})
          else
            H.setPad(ph < 4 and { "a", "up" } or { "up" })
          end
        end) }, "A into CID -> $02BC -> cutscene TRAIN")
    end)(),
    H.call(function()
      rideStart = H.frame
      H.assertEq(sw(0x02BC), 1, "$02BC SET -- the minecart cutscene has begun")
      H.log(string.format("[ride] cutscene TRAIN entered at frame %d", H.frame))
      H.screenshot("minecart_ride")
    end),
    -- ride it out; terminates early on a detected wipe so the sweep can
    -- reload instead of timing out
    rideDriver(function()
      return map() == 240 and sw(0x0069) == 1 and settled()
    end, lostRef, 120000, "the minecart ride -> map 240 with $0069"),
    H.call(function()
      H.setPad({})
      if not lostRef.lost and map() == 240 and sw(0x0069) == 1 then
        rideWon = true
        H.log(string.format("minecart ride SURVIVED on attempt %d, f%d "
          .. "(%d fights fought)", n, H.frame, #fights))
      else
        H.log(string.format("attempt %d LOST (wipe in fight %d), f%d -- %s",
          n, #fights, H.frame, fight6Row()))
      end
    end),
  })
end

-- allowGameOver: the ride sweep deliberately survives a lost ride
-- (#163); rideDriver reads H.gameOverFired as a loss and the next attempt
-- reloads.

-- ---- the draw: the party's first member, from the ROM ------------------------------------------------------------
local RNG = H.sym("RNGTbl") & 0x3FFFFF
local CHARGFX = H.sym("CharGfxPtrs") & 0x3FFFFF
local TILESRC = H.sym("_c2c745") & 0x3FFFFF
local SABIN_ = 5
local function spriteByte(c)
  -- tile 251's source offset, then byte 13 of it in the member's battle sprite ($ffff: a cleared tile, 0)
  local g = H.readByte(0x1600 + 37 * c + 1)
  local t = H.readRomWord(TILESRC + 251 * 2)
  if t == 0xFFFF then return 0, g end
  local p = H.readRomWord(CHARGFX + g * 3) | (H.readRomByte(CHARGFX + g * 3 + 2) << 16)
  return H.readRomByte((p & 0x3FFFFF) + t + 13), g
end
local function orderOf(c) return (H.readByte(0x1850 + c) >> 3) & 3 end
local lead = nil
local function planLead()
  local cur = H.readByte(0x1A6D)
  local rows = {}
  for c = 0, 13 do
    local b = H.readByte(0x1850 + c)
    if b ~= 0 and (b & 7) == cur then
      local v, g = spriteByte(c)
      local r = H.readRomByte(RNG + v)
      rows[#rows + 1] = string.format("%s (order %d, sprite %d): byte $%02X, RNGTbl $%02X, slot %d", CHARS[c + 1],
        orderOf(c), g, v, r, r >= 0xC0 and 2 or 1)
      if r >= 0xC0 and (lead == nil or c == SABIN_) then lead = c end
    end
  end
  H.log("[roaders] the members' draws: " .. table.concat(rows, "; "))
  H.assertEq(lead ~= nil, true, "a member of the cart party whose sprite deals slot 2 (minecart_entry's party)")
  local v0 = H.readByte(0x7F1F6D)
  H.log(string.format("[roaders] the first fight draws on $7F1F6D=$%02X (RNGTbl $%02X, slot %d); %s goes first", v0,
    H.readRomByte(RNG + v0), H.readRomByte(RNG + v0) >= 0xC0 and 2 or 1, CHARS[lead + 1]))
end

-- the Order screen: an A on the lead, an A on slot 1 swaps them (MenuState $10 -> $11; lib setRows's notes)
local function putFirst()
  local ZM, CUR, SEL = 0x26, 0x4b, 0x28
  local ph = 0
  local function onMap() return H.hasControl() and H.tileAligned() end
  local function slotOf(c) for s = 0, 3 do if H.readByte(0x69 + s) == c then return s end end end
  local function serve()
    ph = (ph + 1) % 12
    local st, cur = H.readByte(ZM), H.readByte(CUR)
    local slot = slotOf(lead)
    local held = {}
    if slot == 0 then held = {}
    elseif st == 0x0F then
      held = (cur == slot) and { "a" } or { [cur < slot and "down" or "up"] = true }
    elseif st == 0x10 then
      if H.readByte(SEL) ~= slot then held = { "b" }
      else held = (cur == 0) and { "a" } or { up = true } end
    end
    H.setPad(ph < 4 and held or {})
  end
  return H.cond(function() return orderOf(lead) ~= 0 end, {
    H.driveUntil(function() return H.readByte(ZM) == 0x05 and not onMap() end, 1800, {
      H.call(function() ph = (ph + 1) % 12; H.setPad(ph < 4 and { "x" } or {}) end) }, "order: field menu open"),
    H.release(), H.waitFrames(10),
    H.driveUntil(function() return H.readByte(ZM) == 0x0F and not onMap() end, 1800, {
      H.call(function() ph = (ph + 1) % 12; H.setPad(ph < 4 and { "left" } or {}) end) }, "order: the Order screen"),
    H.release(), H.waitFrames(10),
    H.driveUntil(function() return slotOf(lead) == 0 and H.readByte(ZM) == 0x0F end, 6000, { H.call(serve) },
      "order: the lead swapped into slot 1"),
    H.release(), H.waitFrames(20),
    H.call(function() H.screenshot("wob_minecart_roaders_order") end),
    H.driveUntil(function() return onMap() end, 2400, {
      H.call(function() ph = (ph + 1) % 12; H.setPad(ph < 4 and { "b" } or {}) end) }, "order: back to the field"),
    H.release(), H.waitFrames(30),
  }, {}),
  H.call(function()
    H.assertEq(orderOf(lead), 0, CHARS[lead + 1] .. " leads the party")
    H.log(partyReport("lead set"))
  end)
end

local deal = { forms = {} }
local function dealWatch()
  local was = false
  emu.addEventCallback(function()
    local b = H.battleLoadStarted()
    if b and not was then
      local f = H.readWord(0x11E0) & 0x1FF
      deal.forms[#deal.forms + 1] = f
      local v = (H.readByte(0x7F1F6D) - 1) & 0xFF   -- (the command's inc follows its read)
      H.log(string.format("[roaders] f%d the ride deals formation %d%s, drawn on $%02X (RNGTbl $%02X)", H.frame, f,
        (f == 117 or f == 407) and " (slot 2: Mag Roaders)" or "", v, H.readRomByte(RNG + v)))
      if (f == 117 or f == 407) and not deal["shot" .. f] then
        deal["shot" .. f] = true
        deal.shotAt, deal.shotTag = H.frame + 240, "wob_minecart_roaders_" .. f
      end
    end
    if deal.shotAt and H.frame >= deal.shotAt then
      deal.shotAt = nil
      H.screenshot(deal.shotTag)
    end
    was = b
  end, emu.eventType.endFrame)
end

H.run({ maxFrames = 400000, allowGameOver = true }, {
  H.loadState("build/states/minecart_entry.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 272, "booted on the minecart platform, map 272 (gen_minecart_entry's minecart_entry)")
    H.assertEq(sw(0x02BC), 0, "$02BC clear: the ride has not begun")
    H.log(partyReport("minecart_entry"))
    planLead()
  end),
  putFirst(),
  H.call(dealWatch),
  H.navTo(9, 52, { maxFrames = 9000, playBattles = "tactical" }),
  -- face CID: his object occupies (9,51), so an UP press only turns
  H.hold({ "up" }), H.waitFrames(8), H.release(), H.waitFrames(20),
  H.call(function()
    H.assertEq(map(), 272, "booted on map 272")
    H.assertEq(H.fieldX(), 9, "boot x")
    H.assertEq(H.fieldY(), 52, "boot y")
    H.assertEq(H.readByte(0x087f + H.readWord(0x0803)), 0, "booted facing CID")
    H.assertEq(sw(0x02BC), 0, "$02BC CLEAR at boot")
    H.assertEq(sw(0x0069), 0, "$0069 CLEAR at boot")
    local cur, n, who = H.readByte(0x1A6D), 0, {}
    for c = 0, 13 do
      local b = H.readByte(0x1850 + c)
      if b ~= 0 and (b & 0x07) == cur then n = n + 1; who[c] = true end
    end
    H.assertEq(n, 3, "the minecart is ridden by THREE characters")
    H.assertEq(who[0x01] == true, true, "and they are LOCKE...")
    H.assertEq(who[0x05] == true, true, "...SABIN (the bludgeon slot)...")
    H.assertEq(who[0x04] == true, true, "...and EDGAR (pierce + Tools)")
    H.log(partyReport("minecart_entry"))
  end),

  -- Best-effort, mask-checked kits (the gen_ifrit_magicite pattern);
  -- LOCKE's left hand is a second weapon under the Genji Glove -- the
  -- body's row is pierce, so a dagger offhand chips it twice per
  -- boosted Fight.
  (function()
    local KITS = {
      { 1, "LOCKE",  { { 0, 0x0F }, { 1, 0x00 }, { 1, 0x01 }, { 1, 0x02 },
                       { 2, 0x69 }, { 3, 0x84 } } },
      { 4, "EDGAR",  { { 0, 0x0A }, { 0, 0x0B }, { 0, 0x0F },
                       { 1, 0x5A }, { 2, 0x69 }, { 3, 0x84 } } },
      { 5, "SABIN",  { { 0, 0x53 }, { 1, 0x5A }, { 2, 0x73 }, { 3, 0x86 } } },
    }
    local steps = {}
    for _, kit in ipairs(KITS) do
      local char, name, pairs_ = kit[1], kit[2], kit[3]
      for _, p in ipairs(pairs_) do
        local slot, item = p[1], p[2]
        local tag = string.format("%s minecart kit slot %d", name, slot)
        steps[#steps + 1] = H.cond(
          function() return H.invSlotOf(item) ~= nil end,
          { H.equipLoadout(char, { { slot, item } }, { tag = tag }) },
          { H.logStep(string.format(
              "%s: $%02X not in this run's bag; keeping current gear",
              tag, item)) })
      end
    end
    return H.cond(function() return true end, steps)
  end)(),

  --   EDGAR AutoCrossbow   500-750, and 3 shields off the body in one action
  --   LOCKE ThunderBlade   ~200 and a shield (the blade is LIGHTNING, which
  --                        is the body's own element row, so his ordinary
  --                        Fight already chips)
  --   SABIN Pummel         ~190 and no shield at all: Pummel is bludgeoning,
  --                        the body is pierce-weak and the blades are
  --                        slash-weak, so his kit chips nothing here

  -- So:

  -- Rows computed LIVE from $1850 ((byte>>3)&3): the fled run's
  -- hard-coded rows put KIRIN on whoever happened to sit at row 1, and
  -- this run's party order differs.
  -- RAMUH -> LOCKE goes FIRST: this run arrives with LOCKE already
  -- wearing KIRIN (an earlier prep's choice), and the game refuses to
  -- equip a stone another character wears -- so LOCKE must trade up to
  -- RAMUH before SABIN can take KIRIN (measured: the old order no-opped
  -- the KIRIN equip and SABIN rode the minecart bare).
  H.equipEsper(function() return (H.readByte(0x1851) >> 3) & 3 end, 0x00,
    { tag = "RAMUH -> LOCKE (Bolt)" }),
  H.equipEsper(function() return (H.readByte(0x1855) >> 3) & 3 end, 0x11,
    { tag = "KIRIN -> SABIN (Cure)" }),
  H.equipEsper(function() return (H.readByte(0x1854) >> 3) & 3 end, 0x03,
    { tag = "SIREN -> EDGAR (+4 speed)" }),
  H.call(function()
    local want = { [0x05] = 0x11, [0x01] = 0x00, [0x04] = 0x03 }
    local names = { [0x05] = "SABIN/KIRIN", [0x01] = "LOCKE/RAMUH",
                    [0x04] = "EDGAR/SIREN" }
    for _, c in ipairs(H.sortedKeys(want)) do   -- a fixed log order
      local esper = want[c]
      local worn = H.readByte(0x1600 + 37 * c + 0x1E)
      H.log(string.format("[prep] char %d wears esper %02X", c, worn))
      H.assertEq(worn, esper, names[c] .. " is worn")
    end
  end),
  H.setRows({ [0x01] = true, [0x04] = true, [0x05] = true },
            { tag = "back row for the ride" }),
  H.fieldCare({ tag = "care before the ride", threshold = 0.95 }),
  H.navTo(9, 52, { maxFrames = 9000, playBattles = "tactical" }),
  H.hold({ "up" }), H.waitFrames(8), H.release(), H.waitFrames(20),
  H.call(function()
    H.assertEq(H.fieldX() == 9 and H.fieldY() == 52, true,
      "back beside CID, prepared")
    H.assertEq(H.readByte(0x087f + H.readWord(0x0803)), 0, "facing CID again")
    H.log(partyReport("ride entry point, prepared"))
  end),
  -- capture the prepared entry point as the retry sweep's reload blob
  (function()
    local req
    return seq({
      H.call(function() req = H.requestSaveState() end),
      H.waitFrames(2),
      H.call(function()
        H.checkReq(req, "ride retry blob")
        rideBlob = req.blob
        H.log(string.format("retry blob captured: %d bytes", #rideBlob))
      end),
    })
  end)(),

  -- 2. the ride, on the phase-spread retry sweep
  L.watch(),
  rideAttempt(1),
  rideAttempt(2),
  rideAttempt(3),
  L.report(),
  H.call(function()
    for i, r in ipairs(fight6) do
      H.log(string.format("[fight 6] attempt %d: party %d/%d/%d hp, "
        .. "%d tonic %d potion %d fenix, body $010B down to %d/3276 sh%d",
        i, r.hp[1], r.hp[2], r.hp[3], r.tonic, r.potion, r.fenix,
        r.low, r.lowSh))
    end
    H.assertEq(rideWon, true,
      "the minecart ride survived within 3 attempts (six real "
      .. "fights, the library fighter) -- last attempt reached " .. fight6Row())
  end),
  H.waitFrames(90),
  H.call(function()
    local seen = {}
    for _, f in ipairs(deal.forms) do seen[f] = true end
    H.log(string.format("[roaders] the kept ride dealt %s", table.concat(deal.forms, ",")))
    H.assertEq(seen[117] == true, true, "formation 117 (Mag Roader x2) met and won")
    H.assertEq(seen[407] == true, true, "formation 407 (Mag Roader x4) met and won")
    H.assertEq(map(), 240, "control on map 240 after the ride")
    H.assertEq(sw(0x0069), 1, "$0069 -- NUMBER 128 beaten")
    H.screenshot("wob_minecart_roaders_done")
  end),
  H.saveState("wob_minecart_roaders.mss"),
  H.logStep(function()
    return string.format("wob_minecart_roaders generated at frame %d: %s led, the ride's fights %s", H.frame,
      CHARS[lead + 1], table.concat(deal.forms, ","))
  end),
})
