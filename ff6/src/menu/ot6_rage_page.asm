; ------------------------------------------------------------------------------
; Included from field_menu.asm at the exact spot this text occupies, so
; emission order is unchanged.
;
; Still bank $C3 ("menu_code"), still under ending_anim.asm's un-popped
; .charmap (menu_text_en.inc:114-121), and still inside field_menu.asm's
; `.if LANG_EN`.  Do not assemble this file on its own.
; ------------------------------------------------------------------------------

; ------------------------------------------------------------------------------
; Gau's Rage page: MenuState_7b's shape, with eight rows in two columns
;
; The same words, buttons and places as Cyan's page (#592; ot6_loadout_page.asm
; has the shared pieces).  Every decision is bank F0's (Ot6Rage* in ot6_rage.asm).
; The names are MonsterName's, and there is no pool to draw (up to 255 rages): L
; and R are the browse, and the count stands in its place.
;
;   row  1   slot 0 @3       slot 1 @16
;   ...      down to row 7, slots 6 and 7
;   row  9   Learned nnn     Automatic / Your choice @17
;   row 11   nn MP each      (the price is flat: Ot6RageCost, Dance's own)
;
; Slots are in the cursor framework's order, $4b = 2 * row + column, as
; Ot6RageCurSlot (ot6_rage.asm) has them.

MENU_STATE_RAGELOAD = $7c

; menu state $7c: the page, per frame
MenuState_7c:
@rgl:   lda     $4a                     ; self-init sentinel (0 = not yet drawn)
        bne     @run
        jsr     Ot6RageInitC3
        lda     #$01
        sta     $4a
        rts
@run:   lda     #$10
        trb     z45
        jsr     InitDMA1BG1ScreenA
        ldy     #near Ot6RageCursorPos
        jsr     UpdateCursorPos
        jsr     Ot6LoadoutHelp
        jsl     Ot6RageInput            ; F0: 0 = idle, 1 = redraw, 2 = exit
        cmp     #$02
        beq     @exit
        cmp     #$01
        bne     @done
        jsr     Ot6LoadoutMoved
        jsr     Ot6RageDrawSlots        ; the captions and the count stay
@done:  rts
@exit:  jmp     Ot6LoadoutExit

Ot6RageInitC3:
        ldy     #near Ot6RageCursorProp
        jsr     LoadCursor
        jsl     Ot6RageOpen             ; F0: cursor to the top slot
        jsr     Ot6RageDrawC3
        ldy     #near Ot6RageCursorPos
        jsr     UpdateCursorPos
        jsr     InitDMA1BG1ScreenA
        jmp     InitDMA1BG3ScreenB

; ---- draw the whole page ----
Ot6RageDrawC3:
        ldx     #BATTLE_CMD::RAGE * BattleCmdName::ITEM_SIZE
        jsr     Ot6LoadoutHead
        ldy     #near Ot6RageLearnedText
        jsr     DrawPosText
        jsl     Ot6RageCount            ; F0: A = rages known (0..255)
        ldx_pos BG1A, {11, 9}
        jsr     Ot6LoadoutCount
        jsl     Ot6RageRowCost          ; F0: A = the MP; none, and no words
        beq     Ot6RageDrawSlots
        pha
        lda     #$0b
        sta     $e6
        pla
        ldx     #$0002                  ; (its tens' cell is blank at 8)
        jsr     Ot6LoadoutDrawCost
        ldy     #near Ot6RageEachText
        jsr     DrawPosText
        ; fall through

; ---- the eight slots, then who picked them ----
Ot6RageDrawSlots:
        ldx     #$0000
@lp:    stx     $e2                     ; the slot
        txa
        and     #$fe
        inc     a
        sta     $e6                     ; rows 1/3/5/7
        txa
        jsl     Ot6RageShow             ; F0: carry set + A = the id to draw
        jsr     Ot6LoadoutSlotName
        lda     $e2
        lsr
        ldx     #$0003                  ; column 3 (a cursor at 8 covers 1-2)
        bcc     :+
        ldx     #$0010                  ; or 16 (a cursor at 112)
:       jsr     Ot6DrawRageName
        ldx     $e2
        inx
        cpx     #$0008                  ; OT6_RAGESLOTS (ot6_memory.inc)
        bcc     @lp
        lda     #$09
        sta     $e6
        jsl     Ot6RageIsAuto           ; F0: carry set = automatic
        jmp     Ot6LoadoutMode

; ---- a slot's value and colour.  in: carry set + A = the id, clear = unset ----
; out: $e5 = the id, or $ff for an unset slot, whose word is in the captions'
; colour.  An unset slot is one the battle list skips: an automatic set shorter
; than the page, or a stored $00.
Ot6LoadoutSlotName:
        ldy     #BG1_TEXT_COLOR::DEFAULT
        bcs     :+
        lda     #$ff
        ldy     #BG1_TEXT_COLOR::BLUE
:       sta     $e5
        tya
        sta     zTextColor
        rts

; ---- one rage's name.  in: $e5 = its id ($ff = unset), $e6 = row, X = col ----
Ot6DrawRageName:
        lda     $e5
        cmp     #$ff
        beq     Ot6LoadoutEmpty
        jsr     Ot6LoadoutPos
        jsr     GetMonsterNamePtr       ; MonsterName array ptr ($eb/$ef/$f1)
        lda     $e5
        jsr     LoadArrayItem
        jmp     DrawPosTextBuf
Ot6LoadoutEmpty:
        ldy     #Ot6LoadoutWordEmpty - Ot6LoadoutWords
        jmp     Ot6LoadoutWord

; ---- cursor: two columns of four.  x = {8, 112} with text at {3, 16} ----
Ot6RageCursorProp:
        cursor_prop {0, 0}, {2, 4}, NO_XY_WRAP   ; OT6_RAGECOLS x OT6_RAGEROWS
Ot6RageCursorPos:
        cursor_pos {8,   116 + 0 * 12}
        cursor_pos {112, 116 + 0 * 12}
        cursor_pos {8,   116 + 1 * 12}
        cursor_pos {112, 116 + 1 * 12}
        cursor_pos {8,   116 + 2 * 12}
        cursor_pos {112, 116 + 2 * 12}
        cursor_pos {8,   116 + 3 * 12}
        cursor_pos {112, 116 + 3 * 12}

Ot6RageLearnedText:     pos_text OT6_RAGE_LEARNED
Ot6RageEachText:        pos_text OT6_RAGE_EACH
