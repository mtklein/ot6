; ------------------------------------------------------------------------------
; Divine abilities (kit slot 8): the resolution-time halves
;
; The owner's rule (2026-10-11, kits.md "Divines"): a divine's one gate is a
; full 3-BP boost, as in Octopath Traveler.  No once-a-battle limit, no
; Broken-target condition: a divine can be used again in the same battle
; whenever the bank holds three points.  Each divine's 3-BP test sits where
; its command already decides what the boost buys (Cyan's SwdTech window,
; Setzer's table, Ot6FoldSteps, Ot6RunicRaise, the Tools passes, the Morph
; gate); this file holds the two whose effect is decided where the target
; exists:
;   Ot6Oblivion     Cleave (Cyan), the SwdTech window's 3-BP row
;   Ot6Assassinate  Shadow's divine, on a hit of a 3-BP action
; BP is spent through Ot6ActionEnd like any boosted action.
;
; Sabin's Bum Rush (#388) is built here too: its gate sits in two places
; (the Blitz list's grey and confirm, Ot6BushidoRowGrey's blitz arm; the
; command, Ot6BlitzTake), and what the
; full boost buys is the Blitz row's own: Ot6BoostDmg's x8 on each of its
; four blows (Ot6HitCountTbl).
; ------------------------------------------------------------------------------

OT6_BUMRUSH       = $64         ; Bum Rush's attack id (blitz 8)
OT6_BUMRUSH_BOOST = 3           ; the divine's one gate: a full boost
OT6_PUMMEL        = $5d         ; blitz 1, the fallback under three points

; [ Cleave (Cyan, SwdTech tech 8): instant death, or the heaviest cut ]
;
; The tech is vanilla swdtech 8, attack id $5c, which magic_prop builds as a
; pure instant-death strike: power 0, Status-1 $80 (Death), the $11a2.1
; instant-death-spell flag, and $11a7.0 "auto-miss if the target is immune
; to the status".  It is reached only on the SwdTech window's 3-BP row
; (Ot6BushidoTech), so the boost has always been paid when this runs.
;
; The target is read at the one point where it exists and the attack's
; properties are still editable: immediately after ChooseTarget in
; CalcAttackEffect (battle_main.asm), which fills $b8/$b9 for this attack
; (swdtech is in RetargetCmdTbl, so the target is re-chosen here).
;
;   killable                -> mark Death directly in the target's "status to
;                              set" ($3dd4, applied by UpdateStatus for every
;                              present entity independent of the hit roll): a
;                              guaranteed kill.
;   death-immune (a boss)   -> four shields off (Ot6CleaveStrip, #388), and
;                              the props are patched in place to the
;                              heaviest single cut a record can carry: power
;                              255, Status-1 cleared, the instant-death and
;                              auto-miss flags cleared, and the base damage
;                              recomputed at that power (Ot6CleaveDmg).  The
;                              record ignores defence already ($11a2 $20).
;                              A boss is the case a full boost must still
;                              pay for: the old fallback set Quadra Slice's
;                              power of 70 after CalcDmg had run, so it
;                              landed nothing at all.
;
; Cleave's record strikes the whole enemy side: SwdTech has no target select
; (it is in RetargetCmdTbl), and ChooseTarget's pick for its targeting ($7a)
; is every monster.  Before #388's second call only the primary target (the
; lowest slot) was read: a killable primary died and the bodies beside it
; took the record's own Death roll; a death-immune primary turned the record
; into the cut, and a killable body beside it took the cut instead of Death.
; Since that call (the TLM's, 2026-11-10) each body struck is read: each
; killable one takes the Death mark (Ot6CleaveMark), and each death-immune one
; loses four shields (Ot6CleaveStrip) and takes the cut, unsplit ($11a2 bit 6:
; each body takes the whole cut, not the half vanilla gives a spread).  The
; record is patched to the cut when any struck body is death-immune; a killable
; body beside it dies by its mark whatever the cut does.
;
; entry: jsl from CalcAttackEffect just after ChooseTarget. a16/i8, db=$7e;
; x = attacker entity offset, $b8/$b9 = target mask, $3a7d = attack id. preserves
; x (the caller indexes it right after) and y; may edit $11a6/$11aa/$11a2/$11a7.

OT6_CLEAVE_BOSS_POWER = 255
OT6_CLEAVE_SHIELDS    = 4       ; Break's 3-BP ceiling (Ot6BreakChips)

.proc Ot6Oblivion
        php
        shortai
        .a8
        .i8
        lda     $3a7d
        cmp     #$5c            ; cleave's attack id?
        bne     done            ; no: this attack is untouched
        jsr     Ot6CleaveStrip  ; each death-immune body struck: four shields
        jsr     Ot6CleaveMark   ; each killable body struck: Death; carry set
        bcc     done            ;   if a death-immune one was struck
        lda     #OT6_CLEAVE_BOSS_POWER
        sta     $11a6
        stz     $11aa           ; clear Status-1 to inflict, so no Death $80
        lda     $11a2
        and     #$fd            ; clear the instant-death-spell flag (bit 1)
        ora     #$40            ; no split: each body takes the whole cut
        sta     $11a2
        lda     $11a7
        and     #$fe            ; clear auto-miss-if-status-immune (bit 0)
        sta     $11a7
        jsr     Ot6CleaveDmg    ; and the cut's damage, which CalcDmg priced
                                ;   at the record's power 0 before this hook
done:   plp
        rtl
.endproc

; [ Cleave's Death: each killable body it strikes dies ]
;
; Walks the struck mask (monsters $b9, then the party $b8) and marks Death
; in each killable body's "status to set" ($3dd4, applied by UpdateStatus
; for every present entity independent of the hit roll): a guaranteed kill.
; A death-immune body ($3aa1 bit 2) is left to the strip and the cut.
; a8/i8, db=$7e.  out: carry set iff a death-immune body was struck.
; Preserves x and y; clobbers A.
.proc Ot6CleaveMark
        .a8
        .i8
        phy
        lda     #$00
        pha                     ; [$02,s] a death-immune body was struck
        lda     $b9
        pha                     ; [$01,s] the monster mask, walked
        ldy     #$08            ; entity offset of monster slot 0
@mon:   lda     $01,s
        lsr
        sta     $01,s
        bcc     @mnext
        jsr     @one
@mnext: iny
        iny
        cpy     #$14            ; 8 + 6*2
        bcc     @mon
        lda     $b8
        and     #$0f
        sta     $01,s           ; the party mask, walked
        ldy     #$00
@chr:   lda     $01,s
        lsr
        sta     $01,s
        bcc     @cnext
        jsr     @one
@cnext: iny
        iny
        cpy     #$08
        bcc     @chr
        pla
        pla                     ; the death-immune flag
        ply
        cmp     #$01            ; carry set iff it was set
        rts
@one:   lda     $3aa1,y
        bit     #$04            ; death-immune (a boss)?
        bne     @immune
        lda     $3dd4,y
        ora     #$80            ; Death (status to set): a guaranteed kill
        sta     $3dd4,y
        rts
@immune:
        lda     #$01
        sta     $04,s           ; the flag ([$02,s] above, past the return)
        rts
.endproc

; [ Cleave strips four shields off each death-immune body it strikes ]
;
; #388 (the TLM's call, 2026-11-09): against a boss Cleave was one power-255
; cut and one katana chip for a full bank, which a keyed 3-BP Fight out-earns.
; Now each death-immune body in the record's target mask also loses four
; shields, Break's 3-BP ceiling (Ot6BreakChips), whatever its keys, the
; way Shadow's Assassinate makes a full boost pay against what it cannot
; kill.  Killable bodies are unchanged: Death (Ot6CleaveMark).  The take comes
; before the hit rolls, and the cut is the hit that breaks: since #542 it
; lands as a hit on an unbroken body (Ot6TakeShields marks OT6_HITBRK), not
; doubled (x1.3 if the body keys the katana, #571), and it chips nothing
; more off it.
; a8/i8 (Ot6Oblivion's shortai), db=$7e.  Preserves x and y; clobbers A.
.proc Ot6CleaveStrip
        .a8
        .i8
        phy
        lda     $b9             ; monster mask (slots 0-5)
        pha                     ; [$01,s] the mask, shifted as it is walked
        ldy     #$08            ; entity offset of monster slot 0
@mon:   lda     $01,s
        lsr
        sta     $01,s
        bcc     @next           ; not struck
        lda     $3aa1,y
        bit     #$04            ; death-immune (a boss)?
        beq     @next           ; killable: Death, as before
        lda     #OT6_CLEAVE_SHIELDS
        jsr     Ot6TakeShields
@next:  iny
        iny
        cpy     #$14            ; 8 + 6*2
        bcc     @mon
        pla
        ply
        rts
.endproc

; [ a SwdTech picked at random: never Cleave ]
;
; RandBushido (battle_main.asm) picks a random known tech for a Muddled or
; Charmed Cyan and at the Colosseum: vanilla's range is 0..$2020, every tech
; known, which assumed the techs are learned in order.  Cleave (tech 7,
; attack $5c) is the divine, whose one gate is a full 3-BP boost, and a
; random pick spends none; and since #379 Cleave is learned at the Phantom
; Train farewell, ahead of the techs between, so vanilla's range would also
; reach techs he does not know (Dispatch..Quadra Slam plus Cleave counts 5,
; and 0..4 names Empowerer).  The range is the run of techs 0..6 he knows,
; Ot6BushidoCeil's ceiling + 1: Cleave out, and nothing unlearned in.  The
; Mimic exception (kits.md "Divines": a Gogo's copy of a Cleave is free) is a
; copy, not a pick, and is untouched.
; jsl in place of `lda $2020 / inc`.  a8, db = $7e.  out: A = the number of
; techs the pick ranges over (RandA's bound, 1..7).  rtl.
.proc Ot6RandBushidoTop
        .a8
        jsl     Ot6BushidoCeil  ; the highest tech of the run (0-6)
        inc     a
        rtl
.endproc

; [ the heavy cut's base damage: CalcMagicDmg's formula at the new power ]
;
; ExecAttack runs CalcDmg before CalcAttackEffect, so the base damage in
; $11b0 was computed from the record's power, 0, before Ot6Oblivion knew the
; target was a boss.  This recomputes it the way CalcMagicDmg does
; (battle_main.asm): power x 4 + magic power x power x level / 16, with
; $11ae = the attacker's magic power and $11af = its level (InitAttacker's),
; through the hardware multiplier, saturating at $ffff (the 9,999 cap is
; downstream).  The /16 is taken from magic power x power before the level
; multiply, which floors at most 15/16 x level below vanilla's order.
; a8/i8 (Ot6Oblivion's shortai), db = $7e; clobbers A; preserves X (the
; attacker, which CalcAttackEffect indexes the MP charge by right after).
.proc Ot6CleaveDmg
        .a8
        .i8
        phx
        lda     $11ae           ; magic power
        sta     f:$004202       ; hWRMPYA
        lda     $11a6           ; power
        sta     f:$004203       ; hWRMPYB
        nop
        nop
        nop
        nop
        longa
        lda     f:$004216       ; magic power x power
        lsr
        lsr
        lsr
        lsr                     ; / 16
        sta     OT6_SCR_SLOT2
        lda     $11a6
        and     #$00ff
        asl
        asl                     ; power x 4
        ldx     $11af           ; level, counted down
        beq     @out
@lv:    clc
        adc     OT6_SCR_SLOT2
        bcs     @sat
        dex
        bne     @lv
        bra     @out
@sat:   lda     #$ffff
@out:   sta     $11b0
        shorta
        plx
        rts
.endproc

; ------------------------------------------------------------------------------

; [ Assassinate (Shadow, divine): the gate and the kill ]
;
; x = attacker, y = target, both entity offsets.  A hit of Shadow's, on an
; action he boosted with all three points, kills a Broken non-boss: Death is
; marked in the target's "status to set" ($3dd4, SetStatus1's byte, applied
; by UpdateStatus at the tail of the same action for every present entity,
; whatever the hit roll).  The 3-BP boost is the divine's one gate (kits.md
; "Divines"); it can be used again in the same battle.  Anything else leaves
; the attack as it was: an attacker who is not Shadow (char id $03, $3ed8
; keyed by the entity offset since offset = slot*2) and not a Gogo throwing
; (#547: Throw is Shadow's command, so a Gogo's Throw, command $08 in $b5,
; carries the divine; his other commands do not), an action boosted by
; fewer than three points (OT6_BOOST_REVEALED, still pending until
; Ot6ActionEnd charges it), a counterattack (Interceptor's, which no
; ActionEnd charges), a character target, an unbroken target, or a
; boss ($3aa1 bit 2, the instant-death protection ScimitarEffect reads;
; Death cannot kill it).
;
; Two callers, because of where a break is decided inside one action.
; Ot6HitJoin (ot6_break.asm) calls it for every landed hit, after both chip
; procs have run, so the hit that empties the last shield reads its own
; break here: the "shields down: break" store to OT6_BROKEN_TICKS (Ot6Chip,
; Ot6ClassChip) comes first, this gate next, then _c262ef's ApplyDmg takes
; the doubled hit off the HP and ExecAttack's UpdateStatus applies the
; Death.  The hit that breaks a non-boss is the kill (#239).  Ot6Assassinate
; below calls it from the ChooseTarget hook point, before the hit roll, for a body
; already Broken when Shadow's attack resolves.
;
; a8; the index width is the caller's (Ot6HitJoin i16, Ot6Assassinate i8),
; so every index test goes through a and nothing compares an immediate
; against x or y.  db=$7e.  preserves x/y; clobbers a.

.proc Ot6AssassinateGate
        .a8
        txa                     ; attacker entity offset, width-neutral test
        cmp     #$08
        bcs     done            ; monster attacker: never
        lda     $3ed8,x         ; attacker char id
        cmp     #$03            ; CHAR::SHADOW
        beq     @who
        cmp     #OT6_CHAR_GOGO  ; #547: a Gogo's Throw (Shadow's command;
        bne     done            ;   ot6_gogo.asm), or his Mimic of one
        lda     $b5
        cmp     #$08            ; Throw
        bne     done            ; anyone else, or Gogo's other commands: dormant
@who:
        lda     OT6_BOOST_REVEALED,x
        cmp     #$03            ; the divine's one gate: a full 3-BP boost
        bcc     done            ;   on the action this hit belongs to
        lda     $b1             ; ...and not a counterattack (Interceptor's
        lsr                     ;   bite, $b1.0): a counter is no action of
        bcs     done            ;   his, and a boost raised in his open menu
                                ;   is not spent on it
        tya                     ; target entity offset, width-neutral test
        cmp     #$08
        bcc     done            ; a character target: not an enemy
        lda     OT6_BROKEN_TICKS,y
        beq     done            ; not Broken, this hit's chip included
        lda     $3aa1,y
        bit     #$04            ; a boss (instant-death protected)?
        bne     done            ; yes: Death cannot kill it
        lda     $3dd4,y
        ora     #$80            ; Death (status to set)
        sta     $3dd4,y
done:   rts
.endproc

; [ Assassinate at the ChooseTarget hook point: the primary monster target ]
;
; The hook point Oblivion uses, after ChooseTarget in CalcAttackEffect, where the
; target mask exists and the hit has not rolled.  Resolves $b9's lowest
; monster bit to its entity offset and puts it to the gate above, so a body
; already Broken dies whatever the hit roll.  The hit that breaks a body
; reaches the gate from Ot6HitJoin instead.
;
; entry: jsl from CalcAttackEffect just after ChooseTarget (beside Ot6Oblivion).
; a16/i8, db=$7e; x = attacker entity offset, $b8/$b9 = target mask. preserves
; x (the caller indexes it right after) and y.

.proc Ot6Assassinate
        php
        shortai
        .a8
        .i8
        phy
        ; --- primary target -> entity offset. $b8 low = characters (bit c ->
        ;     offset c*2), $b9 high = monsters (bit m -> offset 8 + m*2). We want
        ;     an enemy, so scan the monster half only. ---
        ldy     #$08
        lda     $b9             ; monster mask (slots 0-5)
@mon:   lsr
        bcs     @have
        iny
        iny
        cpy     #$14
        bcc     @mon
        bra     done            ; no monster target: the attack stands
@have:  jsr     Ot6AssassinateGate
done:   ply
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ Bum Rush (Sabin's divine): under three points it is Pummel ]
;
; #388 (the TLM's call, 2026-11-09; kits.md "Divines").  Bum Rush is the
; Blitz list's eighth row, taught by Duncan in the World of Ruin, and it is
; offered at three points pending only: the list greys it under three and
; the A button refuses it (Ot6BushidoRowGrey's blitz arm, the same grey
; Master's Mark and Jackpot take).  At three it is the Blitz row at the full
; boost: four blunt blows (Ot6HitCountTbl +3), each at Ot6BoostDmg's x8,
; for 99 MP (Ot6BoostPriceFor's cap; the row's base is the 99 ceiling).
;
; A Blitz commits from the list with no target select, so SABIN's own pick
; is never taken back to fewer points: the list's grey and confirm are his
; gate, and the queue prices the row at the three it was picked at.  This
; proc is the command's own check, for a copy whose boost is read at
; execution: a Gogo's Mimic, which skips the list and the queue's price
; (mimicreplace copies the queued word without CreateAction).  Under three of
; Gogo's points the copy is Pummel at the boost he has, and free, as every
; Mimic is (kits.md "Divines"; battle_bumrushmimic).  A queue-side rewrite
; for a take-back (Ot6BumRushQueue, #388's first build) is gone: no path
; reaches the queue with Bum Rush under three points (review of 7b94f5f9).
;
; jsl from Cmd_0a in place of `jsl Ot6HitCount`, with A = $b6, the blitz's
; attack id, and y = the attacker's entity offset (ExecCmd's txy).  a8,
; either index width, db=$7e.  Tail-jumps Ot6HitCount, whose rtl returns to
; Cmd_0a with A = the id (perhaps now Pummel's) and the flags it promises.
.proc Ot6BlitzTake
        .a8
        cmp     #OT6_BUMRUSH
        bne     @go
        pha
        tya                     ; width-neutral: a character's command?
        cmp     #$08
        bcs     @keep           ; (a monster carries no boost: untouched)
        lda     OT6_BOOST_REVEALED,y
        cmp     #OT6_BUMRUSH_BOOST
        bcs     @keep           ; the full boost: Bum Rush
        pla
        lda     #OT6_PUMMEL     ; under it: Pummel at the boost left
        sta     $b6
        bra     @go
@keep:  pla
@go:    jml     Ot6HitCount
.endproc

; [ Bum Rush: each blow takes a shield, whatever the body's keys ]
;
; #388's second call (the TLM's, 2026-11-10): as built, Bum Rush's four blows
; chipped only a body that keys blunt, so at a boss whose shields take no
; blow (Doom) the keyed 3-BP Fight out-earned it.  Now each landed blow takes
; one shield, keyless like OT6's Break: one Bum Rush strips four, so it breaks
; a body at four or fewer shields, and the blows after the break land Broken
; (Ot6StateDmg doubles them; the breaking blow lands unbroken, #542).  A body that keys
; blunt loses its shield to the class chip instead (Ot6ClassChip, which
; also reveals the key), so a blow never takes two.  The gates are the class
; chip's: a monster target, not Broken (Ot6TakeShields), not wounded or
; petrified, not a resolved heal; and the attack is Bum Rush ($3410, set at
; execution by Cmd_0a's InitCmdTarget, so a Gogo's Pummel fallback reads $5d)
; from a character.
; jsr from Ot6HitJoin before Ot6ClassChip.  a8/i16, x = attacker, y = target,
; db=$7e.  Preserves x and y; clobbers A.
.proc Ot6BumRushTake
        .a8
        .i16
        txa                     ; width-neutral: a character's blow?
        cmp     #$08
        bcs     done
        lda     $3410
        cmp     #OT6_BUMRUSH
        bne     done
        tya
        cmp     #$08
        bcc     done            ; a character target: no shields
        lda     $3ee4,y
        bit     #$c0
        bne     done            ; wound/petrify: the hit was theater
        lda     $f2
        lsr
        bcs     done            ; a resolved heal
        lda     f:$7e0000+OT6_ATKCLASS
        beq     @take           ; (classless: nothing keys it)
        bmi     @take           ; (a null-break property: the class chips nothing)
        and     OT6_BP_CLASS,y
        bne     done            ; keyed: the class chip takes this blow's shield
@take:  lda     #$01
        jsr     Ot6TakeShields
done:   rts
.endproc

; [ a Blitz picked at random: never Bum Rush ]
;
; RandBlitz (battle_main.asm) picks a random known blitz for a Muddled or
; Charmed Sabin and at the Colosseum, and spends no boost doing it, so it
; never reaches the divine (kits.md "Divines": every divine closes that
; path).  Pummel is known from his join, so the mask is never empty.
; jsl in place of `clr_a / lda $1d28`.  a8, db=$7e.  out: A = the known
; blitzes but Bum Rush (bit 7), B = 0.  rtl.
.proc Ot6RandBlitzBits
        .a8
        tdc                     ; clr_a: B = 0, as RandBit's caller wants
        lda     $1d28           ; known blitzes
        and     #$7f            ; ...but the divine
        rtl
.endproc
