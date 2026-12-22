-- @suite savestate=worldmap_narshe
-- codex_saveas.lua -- an unsaved New Game's transient codex follows its first
-- real in-game save into the chosen slot, 3, 1 or 2, and that slot's
-- Continue loads its own pages (coverage-v064 risk 1: the copies into slots
-- 1 and 2 and their Continues ran in no run).
--
-- The chain that generates worldmap_narshe never saves, so the lifecycle
-- cell already reads 0 and the transient page already carries the chain's
-- earned reveals; the slots are empty and are asserted so by reading them.
-- On top of that inherited payload the test earns one byte during the run:
-- it patrols the grass area south of Narshe, Terra casts a real Fire, and
-- the chip path's own persistent store writes the transient page, observed
-- as a before/after page diff rather than assumed.  Then, from one snapshot
-- taken there, three experiments: the ordinary Save UI (H.saveGame, pad
-- input only) saves the New Game into slot 3, slot 1, slot 2.  Each
-- asserts that the full transient payload, both the inherited bytes and
-- the earned one, arrived in that slot's page, signed, with the transient
-- page intact; the slot's esper page is the live page, signed; and the
-- other two slots' pages are as they were.  Then the console's Reset and
-- the title's Continue of that slot (H.continueSlot): Ot6CodexLoaded is
-- handed the slot, Ot6CodexEnsure the slot's page, and the live esper page
-- is the slot's.  This exercises CopyGameDataToSRAM's real Ot6CodexSaveAs
-- hook rather than calling an OT6 helper directly.
-- Negative control: the mutant codex1 (Ot6CodexSaveAs writes slot 1's
-- tables into slot 2's page) goes red at slot 1's payload (configure.py).
-- Writes: the party made whole at the boot (#569) and the console's Reset
-- after each save (tools/state_write_waivers.txt).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/worldmap_narshe.mss.lua"

local ZMENUSTATE = 0x26
local MAIN_MENU = 0x05
local SAVE_SELECT = 0x14
local ACTIVE = 0x021f
local SLOT3, TEMP = 0x316800, 0x316C00  -- codex pages (root $316000 + $400*n)
local PAGE_USED = 0x310                 -- magic + elem@$10 + class@$190

local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_MAGIC, ST_TGT = 0x05, 0x0E, 0x38
local CMDTBL = 0x202E
local SPELL_PTR = { [0] = 0x0000, [1] = 0x013C, [2] = 0x0278, [3] = 0x03B4 }
local FIRE = 0x00

local function sram(a) return emu.read(a, emu.memType.snesMemory) end
local saveArg
local function worldReady()
  return (H.readWord(0x1f64) & 0x03ff) < 3
     and H.readByte(0x0019) == 0
     and (H.lent(0xE7) & 0x01) == 0
end
local function snapPage(base)
  local t = {}
  for off = 0, PAGE_USED - 1 do t[off] = sram(base + off) end
  return t
end
local function offName(off)
  if off >= 0x190 then return string.format("class species $%03X", off - 0x190) end
  if off >= 0x10 then return string.format("elem species $%03X", off - 0x10) end
  return string.format("header+%X", off)
end

local tempBefore, earned = nil, {}

local function spellIndexOf(slot, id)
  for i = 0, 15 do
    local a = 0x2092 + SPELL_PTR[slot] + i * 4
    if H.readByte(a) == id and (H.readByte(a + 1) & 0x80) == 0 then return i end
  end
  return nil
end

-- one grass-area fight: patrol until an encounter, then TERRA casts Fire
-- and everyone else Fights, all through the live menus, with 4-frame-held
-- presses because 1-frame presses are lost at the poll, until the
-- battle ends.  Trash here dies to the same drive, so no flee is needed.
local function grassFight(n)
  local plan, idx, goal = nil, 1, { 82, 56 }
  local mf, lastActor, act = 0, nil, nil
  return H.cond(function() return #earned == 0 end, {
    H.driveUntil(function() return H.battleLoadStarted() end, 20000, {
      H.call(function()
        if not H.worldMode() then H.setPad({}); return end
        if not H.worldHasControl() then plan = nil; H.setPad({}); return end
        if not H.worldAligned() then return end
        if not plan or idx > #plan then
          if H.worldX() == goal[1] and H.worldY() == goal[2] then
            goal = (goal[2] == 56) and { 82, 50 } or { 82, 56 }
          end
          plan = H.worldBfs(goal[1], goal[2]); idx = 1
          if not plan or #plan == 0 then plan = nil; H.setPad({}); return end
        end
        local dir = plan[idx]; idx = idx + 1
        if not dir then H.setPad({}); return end
        H.setPad({ [dir] = true })
      end),
    }, "grass-area encounter " .. n),
    H.release(),
    H.waitUntil(function() return H.monstersPresent() > 0 end, 900,
      "monsters seeded", 5),
    H.waitFrames(90),
    H.driveUntil(function() return not H.battleLoadStarted() end, 30000, {
      H.call(function()
        if H.readByte(MENU) == 0 then
          lastActor = nil
          H.setPad(H.frame % 8 < 4 and { "a" } or {})
          return
        end
        local a = H.readByte(ACTOR)
        if lastActor ~= a then
          lastActor, mf = a, 0
          act = (H.readByte(0x3ED8 + a * 2) == 0x00) and "fire" or "fight"
        end
        mf = mf + 1
        local hold = (mf % 10) < 5
        local st, btn = H.readByte(MSTATE), nil
        if st == ST_CMD then
          btn = "a"
          if act == "fire" then
            local cell = nil
            for i = 0, 3 do
              if H.readByte(CMDTBL + a * 12 + i * 3) == 0x02 then cell = i end
            end
            if cell == nil then act = "fight"
            else
              local cur = H.readByte(0x890F + a)
              if cur ~= cell then btn = (cur < cell) and "down" or "up" end
            end
          end
        elseif st == ST_MAGIC then
          if act ~= "fire" then btn = "b"
          else
            local i = spellIndexOf(a, FIRE)
            if i == nil then act = "fight"; btn = "b"
            else
              local wantRow, wantCol = i // 2, i % 2
              local absRow = H.readByte(0x8913 + a) + H.readByte(0x891B + a)
              local col = H.readByte(0x8917 + a)
              btn = "a"
              if absRow ~= wantRow then btn = (absRow < wantRow) and "down" or "up"
              elseif col ~= wantCol then btn = (col < wantCol) and "right" or "left" end
            end
          end
        elseif st == ST_TGT then
          btn = "a"
        end
        H.setPad((hold and btn) and { [btn] = true } or {})
      end),
    }, "fight " .. n .. " played to its end"),
    H.call(function()
      H.setPad({})
      -- the earn detector: the game's own codex write, seen as a page diff
      for off = 0, PAGE_USED - 1 do
        local now = sram(TEMP + off)
        if now ~= tempBefore[off] then
          earned[#earned + 1] = { off = off, was = tempBefore[off], now = now }
          H.log(string.format("[saveas] EARNED %s: %02X -> %02X",
            offName(off), tempBefore[off], now))
        end
      end
      -- and it must never land in a save slot pre-save
      for _, base in ipairs({ 0x316000, 0x316400, SLOT3 }) do
        for off = 0, PAGE_USED - 1 do
          H.assertEq(sram(base + off), 0, string.format(
            "no pre-save battle write reaches save-slot page $%06X+%03X",
            base, off))
        end
      end
    end),
  }, {})
end

-- --------------------------------------------- the first save, per slot --
local CODEX, ESPER, LIVE, STRIDE = 0x316000, 0x317000, 0x317C00, 0x400
local snapReq, blob
local loadedSlots, ensures = {}, {}
local hooked = false
local function sramW(a) return sram(a) | (sram(a + 1) << 8) end
local function settled(what)
  local calm = 0
  return H.waitUntil(function()
    local ok = H.worldMode() and H.worldHasControl() and H.worldAligned()
      and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
    calm = ok and calm + 1 or 0
    return calm >= 30
  end, 3600, what, 1)
end
local function hookLoads()
  if hooked then return end
  hooked = true
  local l = H.sym("Ot6CodexLoaded")
  emu.addMemoryCallback(function()
    loadedSlots[#loadedSlots + 1] = emu.getState()["cpu.a"] & 0xFF
  end, emu.callbackType.exec, l, l)
  local e = H.sym("Ot6CodexEnsure")
  emu.addMemoryCallback(function()
    local x = emu.getState()["cpu.x"] & 0xFFFF
    ensures[x] = (ensures[x] or 0) + 1
  end, emu.callbackType.exec, e, e)
end
-- The New Game's first save into slot s (Ot6CodexSaveAs: the New Game's
-- page into the slot's), then the console's Reset and the title's Continue
-- of slot s (Ot6CodexLoaded's slot arm, Ot6EsperCopySlotToLive's slot loop).
-- The slot 3 save is played from the run's own state; slots 1 and 2 restore
-- the snapshot taken just before it, so each is a New Game's first save.
local function firstSave(s, first)
  local tag = "first save into slot " .. s
  local page, epage = CODEX + (s - 1) * STRIDE, ESPER + (s - 1) * STRIDE
  local others
  return H.seqStep({
    first and H.call(function() end) or H.seqStep({
      H.call(function() H.setPad({}); snapReq = H.requestLoadState(blob) end),
      H.waitFrames(2),
      H.call(function() H.checkReq(snapReq, tag .. ": the pre-save snapshot"); H.rearmInputInjection() end),
      settled(tag .. ": the snapshot's world, settled"),
    }),
    H.call(function()
      hookLoads()
      saveArg = nil
      H.assertEq(sram(0x307ff0) ~= 1 and sram(0x307ff0) ~= 2 and sram(0x307ff0) ~= 3, true,
        tag .. ": the battery holds no save yet (a New Game's first save)")
      for _, b in ipairs({ CODEX, CODEX + STRIDE, CODEX + 2 * STRIDE }) do
        H.assertEq(sramW(b) ~= 0x394F, true, string.format(tag .. ": page $%06X unsigned before the save", b))
      end
      for off = 0, PAGE_USED - 1 do
        H.assertEq(sram(TEMP + off), tempBefore[off], tag .. ": the New Game's page is the run's ("
          .. offName(off) .. ")")
      end
      others = {}
      for o = 1, 3 do
        if o ~= s then
          others[o] = {}
          for i = 0, STRIDE - 1 do others[o][i] = { sram(CODEX + (o - 1) * STRIDE + i),
            sram(ESPER + (o - 1) * STRIDE + i) } end
        end
      end
    end),
    H.saveGame({ slot = s, tag = tag, baseline = false }),
    H.call(function()
      H.assertEq(saveArg, s, tag .. ": CopyGameDataToSRAM ran for the slot")
      H.assertEq(sram(0x307ff0), s, tag .. ": SRAM last-saved-slot marker")
      H.assertEq(sramW(page), 0x394F, tag .. ": the slot's codex page is signed 'O9'")
      -- the transfer: every byte the transient page holds, both the chain's
      -- inherited reveals and the byte this run earned, must appear in the
      -- slot's page, and the source page must survive intact
      local moved = 0
      for off = 0x10, PAGE_USED - 1 do
        local want = tempBefore[off]
        H.assertEq(sram(page + off), want, tag .. ": the first save carried " .. offName(off) .. " into the slot")
        H.assertEq(sram(TEMP + off), want, tag .. ": Save As kept the transient source page (" .. offName(off) .. ")")
        if want ~= 0 then moved = moved + 1 end
      end
      for _, e in ipairs(earned) do
        H.assertEq(sram(page + e.off), e.now, tag .. ": the byte EARNED this run rode the save: " .. offName(e.off))
      end
      H.assertEq(sramW(epage), 0x3145, tag .. ": the slot's esper page is signed 'E1'")
      for i = 0x10, 0x2B3 do
        H.assertEq(sram(epage + i), sram(LIVE + i), string.format(tag .. ": esper page +$%03X is the live page's", i))
      end
      for o, was in pairs(others) do
        for i = 0, STRIDE - 1 do
          H.assertEq(sram(CODEX + (o - 1) * STRIDE + i), was[i][1],
            string.format("%s: slot %d's codex page +$%03X is as it was", tag, o, i))
          H.assertEq(sram(ESPER + (o - 1) * STRIDE + i), was[i][2],
            string.format("%s: slot %d's esper page +$%03X is as it was", tag, o, i))
        end
      end
      H.log(string.format("[saveas] %s: full payload transferred: %d byte(s), %d earned this run", tag, moved, #earned))
      loadedSlots, ensures = {}, {}
      H.expectTitle("codex_saveas: the console's Reset before Continuing slot " .. s)
      emu.reset()
    end),
    H.continueSlot(s, { tag = "Continue slot " .. s }),
    H.call(function()
      local t = "Continue slot " .. s
      H.assertEq(#loadedSlots, 1, t .. ": Ot6CodexLoaded ran once")
      H.assertEq(loadedSlots[1], s, t .. ": Ot6CodexLoaded was handed the slot")
      for x, _ in pairs(ensures) do
        H.assertEq(x, (s - 1) * STRIDE, t .. ": Ot6CodexEnsure is handed the slot's page")
      end
      H.assertEq(ensures[(s - 1) * STRIDE] ~= nil, true, t .. ": the load ensured the slot's page")
      H.assertEq(sramW(page), 0x394F, t .. ": the slot's page is still signed")
      for off = 0x10, PAGE_USED - 1 do
        H.assertEq(sram(page + off), tempBefore[off], t .. ": the slot's page is the save's (" .. offName(off) .. ")")
      end
      H.assertEq(sramW(LIVE), 0x3145, t .. ": the live esper page is signed")
      for i = 0x10, 0x2B3 do
        H.assertEq(sram(LIVE + i), sram(epage + i), string.format(t .. ": live esper +$%03X is the slot's", i))
      end
      H.log("[saveas] " .. t .. ": the slot's own codex and esper pages loaded")
    end),
  })
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 90000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(worldReady, 500, "world-map control", 5),
  H.call(function()
    local entry = H.sym("CopyGameDataToSRAM")
    emu.addMemoryCallback(function()
      local st = emu.getState()
      saveArg = st["cpu.a"] & 0xff
    end, emu.callbackType.exec, entry, entry)
    H.assertEq(H.readByte(ACTIVE), 0,
      "lifecycle 0: this chain has never saved, the transient page is active")
    H.assertEq(sram(TEMP), 0x4f, "transient codex magic 'O' (Ot6CodexEnsure)")
    H.assertEq(sram(TEMP + 1), 0x39, "transient codex magic '9'")
    H.assertEq(sram(0x307ff0) ~= 3, true,
      "no save has ever claimed slot 3 (SRAM last-saved-slot marker)")
    H.assertEq(sram(SLOT3) ~= 0x4f or sram(SLOT3 + 1) ~= 0x39, true,
      "slot 3's codex page is really unformatted -- read, not zeroed")
    local known = 0
    for off = 0x10, PAGE_USED - 1 do
      if sram(TEMP + off) ~= 0 then known = known + 1 end
    end
    H.log(string.format("[saveas] transient page carries %d earned byte(s) "
      .. "from the generation chain", known))
    H.assertEq(known > 0, true,
      "positive control: the chain's own fights populated the transient page")
    tempBefore = snapPage(TEMP)
  end),

  -- earn one more byte on camera (up to four encounters)
  grassFight(1), grassFight(2), grassFight(3), grassFight(4),
  H.call(function()
    H.assertEq(#earned > 0, true,
      "a real battle taught the transient codex at least one new byte")
    tempBefore = snapPage(TEMP)   -- the payload the save must carry over
  end),
  -- the post-battle world fade eats early presses, so wait for settled
  -- world control before the save
  settled("world settled after the fight"),
  -- the one moment every slot's first save starts from: a snapshot, each
  -- slot an experiment restored from it (the battery rides the snapshot)
  H.call(function() snapReq = H.requestSaveState() end),
  H.waitFrames(2),
  H.call(function() H.checkReq(snapReq, "the pre-save snapshot"); blob = snapReq.blob end),
  firstSave(3, true), firstSave(1), firstSave(2),
  H.call(function()
    H.log("[saveas] PASS: a New Game's first save carries its codex into slot 3, 1 or 2, "
      .. "and each slot's Continue loads its own page")
  end),
})
