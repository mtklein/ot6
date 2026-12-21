.ifndef CODE_EXT_INC
CODE_EXT_INC = 1

; field module
.global LoadMapCharGfx_ext, CheckBattleWorld_ext, DoPoisonDmg_ext
.global DecTimersMenuBattle_ext

; battle module
.global Battle_ext, UpdateBattleTime_ext
.global UpdateEquip_ext, CalcMagicEffect_ext

; ot6 module (bank f0, part of battle object)
.global Ot6LoadFontIcons_ext
.global Ot6AbilityPad_ext
.global Ot6MagitekIcon_ext, Ot6LoreIcon_ext
.global Ot6SpellListName, Ot6EsperListName, Ot6KitListElem ; #591: an element's
                                 ;   icon beside what carries it
                                 ;   (ot6_elemicon.asm): the battle's lists
.global Ot6MenuItemIcon, Ot6MenuShopIcon, Ot6MenuSpellIcon ;   ... and the menus
.global Ot6MenuEsperIcon, Ot6MenuLoreIcon, Ot6MenuRuneIcon, Ot6MenuBlitzIcon
.global Ot6MenuTechIcon, Ot6LoadoutHelpLine, Ot6LoadPageDescPtrs, Ot6LoadPageDescStr ; #592: the
                                 ;   SwdTech page's icons and help (ot6_needs.asm)
.global Ot6ToolListIcon_ext
.global Ot6BgHud_ext, Ot6BgHudFlush_ext, Ot6PipGlyph_ext, Ot6PipAllies_ext, Ot6PipDef_ext
.global Ot6NumSingle_ext, Ot6NumMulti_ext  ; #550 five-digit numerals
.global Ot6NumLift_ext  ; #573 a numeral above its target's shield line
.global Ot6NameBoxOpen_ext, Ot6SpecialBoxOpen_ext, Ot6NameBoxShow_ext
.global Ot6CondemnDigit     ; a Condemned count readable in the boost glow
.global Ot6GfxCmdFold_ext       ; #554: a folded strike's beat (ot6_hitcount)
.global Ot6WindowOpenNames_ext  ; #548: a window's open stages the names (ot6_hud)
.global DrawCharNames, NextGfxCmdData   ; btlgfx, for those two (jsr_c1)
.global Ot6ActionEnd, Ot6BoostDmg, Ot6InitBP
.global Ot6WeaponSpellQueued, Ot6WeaponSpellPass
.global Ot6CodexSaveAs          ; copy slot-local weakness knowledge on Save As
.global Ot6CodexNewGame, Ot6CodexLoaded, Ot6PowerOnClear
.global Ot6BushidoTier
.global Ot6Oblivion              ; divine: Cleave, instant death or the heavy cut
.global Ot6Assassinate           ; divine: Shadow, a 3-BP hit kills a Broken non-boss
.global Ot6StealBoostLevel, Ot6StealSlot   ; boost-tiered steal (chance verb)
.global Ot6SlotRig, Ot6SlotDrift           ; boost-tiered Slot (chance verb):
.global Ot6SlotMiss, Ot6SlotCommit         ;   rig/drift/miss tiers + the
                                           ;   stored-tier charge at commit
.global Ot6ThiefListOpen         ; #55 locke's kit: steal -> tools-shell submenu
.global Ot6ThiefExec             ;   Cmd_05's execute-side dispatch (the kit's rows)
.global Ot6MugCheck              ;   Cmd_05's head: the Mug row runs as Capture
.global Ot6KitListName           ;   ListTextCmd_0f: SwdTech and thief-row names
.global Ot6ThiefBannerName       ;   attack name type 3: a thief row's banner
.global Ot6ThiefPageRow          ;   the field Thief page's rows: id, name, gate
.global Ot6ThiefName             ;   the later thief rows' 10-letter list names
.global Ot6RuneListOpen          ; #563 celes's kit: runic -> tools-shell list
.global Ot6RuneExec              ;   Cmd_0b's execute-side dispatch (the rows)
.global Ot6SignsStage            ;   the four rows' signs put back in the name buffer
.global Ot6BladeSwing            ;   #582: ... and the one Fight a blade row goes on to
.global Ot6TargetPre             ;   CalcTargetDmg: the rune joins a weak body's hit
.global Ot6RuneWeakMul           ;   ... and its tier multiplies it
.global Ot6SwingPal_ext          ;   InitWeaponAnim: the swing's colour
.global LoadSpriteAnimPal        ;   btlgfx, for that one's tail
.global Ot6RunePageRows          ;   the field Rune Knight page's rows and prices
.global Ot6RunePageOpens         ;   the Skills list's RuneKnt row: white or grey
.global Ot6RuneName              ;   the list's 12-tile names
.global Ot6RunePageDescPtrs, Ot6RunePageDescStr  ;   its help lines (kit_pages.py)
.global Ot6BlitzPageDescPtrs, Ot6BlitzPageDescStr  ; the Blitz page's locked lines (kit_pages.py)
.global Ot6BlitzPageDesc_ext     ;   and its help line, learned or not (ot6_blitzpage.asm)
.global Ot6PaintListOpen         ; #538 relm's kit: sketch -> tools-shell list
.global Ot6PaintExec             ;   Cmd_0d's execute-side dispatch (the rows)
.global Ot6KitConfirm            ;   the tools-shell confirm in modes 4-6
.global Ot6VarnishGate           ;   CheckHit's exit: a coat turns a hit
.global Ot6PaintPageRow          ;   the field Painter page's rows: id or $ff
.global Ot6PaintName             ;   the list's 10-letter names
.global Ot6ThiefPageDescPtrs, Ot6ThiefPageDescStr  ; #549: the field pages'
.global Ot6PaintPageDescPtrs, Ot6PaintPageDescStr  ;   help lines (kit_pages.py)
.global Ot6PaintBase             ;   a row's base price: the list's Qty, and
                                 ;   the field Painter page's price column
.global Ot6SetzerListOpen        ; setzer's kit: slot -> tools-shell table
.global Ot6SetzerConfirm         ;   the Slot row chains to the reels
.global Ot6SetzerExec            ;   Cmd_0f's dispatch (coin toss/hired help/jackpot)
.global Ot6SetzerEffect          ;   the row's attack props + special effect
.global Ot6SlotKitRow            ;   FixPlayerAttack: a kit row maps to no reel
.global Ot6CoinPrice             ;   GP Rain's gil: rate x level, + class
.global Ot6CoinAnim              ;   CmdAnim_18's hires (bank F0); the C1 locals
.global NullTargetAnim, _c1bbe1, FightCmdAnim, MagicCmdAnim, CheckNullTarget
.global WaitFrame_far, _c12f75, GfxCmd_00
.global Ot6RainPasses            ;   the relic's GP Rain: the boost buys tosses
.global Ot6JackpotDice           ;   the dice effect's Jackpot arm: a fixed triple
.global Ot6BlitzListOpen         ; v0.3 blitz-as-menu: _c1776b -> tools shell
.global Ot6BushidoListOpen       ; v0.5 bushido submenu (#8): swdtech -> tools shell
.global Ot6KitOpenClamp          ; v0.65: every kit list opens on a listed row
.global Ot6BushidoConfirm        ;   confirm shim: row r -> boost r + commit tech
.global Ot6BushidoWindow         ;   enumerate the <=4 window techs into wItemList
.global Ot6LoadoutOpen           ; v0.5 loadout (#8 Layer B): F0 state logic the
.global Ot6LoadoutInput          ;   thin C3 configurator shim jsl's -- seed the
.global Ot6LoadoutSlotTech       ;   four slots, drive input, resolve each slot's
.global Ot6TechLearned           ;   $1cf7 learned-bit test (pool draw + validation)
.global Ot6LoadoutCeil           ;   validated tech, and expose the $1cf7-derived
                                 ;   ceiling (menu reads $1cf7, never $2020)
.global Ot6RageOpen              ; #40 Gau's rage loadout: the same split -- F0
.global Ot6RageInput             ;   owns every decision, the C3 page is tilemap
.global Ot6RageShow              ;   and cursor only.  Show resolves a slot to
.global Ot6RageCount             ;   the id it draws (stored+validated, or the
                                 ;   AUTO window), Count is the LEARNED score
.global Ot6LoadoutIsAuto         ; #49: is the loadout AUTO (all-zero) or MANUAL?
.global Ot6RageIsAuto            ;   one per page -- the pages STATE the mode now,
                                 ;   and must not re-derive it from the save bytes
.global Ot6LoreOpen              ; #122 Strago's lore loadout: the same split a
.global Ot6LoreInput             ;   third time -- F0 owns every decision, the C3
.global Ot6LoreShow              ;   page draws.  Show resolves a slot, Count is
.global Ot6LoreCount             ;   the LEARNED score (max 24), IsAuto states
.global Ot6LoreIsAuto            ;   the mode, RowCost reads the vanilla MagicProp
.global Ot6LoreRowCost           ;   price for a lore row (per-row, un-gated:
                                 ;   lore MP is vanilla data, not an OT6 add)
.global Ot6LoreLearned           ;   is a lore known (the page's Aqua Rake row)
.global Ot6SkillIconGlyph        ; #53: attack id -> ELEMENT glyph, else its
                                 ;   break-class glyph, else $ff.  The rtl
                                 ;   wrapper over Ot6ElemGlyphFor, so the field
                                 ;   pages and the battle lists decide an
                                 ;   ability's icon in ONE place.  Replaced #46's
                                 ;   class-only Ot6SkillClassGlyph, which existed
                                 ;   only because the field font had no element
                                 ;   tiles to draw.
.global Ot6MenuIcons4bpp_ext     ; #53: put the eight element tiles into the
.global Ot6MenuIcons2bpp_ext     ;   FIELD MENU font -- one entry per vram copy
                                 ;   (BG1's 4bpp at $5000, BG2/BG3's 2bpp at
                                 ;   $6000), each hooked at the tail of the
                                 ;   vanilla loader that lays that copy down
.global Ot6RageRowCost           ;   price shim, Ot6LoadoutCost's twin (flat
                                 ;   trance price)
.global Ot6LoadoutCost           ;   price shim: forwards to Ot6CostFor
.global Ot6ThiefCost             ;   price shim for the thief row
                                 ;   ids $56-$58 (Steal via Ot6StealCost, Filch/
                                 ;   Bestow via Ot6ThiefCostTbl).
                                 ;   #68's field Thief page prices through it --
                                 ;   NOT Ot6CostFor, whose table keys those ids
                                 ;   as SwdTech boost rows
.global Ot6BlitzRowDecorate      ; menu-bank: DrawToolsListText's blitz row shim
                                 ;   (name->$0f swap and the MP cost)
.global Ot6ToolRowDecorate       ; menu-bank: DrawToolsListText's real-tools row
                                 ;   shim -- a leading MP cost before each tool
                                 ;   name
.global Ot6KitConfirmMP          ; the confirm half of magic's affordance: the
.global Ot6DanceConfirmMP        ;   C1 tools-shell (@8809), dance (@85f0) and
.global Ot6RageConfirmMP         ;   rage (@852a) confirms ask these whether the
                                 ;   caster can pay the row, and buzz instead of
                                 ;   committing when they cannot
.global Ot6AbilityCost           ; v0.4 mp-cost hook
.global Ot6CostFor               ; pure leaf: attack/tool id in A -> MP cost in A
                                 ;   (battle-object-internal)
.global Ot6PreviewList_ext
.global Ot6EsperSpellKnown       ; M5 espers-as-sub-jobs: equipped esper grants
                                 ;   its spells to the in-battle Magic list
.global Ot6FieldSpellKnown       ; #96: the same live grant in the field Magic
                                 ;   list (and therefore between-battle casting)
.global Ot6UnionEspers           ; M5: seed the master-list union with equipped
                                 ;   espers' spells so the compacted list has slots
.global Ot6EsperEarn, Ot6EsperMsg ; #328: the esper ladder -- Magic Points at
.global Ot6EsperFold             ;   victory, its messages, the kept rungs folded
.global Ot6EsperProgress, Ot6EsperContinue ; into UpdateEquip, a character's count
                                 ;   for the menu (ot6_esper.asm)
.global Ot6LadderTbl, Ot6RungLabelTbl, Ot6RungCostTbl, Ot6EsperBattleInit, Ot6EsperImmune
.global Ot6RungDescText         ; the esper page's help line for a rung (ot6_esper.asm)
.global Ot6DanceRowBuild, Ot6DanceOpenTop, Ot6DanceCursorIn, Ot6DanceMove ; #573: the Dance
.global Ot6DanceEntryX, Ot6DanceCursorOut ;   list in Lore's window (ot6_dense.asm)
.global DrawDanceListText, _c18269, ListCursorYPosTbl
.global Ot6RageRowBuild, Ot6RageOpenTop, Ot6RageCursorIn, Ot6RageMove ; the Rage list
.global Ot6RageEntryX, Ot6RageCursorOut, DrawRageListText ;   in Lore's window too
.global Ot6SummonNeed, Ot6NeedDest, CharSpellListPtrs ; the esper row's price
.global Ot6RestageGate_ext, Ot6FramePost_ext, Ot6NmiScratchRestore_ext
.global Ot6FontRestoreMark_ext
.global Ot6DangerStep, Ot6MarkRandom, Ot6AllowSubBattle
.global Ot6EntryExitVeil_ext
.global Ot6ScriptBegin_ext, Ot6ScriptEnd_ext
.global Ot6C1Rtl, DrawMagicListText, _c15a17, _c15729, WaitTfrVRAM_far
.global Ot6PaintAnim, Ot6EventAnimCmd, ExecEventAnimCmd, Ot6AnimScroll ; the painter's effects on an ally (ot6_paintfx.asm)
.global InitCmdAnim, LoadAnimGfxProp, LoadAnimGfx3bpp, InitSpriteAnimFrames, LoadSpriteAnimFrames
.global LoadSpriteAnimPal, CreateThread, ExecAnimScript, GetAttackerID, AttackAnimFrames
.global _c19917, _c1ab43, _c1ab8b, _c1b86b, _c1b890
.global Ot6MsgShown_ext, AttackMsg ; #580: an attack's message shows
.global Ot6KitNeeded, _c1898f, _c18291, InitListTextTfr, DrawListText, Ot6KitRowDraw, Ot6KitScrollDown, Ot6KitScrollBar ; #573: the one-column kit window
.global Ot6LrFrames             ; L and R's presses, each frame (ot6_hud.asm)
.global Ot6DlgBEdge, Ot6DlgKey_ext ; B goes on with a text box (ot6_dlgkey.asm)
.global Ot6NeedLine             ; its side window's price line (ot6_setzer.asm)
.global DrawToolsListText       ; #77: the kit window's row drawer, staged
                                ;   from Ot6RestageGate_ext exactly as
                                ;   DrawMagicListText is for the magic list
.global DoMonsterEntryExit
.global Ot6NameBoxCentre_ext, Ot6NameBoxClose_ext, Ot6Hdma2Pick_ext ; #570:
.global Ot6Hdma2SplitPtrs, _c2d150 ;   the name box's own scroll rows (ot6_namebox.asm)
.global Ot6Mode7_ext            ; #590: mode 7's matrix, in mode 7
.global Ot6RasterPost_ext       ; #590: the lines' rows during an attack
.global Ot6Bg3Frame_ext, Ot6Bg1Frame_ext ; #590: the pictures an effect sends
.global Ot6W34_ext              ; #590: bg3's window, with a copy kept
.global Ot6MonObjPal           ; v0.64: a break flash's white, in the sprite
.global MonsterOverlap          ; per-species $8057 seed (btlgfx data);
                                ;   the hud anchor re-derives load-time
                                ;   rows from it (ot6.asm Ot6BgHudLine)

; battle graphics module
.global SineTbl8, SineTbl16
.global ExecBtlGfx_ext, Decompress_ext

; cutscene module
.global OpeningCredits_ext, TitleScreen_ext
.global FloatingContScene_ext, WorldOfRuinScene_ext
.global TheEnd_ext

; menu module
.global OpenMenu_ext, UpdateCtrlBattle_ext, InitCtrl_ext, UpdateCtrlField_ext
.global IncGameTime_ext, LoadSavedGame_ext, EndingCutscene_ext
.global OptimizeCharEquip_ext, EndingAirshipScene_ext

; sound module
.global InitSound_ext, ExecSound_ext
.global TfrSong_ext, TfrSongScript_ext  ; unused

; world module
.global LoadWorld_ext, UpdateMode7Vars_ext, UpdateMode7Rot_ext
.global PushMode7Vars_ext, PopMode7Vars_ext, UpdateMode7Circle_ext
.global MagitekTrain_ext, EndingAirshipScene2_ext

; #541: dense ability lists (battle/ot6_dense.asm)
.global Ot6PackSpellList, Ot6SpellRowPtr
.global Ot6DenseMagicAtTop, Ot6DenseMagicStore, Ot6DenseMagicOpen, Ot6DenseMagicBar
.global Ot6DenseMagicPre
.global Ot6DenseLoreAtTop, Ot6DenseLoreStore, Ot6DenseLoreOpen, Ot6DenseLoreBar
; #541's sequel: Mog's Dance list and Locke's thief list packed
.global Ot6DanceList, Ot6DenseDanceOpen, Ot6ToolsCursorStore

.endif

; #552: the grave in the World of Ruin's Thamasa reveals that Gogo is General
; Leo (docs/design/leo-reveal.md).  Event switch $00E0 (byte $1e9c, bit 0)
; says the reveal has played; the slot keeps actor $0C.  Read it with long
; addressing: the field, menu and battle run with different data banks.
OT6_LEO_SWITCH = $00e0
OT6_LEO_FLAG := $7e1e80 + (OT6_LEO_SWITCH >> 3)
OT6_LEO_BIT = 1 << (OT6_LEO_SWITCH & 7)
.global Ot6LeoReveal, Ot6LeoBattleRow, Ot6LeoActorMask
.global Ot6EsperVictory, Ot6VictoryNext ; #552 piece F: a revealed Leo earns at
                                 ;   victory (ot6_esper.asm; the loop's next member)
.global Ot6FieldLeoMagic         ; #552 piece F: his own stone's spells in the
                                 ;   field Magic list (ot6_progression.asm)
