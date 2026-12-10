; ------------------------------------------------------------------------------
; Bushido loadout configurator: the field-menu side, plus the row-price shims
;
; The bank-$F0 state logic behind the field configurator (field_menu.asm holds
; only the tilemap/DMA/cursor shell and jsl's in here for every decision), and
; the two row-price leaves the menus draw with. The battle
; side that reads the word this file writes is ot6_bushido.asm.

; ==============================================================================
; Bushido loadout configurator: OT6-owned bank-F0 logic
;
; The field-menu configurator's state logic lives here in F0; the C3 menu-state
; handler (field_menu.asm) is a thin shim that jsl's these for every decision
; and only performs the tilemap/DMA/cursor framework calls that must run in the
; menu bank.  All entries are a8/i16, D = 0 (the menu's direct page, so $08/$09
; new-press joypad and $4d/$4e cursor position are reachable), rtl.  These read
; the learned set from $1cf7 (not $2020, which is battle-only) and price with
; the shared Ot6CostFor leaf, as the spec requires.
; ------------------------------------------------------------------------------

; [ menu-side ceiling: popcount($1cf7 & $7f) - 1, floored at 0 (0..6) ]
; The field cannot read $2020 (object-map data there), so derive the ceiling
; from the learned bitmap the same way InitSkills does at battle start, less
; Cleave (bit 7), which is learned by story and stands apart from the run the
; level table teaches (Ot6BushidoCeil, the battle side's twin).
; out: A = ceiling.  clobbers X.  preserves Y.
.proc Ot6LoadoutCeil
        .a8
        .i16
        ldx     #$0000              ; running popcount in X low
        lda     f:$7e1cf7
        and     #$7f                ; techs 0..6: Cleave is not in the run
@lp:    beq     @done               ; no more set bits
        pha
        and     #$01
        beq     @skip
        inx
@skip:  pla
        lsr
        bra     @lp
@done:  txa                         ; A = popcount (0..7)
        beq     @zero               ; nothing learned -> ceiling 0 (only tech 0)
        dec     a                   ; ceiling = count - 1
        rtl
@zero:  lda     #$00
        rtl
.endproc

; [ auto-window tech for a slot ]
; The pick Ot6BushidoTech's AUTO arm makes, through the same leaf
; (Ot6BushidoPick), off $1cf7 so the seed baseline matches what battle would
; pick.  The slot index is the boost (1..3) and slot 0 is retired, so a 0
; clamps to 1 the same way the battle leaf does; Ot6LoadoutSeedWord still
; walks 0..3 and relies on that clamp to mirror slot 1 into the unused slot 0
; (see there).
; in: A = slot (0..3).  out: A = tech (0..7).  clobbers X.  preserves Y.
.proc Ot6LoadoutAutoTech
        .a8
        .i16
        pha                         ; park slot ($01,s)
        jsl     Ot6LoadoutCeil      ; A = ceiling (0..6)
        pha                         ; park it ($01,s; slot $02,s)
        lda     f:$7e1cf7
        and     #$80                ; Cleave known?
        ora     $01,s
        sta     $01,s
        pla                         ; A = ceiling | $80 if Cleave
        longa
        and     #$00ff
        tax
        shorta
        pla                         ; A = slot
        jml     Ot6BushidoPick      ; its rtl returns for us
.endproc

; [ is a tech learned? test bit t of $1cf7 ]
; in: A = tech (0..7).  out: carry = learned.  A preserved.  clobbers X,Y-safe.
.proc Ot6TechLearned
        .a8
        .i16
        phy
        pha                         ; save A (the tech)
        longa
        and     #$00ff
        tay                         ; Y = t (clean shift count)
        shorta0
        lda     f:$7e1cf7
        iny                         ; shift t+1 times -> carry = bit t
:       lsr
        dey
        bne     :-
        pla                         ; restore A (PLA preserves carry)
        ply                         ; restore Y (PLY preserves carry)
        rtl
.endproc

; [ may this tech stand in this boost slot?  Cleave needs the 3-BP slot ]
; A divine's one gate is a full 3-BP boost (kits.md "Divines"), and Cleave
; (tech 7) is Cyan's.  The auto window only ever puts it on the 3-BP row; a
; manual loadout may not put it on the 1- or 2-BP row, where it would fire
; for less.  One leaf for the three readers: the battle read hook
; (Ot6BushidoTech), the configurator's draw (Ot6LoadoutSlotTech) and its
; L/R cycle (Ot6LoadoutCycleCore), so the screen, the cycle and the battle
; cannot disagree.  A stored Cleave on a lower slot (an old save's) falls
; back to the auto window for that slot, the same fallback an unlearned
; stored tech takes.
; in: A = tech (0..7), X = slot (0..3), i16.  out: carry set = it may
; stand.  A, X and Y preserved.
.proc Ot6CleaveSlot
        .a8
        .i16
        cmp     #$07
        bne     @ok
        cpx     #$0003
        bcs     @ok                 ; the 3-BP slot
        clc
        rtl
@ok:    sec
        rtl
.endproc

; [ unpack a slot's 3-bit tech field from the packed loadout word ]
; slot s occupies bits s*3 .. s*3+2 of the $7e1e1d word.  Both the battle read
; hook (Ot6BushidoTech) and the menu draw route through here, so they cannot
; decode the word differently.  Uses only registers + its own stack cell, no
; direct-page scratch, so it is safe to call mid-draw (the C3 loop parks its
; slot index in $e2).
; in: A = slot (0..3).  out: A = stored tech (0..7).  clobbers X.  preserves Y.
.proc Ot6LoadoutUnpack
        .a8
        .i16
        pha                         ; park slot ($01,s)
        asl                         ; slot*2
        clc
        adc     $01,s               ; slot*3 -> shift count (0,3,6,9)
        longa
        and     #$00ff
        tax                         ; X = shift count
        lda     f:OT6_LOADOUT       ; packed word
@sh:    cpx     #$0000
        beq     @msk
        lsr
        dex
        bra     @sh
@msk:   and     #$0007              ; A = this slot's 3-bit field
        shorta                      ; plain SEP #$20, keeps A (shorta0's tdc wipes it)
        sta     $01,s               ; overwrite the parked slot with the tech
        pla                         ; A = tech (0..7)
        rtl
.endproc

; [ is the SwdTech loadout AUTO?  the packed word is zero ]
; The twin of Ot6RageIsAuto below, and it decodes AUTO the same way every
; other reader of this word already does: Ot6LoadoutSlotTech branches @auto on
; a zero word (:1081-1083) and Ot6LoadoutCycleCore seeds on one (:1190-1193).
; It exists so the page can state the mode without re-deriving it: a second
; `lda OT6_LOADOUT / beq` in the C3 shim would be a second definition of AUTO,
; and the two could drift when the stored format changes.
; out: carry set = AUTO.  clobbers A.  preserves X and Y.
.proc Ot6LoadoutIsAuto
        .a8
        .i16
        longa
        lda     f:OT6_LOADOUT       ; packed word (0 = AUTO)
        shorta                      ; plain SEP #$20, keeps Z (shorta0 wipes it)
        beq     @auto
        clc
        rtl
@auto:  sec
        rtl
.endproc

; [ the tech shown/used for a slot, validated: the single source of truth ]
; Mirrors the battle read hook: MANUAL returns the stored, learned tech, else
; falls back to the auto window for that slot.  Used by the C3 draw so the
; screen never names a tech the battle would not fire.
; in: A = slot (0..3).  out: A = tech (0..7).  clobbers X.  preserves Y.
.proc Ot6LoadoutSlotTech
        .a8
        .i16
        pha                         ; park slot ($01,s)
        longa
        lda     f:OT6_LOADOUT       ; packed word (0 = AUTO)
        shorta                      ; plain SEP #$20, keeps Z (shorta0's tdc wipes it)
        beq     @auto
        lda     $01,s               ; slot
        jsl     Ot6LoadoutUnpack    ; A = stored tech (clobbers X, preserves Y)
        jsl     Ot6TechLearned      ; carry = learned (A preserved)
        bcc     @auto
        pha
        lda     $02,s               ; the slot
        longa
        and     #$00ff
        tax
        shorta
        pla
        jsl     Ot6CleaveSlot       ; carry = the tech may stand in this slot
        bcc     @auto
        sta     $01,s               ; learned: return stored tech
        pla
        rtl
@auto:  pla                         ; A = slot
        jsl     Ot6LoadoutAutoTech  ; A = auto tech for this slot
        rtl
.endproc

; [ pack a new tech into one slot's 3-bit field of the loadout word ]
; Read-modify-write: clears slot s's field (bits s*3..s*3+2) and ORs in the new
; tech, leaving the other three slots untouched.  A nonzero result means
; MANUAL by definition.  Uses menu scratch $e0..$e4 (D=0), free during input.
; in: A = new tech (0..7), X = slot (0..3).  clobbers A,X,Y.
.proc Ot6LoadoutAssign
        .a8
        .i16
        and     #$07
        sta     $e0                 ; new tech
        txa                         ; slot
        asl                         ; slot*2
        sta     $e1                 ; temp
        txa                         ; slot
        clc
        adc     $e1                 ; slot*3 -> shift count
        longa
        and     #$00ff
        tay                         ; Y = shift count
        lda     #$0007
        sta     $e1                 ; mask, pre-shift ($e1/$e2 word)
        lda     $e0
        and     #$0007              ; field = new tech, pre-shift
@sh:    cpy     #$0000
        beq     @done
        asl     a                   ; field <<= 1
        asl     $e1                 ; mask  <<= 1  (16-bit dp shift, m=0)
        dey
        bra     @sh
@done:  sta     $e3                 ; field, shifted ($e3/$e4 word)
        lda     $e1                 ; mask, shifted
        eor     #$ffff              ; ~mask
        and     f:OT6_LOADOUT       ; clear this slot's field
        ora     $e3                 ; OR in the new field
        sta     f:OT6_LOADOUT       ; write the word back
        shorta0
        rtl
.endproc

; [ pack the whole auto window into the word (the first edit out of AUTO) ]
; So that after the first manual edit the un-touched slots keep the auto
; techs they were displaying, not zero.  Result is nonzero = MANUAL (unless the
; auto window is all tech 0, a ceiling-0 case that reads auto either way).
; The loop still walks slots 0..3 even though slot 0 is retired.  That is
; deliberate, because the stored format must not move, and
; Ot6LoadoutAutoTech's clamp makes slot 0 a harmless mirror of slot 1, which
; keeps the word nonzero (= MANUAL) in the same cases it did before.
; Nothing ever reads slot 0 back.
; clobbers A,X,Y.
.proc Ot6LoadoutSeedWord
        .a8
        .i16
        ldx     #$0000
@lp:    phx
        txa                         ; slot
        jsl     Ot6LoadoutAutoTech  ; A = auto tech (clobbers X, preserves Y)
        plx                         ; X = slot
        phx
        jsl     Ot6LoadoutAssign    ; pack A into slot X (clobbers A,X,Y)
        plx                         ; X = slot
        inx
        cpx     #$0004
        bcc     @lp
        rtl
.endproc

; [ open the configurator: reset the cursor to the top slot ]
; Leaves the loadout word as-is: AUTO (word 0) stays AUTO until the first edit,
; MANUAL stays MANUAL.  The display needs no seeding: Ot6LoadoutSlotTech
; computes the auto tech per slot on the fly whenever the word is 0, so the
; player still edits the auto baseline without anything being written.
; clobbers A.
.proc Ot6LoadoutOpen
        .a8
        .i16
        stz     $4d                 ; cursor: single column
        stz     $4e                 ; ... top slot
        stz     $4f
        stz     $50
        stz     $51
        stz     $52
        rtl
.endproc

; [ cycle the cursored slot's tech to the prev/next learned tech; go MANUAL ]
; The first edit out of AUTO packs the current auto window into the word first
; (Ot6LoadoutSeedWord), so the three un-touched slots keep their auto techs;
; then the cursored slot is cycled and repacked, leaving a nonzero MANUAL word.
; in: A = step delta ($01 = next, $07 = prev, i.e. +/-1 mod 8).  clobbers A,X,Y.
.proc Ot6LoadoutCycleCore
        .a8
        .i16
        pha                         ; park delta ($01,s)
        longa
        lda     f:OT6_LOADOUT       ; still AUTO?
        shorta                      ; plain SEP #$20, keeps Z (shorta0's tdc wipes it)
        bne     :+
        jsl     Ot6LoadoutSeedWord  ; first edit: store the auto window in the word
:       lda     #$00
        pha                         ; [$01,s] the pass, [$02,s] delta
        ; the next tech learned that may stand here and no other row shows; if
        ; every one is shown, the next that may, swapped with the row showing it
        ; (#592: one tech in two rows wasted a row of the battle list)
@pass:  lda     $4e                 ; cursored row (0..2)
        inc     a                   ; row i -> word slot i+1 (slot 0 retired)
        jsl     Ot6LoadoutUnpack    ; A = the slot's current stored tech
        pha                         ; [$01,s] it, [$02,s] the pass, [$03,s] delta
        ldy     #$0008              ; try every residue once
@hop:   clc
        adc     $03,s               ; delta
        and     #$07                ; wrap 0..7
        jsl     Ot6TechLearned      ; carry = learned (A preserved)
        bcc     @skip
        ldx     $4e                 ; the cursored row -> its boost slot
        inx
        jsl     Ot6CleaveSlot       ; Cleave only in the 3-BP slot
        bcc     @skip
        cmp     $01,s
        beq     @skip               ; its own: R and L always change the row
@swdheld: jsl    Ot6LoadoutHeld      ; another row shows it?  (mutant_rom.py's seam)
        bcc     @found
        pha                         ; [$01,s] it, [$02,s] the row's own
        lda     $03,s
        beq     @nope               ; the first pass: not yet
        lda     $02,s               ; may the row's own stand there?
        jsl     Ot6CleaveSlot
        bcc     @nope
        jsl     Ot6LoadoutAssign    ; the other row takes this one's tech
        pla
        bra     @found
@nope:  pla
@skip:  dey
        bne     @hop
        pla                         ; (the row's own)
        lda     $01,s
        bne     @none               ; both passes done: nothing may come here
        inc     a
        sta     $01,s
        bra     @pass
@none:  pla
        pla
        rtl
@found: ldx     $4e                 ; X = cursored row ($4f = 0, set by Open)
        inx                         ; -> the same row->slot mapping
        jsl     Ot6LoadoutAssign    ; pack the new tech (A) into slot X
        pla                         ; (the row's own)
        pla                         ; (the pass)
        pla                         ; drop delta
        rtl
.endproc

; [ does another row show this tech?  in: A = the tech.  out: carry set and X = ]
; that row's slot (1..3).  Rows as the page shows them (Ot6LoadoutSlotTech).
; A and Y preserved.
.proc Ot6LoadoutHeld
        .a8
        .i16
        phy
        pha                         ; [$01,s] the tech
        ldy     #$0001
@lp:    tya
        dec     a
        cmp     $4e
        beq     @next               ; the cursor's own row
        tya
        jsl     Ot6LoadoutSlotTech  ; A = what slot Y shows (clobbers X)
        cmp     $01,s
        beq     @hit
@next:  iny
        cpy     #$0004
        bcc     @lp
        pla
        ply
        clc
        rtl
@hit:   tyx
        pla
        ply
        sec
        rtl
.endproc

Ot6LoadoutNext:                     ; R shoulder -> next learned tech
        lda     #$01
        jmp     Ot6LoadoutCycleCore
Ot6LoadoutPrev:                     ; L shoulder -> previous learned tech
        lda     #$07
        jmp     Ot6LoadoutCycleCore

; [ per-frame input: mutate loadout state; tell C3 what to do next ]
; Reads the new-press joypad ($08 low = A/X/L/R, $09 high = B/Y/Sel/Start/dpad).
;   B      -> exit               (return A = 2)
;   Up/Dn  -> move slot cursor   (return A = 1: redraw)
;   L/R    -> cycle slot's tech  (return A = 1)
;   Select -> revert to AUTO     (return A = 1)
;   else                          (return A = 0: idle)
.proc Ot6LoadoutInput
        .a8
        .i16
        lda     $09                 ; dpad / B / Y / Select / Start
        bit     #$80                ; B -> exit
        beq     :+
        lda     #$02
        rtl
:       bit     #$08                ; Up
        beq     @dn
        lda     $4e
        bne     :+
        lda     #$03                ; wrap 0 -> 2 (pre-decrement, 3 rows)
:       dec     a
        sta     $4e
        lda     #$01
        rtl
@dn:    lda     $09
        bit     #$04                ; Down
        beq     @sel
        lda     $4e
        inc     a
        cmp     #$03                ; three rows (1x/2x/3x), no 0x
        bcc     :+
        lda     #$00                ; wrap 2 -> 0
:       sta     $4e
        lda     #$01
        rtl
@sel:   lda     $09
        bit     #$40                ; Y -> revert to AUTO.  (not Select: FF6's
                                    ;   default config aliases physical Select
                                    ;   onto the R bit, so it cannot be told
                                    ;   apart from the R-shoulder cycle.)
        beq     @lr
        longa
        lda     #$0000
        sta     f:OT6_LOADOUT       ; word = 0 = AUTO (the display recomputes it)
        shorta0
        lda     #$01
        rtl
@lr:    lda     $08                 ; A / X / L / R shoulders
        bit     #$20                ; L shoulder -> previous learned tech
        beq     @rsh
        jsl     Ot6LoadoutPrev
        lda     #$01
        rtl
@rsh:   lda     $08
        bit     #$10                ; R shoulder -> next learned tech
        beq     @idle
        jsl     Ot6LoadoutNext
        lda     #$01
        rtl
@idle:  lda     #$00
        rtl
.endproc

; [ price a loadout row ]
; The configurator lives in the menu object; it prices every row through this
; shim, which tail-calls Ot6CostFor (its rtl returns to the menu).
; in: A = attack id.  out: A = MP cost.  rtl.
.proc Ot6LoadoutCost
        .a8
        .i16
        jmp     Ot6CostFor          ; tail-call: same bank, its rtl returns for us
.endproc

; [ price a thief submenu row ]
; Ot6LoadoutCost's twin, for the second keyed table: Ot6ThiefListOpen and the
; menus price their rows through this shim.
;
; The branch here is the same branch Ot6AbilityCost's @steal arm makes.  The
; Steal row is not in Ot6ThiefCostTbl, because Ot6StealCost is its one
; authority, so a shim that only scanned the thief table would draw Steal at
; 0 while the charge took 4.  Splitting on Ot6ThiefIsNew in both places means
; the drawn price and the charged price come out of the same leaf for every
; row.
; in: A = row id.  out: A = MP cost.  preserves X and Y.  rtl.
.proc Ot6ThiefCost
        .a8
        .i16
        jsl     Ot6ThiefIsNew       ; carry set = a row past Steal (A preserved)
        bcc     @steal
        jmp     Ot6ThiefCostFor     ; tail-call: same bank, its rtl returns for us
@steal: jmp     Ot6StealCost        ; the Steal row's one authority
.endproc
