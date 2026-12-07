; ------------------------------------------------------------------------------
; OT6: the shield lines while an attack plays (#590)
;
; The lines are bg3 cells, and nearly every attack's animation takes bg3: it
; puts the battlefield's bg3 in 16x16 tiles (InitAnimType) and scrolls it,
; whether or not the effect draws there.  So the flush hid every line for the
; length of it (the veil, ot6_hud.asm), about half of each Magitek beam.
;
; Now bg3 is divided by scanline.  A second copy of the lines stands in a bg3
; map of its own (below), and while an effect has the layer, hdma gives each
; line's eight scanlines to that map, in 8x8 tiles and at rest, and the rest of
; the battlefield to the effect as before.  The effect's own map, tiles and
; scroll are untouched, so it looks as it did except on those scanlines; and a
; line whose scanlines the effect's bg3 picture reaches is not shown on that
; frame, so nothing of the effect is ever cut.  (A beam is bg1, bg3 and sprites
; level with its target's middle, and the target's line is under its feet.)
;
; Three hdma channels already feed the battlefield's bg3 registers, each from a
; table in rom of a few spans: #3 ($2105-$2108, the tile size), #6 ($2109-$210c,
; the map) and #2 ($2111/$2112, the scroll).  While an effect has the layer they
; read three tables of ours in ram instead (OT6_RT2, _RT3, _RT6): the same
; spans, with the lines' rows cut out of the battlefield.  The three share their
; line counts and differ in the data they point at:
;   the battlefield   OT6_BGMODE     w7e897b      w7e4af5 (vanilla's)
;   a line's row      OT6_RT_MODE    OT6_RT_SC    OT6_RT_SCROLL
; and a row is taken from a line and given back by pointing its span at the
; other.
;
; The lines' map: bg3's menu map is two screens, $7800 and $7c00, and nothing
; writes or shows the second one's rows from 10 down after the battle's first
; clear.  A line on field row r (5-18) is on row r + 8 of $7c00, at the same
; column: its anchor + OT6_RT_VRAM.  The flush copies a line there when it
; changes, one job an nmi, and only with time to spare, so an effect's first
; frame, the nmi's longest, finds the copy ready.
;
; Who does what:
;   main loop  Ot6RasterTick, each tick: lays the tables out when the lines'
;              places have changed (OT6_RT_STATE 0), and only while hdma is not
;              reading them (OT6_RT_ON 0).  Ot6RasterStale asks for it.
;              Ot6Bg3Frame_ext: which 16-pixel rows the bg3 picture about to be
;              sent fills.
;   nmi        Ot6RasterCopy: the lines' map.  Ot6RasterVeil, in vblank: the
;              division on or off.  Ot6RasterPost_ext, once the screen is on:
;              what the rows read, and which of them the effect takes.
; Not divided, so hidden as before: a monster's entry or exit (it waves the
; whole layer), a dialogue and the font's return after one (the glyphs are
; gone), an effect with its own table of scrolls (hdma #2's index not 5), and
; anything while the slot window or an attack's name box is up (each has tables
; of its own; no attack's animation was seen to start under a name box).
; ------------------------------------------------------------------------------

OT6_RT_VRAM     = $7c00 + 8*32 - $5400  ; a field cell -> its cell in the lines' map
OT6_RT_FIELD    = 151                   ; the battlefield's scanlines

; [ the lines' places changed: the tables are to be laid out again ]
; any widths; db = $7e.  preserves everything.
.proc Ot6RasterStale
        php
        sep     #$20
        .a8
        pha
        lda     #$00
        sta     OT6_RT_STATE
        pla
        plp
        rts
.endproc

; ------------------------------------------------------------------------------

; [ each main-loop tick: the tables ]  a8/i16, db = $7e; clobbers a/x/y.
; OT6_RT_STATE: 0 to be laid out; 1 laid out, the lines' map being filled (by
; the nmi); 2 ready; 3 no line stands.
; The scratch is the builder's stage, free between lines: the rows with a line,
; the scanline reached, the row at hand's first, and a span's three pointers.
RT_WANT = OT6_HUDSTAGE+0
RT_AT   = OT6_HUDSTAGE+2
RT_ROW  = OT6_HUDSTAGE+4
RT_P2   = OT6_HUDSTAGE+6
RT_P3   = OT6_HUDSTAGE+8
RT_P6   = OT6_HUDSTAGE+10

.proc Ot6RasterTick
        .a8
        .i16
        lda     OT6_RT_ON
        bne     @out            ; hdma reads the tables now: if they are to
                                ;   change, the nmi sees the state and lets go
        lda     OT6_RT_STATE
        beq     @lay
@out:   rts
@lay:   ; which field rows have a line: bit r = row r + OT6_FIELD_TOP
        longa
        stz     RT_WANT
        ldx     #$0000
@slot:  lda     OT6_SHADOW,x
        beq     @none
        phx
        sec
        sbc     OT6_MAPBASE
        lsr
        lsr
        lsr
        lsr
        and     #$003e          ; row * 2
        tax
        lda     f:Ot6RasterBitTbl-OT6_FIELD_TOP*2,x
        tsb     RT_WANT
        plx
@none:  txa
        clc
        adc     #$000e
        tax
        cpx     #$0054
        bcc     @slot
        ldx     #$0000          ; x = the span's offset in the tables
        ldy     #$0000          ; y = the rows laid out so far
        stz     RT_AT
        lda     #OT6_FIELD_TOP*8-1
        sta     RT_ROW
@row:   lda     RT_WANT
        beq     @rest           ; no more rows with a line
        lsr     RT_WANT
        bcc     @next
        lda     RT_ROW
        jsr     @upto           ; the battlefield up to it
        lda     RT_ROW          ; 8 * the row less 1: its number from the
        sec                     ;   field's first, in the high nibble
        sbc     #OT6_FIELD_TOP*8-1
        asl
        sta     RT_P2
        phy
        txa                     ; and its span's number in the low (x is three
        ldy     #$ffff          ;   bytes a span)
:       iny
        sec
        sbc     #$0003
        bcs     :-
        tya
        ply
        shorta
        ora     RT_P2
        sta     OT6_RT_ROW,y
        longa
        iny
        lda     #OT6_RT_SCROLL
        sta     RT_P2
        lda     #OT6_RT_MODE
        sta     RT_P3
        lda     #OT6_RT_SC
        sta     RT_P6
        lda     #$0008
        jsr     @span
        lda     RT_ROW
        clc
        adc     #$0008
        sta     RT_AT
@next:  lda     RT_ROW
        clc
        adc     #$0008
        sta     RT_ROW
        bra     @row
@rest:  lda     #OT6_RT_FIELD
        jsr     @upto
        ; the windows' spans, as vanilla's tables have them.  ($80: hdma #2
        ; takes a new scroll on every line of the span)
        lda     #$4d51
        sta     RT_P2
        lda     #$8973
        sta     RT_P3
        lda     #$897f
        sta     RT_P6
        lda     #73
        jsr     @span
        shorta
        lda     #73|$80
        sta     OT6_RT2-3,x
        stz     OT6_RT2,x
        stz     OT6_RT3,x
        stz     OT6_RT6,x
        tya
        sta     OT6_RT_ROWS
        lda     #$ff            ; every row is its line's
        sta     OT6_RT_SHOWN
        lda     #$ff            ; the nmi: clear the lines' map, then each line
        sta     OT6_RT_COPY
        lda     #$01
        cpy     #$0000
        bne     :+
        lda     #$03            ; no line stands
:       sta     OT6_RT_STATE
        lda     #$00
        xba
        rts
; local: a span of a = its scanlines, pointing where RT_P2/_P3/_P6 say.
; a16; x steps on to the next.
@span:  .a16
        shorta
        sta     OT6_RT2,x
        sta     OT6_RT3,x
        sta     OT6_RT6,x
        longa
        lda     RT_P2
        sta     OT6_RT2+1,x
        lda     RT_P3
        sta     OT6_RT3+1,x
        lda     RT_P6
        sta     OT6_RT6+1,x
        inx
        inx
        inx
        rts
; local: the spans to come are the battlefield's, the effect's
@field: .a16
        lda     #$4af5
        sta     RT_P2
        lda     #OT6_BGMODE
        sta     RT_P3
        lda     #$897b
        sta     RT_P6
        rts
; local: the battlefield from the scanline reached up to a (none: no span, for
; a count of 0 ends an hdma table; past 127, two)
@upto:  .a16
        sec
        sbc     RT_AT
        beq     @none2
        pha
        jsr     @field
        pla
        cmp     #$0080
        bcc     :+
        sbc     #$0040
        pha
        lda     #$0040
        jsr     @span
        pla
:       jsr     @span
@none2: rts
.endproc

Ot6RasterBitTbl:
        .repeat OT6_FIELD_ROWS-OT6_FIELD_TOP, i
        .word   1 << i
        .endrepeat

; ------------------------------------------------------------------------------

; [ the bg3 picture about to be sent: which of its rows draw anything ]
; jsl from UpdateBG3Thread for its `lda #$7f / sta w7e7b26+2`.  a8/i16,
; db = $7e; w7e7b26 = the picture, 16 rows of 16 words, each a 16x16 tile
; ($01ee an empty one).  OT6_RT_NEW gets a bit for each 8 pixels of height, for
; the nmi that sends the picture.  A tile of nothing but clear pixels draws
; nothing (a beam's picture is three tiles high, its first and last mostly
; that), so the tiles are looked up in the rom, where LoadBG3AnimGfx had them
; from: the attack's bg3 graphics (w7e6277), their list of 8x8 tiles, and each
; tile's sixteen bytes.  Where the effect adds bg3 to the picture behind it
; (the beams do), black adds nothing: there a tile of black and clear pixels
; draws nothing either (colour 3, when the palette has black there; most of a
; beam's picture is that).  The scan runs only when the picture changes.
; The scratch is the hud builder's stage (both are the main loop's).
; Clobbers a (b = 0); preserves x/y.
RF_MASK = OT6_HUDSTAGE+0        ; 2 words, the mask being made
RF_BIT  = OT6_HUDSTAGE+4        ; the row's upper half's bit
RF_LIST = OT6_HUDSTAGE+6        ; the list of 8x8 tiles, in its bank
RF_LAST = OT6_HUDSTAGE+8        ; the word before
RF_AT   = OT6_HUDSTAGE+10       ; where in the picture
RF_ROW  = OT6_HUDSTAGE+12       ; its row
RF_TILE = OT6_HUDSTAGE+14       ; the 16x16 tile's first 8x8
RF_ADDS = OT6_HUDSTAGE+16       ; nonzero: colour 3 is nothing
RF_HALF = OT6_HUDSTAGE+18       ; the row's halves that draw: bit 0 upper, 1 lower
.proc Ot6Bg3Frame_ext
        .a8
        .i16
        lda     #$7f
        sta     $7b26+2
        lda     $62c9           ; another quarter of the map?  it stays there
        beq     :+              ;   under later pictures, and nothing here
        lda     #$01            ;   follows it: the effect has every row
        sta     OT6_RT_ALL
:       longa
        lda     $7b26
        cmp     OT6_RT_PIC
        bne     @scan
        shorta0
        rtl
        .a16
@scan:  phx
        phy
        sta     RF_AT
        lda     $6277           ; the attack's bg3 graphics * 6
        and     #$7fff
        asl
        sta     RF_LIST
        asl
        clc
        adc     RF_LIST
        tax
        lda     f:AttackGfxProp,x       ; -------- t-------, the list's number
        pha                             ;   in the high byte, and bit 6 of the
        xba                             ;   low one above it: 64 bytes each
        and     #$00ff
        sta     RF_LIST
        pla
        and     #$0040
        asl
        asl
        ora     RF_LIST
        asl
        asl
        asl
        asl
        asl
        asl
        clc
        adc     #.loword(AttackTiles2bpp)
        sta     RF_LIST
        stz     RF_ADDS
        lda     $7e26           ; the effect's bg3 palette, colour 3: black?
        bne     @plain
        lda     $8994           ; the battlefield's $2130 and $2131: bg3 and
        and     #$c402          ;   the other screen added, whole?
        cmp     #$0402
        bne     @plain
        inc     RF_ADDS
@plain: stz     RF_MASK
        stz     RF_MASK+2
        stz     RF_ROW
@row:   ldx     RF_AT           ; most rows are empty: a quick look first
        lda     #$01ee
        .repeat 16, i
        cmp     f:$7f0000+2*i,x
        bne     @some
        .endrepeat
        jmp     @rowend
@some:  lda     RF_ROW          ; bits 0, 2 .. 14 of a word, then of the next
        and     #$0007
        asl
        asl
        tax
        lda     f:Ot6HudRowBit,x
        sta     RF_BIT
        lda     #$01ee
        sta     RF_LAST
        ldy     #$0010
        stz     RF_HALF
        ldx     RF_AT
@word:  lda     f:$7f0000,x
        inx
        inx
        cmp     RF_LAST
        beq     @next           ; as the one before
        sta     RF_LAST
        cmp     #$01ee
        beq     @next
        phx
        and     #$03ff
        sta     RF_TILE
        jsr     @pair           ; its upper two 8x8 tiles
        beq     :+
        lda     #$0000
        jsr     @mark
:       lda     RF_TILE
        clc
        adc     #$0010
        jsr     @pair           ; and its lower
        beq     :+
        lda     #$8000
        jsr     @mark
:       plx
        lda     RF_HALF
        cmp     #$0003
        beq     @rowend         ; both halves draw: no need to look further
@next:  dey
        bne     @word
@rowend:
        lda     RF_AT
        clc
        adc     #$0020
        sta     RF_AT
        inc     RF_ROW
        lda     RF_ROW
        cmp     #$0010
        jcc     @row
@rowsdrawn:                     ; (mutant_rom.py's seam: +3 and +9 the stores)
        lda     RF_MASK
        sta     OT6_RT_NEW
        lda     RF_MASK+2
        sta     OT6_RT_NEW+2
        lda     $7b26
        sta     OT6_RT_PIC
        ply
        plx
        shorta0
        rtl
; local: do the 8x8 tiles a and a + 1 draw anything?  (z clear: yes)
; Clobbers a/x.
@pair:  .a16
        pha
        jsr     @one
        beq     :+
        plx
        lda     #$0001
        rts
:       pla
        inc     a
@one:   asl
        clc
        adc     RF_LIST
        tax
        lda     f:.bankbyte(AttackTiles2bpp)*$10000,x   ; the tile, and its
        asl                     ;   two flips, shifted out
        asl
        asl
        asl
        clc
        adc     #.loword(AttackGfx2bpp)
        tax
        lda     RF_ADDS
        bne     @adds
        lda     f:.bankbyte(AttackGfx2bpp)*$10000,x
        .repeat 7, i
        ora     f:.bankbyte(AttackGfx2bpp)*$10000+2+2*i,x
        .endrepeat
        rts
@adds:  .repeat 8, i            ; a pixel of colour 1 or 2: the two planes
        lda     f:.bankbyte(AttackGfx2bpp)*$10000+2*i,x ;   differ
        xba
        eor     f:.bankbyte(AttackGfx2bpp)*$10000+2*i,x
        bne     @draws
        .endrepeat
@draws: rts
; local: the row's half that is drawn: a = $8000 the lower of the tile's, or 0;
; a tile upside down has them the other way round.  Clobbers a/x.
@mark:  .a16
        eor     RF_LAST         ; bit 15: the tile's vertical flip
        asl                     ; carry = the picture's lower half
        lda     #$0001
        bcc     :+
        inc     a
:       tsb     RF_HALF
        bcs     :+
        lda     RF_BIT
        bra     :++
:       lda     RF_BIT
        asl
:       ldx     RF_ROW
        cpx     #$0008
        bcs     :+
        tsb     RF_MASK
        rts
:       tsb     RF_MASK+2
        rts
.endproc

; ------------------------------------------------------------------------------

; [ nmi: the battlefield divided, or whole ]
; from the flush, once the veil is chosen: only what has to be set before hdma
; starts (Ot6RasterPost_ext does the rest).  a16/i16, d = $2100, db = $7e,
; [$03,s] the veil (0: the lines are in the field's own map).  hdma is off
; until later in this nmi (_c103fb).  Clobbers a/x/y.
.proc Ot6RasterVeil
        .a16
        .i16
        lda     $03,s
        bne     @veil
        lda     OT6_RT_ON       ; (and OT6_RT_ALL)
        ora     OT6_RT_PIC
        bne     @rest
        rts
@rest:  stz     OT6_RT_MASK     ; bg3 is at rest: no effect has anything there
        stz     OT6_RT_MASK+2
        stz     OT6_RT_NEW
        stz     OT6_RT_NEW+2
        stz     OT6_RT_PIC
        shorta
        stz     OT6_RT_ALL
        longa
@whole: lda     OT6_RT_ON
        and     #$00ff
        bne     :+
        rts
:       ; back to vanilla's tables.  its own update sets #3 and #6's registers
        ; again later in this nmi (2, the normal ones), and #2's address with
        ; the next pick
        shorta
        stz     OT6_RT_ON
        lda     $7b95           ; (one it has been asked for already stands)
        ora     $7b97
        bne     @asked
        lda     #$02
        sta     $7b95
        sta     $7b97
@asked: lda     #^_c2d150
        sta     f:hDMA2::ADDR_B
        lda     $800e
        and     #$7f
        sta     $800e
        longa
        rts
@veil:  ; a hidden line that can be shown: bg3 is an effect's, and nothing else
        ; stands in the way
@rasteron:                      ; (mutant_rom.py's seam: +0 the first load)
        lda     $64d5           ; no dialogue
        ora     OT6_HUDVEIL     ; no monster entering or leaving
        ora     OT6_FONTDIRTY   ; the glyphs whole
        ora     $7b95           ; no table change on its way
        ora     $7b97
        and     #$00ff
        bne     @whole
        lda     OT6_RT_STATE
        and     #$00ff
        cmp     #$0002
        bne     @whole          ; the tables or the lines' map not ready
        lda     $800e           ; hdma #2 on its plain table (one scroll for
        and     #$00ff          ;   the whole battlefield), and picked
        cmp     #$0085
        bne     @whole
        lda     OT6_RT_ON
        and     #$00ff
        bne     @out            ; on already: the registers stand
        lda     $7b8a           ; no slot window
        ora     OT6_BOXHIDE     ; no name box
        ora     OT6_BOXOFS
        and     #$00ff
        bne     @out
        lda     #.loword(OT6_RT2)
        sta     f:hDMA2::ADDR
        lda     #.loword(OT6_RT3)
        sta     f:hDMA3::ADDR
        lda     #.loword(OT6_RT6)
        sta     f:hDMA6::ADDR
        lda     #$007e          ; (and the low byte of the channel's data
        sta     f:hDMA2::ADDR_B ;   address, which hdma loads for itself)
        sta     f:hDMA3::ADDR_B
        sta     f:hDMA6::ADDR_B
        shorta
        sta     OT6_RT_ON
        longa
@out:   rts
.endproc

; [ nmi: mode 7's matrix, for the effects in mode 7 ]
; jsl from BattleNMI in place of its twelve writes of w7ee9c4-w7ee9cf to
; $211b-$2120, which it made on every frame, inside vblank, whatever the mode:
; half a scanline of the few the nmi has over.  a8, db = $7e.  Clobbers a.
.proc Ot6Mode7_ext
        .a8
        lda     OT6_BGMODE      ; the battlefield's mode on the coming frame
        and     #$07
        cmp     #$07
@mode7:                         ; (mutant_rom.py's seam: +0 the bne)
        bne     @out
        .repeat 6, i
        lda     $e9c4+2*i
        sta     f:hM7A+i
        lda     $e9c5+2*i
        sta     f:hM7A+i
        .endrepeat
@out:   rtl
.endproc
.assert hM7B = hM7A+1 && hM7C = hM7A+2 && hM7D = hM7A+3 && hM7X = hM7A+4 && hM7Y = hM7A+5, error, "mode 7's registers are in a row"

; [ nmi: what the divided battlefield's tables read ]
; jsl from BattleNMI for its `sta f:hINIDISP`, which it does first: the screen
; is on, vblank's budget is spent, and nothing here is read before scanline 15.
; a8/i16, d = 0, db = $7e.  Clobbers a/x/y (b = 0), as the caller reloads them.
.proc Ot6RasterPost_ext
        .a8
        .i16
        sta     f:hINIDISP
Ot6ScreenOn:                    ; (the suites' mark: the screen is on from here)
        lda     OT6_RT_ON
        bne     :+
        rtl
:
        longa
        ; what the lines' rows read: the effect's values, with bg3 in 8x8 tiles,
        ; over the other layers, and its map the lines'
        lda     OT6_BGMODE
        and     #$ffbf
        ora     #$0008
        sta     OT6_RT_MODE
        lda     OT6_BGMODE+2
        sta     OT6_RT_MODE+2
        lda     $897b
        and     #$ff00
        ora     #$007c
        sta     OT6_RT_SC
        lda     $897d
        sta     OT6_RT_SC+2
        ; what the effect has on bg3 now.  most attacks draw nothing there: then
        ; every row is its line's, and stays so
        lda     OT6_RT_NEW
        ora     OT6_RT_NEW+2
        ora     OT6_RT_MASK
        ora     OT6_RT_MASK+2
        bne     @drawn
        lda     OT6_RT_ALL
        and     #$00ff
        bne     @drawn
        lda     OT6_RT_SHOWN
        eor     #$00ff
        and     #$00ff
        beq     @allshown
@drawn:
        lda     $60a8           ; the picture kept back: the last one stands,
        and     #$00ff          ;   and this one may come
        bne     :+
        stz     OT6_RT_MASK
        stz     OT6_RT_MASK+2
:       lda     OT6_RT_NEW
        tsb     OT6_RT_MASK
        lda     OT6_RT_NEW+2
        tsb     OT6_RT_MASK+2
        jsr     Ot6RasterRows
@allshown:
        ; an effect seen through a window (a circle's, a blob's) sets it for
        ; bg3 too, and it would clip the lines.  if the attack has no bg3
        ; picture, bg3 is the lines' alone: their window is the screen's, the
        ; masked 8 pixels on each side ($33, as the effect's end puts back)
        lda     $6277
        cmp     #$ffff
        bne     @window
        lda     OT6_RT_PIC
        bne     @window
        shorta
        lda     #$33
        sta     f:hW34SEL
        longa
@window:
        shorta0
        rtl
.endproc

; [ nmi: which rows are their lines' ]  a16/i16, db = $7e.  Clobbers a/x/y.
; A row is the effect's on the frames its bg3 picture reaches it: the picture's
; 8-pixel rows (OT6_RT_MASK) at the scroll hdma #2 will give it.
.proc Ot6RasterRows
        .a16
        .i16
        lda     OT6_RT_ROWS
        and     #$00ff
        dec     a
        tay                     ; the row's number, last to first
        lda     $4af5           ; scrolled to the map's right half, which is
        and     #$01ff          ;   empty (where a picture goes when it ends)?
        cmp     #$0100
        bne     @row
        stz     OT6_RT_MASK
        stz     OT6_RT_MASK+2
@row:   lda     OT6_RT_ALL
        and     #$00ff
        bne     @effect         ; the effect has them all
        lda     OT6_RT_MASK
        ora     OT6_RT_MASK+2
        beq     @line           ; nothing drawn
        lda     OT6_RT_ROW,y
        and     #$00f0
        lsr
        clc
        adc     #OT6_FIELD_TOP*8        ; the row's first scanline shown
        clc
        adc     $4af5+2
        pha
        jsr     @bit
        pla
        bcs     @effect
        clc
        adc     #$0007
        jsr     @bit
        bcs     @effect
@line:  tyx                     ; the row is its line's
        lda     f:Ot6RasterBitTbl8,x
        bit     OT6_RT_SHOWN
        bne     @next           ; as it was
        sep     #$20
        .a8
        tsb     OT6_RT_SHOWN
        rep     #$20
        .a16
        jsr     Ot6RasterSpan
        jsr     Ot6RasterShow
        bra     @next
@effect:
        tyx
        lda     f:Ot6RasterBitTbl8,x
        bit     OT6_RT_SHOWN
        beq     @next
        sep     #$20
        .a8
        trb     OT6_RT_SHOWN
        rep     #$20
        .a16
        jsr     Ot6RasterSpan
        lda     #$4af5
        sta     OT6_RT2+1,x
        lda     #OT6_BGMODE
        sta     OT6_RT3+1,x
        lda     #$897b
        sta     OT6_RT6+1,x
@next:  dey
        bpl     @row
        rts
; local: a = a line of the 512-pixel map: carry set if the picture draws in its
; 8-pixel row.  Clobbers a/x.
@bit:   and     #$01ff
        cmp     #$0100
        bcs     @no             ; the map's lower half: empty
        lsr
        lsr
        and     #$003e          ; the row * 2
        cmp     #$0020
        bcs     @low
        tax
        lda     f:Ot6HudRowBit,x
        and     OT6_RT_MASK
        beq     @no
        sec
        rts
@low:   and     #$001e
        tax
        lda     f:Ot6HudRowBit,x
        and     OT6_RT_MASK+2
        beq     @no
        sec
        rts
@no:    clc
        rts
.endproc

; [ a row's span ]  y = the row's number -> x = the span's offset.  a16,
; db = $7e.  Clobbers a.
.proc Ot6RasterSpan
        .a16
        lda     OT6_RT_ROW,y
        and     #$000f
        pha
        asl
        adc     $01,s           ; (carry 0) three bytes a span
        tax
        pla
        rts
.endproc

; [ a row's span is its line's ]  x = the span's offset.  a16, db = $7e.
; Clobbers a.
.proc Ot6RasterShow
        .a16
        lda     #OT6_RT_SCROLL
        sta     OT6_RT2+1,x
        lda     #OT6_RT_MODE
        sta     OT6_RT3+1,x
        lda     #OT6_RT_SC
        sta     OT6_RT6+1,x
        rts
.endproc

Ot6HudRowBit:
        .repeat 16, i
        .word   1 << i
        .endrepeat
Ot6RasterBitTbl8:
        .byte   $01,$02,$04,$08,$10,$20,0

; ------------------------------------------------------------------------------

; an empty cell made of one byte twice: $0101, a blank cell of the font
Ot6RasterBlank:
        .byte   $01

; [ nmi: one job on the lines' map ]
; from the flush's end.  a8/i16, db = 0, d = 0, vmainc $80.  OT6_RT_COPY: bits 6
; and 7, the map's rows to be cleared, half of them each; bits 0-5, the slot's
; line to be copied.  One a nmi, with vblank to spare (the caller's test: each
; is at most three scanlines).  Clobbers a/x/y.
.proc Ot6RasterCopy
        .a8
        .i16
        lda     f:$7e0000+OT6_RT_COPY
        bpl     @half
        and     #$7f
        ldx     #$5400+OT6_FIELD_TOP*32+OT6_RT_VRAM
        bra     @clear
@half:  bit     #$40
        beq     @slot
        and     #$3f
        ldx     #$5400+(OT6_FIELD_TOP+7)*32+OT6_RT_VRAM
@clear: sta     f:$7e0000+OT6_RT_COPY
        stx     hVMADDL
        ldx     #7*32*2
        stx     hDMA7::SIZE
        ldx     #.loword(Ot6RasterBlank)
        stx     hDMA7::ADDR
        lda     #^Ot6RasterBlank
        sta     hDMA7::ADDR_B
        lda     #$09            ; a fixed byte, to both halves of each word
        sta     hDMA7::CTRL
        lda     #<hVMDATAL
        sta     hDMA7::HREG
        lda     #BIT_7
        sta     hMDMAEN
        rts
@slot:  ldx     #$0000          ; the lowest slot asked for
@find:  lsr
        bcs     @got
        inx
        bra     @find
@got:   lda     f:Ot6HitBitTbl,x
        eor     #$ff
        and     f:$7e0000+OT6_RT_COPY
        sta     f:$7e0000+OT6_RT_COPY
        bne     :+
        lda     f:$7e0000+OT6_RT_STATE
        beq     :+              ; (to be laid out again)
        lda     #$02            ; the last one: the lines can be shown
        sta     f:$7e0000+OT6_RT_STATE
:       lda     f:$7e0000+OT6_MARKCELL,x
        phb
        pha
        lda     #$7e
        pha
        plb
        lda     #$00
        xba
        pla
        asl
        longa
        pha                     ; [1,s] the mark * 2
        txa
        asl
        tay                     ; the slot's offset
        tyx
        lda     f:Ot6LineBaseTbl,x
        tax
        lda     OT6_SHADOW,x
        beq     @none           ; no line
        dec     a
        dec     a
        clc
        adc     #OT6_RT_VRAM
        sta     f:hVMADDL
        phx
        lda     $03,s
        tax
        lda     f:Ot6MarkWordTbl,x
        plx
        sta     f:hVMDATAL      ; the mark's cell (empty: vanilla's fill)
        lda     OT6_HUDLEAD,y
        sta     f:hVMDATAL
        lda     OT6_SHADOW+4,x
        sta     f:hVMDATAL
        lda     OT6_SHADOW+6,x
        sta     f:hVMDATAL
        lda     OT6_SHADOW+8,x
        sta     f:hVMDATAL
        lda     OT6_SHADOW+10,x
        sta     f:hVMDATAL
        lda     OT6_SHADOW+12,x
        sta     f:hVMDATAL
        lda     OT6_LINEW,y     ; a wide line's other cells
        sec
        sbc     #OT6_LINE_MIN
        beq     @none
        bcc     @none
        lsr
        tay
        txa
        asl
        tax
:       lda     OT6_WIDECELLS+OT6_LINE_MIN,x
        sta     f:hVMDATAL
        inx
        inx
        dey
        bne     :-
@none:  pla
        shorta0
        plb
        rts
.endproc
