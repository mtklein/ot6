; ------------------------------------------------------------------------------
; Battle command submenus: list builders and per-row draw shims
;
; Everything OT6 adds to the in-battle command windows: Blitz-as-a-menu, the
; priced/greyed row decorators for Blitz, Tools and Dance, the greyed rows of
; the Rage window, and Cyan's SwdTech submenu (open, window fill, confirm).
; All of it is called from btlgfx bank $C1/$C3 shims. The Steal submenu is
; the same shape but lives with its kit, in ot6_thief.asm.
; ------------------------------------------------------------------------------

; [ open the Blitz command as a menu ]

; vanilla Blitz had no window: _c1776b armed the 64-frame pad-edge buffer and
; UpdateMenuState_3d matched button codes. This module deletes that path and
; drives Blitz through the Tools window shell instead. _c1776b now jsl's here,
; then jmp's OpenToolsWindow: this proc fills wItemList with the learned
; blitzes, raises the mode flag the two btlgfx shims read (w7e6168, freed when
; UpdateMenuState_3d went), and jumps the tools state machine straight to its
; draw phase (w7e7b9e=4) so it skips the four inventory-scan phases it would
; run for real tools.  The shared cursor is deliberately not reset: the
; Tools shell already honored the Config>Cursor (Memory/Reset) setting for it
; at command-window-open time, and re-zeroing it here would override that; see
; @padded.
;
; the row id stored is the resolved attack id $5d+i (Pummel $5d .. Bum Rush
; $64): ListTextCmd_0f renders ids >=$51 from AttackName with no extra work, and
; the confirm shim subtracts $5d back to the raw index 0-7 that cmd $0a expects,
; the same index UpdateMenuState_3d wrote, so FixPlayerAttack (validates i
; against $1d28, adds +$5d) and the Vargas AI (reads the resolved $5d) are
; untouched. Only learned blitzes appear, so that validation never trips.
;
; entry: jsl from _c1776b (btlgfx C1), db=$7e, a8/i16. clobbers a/x/y (the
; caller's next act is jmp OpenToolsWindow, which reloads what it needs).

.proc Ot6BlitzListOpen
        .a8
        .i16
        ; --- pack the learned blitzes into wItemList ($7e4005, 3 bytes/row) ---
        ldx     #$0000          ; wItemList write offset
        ldy     #$0000          ; blitz index 0-7
        lda     $1d28           ; known-blitz bitmask (the byte FixPlayerAttack
@bit:   lsr                     ;   validates); carry = bit for blitz Y
        bcc     @next
        pha                     ; park the shifted mask on the stack: $36 and
        tya                     ;   OT6_SCR_BIT both have owners here, and the
        clc                     ;   stack has none and survives an nmi
        adc     #$5d            ; attack id $5d + blitz index
        sta     $4005,x         ; wItemList::Index
        jsl     Ot6PendBlitzPrice ; A(id) -> A(cost), x2.5 per pending boost
                                ;   (#219; flat for Mantra), the same number
                                ;   Ot6KitRowCost draws and the cmd-$0a
                                ;   charge takes; preserves X and Y
        sta     $4006,x         ; wItemList::Qty = MP cost
        inx
        inx
        inx                     ; next row
        pla                     ; unpark the mask
@next:  iny
        cpy     #$0008
        bne     @bit
        ; --- $ff-terminate through the 8-cell (4x2) window ---
        lda     #$ff
@pad:   cpx     #$0018          ; 8 rows * 3 bytes
        bcs     @padded
        sta     $4005,x
        stz     $4006,x         ; Qty=0: an empty cell's cost draws as two blanks
        inx
        inx
        inx
        bra     @pad
@padded:
        ; --- leave the shared cursor triple alone: honor Config>Cursor ---
        ; the Tools shell already applied the Cursor (Memory/Reset) setting to
        ; this character's triple ($895f scroll / $8963 col / $8967 row) when the
        ; command window opened: UpdateMenuState_04 (btlgfx_main.asm:13343)
        ; reads f:$001d4e, and when bit6 is clear (Reset) stz-loops the whole
        ; 92-byte cursor block $890f..$896a to zero; when set (Memory) it skips
        ; that loop, so last turn's positions survive.  Blitz reuses the Tools
        ; triple under the same
        ; per-slot index ($62ca), so doing nothing makes it obey the bit the
        ; same way Tools/Magic/Item do.  A remembered row indexes the packed
        ; $5d+i list directly (in-battle the learned set is fixed), so no
        ; id-to-row mapping is needed.  A fresh window re-init is still forced
        ; below.
        stz     $7ba5           ; force MakeToolsList_04 to re-init the window
        ; --- jump the tools state machine to its draw phase ---
        lda     #$04
        sta     $7b9e           ; w7e7b9e (MakeToolsList phase) -> MakeToolsList_04
        ; --- raise the blitz-mode flag the row-draw / confirm shims read ---
        lda     #$01
        sta     $6168           ; w7e6168
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the kit window's rows: one entry per row, its price at the right ]
;
; #573 (owner, 2026-11-30: "let's put tools and blitz in one column rather
; than side by side").  The tools shell (Tools, Blitz, SwdTech, the thief's
; list, Setzer's table, Relm's lists, the Rune Knight's) draws one entry per
; row, laid out as vanilla lays its one-column Item list: four blanks (the
; cursor's place, x=16, ItemCursorXPosTbl's), the icon and name from column
; 4, and the entry's MP cost right-aligned in columns 27-28, a blank column
; (29) before the window's right border (column 30), where the scroll bar
; rides as it does on Item's.  One font command colours the name and the
; price together, so a row the caster cannot afford greys as a unit, as a
; spell does in Magic.  The price is the live one (the pending boost
; included), re-derived per draw: a boost pressed with the window up
; re-stages the rows (Ot6Boost -> OT6_RESTAGE), never the open.
;
; DrawToolsListText (btlgfx, bank C1) jsl's here with y = the entry's
; wItemList offset (row * 3: one entry per row since #573) after copying its
; template; the row is rebuilt whole here:
;   +0 $05,$04   four blanks          +6 $00      end
;   +2 $04,font  white $21 / grey $25 +7 cost     the price (not drawn here)
;   +4 name,id   $0e item / $0f attack
; The names' widths differ by kit (an item's 13, an attack's 10, SwdTech's
; and the thief rows' their own), so the price is not a text command after
; the name: Ot6KitRowDraw (ot6_hud.asm) lays its digits in columns 27-28 of
; the drawn line, in the row's font.  A 0 (an empty row) lays blanks.
; entry from a jsl: db=$7e, a8, i16.  clobbers A only.
OT6_KIT_COSTCOL = 27            ; the price's first column (two digits)

; Blitz, SwdTech and every other kit: the name is the attack's ($0f, ten
; columns), the price Ot6KitRowCost's, and the grey Ot6AbilityGrey's with
; Ot6BushidoRowGrey's second reasons (BP, the purse, a gate).
.proc Ot6BlitzRowDecorate
        php
        sep     #$20
        .a8
        .i16
        lda     #$0f            ; attack name, ten columns: 4..13
        sta     $5759
        lda     $4005,y         ; this entry's id
        sta     $575a
        jsl     Ot6KitRowCost   ; -> its price, the pending boost included
        sta     $575c           ; +7: the price, for Ot6KitRowDraw
        jsl     Ot6AbilityGrey  ; -> $04 grey / $00 white; preserves X and Y
        jsl     Ot6BushidoRowGrey ; the kit's own second reasons (y = the entry)
        bra     Ot6KitRowFrame
.endproc

; Tools: the name is the item's ($0e, thirteen columns), the price
; Ot6PendToolPrice's (x2.5 per pending boost, Overclock's double).
.proc Ot6ToolRowDecorate
        php
        sep     #$20
        .a8
        .i16
        lda     #$0e            ; item name, thirteen columns: 4..16
        sta     $5759
        lda     $4005,y         ; this entry's id
        sta     $575a
        jsl     Ot6PendToolPrice ; id -> MP cost (0 if $ff/unpriced)
        sta     $575c           ; +7: the price, for Ot6KitRowDraw
        jsl     Ot6AbilityGrey  ; -> $04 grey / $00 white
        .assert * = Ot6KitRowFrame, error, "falls into Ot6KitRowFrame"
.endproc

; the rest of the row, shared: a = the grey bit; the php is the caller's.
.proc Ot6KitRowFrame
        .a8
        .i16
        ora     #$21
        sta     $5758           ; +3: the font, name and price together
        lda     #$04
        sta     $5757           ; +2: font command
        lda     #$05
        sta     $5755           ; +0: blanks
        lda     #$03
        sta     $5756           ; +1: three (Lore's)
        stz     $575b           ; +6: end (the price is laid after the draw)
        plp
        rtl
.endproc

; [ the kit window's length: its entries, packed from the top ]
; out: A = the entries before the first $ff (0-8).  a8/i16, db=$7e.
; preserves x and y.
.proc Ot6KitCount
        .a8
        .i16
        phx
        ldx     #$0000
@n:     lda     $4005,x
        cmp     #$ff
        beq     @done
        inx
        inx
        inx
        cpx     #$0018          ; 8 entries * 3 bytes
        bcc     @n
@done:  txa                     ; 3 * n (<= 24)
        ldx     #$0000
@div:   cmp     #$03
        bcc     :+
        sbc     #$03
        inx
        bra     @div
:       txa
        plx
        rts
.endproc

; [ the kit window's furthest scroll: entries - 4, or 0 ]
; out: A.  a8/i16.  preserves x and y.
.proc Ot6KitMaxScroll
        .a8
        .i16
        jsr     Ot6KitCount
        sec
        sbc     #$04
        bcs     :+
        lda     #$00
:       rts
.endproc

; [ tools select, down at the window's last row: scroll if rows lie below ]
; UpdateMenuState_30's scroll-down arm (vanilla's max scroll was hardwired
; to 0, the 4x2 grid's).  in: y = the slot.  out: Z clear and the scroll
; advanced (the caller draws the new last row); Z set: the list's end, the
; cursor stays (no wrap, as Item's list stops).  a8/i16, db=$7e.
.proc Ot6KitScrollDown
        .a8
        .i16
        jsr     Ot6KitMaxScroll
        cmp     $895f,y
        beq     @end
        bcc     @end
        lda     $895f,y
        inc
        sta     $895f,y         ; never 0 here: Z clear
        rtl
@end:   lda     #$00            ; Z set
        rtl
.endproc

; [ tools select: the scroll bar, as the Item list draws it ]
; UpdateMenuState_30 clears the bar sprite (w7e88ef) each frame; a list
; longer than the window gets Item's bar back: _c1898f with $36 = the max
; scroll and $2e = the step that spreads it over Item's 36 px of travel.
; in: y = the slot.  a8/i16, db=$7e.  preserves y.
.proc Ot6KitScrollBar
        .a8
        .i16
        phy
        jsr     Ot6KitMaxScroll
        beq     @none           ; fits the window: no bar
        sta     $36
        dec
        asl
        tax
        longa
        lda     f:Ot6KitBarStep,x
        sta     $2e
        shorta0
        lda     $895f,y
        phk                     ; jsr to the C1 local through Ot6C1Rtl (the
        pea     :+ -1           ;   jsr_c1 thunk, ot6_hud.asm)
        pea     .loword(Ot6C1Rtl)-1
        jml     f:_c1898f
:
@none:  ply
        rtl
.endproc
; [ the highlighted entry's price, for the side window ]
; #573: the kit window uses Lore's window, whose side window shows the
; caster's MP and w7e6178 as "nn MP Needed" (nmi_player_mp_set).  Each frame
; the kit window is open, in the battle's main loop (Ot6WalletStage's call,
; never the menu update's: the price leaves share scratch with Ot6Boost's own
; pricing, which an nmi-time call would trample), the entry under the cursor
; (scroll + row) is priced as its row is: Ot6PendToolPrice for a tool,
; Ot6KitRowCost for any other kit's entry, the pending boost included, so R
; and L move it.  An empty row: 0.
; in: y = the slot.  a8/i16, db=$7e.  preserves y.
.proc Ot6KitNeeded
        .a8
        .i16
        phx
        lda     $895f,y
        clc
        adc     $8967,y
        pha
        asl
        clc
        adc     $01,s           ; * 3 (no scratch byte: the stack)
        sta     $01,s
        pla
        longa
        and     #$00ff
        tax
        shorta0
        lda     $4005,x
        cmp     #$ff
        beq     @zero
        pha
        lda     $6168
        bne     @kit
        pla
        jsl     Ot6PendToolPrice
        bra     @set
@kit:   pla
        jsl     Ot6KitRowCost
        bra     @set
@zero:  lda     #$00
@set:   sta     $6178
        plx
        rtl
.endproc
; 36 * 256 / max, max = 1..4
Ot6KitBarStep:
        .word   $2400, $1200, $0c00, $0900
; ------------------------------------------------------------------------------

; [ draw one Dance menu row: a leading 2-digit price per name, greyed if
;   the caster cannot afford it ]
;
; DrawDanceListText (btlgfx, bank C1) jsl's here after copying the template
; and storing the two row ids, the same shape as Ot6ToolRowDecorate, on the
; dance window.  Dance's price is flat (Ot6DanceCost, the same authority the
; charge reads), so both columns stamp the same number; an empty ($ff) cell
; draws a 0, which cmd $02 renders as two blanks.  Each column re-lays to
; [font][cost][name] so one font command colors price and name as a unit,
; the tools transform verbatim: column 1's "$05,$04 draw-4-spaces" (+0/+1)
; and its "$04,$21 font" (+2/+3) become [font][cost], column 2's "$05,$02
; gap" (+6/+7) and font (+8/+9) likewise; the name commands (+4,+10) and ids
; (+5,+11) stay put.  Row width 2+12+2+12 = 28 tiles, narrower than vanilla's
; 30.
;
; entry from a jsl: db=$7e, a8 on return, i16 (Ot6AbilityGrey needs it).
; w7e5755 = $5755 near; literals below are its offsets.  clobbers A only.
.proc Ot6DanceRowDecorate
        php
        sep     #$20
        .a8
        .i16
        lda     $575a           ; +5 = column-1 dance id (caller wrote it)
        jsl     Ot6DanceRowCost ;   id -> cost (0 for an $ff empty cell)
        pha                     ; park column-1 cost
        jsl     Ot6AbilityGrey  ;   cost -> $04 grey / $00 white
        ora     #$21
        sta     $5756           ; +1: font palette (colors cost + name)
        lda     #$04
        sta     $5755           ; +0: font command
        lda     #$02
        sta     $5757           ; +2: number command
        pla
        sta     $5758           ; +3: column-1 cost value
        lda     $5760           ; +11 = column-2 dance id
        jsl     Ot6DanceRowCost
        pha                     ; park column-2 cost
        jsl     Ot6AbilityGrey
        ora     #$21
        sta     $575c           ; +7: font palette
        lda     #$04
        sta     $575b           ; +6: font command
        lda     #$02
        sta     $575d           ; +8: number command
        pla
        sta     $575e           ; +9: column-2 cost value
        plp
        rtl
.endproc

; [ a dance row's price: the flat Ot6DanceCost, 0 for an empty cell ]
; in: A = the row's dance id ($ff = empty).  out: A = cost.  preserves X,Y.
.proc Ot6DanceRowCost
        .a8
        .i16
        cmp     #$ff
        bne     :+
        lda     #$00            ; empty cell: no price, stays white
        rtl
:       jsl     Ot6DanceCost    ; the one authority
        jml     Ot6PendPrice    ; ...x2.5 per pending boost, the same number the
                                ;   cmd-$13 charge takes (its rtl returns for us)
.endproc

; ------------------------------------------------------------------------------

; [ grey both columns of a Rage menu row the caster cannot afford ]
;
; DrawRageListText (btlgfx, bank C1) jsl's here after copying the template
; and storing the two row ids, where DrawDanceListText calls
; Ot6DanceRowDecorate.  Rage's price is flat (Ot6RageCost: 8 at every boost
; level, the chance-verb rule in docs/design/mp-economy.md), so a per-row
; number would say the same thing on every row and the wallet already says
; it; the template keeps vanilla's layout, no cost stamped.  What the window
; lacked was magic's grey: until #225 a Gau under 8 MP could pick a beast and
; lose the turn to CalcAttackEffect's universal fizzle with no warning.  So
; the two font bytes (+3 for column 1, +9 for column 2: the RageListText
; template's $04,$21 pairs) take Ot6AbilityGrey's answer for the one price,
; and every beast greys at once, because the whole verb is out of reach
; together -- the presentation a 0-BP SwdTech window gets from
; Ot6BushidoRowGrey.  An empty ($ff) cell stays white, as in the dance
; window.
;
; entry from a jsl: db=$7e, a8/i16 (DrawRageListText's own widths).
; w7e5755 = $5755 near; the literals below are its offsets.  clobbers A only.
.proc Ot6RageRowDecorate
        .a8
        .i16
        lda     $575a           ; +5 = column-1 rage id (the caller wrote it)
        jsl     Ot6RageRowGrey  ;   -> $04 grey / $00 white
        ora     #$21
        sta     $5758           ; +3: column-1 font palette
        lda     $5760           ; +11 = column-2 rage id
        jsl     Ot6RageRowGrey
        ora     #$21
        sta     $575e           ; +9: column-2 font palette
        rtl
.endproc

; [ a rage row's grey: the flat price against the caster's pool ]
; in: A = the row's rage id ($ff = empty).  out: A = $00 (white) | $04
; (grey).  preserves X and Y.
.proc Ot6RageRowGrey
        .a8
        .i16
        cmp     #$ff
        bne     :+
        lda     #$00            ; empty cell: nothing to pay for, stays white
        rtl
:       jsl     Ot6RageCost     ; the one authority, the price the start pays
        jml     Ot6AbilityGrey  ; ...and the one verdict (its rtl returns for us)
.endproc

; ------------------------------------------------------------------------------

; [ a kit row's price: which ladder this window is showing, and what the
;   pending boost does to it ]
;
; The one leaf behind every number the tools shell draws for a kit, and the
; twin of the charge's own branch in Ot6AbilityCost.  The shell serves four
; lists and w7e6168 says which (0 real tools, 1 blitz, 2 bushido, 3 thief);
; the DRAW never reaches here in mode 0, because DrawToolsListText sends real
; tools to Ot6ToolRowDecorate instead.  The CONFIRM does: Ot6KitConfirmMP is
; one gate for all four lists and prices every one of them here.  Mode 0 needs
; no arm of its own -- it falls into the blitz arm, which is
; Ot6CostFor + Ot6PendPrice, byte for byte what Ot6ToolRowDecorate draws
; through, so the tool row the player sees greyed is the row this refuses.
;
; Who escalates, and why, is Ot6AbilityCost's ruling repeated rather than a
; second opinion.  One test: a row escalates exactly when Ot6BoostDmg
; multiplies its command.
;   * Blitz (cmd $0a): ungated, one id per row, boost buys Ot6BoostDmg's
;     x2/x4/x8, so x2.5 per pending level (#219).
;   * SwdTech (cmd $07): gated -- the boost was already spent on picking the
;     row, so the row is priced at its own table price and nothing escalates.
;   * Thief (cmd $05): gated, so its rows are flat, Steal included (owner,
;     2026-09-17): Steal's boost buys the rare/guarantee ladder, Mug's
;     swings, Dismantle's corrode steps, Appraise's breadth, and Filch's and
;     Bestow's nothing at all.  The one exception is Trickshot, which runs
;     under command $18 so its boost multiplies, and so it escalates
;     (Ot6ThiefRowCost; Ot6ThiefCharge at the queue).
;
; in: A = the row's id ($ff = an empty cell).  out: A = the price.
; a8/i16, db=$7e; preserves X and Y.  rtl.
.proc Ot6KitRowCost
        .a8
        .i16
        cmp     #$ff
        beq     @empty
        pha                     ; [$01,s] the row id
        lda     $6168           ; which kit the tools shell is showing
        cmp     #$02
        beq     @bushido
        cmp     #$03
        beq     @thief
        cmp     #$04
        beq     @setzer
        cmp     #$07
        beq     @rune           ; the Rune Knight's list (#563)
        cmp     #$05
        bcs     @paint          ; Relm's list and its colours (#538)
        cmp     #$00
        beq     @tools
        pla                     ; blitz
        jml     Ot6PendBlitzPrice
@tools: pla                     ; real tools: the drawn price, Overclock and all
        jml     Ot6PendToolPrice
@setzer:
        pla                     ; Setzer's table: flat, like the thief rows
        jml     Ot6SetzerCost   ;   (Ot6BoostDmg gates cmd $0f); Coin Toss and
                                ;   Hired Help are paid in gil, not MP
@bushido:
        pla
        jml     Ot6CostFor      ; the tech's own row price, unescalated
@thief: pla                     ; flat but for Trickshot, the one row whose
        jml     Ot6ThiefRowCost ;   boost multiplies (Ot6ThiefCharge's rule)
@paint: pla                     ; the reach rows per body at the pending
        jml     Ot6PaintRowCost ;   boost, the rest flat (Ot6PaintCharge's rule)
@rune:  pla                     ; a blade at its cheapest spell's price,
        jml     Ot6RuneRowCost  ;   Break Blade's 99 (Ot6RuneCharge's rule)
@empty: lda     #$00            ; an empty cell draws two blanks and stays white
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the other half of magic's affordance: refuse the row at the A button ]
;
; Vanilla magic does two things to a spell the caster cannot pay for. It greys
; the row (UpdateEnabledMagic -> GetTextColor -> $25), and it REFUSES the
; confirm: UpdateMenuState_0e's `lda $2093,x / bmi` buzzes ($95) and leaves the
; list open, so the player loses nothing (btlgfx_main.asm:19673).  Ot6AbilityGrey
; ported the first half only.  Until this proc the kit windows let the player
; commit a greyed row: the action was queued, the boost was banked, and the
; cast then died at CalcAttackEffect's universal MP gate -- the turn and the
; banked BP gone with no feedback.  #219 made that common rather than rare,
; because a boost multiplies the price, so a row affordable unboosted prices
; out the moment BP is spent on it (docs/design/narshe-descent.md).
;
; These procs are that second half, and they are deliberately thin: the
; price comes from the SAME leaf the drawn number and the charge take, and the
; verdict comes from the SAME Ot6AbilityGrey the row's colour takes, so
; "greyed" and "refused" cannot come apart.  There is no fourth opinion about
; what a boosted row costs.
;
; The kit entry asks one more question of the same kind (#232): the row's
; BP reason, from the SAME Ot6BushidoRowGrey the row's colour also took.
; That arm greys Bestow when the caster holds no pip and a SwdTech tier past
; the bank, and until #232 Bestow's grey was advice: the confirm let the row
; through, the action was queued and paid for, and Ot6Bestow no-op'd at
; execution -- the turn and the MP gone with no feedback, the defect this
; gate was built for, in the other currency.  The two greys are OR'd into
; one byte, so a row greyed for either reason is refused for that reason.
;
; Where they are called from: the confirm states in btlgfx_main.asm.  The kit
; gate joins the confirm arms C1 already runs for us (@8809 dispatches on
; w7e6168 and jsl's Ot6BushidoConfirm), and Ot6BushidoConfirm's own BP refusal
; is the model: buzz, stay open, queue nothing.  Two reasons, one mechanism.
;
; The tools-shell entry.  in: A = the selected row's id (C1 has already
; rejected an $ff cell), X = that cell's wItemList offset (_c18470's, row*6
; for the single-column lists); w7e6168 says which of the four lists is up.
; out: carry SET = the caster can pay, carry CLEAR = refuse the confirm.
; db=$7e, a8.  Index width is the caller's and is restored; the price leaves
; index 16-bit (Ot6CostFor's `ldx #$0000`), so it is forced here rather than
; assumed of a C1 menu state.  X and Y are preserved: the B-button arm the
; refusal falls to reads the cursor block through Y.  rtl.
.proc Ot6KitConfirmMP
        .a8
        php
        rep     #$10            ; i16 for the price leaves
        .i16
        phy
        jsl     Ot6KitRowCost   ; the one price authority the row DREW through,
                                ;   pending boost and all
        jsl     Ot6AbilityGrey  ; ...and the one verdict its colour took
        txy                     ; the cell offset the decorator's Y carried
        jsl     Ot6BushidoRowGrey ; ...and the BP reason the same row took
        ply
        plp                     ; caller's index width back (and its flags)
        bra     Ot6ConfirmVerdict
.endproc

; The Dance entry.  Dance is a second priced window with a second confirm
; (UpdateMenuState_21 @85f0), not the tools shell, so it needs its own call;
; the row it hands us is the dance id out of $267e,x, the same byte
; Ot6DanceRowDecorate priced and greyed one draw earlier.
; in: A = dance id.  out: carry set = payable.  db=$7e, a8.  rtl.
.proc Ot6DanceConfirmMP
        .a8
        php
        rep     #$10
        .i16
        jsl     Ot6DanceRowCost
        jsl     Ot6AbilityGrey
        plp
        bra     Ot6ConfirmVerdict
.endproc

; The Rage entry.  The rage window is the third priced window with a confirm
; of its own (UpdateMenuState_1e @852a), and the row it hands us is the rage
; id out of $257e,x, the byte Ot6RageRowDecorate greyed one draw earlier; C1
; has already rejected an $ff cell, so there is no empty-cell arm here, and
; the price is Ot6RageCost's flat one, so no pending boost is asked about.
; in: A = rage id.  out: carry set = payable.  db=$7e, a8.  X and Y are
; preserved (the commit reloads the id through X).  rtl.
.proc Ot6RageConfirmMP
        .a8
        php
        rep     #$10
        .i16
        jsl     Ot6RageCost
        jsl     Ot6AbilityGrey
        plp
        bra     Ot6ConfirmVerdict
.endproc

; Ot6AbilityGrey's answer, turned into the carry the C1 gates branch on.  $04
; is magic's own disabled bit, so "grey" and "refused" are literally the same
; byte and cannot drift apart.  in: A = $00 | $04.  out: carry.  rtl.
.proc Ot6ConfirmVerdict
        .a8
        cmp     #$04            ; the disabled bit: this row is greyed
        bne     @pay
        clc                     ; refuse: C1 buzzes and leaves the list open
        rtl
@pay:   sec
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ add the Bushido "not enough BP" grey reason to a row's font ]
;
; In bushido mode (w7e6168 = 2) the submenu row is the boost level (Y/6 + 1
; with the 1-BP floor, weakest at top). A row whose boost exceeds the
; caster's current bp (OT6_BP_CLASS,entity) is unreachable, because
; Ot6BushidoConfirm refuses to commit it, so grey it like an unaffordable
; spell, a second grey reason on top of Ot6AbilityGrey's MP one.  At 0 bp that
; greys all three rows: the list still shows what the bank would buy (the
; teaching surface) and refuses every row, the same presentation an
; unaffordable spell gets, rather than a list that changes length with the
; wallet.  Blitz mode (w7e6168 = 1) passes the MP grey through untouched,
; but for Bum Rush, the divine, greyed under three points pending (#388).
;
; Thief mode (w7e6168 = 3) is a second consumer, for the same kind of
; reason: Bestow cannot do anything at 0 BP, because there is no pip to hand
; over, and Ot6Bestow's first refusal is that same test, so the row greys and
; the player learns it before spending the turn rather than after.  This proc
; keeps its Bushido name because the shape is Bushido's ("a second grey reason,
; on top of the MP one, for a row the bank cannot reach"); the two arms share the
; caster-lookup and the stack protocol and nothing else.  Master's Mark, the
; divine, greys under three points pending (its one gate, as Jackpot's).  The
; other rows have no BP precondition and are never greyed by this arm.
;
; Two callers, one answer: Ot6BlitzRowDecorate colours the row by it, and
; Ot6KitConfirmMP refuses the confirm by it (#232), so a row this greys is a
; row the A button rejects, whichever arm greyed it.
;
; a8/i16.  in: A = the MP grey ($00/$04), Y = the row's wItemList offset
; (row*6: the decorator's drawn row, or the confirm's selected cell).
; out: A = A | ($04 if the row is out of reach of the caster's bank).
; preserves X and Y.
.proc Ot6BushidoRowGrey
        .a8
        .i16
        pha                     ; [S+1] park the MP grey
        lda     $6168
        cmp     #$07
        bne     :+              ; the Rune Knight's list: Break Blade's gate
        pla
        jml     Ot6RuneRowGrey
:       cmp     #$05
        bne     :+              ; Relm's list: the divine, Gesture's loop and
        pla                     ;   the party-side rows' bodies
        jml     Ot6PaintRowGrey
:       cmp     #$04
        beq     @setzer         ; Setzer's table: the purse and the divine
        cmp     #$03
        beq     @thief          ; the thief submenu's own BP reason
        cmp     #$01
        beq     @blitz          ; the Blitz list: Bum Rush, the divine
        cmp     #$02
        bne     @pass           ; not bushido: return the MP grey unchanged
        phx                     ; [S+2] save caller X (Ot6BlitzRowDecorate's)
        lda     $62ca           ; entity offset for the bp bank
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        jsl     Ot6BankGift     ; current bp, and a Portrait gift (#538)
        pha                     ; [S+1] park bp ($01,s)
        tya                     ; A = the entry's offset, row*3 (#573)
        ldx     #$0000          ; row i accumulator
@div:   cmp     #$03            ; i = (row*3) / 3
        bcc     @haver
        sbc     #$03
        inx
        bra     @div
@haver: txa                     ; A = i
        inc     a               ; boost r = i + 1; with the 1-BP floor a
                                ;   0-bp Cyan greys every row (see the header)
        cmp     $01,s           ; r vs bp; C set iff r >= bp
        beq     @afford         ; r == bp: exactly affordable
        bcc     @afford         ; r <  bp: affordable
        pla                     ; r > bp: unreachable, so grey it
        plx                     ; restore caller X
        pla                     ; MP grey
        ora     #$04            ; add magic's disabled bit ($21|$04 = $25)
        rtl
@afford:
        pla                     ; drop bp
        plx                     ; restore caller X
        bra     @pass
; In blitz mode only Bum Rush has a BP precondition, the divine's one gate
; (#388, ot6_divine.asm): Master's Mark's test, below.
@blitz: lda     $4005,y         ; this cell's id
        cmp     #OT6_BUMRUSH
        beq     @mark
        bra     @pass
; In thief mode only Bestow has a BP precondition, and it is "hold one";
; and it has an ally precondition (#556): another body on the party side
; standing that can take a point (Ot6BestowAnyAlly), else Ot6Bestow hands
; nothing (alone, it could only be aimed at himself) and the turn and the MP
; were spent for nothing.
@thief: lda     $4005,y         ; this row's id (column 1; Qty at +1, Flags +2)
        cmp     #OT6_THIEF_MARK
        beq     @mark           ; the divine: a full boost pending
        cmp     #OT6_THIEF_BESTOW
        bne     @pass           ; the other rows, an empty cell: MP grey only
        phx                     ; [S+2] save caller X (Ot6BlitzRowDecorate's)
        lda     $62ca           ; entity offset for the bp bank
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        lda     OT6_BP_CLASS,x  ; current bp
        plx                     ; restore caller X first: plx sets Z/N, so the
        cmp     #$01            ;   affordability test has to come after it
        bcc     @bgrey          ; 0 bp: nothing to give
        jsl     Ot6BestowAnyAlly        ; #556: and somebody to give it to
        bcs     @pass           ; holds a pip and an ally can take it
@bgrey: pla                     ; grey it
        ora     #$04            ; magic's disabled bit ($21|$04 = $25)
        rtl
@pass:  pla                     ; MP grey (unchanged)
        rtl
; Setzer's table (w7e6168 = 4): a coin row the purse cannot pay at the pending
; boost, or a Jackpot already spent this battle (ot6_setzer.asm)
@setzer:
        pla                     ; the MP grey
        jml     Ot6SetzerRowGrey
; Master's Mark: fewer than three points pending, the divine's one gate
; (kits.md "Divines"); a boost pressed or taken back with the window up
; re-stages the row, so the grey follows R and L, as Jackpot's does
@mark:  phx
        lda     $62ca
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        lda     OT6_BOOST_REVEALED,x
        plx
        cmp     #OT6_MARK_BOOST
        bcs     @pass
        pla
        ora     #$04
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ open Cyan's SwdTech as a submenu ]
;
; vanilla SwdTech ran a free numeral gauge (UpdateMenuState_35/37, now dead):
; a bar climbed one unit every 4 frames, the tech was bar>>5, and A committed
; whatever level it happened to show. This module deletes the gauge and drives
; SwdTech through the Tools window shell instead, the twin of Ot6BlitzListOpen.
; OpenCmdMenuTbl[7] now hits a C1 stub that jsl's here then jmp's OpenToolsWindow.
;
; The rows are the boost window: row r (weakest at top) = boost r+1 = the tech
; Ot6BushidoTier returns for that boost (no 0x tier). Ot6BushidoWindow
; enumerates the <=3 techs into wItemList, one per row (#573: entry r at
; offset r*3, what _c18470 computes for row r); the
; right column and any unused rows are $ff (empty), so the window renders a
; single column of 3.
; Confirm (Ot6BushidoConfirm) maps the picked cell back to r, banks OT6_BOOST_REVEALED=r, and
; commits Ot6BushidoTier's tech, so single-select and enumeration share the
; same base+boost math and cannot diverge.
;
; entry: jsl from the C1 stub, db=$7e, a8/i16. clobbers a/x/y (the caller's next
; act is jmp OpenToolsWindow, which reloads what it needs).
.proc Ot6BushidoListOpen
        .a8
        .i16
        jsl     Ot6BushidoWindow    ; pack the <=4 window techs (one per row) + $ff pad
        ; stamp each cell's MP cost into wItemList::Qty (a $ff empty cell gets 0,
        ; which cmd $02 renders as two blanks and Ot6AbilityGrey leaves white).
        ldx     #$0000
@cost:  lda     $4005,x             ; wItemList::Index
        cmp     #$ff
        bne     @price
        stz     $4006,x             ; empty cell: cost 0
        bra     @nextc
@price: jsl     Ot6CostFor          ; id -> MP cost (preserves X and Y)
        sta     $4006,x             ; wItemList::Qty
@nextc: inx
        inx
        inx
        cpx     #$0018              ; 8 cells * 3 bytes
        bcc     @cost
        ; --- honor Config>Cursor the same way Blitz/Tools do: leave the shared
        ; cursor triple alone (the command-window open already applied Memory/
        ; Reset), and force a fresh window re-init. A remembered row indexes the
        ; packed list directly; in-battle the learned set (hence the rows) is
        ; fixed, so no id-to-row remap is needed.
        stz     $7ba5               ; force MakeToolsList_04 to re-init the window
        lda     #$04
        sta     $7b9e               ; jump the tools state machine to its draw phase
        lda     #$02
        sta     $6168               ; w7e6168 = 2 : bushido mode (1 = blitz)
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ enumerate the moving-window techs into wItemList ]
;
; writes attack id ($55 + tech[i]) for row i = 0..min(2,ceiling) into
; wItemList::Index at entry i (row i, #573), and $ff-fills every
; other cell through the 8-cell (4x2) window. row i is boost i+1, since the
; 0x tier is retired, so the window is three rows deep and row 3 always stays
; $ff (blank, and the C1 confirm refuses it). tech[i] shares Ot6BushidoTech's
; base+boost math with single-select, so
; the menu cannot offer a tech the confirm commit would not fire. When Cyan
; knows fewer than three techs (ceiling < 2) only the known rows are emitted; a
; boost past the ceiling would cap to a duplicate tech, so its row is left
; $ff (unselectable) rather than shown.
;
; a8/i16.  out: X = number of rows written (1..3).  clobbers A,X,Y.
.proc Ot6BushidoWindow
        .a8
        .i16
        ; --- $ff-fill all eight window cells first (empty = blank + unselectable) ---
        ldx     #$0000
        lda     #$ff
@pad:   sta     $4005,x             ; wItemList::Index
        inx
        inx
        inx
        cpx     #$0018
        bcc     @pad
        ; --- rowcount-1 = min(2, ceiling): boost past the ceiling duplicates ---
        ; (with Cleave known the 3-BP row is always Cleave, so three rows)
        jsl     Ot6BushidoCeil      ; A = ceiling (0..6)
        pha
        lda     f:$7e1cf7
        bpl     :+                  ; Cleave not known
        lda     #$02
        sta     $01,s               ; Cleave known: three rows
:       pla
        cmp     #$03
        bcc     :+
        lda     #$02                ; cap the window at three rows (1x/2x/3x)
:       pha                         ; maxrow -> $02,s (after the offset push)
        lda     #$00
        pha                         ; left-cell write offset -> $01,s
        ldy     #$0000              ; row i
@row:   tya                         ; A = row i
        inc     a                   ; row i -> boost i+1 (no 0x tier)
        jsl     Ot6BushidoTech      ; A = tech (preserves Y; clobbers X)
        clc
        adc     #$55                ; A = attack id $55 + tech
        pha                         ; park id ($01,s; offset now $02,s, max $03,s)
        lda     $02,s               ; A = write offset (r*3)
        longa
        and     #$00ff
        tax                         ; X = write offset
        shorta0
        pla                         ; A = id (offset back at $01,s)
        cpx     #$0000
        beq     @put                ; row 0 has no row above it
        cmp     $4002,x             ; the row above's id (wItemList::Index - 3)
        bne     @put
        pha
        jsl     Ot6LoadoutIsAuto    ; carry set = AUTO (a manual loadout may
        pla                         ;   repeat a tech on purpose: it stands)
        bcc     @put
        lda     #$ff                ; the auto window's duplicate of the row
                                    ;   above (Cleave known beside one tech of
                                    ;   the run): the cell stays blank and
                                    ;   unselectable
@put:   sta     $4005,x             ; wItemList::Index at row r
        lda     $01,s               ; advance offset += 3 (one row, #573)
        clc
        adc     #$03
        sta     $01,s
        iny                         ; next row
        tya
        cmp     $02,s               ; i vs maxrow
        bcc     @row                ; i < maxrow: another row
        beq     @row                ; i == maxrow: the last row
        pla                         ; drop the write offset
        pla                         ; A = maxrow
        inc     a                   ; rowcount = maxrow + 1 (1..3)
        longa
        and     #$00ff
        tax                         ; X = rowcount
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ commit a Bushido submenu row: row i = boost i+1, fire that tier's tech ]
;
; jsl from the C1 tools-confirm (@8809, bushido mode w7e6168=2). The C1 side has
; already rejected an $ff (empty) cell, so X points at a real left-column tech
; cell: X = row*6, and row = boost r. Refuse (buzz, stay open) a row the caster
; lacks the BP for, i.e. r > current bp (OT6_BP_CLASS,entity), the confirm twin of the
; menu's bp-grey.  Ot6KitConfirmMP has already refused that row through
; Ot6BushidoRowGrey's own test one call earlier, so this refusal stands as
; the backstop. Otherwise bank the boost (OT6_BOOST_REVEALED,entity = r; Ot6ActionEnd then
; charges r and skips that turn's regen, as an L/R spend would have),
; write the tech Ot6BushidoTier returns for boost r into the action queue, and
; close the menu. FixPlayerAttack's +$55 and Cmd_07's dispatch stay untouched.
;
; entry: db=$7e, a8/i16, X = selected cell byte offset (_c18470's). rtl.
.proc Ot6BushidoConfirm
        .a8
        .i16
        ; --- row i = entry offset / 3  (X in {0,3,6} -> i in {0,1,2}; #573:
        ; one entry per row) ---
        txa                         ; A = entry offset (low byte, <= 6)
        ldx     #$0000              ; i accumulator
@div:   cmp     #$03
        bcc     @haver
        sbc     #$03                ; C set by the cmp, so sbc is exact
        inx
        bra     @div
@haver: txa                         ; A = i (i <= 2)
        inc     a                   ; boost r = i + 1 (the 1-BP floor)
        pha                         ; park r ($01,s)
        ; --- entity offset for OT6_BP_CLASS/OT6_BOOST_REVEALED ---
        lda     $62ca
        and     #$03
        asl                         ; slot * 2 = entity offset
        longa
        and     #$00ff
        tax
        shorta0
        ; --- refuse a row the caster cannot pay the BP for ---
        jsl     Ot6BankGift                ; current bp, and a gift (#538)
        cmp     $01,s               ; bp vs r; C set iff bp >= r (affordable)
        bcs     @ok
        pla                         ; drop r
        inc     $95                 ; error buzz; stay in the menu, as magic does
        rtl
@ok:    ; --- bank the boost: OT6_BOOST_REVEALED,entity = r (the spend the row selected) ---
        lda     $01,s
        sta     OT6_BOOST_REVEALED,x             ; pending boost = r (Ot6BushidoTier reads it)
        pla                         ; drop r (already banked); stack balanced
        jsl     Ot6BushidoTier      ; A = base+r tech (reads the OT6_BOOST_REVEALED we just set)
        pha                         ; park tech
        lda     $7b80               ; queue slot y = (w7e7b80 & 3) * 8
        and     #$03
        asl3
        tay
        pla                         ; A = tech
        sta     $2bb0,y             ; attack index (FixPlayerAttack adds +$55)
        lda     $62ca
        sta     $2bae,y             ; character slot
        inc     $7b80               ; commit the queued action
        inc     $7bcb               ; close the menu (state $30 -> $2f)
        rtl
.endproc
