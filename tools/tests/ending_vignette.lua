-- @manual splice: tools/tests/gen_wor_kefka.lua
-- ending_vignette.lua -- the ending's portrait vignettes for members never recruited (the coverage survey's ending
-- gap 1, build/attempts/coverage-v064/REPORT.md section 7).  An instrument.
--
-- Not a script of its own: spliced into gen_wor_kefka (the line's last leg: Kefka, then the ending) right after its
-- lib line, and run from a staged battery: tools/tests/ending_vignette_stage.py copies the graph's wor-kt-plates-v1
-- capture with GAU's and UMARO's recruited switches ($02FB, $02FD in $1EDE/$1EDF) cleared -- a declared state write,
-- never route evidence; the two stand in no final party there.  The ending then plays, for each member it reads as
-- never recruited, `portrait N` and a vignette map (event_main.asm: `if_switch $02FB=0, _ca1ed5` -> map 213,
-- `if_switch $02FD=0, _ca1abd` -> map 211; maps 210-213 and 182) instead of the member's scene, through
-- InitPortrait (field/obj.asm, OT6's Ot6LeoPortrait seam and the 17-row PortraitGfxPtrs) with switch $01C6 set.
-- The host's own checks (the staff roll's font, every cast card centred: d29ae1c58's font and width changes) run
-- as on the line.  This instrument reads, per vignette:
--   * the portrait row InitPortrait reads from PortraitGfxPtrs: the member's own (PORTRAIT::GAU 11, ::UMARO 13);
--   * the palette it wrote ($7E75E0, 16 colours) against PortraitPal's row, read in the pointer read's callback
--     (the copy precedes it);
--   * VRAM $7000-$77FF one frame on, the 25 tiles against PortraitGfx's row through PortraitTiles/PortraitVRAMTbl;
--   * the vignette map that follows, and screenshots at 60, 240 and 420 frames.
-- It asserts at The End (the host's saveState of wor_kefka.mss) that every member the battery reads as never recruited
-- got exactly one vignette, with the right portrait, palette and tiles, and no recruited member got one.
-- It writes nothing.  Run (a systemd unit: the leg is ~177,000 frames):
--   python3 -c 'import sys; sys.path.insert(0,"tools"); import check_instruments as c; \
--     print(c.splice(open("tools/tests/gen_wor_kefka.lua").read(), open("tools/tests/ending_vignette.lua").read()))' \
--     > build/lab/ending_vignette.lua
--   python3 tools/tests/ending_vignette_stage.py      # -> build/lab/ck/vignette/wor-kt-plates-v1
--   OT6_SRAM_CHECKPOINT=build/lab/ck/vignette/wor-kt-plates-v1 OT6_ARTIFACT_DIR=build/lab/ending_vignette \
--     tools/tests/run.sh build/lab/ending_vignette.lua <log>
-- On the unstaged capture (check_instruments.py's smoke) every member is recruited, and the judge asserts that no
-- vignette played.
do
  local NAMES = { [0] = "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR", "SABIN", "CELES", "STRAGO", "RELM", "SETZER",
    "MOG", "GAU", "GOGO", "UMARO" }
  local VMAP = { [210] = true, [211] = true, [212] = true, [213] = true, [182] = true }
  -- the staged members' vignettes (event_main.asm _ca1ed5: `portrait GAU`, load_map 213; _ca1abd: `portrait
  -- UMARO`, load_map 211)
  local WANT_MAP = { [11] = 213, [13] = 211 }
  local V = { seen = {}, order = {}, missing = nil, shotAt = {}, maps = {} }
  ENDING_VIGNETTE = V
  local function recruited(c) return (H.readByte(0x1EDE + (c >> 3)) >> (c & 7)) & 1 == 1 end
  local function shoot(tag, after)
    for _, d in ipairs(after) do V.shotAt[#V.shotAt + 1] = { f = H.frame + d, tag = string.format("%s_f%d", tag, d) } end
  end
  local armed = false
  local function arm()
    if armed then return end
    armed = true
    V.missing = {}
    local miss = {}
    for c = 0, 13 do
      if not recruited(c) then V.missing[c] = true; miss[#miss + 1] = NAMES[c] end
    end
    local ptrs = H.sym("PortraitGfxPtrs@field_code")
    local gfx = H.sym("PortraitGfx") & 0x3FFFFF
    local pal = H.sym("PortraitPal") & 0x3FFFFF
    local tiles = H.sym("PortraitTiles") & 0x3FFFFF
    local vtbl = H.sym("PortraitVRAMTbl@field_code") & 0x3FFFFF
    local pending = nil
    emu.addMemoryCallback(function(a)
      local row = (a - ptrs) >> 1
      if (a - ptrs) & 1 ~= 0 then return end
      -- the map being loaded: the event's load_map has set $1F64 before the load runs InitPortrait
      local m = H.mapId() & 0x1FF
      local r = { row = row, f = H.frame, palBad = 0, vramBad = nil, map = VMAP[m] and m or nil, at = m }
      for i = 0, 31 do
        if H.readByte(0x7E75E0 + i) ~= H.readRomByte(pal + row * 32 + i) then r.palBad = r.palBad + 1 end
      end
      V.order[#V.order + 1] = r
      V.seen[row] = (V.seen[row] or 0) + 1
      pending = r
      H.log(string.format("[vignette] f%d InitPortrait reads PortraitGfxPtrs row %d (%s), $0795 = %d, loading map %d; "
        .. "palette %s", H.frame, row, NAMES[row] or "?", H.readByte(0x0795), m, r.palBad == 0 and "is PortraitPal's row"
          or string.format("differs from PortraitPal's row in %d byte(s)", r.palBad)))
      shoot(string.format("ending_vignette_%s", (NAMES[row] or tostring(row)):lower()), { 60, 240, 420 })
    end, emu.callbackType.read, ptrs, ptrs + 2 * 17 - 1)
    emu.addEventCallback(function()
      if pending and H.frame > pending.f then
        local bad = 0
        local ptr = H.readRomWord((ptrs & 0x3FFFFF) + pending.row * 2)
        for i = 0, 24 do
          local src = gfx - (gfx & 0xFFFF) + ptr + H.readRomByte(tiles + i) * 32
          local dst = (0x7000 + H.readRomByte(vtbl + i) * 16) * 2
          for b = 0, 31 do
            if emu.read(dst + b, emu.memType.snesVideoRam) ~= H.readRomByte(src + b) then bad = bad + 1 end
          end
        end
        pending.vramBad = bad
        H.log(string.format("[vignette] f%d portrait row %d's 25 tiles in VRAM $7000: %s", H.frame, pending.row,
          bad == 0 and "PortraitGfx's row, byte for byte" or string.format("%d byte(s) differ", bad)))
        pending = nil
      end
      for i = #V.shotAt, 1, -1 do
        if H.frame >= V.shotAt[i].f then H.screenshot(V.shotAt[i].tag); table.remove(V.shotAt, i) end
      end
    end, emu.eventType.endFrame)
    H.log(string.format("[vignette] armed: never recruited (from $1EDE/$1EDF): %s",
      #miss > 0 and table.concat(miss, ", ") or "none"))
  end
  local function judge()
    local miss, rows = {}, {}
    for c = 0, 13 do if V.missing[c] then miss[#miss + 1] = c end end
    for _, r in ipairs(V.order) do
      rows[#rows + 1] = string.format("%s (palette %s, tiles %s, map %s)", NAMES[r.row] or tostring(r.row),
        r.palBad == 0 and "ok" or tostring(r.palBad), tostring(r.vramBad), tostring(r.map))
    end
    H.log(string.format("[vignette] at The End: %d vignette(s): %s", #V.order, #rows > 0 and table.concat(rows, "; ")
      or "none"))
    for _, c in ipairs(miss) do
      H.assertEq(V.seen[c] or 0, 1, string.format("one portrait vignette for %s, never recruited", NAMES[c]))
    end
    for row, n in pairs(V.seen) do
      H.assertEq(V.missing[row] == true, true, string.format("portrait row %d (%s) read %d time(s): a member never "
        .. "recruited", row, NAMES[row] or "?", n))
    end
    for _, r in ipairs(V.order) do
      local who = NAMES[r.row] or tostring(r.row)
      H.assertEq(r.palBad, 0, who .. "'s vignette palette is PortraitPal's row")
      H.assertEq(r.vramBad, 0, who .. "'s vignette tiles are PortraitGfx's row")
      if WANT_MAP[r.row] then
        H.assertEq(r.at, WANT_MAP[r.row], who .. "'s portrait loads with his vignette's map")
      else
        H.assertEq(r.map ~= nil, true, who .. "'s portrait loads with a vignette map (210-213 or 182)")
      end
    end
    H.log("[vignette] PASS")
  end
  local boot = H.bootCheckpoint
  H.bootCheckpoint = function(key, opts)
    return H.seqStep({ boot(key, opts), H.call(arm) })
  end
  local saveState = H.saveState
  H.saveState = function(name, ...)
    if name == "wor_kefka.mss" then return H.seqStep({ H.call(judge), saveState(name, ...) }) end
    return saveState(name, ...)
  end
end
