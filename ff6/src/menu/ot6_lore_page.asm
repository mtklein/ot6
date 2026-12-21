; ------------------------------------------------------------------------------
; Included from field_menu.asm at its include site, inside `.if LANG_EN` and
; under ending_anim.asm's un-popped .charmap (menu_text_en.inc:114-121).
; Do not assemble this file on its own.
; ------------------------------------------------------------------------------

; ------------------------------------------------------------------------------
; Strago's Lore page: MenuState_7b's shape, with five rows
;
; The same words, buttons and places as Cyan's page (#592; ot6_loadout_page.asm
; has the shared pieces).  Every decision is bank F0's (Ot6Lore* in ot6_lore.asm).
;
;   row  1   slot 0 @3, its icon after it        nn MP @22
;   ...      down to row 9, slot 4
;   row 11   Aqua Rake, the free row, once learned: no slot's, in every battle
;   row 13   Learned nn      Automatic / Your choice @17
;
; The names are AttackName's from record 58 (attacks $8b-$a2), ten letters.

MENU_STATE_LORELOAD = $80

inc_lang "text/attack_name_%s.inc"      ; the AttackName scope (guarded; skills
                                        ;   .asm includes the same constants)
Ot6LoreNameBase := AttackName+58*AttackName::ITEM_SIZE

; menu state $80: the page, per frame
MenuState_80:
@lrl:   lda     $4a                     ; self-init sentinel (0 = not yet drawn)
        bne     @run
        jsr     Ot6LoreInitC3
        lda     #$01
        sta     $4a
        rts
@run:   lda     #$10
        trb     z45
        jsr     InitDMA1BG1ScreenA
        ldy     #near Ot6LoreCursorPos
        jsr     UpdateCursorPos
        jsr     Ot6LoadoutHelp
        jsl     Ot6LoreInput            ; F0: 0 = idle, 1 = redraw, 2 = exit
        cmp     #$02
        beq     @exit
        cmp     #$01
        bne     @done
        jsr     Ot6LoadoutMoved
        jsr     Ot6LoreDrawSlots        ; the caption and the count stay
@done:  rts
@exit:  jmp     Ot6LoadoutExit

Ot6LoreInitC3:
        ldy     #near Ot6LoreCursorProp
        jsr     LoadCursor
        jsl     Ot6LoreOpen             ; F0: cursor to the top slot
        jsr     Ot6LoreDrawC3
        ldy     #near Ot6LoreCursorPos
        jsr     UpdateCursorPos
        jsr     InitDMA1BG1ScreenA
        jmp     InitDMA1BG3ScreenB

; ---- draw the whole page ----
Ot6LoreDrawC3:
        ldx     #BATTLE_CMD::LORE * BattleCmdName::ITEM_SIZE
        jsr     Ot6LoadoutHead
        ldy     #near Ot6LoreLearnedText
        jsr     DrawPosText
        jsl     Ot6LoreCount            ; F0: A = Lores known (0..24)
        ldx_pos BG1A, {10, 13}
        jsr     Ot6LoadoutCount
        ; Aqua Rake, the free row, under the five once learned: the battle list
        ; offers it in every battle, outside the five, so the page shows it
        ; too, fixed (no cursor, no L or R)
        lda     #$0b
        sta     $e6                     ; row 11
        lda     #$03                    ; OT6_LORE_FREE (ot6_lore.asm)
        jsl     Ot6LoreLearned          ; F0: carry = learned, A kept
@freerow:                               ; (mutant_rom.py's seam)
        bcc     @nofree
        jsr     Ot6LoadoutSlotName      ; $e5 = Aqua Rake, the default colour
        ldx     #$0003
        jsr     Ot6DrawLoreName
        lda     #$03
        jsl     Ot6LoreRowCost          ; F0: its MP
        ldx     #$0016
        jsr     Ot6LoadoutDrawCost
@nofree:
        ; fall through

; ---- the five slots, then who picked them ----
; An unset slot draws its price field too, blank: a set grown shorter covers the
; price that stood there.
Ot6LoreDrawSlots:
        ldx     #$0000
@lp:    stx     $e2                     ; the slot
        txa
        asl
        inc     a
        sta     $e6                     ; rows 1/3/5/7/9
        txa
        jsl     Ot6LoreShow             ; F0: carry set + A = the id to draw
        jsr     Ot6LoadoutSlotName
        ldx     #$0003
        jsr     Ot6DrawLoreName
        lda     $e5
        inc     a                       ; unset: 0, which the drawer blanks
@unset: beq     :+                      ; (mutant_rom.py's seam)
        dec     a
        jsl     Ot6LoreRowCost          ; F0: A = the Lore's own MP
:       ldx     #$0016
        jsr     Ot6LoadoutDrawCost
        ldx     $e2
        inx
        cpx     #$0005                  ; OT6_LORESLOTS (ot6_memory.inc)
        bcc     @lp
        lda     #$0d                    ; row 13, under Aqua Rake's
        sta     $e6
        jsl     Ot6LoreIsAuto           ; F0: carry set = automatic
        jmp     Ot6LoadoutMode

; ---- one Lore's name and icon.  in: $e5 = its id ($ff = unset), $e6, X = col --
Ot6DrawLoreName:
        lda     $e5
        cmp     #$ff
        beq     @empty
        jsr     Ot6LoadoutPos
        ldy     #AttackName::ITEM_SIZE  ; the vanilla browse's own pointer
        sty     $eb                     ;   triple (skills.asm _c35266), aimed
        ldy     #near Ot6LoreNameBase   ;   at the Lores' records
        sty     $ef
        lda     #^Ot6LoreNameBase
        sta     $f1
        lda     $e5
        jsr     LoadArrayItem
        jmp     Ot6LoreRowName          ; #591: ... and its element's icon
@empty: jsr     Ot6LoadoutEmpty
        jmp     Ot6LoreRowIcon          ; none: the cell after the name cleared

; ---- cursor: one column of five ----
Ot6LoreCursorProp:
        cursor_prop {0, 0}, {1, 5}, NO_XY_WRAP   ; OT6_LORECOLS x OT6_LOREROWS
Ot6LoreCursorPos:
        cursor_pos {8, 116 + 0 * 12}
        cursor_pos {8, 116 + 1 * 12}
        cursor_pos {8, 116 + 2 * 12}
        cursor_pos {8, 116 + 3 * 12}
        cursor_pos {8, 116 + 4 * 12}

Ot6LoreLearnedText:     pos_text OT6_LORE_LEARNED

; the three pages' room as it was, so that nothing after them in the bank moves.
; What is left of it (452 bytes) is the bank's spare room: a new menu routine goes
; before this line.  The spare segments at the bank's end have five bytes.
OT6_PAGES_ROOM = $05c6
.assert * - MenuState_7b <= OT6_PAGES_ROOM, error, "the three pages outgrew their room"
        .res    OT6_PAGES_ROOM - (* - MenuState_7b), $ff
