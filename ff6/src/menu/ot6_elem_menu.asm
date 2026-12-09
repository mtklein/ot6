; ------------------------------------------------------------------------------
; ot6: an element's icon beside what carries it, in the field menus (#591)
;
; Each routine here stands in for the last step of a menu's own name draw
; (a `jsr` or `jmp DrawPosTextBuf`, its operand retargeted): it draws the name
; as before, then hands bank F0 what was named (battle/ot6_elemicon.asm, where
; the rules are), which puts the icon in the tilemap at $7e9e89.  In its own
; segment after the Rune Knight page's, so no vanilla menu code moves.
; ------------------------------------------------------------------------------

.if LANG_EN

.segment "ot6_menu_elem"

; [ a row of the Item list (and a shop's and the Colosseum's): $e5 = the slot ]
Ot6ItemRowName:
        jsr     DrawPosTextBuf
        clr_a
        lda     ze5
        tay
        lda     $1869,y
        bra     Ot6ItemIcon

; [ a row of the Equip list: $e5 = its place in the list at $7e9d8a ]
Ot6EquipRowName:
        jsr     DrawPosTextBuf
        clr_a
        lda     ze5
        tax
        lda     $7e9d8a,x
        tay
        lda     $1869,y
        bra     Ot6ItemIcon

; [ a worn item, on the Equip and Relic pages and the party's overview ]
; A = the item, as _c38fe1 takes it
Ot6SlotName:
        pha
        jsr     _c38fe1
        bra     Ot6NameIcon

; [ the item in a shop's quantity window ]
Ot6ShopQtyName:
        pha
        jsr     LoadItemName
        bra     Ot6NameIcon

; [ the Colosseum's wager and prize ]
Ot6ColosseumName:
        pha
        jsr     _c380ce
        clr_a
        sta     $7e9e98                 ; no colon
Ot6NameIcon:
        jsr     DrawPosTextBuf
        pla
Ot6ItemIcon:
        jsl     Ot6MenuItemIcon
        rts

; [ a row of a shop's buy list: its price, then the icon ]
Ot6ShopRowPrice:
        jsr     DrawNum5
        ldx     $f1
        lda     $7e9d89,x
        jsl     Ot6MenuShopIcon
        rts

; [ a spell of the Magic list ]
Ot6SpellRowName:
        jsr     DrawPosTextBuf
        jsr     _c350ec                 ; A = the spell
        bra     Ot6SpellIcon

; [ a spell on an Esper's page, or that armour teaches ]
Ot6GrantedSpellName:
        jsr     DrawPosTextBuf
        lda     $e1
Ot6SpellIcon:
        jsl     Ot6MenuSpellIcon
        rts

; [ a row of the Espers list ]
Ot6EsperRowName:
        jsr     DrawPosTextBuf
        jsr     _c350ec                 ; A = the Esper
        jsl     Ot6MenuEsperIcon
        rts

; [ a Lore, on the Lore list ($e5) and on the loadout page ]
Ot6LoreRowName:
        jsr     DrawPosTextBuf
Ot6LoreRowIcon:
        lda     $e5
        jsl     Ot6MenuLoreIcon
        rts

; [ a row of the Rune Knight page: $e5 = its name's record ]
Ot6RuneRowName:
        jsr     Ot6KitDrawName
        lda     $e5
        jsl     Ot6MenuRuneIcon
        rts

; [ a page under Skills is left ]
; The help window's two lines and the page titles are in one map, the title's row
; the lower half of the second line, and the map is laid out only when Skills is
; entered.  Each page leaves it its own way: FF6's leave their title ("Blitz"
; after "Espers" read "Blitzs"), Locke's, Relm's and Celes's blank the title's
; cells and more (the next page's second line was cut: "Boost it like Fir"), and
; the SwdTech, Rage and Lore pages cleared it all (no help line on any page
; after), until they had help lines of their own (#592).
; Laid out again here, on every page's way back to the list; the next page's
; opening sends it with its title.
Ot6PageLeft:
        jsr     _c3a662
        jmp     PlayCancelSfx

; [ the Dance page's names ]
; In white, as the other pages' are: FF6 set no colour here, so they had the last
; one used, light blue when Dance is the first page opened (#592).
Ot6DancePageList:
        lda     #BG1_TEXT_COLOR::DEFAULT
        sta     zTextColor
        jmp     DrawDanceList

; what bank F0's half was written against (OT6_MENU_BG2, the colon)
.assert (wBG2Tiles & $ffff) = $5849, error, "OT6_MENU_BG2 (ot6_elemicon.asm) is wBG2Tiles"
.assert COLON_CHAR = $c1, error, "Ot6MenuItemIcon compares with COLON_CHAR"

.endif
