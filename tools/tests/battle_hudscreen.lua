-- @suite savestate=battle_entry
-- battle_hudscreen: the shield lines as the screen shows them (#573).
--
-- The suites asserted the HUD's RAM and VRAM; nothing looked at the screen,
-- and on Mt. Kolts a Cirpius's attack scrolled the battlefield's text layer
-- for 105 frames, carrying every line 45 px right and 76 px up while every
-- word in RAM was right.  H.hudScreenWatch reads each drawn battle frame's
-- pixels (lib/ot6.lua M.hudScreenCheck) and holds the invariant:
--   * each shield line's lead glyph found on the battlefield lies in a fixed
--     box of a shown monster's sprite, and no line passes x=0 or x=255;
--   * a line is whole or hidden (no cell veiled while others draw);
--   * a damage numeral's digits never lie on its target's line (A5);
--   * a party row with no character shows no boost cell (A4).
-- The fight is the opening's first, the Magitek armour against the guards:
-- its beams scroll bg3 in 8x8 mode (the same as the Cirpius's attack), and
-- they land numerals on the guards.  Real beam turns, the first row's beam
-- of the live Magitek list, until the fight ends.
-- Controls: frames checked, frames with bg3 scrolled under a live line (the
-- scroll veil's case), frames with a numeral on a monster.
-- Mutants (configure.py): numline (the numeral not held above its line;
-- the seam @numline) goes red here at the invariant (hudscreen_numline).
-- hudscroll (the scroll veil's two loads dropped; the seam @flushscroll) is
-- registered red on the Vargas leg (vargas_hudscroll), where the Cirpius's
-- scroll is met; the guards' beams scroll bg3 too, but this fight's red run
-- is numline's.  A hit on five or more targets has its own suite
-- (battle_massnum, mutant masslift).
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/battle_entry.mss.lua"

H.run({ maxFrames = 30000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.call(function() H.hudScreenWatch() end),
  H.enterEncounter(),
  (function()
    local mf = 0
    return H.driveUntil(function()
      local standing = 0
      for sl = 0, 5 do if H.monStanding(sl) then standing = standing + 1 end end
      return H.hudScreen.frames > 0 and standing == 0
    end, 20000, {
      H.call(function()
        if H.readByte(0x7bca) == 0 then mf = 0; H.setPad({}); return end
        mf = mf + 1
        if (mf - 1) % 8 >= 4 then H.setPad({}); return end
        local st = H.readByte(0x7bc2)
        local btn
        if st == 0x05 then btn = "a"          -- open the magitek list
        elseif st == 0x2a then btn = "a"      -- its first beam
        elseif st == 0x38 then btn = "a"      -- the default target
        elseif st == 0x01 then H.setPad({}); return
        else btn = "b" end
        H.setPad({ [btn] = true })
      end),
    }, "the guards' fight, beam by beam, to its end")
  end)(),
  H.call(function()
    local S = H.hudScreen
    H.log(string.format("[hudscreen] battle frames checked %d, with a violation %d, bg3 scrolled under a "
      .. "live line %d, a numeral on a monster %d (its digits drawn by a shown line %d)", S.frames, S.bad,
      S.scrolled, S.numerals or 0, S.numDrawn or 0))
    H.assertEq(S.frames >= 300, true, "control: >= 300 battle frames checked")
    H.assertEq(S.scrolled >= 1, true, "control: the beams scrolled bg3 under a live line")
    H.assertEq((S.numerals or 0) >= 1, true, "control: a numeral stood on a monster")
    -- and drew there: round one's lift left the numeral's sprite index
    -- garbage and no monster's numeral drew at all, while the thread count
    -- above held (#573 r2)
    H.assertEq((S.numDrawn or 0) >= 1, true, "control: a monster's numeral drew beside its shown line")
    H.assertEq(S.bad, 0, "INVARIANT: every frame's shield lines are under their monsters, whole or hidden, "
      .. "clear of numerals")
    -- v0.56 review: the lift runs inside the NMI, so its scratch is its
    -- own; on the hud builder's stage (the numscratch mutant) every lift
    -- writes the main loop's scratch, whether or not a build was under way.
    -- (after the invariant: on numline the lift never runs, so the control
    -- below would fail first, and the invariant is numline's rule)
    H.log(string.format("[hudscreen] NMI writes: %d to the numeral lift's scratch, %d to the hud builder's stage%s",
      S.nmiLift or 0, S.nmiStage or 0, S.nmiStageFirst and (" (first " .. S.nmiStageFirst .. ")") or ""))
    H.assertEq((S.nmiLift or 0) + (S.nmiStage or 0) >= 1, true,
      "control: the numeral lift ran inside the NMI (a write to its scratch there)")
    H.assertEq(S.nmiStage or 0, 0, "RULE nmi-stage: no write inside the NMI to the hud builder's stage (OT6_HUDSTAGE)")
  end),
})
