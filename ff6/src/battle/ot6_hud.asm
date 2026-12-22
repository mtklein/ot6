; [ upload the bg hud glyphs into free font cells ]

; 18 2bpp tiles written to the battle font at vram $5800 + cell*8, as two
; 9-tile slices (144 bytes each, one of which fits a vblank-tail re-lay
; stage): slice A is the six monster slots' shield-count tiles (#292: each
; slot's cell holds the tile for ITS live count, OT6_SHHAVE, so a slot with
; nothing uploaded yet is skipped) plus the emblem, pips-0 and pips-1; slice B
; the other pip clusters, the boost cells and the two marks of our own.
; a8/i16, db = $00, vmainc $80. exits a8. clobbers a/x/y.

.macro ot6_glyph_slice first, last
        ldx     #first          ; glyph index
@tile:  phx
        lda     f:Ot6BgGlyphCellTbl,x
        longa
        and     #$00ff
        asl
        asl
        asl
        clc
        adc     #$5800
        sta     hVMADDL
        txa                     ; data offset = index * 16
        asl
        asl
        asl
        asl
        tax
        ldy     #$0008          ; 8 words per 2bpp tile
@word:  lda     f:Ot6BgGlyphData,x
        sta     hVMDATAL
        inx
        inx
        dey
        bne     @word
        shorta
        plx
        inx
        cpx     #last
        bcc     @tile
        rts
.endmacro

.proc Ot6LoadBgGlyphsA
        .a8
        .i16
        ldy     #$0000          ; monster slot 0-5
@slot:  tyx
        lda     f:$7e0000+OT6_SHHAVE,x
        beq     @next           ; nothing uploaded for this slot yet
        jsr     Ot6UploadSlotTile
@next:  iny
        cpy     #$0006
        bcc     @slot
        ot6_glyph_slice $0000, $0003
.endproc

.proc Ot6LoadBgGlyphsB
        .a8
        .i16
        ot6_glyph_slice $0003, $000c
.endproc

; [ upload one monster slot's shield-count tile (#292) ]

; a = the count 1..99, y = the monster slot 0-5.  writes Ot6ShieldGlyphs'
; tile for the count into the slot's own font cell (Ot6ShieldSlotCellTbl).
; 8 words.  a8/i16, db = $00, vmainc $80; vblank or forced blank only.
; clobbers a/x, preserves y.

.proc Ot6UploadSlotTile
        .a8
        .i16
        dec     a               ; count 1..99 -> tile 0..98
        longa
        and     #$00ff
        asl
        asl
        asl
        asl                     ; * 16 bytes a tile
        pha
        tyx
        lda     f:Ot6ShieldSlotCellTbl,x
        and     #$00ff
        asl
        asl
        asl
        clc
        adc     #$5800          ; vram word address of the slot's cell
        sta     hVMADDL
        plx
        lda     f:Ot6ShieldGlyphs+0,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+2,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+4,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+6,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+8,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+10,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+12,x
        sta     hVMDATAL
        lda     f:Ot6ShieldGlyphs+14,x
        sta     hVMDATAL
        shorta
        rts
.endproc

; ------------------------------------------------------------------------------

; [ per-frame bg hud: rebuild the shadow line buffer ]

; the hud lives on the bg3 field tilemap; this main-loop pass fills a
; shadow buffer in bank $7f, and the nmi flush copies it to vram during
; vblank. shadow at OT6_SHADOW, 6 lines x 14 bytes:
;   +0  vram word address of the line's first cell (0 = line disabled)
;   +2  five tilemap words (glyph | attr << 8)
; monsters: [shield emblem][shield count][a cell a weakness, in the one order
; (Ot6WeakOrderTbl): its icon once revealed, or '?'].  the shadow holds the
; first four; a line with more is whole in OT6_WIDECELLS too (#572).
; (#397: the emblem is the line's lead cell, OT6_HUDLEAD, written at the
; anchor minus one; a broken monster shows the broken shield there and an
; empty count cell). entities animate and drift, so each line remembers
; its previous address; the flush blanks the old cells when it moves.
; line layout: +0 cur addr (0 = disabled), +2 prev addr, +4 five cells.

; Lives at $7eecf1, past the end of vanilla's battle-graphics RAM chain
; (btlgfx_ram.inc's chain ends at label w7eecf0, capped by
; `.assert _ram_offset <= $7ef800`, btlgfx_ram.inc:1001).
; DO NOT extend past $7ef11f: PushMode7Vars (world/init.asm:1414) block-
; moves $7ef120-$7ef7ff via `mvn`. 1071 bytes are available; this uses 84.
                                ; OT6_SHADOW: lines, stride 14
                                ; OT6_MAPBASE: field bg3 map-base word

; [ battle-script bracket: is an animation script executing? ]

; every coordinate transient the animation engine imposes on the monster
; position arrays (magic_init_131long zeroing/setting the $8057
; priority shifts and displacing $80cf by -$0100, btlgfx_main.asm:
; 39277-39297; AnimCmd_80_82's all-slot x shove, :29906; AnimCmd_e2/
; e3's per-frame y animation, :33206-33279; the PushObjPos/PopObjPos
; block-hop family, :28045/:28081) runs from a battle animation
; script, and every such script executes inside BtlGfx_04 "execute
; battle script" (btlgfx_main @9512): action animations, monster
; specials, entry/exit effects, battle events.  scripts restore their
; transients before they end (PopObjPos restores what PushObjPos saved,
; $80/$84 restores $80/$83's y displacement, $e3 restores from
; w7e64e8), so script-free frames see settled coords by construction,
; and a script that ended without restoring has visibly parked the
; monster there in vanilla too, at which point following it is correct
; rather than stale.  so the anchor holds while OT6_SCRIPTBUSY is up and
; adopts on script-free frames.
;
; the flag is raised/cleared by the Ot6BtlGfx04_c1 wrapper behind
; BtlGfxTbl's $04 entry (same-size .addr repoint; see the block comment
; there for the C1 layout discipline).

.proc Ot6ScriptBegin_ext
        .a8
        lda     #$01
        sta     f:$7e0000+OT6_SCRIPTBUSY
        lda     #$00            ; BtlGfx_04 zeroes the multi-target numeral
        sta     f:$7e0000+OT6_MULCTR    ;   counter as it starts (#539)
        rtl
.endproc

; the script is over: whatever its hits did is shown now (#539's flush).
; a8 from C1; pins its own widths and db, restores them.
.proc Ot6ScriptEnd_ext
        .a8
        lda     #$00
        sta     f:$7e0000+OT6_SCRIPTBUSY
        php
        phb
        sep     #$20
        rep     #$10
        .a8
        .i16
        lda     #$7e
        pha
        plb
        jsr     Ot6NoFoeSet
        jsr     Ot6ShowFlush
        jsr     Ot6PipPending   ; and a deferred point shows (#540)
        plb
        plp
        rtl
.endproc

; [ what is rebuilt when (#583) ]
;
; The battle loop has one frame for a tick's work, and the NMI takes 120-170
; of its 262 scanlines: a tick that runs past the next vblank waits for the
; one after it, and the whole battle (animations, gauges, menus) slows.  So a
; tick redoes a piece of the display only when something it is made from has
; changed, found by comparison, not by a flag each writer would have to set:
; whatever moved a gauge, a weakness, a reveal or a sprite, the tick sees it
; and the display changes on the tick it would have changed on before.
;   a line's cells (Ot6BgHudLine): the gauge to draw (held or live, #539),
;     the weaknesses as seen (#580) and reveals of both axes, the full gauge,
;     the painter's masks, landed or not (#538, #580), or the line coming
;     back;
;   the lines' rows (Ot6HudPlace, all six, lower slots first): any shown
;     sprite's row or column, the field map's base, or a line coming or
;     going.  Never while a battle script runs (OT6_SCRIPTBUSY): the change
;     is found on the first tick after it;
;   the marks before the emblem (Ot6MarkStage): every tick for a slowed or
;     stopped body, and for every line while any mark is up or held, or a
;     fuse stands in the battle;
;   the boost cells: Ot6PipStage.
; A shown line with nothing new costs about one scanline (from ten), and the
; row search nothing.
;
; tick per slot: y = slot offset (0,2..10), a8/i16, db=$7e.

.proc Ot6BgHud_ext
        .a8
        .i16
        php
        longi
        shorta0
        phx
        phy
        phb
        lda     #$7e
        pha
        plb
        ; field bg3 map base (word address) from the hdma-fed value
        longa
        lda     $897b
        and     #$00fc
        xba                     ; << 8 == (>>2) << 10
        cmp     OT6_MAPBASE
        beq     :+
        sta     OT6_MAPBASE
        jsr     Ot6HudReplace
:       ; the painter's masks colour the gauges (#538)
        lda     OT6_STILLMARK   ; and OT6_STILLHELD
        cmp     OT6_LK_PAINT
        bne     @paint
        lda     OT6_STILLHELD   ; and OT6_UNDERPAINT
        cmp     OT6_LK_PAINT+1
        bne     @paint
        lda     OT6_UNDERLATE   ; and what of them has not landed yet (#580;
        cmp     OT6_LK_LATE     ;   each with another byte beside it)
        bne     @paint
        lda     OT6_STILLLATE
        cmp     OT6_LK_LATE+2
        beq     @painted
@paint: lda     OT6_UNDERLATE
        sta     OT6_LK_LATE
        lda     OT6_STILLLATE
        sta     OT6_LK_LATE+2
        lda     OT6_STILLMARK
        sta     OT6_LK_PAINT
        lda     OT6_STILLHELD
        sta     OT6_LK_PAINT+1
        shorta0
        ldy     #$000a
:       lda     OT6_LK_GR,y
        beq     @pnext          ; no line
        cmp     #OT6_LK_BLANK
        beq     @pnext          ; blanked where it stands
        lda     #$01            ; no gauge reads $fe: every line is rebuilt
        sta     OT6_LK_GR,y
@pnext: dey
        dey
        bpl     :-
        longa
@painted:
        lda     OT6_MARKCELL    ; may a line have a mark to stage?  one is up
        ora     OT6_MARKCELL+2
        ora     OT6_MARKCELL+4
        beq     :+
        lda     #$0001
:       shorta
        sta     OT6_LK_MARKS
        lda     OT6_HOLD
        sta     OT6_LK_HELD
        beq     :+
        lda     OT6_SHOWN+1     ; or a body is held with a mark to show
        ora     OT6_SHOWN+3     ;   (#539, #546)
        ora     OT6_SHOWN+5
        ora     OT6_SHOWN+7
        ora     OT6_SHOWN+9
        ora     OT6_SHOWN+11
        tsb     OT6_LK_MARKS
:       lda     OT6_FUSEPOLL    ; or a body with a fuse stands in this battle
        and     #$80            ;   (#561).  a live Slow or Stop: below
        tsb     OT6_LK_MARKS
        inc     OT6_LK_TURN
        lda     a:$201e         ; the bodies on the screen: both masks, as the
@bodies:                        ;   sprites' drawers have it (mutant_rom.py's
        and     a:$61ab         ;   seam: the and)
        sta     OT6_LK_SHOWN
        lda     OT6_SCRIPTBUSY
@faded:                         ; (mutant_rom.py's seam: +0 the beq)
        beq     :+
        lda     $88c5           ; w7e88bf+6: what an effect has taken off the
@fadegate:                      ; (and the cmp, +1)
        cmp     #$10            ;   colours of a body on bg1
        bcc     :+
        jsr     Ot6BodiesFaded  ; less those it has faded out
:
        ; #589: a battle over clouds (the airship's deck, the sky the Air
        ; Force is met in) draws the white icons edged in black
        lda     $ecb8           ; w7eecb8, the battle background
        cmp     OT6_LK_BG
        beq     @sky
        sta     OT6_LK_BG
        ldx     #$0003
:       cmp     f:Ot6CloudBgTbl,x
        beq     :+
        dex
        bpl     :-
        lda     #$00            ; (a background's number is never 0 in the
        bra     :++             ;   table: 0 is "no clouds")
:       lda     #$01
:
@clouds:                        ; (mutant_rom.py's seam: +0 the store)
        sta     OT6_CLOUDS
        lda     #$ff            ; every line is drawn again (no mask is $ff)
        sta     OT6_LK_PAINT
@sky:   jsr     Ot6StackHide    ; #593: bodies on one spot, one line
        ldy     #$0000          ; monster slot offset
        bra     @slot

        ; a line is drawn for a monster that is present ($3aa8) and shown.
        ; at battle entry a monster is flagged present from init, while its
        ; sprite is not drawn until its fly-in animation runs: the "monsters
        ; shown" mask $201e (notes/battle-ram.txt:422 "--654321 monsters
        ; shown"; the sprite drawers gate on it, btlgfx_main.asm:5639/:5772,
        ; and DoMonsterEntryExit SETS a monster's bit as its entry completes,
        ; :45554) holds 0 for the whole fade-in window.  gating the hud on
        ; the same mask the sprites use keeps it from painting an entering
        ; monster's shield/'?' cells before the sprite exists.  the drawers
        ; test w7e61ab with it, which an animation clears when it takes its
        ; body off the screen: an Escape does some twenty frames before $201e
        ; goes, and its line stood on the bare ground that long.  a dead
        ; monster also clears its $201e bit, but the gauge's dead bit already
        ; blanks that line, so the two agree.
        ; monster gone, or present but not yet entered: disable the line
        ; (the flush blanks the old cells once)
        ; v0.60: while a script runs the line only goes blank, where it stands,
        ; as a dead body's does, and is closed on the first quiet tick (with the
        ; effect's bg3 gone too).  With its place given up at once the lines'
        ; spans and their map were laid out again (Ot6RasterStale), and for
        ; those nine frames of an attack no other enemy had a line either.  The
        ; line is back when its body is seen on its place again (@moved)
@gone1: lsr     OT6_LK_HELD
@gone:  lda     OT6_LK_GR,y
        beq     @off            ; off already (most slots, every tick)
        lda     OT6_SCRIPTBUSY
        ora     OT6_RT_ON
@goneblank:                     ; (mutant_rom.py's seam: +0 the beq)
        beq     @close
        lda     OT6_LK_GR,y
        cmp     #OT6_LK_BLANK
        beq     @off            ; blank already
        lda     #OT6_LK_BLANK
        sta     OT6_LK_GR,y
        jsr     Ot6HudLineBase
        jsr     Ot6BgHudLine
        bra     @off
@close: lda     #$00
        sta     OT6_LK_GR,y
        jsr     Ot6HudLineBase
        longa
        lda     #$0000
        sta     OT6_SHADOW,x
        jsr     Ot6HudReplace   ; its neighbours may take their own rows
        jsr     Ot6RasterStale
        shorta
@off:   jmp     @next
; local: carry set = the body is off its place
@offplace:
        lda     $804b,y
        sec
        sbc     $8057,y
        sec
        sbc     OT6_LK_POS+1,y
        clc
        adc     #10
        cmp     #2*10+1
        bcs     :+
        lda     $800f,y
        sec
        sbc     OT6_LK_POS,y
        clc
        adc     #18
        cmp     #2*18+1
:       rts
@build0:
        jmp     @build

@slot:  lsr     OT6_LK_SHOWN    ; carry = this slot's shown bit
        bcc     @gone1
        ; while a script runs the line stays where the body last stood quiet
        ; (OT6_LK_POS).  A body thrown or carried off that place (a Sneeze,
        ; Palidor, a Suplex: more than 10 lines or 18 columns; no other attack
        ; moves one past 8 or 15) has no line there until it is back on it.
        ; Nearly always it has not moved at all, which two compares settle: this
        ; runs for every body on every tick of an attack
        lda     OT6_SCRIPTBUSY
@away:                          ; (mutant_rom.py's seam: +0 the beq)
        beq     @home
        lda     $800f,y         ; its column
        cmp     OT6_LK_POS,y
        bne     @moved
        lda     $804b,y         ; the sprite's last row, as at @pos
        sec
        sbc     $8057,y
        cmp     OT6_LK_POS+1,y
@unmoved:                       ; (and the beq, +0)
        beq     @home
@moved: jsr     @offplace
        jcs     @gone1
        lda     OT6_LK_GR,y     ; near its place, but it was away: it has a line
        cmp     #OT6_LK_BLANK   ;   again when it stands there
        jeq     @gone1
@home:  lsr     OT6_LK_HELD     ; carry = its held bit
        lda     $3aa8,y
        ror                     ; bit 7 = held, carry = present
        jcc     @gone
        bmi     @held
        ; the gauge to draw, as Ot6ShownGauge has it
        lda     $3eec,y
        and     #$c2
        bne     @dead
        lda     $3e90,y         ; OT6_BROKEN_TICKS + 8
        bne     @broke
        lda     $3e40,y         ; OT6_SHIELD_CUR + 8
@have:  eor     #$ff
        cmp     OT6_LK_GR,y
@linekey:                       ; (mutant_rom.py's seam: +0 the bne)
        bne     @build0
        ; what else a line is made from changes a few times in a battle: on
        ; every second tick (this runs for six bodies on every one)
        lda     OT6_LK_TURN
        lsr
        bcs     @marks
        lda     $3e91,y         ; revealed elements
        cmp     OT6_LK_GR+1,y
        bne     @build
        lda     $3e41,y         ; OT6_SHIELD_MAX + 8
        cmp     OT6_LK_MAX,y
        bne     @build
        lda     $3bd4,y         ; element weaknesses, less what the body
@absorbkey:                     ; (mutant_rom.py's seam: +0 the eor)
        eor     #$ff            ;   absorbs (#572: below), as the player has
        and     $3be8,y         ;   seen them (#580)
        eor     OT6_WEAKLATE,y
        cmp     OT6_LK_ELEM,y
        bne     @build
        longa
        lda     $3ea4,y         ; type weaknesses, and the revealed ones
        cmp     OT6_LK_CLS,y
        bne     @build
        shorta
@marks: lda     OT6_LK_MARKS
        bne     @mark
        lda     $3f00,y         ; status 3
        and     #STATUS3::SLOW | STATUS3::STOP
        bne     @mark
@pos:   lda     OT6_SCRIPTBUSY
        bne     @next           ; coords may be transients: hold
        lda     $804b,y         ; the sprite's last row, as Ot6HudPlace
        sec                     ;   reads it
        sbc     $8057,y
        xba
        lda     $800f,y         ; and its column
        longa
        cmp     OT6_LK_POS,y
        beq     :+
        jsr     @newpos
:       shorta
@next:  iny
        iny
        cpy     #$000c
        jcc     @slot
        bra     @lines
@held:  lda     OT6_SHOWN,y
        bra     @have
@dead:  lda     #$40            ; the line draws empty
        bra     @have
@broke: lda     #$80
        bra     @have
@mark:  lda     OT6_LK_GR,y
        eor     #$ff            ; the gauge drawn
        jsr     Ot6MarkStage
        bra     @pos
@build: sep     #$20            ; (from either width)
        .a8
        lda     OT6_LK_GR,y
        bne     :+
        longa
        jsr     Ot6HudReplace   ; a line coming up: it has no row yet
        shorta
:       jsr     Ot6ShownGauge
        eor     #$ff
        sta     OT6_LK_GR,y
        lda     $3e91,y
        sta     OT6_LK_GR+1,y
        lda     $3e41,y
        sta     OT6_LK_MAX,y
        lda     $3bd4,y
@absorbset:                     ; (mutant_rom.py's seam: +0 the eor)
        eor     #$ff
        and     $3be8,y
        eor     OT6_WEAKLATE,y
        sta     OT6_LK_ELEM,y
        longa
        lda     $3ea4,y
        sta     OT6_LK_CLS,y
        shorta0
        jsr     Ot6HudLineBase
        jsr     Ot6BgHudLine
        jmp     @pos
@lines: lda     OT6_STACKSWAP   ; #593: a stack's line handed over, the new
        beq     :+              ;   one's cells built: its anchor
        jsr     Ot6StackSwap
:       lda     OT6_LK_PLACE
@placekey:                      ; (mutant_rom.py's seam: +0 the beq)
        beq     @placed
        lda     OT6_SCRIPTBUSY
        beq     @quiet
        ; a script runs: hold, the next quiet tick places them.  But a line
        ; that only grew (#572: a Debilitator's weakness, shown with its
        ; message) is placed now, from where the sprites last stood quiet
        ; (OT6_LK_POS)
        lda     OT6_LK_PLACE
        bit     #$08            ; #593: or a stack's line was handed to another
@handnow:                       ;   of its bodies (Ot6StackHide), its place the
        bne     @quiet          ;   one the stack rests on (mutant_rom.py's
        and     #$03            ;   seam: +1 the bne's offset)
        cmp     #$02
@grow:                          ; (mutant_rom.py's seam: +0 the bne)
        bne     @placed
@quiet: ; v0.59: a damage numeral up (any of the four threads, _c12cc2's)?
        ; Then a line that stands drawn keeps its place if that is still one
        ; of its rows and clear (Ot6HudPlace, OT6_LK_PLACE bit 7), and the
        ; rows are searched again once the numerals are gone (bit 2).  The
        ; numeral's lift (Ot6NumLift_ext) holds it above the line where the
        ; line stands, but its sprite reaches the screen a frame after the
        ; flush has moved a line: a line moved under a resting numeral covered
        ; it for that frame (gen_kolts' South Figaro fight, formation $00B,
        ; build/attempts/wt/v059-numeral/).  A line coming up, one that grew,
        ; and one whose body moved are placed at once, as before.
        lda     $631a           ; (w7e631a)
        ora     $631b
        ora     $631c
        ora     $631d
@numhold:                       ; (mutant_rom.py's seam: +1 the mask)
        and     #$7f            ; (bit 7 is the green flag)
        beq     @free
        lda     OT6_LK_PLACE
        and     #$03
        beq     @placed         ; only a held place waits: for the numerals
        lda     #$80
        tsb     OT6_LK_PLACE
@free:  lda     OT6_LK_PLACE
        and     #$80
        sta     OT6_LK_PLACE    ; (bit 7 kept for the pass)
        ldy     #$0000
@place: lda     OT6_LK_GR,y
        beq     :+              ; no line
        jsr     Ot6HudLineBase
        jsr     Ot6HudPlace
:       iny
        iny
        cpy     #$000c
        bcc     @place
        lda     OT6_LK_PLACE
        and     #$04
        sta     OT6_LK_PLACE    ; a line held: placed again without numerals
@placed:
        stz     OT6_STACKSWAP   ; v0.65: the stacks' new lines stand
        lda     OT6_RT_STATE    ; #590: the lines while an attack plays, their
        bne     :+              ;   places changed
        jsr     Ot6RasterTick
:
        clr_a                   ; b = 0
        jsr     Ot6Boost        ; l/r boost input
        jsr     Ot6RevealPoll   ; a numeral appeared? commit the reveals
        php
@seenedge:                      ; (mutant_rom.py's seam: +0 the bcc)
        bcc     :+              ; v0.56: and the blade's sign with it (a
        jsr     Ot6RuneSeen     ;   Runic absorb's MP numeral)
:       plp
        bcc     :+              ; carry = this tick saw the numeral, so
        jsr     Ot6PipPending   ;   a deferred cover pip paints on it too
:       jsr     Ot6PipStage     ; stage the four live pip-row words
        lda     OT6_FUSEPOLL    ; #561: a body with a fuse stands in this
        beq     :+              ;   battle?  then one slot's lit bit a frame
        jsr     Ot6FusePoll     ;   (ot6_fuse.asm; inline gate, as below)
:
        ; drive any live break flash.  after the poll above on purpose: a
        ; break armed by this tick's numeral gets its first white frame on
        ; that same frame rather than the next one.  The gate is inline rather
        ; than a `jsr` into a proc that early-outs: this site is inside the
        ; battle loop's per-frame call (WaitFrame calls UpdateCharText ->
        ; Ot6BgHud_ext once per battle frame, btlgfx_main.asm:432-445) and
        ; the frame budget is close enough to full that a `jsr` into an
        ; early-out proc measurably slows the battle loop.
        lda     OT6_BRKLIVE     ; db=$7e is pinned at the top of this proc
        beq     :+
        jsr     Ot6BreakFlash
:
        plb
        ply
        plx
        plp
        rtl
; local, a16: a = the body's new place (row:column), taken (OT6_LK_POS) and
; its lines searched again; preserves a, x.  #593: if its own row (its last
; row rounded up to a whole row, as Ot6HudPlace takes it) changed, the numeral
; hold lets its line go (OT6_LK_ROWMOVED); a pixel within the row does not
@newpos:
        .a16
        pha                     ; [1,s] the new place
        shorta                  ; #593: the bodies' groups are made again
        lda     #$80            ;   (Ot6StackHide)
        tsb     OT6_STACKAIM
        longa
        lda     OT6_LK_POS,y
        jsr     @ownrow
        pha                     ; [1,s] the old own row, [3,s] the new place
        lda     $03,s
        jsr     @ownrow
        cmp     $01,s
        beq     :+              ; the same row (its column, Ot6HudPlace sees)
        phx
        tya
        lsr
        tax
        shorta
        lda     f:Ot6HitBitTbl,x
        tsb     OT6_LK_ROWMOVED
        longa
        plx
:       pla
        pla
        sta     OT6_LK_POS,y
        jmp     Ot6HudReplace
; local, a16: a = a place (row:column) -> its own row * 8 (+7, whole rows)
@ownrow:
        xba
        and     #$00ff
        clc
        adc     #$0007
        and     #$01f8
        rts
        .a8
.endproc

; [ a body faded out ]
; An Escape draws its enemy on bg1 (the sprite off, its bit of w7e60ab clear),
; adds bg1 to the field behind it and takes one a tick off every colour of the
; body's palette, thirty times; only then does it clear the body's bit of
; w7e61ab.  Nothing of the body is seen for the last dozen ticks of that, and its
; line stood there on the bare ground.  So while a script runs, a body that is
; being faded so, every colour of it under half brightness and darker than its
; own, is not on the screen: its bit of OT6_LK_SHOWN goes.  (Darker than its own:
; a body of dark colours put on bg1 by a Haste keeps its line.)
; What an effect leaves of the palette is in w7e7e00, what it began with in
; w7e7c00 (DecPal); a lit palette, nearly every one, costs its first colour or
; two.  Called with sixteen or more taken off (w7e88bf+6).  a8 (b = 0)/i16,
; db = $7e.  clobbers a/x/y.
.proc Ot6BodiesFaded
        .a8
        .i16
        longa
        lda     $8994           ; the field's $2130 and $2131 (hdma #4's line 0):
        and     #$c102          ;   the subscreen added, whole, to bg1
        eor     #$0102
        bne     @no
        shorta
        lda     $60ab           ; w7e60ab: the bodies drawn as sprites
        eor     #$ff
        ldy     #$0000          ; the slot's offset
@slot:  lsr                     ; carry = it is on bg1
        bcc     @next
        pha
        lda     $80ff,y         ; w7e80ff: its palette there, from the fourth
        asl
        asl
        asl
        asl
        asl
        tax                     ; (b is 0)
        longa
:       inx                     ; (colour 0 is clear)
        inx
        lda     $7e60,x         ; w7e7e00::_3
        beq     @dark
@fadehalf:                      ; (mutant_rom.py's seam: +1 the mask)
        bit     #$4210          ; (16 or more of 31, red, green or blue)
        bne     @lit
        cmp     $7c60,x
        beq     @lit
@dark:  txa
        eor     #$001e
        and     #$001f
        bne     :-
        tyx
        lda     f:Ot6RasterBitTbl,x
        shorta
        trb     OT6_LK_SHOWN
@lit:   shorta0
        pla
@next:  iny
        iny
        cpy     #$000c
        bcc     @slot
        rts
@no:    shorta0
        rts
.endproc

; [ bodies on one spot share one line (#593) ]
; FF6 stands some monsters on exactly the same spot, drawn as one body: the
; four Vectaurs of formation $10F in Kefka's Tower, the one formation of 468
; that does (build/attempts/review-v062-display/holdscan.txt).  Each had its
; own line, searched onto the rows around the body, four lines under one
; visible body.  Now the shown bodies of one kind (OT6_SPECIES) with a gauge
; whose places (the sprite's last row and its column, as OT6_LK_POS has them)
; are equal share one line, as they share one body (the same picture on the
; same spot; the Air Force's MissileBay stands on the Air Force's own spot, in
; formation $1CB, but is another picture, and keeps its line and its fuse's
; mark): the line of the one drawn in front (the first of the group in the
; sprites' draw order, w7e7a1f's list as UpdateDrawOrder sorts it: the
; sprites go to OAM in that order, and a lower OAM index is drawn over a
; higher one; of the bodies vanilla draws, w7ee9e6, so not one under Vanish
; while another is seen), or, while the battle menu's target cursor is on one
; or more of them (menu state $38, w7e7b7e), the first of those.  When the one
; in front leaves (it dies and its body goes, it flees), the next one's line
; takes its place.  The others' bits of OT6_LK_SHOWN go, so the tick treats
; them as not shown: their lines close.
; A place is the one the body stands on now on a quiet tick, and the last
; quiet tick's while a script runs (its coordinates may be an animation's).
; A stacked body has no line, so its OT6_LK_POS is kept here, on quiet ticks.
; When the change is only whose each stack's line is (the cursor came onto a
; stack or left it, a body went under Vanish or came out), the line is not
; closed: the other body takes it where it stands (@skswap) and the tick
; draws its cells there, in the raster's map too while an attack plays.
; Any other change waits while an attack's raster is up (OT6_RT_ON): a line
; closed then lays the raster out again (Ot6RasterStale), and for those
; frames no other enemy has a line either (v0.60's note at @gone).  Otherwise
; a line handed over while a script runs is placed at once (OT6_LK_PLACE bit
; 3), from the resting places, and a line at the stack's place whose body is
; gone (the body in front, dead) is closed first so the new one takes its row.
; The numeral lift reads OT6_STACKHIDE (ot6_numeral.asm): a stacked body's
; numeral rests above the stack's line.
; a8/i16, db = $7e, from Ot6BgHud_ext before the slot loop (OT6_LK_SHOWN is the
; tick's).  The scratch is the builder's stage, free between lines.  Clobbers
; a/x/y; returns a8 with b = 0.
SK_POS  = OT6_HUDSTAGE+0        ; 6 words: each shown body's place, 0 none
SK_DONE = OT6_HUDSTAGE+12       ; the bodies grouped so far
SK_HIDE = OT6_HUDSTAGE+13       ; the bodies whose line is another's
SK_AIM  = OT6_HUDSTAGE+14       ; the bodies the target cursor is on
SK_GRP  = OT6_HUDSTAGE+15       ; the group at hand
SK_CAND = OT6_HUDSTAGE+16       ; those of it the line may be
SK_NEW  = OT6_HUDSTAGE+17       ; bodies whose line comes back
SK_AT   = OT6_HUDSTAGE+18       ; word: the group's place, a line's anchor
SK_ROW  = OT6_HUDSTAGE+20       ; word: a row * 8, a slot offset
SK_MODE = OT6_HUDSTAGE+22       ; @skpairs: 0 to look, else to hand over
SK_USED = OT6_HUDSTAGE+23       ; @skpairs: the bodies whose line came back
SK_KEEP = OT6_HUDSTAGE+24       ; bodies whose line goes, standing this tick
.assert SK_KEEP + 1 <= OT6_HUDSTAGE + OT6_LINE_MAX, error, "the stack's scratch must fit the builder's stage"
.proc Ot6StackHide
        .a8
        .i16
        stz     SK_KEEP
        ; the bodies the battle menu's target cursor is on
        stz     SK_AIM
        lda     $7bca           ; a menu window is up
        beq     @skaimed
        lda     $7bc2
@aimstate:                      ; (mutant_rom.py's seam: +1 the state)
        cmp     #$38            ; its target cursor (UpdateMenuState_38)
        bne     @skaimed
        lda     $7b7e           ; the monsters with a cursor on them
        sta     SK_AIM
@skaimed: ; while an attack's raster is up, the lines stand as they are (a
        ; line closed lays the raster out again, Ot6RasterStale), but for whose
        ; a stack's line is: the cursor may move on or off a stack then, and
        ; the line shows the body it rests on at once, its cells redrawn where
        ; the line stands (@skswap).  So the groups are made again then only
        ; when the cursor's changed; any other change waits for the raster's end
        lda     OT6_RT_ON
        beq     @skquiet
        lda     OT6_STACKHIDE
        beq     @skheld         ; nothing stacked
        lda     OT6_STACKAIM
        and     #$3f
        cmp     SK_AIM
@rtaimheld:                     ; (mutant_rom.py's seam: +0 the beq; a bra
        beq     @skheld         ;   is v0.62's first cut, the lines held for
        jmp     @skfull         ;   the raster whatever the cursor did)
@skheld:
        lda     OT6_STACKHIDE
        jmp     @skmask
@skquiet: ; the groups stand as last made while nothing they are made from has
        ; changed: the bodies shown, the cursor's, which of them vanilla draws
        ; (w7ee9e6: a body under Vanish is not), and the places (a body's new
        ; place, Ot6BgHud_ext's @newpos: bit 7 of OT6_STACKAIM; a stacked
        ; body's, which @newpos does not see, below).  A tick runs this for
        ; six enemies, and making the groups costs some scanlines the battle
        ; loop does not have (battle_framerate's six Vectaurs)
        lda     OT6_STACKAIM
@regroup:                       ; (mutant_rom.py's seam: +0 the bmi)
        bmi     @skfull
        cmp     SK_AIM
        bne     @skfull
        lda     OT6_LK_SHOWN
        cmp     OT6_STACKSEEN
        bne     @skfull
        lda     $e9e6           ; (w7ee9e6)
        cmp     OT6_STACKVIS
        bne     @skfull
        lda     OT6_STACKHIDE
        beq     @sksame           ; nothing stacked
        lda     OT6_SCRIPTBUSY
        bne     @sksame
        lda     OT6_STACKHIDE   ; quiet: a stacked body that stands elsewhere
        and     OT6_LK_SHOWN    ;   now
        sta     SK_GRP
        ldy     #$0000
@skmoved: lsr     SK_GRP
        bcc     @skmnext
        lda     $804b,y
        sec
        sbc     $8057,y
        xba
        lda     $800f,y
        longa
        cmp     OT6_LK_POS,y
        shorta
        bne     @skfull
@skmnext: iny
        iny
        cpy     #$000c
        bcc     @skmoved
@sksame:  lda     OT6_STACKHIDE
        jmp     @skmask
@skfull:  ; each shown body's place
        lda     OT6_LK_SHOWN
        sta     SK_GRP          ; (shifted out)
        ldy     #$0000
@skpos:   lsr     SK_GRP
        bcc     @sknone
        lda     OT6_SHIELD_MAX+8,y      ; a body with no gauge has no line to
        bne     :+                      ;   share (Ot6BgHudLine @slots' test:
        lda     $3ea4,y                 ;   Chadarnook's painting stands on its
        and     #OT6_CLASSES            ;   demon's spot)
        beq     @sknone
:       lda     OT6_SCRIPTBUSY
        bne     @skrest
        lda     $804b,y         ; quiet: where it stands (the sprite's last
        sec                     ;   row, as Ot6BgHud_ext's @pos reads it)
        sbc     $8057,y
        xba
        lda     $800f,y         ; and its column
        longa
        bra     @skpset
@skrest:  longa                   ; a script runs: where it last stood quiet
        lda     OT6_LK_POS,y
        bra     @skpset
@sknone:  longa
        lda     #$0000
@skpset:  sta     SK_POS,y
        shorta
        iny
        iny
        cpy     #$000c
        bcc     @skpos
@skgroup: stz     SK_DONE
        stz     SK_HIDE
        ldy     #$0000          ; the group's first body
@skgrp:   longa
        lda     SK_POS,y
        jeq     @skgnext          ; not shown, or never seen quiet
        sta     SK_AT
        tyx
        lda     f:Ot6RasterBitTbl,x     ; its bit (1 << slot)
        shorta
        bit     SK_DONE
        jne     @skgnext          ; in a group already
        sta     SK_GRP
@skpeer:  inx                     ; the bodies after it on its place
        inx
        cpx     #$000c
        bcs     @skgrouped
        longa
        lda     SK_POS,x
        cmp     SK_AT
        bne     :+
        lda     OT6_SPECIES,x   ; and of its kind: one picture on one spot
        cmp     OT6_SPECIES,y   ;   is one body (the Air Force's MissileBay
:       shorta                  ;   stands on its body's spot, another
@kind:                          ;   picture: mutant_rom.py's seam, +0 the bne)
        bne     @skpeer
        lda     f:Ot6RasterBitTbl,x
        tsb     SK_GRP
        bra     @skpeer
@skgrouped:
        lda     SK_GRP
        tsb     SK_DONE
        dec     a
        and     SK_GRP
        beq     @skgnext          ; one body alone: its own line
        lda     SK_AIM
        and     SK_GRP
        bne     :+              ; the cursor is on some of them
        lda     SK_GRP
:       sta     SK_CAND
        and     $e9e6           ; of those, the ones vanilla draws (w7ee9e6:
@skvisible:                     ;   a body under Vanish is not seen, and its
        beq     @ordstart       ;   line would stand under an empty spot; none
        sta     SK_CAND         ;   drawn: any of them.  mutant_rom.py's seam:
                                ;   +0 the beq)
@ordstart:                      ; (mutant_rom.py's seams: +1 the start, and
        ldx     #$0000          ;   @ordstep the four inx: the list walked
@skord:   longa                   ;   from its end, the body behind first)
        lda     $7a21,x         ; w7e7a1f+2: a body, 0-3 the characters
        and     #$00ff
        sec
        sbc     #$0004
        cmp     #$0006
        bcs     @skonext          ; a character
        asl
        phx
        tax
        lda     f:Ot6RasterBitTbl,x
        plx
        shorta
@front:                         ; (mutant_rom.py's seam: +0 the and)
        and     SK_CAND
        bne     @skrep
@skonext: shorta
@ordstep:
        inx                     ; the draw order's first of them: the body
        inx                     ;   drawn in front
        inx
        inx
        cpx     #$0028          ; ten bodies
        bcc     @skord
        lda     #$00            ; (never: every body is in the list)
@skrep:   eor     SK_GRP          ; the rest of the group
        tsb     SK_HIDE
@skgnext: shorta
        iny
        iny
        cpy     #$000c
        jcc     @skgrp
        lda     SK_HIDE
        eor     OT6_STACKHIDE
        jeq     @skkeep
        ; the bodies whose line comes back, standing
        lda     SK_HIDE
        eor     #$ff
        and     OT6_STACKHIDE
        and     OT6_LK_SHOWN
        sta     SK_NEW
        ; only whose each stack's line is changed (the cursor came onto a
        ; stack or left it, a body under Vanish)?  Then the line stays where it
        ; stands and shows the other body: its cells drawn again in place
        lda     OT6_STACKHIDE
        eor     #$ff
        and     SK_HIDE
        sta     SK_CAND         ; the bodies whose line goes
        stz     SK_MODE
        jsr     @skpairs
        bcc     @sknopair
        inc     SK_MODE
        jsr     @skpairs
        lda     SK_CAND         ; their lines stand until the new ones are
        sta     SK_KEEP         ;   built (Ot6StackSwap)
        jmp     @skkeep
@sknopair:
        lda     OT6_RT_ON
        beq     @skreopen
        ; the raster is up: the lines stand as they are until it is over, when
        ; the groups are made again (bit 7)
        lda     SK_AIM
        ora     #$80
        sta     OT6_STACKAIM
        lda     OT6_STACKHIDE
        jmp     @skmask
@skreopen:
        lda     SK_HIDE
        eor     #$ff
        and     OT6_STACKHIDE
        and     OT6_LK_SHOWN
        sta     SK_NEW
        ; the bodies whose line goes: closed (as Ot6BgHud_ext's @close)
        lda     SK_HIDE
        eor     OT6_STACKHIDE
        and     SK_HIDE
        sta     SK_GRP
        ; v0.65: an nmi before the stack's new line stands rests the numerals
        ; of both above the row it will take (Ot6NumLift_ext, until @placed):
        ; the bodies whose lines are to come this tick, and those whose line
        ; goes, which has none from its closing on and is in OT6_STACKHIDE
        ; only at @skhold (Ot6StackSwap passes over a body with no line)
        lda     SK_NEW
@numgoing:                      ; (mutant_rom.py's seam: +1 the ora's address,
        ora     SK_GRP          ;   SK_NEW's again)
        tsb     OT6_STACKSWAP
        ldy     #$0000
@skshut:  lsr     SK_GRP
        bcc     @sksnext
        lda     OT6_LK_GR,y
        beq     @sksnext          ; no line
        jsr     Ot6HudLineBase
        longa
        lda     OT6_SHADOW,x
        sta     SK_AT           ; where it stands
        shorta
        jsr     @skclose
        jsr     @skseamless
@sksnext: iny
        iny
        cpy     #$000c
        bcc     @skshut
        lda     SK_NEW
        beq     @skkeep
        lda     OT6_SCRIPTBUSY
        beq     @skkeep           ; quiet: placed this tick, as any line coming up
        ; a script runs: placed now, from the resting places.  A line on one
        ; of their places whose body is not shown (the body that was in front,
        ; dead and gone this tick: its line blanks where it stands below, at
        ; @gone) goes first, or the new one would stand clear of it
        ldy     #$0000
@skback:  lsr     SK_NEW
        bcc     @skbnext
        longa
        lda     OT6_LK_POS,y
        beq     @skbnext0         ; never seen quiet: the next quiet tick places it
        sta     SK_AT
        shorta
        lda     #$08
        tsb     OT6_LK_PLACE
        phy
        ldy     #$0000
@skblank: lda     OT6_LK_GR,y
        beq     @skblnext         ; no line
        tyx
        lda     f:Ot6RasterBitTbl,x
        and     OT6_LK_SHOWN
        bne     @skblnext         ; its body stands: its line is its own
        longa
        lda     OT6_LK_POS,y
        cmp     SK_AT
        shorta
@gonedead:                      ; (mutant_rom.py's seam: +0 the bne)
        bne     @skblnext
        jsr     @skclose
@skblnext:
        iny
        iny
        cpy     #$000c
        bcc     @skblank
        ply
@skbnext0:
        shorta
@skbnext: iny
        iny
        cpy     #$000c
        bcc     @skback
@skkeep:  ; quiet: a stacked body's place is kept for it (it has no line, so
        ; Ot6BgHud_ext's @pos does not)
        lda     OT6_SCRIPTBUSY
        bne     @skhold
        lda     SK_HIDE
        sta     SK_GRP
        ldy     #$0000
@skkept:  lsr     SK_GRP
        bcc     @skknext
        longa
        lda     SK_POS,y
        sta     OT6_LK_POS,y
        shorta
@skknext: iny
        iny
        cpy     #$000c
        bcc     @skkept
@skhold:  lda     OT6_LK_SHOWN    ; what the groups were made from
        sta     OT6_STACKSEEN
        lda     $e9e6           ; (w7ee9e6)
        sta     OT6_STACKVIS
        lda     SK_AIM
        and     #$3f
        sta     OT6_STACKAIM    ; (bit 7 clear: no place changed since)
        lda     SK_HIDE
        sta     OT6_STACKHIDE
        lda     SK_KEEP
        eor     #$ff
        and     SK_HIDE
@skmask:  eor     #$ff
        and     OT6_LK_SHOWN
        sta     OT6_LK_SHOWN
        shorta0
        rts
; local, a8: y = the slot offset of a line just closed for another of its
; stack, SK_AT its anchor, x its shadow base.  The flush draws the lines in
; slot order, a line's one-shot blank of its old place with it (#578), so a
; line handed to a lower slot was drawn and then blanked by the higher slot
; leaving the same place: a frame of no line, each time the target cursor left
; a stacked body (RULE blank-order).  When the lower line will cover every cell
; of this one, its blank is left out: no mark stands before any line
; (OT6_LK_MARKS), this one has six cells (a line of six or more on the same
; row covers them: Ot6HudPlace's column holds), it stands on the stack's own
; row (where the new line's search begins, and that place is clear of every
; slot below this one), and a body below it on the same place comes back this
; tick (SK_NEW).  Its record of what the flush drew (OT6_SHADOW + 2) is made 0
; after its anchor: an NMI between the two stores blanks as ever.  Preserves
; x, y.
@skseamless:
        lda     OT6_LK_MARKS
        bne     @sksx
        longa
        lda     OT6_LINEW,y
        cmp     #OT6_LINE_MIN
        bne     @sksx16           ; wider than six cells
        lda     SK_AT
        beq     @sksx16
        sec
        sbc     OT6_MAPBASE
        lsr
        lsr
        and     #$00f8
        sta     SK_ROW          ; its row * 8
        lda     OT6_LK_POS,y    ; the stack's own row * 8, as Ot6HudPlace
        xba                     ;   takes it (a byte's sum: the and drops
        clc                     ;   the carry, as its a8 add does)
        adc     #$0007
        and     #$00f8
        cmp     #OT6_FIELD_ROWS*8
        bcc     :+
        lda     #(OT6_FIELD_ROWS-1)*8
:       cmp     #OT6_FIELD_TOP*8
        bcs     :+
        lda     #OT6_FIELD_TOP*8
:       cmp     SK_ROW
        bne     @sksx16           ; a row off its own
        phx
        ldx     #$0000          ; each slot below this one
@sksxlow: stx     SK_ROW
        cpy     SK_ROW
        beq     @sksxno           ; none of them comes back on its place
        lda     f:Ot6RasterBitTbl,x
        and     SK_NEW
        and     #$00ff
        beq     @sksxnext
        lda     OT6_LK_POS,x
        cmp     OT6_LK_POS,y
        beq     @sksxyes
@sksxnext:
        inx
        inx
        bra     @sksxlow
@sksxyes: plx
@seamgap:                       ; (mutant_rom.py's seam: +0 the stz)
        stz     OT6_SHADOW+2,x  ; the flush leaves its cells to the new line
        bra     @sksx16
@sksxno:  plx
@sksx16:  shorta
@sksx:    rts
; local, a8: is the change only whose each stack's line is?  Each body whose
; line goes (SK_CAND) has a line standing where the flush last drew it (or has
; yet to draw it), and is
; paired with a body on its place (SK_POS) whose line comes back (SK_NEW) and
; that has no line, none drawn either; and every body of SK_NEW is paired so.
; SK_MODE nonzero: each pair's line is handed over (@skswap).  Out: carry set =
; every body paired (with SK_MODE 0, nothing written).  Clobbers a/x/y, SK_GRP,
; SK_AT, SK_USED.
@skpairs:
        stz     SK_USED
        lda     SK_CAND
        sta     SK_GRP          ; (shifted out)
        ldy     #$0000          ; a body whose line goes
@sppa:  lsr     SK_GRP
        bcc     @sppnext
        lda     OT6_LK_GR,y
        jeq     @spfail         ; no line
        cmp     #OT6_LK_BLANK
        jeq     @spfail         ; blanked where it stands
        jsr     Ot6HudLineBase
        longa
        lda     OT6_SHADOW+2,x
        beq     :+              ; not drawn yet (under a veil, as while an
        cmp     OT6_SHADOW,x    ;   attack's raster is up, the flush draws
        bne     @spfail16       ;   none): or moved, its old place not
:       lda     OT6_SHADOW,x    ;   blanked yet
        beq     @spfail16       ; (no place)
        lda     SK_POS,y
        sta     SK_AT           ; its place
        shorta
        ldx     #$0000          ; a body of SK_NEW on it
@sppb:  lda     f:Ot6RasterBitTbl,x
        and     SK_NEW
        beq     @sppbnext
        and     SK_USED
        bne     @sppbnext       ; paired already
        lda     OT6_LK_GR,x
        bne     @sppbnext       ; a line of its own
        longa
        lda     SK_POS,x
        cmp     SK_AT
        bne     @sppb16
        phx
        lda     f:Ot6LineBaseTbl,x
        tax
        lda     OT6_SHADOW,x
        ora     OT6_SHADOW+2,x
        plx
        and     #$ffff
        bne     @sppb16         ; a line drawn, or its blank to come
        shorta
        lda     f:Ot6RasterBitTbl,x
        tsb     SK_USED
        lda     SK_MODE
        beq     @sppnext
        jsr     @skswap
        bra     @sppnext
@sppb16:
        shorta
@sppbnext:
        inx
        inx
        cpx     #$000c
        bcc     @sppb
        bra     @spfail         ; none to take its line
@sppnext:
        iny
        iny
        cpy     #$000c
        jcc     @sppa
        lda     SK_USED
        cmp     SK_NEW
        bne     @spfail         ; a body whose line comes back has none to take
        sec
        rts
@spfail16:
        shorta
@spfail:
        clc
        rts
; local, a8: the line of the body at y (a slot offset) to be handed to the body
; at x where it stands: no line closed, none searched for, the raster's rows as
; they are.  Here the new body's line takes the old one's place and width
; (OT6_LK_POS, the wide record, OT6_LINEW, OT6_WPREV) and is to be built
; (OT6_LK_GR $01: no gauge reads $fe), with no anchor yet, so nothing of it is
; drawn; the tick's slot loop builds its cells for the new body, the old one's
; line standing meanwhile (SK_KEEP: its body stays shown this tick), and
; Ot6StackSwap, after the loop, moves the anchor over (OT6_STACKSWAP).  With
; the anchor moved here, the old line's cells stood under the new line's anchor
; until the next flush: an empty line for a frame when the old body was dead
; and still shown (wor_kt_poltergeist f255439, its screen check's map-blank).
; Preserves x, y; clobbers a, SK_AT.
@skswap:
        phx                     ; the new body's slot offset
        phy                     ; the old one's
        longa
        lda     f:Ot6LineBaseTbl,x
        asl
        pha                     ; [1,s] the new line's wide record, [3,s] the
        tyx                     ;   old body, [5,s] the new
        lda     f:Ot6LineBaseTbl,x
        asl
        tax                     ; x = the old line's wide record
        lda     $01,s
        tay                     ; y = the new line's
        lda     #OT6_WIDE_STRIDE/2
        sta     SK_AT
:       lda     OT6_WIDECELLS,x
        sta     OT6_WIDECELLS,y
        inx
        inx
        iny
        iny
        dec     SK_AT
        bne     :-
        lda     $03,s
        tax                     ; by slot offset
        lda     $05,s
        tay
        lda     OT6_LK_POS,x
        sta     OT6_LK_POS,y
        lda     OT6_LINEW,x
        sta     OT6_LINEW,y
        lda     OT6_WPREV,x
        sta     OT6_WPREV,y
        shorta
        lda     #$01
        sta     OT6_LK_GR,y     ; (built this tick)
        longa
        tya
        lsr
        tax
        shorta
        lda     f:Ot6HitBitTbl,x
        tsb     OT6_STACKSWAP   ; its anchor to come
        longa
        pla
        ply
        plx
        shorta
        rts
; local, a8: y = a slot offset; its line closed.  Preserves y.
@skclose: lda     #$00
        sta     OT6_LK_GR,y
        jsr     Ot6HudLineBase
        longa
        lda     #$0000
        sta     OT6_SHADOW,x
        jsr     Ot6HudReplace   ; its neighbours may take their own rows
        jsr     Ot6RasterStale
        shorta
        rts
.endproc


; [ a stack's line handed over: its anchor moved (#593) ]
; Ot6StackHide's @skswap readied each body of OT6_STACKSWAP to take the line
; of another body on its place, and this tick's slot loop has built its cells
; (with no anchor, nothing of them drawn).  Now the new line takes the old
; one's anchor, and the old one's anchor and the flush's record of it go, so
; the flush does not blank its cells: the next nmi draws the new line where
; the old one stood.  The four stores are made where no nmi can fall among
; them (@vclear): with the old anchor gone and its record not, the flush
; blanks the cells, and the new line's slot drawn before it shows none.  Then
; its copy into the raster's map (OT6_RT_COPY), the mark the flush drew before
; the old line (OT6_MARKSHOWN: the new one's to keep or blank) and whether the
; numeral hold may let it go (OT6_LK_ROWMOVED).  A body with no old line
; standing (it was closed this tick, @skreopen) has its line placed as a new one.
; The bits of OT6_STACKSWAP stay until the tick has placed its lines (@placed,
; v0.65): the numeral lift goes by them.
; a8/i16, db = $7e, from Ot6BgHud_ext after the slot loop.  Clobbers a/x/y;
; returns a8, b = 0.
SW_BIT  = OT6_HUDSTAGE+0        ; the new body's bit (the stage is free here)
.proc Ot6StackSwap
        .a8
        .i16
        ldy     #$0000          ; the new body
@new:   tyx
        lda     f:Ot6RasterBitTbl,x
        and     OT6_STACKSWAP
        jeq     @next
        lda     OT6_LK_GR,y
        jeq     @next           ; its line closed in the loop (its body gone)
        ldx     #$0000          ; the old one: hidden now, its line standing
@old:   lda     f:Ot6RasterBitTbl,x
        and     OT6_STACKHIDE
        beq     @onext
        lda     OT6_LK_GR,x
        beq     @onext
        longa
        lda     OT6_LK_POS,x
        cmp     OT6_LK_POS,y
        bne     @onext16
        phx
        lda     f:Ot6LineBaseTbl,x
        tax
        lda     OT6_SHADOW,x
        plx
        and     #$ffff
        bne     @found
@onext16:
        shorta
@onext: inx
        inx
        cpx     #$000c
        bcc     @old
        longa                   ; none: a line come back for one closed this
        lda     OT6_LK_POS,y    ;   tick (@skreopen), placed now, as any line
        shorta                  ;   coming up (its place never seen quiet: by
        beq     :+              ;   the next quiet tick)
        lda     #$09
        tsb     OT6_LK_PLACE
:       jmp     @next
@found: .a16
        phy                     ; [3,s] the new body's slot offset
        phx                     ; [1,s] the old one's
        lda     f:Ot6LineBaseTbl,x
        pha
        tyx
        lda     f:Ot6LineBaseTbl,x
        tay                     ; the new line's base
        plx                     ; the old line's
        shorta
        jsr     @vclear
        longa
        lda     OT6_SHADOW,x
        sta     OT6_SHADOW,y    ; the new line stands where the old one did
        stz     OT6_SHADOW,x    ; and the old one is gone, its cells left to
        stz     OT6_SHADOW+2,x  ;   the new one
        plx                     ; the old body
        ply                     ; the new
        stz     OT6_WPREV,x
        shorta
        lda     #$00
        sta     OT6_LK_GR,x
        phx
        longa
        tya
        lsr
        tax
        shorta
        lda     f:Ot6HitBitTbl,x
        sta     SW_BIT
        tsb     OT6_RT_COPY     ; its line into the raster's map (tsb, trb:
        longa                   ;   the nmi writes these bytes too, and never
        pla                     ;   inside an instruction)
        lsr
        tax                     ; the old body's slot
        shorta
        lda     f:Ot6HitBitTbl,x
        and     OT6_MARKSHOWN
        beq     :+
        lda     SW_BIT
        tsb     OT6_MARKSHOWN
        lda     f:Ot6HitBitTbl,x
        trb     OT6_MARKSHOWN
:       lda     f:Ot6HitBitTbl,x
        and     OT6_LK_ROWMOVED
        beq     :+
        lda     SW_BIT
        tsb     OT6_LK_ROWMOVED
        bra     @next
:       lda     SW_BIT
        trb     OT6_LK_ROWMOVED
@next:  iny
        iny
        cpy     #$000c
        jcc     @new
        shorta0
        rts
; local, a8: returns while the screen is on and short of line 192 (the h/v
; counters latched and read as the flush's @late reads them), so the nmi, which
; comes at line 225, cannot fall inside the few stores the caller makes next
; (a battle IRQ there is short).  Waits at most the vblank, once a line is
; handed over.  Clobbers a (b too).
; The latch through hSLHV works only while $4201 (hWRIO) bit 7 is set: with it
; clear, reading $2137 latches nothing and the counters read stale.  Every
; $4201 write stores $FF today (field/reset.asm, world/init.asm,
; cutscene_main.asm, the_end.asm); a write that clears bit 7 breaks this wait.
@vclear:
        lda     f:hSLHV         ; latch the counters
        lda     f:hSTAT78       ; (resets the read flip-flop)
        lda     f:hOPVCT        ; v, low byte
        xba
        lda     f:hOPVCT        ; v bit 8 (in bit 0)
        lsr
        xba
        bcs     @vclear         ; v >= 256
        cmp     #192
        bcs     @vclear         ; at the screen's end, or in vblank
        rts
.endproc

; [ the lines' rows are to be searched again ]  a16; preserves everything.
.proc Ot6HudReplace
        .a16
        pha
        shorta
        lda     #$01
        tsb     OT6_LK_PLACE    ; (db = $7e)
        longa
        pla
        rts
.endproc

; y = slot offset -> x = its line's offset in the shadow (14 a slot).  a8 (b
; kept); preserves a and y.
.proc Ot6HudLineBase
        .a8
        .i16
        pha
        tyx
        lda     f:Ot6LineBaseTbl,x
        ldx     #$0000
        phx
        sta     $01,s
        plx
        pla
        rts
.endproc

Ot6LineBaseTbl:
        .word   0, 14, 28, 42, 56, 70

; one monster line's cells. x = shadow line base (kept), y = monster slot
; offset (kept).  a8/i16, db=$7e, b = 0.
.proc Ot6BgHudLine
        .a8
        .i16
        ; blank the five cell words, rebuild below. the anchor word at +0
        ; is only committed at the very end (and only when it changes):
        ; the NMI flush can fire mid-rebuild, so the enable is the commit.
        stz     $3ed2           ; the weakness cells claimed so far, x2
        longa
        lda     #$21ff          ; (#573: into the stage, OT6_HUDSTAGE, and
@hudstage:                      ; (mutant_rom.py's seam: the six stores)
        sta     f:$7e0000+OT6_HUDSTAGE+0        ;   the line's cells take the
        sta     f:$7e0000+OT6_HUDSTAGE+2        ;   built ones at @done: blanked
        sta     f:$7e0000+OT6_HUDSTAGE+4        ;   in place, a flush that fell
        sta     f:$7e0000+OT6_HUDSTAGE+6        ;   inside the rebuild painted
        sta     f:$7e0000+OT6_HUDSTAGE+8        ;   the line blank for a frame)
        sta     f:$7e0000+OT6_HUDSTAGE_LEAD     ; the lead cell too
        .repeat ::OT6_WEAK_MAX-4, i               ; and a wide line's others
        sta     f:$7e0000+OT6_HUDSTAGE+10+2*i
        .endrepeat
        shorta0
        ; the shield gauge (#397): the lead cell and cell 0.  shielded: the
        ; emblem (fixed cell $71) in the lead cell and the slot's count tile
        ; in cell 0, both in text palette 0, plain white.
        ; broken: the broken shield (the slot's tile 100) in the lead cell,
        ; palette 7, and cell 0 empty.  shieldless: both empty.
        ; dead monsters: cells stay blank, line stays live (erases old art).
        ; all of it as of the last hit shown (#539, Ot6ShownGauge)
        lda     OT6_LK_GR,y
        cmp     #OT6_LK_BLANK   ; a body off the screen, in a script: blank, as
        bne     @shown          ;   a dead one's
        lda     #$40
        bra     :+
@shown: jsr     Ot6ShownGauge
:
        jsr     Ot6MarkStage    ; the trap's mark before the emblem (#546)
        bit     #$40
        jne     @done           ; dead or petrified
        cmp     #$00
        bpl     @count
        lda     #100            ; the broken shield's tile
        bra     @tile
@count:
@nogauge:                       ; (mutant_rom.py's seam: +0 the and, #573)
        and     #$3f
        jeq     @slots          ; shieldless
        cmp     #100            ; the count tiles run 1..99
        bcc     @tile
        lda     #99
@tile:  phx
        pha                     ; the tile: a count 1..99, or 100 = broken
        longa
        tya
        lsr                     ; monster slot 0-5 (y is the 2-byte offset)
        tax
        shorta
        lda     $01,s
        ; the slot's cell draws the tile only once the flush has uploaded
        ; it (#292); until then it still shows the last one, for a frame
        ; or so.  ask for the upload when the cell holds another tile.
        ; the wanted tile is written first, changed or not: an upload asked
        ; for earlier and still held (a dialogue window, a font re-lay) then
        ; lands this count.  a count that went 3, 2, 3 while one was held
        ; left the 2 standing to be uploaded, and since #583 no rebuild of an
        ; unchanged line put it right.  the nmi may land between any two of
        ; these: it uploads WANT, sets HAVE to it and drops the bit, and
        ; every order ends with HAVE = the count
@shwant:                        ; (mutant_rom.py's seam: the two's order)
        sta     OT6_SHWANT,x    ; db = $7e here
        cmp     OT6_SHHAVE,x
        beq     :+
        lda     f:Ot6ShieldBitTbl,x
        tsb     OT6_SHPEND
:       lda     f:Ot6ShieldSlotCellTbl,x
        xba                     ; b = the slot's cell
        pla                     ; a = the tile
        plx                     ; the shadow line base
        cmp     #100
        bne     @gauge
        lda     OT6_STILLMARK   ; #538: anything Still Life marks or holds?
        ora     OT6_STILLHELD   ;   (one test a line while nothing is)
        bne     @pbroke
        lda     #OT6_BROKEN_ATTR ; broken: the slot's cell in the lead cell,
        xba                     ;   palette 7; cell 0 stays empty
        longa
        sta     f:$7e0000+OT6_HUDSTAGE_LEAD
        shorta0
        bra     @slots
@pbroke:
        xba                     ; a = the slot's cell
        pha
        jsr     Ot6StillBrokenAttr ; palette 7, or green while Still Life
        xba                     ;   holds the break or waits on the next
        pla
        longa
        sta     f:$7e0000+OT6_HUDSTAGE_LEAD
        shorta0
        bra     @slots
@gauge: lda     OT6_UNDERPAINT  ; #538: anything painted on a shield line?
        ora     OT6_UNDERLATE
        ora     OT6_STILLMARK
        bne     @pgauge
        lda     #OT6_GAUGE_ATTR ; whole-word stores, as above
        xba
        longa                   ; a = attr << 8 | the slot's cell
        sta     f:$7e0000+OT6_HUDSTAGE+0        ; cell 0: the count tile
        lda     #(OT6_GAUGE_ATTR << 8) | OT6_EMBLEM
        sta     f:$7e0000+OT6_HUDSTAGE_LEAD     ; the lead cell: the emblem
        shorta0
        bra     @slots
@pgauge:
        xba                     ; a = the slot's cell
        pha
        jsr     Ot6UnderAttr    ; the count: green while Underpainting waits
        xba
        pla
        longa                   ; a = attr << 8 | the slot's cell
        sta     f:$7e0000+OT6_HUDSTAGE+0
        shorta0
        jsr     Ot6StillAttr    ; the emblem: green while Still Life waits
        xba
        lda     #OT6_EMBLEM
        longa
        sta     f:$7e0000+OT6_HUDSTAGE_LEAD
        shorta0
        ; weakness slots into cells 1 on, in Octopath's fixed order (#571):
        ; one draw-order table (Ot6WeakOrderTbl, ot6_icons.asm) names the
        ; fourteen keys, the weapon types first, then the elements, and the
        ; same table orders every other place a row is shown.  A key the
        ; body is weak to claims the next cell: its icon once revealed, else
        ; a grey '?'.  Every weakness has a cell (#572: until v0.58 the line
        ; stopped at four, and the AtmaWeapon's fifth, bolt, had none).  An
        ; element the body also absorbs is no weakness: the hit heals it and
        ; chips nothing, so its '?' could never open (the Anemone's bolt; the
        ; Girl of the final battle, weak to all eight and absorbing all
        ; eight).  A body every type breaks
        ; (the Intangir, the Speck) shows one cell for the six at the first
        ; type's place, the any-weapon mark (#566), '?' until any type of it
        ; is revealed.
@slots: phx                     ; [1,s] the line's base
        ; v0.56: a body with no gauge (its Ot6ShieldTbl row: no shields, no
        ; types) shows no weakness either (#573 point 3): the naked Merchant
        ; in South Figaro (B.Day Suit, $13B, weak to an element) showed a
        ; lone grey '?' where his line would be
        lda     OT6_SHIELD_MAX+8,y
@nogaugeweak:                   ; (mutant_rom.py's seam: +0 the bne)
        bne     :+
        lda     $3ea4,y         ; type weaknesses (OT6_BP_CLASS + 8)
        and     #OT6_CLASSES
        jeq     @edone
:
        ; the keys still to draw, one byte an axis: the walk ends when both
        ; are spent, so a body weak to two keys walks to its second and no
        ; further (the walk runs for every live line on every frame of the
        ; battle loop, whose budget is close to full)
        lda     OT6_LK_ELEM,y   ; as the player has seen them (#580), less
        sta     $3ecf           ;   the absorbed: elements still to draw
        lda     $3ea4,y         ; type weaknesses (OT6_BP_CLASS + 8)
        and     #OT6_CLASSES
        sta     $3ece           ; types still to draw
        cmp     #OT6_CLASSES
        bne     @walk
        ; a body every type breaks: one cell for the six, at the first type's
        ; place (the types come first), the any-weapon mark or its '?'
        stz     $3ece
        inc     $3ed2
        inc     $3ed2
        lda     $3ea5,y
        and     #OT6_CLASSES
        beq     @anyq
        lda     OT6_CLOUDS
        longa
        bne     :+
        lda     #($21 << 8) | OT6_ANYWEAPON
        bra     @anyw
:       lda     #($21 << 8) | OT6_PLATE_ANY     ; over clouds (#589)
        bra     @anyw
@anyq:  longa
        lda     #(OT6_QMARK_ATTR << 8) | OT6_QMARK      ; '?' in grey
@anyw:  sta     f:$7e0000+OT6_HUDSTAGE+2        ; cell 1
        shorta0
@walk:  ldx     #$0000          ; the draw-order position
@ord:   lda     $3ece
        ora     $3ecf
        jeq     @edone          ; every weak key drawn
        lda     $3ed2
@weakcap:                       ; (mutant_rom.py's seam: +1 the cap)
        cmp     #OT6_WEAK_MAX*2
        jcs     @edone          ; the line is full (no body has more)
        phx
        lda     f:Ot6WeakOrderTbl,x
        tax                     ; the key (b is 0)
        cpx     #$0008
        bcs     @cls
        lda     f:Ot6KeyBitTbl,x
        and     $3ecf
        beq     @skip
        eor     $3ecf
        sta     $3ecf           ; drawn now
        lda     $3e91,y         ; revealed elements
        bra     @claim
@cls:   lda     f:Ot6KeyBitTbl,x
        and     $3ece
        beq     @skip
        eor     $3ece
        sta     $3ece
        lda     $3ea5,y         ; revealed types (OT6_BOOST_REVEALED + 8)
@claim: and     f:Ot6KeyBitTbl,x        ; nonzero: revealed
        beq     @q
        lda     f:Ot6ElemPalTbl,x       ; the key's colour (types: white)
        ora     #$21
        xba
        cpx     #$0008
        bcs     @tg
        lda     f:Ot6ElemGlyphTbl,x
        cpx     #$0004          ; wind, the one white element
        bne     @w
        lda     OT6_CLOUDS
        beq     :+
        lda     #OT6_PLATE_WIND
        bra     @w
:       lda     f:Ot6ElemGlyphTbl,x
        bra     @w
@tg:    lda     OT6_CLOUDS      ; over clouds (#589): the white icons edged in
        bne     :+              ;   black
        lda     f:Ot6ClassGlyphTbl-8,x
        bra     @w
:       lda     f:Ot6PlateCellTbl-8,x
@w:     longa
        bra     @put
        .a8
@q:     longa
        lda     #(OT6_QMARK_ATTR << 8) | OT6_QMARK      ; '?' in grey
@put:   pha                     ; attr << 8 | glyph
        inc     $3ed2           ; claim the next cell
        inc     $3ed2
        lda     $3ed2
        and     #$00ff
        tax                     ; the cell's offset in the stage
        pla
        sta     f:$7e0000+OT6_HUDSTAGE,x
        shorta0
@skip:  plx                     ; the position
        inx
        cpx     #OT6_WEAK_KEYS
        jcc     @ord
@edone: plx
@done:  ; the built cells into the line, each a whole word (#573: a flush
        ; landing between two of these paints old and new cells side by side
        ; for a frame, never a blank line); x = the shadow line base
        longa
        lda     f:$7e0000+OT6_HUDSTAGE+0
        sta     f:$7e0000+OT6_SHADOW+4,x
        lda     f:$7e0000+OT6_HUDSTAGE+2
        sta     f:$7e0000+OT6_SHADOW+6,x
        lda     f:$7e0000+OT6_HUDSTAGE+4
        sta     f:$7e0000+OT6_SHADOW+8,x
        lda     f:$7e0000+OT6_HUDSTAGE+6
        sta     f:$7e0000+OT6_SHADOW+10,x
        lda     f:$7e0000+OT6_HUDSTAGE+8
        sta     f:$7e0000+OT6_SHADOW+12,x
        lda     f:$7e0000+OT6_HUDSTAGE_LEAD
        sta     OT6_HUDLEAD,y   ; (db = $7e here)
        ; the line's width (#572), never less than it has in the map already:
        ; a line that loses a weakness (WallChange) draws its end blank, and
        ; takes its own width when it next comes up
        lda     $3ed2
        and     #$00ff
        clc
        adc     #$0004          ; the lead cell and the count
        cmp     #OT6_LINE_MIN
        bcs     :+
        lda     #OT6_LINE_MIN
:       phx                     ; [3,s] the shadow line base
        pha                     ; [1,s] the width wanted
        lda     OT6_SHADOW,x
        bne     @up
        lda     OT6_WPREV,y     ; no line now: what is still to be blanked
        bra     @max
@up:    txa
        asl
        tax
        lda     OT6_WIDE,x
@max:   cmp     $01,s
        bcc     :+
        sta     $01,s
:       pla
        sta     OT6_LINEW,y
        plx
        cmp     #OT6_LINE_MIN+1
        bcc     @narrow
        txa
        asl
        tax
        lda     OT6_LINEW,y
        cmp     OT6_WIDE,x
        beq     @wide
        lda     #$0002          ; wider than it is drawn: it is placed again
        tsb     OT6_LK_PLACE
@wide:  lda     OT6_HUDSTAGE_LEAD       ; the line whole, its lead first
        sta     OT6_WIDECELLS,x
        .repeat ::OT6_WEAK_MAX+1, i
        lda     OT6_HUDSTAGE+2*i
        sta     OT6_WIDECELLS+2+2*i,x
        .endrepeat
        txa
        lsr
        tax                     ; the shadow line base again
@narrow:
        tya                     ; #590: and in the lines' other map
        lsr
        phx
        tax
        shorta
        lda     f:Ot6ShownBitTbl,x
        tsb     OT6_RT_COPY
        plx
        clr_a
        rts
.endproc

; [ place one line: its anchor ]
; x = the shadow line base, y = the slot offset, both kept.  a8/i16, db=$7e.
.proc Ot6HudPlace
        .a8
        .i16
        ; adopted only on quiet ticks.
        ; the anchor holds while OT6_SCRIPTBUSY is up (a battle script may
        ; be driving monster-position transients, listed at
        ; Ot6ScriptBegin_ext: the caller's test) and recomputes on
        ; script-free frames, where coords are settled by construction.  a
        ; change that survives into a quiet frame is adopted on it.
        ;
        ; the row source is not the frame's raw $804b: cur_poi_set
        ; (btlgfx_main.asm:1032, run every frame at :1738) derives it as
        ; $80cf + height*8 - 8 + $8057, and $8057 is a sprite-priority
        ; bias whose value is path-dependent: seeded per species from
        ; MonsterOverlap at monster load (btlgfx_main.asm:4671; whelk
        ; head = 8, guards = 0), zeroed for all slots by every $80/$83
        ; animation init (magic_init_131long, :39277), and never re-
        ; seeded until the next monster load. so: strip the live $8057
        ; back out (the sprite's own last row, stable across the whole
        ; $8057 lifecycle; v0.56 re-applies no seed, below). the column source
        ; $800f = $80c3 + width*4 has no such term. 8-bit low-byte reads
        ; throughout: transients riding the high bytes ($80/$83's -$0100 y
        ; displacement, stashed/restored at :39292/:29884) never reach
        ; this code.
        phx                     ; [1,s] the shadow line base (14 * slot)
        ; the cells' stage (copied into the lines already) is this anchor's
        ; scratch: +0 the line's own row * 8, +2 the column
        ; (word), +4 the try (word), +6 the candidate anchor (word)
        ; (#572: row and column as the last quiet tick read them, OT6_LK_POS:
        ; on a quiet tick this one, while a script runs the resting ones)
        lda     OT6_LK_POS+1,y  ; $804b less the live priority shift: the
                                ;   sprite's last row, as drawn
        clc
@rowadd:                        ; (mutant_rom.py's seam: +1 the round-up)
        adc     #$07            ; first row fully past the monster's tile
        and     #$f8            ; box: monsters blink by redrawing their
                                ; own box, and an anchor rounded into its
                                ; last row flickers with every blink
        ; v0.56 Gold Bear: the line stands on the sprite's own last row, for
        ; every species.  The load-time priority seed (MonsterOverlap) is a
        ; sorting bias, not a place: re-applied here it put a seeded body's
        ; line that far under it ($48: the Gold Bear's nine rows, behind the
        ; command windows, and the v0.55 cave fight showed no line at all;
        ; the Io and the Tentacles; Number 128's upper blade's line six rows
        ; down, by its body).  A row past the field takes the field's last.
        cmp     #OT6_FIELD_ROWS*8
@rowfit:                        ; (mutant_rom.py's seam: +0 the bcc)
        bcc     @rowok
        lda     #(OT6_FIELD_ROWS-1)*8
@rowok: ; a body near the top of the screen (the Air Force's Speck, last row 3)
        ; has its line under the message box's rows: a line is drawn over the
        ; box and hid the words there
        cmp     #OT6_FIELD_TOP*8
@rowtop:                        ; (mutant_rom.py's seam: +0 the bcs)
        bcs     :+
        lda     #OT6_FIELD_TOP*8
:       sta     OT6_HUDSTAGE+0  ; the line's own row * 8
        lda     OT6_LK_POS,y    ; $800f, the sprite's centre
        lsr
        lsr
        lsr
        dec                     ; the anchor column, -1..30
        ; #573: all six cells on the screen.  the lead cell is the anchor's
        ; left neighbour and the last cell four past it, so the anchor is
        ; held to columns 2..26: a monster at the right edge (a back
        ; attack's, or a pincer's) has its line shifted left rather than
        ; clipped (the battle screen masks its right 8 pixels, column 31,
        ; too: at anchor 27, as until v0.58, the fourth weakness was behind
        ; the mask) or wrapped into the next row, one at the left
        ; edge shifted right rather than losing its emblem to the row above
        ; or to the battle screen's masked left 8 pixels (column 0: round
        ; two's battle_hudedge saw the emblem gone at anchor 1).
@clamp:                         ; (mutant_rom.py's seam: +0 the cmp)
        cmp     #$1b
        bcc     @cmin           ; 0..26
        bmi     @clo            ; -1 ($ff)
        lda     #$1a            ; 27..30: column 26
        bra     @cok
@cmin:  cmp     #$02
@clampmin:                      ; (mutant_rom.py's seam: +0 the bcs)
        bcs     @cok
@clo:   lda     #$02            ; -1 to 1: column 2
@cok:   sta     OT6_HUDSTAGE+2
        stz     OT6_HUDSTAGE+3  ; the column, a word
        longa
        lda     OT6_LINEW,y
        lsr
        sta     OT6_HUDSTAGE+8  ; the line's cells
        cmp     #OT6_LINE_MIN/2+1
        bcc     @colok
        ; #572: a wide line's last cell is on the screen too: the more cells,
        ; the further left its anchor is held (column 32 less the cells)
        eor     #$ffff
        sec
        adc     #32
        cmp     OT6_HUDSTAGE+2
@wideclamp:                     ; (mutant_rom.py's seam: +0 the bcs)
        bcs     @colok
        sta     OT6_HUDSTAGE+2
@colok: shorta
        ; v0.56 Gold Bear: no two lines overlap.  monsters stand 32 px apart and a line
        ; is six cells (48 px) and writes all six every frame, so a line
        ; drawn next to another's erased its neighbour's emblem and count
        ; (the three soldiers in South Figaro).  Each line takes the first
        ; of its own row, one below, one above, two below, two above, three
        ; below, three above that stays on the field and stands clear of
        ; every lower slot's line: lower slots are placed first in this
        ; same pass, so the order is fixed and a line moves only when a
        ; neighbour's does (one enters, dies, moves or grows).  Clear is, on
        ; one row, more than the left line's cells apart (seven for a line of
        ; six: the trap's mark cell stands before the right one's lead, #546).
        ; every line's mark cell is in column 0 or later and its last cell in
        ; column 30 or before, so anchors on different rows are always that
        ; far apart, and one test of their distance covers rows and columns.
        ; If no try is clear, the line keeps its own row (no formation comes
        ; to that, whatever Debilitators add: tools/check_hud_rows.py).
        longa
        stz     OT6_HUDSTAGE+4          ; (the try; $fffe: its own place)
        ; v0.59: with a damage numeral up (the caller's bit 7), a line that
        ; stands drawn tries its own place first, if it is still in its column
        ; and on one of its rows and the line has not grown or shrunk.
        ; v0.62 (#593): and its body has stood on no other row since the line
        ; was placed (OT6_LK_ROWMOVED, as the column test below for its
        ; column): a body that moved down a row or three on a quiet tick had
        ; its line kept on its lower rows for the rest of the hold
        ; (battle_numshift).  A line placed above its own row, its lower rows
        ; taken by a lower slot's line, keeps that place when the lower line
        ; goes (formation $10F, four Vectaurs: build/attempts/
        ; review-v062-display/).  Every placing clears the slot's bit
        phx
        tya
        lsr
        tax
        shorta
        lda     f:Ot6HitBitTbl,x
        trb     OT6_LK_ROWMOVED ; z clear: it was set
        longa
@rowmoved:                              ; (mutant_rom.py's seam: +0 the beq)
        beq     :+                      ; its body stood on no other row
        plx
        bra     @try                    ; it moved: another row
:       plx
        shorta
        lda     OT6_LK_PLACE
        longa
        bpl     @try
        lda     OT6_SHADOW,x
        beq     @try                    ; a line coming up
        txa
        asl
        tax
        lda     OT6_WIDE,x
        sta     OT6_HUDSTAGE+10
        txa
        lsr
        tax
        lda     OT6_LINEW,y
        cmp     #OT6_LINE_MIN+1
        bcs     :+
        lda     #$0000                  ; (six cells: OT6_WIDE has 0)
:       cmp     OT6_HUDSTAGE+10
        bne     @try                    ; it grew or shrank
        lda     OT6_SHADOW,x
        sec
        sbc     OT6_MAPBASE
        pha
        and     #$001f
        cmp     OT6_HUDSTAGE+2
        bne     @own0                   ; its body moved: another column
        pla
        lsr
        lsr                             ; its row * 8 (row * 32 / 4)
        and     #$00f8
        sec
        sbc     OT6_HUDSTAGE+0          ; less its own row * 8: the low byte
        and     #$00ff                  ;   wraps for a row up
        cmp     #24+1
        bcc     @own                    ; 0 to 3 rows down
        cmp     #$0100-24
        bcc     @try                    ; not one of its rows
@own:   lda     OT6_SHADOW,x
        sta     OT6_HUDSTAGE+6
        lda     #$fffe
        sta     OT6_HUDSTAGE+4
        phy
        ldx     #$0000
        ldy     #$0000
        jmp     @low
@own0:  pla
@try:   ldx     OT6_HUDSTAGE+4
        lda     OT6_HUDSTAGE+0
        and     #$00ff
        clc
        adc     f:Ot6RowTryTbl,x        ; a row up wraps past $ff00
        cmp     #OT6_FIELD_ROWS*8       ;   and fails here with a row
        bcs     @next                   ;   below the field
        cmp     #OT6_FIELD_TOP*8
@trytop:                                ; (mutant_rom.py's seam: +0 the bcc)
        bcc     @next                   ; or up in the message box's rows
        asl
        asl                             ; row * 32
        clc
        adc     OT6_HUDSTAGE+2
        clc
        adc     OT6_MAPBASE
        sta     OT6_HUDSTAGE+6          ; the candidate anchor
        phy
        ldx     #$0000
        ldy     #$0000                  ; the lower slot's offset
@low:   txa
        cmp     $03,s
        bcs     @take                   ; every lower slot's line is clear
        lda     OT6_SHADOW,x
        beq     @lnext                  ; that slot has no line
        sec
        sbc     OT6_HUDSTAGE+6
        bpl     @right
        eor     #$ffff
        inc
        sta     OT6_HUDSTAGE+10         ; it stands left: its cells count
        lda     OT6_LINEW,y
        lsr
        bra     @far
@right: sta     OT6_HUDSTAGE+10
        lda     OT6_HUDSTAGE+8          ; this line does: its own count
@far:   cmp     OT6_HUDSTAGE+10
@clear:                                 ; (mutant_rom.py's seam: +0 the bcs)
        bcs     @close                  ; too close: the next try
@lnext: iny
        iny
        txa
        clc
        adc     #$000e
        tax
        bra     @low
@close: ply
        lda     OT6_HUDSTAGE+4
        bpl     @next
        stz     OT6_HUDSTAGE+4          ; its own place is not clear: the search
        lda     $01,s                   ;   (x the shadow base again)
        tax
        bra     @try
@next:  lda     OT6_HUDSTAGE+4
        inc
        inc
        sta     OT6_HUDSTAGE+4
        cmp     #Ot6RowTryEnd-Ot6RowTryTbl
        bcc     @try
        lda     OT6_HUDSTAGE+0          ; none clear: the line's own row
        and     #$00ff
        asl
        asl
        clc
        adc     OT6_HUDSTAGE+2
        clc
        adc     OT6_MAPBASE
        bra     @have
@take:  ply
        lda     OT6_HUDSTAGE+4
        bpl     :+
        shorta                          ; held: the rows are searched again
        lda     #$04                    ;   once no numeral is up
        tsb     OT6_LK_PLACE
        longa
:       lda     OT6_HUDSTAGE+6
@have:  plx                     ; the shadow line base
        ; v0.56 review: an anchor off the field map is never committed.
        ; Every anchor the search above makes is in rows 5-18, columns
        ; 2-26 (fewer for a wide line); one that is not was made from corrupted scratch (the
        ; numeral lift's NMI shared this stage until the review: $015F,
        ; below the map, sent the flush's six cells outside bg3's map),
        ; and the flush has no range check of its own (its NMI budget has
        ; no room).  The line keeps the anchor it had, which passed this
        ; test or is 0, no line.
        pha                     ; [1,s] the anchor
        sec
        sbc     OT6_MAPBASE
@anchorfit:                     ; (mutant_rom.py's seam: +0 a bra over the test)
        cmp     #OT6_FIELD_ROWS*32
        bcs     @unfit          ; below the map base (wrapped), or row 19 on
        and     #$001f
        cmp     #$0002
        bcc     @unfit          ; column 0 or 1
        asl                     ; (carry 0)
        adc     OT6_LINEW,y
        cmp     #OT6_LINE_MIN+26*2+1
        bcs     @unfit          ; its cells past column 30
        pla
        cmp     OT6_SHADOW,x
        beq     @keep           ; unchanged: write nothing at all
        jsr     Ot6RasterStale
        sta     OT6_SHADOW,x    ; adopt (atomic word: the enable
                                ;   is still the commit; the
                                ;   nmi flush can fire mid-frame,
                                ;   and the flush's prev/cur pass
                                ;   blanks the vacated cells)
@keep:  ; and the width to draw it at (#572), after its place: a flush between
        ; the two stores draws a grown line's first cells in the new place
        txa
        asl
        tax
        lda     OT6_LINEW,y
        cmp     #OT6_LINE_MIN+1
        bcs     :+
        lda     #$0000          ; six cells
        bra     @setw
:       sta     OT6_WIDEANY
@setw:  cmp     OT6_WIDE,x
        beq     :+
        sta     OT6_WIDE,x
        jsr     Ot6RasterStale
:
        txa
        lsr
        tax
@out:   shorta0
        rts
@unfit: pla
        bra     @out
.endproc

; monster slot (0-5) -> its bit in the $201e "monsters shown" mask. slot s is
; bit s.
Ot6ShownBitTbl:
        .byte   $01,$02,$04,$08,$10,$20

; v0.56 Gold Bear: the rows a line tries, in pixels from its own (Ot6BgHudLine @try):
; its own, one below, one above, two below, two above, three below, three above
Ot6RowTryTbl:
        .word   0, 8, $fff8, 16, $fff0, 24, $ffe8
Ot6RowTryEnd:

; ------------------------------------------------------------------------------

; [ vblank flush: shadow lines -> bg3 field tilemap ]

; called from the battle nmi right after the oam dma.

                                ; OT6_HUDCOPY ($57de) is retired and not ours:
                                ;  $57de is inside vanilla's
                                ;  `ram_res w7e57d5, 128`. kept only so the
                                ;  memory map records that this range is
                                ;  vanilla's, not free.)
                                ; OT6_ATKCLASS is the executing attack's
                                ; class byte: one of
                                ;   $01/$02/$04/$08 (+$80 null-break), 0 =
                                ;   classless. set by the three load hooks,
                                ;   read per target by Ot6ClassChip. lives
                                ;   in retired OT6_HUDDIRTY's byte, inside
                                ;   the m2 trace-verified strip and the
                                ;   InitBP clear.

; weakness codex species stash: one word per monster slot so the chip procs
; can find the active save page's species entry at reveal time.
                                ; OT6_SPECIES: per-slot species stash (6 words)
                                ; OT6_PIPCUR/PIPPREV/PIPCELL: retired;
                                ;   see ot6_memory.inc
                                ; OT6_LASTLR: last frame's L/R bits
                                ; OT6_RESTAGE: open list wants a re-render
                                ; OT6_FONTDIRTY: font re-lay stages remaining.
                                ; RELOCATED from $57d5: vanilla reserves
                                ; $57d5..$5854 as the battle name-scratch
                                ; string (ram_res w7e57d5,128: GfxCmd_01
                                ; attack names, GfxCmd_11 monster specials,
                                ; and swdtech/esper name loaders all write
                                ; byte 0 nonzero), so every named-attack
                                ; banner would trigger a full ~46-scanline
                                ; font re-lay in the nmi tail and tear the
                                ; frame. $57b9 is the spare
                                ; byte after OT6_ATKCLASS, inside the m2
                                ; trace-verified strip and the InitBP @clr
                                ; (bank-F0 writers only).
; Note: the boundary is not "$57d5+ is vanilla's alone". btlgfx_ram.inc
; reserves two buffers, w7e5755,128 and w7e57d5,128, both vanilla's.
; vanilla's writes into the $5755 buffer stop at $576b, so the OT6 strip
; from $57b6 up is clear. Below $576b is not. See OT6_SHADOW.
OT6_RELAY_STAGES := 4           ; icons x2, glyphs x2 (128-160b each)

; the strip $57ba-$57bf (between OT6_FONTDIRTY and OT6_SPECIES,
; inside the m2 trace-verified free range). InitBP's @clr loop deliberately
; stops at $57b9:
; clearing $57bc would eat the random-encounter marker the field just set.
; occupants: $57ba-$57bb spare, $57bc RANDPEND, $57bd RANDBTL,
; $57be HUDVEIL, $57bf SCRIPTBUSY (HUDVEIL and SCRIPTBUSY init-cleared one
; byte at a time in InitBP).
                                ; OT6_RANDPEND marks that the NEXT battle is
                                ; a random encounter:
                                ;   holds OT6_RANDMAGIC, set by
                                ;   Ot6MarkRandom from the two field/world
                                ;   random-battle triggers; consumed
                                ;   (compared + cleared) by InitBP.
                                ; OT6_RANDBTL marks this battle as random
                                ;   (InitBP's normalized 0/1 copy of the
                                ;   marker; read at victory by
                                ;   Ot6RewardScale_ext). the copy-and-
                                ;   clear protocol means a marker can
                                ;   never leak past one battle: every
                                ;   InitBattle refreshes $57bd and zeroes
                                ;   $57bc, so an event battle after a
                                ;   fled or lost random encounter reads
                                ;   0. two junk defenses on top (the
                                ;   strip is init-exempt, so power-on/
                                ;   menu junk lives here until the first
                                ;   battle): the marker
                                ;   is a magic value, not "nonzero", and
                                ;   Ot6DangerStep word-clears both bytes
                                ;   on every danger-checked field step.
OT6_RANDMAGIC := $a5            ; the marker value (junk is $00/$ff in
                                ;   every observed boot line)
                                ; OT6_HUDVEIL: monster entry/exit animation
                                ;   owns bg3: the flush writes vanilla's
                                ;   $01ee junk fill over each live hud
                                ;   line instead of its cells (shadow
                                ;   untouched). set/cleared by
                                ;   Ot6EntryExitVeil_ext, cleared by
                                ;   InitBP (the strip is init-exempt, so
                                ;   power-on junk here would blank the
                                ;   hud from battle one).
                                ; OT6_SCRIPTBUSY: battle animation script
                                ;   (BtlGfx_04 "execute battle script")
                                ;   is executing, so monster coords may
                                ;   be animation transients. raised/
                                ;   cleared by Ot6ScriptBegin_ext /
                                ;   Ot6ScriptEnd_ext (bank F0, keeping
                                ;   the strip's F0-only writer
                                ;   invariant) from the Ot6BtlGfx04_c1
                                ;   wrapper behind BtlGfxTbl's $04
                                ;   entry. the hud builder holds anchor
                                ;   adoption while set. cleared by
                                ;   InitBP (init-exempt strip: power-on
                                ;   junk would freeze anchor adoption)
                                ;   and self-healing besides: the first
                                ;   completed script clears it.

; [ monster entry/exit animations: veil the under-enemy hud ]

; every jsl DoMonsterEntryExit site in bank c1 is re-pointed here (same
; four bytes, no code motion). the entry/exit effect family, and the whelk
; retract's FADE_DOWN/FADE_UP wipes in particular, sweeps the battle-field
; bg3 region with a per-scanline scroll wave (hdma #2, fed from the
; w7e4af5 table the effect animates), and it assumes the field map holds
; nothing visible but its own mask tiles: vanilla blanks even its banner
; rows to the $01ee junk fill before scrolling. our under-enemy hud lines
; ride that same map, so without the veil the wipe would smear their
; glyphs across the screen. while the veil byte is set the nmi flush
; writes the $01ee fill over each live line instead of its cells, so the
; field map is word-identical to vanilla's for the whole animation, and
; the shadow itself is untouched, so the first flush after the effect
; repaints the hud as built (or blanks it, if the monster left with the
; effect). a8/i16 at every call site (battle gfx script context); the anim
; returns a8/i16 on every path, so the sep #$20 is redundant.

.proc Ot6EntryExitVeil_ext
        .a8
        .i16
        lda     #$01
        sta     f:$7e0000+OT6_HUDVEIL
        jsl     DoMonsterEntryExit
        sep     #$20
        lda     #$00
        sta     f:$7e0000+OT6_HUDVEIL
        rtl
.endproc

; one monster line of the flush, k = 0..5: the shadow line at
; OT6_SHADOW + 14k (cur, prev, five cells), its lead cell at OT6_HUDLEAD + 2k.
; a16, d = $2100, db = $7e; the stack holds [1,s] the marks test and [3,s]
; the veil (the flush's loop setup).  Clobbers a, x, y.
.macro ot6_flush_line k
        lda     OT6_SHADOW+14*k         ; cur
        ora     OT6_SHADOW+14*k+2       ; prev
        jeq     .ident(.sprintf("@fs%d", k))    ; never drawn: nothing to do
        lda     OT6_SHADOW+14*k+2
        beq     .ident(.sprintf("@fw%d", k))
        cmp     OT6_SHADOW+14*k         ; moved?
        beq     .ident(.sprintf("@fw%d", k))
        ldx     #14*k                   ; one-shot: blank the old cells,
        ldy     #2*k
        jsr     @trans                  ;   gated
        bcs     .ident(.sprintf("@fs%d", k))    ; too late: hold prev, redo
                                        ;   the whole transition next nmi
.ident(.sprintf("@fw%d", k)):
        lda     OT6_SHADOW+14*k
        sta     OT6_SHADOW+14*k+2       ; prev = cur
        beq     .ident(.sprintf("@fs%d", k))
        lda     $01,s                   ; a mark live or shown anywhere?
        bne     .ident(.sprintf("@fm%d", k))
        lda     OT6_SHADOW+14*k
.ident(.sprintf("@flushaddr%d", k)):    ; (mutant_rom.py's seam: line k's
                                        ;   lead-cell address)
        dec     a                       ; no: the address of the lead cell
        sta     z:OT6_DP_VMADD
.ident(.sprintf("@fq%d", k)):
        lda     OT6_WIDE+OT6_WIDE_STRIDE*k      ; more than four weaknesses
        bne     .ident(.sprintf("@fx%d", k))    ;   (#572)?
        lda     $03,s                   ; the veil
        bne     .ident(.sprintf("@fv%d", k))
        lda     OT6_HUDLEAD+2*k         ; the lead cell (an anchor is never in
        sta     z:OT6_DP_VMDATA         ;   column 0: Ot6HudPlace @anchorfit)
        lda     OT6_SHADOW+14*k+4
        sta     z:OT6_DP_VMDATA
        lda     OT6_SHADOW+14*k+6
        sta     z:OT6_DP_VMDATA
        lda     OT6_SHADOW+14*k+8
        sta     z:OT6_DP_VMDATA
        lda     OT6_SHADOW+14*k+10
        sta     z:OT6_DP_VMDATA
        lda     OT6_SHADOW+14*k+12
        sta     z:OT6_DP_VMDATA
        bra     .ident(.sprintf("@fs%d", k))
.ident(.sprintf("@fx%d", k)):           ; a wide line, whole, by dma (the
        sta     f:hDMA7::SIZE           ;   channel is set up before the
        sta     OT6_WPREV+2*k           ;   lines): what six cells cost by hand
        lda     $03,s                   ; the veil
        bne     :+
        lda     #.loword(OT6_WIDECELLS+OT6_WIDE_STRIDE*k)
        bra     :++
:       lda     #.loword(Ot6HudFill)    ; veiled: vanilla's fill, as below
:       sta     f:hDMA7::ADDR
        lda     #BIT_7                  ; (a16: hHDMAEN takes 0, which it
        sta     f:hMDMAEN               ;   holds until _c103fb, later in
        bra     .ident(.sprintf("@fs%d", k))    ;   this nmi)
.ident(.sprintf("@fm%d", k)):
        ldx     #14*k                   ; the mark cell (#546) and the
        ldy     #2*k                    ;   address of the lead cell
        jsr     @marks
        bra     .ident(.sprintf("@fq%d", k))
.ident(.sprintf("@fv%d", k)):
        lda     #$01ee                  ; veiled: vanilla's junk fill, so an
        sta     z:OT6_DP_VMDATA         ;   entry's scroll wave sweeps a map
        sta     z:OT6_DP_VMDATA         ;   word-identical to vanilla's
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
.ident(.sprintf("@fs%d", k)):
.endmacro

; the backgrounds with clouds where the lines stand (gfx/battle_bg.inc): CLOUDS,
; AIRSHIP_CENTER, AIRSHIP_WOR, AIRSHIP_WOB
Ot6CloudBgTbl:
        .byte   $07,$25,$29,$30

; a veiled wide line's cells (#572)
Ot6HudFill:
        .repeat OT6_LINE_MAX/2
        .word   $01ee
        .endrepeat

; the flush's line loop addresses the vram ports as direct page (d = $2100)
OT6_DP_VMADD    = .lobyte(hVMADDL)
OT6_DP_VMDATA   = .lobyte(hVMDATAL)
.assert hVMADDL = $2100 + OT6_DP_VMADD, error, "vmadd is a $21xx port"
.assert hVMDATAL = $2100 + OT6_DP_VMDATA, error, "vmdata is a $21xx port"

.proc Ot6BgHudFlush_ext
        .a8
        .i16
        php
        longi
        shorta0
        jsr     Ot6NameBoxScroll        ; #570: the name box's own scroll,
                                        ;   before _c103fb picks the table
        phx
        phy
        phb
        clr_a
        pha
        plb                     ; db = 0 for hardware registers
        lda     #$80
        sta     hVMAINC         ; word writes for the stages and the lines
        ; a battle dialogue clobbered our font cells? re-lay them one
        ; ~128-byte slice per nmi (OT6_FONTDIRTY counts stages left).
        ; the full 768-byte re-lay is ~46 scanlines of PIO, more than
        ; a whole vblank, so a single-shot re-lay would tear the frame it
        ; ran on. staging self-heals over 6 frames and each slice is gated
        ; on the live v counter: only start one with >= 14 lines of vblank
        ; left (slice ~9 + flush ~3 + hdma/inidisp tail ~2), else retry
        ; next nmi.
        lda     f:$7e0000+OT6_FONTDIRTY
        beq     @nofont
        lda     hSLHV           ; software-latch the h/v counters
        lda     hSTAT78         ; reset the opvct read flip-flop
        lda     hOPVCT          ; v low byte
        xba                     ; stash it in b
        lda     hOPVCT          ; v bit 8 (in bit 0)
        lsr                     ; -> carry
        xba                     ; a = v low byte (xba preserves carry)
        bcs     @nofont         ; v >= 256: 6 lines left, too late
        cmp     #$e1            ; v < 225: not vblank (defensive)
        bcc     @nofont
        cmp     #$f9            ; v > 248: too late to start a slice
        bcs     @nofont
        lda     f:$7e0000+OT6_FONTDIRTY
        dec     a
        sta     f:$7e0000+OT6_FONTDIRTY
        beq     @s0             ; a = stage 3..0, most visible first
        cmp     #$01
        beq     @s1
        cmp     #$02
        beq     @s2
        jsr     Ot6LoadElemIcons        ; 3: menu element icons
        bra     @nofont
@s2:    jsr     Ot6LoadPlateGlyphs      ; 2: the icons over clouds, the signs
        bra     @nofont
@s1:    jsr     Ot6LoadBgGlyphsA        ; 1: hud shield glyphs
        bra     @nofont
@s0:    jsr     Ot6LoadBgGlyphsB        ; 0: hud pip/boost glyphs
@nofont:
        ; a monster slot's shield count changed (#292): upload the tile for
        ; its new count into the slot's cell.  change-only (zero words on a
        ; quiet frame), one slot per nmi, and gated like the one-shot line
        ; transitions below, since a dropped tile write has no next-frame
        ; rewrite: OT6_SHPEND keeps the bit until an admitted nmi lands it.
        ;
        ; never while a battle dialog window is up (w7e64d5) or a font
        ; re-lay is in flight (OT6_FONTDIRTY), the same two conditions that
        ; veil the hud lines below: the dialog uses the whole $5800-$5fff
        ; font page as its text canvas, cells $65-$6b included, so a tile
        ; written then lands in the dialog box (review of #292, Whelk: a
        ; synthetic upload mid-dialog drew a shield in the empty box).  the
        ; bit stays pending, and the close's re-lay (slice A re-uploads
        ; every slot from OT6_SHHAVE) runs first, so the upload lands after.
@shpend:                        ; (mutant_rom.py's seam: the pending load)
        lda     f:$7e0000+OT6_SHPEND
        beq     @noslot
        lda     f:$7e0000+$64d5 ; dialog window open?
        bne     @noslot
        lda     f:$7e0000+OT6_FONTDIRTY ; font re-lay in flight?
        bne     @noslot
        jsr     @late
        bcs     @noslot         ; too late: the bit stays, next nmi
        lda     f:$7e0000+OT6_SHPEND
        ldy     #$0000
@find:  lsr                     ; lowest pending slot
        bcs     @got
        iny
        bra     @find
@got:   tyx
        lda     f:Ot6ShieldBitTbl,x
        eor     #$ff
        and     f:$7e0000+OT6_SHPEND    ; the main loop cannot run inside
        sta     f:$7e0000+OT6_SHPEND    ;   this read-modify-write
        lda     f:$7e0000+OT6_SHWANT,x
        beq     @noslot         ; defensive: the builder never asks for 0
        sta     f:$7e0000+OT6_SHHAVE,x
        jsr     Ot6UploadSlotTile
@noslot:
        ; two write disciplines below, on purpose.
        ; steady-state cell writes (prev == cur) are not v-gated: a write
        ; spilled past vblank is dropped by the PPU, and the rewrite-
        ; every-nmi design heals it next frame.  rewriting every nmi is
        ; already required because the animation-bg restore junk-fills
        ; the area every other frame during monster actions (see the
        ; call-site comment, btlgfx_main @0c17). one-shot transitions
        ; (prev != cur: a line moved, enabled at a new address after a
        ; move, or disabled) have no next-frame rewrite to heal them, and
        ; a dropped blank-at-prev would leave stale glyphs, so they
        ; are admission-gated on the live v counter and deferred when
        ; late: prev only advances after the blank ran inside an
        ; admitted window, so the whole transition redoes next nmi
        ; until it lands. within the window a drop is impossible by
        ; arithmetic: admission ends at v=248, the worst burst (all six
        ; lines + pip transitioning at once) is ~82 words ~ 10.3 scanlines
        ; at the measured PIO rate (~8 words/scanline, the font-slice
        ; numbers above), ending ~259 < 262 (six-cell lines since #397:
        ; ~70 words, ~257, before). residual risk: a transition
        ; deferred into a veil window leaves old glyphs one extra frame if
        ; the nmi is also late.
        ;
        ; each line is six cells (#397): the lead cell (OT6_HUDLEAD, the
        ; shield gauge's emblem) at the anchor minus one, then the shadow's
        ; five; with more than four weaknesses, up to thirteen (#572).  x walks the shadow lines, y the matching slot offsets.
        ;
        ; the loop's cost is the battle nmi's margin (#571, battle_banner):
        ; vanilla's own transfers before this flush can take 31.7 of
        ; vblank's 37 lines (a character's gfx sent a second time, w7e7bad,
        ; on the frame an animation's bg goes up), and the vanilla tail
        ; after it ~2 more, so a live line is kept to a few loads and stores
        ; (~0.5 lines, from ~1.1).  The loop runs with d = $2100 (the ppu's
        ; vram ports as direct page) and db = $7e (the shadow as absolute),
        ; and the frame-wide tests are made once, before it: the veil (below)
        ; and whether any trap mark is live or still shown (#546: with none,
        ; @mark's walk would only set the lead cell's address, anchor - 1).
        ; The stack in the loop: [1,s] marks live or shown, [3,s] the veil.
        ; clr_a (tdc) and shorta0 are not used inside it: d is not 0.
        phb
        phd
        pea     $2100
        pld                     ; d = $2100: z:OT6_DP_VMADD/_VMDATA
        lda     #$7e
        pha
        plb                     ; db = $7e
        longa
        ; the veil.  an entry/exit animation owns bg3 (OT6_HUDVEIL).
        ;
        ; hud glyph tiles unreliable? veil (hide) the hud rather than drawing
        ; from them.  a battle dialog window (window_mess_open_init, _c142e4,
        ; btlgfx_main.asm:9264) opens by ClearDlgGfxBuf-ing the whole small font
        ; and re-uploading it to $5800 in four TfrDlgTextGfx passes: a full
        ; $5800-$5fff blank plus message glyphs, which zeroes the borrowed glyph
        ; cells ($64-$79, $eb-$fd: all blank in SmallFontGfx).  the vanilla
        ; staged restore (Ot6FontRestoreMark, hooking _c143b9) fires on the
        ; dialog close only, and the window keeps re-uploading as it prints,
        ; so the tiles stay blanked from open until the close re-lay
        ; finishes, or for the whole fight if the script never issues a
        ; close.  so while a dialog window is up (w7e64d5, the open latch:
        ; _c14312 sets it, _c143cc/BattleEvent Cmd_10 re-lay then clear it)
        ; or a re-lay is mid-flight (OT6_FONTDIRTY, the close's staged
        ; restore), hold the veil: the hud is hidden (vanilla's $01ee fill,
        ; as for an entry/exit anim) rather than junk, and repaints once the
        ; tiles are whole again.  the dialog draws in $80+ letter cells,
        ; disjoint from ours.
        ;
        ; battlefield bg3 in 16x16 tile mode?  an animation owns the layer, so
        ; veil.  the animation inits flip the battlefield's $2105 shadow
        ; ($896f) to 16x16 bg3 tiles for an effect's run (InitAnimType's
        ; bg1-target and bg1-gfx paths, btlgfx_main.asm:26304/:26348,
        ; `ora #$40`/`ora #$50`, and the circle/mask init families
        ; :47410 `ora #$48`, :48362 `and #$f7 / ora #$40`) because the
        ; effect uses bg3 as its own canvas/color-math mask.  vanilla clears
        ; the field map first (ClearBG3TileBuf/TfrBG3Tiles) and can assume
        ; nothing of its own shows: its $01ee fill is priority-clear,
        ; underneath the opaque battle bg in every mode.  the hud cells are
        ; priority-set ($21xx), and in 16x16 mode a map cell renders at
        ; doubled size and position, pulling three neighbour tiles (char n
        ; draws n, n+1, n+$10, n+$11), so any live line inside the
        ; effect's scroll window would paint doubled break-icon blocks
        ; flanked by neighbour-tile bars over and around the monsters.
        ; while the bit is up, hold the veil: $01ee is the word vanilla wants
        ; in every cell it did not draw itself, in both tile modes.
        ;
        ; the main loop flips $896f in the middle of a frame, and hdma #3
        ; loads $2105 from it at the field's line 0 and again at line 100: a
        ; flip above line 100 put the rest of that frame in 16x16 tiles with
        ; the lines still in the map (the Tentacles: the second body's line
        ; doubled out to x=224 on the last field row for a frame).  so the
        ; field's two loads read a copy taken here, OT6_BGMODE: a frame is
        ; shown in the tile mode its veil was chosen for.
@bgmode:                                ; (mutant_rom.py's seam)
        lda     $8971
        sta     OT6_BGMODE+2
@flushveil:                             ; (mutant_rom.py's seam: the
        lda     $896f                   ;   16x16 test's mask, +7)
        sta     OT6_BGMODE
        and     #$0040                  ; battlefield $2105 shadow: bg3
                                        ;   tile size 16x16?
        ora     OT6_HUDVEIL             ; an entry/exit veil (low byte)
        ora     $64d5                   ; dialog window open?
        ora     OT6_FONTDIRTY           ; font re-lay in flight?
        ; the field's bg3 scrolled (#573)?  every line is placed for the
        ; field's resting scroll (0, mod the 256-px map), and hdma #2 feeds
        ; w7e4af5/w7e4af7 to the whole field.  an animation that scrolls bg3
        ; in 8x8 mode (the Cirpius's attack, which flips bg1, not bg3, to
        ; 16x16, so the test above misses it: $896f = $19, h $ff2d, v $ffb4)
        ; carried every line 45 px right and 76 px up, the right edge's
        ; tail wrapped to x=0 and the lower lines into the windows, for the
        ; animation's 105 frames.  so a nonzero low byte in either scroll
        ; veils every line, the same frame the scroll takes effect (the
        ; scroll is written before this nmi, _c105a1, and both land on the
        ; frame after it); the name box's centring leaves w7e4af5 alone
        ; (ot6_namebox.asm), so a name box never veils.
@flushscroll:                           ; (mutant_rom.py's seam: the two
        ora     $4af5                   ;   scroll loads, +0 and +3)
        ora     $4af7
        and     #$00ff                  ;   (the four are bytes)
        ; under a veil the fill is written once, not on every nmi (#572): the
        ; nmi holds the screen in forced blank (_c10a16), so the write always
        ; lands, and from then on only vanilla writes those cells, the fill or
        ; its own effect.  An effect's frames are the nmi's longest (vanilla's
        ; transfers can end at line 257), and six veiled lines rewritten then
        ; put the INIDISP and hdma writes after this flush past vblank (v0.57,
        ; six Vectaurs: 10 of 1800 frames, up to line 1).  A line that moves or
        ; ends meanwhile is set right when the veil lifts (prev is kept).
        pha                             ; [1,s] the veil
        jsr     Ot6RasterVeil           ; #590: the lines by scanline instead
        lda     $01,s
        beq     @unveil
        lda     OT6_VEILED
@veilonce:                              ; (mutant_rom.py's seam: +0 the beq)
        beq     @veil1
        pla
        jmp     @noline
@unveil:
        stz     OT6_VEILED
        bra     :+
@veil1: inc     OT6_VEILED
:       ; #572: a wide line in this battle?  dma channel 7, the nmi's own, is
        ; set up once for all of them: words to $2118, from the lines' bank,
        ; or the fill's under a veil
        lda     OT6_WIDEANY
        beq     @nodma
        lda     #(<hVMDATAL << 8) | $01
        sta     f:hDMA7::CTRL           ; and HREG
        lda     $01,s
        beq     :+
        lda     #^Ot6HudFill
        bra     :++
:       lda     #$007e
:       sta     f:hDMA7::ADDR_B         ; (and SIZE's low byte, which each
@nodma:                                 ;   line sets)
        ; any mark live (OT6_MARKCELL, 6 bytes) or shown (OT6_MARKSHOWN,
        ; the byte after them): four words cover the seven bytes
        lda     OT6_MARKCELL
        ora     OT6_MARKCELL+2
        ora     OT6_MARKCELL+4
        ora     OT6_MARKCELL+5
        pha                             ; [1,s] marks, [3,s] the veil
        ot6_flush_line 0        ; the six monster lines, unrolled: no
        ot6_flush_line 1        ;   index arithmetic, and a line never
        ot6_flush_line 2        ;   drawn costs one test
        ot6_flush_line 3
        ot6_flush_line 4
        ot6_flush_line 5
        pla                     ; the marks
        pla                     ; the veil
@noline:
        pld                     ; d = 0
        plb                     ; db = 0
        shorta0
@pipline:
        ; the boost cells (#540): one name row's pip cell a frame, in the
        ; party-window menu map: the lowest row Ot6PipStage marked dirty,
        ; else the next in turn, so a cell changes on the frame after its
        ; face does and a write the ppu dropped is made again within four
        ; frames (the old live cell's steady rewrite, which needed no
        ; lateness gate either; a late nmi skips the row, below).  the
        ; party list stands in three maps, $100 words apart, and the scroll
        ; picks one: $7800, $7900 with the command window, and $7a00, the
        ; list an ally is chosen from (Magic, Item and the others' target
        ; window) and the one beside Row and Def.  each row is painted in
        ; all three, so they always agree.  a row with no character (word 0,
        ; which every row is until the party window is drawn) is left alone.
        ; while an attack plays with the lines' rows cut out of it (#590), only a
        ; row that changed: the rewrite in turn waits, for the time it takes
        lda     f:$7e0000+OT6_RT_ON
        beq     @prt
        lda     f:$7e0000+OT6_PIPDIRTY
        jeq     @prtidle        ; (Short's own cell, below, still has a turn)
@prt:
        ; late (v past 255, #571)?  then no row this nmi: the dirty bit and
        ; the turn stay, so the row is painted on the next one, and the
        ; vanilla tail after this flush (~2 lines) still ends inside vblank
        lda     hSLHV           ; software-latch the h/v counters (db = 0)
        lda     hSTAT78         ; reset the opvct read flip-flop
        lda     hOPVCT          ; v low byte (unused)
        lda     hOPVCT          ; v bit 8 (in bit 0)
        lsr
        bcs     @pdone
        lda     f:$7e0000+OT6_PIPDIRTY
        beq     @prr
        ldx     #$0000          ; the row's word index
@pbit:  lsr
        bcs     :+
        inx
        inx
        bra     @pbit
:       lda     f:Ot6CharBitTbl,x       ; the row's bit, which is set: gone
        eor     f:$7e0000+OT6_PIPDIRTY
        sta     f:$7e0000+OT6_PIPDIRTY
        longa
@prow:  lda     f:$7e0000+OT6_PIPROWW,x
        beq     @pdone          ; no character on this row
        tay                     ; y = the pip word
        lda     f:Ot6PipRowAddr,x
        sta     f:$7e0000+OT6_PIPPREV   ; the cell painted last (H.livePipCell
                                        ;   reads it, the old live cell's word)
        ; #563: the cell before it, the name's sixth, as the name buffer
        ; holds it: a rune's sign (Ot6RuneSignStage) or the name's own cell.
        ; the sign, then the pip (the port steps on), in each of the maps
        dec     a
        sta     hVMADDL
        lda     f:Ot6SignOffTbl,x
        tax
        lda     f:$7e0000+OT6_SIGN_CELL,x
        tax                     ; x = the sign word
        stx     hVMDATAL        ; the sign
        sty     hVMDATAL        ; the pip
        ; $7900's (the cell's low bits, $34 to $33, by PIPLIVE's value; the map
        ; by PIPMAP: in Short it is the first again, #592, Ot6ShortStage)
        lda     f:$7e0000+OT6_PIPPREV
        eor     f:$7e0000+OT6_PIPLIVE
        sta     hVMADDL
        stx     hVMDATAL
        sty     hVMDATAL
        ora     #$0300          ; $7a00's, from either
@pipthird:                      ; (mutant_rom.py's seam: +1 the map)
        and     #$feff
        sta     hVMADDL
        stx     hVMDATAL
        sty     hVMDATAL
@pdone: shorta0
        ; #590: a job on the lines' other map, with vblank to spare
        lda     f:$7e0000+OT6_RT_COPY
        beq     @out
        jsr     @late
        bcs     @out
        jsr     Ot6RasterCopy
@out:
@highzero:                      ; (mutant_rom.py's seam)
        clr_a                   ; b = 0: @late leaves the counter's open bus in
                                ;   it, and _c102fa, next, counts y up from
                                ;   b:a to exactly 5
        plb
        ply
        plx
        plp
        rtl
        ; no row changed: the next in turn.  in Short, with a command window up,
        ; every other time the points in that window instead (#592): one cell,
        ; less than a row takes
@prr:   lda     f:$7e0000+OT6_SHORTROW
        beq     :+
        lda     f:$7e0000+OT6_RT_ON
        bne     @pshort         ; (an attack's raster: only that cell)
        lda     f:$7e0000+OT6_PIPRR
        eor     #$80
        sta     f:$7e0000+OT6_PIPRR
        bmi     @pshort
:       lda     f:$7e0000+OT6_PIPRR
        inc     a
        and     #$03
        sta     f:$7e0000+OT6_PIPRR
        asl
        tax                     ; (b is 0)
        longa
        jmp     @prow
@prtidle:
        lda     f:$7e0000+OT6_SHORTROW
        jne     @prt
@pdone1:
        jmp     @pdone
@pshort:
        lda     f:$7e0000+OT6_SHORTROW
        bmi     @pbox
        tax                     ; the row's word index + 1
        longa
        lda     f:$7e0000+OT6_PIPROWW-1,x
        beq     @pdone1         ; (its row is under Def.'s box)
        tax
        lda     #OT6_SHORT_CELL
        sta     hVMADDL
        stx     hVMDATAL
        bra     @pdone1
        .a8
@pbox:  and     #$7f            ; Row's box: the face, in the ally list's map
        clc
        adc     #$60
        longa
        and     #$00ff
        ora     #$2100
        tax
@pboxcell:                      ; (mutant_rom.py's seam: +1 the cell)
        lda     #OT6_SHORT_CELL + $0100
        sta     hVMADDL
        stx     hVMDATAL
        bra     @pdone1
        .a8
; local: the trap's mark cell (#546), two before the anchor.  a16 in, a =
; the line's anchor (cur), x = the shadow line base, y = the slot offset.
; A slot whose OT6_MARKCELL holds a mark has the mark's word written at
; anchor - 2 (vanilla's fill under a veil) every nmi, like the line's other
; cells, and its OT6_MARKSHOWN bit set.  A free slot writes nothing there,
; so a neighbour's line that reaches the cell keeps it, except once after a
; mark ends: that blank is a one-shot, gated like the line moves and retried
; when late.  A line anchored in column 0 or 1 has no mark cell (it would
; wrap into the row above).  Out: the vram address is the lead cell's
; (anchor - 1), a16.  Preserves x/y; clobbers a.
@mark:  .a16
        .i16
        pha                     ; [$01,s] cur
        and     #$001f
        cmp     #$0002
        bcc     @mnone          ; column 0 or 1
        shorta0
        phx                     ; [$01,s] the shadow base, [$03,s] cur
        tya
        lsr                     ; the slot (b = 0)
        tax
        lda     f:$7e0000+OT6_MARKCELL,x
        bne     @mhas
        lda     f:Ot6HitBitTbl,x
        and     f:$7e0000+OT6_MARKSHOWN
        beq     @mnone8         ; free, and nothing shown: nothing to write
        jsr     @late           ; a mark that ended: blank its cell once
        bcs     @mnone8         ; late: the bit stays, next nmi
        lda     f:Ot6HitBitTbl,x
        eor     #$ff
        and     f:$7e0000+OT6_MARKSHOWN
        sta     f:$7e0000+OT6_MARKSHOWN
        bra     @mfill
@mhas:  pha                     ; the mark
        lda     f:Ot6HitBitTbl,x
        ora     f:$7e0000+OT6_MARKSHOWN
        sta     f:$7e0000+OT6_MARKSHOWN
        pla
        asl                     ; word index (b = 0)
        tax
        lda     f:$7e0000+OT6_HUDVEIL   ; the veils the line below takes:
        ora     f:$7e0000+$64d5         ;   an entry/exit, a dialog window,
        ora     f:$7e0000+OT6_FONTDIRTY ;   a font re-lay
        bne     @mfill
        lda     f:$7e0000+$896f
        and     #$40            ;   or bg3 in 16x16 tile mode
        bne     @mfill
        longa
        lda     f:Ot6MarkWordTbl,x
        bra     @mput
@mfill: longa
        lda     #$01ee          ; vanilla's fill
@mput:  plx                     ; the shadow base
        pha                     ; [$01,s] the word, [$03,s] cur
        lda     $03,s
        dec     a
        dec     a
        sta     hVMADDL
        pla
        sta     hVMDATAL        ; the address steps on to the lead cell
        pla                     ; (cur)
        rts
@mnone8:
        plx
        longa
@mnone: pla                     ; cur
        dec     a               ; the lead cell
        sta     hVMADDL
        rts
; local: enough vblank left for a one-shot transition write? (a8, db=0;
; clobbers a; carry set = too late, defer.) constants mirror the font
; slice gate above: v must be in [225,248]; past 248 the worst-case
; transition burst (~9 scanlines at the measured PIO rate, see the
; @nofont comment) could run into active display, where the PPU drops
; VRAM writes and a one-shot has no next-frame rewrite to heal it.
        .a8                     ; (@mark above leaves the assembler a16)
@late:  lda     f:hSLHV         ; software-latch the h/v counters (long:
        lda     f:hSTAT78       ;   the line loop calls it with d = $2100,
        lda     f:hOPVCT        ;   db = $7e); reset the flip-flop, v low
        xba
        lda     f:hOPVCT        ; v bit 8 (in bit 0)
        lsr                     ; -> carry
        xba                     ; a = v low byte (xba preserves carry)
        bcs     @l1             ; v >= 256: too late (carry already set)
        cmp     #$e1
        bcc     @l0             ; v < 225: not vblank (defensive), so defer
        cmp     #$f9            ; carry = (v >= 249) = too late
        rts
@l0:    sec
@l1:    rts
; local: a line's one-shot transition (a move, or a disable): blank the cells
; it held, gated on the live v counter.  a16, d = $2100, db = $7e, x = the
; shadow line base, y = the slot offset.  Out: carry set = too late, nothing
; written (the caller holds prev, so the whole transition is redone next nmi).
; Clobbers a, x.
@trans: sep     #$20
        .a8
        jsr     @late                   ; (long-addressed: any d and db)
        rep     #$20                    ; (carry kept)
        .a16
        bcs     @tdone
        lda     OT6_SHADOW+2,x          ; the mark cell (#546), two before the
        and     #$001f                  ;   anchor, unless the old line sat in
        cmp     #$0002                  ;   column 0 or 1, where it had none
        lda     OT6_SHADOW+2,x          ;   (@mark's edge rule): the blank
        dec     a                       ;   must not reach the row above
        bcc     @nomark
        dec     a
        sta     z:OT6_DP_VMADD
        lda     #$01ee
        sta     z:OT6_DP_VMDATA
        bra     @blank6
@nomark:
        sta     z:OT6_DP_VMADD          ; blank the old cells
        ; the blank word is vanilla's $01ee junk fill rather than $21ff.
        ; cells a line abandons (a move or a disable) are rewritten once,
        ; here, and then belong to nobody: no next-nmi repaint heals them, so
        ; whatever word this writes sits in the field map until vanilla's next
        ; ClearBG3TileBuf.  $21ff (priority-set char $1ff) is invisible
        ; in 8x8 (the char is a blank cell in the $5800 font page), but under
        ; an animation's bg3-16x16 window a 16x16 map cell renders char n
        ; plus n+1/n+$10/n+$11, so $1ff pulls tiles $200/$20f/$210, past the
        ; font page and into the animation-gfx region, at top priority: a
        ; monster-entrance slide that walks hud lines sideways through that
        ; window would render a band of white junk over the entering
        ; monsters.  $01ee is the word vanilla holds in every field cell it
        ; did not draw itself, priority-clear, and safe in both tile modes
        ; (its 16x16 neighbors $1ef/$1fe/$1ff are priority-clear with it,
        ; under the battle bg).  It is the same word the veil below writes
        ; over live cells and the entry wipes sweep.  an abandoned cell is
        ; now word-identical to a cell this code never touched.
        lda     #$01ee
@blank6:
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        sta     z:OT6_DP_VMDATA
        lda     OT6_WPREV,y             ; #572: a wide line's other cells
@widetail:                              ; (mutant_rom.py's seam: +0 the beq)
        beq     @tblank
        lsr
        sec
        sbc     #OT6_LINE_MIN/2
        tax
        lda     #$01ee
:       sta     z:OT6_DP_VMDATA
        dex
        bne     :-
        txa
        sta     OT6_WPREV,y             ; nothing of it is left in the map
@tblank:
        clc
@tdone: rts
; local: a line's mark cell, with marks in play: @mark's walk, in the flush's
; own d = 0, db = 0 (it predates the loop's direct page).  a16, d = $2100,
; db = $7e, x = the shadow line base, y = the slot offset.  Out: vmadd is the
; lead cell's, d and db as they came.  Clobbers a.
@marks: phb
        phd
        pea     $0000
        pld
        sep     #$20
        .a8
        lda     #$00
        pha
        plb
        rep     #$20
        .a16
        lda     f:$7e0000+OT6_SHADOW,x
        jsr     @mark
        pld
        plb
        rts
.endproc

; [ l/r boost input ]

; runs every main-loop frame from the hud builder (db=$7e, a8/i16).
; while a battle menu is open and the actor's action is still being
; composed, R raises the active character's pending boost (cap 3, and
; never past their bp) and L lowers it.  Display is not here: the live
; cell painter (Ot6PipStage -> the flush's one-cell pseudo-line) points
; that cell at the active character while composing and at the character
; who just charged for a few frames after, showing the full bank either
; way, so the visible drop is Ot6ActionEnd's charge frame. window_open
; still re-stages every row on the next open (Ot6PipGlyph_ext, same bp
; reading).
;
; "still being composed" is $32cc,y = $ff, the actor's pending-action
; command-list pointer (battle_main.asm:254 sets it to $ff when nothing
; is pending; CreateNormalAction:@4ecb tests it the same way): $ff holds
; through command select, the ability list and target select, then goes
; live the instant the target is confirmed.
;
; during target select the spend is fully effective and stays legal for
; an action picked off the command window (Fight...): Ot6QueueFold reads
; pending from CreateAction, which runs after target select.  an action
; picked from a list keeps the boost the list showed there (#555, below).
; after the confirm, CreateAction has already frozen the tier,
; but Ot6ActionEnd still charges whatever pending reads at action end, so
; a spend there would be charged and buy nothing -- Ot6Boost gates input
; on Ot6CommittedSlot for exactly that reason.  Refusing silently rather
; than buzzing: the menu lingers open for a few frames after every
; confirm, so a buzz here would fire on ordinary play and teach the
; player that a legal boost had been rejected.
;
; L and R held together run (escape_set, btlgfx), and a run moves no point.
; No press waits to find out which it is: each acts on its own read, also with
; the other button down, so a roll from one to the other, or taps of one with
; the other kept down, move what they say.  When both have stayed down
; OT6_RUN_FRAMES frames the pair was a run, and the points go back to what
; they were before it: before the first press when the second joined it
; within OT6_RUN_JOIN frames, else before the second (a first press that
; stood alone longer was made for its own sake).  Both landing on one read, or
; both held as a window opens, move nothing.
;
; The two times, from typing (Dhakal et al., "Observations on Typing from 136
; Million Keystrokes", CHI 2018): rolled keys overlap by 30 ms on average and
; 100 at most (6 frames), and a press lasts 80-150 ms (9 frames), the longest
; overlap of a tap under a button kept down.  15 frames, a quarter second, is
; past both.  Fast typists' two hands strike 109 ms apart (SD 18); 8 frames,
; 133 ms, takes two presses meant as one for a pair.
; Who pressed what is found in the nmi, each frame (Ot6LrFrames), as the Control
; Pad's presses are taken (UpdateMenuState): the loop comes round every 9 to 18
; frames while the battle is busy, and a tap between two of its passes was lost.
; The points are moved here, on the loop, whose pricing and spell-list code an
; nmi must not enter; the presses wait in OT6_LRQ, in order.
OT6_RUN_FRAMES = 15
OT6_RUN_JOIN   = 8

.proc Ot6Boost
        .a8
        .i16
@next:  lda     OT6_LRTAIL
        cmp     OT6_LRHEAD
        bne     :+
        rts                     ; nothing pressed
:       longa
        and     #$0007
        tax
        shorta0
        lda     OT6_LRQ,x
        inc     OT6_LRTAIL      ; (read first: the nmi may fill the cell now)
        sta     OT6_LRNOW
        pha                     ; [$01,s] the press
        and     #$0c
        cmp     #OT6_LR_RUN
        beq     @run
        lda     $01,s
        jsr     @slot           ; y = whose window it was made in
@lrlate:                        ; (mutant_rom.py's seam: the branch)
        bcs     @late
        lda     $01,s
        and     #$0c
        cmp     #OT6_LR_NEAR
        bne     @here
        tya                     ; the second of one gesture: back to before
        cmp     OT6_LRWHO       ;   the first, if that was the same
        bne     @here           ;   character's and nothing has moved the
        lda     OT6_BOOST_REVEALED,y    ;   points between them
        cmp     OT6_LRLEFT
        beq     @press
@here:  lda     OT6_BOOST_REVEALED,y
        sta     OT6_LRBACK
@press: tya
        sta     OT6_LRWHO
        pla
        phy
        jsr     @act
        ply
        lda     OT6_BOOST_REVEALED,y
        sta     OT6_LRLEFT
        bra     @next
; the action is committed (the tier is frozen: a point would be charged and buy
; nothing) or the turn is gone: the press is too
@late:  pla
        lda     #$ff
        sta     OT6_LRWHO       ; nor does a run go back to what was before it
        bra     @next
; the pair has been down long enough to be a run.  The points are its
; character's, whoever's window is up now, unless something else has moved them
@run:   pla
        lda     OT6_LRWHO
        bmi     @next
        lsr
        jsr     @slot
        bcs     @next
        lda     OT6_BOOST_REVEALED,y
        cmp     OT6_LRLEFT
        bne     @next
        cmp     OT6_LRBACK
        beq     @next
        jsr     @picked
        bcs     @next
        lda     OT6_LRBACK
        sta     OT6_BOOST_REVEALED,y
        inc     $94             ; cursor click, as L's
        jsr     @refold
        jmp     @next
; A's low bits, a slot -> y, its entity offset; carry set: no longer waiting for
; a command ($4001, the menu queue; Ot6CommittedSlot)
@slot:  and     #$03
        longa
        and     #$00ff
        tay
        asl
        pha
        shorta0
        lda     $4001,y
        cmp     #$ff
        beq     :+              ; (carry set)
        tya
        jsr     Ot6CommittedSlot
:       ply
        rts
; carry set: y's window has had a row picked from its list (Ot6RowPicked).
; The boost is the one the list showed as the row was picked (#555), so a press
; still waiting then moves nothing.  Keeps A.
@picked:
        pha
        tya
        lsr
        eor     $62ca
        and     #$03
        bne     @open
        jsr     Ot6RowPicked
        bcc     @open
        pla
@lrpick:                        ; (mutant_rom.py's seam: the carry)
        sec
        rts
@open:  pla
        clc
        rts
; Z clear: the press is priced by no row: no list was up as it was made, or
; another character's window is up now
@theirs:
        lda     OT6_LRNOW
@lrcmd:                         ; (mutant_rom.py's seam: the branch)
        bmi     @bare
        tya
        lsr
        eor     $62ca
        and     #$03
@bare:  rts
@act:
        bit     #$10            ; R: boost up
        beq     @tryl
        lda     OT6_NOFOE       ; the fight is over: nothing to raise for
@overdeny:                      ; (mutant_rom.py's seam: the bmi)
        bmi     @deny
        jsr     @theirs
        bne     :+              ; another's window is up: no row of his
        jsl     Ot6RowNoBoost   ; #463: not on a row the boost buys nothing
        bcs     @deny           ;   on (Filch, Bestow, a status cure...)
:
        lda     OT6_BOOST_REVEALED,y
        inc     a
        cmp     #$04            ; spend at most 3
        bcs     @deny
        jsr     Ot6BoostRoom    ; and never past the bank, plus a Portrait
        bcc     @deny           ;   gift held (#538)
        pha
        jsr     @theirs
        beq     :+
        pla
        bra     @store
:       pla
        jsl     Ot6RaiseUnpaid  ; #555: nor past what the MP pays for the
        bcs     @deny           ;   action under the cursor at that boost
@store: jsr     @picked
        bcs     @show
        sta     OT6_BOOST_REVEALED,y
        inc     $6281           ; ching (spc $2c): boost committed
        bra     @refold
@deny:  inc     $95             ; error buzz: at cap or out of bp
        bra     @show
@tryl:  bit     #$20            ; L: boost down
        beq     @show
        lda     OT6_BOOST_REVEALED,y
        beq     @show
        dec     a
        jsr     @picked
        bcs     @show
        sta     OT6_BOOST_REVEALED,y
        inc     $94             ; cursor click: boost taken back
@refold:
        lda     $3018,y         ; #580: an ally's own R or L shows the boost
        trb     OT6_GIFTLATE    ;   as it stands, a gift still landing or not
        lda     #$80
        sta     OT6_RESTAGE     ; open lists re-fold their names
        ; ...and re-price them.  The folded name was only half the
        ; row: the MP number, the grey and the A-button's refusal all read
        ; spell-list byte 3, which Ot6FoldPrices rewrites off this same
        ; pending value, and the enabled bits are then re-derived from it by
        ; vanilla's own UpdateEnabledMagic, which Ot6FoldPrices hooks into.
        ;
        ; Called directly rather than through vanilla's $3204 bit-7 request:
        ; that request is consumed in AfterAction2, "update targets after
        ; each command", so the list would re-price at the end of the next
        ; action rather than under the player's cursor.  Ot6ActionEnd still
        ; uses the request bit, because there the timing is right: an
        ; action has just ended, so AfterAction2 is next.
        ;
        ; this site is inside Ot6BgHud_ext, and the battle loop's per-frame
        ; budget is close enough to full that ~80 idle cycles cost a whole
        ; extra hardware frame.  UpdateEnabledMagic's 78-row walk is far
        ; more than 80 cycles, but it is a burst on an L/R edge rather than
        ; a per-frame cost, so the worst case is one dropped frame on the
        ; frame the player presses R.
        tya                     ; the boosting character's entity offset
        jsl     Ot6RecheckMagic
@show:  rts                     ; display is Ot6PipStage's job
.endproc

; [ L and R, each frame ]
; jsl from UpdateCtrl (btlgfx), the battle nmi's last work, as soon as the pad is
; read.  Counts the frames each button has been down (OT6_RHELD, OT6_LHELD, to
; 255), and queues each press made while a window takes boosts, once, for
; Ot6Boost: alone, or joining the other button near or far (OT6_RUN_JOIN), and
; the moment a pair has been down OT6_RUN_FRAMES frames.  Both landing on one
; frame queue nothing, nor does a press
;   * with the battle paused or no window open: one still down alone as it opens
;     is the window's, both down are no press;
;   * after the actor's confirm (Ot6CommittedSlot), in a spin under way, or at
;     the target select of a row picked from a list, whose boost is the list's.
; OT6_LRPAIR and OT6_LASTLR (the buttons last seen) are this proc's alone.  The
; presses wait in OT6_LRQ; a ninth would be lost (the loop's longest gap holds
; five of a person's fastest).
; The buttons are the window's own pad's, as every other menu button is: on
; Controller Multiple the other player's R and L move nothing (v0.64 read $0A
; alone, where UpdateCtrl leaves z04, pad 1 | pad 2; vanilla's L+R run still
; reads that).  z06 is the window's pad as UpdateCtrlBattle read it for the
; seat w0201 names, through FF6's button map, which makes Select an R as well
; (w0223's low nibble 6: $0010); z04 is both pads raw.  Their AND is the
; window's pad's own L and R: neither a Select (no pad's raw R) nor the other
; player's R or L (not in z06).  It misses only the window's Select held while
; the other player holds R.
; a8/i16, db=$7e, d=0.  Clobbers a; out a8, B = 0.
OT6_LR_ALONE    = $00
OT6_LR_NEAR     = $04
OT6_LR_FAR      = $08
OT6_LR_RUN      = $0c
OT6_LR_BARE     = $80
.proc Ot6LrFrames
        .a8
        .i16
        lda     $06             ; z06, the window's pad, mapped (mutant_rom.py's
        and     $0a             ;   seam: +1 = $0a, v0.64's both pads)
        and     #$30
        bne     @down
        stz     OT6_RHELD
        stz     OT6_LHELD
        stz     OT6_LASTLR
@lrgone:                        ; (mutant_rom.py's seams: the two stores)
        stz     OT6_LRPAIR      ; neither is down: no first, no pair
        rtl
@down:  pha                     ; the buttons down
        bit     #$10
        bne     :+
        stz     OT6_RHELD
        bra     @l
:       inc     OT6_RHELD
        bne     @l
        dec     OT6_RHELD
@l:     bit     #$20
        bne     :+
        stz     OT6_LHELD
        bra     @open
:       inc     OT6_LHELD
        bne     @open
        dec     OT6_LHELD
@open:  lda     $62ab           ; paused?
@lrpause:                       ; (mutant_rom.py's seam: the branch)
        bne     @shut
        lda     $7bca           ; a window open?
        bne     @seen
@shut:  stz     OT6_LRPAIR
        pla
        cmp     #$30
@lropen:                        ; (mutant_rom.py's seam: the branch)
        bne     :+
        sta     OT6_LASTLR      ; both: no press of the window to come
        rtl
:       and     OT6_LASTLR      ; one let go is seen, one pressed is not yet
        sta     OT6_LASTLR
        rtl
@seen:  lda     $01,s
        cmp     #$30
        beq     @edge
        lda     OT6_LRPAIR
        cmp     #$02
        bne     @edge
@lrone: stz     OT6_LRPAIR      ; one of the pair let go
@edge:  lda     $01,s
        eor     OT6_LASTLR
        and     $01,s
        pha                     ; [$01,s] newly down, [$02,s] down
        lda     $02,s
        sta     OT6_LASTLR
        lda     $01,s
        ora     OT6_LRPAIR
        beq     @done           ; a button held on: nothing to find
        lda     $62ca
        and     #$03
        jsr     Ot6CommittedSlot
        bcs     @none
        lda     $7bc2           ; menu state $08 = the reel spin
        cmp     #$08
        bne     :+
        lda     $7b92           ; reel-1 press latch: the spin has begun
        beq     @takes
@lrreel:                        ; (mutant_rom.py's seam: the store)
        stz     OT6_LRPAIR
        bra     @done
:       jsr     Ot6RowPicked
        bcc     @takes
        ; #555: at the target select of an action picked from a list (a
        ; spell, a lore, a summon, a kit row, a dance, an item), the boost
        ; is the one the list showed when the row was picked: its name, its
        ; price and its grey are drawn there and nowhere else, and the list
        ; stays on screen through the target select unchanged.  So L and R
        ; leave the pending boost alone here.  On a spell that can be spread
        ; over a group (MANUAL | MULTI_TARGET) they are vanilla's spread
        ; keys, and moving the boost with them cast a tier the list did not
        ; show: Fire 3 picked at 2 points, spread with L, cast Fire 2 for
        ; one (the owner, v0.47).  There they are silent; elsewhere R or L
        ; buzzes, as any refused boost does.  An action picked straight off
        ; the command window (Fight, Capture...) has no list and keeps L/R.
@lrexit:                        ; (mutant_rom.py's seam: the store)
        stz     OT6_LRPAIR
        lda     $01,s
        beq     @done           ; no press
        lda     OT6_MENU_FLAGS  ; the pick's targeting flags
        and     #$21
        cmp     #$21            ; MANUAL | MULTI_TARGET: L/R spread it
        beq     @done
        inc     $95             ; error buzz: the boost is the list's
        bra     @done
@none:
@lrnone:                        ; (and its third)
        stz     OT6_LRPAIR
@done:  pla
        pla
        rtl
@takes: lda     $01,s
        beq     @still
        cmp     #$30
@lrboth:                        ; (mutant_rom.py's seam: the branch)
        beq     @none           ; both on one frame: a run, and no point moves
        lda     $02,s
        cmp     #$30
        beq     @join
        lda     #$01
        sta     OT6_LRPAIR      ; L or R alone: perhaps a pair's first
        lda     #OT6_LR_ALONE
        bra     @queue
@join:  lda     OT6_LRPAIR
        cmp     #$01
        bne     @far
        lda     $01,s
        bit     #$10
        bne     :+
        lda     OT6_RHELD       ; R was first
        sec
        sbc     OT6_LHELD
        bra     @lrjoin
:       lda     OT6_LHELD       ; L was
        sec
        sbc     OT6_RHELD
@lrjoin:                        ; (mutant_rom.py's seam: +1 the time)
        cmp     #OT6_RUN_JOIN+1
        bcs     @far
        lda     #$02
        sta     OT6_LRPAIR
        lda     #OT6_LR_NEAR
        bra     @queue
@far:   lda     #$02
        sta     OT6_LRPAIR
        lda     #OT6_LR_FAR
        bra     @queue
@still: lda     OT6_LRPAIR      ; no press: has a pair become a run?
        cmp     #$02
        bne     @done
@lrtime:                        ; (mutant_rom.py's seam: +1 and +8 the time)
        lda     #OT6_RUN_FRAMES-1
        cmp     OT6_RHELD
        bcs     @done
        lda     #OT6_RUN_FRAMES-1
        cmp     OT6_LHELD
        bcs     @done
        stz     OT6_LRPAIR
        lda     #OT6_LR_RUN
@queue: ora     $01,s
        sta     $01,s
        lda     $62ca
        and     #$03
        ora     $01,s
        sta     $01,s
        jsr     Ot6ListUp
        bcs     :+
        lda     #OT6_LR_BARE    ; made with no list up: R stands whatever the
        ora     $01,s           ;   row under the cursor when it is taken
        sta     $01,s           ; the press, whole
:
        lda     OT6_LRHEAD
        sec
        sbc     OT6_LRTAIL
@lrroom:                        ; (mutant_rom.py's seam: +1 the room)
        cmp     #$08
        bcc     :+
        jmp     @done           ; (full)
:
        phx
        lda     OT6_LRHEAD
        longa
        and     #$0007
        tax
        shorta0
        lda     $03,s
        sta     OT6_LRQ,x
        plx
@lrlatch:                       ; (mutant_rom.py's seam: the count)
        inc     OT6_LRHEAD
        jmp     @done
.endproc

; [ has A picked a row from the open window's list? ]
; From the A to its target's confirm or B.  Every pick that asks for a target
; goes through _c17795, to $38, and $7a83 says where B goes back to ($05, the
; command window: no list).  One aimed at the party (Magic's and Item's; $3f)
; first slides the party's status window in, _c2e348's last line: $01 with $41
; to come, some 17 frames, then $41, which calls _c17795 itself.
; a8, db=$7e.  out: carry set = yes.  Clobbers A.
.proc Ot6RowPicked
        .a8
        lda     $7bc2
        cmp     #$38
        beq     @aim
@lrparty:                       ; (mutant_rom.py's seam: the compare)
        cmp     #$01
        bne     :+
        lda     $7bc3           ; a window moves: the state to come
:       cmp     #$41
        beq     @yes
        cmp     #$3f
        beq     @yes
        clc
@yes:   rts                     ; (a compare that met left the carry set)
@aim:   lda     OT6_MENU_RETURN
        cmp     #$05
        beq     @no
        sec
        rts
@no:    clc
        rts
.endproc

; [ is a list up whose rows price R (Ot6RowNoBoost, Ot6RaiseUnpaid)? ]
; a8, db=$7e.  out: carry set = yes.  Clobbers A.
.proc Ot6ListUp
        .a8
        lda     $7bc2
        cmp     #$0a            ; Item
        beq     @yes
        cmp     #$0e            ; Magic
        beq     @yes
        cmp     #$16            ; Summon
        beq     @yes
        cmp     #$1b            ; Lore
        beq     @yes
        cmp     #$21            ; Dance
        beq     @yes
        cmp     #$2a            ; MagiTek
        beq     @yes
        cmp     #$30            ; the kits
        beq     @yes
        clc
@yes:   rts                     ; (a compare that met left the carry set)
.endproc

; [ is there room for this pending boost? ]  in: A = the pending wanted, y =
; the character.  out: carry set = it is at most the bank plus the gift
; (Ot6BankGift).  a8/i16.  preserves A, X and Y.
.proc Ot6BoostRoom
        .a8
        .i16
        pha
        phx
        tyx
        jsl     Ot6BankGift
        plx
        cmp     $01,s           ; room - wanted: carry set iff room >= wanted
        pla
        rts
.endproc

; ------------------------------------------------------------------------------

; [ is a character slot's action committed? ]
;
; committed = the actor has a live command-list pointer ($32cc != $ff: C2
; holds the action) or the confirmed action still sits in the user-action
; ring ($2bae + 0/8/$10/$18, char slot or $ff; GetPlayerAction's ring,
; battle_main.asm:12643; the C1 confirm freezes the payload but $32cc only
; goes live when C2 drains the ring).  Ot6Boost gates input on this (a spend
; after commit is charged but buys nothing) and Ot6PipStage picks each row's
; glyph with it (a committed bank displays full until the charge lands, so
; the pip drop is the Ot6ActionEnd frame).  a8/i16, db=$7e.
; in: A = character slot (0-3).  out: carry set = committed.  preserves x/y.
.proc Ot6CommittedSlot
        .a8
        .i16
        phx
        pha                     ; slot at $01,s
        asl                     ; slot -> entity offset
        longa
        and     #$00ff
        tax
        shorta0
        lda     $32cc,x
        inc     a               ; $ff (nothing pending) -> 0
        bne     @yes
        lda     $2bae
        cmp     $01,s
        beq     @yes
        lda     $2bb6
        cmp     $01,s
        beq     @yes
        lda     $2bbe
        cmp     $01,s
        beq     @yes
        lda     $2bc6
        cmp     $01,s
        beq     @yes
        pla
        plx
        clc
        rts
@yes:   pla
        plx
        sec
        rts
.endproc

; ------------------------------------------------------------------------------

; [ deliver a deferred pip paint: the cover's point shows ]
;
; Why the paint defers and the bank does not.  Ot6CoverBP banks the True
; Knight's BP at SetCoverTarget's commit: that instruction is the block
; as the engine understands it.  But the engine's decision to retarget
; precedes the damage numeral by many frames, and a pip is meant to move
; when the thing it represents happens: what a player perceives as "the
; block" is the hit landing on the blocker rather than the retarget.
;
; So Ot6CoverBP banks the blocker's slot + 1 into OT6_PIPPEND, Ot6PipFace
; shows his row one pip short while it stands, and this proc clears it, the
; same bank-then-commit shape Ot6RvPend*/Ot6RevealCommit use for weakness
; reveals, driven off the same trigger (Ot6RevealPoll's numeral-counter
; change, ot6_break.asm).
;
; A miss paints too, and lands on the right frame without extra work.  FF6
; draws "Miss" through GfxCmd_0b, and the miss arm branches into the same tail
; that increments the numeral counter (btlgfx_main.asm:24725-24735 -> :24799),
; so the numeral frame for a missed attack is the frame the word "Miss" appears
; over the knight: the earn pays whether or not the blow connects, and this
; way it always has a display.
;
; Two callers, the second a backstop.  GfxCmd_0b returns without touching the
; counter when the numeral value is $ffff ("hide numerals", :24707-24710), and
; some scripts issue no numeral at all, so Ot6ActionEnd calls this at the end
; of every action for the reason it already calls Ot6RevealCommit: a
; pending paint must never outlive the action that banked it.
;
; a8/i16, db=$7e.  clobbers a; preserves x/y.
.proc Ot6PipPending
        .a8
        .i16
        lda     f:$7e0000+OT6_PIPPEND
        beq     @none                   ; 0 = nothing deferred
        lda     #$00                    ; the cover's point shows: Ot6PipFace
        sta     f:$7e0000+OT6_PIPPEND   ;   stops holding it back (stz has
                                        ;   no long mode)
@none:  lda     #$00                    ; and a runic absorb's point shows
        sta     f:$7e0000+OT6_BPDEFER   ;   on the same numeral (#540)
        sta     f:$7e0000+OT6_GIFTLATE  ; and Relm's gift's raise, and the
        sta     f:$7e0000+OT6_PIPLATE+0 ;   points a Filch or a Bestow
        sta     f:$7e0000+OT6_PIPLATE+2 ;   banked (#580)
        sta     f:$7e0000+OT6_PIPLATE+4
        sta     f:$7e0000+OT6_PIPLATE+6
        rts
.endproc

; ------------------------------------------------------------------------------

; [ the boost display: every name row's pip cell, as the rule has it (#540) ]
;
; Each party-window name row has one cell for its character's Boost Points:
; an arrow cluster for a pending boost, else the pips of the bank.  The rule
; (owner, #540): pending points stay visible as arrows until the action that
; spends them begins, and the point a turn earns at its end is not shown
; until that character is active again.  Display only: the bank
; (OT6_BP_CLASS) and the pending boost (OT6_BOOST_REVEALED) move when the
; rules say, and every rule reads them; Ot6PipFace derives the cell:
;   - pending and the action not begun (OT6_BPMARK's low nibble): the arrows;
;   - else the pips of the bank, less the pending once the action has begun
;     (the spend is charged at its end, Ot6ActionEnd), less the regen point
;     not yet shown (OT6_BPMARK's high nibble: set by Ot6ActionEnd's gain,
;     cleared when the character's window opens or its next turn begins), less
;     a cover or absorb point whose blow has not landed yet (OT6_PIPPEND,
;     OT6_BPDEFER: cleared on the damage numeral or the script's end).
; This proc stages the rows into OT6_PIPROWW and marks a row dirty when its
; word changes; the nmi flush writes the dirty rows into both bands of the
; party window.  All four rows are staged on a tick where anything the faces
; are made from has moved since the last staging (#583: OT6_PK's copies of
; the banks and pending boosts, the display's marks, the rows' characters),
; on every tick while a rune's sign or a gift is out or a point has not landed
; yet (#580), and on the tick after;
; else only the pulsing row, if one pulses.  The menu engine's own staging
; of a row (Ot6PipGlyph_ext, at every window open) reads the same face and
; marks the row dirty, so the two never disagree for longer than a frame.
; The active character's arrows pulse while its action is still being
; composed (Ot6CommittedSlot clear), as before.
; a8/i16, db=$7e (Ot6BgHud_ext's context).  clobbers a; preserves x/y.
.proc Ot6PipStage
        .a8
        .i16
        phx                     ; preserved from the top
        phy
        jsr     Ot6BpWindowSeen ; a window open: its earned point shows
        clr_a                   ; b = 0
        lda     $3a77
        bne     @foe
        lda     OT6_SCRIPTBUSY
        beq     :+
        jsr     Ot6FoeComing    ; a script under way brings one (back)?
        bra     @foes
:       jsr     Ot6NoFoeSet     ; no enemy is left standing
        bra     @foes
@foe:   lda     OT6_NOFOE
        lsr
        bcc     @foes
        jsr     Ot6NoFoeClear   ; one stands again
@foes:  lda     OT6_PIPLIVE
        jeq     @out            ; the party window not drawn yet this battle
        lda     $2f2e
        beq     :+              ; (Window: neither of these, and no time)
        jsr     Ot6ShortStage   ; Short's command window
        lda     OT6_DEFBOX
        beq     :+
        jsr     Ot6PipDefGone   ; Short's Row or Def. box closed?
:
        ; the pulsing character, + 1: the open window's, with a boost pending
        ldx     #$0000
        lda     $7bca
        beq     @pulse
        lda     $62ca
        and     #$03
        asl
        tax
        lda     OT6_BOOST_REVEALED,x
        beq     :+
        txa                     ; until it has chosen: the window stands for
        lsr                     ;   some ten frames after (v0.60; arrows
        jsr     Ot6CommittedSlot ;  caught yellow stayed so until the colour's
        inc     a               ;   next turn, up to eight frames)
@calmed:                        ; (mutant_rom.py's seam: +0 the bcc)
        bcc     :+
        lda     #$00
:       tax
@pulse: txa                     ; [$01,s] the pulse, + 1, and in bit 3 its
        beq     @none           ;   colour (Ot6PipRowFace: eight frames each)
        lda     $0e
        and     #$08
        pha
        txa
        ora     $01,s
        sta     $01,s
        bra     @keyed
@none:  pha
@keyed:
        ; signs and gifts: their faces hang on more than the copies below
        longa
        lda     OT6_RUNESEEN
        ora     OT6_RUNESEEN+2
        ora     OT6_RUNESEEN+4
        ora     OT6_RUNESEEN+6
        ora     OT6_GIFT
        ora     OT6_GIFTLATE    ; a gift's raise or points not landed (#580)
        ora     OT6_PIPLATE
        ora     OT6_PIPLATE+2
        ora     OT6_PIPLATE+4
        ora     OT6_PIPLATE+6
        and     #$00ff          ; (bytes, each with another beside it)
        beq     :+
        lda     #$0001
:       shorta
        tax                     ; x = this tick's force (b is 0)
        ora     OT6_PK_FORCE    ; or the last tick's: one more after they end
        jne     @all
        lda     $01,s
        eor     OT6_PK_PULSE
        and     #$f7
        bne     @all            ; another's, or none
        longa
        .repeat 4, I
        lda     OT6_BP_CLASS+2*I        ; the bank, and the pending boost
        cmp     OT6_PK+2*I
        bne     @all
        .endrepeat
        lda     OT6_BPMARK              ; and OT6_BPDEFER
        cmp     OT6_PK+8
        bne     @all
        lda     OT6_PIPPEND             ; (and the byte beside it)
        cmp     OT6_PK+10
        bne     @all
        lda     $64d6                   ; the rows' characters
        cmp     OT6_PK+12
        bne     @all
        lda     $64d8
        cmp     OT6_PK+14
        bne     @all
        shorta0
        lda     $01,s
@colour:                                ; (mutant_rom.py's seam: the cmp)
        cmp     OT6_PK_PULSE
        bne     :+
        ; nothing moved, and no colour turns: nearly every tick
        pla
        lda     $7bbb                   ; the buffer on its way to vram?
        bne     @pipnames
        jmp     @out
:       sta     OT6_PK_PULSE
        and     #$07
        dec     a
        ldx     #$0000                  ; the pulsing character's row
:       cmp     $64d6,x
        beq     :+
        inx
        cpx     #$0004
        bcc     :-
        bra     @synced                 ; (no row holds it)
:       txa
        asl
        tax
        lda     OT6_DEFBOX
        bne     @synced         ; (under a box in Short)
        lda     $01,s
        and     #$07
        dec     a
        jsr     Ot6PipRowFace
        bra     @synced
@all:   sep     #$20                    ; (from either width)
        .a8
        txa
        sta     OT6_PK_FORCE
        lda     $01,s
        sta     OT6_PK_PULSE
        longa
        .repeat 4, I
        lda     OT6_BP_CLASS+2*I
        sta     OT6_PK+2*I
        .endrepeat
        lda     OT6_BPMARK
        sta     OT6_PK+8
        lda     OT6_PIPPEND
        sta     OT6_PK+10
        lda     $64d6
        sta     OT6_PK+12
        lda     $64d8
        sta     OT6_PK+14
        shorta0
        ldx     #$0000                  ; menu row * 2
:       lda     OT6_DEFBOX
        bne     :+
        jsr     Ot6PipRow
:       inx
        inx
        cpx     #$0008
        bcc     :--
@synced:
        pla
        ; the names' own buffer first (Ot6PipNames)
@pipnames:                              ; (mutant_rom.py's seam: the jsr)
        jsr     Ot6PipNames
@sync:
        ; the party window's buffered copy of each row's boost cell.
        ; The battle menu's tile map for $7800-$78ff is drawn in WRAM at
        ; w7e5855 (a word a cell, from $7800) and copied whole to vram when a
        ; window redraws (tfr_poi_set, btlgfx_main.asm).  The text engine
        ; staged each row's cell there at the last window open
        ; (Ot6PipGlyph_ext), so a copy after the face moved painted the old
        ; face over the flush's until the round of four rows came back to it:
        ; on wt/v055-order-icons' replay STRAGO's spent boost showed its
        ; arrows for three frames that way (battle_bpdisplay: "arrows held 3
        ; frames after a spent boost began"; the buffer read "r2 src $216D"
        ; with the row staged $2173;
        ; build/attempts/wt/v055-order-icons/repairs/lab_bpd4.log).  So the
        ; staged faces go into the buffer as well, when one may have moved and
        ; on every tick while the buffer is being copied (w7e7bbb).  (A row with
        ; no character, never drawn or blanked, is left to the engine.)
        ; And into the ally list's while it is on its way to vram.  Not while
        ; the buffer holds Short's command window (#592: it is drawn there too,
        ; and sent to $7900 a strip a frame)
        lda     $2f2e
        beq     @names
        lda     OT6_PIPMAP
        lsr                     ; (bit 1 is Short's hold, below)
        bcs     @names
        lda     $7bbf
        cmp     #$78            ; the last map drawn there was the names'?
        beq     @names
        longa
        bra     @sent
@names: longa
        .repeat 4, I
        lda     OT6_PIPROWW+2*I
        beq     :+
        cmp     #$21ff
        beq     :+
        sta     $5855+2*($34+$40*I)     ; Ot6PipRowAddr's cell
:
        .endrepeat
@sent:
        lda     $7bc0
        cmp     #OT6_ALLYBUF
        bne     :+
        lda     $7bbb
        and     #$00ff
        beq     :+
        jsr     Ot6PipAllies
:       shorta0
@out:   lda     OT6_PIPMAP      ; #593: Short's window shown: no name row is
        and     #$02            ;   (Ot6ShortStage), and the flush's turns go
@pipheld:                       ; (mutant_rom.py's seam: +0 the beq)
        beq     :+              ;   to its corner and the rows in turn
        stz     OT6_PIPDIRTY
:       ply
        plx
        rts
.endproc

; [ the staged faces into the names' buffer ]
; w7e5b95 (two lines of seven cells a row), where the text engine stages the
; names.  As a command window closes, opens or is drawn again the engine fills the
; window's buffer, w7e5855, from it (_c14704), and the nmi can send that strip to
; vram before this tick's @sync has put the faces back: the cell was the face of
; the last staging, so some fourteen frames after a boosted command was chosen its
; arrows turned into the old points for two or three frames (9 of 128 choices on
; v0.59).  Kept up to date here, a copy of it is right whenever it is made.
; a8/i16, db = $7e.  clobbers a (b = 0), x and y.
.proc Ot6PipNames
        .a8
        .i16
        longa
        ldx     #$0006                  ; menu row * 2
@row:   lda     f:Ot6SignOffTbl,x
        tay                             ; the row's offset there
        lda     OT6_PIPROWW,x
        beq     @next                   ; (as the buffers below)
        cmp     #$21ff
        beq     @next
        sta     a:OT6_SIGN_CELL+2,y     ; the cell after the name's sixth
@next:  dex
        dex
        bpl     @row
        shorta0
        rts
.endproc

; [ the staged faces into the ally list's buffer ]
; w7e8d13 + 64: the map sent to $7a00, laid out as w7e5855 is.  a16, db = $7e.
; clobbers a.
OT6_ALLYBUF = $8d13 + 64
.proc Ot6PipAllies
        .a16
        .repeat 4, I
        lda     OT6_PIPROWW+2*I
        beq     :+
        sta     OT6_ALLYBUF+2*($34+$40*I)
:
        .endrepeat
        rts
.endproc

; [ Short's Row and Def. boxes ]
; With Config's Cmd. Set on Short, Row and Def. are boxes over the command
; window, the two together in the ally list's map, with the window's right edge
; (and Def.'s) where the name rows' boost cells are.  While one is up the rows'
; words are 0, which every painter takes for "no cell here": the flush, the
; buffers' writers, and the stage, which leaves them alone.  The maps under the
; box are not on the screen meanwhile, and the rows are staged anew the tick
; after it has closed.  The points of who is choosing stand in Row's box, at the
; window's corner, and move as they do (#592: Ot6ShortStage, the flush's @pbox).

; jsl from Ot6DefTfr_c1 (btlgfx), as Ot6PipAllies_ext for the others: the box is
; drawn and about to be sent.  a8/i16; preserves a (b = 0), x and y.
.proc Ot6PipDef_ext
        .a8
        .i16
        pha
        lda     f:$7e2f2e
@defshort:                      ; (mutant_rom.py's seam: +0 the beq)
        beq     :+              ; Window: the box is beside the names
        lda     #$01
        sta     f:$7e0000+OT6_DEFBOX
        longa
        lda     #$0000
        sta     f:$7e0000+OT6_PIPROWW
        sta     f:$7e0000+OT6_PIPROWW+2
        sta     f:$7e0000+OT6_PIPROWW+4
        sta     f:$7e0000+OT6_PIPROWW+6
        shorta0
:       pla
        jml     Ot6PipAllies_ext
.endproc

; each tick while the flag stands: a box is up, or opening or closing, in menu
; states $22-$27 and in $01 (a window moving) between them.  a8/i16, db = $7e.
; clobbers a (b = 0) and x.
.proc Ot6PipDefGone
        .a8
        .i16
        lda     $7bca
        beq     @gone
        lda     $7bc2
        cmp     #$01
        beq     @out
        cmp     #$22
        bcc     @gone
        cmp     #$28
        bcc     @out
@gone:  stz     OT6_DEFBOX
        lda     #$01
        sta     OT6_PK_FORCE    ; every row is staged on this tick
        ldx     #$0000
:       lda     $64d6,x         ; a row whose character has left meanwhile: blank
        cmp     #$ff
        bne     :+
        phx
        longa
        txa
        asl
        tax
        lda     #$2100
        sta     OT6_PIPROWW,x   ; (Ot6PipRow blanks it: neither 0 nor $21ff)
        shorta0
        plx
:       inx
        cpx     #$0004
        bcc     :--
@out:   rts
.endproc

; [ Short's command window (#592) ]
; With Config's Cmd. Set on Short the commands are drawn in a wide window in the
; map at $7900, over the names: the cells a name row's sign and boost cell have
; there are its third command's last letter and its right edge, and the flush
; painted both ("Magi", a broken edge, SETZER's R).  In Short the flush leaves
; that map alone (OT6_PIPMAP), and the points of the character who is choosing
; stand in the window itself, at the top right, where no command is drawn
; (OT6_SHORTROW: the row they are copied from, so they change and pulse as it
; does; with Row's box over the window, $80 + the face's tile less $60, painted
; in the box's map).  The main map and the ally list's go on as ever.  A character who
; controls a monster has another window there, beside the names: as in Window.
OT6_SHORT_CELL = $7900 + 1*32 + 17

; each tick in Short (in Window OT6_PIPMAP is 1 and OT6_SHORTROW 0 from InitBP
; on).  a8/i16, db = $7e, b = 0.  clobbers a and x.
.proc Ot6ShortStage
        .a8
        .i16
        lda     $62ca
        and     #$03
        tax
        lda     $7bca
        beq     @shut           ; none open
        lda     $62cc,x
        bne     @wide
        txa                     ; who is choosing: which row is theirs?
        ldx     #$0003
:       cmp     $64d6,x
        beq     :+
        dex
        bpl     :-
        bra     @shut
:       txa
        sec
        rol                     ; row * 2 + 1
        sta     OT6_SHORTROW
        lda     OT6_DEFBOX
        beq     @shortmap
        lda     $7bc2           ; Row's box (menu states $22-$24) over the
        cmp     #$22            ;   window: its corner keeps the points as they
        bcc     @shortmap       ;   move (#592), the face itself, $80 + its
        cmp     #$25            ;   tile less $60 (Def.'s box has its word there)
        bcs     @shortmap
        lda     $62ca
        jsr     Ot6PipFace      ; a = the tile (b, the attribute: the dots'
        sec                     ;   or the arrows' own, $21, unpulsed)
        sbc     #$60
        ora     #$80
        bra     @set
@shut:  lda     #$00
@set:   sta     OT6_SHORTROW
@shortmap:                      ; (mutant_rom.py's seam: +1 the map)
        lda     #$00
        bne     @map
        ; #593: while the window itself is on the screen (state $05, no box
        ; over it) no name row is: the map at $7900 is shown, and of the
        ; party list only this window's corner.  The rows' turns then go to
        ; the corner and to the rows in turn, none to a row that changed
        ; (Ot6PipStage's end clears OT6_PIPDIRTY): the corner trailed the
        ; list by a row a frame for every row that changed, and up to twelve
        ; frames in a busy fight.  Bit 1 of the map's factor says so; the
        ; flush's second write then goes to $7a00 with its third, and every
        ; row is painted again once the hold ends
        lda     OT6_SHORTROW
        lsr
        bcc     @map0           ; no row's points
        lda     $7bc2           ; (a box that has closed, its flag not
        cmp     #$05            ;   cleared yet: Ot6PipDefGone, next)
        bne     @map0
        lda     #$02
        bra     @map
@map0:  lda     #$00
        bra     @map
@wide:  stz     OT6_SHORTROW
        lda     #$01
@map:   pha
        lda     OT6_PIPMAP
        and     #$02
        beq     :+              ; no hold
        lda     $01,s
        and     #$02
        bne     :+              ; it holds on
@holdend:                       ; (mutant_rom.py's seam: +1 the rows)
        lda     #$0f
        tsb     OT6_PIPDIRTY    ; it ends: every row painted again
:       pla
        sta     OT6_PIPMAP
        rts
.endproc

; [ a window of $7a00's is about to be sent: its boost cells ]
; jsl from Ot6AllyTfr_c1 (btlgfx): the ally list, made from the names' buffer
; (its points as old as the names, and in the active character's colour), and the
; party beside Row and Def., a copy as old as the last window that closed.  The
; flush would mend them in four frames, but not while an attack plays, when it
; paints only a row that changes (#590).
; a8/i16; preserves a (b = 0), x and y.
.proc Ot6PipAllies_ext
        .a8
        .i16
        phb
        pha
        lda     #$7e
        pha
        plb
        longa
        jsr     Ot6PipAllies
        shorta0
        pla
        plb
        rtl
.endproc

; [ no enemy is left standing ]
; $3a77, the battle's count of the enemies in the fight.  It is made anew after an
; action's script, so the last one's fall has been seen by then; but another script
; may run already, so it is asked on a tick with none and as each one ends.  One that
; comes, or comes back, counts from the next tick.
; A count of none is a change of waves, not an ending, while the game itself says one
; is coming (#593): $3a95, which the scripts that hide the last enemy to bring it or
; another back set (kill_monsters_wait: Ifrit and Shiva changing over, Ultros on the
; bridge sinking, the Pugs, the Chaser) and CheckBattleEnd obeys; or $2f2f less
; $3a3a, the enemies not dead and not fallen, which a restore or a show sets as its
; script begins and the count follows only when the entrance has played (the Piranhas' school and Rizopas: some
; 116 frames of 135).  Nothing raised is shown from the last fall to the script that
; brings one: the Piranhas' 18 frames, the counter's wait to begin.  a8, db = $7e.  clobber a.
.proc Ot6NoFoeSet
        .a8
        lda     $3a77
@nofoe:                         ; (mutant_rom.py's seam: the bne)
        bne     Ot6FoeBack
        jsr     Ot6FoeOnWay
@wave:                          ; (mutant_rom.py's seam: the bne)
        bne     Ot6FoeBack      ; one is on its way: a change of waves
        lda     #$01
        tsb     OT6_NOFOE
        bne     @out            ; (so already)
        sta     OT6_PK_FORCE    ; every name's cell is staged again
@out:   rts
.endproc
; [ while a script runs: one is on its way ] a8, db = $7e.  clobber a.
.proc Ot6FoeComing
        .a8
        jsr     Ot6FoeOnWay
@coming:                        ; (mutant_rom.py's seam: the bne)
        bne     Ot6FoeBack
        rts
.endproc
; [ is one on its way? ]  Z clear: $3a95, or an enemy not dead ($2f2f) that has
; not died either ($3a3a): a body that falls keeps its $2f2f bit while its
; counter is pending, through a death's lines (Kefka at Narshe: some 350 frames,
; CheckDeadMonsters), but is marked in $3a3a as it falls, and a restore clears
; that mark.  a8, db = $7e.  clobber a.
.proc Ot6FoeOnWay
        .a8
        lda     $3a3a
        eor     #$ff
        and     $2f2f
        ora     $3a95
        rts
.endproc
; [ an enemy stands, or is on its way: what is raised shows again ]
.proc Ot6FoeBack
        .a8
        lda     #$01
        trb     OT6_NOFOE
        beq     :+              ; (not hidden)
        sta     OT6_PK_FORCE
:       rts
.endproc
.proc Ot6NoFoeClear
        .a8
        lda     #$01
        trb     OT6_NOFOE
        sta     OT6_PK_FORCE
        rts
.endproc

; [ stage one name row's boost cell, and the rune's sign beside its name ]
; x = menu row * 2.  a8/i16, db=$7e, b = 0.  preserves x; clobbers a and y.
.proc Ot6PipRow
        .a8
        .i16
        longa
        txa
        lsr
        tay
        shorta0
        lda     $64d6,y         ; menu row -> character slot
        cmp     #$ff
        bne     :+
        ; no character on this row.  a row never drawn this battle (word 0)
        ; the flush leaves alone; a row a character has just left (Vargas's
        ; fight, where SABIN takes the window alone) is blanked once, in
        ; both bands (#573: vanilla's redraw blanked the band it staged and
        ; left the twin's pip standing under SABIN's row for ~150 frames)
        longa
        lda     OT6_PIPROWW,x
        beq     @gone           ; never drawn
        cmp     #$21ff
        beq     @gone           ; blanked already
@pipgone:                       ; (mutant_rom.py's seam: +1 the blank word)
        lda     #$21ff
        sta     OT6_PIPROWW,x
        shorta0
        lda     f:Ot6CharBitTbl,x
        tsb     OT6_PIPDIRTY
@gone:  shorta0
        rts
:       pha
        tya                     ; the menu row
        jsr     Ot6RuneSignStage ; #563: the rune's sign beside the name
        pla
        ; fall through
.endproc

; the boost cell alone: a = the row's character, the rest as above
.proc Ot6PipRowFace
        .a8
        .i16
        pha                     ; [$02,s] the slot
        jsr     Ot6PipFace      ; a = tile, b = attribute; carry = arrows
        pha                     ; [$01,s] the tile
        bcc     @calm
        lda     $7bca           ; arrows: pulse while the active character
        beq     @calm           ;   is still composing its action
        lda     $62ca
        and     #$03
        cmp     $02,s
        bne     @calm
        lda     $02,s
        jsr     Ot6CommittedSlot
        bcs     @calm
        lda     $0e             ; frame counter: pulse every 8 frames,
        and     #$08            ;   palette 2 (yellow) <-> 0 (white)
        ora     #$21
        bra     @attr
@calm:  lda     #$21
@attr:  xba
        pla                     ; a = the tile, b = the attribute
        longa
        cmp     OT6_PIPROWW,x
        beq     @same
        sta     OT6_PIPROWW,x
        shorta0
        lda     f:Ot6CharBitTbl,x
        tsb     OT6_PIPDIRTY
@same:  shorta0
        pla
        rts
.endproc

; [ one character's boost cell ]  a = character slot (0-3) -> a = the
; cell's tile, b = its attribute ($21), carry set when it is the arrows.
; a8/i16, any db (long reads only).  preserves x/y.
; [ a window open: its character is active, so its earned point shows ]
;
; Clears the open window's character's high nibble of OT6_BPMARK (its regen
; point not yet shown).  Called once a frame by Ot6PipStage and once a row by
; Ot6PipGlyph_ext, before each reads Ot6PipFace, so the menu engine's own
; staging of a row at the window's open (Ot6PipGlyph_ext, through the text
; engine) reads the same face as Ot6PipStage: before, the text engine could
; stage the row in the frame the window opened, before Ot6PipStage's clear,
; and its copy of the party window then overwrote the flush's cell for six
; frames (battle_bpdisplay at be80 on v0.46's replay: "f4078 row 0 (slot 0):
; shows p0, the rule says p1", build/attempts/wt/v046-land/replay1/bpdbg.log).
; a8/i16, any db (long reads only).  preserves x/y; clobbers a (b = 0).
.proc Ot6BpWindowSeen
        .a8
        .i16
        lda     f:$7e7bca
        bne     Ot6BpWindowOpen
        rts
.endproc

; [ #548: a window is opening for $62ca's character ]  the same clear,
; without asking $7bca: window_open stages the names (Ot6WindowOpenNames_ext)
; before it sets $7bca, and a row staged then with the point still withheld
; was copied over the flush's for a few frames (battle_bpdisplay's
; reversions: `f2702 PipGlyph 7bca=00 62ca=03 mark=E0` stages row 3 at p1,
; then the flush's p2, then p1 again; build/attempts/wt/v050-multihit-anim/).
; a8/i16, any db.  preserves x/y; clobbers a (b = 0).
.proc Ot6BpWindowOpen
        .a8
        .i16
        phx
        lda     f:$7e62ca
        and     #$03
        asl
        longa
        and     #$0006
        tax
        shorta0
        lda     f:Ot6CharBitTbl,x
        asl
        asl
        asl
        asl
        eor     #$ff
        and     f:$7e0000+OT6_BPMARK
        sta     f:$7e0000+OT6_BPMARK
        plx
        rts
.endproc


.proc Ot6PipFace
        .a8
        .i16
        phx
        and     #$03
        asl
        longa
        and     #$0006
        tax                     ; x = entity offset
        shorta0
        lda     f:Ot6CharBitTbl,x
        pha                     ; [$01,s] the slot's begun bit
        lda     f:$7e0000+OT6_BOOST_REVEALED,x
        beq     @pips           ; nothing pending
        lda     f:$7e0000+OT6_BPMARK
        and     $01,s
        bne     @pips           ; the action has begun: the spend shows
        lda     f:$7e0000+OT6_NOFOE
        bne     @pips           ; no enemy stands: nothing raised is shown
        lda     f:$7e0000+OT6_GIFTLATE
        and     $01,s
        beq     :+
        lda     #$ff            ; Relm's gift has not landed: its raise is
:       clc                     ;   not shown (#580)
        adc     f:$7e0000+OT6_BOOST_REVEALED,x
        beq     @pips           ; only the gift's raise was pending
        cmp     #$04
        bcc     :+
        lda     #$03
:       longa
        and     #$00ff
        tax
        shorta0
        pla                     ; drop the bit
        lda     f:Ot6ArrowCellTbl-1,x
        xba
        lda     #$21
        xba
        plx
        sec
        rts
@pips:  lda     f:$7e0000+OT6_BP_CLASS,x
        pha                     ; [$01,s] the count, [$02,s] the bit
        lda     f:$7e0000+OT6_BPMARK
        and     $02,s
        beq     :+              ; not begun: no spend to show
        jsr     Ot6PaidPending  ; the points it pays: a gift's is not
        eor     #$ff            ;   a pip (#538)
        sec
        adc     $01,s           ; the count less the paid points
        sta     $01,s
:       lda     $02,s
        asl
        asl
        asl
        asl                     ; its owed bit
        and     f:$7e0000+OT6_BPMARK
        beq     :+
        lda     $01,s           ; the regen point, not shown yet
        dec     a
        sta     $01,s
:       lda     $02,s
        and     f:$7e0000+OT6_BPDEFER
        beq     :+
        lda     $01,s           ; an absorb's point, its spell not landed
        dec     a
        sta     $01,s
:       lda     $01,s           ; a Filch's or a Bestow's points, not landed
        sec
        sbc     f:$7e0000+OT6_PIPLATE,x
        sta     $01,s
        txa
        lsr
        inc     a
        cmp     f:$7e0000+OT6_PIPPEND
        bne     :+
        lda     $01,s           ; a cover's point, its blow not landed
        dec     a
        sta     $01,s
:       pla
        bpl     :+
        lda     #$00            ; (never below empty)
:       cmp     #$06
        bcc     :+
        lda     #$05
:       longa
        and     #$00ff
        tax
        shorta0
        pla                     ; drop the bit
        lda     #$21
        xba
        lda     f:Ot6PipCellTbl,x
        plx
        clc
        rts
.endproc

; character bits by entity offset (stride 2), and the pip rows' bits by
; row word index: one table for both
Ot6CharBitTbl:
        .byte   $01,$00,$02,$00,$04,$00,$08,$00

; a name row's pip cell in the party-window map: $7800 + (1 + row*2)*32 + 20
Ot6PipRowAddr:
        .word   $7834,$7874,$78b4,$78f4


; ------------------------------------------------------------------------------

; [ re-render an open ability list when what it draws has moved ]

; polled once per frame from the battle main loop just before the
; menu-text pump. runs menu state $0d's work (clear the line
; transfer buffer, stage the four visible row-pairs from the scroll
; top, arm each line's vram transfer) without its completion
; transitions, which queue window-flow steps that eventually walk
; the window shut; re-entering the state closed the window. the
; re-staged rows run through Ot6PreviewList_ext, so the
; fold preview redraws with the current pending; the window stays
; parked in browse the whole time. a8/i16, db = $7e.
;
; Two windows are served.  The magic list (browse state $0e) is where
; a boost moved, so the folded names and their re-derived prices have to
; follow.  The kit window (browse state $30: Tools, Blitz, SwdTech, Steal) is
; the same problem with a different input, the BP bank: Ot6BushidoRowGrey
; greys a row whose boost exceeds the caster's bank, and that grey was read
; once at window open and never again, so a bank that moved behind an open
; window (a cover, a Runic absorb, a Bestow, or the caster's own action
; charging) left the window claiming a row was reachable when the confirm
; would refuse it, or greyed when it would not.
;
; The two share this proc rather than each getting one, because the staging
; they need is the same four-line cycle over the same shared bytes -- $7ba5
; (the staging latch), $7ba6 (the draw cursor) and $7ba9 (the queued line
; transfer).  Two gates driving those independently would have to agree about
; who owns the latch.  Only two things differ per
; window: which cursor holds the scroll top ($8913 magic / $895f kit, read off
; the same 16-bit `ldx $62ca` both vanilla openers use) and which C1 row
; drawer stages a line.
;
; The kit window's own opener is MakeToolsList_04 (btlgfx_main.asm:13195) and
; it does exactly what the magic arm does: _c15a17, the scroll top into $7ba6,
; $7ba5 = $80, then DrawToolsListText / _c15729 per tick.  It carries no
; per-open setup of its own (the magic opener's `jsr _c18414` spell-list
; pointer has no counterpart), so a re-stage from here needs nothing the
; magic arm did not already need.

; the staging routines are jsr-linkage C1 locals; call them from here
; with the rts->rtl thunk: [bank][ret16][thunk16] on the stack, then jml;
; their rts lands on Ot6C1Rtl, whose rtl returns here.
.macro jsr_c1 target
        phk
        pea     :+ -1
        pea     .loword(Ot6C1Rtl)-1
        jml     f:target
:
.endmacro

; flag protocol: 0 idle, $80 fresh request (Ot6Boost, and every writer of a
; character's BP bank), 1-3 lines left in an active cycle. one line per frame:
; the nmi's _c15d99 drains a single $80-byte line buffer ($5e4d) per frame,
; which is exactly why vanilla's state $0d stages one row-pair per tick.
;
; A request nobody can consume is dropped on the spot, and that is a
; performance requirement rather than tidiness.  This proc is polled once per
; battle frame from bank C1's frame loop (btlgfx_main.asm:1749); the battle
; loop's per-iteration budget is nearly full, and going over costs a missed
; vblank on every iteration.  So the byte's resting value is what the
; budget is set by, and it has to come back to zero promptly.
;
; A request raised, or a cycle cut short, while the list scrolls ($7bc2 =
; $17/$18, three frames a row) is the exception (#579): it is kept as a fresh
; request for the browse state the scroll returns to, so the rows that were
; not re-drawn do not keep the old boost's names and greys.  One raised
; mid-open ($0d, $1f, $2e, and $01 while the window rises) is kept the same
; way: the open stages each row once, and may have staged it before the boost.
;
; Where a row goes (#579): the window's lines are a ring of five that a
; scroll walks one line on ($7afd: the line above the window's first; 4 at
; the open).  _c15729, the opens' own step, puts the cycle's line n on map
; line n, right only for a list that has not scrolled; after one scroll down
; a re-draw put entries 1-4 on lines 0-3 while the window showed lines 1-4:
; entries 2, 3, 4 and 4.  @draw places each line on the ring instead.

.proc Ot6RestageGate_ext
        .a8
        .i16
        lda     f:$7e0000+OT6_RESTAGE
        beq     @idle
        lda     $7bca           ; menu closed: stale flag
        bne     :+
        jmp     @drop
:       jsr     Ot6RowPicked    ; a row picked before the rows were all drawn:
@lrrest:                        ; (mutant_rom.py's seam: the branch)
        bcs     @hold           ;   the rest wait for a B back to the list
        lda     $7bc2           ; the per-frame menu state: $0e = magic list,
        cmp     #$0e            ;   $30 = kit window, $21 = dance list (#573:
        beq     @browse         ;   its prices and greys move with a boost);
        cmp     #$21            ;   one up and browsing (idle machinery).  in
        beq     @browse         ;   any other state nothing can consume a
        cmp     #$30            ;   request, so drop it rather than hold it
        beq     @browse
        cmp     #$17            ; the list scrolls ($17 down, $18 up): the
        beq     @hold           ;   request waits the three frames out
        cmp     #$18
        beq     @hold
        cmp     #$01            ; a window on its way up: its rows may be drawn
        beq     @rising         ;   already, and a press from the command window
        cmp     #$0d            ;   can be taken after its A
        beq     @rising
        cmp     #$1f
        beq     @rising
        cmp     #$40            ; (B from the party's window, back to the list)
        beq     @rising
        cmp     #$2e
        bne     @jdrop
@rising:
        lda     f:$7e0000+OT6_RESTAGE
@lrstage:                       ; (mutant_rom.py's seam: the branch)
        bmi     @idle           ; kept, as made, for the list that comes
@jdrop: jmp     @drop
@hold:  lda     f:$7e0000+OT6_RESTAGE
        bmi     @idle           ; not started: keep it as it is
        stz     $7ba5           ; started: hand the shared byte back, and
        lda     #$80            ;   start over once the scroll is done
        sta     f:$7e0000+OT6_RESTAGE
@idle:  rtl
@browse:
        lda     $7ba9           ; a line transfer is still queued:
        bne     @no             ; let the nmi drain it first
        lda     f:$7e0000+OT6_RESTAGE
        bmi     @fresh
        ; mid-cycle: stage the next line
        jsr     @draw
        bcs     @drop           ; fourth line: cycle complete
        lda     f:$7e0000+OT6_RESTAGE
        dec
        sta     f:$7e0000+OT6_RESTAGE
        rtl
@fresh: phx
        jsr_c1  _c15a17         ; clear the line transfer buffer
        ldx     $62ca           ; active character slot (both vanilla openers
                                ;   do this same 16-bit ldx)
        lda     $7bc2
        cmp     #$0e
        bne     @dancetop
        lda     $8913,x         ; magic list scroll top (OpenMagicWindow's)
        bra     @havetop
@dancetop:
        cmp     #$21
        bne     @kittop
        lda     $8937,x         ; dance list scroll top (Ot6DanceOpenTop's)
        bra     @havetop
@kittop:
        lda     $895f,x         ; kit window scroll top (MakeToolsList_04's)
@havetop:
        sta     $7ba6           ; draw cursor = this list's scroll top
        lda     #$80
        sta     $7ba5           ; reset the 4-line staging cycle
        plx
        jsr     @draw           ; line one, now
        lda     #$03            ; three more, one per frame
        sta     f:$7e0000+OT6_RESTAGE
        rtl
@drop:  lda     f:$7e0000+OT6_RESTAGE
        bmi     :+              ; $80 = cycle never started: $7ba5 not ours
        ; a started cycle (flag 1-3) ends here, complete or abandoned.  the
        ; staging byte $7ba5 is shared: every window-open state trusts
        ; `lda $7ba5 / bmi` to mean "my own init already ran" (OpenMagicWindow
        ; @57c4, MakeToolsList_04 @58be, ...).  an abandoned cycle leaves it
        ; at $81-$83, so the next list to open skips its init and draws only
        ; the cycle's remaining 4-n lines over n stale magic rows.  hand the
        ; byte back closed; a complete cycle already left it 0 and the stz
        ; is a no-op.
        stz     $7ba5
:       lda     #$00            ; cycle complete (or abandoned mid-way)
        sta     f:$7e0000+OT6_RESTAGE
@no:    rtl
        ; stage one row-pair and arm its transfer; carry = list done.  the
        ; browse state is re-read here rather than latched at @fresh: it
        ; cannot change under a running cycle without the gate above sending
        ; that cycle to @drop first, and a latch would need a byte of RAM to
        ; say something $7bc2 already says.
@draw:  lda     $7bc2
        cmp     #$0e
        bne     @drawdance
        lda     $7ba6
        jsr_c1  DrawMagicListText
        bra     @drawn
@drawdance:
        cmp     #$21
        bne     @drawkit
        lda     $7ba6
        jsr_c1  DrawDanceListText
        bra     @drawn
@drawkit:
        lda     $7ba6
        jsr_c1  DrawToolsListText
@drawn: lda     $7ba5           ; the cycle's line, 0-3
        and     #$03
        sec
Ot6RestageRing:                 ; (the mutant listring's seam)
        adc     $7afd           ; + the ring's top: the map line the window's
        cmp     #$05            ;   row shows, 1-8
        bcc     :+
        sbc     #$05
:       pha
        jsr_c1  _c15729         ; the step: $7ba6/$7ba5 on, carry = list done
        pla                     ; (carry kept)
        php
        phx
        longa
        and     #$00ff
        asl
        tax
        lda     f:_c18291,x
        sta     $7baa           ; the row's own map line
        shorta0
        plx
        plp
        rts
.endproc

; [ bp pip glyph for the party window name row ]

; menu text command $13, reached from template $01 (character names) only.
; +$4a = staging pointer w7e5b95 + row*28, so the menu row is recoverable
; without trusting any earlier command's state. empty rows draw blank.
; The cell is Ot6PipFace's (#540), the one the live stage draws; the row's
; word is refreshed and marked dirty, so the flush lays the same word (its
; pulse included) over whatever the engine stages, and the live stage starts
; once a row has been drawn this battle (OT6_PIPLIVE).

.proc Ot6PipGlyph_ext
        .a8
        .i16
        phx
        longa
        lda     $4a             ; staging base for this row
        sec
        sbc     #$5b95
        shorta                  ; keep a: row*28 fits in 8 bits (0/28/56/84)
        ldx     #$0000
:       cmp     #$1c            ; /28 -> menu row
        bcc     :+
        sbc     #$1c
        inx
        bra     :-
:       txa                     ; the menu row: the engine has just staged
        jsr     Ot6RuneSignStage ;  its name, so the rune's sign goes back
                                ;   beside it (#563)
        lda     f:$7e64d6,x     ; menu row -> character slot
        cmp     #$ff
        beq     @blank
        pha                     ; [$01,s] the slot
        jsr     Ot6BpWindowSeen ; a window open: its earned point shows
        longa
        txa
        asl
        tax                     ; the row's word index
        shorta0
        pla
        jsr     Ot6PipFace      ; a = tile, b = attribute
        pha
        lda     f:$7e0000+OT6_DEFBOX
        bne     @held           ; under a box in Short
        lda     $01,s
        longa
        sta     f:$7e0000+OT6_PIPROWW,x
        shorta
        lda     f:Ot6CharBitTbl,x
        ora     f:$7e0000+OT6_PIPDIRTY
        sta     f:$7e0000+OT6_PIPDIRTY
@held:  lda     #OT6_PIPLIVE_ON
        sta     f:$7e0000+OT6_PIPLIVE
        tdc                     ; b = 0, as the text engine's 16-bit reads of
        pla                     ;   a expect (the old body left it so); a =
        plx                     ;   the tile
        rtl
@blank: lda     #$ff
        plx
        rtl
.endproc

; per-species shield + class-weakness overrides: bosses get authored
; counts, marked trash gets flavor, and shields 0 means explicitly
; shieldless (no display; whelk's shell stays the wrong answer, as
; vanilla intended, and scripted set-pieces draw no gauge, so a blank hud
; means the fight is not a break fight). format: .word species id (monster
; prop offset / 32), .byte shields, .byte class weaknesses; $ffff
; terminates.  unlisted species use the 2 + level/8 formula and carry no
; class weakness. elemental rows are not here: vanilla element bits stay in
; monster data.
;   - guardian/tritoch: multiple records each.  guardian's $0111 (battle
;     75) is drawn shieldless; $0112 is kefka's tower's guardian (battle
;     140; battle 76, its other group, is never called) and has a real row
;     (the kefka's tower block).
;     tritoch's $0144 is the World of Ruin's (only battle 119 reaches it)
;     and has a real row (the narshe block).
;
; kefka at narshe has one row ($14a; the final battle's kefka, $12a, is
; its own record, in the end block); the imperial camp gags need none: MONSTER::KEFKA_NARSHE
; ($14a, const.inc:1222) appears in exactly two formation records (489,
; 505), and `battle 57` -> group 57 -> 505 is the narshe defense.  the
; camp gags run `battle 56` (event_main.asm:40683/:40743) -> group 56,
; whose formation (504) has no monster in it: present mask $00, all
; sentinel id slots (battle_monsters.dat +$1d88).  nothing is loaded, so
; Ot6SeedShields never sees them.  those fights run on character ai
; instead (battle_prop.dat +$7e0, script kefka_imp_camp_1): the event
; dresses a party slot as Kefka (char_prop VICKS/KEFKA_1) and revives it
; between rounds, because he has character hp.  gauging a character actor
; would be a per-formation feature, not a table row.
Ot6ShieldTbl:
        ; narshe intro / escape
        .word   $0000
        .byte   2, OT6_RANGED ; guard, the TekMissile probe (Bio Blast's poison is the element)
                                ;   (opening.md 1).  poison vanilla
        .word   $0019
        .byte   3, OT6_DAGGER|OT6_SPEAR ; lobo; the old pierce was LOCKE's dirk and the moogles'
                                ;   pikes, two classes now, and the school's practice chest
                                ;   meets it with two daggers (opening.md 1,3,4). fire vanilla
        .word   $0100
        .byte   0, $00 ; whelk (the shell)
        .word   $0134
        .byte   4, OT6_RANGED ; Whelk's head, 'three beams and a TekMissile' (bosses-wob.md 1)
                                ;   (opening.md 1).  fire an ot6 add
                                ;   $0134 'Head' is the narshe fight; $0135 is the WoR
                                ;   presenter's head
        .word   $0064
        .byte   4, OT6_DAGGER|OT6_SPEAR ; marshal; 'moogle spears chip him' and LOCKE's dirk did
                                ;   under pierce (bosses-wob.md 2): both classes, so the thief
                                ;   the player controls holds a key on the boss (opening.md 3).
                                ;   poison vanilla
        ; mt. kolts / lete river
        ; ---- mt. kolts trash: two shields lets the break land before the
        ; monster is already spent (the breaking hit is 4x base through the
        ; element channel, 2x through the class one; the formula's 3 lands
        ; the break on a corpse, and 1 is too few against the element
        ; channel: 4x base exceeds a 270-hp tusker outright).
        .word   $000b
        .byte   2, OT6_SWORD|OT6_BLUNT ; brawler: the blades (it drinks the Bio Blaster's
                                ;   poison), and SABIN's fists: the first two maps he walks deal
                                ;   it, and his MetalKnuckle, a claw through v0.50, keyed it
                                ;   (opening.md 8).  ice vanilla; absorbs poison
        ; (cirpius $0086 lived here as a shields-only row through v0.16;
        ; its row is now the keyed one in the break-dark block below --
        ; Ot6SeedShields takes the FIRST match, so a species may appear
        ; in this table once.  tools/check_shield_rows.py gates that.)
        .word   $007a
        .byte   2, $00 ; tusker: no weapon weakness, as on main; Fire or the Bio Blaster
                                ;   (opening.md 8).  fire vanilla; poison an ot6 add
                                ; an Ot6ShieldTbl row also exempts its
                                ; species from Ot6HpScale (inert today,
                                ; every band ships $10 = 1x); where a
                                ; species needs a weakness but not a shield
                                ; count, Ot6ElemAddTbl is the row that
                                ; avoids that exemption.
        .word   $0103
        .byte   5, OT6_BLUNT ; vargas: 'not breakable without the monk'; SABIN's Pummel and now
                                ;   his MetalKnuckle too (opening.md 8).  poison vanilla; holy
                                ;   an ot6 add
        .word   $014d
        .byte   2, OT6_SWORD ; ipooh: 'fire + slashing' (bosses-wob.md 3), TERRA's and EDGAR's
                                ;   swords (opening.md 8).  fire vanilla
        .word   $012c
        .byte   5, OT6_SWORD|OT6_RANGED ; ultros, 'the row he keeps all game': the Lete's party
                                ;   holds two swords and the AutoCrossbow (no pike, no dagger);
                                ;   fire and bolt take the other two cells (opening.md 9).
                                ;   fire|bolt vanilla; absorbs water
        .word   $0104
        .byte   5, OT6_DAGGER ; tunnelarmor: Trickshot and his dagger; CELES's key is Ice
                                ;   (bosses-wob.md 5) (opening.md 10b).  bolt|water vanilla; ice
                                ;   an ot6 add
        .word   $014a
        .byte   6, OT6_SWORD|OT6_DAGGER ; kefka: 'any squad you route to him can break him'
                                ;   (bosses-wob.md 10): the swords, the daggers; fire
                                ;   and poison take the other two cells, so the katana has none
                                ;   (opening.md 11).  fire|poison an ot6 add
                                ;   the Narshe defense record only (MONSTER::KEFKA_NARSHE); the
                                ;   imperial camp gags carry no monster entity at all (see the
                                ;   block comment)
        .word   $0044
        .byte   4, OT6_DAGGER|OT6_BLUNT ; telstar: 'bolt, water + bludgeoning' (bosses-wob.md 6-7)
                                ;   (opening.md 10c).  bolt|water vanilla.
                                ;   4 shields (owner, 2026-12-02: "with mithril claw
                                ;   as a dagger too, it's quite easy. four shields
                                ;   will probably be fine").  was 3: main's telegraph branch cut it to 2
                                ;   (SABIN alone could not break 4 under the call);
                                ;   SHADOW's blade (Dagger) keys it too now.  At 4 the
                                ;   pair's unboosted race (SHADOW chips, SABIN's Pummel
                                ;   breaks) lost on 10 of 10 keys, at 3 it wins 8 of 10
                                ;   (build/attempts/wt/v051-six-classes/labs/telstar/)
        .word   $001a
        .byte   2, OT6_DAGGER|OT6_BLUNT ; doberman: as the templar; a x3 pack of 465 HP with no
                                ;   key for SABIN alone was the camp's slog (opening.md 10c).
                                ;   fire vanilla
        .word   $0106
        .byte   4, OT6_BLUNT ; ghosttrain: Pummel and SABIN's knuckle; 'CYAN cannot chip his own
                                ;   scenario's boss' (bosses-wob.md 8) (opening.md 10c).
                                ;   fire|bolt|holy vanilla; absorbs poison
                                ;   4 shields (was 6), #400
        .word   $0155
        .byte   4, OT6_KATANA|OT6_BLUNT ; rizopas: 'both weapons match the row' (bosses-wob.md
                                ;   9) (opening.md 10c).  bolt vanilla; absorbs water
        .word   $0154
        .byte   1, OT6_KATANA|OT6_BLUNT ; piranha: both hands at the falls (opening.md 10c).
                                ;   bolt vanilla
        ; class rows below give a weapon class to species whose forced
        ; party cannot reach any vanilla/added element (class chips ignore
        ; absorb/null).  shields track the early-war trash/miniboss tier
        ; (2 basic, 3 elite).  note the trade: an Ot6ShieldTbl row exempts a
        ; species from Ot6HpScale, which the armor-line ElemAddTbl block deliberately
        ; avoided, but a class weakness has nowhere else to live, so
        ; per-party breakability takes that trade here (HpScale ships 1x,
        ; inert today). palette (opening.md 10b, 10c, 11): the camp's bodies
        ; all take a blow, since SABIN can walk it alone (blunt); CYAN's solo
        ; duel is katana; LOCKE's solo bodies are dagger; the Narshe raiders
        ; take sword, dagger and katana, whatever squad meets them.
        ;
        ; -- imperial soldier line --
        .word   $0001
        .byte   2, OT6_KATANA|OT6_BLUNT ; soldier: CYAN's duel (katana), SABIN at the camp
                                ;   (fists); Blunt is no child of slash|pierce, and SHADOW's
                                ;   point is optional (opening.md 10c).  poison vanilla
        .word   $0002
        .byte   3, OT6_DAGGER|OT6_BLUNT ; templar: the old pierce was only SHADOW's, an optional
                                ;   hire; his blade in hand keeps it and SABIN's fists dent the
                                ;   plate (opening.md 10c).  poison vanilla; bolt an ot6 add
        .word   $014e
        .byte   3, OT6_KATANA ; leader: CYAN's solo duel (opening.md 10c).  no element
        .word   $014f
        .byte   2, OT6_KATANA|OT6_BLUNT ; grunt: CYAN and SABIN at the camp (opening.md 10c).
                                ;   no element
        .word   $0176
        .byte   3, OT6_KATANA|OT6_BLUNT ; cadet: the same two, a bigger body (opening.md 10c).
                                ;   poison vanilla
        .word   $0175
        .byte   2, OT6_DAGGER ; officer: LOCKE alone (opening.md 10b).  poison vanilla
        .word   $0065
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_KATANA ; trooper: the player forms the three squads
                                ;   freely, so a raider takes the hands of all but two of the
                                ;   seven: swords, daggers, the katana (opening.md
                                ;   11).  poison vanilla
        .word   $003f
        .byte   3, OT6_DAGGER|OT6_KATANA ; rider: 'slash for CYAN/SABIN, pierce for LOCKE/GAU'
                                ;   (bosses-wob.md, the soldier line); TERRA's Fire, EDGAR's
                                ;   poison (opening.md 11).  fire|poison vanilla
        .word   $009f
        .byte   3, OT6_DAGGER ; heavyarmor: LOCKE alone (the seam); one class, since bolt, water
                                ;   and poison leave the HUD's four cells one (opening.md 10b,
                                ;   11). bolt|water vanilla; poison an ot6 add
        .word   $013a
        .byte   2, OT6_DAGGER ; merchant: LOCKE alone (opening.md 10b).  no element
        ; -- Serpent Trench (Sabin + Cyan + Gau): three aquatics, three keys,
        ; one a member (opening.md 10c4). Gau cannot equip a weapon on this
        ; scenario (his only legal one, the Imp Halberd, is a WoB-late
        ; treasure stocked by no shop, ot6_class.asm) and his bare-handed
        ; Fight is blunt (#581); Sabin brings Pummel, Suplex and his
        ; knuckle (blunt; a Mithril Claw from Mobliz's shop is a dagger);
        ; Cyan brings katanas and SwdTechs. all three absorb water and their
        ; vanilla element is dead or L15-gated for this party, so class is
        ; the only reliable break.
        .word   $003a
        .byte   2, OT6_KATANA ; anguiform (the trench): cut by CYAN's blade (opening.md 10c).
                                ;   bolt vanilla; absorbs water
        .word   $005e
        .byte   2, OT6_BLUNT ; actaneon: cracked by SABIN's fists and Blitzes (opening.md 10c).
                                ;   fire|bolt vanilla; absorbs water
        .word   $0059
        .byte   2, OT6_DAGGER|OT6_BLUNT ; aspik: GAU's bare hands and SABIN's blows (#581: Dagger
                                ;   alone was GAU's fangs, and left this party only SABIN's Mithril
                                ;   Claw), or that claw (opening.md 10c).  fire vanilla; absorbs
                                ;   water
        ; zozo / opera / the factory
        ; ---- zozo town: the four street thugs (slamdancer $0052,
        ; harvester $004e, hadesgigas $0053, gabbldegak $00df) had four
        ; shields-only rows HERE through v0.16: the search-for-terra party
        ; (Locke+Celes+Edgar+Sabin) has no native fire; every town thug is
        ; already poison-weak in vanilla, so poison via Edgar's bio blaster
        ; was the town's break key (bio's group target chips the whole
        ; gabbldegak pack at once).  Those rows shadowed the keyed rows in
        ; the break-dark block below (first match wins, ot6_break.asm
        ; Ot6SeedShields), which is why the class keys never seeded
        ; (issue #157).  The rows now live there, once: Bio Blaster
        ; remains the key it always was; the class keys add to it.
        .word   $0107
        .byte   6, OT6_DAGGER|OT6_BLUNT ; dadaluma: 'every possible pick of four holds at least
                                ;   one of the two classes' (bosses-wob.md 11): LOCKE, GAU and
                                ;   SABIN are three of the six (opening.md 12). poison vanilla
        .word   $006c
        .byte   2, OT6_BLUNT|OT6_RANGED ; iron fist: 'AoE piercing (AutoCrossbow)' on Dadaluma's
                                ;   adds (bosses-wob.md 11), and SABIN's fists (opening.md 12).
                                ;   absorbs poison; no element
        ; the opera's timed rafter chase forces Locke + Edgar + Sabin through
        ; packs of as many as five rats: two shields (the early-trash count
        ; used at Kolts and Zozo) keeps the break window part of the chase.
        ; each row's two are carried by the forced party (autocrossbow or
        ; dagger, and Pummel); no element is reachable here.
        .word   $0073
        .byte   2, OT6_SPEAR|OT6_BLUNT ; sewer rat
        .word   $00d1
        .byte   2, OT6_SPEAR|OT6_BLUNT ; vermin
        .word   $012d
        .byte   6, OT6_SWORD|OT6_RANGED ; ultros 2: same row, one more shield
        .word   $0109
        .byte   7, OT6_DAGGER ; ifrit: 7 since wt/v052-tg-wob2 (his race: at 6 the line's own
                                ;   fighter broke him inside his announced Fire 2's fuse 4 times in 5;
                                ;   at 7 a party that banks still does, 5 in 5, and the line's 1 in 4)
        .word   $0108
        .byte   6, OT6_SWORD ; shiva
        .word   $010a
        .byte   7, OT6_SWORD|OT6_DAGGER ; number 024: the classes are the
                                ;   handhold while wallchange spins
        .word   $010b
        .byte   7, OT6_DAGGER ; number 128 (body)
        .word   $013f
        .byte   3, OT6_DAGGER|OT6_KATANA ; right blade: CYAN's katana, and the
                                ;   minecart's forced LOCKE's dagger (#566: a forced
                                ;   member holds a key)
        .word   $0140
        .byte   3, OT6_DAGGER|OT6_KATANA ; left blade: as the right
        .word   $010d
        .byte   6, OT6_DAGGER ; crane (element sides verified at m6 entry)
        .word   $010e
        .byte   6, OT6_DAGGER ; crane
        ; ---- Vector / Magitek Factory random pool: ranged carries most
        ; of the section (vanilla already labels six of the ten random-pool
        ; bodies as machines, a `Program NN` special-attack name), dagger is
        ; the imperial line's key, and a sword or a dagger takes the
        ; section's one soft body.  Rhinox (formation $168) has no vanilla
        ; weakness and absorbs bolt ($075 +$17 = $04), the element the rest
        ; of the facility teaches, so it is the one body only Ranged answers.
        ; shield counts: all twelve at 2 against a formula value of 4.
        .word   $00cb
        .byte   2, OT6_SPEAR|OT6_RANGED ; garm: a magitek quadruped
                                ;   (Program 95) rather than a hound: spear the
                                ;   joints or cave the housing. commonest
                                ;   body at the entrance, where the section
                                ;   teaches its rule, so it teaches both
                                ;   halves. keeps vanilla bolt|water
        .word   $00c7
        .byte   2, OT6_DAGGER ; commando: imperial rank keeps the imperial
                                ;   answer: templar $0002 and officer
                                ;   $0175 are both dagger above, so this is
                                ;   consistent with them
        .word   $0165
        .byte   2, OT6_RANGED ; protoarmor: a sealed suit has no seam to
                                ;   put a point in, so it dents. vanilla
                                ;   bolt stays the ranged key
        .word   $0041
        .byte   2, OT6_DAGGER ; pipsqueak: the swarm body (up to x5);
                                ;   spear so Edgar's AutoCrossbow (whole
                                ;   enemy side) answers a five-stack
        .word   $0047
        .byte   2, OT6_RANGED ; flan: an ooze cannot be cut. its element
                                ;   is fire (Flame Sabre / Ifrit's magicite)
        .word   $0066
        .byte   2, OT6_SPEAR|OT6_RANGED ; general: an officer in plate.
                                ;   vanilla poison answers him if Edgar was
                                ;   picked (Bio Blaster); the class row makes
                                ;   him breakable otherwise
        .word   $002d
        .byte   2, OT6_RANGED ; trapper: a fixed trap mechanism, smashed
                                ;   rather than stabbed. vanilla bolt|water
                                ;   backs it up
        .word   $00a0
        .byte   2, OT6_DAGGER|OT6_BLUNT ; chaser: 1202 hp, the widest break
                                ;   window in the section. two keys so
                                ;   whichever three reach it hold one
        .word   $0088
        .byte   2, OT6_DAGGER|OT6_KATANA ; gobbler: no vanilla weakness at
                                ;   all, so this row is its only key. the
                                ;   one soft body in a dungeon of machines
        .word   $0075
        .byte   2, OT6_RANGED ; rhinox: no weakness of any kind, and it
                                ;   absorbs bolt, so the facility's usual
                                ;   answer would heal it. armoured bulk, no
                                ;   seam, so what is shot and that alone
        .word   $0006
        .byte   2, OT6_RANGED ; mag roader (minecart, 5 forced fights): a
                                ;   thing on wheels, smash the wheel. vanilla
                                ;   fire stays the reward for reading the
                                ;   fight, and its ice absorb stays a trap
        .word   $00af
        .byte   2, OT6_RANGED ; mag roader (the other one): same creature,
                                ;   same class; the element distinguishes the
                                ;   pair ($006 weak fire/absorbs ice, $0af
                                ;   weak ice), and one formation fights them
                                ;   together so the wrong splash heals half
                                ;   the screen
        ; sealed gate / thamasa / the floating continent
        .word   $0173
        .byte   4, OT6_SWORD ; kefka vs leo: a solo General Leo (the
                                ;   WEDGE actor) vs Kefka, L1 HP5001. Authored
                                ;   to 4 so a solo guest at arrival level wins
                                ;   with intent but can lose careless (loss
                                ;   is a GAME OVER, event_main.asm:76471).
                                ;   SWORD is Leo's blade (the Crystal,
                                ;   char_prop.asm:336), the only tool the
                                ;   player holds here. no element add: Leo's
                                ;   whole solo kit is non-elemental (Shock
                                ;   element byte $00, Crystal element byte
                                ;   $00), so an element weakness would be
                                ;   unreachable
        .word   $012e
        .byte   7, OT6_SWORD|OT6_RANGED ; ultros 3: the row, third verse
        .word   $0116
        .byte   7, OT6_DAGGER ; flameeater
        .word   $00de
        .byte   1, $00 ; balloon: vanilla ice/water pops them
        ; the FC random pool: elites carry 3 shields, the rest 2; fights
        ; stay dangerous but end inside the party's HP budget.
        .word   $0020
        .byte   3, OT6_SWORD|OT6_SPEAR ; behemoth: the pool's elite
        .word   $0083
        .byte   3, OT6_SPEAR|OT6_KATANA ; dragon: the other elite
        ; the three bodies of the pool that are magic rather than flesh or
        ; scale (each holy-weak, each casting) take blunt too, so Relm's
        ; brushes key them (#347; she is in the FC party); the beasts, the
        ; dragons and the ninja do not.
        .word   $000c
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_BLUNT ; apokryphos: a demon
        .word   $00a4
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_BLUNT ; misfit: a conjured
                                ;   thing
        .word   $0003
        .byte   2, OT6_SWORD|OT6_DAGGER ; ninja
        .word   $00d8
        .byte   2, OT6_SWORD|OT6_DAGGER ; wirey drgn
        .word   $004a
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_BLUNT ; brainpan: a mind
        .word   $0043
        .byte   2, OT6_SWORD|OT6_SPEAR ; sky armor: IAF wave trash, repeating;
                                ;   the real gauges stay on Ultros/Chupon/
                                ;   AirForce below
        .word   $00e3
        .byte   2, OT6_SWORD|OT6_SPEAR ; spit fire: same wave
        .word   $0168
        .byte   7, OT6_SWORD|OT6_RANGED ; ultros 4: one last time
        .word   $012f
        .byte   4, OT6_RANGED ; chupon: ranged is the only key
        .word   $0113
        .byte   8, OT6_RANGED ; airforce
        .word   $0145
        .byte   3, OT6_RANGED ; laser gun
        .word   $0147
        .byte   3, OT6_RANGED ; missilebay: the part-break cancel
        .word   $0146
        .byte   1, OT6_SWORD|OT6_DAGGER|OT6_SPEAR|OT6_KATANA|OT6_BLUNT|OT6_RANGED
                                ; speck: all six
        .word   $0117
        .byte   11, OT6_SWORD|OT6_DAGGER ; atmaweapon: the WoB final exam
                                ;   (the hud draws 11 in two numerals, #292)
        .word   $0118
        .byte   5, OT6_SWORD|OT6_DAGGER ; nerapa: sprint fight, low gauge
        ; ---- audit_break_coverage.py's two break-dark areas ------------
        ; (owner-approved 2026-09-01.)  Both were beatable on raw stats,
        ; which is how the fled run shipped them dark: the break loop
        ; did not exist there.  Vanilla bits stay -- the four Zozo
        ; bodies are all poison-weak (Bio Blaster is a live key whenever
        ; EDGAR is picked), and Cirpius carries no vanilla weakness at
        ; all (Ot6ElemAddTbl gives it poison), so its class row is its
        ; only weapon key (the Rhinox condition).  These five are the ONLY
        ; rows for their species: the shields-only rows that used to sit
        ; above them (kolts, zozo) were removed for #157, because the
        ; seeder takes the first match and never reached these.
        .word   $0086
        .byte   2, OT6_DAGGER|OT6_RANGED ; cirpius, the flier that is 94% of the first maps'
                                ;   draws: the old pierce was LOCKE's dagger and EDGAR's bolts,
                                ;   two classes now (opening.md 8).  poison an ot6 add
        .word   $0053
        .byte   2, OT6_BLUNT|OT6_RANGED ; hadesgigas: Blunt alone had one real holder (SABIN:
                                ;   GAU's hand left bludgeon), so the giant takes the bolt too
                                ;   (the holder rule) (opening.md 12).  poison vanilla; absorbs
                                ;   earth
        .word   $0052
        .byte   2, OT6_SWORD|OT6_KATANA ; slamdancer, the dangerous one: the blades, CELES's and
                                ;   CYAN's (and SABIN's claw); both are slash's (opening.md 12).
                                ;   poison vanilla
        .word   $004E
        .byte   2, OT6_SWORD|OT6_SPEAR ; harvester: a blade or a spear (opening.md 12).  poison
                                ;   vanilla
        .word   $00DF
        .byte   2, OT6_DAGGER|OT6_RANGED ; gabbldegak, the x4 swarm: 'AutoCrossbow sweeps it',
                                ;   and daggers and fangs; Dagger alone has no real holder in
                                ;   the World of Ruin's Zozo (the holder rule) (opening.md 12).
                                ;   poison vanilla
        ; ---- the sealed gate cave (maps 382-386) -----------------------
        ; The fled run never fought here, so the area shipped on floor
        ; rows the mission party cannot answer: measured (2026-09-01, 14
        ; rounds of honest play), an L23 TERRA/LOCKE/EDGAR/SABIN dealt the
        ; $082+$048 trio ~150 of its 4191 HP in five rounds.  Vanilla's
        ; own element bits carry the area's language -- HOLY on four of
        ; five species (AuraBolt is the master key the story party holds
        ; from L6), fire on the behemoth but ABSORBED by the ninja (the
        ; area's absorb lesson) -- and stay untouched.  These rows add the
        ; class axis the coverage rule requires: every body chippable by
        ; the forced party's own hands (but $00b3, katana only since #566).
        .word   $006E
        .byte   2, OT6_SWORD|OT6_DAGGER ; ninja: an assassin in cloth --
                                ;   a sword or a dagger.  ice|holy vanilla;
                                ;   absorbs fire (the trap stays)
        .word   $00E5
        .byte   2, OT6_KATANA|OT6_BLUNT|OT6_RANGED ; spirit: swept apart
                                ;   or beaten through, and a spirit:
                                ;   ranged for a Setzer brought along
                                ;   (#347).  holy vanilla
        .word   $00B3
        .byte   2, OT6_SWORD ; the soft flier (a katana's); ice vanilla
        .word   $0048
        .byte   3, OT6_DAGGER|OT6_BLUNT ; the shelled tank, in threes:
                                ;   LOCKE's daggers find the seams, fists
                                ;   crack the shell.  holy|water vanilla
        .word   $0082
        .byte   4, OT6_SWORD|OT6_RANGED ; the brute: miniboss-grade gauge;
                                ;   fire|holy vanilla is the elemental
                                ;   reward for reading past the ninja's
                                ;   absorb
        ; ---- the world of balance off the story's path (wob-side-trips.md) --
        ; What no story leg walks: the forests by Albrook (world groups 17,
        ; 18, 20), on foot from the opera's landing, where the post-opera four
        ; meet them: CELES (a sword), LOCKE (a knife: dagger), EDGAR (a
        ; pike: spear; his AutoCrossbow: ranged) and SABIN (fists and
        ; blitzes: blunt); and the airship's islands, the bomb isle (27) and
        ; Triangle Island (124, 28), first reached once Setzer hands over the
        ; wheel, by LOCKE, EDGAR (a sword now), SABIN (claws: katana; his
        ; blitzes blunt) and SETZER (cards and dice: ranged).  Vanilla elements
        ; stay.
        .word   $00e8
        .byte   2, OT6_SPEAR|OT6_KATANA ; bug: a shell on wings; a sword or
                                ;   a spear.  ice|water vanilla; alone, it
                                ;   answers a Fight with a petrifying spine
        .word   $003d
        .byte   2, OT6_KATANA|OT6_BLUNT ; chickenlip: a heavy bird, packs of
                                ;   five; a sword or a blow.  ice
                                ;   vanilla
        .word   $00aa
        .byte   3, OT6_BLUNT|OT6_RANGED ; grenade: answers a Fight with
                                ;   Exploder (its own hp) unless the blow
                                ;   breaks it, since a broken body does not
                                ;   counter: break it in one swing or use
                                ;   what it does not answer: sabin's blitzes
                                ;   (blunt), setzer's cards, edgar's
                                ;   autocrossbow (ranged).  ice|water
                                ;   vanilla; absorbs fire
        .word   $00a3
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_SPEAR|OT6_KATANA|OT6_BLUNT|OT6_RANGED ; intangir:
                                ;   absorbs every element, so every class
                                ;   breaks it, setzer's cards among them,
                                ;   but not a blade of an element it drinks.
                                ;   its meteo after a hit and its escape
                                ;   under 1280 hp run through its turns,
                                ;   and a broken body has none: break it
                                ;   to bring it down.  two, under the house
                                ;   curve's miniboss count, because its
                                ;   meteo takes the whole L18-22 four that
                                ;   first meets it: one double strike
                                ;   breaks it again as it recovers (three
                                ;   shields: 3 wipes in 16 meetings; four:
                                ;   3 in 15; two: 0 in 18; wob-side-
                                ;   trips.md section 3)
        ; ---- the world of balance: the species the route met on the
        ; floor (#254; docs/design/break-coverage-wob.md, one section per
        ; area, and one battle_breakwob_* suite per area) ----------------
        ; Vanilla element bits stay (and the plains' poison adds in
        ; Ot6ElemAddTbl).  House curve: 1 pests, 2 trash, 3 tanks, 4
        ; miniboss-grade.  Each row keys at least one hand of the party
        ; that meets the body there.
        ; -- the narshe mines, terra alone (map 50) --
        .word   $0046
        .byte   1, OT6_DAGGER|OT6_BLUNT ; vaporite; her knife or her Fire, BANON's rod later,
                                ;   SABIN's fists on Mt. Kolts (opening.md 2).  fire|holy
                                ;   vanilla; absorbs bolt
        ; -- the figaro desert and the plains to south figaro (world
        ; groups 1, 12, 3, 5; opening.md 4, 6, 7): terra's and locke's
        ; daggers, edgar's mithril blade and autocrossbow (a new player's
        ; edgar holds no pike before narshe's shop); his bio blaster is
        ; the plains' element (poison) --
        .word   $005c
        .byte   2, OT6_DAGGER ; sand ray; the desert has no fire weakness, so the knives are the
                                ;   key; one class, since its three elements leave the HUD's
                                ;   four cells one (opening.md 4).  ice|water vanilla; poison an
                                ;   ot6 add
        .word   $0023
        .byte   3, OT6_SPEAR|OT6_BLUNT ; fossilfang, the rare tank: EDGAR's new Drill (or a
                                ;   pike), or a blow on the bones (opening.md 12).
                                ;   fire|ice|holy|water vanilla; absorbs poison
        .word   $0015
        .byte   2, OT6_BLUNT|OT6_RANGED ; rhinotaur, the plains' tank: the bolt goes in (no pike
                                ;   in a new player's hands), fists stagger it (opening.md 7).
                                ;   poison an ot6 add; absorbs bolt
        .word   $0012
        .byte   2, OT6_SWORD|OT6_DAGGER ; rhodox, everybody's body: the blades and the dagger
                                ;   (opening.md 7).  poison an ot6 add
        .word   $00a8
        .byte   2, OT6_DAGGER|OT6_BLUNT ; greasemonk; LOCKE's dagger, then SABIN's fists the day
                                ;   he joins (opening.md 7).  poison vanilla
        ; -- the south figaro cave (map 72): all three fire-weak, terra's
        ; fire the cave's lesson; the eye takes the knives, the worm
        ; edgar's sword, the hornet a point or the autocrossbow --
        .word   $0063
        .byte   2, OT6_DAGGER ; bleary, an eye: the knives (TERRA, LOCKE), not EDGAR's blade
                                ;   (opening.md 6).  fire vanilla
        .word   $0062
        .byte   2, OT6_SWORD|OT6_BLUNT ; crawly, a soft worm: EDGAR's blade, not the knives
                                ;   (opening.md 6).  fire vanilla
        .word   $002e
        .byte   1, OT6_DAGGER|OT6_RANGED ; hornet, a flier and a pest: anyone's point or the
                                ;   sweep (opening.md 6).  fire vanilla
        ; -- mt. kolts (map 98) --
        .word   $0032
        .byte   2, OT6_SWORD|OT6_DAGGER ; trilium: cut the stalk or stab it (opening.md 8).
                                ;   fire vanilla; absorbs water
        ; -- locke and celes out of south figaro (maps 87, 69, 70): locke's
        ; dagger, celes's sword (or her bare hands: she joins unarmed);
        ; the soldiers and hounds take both, the shell his point or her
        ; fists, the soft body and the bear her sword --
        .word   $0011
        .byte   2, OT6_SWORD|OT6_DAGGER ; commander: the same two (opening.md 10b).  poison
                                ;   vanilla
        .word   $0071
        .byte   2, OT6_SWORD|OT6_DAGGER ; vector pup: LOCKE's dagger, CELES's blade (opening.md
                                ;   10b).  fire vanilla
        .word   $0094
        .byte   2, OT6_SWORD|OT6_BLUNT ; primordite, a soft body: CELES's blade (opening.md
                                ;   10b).  bolt vanilla
        .word   $0036
        .byte   2, OT6_DAGGER|OT6_BLUNT ; trilobiter, a shell: LOCKE's point, or CELES's bare
                                ;   hands (she joins unarmed) (opening.md 10b).  no element
        .word   $00f5
        .byte   3, OT6_SWORD|OT6_BLUNT ; gold bear, the cave's tank: 'the bear only the blade'
                                ;   (opening.md 10b).  no element
        ; -- the phantom train (maps 141, 142, 145): cyan's katana, and
        ; holy (sabin's aurabolt) for every ghost --
        .word   $0008
        .byte   2, OT6_KATANA|OT6_BLUNT ; hazer: the same (opening.md 10c).  holy vanilla
        .word   $000e
        .byte   2, OT6_KATANA|OT6_BLUNT ; whisper (the train): 'holy + slash featured'
                                ;   (opening.md 10c).  fire|holy vanilla; absorbs poison
        .word   $00ba
        .byte   2, OT6_KATANA|OT6_BLUNT ; stillgoing: 'the walking body takes SABIN's fists'
                                ;   (opening.md 10c).  fire|holy vanilla; absorbs poison
        ; -- narshe's back way with banon (map 48) --
        .word   $00ef
        .byte   2, OT6_BLUNT|OT6_RANGED ; 1st class, a guard in plate: the bolt or BANON's rod
                                ;   (opening.md 10a).  poison vanilla
        .word   $00f4
        .byte   2, OT6_SWORD|OT6_DAGGER ; wild rat: a rat's row (the were-rat's) (opening.md
                                ;   10a).  fire vanilla; absorbs poison
        ; -- the plains between narshe, kohlingen, jidoor and zozo (world
        ; groups 9, 10, 11, 13) --
        .word   $0078
        .byte   2, OT6_SPEAR|OT6_KATANA ; red fang, a wolf: CYAN's katana, EDGAR's pike or Drill
                                ;   (opening.md 12).  poison an ot6 add
        .word   $002a
        .byte   2, OT6_DAGGER|OT6_RANGED ; vulture, a flier: the fliers' rule; one class would
                                ;   have one real holder (the holder rule) (opening.md 12).
                                ;   wind vanilla
        .word   $0090
        .byte   3, OT6_KATANA|OT6_BLUNT ; over grunk, the plains' tank: the katana or a blow
                                ;   (opening.md 12).  fire vanilla
        .word   $008c
        .byte   2, OT6_SWORD|OT6_RANGED ; mind candy: the blades, and the sweep for the x4 swarm
                                ;   (SETZER's cards later) (opening.md 12).  fire|wind vanilla
        ; -- the south continent round albrook (world groups 14, 21) --
        .word   $007b
        .byte   2, OT6_SWORD|OT6_DAGGER ; ralph: a beast; poison an ot6 add
        .word   $0081
        .byte   3, OT6_SWORD|OT6_DAGGER ; wyvern: a dragon's hide.  ice
                                ;   vanilla
        .word   $008d
        .byte   2, OT6_SWORD|OT6_RANGED ; weedfeeder: fire|wind vanilla
        .word   $006b
        .byte   2, OT6_SWORD|OT6_BLUNT ; joker: a conjurer (world group
                                ;   15, three to a formation: the grind
                                ;   by the banquet); setzer's cards.
                                ;   bolt|poison vanilla
        ; -- the plains round thamasa (world groups 22, 23) --
        .word   $0096
        .byte   2, OT6_SWORD|OT6_DAGGER ; cephaler: bolt vanilla (locke's
                                ;   thunderblade)
        .word   $001f
        .byte   4, OT6_SWORD|OT6_DAGGER ; chimera: 2237 hp, miniboss-grade;
                                ;   poison an ot6 add
        .word   $001d
        .byte   2, OT6_SWORD|OT6_DAGGER ; baskervor: a hound (world group
                                ;   24, the forest by thamasa); poison an
                                ;   ot6 add
        ; -- esper mountain (maps 372, 375): strago's rod (blunt) is the key
        ; the blades lack (the shell, the ooze), as relm's brush is --
        .word   $00ee
        .byte   2, OT6_SWORD|OT6_BLUNT ; mandrake: a root.  fire vanilla;
                                ;   absorbs water
        .word   $00d0
        .byte   2, OT6_DAGGER|OT6_BLUNT ; insecare: an insect's shell.
                                ;   fire|wind vanilla
        .word   $00eb
        .byte   2, OT6_SWORD|OT6_SPEAR ; abolisher: no element
        .word   $00d6
        .byte   5, OT6_DAGGER|OT6_BLUNT ; adamanchyt: the mountain's wall,
                                ;   five shields, the floor's, kept above
                                ;   the house curve for battle_breakfour's
                                ;   measurement (a 3-bp break takes four of
                                ;   the five).  swords and knives turn.
                                ;   no element
        .word   $00b8
        .byte   2, OT6_BLUNT|OT6_RANGED ; slurm: an ooze, not cut.  fire
                                ;   vanilla
        ; -- the floating continent (map 393) --
        .word   $0169
        .byte   3, OT6_SWORD|OT6_SPEAR|OT6_RANGED ; naughty: a demon,
                                ;   the pool's elite.  fire|bolt|holy
                                ;   vanilla; absorbs ice
        ; ---- the world of balance towns and boxes (docs/design/wob-
        ; towns-boxes.md): the species only those side trips meet.  vanilla elements
        ; stay; each row keys the party that can first reach the fight.
        .word   $0102
        .byte   3, OT6_DAGGER|OT6_BLUNT ; mega armor: the imperial base's
                                ;   magitek guard beside a protoarmor
                                ;   (2, ranged).  the bigger suit has
                                ;   seams a dagger finds, and still
                                ;   dents.  bolt|water vanilla
        .word   $0156
        .byte   3, OT6_KATANA|OT6_BLUNT ; specter (the train's chest) (opening.md 10c).
                                ;   fire|holy vanilla; absorbs poison
        .word   $00ae
        .byte   5, OT6_SWORD|OT6_RANGED ; gigantos: the floating
                                ;   continent's boxed giant, 6000 hp: a
                                ;   boss-grade gauge.  cut it or shoot
                                ;   it: a sword, or what is thrown or
                                ;   shot, is the key.  poison
                                ;   vanilla
        ; ---- the world of ruin: the solitary island to tzen's collapsing
        ; house (docs/design/route-wor-sabin.md section 8) ---------------
        ; Celes is alone to Tzen and holds sword (every sword; dagger only
        ; on the 26-30-power daggers); Sabin joins in Tzen and adds blunt.
        ; Vanilla element bits stay and carry the plains' lesson: ice on
        ; three of six bodies (her own spell), fire on the mantis, bolt on
        ; the plated one.  Shields follow the house curve: 1 for the 1-hp
        ; pests, 2 trash, 3 tanks, 4 miniboss-grade.  None of the twelve
        ; is met in the WoB; they can come back on Gau's WoR Veldt.
        ; tools/tests/battle_breakwor_sabin.lua reads them back from the ROM.
        ; -- the solitary island (world groups 29, 30) --
        .word   $0072
        .byte   1, OT6_SWORD ; peepers: 1 hp, dies to any hit; one shield
                                ;   so the gauge reads right (the piranha
                                ;   chum wave).  ice|water vanilla
        .word   $00b2
        .byte   1, OT6_SWORD ; earthguard: the other 1-hp pest; the floor
                                ;   (pierce, through v0.50) was keyless for her sword.
                                ;   water vanilla
        .word   $00d5
        .byte   4, OT6_SWORD ; black drgn: 4000 hp on the beach and again
                                ;   by tzen's door; a blade finds the gaps
                                ;   in the scales.  fire|holy vanilla
                                ;   (Maduin, Fire Dance, AuraBolt)
        ; -- the plains (world groups 31, 34 on the route; 33, 35, 36 beside)
        .word   $0021
        .byte   3, OT6_SWORD|OT6_SPEAR ; mesosaur: a hide a sword or a
                                ;   spear opens.  ice vanilla
        .word   $0031
        .byte   3, OT6_SWORD|OT6_BLUNT ; gilomantis: a sword for the limbs,
                                ;   a rod on the carapace.  fire vanilla is the
                                ;   better key: its Sickle counter answers
                                ;   only Fight
        .word   $007c
        .byte   3, OT6_BLUNT ; chitonid: a plated shell, caved in, never
                                ;   cut.  a sword-only Celes cannot chip it
                                ;   by design; her key is its vanilla bolt
                                ;   (the ThunderBlade in her bag, Maduin)
        .word   $0098
        .byte   2, OT6_SWORD|OT6_SPEAR ; gigan toad: trash.  ice vanilla
        .word   $00ca
        .byte   2, OT6_SWORD|OT6_SPEAR ; lunaris: no vanilla weakness, so
                                ;   this row is its only key
        .word   $00e6
        .byte   2, OT6_SWORD|OT6_SPEAR ; osprey: a flier, a sword for a
                                ;   solo blade and a spear.  ice vanilla
                                ;   breaks it fast
        ; -- tzen's collapsing house (map 311, group 128; event group 150)
        .word   $00e1
        .byte   2, OT6_SWORD|OT6_SPEAR ; scorpion: def 5 / mdef 215 -- the
                                ;   blade, not the spell.  no vanilla
                                ;   weakness
        .word   $002c
        .byte   2, OT6_SWORD|OT6_RANGED ; hermitcrab: the blade takes the
                                ;   body outside the shell, a blow cracks
                                ;   the shell.  water vanilla
        .word   $00c0
        .byte   2, OT6_SWORD|OT6_RANGED ; pm stalker: a floating ghost,
                                ;   the blade in Celes's hand, and what
                                ;   is thrown or shot.  fire|holy
                                ;   vanilla; absorbs poison
        ; ---- the world of ruin: tzen to edgar (nikeah, south figaro, the
        ; figaro cave, the castle's engine room; docs/design/route-wor-
        ; edgar.md section 8) ------------------------------------------------
        ; Celes holds sword and Sabin blunt (fists, Pummel, Suplex; a
        ; claw is katana); Edgar joins at the Tentacles and adds spear (his
        ; pike) and ranged (the AutoCrossbow).  Vanilla element bits stay.  Shields follow the
        ; house curve (1 pests, 2 trash, 3 tanks, 4 miniboss-grade); the
        ; Tentacles are a four-body boss at 5 each.  None of these species
        ; is met in the WoB.  tools/tests/battle_breakwor_edgar.lua reads
        ; them back from the ROM.
        ; -- north of tzen to nikeah (world groups 37-39) --
        .word   $0035
        .byte   1, OT6_SWORD ; bloompire: 12 hp behind def/mdef 254; the
                                ;   first blade breaks it.  Energy Sap
                                ;   (zombie) is a turn of its script, and a
                                ;   broken monster takes no turn, not even
                                ;   one queued before the break (#291,
                                ;   battle_brokendeath); not measured on a
                                ;   bloompire.  fire vanilla
        .word   $0058
        .byte   3, OT6_BLUNT ; buffalax: the tank, a bull's hide dented
                                ;   by fists; its counter answers only
                                ;   magic.  fire|water vanilla
        .word   $003c
        .byte   3, OT6_SWORD|OT6_SPEAR ; lizard: scales a sword or a dagger
                                ;   opens.  ice vanilla
        .word   $0030
        .byte   2, OT6_SPEAR|OT6_BLUNT ; delta bug: def 220 / mdef 5, a shell
                                ;   cracked, not cut -- the spell, not
                                ;   the blade.  fire vanilla
        ; -- the south figaro continent (world groups 41-44) --
        .word   $00c3
        .byte   1, OT6_SWORD ; nohrabbit: a 75-hp pest that cures the
                                ;   party when struck; one shield so the
                                ;   gauge reads right.  water vanilla
        .word   $00b9
        .byte   3, OT6_SWORD|OT6_SPEAR ; latimeria: the forest's tank,
                                ;   filleted.  bolt vanilla
        .word   $0097
        .byte   2, OT6_SWORD|OT6_BLUNT ; maliga: a sand crab, the hermitcrab
                                ;   row.  ice|bolt|water vanilla
        .word   $005f
        .byte   2, OT6_SWORD|OT6_SPEAR ; sand horse: break it before its
                                ;   jaws close (clamp, x5, every turn
                                ;   once alone).  ice|water vanilla
        ; -- the figaro cave and the castle's basements (groups 137-140) --
        .word   $0049
        .byte   2, OT6_BLUNT ; humpty: an egg, cracked.  fire|holy
                                ;   vanilla; absorbs poison
        .word   $004b
        .byte   3, OT6_BLUNT ; cruller: dough, beaten; evade 100 makes
                                ;   its fire|holy vanilla (and its runic
                                ;   fire 2) the real handles
        .word   $00a9
        .byte   3, OT6_SWORD|OT6_SPEAR|OT6_BLUNT ; neckhunter: a
                                ;   reaper, a sword or a spear; death's
                                ;   own shape is a spirit: blunt too
                                ;   (#347).  poison vanilla (bio blaster)
        .word   $00d7
        .byte   4, OT6_SWORD|OT6_BLUNT|OT6_RANGED ; dante: the cave's
                                ;   miniboss-grade body; broken, it cannot
                                ;   counter with L.3 Muddle.  a demon that
                                ;   answers magic with magic: a blow or
                                ;   a shot too.  poison vanilla
        .word   $008b
        .byte   2, OT6_SPEAR|OT6_RANGED ; drop: a blade passes through water;
                                ;   a spear or a shot splashes it.
                                ;   bolt|water vanilla
        ; -- the engine room's tentacles (event group 84, formation 454) --
        ; each absorbs one of the party's elements, so the classes carry
        ; the fight: celes's sword keys three, sabin's fists three, edgar's
        ; pike two
        .word   $011b
        .byte   5, OT6_SWORD|OT6_SPEAR ; tentacle (7000 hp): weak ice|water,
                                ;   absorbs fire
        .word   $013c
        .byte   5, OT6_SWORD|OT6_BLUNT ; tentacle (6000): weak fire, absorbs
                                ;   ice|water
        .word   $013d
        .byte   5, OT6_SPEAR|OT6_BLUNT ; tentacle (5000): no weakness,
                                ;   absorbs bolt|water; not celes's
        .word   $013e
        .byte   5, OT6_SWORD|OT6_BLUNT ; tentacle (4000): no weakness,
                                ;   absorbs earth|water
        ; ---- the world of ruin: edgar to the falcon (the kohlingen
        ; continent, darill's tomb, dullahan, the tomb's monster chest;
        ; docs/design/route-wor-falcon.md section 8) -------------------------
        ; Celes (sword), Sabin (blunt) and Edgar (sword, spear; the
        ; AutoCrossbow's ranged); Setzer joins at Kohlingen with ranged
        ; (Cards, Trump, Dice, Darts).
        ; Special was a common key through v0.50 (guidelines, owner
        ; 2026-10-01): the spirits, the magical and the cursed bodies took
        ; it beside their other keys (six of the twelve; blunt or ranged now).
        ; Vanilla element bits stay.  House curve: 2 trash, 3 tanks, 4
        ; miniboss-grade; Dullahan by bosses-wob's curve.  None of the
        ; random species is met in the WoB; the chest pair's formation 433
        ; is also the 16/256 slot of WoB world group 13, a slot no WoB tile deals.
        ; tools/tests/battle_breakwor_falcon.lua reads them back from the ROM.
        ; -- the kohlingen continent (world groups 45-47) --
        .word   $0089
        .byte   3, OT6_SWORD|OT6_RANGED ; harpiai: a winged woman, a flier
                                ;   (shot down) and a sword.  wind vanilla:
                                ;   sabin's air blade
        .word   $00db
        .byte   2, OT6_SWORD|OT6_BLUNT ; muus: nulls five elements and
                                ;   counters magic with pep up: a fight
                                ;   body, a sword and a blow, so the
                                ;   crossbow does not sweep the muus x3
        .word   $00a7
        .byte   2, OT6_BLUNT|OT6_RANGED ; deep eye: a bolt in the eye;
                                ;   two shields so the autocrossbow cracks
                                ;   six in two sweeps.  a magic eye that
                                ;   sleeps whoever meets its gaze: a blow
                                ;   too.  fire vanilla
        .word   $00d3
        .byte   3, OT6_SWORD|OT6_BLUNT|OT6_RANGED ; bogy: a ghost behind safe with no
                                ;   vanilla weakness, so this row is its
                                ;   only key: a sword for the trio, and
                                ;   setzer's cards: a spirit
        ; -- darill's tomb (groups 149-151): fire on all five, holy on four,
        ; zombie on four, poison absorbed by four --
        .word   $0005
        .byte   3, OT6_SWORD|OT6_BLUNT|OT6_RANGED ; orog: a zombie mass a
                                ;   sword or a blow opens, and cursed
                                ;   flesh (ranged); broken, it neither
                                ;   zombies nor counters.  fire|holy vanilla
        .word   $0010
        .byte   3, OT6_BLUNT|OT6_RANGED ; osteosaur: bones are broken,
                                ;   not cut or stuck (the floor's pierce
                                ;   was wrong); risen bones are cursed
                                ;   (ranged).  fire|holy vanilla
        .word   $006f
        .byte   3, OT6_SWORD|OT6_BLUNT|OT6_RANGED ; powerdemon: the
                                ;   tomb's tank, in all three basements; a
                                ;   demon (a blow and a shot too).  fire|holy vanilla
        .word   $0061
        .byte   4, OT6_SWORD ; mad oscar: the plant is cut; four so the
                                ;   break lands before sour mouth's second
                                ;   turn.  fire vanilla
        .word   $0091
        .byte   2, OT6_SWORD|OT6_RANGED ; exoray: trash behind shell; the
                                ;   autocrossbow sweeps the exoray x3.
                                ;   fire|holy vanilla
        ; -- the grave (event group 85, formation 455) --
        .word   $011c
        .byte   10, OT6_DAGGER|OT6_BLUNT|OT6_RANGED ; dullahan: an armored
                                ;   knight, a dagger through the joints,
                                ;   a blow on the plate; a headless
                                ;   spirit in it (ranged, the third key).
                                ;   fire vanilla; absorbs ice
        ; -- the monster chest beside the save point (event group 116,
        ; formation 433): the narshe whelk's rows grown for the WoR --
        .word   $0101
        .byte   0, $00 ; presenter (the shell): no gauge; hitting
                                ;   the shell is the mistake
        .word   $0135
        .byte   6, OT6_RANGED ; whelk head (the WoR head): the narshe
                                ;   head's row grown; dagger here.  fire vanilla
        ; ---- the world of ruin: terra (mobliz, phunbaba's four records;
        ; docs/design/route-wor-terra.md section 6) ------------------------
        ; One demon, four records.  Vanilla poison stays (edgar's bio
        ; blaster); bolt stays absorbed (his bolt 2/3 are celes's runic).
        ; Fists and daggers open the hide in both of the party's fights; the
        ; last record, where terra fights morphed beside the two the second
        ; bababreath left, takes her blade too.
        .word   $016a
        .byte   0, $00 ; phunbaba 1: terra alone against an
                                ;   invincible demon (ai _362), a loss the
                                ;   story plays on from: no gauge
        .word   $016b
        .byte   4, OT6_BLUNT|OT6_RANGED ; phunbaba 2: the first visit; he
                                ;   flees once hit under 20480 hp (7520 in),
                                ;   a miniboss's budget: four (six never
                                ;   broke in 18 fights, setzer's jackpot
                                ;   ending it first)
        .word   $016c
        .byte   5, OT6_BLUNT|OT6_RANGED ; phunbaba 3: the return; two
                                ;   bababreaths and the end when hit under
                                ;   15360 hp (10640 in); eight never broke
                                ;   in 18 fights
        .word   $016d
        .byte   12, OT6_SWORD|OT6_BLUNT|OT6_RANGED ; phunbaba 4: terra
                                ;   morphed with two of the four, 26000 hp
                                ;   to the kill; sword is her blade's key
        ; ---- the world of ruin: cyan (the plains round zozo, jidoor and
        ; maranda, mt. zozo, the storm dragon; docs/design/route-wor-cyan.md
        ; section 6) -------------------------------------------------------
        ; The plains' six (world groups 48-50, met a step from the falcon)
        ; are vanilla's late-game pool; their vanilla elements stay (ice,
        ; fire, bolt, water).  Mt. zozo's five come in packs and pairs:
        ; cyan's stunner cuts every body at once.
        .word   $005b
        .byte   3, OT6_DAGGER|OT6_BLUNT ; crawler: a shelled crawler; a
                                ;   rod cracks it, a dagger finds the
                                ;   joints.  ice vanilla
        .word   $0099
        .byte   3, OT6_DAGGER|OT6_KATANA ; geckorex: lizard hide.  ice
                                ;   vanilla
        .word   $003b
        .byte   2, OT6_BLUNT ; reach frog: soft; a blow.  ice vanilla
        .word   $00d2
        .byte   3, OT6_KATANA|OT6_BLUNT|OT6_RANGED ; mantodea: cut or crush
                                ;   the scythes; three, so the party breaks
                                ;   it before its battle lands (route-wor-
                                ;   terra 8); relm's brush keys it the day
                                ;   she joins (route-wor-thamasa 4.3).
                                ;   fire vanilla
        .word   $0087
        .byte   3, OT6_SWORD|OT6_DAGGER ; sprinter: a running bird.  bolt
                                ;   vanilla
        .word   $00b0
        .byte   1, OT6_DAGGER|OT6_KATANA|OT6_BLUNT ; spek tor: 250 hp; sword,
                                ;   dagger or blunt.  water vanilla
        .word   $008e
        .byte   2, OT6_DAGGER|OT6_KATANA ; luridan: horned, in herds of three
                                ;   and six.  fire|wind vanilla (cyan's
                                ;   tempest)
        .word   $00f2
        .byte   4, OT6_KATANA|OT6_BLUNT ; borras: the brute; break it before
                                ;   the uppercut.  poison vanilla
        .word   $00dd
        .byte   3, OT6_DAGGER|OT6_KATANA ; punisher.  poison vanilla
        .word   $00c5
        .byte   2, OT6_KATANA|OT6_BLUNT ; scrapper: absorbs poison (vanilla),
                                ;   so the bio blaster heals it beside the
                                ;   punishers
        .word   $0014
        .byte   2, OT6_KATANA|OT6_BLUNT ; ursus: two, so it breaks before it
                                ;   runs.  fire vanilla
        .word   $014b
        .byte   10, OT6_SWORD|OT6_DAGGER|OT6_KATANA ; storm drgn: 42000 hp; katanas cut
                                ;   the hide (cyan's quadra slam chips four
                                ;   a turn), bolt (vanilla) finds it; wind
                                ;   it absorbs (cyan's tempest heals it).
                                ;   10 at the open, and its gauge grows:
                                ;   two more after each break, to 14
                                ;   (Ot6GrowTbl, ot6_break.asm; bosses-wor.md
                                ;   block 6, wt/v052-tg-wor2: 14 flat before)
        ; ---- the world of ruin: narshe (the town, the mines, the moogle
        ; cave, the cliffs, umaro's cave; the ice dragon, tritoch and umaro;
        ; docs/design/route-wor-narshe.md section 4) ------------------------
        ; The party holds sword (terra, celes), katana (cyan), spear (mog)
        ; and fire; blunt arrives with umaro at the end.  Vanilla elements
        ; stay: the arc is ice, and every boss absorbs it and is weak to fire.
        .word   $00f8
        .byte   2, OT6_DAGGER|OT6_KATANA ; red wolf: a wolf, as the wob lobo
        .word   $00ce
        .byte   2, OT6_KATANA|OT6_RANGED ; nastidon: a hide; fire vanilla
        .word   $009c
        .byte   3, OT6_SPEAR ; test rider: the lance-rider; mog's spear
                                ;   unseats it (the recruit's key: before
                                ;   he joins, the town's riders cannot be
                                ;   broken, only worn down).  poison vanilla
        .word   $00c4
        .byte   2, OT6_DAGGER|OT6_KATANA|OT6_RANGED ; wizard: a robed
                                ;   caster, met in the moogle cave before
                                ;   mog, so cyan's katana keys it; dagger for
                                ;   a magical body; celes's runic eats its
                                ;   whole list.  bolt|poison vanilla
        .word   $00da
        .byte   1, OT6_DAGGER|OT6_RANGED ; psychot: floats; absorbs fire
                                ;   (vanilla), the one body here fire heals;
                                ;   ice vanilla
        .word   $00e7
        .byte   2, OT6_SPEAR|OT6_RANGED ; mag roader (ice): a wheel, punctured
                                ;   or crushed
        .word   $00f3
        .byte   2, OT6_SPEAR|OT6_RANGED ; mag roader (fire): the same body
        .word   $00c9
        .byte   1, OT6_SPEAR|OT6_KATANA ; poppers: in fours.  fire vanilla
        .word   $00cd
        .byte   2, OT6_SPEAR|OT6_KATANA ; kiwok: a bird.  ice vanilla
        .word   $00c6
        .byte   3, OT6_SPEAR|OT6_RANGED ; ceritops: horned and plated, the
                                ;   cave's tank.  fire vanilla; absorbs bolt
        .word   $00b4
        .byte   2, OT6_KATANA ; anemone: a plant.  fire|bolt vanilla;
                                ;   absorbs bolt and water (its bolt
                                ;   weakness never applies)
        .word   $009e
        .byte   2, OT6_SPEAR|OT6_RANGED ; tomb thumb: a cursed body (ranged
                                ;   for cursed bodies).  bolt|water vanilla
        .word   $0054
        .byte   4, OT6_KATANA|OT6_RANGED ; pug: the rare one in umaro's cave,
                                ;   miniboss-grade.  fire|bolt vanilla
        .word   $00ff
        .byte   4, OT6_KATANA|OT6_RANGED ; pugs: the same body, the chest in
                                ;   umaro's cave (event group 152); the
                                ;   split gave it the pug's other halves
        .word   $0110
        .byte   6, OT6_SWORD|OT6_SPEAR ; umaro: 17200 hp; break him before
                                ;   his green cherry (under 10240 hp).
                                ;   fire|poison vanilla; absorbs ice
        .word   $0144
        .byte   10, OT6_SWORD|OT6_SPEAR|OT6_KATANA ; tritoch (the world of ruin's
                                ;   record: only battle 119 reaches it;
                                ;   $0114/$0115 stay shieldless below):
                                ;   30000 hp, def 254, so a katana and the
                                ;   spear chip what they barely hurt; fire
                                ;   (vanilla) burns it; absorbs ice
        .word   $0149
        .byte   6, OT6_SPEAR|OT6_RANGED ; ice dragon: 24400 hp; mog's spear
                                ;   is the class key, fire (vanilla)
                                ;   everyone's; absorbs ice.  six, not the
                                ;   plan's ten: with only the spear and
                                ;   fire keying it, ten held the break off
                                ;   long enough for absolute 0 to wear the
                                ;   party down (route-wor-narshe.md 11.4)
        ; ---- the world of ruin: jidoor and thamasa (owzer's house and
        ; chadarnook, the plains, the fanatics' tower; the holy dragon and
        ; magimaster; docs/design/route-wor-thamasa.md section 4) ---------
        ; Into owzer's the party holds sword (terra, celes), katana (cyan),
        ; fire, holy (terra's pearl), ice/bolt/poison (celes's tritoch); relm
        ; and strago add blunt.  Vanilla elements stay.
        .word   $00cc
        .byte   1, OT6_DAGGER|OT6_KATANA ; vindr: a bird that dodges blades
                                ;   (evade 90): fire (vanilla) is the key
                                ;   that lands
        .word   $00ad
        .byte   2, OT6_KATANA|OT6_BLUNT ; souldancer: a dancing spirit.
                                ;   poison vanilla
        .word   $0092
        .byte   3, OT6_DAGGER|OT6_RANGED ; crusher: the house's tank; no sword or
                                ;   katana keys it, fire (vanilla) does
        .word   $0077
        .byte   1, OT6_DAGGER|OT6_KATANA ; wild cat: in fours.  fire|water
                                ;   vanilla
        .word   $0009
        .byte   2, OT6_KATANA|OT6_BLUNT ; dahling: a painting; celes's
                                ;   runic eats its ice 2 and bolt 2.  poison
                                ;   vanilla
        .word   $0033
        .byte   2, OT6_KATANA ; nightshade: a painted flower.  fire
                                ;   vanilla; absorbs water
        .word   $0050
        .byte   4, OT6_KATANA|OT6_BLUNT ; still life: the basement's
                                ;   miniboss painting.  fire vanilla
        .word   $011e
        .byte   0, $00 ; chadarnook (the goddess): hitting her is
                                ;   the fight's mistake, so no gauge
        .word   $0148
        .byte   6, OT6_SPEAR|OT6_KATANA ; chadarnook (the demon): the
                                ;   swords, with fire and pearl (vanilla
                                ;   fire|holy); absorbs bolt
        .word   $002b
        .byte   2, OT6_DAGGER|OT6_BLUNT ; harpy: thamasa's plain; relm's
                                ;   brush
        .word   $008a
        .byte   3, OT6_DAGGER|OT6_BLUNT ; gloomshell: a shell, strago's rod.
                                ;   ice vanilla
        .word   $00d4
        .byte   3, OT6_SWORD|OT6_BLUNT ; prussian: a bear
        ; The fanatics' tower is magic-only (battle switch $38): only spells
        ; chip, on a weakness or by ot6's break.  The species meet no class
        ; on this arc; blunt, the magical body's key, stands for the few
        ; places outside the tower they appear.  L.20 and L.70 start with
        ; reflect: quake (earth, added in Ot6ElemAddTbl) reaches them.
        .word   $0132
        .byte   1, OT6_BLUNT ; l.10 magic: fire|holy vanilla
        .word   $0130
        .byte   2, OT6_BLUNT ; l.20 magic: reflect; +earth
        .word   $0125
        .byte   2, OT6_BLUNT ; l.30 magic: poison vanilla; absorbs holy
        .word   $012b
        .byte   2, OT6_BLUNT ; l.40 magic: bolt vanilla
        .word   $0133
        .byte   2, OT6_BLUNT ; l.50 magic: fire|holy vanilla
        .word   $0139
        .byte   3, OT6_BLUNT ; l.60 magic: fire vanilla; absorbs ice
        .word   $0143
        .byte   3, OT6_BLUNT ; l.70 magic: reflect; +earth; ice|water
                                ;   vanilla, absorbs fire
        .word   $0163
        .byte   3, OT6_BLUNT ; l.80 magic: poison vanilla
        .word   $0164
        .byte   0, $00 ; l.90 magic: reflect and nulls holy, earth,
                                ;   water: nothing the party casts reaches
                                ;   a weakness, so no gauge and full damage
        .word   $0055
        .byte   0, $00 ; magic urn: a gift, not a fight
        .word   $0024
        .byte   6, OT6_BLUNT ; white drgn (the holy dragon): no
                                ;   weakness and no reflect: ot6's break is
                                ;   its key
        .word   $0166
        .byte   8, OT6_BLUNT ; magimaster: his wall's one weakness
                                ;   (wallchange), or ot6's break
        ; ---- the world of ruin: the phoenix cave (locke; the red dragon;
        ; doom gaze in the sky on the way; docs/design/route-wor-locke.md
        ; section 3) ------------------------------------------------------
        ; The cave splits the party: party 1 (terra, strago, sabin, cyan)
        ; holds sword, katana, blunt, fire, holy, wind and water but no
        ; ice; party 2 (celes, relm, mog, umaro) holds the cave's vanilla
        ; key, ice, with sword, spear and blunt.  Nearly every species
        ; here is weak to ice and drinks fire, so each row gives party 1 a
        ; key of its own: holy on the casters and the phantom, a class on
        ; the beasts.  Vanilla elements stay.
        .word   $00bc
        .byte   2, OT6_BLUNT ; phase: a phantom; +holy (Ot6ElemAddTbl)
                                ;   beside its ice: the key for the half
                                ;   with no ice.  absorbs fire
        .word   $00bf
        .byte   2, OT6_DAGGER|OT6_KATANA ; parasoul: cut or puncture the
                                ;   canopy.  ice vanilla; absorbs fire
        .word   $00f1
        .byte   2, OT6_SWORD|OT6_BLUNT ; necromancr: a robed caster;
                                ;   celes's runic eats its doom and flare.
                                ;   fire|holy vanilla
        .word   $00f7
        .byte   2, OT6_SPEAR|OT6_BLUNT ; trixter: a fire imp; mog's spear
                                ;   for the half with no holy.  holy vanilla
        .word   $00ec
        .byte   3, OT6_SPEAR|OT6_KATANA ; aquila: a bird, the cave's rare
                                ;   killer (flap).  ice vanilla
        .word   $00e2
        .byte   4, OT6_SPEAR|OT6_BLUNT ; chaos drgn: a dragon with no
                                ;   armour (def 5).  ice vanilla
        .word   $00e9
        .byte   2, OT6_KATANA ; sea flower: a plant, in fives.  ice|bolt
                                ;   vanilla; absorbs fire|water
        .word   $0093
        .byte   1, OT6_BLUNT ; uroburos: 50 hp behind defence 252; one
                                ;   blow of a rod breaks it.  ice vanilla
        .word   $0153
        .byte   8, OT6_SPEAR ; red dragon: 30000 hp; mog's spear between
                                ;   the scales, celes's ice; ice|water
                                ;   vanilla, absorbs fire.  8, not the
                                ;   floor's 6 (bosses-wor.md block 14,
                                ;   wt/v052-tg-wor2): at 6 the line's
                                ;   driver broke it in 4 actions
        .word   $011d
        .byte   8, OT6_SPEAR|OT6_RANGED ; doom gaze: the eye in the sky,
                                ;   met on the falcon's deck on the way and
                                ;   fled (v0.34 fights it).  fire|holy
                                ;   vanilla; absorbs ice|poison
        ; ---- the world of ruin: the veldt cave (gau; the srbehemoth;
        ; docs/design/route-wor-gau.md section 3) --------------------------
        ; The four who walk it (terra, celes, relm, gau) hold sword
        ; (celes), dagger (terra's knife), blunt (relm's rod, gau's hands)
        ; and fire; every body here but rhyos drinks or nulls one of
        ; celes's spells (ice, poison).  The rows key blunt (#581), so gau's
        ; hands and his beasts' physical turns break what celes's ice heals.
        .word   $008f
        .byte   3, OT6_DAGGER|OT6_BLUNT ; toe cutter: a scythed shell; crack
                                ;   or puncture it.  fire|wind vanilla;
                                ;   absorbs ice
        .word   $007e
        .byte   4, OT6_DAGGER|OT6_BLUNT ; rhyos: an armoured horn (def 150), the
                                ;   cave's rare body; no element
        .word   $00bb
        .byte   3, OT6_KATANA|OT6_BLUNT ; allo ver: bones in the monster
                                ;   chest; doom and condemned.  fire|holy
                                ;   vanilla; absorbs poison
        .word   $0119
        .byte   6, OT6_DAGGER|OT6_BLUNT ; srbehemoth: the dead beast at
                                ;   the dog's master; horn and bone.
                                ;   fire|poison vanilla (gau's were-rat);
                                ;   absorbs ice (celes's runic, not her
                                ;   spells)
        ; ---- the world of ruin: the veldt (gau; route-wor-gau.md section
        ; 3) -------------------------------------------------------------
        ; The Veldt deals every formation the save has fought; these fourteen
        ; World of Balance bodies rode the floor and the play met them there
        ; (the sweeps' [key] lines, met.txt).  Each kept the floor's
        ; shields and class and gained one from its body; #566 then split
        ; each of the two in two, by the parties the route met them with.
        .word   $0013
        .byte   2, OT6_SWORD|OT6_DAGGER ; were-rat; TERRA's knife alone, her sword when BANON's
                                ;   party returns (opening.md 2).  fire vanilla; absorbs poison
        .word   $0017
        .byte   2, OT6_SWORD|OT6_DAGGER ; leafer, the first body on the world map; two daggers
                                ;   meet it, so it takes one (Dagger is no child of v0.50's
                                ;   slash|bludgeon) (opening.md 4).  fire|water vanilla; absorbs
                                ;   ice
        .word   $001b
        .byte   2, OT6_SWORD|OT6_BLUNT ; vomammoth; every moogle squad holds a flail or a brush,
                                ;   two of the three a sword (opening.md 3).  fire vanilla
        .word   $0028
        .byte   2, OT6_DAGGER|OT6_RANGED ; dark wind, a flier: the point or the bolt (the
                                ;   fliers' rule) (opening.md 4).  fire vanilla
        .word   $0042
        .byte   3, OT6_DAGGER|OT6_RANGED ; m-tekarmor; the knives and the AutoCrossbow's sweep,
                                ;   his first fight (opening.md 5).  bolt vanilla; poison an ot6
                                ;   add
        .word   $004d
        .byte   2, OT6_SWORD|OT6_DAGGER ; repo man; the body her Fire does not key, so the knife
                                ;   must (opening.md 2).  poison vanilla
        .word   $005d
        .byte   2, OT6_DAGGER ; areneid; through v0.50 two daggers had no key at all on the
                                ;   x3 pack (slash|bludgeon, ice|water); Dagger is no child of those,
                                ;   and its three elements leave one cell (opening.md 4).
                                ;   ice|water vanilla; poison an ot6 add
        .word   $0018
        .byte   3, OT6_DAGGER|OT6_BLUNT ; stray cat: SABIN alone holds only Blunt (his
                                ;   MetalKnuckle slashed through v0.50), so it takes it; Blunt is
                                ;   no child of slash|pierce (opening.md 10c).  poison an ot6 add
        .word   $0029
        .byte   3, OT6_KATANA|OT6_RANGED ; beakor, a flier: the katana or a thrown star; the one
                                ;   body east of the Lete SABIN alone cannot key (opening.md
                                ;   10c).  fire vanilla
        .word   $002f
        .byte   3, OT6_DAGGER|OT6_BLUNT ; crasshoppr: fists, or SHADOW's blade (opening.md 10c).
                                ;   fire|wind vanilla
        .word   $004f
        .byte   3, OT6_KATANA|OT6_RANGED ; bomb: the katana or a star; not fists, not Fire
                                ;   (opening.md 10c).  ice|water vanilla; absorbs fire
        .word   $005a
        .byte   3, OT6_KATANA|OT6_BLUNT ; ghost (the forest): the katana, the fists, AuraBolt's
                                ;   holy (opening.md 10c).  fire|holy vanilla; absorbs poison
        .word   $0076
        .byte   3, OT6_KATANA|OT6_BLUNT ; rhobite: SABIN's fists alone, CYAN's katana later
                                ;   (opening.md 10c).  water vanilla
        .word   $00a2
        .byte   3, OT6_DAGGER|OT6_KATANA ; poplium: the katana, or SHADOW's blade (opening.md
                                ;   10c).  fire|holy vanilla; absorbs poison
        ; ---- the world of ruin: the zone eater's belly (gogo; route-wor-
        ; gogo.md section 3) -----------------------------------------------
        ; The four who walk it (terra, celes, relm, strago) hold dagger
        ; (terra's), sword (celes), blunt (the two rods), fire and
        ; holy (terra) and ice (celes), and no bolt or poison: the bodies
        ; weak only to those (ogor, tap dancer) take a class, and each row
        ; keys two of the four.  Vanilla elements stay.
        .word   $00dc
        .byte   3, OT6_KATANA|OT6_BLUNT ; karkass: a carcass; break the
                                ;   bones.  fire|holy vanilla; absorbs poison
        .word   $007d
        .byte   3, OT6_DAGGER|OT6_BLUNT ; wart puck: a warty imp.  fire
                                ;   vanilla
        .word   $0068
        .byte   3, OT6_SWORD|OT6_DAGGER ; ogor: an ogre's hide.  bolt|poison
                                ;   vanilla, which the four lack
        .word   $00f0
        .byte   2, OT6_SWORD|OT6_BLUNT ; tap dancer: a dancer; muddles.
                                ;   poison vanilla, which the four lack
        .word   $0067
        .byte   3, OT6_DAGGER|OT6_BLUNT ; covert: a ninja (evade 50);
                                ;   pinned or crushed.  holy vanilla (pearl)
        .word   $00fa
        .byte   3, OT6_SWORD ; woolly: shear the wool.  fire vanilla;
                                ;   absorbs ice, bolt, poison, wind, earth,
                                ;   water
        .word   $0171
        .byte   0, $00 ; zone eater: the island's only body, and
                                ;   the fight is to be eaten (engulf takes
                                ;   the party to gogo); striking it is the
                                ;   mistake, so no gauge
        ; ---- the world of ruin: ebot's rock (strago's hidon, gogo's first
        ; area; route-wor-gogo.md section 3) ------------------------------
        ; Strago, relm, gogo and terra walk it: blunt (the rods), dagger
        ; (terra's), fire and holy.  It is strago's quest, so every
        ; body takes his rod (blunt) beside a key of its own; gogo's
        ; mimic copies whichever key was just struck.  Vanilla elements stay.
        .word   $0069
        .byte   2, OT6_BLUNT|OT6_RANGED ; warlock: a robed caster (mdef
                                ;   225).  bolt|poison vanilla
        .word   $0074
        .byte   2, OT6_SPEAR|OT6_BLUNT ; slatter: a shelled crawler; holy
                                ;   vanilla
        .word   $009a
        .byte   2, OT6_KATANA|OT6_BLUNT ; cluck: a bird.  ice vanilla;
                                ;   absorbs poison
        .word   $00a5
        .byte   2, OT6_DAGGER|OT6_BLUNT ; eland: an antelope.  bolt vanilla
        .word   $00b5
        .byte   2, OT6_DAGGER|OT6_BLUNT ; hipocampus: a sea horse.
                                ;   fire|holy vanilla; absorbs poison
        .word   $0070
        .byte   3, OT6_BLUNT|OT6_RANGED ; displayer: an eye.  fire|holy
                                ;   vanilla; absorbs poison
        .word   $00c8
        .byte   3, OT6_KATANA|OT6_BLUNT ; opinicus: a griffin.  fire|holy
                                ;   vanilla; absorbs poison
        .word   $0123
        .byte   6, OT6_DAGGER|OT6_BLUNT ; hidon: strago's old foe;
                                ;   fire|holy|earth vanilla, absorbs poison
        .word   $0126
        .byte   2, OT6_KATANA|OT6_BLUNT ; hidonite (poison claw): earth
                                ;   vanilla; absorbs poison
        .word   $0160
        .byte   2, OT6_KATANA|OT6_BLUNT ; hidonite (confuclaw): reflect,
                                ;   and drinks every element: a weapon only
        .word   $0161
        .byte   2, OT6_DAGGER|OT6_BLUNT ; hidonite (zombi claw): fire|holy
                                ;   vanilla; absorbs poison
        .word   $0162
        .byte   2, OT6_BLUNT ; hidonite (mega claw): safe, and weak to
                                ;   every element
        ; ---- the world of ruin: the opera house (the dirt dragon;
        ; route-wor-gogo.md section 3) --------------------------------------
        .word   $014c
        .byte   6, OT6_DAGGER|OT6_BLUNT ; dirt drgn: an earth dragon; the
                                ;   floor's pierce (dagger) and a rod's blow.
                                ;   wind|water vanilla (strago's aqua rake)
        ; ---- the world of ruin: the plain west of doma castle (world group
        ; 52; route-wor-dreams.md section 3): its other bodies' rows are the
        ; cyan arc's ----------------------------------------------------------
        .word   $0034
        .byte   3, OT6_KATANA|OT6_RANGED ; tumbleweed: a dry bush; cut it or
                                ;   crush it.  fire vanilla; absorbs water
        ; ---- the world of ruin: cyan's dream (route-wor-dreams.md section
        ; 3) -------------------------------------------------------------------
        ; Terra, celes and relm walk it (cyan is the dream's): sword (the two
        ; blades), blunt (relm's rod), fire, ice, bolt and holy.  Terra
        ; walks the dreamscape alone until the stooges run, so every body
        ; there took her blade or her fire (a katana's now, on some rows).
        .word   $00be
        .byte   3, OT6_SWORD|OT6_KATANA ; barb-e: a dream's siren; a sword
                                ;   or a katana.  poison vanilla
        .word   $00ab
        .byte   2, OT6_SWORD|OT6_RANGED ; critic: a shrieking bird
        .word   $0085
        .byte   3, OT6_SPEAR|OT6_RANGED ; allosaurus: a dinosaur's hide.
                                ;   fire|holy vanilla (terra's fire)
        .word   $00b1
        .byte   2, OT6_KATANA ; parasite: a soft crawler.  fire vanilla
        .word   $00ac
        .byte   3, OT6_BLUNT|OT6_RANGED ; pan dora: a jar; break it.
                                ;   fire|holy vanilla; absorbs poison
        .word   $000a
        .byte   2, OT6_BLUNT|OT6_RANGED ; rain man: a storm spirit.
                                ;   ice|holy|water vanilla (celes's ice)
        .word   $0004
        .byte   3, OT6_SWORD|OT6_KATANA ; samurai: a swordsman of the
                                ;   dream's war; steel answers steel.
                                ;   poison vanilla
        .word   $001e
        .byte   3, OT6_KATANA|OT6_RANGED ; suriander: a ghostly beast.  holy
                                ;   vanilla
        ; the cave below the dream's train: the three ride magitek armor
        ; there (_cb93bf), whose rows are the beams (fire, bolt, ice) and
        ; terra's tek missile (ranged); every body is weak to bolt vanilla,
        ; so the bolt beam breaks them all
        .word   $009d
        .byte   3, OT6_RANGED ; plutoarmor: an armored rider; the
                                ;   missile hits it.  bolt|water vanilla
        .word   $0095
        .byte   2, OT6_SPEAR|OT6_RANGED ; sky cap: a flying cap.
                                ;   bolt|wind|water vanilla
        .word   $00fe
        .byte   4, OT6_SPEAR|OT6_RANGED ; io: a war machine.  bolt|holy|
                                ;   water vanilla; nulls poison|wind|earth
        ; the dream stooges (event battle 90): each takes another pair, and
        ; the three together hold every key but a dagger
        .word   $011f
        .byte   4, OT6_KATANA|OT6_RANGED ; curley: ice|water vanilla;
                                ;   absorbs fire
        .word   $0120
        .byte   4, OT6_SPEAR|OT6_RANGED ; larry: fire vanilla; absorbs
                                ;   ice|wind
        .word   $0121
        .byte   4, OT6_SWORD|OT6_BLUNT ; moe: no weakness; absorbs bolt
        ; wrexsoul (event battle 92): a composite of the war's spirits
        .word   $0122
        .byte   6, OT6_KATANA|OT6_BLUNT ; wrexsoul: a katana or a brush.
                                ;   ice vanilla; absorbs fire|holy
        .word   $0167
        .byte   2, OT6_BLUNT ; soulsaver: a soul; the brush, or celes's
                                ;   ice (vanilla); absorbs fire|holy
        ; ---- the world of ruin: the ancient castle (route-wor-dreams.md
        ; section 3) ---------------------------------------------------------
        ; Every body wears reflect and most have mdef 250: spells bounce
        ; and steel decides.  Cyan comes back from his dream with every
        ; swdtech, and his katana keys every body here.
        .word   $00a6
        .byte   2, OT6_KATANA|OT6_RANGED ; enuo: a slime.  holy vanilla
        .word   $006d
        .byte   3, OT6_SPEAR|OT6_KATANA ; goblin: holy vanilla
        .word   $0057
        .byte   3, OT6_KATANA|OT6_RANGED ; figaliz: a lizard.  ice vanilla
        .word   $0045
        .byte   4, OT6_KATANA|OT6_RANGED ; lethal wpn: a machine; cut its
                                ;   cables or crush it.  bolt|water vanilla
        .word   $0051
        .byte   3, OT6_KATANA|OT6_RANGED ; boxed set: an empty armor.  holy
                                ;   vanilla
        .word   $0152
        .byte   6, OT6_SPEAR|OT6_KATANA ; blue drgn: a water dragon's
                                ;   scales.  bolt vanilla; absorbs water
        ; the two monster boxes (#487; met nowhere else: event groups 113
        ; and 95)
        .word   $0138
        .byte   6, OT6_KATANA|OT6_RANGED ; master pug (the cave's box, 401
                                ;   (58,43)): the pugs' row.  no weakness
                                ;   vanilla, and wallchange moves the one
                                ;   it takes; absorbs water
        .word   $0124
        .byte   6, OT6_SPEAR|OT6_KATANA ; katanasoul (the castle's box, 406
                                ;   (10,17)): a swordsman's ghost; steel
                                ;   answers steel: katana and spear.
                                ;   poison vanilla
        ; ---- the world of ruin: the colosseum's own bodies (route-wor-
        ; colosseum.md section 3) ----------------------------------------------
        ; One fighter, sent by the player, auto-battles each; siegfried and
        ; chupon are met nowhere else, and $07f is also the veldt cave's
        ; second srbehemoth (its first body's change_battle 424,
        ; ai_script.asm).  The fighter's weapon is the key a player chooses
        ; by choosing who fights.  Vanilla elements stay.
        .word   $0037
        .byte   6, OT6_SPEAR|OT6_KATANA ; siegfried (the impostor): a
                                ;   swordsman; steel answers steel.  weak to
                                ;   every element vanilla
        .word   $0040
        .byte   0, $00 ; chupon (the colosseum's): the wager the
                                ;   colosseum will not take; it sneezes the
                                ;   fighter out, so no gauge
        .word   $007f
        .byte   6, OT6_SPEAR|OT6_RANGED ; srbehemoth (the undead one): the
                                ;   dead beast, as the veldt cave's; a dagger
                                ;   or a rod.  fire|holy vanilla; absorbs poison
        ; ---- the world of ruin: the side trips by the falcon (route-wor-side-
        ; trips.md section 2) --------------------------------------------------
        ; The Cactrot desert beside Maranda (world group 111) and the dinosaur
        ; forest north of Gau's father's house (world group 54).  The cabin
        ; seats three blades, SHADOW's blade (dagger) and his throw
        ; (ranged, his skeans fire, water and bolt); vanilla elements stay.
        ; The desert keys a katana or his throw; the forest's hide wants a
        ; dagger, his throw or the mages' ice.
        .word   $003e
        .byte   2, OT6_KATANA|OT6_RANGED ; hoover: a soft sand-eater; cut it
                                ;   or crush it.  ice|water vanilla (shadow's
                                ;   water edge); it answers every hit with
                                ;   sand storm, so few hits that chip win:
                                ;   two, so the break comes before the
                                ;   counters pile up (four: 42 deaths in
                                ;   36 fights; two: 22)
        .word   $004c
        .byte   1, OT6_RANGED ; cactrot: 3 hp under evade 250: a hit that
                                ;   lands does 1, and 0 while it shields, so
                                ;   the break is the kill.  shadow's throw
                                ;   (ranged) or ice|water (vanilla)
        .word   $0027
        .byte   3, OT6_DAGGER|OT6_RANGED ; tyranosaur: a dinosaur's hide, as
                                ;   the allosaurus's; a dagger or a shot, not
                                ;   a sword.  three, so the pair's break
                                ;   lands before its second meteor (four
                                ;   lost the pair 1 in 3).  ice vanilla
        .word   $0026
        .byte   6, OT6_DAGGER|OT6_RANGED ; brachosaur: that hide on a
                                ;   46050-hp body; a break holds its turns,
                                ;   ultima among them.  ice vanilla
        ; ---- the world of ruin: kefka's tower (route-wor-kefka-tower.md
        ; section 3) ---------------------------------------------------------
        ; Three parties, each a carrier beside the bench.  The tower is two
        ; places: the empire's factory (maps 292, 352, 409, 410, 329, 355:
        ; the machines, weak to bolt and water vanilla) and its ruins (the
        ; beasts, the dead and the court).  The machines turn swords,
        ; katanas and blows: a spear or a shot finds their joints, so the
        ; bench carries there, and the carriers' blades want Bolt.  The
        ; statues are magic made stone: each takes the cards or the throws
        ; and one other hand: a katana, a spear and a blow between them.
        ; Vanilla elements stay.
        ; map 334, 287, 303, 338, 339: the tower's first floors
        .word   $0084
        .byte   3, OT6_DAGGER|OT6_BLUNT ; brontaur: a horned beast's hide,
                                ;   as the dinosaurs'.  ice vanilla
        .word   $00b7
        .byte   3, OT6_KATANA|OT6_BLUNT ; evil oscar: a cursed flower; a katana
                                ;   or a brush.  fire vanilla; absorbs
                                ;   every other element
        .word   $0080
        .byte   2, OT6_SPEAR|OT6_KATANA ; vectaur: a soft insect body in a
                                ;   pack of four.  ice|water vanilla
        .word   $00e0
        .byte   3, OT6_DAGGER|OT6_BLUNT ; gtbehemoth: horn and bone, as the
                                ;   srbehemoth's; three, so the break can
                                ;   hold its meteor (the tyranosaur's count)
        ; map 304, 354, 331: the court and the dead
        .word   $000d
        .byte   3, OT6_BLUNT|OT6_RANGED ; dark force: a floating curse.
                                ;   holy vanilla
        .word   $00bd
        .byte   3, OT6_SWORD|OT6_DAGGER ; outsider: a knife-thrower; steel
                                ;   answers steel.  holy vanilla
        .word   $006a
        .byte   3, OT6_KATANA|OT6_RANGED ; madam: a sorceress.  poison
                                ;   vanilla
        .word   $0007
        .byte   3, OT6_KATANA|OT6_BLUNT ; retainer: a knight in plate.
                                ;   poison vanilla
        .word   $00c1
        .byte   2, OT6_KATANA|OT6_RANGED ; hemophyte: a blood plant
        .word   $00fb
        .byte   3, OT6_SWORD|OT6_DAGGER ; veteran: an old soldier
        .word   $00f9
        .byte   3, OT6_BLUNT|OT6_RANGED ; didalos: a bone demon.  fire|holy
                                ;   vanilla; absorbs poison
        .word   $0016
        .byte   4, OT6_SPEAR|OT6_RANGED ; steroidite: a brute's hide.  holy
                                ;   vanilla
        .word   $0056
        .byte   1, OT6_KATANA|OT6_RANGED ; mover: 120 hp; the break is the
                                ;   kill.  absorbs poison
        ; map 294, 295, 293: the beasts of the ruins
        .word   $0025
        .byte   4, OT6_SPEAR|OT6_BLUNT ; doom drgn: a dark dragon; a
                                ;   dagger or the brush.  no weakness vanilla
        .word   $00e4
        .byte   3, OT6_BLUNT|OT6_RANGED ; vectagoyle: a stone gargoyle;
                                ;   crush it.  no weakness vanilla
        .word   $009b
        .byte   3, OT6_DAGGER|OT6_KATANA ; land worm: a soft body.  ice
                                ;   vanilla; absorbs earth
        ; the factory: the machines (bolt|water vanilla on every one)
        .word   $00fd
        .byte   2, OT6_SPEAR|OT6_RANGED ; ironhitman
        .word   $00d9
        .byte   3, OT6_SPEAR|OT6_RANGED ; dueller
        .word   $00ea
        .byte   4, OT6_SPEAR|OT6_RANGED ; fortis: a walking tank
        .word   $00ed
        .byte   2, OT6_SPEAR|OT6_RANGED ; junk
        .word   $00f6
        .byte   3, OT6_SPEAR|OT6_RANGED ; innoc
        .word   $0105
        .byte   4, OT6_SPEAR|OT6_RANGED ; prometheus
        .word   $00fc
        .byte   2, OT6_SPEAR|OT6_RANGED ; sky base
        .word   $00a1
        .byte   4, OT6_SPEAR|OT6_RANGED ; scullion: 27000 hp
        ; the bosses
        .word   $010c
        .byte   6, OT6_SPEAR|OT6_RANGED ; inferno (event battle 114, map
                                ;   410): the factory's engine.  bolt
                                ;   vanilla; absorbs fire
        .word   $0142
        .byte   3, OT6_DAGGER|OT6_KATANA ; striker: inferno's arm.  fire
                                ;   vanilla; absorbs ice
        .word   $0141
        .byte   3, OT6_KATANA|OT6_BLUNT ; rough: inferno's other arm.  ice
                                ;   vanilla; absorbs bolt
        .word   $0112
        .byte   10, OT6_SPEAR|OT6_RANGED ; guardian (event battle 140, map
                                ;   291; met nowhere else: battle 76 is
                                ;   never called): the palace's machine,
                                ;   fought at last.  bolt|water vanilla
        .word   $0127
        .byte   10, OT6_KATANA|OT6_RANGED ; doom (event battle 98): the
                                ;   demon statue.  holy vanilla; absorbs
                                ;   ice|poison
        .word   $0128
        .byte   8, OT6_SPEAR|OT6_RANGED ; goddess (event battle 99): no
                                ;   weakness vanilla; absorbs bolt|holy
        .word   $0129
        .byte   8, OT6_BLUNT|OT6_RANGED ; poltrgeist (event battle 100): a
                                ;   ghost in stone.  poison vanilla;
                                ;   absorbs fire|wind
        .word   $017d
        .byte   10, OT6_SPEAR|OT6_KATANA ; atma (event battle 112, map 331):
                                ;   the atmaweapon's rematch; katana here.
                                ;   no weakness vanilla; absorbs five
        .word   $0150
        .byte   6, OT6_SPEAR|OT6_KATANA ; gold drgn (event battle 135, map
                                ;   335): a storm dragon's scales.  water
                                ;   vanilla; absorbs bolt
        .word   $0151
        .byte   6, OT6_BLUNT|OT6_RANGED ; skull drgn (event battle 136, map
                                ;   354): bone and a curse.  fire|holy
                                ;   vanilla; absorbs poison
        ; ---- the end: kefka's battle (route-wor-the-end.md section 2) ------
        ; Battle 101 is four formations in one fight, met by whoever the
        ; order menu puts in front: each tier between its bodies takes
        ; every one of the six classes, and so does Kefka.  Vanilla
        ; elements stay.
        ; formation 471: the arms and the face
        .word   $0157
        .byte   6, OT6_SPEAR|OT6_BLUNT ; short arm: a machine's arm; a
                                ;   dagger and a rod's blow.  water vanilla
        .word   $0158
        .byte   6, OT6_SWORD|OT6_DAGGER|OT6_KATANA ; long arm: a claw on sinew; cut
                                ;   it.  wind vanilla
        .word   $0159
        .byte   8, OT6_BLUNT|OT6_RANGED ; face: magic made stone, as the
                                ;   statues.  fire vanilla; nulls earth
        ; formation 512: the four figures
        .word   $015d
        .byte   6, OT6_SWORD|OT6_BLUNT ; hit: a warrior in plate.  poison
                                ;   vanilla
        .word   $015a
        .byte   6, OT6_DAGGER|OT6_KATANA ; tiger: a beast's hide.  ice
                                ;   vanilla; absorbs earth
        .word   $015b
        .byte   6, OT6_SPEAR|OT6_RANGED ; tools: a machine, as the
                                ;   factory's.  bolt vanilla
        .word   $015c
        .byte   8, OT6_KATANA|OT6_RANGED ; magic: a sorceress, as the
                                ;   madam.  earth vanilla
        ; formation 513: the lady and the sleeper
        .word   $015e
        .byte   3, OT6_SWORD|OT6_DAGGER|OT6_SPEAR|OT6_KATANA|OT6_RANGED ; girl: 9999 hp; absorbs every
                                ;   element, so steel is the way in, and a
                                ;   break holds the life 2 she casts on the
                                ;   sleeper when she stands alone
        .word   $015f
        .byte   8, OT6_BLUNT|OT6_RANGED ; sleep: stone asleep.  no
                                ;   weakness vanilla
        ; formation 514
        .word   $012a
        .byte   16, OT6_SWORD|OT6_DAGGER|OT6_SPEAR|OT6_KATANA|OT6_BLUNT|OT6_RANGED ; kefka:
                                ;   four of the six find him, and the most
                                ;   shields of any boss (storm drgn 14).
                                ;   no weakness vanilla; nulls poison
        ; ---- the world of balance: the event fights the design audit
        ; found on the floor (docs/design/break-coverage-wob.md sections
        ; 13-17; battle_breakwob_events checks them in the ROM).  Vanilla
        ; elements stay; the house curve as above.
        ; -- the lete river's raft (event battles 7 and 8): terra's
        ; sword, edgar's pike, banon's rod (sabin's fists key none here);
        ; each of the three keys two of the three, terra's fire all three --
        .word   $0022
        .byte   2, OT6_SWORD|OT6_RANGED ; pterodon, a flier: the blades or the bolt (opening.md
                                ;   9).  fire vanilla
        .word   $0038
        .byte   2, OT6_BLUNT|OT6_RANGED ; nautiloid: a bolt in its mouth or a blow on the shell
                                ;   (opening.md 9).  fire|bolt vanilla; absorbs water
        .word   $0039
        .byte   2, OT6_SWORD|OT6_BLUNT ; exocite: the blades, the fists, BANON's rod (opening.md
                                ;   9).  fire|bolt vanilla; absorbs water
        ; -- the narshe caves' sparkle trap (map 49, battle 38): the same
        ; three; one spirit to each hand, terra's fire to all, and the
        ; bio blaster heals them --
        .word   $0060
        .byte   2, OT6_SWORD|OT6_RANGED ; dark side (the checkpoint's trap): the blades or the
                                ;   bolt, not the rod (opening.md 10a).  fire|holy vanilla;
                                ;   absorbs poison
        .word   $00b6
        .byte   2, OT6_BLUNT|OT6_RANGED ; spectre (the trap): BANON's rod, EDGAR's bolts
                                ;   (opening.md 10a).  fire|holy vanilla; absorbs poison
        .word   $00cf
        .byte   1, OT6_BLUNT|OT6_RANGED ; rinn (the trap's x3): the sweep, or the rod
                                ;   (opening.md 10a).  fire|holy vanilla; absorbs poison
        ; -- the battle for narshe's raiders (battles 22 and 23): the
        ; player forms three squads from the seven; every raider takes
        ; the troopers' keys, sword, dagger and katana (opening.md 11) --
        .word   $0079
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_KATANA ; bounty man: 'a raider should take the
                                ;   troopers' keys' (opening.md 11).  fire vanilla
        .word   $001c
        .byte   2, OT6_SWORD|OT6_DAGGER|OT6_KATANA ; fidor: 'a raider should take the troopers'
                                ;   keys' (opening.md 11).  fire vanilla
        ; -- the banquet's sparring troopers (battle 30): terra and
        ; locke's blades --
        .word   $00c2
        .byte   3, OT6_SWORD|OT6_DAGGER ; sp forces: the imperial elite,
                                ;   a tank's three; the trooper line's
                                ;   sword, and a spear.  poison vanilla
        ; -- the phantom train: sabin, cyan, shadow --
        .word   $000f
        .byte   2, OT6_KATANA|OT6_RANGED ; over-mind: the katana or a star (opening.md 10c).
                                ;   fire|holy vanilla; absorbs poison
        .word   $0131
        .byte   1, OT6_DAGGER|OT6_KATANA|OT6_BLUNT ; siegfried: one shield any hand of the three
                                ;   breaks (opening.md 10c).  no element
        ; scripted set-pieces: no gauge drawn
        .word   $0111
        .byte   0, $00 ; guardian (the wob's: battle 75)
        .word   $0114
        .byte   0, $00 ; tritoch
        .word   $0115
        .byte   0, $00 ; tritoch
        .word   $0179
        .byte   0, $00 ; flashback soldier (battle 115, terra's
                                ;   magitek flashback): 1 hp, no action
        .word   $017a
        .byte   0, $00 ; the esper kefka fights (battle 97): a
                                ;   cutscene that casts and ends itself
        .word   $017b
        .byte   0, $00 ; the battle-event runner (battles 105,
                                ;   121, 122, 123, 127): untargetable,
                                ;   plays a cutscene and ends the battle
        ; ---- bodies no formation the game deals holds: no event script
        ; calls their event battle, no battle-enabled pool or world sector
        ; holds their formation, and no ai script or chest reaches it.
        ; Rows here close the gap on purpose; tools/check_shield_rows.py
        ; refuses one whose species a reachable formation holds, and
        ; break-coverage-wob.md lists the evidence per species.
Ot6ShieldTblUnreached:
        .word   $010f
        .byte   0, $00 ; umaro (battle 74; the fight is $0110)
        .word   $011a
        .byte   0, $00 ; kefka (battle 83, formation 562; the
                                ;   final battle's is $012a)
        .word   $0136
        .byte   0, $00 ; colossus (battle 91; pool 66 only on
                                ;   maps 157 and 167, no random battles)
        .word   $0137
        .byte   0, $00 ; czardragon (formation 561)
        .word   $013b
        .byte   0, $00 ; b.day suit (formation 42)
        .word   $016e
        .byte   0, $00 ; (terra's flashback ai; battle 51)
        .word   $0170
        .byte   0, $00 ; (cyan at the camp; battle 52)
        .word   $0172
        .byte   0, $00 ; (gau from the veldt; battle 54)
        .word   $0177
        .byte   0, $00 ; (unused; battle 60)
        .word   $0178
        .byte   0, $00 ; (unused; battle 61)
        .word   $017f
        .byte   0, $00 ; (unused; formations 490-495)
        .word   $ffff

; break-floor class table: one class byte per species (0..383), directly
; indexed by species id. the @formula seed reads this as f:OT6_FLOOR_CLASS,x
; so an un-authored monster is still breakable by SOME weapon class.
; generated by ff6/tools/gen_break_floor.py; do not edit the .inc by hand.
        .include "ot6_break_floor.inc"

; each monster slot's own shield-count cell (#292): slot s draws its count
; with the tile Ot6UploadSlotTile last put in cell s (OT6_SHHAVE).  Before
; #292 these six cells held fixed tiles for the counts 1-6 and a higher
; count drew as 6; now any count 1..99 draws true.  The cells are the six the
; fixed tiles used, so no new font cell is claimed.
Ot6ShieldSlotCellTbl:
        .byte   $65,$66,$67,$69,$6a,$6b

; the shield gauge's emblem cell (#397; Ot6BgGlyphCellTbl's first entry,
; which held the broken shield before the broken art became a per-slot tile)
; and the line's tilemap attributes: priority, char bit 8, and a text
; palette (btlgfx BattleFontPal; colours 1/2/3).  The gauge: palette 0
; (black, grey, white), plain white like the HP numerals.  It was palette 2
; (navy, grey, yellow), the lightning and holy icons' yellow, and a revealed
; bolt beside the count read as a smear of it.  The broken shield: palette 7
; (grey, grey, red).  An unrevealed weakness's '?': palette 1 (navy, grey,
; the mid grey vanilla draws unusable list entries in), apart from the
; gauge's white.  The weakness icons are in Ot6ElemPalTbl (ot6_icons.asm).
OT6_EMBLEM      = $71
OT6_KNIFE       = $74           ; the pin's knife cell (#546): blank in the
                                ;   font, between the pip cells
OT6_FUSECELL    = $78           ; a lit fuse's "!" (#561): blank in the font
                                ;   too, the cell between the last two pips'
OT6_GAUGE_ATTR  = $21 | (0 << 2)
OT6_BROKEN_ATTR = $21 | (7 << 2)
OT6_QMARK_ATTR  = $21 | (1 << 2)

; monster slot -> its OT6_SHPEND bit
Ot6ShieldBitTbl:
        .byte   $01,$02,$04,$08,$10,$20

; the shield tiles, one per count 1..99
; generated by ff6/tools/gen_shield_glyphs.py; do not edit the .inc by hand.
        .include "ot6_shield_glyphs.inc"

; pip cluster cells (0-5 filled)
Ot6PipCellTbl:
        .byte   $72,$73,$75,$76,$77,$79

; boost arrow cells (pending 1-3)
Ot6ArrowCellTbl:
        .byte   $68,$6c,$6d

; bg hud glyph cells with fixed art (2bpp, verified junk-free in both
; formations); the six shield-count cells above are loaded per slot
Ot6BgGlyphCellTbl:
        .byte   $71
        .byte   $72
        .byte   $73
        .byte   $75
        .byte   $76
        .byte   $77
        .byte   $79
        .byte   $68
        .byte   $6c
        .byte   $6d
        .byte   OT6_KNIFE       ; the pin's knife (#546)
        .byte   OT6_FUSECELL    ; a lit fuse's "!" (#561)

Ot6BgGlyphData:
; the shield gauge's emblem (#397), in text palette 0: a plain white shield
; with a black outline (gen_shield_glyphs.py draws it, beside the count
; tiles; the broken shield is each slot's tile 100, #397's grey emblem
; cracked)
        .byte   OT6_EMBLEM_TILE
; pips-0
        .byte   $00,$00,$db,$00,$db,$00,$00,$00
        .byte   $6c,$00,$6c,$00,$00,$00,$00,$00
; pips-1
        .byte   $00,$00,$db,$c0,$db,$c0,$00,$00
        .byte   $6c,$00,$6c,$00,$00,$00,$00,$00
; pips-2
        .byte   $00,$00,$db,$d8,$db,$d8,$00,$00
        .byte   $6c,$00,$6c,$00,$00,$00,$00,$00
; pips-3
        .byte   $00,$00,$db,$db,$db,$db,$00,$00
        .byte   $6c,$00,$6c,$00,$00,$00,$00,$00
; pips-4
        .byte   $00,$00,$db,$db,$db,$db,$00,$00
        .byte   $6c,$60,$6c,$60,$00,$00,$00,$00
; pips-5
        .byte   $00,$00,$db,$db,$db,$db,$00,$00
        .byte   $6c,$6c,$6c,$6c,$00,$00,$00,$00
; boost-1: one fat right arrow
        .byte   $00,$00,$20,$20,$30,$30,$38,$38
        .byte   $3c,$3c,$38,$38,$30,$30,$00,$00
; boost-2: two medium arrows
        .byte   $00,$00,$00,$00,$88,$88,$cc,$cc
        .byte   $ee,$ee,$cc,$cc,$88,$88,$00,$00
; boost-3: three narrow arrows
        .byte   $00,$00,$00,$00,$92,$92,$db,$db
        .byte   $db,$db,$92,$92,$00,$00,$00,$00
; the pin (#546): a knife standing point-down in its shadow, text palette 0
; (gen_shield_glyphs.py draws it, beside the emblem)
        .byte   OT6_KNIFE_TILE
; a lit fuse (#561): a yellow "!" on a navy plate, text palette 2
Ot6FuseTile:                    ; (mutant_rom.py's seam: the font's own "!")
        .byte   OT6_FUSE_TILE

; the mark before the shield emblem (#546, #561), by OT6_MARKCELL: free
; (never drawn: Ot6BgHudFlush_ext writes nothing for it), hobbled (the
; battle font's own dagger, $d8, the item icon beside the class icons
; Ot6ClassGlyphTbl uses), pinned (the knife).  Text palette 0, the gauge's.
Ot6MarkWordTbl:
        .word   $01ee
        .word   (OT6_GAUGE_ATTR << 8) | $d8
        .word   (OT6_GAUGE_ATTR << 8) | OT6_KNIFE
        ; #561: a lit fuse (OT6_MARK_FUSE, ot6_fuse.asm): a "!", yellow on
        ; its own dark plate, so it reads on any battle background
        .word   (OT6_FUSE_ATTR << 8) | OT6_FUSECELL

; ------------------------------------------------------------------------------

; window_open's DrawCharNames, through Ot6WindowOpenNames (ot6_c1), inside
; its jsr: the opening character's point shows, then the names are staged,
; and back through a C1 rts.  a8/i16 (btlgfx).
.proc Ot6WindowOpenNames_ext
        .a8
        .i16
        jsr     Ot6BpWindowOpen
        jsr_c1  DrawCharNames
        jml     f:GfxCmd_00     ; a C1 rts: back to window_open
.endproc

; ------------------------------------------------------------------------------

; [ draw one kit-window row ]
;
; #573: DrawToolsListText's tail (was `jsr InitListTextTfr / jsr DrawListText`,
; and is again in effect: the rows carry no price since the kit lists took
; Lore's look, the highlighted entry's price in the side window,
; Ot6KitNeeded).  Kept as the one F0 seam the row draw passes through.
; entry: jsl from DrawToolsListText, a8/i16, db=$7e.  preserves y.
.proc Ot6KitRowDraw
        .a8
        .i16
        phy
        jsr_c1  InitListTextTfr
        jsr_c1  DrawListText
        ply
        rtl
.endproc
