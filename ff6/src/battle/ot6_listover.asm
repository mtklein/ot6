; ------------------------------------------------------------------------------
; OT6: an open list shows the prices the fight's end leaves (#595)
;
; Reached by a jsl that takes the place of Ot6FightOver's loop over the four
; (ot6_boost.asm), so the code of bank $f0 after it keeps its place.
; ------------------------------------------------------------------------------

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; [ the fight is decided: the four's points go back, and an open list shows it ]
;
; #595.  A list open as the last enemy falls (the others' blows land while a
; character sits in it) went on showing the prices at the boost just taken
; back, row greys and the side window's price, for the frames until the window
; closed (about 13), while its A priced the row at what was left
; (battle_setzergrey at seed shift 52, build/attempts/wt/v064-setzergrey/).
; So a boost that goes back here re-prices the lists as R and L do (Ot6Boost's
; @refold): the magic list's bytes and greys (Ot6RecheckMagic), and the rows
; drawn again (OT6_RESTAGE, which Ot6RestageGate_ext spends on an open list
; and drops with none).  Main loop only, as WinBattle, _c24903 and Cmd_23 are.
; jsl from Ot6FightOver, in place of its loop over the four.
; a8/i16, db = $7e.  Clobbers a and x.
.proc Ot6FightOverAll_ext
        .a8
        .i16
        ldx     #$0006
@each:  lda     OT6_BOOST_REVEALED,x
        beq     @next
        jsl     Ot6RanAway
        lda     OT6_BOOST_REVEALED,x
@kept:  bne     @next           ; (mutant_rom.py's seam: a bra, nothing shown)
        txa                     ; the character's entity offset
        jsl     Ot6RecheckMagic
        lda     #$80
        sta     f:$7e0000+OT6_RESTAGE
@next:  dex
        dex
        bpl     @each
        rtl
.endproc

.segment "ot6_code"
