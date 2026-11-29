-- @suite savestate=whelk_entry slow
-- battle_whelk.lua -- the Whelk is vanilla's fight (docs/design/bosses-wob.md block 1; the owner's rulings of
-- 2026-11-28: "we should leave whelk as vanilla ... we can start with the ! attacks after whelk", and "for fights
-- that already have a gimmick (eg whelk, vargas, ...) no need to change it").  From wt/v051-tg-wob1 (merge c4daa0a7)
-- to v0.52 its head announced its hide ("It draws in!", battle dialogue $8E, a fuse row in Ot6FuseTbl and the
-- lit-fuse "!" mark); that is gone, and the game's first announced move is the Marshal's.
--
-- The Whelk is two bodies: the shell (AIScript::_256, no gauge) and the head (_308, 4 shields, the gauge: those
-- stay).  As in vanilla, the shell draws the head in on its clock ("Gruuu", dlg $05, then kill_monsters MONSTER_2,
-- FADE_DOWN) and shows it again on its next count; the head attacks.
--
-- Boots whelk_entry (gen_whelk_poweron: one tile south of the Whelk's trigger in the mines), steps onto the trigger
-- and pages the guards' lines into the battle, and plays it: the party Defends through the real menu (M.kitBattle)
-- until the shell has drawn the head in and shown it again.  Asserted, played (M.noAnnounceWatch): in all that time
-- no body speaks line $8E, the head's HUD mark cell never reads the lit-fuse mark and OT6_FUSE's lit bit is never
-- set; and the hide is the shell's (its "Gruuu" before the head leaves the field).  Asserted from the ROM
-- (M.vanillaScripts): the head and the shell have no row in Ot6FuseTbl, and their scripts (turns and counter, to the
-- second $FF) are byte for byte the ones the tree built before c4daa0a7, vanilla's (the v0.50 release ROM's and the
-- base ROM's bytes, which agree).
-- Mutant (tools/build/mutant_rom.py; build/attempts/wt/v053-whelk-vanilla/mutants/): whelk_announce (the head's
-- first command, attack BATTLE, BATTLE, SPECIAL, made `dlg $8E` + `wait`: the head says "It draws in!" on its turns)
-- is red at "whelk: no body says the removed announce".
-- Nothing is written: a played fight, read only.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/whelk_entry.mss.lua"

local WHELK, HEAD = 0x100, 0x134
local GRUUU = 0x05
-- the two scripts as built before c4daa0a7: vanilla's (the v0.50 ROM's and the base ROM's bytes agree)
local VANILLA = {
  [HEAD] = "F0EEEEEFFFFC120000F50C01FFFF",
  [WHELK] = "FC150300F9000300F705FEFC0B0A00FC120200F30500F5090202FB0000FEFC0B0A00FC110200F30500F5080102FB0000FFFC1200"
    .. "00F50C01FFFEFC050000F147B8FEFF",
}

local V
local hidAt, backAt, presentSeen = nil, nil, false

-- The cap: the walk in, then the fight from its open to the head's first return, Defending.
H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(function() return H.hasControl() end, 300, "control at the Whelk's entry point", 5),
  H.fuseEngage(function()
    H.assertEq(H.mapId(), 41, "whelk_entry stands in the Narshe mines (map 41)")
    H.assertEq(H.readByte(0x1ea6) & 0x20, 0, "the Whelk is not fought yet (switch $0135 clear)")
    -- gen_arvis's approach: onto (42,5), whose event walks the party back and opens the guards' lines; A pages them
    local aPh = 0
    return H.driveUntil(function() return H.battleLoadStarted() end, 8000, {
      H.call(function()
        aPh = (aPh + 1) % 8
        if H.dialogWaiting() then H.setPad(aPh < 4 and { "a" } or {}); return end
        if not H.hasControl() or not H.tileAligned() then H.setPad({}); return end
        H.setPad(H.fieldY() <= 5 and { down = true } or { up = true })
      end),
    }, "the Whelk's event opens a battle")
  end, HEAD, "the Whelk"),
  H.call(function()
    H.assertEq(H.formationHas({ [WHELK] = true }), true, "the battle is the Whelk's (shell $100 and head $134)")
    V = H.noAnnounceWatch(HEAD, { [0x8E] = true })
    V.start()
    emu.addEventCallback(function()
      if not V.on then return end
      local here = V.W.slot() ~= nil
      if here then presentSeen = true end
      if presentSeen and not here and hidAt == nil then
        hidAt = H.frame
        H.log(string.format("[whelk] f%d the head has left the field", H.frame))
      elseif hidAt ~= nil and here and backAt == nil then
        backAt = H.frame
        H.log(string.format("[whelk] f%d the head is back on the field", H.frame))
      end
    end, emu.eventType.endFrame)
  end),
  H.lazy(function()
    return H.kitBattle({}, { idle = "defend", maxFrames = 30000, giveUp = function() return backAt ~= nil end })
  end),
  H.call(function()
    V.stop()
    V.check("whelk")   -- (first: an announce re-added is red here, whatever else it moved)
    H.assertEq(hidAt ~= nil and backAt ~= nil, true, "the shell drew the head in and showed it again while the party "
      .. "Defended (the battle stayed up)")
    -- the hide is the shell's, vanilla's: its "Gruuu" comes before the head leaves, from the shell's entity
    local shellEnt, gruuu = nil, nil
    for s = 0, 5 do if H.readWord(0x57C0 + s * 2) == WHELK then shellEnt = 8 + 2 * s end end
    for _, d in ipairs(V.dlgs) do if d.id == GRUUU and d.f <= hidAt then gruuu = d end end
    H.assertEq(gruuu ~= nil and gruuu.ent == shellEnt, true, string.format("the shell (entity %s) said \"Gruuu\" "
      .. "(dlg $05) before the head left the field at f%d (said by entity %s)", tostring(shellEnt), hidAt,
      gruuu and tostring(gruuu.ent) or "none"))
    H.assertEq(#V.W.turns >= 1, true, "the head took a turn while watched")
    H.log(string.format("[whelk] PASS played: the head hid at f%d (the shell's \"Gruuu\" at f%d) and was back at "
      .. "f%d; no announce, no mark, no lit fuse", hidAt, gruuu.f, backAt))
  end),
  H.call(function() H.vanillaScripts("whelk", VANILLA) end),
  H.logStep("[whelk] PASS: the Whelk is vanilla's fight (no announce, no mark, no row; its scripts' bytes)"),
})
