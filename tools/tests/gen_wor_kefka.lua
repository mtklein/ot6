-- gen_wor_kefka.lua -- Kefka and the ending (docs/design/route-wor-the-end.md): Continue the `wor-kt-plates-v1`
-- battery (party 2 on 412's save point, (82,47); parties 1 and 3 on 411's right and left plates), then
--   the care: each party in turn (H.splitCare), as a player does before the last step;
--   party 2 down from 412 (82,45) to 411 and onto the middle plate (109,40): with all three plates held it starts
--     FinalBattle (event_main.asm FinalBattle), the climb to Kefka;
--   the order menu (order_menu, menu type $08, final_order.asm): the twelve members of the three parties in the
--     order they join the fight, the first four starting it (ORDER below);
--   battle 101: four formations in one battle (battle_main.asm FinalBattleIDTbl: 471 the arms and the face, 512
--     the four figures, 513 the lady and the sleeper, 514 Kefka); between formations the fallen leave and the next
--     members of the order take their places (the end-of-battle special event $06), and a party that falls whole
--     inside one is a game over (_ca5ea9: the runner retries from the save);
--   the ending (GameEnding): its cinematics (event command $ba, EndingCutscene_ext: each character's scene, then
--     the staff roll over the Falcon's flight), the last airship scene ($bf, EndingAirshipScene2_ext), the last
--     cinematic (ending 32) and "The End" ($bb, TheEnd_ext): asserted in that order, and the line's last state
--     saved there.
-- No save point follows Kefka, so the line ends on a savestate rather than a battery.
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- OT6_ASSERTS_END: The End ($bb) is asserted after the ending's cinematics, before the last state is saved (savestate_ninja.validate: the only generator end=True may name)
local H = dofile("tools/tests/lib/ot6.lua")

local NAMES = H.SPLIT_NAMES
local KEFKA = 0x12A
local TIERS = { [0x01D7] = "the arms and the face", [0x0200] = "the four figures", [0x0201] = "the lady and the "
  .. "sleeper", [0x0202] = "Kefka" }
local GIRL = 0x15E
-- every species of the four tiers' formations (BattleMonsters, 15 bytes a formation)
local function tierSpecies()
  local bm = H.sym("BattleMonsters") & 0x3FFFFF
  local out = {}
  for _, f in ipairs(H.sortedKeys(TIERS)) do   -- a fixed order for the log
    local rec = H.formationRecord(function(i) return H.readRomByte(bm + f * 15 + i) end)
    for _, k in ipairs(H.sortedKeys(rec.species)) do out[#out + 1] = rec.species[k] end
  end
  return out
end
local FENIX_FLOOR = 10
local FIGHT = {}
-- the fight's options (a lab's KEFKA_FIGHT overrides them): in the third tier the Girl is killed first, as a player
-- who knows the fight does.  Her Pearl Wind heals the Sleep back to full (lab g_k0_s8, the stock policy:
-- "s3:40000/40000" again and again while the party hit it, and the tier lost), and alone she only revives it with
-- Life 2 (AIScript::_350).  Elsewhere the driver's own kill order (focusList: the formation's parts) stands.
-- route-wor-the-end.md section 5: the stock policy won 17 of 24 runs of the grid, this one 20 of 24
local BOSS_FIGHT = KEFKA_FIGHT or {}
if not KEFKA_STOCK then
  BOSS_FIGHT.focus = function()
    -- (the formation in play, $11E0: the formation words keep the earlier tiers' bodies in their slots)
    if H.battleLoadStarted() and H.readWord(0x11E0) == 0x0201 then return { { species = GIRL } } end
    return nil
  end
end
-- Kefka's Fallen One opens his tier and leaves every member at 1 HP, and his Goner, HyperDrive and Ultima follow
-- (route-wor-the-end.md 5.2): the party revives its fallen with Life at one point (Life 2: full HP, where a Fenix Down
-- gives an eighth) and heals the member in danger with Cure at one or two points (Cure 2, Cure 3) outside a break
-- window, as a player who knows the fight does.  The grid: 18 of 24 runs with neither, 23 of 24 with both and the
-- stones below (lab lrbs)
if not KEFKA_FIGHT and not KEFKA_STOCK then
  BOSS_FIGHT.lifeRaise = true
  BOSS_FIGHT.boostCure = { below = 0.4, notBroken = true }
end
-- The Megalixir is Kefka's (owner, 2026-11-07): the driver spends it in no other fight (H.MEGALIXIR), and here the
-- party drinks it when two members stand under 35% of their HP (Fallen One leaves all four at 1); the care lines
-- may reach for it too.  At 16 shields (#514) the trigger at three under 30% lost key be20 twice: the second
-- Megalixir was still on its way when his Ultima took three members at about a fifth of their HP
-- (route-wor-the-end.md 5.6, f16_k4_s4); two under 35% won all 48 runs of both grids on 7080ab2b's line (mxn2).
-- On 9d6b9b0f's line (rebased onto main) it lost one key at 16, be30, which 12 wins: his Special, not Ultima
-- (5.7; a known open key).  KEFKA_MEGALIXIR (a lab's) replaces the trigger, false turns it off
if KEFKA_MEGALIXIR ~= nil then BOSS_FIGHT.megalixir = KEFKA_MEGALIXIR or nil
elseif not KEFKA_STOCK then BOSS_FIGHT.megalixir = { n = 2, below = 0.35, vs = KEFKA } end
-- The curers keep their last point through Kefka's break (opts.reserveBank): the break's burst emptied every bank,
-- and when it ended no boosted Cure or Life 2 answered his Goner, HyperDrive and Ultima.  The members who cast Cure
-- or Life attack at a boost that leaves one point.  With the Megalixir, 48 of 48 runs of both grids
-- (route-wor-the-end.md 5.3, lab mrb); the Megalixir alone 47 of 48 (m).  The curers are read from the party once
-- the stones are on (curersStep below: whoever's Magic holds Cure or Life), not listed here
local CURE, LIFE = 0x2D, 0x30
local CURERS = {}
if KEFKA_RESERVE ~= nil then BOSS_FIGHT.reserveBank = KEFKA_RESERVE or nil
elseif not KEFKA_FIGHT and not KEFKA_STOCK then BOSS_FIGHT.reserveBank = { chars = CURERS, n = 1, vs = KEFKA } end
-- Two stones the line carries unworn go on party 2 before the climb: Phoenix (Life) on STRAGO, in Palidor's place
-- (Float, Slow), and Kirin (Cure, Regen) on LOCKE, in Shiva's (Ice, Osmose, Shell): two more members who can raise
-- the fallen at full HP and cure at a boost (TERRA, CELES and SHADOW the others).  Lab lrbs: Kefka's tier lost 1 of
-- 24 with them against 3 of 24 without (lrbc), the members who fell in it 21 against 42
local STRAGO, LOCKE, PHOENIX, KIRIN = 7, 1, 26, 17
local STONES = { { STRAGO, PHOENIX }, { LOCKE, KIRIN } }
H.NAV_REFIRE_HOLD = true
H.careThreshold = 1.0
H.careMagic, H.careCastFirst = true, true

local K = H.worLegKit({ fight = FIGHT, links = {}, names = NAMES })
local map, sw, settled, say, watches = K.map, K.sw, K.settled, K.say, K.watches
local T = H.kefkaTowerKit(K, FIGHT)
local walk, door = T.walk, T.door

local function lv(ch) return H.readByte(0x1600 + 37 * ch + 8) end
local function hpMax(ch) return H.charMaxHp(ch) end

-- The order (KEFKA_ORDER, a lab's list of ids, overrides it): the twelve members of the three parties, the highest
-- level first (the most HP first among equals), as a player puts the strongest in front: the first four start the
-- fight, and the rest come in, in this order, for the members who fall.  The strongest first won the most of the
-- six orders measured (route-wor-the-end.md 5.1)
local function orderFor()
  if type(KEFKA_ORDER) == "table" then return KEFKA_ORDER end
  local all = {}
  for _, p in ipairs({ 1, 2, 3 }) do
    for _, ch in ipairs(H.partyRoster(p)) do all[#all + 1] = ch end
  end
  table.sort(all, function(a, b)
    if lv(a) ~= lv(b) then return lv(a) > lv(b) end
    if hpMax(a) ~= hpMax(b) then return hpMax(a) > hpMax(b) end
    return a < b
  end)
  return all
end

-- The curers (opts.reserveBank's chars), read once the stones are on: each member of the three parties whose Magic
-- holds Cure or Life (H.knowsSpell: learned, or granted by the stone worn, as the battle list is built).  The raises
-- and boosted Cures for Fallen One (lifeRaise, boostCure) need a Life caster and a Cure caster among the twelve:
-- asserted here, so they cannot silently stop
local function curersStep()
  return H.call(function()
    for k in pairs(CURERS) do CURERS[k] = nil end
    local cure, life, said = {}, {}, {}
    for _, p in ipairs({ 1, 2, 3 }) do
      for _, ch in ipairs(H.partyRoster(p)) do
        local c, l = H.knowsSpell(ch, CURE), H.knowsSpell(ch, LIFE)
        if c then cure[#cure + 1] = NAMES[ch] end
        if l then life[#life + 1] = NAMES[ch] end
        if c or l then
          CURERS[ch] = true
          said[#said + 1] = string.format("%s (%s)", NAMES[ch], (c and l) and "Cure, Life" or c and "Cure" or "Life")
        end
      end
    end
    H.log("[curers] " .. (#said > 0 and table.concat(said, ", ") or "none"))
    H.assertEq(#cure > 0 and #life > 0, true, string.format("a Cure caster (%s) and a Life caster (%s) among the "
      .. "three parties for Kefka's Fallen One (their own spells, the stones, or an esper worn)",
      table.concat(cure, ", "), table.concat(life, ", ")))
  end)
end

-- what the run watches by the code it runs: the order menu's frame handler, each formation the battle loads after
-- the first, the ending's cinematics, the last airship scene and "The End"
local E = { menu = nil, falcon = nil, theEnd = nil, tiers = {}, endings = {} }
local function names(list)
  local t = {}
  for _, ch in ipairs(list) do t[#t + 1] = NAMES[ch] or string.format("$%02X", ch) end
  return table.concat(t, ", ")
end
local function seated()
  local t = {}
  for i = 0, 3 do
    local ch = H.readByte(0x3ED8 + 2 * i)
    if ch ~= 0xFF then
      t[#t + 1] = string.format("%s %d/%d", NAMES[ch] or string.format("$%02X", ch), H.readWord(0x3BF4 + 2 * i),
        H.readWord(0x3C1C + 2 * i))
    end
  end
  return table.concat(t, ", ")
end
local function observers()
  return H.call(function()
    local m74 = H.sym("MenuState_74")
    emu.addMemoryCallback(function() E.menu = H.frame end, emu.callbackType.exec, m74, m74)
    local ec = H.sym("EndingCutscene_ext")
    emu.addMemoryCallback(function()
      local n = H.readByte(0x0201)
      E.endings[#E.endings + 1] = { n = n, frame = H.frame, falcon = E.falcon ~= nil }
      H.log(string.format("[end] f%d ending cinematic %d", H.frame, n))
    end, emu.callbackType.exec, ec, ec)
    local fa = H.sym("EndingAirshipScene2_ext")
    emu.addMemoryCallback(function()
      if not E.falcon then E.falcon = H.frame; H.log(string.format("[end] f%d the last airship scene", H.frame)) end
    end, emu.callbackType.exec, fa, fa)
    local te = H.sym("TheEnd_ext")
    emu.addMemoryCallback(function()
      if not E.theEnd then E.theEnd = H.frame; H.log(string.format("[end] f%d The End", H.frame)) end
    end, emu.callbackType.exec, te, te)
    -- each formation's start: the battle's first, and each CheckFinalBattle chains to (RestartBattle)
    local rb = H.sym("RestartBattle")
    emu.addMemoryCallback(function()
      local f = H.readWord(0x11E0)
      if not TIERS[f] then return end
      E.tiers[#E.tiers + 1] = { f = f, frame = H.frame }
      -- the outcomes said before Kefka's formation loads (the driver names a tier's outcome by the formation the
      -- battle has already moved on to: "battle $202 WON ... killed s2:$15E s3:$15F" is the third tier's)
      if f == 0x0202 then E.kefkaN = #H.outcomes end
      -- kefka_tier (also= in the graph): the machine as Kefka's formation begins, the party as the three tiers
      -- left it -- battle_goner's fixture.  Wanted here, taken at the next frame's start (below) and emitted
      -- after the fight; no step, no input
      if f == 0x0202 then E.kefkaWant = true end
      H.log(string.format("[tier] f%d formation $%04X (%s) begins; standing: %s", H.frame, f, TIERS[f] or "?",
        seated()))
    end, emu.callbackType.exec, rb, rb)
    -- the ending's small font (v0.63's World of Ruin audit): OT6's small font sits $E0 past vanilla's, and the
    -- ending read two glyphs and the width table at vanilla's addresses.  The staff roll's "." and " " cells
    -- (LoadCreditsFontGfx, _c3d46f: VRAM words $7FA0 and $7FB0, the 2bpp half of each 4bpp cell) must hold the
    -- font's own "." ($C5) and " " ($FF); and each cast card's small name is centred by the font's widths
    -- (_c3dfb3: BG3's scroll is half the name's width, less 128, read at its return)
    local font = H.sym("SmallFontGfx") & 0x3FFFFF
    local lf = H.sym("LoadCreditsFontGfx")
    E.fonts = {}
    -- (the load decompresses the ending's font first and spans frames, so the cells are polled from its start
    -- until they hold the two glyphs, up to 600 frames, the page's text being drawn well inside that)
    local function cellsBad()
      local bad = {}
      for _, g in ipairs({ { word = 0x7FA0, cell = 0xC5, name = "." }, { word = 0x7FB0, cell = 0xFF, name = " " } }) do
        for i = 0, 15 do
          if emu.read(g.word * 2 + i, emu.memType.snesVideoRam) ~= H.readRomByte(font + g.cell * 16 + i) then
            bad[#bad + 1] = string.format("\"%s\" byte %d", g.name, i)
          end
        end
      end
      return bad
    end
    emu.addMemoryCallback(function() E.fontFrom = H.frame end, emu.callbackType.exec, lf, lf)
    emu.addEventCallback(function()
      if not E.fontFrom then return end
      local bad = cellsBad()
      if #bad > 0 and H.frame < E.fontFrom + 600 then return end
      E.fonts[#E.fonts + 1] = { f = E.fontFrom, bad = bad }
      H.log(string.format("[end] f%d the staff roll's font loaded at f%d: \".\" and \" \" %s", H.frame, E.fontFrom,
        #bad == 0 and "are the small font's" or ("still differ 600 frames on: " .. table.concat(bad, ", "))))
      E.fontFrom = nil
    end, emu.eventType.endFrame)
    local widths, centre = H.sym("FontWidth") & 0x3FFFFF, H.sym("_c3dfb3") & 0xFFFF
    local ret = nil
    for a = 0x030000, 0x03FFFD do
      if H.readRomByte(a) == 0x20 and H.readRomWord(a + 1) == centre then
        H.assertEq(ret, nil, "one jsr _c3dfb3 in bank C3")
        ret = 0xC00000 | (a + 3)
      end
    end
    H.assertEq(ret ~= nil, true, "the cast card's jsr _c3dfb3 is in bank C3")
    E.cards = {}
    emu.addMemoryCallback(function()
      local sum, name = 0, {}
      for i = 0, 5 do
        local c = H.readByte(0x7E9E89 + i)
        if c == 0xFF then break end
        name[#name + 1] = string.format("%02X", c)
        sum = (sum + H.readRomByte(widths + c - 0x60)) & 0xFF
      end
      local want, got = ((sum >> 1) - 0x80) & 0xFFFF, H.readWord(0x3D)
      E.cards[#E.cards + 1] = { f = H.frame, want = want, got = got, name = table.concat(name, " ") }
      H.log(string.format("[end] f%d cast card %s: BG3 scroll $%04X, centred $%04X", H.frame, E.cards[#E.cards].name,
        got, want))
    end, emu.callbackType.exec, ret, ret)
    -- (a fixture is saved outside a frame's visible lines, as H.saveState's are: render on demand, #394)
    emu.addEventCallback(function()
      if E.kefkaWant and not E.kefkaSnap and H.pendingStateReqs == 0 then E.kefkaSnap = H.requestSaveState() end
    end, emu.eventType.startFrame)
  end)
end

-- The order menu (final_order.asm): $4B is the cursor (0 "reset", 1-12 the list, 13 "end"), $4A how many are
-- picked, $7E9D8A+i the list's characters, $0205+k the k-th pick.  Each pick walks the cursor to the member and
-- presses A; with every member picked, START closes the menu (FillFinalOrder adds nobody then).  A pick that went
-- wrong is taken back with B.  Reads and presses only.
local function orderMenu()
  local order, phase, committed = nil, 0, nil
  local function live() return E.menu ~= nil and H.frame - E.menu <= 2 end
  local function picks()
    local t = {}
    for k = 0, H.readByte(0x4A) - 1 do t[#t + 1] = H.readByte(0x0205 + k) end
    return t
  end
  return H.seqStep({
    H.waitUntil(live, 60000, "the order menu open"),
    H.call(function()
      order = orderFor()
      local list = {}
      for i = 0, 11 do
        local ch = H.readByte(0x7E9D8A + i)
        if ch ~= 0xFF then list[#list + 1] = ch end
      end
      H.log("[order] the menu lists: " .. names(list))
      H.log("[order] the order: " .. names(order))
      H.assertEq(#list, #order, "the order names every member the menu lists")
    end),
    H.driveUntil(function() return committed ~= nil and not live() end, 20000, {
      H.call(function()
        phase = (phase + 1) % 8
        local function tap(b) H.setPad(phase < 3 and { b } or {}) end
        if not live() or committed then H.setPad({}); return end
        local got = picks()
        for k, ch in ipairs(got) do
          if order[k] ~= ch then tap("b"); return end
        end
        if #got >= #order then committed = H.frame; H.setPad({ "start" }); return end
        local want, tgt = order[#got + 1], nil
        for i = 0, 11 do if H.readByte(0x7E9D8A + i) == want then tgt = i + 1 end end
        if not tgt then error("the order menu does not list " .. tostring(NAMES[want]), 0) end
        local cur = H.readByte(0x4B)
        if cur < tgt then tap("down") elseif cur > tgt then tap("up") else tap("a") end
      end),
    }, "the order picked"),
    H.call(function()
      local t = {}
      for k = 0, 11 do t[#t + 1] = H.readByte(0x0205 + k) end
      H.log("[order] committed: " .. names(t))
      for k, ch in ipairs(order) do
        H.assertEq(t[k], ch, string.format("the order's member %d", k))
      end
    end),
  })
end

-- the ending rides on its own: no input but the dialogs'.  Its cinematics change little of what the heartbeat
-- samples, so the event pointer ($E5-$E7) or the world module's script pointer ($EA-$ED) moving is said as
-- progress
local function ending(pred, frames, what)
  local last = nil
  return H.driveUntil(pred, frames, {
    H.call(function()
      local p = H.readByte(0xEA) | (H.readByte(0xEB) << 8) | (H.readByte(0xEC) << 16) | (H.readByte(0xED) << 24)
      local e = H.readByte(0xE5) | (H.readByte(0xE6) << 8) | (H.readByte(0xE7) << 16)
      local key = p * 16777216 + e
      if key ~= last then last = key; H.progress("ending") end
      H.setPad(H.dialogWaiting() and (H.frame % 8 < 3) and { "a" } or {})
    end),
  }, what)
end

H.run({ maxFrames = 1500000 }, {
  H.bootCheckpoint("wor-kt-plates-v1"),
  watches(),
  observers(),
  -- ---- 0. what the plan depends on (#480) -------------------------------------------------------------------
  -- The entry contract holds the story (the statues beaten, parties 1 and 3 on their plates, party 2 on 412's
  -- save point).  Asserted here: the three parties hold twelve members (the order menu lists those in a party),
  -- and Kefka not yet beaten (the plates still held).
  H.call(function()
    say("tower", "boot")
    local n = 0
    for _, p in ipairs({ 1, 2, 3 }) do n = n + #H.partyRoster(p) end
    H.assertEq(n, 12, "twelve members in the three parties (gen_wor_kt_factory's seating)")
    -- the bag (no shop past Kohlingen: gen_wor_kt_factory's stop stocks 50 Fenix Downs and 99 Potions for the tower
    -- and Kefka; the first play, which stocked 20, reached here with 6)
    H.assertEq(H.invCountOf(0xF0) >= FENIX_FLOOR and H.invCountOf(0xE9) >= 40, true, string.format(
      "the bag for Kefka: %d Fenix Downs (floor %d) and %d Potions (floor 40), stocked at Kohlingen by "
      .. "gen_wor_kt_factory", H.invCountOf(0xF0), FENIX_FLOOR, H.invCountOf(0xE9)))
    -- the Megalixir, saved for this fight (the tower's chest, bit 222, opened in gen_wor_kt_guardian; no fight before
    -- this one spends it: H.MEGALIXIR)
    H.assertEq(H.invCountOf(H.MEGALIXIR) >= 1, true, string.format("a Megalixir in the bag for Kefka (%d), "
      .. "saved since gen_wor_kt_guardian's chest", H.invCountOf(H.MEGALIXIR)))
    -- the stones for Kefka: each owned ($1A69 bits), worn by nobody else, its wearer in party 2
    for _, pe in ipairs(KEFKA_STONES or STONES) do
      local ch, e = pe[1], pe[2]
      local worn = nil
      for c = 0, 15 do
        if c ~= ch and H.readByte(0x1600 + 37 * c + 0x1E) == e then worn = c end
      end
      local inTwo = false
      for _, c in ipairs(H.partyRoster(2)) do if c == ch then inTwo = true end end
      H.assertEq((H.readByte(0x1A69 + (e >> 3)) >> (e & 7)) & 1 == 1 and worn == nil and inTwo, true,
        string.format("stone %d for %s: owned, unworn (worn by %s), %s in party 2", e, NAMES[ch], tostring(worn),
          NAMES[ch]))
    end
    H.assertEq(string.format("%d %d %d", sw(0x02C6), sw(0x02CA), sw(0x02CE)), "1 0 1",
      "parties 1 and 3 hold their plates, party 2 not yet ($02C6, $02CA, $02CE; gen_wor_kt_plates)")
  end),
  -- @@setup-end

  -- @@stage care
  -- the stones for Kefka (STONES; a lab's KEFKA_STONES replaces them), party 2's, walking at the boot
  H.lazy(function()
    local steps = { H.call(function() end) }
    for _, pe in ipairs(KEFKA_STONES or STONES) do
      local ch, e = pe[1], pe[2]
      steps[#steps + 1] = H.equipEsper(function() return (H.readByte(0x1850 + ch) >> 3) & 3 end, e,
        { tag = string.format("stone %d -> %s (party 2)", e, NAMES[ch]) })
    end
    return H.seqStep(steps)
  end),
  -- the Megalixir to the top of the bag, under the heals already there (Potion, Fenix Down, Remedy, Tincture,
  -- Ether): the tower's chests leave it at bag slot 101, and the battle's Item list walked there for 1,260 frames
  -- while Kefka hit the members Fallen One left at 1 HP; in both losses of v040-the-end-5's grid the member who
  -- reached for it died on the way ("item steer: row 0 -> 101", then "went down after its item was planned",
  -- d5B_k0_s14, d5B_k4_s6).  A lab's KEFKA_BAG = false leaves the bag as it came
  H.cond(function() return KEFKA_BAG ~= false end, {
    H.bagArrange({ 0xE9, 0xF0, 0xF5, 0xEB, 0xEC, H.MEGALIXIR }, { tag = "bag: the Megalixir on top for Kefka" }),
  }, {}),
  -- the curers, with the stones on
  curersStep(),
  -- each party's arms: no tier absorbs what a hand swings, since the tiers come one after another with no menu
  -- between (the plates' save dresses the walking party by the gear rule, whose best blades can be holy, and the
  -- lady and the sleeper absorb holy: "char 0's R-hand item $18 (holy) is ABSORBED by slot 2 species $015E" on
  -- #524's replay); an arms choice for this fight, after the last save
  H.lazy(function()
    local steps, back = {}, H.activeParty()
    for _, p in ipairs(H.partyNumbers()) do
      steps[#steps + 1] = H.switchParty(p, { tag = "arms for Kefka's tiers, party " .. p .. ": walk it" })
      steps[#steps + 1] = H.absorbSafeArms(nil, tierSpecies(), { tag = "arms for Kefka's tiers, party " .. p })
    end
    steps[#steps + 1] = H.switchParty(back, { tag = "arms for Kefka's tiers: back" })
    return H.seqStep(steps)
  end),
  -- each party's care before the last step, party 2 walking again after
  H.splitCare({ threshold = 1.0, tag = "before Kefka", back = 2 }),
  T.standing("the three parties before Kefka", { 1, 2, 3 }),
  H.call(function() say("boss", "before Kefka: " .. H.partiesLine()) end),

  -- @@stage climb
  -- a lab's K (KEFKA_BURN): party 2 down to 334's north (412 and 411 deal no random battles) for K more battles
  -- first, its care, and back up, so the fight meets another encounter history; the line's own play has none
  H.cond(function() return (KEFKA_BURN or 0) > 0 end, {
    door(82, 50, 334, "party 2: 412 (82,50) -> 334 (a lab's K)"),
    H.lazy(function() return T.trainLap("party 2 on 334's north (a lab's K)", 0, { burn = KEFKA_BURN }) end),
    H.fieldCare({ threshold = 1.0, tag = "after the lab's K" }),
    door(30, 11, 412, "party 2: 334 (30,11) -> 412 (82,49)"),
    H.lazy(function() return H.splitCare({ threshold = 1.0, tag = "before Kefka, after the lab's K", back = 2 }) end),
  }, {}),
  door(82, 45, 411, "party 2: 412 (82,45) -> 411"),
  walk(109, 40, "party 2 onto 411's middle plate (109,40)", function()
    return map() ~= 411 or H.eventRunning() or (H.fieldX() == 109 and H.fieldY() == 40)
  end),
  H.advanceStory(function() return E.menu ~= nil and H.frame - E.menu <= 2 end, 60000, {}),
  orderMenu(),

  -- @@stage kefka
  -- the ride ends at Kefka's [outcome] line, a win with a kill said after his formation loaded (between two
  -- formations the driver says a won outcome with no kill: "battle $202 WON after 40 ticks (no end reading ...):
  -- killed none"): after it the ending rearranges the party (char_party), and the wipe watch would read its empty
  -- seats as a wipe (lab p1: "THE PARTY IS WIPED" 2,600 frames after Kefka's "battle $202 WON")
  H.advanceStory(function()
    local o = H.lastOutcome
    return E.kefkaN ~= nil and #H.outcomes > E.kefkaN and o.kind == "won" and #o.kills > 0
  end, 1200000, { playBattles = "tactical", fight = BOSS_FIGHT, care = false }),
  H.call(function()
    H.assertEq(#E.tiers >= 4 and E.tiers[#E.tiers].f == 0x0202, true, "the battle moved through the tiers to "
      .. "Kefka's ([tier] lines)")
    say("boss", "Kefka beaten")
    H.checkReq(E.kefkaSnap, "the snapshot as Kefka's formation began (kefka_tier)")
    H.emitBlob("kefka_tier.mss", E.kefkaSnap.blob)
  end),

  -- @@stage ending
  -- (KEFKA_UNTIL = "won", a lab's: the run ends at Kefka's [outcome] line instead of riding the ending)
  H.cond(function() return KEFKA_UNTIL == "won" end, {
    H.logStep("[lab] Kefka beaten; the run stops before the ending (KEFKA_UNTIL)"),
  }, {
    ending(function() return E.theEnd ~= nil end, 400000, "The End"),
    H.waitFrames(600),
    H.call(function()
      H.screenshot("the_end")
      -- the ending's own order (event_main.asm GameEnding): its cinematics, the last airship scene, ending 32, The
      -- End.  The cinematics before the airship scene are the characters' scenes and the staff roll's pages
      local before, last = 0, E.endings[#E.endings]
      for _, e in ipairs(E.endings) do if not e.falcon then before = before + 1 end end
      H.assertEq(before >= 10 and E.falcon ~= nil and last ~= nil and last.falcon and last.n == 32
        and E.theEnd > last.frame, true, string.format("the ending's cinematics (%d before the last airship scene), "
        .. "the airship scene, ending 32, then The End (event commands $ba, $bf, $ba, $bb)", before))
      H.log(string.format("[end] %d cinematics, the last airship scene at f%d, The End at f%d", #E.endings,
        E.falcon, E.theEnd))
      -- the ending's small font (above, observers): the staff roll's two glyphs, and every cast card centred
      H.assertEq(#E.fonts >= 1, true, "the staff roll loaded its font (LoadCreditsFontGfx)")
      for _, ld in ipairs(E.fonts) do
        H.assertEq(#ld.bad, 0, string.format("RULE font: the staff roll's \".\" and \" \" are the small font's (f%d: "
          .. "%s)", ld.f, table.concat(ld.bad, ", ")))
      end
      H.assertEq(#E.cards >= 10, true, string.format("the cast cards ran (%d)", #E.cards))
      for _, c in ipairs(E.cards) do
        H.assertEq(c.got, c.want, string.format("RULE centre: the cast card's small name %s is centred by the "
          .. "font's widths (f%d)", c.name, c.f))
      end
    end),
    H.saveState("wor_kefka.mss"),
    H.logStep(function() return "wor_kefka generated: The End" end),
  }),
})
