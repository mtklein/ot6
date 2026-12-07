; ------------------------------------------------------------------------------

; [ the attack-name box: centre the name on the box's rows only (#570) ]

; vanilla centres a name in the narrow top box (GfxCmd_01, an attack's name;
; GfxCmd_11, a monster special's) by subtracting ($68 - width)/2 + 2 from
; w7e4af5 (chg_center), the bg3 scroll that hdma #2's table $05 (or $11, its
; copy for the slid menu) feeds to the whole upper screen, 151 scanlines.
; vanilla has nothing else on bg3 there, but OT6's shield line under each
; enemy is bg3 cells, so it slid sideways with every name for as long as the
; box stood (20 px for "Fire Beam").
;
; Now chg_center hands its offset to Ot6NameBoxCentre_ext and leaves w7e4af5
; alone.  While OT6_BOXOFS is set, each nmi derives OT6_BOXSCROLL = w7e4af5
; less the offset (Ot6NameBoxScroll, from the hud flush, before the table is
; picked), and the table pick swaps $05/$11 for a split copy whose lines
; 16-31, the box's two text rows (bg3 map rows 2-3; the box sets them up at
; vram $5440), read OT6_BOXSCROLL, and whose other lines read w7e4af5 as
; before.  The name is drawn exactly where vanilla draws it, and the field
; keeps the scroll it had.  The close (Ot6NameBoxClose_ext) does vanilla's
; clear of w7e4af5, drops the offset and re-picks the table.  With no box up
; nothing here runs but two loads in the nmi: every other table, and every
; animation's own scroll of bg3, is vanilla's.

; The box's open.  vanilla turns bg1 and bg3 off ($12) while it clears and
; draws the box, and every shield line, bg3 cells, blinked off for those
; frames (#573 A7 fixed the same at the close).  bg3 stays on now ($16).  Of
; what the open draws there, the text rows point at cleared tiles until the
; name is drawn; from then to the box's first frame they would show a bare
; name, so they are hidden: while OT6_BOXHIDE is set and bg1 is off, the
; split table's two text rows read the bg3 map OT6_BOXAWAY pixels down, rows
; that hold nothing (the lines end on row 18).  The nmi takes bg1's bit from
; w7e898d itself, so the one store that shows the box shows the name with it.
; Under any other hdma #2 table (an animation's own scroll) there is no split
; to hide the text with: the open is vanilla's.
OT6_BOXAWAY = 22*8              ; map rows 2-3 -> 24-25

; from GfxCmd_01 (the box goes up with every layer, $17, as vanilla's) and
; GfxCmd_11 (with the layers it found).  a8/i16, db = $7e.  clobbers A (b = 0).
.proc Ot6NameBoxOpen_ext
        .a8
        .i16
        lda     #$17
        bra     Ot6BoxOpen
.endproc
.proc Ot6SpecialBoxOpen_ext
        .a8
        .i16
        lda     $898d
        ; fall through
.endproc
.proc Ot6BoxOpen
        .a8
        .i16
        sta     OT6_BOXMAIN
        lda     $800e                   ; w7e800e: hdma #2 table index, as
        clc                             ;   _c103fb picks it
        adc     $7b8a
        and     #$7f
        cmp     #$05
        beq     @split
        cmp     #$11
        beq     @split
@bare:  lda     #$12
        bra     @set
@split: lda     #$01
        sta     OT6_BOXHIDE             ; (the split's switch, as an offset is)
        lda     $800e
        and     #$7f                    ; re-pick the table at the next nmi
        sta     $800e
@boxopen:                               ; (mutant_rom.py's seam: +1 the layers)
        lda     #$16
@set:   sta     $898d
        shorta0
        rtl
.endproc

; the box, drawn, and its name: one store.  a8/i16, db = $7e.  clobbers A.
.proc Ot6NameBoxShow_ext
        .a8
        .i16
        lda     OT6_BOXMAIN
        sta     $898d
        stz     OT6_BOXHIDE
        rtl
.endproc

; chg_center's tail (a same-size edit: was `lda w7e4af5 / sec / sbc $10 /
; sta w7e4af5`).  a16/i16, A = the offset.  returns a16, A clobbered (the
; caller's shorta0 follows).
.proc Ot6NameBoxCentre_ext
        .a16
        .i16
        sta     f:$7e0000+OT6_BOXOFS
        shorta
        lda     f:$7e800e               ; w7e800e: hdma #2 table index
        and     #$7f                    ; re-pick the table at the next nmi
        sta     f:$7e800e
        longa
        rtl
.endproc

; the close of GfxCmd_01 and GfxCmd_11 (a same-size edit: was `clr_ax /
; stx w7e4af5 / rts`, now `jsl / rts / nop`).  a8/i16.  returns a8/i16 with
; A = X = 0, as vanilla's tail left them.
.proc Ot6NameBoxClose_ext
        .a8
        .i16
        longa
        lda     #$0000
        sta     f:$7e4af5               ; w7e4af5: vanilla's clear (h scroll)
        lda     f:$7e0000+OT6_BOXOFS
        beq     @done                   ; no centred box: nothing to undo
        lda     #$0000
        sta     f:$7e0000+OT6_BOXOFS
        lda     f:$7e4af5               ; the box rows read the field's
        sta     f:$7e0000+OT6_BOXSCROLL ;   scroll until the table changes
        lda     f:$7e4af5+2
        sta     f:$7e0000+OT6_BOXSCROLL+2
        shorta
        lda     f:$7e800e               ; re-pick the table at the next nmi
        and     #$7f
        sta     f:$7e800e
@done:  shorta0
        tax
        rtl
.endproc

; each battle nmi, from Ot6BgHudFlush_ext's head: after the animation's own
; bg3 scroll write (_c105a1) and before the table pick (_c103fb).  a8/i16.
; clobbers A (8-bit A cleared on return).
.proc Ot6NameBoxScroll
        .a8
        .i16
        longa
        lda     f:$7e0000+OT6_BOXHIDE
        and     #$0001
        ora     f:$7e0000+OT6_BOXOFS
        beq     @done
        lda     f:$7e4af5               ; h scroll, as the field has it
        sec
        sbc     f:$7e0000+OT6_BOXOFS
        sta     f:$7e0000+OT6_BOXSCROLL
        lda     f:$7e0000+OT6_BOXHIDE
        and     #$0001
@boxhide:                               ; (mutant_rom.py's seam: +0 the beq)
        beq     @shown
        lda     f:$7e898d               ; w7e898d: is bg1, the box, off?
        eor     #$0001
        and     #$0001
        beq     @shown
        lda     #OT6_BOXAWAY            ; the name waits for it
@shown: clc
        adc     f:$7e4af5+2             ; v scroll
        sta     f:$7e0000+OT6_BOXSCROLL+2
@done:  shorta0
        rts
.endproc

; _c103fb's hdma #2 pick (a same-size edit: was `and #$7f / asl / tax`).
; a8/i16, A = w7e800e + w7e7b8a.  returns X = the pointer's offset from
; _c2d150: the table's own entry, or, while a centred name box is up and the
; table is $05 or $11, the split copy's (Ot6Hdma2SplitPtrs, bank $c2).  B
; (the high byte of the accumulator) is left as the caller had it.
.proc Ot6Hdma2Pick_ext
        .a8
        .i16
        and     #$7f
        pha
        lda     f:$7e0000+OT6_BOXOFS
        ora     f:$7e0000+OT6_BOXOFS+1
        ora     f:$7e0000+OT6_BOXHIDE
        beq     @plain
        lda     $01,s
        cmp     #$05
        beq     @split05
        cmp     #$11
        beq     @split11
@plain: pla
        asl
        tax
        rtl
@split05:
        pla
        ldx     #Ot6Hdma2SplitPtrs - _c2d150
        rtl
@split11:
        pla
        ldx     #Ot6Hdma2SplitPtrs + 2 - _c2d150
        rtl
.endproc
