-- @suite slow
-- battle_esperconductor.lua -- Ramuh's signature, Conductor (#328, plan A: docs/design/esper-rework.md;
-- ot6_esper.asm Ot6Conductor): the wearer's lightning spell takes one more shield from a monster weak to lightning.
--
-- Continue post-opera-v1 (LOCKE, EDGAR, SABIN, CELES; Ramuh owned).  Ramuh goes on EDGAR through the Skills menu
-- when nobody seated wears it (the stone grants Bolt).  Staged (declared in state_write_waivers.txt, a mechanism
-- expedient: a signature takes 500 Magic Points in one stone): EDGAR's Ramuh count at 500 on the live esper page.
-- Then random battles by the opera house until one holds a standing, unbroken monster weak to lightning with two
-- shields or more; there EDGAR casts Bolt (unboosted) at it through the real menu (H.kitBattle) while the others
-- Defend.  EDGAR enters each battle cured, and until the Bolt lands the party's HP is held at each member's maximum
-- and he cannot take Imp, Mute, Bserk, Muddle or Sleep (declared: v0.57's line saved him as an Imp, his Magic was
-- refused every turn while the others Defended, and the party fell; build/attempts/wt/v057-rc/esperconductor_red.log).
-- The property, read from every write to that monster's shield count ($3E38 + entity) during EDGAR's
-- cast: the Bolt takes two shields where an unboosted weakness hit takes one.  A battle with no such monster is
-- fought out and the next taken, within the battles that meet every slot of the zone's pool at 99%.  (A negative
-- for the Magic/X-Magic gate, Ramuh's summon from the Magic list's esper row, is not drivable yet: H.kitBattle's
-- spell steer reads the list from its first spell row, not the esper's row above it.)
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
local H = dofile("tools/tests/lib/ot6.lua")

local EDGAR, RAMUH, BOLT, CMD_MAGIC = 4, 0, 0x02, 0x02
local LIVE = 0x317C00
local function seated(c) local b = H.readByte(0x1850 + c); return b ~= 0 and (b & 7) == H.readByte(0x1A6D) end
local function pos(c) return (H.readByte(0x1850 + c) >> 3) & 3 end

local A, B, tries, done, bolted = nil, nil, 0, false, false
local BUDGET = nil
local tgt, writes, plan = nil, {}, {}
local proxy = setmetatable({}, { __index = function(_, i) return plan[i] end, __len = function() return #plan end })

local function arm()
  emu.addMemoryCallback(function(addr, v)
    if tgt and (addr & 0xFFFF) == 0x3E38 + tgt.ent then writes[#writes + 1] = v end
  end, emu.callbackType.write, 0x7E3E38, 0x7E3E38 + 0x14)
end

local function pick()
  tgt, writes, plan = nil, {}, {}
  for s = 0, 5 do
    local e = 8 + s * 2
    local hp = H.readWord(0x3BF4 + e)
    local weak = H.readByte(0x3BE0 + e)
    local sh = H.readByte(0x3E38 + e)
    if tgt == nil and hp > 0 and hp < 0xFFFF and (weak & 0x04) ~= 0 and sh >= 2 and H.readByte(0x3E88 + e) == 0 then
      tgt = { slot = s, ent = e, sh0 = sh }
    end
  end
  H.log(string.format("[conductor] battle %d: formation $%03X, %s", tries, H.readWord(0x3ED4),
    tgt and string.format("slot %d is weak to lightning with %d shields", tgt.slot, tgt.sh0) or "no shielded "
      .. "lightning-weak monster: fought out"))
  if tgt then plan = { { who = EDGAR, cmd = CMD_MAGIC, spell = BOLT, boost = 0, slot = tgt.slot } } end
end

-- the party stands, and EDGAR can cast, until the Bolt is out (declared)
local function hold()
  for s = 0, 3 do
    local e = s * 2
    if H.readByte(0x3ED8 + e) ~= 0xFF and H.readWord(0x3BF4 + e) > 0 then
      H.writeWord(0x3BF4 + e, H.readWord(0x3C1C + e))
      if H.readByte(0x3ED8 + e) == EDGAR then
        -- the battle's own immunity masks: a clear bit keeps the status off
        H.writeByte(0x331C + e, H.readByte(0x331C + e) & ~0x20 & 0xFF)      -- Imp
        H.writeByte(0x331D + e, H.readByte(0x331D + e) & ~0xB8 & 0xFF)      -- Mute, Bserk, Muddle, Sleep
      end
    end
  end
  return false
end

H.run({ maxFrames = 700000 }, {
  H.bootCheckpoint("post-opera-v1"),
  H.lazy(function()
    for c = 0, 13 do if seated(c) and H.readByte(0x1600 + 37 * c + 0x1E) == RAMUH then
      H.assertEq(c, EDGAR, "Ramuh is EDGAR's, or nobody's")
      return H.logStep("[conductor] EDGAR wears Ramuh")
    end end
    H.assertEq(seated(EDGAR), true, "EDGAR is seated")
    return H.equipEsper(function() return pos(EDGAR) end, RAMUH, { tag = "Ramuh -> EDGAR" })
  end),
  H.call(function()
    arm()
    local a = LIVE + 0x10 + (EDGAR * 26 + 0) * 2
    emu.write(a, 500 & 0xFF, emu.memType.snesMemory)
    emu.write(a + 1, 500 >> 8, emu.memType.snesMemory)
    local x, y = H.worldX(), H.worldY()
    local function plain(tx, ty) return (H.worldTileProp(tx, ty) & 0x50) == 0x40 end
    A = { x, y }
    for _, d in ipairs({ { -1, 0 }, { 0, -1 }, { 0, 1 }, { 1, 0 } }) do
      if B == nil and plain(x + d[1], y + d[2]) then B = { x + d[1], y + d[2] } end
    end
    H.assertEq(plain(x, y) and B ~= nil, true, "two plain tiles that roll random battles")
    -- the budget from the zone's pool: the battles within which every slot comes up, at 99%
    local pool = H.encounterPool(H.worldEncounterGroup(B[1], B[2]))
    local pmin = 1
    for slot = 1, 4 do local sl = pool[slot]; if sl and sl.odds and sl.odds > 0 then pmin = math.min(pmin, sl.odds / 256) end end
    BUDGET = math.ceil(math.log(0.01) / math.log(1 - pmin))
    H.log(string.format("[conductor] the rarest slot %.3f: budget %d battles", pmin, BUDGET))
  end),
  H.driveUntil(function() return done end, 650000, {
    H.call(function()
      local r = 0x1600 + 37 * EDGAR
      H.writeByte(r + 0x14, 0)
      if H.readWord(r + 0x09) == 0 then H.writeWord(r + 0x09, 1) end
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 3000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, "a random battle"),
    H.waitUntil(function() return H.battleActive() end, 1200, "the battle is up", 2),
    H.waitFrames(30),
    H.call(function()
      tries = tries + 1
      H.assertEq(tries <= BUDGET, true, string.format("a shielded lightning-weak monster within %d battles", BUDGET))
      pick()
    end),
    H.cond(function() return tgt ~= nil end,
      { H.kitBattle(proxy, { untilPlanDone = true, idle = "defend", maxFrames = 60000, giveUp = hold }),
        -- the plan is done at the confirm; the Bolt lands when EDGAR's turn resolves
        H.waitUntilSoft(function() hold(); return #writes > 0 or not H.battleLoadStarted() end, 2400, "the Bolt lands"),
        H.waitFrames(30),
        H.call(function()
          H.log(string.format("[conductor] slot %d's shield writes during the cast: %s", tgt.slot,
            table.concat(writes, ",")))
          if #writes == 0 then
            H.log("[conductor] the Bolt took no shield (it did not land on the target): the next battle")
            return
          end
          H.assertEq(tgt.sh0 - writes[#writes], 2, "EDGAR's Bolt on a lightning-weak monster took two shields "
            .. "(one for the weakness, one for Conductor)")
          done, tgt = true, nil
        end),

        H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(40000) }, {}) },
      { H.fightBattleByMenu(40000) }),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000, "back on the map", 2),
    H.fieldCare({ tag = "care between battles" }),
  }, "a lightning-weak monster takes EDGAR's Bolt"),
  H.logStep("[conductor] PASS: the signature's Bolt takes two shields from a lightning-weak monster"),
})
