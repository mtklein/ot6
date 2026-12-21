-- @suite slow savestate=wor_colosseum_in
-- battle_colosseumbets.lua -- the Colosseum across its kinds of opponent, and a lost wager (coverage-v064 gap 18).
--
-- The line wagers six items, all won (gen_wor_colosseum).  The fighters are the engine's (RandCharAction picks every
-- command), with OT6's Boost and Break in the fight; #591 redrew the wager's and the prize's names.
--
-- Boots wor_colosseum_in (CELES, RELM, CYAN and TERRA inside the Colosseum, before the guard) and wagers, through
-- the real menus (H.colosseumBet), items of the bag the line holds there, each for a different opponent and prize:
--   first the Megalixir against Siegfried (a swordsman: 32,760 HP in the Colosseum) with TERRA sent, the loss:
--   she takes some 2,500 HP off him before he fells her (v0.65, build/attempts/wt/v065-systems/); then the Elixir
--   (Cactrot, the needles: a Rename Card), the Pearl Lance (Sky Base, a machine: Strato), the Moogle Suit (Madam,
--   a caster: Nutkin Suit), the Air Anchor (Brontaur, a beast: Zephyr Cape), the Thunder Shld (Outsider, a
--   thrower: Genji Shld), each with the fighter a player sends (H.colosseumFighter), and the TortoiseShld
--   against the Steroidite (25,000 HP, Rush x3) with CELES sent.
-- Asserted, for each wager (whichever way it went):
--   RULE record: the opponent and the prize are the ones ColosseumProp names for the item ($0206, $0207);
--   RULE fight:  the Colosseum's formation ($23F, $3A97 set) with the fighter alone in seat 0;
--   RULE pay:    the wager is spent; a win adds the prize and a loss nothing, the fighter down as the battle hands
--                back; no experience either way;
-- and RULE lost: Siegfried's wager is lost (TERRA down, the Megalixir gone, no Tintinabar), the run going on in the
-- Colosseum (no game over).  Nothing is written.
-- Mutant (configure.py): colprize (LoadColosseumProp's prize read from the record's second byte) red at RULE record.
local H = dofile("tools/tests/lib/ot6.lua")
local CELES = 6
local TERRA = 0
local WAGERS = {
  { id = 0xEF, what = "the Megalixir (Siegfried), TERRA sent", fighter = TERRA, lose = true },
  { id = 0xEE, what = "the Elixir (Cactrot)" },
  { id = 0x21, what = "the Pearl Lance (Sky Base)" },
  { id = 0x9F, what = "the Moogle Suit (Madam)" },
  { id = 0xA9, what = "the Air Anchor (Brontaur)" },
  { id = 0x62, what = "the Thunder Shld (Outsider)" },
  { id = 0x65, what = "the TortoiseShld (Steroidite), CELES sent", fighter = CELES },
}
local CP = H.sym("ColosseumProp") & 0x3FFFFF

local bad, seen = {}, {}
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  H.log("[colbets] WRONG RULE " .. rule .. ": " .. text)
end
local function tally(rule) seen[rule] = (seen[rule] or 0) + 1 end

local inBattle, handBack, fighter = nil, nil, nil
emu.addMemoryCallback(function()
  if inBattle ~= nil then return end
  inBattle = { form = H.readWord(0x11E0), mode = H.readByte(0x3A97), seat0 = H.readByte(0x3ED8),
    seat1 = H.readByte(0x3EDA), f = H.frame }
end, emu.callbackType.exec, H.sym("UpdateSRAM"), H.sym("UpdateSRAM"))
emu.addEventCallback(function()
  if inBattle == nil or handBack ~= nil or fighter == nil or H.battleLoadStarted() then return end
  handBack = { hp = H.readWord(0x1600 + 37 * fighter + 9), st1 = H.readByte(0x1600 + 37 * fighter + 0x14), f = H.frame }
end, emu.eventType.startFrame)
local function xp(c)
  return H.readByte(0x1600 + 37 * c + 0x11) | (H.readByte(0x1600 + 37 * c + 0x12) << 8)
    | (H.readByte(0x1600 + 37 * c + 0x13) << 16)
end

local function bet(w)
  local had, prizeHad, xp0, prize, opp = 0, 0, 0, 0, 0
  return H.seqStep({
    H.call(function()
      inBattle, handBack = nil, nil
      fighter = w.fighter or H.colosseumFighter()
      H.assertEq(H.invCountOf(w.id) > 0, true, w.what .. ": the item is in the bag (wor_colosseum_in's)")
      opp, prize = H.readRomByte(CP + w.id * 4), H.readRomByte(CP + w.id * 4 + 2)
      had, prizeHad, xp0 = H.invCountOf(w.id), H.invCountOf(prize), xp(fighter)
      H.assertEq((H.readByte(0x1850 + fighter) & 7) == H.activeParty() and H.readWord(0x1600 + 37 * fighter + 9) > 0,
        true, w.what .. ": the fighter is seated and standing")
    end),
    H.lazy(function() return H.colosseumBet(w.id, { what = w.what, fighter = fighter }) end),
    H.call(function()
      local b = H.colosseumLog[#H.colosseumLog]
      tally("record")
      if b.opponent ~= opp or b.prize ~= prize then
        wrong("record", string.format("%s: opponent $%02X prize $%02X, ColosseumProp names $%02X and $%02X", w.what,
          b.opponent, b.prize, opp, prize))
      end
      tally("fight")
      if inBattle == nil or inBattle.form & 0x3FF ~= 0x23F or inBattle.mode == 0 or inBattle.seat0 ~= fighter
          or inBattle.seat1 ~= 0xFF then
        wrong("fight", string.format("%s: the fight was %s", w.what, inBattle and string.format(
          "formation $%03X, mode $%02X, seats %02X %02X", inBattle.form, inBattle.mode, inBattle.seat0, inBattle.seat1)
          or "never seen"))
      end
      tally("pay")
      local wagerNow = H.invCountOf(w.id)
      if b.won then
        local wantWager = had - 1 + (prize == w.id and 1 or 0)
        if wagerNow ~= wantWager then wrong("pay", string.format("%s: won, the wager %d -> %d, not %d", w.what, had,
          wagerNow, wantWager)) end
        if prize ~= w.id and H.invCountOf(prize) ~= prizeHad + 1 then
          wrong("pay", string.format("%s: won, the prize $%02X %d -> %d", w.what, prize, prizeHad, H.invCountOf(prize)))
        end
      else
        if wagerNow ~= had - 1 then wrong("pay", string.format("%s: lost, the wager %d -> %d", w.what, had, wagerNow)) end
        if prize ~= w.id and H.invCountOf(prize) ~= prizeHad then
          wrong("pay", string.format("%s: lost, and the prize $%02X %d -> %d", w.what, prize, prizeHad,
            H.invCountOf(prize)))
        end
        if handBack == nil or handBack.hp ~= 0 then
          wrong("pay", string.format("%s: lost, and the fighter handed back with %s HP", w.what,
            handBack and tostring(handBack.hp) or "unread"))
        end
      end
      if xp(fighter) ~= xp0 then wrong("pay", string.format("%s: the fighter's experience %d -> %d", w.what, xp0,
        xp(fighter))) end
      if w.lose then
        tally("lost")
        if b.won then wrong("lost", w.what .. ": won, where TERRA takes a tenth of his HP before he fells her") end
        H.assertEq(H.mapId() & 0x1FF, 413, w.what .. ": the run goes on in the Colosseum after the loss")
      end
      H.log(string.format("[colbets] %s: %s (opponent $%02X, prize $%02X)", w.what, b.won and "WON" or "LOST", opp, prize))
    end),
  })
end

local body = { H.loadState("build/states/wor_colosseum_in.mss.lua"), H.waitFrames(30) }
for _, w in ipairs(WAGERS) do body[#body + 1] = bet(w) end
body[#body + 1] = H.call(function()
  local t = {}
  for _, r in ipairs({ "record", "fight", "pay", "lost" }) do t[#t + 1] = r .. " " .. (seen[r] or 0) end
  H.log("[colbets] judged: " .. table.concat(t, ", "))
  for _, r in ipairs({ "record", "fight", "pay", "lost" }) do H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation") end
  H.assertEq(seen.record == #WAGERS and seen.lost == 1, true, "every wager was judged")
  H.log("[colbets] PASS")
end)
H.run({ maxFrames = 1500000 }, body)
