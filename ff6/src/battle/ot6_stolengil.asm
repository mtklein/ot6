; ------------------------------------------------------------------------------
; OT6: stolen gil comes back as it was taken (v0.63's World of Ruin audit)
;
; A gil thief (an Ursus's Steal: TargetEffect_11, battle_main.asm @3a09) adds
; its take to its own gold ($3d98,x), so the gil a party wins back by killing
; it rides in WinBattle's gil sum.  Ot6RewardScale_ext then doubled the whole
; sum (a random battle's reward, Ot6RewardMulW): "8724 GP was stolen!!", and
; the win paid "Got 27448 GP" where that formation pays 10000.  WinBattle now
; calls Ot6RewardGil_ext, which takes the stolen gil out of the sum, has
; Ot6RewardScale_ext scale what is left (the monsters' own gold, and the
; experience as before), and puts the stolen gil back exactly.  A body's
; take is what its gold holds above its species' own (MonsterProp+14); a body
; that paid out a Gil Toss holds less than its own and gives what it holds,
; scaled, as before.  The Cat Hood's double after it is vanilla's, and
; doubles the whole purse.
; ------------------------------------------------------------------------------

.segment "ot6_code_f1"          ; bank $f1: ot6_code's bank is full (cfg)

; [ a won battle's reward: the stolen gil kept out of the scale ]
; jsl from WinBattle (battle_main.asm), in Ot6RewardScale_ext's place, right
; after the per-monster sums: experience 24-bit at $2f35, gil at $2f3e.
; a16/i16, db=$7e.  clobbers a/x/y, as Ot6RewardScale_ext does.
.proc Ot6RewardGil_ext
        .a16
        .i16
        jsr     Take            ; a = the take's low word, y = its high byte
        phy
        pha                     ; the take: 1,s to 3,s
        sec
        lda     $2f3e
        sbc     $01,s
        sta     $2f3e
        shorta
        lda     $2f40
        sbc     $03,s           ; (never under 0: the take is in the sum)
        sta     $2f40
        longa
        jsl     Ot6RewardScale_ext      ; the monsters' own gold, and the exp
        clc
        pla                     ; the take's low word
        adc     $2f3e
        sta     $2f3e
        shorta
        pla                     ; its high byte
        adc     $2f40
        sta     $2f40
        pla                     ; (y's high byte, 0)
        bcc     @fit
        lda     #$ff            ; past 24 bits: the sums' own clamp
        sta     $2f3e
        sta     $2f3f
        sta     $2f40
@fit:   longa
        rtl

; the gold the counted bodies hold above their species' own, 24-bit: the
; bodies WinBattle sums (status 1 zombie, petrify or wound, $3eec).  out: a =
; low word, y = high byte.  a16/i16, db=$7e.  clobbers x.
Take:
@stolentake:                    ; (mutant_rom.py's seam: a = y = 0, rts)
        lda     #$0000
        pha                     ; the sum's high byte: 3,s
        pha                     ; its low word: 1,s
        ldy     #$000a
@mon:   lda     $3eec,y         ; status 1
        bit     #$00c2
        beq     @next           ; not counted (WinBattle's own test)
        lda     OT6_SPECIES,y   ; the body's species
        asl
        asl
        asl
        asl
        asl
        tax                     ; its MonsterProp record (32 bytes)
        lda     $3da0,y         ; the gold it holds
        sec
        sbc     f:MonsterProp+14,x      ; less its species' own
        bcc     @next           ; under it (a Gil Toss paid): no take
        clc
        adc     $01,s
        sta     $01,s
        bcc     @next
        lda     $03,s
        inc
        sta     $03,s
@next:  dey
        dey
        bpl     @mon
        pla                     ; the take's low word
        ply                     ; its high byte
        rts
.endproc

.segment "ot6_code"
