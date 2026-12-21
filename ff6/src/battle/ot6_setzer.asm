; ------------------------------------------------------------------------------
; Setzer's kit: the Slot submenu (Setzer's table), Coin Toss, Hired Help and
; the divine Jackpot
;
; The reels themselves (the boost-tiered rig) are in ot6_slot.asm; this file
; is everything around them.  Design and rulings: docs/design/kits.md,
; "Setzer -- Gambler/Merchant".
; ------------------------------------------------------------------------------
;
; The command slot, and why this is a submenu behind Slot.
;
; Setzer's command rows are FIGHT, SLOT, MAGIC, ITEM (char_prop.asm), and the
; battle menu is four rows wide, so like Locke he has no spare slot, and his
; third row is the Magic an Esper gives him, which kits.md's row-sharing rule
; never sacrifices.  Slot is his signature and rung one of his ladder, so the
; ladder goes behind the Slot row, the shape Ot6ThiefListOpen gave Steal:
; OpenCmdMenuTbl[$0f] opens a Tools-shell list whose first row is Slot itself.
;   * Slot's row confirms into the reels (Ot6SetzerConfirm): the Tools window
;     closes the way a B press closes it and the slot window opens from the
;     command window as it always has, so the reels, their boost ladder
;     (ot6_slot.asm) and their commit are untouched.
;   * the other three rows take the thief arm: target select, with the row id
;     riding w7e7a85 into $2bb0 as the queued attack byte under command $0f.
;     FixPlayerAttack would map that byte through SlotAttackTbl as a reel
;     result; Ot6SlotKitRow keeps the row id instead, and Cmd_0f's head
;     (Ot6SetzerExec) runs the row.
;   * the Coin Toss relic's Slot -> GP Rain rewrite (RelicCmdTbl) still lands
;     on command $18, whose OpenCmdMenuTbl slot is target select: a Setzer
;     wearing it gets vanilla GP Rain and no table, as a gloved Locke gets
;     Capture and no thief list.
;   * a Gogo with the Slot command opens the same table (#547: each command
;     he picks opens its owner's whole kit; ot6_gogo.asm): his level prices
;     the coins, his own pending boost buys the tosses, hires and Jackpot,
;     and the hires walk in where he stood.
;
; The row ids are AttackName pad slots, as the thief rows' are: $59-$5c are
; the last four of the empty pad after Joker Doom ($55) and the thief rows
; ($56-$58).  SwdTech draws its names from BushidoName, so the pad is free for
; names, but $59-$5c are also SwdTech's attack ids, and Ot6Oblivion keys
; Cleave on $5c by the attack id alone ($3a7d).  So the Slot row, which only
; ever confirms into the reels and never queues, takes $5c, and the three
; rows that do queue take $59-$5b.  None of them is a reel result
; (SlotAttackTbl: $94 $43 $ff $80 $7f $81 $fe).
OT6_SETZER_COIN    = $59        ; Coin Toss
OT6_SETZER_HIRE    = $5a        ; Hired Help
OT6_SETZER_JACKPOT = $5b        ; Jackpot (divine)
OT6_SETZER_SLOT    = $5c        ; Slot: the reels
OT6_JACKPOT_ROLLS  = 2          ; Jackpot's rolls a throw, at the full boost

OT6_CHAR_SETZER    = $09

; Jackpot is learned on Setzer's return in the World of Ruin: event switch
; $00ca, which the Kohlingen inn scene sets when he joins there
; (event_main.asm `switch $00CA=1`, the scene's last line) and nothing else
; sets.  Switch n is bit (n & 7) of $1e80 + (n >> 3).
OT6_JACKPOT_SW     = $1e80 + ($ca >> 3)
OT6_JACKPOT_BIT    = 1 << ($ca & 7)

; the coins' rates: gil per level, one toss or one hire (the boost buys more
; of them, each at this price)
OT6_COIN_RATE      = 30         ; Coin Toss and GP Rain (vanilla's level x 30)
OT6_HIRE_RATE      = 50         ; Hired Help

; ------------------------------------------------------------------------------

; [ open Slot as Setzer's table, the twin of Ot6ThiefListOpen ]
;
; Rows in the left column only (cells 0/6/12/18), right column $ff, so the
; window renders one clean column of up to four.  Per row: Index = the id
; above, Qty = the MP price as of this open (Jackpot's 99; the others are 0
; and draw blank), Flags = the row's own targeting byte, which the Tools
; confirm copies into w7e7a84 in place of the command's (BattleCmdProp[$0f]
; is MENU): Coin Toss takes GP Rain's own $6a (ONE_SIDE | INIT_GROUP |
; MULTI_TARGET | ENEMY, battle_cmd_prop.asm), Hired Help and Jackpot Steal's
; $43 (MANUAL | ONE_SIDE | ENEMY).  The Slot row's flags are never read.
; Jackpot's row is there once it is learned (OT6_JACKPOT_SW).
;
; entry: jsl from the C1 stub, db=$7e, a8/i16.  out: carry set = the table is
; built (the stub opens the Tools shell), carry clear = neither Setzer nor
; Gogo (the stub opens the reels).  clobbers a/x/y.
.proc Ot6SetzerListOpen
        .a8
        .i16
        lda     $62ca           ; the active character's slot -> entity
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        lda     $3ed8,x         ; character id
        cmp     #OT6_CHAR_SETZER
        beq     @table
        cmp     #OT6_CHAR_GOGO  ; #547: a Gogo with Slot gets the table too
        beq     @table          ;   (ot6_gogo.asm)
        clc                     ; anyone else: the reels, as before
        rtl
@table: ldx     #$0000
@pad:   lda     #$ff
        sta     $4005,x         ; wItemList::Index: empty = blank + unselectable
        stz     $4006,x         ; Qty 0: draws two blanks
        inx
        inx
        inx
        cpx     #$0018          ; 8 cells * 3 bytes
        bcc     @pad
        ; --- row 0: Slot (offset 0) ---
        lda     #OT6_SETZER_SLOT
        sta     $4005
        stz     $4006
        stz     $4007
        ; --- row 1: Coin Toss (offset 3: one entry per row, #573) ---
        lda     #OT6_SETZER_COIN
        sta     $4008
        jsl     Ot6SetzerCost
        sta     $4009
        lda     #$6a            ; GP Rain's targeting: the enemy side
        sta     $400a
        ; --- row 2: Hired Help (offset 6) ---
        lda     #OT6_SETZER_HIRE
        sta     $400b
        jsl     Ot6SetzerCost
        sta     $400c
        lda     #$43            ; MANUAL|ONE_SIDE|ENEMY: one enemy
        sta     $400d
        ; --- row 3: Jackpot (offset 9), once learned ---
        lda     OT6_JACKPOT_SW
        and     #OT6_JACKPOT_BIT
        beq     @shown
        lda     #OT6_SETZER_JACKPOT
        sta     $400e
        jsl     Ot6SetzerCost
        sta     $400f
        lda     #$43
        sta     $4010
@shown: ; --- Config>Cursor honored as Blitz/Bushido/Tools/thief do, the
        ; cursor kept on a listed row: Jackpot's cell is empty until it is
        ; learned, and a remembered cursor (or Down) must not rest there
        ; (Ot6ThiefClamp here, Ot6ToolsCursorStore after a move) ---
        ldy     $62ca
@setzerclamp:
        jsl     Ot6ThiefClamp   ; (mutant_rom.py's seam)
        stz     $7ba5           ; force MakeToolsList_04 to re-init the window
        lda     #$04
        sta     $7b9e           ; the tools state machine's draw phase
        lda     #$04
        sta     $6168           ; w7e6168 = 4: setzer mode (1 blitz, 2
        sec                     ;   bushido, 3 thief)
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the MP price of a row of Setzer's table ]
;
; Jackpot is 99, the shared ultimate ceiling (kits.md: each character with an
; ultimate pays 99).  Slot is unpriced, as it has always been, and Coin Toss
; and Hired Help are paid in gil, not MP (Ot6CoinGil).  Flat at every boost
; level: the command is in Ot6BoostDmg's gate, so nothing under it is
; multiplied and nothing under it escalates.  Every other id (a reel's
; mapped attack in $3a7b at queue time, an empty cell) is 0.
; Pure leaf: id in A, price in A; preserves X and Y.  a8, either index width.
.proc Ot6SetzerCost
        .a8
        cmp     #OT6_SETZER_JACKPOT
        bne     @free
        lda     #99
        rtl
@free:  lda     #$00
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the rate a coin row pays per level: Hired Help 50, Coin Toss 30 ]
; in: A = row id.  out: A = gil per level.  preserves X and Y.
.proc Ot6CoinRate
        .a8
        cmp     #OT6_SETZER_HIRE
        bne     @coin
        lda     #OT6_HIRE_RATE
        rtl
@coin:  lda     #OT6_COIN_RATE
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ one throw's or one hire's gil: rate x level ]
;
; GP Rain's own price is the thrower's level x 30 (AttackerEffect_51) and its
; damage is twice the gil thrown, split over the targets; Hired Help's fee is
; level x 50, twice it the hit.  The boost never makes one dearer: it buys
; more of them -- another toss or another hire a point, one pass of the
; action each (Ot6SetzerEffect; the relic's GP Rain, Ot6RainPasses), each
; paying this price when it lands (owner, 2026-10-02: boost pays through
; more hits, so a point never runs into the 9,999 cap on one hit).  A
; monster's GP Rain is vanilla's.  At the ceiling (L99, rate 50) 4,950, so
; the damage, twice it, cannot wrap.
;
; The one price authority: the row's grey (through Ot6CoinTotal), the
; confirm's refusal (the same grey) and the gil each pass takes
; (Ot6CoinPrice) all come through here, so they cannot disagree.
;
; in: A = the rate (gil per level), X = the payer's entity offset, db=$7e, a8,
; either index width.  out: the price in the whole 16-bit accumulator (B:A),
; a8 and the caller's index width.  preserves X and Y.
.proc Ot6CoinGil
        .a8
        php
        longi
        .i16
        phx
        phy
        pha                     ; [1,s] the rate
        lda     $3b18,x         ; the payer's level
        longa
        .a16
        and     #$00ff
        xba                     ; the level in the high byte: its bits leave
        tay                     ;   from the top as the product grows below
        lda     $01,s
        and     #$00ff
        pha                     ; [1,s] rate16, [3,s] rate
        tya
        ldy     #$0008
@mul:   asl
        bcc     :+
        clc
        adc     $01,s
:       dey
        bne     @mul
        tay                     ; Y = level x rate (at most 99 x 50 = 4,950)
        pla                     ; drop rate16
        shorta
        .a8
        pla                     ; drop the rate
        longa
        .a16
        tya
        shorta                  ; C = the price (B keeps the high byte)
        .a8
        ply
        plx
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the gil a coin row's whole action takes, at the pending boost ]
;
; Coin Toss and Hired Help alike: one price a pass and 1 + boost passes
; (Ot6SetzerEffect adds the boost to the action's attack count, and each pass
; that finds a body pays at AttackerEffect_51), so the purse must hold them
; all.  At the ceilings (L99, rate 50, four passes) 19,800.
; in: A = the row id, X = the payer's entity offset, a8, i16.  out: the gil
; in the 16-bit accumulator (B:A), a8.  preserves X and Y.
.proc Ot6CoinTotal
        .a8
        .i16
        phy
        pha                     ; [1,s] the row
        jsl     Ot6CoinRate
        jsl     Ot6CoinGil      ; C = one throw's / one hire's gil
        tay                     ; Y = it (all 16 bits under i16)
        pla                     ; the row (either coin row: 1 + boost passes)
        lda     OT6_BOOST_REVEALED,x
        and     #$03
        beq     @one            ; one hire
        cmp     #$02
        bcc     @two            ; 1 BP: two fees
        beq     @three          ; 2 BP: three fees
        longa                   ; 3 BP: four fees
        .a16
        tya
        asl
        asl
        bra     @sum
@three: .a8
        longa
        .a16
        tya
        asl
        phy
        clc
        adc     $01,s           ; two fees + one
        ply
        bra     @sum
@two:   .a8
        longa
        .a16
        tya
        asl
@sum:   tay
        shorta
        .a8
@one:   longa
        .a16
        tya
        shorta                  ; C = the gil (B keeps the high byte)
        .a8
        ply
        rtl
.endproc

; [ does the party's purse hold this price? ]
; in: the price in the 16-bit accumulator (B:A).  out: carry set = yes.
; preserves X and Y and the accumulator; a8 on return.  db=$7e.
.proc Ot6PurseHolds
        php
        longa
        .a16
        pha                     ; [1,s] the price
        lda     $1862           ; the gil's high byte (and the byte after it)
        and     #$00ff
        bne     @yes            ; 65,536 gil or more: any price fits
        lda     $1860           ; the gil's low word
        cmp     $01,s           ; carry set iff gil >= price
        bcs     @yes
        pla
        plp
        clc
        rtl
@yes:   pla
        plp
        sec
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the setzer arm of Ot6BushidoRowGrey: a row the purse or the battle refuses ]
;
; Ot6BushidoRowGrey's shape, its fourth mode: a second grey reason on top of
; Ot6AbilityGrey's MP one, read by the row's colour (Ot6BlitzRowDecorate) and
; by the confirm's refusal (Ot6KitConfirmMP), so a greyed row is a refused row.
;   Coin Toss, Hired Help: the purse cannot pay the row's gil at the boost
;     pending now (a boost pressed with the window up re-stages the rows, so
;     the grey follows R and L);
;   Jackpot: fewer than three points pending.  A divine's one gate is a
;     full 3-BP boost (kits.md "Divines"); a boost pressed or taken back with
;     the window up re-stages the row, so the grey follows R and L.
; a8/i16.  in: A = the MP grey ($00/$04), Y = the row's wItemList offset.
; out: A = A | ($04 if refused).  preserves X and Y.  Reached by jml from
; Ot6BushidoRowGrey, so the rtl returns to its caller.
.proc Ot6SetzerRowGrey
        .a8
        .i16
        pha                     ; [1,s] the MP grey
        phx
        lda     $62ca           ; the caster's slot -> entity
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        lda     $4005,y         ; the row
        cmp     #OT6_SETZER_JACKPOT
        beq     @divine
        cmp     #OT6_SETZER_HIRE
        beq     @coins
        cmp     #OT6_SETZER_COIN
        bne     @white          ; Slot, an empty cell: the MP grey only
@coins: jsl     Ot6CoinTotal    ; the whole action's gil at the pending boost
        jsr     Ot6GilLine      ; ... as the side window shows it
        jsl     Ot6PurseHolds
        bcs     @white
        bra     @grey
@divine:
        lda     OT6_BOOST_REVEALED,x
        cmp     #$03            ; a full boost pending?
        bcs     @white
@grey:  plx
        pla
        ora     #$04            ; magic's disabled bit ($21|$04 = $25)
        rtl
@white: plx
        pla
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a gil row's price, as the side window's line ]
;
; The side window's second line is seven cells, "nn MP" for every other row.
; Coin Toss and Hired Help draw what the whole action takes from the purse at
; the boost pending (Ot6CoinTotal, the number the grey asks the purse for):
; "930 GP", up to four digits in cells 0-3 and "GP" in 5-6; a fifth digit
; (19,800 is the most) takes the space.  Built here, as the row is drawn or
; re-drawn for a boost, into the row's own seven words (OT6_GILLINE), so the
; nmi only copies them (Ot6NeedLine).  The tiles are the window font's: a
; digit $0208 up, "G" $021b (_c23fcb's first spare tile), "P" $021a, a blank
; $00ff.
; jsr from Ot6SetzerRowGrey.  in: the gil in the 16-bit accumulator (B:A),
; Y = the row's wItemList offset, a8/i16, db=$7e.  Preserves the accumulator,
; X and Y.
OT6_NEED_BP    = $fa            ; $fb-$fd: 1 to 3 Boost Points (#592)
OT6_NEED_COIN  = $fe            ; w7e6178 on a gil row: above every MP price (the
OT6_NEED_HIRE  = $ff            ;   highest is Step Mine's, the play clock's, up to
                                ;   199; an empty cell's is 0)
.assert OT6_NEED_HIRE - OT6_NEED_COIN = OT6_SETZER_HIRE - OT6_SETZER_COIN, error, "the gil marks must follow the rows' ids"

; one digit: A = what is left, X = the cell; [1,s] = what a zero draws
.macro ot6_gil_digit pow
        .local  sub, have, put
        ldy     #$0208
sub:    cmp     #pow
        bcc     have
        sbc     #pow
        iny
        bra     sub
have:   pha                     ; [1,s] what is left, [3,s] a zero's tile
        lda     $03,s
        cpy     #$0208
        beq     put
        lda     #$0208          ; a digit: the zeros after it are drawn
        sta     $03,s
        tya
put:    sta     OT6_GILLINE,x
        inx
        inx
        pla
.endmac

.proc Ot6GilLine
        .a8
        .i16
        phx
        phy
        longa
        .a16
        pha                     ; the gil, for the caller
        ldx     #$0000
        lda     $4005,y
        and     #$00ff
        cmp     #OT6_SETZER_HIRE
        bne     :+
        ldx     #OT6_GILLINE_LEN
:       lda     #$00ff
        sta     OT6_GILLINE+8,x ; the space (the ones, with five digits)
        lda     #$021b
        sta     OT6_GILLINE+10,x
        lda     #$021a
        sta     OT6_GILLINE+12,x
        lda     $01,s
        pea     $00ff           ; [1,s] a zero draws blank until a digit has
        cmp     #10000
        bcc     four
        ot6_gil_digit 10000
four:   ot6_gil_digit 1000
        ot6_gil_digit 100
        ot6_gil_digit 10
        clc
        adc     #$0208
        sta     OT6_GILLINE,x
        pla
        pla                     ; the gil
        shorta
        .a8
        ply
        plx
        rts
.endproc

; [ the side window's price line, each frame ]
;
; nmi_player_mp_set's second half (btlgfx, C1; it was vanilla's digit loop):
; the highlighted entry's price into the line's seven cells (w7e5d15 + 14).
; w7e6178 is the MP price, or the mark of a gil row, whose cells Ot6GilLine
; has made, or of a row grey for want of Boost Points (OT6_NEED_BP + 1 to 3,
; Ot6KitNeedMark).  Every list that shows a price stores w7e6178 itself, so a
; mark cannot outlive its list.
; jsl, in the nmi.  a8/i16, db=$7e, d=0.  Clobbers a, x and y; out a8, B = 0.
.proc Ot6NeedLine
        .a8
        .i16
        lda     $6178
        cmp     #OT6_NEED_BP+1
        bcs     @mark
        longa
        .a16
        and     #$00ff
        ldx     #$0208
@hund:  cmp     #100
        bcc     :+
        sbc     #100
        inx
        bra     @hund
:       ldy     #$0208
@tens:  cmp     #10
        bcc     :+
        sbc     #10
        iny
        bra     @tens
:       cpx     #$0208
        bne     :+
        ldx     #$00ff          ; no hundreds: blank, and no tens either
        cpy     #$0208
        bne     :+
        ldy     #$00ff
:       stx     $5d15+$0e
        sty     $5d15+$10
        clc
        adc     #$0208
        sta     $5d15+$12
        lda     #$00ff
        sta     $5d15+$14
        sta     $5d15+$1a
        lda     #$0219          ; "MP"
        sta     $5d15+$16
        inc     a
        sta     $5d15+$18
        shorta0
        rtl
        .a8
@mark:  cmp     #OT6_NEED_COIN
        bcs     @gil
        sbc     #OT6_NEED_BP-1  ; (carry clear) the points: "  n BP ", as a
        longa                   ;   price of one digit stands (#592)
        .a16
        and     #$00ff
        ora     #$0208
        sta     $5d15+$12       ; ($0208 is 0: 1-3 points)
        lda     #$00ff
        sta     $5d15+$0e
        sta     $5d15+$10
        sta     $5d15+$14
        sta     $5d15+$1a
        lda     #$0213          ; "B" (_c23fcb)
        sta     $5d15+$16
        lda     #$021a
        sta     $5d15+$18
        shorta0
        rtl
        .a8
@gil:   ldx     #$0000
        lsr                     ; $fe Coin Toss, $ff Hired Help
        bcc     :+
        ldx     #OT6_GILLINE_LEN
:       longa
        .a16
.repeat 7, i
        lda     OT6_GILLINE+i*2,x
        sta     $5d15+$0e+i*2
.endrep
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a confirmed row of Setzer's table: Slot spins the reels, the rest target ]
;
; Called by the Tools-shell confirm (UpdateMenuState_30) in setzer mode, after
; Ot6KitConfirmMP has passed the row.  A kit row returns carry set and C1 takes
; the thief arm.  The Slot row is chained on to the reels: the Tools window is
; closed exactly as CloseToolsWindow closes it (window animation $21, the mode
; flag dropped), but the state that follows the close animation is $06,
; OpenSlotWindow, instead of $05, the command window -- the state the command
; window itself would go to had the player picked Slot there.  The queue row
; already holds command $0f (OpenCmdMenu wrote it when the table opened), and
; w7e7ba5 is cleared so the slot window inits itself as it does when opened
; from the command window.
;
; in: X = the picked cell's wItemList offset (_c18470's), db=$7e, a8, either
; index width.  out: carry set = a kit row (target select), clear = the reels
; are on their way.  preserves X and Y.
.proc Ot6SetzerConfirm
        .a8
        lda     $4005,x         ; the picked row
        cmp     #OT6_SETZER_SLOT
        beq     @reels
        sec                     ; Coin Toss, Hired Help, Jackpot: target select
        rtl
@reels: stz     $6168           ; leave setzer mode, as CloseToolsWindow does
        stz     $7ba5           ; the slot window inits itself
        lda     #$12
        sta     $7bf0           ; window animation $12: close the kit window (Lore's since #573)
        lda     #$01
        sta     $7bc2           ; wait for the animation ...
        lda     #$06
        sta     $7bc3           ; ... then OpenSlotWindow
        stz     $7bc4
        stz     $7bc5
        clc
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ FixPlayerAttack's Slot arm: a row of Setzer's table maps to no reel ]
;
; Vanilla reads a queued Slot action's attack byte as a reel result index and
; maps it through SlotAttackTbl.  A row id from the table is not one: keep it.
; in: A = the command ($0f), B = the queued attack byte.  out: carry set = a
; kit row (FixPlayerAttack skips the reel mapping), clear = a reel result.
; preserves A and B, X and Y.
.proc Ot6SlotKitRow
        .a8
        xba
        cmp     #OT6_SETZER_COIN
        bcc     @reel
        cmp     #OT6_SETZER_JACKPOT+1
        bcs     @reel
        xba
        sec
        rtl
@reel:  xba
        clc
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ Cmd_0f's head: is this action a row of Setzer's table? ]
;
; Records the row in OT6_SETZERROW (0 for a reel spin) for the two effect
; hooks below, and for a row sets attack name type 0, so the banner prints
; AttackName[$b6 - $51], the row's own name (ExecCmd $ff-filled $3412, so a
; reel spin's own banner logic is untouched).  The answer is the command whose
; targeting the row borrows for InitTarget at execution (a target that died
; since the menu is re-chosen by these rules): Coin Toss GP Rain's ($18, the
; enemy side), Hired Help and Jackpot Steal's ($05, one enemy).
;
; entry: jsl from Cmd_0f, a8/i8, db=$7e, y = the attacker.  out: carry set = a
; kit row, A = that targeting command; carry clear = a reel spin, vanilla.
; preserves x and y.
.proc Ot6SetzerExec
        .a8
        lda     $b6             ; the queued attack byte
        cmp     #OT6_SETZER_COIN
        bcc     @reel
        cmp     #OT6_SETZER_JACKPOT+1
        bcs     @reel
        sta     f:$7e0000+OT6_SETZERROW
        stz     $3412           ; attack name type 0: the row's name
        cmp     #OT6_SETZER_HIRE
        bne     :+
        jsr     Ot6HirePoseSave ; the slot's pose, put back after the last hire
:       cmp     #OT6_SETZER_COIN
        bne     @single
        lda     #$18            ; GP Rain's targeting
        sec
        rtl
@single:
        lda     #$05            ; Steal's targeting: one enemy
        sec
        rtl
@reel:  lda     #$00
        sta     f:$7e0000+OT6_SETZERROW
        clc
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a kit row's attack: the props, and the attacker effect that pays it ]
;
; After InitTarget (_c2298d: can't-dodge set, level, hit rate and the effect
; cleared).  Power 1 so CalcTargetDmg does not skip the attack (Cmd_18's own
; `inc $11a6`), no element, damage modification off (GP Rain's and the dice'
; own `stz $3414`), and $11a2 = $60, GP Rain's ignore-defense and don't-split
; (the coins' split over the targets is the effect's own divide).  Then:
;   Coin Toss, Hired Help: GP Rain's attacker effect $51, which takes the gil
;     (Ot6CoinPrice) and deals twice it; $b5 = $18, GP Rain's animation
;     command: Coin Toss throws its coins, and a hire's pass is drawn as
;     the hired figure (Ot6HireMark, Ot6CoinAnim).
;   Jackpot: the dice effect $09, whose Jackpot arm (Ot6JackpotDice) throws
;     the triple and sets the dice animation ($b5 = $26) itself.
; a8/i8, db=$7e.  out: A = the attacker special effect index (x2) for $11a9.
.proc Ot6SetzerEffect
        .a8
        lda     #$01
        sta     $11a6           ; power: nonzero
        stz     $11a1           ; no element
        stz     $3414           ; damage modification off
        lda     #$60
        sta     $11a2           ; ignore defense, don't split
        lda     f:$7e0000+OT6_SETZERROW
        cmp     #OT6_SETZER_JACKPOT
        beq     @rolls
        lda     OT6_BOOST_REVEALED,x    ; a coin row: the boost buys more hits
        and     #$03                    ;   -- one more pass of the attack a
@passes:                                ;   point (Ot6HitCount's counter), each
        clc                             ;   its own toss or hire, so no point is
        adc     $3a70                   ;   lost to the 9,999 cap on one hit
        sta     $3a70
        jsl     Ot6PassesAdded          ; #545: passes stay on the aim (ot6_passes.asm)
        lda     f:$7e0000+OT6_SETZERROW
        cmp     #OT6_SETZER_JACKPOT
        beq     @dice
        lda     #$18
        sta     $b5             ; GP Rain's animation command (Ot6CoinAnim)
        lda     #$a2            ; attacker special effect $51 (GP Rain)
        rtl
@dice:  lda     #$12            ; attacker special effect $09 (dice)
        rtl
@rolls: lda     #OT6_JACKPOT_ROLLS-1    ; Jackpot: the divine's full boost
        bra     @passes                 ;   buys a fixed throw of two rolls
                                        ;   (kits.md "Jackpot"); a throw
                                        ;   queued under three points rolls
                                        ;   nothing (Ot6JackpotDice)
.endproc

; ------------------------------------------------------------------------------

; [ GP Rain's gil, and the coins' break class ]
;
; Replaces AttackerEffect_51's `lda $3b18,y / xba / lda #$1e / jsr MultAB`
; (level x 30, into the 16-bit accumulator): the same product for a monster,
; and for a character Ot6CoinGil's level x rate, one toss's or one hire's,
; whatever the boost -- the boost buys passes (Ot6SetzerEffect,
; Ot6RainPasses), each paying this price.  A pass that finds no body left
; standing pays nothing: carry set, and the effect returns before TakeGil.
;
; The class (OT6_ATKCLASS), set here because nothing on GP Rain's path loads
; one (no MagicProp, no weapon, no item) and the per-target chip runs after
; this effect:
;   Coin Toss, and any character's GP Rain: ranged (coins are thrown, like
;     Setzer's cards and dice), one chip on each body it hits;
;   Hired Help: the sellsword's weapon fits the target -- the first of
;     the six classes (bit order) in the target's weakness row, or none
;     (the hit lands unkeyed);
;   a monster's GP Rain: none (it is vanilla's, and hits the party).
;
; entry: jsl from AttackerEffect_51, a8/i8, db=$7e, y = the attacker.
; out: carry clear = a body to pay for, the 16-bit price in B:A, a8; carry
; set = no body (the effect returns, nothing paid).  preserves X and Y.
.proc Ot6CoinPrice
        .a8
        tya                     ; width-neutral
        cmp     #$08
        bcs     @monster
        jsr     Ot6HireMark     ; a hire's pass: who comes ($b7), before the
                                ;   no-body return, so every pass carries it
        lda     $b8             ; ChooseTarget's mask for this pass: none
        ora     $b9             ;   left standing (the passes before felled
        bne     @aimed          ;   them all) and the pass pays nothing
        sec
        rtl
@aimed: stz     $3414           ; damage modification off, every pass: the
                                ;   later tosses of a boosted Coin Toss took
                                ;   defense and the variance without it
                                ;   (battle_cointoss: 2900 -> 1098 for two
                                ;   930-gil tosses, where 1040 is the coins')
        lda     $3a7c           ; the queued command
        cmp     #$0f
        bne     @rain           ; command $18: the Coin Toss relic's GP Rain
        lda     f:$7e0000+OT6_SETZERROW
        cmp     #OT6_SETZER_HIRE
        beq     @hire
@rain:  lda     #OT6_CLS_COIN
        sta     f:$7e0000+OT6_ATKCLASS
        lda     #OT6_COIN_RATE
        bra     @price
@hire:  jsr     Ot6HireClass
        lda     f:$7e0000+OT6_ATKCLASS  ; the sellsword's weapon fits it: the
        beq     @fam                    ;   class's weapon family as two bits
        bit     #OT6_SWORD|OT6_KATANA   ;   into $b7's cc (none 0, a blade 1,
        beq     :+                      ;   a point 2, a blow 3)
        lda     #$01
        bra     @fam
:       bit     #OT6_DAGGER|OT6_SPEAR|OT6_RANGED
        beq     :+
        lda     #$02
        bra     @fam
:       lda     #$03
@fam:   asl
        asl
        tsb     $b7
        lda     #OT6_HIRE_RATE
        bra     @price
@monster:
        lda     #$00
        sta     f:$7e0000+OT6_ATKCLASS
        lda     #OT6_COIN_RATE
@price: phx
        tyx                     ; X = the payer (Ot6CoinGil pins its own width)
        jsl     Ot6CoinGil      ; level x rate
        plx
        clc                     ; a body to pay for
        rtl
.endproc

; [ the Coin Toss relic's GP Rain: the boost buys tosses ]
;
; Cmd_18 (command $18, a character's GP Rain from the relic) calls here after
; its InitTarget: 1 + boost passes, each its own toss at level x 30, as Coin
; Toss's.  A monster's GP Rain is vanilla's single pass.
; entry: jsl, a8/i8, db=$7e, x = the attacker.  clobbers a; preserves x/y.
.proc Ot6RainPasses
        .a8
        txa                     ; width-neutral
        cmp     #$08
        bcs     @done           ; a monster: one pass
        lda     OT6_BOOST_REVEALED,x
        and     #$03
        clc
        adc     $3a70
        sta     $3a70
        jsl     Ot6PassesAdded  ; #545: tosses stay on the group
@done:  rtl
.endproc

; [ Hired Help's class: the first of the six the target is weak to ]
; $b9 = the monster half of the target mask (ChooseTarget has run).  a8, any
; index width.  writes OT6_ATKCLASS; preserves X and Y.
.proc Ot6HireClass
        .a8
        phx
        php
        longi
        .i16
        ldx     #$0008
        lda     $b9             ; monster mask (slots 0-5)
        beq     @none           ; a character target: no class
@mon:   lsr
        bcs     @have
        inx
        inx
        cpx     #$0014
        bcc     @mon
@none:  lda     #$00
        bra     @sto
@have:  lda     OT6_BP_CLASS,x  ; the monster's class weaknesses: the
        and     #OT6_CLASSES    ;   lowest bit of them (a & -a)
        beq     @none
        pha
        eor     #$ff
        inc
        and     $01,s
        sta     $01,s
        pla
@sto:   sta     f:$7e0000+OT6_ATKCLASS
        plp
        plx
        rts
.endproc

; ------------------------------------------------------------------------------

; [ Hired Help's crew: who answers this pass ]
;
; The boost buys hires, and each hire is somebody new: the 0 BP hire is a
; merchant, and every point brings the next, tougher figure (owner,
; 2026-10-02: a growing crew, not the same guy again; the top one is Shadow,
; FF6's mercenary for hire).  The pass's figure rides to the animation in
; $b7, which CmdAnim_18 reads as the script's third byte and GP Rain's own
; animation never did:
;   %1fffccLF   1   a hire (with $b6 = the Hired Help row, Ot6CoinAnim's test)
;               fff the figure: 0 merchant, 1 Imperial soldier, 2 an Imp,
;                   then the fourth hire: 3 Shadow while he is there to hire
;                   (event switch $02E3: recruited, and not left on the
;                   Floating Continent, Ot6ShadowHirable); 4 Interceptor
;                   while Shadow is in this battle's party, standing or KO'd
;                   (he can't walk in from outside it, so his dog takes the
;                   job); else 5, a Phantom
;                   Train ghost (owner, 2026-10-02: the fourth is never Shadow
;                   when Shadow could not be hired)
;               cc  the weapon's class (Ot6CoinPrice ors it in once the
;                   target is known): 0 none, 1 a blade (sword, katana),
;                   2 a point (dagger, spear, ranged), 3 a blow (blunt)
;               L   the action's last pass (Setzer comes back after it)
;               F   its first (Setzer steps out before it)
; The pass is k = boost - $3a70: Ot6SetzerEffect adds the boost to the count
; and the multi-attack loop counts it down after each pass, so the first
; pass sees the boost and the last 0.  The pending boost is charged only at
; Ot6ActionEnd, so it holds for every pass.
; in: y = the attacker (a character), a8, either index width, db=$7e.
; clobbers a; preserves x and y.
.proc Ot6HireMark
        .a8
        lda     $3a7c           ; the queued command
        cmp     #$0f
        bne     @out
        lda     f:$7e0000+OT6_SETZERROW
        cmp     #OT6_SETZER_HIRE
        bne     @out
        lda     OT6_BOOST_REVEALED,y
        and     #$03
        sec
        sbc     $3a70           ; k = boost - passes still to come
        bcs     :+
        lda     #$00            ; (more passes than the boost bought: the
:       cmp     #$04            ;   first figure; never more than the fourth)
        bcc     :+
        lda     #$03
:       pha                     ; [1,s] k
        asl
        asl
        asl
        asl
        ora     #$80
        sta     $b7             ; the figure, no class yet, no flags
        pla
        bne     :+
        lda     #$01            ; F: the first pass
        tsb     $b7
:       lda     f:$7e0000+OT6_PASSRETARGET
        and     #$40            ; #545: the hire's aim fell, so this pass,
        beq     :+              ;   which finds no one, is its last
        stz     $3a70           ;   (Ot6PassSpentHire)
:       lda     $3a70
        bne     :+
        lda     #$02            ; L: the last pass
        tsb     $b7
:       lda     $b7
        and     #$70
        cmp     #$30            ; the fourth hire, Shadow ...
        bne     @out
        jsr     Ot6ShadowFielded
        bcc     @hirable
        lda     $b7             ; ... fights in this party: Interceptor
        and     #$8f
        ora     #$40
        sta     $b7
        rts
@hirable:
        jsr     Ot6ShadowHirable
        bcs     @out            ; ... is there to hire: Shadow
        lda     $b7             ; ... is not: the ghost
        and     #$8f
        ora     #$50
        sta     $b7
@out:   rts
.endproc

; [ can Shadow be hired? ]
; Event switch $02E3 ("SHADOW initialized", $1edc bit 3) alone answers it.
; Each recruitment sets it (Sabin's scenario, the Thamasa join, the 3000 GP
; hire), and nothing clears it but the Floating Continent escape's
; Jump without him (event_main.asm _ca48c1: "switch $02F3=0 / switch
; $02E3=0"), after which no event sets it again before the ending.  So a
; Shadow who made the airship keeps it into the World of Ruin, rejoined or
; not, and stays for hire; one left behind has lost it.  ($037D, set when he
; makes the airship, adds nothing: the only World of Ruin with it clear is
; the one that Jump made, which has $02E3 clear already.)  Switch n is bit
; (n & 7) of $1e80 + (n >> 3).  a8, either index width.
; out: carry set = yes.  clobbers a; preserves x and y.
OT6_SW_SHADOW_INIT   = $1e80 + ($2e3 >> 3)
.proc Ot6ShadowHirable
        .a8
        lda     OT6_SW_SHADOW_INIT
        and     #1 << ($2e3 & 7)
        beq     @no             ; never recruited, or left behind
        sec
        rts
@no:    clc
        rts
.endproc

; [ the slot's pose at the action's start ]
; Ot6SetzerExec, a Hired Help row: SETZER's wCharGfxData $61bf/$61c0/$61c1
; (the base, secondary and override graphical actions) into OT6_HIREPOSE.
; Ot6CoinAnim writes $61c0/$61c1 back once he is home after the last hire --
; the walks and the strike leave their own there (the strike's $61c1 = 4
; outlived the action, the review of 83c38a58 found).  $61bf is kept for the
; record only: the engine moves it itself at the turn's end, as it does
; after vanilla's coins ($0B -> $06 on the kit-setzer base too).  y = the attacker (a
; character: entity x 16 = slot x 32), a8, i8, db=$7e.  preserves a, x, y.
.proc Ot6HirePoseSave
        .a8
        .i8
        pha
        phx
        tya
        asl
        asl
        asl
        asl
        tax
        lda     $61bf,x
        sta     f:$7e0000+OT6_HIREPOSE
        lda     $61c0,x
        sta     f:$7e0000+OT6_HIREPOSE+1
        lda     $61c1,x
        sta     f:$7e0000+OT6_HIREPOSE+2
        plx
        pla
        rts
.endproc

; [ is Shadow in this battle's party? ]
; Any of the four character slots holding actor 3, standing or not.  a8,
; either index width.  out: carry set = yes.  clobbers a; preserves x and y.
.proc Ot6ShadowFielded
        .a8
        phx
        php
        longi
        .i16
        ldx     #$0000
@slot:  lda     $3ed8,x         ; the slot's actor ($ff empty)
        cmp     #CHAR::SHADOW
        beq     @yes
        inx
        inx
        cpx     #$0008
        bcc     @slot
        plp
        plx
        clc
        rts
@yes:   plp
        plx
        sec
        rts
.endproc

; ------------------------------------------------------------------------------

; [ CmdAnim_18 in bank F0: GP Rain's coins, or Hired Help's crew ]
;
; Reached by jml from CmdAnim_18 (attack command $18's animation), whose
; jsr (CmdAnimTbl,x) return address is still on the stack: it leaves by
; jml to an rts in bank C1.  Not a hire (Coin Toss, the relic's GP Rain, a
; monster's): vanilla's two lines, the error walk with no target, else
; command animation $24, the coins.
;
; A hire (Ot6HireMark's $b7, third byte of the script; the row's id second):
; Setzer walks off, each hire walks in where he stood, strikes, and walks
; off again.  The figure is drawn by Setzer's own sprite slot: the battle
; graphics engine draws a character slot from that slot's graphics buffer,
; and the ROM holds the merchant, soldier, Imp, Shadow and the Phantom Train
; ghosts as full battle sprite sets (Locke's disguises, the Imp status, the
; train), so the slot is reloaded with the figure (status_pat_tfr's own
; swap, the one Imp and Morph use: $2eae,x is the graphics the slot should
; show, and LoadCharGfx loads the figure's own palette into the slot's) and
; put back after.  Every swap happens with the slot hidden (w7e61ac, the
; characters-shown mask AnimCmd_e1 drives) and out of the way:
;   * a front, back or side attack: off the screen edge behind the party,
;     OT6_HIRE_OFF px sideways (away from the enemies, the way the turn's
;     step back goes: w7e7b10);
;   * a pincer ($201f = 2): the party stands mid-screen between the two
;     sides, so sideways is into the enemies; the hires walk up the party's
;     column and off the top edge instead (Ot6HireOut).
; The strike is the Fight command's animation (FightCmdAnim) with a weapon
; chosen by figure and class (Ot6HireWeapTbl), the shape vanilla's Red Card
; desperation uses (MagicCmdAnim's $f9 arm: the script bytes rewritten,
; FightCmdAnim run).  Interceptor's pass plays his counterattack's animation
; ($fc) from where Setzer waits, out of sight, so the dog bounds in; with no
; body left it draws nothing (MagicCmdAnim's own CheckNullTarget).
;
; Each pass is its own animation command, so the walk-out belongs to the
; first and the walk-back to the last (F and L in $b7); between passes the
; slot waits out of the way, hidden, showing Setzer.  After the last, Setzer's pose
; is put back as it was at the action's start (OT6_HIREPOSE).  Nothing here
; draws a Rand: the battle's $be is left as it was; the longer action moves
; the frame clock and the ATB fill during it, so later draws move.
;
; entry: a8/i16, db=$7e, ($76) the script command, ($78) its parameters.

OT6_HIRE_OFF   = 96             ; pixels past home that a slot waits: off screen
OT6_HIRE_LIFT  = 32             ; a pincer: how far past the top edge the
                                ;   slot's base y goes (Ot6HireOut): both
                                ;   16-px tiles, from 8 px above the anchor
                                ;   to 24 below, wholly above the top edge
                                ;   whatever lift its status adds (the top
                                ;   one pinned, so the walk hides the slot:
                                ;   OT6_HIRE_PIN)
OT6_HIRE_STEP  = 8              ; pixels a walking frame (12 frames a walk)

; a pincer's walks show the slot only while no tile of it can be pinned:
; DrawCharSprite draws a slot's top tile 8 px above its anchor
; (CharSpriteData), and the anchor is the base y (w7e61b9 + w7e61c7 +
; w7e61d2) plus get_yoffset's lift ($38: Float's bob, FloatStatusOffsetTbl,
; -5 to -8; magitek, -12) plus $44 (-1 on some frames); a tile whose y is
; below -32 is pinned to $97.  So a walking slot is shown only at a base y
; no lower than OT6_HIRE_PIN plus the deepest lift its status can add
; (Ot6HireWalk), and hidden above that.
OT6_HIRE_PIN   = -32 + 8        ; the lowest anchor whose top tile stands
OT6_HIRE_BASE  = 1              ; the deepest lift: $44 alone,
OT6_HIRE_FLOAT = 8 + 1          ;   Float's deepest bob and $44,
OT6_HIRE_MAGI  = 12 + 1         ;   magitek's lift and $44

; the figures' battle graphics (CHAR_GFX); figure 4, Interceptor, has none
Ot6HireGfxTbl:
; (owner, 2026-11-17: the third figure is an Imp, not General Leo, who must
; not walk on before the grave reveals him (#552) nor beside him after)
Ot6HireImpSeam = * + 2                  ; (a seam for the negative's mutant)
        .byte   CHAR_GFX::MERCHANT, CHAR_GFX::SOLDIER, CHAR_GFX::IMP, CHAR_GFX::SHADOW
        .byte   $ff, CHAR_GFX::GHOST

; the weapon each figure swings, by family (none, a blade, a point,
; a blow): the Fight animation's weapon number, item id + 1
Ot6HireWeapTbl:
        .byte   $00+1, $0b+1, $00+1, $34+1     ; merchant: dirk, regal cutlass, dirk, mithril rod
        .byte   $0a+1, $0a+1, $1d+1, $46+1     ; soldier: mithrilblade, mithrilblade, mithril pike, morning star
        .byte   $24+1, $24+1, $24+1, $46+1     ; Imp: imp halberd, imp halberd, imp halberd, morning star
        .byte   $26+1, $2b+1, $26+1, $44+1     ; Shadow: kodachi, ashura, kodachi, flail
        .byte   $00, $00, $00, $00             ; (Interceptor: his own animation)
        .byte   $00+1, $0a+1, $1d+1, $4a+1     ; ghost: dirk, mithrilblade, mithril pike, bone club

; the slot's bit in w7e61ac, by slot
Ot6HireBitTbl:
        .byte   $01, $02, $04, $08

; [ a strike's animation, the slot's step-back flag kept ]
; w7e61ae (a byte a slot): the Fight animation's forward step sets it
; (_c1b86b) and the turn's step back (GfxCmd_0d) moves every slot that has
; it back 24 px.  The hire walks off from wherever the strike left it and
; Setzer walks back to his own home, so the step back must not move him
; again: the flag is put back as it was around the strike, the shape
; vanilla's Jump command animation uses (inc w7e61ae / FightCmdAnim /
; stz w7e61ae).  a8/i16, db=$7e.  clobbers a and y.
.macro hire_strike target
        ldy     #$0001
        lda     ($78),y         ; the attacker's slot
        longa
        and     #$0003
        tay
        shorta
        lda     $61ae,y         ; w7e61ae
        pha
        phy
        jsr_c1  target
        ply
        pla
        sta     $61ae,y
.endmacro

.proc Ot6CoinAnim
        .a8
        .i16
        ldy     #$0002
        lda     ($76),y         ; the attack byte: the Hired Help row?
        cmp     #OT6_SETZER_HIRE
        bne     @rain
        lda     ($78)
        bmi     @rain           ; a monster's GP Rain
        iny
        lda     ($76),y         ; Ot6HireMark's byte
        bmi     @hire
@rain:  jsr_c1  NullTargetAnim
        bcc     @done
        lda     #$24            ; command animation $24: the coins
        jml     f:_c1bbe1
@done:  jml     f:GfxCmd_00     ; an rts in bank C1

@hire:  pha                     ; [1,s] the mark
        lda     $201f           ; the battle's arrangement
        cmp     #$02
        beq     :+
        lda     #$00            ; front, back or side: sideways
:       sta     OT6_HIREAXIS    ; (2, a pincer: up)
        ldy     #$0001
        lda     ($78),y         ; the attacker's slot
        and     #$03
        longa
        and     #$0003
        asl
        asl
        asl
        asl
        asl
        tax                     ; X = the slot's wCharGfxData offset
        shorta
        jsr     Ot6HireCoord    ; home: where Setzer stood (the first pass),
        pha                     ;   [1,s] home, [3,s] the mark
        shorta0
        lda     $03,s
        lsr
        bcs     @first
        longa                   ; a later pass: the slot waits out of the way,
        lda     #$0000          ;   so home is back from it
        jsr     Ot6HireOut
        eor     #$ffff
        inc
        clc
        adc     $01,s
        sta     $01,s
        shorta0
        bra     :+
@first: longa                   ; the first: Setzer steps out
        lda     $01,s
        jsr     Ot6HireOut
        tay
        shorta0
        lda     #$03            ; walking away from the enemies
        jsr     Ot6HireWalk
        lda     #$00
        jsr     Ot6HireShow     ; out of sight, hidden too until a hire comes
:       lda     $03,s
        and     #$70
        cmp     #$40
        bne     :+
        jmp     @dog
:       lsr
        lsr
        lsr
        lsr
        phx
        tax
        lda     f:Ot6HireGfxTbl,x
        plx
        jsr     Ot6HireSwap     ; the figure, out of sight
        pha                     ; [1,s] the slot's own graphics, [2,s] home, [4,s] the mark
        lda     #$01
        jsr     Ot6HireShow
        longa
        lda     $02,s
        tay
        shorta0
        lda     #$02            ; walking toward them: the hire walks in
        jsr     Ot6HireWalk
        jsr_c1  CheckNullTarget ; carry clear: nobody left to strike
        bcc     @out
        ldy     #$0002
        lda     ($76),y
        pha                     ; [1,s] byte 2
        iny
        lda     ($76),y
        pha                     ; [1,s] byte 3, [2,s] byte 2, [3,s] gfx, [4,s] home, [6,s] mark
        lda     $06,s
        and     #$7c            ; 0fffcc00: (figure x 4 + class) x 4
        lsr
        lsr
        phx
        tax
        lda     f:Ot6HireWeapTbl,x
        plx
        sta     ($76),y         ; the weapon (byte 3)
        dey
        lda     #$00
        sta     ($76),y         ; the right hand (byte 2)
        phx
        longa
        lda     $61d4,x
        pha                     ; the x offset before the strike
        shorta0
        hire_strike FightCmdAnim        ; the strike
        longa
        pla
        tay
        shorta0
        plx
        lda     OT6_HIREAXIS    ; a pincer walks off upward, so the strike's
        beq     :+              ;   step forward is stepped back here
        stz     OT6_HIREAXIS    ;   (sideways, the walk-out takes it)
        lda     #$03
        jsr     Ot6HireWalk
        lda     #$02
        sta     OT6_HIREAXIS
:       ldy     #$0003
        pla
        sta     ($76),y
        dey
        pla
        sta     ($76),y
@out:   longa                   ; the hire leaves (from wherever the strike
        lda     $02,s           ;   left it: the Fight animation steps
        jsr     Ot6HireOut      ;   forward)
        tay
        shorta0
        lda     #$03            ; walking away from the enemies
        jsr     Ot6HireWalk
        lda     #$00
        jsr     Ot6HireShow
        pla                     ; the slot's own graphics
        jsr     Ot6HireSwap
        bra     @back

@dog:   lda     ($78)
        pha                     ; [1,s] the flags, [2,s] home, [4,s] the mark
        ora     #$10            ; no pre-magic swirl
        sta     ($78)
        ldy     #$0002
        lda     ($76),y
        pha                     ; [1,s] byte 2
        lda     #$fc            ; Interceptor's counterattack
        sta     ($76),y
        phx
        hire_strike MagicCmdAnim
        plx
        ldy     #$0002
        pla
        sta     ($76),y
        pla
        sta     ($78)

@back:  lda     $03,s           ; [1,s] home, [3,s] the mark
        and     #$02
        beq     :+              ; not the last pass: Setzer stays out
        longa
        lda     $01,s
        tay
        shorta0
        lda     #$01
        jsr     Ot6HireShow
        lda     #$02            ; walking toward them: Setzer comes back home
        jsr     Ot6HireWalk
        lda     f:$7e0000+OT6_HIREPOSE+1
        sta     $61c0,x         ; and stands as he stood at the action's start
        lda     f:$7e0000+OT6_HIREPOSE+2
        sta     $61c1,x         ;   ($61bf, the base action, is the engine's:
                                ;   it moves at the turn's end as vanilla's)
:       longa
        pla                     ; home
        shorta0
        pla                     ; the mark
        jml     f:GfxCmd_00
.endproc

; [ the coordinate a hire walks on ]
; X = the slot's wCharGfxData offset.  out: A (16 bits) = its x offset
; ($61d4) sideways, its y offset ($61c7) in a pincer (OT6_HIREAXIS).
; a8 in, a16 out, i16, db=$7e.  preserves x and y.
.proc Ot6HireCoord
        .a8
        .i16
        lda     OT6_HIREAXIS
        longa
        .a16
        bne     @y
        lda     $61d4,x
        rts
@y:     lda     $61c7,x
        rts
.endproc

; [ the out-of-the-way spot for a coordinate ]
; A (16 bits) = a coordinate (Ot6HireCoord's) -> A = where the slot waits
; out of sight from it:
;   sideways: OT6_HIRE_OFF px away from the enemies: right for a slot facing
;     left (w7e7b10 = 0, the usual side), left for one facing right (the
;     party's left side in a side attack), as the turn's step back
;     (GfxCmd_0d) reads w7e7b10;
;   a pincer: up the screen by the slot's own height on it (w7e61b9 +
;     w7e61d2, the base and lift DrawCharSprite adds to the y offset) plus
;     OT6_HIRE_LIFT, so the whole sprite stands above the top edge (the
;     walk keeps the slot hidden up there, where a tile would be pinned:
;     OT6_HIRE_PIN).
; ($78) the script's parameters, the attacker's slot second.  a16/i16,
; db=$7e.  preserves x and y.
.proc Ot6HireOut
        .a16
        .i16
        phx
        phy
        pha                     ; [1,s] the coordinate
        ldy     #$0001
        lda     ($78),y         ; the attacker's slot (and the byte after)
        and     #$0003
        tay
        shorta
        lda     OT6_HIREAXIS
        bne     @up
        lda     $7b10,y         ; w7e7b10: the slot's facing
        longa
        bne     @left
        pla
        clc
        adc     #OT6_HIRE_OFF
        bra     @done
@left:  pla
        sec
        sbc     #OT6_HIRE_OFF
        bra     @done
@up:    longa
        tya
        asl
        asl
        asl
        asl
        asl
        tax                     ; the slot's wCharGfxData offset
        lda     $61b9,x
        clc
        adc     $61d2,x
        clc
        adc     #OT6_HIRE_LIFT
        eor     #$ffff
        inc
        clc
        adc     $01,s
        sta     $01,s
        pla
@done:  ply
        plx
        rts
.endproc

; [ walk a character slot to a coordinate ]
; A = the walking action (wCharGfxData secondary action: 2 toward the enemies,
; 3 away; the frames are drawn in the slot's own facing),
; Y = the coordinate to stop at (x offset sideways, y offset in a pincer:
; OT6_HIREAXIS), X = the slot's wCharGfxData offset.  OT6_HIRE_STEP pixels a
; frame, the walking frames drawn (the slot's pose override is lifted for
; the walk and put back).  In a pincer, a slot that starts the walk shown is
; shown on each frame only while its base y is low enough that no tile can
; be pinned (OT6_HIRE_PIN), and hidden while it is above: off the top edge,
; walking out or in.  a8/i16, db=$7e.  preserves x and y.
OT6_HIRE_YX    = $61d4-$61c7    ; a pincer walks with X this far back
.proc Ot6HireWalk
        .a8
        .i16
        sta     $61c0,x         ; secondary graphical action
        lda     $61c1,x
        pha                     ; the pose override
        stz     $61c1,x
        phx
        longa
        txa
        lsr
        lsr
        lsr
        lsr
        lsr
        tax                     ; the slot
        shorta0
        lda     f:Ot6HireBitTbl,x
        plx
        phx
        and     $61ac           ; w7e61ac: shown at the start?
        pha                     ; [1,s] the slot's bit if it walks shown (else
                                ;   0), [2,s] x, [4,s] the pose override
        lda     OT6_HIREAXIS
        beq     @frame
        longa                   ; a pincer: walk the y offset ($61c7), the
        txa                     ;   same slot's word 13 bytes before $61d4
        sec
        sbc     #OT6_HIRE_YX
        tax
        shorta0
@frame: longa
        tya
        sec
        sbc     $61d4,x         ; target - coordinate
        beq     @there
        bmi     @less
        cmp     #OT6_HIRE_STEP+1
        bcc     @snap
        lda     $61d4,x
        clc
        adc     #OT6_HIRE_STEP
        bra     @set
@less:  cmp     #.loword(-OT6_HIRE_STEP)
        bcs     @snap
        lda     $61d4,x
        sec
        sbc     #OT6_HIRE_STEP
        bra     @set
@snap:  tya
@set:   sta     $61d4,x
        shorta0
        lda     OT6_HIREAXIS
        beq     @wait           ; sideways: shown or hidden as it started
        lda     $01,s
        beq     @wait           ; walking hidden
        phy                     ; [1,s] the target, [3,s] the slot's bit
        ldy     #.loword(OT6_HIRE_PIN+OT6_HIRE_BASE)
        lda     $64ba           ; w7e64ba: a magitek battle
        beq     :+
        ldy     #.loword(OT6_HIRE_PIN+OT6_HIRE_MAGI)
        bra     @low
:       lda     $2ec4+OT6_HIRE_YX,x     ; the slot's status ($2ec4, bit 7:
        bpl     @low                    ;   Float, get_yoffset's test)
        ldy     #.loword(OT6_HIRE_PIN+OT6_HIRE_FLOAT)
@low:   phy                     ; [1,s] the lowest base y it shows at,
        longa                   ;   [3,s] the target, [5,s] the slot's bit
        lda     $61b9+OT6_HIRE_YX,x
        clc
        adc     $61d4,x         ; (the y offset, $61c7)
        clc
        adc     $61d2+OT6_HIRE_YX,x     ; the base y DrawCharSprite adds to
        sec
        sbc     $01,s
        bmi     @hide
        shorta0
        lda     $05,s
        tsb     $61ac           ; low enough: shown
        bra     @gated
@hide:  shorta0
        lda     $05,s
        trb     $61ac           ; above: hidden
@gated: ply
        ply
@wait:  jsl     WaitFrame_far
        bra     @frame
@there: shorta0
        pla                     ; the slot's bit
        plx
        pla
        sta     $61c1,x
        stz     $61c0,x
        rts
.endproc

; [ show or hide a character slot ]
; A = 1 show, 0 hide; X = the slot's wCharGfxData offset.  w7e61ac, the
; characters-shown mask AnimCmd_e1 drives.  a8/i16, db=$7e.  preserves x, y.
.proc Ot6HireShow
        .a8
        .i16
        phx
        pha
        longa
        txa
        lsr
        lsr
        lsr
        lsr
        lsr
        tax
        shorta
        pla
        beq     @hide
        lda     f:Ot6HireBitTbl,x
        tsb     $61ac
        plx
        rts
@hide:  lda     f:Ot6HireBitTbl,x
        trb     $61ac
        plx
        rts
.endproc

; [ show other graphics in a character slot ]
; A = the graphics index (CHAR_GFX), X = the slot's wCharGfxData offset (the
; slot's $2eae block shares it).  The slot is hidden (w7e61ac) through the
; swap and the two frames after it, so the old sprite is never seen turning
; into the new one wherever it stands; the graphics are written as the
; slot's and status_pat_tfr loads them (tiles, and the figure's palette into
; the slot's, as Imp's swap does); then the slot is shown as it was.
; out: A = the graphics the slot had.  a8/i16, db=$7e.  preserves x and y.
.proc Ot6HireSwap
        .a8
        .i16
        phy
        xba
        lda     $2eae,x         ; the slot's graphics
        xba
        sta     $2eae,x
        xba
        pha                     ; the old graphics
        phx
        longa
        txa
        lsr
        lsr
        lsr
        lsr
        lsr
        tax                     ; X = the slot
        shorta
        sta     $7b78           ; w7e7b78: status_pat_tfr's slot
        lda     f:Ot6HireBitTbl,x
        and     $61ac           ; w7e61ac: is the slot shown?
        pha                     ; [1,s] its shown bit, [2,s] x, [4,s] the old graphics
        lda     f:Ot6HireBitTbl,x
        trb     $61ac           ; hide it
        shorta0                 ; (status_pat_tfr indexes with tay/tax: B = 0)
        jsl     _c12f75         ; status_pat_tfr_long
        jsl     WaitFrame_far   ; the new tiles and palette reach VRAM/CGRAM
        jsl     WaitFrame_far
        pla
        tsb     $61ac           ; shown again if it was
        plx
        pla
        ply
        rts
.endproc

; ------------------------------------------------------------------------------

; [ Jackpot: the Fixed Dice come up a triple ]
;
; The dice effect (AttackerEffect_09) asks first.  Not a Jackpot (the queued
; command is not $0f, or this $0f action is not the Jackpot row): carry clear,
; and the effect rolls its dice as vanilla does.  A Jackpot: three dice of one
; face, the Fixed Dice's triple payoff by vanilla's own arithmetic -- face^3 x
; level x 2, times the face again for the triple, saturating at 65,535 as the
; effect's own loop does -- and carry set, so the effect returns at once.
;
; The face is a gamble, near-even odds on 1-6 (one battle Rand, redrawn past
; 251, mod 6; the redraw takes the table's next byte, a fixed successor, so
; over the 256 places a roll can start each face is 42-44 of 256, consistent
; with the measurement in kits.md).  A divine's one gate is a full 3-BP
; boost (kits.md "Divines", owner 2026-10-11), and that boost buys a throw of
; OT6_JACKPOT_ROLLS rolls (Ot6SetzerEffect adds them to the action's attack
; count), each its own triple and its own hit.  A throw whose boost was taken
; back after the pick (L during target select) rolls nothing and charges
; nothing: no MP (Ot6AbilityCost's slot arm priced it 0) and no points (the
; pending boost is dropped here, so Ot6ActionEnd takes none).  Nothing else is bought: no
; multiplier (the command is in Ot6BoostDmg's gate, and this damage is set
; here, after CalcDmg), and the MP price is flat.
;
; Null-break (kits.md: the Fixed Dice are the outliers, large numbers and no
; chip): OT6_ATKCLASS = ranged | null-break, and the element is clear.  The
; triple can't be dodged.  The dice faces go to $b6/$b7 and $b5 = $26, the
; dice-roll animation vanilla's effect queues.
;
; A roll that finds no body left standing (ChooseTarget's mask is empty: the
; rolls before felled them all) is skipped: no triple, no Rand, and the pass
; queues no dice ($b5 = $12, vanilla's own "nothing landed" placeholder,
; where the last roll left $26), carry set as for a roll.
;
; entry: jsl from AttackerEffect_09's head, a8/i8, db=$7e, y = the attacker,
; x = the effect index.  out: carry set = handled.  preserves y.
Ot6JackpotCubeTbl:
        .byte   1, 8, 27, 64, 125, 216

.proc Ot6JackpotDice
        .a8
        lda     $3a7c           ; the queued command
        cmp     #$0f
        bne     @vanilla
        lda     f:$7e0000+OT6_SETZERROW
        cmp     #OT6_SETZER_JACKPOT
        beq     @jackpot
@vanilla:
        clc
        rtl
@jackpot:
        lda     OT6_BOOST_REVEALED,y
        cmp     #$03            ; a throw queued under a full boost only: the
        bcs     @full           ;   boost taken back after the pick (L during
        lda     #$00            ;   target select) leaves nothing to roll,
        sta     OT6_BOOST_REVEALED,y    ; and nothing bought is nothing
        bra     @none           ;   charged (Ot6ActionEnd reads 0)
@full:  lda     $b8             ; no body left for this roll: skip it
        ora     $b9
        bne     @aimed
@none:
        lda     #$12            ; the pass queues no dice
        sta     $b5
        sec
        rtl
@aimed: php
        shortai
        .a8
        .i8
        phx
@draw:  ot6_rand                ; A = 0-255
        cmp     #252            ; 252 = 42 x 6: a draw past it is drawn
        bcs     @draw           ;   again (the table's next byte: near-even,
                                ;   42-44 of 256 a face)
@mod6:  cmp     #$06
        bcc     @rolled
        sbc     #$06            ; (carry is set: the cmp above)
        bra     @mod6
@rolled:                        ; A = the face index 0-5, each 42 of 252
        sta     $b6             ; the third die
        sta     $b7
        asl
        asl
        asl
        asl
        ora     $b7
        sta     $b7             ; dice 1 and 2 (low/high nybble)
        ; --- face^3 x level x 2: the three dice and the level, as the effect
        ;     multiplies them (at most 216 x 198 = 42,768: no overflow) ---
        ldx     $b6
        lda     f:Ot6JackpotCubeTbl,x
        tax                     ; X = face^3, counted down
        lda     $3b18,y         ; level
        asl                     ; x 2 (at most 198)
        sta     OT6_SCR_SLOT2
        stz     OT6_SCR_SLOT2+1
        longa
        .a16
        lda     #$0000
@cube:  cpx     #$00
        beq     @cubed
        clc
        adc     OT6_SCR_SLOT2
        dex
        bra     @cube
@cubed: sta     OT6_SCR_SLOT2   ; face^3 x level x 2
        shorta
        .a8
        ldx     $b6             ; the triple: face times that, one more add
        longa                   ;   per face above 1
        .a16
@face4: cpx     #$00
        beq     @dmg
        clc
        adc     OT6_SCR_SLOT2
        bcc     :+
        lda     #$ffff          ; saturate, as the effect's own loop does
        bra     @dmg
:       dex
        bra     @face4
@dmg:   sta     $11b0           ; the damage
        shorta
        .a8
        stz     $3414           ; damage modification off (the effect's own)
        lda     #$20
        tsb     $11a4           ; can't dodge (the effect's own)
        lda     #OT6_RANGED|OT6_NULLBRK
        sta     f:$7e0000+OT6_ATKCLASS  ; no chip: the Fixed Dice teach nothing
        lda     #$26
        sta     $b5             ; the dice-roll animation (last: a watcher
                                ;   on $b5 sees the whole triple set)
        plx
        plp
        sec
        rtl
.endproc
