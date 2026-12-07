-- @suite savestate=wor_leo_pre
-- menu_dragoonspear.lua -- the Dragoon Boots lend no spear (#588): they turn
-- Fight into Jump, as in FF6, and grant nothing else.
--
-- v0.51 to v0.56 let whoever wore them equip any spear (#567).  Owner,
-- 2026-12-04: "let's maybe just remove the idea of dragoon boots allowing
-- spears to equip for now."
--
-- Played from wor_leo_pre (the World of Ruin's Thamasa, map 344): STRAGO, who cannot hold a spear by his own
-- equip bit, and the bag's Dragoon Boots (the line's, from the Magitek factory's chest, gen_mrf_kefka) and
-- spears.  Everything goes through the real menus, once without the boots and once in them, and both times:
--   * the Equip menu's weapon list does not offer the bag's spear;
--   * the Item menu's details for it do not name him;
--   * in Thamasa's weapon shop (shop 72) his sprite stands still on the Gold Lance's row, and jumps on the
--     Gravity Rod's (his own: the instrument's positive control);
-- and putting the boots on moves neither hand (they are not one of the relics the Relic menu re-equips for),
-- and Empty and Optimum in them give him the strongest weapon of his own, though the bag's best spear is
-- stronger than any.  The spears are this suite's own list ($1D-$24).  Nothing is written but the
-- party's whole start (#569).  The save that held
-- a spear by the boots is golden-saves/junk/v0.56-boots-spear's.
-- Red on v0.56's ROM at the first check in the boots (build/attempts/wt/v057-playtest/logs/dragoonspear_v056.log).
local H = dofile("tools/tests/lib/ot6.lua")

local STRAGO = 7
local REC = 0x1600 + 37 * STRAGO
local BOOTS = 0xBF
local GOLD_LANCE, SHOP = 0x22, 72
local function isSpear(id) return id ~= nil and id >= 0x1D and id <= 0x24 end
local function st() return H.menuRunning() and H.readByte(0x26) or -1 end
local function ctl() if H.worldMode() then return H.worldHasControl() end return H.hasControl() end
local function pos()
  local b = H.readByte(0x1850 + STRAGO)
  if (b & 7) ~= H.activeParty() then return nil end
  return (b >> 3) & 3
end
local function itemProp(id, off) return H.readRomByte((H.sym("ItemProp") & 0x3FFFFF) + id * 30 + off) end
local function baseWord(id) return itemProp(id, 1) | (itemProp(id, 2) << 8) end
local function isWeapon(id) return id ~= 0xFF and (itemProp(id, 0) & 0x87) == 1 end
local function power(id) return itemProp(id, 20) end
local function ownBit(id) return (baseWord(id) >> STRAGO) & 1 == 1 end
local imp = nil
local function isImp(id)
  if imp == nil then
    imp = {}
    local t = H.sym("ImpItem") & 0x3FFFFF
    for i = 0, 15 do imp[H.readRomByte(t + i)] = true end
    imp[0xFF] = nil
  end
  return imp[id] == true
end
local function hands() return H.readByte(REC + 0x1F), H.readByte(REC + 0x20) end

-- the weapons the game's Optimum would weigh for him (bag plus hands, Imp items out), the strongest one, by the
-- menu's rule: his own bit (withBoots: v0.56's, a spear too)
local function optimumBest(withBoots)
  local best, bp = nil, -1
  local seen = {}
  local a, b = hands()
  local pool = { a, b }
  for slot = 0, 255 do
    local id = H.readByte(0x1869 + slot)
    if id ~= 0xFF and H.readByte(0x1969 + slot) > 0 then pool[#pool + 1] = id end
  end
  for _, id in ipairs(pool) do
    if id ~= 0xFF and not seen[id] and isWeapon(id) and not isImp(id)
        and (ownBit(id) or (withBoots and isSpear(id))) then
      seen[id] = true
      if power(id) > bp then best, bp = id, power(id) end
    end
  end
  return best, bp
end

-- ---- the Equip menu's weapon list ----------------------------------------------------------------------------
local function weaponList(tag, id, res)
  return H.equipWeapon(function() return pos() end, id,
    { slot = 0, tag = string.format("%s: weapon $%02X", tag, id), result = res })
end

-- ---- the Item menu's details (menu_leo's walk): who can equip, at $7E9D89, $FF-terminated -----------------------
local function itemWho(tag, id, out)
  local ph, phase = 0, "in"
  return H.withReset(H.driveUntil(function() return phase == "done" and not H.menuRunning() and ctl() end, 20000, {
    H.call(function()
      ph = (ph + 1) % 12
      local s, held = st(), {}
      if phase == "in" then
        if s == -1 then
          if ctl() then held = { "x" } end
        elseif s == 0x05 then
          held = H.readByte(0x4B) == 0 and { "a" } or { up = true }
        elseif s == 0x08 or s == 0x19 then
          local slot = H.invSlotOf(id)
          if slot == nil then error(tag .. string.format(": $%02X is not in the bag", id), 0) end
          held = H.readByte(0x4B) == slot and { "a" } or { [H.readByte(0x4B) < slot and "down" or "up"] = true }
        elseif s == 0x64 and ph == 0 then
          out.who = {}
          for i = 0, 15 do
            local c = H.readByte(0x7E9D89 + i)
            if c == 0xFF then break end
            out.who[#out.who + 1] = c
          end
          H.log(string.format("[spear] %s: the Item menu's details for $%02X: who can equip {%s}", tag, id,
            table.concat(out.who, ",")))
          H.screenshot("menu_dragoonspear_" .. tag .. "_itemwho")
          phase = "out"
        end
      end
      if phase == "out" then
        if s == -1 then phase = "done" else held = { "b" } end
      end
      if ph < 4 then H.setPad(held) else H.setPad({}) end
    end),
  }, tag .. ": the Item menu's details"), function() ph, phase = 0, "in" end)
end
local function lists(t, c) for _, v in ipairs(t or {}) do if v == c then return true end end return false end

-- ---- Thamasa's weapon shop: his sprite's pose on a row ---------------------------------------------------------
-- ShopCharSpriteTask_01 (shop.asm): while the Buy list is up, a member who can equip the row's item (_c3c19c,
-- the Ot6EquipWord site) is drawn with the jumping animation, wTaskAnimPtr = wTaskSpeedX + 9; else
-- wTaskAnimPtr = wTaskSpeedX.  The task's member is w7e35c9 at the task's offset.
local function shopPose(actor)
  local code = H.sym("ShopCharSpriteTask") & 0xFFFF
  local cp, ap, sp, who = H.sym("wTaskCodePtr"), H.sym("wTaskAnimPtr"), H.sym("wTaskSpeedX"), H.sym("w7e35c9")
  for x = 0, 0x7E, 2 do
    if H.readWord(cp + x) == code and H.readByte(who + x) == actor then
      local a, s = H.readWord(ap + x), H.readWord(sp + x)
      if a == s + 9 then return "jump" end
      if a == s then return "stand" end
      return string.format("anim %04X speed %04X", a, s)
    end
  end
  return "none"
end
local function shop(tag, rows, out)
  local ph, phase, k = 0, "buy", 1
  return H.seqStep({
    H.cond(function() return H.worldMode() end, {
      H.worldNavTo(251, 230, { maxFrames = 6000, playBattles = "tactical",
        arrive = function() return (H.mapId() & 0x1FF) == 344 and not H.worldMode() end }),
      H.waitUntil(function() return (H.mapId() & 0x1FF) == 344 and H.hasControl() end, 2400, tag .. ": Thamasa", 1),
    }, {}),
    -- (the second visit starts inside: the first one left the party at the counter)
    H.cond(function() return (H.mapId() & 0x1FF) ~= 345 end, {
      H.crossDoor(14, 37, 345, 10, 47, tag .. ": Thamasa's weapon shop 344 (14,37) -> 345"),
    }, {}),
    H.shopTalk(11, 37, tag .. ": Thamasa's weapon shop"),
    H.call(function() H.assertEq(H.shopId(), SHOP, tag .. ": the counter opened shop " .. SHOP) end),
    H.withReset(H.driveUntil(function() return phase == "done" end, 6000, {
      H.call(function()
        ph = ph + 1
        if phase == "buy" then
          H.setPad(ph > 20 and ph < 25 and { "a" } or {})
          if ph > 40 then phase, ph = "seek", 0 end
        elseif phase == "seek" then
          local want = rows[k]
          local row = H.readByte(0x4B)
          if H.readByte(0x7E9D89 + row) == want then
            H.setPad({})
            if ph >= 40 then
              local pose = shopPose(STRAGO)
              out[want] = pose
              H.log(string.format("[spear] %s: shop %d, row %d ($%02X): STRAGO's sprite %s", tag, SHOP, row, want, pose))
              H.screenshot(string.format("menu_dragoonspear_%s_shop_%02X", tag, want))
              k, ph = k + 1, 0
              if rows[k] == nil then phase = "done" end
            end
          else
            local wantRow = nil
            for r = 0, 7 do if H.readByte(0x7E9D89 + r) == want then wantRow = r end end
            if wantRow == nil then error(string.format("%s: shop %d sells no $%02X", tag, SHOP, want), 0) end
            H.setPad((ph % 12) < 3 and { [row < wantRow and "down" or "up"] = true } or {})
            if (ph % 12) == 11 then ph = 0 end
          end
        end
      end),
    }, tag .. ": the shop's rows"), function() ph, phase, k = 0, "buy", 1 end),
    H.release(),
    H.shopClose(tag .. ": Thamasa's weapon shop"),
  })
end

-- ---- Empty, then Optimum (menu_leo's walk): the game's own pick --------------------------------------------------
local function optimum(tag, out)
  local ph, phase = 0, "in"
  return H.seqStep({
    H.emptyEquip(STRAGO, { tag = tag .. ": Empty" }),
    H.withReset(H.driveUntil(function() return phase == "done" and not H.menuRunning() and ctl() end, 6000, {
      H.call(function()
        ph = (ph + 1) % 12
        local s, held = st(), {}
        if phase == "in" then
          if s == -1 then
            if ctl() then held = { "x" } end
          elseif s == 0x05 then
            held = H.readByte(0x4B) == 2 and { "a" } or { [H.readByte(0x4B) < 2 and "down" or "up"] = true }
          elseif s == 0x06 then
            local p = pos()
            held = H.readByte(0x4B) == p and { "a" } or { [H.readByte(0x4B) < p and "down" or "up"] = true }
          elseif s == 0x36 then
            if H.readByte(REC + 0x1F) ~= 0xFF then
              phase = "out"
            else
              held = H.readByte(0x4B) == 1 and { "a" } or { [H.readByte(0x4B) < 1 and "right" or "left"] = true }
            end
          end
        end
        if phase == "out" then
          if s == -1 then phase = "done" else held = { "b" } end
        end
        if ph < 4 then H.setPad(held) else H.setPad({}) end
      end),
    }, tag .. ": Optimum"), function() ph, phase = 0, "in" end),
    H.call(function() out.weapon = H.readByte(REC + 0x1F) end),
  })
end

local SPEAR, OTHER = nil, nil
-- the boots' relic slot, staged from the live save (TESTING.md: who wears which relic is the play's luck): a
-- Merit Award (relic +12 bit 5, bit 15 of the equip word) lends every spear by itself, so one comes off first and
-- its slot takes the boots; else an empty slot; else slot 4, whose relic the boots replace
local BSLOT, MERIT = nil, nil
local function relicAt(s) return H.readByte(0x1600 + 37 * 7 + 0x1F + s) end
local function isMerit(r) return r ~= 0xFF and (H.readRomByte((H.sym("ItemProp") & 0x3FFFFF) + r * 30 + 12) & 0x20) ~= 0 end
local function stageBootsSlot()
  return H.seqStep({
    H.call(function()
      MERIT = nil
      for s = 4, 5 do if MERIT == nil and isMerit(relicAt(s)) then MERIT = s end end
      BSLOT = MERIT or (relicAt(4) == 0xFF and 4) or (relicAt(5) == 0xFF and 5) or 4
      H.log(string.format("[spear] STRAGO's relics $%02X $%02X: the boots go in slot %d%s", relicAt(4), relicAt(5),
        BSLOT, MERIT and " (a Merit Award comes off first)" or ""))
    end),
    H.lazy(function()
      if MERIT == nil then return H.seqStep({}) end
      return H.unequipRelics(7, { MERIT }, { tag = "the Merit Award off STRAGO" })
    end),
    H.call(function()
      H.assertEq(isMerit(relicAt(4)) or isMerit(relicAt(5)), false,
        "precondition: STRAGO wears no Merit Award (it would lend the spears without the boots)")
    end),
  })
end
local ROD = 0x3A          -- the Gravity Rod: shop 72 sells it and it is STRAGO's own (asserted below)
local pre, post = {}, {}
local preWho, postWho = {}, {}
local preShop, postShop = {}, {}
local opt = {}
local heldR, heldL = nil, nil
-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)
H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 200000 }, {
  H.loadState("build/states/wor_leo_pre.mss.lua"),
  H.waitFrames(30),
  stageBootsSlot(),
  H.call(function()
    H.assertEq(pos() ~= nil, true, "precondition: STRAGO in the active party (gen_wor_leo seats him)")
    H.assertEq(H.invCountOf(BOOTS) > 0, true,
      "precondition: the Dragoon Boots in the bag (the Magitek factory's chest, gen_mrf_kefka)")
    for c = 0, 15 do
      local r = 0x1600 + 37 * c
      H.assertEq(H.readByte(r + 0x23) ~= BOOTS and H.readByte(r + 0x24) ~= BOOTS, true,
        string.format("precondition: nobody wears the Dragoon Boots yet (block %d)", c))
    end
    -- the bag's spears he cannot hold by his own bit, strongest first
    local sp = {}
    for slot = 0, 255 do
      local id = H.readByte(0x1869 + slot)
      if isSpear(id) and H.readByte(0x1969 + slot) > 0 and not ownBit(id) and not isImp(id) then sp[#sp + 1] = id end
    end
    table.sort(sp, function(a, b) return power(a) > power(b) end)
    H.assertEq(#sp >= 2, true, "precondition: two kinds of spear STRAGO cannot hold by his own bit in the bag")
    SPEAR, OTHER = sp[1], sp[2]
    H.assertEq(isWeapon(ROD) and ownBit(ROD), true, "the Gravity Rod is a weapon of STRAGO's own")
    H.assertEq(ownBit(GOLD_LANCE), false, "the Gold Lance is not his by his own bit")
    local own = optimumBest(false)
    H.log(string.format("[spear] the bag's spears: $%02X (power %d), $%02X (power %d); his own best is $%02X (power %d)",
      SPEAR, power(SPEAR), OTHER, power(OTHER), own or 0xFF, own and power(own) or 0))
    H.assertEq(own ~= nil and power(SPEAR) > power(own), true, "precondition: the bag's best spear is stronger than "
      .. "his own best, so Optimum would take it if the boots lent it")
  end),

  -- ---- A. without the boots --------------------------------------------------------------------------------------
  H.lazy(function() return weaponList("pre", SPEAR, pre) end),
  H.call(function()
    H.assertEq(pre.found, false, string.format("without the boots: the Equip menu does not offer $%02X", SPEAR))
    H.assertEq(isSpear((hands())), false, "without the boots: no spear in his hand")
  end),
  H.lazy(function() return itemWho("pre", SPEAR, preWho) end),
  H.call(function()
    H.assertEq(lists(preWho.who, STRAGO), false,
      string.format("without the boots: the Item menu does not name STRAGO for $%02X", SPEAR))
  end),
  shop("pre", { ROD, GOLD_LANCE }, preShop),
  H.call(function()
    H.assertEq(preShop[ROD], "jump", "the shop's control: STRAGO jumps on the Gravity Rod's row (his own weapon)")
    H.assertEq(preShop[GOLD_LANCE], "stand", "without the boots: he stands still on the Gold Lance's row")
  end),

  -- ---- B. the boots on ----------------------------------------------------------------------------------------
  H.call(function() heldR, heldL = hands() end),
  H.lazy(function()
    return H.equipWeapon(function() return pos() end, BOOTS, { slot = BSLOT, tag = "the Dragoon Boots on STRAGO" })
  end),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(relicAt(BSLOT), BOOTS, "STRAGO wears the Dragoon Boots")
    local a, b = hands()
    H.log(string.format("[spear] the boots on: hands $%02X $%02X (before $%02X $%02X)", a, b, heldR, heldL))
    H.assertEq(a == heldR and b == heldL, true, "the boots on: neither hand moved")
  end),
  H.lazy(function() return weaponList("post", SPEAR, post) end),
  H.call(function()
    H.assertEq(post.found, false, string.format("the boots on: the Equip menu does not offer $%02X", SPEAR))
  end),
  H.lazy(function() return itemWho("post", SPEAR, postWho) end),
  H.call(function()
    H.assertEq(lists(postWho.who, STRAGO), false,
      string.format("the boots on: the Item menu does not name STRAGO for $%02X", SPEAR))
  end),
  shop("post", { ROD, GOLD_LANCE }, postShop),
  H.call(function()
    H.assertEq(postShop[ROD], "jump", "the shop's control, the boots on: he jumps on the Gravity Rod's row")
    H.assertEq(postShop[GOLD_LANCE], "stand", "the boots on: he stands still on the Gold Lance's row")
  end),
  optimum("post", opt),
  H.call(function()
    local best = optimumBest(false)
    H.log(string.format("[spear] Empty, then Optimum: $%02X (power %d); the bag's best spear $%02X (power %d)",
      opt.weapon, power(opt.weapon), SPEAR, power(SPEAR)))
    H.assertEq(isSpear(opt.weapon), false, "the boots on: Optimum gives him no spear")
    H.assertEq(power(opt.weapon), power(best), string.format("but the strongest weapon of his own ($%02X)", best))
    H.log("[spear] PASS: the boots lend no spear in the Equip menu, Optimum, the Item menu or the shop")
  end),
})
