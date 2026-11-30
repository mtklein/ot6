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
-- lengths (X-fer, Confuser, Heal Force, then Fire Beam), the soldiers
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
-- and over the fight: at least three distinct name widths were shown, with a
-- live HUD line under each.  Nothing is written.
-- Old ROM (v0.53): assertion 1 is red on the first box frame (the line's
-- scroll is the centred one).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"
local MSTATE, ST_CMD, ST_MAGITEK, ST_TGT = 0x7BC2, 0x05, 0x2A, 0x38
local MENU, ACTOR = 0x7BCA, 0x62CA
local TERRA = 0x00
-- MagiTek attack ids (the list's entries; the name shown is attack $83 + id,
-- which GfxCmd_01 leaves at $57d6)
local PLAN = { 6, 5, 4, 0 }      -- X-fer, Confuser, Heal Force, Fire Beam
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
    atk = special and -1 or H.readByte(0x57d6) - 0x83, checked = 0, hudLines = 0 }
  boxes[#boxes + 1] = box
end, emu.callbackType.exec, H.sym("_c19887"), H.sym("_c19887"))
emu.addMemoryCallback(function()
  if box and box.fc == nil then box.fc = fc end
end, emu.callbackType.exec, H.sym("_c19917"), H.sym("_c19917"))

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

local baseline = nil              -- { h[y] } of the last frame before the box
local lastChecked = -1
local bad, badText = {}, {}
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
    rec = false                   -- this box is over: stop reading until the next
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
  if #bad > 0 then
    for _, b in ipairs(bad) do H.log("[namebox] " .. b) end
    H.assertEq(#bad, 0, "each live HUD line keeps the h scroll it had before the box, on every scanline, while the box stands (#570)")
  end
  if #badText > 0 then
    for _, b in ipairs(badText) do H.log("[namebox] " .. b) end
    H.assertEq(#badText, 0, "the box's text rows carry vanilla's centring while the box stands")
  end
end

local terra
local k = 1
local done = false
H.run({ maxFrames = 40000 }, {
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
        if box and box.fc and box.counted == nil then
          box.counted = true
          H.log(string.format("[namebox] box %s: width %d, offset %d, %d frames checked, %d with a live HUD line",
            boxName(box), box.width, box.ofs, box.checked, box.hudLines))
          if box.atk == PLAN[k] then k = k + 1 end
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
  H.call(function()
    H.setPad({})
    local widths, n = {}, 0
    for _, b in ipairs(boxes) do
      if b.checked > 0 and b.hudLines > 0 and not widths[b.width] then widths[b.width] = true; n = n + 1 end
    end
    H.log(string.format("[namebox] %d boxes, %d distinct widths shown over a live HUD line", #boxes, n))
    H.assertEq(k > #PLAN, true, "every planned name was shown (X-fer, Confuser, Heal Force, Fire Beam)")
    H.assertEq(n >= 3, true, "at least three name widths were checked over a live HUD line")
  end),
})
