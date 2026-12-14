; ------------------------------------------------------------------------------
; an element's icon beside what carries it (#591)
;
; The icons under an enemy (Ot6FontIcons) stand on the spells, weapons and
; attacks that hit with the element, in the battle's lists and in the field
; menus:
;   a spell      in the place of its dot.  Every spell with an element is
;                black magic, so the icon still says so, and no column moves.
;                Merton's second (Fire, Wind) follows its name.
;   a weapon     right after the name; its type icon stays in front.  The
;                element is ItemProp +15, what its hits carry; a weapon that
;                only casts a spell at random has none there and gets no icon.
;                The Skeans and the Bio Blaster show their attack's element.
;   armour       none: the same byte there is what it halves.
;   an attack    right after the name: an Esper's, a Lore's, a Beam's, a
;                Blitz's, a blade row's.  A weapon type's icon stands there
;                too, on TekMissile, the Tools and the Blitz page.
; An icon keeps its colour on a grey row: Fire is grey in every field menu,
; and a weapon in every Item list.
;
; A name that fills its field (ThunderBlade, Fire Knuckle, Alexandr) puts the
; icon in the next cell: the colon's in an Item list, the dots' before a
; price.  A shop's buy list gives way to a price of five digits.
;
; tools/check_elem_icons.py holds the ROM's data to what this code counts on
; (no weapon with two elements, the spells' dots, the rooms after the names).
; ------------------------------------------------------------------------------

.segment "ot6_code"

inc_lang "text/magic_name_%s.inc"
inc_lang "text/genju_name_%s.inc"
inc_lang "text/attack_name_%s.inc"

; ------------------------------------------------------------------------------

; [ an attack's elements ]
; in: A = the attack (a spell, an Esper's, a Lore...).  out: A = its element
; bits, with the flags.  a8/i16, any db.  Preserves X and Y; clobbers B.
.proc Ot6AbilityElem
        .a8
        .i16
        phx
        longa
        and     #$00ff
        asl                     ; * 2
        pha
        asl
        asl
        asl                     ; * 16
        sec
        sbc     $01,s           ; * 14, MagicProp's record
        tax
        pla
        shorta0
        lda     f:MagicProp+1,x
        plx
        cmp     #$00
        rts
.endproc

; [ an item's elements, as an attack ]
; in: A = the item.  out: A = its element bits, with the flags.  a8/i16, any
; db.  Preserves X and Y; clobbers B.
OT6_WEAPONS = $5a               ; items $00-$59 are the weapons
.proc Ot6ItemElem
        .a8
        .i16
@elemweap:
        cmp     #OT6_WEAPONS
        bcs     @cast
        phx
        longa
        and     #$00ff
        asl                     ; * 2
        pha
        asl
        asl
        asl
        asl                     ; * 32
        sec
        sbc     $01,s           ; * 30, ItemProp's record
        tax
        pla
        shorta0
@elemprop:
        lda     f:ItemProp+15,x ; (+18 is the spell it casts at random)
        plx
        cmp     #$00
        rts
@cast:  phx
        ldx     #$0000
@row:   cmp     f:Ot6ItemCastTbl,x
        beq     @found
        inx
        inx
        cpx     #Ot6ItemCastEnd - Ot6ItemCastTbl
        bcc     @row
        plx
        lda     #$00
        rts
@found: lda     f:Ot6ItemCastTbl+1,x
        plx
        bra     Ot6AbilityElem
.endproc

; the items that are an attack when used: the item, its attack
Ot6ItemCastTbl:
        .byte   $a4, $7d        ; Bio Blaster: Bio Blast
        .byte   $ab, $51        ; Fire Skean
        .byte   $ac, $52        ; Water Edge
        .byte   $ad, $53        ; Bolt Edge
Ot6ItemCastEnd:

; ------------------------------------------------------------------------------

; the battle's lists.  A row is drawn from the text at ($4f): ($53),y is its
; cell, $56 (and B between letters) its attribute.

; [ one element's icon in a list's cell ]
; in: X = the element (0-7), Y = the cell.  a8/i16, db=$7e.  Preserves X and
; Y; B = the row's attribute, as a letter leaves it.  Ice and Water have their
; light rim (Ot6SignGlyphTbl, #589): they stand on the blue window.  Their colour
; is the menus' light blue (battle palette 3, #593).
.proc Ot6ListElemCell
        .a8
        .i16
        lda     $56
        and     #%11100011
        ora     f:Ot6ElemPalTbl,x
        xba
        lda     f:Ot6SignGlyphTbl,x
        longa
        sta     ($53),y
        lda     $55
        sta     ($51),y         ; leaves B = $56
        shorta
        rts
.endproc

; [ take the cell after a name from the row's text ]
; The next thing the row draws after the name at ($4f) is a blank or a colon,
; or a run of blanks: one of them gives its cell to an icon, so the rest of
; the row stays where it is.  A letter becomes command $07, which draws
; nothing; a run loses one.  The text is the row's own copy (w7e5755).
; out: carry set = taken.  a8/i16, db=$7e.  Preserves X and Y; clobbers A.
.proc Ot6ListTakeCell
        .a8
        .i16
        phy
        ldy     #$0000
@next:  iny
        lda     ($4f),y
        cmp     #$07
        beq     @next           ; taken already
        cmp     #$20
        bcs     @letter
        cmp     #$05
        bne     @no             ; a command or the row's end: no room
        iny
        lda     ($4f),y
        dec     a
        bne     @put            ; a run of one: both its bytes draw nothing (a
        lda     #$07            ;   run of none would draw 256)
        sta     ($4f),y
        dey
@letter:
        lda     #$07
@put:   sta     ($4f),y
        ply
        sec
        rts
@no:    ply
        clc
        rts
.endproc

; [ an icon for each element, from a cell on ]
; in: A = the elements (not 0), Y = the first icon's cell, OT6_SCR_IDX = the
; cell after the name's field; a cell at or past it is asked of the row.
; out: Y = the cell the row goes on from.  a8/i16, db=$7e.  clobbers A and X.
; Ot6ListElemsFrom: X = the element A's bit 0 is.
.proc Ot6ListElems
        .a8
        .i16
        ldx     #$0000
From:   lsr
        bcc     @no
        pha
        cpy     OT6_SCR_IDX
        bcc     @draw
        jsr     Ot6ListTakeCell
        bcc     @full
@draw:  jsr     Ot6ListElemCell
        iny
        iny
@full:  pla
@no:    inx
        cmp     #$00
        bne     From
        cpy     OT6_SCR_IDX
        bcs     :+
        ldy     OT6_SCR_IDX
:       lda     $56
        xba                     ; B = the row's attribute
        rts
.endproc
Ot6ListElemsFrom := Ot6ListElems::From

; [ icons right after a name that was just drawn ]
; in: A = the elements, Y = the cell after the name's field.  out: Y = the cell
; the row goes on from.  a8/i16, db=$7e.  clobbers A and X.
.proc Ot6ListNameElems
        .a8
        .i16
        cmp     #$00
        beq     @done
        sty     OT6_SCR_IDX
        pha
@back:  dey
        dey
        lda     ($53),y
        cmp     #$ff
@elemback:
        beq     @back
        iny
        iny
        pla
        jmp     Ot6ListElems
@done:  lda     $56
        xba
        rts
.endproc

; [ a spell's name in a list ]
; ListTextCmd_0f's spell arm, whole: the seven letters of MagicName's record
; $2c (the boosted tier's, Ot6PreviewList_ext), the first of them the element's
; icon.  jsl from btlgfx, a8/i16, db=$7e, Y = the cell, B = the attribute.
; out: Y = the cell after.  clobbers A and X.
.proc Ot6SpellListName
        .a8
        .i16
        longa
        lda     $2c
        and     #$00ff
        pha
        asl
        asl
        asl
        sec
        sbc     $01,s           ; * 7
        tax
        pla
        shorta0
        lda     #MagicName::ITEM_SIZE
        sta     $40
        lda     $56
        xba
:       lda     f:MagicName,x
        jsr     Ot6ListLetter
        inx
        dec     $40
        bne     :-
        lda     $2c
@elemspell:
        jsr     Ot6AbilityElem
        beq     @done
        sty     OT6_SCR_IDX
        ldx     #$0000
@bit:   lsr
        bcs     @first
        inx
        bra     @bit
@first: pha
        phy
        longa
        tya
        sec
        sbc     #2*MagicName::ITEM_SIZE
        tay                     ; the dot's cell
        shorta0
        jsr     Ot6ListElemCell
        ply
        pla
        beq     @done
        inx
        jsr     Ot6ListElemsFrom
        rtl
@done:  lda     $56
        xba
        rtl
.endproc

; [ an Esper's name in the list's top row ]
; ListTextCmd_1a's name, whole.  As Ot6SpellListName; $2c = the Esper.
.proc Ot6EsperListName
        .a8
        .i16
        longa
        lda     $2c
        and     #$00ff
        asl
        asl
        asl                     ; GenjuName's record, eight letters
        tax
        shorta0
        lda     #GenjuName::ITEM_SIZE
        sta     $40
        lda     $56
        xba
:       lda     f:GenjuName,x
        jsr     Ot6ListLetter
        inx
        dec     $40
        bne     :-
        lda     $2c
        clc
        adc     #$36            ; its attack
        jsr     Ot6AbilityElem
        jsr     Ot6ListNameElems
        rtl
.endproc

; [ an item's icon after its name ]
; from Ot6ToolListIcon_ext, for every list that names items.  in: $2c = the
; item, Y = the cell after the name's field.  out: Y = the cell the row goes
; on from.  a8/i16, db=$7e.  Preserves X; clobbers A.
.proc Ot6ItemListElem
        .a8
        .i16
        phx
        lda     $2c
        jsr     Ot6ItemElem
        jsr     Ot6ListNameElems
        plx
        rts
.endproc

; [ a kit list's name, with its element ]
; ListTextCmd_0f jsl's here in Ot6KitListName's place, for every id at or past
; $51.  A Blitz (mode 1) is drawn here: AttackName's ten letters, and its
; element's icon or its weapon type's after the last one.  A SwdTech (mode 2)
; has its own after its name.  A blade row of Celes's list (mode 7) has its element after the name.
; in, out: Ot6KitListName's.
.proc Ot6KitListElem
        .a8
        .i16
        pha                     ; [1,s] the id
        lda     $6168
        cmp     #$01
        beq     @blitz
        cmp     #$02
        beq     @tech
        cmp     #$07
        beq     @rune
@plain: pla
        jml     Ot6KitListName
@tech:  lda     $01,s           ; SwdTech: the attack's, after its own name
        jsl     Ot6KitListName  ;   (#592)
        bcc     @none
        lda     $01,s
        jsr     Ot6ListKitIcon
        bra     @drawn
@rune:  lda     $01,s
        jsl     Ot6KitListName
        bcc     @none
        lda     $01,s
        sec
        sbc     #OT6_RUNE_BLADE ; $d1-$d8, an element each
        cmp     #$08
        bcs     @drawn
        longa
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6RuneBitTbl,x
        jsr     Ot6ListNameElems
@drawn: pla
        sec
        rtl
@none:  pla
        clc
        rtl
@blitz: lda     $01,s
        cmp     #$5d
        bcc     @plain
        cmp     #$65
        bcs     @plain
        sbc     #$50            ; (carry clear) less $51: AttackName's record
        longa
        and     #$00ff
        asl                     ; * 2
        pha
        asl
        asl                     ; * 8
        clc
        adc     $01,s           ; * 10
        tax
        pla
        shorta0
        lda     #AttackName::ITEM_SIZE
        sta     $40
        lda     $56
        xba
:       lda     f:AttackName,x
        jsr     Ot6ListLetter
        inx
        dec     $40
        bne     :-
        lda     $01,s
        jsr     Ot6ListKitIcon
        bra     @drawn
.endproc

; [ a MagiTek attack's or a Lore's icon ]
; Right after the last letter: its elements' (Aqua Rake has two), or, for an
; attack with none, its weapon type's (TekMissile).  The column after the
; name's ten cells is drawn blank first: a full name's icon stands there, and
; the row's buffer is used again for the next name.
; in: A = the attack, Y = that column.  out: Y past it.  a8/i16, db=$7e.
; clobbers A and X.
.proc Ot6ListAttackIcon
        .a8
        .i16
        pha                     ; [1,s] the attack
        lda     $56
        xba
        lda     #$ff
        jsr     Ot6ListLetter
        pla
        .assert * = Ot6ListKitIcon, error, "falls into Ot6ListKitIcon"
.endproc

; [ an attack's icon right after its name ]
; Its elements', else its weapon type's, else none.  A full name's takes the
; cell after its field from the row.  in: A = the attack, Y = the cell after the
; name's field.  out: Y = the cell the row goes on from, B = the attribute.
; a8/i16, db=$7e.  clobbers A and X.
.proc Ot6ListKitIcon
        .a8
        .i16
        pha                     ; [1,s] the attack
        jsr     Ot6AbilityElem
        beq     @type
        jsr     Ot6ListNameElems
        pla
        rts
@type:  pla
        jsr     Ot6ElemGlyphFor ; no element: the type's glyph, or $ff
        cmp     #$ff
@kittype:
        beq     @done
        jsr     Ot6ListGlyphAfter
@done:  lda     $56
        xba
        rts
.endproc

; [ a weapon type's icon right after a name ]
; in: A = the glyph, Y = the cell after the name's field.  A full name's takes
; that cell from the row (Ot6ListTakeCell).  In the row's own colour.  out: Y =
; the cell the row goes on from.  a8/i16, db=$7e.  Preserves X; clobbers A, B.
.proc Ot6ListGlyphAfter
        .a8
        .i16
        sty     OT6_SCR_IDX
        pha
@back:  dey
        dey
        lda     ($53),y
        cmp     #$ff
@typeback:
        beq     @back
        iny
        iny
        cpy     OT6_SCR_IDX
        bcc     @draw
        jsr     Ot6ListTakeCell
        bcs     @draw
        pla                     ; no room
        rts
@draw:  lda     $56
        xba
        pla
        jsr     Ot6ListLetter
        cpy     OT6_SCR_IDX
        bcs     :+
        ldy     OT6_SCR_IDX
:       rts
.endproc

; ------------------------------------------------------------------------------

; the field menus.  A name has just been drawn in a tilemap in bank $7e; the
; word at $7e9e89 is the cell of its first letter.  The menu's screens are
; sent whole each frame, so a glyph is stored after its colour.
;
; The colours.  BG3's text has eight palettes of four colours and BG1's the
; same eight, four to a palette of sixteen: an icon's tile in BG1's font
; carries the two bits that pick the four (Ot6MenuIcons4bpp_ext), so one
; number, 0-7, colours it on both.  6 and 7 were unused: red and green
; (gfx/menu_pal/pal_0006.pal, pal_0007.pal).  Ice and Water are the menus'
; light blue, and since #593 the battle's too (its palette 3).
Ot6MenuElemPalTbl:
        .byte   6               ; fire: red
        .byte   3               ; ice: light blue
        .byte   2               ; bolt: yellow
        .byte   7               ; poison: green
        .byte   0               ; wind: white
        .byte   2               ; pearl: yellow
        .byte   0               ; earth: white (grey is lost on the window)
        .byte   3               ; water: light blue
OT6_MENU_BG2    = $5849         ; wBG2Tiles (menu_ram.inc): below it is BG1's
OT6_MENU_POS    = $9e89

; [ an icon for each element, from a cell on ]
; in: A = the elements (not 0), X = the first icon's cell.  a8/i16, db=$7e.
; Preserves Y; clobbers A, B and X.
.proc Ot6MenuElems
        .a8
        .i16
        phy
        ldy     #$0000
@bit:   lsr
        bcc     @no
        pha
        phx
        tyx
        lda     f:Ot6ElemGlyphTbl,x
        xba
        lda     f:Ot6MenuElemPalTbl,x
        plx
        jsr     Ot6MenuElemAttr
        sta     a:$0001,x
        xba
        sta     a:$0000,x
        inx
        inx
        pla
@no:    iny
        cmp     #$00
        bne     @bit
        ply
        rts
.endproc

; a colour (0-7) as a tilemap attribute at cell X.  a8/i16.  Preserves B, X, Y.
.proc Ot6MenuElemAttr
        .a8
        .i16
        cpx     #OT6_MENU_BG2
        bcs     @bg3
        and     #$04            ; BG1: palette 0 or 1, the tile does the rest
        ora     #$20
        rts
@bg3:   asl
        asl
        ora     #$20
        rts
.endproc

; [ where a name ends ]
; in: A = the letters in its field.  out: X = the cell after its last letter,
; carry set = that is the cell after the field.  a8/i16, db=$7e.  Preserves Y;
; clobbers A and B.
.proc Ot6MenuNameEnd
        .a8
        .i16
        longa
        and     #$00ff
        asl
        clc
        adc     a:OT6_MENU_POS
        pha                     ; [1,s] the cell after the field
        tax
        shorta0
@back:  dex
        dex
        lda     a:$0000,x
        cmp     #$ff
@menuback:
        beq     @back
        inx
        inx
        longa
        txa
        cmp     $01,s           ; carry set at the field's end
        pla                     ; (pulls leave carry)
        shorta0
        rts
.endproc

; the menu's entries: db to $7e and back, round what follows
.macro ot6_menu_db
        phb
        pha
        lda     #$7e
        pha
        plb
        pla
.endmacro

; [ an item's icon after its name ]
; The field is thirteen letters.  The cell after it is the list's colon, drawn
; with the name, or nobody's: that one is cleared, since ThunderBlade's icon
; may stand there from the name before.
; jsl from the menu, A = the item, a8/i16.  Preserves Y; clobbers A, B, X.
.proc Ot6MenuItemIcon
        .a8
        .i16
        ot6_menu_db
        pha
        ldx     a:OT6_MENU_POS
        lda     a:2*13,x
        beq     :+              ; (nothing was ever drawn there)
        cmp     #$c1            ; COLON_CHAR
        beq     :+
        lda     #$ff
@elemclear:
        sta     a:2*13,x
:       pla
        jsr     Ot6ItemElem
        beq     @out
        pha
        lda     #13
        jsr     Ot6MenuNameEnd
        pla
        jsr     Ot6MenuElems
@out:   plb
        rtl
.endproc

; [ ... in a shop's buy list, after the price is drawn ]
; A price of five digits has the cell after the field: a name that fills it
; goes without.  As Ot6MenuItemIcon.
.proc Ot6MenuShopIcon
        .a8
        .i16
        ot6_menu_db
        jsr     Ot6ItemElem
        beq     @out
        pha
        lda     #13
        jsr     Ot6MenuNameEnd
@elemprice:
        bcc     @room
        lda     a:$0000,x
        cmp     #$ff
        beq     @room
        pla
        bra     @out
@room:  pla
        jsr     Ot6MenuElems
@out:   plb
        rtl
.endproc

; [ a spell's icon in its dot's place ]
; A second element follows the name's seven cells.  jsl from the menu, A = the
; spell ($ff: none), a8/i16.  Preserves Y; clobbers A, B, X.
.proc Ot6MenuSpellIcon
        .a8
        .i16
        cmp     #$36
        bcs     @no
        ot6_menu_db
        jsr     Ot6AbilityElem
        beq     @out
        pha                     ; [1,s] the elements
        eor     #$ff
        inc     a
        and     $01,s           ; the lowest alone
        pha                     ; [1,s] the first, [2,s] all
        ldx     a:OT6_MENU_POS
        jsr     Ot6MenuElems
        pla
        eor     $01,s           ; the rest
        sta     $01,s
        pla
        beq     @out
        pha
        longa
        lda     a:OT6_MENU_POS
        clc
        adc     #2*MagicName::ITEM_SIZE
        tax
        shorta0
        pla
        jsr     Ot6MenuElems
@out:   plb
@no:    rtl
.endproc

; [ icons right after a name ]
; in: A = the elements, B = the letters in the name's field.  a8/i16, db=$7e.
; Preserves Y; clobbers A, B and X.
.proc Ot6MenuNameElems
        .a8
        .i16
        cmp     #$00
        beq     @done
        pha
        xba
        jsr     Ot6MenuNameEnd
        pla
        jmp     Ot6MenuElems
@done:  rts
.endproc

; [ an Esper's, in the Espers list ]
; Its attack's elements after its name's eight letters; Alexandr's takes the
; dots before its MP, and Tritoch's three the dots and the blank after them.
; jsl, A = the Esper, a8/i16.  Preserves Y; clobbers A, B, X.
.proc Ot6MenuEsperIcon
        .a8
        .i16
        ot6_menu_db
        clc
        adc     #$36
        jsr     Ot6AbilityElem
        pha
        lda     #GenjuName::ITEM_SIZE
        xba
        pla
        jsr     Ot6MenuNameElems
        plb
        rtl
.endproc

; [ a Lore's, in the Lore list and on the loadout page ]
; The cell after the name's ten letters is the list's dots, drawn with the
; name, or (the loadout page) nobody's: cleared, as Ot6MenuItemIcon's.
; jsl, A = the Lore ($ff: none, the cell is still cleared), a8/i16.
; Preserves Y; clobbers A, B, X.
.proc Ot6MenuLoreIcon
        .a8
        .i16
        ot6_menu_db
        pha
        ldx     a:OT6_MENU_POS
        lda     a:2*AttackName::ITEM_SIZE,x
        beq     :+
        cmp     #$c7            ; the dots
        beq     :+
        lda     #$ff
        sta     a:2*AttackName::ITEM_SIZE,x
:       pla
        cmp     #24
        bcs     @out
        clc
        adc     #$8b
        jsr     Ot6AbilityElem
        pha
        lda     #AttackName::ITEM_SIZE
        xba
        pla
        jsr     Ot6MenuNameElems
@out:   plb
        rtl
.endproc

; [ a blade row's, on the Rune Knight page ]
; jsl, A = the page's name record (Ot6RuneName's), a8/i16.  Preserves Y;
; clobbers A, B, X.
.proc Ot6MenuRuneIcon
        .a8
        .i16
        sec
        sbc     #OT6_RUNE_BLADE - OT6_RUNE_TIERED
        cmp     #$08
        bcs     @no
        ot6_menu_db
        longa
        and     #$00ff
        tax
        shorta0
        lda     #OT6_RUNE_NAMELEN
        xba
        lda     f:Ot6RuneBitTbl,x
        jsr     Ot6MenuNameElems
        plb
@no:    rtl
.endproc

; [ a SwdTech's icon on its page, right after the name (#592) ]
; A slot's name is drawn over another's, so the cell after the twelve is
; cleared first: Quadra Slice's icon stands there.  jsl, A = the tech (0-7),
; with the name just drawn, a8/i16.  Preserves Y; clobbers A, B, X.
.proc Ot6MenuTechIcon
        .a8
        .i16
        ot6_menu_db
        clc
        adc     #$55
        jsl     Ot6SkillIconGlyph
        pha
        ldx     a:OT6_MENU_POS
        lda     #$ff
        sta     a:2*BushidoName::ITEM_SIZE,x
        lda     #BushidoName::ITEM_SIZE
        xba
        pla
        jsl     Ot6MenuGlyphIcon
        plb
        rtl
.endproc

; [ the Blitz page's icon, right after the name ]
; Ot6SkillIconGlyph's: an element's in its colour, else a weapon type's in
; white.  jsl, A = the glyph ($ff: none), with the name just drawn, a8/i16.
; Preserves Y; clobbers A, B, X.
.proc Ot6MenuBlitzIcon
        .a8
        .i16
        xba
        lda     #AttackName::ITEM_SIZE
        xba
        .assert * = Ot6MenuGlyphIcon, error, "falls into Ot6MenuGlyphIcon"
.endproc

; in: A = the glyph ($ff: none), B = the letters in the name's field.
.proc Ot6MenuGlyphIcon
        .a8
        .i16
        cmp     #$ff
        beq     @no
        xba
        pha                     ; the letters
        xba
        ot6_menu_db
        pha                     ; [1,s] the glyph
        ldx     #$0007
@find:  cmp     f:Ot6ElemGlyphTbl,x
        beq     @elem
        dex
        bpl     @find
        lda     #$00            ; a weapon type: the text's white
        bra     @have
@elem:  lda     f:Ot6MenuElemPalTbl,x
@have:  pha                     ; [1,s] the colour, [2,s] the glyph, [3,s] db,
        lda     $04,s           ;   [4,s] the letters
        jsr     Ot6MenuNameEnd
        pla
        jsr     Ot6MenuElemAttr
        sta     a:$0001,x
        pla
        sta     a:$0000,x
        plb
        pla
@no:    rtl
.endproc
