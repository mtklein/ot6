-- @suite savestate=battle_entry
-- battle_namebox.lua -- the shield line under an enemy stays put while an
-- attack's name is shown, and the name is still centred as vanilla draws it
-- (#570)
--
-- Vanilla centres a name in the narrow top box (GfxCmd_01 an attack's name,
-- GfxCmd_11 a monster special's) by scrolling bg3 left by ($68 - width)/2
-- + 2 (chg_center), and the scroll it changes (w7e4af5) is the one hdma #2
-- feeds to the whole upper screen.  OT6's shield line under each enemy is bg3
-- cells, so it slid right by the same amount for as long as the box stood
-- (20 px for "Fire Beam"; owner report on Snes9x and bsnes).  Now only the
-- box's text rows (scanlines 16-31) take the centred scroll
-- (ot6_namebox.asm).
--
-- Played: from battle_entry (TERRA and two soldiers in Magitek armor against
-- the Narshe guards) TERRA's MagiTek list is walked for names of three
-- lengths (PLAN), the soldiers
-- deferring with X.  Read from the PPU: every write hdma or the cpu makes to
-- BG3HOFS/BG3VOFS ($2111/$2112) with its scanline, so each frame's effective
-- bg3 scroll on every scanline is known.  Asserted on every frame a centred
-- name box stands (chg_center ran in an earlier frame and its close,
-- _c19917, has not begun):
--   1. each live HUD line (OT6_SHADOW's anchor holding a HUD glyph in VRAM)
--      has, on all eight of its scanlines, the bg3 h scroll it had on the
--      last frame before the box: its cells are at the same screen x;
--   2. the box's text rows (scanlines 16-31) carry vanilla's centring: that
--      baseline scroll less ($68 - width)/2 + 2, width = $7a at chg_center;
--   3. from the second frame after the box's close, its text rows carry the
--      field's h scroll again;
-- and over the fight: at least three distinct name widths were shown, with a
-- live HUD line under each.
-- And from narshe_mission, on the world map, two boxes of an ally's name (EDGAR's
-- Tools, SABIN's Blitz) while SETZER's Slot reels run: the menu is slid then and
-- hdma #2 reads table $11 (Ot6Hdma2Split11), held to the same rules.
-- DECLARED (tools/state_write_waivers.txt): each monster's HP is held at 30,000,
-- so no beam, no confused guard and no tool ends a fight before the
-- last name.
-- Mutants, in qualification: boxslid (the table pick leaves $11 unsplit) is red
-- at "RULE slid", boxkeep (the close keeps the offset) at "RULE close".
-- Old ROM (v0.53): assertion 1 is red on the first box frame (the line's
-- scroll is the centred one).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"
local MSTATE, ST_CMD, ST_MAGITEK, ST_TGT = 0x7BC2, 0x05, 0x2A, 0x38
local MENU, ACTOR = 0x7BCA, 0x62CA
local TERRA = 0x00
-- MagiTek attack ids (the list's entries; the name shown is attack $83 + id,
-- which GfxCmd_01 leaves at $57d6)
local PLAN = { 4, 5, 0, 6 }      -- Heal Force, Confuser, Fire Beam, then X-fer, which takes a guard off the field
-- the second fight: SETZER, EDGAR and SABIN on the world map (narshe_mission)
local SLOT_STATE = "build/states/narshe_mission.mss.lua"
local SETZER, ST_REELS, ST_LIST = 0x09, 0x08, 0x30
local KIT = { [0x04] = 0x09, [0x05] = 0x0A }       -- EDGAR's Tools, SABIN's Blitz: an ally's name in one list
local NAMES = { [0] = "Fire Beam", "Bolt Beam", "Ice Beam", "Bio Blast", "Heal Force", "Confuser", "X-fer", "TekMissile" }

-- ---------------------------------------------------------------- PPU log --
-- per frame: the BG3HOFS writes (hdma's and the cpu's) with the scanline each
-- landed on (writes in vblank count as before line 0), so the value latched
-- when any scanline draws is known.  Recorded only from a name box command's
-- entry (GfxCmd_01, GfxCmd_11: several frames before its centring) to its
-- close, the reading being costly; the frames before the centring are the
-- box's baseline.
local fc = 0                      -- frame counter, bumped at each recorded frame's first write
local rec = false
local armFc = 0                   -- the first recorded frame (partial: never read)
local curH, frames = {}, {}
local lastKey, hlo, hbyte, regH = 999, 0, false, 0
local function key(sl) return sl >= 225 and sl - 262 or sl end
emu.addMemoryCallback(function(addr, v)
  if not rec then return end
  if not hbyte then hlo = v; hbyte = true; return end
  hbyte = false
  regH = hlo | ((v & 3) << 8)
  local k = key(emu.getState()["ppu.scanline"] or 0)
  if k < lastKey then
    frames[fc] = curH
    frames[fc - 3] = nil
    fc = fc + 1
    curH = {}
  end
  lastKey = k
  curH[#curH + 1] = { k, regH }
end, emu.callbackType.write, 0x2111, 0x2111)
local function arm()
  if rec then return end
  rec, hbyte, lastKey, curH = true, false, 999, {}
  fc = fc + 1
  armFc = fc
end
-- the value in force on scanline y of a finished frame's write list
local function at(list, y)
  local val = nil
  for _, e in ipairs(list) do
    if e[1] <= y then val = e[2] else break end
  end
  return val
end

-- ------------------------------------------------------------- the box --
local box = nil                   -- { f0 = frame of chg_center, width, ofs, atk, fc = close frame }
local boxes = {}
local special = false             -- GfxCmd_11 (a monster special's name) rather than GfxCmd_01
emu.addMemoryCallback(function() special = false; arm() end, emu.callbackType.exec, H.sym("GfxCmd_01"), H.sym("GfxCmd_01"))
emu.addMemoryCallback(function() special = true; arm() end, emu.callbackType.exec, H.sym("GfxCmd_11"), H.sym("GfxCmd_11"))
local function boxName(b)
  if b.special then return "a monster special" end
  return NAMES[b.atk] or string.format("attack $%02X", (b.atk + 0x83) & 0xff)
end
emu.addMemoryCallback(function()
  local w = H.readByte(0x7a)
  box = { f0 = fc, width = w, ofs = ((0x68 - w) >> 1) + 2, special = special,
    atk = special and -1 or H.readByte(0x57d6) - 0x83, checked = 0, hudLines = 0, slid = 0, after = 0 }
  boxes[#boxes + 1] = box
end, emu.callbackType.exec, H.sym("_c19887"), H.sym("_c19887"))
emu.addMemoryCallback(function()
  if box and box.fc == nil then box.fc = fc end
end, emu.callbackType.exec, H.sym("_c19917"), H.sym("_c19917"))

-- (the close's last step, which gives the rows back: Ot6NameBoxClose_ext)
emu.addMemoryCallback(function()
  if box and box.fc and box.done == nil then box.done = fc end
end, emu.callbackType.exec, H.sym("Ot6NameBoxClose_ext"), H.sym("Ot6NameBoxClose_ext"))

-- live HUD lines: anchor word address -> scanline band and column
local function hudLines()
  local vr = emu.memType.snesVideoRam
  local base = H.readWord(0x57b6)            -- OT6_MAPBASE (vram word address)
  local out = {}
  for line = 0, 5 do
    local a = H.readWord(H.shadowLine(line))
    if a ~= 0 and a >= base and a < base + 0x400 then
      local w = emu.read(a * 2, vr)
      local attr = emu.read(a * 2 + 1, vr)
      if (attr & 0x23) == 0x21 and w ~= 0xee then
        local off = a - base
        out[#out + 1] = { line = line, row = off // 32, col = off % 32 }
      end
    end
  end
  return out
end

-- hdma #2's table, as the nmi picks it: $05, or $11 (its copy with the menu slid: w7e7b8a); nil under any other
local function tableId()
  local t = (H.readByte(0x800e) + H.readByte(0x7b8a)) & 0x7f
  return (t == 0x05 or t == 0x11) and t or nil
end
local baseline = nil              -- { h[y] } of the last frame before the box
local lastChecked = -1
local bad, badText = {}, {}
emu.addEventCallback(function()
  if not H.battleActive() then return end
  for e = 8, 18, 2 do
    local hp = H.readWord(0x3BF4 + e)
    if (H.readByte(0x3AA0 + e) & 1) == 1 and hp > 0 and hp < 30000 then H.writeWord(0x3BF4 + e, 30000) end
  end
end, emu.eventType.endFrame)
local function check()
  -- the finished frame fc-1
  local f = fc - 1
  if not rec or f <= armFc then return end
  local fr = frames[f]
  if not fr or #fr == 0 then return end
  if f == lastChecked then return end
  lastChecked = f
  local mine = box and box.f0 >= armFc     -- this recording's box (an older one is done)
  if mine and box.fc and f >= box.fc then
    -- 3. the box is over: from the second frame after its close its two text rows carry the h scroll the rest of the
    -- field's lines have on that frame (scanline 8, above them, and 32, below), for eight frames
    if box.done and f >= box.done + 2 and tableId() then
      box.after = box.after + 1
      for y = 16, 31 do
        if at(fr, y) ~= at(fr, 8) or at(fr, y) ~= at(fr, 32) then
          H.assertEq(tostring(at(fr, y)), tostring(at(fr, 32)), string.format("RULE close: frame %d, %d after %s's box "
            .. "closed: text scanline %d is back on the field's h scroll", f, f - box.done, boxName(box), y))
        end
      end
    end
    if box.done == nil or f < box.done + 10 then return end
    rec = false                   -- stop reading until the next
    baseline = nil
    return
  end
  local up = mine and f > box.f0
  if not up then
    if not mine then
      local h = {}
      for y = 0, 151 do h[y] = at(fr, y) end
      baseline = { h = h, f = f }
    end
    return
  end
  if baseline == nil then error("no frame without the box came before it (baseline)") end
  box.checked = box.checked + 1
  if tableId() == 0x11 then box.slid = box.slid + 1 end
  local lines = hudLines()
  if #lines > 0 then box.hudLines = box.hudLines + 1 end
  for _, l in ipairs(lines) do
    for y = l.row * 8, l.row * 8 + 7 do
      local now, was = at(fr, y), baseline.h[y]
      if now ~= was and #bad < 12 then
        bad[#bad + 1] = string.format("frame %d (box %s, width %d): HUD line %d (row %d col %d) scanline %d h scroll %s, %s before the box (its cells drawn %d px off)",
          f, boxName(box), box.width, l.line, l.row, l.col, y,
          tostring(now), tostring(was), ((was or 0) - (now or 0)) % 1024)
      end
    end
  end
  for y = 16, 31 do
    local now, want = at(fr, y), ((baseline.h[y] or 0) - box.ofs) % 1024
    if now ~= want and #badText < 12 then
      badText[#badText + 1] = string.format("frame %d (box %s): text scanline %d h scroll %s, vanilla's centring gives %d",
        f, boxName(box), y, tostring(now), want)
    end
  end
  if box.checked == 3 then
    H.screenshot(string.format("namebox_%s", (boxName(box):gsub("[^%w]", ""))))
  end
  local under = tableId() == 0x11 and "RULE slid: with the menu slid (hdma #2 table $11) " or ""
  if box.slid == 3 then H.screenshot(string.format("namebox_slid_%s", (boxName(box):gsub("[^%w]", "")))) end
  if #bad > 0 then
    for _, b in ipairs(bad) do H.log("[namebox] " .. b) end
    H.assertEq(#bad, 0, under .. "each live HUD line keeps the h scroll it had before the box, on every scanline, while the box stands (#570)")
  end
  if #badText > 0 then
    for _, b in ipairs(badText) do H.log("[namebox] " .. b) end
    H.assertEq(#badText, 0, under .. "the box's text rows carry vanilla's centring while the box stands")
  end
end

local terra
local k = 1
local done = false
local function tally()
  if not (box and box.fc and not rec and box.counted == nil) then return nil end
  box.counted = true
  H.log(string.format("[namebox] box %s: width %d, offset %d, %d frames checked, %d with a live HUD line, %d with the menu "
    .. "slid (table $11)", boxName(box), box.width, box.ofs, box.checked, box.hudLines, box.slid))
  return box
end
-- the slid boxes: an ally picks a kit row, and SETZER, whose window comes next, opens Slot and lets the reels run while
-- the ally's name is shown.  His reels slide the menu (menu state $32: w7e7b8a = $0c), so hdma #2 reads table $11.
local slidBoxes = 0
local function slotDrive()
  local mf, flip = 0, false
  local function cell(a, cmd)
    for r = 0, 3 do if H.readByte(0x202E + a * 12 + r * 3) == cmd then return r end end
  end
  return H.driveUntil(function() return slidBoxes >= 2 end, 60000, {
    H.call(function()
      check()
      local b = tally()
      if b and b.slid >= 8 and b.hudLines > 0 then slidBoxes = slidBoxes + 1 end
      if not H.battleLoadStarted() then
        -- (the world map: a step each way until an encounter fires)
        if not (H.worldMode() and H.worldHasControl()) then H.setPad(H.frame % 8 < 4 and { a = true } or {}); return end
        if H.worldAligned() then flip = not flip; H.setPad({ [flip and "left" or "right"] = true }) end
        return
      end
      if H.readByte(MENU) == 0 then mf = 0; H.setPad({}); return end
      local act, st = H.readByte(ACTOR) & 3, H.readByte(MSTATE)
      local id = H.readByte(0x3ED8 + act * 2)
      mf = mf + 1
      if (mf - 1) % 8 >= 4 then H.setPad({}); return end
      local queued = false
      for i = 0, 3 do if i ~= act and H.readByte(0x32CC + i * 2) ~= 0xFF then queued = true end end
      local cmd, btn = id == SETZER and queued and 0x0F or KIT[id], "none"
      if st == ST_CMD then
        local want = cmd and cell(act, cmd)
        local cur = H.readByte(0x890F + act) & 3
        btn = want == nil and "x" or cur == want and "a" or cur < want and "down" or "up"
      elseif st == ST_REELS then
        -- (the reels run while a name is to come or stands; then A stops them)
        btn = (queued or rec) and "none" or "a"
      elseif st == ST_LIST or st == ST_TGT then btn = "a" end       -- (any other state is a window opening or closing)
      H.setPad(btn ~= "none" and { [btn] = true } or {})
    end),
    H.waitFrames(1),
  }, "two ally names shown while SETZER's reels run")
end
H.run({ maxFrames = 100000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.enterEncounter(),
  H.call(function()
    for s = 0, 3 do
      if H.readByte(0x3ED8 + s * 2) == TERRA then terra = s end
    end
    assert(terra, "TERRA is in the battle (battle_entry)")
    local tbl = H.sym("TerraMagitekAttackTbl") & 0x3FFFFF
    H.vars.cell = {}
    for c = 0, 7 do H.vars.cell[emu.read(tbl + c, emu.memType.snesPrgRom)] = c end
    for _, id in ipairs(PLAN) do
      assert(H.vars.cell[id], "TERRA's MagiTek list holds " .. NAMES[id])
    end
  end),
  (function()
    local mf = 0
    return H.driveUntil(function() return done end, 30000, {
      H.call(function()
        check()
        local b = tally()
        if b then
          if b.atk == PLAN[k] then k = k + 1 end
          done = k > #PLAN
        end
        if not H.battleActive() then done = true; return end
        if H.readByte(MENU) == 0 then mf = 0; H.setPad({}); return end
        local act, st = H.readByte(ACTOR), H.readByte(MSTATE)
        mf = mf + 1
        if (mf - 1) % 8 >= 4 then H.setPad({}); return end
        local btn = "b"
        if act ~= terra then
          btn = st == ST_CMD and "x" or "b"
        elseif st == ST_CMD then
          btn = "a"
        elseif st == ST_MAGITEK then
          local want = H.vars.cell[PLAN[k]]
          local col, row = H.readByte(0x893F + terra), H.readByte(0x8943 + terra)
          if row < want // 2 then btn = "down"
          elseif row > want // 2 then btn = "up"
          elseif col < want % 2 then btn = "right"
          elseif col > want % 2 then btn = "left"
          else btn = "a" end
        elseif st == ST_TGT then
          btn = "a"
        elseif st == 0x01 then btn = nil
        end
        H.setPad(btn and { [btn] = true } or {})
      end),
      H.waitFrames(1),
    }, "TERRA's MagiTek names shown")
  end)(),
  H.call(function() H.setPad({}) end),
  H.waitFrames(20),
  H.loadState(SLOT_STATE),
  H.waitFrames(20),
  H.call(function() rec, box, baseline = false, nil, nil end),
  slotDrive(),
  H.call(function()
    H.setPad({})
    local widths, n = {}, 0
    for _, b in ipairs(boxes) do
      if b.checked > 0 and b.hudLines > 0 and not widths[b.width] then widths[b.width] = true; n = n + 1 end
    end
    H.log(string.format("[namebox] %d boxes, %d distinct widths shown over a live HUD line", #boxes, n))
    local slid, after = 0, 0
    for _, b in ipairs(boxes) do
      if b.slid > 0 and b.hudLines > 0 then slid = slid + 1 end
      if b.after > 0 then after = after + 1 end
    end
    H.assertEq(k > #PLAN, true, "every planned name was shown (Heal Force, Confuser, Fire Beam, X-fer)")
    H.assertEq(slid >= 2, true, "RULE slid: two name boxes or more stood with the menu slid over a live HUD line")
    H.assertEq(after >= 4, true, string.format("RULE close: the rows were read after four boxes' closes or more (%d)", after))
    H.assertEq(n >= 3, true, "at least three name widths were checked over a live HUD line")
  end),
})
