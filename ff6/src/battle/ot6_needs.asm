; ------------------------------------------------------------------------------
; what a grey kit row is short of (#592)
;
; A row of a kit list is grey when its user cannot pay its MP (Ot6AbilityGrey)
; or has not the Boost Points it takes (Ot6BushidoRowGrey and the kits' own).
; The side window named the MP either way, so CYAN with 92 MP and no points saw
; a grey list beside "4 MP Needed".  When the points are what is missing it
; says so: "1 BP Needed".
;
;   SwdTech               a tech's row takes 1, 2 or 3 points of the bank (a
;                         Portrait's free one counted, as R and the grey do)
;   Bestow                1 of his own, to hand over: the free point Makeup gives is
;                         a point, never a pip, and is not handed on (kit-relm.md)
;   the ultimates         3, raised with R: Bum Rush, Master's Mark, Jackpot,
;                         Masterpiece, Break Blade
;
; Short of both, it names the MP: a point comes back each turn by itself, and
; MP does not.  A row grey for another reason (no ally to take it, Mute, the
; purse) keeps its price.
; ------------------------------------------------------------------------------

.segment "ot6_code"

; [ what the side window shows for a row ]
; from Ot6KitNeeded: in the menu update, each frame, so the line moves with the
; cursor and with R and L.  It only reads, and keeps off the battle's scratch:
; the update can come in the middle of the main loop's own pricing.
; in: A = the entry (0-7; not an empty one).  out: A = w7e6178's value: the MP
; price kept for the row (Ot6KitPriceKeep; a gil row's mark), or OT6_NEED_BP +
; the points.  a8/i16, db=$7e.  clobbers X and B; preserves Y.
.proc Ot6KitNeedMark
        .a8
        .i16
        phy
        longa
        and     #$00ff
        tay                     ; y = the entry
        tax
        shorta
        lda     f:$7e0000+OT6_LISTPRICE,x
        cmp     #OT6_NEED_BP
        bcs     @ret            ; a gil row
        pha                     ; [1,s] the price
        jsr     Ot6KitRowPoints
        beq     @price
        pha                     ; [1,s] the points, [2,s] the price
        lda     $62ca
        and     #$03
        asl
        longa
        and     #$00ff
        tax                     ; x = the caster's entity offset
        shorta
        lda     $01,s
        bpl     @raised
        cmp     #$c0            ; carry set: the gift not counted
        and     #$3f            ; points of the bank
        sta     $01,s
@nogift:                        ; (mutant_rom.py's seam)
        bcs     @ownpip
        jsl     Ot6BankGift
        bra     @have
@ownpip:
        lda     OT6_BP_CLASS,x
        bra     @have
@raised:
        lda     $6168
        cmp     #$07
        bne     :+
        lda     $3ee5,x         ; Break Blade under Mute is grey for that
        and     #$08
        bne     @enough
:       lda     OT6_BOOST_REVEALED,x
@have:  cmp     $01,s
        bcs     @enough
@needmp:
        lda     $3c09,x         ; short of the MP as well?  then the MP
        bne     @short
        lda     $3c08,x
        cmp     $02,s
        bcc     @enough
@short: pla
        clc
        adc     #OT6_NEED_BP
        sta     $01,s
        bra     @price
@enough:
        pla
@price: pla
@ret:   ply
        rtl
.endproc

; [ the Boost Points a kit row takes ]
; in: Y = the entry.  out: A = the points, 0 for a row that takes none, with
; the flags; bit 7 = of the bank (bit 6: the gift not counted), else raised with R.  a8/i16, db=$7e.
; clobbers X and B; preserves Y.
.proc Ot6KitRowPoints
        .a8
        .i16
        lda     $6168
        cmp     #$02
        bne     @row
        tya                     ; SwdTech: the entry's place in the window
        inc     a
        ora     #$80
        rts
@row:   longa
        phy
        tya
        asl
        adc     $01,s           ; (carry clear) entry * 3
        ply
        tax
        shorta
        lda     $4005,x         ; the row's id
        ldx     #$0000
@find:  cmp     f:Ot6PointRowTbl,x
        beq     @found
        inx
        inx
        cpx     #Ot6PointRowEnd - Ot6PointRowTbl
        bcc     @find
        lda     #$00
        rts
@found: lda     f:Ot6PointRowTbl+1,x
        rts
.endproc

; the rows with a price in points: the row's id (no two kits share one), the
; points (bit 7: of the bank; bit 6: and no gift with them)
Ot6PointRowTbl:
        .byte   OT6_BUMRUSH,        3
        .byte   OT6_THIEF_MARK,     OT6_MARK_BOOST
        .byte   OT6_SETZER_JACKPOT, 3
        .byte   OT6_PAINT_MASTER,   OT6_MASTER_BOOST
        .byte   OT6_RUNE_BREAK,     OT6_BREAK_BOOST
        .byte   OT6_THIEF_BESTOW,   1 | $80 | $40
Ot6PointRowEnd:

; ------------------------------------------------------------------------------

; [ the SwdTech, Rage and Lore pages' help line ]
; The table (tools/kit_pages.py, LOAD) has a line for each tech, one for a rage
; and one for no rage, one for each Lore and one for none, and then the same lines
; again for a set that is the player's own, with the button that leads back.  (And
; one for a Cyan who knows Dispatch alone, with no button: nothing to change to.)  By
; the menu's state ($26), the row in the slot under the cursor.  jsl from
; Ot6LoadoutHelp, after the cursor's update ($4b the cell LoadBigText reads).
; a8/i16, d = 0.  clobbers A, X and Y.
OT6_HELP_RAGE  = 8
OT6_HELP_LORE  = 10
OT6_HELP_ONE   = 35                     ; Dispatch, the only tech known
OT6_HELP_LINES = 36
.proc Ot6LoadoutHelpLine
        .a8
        .i16
        lda     $26
        cmp     #$7c
        beq     @rage
        cmp     #$80
        beq     @lore
        lda     $4e
        inc     a
        jsl     Ot6LoadoutSlotTech
        pha
        jsl     Ot6LoadoutIsAuto
        bcc     @own
        lda     f:$7e1cf7               ; the techs known
        dec     a
@one:   bne     @own                    ; (carry still set; mutant_rom.py's seam)
        pla
        lda     #OT6_HELP_ONE
        pha
        bra     @own
@rage:  jsl     Ot6RageCurSlot
        jsl     Ot6RageShow
        lda     #OT6_HELP_RAGE
        bcs     :+
        inc     a
:       pha
        jsl     Ot6RageIsAuto
        bra     @own
@lore:  lda     $4e
        jsl     Ot6LoreShow
        bcs     :+
        lda     #24
:       clc
@lorehelp:                              ; (mutant_rom.py's seam)
        adc     #OT6_HELP_LORE
        pha
        jsl     Ot6LoreIsAuto
@own:   pla                             ; (pulls leave carry)
        bcs     :+
@ownline:                               ; (mutant_rom.py's seam: +1 the lines)
        adc     #OT6_HELP_LINES
:       pha
        lda     $4b
        longa
        and     #$00ff
        tax
        shorta0
        pla
        sta     f:$7e9d89,x
        rtl
.endproc

.segment "ot6_page_text"
        .include "ot6_loadpage_desc.inc"
.segment "ot6_code"
