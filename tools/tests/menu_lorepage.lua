-- @suite savestate=arvis_wake
-- menu_lorepage.lua -- Strago's page under Skills > Lore.
--
-- Driven through the real menu and read whole from video memory at each step
-- (H.pickPage, lib/ot6.lua; the layout is in ot6_lore_page.asm):
--   RULE title:  the title box reads "Lore";
--   RULE words:  the five slots, each its name, its element's icon and its own MP,
--                "Learned" and the count, "Automatic" or "Your choice", an unset slot
--                "Empty" with no price, Aqua Rake (once learned: the free row, in every
--                battle list outside the five) on its own row under them with its MP,
--                and nothing else in the window; the count is every Lore known, Aqua
--                Rake's among them, which is every Lore the page shows or L and R offer;
--   RULE once:   R and L give the row the next Lore no other row holds, or, every one
--                held, swap the next with the row holding it (H.pickNext);
--   RULE help:   what the Lore does and the button that changes it, or, once the set
--                is the player's own, the one that leads back; with the cursor on an
--                unset slot, that it is.
-- And what L, R and Y store.  Mutants (configure.py): loreprice (an unset slot's price
-- left) and lorefree (no Aqua Rake row) at RULE words, picklore (a Lore in two rows) at RULE once, lorehelp (the first Lore's line always) at RULE help.
--
-- No savestate in the fixture chain contains Strago, so this test boots
-- arvis_wake (Terra, alone, moments after the Whelk/esper scene) and pokes
-- Strago into the party by hand.  The record poke sources CharProp (the ROM
-- template char_prop STRAGO,STRAGO copies from at his real join), so what
-- lands in the save is the same "New Game defaults" a real join would
-- install.  $1D29-$1D2B (the party-wide learned-lore bitfield) is already
-- correct on this save and needs no poke: InitNewGame writes it
-- unconditionally at New Game from the InitLore table (ids 3, 7, 20 in this
-- build).
--
-- The field-object settings byte ($0867+41*id) is the "master" copy while
-- the game is live, rebuilt into $1850 by PushCharFlags on every menu open;
-- this test pokes Strago's settings byte with Terra's and lets
-- PushCharFlags derive $1850+7 automatically.  InitCharProp then rebuilds
-- zCharID by scanning char ids 0..15 and keeping the LAST id matching a
-- given (party, order) pair, so this replaces Terra with Strago in the one
-- HUD slot rather than adding a second party member.
--
-- InitLore's three starting lores (ids 3, 7, 20) are fewer than the five
-- loadout slots.  Aqua Rake (3) is the free row (#381), never a slot's, so
-- AUTO's window fills slots 0-1 and leaves 2-4 genuinely empty, and the
-- word "Empty" is reachable on the first open.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/arvis_wake.mss.lua"

local ZMENUSTATE, ZCURSOR = 0x26, 0x4b
local ZCHARID = 0x69                    -- zCharID::Slot1..4 (menu_ram.inc)
-- zSkillsTextColor's order is Genju,Magic,Bushido,Blitz,Lore,Rage,Dance,Thief,
-- one byte per index from a $79 base, so Lore (index 4) is $7d.
local LORE_ROW_COLOR = 0x7d
local CHAR_STRAGO = 0x07                -- CHAR::STRAGO (const.inc)
local ST_MAIN, ST_CHAR, ST_SKILLS, ST_LORELOAD = 0x05, 0x06, 0x0a, 0x80
local SKILLS_ROW_LORE = 4               -- Espers Magic SwdTech Blitz LORE Rage Dance

local function st() return H.readByte(ZMENUSTATE) end

local PAD = 0xff

-- AttackName, read out of the ROM the drawing code reads (Ot6DrawLoreName ->
-- Ot6LoreNameBase := AttackName+58*ITEM_SIZE; lore id 0..23 -> record 58+id,
-- attack id $8b+id).
local ATKNAME = H.sym("AttackName") & 0x3FFFFF
local NAME_SIZE = 10                    -- AttackName::ITEM_SIZE
local LORE_REC0 = 58
local function nameBytes(id)
  local t = {}
  for i = 0, NAME_SIZE - 1 do t[i + 1] = H.readRomByte(ATKNAME + (LORE_REC0 + id) * NAME_SIZE + i) end
  return t
end
local function nameText(id)
  local s = ""
  for _, b in ipairs(nameBytes(id)) do
    if b == PAD then s = s .. "."
    elseif b >= 0x80 and b <= 0x99 then s = s .. string.char(65 + b - 0x80)
    elseif b >= 0x9a and b <= 0xb3 then s = s .. string.char(97 + b - 0x9a)
    else s = s .. "?" end
  end
  return s
end

-- MagicProp, the vanilla spell table Ot6LoreRowCost reads (spell id = lore
-- id + $8b; 14-byte records; +5 is the MP cost).
local MAGICPROP = H.sym("MagicProp") & 0x3FFFFF
local MAGICPROP_REC = 14
local function loreCost(id) return H.readRomByte(MAGICPROP + (id + 0x8b) * MAGICPROP_REC + 5) end

-- CharProp, the ROM "New Game defaults" template char_prop STRAGO,STRAGO
-- copies from at his real join.  22-byte records: hp,mp,cmd1..4,str,agi,
-- stam,magpwr,batpwr,def,magdef,evade,mblock,weapon,shield,helmet,armor,
-- relic1,relic2,run|level|fixed.
local CHARPROP = H.sym("CharProp") & 0x3FFFFF
local CHARPROP_REC = 22
local STRAGO_REC = CHARPROP + CHAR_STRAGO * CHARPROP_REC
local BATTLE_CMD_LORE = 0x0c            -- const.inc BATTLE_CMD::LORE

local NSLOTS = 5
local FREE = 3                          -- Aqua Rake, the free row (#381)
local CURSOR_POS = H.sym("Ot6LoreCursorPos") & 0x3FFFFF
-- the whole page, as the save says it must read: the stored set, or the first five known less Aqua Rake
-- the five rows as the page shows them, and what R makes of them (H.pickNext)
local predicted
local function slottable(id) return id ~= 3 and (H.readByte(0x1d29 + (id >> 3)) >> (id & 7)) & 1 == 1 end
local function predict(delta)
  return H.call(function()
    local own, known, t = false, {}, {}
    for id = 0, 23 do if slottable(id) then known[#known + 1] = id end end
    for i = 0, NSLOTS - 1 do own = own or H.readByte(0x1e27 + i) ~= 0 end
    for i = 0, NSLOTS - 1 do
      if own then t[i + 1] = H.readByte(0x1e27 + i) > 0 and H.readByte(0x1e27 + i) - 1 or nil else t[i + 1] = known[i + 1] end
    end
    local r = H.readByte(0x4E) + 1
    predicted = H.pickNext(t, r, delta, 24, slottable, t[r] or 0)
  end)
end
local function unique(what)
  return H.call(function()
    for i = 0, NSLOTS - 1 do
      H.assertEq(H.readByte(0x1e27 + i), predicted[i + 1] and predicted[i + 1] + 1 or 0,
        string.format("RULE once: %s: row %d holds the Lore H.pickNext says", what, i))
    end
  end)
end
local function page(what)
  local own, known, ids, count = false, {}, {}, 0
  for id = 0, 23 do
    if (H.readByte(0x1d29 + (id >> 3)) >> (id & 7)) & 1 == 1 then
      count = count + 1
      if id ~= 3 then known[#known + 1] = id end
    end
  end
  for i = 0, NSLOTS - 1 do own = own or H.readByte(0x1e27 + i) ~= 0 end
  local texts = { { 3, 13, string.format("Learned%3d", count) }, { 17, 13, own and "Your choice" or "Automatic" } }
  if (H.readByte(0x1d29) >> FREE) & 1 == 1 then         -- Aqua Rake, the free row, fixed under the five
    texts[#texts + 1] = { 3, 11, H.elem.name(nameBytes(FREE), H.elem.attack(0x8b + FREE), "after", "icon") }
    texts[#texts + 1] = { 22, 11, string.format("%2d MP", loreCost(FREE)) }
  end
  for i = 0, NSLOTS - 1 do
    local b = H.readByte(0x1e27 + i)
    if own then ids[i] = b > 0 and b - 1 or nil else ids[i] = known[i + 1] end
    texts[#texts + 1] = { 3, 1 + 2 * i, ids[i] and H.elem.name(nameBytes(ids[i]), H.elem.attack(0x8b + ids[i]), "after", "icon")
      or "Empty" }
    if ids[i] then texts[#texts + 1] = { 22, 1 + 2 * i, string.format("%2d MP", loreCost(ids[i])) } end
  end
  local at = ids[H.readByte(0x4E)]
  H.pickPage("Lore", texts, 10 + (at or 24) + (own and 36 or 0), what)
  for n = 0, NSLOTS - 1 do
    H.assertEq(H.readRomByte(CURSOR_POS + n * 2), 8, "the cursor's column at slot " .. n)
    H.assertEq(H.readRomByte(CURSOR_POS + n * 2 + 1), 116 + 12 * n, "the cursor's row at slot " .. n)
  end
end

-- KNOWN: the save's own learned-lore ids, ascending.  SLOTTABLE: the same
-- less Aqua Rake (lore id 3), the free row (#381): offered in every battle
-- outside the five, so AUTO's window and the R/L cycle pass over it.
local KNOWN, SLOTTABLE = {}, {}

H.run({ maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(function() return H.worldHasControl() or H.hasControl() end,
    600, "control on the world map", 5),

  H.call(function()
    local leadChar, leadByte = nil, nil
    for c = 0, 15 do
      local b = H.readByte(0x1850 + c)
      if (b & 0x07) ~= 0 and leadChar == nil then leadChar, leadByte = c, b end
    end
    H.assertEq(leadChar ~= nil, true, "arvis_wake's party is not empty")
    H.log(string.format("lead character = %d, $1850 byte = $%02X", leadChar, leadByte))

    local leadObj = H.readByte(0x0867 + 41 * leadChar)
    H.writeByte(0x0867 + 41 * CHAR_STRAGO, leadObj)

    local base = 0x1600 + 37 * CHAR_STRAGO
    H.writeByte(base + 0x00, CHAR_STRAGO)          -- actor
    local NAME = { 0x92, 0x93, 0x91, 0x80, 0x86, 0x8e } -- S T R A G O
    for i = 0, 5 do H.writeByte(base + 0x02 + i, NAME[i + 1]) end
    H.writeByte(base + 0x08, 1)                    -- level
    local hp = H.readRomByte(STRAGO_REC + 0)
    local mp = H.readRomByte(STRAGO_REC + 1)
    H.writeWord(base + 0x09, hp)                   -- current HP
    H.writeWord(base + 0x0B, hp)                   -- max HP (boost bits 0)
    H.writeWord(base + 0x0D, mp)                   -- current MP
    H.writeWord(base + 0x0F, mp)                   -- max MP (boost bits 0)
    for i = 0, 3 do
      H.writeByte(base + 0x16 + i, H.readRomByte(STRAGO_REC + 2 + i))   -- commands
    end
    for i = 0, 3 do
      H.writeByte(base + 0x1A + i, H.readRomByte(STRAGO_REC + 6 + i))   -- vigor..magpwr
    end
    for i = 0, 3 do
      H.writeByte(base + 0x1F + i, H.readRomByte(STRAGO_REC + 15 + i))  -- weapon..armor
    end
    for i = 0, 1 do
      H.writeByte(base + 0x23 + i, H.readRomByte(STRAGO_REC + 19 + i))  -- relics
    end

    H.assertEq(H.readRomByte(STRAGO_REC + 3), BATTLE_CMD_LORE,
      "CharProp[STRAGO]'s second command is BATTLE_CMD::LORE -- the poked "
      .. "record's gate to the Skills list's Lore row comes from the ROM's "
      .. "own New Game template, not a hardcoded byte")
  end),

  H.call(function()
    for id = 0, 23 do
      if (H.readByte(0x1d29 + (id >> 3)) >> (id & 7)) & 1 == 1 then
        KNOWN[#KNOWN + 1] = id
      end
    end
    local names = {}
    for _, id in ipairs(KNOWN) do
      names[#names + 1] = id .. ":" .. nameText(id)
      if id ~= FREE then SLOTTABLE[#SLOTTABLE + 1] = id end
    end
    H.assertEq(#SLOTTABLE >= 2 and #SLOTTABLE < #KNOWN, true,
      "InitLore holds Aqua Rake and at least two other lores, so the page shows the free row "
      .. "passed over and R has a next lore to cycle to")
    H.log(string.format("$1d29-$1d2b as saved (InitLore, unpoked): %d lores -- %s",
      #KNOWN, table.concat(names, " ")))
    H.assertEq(#KNOWN > 0 and #KNOWN < NSLOTS, true,
      "InitLore grants three starting lores in this build -- fewer than the "
      .. "five slots, so this test's first render exercises both a filled "
      .. "and an empty row with no isolation arm needed")
    for i = 0, NSLOTS - 1 do
      H.assertEq(H.readByte(0x1e27 + i), 0,
        string.format("OT6_LORELOAD+%d is $00 as saved -- AUTO needs no zeroing", i))
    end
  end),

  H.driveUntil(function() return st() == ST_MAIN end, 1200,
    { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, "main menu"),
  H.waitFrames(20),
  H.call(function()
    local ids = {}
    for s = 0, 3 do
      ids[#ids + 1] = string.format("slot %d = char $%02x", s, H.readByte(ZCHARID + s))
    end
    H.log("party: " .. table.concat(ids, ", "))
    H.assertEq(H.readByte(ZCHARID + 0), CHAR_STRAGO,
      "the poked party byte put STRAGO in the one HUD slot (replacing Terra, "
      .. "who shared the same party/order bits)")
  end),
  H.pressButtons({ "down" }, 2),            -- Items -> Skills
  H.waitFrames(6),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_CHAR end, 300, "character select", 5),
  H.waitFrames(10),
  H.driveUntil(function() return H.readByte(ZCURSOR) == 0 end, 900,
    { H.pressButtons({ "down" }, 2), H.waitFrames(8) }, "cursor onto STRAGO"),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_SKILLS end, 300, "skills submenu", 5),
  H.waitFrames(10),
  H.call(function()
    local color = H.readByte(LORE_ROW_COLOR)
    if color ~= 0x20 then
      H.screenshot("lorepage_grey_gate_STOP")
      error(string.format(
        "Lore row is NOT white for STRAGO (zSkillsTextColor::Lore = $%02X, "
        .. "want $20).  Per the task's instruction this is a STOP: capture "
        .. "the evidence and report rather than forcing zMenuState.  "
        .. "Screenshot: lorepage_grey_gate_STOP", color), 0)
    end
    H.assertEq(color, 0x20,
      "Lore row enabled -- the poked record carries BATTLE_CMD::LORE")
  end),

  H.driveUntil(function()
    return st() == ST_SKILLS and H.readByte(ZCURSOR) == SKILLS_ROW_LORE
  end, 900, { H.pressButtons({ "down" }, 2), H.waitFrames(6) },
    "skills cursor to Lore"),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_LORELOAD end, 300,
    "lore configurator open via the player path", 5),
  H.waitFrames(90),                         -- draws + DMA settle

  H.call(function()
    page("AUTO, opened untouched (Aqua Rake, the free row, in no slot)")
    for i = 0, NSLOTS - 1 do
      H.assertEq(H.readByte(0x1e27 + i), 0,
        string.format("opening the page did not seed OT6_LORELOAD+%d", i))
    end
    page("opened untouched")
    H.screenshot("lorepage_player_path")
    H.log("RENDER OK: Skills->Lore via the player's path for a (hand-staged) "
      .. "STRAGO -- title, three filled slots against AttackName/MagicProp "
      .. "verbatim, two genuinely-empty slots (InitLore's three lores is "
      .. "below the five-slot floor), LEARNED counting the whole bitfield; "
      .. "nothing on an even row, nothing past row 15, nothing in the "
      .. "cursor gutter")
  end),

  H.repeatN(4, { H.pressButtons({ "down" }, 3), H.waitFrames(12) }),
  H.waitFrames(20),
  H.call(function()
    H.assertEq(H.readByte(0x4E), 4, "the cursor is on the last slot")
    page("the cursor on an unset slot")
    H.screenshot("lorepage_unset")
  end),
  H.pressButtons({ "down" }, 3),                            -- (wraps to the first)
  H.waitFrames(20),

  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    H.assertEq(H.readByte(0x1e27 + 0), SLOTTABLE[2] + 1,
      "every Lore is on the page: R gave slot 0 the next, and its row took slot 0's (a swap)")
    H.assertEq(H.readByte(0x1e27 + 1), SLOTTABLE[1] + 1, "... so each is held once")
    for i = #SLOTTABLE, NSLOTS - 1 do
      H.assertEq(H.readByte(0x1e27 + i), 0,
        string.format("slot %d had no AUTO window entry to freeze, stays unset", i))
    end
    page("after the first edit")
    H.assertEq(H.readByte(ZMENUSTATE), ST_LORELOAD, "still on the lore page")
    H.screenshot("lorepage_after_cycle")
    H.log("LIVE: R redrew slot 0 as '" .. nameText(SLOTTABLE[2])
      .. "', the first edit froze the AUTO window into the loadout bytes, and "
      .. "the page says Your choice in the same frame")
  end),

  -- R walks slot 0 on through the slottable lores and wraps: Aqua Rake,
  -- learned and lower than the first, is never a stop
  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    H.assertEq(H.readByte(0x1e27 + 0), SLOTTABLE[1] + 1,
      string.format("R from '%s' went to '%s', past Aqua Rake (the free row is never a slot's), and swapped back",
        nameText(SLOTTABLE[2]), nameText(SLOTTABLE[1])))
  end),

  H.pressButtons({ "y" }, 3),
  H.waitFrames(40),
  H.call(function()
    for i = 0, NSLOTS - 1 do
      H.assertEq(H.readByte(0x1e27 + i), 0,
        string.format("Y cleared OT6_LORELOAD+%d: the loadout is AUTO again", i))
    end
    page("after Y")
    H.screenshot("lorepage_reverted")
    H.log("REVERT: Y put the page back on Automatic -- the five bytes are zero, "
      .. "the window is recomputed")
  end),
})
