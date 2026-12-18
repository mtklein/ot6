; ------------------------------------------------------------------------------
; Sabin's field Blitz page: the help line of the row under the cursor.
;
; Vanilla's loader (LoadBlitzDesc, menu/skills.asm) reads the row's Blitz from
; the list buffer GetBlitzList staged ($7e9d89, $ff for a Blitz not learned
; yet) and copies BlitzDesc's line for it into the help buffer ($7e9ec9),
; through LoadBigText; a locked row's $ff copied the empty line, so the help
; window stood blank on it (the v0.62 opening audit).  Here a learned row
; still gets BlitzDesc's line, and a locked row the line tools/kit_pages.py's
; BLITZ table gives it: how it is learned, "Learned at level N", the level
; BlitzLevelTbl (field/event.asm) holds, as Locke's and Relm's locked rows do.
;
; The copy is LoadBigText's own (LoadItemDesc: the pointer table at [$e7],
; the strings at [$eb], a $1c-$1f code's argument carried past a zero), done
; here because bank $c3 has no room for it; the menu's MenuState_33 reaches
; this through a jsl in ot6_runeknt_page.asm (Ot6BlitzPageDesc).
; jsl from the menu: a8/i16, d = 0.  Clobbers a/x/y and $e7-$ed.
; ------------------------------------------------------------------------------

.global BlitzDesc, BlitzDescPtrs        ; text/blitz_desc_en.inc's

        .include "ot6_blitzpage_desc.inc"

.proc Ot6BlitzPageDesc_ext
        .a8
        .i16
        phb
        lda     #$00
        pha
        plb                             ; db = 0: the WRAM port by address
        xba                             ; b = 0: the 16-bit index below
        ldx     #$9ec9
        stx     hWMADDL                 ; the help buffer, as LoadBigText
        lda     $4b                     ; the row under the cursor
        tax
        lda     f:$7e9d89,x             ; its Blitz, or $ff: not learned yet
        cmp     #$ff
        beq     @locked
        pha
        ldx     #near BlitzDescPtrs     ; LoadBlitzDesc's four
        stx     $e7
        ldx     #near BlitzDesc
        stx     $eb
        lda     #^BlitzDescPtrs
        sta     $e9
        lda     #^BlitzDesc
        sta     $ed
        pla                             ; the Blitz: its line
        bra     @line
@locked:
        ldx     #near Ot6BlitzPageDescPtrs
        stx     $e7
        ldx     #near Ot6BlitzPageDescStr
        stx     $eb
        lda     #^Ot6BlitzPageDescPtrs
        sta     $e9
        lda     #^Ot6BlitzPageDescStr
        sta     $ed
@blitzlock:                             ; (mutant_rom.py's seam: blitzhelp)
        lda     $4b
        and     #$07                    ; the row: its line
@line:  cmp     #$ff                    ; LoadItemDesc's empty line
        beq     @end
        longa
        and     #$00ff
        asl
        tay
        lda     [$e7],y
        tay
        shorta
@copy:  lda     [$eb],y
        beq     @zero
        sta     hWMDATA
        iny
        bra     @copy
@zero:  dey                             ; a zero after a $1c-$1f code is
        lda     [$eb],y                 ;   that code's argument, not the end
        iny
        cmp     #$1c
        bcc     @end
        cmp     #$20
        bcs     @end
        stz     hWMDATA
        iny
        bra     @copy
@end:   stz     hWMDATA
        plb
        rtl
.endproc
