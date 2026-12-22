.ifndef OT6_MEMORY_INC
OT6_MEMORY_INC = 1

; OT6 memory ABI.  This file only names owned storage and proves its bounds;
; routine width/clobber contracts remain beside the routines that implement
; them.  Keep this include non-emitting.

; Per-entity battle state. Entity offsets are $00-$06 for characters and
; $08-$12 for monsters.
OT6_SHIELD_CUR       := $3e38
OT6_SHIELD_MAX       := $3e39
OT6_BROKEN_TICKS     := $3e88
OT6_REVEALED_ELEM    := $3e89
OT6_BP_CLASS         := $3e9c
OT6_BOOST_REVEALED   := $3e9d

.assert OT6_SHIELD_CUR + $12 < OT6_BROKEN_TICKS, error, "OT6 entity state overlaps"
.assert OT6_BROKEN_TICKS + $12 < OT6_BP_CLASS, error, "OT6 entity state overlaps"
.assert OT6_BOOST_REVEALED + $12 <= $3eaf, error, "OT6 entity state exceeds owned battle RAM"

; Per-save weakness codex. Each save owns a $400-byte SRAM page; the fourth
; page is transient knowledge for an unsaved New Game.
OT6_CODEX_ROOT       := $316000
OT6_CODEX_STRIDE     := $0400
OT6_CODEX_MAGIC      := OT6_CODEX_ROOT
OT6_CODEX            := OT6_CODEX_ROOT+$0010
OT6_CODEX_CLASS      := OT6_CODEX_ROOT+$0190
OT6_CODEX_TEMP       := $0c00
OT6_CODEX_USED       := $0310

.assert OT6_CODEX_ROOT >= $316000, error, "OT6 codex precedes expanded SRAM"
.assert OT6_CODEX_TEMP = 3 * OT6_CODEX_STRIDE, error, "transient codex is not page four"
.assert OT6_CODEX_CLASS + 384 <= OT6_CODEX_ROOT + OT6_CODEX_USED, error, "class codex exceeds used page"
.assert OT6_CODEX_USED <= OT6_CODEX_STRIDE, error, "OT6 codex page exceeds stride"
.assert OT6_CODEX_ROOT + OT6_CODEX_TEMP + OT6_CODEX_USED <= $317000, error, "OT6 codex exceeds expanded SRAM"

; Per-save esper progress (#328, plan A).  Magic Points earned per character
; per esper, in expanded SRAM past the codex: the 32 KiB battery maps banks
; $30-$33's $6000-$7fff windows, so $317000-$317fff is battery offset
; $3000-$3fff, which no earlier build wrote (every tracked battery holds
; zeroes there).  Four $400-byte pages: one per save slot plus the LIVE page
; that play reads and writes.  A load copies its slot's page into LIVE, a save
; copies LIVE into the slot it writes, and New Game clears LIVE, so progress
; earned after the last save goes back with the rest of the game on a reload.
; Each page: a magic word, then one word per character (actors 0..11) per
; esper slot (26: Odin and Raiden share one), actor-major.  The live page
; also holds the victory screen's pending messages past the copied range.
; Since layout version 2 (#552 piece F) a thirteenth row follows the twelve:
; actor 12, Gogo's slot, which holds espers once he is revealed as Leo
; (OT6_LEO_FLAG).  A slot page's row 12 is read only from a block signed
; with OT6_SAVEVER 2 or more (Ot6EsperLeoRow): an older block's page had
; reserve there, zero from a signing build and junk possible before.
OT6_ESPER_ROOT       := $317000
OT6_ESPER_STRIDE     := $0400
OT6_ESPER_LIVE       := OT6_ESPER_ROOT+$0c00
OT6_ESPER_MAGIC      := $0000   ; page offset of the magic word
OT6_ESPER_CTR        := $0010   ; page offset of the counters
OT6_ESPER_CHARS      = 12       ; the actors that always hold espers (0..11)
OT6_ESPER_LEOACTOR   = 12       ; Gogo's actor, a holder once revealed as Leo
OT6_ESPER_SLOTS      = 26
OT6_ESPER_LEO        := OT6_ESPER_CTR + OT6_ESPER_CHARS * OT6_ESPER_SLOTS * 2
OT6_ESPER_LEOVER     = 2        ; the layout version whose pages hold row 12
OT6_ESPER_COPY       := OT6_ESPER_LEO + OT6_ESPER_SLOTS * 2
OT6_ESPER_PEND       := $0300   ; live page only: rank reached, per party slot (4)
OT6_ESPER_SHOWN      := $0304   ; live page only: Magic Points to announce (word, 0 = none)

.assert OT6_ESPER_ROOT >= OT6_CODEX_ROOT + 4 * OT6_CODEX_STRIDE, error, "esper progress overlaps the codex"
.assert OT6_ESPER_COPY <= OT6_ESPER_PEND, error, "esper counters run into the pending messages"
.assert OT6_ESPER_SHOWN + 2 <= OT6_ESPER_STRIDE, error, "esper page exceeds stride"
.assert OT6_ESPER_LIVE + OT6_ESPER_STRIDE <= $318000, error, "esper progress exceeds bank $31's SRAM window"

; Per-save working-data word, copied and checksummed by vanilla save code.
OT6_LOADOUT          := $7e1e1d
.assert (OT6_LOADOUT & $ffff) >= $1600, error, "loadout must sit inside the save block"
.assert (OT6_LOADOUT & $ffff) + 1 <= $1ffd, error, "loadout word must sit inside the checksum window"

; Gau's 8-slot rage loadout, one byte per slot, in the next eight bytes of
; the same save-block scrap the Bushido word lives in.  byte = rage id + 1;
; $00 = unset; all eight zero = AUTO (the first eight known rages in id
; order, the head of the vanilla list).  Rage ids run 0..254 (InitSkills
; stops at $fe, LearnRage skips monster index > 255), so +1 fits a byte with
; nothing real outside it.  Remaining scrap after this: $1e27-$1e3f.
OT6_RAGELOAD         := $7e1e1f
OT6_RAGESLOTS        = 8
; The configurator's page geometry, shared by the C3 draw and the F0 cursor
; walk so they cannot disagree about which slot a row is.  Two columns of
; four, because the EN field-menu window fits eight text rows (the
; 12px cadence; see field_menu.asm's Ot6RageDrawSlots header) and a single
; column of eight would leave no row for the title or the LEARNED count.  It
; is also vanilla's own shape for this window: the rage browse is
; `cursor_prop {0,0}, {2,8}` at 12px pitch (skills.asm:281-299).
OT6_RAGECOLS         = 2
OT6_RAGEROWS         = 4
.assert OT6_RAGECOLS * OT6_RAGEROWS = OT6_RAGESLOTS, error, "rage page geometry must cover every slot exactly once"
.assert (OT6_RAGELOAD & $ffff) >= $1600, error, "rage loadout must sit inside the save block"
.assert (OT6_RAGELOAD & $ffff) + OT6_RAGESLOTS - 1 <= $1ffd, error, "rage loadout must sit inside the checksum window"
.assert (OT6_RAGELOAD & $ffff) = (OT6_LOADOUT & $ffff) + 2, error, "rage loadout must follow the bushido word without a gap"

; Strago's 5-slot lore loadout, one byte per slot, in the next five bytes of
; the same scrap.  byte = lore id + 1 (ids 0..23, the $1d29-$1d2b bitfield's
; 24 bits); $00 = unset; all five zero = AUTO (the first five known lores in
; id order).  Five and not eight: Gau's rages are his whole kit, while
; Strago's lores are one verb inside an 8-row kit that also carries Analyze
; and Aqua Rake.  Remaining scrap after this: $1e2c-$1e3f.
OT6_LORELOAD         := $7e1e27
OT6_LORESLOTS        = 5
OT6_LORECOLS         = 1
OT6_LOREROWS         = 5
.assert OT6_LORECOLS * OT6_LOREROWS = OT6_LORESLOTS, error, "lore page geometry must cover every slot exactly once"
.assert (OT6_LORELOAD & $ffff) >= $1600, error, "lore loadout must sit inside the save block"
.assert (OT6_LORELOAD & $ffff) + OT6_LORESLOTS - 1 <= $1ffd, error, "lore loadout must sit inside the checksum window"
.assert (OT6_LORELOAD & $ffff) = (OT6_RAGELOAD & $ffff) + OT6_RAGESLOTS, error, "lore loadout must follow the rage bytes without a gap"

; The save-block signature (#389, docs/design/save-layout.md "Reserve and
; the layout version"), in the next three bytes of the scrap.  Every save
; writes it (Ot6SaveSign, before the checksum); the first save of an
; unsigned block zeroes the rest of the scrap and the block's unused tail,
; so a block signed with version N had its reserve zero when version N
; wrote it.  A New Game zeroes the whole scrap and the tail
; (Ot6NewGameClear): vanilla clears WRAM only to $11ff, so these bytes start
; as whatever the console left there.
OT6_SAVESIG          := $7e1e2c     ; word: OT6_SAVESIG_WORD when signed
OT6_SAVEVER          := $7e1e2e     ; byte: the layout version that signed it
OT6_SAVERSV          := $7e1e2f     ; the scrap's reserve, through $1e3f
OT6_SAVERSV_LEN      = $11
OT6_SAVETAIL         := $7e1ff7     ; vanilla's unused tail, through $1ffd
OT6_SAVETAIL_LEN     = 7
OT6_SAVESIG_WORD     = $5653        ; 'S','V' (bytes $53 $56)
OT6_SAVEVER_CUR      = 2          ; 2 (#552): the esper pages' row 12
OT6_SCRAP_LEN        = $23          ; the whole scrap New Game clears, from OT6_LOADOUT
.assert (OT6_SAVESIG & $ffff) = (OT6_LORELOAD & $ffff) + OT6_LORESLOTS, error, "the signature must follow the lore bytes without a gap"
.assert OT6_SAVEVER = OT6_SAVESIG + 2, error, "the version byte follows the signature"
.assert OT6_ESPER_LEOVER <= OT6_SAVEVER_CUR, error, "row 12's layout version is past the one this build signs"
.assert OT6_SAVERSV = OT6_SAVEVER + 1, error, "the reserve follows the version byte"
.assert (OT6_SAVERSV & $ffff) + OT6_SAVERSV_LEN - 1 = $1e3f, error, "the reserve ends at the scrap's end"
.assert (OT6_SAVETAIL & $ffff) + OT6_SAVETAIL_LEN - 1 = $1ffd, error, "the tail ends where the checksum window does"
.assert (OT6_LOADOUT & $ffff) + OT6_SCRAP_LEN - 1 = $1e3f, error, "the scrap is $1e1d-$1e3f"

; Battle-only scratch. InitBattle clears through $3ed3.  The walkers use the
; interleaved even words.  ($3ecb held the once-a-battle divine flag until
; the owner's 2026-10-11 rule made a full 3-BP boost a divine's only gate.)
;
; OT6_HITBRK (#542): one bit per monster slot (slot s = bit s, the $201e
; mask's order), set when a take empties that monster's last shield and
; cleared when the hit that took it has had its damage judged
; (Ot6BrokenDmg).  A hit is judged on the state before it lands, so the
; hit that breaks is still a hit on a shielded body: Ot6ShieldedDmg
; attenuates it and Ot6BrokenDmg does not double it.  The takes that are not
; hits (OT6's Break, Filch) clear their bit at once; Cleave's strip leaves it
; for the cut that follows; Ot6ActionEnd clears the byte, so a bit whose hit
; never landed (a missed cut) cannot outlive its action.
OT6_HITBRK           := $3ecb
OT6_SCR_SLOT2        := $3ecc
OT6_SCR_BIT          := $3ece
OT6_SCR_IDX          := $3ed0
OT6_SCR_COLS         := $3ed2

.assert OT6_SCR_SLOT2 >= $3ecb, error, "OT6 battle scratch precedes owned range"
.assert OT6_SCR_COLS + 1 <= $3ed3, error, "OT6 battle scratch exceeds owned range"
.assert OT6_HITBRK + 1 = OT6_SCR_SLOT2, error, "the breaking-hit mask must sit in the cleared byte below the battle scratch"

; Battle/HUD global scratch.
OT6_MAPBASE          := $57b6
OT6_ATKCLASS         := $57b8
OT6_FONTDIRTY        := $57b9
OT6_SLOTTIER         := $57ba   ; Slot's stored boost tier:
                                ;   written at the spin's first A press by
                                ;   Ot6SlotRig, re-banked into
                                ;   OT6_BOOST_REVEALED by Ot6SlotCommit so
                                ;   Ot6ActionEnd charges what the reels
                                ;   delivered (ot6_slot.asm, the Slot strip)
; (#563) what the weapon swing now resolving carries from its character's
; blade: the rune's elements (Ot6RuneSwing writes it at every swing, 0 for
; none; Ot6SkillClass and Ot6ItemClass zero it for everything that is no
; swing).  $57bb held OT6_PIPTAIL until v0.50.
OT6_RUNESWING        := $57bb
OT6_RANDPEND         := $57bc
OT6_RANDBTL          := $57bd
OT6_HUDVEIL          := $57be
OT6_SCRIPTBUSY       := $57bf
OT6_SPECIES          := $57c0
OT6_PIPCUR           := $57cc   ; unused since #540 (the one live pip cell
OT6_PIPPREV          := $57ce   ;   gave way to every row's, OT6_PIPROWW); PREV
OT6_PIPCELL          := $57d0   ;   holds the cell the flush painted last
OT6_LASTLR           := $57d2
OT6_RESTAGE          := $57d4

.assert OT6_MAPBASE + 1 < OT6_ATKCLASS, error, "OT6 HUD scratch overlaps"
.assert OT6_ATKCLASS < OT6_FONTDIRTY, error, "OT6 HUD scratch overlaps"
.assert OT6_RANDPEND + 3 = OT6_SCRIPTBUSY, error, "OT6 HUD flags are not contiguous"
.assert OT6_SCRIPTBUSY < OT6_SPECIES, error, "OT6 HUD scratch overlaps"
.assert OT6_SPECIES + 11 < OT6_PIPCUR, error, "OT6 species and pip scratch overlap"
.assert OT6_RESTAGE = $57d4, error, "OT6 restage byte moved outside owned range"

; The attack-name box's centring (#570, ot6_namebox.asm), in the six bytes
; below OT6_MAPBASE: the tail of vanilla's w7e5755 list-row buffer, whose
; writers stop at $576b (vanilla's rows, 19 bytes) and $5764 (OT6's kit rows,
; ot6_cmdmenu.asm).  OT6_BOXOFS: the centring offset GfxCmd_01/GfxCmd_11 are
; showing a name with, 0 when no centred box is up (never 0 while one is: the
; offset is ($68 - width)/2 + 2).  Cleared by InitBP; written by
; Ot6NameBoxCentre_ext and Ot6NameBoxClose_ext.  OT6_BOXSCROLL: the bg3
; h and v scroll for the box's text rows, w7e4af5 less the offset, which the
; nmi derives (Ot6NameBoxScroll) on every frame the offset is set, before the
; hdma #2 table is picked; read only by the split tables' box entry.
OT6_BOXOFS           := $57b0   ; word
OT6_BOXSCROLL        := $57b2   ; 4 bytes: bg3 h scroll, v scroll
.assert OT6_BOXSCROLL = OT6_BOXOFS + 2, error, "the box scroll must follow its offset"
.assert OT6_BOXSCROLL + 4 = OT6_MAPBASE, error, "the name box's cells must end where the HUD scratch begins"

; BG HUD line shadow buffer.
OT6_SHADOW           := $ecf1
.assert OT6_SHADOW + (14 * 6) - 1 <= $ed44, error, "OT6 HUD shadow exceeds owned range"

; The shadow tail: the same measured-free $7eecf1-$7ef11f range the shadow
; claims (ot6_hud.asm's four lines of evidence; PushMode7Vars owns $f120+).
;
; pending reveals: a chip banks its newly-revealed weakness bits here at
; damage-calc time; Ot6RevealCommit moves them into OT6_REVEALED_ELEM /
; monster OT6_BOOST_REVEALED (and every same-species slot) on the damage
; frame (the first numeral display, GfxCmd_0b), with Ot6ActionEnd as the
; no-numeral backstop.  One byte per monster slot, stride 2 (indexed by the
; slot offset 0,2..10 like $3e91/$3ea5; odd bytes unused).  Cleared by
; InitBP's shadow clear and per-slot by Ot6SeedShields (Cmd_20 reloads).
OT6_RVPEND_ELEM      := $ed45   ; 12 bytes
OT6_RVPEND_CLS       := $ed51   ; 12 bytes
; A boss's fuse (#561, ot6_fuse.asm), in odd bytes of the two strides above,
; so InitBP's shadow clear zeroes them.  OT6_FUSE: one byte per monster slot,
; stride 2 by the slot offset: bit 7, this body's species has a row in
; Ot6FuseTbl (Ot6FuseSeed, at every seed); bit 0, its fuse is lit, as the HUD
; last polled it (Ot6FusePoll: display state, behind a held gauge like the
; trap's mark; the cancel reads the script itself).  OT6_FUSEPOLL: 0 while no
; body with a row has been seeded this battle; else $80 | the slot offset
; polled last.
OT6_FUSE             := OT6_RVPEND_ELEM + 1     ; 6 bytes, stride 2
OT6_FUSEPOLL         := OT6_RVPEND_CLS + 1
.assert OT6_FUSE + 10 < OT6_RVPEND_CLS, error, "the fuse bytes must sit in the element stride's odd bytes"
; #593: bit k, slot k's body stands on one spot with others and the line there
; is another's (Ot6StackHide, ot6_hud.asm).  Written by the main loop's HUD
; tick, read by the numeral lift in the NMI (a stacked body's numeral rests
; above the stack's line).  The class stride's second odd byte, free: every
; access to OT6_RVPEND_CLS is a byte at an even slot offset (ot6_break.asm's
; seed, chip and commit, ot6_analyze.asm's Ot6AnalyzeOne), no symbol of the
; build is at $ED53-$ED5C bar the stride's own, and a watch on its odd bytes
; over a leg's every battle saw only InitBP's clear write them
; (build/attempts/wt/v062-display/stack/).  InitBP's shadow clear zeroes it.
OT6_STACKHIDE        := OT6_RVPEND_CLS + 3
; and what those groups were made from, so a tick with nothing new makes them
; again only when a place changed: OT6_STACKSEEN the bodies shown
; (OT6_LK_SHOWN), OT6_STACKAIM the target cursor's (w7e7b7e) in bits 0-5 and
; in bit 7 a body's new place since (Ot6BgHud_ext's @newpos).  Main loop only;
; the stride's third and fourth odd bytes, free as the second.
OT6_STACKSEEN        := OT6_RVPEND_CLS + 5
OT6_STACKAIM         := OT6_RVPEND_CLS + 7
; and OT6_STACKVIS the bodies vanilla drew then (w7ee9e6: not under Vanish;
; the one in front is the first of those).  The fifth odd byte, free as the
; others (the review of the stacked line, build/attempts/review-v062-stack/)
OT6_STACKVIS         := OT6_RVPEND_CLS + 9
; and OT6_STACKSWAP the bodies to take a stack's line this tick, their anchor to
; come: where it stands (Ot6StackSwap), or placed anew when it was closed (the
; body in front died), with any whose own line was closed for it.  Set and cleared in one tick by the main loop, cleared once
; the tick's lines are placed; read by the numeral lift in the NMI, as
; OT6_STACKHIDE is, which rests such a body's numeral above the stack's line, or
; the row it will take.  The sixth odd byte, free as the others
OT6_STACKSWAP        := OT6_RVPEND_CLS + 11
.assert (OT6_STACKSWAP - OT6_RVPEND_CLS) & 1 = 1 && OT6_STACKSWAP < OT6_RVPEND_CLS + 12 && OT6_STACKSWAP < OT6_SHADOW + $70, error, "the stack's hand-overs must sit in the class stride's odd bytes, inside InitBP's shadow clear"
.assert (OT6_STACKSEEN - OT6_RVPEND_CLS) & 1 = 1 && (OT6_STACKAIM - OT6_RVPEND_CLS) & 1 = 1 && OT6_STACKAIM < OT6_RVPEND_CLS + 12, error, "the stack's keys must sit in the class stride's odd bytes"
.assert (OT6_STACKVIS - OT6_RVPEND_CLS) & 1 = 1 && OT6_STACKVIS < OT6_RVPEND_CLS + 12 && OT6_STACKVIS < OT6_SHADOW + $70, error, "the stack's drawn bodies must sit in the class stride's odd bytes, inside InitBP's shadow clear"
.assert OT6_STACKHIDE < OT6_SHADOW + $70, error, "the stack's bits must sit inside InitBP's shadow clear"
.assert OT6_STACKHIDE < OT6_RVPEND_CLS + 12 && (OT6_STACKHIDE - OT6_RVPEND_CLS) & 1 = 1, error, "the stack's bits must sit in the class stride's odd bytes"
.assert OT6_FUSEPOLL < OT6_SHADOW + $70, error, "the fuse poll byte must sit inside InitBP's shadow clear"
; wallet pseudo-line: current-MP display painted into the open costed
; list window every nmi.  CUR/PREV are the first cell's vram word address
; (0 = off; prev != cur blanks the old cells one-shot), CELLS the staged
; glyph|attr words.  CUR/PREV cleared by InitBP's extended shadow clear.
; (#589) the wallet's cur/prev, $ed5d-$ed60, and its fifth cell, $ed69, went to
; L and R (Ot6LrFrames, Ot6Boost; the rest at OT6_RHELD)
OT6_LRNOW            := OT6_LASTLR+1    ; the press being taken (main loop only)
OT6_LRPAIR           := $ed5d   ; 1: one went down alone and is down still, 2:
                                ;   the other joined it, else 0 (nmi only)
OT6_LRHEAD           := $ed5e   ; presses queued (nmi only), and
OT6_LRTAIL           := $ed5f   ;   taken (main loop only), in OT6_LRQ
OT6_LRBACK           := $ed60   ; the points a run goes back to,
OT6_LRLEFT           := $ed69   ;   what the last press left, and whose they
OT6_LRWHO            := $ed6a   ;   are (entity offset; $ff: no one's)
OT6_WALLET_W         = 5        ; [M][P][hundreds][tens][ones]
OT6_WALLETCELLS      := $ed61   ; OT6_WALLET_W words
OT6_LISTPRICE        := $ed61   ; #573: 8 bytes, the kit or Dance list's
                                ;   prices by entry, kept as each row is
                                ;   drawn for the side window's "MP Needed"
                                ;   (the wallet's cells: the wallet went with
                                ;   the Dance list's two columns)
OT6_WALLETSIG        := $ed6d   ; staged MP value; the flush repaints only
OT6_WALLETSIGP       := $ed6f   ;   when CUR or SIG moves (see the flush)
OT6_FOLDN            := $ed6b   ; #554: a fixed multi-hit's strikes per
                                ;   animation (Ot6HitCountTbl's extra + 1;
                                ;   0 = every pass animates).  set by
                                ;   Ot6HitCount, cleared by Ot6PassesAdded
                                ;   (any other adder) and Ot6PassesDone (the
                                ;   action's end); read by Ot6FoldAnim only
                                ;   while OT6_PASSRETARGET marks the action.
                                ;   (held OT6_PIPSLOT until v0.50.)
; The wallet's five glyph|attr words are written unrolled (OT6_WALLETCELLS+0
; through +9, ot6_hud.asm:1474-1516), so no code mentions the
; width.  That is why OT6_WALLET_W is a comment-only symbol,
; and why a sixth cell could be added there without anyone noticing that the
; run ends flush against OT6_FOLDN with no slack.  The assert below catches
; that.  Equality is the current, intended fit ($ed61 + 10 = $ed6b), so the
; bound is <=, not <.
.assert OT6_WALLETCELLS + OT6_WALLET_W * 2 <= OT6_FOLDN, error, "OT6 wallet cells run into OT6_FOLDN"
OT6_FOLDPASS         := $ed73   ; #554: animated passes still to fold in
                                ;   the current strike group (Ot6FoldAnim's
                                ;   countdown; 0 = the next pass animates).
                                ;   (held the one-byte OT6_RAGETIER until
                                ;   v0.45; the tier is per character now, at
                                ;   the end of the shadow tail below.)
OT6_NUMCTR           := $ed71   ; last-seen damage-numeral thread counter
                                ;   ($632e).  a change means GfxCmd_0b has
                                ;   allocated a numeral (the damage frame)
                                ;   and Ot6RevealPoll commits pending reveals.
                                ;   past InitBP's shadow clear; InitBP zeroes
                                ;   it with $ed6d-$ed8e (power-on junk was read
                                ;   unwritten, tools/uninit_waivers.txt)
OT6_COVERPAID        := $ed72   ; per-character bitmask (----1234, the
                                ;   $3f2f shape).  bit set =
                                ;   that character's True Knight cover has
                                ;   already banked its BP this round.  set by
                                ;   Ot6CoverBP, cleared per character by
                                ;   Ot6ActionEnd (the round boundary) and
                                ;   wholesale by InitBP (a stale value here
                                ;   would suppress a real earn).
OT6_PIPPEND          := $ed74   ; a deferred pip paint: character slot
                                ;   + 1 (0 = nothing pending).  Ot6CoverBP
                                ;   banks the blocker here at the cover commit
                                ;   and Ot6PipFace shows his row a pip short
                                ;   until Ot6PipPending clears it on the
                                ;   damage numeral, because that commit
                                ;   precedes the numeral by many frames.
                                ;   Ot6PipPending (ot6_hud.asm) clears it on
                                ;   the numeral frame, as Ot6RevealCommit/
                                ;   Ot6RevealPoll commit weakness reveals.  A
                                ;   stale value would hold a row a pip short
                                ;   into the next battle, so InitBP clears it.
; the break flash.  One byte per monster slot, stride 2 and indexed by
; the slot offset 0,2..10 like OT6_RVPEND_* (so a chip holding the
; entity offset in y writes OT6_BRKTICK-8,y and the walkers read
; OT6_BRKTICK,y); odd bytes unused.  The byte is a small state machine:
;   $00        idle
;   $ff        pending: the shields emptied at damage calc and the flash is
;              waiting for the damage frame (Ot6BreakArm, off Ot6RevealPoll's
;              numeral edge / Ot6ActionEnd's backstop, the OT6_PIPPEND shape)
;   1..$18     a live flash, counting down one per main-loop frame
; OT6_BRKPAL banked the monster's own sprite-palette bits (w7e80db & $0e) for
; the frame the flash handed the sprite back, up to v0.63.  Since v0.64 the
; flash never writes w7e80db (Ot6MonObjPal draws its white in the NMI), and
; nothing reads OT6_BRKPAL: its 12 bytes are spare (still zeroed with the
; ticks).
; Both live past InitBP's shadow clear; InitBP zeroes them with the rest of
; $ed6d-$ed8e, and Ot6SeedShields zeroes both per slot at every seed (fresh
; battle and Cmd_20 reload), the clearing contract OT6_RVPEND_* runs on.
; Every reader is also gated on the monster being present ($3aa8).
;
; The per-battle-frame path (WaitFrame, after WaitVblank returns,
; btlgfx_main.asm:432-445) has essentially no cycle slack: the battle loop's
; per-iteration budget is close enough to full that a small overrun makes
; WaitVblank miss and the whole iteration costs an extra hardware frame. So
; OT6_BRKLIVE gates the per-frame break-flash painter inline at its call site
; (ot6_hud.asm) rather than through a proc call, since even a `jsr` into a
; proc that early-outs is over budget.  Nonzero = at least one slot has a
; live countdown; the painter recomputes it as it walks, and InitBP zeroes
; it at every battle's start (it was read unwritten after power-on).
;
; MEASURED SINCE (#236): "essentially no cycle slack" is too strong.  A delay
; loop of known length on that very path, watched through WaitVblank's own
; return interval rather than through a phase length, misses no vblank at
; ~10k cycles per iteration, misses a third of them at ~20k and a third at
; ~41k (build/lab/canary/, and the calibration table in
; battle_trueknight.lua).  So the real headroom is thousands of cycles, not
; tens, and the inline gate above is cheap insurance rather than a
; requirement.  What the old evidence for "no slack" was actually seeing is
; a phase span re-rounding by a whole ATB round on a one-frame shift; that
; is why the canary now counts dropped vblanks instead.
OT6_BRKLIVE          := $ed75
OT6_BRKTICK          := $ed76   ; 12 bytes
OT6_BRKPAL           := $ed82   ; 12 bytes
; boosted Runic.  On reactive verbs, boost buys duration, and
; Runic is the first instance, so the stance needs a lifetime.  Vanilla gives
; it none: its stance is one bit that clears on the first absorb or on
; Celes's next action (battle_main.asm:8671 and :511).
;
; Turns, one byte per character, stride 2 and indexed by the entity offset
; (0/2/4/6) like OT6_BP_CLASS.  Ot6RunicRaise records the pending boost here
; at Cmd_0b, Ot6RunicHold decrements it at each of her QueueActions and puts
; the stance bit back, and 0 means vanilla Runic: one absorb, then it clears.
; The odd bytes are unused.  It is a turn count rather than an absorb count
; for two reasons: a turn count is legible to the player ("three turns of
; shield"), and it bounds the BP earn by construction, since the earn is
; capped at one per round.  Cleared per character by InitBP, because it sits
; past the shadow clear and a stale value would give the next battle a
; standing stance nobody raised, which is a mechanic and not a cosmetic.
OT6_RUNICTURNS       := $ed8e   ; 8 bytes (4 characters, stride 2)
; the once-per-round absorb-earn flag, a per-character bitmask
; (----1234, the OT6_COVERPAID / $3f2f shape).  Bit set = that character's
; Runic has already banked its BP this round.
;
; This is a separate byte from OT6_COVERPAID by design.  The cover flag has
; the same shape and four spare high bits, but they are different verbs with
; different prices: Runic costs a turn, and a
; True Knight cover costs a relic slot and nothing else.  One shared flag
; would make equipping True Knight reduce Celes's Runic earn, an
; interaction nobody asked for and nobody would find.  The rule that a
; reactive earn happens once per round is shared; the storage is not.
OT6_RUNICPAID        := $ed96
; (#563) the rune on a character's blade: the element bits its weapon swings
; carry onto a body weak to them (ot6_rune.asm), 0 for none.  One byte per
; character in OT6_RUNICTURNS's odd bytes (by entity offset, stride 2), but
; not the stance's state: Ot6RuneArm sets it, nothing clears it during a
; battle, and InitBP zeroes it.
OT6_RUNE             := OT6_RUNICTURNS + 1
; the retaliation pair (#236).  Two per-character bitmasks in the
; ----1234 shape OT6_COVERPAID / OT6_RUNICPAID / $3f2f already use.
;
; OT6_UNCTL  bit set = the ENGINE, not the player, chose this character's
;            action.  Set by Ot6UnctlMark at the two sites vanilla chooses
;            FOR an entity: RandCharAction -- its own "select berserk/
;            zombie/muddled/charmed/colosseum action" (battle_main.asm),
;            which is also the arm Umaro reaches, since CheckPlayerAction
;            refuses him a window by name -- and ExecMonsterAction, where
;            QueueAction sends a character with an AI script (#238).
;            Cleared by Ot6UnctlClear at the one site that means the
;            opposite: the frame CheckPlayerAction opens the battle menu for
;            him.  The hooks are the sides of one vanilla decision, so the
;            bit is the decision, not a re-derivation of it.
;
; It sits past InitBP's $70-byte shadow clear, and a stale bit here is a
; mechanic and not a cosmetic -- it would hand the next battle's first
; uncontrolled swing a free dump -- so InitBP zeroes it explicitly.
OT6_UNCTL            := $ed97

; ...and what "got hit" is measured against: the hp each character stood on
; when its OWN last turn ended, one word per character, stride 2, indexed by
; the entity offset (0/2/4/6) like OT6_BP_CLASS.  0 = no line yet (the
; character has not acted in this battle), which is why InitBP zeroes it.
;
; Ot6ActionEnd draws the line; Ot6Retaliate reads it and, when the actor now
; stands BELOW it, dumps and moves the line to where it stands -- so one
; hurt buys one dump.
;
; Why a line and not a damage hook (#236).  The obvious hook is ApplyDmgHP's
; damage-taken arm, and it was written that way first.  battle_trueknight's
; frame-budget canary refused it: 1635 frames intact, 1798 -- exactly one
; missed vblank per battle-loop iteration -- with a `jsl` there, 1635 again
; with four NOPs in its place (same four bytes, same address), and still
; 1798 with the called proc reduced to a bare `rtl`.  So it is that site's
; cycles, at the jsl/rtl alone, and nothing belongs on it
; (build/attempts/regress/trueknight-{nocalls,clearonly,clear_prov,
; clear_4nop,prov_rtl}.log).  The line costs one 16-bit load and store per
; character action instead, on a path that runs once a turn.
;
; It also reads better in play than a damage flag: a character is provoked
; while it stands worse off than when it last swung, so several small hits
; add up to one retaliation tally, and an ally who heals it back up has genuinely
; un-provoked it.
OT6_HPMARK           := $ed98   ; 8 bytes (4 characters, stride 2)
OT6_BREAK_FLASH      = $18      ; 24 frames: three 4-frame pulses (see
                                ;   Ot6BreakFlash's `and #$04` cadence)
OT6_BREAK_SFX        = $be      ; vanilla's Odin/Raiden cleave sfx
                                ;   (btlgfx_main.asm:26054); see Ot6BreakArm
.assert OT6_RVPEND_ELEM = OT6_SHADOW + (14 * 6), error, "reveal-pending must follow the shadow (InitBP clears both in one loop)"
.assert OT6_LRBACK <= OT6_SHADOW + $70 - 1, error, "L and R's state must sit inside InitBP's $70-byte clear"
.assert OT6_LRLEFT >= OT6_LISTPRICE + 8, error, "L and R's state runs into the kept prices"
.assert OT6_COVERPAID = OT6_NUMCTR + 1, error, "cover-earn flag must follow the numeral counter (both live past InitBP's shadow clear)"
.assert OT6_COVERPAID > OT6_SHADOW + $70 - 1, error, "cover-earn flag must sit PAST InitBP's shadow clear (it is cleared by its own store)"
.assert OT6_COVERPAID + 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
.assert OT6_PIPPEND > OT6_SHADOW + $70 - 1, error, "deferred-pip cell must sit PAST InitBP's shadow clear (InitBP zeroes it explicitly)"
.assert OT6_PIPPEND <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
.assert OT6_BRKLIVE > OT6_PIPPEND, error, "break-flash live flag must not collide with the deferred-pip cell"
.assert OT6_BRKTICK > OT6_BRKLIVE, error, "break-flash state must not collide with its own live flag"
.assert OT6_BRKPAL = OT6_BRKTICK + 12, error, "break-flash palette bank must follow the tick array without overlap"
; v0.56: the sign the party window shows for a character's blade, as the
; player has seen it (Ot6RuneSeen): 0 none, 1-8 a rune (its lowest element
; bit's index + 1), 9 a running Break Blade.  One byte per character, by
; entity offset (0/2/4/6), in OT6_BRKTICK's odd bytes (every BRKTICK store is
; a byte at an even slot offset); zeroed by InitBP.
OT6_RUNESEEN         := OT6_BRKTICK + 1
; and the last two of those odd bytes (RUNESEEN has four): the name row whose
; points Short's command window shows, * 2 + 1, 0 for none (#592), and the row
; the flush rewrites next (OT6_PIPRR, above)
OT6_SHORTROW         := OT6_BRKTICK + 9
OT6_PIPRR            := OT6_BRKTICK + 11
.assert OT6_BRKTICK > OT6_SHADOW + $70 - 1, error, "break-flash state sits PAST InitBP's shadow clear (Ot6SeedShields zeroes it per slot)"
.assert OT6_BRKPAL + 12 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
.assert OT6_RUNICTURNS >= OT6_BRKPAL + 12, error, "runic duration must not collide with the break-flash palette bank"
.assert OT6_RUNICPAID = OT6_RUNICTURNS + 8, error, "the runic earn flag must follow its duration array without overlap"
.assert OT6_RUNICTURNS > OT6_SHADOW + $70 - 1, error, "runic duration sits PAST InitBP's shadow clear (InitBP zeroes it per character)"
.assert OT6_RUNICPAID <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
.assert OT6_RUNICPAID <> OT6_COVERPAID, error, "the runic and cover earn flags must stay separate ledgers (see OT6_RUNICPAID)"
.assert OT6_UNCTL = OT6_RUNICPAID + 1, error, "the uncontrolled flag must follow the runic earn flag without a gap"
.assert OT6_HPMARK = OT6_UNCTL + 1, error, "the hurt line must follow the uncontrolled flag without a gap"
.assert OT6_UNCTL > OT6_SHADOW + $70 - 1, error, "the retaliation cells sit PAST InitBP's shadow clear (InitBP zeroes them explicitly)"
.assert OT6_HPMARK + 8 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; a weapon's own on-hit spell is not boosted (owner ruling, v0.21): a boosted
; Fight buys extra swings, and the spell a weapon casts off one of them is
; part of that swing, not a second purchase.  The weapon sources queue the
; spell as a follow-up pass of the same action through $3400, which Sketch and
; Magicite share, so the bytes the pass carries cannot say where it came from;
; this flag says it at the source.
;   bit 7  a weapon source queued the spell now waiting in $3400
;          (Ot6WeaponSpellQueued, from CheckWeaponMagic and Tempest's
;          attacker effect)
;   bit 6  the attack pass now running is that spell (Ot6WeaponSpellPass,
;          at the head of every pass, moves bit 7 here and clears it)
; Ot6BoostDmg skips its multiplier while bit 6 is set.  Every pass rewrites
; the byte before any damage is computed, so neither bit outlives the pass
; after the one that set it; InitBP zeroes it anyway.
OT6_WEAPSPELL        := $eda0
.assert OT6_WEAPSPELL = OT6_HPMARK + 8, error, "the weapon-spell flag must follow the hurt line without a gap"
.assert OT6_WEAPSPELL <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; a boosted Dance multiplies every step of that dance (#294).  One byte per
; character, stride 2, indexed by the entity offset (0/2/4/6) like
; OT6_RUNICTURNS; odd bytes unused.  Ot6DanceStartGate records the dancer's
; pending boost here on the dance's start turn (the DANCE status is still
; clear then), before Ot6ActionEnd spends the pips at the end of that turn;
; Ot6BoostLevel hands it to Ot6BoostDmg on every dance step after, whose own
; turns carry no pending boost because a dancer never opens a menu.  The
; OT6_RAGETIER shape (Mog and a Gogo can both dance):
; read only while the DANCE status is set and the queued command is Dance,
; and the one writer of that status (Cmd_13's start) always records first,
; so a stale byte is never read and InitBP need not clear it.
OT6_DANCETIER        := $eda1   ; 8 bytes (4 characters, stride 2)
; (#563) Break Blade's turns left, per character, in OT6_DANCETIER's odd
; bytes (by entity offset, stride 2): set by the cast (Ot6RuneExec), counted
; down by Ot6ActionEnd (Ot6RuneActionEnd), zeroed by InitBP.
OT6_BREAKBLADE       := OT6_DANCETIER + 1
.assert OT6_DANCETIER = OT6_WEAPSPELL + 1, error, "the dance tier must follow the weapon-spell flag without a gap"
.assert OT6_DANCETIER + 8 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; whether the turn ExecAction is running has an action to run (#346).
; Ot6NoActionMark writes it at every pass of ExecAction's head, from the
; command-list pointer the bmi there tests and $3406: bit 7 set = a fresh
; turn from the action queue whose list was empty (an action removed after
; it was queued), which takes the placeholder CmdNoEffect path; Ot6ActionEnd
; at that turn's end charges no boost.  A resumed second half (X-Magic)
; with an empty list is not marked: the first half already used the boost.
; ($b5 = $12 is not that test: Empowerer's attacker effect writes $12 to
; $b5 during a real Bushido turn.)  Written before every read; InitBP need
; not clear it.
OT6_NOACTION         := $eda9
.assert OT6_NOACTION = OT6_DANCETIER + 8, error, "the no-action flag must follow the dance tier without a gap"

; the shield icon's count tiles (#292).  Each monster slot 0-5 owns one font
; cell (Ot6ShieldSlotCellTbl), and the tile in it is the shield showing that
; slot's live count (Ot6ShieldGlyphs, 1..99), so any count draws true.
; One byte per slot, indexed by slot 0-5 (not the stride-2 entity offset):
;   OT6_SHHAVE  the count whose tile the cell holds now (0 = none/unknown);
;               written by the nmi flush when it uploads, zeroed by
;               Ot6LoadFontIcons_ext at battle init (power-on junk here
;               would name a tile the cell does not hold)
;   OT6_SHWANT  the count the hud builder wants drawn, staged with its bit
;               in OT6_SHPEND (bit s = slot s) when it differs from HAVE.
; The flush uploads one pending slot per nmi, v-gated like the other one-shot
; writes; the font re-lay after a dialog re-uploads every slot from HAVE.
OT6_SHHAVE           := $edc0   ; 6 bytes
OT6_SHWANT           := $edc6   ; 6 bytes
OT6_SHPEND           := $edcc
; #590, the shield lines while an attack plays (ot6_raster.asm): its state, in
; what was the hud builder's stage until v0.58 and the free bytes after it, and
; its tables, after the wide lines.
;   _SCROLL  each line's row's bg3 scroll, h then v, as hdma #2 takes them: six
;            of four bytes, three apart (the next one's h, 0, is this one's v's
;            high byte)
;   _BG1     the bg1 picture sent, as its rows' place in Ot6Bg1Rows + 1 (main
;            loop; the nmi clears it with bg3 at rest)
;   _NEW     the same for bg3, as the main loop sends it; _PIC as the map has it
;            (nmi)
;   _DIR3, _DIR1  where the attack's graphics are in Ot6Bg3Dir, Ot6Bg1Dir, + 1
;   _ON      hdma reads our tables (nmi)
;   _STATE   0 to be laid out, 1 the lines' map being filled, 2 ready, 3 no
;            line stands
;   _ROWS    the field rows with a line, 0-6; _SHOWN those that are shown as
;            the line's, bit by number, and bit 7 clear while none is (nmi)
;   _COPY    jobs on the lines' map (Ot6RasterCopy)
;   _W34     bg3's window as the battle's graphics code last set it ($2124)
; The bytes are in the odd bytes of two of the builder's keys (OT6_LK_ELEM and
; OT6_LK_MAX, whose values are bytes a word apart, read and written as bytes).
OT6_RT_SCROLL        := $edaa   ; 19 bytes
OT6_RT_BG1           := $edbd   ; word
OT6_RT_FREE          := $edbf
OT6_DEFBOX           := $edbf   ; nonzero: Short's Row or Def. box is up, in the
                                ;   ally list's map (Ot6PipDef_ext)
OT6_RT_DIR3          := OT6_PIPCUR      ; words, free since #540
OT6_RT_DIR1          := OT6_PIPCELL
.assert OT6_RT_SCROLL >= OT6_NOACTION + 1, error, "the raster's state must follow the no-action flag"
.assert OT6_RT_SCROLL + 19 = OT6_RT_BG1 && OT6_DEFBOX < OT6_SHHAVE, error, "the raster's state must end before the shield-tile state"
; v0.56 Gold Bear: the battlefield's bg3 rows a shield line may use (rows 19 on are
; behind the command windows, whose top border is screen row 151)
; The first row a line may use: the message box (attack names, battle text) is
; rows 1-4 and a line draws over it
OT6_FIELD_TOP        := 5
OT6_FIELD_ROWS       := 19
.assert OT6_SHHAVE >= OT6_NOACTION + 1, error, "shield-tile state must not collide with the dance tier or the no-action flag"
.assert OT6_SHWANT = OT6_SHHAVE + 6, error, "shield-tile want must follow have without overlap"
.assert OT6_SHPEND = OT6_SHWANT + 6, error, "shield-tile pending mask must follow want without overlap"
.assert OT6_SHPEND <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; the row of Setzer's table the executing Slot-command action is (ot6_setzer.asm):
; Coin Toss, Hired Help or Jackpot's id, or 0 for a reel spin.  Ot6SetzerExec
; writes it at the head of every command-$0f action, before anything reads it,
; and the two readers (Ot6CoinPrice, Ot6JackpotDice) consult it only while the
; queued command ($3a7c) is $0f, so a stale byte is never read and InitBP
; need not clear it.
OT6_SETZERROW        := $edcd
.assert OT6_SETZERROW = OT6_SHPEND + 1, error, "setzer's row must follow the shield-tile mask without a gap"
.assert OT6_SETZERROW <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; the passes OT6 added to the executing action (Ot6PassRetarget, ot6_passes.asm):
; 0 = none (vanilla's own count), else $3a70 as it stood once OT6's adders had
; added to it, before the first pass ran, with bit 7 set once a pass of the
; action has targeted (Ot6PassTargeted) and bit 6 once a spent Hired Help
; runs its walk home (Ot6PassSpentHire, #545); Ot6PassesDone clears it.  InitGfxScript zeroes it with $3a70
; at every action's start; Ot6PassesAdded writes it right after an adder
; (a boosted Fight or Capture, Blitz/Tool hit counts, a dumped Throw, Setzer's
; rows, a character's GP Rain).
OT6_PASSRETARGET     := $edce
.assert OT6_PASSRETARGET = OT6_SETZERROW + 1, error, "the added-pass mark must follow setzer's row without a gap"
.assert OT6_PASSRETARGET <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Hired Help's animation (ot6_setzer.asm): SETZER's slot pose at the action's
; start (Ot6SetzerExec: wCharGfxData $61bf/$61c0/$61c1, put back after the last
; hire), and the axis the hires walk on for this action (0: sideways off the
; edge behind the party; nonzero: a pincer, up off the top edge), set at each pass.
OT6_HIREPOSE         := $edcf   ; 3 bytes
OT6_HIREAXIS         := $edd2
.assert OT6_HIREPOSE = OT6_PASSRETARGET + 1, error, "the hire's pose save must follow the added-pass mark without a gap"
.assert OT6_HIREAXIS = OT6_HIREPOSE + 3, error, "the hire's axis must follow its pose save"
.assert OT6_HIREAXIS <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"


; Terra's fourth fold (ot6_boost.asm, Ot6FoldSteps): a per-character bitmask
; (----1234, the OT6_COVERPAID shape).  Bit set = the Ultima this character
; queued is a Fire folded past Fire 3, so its boost bought the tier and
; Ot6BoostDmg must not also multiply it (an Ultima cast straight from a
; Ragnarok's list keeps the multiplier).  Set by Ot6QueueFold when the fold
; lands on Ultima, cleared for the actor by Ot6ActionEnd and wholesale by
; InitBP; read only for an executing Ultima.
OT6_ULTIMAFOLD       := $edd3
.assert OT6_ULTIMAFOLD = OT6_HIREAXIS + 1, error, "the Ultima-fold mark must follow the hire's axis"
.assert OT6_ULTIMAFOLD <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Celes's RunicBlade (ot6_runicblade.asm).  OT6_RUNICBLADE: per-character
; bitmask (----1234), bit set = that character's standing Runic is a
; RunicBlade; set or cleared at every raise, cleared when the stance's turns
; run out (Ot6RunicHold) and by InitBP.  OT6_BLADEPEND: the one bounce an
; absorb banked this action, the absorber's entity offset | $80 (0 = none);
; OT6_BLADECASTER the caster's entity offset and OT6_BLADESPELL the spell.
; Banked in RunicEffect and consumed by the CheckRetal that ends the same
; action; InitBP clears the pending byte.
OT6_RUNICBLADE       := $edd4
OT6_BLADEPEND        := $edd5
OT6_BLADECASTER      := $edd6
OT6_BLADESPELL       := $edd7
.assert OT6_RUNICBLADE = OT6_ULTIMAFOLD + 1, error, "the RunicBlade bits must follow the Ultima-fold mark"
.assert OT6_BLADESPELL <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Debilitator's added weaknesses (ot6_debilitator.asm): one byte per monster
; slot, stride 2, indexed by the slot offset 0,2..10 like OT6_RVPEND_* (so a
; target in y writes OT6_DEBIL-8,y).  The element bits a Debilitator added
; to this body this battle: revealed at once, and kept out of the species
; codex (Ot6Chip), because the weakness is this body's, not its species'.
; Cleared per slot by Ot6SeedShields at every seed.
OT6_DEBIL            := $edd8   ; 12 bytes
; #580: the element weaknesses an action has changed and the player has not
; seen change yet, as a difference: per monster slot (stride 2, in OT6_DEBIL's
; odd bytes), the bits of $3be0 the shield line still draws the old way.  Set
; where the weak byte moves (Ot6DebilReveal, Ot6WeakMove), cleared as the
; battle shows its message (Ot6MsgShown_ext) or the script or action ends
; (Ot6ShowFlush), and by every seed.
OT6_WEAKLATE         := OT6_DEBIL + 1
.assert OT6_DEBIL = OT6_BLADESPELL + 1, error, "the Debilitator mask must follow the RunicBlade state"
.assert OT6_DEBIL + 12 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Terra's Morph (ot6_trance.asm): the boost the Morph now executing was
; bought with (0-3), written at Cmd_03's head for every character's Morph and
; read when her morph status lands (UpdateMorph), after Ot6ActionEnd has
; already charged and cleared the pending byte.  Under 3 it picks the span,
; at 3 the morph lasts the battle.
OT6_MORPHBOOST       := $ede4
.assert OT6_MORPHBOOST = OT6_DEBIL + 12, error, "the Morph's boost must follow the Debilitator mask"
.assert OT6_MORPHBOOST <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; The boost aura's halo (ot6_aura.asm, Ot6AuraHalo): per-frame scratch, the
; body entries found and the scanline budget being granted.  Written before
; it is read on every frame anyone has a boost pending, but for what stands from
; one frame to the next, which InitBP clears: where the body was (AW_TOP,
; AW_BOT) and how many numerals are up (OT6_NUMN, below).  A running count's
; bytes stand too, and OT6_HALO_AT, which InitBP clears, says there is none.
OT6_AURAWORK         := $ede5   ; 59 bytes (AW_HIST+0..+14: Ot6AuraHalo clears OT6_AURABANDS+3)
.assert OT6_AURAWORK = OT6_MORPHBOOST + 1, error, "the aura's scratch must follow the Morph's boost"
.assert OT6_AURAWORK + 59 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
; The damage numeral's lift (Ot6NumLift_ext, ot6_numeral.asm): its four
; words of scratch (R, t, r, the candidate's edge).  The lift runs inside
; the battle NMI (BattleNMI -> UpdateSprites -> DrawDmgNumSprites), so its
; scratch must be bytes no main-loop code uses: the hud builder's stage
; (OT6_HUDSTAGE), its scratch until v0.56's review, is rebuilt and reused
; as the anchor search's scratch by Ot6BgHudLine in the main loop, and an
; NMI landing mid-build put R, t or an edge into a line's cells or its
; anchor (the final v0.56 replay's survey: wob_south_hunt's line at
; $543C, wor_passage_hunt's at $015F, wor_kt_guardian's on row 19).
; These are the aura's own copy temporaries (AW_Y, AW_HB, AW_XY, AW_TA,
; ot6_aura.asm): NMI-only as well, each written before it is read within
; one copy, and the aura runs later in the same NMI (Ot6FramePost_ext),
; after the lift has finished, so the two never hold them at once.
OT6_NUMLIFT          := OT6_AURAWORK + 36   ; 8 bytes
.assert OT6_NUMLIFT + 8 <= OT6_AURAWORK + 44, error, "the numeral lift's scratch must end before the aura's band history (AW_HIST)"

; The rows this frame's damage numerals come to rest on, for the halo to keep
; off the lines they bounce over (#593): noted by Ot6NumLift_ext as each is
; drawn (four threads, or ten targets hit at once), read by Ot6AuraHalo later
; in the same NMI, and their count zeroed there.  In the halo's temporaries AW_LO
; to AW_B0, which it writes only after that; the count is no one else's, so it is
; 0 on every frame with none up, and clear of the raster's scratch too (RR_*, +20
; to +29), written before the numerals are drawn.
OT6_NUMMAX           = 14
OT6_NUMROWS          := OT6_AURAWORK + 20   ; a byte each
OT6_NUMN             := OT6_NUMROWS + OT6_NUMMAX        ; word (InitBP: 0)
.assert OT6_NUMN + 2 <= OT6_NUMLIFT, error, "the numerals' rows must end before the lift's scratch"

; X-Magic's first spell refused for MP with its second still to come
; (ot6_boost.asm, Ot6FizzleDropBoost): a per-character bitmask (----1234,
; the OT6_COVERPAID shape).  Read when the second spell is refused too, so
; the boost neither spell bought is dropped.  Cleared for the actor by
; Ot6ActionEnd and wholesale by InitBP.
OT6_FIZZLED          := $ee20
.assert OT6_FIZZLED = OT6_AURAWORK + 59, error, "the X-Magic refusal mark must follow the aura's scratch"
.assert OT6_FIZZLED <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; This turn is a Mimic's copy (ot6_boost.asm, Ot6MimicKeep, #461): a
; per-character bitmask (----1234, the OT6_FIZZLED shape), set when
; mimicreplace writes the copy and read by Ot6MimicStealNone when a copied
; Steal finds nothing to take.  Cleared for the actor by Ot6ActionEnd and
; wholesale by InitBP.
OT6_MIMICCOPY        := $ee21
.assert OT6_MIMICCOPY = OT6_FIZZLED + 1, error, "the Mimic copy mark must follow the X-Magic refusal mark"
.assert OT6_MIMICCOPY <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; This turn's spells buy nothing with a boost (ot6_boost.asm, #463): a
; per-character bitmask (----1234, the OT6_FIZZLED shape).  Ot6QueueFold
; sets it when a Magic or Lore (or an X-Magic's first spell) is one the boost
; buys nothing on (Ot6SpellNoBoost, or Scan aimed at the party) and clears it
; when the spell, or an X-Magic's second, buys; Ot6ActionEnd drops the
; pending boost while it is set, then clears it.  A character's queue of any
; other command clears it too (an entry lost before its turn end ran would
; otherwise carry it into the next turn).  Cleared wholesale by InitBP.
OT6_SPELLNONE        := $ee22
.assert OT6_SPELLNONE = OT6_MIMICCOPY + 1, error, "the no-reward spell mark must follow the Mimic copy mark"
.assert OT6_SPELLNONE <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; The battle scratch ($3ecc-$3ed3, above) as the main thread left it when the
; NMI's OT6 work began (ot6_aura.asm, Ot6NmiScratchSave), put back before the
; NMI returns (Ot6NmiScratchRestore_ext).  Written before it is read on every
; NMI that reads it, so it needs no init.
OT6_NMISCR           := $ee23   ; 8 bytes
.assert OT6_NMISCR = OT6_SPELLNONE + 1, error, "the NMI's scratch save must follow the no-reward spell mark"
.assert OT6_NMISCR + 8 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
.assert OT6_SCR_COLS + 2 - OT6_SCR_SLOT2 = 8, error, "the NMI's scratch save covers $3ecc-$3ed3 in four words"

; Strago saw a monster inflict Berserk this battle (ot6_blue.asm, Strago's
; blue Bserk): set by Ot6BlueWatch from LearnLore while he is present and
; able, read by Ot6BlueLearn at the victory.  Cleared wholesale by InitBP.
OT6_BLUESEEN         := $ee2b
.assert OT6_BLUESEEN = OT6_NMISCR + 8, error, "the blue-magic mark must follow the NMI's scratch save"
.assert OT6_BLUESEEN <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; The under-monster HUD line's lead cell (#397): the cell left of the line's
; anchor, where the shield gauge's emblem stands (or the broken shield).  One
; tilemap word per monster slot, stride 2 by the slot offset 0,2..10, the
; same index the builder holds in y.  The shadow line (OT6_SHADOW, 14 bytes)
; keeps its layout; the flush writes this word first, at the anchor minus one.
; The builder writes it on every frame a line is live, before the line's
; anchor commits, so it needs no init.
OT6_HUDLEAD          := $ee2c   ; 12 bytes
.assert OT6_HUDLEAD = OT6_BLUESEEN + 1, error, "the hud lead cells must follow the blue-magic mark"
; (#563) the swing now resolving: bit 7, its character's Break Blade is
; running, so each hit takes a shield (Ot6BreakBladeTake); bits 4-5, the
; tier of the rune it carries; bit 1, the rune bit this target
; (Ot6TargetPre, for Ot6RuneWeakMul); bit 0, the element chip already took
; this target's shield (Ot6Chip), so a Break Blade hit takes no second.
; Written with OT6_RUNESWING.  $ee38 held OT6_GREYLIVE, the grey
; painter's wake flag, until #543 took the grey look for broken monsters away.
OT6_BLADESWING       := $ee38
.assert OT6_BLADESWING = OT6_HUDLEAD + 12, error, "the Break Blade swing flags sit in the free byte past the hud lead cells"
; The boost tier a Rage was started at, per character (4 characters, stride
; 2, indexed by the rager's entity offset): Ot6RageTierStore writes it at the
; start turn (Cmd_10 and FixPlayerAttack's cmd-$10 arm), Ot6RageCoin reads it
; on every possessed turn after.  BP is spent once, at the start, but the tier
; must outlive that action for the whole trance (Slot's OT6_SLOTTIER pattern
; at longer range).  One byte served while Gau was the only rager; Gogo with
; Rage in his commands raging beside him overwrote it, so whoever started last
; set the coin for both (kit-gau.md section 10.7).  Past InitBP's clear on
; purpose: it is read only while that rager's RAGE status is set, and the one
; writer of that status (Cmd_10's start) always records first, so a stale
; byte is never read (the OT6_DANCETIER contract).
OT6_RAGETIER         := $ee39   ; 8 bytes (4 characters, stride 2)
; (#563) the tier of the rune on a character's blade, 1-3 (the place of the
; spell that armed it in its line), in OT6_RAGETIER's odd bytes (by entity
; offset, stride 2): set with OT6_RUNE by Ot6RuneArm, read only while
; OT6_RUNE is non-zero, zeroed by InitBP.
OT6_RUNETIER         := OT6_RAGETIER + 1
.assert OT6_RAGETIER = OT6_HUDLEAD + 13, error, "the rage tier must sit one free byte past the hud lead cells"
.assert OT6_RAGETIER >= OT6_SHADOW + $70, error, "OT6 rage tier must sit PAST InitBP's shadow clear (it is stored per trance, not per battle)"
.assert OT6_RAGETIER + 8 - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; The break, as the player sees it, lands with the hit (#539).  An action's
; hits are all computed before its battle script plays them, so a chip
; changes OT6_SHIELD_CUR and OT6_BROKEN_TICKS frames before the hit that made
; it is drawn.  While a monster's gauge is HELD (its slot's bit in OT6_HOLD,
; slot s = bit s), the HUD draws OT6_SHOWN instead of the live state: the
; gauge as of the last hit shown, $80 for broken, else the count (0 =
; shieldless), and $40 for a monster the hits shown have killed.  The first
; take of an action holds the slot at the state it found (Ot6Hold), and so
; does the first numeral an action queues for a monster it took nothing
; from, so its line does not vanish before the blow that kills it shows.
; Each damage numeral the action queues for a held monster pushes an event
; onto the OT6_EVQ ring: the battle-script queue
; offset of that numeral command, the slot offset, the gauge after that
; pass, and the weaknesses pending then.  Ot6RevealPoll pops each event as
; the script reaches its numeral, so the count, the reveal, the break flash
; and its sound land with that hit; the script's end (Ot6ShowFlush) pops
; the rest and releases every hold.  Display only: every rule reads the
; live state.  EVHEAD == EVTAIL is empty; a full ring drops the event, and
; the flush still shows the state.  OT6_MULCTR is the last-seen multi-target
; numeral counter w7e7b3d (BtlGfx_04 zeroes it, and so does
; Ot6ScriptBegin_ext).  InitBP clears the hold, the ring and the BP marks.
OT6_EVLEN            = 5        ; tag, slot offset, gauge, elements, classes
OT6_EVN              = 32
OT6_SHOWN            := $ee41   ; 12 bytes, stride 2 by slot offset
OT6_HOLD             := $ee4d
OT6_EVHEAD           := $ee4e
OT6_EVTAIL           := $ee4f
OT6_MULCTR           := $ee50
OT6_EVQ              := $ee51   ; OT6_EVN * OT6_EVLEN bytes
.assert OT6_SHOWN = OT6_RAGETIER + 8, error, "the held gauges must follow the rage tier"
.assert OT6_HOLD = OT6_SHOWN + 12, error, "the hold mask must follow the held gauges"
.assert OT6_EVQ = OT6_MULCTR + 1, error, "the event ring must follow its counters"
.assert OT6_EVQ + OT6_EVN * OT6_EVLEN - 1 <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; The boost display (#540, Ot6PipStage in ot6_hud.asm).  OT6_BPMARK: bits
; 0-3, the character in that slot has begun the action its pending boost is
; for (set at its turn's head, Ot6BpBegin; cleared by Ot6ActionEnd); bits
; 4-7, the point its last turn earned is not shown yet (set by Ot6ActionEnd's
; regen, cleared when its window opens or its next turn begins).
; OT6_BPDEFER: bits 0-3, a runic absorb's point whose spell has not landed
; (cleared on the damage numeral with the cover's OT6_PIPPEND).  OT6_PIPROWW:
; each name row's staged cell word; OT6_PIPDIRTY: the rows the nmi flush
; must write first; OT6_PIPLIVE: the party window has drawn its rows this
; battle; OT6_PIPRR: the row the flush rewrites next when none is dirty.
; InitBP clears all of them, the four row words and PIPRR included (each was
; read before written after power-on until the v0.46 review).
OT6_BPMARK           := $eef1
OT6_BPDEFER          := $eef2
OT6_PIPROWW          := $eef3   ; 4 words, by menu row
OT6_PIPDIRTY         := $eefb
OT6_PIPLIVE          := $eefc
OT6_PIPLIVE_ON       = $07      ;   (what it is then: the flush's eor, $34 ^ $33)
OT6_PIPMAP           := $eefd   ; the flush's other factor, the byte after it: 1,
                                ;   the rows are painted in the map at $7900 too;
                                ;   0, they are not (Short, #592: Ot6ShortStage)
.assert OT6_BPMARK = OT6_EVQ + OT6_EVN * OT6_EVLEN, error, "the boost marks must follow the event ring"
.assert OT6_PIPROWW = OT6_BPDEFER + 1, error, "the pip rows must follow the absorb marks"
.assert OT6_PIPDIRTY = OT6_PIPROWW + 8, error, "the dirty mask must follow the pip rows"
.assert OT6_PIPMAP = OT6_PIPLIVE + 1, error, "the flush reads the two as a word"
.assert OT6_PIPMAP <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Relm's kit (#538, ot6_paint.asm; docs/design/kit-relm.md).  All battle
; state, cleared by InitBP; the three monster masks also per slot by
; Ot6SeedShields (a Cmd_20 reload never carries a mark onto a new body).
; OT6_TINT: a Tint's turns left, per character (stride 2, by entity offset),
; counted down by Ot6ActionEnd; OT6_TINTELEM: its colour (element bits).
; OT6_GIFT: the characters holding Portrait's gift (----4321, $3018's
; shape).  OT6_VARNISH: the characters holding a coat; OT6_VARNISHING: the
; ones the action now resolving spent its coat on (its later hits miss
; too), cleared at every action's end.  OT6_GESTURED: the characters whose
; turn a Gesture gave (that turn cannot Gesture), cleared at its end.
; OT6_STILLMARK: the monsters Still Life waits on (slot s = bit s);
; OT6_STILLHELD: the ones whose break it is holding now; OT6_UNDERPAINT:
; the ones Underpainting waits on.
OT6_TINT             := $eefe   ; 8 bytes
OT6_TINTELEM         := $ef06   ; 8 bytes
OT6_GIFT             := $ef0e
OT6_VARNISH          := $ef0f
OT6_VARNISHING       := $ef10
OT6_GESTURED         := $ef11
OT6_STILLMARK        := $ef12
OT6_STILLHELD        := $ef13
OT6_UNDERPAINT       := $ef14
; #580: what the boost cells and Relm's marks still show the old way until the
; action that changed it lands (Ot6ShowFlush, Ot6PipPending).  OT6_PIPLATE:
; per character (by entity offset, in OT6_TINT's odd bytes), the points a
; Filch or a Bestow has banked and not shown.  In OT6_TINTELEM's odd bytes:
; OT6_GIFTLATE, the characters whose gift's raise is not shown (----4321);
; OT6_UNDERLATE, the monsters whose Underpainting mark has come or gone
; unshown (slot s = bit s; its spending shows with the hit's own numeral,
; Ot6EvApply); OT6_STILLLATE, those whose Still Life mark has come unshown.
OT6_PIPLATE          := OT6_TINT + 1
OT6_GIFTLATE         := OT6_TINTELEM + 1
OT6_UNDERLATE        := OT6_TINTELEM + 3
OT6_STILLLATE        := OT6_TINTELEM + 5
; #587: the passes of the Fight now resolving that a boost added, two a point
; (Ot6FightBoost): the count runs down, so a pass with $3a70 below this is one
; of them, and the off hand sits it out (Ot6SwingPower).  OT6_TINTELEM's last
; odd byte; cleared with OT6_PASSRETARGET at every action's start and end.
OT6_EXTRASW          := OT6_TINTELEM + 7
.assert OT6_TINT = OT6_PIPMAP + 1, error, "the painter's state must follow the flush's map"
.assert OT6_TINTELEM = OT6_TINT + 8, error, "the Tint colours must follow the Tint turns"
.assert OT6_GIFT = OT6_TINTELEM + 8, error, "the gift mask must follow the Tint colours"
.assert OT6_UNDERPAINT = OT6_GIFT + 6, error, "the painter's masks are six bytes"
.assert OT6_UNDERPAINT <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Shadow's hobble and pin (#546, ot6_pin.asm; docs/design/kit-shadow-pin.md).
; All battle state, cleared by InitBP.  OT6_PINNING: the monsters a throw this
; action is pinning (slot s = bit s), set by Ot6Pin where it queues the Stop
; and consumed by Ot6StopTicks as the Stop lands (the pin's 8 ticks, not
; vanilla's 18); also cleared per slot by Ot6SeedShields and whole at every
; script's and action's end (Ot6ShowFlush), so a pin never outlives its
; action.  OT6_MARKCELL: per slot, the mark the shield line should show
; before its emblem (0 free, 1 hobbled: Slow, 2 pinned: Stop, 3 a lit fuse:
; #561, ot6_fuse.asm), written by
; Ot6BgHudLine every frame a line is live (the held mark while the slot is
; held, #539, else the live status).  OT6_MARKSHOWN: the slots whose mark
; cell the nmi flush last wrote with a mark, so a mark that ends is blanked
; once (slot s = bit s).  The held mark itself is OT6_SHOWN's odd byte.
OT6_PINNING          := $ef15
OT6_MARKCELL         := $ef16   ; 6 bytes, by monster slot
OT6_MARKSHOWN        := $ef1c
.assert OT6_PINNING = OT6_UNDERPAINT + 1, error, "the pin mask must follow the painter's masks"
.assert OT6_MARKCELL = OT6_PINNING + 1, error, "the mark cells must follow the pin mask"
.assert OT6_MARKSHOWN = OT6_MARKCELL + 6, error, "the shown-mark mask must follow the mark cells"
.assert OT6_MARKSHOWN <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; Bahamut's Limit Break (#550, ot6_esper.asm Ot6DmgCap): the characters whose
; damage caps at OT6_LIMIT instead of 9999 ($3018's bits, ----4321).  Each
; seated character's bit is set or cleared by Ot6EsperBattleInit from its
; count on Bahamut, InitBP having cleared the byte first; no mid-battle path
; loads a character, so the mask stands for the battle.
OT6_LIMITBREAK       := $ef1d
.assert OT6_LIMITBREAK = OT6_MARKSHOWN + 1, error, "the limit-break mask must follow the shown-mark mask"
.assert OT6_LIMITBREAK <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
; The caster of the spell CalcReflectDmg is bouncing, $80 | its entity offset
; (0 = no bounce running): set at that routine's entry (Ot6ReflectBegin) and
; cleared after its target loop (Ot6ReflectNowhere), so Ot6DmgCap judges the
; caster, not the reflector, and the byte never outlives the bounce.  InitBP
; clears it too.
OT6_REFLCASTER       := $ef1e
.assert OT6_REFLCASTER = OT6_LIMITBREAK + 1, error, "the bounce's caster must follow the limit-break mask"
.assert OT6_REFLCASTER <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"
; (#563) the rune's elements the weapon swing now resolving does not already
; carry (Ot6RuneSwing), which Ot6TargetPre adds to the hit on a body they
; bite and takes off again for the next; zeroed with OT6_RUNESWING at every
; attack's load.  The shadow tail's last byte.
OT6_RUNEADD          := $ef1f
.assert OT6_RUNEADD = OT6_REFLCASTER + 1, error, "the rune's added bits must follow the bounce's caster"
.assert OT6_RUNEADD <= $ef1f, error, "OT6 shadow tail exceeds the measured-free range ($f120+ is PushMode7Vars')"

; What the HUD last drew from (#583, ot6_hud.asm "what is rebuilt when").
; The main loop used to rebuild every shield line, search every line's row
; and stage every boost cell on every tick: 71 of the ~110 scanlines six
; enemies leave it, and a tick that misses its vblank drops a frame.  Now a
; tick compares the state the display is made from with the copies here and
; redoes only what moved.  Main loop only: nothing in the battle NMI reads or
; writes these (the raster's bytes between them apart; and the numeral lift
; reads OT6_LK_POS, words the main loop writes whole, for a stacked body's
; numeral, #593).  Zeroed by InitBP; 0 in a slot's OT6_LK_GR is "no line".
; The range $ef20-$f11f is the rest of the free range named above.
OT6_LK               := $ef20
OT6_LK_GR            := OT6_LK+0        ; 6 words, by slot offset: the gauge
                                        ;   drawn ^ $ff, revealed elements
OT6_LK_BLANK         = $02              ; (no gauge reads $fd: a line blanked
                                        ;   where it stands while a script runs,
                                        ;   its body off its place or not seen)
OT6_LK_CLS           := OT6_LK+12       ; type weaknesses, revealed types
OT6_LK_ELEM          := OT6_LK+24       ; element weaknesses as seen: less
                                        ;   what the body absorbs and
                                        ;   OT6_WEAKLATE (even bytes)
OT6_LK_MAX           := OT6_LK+36       ; the full gauge (even bytes)
OT6_RT_ON            := OT6_LK_ELEM+1           ; #590, above
OT6_RT_STATE         := OT6_LK_ELEM+3
OT6_RT_ROWS          := OT6_LK_ELEM+5
OT6_RT_SHOWN         := OT6_LK_ELEM+7
OT6_RT_COPY          := OT6_LK_ELEM+9
OT6_RT_W34           := OT6_LK_ELEM+11
OT6_LK_BG            := OT6_LK_MAX+1            ; #589: the battle background
OT6_CLOUDS           := OT6_LK_MAX+3            ;   the lines were drawn for, and
                                                ;   whether it has clouds there
OT6_LK_TURN          := OT6_LK_MAX+5            ; counts the ticks: the keys past
                                                ;   the gauge on every second one
OT6_LK_POS           := OT6_LK+48       ; where the line was placed from: the
                                        ;   sprite's column, its last row
OT6_LK_PAINT         := OT6_LK+60       ; 3 bytes: OT6_STILLMARK, _STILLHELD,
                                        ;   _UNDERPAINT
OT6_LK_PLACE         := OT6_LK+63       ; bit 0: the lines' rows are to be
                                        ;   searched on the next quiet tick;
                                        ;   bit 1: a line grew (#572), and that
                                        ;   alone need not wait for one;
                                        ;   bit 2: a line held its place for a
                                        ;   numeral, searched again once the
                                        ;   numerals are gone (bit 7: held this
                                        ;   pass); bit 3: a stack's line was
                                        ;   handed to another of its bodies
                                        ;   while a script runs (#593,
                                        ;   Ot6StackHide), placed at once
OT6_LK_SHOWN         := OT6_LK+64       ; the tick's shift copies of $201e and
OT6_LK_HELD          := OT6_LK+65       ;   OT6_HOLD, and whether any line may
OT6_LK_MARKS         := OT6_LK+66       ;   have a mark to stage
OT6_PK               := OT6_LK+67       ; 8 words: what the boost cells were
                                        ;   staged from (Ot6PipStage)
OT6_PK_FORCE         := OT6_PK+16       ; the last tick staged every row
OT6_PK_PULSE         := OT6_PK+17       ; its pulsing character, + 1 (0 none)
OT6_LK_SIZE          = 98               ; (even: InitBP clears words, and the
                                        ;   halo's budget below with them)
OT6_LK_LATE          := OT6_LK+92       ; 2 words: OT6_UNDERLATE, _STILLLATE
.assert OT6_LK = OT6_RUNEADD + 1, error, "the HUD's keys must follow the rune's added bits"
; The halo's standing budget (#583, ot6_aura.asm).  NMI only, as the aura's
; scratch is: the main loop never touches these, nor the NMI those above.
OT6_HALO             := OT6_PK_PULSE+1
OT6_HALO_SLOT        := OT6_HALO+0      ; whose budget it is: the character's
                                        ;   slot + 1, 0 none yet
OT6_HALO_TOP         := OT6_HALO+1      ; copies its top half's fullest band has
OT6_HALO_BOT         := OT6_HALO+2      ;   room for, and its bottom half's
OT6_HALO_END         := OT6_HALO+3      ; the frame's sprites ($71) as that
                                        ;   count began
OT6_HALO_AT          := OT6_HALO+4      ; word: where the running count stands
                                        ;   (entry * 4; 0 = start a new one)
OT6_HALO_NEW         := OT6_HALO+6      ; the sprites as it began
OT6_HALO_Y           := OT6_LK_LATE+4   ; the body's row as its count began
; #593: bit k (Ot6HitBitTbl), slot k's body stood on another row at a quiet
; tick (OT6_LK_POS's row changed) since its line was last placed: the numeral
; hold (Ot6HudPlace) does not keep that line's place.  Main loop only
OT6_LK_ROWMOVED      := OT6_LK+97
.assert OT6_LK_ROWMOVED = OT6_HALO_Y + 1 && OT6_LK_ROWMOVED + 1 <= OT6_LK + OT6_LK_SIZE, error, "the moved rows' bits sit in the HUD keys' last byte, inside InitBP's clear"
.assert OT6_HALO_Y + 1 <= OT6_LK + OT6_LK_SIZE, error, "InitBP must clear the halo's row"
.assert OT6_HALO_NEW + 1 <= OT6_LK_LATE && OT6_LK_LATE + 4 <= OT6_LK + OT6_LK_SIZE, error, "the HUD's late marks must follow the halo's budget, inside InitBP's clear"
.assert OT6_HALO_NEW + 1 <= OT6_LK + OT6_LK_SIZE, error, "InitBP must clear every HUD key and the halo's budget"
.assert OT6_LK + OT6_LK_SIZE <= $f120, error, "the HUD's keys exceed the free range ($f120+ is PushMode7Vars')"
; The battlefield's $2105-$2108 values as the NMI's flush last saw them
; (Ot6BgHudFlush_ext): the two battlefield entries of hdma #3's tables
; (btlgfx_main.asm _c2d11e, _c2d12e) read these, not w7e896f.  Written by the
; flush on every NMI, before the NMI turns hdma on, so never read unwritten.
OT6_BGMODE           := OT6_LK+OT6_LK_SIZE      ; 4 bytes
.assert OT6_BGMODE + 4 <= $f120, error, "the bg mode's copy exceeds the free range ($f120+ is PushMode7Vars')"
; An attack's name box on its way up (ot6_namebox.asm).  OT6_BOXHIDE: nonzero
; from the box's open to its show: its text rows are hidden while bg1, the
; box, is off.  Written by the main loop, read by the NMI; zeroed by InitBP.
; OT6_BOXMAIN: the main screen's layers (w7e898d) to show the box with.
OT6_BOXHIDE          := OT6_BGMODE+4
OT6_BOXMAIN          := OT6_BGMODE+5
.assert OT6_BOXMAIN + 1 <= $f120, error, "the name box's bytes exceed the free range ($f120+ is PushMode7Vars')"
; A line with more than four weaknesses (#572).  A monster's line is its lead
; cell, its count and a cell a weakness; OT6_SHADOW and OT6_HUDLEAD hold the
; first six cells, all that most lines have.  A longer ("wide") line also
; stands in OT6_WIDECELLS whole, lead first, and the flush sends it from there
; by dma.  The most a body can show is OT6_WEAK_MAX: three weapon types and,
; once Debilitators have added every element, all eight
; (tools/check_hud_rows.py).  Widths are in bytes of map, two a cell.
; InitBP clears the block.
OT6_WEAK_MAX         = 11
OT6_LINE_MIN         = 12                       ; six cells
OT6_LINE_MAX         = (2 + OT6_WEAK_MAX) * 2   ; thirteen
OT6_WIDEBLOCK        := OT6_BOXMAIN+1
; a line's width as last built, 12-26: words by slot offset.  Main loop only
OT6_LINEW            := OT6_WIDEBLOCK+0
; what a wide line has in the map at the flush's "prev" address, so that a
; line that moves or ends is blanked whole (0: a line of six cells, or none):
; words by slot offset.  Written by the NMI, read by the main loop too
OT6_WPREV            := OT6_WIDEBLOCK+12
OT6_WIDEANY          := OT6_WIDEBLOCK+24        ; word: nonzero once a wide
                                                ;   line has been placed
; word: the flush has written this veil's fill over the lines.  NMI only
OT6_VEILED           := OT6_WIDEBLOCK+26
; the builder's stage (#573): a line's cells as Ot6BgHudLine builds them (the
; count, the weaknesses, then the lead cell), copied into the line whole at
; the build's end; then the row search's scratch.  Main loop only
OT6_HUDSTAGE         := OT6_WIDEBLOCK+28        ; 26 bytes
OT6_HUDSTAGE_LEAD    := OT6_HUDSTAGE+2+2*OT6_WEAK_MAX
; six records of 28 bytes, a slot's at twice its shadow line's offset: the
; thirteen cells, then OT6_WIDE, the width the flush draws the line at by dma
; (0: it draws the six cells of the shadow).  Written by the main loop, the
; width after the line's place; read by the NMI (the flush, the numeral's lift)
OT6_WIDECELLS        := OT6_HUDSTAGE+OT6_LINE_MAX
OT6_WIDE             := OT6_WIDECELLS+OT6_LINE_MAX
OT6_WIDE_STRIDE      = OT6_LINE_MAX+2
.assert OT6_WIDE_STRIDE = 2 * 14, error, "a wide line's record is at twice its shadow line's offset"
OT6_WIDEBLOCK_SIZE   = 28 + OT6_LINE_MAX + 6 * OT6_WIDE_STRIDE
; #590: the three hdma tables (six rows and the battlefield around them are
; thirteen spans at most, then the windows' and the end byte), each row with a
; line (its number from OT6_FIELD_TOP in the high nibble, its span's in the
; low), and what the lines' rows read ($2105-$2108, $2109-$210c).  They end
; before OT6_GILLINE
OT6_RT_TABLE         = 13*3+3+1
OT6_RT2              := OT6_WIDEBLOCK+OT6_WIDEBLOCK_SIZE
OT6_RT3              := OT6_RT2+OT6_RT_TABLE
OT6_RT6              := OT6_RT3+OT6_RT_TABLE
OT6_RT_ROW           := OT6_RT6+OT6_RT_TABLE    ; 6 bytes
OT6_RT_MODE          := OT6_RT_ROW+6            ; 4 bytes
OT6_RT_SC            := OT6_RT_MODE+4           ; 4 bytes
OT6_RT_NEW           := OT6_RT_SC+4             ; word
OT6_RT_PIC           := OT6_RT_NEW+2            ; word
; nonzero: no glow and no arrow but an action's under way.  Bit 0, no enemy is left
; standing and none is on its way (set once no script runs, cleared by the tick that
; finds one, or one coming: Ot6FoeOnWay); bit 7, the fight has been
; called over (Ot6FightOver)
OT6_NOFOE            := OT6_RT_PIC+2            ; byte
; The top of the free range ($ef20-$f11f).  OT6_GILLINE: the side window's
; price line for Coin Toss, then Hired Help, seven words each, made as the row
; is drawn (Ot6GilLine) and read only while w7e6178 holds that row's mark
; (Ot6NeedLine).
; L and R: OT6_RHELD and OT6_LHELD, the frames each has been down, and OT6_LRQ,
; eight presses the main loop has yet to take (Ot6LrFrames writes all three, in
; the nmi; a press is %b0LR kkss, ss the slot, kk OT6_LR_ALONE..., b no list up).
OT6_GILLINE_LEN      = 14
OT6_GILLINE          := $f0fa   ; 28 bytes
OT6_RHELD            := OT6_GILLINE+2*OT6_GILLINE_LEN
OT6_LHELD            := OT6_RHELD+1
OT6_LRQ              := OT6_RHELD+2     ; 8 bytes
.assert OT6_GILLINE >= OT6_NOFOE + 1, error, "the raster's tables run into the gil lines"
.assert OT6_LRQ + 8 <= $f120, error, "the gil lines exceed the free range ($f120+ is PushMode7Vars')"
.assert OT6_STILLHELD = OT6_STILLMARK + 1 && OT6_UNDERPAINT = OT6_STILLHELD + 1, error, "the HUD compares the painter's three masks as two words"
.endif
