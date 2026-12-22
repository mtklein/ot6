; ------------------------------------------------------------------------------

; [ seed boost points at battle start ]

; called from InitBattle after its ram clears. runs in longa/longi
; context (InitBattle's php/longai is still active) - widths pinned here.

.proc Ot6InitBP
        .a16
        .i16
        php
        shorta0
        ; consume the random-encounter marker: the field trigger set
        ; OT6_RANDPEND (to the magic value) just before this battle
        ; started; flag a normalized 0/1 as this battle's flag and clear
        ; the marker, so event battles (which never pass the trigger)
        ; always read a stale-proof 0.
        lda     f:$7e0000+OT6_RANDPEND
        cmp     #OT6_RANDMAGIC
        beq     @mark
        lda     #$00
        bra     @flag
@mark:  lda     #$01
@flag: sta     f:$7e0000+OT6_RANDBTL
        lda     #$00
        sta     f:$7e0000+OT6_RANDPEND
        sta     f:$7e0000+OT6_HUDVEIL   ; a stale veil never survives init
        sta     f:$7e0000+OT6_SCRIPTBUSY ; nor a stuck anchor-adopt gate
        sta     f:$7e0000+OT6_COVERPAID ; nor a stale cover-earn flag: a
                                ;   stale bit would eat the first cover of
                                ;   the battle instead of costing a no-op
        sta     f:$7e0000+OT6_PIPPEND   ; nor a deferred pip paint: a stale
                                ;   slot would paint a spurious pip on the
                                ;   first damage numeral of the next battle
        sta     f:$7e0000+OT6_RUNICPAID ; nor a stale runic-earn flag: a
                                ;   stale bit here suppresses a real earn
                                ;   rather than costing a no-op
        sta     f:$7e0000+OT6_RUNICTURNS      ; nor a standing Runic nobody
        sta     f:$7e0000+OT6_RUNICTURNS+2    ;   raised.  four explicit
        sta     f:$7e0000+OT6_RUNICTURNS+4    ;   stores rather than a loop;
        sta     f:$7e0000+OT6_RUNICTURNS+6    ;   only the character offsets
                                ;   (0/2/4/6) are ever read, and a stale byte
                                ;   would give the next battle's Celes a
                                ;   standing magic shield she never paid for
        sta     f:$7e0000+OT6_RUNE            ; nor a rune on a blade (#563),
        sta     f:$7e0000+OT6_RUNE+2          ;   nor a running Break Blade,
        sta     f:$7e0000+OT6_RUNE+4          ;   nor a swing's marks
        sta     f:$7e0000+OT6_RUNE+6
        sta     f:$7e0000+OT6_BREAKBLADE
        sta     f:$7e0000+OT6_BREAKBLADE+2
        sta     f:$7e0000+OT6_BREAKBLADE+4
        sta     f:$7e0000+OT6_BREAKBLADE+6
        sta     f:$7e0000+OT6_RUNESEEN        ;   nor the sign shown for one
        sta     f:$7e0000+OT6_RUNESEEN+2
        sta     f:$7e0000+OT6_RUNESEEN+4
        sta     f:$7e0000+OT6_RUNESEEN+6
        sta     f:$7e0000+OT6_RUNESWING
        sta     f:$7e0000+OT6_BLADESWING
        sta     f:$7e0000+OT6_RUNEADD
        sta     f:$7e0000+OT6_RUNETIER
        sta     f:$7e0000+OT6_RUNETIER+2
        sta     f:$7e0000+OT6_RUNETIER+4
        sta     f:$7e0000+OT6_RUNETIER+6
        sta     f:$7e0000+OT6_WEAPSPELL ; nor a weapon-spell flag from the
                                ;   last battle's final pass
        sta     f:$7e0000+OT6_ULTIMAFOLD ; nor a folded-Ultima mark
        sta     f:$7e0000+OT6_FIZZLED ; nor an X-Magic refusal mark
        sta     f:$7e0000+OT6_MIMICCOPY ; nor a Mimic copy mark
        sta     f:$7e0000+OT6_SPELLNONE ; nor a no-reward spell turn's mark
        sta     f:$7e0000+OT6_BLUESEEN  ; nor a Berserk Strago saw last battle
        sta     f:$7e0000+OT6_PASSRETARGET ; nor an added-pass mark: read on a
                                ;   retarget before the first action's clear
                                ;   (InitGfxScript), so unwritten after power-on
        sta     f:$7e0000+OT6_RUNICBLADE ; nor a RunicBlade nobody raised
        sta     f:$7e0000+OT6_BLADEPEND  ; nor a bounce from the last battle
        sta     f:$7e0000+OT6_BPMARK    ; nor a boost display's marks (#540)
        sta     f:$7e0000+OT6_LIMITBREAK ; nor a Limit Break from the last
        sta     f:$7e0000+OT6_REFLCASTER ; (nor a bounce's caster)
                                ;   party (InitChars sets this one's, #550)
        sta     f:$7e0000+OT6_BPDEFER
        sta     f:$7e0000+OT6_PIPDIRTY
        sta     f:$7e0000+OT6_PIPLIVE
        sta     f:$7e0000+OT6_PIPRR     ; nor the flush's row turn, nor the
        sta     f:$7e0000+OT6_PIPROWW+0 ;   staged row words: read before
        sta     f:$7e0000+OT6_PIPROWW+1 ;   written after power-on (the
        sta     f:$7e0000+OT6_PIPROWW+2 ;   v0.46 review); 8-bit stores,
        sta     f:$7e0000+OT6_PIPROWW+3 ;   so one per byte
        sta     f:$7e0000+OT6_PIPROWW+4
        sta     f:$7e0000+OT6_PIPROWW+5
        sta     f:$7e0000+OT6_PIPROWW+6
        sta     f:$7e0000+OT6_PIPROWW+7
        sta     f:$7e0000+OT6_SHORTROW  ; nor Short's points (#592), nor which
        lda     #$01                    ;   maps the flush paints
        sta     f:$7e0000+OT6_PIPMAP
        lda     #$00
        sta     f:$7e0000+OT6_GIFT      ; nor Relm's paint (#538): a gift,
        sta     f:$7e0000+OT6_VARNISH   ;   a coat, a granted turn's mark,
        sta     f:$7e0000+OT6_VARNISHING ;  a Still Life or Underpainting
        sta     f:$7e0000+OT6_GESTURED  ;   mark, or a Tint's turns and
        sta     f:$7e0000+OT6_STILLMARK ;   colour (8-bit stores, one a byte)
        sta     f:$7e0000+OT6_STILLHELD
        sta     f:$7e0000+OT6_UNDERPAINT
        sta     f:$7e0000+OT6_PINNING   ; nor Shadow's pin (#546): a stale
        sta     f:$7e0000+OT6_MARKSHOWN ;   bit would give the next battle's
        sta     f:$7e0000+OT6_MARKCELL+0 ;  first Stop the pin's length, or
        sta     f:$7e0000+OT6_MARKCELL+1 ;  blank a mark cell nobody drew
        sta     f:$7e0000+OT6_MARKCELL+2
        sta     f:$7e0000+OT6_MARKCELL+3
        sta     f:$7e0000+OT6_MARKCELL+4
        sta     f:$7e0000+OT6_MARKCELL+5
        sta     f:$7e0000+OT6_TINT+0
        sta     f:$7e0000+OT6_TINT+1
        sta     f:$7e0000+OT6_TINT+2
        sta     f:$7e0000+OT6_TINT+3
        sta     f:$7e0000+OT6_TINT+4
        sta     f:$7e0000+OT6_TINT+5
        sta     f:$7e0000+OT6_TINT+6
        sta     f:$7e0000+OT6_TINT+7
        sta     f:$7e0000+OT6_TINTELEM+0
        sta     f:$7e0000+OT6_TINTELEM+1
        sta     f:$7e0000+OT6_TINTELEM+2
        sta     f:$7e0000+OT6_TINTELEM+3
        sta     f:$7e0000+OT6_TINTELEM+4
        sta     f:$7e0000+OT6_TINTELEM+5
        sta     f:$7e0000+OT6_TINTELEM+6
        sta     f:$7e0000+OT6_TINTELEM+7
        sta     f:$7e0000+OT6_HOLD      ; nor a held gauge (#539)
        sta     f:$7e0000+OT6_EVHEAD    ;   or its events
        sta     f:$7e0000+OT6_EVTAIL
        sta     f:$7e0000+OT6_UNCTL     ; nor a stale "the engine is driving
                                ;   this one" flag (#236): it would hand the
                                ;   first uncontrolled swing of this battle a
                                ;   dump nobody earned.  Its twin, the hurt
                                ;   line OT6_HPMARK, is cleared with the
                                ;   shadow below, where the stores are 16-bit
        lda     #$01
        sta     OT6_BP_CLASS           ; characters open with 1 bp, octopath-style
        sta     $3e9e
        sta     $3ea0
        sta     $3ea2
        ; clear the bg-hud shadow (prev addresses especially: garbage here
        ; would make the first flush erase random vram)
        longa
        clr_a
        phx
        ldx     #$0000
@clr:   sta     f:$7e0000+OT6_SHADOW,x
        inx
        inx
        cpx     #$0070          ; $54 = the six shadow lines, then the tail:
                                ;   +$18 reveal-pending (stale pending
                                ;   would commit last battle's reveals onto
                                ;   this battle's species) and +$04 wallet
                                ;   cur/prev (stale words would blank/
                                ;   paint random menu-map cells)
        bcc     @clr
                                ; the shadow now lives at $ecf1, so it is no
                                ; longer contiguous with MAPBASE/ATKCLASS/
                                ; FONTDIRTY and this second loop is required
        ldx     #$0000
@clr2:  sta     f:$7e0000+OT6_MAPBASE,x
        inx
        inx
        cpx     #$0004          ; $57b6-$57b9: map base, atkclass, fontdirty
        bcc     @clr2           ;   stops at $57ba: the $57ba-$57bf strip
                                ;   (spare word + random-encounter flags)
                                ;   must survive init (see the strip's
                                ;   block comment at OT6_RANDPEND)
        sta     f:$7e0000+OT6_HPMARK    ; #236: nobody has a hurt line yet,
        sta     f:$7e0000+OT6_HPMARK+2  ;   and 0 reads as "has not acted in
        sta     f:$7e0000+OT6_HPMARK+4  ;   this battle" in Ot6Retaliate.  A
        sta     f:$7e0000+OT6_HPMARK+6  ;   stale line from the last battle
                                        ;   would read as a retaliation tally nobody
                                        ;   earned, so it is cleared here and
                                        ;   not left to the shadow loop above,
                                        ;   which stops at $ed61
        sta     f:$7e0000+OT6_LASTLR
        sta     f:$7e0000+OT6_RHELD     ; neither L nor R counted yet (the
                                        ;   rest of theirs: the shadow's loop)
        sta     f:$7e0000+OT6_BOXOFS    ; #570: no name box is centred yet
                                        ;   (field ram held junk here, which
                                        ;   would split the hdma #2 table)
        sta     f:$7e0000+OT6_BOXHIDE   ; nor is one opening
        sta     f:$7e0000+OT6_PIPCUR    ; #544: the retired live cell's words
        sta     f:$7e0000+OT6_PIPPREV   ;   held the field's junk into the
        sta     f:$7e0000+OT6_PIPCELL   ;   battle, and v0.45's painter blanked
                                        ;   VRAM wherever it pointed
        sta     f:$7e0000+OT6_RESTAGE   ; word store: the high byte lands on
                                        ;   vanilla's $57d5 name scratch,
                                        ;   harmless at init (vanilla always
                                        ;   writes it before reading)
        ldx     #$0000          ; $ed6d-$ed8e past the shadow: the wallet's
@clr3:  sta     f:$7e0000+OT6_WALLETSIG,x ; SIG/SIGP, NUMCTR, BRKLIVE, the six
        inx                             ; BRKTICK/BRKPAL slots (and cells
        inx                             ; zeroed above), read before written
        cpx     #$0022                  ; after power-on (uninit_waivers.txt)
        bcc     @clr3
        ldx     #$0000          ; #583: no line drawn, nothing staged yet
@clr4:  sta     f:$7e0000+OT6_LK,x
        inx
        inx
        cpx     #OT6_LK_SIZE
        bcc     @clr4
        ldx     #$0000          ; #572: no wide line either
@clr5:  sta     f:$7e0000+OT6_WIDEBLOCK,x
        inx
        inx
        cpx     #OT6_WIDEBLOCK_SIZE
        bcc     @clr5
        ldx     #$0000          ; #590: bg3 whole, its tables to be laid out
@clr6:  sta     f:$7e0000+OT6_RT_SCROLL,x
        inx
        inx
        cpx     #OT6_RT_FREE+1-OT6_RT_SCROLL
        bcc     @clr6
        ldx     #$0000          ; #539: nor a held gauge or mark: Ot6BgHud reads
@clr7:  sta     f:$7e0000+OT6_SHOWN,x ; every slot's mark while any is held,
        inx                             ; and a slot with no monster never
        inx                             ; writes its own.  Nothing is held yet:
        cpx     #$000c                  ; OT6_HOLD went above, and each writer
        bcc     @clr7                   ; (Ot6Hold, the script's events) goes by it
        sta     f:$7e0000+OT6_RT_NEW    ; (the bytes went with OT6_LK, and
        sta     f:$7e0000+OT6_RT_PIC    ;   _DIR3 and _DIR1 above)
        sta     f:$7e0000+OT6_RT_MODE   ; (0 is no mode: the first frame sets them)
        shorta
        lda     #$00
        sta     f:$7e0000+OT6_NOFOE
        longa
        lda     #$0000
        sta     f:$7e0000+OT6_AURAWORK+0        ; the halo's body: not found yet
        sta     f:$7e0000+OT6_AURAWORK+2        ;   (AW_TOP, AW_BOT)
        sta     f:$7e0000+OT6_NUMN              ; and no numerals
        shorta
        lda     #$33                    ; bg3's window as InitHardware leaves it
        sta     f:$7e0000+OT6_RT_W34
        longa
        lda     #$0000
        plx                             ; (OT6_ATKCLASS and OT6_FONTDIRTY sit
                                        ;   in the shadow strip: the @clr
                                        ;   loop covered them)
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a character's BP bank moved; repaint the list that is drawing it ]

; An open ability list derives what it draws from the bank at the moment its
; rows are staged, and nothing re-stages them: Ot6BushidoRowGrey greys a kit
; row whose boost exceeds the caster's bank (ot6_cmdmenu.asm:385), so a bank
; that moved behind an open window left the window claiming a row was
; reachable when Ot6BushidoConfirm would refuse it, or greyed when it would
; not.  Every writer of a character's bank calls this: Ot6ActionEnd's charge
; arm and its regen arm, Ot6RunicBP, Ot6CoverBP, Ot6Filch and Ot6Bestow.
; Ot6InitBP does not, deliberately -- no menu is open at battle init.
;
; The request byte and the gate that spends it are OT6_RESTAGE and
; Ot6RestageGate_ext in ot6_hud.asm.  Detection sits here, at the writers,
; rather than as a change detector in the gate, because the gate is polled
; once per battle frame and none of these writers is per-frame code.
;
; The test is for the kit window ($30, tools shell) only, not the magic list
; ($0e): the magic list does not read the BP bank at all -- its greys are
; Ot6AbilityGrey's MP test and its prices are Ot6FoldPrices' fold of the
; caster's own PENDING boost -- so raising a request for it here would
; re-stage rows under the player's cursor for a value that window does not
; draw.  The only reader of the bank that can go stale is a kit window whose
; rows are already staged; a kit window still opening ($2e) stages from the
; live bank on its own.
;
; entry: jsr from bank F0, a8, index width either (no index addressing and no
; pushes, so it is callable from Ot6CoverBP and Ot6RunicBP under their .i8
; sites).  Reads long, so it does not care what db the caller runs under.
; Clobbers A, which is dead at every call site.

.proc Ot6BankMoved
        .a8
        lda     f:$7e0000+$7bca ; a battle menu open at all?
        beq     @no
        lda     f:$7e0000+$7bc2 ; ...and is it the kit window, up and
        cmp     #$30            ;   browsing?  ($30 = the tools shell: Tools,
        bne     @no             ;   Blitz, SwdTech, Steal)
        lda     #$80            ; the gate's "fresh request" value
        sta     f:$7e0000+OT6_RESTAGE
@no:    rts
.endproc

; ------------------------------------------------------------------------------

; [ bp bookkeeping at the end of an entity's action ]

; called just before EndAction once the actor has no pending actions.
; characters: consume the pending boost if one was spent, otherwise
; gain 1 bp (octopath's no-regen-after-boosting rule), capped at 5.
; a8/i16, x = actor entity offset, a free

.proc Ot6ActionEnd
        php                     ; caller width varies: pin our own
        longi
        shorta0
        .a8
        .i16
        jsr     Ot6ShowFlush    ; any reveal or gauge this action banked
                                ;   and no numeral displayed (a 0-damage or
                                ;   numeral-less script) shows no later
                                ;   than the action's own end (#539)
        lda     #$00            ; #542: a breaking take whose hit never
        sta     OT6_HITBRK      ;   landed (a missed Cleave cut) is not
                                ;   carried into the next action
        txa                     ; width-neutral character test
        cmp     #$08
        jcs     done            ; monsters have no bp
        lda     f:Ot6CharBitTbl,x       ; #540: the action is over, so a
        eor     #$ff                    ;   pending boost raised from here on
        and     f:$7e0000+OT6_BPMARK    ;   is for the next one
        sta     f:$7e0000+OT6_BPMARK
        longa                   ; #236: where this actor stands as its OWN
        lda     $3bf4,x         ;   turn ends is the line a later hit is
        sta     f:$7e0000+OT6_HPMARK,x  ;   measured against.  Drawn on both
        shorta0                 ;   arms and on every character turn, so the
                                ;   retaliation tally is always "since I last swung"
        lda     $3018,x         ; the round boundary for the True Knight
        eor     #$ff            ;   cover earn.  this actor's turn is ending,
        and     f:$7e0000+OT6_COVERPAID  ;   so his next cover pays again:
        sta     f:$7e0000+OT6_COVERPAID  ;   the same tick that decides his
                                ;   regen also re-arms his reaction (the
                                ;   boundary Runic's own machinery implies;
                                ;   see Ot6CoverBP, ot6_cover.asm)
        lda     $3018,x         ; and the same boundary for Runic's own
        eor     #$ff            ;   absorb earn: this actor's turn ending
        and     f:$7e0000+OT6_RUNICPAID  ;   re-arms his next absorb.
        sta     f:$7e0000+OT6_RUNICPAID  ;   Separate ledger from COVERPAID
                                ;   on purpose: see OT6_RUNICPAID in
                                ;   ot6_memory.inc.
        lda     $3018,x         ; and a folded Ultima's mark is spent with
        eor     #$ff            ;   the action that cast it
        and     f:$7e0000+OT6_ULTIMAFOLD
        sta     f:$7e0000+OT6_ULTIMAFOLD
        lda     $3018,x         ; and an X-Magic's first-spell refusal
        eor     #$ff            ;   (Ot6FizzleDropBoost) ends with its turn
        and     f:$7e0000+OT6_FIZZLED
        sta     f:$7e0000+OT6_FIZZLED
        ; #463: an Item whose use never moves a number by the boost's
        ; multiplier (Ot6ItemNoBoost: a status cure, a Fenix Down's raise,
        ; an Elixir) buys nothing with a boost.  Ot6Boost refuses R on such a
        ; row in the Item list; a boost raised on the command window before
        ; the list opened is dropped here, before Ot6ActionEnd charges it
        ; (never a refund: nothing was charged).  The queued pair, as
        ; Ot6BoostDmg's tier test reads it: a Mimic's copy of an Item is
        ; queued as the Item (mimicreplace writes the copied pair), so the
        ; copy is served the same way.
        lda     OT6_BOOST_REVEALED,x
        beq     @bought
        lda     $3a7c           ; the queued command
        cmp     #$01            ; Item
        bne     @bought
        lda     $3a7d           ; the item
        jsl     Ot6ItemNoBoost
        bcc     @bought
        jsl     Ot6KeepBoost
@bought:
        ; #463: a Magic, Lore or X-Magic turn none of whose spells buys
        ; anything with the boost (Ot6QueueFold's verdict: Ot6SpellNoBoost,
        ; or Scan aimed at the party) is allowed no boost: a pending raised
        ; before the spell was picked is dropped here, before the charge
        ; below.  The verdict ends with the turn.
        lda     $3018,x
        and     f:$7e0000+OT6_SPELLNONE
        beq     @spdone
        lda     OT6_BOOST_REVEALED,x
        beq     :+
        jsl     Ot6KeepBoost
:       lda     $3018,x
        eor     #$ff
        and     f:$7e0000+OT6_SPELLNONE
        sta     f:$7e0000+OT6_SPELLNONE
@spdone:
        lda     $3018,x         ; and a Mimic's copy mark (Ot6MimicKeep)
        eor     #$ff
        and     f:$7e0000+OT6_MIMICCOPY
        sta     f:$7e0000+OT6_MIMICCOPY
        ; #346: an action that never ran buys nothing, so it costs nothing.
        ; ExecAction runs a fresh turn whose command list is empty -- the
        ; action was removed after its entry reached the action queue: a
        ; fall, a petrify or a sleep runs RemoveAllActions, which clears the
        ; command list and the advance-wait queue but not $3820, so the stale
        ; entry still comes up -- as the placeholder CmdNoEffect, and reaches
        ; here.  Ot6NoActionMark recorded that at the turn's head
        ; (OT6_NOACTION bit 7; $b5 = $12 cannot say it, Empowerer writes $12
        ; there mid-turn).  The pending boost is dropped rather than spent.
        ; The turn's regen pip then follows the TLM's ruling (#346): a
        ; character still in the fight (put to sleep, stopped) earns it as on
        ; any unboosted turn; one out of the fight at the turn's end --
        ; KO'd or petrified, $3ee4 & $c0, FF6's own "died or escaped"
        ; grouping at :1144 less its zombie bit, and neither takes turns --
        ; earns nothing, as when the fall came before the entry reached the
        ; queue and no turn end ran.
        ; Measured before this, in play: a fallen Setzer's queued spin came up
        ; as $12 and took the pips it was boosted with (battle_slotcancel;
        ; build/attempts/wt/slots-followups/).
        ; What the dropped pending can belong to: the action that was lost
        ; (the case above), or a window of his open with a boost raised and
        ; nothing chosen yet (he was raised before the stale entry came up),
        ; which goes back to 0 in view and can be raised again.  A command he
        ; commits after a raise lands in his command list, and ExecAction
        ; runs it from the stale entry itself, unmarked, charged as it ends.
        ; Nor is the second half of a two-entry list marked (X-Magic, or a
        ; Mimic of it): ExecAction resumes it from $3406, not from the queue,
        ; and if a counter between the halves felled or slept the caster the
        ; boost already bought the first spell, so it is charged there as
        ; before (Ot6NoActionMark marks fresh turns only).
        lda     f:$7e0000+OT6_NOACTION
        bpl     @spend
        lda     OT6_BOOST_REVEALED,x
        beq     @lost
        lda     #$00
        sta     OT6_BOOST_REVEALED,x    ; nothing bought: the pips stay banked
        lda     $3204,x
        ora     #$80            ; the folded prices fall back, as on the
        sta     $3204,x         ;   spend arm below
@lost:  lda     $3ee4,x         ; status 1: bit 7 wound, bit 6 petrify
        bit     #$c0
        bne     done            ; out of the fight: the lost turn earns no pip
        bra     @gain
@spend: lda     OT6_BOOST_REVEALED,x         ; pending boost spent this action?
        beq     @gain
        sta     OT6_SCR_BIT     ; consume it: bp -= pending
        jsr     Ot6GiftSpend    ; #538: less the point a Portrait gift pays
        lda     OT6_BP_CLASS,x
        sec
        sbc     OT6_SCR_BIT
        bcs     :+
        lda     #$00            ; (defensive clamp)
:       sta     OT6_BP_CLASS,x
        lda     #$00
        sta     OT6_BOOST_REVEALED,x         ; no regen on a boosted turn
        ; the pending is gone, so this caster's magic rows must fall back
        ; off the folded prices Ot6FoldPrices put on them.  Same request bit
        ; Ot6Boost sets when the boost goes up (ot6_hud.asm); the walk is
        ; self-restoring at 0 tier steps, so this is the whole fallback.
        ; Placed on the spend arm only: @gain never changed a price.
        lda     $3204,x
        ora     #$80            ; vanilla's "recheck enabled magic" request
        sta     $3204,x
        jsr     Ot6BankMoved    ; and the bank moved, so an open kit
                                ;   window's BP grey is stale
        bra     done
@gain:  lda     OT6_BP_CLASS,x
        cmp     #$05
        bcs     done            ; capped at 5
        inc
        sta     OT6_BP_CLASS,x
        lda     f:Ot6CharBitTbl,x       ; #540: shown when this character is
        asl                             ;   active again (its window, or its
        asl                             ;   next turn's head)
        asl
        asl
        ora     f:$7e0000+OT6_BPMARK
        sta     f:$7e0000+OT6_BPMARK
        jsr     Ot6BankMoved    ; same on the regen arm.  the two arms are
                                ;   marked separately, and not at `done`,
                                ;   because `done` is also where a monster and
                                ;   a capped-away regen leave, neither of which
                                ;   moved a bank
        ; the backstop for a deferred cover pip.  Reached by every actor,
        ; monsters included (they are the ones whose swings a knight covers),
        ; and placed after the charge arm above so a pending cover takes the one
        ; live cell; the actor's own bank restages at the next window open, and
        ; a cover earn has no other moment.  Normally a no-op: the numeral
        ; frame already consumed the pending value.  It fires when the action
        ; issued no numeral at all, or a $ffff "hide numerals" one, the same
        ; hole Ot6RevealCommit is called at the top of this proc to plug.
done:   jsr     Ot6PaintActionEnd ; #538: the painter's marks the action ends
        jsr     Ot6RuneActionEnd ; #563: a turn of Break Blade spent
        jsr     Ot6RuneSeen     ; v0.56: the blade's sign as the action ends
        jsr     Ot6PipPending
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ #540: the turn's action begins ]

; jsl from ExecCmd's head (battle_main.asm), every path into it: the turn
; loop, an immediate action and a character's counter list; x = the actor's
; entity offset.  A counterattack ($b1 bit 0, the flag _c22163 sets) is no
; action of the character's, and a boost raised in its open window is not
; for it (Ot6AssassinateGate's reading), so it changes nothing here.
; Otherwise, for a character, its turn has come, so the point its last turn
; earned shows now (OT6_BPMARK's owed bit).  With an action to run ($b5 is
; not $12, the CmdNoEffect an emptied command list runs as, Ot6NoActionMark's
; case) its pending points show as spent from here
; (OT6_BPMARK's begun bit), unless the action will buy nothing with them: an
; Item whose use the boost never moves (Ot6ItemNoBoost) or a spell turn
; Ot6QueueFold found no reward in (OT6_SPELLNONE), whose points
; Ot6ActionEnd keeps, so their arrows stay up until then.  The display
; only: the bank and the pending boost are Ot6ActionEnd's to charge.
; Every actor, before the monster and counter exits: the coat a Varnish
; spent stops that action's other hits only (OT6_VARNISHING, Ot6VarnishGate),
; and a counterattack (ExecRetal) or a monster's turn of several command-list
; entries reaches Ot6ActionEnd's clear once or never, so each action that
; begins clears it (#538 review: a counter that spent a coat made the next
; enemy action miss too).
; a8, either index width, db=$7e.  preserves a/x/y/p.  rtl.
.proc Ot6BpBegin
        .a8
        php
        rep     #$10
        .i16
        phx
        pha
        lda     #$00
        sta     f:$7e0000+OT6_VARNISHING
        txa
        cmp     #$08
        bcs     @out            ; a monster: no boost
        lda     $b1
        lsr
        bcs     @out            ; a counterattack: not its own action
        lda     f:Ot6CharBitTbl,x
        asl
        asl
        asl
        asl
        eor     #$ff
        and     f:$7e0000+OT6_BPMARK
        sta     f:$7e0000+OT6_BPMARK    ; its earned point shows
        lda     $b5
        cmp     #$12
        beq     @out            ; no action to run this turn (CmdNoEffect)
        lda     OT6_BOOST_REVEALED,x
        beq     @begin
        lda     $3a7c           ; the queued command
        cmp     #$01            ; Item
        bne     @spell
        lda     $3a7d           ; the item
        jsl     Ot6ItemNoBoost
        bcs     @out            ; kept at its end: the arrows stay
@spell: lda     $3018,x
        and     f:$7e0000+OT6_SPELLNONE
        bne     @out            ; kept at its end: the arrows stay
@begin: lda     f:Ot6CharBitTbl,x
        ora     f:$7e0000+OT6_BPMARK
        sta     f:$7e0000+OT6_BPMARK
@out:   pla
        plx
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ does this turn have an action to run? ]

; called from ExecAction's head (battle_main.asm @0100), right after the
; command-list pointer is read (Ot6BrokenTurn) and before the bmi that sends
; an empty list to the placeholder CmdNoEffect: records in OT6_NOACTION, for
; Ot6ActionEnd at the end of this turn, whether it is a fresh turn with
; nothing to run (#346).
;
; Fresh, not resumed: ExecAction's first instruction is `sec / ror $3406`.
; The battle loop resumes an entity whose command list held a second entry
; (X-Magic's second spell) through $3406 = its entity offset (0-$12, bit 7
; clear), and the ror leaves $80 | x>>1 (bit 6 clear).  A turn taken from
; the action queue enters with $3406 invalid (bit 7 set: $ff, or the $80 |
; x>>1 a resumed turn left), and the ror leaves bit 6 set.  A resumed turn
; whose list is empty lost only its second half -- the boost already bought
; the first -- so it is not marked and Ot6ActionEnd charges it.
;
; Every pass through @0100 rewrites the byte (the random-attack loop
; included), and $3406 does not move between those passes.
;
; entry: jsl, a8, A = the pointer with N set from it; A, X, Y and every
; flag are preserved, so the caller's bmi still sees N.
.proc Ot6NoActionMark
        .a8
        php
        pha
        and     #$80
        beq     @store          ; an action to run: 0
        lda     f:$7e3406       ; bit 6 set = a fresh turn (see above)
        and     #$40
        asl                     ; -> bit 7
@store: sta     f:$7e0000+OT6_NOACTION
        pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a runic absorb pays its rune knight a boost point ]

; called from RunicEffect's per-entity loop (battle_main.asm:8508) at the
; one instruction where the absorb is already certain. vanilla walks all
; ten entities there and drops out three ways before that point: target
; not present ($3aa0.0, :8494), no runic stance at all ($3e4c.1|.2,
; :8497), and a CheckStatus gate that discards a dead / petrified /
; asleep / stopped / frozen / hidden runic-er (:8500-8503). only a
; survivor of all three reaches the `tsb $ee` that enrolls it in the
; absorbing set (:8506), and $ee is what the routine then
; retargets its mp-restore onto (:8517-8523). so this hook re-derives no
; eligibility of its own: arriving here means the absorb has happened.
;
; Which stance ate it still has to be told apart. vanilla cleared bit 2
; (the Runic command's own bit, set by Cmd_0b at :4081-4083) four
; instructions up at :8498, but deliberately left bit 1, "enemy runic",
; seeded from MonsterProp+30 at :7421. that seed does reach a character
; entity, because the same monster-property loader runs for Gau's Rage
; (Ot6SeedShields guards the same case, in this file). bit 1 still set
; here therefore means this entity ate the spell as a raging monster
; rather than as a rune knight, and it banks nothing.
;
; three economy rulings, all deliberate:
;   - the bank cap is Ot6ActionEnd's, untouched: an absorb at 5 bp is
;     capped. it never wraps, and it never mints a sixth pip that
;     Ot6Boost's `cmp OT6_BP_CLASS` would then let her spend.
;   - the no-regen-after-boost rule does not gate this. that rule
;     (Ot6ActionEnd) is about a turn's own end-of-action tick; an absorb
;     is an out-of-turn reward paid during the caster's action, and the
;     caster's own ActionEnd leaves at its `cmp #$08` monster gate
;     (:1620) without ever reaching her row. so a Celes who boosted the
;     turn she raised Runic is still paid for what she catches: the
;     stance costs her the turn either way, and charging it twice would
;     make boosting into Runic worse than not boosting.
;   - once per round (OT6_RUNICPAID), the same flag True Knight's cover
;     earn uses.
;
; ---- capped once per round: why ----
;
; The earn is per absorb, and RunicEffect pays every absorbing entity on
; every absorbable cast, so an uncapped earn against a multi-turn stance
; can pay more BP than the raise spent (three enemy casters against a
; three-turn stance is up to nine earns against a three-point spend).  The
; cap makes a raised stance BP-neutral over its own duration: the raise
; costs one action, and gains land only up to once per round.
;
; a8 (vanilla's `shorta` is the instruction immediately before), index
; width either: no index immediates and no pushes, per this file's
; width discipline; RunicEffect itself runs .i8. y = the absorbing
; entity's offset, a clobbered (dead: the loop reloads at :8492).

.proc Ot6RunicBP
        .a8
        tya                     ; width-neutral character test
        cmp     #$08
        bcs     done            ; monsters bank no bp and hold no duration
        lda     $3e4c,y
        and     #$02            ; survived as enemy runic: a raging gau
        bne     done            ;   ate it, not a rune knight
        ; the stance outlives the absorb while its duration runs.
        ; RunicEffect cleared $3e4c.2 four instructions after it decided
        ; this entity was absorbing (:8670-8671) and before the status gate
        ; that let it through; putting the bit back here, past every gate
        ; and on the far side of the enrolment, extends the stance without
        ; re-deriving one byte of vanilla's eligibility.
        ;
        ; db-relative rather than long here because the 65816 has no `lda
        ; long,y`, only long,x.  That is safe at this site: the two
        ; instructions above are vanilla's own `lda $3e4c,y`
        ; and this proc depends on db = $7e for them.
        jsr     Ot6RuneAbsorb   ; #563: the spell's element arms her blade
        lda     OT6_RUNICTURNS,y
        beq     @earn           ; 0 = vanilla Runic: one absorb, then gone
        lda     $3e4c,y
        ora     #$04
        sta     $3e4c,y
@earn:  jsl     Ot6BladeAbsorb  ; a RunicBlade banks its bounce
        lda     $3018,y         ; this character's bit ($01/$02/$04/$08)
        and     f:$7e0000+OT6_RUNICPAID
        bne     done            ; already banked an absorb this round
        lda     OT6_BP_CLASS,y
        cmp     #$05
        bcs     done            ; the bank cap holds; an absorb never wraps
        inc
        sta     OT6_BP_CLASS,y
        lda     $3018,y             ; #540: the point shows when the spell
        ora     f:$7e0000+OT6_BPDEFER   ;   it ate visibly lands (the numeral,
        sta     f:$7e0000+OT6_BPDEFER   ;   or the script's end)
        lda     $3018,y         ; flag: paid this round.  set only when a pip
        ora     f:$7e0000+OT6_RUNICPAID  ;   was really banked, so a capped-away
        sta     f:$7e0000+OT6_RUNICPAID  ;   earn at 5 bp costs nothing:
                                ;   inside one round nothing but her own
                                ;   action can lower a held character's
                                ;   bank, and that action is the boundary
                                ;   that clears this flag
        jsr     Ot6BankMoved    ; an absorb is the reactive case the
                                ;   kit window could not see -- Celes's bank
                                ;   rises with her own window open and nothing
                                ;   else happening
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ boost buys Runic a duration, the raise ]
;
; Boost N (1-3) = the stance stands for N of Celes's own turns beyond the
; one that raised it, and she acts freely on every one of them.
;
; Vanilla ends the stance in QueueAction (battle_main.asm:511) because she
; acted, so the only way she can act without dropping it is for the stance
; to outlive her action -- duration is the only lever that lets her keep
; acting under it.  So the ladder is 1/2/3 turns of shield she can act
; through.
;
; entry (jsl from Cmd_0b, immediately after its `ora #$04 / sta $3e4c,x`
; sets the stance): a8/i8 (command context), x = the actor's entity
; offset, db=$7e.  width-agnostic body: no index immediates, no pushes.
; a clobbered (dead: Cmd_0b falls into `jsr _c2298a`).
.proc Ot6RunicRaise
        .a8
        txa                     ; width-neutral character test (Cmd_0b's own
        cmp     #$08            ;   `tyx` put the actor here)
        bcs     done            ; monsters hold no duration
        lda     OT6_BOOST_REVEALED,x   ; pending boost = turns of stance
        cmp     #$04
        bcc     :+
        lda     #$03            ; (defensive: Ot6Boost already caps at 3)
:       sta     f:$7e0000+OT6_RUNICTURNS,x
        jsl     Ot6BladeRaise   ; a full boost raises a RunicBlade
done:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ boost buys Runic a duration, surviving her own turn ]
;
; QueueAction clears the runic and retort bits on every action any entity
; queues (battle_main.asm:511-513, `and #$fa`), which is what makes vanilla
; Runic cost the turn it protects: raise it, and your next turn ends it.
; This hook runs immediately after that clear and puts the runic bit back
; while the duration lasts, spending one turn of it each time.
;
; It runs after vanilla's clear rather than replacing it: the retort
; bit ($3e4c.0) is cleared by the same instruction and is unrelated, so
; leaving vanilla's three instructions alone and re-setting one bit is
; both smaller (4 bytes against 8) and harder to get wrong.
;
; The decrement happens here, at the moment she takes a turn, so the
; counter measures what the player is promised: turns she gets to
; act under the shield.  With N flagged, her Nth post-raise turn still
; restores the stance (the store goes to 0 but the bit goes back), and her
; N+1th finds 0 and lets vanilla's clear stand.  A monster's QueueAction
; falls out at the character test, and an unboosted Runic reads 0 and is
; untouched, vanilla to the byte.
;
; entry (jsl from QueueAction, right after its `sta $3e4c,x`): x = the
; queueing entity's offset, db=$7e.  a8 and width-agnostic; a clobbered
; (QueueAction reloads at :514).
.proc Ot6RunicHold
        .a8
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     done            ; monsters hold no duration
        lda     f:$7e0000+OT6_RUNICTURNS,x
        beq     ended           ; no extended stance: vanilla's clear stands
        dec
        sta     f:$7e0000+OT6_RUNICTURNS,x   ; one turn of shield spent
        lda     $3e4c,x
        ora     #$04            ; ...and the stance survives her acting
        sta     $3e4c,x
done:   rtl
ended:  jml     Ot6BladeEnd     ; the stance ends, and a RunicBlade with it
.endproc

; ------------------------------------------------------------------------------

; [ extra swings for a boosted fight ]

; called from FightAttack right after the vanilla swing count lands in
; $3a70 (1, or 7 with offering). swings alternate hands and empty-hand
; swings whiff, so +2 swings per pending bp = +1 real hit for a
; one-weapon character.  With two weapons (a Genji Glove, Crusader's rank 5)
; the added swings are the first hand's alone (#587; owner, 2026-12-04: "boost
; the first hand, but the shield hand doesn't get boosts"): the off hand keeps
; vanilla's swings (one, or the Offering's four) and sits the added pairs out
; as an empty hand does (OT6_EXTRASW, Ot6SwingPower below).  Which weapon that
; is is the player's, by the hand they equip it in.  Capture and Mug (Cmd_06)
; run here too, so the rule is theirs; so is a Mimic's copy of any of them.
;
; A Rage never swings extra (owner ruling, "boost pays once"): its boost
; bought the coin's certainty (Ot6RageCoin, OT6_RAGETIER) and nothing else.
; FightAttack still sees Rage actions, because GetCmdForAI maps the beast's
; plain Battle ($ee) and its physical Special ($ef) to command $00, so a
; boosted Rage-start whose special is $ef used to arrive here with its pending
; pips live and buy the certain special AND six more passes of it at 3 pips
; ($3a70 1 -> 7).  $b5 is $00 by then, so the test is on the queued command,
; $3a7c = $10, which InitPlayerAction copied out of the queue and nothing
; rewrites for the rest of the action -- the same test Ot6BoostDmg makes.  It
; stands ahead of the pending read and of Ot6Retaliate, so a Rage turn keeps
; the vanilla count whoever armed the byte, and a retaliation tally is not
; spent on a turn that cannot deliver it.  The pips themselves are charged by
; Ot6ActionEnd exactly as for a spell special.  battle_procboost asserts it.
; a8/i16, x = attacker entity offset, db = $7e.

.proc Ot6FightBoost
        .a8
        .i16
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     done            ; monsters never boost
        lda     $b1             ; counterattacks never boost: they execute
        lsr                     ;   through ExecRetal, which sets $b1.0
        bcs     done            ;   (battle_main.asm:12435) and ends at an
                                ;   unhooked EndAction, so the pending
                                ;   would be delivered but never charged
        lda     $3a7c           ; a Rage buys no swings: its boost bought the
        cmp     #$10            ;   coin (see the header), and a raging turn
        beq     done            ;   dumps no retaliation tally either
        lda     OT6_BOOST_REVEALED,x         ; pending boost level
        bne     spend           ; the player bought this one: nothing to
                                ;   decide, it just swings
        jsr     Ot6Retaliate    ; ot6 #236: nobody bought one, so this may be
                                ;   an actor the ENGINE is driving, banking
                                ;   with no way to spend.  If it is, and it
                                ;   has been hurt, this swing carries its bank
        lda     OT6_BOOST_REVEALED,x
        beq     done
        ; The `clc / adc $3a70 / sta $3a70` tail below is DERIVED by
        ; battle_healpolicy.lua and battle_retaliate*.lua out of the first 40
        ; bytes of this proc (it ends at byte 37), so the decision above stays
        ; short and the arithmetic stays where those scans can still find it.
spend:  asl                     ; two swings per bp
        clc
        adc     $3a70
        sta     $3a70
        lda     OT6_BOOST_REVEALED,x
        asl
        sta     OT6_EXTRASW     ; #587: the last 2 * bp passes are the boost's
        jsl     Ot6PassesAdded  ; #545: passes stay on the aim (ot6_passes.asm)
done:   rtl
.endproc

; [ a weapon swing's battle power, 0 for a swing the off hand sits out (#587) ]
;
; jsl from ExecAttack for its `lda $11a6`, right after _c2299f loaded the
; swinging hand; the caller's `jeq` skips a pass with no power, as it does an
; empty hand's.  The off hand sits out the passes a boost added while the
; first hand holds a weapon ($3b68, its battle power, is 0 for an empty hand
; or a shield beside one); a weapon held alone takes the boost in either hand.
; Passes alternate, $3a70 even = the left hand.
; a8/i8, db=$7e, x = the attacker.  out: A and Z.  preserves X and Y.
.proc Ot6SwingPower
        .a8
        lda     $3a70
        cmp     OT6_EXTRASW
        bcs     @full           ; one of vanilla's passes (or no Fight's boost)
        lsr
        bcs     @full           ; the first hand's
        lda     $3b68,x
        beq     @full           ; no weapon there: the other is the only one
@offhand:                       ; (mutant_rom.py's seam: the load)
        lda     #$00
        rtl
@full:  lda     $11a6
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ an uncontrolled actor that got hurt dumps its bank on this swing ]

; #236.  The boost economy was inert for anyone the player was not driving:
; every writer of OT6_BOOST_REVEALED is a player-driven path (the boost
; press, the SwdTech confirm, the thief submenu, the Slot reels), so
; Ot6ActionEnd took its @gain arm on every one of their turns and the bank
; climbed to the cap of 5 and stayed there.  Measured, not assumed: a
; berserked EDGAR in battle 66 banked 1-2-3-4-5 over four engine-chosen
; Fights while Ot6FightBoost saw pending 0 every time and Ot6ActionEnd took
; the charge arm zero times (build/lab/uncontrolled/probe_bank.log,
; retained as build/attempts/<branch>/lab/uncontrolled/probe_bank.log).
;
; The owner's rule: bank normally; when you get hit, dump the whole bank on
; your next attack.  So this is the one writer of the pending byte that is
; not a player's press, and the three questions it answers are:
;
;   who   -- OT6_UNCTL, the engine's own decision (see ot6_memory.inc).  Not
;            a status test: Berserk and Muddle are status bits, Umaro is a
;            character and the Colosseum is a mode, and re-deriving that
;            list here would be four ways to disagree with vanilla.  The
;            flag is set where vanilla chooses the action FOR the actor and
;            cleared where vanilla hands the player the window.
;   when  -- OT6_HPMARK, the hp it stood on when its OWN last turn ended.
;            "Got hit" is IT STANDS LOWER THAN THAT.  A miss changes
;            nothing, a connect for 0 changes nothing, and several small
;            hits add up to one retaliation tally -- which is what "hurt them and they
;            hit back harder" means at the screen.  The first shape of this
;            was a flag set on ApplyDmgHP's damage-taken arm;
;            battle_trueknight's frame-budget canary measured that site as
;            unaffordable at the jsl alone, so the line moved to
;            Ot6ActionEnd, which runs once a turn.  See OT6_HPMARK in
;            ot6_memory.inc for the numbers and the logs.
;   how much -- the whole bank, capped at 3 because Ot6Boost caps every spend
;            at 3 while the bank caps at 5.  Three pips is +6 swings, so 4
;            landed hits with one weapon and 5 with a Genji pair (#587) --
;            four or five shield-chip opportunities off one provoked swing.  It
;            costs BP and no MP: Fight is free, Ot6BoostDmg exempts command
;            $00/$06 from the damage multiplier, and Ot6AbilityCost and
;            Ot6QueueFold both ran at queue time, long before this.
;
; A player's own boost wins: a nonzero pending here was bought with an R
; press (or a Slot commit, or a SwdTech confirm) and is left exactly alone.
; An empty bank dumps nothing and leaves the retaliation tally standing, so the actor
; hits back on the first turn it has anything to hit back with.
;
; WHO ELSE REACHES THIS, recorded so it is not rediscovered:
;
;   * Umaro's four arms (#237).  Only the last of UmaroAttackTbl's slots is
;     FightAttack, so a dump that hooked into Ot6FightBoost alone reached his
;     plain swing (158 of 253 relic-less rolls, RandBitRateTbl row 0) and
;     none of Throw, Storm or Charge.  Ot6UmaroRetaliate arms it at his
;     chooser, before the roll, and each arm delivers it its own way (see
;     there).  Umaro is World of Ruin content: designed and read off the
;     ROM, proven by battle_retaliate_umaro.lua as a staged mechanism test,
;     never played on the route.
;   * An AI-SCRIPTED character (#238) -- CYAN in the Doma courtyard defence,
;     and any set piece that drives a party member from a script.  QueueAction
;     sends it to ExecMonsterAction before it ever reaches the no-pending-
;     action arm, so it never passes RandCharAction; Ot6UnctlMark hooks into
;     ExecMonsterAction's head as well, and the script's plain Fight then
;     arrives here like anyone else's (battle_retaliate_script.lua).  A
;     SwdTech the script picks instead carries no dump, as no non-Fight
;     command does.
;
; WHO DOES NOT: a Rage.  Berserk, muddle, charm and the Colosseum can pick
; Rage for GAU (RandCharAction's tables allow it), and a beast's Battle or
; physical Special then runs through FightAttack; Ot6FightBoost's queued-Rage
; test stands ahead of this call, so a raging turn never dumps and the bank
; and the retaliation tally wait, as they do for a possessed Gau's every turn
; (kit-gau.md §6.2).
;
; jsr from Ot6FightBoost and Ot6UmaroRetaliate, each inside its counterattack
; guard, for a character, and only once it has established that nobody
; bought a boost for this action.  a8/i16, x = the attacker's entity offset.
; Clobbers A, leaves the caller's a8.

.proc Ot6Retaliate
        .a8
        .i16
        lda     f:$7e0000+OT6_UNCTL     ; is the engine driving ANYONE?  This
        beq     out                     ;   whole-byte test first, because on
                                        ;   every ordinary turn of every
                                        ;   ordinary battle it answers no in
                                        ;   one long load and a branch
        and     $3018,x
        beq     out                     ; ...and is this one of them?
        lda     OT6_BP_CLASS,x
        beq     out                     ; an empty bank spends nothing, and
                                        ;   must not eat the retaliation tally: the dump
                                        ;   waits for the first pip
        longa
        lda     f:$7e0000+OT6_HPMARK,x  ; where it stood when its own last
        beq     unhurt                  ;   turn ended (0 = it has not acted
        cmp     $3bf4,x                 ;   yet, so there is no line)
        bcc     unhurt                  ; it stands ABOVE the line
        beq     unhurt                  ; ...or exactly on it: nothing hurt it
        lda     $3bf4,x                 ; hurt.  The line moves to where it
        sta     f:$7e0000+OT6_HPMARK,x  ;   stands NOW, so one hurt buys one
        shorta0                         ;   dump and the next needs a new hit
        lda     OT6_BP_CLASS,x
        cmp     #$04
        bcc     spend
        lda     #$03                    ; the spend caps at 3 (Ot6Boost's own
                                        ;   ceiling) while the bank caps at 5
spend:  sta     OT6_BOOST_REVEALED,x    ; Ot6ActionEnd charges exactly this
        rts
unhurt: shorta0
out:    rts
.endproc

; ------------------------------------------------------------------------------

; [ the engine, not the player, is choosing this character's action ]

; #236.  jsl from the head of RandCharAction (battle_main.asm), vanilla's
; own "select berserk/zombie/muddled/charmed/colosseum action".  That one
; site is reached from QueueAction's no-pending-action arm, which a player-
; driven character never takes (their queued command leaves $32cc valid),
; and which Dance, Rage and Magitek peel off before it -- so it is exactly
; the set the owner named, plus Umaro, whom CheckPlayerAction refuses a
; window by name and who therefore arrives here with every other arm
; declined.
;
; #238.  And jsl from the head of ExecMonsterAction, the other place
; vanilla chooses an action FOR an entity: a character with an AI script
; ($3255,x valid -- CYAN in the Doma courtyard defence, any set piece that
; drives a party member from a script) is sent there by QueueAction's
; character arm before the no-pending-action arm is ever reached, so it
; never passes RandCharAction.  CheckPlayerAction refuses such a character
; a window at its own ai-script test, ahead of Ot6UnctlClear, so the flag
; stands for as long as the script drives.  Monsters reach that head on
; every action of theirs and are ignored by the test below, at the cost of
; one jsl.
;
; a8 at both call sites; A is dead at each (RandCharAction's first
; instruction is `txa`, ExecMonsterAction's is `longa`) but is preserved
; anyway, along with every flag.  x = the entity whose action is being
; chosen; monsters are ignored.  Index width is the caller's and is not
; touched.

.proc Ot6UnctlMark
        .a8
        php
        longa
        pha
        shorta0
        .a8
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     out             ; monsters have no bank
        lda     $3018,x
        ora     f:$7e0000+OT6_UNCTL
        sta     f:$7e0000+OT6_UNCTL
        jsl     Ot6UnctlGift    ; #538: a Portrait gift waits for the player
out:    longa
        pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ ...and the player has this one back ]

; #236, the other side of the same vanilla decision: jsl from
; CheckPlayerAction at the instruction that opens the battle menu, which is
; reached only after every refusal (monster, Umaro, ai script, colosseum,
; untargetable, seized/charmed, and CheckStatus's dead/petrified/zombie/
; asleep/muddled/berserked/dancing/hidden/raging list) has declined.
;
; Clearing HERE rather than in Ot6ActionEnd is what keeps a cured status
; from leaving a dump armed: the flag says who decided the action last,
; and the window opening is the moment the answer changes back.
;
; a8 at the call site, A dead (the caller jumps straight into the menu);
; preserved anyway.  x = the character.

.proc Ot6UnctlClear
        .a8
        php
        longa
        pha
        shorta0
        .a8
        txa
        cmp     #$08
        bcs     out
        lda     $3018,x
        eor     #$ff
        and     f:$7e0000+OT6_UNCTL
        sta     f:$7e0000+OT6_UNCTL
        lda     f:Ot6CharBitTbl,x       ; #538: a gift Relm gave that waited
        and     f:$7e0000+OT6_GIFT      ;   out the engine's turns (Muddle,
        beq     out                     ;   Berserk, a dance, a rage) is
        lda     f:$7e0000+OT6_BOOST_REVEALED,x ; pending again now that the
        bne     out                     ;   player has the window, so its
        inc     a                       ;   arrow shows (#538 review)
        sta     f:$7e0000+OT6_BOOST_REVEALED,x
        lda     f:$7e0000+$3204,x
        ora     #$80                    ; the spell prices fold the raise
        sta     f:$7e0000+$3204,x
out:    longa
        pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a provoked Umaro dumps on whichever arm the roll picks ]

; #237.  jsl from the head of _163b (battle_main.asm), the chooser Cmd_06
; sends Umaro to instead of FightAttack.  Only the last of UmaroAttackTbl's
; four slots is FightAttack, so a dump that hooked into Ot6FightBoost alone
; reached his plain swing and none of Throw, Storm or Charge; arming it
; here, before the roll, reaches all four.
;
; What each arm then buys with it is that arm's own business, and it is
; not one thing:
;   * FightAttack: swings, through Ot6FightBoost, which finds the pending
;     byte already set and spends it.
;   * Charge and Storm: the damage multiplier, through Ot6BoostDmg.  Charge
;     executes as command $23 and Storm as command $02 with $b6 = $54,
;     neither on that proc's exempt list.  Its tier test asks the queued
;     command first, and an engine-driven character's queue holds
;     command/attack $0000: not a fold command, so the queued $00 is never
;     read as Fire (see the header of Ot6BoostDmg).
;   * Throw: extra throws, through Ot6ThrowBoost below.  Throw runs its
;     damage roll with x = the thrown ally (UmaroAttack_00's `tyx` after
;     BitToTargetID), so Ot6BoostDmg reads the ally's pending byte there,
;     not Umaro's, and can deliver nothing.
;
; The same two guards as Ot6FightBoost, in the same order: a counterattack
; (ExecRetal's $b1.0) never boosts, and a pending byte someone already set
; is left alone.  Cmd_06 established that this is a character (`cpy #$08`)
; before it tested the name, so there is no monster test here.
;
; a8/i16 at the site, y = Umaro's entity offset, x dead (ExecCmd's command
; index); x is preserved anyway.  A is clobbered, and is dead: _163b's own
; first instruction is `stz $fe`.

.proc Ot6UmaroRetaliate
        .a8
        .i16
        phx
        tyx
        lda     $b1
        lsr
        bcs     done
        lda     OT6_BOOST_REVEALED,x
        bne     done
        jsr     Ot6Retaliate
done:   plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a dumped Throw throws again, once per pip ]

; #237.  jsl from UmaroAttack_00 (battle_main.asm) once it has an ally to
; throw, immediately before its `jsr RandBit`.  One extra throw per pending
; pip goes into $3a70, the multi-attack count ExecAttack's tail consumes
; (`dec $3a70 / bmi / pea ExecAttack-1`), so a 3-pip dump is four throws:
; the landed-hit ladder of a one-weapon Fight, which is what a dump buys
; everywhere else.  $3a70 is 0 here -- InitGfxScript cleared it for this
; action and nothing on Throw's path writes it -- and this site runs once
; per action: the loop re-enters ExecAttack, never the arm.  When no ally
; can be thrown, UmaroAttack_00 falls back to Charge before this site, and
; Charge takes the multiplier alone.
;
; No multiplier stacks on this: the pending byte Ot6BoostDmg would read is
; the thrown ally's, which nobody armed.
;
; a8/i16, y = Umaro's entity offset.  A holds the candidate mask RandBit is
; about to consume and is preserved; x is dead (the ally scan's index).

.proc Ot6ThrowBoost
        .a8
        .i16
        pha
        lda     OT6_BOOST_REVEALED,y
        beq     done
        clc
        adc     $3a70
        sta     $3a70
        jsl     Ot6PassesAdded  ; #545: throws stay on the aim (ot6_passes.asm)
done:   pla
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ fold a boosted spell to its higher tier, at action-queue time ]

; called from CreateAction after GetMPCost banked the BASE spell's mp
; into $3620 and just before $3a7a (command | attack << 8) is written
; into the queue. a boosted character's tiered spell is queued as its
; -ra/-ga tier: every execution path then uses the higher tier's own
; record for name, animation, and power. pending 1 = one tier up, 2-3 =
; two. x = the actor's entity offset (CreateAction's own indexing),
; y = the queue slot (already doubled). preserves a/x/y.
;
; ---- the folded tier is also priced as that tier ----
;
; BP buys tempo.  MP buys power.  The fold re-prices what it queued, from
; the tier's own MagicProp record and through the same relic arithmetic the
; learned path uses (Ot6SpellMP below), so a folded cast costs full MP for
; its tier rather than the base spell's MP.  This happens at queue time, on
; the same A the queue consumed, so it does not depend on any menu-side
; recheck having run first.  Ot6FoldPrices keeps the displayed price
; agreeing with it.
;
; ---- and a spell that cannot fold pays the escalation instead ----
;
; #219: every boosted ability but Fight costs escalating MP.  A spell outside
; the tier families has no tier to buy, so its boost buys Ot6BoostDmg's
; x2/x4/x8 and its price takes x2.5 per level (Ot6BoostPriceFor).  Lore ($0c)
; reaches this proc with the real lore id in $3a7b, the id MagicProp is
; indexed by, so one arm serves magic, x-magic and lore.
;
; ---- a summon is priced by the menu list, not here ----
;
; Summon ($19) is not in the gate (#251).  Its charge is the esper row's list
; cost, row 0 byte 3, which GetMPCost's summon arm reads (battle_main.asm:
; 13318 -> @4f24) into the A this proc sees.  Ot6FoldPrices writes that byte
; through Ot6MagicPrice, so it already holds the boosted price (Ot6BoostPriceFor), and
; it cannot be stale here: Ot6Boost re-prices it on the L/R edge itself
; (Ot6RecheckMagic), and the bank is frozen from the confirm on
; (Ot6CommittedSlot).  A second pricing here would also have to honour
; vanilla's free Mimic (next paragraph).  (The arm that used to sit here
; tested $3a7b as an esper index, but FixPlayerAttack has already added the $36 record
; offset, so it never ran; probe_summon_price (deleted in bd50a973; last
; version at ed2aa51d) measured the list price
; being the whole charge.)
;
; ---- a mimic's copy folds but is never priced ----
;
; Mimic copies the action and not the price (mp-economy.md).  Vanilla makes
; the copy free twice: mimicreplace overwrites the mimic's own queue slot,
; whose cost was queued as command $12's 0, and the one copy it queues
; afresh -- an x-magic's second spell -- reaches here through CreateAction
; with $b1.6 set, which GetMPCost clears (`trb $b1`) and prices 0.  This
; proc re-priced that second spell from the mimic's pending boost anyway: a
; boost-1 Mimic of an x-magic Fire + Drain was charged Drain's 38, of Drain +
; Fire the folded Fire 2's 20 (#260, battle_mimic).  So CreateAction
; reads $b1.6 before GetMPCost clears it and hands it here as the V flag of
; the P this proc's own php pushes ($02,s after the pha): with V set the
; tier still folds, since the boost buys the tier on a tier-family spell
; whoever casts it (Ot6MimicFold does the same for the copy mimicreplace
; writes itself), and the price is left at GetMPCost's 0.
;
; ---- the counterattack guard cannot use the global "counter executing" flag ----
;
; GetMPCost's character arm reads the caster's spell-list cost byte
; (battle_main.asm:13296), already moved to the folded tier's price by
; Ot6FoldPrices when the boost went up, so a stale early-out here would
; leave the folded price standing on an unfolded spell.
;
; $b1.0 ("a counterattack is executing") is global: ExecRetal sets it for
; its whole run (:12676) and an ordinary action can be queued while it is
; set.  The guard instead compares the queue slot just written (y/2)
; against the actor's own counterattack pointer $32cd,x, written by
; CreateRetalAction (:13211) and left untouched by CreateNormalAction
; (:13228) -- only a real counterattack matches.  It compares on every
; queue, not only while $b1.0 is up: a RunicBlade's bounce
; (ot6_runicblade.asm) is a counter queued from CheckRetal at the end of an
; ordinary action, with $b1.0 clear, and must not fold on a pending boost
; Celes may have raised in her open menu.
;
; Untaught tiers still fold: a borrowed Fire folds to Fire 3 whether or not
; the caster ever learned Fire 3.  The price must come from MagicProp
; rather than the caster's own list for that reason: an unlearned row's
; list cost is 0 (AddToSpellList_01, battle_main.asm:14553, `clr_a / sta
; ($f4),y`), so pricing the fold off the list would make every untaught
; tier free.

OT6_VANISH_SPELL = $26          ; ATTACK::VANISH (#469: reach on the party only)

.proc Ot6QueueFold
        .a8
        php                     ; caller widths vary: pin our own
        longi
        .i16
        pha
        ; A counterattack must not fold: no ActionEnd ever charges what a
        ; counter queues (ai counter scripts, a raged gau's, route through
        ; CreateAction), so its fold would be free.  The test is whether THIS
        ; action is the counterattack, not whether one is running -- see the
        ; header paragraph above.  y/2 is the command-list pointer this call
        ; is queueing, and CreateRetalAction has already written that pointer
        ; to the actor's counterattack slot $32cd,x (battle_main.asm:13211);
        ; CreateNormalAction writes $32cc,x instead (:13228), so the two
        ; never match for an ordinary action.
        tya                     ; the queue slot, pointer * 2
        lsr                     ;   -> the pointer just queued
        cmp     $32cd,x         ; the actor's pending counterattack pointer
        jeq     @keep           ;   the same: this action IS the counter
@cmd:   jsl     Ot6FoldUnmark   ; a mark left by a fold that never ran
        lda     $3a7a           ; command
        ; #463: OT6_SPELLNONE belongs to a Magic, Lore or X-Magic turn, set
        ; at its queue and cleared at its Ot6ActionEnd.  An entry lost before
        ; it reached $3820 (a fall, a petrify, a sleep: no turn end ran)
        ; would leave it set into the caster's next turn, whose boost the
        ; turn end would then drop after it bought (a free boosted Fight).
        ; Any other battle-menu command a character queues ($00-$1D) starts
        ; a turn the bit must not speak for: clear it here.  Not the
        ; engine's own follow-ups ($1E and up), which a turn queues while it
        ; runs: Scan's text is Cmd_27, queued for the caster before its turn
        ; ends (clearing on it spent the 3-BP boost of a Scan aimed at the
        ; party, battle_study stage 1 at shift 8 on d4736400's chain).
        cmp     #$1e
        bcs     @spcmd
        cmp     #$02
        beq     @spcmd
        cmp     #$0c
        beq     @spcmd
        cmp     #$17
        beq     @spcmd
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     @spcmd          ; monsters hold no mark
        lda     $3018,x
        eor     #$ff
        and     f:$7e0000+OT6_SPELLNONE
        sta     f:$7e0000+OT6_SPELLNONE
@spcmd: lda     $3a7a
        cmp     #$09            ; #469: NoiseBlaster buys nothing with a
        bne     @nottool        ;   boost (Ot6ToolNoBoost: its status lands
        txa                     ;   at hit rate 255 wherever it can land),
        cmp     #$08            ;   and is priced flat (Ot6ToolPrice) for it
        jcs     @keep
        lda     $3a7b
        jsl     Ot6ToolNoBoost
        jcc     @keep
        jsl     Ot6KeepBoost
        jmp     @keep
@nottool:
        cmp     #$0a            ; v0.45: a Blitz that moves no number by the
        bne     @notblitz       ;   multiplier (Mantra: Ot6SpellNoNumber) buys
        txa                     ;   nothing; a boost raised on the command
        cmp     #$08            ;   window before the list opened is dropped,
        jcs     @keep           ;   as a Lore's is.  It is priced flat
        lda     $3a7b           ;   (Ot6BlitzPrice).  $3a7b is the attack id
        cmp     #$08            ;   ($5d-$64); a raw index 0-7 is mapped
        bcs     :+
        adc     #$5d
:       jsl     Ot6SpellNoNumber
        jcc     @keep
        jsl     Ot6KeepBoost
        jmp     @keep
@notblitz:
        cmp     #$1d            ; #469: a MagiTek beam that moves no number
        beq     @spsum          ;   (Confuser, X-fer) buys nothing either;
        cmp     #$19            ; #463: nor a summon that moves none (its
        bne     :+              ;   price is the list's, Ot6MagicPrice's
@spsum: txa                     ;   base for it)
        cmp     #$08
        jcs     @keep
        lda     $3a7b
        jsl     Ot6SpellNoBoost
        jcc     @keep
        jsl     Ot6KeepBoost
        jmp     @keep
:       lda     $3a7a
        cmp     #$02
        beq     @cmdok          ; $02 magic
        cmp     #$17
        beq     @cmdok          ; $17 x-magic
        cmp     #$0c
        jne     @keep           ; $0c lore (not $19 summon: see the header)
@cmdok: txa                     ; width-neutral character test
        cmp     #$08
        jcs     @keep           ; monsters never boost
        ; #463: does this turn's boost buy anything?  A spell buys nothing
        ; when Ot6SpellNoBoost says so, or when it is Scan aimed at no
        ; monster (@scan).  The turn's verdict is OT6_SPELLNONE, which
        ; Ot6ActionEnd reads once, after the turn's last spell, and drops the
        ; pending boost on before any charge.  An X-Magic's two spells share
        ; one pending boost, its first queued as Magic ($02) and its second
        ; as $17: the first (or a Magic or Lore, the turn's one spell) sets
        ; the verdict, and the second clears it if it buys, so the boost is
        ; dropped only when neither spell buys.
        lda     $3a7b
        cmp     #OT6_ANALYZE_SPELL
        bne     :+
        lda     $b9             ; Scan: aimed at a monster, it reads
        beq     @spnone         ;   (Ot6Analyze); at the party, nothing
        bra     @spbuy
:       cmp     #OT6_VANISH_SPELL
        bne     :+
        lda     $b9             ; #469: Vanish reaches allies only
        bne     @spnone         ;   (Ot6SpellReach): at a monster, nothing
        bra     @spbuy
:       jsl     Ot6SpellNoBoost
        bcs     @spnone
@spbuy: lda     $3018,x
        eor     #$ff
        and     f:$7e0000+OT6_SPELLNONE
        sta     f:$7e0000+OT6_SPELLNONE
        bra     @spmark
@spnone:
        lda     $3a7a
        cmp     #$17            ; X-Magic's second: the first's verdict
        beq     @spmark         ;   stands
        lda     $3018,x
        ora     f:$7e0000+OT6_SPELLNONE
        sta     f:$7e0000+OT6_SPELLNONE
@spmark:
        lda     $3a7b
        cmp     #OT6_VANISH_SPELL
        bne     :+
        lda     $b9             ; #469: Vanish aimed at a monster reaches
        beq     @fold           ;   nobody: priced as itself (@scan)
        jmp     @scan
:       cmp     #OT6_ANALYZE_SPELL
        bne     @fold
        lda     $b9             ; Scan aimed at no monster: see @scan
        bne     @fold
        jmp     @scan
@fold:  jsl     Ot6FoldSteps    ; pending boost -> OT6_SCR_BIT tier steps
        beq     @keep           ; unboosted: nothing to fold and nothing to
                                ;   escalate
        lda     $3a7b
        cmp     #$99            ; Step Mine, the one spell in the game whose
        beq     @keep           ;   price is not MagicProp's: battle init
                                ;   derives it from the play clock straight
                                ;   into the list row (battle_main.asm:14670)
                                ;   and there is nothing here to re-derive it
                                ;   from, so it stays vanilla on both surfaces
        lda     $3a7b           ; attack id: the real spell or lore id
        jsl     Ot6InFoldTbl    ; carry set = a tier family (A preserved)
        bcc     @escalate
        jsl     Ot6FoldTier     ; -> the tier this boost buys
        cmp     $3a7b
        beq     @keep           ; a tier the caster already owns: only heads
                                ;   fold, and Ot6BoostDmg gives a non-head no
                                ;   multiplier, so neither its id nor its price
                                ;   moves
        sta     $3a7b           ; queue the folded tier
        jsl     Ot6TierSpread   ; Haste2, Slow 2: on the whole side aimed at
        jsl     Ot6FoldMark     ; Terra's fourth fold: mark it, so the
                                ;   boost that bought the tier does not also
                                ;   buy Ot6BoostDmg's multiplier
        xba                     ; (park it: the mimic test needs A)
        lda     $02,s           ; the caller's P, pushed by the php above
        and     #$40            ;   V: a mimic's copy (CreateAction, #260)
        bne     @keep           ;   buys the tier and keeps GetMPCost's 0
        xba
        jsl     Ot6SpellMP      ; and price it as that tier.  x is still
        sta     $3620,y         ;   the actor, y still the queue slot, so this
        bra     @keep           ;   overwrites the base cost :13249 just banked
@escalate:
        ; #463: a spell or lore the boost buys nothing on (Ot6SpellNoBoost)
        ; is allowed no boost, so its price does not escalate: Ot6MagicPrice,
        ; below, prices it as itself.  A pending raised on the command window
        ; before the list opened is dropped at the turn's end (OT6_SPELLNONE,
        ; marked at @cmdok).
@mult:
        ; not a tier family: boost buys this cast Ot6BoostDmg's x2/x4/x8, so
        ; the price escalates with it (#219).  Re-derived here, on the same A
        ; the queue consumes, so the charge does not depend on the menu-side
        ; recheck (Ot6FoldPrices) having run first -- the same rule the fold
        ; above keeps.  Both arrive at one number because both walk
        ; MagicProp -> Ot6SpellMP -> Ot6BoostPriceFor.
        lda     $02,s           ; but a mimic's copy is free at every boost
        and     #$40            ;   (#260): its boost buys the multiplier and
        bne     @copy           ;   GetMPCost's 0 stands
        lda     $3a7b           ; the attack id again
        jsl     Ot6MagicPrice   ; Ot6SpellMP then Ot6BoostPriceFor, the price
                                ;   authority the list stamps with (and
                                ;   Strago's study at 99, #432)
        sta     $3620,y
        bra     @keep
@copy:  lda     $3a7b           ; a copied X-Magic's second spell: an Ultima
        jsl     Ot6FoldMark     ;   takes no multiplier here either
@keep:  pla
        plp
        rtl
@scan:  ; Scan aimed at no monster reads nothing (Ot6Analyze), at any boost,
        ; so its boost buys nothing (guidelines "boost pays once"): @cmdok
        ; marked the turn (OT6_SPELLNONE), so Ot6ActionEnd drops the pending
        ; boost before any charge unless an X-Magic's other spell buys with
        ; it; and the cast is priced as plain Scan, not the boosted price (or
        ; the study's 99) the list's cost byte held at the confirm.
        ; Vanish aimed at a monster is served the same way (#469: its boost
        ; buys reach on the party only).
        lda     OT6_BOOST_REVEALED,x
        beq     @keep           ; unboosted: plain Scan already
        lda     $02,s           ; a mimic's copy keeps GetMPCost's 0 (#260)
        and     #$40
        bne     @keep
        lda     $3a7b           ; Scan or Vanish
        jsl     Ot6SpellMP      ; its own price, relics included
        sta     $3620,y
        bra     @keep
.endproc

; ------------------------------------------------------------------------------

; [ a boosted mimic's copy of a tier-family spell folds, free ]

; #260.  jsl from mimicreplace (battle_main.asm), right after it copies the
; mimicked command/attack/targets over the mimic's own queue slot.  That copy
; never passes CreateAction, so Ot6QueueFold never sees it, and it keeps the
; slot's queued cost: command $12's 0.  The copy's boost still has to buy
; what a boost buys on that action.  Everything but a tier-family head gets
; it without help (Ot6BoostDmg's multiplier, Fight's swings, a ladder), but
; a tier-family head buys its tier, and Ot6BoostDmg gives a family spell no
; multiplier because the fold is its purchase: a boosted Mimic of a plain
; Fire spent its pips and cast plain, unmultiplied Fire (battle_mimic,
; 3 pips for 173 damage against 174 unboosted).  This is the fold alone, on
; Ot6QueueFold's own gate and table, with no price: the mimic copies the
; action and not the price at every boost (mp-economy.md).  A copy the
; source already folded (Fire 2) is not a head and stays, the same answer a
; direct cast of an owned tier gets.
;
; a8, either index width; x = the actor's entity offset, y = the queue slot
; (mimicreplace's own).  Preserves A, x and y.

.proc Ot6MimicFold
        .a8
        php
        longi
        .i16
        pha
        lda     $3420,y         ; the copied command: Ot6QueueFold's gate
        cmp     #$02
        beq     @cmdok          ; $02 magic
        cmp     #$17
        beq     @cmdok          ; $17 x-magic (an x-magic's first spell is
                                ;   queued as $02; this is the belt)
        cmp     #$0c
        bne     @keep           ; $0c lore (no lore id is in the table)
@cmdok: txa
        cmp     #$08
        bcs     @keep           ; monsters never mimic, or boost
        jsl     Ot6FoldSteps    ; pending boost -> OT6_SCR_BIT tier steps
        beq     @keep           ; unboosted: the copy stands
        lda     $3421,y         ; the copied attack id
        jsl     Ot6FoldTier     ; a head folds; anything else comes back as is
        cmp     $3421,y
        beq     @mark           ; no fold: the copy keeps its aim too
        sta     $3421,y
        jsl     Ot6TierSpreadQueued ; Haste2, Slow 2, Ultima: the whole side
@mark:  jsl     Ot6FoldMark     ; a copy's Ultima takes no multiplier, folded
                                ;   here or copied as Ultima (a fold's of the
                                ;   source's, or one off a Ragnarok's list)
@keep:  pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a boost that buys nothing is never charged ]

; #450, #461, #463: the one drop.  The pending boost goes back to 0 while it
; is still only pending, before Ot6ActionEnd charges anything, so the turn
; ends as an unboosted one: the bank untouched, the turn's regen pip earned,
; and the caster's folded prices falling back (vanilla's "recheck enabled
; magic" request, which Ot6ActionEnd's spend arm also makes).  Never a
; refund: nothing has been charged when this runs.  Its callers:
;   * Ot6FizzleDropBoost: a costed action the pool cannot pay (#450);
;   * Ot6MimicKeep, Ot6MimicStealNone: a Mimic's copy that cannot use its
;     boost (#461);
;   * actions that never have a boost reward, where a boost was raised on
;     the command window before the row was picked (#463; Ot6Boost refuses R
;     on such a row, Ot6RowNoBoost): an Item that moves no number
;     (Ot6ActionEnd, Ot6ItemNoBoost, the Gravity Rod's Quartr included,
;     #469), a Magic, Lore or X-Magic turn none of whose spells moves one,
;     Scan aimed at the party and Vanish at a monster included (Ot6ActionEnd,
;     on Ot6QueueFold's OT6_SPELLNONE verdict), a summon or MagiTek beam that
;     moves none (Ot6QueueFold; both Ot6SpellNoBoost), NoiseBlaster
;     (Ot6QueueFold, Ot6ToolNoBoost), Revert (Ot6RevertTake), and
;     Row, Def., Leap, Control and Possess (Ot6CmdNoBoost);
;   * a Sketch whose drawn attack moves no number (Ot6SketchNoBoost, #469:
;     only the draw can tell);
;   * an action that never ran (#346, Ot6ActionEnd's NOACTION arm) or never
;     began: a Rage start the pool cannot pay (Ot6RageStartGate), a Jackpot
;     or Master's Mark whose boost was taken back under three after the pick
;     (Ot6JackpotDice, Ot6MastersMark), an engine-picked Morph
;     (Ot6MorphTake).  Those write the byte themselves.  (A Dance start that
;     stumbles off its roll spends its boost, #473: Ot6DanceStumble.)
; An action whose boost turns out useless only when it resolves (a Steal on a
; body already robbed, Appraise or Scan with one body standing) spends it:
; the menu could not know (the owner, #463).
;
; a8, either index width; x = the character's entity offset; db=$7e.
; Preserves x and y; clobbers a.
.proc Ot6KeepBoost
        .a8
        lda     #$00
        sta     OT6_BOOST_REVEALED,x
        lda     $3204,x
        ora     #$80            ; the "recheck enabled magic" request
        sta     $3204,x
        rtl
.endproc

; [ a character loses the turn: the points raised for it go back ]
;
; jsl from CancelAction (battle_main.asm), where vanilla closes the window of
; a character who cannot act, after each action's animation: fallen,
; petrified, a zombie, asleep, muddled, berserk, held (Seize), charmed,
; hidden or thrown out of the fight, or whose Control ended.  Points raised
; with R and no command chosen had nobody to take them back, so a character
; felled at the open window kept the glow and the arrow, and after a revive
; the next command opened already boosted.  The bank never paid for them
; (Ot6ActionEnd charges it), so dropping the pending boost returns every one;
; a Makeup's gift is raised again when the window next opens (Ot6UnctlClear).
; Left alone:
;   * a command already chosen (Ot6CommittedSlot: in the command list or the
;     confirm ring; a Jump in the air among them).  Its tier was bought with
;     these points.  A fall, a petrify or a sleep empties the list before
;     this runs (RemoveAllActions, AfterAction2), so a command lost that way
;     is no longer committed and its points go back here too;
;   * the character's own action still resolving (OT6_BPMARK's begun bit: the
;     caster a counter or a reflected spell fells): Ot6ActionEnd charges it.
;
; a8, either index width; x = the character's entity offset; db=$7e.
; Preserves x and y; clobbers a.
.proc Ot6LostTurn
        .a8
        lda     OT6_BOOST_REVEALED,x
        beq     @out
        php
        longi
        .i16
        txa
        lsr                     ; the character slot
        jsr     Ot6CommittedSlot
        bcs     @keep
        lda     f:Ot6CharBitTbl,x
        and     f:$7e0000+OT6_BPMARK
@begun: bne     @keep           ; (mutant_rom.py's seam: +0 the bne)
        jsl     Ot6KeepBoost
@keep:  plp
@out:   rtl
.endproc

; [ the fight is decided: every point raised and not used goes back ]
;
; Points raised with R and never spent kept their glow and their arrow after the
; last enemy fell: to the fade at a victory, and on the raft through the whole
; scene after Ultros.  The bank never paid for them, so dropping the raise
; returns them, as at a lost turn.  Called
;   * at the head of WinBattle, before the victory's animation, and from
;     _c24903, which closes the menus at every ending (Ot6FightOver);
;   * by Cmd_2a for each character who has run (Ot6RanAway);
;   * by Cmd_23 for a scene that ends the fight (Ot6SceneEnds): the battle
;     events whose scripts end the battle, or kill everyone left, right after
;     them.  The others are in the middle of a fight that goes on (Vargas's $07
;     and $08, when SABIN comes; Ultros's $16, RELM's) and touch nothing.
; A command chosen and not begun will never run now, so its points go back too.
; An action under way (OT6_BPMARK's begun bit) is left to Ot6ActionEnd: a
; counter's scene can come inside it.
; The command window can stand open for seconds after that (on the raft), so R is
; refused from here on (OT6_NOFOE's bit 7).  And an ending that is only lines and a
; death calls nothing over: while no enemy stands, and none is on its way, nothing
; raised is shown (its bit 0: Ot6NoFoeSet, Ot6FoeComing; a change of waves shows it,
; #593).  A list left open as it is decided is priced again at what is left
; (Ot6FightOverAll_ext, #595).
;
; a8, either index width, db = $7e.  Preserve x and y; clobber a.
.proc Ot6FightOver
        .a8
        phx
        php
        longi
        .i16
        lda     #$80
        tsb     OT6_NOFOE       ; and no more are raised (Ot6Boost)
        sta     OT6_PK_FORCE
        jsl     Ot6FightOverAll_ext     ; (ot6_listover.asm)
        plp
        plx
        rtl
        .res    7, $ff          ; (the loop's bytes it replaced: bank $f0
                                ;   after it keeps its place)
.endproc

; x = the character's entity offset
.proc Ot6RanAway
        .a8
        lda     OT6_BOOST_REVEALED,x
        beq     @out
        lda     f:Ot6CharBitTbl,x
        and     OT6_BPMARK
        bne     @out
        jsl     Ot6KeepBoost
@out:   rtl
.endproc

; $b6 = the battle event
.proc Ot6SceneEnds
        .a8
        phx
        php
        longi
        .i16
        ldx     #.loword(Ot6SceneEndsEnd-Ot6SceneEndsTbl-1)
@sceneid:                       ; (mutant_rom.py's seams: the load, the beq)
        lda     $b6
:       cmp     f:Ot6SceneEndsTbl,x
@scenetest:
        beq     @ends
        dex
        bpl     :-
        bra     @out
@ends:  jsl     Ot6FightOver
@out:   plp
        plx
        rtl
.endproc
Ot6SceneEndsTbl:
        .byte   $04,$09,$0a,$0d,$11,$12,$13,$14,$15,$17,$18,$19,$1a,$1c,$1d,$1e
Ot6SceneEndsEnd:

; [ a command with no boost reward: the boost raised for it is dropped ]
;
; #463.  jsl from the heads of Cmd_0e (Control), Cmd_11 (Leap), Cmd_14 (Row),
; Cmd_15 (Def.) and Cmd_1c (Possess).  None of them moves a number or reads a
; boost (none is in Ot6BoostDmg's reach: no damage), so a boost raised on the
; command window before one was picked buys nothing and is dropped before
; Ot6ActionEnd charges it (Ot6KeepBoost), as Ot6RevertTake drops Revert's.
; The command window cannot refuse R for them: R there raises a boost for
; whatever is picked next.
;
; a8, either index width (the command handlers run i8); y = the actor's
; entity offset, db=$7e.  Preserves x and y; clobbers a.
.proc Ot6CmdNoBoost
        .a8
        tya                     ; width-neutral character test
        cmp     #$08
        bcs     @out            ; a monster has no bank
        lda     OT6_BOOST_REVEALED,y
        beq     @out            ; nothing raised: nothing to drop
        phx
        tyx
        jsl     Ot6KeepBoost
        plx
@out:   rtl
.endproc

; [ can a boost buy anything on this spell?  (#463) ]
;
; A spell's boost buys a tier (Ot6InFoldTbl: the families, and Break's
; chips), Scan's breadth and study (Ot6Analyze), reach (Ot6InReachTbl, #469:
; the single-target statuses and cures), or Ot6BoostDmg's multiplier.
; The multiplier moves a number only when the record has one: a power of 0
; (Rflect, Vanish, Dispel, Stop, Mute, Quick, X-Zone, Doom...) has none, and a
; fraction of HP/MP (+$04 bit 7: Demi, Quarter, a revival) is replaced by
; CalcDmgRatio's per target, so the multiplier never reaches it.  Such a spell
; buys nothing at any boost, and the menu knows it.  The same test serves a
; lore and an esper's summon (its MagicProp record, index + $36).
;
; in: A = the spell id.  out: carry set = no boost reward.  a8, either index
; width; preserves A, X and Y.
.proc Ot6SpellNoBoost
        .a8
        php
        longi
        .i16
        pha
        phx
        cmp     #OT6_ANALYZE_SPELL
        beq     @buys           ; Scan: breadth, and Strago's study
        jsl     Ot6InFoldTbl    ; a tier, or Break's chips (A preserved)
        bcs     @buys
        jsl     Ot6InReachTbl   ; #469: a single-target status or cure,
        bcs     @buys           ;   whose boost buys reach (A preserved)
        plx
        pla
        plp
        jml     Ot6SpellNoNumber ; the number itself
@buys:  plx
        pla
        plp
        clc
        rtl
.endproc

; [ does this attack move no number?  (#469) ]
;
; Ot6SpellNoBoost's last question on its own, for a caller to whom the
; Magic-gated rewards do not apply (Ot6SketchNoBoost: a sketch keeps command
; $0d, so no fold, no OT6 Break chips and no reach): a fraction of HP/MP
; (MagicProp +$04 bit 7), a power of 0, or an attacker special effect that
; writes the number after the multiplier (v0.45: Revenge, Blow Fish, Pearl
; Wind, Step Mine and Exploder took a boost and dealt their own number; so
; did SABIN's Mantra, a Blitz).
; in: A = the attack id.  out: carry set = no number.  a8, either index
; width; preserves A, X and Y.
.proc Ot6SpellNoNumber
        .a8
        php
        longi
        .i16
        pha
        phx
        longa
        and     #$00ff
        pha
        asl
        asl
        asl                     ; id * 8
        sec
        sbc     $01,s           ; id * 7
        asl                     ; id * 14, MagicProp's stride
        tax
        pla
        shorta0
        lda     f:MagicProp+4,x
        bmi     @none           ; a fraction of HP/MP
        lda     f:MagicProp+6,x
        beq     @none           ; no power: no number
        lda     f:MagicProp+9,x ; an attacker special effect that sets the
        jsl     Ot6OwnNumber    ;   number itself, after CalcDmg's multiplier
        bcs     @none           ;   (Exploder, Blow Fish, Pearl Wind, Step
                                ;   Mine, Revenge, Mantra: ot6_abilityfix.asm)
@buys:  plx
        pla
        plp
        clc
        rtl
@none:  plx
        pla
        plp
        sec
        rtl
.endproc

; [ can a boost buy anything on this item?  (#463) ]
;
; An Item's boost buys Ot6BoostDmg's multiplier (cmd $01 is outside its
; gate), or, on Magicite (special effect 1), a redraw (Ot6MagiciteKeep).  A
; consumable whose power is 0 (Antidote, Eyedrop, Soft, Remedy, Green Cherry,
; Echo Screen, Smoke Bomb, Warp Stone) or a fraction of max HP/MP (ItemProp
; +19 bit 7: Fenix Down, Holy Water, X-Potion, X-Ether, Elixir, Megalixir,
; Sleeping Bag, Tent) moves no number by it.  Equipment used from Item (a rod
; or shield, ItemProp +18 bit 7: it casts +18's low six bits and breaks) buys
; what its spell buys (Ot6SpellNoBoost, #469): the Gravity Rod's Quartr, a
; fraction, buys nothing; Fire 2 off a Fire Rod is multiplied.  Other
; equipment cannot be used from Item and is left alone.
;
; in: A = the item id.  out: carry set = no boost reward.  a8, either index
; width; preserves A, X and Y.
.proc Ot6ItemNoBoost
        .a8
        php
        longi
        .i16
        pha
        phx
        longa
        and     #$00ff
        asl                     ; id * 2
        pha
        asl
        asl
        asl
        asl                     ; id * 32
        sec
        sbc     $01,s           ; id * 30, ItemProp's stride
        tax
        pla
        shorta0
        lda     f:ItemProp,x
        and     #$07
        cmp     #$06
        beq     @cons
        lda     f:ItemProp+18,x ; equipment: does it cast from Item?
        bpl     @buys           ;   no: nothing to buy, nothing refused
        and     #$3f            ; the spell it casts
        jsl     Ot6SpellNoBoost
        bcs     @none
        bra     @buys
@cons:  lda     f:ItemProp+27,x
        cmp     #$01            ; Magicite: its boost buys a redraw
        beq     @buys
        lda     f:ItemProp+19,x
        bmi     @none           ; a fraction of max HP/MP
        lda     f:ItemProp+20,x
        beq     @none           ; no power: no number
@buys:  plx
        pla
        plp
        clc
        rtl
@none:  plx
        pla
        plp
        sec
        rtl
.endproc

; [ the row under an open list's cursor has no boost reward ]
;
; #463.  jsl from Ot6Boost's R arm: R does not raise a boost on a row that
; can buy nothing with it.  The rows the menu can name:
;   * the Magic list ($7bc2 = $0e): Ot6SpellNoBoost on the spell under the
;     cursor (row = scroll + cursor row, two columns; the caster's list at
;     $302c,y + 4, four bytes a row, the esper's row 0 skipped);
;   * the Item list ($0a): Ot6ItemNoBoost on the bag row under the cursor
;     ($2686, five bytes a row);
;   * SABIN's Blitz list ($30 with $6168 = 1, the same shell and rows, each
;     cell the blitz's attack id): Ot6SpellNoNumber on it (Mantra, whose
;     special effect sets the heal after the multiplier);
;   * Edgar's Tools ($30 with $6168 = 0, the tools shell's real-tools mode):
;     Ot6ToolNoBoost on the tool under the cursor (#469: NoiseBlaster, Air
;     Anchor is not: it hits), the shell's own row arithmetic (scroll +
;     cursor row, one column since #573, wItemList's three bytes a row at
;     $4005);
;   * the MagiTek list ($2a): Ot6SpellNoBoost on the beam under the cursor
;     (#469: Confuser, X-fer), the attack id the confirm queues: the cursor
;     cell (_c18491: row * 2 + column) + $83.  A cell empty for this rider
;     (DefaultMagitekAttackTbl's $ff) cannot be confirmed, so its answer
;     does not matter.
;   * the Lore list ($1b): Ot6SpellNoBoost on the lore under the cursor
;     (Condemned, Roulette, Big Guard, L.5 Doom, L.3 Muddle, Reflect???,
;     ForceField, Dischord, Sour Mouth, Pep Up, Rippler: no power, or Pep
;     Up's fraction; Revenge, Blow Fish, Pearl Wind, Step Mine, Exploder:
;     their special effect sets the number after the multiplier), the row the confirm queues (UpdateMenuState_1b's
;     _c183f7: scroll + cursor row, one column, four bytes a row from the
;     caster's list at $216a = the list's own $208e + $dc, the esper's row
;     and the 54 spells' before it; one row per lore, its byte the lore's
;     number 0-23, whose attack id is that + $8b; $ff on a row not offered).
; Filch and Bestow buy shields and pips since #469, so the thief list
; refuses nothing.  Everywhere else (the command window, before the action is
; picked) R stands.
;
; a8/i16, db=$7e; y = the active character's entity offset.  out: carry set
; = refuse.  Preserves x and y; clobbers a.
.proc Ot6RowNoBoost
        .a8
        .i16
        phx
        longa
        lda     $62ca
        and     #$0003
        tax                     ; x = the character slot
        shorta0
        lda     $7bc2
        cmp     #$0e
        jeq     @magic
        cmp     #$0a
        jeq     @item
        cmp     #$2a
        jeq     @magitek
        cmp     #$1b
        jeq     @lore
        cmp     #$30
        jne     @buys
        lda     $6168
        cmp     #$05
        beq     :+              ; Relm's list: Portrait refuses (#538)
        cmp     #$07
        beq     :+              ; the Rune Knight's: a blade row refuses (#563)
        cmp     #$02
        jcs     @buys           ; bushido, thief, Setzer, the colours: not a
                                ;   tool or a blitz
:       lda     $895f,x         ; scroll
        clc
        adc     $8967,x         ; + row: the list index (one column, #573)
        longa
        and     #$00ff
        pha
        asl
        clc
        adc     $01,s           ; * 3
        tax
        pla
        shorta0
        lda     $6168
        cmp     #$07
        bne     :+
        lda     $4005,x         ; the Rune Knight's row
        jsl     Ot6RuneNoBoost
        jcs     @none
        brl     @buys
:       cmp     #$05
        bne     :+
        lda     $4005,x         ; the painter's row
        jsl     Ot6PaintNoBoost
        jcs     @none
        brl     @buys
:       cmp     #$00
        bne     @blitz
        lda     $4005,x         ; the row's tool (item id)
        jsl     Ot6ToolNoBoost
        jcs     @none
        brl     @buys
@blitz: lda     $4005,x         ; the row's blitz (its attack id, $5d-$64)
        cmp     #$ff
        jeq     @buys           ; an empty cell cannot be confirmed
        jsl     Ot6SpellNoNumber
        jcs     @none
        brl     @buys
@magitek:
        lda     $8943,x         ; row
        asl
        clc
        adc     $893f,x         ; + column: the cell
        clc
        adc     #$83            ; the beam's attack id (CmdAttackOffsetTbl)
        jsl     Ot6SpellNoBoost
        bcs     @none
        bra     @buys
@lore:  lda     $891f,x         ; scroll
        clc
        adc     $8927,x         ; + cursor row: the lore row (one column)
        longa
        and     #$00ff
        asl
        asl                     ; four bytes a row
        clc
        adc     $302c,y         ; the caster's list
        tax
        shorta0
        lda     a:$00dc,x       ; the row's lore, 0-23 (the esper's row and
        cmp     #$ff            ;   the 54 spells' rows come first: $dc
        beq     @buys           ;   bytes); an empty row cannot be confirmed
        clc
        adc     #$8b            ; its attack id, the MagicProp record
        jsl     Ot6SpellNoBoost
        bcs     @none
        bra     @buys
@item:  lda     $8947,x         ; scroll
        clc
        adc     $894f,x         ; + cursor: the bag row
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
        lda     $2686,x         ; the item
        jsl     Ot6ItemNoBoost
        bcs     @none
        bra     @buys
@magic: lda     $8913,x         ; scroll
        clc
        adc     $891b,x         ; + cursor row
        asl                     ; two columns
        clc
        adc     $8917,x         ; + column: the spell row
        longa
        and     #$00ff
        asl
        asl                     ; four bytes a row
        clc
        adc     $302c,y         ; the caster's list
        tax
        shorta0
        lda     a:$0004,x       ; the spell id (row 0 is the esper's)
        jsl     Ot6SpellNoBoost
        bcs     @none
@buys:  plx
        clc
        rtl
@none:  plx
        sec
        rtl
.endproc

;
; [ can the caster pay for what one more point would buy?  (#555) ]
;
; The owner (#555, v0.47): "let's deny the boost rather than quietly step it
; down."  R in a list raises the pending boost only when the caster's MP
; pays what the row under the cursor costs at the raised boost: the next
; tier of a spell family (Fire 2 -> Fire 3, 20 -> 51), the x2.5 of a
; multiplied spell, lore, summon, Blitz, Tool or Dance, a reach row's price
; again per point.  Before, the point was taken, the row went grey and its
; confirm buzzed, so the point bought nothing until L took it back.  Now it
; is refused where it is pressed, with the buzz and no arrow, as a boost that
; buys nothing is (Ot6RowNoBoost).
;
; The rows: Magic ($0e), Lore ($1b), the esper's Summon ($16), the tools
; shell ($30: Tools, Blitz, SwdTech, the thief's, Setzer's and Relm's lists)
; and Dance ($21), each priced by the authority its row draws with
; (Ot6MagicPrice, Ot6KitRowCost, Ot6DanceRowCost) at the raised boost, stored
; for the call and put back.  Target select after a list pick moves no boost
; (Ot6Boost), so the price there is the one the list showed.  On the command
; window nothing is picked yet: R stands, and the list it opens prices and
; greys every row at the boost it holds.
;
; in: A = the pending boost wanted, y = the character's entity offset.
; out: carry set = refuse.  a8/i16, db=$7e.  Preserves A, X and Y.
OT6_MENU_RETURN = $7a83         ; w7e7a83: the state target select returns to
OT6_MENU_FLAGS  = $7a84         ; w7e7a84: the pick's targeting flags
.proc Ot6RaiseUnpaid
        .a8
        .i16
        pha                     ; [$04,s] the boost wanted
        phx                     ; [$02,s] the caller's x
        lda     OT6_BOOST_REVEALED,y
        pha                     ; [$01,s] the boost pending now
        lda     $04,s
        sta     OT6_BOOST_REVEALED,y    ; price at the raised boost
        tyx                     ; x = the caster, the leaves' own indexing
        jsr     @price          ; A = the price; carry set = nothing priced
        bcs     @pays
        pha                     ; [$01,s] the price
        lda     $3c09,x         ; MP high byte: 256 and up pays any price
        bne     @pays1          ;   (99 is the ceiling but for Phoenix's 110)
        lda     $3c08,x
        cmp     $01,s           ; MP - price: carry set iff MP pays
        bcs     @pays1
        pla
        pla                     ; the old boost back
        sta     OT6_BOOST_REVEALED,y
        plx
        pla
        sec                     ; refuse
        rtl
@pays1: pla
@pays:  pla
        sta     OT6_BOOST_REVEALED,y
        plx
        pla
        clc
        rtl

; the price of what is under the cursor at the stored boost; x = y = the
; caster.  out: A = the price, carry clear; carry set = nothing to price.
@spell: pha
        jsl     Ot6FoldSteps    ; the tier steps the stored boost buys
        pla                     ;   (OT6_SCR_BIT, Ot6FoldTier's input)
        jsl     Ot6MagicPrice
        clc
        rts
@price: phy
        longa
        lda     $62ca
        and     #$0003
        tay                     ; y = the slot, for the cursor bytes
        shorta0
        lda     $7bc2
        cmp     #$0e
        beq     @lmagic
        cmp     #$1b
        beq     @llore
        cmp     #$16
        beq     @lsummon
        cmp     #$21
        beq     @ldance
        cmp     #$30
        beq     @lkit
        ply
        sec                     ; the command window, an Item list...
        rts
@lmagic:
        lda     $8913,y         ; scroll
        clc
        adc     $891b,y         ; + cursor row
        asl                     ; two columns
        clc
        adc     $8917,y         ; + column: the spell row
        jsr     @row4           ; -> the caster's list row (esper's skipped)
        lda     a:$0004,x       ; the spell id
        bra     @lspell
@llore: lda     $891f,y         ; scroll
        clc
        adc     $8927,y         ; + cursor row (one column)
        jsr     @row4
        lda     a:$00dc,x       ; the lore, 0-23 (Ot6RowNoBoost's @lore)
        cmp     #$ff
        beq     @lnone
        clc
        adc     #$8b
        bra     @lspell
@lsummon:
        lda     #$00
        jsr     @row4
        lda     a:$0000,x       ; the esper index (Ot6FoldPrices' row 0)
        cmp     #$1b
        bcs     @lnone
        adc     #$36            ; (carry clear)
@lspell:
        ply
        tyx                     ; the caster again
        bra     @spell
@ldance:
@raisedance:                    ; (mutant_rom.py's seam: the entry's index)
        lda     $8937,y         ; scroll
        clc
        adc     $893b,y         ; + row: the entry (Ot6DanceEntryX; one
                                ;   column since the Dance rewrite, #573)
        longa
        and     #$00ff
        tax
        shorta0
        lda     $267e,x         ; the dance id
        ply
        tyx
        cmp     #$ff
        beq     @none
        jsl     Ot6DanceRowCost
        clc
        rts
@lkit:  lda     $895f,y         ; scroll
        clc
        adc     $8967,y         ; + row: the list index (one column, #573)
        longa
        and     #$00ff
        pha
        asl
        clc
        adc     $01,s           ; * 3
        tax
        pla
        shorta0
        lda     $4005,x         ; the row's id (wItemList)
        ply
        tyx
        cmp     #$ff
        beq     @none
        jsl     Ot6KitRowCost
        clc
        rts
@lnone: ply
        tyx
@none:  sec
        rts
; A = a list row -> x = the caster's list + row * 4 (y = the slot on entry
; and exit; the caster's entity offset is the slot * 2)
@row4:  phy
        pha
        tya
        asl
        tay                     ; the caster's entity offset
        pla
        longa
        and     #$00ff
        asl
        asl
        clc
        adc     $302c,y
        tax
        shorta0
        ply
        rts
.endproc

; [ can a boost buy anything on this tool?  (#469) ]
;
; A Tool's boost buys Ot6BoostDmg's multiplier (cmd $09 is outside its gate),
; Debilitator's weaknesses (Ot6DebilSteps) and, at three points, Edgar's
; Overclock.  NoiseBlaster (Confuse, power 0) moves no number, and its status
; already lands wherever it can: a tool's hit rate is ItemProp +21, $ff, and
; CheckHit takes $ff as a certain hit, so nothing is left for certainty to
; buy; immunity, which stops it, no boost overrides.  A second firing
; (Overclock) puts the same status on the same body.  So it buys nothing at
; any boost.  Air Anchor is not here: its ItemProp +20 power is 128, a
; piercing hit the multiplier doubles (boost-rewards.md, #469 review).
;
; in: A = the tool's item id.  out: carry set = no boost reward.  a8, either
; index width; preserves A, X and Y.
.proc Ot6ToolNoBoost
        .a8
        cmp     #ITEM::NOISEBLASTER
        beq     @none
        clc
        rtl
@none:  sec
        rtl
.endproc

; [ a mimic's copy keeps a boost it cannot spend ]

; #461.  jsl from mimicreplace (battle_main.asm), right after Ot6MimicFold.
; Mimic is a free copy: its boost buys what a boost buys on the copied
; action, and where the copy cannot use it the pending boost is kept
; (Ot6KeepBoost).  The copied rows decided at the copy:
;   * SwdTech ($07): the source's boost bought the tech at its menu
;     (Ot6BushidoTier), the copy runs the tech it picked, and cmd $07 is in
;     Ot6BoostDmg's gate.  Cleave's copy is free (kits.md "Divines").
;   * Slot ($0f) when the copy is a reel result: the source's boost bought
;     the rig at its own spin (Ot6SlotRig), the copy spins nothing, and cmd
;     $0f is in the gate.  Setzer's kit rows (Coin Toss, Hired Help,
;     Jackpot) read the copier's boost when they run, and keep it.
;   * Magic, Lore and Summon ($02, $0c, $19) of a spell with no boost
;     reward (Ot6SpellNoBoost, #463), of an Ultima, and of a tier already
;     folded (Ot6MimicNoBoost); a copied X-Magic (its first spell here as
;     Magic, its second in $3f24 as $17, queued next) only when neither of
;     its spells has one.
; A copied Filch or Bestow keeps it in Ot6Filch / Ot6Bestow, a copied Item
; that moves no number in Ot6ActionEnd: the places a direct one does.
; A copied Steal buys the roll's ladder (Ot6StealBoostLevel) when the body
; has something to take, which is decided when it runs: this marks the copy
; (OT6_MIMICCOPY) for Ot6MimicStealNone.
; Everything else that Mimic copies reads the copier's boost as it runs
; (Fight and Capture's swings, Throw's throws, a tier or the multiplier,
; Runic's turns, Rage's coin, Dance's tier, Locke's later rows).
;
; a8, either index width; x = the actor's entity offset, y = the queue slot
; (mimicreplace's own).  Preserves x and y; clobbers a.
.proc Ot6MimicKeep
        .a8
        php
        longi
        .i16
        txa
        cmp     #$08
        bcs     @out            ; monsters never mimic, or boost
        lda     $3018,x
        ora     f:$7e0000+OT6_MIMICCOPY
        sta     f:$7e0000+OT6_MIMICCOPY ; this turn is a copy
        lda     OT6_BOOST_REVEALED,x
        beq     @out            ; nothing pending: nothing to keep
        lda     $3420,y         ; the copied command
        cmp     #$07
        beq     @drop           ; SwdTech
        cmp     #$02
        beq     @spell
        cmp     #$0c
        beq     @spell
        cmp     #$19
        beq     @spell
        cmp     #$1d            ; #469: a MagiTek beam, as a summon
        beq     @spell
        cmp     #$09            ; #469: NoiseBlaster
        beq     @tool
        cmp     #$0f
        bne     @out
        lda     $3421,y         ; Slot: a kit row reads the boost
        cmp     #OT6_SETZER_COIN
        bcc     @drop           ;   below Coin Toss: a reel result
        cmp     #OT6_SETZER_JACKPOT+1
        bcc     @out            ;   Coin Toss, Hired Help, Jackpot
        bra     @drop           ;   above Jackpot: a reel result
@tool:  lda     $3421,y         ; the copied tool (its item id)
        jsl     Ot6ToolNoBoost
        bcs     @drop
        bra     @out
@spell: lda     $3f21           ; the copied spell, lore or esper record, as
        jsl     Ot6MimicNoBoost ;   its caster ran it (Ot6MimicFold may have
                                ;   folded the copy's own)
        bcc     @out            ; it buys
        lda     $3420,y
        cmp     #$02
        bne     @drop
        lda     $3f24           ; a copied X-Magic: its second spell, which
        cmp     #$17            ;   mimicreplace queues next, shares the
        bne     @drop           ;   boost
        lda     $3f25
        jsl     Ot6MimicNoBoost
        bcc     @out            ; the second buys with it
@drop:  jsl     Ot6KeepBoost
@out:   plp
        rtl
.endproc

; [ a copied Steal that finds nothing keeps its boost ]

; #461.  jsl from TargetEffect_52 (battle_main.asm) on the arm where the
; body has nothing to take, before any roll: the boost buys the roll's
; ladder and there is no roll.  Only a Mimic's copy (OT6_MIMICCOPY) of a
; Steal ($b5 = $05; a Capture's or Mug's hit is $06 and its boost bought the
; swings) keeps it: Mimic is free in all circumstances.  A player's own
; Steal on a robbed body spends it: only the roll could tell (#463).
;
; a8/i8 (DoTargetEffect's shortai); x = the attacker, a character (the
; caller's `cpx #$08` sent monsters elsewhere).  Preserves x and y;
; clobbers a.
.proc Ot6MimicStealNone
        .a8
        .i8
        lda     $b5
        cmp     #$05
        bne     @out            ; not a Steal
        lda     $3018,x
        and     f:$7e0000+OT6_MIMICCOPY
        beq     @out            ; not a copy
        jsl     Ot6KeepBoost
@out:   rtl
.endproc

; ------------------------------------------------------------------------------

; [ how many tiers does this character's pending boost buy? ]
;
; the 0/1/2 clamp, shared by the three sites that need it: queue-time fold,
; list preview, and the price walk.  the cap is two tiers because that is
; where every family's table runs out: Fire 3, Ice 3, Bolt 3, Cure 3 and
; Life 3 top the deep lines, and the shallow families (Poison, Slow, Haste)
; repeat their second entry so a 3-BP spend is never dead.
;
; One exception, and it is a fourth fold rather than a fourth column: TERRA,
; once she has rejoined in the World of Ruin (event switch $00bf, set by the
; Mobliz scene where she finds her reason to fight, event_main.asm), gets
; three steps for three points, and Ot6FoldTier folds a three-step Fire
; past Fire 3 into Ultima (kits.md: "Ultima is the fourth fold").  Every
; other family, and everyone else, stops at two steps.
;
; in: x = the character's entity offset.  out: A = OT6_SCR_BIT = tier steps
; (0-3), Z set when the character has no boost pending.  a8, db=$7e;
; preserves x/y.
OT6_ULTIMA_SW   = $1e80 + ($bf >> 3)    ; switch $00bf: Terra's WoR return
OT6_ULTIMA_BIT  = 1 << ($bf & 7)
OT6_ULTIMA_ID   = $14
.proc Ot6FoldSteps
        .a8
        lda     OT6_BOOST_REVEALED,x
        beq     @out
        cmp     #$02
        bcc     @out
        beq     @two
        lda     $3ed8,x         ; three points: TERRA, after her WoR return,
        beq     :+              ;   folds a step further (char id 0), and so
        cmp     #OT6_CHAR_GOGO  ;   does a Gogo's Magic (#547, ot6_gogo.asm)
        bne     @two
:       lda     f:$7e0000+OT6_ULTIMA_SW
        and     #OT6_ULTIMA_BIT
        beq     @two
        lda     #$03
        bra     @out
@two:   lda     #$02            ; at most two tiers up
@out:   sta     OT6_SCR_BIT     ; tier steps
        lda     OT6_SCR_BIT     ; re-load so Z reflects the value, not a leftover
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ what a boost costs: the one price-scaling authority ]
;
; price = max(base, min(99, floor(base * 2.5^boost + 0.5))) for boost 0..3,
; i.e. x1 / x2.5 / x6.25 / x15.625 against the base price, capped at 99 and
; never below the base (#219; the floor is Phoenix's, see below and #293).  Boost multiplies a damage verb by x2/x4/x8 (Ot6BoostDmg), so MP
; scales slightly faster than damage; the ratio matches magic's own -ra -> -ga
; step, where vanilla pays ~2.5x the MP for ~2x the power.
;
; Exact in integers, with no fixed point anywhere: 2.5^n = 5^n / 2^n, so
;     floor(base * 2.5^n + 1/2) = (base * 5^n + 2^(n-1)) >> n
; and that in turn is ((base * 5^n) >> (n-1)) incremented and halved, which is
; what the body does.  The two are equal for every byte base at n = 1, 2 and
; 3: the discarded bits can only move the rounded result when base * 5^n is
; congruent to a value mod 2^n that 5^n (odd) cannot produce.  n multiply-by-5
; steps, n-1 shifts, one round.  base * 5^3 = 125 * 255 = 31875 at worst, so
; the 16-bit product cannot overflow for any byte cost.
;
; The cap is the display's, not taste's: every OT6 price drawer renders two
; digits (ListText cmd $02, btlgfx_main.asm:15045; Ot6LoadoutDrawCost,
; ot6_loadout_page.asm:375), so 100 would print as punctuation.  The owner's
; ruling is that the scaling flattens there rather than that the drawers grow
; (#219, ruling 1): Spiraler 50 costs 99 from boost 1 up, and Bum Rush,
; already at the cap, never moves at all.  The one thing the cap may not do
; is make a boost cheaper than not boosting; see the floor at @round.
;
; All three surfaces that state a price -- the drawn number, the grey, and the
; charge -- reach this proc, so they cannot disagree about what a boost costs
; (#219, ruling 3).  There is no RAM scratch: the working product lives in a
; stack-relative slot, because this runs inside Ot6FoldPrices' walk (which
; owns OT6_SCR_BIT/IDX/SLOT2) and inside the list decorators (which share the
; icon path's OT6_SCR_COLS).
;
; in: A = the base cost (a byte), X = the caster's entity offset.
; out: A = the scaled cost, a byte.  a8/i16, db=$7e; preserves X and Y.  rtl.
.proc Ot6BoostPriceFor
        .a8
        .i16
        php
        rep     #$30            ; a16/i16: a 16-bit product and word pushes
        .a16
        phy                     ; the caller's Y
        and     #$00ff          ; A = the base cost, zero-extended
        pha                     ; [$01,s] the base
        sep     #$20
        .a8
        lda     OT6_BOOST_REVEALED,x    ; this caster's pending boost
        cmp     #$04
        bcc     :+
        lda     #$03            ; defensive: Ot6Boost already caps the spend at 3
:       rep     #$20
        .a16
        and     #$00ff
        bne     @scale
        pla                     ; unboosted: the base price stands, unchanged
        bra     @out
@scale: phx                     ; the caller's X, free from here: the boost is
                                ;   read, and X becomes the shift counter
        tay                     ; y = n, the multiply counter
        pha                     ; [$01,s] n, [$05,s] the base
        lda     $05,s
        pha                     ; [$01,s] the multiply temp, n at $03,s
@x5:    sta     $01,s           ; product *= 5, n times -> base * 5^n
        asl
        asl                     ;   x4 (no carry: 255*25*4 = 25500)
        clc
        adc     $01,s           ;   + itself = x5
        dey
        bne     @x5
        sta     $01,s           ; hand the product back and release the temp
        pla
        plx                     ; x = n again, for the shift (the 65816 has no
                                ;   stack-relative ldy/ldx, and pulling is what
                                ;   frees the slot anyway)
@shr:   dex                     ; >> (n-1) ...
        beq     @round
        lsr
        bra     @shr
@round: inc                     ; ... then (q + 1) >> 1, the rounding step
        lsr
        cmp     #100
        bcc     :+
        lda     #99             ; the two-digit ceiling (#219, ruling 1)
:       cmp     $03,s           ; ...but the ceiling never makes a boost
        bcs     :+              ;   CHEAPER than not boosting.  One price in
        lda     $03,s           ;   the game is already above it: Phoenix at
                                ;   110 (MagicProp +$05), which is legal
                                ;   because the summon window draws three
                                ;   digits (ListText cmd $16).  Capping a
                                ;   boosted Phoenix to 99 would pay less for
                                ;   more, so the base stands instead
:       plx                     ; the caller's X back
        ply                     ; drop the base
@out:   sep     #$20
        .a8
        ply                     ; the caller's Y
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ price a base cost for the caster whose menu is open ]
;
; Ot6BoostPriceFor's menu-side entry.  The battle list decorators hold a row
; and a price but no entity offset; the active caster is $62ca, the same slot
; DrawMagicListText and Ot6AbilityGrey index by, so the number a row draws and
; the grey beside it come from the one caster whose boost the L/R pips show.
;
; in: A = the base cost.  out: A = the scaled cost.  a8/i16, db=$7e;
; preserves X and Y.  rtl.
.proc Ot6PendPrice
        .a8
        .i16
        phx
        phy
        pha                     ; park the base under the slot arithmetic
        lda     $62ca           ; active caster slot
        longa
        and     #$0003
        asl                     ; slot -> entity offset (stride 2: chars 0/2/4/6)
        tax
        shorta0
        pla
        jsl     Ot6BoostPriceFor
        ply
        plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ a price paid once per point: the reach and steps rows (#469) ]
;
; mp-economy.md's per-body arm: an action whose boost buys more of the same
; application -- a reach spell's bodies, Debilitator's weaknesses, Filch's
; shields -- pays for each one as its own use: base x (1 + boost), capped at
; 99 as every price is, and never below the base.  Beside Ot6BoostPriceFor
; (the multiplier's x2.5) and the flat chance verbs.
;
; in: A = the base cost (a byte), X = the caster's entity offset.
; out: A = the price.  a8/i16, db=$7e; preserves X and Y.  rtl.
.proc Ot6PerPointPrice
        .a8
        .i16
        php
        phy                     ; the caller's Y
        longa
        and     #$00ff
        pha                     ; [$01,s] the base, a word
        shorta
        lda     OT6_BOOST_REVEALED,x    ; this caster's pending boost
        cmp     #$04
        bcc     :+
        lda     #$03            ; defensive: Ot6Boost caps the spend at 3
:       longa
        .a16
        and     #$00ff
        tay                     ; y = n
        lda     $01,s           ; one use...
@add:   dey
        bmi     @cap
        clc
        adc     $01,s           ; ...and one more per point
        bra     @add
@cap:   cmp     #100
        bcc     :+
        lda     #99             ; the two-digit ceiling (#219, ruling 1)
:       cmp     $01,s           ; ...and never cheaper than the base
        bcs     :+              ;   (Phoenix's 110 is the one base above 99;
        lda     $01,s           ;   no per-point row has it)
:       ply                     ; drop the base
        sep     #$20
        .a8
        ply                     ; the caller's Y
        plp
        rtl
.endproc

; [ the same, for the caster whose menu is open ($62ca): Ot6PendPrice's twin ]
; in: A = the base.  out: A = the price.  a8/i16, db=$7e; preserves X and Y.
.proc Ot6PendPerPoint
        .a8
        .i16
        phx
        phy
        pha
        lda     $62ca           ; active caster slot
        longa
        and     #$0003
        asl                     ; slot -> entity offset
        tax
        shorta0
        pla
        jsl     Ot6PerPointPrice
        ply
        plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ is this spell id anywhere in a tier family?  the escalation's own gate ]
;
; Ot6BoostDmg asks the same question of $3a7d, byte for byte against the same
; table, and answers it the same way: a spell in the fold table gets no damage
; multiplier, because boost spent on it bought a tier (a family head) or
; bought nothing at all (a tier the caster already owns, which does not fold
; again -- only heads fold).  Price follows damage: exactly the ids this
; returns carry SET for are the ones #219 leaves on their vanilla MP, and
; exactly the ones it returns carry CLEAR for take the 2.5x.  One scan, so the
; two halves of the boost canon cannot come to different answers about the
; same spell.
;
; in: A = spell id.  out: carry set = in a tier family; A preserved.
; a8/i16; preserves X and Y.  rtl.
.proc Ot6InFoldTbl
        .a8
        .i16
        phx
        pha                     ; [$01,s] the id, matched against every entry
        ldx     #$0000
@scan:  lda     f:Ot6FoldTbl,x
        cmp     $01,s
        beq     @yes
        inx                     ; stride 1: heads AND tiers both count here,
        cpx     #$0018          ;   unlike Ot6FoldTier's stride-3 head scan
        bcc     @scan
        pla
        plx
        cmp     #OT6_BREAK_SPELL ; Break: its boost buys shields
        beq     @flat           ;   (Ot6BreakSpell), so its price stays flat
        clc
        rtl
@flat:  sec
        rtl
@yes:   pla
        plx
        sec
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ fold one spell id up the tier table: the one authority for the fold ]
;
; the table scan, shared by three call sites: Ot6QueueFold (the charge and
; the cast), Ot6PreviewList_ext (the name the player reads) and
; Ot6FoldPrices (the number and the grey).  Those three must agree on which
; tier a boost buys, or the list will disagree with the cast, so there is
; one scan and they all call it.
;
; only a family head folds: the scan steps 3 and compares the base column
; only.  a Fire 2 the caster has learned is not a head, so casting it
; boosted does not fold again; boost reaches up from the base spell and does
; not stack on a tier the caster already owns.
;
; in: A = spell id, OT6_SCR_BIT = tier steps (Ot6FoldSteps').  out: A = the
; folded id, or the input unchanged when the id is not a family head.
; a8/i16, db=$7e; preserves x/y.
.proc Ot6FoldTier
        .a8
        .i16
        phx
        pha                     ; the base id, matched against each family head
        ldx     #$0000
@row:   lda     f:Ot6FoldTbl,x
        cmp     $01,s
        beq     @hit
        inx
        inx
        inx                     ; stride 3: [base, +1 tier, +2 tiers]
        cpx     #$0018          ; 8 families
        bcc     @row
        pla                     ; not a tier family: hand the id back unchanged
        plx
        rtl
@hit:   lda     OT6_SCR_BIT
        cmp     #$03            ; Terra's fourth fold (Ot6FoldSteps)
        bcc     @tier
        txa
        bne     @cap            ; only Fire's row (offset 0) folds four deep
        lda     #OT6_ULTIMA_ID
        sta     $01,s
        pla
        plx
        rtl
@cap:   clc                     ; every other family stops at its third
        adc     #$02            ;   column (A = the row offset, from txa)
        bra     @idx
@tier:  txa                     ; row offset (< $18, fits 8 bits)
        clc
        adc     OT6_SCR_BIT
@idx:   longa
        and     #$00ff
        tax
        shorta0
        lda     f:Ot6FoldTbl,x
        sta     $01,s
        pla
        plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ what one spell costs this caster: the fold's price authority ]
;
; Deliberately re-derived from MagicProp rather than read out of the
; caster's own spell list, because the fold reaches tiers the caster has not
; learned and an unlearned row's list cost is 0 (see Ot6QueueFold's header).
;
; It is nonetheless the same number the learned path produces, by
; construction: ValidateSpellList seeds each row from `MagicProp+5`
; (_c25723, battle_main.asm:14575-14584) and then applies CalcMPCost
; (:14595) to it, and the relic arithmetic below is CalcMPCost's, in
; CalcMPCost's order, with Economizer taking priority over the Gold Hairpin
; as vanilla's fall-through does.  The relic byte is read from
; $3c45,x, which is where ValidateSpellList itself gets the $f8 it feeds
; CalcMPCost (:14481).  So a caster who has learned Fire 3 and one who
; only folds into it pay the same, and neither can disagree with the
; number the list draws.
;
; (Inlining the two relic bits instead of calling CalcMPCost is not an
; optimisation: CalcMPCost takes its relic byte in the direct-page cell
; $f8, and $f8 at CreateAction time belongs to whoever is mid-action, not
; to battle init.  Six bytes of arithmetic beats clobbering that.)
;
; in: A = spell id, x = the caster's entity offset.  out: A = MP cost.
; a8/i16, db=$7e; preserves x/y.  Every folded tier in the shipped table
; fits a byte with room to spare; the most expensive are Life 2 and Life 3
; at 60 (Life 3's 60 is OT6's, battle_main.asm's MagicProp override 6).
.proc Ot6SpellMP
        .a8
        .i16
        phx                     ; the caller's entity offset
        longa
        and     #$00ff          ; spell id
        pha                     ; parked at $01,s for the stride multiply
        asl3                    ; id * 8
        sec
        sbc     $01,s           ; id * 7
        asl                     ; id * 14 -- MagicProp's record stride
        tax
        pla                     ; drop the parked id
        shorta0
        lda     f:MagicProp+5,x ; the tier's own cost, straight from the table
        plx                     ; the caller's entity offset back
        pha                     ; ...and the raw cost parked
        lda     $3c45,x         ; relic effects 2, CalcMPCost's own input
        bit     #$40
        bne     @econ           ; economizer: 1, and it beats the hairpin
        bit     #$20
        beq     @out            ; no gold hairpin: the table cost stands
        pla
        inc                     ; gold hairpin: (cost + 1) / 2
        lsr
        rtl
@econ:  pla                     ; drop the raw cost
        lda     #$01
        rtl
@out:   pla
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ what one spell costs this caster, boost included: magic's price authority ]
;
; The magic-side twin of Ot6BoostPriceFor's use on the kit verbs, and the one
; place the four magic surfaces (the list's number, its grey, the confirm and
; the charge) get their answer from.
;
; Three rules, and Ot6InFoldTbl and Ot6InReachTbl decide which applies rather
; than a second opinion doing it:
;   * a reach spell (#469: a single-target status or cure) pays for every
;     body it reaches: base x (1 + boost), capped at 99 (Ot6PerPointPrice),
;     vanilla's own Haste/Haste2 pricing and Overclock's and Coin Toss's
;     "priced as the casts it replaces".  The boost buys bodies, not a
;     number, so the 2.5x does not apply.
;   * a tier-family spell keeps its vanilla MP.  A family head folds up a tier
;     and pays that tier's own price -- the fold IS the escalation, and a
;     steeper one than 2.5x (Fire 4 -> Fire 2 20 -> Fire 3 51).  A tier the
;     caster already owns does not fold again and Ot6BoostDmg gives it no
;     multiplier either, so nothing about its price moves.  That is #219's
;     "unchanged, already escalating by tier".
;   * everything else -- Drain, Quake, Ultima, every Lore, an equipped esper's
;     summon -- is a multiplier verb under Ot6BoostDmg, so it takes the 2.5x.
;
;   * ahead of both, the Economizer: its wearer's every spell costs 1 MP at
;     any boost -- a family's tier, a fold, a multiplied cast, a summon, a
;     lore, Strago's study (owner, 2026-10-26: "economizer should make
;     spells cost 1 MP").  Ot6SpellMP already flattens a tier's own price;
;     this is what keeps Ot6BoostPriceFor's x2.5 off the rest.
;
; in: A = the spell id (an esper is its MagicProp record, index + $36),
; X = the caster's entity offset, OT6_SCR_BIT = the tier steps his boost buys
; (Ot6FoldSteps').  out: A = the price.  a8/i16, db=$7e; preserves X and Y.
.proc Ot6MagicPrice
        .a8
        .i16
        pha
        lda     $3c45,x         ; relic effects 2, CalcMPCost's own input
        and     #$40            ; the Economizer's bit
        beq     :+
        pla                     ; economizer: 1, whatever the boost
        lda     #$01
        rtl
:       pla
        cmp     #OT6_ANALYZE_SPELL      ; Strago's Scan at the full boost is
        bne     @plain                  ;   his study (#432, ot6_analyze.asm),
        pha                             ;   priced at the shared ceiling
        jsl     Ot6StudyCaster  ; Strago, or a Gogo carrying Lore (#547)
        bcc     :+
        lda     OT6_BOOST_REVEALED,x
        cmp     #OT6_STUDY_BOOST
        bcc     :+
        pla
        lda     #OT6_STUDY_MP
        rtl
:       pla
@plain: jsl     Ot6InFoldTbl    ; carry set = tier family (A preserved)
        bcs     @tier
        jsl     Ot6InReachTbl   ; #469: a reach spell pays per body: each
        bcc     :+              ;   point is one more cast of it
        jsl     Ot6SpellMP
        jml     Ot6PerPointPrice
:       jsl     Ot6SpellNoBoost ; #463: a spell the boost buys nothing on
        bcc     :+              ;   is never escalated: no boost is allowed
        jml     Ot6SpellMP      ;   on it, so its price is its own
:       jsl     Ot6SpellMP      ; the base price, relics included
        jml     Ot6BoostPriceFor        ; ...x2.5 per pending boost; its rtl
                                        ;   returns for us
@tier:  jsl     Ot6FoldTier     ; a head folds; a tier comes back unchanged
        jml     Ot6SpellMP      ; and either way it is priced as itself, vanilla
.endproc

; ------------------------------------------------------------------------------

; [ boost preview in ability lists ]

; replaces ListTextCmd_0f's `lda ($4f) / sta $2c` (exactly four bytes).
; while the active character has boost pending, tiered spells render
; under their folded name: browsing Fire with two boosts pending shows
; "Fire 3" before the choice is made. $2c is render-scoped (name and our
; element icon). a mid-list R/L press repaints through Ot6Boost's
; OT6_RESTAGE request (ot6_hud.asm), so the name tracks live.
;
; The price, the grey and the confirm gate also follow the folded tier;
; Ot6FoldPrices below moves the one byte all three of them read. This proc
; owns only the name.
;
; a8/i16, db=$7e, d=0; preserves x/y and b.

.proc Ot6PreviewList_ext
        .a8
        .i16
        lda     ($4f)           ; the row's ability id
        sta     $2c
        xba
        pha                     ; preserve b (drawlistletter's attr)
        lda     $2c
        cmp     #$36
        bcs     @done           ; spells only
        phx
        phy
        longa
        lda     $62ca           ; active character slot
        and     #$0003
        asl
        tax                     ; -> entity offset, the leaves' own indexing
        shorta0
        jsl     Ot6FoldSteps    ; pending boost -> OT6_SCR_BIT tier steps
        beq     @out
        lda     $2c
        jsl     Ot6FoldTier
        sta     $2c             ; render the folded tier's name
@out:   ply
        plx
@done:  pla
        xba                     ; b restored
        lda     $2c
        rtl
.endproc

; spell tier families: base, one boost, two boosts
Ot6FoldTbl:
        .byte   $00,$05,$09     ; fire, fire 2, fire 3
        .byte   $01,$06,$0a     ; ice line
        .byte   $02,$07,$0b     ; bolt line
        .byte   $03,$08,$08     ; poison, bio (caps)
        .byte   $2d,$2e,$2f     ; cure line
        .byte   $30,$31,$35     ; life, life 2, life 3 (#327)
        .byte   $19,$28,$28     ; slow, slow 2 (caps)
        .byte   $1f,$27,$27     ; haste, haste2 (caps)

; ------------------------------------------------------------------------------

; [ Life 3 revives a KO'd body, then guards it (#327) ]
;
; Boosting Life twice casts Life 3 (the life row above).  Vanilla's Life 3
; only marks a LIVING body to rise once when it falls: its record has no
; resurrection-targeting flag (MagicProp +$02 bit $04), so a KO'd target is
; dropped before the spell lands, and a two-point Life on a fallen ally spent
; the pips and the MP and revived nobody (build/attempts/wt/wor-espers/
; lab_lifedead_try1.log).  The owner's call (2026-09-29): on a KO'd ally a
; character's Life 3 revives at full HP, as Life 2 does, AND grants its
; Life 3 status; on a living one it grants the status as before.
;
; Whose Life 3.  A character casting it through Magic ($02) or X-Magic ($17),
; which includes a Mimic of such a cast (mimicreplace copies the command
; into the mimic's queue slot).  Everything else keeps vanilla Life 3: the
; monsters that cast it (Madam, Magic, L.80 and L.90 Magic -- given the
; revival, their random picks would raise their own dead, a retune of those
; fights), Rage (Gau's Rhinox rage, whose random pick would fully revive a
; fallen party member in the World of Balance, where kits.md keeps revival
; to Terra, Fenix Downs and Sraphim), Control and Sketch.  The test is on
; the executing action itself -- the attacker in x (x < 8), the queued
; command $3a7c and the attack $3a7d that InitPlayerAction loaded for this
; action -- so no state outlives the action: an item, a throw or a tool
; queues command $01/$08/$09 and never matches.  (The first cut keyed on
; the id LoadMagicProp last loaded, which item actions never refresh;
; build/attempts/review-wor-espers/lab_rv_fenix_poke.log.)
;
; Two hooks in CalcAttackEffect, where x is the attacker:
;   Ot6Life3Targeting  just before ChooseTarget: sets $ba bit $08 ("can hit
;                      dead targets", the flag Life and Life 2 get from their
;                      record's +$02 bit $04 in InitTarget), so the KO'd
;                      target is kept.  The record's own bit stays clear:
;                      CheckHit reads it as "misses a living body", and
;                      Life 3 must still land on the living.
;   Ot6Life3Revive     the per-target loop (@3440), before MagicStatusEffect:
;                      for a KO'd target, the effect Life 2's record carries
;                      -- wound cleared ($3dfc, the cell Life's lifted status
;                      lands in), healed by 16/16 of max HP ($11a4 $80
;                      fraction | $01 heal, $11a6 power 16, $11a2 $04 so the
;                      fraction is of max HP), ignoring defence ($11a2 $20)
;                      -- on top of the record's own Life 3 status (set mode,
;                      status 4 bit $04), which MagicStatusEffect then
;                      applies as it always did.
; The record edit is per action, and Life 3 targets one body ($11a0 = $03),
; so it cannot leak to a second target.  A character's Life 3 aimed at a
; monster (the cursor allows it) is left alone: only a character target is
; revived, since a KO'd monster would also have to rejoin the live-monster
; mask ($2f2f).

OT6_LIFE3_ID = $35

; is the executing action a character's Life 3 through Magic or X-Magic?
; in: x = the attacker, db = $7e, a8.  out: Z set = yes.  A clobbered.  rts.
.proc Ot6Life3Cast
        .a8
        txa                     ; width-neutral: the offset fits a byte
        cmp     #$08
        bcs     @no             ; a monster's cast
        lda     $3a7d
        cmp     #OT6_LIFE3_ID
        bne     @out            ; Z clear: another attack
        lda     $3a7c           ; the queued command
        cmp     #$02            ; Magic (and a Mimic of it)
        beq     @out
        cmp     #$17            ; X-Magic
@out:   rts
@no:    lda     #$01            ; Z clear
        rts
.endproc

; jsl from CalcAttackEffect just before ChooseTarget.  x = attacker, db =
; $7e, any widths.  Preserves A, X, Y and P.  rtl.
.proc Ot6Life3Targeting
        php
        sep     #$20
        .a8
        pha
        jsr     Ot6BreakProps   ; ot6: a character's Break is OT6's (#398)
        jsr     Ot6Life3Cast
        bne     @out
        lda     #$08            ; can hit dead targets
        tsb     $ba
@out:   pla
        plp
        rtl
.endproc

; jsl from the per-target loop.  x = attacker, y = the target's entity
; offset, db = $7e, any widths.  Preserves A, X, Y and P.  rtl.
.proc Ot6Life3Revive
        php
        sep     #$20
        .a8
        pha
        jsr     Ot6Life3Cast
        bne     @out
        tya                     ; width-neutral: the offset fits a byte
        cmp     #$08
        bcs     @out            ; a monster target: see the header
        lda     $3ee4,y         ; status 1
        bpl     @out            ; not KO'd: the record's status alone
        lda     $3dfc,y
        ora     #$80            ; wound to clear, as Life's lift puts it
        sta     $3dfc,y
        lda     $11a4
        ora     #$81            ; heal, by a fraction of max HP
        sta     $11a4
        lda     #$10            ; 16/16: full, Life 2's power
        sta     $11a6
        lda     $11a2
        ora     #$24            ; ignore defence, and the resurrection flag,
        sta     $11a2           ;   which is what makes CalcDmgRatio take
                                ;   the fraction of MAX HP rather than of
                                ;   current HP (0 on a KO'd body: without
                                ;   it the revival heals to 1 HP,
                                ;   lab_lifedead_revive1.log).  Targets and
                                ;   the hit are settled by now, so the bit's
                                ;   other reader, CheckHit, has already run
@out:   pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the magic list shows what a boosted cast will really cost, and greys on it ]
;
; Ot6QueueFold charges the folded tier; without this the list would still
; show the base spell's number beside the folded name ("Fire 3 ... 4", and
; then 51 MP gone) and the confirm would accept a cast the universal
; insufficient-MP gate then fizzles.  Since #219 the same is true of every
; spell that does not fold: its price escalates x2.5 per pending boost, so
; the walk below covers the caster's whole list rather than the eight family
; heads, and Ot6MagicPrice decides per row which of the two rules applies.
;
; The walk reads each row's own id (#541: every caster's list is packed,
; ot6_dense.asm, so a row is his, not a master-list position).  Rows 1..54
; hold spell ids; rows 55..78 hold a lore's number, its id minus $8b
; (battle_main.asm:14648), so the row's segment says which.  Row 0 is the
; equipped esper, whose row byte is an esper index and whose MagicProp record
; is that index + $36.

; Cost: 78 rows instead of 8 families, but an unlearned row leaves after two
; loads, and this is a burst on a recheck request (an L/R edge, or the end of
; an action), never per-frame work -- the same budget note Ot6Boost's call
; site already carries.
;
; Why one byte instead of four hooks.  Everything the player is told about a
; magic row's cost reads the same cell, entry+3 of the caster's spell list:
;
;   the grey      CheckMagicEnabled  `lda a:$0003,x / cmp $3a4c`  (:14692)
;                 -> bit 7 of entry+1 -> GetTextColor $04 -> $21|$04 grey
;                    (btlgfx_main.asm:11271-11278, :10704)
;   the number    the highlighted row's cost, $2095,x -> w7e6178 -> the NMI
;                 drawer (btlgfx_main.asm:13027, :19690, :854)
;   the confirm   `lda $2093,x / bmi` refuses a disabled row
;                 (btlgfx_main.asm:19659-19663)
;   the charge    GetMPCost's character arm, `lda a:$0003,x`  (:13296)
;
; Three of those four live in bank C1.  A hook in any of them would be three
; hooks that have to agree; moving the byte they all read costs zero C1 bytes
; and makes it structurally impossible for the four to disagree.
;
; It is self-restoring, which is why it runs at every tier including zero.
; The write is not a mutation of the previous value; it is recomputed
; absolutely, from MagicProp through Ot6SpellMP, every pass.  At 0 tier steps
; Ot6FoldTier hands back the base id and Ot6SpellMP reproduces the
; number ValidateSpellList put there (that identity is argued in Ot6SpellMP's
; header).  So pressing L back down to 0 BP restores the base prices by the
; same code path that raised them, and there is no stale state to leak into
; the next turn.  An early-out at steps == 0 would break that.
;
; When it runs.  Ot6Boost calls it on every L/R edge that moves the bank,
; through Ot6RecheckMagic on the same instruction stream, and Ot6ActionEnd
; sets vanilla's recheck request (bit 7 of $3204,x, consumed by AfterAction2's
; `asl $3204,x / bcc / jsr UpdateEnabledMagic`) when it consumes a pending, so
; the prices track the boost live and fall back when it is spent.  A spell's
; charge never depends on this having run (Ot6QueueFold re-prices it at queue
; time regardless).  A summon's does: row 0's byte is its only price
; (#251, Ot6QueueFold's header), kept current by the L/R edge's direct call.
;
; entry (jsl from UpdateEnabledMagic's head): a8/i8, a battle-loop caller.
; x = the entity offset, db=$7e.  preserves a/x/y and P.
.proc Ot6FoldPrices
        .a8
        php
        longi
        .i16
        pha
        phx
        phy
        txa                     ; width-neutral character test
        cmp     #$08
        bcs     @out            ; monsters have no boost and no spell list
        ; x is the only register the 65816 can index a long address with
        ; (`lda f:tbl,y` has no encoding), and this walk needs it three
        ; different ways per row (row cursor, caster, list row), so
        ; the two invariants live in scratch and x is working state.
        stx     OT6_SCR_SLOT2   ; the caster's entity offset
        jsl     Ot6FoldSteps    ; -> OT6_SCR_BIT (0 restores the base prices)
        ; --- row 0: the equipped esper, if he has one ---
        ; The $ff test below is the whole gate, and it is sufficient:
        ; InitBattle $ff-fills $2000-$341f before its one call to InitSkills
        ; (battle_main.asm:6096), the list-fill loop never writes row 0
        ; (:14644 starts at row 1), and ValidateSpellList writes row 0 only
        ; for a character who really has magicite equipped (:14556-14566).
        ; Not $3f2e: that mask means "has already summoned this battle", the
        ; once-per-battle flag UpdateEnabledMagic uses to disable the row,
        ; and a disabled row still wants the right number beside it.
        longa
        lda     $302c,x
        tax                     ; -> the caster's first list row
        shorta0
        lda     a:$0000,x       ; the esper index ValidateSpellList stored
        cmp     #$1b            ; $ff (no magicite) or anything outside the
        bcs     @rows           ;   esper range: no summon row to price.  This
                                ;   byte is the summon's whole charge:
                                ;   GetMPCost's summon arm reads it and
                                ;   nothing re-prices it after (#251)
        clc
        adc     #$36            ; -> the esper's own MagicProp record
        phx                     ; the row
        ldx     OT6_SCR_SLOT2   ; the caster (Ot6MagicPrice wants the entity)
        jsl     Ot6MagicPrice
        plx                     ; the row back
        sta     a:$0003,x
        ; --- rows 1..78: the caster's packed spells, then his lores ---
        ; Each row names its own id (#541: the lists are packed per caster,
        ; ot6_dense.asm, so a row is no longer a master-list position):
        ; rows 1..54 hold the spell id itself, rows 55..78 a lore's number,
        ; id - $8b (battle_main.asm:14648), so the segment says which.
@rows:  ldx     #$0001
        stx     OT6_SCR_IDX     ; r, the row (word store: the high byte must
                                ;   stay 0 for the bumps below)
@row:   ldx     OT6_SCR_SLOT2   ; the caster
        longa
        lda     OT6_SCR_IDX
        asl2
        clc
        adc     $302c,x
        tax                     ; -> this caster's row r
        shorta0
        lda     a:$0000,x       ; the row's id byte
        cmp     #$ff
        beq     @next           ; an empty row: nothing to price
        pha
        lda     OT6_SCR_IDX
        cmp     #55             ; carry: a lore row
        pla
        bcc     @real
        adc     #$8b - 1        ; carry set: + $8b, the lore's attack id
@real:  cmp     #$99
        beq     @next           ; Step Mine: its price is the play clock's,
                                ;   not MagicProp's (battle_main.asm:14670),
                                ;   so recomputing the row would overwrite the
                                ;   one price in the game this walk cannot
                                ;   reproduce.  Ot6QueueFold skips it too, so
                                ;   both surfaces stay vanilla together
        pha                     ; [$01,s] the real id
        phx                     ; the row
        lda     $03,s           ; the real id (parked under the row pointer)
        ldx     OT6_SCR_SLOT2   ; the caster
        jsl     Ot6MagicPrice   ; -> the fold's tier price, or the escalated
                                ;   one, by Ot6InFoldTbl's single answer
        plx                     ; the row back
        sta     a:$0003,x       ; the byte: grey, number, confirm and charge
        pla                     ; drop the parked id
@next:  longa
        lda     OT6_SCR_IDX
        inc
        sta     OT6_SCR_IDX
        cmp     #$004f          ; rows 1..78: 54 spells + 24 lores, the same
        shorta0                 ;   count UpdateEnabledMagic's own loop walks
        bcc     @row            ;   (:14797)
@out:   ply
        plx
        pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ price a costed verb's action at queue time ]

; vanilla's GetMPCost (battle_main.asm) returns a cost only for magic, lore,
; summon and x-magic; every other command (Blitz, SwdTech, Tools, the free
; floor, the free-exception verbs) falls through it returning 0, so the
; universal charge at CalcAttackEffect (the $3a4c subtract, and its
; insufficient-mp fizzle) never fires for them. this hook runs on the same A
; the queue store consumes, right after GetMPCost: for the three costed verbs
; it swaps the 0 for the kit price, keyed by the resolved id already sitting
; in $3a7b at queue time:
;   blitz  ($0a): attack id  $5d-$64   (FixPlayerAttack's +$5d)
;   swdtech($07): attack id  $55-$5c   (FixPlayerAttack's +$55)
;   tools  ($09): tool item id $a3-$aa (Cmd_09 resolves it as $b6-$a2)
; those three id ranges are disjoint, so one $ff-terminated (key,cost) table
; serves all three; the command gate keeps a stray id under any other verb
; from matching a row. an id absent from the table charges 0, so a
; missing price is free rather than a garbage charge, and every command that is
; not one of the three returns vanilla's own A untouched (magic stays priced
; on its own baseline, the free floor stays free).
;
; steal (cmd $05) is a fourth costed verb, but a single ability rather than a
; list: FixPlayerAttack omits it from CmdWithAttackTbl, so it never earns a
; per-ability id in a disjoint range (its queue-time $3a7b is the menu's raw
; attack byte, not a table key). so it takes a flat-cost path keyed on the
; command alone (cmd $05 -> 2 MP) and never consults the id table. (routing
; it through the table would also have to avoid a collision: steal's own
; special-effect id $a4, set at execute time in Cmd_05, is already the tool
; key for Bio Blaster.) only the basic Fight command is free; every other
; verb costs MP as its kit comes online.
;
; the charge and the refusal are both already universal (they act on whatever
; $3620 -> $3a4c holds); the only magic-specific piece is the menu grey-out /
; cost display (CheckMagicEnabled), which is the menu-bank work this
; flag waits on. that is why a hidden charge must not ship enabled: the menu
; still shows these verbs no number.
;
; Which arms escalate is ONE test, the same test the damage half already
; makes (#219, refined by the owner 2026-09-17): a verb's price escalates
; exactly when Ot6BoostDmg multiplies it.  So the gate list over there IS the
; exemption list over here, and the two halves of the boost canon cannot come
; to different answers.
;
;   * @boosted (tools $09, blitz $0a) escalates: neither command is in
;     Ot6BoostDmg's gate, the row keeps one id no matter the boost, and the
;     boost buys it x2/x4/x8.  So does @dance (cmd $13, also ungated).  The
;     base price takes x2.5 per pending level, through Ot6BoostPriceFor,
;     capped at 99.
;   * @swdtech (cmd $07) is gated, so it is flat here: its BP was already
;     spent on the tech.  Ot6BushidoTier / Ot6QueueFold left $3a7b at the
;     tech the boost bought, whose own per-tech price is what is charged.
;     BP buys the tier, MP prices the cast.
;   * @steal (cmd $05) and @rage (cmd $10) are gated, so they are flat at
;     every boost level.  They are CHANCE verbs: the boost converts variance
;     into reliability across a spread of outcomes that are not merely
;     damage, and it is already paid for in BP, the scarce resource.  MP
;     scales with magnitude; BP alone pays for certainty.  Slot (cmd $0f) is
;     gated too and would be flat for the same reason; it has no arm here
;     because it is unpriced (base 0), not because it was overlooked.
;   * Filch and Bestow ride cmd $05's gate with Steal.  Bestow's boost buys
;     pips, which are their own price, so it is flat; Filch's buys a shield
;     a point and pays per shield (#469, Ot6ThiefCharge's Ot6PerPointPrice
;     arm), as Trickshot's multiplied coin escalates there.
;
; entry (jsl from CreateAction, right after jsr GetMPCost): a8/i16,
; A = vanilla cost, X = attacker entity, Y = queue slot. db=$7e (the site
; Ot6QueueFold reads $3a7a/$3a7b from one instruction later). preserves X
; and Y (the store needs Y, Ot6QueueFold needs X); returns A = final cost.

.proc Ot6AbilityCost
        .a8
        .i16
        php
        longi
        pha                     ; vanilla cost, parked (restored if we defer)
        lda     $3a7a           ; command
        cmp     #$05
        beq     @steal          ; steal: one verb, one flat price, no id
        cmp     #$13
        beq     @dance          ; dance: flat, paid at dance-START only
        cmp     #$10
        beq     @rage           ; rage: the same shape as dance
        cmp     #$0f
        beq     @slot           ; slot: Setzer's table, flat
        cmp     #$0d
        beq     @paint          ; sketch: Relm's list (#538)
        cmp     #$0b
        beq     @runic          ; runic: the Rune Knight's list (#563)
        ; no cmd-$11 arm: Leap is free.  It is never rendered on any
        ; surface, and it shares the Fight row on the Veldt (Ot6VeldtRow,
        ; battle_main.asm), where the free floor has to survive it.  Falling
        ; out of this chain hands back vanilla's own cost for cmd $11, 0.
        cmp     #$07
        beq     @swdtech        ; swdtech: boost bought the tech tier, and the
                                ;   row it picked is priced at its own price
        cmp     #$09
        beq     @tools          ; tools
        cmp     #$0a
        beq     @boosted        ; blitz
        pla                     ; some other verb: hand back vanilla's cost
        plp
        rtl
@steal: ; steal is not one ability; it is the first row of Locke's thief
        ; submenu, and the row the player picked is in $3a7b (see
        ; Ot6ThiefListOpen's header for why that byte is free under this
        ; command).  Filch and Bestow price from Ot6ThiefCostTbl, keyed on
        ; that byte; everything else (the Steal row itself, the $ff a
        ; Confused or AI-issued Steal queues) falls through to
        ; Ot6StealCost, the single authority for Steal's price.  A Gogo's
        ; Mimic of any of these rows does not come through here at all:
        ; mimicreplace copies the row's command/attack word without
        ; CreateAction, so the copy is free (4 / 6 / 5 MP for Locke, 0 for the
        ; copier; #261, tools/tests/battle_mimicboost.lua).
        pla                     ; drop the parked cost (0 for steal)
        lda     $3a7b           ; the row the submenu queued
        jsl     Ot6ThiefIsNew   ; carry set = a kit row past Steal (A kept)
        bcc     @plainsteal
        jsl     Ot6ThiefCharge  ; its price: flat, but Trickshot's escalates
                                ;   (its boost multiplies) and a Master's Mark
                                ;   queued under three points costs nothing
        plp
        rtl
@plainsteal:
        jsl     Ot6StealCost    ; the flat price, one authority, at every
                                ;   boost level.  Cmd $05 is in Ot6BoostDmg's
                                ;   gate, so the boost multiplies nothing: it
                                ;   buys the rare/guarantee ladder
                                ;   (Ot6StealBoostLevel), which is certainty
                                ;   across a spread of outcomes rather than
                                ;   magnitude, and the BP is what pays for it
        plp
        rtl
@dance: ; dance (cmd $13) is priced at the commit moment only: the mid-dance
        ; turns queue through the same CreateAction (RandDanceAction,
        ; battle_main.asm:617), but by then Cmd_13 has set the actor's DANCE
        ; status ($3ef8 bit 0).  one payment starts the whole-battle state,
        ; and every locked-in step is free.  a stumbled start (Cmd_13's
        ; @17af arm) starts nothing and pays no MP: Ot6DanceStumble drops
        ; the price this arm queued before the charge reads it (#313); its
        ; boost bought the roll's odds and is spent (#473).  the next
        ; commit is a fresh start and is priced here again.
        ; X = attacker entity at this hook (the site contract above).
        pla                     ; drop the parked cost (0 for dance)
        lda     $3ef8,x         ; status 3
        lsr                     ; bit 0 = already dancing (a mid-dance turn)
        bcc     :+
        lda     #$00            ; locked-in step: free
        plp
        rtl
:       jsl     Ot6DanceCost    ; dance-start: the base price, one authority
        jsl     Ot6BoostPriceFor        ; ...x2.5 per pending boost.  Dance is
                                        ;   the one possess-verb that DOES
                                        ;   escalate: cmd $13 is not in
                                        ;   Ot6BoostDmg's gate list, so every
                                        ;   step of the dance the start pays
                                        ;   for swings at x2/x4/x8 (the start
                                        ;   records its tier, OT6_DANCETIER,
                                        ;   and Ot6BoostLevel hands it to each
                                        ;   step, #294).  One test, and Dance
                                        ;   lands on the other side of it
                                        ;   from Rage
        plp
        rtl
@rage:  ; rage is the other possess-verb: flat, charged once at Rage-start,
        ; and every possessed turn after it free.  The discriminator is the
        ; same shape dance uses: Cmd_10 sets the actor's RAGE status ($3ef9
        ; bit 0) on the start turn, and every later possessed turn re-enters
        ; command $10 with the bit already set.  X = attacker entity at this
        ; hook (the site contract above).  A refused start must not lock the
        ; trance for free either; that is Ot6RageStartGate's job in Cmd_10.
        pla                     ; drop the parked cost (0 for rage)
        lda     $3ef9,x         ; status 4
        lsr                     ; bit 0 = already raging (a mid-trance turn)
        bcc     :+
        lda     #$00            ; locked-in possessed turn: free
        plp
        rtl
:       jsl     Ot6RageCost     ; rage-start: the flat price, one authority,
                                ;   at every boost level.  Cmd $10 is in
                                ;   Ot6BoostDmg's gate, so the boost
                                ;   multiplies nothing: it buys the trance's
                                ;   coin (Ot6RageCoin), certainty across a
                                ;   spread of effects rather than magnitude,
                                ;   and the BP is what pays for it
        plp
        rtl
@slot:  ; Setzer's table (ot6_setzer.asm): the row the submenu queued is in
        ; $3a7b (FixPlayerAttack's Slot arm keeps a row id rather than mapping
        ; it as a reel), and a reel spin's $3a7b is its mapped attack, which
        ; the leaf prices 0, as Slot always was.  Flat at every boost level:
        ; cmd $0f is in Ot6BoostDmg's gate.  Every row's boost buys passes
        ; (Jackpot's rolls, Coin Toss's tosses, Hired Help's hires), and Coin
        ; Toss and Hired Help are paid in gil (Ot6CoinGil), so no MP price
        ; here escalates.
        pla                     ; drop the parked cost (0 for slot)
        lda     $3a7b
        jsl     Ot6SetzerCost
        beq     :+
        pha                             ; Jackpot, the one priced row: a throw
        lda     OT6_BOOST_REVEALED,x    ;   queued under a full boost pays its
        cmp     #$03                    ;   price; one queued under less rolls
        pla                             ;   nothing (Ot6JackpotDice) and pays
        bcs     :+                      ;   nothing (pla keeps the carry)
        lda     #$00
:       plp
        rtl
@paint: ; Relm's list (ot6_paint.asm): the row the list queued is in $3a7b,
        ; free under command $0d as under Steal; Sketch's row and an unlisted
        ; Sketch's $ff are free, as Sketch always was
        pla
        lda     $3a7b
        jsl     Ot6PaintCharge
        plp
        rtl
@runic: ; the Rune Knight's list (ot6_rune.asm): the row the list queued is
        ; in $3a7b, free under command $0b; Runic's row, and the $00 of a
        ; Runic the engine chose, are free, as Runic always was
        pla
        lda     $3a7b
        jsl     Ot6RuneCharge
        plp
        rtl
@swdtech:
        ; SwdTech's boost was already spent, on the tech: Ot6BushidoTier left
        ; $3a7b at the row the BP bought, and that row's own table price is
        ; what should be charged.  So no escalation here -- BP buys the tier,
        ; MP prices the cast, and the ladder is already monotonic in the tech
        ; index (#219: "unchanged, already escalating by tier").
        ; (Retort's riposte passes here too, priced as the stance;
        ; CheckRetal's @4cc3 then takes that price off, Ot6RiposteFree)
        pla                     ; drop the parked cost (it is 0 for these)
        lda     $3a7b           ; the resolved attack id
        jsl     Ot6CostFor      ; pure table scan: id -> cost in A
        plp
        rtl
@tools: ; a Tool is the @boosted price, twice when Edgar's Overclock fires
        ; it (Ot6ToolPrice, the leaf the drawn row and the confirm take)
        pla
        lda     $3a7b
        jsl     Ot6ToolPrice
        plp
        rtl
@boosted:
        ; Blitz and Tools keep one id no matter the boost, and boost buys them
        ; Ot6BoostDmg's x2/x4/x8, so the price is the row's times 2.5 per
        ; pending level (#219).  X is still the attacker entity (the site
        ; contract above), which is the caster Ot6BoostPriceFor reads the
        ; pending boost of.
        pla                     ; drop the parked cost (it is 0 for these)
        lda     $3a7b           ; the resolved id (attack id / tool item id)
        jsl     Ot6BlitzPrice   ; the row's price at the pending boost
        plp
        rtl
.endproc

; [ a Blitz's price for this caster ]
; Ot6AbilityCostTbl's row, x2.5 per pending boost (Ot6BoostPriceFor), except
; a blitz the multiplier never reaches (Mantra: Ot6SpellNoNumber), whose
; boost buys nothing and which is flat at every boost, as NoiseBlaster is
; (Ot6ToolPrice).  The list's drawn number, its grey and confirm
; (Ot6BlitzListOpen, Ot6KitRowCost) and the charge (Ot6AbilityCost) all
; come here.  in: A = the blitz's attack id, X = the caster's entity offset.
; out: A = the price.  a8/i16, db=$7e; preserves X and Y.
.proc Ot6BlitzPrice
        .a8
        .i16
        jsl     Ot6SpellNoNumber
        bcc     :+
        jml     Ot6CostFor      ; flat: the row's base
:       jsl     Ot6CostFor      ; the row's base
        jml     Ot6BoostPriceFor        ; x2.5 per pending boost, capped at 99
.endproc

; [ the same, for the caster whose menu is open ($62ca) ]
; in: A = the blitz's attack id.  out: A = price.  a8/i16, db=$7e;
; preserves X and Y.
.proc Ot6PendBlitzPrice
        .a8
        .i16
        phx
        pha
        lda     $62ca           ; active caster slot
        longa
        and     #$0003
        asl                     ; slot -> entity offset
        tax
        shorta0
        pla
        jsl     Ot6BlitzPrice
        plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ price one ability by its id: the reusable cost authority ]
;
; the table scan, split out of Ot6AbilityCost so the menu bank can price a row
; without running the command gate. Ot6AbilityCost reads $3a7a/$3a7b at queue
; time; a menu row already holds the id it is about to draw, so it needs only
; this leaf. Pure: id in A, cost in A ($00 if the id is unpriced), reads no
; $3a7x. keys are disjoint per verb (blitz $5d-$64, swdtech $55-$5c, tools
; $a3-$aa), so the id alone selects the row. preserves X and Y; a8/i16.
; rtl (jsl): one entry for bank F0 and any cross-bank caller.
.proc Ot6CostFor
        .a8
        .i16
        phx
        pha                     ; park the id to match against each table key
        ldx     #$0000
@scan:  lda     f:Ot6AbilityCostTbl,x
        cmp     #$ff
        beq     @free           ; ran off the table: unpriced id is free
        cmp     $01,s           ; table key vs the parked id
        beq     @hit
        inx
        inx                     ; 2-byte records: key, cost
        bra     @scan
@hit:   lda     f:Ot6AbilityCostTbl+1,x
        bra     @done
@free:  lda     #$00
@done:  sta     $01,s           ; overwrite the parked id with its cost
        pla                     ; A = cost
        plx
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the second keyed table, for Locke's thief submenu ]
;
; Why a second table rather than rows in Ot6AbilityCostTbl.  The thief rows
; are $56-$58, which sit inside SwdTech's $55-$5c key range: they are
; AttackName pad slots, and SwdTech's ids are attack ids in the same space
; (SwdTech draws its names from BushidoName, which is why the pad was free;
; see Ot6ThiefListOpen).  Putting them in the shared table would break the
; disjointness Ot6CostFor's scan relies on and would price a boosted SwdTech
; row as a Filch.  Two tables, each reached from its own arm of
; Ot6AbilityCost's command gate, keeps the key spaces disjoint.
Ot6ThiefCostTbl:
        .byte   OT6_THIEF_FILCH,  6     ; Filch: shield -> boost point
        .byte   OT6_THIEF_BESTOW, 5     ; Bestow: hand a boost point to an ally
        .byte   OT6_THIEF_MUG,    4     ; Mug: a swing that steals (Steal's 4)
        .byte   OT6_THIEF_TRICK,  4     ; Trickshot: escalates (Ot6ThiefCharge)
        .byte   OT6_THIEF_DISMANTLE, 8  ; Dismantle: the corrode
        .byte   OT6_THIEF_APPRAISE, 3   ; Appraise: Scan's 3 (Strago's Analyze)
        .byte   OT6_THIEF_MARK,   99    ; Master's Mark: the divines' ceiling
        .byte   $ff
        ; no Steal row: Ot6StealCost is its authority and the @steal arm
        ; routes the Steal row, and every Steal this menu did not issue, to
        ; that leaf.  A row here would make two numbers for one price.

; [ price one thief row by its id, Ot6CostFor's twin on the second table ]
; Pure: id in A, cost in A ($00 if the id is unpriced; an unpriced id is free
; rather than a garbage charge, the same ruling Ot6CostFor makes).  preserves
; X and Y; a8/i16.  rtl.
.proc Ot6ThiefCostFor
        .a8
        .i16
        php
        longi
        phx
        pha                     ; park the id to match against each table key
        ldx     #$0000
@scan:  lda     f:Ot6ThiefCostTbl,x
        cmp     #$ff
        beq     @free           ; ran off the table: unpriced id is free
        cmp     $01,s           ; table key vs the parked id
        beq     @hit
        inx
        inx                     ; 2-byte records: key, cost
        bra     @scan
@hit:   lda     f:Ot6ThiefCostTbl+1,x
        bra     @done
@free:  lda     #$00
@done:  sta     $01,s           ; overwrite the parked id with its cost
        pla                     ; A = cost
        plx
        plp
        rtl
.endproc

; [ can the dancer pay the start?  Cmd_13's lock-out gate ]
;
; carry set = the queued cost ($3a4c, staged from the cost queue at action
; load, battle_main.asm:425) exceeds the attacker's current MP.  Cmd_13
; consults this before setting the DANCE status: the universal fizzle
; refuses only the cast, and the status set in the command body would
; otherwise start the whole-battle state unpaid.
;
; A paid start also records the dance's boost (#294).  The boost buys a Dance
; its multiplier, and the dance it starts is a whole-battle state whose every
; later step is an automatic turn with no menu, so no pending boost of its
; own.  Ot6ActionEnd spends the pips at the end of this start turn, so the
; tier the start bought is kept in OT6_DANCETIER and Ot6BoostLevel hands it
; to every step of the dance (see @dance in Ot6AbilityCost for the price,
; paid once at this start).  A locked-in step (DANCE already set) records
; nothing: the dance keeps the tier its start bought.
;
; entry: jsl from Cmd_13, a8/i8 (command context), y = attacker entity,
; db=$7e.  clobbers a; preserves x/y.
.proc Ot6DanceStartGate
        .a8
        rep     #$20
        .a16
        lda     $3c08,y         ; current MP (16-bit; y indexes fine under i8)
        cmp     $3a4c           ; carry set = MP >= cost (affordable)
        sep     #$20
        .a8
        bcs     @ok
        sec                     ; cannot pay: the start must not lock
        rtl
@ok:    lda     $3ef8,y         ; status 3
        lsr                     ; bit 0 = already dancing: a locked-in step
        bcs     @go
        phx
        tyx
        lda     OT6_BOOST_REVEALED,x    ; the start's pending boost
        sta     f:$7e0000+OT6_DANCETIER,x
        plx
@go:    clc
        rtl
.endproc

; [ a stumbled Dance start: no MP, and the boost spent ]
;
; Off its terrain a Dance start can stumble (Cmd_13's roll, tilted by the
; start's boost: Ot6DanceTerrain, #473): the DANCE status is cleared again,
; the dancer spends the turn on the "Stumbled!!" self-action, and no dance
; begins.  The MP price buys the dance's magnitude, its whole-battle state at
; the bought multiplier, and none of it began, so it is not charged (#313):
; the price is still only queued in $3a4c, charged by CalcAttackEffect when
; the stumble's self-action executes, and is cleared here before that.  The
; boost bought something that did happen: the odds of the roll that was
; taken (1/2, 1/4, 1/16 or never, by the tier).  So the pending pips stay
; pending and Ot6ActionEnd spends them at the end of this turn, as it spends
; a Steal's that came up empty or a Rage coin's that showed Fight: no regen
; pip, and the folded prices fall back on its spend arm (owner, #473; before
; it the stumble dropped them, #313).  A locked-in step that stumbles (a
; second dancer moved the background) already queued 0 and holds no pending
; boost, so this changes nothing there.
;
; entry: jsl from Cmd_13's stumble arm, a8/i8, y = attacker entity (a
; character: only a character dances), db=$7e.  clobbers a; preserves x/y.
.proc Ot6DanceStumble
        .a8
        stz     $3a4c           ; the queued MP: CalcAttackEffect charges 0
                                ;   (8-bit, vanilla's own imp clear at
                                ;   InitPlayerAction; $3a4d is never set)
        rtl
.endproc

; [ a costed action the pool cannot pay keeps its boost (#450) ]
;
; CalcAttackEffect's universal MP check refuses the cast (a spell, Blitz,
; SwdTech, a Tool, a Dance start whose pool moved after the commit) and
; charges no MP.  The pips raised for it are still only pending, and
; Ot6ActionEnd would spend them on a cast that never happened.  Dropping
; them here, while they are only pending, ends the turn as an unboosted
; one: the bank untouched, the regen pip earned, the folded prices falling
; back (the same request Ot6KeepBoost and Ot6RageStartGate make).  One
; place serves every verb; the Rage and Dance start gates drop earlier for
; their own trance, and this finds nothing pending after them.
;
; X-Magic queues two spells on one pending boost, and Ot6QueueFold folded
; both to the boosted tier at the commit.  The turn's last spell is the one
; that decides: Ot6ActionEnd runs once, after it.
;   - The first spell refused with the second still to come (the command
;     list's next entry, $32cc,x, is not $ff; ExecAction moved it there
;     before ExecCmd): the boost is kept for the second spell, which casts
;     at its folded tier and spends it.  The refusal is marked in
;     OT6_FIZZLED.
;   - The second spell refused (resumed through $3406, bit 6 clear; see
;     Ot6NoActionMark): the boost is dropped only if the first was refused
;     too.  If the first cast, it bought that tier and is spent.
;   - A fresh turn's one action refused (bit 6 set, nothing to follow):
;     dropped.
;
; entry: jsl from CalcAttackEffect's fizzle arm, a16/i8, x = attacker entity,
; db=$7e.  Preserves a, x, y and flags.
.proc Ot6FizzleDropBoost
        .i8                     ; CalcAttackEffect's width, not the file's:
                                ;   `cpx #$08` assembled for i16 left a $00
                                ;   (BRK) after it, so every fizzle crashed
        php
        sep     #$20
        .a8
        pha
        cpx     #$08
        bcs     @out            ; monsters hold no boost
        lda     $32cc,x         ; the command list's next entry
        inc                     ;   ($ff: nothing follows this spell)
        bne     @defer
        bit     $3406           ; bit 6 set = a fresh turn
        bvs     @drop
        lda     $3018,x         ; the second spell: was the first refused?
        and     f:$7e0000+OT6_FIZZLED
        beq     @out            ; no: the first cast and bought the tier
@drop:  jsl     Ot6KeepBoost
        bra     @out
@defer: lda     $3018,x         ; the second spell spends it; mark the
        ora     f:$7e0000+OT6_FIZZLED  ;   refusal for it
        sta     f:$7e0000+OT6_FIZZLED
@out:   pla
        plp
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the boost level this action's damage multiplier buys ]
;
; Ot6BoostDmg's one question, asked of the queued action: the actor's pending
; boost, except on a Dance step, where it is the tier the dance's start
; bought (OT6_DANCETIER, recorded by Ot6DanceStartGate).  On the start step
; the two are the same number; on every later step the pending boost is 0,
; since a dancer never opens a menu to raise one, and the recorded tier is
; what the start paid for.  A step is the queued command Dance ($3a7c, which
; InitPlayerAction copies out of the queue and nothing rewrites mid-action)
; by an actor whose DANCE status is set; a stumbled start has cleared it.
;
; a8, either index width; x = the actor's entity offset (a character: the
; caller has already refused monsters).  out: A = the level, Z set when 0.
; preserves x/y.
.proc Ot6BoostLevel
        .a8
        lda     $3a7c           ; the queued command
        cmp     #$13
        bne     @pend
        lda     $3ef8,x         ; status 3
        lsr                     ; bit 0 = dancing
        bcc     @pend
        lda     f:$7e0000+OT6_DANCETIER,x
        rtl
@pend:  lda     $3a7d           ; Terra's fourth fold: an Ultima the boost
        cmp     #OT6_ULTIMA_ID  ;   bought as a tier (Ot6QueueFold marked
        bne     @live           ;   it) takes no multiplier on top, the
        lda     $3018,x         ;   fold's own rule; an Ultima cast from a
        and     f:$7e0000+OT6_ULTIMAFOLD  ; Ragnarok's list keeps it
        beq     @live
        lda     #$00
        rtl
@live:  lda     OT6_BOOST_REVEALED,x
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ the Dance price: one authority for the charge and the menu ]
;
; Dance is flat, paid at start: one payment starts a whole-battle state and
; funds every subsequent turn's verb for the rest of the battle (each
; locked-in step is free), so it prices above the per-use signature verbs
; (Steal 4, Pummel 4) while staying payable from Mog's pool (base 16 MP +
; level gains).  Pure leaf, the Ot6CostFor shape: cost in A, preserves X and
; Y; rtl so the menu decorator (bank F0 via C1) and the charge read one
; number.
.proc Ot6DanceCost
        .a8
        lda     #$08
        rtl
.endproc

; [ the Steal price: the flat verb's one authority ]
;
; 4 MP.  Locke joins at Narshe holding 31 MP (LV6); 4 is between Fire's and
; Cure's cost as a fraction of that pool, and matches the cheapest row of
; each ladder kit (Pummel $5d, Dispatch $55, and AutoCrossbow $aa are all 4).
;
; What this price still cannot do: it cannot be displayed.  Steal is a
; top-level battle command, and command_window_data_set (btlgfx_main.asm:10099)
; writes two things per row, the command byte and a GetTextColor
; colour off the DISABLED flag (:10704, `and #$80`), through MenuText::_4
; (:45136), four fixed 8-byte records with no number command in them.  There is
; no numeric field in that window to write a price into, which is why this is a
; pure leaf in the Ot6DanceCost/Ot6CostFor shape rather than an inline
; immediate: a submenu row decorator reads this and the drawn price and the
; charged price cannot disagree.
;
; Pure leaf: cost in A, preserves X and Y, rtl.
.proc Ot6StealCost
        .a8
        lda     #$04
        rtl
.endproc

; [ the Rage price: the same rule as Dance, for the other possess-verb ]
;
; One payment starts the whole-battle possessed state, so the price is per
; battle, not per turn -- the same rule Dance uses.  A per-rage formula
; (price by the rolled special's own spell cost) is not used: the special is
; rolled rather than chosen, and it would double-charge control already
; surrendered.
;
; This leaf tail-calls Ot6DanceCost rather than repeating the literal, so
; the two prices cannot drift.  Pure leaf: cost in A, preserves X and Y, rtl.
.proc Ot6RageCost
        .a8
        jmp     Ot6DanceCost    ; tail-call: same bank, its rtl returns for us
.endproc

; [ can the hunter pay the trance?  Cmd_10's lock-out gate ]
;
; The twin of Ot6DanceStartGate, for the same reason: the universal
; insufficient-MP fizzle refuses the cast, but it runs
; after the command body, so a Gau who cannot pay would keep the whole-battle
; RAGE status for free and every possessed turn after it costs 0.  A fizzled Rage
; must not lock the whole-battle state for nothing.  When the queued cost
; ($3a4c, staged at action load) exceeds the pool, Cmd_10 skips the status set
; and the beast flag entirely and runs the plain exec, whose fizzle shows the
; standard refusal surface.  Mid-trance turns queue at 0 (Ot6AbilityCost's
; cmd-$10 arm), so this gate never fires on a possessed turn.  A refusal also
; drops the pending boost (#330): see the arm below.
; entry: jsl from Cmd_10, a8/i8 (command context), y = attacker entity, db=$7e.
; clobbers a.  out: carry set = cannot pay.
.proc Ot6RageStartGate
        .a8
        rep     #$20
        .a16
        lda     $3c08,y         ; current MP (16-bit; y indexes fine under i8)
        cmp     $3a4c           ; carry set = MP >= cost (affordable)
        sep     #$20
        .a8
        bcs     @ok
        ; cannot pay (the pool moved between the commit and the resolve): no
        ; trance begins, and the boost raised for the possession's coin
        ; bought nothing, so it is dropped while it is still only pending
        ; (#330; a Dance that stumbles off its roll spends instead, #473:
        ; that boost bought the roll).  Without this
        ; Ot6ActionEnd spent the pips on the fizzle.  The turn then ends as
        ; an unboosted one: regen pip included.
        lda     #$00
        sta     OT6_BOOST_REVEALED,y    ; the pending pips: nothing to spend
        lda     $3204,y
        ora     #$80            ; vanilla's "recheck enabled magic" request,
        sta     $3204,y         ;   so the folded prices fall back
        sec                     ; cannot pay: the trance must not lock
        rtl
@ok:    clc
        rtl
.endproc

; (key, cost) pairs, $ff terminates. keys are the id already in $3a7b
; at queue time, disjoint across the three verbs. names below are the ones
; the screen prints (the FF3-US translation); where an internal
; disassembly label differs it is marked as such and never used as the
; primary.
;
; Costs are placeholders, tuned so each kit's price roughly tracks vanilla
; magic's cost-as-fraction-of-pool at the level the ability arrives.  Bum
; Rush ($64) and Cleave ($5c), each kit's divine top tier, anchor at 99 MP,
; the series' own display ceiling: every OT6 price drawer renders two
; digits (ListText cmd $02, btlgfx_main.asm:15045-15073, and
; Ot6LoadoutDrawCost, ot6_loadout_page.asm:375), so 100 would print as
; garbage rather than as a big number.
Ot6AbilityCostTbl:
        ; -- Blitz (Sabin), cmd $0a, attack ids $5d-$64.  levels are
        ;    BlitzLevelTbl.
        .byte   $5d,  4         ; Pummel     L1
        .byte   $5e, 10         ; AuraBolt   L6
        .byte   $5f, 13         ; Suplex     L10
        .byte   $60, 17         ; Fire Dance L15
        .byte   $61, 16         ; Mantra     L23
        .byte   $62, 28         ; Air Blade  L30
        .byte   $63, 50         ; Spiraler   L42
        .byte   $64, 99         ; Bum Rush   L70, the 99 anchor
        ; -- SwdTech (Cyan), cmd $07, attack ids $55-$5c.  levels are
        ;    BushidoLevelTbl.  names are BushidoName, the table the SwdTech
        ;    window renders from.  This column stays monotonic with the tech
        ;    index: the boost window offers techs weakest->strongest and the
        ;    row is the boost level, so a dearer 2x row than 3x row would
        ;    read as a bug.  BP below is kits.md's column; the window itself
        ;    is the three best techs known at 1, 2 and 3 BP (Ot6BushidoPick).
        .byte   $55,  4         ; Dispatch     BP1
        .byte   $56, 10         ; Retort       BP1
        .byte   $57, 13         ; Slash        BP1
        .byte   $58, 16         ; Quadra Slam  BP2
        .byte   $59, 18         ; Empowerer    BP2
        .byte   $5a, 28         ; Stunner      BP3
        .byte   $5b, 50         ; Quadra Slice BP3
        .byte   $5c, 99         ; Cleave       BP3 (the 3-BP row only, from the Phantom Train farewell), the 99 anchor
        ; -- Tools (Edgar), cmd $09, tool ITEM ids $a3-$aa.  names are
        ;    item_name_en.json's, i.e. what the Tools window prints.
        .byte   $aa,  4         ; AutoCrossbow
        .byte   $a3,  6         ; NoiseBlaster
        .byte   $a4,  8         ; Bio Blaster
        .byte   $a5,  6         ; Flash
        .byte   $a8, 16         ; Drill
        .byte   $a6, 18         ; Chain Saw
        .byte   $a7, 10         ; Debilitator
        .byte   $a9, 14         ; Air Anchor
        ; Overclock (the divine "use two tools") has no single tool item id:
        ; its price is the sum of the two tools it fires, wired when
        ; Overclock is built.  Tools does not take the 99 anchor: the sum of
        ; two tools tops out at 34 (Chain Saw 18 + Drill 16).
        .byte   $ff

; ------------------------------------------------------------------------------

; [ battle mp is universal: every character keeps their save's pool ]
;
; vanilla's battle init loads every character's MP through LoadCharProp
; (battle_main.asm:6621-6640) and then clears it again unless a magic/lore
; command init set the has-mp flag ($f8 bit 0), i.e. unless the character
; knows a spell or has an esper equipped (InitCmdList @53a5..@5408;
; InitCmd_03/04 reach InitCmd_05's `lda #$01 / tsb $f8` only when
; ValidateSpellList counted a spell into $f6 or left an esper in $f7).
; Under the live MP economy that would send every spell-less character into
; battle at 0/0 while Ot6AbilityCost prices their whole kit, so Blitz,
; Tools, SwdTech and Steal would fizzle through CalcAttackEffect's universal
; insufficient-MP gate as wasted turns with no message, and the max-0
; writeback skip (battle_main.asm:12265-12267) keeps field MP full so the
; field never shows the loss.
;
; This hook sets the has-mp flag for every character, so the vanilla clear
; never fires and the pool LoadCharProp loaded survives.  the command inits
; have already run by the hook site, so Magic/Lore command removal for
; spell-less characters is untouched and only the pool differs.  with max MP
; now real, vanilla's own end-of-battle writeback (UpdateSRAM) stores cur MP
; back to the character data, so the field pool tracks battle spend exactly.
;
; entry (jsl from InitCmdList, right before its `lsr $f8`, once per
; character): a8/i8, a battle-init 8-bit-index caller, so the body is
; width-agnostic (no index ops, no pushes; ot6.asm's width discipline).
; $f8 is the init's direct-page scratch; jsl preserves D, so the dp access
; lands on the caller's own cell.
.proc Ot6MpUniversal
        lda     #$01            ; the "character has mp" bit InitCmd_05 sets
        tsb     $f8
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ grey a menu row the active caster cannot afford: magic's grey-out ported ]
;
; vanilla magic greys an unaffordable spell: UpdateEnabledMagic compares each
; spell's MP cost to the caster's current MP, and DrawMagicListText's
; GetTextColor turns the "cannot pay" answer into $04, OR'd into the row's $21
; white font-palette byte to make $25 (grey).  Blitz and Tools draw through the
; tools-window shell, never the magic list, so they never inherited that
; machinery; this proc supplies it in the menu bank.  Given a row's MP cost in
; A it returns the same $04/$00 magic ORs in: $04 (grey the row) when the active
; caster cannot pay, $00 (leave it white) when they can, and the decorator ORs
; it into the ListText $21 white palette byte the same way GetTextColor
; feeds `ora w7e5755+3`.  The caster is $62ca (the active slot DrawMagicListText
; itself indexes by) and its live MP is $3c08,slot*2, the cell
; CalcAttackEffect's universal charge later subtracts from, so the menu greys
; what the charge would refuse.  A 0 cost (an empty pad cell, or an
; unpriced id Ot6CostFor returned 0 for) is always affordable, so a blank row
; never greys.
;
; Scope: this is the visual half of magic's affordance (grey the row), and it
; is now exactly half.  The other half, magic's `lda $2093,x / bmi` at the
; A-button that refuses the confirm on a disabled spell (btlgfx
; UpdateMenuState_0e @81ae, btlgfx_main.asm:19673), lives menu-side in the
; kit/dance confirms and is gated on THIS proc's answer: Ot6KitConfirmMP at the
; tools-shell confirm (UpdateMenuState_30 @8809, serving blitz, real tools,
; SwdTech and the thief submenu) and Ot6DanceConfirmMP at the dance confirm
; (UpdateMenuState_21 @85f0).  Both call in here, so a greyed row and a refused
; row are the same row by construction.
;
; CalcAttackEffect's universal insufficient-MP fizzle stays underneath as the
; execution-side backstop; the menu does not let the player reach it by hand
; and lose the turn and the banked BP to it.
;
; a8/i16, db=$7e (the decorators' bank; $3c08/$62ca are $7e battle RAM).  in:
; A = MP cost.  out: A = $00 (white) | $04 (grey).  preserves X and Y, because
; the blitz decorator indexes Qty,y across the call and both keep their buffer
; pointers.  rtl (jsl), the twin entry-shape of Ot6CostFor beside it.
.proc Ot6AbilityGrey
        .a8
        .i16
        phx
        pha                     ; park the 8-bit cost at $01,s
        lda     $62ca           ; active caster slot (magic's own draw index)
        longa
        and     #$0003
        asl                     ; slot -> entity offset (stride 2: chars 0/2/4/6)
        tax
        shorta                  ; back to 8-bit A (reloaded next, so no clr)
        lda     $3c09,x         ; current MP, high byte
        bne     @afford         ; >= 256 MP: nothing in a kit costs that much
                                ;   (the price ceiling is 99)
        lda     $3c08,x         ; current MP, low byte
        cmp     $01,s           ; MP - cost: C set iff MP >= cost (affordable)
        bcs     @afford
        pla                     ; cannot pay: drop the parked cost
        plx
        lda     #$04            ; the disabled bit ($21 | $04 = $25 grey)
        rtl
@afford:
        pla
        plx
        lda     #$00            ; stays $21 white
        rtl
.endproc
