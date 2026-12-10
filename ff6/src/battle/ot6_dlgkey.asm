; ------------------------------------------------------------------------------
; [ B advances a text box, as A does (v0.59) ]
;
; Wherever FF6 waits for A to go on with a text box, a new press of B goes on
; too.  Choices keep FF6's behaviour: B did nothing there and still does.
;
; The field (field/text.asm UpdateDlgText).  A box waits in $d3: 2 for A to be
; let go, then 1 for A to be down; A held as a page ends waits for its release.
; $d3 = 1 is reached at a page's end ({page}, a full window, the message's end)
; and at {key:n} ($16: n/4 seconds or a press, whichever comes first).  B
; takes the same release-then-press, by its own edge: Ot6DlgBEdge runs first
; thing in UpdateDlgText, every field frame, and keeps B's state of the frame
; before in $c6.  Vanilla's InitDlgText stores an unused $0700 to $c6/$c7 and
; no field code reads them.  The menu and the ending write that direct-page
; pair too, but the field comes back from them through a map load, whose
; InitDlgText clears $c6 and $d3: a B held then is seen as gone down on the
; first frame, while no box waits ($d3 = 0), and is a held B from the next.
; $c7 bit 7 is B gone down since the last frame, outside a choice; the wait at
; $d3 = 1 takes it as A.
; The edge is the main loop's, read from the held buttons as A's is, so a press
; is not lost to a frame the field loop runs late (the nmi's new-press byte,
; $08, is overwritten each nmi).  B held as a box opens is no press until it is
; let go and pressed again.
;
; A page with a choice on it ($056f, the options its {choice} marks counted)
; never takes B: the event reads the row the cursor is on, and only A picks.
;
; The battle (btlgfx DlgTextCmd_07, {key} in a battle dialogue or a battle
; message: the Whelk's and Vargas's lines, "Got 30 Exp. point(s)", "learned
; Cure").  It waits on $04 bit 7: A, newly pressed or repeating (the menu
; code's repeat, after 32 frames held).  B is taken from $09 bit 7, the new
; presses the battle nmi read (UpdateCtrl, the same byte CheckPause takes
; Start from).  The loop waits one nmi per pass, so no press goes unseen.
; ------------------------------------------------------------------------------

.segment "ot6_code"

; jsl from UpdateDlgText's first line.  a8, d = 0.  Clobbers A's low byte
; (UpdateDlgText's own `longa / lda $00` follows); B, X, Y and db are kept.
.proc Ot6DlgBEdge
        .a8
        lda     $07                     ; buttons down: B is bit 7
        pha
        lda     $c6                     ; the frame before's
@dlgbedge:                              ; (mutant_rom.py's seam: the eor)
        eor     #$ff
        and     $01,s                   ; gone down since
        sta     $c7
        lda     f:$00056f               ; the page's choice options
@dlgbchoice:                            ; (mutant_rom.py's seam: the branch)
        beq     :+
        stz     $c7                     ; a choice: B picks nothing
:       pla
        sta     $c6
        rtl
.endproc

; jsl from DlgTextCmd_07, same size (was `inc w7ee9f5 / jsr WaitDlgTfr /
; lda $04 / bpl @5e94 / rts`, now `jsr WaitDlgTfr / jsl / bcc / rts / nop`).
; After each frame's wait: marks the text as pressed through (w7ee9f5, which
; the message's timed wait reads), then C = A or a new B.  a8/i16, d = 0.
; Returns A = $04, as vanilla's loop left it; B, X, Y and db are kept.
.proc Ot6DlgKey_ext
        .a8
        lda     f:$7ee9f5               ; w7ee9f5
        inc
        sta     f:$7ee9f5
@dlgbnew:                               ; (mutant_rom.py's seam: the load)
        lda     $09                     ; B pressed since the last nmi
        asl
        lda     $04                     ; A, vanilla's test
        bpl     :+
        sec
:       rtl
.endproc
