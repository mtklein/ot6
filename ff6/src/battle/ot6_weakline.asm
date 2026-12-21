; ------------------------------------------------------------------------------
; OT6: the weakness banner says what the line under the body shows (v0.63's
; World of Ruin audit)
;
; A body every weapon type breaks (Kefka, the Intangir, the Speck) shows one
; cell for the six, the any-weapon mark (#566, ot6_hud.asm).  Its first
; class hit named that blow's one type ("Weak against daggers") and revealed
; only it, so a blow of another type named its own ("Weak against straight
; swords") while the line showed one any-weapon cell all along.  Now the
; first class hit on such a body says "Weak against any weapon" once and
; reveals the six together (Ot6ClassMatch_ext, Ot6ClassMsgPick_ext).
;
; A body with no gauge (its Ot6ShieldTbl row: no shields, no types) shows no
; weakness on its line (#573 point 3), but its first element hit still said
; "Weak against fire": the goddess half of Chadarnook's painting, the body
; to leave alone.  Now such a hit says nothing (Ot6ElemMsg_ext); what it
; reveals is banked as before, and stays out of sight with the line.
;
; Each is reached by a jsl that takes the place of the same bytes in
; ot6_break.asm (Ot6Chip, Ot6ClassChip, Ot6ClassMsg), so the code of bank
; $f0 after them keeps its place.
; ------------------------------------------------------------------------------

OT6_MSG_ANYWEAPON = $4d         ; "Weak against any weapon" (attack_msg_en.json)

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; [ the class chip's match ]
; jsl from Ot6ClassChip, in place of `and OT6_BP_CLASS,y` and, after the
; caller's beq, `sta OT6_SCR_BIT`.  a8/i16, db=$7e; a = the attack's class
; byte, y = the target.  out: a = OT6_SCR_BIT = the bit matched, or the six
; for a body every type breaks, and z set when nothing matched (a = 0, and
; OT6_SCR_BIT untouched).  A body every type breaks that has one type seen
; already (a codex from a build before this one) has the six banked here,
; so the hit says nothing new.  preserves x/y.
.proc Ot6ClassMatch_ext
        .a8
        .i16
        and     OT6_BP_CLASS,y  ; the body's type weaknesses
        beq     @out
        sta     OT6_SCR_BIT
        lda     OT6_BP_CLASS,y
        and     #OT6_CLASSES
@anyrow:                        ; (mutant_rom.py's seam: cmp #$ff, never all)
        cmp     #OT6_CLASSES
        bne     @one
        sta     OT6_SCR_BIT     ; every type breaks it: the six, one weakness
        lda     OT6_BOOST_REVEALED,y
        ora     OT6_RVPEND_CLS-8,y
        and     #OT6_CLASSES
        beq     @one            ; none seen yet: one line for the six
        lda     #OT6_CLASSES
        ora     OT6_RVPEND_CLS-8,y
        sta     OT6_RVPEND_CLS-8,y      ; one seen: the six are, no line
@one:   lda     OT6_SCR_BIT     ; (nz for the caller's beq)
@out:   rtl
.endproc

; [ the class line's message ]
; jsl from Ot6ClassMsg, in place of `lda f:Ot6ClassMsgTbl,x`.  a8/i16;
; x = the matched bit's index.  out: a = the message.  preserves x/y.
.proc Ot6ClassMsgPick_ext
        .a8
        .i16
        lda     OT6_SCR_BIT
        cmp     #OT6_CLASSES
        beq     @any
        lda     f:Ot6ClassMsgTbl,x
        rtl
@any:   lda     #OT6_MSG_ANYWEAPON
        rtl
.endproc

; [ the element line's message ]
; jsl from Ot6Chip, in place of `lda #$15 / sta $3401` (its "Weak against
; fire" etc., $15 + the lowest new element, which its loop after the return
; counts up).  a8/i16, db=$7e; y = the target; 4,s = the new elements
; (Ot6Chip's pha before the call).  A body with no gauge (no shields and no
; types, the hud's test) says nothing: $3401 is left as it stands, and the new
; elements' copy on the stack is set to bit 0 so the loop ends at once (its
; other copy, the matched bits, is banked as before).  $3401 is one byte for
; the whole action and the target loop runs from the last target down, so a
; store here would erase a gauged body's line set before it: a fire spell on
; the tomb chest's pair (formation 433), the Whelk Head's "Weak against fire"
; cleared by the Presenter beside it (#596).  preserves x/y.
.proc Ot6ElemMsg_ext
        .a8
        .i16
        lda     OT6_SHIELD_MAX,y
        bne     @say
        lda     OT6_BP_CLASS,y
        and     #OT6_CLASSES
        bne     @say
@nogauge:                       ; (mutant_rom.py's seam: a bra to @say)
        lda     #$01
        sta     $04,s           ; the loop's copy: stop at once
        rtl                     ; and no message: $3401 untouched (#596)
@say:   lda     #$15            ; "Weak against fire" etc.
        sta     $3401
        rtl
.endproc

.segment "ot6_code"
