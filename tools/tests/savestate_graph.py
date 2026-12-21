# savestate_graph.py -- THE generated-savestate graph, as data (issue #25).
#
# One entry per generated state, in play order.  savestate_ninja.py (in
# tools/tests/lib) reads this list and emits build/build.ninja; nothing else
# consumes it.  The graph used to live as ~104 make rules plus three macros
# (generate / generate_checkpoint / stackseed) plus a grep-generated include; every axis
# of it now rides ONE field here:
#
#   S("arvis_wake", gen="gen_arvis", prev="whelk_entry")
#       the plain form: boot the predecessor's savestate, run the generator,
#       publish <state>.mss + <state>.mss.lua through tools/tests/run.sh.
#
#   S("figaro_entry", gen="gen_figaro", prev="worldmap_narshe",
#     checkpoint="world-narshe-v1")
#       a CUT: both fields.  gen_worldmap ends by saving where the party
#       stands and asserts the world-narshe-v1 contract as its exit
#       (lib/ot6_contract.lua); its run captures that battery into
#       build/checkpoints/world-narshe-v1/ (sealed against the tracked
#       manifest's authored fields), and gen_figaro Continues the capture
#       and asserts the contract as its entry.  prev= names the state whose
#       play ends where the checkpoint begins.  The graph is played once,
#       from power-on, each leg from the save the run before it made (#363);
#       the tracked checkpoint in tools/tests/checkpoints/<key>/ is the
#       committed copy of the capture, compared by the release gate and
#       re-cut by checkpoint_drift.py --recut (docs/TOOLING.md).
#
#   S("vector_entry", gen="gen_vector_entry", prev="blackjack",
#     checkpoint="post-opera-v1", cutter="gen_post_opera_checkpoint")
#       a cut whose save prev's own run does not make: the cutter, a
#       capture-only script booted from prev's savestate, walks to the save
#       and makes it, and its capture edge seals it.  The Vector-area
#       boundaries (the A-F sequence lettered in the comments below) are
#       cut this way.
#
#   S("wor_terra", ..., saves="wor-terra-v1")
#       this state's own run ends by saving a tracked checkpoint that no
#       cut boots yet (the frontier), so its run captures it too.
#
# Every tracked checkpoint is captured by a run on the graph and compared by
# the drift gate; the others are NOT_GATED, at the bottom, each with its
# reason (savestate_ninja.py --coverage, a qualification check).
#
#   S("figaro_intro", gen="gen_edgar", prev="figaro_entry",
#     also=["figaro_matron", "figaro_cleared"])
#       one generator run that publishes several states: one edge, one
#       play-through, all the artifacts the script emits along the way.
#
# What participates in a state's staleness (all by CONTENT, via the
# generator's copy-if-changed edges -- a checkout's mtime bump regenerates nothing):
#   * the ROM (build/ot6.sfc) and the emulator pin (tools/mesen/EMULATOR),
#   * the generator .lua,
#   * for a cut, the capture it Continues (the sealed manifest and payload),
#   * the predecessor's generated state, transitively,
#   * tools/tests/replay.txt, the scheduled-replay lever.
# The lib halves (lib/ot6.lua, lib/ot6_field.lua, lib/ot6_contract.lua) are
# NOT inputs: a lib edit re-runs the suites and is recorded as provenance
# drift in the stamps, but regenerates no state (savestate_ninja.py's
# emit_state_edges; docs/TESTING.md "Provenance and compatibility").
#
# S() takes keyword-only fields ON PURPOSE: a typo'd field name is a
# TypeError here, not a silently-plain entry downstream.


# end=True marks the line's end: a savestate taken after "The End", which
# no row may boot (savestate_ninja.validate refuses one that does), and only
# a generator carrying the `-- OT6_ASSERTS_END:` directive, beside its assert
# of The End, may be marked so (gen_wor_kefka).
# The party and supply audits skip it: the ending rewrites the party, and
# their rule is about what the next step inherits.
def S(state, *, gen=None, prev=None, checkpoint=None, timeout=None,
      also=None, saves=None, cutter=None, end=None):
    return {"state": state, "gen": gen, "prev": prev, "checkpoint": checkpoint,
            "timeout": timeout, "also": also, "saves": saves, "cutter": cutter,
            "end": end}


STATES = [
    # ---- the suite's own fixtures (formerly STATE1/2/3 in the Makefile) ----
    # `make test` needs these three; they ride the same graph and the same
    # staleness mechanism as everything downstream of them.
    # first_battle is gen_battle_state's second artifact (the in-battle
    # state battle_levelup/battle_smoke boot): one run, both states.
    S("battle_entry", gen="gen_battle_state", also=["first_battle"]),
    S("battle2_entry", gen="gen_battle2", prev="battle_entry"),
    # whelk_entry: the dialog-opening boss fight battle_dlgmenu tests.
    # gen_whelk_poweron generates it from COLD POWER-ON -- plays the New Game
    # intro through the Narshe gauntlet to the mines -- so it consumes no
    # predecessor savestate.  It is the head of the play from power-on, so
    # nothing orders it behind another run (#363: the old after=battle2_entry
    # held the whole line back by ~2 minutes).
    S("whelk_entry", gen="gen_whelk_poweron"),

    # ---- the story chain past the whelk -----------------------------------
    # Each link consumes the previous link's savestate, so the order below is
    # the order the game is played:
    #
    #   whelk_entry  -> gen_arvis          -> arvis_wake
    #                   -> gen_narshe_escape  -> narshe_streets
    #                   -> gen_mines_chase    -> moogle_entry
    #                   -> gen_moogle         -> moogle_cleared
    #                   -> ...                                (this file)
    S("arvis_wake", gen="gen_arvis", prev="whelk_entry"),
    S("narshe_streets", gen="gen_narshe_escape", prev="arvis_wake"),
    S("moogle_entry", gen="gen_mines_chase", prev="narshe_streets"),
    # moogle_defense: gen_moogle's second artifact, mid-set-piece with MOG
    # leading P2; battle_dancemp consumes it (the chain's only real
    # MOG-with-Dance window).
    S("moogle_cleared", gen="gen_moogle", prev="moogle_entry",
      also=["moogle_defense"]),
    # moogle_cleared -> the Narshe Beginner's House (wt/v065-branches,
    # coverage-v064 gap 10): the door advisor ($0257), the practice dare
    # ($025D), the monster box (107 (54,28), bit 138: one Lobo, formation 0)
    # won, and the three item chests (Tincture 107, Sleeping Bag 106, Tonic
    # 105), back out to the streets.  During the escape (narshe_streets) the
    # school is out of reach.  A branch nothing boots.
    S("wob_narshe_school", gen="gen_wob_narshe_school", prev="moogle_cleared"),
    # moogle_defense -> a branch beside the Moogle defense (wt/v065-branches,
    # coverage-v064 gap 13): played hands-off, a wave wins its collision
    # battle and the loss path OT6 edited (_ccaaba's fade_in, f51105eb2) runs;
    # brightness and control read per frame until the field is back.  Then a
    # guard reaches TERRA ("LOCKE: Couldn't hold out", _cccb82), the GameOver
    # plays, and with no save in the battery it leaves the title.  Nothing
    # boots it.
    S("wob_moogle_lost", gen="gen_wob_moogle_lost", prev="moogle_defense",
      timeout=1800),
    S("worldmap_narshe", gen="gen_worldmap", prev="moogle_cleared"),
    # A cut: gen_worldmap saves on the first world tile (world-narshe-v1).
    S("figaro_entry", gen="gen_figaro", prev="worldmap_narshe",
      checkpoint="world-narshe-v1"),
    S("figaro_intro", gen="gen_edgar", prev="figaro_entry",
      also=["figaro_matron", "figaro_cleared"]),
    # gen_kolts: the South Figaro cave, the town, and the mountain up to the
    # summit save point.  A cut: gen_edgar dismounts the chocobo and saves
    # where it lands (world-figaro-v1), and gen_kolts Continues that save.
    # timeout=1800: gen_kolts gained the South Figaro stop (the paced grind
    # on the world map outside the gate, the other three shops and the inn)
    # on 2026-08-12 and now runs past 80000 emulated frames, which is over
    # run.sh's 600 s default on a loaded machine.
    S("south_figaro", gen="gen_kolts", prev="figaro_cleared",
      checkpoint="world-figaro-v1", timeout=1800, also=["kolts_entry"]),
    # gen_kolts_pool: one crossing past kolts_entry onto map 100 shelf F.
    # That map (95) is transit only and carries no encounter group --
    # 437 paced tiles there drew nothing -- so balance runs that want the
    # Mt. Kolts trash pool need this one, not kolts_entry.
    S("kolts_pool", gen="gen_kolts_pool", prev="kolts_entry"),
    # gen_kolts_cave: one more crossing, onto map 96.  Shelf F (map 100) is
    # encounter group 63 -- Brawler/Tusker -- and that is ONE of the
    # mountain's four groups.  Maps 96/97 carry group 61, which is CIRPIUS x3
    # at 93.75% of draws: the mountain's most common fight, and the one the
    # trash-weakness pass is built around.  kolts_pool cannot draw it, so it
    # needs its own.
    # timeout=1800: since the #84 chest circuit (shelves D/E/C, cave pockets
    # S/Q, and back) the run walks well past run.sh's 600 s default on a
    # loaded machine, same as gen_kolts above.
    S("kolts_cave", gen="gen_kolts_cave", prev="kolts_pool", timeout=1800),
    # gen_vargas: a cut at the Mt. Kolts summit save point, which gen_kolts
    # ends by saving at (kolts-summit-v1): the walk to VARGAS's ledge
    # (vargas_entry), the fight itself, finished by Pummel, and the reunion
    S("vargas_entry", gen="gen_vargas", prev="kolts_entry",
      checkpoint="kolts-summit-v1", also=["vargas_won"]),

    # ---- tier 3: the road to the scenario split ----
    # gen_returner: off the mountain's north side and across the world map
    S("returner_hideout", gen="gen_returner", prev="vargas_won"),
    # gen_banon: the hideout's conversation graph, ending just before the raft
    S("banon_joined", gen="gen_banon", prev="returner_hideout"),
    # returner_hideout -> "Yes" at BANON's first ask (wt/v065-branches,
    # coverage-v064 gap 19): the hideout walked as gen_banon walks it, then
    # the Yes branch -- "You will? Really!!", the Gauntlet, the departure to
    # map 112 -- and the Gauntlet worn through the Relic menu (vanilla's
    # re-equip, OT6's Optimum), the off hand taken on and off through Equip.
    # A branch nothing boots.
    S("wob_banon_yes", gen="gen_wob_banon_yes", prev="returner_hideout"),
    # banon_joined -> the Lete River's battle 7 dealt in its 1/4 slot,
    # formation 39 (Pterodon + Exocite x2), never met on the line
    # (wt/v065-branches, coverage-v064 gap 1): out of the hideout to its
    # world tile for random encounters until the group draw reads slot 2,
    # back to the raft, and the whole ride through ULTROS to the hub.
    # Generated from gen_scenario by
    # build/attempts/wt/v065-branches/wob_lete_pterodon/mk_lete.py.  A branch
    # nothing boots.
    S("wob_lete_pterodon", gen="gen_wob_lete_pterodon", prev="banon_joined",
      timeout=1800),
    # gen_lete: the short walk to the raft -- kept its own link so that a
    # failed experiment on the river replays 530 frames, not the whole hideout
    S("lete_river", gen="gen_lete", prev="banon_joined"),
    # gen_scenario: the river (steered past its vanilla loop), ULTROS, and
    # the three-way split -- the entry point of the v0.3 arc.  ultros1_entry
    # is the dialog before Ultros's battle, waiting on a press
    # (battle_ultros1).
    S("scenario_hub", gen="gen_scenario", prev="lete_river",
      also=["ultros1_entry"]),
    # one step PAST the hub: proves the split is dispatchable and hands the
    # v0.3 Locke chain its entry point.  The Sabin and Terra/Banon branches
    # start from scenario_hub the same way.
    # A cut at the hub's save point: gen_scenario saves there (hub-v1).
    S("locke_scenario", gen="gen_scenario_locke", prev="scenario_hub",
      checkpoint="hub-v1"),

    # ---- the pinned scenario order (owner, 2026-08-26): LOCKE -> SABIN
    # -> TERRA, one run, nothing replayed.  One player, one
    # cartridge: scenario choice is order, not branching.  TERRA goes
    # last because gen_terra_done's ending is the reunion-aware one.
    #
    # ---- LOCKE's scenario, hub -> South Figaro -> TunnelArmr ----
    # gen_sfigaro: the occupied town.  The gate soldier (battle 11), then the
    # cafe's cider runner -- STOLEN from, not killed, because the merchant's
    # clothes come off the steal's reaction script and nothing else -- then
    # the old man's password and the rich man's secret passage.
    S("sfigaro_town", gen="gen_sfigaro", prev="locke_scenario", timeout=1800,
      also=["sfigaro_passage"]),
    # gen_celes: the passage, the rich man's mansion (a warp maze, entered by
    # a deep door), the basement, the Celes chains cutscene + naming menu,
    # freeing her, and the sleeping soldier's clock key
    S("celes_freed", gen="gen_celes", prev="sfigaro_passage"),
    # gen_tunnelarmr: the clock's secret passage (the ONLY basement exit),
    # the escape through maps 87/86 to town, the world, the Figaro cave
    # walked in from the south, and TunnelArmr (battle 67, $0104) -- which
    # ends the Locke scenario ($001E=1, back at the hub).  Three states.
    S("sfigaro_escape", gen="gen_tunnelarmr", prev="celes_freed",
      also=["tunnelarmr_entry", "locke_done"]),

    # ---- SABIN's scenario: the longest of the three v0.3 branches ----
    # gen_sabin_world: the hub dispatch, the overworld landing at (161,36),
    # SHADOW's house (map 115) and the walk to the Imperial Camp.  Two states
    # from one script so an experiment on the house replays 700 frames, not
    # the hub as well.
    # A cut at the hub's save point: gen_tunnelarmr saves there as LOCKE's
    # scenario ends (locke-done-v1).
    S("sabin_world", gen="gen_sabin_world", prev="locke_done",
      checkpoint="locke-done-v1", also=["sabin_camp"]),
    # gen_sabin_camp: one step south of the camp gate hands the game to CYAN
    # on map 120 for ~9,000 frames (the Doma defence, name menu and all)
    # before SABIN gets it back.  cyan_defence is generated mid-run so an
    # experiment on the commander fight replays 800 frames instead of 6,000.
    S("cyan_defence", gen="gen_sabin_camp", prev="sabin_camp",
      also=["camp_intro"]),
    # camp_intro -> the Imperial Camp's monster box (Telstar, formation 61)
    # and its two chests: a branch (#285, docs/design/wob-towns-boxes.md
    # section 4).  Nothing boots it.
    S("wob_camp_telstar", gen="gen_wob_camp_telstar", prev="camp_intro"),
    # cyan_defence -> the camp's sealed-chest gag (Kick it, battle 42) dealt
    # in its 3/4 slot, formation 62 (Doberman x3), which the line's kick (the
    # draw after the commander's) never takes (wt/v065-branches,
    # coverage-v064 gap 1): SABIN fights a patrolling soldier (_cb0d9b) until
    # the kick's group draw is under $C0.  A branch nothing boots.
    S("wob_camp_dobermans", gen="gen_wob_camp_dobermans", prev="cyan_defence"),
    # camp_intro -> the Doma courtyard's battle 13 dealt in its 1/4 slot,
    # formation 60 (Grunt x4), never met on the line (wt/v065-branches,
    # coverage-v064 gap 1): the plains north of the camp until a wave's group
    # draw is slot 2, then the line's own kefka/doma/escape play (copied by
    # build/attempts/wt/v065-branches/wob_doma_grunts/mk_grunts.py) through
    # the waves and the Magitek escape.  A branch nothing boots.
    S("wob_doma_grunts", gen="gen_wob_doma_grunts", prev="camp_intro",
      timeout=1800),
    # gen_sabin_kefka: the LEO scene, the poisoning, both KEFKA
    # script-battles, the pursuit, and the handoff back to CYAN on the Doma
    # grounds.
    S("kefka_done", gen="gen_sabin_kefka", prev="camp_intro"),
    # gen_sabin_doma: CYAN's run home through the Doma Castle room maze, the
    # family scene, and the handoff back to SABIN at the castle gate.
    S("camp_cleared", gen="gen_sabin_doma", prev="kefka_done"),
    # gen_sabin_escape: the Doma courtyard defence -- three talk-to-CYAN
    # fights, CYAN joins, everyone mounts Magitek.  Stops at (14,30), the
    # escape's starting line (the escape walk itself is the next step).
    S("doma_defended", gen="gen_sabin_escape", prev="camp_cleared"),
    # gen_sabin_magitek: the Imperial Camp escape -- ride the fight/interlude
    # gauntlet out to the World of Balance.  Battles 15/16/17 are each WON BY
    # TAP-A (writing the battle-clearing flag instead softlocks on GameOver),
    # and each flagless re-firing trigger is left by holding the corridor's
    # walkable direction through the ~25% control flap (see the generator
    # header).
    S("camp_escaped", gen="gen_sabin_magitek", prev="doma_defended"),
    # gen_sabin_forest: the Phantom Forest -- world (178,82) into map 132,
    # the 132->133->134->135->140 chain (map 133's one-way recovery spring is
    # a MANDATORY conveyor past its back-exit), then boarding the Phantom
    # Train at 140 (72,11) -> map 145.  Generates forest_done on the train.
    # A cut: gen_sabin_magitek saves on the world where the escape leaves
    # the party (camp-escaped-v1).
    S("forest_done", gen="gen_sabin_forest", prev="camp_escaped",
      checkpoint="camp-escaped-v1"),
    # camp-escaped-v1 -> the Phantom Forest's two pools hunted until each
    # formation is won (docs/design/wob-side-trips.md, #286): a branch beside
    # forest_done.  Nothing boots it.
    S("wob_forest_hunt", gen="gen_wob_forest_hunt", prev="camp_escaped",
      checkpoint="camp-escaped-v1"),
    # gen_sabin_train: the Phantom Train, boarding to the Ghost Train's fall
    # -- the maze decoded and driven, and battle 68 fought with real Blitz
    # inputs: the authored OT6_BLUDG row (4 shields, #400) chip-proven at runtime.  Ends on the
    # world map at (178,93) with $003A/$003B set.
    # timeout=1800: the #84 wave made the long runs longer (pickups, care
    # stops, fought detour encounters); both of these blew the default cap
    # with code=255 twice, at -j4 and -j2, once the wave landed.
    # train_b68_entry: the corridor before the smokestack, one walk from
    # battle 68 (battle_suplextrain, #410).
    S("train_done", gen="gen_sabin_train", prev="forest_done", timeout=1800,
      also=["train_b68_entry"]),
    # train_b68_entry -> the passenger car's hallway (151), which the train
    # leg never enters, hunted until each formation is won
    # (docs/design/wob-side-trips.md, #286): a branch.  Nothing boots it.
    S("wob_train_hunt", gen="gen_wob_train_hunt", prev="train_b68_entry"),
    # train_b68_entry -> the rooms car (153) and its Specter monster box
    # (formation 476) (#285, docs/design/wob-towns-boxes.md section 4).  A
    # branch nothing boots.
    S("wob_train_specter", gen="gen_wob_train_specter", prev="train_b68_entry"),
    # gen_sabin_falls: Baren Falls -- the jump, battle 18 mid-fall (RIZOPAS
    # surfaces in slot 5 off the piranhas' death script), SHADOW's exit, GAU
    # named on the Veldt shore.  falls_jump: the falls' top after the
    # arrival scene, one walk from the jump (battle_rizopas, wt/v051-tg-wob2).
    S("falls_done", gen="gen_sabin_falls", prev="train_done", timeout=1800,
      also=["falls_jump"]),
    # gen_sabin_gau: Mobliz's Dried Meat, the Veldt grind (GAU appears on a
    # 5/8 end-of-battle roll, 160/256, after a normal battle won with two
    # standing), the meat fed to him through the battle Item menu, and his
    # recruit in that same encounter.
    # A cut: gen_sabin_falls walks off the shore and saves on the world
    # (falls-done-v1).
    S("gau_joined", gen="gen_sabin_gau", prev="falls_done",
      checkpoint="falls-done-v1", timeout=1800),
    # gen_sabin_trench: Crescent Mountain's helmet chain (GAU-gated), the
    # Serpent Trench ridden as a real VEHICLE script, Nikeah, and the ferry's
    # option-1 prompt -- $0044=1 and the hub.  SABIN's scenario closes here.
    S("sabin_done", gen="gen_sabin_trench", prev="gau_joined"),
    # gau_joined -> Crescent Mountain and the Serpent Trench until the dive's
    # battle 21 deals its slot 2, formation 67 (Actaneon x3 + Aspik x2),
    # which the line never draws (wt/v065-branches, coverage-v064 gap 1).
    # The dive's draw is the clock's frame ($021e >= $2d at VehicleCmd_ca),
    # moved by the player's wait before talking to GAU; dives are restarted
    # from a snapshot before the talk until one deals 67 and wins it.  Ends
    # on the Nikeah dock.  A branch nothing boots.
    S("wob_trench_actaneon", gen="gen_wob_trench_actaneon", prev="gau_joined",
      timeout=3600),

    # ---- the TERRA/BANON scenario: the shortest of the three, from the hub -
    # gen_rapids: talk to Terra at the hub, resume the raft down the lower
    # Lete (the FORCED battle 8 plus two if_rand fights), spill onto the
    # world map.  Two states: rapids_start is the cheap entry point UPSTREAM
    # of the forced fight; rapids_done is on foot on the WoB NE of Narshe.
    # A cut at the hub's save point: gen_sabin_trench saves there as
    # SABIN's scenario ends (sabin-done-v1).
    S("rapids_start", gen="gen_rapids", prev="sabin_done",
      checkpoint="sabin-done-v1", also=["rapids_done"]),
    # gen_terra_narshe: the world walk into Narshe and the townsfolk's
    # turn-away at the checkpoint (which shoves the party back south, $001F)
    S("terra_narshe", gen="gen_terra_narshe", prev="rapids_done"),
    # gen_terra_caves: open the secret wall Locke used (an EXAMINE facing up
    # on (15,57)) and step into the mines -- the only fixture in this
    # scenario's random-encounter pool
    S("terra_caves", gen="gen_terra_caves", prev="terra_narshe"),
    # gen_terra_clifftop: the length of the caves -- maps 41/20-pocket/48/49/
    # 50 -- including map 49's 13-gate ordered block maze, out onto the
    # clifftop
    S("terra_clifftop", gen="gen_terra_clifftop", prev="terra_caves"),
    # gen_terra_done, booted with all three completions carried in, takes
    # its reunion fork: rides _caadb9's cutscene to the map-22 staging and
    # generates reunion_ready, the boot gen_narshe_battle consumes.
    S("reunion_ready", gen="gen_terra_done", prev="terra_clifftop"),

    # ---- the Battle for Narshe ---------------------------------------------
    # gen_narshe_battle: reunion staging -> BANON -> the three-party
    # assignment menu (P1=TERRA+EDGAR+CELES, P2=CYAN+SABIN, P3=LOCKE+GAU) ->
    # defense live -> the measured cliff descent -> just before the KEFKA
    # fight -> the scripted win.
    # timeout=1800 (2026-08-19): the #122 timing shift lengthened the
    # descent's fights and the run outgrew the 600s default -- killed at
    # waypoint 16/18 with the machine idle (load 1.4), twice.  Real
    # progress, not starvation; the discriminator is HANDOFF trap 9.
    S("narshe_battle", gen="gen_narshe_battle", prev="reunion_ready",
      timeout=1800, also=["kefka_entry"]),
    # narshe_battle -> the Narshe battle's slot-2 raiders the line never
    # meets (wt/v065-branches, coverage-v064 gap 1): group 23's 88 (HeavyArmor
    # + Trooper x2) and group 22's 92 (Bounty Man + Trooper x2).  Each
    # collision battle takes one UpdateBattleGrpRng draw (>= $C0 deals slot
    # 2); party 1 holds {20,10} and steps out to meet the raider the next draw
    # calls for, reading $1fa2/$1fa3 and RNGTbl.  Ends when both are fought
    # and won.  Nothing boots it.
    S("wob_narshe_alts", gen="gen_wob_narshe_alts", prev="narshe_battle",
      timeout=1800),
    # narshe_battle -> a branch beside the Battle for Narshe (wt/v065-branches,
    # coverage-v064 gap 13): played hands-off, raiders win their collision
    # battles; the loss path (_ccc8e7: HP 1, the party benched at {25,5}) is
    # read per frame for brightness and control, then a raider reaches BANON
    # ("BANON: Couldn't hold out!?", _cccbaa), the GameOver plays, and
    # restore_save reloads the battery's last save (the cave save
    # gen_terra_clifftop made).  Nothing boots it.
    S("wob_narshe_lost", gen="gen_wob_narshe_lost", prev="narshe_battle"),
    # kefka_won is v0.4's FIRST link and the input-driven chain's head: the
    # win tail (esper scene, TERRA's flight, the Arvis regroup and its
    # party-select menu) generates the map-30 boot the Zozo arc consumes.
    S("kefka_won", gen="gen_kefka_won", prev="kefka_entry"),

    # ---- v0.4: the search for TERRA (kefka_won -> Zozo) --------------------
    # gen_zozo1_submerge: a cut outside Narshe's south gate, where
    # gen_kefka_won walks (by the item shop) and saves (kefka-won-v1) ->
    # the EAST castle trigger world {64,76} ($010B, set by kefka_won's
    # tail) -> keep -> the WEST engine-room door -> the attendant's
    # Kohlingen choice -> the scripted crossing -> castle parked WEST ($010C).
    S("figaro_submerged", gen="gen_zozo1_submerge", prev="kefka_won",
      checkpoint="kefka-won-v1"),
    # figaro_submerged -> Kohlingen, the town the route walks past: its
    # chests, its store's stock, and SHADOW's hire at the inn (#284,
    # docs/design/wob-towns-boxes.md section 3).  A branch nothing boots.
    S("wob_kohlingen", gen="gen_wob_kohlingen", prev="figaro_submerged"),
    # gen_zozo2_arrival: out of the west castle, the long south-then-north
    # world hook around Zozo's mountain ring (177 steps), onto {22,92} ->
    # map 221's street.
    # timeout=3600: the crossing is fought rather than fled and carries the
    # grind that lifts the party to Zozo's level tier (the generator's header
    # has the decode and the numbers), so this step runs several hundred
    # thousand emulated frames where the fleeing version ran ~90000.
    S("zozo_arrival", gen="gen_zozo2_arrival", prev="figaro_submerged",
      timeout=3600),
    # gen_zozo3_clock: the street's CAFE door (42,28) -> the clock room (map
    # 225) -> the clock tile {98,59} -> 6:10:50 across three CHAINED choice
    # dialogs, each verified by its own $01F* flag -> the hidden staircase
    # opens ($01F0).
    S("zozo_clock_solved", gen="gen_zozo3_clock", prev="zozo_arrival"),
    # gen_zozo4_dadaluma: the crane maze -- five doors, the stair room's
    # bandit conveyor, both jump rows, and the z-level loop onto the y=13
    # strip beside DADALUMA at (30,14).  Entry point = (30,13); the fight is
    # battle 69, won by writing the battle-clearing flag like Kefka/Vargas.
    # A cut: gen_zozo2_arrival saves on the world one tile above Zozo's
    # entrance before it walks in (zozo-outside-v1); this leg walks in too.
    S("dadaluma_entry", gen="gen_zozo4_dadaluma", prev="zozo_arrival",
      checkpoint="zozo-outside-v1", also=["dadaluma_won"]),
    # gen_zozo5_ramuh: the tower door (33,9) -> map 226 -> TERRA (talked
    # from the WEST) -> the pure-dialog RAMUH scene -> the four magicite ->
    # the leave cutscene -> $0054=1 at {57,45}, v0.4's stop line.
    S("zozo_done", gen="gen_zozo5_ramuh", prev="dadaluma_won"),

    # ---- v0.5 Beat A: the Opera (zozo_done -> the Blackjack) ---------------
    # gen_opera1_entry: zozo_done -> the world -> JIDOOR -> its north BUMP
    # door -> map 209 (the opera-plot room) -> parked at {117,20} facing UP,
    # one A-press below the IMPRESARIO ({117,19}, _ca9337).  The generator
    # self-verifies (after generating) that one A-press fires _ca9337.
    S("opera_entry", gen="gen_opera1_entry", prev="zozo_done"),
    # gen_opera2_open: DRIVE the opera-open cutscene chain on map 209 ->
    # Jidoor -> world -> the OPERA HOUSE (map 237) -> parked at {60,49}
    # below the now-VISIBLE IMPRESARIO.  Generates opera_open.
    S("opera_open", gen="gen_opera2_open", prev="opera_entry"),
    # gen_opera3_backstage: talk the IMPRESARIO -> RIDE the performance
    # intro -> controllable BACKSTAGE, map 234 {16,46}, $0055=1.
    S("opera_backstage", gen="gen_opera3_backstage", prev="opera_open"),
    # gen_opera4_stage: ROUTE A onto the STAGE via the opera-house interior;
    # talk CELES {99,19} (_caba44) to ARM the aria ($0056=1).
    S("opera_stage", gen="gen_opera4_stage", prev="opera_backstage"),
    # gen_opera5_dance: fire the aria trigger {97,7} -> map 236 -> the lyric
    # forks {0,1,0} -> the FLOWER DANCE (hand-coded corridorFollow stair
    # segments; map 236 is z-split) -> the balcony {8,9} -> _cabe6d ->
    # $0111=1.
    S("opera_dance_done", gen="gen_opera5_dance", prev="opera_stage"),
    # opera_stage -> a branch beside the Opera (wt/v065-branches,
    # coverage-v064 gap 8): the first lyric sung wrong ("Oops...sorry!",
    # $0113, the world map below the house), the retry (the IMPRESARIO's "3
    # more chances", the intro, backstage, the stage, CELES), then the aria
    # sung right and the flower dance ($0111).  Nothing boots it.
    S("wob_opera_miss", gen="gen_wob_opera_miss", prev="opera_stage"),
    # opera_stage -> the Opera's game over: misses at forks 1, 2 and 3 (each
    # retry's IMPRESARIO line shot), then the dance's clock run out; the
    # verdict (map 3), GameOver (map 5) and restore_save back to the last
    # save.  Nothing boots it.
    S("wob_opera_gameover", gen="gen_wob_opera_gameover", prev="opera_stage"),
    # gen_opera6_rafter: the RAFTER CHASE -> ultros2_entry, one
    # interaction before battle 104 (Ultros II).
    # timeout=1800: the catwalk crossing banks its first standing arrival
    # on the clock, but behind it is a six-rung fallback ladder and each
    # rung can spend the chase's whole 18000-frame clock.
    S("ultros2_entry", gen="gen_opera6_rafter", prev="opera_dance_done",
      timeout=1800),
    # gen_opera7_blackjack: battle 104 (the route writes the battle-clearing
    # flag) -> Setzer's coin-toss bargain -> first stable controllable
    # world-map frame after the Blackjack lands outside Vector.  The v0.5
    # terminal fixture.
    S("blackjack", gen="gen_opera7_blackjack", prev="ultros2_entry"),

    # ---- v0.6: the raid on Vector and the Magitek Research Facility --------
    # A cut at the post-Opera save: gen_vector_entry Continues the 32 KiB
    # post-opera-v1 save rather than booting blackjack.mss: it cold-boots,
    # drives vanilla Continue into slot 3, and walks the world from there.
    # blackjack's own run does not save; the cutter
    # gen_post_opera_checkpoint does, booted from blackjack (cutter=), and
    # its capture edge seals the save.
    # run.sh's persistent_layout check refuses the checkpoint load BEFORE
    # boot if the generator does not declare its layout; the manifest +
    # payload ride the dependency set, so editing either regenerates every
    # state hung off the checkpoint.
    S("vector_entry", gen="gen_vector_entry", prev="blackjack",
      checkpoint="post-opera-v1", cutter="gen_post_opera_checkpoint"),
    # vector_entry -> the Imperial Castle's trap (wt/v065-branches,
    # coverage-v064 gap 11): sneak past the castle approach's patrols to the
    # door (29,0), the patrol on 243 (11,25), "Returner scum!" and the
    # Guardian (group 75, formation 445: invincible, run from), thrown out to
    # 242.  Reachable only before $007B (the crash flight).  timeout=1800:
    # the patrols catch the sneak a varying number of times, each a fight and
    # a walk back from (34,58).  Nothing boots it.
    S("wob_vector_guardian", gen="gen_wob_vector_guardian", prev="vector_entry",
      timeout=1800),
    # post-opera-v1 -> the forests by Albrook no story leg walks, each hunted
    # until every formation is won (docs/design/wob-side-trips.md, #282): a
    # branch beside vector_entry.  Nothing boots it.
    S("wob_south_hunt", gen="gen_wob_south_hunt", prev="blackjack",
      checkpoint="post-opera-v1", cutter="gen_post_opera_checkpoint",
      timeout=3600),
    # blackjack -> the Imperial Base on foot while its guards still stand:
    # formations 416 (Commando x4) and 417 (Mega Armor + ProtoArmor) won
    # (#281, docs/design/wob-towns-boxes.md section 1).  A branch nothing
    # boots.
    S("wob_base_guards", gen="gen_wob_base_guards", prev="blackjack"),
    # gen_vector_sneak: the Returner sympathizer's choice dialog ($01F0) and
    # the FACING-GATED ledge on {43,38} -> control at {57,34}.
    S("vector_sneak", gen="gen_vector_sneak", prev="vector_entry"),
    # gen_mrf_entry: the column north to the {57,2} long entrance -> map 262,
    # MAGITEK FACTORY {28,8}.
    S("mrf_entry", gen="gen_mrf_entry", prev="vector_sneak"),
    # gen_mrf_chute: the one-way conveyor chute at {19,25} -> {10,45}.
    S("mrf_chute", gen="gen_mrf_chute", prev="mrf_entry"),
    # gen_mrf_263: the {11,45} conveyor -> {20,45} -> the scripted {22,53}
    # transition -> map 263 {22,18}.
    S("mrf_263", gen="gen_mrf_263", prev="mrf_chute"),
    # gen_mrf_kefka: the {24,18} ride to {40,30}, then the {40,32} trigger
    # row and Kefka's esper-drain scene -> $005F.
    S("mrf_kefka", gen="gen_mrf_kefka", prev="mrf_263"),
    # gen_ifrit_entry: the {37,44} chute -> map 264 {10,7} -> parked at
    # {3,7} facing IFRIT, one A-press from battle 70.
    S("ifrit_entry", gen="gen_ifrit_entry", prev="mrf_kefka"),
    # ---- boundary B: the map-270 save room ---------------------------------
    # ifrit_entry above is the terminal of step A->B; gen_ifrit_entry
    # also walks the save room and asserts B's exit contract pre-save, and
    # gen_mrf_save_room_checkpoint (this cut's cutter=) cuts the SRAM
    # checkpoint from it.
    # The step OUT of B starts from that
    # checkpoint: gen_ifrit_magicite cold-Continues it, asserts the entry
    # contract, walks back to the alcove, then battle 70 and the
    # four-interaction hand-off -> both magicite ($1A69's give_genju bits).
    S("magicite_ifrit_shiva", gen="gen_ifrit_magicite", prev="ifrit_entry",
      checkpoint="mrf-save-room-v1", cutter="gen_mrf_save_room_checkpoint"),
    # gen_n024_entry: 264 -> 269 -> 271 -> 273, the NEW #10 save point
    # at {26,53} (boundary C: exit contract pre-save + sparkle check),
    # then parked at {25,52} facing NUMBER 024, one A-press from battle 72.
    # B->C's terminal.
    S("n024_entry", gen="gen_n024_entry", prev="magicite_ifrit_shiva"),
    # ---- boundary C: the NEW 273 save point --------------------------------
    # The step OUT of C starts from a checkpoint for BOTH of gen_esper_tubes'
    # states: one script, one cold-Continue boot, two states -- so both are
    # cuts at the same save, which gen_n024_save_checkpoint makes from
    # n024_entry (the chain captures it once).  battle 72, then the {25,50}
    # door into map 274 and the entry point for the facing+A-gated
    # BIG_SWITCH trigger.
    S("n024_won", gen="gen_esper_tubes", prev="n024_entry",
      checkpoint="n024-entry-save-v1", cutter="gen_n024_save_checkpoint"),
    S("esper_tubes_entry", gen="gen_esper_tubes", prev="n024_entry",
      checkpoint="n024-entry-save-v1", cutter="gen_n024_save_checkpoint"),
    # gen_esper_tubes_done: the Cid/Kefka set piece -- six espers, and CELES
    # leaves the roster ($02F6=0).
    S("esper_tubes", gen="gen_esper_tubes_done", prev="esper_tubes_entry"),
    # gen_minecart_entry: the lift -> map 266 -> map 272, the platform
    # save point {3,55} (boundary D: exit contract pre-save), then parked
    # beside CID, one A-press from `cutscene TRAIN`.  C->D's terminal.
    S("minecart_entry", gen="gen_minecart_entry", prev="esper_tubes"),
    # ---- boundary D: the minecart platform save point ----------------------
    # The step OUT of D (D->E, one whole step -- Number 128 lives mid-cutscene
    # and has no entry point, ever): the ride, the escape, and the park ON
    # boundary E, the $06AE-revealed save point 240 {58,7}.  gen_n128 boots
    # this checkpoint everywhere: `make smoke` hands it the same SRAM via
    # the Makefile's SMOKE_CHECKPOINT_* map (the dual-boot probe is retired).
    # gen_minecart_platform_checkpoint saves it from minecart_entry.
    S("n128_won", gen="gen_n128", prev="minecart_entry",
      checkpoint="minecart-platform-v1",
      cutter="gen_minecart_platform_checkpoint"),
    # minecart_entry -> the minecart ride with its slot-2 fights, formations
    # 117 (Mag Roader x2) and 407 (Mag Roader x4), which the line never draws
    # (wt/v065-branches, coverage-v064 gap 1).  The train's draw reads
    # $7F:1F6D (the data bank is $7F), a byte of battle slot 1's sprite in
    # the character graphics buffer, so the party's first member decides
    # fights 2-5: SABIN put first on the Order screen deals 407, 117, 407,
    # 407.  Through NUMBER 128 to control on map 240.  A branch nothing boots.
    S("wob_minecart_roaders", gen="gen_wob_minecart_roaders",
      prev="minecart_entry", timeout=1800),
    # ---- boundaries E and F ------------------------------------------------
    # E's checkpoint (vector-escape-v1, cut from n128_won by hand) was
    # booted by nothing and is retired (#356); gen_n128 still asserts its
    # exit contract.
    # The E->F step (Cranes -> Terra's return -> the Esper-World flashback ->
    # takeoff -> the grounded-Blackjack world save at (24,121)) lives WHOLE
    # in gen_terra_returned_checkpoint -- §5 forbids splitting it (a save inside
    # the flashback would save as the WEDGE-actor Maduin) -- and cuts F's
    # checkpoint, `terra-returned-v1`: the v0.6 stop line and the checkpoint
    # v0.7's first step hangs from (narshe_mission's cutter=, below).

    # ---- v0.7: the Sealed Gate area (issue #31) ----------------------------
    # ---- boundary F -> boundary G ------------------------------------------
    # The first v0.7 step, and the second checkpoint-booted state in the tree:
    # cold-boot the terra-returned-v1 checkpoint, board and fly the parked
    # Blackjack to Narshe, drive the map-30 mission meeting to $0076=1, walk
    # back out, and save at the Narshe exit spawn, world (84,34) -- boundary
    # G, `narshe-mission-v1`.  ONE generator does the step AND cuts the
    # checkpoint, gen_terra_returned_checkpoint's shape, because the boundary is a
    # world SRAM save with nothing to author.  Re-cut by
    # checkpoint_drift.py --recut.
    # This graph edge runs the same generator for its savestate and its
    # contract verdict; run.sh only captures SRAM when OT6_CAPTURE_SRM is
    # set, so generating a state can never quietly rewrite a tracked
    # checkpoint.
    # timeout=3600: the Vector-plains grind is ~75 fought battles plus the
    # Jidoor supply stops; at the 1800 s default the v0.17 requal attempt was
    # killed once by the wall-clock cap before its retry.
    S("narshe_mission", gen="gen_narshe_mission", prev="n128_won",
      checkpoint="terra-returned-v1", cutter="gen_terra_returned_checkpoint",
      timeout=3600),
    # terra-returned-v1 -> the islands only the airship reaches and no story
    # leg walks (the bomb isle, the north isles, the plain north of Thamasa,
    # Triangle Island), each hunted until every formation is won
    # (docs/design/wob-side-trips.md, #279 #280 #282): a branch beside
    # narshe_mission.  Nothing boots it.
    S("wob_airship_hunt", gen="gen_wob_airship_hunt", prev="n128_won",
      checkpoint="terra-returned-v1", cutter="gen_terra_returned_checkpoint",
      timeout=7200),
    # ---- boundary G -> G' (#428) -------------------------------------------
    # The World of Balance detour that teaches MOG Water Rondo, the first
    # time the airship is the party's own (docs/design/route-water-rondo.md):
    # cold-boot narshe-mission-v1, the Lone Wolf chase for MOG, MOG seated
    # in the swap room, Nikeah's chocobo to Barren Falls, the leap to the
    # Veldt, the Serpent Trench dive from Crescent Mountain, and the world
    # save on the Blackjack's tile outside Nikeah -- `water-rondo-v1`.
    # timeout=3600: ~57k frames of play, a dive retry ladder on top.
    # Re-cut by checkpoint_drift.py --recut.
    S("water_rondo", gen="gen_water_rondo", prev="narshe_mission",
      checkpoint="narshe-mission-v1", timeout=3600),
    # narshe-mission-v1 -> the Blackjack to Jidoor's Auction House until
    # Golem and ZoneSeek are bought (#284, docs/design/wob-towns-boxes.md
    # section 3).  A branch nothing boots.
    S("wob_auction", gen="gen_wob_auction", prev="narshe_mission",
      checkpoint="narshe-mission-v1", timeout=3600),
    # ---- boundary G' -> boundary H -----------------------------------------
    # Step G'->H, whole in one generator (gen_narshe_mission's shape): cold-
    # boot the water-rondo-v1 checkpoint, seat TERRA / bench MOG in the
    # Blackjack swap room (chase-talk the wandering NPC, YES on $0528, the
    # NO_RESET party menu), fly to the base pass, walk the Imperial Base
    # ($0172 -- TERRA is the hard gate, _cb25d6), the cave 382 -> 383 ->
    # the map-385 TIMED FLOOR (M.phaseWalk's union-graph crossing: arm A at
    # (3,2), window (6,2)->(7,2), arm B at (11,3), three windows down the
    # east half), 384's south loop to the (62,11) face-UP+A door switch
    # ($0173), and the map-386 vanilla save point (74,53) -- boundary H,
    # `gate-cave-save-v1`, the area's only interior save.  Re-cut by `ninja
    # chain` and checkpoint_drift.py --recut.
    S("gate_cave_save", gen="gen_gate_cave_save", prev="water_rondo",
      checkpoint="water-rondo-v1"),
    # ---- boundary H -> boundary I ------------------------------------------
    # Step H->I, whole in one generator: cold-boot the gate-cave-save-v1
    # checkpoint, back down to BASEMENT 3, the WEST traverse (two levers --
    # (71,15) $0174 and the (104,17) $01F5 tap-once TOGGLE -- then the
    # (121,23)->(4,37) teleport; measured (the (58,18) span and the three
    # walk-overs are NOT on the route), the Sealed Gate
    # scene (battles 121/122 spared, never cleared by a flag write), the
    # $0079 tail, the (5,43) shortcut out, the base re-cross (battle 123
    # spared, the
    # scripted crash flight), off the wreck via the map-7 hatch (8,36),
    # and the world SRAM save at the crash site (83,239) -- boundary I,
    # `vector-crash-v1`.  Re-cut by
    # checkpoint_drift.py --recut.
    S("vector_crash", gen="gen_vector_crash", prev="gate_cave_save",
      checkpoint="gate-cave-save-v1"),
    # ---- boundary I -> boundary J ------------------------------------------
    # Step I->J, whole in one generator (banquet-decode.md is the script;
    # #10 forbids any boundary inside the banquet block, so the step is
    # atomic): cold-boot the vector-crash-v1 checkpoint (the boot tile IS the
    # wreck -- no A press until the grind), the ~117-step world grind to
    # Vector 253, the castle escort, the dais face-UP+A, the 14400-frame
    # window, the dinner Q&A, the rest-break challenge (battle 30, fought),
    # the roster strip to TERRA+LOCKE, the (23,12) messenger, the castle
    # exit, and the world SRAM save at (120,188) -- boundary J.
    #
    # THE SCORE TIER IS SETTLED BY INPUT-DRIVEN PLAY (2026-08-09, issue #75):
    # the driven canon is 70 points -- window var0=21 (15 talks + 1 clean
    # Commando; talk ~210 window-frames/+1 vs fight ~2000+/+6, so the
    # window is talk-heavy by economics), Q&A +44, challenge +5 -- which
    # clears the >=67 tier and stays <77, so Tintinabar/Charm Bangle are
    # correctly ABSENT.  The old ">=90 Charm Bangle is canon for the chain"
    # reading died with the flag write that made it look reachable.  The
    # split engage guard makes the tier robust even if the recall +5 pays
    # nothing -- live, the first question's $0231 record bit never sets
    # (banquet-decode 4's recall model is unverified; probe_banquet_qa
    # asserts it but boots a fixture that never existed -- open on #75).
    # Re-cut by checkpoint_drift.py --recut.
    S("banquet_done", gen="gen_banquet_done", prev="vector_crash",
      checkpoint="vector-crash-v1"),
    # vector_crash -> the banquet's free time, straight to the 243 (12,14)
    # soldier (wt/v065-branches, coverage-v064 gap 11): battle group 26, the
    # Mega Armor (formation 408), won clean (+6).  Ends mid-window.  Nothing
    # boots it.
    S("wob_vector_megaarmor", gen="gen_wob_vector_megaarmor",
      prev="vector_crash"),
    # ---- boundary J -> boundary K (v0.12: sealed-gate-route.md seg 7) ------
    # Step J->K, whole in one generator: cold-boot the banquet-done-v1
    # checkpoint (world (120,188)), the 33-step walk to Albrook, the port,
    # the pier scene (name_menu SHADOW committed with START), the Albrook
    # night window -- LEFT MID-WINDOW to the world and re-entered, which is
    # the survey's open question 7 measured in the same run -- the inn
    # night, "Right...let's go", the two sail scenes, and the Crescent
    # Island landing at world (232,150), party TERRA LOCKE SHADOW, then the
    # world SRAM save -- boundary K, `crescent-landing-v1`.  timeout=1800:
    # the run is a whole story segment (two town crossings, five scripted
    # scenes, two sails) and runs past run.sh's 600 s default on a loaded
    # machine, gen_kolts's precedent.  Re-cut by
    # checkpoint_drift.py --recut.
    # saves=: the run ends by saving crescent-landing-v1, which no cut boots
    # (thamasa_night boots this savestate), so the chain captures it and the
    # drift gate checks it like the rest.
    S("crescent_landing", gen="gen_voyage", prev="banquet_done",
      checkpoint="banquet-done-v1", saves="crescent-landing-v1", timeout=1800),
    # banquet-done-v1 -> the Imperial Base's treasure room, the Emperor's
    # reward (#281, docs/design/wob-towns-boxes.md section 2).  A branch
    # nothing boots.
    S("wob_base_treasure", gen="gen_wob_base_treasure", prev="banquet_done",
      checkpoint="banquet-done-v1"),

    # ---- v0.13: docs/design/thamasa-route.md section 1, segments 1-2 ------
    # boundary K -> boundary L (issue #127, "the Thamasa wave"): the
    # Crescent Island world walk to the Thamasa trigger, the town's five
    # chests, Strago's house (the Memento Ring upstairs, then the talk and
    # both naming screens), and the world save just outside town -- the
    # `thamasa-night-v1` checkpoint.  timeout=1800: six chests, two
    # doors/stairs, two naming screens and two world crossings is a whole
    # story segment, past run.sh's 600s default on a loaded machine
    # (gen_kolts/gen_voyage precedent).  Re-cut by
    # checkpoint_drift.py --recut.
    S("thamasa_night", gen="gen_thamasa_arrive", prev="crescent_landing",
      timeout=1800),

    # boundary L -> boundary M (issue #127, "the Thamasa fire block"): the
    # inn sleep, the fire, Strago's house-door talk into the join, the
    # burning house (map 351: Fire Rod + Ice Rod chests, the wandering
    # flames, the (21,22) ambush, FlameEater battle 79), the win tail, and
    # Shadow's goodbye -- the `fire-out-v1` checkpoint.  A cut, the same
    # vector_crash shape: this state cold-Continues the thamasa-night-v1
    # save thamasa_night's run captured rather than a savestate link, so a
    # run always starts from the real Continue screen.
    # timeout=1800: a scripted town scene, a boss fight behind a 5-rung seed
    # ladder, and two world crossings is well past run.sh's 600s default on
    # a loaded machine (gen_kolts/gen_tunnelarmr precedent).  Re-cut by
    # checkpoint_drift.py --recut.
    # fire_out LANDED (issue #127, tenth pass): the burning-house ambush and
    # FlameEater both win now that the party is actually prepped like a
    # player would prep it -- gear, ice espers, BACK ROW (the owner's own
    # first move, live -- it halves the opener's physical damage and is
    # what actually keeps the party alive to land a hit), full HP/MP
    # between every fight (not just before the two bosses), and the Ice Rod
    # equipped on STRAGO once FlameEater's own Reflect+Safe (ai_script.asm
    # AIScript::_278) makes further-magic a losing move -- Reflect never
    # bounces a physical Fight, elemental or not.  Checkpoint M
    # (fire-out-v1) captured and sealed from a clean run (verdict 0,
    # generated-state verify passed).
    # flameeater_entry: the sweep's entry checkpoint in FlameEater's chamber
    # before the walk onto its trigger -- battle_flameeater's fixture.
    S("fire_out", gen="gen_thamasa_fire", prev="thamasa_night",
      checkpoint="thamasa-night-v1", timeout=1800, also=["flameeater_entry"]),

    # boundary M -> boundary N (issue #127, "the Esper Mountain approach"):
    # the world walk from M's (249,128) to the Esper Mountain world entrance
    # (229,130) -> map 375 (55,31), the SW crossing of the exterior to the
    # vanilla save point at 375 (8,44) (fighting group-90 fire-weak trash with
    # TERRA's boosted Fire), and the real Save UI -- the `esper-mtn-save-v1`
    # checkpoint.  A cut: this state cold-Continues the fire-out-v1 save
    # rather than a savestate link, the
    # gen_thamasa_fire / gen_gate_cave_save shape.  timeout=1800: a world
    # crossing plus a mountain crossing with real tactical fights is past
    # run.sh's 600s default on a loaded machine.  Re-cut by
    # checkpoint_drift.py --recut.
    S("esper_mtn_save", gen="gen_esper_mtn", prev="fire_out",
      checkpoint="fire-out-v1", timeout=1800),

    # boundary N -> boundary O (issue #127, "the statue room and Ultros III"):
    # cold-Continue the tracked esper-mtn-save-v1 SRAM checkpoint (map 375
    # (8,44)), prep OUTSIDE combat (Fire Rod onto TERRA for a fire-weakness,
    # bludgeon-class -- unshielded -- physical Fight; full-heal), the short
    # WEST door 375 (2,45)->371 (9,9) into the statue room, the (15,20) lore
    # scene ($0096/$0097) and the (15,22) Ultros III fight (battle 125, RELM
    # joins), then back out 371 (10,9)->375 (3,45) to the save point and the
    # real Save UI -- the `ultros-won-v1` checkpoint.  A cut: this state
    # cold-Continues the esper-mtn-save-v1 battery rather
    # than a savestate link, the gen_esper_mtn / gen_gate_cave_save shape.
    #
    # THE FIGHT IS ENDED ON HP, NEVER BY SKETCH (#123): Ultros III's scripted
    # vanilla finish is a Sketch->Tentacle surrender, but a MISSED Sketch is
    # the corruption bug's entry condition and can sweep the bank-$7e save
    # block right before this batch checkpoint is captured.  The generator
    # drives no Sketch at all; RELM only Fights.  Ultros's AI grows a
    # tri-elemental counter form after 5 party MAGIC commands
    # (ai_script.asm:6267-6355), so the whole offense is elemental WEAPONS
    # (TERRA's Fire Rod / LOCKE's ThunderBlade = bolt) swung as physical
    # Fights and healing is item-only -- zero MAGIC commands, the form never
    # arms.  A 5-rung seed sweep (H.newSeedSweep) retries a loss from a
    # savestate taken just after the lore scene.  timeout=1800: the 22000-HP
    # fight behind a seed sweep plus two warp-maze crossings runs past
    # run.sh's 600s default on a loaded machine.  Re-cut by
    # checkpoint_drift.py --recut.
    # ultros3_entry: the statue room after the lore scene, one step above
    # Ultros III's trigger -- battle_ultros3's fixture.
    S("ultros_won", gen="gen_ultros", prev="esper_mtn_save",
      checkpoint="esper-mtn-save-v1", timeout=1800, also=["ultros3_entry"]),
    # ultros-won-v1 -> Esper Mountain's slopes (375) and its side cave (374,
    # the Chocobo Suit) hunted until each formation is won
    # (docs/design/wob-side-trips.md, #283): a branch beside thamasa_done.
    # Nothing boots it.
    S("wob_esper_mtn_hunt", gen="gen_wob_esper_mtn_hunt", prev="ultros_won",
      checkpoint="ultros-won-v1", timeout=3600),

    # boundary O -> boundary P (issue #127, "the massacre block"), the v0.13
    # route TERMINAL: cold-Continue the tracked ultros-won-v1 SRAM checkpoint
    # (map 375 (8,44)), climb the retiled Esper Mountain to the massacre trigger
    # 375 (15,17) -- the save comp -> (11,51) $0097 shortcut -> the SE
    # compartment -> 372 (51,17) -> 372 (40,19) -> the pocket (16,9), all navTo
    # hops -- then ride the atomic massacre chain: solo Leo's battle 124 (a real
    # loseable fight whose loss is a GAME OVER, behind a 5-rung seed sweep off a
    # pre-fight savestate with a GameOver read-canary), the scripted theater
    # battles 105/97, Leo's death, the party restore, the burial and the
    # Blackjack's return, and the real world Save at the stop line world
    # (249,128) -- the `thamasa-done-v1` checkpoint.  A cut: this state
    # cold-Continues the ultros-won-v1 battery rather than a
    # savestate link, the gen_ultros / gen_esper_mtn shape.  timeout=1800: the
    # warp-maze climb, a seed-swept solo fight, and the long scripted tail run
    # past run.sh's 600s default on a loaded machine.  Re-cut by `ninja
    # chain` and checkpoint_drift.py --recut.
    S("thamasa_done", gen="gen_massacre", prev="ultros_won",
      checkpoint="ultros-won-v1", timeout=1800),

    # boundary P -> boundary Q (the Floating Continent landing): cold-Continue
    # the tracked thamasa-done-v1 SRAM (world (249,128)), do the Thamasa prep
    # (Potions/Fenix/Tonics, the bag arranged), board the Blackjack, ride the
    # FC-discovery scene, form TERRA LOCKE EDGAR at the deck's party select,
    # fight the whole IAF gauntlet (six Sky Armor / Spit Fire waves, Ultros IV
    # + Chupon, the Air Force -- every loss a real Game Over, no ladder), land
    # on 394 and Save at the landing SavePoint 394 (7,12) -- the
    # `fc-landing-v1` checkpoint.  A cut: the gen_massacre /
    # gen_ultros shape.  timeout=3600: fourteen fought battles plus the deck
    # scenes run past 1800 s on a loaded machine.  Re-cut by
    # checkpoint_drift.py --recut.
    # ultros4_entry is the deck at the Ultros teaser, one walk from arming
    # Ultros IV (battle_ultros4); airforce_entry the Air Force's battle as it
    # comes up (battle_airforce).
    S("fc_landing", gen="gen_fc_landing", prev="thamasa_done",
      checkpoint="thamasa-done-v1", timeout=3600,
      also=["ultros4_entry", "airforce_entry"]),

    # boundary Q -> boundary R (the continent's save alcove): cold-Continue
    # fc-landing-v1 at 394 (7,12), talk SHADOW in at (10,16), cross the
    # continent by the route doc's validated reveal/chute order to the (90,43)
    # drop into the encounter-free alcove 358, and Save at 358 (8,10) -- the
    # `fc-alcove-v1` checkpoint.  Every FC random is fought (7 of the 12
    # formations cannot be fled).  Re-cut by
    # checkpoint_drift.py --recut.
    S("fc_alcove", gen="gen_fc_alcove", prev="fc_landing",
      checkpoint="fc-landing-v1", timeout=3600),
    # fc_landing -> SHADOW, the (44,11) floor switch and the Gigantos
    # monster box (formation 170) at 394 (48,15) (#285, docs/design/
    # wob-towns-boxes.md section 4).  A branch nothing boots.
    S("wob_fc_gigantos", gen="gen_wob_fc_gigantos", prev="fc_landing",
      timeout=3600),

    # boundary R -> the World of Ruin (the end of the World of Balance):
    # cold-Continue fc-alcove-v1, climb back to AtmaWeapon's plateau, beat
    # him, ride the statue scene onto the escape map 393, beat Nerapa under
    # the 6:00 clock, wait for Shadow at the ledge, and ride the airship's
    # flight into the RUIN cutscene down to solo Celes at the Solitary
    # Island bedside (map 397).  A cut at the alcove's save (fc-alcove-v1);
    # the run itself saves nothing: nothing between the alcove and the
    # landing is a save point, so the World of Balance -> World of Ruin
    # crossing is a plain savestate link (wor_island, below).
    # escape_start: gen_fc_escape's second artifact, first control on the
    # escape map 393 with the 6:00 master clock and Shadow's 5:55 clock
    # running -- the escape-policy lab's fixture (one run, both states).
    # atmaweapon_entry: its third, the party on AtmaWeapon's doorstep before
    # the talk -- battle_atmaweapon's fixture.  nerapa_entry: its fourth, the
    # Nerapa sweep's doorstep under the escape clock -- battle_nerapa's.
    S("wor_landing", gen="gen_fc_escape", prev="fc_alcove",
      checkpoint="fc-alcove-v1",
      also=["escape_start", "atmaweapon_entry", "nerapa_entry"],
      timeout=3600),

    # ---- the World of Ruin ----------------------------------------------------
    # wor_landing -> the World of Ruin's first save: dress CELES (the opening
    # leaves her every slot empty), walk out of Cid's house and off the
    # island's west edge onto its own World of Ruin tile (76,239), and Save
    # there -- the `wor-island-v1` checkpoint (docs/design/wor-start.md).
    # prev=, not checkpoint=: nothing between the alcove and the island is a
    # save point, so this link boots the wor_landing savestate.  Re-cut by
    # checkpoint_drift.py --recut.
    S("wor_island", gen="gen_wor_island", prev="wor_landing"),

    # wor-island-v1 -> the first save after the island: cold-Continue the
    # island save, feed Cid until he recovers (his health is var 7, the fish
    # reroll on every talk; the lab's policy and its measured rate are in
    # docs/design/wor-start.md), ride his recovery scene, the raft and the
    # voyage, and Save at the landing, world (146,212): the `wor-start-v1`
    # checkpoint, the boot for WoR generators (checkpoint=, entry contract
    # "wor-start-v1").  A lost Cid is a lost attempt (class `lost`), retried
    # from this checkpoint by the segment runner like a wipe (its default 3
    # attempts).  timeout=7200: an attempt runs up to ~90k frames (the lab's
    # slowest recovery under the shipped policy, 83k, plus the raft and the
    # save), three of them replay from the Continue, and a loaded machine
    # emulates ~80-100 frames/s.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_start", gen="gen_wor_start", prev="wor_island",
      checkpoint="wor-island-v1", timeout=7200),

    # wor-island-v1 -> the Solitary Island's World of Ruin tile: a branch
    # beside wor_start (#488, the early continent's draw gaps).  The
    # island's ground (world group 29) walked until both its formations are
    # won.  Nothing boots it.
    S("wor_island_plain", gen="gen_wor_island_plain", prev="wor_island",
      checkpoint="wor-island-v1", timeout=1800),
    # wor-island-v1 -> Cid's death, a branch beside wor_start
    # (wt/v065-branches, coverage-v064 gap 9): Continue the island save and
    # feed Cid only the slow fish (the -4 and the -16, objects $13/$14), trip
    # after trip, until he is 30 or less as CELES walks in ($00B4); his death
    # ("CELES: Granddad."), the cliff (map 399) and the leap, the shore (400)
    # and Locke's bandana, Cid's letter, the stairs to the raft and the
    # voyage to the landing (146,212).  Nothing boots it.
    S("wor_cid_dies", gen="gen_wor_cid_dies", prev="wor_island",
      checkpoint="wor-island-v1"),

    # wor-start-v1 -> the last save before Tzen's timed house: cold-Continue
    # the landing save (CELES alone at world (146,212)), dress her for the
    # solo stretch on the world map's menu, stop in Albrook, fight the
    # plains north of it to L27, stop in Albrook again, walk to Tzen off its
    # desert, then pace the desert beside the door (the Black Drgn's pool)
    # until the Black Drgn has been fought once (#317), and Save one step
    # east of the door, world (131,179): the `wor-tzen-door-v1` checkpoint
    # (docs/design/route-wor-sabin.md sections 10 and 12).  A cut: it
    # Continues wor_start's save.  Every random is fought; a wipe retries from
    # the Continue (the runner's default 3 attempts).
    # Re-cut by checkpoint_drift.py --recut.
    # also: wor_tzen_door_laps, CELES on the world map out of Albrook's first
    # stop, before the grind's laps (#488: the sweeps' boot).
    S("wor_tzen_door", gen="gen_wor_tzen_door", prev="wor_start",
      checkpoint="wor-start-v1", timeout=3600, also=["wor_tzen_door_laps"]),

    # wor-tzen-door-v1 -> the first save after Sabin joins: cold-Continue
    # the save outside Tzen's door (CELES alone at world (131,179)), walk
    # into Tzen, ride the Light of Judgment, buy the Seraphim stone, start
    # the collapsing house's 6:00 clock at (16,9), bring the child out of
    # the house (map 311; "face up and hold A" at (117,12)), ride Sabin's
    # joining, dress him from Tzen's shops and the bag, and Save on the
    # World of Ruin map outside Tzen, (131,179): the `wor-sabin-v1`
    # checkpoint (docs/design/route-wor-sabin.md section 11).  A cut.  A
    # house lost to a fight or to the clock (class `lost`) retries from the
    # Continue (the runner's default 3 attempts).
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_sabin", gen="gen_wor_sabin", prev="wor_tzen_door",
      checkpoint="wor-tzen-door-v1", timeout=3600),

    # wor-sabin-v1 -> the World of Ruin map one step east of Nikeah's door:
    # cold-Continue the save outside Tzen (CELES and SABIN at world
    # (131,179)), walk north across the continent -- the Black Drgn's desert
    # included, which no on-foot path avoids -- fighting everything, and
    # Save at (148,76): the `wor-nikeah-v1` checkpoint
    # (docs/design/route-wor-edgar.md section 10).  A cut.
    # timeout=3600: an attempt runs ~24k frames from the Continue (the graph
    # run: `PASS (frame 24350)`) and up to ~68k in the variation set's
    # longest (K=20 encounters used up first, `frame 67702`); three such
    # attempts are ~200k frames, ~2500 s at a loaded machine's ~80
    # frames/s.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_nikeah", gen="gen_wor_nikeah", prev="wor_sabin",
      checkpoint="wor-sabin-v1", timeout=3600),

    # wor-nikeah-v1 -> the World of Ruin map outside South Figaro: Nikeah
    # (the item seller, the cafe's four thieves, Gerad's three talks), the
    # thieves' ship to South Figaro, Gerad upstairs in its inn, the item
    # shop and the Enhancer, and Save at world (113,96): the
    # `wor-south-figaro-v1` checkpoint (docs/design/route-wor-edgar.md
    # section 11).  No random battles on the leg.  timeout=3600: an attempt
    # runs 26k-44k frames (the variation set, `PASS (frame 26029)` from the
    # Continue to `frame 43905` with K=6 used up first); three are ~132k
    # frames, ~1650 s at ~80 frames/s.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_south_figaro", gen="gen_wor_south_figaro", prev="wor_nikeah",
      checkpoint="wor-nikeah-v1", timeout=3600),

    # wor-sabin-v1 -> its tile again: a branch beside wor_nikeah (#488).
    # The forest west of Tzen (world group 33) walked until both its
    # formations are won, CELES with SABIN.  Nothing boots it.
    S("wor_tzen_plain", gen="gen_wor_tzen_plain", prev="wor_sabin",
      checkpoint="wor-sabin-v1", timeout=3600),

    # wor-tzen-door-v1 -> Sabin joined: a branch beside wor_sabin (#487).
    # The collapsing house under its clock by its two monster boxes (four
    # Pm Stalkers each) and the child, instead of the line's six chests;
    # each box opened when the clock covers its fight.  Nothing boots it.
    S("wor_tzen_boxes", gen="gen_wor_tzen_boxes", prev="wor_tzen_door",
      checkpoint="wor-tzen-door-v1", timeout=3600),

    # wor-nikeah-v1 -> its tile again: a branch beside wor_south_figaro
    # (#488).  The grass by Nikeah (world group 37) and the plain north of
    # it (group 39), each walked until every formation is won.  Nothing
    # boots it.
    S("wor_nikeah_plain", gen="gen_wor_nikeah_plain", prev="wor_nikeah",
      checkpoint="wor-nikeah-v1", timeout=3600),

    # wor-south-figaro-v1 -> the World of Ruin map outside the surfaced
    # Figaro Castle: a grind on the South Figaro continent's grass, forest and
    # plain (not its desert) to L30 (SABIN's Air Blade), the Figaro cave behind
    # the thieves (the turtle), the castle's basements, EDGAR and the
    # Tentacles (event battle 84, a game over when lost: the runner retries
    # from the checkpoint), the Soul Sabre, the engineer's surfacing, and
    # Save at world (81,86): the `wor-edgar-v1` checkpoint
    # (docs/design/route-wor-edgar.md section 12).
    # timeout=7200: an attempt ends at frame 144779-173383 (the variation
    # set; the capture `PASS (frame 173383)`), ~1040 s at the ~158 frames/s
    # the review's merged run emulated on the Air; three attempts are
    # ~520k frames, ~6500 s at a loaded machine's ~80 frames/s.
    # Re-cut by checkpoint_drift.py --recut.
    # also: wor_edgar_shore, the two on the continent before the grind's
    # shore lap (#488: the sweeps' boot); tentacles_entry, the Tentacles'
    # battle as it comes up (battle_tentacles, wt/v052-tg-wor1).
    S("wor_edgar", gen="gen_wor_edgar", prev="wor_south_figaro",
      checkpoint="wor-south-figaro-v1", timeout=7200,
      also=["wor_edgar_shore", "tentacles_entry", "tentacles_field"]),

    # wor-edgar-v1 -> wor-figaro-sweep-v1, the Falcon arc's leg 1, on the
    # chain since 2026-10-01 (guidelines "Ribbons are worth going out of your
    # way for"): the castle's desert to South Figaro, the basement passage's
    # chests by both ways in (Duncan's house: the Ribbon, X-Potion, Ether;
    # the rich man's: the Hyper Wrist, RunningShoes), the Hero Ring through
    # the Figaro cave's other door (#322), each relic put on as it comes
    # (H.dressRelics), the desert again (#321), and Save on the castle's
    # tile (81,86) again (docs/design/route-wor-falcon.md sections 2.2 and
    # 10).  wor_kohlingen below boots its checkpoint.
    # timeout=3600: the leg is shorter now (the basement and its relics are
    # the World of Balance's, #350); the bound is the old, longer capture's
    # (~41k frames, 10 battles) times three attempts, ~1500 s at ~80 frames/s.
    # Re-cut by checkpoint_drift.py --recut.  also: wor_figaro_sweep_town,
    # the party in South Figaro after its chests, gen_wor_passage_hunt's
    # boot (#488; the passage itself is the World of Balance's since #350).
    S("wor_figaro_sweep", gen="gen_wor_figaro_sweep", prev="wor_edgar",
      checkpoint="wor-edgar-v1", timeout=3600, also=["wor_figaro_sweep_town"]),

    # wor_figaro_sweep_town -> Duncan's house -> the passage: a branch beside
    # wor_figaro_sweep (#488).  The passage's pool (field group 65) walked
    # until every formation is won (wor-coverage.md section 11).  Nothing
    # boots it.
    S("wor_passage_hunt", gen="gen_wor_passage_hunt", prev="wor_figaro_sweep_town",
      timeout=3600),

    # wor-edgar-v1 -> its tile again: a branch beside wor_figaro_sweep
    # (#498).  The desert around the castle (world group 44: the Sand
    # Horse pair, the Sand Horse with two Maligas, the Maliga trio) walked
    # until every formation is won, EDGAR, SABIN and CELES.  Nothing boots it.
    S("wor_figaro_desert", gen="gen_wor_figaro_desert", prev="wor_edgar",
      checkpoint="wor-edgar-v1", timeout=3600),

    # wor-figaro-sweep-v1 -> the World of Ruin map outside Kohlingen: the Regal
    # Crown off the castle's basement 2 (#322), the engineer's ride to
    # Kohlingen, the walk to town (the castle's desert at its door), the
    # town's chests, SETZER at the inn, dressed from the bag and the town's
    # shops, and Save outside the town: the `wor-kohlingen-v1` checkpoint
    # (docs/design/route-wor-falcon.md section 11).
    # timeout=3600: an attempt ends at frame ~29.7k from the Continue (the
    # capture) and up to ~65k in the variation set's longest (K=12
    # encounters used up first); three ~30k attempts are ~90k frames,
    # ~1100 s at a loaded machine's ~80 frames/s.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_kohlingen", gen="gen_wor_kohlingen", prev="wor_figaro_sweep",
      checkpoint="wor-figaro-sweep-v1", timeout=3600),

    # wor-kohlingen-v1 -> Darill's Tomb's save point: the walk to the tomb,
    # the door SETZER opens, the switches and the turtles down through the
    # three basements and their chests, and Save on the save point in B3's
    # east room (map 300 (122,14)): the `wor-tomb-v1` checkpoint, the retry
    # point for the monster chest and Dullahan
    # (docs/design/route-wor-falcon.md section 12).
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_tomb", gen="gen_wor_tomb", prev="wor_kohlingen",
      checkpoint="wor-kohlingen-v1", timeout=3600),

    # wor-kohlingen-v1 -> its tile again: a branch beside wor_tomb (#488).
    # The ground round Kohlingen (world groups 45, 46 and 47), each walked
    # until every formation is won.  Nothing boots it.
    S("wor_kohlingen_plain", gen="gen_wor_kohlingen_plain", prev="wor_kohlingen",
      checkpoint="wor-kohlingen-v1", timeout=3600),

    # wor-kohlingen-v1 -> Darill's Tomb's B1: a branch beside wor_tomb
    # (#502).  The walk and the door as wor_tomb's, then B1's pool (field
    # group 149) walked until every formation is won (wor-coverage.md
    # section 11.9).  Nothing boots it.  also: wor_tomb_b1_hunt_b1, the
    # party on B1's stairs before the hunt.
    S("wor_tomb_b1_hunt", gen="gen_wor_tomb_b1_hunt", prev="wor_kohlingen",
      checkpoint="wor-kohlingen-v1", timeout=7200,
      also=["wor_tomb_b1_hunt_b1"]),

    # wor_tomb -> the frame a Zombie lands on a member in a battle in the
    # tomb's grave room (battle_zombiecure's fixture): paced until it
    # lands, at most 40 battles.
    S("tomb_zombie", gen="gen_tomb_zombie", prev="wor_tomb", timeout=3600),

    # wor-tomb-v1 -> the tomb's grave room: a branch beside wor_falcon
    # (#502).  B3's pool (group 151) by the save point and B2's (group 150)
    # below the grave, each walked until every formation is won
    # (wor-coverage.md section 11.9); the grave and the monster chest are
    # left to wor_falcon.  Nothing boots it.  also: wor_tomb_hunt_grave, the
    # party at the grave room's door before its hunt.
    S("wor_tomb_hunt", gen="gen_wor_tomb_hunt", prev="wor_tomb",
      checkpoint="wor-tomb-v1", timeout=7200, also=["wor_tomb_hunt_grave"]),

    # wor-tomb-v1 -> the World of Ruin map beside the landed Falcon: the
    # monster chest by the tomb's save point (the Presenter and the Whelk
    # Head), a Save, the gil's last digit moved off every member's level
    # (L? Pearl), Dullahan at the grave (event battle 85, a game over when
    # lost: the runner retries from the checkpoint), SETZER's flashback in
    # map 301, the Falcon's rising, a flight to world (25,160), the landing
    # and Save there: the `wor-falcon-v1` checkpoint
    # (docs/design/route-wor-falcon.md section 13).  Three more artifacts of
    # the one run: wor_chest (the party armed, below the monster chest,
    # before the press) and wor_grave (on the grave, before the press): the
    # chest and Dullahan labs' fixtures; and wor_flight (the pilot's first
    # control after the rising): field_flyto's fixture.  wor_terra below
    # boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_falcon", gen="gen_wor_falcon", prev="wor_tomb",
      checkpoint="wor-tomb-v1", timeout=3600,
      also=["wor_chest", "wor_grave", "wor_flight"]),

    # wor-falcon-v1 -> the World of Ruin map beside the Falcon parked outside
    # Mobliz: board, Palidor from the Solitary Island's beach, Mobliz, the
    # children and TERRA in the cellar, Phunbaba's first visit (event
    # battles 128, TERRA's scripted loss, and 129), Fenrir, Katarin's
    # flight, Phunbaba's return (130 and 131: TERRA joins), the party
    # regrouped in the Falcon's cabin, and Save beside it at (238,135): the
    # `wor-terra-v1` checkpoint (docs/design/route-wor-terra.md).  A cut.
    # wor_cyan below boots its checkpoint.
    # timeout=3600: an attempt ends at frame ~44k from the Continue (the
    # dev run `PASS (frame 43814)`); three are ~132k frames, ~1650 s at a
    # loaded machine's ~80 frames/s.  Re-cut by checkpoint_drift.py --recut.
    # also: phunbaba_entry, the second visit's battle (130) as it comes up
    # (battle_phunbaba, wt/v052-tg-wor1).
    S("wor_terra", gen="gen_wor_terra", prev="wor_falcon",
      checkpoint="wor-falcon-v1", timeout=3600, also=["phunbaba_entry", "phunbaba_field"]),

    # wor-terra-v1 -> Mt. Zozo's save point (179 (40,15)): Maranda's letters
    # (Lola, the reply by carrier pigeon), Zozo's Rust-Rid and rusted door,
    # Mt. Zozo's chests and CYAN joining on the cliff, down to the Falcon,
    # CYAN into the party in the cabin, Jidoor's item counter, Maranda's
    # armor counter and Lola again with CYAN, and back up to the save point:
    # the `wor-mtzozo-v1` checkpoint, the Storm Dragon's retry point
    # (docs/design/route-wor-cyan.md).  A cut.  Re-cut by
    # checkpoint_drift.py --recut.  also: wor_cyan_rustrid, the party by
    # Zozo's merchant after the Rust-Rid, gen_wor_zozo_hunt's boot (#488).
    S("wor_cyan", gen="gen_wor_cyan", prev="wor_terra",
      checkpoint="wor-terra-v1", timeout=5400, also=["wor_cyan_rustrid"]),

    # wor_cyan_rustrid -> Zozo's Tonic room: a branch beside wor_cyan
    # (#488).  The street's pool (field group 78) and the buildings' (group
    # 77), each walked until every formation is won (wor-coverage.md
    # section 11).  Nothing boots it.
    S("wor_zozo_hunt", gen="gen_wor_zozo_hunt", prev="wor_cyan_rustrid",
      timeout=3600, also=["wor_zozo_hunt_225"]),

    # wor_cyan_rustrid -> Zozo's rooftop room (226): a branch beside
    # wor_cyan (#502).  The World of Balance's climb to Dadaluma walked again
    # (the stair room's conveyor, the roofs' jump rows and z-loop beams) for
    # the four chests past it: the Thief Glove, the Fire Knuckle, the
    # RunningShoes and the X-Potion (wor-coverage.md section 11.9).  Nothing
    # boots it.  also: wor_zozo_north_u1, the party on the U1 roof (221
    # (30,43)) at the stair's top.
    S("wor_zozo_north", gen="gen_wor_zozo_north", prev="wor_cyan_rustrid",
      timeout=3600, also=["wor_zozo_north_u1"]),

    # wor-mtzozo-v1 -> the World of Ruin map beside the Falcon parked
    # outside Zozo (45,130): the Storm Dragon (event battle 133, a game over
    # when lost: the runner retries from the save point), the walk down,
    # and Save there: the `wor-cyan-v1` checkpoint
    # (docs/design/route-wor-cyan.md).  A cut.  wor_narshe below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: stormdrgn_entry, the Storm Dragon's battle as it comes up
    # (battle_stormdrgn, wt/v052-tg-wor2), and stormdrgn_field, the party on
    # the ledge before the touch (the race labs' boot).
    S("wor_storm", gen="gen_wor_storm", prev="wor_cyan",
      checkpoint="wor-mtzozo-v1", timeout=3600, also=["stormdrgn_entry", "stormdrgn_field"]),

    # wor-mtzozo-v1 -> Mt. Zozo's east cave: a branch beside wor_storm
    # (#502).  The caves' pool (field group 162) walked until every
    # formation is won (wor-coverage.md section 11.9).  Nothing boots it.
    # also: wor_mtzozo_hunt_cave, the party at the cave's door before the
    # hunt.
    S("wor_mtzozo_hunt", gen="gen_wor_mtzozo_hunt", prev="wor_cyan",
      checkpoint="wor-mtzozo-v1", timeout=7200, also=["wor_mtzozo_hunt_cave"]),

    # wor-cyan-v1 -> the cliffs above Narshe, map 34's save point (25,5):
    # Jidoor's weapon counter (a Partisan for MOG) and item counter, the
    # cabin (CYAN, TERRA and CELES; Ifrit to CYAN), Narshe, the elder's house
    # to the moogle cave, MOG joining into the empty seat, back through the
    # town and the mines to the cliffs: the `wor-narshe-cliffs-v1`
    # checkpoint, the retry point for the Ice Dragon, Tritoch and Umaro's
    # cave (docs/design/route-wor-narshe.md).  A cut.  Re-cut by
    # checkpoint_drift.py --recut.
    # also: icedragon_field, the party arriving on map 34 before the walk
    # past the Ice Dragon (the boot of the branch wor_icedragon below and of
    # the race labs, wt/v052-tg-wor2).
    S("wor_narshe", gen="gen_wor_narshe", prev="wor_storm",
      checkpoint="wor-cyan-v1", timeout=3600, also=["icedragon_field"]),

    # icedragon_field -> the Ice Dragon touched and fought: a branch beside
    # wor_narshe (wt/v052-tg-wor2).  The dragon wanders, so the line meets it
    # on gen_wor_narshe's walk or from gen_wor_tritoch's save point by the
    # draw; this leg captures its battle as it comes up whichever way the
    # line went (icedragon_entry, battle_icedragon's fixture).  Nothing on
    # the line boots it.
    S("wor_icedragon", gen="gen_wor_icedragon", prev="icedragon_field",
      timeout=3600, also=["icedragon_entry"]),

    # wor-narshe-cliffs-v1 -> the World of Ruin map beside the Falcon parked
    # south of Narshe (115,38): the Ice Dragon (event battle 132), Tritoch
    # (119), Umaro's cave, the carving (117: Terrato), UMARO's join, down
    # to the Falcon, the cabin (UMARO, MOG, TERRA and CELES; Terrato and
    # Tritoch onto wearers), and Save there: the `wor-narshe-v1` checkpoint
    # (docs/design/route-wor-narshe.md).  Each fight is a game over when
    # lost: the runner retries from the save point.  A cut.  wor_owzer
    # below boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_tritoch_cave, the party on the cave's landing (281), where
    # the branch wor_umaro_hunt below begins (#488); tritoch_entry and
    # umaro_entry, those two battles as they come up (battle_tritoch,
    # battle_umaroboss, wt/v052-tg-wor1), and tritoch_field and umaro_field,
    # the party a step or a press before each (the race labs' boots).
    S("wor_tritoch", gen="gen_wor_tritoch", prev="wor_narshe",
      checkpoint="wor-narshe-cliffs-v1", timeout=5400,
      also=["wor_tritoch_cave", "tritoch_entry", "umaro_entry", "tritoch_field", "umaro_field"]),

    # wor_tritoch_cave -> a branch (#488): Umaro's cave's two pools hunted
    # until each formation is won, the landing's (281) and the X-Ether's
    # pocket's (282) (docs/design/route-wor-narshe.md section 15).  Nothing
    # boots it: the main line walks through the cave without the hunts'
    # experience.  also: wor_umaro_hunt_pocket, the party in the pocket
    # before its hunt (the sweeps').
    S("wor_umaro_hunt", gen="gen_wor_umaro_hunt", prev="wor_tritoch_cave",
      timeout=5400, also=["wor_umaro_hunt_pocket"]),

    # wor_tritoch_cave -> a branch (#487): the Pugs' monster box (282
    # (13,34): three Pugs, L99), in the pocket below the drop the line's
    # walk does not enter.  Nothing boots it.
    S("wor_umaro_box", gen="gen_wor_umaro_box", prev="wor_tritoch_cave",
      timeout=5400),

    # wor-narshe-v1 -> Owzer's basement, map 207's save point (87,41): the
    # cabin (CYAN, TERRA and CELES), the Falcon to Jidoor, the item counter,
    # the auction (up to 16 visits for Golem and ZoneSeek), Owzer's hall
    # (the switch, the two paintings), the basement's turning doors, the
    # painting warp, Still Life: the `wor-owzer-v1` checkpoint, the retry
    # point for Chadarnook (docs/design/route-wor-thamasa.md).  A cut.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_owzer", gen="gen_wor_owzer", prev="wor_tritoch",
      checkpoint="wor-narshe-v1", timeout=5400),

    # wor-owzer-v1 -> the World of Ruin map beside the Falcon at the
    # Fanatics' Tower (160,127): Chadarnook (event battle 86, a game over when
    # lost: the runner retries from the save point), Starlet and RELM, the
    # tower's foot (STRAGO), the cabin (TERRA, CELES, RELM and STRAGO), the
    # grind north-west of Jidoor, Thamasa's item counter, and Save there: the
    # `wor-tower-v1` checkpoint (docs/design/route-wor-thamasa.md).  A cut.
    # wor_tower below boots its checkpoint.  Re-cut by checkpoint_drift.py
    # --recut.
    # also: chadarnook_entry, Chadarnook's battle as it comes up
    # (battle_chadarnook, wt/v052-tg-wor1).
    S("wor_relm", gen="gen_wor_relm", prev="wor_owzer",
      checkpoint="wor-owzer-v1", timeout=7200, also=["chadarnook_entry", "chadarnook_field"]),

    # wor-tower-v1 -> the World of Ruin map beside the Falcon at the
    # Fanatics' Tower (160,127): the climb (magic-only; the randoms fought
    # for no XP), each floor's side room, the Holy Dragon (event battle
    # 139), the Gem Box, MagiMaster (event battle 145, a game over when
    # lost: the runner retries from the save), the walk down and Save
    # there: the `wor-thamasa-v1` checkpoint
    # (docs/design/route-wor-thamasa.md).  A cut.  wor_phoenix below boots
    # its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_tower_magimaster, the party at the top before MagiMaster's
    # tile, dressed for him (battle_magimaster, wt/v058-bosses).
    S("wor_tower", gen="gen_wor_tower", prev="wor_relm",
      checkpoint="wor-tower-v1", timeout=7200, also=["wor_tower_magimaster"]),

    # wor-thamasa-v1 -> the Phoenix Cave's save point, map 315 (37,28):
    # Thamasa's inn and item counter, the Falcon to the cave (Doom Gaze may
    # meet it in the air), the party menu's two groups, the gates, the
    # rocks, the passage north, the lava, and Save there with the party
    # split in two: the `wor-phoenix-v1` checkpoint, the retry point for the
    # Red Dragon (docs/design/split-party.md).  A cut.  Re-cut by
    # checkpoint_drift.py --recut.
    S("wor_phoenix", gen="gen_wor_phoenix", prev="wor_tower",
      checkpoint="wor-thamasa-v1", timeout=7200),

    # wor-phoenix-v1 -> the World of Ruin map outside Kohlingen (40,45):
    # the bridge, the Red Dragon (event battle 138, a game over when lost:
    # the runner retries from the save point), the jump plate, the last
    # bridge, LOCKE and the scene that ends in Kohlingen, the regroup in the
    # Falcon's cabin, Kohlingen's inn and counters, and Save there: the
    # `wor-locke-v1` checkpoint (docs/design/route-wor-locke.md).  A cut.
    # wor_ragnarok below boots its checkpoint.  Re-cut by
    # checkpoint_drift.py --recut.
    # also: reddragon_entry, the Red Dragon's battle as it comes up
    # (battle_reddragon, wt/v052-tg-wor2), and reddragon_field, party 2 at
    # the bridge's south end before the walk to it (the race labs' boot).
    S("wor_locke", gen="gen_wor_locke", prev="wor_phoenix",
      checkpoint="wor-phoenix-v1", timeout=7200, also=["reddragon_entry", "reddragon_field"]),

    # wor-locke-v1 -> the World of Ruin map beside the Falcon parked south
    # of Narshe (115,38): the Falcon to Narshe, LOCKE's six locks, the
    # elder's treasure room, the weapon shop's back room (Ragnarok, taken
    # as the stone), the relic shop, the Cursed Shld, the item counter, the
    # gear counters and the inn, and Save there: the `wor-ragnarok-v1`
    # checkpoint (docs/design/route-wor-narshe.md section 12).  A cut.
    # wor_veldt below boots its checkpoint.  Re-cut by checkpoint_drift.py
    # --recut.
    S("wor_ragnarok", gen="gen_wor_ragnarok", prev="wor_locke",
      checkpoint="wor-locke-v1", timeout=5400),

    # wor-ragnarok-v1 -> the Veldt cave's save point, map 353 (57,44): the
    # Falcon's cabin (TERRA, CELES, RELM), the Veldt until GAU joins after a
    # battle, the cave's dog, its three chests and its wall, and Save there:
    # the `wor-veldt-cave-v1` checkpoint, the retry point for the SrBehemoth
    # (docs/design/route-wor-gau.md).  A cut.  wor_gau below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_veldt", gen="gen_wor_veldt", prev="wor_ragnarok",
      checkpoint="wor-ragnarok-v1", timeout=7200),

    # wor-veldt-cave-v1 -> the World of Ruin map on the Falcon's tile by
    # Duncan's house (139,21): the dog's master and the SrBehemoth (event
    # battle 82, a game over when lost: the runner retries from the save
    # point), SHADOW carried to Thamasa, Strago's house (the Memento Ring),
    # the item counter, the town's edge (SHADOW leaves for the Colosseum),
    # the cabin (SABIN, GAU, TERRA, CELES), the father's house, Duncan's
    # house (Bum Rush), and Save there: the `wor-gau-v1` checkpoint
    # (docs/design/route-wor-gau.md).  A cut.  wor_belly below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_gau", gen="gen_wor_gau", prev="wor_veldt",
      checkpoint="wor-veldt-cave-v1", timeout=5400),

    # wor-gau-v1 -> the Zone Eater's belly's save point, map 279 (24,4): the
    # Falcon's cabin (TERRA, CELES, RELM, STRAGO), Triangle Island, where the
    # Zone Eater engulfs a party that lets it, the hunt on its landing until
    # the belly's pool has dealt and the party won each formation (#486), the
    # belly's bridge (its conductors watched, its jumps pressed) and its five
    # chests (a conductor's touch on purpose for the shaft's two) and Save
    # there: the `wor-belly-v1` checkpoint, the retry point for the crushing
    # room (docs/design/route-wor-gogo.md).  A cut.  wor_gogo below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_belly_in, the party on the landing just engulfed, before the
    # hunt (#486: the hunt's sweeps).
    S("wor_belly", gen="gen_wor_belly", prev="wor_gau",
      checkpoint="wor-gau-v1", timeout=7200, also=["wor_belly_in"]),

    # wor-belly-v1 -> the World of Ruin map on the Falcon's tile by Thamasa
    # (250,229): the crushing room on its clock and its three chests, the
    # west half's plate and chest, the hunt in GOGO's room until its pool has
    # dealt and the party won each formation (#486), GOGO, a Warp Stone out,
    # the cabin (STRAGO, RELM, GOGO, TERRA), GOGO's commands, Thamasa's item
    # counter and Gungho's door (Ebot's Rock open), and Save there: the
    # `wor-gogo-v1` checkpoint (docs/design/route-wor-gogo.md).  A cut.
    # wor_ebot below boots its checkpoint.  Re-cut by checkpoint_drift.py
    # --recut.
    # also: wor_gogo_278, the party in GOGO's room before the hunt (#486: the
    # hunt's sweeps).
    S("wor_gogo", gen="gen_wor_gogo", prev="wor_belly",
      checkpoint="wor-belly-v1", timeout=7200, also=["wor_gogo_278"]),

    # wor-gogo-v1 -> the World of Ruin map on the Falcon's tile by Thamasa
    # (250,231, where Hidon's scene parks it): Ebot's Rock, its holes and
    # coral, the hungry chest, Hidon (event battle 94, a game over when lost:
    # the runner retries from the leg's boot), Strago's house, Thamasa's item
    # counter, and Save there: the `wor-ebot-v1` checkpoint
    # (docs/design/route-wor-gogo.md).  A cut.  wor_opera below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_ebot_hub and wor_ebot_rooms, the party at the rock's mouth
    # (405) and on its first landing in the rooms (404), where the branches
    # wor_ebot_hunt and wor_ebot_rooms_hunt below begin (#488).
    S("wor_ebot", gen="gen_wor_ebot", prev="wor_gogo",
      checkpoint="wor-gogo-v1", timeout=7200,
      also=["wor_ebot_hub", "wor_ebot_rooms"]),

    # wor_ebot_hub, wor_ebot_rooms -> branches (#488): Ebot's Rock's two
    # pools hunted until each formation is won (docs/design/route-wor-gogo.md
    # section 11).  Nothing boots them.
    S("wor_ebot_hunt", gen="gen_wor_ebot_hunt", prev="wor_ebot_hub",
      timeout=7200),
    S("wor_ebot_rooms_hunt", gen="gen_wor_ebot_rooms_hunt",
      prev="wor_ebot_rooms", timeout=7200),

    # wor-gogo-v1 -> the World of Ruin map on the Falcon's tile by Thamasa
    # (250,229) again: a branch beside wor_ebot (#484).  Thamasa's item
    # counter when the bag is under its band, then the plain around Thamasa
    # on foot until each of its four formations (world groups 55 and 56) is
    # won (docs/design/route-wor-gogo.md section 9).  Nothing boots it.
    S("wor_thamasa_plain", gen="gen_wor_thamasa_plain", prev="wor_gogo",
      checkpoint="wor-gogo-v1"),

    # wor-gogo-v1 -> the World of Ruin map on the Falcon's tile by Thamasa
    # (250,229) again: a branch beside wor_ebot (#552).  Leo's grave without
    # GOGO (vanilla's line), then with him: the reveal, the grave's line
    # again, and a save on the world map (docs/design/leo-reveal.md).
    # Nothing boots it; the suites menu_leo, battle_leoshock, save_leo,
    # field_leoride and field_leostage boot its states.
    # also: wor_leo_pre, the party with GOGO leading in Thamasa's street
    # before the grave (the suites' state before the reveal), and the other
    # party shapes there: GOGO second, third, fourth, and a party of two.
    S("wor_leo", gen="gen_wor_leo", prev="wor_gogo",
      checkpoint="wor-gogo-v1", timeout=7200,
      also=["wor_leo_pre", "wor_leo_pre_slot2", "wor_leo_pre_slot3",
            "wor_leo_pre_slot4", "wor_leo_pre_two"]),

    # wor-ebot-v1 -> the World of Ruin map on the Falcon's tile by the Opera
    # House (30,182): the cabin (CELES, RELM, GOGO, STRAGO), the catwalk, the
    # stage master, the switch and the Dirt Dragon (event battle 134), the
    # hunt for Doom Gaze until it falls (Bahamut), and Save there: the
    # `wor-opera-v1` checkpoint (docs/design/route-wor-gogo.md).  A cut.
    # wor_dream below boots its checkpoint.  Re-cut by checkpoint_drift.py
    # --recut.
    # also: wor_opera_switch, the party at the catwalk's switch before the
    # Dirt Dragon (battle_mimicdriver's fixture).
    S("wor_opera", gen="gen_wor_opera", prev="wor_ebot",
      checkpoint="wor-ebot-v1", timeout=7200, also=["wor_opera_switch"]),

    # wor-opera-v1 -> the save point in CYAN's dream, the dream's Doma (map
    # 126 (8,8)): the cabin (CYAN, CELES, RELM, TERRA), Doma Castle's bed, the
    # dreamscape (TERRA alone until the stooges run), the three Dream Stooges
    # (event battle 90), the dream's train (its cars' lump, doors, levers and
    # panel), the cave below its engine in Magitek armor, and Save there: the
    # `wor-dream-v1` checkpoint, the boot for Wrexsoul
    # (docs/design/route-wor-dreams.md).  A cut.  wor_doma below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_dream_scape and wor_dream_cave, the party in the dreamscape
    # (317) and in the cave below the engine (319), where the branches
    # wor_dream_hunt and wor_dream_cave_hunt below begin (#488).
    S("wor_dream", gen="gen_wor_dream", prev="wor_opera",
      checkpoint="wor-opera-v1", timeout=7200,
      also=["wor_dream_scape", "wor_dream_cave"]),

    # wor_dream_scape, wor_dream_cave, wor-dream-v1 -> branches (#488): the
    # dream's three pools hunted until each formation is won, the
    # dreamscape's, the cave's (in Magitek armor) and the dream's Doma's
    # beside its save point (docs/design/route-wor-dreams.md section 10).
    # Nothing boots them.
    S("wor_dream_hunt", gen="gen_wor_dream_hunt", prev="wor_dream_scape",
      timeout=7200),
    S("wor_dream_cave_hunt", gen="gen_wor_dream_cave_hunt",
      prev="wor_dream_cave", timeout=7200),
    S("wor_doma_hunt", gen="gen_wor_doma_hunt", prev="wor_dream",
      checkpoint="wor-dream-v1", timeout=7200),

    # wor-dream-v1 -> the World of Ruin map on the Falcon's tile by Doma
    # (170,75): the dream's throne and Wrexsoul (event battle 92, a game over
    # when lost: the runner retries from the leg's boot), the wake in the
    # King's room (CYAN back, every SwdTech), the Magicite Alexandr and its
    # stone on CYAN, and Save there: the `wor-doma-v1` checkpoint
    # (docs/design/route-wor-dreams.md).  A cut.  wor_ancient below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_doma_throne, the party below the dream's throne before
    # Wrexsoul (battle_zinger's fixture).
    S("wor_doma", gen="gen_wor_doma", prev="wor_dream",
      checkpoint="wor-dream-v1", timeout=7200, also=["wor_doma_throne"]),

    # wor-doma-v1 -> the World of Ruin map on the Falcon's tile by Figaro
    # Castle on the Kohlingen side (49,58): the engineer's ride stopped under
    # the stratum, the cave to the Ancient Castle, its flashback, Odin, the
    # queen's statue (Raiden), the Blue Dragon (event battle 137, a game over
    # when lost), the castle's two rides back, and Save there: the
    # `wor-ancient-v1` checkpoint, the next arc's boot
    # (docs/design/route-wor-dreams.md).  A cut.  wor_colosseum below boots
    # its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_ancient_dragon, the party on the queen's floor before the
    # Blue Dragon (the dragon's labs).
    # also: wor_ancient_yard, the party in the courtyard (407) after the
    # flashback, where the branch wor_ancient_hunt below begins (#488).
    S("wor_ancient", gen="gen_wor_ancient", prev="wor_doma",
      checkpoint="wor-doma-v1", timeout=7200,
      also=["wor_ancient_dragon", "wor_ancient_yard"]),

    # wor_ancient_yard -> a branch (#488): the Ancient Castle's two pools
    # hunted until each formation is won, the courtyard's (407) and the
    # castle's (406) (docs/design/route-wor-dreams.md section 10).  Nothing
    # boots it.  also: wor_ancient_hunt_hall, the party below Odin's statue
    # before the castle's hunt (the sweeps').
    S("wor_ancient_hunt", gen="gen_wor_ancient_hunt", prev="wor_ancient_yard",
      timeout=7200, also=["wor_ancient_hunt_hall"]),

    # wor_ancient_yard -> a branch (#487): the Ancient Castle's two monster
    # boxes, the castle's KatanaSoul (406 (10,17)) and the cave's Master Pug
    # (401 (58,43)), each after care to full.  Nothing boots it.
    S("wor_ancient_boxes", gen="gen_wor_ancient_boxes", prev="wor_ancient_yard",
      timeout=7200),

    # wor-ancient-v1 -> the World of Ruin map on the Falcon's tile by Maranda
    # (69,183): Kohlingen's counter, the Colosseum (map 413): the Striker
    # wagered against SHADOW himself, who joins ($02F3), and the wagers that
    # trade the bag's gear up; the cabin (SHADOW, CELES, CYAN, TERRA), the gear
    # and relic care, Maranda's weapon counter (SHADOW's skeans and edges) and
    # gear stop, the grind plains (Doma's plain and the forest by the Opera
    # House, until their six formations no leg had fought are won: #483),
    # Kohlingen's counter again, and Save there: the `wor-colosseum-v1`
    # checkpoint, the next arc's boot
    # (docs/design/route-wor-colosseum.md).  A cut.  wor_dino below boots
    # its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # also: wor_colosseum_in, the party inside the Colosseum before the
    # guard (the wagers' labs and battle_colosseum's fixture);
    # wor_colosseum_plains, the party on the plain by Maranda before the grind
    # plains (#483: the plains' labs and sweeps).
    S("wor_colosseum", gen="gen_wor_colosseum", prev="wor_ancient",
      checkpoint="wor-ancient-v1", timeout=7200,
      also=["wor_colosseum_in", "wor_colosseum_plains"]),

    # wor-colosseum-v1 -> the World of Ruin map on the Falcon's tile by the
    # dinosaur forest north of Gau's father's house (195,46): Kohlingen's
    # counter, the forest (world group 54: Tyranosaur, two Tyranosaurs,
    # Brachosaur) fought until the four stand at Kefka's Tower's target
    # level, the first of the two grinds before the tower, and Save there:
    # the `wor-dino-v1` checkpoint (docs/design/route-wor-side-trips.md).  A
    # cut.  wor_desert below boots its checkpoint.  Re-cut by
    # checkpoint_drift.py --recut.
    S("wor_dino", gen="gen_wor_dino", prev="wor_colosseum",
      checkpoint="wor-colosseum-v1", timeout=7200),

    # wor-dino-v1 -> the World of Ruin map on the Falcon's tile by Maranda
    # again (69,183), where the line left it: the Cactrot desert seven steps
    # south (world group 111: Hoover, Cactrot), fought a while, and Save
    # there: the `wor-desert-v1` checkpoint, Kefka's Tower's boot
    # (docs/design/route-wor-side-trips.md).  A cut.  wor_kt_factory below
    # boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_desert", gen="gen_wor_desert", prev="wor_dino",
      checkpoint="wor-dino-v1", timeout=7200),

    # wor-desert-v1 -> Kefka's Tower, the factory's save point, map 410
    # (37,17): the Falcon to the tower, the party menu's three groups, each
    # party dressed, party 3 down the east side, through 339 into the
    # factory, over the hop into its hall, and Save there beside Inferno
    # with the three parties in the tower: the `wor-kt-factory-v1`
    # checkpoint, Inferno's retry point
    # (docs/design/route-wor-kefka-tower.md).  A cut.  wor_kt_inferno below
    # boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_factory", gen="gen_wor_kt_factory", prev="wor_desert",
      checkpoint="wor-desert-v1", timeout=7200),

    # wor-kt-factory-v1 -> the factory's save point again, map 410 (37,17):
    # Inferno (event battle 114; a game over when lost: the runner retries
    # from the save), and Save there: the `wor-kt-inferno-v1` checkpoint
    # (docs/design/route-wor-kefka-tower.md).  A cut.  wor_kt_atma below
    # boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_inferno", gen="gen_wor_kt_inferno", prev="wor_kt_factory",
      checkpoint="wor-kt-factory-v1", timeout=7200),

    # wor-kt-inferno-v1 -> the save point behind Atma, map 331 (76,51):
    # party 2 north through 338, Atma (event battle 112), and Save there:
    # the `wor-kt-atma-v1` checkpoint (docs/design/route-wor-kefka-tower.md).
    # A cut.  wor_kt_guardian below boots its checkpoint.  Re-cut by
    # checkpoint_drift.py --recut.
    # atma_entry: its second artifact, party 2 two tiles below Atma before
    # the talk -- battle_atma's fixture.
    S("wor_kt_atma", gen="gen_wor_kt_atma", prev="wor_kt_inferno",
      checkpoint="wor-kt-inferno-v1", also=["atma_entry"], timeout=7200),

    # wor-kt-inferno-v1 -> 296, a branch beside wor_kt_atma: party 3 out of
    # the factory's hall to its west column, round by 334's east side to
    # 339's foot and the dead end 296, and the two chests there (the Nutkin
    # Suit, the Gauntlet) that the middle path leaves
    # (docs/design/route-wor-kefka-tower.md section 5).  Nothing boots it.
    S("wor_kt_gauntlet", gen="gen_wor_kt_gauntlet", prev="wor_kt_inferno",
      checkpoint="wor-kt-inferno-v1"),

    # wor-kt-atma-v1 -> Guardian's save point, map 291 (12,12): party 3 to
    # the Skull Dragon and the east plate, party 2 to the Gold Dragon and the
    # west plate, party 1's lane to the chamber, the weights and the
    # chamber's plates, Guardian (event battle 140), and Save there with the
    # parties spread through the tower: the `wor-kt-guardian-v1` checkpoint
    # (docs/design/route-wor-kefka-tower.md).  A cut.  wor_kt_doom below
    # boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    # golddrgn_entry: its second artifact, party 2 two tiles below the Gold
    # Dragon before the talk -- battle_golddrgn's fixture.  skulldrgn_entry:
    # party 3 two tiles below the Skull Dragon (battle_skulldrgn,
    # wt/v058-bosses2).
    S("wor_kt_guardian", gen="gen_wor_kt_guardian", prev="wor_kt_atma",
      checkpoint="wor-kt-atma-v1", also=["golddrgn_entry", "skulldrgn_entry"], timeout=7200),

    # wor-kt-guardian-v1 -> Doom's save point, map 355 (64,11): party 2
    # opens the cell doors (337 (8,6)) and stays there; party 3 down the west
    # lane, its bench levelled below Doom, dressed against his ice, Doom
    # (event battle 98), and Save there: the `wor-kt-doom-v1` checkpoint
    # (docs/design/route-wor-kefka-tower.md).  A cut.  wor_kt_poltergeist
    # below boots its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_doom", gen="gen_wor_kt_doom", prev="wor_kt_guardian",
      checkpoint="wor-kt-guardian-v1", timeout=7200),

    # wor-kt-doom-v1 -> 412's save point (82,47): party 2 from 337 (8,6)
    # north through the chamber to 334's north (the Ribbon), its bench
    # levelled on that floor, dressed against the statue's fire and Wall
    # Rings on two members, the Poltergeist (event battle 100), the Ribbon
    # into the bag for party 1, and Save on 412's save point: the
    # `wor-kt-poltergeist-v1` checkpoint (docs/design/route-wor-kefka-
    # tower.md).  A cut.  wor_kt_goddess below boots its checkpoint.
    # Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_poltergeist", gen="gen_wor_kt_poltergeist", prev="wor_kt_doom",
      checkpoint="wor-kt-doom-v1", timeout=7200),

    # wor-kt-poltergeist-v1 -> the Goddess's save point, map 354 (12,31):
    # party 1 puts on party 2's Ribbon, goes down the east lane, its bench
    # levelled there, dressed against her bolts, the Goddess (event battle
    # 99), and Save there: the `wor-kt-goddess-v1` checkpoint (docs/design/
    # route-wor-kefka-tower.md).  A cut.  wor_kt_plates below boots its
    # checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_goddess", gen="gen_wor_kt_goddess", prev="wor_kt_poltergeist",
      checkpoint="wor-kt-poltergeist-v1", timeout=7200),

    # wor-kt-goddess-v1 -> 412's save point (82,47) again: party 1 onto
    # 411's right plate, party 3 onto its left, and party 2 Saves on 412's
    # save point: the `wor-kt-plates-v1` checkpoint, Kefka's boot
    # (docs/design/route-wor-kefka-tower.md).  A cut.  wor_kefka below boots
    # its checkpoint.  Re-cut by checkpoint_drift.py --recut.
    S("wor_kt_plates", gen="gen_wor_kt_plates", prev="wor_kt_goddess",
      checkpoint="wor-kt-goddess-v1", timeout=7200),

    # wor-kt-plates-v1 -> The End: each party's care, party 2 onto 411's
    # middle plate (FinalBattle), the order menu's twelve, Kefka's battle
    # (event battle 101: the three tiers and Kefka; a game over when lost:
    # the runner retries from the save), the ending and the staff roll, to
    # "The End" (#274; docs/design/route-wor-the-end.md).  The line's end:
    # no save point follows, so its last state is this savestate.
    # kefka_tier: its second artifact, the battle as Kefka's formation (514)
    # begins, the party as the three tiers left it -- battle_goner's fixture.
    S("wor_kefka", gen="gen_wor_kefka", prev="wor_kt_plates",
      checkpoint="wor-kt-plates-v1", also=["kefka_tier"], timeout=7200,
      end=True),

]

# Tracked checkpoints the release gate does not check, each with its reason.
# Only a checkpoint nothing boots -- no state above, no suite in
# configure.py's TEST_ENV -- may stand here; savestate_ninja.py --coverage
# refuses a booted one, and any tracked checkpoint that is neither captured
# by a run on the graph nor named here.  Empty since #356: the five that stood here
# (vector-escape-v1 and the four reseal_seeds.sh seeds) were booted by
# nothing and went with their cutters.
NOT_GATED = {}
