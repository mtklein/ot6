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
; The lines' map: bg3's menu map is two screens, $7800 and $7c00.  Of the second
; one the windows use rows 0-9 (every list, the party's windows sliding, the
; dialogue box: _c18291's five destinations, _c1471e's fourth, _c1434b) and rows
; 15-20 (the R-Hand/L-Hand window: its heading at $7e00, sent once as the battle
; starts, its names at $7e40, and a row to each side as it slides).  Rows 21-31
; are written by the battle's first clear alone and shown by nothing
; (build/attempts/wt/v058-hud/5-windows.txt: every row every window's scanlines
; showed, and every word that changed, over eighteen suites).  The lines stand in
; OT6_RT_MAPROW's six, packed: the n-th field row with a line is on the n-th of
; them, at the same column, and has its own scroll (OT6_RT_SCROLL).  The flush
; copies a line there when it changes, one job an nmi, and only with time to
; spare, so an effect's first frame, the nmi's longest, finds the copy ready.
;
; What an effect has on bg3.  Its pictures never change, so which 8-pixel rows
; each one fills is worked out once, from the rom's graphics
; (ff6/tools/gen_effect_rows.py, ot6_effect_rows.inc), and the main loop only
; looks up the picture it sends.  Where the effect adds bg3 to the screen behind
; it, as the beams do, a black pixel (colour 3) adds nothing and shows what is
; behind it: but not bg1, which it covers.  So a row that is only black there is
; the line's unless bg1 has something on it too.
; Once an effect has taken a row it keeps it until its bg3 animation is over
; (Raiden has three, and keeps it to the end): a line that came and went with
; every picture read as a fault.
;
; Who does what:
;   main loop  Ot6RasterTick, each tick: lays the tables out when the lines'
;              places have changed (OT6_RT_STATE 0), and only while hdma is not
;              reading them (OT6_RT_ON 0).  Ot6RasterStale asks for it.
;              Ot6Bg3Frame_ext, Ot6Bg1Frame_ext: the picture about to be sent.
;   nmi        Ot6RasterCopy: the lines' map.  Ot6RasterVeil, in vblank: the
;              division on or off.  Ot6RasterPost_ext, once the screen is on:
;              what the rows read, and which of them the effect takes.
; Not divided, so hidden as before: a monster's entry or exit (it waves the
; whole layer), a dialogue and the font's return after one (the glyphs are
; gone), an effect with its own table of scrolls (hdma #2's index not 5), one
; whose bg3 picture is seen through a window (OT6_RT_W34; the lines would be
; clipped with it), from the picture's first frame to its last, and
; anything while the slot window or an attack's name box is up (each has tables
; of its own; no attack's animation was seen to start under a name box).
; ------------------------------------------------------------------------------

OT6_RT_MAPROW   = 24                    ; the first of the lines' six rows of $7c00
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
        phx
        tya                     ; its scroll: from the field's row down to its
        asl                     ;   row of the lines' map
        adc     #OT6_RT_SCROLL
        sty     RT_P2
        adc     RT_P2
        sta     RT_P2           ; OT6_RT_SCROLL + 3 * the row's number
        tax
        tya
        asl
        asl
        asl
@maprow1:                       ; (mutant_rom.py's seam: +1 the rows' place)
        adc     #OT6_RT_MAPROW*8-1
        sec
        sbc     RT_ROW          ; (8 * the field's row less 1)
        shorta
        sta     a:$0002,x       ; (the v scroll's low byte; the rest is 0)
        longa
        plx
        iny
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
        lda     #$bf            ; the nmi: clear the lines' map, then each line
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

; [ the picture about to be sent: its rows ]
; jsl from UpdateBG3Thread and UpdateBG1Thread for their `lda #$7f / sta
; w7e7b26+2` (w7e7b1a+2).  a8/i16, db = $7e; w7e7b26 ($7b1a) = the picture,
; $7fe400 ($7fc400) + $200 times its number.  OT6_RT_NEW (OT6_RT_BG1) gets its
; masks' place in Ot6Bg3Rows (Ot6Bg1Rows), + 1: 0 is no picture, OT6_RT_EVERY a
; picture the lists do not have, or one for another quarter of the map (which
; stays there under later ones): every row, and for the rest of the effect.  An
; attack's graphics are looked for once (OT6_RT_DIR3, _DIR1, + 1), a picture
; costs some fifty cycles.  The nmi clears all of these when bg3 is at rest.
; Clobber a (b = 0); preserve x/y.
OT6_RT_EVERY    = 1                     ; the lists' first entry
OT6_RT_NOTHING1 = 4 + 1                 ; Ot6Bg1Rows' second: bg1's blank picture

.proc Ot6Bg3Frame_ext
        .a8
        .i16
        lda     #$7f
        sta     $7b26+2
        longa
        phx
@slow:                          ; (mutant_rom.py's seam: the load)
        lda     $62c9           ; another quarter of the map?
        and     #$00ff
        bne     @every
        ldx     OT6_RT_NEW
        cpx     #OT6_RT_EVERY
        beq     @out
        ldx     OT6_RT_DIR3
        bne     @have
        lda     $6277           ; the attack's bg3 graphics
        and     #$7fff
        ldx     #$0000
@find:  cmp     f:Ot6Bg3Dir,x
        beq     @found
        inx
        inx
        inx
        inx
        inx
        inx
        cpx     #Ot6Bg1Dir-Ot6Bg3Dir-2
        bcc     @find
        bra     @every
@found: inx
        stx     OT6_RT_DIR3
@have:  lda     $7b26+1         ; the picture's number: its high byte less $e4,
        and     #$00ff          ;   halved
        sec
        sbc     #$00e4
        bcc     @every
        lsr
        cmp     f:Ot6Bg3Dir-1+4,x
        bcs     @every
        asl
        asl
        asl
        adc     f:Ot6Bg3Dir-1+2,x
        inc     a
        bra     @set
@every: lda     #OT6_RT_EVERY
@set:
@rowsdrawn:                     ; (mutant_rom.py's seam: +0 the store)
        sta     OT6_RT_NEW
@out:   plx
        shorta0
        rtl
.endproc

.proc Ot6Bg1Frame_ext
        .a8
        .i16
        lda     #$7f
        sta     $7b1a+2
        longa
        lda     $6277           ; only an attack with a bg3 picture needs it
        cmp     #$ffff
        beq     @no
        phx
        lda     $62c8
        and     #$00ff
        bne     @every
        ldx     OT6_RT_BG1
        cpx     #OT6_RT_EVERY
        beq     @out
        ldx     OT6_RT_DIR1
        bne     @have
        lda     $6275           ; the attack's bg1 graphics
        and     #$7fff
        ldx     #$0000
@find:  cmp     f:Ot6Bg1Dir,x
        beq     @found
        inx
        inx
        inx
        inx
        inx
        inx
        cpx     #Ot6Bg3Rows-Ot6Bg1Dir-2
        bcc     @find
        bra     @every
@found: inx
        stx     OT6_RT_DIR1
@have:  lda     $7b1a+1
        and     #$00ff
        sec
        sbc     #$00c4
        bcc     @every
        lsr
        cmp     #$000f          ; the blank picture
        beq     @blank
        cmp     f:Ot6Bg1Dir-1+4,x
        bcs     @every
        asl
        asl
        adc     f:Ot6Bg1Dir-1+2,x
        inc     a
        bra     @set
@blank: lda     #OT6_RT_NOTHING1
        bra     @set
@every: lda     #OT6_RT_EVERY
@set:   sta     OT6_RT_BG1
@out:   plx
@no:    shorta0
        rtl
.endproc

        .include "ot6_effect_rows.inc"

; [ bg3's window, with a copy kept ]
; jsl for every `sta f:hW34SEL` of the battle's graphics code (the register can
; not be read).  a8.  Preserves everything.
.proc Ot6W34_ext
        .a8
        sta     f:hW34SEL
        sta     f:$7e0000+OT6_RT_W34
        rtl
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
        lda     OT6_RT_ON
        and     #$00ff
        ora     OT6_RT_NEW
        ora     OT6_RT_BG1
        bne     @rest
        rts
@rest:  stz     OT6_RT_NEW      ; bg3 is at rest: no effect has anything there
        stz     OT6_RT_PIC
        stz     OT6_RT_BG1
        stz     OT6_RT_DIR3
        stz     OT6_RT_DIR1
@whole: lda     OT6_RT_ON
        and     #$00ff
        bne     :+
        rts
:       ; back to vanilla's tables.  its own update sets #3 and #6's registers
        ; again later in this nmi (2, the normal ones), and #2's address with
        ; the next pick
        shorta
        stz     OT6_RT_ON
        lda     OT6_RT_W34      ; bg3's window as the effect has it
        sta     f:hW34SEL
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
        lda     OT6_RT_SHOWN    ; an effect that has every row: nothing to show
        and     #$0080          ;   until its bg3 animation is over, so the
        bne     :+              ;   battlefield stays whole
        lda     OT6_RT_PIC
        beq     :+
        lda     $6f3e
        and     #$00ff
        bne     @whole
:       lda     $800e           ; hdma #2 on its plain table (one scroll for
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
        bne     Ot6Mode7Out
Ot6Mode7Body:                   ; (mutant_rom.py's seam: room for a delay)
        .repeat 6, i
        lda     $e9c4+2*i
        sta     f:hM7A+i
        lda     $e9c5+2*i
        sta     f:hM7A+i
        .endrepeat
Ot6Mode7Out:
        rtl
.endproc
.assert hM7B = hM7A+1 && hM7C = hM7A+2 && hM7D = hM7A+3 && hM7X = hM7A+4 && hM7Y = hM7A+5, error, "mode 7's registers are in a row"

; [ nmi: what the divided battlefield's tables read ]
; jsl from BattleNMI for its `sta f:hINIDISP`, which it does first: the screen
; is on and vblank's budget is spent.  The row work can end on scanline 18; the
; first row (OT6_FIELD_TOP) is read at about scanline 38.
; a8/i16, d = 0, db = $7e.  Clobbers a/x/y (b = 0), as the caller reloads them.
.proc Ot6RasterPost_ext
        .a8
        .i16
        sta     f:hINIDISP
Ot6ScreenOn:                    ; (the suites' mark: the screen is on from here)
        lda     OT6_RT_ON
        bne     :+
        lda     $8995           ; the division off, and the effect adds bg3:
        and     #$04            ;   rows it left may still have the bit clear
        bne     @back
        rtl
@back:  longa
        jsr     Ot6RasterMath
        shorta0
Ot6RasterMathOff:               ; (the suites' mark: the rows given back, the division off)
        rtl
:
        longa
        ; what the lines' rows read: the effect's values, with bg3 in 8x8 tiles,
        ; over the other layers, and its map the lines'
        ; (they seldom change from one frame to the next)
        lda     OT6_BGMODE
        and     #$ffbf
        ora     #$0008
        cmp     OT6_RT_MODE
        bne     @modes
        lda     OT6_BGMODE+2
        cmp     OT6_RT_MODE+2
        bne     @modes
        lda     $897d
        cmp     OT6_RT_SC+2
        beq     @same
@modes: lda     OT6_BGMODE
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
@same:
        ; the picture the map has: the one just sent, unless the effect keeps its
        ; pictures back (w7e60a8; then the last one stands)
        lda     $60a8
        and     #$00ff
        bne     :+
        lda     OT6_RT_NEW
        sta     OT6_RT_PIC
:       jsr     Ot6RasterRows
        jsr     Ot6RasterMath
        shorta0
Ot6RasterDone:                  ; (the suites' mark: the rows are chosen)
        rtl
.endproc

; ------------------------------------------------------------------------------
; [ nmi, the screen on: the lines' rows out of the effect's colour math ]
; (wt/v059-shadow)  hdma #4 writes $212f-$2132 on every scanline from w7e8993,
; four bytes a line.  An effect that adds bg3 to the screen behind it (CGADSUB,
; $2131, bit 2: the beams, Engulf) added the lines too while they stood on its
; scanlines: black plus what is behind is what is behind, so the font's shadow
; went and the "?" cells' blue and grey went lighter, on every frame of it
; (build/attempts/wt/v059-shadow/, Mesen, bsnes and snes9x).
; So on a shown line row's eight lines the bit is cleared: there bg3 is the lines
; alone (the effect's bg3 is cut out of them), so the lines are drawn as at rest
; and nothing else changes.  A row the effect has, and every row once the
; division is off, gets the bit back from line 0 (the battlefield's colour math
; is one value on all of its lines: SetColorMathHDMA writes lines 0-150 alike),
; on a line that holds line 0's value but for the bit; line 39, which the
; message window's lines (8-39, $81) end on, takes line 38's instead.
; THIS WRITES VANILLA'S DATA, w7e8993's $2131 bytes on the lines' rows, after
; the screen is on (by about scanline 20; the first row is line 39).  Nothing
; reads those bytes but hdma (OT6 reads line 0's, $8994, which is never a row's).
; An effect that writes them again between this and the beam's reaching a row
; (AnimCmd_d4 does not wait for line 160) shows that row tinted for that one
; frame; the next nmi clears the bit again (battle_effectlines' RULE redo stages
; it).  The 242 bytes a copy of the rows would take have no place free in battle
; RAM (wt/v059-shadow-a: the watched writes of the suites' battles).
; Nothing at all while the effect adds no bg3 (line 0 without the bit); else a
; look at each laid-out row's eight lines (about 40 cycles a row) and a write
; only where the bit is back, and a look at every field row while the division
; is off.
; a16/i16, db = $7e.  Clobbers a/x/y, RR_BIT and RR_Y (the rows' scratch, done
; with).  Returns a16.
OT6_RT4_ROWS    = OT6_FIELD_ROWS - OT6_FIELD_TOP        ; fourteen
OT6_RT4_ROW0    = $8995 + 4 * (OT6_FIELD_TOP * 8 - 1)   ; line 39's $2131
.assert OT6_FIELD_TOP * 8 - 1 = 39, error, "the message window's lines end on the first row's first (InitMsgWindowHDMA: 8-39)"
.assert OT6_FIELD_ROWS * 8 - 1 = OT6_RT_FIELD, error, "the field's last row ends where the battlefield does"
.assert OT6_FIELD_TOP * 8 - 1 > 0, error, "line 0 is no row's"
.proc Ot6RasterMath
        .a16
        .i16
        sep     #$20
        .a8
        lda     $8995           ; line 0's $2131: the effect's
        sta     RR_BIT
        and     #$04
        bne     @adds
@out:   rep     #$20            ; it adds no bg3: no line has the bit (a value
        .a16                    ;   without it is written to every line)
        rts
        .a8
@adds:  lda     OT6_RT_ON
        bne     @on
        ldx     #OT6_RT4_ROW0
        ldy     #OT6_RT4_ROWS   ; the division off: every field row the effect's
:       jsr     @give
        rep     #$20
        .a16
        txa
        clc
        adc     #$0020
        tax
        sep     #$20
        .a8
        dey
        bne     :-
        bra     @out
@on:    ldy     #$0000          ; the rows laid out, by number
@row:   tya
        cmp     OT6_RT_ROWS
        bcs     @out
        tyx
        lda     f:Ot6RasterBitTbl8,x
        and     OT6_RT_SHOWN
        sta     RR_Y            ; nonzero: the line's
        rep     #$20
        .a16
        lda     OT6_RT_ROW,x    ; the field row, from the first, * 16
        and     #$00f0
        asl
        adc     #OT6_RT4_ROW0
        tax                     ; its first line's $2131
        sep     #$20
        .a8
        lda     RR_Y
        beq     :+
        jsr     @clear
        bra     :++
:       jsr     @give
:       iny
        bra     @row
; local: the row's eight lines at x, the line's: bg3 takes no colour math.
; Most frames the bit is clear already (SetColorMathHDMA writes only when the
; effect's colour math changes), so all eight are looked at first: its loop
; writes them in a stride, and an nmi can come between two of them.
@clear:
        lda     a:0,x
        .repeat 7, i
        ora     a:4 * (i + 1),x
        .endrepeat
        and     #$04
        bne     :+
        rts
:
        .repeat 8, i
        lda     a:4 * i,x
        and     #$fb            ; (the mutant rastertint makes each #$ff)
        sta     a:4 * i,x
        .endrepeat
        rts
; local: the row's eight lines at x, the effect's: line 0's value again on a
; line that has it but for the bit
@give:
        lda     a:4,x           ; (its second line as line 0: nothing of it
        cmp     RR_BIT          ;   cleared, or written again since, by a
        beq     @gone           ;   SetColorMathHDMA whose loop goes on)
        cpx     #OT6_RT4_ROW0
        bne     @g0
        lda     a:0,x           ; line 39, the first row's first: the message
        ora     #$04            ;   window's lines are 8-39 ($81), so its own is
        cmp     OT6_RT4_ROW0 - 4 ;   the value line 38 has, not line 0's
        bne     @g1
        sta     a:0,x
        bra     @g1
@g0:
        .repeat 8, i
        .if i = 1
@g1:
        .endif
        lda     a:4 * i,x
        ora     #$04
        cmp     RR_BIT
        bne     :+
        sta     a:4 * i,x
:
        .endrepeat
@gone:  rts
.endproc

; [ nmi: which rows are their lines' ]  a16/i16, db = $7e.  Clobbers a/x/y.
; No picture, or the bg3 animation over: every row is its line's.  Else a row is
; the effect's from the first frame its picture reaches it (above) to the
; animation's end.  And bg3's window: the effect's while it has a picture, else
; the screen's own ($33, the masked 8 pixels on each side), or an effect seen
; through a circle or a blob would clip the lines.
; The scratch is the aura's, nmi-only, and written before it is read (the aura
; runs later in this nmi).
OT6_RT_RAIDEN = $01ef           ; his bg3 graphics (w7e6277), no other attack's
; (AW_LO on, +20: AW_TOP and AW_BOT stand from one frame to the next)
RR_LINE = OT6_AURAWORK+20       ; the row's first scanline
RR_ADDS = OT6_AURAWORK+22       ; nonzero: black is clear
RR_ONE  = OT6_AURAWORK+24       ; bg1's picture, as OT6_RT_BG1 has it; 0 none
RR_BIT  = OT6_AURAWORK+26
RR_Y    = OT6_AURAWORK+28
.proc Ot6RasterRows
        .a16
        .i16
        lda     OT6_RT_PIC
        beq     @clear
        lda     $6f3e           ; the bg3 thread's (wAnimThread, $0510): over?
        and     #$00ff
        bne     @busy
        lda     $6277           ; not for Raiden, whose bg3 has three animations
        cmp     #OT6_RT_RAIDEN  ;   one after another: to the effect's end
        beq     @busy
@clear: ; most frames of most attacks: nothing to do
        lda     OT6_RT_SHOWN
        ora     #$ff00
        inc     a
        bne     @some
        lda     OT6_RT_W34
        eor     #$0033
        and     #$00ff
        bne     @some
        rts
@some:  jsr     @rows
@free:  jsr     @shown
        beq     :+
        jsr     Ot6RasterShow
:       dey
        bpl     @free
        sep     #$20
        .a8
        lda     #$33
        sta     f:hW34SEL
        rep     #$20
        .a16
        rts
@rows:  lda     OT6_RT_ROWS
        and     #$00ff
        dec     a
        tay                     ; the row's number, last to first
        rts
@busy:  jsr     @rows
        sep     #$20
        .a8
        lda     OT6_RT_W34
        sta     f:hW34SEL
        cmp     #$33
        rep     #$20
        .a16
        bne     @all            ; the picture is seen through a window
        lda     OT6_RT_PIC
        cmp     #OT6_RT_EVERY
        bne     @which
@all:   jsr     Ot6RasterHide
        dey
        bpl     @all
        jmp     @done
@which: lda     $4af5           ; scrolled to the map's right half, which is
        and     #$01ff          ;   empty?  nothing of it shows now
        cmp     #$0100
        jeq     @done
        ; does the effect add bg3 to the screen behind, whole, with the
        ; background and the sprites on it, and is colour 3 black?
        stz     RR_ADDS
        lda     $7e26
        bne     @plain
        lda     $8994           ; the battlefield's $2130 and $2131
        and     #$c402
        cmp     #$0402
        bne     @plain
        lda     $898e           ; and $212d
        and     #$0012
        cmp     #$0012
        bne     @plain
        inc     RR_ADDS
        ; then bg1 counts: its picture, or every row when that is not known (the
        ; picture kept back, the target itself on it, a scroll of its own)
        lda     $60a7
        ora     $627d
        and     #$0080
        bne     @any1
        lda     $60a7
        and     #$00ff
        bne     @any1
        lda     $800c
        and     #$007f
        cmp     #$0003
        bne     @any1
        lda     $64b4           ; (scrolled away: nothing)
        and     #$01ff
        eor     #$0100
        beq     :+
        lda     OT6_RT_BG1
:       bra     @set1
@any1:  lda     #OT6_RT_EVERY
@set1:  sta     RR_ONE
@plain:
@row:
@sticky:                        ; (mutant_rom.py's seam: +0 the jsr and its bne)
        jsr     @shown
        bne     @next           ; the effect's already
        lda     OT6_RT_ROW,y
        and     #$00f0
        lsr
        clc
        adc     #OT6_FIELD_TOP*8
        sta     RR_LINE
        clc
        adc     $4af5+2
        pha
        jsr     @three
        pla
        bcs     @hide
        clc
        adc     #$0007
        jsr     @three
        bcc     @next
@hide:  jsr     Ot6RasterHide
@next:  dey
        bpl     @row
@done:  lda     OT6_RT_ROWS     ; has it every row now?  (bit 7, for the veil)
        and     #$00ff
        tax
        lda     f:Ot6RasterMaskTbl,x
        and     OT6_RT_SHOWN
        and     #$003f
        bne     :+
        sep     #$20
        .a8
@allgone:                       ; (mutant_rom.py's seam: +1 the bit)
        lda     #$80
        trb     OT6_RT_SHOWN
        rep     #$20
        .a16
:       rts
; local: z set = row y is its line's.  Clobbers a/x.
@shown: .a16
        tyx
        lda     f:Ot6RasterBitTbl8,x
        and     OT6_RT_SHOWN
        and     #$00ff
        eor     f:Ot6RasterBitTbl8,x
        and     #$00ff
        rts
; local: a = a line of bg3's 512-pixel map: carry set if the picture there is in
; the row's way.  Clobbers a/x.
@three: .a16
        jsr     @place
        bcs     @no
        adc     OT6_RT_PIC
        tax
        lda     f:Ot6Bg3Rows-1,x        ; colours 1 and 2
        and     RR_BIT
        bne     @yes
        lda     f:Ot6Bg3Rows-1+4,x      ; any
        and     RR_BIT
        beq     @no
        lda     RR_ADDS
        beq     @yes
        ; only black: is there anything of bg1 under it, in the row?
@bg1:                           ; (mutant_rom.py's seam: +3 the beq)
        lda     RR_ONE
        beq     @no
        cmp     #OT6_RT_EVERY
        beq     @yes
        lda     RR_LINE         ; (bg1 stands a scanline lower than its scroll
        clc                     ;   says: one more above)
        adc     $64b6
        dec     a
        pha
        jsr     @one
        pla
        bcs     @yes
        clc
        adc     #$0008
@one:   .a16
        jsr     @place
        bcs     @no
        adc     RR_ONE
        tax
        lda     f:Ot6Bg1Rows-1,x
        and     RR_BIT
        beq     @no
@yes:   sec
        rts
@no:    clc
        rts
; local: a = a line of a 512-pixel map -> RR_BIT its 8-pixel row's bit, a = 0 or
; 2, the mask's word, carry clear; carry set in the map's empty lower half.
; Clobbers x.
@place: .a16
        and     #$01ff
        cmp     #$0100
        bcs     @below
        lsr
        lsr
        and     #$003e          ; the row * 2
        pha
        and     #$001e
        tax
        lda     f:Ot6HudRowBit,x
        sta     RR_BIT
        pla
        lsr
        lsr
        lsr
        lsr
        and     #$0002
        clc
@below: rts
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

; [ row y is its line's; or the effect's ]  a16/i16, db = $7e.  Clobber a/x.
.proc Ot6RasterShow
        .a16
        .i16
        tyx
        lda     f:Ot6RasterBitTbl8,x
        sep     #$20
        .a8
        ora     #$80
        tsb     OT6_RT_SHOWN
        rep     #$20
        .a16
        jsr     Ot6RasterSpan
        tya
        sta     RR_Y
        asl
        adc     RR_Y
        adc     #OT6_RT_SCROLL  ; + 3 * the row's number
        sta     OT6_RT2+1,x
        lda     #OT6_RT_MODE
        sta     OT6_RT3+1,x
        lda     #OT6_RT_SC
        sta     OT6_RT6+1,x
        rts
.endproc
.proc Ot6RasterHide
        .a16
        .i16
        tyx
        lda     f:Ot6RasterBitTbl8,x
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
        rts
.endproc

Ot6HudRowBit:
        .repeat 16, i
        .word   1 << i
        .endrepeat
Ot6RasterBitTbl8:
        .byte   $01,$02,$04,$08,$10,$20,0
; so many rows -> their bits
Ot6RasterMaskTbl:
        .byte   $00,$01,$03,$07,$0f,$1f,$3f,0

; ------------------------------------------------------------------------------

; an empty cell made of one byte twice: $0101, a blank cell of the font
Ot6RasterBlank:
        .byte   $01

; [ nmi: one job on the lines' map ]
; from the flush's end.  a8/i16, db = 0, d = 0, vmainc $80.  OT6_RT_COPY: bit 7,
; the map's six rows to be cleared; bits 0-5, the slot's line to be copied.  One
; a nmi, with vblank to spare (the caller's test: each is at most three
; scanlines), and none while the rows are to be laid out again.  Clobbers a/x/y.
.proc Ot6RasterCopy
        .a8
        .i16
        lda     f:$7e0000+OT6_RT_STATE
        bne     :+
        rts
:       lda     f:$7e0000+OT6_RT_COPY
        bpl     @slot
        and     #$7f
        sta     f:$7e0000+OT6_RT_COPY
@maprow2:                       ; (+2)
        ldx     #$7c00+OT6_RT_MAPROW*32
        stx     hVMADDL
        ldx     #6*32*2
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
        cmp     #$01
        bne     :+
        inc     a               ; the last one: the lines can be shown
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
        jeq     @none           ; no line
        phy
        pha                     ; [1,s] its anchor
        sec
        sbc     OT6_MAPBASE
        lsr                     ; its field row from the first, in the high
        and     #$01f0          ;   nibble, as OT6_RT_ROW has it
        sec
        sbc     #OT6_FIELD_TOP*16
        ldy     #$0000
@row:   pha                     ; which of the rows laid out?
        eor     OT6_RT_ROW,y
        and     #$00f0
        beq     @have
        pla
        iny
        cpy     #$0006
        bcc     @row
        pla                     ; none (the state would be 0): nothing to copy
        ply
        bra     @none
@have:  pla
        tya
        clc
@maprow3:                       ; (+1)
        adc     #OT6_RT_MAPROW
        asl
        asl
        asl
        asl
        asl
        adc     #$7c00-2        ; (carry 0) its row, less the mark and the lead
        tay
        pla                     ; and the anchor's column
        and     #$001f
        phy
        clc
        adc     $01,s
        ply
        ply                     ; the slot's offset again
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
        txa                     ; a wide line's other cells, at the width it was
        asl                     ;   placed with (the builder may want more: that
        tax                     ;   has its place, and its copy, to come)
@copywide:                      ; (mutant_rom.py's seam: the load)
        lda     OT6_WIDE,x
        beq     @none
        sec
        sbc     #OT6_LINE_MIN
        beq     @none
        lsr
        tay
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
