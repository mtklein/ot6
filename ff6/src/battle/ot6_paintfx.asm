; ------------------------------------------------------------------------------
; The painter's effects on an ally
;
; Relm's rows play Sketch's command animation ($0d).  On a monster (Still
; Life, Underpainting) that is right: her canvas shows the body painted.  On
; an ally it has no subject, and after #586 the player watched about three
; seconds of nothing (owner, 2026-12-06: "a 3 second pause with nothing
; happening will feel like a bug").  A row on an ally has its own short effect
; instead:
;   1. the brush: the stroke of Sketch's own script, without the canvas and
;      without its step forward: her allies are beside her;
;   2. the wash: the ally's sprite is drawn in the animation's palette (sprite
;      palette 3) while that holds a paint colour, shaded as the characters'
;      palettes are (Ot6WashPal).  The ally's own palette is never written, so
;      there is nothing to put back but the sprite's palette number;
;   3. the star: the X-Potion's, in the skill's colours.  What the skill did
;      (the arrow and the glow of Makeup and Masterpiece, held back since
;      #580) shows as it appears.  Gesture is the brush and two flashes.
; A row that touched nobody (its target fell, or the MP ran short) is the
; brush alone.
;
; It is short because it loads little and touches no background.  Vanilla's
; loader (InitAnimProp, InitAnim, _c1b085) unpacks four rows of tiles for each
; animation and clears both animation layers around it: with five Slurms, 29
; frames before the brush and 38 between it and a star.  Here both sets go into
; one load, three rows, and the layers, and so the shield lines, are left as
; they are (Ot6AnimScroll).
; ------------------------------------------------------------------------------

.segment "ot6_code"

OT6_PAINTFX_TYPE  = $7f         ; w7e627d, the animation's type: ours (no type
                                ;   the engine tests for)
OT6_PAINT_THREADS = 4           ; threads on each ally
OT6_PAINTCLOCK    = $74ce+$0530+12      ; two bytes of the clock thread's own
                                ;   (wAnimThread, the second esper thread): the
                                ;   effect's frame, and $98 at its first
OT6_PAINTHOLD     = OT6_PAINTCLOCK+2    ; and a third: the frame the clock waits
                                ;   at, or 0

; The scripts its threads run, in vanilla's animation script language.  Frames
; $00-$03 are the X-Potion's star, small to large, $08-$0d Sketch's brush
; (Ot6PaintLoad), and $1f the blank one.  The commands used: $83: move; $c9 n: a
; sound; $81: the attacker's pose; $fa: jump; $80 $3b and $80 $3c: the target
; into the animation's palette and back into its own.  $c7 $12-$17 are ours
; (Ot6EventAnimCmd).
;
; Their time is the screen's.  Vanilla's scripts count passes of the battle
; loop, which a full field takes two or three frames over, so an effect there
; would last twice as long and its threads would drift apart.  Here every step
; names the frame it lasts until, counted from the effect's first, and every
; thread reads one clock, set once a pass (Ot6PaintClock).
.macro paint_wash c                     ; the animation palette = a wash
        .byte   $c7, $12, c
.endmacro
.macro paint_glint p                    ; the animation palette = an AttackPal
        .byte   $c7, $13, p
.endmacro
.macro paint_lands                      ; what the skill did shows
        .byte   $c7, $14
.endmacro
.macro paint_show t, f                  ; sprite frame f until frame t
        .local  again
again:  .byte   $c7, $16, t, f, $fa
        .word   .loword(again)
.endmacro
.macro paint_star t                     ; the star, out and back, from t
        paint_show t, $1f
        paint_show t+2, $00
        paint_show t+4, $01
        paint_show t+6, $02
        paint_show t+10, $03
        paint_show t+12, $02
        paint_show t+14, $01
        paint_show t+16, $00
        .byte   $ff
.endmacro
.macro paint_hold t                     ; the clock stands at t + 1, if it gets
        .byte   $c7, $17, t+1           ;   there, until the gleam at t has its
.endmacro                               ;   palette.  Each wash asks at its start:
                                        ;   a pass of three frames can take the
                                        ;   clock from t - 1 to t + 2, past the
                                        ;   star's first frame, before the gleam
                                        ;   has run
.macro paint_gleam t, p                 ; the ally's own colours from t, the
        .byte   $80, $3c                ;   skill landing with the star two
                                        ;   passes on: the ally is drawn in
        .byte   $1f, $1f                ;   them by the second, and only then is
        paint_glint p                   ;   the palette free for the star's (a
                                        ;   pass can take three frames, and the
                                        ;   ally wore the star's for two).  The
                                        ;   clock waits for it: the stars went
                                        ;   by the frame, and came out of a slow
                                        ;   pass in the wash's colours
        .byte   $c9, $7d
        paint_lands
        paint_show t+4, $1f
        .byte   $ff
.endmacro

; the stroke, 12 frames, and the wash follows it
Ot6PaintBrush:
        .byte   $85, $c9, $61, $83, $33, $83, $71, $83, $c6
        paint_show 2, $08
        paint_show 4, $0a
        paint_show 6, $0b
        .byte   $83, $28
        paint_show 8, $0c
        paint_show 10, $0d
        paint_show 12, $0e
        .byte   $81, $00, $00
        paint_show 13, $1f
        .byte   $ff

; the last thread of every pass (command $c7 $15 sets the clock, and steps over
; the jump once no other thread is left)
Ot6PaintClock:
        .byte   $c7, $15, $1f, $fa
        .word   .loword(Ot6PaintClock)
        .byte   $ff

; Makeup: rose, gold and sky over the ally, then two stars
Ot6PaintWashMakeup:
        paint_show 12, $1f
        paint_hold 24
        paint_wash 8
        .byte   $80, $3b
        paint_show 16, $1f
        paint_wash 2
        paint_show 20, $1f
        paint_wash 1
        paint_show 24, $1f
        paint_gleam 24, $bb
; Tint: the colour chosen, twice
Ot6PaintWashTint:
        paint_show 12, $1f
        paint_hold 24
        paint_wash $ff
        .byte   $80, $3b
        paint_show 16, $1f
        .byte   $80, $3c
        paint_show 18, $1f
        .byte   $80, $3b
        paint_show 24, $1f
        paint_gleam 24, $ff
Ot6PaintStarA:
        .byte   $83, $a7
        paint_star 26
Ot6PaintStarB:
        .byte   $83, $47
        paint_star 30
; Varnish: one white flash, and one star that runs up the ally
Ot6PaintWashVarnish:
        paint_show 12, $1f
        paint_hold 18
        paint_wash 5
        .byte   $80, $3b
        paint_show 18, $1f
        paint_gleam 18, $52
Ot6PaintShine:
        .byte   $83, $0b
        paint_show 20, $1f
        paint_show 22, $00
        .byte   $83, $e3
        paint_show 24, $01
        .byte   $83, $e3
        paint_show 26, $02
        .byte   $83, $e3
        paint_show 28, $03
        .byte   $83, $e3
        paint_show 30, $03
        .byte   $83, $e3
        paint_show 32, $02
        .byte   $83, $e3
        paint_show 34, $01
        .byte   $83, $e3
        paint_show 36, $00
        .byte   $ff
; Gesture: two quick flashes of gold, and it lands with the first
Ot6PaintWashGesture:
        paint_show 12, $1f
        .byte   $c9, $7d
        paint_wash 2
        .byte   $80, $3b
        paint_lands
        paint_show 16, $1f
        .byte   $80, $3c
        paint_show 20, $1f
        .byte   $80, $3b
        paint_show 24, $1f
        .byte   $80, $3c
        paint_show 26, $1f
        .byte   $ff
; Masterpiece: four colours, then three gold stars
Ot6PaintWashMaster:
        paint_show 12, $1f
        paint_hold 28
        paint_wash 8
        .byte   $80, $3b
        paint_show 16, $1f
        paint_wash 2
        paint_show 20, $1f
        paint_wash 3
        paint_show 24, $1f
        paint_wash 1
        paint_show 28, $1f
        paint_gleam 28, $df
Ot6PaintStarC:
        .byte   $83, $a7
        paint_star 30
Ot6PaintStarD:
        .byte   $83, $47
        paint_star 34
Ot6PaintStarE:
        .byte   $83, $e7
        paint_star 38

; Each row's threads on an ally, $e9-$ef and then the colours.  (Tint never
; queues its own id; Still Life and Underpainting reach here only when they
; touched nobody, and then no ally has a thread.)  $0000 = no thread.
.macro paintfx s1, s2, s3, s4
        .word   .loword(s1), .loword(s2), .loword(s3), .loword(s4)
.endmacro
Ot6PaintFxTbl:
        paintfx Ot6PaintWashMakeup, Ot6PaintStarA, Ot6PaintStarB, 0             ; $e9 Makeup
        paintfx Ot6PaintWashTint, Ot6PaintStarA, Ot6PaintStarB, 0               ; $ea
        paintfx Ot6PaintWashVarnish, Ot6PaintShine, 0, 0                        ; $eb Varnish
        paintfx Ot6PaintWashGesture, 0, 0, 0                                    ; $ec
        paintfx Ot6PaintWashGesture, 0, 0, 0                                    ; $ed
        paintfx Ot6PaintWashGesture, 0, 0, 0                                    ; $ee Gesture
        paintfx Ot6PaintWashMaster, Ot6PaintStarC, Ot6PaintStarD, Ot6PaintStarE ; $ef Masterpiece
        paintfx Ot6PaintWashTint, Ot6PaintStarA, Ot6PaintStarB, 0               ; $f0-$f7 Tint

; the star's palette (AttackPal) by Tint's colour
Ot6TintGlintTbl:
        .byte   $c0, $d0, $e5, $c3, $b9, $be, $c6, $d1

; The washes: the paint colour (r, g, b, 0-31) at each palette entry's own
; brightness, the mean of the characters' five palettes (BattleCharPal), so
; the sprite keeps its shading: 0-15 dark to full, 16-31 on toward white.
.macro wash_entry r, g, b, l
        .if     l < 16
        .word   (r * l / 16) | ((g * l / 16) << 5) | ((b * l / 16) << 10)
        .else
        .word   (r + (31 - r) * (l - 16) / 15) | ((g + (31 - g) * (l - 16) / 15) << 5) | ((b + (31 - b) * (l - 16) / 15) << 10)
        .endif
.endmacro
.macro wash_pal r, g, b
        wash_entry r, g, b, 0
        wash_entry r, g, b, 3
        wash_entry r, g, b, 31
        wash_entry r, g, b, 5
        wash_entry r, g, b, 24
        wash_entry r, g, b, 13
        wash_entry r, g, b, 26
        wash_entry r, g, b, 18
        wash_entry r, g, b, 19
        wash_entry r, g, b, 11
        wash_entry r, g, b, 15
        wash_entry r, g, b, 13
        wash_entry r, g, b, 11
        wash_entry r, g, b, 18
        wash_entry r, g, b, 14
        wash_entry r, g, b, 21
.endmacro
Ot6WashPal:
        wash_pal 31,  8,  2             ; 0 fire: red
        wash_pal 10, 20, 31             ; 1 ice: pale blue
        wash_pal 31, 27,  3             ; 2 bolt: yellow
        wash_pal  6, 25,  5             ; 3 poison: green
        wash_pal 16, 28, 23             ; 4 wind: pale green
        wash_pal 29, 29, 31             ; 5 pearl: white
        wash_pal 20, 13,  5             ; 6 earth: brown
        wash_pal  3,  9, 29             ; 7 water: deep blue
        wash_pal 31, 10, 19             ; 8 rose

; ------------------------------------------------------------------------------

; [ CmdAnim_0d in bank F0: Sketch's canvas, or a painter row on an ally ]
; Reached by jml from CmdAnim_0d, whose jsr (CmdAnimTbl,x) return address is
; on the stack: it leaves by jml to an rts in bank C1.  ($76) is the script
; command: the row, and its subject (Ot6PaintSubject: bit 7 = the allies
; touched).  a8/i16, db=$7e.
.proc Ot6PaintAnim
        .a8
        .i16
        ldy     #$0002
        lda     ($76),y
        jsl     Ot6PaintIsNew
        bcc     @canvas
        iny
        lda     ($76),y
@allyrow:                       ; (mutant_rom.py's seam: the branch)
        bmi     @ally
@canvas:
        inc     $ecbb           ; vanilla's CmdAnim_0d
        jsr_c1  InitCmdAnim
        lda     #$25
        jsr_c1  _c1b890
        jml     f:_c1b86b

@ally:  and     #$0f
        longa
        and     #$00ff
        tax                     ; the allies painted
        phx                     ; [1,s] the allies
        shorta0
        jsr_c1  InitCmdAnim
        jsr     Ot6PaintPose    ; the brush arm up while the tiles load
        jsr     Ot6PaintLoad
        jsr     Ot6PaintThreads
        jsr_c1  ExecAnimScript
        jsr_c1  _c1ab43         ; one thread a character again
        jsr_c1  _c1ab8b         ; and her pose is hers
        plx
        jml     f:GfxCmd_00     ; an rts in bank C1 (she never stepped
                                ;   forward, so nothing steps her back)
.endproc

; [ the attacker in the pose of Sketch's stroke ]
; as the animation command $81, $04, $06.  a8/i16, db=$7e.
.proc Ot6PaintPose
        .a8
        .i16
        longa
        ldy     #$0001
        lda     ($78),y
        and     #$0003
        tax                     ; the attacker's slot
        asl
        asl
        asl
        asl
        asl
        tay
        shorta0
        txa
        sta     $7bad           ; w7e7bad: its pose is to be drawn
        lda     $7b10,x         ; w7e7b10: the way it faces
        and     #$01
        asl
        adc     #$04
        sta     $61c1,y
        rts
.endproc

; [ the brush and the star, in one load ]
; Sprite tiles $2400: two rows of the X-Potion's (the star in four sizes,
; frames 0-3); $2800: the first row of Sketch's (the brush, frames 8-14).
; The rest is InitAnimProp's own order (btlgfx), less the backgrounds' part and
; the shared frames (reflect, a block) no thread here shows.
; a8/i16, db=$7e.
.proc Ot6PaintLoad
        .a8
        .i16
        lda     #OT6_PAINTFX_TYPE
        sta     $627d           ; the animation's type
        stz     $6280           ; every ally at once
        ldx     #$01fd
        jsr_c1  LoadAnimGfxProp
        ldx     #$0040
        ldy     #$2400
        jsr     @tiles
        jsr_c1  InitSpriteAnimFrames
        ldx     #$0072
        jsr_c1  LoadAnimGfxProp
        ldx     #$0020
        ldy     #$2800
        jsr     @tiles
        lda     #^AttackAnimFrames
        sta     $12
        ldx     #$ce3f+8*84     ; w7ece3f: 84 bytes a frame
        stx     $14
        ldx     #$d8bf+8*84     ; w7ed8bf: the same, flipped
        stx     $1c
        jsr_c1  LoadSpriteAnimFrames
        jsr_c1  _c19917         ; the attack's name goes
        shorta0
        jsr_c1  LoadSpriteAnimPal       ; Sketch's, AttackPal 0
        rts

; x = 8x8 tiles, y = the vram address; the record is LoadAnimGfxProp's
@tiles: stx     $16
        sty     $1a
        ldx     $7aea
        stx     $10
        lda     $11
        jsr_c1  LoadAnimGfx3bpp
        rts
.endproc

; [ the effect's threads: the brush, and the row's on every ally painted ]
; As InitAnim makes them (btlgfx): CreateThread takes the place and the facing
; from the attacker, the target and the script's header, and then the thread is
; put on ours.  The brush is the first esper thread, which no character owns,
; so a painter who tints herself keeps hers.
; [3,s] the allies painted (----4321).  a8/i16, db=$7e.
.proc Ot6PaintThreads
        .a8
        .i16
        jsr_c1  GetAttackerID
        sta     $6140           ; w7e6140: the attacker
        ldx     #$ffff
        stx     $607e           ; w7e607e: no one it misses
        stz     $62b0           ; w7e62b0: the brush in front
        lda     $10
        sta     $613f           ; w7e613f: the brush is at its owner
        ldx     #$0520
        ldy     #$0072
        jsr     @make
        lda     #$80            ; its tiles' row
        sta     $6a37,x
        ldy     #.loword(Ot6PaintBrush)
        jsr     @script
        ldx     #$0530          ; the second esper thread: the clock
        ldy     #$0072
        jsr     @make
        stz     OT6_PAINTCLOCK
        stz     OT6_PAINTHOLD
        lda     $98             ; the battle's count of frames
        sta     OT6_PAINTCLOCK+1
        ldy     #.loword(Ot6PaintClock)
        jsr     @script
        lda     #OT6_PAINT_THREADS
        sta     $7b0f           ; w7e7b0f: threads drawn for a character

        ldy     #$0002
        lda     ($76),y         ; the row
        sec
        sbc     #OT6_PAINT_PORTRAIT
        cmp     #OT6_PAINT_COLOUR-OT6_PAINT_PORTRAIT
        bcc     :+
        lda     #OT6_PAINT_COLOUR-OT6_PAINT_PORTRAIT
:       asl
        asl
        asl
        longa
        and     #$00ff
        tax                     ; its scripts
        shorta0
        lda     $03,s
        pha                     ; [1,s] the allies left
        stz     $613f
        ldy     #$0000          ; the ally's first thread
@ally:  lda     $01,s
        lsr
        sta     $01,s
        bcc     @next
        phx
        phy
        lda     #OT6_PAINT_THREADS
        pha                     ; [1,s] threads left, [2,s] y, [4,s] x
@thread:
        longa
        lda     f:Ot6PaintFxTbl,x
        beq     @none
        phx                     ; [1,s] the script's entry, [3,s] threads left
        pha                     ; [1,s] the script
        tyx
        phy
        shorta0
        ldy     #$01fd
        jsr     @make
        ply
        longa
        pla
        phy
        tay
        shorta0
        jsr     @script
        ply
        plx
        longa
@none:  tya
        clc
        adc     #$0010
        tay
        inx
        inx
        shorta0
        lda     $01,s
        dec
        sta     $01,s
        bne     @thread
        pla
        ply
        plx
@next:  longa
        tya
        clc
        adc     #$0080
        tay
        shorta0
        inc     $613f
        lda     $613f
        cmp     #$04
        bcc     @ally
        pla
        rts

; a thread at x with the header of vanilla's script y, run on every
; pass.  out: x = the thread.  a8/i16.
@make:  sty     $24
        ldy     #$0202
        sty     $22             ; a frame is 2 x 2
        lda     #$01
        sta     $1c
        jsr_c1  CreateThread
        ldx     $7af6           ; w7e7af6: the thread
        lda     #$01
        sta     $6a34,x         ; read on every pass
        sta     $6a35,x         ; from the first
        rts

; the thread x runs the script y.  a8/i16.
@script:
        longa
        tya
        sta     $6a31,x
        shorta0
        lda     #^Ot6PaintBrush
        sta     $6a33,x
        rts
.endproc

; [ where an animation leaves the two layers' scroll ]
; jsl from ExecAnimScript's end for `ldx #$0100 / stx w7e43f5`; x goes on into
; bg1's and bg3's scroll.  $0100 puts the animation's map off the screen until
; _c1b085 sets the layers back; the painter's effect has no map and left them
; at rest (0), so there they stay, the shield lines on bg3 with them.
; a8/i16, db=$7e.
.proc Ot6AnimScroll
        .a8
        .i16
        lda     $627d
        cmp     #OT6_PAINTFX_TYPE
        beq     :+
        ldx     #$0100
        stx     $43f5           ; w7e43f5
        lda     #$00
        rtl
:       stz     $627d
        ldx     #$0000
        lda     #$00
        rtl
.endproc

; [ the skill lands, as its star appears: what #580 held back shows ]
; a8/i16, db=$7e.  clobbers a.
.proc Ot6PaintLands
        .a8
        .i16
        jmp     Ot6PipPending
.endproc

; [ animation command $c7: the battle events' commands, and five of ours ]
; jsl from AnimCmd_c7 for `jsl ExecEventAnimCmd`.  [$5b] = the command, its
; parameter after it; the caller steps $5b past the last byte read here.
;   $12 c  the wash: sprite palette 3 = Ot6WashPal's c ($ff: Tint's colour)
;   $13 p  the star: sprite palette 3 = AttackPal p ($ff: Tint's)
;   $14    the skill lands: what #580 held back shows
;   $15    sets the clock (Ot6PaintClock); alone, it steps over the 4 bytes
;          after it
;   $16 t  the frame after it is shown and the jump after that taken until the
;          clock reads t, then both are stepped over (paint_show)
;   $17 t  the clock goes no further than t until the next $13, and reads t + 1
;          there
; a8/i16, db=$7e.  out: x = the thread.
.proc Ot6EventAnimCmd
        .a8
        .i16
        lda     [$5b]
        cmp     #$12
        bcs     :+
        jml     f:ExecEventAnimCmd
:       jeq     @wash
        cmp     #$14
        bcc     @glint
        beq     @lands
        cmp     #$15
        beq     @clock
        cmp     #$17
        beq     @hold
        jsr     @param
        cmp     OT6_PAINTCLOCK
        beq     @skip4
        bcs     @near
@skip4: longa
        lda     $5b
        clc
        adc     #$0004
        sta     $5b
        shorta0
        bra     @near
@clock: lda     $98
        sec
        sbc     OT6_PAINTCLOCK+1
        sta     OT6_PAINTCLOCK
        lda     OT6_PAINTHOLD
@held:                          ; (mutant_rom.py's seam: +0 the beq)
        beq     :+
        cmp     OT6_PAINTCLOCK
        bcs     :+
        sta     OT6_PAINTCLOCK
:       lda     $7b14           ; w7e7b14: the threads run this pass, and it
        cmp     #$02            ;   is the last
        bcc     @skip4
        bra     @near
@lands: jsr     Ot6PaintLands
        bra     @near
@hold:  jsr     @param
        sta     OT6_PAINTHOLD
@near:  ldx     $7af6           ; the thread
        rtl

@glint: jsr     @param
        cmp     #$ff
        bne     :+
        jsr     @colour
        tax
        lda     f:Ot6TintGlintTbl,x
:       jsr_c1  LoadSpriteAnimPal
        lda     OT6_PAINTHOLD
        beq     @out
        stz     OT6_PAINTHOLD   ; the clock goes on, the frames it waited left
        inc     a               ;   out
        sta     OT6_PAINTCLOCK
        lda     $98
        sec
        sbc     OT6_PAINTCLOCK+1
        sec
        sbc     OT6_PAINTCLOCK  ; how far on the screen is: 1 or less, and it
        dec     a               ;   did not wait
        bmi     @out
        clc
        adc     OT6_PAINTCLOCK+1
        sta     OT6_PAINTCLOCK+1
        bra     @out

@wash:  jsr     @param
        cmp     #$ff
        bne     :+
        jsr     @colour
:       longa
        asl
        asl
        asl
        asl
        asl
        tax                     ; 32 bytes a wash
        ldy     #$0000
:       lda     f:Ot6WashPal,x
        sta     $7f60,y         ; w7e7e00::_11, the frame's copy
        sta     $7d60,y         ; w7e7c00::_11, the animation's
        inx
        inx
        iny
        iny
        cpy     #$0020
        bcc     :-
        shorta0
@out:   ldx     $7af6           ; the thread
        rtl

; the parameter, $5b past it.  out: A (B = 0)
@param: longa
        inc     $5b
        shorta0
        lda     [$5b]
        rts

; Tint's colour: the row's element.  out: A = 0-7 (B = 0)
@colour:
        ldy     #$0002
        shorta0
        lda     ($76),y
        and     #$07            ; $f0-$f7
        rts
.endproc
