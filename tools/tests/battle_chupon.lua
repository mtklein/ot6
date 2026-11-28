-- @suite savestate=ultros4_entry slow
-- battle_chupon.lua -- the airship deck is vanilla's fight (docs/design/bosses-wob.md block 19; the owner's ruling of
-- 2026-11-28: "for fights that already have a gimmick (eg whelk, vargas, magi master, chupon, ...) no need to change
-- it").  From wt/v052-tg-wob3 (merge 4aced8a1) to v0.52 Chupon counted the blows on him (battle variable 3) and at
-- three announced Fire Ball ("It inhales!", battle dialogue $94, Ifrit's line, a fuse row in Ot6FuseTbl, the
-- lit-fuse "!" mark), and his rotation's own Fire Ball was taken out; he was spliced immune to Berserk and Mute for
-- it.  All of that is gone: his script and Ultros's are vanilla's, his blocked-status byte is vanilla's ($63: Berserk
-- and Mute reach him), and "It inhales!" is Ifrit's and Shiva's line only.
--
-- Boots ultros4_entry (gen_fc_landing: the deck at the Ultros teaser), walks to the deck's right edge to arm Ultros
-- IV (battle_ultros4's walk), brings Chupon in -- Ultros's HP staged to 12,900 (DECLARED) and one member's Fight
-- takes him under his story line, 12,800, so that his counter calls Chupon down -- and then watches Chupon's fight
-- while the party Defends through the real menu (M.kitBattle) for three of his turns, his rotation's whole cycle
-- and one more (`attack BATTLE / wait / attack BATTLE, BATTLE, FIRE_BALL`).  Asserted, played (M.noAnnounceWatch):
-- no body speaks line $94, Chupon's HUD mark cell never reads the lit-fuse mark and OT6_FUSE's lit bit is never set.
-- Asserted from the ROM (M.vanillaScripts): Chupon and Ultros IV have no row in Ot6FuseTbl and their scripts are
-- byte for byte the ones the tree built before 4aced8a1, vanilla's (the v0.51 release ROM's and the base ROM's
-- bytes agree); and Chupon's MonsterProp +$15 is vanilla's $63.
-- Mutant (tools/build/mutant_rom.py; build/attempts/wt/v053-whelk-vanilla/mutants/): chupon_announce (his first turn,
-- `attack BATTLE / wait`, made `dlg $94` + `wait`: he says "It inhales!" on his turns) is red at "chupon: no body
-- says the removed announce".  The one write is Ultros's HP, staged once (tools/state_write_waivers.txt).
local H = dofile("tools/tests/lib/ot6.lua")
-- the suite's declared writer: Ultros's HP, staged once
local WRITE = { word = function(a, v) H.writeWord(a, v) end }
local STATE = "build/states/ultros4_entry.mss.lua"

local ULTROS4, CHUPON, LINE = 0x168, 0x12F, 12800
-- the two scripts as built before 4aced8a1: vanilla's (the v0.51 ROM's and the base ROM's bytes agree)
local VANILLA = {
  [CHUPON] = "EEFDF0EEEEB3FFFC120000F143CBFB0200FF",
  [ULTROS4] = "FC152400F35100F9012400FEFC142401FC152404FC0D0002F35600F9012404FEFC142401FC152403FC0D0001F35200F9012403FE"
    .. "FC142401FC152402FC0D0000F35400F9012402FEFC142401F0EED0EFFDF0EED0EFF80081FEF0EEEEEFFDF0EED0EFFFFC050000FC152401"
    .. "FC063664F35300F5030001F35700F9012401FEFF",
}
local CHUPON_IMM2 = 0x63   -- vanilla's MonsterProp +$15 for Chupon (Berserk $10 and Mute $08 clear: they reach him)
local TURNS = 3
local function map() return H.mapId() & 0x3ff end
local function sw(id) return (H.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
local function slotOf(sp)
  for s = 0, 5 do
    if H.readByte(0x3AA8 + s * 2) & 1 == 1 and H.readWord(0x57C0 + s * 2) == sp then return s end
  end
  return nil
end

local V

-- The cap: Chupon's arrival is about 3,000 frames, and he is slow (speed 10): three of his turns, Defending, well
-- inside 30,000.
H.run({ maxFrames = 40000 }, {
  H.loadState(STATE),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(map(), 10, "booted on the Blackjack's deck (map 10)")
    H.assertEq(sw(0x01F0), 1, "the Ultros teaser is up ($01F0)")
  end),
  H.fuseEngage(function()
    return H.seqStep({
      H.navTo(22, 6, { maxFrames = 6000, arrive = function() return not H.hasControl() or H.fieldX() == 22 end }),
      H.driveUntil(function() return H.battleLoadStarted() end, 6000,
        { H.call(function() H.setPad(H.frame % 8 < 4 and { "a" } or {}) end) }, "Ultros IV's battle is loading"),
    })
  end, ULTROS4, "Ultros IV"),
  H.waitUntil(function() return H.battleActive() end, 3000, "Ultros IV's battle is up", 2),
  H.call(function()
    -- the watch starts with the battle: Ultros's lines and Chupon's arrival are watched too
    V = H.noAnnounceWatch(CHUPON, { [0x94] = true })
    V.start()
  end),
  -- Chupon's arrival: Ultros's HP staged just above his story line, and one member's Fight takes him under it
  H.call(function()
    local s = slotOf(ULTROS4)
    H.assertEq(s ~= nil, true, "Ultros IV stands")
    WRITE.word(0x3BF4 + 8 + 2 * s, LINE + 100)   -- (DECLARED: Ultros's HP, once, just above his story line)
    H.log(string.format("[chupon] Ultros IV's HP staged to %d (slot %d)", LINE + 100, s))
  end),
  H.lazy(function()
    local s, plan = slotOf(ULTROS4), {}
    for k = 1, 6 do
      for i = 0, 3 do
        local id = H.readByte(0x3ED8 + 2 * i)
        if id ~= 0xFF then plan[#plan + 1] = { who = id, cmd = 0x00, boost = 0, slot = s } end
      end
    end
    return H.kitBattle(plan, { idle = "defend", care = true, maxFrames = 12000,
      giveUp = function() return slotOf(CHUPON) ~= nil or not H.battleLoadStarted() end })
  end),
  H.call(function()
    H.assertEq(slotOf(CHUPON) ~= nil, true, "Chupon came down (Ultros's counter under 12,800 HP)")
    H.log(string.format("[chupon] f%d Chupon stands in slot %d", H.frame, slotOf(CHUPON)))
  end),
  H.kitBattle({}, { idle = "defend", care = true, maxFrames = 24000,
    giveUp = function() return #V.W.turns >= TURNS or not H.battleLoadStarted() end }),
  H.call(function()
    V.stop()
    V.check("chupon")   -- (first: an announce re-added is red here, whatever else it moved)
    H.assertEq(#V.W.turns >= TURNS, true, string.format("Chupon took %d turns while watched (%d)", TURNS,
      #V.W.turns))
    H.log(string.format("[chupon] PASS played: %d of Chupon's turns watched; no announce, no mark, no lit fuse",
      #V.W.turns))
  end),
  H.call(function()
    H.vanillaScripts("chupon", VANILLA)
    local imm = H.readRomByte((H.sym("MonsterProp") + 32 * CHUPON + 0x15) & 0x3FFFFF)
    H.log(string.format("[chupon] MonsterProp +$15 (blocked status 2) reads $%02X", imm))
    H.assertEq(imm, CHUPON_IMM2, "Chupon's blocked status 2 is vanilla's $63: Berserk and Mute reach him again")
  end),
  H.logStep("[chupon] PASS: the deck is vanilla's fight (no announce, no mark, no row; the scripts' bytes; his "
    .. "immunities)"),
})
