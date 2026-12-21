OT6_BREAK_TICKS := $10          ; a bit under vanilla stop duration ($12)

; ------------------------------------------------------------------------------
; [ the shared 16ths multiply: a16 A *= (mult/16), clamped to $ffff ]
;
; Shared by three 16-bit scalings, each "in 16ths" ($10 = 1x, $28 = 2.5x):
; monster HP (hpmul, off Ot6ShieldTbl), the per-step danger rate
; (Ot6DangerStep, off Ot6DangerMulW), and shielded damage (Ot6ShieldedDmg,
; off Ot6ShieldedMulW).
;
; A macro rather than a proc: Ot6ShieldedDmg runs inside the per-target
; damage loop and Ot6DangerStep runs on every field step, where a jsr's
; extra cycles do not fit.
;
; in:  a16/i16.  A = the multiplicand's low word, already also stored to
;      OT6_SCR_SLOT2; OT6_SCR_BIT = mult << 8 (an msb-first bit walker);
;      OT6_SCR_COLS = 0 (product bits 16-23).  Setting all three up is the
;      caller's job: each of the three sites loads its multiplier from a
;      different place, and Ot6DangerStep folds an unrelated store into the
;      same run, so only the loop below is common.
; out: A = clamp16(product / 16).  The /16 comes after the multiply on
;      purpose: (hp/16)*mult would zero the 15-hp intro trash.  The product
;      does need bits 16+ (8000 hp x 2.5 fits in 16 bits; the product
;      does not), which is why OT6_SCR_COLS carries the top byte.
; clobbers X and the three scratch cells; preserves Y.  Exits with X = the
; overflow word (0 unless clamped); no caller reads it.
; ------------------------------------------------------------------------------
.macro ot6_mul16ths
        ldx     #$0008
@bit:   asl                     ; product <<= 1 (24-bit)
        rol     OT6_SCR_COLS
        asl     OT6_SCR_BIT     ; next multiplier bit into carry
        bcc     @next
        clc
        adc     OT6_SCR_SLOT2   ; product += multiplicand
        bcc     @next
        inc     OT6_SCR_COLS
@next:  dex
        bne     @bit
        lsr     OT6_SCR_COLS    ; /16 (24-bit shift right x4)
        ror
        lsr     OT6_SCR_COLS
        ror
        lsr     OT6_SCR_COLS
        ror
        lsr     OT6_SCR_COLS
        ror
        ldx     OT6_SCR_COLS
        beq     @fits
        lda     #$ffff          ; clamp: the destination cells are 16-bit
@fits:
.endmacro

.proc Ot6SeedShields
        .a8
        .i16
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcs     @on             ; rage load onto a character: no shields
        rtl
@on:    lda     f:MonsterProp+16,x
        sta     OT6_SCR_BIT     ; stash the level (x gets repurposed)
        phx
        longa
        txa
        lsr
        lsr
        lsr
        lsr
        lsr                     ; monster prop offset / 32 = species id
        sta     OT6_SPECIES-8,y
        ; authored shields first: bosses and marked trash live in the
        ; override table; everyone else uses the level formula
        ldx     #$0000
@scan:  lda     f:Ot6ShieldTbl,x
        cmp     #$ffff
        beq     @formula
        cmp     OT6_SPECIES-8,y
        beq     @hit
        inx
        inx
        inx
        inx                     ; 4-byte records: species, shields, classes
        bra     @scan
@hit:   shorta0
        lda     f:Ot6ShieldTbl+3,x
        sta     OT6_BP_CLASS,y         ; authored class weaknesses (monster half)
        lda     f:Ot6ShieldTbl+2,x
        bra     @seed
@formula:
        ; no authored class row: seed the generated break-floor class so a
        ; formula species is still breakable by some weapon class. the byte
        ; is species-indexed: OT6_FLOOR_CLASS[species]. written
        ; unconditionally at every seed: it must not survive a Cmd_20 reload
        ; (no InitBattle clear), or the hud draws a stale class-weakness
        ; cell from the slot's prior occupant. the authored @hit path
        ; overwrites OT6_BP_CLASS (store above) so its mask wins; the floor
        ; is only the fallback for un-authored ids.
        ldx     OT6_SPECIES-8,y ; species id -> index (i16: 16-bit X)
        shorta0
        lda     f:OT6_FLOOR_CLASS,x
        sta     OT6_BP_CLASS,y         ; monster class-weak mask = floor class
        lda     OT6_SCR_BIT     ; level
        lsr
        lsr
        lsr
        clc
        adc     #$02            ; shields = 2 + level / 8 ...
        cmp     #$07
        bcc     @seed
        lda     #$06            ; ... capped at 6
@seed:  sta     OT6_SHIELD_CUR,y
        sta     OT6_SHIELD_MAX,y
        ; per-monster battle-start state the seed must not inherit on the
        ; Cmd_20 scene-change reload (multi-phase bosses, reinforcements, the
        ; whelk head's retract cycle): it re-runs the seed via InitMonsters
        ; with no InitBattle $3a20-$3ed3 clear. InitBattle already zeroes
        ; these on the fresh path, so this store is redundant there and
        ; required only on reload. monster path only (y >= $08 past @on):
        ; the character rows are never touched. the codex re-merge below
        ; restores reveals that were earned (chips write them through), so a
        ; same-monster retract cycle keeps its reveals.
        lda     #$00
        sta     OT6_REVEALED_ELEM,y         ; revealed weakness elements: stale bits, OR'd
                                ;   with the codex below, draw weaknesses as
                                ;   revealed from battle start instead of '?'
        sta     OT6_BOOST_REVEALED,y         ; revealed classes (monster half)
        sta     OT6_RVPEND_ELEM-8,y  ; pending reveals must not survive a
        sta     OT6_RVPEND_CLS-8,y   ;   Cmd_20 reload either
        sta     OT6_DEBIL-8,y        ; nor a Debilitator's added weakness
        jsr     Ot6FreshBreak        ; nor the slot's break, its flash, a
                                     ;   held gauge or any mark (below)
        jsr     Ot6FuseSeed          ; #561: does this species have a fuse?
                                     ;   (ot6_fuse.asm; clobbers a, b = 0)
        ; weakness codex: pre-reveal anything this save learned in past battles
        jsr     Ot6CodexActive  ; x = this save's page offset
        longa
        txa
        clc
        adc     OT6_SPECIES-8,y ; page + species
        tax
        shorta0
        lda     f:OT6_CODEX,x
        ora     OT6_REVEALED_ELEM,y
        sta     OT6_REVEALED_ELEM,y
        lda     f:OT6_CODEX_CLASS,x
SixMask:                        ; (mutant_rom.py's seam, #566: the row's mask)
        and     OT6_BP_CLASS,y  ; six classes: only what the body answers to
        ora     OT6_BOOST_REVEALED,y
        sta     OT6_BOOST_REVEALED,y
        shorta0
        jsr     Ot6ElemAdd      ; ot6: element adds (m6 weakness data)
        jsr     Ot6HpScale      ; ot6: difficulty transform (trash hp)
        plx
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ a body's break state, fresh: the seed's and an arrival's shared half ]

; the slot is not broken (a stale nonzero OT6_BROKEN_TICKS starts the body
; broken: Ot6Gate skips its turn, 2x damage, the hud shield cell draws the
; broken glyph), has no pending or live break flash (OT6_BRKTICK and
; OT6_BRKPAL sit past InitBP's shadow clear, so the seed's call is also
; their only power-on clear), no held gauge (#539) or breaking-hit mark
; (#542), none of Relm's marks (#538) and no pin (#546).  monster rows
; only (y >= $08).  a8, either index width; y = entity.  clobbers a
; (b = 0); preserves x/y.
.proc Ot6FreshBreak
        .a8
        lda     #$00
        sta     OT6_BROKEN_TICKS,y
        sta     OT6_BRKTICK-8,y
        sta     OT6_BRKPAL-8,y
        jsr     Ot6HitBit
        trb     OT6_HOLD
        trb     OT6_HITBRK
        trb     OT6_STILLMARK
        trb     OT6_STILLHELD
        trb     OT6_UNDERPAINT
        trb     OT6_UNDERLATE
        trb     OT6_STILLLATE
        trb     OT6_PINNING
        lda     #$00
        sta     OT6_WEAKLATE-8,y
        rts
.endproc

; ------------------------------------------------------------------------------

; [ a dead monster brought back into its slot starts fresh (#557) ]

; Cmd_24's revive arms (MonsterDeath_00, restore at full hp, and _02, at
; current hp: the AI's restore_monsters and its kin) put a monster back into
; a slot without InitMonsters, so the seed never runs for it.  A body that
; died broken (Baren Falls' Piranhas: one shield, ten hp, so the breaking
; hit is the killing one) came back with its 0 shields and the broken timer
; still running (Ot6Tick counts on while a monster is out), skipping turns,
; taking double and drawing the broken glyph until the timer ran out and
; Ot6Tick refilled it.  So a body in the died/escaped set ($3a3a, AfterAction1
; sets it at wound/petrify/zombie) gets its full shields and a fresh break
; state as it returns.  What stays: the reveals (the species' knowledge, in
; the codex too) and a Debilitator's weakness, which vanilla's revive keeps
; in $3be0 as well.  A monster only hidden (MonsterDeath_01/03/04: not in
; $3a3a) and shown again is the same body stepping back in, and keeps its
; state; one never shown yet (a formation's hidden members, Rizopas) was
; seeded at battle start and is fresh already.
; called from MonsterDeath_02 before its trb $3a3a.  a8/i8, y = entity,
; a = the monster's bit ($3019,y).  preserves a/x/y.
.proc Ot6Arrive
        .a8
        bit     $3a3a
        beq     done            ; not back from the dead: nothing to renew
        pha
        lda     OT6_SHIELD_MAX,y
        sta     OT6_SHIELD_CUR,y
        jsr     Ot6FreshBreak
        pla
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ a monster Life or Reraise raises starts fresh too ]

; the other way back from the dead: a wound cleared by status removal
; (RemoveStatus_06/07, the Life family and ReraiseEffect's Life) reaches
; _c2469c, vanilla's monster revive, which drops the body from $3a3a.  The
; same renewal as Ot6Arrive, on the same test (still in $3a3a: counted dead),
; and only when the wound is what this update clears ($f4 bit 7, the status
; 1/2 clear mask; $3ee4 still holds it here, CalcStatus writes later), so a
; zombie or a stone lifted from a monster that is not wounded keeps its
; state.  characters never: y < $08 is a player character's revive, and
; their break state does not exist.
; called at _c2469c's head.  a16 (UpdateStatus' longa), either index width;
; y = entity.  preserves x/y and the caller's flags; clobbers a (_c2469c
; reloads it).
.proc Ot6Revive
        php
        shorta
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcc     done            ; a character: vanilla's revive alone
        lda     $3019,y
        bit     $3a3a
        beq     done            ; not counted dead: nothing to renew
        lda     $f4
        bpl     done            ; this update does not clear the wound
        lda     $3ee4,y
        bpl     done            ; nor was it wounded
        lda     OT6_SHIELD_MAX,y
        sta     OT6_SHIELD_CUR,y
        jsr     Ot6FreshBreak
done:   plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ element adds: widen a species' weak-element byte at monster seed time ]

; A runtime transform like Ot6HpScale, applied one hook later than the
; load: the mask is OR'd into the loaded weak byte $3be0,y (LoadRageProp
; stores it from MonsterProp+25 immediately before the seed hook), so the
; chip path, vanilla's weak x2 damage, and the hud weakness slots all
; read one truth. re-loads (retract cycles, scene changes) re-apply the
; OR: idempotent by construction.
;
; every row in the table is decoded from monster_prop.dat at species*32
; +$19 (vanilla's own weak-byte offset, battle_main.asm:7517 loads
; MonsterProp+25) and checked against +$17 (absorb) and +$18 (null): no
; row here puts a chip trigger on an absorber.
;
; called from the tail of Ot6SeedShields, monster path only. a8/i16,
; y = entity offset, species stashed at OT6_SPECIES-8,y. clobbers a/x
; (the caller stack-saved x). exits a8.

.proc Ot6ElemAdd
        .a8
        .i16
        longa
        ldx     #$0000
@scan:  lda     f:Ot6ElemAddTbl,x
        cmp     #$ffff
        beq     @none
        cmp     OT6_SPECIES-8,y
        beq     @hit
        inx
        inx
        inx
        inx                     ; 4-byte records: species, elements, pad
        bra     @scan
@hit:   shorta0
        lda     f:Ot6ElemAddTbl+2,x
        ora     $3be0,y
        sta     $3be0,y
        rts
@none:  shorta0
        rts
.endproc

; per-species element adds: .word species id, .byte element mask
; (fire $01 .. water $80), .byte pad; $ffff terminates.
Ot6ElemAddTbl:
        .word   $0130
        .byte   $40, $00        ; l.20 magic: + earth (reflect: quake reaches
                                ;   it; route-wor-thamasa 4.2)
        .word   $0143
        .byte   $40, $00        ; l.70 magic: + earth (the same)
        .word   $00bc
        .byte   $20, $00        ; phase: + holy (keeps ice; the phoenix
                                ;   cave's party 1 holds no ice:
                                ;   route-wor-locke 3)
        .word   $0134
        .byte   $01, $00        ; whelk head: + fire
        .word   $0103
        .byte   $20, $00        ; vargas: + holy
        .word   $0042
        .byte   $08, $00        ; m-tekarmor: + poison (keeps bolt)
        .word   $009f
        .byte   $08, $00        ; heavyarmor: + poison (keeps bolt|water)
        .word   $0002
        .byte   $04, $00        ; templar: + bolt (keeps poison)
        .word   $014a
        .byte   $09, $00        ; kefka (narshe defense): + poison|fire
        .word   $0104
        .byte   $02, $00        ; tunnelarmor: + ice (keeps bolt|water)
        .word   $0086
        .byte   $08, $00        ; cirpius: + poison
        .word   $007a
        .byte   $08, $00        ; tusker: + poison (keeps fire)
        .word   $005c
        .byte   $08, $00        ; sand ray: + poison (keeps ice|water)
        .word   $005d
        .byte   $08, $00        ; areneid: + poison (keeps ice|water)
        .word   $0012
        .byte   $08, $00        ; rhodox: + poison
        .word   $0015
        .byte   $08, $00        ; rhinotaur: + poison
        .word   $0018
        .byte   $08, $00        ; stray cat: + poison
        .word   $001d
        .byte   $08, $00        ; baskervor: + poison
        .word   $001f
        .byte   $08, $00        ; chimera: + poison
        .word   $0078
        .byte   $08, $00        ; red fang: + poison
        .word   $007b
        .byte   $08, $00        ; ralph: + poison
        .word   $0117
        .byte   $07, $00        ; atmaweapon: + fire|ice|bolt
        .word   $010b
        .byte   $84, $00        ; number 128 body: + bolt|water
        .word   $013f
        .byte   $04, $00        ; right blade: + bolt
        .word   $0140
        .byte   $04, $00        ; left blade: + bolt
        .word   $0116
        .byte   $80, $00        ; flameeater: + water
        .word   $0168
        .byte   $04, $00        ; ultros 4: + bolt
        .word   $ffff

; ------------------------------------------------------------------------------

; [ difficulty transform: scale trash battle hp at monster seed time ]

; A runtime transform: both battle-ram copies of the loaded hp ($3bf4
; current, $3c1c max, LoadMonsterProp's only hp stores; every monster load
; goes through it) are multiplied by a per-band value in 16ths, clamped
; at $ffff.
;
; exemptions, by construction:
;   - authored species (any Ot6ShieldTbl row: bosses + tutorial trash):
;     their hp is authored directly, so this transform stays out of it
;   - $3a47.7 battles (Cmd_20 scene change, monsters carry hp): the
;     cells hold prior-stage hp, transformed once already, and
;     LoadMonsterProp's own hp store honors the same gate
;   - rage loads never reach here (character path exits the seed hook)
;
; stamina stays vanilla: LoadMonsterProp derives it from max hp before
; this hook runs, deliberately, since it is a stat rather than an hp copy.
; fraction-of-hp attacks (doom gaze etc.) read the transformed cells at
; cast time and scale with the monster, which is correct.
;
; called from the tail of Ot6SeedShields, monster path only. a8/i16,
; y = entity offset ($08+), species already stashed at OT6_SPECIES-8,y.
; preserves y (x is stack-saved by the caller); exits a8, b=0.
; clobbers the OT6_SCR battle scratch (init-time: nothing else live).

.proc Ot6HpScale
        .a8
        .i16
        lda     $3a47
        bmi     done            ; monsters kept hp: no fresh load to scale
        longa
        ldx     #$0000
@scan:  lda     f:Ot6ShieldTbl,x
        cmp     #$ffff
        beq     @band           ; end of table: non-authored, transform
        cmp     OT6_SPECIES-8,y
        beq     @exempt         ; authored species: hp is theirs to keep
        inx
        inx
        inx
        inx
        bra     @scan
@band:  lda     OT6_SPECIES-8,y ; species -> survey band 0-3
        ldx     #$0000
        cmp     #$0060
        bcc     @mul
        inx
        cmp     #$00c0
        bcc     @mul
        inx
        cmp     #$0100
        bcc     @mul
        inx
@mul:   shorta0
        lda     f:Ot6HpMulTbl,x
        cmp     #$10
        beq     done            ; 1x: identity, leave the cells alone
        longa                   ; b cleared above: a = the mult byte
        sta     OT6_SCR_IDX     ; kept across both cells
        lda     $3bf4,y
        jsr     hpmul
        sta     $3bf4,y         ; current hp
        lda     $3c1c,y
        jsr     hpmul
        sta     $3c1c,y         ; max hp
@exempt:
        shorta0
done:   rts

; [ a = clamp16(a * mult / 16), mult byte in OT6_SCR_IDX ]
; a16/i16. the multiplicand is monster HP, so the product needs
; bit 16+ (8000 hp x 2.5 = 20000 fits, but its product does not). see
; ot6_mul16ths at the top of this file for the shift-add and for why the
; /16 comes after the multiply. clobbers x + scratch; preserves y.
hpmul:  .a16
        sta     OT6_SCR_SLOT2   ; multiplicand
        lda     OT6_SCR_IDX
        xba
        sta     OT6_SCR_BIT     ; mult << 8: msb-first bit walker
        clr_a
        sta     OT6_SCR_COLS    ; product bits 16-23
        ot6_mul16ths
        rts
.endproc

; hp multiplier per species-id band, in 16ths ($10 = 1x, $28 = 2.5x).
; bands follow the species survey: $00-$5f the wob trash the demo
; fights, $60-$bf mid trash, $c0-$ff late trash, $100+ bosses/events.
; authored rows are exempt before this table applies; $100+ stays
; 1x so unauthored event species (doom gaze's saved-hp reload in
; particular, which re-seeds current hp after LoadMonsterProp's store)
; never compound across encounters. shielded resistance (Ot6ShieldedMulW)
; carries the fight-length load instead of this multiplier.
Ot6HpMulTbl:
        .byte   $10             ; $000-$05f
        .byte   $10             ; $060-$0bf
        .byte   $10             ; $0c0-$0ff
        .byte   $10             ; $100+

; ------------------------------------------------------------------------------

; [ encounter-rate knob + reward conservation ]

; the per-step encounter danger increment and random-battle rewards are
; scaled by inverse factors, so combat time per step and xp/gil per step
; both track vanilla. the two knobs are 16ths and their product is
; pinned at $100 (1.0) by the conservation rule; change them as a pair
; or the level/shop pacing drifts.

Ot6DangerMulW:
        .word   $0008           ; per-step danger increment x 8/16 (0.5x)
Ot6RewardMulW:
        .word   $0020           ; random-battle xp+gil x 32/16 (2x)

; [ suppress sub-map encounters that the vanilla field cannot start ]

; Map 225's north bridge shaft is a z-loop ladder: its diagonal tiles
; change the party between z 0/2/3 while a step is resolving.  If
; CheckBattleSub rolls on that ladder, EventScript_RandBattle stops
; forever at $ca0029 waiting for the pre-battle scroll/object movement
; to settle; the battle flag never comes up and player control never
; returns (measured: the (29,41)->(30,41) step, 66b8908 -- a PRE-battle
; hang, battleLoadStarted never sets, with no Shadow in the party).
; The rectangle is the shaft's complete authored route (x 29..40,
; y 31..61); other rooms in composite map 225 lie outside it and keep
; their encounter pool.
;
; Map 132 (the Phantom Forest corridor, whose bridge tile (16,8) is prop
; $04 over the z-1 floor (16,9)) carried a second rectangle (x 14..17,
; y 8..9) from 160ae8e, authored against ONE stall seen on a ROM whose
; Shadow-leave roll (1-in-16 after a won battle with Shadow aboard)
; jumped mis-banked into an STP -- fixed in 3fffb2a.  Re-measured on the
; fixed ROM with the rectangle gone (probe_forest_bridge.lua, deleted in
; 895b8e67, last version at f202b0b5; issue
; #147, 2026-09-07): 40 attempts, 120 encounters fought and won with
; Shadow aboard, 50 of them rolled inside the old rectangle (10 on
; (16,8) itself), 4 passed Shadow rolls in all (one on (15,8)), and every one
; released the party 44 frames after the battle table cleared; no
; stall.  gen_sabin_forest's own crossing drew its battle on (16,8) and
; passed.  The forest keeps its whole encounter pool.
;
; CheckBattleSub has already proved the party is tile-aligned and
; cleared its one-step $57 request before calling.  Return carry SET to
; run the normal danger/encounter path, CLEAR to consume this step
; without adding danger or advancing the battle RNG.  a8/i16; preserves
; a/x/y and every status bit except the carry result.

.proc Ot6AllowSubBattle
        .a8
        .i16
        php
        longa
        pha
        phy
        lda     a:$0082
        cmp     #$00e1          ; field map 225, Zozo interiors
        bne     Allow
        ldy     a:$0803         ; active party object's property offset
        lda     a:$086a,y       ; x in 1/16-tile units
        cmp     #$01d0          ; x < 29
        bcc     Allow
        cmp     #$0290          ; x > 40
        bcs     Allow
        lda     a:$086d,y       ; y in 1/16-tile units
        cmp     #$01f0          ; y < 31
        bcc     Allow
        cmp     #$03e0          ; y > 61
        bcs     Allow
        ply
        pla
        plp
        clc                     ; suppress the unsafe roll
        rtl
Allow:  ply
        pla
        plp
        sec
        rtl
.endproc

; [ per-step danger increment, scaled ]

; replaces the vanilla `lda $1f6e / adc f:<rate table>,x` pair in the two
; per-step battle checks (CheckBattleSub in field, CheckBattleWorld on
; the world map): the caller loads its own rate table entry, this scales
; it and adds the danger counter. a16/i16 (both call sites), entry a =
; the vanilla rate; exit a = $1f6e + rate * Ot6DangerMulW / 16 with
; carry = 16-bit overflow, so the caller's bcc/#$ff00 clamp is
; unchanged. at $10 the scale is exact identity (product/16 = rate).
; preserves x/y and db; the 24-bit shift-add uses the OT6_SCR battle
; scratch (no battle is live during a field step; field/world code
; never touches $3ecc-$3ed3).

.proc Ot6DangerStep
        .a16
        .i16
        phb
        phx
        pea     $7e7e
        plb
        plb                     ; db = $7e: absolute rmw on the scratch
        sta     OT6_SCR_SLOT2   ; multiplicand (the rate)
        lda     f:Ot6DangerMulW
        and     #$00ff
        xba
        sta     OT6_SCR_BIT     ; mult << 8: msb-first bit walker
        lda     #$0000
        sta     OT6_SCR_COLS    ; product bits 16-23
        sta     a:OT6_RANDPEND  ; step hygiene: word-clears the random-
                                ;   encounter marker AND last battle's
                                ;   flag. runs before this step's roll,
                                ;   so a trigger still marks; kills any
                                ;   pre-first-battle ram junk the moment
                                ;   the player takes a danger-checked
                                ;   step (see the OT6_RANDBTL comment)
        ot6_mul16ths            ; saturates; the caller clamps the sum anyway
        clc
        adc     a:$1f6e         ; the danger counter (same cell the callers
        plx                     ;   see: db=$7e is wram, db=$00 mirrors it)
        plb
        rtl
.endproc

; [ mark the coming battle as a random encounter ]

; called from the two trigger-success paths (right after they zero the
; danger counter). InitBP consumes the marker into OT6_RANDBTL, so it
; can never outlive one battle. a8 at both sites; clobbers a.

.proc Ot6MarkRandom
        .a8
        lda     #OT6_RANDMAGIC
        sta     f:$7e0000+OT6_RANDPEND
        rtl
.endproc

; [ scale a random battle's xp and gil by the inverse of the rate knob ]

; called from WinBattle immediately after the per-monster reward sums:
; exp is 24-bit at $2f35-$2f37, gil 24-bit at $2f3e-$2f40. event and
; boss battles never carry the OT6_RANDBTL flag and pass through
; untouched; veldt battles carry it but their exp sum is zero by
; vanilla's own rule, so only their gil scales. runs BEFORE the cat-hood
; gil double and the per-character exp divide, so relics and party size
; stack on the scaled sums exactly as they stack on vanilla's.
; a16/i16 at the call site; clobbers a/x/y and the OT6_SCR scratch
; (init-time victory path: the hud builder is not concurrent).

.proc Ot6RewardScale_ext
        .a16
        .i16
        lda     a:OT6_RANDBTL-1 ; flag in the high byte (word read at -1:
        and     #$ff00          ;   $57bc pending is zeroed by init)
        beq     done
        ldx     #$2f35          ; exp sum
        jsr     scale24
        ldx     #$2f3e          ; gil sum
        jsr     scale24
done:   rtl

; [ 24-bit sum at 0,x *= Ot6RewardMulW / 16, clamped $ffffff ]
scale24:
        lda     a:$0000,x
        sta     OT6_SCR_SLOT2   ; value low word
        lda     a:$0001,x
        and     #$ff00
        xba
        sta     OT6_SCR_BIT     ; value high byte
        stz     OT6_SCR_IDX     ; product bits 0-15
        stz     OT6_SCR_COLS    ; product bits 16-31
        phx
        lda     f:Ot6RewardMulW
        and     #$00ff
        xba
        tay                     ; mult << 8: msb-first walker in y
        ldx     #$0008
@bit:   asl     OT6_SCR_IDX
        rol     OT6_SCR_COLS    ; product <<= 1 (32-bit)
        tya
        asl
        tay                     ; next multiplier bit into carry
        bcc     @next
        lda     OT6_SCR_IDX
        clc
        adc     OT6_SCR_SLOT2
        sta     OT6_SCR_IDX
        lda     OT6_SCR_COLS
        adc     OT6_SCR_BIT
        sta     OT6_SCR_COLS
@next:  dex
        bne     @bit
        ldx     #$0004
@shr:   lsr     OT6_SCR_COLS    ; /16 (32-bit shift right x4)
        ror     OT6_SCR_IDX
        dex
        bne     @shr
        plx
        lda     OT6_SCR_COLS
        cmp     #$0100
        bcc     @fit
        lda     #$00ff          ; clamp: the sums are 24-bit
        sta     OT6_SCR_COLS
        lda     #$ffff
        sta     OT6_SCR_IDX
@fit:   lda     OT6_SCR_IDX
        sta     a:$0000,x
        shorta
        lda     OT6_SCR_COLS
        sta     a:$0002,x       ; byte store: +3 is not ours to touch
        longa
        rts
.endproc

; ------------------------------------------------------------------------------

; [ chip shields on an elemental weakness hit ]

; called from the weak-element branch of CalcTargetDmg.
; a8, y = target, $11a1 = attack elements, preserves x/y. index width
; varies: the per-target damage loop runs i8 (CalcAttackEffect is .i8),
; so everything here is width-agnostic except the codex store, which
; pins i16 for its word-sized species load.

.proc Ot6Chip
        .a8
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcc     done            ; characters have no shields
        lda     OT6_BROKEN_TICKS,y
        bne     done            ; already broken: no chip until recovery
        lda     $3be0,y
        and     $11a1
        pha                     ; matched weakness bits
        lda     OT6_REVEALED_ELEM,y
        ora     OT6_RVPEND_ELEM-8,y     ; bits already banked this action
        eor     #$ff                    ;   are not "new" either
        and     $01,s
        beq     merge           ; all matched bits already revealed
        pha                     ; newly revealed bits
        jsl     Ot6ElemMsg_ext  ; "Weak against fire" etc. ($15 + element),
        nop                     ;   none for a body with no gauge (was
                                ;   `lda #$15 / sta $3401`; ot6_weakline.asm)
        pla
@bit:   lsr
        bcs     merge           ; message index for the lowest new element
        inc     $3401
        bra     @bit
merge:  jsr     Ot6Hold         ; #539: the gauge shows this hit with its hit
        pla                     ; bank the matched weaknesses as pending:
        ora     OT6_RVPEND_ELEM-8,y     ;   the on-screen reveal must land on
        sta     OT6_RVPEND_ELEM-8,y     ;   the damage frame, and this runs at
                                ;   damage calc, frames earlier.
                                ;   Ot6RevealCommit moves pending into
                                ;   OT6_REVEALED_ELEM (and every same-species
                                ;   slot) at the numeral.
        ; learn it forever: codex entry = everything known so far, pending
        ; included (seed merged the old codex bits in, so this is monotonic).
        ; species is a word: pin i16 for the load, since the caller's i8
        ; would truncate species >= $100 onto the wrong codex slot.
        ; entity offsets survive the rep: 8-bit index mode forces the
        ; high bytes to zero.
        php
        longi
        phx
        lda     OT6_DEBIL-8,y   ; a weakness Debilitator added is this body's,
        eor     #$ff            ;   not the species': the codex never learns it
        and     OT6_RVPEND_ELEM-8,y
        sta     OT6_SCR_IDX
        lda     OT6_DEBIL-8,y
        eor     #$ff
        and     OT6_REVEALED_ELEM,y
        ora     OT6_SCR_IDX
        pha
        jsr     Ot6CodexActive
        longa
        txa
        clc
        adc     OT6_SPECIES-8,y
        tax
        shorta0
        pla
        sta     f:OT6_CODEX,x
        plx
        plp
        lda     OT6_SHIELD_CUR,y
        beq     done            ; shieldless monster
        jsr     Ot6RuneChipMark ; #563: Break Blade takes no second shield
        dec     a
        jsr     Ot6Conductor    ; #328: Ramuh's signature takes one more
        jsr     Ot6Underpaint   ; #538: and Underpainting one more
        sta     OT6_SHIELD_CUR,y
        bne     done
        lda     #OT6_BREAK_TICKS
        sta     OT6_BROKEN_TICKS,y         ; shields down: break
        jsr     Ot6HitBroke                ; #542: this hit is judged shielded
                                           ; (the flash and the cleave come
                                           ;   with the hit's numeral: #539,
                                           ;   Ot6EvApply)
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ every landed hit: weapon-class chip, Shadow's divine, then the factor ]

; replaces the bare broken-double jsl at the elemental join @0c1e, so it
; runs for every damaging hit against every target, including hits whose
; element was absorbed/nulled/forcefielded (the blade still lands) and
; hits with no element at all (most weapons). a8 (CalcTargetDmg pins it);
; the damage loop runs i8, so pin i16 here for the chip's species/codex
; indexing; entity offsets survive the rep, because 8-bit index mode forces
; the high bytes to zero. preserves x/y.
;
; the assassinate gate comes after the class chip (and after Ot6Chip's
; element chip, one call earlier at @0c0e) so a hit that empties the last
; shield reads its own break: Shadow's breaking hit is his kill
; (Ot6AssassinateGate, ot6_divine.asm).  The damage factor is judged on the
; state before the hit (#542): the breaking hit is halved as a shielded hit
; (OT6_HITBRK), and only hits on a body already Broken are doubled.

.proc Ot6HitJoin
        .a8
        php
        longi
        jsr     Ot6BumRushTake  ; ot6 #388: each Bum Rush blow takes a shield
        jsr     Ot6BreakBladeTake ; ot6 #563: and each Break Blade hit
        jsr     Ot6ClassChip
        jsr     Ot6AssassinateGate      ; ot6: shadow's break is his divine
        jsr     Ot6ShieldedDmg  ; ot6: sturdiness while shields hold
        jsr     Ot6SuplexTrain  ; ot6: Sabin suplexes a train (#410)
        plp
        jmp     Ot6BrokenDmg    ; tail-call: its rtl returns to vanilla
.endproc

; ------------------------------------------------------------------------------

; [ the joke, made true: a Suplex that lands on the Ghost Train wins (#410) ]

; FF6's best-known gag is Sabin suplexing the Phantom Train.  In OT6 it ends
; the fight: a landed hit of attack $5f (Suplex; $3410, the attack the
; action's target init recorded, InitTarget_02) on the Ghost Train
; (species $0106, OT6_SPECIES) by a character deals the train's whole
; current HP.  Nothing else changes: any other attack on the train, and a
; Suplex on any other monster, pass through untouched.  The kill is its own
; proc so the suites can watch it fire (battle_suplex, battle_suplextrain).
; a8/i16 (the join pinned i16), x = attacker, y = target, $f0 = 16-bit
; damage.  preserves x/y.

.proc Ot6SuplexTrain
        .a8
        .i16
        txa                     ; attacker entity offset, width-neutral test
        cmp     #$08
        bcs     done            ; a monster's attack: never
        tya
        cmp     #$08
        bcc     done            ; a character target: never
        lda     $3410
        cmp     #$5f            ; ATTACK::SUPLEX
        bne     done
        lda     $f2
        lsr
        bcs     done            ; a resolved heal: never
        longa
        lda     OT6_SPECIES-8,y
        cmp     #$0106          ; MONSTER::GHOSTTRAIN
        shorta
        bne     done
        jmp     Ot6SuplexTrainKill
done:   rts
.endproc

.proc Ot6SuplexTrainKill
        .a8
        .i16
        longa
        lda     $3bf4,y         ; the train's current HP
        sta     $f0             ;   is the hit's damage
        shorta
        rts
.endproc

; ------------------------------------------------------------------------------

; [ chip shields on a weapon-class weakness hit ]

; the class twin of Ot6Chip, called from Ot6HitJoin for every landed hit:
; class chip is not gated on the attack having an element. a8/i16 (the
; join pinned i16), y = target, OT6_ATKCLASS = the attack's class byte
; (set at load time by Ot6WeaponClass/Ot6SkillClass/Ot6ItemClass).
; preserves x/y. same flow as the elements: reveal, message, codex,
; chip, break. differences, by design:
;   - no vanilla x2 on a class-weak hit: the damage bonus for classes
;     is the break window itself (elemental weak x2 is vanilla's rule
;     and stays vanilla's alone)
;   - wound/petrify and heal-flagged hits never chip (elements cannot
;     reach their weak branch in those states, so this matches rather
;     than adds a rule; the one difference is undead drain-reversal,
;     which element chip allows, following vanilla, and class chip
;     does not)

.proc Ot6ClassChip
        .a8
        .i16
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcc     done            ; characters have no shields
        lda     f:$7e0000+OT6_ATKCLASS
        beq     done            ; classless action: chips nothing
        bmi     done            ; null-break property: teaches nothing
        jsl     Ot6ClassMatch_ext      ; monster's class weaknesses: the bit
                                ;   matched, or the six for a body every
                                ;   type breaks, in OT6_SCR_BIT (was `and
                                ;   OT6_BP_CLASS,y` .. `sta OT6_SCR_BIT`;
                                ;   ot6_weakline.asm)
        beq     done            ; no match
        nop                     ; (the bytes of the old store: bank $f0's
        nop                     ;   code after it keeps its place)
        lda     OT6_BROKEN_TICKS,y
        bne     done            ; already broken: no chip until recovery
        lda     $3ee4,y
        bit     #$c0
        bne     done            ; wound/petrify: the hit was theater
        lda     $f2             ; resolved spell flags3 (absorb/undead-drain
        lsr                     ;   reversals already folded in); only bit 0
        bcs     done            ; means heal.  $20 can't-dodge and others ride
                                ; the same byte, and gating on the whole byte
                                ; silenced every flagged skill's chip
        lda     OT6_BOOST_REVEALED,y
        ora     OT6_RVPEND_CLS-8,y      ; banked this action is not new
        eor     #$ff
        and     OT6_SCR_BIT
        beq     merge           ; matched class already revealed
        jsr     Ot6ClassMsg     ; "Weak against straight swords" etc.
merge:  jsr     Ot6Hold         ; #539: the gauge shows this hit with its hit
        lda     OT6_SCR_BIT     ; bank the matched class as pending:
        ora     OT6_RVPEND_CLS-8,y      ;   committed to the revealed byte on
        sta     OT6_RVPEND_CLS-8,y      ;   the damage frame, like the elements
        ; learn it forever, like the elements (join already pinned i16)
        phx
        lda     OT6_RVPEND_CLS-8,y
        ora     OT6_BOOST_REVEALED,y
        pha
        jsr     Ot6CodexActive
        longa
        txa
        clc
        adc     OT6_SPECIES-8,y
        tax
        shorta0
        pla
        sta     f:OT6_CODEX_CLASS,x
        plx
        lda     OT6_SHIELD_CUR,y
        beq     done            ; shieldless monster
        dec     a
        jsr     Ot6Underpaint   ; #538: Underpainting takes one more
        sta     OT6_SHIELD_CUR,y
        bne     done
        lda     #OT6_BREAK_TICKS
        sta     OT6_BROKEN_TICKS,y         ; shields down: break
        jsr     Ot6HitBroke                ; #542: this hit is judged shielded
done:   rts
.endproc

; ------------------------------------------------------------------------------

; class bit index -> attack message (attack_msg_en.json): sword, dagger, blunt,
; ranged ($45-$48, the four v0.50 lines' slots), katana, spear ($4a, $4b;
; $49 is the esper rank line)
Ot6ClassMsgTbl:
        .byte   $45, $46, $47, $48, $4a, $4b

; OT6_SCR_BIT = the matched class bit -> $3401 = its message.  a8/i16, db=$7e.
; clobbers a; preserves x/y.
.proc Ot6ClassMsg
        .a8
        .i16
        phx
        ldx     #$0000
        lda     OT6_SCR_BIT
@bit:   lsr
        bcs     @msg
        inx
        bra     @bit
@msg:   jsl     Ot6ClassMsgPick_ext     ; Ot6ClassMsgTbl's, or "any weapon"
        sta     $3401
        plx
        rts
.endproc

; [ commit pending reveals on the damage frame: per-species, one frame ]
;
; the chips above run at damage calc, inside CalcAttackEffect's per-target
; loop; the damage the player sees lands when GfxCmd_0b allocates its
; numeral thread, hundreds of frames later.  so the chips bank into
; OT6_RVPEND_*.  each hit's numeral shows the weaknesses pending as its pass
; left them (#539: Ot6NumQueued's event, Ot6EvApply), and this walker moves
; whatever is still pending into the revealed bytes at the end of the
; script or the action (Ot6ShowFlush), the backstop for numeral-less
; actions (Scan, a take with no damage), so pending never outlives the
; action that banked it.
; the codex is per-species, so the commit writes every same-species slot's
; revealed byte in the same pass, and all siblings' icons appear on one
; frame.
; absent slots are written too when their species matches: harmless (their
; hud lines are disabled) and cheaper than a presence test.
;
; a8/i16 assumed pinned by the caller (Ot6ActionEnd pins; the _ext wrapper
; pins for C1).  db=$7e.  preserves x/y.
.proc Ot6RevealCommit
        .a8
        .i16
        phb                     ; pin db=$7e: every cell below is absolute
        phx                     ;   (battle RAM + the shadow tail), and one
        phy                     ;   caller is the C1 script engine, whose DB
        lda     #$7e            ;   is not ours to assume.
        pha
        plb
        ldy     #$0000          ; source monster slot offset 0,2..10
@src:   lda     OT6_RVPEND_ELEM,y
        xba
        lda     OT6_RVPEND_CLS,y
        jsr     Ot6RevealSibs   ; nothing pending: a no-op
        lda     #$00
        sta     OT6_RVPEND_ELEM,y
        sta     OT6_RVPEND_CLS,y
        iny
        iny
        cpy     #$000c
        bcc     @src
        jsr     Ot6BreakArm     ; the break flash rides the same edge, and
                                ;   rides it from here rather than from a second
                                ;   call site so it inherits both of this proc's
                                ;   callers (Ot6RevealPoll's numeral
                                ;   frame, and Ot6ActionEnd's numeral-less
                                ;   backstop) without touching ot6_boost.asm
        ply
        plx
        plb
        rts
.endproc

; ------------------------------------------------------------------------------

; [ #539: weaknesses revealed on every monster of a species ]
;
; y = the source monster's slot offset (0,2..10), a = class bits, b = element
; bits.  ORs them into the revealed bytes of every slot whose species is
; y's: the codex is per species, so all siblings' icons appear on one
; frame.  Absent slots are written too when their species matches:
; harmless (their hud lines are disabled) and cheaper than a presence test.
; a8/i16, db=$7e.  preserves x/y; clobbers a (b = 0).
.proc Ot6RevealSibs
        .a8
        .i16
        phx
        pha                     ; [$02,s] classes
        xba
        pha                     ; [$01,s] elements
        ora     $02,s
        beq     @out            ; nothing to reveal
        ldx     #$0000          ; sibling slot offset
@sib:   longa
        lda     OT6_SPECIES,x
        cmp     OT6_SPECIES,y
        shorta                  ; plain SEP #$20; shorta0's `tdc` sets Z
                                ;   from D and would wipe the compare
        bne     @skip
        lda     $01,s
        ora     $3e91,x         ; revealed elements (OT6_REVEALED_ELEM + 8)
        sta     $3e91,x
        lda     $02,s
        ora     $3ea5,x         ; revealed classes (OT6_BOOST_REVEALED + 8)
        sta     $3ea5,x
@skip:  inx
        inx
        cpx     #$000c
        bcc     @sib
@out:   pla
        pla
        plx
        tdc                     ; b = 0
        rts
.endproc

; ------------------------------------------------------------------------------

; [ #539: the gauge as the player has seen it ]
;
; See OT6_HOLD in ot6_memory.inc.  Ot6Hold runs at a take's first touch of
; a monster in an action, before the shields move: it holds the slot's
; gauge at the state it found, unless the slot is already held.  The chips
; call it where they bank a reveal (Ot6Chip, Ot6ClassChip: a reveal on a
; shieldless body is held too) and Ot6TakeShields before each shield.
; a8, either index width; y = entity offset ($08-$12).  db=$7e.  preserves
; x/y; clobbers a (b = 0).
.proc Ot6Hold
        .a8
        jsr     Ot6HitBit
        and     OT6_HOLD
        bne     @held           ; held already: it shows an earlier hit
        jsr     Ot6HitBit
        tsb     OT6_HOLD
        jsr     Ot6LiveGauge
        sta     OT6_SHOWN-8,y
        jsr     Ot6LiveMark     ; and the mark before it (#546): the odd byte
        sta     OT6_SHOWN-7,y
@held:  rts
.endproc

; y = entity offset ($08-$12) -> a = its live gauge: $80 broken, else the
; shield count.  a8, either index width.  preserves x/y.
.proc Ot6LiveGauge
        .a8
        lda     OT6_BROKEN_TICKS,y
        beq     :+
        lda     #$80
        bra     @dead
:       lda     OT6_SHIELD_CUR,y
@dead:  pha
        lda     $3ee4,y         ; status 1: wound/petrify ($c2) adds $40
        and     #$c2
        beq     :+
        pla
        ora     #$40
        rts
:       pla
        rts
.endproc

; [ the HUD's gauge read ]  y = slot offset (0,2..10) -> a = the gauge to
; draw: $80 broken, else the count (0 = shieldless), with $40 for a dead or
; petrified body, whose line draws empty.  The held gauge while the slot is
; held, else the live one.  a8/i16, db=$7e.  preserves x/y.
.proc Ot6ShownGauge
        .a8
        .i16
        phx
        longa
        tya
        lsr
        tax
        shorta0
        lda     f:Ot6HitBitTbl,x
        plx
        and     OT6_HOLD
        beq     @live
        lda     OT6_SHOWN,y
        rts
@live:  lda     $3eec,y         ; monster status 1: wound/petrify ($c2, the
        bit     #$c2            ;   hud's own dead test)
        beq     :+
        lda     #$40            ; (the line draws empty: the rest is moot)
        rts
:       lda     $3e90,y         ; OT6_BROKEN_TICKS + 8
        beq     :+
        lda     #$80
        rts
:       lda     $3e40,y         ; OT6_SHIELD_CUR + 8
        rts
.endproc

; [ a numeral is queued: note what it shows a held monster ]
;
; jsl from ShowDmgNumerals (battle_main.asm), once per single-target
; numeral command, just before it joins the battle-script queue; x = the
; target's entity offset.  For a held monster, push the event: the queue
; offset the command takes ($3a72), and the gauge and pending reveals as
; this pass left them.  Any widths, db any.  Preserves a/x/y/p.  rtl.
.proc Ot6NumQueued
        php
        rep     #$30
        .a16
        .i16
        pha
        phx
        phy
        phb
        shorta0
        lda     #$7e
        pha
        plb
        txa
        cmp     #$08
        bcc     @out            ; a character's numeral
        lda     $3a7c
        cmp     #$29            ; a status timer running out (_c25b06): no
        beq     @out            ;   hit to wait for; its change shows live (#546)
        longa
        txa
        and     #$00ff
        tay
        shorta0
        jsr     Ot6Hold         ; a blow that kills shows with its numeral
        jsr     Ot6EvPush
@out:   plb
        rep     #$30
        ply
        plx
        pla
        plp
        rtl
.endproc

; jsl from ShowDmgNumeralsMulti, before its one command for five or more
; targets is queued: an event for every held monster with a numeral in it
; ($33d0 not $ffff).  Any widths, db any.  Preserves a/x/y/p.  rtl.
.proc Ot6NumQueuedMulti
        php
        rep     #$30
        .a16
        .i16
        pha
        phx
        phy
        phb
        shorta0
        lda     #$7e
        pha
        plb
        ldy     #$0008
@t:     longa
        lda     $33d0,y
        inc     a
        shorta                  ; (sep keeps the 16-bit z)
        beq     @next           ; $ffff: no numeral for this monster
        lda     $3aa8,y         ; present
        lsr
        bcc     @next
        jsr     Ot6Hold
        jsr     Ot6EvPush
@next:  iny
        iny
        cpy     #$0014
        bcc     @t
        plb
        rep     #$30
        ply
        plx
        pla
        plp
        rtl
.endproc

; push one event for y (entity offset).  a8/i16, db=$7e.  preserves y;
; clobbers a/x.  A full ring drops the event (the flush still shows it).
.proc Ot6EvPush
        .a8
        .i16
        lda     OT6_EVTAIL
        inc     a
        cmp     #OT6_EVN
        bcc     :+
        lda     #$00
:       cmp     OT6_EVHEAD
        beq     @full
        pha                     ; the next tail
        lda     OT6_EVTAIL
        jsr     Ot6EvAt
        lda     $3a72           ; the offset this numeral command takes
        sta     OT6_EVQ,x
        jsr     Ot6HitBit       ; the slot's Underpainting spent by this hit
        and     OT6_UNDERLATE   ;   (or an earlier one), not shown: bit 7
        beq     :+              ;   (#580)
        lda     #$80
:       pha
        tya
        sec
        sbc     #$08
        ora     $01,s
        sta     OT6_EVQ+1,x     ; slot offset
        pla
        jsr     Ot6LiveGauge
        pha
        longa
        lda     $3bf4,y         ; hp: the pass's damage is applied, its
        shorta                  ;   death not yet marked (UpdateStatus)
        bne     :+
        pla
        ora     #$40            ; this blow kills it
        pha
:       pla
        sta     OT6_EVQ+2,x
        lda     OT6_RVPEND_ELEM-8,y
        sta     OT6_EVQ+3,x
        jsr     Ot6PendMark     ; the mark after this hit (#546), in the
        asl                     ;   class byte's bits 6-7 (the six
        asl                     ;   classes are bits 0-5)
        asl
        asl
        asl
        asl
        ora     OT6_RVPEND_CLS-8,y
        sta     OT6_EVQ+4,x
        pla
        sta     OT6_EVTAIL
@full:  rts
.endproc

; a = ring index -> x = its byte offset (index * OT6_EVLEN).  a8/i16.
; clobbers a (b = 0); preserves y.
.proc Ot6EvAt
        .a8
        .i16
        longa
        and     #$00ff
        pha
        asl
        asl
        clc
        adc     $01,s           ; * 5
        tax
        pla
        shorta0
        rts
.endproc
.assert OT6_EVLEN = 5, error, "Ot6EvAt multiplies by five"

; advance the ring's head.  a8/i16, db=$7e.  clobbers a.
.proc Ot6EvNext
        .a8
        lda     OT6_EVHEAD
        inc     a
        cmp     #OT6_EVN
        bcc     :+
        lda     #$00
:       sta     OT6_EVHEAD
        rts
.endproc

; [ show one event: its hit has landed ]
;
; x = the event's byte offset.  The slot's held gauge takes the event's; a
; gauge that turns broken here banks the break flash and its cleave
; (OT6_BRKTICK = $ff, which the caller's Ot6BreakArm fires); its pending
; weaknesses are revealed on every monster of the species.  An event whose
; slot is no longer held (a scene change mid-action: Ot6SeedShields released
; it) is skipped: the gauge it would set is not this slot's any more.
; a8/i16, db=$7e.  preserves x/y; clobbers a.
.proc Ot6EvApply
        .a8
        .i16
        phy
        lda     OT6_EVQ+1,x
        longa
        and     #$000e
        tay                     ; slot offset
        shorta0
        phx
        tya
        lsr                     ; monster slot 0-5 (b = 0: shorta0)
        tax
        lda     f:Ot6HitBitTbl,x
        plx
        bit     OT6_HOLD
        beq     @skip           ; released: a leftover event
        pha
        lda     OT6_EVQ+1,x
        bpl     :+
        lda     $01,s
        trb     OT6_UNDERLATE   ; #580: the mark it spent goes with it
:       pla
        lda     OT6_SHOWN,y
        pha                     ; the gauge shown before this hit
        lda     OT6_EVQ+2,x
        sta     OT6_SHOWN,y
        bpl     @kept           ; not broken after it
        pla
        pha
        bmi     @kept           ; broken before it too
        lda     #$ff
        sta     OT6_BRKTICK,y   ; this hit broke it: the flash and the cleave
@kept:  pla
        lda     OT6_EVQ+2,x
        and     #$c0            ; broken or killed by it: #561, Inferno's
        beq     :+              ;   shields go with its arm's hit, not at
        jsr     Ot6ArmShown     ;   the script's end
:       lda     OT6_EVQ+4,x     ; the mark after this hit (#546): bits 6-7
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sta     OT6_SHOWN+1,y
        lda     OT6_EVQ+3,x
        xba
        lda     OT6_EVQ+4,x
        and     #OT6_CLASSES    ; the classes alone
        jsr     Ot6RevealSibs
@skip:  ply
        rts
.endproc

; [ the script is over: show everything, release the gauges ]
;
; From the end of every battle script (Ot6ScriptEnd_ext) and every action
; (Ot6ActionEnd): the events left (a hit with no numeral, a ring that
; filled) are shown in order, a held gauge whose monster broke without a
; numeral to show it (OT6's Break, Filch) banks its flash, the holds go,
; and Ot6RevealCommit commits what is still pending and fires the flashes.
; a8/i16, db=$7e.  preserves x/y; clobbers a.
.proc Ot6ShowFlush
        .a8
        .i16
        phx
        phy
@ev:    lda     OT6_EVHEAD
        cmp     OT6_EVTAIL
        beq     @rel
        jsr     Ot6EvAt
        jsr     Ot6EvApply
        jsr     Ot6EvNext
        bra     @ev
@rel:   lda     OT6_HOLD
        beq     @commit
        ldy     #$0000
@slot:  phy
        longa
        tya
        lsr
        tax
        shorta0
        lda     f:Ot6HitBitTbl,x
        ply
        and     OT6_HOLD
        beq     @next
        lda     $3e90,y         ; broken now (OT6_BROKEN_TICKS + 8)
        beq     @next
        lda     OT6_SHOWN,y
        bmi     @next           ; and shown broken already
        lda     #$ff
        sta     OT6_BRKTICK,y
@next:  iny
        iny
        cpy     #$000c
        bcc     @slot
        lda     #$00
        sta     OT6_HOLD
@commit:
        stz     OT6_UNDERLATE   ; Relm's marks and a changed weakness show
        stz     OT6_STILLLATE   ;   (#580)
        jsr     Ot6WeakShown
        stz     OT6_PINNING     ; a pin never outlives its action (#546):
                                ;   UpdateStatus has run by every script's end
        jsr     Ot6RevealCommit
        ply
        plx
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the break moment: fire every pending monster's break, sound it once ]
;
; The chips above empty the gauge inside CalcAttackEffect's per-target
; loop, at damage calc, well before the damage frame the player sees.
; The numeral of the hit that broke it banks $ff in OT6_BRKTICK (#539,
; Ot6EvApply; a take with no numeral, at the script's end, Ot6ShowFlush) and
; this proc converts pending into a live flash on that frame.
;
; The cleave is not conditional on the flash.  Ot6BreakStart returns
; carry for "a break happened at this monster", which is a weaker
; condition than "the flash armed": on a break that also killed the
; monster the flash is refused (death owns the palette) but the sound
; still plays, panned to where the enemy is standing.
;
; The sound is once per pass, not once per slot: two monsters broken by
; the same action share one cleave, and a multi-hit action cannot
; double it either: only the event whose gauge turns broken banks the
; flash, and the hits after it find the gauge broken already.
;
; The sfx id $be is vanilla's Odin/Raiden cleave (btlgfx_main.asm:26049-
; 26055, the only site that plays it), queued by writing PlayAnimSfx's
; own four bytes (btlgfx_main.asm:3175-3182) rather than jsl-ing it,
; because PlayAnimSfx takes its pan in direct-page $10 and this proc
; does not own $10 in either of its contexts.  The pan is the broken
; monster's screen x, vanilla's own idiom for a monster-local sound (the
; death animation pans to w7e80c3 the same way, :22287-22294).
;
; a8/i16, db=$7e (Ot6RevealCommit pins it).  clobbers a/y.
.proc Ot6BreakArm
        .a8
        .i16
        lda     #$80
        pha                     ; $02,s: pan, centre until a slot really broke
        lda     #$00
        pha                     ; $01,s: did anything break this pass?
        ldy     #$0000          ; monster slot offset 0,2..10
@slot:  lda     OT6_BRKTICK,y
        cmp     #$ff
        bne     @next           ; idle, or already a live countdown
        jsr     Ot6BreakStart   ; y = slot offset; carry set = a break happened
        bcc     @next           ;   here (the flash may still have been
                                ;   refused on its own; the cleave is not
                                ;   conditional on owning the sprite)
        lda     $01,s
        bne     @next           ; the first broken slot owns the pan
        inc     a
        sta     $01,s
        lda     $80c3,y         ; w7e80c3: monster screen x (btlgfx_ram.inc:720,
        sta     $02,s           ;   used as a pan the same way at :22288)
@next:  iny
        iny
        cpy     #$000c
        bcc     @slot
        pla                     ; did anything break this pass?
        beq     @quiet
        pla                     ; pan: written only when a sound is queued,
        sta     $e9ea           ;   so a silent pass cannot overwrite a pan the
                                ;   animation engine queued this same frame
        lda     #OT6_BREAK_SFX
        sta     $e9e9           ; w7ee9e9: sound effect number
        lda     #$18
        sta     $e9e8           ; w7ee9e8: spc command $18 (play game sfx)
        lda     #$01
        sta     $e9ec           ; w7ee9ec: enable animation sound effect
        rts
@quiet: pla                     ; discard the unused pan
        rts
.endproc

; ------------------------------------------------------------------------------

; [ start one monster's break moment; y = monster slot offset ]
;
; The pending byte is consumed on every path, armed or not: a pending flash
; must never outlive the action that banked it (Ot6PipPending's rule).
;
; Two tiers.  A break is an event that happened at a place on the screen,
; and the cleave is sounded from here whatever the sprite is doing.  The
; white flash additionally has to own the sprite, and is refused on its
; own, without a message, when it cannot.
;
; Sounded, flash refused (this sprite is not ours to drive):
;   - the monster is wound/petrified ($3eec & $c2, the hud's own dead test);
;   - the breaking blow also killed it (hp is already zero by the numeral
;     frame, because damage lands at calc).  Death has its own 32-frame
;     animation which loads MonsterDeathPal into this palette slot and
;     repoints w7e80db at it for the whole fade (btlgfx_main.asm:22259-22266
;     and :22452-22458), so flashing here would paint the death fade white and
;     leave the sprite on whichever writer went last;
;   - the engine has already repointed the monster at palette 3 for an
;     animation of its own (AnimCmd_80_3b, :31329).  Same reason.
;
; Refused outright: the slot is not on the field ($3aa8 bit 0, the hud's own
; presence gate).  There is no monster and no screen position for a
; monster-local sound to come from, so nothing happens at all.
;
; a8/i16, db=$7e.  preserves y; clobbers a.
; out: carry set = a break happened here; sound it, panned to this monster.
.proc Ot6BreakStart
        .a8
        .i16
        lda     #$00
        sta     OT6_BRKTICK,y   ; pending consumed either way
        lda     $3aa8,y         ; monster present flags
        lsr
        bcc     @none           ; not on the field: no event to sound at all
        lda     $3eec,y         ; monster status 1
        bit     #$c2
        bne     @sound          ; wound/petrified
        lda     $3bfc,y         ; monster hp (lo/hi)
        ora     $3bfd,y
        beq     @sound          ; the breaking blow killed it: death owns the
                                ;   palette slot and the sprite byte
        lda     $80db,y         ; w7e80db: monster sprite data; bits 1-3 are the
        and     #$0e            ;   obj palette number, and vanilla only ever
        cmp     #$06            ;   assigns 0/1/2 to a monster (:4917-4921), so
        beq     @sound          ;   3 here means an animation owns the sprite
        lda     #OT6_BREAK_FLASH
        sta     OT6_BRKTICK,y
        sta     OT6_BRKLIVE     ; wake the painter (any nonzero will do; it
                                ;   recomputes the count as it walks)
        jsr     Ot6BreakPal
@sound: sec
        rts
@none:  clc
        rts
.endproc

; ------------------------------------------------------------------------------

; [ fill the engine's flash palette slot with white ]
;
; Obj palette 3 == w7e7e00::_11 == $7e7f60 (btlgfx_ram.inc:672 declares the
; array as 16 palettes of 32 bytes; the sprite drawer resolves a monster's
; palette number to w7e7e00::_8 + n*32 at btlgfx_main.asm:4294-4296).  It is
; the engine's own scratch for exactly this: flash_color_set writes it for the
; attacker flash (:23440) and MonsterDeathPal is loaded into it for the death
; fade (:22264).  Nothing else can be pointing at it, because monsters are only
; ever assigned palettes 0/1/2 (:4917-4921).
;
; The PPU update DMAs sprite palettes as one unconditional fixed $100-byte
; block from w7e7e00::_8 every frame (btlgfx_main.asm:1512-1518), so the
; palette rides a transfer the engine was making anyway, and the objects'
; palette number is set as the NMI builds them (Ot6MonObjPal): no extra vblank
; traffic.
;
; $7fff is white in BGR555; colour 0 stays transparent by the PPU's own rule,
; so the monster reads as a solid white cut-out.
;
; a8/i16, db=$7e.  preserves y; clobbers a.
.proc Ot6BreakPal
        .a8
        .i16
        phy
        longa
        lda     #$7fff
        ldy     #$0000
@fill:  sta     $7f60,y
        iny
        iny
        cpy     #$0020
        bcc     @fill
        shorta0
        ply
        rts
.endproc

; ------------------------------------------------------------------------------

; [ drive every live break flash, one main-loop frame ]
;
; Called from Ot6BgHud_ext: our own context in bank F0 with db=$7e, outside
; the C1 battle script engine (see Ot6RevealPoll's header for why this work
; stays out of that engine).
;
; Cadence: countdown 24..0, sprite on the flash palette while bit 2 of the
; counter is set, so 4 frames white, 4 frames normal, three times, ~0.4s.  That
; is vanilla's own flash rhythm (set_one_mon_pal waits 4 frames a phase,
; :23400-23410) with a third pulse, because a break is a bigger event than a
; monster taking its turn and has to be distinguishable from it.
;
; v0.64: this walk only counts.  The white is drawn by Ot6MonObjPal below, as
; the NMI builds the monster's sprite, and w7e80db is never written: up to
; v0.63 this walk parked the monster there on palette 3 for its white phases
; and handed its own bits back at each dark one, and vanilla saves w7e80db and
; writes the save back later (PushMonsterPalID/PopMonsterPalID at nearly every
; animation's start and end, the attacker flash's w7e7af0, the palette
; numbers w7e616e that AnimCmd_80_35's wash restores, AnimCmd_80_35/36's +/-
; $0a).  A save made in a white phase put the monster back on palette 3 after
; the flash had ended, for the rest of the fight: v0.63's Kefka at Narshe,
; Celes's Runic pushed inside a white phase and its pop came after the flash.
;
; It is not called at all when nothing is flashing; the gate lives inline at
; the call site rather than at the top of this proc, since the cycle margin
; on this path is tight (see OT6_BRKLIVE in ot6_memory.inc).  The walk
; recomputes OT6_BRKLIVE from what survives each tick, so a stale flag
; costs one walk and the byte needs no init clear.
;
; a8/i16, db=$7e (Ot6BgHud_ext's context).  clobbers a; preserves x/y.
.proc Ot6BreakFlash
        .a8
        .i16
        phy
        lda     #$00
        sta     OT6_BRKLIVE
        ldy     #$0000
@slot:  lda     OT6_BRKTICK,y
        beq     @next           ; idle
        cmp     #$ff
        beq     @next           ; pending: still waiting for the damage frame
        pha
        lda     $3aa8,y
        lsr
        bcc     @drop           ; slot emptied under us
        lda     $3eec,y
        bit     #$c2
        bne     @drop           ; died / petrified under us
        pla
        dec     a
        sta     OT6_BRKTICK,y
        beq     @next           ; the flash is over
        sta     OT6_BRKLIVE     ; still counting: keep the painter awake
        bra     @next
@drop:  pla                     ; discard the counter and stop driving
        lda     #$00
        sta     OT6_BRKTICK,y
@next:  iny
        iny
        cpy     #$000c
        bcc     @slot
        ply
        rts
.endproc

; [ the break flash's white, drawn as the monster's sprite is built ]
;
; jsl from one_mon_obj_set (btlgfx_main.asm @3935), in place of its `lda
; w7e80db,x / ora w7e80db+1,x / and w7e80e7+1,x`, the attribute bits every
; object of the monster takes: that, with the obj palette 3 (Ot6BreakPal's
; white) while the slot's flash is live on a white phase (the tick's bit 2,
; as Ot6BreakFlash counts it: 4 frames white, 4 not, three times).  So the
; white reaches the screen and w7e80db keeps the monster's own palette, and
; every save vanilla makes of it saves that (Ot6BreakFlash's header).
;
; In the battle NMI (UpdateSprites, after the screen is on).  Reads the main
; loop's OT6_BRKTICK, writes nothing: no scratch.  Cost, from the opcode
; table: 25 cycles more a monster drawn with no flash live (jsl, rtl, the bra
; past the old bytes, the tick's load and branch), 39 on a white frame; at
; most 7 calls a frame (six monsters, and one more for the double draw),
; against an NMI of ~21,000-24,500 (ot6_aura.asm).
; a8 (b = 0)/i16, db=$7e, x = the slot offset 0,2..10.  out: A (b = 0);
; preserves x/y.
.proc Ot6MonObjPal
        .a8
        .i16
        lda     OT6_BRKTICK,x
        beq     @own            ; idle
        cmp     #$ff
        beq     @own            ; pending: the damage frame is still to come
        and     #$04            ; (mutant_rom.py's seam: Ot6MonObjPal+10, the
        beq     @own            ;   phase bit) a dark phase
        lda     $80db,x
        and     #$f1
        ora     #$06            ; obj palette 3
        bra     @rest
@own:   lda     $80db,x
@rest:  ora     $80dc,x         ; w7e80db+1: the priority bits
        and     $80e8,x         ; w7e80e7+1
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the damage-frame trigger: poll the numeral counter, main loop ]
;
; Why a poll and not a hook in GfxCmd_0b.  A hook at that command's own
; entry, executing inside the C1 battle-script engine, locks up the fight:
; the engine's re-entrancy and register/stack contract around its
; WaitFrame is not one this code can honor.  So the walk runs from our
; own context instead and stays out of the engine.
;
; The trigger is equivalent and observable: GfxCmd_0b's first act is to
; advance the numeral thread counter $632e, so a change in that byte since
; the last main-loop tick means a numeral was allocated, i.e. the damage frame.
; The hud builder already runs every main-loop frame in bank F0 with DB=$7e,
; which is the context the walk wants.  Cost: at most one frame later than
; a hook would have been.
;
; the shadow byte is not init-cleared (it sits past InitBP's clear); a stale
; value costs one spurious commit at battle start, which finds pending empty
; (Ot6SeedShields zeroes it per slot) and does nothing.
; a8/i16, db=$7e (Ot6BgHud_ext's own context).  preserves x/y.
; out: carry set if this tick saw a numeral.  The counter can only be
; consumed once, so the edge is reported rather than duplicated into a
; second last-seen byte, and the one caller (Ot6BgHud) fans it out.
.proc Ot6RevealPoll
        .a8
        .i16
        lda     #$00
        pha                     ; [$01,s] a numeral appeared this tick
        lda     f:$7e0000+$632e ; single-target numeral counter
        cmp     f:$7e0000+OT6_NUMCTR
        beq     @multi
        sta     f:$7e0000+OT6_NUMCTR
        cmp     #$00            ; GfxCmd_0b's opening `and #$03` turns 4 into
        beq     @multi          ;   0 before it draws: only its closing inc,
        lda     #$01            ;   to 1..4, is a numeral appearing
        sta     $01,s
@multi: lda     f:$7e0000+$7b3d ; multi-target numeral counter (GfxCmd_03)
        cmp     f:$7e0000+OT6_MULCTR
        beq     @pop
        sta     f:$7e0000+OT6_MULCTR
        lda     #$02            ; (bit 1: the multi-target kind)
        ora     $01,s
        sta     $01,s
@pop:   lda     OT6_SCRIPTBUSY
        beq     @done           ; no script running: events wait for theirs
        longa
        lda     a:$0076         ; the script engine's command pointer (dp $76,
        sec                     ;   BtlGfx_04 walks it up from $2d6e)
        sbc     #$2d6e
        cmp     #$0100
        bcc     :+
        lda     #$00ff
:       shorta
        sta     OT6_SCR_IDX     ; the command running now
        lda     #$00
        sta     OT6_SCR_IDX+1   ; did a hit land this tick?
@ev:    lda     OT6_EVHEAD
        cmp     OT6_EVTAIL
        beq     @arm
        jsr     Ot6EvAt
        lda     OT6_EVQ,x
        cmp     OT6_SCR_IDX
        bcc     @land           ; an earlier command's numeral: past.  a
                                ;   single numeral's closing inc is the last
                                ;   thing GfxCmd_0b does, so by the first
                                ;   tick that sees it the engine has moved on
        bne     @arm            ; a later command's: not yet
        lda     $01,s           ; the running command's: only GfxCmd_03 shows
        and     #$02            ;   its numerals while it runs (it bumps its
        beq     @arm            ;   counter first, then waits them out)
@land:  jsr     Ot6EvApply
        jsr     Ot6EvNext
        lda     #$01
        sta     OT6_SCR_IDX+1
        bra     @ev
@arm:   lda     OT6_SCR_IDX+1
        beq     @done
        jsr     Ot6BreakArm     ; a break shown this tick: its flash and cleave
@done:  pla
        cmp     #$01            ; carry set: a numeral appeared this tick
        rts
.endproc

; ------------------------------------------------------------------------------

; [ double damage against a broken target ]

; the tail of Ot6HitJoin (the join of the elemental damage block, i.e.
; every hit). a8, y = target, $f0 = 16-bit damage, $f2 = resolved spell
; flags3 (bit 0 = this hit heals, absorb/undead-drain reversals folded
; in); width-agnostic on the index side (the damage loop runs i8).
; plain drains (bit 1, bit 0 clear) do double: vanilla's elemental-weak
; x2 applies to drains too, and the break window follows vanilla's rule.

.proc Ot6BrokenDmg
        .a8
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcc     done
        jsr     Ot6HitBit
        and     OT6_HITBRK
        bne     broke           ; #542: this hit broke it, so it landed on a
                                ;   shielded body: no double
        lda     OT6_BROKEN_TICKS,y
        beq     done            ; not broken
        lda     $f2             ; heal bit only; the whole-byte gate let
        lsr                     ;   $20 can't-dodge block the double for
        bcs     done            ;   every beam and skill that carries it
        asl     $f0             ; x2, saturating at $ffff (#550: the skip
        rol     $f1             ;   vanilla's weakness double used, which
        bcc     done            ;   left 32,768 and up undoubled, made a
        lda     #$ff            ;   harder hit on a broken body land for
        sta     $f0             ;   less under Limit Break's cap)
        sta     $f1
done:   rtl
broke:  trb     OT6_HITBRK      ; judged: the next hit lands on a broken body
        rtl
.endproc

; [ #542: the breaking-hit mask (OT6_HITBRK, ot6_memory.inc) ]

; Ot6HitBit: y = a monster's entity offset ($08-$12) -> a = its slot's bit.
; a8, either index width; clears b (clr_a); preserves x/y.
.proc Ot6HitBit
        .a8
        phx
        clr_a                   ; b = 0, so the 16-bit tax below is clean
        tya
        sec
        sbc     #$08
        lsr                     ; monster slot 0-5
        tax
        lda     f:Ot6HitBitTbl,x
        plx
        rts
.endproc

Ot6HitBitTbl:
        .byte   $01,$02,$04,$08,$10,$20

; Ot6HitBroke: the take that just emptied y's last shield marks it, so the
; damage tail judges that hit shielded.  a8, either index width; preserves
; x/y; clobbers a (b = 0).
.proc Ot6HitBroke
        .a8
        jsr     Ot6FuseCancel   ; #561: a break cancels the body's lit fuse
                                ;   (ot6_fuse.asm; every break passes here)
        jsr     Ot6ArmGives     ; #561: Inferno's arm takes shields with it
        jsr     Ot6HitBit
        tsb     OT6_HITBRK
        rts
.endproc

; ------------------------------------------------------------------------------

; [ a broken arm takes shields off the body it belongs to (#561) ]

; Breaking Rough or Striker takes OT6_ARM_TAKES shields from Inferno, with
; "Inferno's arm gives way!" (bosses-wor.md block 24).  Asked at the one leaf
; every break passes, so it comes once a break by any route: a Broken arm
; cannot be broken again until it recovers, or falls and comes back with a
; fresh gauge, so no arm pays twice for one break and no state is kept.  An
; arm felled with shields left is broken by the blow (Ot6ArmFell), so a fall
; pays as a break does, and one broken first and felled after pays once.  The
; shields go through Ot6TakeShields: the last one breaks the body by the
; normal rules, and it stops at zero.  Nothing is taken, and nothing said,
; where there is nothing to take: a body absent, fallen, already Broken.
OT6_ARM_TAKES   = 2             ; by lab
OT6_MSG_ARM     = $4c           ; "Inferno's arm gives way!"
OT6_HITBRK_ARM  = $80           ; OT6_HITBRK above its six slot bits: an arm
                                ;   gave way in this attack (Ot6ActionEnd
                                ;   clears the byte)

; [ the body's gauge is shown with the hit on its arm ]
; jsr from Ot6EvApply.  y = the slot offset (0, 2..10) of a monster the hit
; shown broke or killed.  If it is an arm and its body's gauge is held
; (something was taken from it this action), the held gauge takes the live
; state, and a body the arm broke banks its flash, as Ot6ShowFlush would at
; the script's end.  Display only.  a8/i16, db=$7e.  preserves x/y; clobbers
; a (b = 0).
.proc Ot6ArmShown
        .a8
        .i16
        phx
        phy
        ldx     #$0000
@row:   longa
        lda     f:Ot6ArmTbl,x
        cmp     #$ffff
        beq     @out
        cmp     OT6_SPECIES,y
        beq     @arm
        txa
        clc
        adc     #$0005
        tax
        bra     @row
@arm:   lda     f:Ot6ArmTbl+2,x
        ldy     #$0000
@find:  cmp     OT6_SPECIES,y
        beq     @body
        iny2
        cpy     #$000c
        bcc     @find
        bra     @out
@body:  tya
        lsr
        tax
        shorta0
        lda     f:Ot6HitBitTbl,x
        and     OT6_HOLD
        beq     @out            ; nothing taken from it: its line is live
        lda     OT6_SHOWN,y
        and     #$c0
        bne     @out            ; shown Broken or killed already
        lda     OT6_BROKEN_TICKS+8,y
        beq     @count
        lda     #$ff
        sta     OT6_BRKTICK,y   ; the flash, with the arm's
        lda     #$80
        bra     @put
@count: lda     OT6_SHIELD_CUR+8,y
@put:   sta     OT6_SHOWN,y
@out:   shorta0
        ply
        plx
        rts
.endproc

; [ the arm's line comes up: the body's gauge is shown by then ]
; jsr from Ot6MsgShown_ext, every attack message.  A fall with no damage
; numeral of its own (slain, stone), or two arms at once, has no hit to ride
; (Ot6ArmShown above): its loss shows with the line.  a8, db=$7e, $76 = the
; script command, as GetAttackMsgPtr reads it.  preserves x/y/b; clobbers a.
.proc Ot6ArmMsg
        .a8
        php
        longi
        phy
        xba
        pha
        ldy     #$0001
        lda     ($76),y
        cmp     #OT6_MSG_ARM
        bne     @out
        ldy     #$0000
@slot:  jsr     Ot6ArmShown     ; (only an arm's slot does anything)
        iny2
        cpy     #$000c
        bcc     @slot
@out:   pla
        xba
        ply
        plp
        rts
.endproc

; [ the blow that fells an arm breaks it ]
; jsl from ExecAttack once an attack's damage and statuses are in and before
; its message is read, so "Inferno's arm gives way!" closes the same attack.
; An arm of Ot6ArmTbl that stood when the attack began and is now at 0 HP,
; wounded or stone, not Broken, loses all its shields by Ot6TakeShields: a break like any other, which the arm's return
; renews (Ot6Arrive).  a8, db=$7e, any index width.  preserves a/x/y and p.
.proc Ot6ArmFell
        .a8
        php
        longi
        pha
        phx
        phy
        ldx     #$0000
@row:   longa
        lda     f:Ot6ArmTbl,x
        cmp     #$ffff
        beq     @out
        ldy     #$0008
@slot:  cmp     OT6_SPECIES-8,y
        beq     @arm
        iny2
        cpy     #$0014
        bcc     @slot
@next:  longa
        txa
        clc
        adc     #$0005
        tax
        bra     @row
@arm:   lda     $3bf4,y
        shorta                  ; (plain sep: z is the load's)
        beq     @down
        lda     $3ee4,y         ; slain outright (its HP goes to 0 only as it
        and     #$c0            ;   dies: CYAN's Scimitar) or stone
        beq     @next           ; it stands
@down:  lda     $3aa0,y
        lsr
        bcc     @next           ; not on the field
        lda     $3019,y
        and     $3a75
        beq     @next           ; down before this attack: an arm between its
                                ;   fall and its return is wounded with a
                                ;   fresh gauge, and has paid
        lda     OT6_BROKEN_TICKS,y
        bne     @next           ; Broken before it fell: paid
        lda     #$3f
        jsr     Ot6TakeShields  ; (a gauge at 0 gives nothing)
        jsr     Ot6HitUnbroke
        bra     @next
@out:   shorta
        lda     #OT6_HITBRK_ARM ; an arm gave way in this attack: its line is
        trb     OT6_HITBRK      ;   the one shown, over a weakness another
        beq     @none           ;   target of the same attack taught
        lda     $3401           ; but a steal's line ($01-$03: a Mug's or a
        dec     a               ;   Capture's hit, TargetEffect_52) comes
        cmp     #$03            ;   first, in a message of its own (#593)
@stealmsg:                      ; (mutant_rom.py's seam: the bcs)
        bcs     @armline
        inc     a
        xba
        lda     #$02            ; battle script command $02 (show battle
        jsr     Ot6QueueScript  ;   message), as the caller queues the arm's
@armline:
        lda     #OT6_MSG_ARM
        sta     $3401
@none:
        ply
        plx
        pla
        plp
        rtl
.endproc

; [ add a battle script command to the queue ]
; _c2629e's, for bank $F0: A (16 bits) = the command and its argument, $3a2a's
; word beside it.  a8, db=$7e, any index width.  preserves a/x/y and p.
.proc Ot6QueueScript
        php
        longai
        pha
        phx
        shorti
        sta     $3a28
        ldx     $3a72
        sta     $2d6e,x
        lda     $3a2a
        sta     $2d70,x
        inx
        inx
        inx
        inx
        stx     $3a72
        longi
        plx
        pla
        plp
        rts
.endproc

; arm species, body species, shields; $ffff ends it
Ot6ArmTbl:
        .word   $0142, $010c    ; striker, inferno
        .byte   OT6_ARM_TAKES
        .word   $0141, $010c    ; rough, inferno
        .byte   OT6_ARM_TAKES
        .word   $ffff

; y = the monster just Broken (entity offset).  a8, either index width,
; db=$7e.  preserves x/y; clobbers a (b too).
.proc Ot6ArmGives
        .a8
        phx
        phy
        php
        longi
        ldx     #$0000
@row:   longa
        lda     f:Ot6ArmTbl,x
        cmp     #$ffff
        beq     @out
        cmp     OT6_SPECIES-8,y
        beq     @arm
        txa
        clc
        adc     #$0005
        tax
        bra     @row
@arm:   lda     f:Ot6ArmTbl+2,x
        ldy     #$0008
@find:  cmp     OT6_SPECIES-8,y
        beq     @body
        iny2
        cpy     #$0014
        bcc     @find
        bra     @out
@body:  lda     $3bf4,y
        beq     @out            ; its HP is gone
        shorta
        lda     $3aa0,y
        lsr
        bcc     @out            ; not on the field
        lda     $3ee4,y
        and     #$c0
        bne     @out            ; wounded or petrified
        lda     OT6_BROKEN_TICKS,y
        bne     @out            ; Broken already
        lda     OT6_SHIELD_CUR,y
        beq     @out            ; no gauge
        lda     f:Ot6ArmTbl+4,x
        jsr     Ot6TakeShields
        jsr     Ot6HitUnbroke   ; no hit rode it: a later one in this action
                                ;   finds the body Broken
        lda     #OT6_HITBRK_ARM
        tsb     OT6_HITBRK      ; its line, at the attack's end (Ot6ArmFell)
@out:   plp
        ply
        plx
        rts
.endproc

; Ot6HitUnbroke: a take that is no hit (OT6's Break, Filch) has no damage to
; judge, so its mark goes at once.  Same contract.
.proc Ot6HitUnbroke
        .a8
        jsr     Ot6HitBit
        trb     OT6_HITBRK
        rts
.endproc

; ------------------------------------------------------------------------------

; [ shielded resistance: damage attenuates while shields hold ]

; while a monster has shields remaining and is not broken, every damaging
; hit it takes is multiplied by Ot6ShieldedMulW/16. one global knob, no
; per-species column. the resulting ordering is the design:
;   off-weakness hit        x0.5        (reads as wasted)
;   element-weak hit        ~x1         (vanilla weak x2, then x0.5;
;                                        the chip is the real payoff)
;   broken                  x2+         (Ot6BrokenDmg, shields down)
; gates, all by construction:
;   - OT6_SHIELD_CUR nonzero = shields up and not broken. shieldless species
;     (authored 0 rows: whelk shell, tritoch, formula 0s) and broken
;     monsters both sit at 0 and pass through untouched; shields==0
;     means no shield system rather than "attenuate"
;   - the breaking hit is attenuated too (#542): both chip procs run
;     before this tail, so OT6_SHIELD_CUR already reads 0, but the take
;     that emptied it marked the slot in OT6_HITBRK (Ot6HitBroke), and a
;     marked hit landed on a shielded body; Ot6BrokenDmg withholds its
;     double and clears the mark
;   - resolved heals pass through (the $f2 bit-0 discipline, same as
;     the chip gates and the broken double: absorbs and undead drain
;     reversals must never shrink)
; called from Ot6HitJoin between the class chip and the broken double.
; a8/i16 (the join pinned i16), y = target, $f0 = 16-bit damage,
; db = $7e. preserves x/y; the 24-bit shift-add reuses the OT6_SCR
; battle scratch (Ot6ClassChip's use of it this hit is already dead).

Ot6ShieldedMulW:
        .word   $0008           ; damage x 8/16 (0.5x) while shielded;
                                ;   $10 = identity (vanilla arithmetic).
                                ;   makes the damage-per-BP ladder a clean
                                ;   doubling (broken:weak:unweak = 4:2:1).
                                ;   a formula species with no class row
                                ;   (@formula clears OT6_BP_CLASS) chips
                                ;   nothing off fight/tools regardless of
                                ;   this constant; that is Ot6ShieldTbl
                                ;   authoring, not a damage dial.

.proc Ot6ShieldedDmg
        .a8
        .i16
        tya                     ; entity offset, width-neutral test
        cmp     #$08
        bcc     done            ; characters carry no shields
        lda     OT6_SHIELD_CUR,y
        bne     @held           ; shields up: attenuate
        jsr     Ot6HitBit       ; 0: broken or shieldless, unless this very
        and     OT6_HITBRK      ;   hit took the last one (#542): it landed
        beq     done            ;   on a shielded body
@held:  lda     $f2             ; resolved heal bit only (chip-gate rule)
        lsr
        bcs     done
        lda     f:Ot6ShieldedMulW
        cmp     #$10
        beq     done            ; identity: vanilla arithmetic
        phx
        longa
        lda     $f0             ; 16-bit damage
        sta     OT6_SCR_SLOT2   ; multiplicand
        lda     f:Ot6ShieldedMulW
        and     #$00ff
        xba
        sta     OT6_SCR_BIT     ; mult << 8: msb-first bit walker
        clr_a
        sta     OT6_SCR_COLS    ; product bits 16-23
        ot6_mul16ths            ; the clamp bites here: a mult past $10 can
                                ;   carry 16-bit damage out of 16 bits
        sta     $f0
        shorta0
        plx
done:   rts
.endproc

; ------------------------------------------------------------------------------

; [ note the executing attack's weapon class, at load time ]

; three loaders cover every damage path, and each always stores, using zero
; for the classless, so a stale class cannot leak between attacks:
;   Ot6SkillClass   LoadMagicProp: every spell-record attack (magic,
;                   skills, lores, dances, espers, enemy attacks, the
;                   $ee "battle" record that fronts fight/steal/jump,
;                   and the dot-tick pseudo-attacks)
;   Ot6WeaponClass  _magicpunch: fight/capture/jump weapon swings, per
;                   hand per swing (the weapon sets Fight's class)
;   Ot6ItemClass    CalcItemEffect: items, tools, thrown weapons
; the chip itself reads OT6_ATKCLASS per target in Ot6ClassChip.

; a = ability id (preserved). caller a8; index width varies, so pin it.

.proc Ot6SkillClass
        .a8
        php
        longi
        .i16
        phx
        pha                     ; the ability id, for the scan compares
        ldx     #$0000
@scan:  lda     f:Ot6SkillClassTbl,x
        cmp     #$ff
        beq     @miss           ; end of table: classless ability
        cmp     $01,s
        beq     @hit
        inx
        inx
        bra     @scan
@hit:   lda     f:Ot6SkillClassTbl+1,x
        bra     @store
@miss:  lda     #$00
@store: sta     f:$7e0000+OT6_ATKCLASS
        jsr     Ot6RuneNoSwing  ; #563: no weapon swing, no rune on it
        pla
        plx
        plp
        rtl
.endproc

; [ x = attacker entity offset (+1 for a left-hand swing), a free ]

; called right after _magicpunch banks the hand's weapon element, so
; $3ca8,x is the swinging hand's item id. monsters keep a graphics code
; there (MonsterProp+26) rather than an item, so their swings carry no class.
; (a raging gau's hands hold the rage monster's graphics code, SetRage, which
; through v0.50 read here as whatever item that code numbered; since #566
; his own body is OT6_CLS_FANG (Blunt, #581), raging or bare-handed.)

.proc Ot6WeaponClass
        .a8
        php
        longi
        .i16
        txa                     ; entity+hand: chars $00-$07, else monster
        cmp     #$08
        bcs     @none
        lda     $3ca8,x         ; the swinging hand's item id
        phx
        pha                     ; [1,s] the item, [2,s] x
        longa
        txa
        and     #$0006
        tax                     ; the character, either hand
        shorta0
        lda     $3ed8,x
        cmp     #CHAR::GAU
        bne     @item
        lda     $3ef9,x         ; #566: Gau's own body is his fangs -- a
        lsr                     ;   raging Gau (status 4 bit 0: his hands
        bcs     @fang           ;   hold the rage's graphics code, SetRage),
        lda     $01,s           ;   or his empty hand
        cmp     #$ff
        bne     @item
@fang:  pla
        plx
        lda     #OT6_CLS_FANG
        bra     @store
@item:  pla
        longa
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6WeapClassTbl,x
        plx
        bra     @store
@none:  lda     #$00
@store: sta     f:$7e0000+OT6_ATKCLASS
        jsr     Ot6TintSwing    ; #538: a Tinted ally's colour
        jsr     Ot6RuneSwing    ; #563: the rune on the swinger's blade
        plp
        rtl
.endproc

; [ a = item id (preserved, as is the entry carry: tools/throw flag) ]

.proc Ot6ItemClass
        .a8
        php
        longi
        .i16
        phx
        pha                     ; item id, restored for the caller
        longa
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6WeapClassTbl,x
        sta     f:$7e0000+OT6_ATKCLASS
        jsr     Ot6RuneNoSwing  ; #563: a thrown or used item is no swing
        pla
        plx
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ combined stop-or-broken turn gate ]

; replaces the stop status check in the pending-action gate;
; caller branches on nonzero to skip the turn
; a8/i16, x = entity

.proc Ot6Gate
        .a8
        .i16
        lda     $3ef8,x
        bit     #$10
        bne     done            ; stop status: skip turn (z clear)
        lda     OT6_BROKEN_TICKS,x         ; broken: skip turn (z clear if nonzero)
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ may this entity act right now? ]

; Ot6Gate above answers at queue time, which is the only place vanilla asks.
; Nothing between a queue entry and the turn re-checks anything: the action
; queue drains straight into ExecAction (battle_main.asm:150-159), the
; counterattack queue straight into ExecRetal (:103-112), and only
; QuetzEffect ever purges an entry.  So execution time needs its own answer,
; at two sites:
;   * ExecAction, Ot6BrokenTurn below (#291): a turn queued before the break
;     is consumed without running.
;   * CheckRetal (battle_main.asm, below the died-branch), this proc: a
;     Broken monster creates no counterattack, matching the ruling that a
;     Broken enemy loses its counters along with its turns.
;
; Characters can never trip either.  Ot6Chip refuses entity < $08 and
; InitBattle's $3a20-$3ed3 clear zeroes the character rows of
; OT6_BROKEN_TICKS, so their byte is always $00.
;
; a8 is required: under a 16-bit accumulator `lda OT6_BROKEN_TICKS,x` would
; pull the word $3e88/$3e89, broken ticks together with the revealed-element
; mask, and any revealed weakness would read as "broken".  This proc cannot
; php/plp its way out of caring, because plp would restore the very carry
; it exists to return.  The call site (CheckRetal) opens 8-bit
; (`stz $b8 / stz $b9`, battle_main.asm:12737-12738).
;
; x = entity.  clobbers a; preserves x/y.
; out: carry set = may act (present and not broken); carry clear = skip.

;
; The exception (#314, widened by #329): a Broken monster whose counter
; script holds a STORY command is still admitted (Ot6RetalStory below), and
; while it is Broken only the story blocks of that script run, with their
; attacks taken out (Ot6AISkip, at NextAICmd).  VARGAS's finish is such a
; block -- `if_attack PUMMEL / battle_event $09 / kill_monsters ALL` -- and
; so is the airship Ultros's call for Chupon (`dlg $53 / restore_monsters /
; dlg $57 / set_monster_switch 1`, battle_ultros4).

.proc Ot6MayAct
        .a8
        lda     OT6_BROKEN_TICKS,x
        beq     present
        jsr     Ot6RetalStory   ; Broken: admitted only if this monster's
        bcc     done            ;   counter script holds a story command
present:
        lda     $3aa0,x
        lsr                     ; carry = $3aa0.0, the presence bit
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ story on a counter plays while Broken; its attacks do not (#314, #329) ]

; "Story plays while Broken; only the monster's attacks are held back"
; (owner, #329).  A Broken monster loses its counterattacks, but a counter
; block that carries a story beat still runs, minus its attacks.  What counts
; is the script's own commands, never the monster's id.  Every AI command is
; one of four kinds (ai_script.inc):
;   story:   change_battle ($f2), dlg ($f3), the monster entry/exit op ($f5:
;            restore/kill/show/hide, kill_monsters ALL, boss_death),
;            battle_event ($f7), and three of $fb's: end_battle ($02),
;            recruit_gau ($03), end_veldt ($09)
;   attack:  an attack id ($00-$ef), attack ($f0), set_target ($f1), cmd
;            ($f4), use/throw item ($f6)
;   scene:   the rest -- battle/monster variables ($f8) and switches ($f9),
;            the monster animations ($fa: flash, move, sfx, glow), and $fb's
;            timers, invincibility, targetability, fill_atb, set/clr status,
;            hide_piranha
;   control: conditions ($fc), wait ($fd), end_if ($fe), end ($ff)
; A block is the span vanilla's conditionmiss skips, from the command after
; an end_if (or the script's start) to the next end_if or end, and it is a
; STORY BLOCK if it holds a story command anywhere.  While a living monster
; is Broken, in its counter:
;   * a story block runs its story, scene and control commands, in order,
;     and skips each attack command, one at a time (so VARGAS's `battle_event
;     $08 / set_battle_switch 0, 1` sets the switch that stops it replaying,
;     the airship ULTROS's `dlg / restore_monsters / dlg / set_monster_switch
;     1` brings CHUPON in once, and PHUNBABA's `BabaBreath x2 / end_battle`
;     ends the fight without the breaths);
;   * any other block is skipped whole, as vanilla skips a Stopped monster's
;     counter commands: a counter that only attacks and counts (a rotation
;     variable, a "hit me N times" tally) waits for the break to end.
; Scene commands never make a block a story block on their own: a switch
; that a story block sets drives the scene, one that an attack block sets
; tracks the attacks.  (build/attempts/wt/story-while-broken/enum_story.py
; lists every block.)
;
; Three procs:
;   * Ot6RetalStory, from Ot6MayAct at CheckRetal: a Broken monster's counter
;     is queued only if its counter script holds a story command anywhere.
;     Every other Broken monster is refused exactly as before.
;   * Ot6AIBlockStory: is the current command's block a story block?
;   * Ot6AISkip, at NextAICmd: the rule above, three ways -- run the command,
;     skip it alone, or skip the rest of its block (conditionmiss).
; A dying monster is untouched: its counter already bypasses the gate
; (CheckRetal's $3a56 branch, battle_brokendeath), and Ot6AISkip leaves any
; monster at 0 HP or with wound/petrify to vanilla.  A Broken monster's TURN
; is not here: it takes no turn at all (Ot6Gate, Ot6BrokenTurn), so a story
; beat on its turn script waits for the break to end.

; x = offset into AIScript.  a8/i16.  out: a = the command's size in bytes
; (vanilla's own AICmdSizeTbl: 1 for an attack id, the table for $f0-$ff).
; preserves x/y.
.proc Ot6AIOpSize
        .a8
        .i16
        lda     f:AIScript,x
        cmp     #$f0
        bcs     tbl
        lda     #$01
        rts
tbl:    phx
        sbc     #$f0            ; carry set by the bcs
        longa
        and     #$000f
        tax
        shorta
        lda     f:AICmdSizeTbl,x
        plx
        rts
.endproc

; x = offset into AIScript of a command.  a8/i16.  out: carry set if that
; command is a story command (the list above).  preserves x/y.
.proc Ot6AIStoryOp
        .a8
        .i16
        lda     f:AIScript,x
        cmp     #$f2            ; change_battle
        beq     yes
        cmp     #$f3            ; dlg
        bne     :+
        jsr     Ot6FuseLine     ; #561: a fuse's announce is no story (a
        bcs     no              ;   counter that winds a fuse waits for the
        bra     yes             ;   break to end; ot6_fuse.asm)
:       cmp     #$f5            ; monster entry/exit, every op
        beq     yes
        cmp     #$f7            ; battle_event
        beq     yes
        cmp     #$fb
        bne     no
        lda     f:AIScript+1,x
        cmp     #$02            ; end_battle
        beq     yes
        cmp     #$03            ; recruit_gau
        beq     yes
        cmp     #$09            ; end_veldt
        beq     yes
no:     clc
        rts
yes:    sec
        rts
.endproc

; x = entity (either index width).  a8.  out: carry set if the entity's
; counter script ($3268,x, to its end_retal) holds a story command.
; preserves x/y.
.proc Ot6RetalStory
        .a8
        php
        longi
        .i16
        phx
        phy
        lda     $3269,x
        bmi     no              ; no counter script ($ffff)
        longa
        lda     $3268,x
        tax
        shorta
loop:   lda     f:AIScript,x
        cmp     #$ff
        beq     no              ; end_retal: no story in it
        jsr     Ot6AIStoryOp
        bcs     yes
        jsr     Ot6AIOpSize
fwd:    inx
        dec
        bne     fwd
        bra     loop
no:     ply
        plx
        plp
        clc
        rts
yes:    ply
        plx
        plp
        sec
        rts
.endproc

; from NextAICmd in a counter, the command already fetched and $f0 already
; stepped past it.  x = the monster (entity, either index width).  a8.
; out: carry set if the command's block holds a story command.  The block's
; start is not in hand (conditionmiss only ever looks forward), so this walks
; the counter script from its start ($3268,x) to the current command, noting
; where each block begins, then scans that block to its end_if/end.
; clobbers a/x; preserves y.
.proc Ot6AIBlockStory
        .a8
        php
        longi
        .i16
        phy
        longa
        lda     $3268,x         ; the counter script's start
        tax
        tay                     ; y = the start of the block being walked
        shorta
walk:   cpx     $f0
        bcs     scan            ; past the current command: y is its block
        lda     f:AIScript,x
        cmp     #$ff
        beq     no              ; (the script's end: cannot happen)
        cmp     #$fe
        bne     step
        inx                     ; end_if: the next block starts after it
        txy
        bra     walk
step:   jsr     Ot6AIOpSize
fwd:    inx
        dec
        bne     fwd
        bra     walk
scan:   tyx
next:   lda     f:AIScript,x
        cmp     #$fe
        bcs     no              ; end_if / end: no story in the block
        jsr     Ot6AIStoryOp
        bcs     yes
        jsr     Ot6AIOpSize
fwd2:   inx
        dec
        bne     fwd2
        bra     next
no:     ply
        plp
        clc
        rts
yes:    ply
        plp
        sec
        rts
.endproc

; NextAICmd's skip test, was `lda $f8 / beq / lda $3a2c / cmp #$fc / bcc
; conditionmiss`: vanilla's rule (in a counter whose monster is Stopped,
; Confused and so on, $f8 is set and every command below $fc skips to the
; end of its block) plus the Broken rule above.  a8/i8.  out, three ways:
;   carry clear            skip to the end of the block (conditionmiss)
;   carry set, overflow set    skip this command alone (NextAICmd)
;   carry set, overflow clear  run the command
; clobbers a/x (the caller reloads both).
.proc Ot6AISkip
        .a8
        .i8
        lda     $3a2c
        cmp     #$fc
        bcs     run             ; conditions, wait, end_if, end: never skipped
        lda     $f8
        bne     skip            ; vanilla's skip
        lda     $b1
        lsr
        bcc     run             ; not a counterattack
        ldx     $f6             ; the monster whose script this is
        lda     OT6_BROKEN_TICKS,x
        beq     run             ; not Broken
        lda     $3ee4,x
        bit     #$c0
        bne     run             ; wound/petrify: a dying monster's counter
        lda     $3bf4,x         ;   runs as it always has
        ora     $3bf5,x
        beq     run             ; 0 HP: likewise
        jsr     Ot6AIBlockStory ; Broken and alive: a block with no story
        bcc     skip            ;   command is skipped whole
        lda     $3a2c           ; a story block: its attacks are skipped
        cmp     #$f2            ;   one by one
        bcc     one             ; an attack id, attack ($f0), set_target ($f1)
        cmp     #$f4
        beq     one             ; cmd
        cmp     #$f6
        beq     one             ; use/throw item
run:    clv
        sec
        rtl
skip:   clc
        rtl
one:    sep     #$41            ; carry and overflow
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a Broken monster's queued turn is consumed, not run (#291) ]

; ExecAction's command-list read (battle_main.asm @0100, was `lda $32cc,x`).
; A monster queues its turn when its gauge fills: QueueAction writes the
; command-$1f placeholder into its command list and gaugefull adds it to the
; action queue, and the AI script only runs when that entry reaches
; ExecAction.  Everything already in the queue runs first, so a party action
; ahead of it can break the monster in between, and until this hook the
; Broken monster then ran its script and its attack anyway.
;
; So a Broken actor's whole command list is emptied here, RemoveAction's own
; unlink repeated to the end, and $ff is handed back.  ExecAction then takes
; the branch vanilla already takes for an action removed after it was queued
; (the `bmi @0183`): command $12 is CmdNoEffect, @01a6 finds no pending
; action, and @01b7 resets the gauge and ends the action.  That is the whole
; turn, consumed: no AI script, so none of its side effects, and no command.
; The same read serves the resume of a multi-command turn ($3406, :155), so
; an action already mid-execution when the monster breaks finishes -- its
; hits are already landing -- and the rest of that turn does not run.
;
; What this does not touch, on purpose:
;   * the landing of a Jump already in the air.  A jumping monster
;     (Dadaluma's `cmd JUMP`, ai_script.asm) runs its command $16 through
;     ExecAction twice: the first pass takes off (_00e4 sets its $3f2c bit
;     and queues the advance wait, and _c22188 sets Hide, $3ef9 bit 5), the
;     second lands (the bit is set, so Cmd_16 runs and clears Hide).  The
;     landing is the second half of an action that began before the break,
;     the same case as the rest of a multi-command turn above except that
;     consuming it would strand the monster Hidden -- untargetable until its
;     script jumps again.  So a Broken actor whose list head is command $16
;     with its $3f2c bit set is let through to land.  A take-off is consumed
;     like any turn.  (An airborne monster is untargetable, so only damage
;     that needs no target -- a status tick on a weakness -- could break one
;     mid-jump; the exemption makes that case safe rather than measured.)
;   * the counterattack queue.  A Broken monster queues no counter
;     (Ot6MayAct), and ExecRetal is also how an `if_self_dead` block runs, so
;     a dying Broken boss must reach it (battle_brokendeath).
;   * the queue-time gate (Ot6Gate): after this turn is consumed the gauge
;     refills and waits there until the break ends.
; Two earlier attempts at this (#85, August: removing the monster's action
; queue entry at the break, then skipping the queue add at gaugefull) were
; reverted when KEFKA at Narshe did not end on some timeline (ce0e687f).
; Both left the monster's command list standing with no ExecAction ever to
; consume it; why that stalled battle 57 was never measured.  This one runs
; vanilla's removed-action path end to end instead, and battle_kefka is the
; guard on battle 57.  Nor is the per-action cost the old worry it was: a
; jsl here adds a few dozen cycles per action, and the battle loop's
; measured headroom is thousands per frame (battle_trueknight's canary,
; #236).
;
; a8, either index width (entity offsets and list pointers are bytes, so the
; walk runs i8).  x = actor.  out: A = the command list pointer ($ff when
; Broken), N set from it for the caller's bmi.  preserves x/y.

.proc Ot6BrokenTurn
        .a8
        lda     OT6_BROKEN_TICKS,x
        bne     @purge
        txa                     ; width-neutral: a monster?
        cmp     #$08
        bcc     @read
        lda     $3ef8,x         ; a Stopped monster (#546): a turn it queued
        bit     #STATUS3::STOP  ;   before the Stop landed (a pin, Fenrir's)
        beq     @read           ;   is consumed as a Broken one's is, but
        lda     $32cc,x         ;   only a turn not yet begun: the list's
        bmi     @read           ;   head is command $1f, the AI script's
        phy                     ;   turn.  Commands its script has already
        php                     ;   queued (the rest of a turn the Stop
        shorti                  ;   landed in) are vanilla's: held while
        .i8                     ;   Stopped ($3aa0 bit 4/6 at @016d) and
        asl                     ;   run once the Stop ends
        tay
        lda     $3420,y         ; the head's command
        plp
        ply
        cmp     #$1f
        beq     @purge
@read:  lda     $32cc,x         ; neither: the vanilla read
        rtl
@purge: phy                     ; the caller's y, in the caller's width
        php
        shorti
        .i8
        lda     $32cc,x         ; head of the command list
        bmi     @empty
        asl
        tay
        lda     $3420,y         ; its command
        cmp     #$16
        bne     @next           ; not a Jump: consume the turn
        longa
        lda     $3018,x         ; this actor's mask
        and     $3f2c           ;   in the "jumped, waiting to land" set?
        shorta
        beq     @next           ; a take-off: consume it
        plp                     ; a landing (see the header): let it run
        ply
        lda     $32cc,x
        rtl
@next:  ldy     $32cc,x         ; head of the command list
        bmi     @empty
        lda     $3184,y         ; next pointer (the last entry points at
        cmp     $32cc,x         ;   itself)
        bne     :+
        lda     #$ff
:       sta     $32cc,x
        lda     #$ff
        sta     $3184,y         ; free the slot
        bra     @next
@empty: plp
        ply
        lda     #$ff            ; N set: "no valid command list"
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ tick the broken timer, restore shields on recovery ]

; called from DecCounters once per entity status-tick
; a8/i16, x = entity, a is free (caller reloads)

.proc Ot6Tick
        .a8
        .i16
        lda     OT6_BROKEN_TICKS,x
        beq     done
        dec     OT6_BROKEN_TICKS,x
        bne     done
        jsr     Ot6StillHold            ; #538: Still Life holds it once more
        bcs     done
        jsr     Ot6GaugeGrow            ; #561: a gauge that grows comes back larger
        lda     OT6_SHIELD_MAX,x         ; recovered: shields back to max
        sta     OT6_SHIELD_CUR,x         ; (revealed weaknesses stay revealed)
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ a gauge that grows: each break's recovery adds to the body's max ]

; #561 (docs/design/bosses-wor.md block 6, wt/v052-tg-wor2): the Storm Dragon's
; hook, borrowed from Octopath.  Its gauge opens at its row's count
; (Ot6ShieldTbl) and comes back from each break with Ot6GrowTbl's step more,
; to the row's cap; at the cap it stays.  The growth is made here, at the
; recovery and nowhere else: Ot6Tick's restore copies the max into the
; count on the next instruction, so the count the hud draws (Ot6ShownGauge
; reads OT6_SHIELD_CUR) is the new max from the frame the break ends.  A
; break held on by Still Life grows nothing until it really ends (Ot6StillHold
; returns first).  OT6_SHIELD_MAX is battle-only state, seeded at every
; Ot6SeedShields (a fresh battle, a Cmd_20 reload): nothing of it is saved.
; one row a species, 4 bytes: the species (word), the step, the cap; $ffff
; ends the table.  Every cap is under 64 (the gauge byte's bit 6 is the
; hud's dead flag, Ot6ShownGauge), and a max at or above the cap is left as
; it is (a gauge never shrinks here).
Ot6GrowTbl:
        .word   $014b           ; the storm dragon: 10, 12, 14
        .byte   2, 14
        .word   $ffff

; x = the body's entity offset.  a8, either index width (DecCounters runs
; Ot6Tick with 8-bit index registers: a first cut's `cpx #$0008`, assembled
; for 16, ran its high byte as a BRK and hung the battle at the Storm
; Dragon's first recovery, build/attempts/wt/v052-tg-wor2/dev/gen_wor_storm.log),
; db=$7e.  preserves x/y and the index width; clobbers a (b = 0).
.proc Ot6GaugeGrow
        .a8
        txa                     ; (either width: the offset's low byte)
        cmp     #$08
        bcc     @out            ; a character: no gauge
        php
        longi
        phx
        phy
        txy                     ; y = the body (the table walks in x)
        ldx     #$0000
@row:   longa
        lda     f:Ot6GrowTbl,x
        cmp     #$ffff
        beq     @none
        cmp     OT6_SPECIES-8,y
        beq     @grow
        inx
        inx
        inx
        inx
        bra     @row
@grow:  shorta0
        lda     OT6_SHIELD_MAX,y
        cmp     f:Ot6GrowTbl+3,x
        bcs     @none           ; at its cap: as it is
        clc
        adc     f:Ot6GrowTbl+2,x
        cmp     f:Ot6GrowTbl+3,x
        bcc     @put
        lda     f:Ot6GrowTbl+3,x ; no step past the cap
@put:   sta     OT6_SHIELD_MAX,y
@none:  shorta0
        ply
        plx
        plp
@out:   rts
.endproc
