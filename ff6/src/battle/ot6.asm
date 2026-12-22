; ------------------------------------------------------------------------------
; OT6 — Octopath Traveler mechanics module
;
; New code and data live in expanded bank $F0 (segment "ot6_code"), reached
; from vanilla banks via jsl; vanilla-bank edits are minimal hook shims so
; bank $C2 stays under its fixed segment offsets.
;
; per-entity state (unused vanilla battle RAM, zeroed by InitBattle):
;   $3e38,X  current shield points (0 = broken or shieldless)
;   $3e39,X  max shield points
;   $3e88,X  broken timer (nonzero = broken; ticks with status counters)
;   $3e89,X  revealed weakness elements (bitmask, same bits as $3be0)
;   $3e9c,X  characters: boost points (0-5) · monsters: class weaknesses
;   $3e9d,X  characters: pending boost (0-3) · monsters: revealed classes
; entity offsets: $00-$06 characters, $08-$12 monsters. the split $3e9c
; table works because every consumer is entity-gated (cmp #$08) — bp code
; never touches monster rows, class code never touches character rows.
; ------------------------------------------------------------------------------

        .include "ot6_memory.inc"
        .include "ot6_rand.inc"     ; macro only -- emits nothing, segment-agnostic

.segment "ot6_code"

; width discipline: callers vary (battle init calls some hooks with 8-bit
; index registers). every entry point either (a) uses only width-agnostic
; instructions — no index immediates, no pushes — or (b) does php + longi
; and restores. entity-offset checks use tya/cmp (width-neutral), never
; cpy #imm. a-width is 8-bit at every hook site.
.a8
.i16

; ------------------------------------------------------------------------------
        .include "ot6_codex.asm"
        .include "ot6_break.asm"
        .include "ot6_icons.asm"
        .include "ot6_boost.asm"
; bank $f0 is laid out by emission order, so this list's order is load-bearing:
; reordering these includes moves every symbol after the swap.
        .include "ot6_bushido.asm"      ; cyan: boost -> tech, battle side
        .include "ot6_divine.asm"       ; oblivion + assassinate, resolution gates
        .include "ot6_cmdmenu.asm"      ; blitz/tools/dance/bushido battle submenus
        .include "ot6_loadout.asm"      ; bushido field configurator + row prices
        .include "ot6_boostdmg.asm"     ; the damage-verb half of the boost canon
        .include "ot6_steal.asm"        ; locke: boost on the steal roll
        .include "ot6_slot.asm"         ; setzer: boost-tiered reels
        .include "ot6_rage.asm"         ; gau: rage loadout, page, and coin
        .include "ot6_lore.asm"         ; strago: lore loadout + mask
        .include "ot6_cover.asm"        ; true knight: a cover pays a boost point
        .include "ot6_thief.asm"        ; locke: steal submenu, filch, bestow
        .include "ot6_hud.asm"
        .include "ot6_progression.asm"

; weapon/ability class data (m3)
        .include "ot6_class.asm"

; multi-hit hit counts, appended after the block above rather than inserted
; into it, so no existing symbol in bank $f0 moves.
        .include "ot6_hitcount.asm"

; setzer's kit (his table behind Slot, Coin Toss, Hired Help, Jackpot),
; appended for the same reason: nothing already in bank $f0 moves.
        .include "ot6_setzer.asm"

; a pass OT6 added stays on its aim (#545; it retargeted before), appended for the same
; reason.
        .include "ot6_passes.asm"

; a boosted Magicite draws an esper its boost pays for (#368), appended for
; the same reason.
        .include "ot6_magicite.asm"

; the Break spell takes shields (#398), appended for the same reason.
        .include "ot6_breakspell.asm"

; Edgar's Overclock (#378), appended for the same reason.
        .include "ot6_overclock.asm"

; Celes's RunicBlade (#378), appended for the same reason.
        .include "ot6_runicblade.asm"

; Terra's Trance (#378), appended for the same reason.
        .include "ot6_trance.asm"

; Debilitator reveals the weakness it adds (#378), appended for the same reason.
        .include "ot6_debilitator.asm"

; Dance's terrain roll on the boost's ladder (#473), appended for the same
; reason.
        .include "ot6_dance.asm"

; Umaro's kit (#380), appended for the same reason.
        .include "ot6_umaro.asm"

; Strago's Analyze (#381), appended for the same reason.
        .include "ot6_analyze.asm"

; the boost aura (#445), appended for the same reason.
        .include "ot6_aura.asm"

; Shadow's tricks (#383), appended for the same reason.
        .include "ot6_shadow.asm"

; the Cursed Shield's count (#387), appended for the same reason.
        .include "ot6_gear.asm"

; Strago's blue Bserk, appended for the same reason.
        .include "ot6_blue.asm"

; a reflected spell with nowhere to land shows no bounce (#520), appended for
; the same reason.
        .include "ot6_reflect.asm"

; reach for the single-target statuses, and the boost's last refusals (#469),
; appended for the same reason.
        .include "ot6_reach.asm"

; the esper ladder (#328), appended for the same reason.
        .include "ot6_esper.asm"

; dense ability lists (#541), appended for the same reason.
        .include "ot6_dense.asm"

; Relm's kit, the painter's list behind Sketch (#538), appended for the same
; reason.
        .include "ot6_paint.asm"
        .include "ot6_paintfx.asm"

; Shadow's hobble and pin (#546), appended for the same reason.
        .include "ot6_pin.asm"

; Relm's field Painter page's row leaf (#549), appended for the same reason.
        .include "ot6_paintpage.asm"

        .include "ot6_numeral.asm"      ; #550: five-digit damage numerals

; General Leo's reveal (#552), appended for the same reason.
        .include "ot6_leo.asm"

; Gogo's full kits (#547), appended for the same reason.
        .include "ot6_gogo.asm"

; a break cancels a boss's lit fuse (#561), appended for the same reason.
        .include "ot6_fuse.asm"

; celes: the rune on her blade and the Rune Knight's list behind Runic (#563)
        .include "ot6_rune.asm"

; her field Rune Knight page's row leaf and help lines (#563), after it
        .include "ot6_runepage.asm"

; the Dragoon Boots' spear permit (#567), appended for the same reason.
        .include "ot6_spear.asm"

; the attack-name box centred on its own rows (#570), appended for the same
; reason.
        .include "ot6_namebox.asm"

; the shield lines while an attack plays (#590), appended for the same reason.
        .include "ot6_raster.asm"

; an element's icon beside what carries it (#591), appended for the same
; reason.
        .include "ot6_elemicon.asm"

; what a grey kit row is short of (#592), appended for the same reason.
        .include "ot6_needs.asm"

; B goes on with a text box as A does (v0.59), appended for the same reason.
        .include "ot6_dlgkey.asm"

; the field Blitz page's help line, a locked row's included (the v0.62 opening
; audit), appended for the same reason.
        .include "ot6_blitzpage.asm"

; v0.64: stolen gil given back as it was taken (the World of Ruin audit), its
; code in bank $f1 after the Rage list's.
        .include "ot6_stolengil.asm"

; v0.64: the weakness banner as the line shows it (the World of Ruin audit),
; its code in bank $f1.
        .include "ot6_weakline.asm"

; v0.65: an open list priced again as the fight is decided (#595), its code in
; bank $f1 after the weakness banner's.
        .include "ot6_listover.asm"

; v0.65: the faults the abilities coverage found, their code in bank $f1 after
; the open list's.
        .include "ot6_abilityfix.asm"

; v0.49 appended three modules here (the Painter page's leaf, the numerals,
; Leo's reveal); the bank's code is reached by jsl with 16-bit operands
; inside it, so all of it must stay in bank $f0.
.assert * <= $f10000, error, "ot6_code overflows bank $f0"
