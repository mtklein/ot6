; ------------------------------------------------------------------------------
; OT6: five-digit damage numerals (#550, Bahamut's Limit Break)
;
; A Limit Break holder's damage goes past 9999 (Ot6DmgCap, ot6_esper.asm), so
; a numeral may need five digits.  It draws them in the same two 16x16 sprites
; and the same four tiles as any numeral, with condensed digits: 6x8 glyphs in
; the numerals' own style and palette indices (outline 12, fill 13, so white
; damage and green healing work unchanged), five spanning 30 pixels centred in
; the 32 (tools/numeral_font.py, ot6_numeral_font.inc).  One to four digits
; draw with vanilla's glyphs exactly as before.  Every numeral, single or
; multi-target, keeps vanilla's sprites, tiles, threads, VRAM transfers and
; timing; only what is drawn into the tile buffer changes.
;
; The value word.  Vanilla's numeral word carried the heal colour in bit 15
; and "Miss" in bit 14 beside a value of at most 9999 (_c262ef), and its
; readers took the value as `and #$3fff`.  A value past 16,383 cannot share
; the word with those flags, so they are coded as ranges past any damage:
;
;   $0000-$bfff   damage of that amount (the cap, OT6_LIMIT, is below $c000)
;   $c000+v       a heal of v (healing is capped at 9999)
;   $f000         Miss
;   $ffff         no numeral (vanilla's, unchanged)
;
; _c262ef writes the heal and Miss codes (`ora #OT6_NUM_HEAL`, `lda
; #OT6_NUM_MISS`, same size as vanilla's), and only the two numeral commands
; read them: GfxCmd_0b (single, Ot6NumSingle_ext, in place of its Miss and
; digit branches) and GfxCmd_03's set-up (_c1a5fa, Ot6NumMulti_ext, likewise).
; #539's machinery is untouched: four threads, and GfxCmd_0b's closing `inc
; $632e` its last act.
;
; Composing five digits: position p's digit is OR-ed into the buffer as a
; pre-shifted pair of tiles, Ot6NumCondensed + (p * 10 + digit) * 64, at the
; buffer's byte Ot6NumCondFirst[p]; a digit that straddles two tiles fills
; both, and the glyphs do not overlap, so OR is exact.
; ------------------------------------------------------------------------------

OT6_NUM_HEAL = $c000
OT6_NUM_MISS = $f000
.assert OT6_LIMIT < OT6_NUM_HEAL, error, "the Limit Break cap must stay below the heal code"
.assert OT6_NUM_HEAL + 9999 < OT6_NUM_MISS, error, "a heal's code must stay below Miss's"
.assert OT6_LIMIT <= 99999, error, "the numerals draw at most five digits"

OT6_NUMGLYPH = $bc40            ; $7f: vanilla's ten digit glyphs, 32 bytes each
OT6_NUMMISS  = $bc00            ; $7f: "Miss", two tiles

; how far an attack's animation shakes the body it hits, in pixels to a side: the
; scripts' loops that move the target forth and back (command $87, a step to one
; side and the same step back) take steps of 1, 2 and 3, and two of a SwdTech's
; hits shook a body 4 off its place between them (Ot6NumLift_ext).  Bodies and
; lines stand on fours: a numeral 4 clear of a line stays where it is, and one
; whose edge just touches a line rests above it, shaken or not
OT6_NUM_SWAY = 4

        .include "ot6_numeral_font.inc"

; vanilla's multi-target slots in the $7f:e400 buffer (btlgfx _c1a749, copied:
; it is not exported)
Ot6NumMultiSlot:
        .word   $e400, $e480, $e500, $e580, $e800, $e880, $e900, $e980
        .word   $ec00, $ec80

; ------------------------------------------------------------------------------

; [ decode a numeral word into its kind and digits ]
;
; in: A (a16) = the word.  out: $1e = $80 for a heal (green), else 0; carry
; set for Miss; else $69-$6d = the five decimal digits (most significant
; first) and A (a16) = how many are shown (1-5, no leading zeros).  dp is the
; battle graphics' (0); $22-$23 scratch (HexToDec's).  x/y kept; a16 out.
.proc Ot6NumDecode
        .a16
        sep     #$20
        .a8
        stz     $1e
        rep     #$20
        .a16
        cmp     #OT6_NUM_MISS
        bne     :+
        sec
        rts
:       cmp     #OT6_NUM_HEAL
        bcc     @val
        and     #$3fff          ; a heal
        sep     #$20
        .a8
        pha
        lda     #$80
        sta     $1e
        pla
        rep     #$20
        .a16
@val:   phx
        ldx     #$0000
@dig:   stz     $22             ; this digit
@sub:   cmp     f:@pow,x
        bcc     @put
        sbc     f:@pow,x
        inc     $22
        bra     @sub
@put:   pha
        txa
        lsr
        tax
        sep     #$20
        .a8
        lda     $22
        sta     $69,x
        rep     #$20
        .a16
        txa
        asl
        tax
        pla
        inx
        inx
        cpx     #$000a
        bcc     @dig
        ldx     #$0000          ; the shown count: 5 less the leading zeros,
@lead:  lda     $69,x           ;   never below 1
        and     #$00ff
        bne     @count
        inx
        cpx     #$0004
        bcc     @lead
@count: txa
        eor     #$ffff
        sec
        adc     #$0005          ; 5 - x
        plx
        clc
        rts
@pow:   .word   10000, 1000, 100, 10, 1
.endproc

; [ draw a decoded value into a four-tile buffer ]
;
; in: a16 i16, A = the shown count (Ot6NumDecode's), $69-$6d the digits, Y =
; the buffer (cleared, in the data bank: `sta a:0,y`).  out: $14 = the half
; width, four pixels a digit as vanilla's (16 for five: the condensed row is
; centred in the same 32 pixels).  x/y clobbered, $22-$27 scratch; a16 out.
.proc Ot6NumDraw
        .a16
        .i16
        cmp     #$0005
        bcs     @five
; one to four digits: vanilla's glyphs, left-aligned, one tile each
        pha
        asl
        asl
        sta     $14
        lda     #$0005
        sec
        sbc     1,s
        tax                     ; the first shown digit
        pla
@std:   lda     $69,x
        phx
        and     #$000f
        asl
        asl
        asl
        asl
        asl
        clc
        adc     #OT6_NUMGLYPH
        tax
        lda     #$0010
        sta     $22
:       lda     f:$7f0000,x
        sta     a:$0000,y
        inx
        inx
        iny
        iny
        dec     $22
        bne     :-
        plx
        inx
        cpx     #$0005
        bcc     @std
        rts
; five: the condensed digits OR-ed in, position by position
@five:  lda     #$0010
        sta     $14
        sty     $24             ; the buffer
        ldx     #$0000
@pos:   phx                     ; [1,s] the position
        lda     $69,x
        and     #$000f
        sta     $22             ; its digit
        lda     f:Ot6NumCondFirst,x
        and     #$00ff
        clc
        adc     $24
        tay                     ; where its pair goes
        lda     1,s
        asl
        sta     $26
        asl
        asl
        clc
        adc     $26             ; position * 10
        clc
        adc     $22             ; + digit
        xba                     ; * 256
        lsr
        lsr                     ; * 64
        tax
        lda     #$0020          ; 32 words: the pair
        sta     $26
:       lda     f:Ot6NumCondensed,x
        ora     a:$0000,y
        sta     a:$0000,y
        inx
        inx
        iny
        iny
        dec     $26
        bne     :-
        plx
        inx
        cpx     #$0005
        bcc     @pos
        rts
.endproc

; ------------------------------------------------------------------------------

; [ a single numeral's digits ]
;
; jsl from GfxCmd_0b (btlgfx_main.asm @a510) in place of its Miss and digit
; branches, once the value's high byte has been found not to be $ff.  in: a8
; i16, db=$7e, ($76) = the script command (+2 the value word), the buffer
; $60b3 cleared (and its bottoms sent: vanilla's first transfer).  out: $14 =
; the half width, $1e = the green flag, the buffer drawn; a8 with A = 0 (B
; too: the caller's `tax` is i16).  The caller goes on at @a589.
.proc Ot6NumSingle_ext
        .a8
        .i16
        rep     #$20
        .a16
        ldy     #$0002
        lda     ($76),y
        jsr     Ot6NumDecode
        bcc     @num
; Miss: vanilla's two tiles in slots 1-2, half width 8
        ldx     #$0000
:       lda     f:$7f0000+OT6_NUMMISS,x
        sta     $60b3+$20,x
        inx
        inx
        cpx     #$0040
        bcc     :-
        lda     #$0008
        sta     $14
        bra     @out
@num:   ldy     #$60b3
        jsr     Ot6NumDraw
@out:   tdc
        sep     #$20
        rtl
.endproc

; [ a multi-target numeral's digits ]
;
; jsl from _c1a5fa (btlgfx_main.asm @a627) in place of its Miss and digit
; branches, for target $20 whose value's high byte ($1e) is not $ff.  in: a8
; i16, db=$7e, y = the target * 2 (its word in the $2bce block), the $7f:e400
; buffer cleared.  out: $14 = the half width (0 for Miss, as vanilla left it
; on that path), $1e = the green flag, the target's four tiles drawn; a8 with
; A = 0, y kept; the caller goes on at @a6bd.
.proc Ot6NumMulti_ext
        .a8
        .i16
        phy
        rep     #$20
        .a16
        lda     $2bce,y
        jsr     Ot6NumDecode
        pha                     ; the shown count
        php                     ; (carry: Miss)
        lda     $20
        and     #$00ff
        asl
        tax
        lda     f:Ot6NumMultiSlot,x
        tay                     ; the target's first tile
        sep     #$20
        .a8
        phb
        lda     #$7f
        pha
        plb                     ; db=$7f: the buffer's bank
        rep     #$20
        .a16
        lda     2,s             ; the pushed p (above the pushed b)
        and     #$0001
        beq     @num
; Miss: vanilla's two tiles in slots 1-2
        ldx     #$0000
:       lda     f:$7f0000+OT6_NUMMISS,x
        sta     a:$0020,y
        iny
        iny
        inx
        inx
        cpx     #$0040
        bcc     :-
        stz     $14
        bra     @out
@num:   lda     3,s             ; the shown count
        jsr     Ot6NumDraw
@out:   sep     #$20
        .a8
        plb
        plp
        rep     #$20
        .a16
        pla
        ply
        tdc
        sep     #$20
        rtl
.endproc

; ------------------------------------------------------------------------------
; [ a damage numeral above its target's shield line (#573) ]
;
; _c12cc2 (update damage numeral sprite) placed a numeral at its target's
; spot less the bounce, and on a monster that spot is the row of the shield
; line under it: the digits fell on the gauge, and on a Broken body (its
; count cell blank) a small numeral read as the shield count.  Vanilla's
; arithmetic first (y less the bounce), then for a monster whose line is
; live, the numeral's digits (the top 8 rows of its 16x16 sprites) are held
; to end two pixels above the line as the screen shows it: the field's bg3
; draws a map row one scanline up (row 16's cells on scanlines 127-134,
; measured #573 r2), and a sprite's row 0 on its y, so the digits' last row
; (y + 7) stays at or above row*8 - 4: two clear rows between them (one
; read as touching on the Whelk, round two's frames).  A numeral that bounces higher than that is
; left alone, one that would land on the line rests just above it.
; The line itself never moves or hides for a numeral, so the gauge's change
; still shows as the numeral lands (#539).
; The row the numeral comes to rest on is noted for the boost halo, which
; keeps clear of the lines it bounces over (OT6_NUMROWS): its target's spot,
; or the line's bound where that is higher.  Its bounce takes it no more than
; 16 lines above that.
; in: a8/i16, db=$7e, $38 the y, $3c the bounce, $3a the target (4+ a monster).
; out: $38.  preserves x/y and the widths.
.proc Ot6NumLift_ext
        .a8
        .i16
        phx
        ldx     OT6_NUMN
        cpx     #OT6_NUMMAX
        bcs     :+                      ; (never: four threads and ten targets)
@numrest:                               ; (mutant_rom.py's seam: less the bounce)
        lda     $38
        sta     OT6_NUMROWS,x
        inx
@numnote:                               ; (mutant_rom.py's seam: the stx gone)
        stx     OT6_NUMN
:       plx
        lda     $38
        sec
        sbc     $3c
        sta     $38             ; vanilla's: the y less the bounce
        lda     $3a
        cmp     #$04
        jcc     @done           ; a character's numeral
        php
        rep     #$30
        .a16
        .i16
        phx
        and     #$00ff
        sec
        sbc     #$0004
        asl                     ; the monster slot * 2
        pha
        asl
        asl
        asl
        sec
        sbc     $01,s           ; * 14, the slot's shadow line
        tax
        pla
        lda     f:$7e0000+OT6_SHADOW,x
@numline:                       ; (mutant_rom.py's seam: the line test)
        beq     @noline         ; no line drawn: vanilla's place
        jmp     @lift
@noline:
        ; #593: or a body stacked with others under one line (OT6_STACKHIDE,
        ; Ot6StackHide): that line, the one standing on the body's place
        ; (OT6_LK_POS: the stack's bodies have one), as the stack's numerals
        ; are the screen's one body's.  The scratch is the lift's own
        lda     $3a
        and     #$00ff
        sec
        sbc     #$0004
        tax                     ; the slot
        ; v0.65: and one the stack's line is being handed to: its bit of
        ; OT6_STACKHIDE has gone and its anchor is to come (OT6_STACKSWAP,
        ; Ot6StackSwap), and this NMI, inside that tick, finds the line still
        ; on the old body's anchor.  Its numeral went to vanilla's place for
        ; the one frame, on the line (wor_kt_poltergeist f208205, $10F)
        lda     f:$7e0000+OT6_STACKHIDE
@numswap:                       ; (mutant_rom.py's seam: the ora's address,
        ora     f:$7e0000+OT6_STACKSWAP ;   +1, OT6_STACKHIDE's again)
        and     f:Ot6ShownBitTbl,x
        and     #$00ff
@numstack:                      ; (mutant_rom.py's seam: +0 the beq)
        beq     @nsalone
        txa
        asl
        tax
        lda     f:$7e0000+OT6_LK_POS,x
        beq     @nsalone          ; (never seen quiet)
        sta     f:$7e0000+OT6_NUMLIFT+0
        ldx     #$000a
@nsstk:   lda     f:$7e0000+OT6_LK_POS,x
        cmp     f:$7e0000+OT6_NUMLIFT+0
        bne     @nsstknext
        txa
        sta     f:$7e0000+OT6_NUMLIFT+2
        lda     f:Ot6LineBaseTbl,x
        tax
        lda     f:$7e0000+OT6_SHADOW,x
        bne     @lift           ; the stack's line
        lda     f:$7e0000+OT6_NUMLIFT+2
        tax
@nsstknext:
        dex
        dex
        bpl     @nsstk
        ; v0.65: the stack has no line standing: this NMI came inside the tick
        ; that closed it (the body in front died) and has yet to place the next
        ; one's, which the next picture shows.  It takes the place's own row
        ; first (Ot6HudPlace, whose sum and bounds these are); the stack alone
        ; on its ground, that row is clear
@numown:                        ; (mutant_rom.py's seam: +1 the bra's offset)
        bra     @nsown
        jmp     @out
@nsalone:
        ; v0.65: any other body with no line standing: one a script brought on,
        ; its line to be placed on the first quiet tick (Ot6BgHud_ext @quiet: a
        ; line coming up does not wait for the numerals).  Hit by the next
        ; script, no quiet tick between, its numeral can be at rest by then, and
        ; this NMI is the last before the line's first picture.  So a body with
        ; a gauge (Ot6StackHide's test: the others never have a line) has its
        ; numeral above the row its line takes first, its own, by where its
        ; sprite stands now
@numret:                        ; (mutant_rom.py's seam: +1 the bra's offset)
        bra     :+
        jmp     @out
:       lda     $3a
        and     #$00ff
        sec
        sbc     #$0004
        asl
        tax
        lda     f:$7e0000+OT6_SHIELD_MAX+8,x
        and     #$00ff
        bne     :+
        lda     f:$7e3ea4,x
        and     #OT6_CLASSES
        jeq     @out
:       lda     f:$7e804b,x     ; the sprite's last row (Ot6BgHud_ext @pos)
        sec
        sbc     f:$7e8057,x
        sta     f:$7e0000+OT6_NUMLIFT+1         ; (its low byte)
@nsown: lda     f:$7e0000+OT6_NUMLIFT+1         ; the place's row byte
        and     #$00ff
        clc
        adc     #$0007
        and     #$00f8          ; (a byte's sum)
        cmp     #OT6_FIELD_ROWS*8
        bcc     :+
        lda     #(OT6_FIELD_ROWS-1)*8
:       cmp     #OT6_FIELD_TOP*8
        bcs     :+
        lda     #OT6_FIELD_TOP*8
:       lsr
        lsr
        lsr
        bra     @rowof
@lift:
        ; (this runs inside the battle NMI, BattleNMI -> UpdateSprites ->
        ; DrawDmgNumSprites, and so can land in the middle of the main
        ; loop's hud builder: its scratch is OT6_NUMLIFT, bytes no
        ; main-loop code uses, never the builder's stage (v0.56 review:
        ; the stage shared here put R, t and an edge into lines' cells and
        ; anchors).  No more stack: the battle's stack is shallow here)
        sec
        sbc     f:$7e0000+OT6_MAPBASE
        lsr
        lsr
        lsr
        lsr
        lsr
        and     #$001f          ; the line's map row
@rowof: sta     f:$7e0000+OT6_NUMLIFT+0           ; R
        asl
        asl
        asl                     ; its top scanline
        sec
        sbc     #$000b          ; the lowest the digits' top may sit
        sta     f:$7e0000+OT6_NUMLIFT+2           ; t
        ; v0.65: the digits' place across, for the test below.  An attack's
        ; animation shakes the body it hits, a step to its side and back on
        ; every other frame, and a numeral still at rest over that body from
        ; the hit before goes with it (vanilla's: $36 is taken from the body's
        ; centre).  One standing just off a neighbour's line went in and out of
        ; it with every step, its row changing by 8 or 16 lines each time.  So
        ; the test takes the digits where they are with the body on its place
        ; (OT6_LK_POS, where it last stood quiet) while the body is within
        ; OT6_NUM_SWAY of it, and OT6_NUM_SWAY wider on each side: the row they
        ; rest on is one for the whole shake, and clear at both its ends.  A
        ; body further off is being carried: where it is.  $40, the caller's
        ; half width, is spent by now
        lda     $3a
        and     #$00ff
        sec
        sbc     #$0004
        asl
        tax
        lda     $36
        sta     $40
        lda     OT6_LK_POS,x
        beq     @cross          ; never seen quiet
        sec
        sbc     $800f,x         ; (w7e800f, the centre; the low bytes)
        clc
        adc     #OT6_NUM_SWAY
        and     #$00ff
        cmp     #2*OT6_NUM_SWAY+1
@numsway:                       ; (mutant_rom.py's seam: +0 the bcs)
        bcs     @cross
        adc     $36             ; (carry 0)
        sec
        sbc     #OT6_NUM_SWAY
        sta     $40
@cross:
        ; v0.56: the clear-row search (Ot6BgHudLine @try) staggers the
        ; lines of close-standing monsters, so a line one to three rows
        ; above this one can lie under the digits (South Figaro's three
        ; Commanders: the middle line a row down, its numeral on its
        ; neighbours' lines).  Each such line, nearest row first, holds the
        ; digits above it by the same rule as the numeral's own line; the
        ; digits are taken as 32 px wide from their left edge ($40)
        lda     f:$7e0000+OT6_NUMLIFT+0
        dec     a
@row:   jmi     @have           ; r = R - 1, R - 2, R - 3
        sta     f:$7e0000+OT6_NUMLIFT+4           ; r
        asl
        asl
        asl                     ; r's top scanline
        clc
        adc     #$0007
        cmp     f:$7e0000+OT6_NUMLIFT+2
        jcc     @rnext          ; the digits' top below r's last scanline
        sec
        sbc     #$000e          ; r's top - 7
        bmi     @cols
        cmp     f:$7e0000+OT6_NUMLIFT+2
        beq     @cols
        jcs     @rnext          ; the digits' last scanline above r's top
@cols:  ldx     #$0000
@line:  lda     f:$7e0000+OT6_SHADOW,x
        beq     @lnext
        sec
        sbc     f:$7e0000+OT6_MAPBASE
        sta     f:$7e0000+OT6_NUMLIFT+6           ; the anchor's map offset
        lsr
        lsr
        lsr
        lsr
        lsr
        and     #$001f
        cmp     f:$7e0000+OT6_NUMLIFT+4
        bne     @lnext          ; on another row
        lda     f:$7e0000+OT6_NUMLIFT+6
        and     #$001f          ; its column
        asl
        asl
        asl
        clc
        adc     #$0100-8        ; the mark cell's left edge, +$100
        sta     f:$7e0000+OT6_NUMLIFT+6
        lda     $40
        and     #$01ff
        clc
@numswayr:                      ; (mutant_rom.py's seam: +1 the sum)
        adc     #$0100+32-1+OT6_NUM_SWAY        ; the digits' right edge, +$100
                                                ;   (9-bit x)
        cmp     f:$7e0000+OT6_NUMLIFT+6
        bcc     @lnext          ; the line starts past the digits
        txa                     ; its width (#572): four pixels a byte of map
        asl
        tax
        lda     f:$7e0000+OT6_WIDE,x
@numwide:                       ; (mutant_rom.py's seam: +0 the bne)
        bne     :+
        lda     #OT6_LINE_MIN
:       asl
        asl
        clc
        adc     #8-1
        adc     f:$7e0000+OT6_NUMLIFT+6         ; (carry 0)
        sta     f:$7e0000+OT6_NUMLIFT+6         ; the line's right edge
        txa
        lsr
        tax
        lda     $40
        and     #$01ff
        clc
@numswayl:                      ; (mutant_rom.py's seam: +1 the sum)
        adc     #$0100-OT6_NUM_SWAY     ; the digits' left edge
        cmp     f:$7e0000+OT6_NUMLIFT+6
        beq     :+
        bcs     @lnext          ; the digits start past the line
:       lda     f:$7e0000+OT6_NUMLIFT+4           ; under the digits: they rest above row r
        asl
        asl
        asl
        sec
        sbc     #$000b
        bpl     :+
        lda     #$0000
:       sta     f:$7e0000+OT6_NUMLIFT+2           ; t
        bra     @rnext
@lnext: txa
        clc
        adc     #$000e
        tax
        cpx     #$0054          ; six lines
        jcc     @line
@rnext: lda     f:$7e0000+OT6_NUMLIFT+0
        sec
        sbc     f:$7e0000+OT6_NUMLIFT+4
        cmp     #$0003
        bcs     @have           ; three rows up at most
        lda     f:$7e0000+OT6_NUMLIFT+4
        dec     a
        jmp     @row
@have:  lda     f:$7e0000+OT6_NUMLIFT+2           ; t
        sep     #$20
        .a8
        ldx     OT6_NUMN        ; its rest is no lower than that
        beq     :+
        cmp     OT6_NUMROWS-1,x
        bcs     :+
        sta     OT6_NUMROWS-1,x
:       cmp     $38
        bcs     @out            ; already above it
        sta     $38
@out:   plx
        plp
@liftend:                       ; (mutant_rom.py's seam: the scratch's range ends)
        lda     #$00            ; B (A's high byte) back to 0: the caller
        xba                     ;   sizes its sprite index as `lda $71 /
                                ;   longa / asl2 / tay`, which vanilla's
                                ;   shorta0 had zeroed; the shadow word left
                                ;   in B sent every monster's numeral to a
                                ;   wrong OAM slot (none drew, #573 r2)
@done:  rtl
.endproc
