-- @suite
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- field_reequip.lua -- Config's Reequip on Empty (coverage-v064 gap 16).
--
-- Taking off a Genji Glove, a Gauntlet or a Merit Award changes what the hands may hold, so on leaving the Relic
-- menu FF6 says "Equipment changed" and re-equips by Config's Reequip: Optimum (the line's setting, which
-- M.dressRelics corrects) or Empty, which takes the weapon, shield, helmet and armour off into the bag.  OT6 keeps
-- vanilla's path (CheckReequipRelics is vanilla's size) but meets it with its own two-weapon relic rules.
--
-- Played: Continue wor-colosseum-v1 (the Falcon by Maranda; CYAN seated, a katana in each hand under his Genji
-- Glove), set Reequip to Empty in the Config menu, take CYAN's Genji Glove off in the Relic menu and back out.
-- Asserted:
--   RULE message: leaving the menu passes the reequip message (menu state $6C) and then Empty's state ($6E), not
--                 Optimum's ($6D);
--   RULE empty:   CYAN's four gear slots read empty ($FF), his other relic stays on;
--   RULE bag:     each of the four pieces he wore, and the glove, is one more in the bag; nothing else moved.
-- Nothing is written.  Mutant (configure.py): noempty (state $6E's EquipRemoveAll skipped) red at RULE empty.
local H = dofile("tools/tests/lib/ot6.lua")
local CYAN, GENJI = 0x02, 0xD1
local REC = 0x1600 + 37 * CYAN

-- the field's Config menu, by left/right on its rows (battle_cursormemory's walk)
local ZMENUSTATE, ZCURSOR, ZCFGROW = 0x26, 0x4B, 0x4E
local function configSet(rows, what)
  local ph = 0
  local function allOk() for _, r in ipairs(rows) do if not r.ok() then return false end end; return true end
  local function home() return H.hasControl() or (H.worldMode() and H.worldHasControl()) end
  return H.withReset(H.seqStep({
    H.driveUntil(function() return H.menuRunning() and H.readByte(ZMENUSTATE) == 0x05 end, 1200,
      { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, what .. ": the main menu"),
    H.driveUntil(function() return allOk() and not H.menuRunning() and home() end, 6000, {
      H.call(function()
        ph = (ph + 1) % 12
        local held = {}
        local s = H.menuRunning() and H.readByte(ZMENUSTATE) or -1
        if allOk() then
          if s ~= -1 then held = { "b" } end
        elseif s == 0x05 then
          local at = H.readByte(ZCURSOR)
          held = at == 5 and { "a" } or { at < 5 and "down" or "up" }
        elseif s == 0x0E then
          local r = nil
          for _, x in ipairs(rows) do if r == nil and not x.ok() then r = x end end
          local at = H.readByte(ZCFGROW)
          held = at == r.row and { r.dir } or { at < r.row and "down" or "up" }
        end
        H.setPad(ph < 4 and held or {})
      end),
    }, what),
    H.call(function()
      H.log(string.format("[reequip] %s: Config $1D4D=$%02X $1D4E=$%02X (set in the Config menu)", what,
        H.readByte(0x1D4D), H.readByte(0x1D4E)))
    end),
  }), function() ph = 0 end)
end

local bad = {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  H.log("[reequip] WRONG RULE " .. rule .. ": " .. text)
end
local gear0, bag0, states = {}, {}, {}
local watching = false
emu.addEventCallback(function()
  if not watching or not H.menuRunning() then return end
  local s = H.readByte(0x26)
  if states[#states] ~= s then states[#states + 1] = s end
end, emu.eventType.startFrame)

H.run({ maxFrames = 60000 }, {
  H.bootCheckpoint("wor-colosseum-v1"),
  H.call(function()
    H.assertEq((H.readByte(0x1850 + CYAN) & 7) == H.activeParty(), true,
      "CYAN is in the active party (wor-colosseum-v1)")
    H.assertEq(H.readByte(REC + 0x23) == GENJI or H.readByte(REC + 0x24) == GENJI, true,
      "CYAN wears a Genji Glove (wor-colosseum-v1)")
    H.assertEq(H.readByte(REC + 0x1F) ~= 0xFF and H.readByte(REC + 0x20) ~= 0xFF, true,
      "both of CYAN's hands hold something")
    H.assertEq(H.readByte(0x1D4E) & 0x10, 0, "the save's Reequip reads Optimum")
  end),
  configSet({ { row = 7, dir = "right", ok = function() return (H.readByte(0x1D4E) & 0x10) ~= 0 end } },
    "Config: Reequip Empty"),
  H.call(function()
    H.assertEq(H.readByte(0x1D4E) & 0x10, 0x10, "Config's Reequip reads Empty")
    for k = 0, 5 do gear0[k] = H.readByte(REC + 0x1F + k) end
    for i = 0, 255 do bag0[i] = { H.readByte(0x1869 + i), H.readByte(0x1969 + i) } end
    H.log(string.format("[reequip] CYAN wears %02X %02X %02X %02X | %02X %02X", gear0[0], gear0[1], gear0[2],
      gear0[3], gear0[4], gear0[5]))
    watching = true
  end),
  H.lazy(function()
    return H.unequipRelics(CYAN, { H.readByte(REC + 0x23) == GENJI and 4 or 5 }, { tag = "CYAN's Genji Glove off" })
  end),
  H.waitUntil(function() return not H.menuRunning() end, 1200, "the menu closed", 5),
  H.call(function()
    watching = false
    local t = {}
    for _, s in ipairs(states) do t[#t + 1] = string.format("%02X", s) end
    H.log("[reequip] the menu's states: " .. table.concat(t, " "))
    local saw6c, after = false, nil
    for _, s in ipairs(states) do
      if s == 0x6C then saw6c = true elseif saw6c and after == nil and (s == 0x6D or s == 0x6E) then after = s end
    end
    if not saw6c then wrong("message", "the reequip message (state $6C) never came") end
    if after ~= 0x6E then wrong("message", string.format("after the message came state %s, not Empty's $6E",
      after and string.format("$%02X", after) or "none")) end
    local glove = gear0[4] == GENJI and 4 or 5
    for k = 0, 3 do
      if H.readByte(REC + 0x1F + k) ~= 0xFF then
        wrong("empty", string.format("CYAN's gear slot %d holds $%02X, not empty", k, H.readByte(REC + 0x1F + k)))
      end
    end
    local other = glove == 4 and 5 or 4
    if H.readByte(REC + 0x1F + other) ~= gear0[other] then
      wrong("empty", string.format("CYAN's other relic $%02X became $%02X", gear0[other], H.readByte(REC + 0x1F + other)))
    end
    local want = {}
    for i = 0, 255 do if bag0[i][1] ~= 0xFF then want[bag0[i][1]] = (want[bag0[i][1]] or 0) + bag0[i][2] end end
    for _, k in ipairs({ 0, 1, 2, 3, glove }) do
      if gear0[k] ~= 0xFF then want[gear0[k]] = (want[gear0[k]] or 0) + 1 end
    end
    local now = {}
    for i = 0, 255 do
      local id = H.readByte(0x1869 + i)
      if id ~= 0xFF then now[id] = (now[id] or 0) + H.readByte(0x1969 + i) end
    end
    for id = 0, 0xFE do
      if (now[id] or 0) ~= (want[id] or 0) then
        wrong("bag", string.format("item $%02X: %d in the bag, not %d", id, now[id] or 0, want[id] or 0))
      end
    end
    for _, r in ipairs({ "message", "empty", "bag" }) do H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation") end
    H.log("[reequip] PASS")
  end),
})
