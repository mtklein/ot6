; ------------------------------------------------------------------------------
; OT6: faults the v0.65 abilities coverage found
; (build/attempts/wt/v065-abilities/HANDOVER.md, F1-F3), fixed in bank $f1
; (ot6_code's bank is full), reached by jsl from the bank $f0 code they serve.
; ------------------------------------------------------------------------------

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; [ Retort's riposte is queued, and is free ]
;
; F1.  Taking Retort's stance costs its 10 MP; the counter the stance answers a
; hit with (CheckRetal's @4cc3: command $07, attack $56) is queued through the
; same CreateAction, whose Ot6AbilityCost charged it the 10 MP again each time.
; So @4cc3 takes the price off the entry it has just queued, and nothing else
; is touched: a tech picked from the menu is always paid for.
;
; The stance bit ($3e4c.0) cannot tell the two apart.  The menu opens at a full
; gauge and the pick is priced as it is queued, while the stance still stands;
; QueueAction clears the bit only when that entry comes up.  (The first cut
; read the bit, and any tech picked on the turn after Retort was free.)  Nor
; can "the actor's counter pointer is this entry" ($32cd,x, Ot6QueueFold's
; test): with a counter already pending the riposte is appended after it, and
; the pointer names the other.
;
; Ot6RiposteSet: the two stores @4cc3 made itself, here for the bytes.
; Ot6RiposteFree: x = the character whose counter CreateRetalAction has just
; queued.  CreateAction links a new entry at the end of the actor's chain (the
; last entry points at itself), so that is the riposte.
; a8/i8, db=$7e.  Preserves x and y; clobbers a.
.proc Ot6RiposteSet
        .a8
        .i8
        lda     #$07
        sta     $3a7a
        lda     #$56
        sta     $3a7b
        rtl
.endproc

.proc Ot6RiposteFree
        .a8
        .i8
        phy
        ldy     $32cd,x         ; the first of his pending counters
@next:  tya
        cmp     $3184,y
        beq     @last           ; the last points at itself
        lda     $3184,y
        tay
        bra     @next
@last:  asl
        tay
        lda     #$00
        sta     $3620,y         ; its mp cost, as InitPlayerAction reads it
        ply
        rtl
.endproc

.a8
.i16

; [ does an attacker special effect write the number itself? ]
;
; DoAttackerEffect runs at the end of CalcAttackEffect, after CalcDmg (and
; Ot6BoostDmg's multiplier at its tail), and these effects overwrite $11b0:
; $19 Exploder (the caster's HP), $1a Blow Fish (1000), $1b Pearl Wind (the
; caster's max HP), $1e Step Mine (the play clock), $3d Revenge (max HP less
; HP) and $15 Mantra (the caster's HP over the bodies it heals).  So no boost
; moves their number (Ot6SpellNoNumber).  Magic-only effects: a weapon's are
; $00-$0f and an item's $48 and up (LoadWeaponProp, LoadItemProp).
;
; in: A = the effect id.  out: carry set = it writes the number.  a8, either
; index width; preserves A, X and Y.
.proc Ot6OwnNumber
        .a8
        cmp     #$19
        beq     @own
        cmp     #$1a
        beq     @own
        cmp     #$1b
        beq     @own
        cmp     #$1e
        beq     @own
        cmp     #$3d
        beq     @own
        cmp     #$15
        beq     @own
        clc
        rtl
@own:   sec
        rtl
.endproc

; [ the boost level Ot6BoostDmg multiplies by, 0 for a number it cannot move ]
;
; F2.  A no-boost lore's raised point is dropped at the turn's end
; (OT6_SPELLNONE, Ot6ActionEnd), so it is still pending while the lore runs,
; and Ot6BoostDmg doubled Revenge's and Pearl Wind's CalcDmg number (75 ->
; 150).  That number was never dealt: DoAttackerEffect, at the end of
; CalcAttackEffect, overwrites $11b0 with the effect's own (Revenge dealt 0 at
; full HP, Pearl Wind healed his 3975 max HP,
; build/attempts/wt/v065-abilityfix/f2-probe.log).  The multiplier now leaves
; such a number alone, on every kit (a Lore, a Sketch, a Blitz's Mantra), so a
; point gains nothing anywhere on the way.  (A fraction of HP/MP, $11a4 bit 7,
; is left as it was: CalcDmgRatio replaces it per target, and the Dance suites
; read the multiplier's own in and out on those steps.)
;
; in place of Ot6BoostDmg's `jsl Ot6BoostLevel`: the same contract (a8/i16,
; x = the attacker, db=$7e; out: A = the level, Z on it).
.proc Ot6BoostLevelKept
        .a8
        jsl     Ot6BoostLevel
        beq     @out            ; unboosted
        jsl     Ot6CalcDiscarded
        bcc     @out            ; the number stands (A and Z: the level)
        lda     #$00            ; its own effect writes it: nothing to buy
@out:   rtl
.endproc

; [ does the attack's own effect write the number CalcDmg just left? ]
;
; in: the attack loaded at $11a0-$11ad (db=$7e).  out: carry set = it does
; (Ot6OwnNumber on $11a9, the effect id doubled by LoadMagicProp).  a8, either
; index width; preserves A (N and Z on it), X and Y.
.proc Ot6CalcDiscarded
        .a8
        pha
        lda     $11a9
        lsr
        jsl     Ot6OwnNumber
        pla
        rtl
.endproc

; [ a tier that strikes a whole side is cast on the whole side ]
;
; F3.  Haste folds to Haste2 and Slow to Slow 2 (Ot6FoldTbl), at Haste2's
; and Slow 2's price, but the fold kept the one body the head's cursor aimed
; at, so Haste2 hasted one ally of four.  Those two are the tiers whose own
; record targets a whole side (MagicProp +0 bit $08: Haste2 $29, Slow 2 $69,
; where Haste and Slow are single, $01 and $41), vanilla's own second tier of
; a single-target status, "the same status on every body"
; (docs/design/boost-rewards.md).  So the fold casts it on every body of the
; side aimed at; the cast's own targeting drops the absent and fallen
; (ChooseTarget, CheckTargetsPresent), as for a Haste2 cast from the list.
; Every other tier keeps its head's aim: Fire 2, Bio, Cure 2 and Life 2 take
; one body or many as their heads do.
;
; Ot6TierSpread: in A = the tier just folded; widens the queue's targets in
; $b8/$b9 (Ot6QueueFold, before CreateAction stores them).
; Ot6TierSpreadQueued: the same on queue slot y's targets, $3520,y (Ot6MimicFold:
; mimicreplace has already copied them).
; a8, either index width; db=$7e.  Preserves A, X and Y.
.proc Ot6TierSpread
        .a8
        php
        longi
        .i16
        pha
        phx
        jsr     WholeSide
        bcc     @out
        lda     $b8
        beq     @mon
        lda     #$0f            ; the party's four
        sta     $b8
        bra     @out
@mon:   lda     $b9
        beq     @out
        lda     #$3f            ; the six monsters
        sta     $b9
@out:   plx
        pla
        plp
        rtl
.endproc

.proc Ot6TierSpreadQueued
        .a8
        php
        longi
        .i16
        pha
        phx
        jsr     WholeSide
        bcc     @out
        lda     $3520,y
        beq     @mon
        lda     #$0f
        sta     $3520,y
        bra     @out
@mon:   lda     $3521,y
        beq     @out
        lda     #$3f
        sta     $3521,y
@out:   plx
        pla
        plp
        rtl
.endproc

; in: A = a spell id; a8/i16.  out: carry set = its record targets a whole
; side (MagicProp +0 bit $08).  Clobbers A and X.
.proc WholeSide
        .a8
        .i16
        longa
        and     #$00ff
        pha
        asl
        asl
        asl                     ; id * 8
        sec
        sbc     $01,s           ; id * 7
        asl                     ; id * 14, MagicProp's stride
        tax
        pla
        shorta0
        lda     f:MagicProp,x
        and     #$08
        cmp     #$08            ; carry = bit $08
        rts
.endproc

.segment "ot6_code"
