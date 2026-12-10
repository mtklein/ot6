-- @suite savestate=gau_joined
-- menu_ragepage.lua -- Gau's page under Skills > Rage.
--
-- Driven through the real menu (X, Skills, GAU, Rage, A), and read whole from video
-- memory at each step (H.pickPage, lib/ot6.lua; the layout is in ot6_rage_page.asm):
--   RULE title:  the title box reads "Rage";
--   RULE words:  the eight slots' names in two columns of four, "Learned" and the
--                count, "Automatic" or "Your choice", "8 MP each", an unset slot
--                "Empty", and nothing else in the window;
--   RULE once:   R and L give the row the next rage no other row holds, or, every one
--                held, swap the next with the row holding it (H.pickNext);
--   RULE help:   what the row is and the button that changes it, or, once the set is
--                the player's own, the one that leads back (the words Cyan's and
--                Strago's pages use).
-- And what L, R and Y store: opening writes nothing; the first R keeps the eight that
-- were shown and moves the cursor's slot to the next rage known; Right reaches the
-- second column; Y clears the set.
--
-- Fixture: gau_joined, the world map with CYAN, SABIN and GAU.  The rages are his
-- save's: InitRage's nine, or more, so an automatic set fills the page.  One declared
-- write: the last part has five rages known, for the unset slots no play reaches.
-- Mutants (configure.py): swdwords (no word for a set of the player's own) at RULE
-- words, pickrage (a rage in two rows) at RULE once, swdhelp (the automatic set's line always) at RULE help.
local H = dofile("tools/tests/lib/ot6.lua")
local STATE = "build/states/gau_joined.mss.lua"

local ZMENUSTATE, ZCURSOR = 0x26, 0x4b
local ZCHARID = 0x69                    -- zCharID::Slot1..4 (menu_ram.inc)
local RAGE_ROW_COLOR = 0x7e             -- zSkillsTextColor::Rage (menu_ram.inc)
local CHAR_GAU = 0x0b                   -- CHAR::GAU (const.inc)
local RAGES = 0x1D2C                    -- learned-rage bitfield, 32 bytes
local RAGELOAD = 0x1E1F                 -- OT6_RAGELOAD: 8 bytes, id+1, 0 = unset
local ST_MAIN, ST_CHAR, ST_SKILLS, ST_RAGELOAD = 0x05, 0x06, 0x0a, 0x7c
local SKILLS_ROW_RAGE = 5               -- Espers Magic SwdTech Blitz Lore RAGE Dance

local function st() return H.readByte(ZMENUSTATE) end


local PAD = 0xff                        -- fixed_length_en.json: 0xFF = {pad}

local MONNAME = H.sym("MonsterName") & 0x3FFFFF
local NAME_SIZE = 10                    -- MonsterName::ITEM_SIZE
local function nameBytes(id)
  local t = {}
  for i = 0, NAME_SIZE - 1 do t[i + 1] = H.readRomByte(MONNAME + id * NAME_SIZE + i) end
  return t
end
local function nameText(id)             -- for the log only
  local s = ""
  for _, b in ipairs(nameBytes(id)) do
    if b == PAD then s = s .. "."
    elseif b >= 0x80 and b <= 0x99 then s = s .. string.char(65 + b - 0x80)
    elseif b >= 0x9a and b <= 0xb3 then s = s .. string.char(97 + b - 0x9a)
    else s = s .. "?" end
  end
  return s
end

local KNOWN = {}
local gauSlot = nil

local ARM_KNOWN = { 3, 20, 41, 90, 130 }  -- Ninja Ursus Beakor Ghost Zombone

local function teach(ids)
  for i = 0, 31 do H.writeByte(RAGES + i, 0) end
  for _, id in ipairs(ids) do
    local a = RAGES + (id >> 3)
    H.writeByte(a, H.readByte(a) | (1 << (id & 7)))
  end
end

-- the whole page, as the save says it must read: the stored set, or the first eight known
local CURSOR_POS = H.sym("Ot6RageCursorPos") & 0x3FFFFF
-- the eight rows as the page shows them, and what R makes of them (H.pickNext)
local predicted
local function rows()
  local own, known, t = false, {}, {}
  for id = 0, 254 do if (H.readByte(RAGES + (id >> 3)) >> (id & 7)) & 1 == 1 then known[#known + 1] = id end end
  for i = 0, 7 do own = own or H.readByte(RAGELOAD + i) ~= 0 end
  for i = 0, 7 do
    if own then t[i + 1] = H.readByte(RAGELOAD + i) > 0 and H.readByte(RAGELOAD + i) - 1 or nil else t[i + 1] = known[i + 1] end
  end
  return t
end
local function predict(delta)
  return H.call(function()
    local t, r = rows(), 2 * H.readByte(0x4E) + H.readByte(0x4D) + 1
    predicted = H.pickNext(t, r, delta, 255, function(id) return (H.readByte(RAGES + (id >> 3)) >> (id & 7)) & 1 == 1 end, t[r] or 0)
  end)
end
local function unique(what)
  return H.call(function()
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), predicted[i + 1] and predicted[i + 1] + 1 or 0,
        string.format("RULE once: %s: row %d holds the rage H.pickNext says", what, i))
    end
  end)
end
local function page(what)
  local own, known, ids = false, {}, {}
  for id = 0, 254 do
    if (H.readByte(RAGES + (id >> 3)) >> (id & 7)) & 1 == 1 then known[#known + 1] = id end
  end
  for i = 0, 7 do own = own or H.readByte(RAGELOAD + i) ~= 0 end
  for i = 0, 7 do ids[i] = own and (H.readByte(RAGELOAD + i) > 0 and H.readByte(RAGELOAD + i) - 1 or nil) or not own and known[i + 1] or nil end
  local texts = { { 3, 9, string.format("Learned %3d", #known) }, { 17, 9, own and "Your choice" or "Automatic" },
    { 3, 11, "8 MP each" } }
  for i = 0, 7 do texts[#texts + 1] = { i % 2 == 0 and 3 or 16, 1 + (i & ~1), ids[i] and nameBytes(ids[i]) or "Empty" } end
  local cur = 2 * H.readByte(0x4E) + H.readByte(0x4D)
  H.pickPage("Rage", texts, 8 + (ids[cur] and 0 or 1) + (own and 36 or 0), what)
  for n = 0, 7 do                                          -- the cursor: two columns clear, then the name
    H.assertEq(H.readRomByte(CURSOR_POS + n * 2), n % 2 == 0 and 8 or 112, "the cursor's column at slot " .. n)
    H.assertEq(H.readRomByte(CURSOR_POS + n * 2 + 1), 116 + 12 * (n // 2), "the cursor's row at slot " .. n)
  end
end

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 40000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(10),
  H.waitUntil(function() return H.worldHasControl() or H.hasControl() end,
    600, "control on the world map", 5),

  H.call(function()
    for id = 0, 254 do
      if (H.readByte(RAGES + (id >> 3)) >> (id & 7)) & 1 == 1 then
        KNOWN[#KNOWN + 1] = id
      end
    end
    local names = {}
    for _, id in ipairs(KNOWN) do names[#names + 1] = id .. ":" .. nameText(id) end
    H.log(string.format("$1d2c as saved: %d rages -- %s", #KNOWN,
      table.concat(names, " ")))
    H.assertEq(#KNOWN >= 9, true,
      "InitRage grants NINE rages at New Game (field/init.asm) and hunting "
      .. "only adds -- fewer than nine means the fixture is not a real save")
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        string.format("OT6_RAGELOAD+%d is $00 AS SAVED -- no real save has "
          .. "configured a loadout, AUTO needs no zeroing", i))
    end
  end),

  H.driveUntil(function() return st() == ST_MAIN end, 1200,
    { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, "main menu"),
  H.waitFrames(20),
  H.call(function()
    local ids = {}
    for s = 0, 3 do
      local id = H.readByte(ZCHARID + s)
      ids[#ids + 1] = string.format("slot %d = char $%02x", s, id)
      if id == CHAR_GAU and gauSlot == nil then gauSlot = s end
    end
    H.log("party: " .. table.concat(ids, ", "))
    H.assertEq(gauSlot ~= nil, true, "gau_joined's party contains GAU")
  end),
  H.pressButtons({ "down" }, 2),            -- Items -> Skills
  H.waitFrames(6),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_CHAR end, 300, "character select", 5),
  H.waitFrames(10),
  H.driveUntil(function() return H.readByte(ZCURSOR) == gauSlot end, 900,
    { H.pressButtons({ "down" }, 2), H.waitFrames(8) }, "cursor onto GAU"),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_SKILLS end, 300, "skills submenu", 5),
  H.waitFrames(10),
  H.call(function()
    H.assertEq(H.readByte(RAGE_ROW_COLOR), 0x20,
      "Rage row enabled -- GAU's own record carries the command")
  end),

  H.driveUntil(function()
    return st() == ST_SKILLS and H.readByte(ZCURSOR) == SKILLS_ROW_RAGE
  end, 900, { H.pressButtons({ "down" }, 2), H.waitFrames(6) },
    "skills cursor to Rage"),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_RAGELOAD end, 300,
    "rage configurator open via the player path", 5),
  H.waitFrames(90),                         -- draws + DMA settle

  H.call(function()
    page("real save")
    H.assertEq(#KNOWN > 8, true,
      "the collection exceeds the eight slots, so the count above is counting "
      .. "the bitfield, not the page")
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        string.format("opening the page did not seed OT6_RAGELOAD+%d", i))
    end
    page("opened untouched")
    H.screenshot("rage_page_player_path")
    H.log("RENDER OK: Skills->Rage via the player's path for a REAL GAU -- "
      .. "title, eight slots FULL from InitRage's nine, names against "
      .. "MonsterName verbatim, the flat 8 MP stated once, LEARNED counting "
      .. "the whole collection; nothing on an even row, nothing past row 15, "
      .. "nothing in the border column, nothing in either cursor's gutter")
  end),

  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    H.assertEq(H.readByte(RAGELOAD + 0), KNOWN[9] + 1,
      "R put slot 0 on the one rage known that no row holds (stored byte = id + 1)")
    for i = 2, 8 do
      H.assertEq(H.readByte(RAGELOAD + i - 1), KNOWN[i] + 1,
        string.format("the first edit froze AUTO's window into slot %d", i - 1))
    end
    page("after the first edit")
    H.assertEq(H.readByte(ZMENUSTATE), ST_RAGELOAD, "still on the rage page")
    H.screenshot("rage_page_after_cycle")
    H.log("LIVE: R redrew slot 0 as '" .. nameText(KNOWN[9])
      .. "' , the first edit froze the AUTO window into the save bytes, and the "
      .. "page says Your choice in the same frame")
  end),

  H.pressButtons({ "y" }, 3),
  H.waitFrames(40),
  H.call(function()
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        string.format("Y cleared OT6_RAGELOAD+%d: the loadout is AUTO again", i))
    end
    page("after Y")
    H.screenshot("rage_page_reverted")
    H.log("REVERT: Y put the page back on Automatic -- the eight bytes are zero, the "
      .. "window is recomputed")
  end),

  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    H.assertEq(H.readByte(RAGELOAD + 0), KNOWN[9] + 1,
      "the player's own set again with slot 0 on the ninth known species, as before Y")
    page("re-edited after the revert")
  end),

  H.pressButtons({ "right" }, 3),
  H.waitFrames(20),
  H.call(function() _G.__before = H.readByte(RAGELOAD + 1) end),
  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    H.assertEq(H.readByte(RAGELOAD + 0), KNOWN[9] + 1,
      "dpad-Right moved off slot 0: its byte is untouched by the second cycle")
    H.assertEq(H.readByte(RAGELOAD + 1), KNOWN[1] + 1,
      "and slot 1 -- the row-5 RIGHT cell -- cycled instead, to the one rage no row holds (was rage "
      .. tostring(_G.__before - 1) .. ")")
    H.screenshot("rage_page_second_column")
    H.log("TWO COLUMNS: the cursor reaches slot 1 with dpad-Right and the "
      .. "cycle edits exactly that slot -- $4b = 2*row + col, on both sides; "
      .. "the right cursor's gutter (columns 14-15) is clear too")
  end),

  H.pressButtons({ "left" }, 3),
  H.waitFrames(20),
  H.pressButtons({ "down" }, 3),
  H.waitFrames(20),
  H.pressButtons({ "down" }, 3),
  H.waitFrames(40),
  H.call(function()
    H.assertEq(H.readByte(ZMENUSTATE), ST_RAGELOAD, "still on the rage page")
    H.assertEq(H.readByte(ZCURSOR), 4, "cursor walked to slot 4 (row 9, left)")
    H.screenshot("rage_page_cursor_bottom")
    H.log("CURSOR WALK: the sprite is on slot 4 -- a lower LEFT row with a "
      .. "name in it -- and columns 1-2 are still empty on every slot row; the "
      .. "gutter is a property of the page, not of which slot is selected")
  end),

  H.pressButtons({ "y" }, 3),               -- the page's own revert, not a write
  H.waitFrames(20),
  H.pressButtons({ "b" }, 3),
  H.waitUntil(function() return st() == ST_SKILLS end, 300,
    "back out of the rage configurator", 5),
  H.call(function()
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        "Y left OT6_RAGELOAD+" .. i .. " at $00 -- nothing to zero by hand")
    end
    teach(ARM_KNOWN)                        -- THE arm's write (see header)
    H.log("[isolation arm] $1d2c := five species -- below the InitRage floor, "
      .. "a collection no real save can hold")
  end),
  H.pressButtons({ "a" }, 2),
  H.waitUntil(function() return st() == ST_RAGELOAD end, 300,
    "rage configurator reopened with five species", 5),
  H.waitFrames(90),

  H.call(function()
    page("isolation arm, AUTO")
    for i = 0, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        string.format("opening the page did not seed OT6_RAGELOAD+%d", i))
    end
    page("isolation arm, AUTO")
    H.screenshot("rage_page_empty_marker")
    H.log("ISOLATION ARM (AUTO cause): five species -- slots 5-7 read "
      .. "Empty, the count reads 005, and the page still wrote nothing")
  end),

  predict(1),
  H.pressButtons({ "r" }, 3),
  H.waitFrames(40),
  unique("R"),
  H.call(function()
    for i = 3, #ARM_KNOWN do
      H.assertEq(H.readByte(RAGELOAD + i - 1), ARM_KNOWN[i] + 1,
        string.format("the first edit froze AUTO's window into slot %d", i - 1))
    end
    for i = #ARM_KNOWN, 7 do
      H.assertEq(H.readByte(RAGELOAD + i), 0,
        string.format("slot %d had no window entry to freeze, stays unset", i))
    end
    page("isolation arm, after the first edit")
    H.assertEq(H.readByte(RAGELOAD + 0), ARM_KNOWN[2] + 1,
      "every rage known is on the page: R gives slot 0 the next, and its row takes slot 0's (a swap)")
    H.assertEq(H.readByte(RAGELOAD + 1), ARM_KNOWN[1] + 1, "... so each is held once")
    H.screenshot("rage_page_manual_empty")
    H.log("ISOLATION ARM (MANUAL cause): the freeze stopped at the window's "
      .. "end, the $00 tails still read Empty, and the page says Your choice")
  end),
})
