
; +----------------------------------------------------------------------------+
; |                                                                            |
; |                            FINAL FANTASY VI                                |
; |                                                                            |
; +----------------------------------------------------------------------------+
; | file: ctrl.asm                                                             |
; |                                                                            |
; | description: controller routines                                           |
; |                                                                            |
; | created: 9/23/2022                                                         |
; +----------------------------------------------------------------------------+

.segment "menu_code"

; ------------------------------------------------------------------------------

; [ init controller ]

InitCtrl:
@a424:  lda     #$08                    ; set direction button repeat delay (8 frames)
        sta     w0229
        lda     #$03                    ; set button repeat rate (3 frames/repeat)
        sta     w022a
        sta     w0226
        lda     #$20                    ; set a button repeat delay (32 frames)
        sta     w0225
        lda     $1d54                   ; branch if no special button configuration
        and     #$40
        beq     @a441
        jsr     SetCustomBtnMap
        rtl
@a441:  jsr     SetDefaultBtnMap
        rtl

; ------------------------------------------------------------------------------

; [ update controller (battle) ]

UpdateCtrlBattle:
@a445:  lda     $1d54
        bpl     @a458
        clr_a
        lda     w0201
        tax
        lda     $1d4f
        and     f:_c3a53d,x
        bne     @a45d
.if LANG_EN
@a458:  jsr     Ot6CtrlRead1    ; ot6: both pads, whole (the file's end)
        bra     @a462
@a45d:  jsr     Ot6CtrlRead2
        bra     @a462
.else
@a458:  ldx     hSTDCNTRL1L
        bra     @a462
@a45d:  ldx     hSTDCNTRL2L
        bra     @a462
.endif
@a462:  jsr     _c3a483
        jsr     _c3a4bd
        jsr     _c3a4f6
        jmp     _c3a527

; ------------------------------------------------------------------------------

; [ update controller (menu) ]

UpdateCtrlMenu:
.if LANG_EN
@a46e:  jsr     Ot6CtrlRead1
.else
@a46e:  ldx     hSTDCNTRL1L
.endif
        jsr     _c3a483
        jsr     _c3a4bd
        jmp     _c3a527

; ------------------------------------------------------------------------------

; [ update controller (field/world) ]

UpdateCtrlField:
.if LANG_EN
@a47a:  jsr     Ot6CtrlRead1
.else
@a47a:  ldx     hSTDCNTRL1L
.endif
        jsr     _c3a483
        jmp     _c3a527

; ------------------------------------------------------------------------------

; [  ]

joy_getsub:
_c3a483:
@a483:  ldy     $e0                     ; push dp variables
        sty     w0213
        ldy     $e7
        sty     w0215
        ldy     $e9
        sty     w0217
        ldy     $eb
        sty     w0219
        stx     $eb
        longa
        lda     z0c
        and     #$fff0
        sta     $e0
        jsr     _c3a541
        lda     z0c
        not_a
        and     z06
        sta     z08
        ldy     z06
        sty     z0c
.if LANG_EN
        nop8                    ; ot6: z04 is set already, from the same read
.else
        lda     hSTDCNTRL1L
        ora     hSTDCNTRL2L
        sta     z04
.endif
        shorta
        rts

; ------------------------------------------------------------------------------

; [  ]

_c3a4bd:
@a4bd:  longa
        lda     z06
        and     #$fff0
        cmp     $e0
        shorta
        bne     @a4e5
        lda     w0227
        beq     @a4d4
        dec     w0227
        bne     @a4f1
@a4d4:  dec     w0228
        bne     @a4f1
        lda     w022a
        sta     w0228
        ldy     z06
        sty     z0a
        bra     @a4f5
@a4e5:  lda     w0229
        sta     w0227
        lda     w022a
        sta     w0228
@a4f1:  ldy     z08
        sty     z0a
@a4f5:  rts

; ------------------------------------------------------------------------------

; [  ]

_c3a4f6:
@a4f6:  lda     z06
        bit     #$80
        beq     @a517
        lda     w0225
        beq     @a506
        dec     w0225
        bne     @a522
@a506:  dec     w0226
        bne     @a522
        lda     w022a
        sta     w0226
        lda     #$80
        tsb     z0a
        bra     @a526
@a517:  lda     #$20
        sta     w0225
        lda     w022a
        sta     w0226
@a522:  lda     z08
        sta     z0a
@a526:  rts

; ------------------------------------------------------------------------------

; [ pop dp variables used for joypad ]

joy_sub3:
_c3a527:
@a527:  ldy     w0213
        sty     $e0
        ldy     w0215
        sty     $e7
        ldy     w0217
        sty     $e9
        ldy     w0219
        sty     $eb
        clr_a
        rtl

; ------------------------------------------------------------------------------

_c3a53d:
@a53d:  .byte   $01,$02,$04,$08

; ------------------------------------------------------------------------------

; [  ]

_c3a541:
        .a16
@a541:  lda     $eb
        and     #$0f00
        sta     z06
        lda     #$0080
        sta     $e7
        lda     #$8000
        sta     $e9
        ldy     z0
        jsr     _c3a581
        lda     #$0040
        sta     $e7
        lda     #$4000
        sta     $e9
        iny
        jsr     _c3a581
        lda     #$0020
        sta     $e7
        lda     #$0010
        sta     $e9
        iny
        jsr     _c3a581
        lda     #$1000
        sta     $e7
        lda     #$2000
        sta     $e9
        iny
        jmp     _c3a581
        .a8

; ------------------------------------------------------------------------------

; [  ]

_c3a581:
@a581:  lda     $eb
        bit     $e7
        beq     @a59b
        clr_a
        shorta
        lda     $0220,y
        and     #$f0
        longa
        lsr3
        tax
        lda     f:_c3a5b4,x
        tsb     z06
@a59b:  lda     $eb
        bit     $e9
        beq     @a5b3
        clr_a
        shorta
        lda     $0220,y
        and     #$0f
        longa
        asl
        tax
        lda     f:_c3a5b4,x
        tsb     z06
@a5b3:  rts
        .a8

; ------------------------------------------------------------------------------

_c3a5b4:
@a5b4:  .word   $1000,$0080,$8000,$0040,$4000,$0020,$0010,$2000

; ------------------------------------------------------------------------------

; [ set custom button mapping ]

SetCustomBtnMap:
@a5c4:  ldy     $1d50
        sty     w0220
        ldy     $1d52
        sty     w0222
        rts

; ------------------------------------------------------------------------------

; [ set default button mapping ]

SetDefaultBtnMap:
@a5d1:  ldy     #$3412
        sty     w0220
        ldy     #$0656
        sty     w0222
        rts

; ------------------------------------------------------------------------------

; ------------------------------------------------------------------------------

; [ ot6: both controllers, read whole ]
;
; The console shifts the pads into $4218-$421b at the top of each vblank, over
; three scanlines ($4212 bit 0), from the low end: a read made meanwhile has
; the buttons some places down and the last ones missing, so A can read as R
; and a button held as let go.  The battle nmi reads them as its last work,
; which in a busy battle falls just there, a frame after it began.  So: wait for
; the shift to end, read, and read again if one began under the read.
; OT6_CTRL_TRIES bounds the wait at three times the shift's length; then the registers
; are taken as they stand.
; a8/i16, db=0.  out: X = the pad asked for, z04 = either one's buttons.
; Clobbers A, B and Y.

.if LANG_EN

.pushseg
.segment "ot6_menu_ctrl"

OT6_CTRL_TRIES = 100

Ot6CtrlRead2:
        jsr     Ot6CtrlRead1
        tyx
        rts

Ot6CtrlRead1:
        .a8
        .i16
        lda     #OT6_CTRL_TRIES
        pha                     ; [$01,s] looks left
@wait:  lda     hHVBJOY
        lsr
@padwait:                       ; (mutant_rom.py's seam: the branch)
        bcc     @padlook
        lda     $01,s
        dec
        sta     $01,s
        bne     @wait
@padlook:
        ldx     hSTDCNTRL1L
        ldy     hSTDCNTRL2L
        lda     hHVBJOY
        lsr
@padagain:                      ; (mutant_rom.py's seam: the branch)
        bcc     @whole          ; none began under the read
        lda     $01,s
        dec
        sta     $01,s
        beq     @whole
        bpl     @wait
@whole: pla
        stx     z04
        longa
        tya
        ora     z04
        sta     z04
        shorta
        rts

.popseg

.endif
