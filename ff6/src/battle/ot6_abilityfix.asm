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

; [ Haste2, Slow 2 and Ultima are cast on the whole side ]
;
; F3.  Haste folds to Haste2, Slow to Slow 2 (Ot6FoldTbl) and TERRA's Fire at
; three points to Ultima (Ot6FoldTier), each at that spell's price, but the
; fold kept the one body the head's cursor aimed at: Haste2 hasted one ally of
; four, and Ultima, which FF6 only ever casts on a whole side, struck one
; enemy.  Vanilla's second tier of a single-target status is "the same status
; on every body" (docs/design/boost-rewards.md), and "ultima should be ultima"
; (the owner, 2026-12-21).  So the fold casts these three, by name, on every
; body of the side aimed at.  Every other fold keeps its head's aim: Fire 2,
; Bio, Cure 2 and Life 2 take one body or many as their heads do.
;
; Only the targets are set here.  From there each is the spell a cast from the
; list is, by its own unchanged record: Ultima ignores defense and Reflect,
; and vanilla's rule halves it on two or more bodies (CalcAttackEffect @337e;
; its record lacks the "never split" flag, $11a2 bit 6).
;
; Ot6TierSpread: in A = the tier just folded; widens the queue's targets in
; $b8/$b9 (Ot6QueueFold, before CreateAction stores them).
; Ot6TierSpreadQueued: the same on queue slot y's targets, $3520,y (Ot6MimicFold:
; mimicreplace has already copied them), called only when the copy folded.
; a8, either index width; db=$7e.  Preserves A, X and Y.
.proc Ot6TierSpread
        .a8
        pha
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
@out:   pla
        rtl
.endproc

.proc Ot6TierSpreadQueued
        .a8
        pha
        jsr     WholeSide
        bcc     @out
        lda     $3520,y
        beq     @mon
        lda     #$0f
        sta     $3520,y
        bra     @out
@mon:   lda     $3521,y
        beq     @out
        lda     #$3f            ; the six monsters
        sta     $3521,y
@out:   pla
        rtl
.endproc

; in: A = a folded tier's id.  out: carry set = one of the three.  a8.
.proc WholeSide
        .a8
        cmp     #$27            ; Haste2
        beq     @out
        cmp     #$28            ; Slow 2
        beq     @out
        cmp     #OT6_ULTIMA_ID
        beq     @out
        clc
@out:   rts                     ; (an equal cmp leaves the carry set)
.endproc

; [ a folded Ultima is marked: its boost bought the tier, not a multiplier ]
;
; OT6_ULTIMAFOLD, a bit a character, is what Ot6BoostLevel tells a fold's
; Ultima from one cast off a Ragnarok's list by.  Both folds set it here:
; Ot6QueueFold as the cast is queued, Ot6MimicFold as the copy runs (it did
; not, and a 3-point Mimic of a plain Fire dealt x8, capped, for no MP).
; Ot6ActionEnd clears it when the action that cast it is over.
;
; in: A = the tier just folded, x = the character.  a8, either index width.
; Preserves A, X and Y.
.proc Ot6FoldMark
        .a8
        cmp     #OT6_ULTIMA_ID
        bne     @out
        lda     $3018,x
        ora     f:$7e0000+OT6_ULTIMAFOLD
        sta     f:$7e0000+OT6_ULTIMAFOLD
        lda     #OT6_ULTIMA_ID
@out:   rtl
.endproc

; A cast lost between its queue and its run (the caster falls) never reaches
; Ot6ActionEnd, and its mark would take the multiplier from the next Ultima
; she casts off a list.  So a character's next command clears it: any she
; picks ($3a7a under $1e), but an X-Magic's second spell ($17), which shares
; the first's turn.  jsl from Ot6QueueFold, past its counter test.
; a8, either index width; db=$7e.  Clobbers A.
.proc Ot6FoldUnmark
        .a8
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     @out
        lda     $3a7a
        cmp     #$1e
        bcs     @out
        cmp     #$17
        beq     @out
        lda     $3018,x
        eor     #$ff
        and     f:$7e0000+OT6_ULTIMAFOLD
        sta     f:$7e0000+OT6_ULTIMAFOLD
@out:   rtl
.endproc

; [ does a Mimic's boost buy anything on the spell it copies? ]
;
; Ot6SpellNoBoost's question, asked of a copy (Ot6MimicKeep).  Two answers
; differ from a direct cast's: Ultima takes no multiplier from a Mimic,
; whichever Ultima it copies ("ultima should be ultima"), and a tier its
; caster had already folded or cast as itself (Fire 3, Haste2) does not fold
; again, as only a family's head does (Ot6FoldTier).
;
; in: A = the copied spell, as its caster ran it.  out: carry set = nothing.
; a8, either index width; preserves X and Y, clobbers A.
.proc Ot6MimicNoBoost
        .a8
        cmp     #OT6_ULTIMA_ID
        beq     @none
        php
        longi
        .i16
        phx
        ldx     #$0000
@row:   cmp     f:Ot6FoldTbl,x
        beq     @plain          ; a head: it folds
        cmp     f:Ot6FoldTbl+1,x
        beq     @tier
        cmp     f:Ot6FoldTbl+2,x
        beq     @tier
        inx
        inx
        inx
        cpx     #$0018          ; 8 families
        bcc     @row
@plain: plx
        plp
        jml     Ot6SpellNoBoost
@tier:  plx
        plp
@none:  sec
        rtl
.endproc

.segment "ot6_code"
