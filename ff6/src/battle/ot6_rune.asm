; ------------------------------------------------------------------------------
; Celes's kit: the rune on her blade, and the Rune Knight's list (#563)
;
; Design and the owner's rulings: docs/design/kits.md, "Celes".
;
; The rune.  A character's blade can hold an element for the rest of the
; battle (OT6_RUNE, per character).  Two things arm it, through one leaf
; (Ot6RuneArm: a character, an element):
;   * a Runic absorb of a spell that carries an element (Ot6RuneAbsorb, from
;     Ot6RunicBP, where the absorb is certain), an enemy's spell or an ally's
;     (vanilla's ally-spell quirk, kept), by CELES or a GOGO (#547);
;   * a blade row of the list below.
; The rune has a tier, 1 to 3: the place of the spell that armed it in its
; line (Ot6FoldTbl: Fire 2 is tier 2, Ice 3 tier 3, Bio tier 2; any other
; spell tier 1).  The tier buys damage, not shields: on a body the rune
; bites, the hit's weakness multiplier is x2, x3 or x4 (Ot6RuneWeakMul), and
; the chip stays one a hit.
; A later arming replaces it, element and tier together; a spell without an
; element leaves it.  Nothing
; clears it but the battle's end (InitBP): it stays through her fall and her
; return, and it is not the Runic stance's bit ($3e4c.2), which comes and
; goes with her turns.
;
; Its effect.  Her weapon's swings (_magicpunch: Fight and its boosted
; swings, either hand, a counter, Mug and Capture, Jump) carry the rune's
; element onto a target that is weak to it and neither absorbs, nulls nor
; halves it (Ot6RuneSwing notes the rune at the swing, Ot6RuneTarget judges
; each target); from there vanilla's weak branch doubles the hit and
; Ot6Chip takes the shield and reveals the weakness.  On any other target
; the rune does nothing (owner, 2026-11-23: "hurting more than helping is no
; good"), which is where it differs from Relm's Tint, a colour the player
; picked that lands on a body that drinks it.  The weapon's own element and
; a Tint still apply as before, OR'd.
;
; The list.  Anyone holding the Runic command (CELES; a GOGO who picked it)
; opens a Tools-shell list behind it, the twin of Locke's behind Steal and
; Relm's behind Sketch (mode w7e6168 = 7):
;   Runic        the stance, as it always was (free; a boost buys turns; at
;                three points RunicBlade, ot6_runicblade.asm)
;   (sword)Elem  one row per element the caster can cast in this battle (a
;                spell of it in the battle Magic list: her own, and what her
;                worn esper lends), priced at the cheapest such spell: her
;                turn arms her blade with it and swings it once, an ordinary
;                unboosted Fight at the body the player picks (#582; owner,
;                2026-12-06: "one swing sounds right to me").  A boost climbs the element's
;                spell line as it does in the Magic list (Fire Blade, Fire 2
;                Blade, Fire 3 Blade; Poison to Bio), at the tier's own MP;
;                an element with no line takes none.
;   (sword)Break the divine, Break Blade, at a full boost, 99 MP: her Break
;                spell on the blade: for three of her turns every hit of her
;                weapon takes one shield, whatever the body's keys, the cast's
;                own swing too (#582); the elemental rune waits and returns
;                after.  (Vanilla's sword
;                of the same name stays as it is; owner, 2026-11-23: "don't
;                worry about the name clash".)
; Command $0b's queued attack byte is free (FixPlayerAttack has no $0b arm
; and $0b is not in CmdWithAttackTbl), so each row queues its own id and
; Cmd_0b's head dispatches on it (Ot6RuneExec).  An engine-chosen Runic
; (Muddle, Charm, the Colosseum: RandCharAction) queues $00, which is no
; row's id: the plain stance, never a blade and never the divine.
; ------------------------------------------------------------------------------

.segment "ot6_code"

OT6_RUNE_RUNIC  = $d0           ; the Runic row: the stance
OT6_RUNE_BLADE  = $d1           ; $d1-$d8: a blade row, element bit (id - $d1)
OT6_RUNE_BREAK  = $d9           ; Break Blade, the divine
OT6_RUNE_LAST   = $d9
OT6_RUNE_TIERED = $c8           ; $c8-$cf: a boosted blade row's name and
                                ;   banner, $c8 + line * 2 + (tier - 2); never
                                ;   queued (Ot6RuneExec names the banner so)
OT6_RUNE_IDS    = OT6_RUNE_LAST - OT6_RUNE_TIERED + 1
OT6_RUNE_LINES  = 4             ; fire, ice, bolt, poison: Ot6FoldTbl's first
                                ;   rows, in element bit order

OT6_BREAK_TURNS = 3             ; Break Blade lasts three of her turns
OT6_BREAK_MP    = 99
OT6_BREAK_BOOST = 3             ; the divine's one gate: a full boost

; Break Blade is learned on the Floating Continent, where CELES turns her
; sword on Kefka: switch $0266.  Vanilla sets it at the scene's start only
; when she was in the party there (event_main.asm, _cadd1e), and the scene
; reads it to stage her entrance; OT6 sets it again where the two branches
; join (_cadda2), so a party that left her on the airship has the row from
; the same scene, through the escape.  Nothing clears it.  Switch $01CC,
; which the scene also sets on both branches, is no grant: it is the
; map-music lock, set and cleared all game (the airship's gauntlet runs
; under it, before the scene).  The World of Ruin's first scene, her waking
; on the island (switch $00A4, set once), grants it too: a World of Ruin save
; from a build that set $0266 on one branch only.  No save can be made
; between the scene and the island, so a save past the beat has the row
; whatever build wrote it, as the other story-learned rows do (ot6_thief.asm).
OT6_STAB_SW     = $1e80 + ($0266 >> 3)
OT6_STAB_BIT    = 1 << ($0266 & 7)
OT6_RUIN_SW     = $1e80 + ($00a4 >> 3)
OT6_RUIN_BIT    = 1 << ($00a4 & 7)

; element bit index -> the bit
Ot6RuneBitTbl:
        .byte   $01, $02, $04, $08, $10, $20, $40, $80

; the list's names, twelve cells each, $c8-$d9 (and two the field page
; alone reads, below), in AttackName's encoding,
; for the battle list and the field page alike.  A blade row is the item
; lists' sword icon ($d9) and its element, or its line's spell when a boost
; climbs it: a sword before a name is how the game already writes a blade.
; The banner spells it out (Ot6RuneBanner).  Break Blade is spelled out here
; too: "Break" alone is the spell in her Magic list.
OT6_RUNE_NAMELEN = 12
Ot6RuneName:
        .byte   $d9, $85, $a2, $ab, $9e, $ff, $b6, $ff, $ff, $ff, $ff, $ff ; (sword)Fire 2
        .byte   $d9, $85, $a2, $ab, $9e, $ff, $b7, $ff, $ff, $ff, $ff, $ff ; (sword)Fire 3
        .byte   $d9, $88, $9c, $9e, $ff, $b6, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Ice 2
        .byte   $d9, $88, $9c, $9e, $ff, $b7, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Ice 3
        .byte   $d9, $81, $a8, $a5, $ad, $ff, $b6, $ff, $ff, $ff, $ff, $ff ; (sword)Bolt 2
        .byte   $d9, $81, $a8, $a5, $ad, $ff, $b7, $ff, $ff, $ff, $ff, $ff ; (sword)Bolt 3
        .byte   $d9, $81, $a2, $a8, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Bio
        .byte   $d9, $81, $a2, $a8, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Bio
        .byte   $91, $ae, $a7, $a2, $9c, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; Runic
        .byte   $d9, $85, $a2, $ab, $9e, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Fire
        .byte   $d9, $88, $9c, $9e, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Ice
        .byte   $d9, $81, $a8, $a5, $ad, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Bolt
        .byte   $d9, $8f, $a8, $a2, $ac, $a8, $a7, $ff, $ff, $ff, $ff, $ff ; (sword)Poison
        .byte   $d9, $96, $a2, $a7, $9d, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Wind
        .byte   $d9, $8f, $9e, $9a, $ab, $a5, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Pearl
        .byte   $d9, $84, $9a, $ab, $ad, $a1, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Earth
        .byte   $d9, $96, $9a, $ad, $9e, $ab, $ff, $ff, $ff, $ff, $ff, $ff ; (sword)Water
        .byte   $d9, $81, $ab, $9e, $9a, $a4, $ff, $81, $a5, $9a, $9d, $9e ; (sword)Break Blade
; two more for the field page (ot6_runepage.asm), whose row is its help line:
; row 10, Break Blade not learned yet, draws the locked marker instead; row
; 11 is Runic once its 3-BP bounce is learned (OT6_RPAGE_BOUNCE)
        .byte   $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; (the locked row's: not drawn)
        .byte   $91, $ae, $a7, $a2, $9c, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; Runic

; the battle banner's names, 13 letters, $c8-$d9 (Runic's is never shown)
OT6_RUNE_BANLEN = 13
Ot6RuneBanner:
        .byte   $85, $a2, $ab, $9e, $fe, $b6, $fe, $81, $a5, $9a, $9d, $9e, $ff ; Fire 2 Blade
        .byte   $85, $a2, $ab, $9e, $fe, $b7, $fe, $81, $a5, $9a, $9d, $9e, $ff ; Fire 3 Blade
        .byte   $88, $9c, $9e, $fe, $b6, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Ice 2 Blade
        .byte   $88, $9c, $9e, $fe, $b7, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Ice 3 Blade
        .byte   $81, $a8, $a5, $ad, $fe, $b6, $fe, $81, $a5, $9a, $9d, $9e, $ff ; Bolt 2 Blade
        .byte   $81, $a8, $a5, $ad, $fe, $b7, $fe, $81, $a5, $9a, $9d, $9e, $ff ; Bolt 3 Blade
        .byte   $81, $a2, $a8, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff, $ff ; Bio Blade
        .byte   $81, $a2, $a8, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff, $ff ; Bio Blade
        .byte   $91, $ae, $a7, $a2, $9c, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff ; Runic
        .byte   $85, $a2, $ab, $9e, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff ; Fire Blade
        .byte   $88, $9c, $9e, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff, $ff ; Ice Blade
        .byte   $81, $a8, $a5, $ad, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff ; Bolt Blade
        .byte   $8f, $a8, $a2, $ac, $a8, $a7, $fe, $81, $a5, $9a, $9d, $9e, $ff ; Poison Blade
        .byte   $96, $a2, $a7, $9d, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff, $ff ; Wind Blade
        .byte   $8f, $9e, $9a, $ab, $a5, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Pearl Blade
        .byte   $84, $9a, $ab, $ad, $a1, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Earth Blade
        .byte   $96, $9a, $ad, $9e, $ab, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Water Blade
        .byte   $81, $ab, $9e, $9a, $a4, $fe, $81, $a5, $9a, $9d, $9e, $ff, $ff ; Break Blade

; The swing's colours (btlgfx InitWeaponAnim, Ot6SwingPal_ext): AttackPal
; ids for the weapon's sprite and for the hit drawn on the target, by
; element bit, then Break Blade's.  Fire, ice, bolt and pearl are the pairs
; vanilla gives the Flame Sabre, the Blizzard, the ThunderBlade and the
; Illumina (weapon_anim_prop.dat); the rest are the nearest existing
; palettes, so no palette data is added.
Ot6SwingPalTbl:
        .byte   $29             ; fire: the Flame Sabre's red
        .byte   $22             ; ice: the Blizzard's blue
        .byte   $20             ; bolt: the ThunderBlade's gold
        .byte   $1c             ; poison: steel with a green edge
        .byte   $1d             ; wind: teal
        .byte   $2a             ; pearl: the Illumina's white
        .byte   $21             ; earth: brown
        .byte   $1f             ; water: deep blue
        .byte   $2d             ; Break Blade: violet
Ot6SwingHitPalTbl:
        .byte   $34             ; fire: orange
        .byte   $32             ; ice: pale blue
        .byte   $37             ; bolt: yellow
        .byte   $31             ; poison: green
        .byte   $30             ; wind: pale green
        .byte   $32             ; pearl: the Illumina's
        .byte   $36             ; earth: white
        .byte   $33             ; water: blue
        .byte   $35             ; Break Blade: violet

; ------------------------------------------------------------------------------

; [ arm a character's blade with an element, at a tier ]
; The one place a rune is set: a Runic absorb (Ot6RuneAbsorb), a blade row
; (Ot6RuneExec), and any later source.  in: A = the element bits, B = the
; tier (1-3), Y = the character's entity offset (0/2/4/6).  a8, either index
; width, db=$7e.  Preserves X and Y; clobbers A and B.
.proc Ot6RuneArm
        .a8
        sta     OT6_RUNE,y
        xba
        sta     OT6_RUNETIER,y
        rtl
.endproc

; [ a spell's tier: its place in its line ]
; Ot6FoldTbl's rows are [head, one boost, two boosts]: the second column is
; tier 2 (Fire 2, Ice 2, Bolt 2, Bio), the third tier 3 (Fire 3, Ice 3, Bolt
; 3; poison's repeats Bio, already 2), anything else tier 1.
; in: A = spell id.  out: A = 1-3.  a8, either index width.  Preserves X, Y.
.proc Ot6RuneTierOf
        .a8
        cmp     f:Ot6FoldTbl+1
        beq     @two
        cmp     f:Ot6FoldTbl+4
        beq     @two
        cmp     f:Ot6FoldTbl+7
        beq     @two
        cmp     f:Ot6FoldTbl+10
        beq     @two
        cmp     f:Ot6FoldTbl+2
        beq     @three
        cmp     f:Ot6FoldTbl+5
        beq     @three
        cmp     f:Ot6FoldTbl+8
        beq     @three
        lda     #$01
        rts
@two:   lda     #$02
        rts
@three: lda     #$03
        rts
.endproc

; [ a Runic absorb arms the blade with the spell's element ]
; jsr from Ot6RunicBP, past its gates: the absorb has happened, and it was
; the Runic command's stance (not a raging monster's "enemy runic").  $11a1
; is still the absorbed spell's element byte (RunicEffect rewrites the
; attack into the MP restore only after its entity loop) and $b6 the spell
; (Ot6BladeAbsorb reads it there too), whose place in its line is the
; rune's tier: Fire 3 absorbed is a tier-3 fire rune, a spell in no line
; tier 1.  A spell with no element leaves the rune; one with several is
; kept whole, and each element is judged on its own at the swing (none of
; the 20 elemental spells Runic can absorb carries two).  The Runic command
; is CELES's, and a GOGO's who picked it (#547).
; a8, either index width, db=$7e; y = the absorber.  Preserves X and Y.
.proc Ot6RuneAbsorb
        .a8
        lda     $11a1
        beq     @out
        lda     $3ed8,y         ; character id
        cmp     #OT6_CHAR_CELES
        beq     @arm
        cmp     #OT6_CHAR_GOGO
        bne     @out
@arm:   lda     $b6
        jsr     Ot6RuneTierOf
        xba
        lda     $11a1
        jsl     Ot6RuneArm
@out:   rts
.endproc

; ------------------------------------------------------------------------------

; [ no weapon swing: the rune and Break Blade ride nothing ]
; jsr from Ot6SkillClass and Ot6ItemClass, which with Ot6WeaponClass cover
; every damage path: a spell, a skill, an item, a tool or a thrown weapon
; carries no rune.  a8.  Preserves A, X, Y and the carry.
.proc Ot6RuneNoSwing
        .a8
        pha
        lda     #$00
        sta     f:$7e0000+OT6_RUNESWING
        sta     f:$7e0000+OT6_RUNEADD
        sta     f:$7e0000+OT6_BLADESWING
        pla
        rts
.endproc

; [ a weapon swing: what the swinging character's blade holds ]
; jsr from Ot6WeaponClass, after the hand's element is in $11a1 and a Tint
; is OR'd in.  OT6_RUNESWING = the rune's elements, OT6_RUNEADD those of
; them the swing does not already carry (so Ot6TargetPre can take them off
; again), and OT6_BLADESWING's bits 4-5 the rune's tier; under Break Blade
; the rune waits and OT6_BLADESWING's bit 7 says every hit takes a shield.
; a8/i16, x = the attacker's entity offset plus the hand.  Preserves x, y.
.proc Ot6RuneSwing
        .a8
        .i16
        jsr     Ot6RuneNoSwing
        txa
        cmp     #$08
        bcs     @out            ; a monster's swing
        phx
        longa
        txa
        and     #$0006          ; the character, either hand
        tax
        sep     #$20
        .a8
        lda     f:$7e0000+OT6_BREAKBLADE,x
        beq     @rune
        lda     #$80
        sta     f:$7e0000+OT6_BLADESWING
        bra     @done
@rune:  lda     f:$7e0000+OT6_RUNE,x
        beq     @done
        sta     f:$7e0000+OT6_RUNESWING
        lda     f:$7e11a1
        eor     #$ff
        and     f:$7e0000+OT6_RUNE,x
        sta     f:$7e0000+OT6_RUNEADD
        lda     f:$7e0000+OT6_RUNETIER,x
        asl
        asl
        asl
        asl
        and     #$30
        sta     f:$7e0000+OT6_BLADESWING
@done:  plx
@out:   rts
.endproc

; [ which of these elements bite this body? ]
; The rune's whole rule: an element bites a monster that is weak to it
; (vanilla's weak byte, Ot6ElemAddTbl's rows merged in at load) and neither
; absorbs, nulls nor halves it, nor has it nulled by a ForceField.  One leaf
; for the hit (Ot6TargetPre) and for the swing's colour (Ot6SwingPal_ext).
; in: A = element bits, Y = the target's entity offset.  out: A = the bits
; that bite (Z set = none).  a8, either index width, db=$7e.  Preserves X
; and Y.
.proc Ot6RuneBites
        .a8
        pha
        tya
        cmp     #$08
        bcc     @none           ; a character: never
        lda     $3bcc,y         ; absorbed
        ora     $3bcd,y         ; nulled
        ora     $3be1,y         ; halved
        ora     $3ec8           ; nulled by a ForceField
        eor     #$ff
        and     $3be0,y         ; weak
        and     $01,s
        sta     $01,s
        pla
        rts
@none:  pla
        lda     #$00
        rts
.endproc

; [ CalcTargetDmg, each target: does the rune bite this body? ]
; jsl from CalcTargetDmg in place of its jsl Ot6SeraphHeal, which this ends
; in.  The rune's elements join the hit only on a body they bite
; (Ot6RuneBites): there the hit truly carries the element, vanilla's weak
; branch below runs, Ot6Chip chips, and Ot6RuneWeakMul multiplies by the
; rune's tier (OT6_BLADESWING bit 1 says the rune bit this target).  On any
; other body the rune adds nothing, so it never turns her Fight into
; something a body drinks.
; a8, either index width, db=$7e; x = the attacker, y = the target.
; Preserves x and y; clobbers A.
.proc Ot6TargetPre
        .a8
        lda     f:$7e0000+OT6_BLADESWING
        and     #$b0            ; this target's verdicts are not yet in
        sta     f:$7e0000+OT6_BLADESWING
        lda     f:$7e0000+OT6_RUNESWING
        beq     @out            ; no rune on this swing
        lda     f:$7e0000+OT6_RUNEADD
        eor     #$ff
        and     $11a1           ; the swing's own elements again (an earlier
        sta     $11a1           ;   target's verdict is not this one's)
        lda     f:$7e0000+OT6_RUNESWING
        jsr     Ot6RuneBites
        beq     @out
        ora     $11a1
        sta     $11a1
        lda     f:$7e0000+OT6_BLADESWING
        ora     #$02
        sta     f:$7e0000+OT6_BLADESWING
@out:   jml     Ot6SeraphHeal
.endproc

; [ the weakness multiplier of a hit the rune bit: x2, x3 or x4 by tier ]
; jsl from CalcTargetDmg's weak branch in place of its jsl Ot6WeakDouble
; (vanilla's x2, saturating), which a hit without a rune, or with a tier-1
; rune, still takes.  A tier-2 rune's hit is x3 and a tier-3 rune's x4: the
; tier buys damage, and the chip (Ot6Chip, just before) stays one a hit.
; a8 in and out; $f0 = the amount.  x/y kept.
.proc Ot6RuneWeakMul
        .a8
        lda     f:$7e0000+OT6_BLADESWING
        bit     #$02
        beq     @two            ; the rune did not bite this target
        and     #$30
        cmp     #$20
        bcc     @two            ; tier 1
        beq     @three
        jsl     Ot6WeakDouble   ; tier 3: x2, and x2 again
@two:   jml     Ot6WeakDouble
@three: php
        rep     #$20
        .a16
        lda     $f0
        asl
        bcs     @sat
        adc     $f0             ; x3 (carry clear)
        bcc     :+
@sat:   lda     #$ffff
:       sta     $f0
        plp
        .a8
        rtl
.endproc

; [ Ot6Chip took a shield from this target: Break Blade takes no second ]
; jsr from Ot6Chip at its decrement.  a8.  Preserves A, X and Y.
.proc Ot6RuneChipMark
        .a8
        pha
        lda     f:$7e0000+OT6_BLADESWING
        ora     #$01
        sta     f:$7e0000+OT6_BLADESWING
        pla
        rts
.endproc

; [ Break Blade: each hit of her weapon takes a shield, whatever the keys ]
; Bum Rush's kind of take (Ot6BumRushTake): one shield a landed hit, keyless.
; A body that keys the weapon's class loses its shield to the class chip
; instead (Ot6ClassChip, which also reveals the key), and one the hit's
; element already chipped (Ot6Chip, OT6_BLADESWING bit 0) loses no second,
; so a hit never takes two.  The gates are the class chip's: a monster, not
; Broken or shieldless (Ot6TakeShields), not wounded or petrified, not a
; resolved heal.
; jsr from Ot6HitJoin before Ot6ClassChip.  a8/i16, y = the target, db=$7e.
; Preserves x and y; clobbers A.
.proc Ot6BreakBladeTake
        .a8
        .i16
        lda     f:$7e0000+OT6_BLADESWING
        bpl     done            ; not a Break Blade swing
        lsr
        bcs     done            ; the element chip took this hit's shield
        tya
        cmp     #$08
        bcc     done            ; a character target: no shields
        lda     $3ee4,y
        bit     #$c0
        bne     done            ; wound/petrify: the hit was theater
        lda     $f2
        lsr
        bcs     done            ; a resolved heal
        lda     f:$7e0000+OT6_ATKCLASS
        beq     @take           ; (classless: nothing keys it)
        bmi     @take           ; (a null-break property: the class chips nothing)
        and     OT6_BP_CLASS,y
        bne     done            ; keyed: the class chip takes this hit's shield
@take:  lda     #$01
        jsr     Ot6TakeShields
done:   rts
.endproc

; [ Break Blade's turns: one spent as each of her actions ends ]
; jsr from Ot6ActionEnd's exit, beside Tint's counter.  The cast sets one
; more than OT6_BREAK_TURNS, since its own action's end counts one down, so
; the blade stands for the three turns of hers that follow, the span a
; three-point Runic stands for.  A fallen character takes no turns, so the
; blade waits on her.  a8/i16, x = the actor, db=$7e.  Preserves x and y.
.proc Ot6RuneActionEnd
        .a8
        .i16
        txa
        cmp     #$08
        bcs     @out
        lda     OT6_BREAKBLADE,x
        beq     @out
        dec     a
        sta     OT6_BREAKBLADE,x
@out:   rts
.endproc

; ------------------------------------------------------------------------------

; [ has the party learned Break Blade? ]  out: carry set = yes.
; a8, any index width, any db.  Preserves X and Y; clobbers A.
.proc Ot6BreakLearned
        .a8
        lda     f:$7e0000+OT6_STAB_SW
        and     #OT6_STAB_BIT
        bne     @yes
        lda     f:$7e0000+OT6_RUIN_SW
        and     #OT6_RUIN_BIT
        bne     @yes
        clc
        rtl
@yes:   sec
        rtl
.endproc

; [ can this caster cast a spell of an element, and which is the cheapest? ]
; The caster's battle Magic list ($302c,x: row 0 the esper, rows 1-54 the
; spells this character can cast in this battle, natural and esper-lent, a
; GOGO's the seated party's union) is the list the Magic window draws, so a
; blade row follows an esper swap with no state of its own.  Cheapest by the
; spell's own price (Ot6SpellMP: MagicProp's cost through the caster's Gold
; Hairpin or Economizer), not the row's cell, which a pending boost folds.
; in: A = the element's bit index (0-7), X = the caster's entity offset.
; out: carry set = yes, A = that spell; clear = no such spell, A = 0.
; a8/i16, db=$7e.  Preserves X and Y.  Stack only: it runs from the menu.
.proc Ot6BladeSpell
        .a8
        .i16
        phy
        phx
        longa
        and     #$0007
        tax
        shorta0
        lda     f:Ot6RuneBitTbl,x
        pha                     ; the element's bit
        lda     #$ff
        pha                     ; the cheapest spell so far ($ff: none)
        pha                     ; and its price
        lda     #54
        pha                     ; [1,s] rows left, [2,s] the price, [3,s] the
                                ;   spell, [4,s] the bit, [5,s] the caster (a
                                ;   word), [7,s] Y
        longa
        lda     $05,s
        tax
        lda     $302c,x
        tay                     ; -> the caster's list, row 0
        shorta0
@row:   iny
        iny
        iny
        iny
        lda     a:$0000,y       ; the row's spell
        cmp     #$36
        bcs     @next           ; empty, or not a spell
        pha                     ; [1,s] the spell; the rest one deeper
        longa
        and     #$00ff
        pha
        asl3                    ; id * 8
        sec
        sbc     $01,s           ; id * 7
        asl                     ; id * 14, MagicProp's stride
        tax
        pla
        shorta0
        lda     f:MagicProp+1,x ; its elements
        and     $05,s
        beq     @skip
        longa
        lda     $06,s
        tax                     ; the caster
        shorta0
        lda     $01,s
        jsl     Ot6SpellMP
        cmp     $03,s
        bcs     @skip
        sta     $03,s
        lda     $01,s
        sta     $04,s
@skip:  pla
@next:  lda     $01,s
        dec     a
        sta     $01,s
        bne     @row
        pla                     ; the rows
        pla                     ; the price
        pla                     ; the spell
        sta     $01,s           ; (over the bit)
        pla
        plx
        ply
        cmp     #$ff
        beq     @none
        sec
        rtl
@none:  lda     #$00
        clc
        rtl
.endproc

; an element's line: Ot6FoldTbl's row for element A (0 to OT6_RUNE_LINES - 1),
; column Y (0-2).  out: A = the spell.  a8/i16.  Preserves X and Y.
.proc Ot6LineSpell
        .a8
        .i16
        phx
        pha
        asl
        clc
        adc     $01,s           ; * 3
        sta     $01,s
        tya
        clc
        adc     $01,s
        sta     $01,s
        pla
        longa
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6FoldTbl,x
        plx
        rts
.endproc

; the steps a pending boost climbs a line: 0, 1, or 2 for two points and for
; three (a third adds nothing, as in the Magic list; Terra's fourth fold is
; Fire's, not a blade's).  in: X = the caster.  out: Y = the steps.
; a8/i16, db=$7e.  Preserves X; clobbers A.
.proc Ot6BladeSteps
        .a8
        .i16
        lda     OT6_BOOST_REVEALED,x
        cmp     #$03
        bcc     :+
        lda     #$02
:       longa
        and     #$00ff
        tay
        shorta0
        rts
.endproc

; [ does this caster's blade row climb a line? ]
; It does when the element has a line (fire, ice, bolt, poison) and the
; cheapest spell of it she can cast is the line's head: boost then reaches
; up from the head as it does in the Magic list, whether or not she knows
; the tiers.  Pearl, Quake, Merton and the rest head no line.
; in: A = the element's bit index, X = the caster.  out: carry set = yes.
; a8/i16, db=$7e.  Preserves X and Y; clobbers A.
.proc Ot6BladeClimbs
        .a8
        .i16
        phy
        pha                     ; [1,s] the element
        cmp     #OT6_RUNE_LINES
        bcs     @no
        jsl     Ot6BladeSpell
        bcc     @no
        pha                     ; [1,s] her cheapest
        ldy     #$0000
        lda     $02,s
        jsr     Ot6LineSpell
        cmp     $01,s
        bne     @no1
        pla
        pla
        ply
        sec
        rtl
@no1:   pla
@no:    pla
        ply
        clc
        rtl
.endproc

; [ the spell a caster's blade row stands for at the boost pending ]
; The cheapest spell of the element she can cast, or, when the row climbs
; (Ot6BladeClimbs), its line's spell at the pending boost: the row's name,
; its price (Ot6SpellMP of it) and the rune's tier (Ot6RuneTierOf) all come
; from it.  in: A = the element's bit index, X = the caster.  out: carry set
; = she has the row, A = the spell; clear = no spell of the element, A = 0.
; a8/i16, db=$7e.  Preserves X and Y.
.proc Ot6BladeRow
        .a8
        .i16
        phy
        pha                     ; [1,s] the element
        jsl     Ot6BladeSpell
        bcc     @none
        pha                     ; [1,s] her cheapest, [2,s] the element
        lda     $02,s
        jsl     Ot6BladeClimbs
        bcc     @have
        jsr     Ot6BladeSteps
        lda     $02,s
        jsr     Ot6LineSpell
        sta     $01,s
@have:  pla
        sta     $01,s
        pla
        ply
        sec
        rtl
@none:  pla
        ply
        lda     #$00
        clc
        rtl
.endproc

; the open window's character: X = its entity offset.  a8/i16, db=$7e.
; clobbers A.
.proc Ot6RuneCaster
        .a8
        .i16
        lda     $62ca
        and     #$03
        asl
        longa
        and     #$00ff
        tax
        shorta0
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the target cursor of a row that swings (#582) ]
; Fight's: its command byte (an enemy first, any body can be picked), or,
; with an Offering on, the $4e UpdateCmd_07 gives Fight (the enemies all
; named, the swings picking at random).  x becomes the open window's
; character.  a8/i16, db=$7e.  out: A.  Preserves y; clobbers x.
.proc Ot6BladeAim
        .a8
        .i16
        jsr     Ot6RuneCaster
        lda     $3c58,x
        lsr
        lda     #$4e
        bcs     :+
        lda     f:BattleCmdProp+1
:       rts
.endproc

; [ open Runic as the Rune Knight's list, the twin of Ot6PaintListOpen ]
; Runic, then a blade row for each element the caster can cast, in element
; bit order, then Break Blade once it is learned, packed down the left
; column and then the right.  Per row: Index = the id, Qty = the price,
; Flags = the target cursor: SELF for Runic ($02, the Runic command's own
; byte), and Fight's own for a blade and Break Blade (#582, Ot6BladeAim: the
; row swings, so it is aimed as a Fight is).  The shell has eight cells and does
; not scroll: Runic, Break Blade and six blades fill it, so a caster with
; more than six castable elements (a GOGO whose party holds all seven that
; player magic has) is not offered the last ones in bit order.  No character
; test: whoever holds the command opens it (a GOGO too, #547), with its own
; castable elements.  Mode w7e6168 = 7.
; entry: jsl from the C1 stub, db=$7e, a8/i16.  clobbers a/x/y.
.proc Ot6RuneListOpen
        .a8
        .i16
        jsr     Ot6PaintPad     ; the eight cells $ff, Qty 0
        lda     #0
        jsr     Ot6PaintCell
        lda     #OT6_RUNE_RUNIC
        sta     $4005,y
        lda     #$02
        sta     $4007,y
        jsl     Ot6BreakLearned
        lda     #8
        bcc     :+
        lda     #7              ; the last cell is Break Blade's
:       pha                     ; the cells the blades may fill up to
        lda     #1
        pha                     ; k, the rows placed
        lda     #0
        pha                     ; [1,s] e, [2,s] k, [3,s] the limit
        jsr     Ot6RuneCaster   ; x = the caster
@elem:  lda     $02,s
        cmp     $03,s
        bcs     @full
        lda     $01,s
        jsl     Ot6BladeRow     ; the row's spell at the boost pending
        bcc     @nexte
        jsl     Ot6SpellMP
        pha                     ; [1,s] the price, [2,s] e, [3,s] k
        lda     $03,s
        jsr     Ot6PaintCell    ; y = the k-th packed cell
        lda     $03,s
        inc     a
        sta     $03,s
        lda     $02,s
        clc
        adc     #OT6_RUNE_BLADE
        sta     $4005,y
        pla
        sta     $4006,y
        jsr     Ot6BladeAim
        sta     $4007,y
@nexte: lda     $01,s
        inc     a
        sta     $01,s
        cmp     #8
        bcc     @elem
@full:  pla                     ; drop e
        jsl     Ot6BreakLearned
        bcc     @done
        lda     $01,s
        jsr     Ot6PaintCell
        lda     #OT6_RUNE_BREAK
        sta     $4005,y
        lda     #OT6_BREAK_MP
        sta     $4006,y
        jsr     Ot6BladeAim
        sta     $4007,y
@done:  pla                     ; drop k
        pla                     ; and the limit
        ldy     $62ca
        jsl     Ot6ThiefClamp   ; the cursor on a listed row
        stz     $7ba5           ; force MakeToolsList_04 to re-init the window
        lda     #$04
        sta     $7b9e           ; the tools state machine's draw phase
        lda     #$07
        sta     $6168           ; w7e6168 = 7: the Rune Knight's list
        rtl
.endproc

; [ a row's price as the window draws it, and as the confirm reads it ]
; Ot6KitRowCost's mode-7 arm (and so Ot6RaiseUnpaid's: R adds no point the
; row's next tier costs more MP than she has, #555).  in: A = id.  out: A =
; the price for the caster whose window is open, at the boost pending.
; a8/i16, db=$7e.  Preserves X and Y.
.proc Ot6RuneRowCost
        .a8
        .i16
        cmp     #OT6_RUNE_BREAK
        bne     :+
        lda     #OT6_BREAK_MP   ; its grey says when it cannot be had
        rtl
:       sec
        sbc     #OT6_RUNE_BLADE
        cmp     #8
        bcs     @free           ; Runic
        phx
        pha
        jsr     Ot6RuneCaster
        pla
        jsl     Ot6BladeRow
        bcc     :+
        jsl     Ot6SpellMP
:       plx
        rtl
@free:  lda     #$00
        rtl
.endproc

; [ the charge at the queue: Ot6AbilityCost's command $0b arm ]
; in: A = the queued id ($3a7b), X = the attacker.  out: A = the price.
; a8/i16, db=$7e.  Preserves X and Y.
;   Runic (and the $00 or $ff of a Runic no list queued): 0, as always;
;   a blade row: its spell's price at the boost pending (Ot6BladeRow: the
;     cheapest spell of its element she holds, or its line's tier);
;   Break Blade: 99 at three points pending, else 0 (a divine taken back
;     does nothing and charges nothing, kits.md "Divines").
.proc Ot6RuneCharge
        .a8
        .i16
        cmp     #OT6_RUNE_BREAK
        bne     @blade
        lda     OT6_BOOST_REVEALED,x
        cmp     #OT6_BREAK_BOOST
        bcc     @free
        lda     #OT6_BREAK_MP
        rtl
@blade: sec
        sbc     #OT6_RUNE_BLADE
        cmp     #8
        bcs     @free
        jsl     Ot6BladeRow
        bcc     @free
        jml     Ot6SpellMP
@free:  lda     #$00
        rtl
.endproc

; [ the Rune Knight arm of Ot6BushidoRowGrey: a row its gate refuses ]
; Break Blade under three points pending (the divine's one gate), and every
; blade row and Break Blade while the caster is Muted (owner, 2026-11-24: a
; blade is a spell of hers; Runic stays usable, as vanilla's is).  Read by
; the row's colour and by the confirm (Ot6KitConfirmMP), so a greyed row is
; a refused one.  a8/i16.  in: A = the MP grey, Y = the row's wItemList
; offset.  out: A = A | ($04 if refused).  Preserves X and Y.  rtl.
.proc Ot6RuneRowGrey
        .a8
        .i16
        pha                     ; [1,s] the MP grey
        lda     $4005,y
        cmp     #OT6_RUNE_BLADE
        bcc     @white          ; Runic: usable under Mute, as vanilla's is
        cmp     #OT6_RUNE_LAST+1
        bcs     @white
        phx
        pha                     ; the row's id
        jsr     Ot6RuneCaster
        lda     $3ee5,x         ; Mute (status 2 bit 3): a blade is a spell of
        and     #$08            ;   hers, so a muted caster's blade rows and
        bne     @muted          ;   Break Blade grey, as her spells do
        pla
        cmp     #OT6_RUNE_BREAK
        bne     @plxw
        lda     OT6_BOOST_REVEALED,x
        plx
        cmp     #OT6_BREAK_BOOST
        bcs     @white
        bra     @grey
@muted: pla
        plx
        bra     @grey
@plxw:  plx
@white: pla
        rtl
@grey:  pla
        ora     #$04
        rtl
.endproc

; [ R on the Rune Knight's list: a blade with no line to climb buys nothing ]
; Runic buys turns, Break Blade is its own gate, and a blade row whose
; element has a line (Ot6BladeClimbs) buys its tiers; a row that climbs
; nothing (Pearl's, Quake's, Merton's) refuses R, as every row a boost buys
; nothing on does.  in: A = the row's id.  out: carry set = refuse.
; a8/i16, db=$7e.  Preserves A, X and Y.
.proc Ot6RuneNoBoost
        .a8
        .i16
        cmp     #OT6_RUNE_BLADE
        bcc     @buys           ; Runic: turns
        cmp     #OT6_RUNE_BREAK
        bcs     @buys           ; Break Blade: its gate
        pha
        phx
        sec
        sbc     #OT6_RUNE_BLADE
        pha
        jsr     Ot6RuneCaster
        pla
        jsl     Ot6BladeClimbs
        plx
        pla
        bcs     @buys
        sec
        rtl
@buys:  clc
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a row's name, for Ot6KitListName (mode 7) ]
; A blade row that climbs is named by its line's spell at the boost pending
; (Fire 2, Bolt 3, Bio), as a Magic row shows the folded spell.
; in: A = id, Y = the line buffer offset, $56 = the attribute.  out: carry
; set = drawn (Y past the name); clear = not a row (A, Y unchanged).
; a8/i16, db=$7e.  Preserves X.
.proc Ot6RuneListName
        .a8
        .i16
        pha                     ; [1,s] the id
        cmp     #OT6_RUNE_RUNIC
        bcc     @no
        cmp     #OT6_RUNE_LAST+1
        bcs     @no
        phx
        cmp     #OT6_RUNE_BLADE
        bcc     @plain
        cmp     #OT6_RUNE_BLADE+OT6_RUNE_LINES
        bcs     @plain
        sec
        sbc     #OT6_RUNE_BLADE
        pha                     ; [1,s] the line
        jsr     Ot6RuneCaster
        lda     $01,s
        jsl     Ot6BladeRow
        jsr     Ot6RuneTierOf
        cmp     #$02
        bcc     @tier1
        sbc     #$02            ; (carry set) 0 or 1
        sta     $04,s           ; over the id: scratch
        pla
        asl
        clc
        adc     $03,s
        clc
        adc     #OT6_RUNE_TIERED
        bra     @index
@tier1: pla
@plain: lda     $03,s           ; the id
@index: sec
        sbc     #OT6_RUNE_TIERED
        longa
        and     #$00ff
        pha
        asl
        clc
        adc     $01,s           ; * 3
        asl
        asl                     ; * 12
        tax
        pla
        shorta0
        lda     #OT6_RUNE_NAMELEN
        pha                     ; [1,s] letters left
@lp:    lda     $56
        xba
        lda     f:Ot6RuneName,x
        jsr     Ot6ListLetter
        inx
        lda     $01,s
        dec     a
        sta     $01,s
        bne     @lp
        pla
        plx
        pla
        sec
        rtl
@no:    pla
        clc
        rtl
.endproc

; [ attack name type 3 for a row: its banner ]
; From Ot6ThiefBannerName for ids $c8-$d9 (a boosted blade's is one of the
; tiered ids, which Ot6RuneExec leaves in $b6).  in: A = id, a8/i16,
; db=$7e.  Writes the name, $00-terminated, at w7e57d5.  clobbers a/x/y.
.proc Ot6RuneBannerName
        .a8
        .i16
        sec
        sbc     #OT6_RUNE_TIERED
        ldy     #$0000
        cmp     #OT6_RUNE_IDS
        bcs     @end
        longa
        and     #$00ff
        tay
        lda     #$0000
@mul:   cpy     #$0000
        beq     @have
        clc
        adc     #OT6_RUNE_BANLEN
        dey
        bra     @mul
@have:  tax
        shorta0
@cp:    lda     f:Ot6RuneBanner,x
        cmp     #$ff
        beq     @end
        sta     $57d5,y
        inx
        iny
        cpy     #OT6_RUNE_BANLEN
        bne     @cp
@end:   lda     #$00
        sta     $57d5,y
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ run the row this Runic action selected ]
;
; jsl from Cmd_0b after its `tyx` and `jsr _c2298a` (the action's props
; cleared), db=$7e, a8/i8.  x = y = the attacker, $b6 = the queued id.  out:
; carry clear = Runic, the stance: Cmd_0b raises it as it always did (the
; Runic row's id is put back to the $ff a vanilla Runic queues); carry set =
; a blade row or Break Blade ran here, and Cmd_0b raises no stance: it
; shows the row's banner (attack name type 3, Ot6RuneBanner) and Fights
; (Ot6BladeCmd).  Runic, and a refused row, end in ExecSelfAttack: the raised
; sword.
;
; A blade row arms the attacker's blade with its element at the tier the
; pending boost reaches (Ot6RuneBlade).  Break Blade under a full boost (a
; Mimic's copy short of three; her own menu cannot get here, since the row
; refuses under three and a list pick's boost cannot be lowered at target
; select, #555) does nothing and costs nothing, as every list divine.  A caster who cannot pay the
; row's MP ($3c08 below $3a4c, the cost staged at action load) does nothing
; here: CalcAttackEffect's universal check refuses the cast after this.
;
; A Mimic's copy runs the same way, free, on the copier (as a copy of Runic
; raises the copier's own stance): a GOGO's copy of a blade row arms GOGO's
; blade with that element, at the tier his own pending boost reaches, and
; swings it once at the body the row was aimed at; his copy of Break Blade
; takes his own full boost.
; out, with the carry set: A = 1, the blade is armed and the action goes on
; as one Fight swing at the body the player picked (#582, Ot6BladeCmd);
; A = 0, refused, and nothing swings.
; Preserves x and y.
.proc Ot6RuneExec
        .a8
        php
        shortai
        .a8
        .i8
        lda     $b6
        cmp     #OT6_RUNE_RUNIC
        bne     :+
        lda     #$ff
        sta     $b6             ; the Runic row: vanilla's queued byte
        bra     @plain
:       bcc     @plain
        cmp     #OT6_RUNE_LAST+1
        bcs     @plain
        cpx     #$08
        bcs     @plain          ; (a monster never queues these)
        pha
        lda     $3ee5,x         ; Mute landed between the pick and the turn:
        and     #$08            ;   a blade row or Break Blade is refused as
        beq     :+              ;   a muted spell is, nothing done, nothing
        pla                     ;   charged, the boost kept (owner,
        bra     @none           ;   2026-11-24)
:       pla
        cmp     #OT6_RUNE_BREAK
        beq     @break
        phy
        rep     #$10
        .i16
        jsr     Ot6RuneBlade
        sep     #$10
        .i8
        ply
        bra     @ran
@break: lda     OT6_BOOST_REVEALED,x
        cmp     #OT6_BREAK_BOOST
        bcc     @none
        jsl     Ot6BreakLearned
        bcc     @none
        jsr     Ot6RunePays
        bcc     @ran
        lda     #OT6_BREAK_TURNS+1
        sta     OT6_BREAKBLADE,x
        bra     @ran
@none:  lda     #$00            ; under the full boost: nothing done, nothing
        sta     OT6_BOOST_REVEALED,x    ;   charged (priced 0 at the queue)
        stz     $3a4c
        stz     $3a4d
        lda     #$00            ; and nothing swings
        bra     @name
@ran:   jsr     Ot6RunePays     ; the MP short: the fizzle follows, no swing
        lda     #$00
        rol
@name:  pha
        lda     #$03            ; attack name type 3 -> Ot6RuneBanner
        sta     $3412
        pla
        plp
        sec
        rtl
@plain: plp
        clc
        rtl
.endproc

; [ #582: the blade is armed: the same action goes on as one Fight ]
;
; jsl from Ot6BladeCmd (battle_main.asm) once the banner is in the script,
; before it joins FightAttack.  ExecCmd's head for a fresh Fight, less the
; script's own pointers: the flags and the per-action bytes, the targets kept
; from earlier passes, and the attack byte a Fight queues.  The row's price
; ($3a4c) stays staged for the Fight's first pass to pay.  The passes are FightAttack's unboosted count: one
; pair, a hand each (an empty hand's pass is nothing), or the Offering's
; four.  The boost bought the blade's tier (Ot6RuneBlade), so Ot6FightBoost
; is not asked and no pass is marked as added (OT6_EXTRASW stays 0: with two
; weapons each hand swings once).
; a8/i8, db=$7e, x = the attacker.  Preserves x and y; clobbers A.
.proc Ot6BladeSwing
        .a8
        .i8
        phx
        lda     #$ff
        sta     $b2
        sta     $b3
        ldx     #$0f
:       sta     $3410,x
        dex
        bpl     :-
        plx
        sta     $b6
        stz     $b5             ; Fight
        stz     $3a7c
        stz     $bd
        stz     $3a89
        stz     $3ec9
        stz     $3a8e
        stz     $3a30
        stz     $3a31
        stz     $3a4e
        stz     $3a4f
        lda     #$06
        sta     $b4
        lda     $3c58,x         ; the Offering
        lsr
        lda     #$01
        bcc     :+
        lda     #$07
:       sta     $3a70
        rtl
.endproc

; [ a blade row: arm the attacker's blade, at the tier the boost reaches ]
; The row's spell at the pending boost (Ot6BladeRow) gives the tier, and its
; id names the banner.  A row that climbs spends its boost as a boosted
; spell does (a third point too, which adds nothing); one that climbs
; nothing takes no boost: a boost raised on the command window before the
; row was picked is dropped, never charged (Ot6KeepBoost; R on the row is
; refused, Ot6RuneNoBoost).  A copier who cannot cast the element at all (a
; Mimic's copy) climbs the element's line by his own boost, if it has one.
; a8/i16, db=$7e, x = the attacker, $b6 = the row's id.  Sets $b6 to the
; banner's id.  Preserves x; clobbers a and y.
.proc Ot6RuneBlade
        .a8
        .i16
        lda     $b6
        sec
        sbc     #OT6_RUNE_BLADE
        pha                     ; [1,s] the element
        jsl     Ot6BladeClimbs
        bcs     @climb
        lda     $01,s
        jsl     Ot6BladeSpell
        bcs     @flat           ; she casts it, and it heads no line
        lda     $01,s
        cmp     #OT6_RUNE_LINES
        bcc     @line           ; a copy: the line by the copier's boost
@flat:  jsl     Ot6KeepBoost    ; no line: the boost is dropped
        lda     #$01
        bra     @tier
@climb:
@line:  jsr     Ot6BladeSteps
        lda     $01,s
        jsr     Ot6LineSpell
        jsr     Ot6RuneTierOf
@tier:  pha                     ; [1,s] the tier, [2,s] the element
        longa
        lda     $3c08,x         ; the caster's MP ...
        cmp     $3a4c           ; ... against the row's cost
        sep     #$20
        .a8
        bcc     @name           ; short: nothing armed (the fizzle follows)
        phx
        longa
        lda     $04,s
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6RuneBitTbl,x
        plx
        pha
        lda     $02,s           ; the tier
        xba
        pla                     ; the element's bit
        txy
        jsl     Ot6RuneArm
@name:  lda     $01,s
        cmp     #$02
        bcc     @done           ; tier 1: the row's own name
        sbc     #$02            ; (carry set)
        sta     $01,s
        lda     $02,s
        asl
        clc
        adc     $01,s
        clc
        adc     #OT6_RUNE_TIERED
        sta     $b6
@done:  pla
        pla
        rts
.endproc

; can the attacker pay the action's staged MP?  a8/i8, x = the attacker,
; db=$7e.  out: carry set = yes.  Preserves x and y; clobbers A.
.proc Ot6RunePays
        .a8
        .i8
        longa
        lda     $3c08,x         ; the caster's MP ...
        cmp     $3a4c           ; ... against the row's cost
        sep     #$20
        .a8
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the swing's colour ]
; jml from InitWeaponAnim's weapon-palette load (bank C1, through the
; Ot6SwingPal_c1 stub), in place of its jsr LoadSpriteAnimPal, which this
; ends in.  A character's swing at a monster his rune bites (Ot6RuneBites,
; on the pass's first monster target, w7e613e) is drawn in the element's
; colours, the weapon's sprite and the hit on the target both; a Break
; Blade swing at a monster in its own.  The colour is the bite's, not the
; blade's standing state: a swing at a body the rune does nothing to is the
; weapon's own, so the colour comes with the doubled number and the shield
; lost, and a red swing never lands on a body that shrugs fire off.  The
; standing sign is the party window's (Ot6RuneSignStage).  The verdict is
; read here, from the bytes the hit was judged on, and not carried from the
; hit: an action's passes are all computed before its script plays them.
; in: A = the weapon's own palette (w7e626d), a8/i16, db=$7e.  The attacker
; is read as GetAttackerID reads it, from the pass's block at $2c6e ($10 is
; scratch by this point of InitWeaponAnim).
.proc Ot6SwingPal_ext
        .a8
        .i16
        pha
        lda     $3a7c           ; #582: a blade row's own swing begins: the
        cmp     #$0b            ;   banner has named it, so its sign comes
        bne     :+              ;   now, ahead of the hit
Ot6BladeSign:                   ; (mutant_rom.py's seam: the jsr)
        jsr     Ot6RuneSeen
:       lda     $62d0           ; (GetAttackerID's other source: not a
        bne     @plain          ;   plain pass)
        lda     $2c6e           ; the pass's flags: bit 7, a monster attacks
        bmi     @plain
        lda     $2c6f           ; the attacker's seat
        and     #$03
        asl
        longa
        and     #$0006
        tax                     ; x = the swinging character
        shorta0
        lda     $613e           ; the pass's monster targets
        beq     @plain
        ldy     #$0008
:       lsr
        bcs     :+
        iny
        iny
        bra     :-
:       lda     OT6_BREAKBLADE,x
        beq     @rune
        ldx     #$0008          ; Break Blade's pair
        bra     @sub
@rune:  lda     OT6_RUNE,x
        beq     @plain
        jsr     Ot6RuneBites
        beq     @plain
        ldx     #$0000
:       lsr
        bcs     @sub
        inx
        bra     :-
@sub:   pla
        lda     f:Ot6SwingHitPalTbl,x
        sta     $626f           ; the hit palette, read next
        lda     f:Ot6SwingPalTbl,x
        jml     f:LoadSpriteAnimPal     ; a C1 rts: back to InitWeaponAnim
@plain: pla
        jml     f:LoadSpriteAnimPal
.endproc

; ------------------------------------------------------------------------------

;[ v0.56: the blade's sign follows what the player has seen ]
;
; A rune is armed when the battle decides it (Ot6RuneArm: a Runic absorb as
; the enemy's spell is computed, a blade row as her action is), and Break
; Blade the same way, frames before the spell's name box and its animation
; play.  The party window's sign showed it then: v0.55 play, "her spellblade
; icon shows up too early, before the spell even announces".  So the sign is
; drawn from OT6_RUNESEEN, which takes the blade's live state only as a hit
; is shown: on the first numeral of an action (the absorbed MP, Ot6BgHud's
; numeral edge), and as the action ends (Ot6ActionEnd, for an arm with no
; numeral: Break Blade's last turn spent), and on the swing a blade row or
; Break Blade is (#582: Ot6SwingPal_ext, as the weapon is drawn, after the
; banner and before the hit).  The
; rune itself, what her next swing carries, is not touched.
; a8/i16, db=$7e.  Preserves x and y; clobbers a (b = 0).
.proc Ot6RuneSeen
        .a8
        .i16
        phy
        ldy     #$0006
@char:  lda     OT6_BREAKBLADE,y
        beq     @rune
        lda     #OT6_SIGN_SWORD
        bra     @put
@rune:  lda     OT6_RUNE,y
        beq     @put
        phx
        ldx     #$0000
:       inx
        lsr
        bcc     :-
        txa                     ; the lowest element bit's index + 1
        plx
@put:   sta     OT6_RUNESEEN,y
        dey
        dey
        bpl     @char
        ply
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the standing sign: the rune's icon beside its holder's name ]
;
; The party window's name row is full: six name cells, the boost cell, four
; of HP and six of gauge (MenuTextBufData's 7 + 4 + 6).  The one cell free
; is the name's sixth when the name is shorter (CELES, GOGO and LEO all
; are), so the sign goes there, against the boost cell, and a six-letter
; name shows none (the item lists' class icon makes the same trade,
; Ot6ToolListIcon).  The sign is the element's icon in its colour, the one
; the weakness strip draws, or the sword for a running Break Blade.
;
; This stages row A's sign into the name buffer's sixth cell (w7e5b95 + row
; * 28, the tile row's cell 5), which the menu engine copies to the map with
; the names; Ot6BgHudFlush_ext writes the same cell beside each boost cell,
; so a rune armed between two stagings shows within four frames.  A cell
; that holds a letter is left alone.  Called for each row by Ot6PipStage
; every frame and by Ot6PipGlyph_ext when the engine has just staged a name
; (the cell is then the name's own again).
; in: A = the menu row (0-3).  a8/i16, any db.  Preserves x and y.
OT6_SIGN_CELL = $5b95 + 14 + 10 ; row 0's sixth name cell: tile, then attribute
OT6_SIGN_SWORD = 9              ; OT6_RUNESEEN's code for Break Blade
.proc Ot6RuneSignStage
        .a8
        .i16
        phb
        phx
        phy
        pha
        lda     #$7e
        pha
        plb
        pla
        and     #$03
        pha                     ; the row, kept for the dirty bit
        longa
        and     #$0003
        tax
        shorta0
        lda     $64d6,x         ; menu row -> character slot
        cmp     #$ff
        jeq     @out
        asl
        longa
        and     #$0006
        tay                     ; y = the character
        txa
        asl
        tax
        lda     f:Ot6SignOffTbl,x
        tax                     ; x = the row's offset in the name buffer
        shorta0
        lda     OT6_RUNESEEN,y  ; v0.56: the sign as the player has seen
        beq     @none           ;   it armed (Ot6RuneSeen), not the blade's
        cmp     #OT6_SIGN_SWORD ;   live state
        bne     @rune
        lda     #$21            ; white
        xba
        lda     #$d9            ; the sword (Ot6ClassGlyphTbl's slash)
        bra     @have
@rune:  dec     a               ; the element's index
        phx
        longa
        and     #$0007
        tax
        shorta0
        lda     f:Ot6ElemPalTbl,x
        ora     #$21
        xba
        lda     f:Ot6SignGlyphTbl,x
        plx
        bra     @have
@none:  lda     #$21
        xba
        lda     #$ff
@have:  longa
        pha                     ; [1,s] the tile wanted, [2,s] its attribute
        shorta0
        lda     a:OT6_SIGN_CELL,x
        cmp     $01,s
        bne     @differ
        cmp     #$ff
        beq     @same           ; blank as wanted, whatever its attribute
        lda     a:OT6_SIGN_CELL+1,x
        cmp     $02,s
        beq     @same
        bra     @write
@differ:
        cmp     #$ff
        beq     @write          ; a blank cell: the sign's to use
        jsr     Ot6IsSignGlyph
        bcc     @same           ; the name's sixth letter: no room
@write: longa                   ; one word store (v0.56 review): the NMI's
        lda     $01,s           ;   flush reads the cell as a word, and two
        sta     a:OT6_SIGN_CELL,x ; byte stores let it paint a new glyph
        shorta0                 ;   in the old attribute for a frame
        lda     $03,s           ; the row
        phx
        longa
        and     #$0003
        tax
        shorta0
        lda     f:Ot6RuneBitTbl,x
        plx
        tsb     OT6_PIPDIRTY    ; the flush writes this row next
@same:  longa
        pla
        shorta0
@out:   pla                     ; drop the row
        ply
        plx
        plb
        rts
.endproc

; [ all four rows' signs, after the names' colours were set ]
; jsl from Ot6NameAttr_c1 (btlgfx).  a8/i16.  Preserves X and Y; clobbers A.
.proc Ot6SignsStage
        .a8
        .i16
        lda     #$03
:       pha
        jsr     Ot6RuneSignStage
        pla
        dec     a
        bpl     :-
        rtl
.endproc

; the name buffer's row offsets: row * 28 (7 cells, two lines of two bytes)
Ot6SignOffTbl:
        .word   0, 28, 56, 84

; is this tile one of the sign's?  in: A = the tile.  out: carry set = yes.
; a8/i16.  Preserves A, X and Y.
.proc Ot6IsSignGlyph
        .a8
        .i16
        cmp     #$d9
        beq     @yes
        phx
        ldx     #$0007
:       cmp     f:Ot6SignGlyphTbl,x
        beq     @yesx
        dex
        bpl     :-
        plx
        clc
        rts
@yesx:  plx
@yes:   sec
        rts
.endproc
