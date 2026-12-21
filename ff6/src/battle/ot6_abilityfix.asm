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

.segment "ot6_code"
