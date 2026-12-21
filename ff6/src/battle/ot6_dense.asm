; ------------------------------------------------------------------------------
; OT6: dense ability lists in battle (#541)
;
; The owner's playthrough: "abilities like magic should pack more tightly in
; menus ... it looks like we're leaving space for spells we'll never learn.
; let's just pack them densely as learned."
;
; Vanilla builds each character's battle spell list ($208e + slot*$13c, four
; bytes a row: id, flags, targeting, MP) in the layout of the PARTY's union of
; known spells: row p+1 is master-list position p for every caster, and a row
; this caster cannot cast is $ff.  So a caster's Magic window shows the gaps
; of every spell a party member (or a worn stone) knows and he does not, and
; the window scrolls a fixed 27 rows whatever the union holds.  The Lore
; segment (rows 55..78) is laid out by lore id, so STRAGO's five-slot loadout
; spreads over 24 rows.
;
; Here each caster's list is packed after ValidateSpellList has decided what
; he can cast: the rows he can cast slide up in their order (vanilla's spell
; order, the Config "Magic Order", esper-lent spells in their places among
; them), and the tail is empty.  Every reader that indexes the list by row --
; the window draw, the confirm, UpdateEnabledMagic's grey, the boost price
; decorators (Ot6FoldPrices) and the R refusal (Ot6RowNoBoost), the fight
; driver's spellCell/loreCell -- sees the packed rows with no change.  The
; two readers that went from spell to row through the master pointer table
; ($3084) are GetMPCost (Ot6SpellRowPtr below) and Ot6FoldPrices (now walks
; rows and reads each row's own id).
;
; The windows then scroll only as far as the packed list reaches, and the
; cursor never rests past its last entry (Ot6ListClamp): the scroll cap, the
; cursor store after a move, the window open (a remembered cursor from an
; earlier battle can point past a shorter list) and the scroll bar each call
; in through a size-neutral splice in btlgfx (bank C1 has no room to grow).
; The Rage list was already packed (Ot6RageList) but kept vanilla's 128-row
; scroll; it shares the clamp.
;
; Nothing in the save changes: the learned-spell table ($1a6e) and the lore
; and rage bitfields are read exactly as before.
; ------------------------------------------------------------------------------

.segment "ot6_code"

; ------------------------------------------------------------------------------

; [ pack one caster's spell and lore rows (ValidateSpellList's tail) ]
;
; Replaces `lda $f6 / sta $3cf8,x` at ValidateSpellList's end.  x = the
; entity offset (0,2,4,6), any widths.  Rows 1..54 (spells) and 55..78
; (lores) are packed separately, each in place and in order; an emptied row
; is $ff,$ff,$ff,$00 (id $ff = nothing; MP 0, AddToSpellList_01's shape).
; The spell count goes to $3cf8,x, what vanilla stored there, now counted
; from the rows (vanilla's $f6 missed the esper- and item-granted spells,
; whose grant hook returns with carry set, so RandMagic, the one other
; reader, never drew them for a Muddled caster).  Preserves a/x/y and P.
.proc Ot6PackSpellList
        php
        rep     #$30            ; save all of a: vanilla left its high byte
        .a16                    ;   alone here, and its callers may lean on it
        .i16
        pha
        phx
        phy
        jsr     Ot6LeoInertStone ; #552 piece F: his stone is his only while
                                ;   Summon is picked (ot6_esper.asm)
        sep     #$20
        .a8
        rep     #$20
        .a16
        lda     $302c,x         ; the caster's list (row 0, the esper's)
        clc
        adc     #$0004          ; row 1
        tax                     ; x = where the next kept row goes
        tay                     ; y = the row being read
        sep     #$20
        .a8
        lda     #54
        jsr     PackRows        ; -> a = rows kept
        pha
        lda     4,s             ; the entity offset's low byte (phx pushed it
        rep     #$20            ;   under phy and the count)
        .a16
        and     #$00ff
        tax
        sep     #$20
        .a8
        pla
        sta     $3cf8,x         ; the number of spells this caster can cast
        tyx                     ; both cursors stand at row 55, the lores
        lda     #24
        jsr     PackRows
        rep     #$30
        .a16
        ply
        plx
        pla
        plp
        rtl
        .a8

; in: x = y = the first row, a = the row count; a8/i16.  out: a = the rows
; kept; x = y = one past the segment's last row.
PackRows:
        pha                     ; 2,s rows left to read
        lda     #0
        pha                     ; 1,s rows kept
@read:  lda     a:$0000,y
        cmp     #$ff
        beq     @skip           ; this caster cannot cast it: drop the row
        rep     #$20
        .a16
        lda     a:$0000,y
        sta     a:$0000,x
        lda     a:$0002,y
        sta     a:$0002,x
        sep     #$20
        .a8
        inx4
        lda     1,s
        inc
        sta     1,s
@skip:  iny4
        lda     2,s
        dec
        sta     2,s
        bne     @read
        phy                     ; 1,s (word) the segment's end
        rep     #$20
        .a16
@fill:  txa
        cmp     1,s
        bcs     @done
        lda     #$ffff          ; id $ff, flags $ff
        sta     a:$0000,x
        lda     #$00ff          ; targeting $ff, MP 0
        sta     a:$0002,x
        inx4
        bra     @fill
@done:  sep     #$20
        .a8
        ply                     ; the end (= x)
        lda     1,s             ; rows kept
        ply                     ; drop the two counter bytes
        txy
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the row a caster's spell or lore sits on (GetMPCost) ]
;
; Replaces GetMPCost's `phx / tax / lda $3084,x / plx / cmp #$ff / beq
; @none / longa / asl2 / adc $302c,x / tax / shorta`: the master pointer
; table $3084 gives the UNION's row, and a packed list puts the caster's spell
; on his own row.  So a spell ($00-$35) is looked up among his rows 1..54 and
; a lore ($8b-$a2, stored as id - $8b) among rows 55..78; anything else (a
; summon: its pointer is 0, row 0) keeps the vanilla read.
;
; in: a8/i16, a = the attack id ($3a7b) with b = 0, x = the caster's entity
; offset.  out: carry clear and x = the row (a8, as vanilla's shorta left
; it), or carry set and a = $00ff (vanilla's not-in-list value; the caller's
; xba makes the cost 0).  Preserves y.
.proc Ot6SpellRowPtr
        .a8
        .i16
        cmp     #$36
        bcc     @spell
        cmp     #$8b
        bcc     @vanilla
        cmp     #$a3
        bcs     @vanilla
        sbc     #$8b - 1        ; carry clear here: subtracts $8b
        phy
        ldy     #$00dc          ; row 55
        pha
        lda     #24             ; ...24 rows
        bra     @scan
@spell: phy
        ldy     #$0004          ; row 1
        pha
        lda     #54             ; ...54 rows
@scan:  rep     #$20
        .a16
        and     #$00ff
        asl2
        pha                     ; 1,s (word) the segment's length in bytes
        tya
        clc
        adc     $302c,x
        tax                     ; x = the first row of the segment
        clc
        adc     1,s
        sta     1,s             ; 1,s = one past its last row; 3,s the id
        sep     #$20
        .a8
@row:   lda     a:$0000,x
        cmp     3,s
        beq     @hit
        inx4
        rep     #$20
        .a16
        txa
        cmp     1,s
        sep     #$20
        .a8
        bcc     @row
        pla                     ; not his: drop the end and the id
        pla
        pla
        ply
        bra     @none
@hit:   pla
        pla
        pla
        ply
        clc
        rtl
@vanilla:
        phx
        tax
        lda     $3084,x
        plx
        cmp     #$ff
        beq     @none
        rep     #$20
        .a16
        and     #$00ff
        asl2
        adc     $302c,x
        tax
        sep     #$20
        .a8
        clc
        rtl
@none:  rep     #$20
        .a16
        lda     #$00ff
        sep     #$20
        .a8
        sec
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ keep a battle list's scroll and cursor inside its packed entries ]
;
; A list here is one of three per-slot cursor triples btlgfx keeps (scroll,
; then +4 the column, +8 the row, one byte per slot) over a packed list of n
; entries in c columns, four rows on screen:
;
;   Magic  $8913  c = 2  n = $3cf8 + slot*2 (Ot6PackSpellList's count)
;   Lore   $891f  c = 1  n = $3a87 (the lores offered, the same five or six
;                        for every caster, InitSpellList's count: the rows
;                        the Lore window draws)
;   Rage   $892b  c = 2  n = $3a9a (Ot6RageList's count)
;
; The scroll's top is max(0, ceil(n/c) - 4), where vanilla used a constant
; (27, 24 and 128 rows).  A cursor past the last entry moves to the last
; entry; the scroll never passes its top.  With n = 0 the cursor stays where
; it is (there is nothing to land on; vanilla's buzz answers the A press).
;
; in: a8/i16, x = the list's kind (0 magic, 2 lore, 4 rage), y = the slot.
; out: a = the scroll's top.  Clobbers x; preserves y.
OT6_LIST_MAGIC = 0
OT6_LIST_LORE  = 2
OT6_LIST_RAGE  = 4

.proc Ot6ListClamp
        .a8
        .i16
        phy
        rep     #$20
        .a16
        tya
        and     #$0003
        tay                     ; the slot, clean
        cpx     #OT6_LIST_LORE
        beq     @lore
        cpx     #OT6_LIST_RAGE
        beq     @rage
        asl                     ; magic: the entity offset
        phx
        tax
        sep     #$20
        .a8
        lda     $3cf8,x
        plx
        bra     @n
@lore:  sep     #$20            ; lore: the lores offered ($3a87), the list
        lda     $3a87           ;   the window draws; the caster's own packed
        bra     @n              ;   lore rows can number more (the v0.46 review
                                ;   tried them: battle_denselists' cursor went
                                ;   past the window's last lore)
@rage:  sep     #$20
        lda     $3a9a
@n:     pha                     ; n
        lda     f:ColsTbl,x
        pha                     ; c
        cmp     #2
        lda     2,s             ; n
        bcc     @rows           ; one column: rows = n
        inc                     ; two: rows = ceil(n / 2)
        lsr
@rows:  sec
        sbc     #4
        bcs     @top
        lda     #0              ; fewer than four rows: no scroll
@top:   pha                     ; 1,s top, 2,s c, 3,s n
        rep     #$20
        .a16
        tya
        clc
        adc     f:ScrollTbl,x
        tax                     ; x = this slot's scroll cell
        sep     #$20
        .a8
        lda     a:$0000,x
        cmp     1,s
        bcc     :+
        lda     1,s
        sta     a:$0000,x       ; the scroll at most the top
:       lda     3,s
        beq     @done           ; nothing listed: leave the cursor be
        lda     a:$0000,x
        clc
        adc     a:$0008,x       ; the cursor's absolute row
        pha                     ; 1,s row, 2,s top, 3,s c, 4,s n
        lda     3,s
        cmp     #2
        lda     1,s
        bcc     :+
        asl                     ; two columns: row * 2 + column
        clc
        adc     a:$0004,x
:       cmp     4,s
        bcc     @fine           ; on an entry
        lda     4,s
        dec                     ; the last entry
        pha                     ; 1,s idx, 2,s row, 3,s top, 4,s c, 5,s n
        lda     4,s
        cmp     #2
        lda     1,s
        bcc     @one
        and     #$01
        sta     a:$0004,x       ; its column
        lda     1,s
        lsr                     ; its absolute row
        bra     @row
@one:   lda     #0
        sta     a:$0004,x
        lda     1,s
@row:   sec
        sbc     a:$0000,x       ; - scroll
        bcs     :+
        clc                     ; (above the window: scroll to it)
        adc     a:$0000,x
        sta     a:$0000,x
        lda     #0
:       sta     a:$0008,x       ; its row in the window
        pla
@fine:  pla
@done:  pla                     ; the top
        plx                     ; drop c and n
        ply
        rep     #$20            ; b = 0: btlgfx's `tax` after these splices
        .a16                    ;   moves all of a (_c18414: `lda w7e62ca /
        and     #$00ff          ;   asl / tax`), and vanilla left b clear
        sep     #$20
        .a8
        rts

ColsTbl:
        .word   2, 1, 2
ScrollTbl:
        .word   $8913, $891f, $892b
.endproc

; the btlgfx splices, one set per list.  btlgfx runs a8/i16 with db = $7e
; (its own `lda w7e8913,y` reads), so the cells are read as absolutes.
.macro ot6_dense_list name, kind, scroll
; `lda scroll,y / cmp #top`: a = the scroll, z = at the top.  y = the slot.
.proc .ident(.concat("Ot6Dense", name, "AtTop"))
        .a8
        .i16
        phx
        ldx     #kind
        jsr     Ot6ListClamp
        plx
        cmp     scroll,y        ; top = scroll?
        php
        lda     scroll,y
        plp
        rtl
.endproc
; `lda $36 / sta scroll+4,y / lda $37 / sta scroll+8,y`, then the clamp.
.proc .ident(.concat("Ot6Dense", name, "Store"))
        .a8
        .i16
        phx
        lda     $36
        sta     scroll+4,y
        lda     $37
        sta     scroll+8,y
        ldx     #kind
        jsr     Ot6ListClamp
        plx
        rtl
.endproc
; `ldx w7e62ca / lda scroll,x` at the window's open, clamped first.
.proc .ident(.concat("Ot6Dense", name, "Open"))
        .a8
        .i16
        phy
        ldy     $62ca
        ldx     #kind
        jsr     Ot6ListClamp
        ply
        ldx     $62ca
        lda     scroll,x
        rtl
.endproc
; `lda #top / sta $36 / ldx #step / stx $2e` before the scroll bar's draw:
; $36 = the top, $2e = 36 pixels of travel / top (vanilla's 36 at its own
; top), carry set when the list does not scroll (no bar).  y = the slot.
.proc .ident(.concat("Ot6Dense", name, "Bar"))
        .a8
        .i16
        phx
        ldx     #kind
        jsr     Ot6ListClamp
        plx
        jmp     Ot6ListBar
.endproc
.endmacro

ot6_dense_list "Magic", OT6_LIST_MAGIC, $8913
ot6_dense_list "Lore",  OT6_LIST_LORE,  $891f
; (the Rage list's are its own, one column in Lore's window: Ot6RageClamp below)

; OpenMagicWindow's head (`lda #$0d / sta w7e7bc2`), then the Magic clamp for
; the active slot, so a remembered cursor past the packed list's end is moved
; onto it before _c18414 reads its row's MP (the v0.46 review: the row read
; for one frame was an empty one).  a8/i16, db = $7e.  Clobbers a and x;
; preserves y.
.proc Ot6DenseMagicPre
        .a8
        .i16
        lda     #$0d
        sta     $7bc2
        phy
        ldy     $62ca
        ldx     #OT6_LIST_MAGIC
        jsr     Ot6ListClamp
        ply
        rtl
.endproc

; in: a = the top.  out as the Bar entries above.  Preserves x and y.
.proc Ot6ListBar
        .a8
        .i16
        cmp     #0
        bne     :+
        sec                     ; no scroll: no bar (b is 0: Ot6ListClamp)
        rtl
:       sta     $36
        rep     #$20
        .a16
        lda     #36 * 256
        sta     f:hWRDIVL
        sep     #$20
        .a8
        lda     $36
        sta     f:hWRDIVB       ; (the divisor write starts the division)
        nop4
        nop4
        rep     #$20
        .a16
        lda     f:hRDDIVL
        sta     $2e
        lda     #$0000          ; b = 0 (Ot6ListClamp's note)
        sep     #$20
        .a8
        lda     $36
        clc
        rtl
.endproc

; ------------------------------------------------------------------------------
; Mog's Dance list and Locke's thief list, packed the same way (#541's sequel)
;
; Neither window scrolls: both show their eight cells, two columns of four.
; Vanilla gave each dance its own cell (cell i = dance i, $ff where he has
; not learned it), and the thief list put each of Locke's eight rows in its
; own cell, blank until the story teaches it, so a list with a dance or a row
; missing from its middle showed the hole.  Here the entries he has close up
; from the top in the list's own reading order (the dances in dance-id order
; across the rows, as vanilla's cells read; the thief rows down the left
; column, then down the right, as that list reads), and the cursor never
; rests on a cell past the last entry: after a move, and on the window's
; open (a remembered cursor can point past a shorter list, from another
; battle or, for the tools shell's cursor, another kit's list).  Every reader
; that goes from cell to entry (the draw, the price and grey, the confirm)
; reads the entry's own id out of the cell, so none of them changes.
; ------------------------------------------------------------------------------

; [ the known dances, packed (InitSkills) ]
;
; Replaces InitSkills's loop over $1d4c: the dances known go to $267e[0..]
; in id order and the rest of the eight cells are $ff.  Entered a8/i8 with
; db = $7e; leaves x = $ff as the loop did.  Preserves y and P.
.proc Ot6DanceList
        php
        sep     #$30
        .a8
        .i8
        phy
        lda     $1d4c           ; the dances known, bit n = dance n
        sta     $ee
        ldx     #0              ; the next cell
        ldy     #0              ; the dance
@id:    lsr     $ee
        bcc     @next
        tya
        sta     $267e,x
        inx
@next:  iny
        cpy     #8
        bne     @id
        lda     #$ff
@fill:  cpx     #8
        beq     @done
        sta     $267e,x
        inx
        bra     @fill
@done:  ldx     #$ff
        ply
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------
; [ the Dance window: one dance per row, in Lore's window (#573) ]
;
; Owner, 2026-11-30: "doing it like lore will be fine".  The Dance list opens
; in Lore's window (w7e7bf0 $11/$12): one column of names, Lore's cursor
; (x=8, three blanks before each name), and vanilla's side window beside it
; with MOG's MP and "nn MP Needed", the highlighted dance's price (the
; boosted one while a boost is pending).  A dance he cannot pay for greys.
; Four rows show; Down at the last row scrolls while dances lie below, Up at
; the first scrolls back, as the kit window's list does.  The slot's dance
; cursor keeps vanilla's two bytes: w7e8937 (the column, in vanilla) is the
; list's scroll, w7e893b the row, and the entry is scroll + row.
; ------------------------------------------------------------------------------

; [ the dances listed: the cells up to the first empty one ]
; out: A = n (0-8).  a8/i16, db=$7e.  preserves x and y.
.proc Ot6DanceCount
        .a8
        .i16
        phx
        ldx     #$0000
@n:     lda     a:$267e,x
        cmp     #$ff
        beq     @have
        inx
        cpx     #8
        bcc     @n
@have:  txa
        plx
        cmp     #0              ; flags for the caller
        rts
.endproc

; [ the furthest scroll: n - 4, or 0 ]
.proc Ot6DanceMaxScroll
        .a8
        .i16
        jsr     Ot6DanceCount
        sec
        sbc     #$04
        bcs     :+
        lda     #$00
:       rts
.endproc

; [ the cursor kept on a listed dance ]
; The scroll no further than the list's end, the entry (scroll + row) no
; further than the last dance; with none listed it stays (the confirm's buzz
; answers A).  in: y = the slot.  a8/i16, db=$7e.  preserves a, x, y, P.
.proc Ot6DanceClamp
        .a8
        .i16
        php
        pha
        jsr     Ot6DanceMaxScroll
        cmp     $8937,y
        bcs     :+
        sta     $8937,y         ; past the end: the furthest scroll
:       jsr     Ot6DanceCount
        beq     @done           ; nothing listed
        dec                     ; the last entry, n - 1
        sec
        sbc     $8937,y         ; its row at this scroll (>= 0: scroll <= n-1)
        cmp     $893b,y
        bcs     @done           ; the row is on a dance
        sta     $893b,y
@done:  pla
        plp
        rts
.endproc

; OpenDanceWindow's head (`lda #$1f / sta w7e7bc2`), then the clamp for the
; active slot, before the window's first cursor frame.  a8/i16, db = $7e.
.proc Ot6DenseDanceOpen
        .a8
        .i16
        lda     #$1f
        sta     $7bc2
        phy
        ldy     $62ca
        jsr     Ot6DanceClamp
        ply
        rtl
.endproc

; OpenDanceWindow's first frame: the rows are drawn from the list's scroll
; (MakeToolsList_04's shape), and the staging byte w7e7ba5 armed.
; a8/i16, db = $7e.  clobbers a.
.proc Ot6DanceOpenTop
        .a8
        .i16
        phx
        ldx     $62ca
        lda     $8937,x
        sta     $7ba6
        lda     #$80
        sta     $7ba5
        plx
        rtl
.endproc

; [ UpdateMenuState_21: GetCursorInput's inputs, one column ]
; in: y = the slot.  a8/i16, db = $7e.
.proc Ot6DanceCursorIn
        .a8
        .i16
        stz     $36             ; the one column
        lda     $893b,y
        sta     $37             ; the row
        lda     $8937,y
        sta     $38             ; the scroll (as the kit window passes it)
        stz     $39             ; one column: x runs 0..0
        rtl
.endproc

; [ UpdateMenuState_21: the move ]
; After GetCursorInput: $3c = 0 stores the row; $3c > 0 (Down, or Right, at
; the last row) scrolls one dance down while dances lie below; $3c < 0 (Up,
; or Left, at the first) scrolls one up while the scroll is above 0.  A
; scroll draws the row that comes into view (DrawDanceListText) and hands the
; window to the list-scroll states ($17 down / $18 up), which come back to
; $21, as the kit window's ScrollToolsListDown/Up do.  The cursor is then
; clamped onto the list.  in: y = the slot.  a8/i16, db = $7e.  preserves y.
.proc Ot6DanceMove
        .a8
        .i16
        lda     $3c
        bne     @move
        lda     $37             ; no scroll: the row as GetCursorInput left it
        sta     $893b,y
@done:  jsr     Ot6DanceClamp
        rtl
@move:  bpl     @down
        jmp     @up
@down:  jsr     Ot6DanceMaxScroll
        cmp     $8937,y
        beq     @done           ; the list's end: the cursor stays
        bcc     @done
        lda     $8937,y
        inc
        sta     $8937,y
        inc     $94             ; the cursor's sound
        clc
        adc     #$03            ; the entry coming into view at the bottom
        jsr_c1  DrawDanceListText
        lda     #$17
        sta     $7bc2
        phy
        jsr_c1  _c18269
        ply
        lda     $7afd
        cmp     #$04
        beq     :+
        inc
        bra     :++
:       lda     #$00
:       sta     $7afd
        jmp     @back
@up:    lda     $8937,y
        bne     :+
        jmp     @done           ; the top: the cursor stays
:
        dec
        sta     $8937,y
        inc     $94
        jsr_c1  DrawDanceListText ; the entry coming into view at the top
        lda     #$18
        sta     $7bc2
        phy
        jsr_c1  _c18269
        ply
        lda     $7afd
        beq     :+
        dec
        bra     :++
:       lda     #$04
:       sta     $7afd
@back:  lda     #$03
        sta     $7ba8
        lda     #$21            ; the scroll states return to the Dance list
        sta     $7bc3
        jmp     @done
.endproc

; [ the highlighted dance's cell ]
; out: x = scroll + row of the active slot (16-bit).  a8/i16, db = $7e.
.proc Ot6DanceEntryX
        .a8
        .i16
        phy
        ldy     $62ca
        lda     $8937,y
        clc
        adc     $893b,y
        longa
        and     #$00ff
        tax
        shorta
        ply
        rtl
.endproc

; [ one Dance row: Lore's layout ]
; DrawDanceListText (C1) jsl's here with a = the entry (0-7); the row is
; built into w7e5755 as the kit window's are (Ot6KitRowFrame): three blanks
; (the cursor's place), the font (white, or grey when MOG cannot pay the
; price), the dance's name ($17), the end.  An empty cell ($ff) draws
; blanks.  The price (Ot6DanceRowCost: the flat Ot6DanceCost, the pending
; boost's escalation included) is kept for the side window
; (OT6_LISTPRICE), and set there at once when the row is the cursor's.
; a8/i16, db = $7e.  clobbers a.
.proc Ot6DanceRowBuild
        php
        sep     #$20
        rep     #$10
        .a8
        .i16
        phx
        longa
        and     #$0007
        tax
        shorta
        lda     #$05
        sta     $5755           ; +0: blanks
        lda     #$03
        sta     $5756           ; +1: three (Lore's)
        lda     #$04
        sta     $5757           ; +2: font command
        lda     #$17
        sta     $5759           ; +4: the dance's name
        lda     a:$267e,x
        sta     $575a           ; +5: its id
        stz     $575b           ; +6: end
        jsl     Ot6DanceRowCost ; -> the price (0 for an empty cell)
        sta     f:$7e0000+OT6_LISTPRICE,x
        jsl     Ot6AbilityGrey  ; -> $04 grey / $00 white
        ora     #$21
        sta     $5758           ; +3: the font
        jsr     Ot6DanceNeedSet ; the cursor's row: the side window now
        plx
        plp
        rtl
.endproc

; [ the side window's price: the highlighted dance's ]
; w7e6178 (vanilla's "nn MP Needed") = the kept price of the entry under the
; cursor, 0 on an empty cell.  The price was made when that row was drawn
; (every visible row is drawn at the open, on a scroll, and again when a
; boost moves the prices: OT6_RESTAGE), so this reads, never prices: it runs
; in the menu update on the frame the cursor moves, as vanilla's Magic and
; Lore set it, and cannot meet Ot6Boost's pricing scratch.
; a8/i16, db = $7e.  preserves x and y.
.proc Ot6DanceNeedSet
        .a8
        .i16
        phx
        jsl     Ot6DanceEntryX
        lda     a:$267e,x
        cmp     #$ff
        beq     @zero
        lda     f:$7e0000+OT6_LISTPRICE,x
        bra     @set
@zero:  lda     #$00
@set:   sta     $6178
        plx
        rts
.endproc

; [ UpdateMenuState_21's end: the cursor, the scroll bar, the price ]
; Lore's cursor x ($08), the row's y (ListCursorYPosTbl), the scroll bar as
; the kit window draws it, and the side window's price.  in: y = the slot.
; a8/i16, db = $7e.  preserves y.
.proc Ot6DanceCursorOut
        .a8
        .i16
        jsr     Ot6DanceNeedSet
        lda     #$08
        sta     $88e4           ; w7e88e3+1: x
        lda     $893b,y
        longa
        and     #$0003
        tax
        shorta
        lda     f:ListCursorYPosTbl,x
        sta     $88e5           ; w7e88e3+2: y
        inc     $88e3
        jsr     Ot6DanceMaxScroll
        beq     @none           ; the list fits the window: no bar
        sta     $36
        dec
        asl
        longa
        and     #$00ff
        tax
        lda     f:Ot6KitBarStep,x
        sta     $2e
        shorta
        phy
        lda     $8937,y
        jsr_c1  _c1898f
        ply
@none:  rtl
.endproc

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; ------------------------------------------------------------------------------
; [ the Rage window: one rage per row, in Lore's window ]
;
; Dance's shape (above), for Gau's eight (the v0.63 World of Balance audit:
; the two-column Rage window showed no price, and every name went grey under
; 8 MP with nothing to say why).  The list opens in Lore's window (w7e7bf0
; $11/$12): one column of names, Lore's cursor (x=8, three blanks before each
; name), and vanilla's side window beside it with GAU's MP and "8 MP Needed"
; (Ot6RageCost, the flat price a start pays).  A rage he cannot pay for
; greys.  Four rows show; Down at the last row scrolls while rages lie below,
; Up at the first scrolls back.  The slot's rage cursor keeps vanilla's three
; bytes: w7e892b the list's scroll, w7e8933 the row, w7e892f (vanilla's
; column) held at 0; the entry is scroll + row.  The rages listed are
; $257e's cells up to the first empty one, $3a9a of them (Ot6RageList).
; ------------------------------------------------------------------------------

; [ the rages listed: n, at most the eight cells ]  out: A = n, flags.  a8/i16,
; db=$7e.  preserves x and y.
.proc Ot6RageListN
        .a8
        .i16
        lda     $3a9a
        cmp     #9
        bcc     :+
        lda     #8
:       cmp     #0
        rts
.endproc

; [ the furthest scroll: n - 4, or 0 ]
.proc Ot6RageMaxScroll
        .a8
        .i16
        jsr     Ot6RageListN
        sec
        sbc     #$04
        bcs     :+
        lda     #$00
:       rts
.endproc

; [ the cursor kept on a listed rage ]  in: y = the slot.  a8/i16, db=$7e.
; preserves a, x, y, P.
.proc Ot6RageClamp
        .a8
        .i16
        php
        pha
        lda     #$00
        sta     $892f,y         ; one column
        jsr     Ot6RageMaxScroll
        cmp     $892b,y
        bcs     :+
        sta     $892b,y         ; past the end: the furthest scroll
:       jsr     Ot6RageListN
        beq     @done           ; nothing listed
        dec                     ; the last entry, n - 1
        sec
        sbc     $892b,y         ; its row at this scroll
        cmp     $8933,y
        bcs     @done           ; the row is on a rage
        sta     $8933,y
@done:  pla
        plp
        rts
.endproc

; OpenRageWindow's first frame: the cursor clamped, the rows drawn from the
; list's scroll, the staging byte w7e7ba5 armed, and the side window's price
; set (the flat one).  a8/i16, db = $7e.  clobbers a.
.proc Ot6RageOpenTop
        .a8
        .i16
        phx
        phy
        ldy     $62ca
        jsr     Ot6RageClamp
        lda     $892b,y
        sta     $7ba6
        lda     #$80
        sta     $7ba5
        jsr     Ot6RageNeedSet
        ply
        plx
        rtl
.endproc

; [ UpdateMenuState_1e: GetCursorInput's inputs, one column ]  in: y = the slot.
.proc Ot6RageCursorIn
        .a8
        .i16
        stz     $36             ; the one column
        lda     $8933,y
        sta     $37             ; the row
        lda     $892b,y
        sta     $38             ; the scroll
        stz     $39             ; one column: x runs 0..0
        rtl
.endproc

; [ UpdateMenuState_1e: the move ]  Ot6DanceMove's, on the rage cells: the
; scroll states $17/$18 return to $1e.  in: y = the slot.  preserves y.
.proc Ot6RageMove
        .a8
        .i16
        lda     $3c
        bne     @move
        lda     $37             ; no scroll: the row as GetCursorInput left it
        sta     $8933,y
@done:  jsr     Ot6RageClamp
        rtl
@move:  bpl     @down
        jmp     @up
@down:  jsr     Ot6RageMaxScroll
        cmp     $892b,y
        beq     @done           ; the list's end: the cursor stays
        bcc     @done
        lda     $892b,y
        inc
        sta     $892b,y
        inc     $94             ; the cursor's sound
        clc
        adc     #$03            ; the entry coming into view at the bottom
        jsr_c1  DrawRageListText
        lda     #$17
        sta     $7bc2
        phy
        jsr_c1  _c18269
        ply
        lda     $7afd
        cmp     #$04
        beq     :+
        inc
        bra     :++
:       lda     #$00
:       sta     $7afd
        jmp     @back
@up:    lda     $892b,y
        bne     :+
        jmp     @done           ; the top: the cursor stays
:
        dec
        sta     $892b,y
        inc     $94
        jsr_c1  DrawRageListText ; the entry coming into view at the top
        lda     #$18
        sta     $7bc2
        phy
        jsr_c1  _c18269
        ply
        lda     $7afd
        beq     :+
        dec
        bra     :++
:       lda     #$04
:       sta     $7afd
@back:  lda     #$03
        sta     $7ba8
        lda     #$1e            ; the scroll states return to the Rage list
        sta     $7bc3
        jmp     @done
.endproc

; [ the highlighted rage's cell ]  out: x = scroll + row of the active slot.
.proc Ot6RageEntryX
        .a8
        .i16
        phy
        ldy     $62ca
        lda     $892b,y
        clc
        adc     $8933,y
        longa
        and     #$00ff
        tax
        shorta
        ply
        rtl
.endproc

; [ one Rage row: Lore's layout ]
; DrawRageListText (C1) jsl's here with a = the entry (0-7); the row is built
; into w7e5755 as Dance's is: three blanks (the cursor's place), the font
; (white, or grey when GAU cannot pay the price, Ot6RageRowGrey), the rage's
; name ($18), the end.  An empty cell ($ff) draws blanks.
; a8/i16, db = $7e.  clobbers a.
.proc Ot6RageRowBuild
        php
        sep     #$20
        rep     #$10
        .a8
        .i16
        phx
        longa
        and     #$0007
        tax
        shorta
        lda     #$05
        sta     $5755           ; +0: blanks
        lda     #$03
        sta     $5756           ; +1: three (Lore's)
        lda     #$04
        sta     $5757           ; +2: font command
        lda     #$18
        sta     $5759           ; +4: the rage's name
        lda     a:$257e,x
        sta     $575a           ; +5: its id
        stz     $575b           ; +6: end
        jsl     Ot6RageRowGrey  ; -> $04 grey / $00 white ($ff: white)
        ora     #$21
        sta     $5758           ; +3: the font
        plx
        plp
        rtl
.endproc

; [ the side window's price: the flat one on a rage, 0 on an empty cell ]
; a8/i16, db = $7e.  preserves x and y.
.proc Ot6RageNeedSet
        .a8
        .i16
        phx
        jsl     Ot6RageEntryX
        lda     a:$257e,x
        cmp     #$ff
        beq     @zero
@ragecost:                      ; (mutant_rom.py's seam)
        jsl     Ot6RageCost
        bra     @set
@zero:  lda     #$00
@set:   sta     $6178
        plx
        rts
.endproc

; [ UpdateMenuState_1e's end: the cursor, the scroll bar, the price ]
; Lore's cursor x ($08), the row's y (ListCursorYPosTbl), the scroll bar as
; the kit window draws it, and the side window's price.  in: y = the slot.
; a8/i16, db = $7e.  preserves y.
.proc Ot6RageCursorOut
        .a8
        .i16
        jsr     Ot6RageNeedSet
        lda     #$08
        sta     $88e4           ; w7e88e3+1: x
        lda     $8933,y
        longa
        and     #$0003
        tax
        shorta
        lda     f:ListCursorYPosTbl,x
        sta     $88e5           ; w7e88e3+2: y
        inc     $88e3
        jsr     Ot6RageMaxScroll
        beq     @none           ; the list fits the window: no bar
        sta     $36
        dec
        asl
        longa
        and     #$00ff
        tax
        lda     f:Ot6KitBarStep,x
        sta     $2e
        shorta
        phy
        lda     $892b,y
        jsr_c1  _c1898f
        ply
@none:  rtl
.endproc

; ------------------------------------------------------------------------------
; [ the Magic list's esper row: the side window's price ]
;
; Up from the Magic list's first row opens the esper's summon window (menu
; state $16), which covers the side window's first two lines, the caster's MP
; and the price, and leaves the label under them: the box read "Needed" alone
; (the v0.63 World of Balance audit).  While it is up the price line goes to
; the label's row instead ($6b37, where FF6's Japanese layout kept it) and
; shows the esper's price; back in the Magic list (state $0e) the label is
; written there again.
; ------------------------------------------------------------------------------

; UpdateMenuState_16's tail (`lda #$38 / sta w7e88e3+1`, the cursor's x): first
; w7e6178 = the esper row's price (row 0 of the caster's Magic list, +3, the
; number the row shows), for Ot6NeedLine.  a8/i16, db = $7e.  preserves x, y.
.proc Ot6SummonNeed
        .a8
        .i16
        phx
        lda     $62ca
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        lda     f:CharSpellListPtrs,x
        tax
        shorta
        lda     $2091,x         ; row 0's price
        sta     $6178
        plx
        lda     #$38
        sta     $88e4           ; w7e88e3+1
        rtl
.endproc

; _c2ab8a's second line's address (nmi): $6af7, the price's own row, or $6b37
; under the summon window; in the Magic list "Needed" goes back on $6b37 first,
; over a price the summon window left there.  db = 0, a8/i16; in: a = the
; DMA-enable bit, y = the line's size (the caller's next two stores).
; Preserves a and y; clobbers x.
.proc Ot6NeedDest
        .a8
        .i16
        pha
        lda     f:$7e7bc2
        cmp     #$16
        beq     @summon
        cmp     #$0e
        bne     @plain
@needed:                        ; (mutant_rom.py's seam: a bra to @plain)
        ldx     #$6b37          ; the Magic list: "Needed" on its row
        stx     hVMADDL
        sty     hDMA7::SIZE
        ldx     #.loword(Ot6NeededLine)
        stx     hDMA7::ADDR
        lda     #^Ot6NeededLine
        sta     hDMA7::ADDR_B
        lda     #$80
        sta     hMDMAEN
        lda     #$7e
        sta     hDMA7::ADDR_B
@plain: ldx     #$6af7
        bra     @set
@summon:
        ldx     #$6b37
@set:   stx     hVMADDL
        pla
        rtl
.endproc

; the label's seven words at $6b37, as the Magic window draws them
Ot6NeededLine:
        .word   $00ff, $0216, $0217, $0217, $0218, $0217, $0218

.segment "ot6_code"
