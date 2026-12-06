; ------------------------------------------------------------------------------
; OT6: a loaded game's spears go back to the bag when nobody may hold them
; (#588)
;
; v0.51 to v0.56 let whoever wore the Dragoon Boots equip any spear (#567).
; The owner, from play (2026-12-04): "let's maybe just remove the idea of
; dragoon boots allowing spears to equip for now" (the boots turn Fight into
; Jump, so a spear they lend never swings beside a Genji Glove or anything
; else).  The equip checks are vanilla's again, and vanilla checks a weapon
; only as it is equipped: a save from those versions could keep the spear in
; a hand that may not hold it for good.  So every load looks, once: a spear
; (the lance group, $1d-$24) in either hand of actors 0-12 that the Equip menu
; would not offer them goes to the bag, and the hand is empty.  The rule is
; the menu's own (GetCharEquipMask): the actor's bit of the item's equip word,
; and bit 15 under a Merit Award or for the revealed Leo (#552).  A save with
; no such spear is left as it is.
; ------------------------------------------------------------------------------

OT6_SPEAR_FIRST = ITEM::MITHRIL_PIKE
OT6_SPEAR_LAST = ITEM::IMP_HALBERD

; jsr from Ot6CodexLoaded, after vanilla has copied the slot into $1600-$1fff
; and checked its sum.  a8/i16, any db.  Clobbers a, x and y.
.proc Ot6SpearReturn
        .a8
        .i16
        ldx     #$0000          ; the character block
@block: lda     f:$7e1600,x     ; its actor
        cmp     #CHAR_PROP::GOGO+1
        bcs     @next           ; Umaro (the Bone Club), a guest
        jsr     Mask            ; -> y = the equip bits the actor has
        jsr     Hand
        inx
        jsr     Hand            ; the other hand
        dex
@next:  longa
        txa
        clc
        adc     #$0025
        tax
        shorta
        cpx     #$0250          ; 16 blocks
        bcc     @block
Ot6SpearDone:                   ; (tools/tests/save_golden.lua reads the game here)
        rts

; x = the block, a = its actor -> y = its equip mask.  preserves x.
Mask:   phx
        longa
        and     #$00ff
        tay
        lda     #$0001
:       dey
        bmi     :+
        asl
        bra     :-
:       pha                     ; [1,s] the mask, [3,s] the block
        shorta
        lda     f:$7e1623,x
        cmp     #ITEM::MERIT_AWARD
        beq     @heavy
        lda     f:$7e1624,x
        cmp     #ITEM::MERIT_AWARD
        beq     @heavy
        lda     f:$7e1600,x
        cmp     #CHAR_PROP::GOGO
        bne     @mask
        lda     f:OT6_LEO_FLAG
        and     #OT6_LEO_BIT
        beq     @mask
@heavy: lda     $02,s
        ora     #$80            ; bit 15
        sta     $02,s
@mask:  ply
        plx
        rts

; x = the block (+1 for the left hand), y = the mask: a spear the mask does
; not answer goes to the bag.  preserves x and y.
Hand:   lda     f:$7e161f,x
        cmp     #OT6_SPEAR_FIRST
        bcc     @out
        cmp     #OT6_SPEAR_LAST+1
        bcs     @out
        phx
        phy
        longa
        and     #$00ff
        pha                     ; [1,s] the item, [3,s] the mask, [5,s] the hand
        asl
        pha
        asl
        asl
        asl
        asl                     ; * 32
        sec
        sbc     $01,s           ; * 30: its ItemProp record
        tax
        pla
        lda     f:ItemProp+1,x
        and     $03,s
        shorta                  ; (sep keeps the 16-bit z)
        bne     @keep
        ; the bag: the item's own stack, else the first empty cell
        ldx     #$0000
@stack: lda     f:$7e1869,x
        cmp     $01,s
        bne     :+
        lda     f:$7e1969,x
        beq     :+
        cmp     #99
        bcc     @add
:       inx
        cpx     #$0100
        bcc     @stack
        ldx     #$0000
@empty: lda     f:$7e1869,x
        cmp     #$ff
        beq     @new
        inx
        cpx     #$0100
        bcc     @empty
        bra     @keep           ; (no cell: more kinds than the game has)
@new:   lda     $01,s
        sta     f:$7e1869,x
        lda     #$00
@add:   inc     a
        sta     f:$7e1969,x
        longa
        lda     $05,s           ; the hand, empty
        tax
        shorta
        lda     #$ff
@takeoff:                       ; (mutant_rom.py's seam: the store)
        sta     f:$7e161f,x
@keep:  pla
        pla
        ply
        plx
@out:   rts
.endproc

.a8
.i16
