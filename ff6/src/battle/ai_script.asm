; ------------------------------------------------------------------------------

.segment "ai_script"

; ------------------------------------------------------------------------------

.scope AIScript
        ARRAY_LENGTH = 384
        Start := AIScript
.endscope

; OT6 (#561): the "ai_script" segment loads in bank $f1 (ff6-en.cfg), with a
; larger block, so that boss scripts can grow: vanilla's block at cf/8700 was
; $3950 bytes with under ten free.  Every read of the table and of the block
; is long-addressed (`lda f:AIScriptPtrs,x`, `lda f:AIScript,x`) and the
; table holds offsets from AIScript, so nothing else changes; cf/8400-cf/c04f
; is fill, and the segment after it (monster_text) is pinned where it was.
; The block must end below $8000: an offset's high bit is the "no counter
; script" test (`lda $3269,x / bmi`, CheckRetal and Ot6RetalStory).
OT6_AI_BLOCK = $6000
.assert OT6_AI_BLOCK <= $8000, error, "an AI script offset must stay below $8000 (the no-counter-script test)"

; cf/8400 (vanilla); f1/0000 (OT6)
AIScriptPtrs:
        ptr_tbl AIScript

; ------------------------------------------------------------------------------

; cf/8700 (vanilla); f1/0300 (OT6)
AIScript:

.if LANG_EN
        fixed_block OT6_AI_BLOCK
.else
        fixed_block $4100
.endif

; ------------------------------------------------------------------------------

; guard
AIScript::_0:
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; lobo
AIScript::_25:
        if_level_greater RAND_CHAR, 7
                attack BATTLE, SPECIAL, NOTHING
                attack SPECIAL, NOTHING, NOTHING
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; vomammoth
AIScript::_27:
        if_level_greater RAND_CHAR, 5
                set_target ALL_CHARS
                attack BLIZZARD
                wait
                attack BATTLE, NOTHING, SPECIAL
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; were-rat
AIScript::_19:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; vaporite
AIScript::_70:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; repo man
AIScript::_77:
        attack BATTLE, BATTLE, SPECIAL
        wait
        end

        if_hit
                set_target SELF
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; marshal
; OT6 (#561, wt/v051-tg-wob1; docs/design/bosses-wob.md block 2): his telegraph,
; while a Lobo stands.  His rotation's second turn arms it (monster switch 0);
; the next says "Strike as one!", glows and marks it announced (switch 1), and
; the turn after it fills both Lobos' gauges (they come in with him; a dead
; Lobo's fill does nothing) and strikes twice.  A break in between clears both
; switches: the rotation starts over from its first turn.  Alone, he does not
; announce: vanilla's alone block (`attack BATTLE, SPECIAL, SPECIAL`), first,
; drops an armed fuse not yet announced; an announced one fires whatever
; stands (switch 1 shuts the alone block), so no other block can take the
; move's turn (ot6_fuse.asm, the idiom; bosses-wor.md 1.4).  Everything else
; is vanilla's, but for the arming switch.  His rotation's last two turns
; (Net/Net/Battle, Battle) no longer come: the fuse's end_if starts the
; script over.
AIScript::_100:
        if_num_monsters 1
        if_monster_switch_clr 1         ; ot6: not once he has announced
                clr_monster_switch 0    ; ot6: alone he does not announce
                attack BATTLE, SPECIAL, SPECIAL
                end_if
        if_monster_switch_set 0
                dlg $8f
; Strike as one!
                short_glow MONSTER_3
                set_monster_switch 1    ; announced: the move comes
                wait
Ot6FuseMarshal:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the move
                clr_monster_switch 1
                fill_atb MONSTER_SLOT_1 ; the Lobos come in with him
                fill_atb MONSTER_SLOT_2
                attack BATTLE
                attack BATTLE
                end_if
        set_target RAND_CHAR
        attack BATTLE, NET, BATTLE
        wait
        attack BATTLE
        set_monster_switch 0    ; ot6: arms the fuse block (above)
        wait
        attack NET, NET, BATTLE
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; leafer
AIScript::_23:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; dark wind
AIScript::_40:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; sand ray
AIScript::_92:
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; areneid
AIScript::_93:
        if_level_greater TERRA, 7
                attack BATTLE, SPECIAL, NOTHING
                wait
                attack BATTLE
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; hornet
AIScript::_46:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; crawly
AIScript::_98:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack SPECIAL, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; bleary
AIScript::_99:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; rhodox
AIScript::_18:
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; rhinotaur
AIScript::_21:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_cmd MAGIC
                attack MEGA_VOLT, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; greasemonk
AIScript::_168:
        if_num_monsters 1
                attack BATTLE, SPECIAL, SPECIAL
                end_if
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; brawler
AIScript::_11:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; trilium
AIScript::_50:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; tusker
AIScript::_122:
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; cirpius
AIScript::_134:
        if_num_monsters 1
                attack BATTLE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; pterodon
AIScript::_34:
        if_battle_var_greater 0, 3
                set_battle_var 0, 0
                set_target BANON
                attack BATTLE, BATTLE, NOTHING
                end_if
        attack BATTLE
        add_battle_var 0, 1
        wait
        attack BATTLE, BATTLE, SPECIAL
        add_battle_var 0, 1
        wait
        attack BATTLE, BATTLE, FIRE_BALL
        add_battle_var 0, 1
        end

        end_retal

; ------------------------------------------------------------------------------

; nautiloid
AIScript::_56:
        if_battle_var_greater 0, 3
                set_battle_var 0, 0
                set_target BANON
                attack BATTLE
                end_if
        attack BATTLE, BATTLE, SPECIAL
        add_battle_var 0, 1
        end

        end_retal

; ------------------------------------------------------------------------------

; exocite
AIScript::_57:
        if_battle_var_greater 0, 3
                set_battle_var 0, 0
                set_target BANON
                attack BATTLE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        add_battle_var 0, 1
        end

        end_retal

; ------------------------------------------------------------------------------

; heavyarmor
AIScript::_159:
        if_battle_switch_clr 0, 0
        if_target_valid CELES
                set_battle_switch 0, 0
                set_target SELF
                attack TEKBARRIER
                end_if
        if_num_chars 4
                attack BATTLE, TEK_LASER, SPECIAL
                wait
                attack BATTLE, BATTLE, MISSILE
                end_if
        attack BATTLE
        wait
        attack BATTLE, TEK_LASER, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; commander
AIScript::_17:
        if_num_monsters 1
                attack SPECIAL
                attack BATTLE, BATTLE, NOTHING
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; vector pup
AIScript::_113:
        if_num_monsters 1
                set_target SELF
                attack ESCAPE
                end_if
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; trilobiter
AIScript::_54:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; primordite
AIScript::_148:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; gold bear
AIScript::_245:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; dark side
AIScript::_96:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; spectre
AIScript::_182:
        attack SPECIAL, SPECIAL, NOTHING
        wait
        attack FIRE, ICE, BOLT
        wait
        attack SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; rinn
AIScript::_207:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; 1st class
AIScript::_239:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; wild rat
AIScript::_244:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; stray cat
AIScript::_24:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; beakor
AIScript::_41:
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack BATTLE, NOTHING, NOTHING
                end_if
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; crasshoppr
AIScript::_47:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; rhobite
AIScript::_118:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; soldier
AIScript::_1:
        attack BATTLE
        end

        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; templar
AIScript::_2:
        attack BATTLE
        end

        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; doberman
AIScript::_26:
        if_num_monsters 1
                set_target SELF
                attack ESCAPE
                end_if
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; m-tekarmor
AIScript::_66:
        attack SPECIAL, SPECIAL, TEK_LASER
        end

        if_battle_switch_set 12, 1
        if_cmd MAGIC
        if_battle_switch_clr 9, 1
                toggle_battle_switch 9, 1
                battle_event $06
                end_retal

; ------------------------------------------------------------------------------

; telstar
; OT6 (bosses-wob.md block 7, wt/v051-tg-wob2): its alarm is its telegraph.  Each of vanilla's three calls for
; backup (the monster timer at 25, 80 and 200) is announced on the turn its clock comes due -- "It radios in!"
; (battle dialogue $98) and a glow -- and the wave arrives on Telstar's next turn, with vanilla's own "Alarm's
; ringing!" and sound.  A break between the two cancels the call: the clock restarts (Ot6FuseTbl), so that wave
; is earned again from zero.  The three blocks are vanilla's in reverse order (25 first): an earlier call's block
; is then always spent by the time a later one announces, so no earlier block can take the turn an announced
; wave is due (battle_fuse's HAND); vanilla checked 200 first, which differs only when two calls come due on one
; turn (the smaller wave now comes first).  Each block's switch and the third's clock reset come before the wave
; (ot6_fuse.asm, the idiom).  Everything below the calls is vanilla's.
AIScript::_68:
        if_monster_timer 25
        if_battle_switch_clr 0, 2
                dlg $98
; It radios in!
                short_glow MONSTER_1
                wait
Ot6FuseTelstar1:                ; the fuse is lit here (Ot6FuseTbl's row)
                set_battle_switch 0, 2
                sfx 48, 241
                dlg $44
; Alarm’s ringing!
                restore_monsters {MONSTER_3, MONSTER_4}, SIDE
                end_if
        if_monster_timer 80
        if_battle_switch_clr 0, 1
                dlg $98
; It radios in!
                short_glow MONSTER_1
                wait
Ot6FuseTelstar2:                ; the fuse is lit here (Ot6FuseTbl's row)
                set_battle_switch 0, 1
                sfx 48, 241
                dlg $44
; Alarm’s ringing!
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5}, SIDE
                end_if
        if_monster_timer 200
        if_battle_switch_clr 0, 0
                dlg $98
; It radios in!
                short_glow MONSTER_1
                wait
Ot6FuseTelstar3:                ; the fuse is lit here (Ot6FuseTbl's row)
                set_battle_switch 0, 0
                reset_monster_timer
                sfx 48, 241
                dlg $44
; Alarm’s ringing!
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5, MONSTER_6}, SIDE
                end_if
        if_battle_var_greater 3, 3
                attack DISCHORD
                set_battle_var 3, 0
                end_if
        attack BATTLE, BATTLE, SCHILLER
        wait
        attack BATTLE, SPECIAL, TEK_LASER
        wait
        attack BATTLE, BATTLE, MISSILE
        wait
        add_battle_var 3, 1
        end

        if_cmd BLITZ
                attack MEGAZERK
                end_retal

; ------------------------------------------------------------------------------

; ghost
AIScript::_90:
        attack FIRE, FIRE, NOTHING
        wait
        attack BATTLE, SPECIAL, FIRE_WALL
        end

        end_retal

; ------------------------------------------------------------------------------

; poplium
AIScript::_162:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; hazer
AIScript::_8:
        attack DRAIN, NOTHING, NOTHING
        wait
        attack SPECIAL, DRAIN, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; whisper
AIScript::_14:
        set_target RAND_CHAR
        attack DEMI, BATTLE, NOTHING
        wait
        attack BATTLE, DEMI, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; over-mind
AIScript::_15:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        wait
        attack DREAD, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; bomb
AIScript::_79:
        attack BLAZE, NOTHING, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack EXPLODER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; stillgoing
AIScript::_186:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; anguiform
AIScript::_58:
        if_num_monsters 1
                attack BATTLE, BATTLE, AQUA_RAKE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; aspik
AIScript::_89:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_cmd FIGHT
                attack BATTLE, NOTHING, NOTHING
                end_if
        if_hit
                attack GIGA_VOLT, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; actaneon
AIScript::_94:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; fidor
AIScript::_28:
        if_num_monsters 1
                attack SPECIAL
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        end

        end_retal

; ------------------------------------------------------------------------------

; rider
AIScript::_63:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, VIRITE
        end

        if_cmd STEAL, CAPTURE
                set_target PREV_ATTACKER
                attack SPECIAL
                end_if
        if_cmd FIGHT
                attack R_POLARITY, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; trooper
AIScript::_101:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; bounty man
AIScript::_121:
        if_num_monsters 1
                set_target SELF
                attack ESCAPE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; red fang
AIScript::_120:
        if_num_monsters 1
                attack SPECIAL, BATTLE, BATTLE
                end_if
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; vulture
AIScript::_42:
        if_num_monsters 1
                attack SPECIAL, SHIMSHAM, SHIMSHAM
                end_if
        attack BATTLE, SHIMSHAM, BATTLE
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; iron fist
AIScript::_108:
        if_num_monsters 1
                attack BATTLE, STONE, STONE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; mind candy
AIScript::_140:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_num_monsters 1
        if_cmd STEAL, CAPTURE
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; over grunk
AIScript::_144:
        if_num_monsters 1
                attack BATTLE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; fossilfang
AIScript::_35:
        attack BATTLE, SAND_STORM, SPECIAL
        end

        if_cmd FIGHT
                attack SAND_STORM, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; harvester
AIScript::_78:
        attack BATTLE, BATTLE, SPECIAL
        wait
        use_item POTION
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        throw_item MITHRILKNIFE
        end

        if_cmd STEAL, CAPTURE
                cmd STEAL, STEAL, CAPTURE
                end_retal

; ------------------------------------------------------------------------------

; slamdancer
AIScript::_82:
        if_one_monster_type
                attack FIRE_2, ICE_2, BOLT_2
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; hadesgigas
AIScript::_83:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                set_target ALL_CHARS
                attack MAGNITUDE8, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; gabbldegak
AIScript::_223:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, VANISH
        end

        end_retal

; ------------------------------------------------------------------------------

; sewer rat
AIScript::_115:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_one_monster_type
        if_cmd MAGIC
                set_target SELF
                attack ESCAPE
                end_retal

; ------------------------------------------------------------------------------

; vermin
AIScript::_209:
        if_one_monster_type
        if_battle_id 112
        if_one_monster_type
                restore_monsters {MONSTER_4, MONSTER_5}, SIDE
                end_if
        if_battle_id 113
        if_one_monster_type
                restore_monsters {MONSTER_2, MONSTER_4, MONSTER_5}, SIDE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; grenade
AIScript::_170:
        attack BLAZE, NOTHING, SPECIAL
        wait
        attack BLAZE, FIRE_BALL, NOTHING
        wait
        attack BLAZE, FIRE_BALL, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack EXPLODER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; wyvern
AIScript::_129:
        if_num_monsters 1
                attack BATTLE, BATTLE, CYCLONIC
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; joker
AIScript::_107:
        if_num_monsters 1
                attack BATTLE, BOLT_2, BOLT_2
                end_if
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, ACID_RAIN, NOTHING
        wait
        attack BATTLE, ACID_RAIN, ACID_RAIN
        end

        end_retal

; ------------------------------------------------------------------------------

; ralph
AIScript::_123:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; chickenlip
AIScript::_61:
        if_num_monsters 1
                attack BATTLE, BATTLE, QUAKE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; weedfeeder
AIScript::_141:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; bug
AIScript::_232:
        attack BATTLE
        end

        if_num_monsters 1
        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; pipsqueak
AIScript::_65:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack EXPLODER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; commando
AIScript::_199:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; garm
AIScript::_203:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; protoarmor
AIScript::_357:
        if_num_monsters 1
                attack LAUNCHER, SCHILLER, TEK_LASER
                end_if
        attack TEK_LASER, TEK_LASER, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack LAUNCHER, SCHILLER, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; flan
AIScript::_71:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, SLIMER
        end

        if_self_dead
        if_battle_id 356
        if_self_in_slot MONSTER_1
                hide_monsters MONSTER_1, FADE_DOWN
                restore_monsters {MONSTER_2, MONSTER_6}, TOP
                kill_monsters MONSTER_1, INSTANT
                end_if
        if_self_dead
        if_battle_id 356
        if_self_in_slot MONSTER_2
        if_num_monsters 0
                hide_monsters MONSTER_2, FADE_DOWN
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5}, TOP
                kill_monsters MONSTER_2, INSTANT
                end_if
        if_self_dead
        if_battle_id 356
        if_self_in_slot MONSTER_6
        if_num_monsters 0
                hide_monsters MONSTER_6, FADE_DOWN
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5}, TOP
                kill_monsters MONSTER_6, INSTANT
                end_retal

; ------------------------------------------------------------------------------

; general
AIScript::_102:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, CURE_2
        end

        end_retal

; ------------------------------------------------------------------------------

; rhinox
AIScript::_117:
        if_one_monster_type
                attack BATTLE, BATTLE, LIFE_3
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; gobbler
AIScript::_136:
        if_num_monsters 1
                attack SHIMSHAM
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; chaser
AIScript::_160:
        if_battle_id 123
        if_num_monsters 1
                set_battle_var 0, 0
                sfx 48, 241
                restore_monsters MONSTER_3, TOP
                restore_monsters MONSTER_4, TOP
                restore_monsters MONSTER_5, TOP
                end_if
        set_target SELF
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack BATTLE, BATTLE, PLASMA
        wait
        attack BATTLE, BATTLE, DISCHORD
        wait
        attack BATTLE, BATTLE, TEK_LASER
        end

        if_battle_id 122
        if_self_dead
                kill_monsters_wait MONSTER_1, FADE_HORIZONTAL
                sfx 48, 241
                restore_monsters MONSTER_5, TOP
                restore_monsters MONSTER_4, TOP
                restore_monsters MONSTER_3, TOP
                kill_monsters MONSTER_1, INSTANT
                end_if
        if_cmd BUSHIDO, BLITZ
                set_battle_switch 0, 0
                end_retal

; ------------------------------------------------------------------------------

; trapper
AIScript::_45:
        attack SPECIAL, L5_DOOM, NOTHING
        wait
        attack SPECIAL, L4_FLARE, NOTHING
        wait
        attack SPECIAL, L3_MUDDLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; mag roader
AIScript::_6:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack FIRE, FIRE_2, FIRE_2
        end

        end_retal

; ------------------------------------------------------------------------------

; mag roader
AIScript::_175:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack ICE, ICE_2, ICE_2
        end

        end_retal

; ------------------------------------------------------------------------------

; mega armor
AIScript::_258:
        attack SPECIAL, SPECIAL, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack TEK_LASER, TEK_LASER, NOTHING
                end_if
        if_cmd MAGIC
                attack MISSILE, MISSILE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; sp forces
AIScript::_194:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; cephaler
AIScript::_150:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack TENTACLE, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; baskervor
AIScript::_29:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_hit
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; chimera
AIScript::_31:
        if_num_monsters 1
                attack BATTLE, BATTLE, BLIZZARD
                wait
                attack BATTLE, BATTLE, FIRE_BALL
                wait
                attack BATTLE, BATTLE, CYCLONIC
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, AQUA_RAKE
        end

        end_retal

; ------------------------------------------------------------------------------

; balloon
AIScript::_222:
        attack NOTHING, BATTLE, BATTLE
        wait
        attack NOTHING, BATTLE, BATTLE
        wait
        attack NOTHING, NOTHING, EXPLODER
        end

        if_self_dead
                end_if
        if_element FIRE
                attack EXPLODER, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; slurm
AIScript::_184:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; insecare
AIScript::_208:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; adamanchyt
AIScript::_214:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_cmd FIGHT
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; abolisher
AIScript::_235:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack PEARL_WIND
        end

        end_retal

; ------------------------------------------------------------------------------

; mandrake
AIScript::_238:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_hit
                attack RAID, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; coelecite
AIScript::_179:
        if_num_monsters 1
                attack BATTLE
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_num_monsters 1
        if_self_dead
                attack MAGNITUDE8, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; ing
AIScript::_72:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, LIFESHAVER
        end

        if_self_dead
                end_if
        if_cmd FIGHT
        if_num_monsters 1
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; apparite
AIScript::_110:
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_hit
                attack IMP_SONG, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; zombone
AIScript::_130:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; lich
AIScript::_229:
        if_num_monsters 1
                attack FIRE_3, FIRE_3, NOTHING
                end_if
        attack FIRE, FIRE, SPECIAL
        wait
        attack FIRE, FIRE_2, FIRE_2
        wait
        attack FIRE, FIRE_2, FIRE_2
        wait
        attack FIRE, FIRE, SPECIAL
        wait
        attack FIRE, FIRE_2, FIRE_3
        end

        end_retal

; ------------------------------------------------------------------------------

; sky armor
AIScript::_67:
        if_num_monsters 1
                attack SPECIAL, TEK_LASER, MISSILE
                end_if
        attack TEK_LASER, TEK_LASER, NOTHING
        wait
        attack TEK_LASER, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; spit fire
AIScript::_227:
        if_num_monsters 1
                attack DIFFUSER, NOTHING, NOTHING
                end_if
        attack ABSOLUTE0, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; behemoth
AIScript::_32:
        attack BATTLE, SPECIAL, NOTHING
        end

        if_cmd SUMMON
                attack METEO, METEO, NOTHING
                end_if
        if_num_monsters 1
        if_hit
                attack SPECIAL, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; apokryphos
AIScript::_12:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_hit
                attack L5_DOOM, L4_FLARE, L3_MUDDLE
                end_retal

; ------------------------------------------------------------------------------

; ninja
AIScript::_3:
        attack FIRE_SKEAN, WATER_EDGE, BATTLE
        wait
        attack FIRE_SKEAN, BATTLE, BOLT_EDGE
        wait
        attack BATTLE, WATER_EDGE, BOLT_EDGE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                set_target SELF
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; brainpan
AIScript::_74:
        if_num_monsters 1
                attack BATTLE, BATTLE, BLOW_FISH
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; misfit
AIScript::_164:
        attack BATTLE, BATTLE, LIFESHAVER
        wait
        attack BATTLE, LIFESHAVER, LIFESHAVER
        wait
        attack SPECIAL, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; wirey drgn
AIScript::_216:
        if_num_monsters 1
                attack BATTLE, BATTLE, CYCLONIC
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; dragon
AIScript::_131:
        attack BATTLE, BATTLE, REVENGE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, BLIZZARD
        wait
        attack BATTLE, BATTLE, COLD_DUST
        end

        if_self_dead
                end_if
        if_hit
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; gigantos
AIScript::_174:
        attack SPECIAL
        attack SPECIAL
        attack SPECIAL
        wait
        attack BATTLE
        end

        if_self_dead
                end_if
        if_hit
                attack BATTLE
                attack BATTLE
                attack SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; peepers
AIScript::_114:
        attack BATTLE, PEARL_WIND, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; earthguard
AIScript::_178:
        attack SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; black drgn
AIScript::_213:
        attack BATTLE, BATTLE, SAND_STORM
        wait
        attack BATTLE, SPECIAL, SAND_STORM
        end

        end_retal

; ------------------------------------------------------------------------------

; mesosaur
AIScript::_33:
        if_num_monsters 1
                attack BATTLE, SPECIAL, SPECIAL
                end_if
        set_target SELF
        attack ESCAPE, ESCAPE, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; gilomantis
AIScript::_49:
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; chitonid
AIScript::_124:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_num_monsters 1
        if_hit
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; gigan toad
AIScript::_152:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SLIMER
        wait
        attack BATTLE, BATTLE, RIPPLER
        end

        end_retal

; ------------------------------------------------------------------------------

; lunaris
AIScript::_202:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; osprey
AIScript::_230:
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack SHIMSHAM, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; hermitcrab
AIScript::_44:
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE, BATTLE, NET
        end

        if_num_monsters 1
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; intangir
AIScript::_163:
        if_hp SELF, 1280
                set_target SELF
                attack ESCAPE
                end_if
        if_monster_switch_set 0
                attack METEO
                set_target SELF
                attack SPECIAL
                clr_monster_switch 0
                end_if
        end

        if_self_dead
                attack METEO
                end_if
        if_hit
                set_monster_switch 0
                end_retal

; ------------------------------------------------------------------------------

; scorpion
AIScript::_225:
        attack SPECIAL
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; pm stalker
AIScript::_192:
        attack BATTLE, BATTLE, DRAIN
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack DRAIN, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; delta bug
AIScript::_48:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, MEGA_VOLT
        end

        end_retal

; ------------------------------------------------------------------------------

; lizard
AIScript::_60:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; bloompire
AIScript::_53:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BIO, BIO, BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; buffalax
AIScript::_88:
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack SPECIAL
        attack BATTLE
        attack BATTLE
        end

        if_cmd MAGIC
                attack SUN_BATH, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; cactrot
AIScript::_76:
        dlg $86
; Bundling up something
        wait
        attack BLOW_FISH
        wait
        dlg $86
; Bundling up something
        wait
        attack BLOW_FISH
        wait
        dlg $86
; Bundling up something
        wait
        attack BLOW_FISH
        wait
        dlg $87
; Work load up 10 times!
        wait
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        attack BLOW_FISH
        end

        end_retal

; ------------------------------------------------------------------------------

; nohrabbit
AIScript::_195:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        end

        if_cmd FIGHT
                set_target RAND_CHAR
                attack CURE, CURE_2, REMEDY
                end_retal

; ------------------------------------------------------------------------------

; latimeria
AIScript::_185:
        attack MAGNITUDE8, NOTHING, NOTHING
        wait
        attack SPECIAL, MAGNITUDE8, MAGNITUDE8
        end

        end_retal

; ------------------------------------------------------------------------------

; maliga
AIScript::_151:
        if_num_monsters 1
                attack SPECIAL, SPECIAL, NOTHING
                attack SPECIAL, SPECIAL, NOTHING
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; sand horse
AIScript::_95:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack SAND_STORM, SAND_STORM, NOTHING
        wait
        attack SPECIAL, SAND_STORM, SAND_STORM
        end

        end_retal

; ------------------------------------------------------------------------------

; humpty
AIScript::_73:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; cruller
AIScript::_75:
        attack FIRE_2, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SLIMER
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; dante
AIScript::_215:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack L3_MUDDLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; drop
AIScript::_139:
        attack SPECIAL, SPECIAL, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack BATTLE
                end_retal

; ------------------------------------------------------------------------------

; neckhunter
AIScript::_169:
        attack SPECIAL, BATTLE, NOTHING
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; harpiai
AIScript::_137:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, AERO
        wait
        attack BATTLE, BATTLE, PEARL_WIND
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; muus
AIScript::_219:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE, SPECIAL, PEP_UP
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_cmd MAGIC
                attack BATTLE, NOTHING, NOTHING
                end_if
        if_cmd MAGIC
                attack PEP_UP, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; bogy
AIScript::_211:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; deep eye
AIScript::_167:
        attack BATTLE, BATTLE, SPECIAL
        wait
        set_target SELF
        attack NOTHING, NOTHING, ESCAPE
        end

        end_retal

; ------------------------------------------------------------------------------

; hoover
AIScript::_62:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, SNEEZE
        end

        if_self_dead
                end_if
        if_hit
                attack SAND_STORM, SAND_STORM, NOTHING
                attack SAND_STORM, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; orog
AIScript::_5:
        attack SPECIAL, SPECIAL, NOTHING
        attack SPECIAL, NOTHING, NOTHING
        attack SPECIAL, NOTHING, NOTHING
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack BIO, NOTHING, NOTHING
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; osteosaur
AIScript::_16:
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, BATTLE, CHOKESMOKE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; mad oscar
AIScript::_97:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SOUR_MOUTH
        wait
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; powerdemon
AIScript::_111:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, SOUL_OUT
        end

        end_retal

; ------------------------------------------------------------------------------

; exoray
AIScript::_145:
        if_num_monsters 1
                attack BATTLE, BATTLE, VIRITE
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; siegfried
AIScript::_55:
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; chupon
AIScript::_64:
        attack SNEEZE
        end

        end_retal

; ------------------------------------------------------------------------------

; pug
AIScript::_84:
        attack STEP_MINE
        end

        if_hit
                attack SPECIAL
                attack STEP_MINE
                end_retal

; ------------------------------------------------------------------------------

; kiwok
AIScript::_205:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; poppers
AIScript::_201:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, STONE
        end

        end_retal

; ------------------------------------------------------------------------------

; tomb thumb
AIScript::_158:
        if_num_monsters 1
                attack IMP_SONG
                end_if
        attack BATTLE, BATTLE, NOTHING
        set_target SELF
        attack SPECIAL, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; ceritops
AIScript::_198:
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; anemone
AIScript::_180:
        if_num_monsters 1
                attack GIGA_VOLT
                end_if
        attack SPECIAL, NOTHING, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                set_target SELF
                attack MEGA_VOLT
                end_retal

; ------------------------------------------------------------------------------

; punisher
AIScript::_221:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack SPECIAL
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_cmd STEAL
                cmd STEAL, STEAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; ursus
AIScript::_20:
        cmd STEAL, STEAL, NOTHING
        wait
        set_target SELF
        attack ESCAPE
        end

        if_self_dead
                end_if
        if_hit
                cmd STEAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; luridan
AIScript::_142:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, HARVESTER
        wait
        attack BATTLE, BATTLE, KITTY
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; borras
AIScript::_242:
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        attack SPECIAL, SPECIAL, NOTHING
        wait
        attack BATTLE, SPECIAL, NOTHING
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; scrapper
AIScript::_197:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_hit
                attack BATTLE, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; toe cutter
AIScript::_143:
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; rhyos
AIScript::_126:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack SPECIAL
        attack BLIZZARD, FIRE_BALL, GIGA_VOLT
        attack MAGNITUDE8, AQUA_RAKE, GIGA_VOLT
        attack MAGNITUDE8, BLIZZARD, FIRE_BALL
        end

        if_self_dead
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; red wolf
AIScript::_248:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; test rider
AIScript::_156:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_cmd STEAL, CAPTURE
                set_target PREV_ATTACKER
                attack SPECIAL
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; wizard
AIScript::_196:
        attack MUTE, OSMOSE, NOTHING
        wait
        attack RASP, STOP, NOTHING
        wait
        attack MUDDLE, SLEEP, NOTHING
        end

        if_cmd MAGIC
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; nastidon
AIScript::_206:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; psychot
AIScript::_218:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; mag roader
AIScript::_231:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack ICE, ICE_2, ICE_2
        end

        end_retal

; ------------------------------------------------------------------------------

; mag roader
AIScript::_243:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack FIRE, FIRE_2, FIRE_2
        end

; *** bug ***
        set_ai_script_mode NORMAL

; ------------------------------------------------------------------------------

; wild cat
AIScript::_119:
        if_num_monsters 1
                attack FIRE_BALL, NOTHING, NOTHING
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; crusher
AIScript::_146:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_hit
                attack LIFESHAVER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; vindr
AIScript::_204:
        if_num_monsters 1
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; souldancer
AIScript::_173:
        throw_item DIRK, MITHRILKNIFE
        wait
        throw_item MITHRILKNIFE, GUARDIAN
        wait
        throw_item AIR_LANCET, THIEFKNIFE
        wait
        throw_item THIEFKNIFE, ASSASSIN
        end

        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; dahling
AIScript::_9:
        attack SPECIAL, MUTE, NOTHING
        wait
        attack ICE_2, BOLT_2, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack CURE_2, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; nightshade
AIScript::_51:
        attack BATTLE, BATTLE, CHARM
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; still life
AIScript::_80:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, LULLABY
        end

        if_self_dead
                end_if
        if_hit
                set_target NOTHING
                attack CONDEMNED
                end_retal

; ------------------------------------------------------------------------------

; slatter
AIScript::_116:
        attack SPECIAL, SPECIAL, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; hipocampus
AIScript::_181:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack ACID_RAIN, NOTHING, NOTHING
                end_if
        if_hit
                attack FLASH_RAIN, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; warlock
AIScript::_105:
        if_num_monsters 1
                attack PEARL
                end_if
        attack SPECIAL, SPECIAL, NOTHING
        wait
        attack SPECIAL, SPECIAL, PEARL
        end

        end_retal

; ------------------------------------------------------------------------------

; displayer
AIScript::_112:
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, BATTLE, CHOKESMOKE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; cluck
AIScript::_154:
        if_num_monsters 1
                attack BATTLE, BATTLE, QUAKE
                end_if
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; eland
AIScript::_165:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; opinicus
AIScript::_200:
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack BATTLE
        wait
        attack SPECIAL
        attack BATTLE
        attack BATTLE
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack WIND_SLASH, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; goblin
AIScript::_109:
        if_num_monsters 1
                attack L5_DOOM, L4_FLARE, L3_MUDDLE
                wait
                attack BLAZE, NOTHING, NOTHING
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; lethal wpn
AIScript::_69:
        if_num_monsters 1
                attack DIFFUSER, LAUNCHER, MISSILE
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; boxed set
AIScript::_81:
        if_num_monsters 1
                attack BATTLE, METEO, COLD_DUST
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; enuo
AIScript::_166:
        if_num_monsters 1
                attack CLEANSWEEP, AQUA_RAKE, SPECIAL
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; figaliz
AIScript::_87:
        if_num_monsters 1
                attack DISCHORD, RAID, SPECIAL
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; samurai
AIScript::_4:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; rain man
AIScript::_10:
        if_num_monsters 1
                attack BATTLE, BOLT_3, BOLT_3
                end_if
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, FLASH_RAIN, FLASH_RAIN
        end

        end_retal

; ------------------------------------------------------------------------------

; suriander
AIScript::_30:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; allosaurus
AIScript::_133:
        attack SPECIAL, NOTHING, VIRITE
        end

        end_retal

; ------------------------------------------------------------------------------

; parasite
AIScript::_177:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack GIGA_VOLT, GIGA_VOLT, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; pan dora
AIScript::_172:
        attack REVENGE, EVIL_TOOT, NOTHING
        wait
        attack REVENGE, ABSOLUTE0, NOTHING
        wait
        attack EVIL_TOOT, ABSOLUTE0, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; barb-e
AIScript::_190:
        set_target RAND_CHAR
        attack IMP
        wait
        attack DRAIN, LOVE_TOKEN, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack SPECIAL, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; critic
AIScript::_171:
        attack BATTLE, ROULETTE, SPECIAL
        wait
        attack BATTLE, PEARL_LORE, LULLABY
        wait
        attack BATTLE, BATTLE, CONDEMNED
        end

        end_retal

; ------------------------------------------------------------------------------

; sky cap
AIScript::_149:
        if_num_monsters 1
                attack SPECIAL, TEK_LASER, MISSILE
                end_if
        attack TEK_LASER, TEK_LASER, R_POLARITY
        wait
        attack TEK_LASER, R_POLARITY, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; plutoarmor
AIScript::_157:
        if_num_monsters 1
                attack LAUNCHER, SHRAPNEL, TEK_LASER
                end_if
        attack TEK_LASER, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack LAUNCHER, SHRAPNEL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; io
AIScript::_254:
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack WAVECANNON, WAVECANNON, DIFFUSER
        end

        end_retal

; ------------------------------------------------------------------------------

; tyranosaur
AIScript::_39:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, METEOR
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; brachosaur
AIScript::_38:
        attack BATTLE, BATTLE, DISASTER
        wait
        attack BATTLE, BATTLE, METEOR
        wait
        attack BATTLE, BATTLE, SNEEZE
        wait
        attack BATTLE, BATTLE, ULTIMA
        wait
        attack SPECIAL
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; reach frog
AIScript::_59:
        attack BATTLE, BATTLE, SPECIAL
        wait
        cmd JUMP
        wait
        attack BATTLE, BATTLE, RIPPLER
        end

        end_retal

; ------------------------------------------------------------------------------

; crawler
AIScript::_91:
        if_num_monsters 1
                attack DISCHORD, RAID, SPECIAL
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; tumbleweed
AIScript::_52:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_hit
                attack LIFESHAVER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; mantodea
AIScript::_210:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack SPECIAL, BATTLE, BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; geckorex
AIScript::_153:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; sprinter
AIScript::_135:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, PEARL_WIND
        end

        end_retal

; ------------------------------------------------------------------------------

; spek tor
AIScript::_176:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; harpy
AIScript::_43:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, SPECIAL, AERO
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack BATTLE, CYCLONIC, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; prussian
AIScript::_212:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, SPECIAL, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; gloomshell
AIScript::_138:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, NET
        end

        if_self_dead
                end_if
        if_num_monsters 1
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; phase
AIScript::_188:
        if_num_monsters 1
                attack BATTLE, BATTLE, BLOW_FISH
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_hit
                attack BLOW_FISH, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; parasoul
AIScript::_191:
        if_num_monsters 1
                attack BATTLE, EL_NINO, EL_NINO
                end_if
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, FLASH_RAIN, FLASH_RAIN
        end

        end_retal

; ------------------------------------------------------------------------------

; chaos drgn
AIScript::_226:
        wait
        attack DISASTER, NOTHING, NOTHING
        wait
        wait
        wait
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        wait
        wait
        wait
        wait
        end

        end_retal

; ------------------------------------------------------------------------------

; sea flower
AIScript::_233:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; aquila
AIScript::_236:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, CYCLONIC
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack SHIMSHAM, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; necromancr
AIScript::_241:
        if_num_monsters 1
                attack DOOM, X_ZONE, FLARE
                end_if
        attack BATTLE, SPECIAL, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        end

        if_cmd FIGHT
                end_if
        if_hit
                attack DEMI, QUARTR, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; trixter
AIScript::_247:
        if_status_set ALL_MONSTERS, REFLECT
                attack FIRE, FIRE_2, FIRE_3
                end_if
        if_status_set ALL_CHARS, REFLECT
                attack CURE_2, RFLECT, HASTE
                end_if
        attack FIRE_2, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; white drgn
AIScript::_36:
        attack PEARL, PEARL, NOTHING
        attack PEARL, PEARL, NOTHING
        attack PEARL, NOTHING, NOTHING
        wait
        end

        if_self_dead
                boss_death
                end_if
        if_cmd MAGIC
                set_target ALL_CHARS
                attack DISPEL, DISPEL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; uroburos
AIScript::_147:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BIO, BIO, BATTLE
        wait
        attack BATTLE, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; covert
AIScript::_103:
        attack BATTLE, BATTLE, WIND_SLASH
        wait
        attack FIRE_SKEAN, WATER_EDGE, BOLT_EDGE
        end

        if_cmd THROW
                throw_item SHURIKEN, NINJA_STAR
                end_if
        if_cmd FIGHT
                set_target SELF
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; wart puck
AIScript::_125:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                end_if
        if_hit
                attack SNEEZE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; woolly
AIScript::_250:
        attack SPECIAL, NOTHING, NOTHING
        end

        if_cmd FIGHT
                attack BATTLE
                end_retal

; ------------------------------------------------------------------------------

; karkass
AIScript::_220:
        attack SPECIAL, NOTHING, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack BATTLE, NOTHING, NOTHING
                end_if
        if_cmd MAGIC
                attack BOLT_3, BREAK, FLARE
                end_if
        if_hit
                attack LIFESHAVER
                end_retal

; ------------------------------------------------------------------------------

; tap dancer
AIScript::_240:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_cmd THROW
                throw_item ENHANCER, CRYSTAL
                end_retal

; ------------------------------------------------------------------------------

; ogor
AIScript::_104:
        attack SPECIAL, SPECIAL, NOTHING
        attack SPECIAL, NOTHING, NOTHING
        attack SPECIAL, NOTHING, NOTHING
        end

        if_cmd MAGIC
                attack BIO, NOTHING, NOTHING
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; magic urn
AIScript::_85:
        if_status_set ALL_CHARS, DEAD
                attack LIFE, LIFE, LIFE_2
                set_target SELF
                attack ESCAPE, NOTHING, NOTHING
                end_if
        if_status_set ALL_CHARS, PETRIFY
                use_item SOFT
                set_target SELF
                attack ESCAPE, NOTHING, NOTHING
                end_if
        set_target RAND_CHAR
        use_item REMEDY, TINCTURE
        set_target SELF
        attack ESCAPE, NOTHING, NOTHING
        wait
        set_target RAND_CHAR
        use_item POTION, ELIXIR
        set_target SELF
        attack ESCAPE, NOTHING, NOTHING
        wait
        set_target RAND_CHAR
        use_item TINCTURE, ETHER
        set_target SELF
        attack ESCAPE, NOTHING, NOTHING
        end

        if_hit
                set_target SELF
                attack ESCAPE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; l.10 magic
AIScript::_306:
        attack FIRE, ICE, BOLT
        end

        if_self_dead
                end_if
        if_hit
                attack SLOW, STOP, HASTE
                end_retal

; ------------------------------------------------------------------------------

; l.20 magic
AIScript::_304:
        attack DEMI, QUARTR, BREAK
        wait
        attack DEMI, QUARTR, X_ZONE
        end

        if_self_dead
                end_if
        if_hit
                attack RASP, MUDDLE, SAFE
                end_retal

; ------------------------------------------------------------------------------

; l.30 magic
AIScript::_293:
        attack FIRE_2, ICE_2, BOLT_2
        end

        if_self_dead
                end_if
        if_hit
                attack IMP, OSMOSE, RFLECT
                end_retal

; ------------------------------------------------------------------------------

; l.40 magic
AIScript::_299:
        attack DRAIN, BREAK, VANISH
        end

        if_self_dead
                end_if
        if_hit
                attack MUTE, SLEEP, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; l.50 magic
AIScript::_307:
        attack POISON, BIO, DOOM
        wait
        set_target ALL_MONSTERS
        attack REMEDY, DISPEL, DISPEL
        end

        if_self_dead
                end_if
        if_hit
                attack BSERK, SLOW, HASTE2
                end_retal

; ------------------------------------------------------------------------------

; l.60 magic
AIScript::_313:
        attack QUAKE, W_WIND, PEARL
        end

        if_self_dead
                end_if
        if_hit
                attack OSMOSE, SLOW_2, REGEN
                end_retal

; ------------------------------------------------------------------------------

; l.70 magic
AIScript::_323:
        attack FIRE_3, ICE_3, BOLT_3
        end

        if_self_dead
                end_if
        if_hit
                attack SLEEP, RASP, SHELL
                end_retal

; ------------------------------------------------------------------------------

; l.80 magic
AIScript::_355:
        if_status_set ALL_CHARS, REFLECT
                attack CURE_2, REMEDY, HASTE
                end_if
        if_status_set ALL_MONSTERS, REFLECT
                attack FIRE_3, ICE_3, BOLT_3
                end_if
        attack BIO, BIO, POISON
        end

        if_self_dead
                end_if
        if_hit
        if_status_set ALL_CHARS, REFLECT
                attack CURE_3, CURE, LIFE_3
                end_if
        if_hit
        if_status_set ALL_MONSTERS, REFLECT
                attack STOP, DISPEL, PEARL
                end_retal

; ------------------------------------------------------------------------------

; l.90 magic
AIScript::_356:
        attack METEOR, MERTON, FLARE
        wait
        attack METEOR, MERTON, FLARE
        wait
        attack METEOR, MERTON, FLARE
        wait
        set_target NOTHING
        attack DISPEL
        attack FLARE, FLARE, NOTHING
        attack FLARE, FLARE, NOTHING
        attack FLARE, FLARE, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                attack STOP, BOLT_3, LIFE_3
                end_retal

; ------------------------------------------------------------------------------

; magimaster
; OT6 (bosses-wor.md block 13, #561): his MP can be drained.  His record says "dies when MP runs out" (vanilla's flag), his
; pool is MAGIMASTER_MP_OT6 (battle_main.asm; vanilla's 50,000 no party could drain), and MP damage that empties it is his
; death: the counter below, whose Ultima he then cannot pay for ("No MP!").  Vanilla's flag reads MP damage alone, so the
; first block is for the pool his own last spell empties to exactly zero: on his next turn he reaches for Ultima, has
; nothing to pay with, and falls.  The rest is vanilla's.
AIScript::_358:
        if_mp SELF, 0                   ; ot6: nothing left
                set_target NOTHING
                attack ULTIMA           ; ("No MP!")
                kill_monsters_debug SELF, FADE_HORIZONTAL       ; (the exit that counts as a death: he
                end_if                                          ;   leaves what he carries)
        if_status_set ALL_MONSTERS, REFLECT
                attack FIRE_3, ICE_3, BOLT_3
                end_if
        attack FIRE_2, ICE_2, BOLT_2
        wait
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack FIRE_3, ICE_3, BOLT_3
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack FIRE_3, ICE_3, BOLT_3
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack DOOM, MUTE, BIO
        attack DOOM, MUTE, BIO
        end

        if_self_dead
                set_target NOTHING
                attack ULTIMA
                end_if
        if_hit
                set_target SELF
                attack WALLCHANGE
                end_retal

; ------------------------------------------------------------------------------

; ironhitman
AIScript::_253:
        attack SPECIAL, DISCHORD, BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; junk
AIScript::_237:
        if_num_monsters 1
                attack EXPLODER
                end_if
        attack PEP_UP, EXPLODER, NOTHING
        wait
        set_target SELF
        attack SPECIAL, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; fortis
AIScript::_234:
        attack SNOWBALL, FIRE_BALL, MISSILE
        end

        if_element LIGHTNING
        if_hit
                attack SPECIAL
                attack BATTLE
                end_retal

; ------------------------------------------------------------------------------

; dueller
AIScript::_217:
        attack L5_DOOM, L4_FLARE, SPECIAL
        end

        if_self_dead
                end_if
        if_hit
                attack SHRAPNEL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; innoc
AIScript::_246:
        attack SPECIAL
        wait
        attack COLD_DUST, PLASMA, NOTHING
        wait
        attack COLD_DUST, PLASMA, NOTHING
        wait
        attack COLD_DUST, PLASMA, NOTHING
        wait
        attack COLD_DUST, PLASMA, PEARL_LORE
        end

        end_retal

; ------------------------------------------------------------------------------

; sky base
AIScript::_252:
        attack L5_DOOM
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack DOOM, NOTHING, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                end_if
        if_hit
                attack BLASTER, NOTHING, NOTHING
                attack BLASTER, NOTHING, NOTHING
                attack BLASTER, NOTHING, NOTHING
                attack BLASTER, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; guardian
AIScript::_274:
        if_monster_switch_set 1
                dlg $82
; Included battle program!
                dlg $7e
; Ran Ultros’s battle program!
                attack BATTLE, TENTACLE, TENTACLE
                wait
                attack BATTLE, ENTWINE, SPECIAL
                wait
                attack BATTLE, STONE, SPECIAL
                wait
                attack ENTWINE
                clr_monster_switch 1
                clr_battle_switch 0, 0
                end_if
        if_monster_switch_set 2
                dlg $82
; Included battle program!
                dlg $7f
; Ran battle program!
                attack BATTLE, SHOCK_WAVE, SHOCK_WAVE
                wait
                attack BATTLE, SHOCK_WAVE, SHOCK_WAVE
                wait
                throw_item MITHRILKNIFE, ASHURA
                use_item TONIC, POTION
                use_item TONIC, POTION
                use_item TONIC, POTION
                set_target SELF
                attack TEKBARRIER
                clr_monster_switch 2
                clr_battle_switch 0, 0
                end_if
        if_monster_switch_set 3
                dlg $82
; Included battle program!
                dlg $80
; Ran Air Force’s battle program!
                attack TEK_LASER, DIFFUSER, DIFFUSER
                wait
                attack TEK_LASER, DIFFUSER, DIFFUSER
                wait
                attack TEK_LASER, LAUNCHER, LAUNCHER
                wait
                dlg $67
; Wave Cannon! Count down!!
; Count 3!
                dlg $3c
; Count 2!
                dlg $45
; Count 1!
                attack WAVECANNON
                clr_monster_switch 3
                clr_battle_switch 0, 0
                end_if
        if_monster_switch_set 4
                dlg $82
; Included battle program!
                dlg $81
; Ran Atma’s battle program!
                attack FLARE, METEO, METEO
                wait
                attack BATTLE, FLARE, FLARE
                wait
                attack BATTLE, METEO, BATTLE
                wait
                dlg $65
; Vast energy focused
                short_glow MONSTER_1
                short_glow MONSTER_1
                short_glow MONSTER_1
                set_target NOTHING
                attack FLARE_STAR
                clr_monster_switch 4
                clr_battle_switch 0, 0
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 3, 3
                set_battle_var 3, 0
                set_monster_var 0
                set_monster_switch 4
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 3, 2
                add_battle_var 3, 1
                set_monster_var 0
                set_monster_switch 3
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 3, 1
                add_battle_var 3, 1
                set_monster_var 0
                set_monster_switch 2
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 3, 0
                add_battle_var 3, 1
                set_monster_var 0
                set_monster_switch 1
                end_if
        dlg $68
; Ran basic program!
        attack BATTLE, TEK_LASER, MISSILE
        wait
        attack ATOMIC_RAY, MISSILE, TEK_LASER
        set_battle_switch 0, 0
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; prometheus
AIScript::_261:
        attack SPECIAL, SHRAPNEL, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack S_CROSS, NOTHING, NOTHING
                end_if
        if_cmd MAGIC
                attack N_CROSS, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; scullion
AIScript::_161:
        attack SPECIAL
        wait
        attack WAVECANNON, GRAV_BOMB, LAUNCHER
        wait
        attack GRAV_BOMB, GRAV_BOMB, ATOMIC_RAY
        wait
        attack SPECIAL, LAUNCHER, WAVECANNON
        wait
        attack SPECIAL, WAVECANNON, LAUNCHER
        end

        if_self_dead
                attack ATOMIC_RAY
                end_retal

; ------------------------------------------------------------------------------

; veteran
AIScript::_251:
        attack BATTLE, CONDEMNED, CONDEMNED
        wait
        attack BATTLE, CONDEMNED, BATTLE
        wait
        attack BATTLE, DREAD, DREAD
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack NOTHING, NOTHING, ROULETTE
                end_retal

; ------------------------------------------------------------------------------

; didalos
AIScript::_249:
        if_monster_switch_clr 0
        if_status_set ALL_CHARS, REFLECT
                attack REFLECT_LORE
                set_monster_switch 0
                end_if
        attack BATTLE, L5_DOOM, BIO
        wait
        attack DEMI, DEMI, VIRITE
        wait
        attack BATTLE, BATTLE, NOTHING
        clr_monster_switch 0
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack FIRE_WALL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; mover
AIScript::_86:
        if_num_monsters 1
                attack BIG_GUARD, BLOW_FISH, BLOW_FISH
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; retainer
AIScript::_7:
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, NOTHING
        attack BATTLE, BATTLE, NOTHING
        wait
        attack WIND_SLASH, BATTLE, NOTHING
        attack WIND_SLASH, BATTLE, NOTHING
        end

        if_self_dead
                attack SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; dark force
AIScript::_13:
        attack CONDEMNED, ROULETTE, AQUA_RAKE
        wait
        attack REVENGE, PEARL_WIND, L5_DOOM
        wait
        attack L4_FLARE, L3_MUDDLE, REFLECT_LORE
        wait
        attack PEARL_LORE, STEP_MINE, LAUNCHER
        wait
        attack DISCHORD, SOUR_MOUTH, IMP_SONG
        wait
        attack AERO, BLOW_FISH, EXPLODER
        wait
        attack RIPPLER, STONE, QUASAR
        end

        end_retal

; ------------------------------------------------------------------------------

; steroidite
AIScript::_22:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack GIGA_VOLT, BLIZZARD, COLD_DUST
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack GIGA_VOLT, BLIZZARD, COLD_DUST
        wait
        attack N_CROSS, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; outsider
AIScript::_189:
        throw_item IMPERIAL, ASHURA
        wait
        throw_item KODACHI, KOTETSU
        wait
        throw_item BLOSSOM, FORGED
        wait
        throw_item HARDENED, TEMPEST
        wait
        throw_item STRIKER, MURASAME
        wait
        set_target SELF
        attack SPECIAL, SPECIAL, NOTHING
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                throw_item SHURIKEN
                end_if
        if_hit
                throw_item NINJA_STAR, TACK_STAR
                end_retal

; ------------------------------------------------------------------------------

; hemophyte
AIScript::_193:
        if_num_monsters 1
                attack SHOCK_WAVE, SHOCK_WAVE, NOTHING
                attack SHOCK_WAVE, SHOCK_WAVE, NOTHING
                attack SHOCK_WAVE, SHOCK_WAVE, NOTHING
                end_if
        attack BATTLE, BATTLE, CHOKESMOKE
        end

        if_hit
        if_self_dead
                end_if
        attack SPECIAL, SPECIAL, NOTHING
        end_retal

; ------------------------------------------------------------------------------

; madam
AIScript::_106:
        if_status_set ALL_MONSTERS, REFLECT
                attack CURE_3
                end_if
        attack PEARL, FLARE, IMP
        wait
        attack CURE_2, LIFE_3, SAFE
        attack SPECIAL, SPECIAL, NOTHING
        wait
        attack CURE_2, LIFE_3, SAFE
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack REMEDY, CURE_2, SHELL
        attack FIRE_3, ICE_3, BOLT_3
        wait
        attack REGEN, REMEDY, HASTE
        attack FIRE_3, ICE_3, BOLT_3
        end

        if_self_dead
                end_if
        if_hit
                set_target NOTHING
                attack CURE_2, NOTHING, NOTHING
                attack METEOR, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; vectaur
AIScript::_128:
        attack BATTLE
        wait
        attack BATTLE, FIRE_BALL, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; evil oscar
AIScript::_183:
        if_num_monsters 1
                attack SOUR_MOUTH
                end_if
        attack BATTLE, BATTLE, NOTHING
        end

        if_self_dead
                end_if
        if_cmd MAGIC
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; land worm
AIScript::_155:
        attack MAGNITUDE8, MAGNITUDE8, LODE_STONE
        wait
        attack MAGNITUDE8, MAGNITUDE8, LODE_STONE
        wait
        attack MAGNITUDE8, SPECIAL, LODE_STONE
        end

        end_retal

; ------------------------------------------------------------------------------

; vectagoyle
AIScript::_228:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack GIGA_VOLT, BLIZZARD, BLAZE
        wait
        attack AQUA_RAKE, BLIZZARD, BATTLE
        wait
        attack AQUA_RAKE, GIGA_VOLT, BLAZE
        end

        if_self_dead
                end_if
        if_cmd FIGHT
                attack SPECIAL, SPECIAL, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; brontaur
AIScript::_132:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack LIFESHAVER, LIFESHAVER, NOTHING
        attack LIFESHAVER, LIFESHAVER, NOTHING
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack ATOMIC_RAY, LIFESHAVER, SPECIAL
        wait
        attack ATOMIC_RAY, LIFESHAVER, SPECIAL
        end

        end_retal

; ------------------------------------------------------------------------------

; gtbehemoth
AIScript::_224:
        attack BATTLE, BATTLE, NOTHING
        wait
        attack BATTLE, BATTLE, METEOR
        end

        if_hit
                set_target NOTHING
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; doom drgn
AIScript::_37:
        attack S_CROSS, BATTLE, BATTLE
        wait
        attack S_CROSS, BATTLE, BATTLE
        wait
        attack S_CROSS, BATTLE, BATTLE
        wait
        attack S_CROSS, BATTLE, BATTLE
        wait
        attack N_CROSS, FLARE_STAR, BATTLE
        set_target SELF
        attack SPECIAL, SPECIAL, NOTHING
        end

        if_self_dead
                end_if
        if_hit
                set_target ALL_CHARS
                attack FALLEN_ONE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; allo ver
AIScript::_187:
        if_monster_timer 60
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                set_target ALL_CHARS
                attack ATOMIC_RAY
                reset_monster_timer
                end_if
        attack DOOM, CONDEMNED, NOTHING
        end

        if_hit
                attack NOTHING, NOTHING, DOOM
                end_retal

; ------------------------------------------------------------------------------

; srbehemoth
AIScript::_127:
        if_status_set CHAR_SLOT_1, SLEEP
        if_status_clr CHAR_SLOT_1, DEAD
                dlg $8a
; 4 attacks!!
                set_target CHAR_SLOT_1
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                end_if
        if_status_set CHAR_SLOT_2, SLEEP
        if_status_clr CHAR_SLOT_2, DEAD
                dlg $8a
; 4 attacks!!
                set_target CHAR_SLOT_2
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                end_if
        if_status_set CHAR_SLOT_3, SLEEP
        if_status_clr CHAR_SLOT_3, DEAD
                dlg $8a
; 4 attacks!!
                set_target CHAR_SLOT_3
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                end_if
        if_status_set CHAR_SLOT_4, SLEEP
        if_status_clr CHAR_SLOT_4, DEAD
                dlg $8a
; 4 attacks!!
                set_target CHAR_SLOT_4
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                end_if
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack BATTLE, DOOM, BATTLE
        wait
        attack NOTHING, METEO, SPECIAL
        end

        if_self_dead
                kill_monsters ALL, FADE_HORIZONTAL
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; pugs
AIScript::_255:
        if_self_in_slot MONSTER_3
        if_battle_var_greater 36, 8
                attack SPECIAL
                set_monster_var 0
                kill_monsters_wait MONSTER_3, MATERIALIZE
                move_back_64 MONSTER_3
                show_monsters MONSTER_3, MATERIALIZE
                end_if
        if_self_in_slot MONSTER_3
                move_forward_fast MONSTER_3
                attack BATTLE
                add_monster_var 1
                end_if
        if_self_in_slot MONSTER_4
        if_battle_var_greater 36, 8
                attack SPECIAL
                set_monster_var 0
                kill_monsters_wait MONSTER_4, MATERIALIZE
                move_back_64 MONSTER_4
                show_monsters MONSTER_4, MATERIALIZE
                end_if
        if_self_in_slot MONSTER_4
                move_forward_fast MONSTER_4
                attack BATTLE
                add_monster_var 1
                end_if
        if_self_in_slot MONSTER_5
        if_battle_var_greater 36, 8
                attack SPECIAL
                set_monster_var 0
                kill_monsters_wait MONSTER_5, MATERIALIZE
                move_back_64 MONSTER_5
                show_monsters MONSTER_5, MATERIALIZE
                end_if
        if_self_in_slot MONSTER_5
                move_forward_fast MONSTER_5
                attack BATTLE
                add_monster_var 1
                end_if
        end

        if_self_dead
                kill_monsters SELF, FADE_HORIZONTAL
                end_if
        if_self_in_slot MONSTER_3
        if_cmd FIGHT
                add_battle_var 0, 1
                if_battle_var_greater 36, 2
                if_battle_var_greater 0, 3
                        set_battle_var 0, 0
                        move_back_fast MONSTER_3
                        sub_monster_var 1
                        end_if
        if_self_in_slot MONSTER_4
        if_cmd FIGHT
                add_battle_var 1, 1
                if_battle_var_greater 36, 2
                if_battle_var_greater 1, 3
                        set_battle_var 1, 0
                        move_back_fast MONSTER_4
                        sub_monster_var 1
                        end_if
        if_self_in_slot MONSTER_5
        if_cmd FIGHT
                add_battle_var 2, 1
                if_battle_var_greater 36, 2
                if_battle_var_greater 2, 3
                        set_battle_var 2, 0
                        move_back_fast MONSTER_5
                        sub_monster_var 1
                        end_if
        if_cmd MAGIC
                set_target PREV_ATTACKER
                attack PEARL
                end_retal

; ------------------------------------------------------------------------------

; whelk
AIScript::_256:
        if_battle_switch_clr 3, 0
                toggle_battle_switch 3, 0
                battle_event $05
                end_if
        if_monster_timer 10
        if_monsters_dead MONSTER_2
                dlg $05
; Gruuu……
                show_monsters MONSTER_2, FADE_UP
                reset_monster_timer
                end_if
        if_monster_timer 10
        if_monsters_alive MONSTER_2
                dlg $05
; Gruuu……
                kill_monsters MONSTER_2, FADE_DOWN
                reset_monster_timer
                end

        if_self_dead
                boss_death
                end_if
        if_hit
                set_target NOTHING
                attack MEGA_VOLT
                end_if
        end_retal

; ------------------------------------------------------------------------------

; presenter
AIScript::_257:
        if_battle_switch_set 0, 0
                attack NOTHING, MAGNITUDE8, MAGNITUDE8
                end_if
        attack NOTHING, BATTLE, BATTLE
        wait
        attack NOTHING, MEGA_VOLT, BLOW_FISH
        end

        if_battle_switch_clr 3, 0
        if_self_dead
                set_battle_switch 3, 0
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, GIGA_VOLT
                end_retal

; ------------------------------------------------------------------------------

; vargas
AIScript::_259:
        if_battle_switch_set 0, 0
        if_battle_switch_clr 0, 4
        if_status_clr SABIN, CONDEMNED
                attack SPECIAL
                dlg $12
; Phew…
; I tire of this!
                set_battle_switch 0, 4
                end_if
        if_battle_switch_set 0, 4
        if_battle_switch_clr 0, 2
        if_status_set SABIN, CONDEMNED
                set_battle_switch 0, 2
                dlg $43
; Come on, SABIN!
; There’s no going back!
                end_if
        if_monster_timer 50
                reset_monster_timer
                dlg $0a
; Come on. What’s the matter?
                attack BATTLE
                attack BATTLE
                end_if
        attack BATTLE
        wait
        attack GALE_CUT, GALE_CUT, GALE_CUT
        wait
        attack BATTLE
        end

        if_self_dead
                boss_death
                end_if
        if_attack PUMMEL
                battle_event $09
                kill_monsters ALL, FADE_HORIZONTAL
                end_if
        if_hit
        if_hp SELF, 10880
        if_battle_switch_clr 0, 0
                set_battle_switch 0, 0
                dlg $42
; Enough!!
; Off with ya now!
                battle_event $07
                end_if
        if_hit
        if_battle_switch_set 0, 0
        if_battle_switch_clr 0, 1
        if_hp SELF, 10368
                battle_event $08
                set_battle_switch 0, 1
                end_if
        end_retal

; ------------------------------------------------------------------------------

; tunnelarmr
; OT6 (#561, wt/v051-tg-wob1; docs/design/bosses-wob.md block 5): its
; telegraph, the one Celes's Runic answers.  The fuse block comes first, so
; that no other block (the low-HP rotation) can take the move's turn
; (ot6_fuse.asm, the idiom): its rotation's second turn arms it (monster
; switch 0), the next says "Laser charges!" and glows, and the turn after it
; is TekLaser on the whole party (its own laser, Runic-absorbable).  A break
; in between clears the switch: the rotation starts over from its first turn.
; Below the fuse block everything is vanilla's, the Runic tutorial
; (battle_event $10) included, but for the arming switch.
AIScript::_260:
        if_monster_switch_set 0
                dlg $92
; Laser charges!
                short_glow MONSTER_1
                wait
Ot6FuseTunnelArmr:              ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                set_target ALL_CHARS
                attack TEK_LASER
                end_if
        if_battle_switch_clr 0, 0
                battle_event $10
                toggle_battle_switch 0, 0
                end_if
        if_hp SELF, 384
                set_target NOTHING
                attack BATTLE, FIRE, BATTLE
                wait
                set_target NOTHING
                attack TEK_LASER, SPECIAL, BOLT
                end_if
        attack BATTLE, BOLT, FIRE
        wait
        attack POISON, SPECIAL, FIRE
        set_monster_switch 0    ; ot6: arms the fuse block (above)
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; ghosttrain
; OT6 (bosses-wob.md block 8, wt/v051-tg-wob2): Evil Toot is its telegraph.  Vanilla tooted on the turn its
; count of ordinary turns (battle variable 3) reached 2, with two or more of the party standing.  Here those
; conditions ARM the fuse a turn ahead, on a turn the train spends on its ordinary attacks (the count read one
; earlier, so the announce lands on the turn vanilla's toot did): "Whistle blows!" (battle dialogue $99) and a
; glow announce it on the next turn, a second glowing turn follows (the fuse is two of its turns, AtmaWeapon's
; length: the lab's party broke a full gauge in two of the train's turns, wt/v051-tg-wob2), and Evil Toot comes on
; the turn after that.  The party count is
; tested where the fuse is armed, not on the fuse block, whose only condition is monster switch 0: a member
; felled between the announce and the toot cannot drop an announced move (ot6_fuse.asm, the idiom).  A break
; in between cancels it: switch 0 and the count go (Ot6FuseTbl), so two of its turns earn it again.  The
; opening turn, Acid Rain's clock and the ordinary turns are vanilla's.
AIScript::_262:
        if_battle_switch_clr 0, 0
                toggle_battle_switch 0, 0
                attack BATTLE, SPECIAL, EVIL_TOOT
                end_if
        if_monster_switch_set 0
                dlg $99
; Whistle blows!
                short_glow MONSTER_1
                wait
Ot6FuseGhostTrain:              ; the fuse is lit from here (Ot6FuseTbl's row)
                short_glow MONSTER_1
                wait
Ot6FuseGhostTrainFire:          ; ... to here, the turn that fires it
                clr_monster_switch 0    ; the trigger's clears first, then the
                set_battle_var 3, 0     ;   move (ot6_fuse.asm, the idiom)
                attack EVIL_TOOT
                end_if
        if_battle_var_greater 3, 1
        if_num_chars 2
                attack BATTLE, BATTLE, SPECIAL
                attack BATTLE, BATTLE, SPECIAL
                set_monster_switch 0
                end_if
        if_monster_timer 15
                reset_monster_timer
                attack ACID_RAIN, ACID_RAIN, SCAR_BEAM
                end_if
        attack BATTLE, BATTLE, SPECIAL
        attack BATTLE, BATTLE, SPECIAL
        add_battle_var 3, 1
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; dadaluma
; OT6 (bosses-wob.md block 11, wt/v052-tg-wob2): his leap is his telegraph.  Vanilla jumped once the party had
; used Magic on him three times (battle variable 2, his counter's tally) and he was not Slowed: a fan of knives at
; the whole party, then, on his next turn, Jump.  The knife turn now ARMS the fuse (monster switch 0); "He crouches!"
; (battle dialogue $93) and a glow announce it on his next turn, and Jump comes on the turn after.  A break
; between the line and the leap cancels it: switch 0 and the tally go (Ot6FuseTbl, OT6_FUSE_VAR2), so three more
; spells earn it again.  The move's turn clears the tally first, as vanilla's did after the leap (ot6_fuse.asm, the
; idiom).  The fuse block comes first, so his clock, his potions and his Fight count cannot take the leap's turn.
AIScript::_263:
        if_monster_switch_set 0
                dlg $93
; He crouches!
                short_glow MONSTER_1
                wait
Ot6FuseDadaluma:                ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                set_battle_var 2, 0     ;   move (ot6_fuse.asm, the idiom)
                set_target RAND_CHAR
                cmd JUMP
                end_if
        if_status_clr SELF, SILENCE
        if_monster_timer 30
                reset_monster_timer
                if_monsters_dead {MONSTER_2, MONSTER_3}
                        sfx 184, 64
                        restore_monsters {MONSTER_2, MONSTER_3}, SIDE
                        end_if
        if_battle_switch_clr 0, 0
        if_hp SELF, 1920
                set_target SELF
                use_item POTION, TONIC
                use_item POTION, TONIC
                use_item POTION, TONIC
                attack SAFE
                set_battle_switch 0, 0
                end_if
        if_battle_var_greater 3, 4
                set_target RAND_CHAR
                throw_item DIRK, MITHRILKNIFE
                set_target RAND_CHAR
                throw_item DIRK, MITHRILKNIFE
                set_battle_var 3, 0
                end_if
        if_battle_var_greater 2, 2
        if_status_clr SELF, SLOW
                set_target ALL_CHARS
                throw_item DIRK, MITHRILKNIFE
                set_monster_switch 0    ; ot6: arms the fuse block (above); vanilla's next
                end_if                  ;   turn, Jump, is the fuse's move
        set_target NOTHING
        attack BATTLE, BATTLE, SHOCK_WAVE
        wait
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        if_cmd FIGHT
                add_battle_var 3, 1
                attack NOTHING, NOTHING, BATTLE
                end_if
        if_cmd MAGIC
                add_battle_var 2, 1
                set_target RAND_CHAR
                end_if
        if_cmd STEAL
                cmd STEAL
                end_retal

; ------------------------------------------------------------------------------

; shiva
; OT6 (bosses-wob.md block 13, wt/v052-tg-wob2): Ice 2 on the party is her telegraph, as Fire 2 is Ifrit's (_265).
; Her rotation's second turn arms it (battle switch 1: her monster variable is her counter's tally of spells, and
; battle variable 0 is free in this fight); "It inhales!" (battle dialogue $94, Ifrit's line) and a glow announce it
; on her next turn, and Ice 2 on every member follows on the turn after.  A break in between clears the switch
; (Ot6FuseTbl): the rotation starts over from its first turn.  The fuse block comes first, so the swap (six hits)
; and the Rflect block wait until it has fired; each sibling runs its own fuse, on its own turns.  Below it
; everything is vanilla's but the arming switch, and Ice 2, which her rotation no longer picks: it comes only
; announced, so the line always means it.
AIScript::_264:
        if_battle_switch_set 0, 1
                dlg $94
; It inhales!
                short_glow MONSTER_2
                wait
Ot6FuseShiva:                   ; the fuse is lit here (Ot6FuseTbl's row)
                clr_battle_switch 0, 1  ; the trigger's clear first, then the move
                set_target ALL_CHARS
                attack ICE_2
                end_if
        if_battle_var_greater 3, 5
                set_battle_var 3, 0
                kill_monsters_wait MONSTER_2, MATERIALIZE
                show_monsters MONSTER_1, MATERIALIZE
                kill_monsters MONSTER_2, INSTANT
                end_if
        if_battle_var_greater 36, 3
                set_monster_var 0
                kill_monsters_wait MONSTER_2, MATERIALIZE
                show_monsters MONSTER_4, MATERIALIZE
                set_target RAND_CHAR
                attack RFLECT
                kill_monsters_wait MONSTER_4, MATERIALIZE
                show_monsters MONSTER_2, MATERIALIZE
                kill_monsters MONSTER_4, INSTANT
                end_if
        set_target NOTHING
        attack ICE, ICE, ICE            ; ot6: Ice 2 comes only announced (vanilla
        wait                            ;   ICE, ICE, ICE_2 ...
        attack ICE, ICE, BLIZZARD       ;   ... and ICE, ICE_2, BLIZZARD)
        set_battle_switch 0, 1  ; ot6: arms the fuse block (above)
        end

        if_self_dead
                dlg $1b
; Who’re you…?
                restore_monsters {MONSTER_1, MONSTER_2}, INSTANT
                dlg $1c
; I sensed a kindred spirit…
                dlg $1d
; You have Ramuh’s power…?
; Wait!
; We’re…
; Espers…
                end_battle
                end_if
        if_cmd MAGIC
                attack NOTHING, NOTHING, ICE
                add_monster_var 1
                add_battle_var 3, 1
                end_if
        if_hit
                add_battle_var 3, 1
                attack NOTHING, NOTHING, ICE
                end_retal

; ------------------------------------------------------------------------------

; ifrit
; OT6 (bosses-wob.md block 13, wt/v052-tg-wob2): Fire 2 on the party is his telegraph, as Ice 2 is Shiva's (_264).
; His rotation's second turn arms it (battle switch 0: his monster variable is his counter's tally of spells);
; "It inhales!" (battle dialogue $94) and a glow announce it on his next turn, and Fire 2 on every member follows
; on the turn after.  A break in between clears the switch (Ot6FuseTbl): the rotation starts over from its first
; turn.  The fuse block comes first, so the swap (six hits)
; and the Fire 3 block wait until it has fired.  Below it everything is vanilla's but the arming switch, and Fire 2,
; which his rotation no longer picks: it comes only announced, so the line always means it.
AIScript::_265:
        if_battle_switch_set 0, 0
                dlg $94
; It inhales!
                short_glow MONSTER_1
                wait
Ot6FuseIfrit:                   ; the fuse is lit here (Ot6FuseTbl's row)
                clr_battle_switch 0, 0  ; the trigger's clear first, then the move
                set_target ALL_CHARS
                attack FIRE_2
                end_if
        if_battle_var_greater 3, 5
                set_battle_var 3, 0
                kill_monsters_wait MONSTER_1, MATERIALIZE
                show_monsters MONSTER_2, MATERIALIZE
                kill_monsters MONSTER_1, INSTANT
                end_if
        if_battle_var_greater 36, 3
                set_monster_var 0
                kill_monsters_wait MONSTER_1, MATERIALIZE
                show_monsters MONSTER_3, MATERIALIZE
                set_target RAND_CHAR
                attack FIRE_3
                kill_monsters_wait MONSTER_3, MATERIALIZE
                show_monsters MONSTER_1, MATERIALIZE
                kill_monsters MONSTER_3, INSTANT
                end_if
        attack BATTLE, FIRE, FIRE
        wait
        attack BATTLE, BLAZE, FIRE      ; ot6: Fire 2 comes only announced (vanilla
        add_battle_var 2, 1             ;   BATTLE, BLAZE, FIRE_2)
        set_battle_switch 0, 0  ; ot6: arms the fuse block (above)
        end

        if_self_dead
                dlg $1c
; I sensed a kindred spirit…
                restore_monsters {MONSTER_1, MONSTER_2}, INSTANT
                dlg $1b
; Who’re you…?
                dlg $1d
; You have Ramuh’s power…?
; Wait!
; We’re…
; Espers…
                end_battle
                end_if
        if_cmd MAGIC
                add_monster_var 1
                add_battle_var 3, 1
                attack NOTHING, NOTHING, FIRE
                end_if
        if_hit
                add_battle_var 3, 1
                attack NOTHING, NOTHING, FIRE
                end_retal

; ------------------------------------------------------------------------------

; number 024
; OT6 (bosses-wob.md block 14, wt/v052-tg-wob2): the wall's spell is his telegraph.  His clock's WallChange (the
; monster timer at 30) now ARMS the fuse (monster switch 0).  On his next turn, if the wall he wears is one whose
; vanilla answer holds a tier-2 spell -- weak to fire (Ice 2), to ice (Fire 2) or to water (Bolt 2) -- he says
; "Its wall glows!" (battle dialogue $95), glows and holds the
; wall (monster switch 1: his counters change no wall while it is set), and the spell, on the whole party, comes
; on the turn after.  On any other wall the arming lapses on that turn (each later block clears switch 0).  The
; wall is held because a fuse block's conditions are tested again on the move's turn: a wall changed in between
; would drop an announced spell.  A break in between clears both switches (Ot6FuseTbl): the next WallChange of his
; clock arms it again.  The three fuse blocks come first, so his clock, "System error!" and his wall's ordinary
; turns cannot take the spell's turn.  His ordinary turns on those three walls cast the tier-1 spell where vanilla
; could pick the tier 2: the tier 2 comes only announced.
AIScript::_266:
        if_monster_switch_set 0
        if_weak_element SELF, FIRE
                dlg $95
; Its wall glows!
                short_glow MONSTER_1
                set_monster_switch 1    ; the wall holds until the spell
                wait
Ot6FuseN024Ice:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                clr_monster_switch 1    ;   move (ot6_fuse.asm, the idiom)
                set_target ALL_CHARS
                attack ICE_2
                end_if
        if_monster_switch_set 0
        if_weak_element SELF, ICE
                dlg $95
; Its wall glows!
                short_glow MONSTER_1
                set_monster_switch 1    ; the wall holds until the spell
                wait
Ot6FuseN024Fire:                ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                clr_monster_switch 1    ;   move (ot6_fuse.asm, the idiom)
                set_target ALL_CHARS
                attack FIRE_2
                end_if
        if_monster_switch_set 0
        if_weak_element SELF, WATER
                dlg $95
; Its wall glows!
                short_glow MONSTER_1
                set_monster_switch 1    ; the wall holds until the spell
                wait
Ot6FuseN024Bolt:                ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                clr_monster_switch 1    ;   move (ot6_fuse.asm, the idiom)
                set_target ALL_CHARS
                attack BOLT_2
                end_if
        if_monster_timer 30
                reset_monster_timer
                attack WALLCHANGE
                add_battle_var 3, 1
                set_monster_switch 0    ; ot6: arms the fuse blocks (above)
                end_if
        if_battle_var_greater 3, 3
                clr_monster_switch 0    ; ot6: an armed fuse lapses on any wall
                dlg $00
; System error!
                set_target SELF
                attack SUN_BATH, ICE_RABBIT, SCAN
                wait
                set_target SELF
                attack SUN_BATH, ICE_RABBIT, SCAN
                wait
                set_target SELF
                attack SUN_BATH, ICE_RABBIT, SCAN
                set_battle_var 3, 0
                end_if
        if_weak_element SELF, FIRE
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack ICE, ICE, ICE    ; ot6: Ice 2 comes only announced (ICE_2)
                end_if
        if_weak_element SELF, ICE
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack FIRE, FIRE, FIRE_BALL    ; ot6: Fire 2 comes only announced (FIRE_2)
                end_if
        if_weak_element SELF, LIGHTNING
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack AQUA_RAKE, ACID_RAIN, ACID_RAIN
                end_if
        if_weak_element SELF, POISON
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack CURE, CURE, CURE_2
                end_if
        if_weak_element SELF, WIND
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack MAGNITUDE8, MAGNITUDE8, CAVE_IN
                end_if
        if_weak_element SELF, HOLY
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack BATTLE, BATTLE, R_POLARITY
                end_if
        if_weak_element SELF, EARTH
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack SONIC_BOOM, GALE_CUT, GALE_CUT
                end_if
        if_weak_element SELF, WATER
                set_target NOTHING
                clr_monster_switch 0    ; ot6: an armed fuse lapses here
                attack BOLT, BOLT, BOLT ; ot6: Bolt 2 comes only announced (BOLT_2)
                end_if
        attack BATTLE, BATTLE, SPECIAL
        clr_monster_switch 0    ; ot6: an armed fuse lapses here
        end

        if_self_dead
                boss_death
                end_if
        if_element FIRE
        if_weak_element SELF, FIRE
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element ICE
        if_weak_element SELF, ICE
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element LIGHTNING
        if_weak_element SELF, LIGHTNING
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element POISON
        if_weak_element SELF, POISON
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element WIND
        if_weak_element SELF, WIND
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element HOLY
        if_weak_element SELF, HOLY
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element EARTH
        if_weak_element SELF, EARTH
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_element WATER
        if_weak_element SELF, WATER
        if_monster_switch_clr 1         ; ot6: the wall holds while his spell is named
                add_battle_var 3, 1
                attack WALLCHANGE
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; number 128
; OT6 (bosses-wob.md block 15, wt/v052-tg-wob2): Atomic Ray is his telegraph, and a falling blade its trigger.  Each
; blade's death (its `if_self_dead` block, _319 and _320) now sets battle switch 0; on the body's next turn "Its core
; heats!" (battle dialogue $97) and a glow announce the ray, and Atomic Ray on the whole party comes on the turn
; after, whatever the blades do meanwhile (the fuse block's only condition is the switch: an announced ray always
; comes).  A break in between clears the switch (Ot6FuseTbl): another blade has to fall.  The fuse block comes
; first, so neither his Haste nor either rotation can take the ray's turn.  Atomic Ray comes only announced: his
; sweep alone (both blades down) no longer picks it (Gale Cut and Shock Wave in its place; vanilla's sweep needs
; an alone turn, which the blades' regrowth makes rare).  Everything else is vanilla's.
AIScript::_267:
        if_battle_switch_set 0, 0
                dlg $97
; Its core heats!
                short_glow MONSTER_1
                wait
Ot6FuseN128:                    ; the fuse is lit here (Ot6FuseTbl's row)
                clr_battle_switch 0, 0  ; the trigger's clear first, then the move
                set_target ALL_CHARS
                attack ATOMIC_RAY
                end_if
        if_monster_switch_clr 0
        if_num_monsters 1
        if_status_clr SELF, HASTE
                set_target SELF
                attack HASTE
                set_monster_switch 0
                end_if
        if_num_monsters 1
                attack BATTLE, GALE_CUT, GALE_CUT       ; ot6: was BATTLE, GALE_CUT, ATOMIC_RAY
                wait
                attack BLASTER, SHOCK_WAVE, SHOCK_WAVE  ; ot6: was BLASTER, ATOMIC_RAY, SHOCK_WAVE
                end_if
        attack BATTLE, BATTLE, ICE
        wait
        attack BATTLE, SPECIAL, NET
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; inferno
; OT6 (bosses-wor.md block 24, #561): its arms guard the engine (Ot6GuardTbl, ot6_break.asm: while Rough and Striker both stand
; unbroken nothing takes its last shield).  Its first turn says so, "Its arms guard its last shield!" (battle dialogue $AA), with
; the attack its rotation opens with.  The rest is vanilla's, and so are the arms' scripts.
AIScript::_268:
        if_monster_switch_clr 1         ; ot6: once
                set_monster_switch 1
                dlg $aa
; Its arms guard its last shield!
                attack BOLT_2, ATOMIC_RAY, ATOMIC_RAY
                end_if
        if_battle_timer 30
        if_monsters_alive {MONSTER_1, MONSTER_2, MONSTER_4}
                attack DELTA_HIT
                reset_battle_timer
                end_if
        if_monster_switch_clr 0
        if_num_monsters 1
        if_status_clr SELF, HASTE
                set_target SELF
                attack TEKBARRIER
                set_monster_switch 0
                end_if
        if_num_monsters 2
                attack BOLT_3, BOLT_3, METEOR
                end_if
        attack BOLT_2, ATOMIC_RAY, ATOMIC_RAY
        wait
        attack GIGA_VOLT, GIGA_VOLT, ATOMIC_RAY
        wait
        attack BOLT_2, ATOMIC_RAY, SHOCK_WAVE
        wait
        attack BOLT_2, ATOMIC_RAY, SHOCK_WAVE
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; crane (left, $010D)
; OT6 (bosses-wob.md block 16, wt/v052-tg-wob2): the quake is each Crane's telegraph, on its own clock.  Vanilla
; quaked (Magnitude8, "The crane shook the deck!") on whichever Crane's turn came once the battle timer reached 60,
; one quake for the pair a cycle.  Now each Crane's own timer arms it, the left Crane's at 60 (vanilla's length)
; and the right's at 90, on one of its ordinary turns (monster switch 1); "Deck groans!" (battle dialogue $9C) and a
; glow announce it on its next turn, and the quake follows on the turn after.  A break in between cancels that
; Crane's quake: switch 1 goes and its clock restarts (Ot6FuseTbl), and the other Crane's clock runs on.  The
; clock's reset and the switch come before the quake (ot6_fuse.asm, the idiom); the fuse block comes first, so the
; sibling's spell and the alone TekBarrier wait.  The element charges (Giga Volt, Fire 3) are vanilla's.
AIScript::_269:
        if_monster_switch_set 1
                dlg $9c
; Deck groans!
                short_glow MONSTER_1
                wait
Ot6FuseCraneL:                  ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 1    ; the trigger's clears first, then the
                reset_monster_timer     ;   move (ot6_fuse.asm, the idiom)
                dlg $1f
; The crane shook the deck!
                attack MAGNITUDE8
                end_if
        if_battle_var_greater 1, 3
                set_battle_var 1, 0
                set_target MONSTER_SLOT_2
                attack FIRE_2
                end_if
        if_monster_switch_clr 0
        if_num_monsters 1
                set_target SELF
                attack TEKBARRIER
                set_monster_switch 0
                end_if
        if_monster_timer 60
                attack BATTLE, BOLT, BOLT
                set_monster_switch 1    ; ot6: arms the fuse block (above)
                end_if
        attack BATTLE, BOLT, BOLT
        wait
        attack BATTLE, BOLT_2, SPECIAL
        end

        if_element LIGHTNING
        if_battle_var_greater 3, 2
                dlg $31
; Electrified LV 3
                dlg $26
; Unleashed electric energy!
                set_battle_var 3, 0
                set_target ALL_CHARS
                attack GIGA_VOLT
                end_if
        if_element LIGHTNING
        if_battle_var_greater 3, 1
                add_battle_var 3, 1
                dlg $2d
; Electrified LV 2
                end_if
        if_element LIGHTNING
        if_battle_var_greater 3, 0
                add_battle_var 3, 1
                dlg $2c
; Electrified LV 1
                end_if
        if_hit
                add_battle_var 1, 1
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; crane (right, $010E)
; OT6 (bosses-wob.md block 16, wt/v052-tg-wob2): as the left Crane (_269), on its own clock, at 90.
AIScript::_270:
        if_monster_switch_set 1
                dlg $9c
; Deck groans!
                short_glow MONSTER_2
                wait
Ot6FuseCraneR:                  ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 1    ; the trigger's clears first, then the
                reset_monster_timer     ;   move (ot6_fuse.asm, the idiom)
                dlg $1f
; The crane shook the deck!
                attack MAGNITUDE8
                end_if
        if_battle_var_greater 0, 3
                set_battle_var 0, 0
                set_target MONSTER_SLOT_1
                attack BOLT_2
                end_if
        if_monster_switch_clr 0
        if_num_monsters 1
                set_target SELF
                attack TEKBARRIER
                set_monster_switch 0
                end_if
        if_monster_timer 90
                attack BATTLE, FIRE, FIRE
                set_monster_switch 1    ; ot6: arms the fuse block (above)
                end_if
        attack BATTLE, FIRE, FIRE
        wait
        attack BATTLE, FIRE_2, SPECIAL
        end

        if_element FIRE
        if_battle_var_greater 2, 2
                dlg $47
; Heat source LV 3
                dlg $32
; Unleashed thermal energy!
                set_battle_var 2, 0
                set_target ALL_CHARS
                attack FIRE_3
                end_if
        if_element FIRE
        if_battle_var_greater 2, 1
                add_battle_var 2, 1
                dlg $46
; Heat source LV 2
                end_if
        if_element FIRE
        if_battle_var_greater 2, 0
                add_battle_var 2, 1
                dlg $33
; Heat source LV 1
                end_if
        if_hit
                add_battle_var 0, 1
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; umaro
AIScript::_271:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, BATTLE, BLIZZARD
        end

        if_self_dead
                boss_death
                end_if
        if_element FIRE
                set_target NOTHING
                attack NOTHING, SPECIAL, BLIZZARD
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; umaro
; OT6 (bosses-wor.md block 9, wt/v052-tg-wor1): the Green Cherry is announced, and a break denies it.  Vanilla ate it
; on his first turn under 10,240 HP.  Now that turn says "He digs out a Green Cherry!" (battle dialogue $A4) with
; vanilla's red flash, a turn of its own, and sets battle switch 2 (his monster variable is his tally of spells and
; shares its byte with his monster switches); the cherry comes on his next turn: the fire block, which stands first,
; takes that turn whatever his HP reads then.  A break in between cancels it and the cherry is gone for the fight
; (Ot6FuseTbl: battle switch 2 cleared and battle switch 0, vanilla's "eaten", set: OT6_FUSE_SETB0).  The Jump at
; three spells, the counters and a Green Cherry used on him are vanilla's (a cherry used on him once battle switch 0
; is set does nothing: its counter block stands behind that switch).
AIScript::_272:
        if_battle_switch_set 0, 2       ; ot6: the cherry announced (below) is eaten
                clr_battle_switch 0, 2  ;   the trigger's clear and the once-flag
                set_battle_switch 0, 0  ;   first, then the move
                set_target SELF
                use_item GREEN_CHERRY
                flash_red MONSTER_1
                dlg $49
; Power 100 times up!
; Defense up
; Mag Def up
; Speed up
; Recovery up
                set_status PROTECT
                set_status SHELL
                set_status HASTE
                set_status REGEN
                end_if
        if_battle_switch_clr 0, 0
        if_battle_switch_clr 0, 1
        if_hp SELF, 10240
                flash_red MONSTER_1
                dlg $a4
; He digs out a Green Cherry!
                set_battle_switch 0, 2  ; ot6: the fire block (above) takes his next turn
                wait
Ot6FuseUmaro:                   ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_battle_var_greater 36, 3
                cmd JUMP
                set_monster_var 0
                end_if
        if_num_chars 2
        if_monster_timer 40
                reset_monster_timer
                attack SNOWBALL, SURGE, LODE_STONE
                end_if
        if_num_chars 2
                attack BATTLE, BATTLE, BLIZZARD
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        if_battle_switch_clr 0, 0
        if_battle_switch_clr 0, 1
        if_item GREEN_CHERRY
                flash_red MONSTER_1
                dlg $49
; Power 100 times up!
; Defense up
; Mag Def up
; Speed up
; Recovery up
                set_status PROTECT
                set_status SHELL
                set_status HASTE
                set_status REGEN
                set_battle_switch 0, 1
                end_if
        if_cmd MAGIC
                add_monster_var 1
                end_if
        if_element FIRE
                attack NOTHING, SPECIAL, BLIZZARD
                end_if
        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; guardian
AIScript::_273:
        if_battle_switch_clr 0, 0
                invincible_on SELF
                dlg $30
; Won’t let you pass!!
                set_battle_switch 0, 0
                end_if
        end

        if_cmd FIGHT
        if_battle_var_greater 1, 2
                set_battle_var 1, 0
                dlg $2f
; No use!
                end_if
        if_cmd FIGHT
                add_battle_var 1, 1
                dlg $2e
; No use!
                attack BATTLE
                end_retal

; ------------------------------------------------------------------------------

; air force
AIScript::_275:
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 6
                kill_monsters MONSTER_4, TOP
                attack WAVECANNON
                set_battle_var 1, 0
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 5
                dlg $45
; Count 1!
                add_battle_var 1, 1
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 4
                dlg $3c
; Count 2!
                add_battle_var 1, 1
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 3
                dlg $3b
; Count 3!
                add_battle_var 1, 1
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 2
                dlg $3a
; Count 4!
                add_battle_var 1, 1
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 1
                dlg $39
; Count 5!
                add_battle_var 1, 1
                end_if
        if_battle_switch_set 0, 0
        if_battle_var_greater 1, 0
                restore_monsters MONSTER_4, SIDE
                set_status HASTE
                dlg $22
; Air Force launched a Speck.
; A Speck absorbs magic!
                dlg $38
; Count 6!
                add_battle_var 1, 1
                end_if
        if_num_monsters 2
                attack TEK_LASER, DIFFUSER, NOTHING
                end_if
        attack TEK_LASER, TEK_LASER, NOTHING
        end

        if_self_dead
                boss_death
                end_if
        end_retal

; ------------------------------------------------------------------------------

; tritoch
AIScript::_276:
        battle_event $04
        end_battle
        end

        end_retal

; ------------------------------------------------------------------------------

; tritoch
AIScript::_277:
        battle_event $12
        end_battle
        end

        end_retal

; ------------------------------------------------------------------------------

; flameeater
; OT6 (bosses-wob.md block 18, wt/v052-tg-wob3): Fire Ball is its telegraph.  The last turn of its rotation of three
; now ARMS the fuse (monster switch 2: switches 0 and 1 are its opening and its Bomblet calls); "It swells with
; flame!" (battle dialogue $9D) and a glow announce it on its next turn, and Fire Ball on the whole party comes on the
; turn after.  A break in between cancels it (Ot6FuseTbl: switch 2 goes): the rotation's three turns earn it again.
; (A first cut armed it from its counter when fire struck it; an absorbed spell starts no counter, so the fuse never
; armed: build/attempts/wt/v052-tg-wob3/regen2/suites/battle_flameeater-red.log.)  The fuse block comes first, so
; neither its clock, its Reflect nor its Bomblet calls can take the Fire Ball's turn.  Fire Ball comes only
; announced: its rotation casts Fire where vanilla could pick it.  Everything else is vanilla's.
AIScript::_278:
        if_monster_switch_set 2
                dlg $9d
; It swells with flame!
                short_glow MONSTER_1
                wait
Ot6FuseFlameEater:              ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 2    ; the trigger's clear first, then the move
                set_target ALL_CHARS
                attack FIRE_BALL
                end_if
        if_monster_switch_clr 0
                set_monster_switch 0
                attack BOMBLET
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5, MONSTER_6}, SMOKE
                end_if
        if_monster_timer 15
                reset_monster_timer
                add_battle_var 3, 1
                if_battle_var_greater 3, 6
                        set_battle_var 3, 0
                        end_if
        if_battle_var_greater 2, 6
        if_status_clr SELF, REFLECT
                set_target SELF
                attack SAFE
                attack RFLECT
                set_battle_var 2, 0
                end_if
        if_monster_switch_clr 1
        if_num_monsters 1
        if_battle_var_greater 3, 5
                attack BOMBLET
                restore_monsters MONSTER_2, SMOKE
                set_monster_switch 1
                end_if
        if_monster_switch_clr 1
        if_num_monsters 1
        if_battle_var_greater 3, 4
                attack BOMBLET
                restore_monsters {MONSTER_3, MONSTER_6}, SMOKE
                set_monster_switch 1
                end_if
        if_monster_switch_clr 1
        if_num_monsters 1
        if_battle_var_greater 3, 3
                attack BOMBLET
                restore_monsters {MONSTER_3, MONSTER_4, MONSTER_5, MONSTER_6}, SMOKE
                set_monster_switch 1
                end_if
        if_monster_switch_clr 1
        if_num_monsters 1
        if_battle_var_greater 3, 2
                attack BOMBLET
                restore_monsters {MONSTER_3, MONSTER_5, MONSTER_6}, SMOKE
                set_monster_switch 1
                end_if
        if_monster_switch_clr 1
        if_num_monsters 1
        if_battle_var_greater 3, 1
                attack BOMBLET
                restore_monsters {MONSTER_4, MONSTER_6}, SMOKE
                set_monster_switch 1
                end_if
        if_status_set SELF, REFLECT
                attack FIRE_2, FIRE_3, FIRE_2
                add_battle_var 3, 1
                clr_monster_switch 1
                end_if
        attack FIRE, NOTHING, FIRE
        wait
        attack FIRE, FIRE, FIRE         ; ot6: Fire Ball comes only announced (vanilla
        wait                            ;   FIRE, FIRE_BALL, FIRE_BALL ...
        attack FIRE, FIRE, NOTHING      ;   ... and FIRE, FIRE_BALL, NOTHING)
        clr_monster_switch 1
        set_monster_switch 2    ; ot6: arms the fuse block (above)
        end

        if_self_dead
                boss_death
                end_if
        if_attack DEMI, QUARTR
                set_target ALL_CHARS
                attack QUARTR, FLARE, QUARTR
                end_if
        if_hit
                add_battle_var 2, 1
                attack NOTHING, NOTHING, FIRE_2
                end_retal

; ------------------------------------------------------------------------------

; atmaweapon
AIScript::_279:
        if_monster_switch_clr 7
                dlg $85
; My name is Atma……
; I am pure energy…
; and as ancient as the cosmos.
; Feeble creatures, GO!
                set_monster_switch 7
                end_if
        if_monster_switch_set 0
                dlg $65
; Vast energy focused
                set_status SHELL
                set_status PROTECT
                set_status HASTE
                short_glow MONSTER_1
                attack NOTHING, NOTHING, NOTHING
                wait
Ot6FuseAtmaWeapon:              ; ot6: the fuse is lit from here (ot6_fuse.asm;
                                ;   a label, no byte)
                short_glow MONSTER_1
                attack NOTHING, NOTHING, NOTHING
                wait
Ot6FuseAtmaWeaponFire:          ; ot6: ... to here, the turn that fires it
                clr_monster_switch 0    ; ot6: vanilla cleared these after the
                clr_monster_switch 1    ;   move; a break that lands between
                long_glow MONSTER_1     ;   the two purges what is still queued
                set_target NOTHING      ;   (Ot6BrokenTurn), so the clears go
                attack FLARE_STAR       ;   first (ot6_fuse.asm, the idiom)
                end_if
        ; ot6 (bosses-wob.md block 21, wt/v052-tg-wob3): the last phase's fuse.  Under 6,144 HP vanilla's rotation no
        ; longer reaches Mind Blast, so the Flare Star above never comes again.  Now that rotation's second turn arms
        ; a second, faster fuse (monster switch 2): "Vast energy focused" (vanilla's line, $65) and a glow on its next
        ; turn, and Flare Star on the turn after, one turn of warning where the first gives two, and no Shell, Safe
        ; or Haste.  A break in between cancels it (Ot6FuseTbl's second row: switch 2 goes) and the rotation earns it
        ; again from its first turn.
        if_monster_switch_set 2
                dlg $65
; Vast energy focused
                short_glow MONSTER_1
                wait
Ot6FuseAtmaWeaponLow:           ; ot6: the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 2    ; the trigger's clear first, then the move
                long_glow MONSTER_1
                set_target NOTHING
                attack FLARE_STAR
                end_if
        if_hp SELF, 6144
                set_target NOTHING
                attack BATTLE, QUARTR, QUARTR
                wait
                set_target NOTHING
                attack RASP, W_WIND, BLAZE
                set_monster_switch 2    ; ot6: arms the last phase's fuse (above)
                end_if
        if_hp SELF, 12800
                set_target NOTHING
                attack BIO, QUAKE, METEO
                wait
                set_target NOTHING
                attack BATTLE, SPECIAL, SPECIAL
                wait
                set_target ALL_CHARS
                attack FIRE_2
                wait
                set_target NOTHING
                attack MIND_BLAST
                set_monster_switch 0
                set_monster_switch 1
                end_if
        attack BATTLE, FLARE, BATTLE
        wait
        attack FLARE, BATTLE, BLAZE
        end

        if_self_dead
                boss_death
                end_if
        if_hit
        if_monster_switch_clr 1
        if_hp SELF, 6144
                set_target NOTHING
                attack NOTHING, FLARE, NOTHING
                end_if
        end_retal

; ------------------------------------------------------------------------------

; nerapa
; OT6 (bosses-wob.md block 22, wt/v052-tg-wob3): Roulette is its telegraph.  Vanilla counted the party's Fights at it
; (its counter: a Battle back, and the tally) and, on its first turn with six counted, spun Roulette.  Now that turn
; says "The wheel turns!" (battle dialogue $9F) and glows, and Roulette comes on its next turn.  The tally is the fuse
; block's own condition (battle variable 3 now, vanilla 0, so that a break can clear it: OT6_FUSE_VAR3): it only
; climbs until the move's turn clears it.  A break in between cancels Roulette and clears the tally: six more Fights
; earn it again.  Fights that land on a Broken Nerapa count nothing (its counter holds an attack and is skipped
; while it is Broken, ot6_break.asm).  The fuse block comes first, so the Condemned opening and the rotation cannot
; take the spin's turn.  Everything else is vanilla's.
AIScript::_280:
        if_battle_var_greater 3, 6
                dlg $9f
; The wheel turns!
                short_glow MONSTER_1
                wait
Ot6FuseNerapa:                  ; the fuse is lit here (Ot6FuseTbl's row)
                set_battle_var 3, 0     ; the trigger's clear first, then the move
                attack ROULETTE
                end_if
        if_monster_switch_clr 0
                dlg $66
; Mwa ha ha……You can’t run!
                set_target CHAR_SLOT_1
                attack CONDEMNED
                set_target CHAR_SLOT_2
                attack CONDEMNED
                set_target CHAR_SLOT_3
                attack CONDEMNED
                set_target CHAR_SLOT_4
                attack CONDEMNED
                set_monster_switch 0
                end_if
        attack BATTLE, BATTLE, FIRE_2
        wait
        attack BATTLE, FIRE_BALL, FIRE_3
        wait
        attack BATTLE, BATTLE, FIRE_2
        end

        if_cmd FIGHT
                attack BATTLE, NOTHING, NOTHING
                add_battle_var 3, 1     ; ot6: the tally in battle variable 3 (vanilla 0)
                end_retal

; ------------------------------------------------------------------------------

; srbehemoth
AIScript::_281:
        if_status_set SELF, IMP
                set_target RAND_CHAR
                attack BATTLE
                attack BATTLE
                wait
                set_target RAND_CHAR
                attack BATTLE
                attack BATTLE
                wait
                set_target RAND_CHAR
                attack BATTLE
                attack BATTLE
                wait
                if_status_clr SELF, REFLECT
                        set_target SELF
                        attack IMP
                        end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_1, REFLECT
                set_target CHAR_SLOT_1
                attack SPECIAL
                dlg $5a
; Effect of “Rflect” vanished
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_2, REFLECT
                set_target CHAR_SLOT_2
                attack SPECIAL
                dlg $5a
; Effect of “Rflect” vanished
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_3, REFLECT
                set_target CHAR_SLOT_3
                attack SPECIAL
                dlg $5a
; Effect of “Rflect” vanished
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_4, REFLECT
                set_target CHAR_SLOT_4
                attack SPECIAL
                dlg $5a
; Effect of “Rflect” vanished
                set_monster_switch 0
                end_if
        if_hp SELF, 10240
                set_target NOTHING
                attack BATTLE, ICE_3, ICE_3
                wait
                set_target NOTHING
                attack BATTLE, METEO, PEARL
                wait
                set_target NOTHING
                attack BATTLE, ICE_2, METEO
                clr_monster_switch 0
                end_if
        attack PEARL, ICE_2, NOTHING
        wait
        attack BATTLE, ICE_3, NOTHING
        clr_monster_switch 0
        end

        if_monsters_dead MONSTER_1
                set_battle_switch 10, 0
                hide_monsters SELF, FADE_HORIZONTAL
                dlg $7c
; Enemy’s coming from behind!
                chars_right_to_left
                dlg $7d
; Another monster appeared!
                change_battle 424, INSTANT, RESTORE_MONSTERS
                set_battle_switch 0, 0
                end_if
        if_attack PEARL, FLARE
                set_target NOTHING
                attack METEO
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; kefka
AIScript::_282:
        if_monster_switch_clr 0
                target_off SELF
                set_monster_switch 0
                end_if
        if_battle_id 471
        if_num_monsters 1
                change_battle 512, SCROLL_BG, {RESTORE_MONSTERS, SCROLL_BG}
                end_if
        if_battle_id 512
        if_num_monsters 1
                change_battle 513, SCROLL_BG, {RESTORE_MONSTERS, SCROLL_BG}
                end_if
        if_battle_id 513
        if_num_monsters 1
                change_battle 514, KEFKA_ENTRY, {RESTORE_MONSTERS, SCROLL_BG}
                end_if
        end

        end_retal

; ------------------------------------------------------------------------------

; tentacle
; OT6 (bosses-wor.md block 1, wt/v052-tg-wor1): the Seize is announced.  Vanilla Seized a Slowed member at once, on
; the first turn of any Tentacle that found one.  Now that turn says "It coils to seize!" (battle dialogue $A0) and
; glows (the body that will Seize), a turn of its own, and Seize on that member's seat comes on the body's next turn,
; whatever becomes of the member's Slow meanwhile: the fire blocks (one a seat, monster switches 0-3) come first, so
; no other block can take the Seize's turn.  One body a member: the announce claims the seat as its script is read
; (if_seize_free's claim, the seat's monster switch, Ot6SeizeCond), and no body announces on a member another standing
; body has claimed, or on one that cannot be held (dead, stone, a zombie, gone, out of the fight, held already).  A
; break in between cancels it (Ot6FuseTbl's rows: the claim goes, $3240 forgotten); so does the member falling or
; leaving (Ot6SeizeFell, the HUD's poll, and the fire block's own test: the one cancel that is not a break); a body
; that dies with a claim claims nothing.  And every break of a Tentacle, lit or not, frees the member it holds
; (OT6_FUSE_RELEASE, Ot6FuseRelease: Discard's own release), so a held member acts again.  The rotation, the drain,
; Discard after 30 counts, the dying Discard and the counters are vanilla's.
AIScript::_283:
        if_monster_switch_set 0         ; ot6: the Seize announced on seat 1 (below)
        if_seize_free 1, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 0    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_1
                attack SEIZE
                end_if
        if_monster_switch_set 1         ; ot6: the Seize announced on seat 2 (below)
        if_seize_free 2, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 1    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_2
                attack SEIZE
                end_if
        if_monster_switch_set 2         ; ot6: the Seize announced on seat 3 (below)
        if_seize_free 3, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 2    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_3
                attack SEIZE
                end_if
        if_monster_switch_set 3         ; ot6: the Seize announced on seat 4 (below)
        if_seize_free 4, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 3    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_4
                attack SEIZE
                end_if
        if_monster_switch_set 7
        if_monster_timer 30
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_1, SLOW
        if_seize_free 1, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 0), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_4
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent11B_1:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_2, SLOW
        if_seize_free 2, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 1), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_4
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent11B_2:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_3, SLOW
        if_seize_free 3, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 2), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_4
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent11B_3:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_4, SLOW
        if_seize_free 4, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 3), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_4
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent11B_4:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
                reset_monster_timer
                attack SPECIAL, POISON, SPECIAL
                wait
                reset_monster_timer
                attack ENTWINE, ENTWINE, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, BIO, SPECIAL
                wait
                reset_monster_timer
                attack POISON, SPECIAL, ENTWINE
                end

        if_self_dead
        if_monster_switch_set 7
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; dullahan
; OT6 (bosses-wor.md block 2, wt/v052-tg-wor1): the hit counter is his telegraph.  Every blow that strikes him is
; counted (his counter, battle variable 3 now, vanilla 1, so that a break can clear it: OT6_FUSE_VAR3); on his first
; turn with eight counted, "Its blade rimes over!" (battle dialogue $A1) and a glow announce it, a turn of its own,
; and Absolute 0 comes on his next turn.  The count is the fuse block's own condition: it only climbs until the
; move's turn clears it.  A break in between cancels Absolute 0 and clears the count: eight more blows earn it again.
; Blows that land on a Broken Dullahan count nothing (a counter that only counts is skipped while he is Broken,
; ot6_break.asm).  Vanilla's combo at the count (N.Cross, Ice 2, then Absolute 0 one time in three on each of two
; turns) is now that line and one certain Absolute 0.  The fuse block comes first, so L? Pearl, Cure 2 and the
; rotation cannot take its turn.  Everything else is vanilla's.
AIScript::_284:
        if_battle_var_greater 3, 8
                dlg $a1
; Its blade rimes over!
                short_glow MONSTER_1
                wait
Ot6FuseDullahan:                ; the fuse is lit here (Ot6FuseTbl's row)
                set_battle_var 3, 0     ; the trigger's clear first, then the move
                attack ABSOLUTE0
                end_if
        if_monster_switch_clr 0
                attack PEARL_LORE
                set_monster_switch 0
                end_if
        if_monster_switch_clr 2
        if_hp SELF, 10240
                set_target SELF
                attack CURE_2
                set_monster_switch 2
                end_if
        if_monster_switch_clr 1
        if_status_set ALL_CHARS, REFLECT
                attack REFLECT_LORE
                set_monster_switch 1
                end_if
        attack ICE_3, ICE_2, NOTHING
        wait
        attack ICE_3, NOTHING, PEARL
        wait
        attack PEARL, ICE_2, NOTHING
        wait
        attack NOTHING, ICE_2, PEARL
        clr_monster_switch 1
        clr_monster_switch 2
        end_if
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                add_battle_var 3, 1     ; ot6: the count in battle variable 3 (vanilla 1)
                end_retal

; ------------------------------------------------------------------------------

; doom gaze
AIScript::_285:
        if_monster_switch_clr 0
                attack L5_DOOM
                set_monster_switch 0
                end_if
        set_target NOTHING
        attack BATTLE, DOOM, ICE_3
        wait
        attack DOOM, AERO, AERO
        wait
        set_target SELF
        attack NOTHING, ESCAPE, ESCAPE
        end

        if_self_dead
                set_battle_switch 13, 0
                boss_death
                end_if
        if_hit
                attack NOTHING, BATTLE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; chadarnook
AIScript::_286:
        if_monster_switch_clr 0
                dlg $5f
; DEMON:
; The girl in the picture is mine!
; You can’t have her!
                set_monster_switch 0
                end_if
        if_battle_var_greater 3, 1
                attack BATTLE, BATTLE, CHARM
                wait
                attack BATTLE, SPECIAL, LULLABY
                wait
                attack BATTLE, BATTLE, SPECIAL
                set_battle_var 3, 0
                show_monsters MONSTER_2, CHADARNOOK
                kill_monsters MONSTER_1, CHADARNOOK
                end_if
        if_battle_var_greater 3, 0
                attack BATTLE, CHARM, BATTLE
                set_battle_var 3, 0
                show_monsters MONSTER_2, CHADARNOOK
                kill_monsters MONSTER_1, CHADARNOOK
                end_if
        end

        if_self_dead
                hide_monsters MONSTER_1, FADE_DOWN
                restore_monsters MONSTER_1, FADE_UP
                end_if
        if_hit
                set_target NOTHING
                attack NOTHING, BATTLE, PHANTASM
                end_retal

; ------------------------------------------------------------------------------

; curley
AIScript::_287:
        if_monsters_alive {MONSTER_1, MONSTER_2, MONSTER_3}
        if_battle_timer 30
                reset_battle_timer
                set_target RAND_CHAR
                attack DELTA_HIT
                end_if
        if_battle_var_greater 3, 4
        if_status_clr SELF, REFLECT
                set_battle_var 3, 0
                set_target SELF
                attack RFLECT
                end_if
        if_status_set SELF, REFLECT
                set_target SELF
                attack FIRE_2, FIRE_3, FIRE_3
                end_if
        if_monsters_dead MONSTER_2
                set_target MONSTER_SLOT_2
                attack LIFE_2
                end_if
        if_monsters_dead MONSTER_3
                set_target MONSTER_SLOT_3
                attack LIFE_2
                end_if
        if_num_monsters 2
                attack FIRE_2, FIRE_3, FIRE_3
                end_if
        attack SLOW, NOTHING, PEARL_WIND
        wait
        attack MUTE, SLOW, NOTHING
        wait
        attack STOP, MUTE, NOTHING
        end

        if_cmd MAGIC
                add_battle_var 3, 1
                set_target GHOST_2
                attack NOTHING, NOTHING, FIRE_2
                end_if
        if_hit
                set_target GHOST_2
                attack NOTHING, FIRE_2, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; larry
AIScript::_288:
        if_monsters_alive {MONSTER_1, MONSTER_2, MONSTER_3}
        if_battle_timer 30
                reset_battle_timer
                set_target RAND_CHAR
                attack DELTA_HIT
                end_if
        if_battle_var_greater 3, 4
        if_status_clr SELF, REFLECT
                set_battle_var 3, 0
                set_target SELF
                attack RFLECT
                end_if
        if_status_set SELF, REFLECT
                set_target SELF
                attack ICE_2, ICE_3, ICE_3
                end_if
        if_monster_switch_set 0
        if_monster_switch_clr 1
        if_monster_timer 30
                set_monster_switch 1
                set_monster_switch 2
                clr_monster_switch 0
                dlg $64
; Larry came back
                restore_monsters MONSTER_2, TOP
                end_if
        if_monster_switch_clr 0
        if_monster_switch_clr 2
        if_num_monsters 2
        if_battle_var_greater 2, 4
                set_battle_var 2, 0
                dlg $5b
; Larry ran away
                set_monster_switch 0
                reset_monster_timer
                hide_monsters MONSTER_2, TOP
                end_if
        if_monster_switch_clr 0
        if_num_monsters 2
                attack ICE_2, NOTHING, ICE_3
                wait
                attack ICE_2, NOTHING, ICE_3
                wait
                attack NOTHING, ICE_2, ICE_2
                end_if
        if_monster_switch_clr 0
                attack BATTLE
                end

        if_num_monsters 2
        if_hit
                set_target GHOST_2
                attack NOTHING, ICE_2, NOTHING
                add_battle_var 2, 1
                end_if
        if_hit
                set_target GHOST_2
                attack NOTHING, ICE_2, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; moe
AIScript::_289:
        if_monsters_alive {MONSTER_1, MONSTER_2, MONSTER_3}
        if_battle_timer 30
                reset_battle_timer
                set_target RAND_CHAR
                attack DELTA_HIT
                end_if
        if_battle_var_greater 3, 4
        if_status_clr SELF, REFLECT
                set_battle_var 3, 0
                set_target SELF
                attack RFLECT
                end_if
        if_status_set SELF, REFLECT
                set_target SELF
                attack BOLT_2, BOLT_3, BOLT_3
                end_if
        if_num_monsters 2
                attack BOLT_2, NOTHING, NOTHING
                wait
                attack BOLT_2, BOLT_3, NOTHING
                wait
                attack BOLT_3, BOLT_3, NOTHING
                end_if
        attack SAFE, HASTE, NOTHING
        wait
        attack SHELL, CURE_2, NOTHING
        end

        if_cmd MAGIC
                add_battle_var 3, 1
                set_target GHOST_2
                attack NOTHING, NOTHING, BOLT_2
                end_if
        if_hit
                set_target GHOST_2
                attack NOTHING, BOLT_2, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; wrexsoul
AIScript::_290:
        if_battle_switch_clr 0, 1
                set_battle_switch 0, 1
                battle_event $1f
                attack ZINGER
                end_if
        if_battle_switch_set 0, 0
                set_target ALL_REFLECT_MONSTERS
                attack NOTHING, BOLT_3, BOLT_3
                wait
                set_target ALL_REFLECT_MONSTERS
                attack NOTHING, BOLT_3, BOLT_3
                wait
                set_target RAND_CHAR
                attack NOTHING, ZINGER, ZINGER
                end_if
        attack BATTLE
        wait
        attack BATTLE
        set_battle_switch 0, 0
        end

        if_self_dead
                boss_death
                end_if
        if_battle_switch_set 0, 0
        if_cmd FIGHT
                attack NOTHING, BATTLE, NOTHING
                end_if
        end_retal

; ------------------------------------------------------------------------------

; hidon
AIScript::_291:
        if_monsters_dead {MONSTER_3, MONSTER_4, MONSTER_5, MONSTER_6}
        if_battle_timer 80
                restore_monsters MONSTER_3, FADE_UP
                restore_monsters MONSTER_4, FADE_UP
                restore_monsters MONSTER_5, FADE_UP
                restore_monsters MONSTER_6, FADE_UP
                clr_monster_switch 0
                end_if
        if_battle_var_greater 3, 10
                set_battle_switch 0, 0
                set_battle_var 3, 0
                end_if
        if_monster_switch_clr 0
        if_num_monsters 1
                short_glow MONSTER_1
                set_target NOTHING
                attack GRANDTRAIN
                clr_battle_switch 0, 0
                set_monster_switch 0
                end_if
        if_num_monsters 1
                set_target NOTHING
                attack VIRITE, BATTLE, RAID
                wait
                attack BATTLE, RAID, BATTLE
                wait
                attack VIRITE, BATTLE, RAID
                end_if
        if_status_set CHAR_SLOT_1, DEAD
        if_status_clr CHAR_SLOT_1, ZOMBIE
                set_target CHAR_SLOT_1
                attack CHOKESMOKE
                end_if
        if_status_set CHAR_SLOT_2, DEAD
        if_status_clr CHAR_SLOT_2, ZOMBIE
                set_target CHAR_SLOT_2
                attack CHOKESMOKE
                end_if
        if_status_set CHAR_SLOT_3, DEAD
        if_status_clr CHAR_SLOT_3, ZOMBIE
                set_target CHAR_SLOT_3
                attack CHOKESMOKE
                end_if
        if_status_set CHAR_SLOT_4, DEAD
        if_status_clr CHAR_SLOT_4, ZOMBIE
                set_target CHAR_SLOT_4
                attack CHOKESMOKE
                end_if
        attack BATTLE, BATTLE, BIO
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, POISON
                add_battle_var 3, 1
                end_retal

; ------------------------------------------------------------------------------

; katanasoul
AIScript::_292:
        if_monster_switch_clr 0
        if_battle_timer 40
                short_glow MONSTER_1
                dlg $63
; KatanaSoul’s power up!
                set_target SELF
                set_status IMAGE
                set_status REFLECT
                set_status HASTE
                set_monster_switch 0
                end_if
        if_battle_var_greater 3, 3
                throw_item ASHURA, IMPERIAL
                wait
                set_target ALL_CHARS
                cmd GP_RAIN
                set_battle_var 3, 0
                end_if
        if_battle_var_greater 1, 6
                set_battle_var 1, 0
                set_target RAND_CHAR
                attack SPECIAL
                end_if
        attack WATER_EDGE, BATTLE, GALE_CUT
        wait
        attack BATTLE, BOLT_EDGE, SHOCK_WAVE
        wait
        attack BOLT_EDGE, FIRE_SKEAN, WATER_EDGE
        wait
        attack BATTLE, BLOW_FISH, FIRE_SKEAN
        end

        if_self_dead
                boss_death
                end_if
        if_cmd FIGHT
                attack NOTHING, NOTHING, BATTLE
                add_battle_var 1, 1
                end_if
        if_cmd MAGIC, LORE
                attack NOTHING, NOTHING, BATTLE
                add_battle_var 3, 1
                end_if
        end_retal

; ------------------------------------------------------------------------------

; hidonite
AIScript::_294:
        attack BATTLE, NOTHING, BATTLE
        wait
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack BATTLE, NOTHING, NOTHING
        end

        if_self_dead
                reset_battle_timer
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; doom
AIScript::_295:
        if_target_valid TARGETTING_TARGET
                attack SPECIAL
                end_if
        if_monster_switch_set 0
        if_monster_timer 20
        if_battle_var_less 2, 8
                attack FORCEFIELD
                add_battle_var 2, 1
                reset_monster_timer
                end_if
        if_battle_var_greater 3, 8
                set_battle_var 3, 0
                set_target ALL_CHARS
                attack R_POLARITY
                end_if
        if_monster_switch_set 0
                attack BATTLE, TARGETTING, TARGETTING
                wait
                attack BATTLE, TARGETTING, TARGETTING
                wait
                attack BATTLE, BATTLE, TARGETTING
                wait
                attack BATTLE, TARGETTING, TARGETTING
                end_if
        attack ICE_3, N_CROSS, ABSOLUTE0
        wait
        attack NOTHING, ICE_3, N_CROSS
        wait
        attack ICE_3, N_CROSS, ICE_3
        wait
        attack NOTHING, ICE_3, ABSOLUTE0
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack BATTLE, BATTLE, NOTHING
                add_battle_var 3, 1
                if_hp SELF, 32640
                if_monster_switch_clr 1
                        short_glow MONSTER_1
                        short_glow MONSTER_1
                        dlg $88
; Doom’s aura is shaking!
                        set_target SELF
                        set_status IMAGE
                        set_status REFLECT
                        set_status HASTE
                        set_monster_switch 0
                        set_monster_switch 1
                        end_retal

; ------------------------------------------------------------------------------

; goddess
AIScript::_296:
        if_battle_switch_clr 0, 0
        if_battle_var_greater 3, 8
                set_battle_var 3, 0
                set_target NOTHING
                attack OVERCAST
                set_battle_switch 0, 0
                end_if
        if_hp SELF, 32640
                set_target NOTHING
                attack BOLT_3, FLASH_RAIN, NOTHING
                wait
                set_target NOTHING
                attack BOLT_3, BOLT_3, FLASH_RAIN
                wait
                set_target NOTHING
                attack BOLT_3, QUASAR, QUASAR
                wait
                set_target NOTHING
                attack BOLT_3, BOLT_3, FLASH_RAIN
                end_if
        attack BOLT_2, BATTLE, LULLABY
        wait
        attack BOLT_3, CHARM, BATTLE
        wait
        attack BOLT_2, BATTLE, BOLT_3
        end

        if_self_dead
                boss_death
                end_if
        if_cmd FIGHT
                attack NOTHING, NOTHING, LOVE_TOKEN
                add_battle_var 3, 1
                end_if
        if_hit
                attack NOTHING, NOTHING, BOLT_2
                add_battle_var 3, 1
                end_retal

; ------------------------------------------------------------------------------

; poltrgeist
AIScript::_297:
        if_battle_var_greater 3, 8
                set_battle_var 3, 0
                attack WAVECANNON
                end_if
        if_status_set CHAR_SLOT_1, STOP
                attack BLASTER
                end_if
        if_status_set CHAR_SLOT_2, STOP
                attack BLASTER
                end_if
        if_status_set CHAR_SLOT_3, STOP
                attack BLASTER
                end_if
        if_status_set CHAR_SLOT_4, STOP
                attack BLASTER
                end_if
        if_hp SELF, 32640
                set_target NOTHING
                attack FLARE_STAR, S_CROSS, NOTHING
                wait
                set_target NOTHING
                attack METEO, AERO, NOTHING
                wait
                set_target NOTHING
                attack AERO, FLARE_STAR, NOTHING
                end_if
        attack BATTLE, SHRAPNEL, STOP
        wait
        attack BATTLE, SHRAPNEL, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                add_battle_var 3, 1
                attack NOTHING, FIRE_3, NOTHING
                end_if
        end_retal

; ------------------------------------------------------------------------------

; final kefka
AIScript::_298:
        if_monster_switch_clr 0
                battle_event $20
                set_monster_switch 0
                end_if
        if_hp SELF, 7680
        if_battle_switch_clr 0, 1
                dlg $8c
; The end comes…beyond chaos.
                set_battle_switch 0, 0
                kefka_head MONSTER_1
                wait
Ot6FuseGonerLow:                ; ot6: the fuse is lit here (ot6_fuse.asm)
                set_target NOTHING
                attack GONER
                wait
                set_target NOTHING
                attack METEOR
                clr_battle_switch 0, 0
                end_if
        if_hp SELF, 32640
                dlg $8c
; The end comes…beyond chaos.
                set_battle_switch 0, 0
                set_battle_switch 0, 1
                kefka_head MONSTER_1
                wait
Ot6FuseGoner:                   ; ot6: the fuse is lit here (ot6_fuse.asm)
                set_target NOTHING
                attack GONER
                wait
                clr_battle_switch 0, 0
                clr_battle_switch 0, 1
                set_target NOTHING
                attack SPECIAL, TRAIN, REVENGER
                attack SPECIAL, NOTHING, NOTHING
                wait
                set_target NOTHING
                attack TRAIN, SPECIAL, REVENGER
                attack SPECIAL, SPECIAL, NOTHING
                end_if
        set_target ALL_CHARS
        attack FALLEN_ONE
        wait
        set_target NOTHING
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack FIRE_3, TRAIN, SPECIAL
        wait
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack ICE_3, TRAIN, SPECIAL
        wait
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack BOLT_3, NOTHING, SPECIAL
        end

        if_self_dead
                kefka_death MONSTER_1
                kill_monsters ALL, KEFKA_DEATH
                end_if
        if_hp SELF, 10240
        if_battle_switch_clr 0, 0
        if_hit
                set_target NOTHING
                attack NOTHING, BATTLE, ULTIMA
                end_if
        if_hp SELF, 30080
        if_battle_switch_clr 0, 0
        if_hit
                set_target NOTHING
                attack NOTHING, BATTLE, HYPERDRIVE
                end_retal

; ------------------------------------------------------------------------------

; ultros (lete river)
; OT6 (#561, wt/v051-tg-wob1; docs/design/bosses-wob.md block 4): his
; telegraph.  The fuse block comes first, so that no other block (his opening
; and his two one-time lines) can take the move's turn (ot6_fuse.asm, the
; idiom): his rotation's second turn arms it (monster switch 0), the next
; says "Squirm, BANON!" and glows, and the turn after it is the rotation's
; own third turn, "Y...you frighten me!" and Tentacle on BANON.  A break in
; between clears the switch: the rotation starts over from its first turn.
; Below the fuse block everything is vanilla's, every line included, but the
; rotation's third turn, which the fuse block now holds.
AIScript::_300:
        if_monster_switch_set 0
                dlg $91
; Squirm, BANON!
                short_glow MONSTER_1
                wait
Ot6FuseUltros1:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                dlg $4d
; Y…you frighten me!
                set_target BANON
                attack TENTACLE
                end_if
        if_battle_switch_clr 0, 0
                dlg $0c
; Uwee hee hee…
; Game over!
; Don’t tease the octopus, kids!
                toggle_battle_switch 0, 0
                attack BATTLE
                end_if
        if_battle_switch_clr 0, 1
        if_monster_timer 10
        if_level_greater TERRA, 0
                dlg $0d
; Delicious morsel!
; Let me get my bib…!
                attack TENTACLE
                toggle_battle_switch 0, 1
                reset_monster_timer
                end_if
        if_battle_switch_clr 0, 2
        if_monster_timer 10
        if_level_greater SABIN, 0
                dlg $0e
; Muscle-heads? Hate ’em!
                attack TENTACLE
                toggle_battle_switch 0, 2
                reset_monster_timer
                end_if
        set_target ALL_CHARS
        attack TENTACLE
        set_target RAND_CHAR
        attack BATTLE, SPECIAL, TENTACLE
        wait
        attack BATTLE
        attack BATTLE, SPECIAL, TENTACLE
        set_monster_switch 0    ; ot6: arms the fuse block (above); vanilla's
        end                     ;   third turn is the fuse's move

        if_self_dead
                hide_monsters SELF, WATER
                dlg $09
; Th…that’s all, friends!
                battle_event $0a
                end_if
        if_element FIRE
                dlg $0b
; Yaaooouch!
; Seafood soup!
                attack SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; ultros (opera house)
; OT6 (bosses-wob.md block 12, wt/v052-tg-wob2): his song is his telegraph.  Vanilla sang Imp Song on the turn the
; battle timer reached 60, its line "Imp! Pal! Buddy!" ($62) and the song in one turn.  Now the line and a glow come
; on that turn, and the song on his next: a break between the two cancels it, and the timer starts again from zero
; (Ot6FuseTbl, OT6_FUSE_BTIMER), so the next song is earned from the cancel.  His clock alone arms it, so the
; fuse block is his script's first and has no arming block; the timer only climbs until the song's own turn (or the
; cancel) resets it.  He moves between four slots by his counters; while the fuse is lit (monster switch 0, set by
; the announce) none of those moves comes, so the body that announced is the body that sings on its next turn.
; Without the hold a swap brings in a fresh body whose script starts from the top: the timer still stands at 60,
; so that body announces the song again and sings it a turn later -- late, and announced twice.  The moves that
; wait come on the first hit after the song.  Everything else is vanilla's.
AIScript::_301:
        if_battle_timer 60
                dlg $62
; Imp! Pal! Buddy!
                .byte   $fa, $0c, $0f, 0        ; short_glow {MONSTER_1..4}: he is in one of the four
                set_monster_switch 0    ; his slot moves wait until the song
                wait
Ot6FuseUltros2:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                reset_battle_timer      ;   move (ot6_fuse.asm, the idiom)
                attack IMP_SONG
                end_if
        if_battle_switch_clr 0, 0
                dlg $13
; Long time no see!
; You’ve changed!
; Did ya miss me?
                set_battle_switch 0, 0
                end_if
        if_self_in_slot MONSTER_1
                attack BATTLE, SPECIAL, TENTACLE
                add_battle_var 3, 1
                end_if
        if_self_in_slot MONSTER_2
                attack BATTLE, FIRE, FIRE
                add_battle_var 3, 1
                end_if
        if_self_in_slot MONSTER_3
                attack BATTLE, L3_MUDDLE, L3_MUDDLE
                add_battle_var 3, 1
                end_if
        if_self_in_slot MONSTER_4
                attack BATTLE, MEGA_VOLT, DRAIN
                add_battle_var 3, 1
                end_if
        end

        if_self_dead
                dlg $04
; What an unlucky day!
; Adios!
                kill_monsters ALL, SIDE
                end_if
        if_cmd BUSHIDO, BLITZ
                attack ACID_RAIN
                end_if
        if_self_in_slot MONSTER_2
        if_battle_var_greater 3, 16
        if_battle_switch_clr 2, 7
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 7
                hide_monsters MONSTER_2, SAND
                show_monsters MONSTER_3, SAND
                dlg $1e
; I ain’t ready ta go yet.
                kill_monsters MONSTER_2, INSTANT
                set_battle_var 3, 0
                end_if
        if_self_in_slot MONSTER_4
        if_battle_var_greater 3, 14
        if_battle_switch_clr 2, 6
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 6
                hide_monsters MONSTER_4, SAND
                show_monsters MONSTER_2, SAND
                dlg $19
; I ain’t no…
; garden-variety octopus!
                kill_monsters MONSTER_4, INSTANT
                end_if
        if_self_in_slot MONSTER_1
        if_battle_var_greater 3, 12
        if_battle_switch_clr 2, 5
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 5
                hide_monsters MONSTER_1, SAND
                show_monsters MONSTER_4, SAND
                dlg $16
; Here! Over here!
                kill_monsters MONSTER_1, INSTANT
                end_if
        if_self_in_slot MONSTER_2
        if_battle_var_greater 3, 10
        if_battle_switch_clr 2, 4
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 4
                hide_monsters MONSTER_2, SAND
                show_monsters MONSTER_1, SAND
                dlg $1a
; How sweet it is!
                kill_monsters MONSTER_2, INSTANT
                end_if
        if_self_in_slot MONSTER_4
        if_battle_var_greater 3, 8
        if_battle_switch_clr 2, 3
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 3
                hide_monsters MONSTER_4, SAND
                show_monsters MONSTER_2, SAND
                dlg $18
; Have ya read it?
                kill_monsters MONSTER_4, INSTANT
                end_if
        if_self_in_slot MONSTER_2
        if_battle_var_greater 3, 6
        if_battle_switch_clr 2, 2
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 2
                hide_monsters MONSTER_2, SAND
                show_monsters MONSTER_4, SAND
                dlg $17
; Havin’ fun?
                kill_monsters MONSTER_2, INSTANT
                end_if
        if_self_in_slot MONSTER_3
        if_battle_var_greater 3, 4
        if_battle_switch_clr 2, 1
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 1
                hide_monsters MONSTER_3, SAND
                show_monsters MONSTER_2, SAND
                dlg $19
; I ain’t no…
; garden-variety octopus!
                kill_monsters MONSTER_3, INSTANT
                end_if
        if_self_in_slot MONSTER_1
        if_battle_var_greater 3, 2
        if_battle_switch_clr 2, 0
        if_monster_switch_clr 0         ; ot6: not while his song is announced
                set_battle_switch 2, 0
                hide_monsters MONSTER_1, SAND
                show_monsters MONSTER_3, SAND
                dlg $16
; Here! Over here!
                kill_monsters MONSTER_1, INSTANT
                end_retal

; ------------------------------------------------------------------------------

; ultros (esper mountain)
; OT6 (bosses-wob.md block 17, wt/v052-tg-wob3): his advance is his telegraph.  Vanilla crept forward one step a
; rotation (battle variable 1, his steps; two turns a rotation) and was pushed back a step by the party's blows (his
; counter's tally, battle variable 3: a Fight 1, a spell 4; at 8 a step back once he stands two steps out); at 8
; steps he quaked (Magnitude8, Aqua Rake or Magnitude8) and sank back to the start.  The wave is now his move,
; Aqua Rake alone (the lore STRAGO studies from him; Magnitude8 is no lore and is gone from his script).  Now the edge is 4 steps, and
; the turn that finds him there ARMS the fuse (monster switch 0; switch 1: he stands at the edge); "He looms over
; you!" (battle dialogue $96) and a glow announce it on his next turn, and Aqua Rake on the whole party comes on the
; turn after; his turn after that is vanilla's sink back to the start (four steps back, his steps reset).  While he
; stands at the edge the party's blows push him back no step (his counter's step back waits on switch 1), so the
; steps he has taken are the steps he sinks.  A break in between cancels the wave (Ot6FuseTbl: switch 0 goes,
; switch 1 stays) and his first turn back is the sink: the break knocks him back to the start, and four more steps
; earn the wave again.  Everything else is vanilla's.
AIScript::_302:
        if_monster_switch_set 0
                dlg $96
; He looms over you!
                short_glow MONSTER_1
                wait
Ot6FuseUltros3:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                attack AQUA_RAKE
                end_if
        if_monster_switch_set 1         ; ot6: at the edge with no wave lit (the
                clr_monster_switch 1    ;   wave has come, or a break cancelled
                set_battle_var 1, 0     ;   it): vanilla's sink back to the start,
                clr_battle_switch 0, 1  ;   a turn of its own; the clears first
                kill_monsters_wait MONSTER_1, SAND
                move_back_slow MONSTER_1
                move_back_slow MONSTER_1
                move_back_slow MONSTER_1
                move_back_slow MONSTER_1
                show_monsters MONSTER_1, SAND
                end_if
        if_battle_switch_clr 0, 6
                dlg $4f
; I was just thinking about you!
; I’ve more lives than I do arms!
                set_battle_switch 0, 6
                end_if
        if_battle_switch_clr 0, 5
        if_hp SELF, 15360
                set_target SELF
                attack HASTE
                attack SAFE
                set_battle_switch 0, 5
                dlg $4e
; Hope I’m not making a nuisance
; of myself! So sorry!
                end_if
        if_monster_timer 60
                reset_monster_timer
                set_target RAND_CHAR
                attack LODE_STONE
                end_if
        if_battle_var_less 1, 4         ; ot6: the edge at 4 steps (vanilla 8)
                add_battle_var 1, 1
                move_forward_slow MONSTER_1
                attack BATTLE, SPECIAL, TENTACLE
                wait
                set_target RAND_CHAR
                attack BATTLE, BATTLE, STONE
                end_if
        attack BATTLE, SPECIAL, TENTACLE        ; ot6: at the edge (vanilla's wave came
        set_monster_switch 0                    ;   here); arms the fuse block
        set_monster_switch 1                    ;   (above)
        end

        if_hit
        if_battle_switch_clr 0, 4
        if_hp SELF, 10240
                battle_event $16
                set_battle_switch 0, 4
                if_self_dead
                        kill_monsters ALL, SAND
                        end_if
        if_attack TENTACLE
                dlg $50
; How can this be?
; I…I’m nothing more than a
; stupid octopus!
                kill_monsters ALL, SAND
                end_if
        if_battle_var_greater 3, 8
        if_battle_var_greater 1, 2
        if_monster_switch_clr 1         ; ot6: no step back while he holds the edge
                set_battle_var 3, 0
                move_back_slow MONSTER_1
                sub_battle_var 1, 1
                end_if
        if_cmd FIGHT
                add_battle_var 3, 1
                end_if
        if_battle_switch_set 0, 3
        if_element FIRE
                attack FIRE_3
                end_if
        if_battle_switch_set 0, 3
        if_element ICE
                attack ICE_3
                end_if
        if_battle_switch_set 0, 3
        if_element LIGHTNING
                attack BOLT_3
                end_if
        if_battle_switch_set 0, 2
        if_cmd MAGIC
                add_battle_var 3, 4
                end_if
        if_cmd MAGIC
                add_battle_var 2, 1
                add_battle_var 3, 4
                if_battle_switch_clr 0, 2
                if_battle_var_greater 2, 4
                        set_battle_switch 0, 2
                        set_battle_switch 0, 3
                        flash_red MONSTER_1
                        dlg $01
; Ultros’s form has changed!
; Beware his tri-elemental attack!
                        end_if
        end_retal

; ------------------------------------------------------------------------------

; chupon
AIScript::_303:
        attack BATTLE
        wait
        attack BATTLE, BATTLE, FIRE_BALL
        end

        if_self_dead
                set_target ALL_CHARS
                attack SNEEZE
                end_battle
                end_retal

; ------------------------------------------------------------------------------

; siegfried
AIScript::_305:
        if_battle_switch_clr 0, 0
                dlg $5d
; Go! Guys!!
;
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                dlg $5e
; Ha, ha, ha!
; Give up?
                toggle_battle_switch 0, 0
                end_if
        attack BATTLE
        end

        if_self_dead
                kill_monsters ALL, FADE_HORIZONTAL
                end_if
        end_retal

; ------------------------------------------------------------------------------

; head
AIScript::_308:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_self_dead
                boss_death
                end_retal

; ------------------------------------------------------------------------------

; whelk head
AIScript::_309:
        if_battle_switch_set 0, 0
        if_monster_timer 20
                show_monsters MONSTER_2, FADE_UP
                clr_battle_switch 0, 0
                end_if
        if_battle_var_greater 36, 2
                set_monster_var 0
                hide_monsters MONSTER_2, FADE_DOWN
                reset_monster_timer
                set_battle_switch 0, 0
                end_if
        if_battle_switch_clr 0, 0
                attack BATTLE, BATTLE, MEGA_VOLT
                wait
                attack BATTLE, EL_NINO, SPECIAL
                end

        if_battle_switch_clr 3, 0
        if_self_dead
                set_battle_switch 3, 0
                boss_death
                end_if
        if_hit
                add_monster_var 1
                end_retal

; ------------------------------------------------------------------------------

; colossus
AIScript::_310:
        if_cmd BLITZ, BUSHIDO
                set_target NOTHING
                attack BATTLE, SPECIAL, LODE_STONE
                wait
                attack FIRE_WALL, MAGNITUDE8, LODE_STONE
                end_if
        if_target_valid GAU
                set_target NOTHING
                attack BATTLE, FIRE_WALL, SPECIAL
                wait
                set_target NOTHING
                attack BATTLE, MAGNITUDE8, LODE_STONE
                wait
                set_target NOTHING
                attack BATTLE, BATTLE, FIRE_WALL
                end_if
        attack BATTLE, FIRE_WALL, SPECIAL
        wait
        attack BATTLE, BATTLE, FIRE_WALL
        end

        if_self_dead
                boss_death
                end_if
        end_retal

; ------------------------------------------------------------------------------

; czardragon
; OT6 (#561): no battle deals the CzarDragon (formation 561 is in no group and
; no event calls it), so its script carries the worked example of an authored
; fuse block (ot6_fuse.asm has the idiom; battle_fuse.lua plays it on a
; staged formation).  A clock and a roll arm it on one of its ordinary turns
; (the roll comes before the announce, never after it), the line announces
; it on the next, the turn after that fires it, and a break in between
; cancels it: the switch is cleared and the clock restarted, so both have to
; come round again.  Vanilla's script was `attack BATTLE / end`: those are
; its other turns.  Whoever designs the CzarDragon's fight (bosses-wor.md
; section 6) replaces this.
AIScript::_311:
        if_monster_timer 8
        if_monster_switch_clr 0
        if_roll 128
                attack BATTLE
                set_monster_switch 0
                end_if
        if_monster_switch_set 0
                dlg $8d
; CzarDragon draws breath!
                short_glow MONSTER_1
                wait
Ot6FuseCzar:                    ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                reset_monster_timer     ;   move (ot6_fuse.asm, the idiom)
                long_glow MONSTER_1
                set_target NOTHING
                attack FLARE_STAR
                end_if
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; master pug
AIScript::_312:
        if_monster_timer 15
                reset_monster_timer
                attack WALLCHANGE
                move_forward_fast MONSTER_3
                add_battle_var 3, 1
                if_battle_var_greater 3, 7
                        set_battle_var 3, 0
                        set_target RAND_CHAR
                        attack SPECIAL
                        kill_monsters_wait MONSTER_3, MATERIALIZE
                        move_back_64 MONSTER_3
                        show_monsters MONSTER_3, MATERIALIZE
                        end_if
        if_weak_element SELF, ICE
                set_target NOTHING
                attack NOTHING, FIRE_3, FIRE_3
                end_if
        if_weak_element SELF, FIRE
                set_target NOTHING
                attack NOTHING, ICE_3, ICE_3
                end_if
        if_weak_element SELF, WIND
                set_target NOTHING
                attack NOTHING, BOLT_3, BOLT_3
                end_if
        if_weak_element SELF, HOLY
                set_target ALL_CHARS
                attack NOTHING, BIO, BIO
                end_if
        if_weak_element SELF, LIGHTNING
                set_target NOTHING
                attack NOTHING, W_WIND, W_WIND
                end_if
        if_weak_element SELF, POISON
                set_target NOTHING
                attack NOTHING, PEARL, PEARL
                end_if
        if_weak_element SELF, WATER
                set_target NOTHING
                attack NOTHING, QUAKE, QUAKE
                end_if
        if_weak_element SELF, EARTH
                set_target NOTHING
                attack NOTHING, CLEANSWEEP, CLEANSWEEP
                end_if
        attack BATTLE
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack STEP_MINE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; merchant
AIScript::_314:
        attack BATTLE
        end

        if_cmd STEAL
                set_battle_switch 13, 4
                clr_battle_switch 13, 5
                hide_monsters MONSTER_1, INSTANT
                restore_monsters MONSTER_2, INSTANT
                battle_event $0f
                kill_monsters MONSTER_1, INSTANT
                end_retal

; ------------------------------------------------------------------------------

; b.day suit
AIScript::_315:
        dlg $08
; Wh…whew!!
        set_target SELF
        attack ESCAPE, ESCAPE, ESCAPE
        end

        end_retal

; ------------------------------------------------------------------------------

; tentacle
; OT6 (bosses-wor.md block 1, wt/v052-tg-wor1): the Seize is announced.  Vanilla Seized a Slowed member at once, on
; the first turn of any Tentacle that found one.  Now that turn says "It coils to seize!" (battle dialogue $A0) and
; glows (the body that will Seize), a turn of its own, and Seize on that member's seat comes on the body's next turn,
; whatever becomes of the member's Slow meanwhile: the fire blocks (one a seat, monster switches 0-3) come first, so
; no other block can take the Seize's turn.  One body a member: the announce claims the seat as its script is read
; (if_seize_free's claim, the seat's monster switch, Ot6SeizeCond), and no body announces on a member another standing
; body has claimed, or on one that cannot be held (dead, stone, a zombie, gone, out of the fight, held already).  A
; break in between cancels it (Ot6FuseTbl's rows: the claim goes, $3240 forgotten); so does the member falling or
; leaving (Ot6SeizeFell, the HUD's poll, and the fire block's own test: the one cancel that is not a break); a body
; that dies with a claim claims nothing.  And every break of a Tentacle, lit or not, frees the member it holds
; (OT6_FUSE_RELEASE, Ot6FuseRelease: Discard's own release), so a held member acts again.  The rotation, the drain,
; Discard after 30 counts, the dying Discard and the counters are vanilla's.
AIScript::_316:
        if_monster_switch_set 0         ; ot6: the Seize announced on seat 1 (below)
        if_seize_free 1, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 0    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_1
                attack SEIZE
                end_if
        if_monster_switch_set 1         ; ot6: the Seize announced on seat 2 (below)
        if_seize_free 2, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 1    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_2
                attack SEIZE
                end_if
        if_monster_switch_set 2         ; ot6: the Seize announced on seat 3 (below)
        if_seize_free 3, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 2    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_3
                attack SEIZE
                end_if
        if_monster_switch_set 3         ; ot6: the Seize announced on seat 4 (below)
        if_seize_free 4, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 3    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_4
                attack SEIZE
                end_if
        if_monster_switch_set 7
        if_monster_timer 30
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_1, SLOW
        if_seize_free 1, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 0), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_3
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13C_1:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_2, SLOW
        if_seize_free 2, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 1), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_3
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13C_2:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_3, SLOW
        if_seize_free 3, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 2), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_3
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13C_3:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_4, SLOW
        if_seize_free 4, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 3), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_3
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13C_4:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
                reset_monster_timer
                attack BATTLE, BIO, SPECIAL
                wait
                reset_monster_timer
                attack SPECIAL, ENTWINE, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, BIO, SPECIAL
                wait
                reset_monster_timer
                attack POISON, SPECIAL, ENTWINE
                end

        if_self_dead
        if_monster_switch_set 7
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; tentacle
; OT6 (bosses-wor.md block 1, wt/v052-tg-wor1): the Seize is announced.  Vanilla Seized a Slowed member at once, on
; the first turn of any Tentacle that found one.  Now that turn says "It coils to seize!" (battle dialogue $A0) and
; glows (the body that will Seize), a turn of its own, and Seize on that member's seat comes on the body's next turn,
; whatever becomes of the member's Slow meanwhile: the fire blocks (one a seat, monster switches 0-3) come first, so
; no other block can take the Seize's turn.  One body a member: the announce claims the seat as its script is read
; (if_seize_free's claim, the seat's monster switch, Ot6SeizeCond), and no body announces on a member another standing
; body has claimed, or on one that cannot be held (dead, stone, a zombie, gone, out of the fight, held already).  A
; break in between cancels it (Ot6FuseTbl's rows: the claim goes, $3240 forgotten); so does the member falling or
; leaving (Ot6SeizeFell, the HUD's poll, and the fire block's own test: the one cancel that is not a break); a body
; that dies with a claim claims nothing.  And every break of a Tentacle, lit or not, frees the member it holds
; (OT6_FUSE_RELEASE, Ot6FuseRelease: Discard's own release), so a held member acts again.  The rotation, the drain,
; Discard after 30 counts, the dying Discard and the counters are vanilla's.
AIScript::_317:
        if_monster_switch_set 0         ; ot6: the Seize announced on seat 1 (below)
        if_seize_free 1, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 0    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_1
                attack SEIZE
                end_if
        if_monster_switch_set 1         ; ot6: the Seize announced on seat 2 (below)
        if_seize_free 2, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 1    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_2
                attack SEIZE
                end_if
        if_monster_switch_set 2         ; ot6: the Seize announced on seat 3 (below)
        if_seize_free 3, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 2    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_3
                attack SEIZE
                end_if
        if_monster_switch_set 3         ; ot6: the Seize announced on seat 4 (below)
        if_seize_free 4, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 3    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_4
                attack SEIZE
                end_if
        if_monster_switch_set 7
        if_monster_timer 30
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_1, SLOW
        if_seize_free 1, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 0), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_2
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13D_1:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_2, SLOW
        if_seize_free 2, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 1), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_2
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13D_2:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_3, SLOW
        if_seize_free 3, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 2), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_2
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13D_3:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_4, SLOW
        if_seize_free 4, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 3), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_2
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13D_4:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
                reset_monster_timer
                attack BATTLE, BATTLE, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, ENTWINE, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, BIO, SPECIAL
                wait
                reset_monster_timer
                attack POISON, SPECIAL, ENTWINE
                end

        if_self_dead
        if_monster_switch_set 7
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; tentacle
; OT6 (bosses-wor.md block 1, wt/v052-tg-wor1): the Seize is announced.  Vanilla Seized a Slowed member at once, on
; the first turn of any Tentacle that found one.  Now that turn says "It coils to seize!" (battle dialogue $A0) and
; glows (the body that will Seize), a turn of its own, and Seize on that member's seat comes on the body's next turn,
; whatever becomes of the member's Slow meanwhile: the fire blocks (one a seat, monster switches 0-3) come first, so
; no other block can take the Seize's turn.  One body a member: the announce claims the seat as its script is read
; (if_seize_free's claim, the seat's monster switch, Ot6SeizeCond), and no body announces on a member another standing
; body has claimed, or on one that cannot be held (dead, stone, a zombie, gone, out of the fight, held already).  A
; break in between cancels it (Ot6FuseTbl's rows: the claim goes, $3240 forgotten); so does the member falling or
; leaving (Ot6SeizeFell, the HUD's poll, and the fire block's own test: the one cancel that is not a break); a body
; that dies with a claim claims nothing.  And every break of a Tentacle, lit or not, frees the member it holds
; (OT6_FUSE_RELEASE, Ot6FuseRelease: Discard's own release), so a held member acts again.  The rotation, the drain,
; Discard after 30 counts, the dying Discard and the counters are vanilla's.
AIScript::_318:
        if_monster_switch_set 0         ; ot6: the Seize announced on seat 1 (below)
        if_seize_free 1, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 0    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_1
                attack SEIZE
                end_if
        if_monster_switch_set 1         ; ot6: the Seize announced on seat 2 (below)
        if_seize_free 2, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 1    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_2
                attack SEIZE
                end_if
        if_monster_switch_set 2         ; ot6: the Seize announced on seat 3 (below)
        if_seize_free 3, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 2    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_3
                attack SEIZE
                end_if
        if_monster_switch_set 3         ; ot6: the Seize announced on seat 4 (below)
        if_seize_free 4, SEIZE_FIRE     ;   and the member can still be held
                clr_monster_switch 3    ;   the trigger's clear first, then the move
                set_target CHAR_SLOT_4
                attack SEIZE
                end_if
        if_monster_switch_set 7
        if_monster_timer 30
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_1, SLOW
        if_seize_free 1, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 0), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_1
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13E_1:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_2, SLOW
        if_seize_free 2, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 1), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_1
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13E_2:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_3, SLOW
        if_seize_free 3, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 2), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_1
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13E_3:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
        if_status_set CHAR_SLOT_4, SLOW
        if_seize_free 4, SEIZE_CLAIM    ; ot6: the seat claimed (monster switch 3), last
                dlg $a0
; It coils to seize!
                short_glow MONSTER_1
                wait                    ; ot6: the seat's fire block (above) takes its next turn
Ot6FuseTent13E_4:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_monster_switch_clr 7
                reset_monster_timer
                attack BATTLE, BIO, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, ENTWINE, SPECIAL
                wait
                reset_monster_timer
                attack BATTLE, BATTLE, SPECIAL
                wait
                reset_monster_timer
                attack POISON, SPECIAL, ENTWINE
                end

        if_self_dead
        if_monster_switch_set 7
                attack DISCARD
                end_if
        if_monster_switch_clr 7
        if_hit
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; rightblade
AIScript::_319:
        if_monsters_dead MONSTER_4
        if_monster_timer 15
                restore_monsters MONSTER_4, FADE_DOWN
                end_if
        if_monsters_alive MONSTER_4
                attack BATTLE, BATTLE, SPECIAL
                end_if
        end

        if_self_dead
                set_battle_switch 0, 0  ; ot6: a falling blade heats the body's core (_267)
                restore_monsters MONSTER_4, INSTANT
                hide_monsters MONSTER_4, FADE_UP
                reset_monster_timer
                end_retal

; ------------------------------------------------------------------------------

; left blade
AIScript::_320:
        if_monsters_dead MONSTER_2
        if_monster_timer 30
                restore_monsters MONSTER_2, FADE_DOWN
                end_if
        if_monsters_alive MONSTER_2
                attack BATTLE, BATTLE, SHIMSHAM
                wait
                attack BATTLE, BATTLE, SPECIAL
                end_if
        end

        if_self_dead
                set_battle_switch 0, 0  ; ot6: a falling blade heats the body's core (_267)
                restore_monsters MONSTER_2, INSTANT
                hide_monsters MONSTER_2, FADE_UP
                reset_monster_timer
                end_retal

; ------------------------------------------------------------------------------

; rough
AIScript::_321:
        if_monsters_dead MONSTER_4
        if_monster_timer 20
                restore_monsters MONSTER_4, FADE_DOWN
                end_if
        if_monsters_alive MONSTER_4
                attack BATTLE, BATTLE, SPECIAL
                end_if
        end

        if_self_dead
                restore_monsters MONSTER_4, INSTANT
                hide_monsters MONSTER_4, FADE_UP
                reset_monster_timer
                end_retal

; ------------------------------------------------------------------------------

; striker
AIScript::_322:
        if_monsters_dead MONSTER_2
        if_monster_timer 40
                restore_monsters MONSTER_2, FADE_DOWN
                end_if
        if_monsters_alive MONSTER_2
                attack BATTLE, BATTLE, SHRAPNEL
                end_if
        end

        if_self_dead
                restore_monsters MONSTER_2, INSTANT
                hide_monsters MONSTER_2, FADE_UP
                reset_monster_timer
                end_retal

; ------------------------------------------------------------------------------

; tritoch
; OT6 (bosses-wor.md block 8, wt/v052-tg-wor1): Ice 3 is announced.  The first turn of its rotation of three says
; "Frost climbs the cliff!" (battle dialogue $A5) and glows, and Rasps (vanilla rolled Rasp, Rasp or Ice 3): the line
; rides that turn.  Ice 3 comes on the second (vanilla rolled Ice 3, Ice 3 or Rasp), and only there: its third turn
; picks Rasp or Cold Dust (vanilla's Rasp, Cold Dust or Ice 3), so Ice 3 comes only announced, once a rotation
; (vanilla's average was 4/3).  A break in between cancels it ($3240 forgotten): the rotation starts again from its
; first turn.  The counters (Rasp for fire, Cold Dust on whoever uses
; a skill) are vanilla's.
AIScript::_324:
        dlg $a5
; Frost climbs the cliff!
        short_glow MONSTER_1
        attack RASP
        wait
Ot6FuseTritoch:                 ; the fuse is lit here (Ot6FuseTbl's row)
        attack ICE_3
        wait
        attack RASP, COLD_DUST, RASP    ; ot6: no Ice 3 unannounced (vanilla RASP, COLD_DUST, ICE_3)
        end

        if_self_dead
                boss_death
                end_if
        if_element FIRE
                attack NOTHING, NOTHING, RASP
                end_if
        if_cmd BUSHIDO, TOOLS
                set_target PREV_ATTACKER
                attack NOTHING, NOTHING, COLD_DUST
                end_if
        if_cmd BLITZ, LORE
                set_target PREV_ATTACKER
                attack NOTHING, NOTHING, COLD_DUST
                end_if
        if_cmd SKETCH, RAGE
                set_target PREV_ATTACKER
                attack NOTHING, NOTHING, COLD_DUST
                end_retal

; ------------------------------------------------------------------------------

; laser gun
AIScript::_325:
        if_hp SELF, 1536
                set_target NOTHING
                attack DIFFUSER, DIFFUSER, TEK_LASER
                wait
                set_target NOTHING
                attack DIFFUSER, DIFFUSER, TEK_LASER
                end_if
        attack ATOMIC_RAY, TEK_LASER, TEK_LASER
        end

        if_self_dead
        if_num_monsters 2
                set_battle_switch 0, 0
                kill_monsters MONSTER_3, SMOKE
                end_retal

; ------------------------------------------------------------------------------

; speck
AIScript::_326:
        end

        end_retal

; ------------------------------------------------------------------------------

; missilebay
; OT6 (bosses-wob.md block 20, wt/v052-tg-wob3): the Launcher barrage is the bay's telegraph, and breaking the BAY
; cancels it; breaking the Air Force's body does not (each body runs its own fuse; Ot6FuseTbl's row is the bay's).
; Above 1,536 HP it fires Missiles only, as vanilla.  Under 1,536 HP (vanilla's gate for its barrage) each Missile
; turn now ARMS the fuse (monster switch 0); "Missiles lock on!" (battle dialogue $9E) and a glow announce it on its
; next turn, and the Launcher comes on the turn after.  A break of the bay in between cancels it (switch 0 goes): its
; next Missile turn earns it again.  The fuse block comes first, so the rotation cannot take the Launcher's turn,
; and the Launcher comes only announced (vanilla's low-HP rotation picked it twice in three turns).  (The first cut
; armed it from the open, at any HP: the line's own fighter lost the Air Force's battle on 4 of 5 keys,
; build/attempts/wt/v052-tg-wob3/F-bay/.)  Its death's Smoke is vanilla's.
AIScript::_327:
        if_monster_switch_set 0
                dlg $9e
; Missiles lock on!
                short_glow MONSTER_5
                wait
Ot6FuseMissileBay:              ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                set_target NOTHING
                attack LAUNCHER
                end_if
        if_hp SELF, 1536
                set_target NOTHING
                attack MISSILE
                set_monster_switch 0    ; ot6: arms the fuse block (above); vanilla's
                end_if                  ;   low rotation was MISSILE / LAUNCHER,
                                        ;   MISSILE, MISSILE / LAUNCHER
        attack MISSILE          ; (vanilla's, above 1,536 HP)
        end

        if_self_dead
                kill_monsters MONSTER_5, SMOKE
                end_retal

; ------------------------------------------------------------------------------

; chadarnook
; OT6 (bosses-wor.md block 11, wt/v052-tg-wor1): the clock's swap is announced.  Vanilla's demon left on his clock (40
; counts: the goddess then takes three turns) or on the fifth hit (his counter's tally: she takes one).  Now his turn
; with the clock run says "The paint runs!" (battle dialogue $A3) and glows, a turn of its own, and the swap comes on
; his next turn.  While it is lit his counter's swap waits (monster switch 0, set by the announce), so the swap that
; comes is the announced one.  A break in between cancels it: his clock restarts and his tally of hits (battle
; variable 2 now, vanilla 0) is cleared (Ot6FuseTbl: OT6_FUSE_TIMER, OT6_FUSE_VAR2), so the break holds him on the
; canvas for its window and five more hits.  The clock only climbs until the swap's turn resets it; the swap's turn
; also clears the tally, so each visit counts afresh.  Everything else is vanilla's.
AIScript::_328:
        if_monster_timer 40
                set_monster_switch 0    ; ot6: the counter's swap waits while lit
                dlg $a3
; The paint runs!
                short_glow MONSTER_2
                wait
Ot6FuseChadarnook:              ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the move
                reset_monster_timer
                set_battle_var 2, 0
                set_battle_var 3, 1
                show_monsters MONSTER_1, CHADARNOOK
                kill_monsters MONSTER_2, CHADARNOOK
                end_if
        if_hp SELF, 15360
                set_target NOTHING
                attack BATTLE, FLASH_RAIN, BOLT_3
                wait
                set_target NOTHING
                attack FLASH_RAIN, BOLT_3, FLASH_RAIN
                wait
                set_target NOTHING
                attack FLASH_RAIN, BATTLE, BOLT_3
                wait
                set_target NOTHING
                attack FLASH_RAIN, BOLT_3, BATTLE
                end_if
        attack BATTLE, BATTLE, BOLT_3
        wait
        attack BATTLE, BOLT_2, NOTHING
        wait
        attack BATTLE, BOLT_2, BOLT_3
        wait
        attack BATTLE, BOLT_2, NOTHING
        end_if
        end

        if_self_dead
                dlg $7a
; I…I’m…
; This can’t be……
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, BOLT_2
                add_battle_var 2, 1     ; ot6: the tally in battle variable 2 (vanilla 0)
                if_battle_var_greater 2, 4
                if_monster_switch_clr 0 ; ot6: not while the paint runs (the announced swap)
                        set_battle_var 2, 0
                        set_battle_var 3, 0
                        show_monsters MONSTER_1, CHADARNOOK
                        kill_monsters MONSTER_2, CHADARNOOK
                        end_retal

; ------------------------------------------------------------------------------

; ice dragon
; OT6 (bosses-wor.md block 7, wt/v052-tg-wor2's review round): freeze and thaw.  Its rotation of three no longer casts
; Absolute 0 (vanilla rolled it on two of the three beats); N. Cross, which freezes those it hits, stays its first
; beat's pick.  On a turn when a member is Frozen (an arming block a seat, the Red Dragon's Eraser idiom) it attacks
; (Battle, Battle or Surge) and sets monster switch 0; its next turn, the fuse block (the script's first, conditioned on
; the switch alone, never on the status), says "The air goes still!" (battle dialogue $A7) and glows, a turn of its
; own; the turn after casts Absolute 0.  So the party has two answers: thaw the member (fire) before the dragon's turn,
; and nothing arms; or break the dragon in the fuse (Ot6FuseTbl: switch 0 cleared, $3240 forgotten).  A member thawed
; after the arming does not stop the line or the move.  Absolute 0 comes only announced.  The counters (a Battle for
; every hit, Surge at its death) are vanilla's; its dying Surge is unchanged (the dying-attack rule is a later unit's).
AIScript::_329:
        if_monster_switch_set 0         ; ot6: the fuse block (armed below)
                dlg $a7
; The air goes still!
                short_glow MONSTER_1
                wait
Ot6FuseIceDragon:               ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                attack ABSOLUTE0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_1, FROZEN
                attack BATTLE, BATTLE, SURGE
                set_monster_switch 0    ; ot6: armed: the fuse block (above) takes its next turn
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_2, FROZEN
                attack BATTLE, BATTLE, SURGE
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_3, FROZEN
                attack BATTLE, BATTLE, SURGE
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_4, FROZEN
                attack BATTLE, BATTLE, SURGE
                set_monster_switch 0
                end_if
        attack BATTLE, N_CROSS, N_CROSS
        wait
        attack BATTLE, BATTLE, SURGE    ; ot6: no Absolute 0 (vanilla BATTLE, ABSOLUTE0, ABSOLUTE0)
        wait
        attack BATTLE, SURGE, BATTLE    ; ot6: no Absolute 0 (vanilla BATTLE, SURGE, ABSOLUTE0)
        end_if
        end

        if_self_dead
                boss_death
                end_if
        if_self_dead
                reset_battle_timer
                attack NOTHING, NOTHING, SURGE
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; kefka at narshe
; OT6 (bosses-wob.md block 10, wt/v051-tg-wob2): his telegraph, after the giggle and the frost of the design.
; A clock arms it (the monster timer at 40, about 1,300 frames), on one of his turns that is vanilla's opening
; Battle; "Frost creeps!" (battle dialogue $9B) and a glow announce it on his next turn, and Ice on every
; member of the squad in front of him follows on the turn after (Ice 2 until wt/v051-tg-wob1: the lead).  A break between the line and the cast cancels
; it: switch 0 goes and the clock restarts (Ot6FuseTbl), so it is earned again from zero.  The clock's reset and
; the switch come before the cast (ot6_fuse.asm, the idiom).  His four-turn rotation, its own one-in-three Ice
; 2 on one member included, and his parting line and flight are vanilla's.
AIScript::_330:
        if_monster_switch_set 0
                dlg $9b
; Frost creeps!
                short_glow MONSTER_1
                wait
Ot6FuseKefkaNarshe:             ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clears first, then the
                reset_monster_timer     ;   move (ot6_fuse.asm, the idiom)
                set_target ALL_CHARS    ; (wt/v051-tg-wob1, the lead: Ice, tier
                attack ICE              ;   1, on the squad; his rolled Ice 2 on
                end_if                  ;   one member stays vanilla's)
        if_monster_timer 40
        if_monster_switch_clr 0
                attack BATTLE
                set_monster_switch 0
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, POISON
        wait
        attack BATTLE, ICE_2, BOLT
        wait
        attack MUDDLE, DRAIN, ICE
        end

        if_self_dead
                dlg $15
; Don’t think you won.
; I’ll be back!
                set_target SELF
                attack ESCAPE
                end_retal

; ------------------------------------------------------------------------------

; storm drgn
; OT6 (bosses-wor.md block 6, wt/v052-tg-wor2): Cyclonic is announced.  Vanilla's second rotation, under 15,360 HP,
; was Battle, Battle or Aero, then Battle, Special or Cyclonic: one rotation in three ended in Cyclonic.  Now a roll
; is made on that rotation's first turn (one in three, 85 of 256: if_roll, on the arming block, as the CzarDragon's
; worked example has it; monster switch 1 marks the rotation's second turn due, so the roll is made once a
; rotation): when it comes up the turn attacks as that first turn did and sets monster switch 0; its next turn attacks
; so again (Battle, Battle or Aero), then says "It swallows the wind!" (battle dialogue $A6) and glows; and the turn
; after that casts Cyclonic, whatever its HP reads then (CYAN's Tempest heals it: it absorbs wind).  When the roll
; does not come up the rotation is vanilla's with Battle in Cyclonic's place, so Cyclonic comes only announced, at
; most as often as vanilla's (a third of the low rotations, each of those a turn longer) and never sooner.  A break
; between the line and Cyclonic cancels it (Ot6FuseTbl: switch 0 cleared, $3240 forgotten): its next low rotation
; rolls again.  Its first rotation, Wind Slash and the counter's Battle are vanilla's.  Its gauge grows with each
; break (Ot6GrowTbl, ot6_break.asm).
AIScript::_331:
        if_monster_switch_set 0         ; ot6: the fuse block (armed below)
                set_target NOTHING
                attack BATTLE, BATTLE, AERO
                dlg $a6
; It swallows the wind!
                short_glow MONSTER_1
                wait
Ot6FuseStorm:                   ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the move
                set_target NOTHING
                attack CYCLONIC
                end_if
        if_hp SELF, 15360
        if_monster_switch_clr 1         ; ot6: a rotation's first turn (switch 1: its second is due)
        if_roll 85                      ; ot6: a third of the low rotations, vanilla's share
                set_target NOTHING
                attack BATTLE, BATTLE, AERO
                set_monster_switch 0    ; ot6: armed: the fuse block (above) takes its next turn
                end_if
        if_hp SELF, 15360
                set_monster_switch 1    ; ot6: its second turn is due (the roll above waits)
                set_target NOTHING
                attack BATTLE, BATTLE, AERO
                wait
                clr_monster_switch 1
                set_target NOTHING
                attack BATTLE, SPECIAL, BATTLE  ; ot6: no Cyclonic unannounced (vanilla BATTLE, SPECIAL, CYCLONIC)
                end_if
        attack BATTLE, WIND_SLASH, RAGE
        wait
        attack BATTLE, WIND_SLASH, BATTLE
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; dirt drgn
; OT6 (bosses-wor.md block 18, #561): the fall is followed by the quake.  Vanilla's clock, every 20 counts: if one member
; picked at random floats, 50 Gs on the party, and a turn like any other after it.  Now every time the clock comes it says
; "Dirt Dragon got mad!" (battle dialogue $74, a vanilla line no script spoke), glows and casts 50 Gs on the party, and its
; next turn is Quake.  Quake comes only so: Magnitude8 and Slide take its three picks in the rotation.  Float cast again in
; between is an answer (Quake misses whoever floats), and so is a break (Ot6FuseTbl).  The clock runs through a break, so
; the cancel sets battle switch 0 (OT6_FUSE_SETB0) and its first turn back restarts the clock, as the Red Dragon's does.
; The counter (its tusk) is vanilla's.
AIScript::_332:
        if_battle_switch_set 0, 0       ; ot6: a break cancelled its Quake (OT6_FUSE_SETB0)
                clr_battle_switch 0, 0  ;   the clock restarts on its first turn back
                reset_monster_timer
                attack BATTLE, MAGNITUDE8, SLIDE
                end_if
        if_monster_timer 20             ; ot6: the fuse block (the clock only climbs until the move or the restart)
                dlg $74
; Dirt Dragon got mad!
                short_glow MONSTER_1
                set_target ALL_CHARS
                attack FIFTY_GS
                wait
Ot6FuseDirt:                    ; the fuse is lit here (Ot6FuseTbl's row)
                reset_monster_timer     ; the trigger's clear first, then the move
                attack QUAKE
                end_if
        attack BATTLE, MAGNITUDE8, SLIDE        ; ot6: no Quake unannounced (vanilla BATTLE, QUAKE, QUAKE)
        wait
        attack BATTLE, MAGNITUDE8, SLIDE
        wait
        attack BATTLE, MAGNITUDE8, SLIDE        ; ot6: (vanilla BATTLE, MAGNITUDE8, QUAKE)
        wait
        attack BATTLE, BATTLE, SLIDE
        end_if
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; ipooh
AIScript::_333:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_monsters_dead {MONSTER_2, MONSTER_3}
                target_on MONSTER_SLOT_1
                end_retal

; ------------------------------------------------------------------------------

; leader
AIScript::_334:
        attack BATTLE, BATTLE, SPECIAL
        end

        if_hit
                attack NOTHING, NOTHING, SPECIAL
                end_retal

; ------------------------------------------------------------------------------

; grunt
AIScript::_335:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; gold drgn
AIScript::_336:
        if_battle_switch_set 0, 0
        if_battle_var_greater 3, 2
                clr_battle_switch 0, 0
                set_monster_var 0
                set_battle_var 3, 0
                set_target ALL_CHARS
                attack BOLT_3
                end_if
        if_battle_switch_set 0, 0
                add_battle_var 3, 1
                end_if
        if_status_set CHAR_SLOT_1, REFLECT
        if_status_clr CHAR_SLOT_1, DEAD
        if_status_clr SELF, REFLECT
                attack RFLECT
                end_if
        if_status_set CHAR_SLOT_2, REFLECT
        if_status_clr CHAR_SLOT_2, DEAD
        if_status_clr SELF, REFLECT
                attack RFLECT
                end_if
        if_status_set CHAR_SLOT_3, REFLECT
        if_status_clr CHAR_SLOT_3, DEAD
        if_status_clr SELF, REFLECT
                attack RFLECT
                end_if
        if_status_set CHAR_SLOT_4, REFLECT
        if_status_clr CHAR_SLOT_4, DEAD
        if_status_clr SELF, REFLECT
                attack RFLECT
                end_if
        if_status_set SELF, REFLECT
                set_target NOTHING
                attack BATTLE
                wait
                set_target SELF
                attack BOLT_2, BOLT_2, BOLT
                wait
                clr_battle_switch 0, 1
                set_target NOTHING
                attack BATTLE
                wait
                set_target SELF
                attack NOTHING, BOLT_2, BOLT
                clr_battle_switch 0, 1
                end_if
        attack GIGA_VOLT, BOLT, BOLT_2
        wait
        attack GIGA_VOLT, BOLT, BOLT
        wait
        clr_battle_switch 0, 1
        attack BOLT_2, BOLT, BOLT
        end

        if_self_dead
                boss_death
                end_if
        if_cmd FIGHT
        if_battle_switch_clr 0, 0
                add_monster_var 1
                if_battle_var_greater 36, 4
                if_battle_switch_clr 0, 0
                        set_battle_switch 0, 0
                        dlg $73
; Gold Dragon begins to
; store energy!
                        end_if
        if_cmd MAGIC
        if_battle_switch_clr 0, 0
                attack NOTHING, BOLT, BOLT_2
                end_retal

; ------------------------------------------------------------------------------

; skull drgn
; OT6 (bosses-wor.md block 27, #561): it lives on magic, and says so.  Its record says "dies when MP runs out" (vanilla's flag:
; ApplyDmgMP) and gives it 1,999, and its first turn speaks the line vanilla wrote for it and no script
; spoke, "Skull Dragon lives on magic pwr!" (battle dialogue $75), with the first beat of its bar.  Vanilla's flag reads MP damage
; alone, so the first block is for a pool its own last spell empties to exactly zero: it falls on its next turn, and leaves what it
; carries as from any death.  The bar of four beats, the fourth always Disaster, and the counter are vanilla's.
AIScript::_337:
        if_mp SELF, 0                   ; ot6: nothing left to live on
                kill_monsters_debug SELF, BOSS_DEATH    ; (the exit that counts as a death)
                end_if
        if_monster_switch_clr 0         ; ot6: its first bar, with the line
                dlg $75
; Skull Dragon lives on magic pwr!
                set_target NOTHING
                attack BATTLE, CONDEMNED, ELF_FIRE
                wait
                set_target NOTHING
                attack BATTLE, CONDEMNED, SPECTER
                wait
                set_target NOTHING
                attack BATTLE, CONDEMNED, ELF_FIRE
                wait
                set_monster_switch 0    ; (on its last beat: a block's conditions are read again on every turn it waits)
                set_target RAND_CHAR
                attack DISASTER
                end_if
        set_target NOTHING
        attack BATTLE, CONDEMNED, ELF_FIRE
        wait
        set_target NOTHING
        attack BATTLE, CONDEMNED, SPECTER
        wait
        set_target NOTHING
        attack BATTLE, CONDEMNED, ELF_FIRE
        wait
        set_target RAND_CHAR
        attack DISASTER
        end

        if_self_dead
                kill_monsters SELF, BOSS_DEATH
                end_if
        if_hit
                attack NOTHING, BATTLE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; blue drgn
; OT6 (bosses-wor.md block 21, #561): the theft is announced, and a break stops it.  Vanilla Slowed itself and cast Rippler on a
; Hasted member in the same turn, so the player saw a Slow and a lost Haste and not the trade.  Now that turn says "Blue
; Dragon eyes your Haste!" (battle dialogue $A9), glows and Slows itself, and sets monster switch 2; Rippler is its next
; turn: the fire blocks, which stand first (ahead of CleanSweep's clock), take that turn whatever the statuses read then.
; They pick as vanilla's four blocks did, the first seat that is Hasted; if nobody is by then (the Hasted member fell, or
; the Haste was dispelled), one standing member at random, so the announced move always comes.  Switch 1, vanilla's "once a
; rotation", is set with the announce.  A break in between clears switch 2 (Ot6FuseTbl) and leaves switch 1: the dragon keeps
; its Slow, nothing is traded, and it runs its rotation before it can try again.  CleanSweep, both rotations and the counter
; are vanilla's.
AIScript::_338:
        if_monster_switch_set 2
        if_status_set CHAR_SLOT_1, HASTE
                clr_monster_switch 2    ; ot6: the trigger's clear first, then the move
                set_target CHAR_SLOT_1
                attack RIPPLER
                end_if
        if_monster_switch_set 2
        if_status_set CHAR_SLOT_2, HASTE
                clr_monster_switch 2    ; ot6: the trigger's clear first, then the move
                set_target CHAR_SLOT_2
                attack RIPPLER
                end_if
        if_monster_switch_set 2
        if_status_set CHAR_SLOT_3, HASTE
                clr_monster_switch 2    ; ot6: the trigger's clear first, then the move
                set_target CHAR_SLOT_3
                attack RIPPLER
                end_if
        if_monster_switch_set 2
        if_status_set CHAR_SLOT_4, HASTE
                clr_monster_switch 2    ; ot6: the trigger's clear first, then the move
                set_target CHAR_SLOT_4
                attack RIPPLER
                end_if
        if_monster_switch_set 2         ; ot6: nobody is Hasted any more
                clr_monster_switch 2
                set_target RAND_CHAR
                attack RIPPLER
                end_if
        if_monster_switch_clr 0
                attack CLEANSWEEP
                set_monster_switch 0
                end_if
        if_battle_timer 40
                reset_battle_timer
                attack CLEANSWEEP
                end_if
        if_monster_switch_clr 1
        if_status_set ALL_CHARS, HASTE  ; ot6: (one block for vanilla's four, a seat each)
        if_status_clr SELF, HASTE
        if_status_clr SELF, PROTECT
                set_monster_switch 1
                set_monster_switch 2    ; ot6: the fire blocks (above) take its next turn
                dlg $a9
; Blue Dragon eyes your Haste!
                short_glow MONSTER_1
                set_target SELF
                attack SLOW
                wait
Ot6FuseBlue:                    ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        if_hp SELF, 16384
                set_target NOTHING
                attack BATTLE, AQUA_RAKE, AQUA_RAKE
                wait
                set_target NOTHING
                attack BATTLE, FLASH_RAIN, FLASH_RAIN
                clr_monster_switch 1
                end_if
        attack BATTLE, ACID_RAIN, ACID_RAIN
        wait
        attack BATTLE, BATTLE, ACID_RAIN
        clr_monster_switch 1
        end

        if_self_dead
                kill_monsters SELF, BOSS_DEATH
                end_if
        if_cmd MAGIC
                attack NOTHING, NOTHING, BATTLE
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; red dragon
; OT6 (bosses-wor.md block 14, wt/v052-tg-wor2): its clock's Flare Star is announced, and a break buys a fresh clock.
; Vanilla's clock, ahead of everything: at 40 counts the clock restarts and a burst lands, S. Cross, L.4 Flare or
; Flare Star.  Now a roll is made on the turn the clock reaches 40 (one in three, 85 of 256: if_roll, on the arming
; block, as the CzarDragon's worked example has it): when it comes up that turn is its rotation's Fire 2 or Fire Ball
; and sets monster switch 1; its next turn says "Its scales turn white!" (battle dialogue $A8) and glows, a turn of
; its own; and the turn after that restarts the clock and casts Flare Star.  When the roll does not come up the burst
; is vanilla's at once, S. Cross or L.4 Flare (L.4 Flare takes Flare Star's place in the pick), so Flare Star comes only announced, as often as vanilla's (a third of
; the clocks) and two turns later.  A break between the line and Flare Star cancels it (Ot6FuseTbl: switch 1 cleared,
; $3240 forgotten) and sets battle switch 0 (OT6_FUSE_SETB0); the clock runs through a break (it counts while the
; dragon is Broken), so its first turn back restarts it (the script's first block, with that turn's Fire 2 or Fire
; Ball): the break buys a whole fresh clock.  Eraser and its line, the Flare phase under 10,240 HP, the rotation and
; the counter are vanilla's.
AIScript::_339:
        if_battle_switch_set 0, 0       ; ot6: a break cancelled its Flare Star (OT6_FUSE_SETB0)
                clr_battle_switch 0, 0  ;   the clock restarts on its first turn back
                reset_monster_timer
                attack FIRE_2, FIRE_BALL, FIRE_2
                end_if
        if_monster_switch_set 1         ; ot6: the fuse block (armed below)
                dlg $a8
; Its scales turn white!
                short_glow MONSTER_1
                wait
Ot6FuseRedDragon:               ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 1    ; the trigger's clears first, then the move
                reset_monster_timer
                attack FLARE_STAR
                end_if
        if_monster_timer 40
        if_monster_switch_clr 1
        if_roll 85                      ; ot6: a third of the clocks, vanilla's share
                attack FIRE_2, FIRE_BALL, FIRE_2
                set_monster_switch 1    ; ot6: armed: the fuse block (above) takes its next turn
                end_if
        if_monster_timer 40
                reset_monster_timer
                attack S_CROSS, L4_FLARE, L4_FLARE      ; ot6: no Flare Star unannounced (vanilla S_CROSS, L4_FLARE,
                end_if                                  ;   FLARE_STAR)
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_1, REFLECT
                set_target CHAR_SLOT_1
                attack SPECIAL
                dlg $76
; Remove “Rflect”
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_2, REFLECT
                set_target CHAR_SLOT_2
                attack SPECIAL
                dlg $76
; Remove “Rflect”
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_3, REFLECT
                set_target CHAR_SLOT_3
                attack SPECIAL
                dlg $76
; Remove “Rflect”
                set_monster_switch 0
                end_if
        if_monster_switch_clr 0
        if_status_set CHAR_SLOT_4, REFLECT
                set_target CHAR_SLOT_4
                attack SPECIAL
                dlg $76
; Remove “Rflect”
                set_monster_switch 0
                end_if
        if_hp SELF, 10240
                set_target NOTHING
                attack FLARE, FIRE_3, FLARE
                wait
                set_target NOTHING
                attack FLARE, FIRE_3, FLARE
                clr_monster_switch 0
                end_if
        attack FIRE_2, FIRE_BALL, FIRE_2
        wait
        attack FIRE_2, FIRE_2, FIRE_BALL
        clr_monster_switch 0
        end

        if_self_dead
                kill_monsters SELF, BOSS_DEATH
                clr_monster_switch 0
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; piranha
AIScript::_340:
        attack BATTLE
        end

        if_self_dead
        if_battle_timer 60
        if_num_monsters 0
                hide_piranha
                restore_monsters MONSTER_6, WATER
                end_if
        if_num_monsters 0
        if_self_dead
        if_self_in_slot MONSTER_1
                hide_piranha
                restore_monsters {MONSTER_2, MONSTER_3, MONSTER_5}, WATER
                end_if
        if_num_monsters 0
        if_self_dead
        if_self_in_slot MONSTER_2
                hide_piranha
                restore_monsters {MONSTER_1, MONSTER_5}, WATER
                end_if
        if_num_monsters 0
        if_self_dead
        if_self_in_slot MONSTER_3
                hide_piranha
                restore_monsters {MONSTER_2, MONSTER_4, MONSTER_5}, WATER
                end_if
        if_num_monsters 0
        if_self_dead
        if_self_in_slot MONSTER_4
                hide_piranha
                restore_monsters {MONSTER_1, MONSTER_3}, WATER
                end_if
        if_num_monsters 0
        if_self_dead
        if_self_in_slot MONSTER_5
                hide_piranha
                restore_monsters {MONSTER_2, MONSTER_3, MONSTER_4}, WATER
                end_retal

; ------------------------------------------------------------------------------

; rizopas
; OT6 (bosses-wob.md block 9, wt/v051-tg-wob2): El Nino is its telegraph.  Vanilla's two turns were (A) Battle,
; Special or Mega Volt and Battle or Ice, then (B) El Nino or Battle, one in three each way -- El Nino, the
; party-wide water that kills this pair, came unannounced.  Here the one-in-three is rolled on turn A (if_roll
; 85: 85 in 256), a turn before anything is announced, and only arms the fuse: turn A's own attacks are
; vanilla's either way.  Armed, the next turn announces it -- "Waters swell!" (battle dialogue $9A) and a glow
; -- in place of turn B, and El Nino comes on the turn after; unarmed, turn B is its Battle.  A break between
; the line and the wave cancels it: switch 0 goes (Ot6FuseTbl) and the rotation starts again at turn A, roll
; and all.  Monster switch 1 marks turn B (vanilla's `wait` between the turns, made a switch so the roll can
; sit on a block's head).
AIScript::_341:
        if_monster_switch_set 0
                dlg $9a
; Waters swell!
                short_glow MONSTER_6
                wait
Ot6FuseRizopas:                 ; the fuse is lit here (Ot6FuseTbl's row)
                clr_monster_switch 0    ; the trigger's clear first, then the
                attack EL_NINO          ;   move (ot6_fuse.asm, the idiom)
                end_if
        if_monster_switch_set 1
                clr_monster_switch 1
                attack BATTLE
                end_if
        if_roll 85
                attack BATTLE, SPECIAL, MEGA_VOLT
                attack BATTLE, ICE, ICE
                set_monster_switch 0
                end_if
        attack BATTLE, SPECIAL, MEGA_VOLT
        attack BATTLE, ICE, ICE
        set_monster_switch 1
        end

        if_self_dead
                boss_death
                end_if
        end_retal

; ------------------------------------------------------------------------------

; specter
AIScript::_342:
        attack ICE, BATTLE, NOTHING
        wait
        attack BATTLE, ICE, NOTHING
        wait
        attack NOTHING, BATTLE, RAID
        end

        if_hit
                set_target PREV_ATTACKER
                attack SPECIAL, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; short arm
AIScript::_343:
        if_hp SELF, 10112
                set_target NOTHING
                attack BATTLE, BATTLE, SPECIAL
                end_if
        attack BATTLE, BATTLE, NOTHING
        end

        if_hit
                attack BATTLE, BATTLE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; long arm
AIScript::_344:
        if_hp SELF, 10240
                set_target NOTHING
                attack BATTLE, BATTLE, NOTHING
                set_target NOTHING
                attack BATTLE, BATTLE, NOTHING
                end_if
        attack BATTLE
        wait
        attack BATTLE, BATTLE, SHOCK_WAVE
        wait
        attack BATTLE, SHOCK_WAVE, SHOCK_WAVE
        end

        if_num_monsters 0
                set_target NOTHING
                attack NOTHING, SHOCK_WAVE, SHOCK_WAVE
                attack SHOCK_WAVE, NOTHING, SHOCK_WAVE
                attack SHOCK_WAVE, SHOCK_WAVE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; face
AIScript::_345:
        if_hp SELF, 10240
                set_target NOTHING
                attack SPECIAL, SPECIAL, DREAD
                wait
                set_target NOTHING
                attack SPECIAL, SPECIAL, DREAD
                wait
                set_target NOTHING
                attack SPECIAL, SPECIAL, DREAD
                set_target NOTHING
                attack SPECIAL, SPECIAL, DREAD
                wait
                set_target NOTHING
                attack DREAD, MAGNITUDE8, R_POLARITY
                end_if
        attack R_POLARITY, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        attack R_POLARITY, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, NOTHING
        wait
        set_target RAND_OTHER_MONSTER
        attack SAFE, SAFE, HASTE
        wait
        set_target NOTHING
        attack SPECIAL, NOTHING, NOTHING
        end

        if_num_monsters 0
        if_self_dead
                set_target NOTHING
                attack QUAKE
                end_retal

; ------------------------------------------------------------------------------

; tiger
AIScript::_346:
        if_hp SELF, 11520
                set_target NOTHING
                attack S_CROSS, N_CROSS, FLARE_STAR
                attack SPECIAL, NOTHING, NOTHING
                end_if
        attack NOTHING, NOTHING, NOTHING
        wait
        attack S_CROSS, FLARE_STAR, N_CROSS
        wait
        attack NOTHING, NOTHING, NOTHING
        wait
        attack BATTLE, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; tools
AIScript::_347:
        if_hp SELF, 11520
                set_target NOTHING
                attack DIFFUSER, GRAV_BOMB, TEK_LASER
                wait
                set_target NOTHING
                attack DIFFUSER, MISSILE, ABSOLUTE0
                wait
                set_target NOTHING
                attack DELTA_HIT, GRAV_BOMB, ABSOLUTE0
                end_if
        attack DIFFUSER, GRAV_BOMB, TEK_LASER
        wait
        attack DIFFUSER, MISSILE, ATOMIC_RAY
        wait
        attack DELTA_HIT, GRAV_BOMB, ATOMIC_RAY
        end

        end_retal

; ------------------------------------------------------------------------------

; magic
AIScript::_348:
        if_hp SELF, 20096
                set_target NOTHING
                attack BOLT_3, BOLT_3, MUTE
                wait
                set_target NOTHING
                attack PEARL, FLARE, RASP
                wait
                set_target NOTHING
                attack FIRE_3, ICE_2, BOLT_3
                end_if
        if_hp SELF, 30720
                set_target NOTHING
                attack RFLECT, STOP, LIFE_3
                wait
                set_target NOTHING
                attack ICE_3, BOLT_3, SLEEP
                wait
                set_target NOTHING
                attack PEARL, FLARE, SLOW_2
                end_if
        set_target NOTHING
        attack HASTE2, HASTE, IMP
        wait
        attack FIRE_3, FIRE_3, MUDDLE
        wait
        attack POISON, DRAIN, BIO
        set_target RAND_CHAR
        attack DISPEL, NOTHING, NOTHING
        attack DISPEL, NOTHING, NOTHING
        end

        if_hp SELF, 5120
        if_hit
                set_target NOTHING
                attack QUARTR, NOTHING, NOTHING
                set_target RAND_CHAR
                attack DISPEL, DISPEL, NOTHING
                attack DISPEL, DISPEL, NOTHING
                end_if
        if_hp SELF, 10240
        if_hit
                set_target NOTHING
                attack QUARTR, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; hit
AIScript::_349:
        attack BATTLE
        end

        if_self_dead
                set_target NOTHING
                attack SPECIAL
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                attack BATTLE
                end_retal

; ------------------------------------------------------------------------------

; girl
AIScript::_350:
        if_num_monsters 1
                set_target ALL_DEAD_MONSTERS
                attack LIFE_2
                end_if
        attack PEARL_WIND, PEARL_WIND, NOTHING
        wait
        attack PEARL_WIND, SPECIAL, NOTHING
        wait
        attack PEARL_WIND, PEARL_WIND, NOTHING
        wait
        attack PEARL_WIND, SPECIAL, NOTHING
        wait
        attack PEARL_WIND, NOTHING, NOTHING
        end

        end_retal

; ------------------------------------------------------------------------------

; sleep
AIScript::_351:
        if_hp SELF, 10240
                set_target NOTHING
                attack METEO
                end_if
        attack W_WIND, MERTON, NOTHING
        wait
        attack BATTLE, BATTLE, CONDEMNED
        end

        if_self_dead
                set_target NOTHING
                attack SPECIAL
                attack SPECIAL, NOTHING, NOTHING
                end_if
        if_hp SELF, 10240
        if_hit
                set_target NOTHING
                attack METEO, TRAIN, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; hidonite
AIScript::_352:
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack NOTHING, BATTLE, BATTLE
        wait
        attack BATTLE, NOTHING, NOTHING
        wait
        attack SPECIAL, NOTHING, BATTLE
        end

        if_self_dead
                reset_battle_timer
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; hidonite
AIScript::_353:
        attack BATTLE, NOTHING, NOTHING
        wait
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack NOTHING, BATTLE, BATTLE
        wait
        attack BATTLE, NOTHING, SPECIAL
        end

        if_self_dead
                reset_battle_timer
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; hidonite
AIScript::_354:
        attack NOTHING, BATTLE, BATTLE
        wait
        attack BATTLE, NOTHING, SPECIAL
        wait
        attack BATTLE, NOTHING, NOTHING
        wait
        attack BATTLE, NOTHING, SPECIAL
        end

        if_self_dead
                reset_battle_timer
                end_if
        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; soulsaver
AIScript::_359:
        if_monsters_alive MONSTER_1
        if_status_clr SELF, REFLECT
                set_target SELF
                attack RFLECT
                end_if
        if_monster_switch_clr 0
        if_mp SELF, 16
                set_target NOTHING
                attack SPECIAL
                set_monster_switch 0
                end_if
        if_one_monster_type
                attack NOTHING, ICE_3, BOLT_3
                wait
                attack FIRE_3, NOTHING, BOLT_3
                wait
                attack FIRE_3, ICE_3, NOTHING
                clr_monster_switch 0
                end_if
        set_target MONSTER_SLOT_1
        attack CURE, NOTHING, NOTHING
        end

        if_self_in_slot MONSTER_4
        if_monsters_dead MONSTER_4
                hide_monsters MONSTER_4, FADE_DOWN
                restore_monsters MONSTER_4, FADE_UP
                end_if
        if_self_in_slot MONSTER_5
        if_monsters_dead MONSTER_5
                hide_monsters MONSTER_5, FADE_DOWN
                restore_monsters MONSTER_5, FADE_UP
                end_if
        if_hit
                attack BATTLE, BATTLE, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; ultros (airship)
AIScript::_360:
        if_monster_switch_clr 0
                dlg $51
; No, really,
; this is our LAST battle!
; Trust me!
                set_monster_switch 0
                end_if
        if_monster_switch_set 1
        if_monster_switch_clr 4
        if_battle_var_greater 0, 2
                dlg $56
; Ultros:
; I was drowsing the other day
; when Mr. Chupon gnawed on
; my head!
; He needed something to
; polish his teeth on!
                set_monster_switch 4
                end_if
        if_monster_switch_set 1
        if_monster_switch_clr 3
        if_battle_var_greater 0, 1
                dlg $52
; Ultros:
; Better not irritate him!
; He gets hungry when he’s
; irritated…
                set_monster_switch 3
                end_if
        if_monster_switch_set 1
        if_monster_switch_clr 2
        if_battle_var_greater 0, 0
                dlg $54
; Ultros:
; Mr. Chupon’s taciturn,
; but terribly powerful!
                set_monster_switch 2
                end_if
        if_monster_switch_set 1
                attack BATTLE, TENTACLE, SPECIAL
                wait
                attack BATTLE, TENTACLE, SPECIAL
                add_battle_var 0, 1
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, TENTACLE, SPECIAL
        end

        if_hit
        if_monster_switch_clr 1
        if_hp SELF, 12800
                dlg $53
; Ultros:
; I lose AGAIN!
; Well, today I’ve brought a pal!
; Mr. Chupon! Come on down!
                restore_monsters MONSTER_1, SIDE
                dlg $57
; Chupon:
; Fungahhh!
                set_monster_switch 1
                end_if
        end_retal

; ------------------------------------------------------------------------------

; naughty
AIScript::_361:
        if_status_set SELF, IMP
                set_target SELF
                attack IMP
                attack ESCAPE
                end_if
        attack BATTLE, COLD_DUST, SPECIAL
        wait
        attack BATTLE, BATTLE, ICE_2
        wait
        attack BATTLE, ICE_2, BLIZZARD
        end

        if_cmd MAGIC
                set_target PREV_ATTACKER
                attack NOTHING, NOTHING, ENEMY_MUTE
                end_retal

; ------------------------------------------------------------------------------

; phunbaba
AIScript::_362:
        if_battle_switch_clr 0, 0
                invincible_on SELF
                set_battle_switch 0, 0
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BOLT_2, BOLT_2, BOLT_3
        wait
        attack BOLT_2, BLOW_FISH, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        end_retal

; ------------------------------------------------------------------------------

; phunbaba
AIScript::_363:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BOLT_2, BOLT_2, BOLT_3
        wait
        attack BOLT_2, BLOW_FISH, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        if_hit
        if_hp SELF, 20480
                set_target SELF
                attack ESCAPE
                end_if
        end_retal

; ------------------------------------------------------------------------------

; phunbaba
; OT6 (bosses-wor.md block 4, wt/v052-tg-wor1): his second visit's BabaBreath is announced.  Vanilla ended the fight
; himself when a blow took him under 15,360 HP: two BabaBreaths (each blows one member out of the party for the fight
; after), then end_battle.  Now, on his first turn under 20,480 HP, he says "He fills his lungs!" (battle dialogue
; $A2) and glows, a turn of its own, and sets battle switch 1; on his next turn the fire block, which stands first,
; takes that turn whatever his HP reads then: the two BabaBreaths and the battle's end.  Every break of him, lit or
; not, sets battle switch 0 and clears switch 1 (Ot6FuseTbl's row, OT6_FUSE_HOLD): the breath is denied for the
; fight, and a break in the fuse cancels it besides ($3240 forgotten).  Once denied, the blow that takes him under
; 15,360 ends the battle with no breath (the counter's block, a story block: it runs while he is Broken), as vanilla's
; Broken crossing did.  Not denied, that blow ends nothing: the breath is his turn's.  His dying BabaBreath is
; vanilla's, unchanged (the dying-attack rule is a later unit's).  The rotation is vanilla's.
AIScript::_364:
        if_battle_switch_set 0, 1       ; ot6: the breath announced (below)
                clr_battle_switch 0, 1  ;   the trigger's clear first, then the move
                set_target RAND_CHAR
                attack BABABREATH
                set_target RAND_CHAR
                attack BABABREATH
                end_battle
                end_if
        if_battle_switch_clr 0, 0
        if_hp SELF, 20480
                dlg $a2
; He fills his lungs!
                short_glow MONSTER_1
                set_battle_switch 0, 1  ; ot6: the fire block (above) takes his next turn
                wait
Ot6FusePhunbaba:                ; the fuse is lit here (Ot6FuseTbl's row)
                end_if
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BOLT_2, BOLT_2, BOLT_3
        wait
        attack BOLT_2, BLOW_FISH, SPECIAL
        end

        if_self_dead
                set_target RAND_CHAR
                attack BABABREATH
                boss_death
                end_if
        if_hit                          ; ot6: the breath denied (a break: battle
        if_hp SELF, 15360               ;   switch 0): the battle ends with none
        if_battle_switch_set 0, 0
                end_battle
                end_if
        end_retal

; ------------------------------------------------------------------------------

; phunbaba
AIScript::_365:
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BOLT_2, BOLT_2, BOLT_3
        wait
        attack BOLT_2, BLOW_FISH, SPECIAL
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                attack BOLT_2, NOTHING, NOTHING
                end_retal

; ------------------------------------------------------------------------------

; terra flashback vs. soldiers
AIScript::_366:
        attack FIRE_BEAM
        battle_event $11
        end_battle
        end

        end_retal

; ------------------------------------------------------------------------------

; sabin vs. kefka at imperial camp
AIScript::_367:
        attack BATTLE
        end

        if_hit
                battle_event $1d
                end_battle
                end_retal

; ------------------------------------------------------------------------------

; cyan at imperial camp
AIScript::_368:
        attack DISPATCH, BATTLE, BATTLE
        end

        if_hit
                attack NOTHING, NOTHING, BATTLE
                end_retal

; ------------------------------------------------------------------------------

; zone eater
AIScript::_369:
        attack DEMI, ENGULF, ENGULF
        wait
        attack DEMI, ENGULF, ENGULF
        end

        if_cmd MAGIC
                attack NOTHING, NOTHING, ENGULF
                end_if
        if_cmd FIGHT
                attack NOTHING, NOTHING, COLD_DUST
                end_if
        end_retal

; ------------------------------------------------------------------------------

; gau returning from veldt
AIScript::_370:
        if_battle_switch_clr 13, 1
                dlg $23
; Ooh_I'm hungry!
                end_if
        recruit_gau
        dlg $24
; Uwao, aooh!  I'm Gau!
; I'm your friend!
; Let's travel together!
        end_veldt
        end

        if_item DRIED_MEAT
        if_battle_switch_clr 13, 1
                recruit_gau
                set_battle_switch 13, 1
                battle_event $0d
                end_battle
                end_if
        if_hit
                battle_event $1c
                end_battle
                end_retal

; ------------------------------------------------------------------------------

; kefka vs. leo
AIScript::_371:
        attack BATTLE, BATTLE, POISON
        wait
        attack BATTLE, FIRE_3, BOLT
        wait
        attack BIO, DRAIN, BIO
        end

        if_self_dead
                hide_monsters MONSTER_2, FADE_HORIZONTAL
                battle_event $17
                end_battle
                end_retal

; ------------------------------------------------------------------------------

; kefka at the sealed gate
AIScript::_372:
        if_battle_var_greater 0, 3
                set_battle_var 0, 0
                set_target SELF
                use_item TONIC, POTION
                end_if
        attack POISON, FIRE_2, DISCHORD
        wait
        attack BATTLE, BATTLE, SPECIAL
        wait
        attack BATTLE, RASP, SLOW
        end

        if_self_dead
                dlg $4b
                end_battle
                end_if
        if_hit
                attack BATTLE, NOTHING, NOTHING
                add_battle_var 0, 1
                end_retal

; ------------------------------------------------------------------------------

; officer (locke steals clothes)
AIScript::_373:
        attack BATTLE, BATTLE, BATTLE
        end

        if_cmd STEAL
                set_battle_switch 13, 5
                clr_battle_switch 13, 4
                hide_monsters MONSTER_3, INSTANT
                restore_monsters MONSTER_4, INSTANT
                battle_event $0e
                kill_monsters MONSTER_3, INSTANT
                end_retal

; ------------------------------------------------------------------------------

; cadet
AIScript::_374:
        if_battle_id $003b
                attack BATTLE, BATTLE, SPECIAL
                end_if
        end

        end_retal

; ------------------------------------------------------------------------------

; unused
AIScript::_375:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; unused
AIScript::_376:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; flashback soldier
AIScript::_377:
        end

        end_retal

; ------------------------------------------------------------------------------

; esper vs. kefka
AIScript::_378:
        set_target KEFKA_3
        attack FIRE
        attack FIRE_2
        attack FIRE_3
        battle_event $1a
        end_battle
        end

        end_retal

; ------------------------------------------------------------------------------

; battle event
AIScript::_379:
        target_off SELF
        if_battle_id $0180
                battle_event $13
                kill_monsters MONSTER_1, INSTANT
                end_if
        if_battle_id $0181
                battle_event $14
                end_battle
                end_if
        if_battle_id $0182
                battle_event $15
                end_battle
                end_if
        if_battle_id $0185
                battle_event $18
                end_battle
                end_if
        if_battle_id $0186
                battle_event $19
                end_battle
                end_if
        if_battle_id $0189
                battle_event $1e
                end_battle
                end_if
        end

        end_retal

; ------------------------------------------------------------------------------

; unused
AIScript::_380:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; atma
AIScript::_381:
        if_monster_switch_set 0
                dlg $83
                short_glow MONSTER_1
                attack NOTHING
                wait
Ot6FuseAtma:                    ; ot6: the fuse is lit from here (ot6_fuse.asm)
                short_glow MONSTER_1
                attack NOTHING
                wait
Ot6FuseAtmaFire:                ; ot6: ... to here, the turn that fires it
                clr_monster_switch 0    ; ot6: before the move, not after it
                long_glow MONSTER_1     ;   (ot6_fuse.asm, the idiom)
                set_target NOTHING
                attack ULTIMA
                end_if
        if_hp SELF, 32640
                set_target NOTHING
                attack FIRE_3, CLEANSWEEP, QUAKE
                wait
                set_target NOTHING
                attack FIRE_3, METEOR, FLARE_STAR
                wait
                set_target NOTHING
                attack METEOR, QUAKE, CLEANSWEEP
                wait
                set_target NOTHING
                attack FIRE_3, FIRE_3, FLARE_STAR
                end_if
        if_monster_switch_clr 3
                dlg $8b
                long_glow MONSTER_1
                set_monster_switch 3
                end_if
        attack FIRE_3, ICE_3, S_CROSS
        wait
        attack BOLT_3, ICE_3, FIRE_3
        wait
        attack BOLT_3, BOLT_3, S_CROSS
        wait
        attack FIRE_3, N_CROSS, N_CROSS
        end

        if_self_dead
                boss_death
                end_if
        if_hit
                if_monster_switch_clr 0
                attack BATTLE, NOTHING, NOTHING
                add_battle_var 3, 1
                if_battle_var_greater 3, 12
                        set_monster_switch 0
                        set_battle_var 3, 0
                        end_retal

; ------------------------------------------------------------------------------

; unused
AIScript::_382:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

; unused
AIScript::_383:
        attack BATTLE
        end

        end_retal

; ------------------------------------------------------------------------------

        end_fixed_block

; ------------------------------------------------------------------------------

.delmac attack
.delmac set_target
.delmac dlg
.delmac if_hit
.delmac if_level_greater
.delmac wait
.delmac end

; ------------------------------------------------------------------------------
