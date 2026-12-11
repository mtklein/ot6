; ------------------------------------------------------------------------------
; [ boost aura: a character holding a pending boost glows (#445) ]
;
; While a character has a boost pending ($3e9d,x 1-3: raised with R in their
; menu, held through target select, the queue and the action itself, and
; cleared by Ot6ActionEnd's charge), they wear an aura of two parts:
;   * the glow (Ot6Aura): the sprite's outline colour (colour 1, which FF6's
;     battle sprites use for the silhouette's edge and their inner lines)
;     pulses through Ot6AuraOutline's row for the level, and at 2-3 BP the
;     body brightens a little on the pulse;
;   * the halo (Ot6AuraHalo): copies of the character's own body sprites, a
;     pixel out, drawn behind them, so the glowing edge thickens outward.
;     One character has it at a time (the menu's, else the highest boost),
;     within the scanline sprite budget (see the halo's block comment).
; The level sets both:
;   1 BP  dark -> amber outline, copies left/right, a slow pulse (32 frames)
;   2 BP  amber -> gold, all four sides, twice as fast
;   3 BP  orange <-> bright gold flicker (8 frames), four sides and rising
;         off the head
;
; Built from what the character already has on screen: the battle's sprite
; palettes are all spoken for (objpal 0-2 monsters, 3 the animation/flash
; scratch, 4-7 the four characters) and so is the sprite VRAM (characters
; $2000, animations $2400-$2dff, numerals/status $2e00, monsters $3000), so
; the glow edits the character's own palette (the frame's sprite-palette DMA
; carries it) and the halo reuses the character's own tiles.  Both follow the
; character through every pose, list and animation.
;
; Where it runs: inside the battle NMI (BattleNMI does the frame's sprite and
; palette work), which calls UpdateCharPal -- it refreshes ONE character's
; palette per frame (slot = (frame+1) & 3) from the unaltered copy at w7e81ad
; and applies vanilla's status colours -- and then the per-frame ot6 hook at
; @0cdd (Ot6FramePost_ext, its jsl target repointed: no C1 size change).  The
; glow edits the palette UpdateCharPal just refreshed, on top of whatever
; status colouring it applied, so each character's glow steps at 15 Hz, as
; vanilla's own status glows do (UpdateStatusOutlineColor), and the colours
; return to normal within 4 frames of the boost clearing, by UpdateCharPal's
; own refresh.  While an animation owns the character palettes (w7e62bf
; nonzero, the same test that skips UpdateCharPal) the glow leaves them alone
; too.
;
; Cost, in CPU cycles of the NMI (measured, build/attempts/wt/v032-boost-aura/
; and v032-boost-aura-2/): with no boost pending anywhere, four loads and a
; branch (the aura's part of the hook is at most 22 cycles); with any, ~420
; for the glow per boosting character (averaged over its one frame in four)
; and about 1,800 for the halo (4,500 before #583), against an NMI of ~21,000-24,500 in a ~45,200-cycle
; frame.  The scratch bracket below adds about 150 more on every unpaused
; NMI, boost or not: 79 for Ot6NmiScratchSave with its jsr and 71 for
; Ot6NmiScratchRestore_ext before its jml (counted from the opcode cycle
; table, not measured).
; ------------------------------------------------------------------------------

; Ot6RestageGate_ext's caller in C1 now lands here first.
.proc Ot6FramePost_ext
        .a8
        .i16
        jsr     Ot6NmiScratchSave
        lda     $3e9d                   ; any character's pending boost?
        ora     $3e9f
        ora     $3ea1
        ora     $3ea3
        beq     :+
        jsr     Ot6Aura
        jsr     Ot6AuraHalo             ; (which zeroes OT6_NUMN)
        jmp     Ot6RestageGate_ext      ; rtl's back to the C1 frame loop
:       stz     OT6_HALO_SLOT           ; no halo: the next counts its own budget
        stz     OT6_NUMN                ; the next frame notes its own numerals
        jmp     Ot6RestageGate_ext
.endproc

; ------------------------------------------------------------------------------
; [ the battle NMI leaves the main thread's scratch as it found it ]
;
; OT6's battle scratch ($3ecc-$3ed3: OT6_SCR_SLOT2, OT6_SCR_BIT, OT6_SCR_IDX,
; OT6_SCR_COLS and the glyph byte after them) is written by code on both
; sides of the battle NMI.  On the main thread: the HUD's per-monster walkers
; (Ot6BgHudLine, from WaitFrame), the pip and wallet stages, and the battle
; program's break, boost and damage math.  Inside the NMI: the menu-text and
; menu-state work that draws the battle lists (_c15a5c, UpdateMenuState ->
; ListTextCmd_0f -> Ot6PreviewList_ext -> Ot6FoldSteps, the list icons) and
; the boost re-fold (Ot6RestageGate_ext).  An NMI that lands inside a main-
; thread walker therefore changed its counter under it.  The HUD's class
; walk (Ot6BgHudLine @cbit) shifts OT6_SCR_BIT left until it reaches $10;
; when the NMI's Ot6FoldSteps stored a 0 there mid-walk, the walk never
; ended, the main thread spun in it for good and the battle froze with the
; animation on screen (build/attempts/wt/v038-mirror-freeze/: the Cultists'
; Tower freeze, a magic list opened while a four-mirror Bolt bounce had
; the frame's work running late into the vblank).
;
; The NMI's OT6 work is bracketed instead of each writer: Ot6FramePost_ext,
; the first OT6 call on the NMI's unpaused path, saves the eight bytes, and
; the jsl to IncGameTime_ext at the end of that path (repointed here, same
; size) puts them back.  Every NMI list draw sits between the two, on one
; straight-line path (BattleNMI @0cdd-@0cfd); the paused path skips both.
; ------------------------------------------------------------------------------

; jsr from Ot6FramePost_ext.  Preserves every register and flag.
.proc Ot6NmiScratchSave
        php
        rep     #$20
        .a16
        pha
        lda     f:$7e0000+OT6_SCR_SLOT2
        sta     f:$7e0000+OT6_NMISCR
        lda     f:$7e0000+OT6_SCR_BIT
        sta     f:$7e0000+OT6_NMISCR+2
        lda     f:$7e0000+OT6_SCR_IDX
        sta     f:$7e0000+OT6_NMISCR+4
        lda     f:$7e0000+OT6_SCR_COLS
        sta     f:$7e0000+OT6_NMISCR+6
        pla
        plp
        rts
.endproc

; jsl from BattleNMI in place of `jsl IncGameTime_ext`.  Preserves every
; register and flag, then runs the call it replaced.
.proc Ot6NmiScratchRestore_ext
        php
        rep     #$20
        .a16
        pha
        lda     f:$7e0000+OT6_NMISCR
        sta     f:$7e0000+OT6_SCR_SLOT2
        lda     f:$7e0000+OT6_NMISCR+2
        sta     f:$7e0000+OT6_SCR_BIT
        lda     f:$7e0000+OT6_NMISCR+4
        sta     f:$7e0000+OT6_SCR_IDX
        lda     f:$7e0000+OT6_NMISCR+6
        sta     f:$7e0000+OT6_SCR_COLS
        pla
        plp
        jml     IncGameTime_ext
.endproc

; [ a character's pending boost as the player has seen it ]
; The gift's raise is left out until Relm's Makeup or Masterpiece lands (#580,
; OT6_GIFTLATE).  in: x = the entity offset, a8, db=$7e.  out: A, and Z from
; it.  preserves x and y.
; While no enemy stands (OT6_NOFOE) only an action under way glows.
.proc Ot6AuraPend
        .a8
        lda     OT6_NOFOE       ; nearly always neither: it is asked some five
        ora     OT6_GIFTLATE    ;   times a frame
        bne     @slow
        lda     $3e9d,x
        rts
@slow:  lda     OT6_NOFOE
        beq     @show
        lda     f:Ot6CharBitTbl,x
        and     OT6_BPMARK      ; its begun bit
        bne     @show
        rts
@show:  lda     f:Ot6CharBitTbl,x
        and     OT6_GIFTLATE
        beq     :+
        lda     #$ff
:       clc
        adc     $3e9d,x
        rts
.endproc

.proc Ot6Aura
        .a8
        .i16
        lda     $62bf                   ; an animation owns the palettes
        beq     :+
        rts
:       phx
        phy
        lda     $98                     ; UpdateCharPal's slot this frame
        inc     a
        and     #$03
        longa
        and     #$00ff
        asl     a
        tax                             ; entity offset (slot * 2)
        asl     a
        asl     a
        asl     a
        asl     a
        tay                             ; palette offset (slot * 32)
        shorta0
        jsr     Ot6AuraPend             ; this character's pending boost
        bne     :+
        jmp     @pop
:       cmp     #$04
        bcc     :+
        lda     #$03                    ; (defensive: pending is 0-3)
:       dec     a
        sta     $36                     ; level - 1 (0..2)
        ; pulse phase: (refresh count << level-1) & 7, so 2 BP runs twice as
        ; fast as 1 and 3 BP four times (on/off).  The refresh count is
        ; frame / 4: this slot is refreshed once every four frames.
        lda     $98
        lsr     a
        lsr     a
        sta     $37
        lda     $36
        beq     @ph
:       asl     $37
        dec     a
        bne     :-
@ph:    lda     $37
        and     #$07
        tax
        lda     f:Ot6AuraTri,x          ; intensity 0-4
        sta     $37
        lda     $36                     ; table row = level * 5 + intensity
        asl     a
        asl     a
        clc
        adc     $36
        clc
        adc     $37
        tax                             ; 0..14
        lda     f:Ot6AuraAdd,x          ; body brightening, per channel
        longa
        and     #$00ff
        sta     $38                     ; red add
        asl     a
        asl     a
        asl     a
        asl     a
        asl     a
        sta     $3a                     ; green add (<< 5)
        lda     $38
        lsr     a                       ; blue gets half: a warm (gold) glow
        xba
        asl     a
        asl     a                       ; << 10
        sta     $3c
        txa
        asl     a
        tax
        lda     f:Ot6AuraOutline,x      ; the outline colour
        sta     a:$7f82,y               ; w7e7e00::_12::Color1, this slot
        lda     $38
        beq     @body                   ; no brightening at this step
        ldx     #$000a                  ; colours 2-11: the body
@col:   lda     a:$7f84,y               ; w7e7e00::_12::Color2 + 2n
        and     #$001f
        clc
        adc     $38
        cmp     #$0020
        bcc     :+
        lda     #$001f
:       sta     $3e
        lda     a:$7f84,y
        and     #$03e0
        clc
        adc     $3a
        cmp     #$0400
        bcc     :+
        lda     #$03e0
:       ora     $3e
        sta     $3e
        lda     a:$7f84,y
        and     #$7c00
        clc
        adc     $3c
        cmp     #$8000
        bcc     :+
        lda     #$7c00
:       ora     $3e
        sta     a:$7f84,y
        iny
        iny
        dex
        bne     @col
@body:  shorta0
@pop:   ply
        plx
        rts
.endproc

;------------------------------------------------------------------------------
; [ a Condemned count's digit stays readable in the glow ]
;
; The count over a Condemned character's head is drawn into the character's
; own body tiles (_c136e2), so its outline is colour 1 and took the glow:
; near-white digits ringed in bright yellow, and the halo's copies thickened
; the ring.  While its character has a boost pending, the digit's outline is
; drawn in colour 3 instead, a dark shade in every battle palette; with none,
; it is vanilla's.  The main loop draws a character's digits anew every 16
; frames (UpdateCondemnNum), so the outline changes within that of the R.
; Nothing is added to the NMI.
;
; jsl from DrawCondemnNumDigit, in place of its copy loop: a16/i16, db=$7f,
; y = the numeral's tile (4bpp), x = the digit's place in the character's
; numeral buffer ($c200 + slot * $40, + $100 the mirrored one).  out: x and y
; past their tiles; clobbers a and $14, as the loop did.
.proc Ot6CondemnDigit
        .a16
        .i16
        phx
        txa
        lsr
        lsr
        lsr
        lsr
        lsr
        and     #$0006                  ; its character's entity offset
        tax
        lda     f:$7e0000+OT6_BP_CLASS,x
        plx
        and     #$ff00                  ; the pending boost
        beq     @plain
@condemn:                               ; (mutant_rom.py's seam: +1 the mask)
        lda     #$ff00
@plain: sta     $14                     ; colour 1 -> 3: plane 1 |= plane 0
        .repeat 8, I
        lda     a:2*I,y                 ; planes 0 and 1
        xba
        and     $14
        ora     a:2*I,y
        sta     a:2*I,x
        .endrepeat
        .repeat 8, I
        lda     a:16+2*I,y              ; planes 2 and 3
        sta     a:16+2*I,x
        .endrepeat
        txa
        clc
        adc     #$0020
        tax
        tya
        clc
        adc     #$0020
        tay
        rtl
.endproc

;------------------------------------------------------------------------------
; [ boost aura: the halo ]
;
; The glow above recolours the sprite's outline colour (colour 1, which FF6's
; battle sprites use for the silhouette's edge and their inner lines).  The
; halo thickens that edge outward: copies of the character's own two body
; sprites, offset by a pixel, BEHIND the character (higher OAM index = lower
; priority among sprites), so what shows of them is a ring of the copies'
; edge pixels -- colour 1, the glowing outline -- just outside the
; character's own.  More boost, more copies (Ot6HaloRunTbl):
;   top half (head):    1 BP left, right; 2 BP + up; 3 BP + two up,
;                       up-left, up-right (the glow rises off the head)
;   bottom half (feet): 1 BP left, right; 2-3 BP + down
; The top half's copies only move up and the bottom half's only down, so the
; two halves' copies never share a scanline: a line holds one half's copies
; at most.
;
; The scanline budget.  The PPU draws at most 34 8-pixel sprite slivers on a
; line (and 32 sprites); past that it drops slivers, the LOWEST-index
; sprites' first, so an overfull line loses the character's own body before
; the copies behind it (the v0.32 review: two neighbours at 3 BP, seven
; copies a half each, reached 40 slivers on a line and their bodies went
; see-through, build/attempts/wt/review-v032-boost-aura/).  So:
;   * one character has the halo at a time: the one whose menu is open if
;     it is boosting, else the highest boost (the lowest slot on a tie).
;     Every other boosting character keeps the glow.  Two halos stacked on
;     neighbouring rows is what overflowed, and one halo's cost is bounded;
;   * its copies are granted against a measured budget.  Every sprite in
;     the frame's OAM buffer whose rows touch the halo's rows -- vanilla's,
;     the cursor, the monsters, the other characters, the character's own
;     body -- adds its slivers (16x16 = 2, 32x32 = 4) to the 16-line bands
;     it touches; a half then gets n copies only while its fullest band
;     + 2n <= 34.  A band's count is at least the count on any one of its
;     lines, so a line the halo touches stays at 34, and a band already full
;     gets no copies.  (34 slivers is at most 17 sprites, under the
;     32-sprite limit);
;   * the count is spread over frames (#583: whole on every frame it took 16
;     scanlines, and fights with an aura up dropped twice the frames):
;     OT6_HALO_STEP groups of four sprites each, whole at once for a new halo
;     or boost and while its character moves up or down.  The last finished count stands meanwhile, less a copy
;     for each sprite the frame has gained since, and for two more while a
;     battle script runs.  So no line goes past 34 on a field that stands
;     still; while an attack throws several sprites onto the halo's lines
;     between two counts one can, for as long as a count takes.  Measured over
;     15 boosted fights of 3,600 frames: 6 frames, by one 16x16 sprite
;     (build/attempts/wt/v057-framerate/band.txt).
;   * a damage numeral is not in the count: it bounces, 16 lines up and then 8,
;     so where a count saw it says little of where it is five frames on.
;     (Counted like the rest, the numeral of the character two above, whose feet
;     are level with the halo's head, was seen in the air and came down onto
;     lines the halo had filled: 36 slivers, and a strip of a monster was out
;     for one to four frames.)  Ot6NumLift_ext notes the row each of the frame's
;     numerals comes to rest on (OT6_NUMROWS), and a half whose rows its bounce
;     can reach gives way by its two copies (Ot6HaloGive) from the frame it
;     appears to the frame it goes: thinner while it is up, on lines with no
;     room for both, but of one thickness.  A numeral elsewhere takes nothing;
;   * a sprite gone while a count runs (a numeral's end is two) has moved the
;     ones after it down past where the count stands: it begins again.
; The budget stops at line $97: FF6 parks nine 32x32 sprites from $97 down
; (OAM entries 115-123) to overflow those lines on purpose and hide what
; goes behind the menu window, so they are no budget of ours.  Cost: about
; 10 scanlines of the NMI (25 before #583), whatever the number of boosting
; characters.
;
; Copies, not new graphics: the sprite VRAM is spoken for (characters $2000,
; animations $2400-$2dff, numerals/status $2e00, monsters $3000) and so is
; every sprite palette, while the character's own tiles and palette are
; already there.
;
; This hook runs after UpdateSprites has built the frame's OAM buffer ($0300,
; next free entry in $71; ClearSpriteData resets entries 8-114 each frame),
; so the character's entries are found by what DrawCharSprite wrote: the
; slot's own tiles (slot * 4: + 0 the top half, + 2 the bottom; first name
; table) in the slot's palette (4 + slot).  The copies are appended at $71
; and stop short of entry 112, whose high-table byte ClearSpriteData does
; not clear.  A half drawn at the floor DrawCharSprite clamps to (y = $97,
; parked) is not found and gets no copies.
;
; a8/i16, db=$7e.  Clobbers a, $36-$3f and OT6_AURAWORK; preserves x/y.

AW_TOP   = OT6_AURAWORK+0               ; the halo's body entries * 4:
AW_BOT   = OT6_AURAWORK+2               ;   top, bottom half (0 = none); they
                                        ;   stand to the next frame, where they
                                        ;   are looked at first (InitBP: 0)
AW_SLOT2 = OT6_AURAWORK+4               ; its entity offset
AW_LEVEL = OT6_AURAWORK+6
AW_TT    = OT6_AURAWORK+8               ; its top tile (byte)
AW_AN    = OT6_AURAWORK+9               ; its attr low nibble (byte)
AW_S     = OT6_AURAWORK+10              ; 0 top / 2 bottom
AW_END   = OT6_AURAWORK+12              ; the frame's entries end * 4
AW_WLO   = OT6_AURAWORK+14              ; the window: the copies' rows
AW_WHI   = OT6_AURAWORK+16              ;   (the line past it)
AW_SEEN  = AW_WHI+1                     ; $71 at the count's last step (a byte:
                                        ;   the window is read as one)
AW_HIDX  = OT6_AURAWORK+18              ; the high-table byte being read
AW_GIVET = AW_TT                        ; the copies the top half gives way
AW_GIVEB = AW_AN                        ;   by for the numerals, and the bottom's
                                        ;   (bytes, and only while one is up;
                                        ;   the two they share are done with
                                        ;   once the body is found)
; (OT6_NUMROWS, the rows of the frame's numerals, are AW_LO to AW_B0: read
; before any of those is written.  OT6_NUMN, how many, is nothing else's: it
; stays 0 while none is up, and a frame with none runs none of their code but
; two tests of it)
AW_LO    = OT6_AURAWORK+20              ; a half's copies' first row
AW_HI    = OT6_AURAWORK+22              ; ... and last
AW_NMAX  = OT6_AURAWORK+24              ; copies wanted, then fitting
AW_X     = OT6_AURAWORK+26              ; the half's run in Ot6HaloRunTbl
AW_B1    = OT6_AURAWORK+28              ; a half's last band
AW_SUM   = OT6_AURAWORK+30              ; the fullest band's slivers
AW_B0    = OT6_AURAWORK+32              ; ... and its first
AW_Y     = OT6_AURAWORK+36
AW_HB    = OT6_AURAWORK+38
.assert OT6_NUMROWS = AW_LO && OT6_NUMN = AW_B0 + 2, error, "the numerals' rows must be the halo's later temporaries, and their count clear of them"
AW_XY    = OT6_AURAWORK+40              ; the source's (y << 8) | x
AW_TA    = OT6_AURAWORK+42              ; ... and its tile | attr << 8
AW_HIST  = OT6_AURAWORK+44              ; slivers per 16-line band, bytes
; (AW_Y..AW_TA, written before they are read in every Ot6HaloHalf, are
; also the damage numeral's lift's scratch, OT6_NUMLIFT: both NMI-only, the
; lift done before this runs; ot6_memory.inc)
.assert OT6_NUMLIFT = AW_Y && OT6_NUMLIFT + 8 = AW_HIST, error, "the numeral lift's scratch must be the aura's copy temporaries"
; (AW_WLO, AW_WHI, AW_SEEN, AW_HIDX and AW_HIST stand from frame to frame while a
; count runs, OT6_HALO_AT)
OT6_AURABANDS = 12                      ; bands 0-11: lines $00-$bf (+1 pad)
OT6_HALO_STEP = 3                       ; groups of four sprites a frame

; one OAM entry of the band scan, at y + K: if its rows touch the window,
; its slivers go into the 16-line bands it touches.  a8 (b = 0)/i16.
; $3e holds the group's high-table byte.  NUM: 1 to leave a numeral out, which
; only a frame with one up asks.
.macro ot6_halo_entry K, NUM
        .local large, next
        lda     $0301+K,y
        cmp     AW_WHI
        bcs     next                    ; starts below the window (or the floor)
        lda     $3e
        and     #(2 << (K / 2))         ; this entry's size bit
        bne     large
        lda     $0301+K,y               ; 16x16: rows y .. y + 15, 2 slivers
        clc
        adc     #$0f
        cmp     AW_WLO
        bcc     next                    ; ends above it
.if NUM
        lda     $0303+K,y               ; a numeral's palette (4 or 5), and no
        and     #$0d                    ;   name table bit?
        cmp     #$08
        bne     :+
        lda     $0302+K,y
        jsr     Ot6HaloIsNum
        bcs     next                    ; a numeral: not counted
:
.endif
        lda     $0301+K,y
        tax
        lda     f:Ot6Band16,x
        tax
        lda     AW_HIST,x
        clc
        adc     #$02
        sta     AW_HIST,x
        lda     $0301+K,y
        and     #$0f
        beq     next
        lda     AW_HIST+1,x
        clc
        adc     #$02
        sta     AW_HIST+1,x
        bra     next
large:  lda     $0301+K,y               ; 32x32: rows y .. y + 31, 4 slivers
        clc
        adc     #$1f
        bcs     :+                      ; (wraps past 255: it reaches the window)
        cmp     AW_WLO
        bcc     next
:       lda     $0301+K,y
        tax
        lda     f:Ot6Band16,x
        tax
        lda     AW_HIST,x
        clc
        adc     #$04
        sta     AW_HIST,x
        lda     AW_HIST+1,x
        clc
        adc     #$04
        sta     AW_HIST+1,x
        lda     $0301+K,y
        and     #$0f
        beq     next
        lda     AW_HIST+2,x
        clc
        adc     #$04
        sta     AW_HIST+2,x
next:
.endmacro

; OT6_HALO_STEP groups of them (or all, for a new halo): the count from y = its
; entry * 4 until $3f runs out, then on to DRAW, or to the end and h_grant.
.macro ot6_halo_groups NUM, DRAW
        .local step
step:   cpy     AW_END
        bcc     :+
        cpy     #$01c0
        bcs     :+
        ldy     #$01c0                  ; past the frame's: on to entry 112
        lda     #$1c
        sta     AW_HIDX
:       cpy     #$0200
        bcc     :+
        jmp     h_grant
:       ldx     AW_HIDX
        lda     $0500,x
        sta     $3e
        inc     AW_HIDX
        ot6_halo_entry 0, NUM
        ot6_halo_entry 4, NUM
        ot6_halo_entry 8, NUM
        ot6_halo_entry 12, NUM
        longa_clc
        tya
        adc     #$0010
        tay
        shorta0
        dec     $3f
        beq     :+
        jmp     step
:       sty     OT6_HALO_AT             ; the rest on the next frames
        jmp     DRAW
.endmacro

; the sprites gained since the count, and the script's two, to $3f.  a = the
; frame's own sprites.
;
; gained: since the count, or since its fewest after it (one gone and another
; come is a new one): each may be a 16x16 on these lines, so each takes a
; copy's room (2 slivers) at once.  While a battle script moves sprites about,
; two more: one may come onto these lines between two counts.
.macro ot6_halo_gained
        cmp     OT6_HALO_NEW
        bcs     :+
        sta     OT6_HALO_NEW
:       sec
        sbc     OT6_HALO_END
        bcs     :+
        adc     OT6_HALO_END            ; (its own again: the carry is clear)
        sta     OT6_HALO_END
        lda     #$00
:       sta     $3f
        lda     OT6_SCRIPTBUSY
        beq     :+
        inc     $3f
        inc     $3f
:
.endmacro

.proc Ot6AuraHalo
        .a8
        .i16
        phx
        phy
        shorta0                         ; (b = 0 from here: tax moves 16 bits)
        stz     AW_S+1
        ; the halo's character: the one whose menu is open if it boosts,
        ; else the highest boost, the lowest slot on a tie
        lda     $7bca
        beq     h_pick
        lda     $62ca
        and     #$03
        asl     a
        tax
        jsr     Ot6AuraPend
        bne     h_have
h_pick: stz     $3f
        ldx     #$0006
:       jsr     Ot6AuraPend
        cmp     $3f
        bcc     :+
        sta     $3f
        stx     AW_SLOT2
:       dex
        dex
        bpl     :--
        ldx     AW_SLOT2
        lda     $3f
        bne     h_have
h_nobod:
        stz     OT6_NUMN                ; no halo to draw
        jmp     h_out
h_have: stx     AW_SLOT2                ; a = its boost
        cmp     #$04
        bcc     :+
        lda     #$03
:       sta     AW_LEVEL
        stz     AW_LEVEL+1
        txa
        asl     a
        sta     AW_TT                   ; its top tile: slot * 4
        txa
        ora     #$08
        sta     AW_AN                   ; its attr: palette 4 + slot, table 0
        ; its two body entries: the first of each tile in its palette
        longa
        lda     $71
        and     #$00ff
        asl     a
        asl     a
        sta     AW_END                  ; the frame's own entries end
        shorta0
        ; where they were on the last frame: there, nearly always, and some
        ; twenty entries in (the boost display's own frames dropped, v0.58)
        ldy     AW_TOP
h_hint:                                 ; (mutant_rom.py's seam: +0 the beq)
        beq     h_scan
        cpy     AW_END
        bcs     h_scan
        lda     $0302,y
        cmp     AW_TT
        bne     h_scan
        lda     $0303,y
        and     #$0f
        cmp     AW_AN
        bne     h_scan
        lda     $0301,y
        cmp     #$97
        bcs     h_scan
        ldy     AW_BOT
        beq     h_scan
        cpy     AW_END
        bcs     h_scan
        lda     $0302,y
        eor     AW_TT
        cmp     #$02
        bne     h_scan
        lda     $0303,y
        and     #$0f
        cmp     AW_AN
        bne     h_scan
        lda     $0301,y
        cmp     #$97
        bcs     h_scan
        jmp     h_found
h_scan: longa
        stz     AW_TOP
        stz     AW_BOT
        shorta0
        ldy     #$0020                  ; entry 8, the first per-frame one
h_find: cpy     AW_END
        bcs     h_found
        lda     $0302,y
        eor     AW_TT
        beq     :+                      ; the top tile
        cmp     #$02
        bne     h_fnext                 ; nor the bottom
:       sta     AW_S                    ; 0 top, 2 bottom
        lda     $0303,y
        and     #$0f
        cmp     AW_AN
        bne     h_fnext
        lda     $0301,y
        cmp     #$97
        bcs     h_fnext                 ; parked at the floor: no halo
        ldx     AW_S
        lda     AW_TOP,x
        ora     AW_TOP+1,x
        bne     h_fnext                 ; (the first found is the body)
        longa
        tya
        sta     AW_TOP,x
        lda     AW_TOP                  ; both found: done (DrawCharSprite
        beq     :+                      ;   draws the bodies early, so this
        lda     AW_BOT                  ;   stops in a few entries)
        beq     :+
        shorta0
        bra     h_found
:       shorta0
h_fnext:
        iny
        iny
        iny
        iny
        bra     h_find
h_found:
        longa
        lda     AW_TOP
        bne     :+
        shorta0
        jmp     h_nobod
:       shorta0
        ; the budget is this character's at this boost: go on with the count,
        ; OT6_HALO_STEP groups of four sprites this frame.  a new one (another
        ; character or boost, or a body that has moved up or down onto other
        ; lines) is counted whole at once.
        lda     AW_LEVEL
        asl     a
        asl     a
        asl     a
        ora     AW_SLOT2                ; level << 3 | slot * 2: never 0
        cmp     OT6_HALO_SLOT
        bne     :+
        ldy     AW_TOP
        lda     $0301,y
        cmp     OT6_HALO_Y
        beq     h_mine
        lda     OT6_HALO_SLOT
:       sta     OT6_HALO_SLOT
        ldy     AW_TOP
        lda     $0301,y
        sta     OT6_HALO_Y
        stz     OT6_HALO_AT
        stz     OT6_HALO_AT+1
        lda     #$21                    ; (32 groups, and one for the end)
        bra     h_count
h_mine:
h_haloStep:                             ; (mutant_rom.py's seam: +1 the step)
        lda     #OT6_HALO_STEP
h_count:
        sta     $3f
        ldy     OT6_HALO_AT
        beq     h_begin
        lda     $71                     ; a sprite gone since the last step has
        cmp     AW_SEEN                 ;   moved those after it down: some past
        bne     :+                      ;   the step would never be counted, so
        jmp     h_step
:       sta     AW_SEEN
h_haloRun:                              ; (mutant_rom.py's seam: the bcc gone)
        bcc     h_begin                 ;   begin again (the last count stands)
        jmp     h_step
h_begin:
        lda     $71                     ; the frame's sprites but for numerals,
        sec                             ;   two each
        sbc     OT6_NUMN
        sec
        sbc     OT6_NUMN
        sta     OT6_HALO_NEW
        longa
        ldy     AW_TOP
        lda     $0301,y                 ; the window: the top half's copies'
        and     #$00ff                  ;   first row (y - 2) ...
        sec
        sbc     #$0002
        bcs     :+
        lda     #$0000
:       sta     AW_WLO
        lda     $0301,y                 ; ... to the bottom's last (y + 16),
        and     #$00ff                  ;   or the top's (y + 15) without one
        clc
        adc     #$0010
        ldx     AW_BOT
        beq     :+
        lda     $0301,x
        and     #$00ff
        clc
        adc     #$0011
:       cmp     #$0097                  ; from the floor down: not ours
        bcc     :+
        lda     #$0097
:       sta     AW_WHI                  ; (the line past the window)
        ; the band histogram: every sprite touching the window, its slivers
        ; into the 16-line bands it touches.  Entries 0 to the frame's end,
        ; then the fixed 112-127, four a step (one high-table byte); those
        ; between are ClearSpriteData's ($e0: off screen).
        shorta0
        ldx     #OT6_AURABANDS+2
:       stz     AW_HIST,x
        dex
        bpl     :-
        stz     AW_HIDX+1
        stz     AW_HIDX
        lda     $71
        sta     AW_SEEN
        ldy     #$0000
h_step: lda     OT6_NUMN                ; a numeral up?
        beq     :+
        jmp     h_numstep
:       ot6_halo_groups 0, h_draw
h_grant:
        longa                           ; every sprite counted: the room
        ldy     AW_TOP                  ; the top half: rows y - 2 .. y + 15
        lda     $0301,y
        and     #$00ff
        sec
        sbc     #$0002
        bcs     :+
        lda     #$0000
:       sta     AW_LO
        clc
        adc     #$0011
        sta     AW_HI
        ldx     AW_LEVEL
        lda     f:Ot6HaloTopN-1,x
        jsr     Ot6HaloRoom
        sta     OT6_HALO_TOP            ; (and OT6_HALO_BOT, set next)
        lda     #$0000
        ldy     AW_BOT                  ; the bottom half: rows y .. y + 16
        beq     :+
        lda     $0301,y
        and     #$00ff
        sta     AW_LO
        clc
        adc     #$0010
        sta     AW_HI
        ldx     AW_LEVEL
        lda     f:Ot6HaloBotN-1,x
        jsr     Ot6HaloRoom
:       shorta
        sta     OT6_HALO_BOT
        lda     OT6_HALO_NEW
        sta     OT6_HALO_END
        stz     OT6_HALO_AT             ; and the next count starts over
        stz     OT6_HALO_AT+1
h_draw: shorta0
        lda     OT6_NUMN
        beq     :+
        jmp     h_numdraw
:       lda     $71
        ot6_halo_gained
        ldx     AW_LEVEL
        lda     f:Ot6HaloTopN-1,x       ; the copies wanted,
        sta     AW_NMAX
        lda     OT6_HALO_TOP            ;   and the room
        ldx     #$0000                  ; the top half's run
        ldy     AW_TOP
        jsr     Ot6HaloHalf
        ldy     AW_BOT
        beq     h_out
        ldx     AW_LEVEL
        lda     f:Ot6HaloBotN-1,x
        sta     AW_NMAX
        lda     OT6_HALO_BOT
        ldx     #OT6_HALOBOT
        jsr     Ot6HaloHalf
h_out:  shorta0
        ply
        plx
        rts

        ; the same count and the same halo on a frame with numerals up.  Their
        ; sprites, two each, are not counted; first what each half gives way by
        ; for them (their rows are the next half's temporaries: read here)
h_numstep:
        phy
        ldy     AW_TOP                  ; the top half: rows y - 2 .. y + 15
        lda     $0301,y
        clc
        adc     #31
        ldx     #31+17+1
        jsr     Ot6HaloGive
        sta     AW_GIVET
        ldy     AW_BOT                  ; the bottom: y .. y + 16
        beq     :+
        lda     $0301,y
        clc
        adc     #32
        ldx     #32+15+1
        jsr     Ot6HaloGive
        sta     AW_GIVEB
:       ply
        ot6_halo_groups 1, h_numdraw
h_numdraw:
        lda     $71
        sec
        sbc     OT6_NUMN
        sec
        sbc     OT6_NUMN
        stz     OT6_NUMN                ; the next frame notes its own
        ot6_halo_gained
        ldx     AW_LEVEL
        lda     f:Ot6HaloTopN-1,x
        sta     AW_NMAX
h_haloGone:                             ; (mutant_rom.py's seam: lda #0, nop)
        lda     OT6_HALO_TOP            ; the room, less what it gives way by
        sec
        sbc     AW_GIVET
        bcs     :+
        lda     #$00
:       ldx     #$0000
        ldy     AW_TOP
        jsr     Ot6HaloHalf
        ldy     AW_BOT
        bne     :+
        jmp     h_out
:
        ldx     AW_LEVEL
        lda     f:Ot6HaloBotN-1,x
        sta     AW_NMAX
        lda     OT6_HALO_BOT
        sec
        sbc     AW_GIVEB
        bcs     :+
        lda     #$00
:       ldx     #OT6_HALOBOT
        jsr     Ot6HaloHalf
        jmp     h_out
.endproc

; the copies a half gives way by for the frame's numerals (OT6_NUMROWS).
;
; A numeral that rests on row r is two sprites side by side, four slivers, two
; copies' room, and its bounce covers rows r - 16 .. r + 15.  So it may come onto
; the half's rows while the half's first-row term less r (e, below) is under the
; bound; and as 32 rows are more than a half's 18, one that does covers the
; half's first row (e 32 on), its last (e to 15), or both (to 31).  Two that each
; cover one end, and whose bounces do not meet between (e 32 or more apart), are
; never on one line: the damage numerals of a party hit at once stand 18 rows
; apart, and three of the four reach a character's head in their bounces, no
; more than two of them a line.
;
; in: a8 (b = 0)/i16, db=$7e, a = the half's y + 31 (top) or + 32 (bottom), x =
; the bound: one past the highest e, y + 15 or y + 16 being the half's last row.
; out: a = the copies.  clobbers x, $36-$3d.
.proc Ot6HaloGive
        .a8
        .i16
        sta     $36
        stx     $37                     ; (and $38: 0)
        ldx     OT6_NUMN
        dex
        bne     @many
        sec                             ; one, nearly always: its e
        sbc     OT6_NUMROWS
        cmp     $37
        lda     #$00
        bcs     :+
        lda     #$02
:       rts
@many:  stz     $39                     ; the ones on its first rows,
        stz     $3a                     ;   on its last,
        stz     $3b                     ;   on all of them
        stz     $3d                     ; the highest e of the last rows'
        lda     #$ff
        sta     $3c                     ;   and the lowest of the first rows'
        ldx     OT6_NUMN
@num:   lda     $36
        sec
        sbc     OT6_NUMROWS-1,x         ; e
        cmp     $37
        bcs     @next                   ; not this half's
        cmp     #32
        bcs     @first
        cmp     #16
        bcs     @both
        inc     $3a
        cmp     $3d
        bcc     @next
        sta     $3d
        bra     @next
@both:  inc     $3b
        bra     @next
@first: inc     $39
        cmp     $3c
        bcs     @next
        sta     $3c
@next:  dex
        bne     @num
        lda     $39
        beq     @sum
        lda     $3a
        beq     @sum
        lda     $3c
        sec
        sbc     $3d
        cmp     #32
        bcc     @sum                    ; they may meet
        lda     $39                     ; they cannot: the more of the two
        cmp     $3a
        bcs     @add
        lda     $3a
        bra     @add
@sum:   lda     $39
        clc
        adc     $3a
@add:   clc
        adc     $3b
        asl     a                       ; two copies each
        rts
.endproc

; is a sprite a damage numeral's?  a = the tile of one in palette 4 or 5 from
; the first name table (so is a character's body, and its copies).  Numerals
; are drawn from tiles $c0-$cf, or on five targets or more at once $60-$6f,
; $80-$8f and $a0-$a7 (btlgfx _c2e394, _c2e398).  Asked only while one is up.
; out: carry set: yes.
; a8.  clobbers a.
.proc Ot6HaloIsNum
        .a8
        cmp     #$60
        bcc     @rts                    ; (clear: no)
        cmp     #$d0
        bcs     @no
        and     #$10
        bne     @no
        sec
@rts:   rts
@no:    clc
        rts
.endproc

; band of a line (16 lines a band), for every y
Ot6Band16:
        .repeat 256, I
        .byte   I >> 4
        .endrepeat

; the room one half has: rows AW_LO..AW_HI (inclusive) are those its copies
; cover, a (low byte) the copies it wants.  Out: a = the copies the fullest
; band those rows touch has room for (2 slivers each, 34 a line; 0-17), and
; the slivers of those it will take added to the bands, for the other half.
; a16/i16.  clobbers x.
.proc Ot6HaloRoom
        .a16
        .i16
        and     #$00ff
        sta     AW_NMAX
        lda     AW_LO                   ; bands: 16 lines each
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     AW_B0
        lda     AW_HI
        cmp     #$0097                  ; from the floor down: not ours
        bcc     :+
        lda     #$0096
:       lsr     a
        lsr     a
        lsr     a
        lsr     a
        cmp     #OT6_AURABANDS
        bcc     :+
        lda     #OT6_AURABANDS-1
:       sta     AW_B1
        stz     AW_SUM                  ; the fullest band
        ldx     AW_B0
:       lda     AW_HIST,x
        and     #$00ff
        cmp     AW_SUM
        bcc     :+
        sta     AW_SUM
:       cpx     AW_B1
        inx
        bcc     :--
        lda     #34                     ; 2n <= 34 - fullest
        sec
        sbc     AW_SUM
        bcs     :+
        lda     #$0000
:       lsr     a
        pha                             ; the room
        cmp     AW_NMAX
        bcc     :+
        lda     AW_NMAX
:       asl     a                       ; the copies' slivers
        sta     AW_SUM
        ldx     AW_B0
:       lda     AW_HIST,x               ; (a byte count: the add never
        clc                             ;   carries into the next band's)
        adc     AW_SUM
        sta     AW_HIST,x
        cpx     AW_B1
        inx
        bcc     :-
        pla
        rts
.endproc

; one half drawn: y = its entry * 4, a = its room, AW_NMAX (byte) the copies
; it wants, x = 0 for the top half or OT6_HALOBOT, $3f the sprites gained
; since the count.  The copies of the OAM entry at y are appended at $71
; onward, stopping short of entry 112.
;
; Characters are small (16x16) sprites well inside the screen, so the high
; table (x bit 8, size) is all zeroes for them and for their copies, and
; ClearSpriteData leaves it that way for entries 4-111: the copies need no
; high-table writes.  An entry that is large, has x bit 8 set or sits within
; three pixels of either edge (where a pixel's shift could wrap x) gets no
; copies rather than a slower path.  With x in 3..252 and y below $97, a
; copy's position is one 16-bit add of (dy << 8) + dx to (y << 8) | x.  The
; copies are written straight (ot6_halo_copy, jumped into at the count).
;
; a8 (b = 0)/i16, db=$7e.  clobbers a, x, y.
.macro ot6_halo_copy N, OFS
        lda     AW_XY
        clc
        adc     #OFS
        sta     $0300+4*N,y             ; x, y
        lda     AW_TA
        sta     $0302+4*N,y             ; tile, attr
.endmacro

.proc Ot6HaloHalf
        .a8
        .i16
        sec
        sbc     $3f
        bcc     @none
        beq     @none
        cmp     AW_NMAX
        bcc     :+
        lda     AW_NMAX
:       sta     AW_NMAX                 ; the copies to draw, 1-6,
        lda     #112                    ;   as far as entry 111 (112 on are
        sec                             ;   not ours to fill)
        sbc     $71
        bcc     @none
        beq     @none
        cmp     AW_NMAX
        bcs     :+
        sta     AW_NMAX
:       stx     AW_X
        longa
        tya
        lsr     a
        lsr     a
        pha                             ; entry index
        lsr     a
        lsr     a
        tax
        lda     $0500,x                 ; its high-table byte
        sta     AW_HB
        pla
        and     #$0003
        tax
        lda     f:Ot6HiX,x              ; x bit 8 | size: both must be clear
        and     AW_HB
        and     #$00ff
        bne     @wide                   ; large or x >= 256: no halo
        lda     $0300,y                 ; (y << 8) | x
        sta     AW_XY
        and     #$00ff
        cmp     #$0003
        bcc     @wide                   ; at an edge: no halo
        cmp     #$00fd
        bcs     @wide
        lda     $0302,y
        sta     AW_TA                   ; tile | attr: copied as they are
        lda     AW_NMAX
        and     #$00ff
        asl     a
        clc
        adc     AW_X
        tax                             ; the run, and how much of it
        lda     $71
        and     #$00ff
        asl     a
        asl     a
        tay                             ; the first destination * 4
        jmp     (.loword(Ot6HaloRunTbl)-2,x)
@wide:  shorta0
@none:  rts
.endproc

; a level uses the first n of its half's run, in OAM order.  The top half's
; move up only, the bottom half's down only (see the block comment).
        .a16
        .i16
Ot6HaloTop6:
        ot6_halo_copy 5, $ff01          ; up-right
Ot6HaloTop5:
        ot6_halo_copy 4, $feff          ; up-left
Ot6HaloTop4:
        ot6_halo_copy 3, $fe00          ; two up
Ot6HaloTop3:
        ot6_halo_copy 2, $ff00          ; up
Ot6HaloTop2:
        ot6_halo_copy 1, $0001          ; right
Ot6HaloTop1:
        ot6_halo_copy 0, $ffff          ; left
Ot6HaloRunEnd:
        shorta0
        lda     AW_NMAX
        clc
        adc     $71
        sta     $71                     ; the next free entry
        rts
        .a16
Ot6HaloBot3:
        ot6_halo_copy 2, $0100          ; down
Ot6HaloBot2:
        ot6_halo_copy 1, $0001          ; right
Ot6HaloBot1:
        ot6_halo_copy 0, $ffff          ; left
        bra     Ot6HaloRunEnd
        .a8

Ot6HaloRunTbl:
        .addr   Ot6HaloTop1, Ot6HaloTop2, Ot6HaloTop3, Ot6HaloTop4, Ot6HaloTop5, Ot6HaloTop6
OT6_HALOBOT = * - Ot6HaloRunTbl
        .addr   Ot6HaloBot1, Ot6HaloBot2, Ot6HaloBot3

; copies a half at 1/2/3 BP (before the budget)
Ot6HaloTopN:
        .byte   2, 3, 6
Ot6HaloBotN:
        .byte   2, 3, 3

; x-bit-8 and size bits for an entry's position within its high-table byte
Ot6HiX:
        .byte   $03, $0c, $30, $c0

; intensity over the 8-step pulse: a triangle
Ot6AuraTri:
        .byte   0, 1, 2, 3, 4, 3, 2, 1

; body brightening (added to red and green, half to blue), by level and
; intensity 0-4
Ot6AuraAdd:
        .byte   0, 0, 0, 0, 0           ; 1 BP
        .byte   0, 0, 0, 1, 1           ; 2 BP
        .byte   0, 1, 1, 2, 3           ; 3 BP

; outline colour (BGR555), by level and intensity 0-4; (r,g,b) in comments
Ot6AuraOutline:
        .word   $0c63, $04c9, $0550, $01d6, $025c ; 1 BP 3,3,3 9,6,1 16,10,1 22,14,0 28,18,0
        .word   $0194, $05f7, $0a7a, $0efd, $135f ; 2 BP 20,12,0 23,15,1 26,19,2 29,23,3 31,26,4
        .word   $029f, $0eff, $173f, $239f, $2bdf ; 3 BP 31,20,0 31,23,3 31,25,5 31,28,8 31,30,10
