-- @suite savestate=figaro_cleared
-- battle_massnum.lua -- the numerals of a hit on five or more targets rest
-- above each monster's shield line (v0.55 RC review).
--
-- A damage numeral is drawn by one of two paths.  A hit on fewer than five
-- targets runs the numeral threads (_c12cc2), which #573 lifted above the
-- line (Ot6NumLift_ext).  A hit on five or more (battle_main's command $03,
-- not $0b) draws every target's numeral at once in DrawDmgNumSprites
-- (@2b57), two 16x16 sprites a target, tiles $60-$A4 (_c2e398), and that
-- path kept vanilla's y: on a five- or six-monster formation an all-enemy
-- attack set its digits on the lines.  The lift now runs there too.
--
-- The opening's line meets no five-monster formation before Edgar has an
-- all-enemy tool, so the formation is staged.  DECLARED SYNTHETIC SETUP
-- (tools/state_write_waivers.txt): the formation word ($11E0) at
-- LoadBattleProp is written to 52, five Rhobites (level 10, 135 HP each;
-- Bombs, the six-monster formation of their level, explode and wipe the
-- party first, build/attempts/wt/v055-rc/fix/a2/try2), and the battle is a front attack ($201F): in a pincer an all-enemy
-- tool reaches one side, three of the five, so no hit has five targets (v0.58's replay rolled one and the party fell,
-- build/attempts/wt/v058-rc/repairs/massnum_pincer.log).  Everything after is play: from figaro_cleared (TERRA,
-- LOCKE, EDGAR in the desert) the party walks into a desert encounter,
-- EDGAR opens his real Tools list and fires the first all-enemy damage tool
-- he carries (AutoCrossbow, Bio Blaster or Flash) on each of his turns
-- until its numerals have drawn; the others Defend.
-- H.hudScreenWatch reads every drawn frame (lib/ot6.lua M.hudScreenCheck),
-- whose mass arm holds RULE mass-lift: with w7e7b3e set, no target's numeral
-- sprite (tiles T and T + 2, palette 4 or 5) has its digit rows on its own
-- monster's line as the screen shows it.
-- Controls: the mass numerals were up (w7e7b3e and a target enabled), and on
-- some frame five or more monsters had theirs drawn beside a shown line.
-- Mutant masslift (configure.py: the path's vanilla y) goes red at the rule.
local H = dofile("tools/tests/lib/ot6.lua")
local P = H.newPacer({ tag = "desert" })   -- one pool's row (#306)
local STATE = "build/states/figaro_cleared.mss.lua"

local MENU, ACTOR, MSTATE, CMDROW = 0x7BCA, 0x62CA, 0x7BC2, 0x890F
local ST_CMD, ST_TOOLS, ST_TRANS = 0x05, 0x30, 0x01
local CMD_TOOLS = 0x09
local EDGAR = 0x04
local FORMATION = 52                      -- five Rhobites
local ALL_TOOLS = { [0xAA] = "AutoCrossbow", [0xA4] = "Bio Blaster", [0xA5] = "Flash" }
local WRITE = { word = function(a, v) H.writeWord(a, v) end }

local staged, edgar, toolRow, fired = false, nil, nil, false
local shot = false

local function cmdRowOf(slot, cmd)
  for r = 0, 3 do
    if H.readByte(0x202E + slot * 12 + r * 3) == cmd then return r end
  end
  return nil
end

-- the menu, 4 frames on and 4 off: EDGAR to Tools, his tool, its (all-enemy)
-- target; everyone else Defends (Right on the command window, then A)
local mf, seen, defStep = 0, nil, {}
local function drive()
  if H.readByte(MENU) == 0 then mf = 0; return {} end
  mf = mf + 1
  if (mf - 1) % 8 >= 4 then return {} end
  local st = H.readByte(MSTATE)
  if st == ST_TRANS then return {} end
  local act = H.readByte(ACTOR) & 3
  local key = act * 256 + st
  if key ~= seen then
    seen = key
    H.log(string.format("[massnum] f%d menu: slot %d in state $%02X", H.frame, act, st))
  end
  if act ~= edgar or fired then
    -- the others Defend (battle_danceboost's bystander): Right turns Fight
    -- into Def., A takes it (state $27 on the way)
    if st == ST_CMD then
      defStep[act] = not defStep[act]
      return defStep[act] and { right = true } or { a = true }
    end
    if st == 0x27 then return { a = true } end
    return { b = true }
  end
  if st == ST_CMD then
    local want = cmdRowOf(edgar, CMD_TOOLS)
    local cur = H.readByte(CMDROW + edgar) & 3
    if cur == want then return { a = true } end
    return { [cur < want and "down" or "up"] = true }
  elseif st == ST_TOOLS then
    if toolRow == nil then
      for i = 0, 7 do
        local id = H.readByte(0x4005 + i * 3)
        if ALL_TOOLS[id] and toolRow == nil then toolRow = i end
      end
      H.assertEq(toolRow ~= nil, true, "EDGAR's Tools list holds an all-enemy damage tool (AutoCrossbow, Bio Blaster "
        .. "or Flash: figaro_cleared's bag)")
      H.log(string.format("[massnum] EDGAR's Tools list: row %d is %s", toolRow,
        ALL_TOOLS[H.readByte(0x4005 + toolRow * 3)]))
    end
    local step = H.kitStep(edgar, toolRow)
    if step then return { [step] = true } end
    return { a = true }
  elseif st == 0x38 or st == 0x39 then
    -- the target: the tool's own (every enemy)
    H.log(string.format("[massnum] f%d EDGAR confirms the tool's own target (every enemy)", H.frame))
    return { a = true }
  end
  return { b = true }
end

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, {
  H.waitFrames(20),
  H.loadState(STATE),
  H.waitFrames(30),
  H.hold({ "b" }),
  H.driveUntil(function() return H.readByte(0x11fa) & 3 == 0 end, 900, {
    H.waitFrames(1),
  }, "chocobo dismount"),
  H.release(),
  H.waitFrames(120),
  H.waitUntil(function() return H.worldSettled() end, 1500, "the world map settled", 5),
  H.call(function()
    P.plan()
    H.hudScreenWatch()
    local lb = H.sym("LoadBattleProp")
    emu.addMemoryCallback(function()
      if staged then return end
      staged = true
      H.log(string.format("[massnum] f%d the battle's formation $%03X -> %d (five Rhobites), staged at LoadBattleProp",
        H.frame, H.readWord(0x11E0) & 0x7FFF, FORMATION))
      WRITE.word(0x11E0, FORMATION)
    end, emu.callbackType.exec, lb, lb)
    local bt = H.sym("InitBattleType")
    emu.addMemoryCallback(function()
      if H.readByte(0x201F) ~= 0 then H.writeByte(0x201F, 0) end
    end, emu.callbackType.exec, bt, bt)
  end),
  H.driveUntil(function() return H.battleLoadStarted() end, 20000, {
    H.call(function() H.setPad(P.pad()) end),
  }, "desert encounter"),
  H.release(),
  H.waitUntil(function() return H.battleActive() end, 900, "battle active", 30),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(staged, true, "the formation was staged at LoadBattleProp")
    local n = #H.formationSpecies()
    H.assertEq(n, 5, "five monsters stand (the staged formation)")
    H.assertEq(H.readByte(0x201F), 0, "control: a front attack (staged)")
    for slot = 0, 3 do
      if H.readByte(0x3ED8 + slot * 2) == EDGAR then edgar = slot end
    end
    H.assertEq(edgar ~= nil, true, "EDGAR is in this party (figaro_cleared)")
    H.assertEq(cmdRowOf(edgar, CMD_TOOLS) ~= nil, true, "EDGAR's Tools command is real")
  end),
  H.driveUntil(function()
    -- the volley's numerals have come and gone
    local S = H.hudScreen
    -- (w7e7b3e, the mass mode, outlives the volley: each target's enable
    -- byte w7e7b3f + t is what goes back to 0 after 64 frames)
    if not fired then return false end
    for t = 0, 9 do if (H.readByte(0x7b3f + t) & 0x7F) ~= 0 then return false end end
    return true
  end, 20000, {
    H.call(function()
      local anyMass = false
      for t = 4, 9 do if (H.readByte(0x7b3f + t) & 0x7F) ~= 0 then anyMass = true end end
      if H.readByte(0x7b3e) ~= 0 and anyMass and not fired then
        fired = true
        H.log(string.format("[massnum] f%d the mass numerals are up (w7e7b3e)", H.frame))
      end
      H.setPad(drive())
      local S = H.hudScreen
      if not shot and (S.massFrames or 0) >= 50 then   -- the numerals at rest
        shot = true
        H.screenshot("battle_massnum")
      end
    end),
  }, "EDGAR's volley and its numerals"),
  H.release(),
  H.call(function()
    local S = H.hudScreen
    H.log(string.format("[massnum] frames checked %d, with a violation %d; mass numerals up on %d frames, drawn by a "
      .. "shown line on %d, at most %d monsters at once", S.frames, S.bad, S.massFrames or 0, S.massDrawn or 0,
      S.massMost or 0))
    H.assertEq((S.massFrames or 0) >= 30, true, "control: a hit on five or more targets' numerals stood >= 30 frames")
    H.assertEq((S.massMost or 0) >= 5, true, "control: five or more monsters' numerals drew beside their shown lines "
      .. "on one frame")
    H.assertEq(S.bad, 0, "RULE mass-lift: no numeral of a hit on five or more targets lies on its monster's line")
  end),
})
