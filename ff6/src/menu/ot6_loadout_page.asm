; ------------------------------------------------------------------------------
; Included from field_menu.asm at the exact spot this text occupies, so
; emission order is unchanged.
;
; Still bank $C3 ("menu_code"), still under ending_anim.asm's un-popped
; .charmap (menu_text_en.inc:114-121), and still inside field_menu.asm's
; `.if LANG_EN`.  Do not assemble this file on its own.
; ------------------------------------------------------------------------------

; ==============================================================================
; Cyan's SwdTech page: a thin C3 shim over bank F0
;
; Skills -> SwdTech opens this in place of the vanilla browse list.  It shows the
; three techs the battle list will have, by the Boost Points each takes, the
; techs he has learned, and in the help window what the tech under the cursor
; does and which button changes it (#592: it was "1xDispatch", "L/R SWAPS" and
; "Y=AUTO" with no title and no help).  Every decision (the automatic three,
; each slot's validated tech, the change, the way back, the write to $1e1d) is
; made by the bank-F0 procs jsl'd below; the code here does only the tilemap /
; cursor / DMA work that must run in the menu bank.
;
;   Up / Down   move the cursor over the three slots
;   L / R       put another learned tech in the slot (the set is then the
;               player's own)
;   Y           automatic again.  Y and not Select: FF6's default pad config
;               aliases physical Select onto the R bit, so it cannot be told
;               apart from the R shoulder.
;   B           back to the Skills list (the writes are already in the save)
; ------------------------------------------------------------------------------


inc_lang "text/battle_cmd_name_%s.inc"  ; (guarded) the title's record
MENU_STATE_LOADOUT = $7b

; menu state $7b: the page, per frame
MenuState_7b:
@ldo:   lda     $4a                     ; self-init sentinel (0 = not yet drawn)
        bne     @run
        jsr     Ot6LoadoutInitC3
        lda     #$01
        sta     $4a
        rts
@run:   lda     #$10
        trb     z45
        jsr     InitDMA1BG1ScreenA
        ldy     #near Ot6LoadoutCursorPos
        jsr     UpdateCursorPos         ; the cursor sprite to $4e (slot), $4b
        jsr     Ot6LoadoutHelp
        jsl     Ot6LoadoutInput         ; F0: 0 = idle, 1 = redraw, 2 = exit
        cmp     #$02
        beq     @exit
        cmp     #$01
        bne     @done
        jsr     Ot6LoadoutMoved
        jsr     Ot6LoadoutDrawSlots     ; the labels and the pool stay
@done:  rts
@exit:  jmp     Ot6LoadoutExit

; ---- init: load the slot cursor, draw, flush both screens ----
Ot6LoadoutInitC3:
        ldy     #near Ot6LoadoutCursorProp
        jsr     LoadCursor
        jsl     Ot6LoadoutOpen          ; F0: reset the slot cursor to the top slot
        jsr     Ot6LoadoutDrawC3
        ldy     #near Ot6LoadoutCursorPos
        jsr     UpdateCursorPos
        jsr     InitDMA1BG1ScreenA
        jmp     InitDMA1BG3ScreenB

; ---- draw the whole page ----
Ot6LoadoutDrawC3:
        ldx     #BATTLE_CMD::BUSHIDO * BattleCmdName::ITEM_SIZE
        jsr     Ot6LoadoutHead
        ldy     #near Ot6LoadoutPoolText
        jsr     DrawPosText
        lda     #BG1_TEXT_COLOR::DEFAULT
        sta     zTextColor
        ldy     #near Ot6LoadoutLbl1Text
        jsr     DrawPosText
        ldy     #near Ot6LoadoutLbl2Text
        jsr     DrawPosText
        ldy     #near Ot6LoadoutLbl3Text
        jsr     DrawPosText
        jsr     Ot6LoadoutDrawSlots
        jmp     Ot6LoadoutDrawPool

; ---- the three slots: the tech, its icon, its MP; then who picked them ----
; Every tech takes at least 1 point, so there are three rows.  Row i (0..2) is
; word slot i+1; the stored format is four 3-bit fields at $1e1d, and slot 0 is
; never read.
;
; The window shows a tilemap row pair in twelve scanlines, eight of them the odd
; row's, and nothing past row 15: eight rows of text, vanilla's own shape here
; (every EN cursor list is `cursor_pos {x, 116 + n*12}`, skills.asm).
;
;   row  1   1 BP  <tech @8, its icon after it, to 20>  nn MP @22
;   row  3   2 BP  ...
;   row  5   3 BP  ...
;   row  7   Learned @3      Automatic / Your choice @17
;   row  9   pool cell 0 (col 3)   pool cell 4 (col 17)
;   ...      down to row 15, cells 3 and 7
;
; A cursor at x = 8 is 16 pixels wide, so a row starts at column 3; column 30 is
; the window's right edge.  "Quadra Slice", the one twelve-letter name, ends at
; 19 and its icon is at 20, or at 29 in the pool's right column.
Ot6LoadoutDrawSlots:
        lda     #BG1_TEXT_COLOR::DEFAULT
        sta     zTextColor
        ldx     #$0000
@lp:    stx     $e2                     ; row loop var (0..2)
        txa
        inc     a                       ; row i -> word slot i+1
        jsl     Ot6LoadoutSlotTech      ; F0: A = validated tech for this slot
        sta     $e5                     ; -> name value
        lda     $e2
        asl
        inc     a                       ; rows 1/3/5
        sta     $e6
        ldx     #$0008
        jsr     Ot6DrawTechName
        lda     $e5
        clc
        adc     #$55                    ; tech index -> attack id
        jsl     Ot6LoadoutCost          ; F0: A = MP cost
        ldx     #$0016
        jsr     Ot6LoadoutDrawCost      ; right-aligned, 22..26
        ldx     $e2
        inx
        cpx     #$0003
        bcc     @lp
        lda     #$07
        sta     $e6
        jsl     Ot6LoadoutIsAuto        ; F0: carry set = automatic
        ; fall through

; ---- who picked the set.  in: carry set = the game, $e6 = the row ----
; At column 17, on all three pages.  Drawn on every change: the first L or R
; makes the set the player's own, and Y gives it back.
Ot6LoadoutMode:
        ldy     #Ot6LoadoutWordAuto - Ot6LoadoutWords
        bcs     :+
        ldy     #Ot6LoadoutWordOwn - Ot6LoadoutWords
:       lda     #BG1_TEXT_COLOR::TEAL
        sta     zTextColor
        ldx     #$0011
        ; fall through

; ---- a word of the pages'.  in: Y = its offset, $e6 = the row, X = the column --
Ot6LoadoutWord:
        jsr     Ot6LoadoutPos
        tyx
:       lda     f:Ot6LoadoutWords,x     ; (long,X: there is no long,Y mode)
        beq     Ot6LoadoutWordEnd
        sta     hWMDATA
        inx
        bra     :-
Ot6LoadoutWordEnd:
        stz     hWMDATA
        jmp     DrawPosTextBuf

; "Automatic  ", "Your choice": one covers the other; "Empty     ": an unset
; slot, as wide as a rage's or a Lore's name
Ot6LoadoutWords:
Ot6LoadoutWordAuto:     raw_text OT6_LOADOUT_AUTO
Ot6LoadoutWordOwn:      raw_text OT6_LOADOUT_OWN
Ot6LoadoutWordEmpty:    raw_text OT6_LOADOUT_EMPTY

; ---- the text buffer aimed at a cell.  in: $e6 = the row, X = the column ----
; preserves Y.
Ot6LoadoutPos:
        lda     $e6
        jsr     GetBG1TilemapPtr        ; A = row, X = col -> X = tilemap dest
        longa
        txa
        sta     $7e9e89                 ; DrawPosTextBuf's position header
        shorta
        ldx     #$9e8b
        stx     hWMADDL
        rts

; ---- a page begins: its title, the portrait.  in: X = the command's record ----
; Then the captions' colour.  (BG3's screen B holds the help window's map, as on
; the other pages under Skills, so only the title is written there.)
Ot6LoadoutHead:
        phx
        jsr     ClearBG1ScreenA
        lda     #$2c
        sta     zTextColor
        plx
        ldy_pos BG3B, {23, 5}
        jsr     Ot6SkillsCmdRow
        jsr     CreateSubPortraitTask
        lda     #BG1_TEXT_COLOR::BLUE
        sta     zTextColor
        rts

; ---- something changed: the sound, and the help line starts anew, since the ----
; slot's row can change under a still cursor
Ot6LoadoutMoved:
        jsr     PlayMoveSfx
        lda     #$10
        tsb     z45
        rts

; ---- back to the Skills list ----
Ot6LoadoutExit:
        stz     $4a                     ; re-arm self-init for the next entry
        jsr     Ot6PainterTitleOff      ; the title gone again
        jmp     ReloadSkillsMenu

; ---- how many are learned.  in: A = the count, X = the tilemap cell ----
Ot6LoadoutCount:
        phx
        jsr     HexToDec3
        plx
        lda     #BG1_TEXT_COLOR::DEFAULT
        sta     zTextColor
        jmp     DrawNum3

; ---- the help window: the row under the cursor, and the button ----
; LoadBigText takes the line's index from the list buffer's cell at $4b.  Called
; every frame, as the other pages' loaders are.
Ot6LoadoutHelp:
        jsl     Ot6LoadoutHelpLine      ; F0: the line's index, into that cell
        ldx     #near Ot6LoadPageDescPtrs
        stx     $e7
        ldx     #near Ot6LoadPageDescStr
        stx     $eb
        lda     #^Ot6LoadPageDescPtrs
        sta     $e9
        sta     $ed                     ; (one bank)
        jmp     LoadBigText

; ---- one tech's name and its icon.  in: $e5 = tech value, $e6 = row, X = col ----
Ot6DrawTechName:
        jsr     Ot6DrawBushName
        lda     $e5
        jsl     Ot6MenuTechIcon         ; F0: its element's or type's, after it
        rts

; ---- draw the LEARNED pool as a 2 x 4 grid on the window's ODD rows ----
; Column-major: filled cells 0..3 go down the left column (col 3), 4..7 down the
; right (col 17), both on rows 9/11/13/15.  All eight Bushido techs fit
; inside the window this way (see the cadence note above).
Ot6LoadoutDrawPool:
        lda     #BG1_TEXT_COLOR::DEFAULT
        sta     zTextColor
        stz     $e2                     ; filled-cell counter 0..7
        ldx     #$0000                  ; tech 0..7
@lp:    stx     $e3
        txa
        jsl     Ot6TechLearned          ; F0: carry = learned (A/X/Y preserved)
        bcc     @skip
        lda     $e3
        sta     $e5                     ; name value
        lda     $e2
        cmp     #$04
        bcc     @left
        sec
        sbc     #$04
        asl
        clc
        adc     #$09                    ; right column, row 9 + (cell-4)*2
        sta     $e6
        ldx     #$0011                  ; col 17 (12-cell name -> 17..28 < 30)
        bra     @draw
@left:  asl
        clc
        adc     #$09                    ; left column, row 9 + cell*2
        sta     $e6
        ldx     #$0003                  ; col 3 (the cursor gutter is 1-2)
@draw:  jsr     Ot6DrawTechName
        inc     $e2
@skip:  ldx     $e3
        inx
        cpx     #$0008
        bcc     @lp
        rts

; ---- draw one bushido tech name.  in: $e5 = tech value, $e6 = row, X = col ----
Ot6DrawBushName:
        jsr     Ot6LoadoutPos
        jsr     _c35328                 ; BushidoName array ptr ($eb/$ef/$f1)
        lda     $e5
        jsr     LoadArrayItem           ; write the 12-tile name into $7e9e8b
        jmp     DrawPosTextBuf

; ---- a row's MP cost, "nn MP" (blanks when cost 0).  in: A=cost,$e6=row,X=col --
;
; The one MP-price drawer for the whole field menu.
;
; Right-aligned, with a leading blank and never a leading zero, so " 4 MP" sits
; under "30 MP" and a column of prices lines up.  That is vanilla's own
; rule for a menu number: HexToDec3 converts to three
; digits and then overwrites each leading '0' with $ff, the blank tile
; (menu_common.asm:906-918), and DrawNum2 prints the low two of those three
; (menu_common.asm:856-860), which is how the esper/magic detail
; window prints a spell's MP (skills.asm:2615-2621).  A cost of 0 blanks all
; five cells: that is the Blitz page's locked rows, and blanking the full width
; keeps a redraw overwriting whatever was there.
;
; The arithmetic is a repeated subtract rather than a divide because 65816 has
; no divide and the values are two digits: `cmp #10` leaves C set on the taken
; branch, so the `sbc #10` under it is exact without a preceding `sec`.
;
; Costs above 99 would wrap into the tens loop with no warning.  Nothing in
; the game prices one: the most expensive row anywhere is Cleave/Bum Rush at
; 99, and 99 is the largest number this drawer (and ListText cmd $02,
; btlgfx_main.asm:15045) can render (Ot6AbilityCostTbl, ot6_boost.asm).
Ot6LoadoutDrawCost:
        pha                             ; save cost
        jsr     Ot6LoadoutPos
        pla                             ; cost
        beq     @blank
        ldx     #$0000                  ; X = tens
@t:     cmp     #10
        bcc     @t2
        sbc     #10                     ; C set by the cmp, so sbc is exact
        inx
        bra     @t
@t2:    pha                             ; park the ones
        txa
        beq     @notens
        clc
        adc     #ZERO_CHAR
        bra     @puttens
@notens:
        lda     #$ff                    ; leading blank, not a leading zero
@puttens:
        sta     hWMDATA
        pla
        clc
        adc     #ZERO_CHAR              ; ones
        sta     hWMDATA
        ldx     #$0000
@ct:    lda     f:Ot6LoadoutCostTiles,x
        beq     @term
        sta     hWMDATA
        inx
        bra     @ct
@term:  stz     hWMDATA
        jmp     DrawPosTextBuf
@blank: ldy     #$0005                  ; the full "nn MP" width, so a revert
        lda     #$ff                    ;   wipes whatever was there
@bl:    sta     hWMDATA
        dey
        bne     @bl
        stz     hWMDATA
        jmp     DrawPosTextBuf

Ot6LoadoutCostTiles:    raw_text OT6_LOADOUT_MP_SUFFIX  ; " MP" + $00,
                        ; encoded via menu_text_en.inc; a bare literal here
                        ; would pick up ending_anim.asm's credits charmap

; ---- cursor: single column, three rows over the slots ----
; y = 116 + n*12 is the window's text pitch, n = (tilemap row - 1) / 2; x = 8
; pairs with text at column 3 (cursor_x = 8*col - 16).
Ot6LoadoutCursorProp:
        cursor_prop {0, 0}, {1, 3}, NO_XY_WRAP
Ot6LoadoutCursorPos:
        cursor_pos {8, 116 + 0 * 12}    ; row 1
        cursor_pos {8, 116 + 1 * 12}    ; row 3
        cursor_pos {8, 116 + 2 * 12}    ; row 5

; ---- positioned labels (menu_text_en.inc) ----
Ot6LoadoutPoolText:     pos_text OT6_LOADOUT_POOL
Ot6LoadoutLbl1Text:     pos_text OT6_LOADOUT_LBL1
Ot6LoadoutLbl2Text:     pos_text OT6_LOADOUT_LBL2
Ot6LoadoutLbl3Text:     pos_text OT6_LOADOUT_LBL3
