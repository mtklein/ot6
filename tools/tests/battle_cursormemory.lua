-- @suite slow
-- OT6_CHECKPOINT_LAYOUT: ot6-codex-o8-v1
-- battle_cursormemory.lua -- Config's Cursor: Memory in battle, across OT6's skill lists (coverage-v064 gap 5).
--
-- With Cursor on Memory, a list a character opened keeps its cursor from one of his turns to the next (the
-- command window's open, UpdateMenuState_04, leaves the cursor block $890F-$896A alone; on Reset it clears it).
-- OT6's lists are new or reshaped: the kit window (the Tools shell: Tools, Blitz, SwdTech, LOCKE's thief list,
-- SETZER's table, RELM's Painter, CELES's Rune Knight) is one column of up to eight entries that scrolls, its
-- rows packed or holed; Lore, Rage and Dance are one column in Lore's window, packed; Magic is packed (#541).
--
-- Played: Continue wor-colosseum-v1 (the Falcon by Maranda), set Battle Mode to Wait and Cursor to Memory in
-- the field's Config menu (real input; $1D4D/$1D4E read back), and seat three parties in the Falcon's cabin in
-- turn, each flown back to the landing and paced into random battles:
--   P1 SABIN (Blitz), CYAN (SwdTech), EDGAR (Tools), STRAGO (Lore)
--   P2 GAU (Rage), MOG (Dance), CELES (Runic), LOCKE (Steal: the thief list)
--   P3 GOGO (Tools, Blitz, Steal, set in his Status menu), SETZER (Slot), RELM (Painter), TERRA (Magic)
-- Each character's list: on one turn, open it, walk the cursor to its LAST entry (scrolling the list where it
-- is longer than the window), back out with B and Defend; on his next turn, open it again, then press R (a
-- boost pending re-stages the rows) and L, back out and Defend.  GOGO's three kits share one cursor (the
-- kit window's, per seat): on one turn each of his kits is walked to its last entry and the other two are then
-- opened from there; his next turn opens the last of them again.  Asserted, every frame a list takes input:
--   RULE listed:   the entry under the cursor is a listed one (a kit cell not $FF; for Lore, Rage, Dance and
--                  Magic an entry below the list's count), never an empty or hidden row;
--   RULE scroll:   the list is scrolled no further than its last full window (no blank row at its foot);
--                  (the kit window from its first frame, which shows the cursor the open drew the window with)
-- and at the reopen:
--   RULE memory:   the cursor is on the entry it was left on (the list's last), from the window's first frame;
--   RULE boost:    a boost pressed and taken back with the list up leaves the cursor on that entry;
--   RULE end:      Down at the last entry (pressed twice) leaves the cursor on it;
--   RULE cross:    each of GOGO's kits opened on another's cursor rests on a listed entry, scrolled no further than
--                  its last window.  Fixed in v0.65 (wt/v065-cursor): v0.64's Tools, Blitz and SwdTech opens did
--                  not clamp the shared cursor (only the thief, Setzer, Painter and Rune Knight lists ran
--                  Ot6ThiefClamp), so after his Steal list's eighth entry his six Tools opened scrolled to 4, two
--                  blank rows on the window and the cursor on one, within one command window whatever the Config
--                  says, and Memory carried it to his next turn.  Every kit's open now clamps (Ot6KitOpenClamp,
--                  MakeToolsList_04's first draw).  CROSS_FAULT = true held the old ROM;
--   RULE short:    the rules above, on a Tools, Blitz or SwdTech list of fewer than four entries (CYAN's three
--                  SwdTech rows).  Fixed in v0.65 (wt/v065-cursor): v0.64's Down from the last entry moved the
--                  cursor onto the window's empty fourth row (UpdateMenuState_30's store, Ot6ToolsCursorStore,
--                  clamped only the thief, Setzer, Painter and Rune Knight lists), and Memory reopened the list
--                  there; an EDGAR with three tools or a SABIN with three blitzes, the opening hours, met it.  The
--                  store now keeps every kit's cursor on a listed row.  SHORT_FAULT = true held the old ROM.
-- and at the end, RULE tested: every character's every list met RULE end and was reopened on an entry past the first,
-- and each of GOGO's six crossings was opened from an entry past the first.  Entry 0 is where Reset puts the cursor
-- too, so a check there tests nothing (v0.65's review: SETZER's was only ever on entry 0, and the suite passed).
-- The battles are then fought out (H.fightBattleByMenu).  Nothing is written.
-- Mutants (configure.py): memreset (the command window's open clears the cursor block whatever the Config says,
-- Reset's arm) red at RULE memory; kitend (Down at a kit list's last entry scrolls on past it) red at RULE scroll;
-- kitshort (the store clamps Tools, Blitz and SwdTech no more, v0.64's rule) red at RULE short; kitcross (the
-- kit window's open clamps no more, v0.64's Tools, Blitz and SwdTech) red at RULE cross.
local H = dofile("tools/tests/lib/ot6.lua")
-- The fault this suite found (see RULE cross, the header): true while the ROM still has it.
local CROSS_FAULT = false
local SHORT_FAULT = false

local TERRA, LOCKE, CYAN, EDGAR, SABIN, CELES, STRAGO, RELM, SETZER, MOG, GAU, GOGO =
  0x00, 0x01, 0x02, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C
local NAMES = { [TERRA] = "TERRA", [LOCKE] = "LOCKE", [CYAN] = "CYAN", [EDGAR] = "EDGAR", [SABIN] = "SABIN",
  [CELES] = "CELES", [STRAGO] = "STRAGO", [RELM] = "RELM", [SETZER] = "SETZER", [MOG] = "MOG", [GAU] = "GAU",
  [GOGO] = "GOGO" }
local CMD = { MAGIC = 0x02, STEAL = 0x05, SWDTECH = 0x07, TOOLS = 0x09, BLITZ = 0x0A, RUNIC = 0x0B, LORE = 0x0C,
  PAINT = 0x0D, SLOT = 0x0F, RAGE = 0x10, DANCE = 0x13 }
local CMDNAME = { [0x02] = "Magic", [0x05] = "Steal", [0x07] = "SwdTech", [0x09] = "Tools", [0x0A] = "Blitz",
  [0x0B] = "Runic", [0x0C] = "Lore", [0x0D] = "Painter", [0x0F] = "Slot", [0x10] = "Rage", [0x13] = "Dance" }
local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
local ST_CMD, ST_DEF = 0x05, 0x27
local LANDING = { 69, 183 }                                 -- the Falcon's tile by Maranda (wor-colosseum-v1's)
local FIGHT = {}
H.NAV_REFIRE_HOLD = true
local K = H.worLegKit({ fight = FIGHT, names = NAMES })
local regroup, liftOff = K.regroup, K.liftOff

-- ---- the lists ---------------------------------------------------------------------------------------
-- kind -> { state = the select state, entry(a), n(a) the entries, listed(a, e), scroll(a), top(a) the furthest
-- scroll, last(a) the last listed entry, step(a, want) the button toward an entry }
local function kitCell(e) return H.readByte(0x4005 + e * 3) end
local function lastListed(n, ok)
  local l = nil
  for e = 0, n - 1 do if ok(e) then l = e end end
  return l
end
local KIND = {}
KIND.kit = {
  state = 0x30,
  scroll = function(a) return H.readByte(0x895F + a) end,
  entry = function(a) return H.readByte(0x895F + a) + H.readByte(0x8967 + a) end,
  listed = function(a, e) return e < 8 and kitCell(e) ~= 0xFF end,
  last = function(a) return lastListed(8, function(e) return kitCell(e) ~= 0xFF end) end,
}
KIND.kit.top = function(a) local l = KIND.kit.last(a); return l and math.max(0, l + 1 - 4) or 0 end
local function oneColumn(state, sc, row, nfn)
  local k = { state = state }
  k.scroll = function(a) return H.readByte(sc + a) end
  k.entry = function(a) return H.readByte(sc + a) + H.readByte(row + a) end
  k.n = nfn
  k.listed = function(a, e) return e < nfn(a) end
  k.last = function(a) local n = nfn(a); return n > 0 and n - 1 or nil end
  k.top = function(a) return math.max(0, nfn(a) - 4) end
  return k
end
local function danceN()
  local n = 0
  for c = 0, 7 do if H.readByte(0x267E + c) ~= 0xFF then n = n + 1 end end
  return n
end
KIND.lore = oneColumn(0x1B, 0x891F, 0x8927, function() return H.readByte(0x3A87) end)
KIND.rage = oneColumn(0x1E, 0x892B, 0x8933, function() return H.readByte(0x3A9A) end)
KIND.dance = oneColumn(0x21, 0x8937, 0x893B, danceN)
KIND.magic = {
  state = 0x0E,
  n = function(a) return H.readByte(0x3CF8 + a * 2) end,
  scroll = function(a) return H.readByte(0x8913 + a) end,
  entry = function(a) return (H.readByte(0x8913 + a) + H.readByte(0x891B + a)) * 2 + H.readByte(0x8917 + a) end,
}
KIND.magic.listed = function(a, e) return e < KIND.magic.n(a) end
KIND.magic.last = function(a) local n = KIND.magic.n(a); return n > 0 and n - 1 or nil end
KIND.magic.top = function(a) return math.max(0, (KIND.magic.n(a) + 1) // 2 - 4) end
local KINDOF = { [CMD.MAGIC] = "magic", [CMD.LORE] = "lore", [CMD.RAGE] = "rage", [CMD.DANCE] = "dance" }
local function kindOf(cmd) return KIND[KINDOF[cmd] or "kit"] end
local SELECT = {}
for _, k in pairs(KIND) do SELECT[k.state] = k end
-- the button that moves an entry toward `want` in kind k
local function stepToward(k, a, want)
  if k == KIND.magic then
    local cr = H.readByte(0x8913 + a) + H.readByte(0x891B + a)
    local col = H.readByte(0x8917 + a)
    if cr ~= want // 2 then return cr < want // 2 and "down" or "up" end
    if col ~= want % 2 then return col < want % 2 and "right" or "left" end
    return nil
  end
  local e = k.entry(a)
  if e < want then return "down" elseif e > want then return "up" end
  return nil
end

-- ---- the rules, every frame a list takes input -------------------------------------------------------------
local bad = {}
local tested = {}             -- RULE tested: what was checked where it could fail -> how many times (key: testKey)
local needed = {}             -- the keys the seated parties owe, in order (party)
local function testKey(what, ch, cmd, from)
  return string.format("%s: %s's %s%s", what, NAMES[ch], CMDNAME[cmd],
    from and " opened from his " .. CMDNAME[from] or "")
end
local function note(key) tested[key] = (tested[key] or 0) + 1 end
local seen = { listed = 0, scroll = 0, memory = 0, boost = 0, cross = 0, ends = 0, short = 0 }
local function wrong(rule, text)
  bad[rule] = (bad[rule] or 0) + 1
  if bad[rule] <= 6 then H.log("[cursormem] WRONG RULE " .. rule .. ": " .. text) end
end
local function seatChar(a) return H.readByte(0x3ED8 + a * 2) end
local function who(a) return NAMES[seatChar(a)] or string.format("char $%02X", seatChar(a)) end
-- the rule a violation on seat a's open list is judged under: GOGO's crossings and the short kit lists are the two
-- faults this suite found (CROSS_FAULT, SHORT_FAULT), each under its own rule
local openCross = {}          -- seat -> the kit whose cursor this list was opened on (GOGO's crossings), or nil
local function shortKit(k, a)
  local l = k.last(a)
  return k == KIND.kit and H.readByte(0x6168) <= 2 and l ~= nil and l + 1 < 4
end
local function ruleFor(k, a, base)
  if openCross[a] then return "cross" end
  if shortKit(k, a) then return "short" end
  return base
end
local lastSt, stFrames = -1, 0
local openCmd = {}            -- seat -> the command whose list is up
local function watch()
  if not H.battleLoadStarted() or H.readByte(MENU) == 0 then lastSt, stFrames = -1, 0; return end
  local st, a = H.readByte(MSTATE), H.readByte(ACTOR) & 3
  stFrames = st == lastSt and stFrames + 1 or 0
  lastSt = st
  local k = SELECT[st]
  -- (the kit window is judged from its first frame: the select state's update has not run yet, so the cursor reads
  -- as the open drew the window with; a cursor set right only by the select's store would show the wrong rows)
  if k == nil or (stFrames < 1 and k ~= KIND.kit) then return end
  local e, sc, top = k.entry(a), k.scroll(a), k.top(a)
  local tag = string.format("f%d %s's %s list", H.frame, who(a), CMDNAME[openCmd[a] or -1] or "?")
  -- (a list opened on another kit's cursor is GOGO's crossing, judged under its own rule: the fault below)
  local cross = openCross[a]
  if cross then tag = tag .. " (opened on his " .. CMDNAME[cross] .. " list's cursor)" end
  if shortKit(k, a) then tag = tag .. " (shorter than the window)" end
  local r = ruleFor(k, a, "listed")
  if k.last(a) ~= nil then
    seen[r] = (seen[r] or 0) + 1
    if not k.listed(a, e) then
      wrong(r, string.format("%s: the cursor is on entry %d (scroll %d), which is not listed (last %d)", tag, e, sc,
        k.last(a)))
    end
  end
  if r == "listed" then seen.scroll = seen.scroll + 1 end
  if sc > top then
    wrong(ruleFor(k, a, "scroll"), string.format("%s: scrolled to %d, past the list's last window (%d)", tag, sc, top))
  end
end

-- ---- the plan: per character, a queue of turns ------------------------------------------------------------
-- a turn is a list of opens { cmd, go = "last" | nil, check = "memory" | nil, boost = bool }, then a Defend
local plan, want, notes = {}, {}, {}
local function turnsFor(ch, cmds)
  if #cmds == 1 then
    return { { { cmd = cmds[1], go = "last" } }, { { cmd = cmds[1], check = "memory", boost = true } } }
  end
  -- GOGO: one turn per kit -- that kit to its last entry, then each other kit opened from there, then that kit
  -- again
  local t = {}
  for i, c in ipairs(cmds) do
    local opens = { { cmd = c, go = "last" } }
    for j, d in ipairs(cmds) do if j ~= i then opens[#opens + 1] = { cmd = d, cross = c } end end
    opens[#opens + 1] = { cmd = c }
    t[#t + 1] = opens
  end
  -- and his next turn: the last of them, on the entry the last list was left on
  t[#t + 1] = { { cmd = cmds[#cmds], check = "memory", boost = true } }
  return t
end

-- ---- the battle controller ---------------------------------------------------------------------------------
local tapB, tapN, cool = nil, 0, 0
local function tap(b) tapB, tapN = b, 0 end
local function pump()
  if tapB ~= nil then
    tapN = tapN + 1
    if tapN <= 3 then H.setPad({ tapB }); return true end
    H.setPad({})
    if tapN >= 8 then tapB = nil end
    return true
  end
  return false
end
local cur = {}                -- seat -> { turn index, open index, phase }
local boostSnd0 = nil
local function cmdRow(a, cmd)
  for r = 0, 3 do if H.readByte(0x202E + a * 12 + r * 3) == cmd then return r end end
  return nil
end
local function planOf(a) return plan[seatChar(a)] end
local function pendBoost(a) return H.readByte(0x3E9D + a * 2) end
local function finish(a, what)
  local c = cur[a]
  c.open = c.open + 1
  c.phase = "cmd"
  if what then H.log("[cursormem] " .. what) end
end
local function step()
  if pump() then return end
  if not H.battleLoadStarted() then H.setPad({}); return end
  if H.readByte(MENU) == 0 then
    -- a battle message waiting for its key
    if H.battleKeyWait() then tap("a") else H.setPad({}) end
    return
  end
  local st, a = H.readByte(MSTATE), H.readByte(ACTOR) & 3
  local p = planOf(a)
  cur[a] = cur[a] or { turn = 1, open = 1, phase = "cmd" }
  local c = cur[a]
  local turn = p and p[c.turn]
  local o = turn and turn[c.open]
  if st == ST_CMD then
    if o == nil then
      -- the turn's opens are done (or nothing is planned): Defend
      tap("right")
      return
    end
    if c.phase ~= "cmd" then c.phase = "cmd" end
    local r = cmdRow(a, o.cmd)
    H.assertEq(r ~= nil, true, string.format("%s's command window holds %s", who(a), CMDNAME[o.cmd]))
    local at = H.readByte(0x890F + a)
    if at ~= r then tap(at < r and "down" or "up"); return end
    openCmd[a], openCross[a] = o.cmd, o.cross
    c.phase = "opening"
    tap("a")
    return
  end
  if st == ST_DEF then
    if o == nil and turn ~= nil then
      c.turn, c.open, c.phase = c.turn + 1, 1, "cmd"
      H.log(string.format("[cursormem] f%d %s Defends (turn %d done)", H.frame, who(a), c.turn - 1))
    end
    tap("a")
    return
  end
  local k = SELECT[st]
  if k == nil then H.setPad({}); return end
  if o == nil or c.phase == "cmd" then tap("b"); return end      -- a window no open of ours is on: back out
  if stFrames < 2 then H.setPad({}); return end
  local tag = string.format("f%d %s's %s list", H.frame, who(a), CMDNAME[o.cmd])
  if c.phase == "opening" then
    c.phase = "in"
    local e, last = k.entry(a), k.last(a)
    H.log(string.format("[cursormem] %s opens on entry %d (scroll %d, last %d, mode $%02X; cells %s)", tag, e,
      k.scroll(a), last or -1, H.readByte(0x6168), k == KIND.kit and (function()
        local t = {}
        for i = 0, 7 do t[#t + 1] = string.format("%02X", kitCell(i)) end
        return table.concat(t, " ")
      end)() or "-"))
    if o.check == "memory" then
      local w = want[seatChar(a)]
      if w ~= nil then
        seen.memory = seen.memory + 1
        local expect = math.min(w, last or w)
        if expect > 0 then note(testKey("memory", seatChar(a), o.cmd)) end
        if e ~= expect then
          wrong(ruleFor(k, a, "memory"), string.format("%s: reopened on entry %d, not the entry %d it was left on", tag, e, expect))
        end
      end
    end
    if o.cross then
      -- the shared cursor as his last list left it, or this list's end when that is nearer
      local w = want[seatChar(a)]
      local expect = w and last and math.min(w, last)
      if expect and expect > 0 then note(testKey("crossing", seatChar(a), o.cmd, o.cross)) end
      if expect and k.listed(a, expect) and e ~= expect then
        wrong("cross", string.format("%s: opened from his %s on entry %d, not %d (left on %d, last %d)", tag,
          CMDNAME[o.cross], e, expect, w, last))
      end
      notes[#notes + 1] = { who = who(a), from = CMDNAME[o.cross], to = CMDNAME[o.cmd], e = e, last = last,
        listed = last == nil or k.listed(a, e), scroll = k.scroll(a), top = k.top(a) }
    end
  end
  if o.go == "last" then
    local last = k.last(a)
    local s = last and stepToward(k, a, last)
    if s then tap(s); return end
    H.log(string.format("[cursormem] %s: the cursor on its last entry, %d (scroll %d)", tag, last or -1, k.scroll(a)))
    o.go, o.ends = nil, 2
  end
  -- RULE end: Down at the list's last entry leaves the cursor there (twice)
  if o.ends ~= nil and o.ends > 0 then
    o.ends = o.ends - 1
    o.endAt = o.endAt or k.entry(a)
    tap("down")
    return
  end
  if o.endAt ~= nil then
    seen.ends = seen.ends + 1
    if o.endAt > 0 then note(testKey("end", seatChar(a), o.cmd)) end
    if k.entry(a) ~= o.endAt then
      wrong(ruleFor(k, a, "end"), string.format("%s: Down at the last entry moved the cursor from %d to %d", tag, o.endAt, k.entry(a)))
    end
    o.endAt = nil
  end
  if o.boost and pendBoost(a) == 0 and H.readByte(0x3E9C + a * 2) > 0 and c.boosted == nil then
    local e0 = k.entry(a)
    c.boosted = { e = e0, snd = H.kitBoostSounds(), f = H.frame }
    tap("r")
    return
  end
  if c.boosted ~= nil and c.boosted.done == nil then
    if H.kitBoostSounds() == c.boosted.snd and H.frame - c.boosted.f < 40 then H.setPad({}); return end
    seen.boost = seen.boost + 1
    local e = k.entry(a)
    H.log(string.format("[cursormem] %s: R (pending %d): the cursor on entry %d", tag, pendBoost(a), e))
    if e ~= c.boosted.e then
      wrong(ruleFor(k, a, "boost"), string.format("%s: R moved the cursor from entry %d to %d", tag, c.boosted.e, e))
    end
    c.boosted.done = true
    if pendBoost(a) > 0 then tap("l"); return end
  end
  if c.boosted ~= nil and pendBoost(a) > 0 then tap("l"); return end
  c.boosted = nil
  want[seatChar(a)] = k.entry(a)        -- where the cursor is left
  finish(a)
  tap("b")
end

local function allDone(members)
  for _, ch in ipairs(members) do
    local p = plan[ch]
    local s = nil
    for a = 0, 3 do if seatChar(a) == ch then s = a end end
    if p ~= nil and s ~= nil and (cur[s] == nil or cur[s].turn <= #p) then return false end
  end
  return true
end

-- a random battle: pace beside the landing
local A, B = nil, nil
local function worldBattle(tag)
  return H.seqStep({
    H.waitUntil(function() return H.worldMode() and H.worldHasControl() and H.worldSettled() end, 6000,
      tag .. ": world control", 5),
    H.call(function()
      A, B = nil, nil
      local x, y = H.worldX(), H.worldY()
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
        local bx, by = x + d[1], y + d[2]
        if B == nil and H.worldPassable(bx, by) then A, B = { x, y }, { bx, by } end
      end
      H.assertEq(B ~= nil, true, string.format("%s: a passable world tile beside (%d,%d)", tag, x, y))
    end),
    H.driveUntil(function() return H.battleLoadStarted() end, 60000, {
      H.worldNavTo(function() return B[1] end, function() return B[2] end,
        { maxFrames = 4000, arrive = function() return H.battleLoadStarted() end }),
      H.call(function() A, B = B, A end),
    }, tag .. ": a random battle on the world map"),
    H.waitUntil(function() return H.battleActive() end, 1200, tag .. ": the battle is up", 2),
  })
end

-- the field's Config menu: Battle Mode Wait (row 0) and Cursor Memory (row 6), by left/right; read back
local ZMENUSTATE, ZCURSOR, ZCFGROW = 0x26, 0x4B, 0x4E
local function configSet(rows, what)
  local ph = 0
  local function ok(r) return r.ok() end
  local function allOk() for _, r in ipairs(rows) do if not ok(r) then return false end end; return true end
  return H.withReset(H.seqStep({
    H.driveUntil(function() return H.menuRunning() and H.readByte(ZMENUSTATE) == 0x05 end, 1200,
      { H.pressButtons({ "x" }, 4), H.waitFrames(30) }, what .. ": the main menu"),
    H.driveUntil(function() return allOk() and not H.menuRunning() and H.worldMode() and H.worldHasControl() end,
      6000, {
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
            for _, x in ipairs(rows) do if r == nil and not ok(x) then r = x end end
            local at = H.readByte(ZCFGROW)
            held = at == r.row and { r.dir } or { at < r.row and "down" or "up" }
          end
          H.setPad(ph < 4 and held or {})
        end),
      }, what),
    H.call(function()
      H.log(string.format("[cursormem] %s: Config $1D4D=$%02X $1D4E=$%02X (set in the Config menu)", what,
        H.readByte(0x1D4D), H.readByte(0x1D4E)))
    end),
  }), function() ph = 0 end)
end

-- GOGO's commands in his Status menu (battle_gogokits' walk)
local function gogoCmdByte(row) return H.readByte(0x1600 + 37 * GOGO + 0x16 + row) end
local function gogoCommands(wantCmds, what)
  local ph = 0
  local function allSet()
    for _, w in ipairs(wantCmds) do if gogoCmdByte(w[1]) ~= w[2] then return false end end
    return true
  end
  local function steer(cur, row) if cur == row then return { "a" } end return { cur < row and "down" or "up" } end
  local function ctl() return H.hasControl() or (H.worldMode() and H.worldHasControl()) end
  return H.withReset(H.driveUntil(function()
    return allSet() and not H.menuRunning() and ctl()
  end, 9000, {
    H.call(function()
      ph = (ph + 1) % 12
      local s = H.menuRunning() and H.readByte(0x26) or -1
      local held = {}
      local w = nil
      for _, x in ipairs(wantCmds) do if w == nil and gogoCmdByte(x[1]) ~= x[2] then w = x end end
      if w == nil then
        if s ~= -1 then held = { "b" } end
      elseif s == -1 then
        if ctl() then held = { "x" } end
      elseif s == 0x05 then
        held = steer(H.readByte(0x4B), 4)
      elseif s == 0x06 then
        local b = H.readByte(0x1850 + GOGO)
        H.assertEq((b & 7) == H.activeParty(), true, what .. ": GOGO is in the active party")
        held = steer(H.readByte(0x4B), (b >> 3) & 3)
      elseif s == 0x0C then
        held = steer(H.readByte(0x4B), w[1])
      elseif s == 0x6A then
        local n, row = H.readByte(0x7E9D89), nil
        for r = 0, n - 1 do if H.readByte(0x7E9D8A + r) == w[2] then row = r end end
        H.assertEq(row ~= nil, true, string.format("%s: command $%02X is in GOGO's list", what, w[2]))
        held = steer(H.readByte(0x4B), row)
      end
      H.setPad(ph < 4 and held or {})
    end),
  }, what), function() ph = 0 end)
end

-- A party that Defends through GOGO's four long turns can be worn down by what the landing deals (P3 wiped at
-- shift 0 on the v0.65 ROM, Mantodea, Sprinter and two Spek Tors): once a standing seat falls below half its HP, or
-- one falls, the planned turns stop and the fight driver (which cures) takes the battle; an unfinished plan is built
-- anew for the next battle (step() strikes off a turn's go and ends as it plays them, and the next battle opens
-- every list on entry 0), so every rule is still met in one battle's turns.
local function hurt()
  if not H.battleActive() then return false end
  for a = 0, 3 do
    local ch, present = H.readByte(0x3ED8 + a * 2), (H.readByte(0x3AA0 + a * 2) & 1) ~= 0
    local hp, max = H.readWord(0x3BF4 + a * 2), H.readWord(0x3C1C + a * 2)
    if ch < 16 and present and max > 0 and max < 10000 and hp * 2 < max then return true end
  end
  return false
end

local function party(tag, members, cmds, gogo)
  local list = {}
  list[#list + 1] = regroup(members)
  if gogo then list[#list + 1] = gogo end
  list[#list + 1] = liftOff()
  list[#list + 1] = H.waitUntil(function() return H.airshipControl() end, 3000, tag .. ": the pilot's controls", 5)
  list[#list + 1] = H.flyTo(LANDING[1], LANDING[2], { what = tag .. ": the Falcon back by Maranda", fight = FIGHT })
  list[#list + 1] = H.waitUntil(function() return H.worldMode() and H.worldHasControl() end, 6000,
    tag .. ": world control on the landing", 5)
  list[#list + 1] = H.call(function()
    plan, want, cur = {}, {}, {}
    for _, ch in ipairs(members) do
      plan[ch] = turnsFor(ch, cmds[ch])
      for _, c in ipairs(cmds[ch]) do
        needed[#needed + 1] = testKey("end", ch, c)
        for _, d in ipairs(cmds[ch]) do
          if d ~= c then needed[#needed + 1] = testKey("crossing", ch, d, c) end
        end
      end
      needed[#needed + 1] = testKey("memory", ch, cmds[ch][#cmds[ch]])
    end
    H.log(string.format("[cursormem] %s seated: %s", tag, H.partiesLine()))
  end)
  local battles = 0
  local function spent()
    for _, ch in ipairs(members) do if plan[ch] ~= nil then return false end end
    return true
  end
  list[#list + 1] = H.driveUntil(function() return spent() and not H.battleLoadStarted() end, 600000, {
    H.fieldCare({ tag = tag .. ": care", threshold = 0.9, mpBand = 0.9 }),
    worldBattle(tag),
    H.call(function()
      battles = battles + 1
      cur = {}
      for _, ch in ipairs(members) do
        if plan[ch] ~= nil then
          -- whatever an earlier battle left unfinished begins again, whole
          plan[ch], want[ch] = turnsFor(ch, cmds[ch]), nil
          H.log(string.format("[cursormem] %s battle %d: %s has %d turn(s) planned", tag, battles, NAMES[ch], #plan[ch]))
        end
      end
    end),
    H.driveUntil(function() return not H.battleLoadStarted() or allDone(members) or hurt() end, 60000, {
      { tick = function() watch(); step(); return "frame" end, reset = function() end },
    }, tag .. ": the planned turns"),
    H.call(function()
      if H.battleLoadStarted() and not allDone(members) and hurt() then
        H.log(string.format("[cursormem] f%d %s battle %d: a seat is below half its HP before the planned turns are "
          .. "done; the fight driver takes the battle, and the turns begin again in the next", H.frame, tag, battles))
      end
    end),
    H.call(function()
      -- whoever finished drops out of the plan
      for a = 0, 3 do
        local ch = seatChar(a)
        if plan[ch] and cur[a] and cur[a].turn > #plan[ch] then plan[ch] = nil end
      end
      H.setPad({})
    end),
    H.cond(function() return H.battleLoadStarted() end, { H.fightBattleByMenu(60000) }, {}),
    H.waitUntil(function() return not H.battleLoadStarted() and H.worldHasControl() end, 6000,
      tag .. ": back on the world map", 5),
  }, tag .. ": every planned turn played")
  return H.seqStep(list)
end

H.run({ maxFrames = 2000000 }, {
  H.bootCheckpoint("wor-colosseum-v1"),
  H.call(function()
    H.log(string.format("[cursormem] boot: Config $1D4D=$%02X $1D4E=$%02X", H.readByte(0x1D4D), H.readByte(0x1D4E)))
  end),
  configSet({
    { row = 0, dir = "right", ok = function() return (H.readByte(0x1D4D) & 0x08) ~= 0 end },   -- Wait
    { row = 6, dir = "right", ok = function() return (H.readByte(0x1D4E) & 0x40) ~= 0 end },   -- Memory
  }, "Config: Wait, Cursor Memory"),
  H.call(function()
    H.assertEq(H.readByte(0x1D4E) & 0x40, 0x40, "Config's Cursor reads Memory")
    H.assertEq(H.readByte(0x1D4D) & 0x08, 0x08, "Config's Battle Mode reads Wait")
  end),
  party("P1", { SABIN, CYAN, EDGAR, STRAGO },
    { [SABIN] = { CMD.BLITZ }, [CYAN] = { CMD.SWDTECH }, [EDGAR] = { CMD.TOOLS }, [STRAGO] = { CMD.LORE } }),
  party("P2", { GAU, MOG, CELES, LOCKE },
    { [GAU] = { CMD.RAGE }, [MOG] = { CMD.DANCE }, [CELES] = { CMD.RUNIC }, [LOCKE] = { CMD.STEAL } }),
  party("P3", { GOGO, SETZER, RELM, TERRA },
    { [GOGO] = { CMD.TOOLS, CMD.BLITZ, CMD.STEAL }, [SETZER] = { CMD.SLOT }, [RELM] = { CMD.PAINT },
      [TERRA] = { CMD.MAGIC } },
    gogoCommands({ { 1, CMD.TOOLS }, { 2, CMD.BLITZ }, { 3, CMD.STEAL } }, "GOGO's commands")),
  H.call(function()
    for _, n in ipairs(notes) do
      H.log(string.format("[cursormem] GOGO's crossing: %s's last entry, then %s: entry %d (last %s), scroll %d "
        .. "(top %d): %s", n.from, n.to, n.e, tostring(n.last), n.scroll, n.top, n.listed and "listed" or "NOT LISTED"))
    end
    H.log(string.format("[cursormem] checked: listed %d frames, scroll %d, end %d, memory %d reopen(s), boost %d, "
      .. "GOGO's crossings %d frames (%d wrong), short kit lists %d frames (%d wrong)", seen.listed, seen.scroll,
      seen.ends, seen.memory, seen.boost, seen.cross, bad.cross or 0, seen.short, bad.short or 0))
    for _, r in ipairs({ "scroll", "listed", "end", "memory", "boost" }) do
      H.assertEq(bad[r] or 0, 0, "RULE " .. r .. ": no violation")
    end
    H.assertEq(seen.memory >= 12, true, "RULE memory: every character's list reopened")
    H.assertEq(seen.boost >= 12, true, "RULE boost: a boost pressed with every reopened list")
    H.assertEq(seen.ends >= 12, true, "RULE end: Down pressed at every list's last entry")
    H.assertEq(seen.cross > 0, true, "GOGO's kits were opened on each other's cursors")
    if CROSS_FAULT then
      -- the fault this suite found (v0.65, build/attempts/wt/v065-systems/HANDOVER.md): the kit window's Tools and
      -- Blitz opens keep the shared cursor as another kit left it, past a shorter list's end.  Held to its
      -- reproduction so the fix is noticed: when it lands, set CROSS_FAULT false and the rule holds as the others do.
      H.assertEq((bad.cross or 0) > 0, true, "the known fault (CROSS_FAULT): a GOGO crossing still opens off his list "
        .. "(fixed? set CROSS_FAULT = false)")
      H.log("[cursormem] KNOWN FAULT reproduced: GOGO's Tools or Blitz list opened on another kit's cursor rests on "
        .. "an empty row, scrolled past its end")
    else
      H.assertEq(bad.cross or 0, 0, "RULE cross: no violation")
    end
    H.assertEq(seen.short > 0, true, "a kit list shorter than its window was opened (CYAN's SwdTech)")
    if SHORT_FAULT then
      -- the second fault (v0.65): in a Tools, Blitz or SwdTech list of fewer than four entries Down walks the cursor
      -- onto the window's empty rows (no clamp on the move: Ot6ToolsCursorStore clamps only the packed kits)
      H.assertEq((bad.short or 0) > 0, true, "the known fault (SHORT_FAULT): Down still walks a short kit list's "
        .. "cursor onto an empty row (fixed? set SHORT_FAULT = false)")
      H.log("[cursormem] KNOWN FAULT reproduced: Down in a Tools, Blitz or SwdTech list of fewer than four entries "
        .. "puts the cursor on an empty row")
    else
      H.assertEq(bad.short or 0, 0, "RULE short: no violation")
    end
    local hollow = {}
    for _, key in ipairs(needed) do if tested[key] == nil then hollow[#hollow + 1] = key end end
    H.log(string.format("[cursormem] RULE tested: %d of %d checks met on an entry past the first%s", #needed - #hollow,
      #needed, #hollow > 0 and "; never: " .. table.concat(hollow, "; ") or ""))
    -- (the eleven others' end and memory; GOGO's three ends, six crossings and one memory)
    H.assertEq(#needed, 32, "RULE tested: the checks the three parties owe")
    H.assertEq(table.concat(hollow, "; "), "", "RULE tested: every check was met on an entry past the first (never:)")
    H.log("[cursormem] PASS")
  end),
})
