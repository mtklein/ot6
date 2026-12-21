; ------------------------------------------------------------------------------
; OT6: faults the v0.65 abilities coverage found
; (build/attempts/wt/v065-abilities/HANDOVER.md, F1-F3), fixed in bank $f1
; (ot6_code's bank is full), reached by jsl from the bank $f0 code they serve.
; ------------------------------------------------------------------------------

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; [ SwdTech's charge at the queue, Retort's riposte free ]
;
; Ot6AbilityCost's @swdtech arm.  Taking Retort's stance costs its 10 MP; the
; counter the stance answers a hit with is queued by CheckRetal (@4cc3:
; command $07, attack $56) through the same CreateAction, and was charged the
; 10 MP again each time (F1).  The riposte is the stance's own answer, paid
; for when the stance was taken, so it is free.  The test is the stance bit
; ($3e4c.0): QueueAction clears it when his gauge fills, before any command
; he picks is queued, so the riposte is the one SwdTech ever queued with it
; set (its Cmd_07 toggles the bit back off).
;
; in: A = the resolved attack id ($3a7b), x = the attacker.  a8/i16, db=$7e.
; out: A = the cost.  Preserves x and y.
.proc Ot6SwdTechCost
        .a8
        .i16
        pha
        lda     $3e4c,x
        lsr                     ; carry = in Retort's stance
        pla
        bcc     @priced
        lda     #$00            ; the riposte: free
        rtl
@priced:
        jml     Ot6CostFor      ; the tech's own price (ot6_boost.asm)
.endproc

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

.segment "ot6_code"
