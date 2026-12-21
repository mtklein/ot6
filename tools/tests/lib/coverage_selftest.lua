-- coverage_selftest.lua -- OT6_COVERAGE's two promises, driven by
-- tools/tests/lib/coverage_selftest.sh, which runs this twice, with the
-- switch off and on.  From power-on it plays 900 frames to the title and
-- logs a digest of all of WRAM and of the PPU's VRAM and CGRAM; the shell
-- holds the digests of the two runs equal (coverage changes nothing the
-- game sees) and holds the coverage run's bitmap to its format and to what
-- the boot executed.
local H = dofile("tools/tests/lib/ot6.lua")

local function digest(memType, size)
  local h = 2166136261
  for i = 0, size - 1 do
    h = ((h ~ emu.read(i, memType)) * 16777619) & 0xFFFFFFFF
  end
  return h
end

H.run({ maxFrames = 2000, retries = 1, watchdog = false }, {
  H.waitFrames(900),
  H.call(function()
    H.log(string.format("coverage_selftest: frame %d wram %08x vram %08x cgram %08x",
      H.frame,
      digest(emu.memType.snesWorkRam, 0x20000),
      digest(emu.memType.snesVideoRam, 0x10000),
      digest(emu.memType.snesCgRam, 0x200)))
  end),
})
