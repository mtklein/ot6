-- ot6_field.lua -- the navigation half of the OT6 test library: the true
-- passability model ported from the engine, BFS pathfinding, and the
-- verified-step walkers (navTo / worldNavTo / advanceStory / route).
-- lib/compose.py inlines lib/ot6.lua and then this file into every
-- composed script, invoking this chunk with the core's module table as
-- its argument (the `local M = ...` below).

local M = ...
assert(type(M) == "table",
  "ot6_field.lua is inlined by lib/compose.py after lib/ot6.lua and " ..
  "receives the core module table; it cannot be loaded on its own")

-- navTo/worldNavTo/advanceStory reach here when a step draws a random
-- encounter without declaring how to handle it (opts.playBattles); it logs
-- once and the battle is then fought by blind A-taps.
M._killbitFired = false
function M.killbit(_slot)
  if not M._killbitFired then
    M.log("[killbit] a nav step drew a random encounter without opts.playBattles "
      .. "-- the kill-bit cheat is removed (#75), so it is fought by blind "
      .. 'A-taps; declare playBattles="tactical" (or "mustflee") on this step')
    M._killbitFired = true
  end
end

-- How long playBattles="flee" holds L+R before it accepts that this
-- formation is not going to release the party and fights the battle out
-- instead; 1800 frames is 30 seconds.  Navigators accept opts.fleeCap to
-- shorten the cap per route.
M.FLEE_CAP = 1800

-- True while the battle module's party table is live and it reads as a
-- lost fight (#166).  $1600 (the field's own character table, checked by
-- M.partyWiped) never reports a death that occurs inside a battle: it is
-- synced back from the battle module's own table only at teardown, and a
-- wipe tears down straight into the Game Over.
--
-- Which of the four battle slots seat a party member is the engine's own
-- reading: the actor table, $3ed8 + 2*slot (InitParty writes the actor
-- number there and $ff for an empty seat; the leave paths write $ff back),
-- AND the seat's "target present" bit, $3aa0 + 2*slot bit 0, which
-- InitParty sets only for an actor who is IN the party -- never a head
-- count of $1850.  The old scan counted every slot with a plausible max HP
-- and compared against $1850's count.  Measured (probe_wipe166.lua,
-- 2026-09-07; deleted in bd50a973, last version at 998278f3): a Veldt random from falls_done seats SABIN and CYAN in 0/1
-- and, in seat 2, actor 11 -- GAU, the formation's hidden character AI,
-- 394/394 HP, present bit clear, absent from the engine's alive mask
-- ($3a74=$03) -- so the real two-character wipe read [0/363 0/358 394/394
-- 0/0] (gau_joined's, the #163 audit) with the 394 counted as a survivor;
-- and the Narshe descent marks seven members in $1850 for a battle that
-- seats three, which the `want <= 4` clause turned into "never wiped".
--
-- Two readings of the same fact, either one is the verdict (M.wipeVerdict):
-- the present seats' HP words all 0, and LoseBattle's own flag, $3ebc bit 0
-- ("game over after battle ends", battle_main.asm LoseBattle; cleared by
-- InitBattle's `lda #$91 / trb $3ebc`), which CheckBattleEnd sets the
-- moment its alive mask $3a74 reads 0 -- up to a couple of hundred frames
-- after the last HP word does (UpdateDead runs at action resolution;
-- measured +212 on KEFKA), and also for a party that is all petrified or
-- zombied, which no HP scan can see.  The table's shape (actor bytes $ff or
-- 0..15, a plausible max HP behind every present seat) is what says the
-- battle module owns these bytes; other modules write over them.
function M.partyWipedInBattle()
  local rows = {}
  for e = 0, 3 do
    rows[e + 1] = { actor = M.readByte(0x3ed8 + e * 2),
                    present = (M.readByte(0x3aa0 + e * 2) & 1) == 1,
                    hp = M.readWord(0x3bf4 + e * 2),
                    maxhp = M.readWord(0x3c1c + e * 2) }
  end
  return M.wipeVerdict(rows, M.readByte(0x3ebc))
end

function M.partyWiped()
  if M.partyWipedInBattle() then return true end
  local any = false
  for _, c in ipairs(M.partyMembers()) do
    any = true
    if M.charHp(c) > 0 then return false end
  end
  return any
end

-- The canary returns true once a wipe has held for 300 frames.  It normally
-- also raises, since a wipe is the end of the run.  `soft` hands the verdict
-- back to the caller instead, for a retry sweep that reloads and retries on
-- a loss rather than treating it as a failed run.
local function wipeCanary(tag, soft)
  local n, said = 0, false
  return function()
    -- a Colosseum battle's loss ($3A97 set) is a lost wager, not a wipe (the
    -- run canary's reading, lib/ot6.lua)
    local colosseum = M.battleLoadStarted() and M.readByte(0x3A97) ~= 0
    n = (M.partyWiped() and not colosseum) and n + 1 or 0
    if n < 300 then return false end
    -- in battle with LoseBattle's bit ($3ebc bit 0) clear, a queued Life 3
    -- revive can still land (the run's canary waits 1800 frames there:
    -- lib/ot6.lua WIPE_FRAMES_UNLOST, MagiMaster's Ultima as he dies)
    if n < 1800 and M.battleLoadStarted() and (M.readByte(0x3ebc) & 0x01) == 0 then return false end
    if not soft then
      error(string.format("%s: THE PARTY IS WIPED -- every member of the " ..
        "party has read 0 hp for 300 consecutive frames.  This is a lost " ..
        "fight, not a stuck navigator; the frames after a wipe are the " ..
        "Game Over screen and whatever the drive presses into it.", tag), 0)
    end
    if not said then
      said = true
      M.log(string.format("%s: the party is wiped (0 hp for 300 frames); " ..
        "ending this ride so the caller's sweep can retry", tag))
    end
    return true
  end
end

-- The corridor flee policy, one driver per navigator call.  L+R is the
-- engine's own run mechanic; at the cap the battle is fought out by the
-- tactical driver instead.  Before the cap, $b1 bit 1 is the engine's own
-- can't-run flag; while it is held, holding L+R is free damage with no
-- roll behind it, so the fight is handed to the tactical driver early
-- instead.  The periodic log line reports the engine's own run machinery:
--   $2f45  characters-are-running (set while L+R is held and unblocked)
--   $3a3b  run difficulty: 2 per live monster, 6 for a harder-to-run one
--   $3d70  per-character run counter, +rand(run factor)+1 per check; the
--          character escapes once it reaches the difficulty
--   $b1    bit 1 can't-run, bit 2 the smoke-bomb can't-run, bit 5 back
--          attack/pincer, bit 0 the counterattack flag (flickers on)
--   $2f4b  bit 0 the formation's own "no running with L+R"
--   $7EE9EF / $7E629A  battle time stopped / menus force-closed, either of
--          which suppresses $2f45 outright
--
-- Which $b1 bit (#150, read from battle_main.asm and then measured):
-- bit 1 ($02) is the gate the ESCAPE COMMAND itself tests -- Cmd_2a
-- `lda $b1 / bit #$02 / bne` queues battle message $09 "can't run
-- away!!", and GlobalCounter_05 fires that command the moment L+R is
-- seen while the bit is up.  It is set by UpdateMonsterGfxBuf for a
-- pincer with monsters alive on both sides (`lda #$02 / tsb $b1`), for a
-- present monster whose monster_prop +19 bit 3 says no running (`lda
-- #$06 / tsb $b1`, so bit 2 comes up with it), and while enemy
-- characters are alive ($3a42).  Bit 2 ($04) is read only by the smoke
-- bomb (AttackerEffect_4b).  "Harder to run" is not a $b1 bit at all: it
-- is monster_prop +19 bit 0, which adds 6 instead of 2 to $3a3b.  So the
-- 15609 comment "clear can't run flag and harder to run flag" for #$06
-- does not mean bit 1 is the soft one, and CANT_RUN stays $02.
-- Measured (probe_flee_world.lua, deleted in bd50a973, last version at
-- e1118e01; camp_escaped, two world-map randoms):
-- $b1 read 00, L+R was held from battle frame 3, $2f45 went 1, $3a38
-- flagged "a character just ran away" at frames 243 and 371, and both
-- fights ended with the party gone and the monsters alive.  On the FC
-- escape map 393 the one formation is Naughty ($169, +19 = $8D: bit 3
-- no-run AND bit 0 harder-to-run), so $b1 reads $06 from frame 3 and the
-- helper's refusal there was the engine's own answer, not a wrong bit;
-- Vargas ($3c88 = $DD) refuses the same way (probe_flee_boss.lua, deleted
-- in bd50a973, last version at e1118e01).
-- The formation flag $2f4b bit 0 is a refusal as well: btlgfx escape_set
-- never raises $2f45 while it is up, so holding L+R there is the cap's
-- worth of free damage (asm-derived; no fixture on the route carries it).
local CANT_RUN = 0x02           -- $b1 bit 1
local NO_LR_RUN = 0x01          -- $2f4b bit 0
local REFUSAL_FRAMES = 60       -- consecutive frames of it before believing it

local function newFlee(opts, tactical)
  local cap = opts.fleeCap or M.FLEE_CAP
  local refusedN, said = 0, false
  -- battN is the caller's per-battle counter and it is 3 on the first frame
  -- that reaches here, so that value is the new-battle edge.
  return function(battN)
    if battN <= 3 then refusedN, said = 0, false end
    -- a battle won under the hold (the last monster fell to an action queued before the run began): the spoils'
    -- text waits for A, and L+R held over it sits there until the watchdog (v0.55 RC, gen_wor_kt_doom running from
    -- the Scullion once a member fell: "flee: held 2403 of 3600 frames" over "Got 18000 Exp. point(s)", then
    -- "battle-won-never-ended", build/attempts/wt/v055-rc/fix/replay/gate-replay5.log).  The driver presses it on.
    if battN > 3 then
      local ids, hp = M.monsterIds(), 0
      for i = 1, 6 do
        if ids[i] ~= 0xFFFF or (M.readByte(0x3AA8 + (i - 1) * 2) & 1) == 1 then hp = hp + M.readWord(0x3BFC + (i - 1) * 2) end
      end
      if hp == 0 then tactical.frame(); return end
    end
    local refused = (M.readByte(0x00b1) & CANT_RUN) ~= 0
                 or (M.readByte(0x2f4b) & NO_LR_RUN) ~= 0
    refusedN = refused and refusedN + 1 or 0
    if battN % 600 == 3 then
      M.log(string.format(
        "flee: held %d of %d frames -- running=%d difficulty=%d " ..
        "counters=%d,%d,%d,%d $b1=%02X $2f4b=%02X timeStopped=%d menusShut=%d",
        battN, cap, M.readByte(0x2f45), M.readByte(0x3a3b),
        M.readByte(0x3d70), M.readByte(0x3d72), M.readByte(0x3d74),
        M.readByte(0x3d76), M.readByte(0x00b1), M.readByte(0x2f4b),
        M.readByte(0x7EE9EF), M.readByte(0x7E629A)))
    end
    if refusedN >= REFUSAL_FRAMES then
      if not said then
        said = true
        M.log(string.format("flee: this formation refuses the run ($b1=%02X " ..
          "$2f4b=%02X held %d frames -- $b1 bit 1 is the escape command's " ..
          "own can't-run gate: a pincer, enemy characters, or a monster " ..
          "nobody runs from; $2f4b bit 0 the formation's no-L+R flag) after " ..
          "%d frames; fighting it out instead of standing still for the cap",
          M.readByte(0x00b1), M.readByte(0x2f4b), refusedN, battN))
      end
      tactical.frame()
      return
    end
    if battN <= cap then
      M.setPad({ l = true, r = true })
      return
    end
    if battN == cap + 1 then
      M.log(string.format("flee: no release after %d frames; " ..
        "fighting this formation out", cap))
    end
    tactical.frame()
  end
end


-- Field navigation, so routes are coordinate-aware instead of blind
-- timed holds (which desync on any map).  Movement is grid-oriented, one
-- tile per step: up=-Y down=+Y left=-X right=+X, plus the four diagonals
-- a left/right press produces on a diagonal-movement tile (every Figaro
-- staircase).  Passability is computed from RAM by porting both of the
-- engine's movement branches (the "true passability model" below), so
-- routes are found by BFS rather than discovered by playing.

-- ----------------------------------------------- true passability model --
-- Port of the engine's own step check (UpdatePlayerMovement), which takes
-- one of two branches.  Tile id at (x,y) is the BG1 tilemap byte at
-- $7f0000[y*256+x]; its properties are p1 = $7e7600[id] (the party's own
-- tile prop, kept in $b8) and p2 = $7e7700[id] (directional exits, $b9).
--
-- Cardinal branch: a step toward dir is allowed iff p2(cur) has the
-- direction's exit bit, p1(dst)&7 ~= 7 (not a counter/wall tile), the
-- bridge/z-level rules pass (party z-level is $b2's low bits, bit0 upper /
-- bit1 lower), and no object occupies dst ($7e2000[dst] bit7 set means
-- free).
--
-- Diagonal branch: on a tile with p1 bit6 or bit7 set (and not a bridge
-- tile the party is on the lower z-level of), a left/right press moves the
-- party diagonally instead of cardinally, one tile in each axis.  bit7
-- ("\" tiles) sends right to down-right and left to up-left; bit6 ("/"
-- tiles) sends right to up-right and left to down-left; bit7 wins if both
-- are set.  The destination tile must carry the same diagonal bit and must
-- not be exactly $f7; nothing else is checked (no exit bits, no z-level
-- rule, no object map).  Up/down presses never take this branch, nor does
-- a left/right press whose diagonal destination fails -- those fall
-- through to the cardinal path.  So on a diagonal tile the diagonal is
-- tried first, and stepAllowed says "no" to a cardinal left/right that the
-- engine would turn into a diagonal instead.
--
-- The four cardinal names double as press names; the four diagonal names
-- are moves the model plans and verifies but never presses directly.
-- DIRS/DIRIDX stay cardinal: the world map has no diagonal branch, so only
-- the field walks diagonals.
local DIRS   = { "up", "right", "down", "left" }
local DIRIDX = { up = 0, right = 1, down = 2, left = 3 }
local DIRBIT = { up = 0x08, right = 0x01, down = 0x04, left = 0x02 }
local DELTA  = { up = { 0, -1 }, right = { 1, 0 },
                 down = { 0, 1 }, left = { -1, 0 },
                 upright = { 1, -1 }, downright = { 1, 1 },
                 downleft = { -1, 1 }, upleft = { -1, -1 } }
-- the field's move set: the four presses plus the four diagonals they can
-- turn into.  PRESS is the button a move is executed with.
local MOVES  = { "up", "right", "down", "left",
                 "upright", "downright", "downleft", "upleft" }
local MOVEIDX = { up = 0, right = 1, down = 2, left = 3,
                  upright = 4, downright = 5, downleft = 6, upleft = 7 }
local PRESS  = { up = "up", right = "right", down = "down", left = "left",
                 upright = "right", downright = "right",
                 downleft = "left", upleft = "left" }

-- BG1 tilemap byte for a tile.  The tilemap's row stride is 256
-- ($7f0000 + row*256 + col), but the coordinates wrap at the map's own
-- size masks $86/$87, not at 256; those masks are never zero, so no
-- guard is needed.
function M.maptile(x, y)
  local xm, ym = M.readByte(0x0086), M.readByte(0x0087)
  return M.readByte(0x7F0000 + (y & ym) * 256 + (x & xm))
end

-- The diagonal move a `press` produces standing on the tile whose prop byte
-- is `c` at party z-level `z`, or nil if this press moves cardinally here.
-- Transcribed from player.asm:368-429 (see the branch table above).
local function diagStep(x, y, c, press, z)
  if press ~= "left" and press ~= "right" then return nil end  -- :380/:405
  if (c & 0xC0) == 0 then return nil end                       -- :374-376
  if (c & 0x04) ~= 0 and z == 0x02 then return nil end         -- :368-373
  local bit = (c & 0x80) ~= 0 and 0x80 or 0x40                 -- :385/:410
  local mv
  if bit == 0x80 then mv = press == "right" and "downright" or "upleft"
  else                mv = press == "right" and "upright"   or "downleft" end
  local d = DELTA[mv]
  local t = M.readByte(0x7E7600 + M.maptile(x + d[1], y + d[2]))
  if t == 0xF7 or (t & bit) == 0 then return nil end           -- :389-:428
  return mv
end

-- the step check, parameterized on the party z-level so the pathfinder can
-- track z along a hypothetical path instead of assuming it constant
-- bodies: false leaves out the object-map test (M.wallFirstStep's planner,
-- which waits walkers out rather than routing around them)
local function stepAllowed(x, y, move, z, bodies)
  local c = M.readByte(0x7E7600 + M.maptile(x, y))     -- p1(cur)
  local press = PRESS[move]
  local diag = diagStep(x, y, c, press, z)
  if move ~= press then return move == diag end  -- asked about a diagonal
  if diag then return false end     -- this press moves diagonally, not here
  local d = DELTA[move]
  local nx, ny = x + d[1], y + d[2]
  local e = M.readByte(0x7E7700 + M.maptile(x, y))     -- p2(cur), exit bits
  local t = M.readByte(0x7E7600 + M.maptile(nx, ny))   -- p1(dst)
  if (e & 0x0F & DIRBIT[move]) == 0 then return false end -- no exit that way
  if (t & 0x07) == 0x07 then return false end            -- counter/wall
  if (c & 0x04) ~= 0 then                 -- cur is a bridge tile:
    if (z & 0x01) ~= 0 then               --   party upper: dst must not be
      if (t & 0x02) ~= 0 then return false end          -- lower-only
    else                                  --   party lower: dst must not be
      if (t & 0x01) ~= 0 then return false end          -- upper-only
    end
  elseif (t & 0x03) == 0x03 then          -- dst walkable on both z-levels
    -- always allowed
  elseif (c & 0x03) == 0x03 then          -- cur on both: any dst EXCEPT a
    if (t & 0x04) ~= 0 then return false end            -- bridge tile
  elseif (((c & 0x03) ~ 0x03) & (t & 0x03)) ~= 0 then
    return false                          -- z-levels incompatible
  end
  if bodies ~= false and (M.readByte(0x7E2000 + (ny & 0xFF) * 256 + (nx & 0xFF)) & 0x80) == 0 then
    return false                          -- an NPC/object stands there
  end
  return true
end

-- whether the party can make `move` from tile (x,y) at the live z-level.
-- `move` is any of MOVES: the four presses, or one of the four diagonals
-- (true only where the engine would turn that press into that diagonal).
function M.canStep(x, y, move)
  return stepAllowed(x, y, move, M.readByte(0x00b2) & 0x03)
end

-- the button that executes `move` (diagonals are pressed left/right)
function M.movePress(move) return PRESS[move] end

-- party z-level after stepping off (x,y): kept on a bridge/both tile,
-- otherwise taken from the tile being left (player.asm @4eef, :1196-1201).
-- The diagonal branch spells the same rule out longhand, keeping z if the
-- tile is a bridge ($04) or is both-z-levels ($03) and otherwise taking
-- $b8&3 (player.asm:432-439), so one function serves both branches.
local function zAfter(x, y, z)
  local c = M.readByte(0x7E7600 + M.maptile(x, y))
  if (c & 0x07) >= 0x03 then return z end
  return c & 0x03
end

local function edgeKey(x, y, move)
  return ((y & 0xFF) * 256 + (x & 0xFF)) * 8 + MOVEIDX[move]
end

-- BFS a path from the party's current tile to (tx,ty) over stepAllowed
-- edges, tracking the z-level a walker would carry along each candidate
-- path (nodes are (x,y,z) triples).  `blockedEdges` (optional, keys from
-- edgeKey) prunes edges the executor has proven wrong empirically.
-- `avoid` (optional) is a set of tile keys ((y<<8)|x) BFS must never route
-- through, for tiles that are walkable but must not be stepped on (a
-- one-way entrance row inside an otherwise ordinary region).  The target
-- tile itself is exempt, so a route can still aim at an avoided tile
-- deliberately.
-- Returns a list of MOVES names (four cardinals plus the four diagonals a
-- press turns into on a diagonal tile), or nil (unreachable / >4096 nodes).
function M.bfsPath(tx, ty, blockedEdges, avoid, zStart)
  blockedEdges = blockedEdges or {}
  avoid = avoid or {}
  local sx, sy = M.fieldX(), M.fieldY()
  local sz = zStart or (M.readByte(0x00b2) & 0x03)
  local function nkey(x, y, z) return (z << 16) | ((y & 0xFF) << 8) | (x & 0xFF) end
  local seen = { [nkey(sx, sy, sz)] = true }
  local q, qi = { { sx, sy, sz } }, 1
  local parent = {}                       -- nkey -> { parentNkey, dir }
  while qi <= #q do
    local x, y, z = q[qi][1], q[qi][2], q[qi][3]
    qi = qi + 1
    if x == tx and y == ty then           -- collect dirs back to the start
      local dirs, k = {}, nkey(x, y, z)
      while parent[k] do
        table.insert(dirs, 1, parent[k][2])
        k = parent[k][1]
      end
      return dirs
    end
    if qi > 4096 then return nil end      -- radius cap: give up, do not hang
    local zn = zAfter(x, y, z)
    for _, dir in ipairs(MOVES) do
      if not blockedEdges[edgeKey(x, y, dir)] and stepAllowed(x, y, dir, z) then
        local d = DELTA[dir]
        local nx, ny = x + d[1], y + d[2]
        local k = nkey(nx, ny, zn)
        if avoid[((ny & 0xFF) << 8) | (nx & 0xFF)]
           and not (nx == tx and ny == ty) then
          k = nil                          -- routed through a forbidden tile
        end
        if k and not seen[k] then
          seen[k] = true
          parent[k] = { nkey(x, y, z), dir }
          q[#q + 1] = { nx, ny, zn }
        end
      end
    end
  end
  return nil
end

-- ---- Zozo's climb as drives (#502) ------------------------------------
-- gen_zozo4_dadaluma's door-walled step model, its stair conveyor, its
-- per-tile walks and its jump rows, taking their tile tables as arguments:
-- the World of Ruin's north rooms (gen_wor_zozo_north, wor-coverage.md
-- section 11.9) walk the World of Balance's climb.  The library's planner
-- misreads these maps (z-loop beams it mispredicts, a one-wide stair whose
-- seven walkers never stand still), so the walks are tables of moves, each
-- gated by M.canStep, so a body in the way is waited out.  Changes from the
-- World of Balance's copy: no in-leg savestate reload (a failed walk fails
-- with its frame; the retry is the runner's, from the boot), and a field
-- dialog on a walk that should meet none is a failure, not an A press (the
-- crane's "Use the crane to go down?" defaults to Yes).

function M.tileKey(x, y) return y * 256 + x end

-- A M.tableWalk moves table from a path of tiles, "x,y x,y ..." as
-- tools/route_data.py field-path prints it (its BFS carries the z-level
-- along the path, and on Zozo's roofs it gives gen_zozo4_dadaluma's
-- measured tables): the move from each tile to the next.  A tile the path
-- crosses twice (a z-loop's crossing) lists its later move first, so the
-- live z picks the pass: the later move is not allowed on the earlier pass,
-- or the path would be shorter.
function M.movesAlong(path)
  local NAME = { ["0,-1"] = "up", ["1,0"] = "right", ["0,1"] = "down", ["-1,0"] = "left", ["1,-1"] = "upright",
    ["1,1"] = "downright", ["-1,1"] = "downleft", ["-1,-1"] = "upleft" }
  local tiles = {}
  for x, y in path:gmatch("(%d+),(%d+)") do tiles[#tiles + 1] = { tonumber(x), tonumber(y) } end
  local t = {}
  for i = 1, #tiles - 1 do
    local a, b = tiles[i], tiles[i + 1]
    local mv = NAME[(b[1] - a[1]) .. "," .. (b[2] - a[2])]
    assert(mv, string.format("M.movesAlong: (%d,%d) -> (%d,%d) is not one step", a[1], a[2], b[1], b[2]))
    local k = M.tileKey(a[1], a[2])
    t[k] = t[k] or {}
    table.insert(t[k], 1, mv)
  end
  return t
end

-- The first move of the shortest path from (sx, sy) to (tx, ty) over every
-- z, `walls` (a set of M.tileKey: the map's doors) walls but the target, and
-- the object map left out (the stair's walkers are waited out, not routed
-- around).  nil when there is none.
function M.wallFirstStep(sx, sy, tx, ty, walls)
  local xm, ym = M.readByte(0x0086), M.readByte(0x0087)
  local function nkey(x, y, z) return (z << 16) | (y << 8) | x end
  local seen, q, qi = {}, {}, 1
  for z = 0, 3 do
    seen[nkey(sx, sy, z)] = true
    q[#q + 1] = { sx, sy, z, nil }
  end
  while qi <= #q do
    local x, y, z, f = q[qi][1], q[qi][2], q[qi][3], q[qi][4]
    qi = qi + 1
    if x == tx and y == ty then return f end
    local zn = zAfter(x, y, z)
    for _, mv in ipairs(MOVES) do
      local d = DELTA[mv]
      local nx, ny = x + d[1], y + d[2]
      if nx >= 0 and ny >= 0 and nx <= xm and ny <= ym
         and (not walls[M.tileKey(nx, ny)] or (nx == tx and ny == ty)) then
        local k = nkey(nx, ny, zn)
        if not seen[k] and stepAllowed(x, y, mv, z, false) then
          seen[k] = true
          q[#q + 1] = { nx, ny, zn, f or mv }
        end
      end
    end
  end
  return nil
end

-- the per-frame battle hand of the drives below: true on a frame a random
-- battle holds (fought by the route's tactical driver, `fight`'s table on
-- top), false when the drive may walk
function M.climbFights(tag, fight)
  local drv = M.fightDriverFor(tag, { tactical = true, boost = true, items = true, healPercent = 55 }, fight)
  local bn = 0
  return function()
    bn = M.battleLoadStarted() and bn + 1 or 0
    if bn >= 3 then drv.frame(); return true end
    if bn > 0 then M.setPad({}); return true end
    drv.idle()
    return false
  end
end

local function climbSettled()
  return M.hasControl() and M.tileAligned() and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
    and not M.dialogWaiting() and not M.battleLoadStarted()
end

-- Step: field care once the party has stood settled for 90 frames, outside
-- any menu screen; skipped (and logged) when it never settles within 6,000
-- frames: a care menu opened on a z-loop beam or in a scene hangs
-- (gen_zozo4_dadaluma's climbCare).
function M.settledCare(what, threshold)
  local MENU_SCREENS = { [0x05] = true, [0x06] = true, [0x08] = true, [0x0A] = true, [0x17] = true, [0x18] = true,
    [0x19] = true, [0x1A] = true, [0x3B] = true, [0x3D] = true, [0x64] = true, [0x70] = true }
  local function ready() return climbSettled() and not MENU_SCREENS[M.readByte(0x26)] end
  local calm, waited = 0, 0
  return M.withReset(M.seqStep({
    M.driveUntil(function()
      waited = waited + 1
      calm = ready() and calm + 1 or 0
      return calm >= 90 or waited >= 6000
    end, 8000, { M.call(function() M.setPad({}) end) }, "settled before the care: " .. what),
    M.cond(ready, { M.fieldCare({ tag = what, threshold = threshold or 0.9 }) }, {
      M.logStep(function()
        return string.format("[care %s] skipped: not settled at (%d,%d) on map %d ($26=%02X)", what, M.fieldX(),
          M.fieldY(), M.mapId() & 0x1FF, M.readByte(0x26))
      end),
    }),
  }), function() calm, waited = 0, 0 end)
end

-- the shared frame of the walks below: a battle fought, a dialog (tapped,
-- or with spec.noDialog a failure naming it), no control (released, or with
-- spec.ride A tapped through the scene: the west room's beam hangs under a
-- direction press), unaligned (released, or with spec.hold the press kept);
-- else nil, and the walk presses.  Returns true when the frame is taken.
local function climbFrame(spec, st)
  if st.fights() then st.fought = true; return true end
  if spec.quietShaft and M.battleLoadStarted() then
    error(string.format("%s: a random battle opened in a shaft that rolls none, at (%d,%d)", spec.what, M.fieldX(),
      M.fieldY()), 0)
  end
  if M.dialogWaiting() then
    if spec.noDialog then
      error(string.format("%s: a field dialog opened at (%d,%d) on map %d, on a walk that meets none (the crane's "
        .. "prompt, 221 (35,41), _ca963d: its default is Yes)", spec.what, M.fieldX(), M.fieldY(), M.mapId() & 0x1FF), 0)
    end
    M.setPad(st.hb % 8 < 4 and { "a" } or {})
    return true
  end
  if not M.hasControl() or (spec.ride and M.eventRunning()) then
    M.setPad(spec.ride and st.hb % 8 < 4 and { "a" } or {})
    return true
  end
  if not M.tileAligned() then
    if not spec.hold then M.setPad({}) end
    return true
  end
  return false
end

-- Step: walk a table of moves.  spec: what; moves (M.tileKey -> a move or a
-- list of moves, the first M.canStep allows taken), or dir (function(x, y)
-- -> such a list: the stair's route as a function of the tile); done (pred);
-- maxFrames; fight; afterBattle (end after one battle once settled, for the
-- caller's care); ride, noDialog, quietShaft, hold (climbFrame's); hang
-- (frames frozen with no control before failing, a shaft's own watchdog).
function M.tableWalk(spec)
  local st = {}
  local function init()
    st.hb, st.fought, st.frozen, st.lx, st.ly = 0, false, 0, -1, -1
    st.fights = M.climbFights(spec.what, spec.fight)
  end
  init()
  return M.withReset(M.seqStep({
    M.driveUntil(function()
      if spec.done() then return true end
      return spec.afterBattle and st.fought and climbSettled()
    end, spec.maxFrames or 24000, {
      M.call(function()
        st.hb = st.hb + 1
        local x, y = M.fieldX(), M.fieldY()
        if st.hb % 600 == 0 then
          M.log(string.format("[climb] %s: f+%d at (%d,%d) z%d map %d ctl=%s", spec.what, st.hb, x, y,
            M.readByte(0x00b2) & 3, M.mapId() & 0x1FF, tostring(M.hasControl())))
        end
        if spec.hang then
          local frozen = x == st.lx and y == st.ly and not M.hasControl() and not M.dialogWaiting()
            and not M.battleLoadStarted()
          st.frozen = frozen and st.frozen + 1 or 0
          if st.frozen >= spec.hang then
            error(string.format("%s: frozen %d frames with no control at (%d,%d) z%d", spec.what, spec.hang, x, y,
              M.readByte(0x00b2) & 3), 0)
          end
        end
        st.lx, st.ly = x, y
        if climbFrame(spec, st) then return end
        local e = spec.dir and spec.dir(x, y) or spec.moves[M.tileKey(x, y)]
        if type(e) == "string" then e = { e } end
        for _, mv in ipairs(e or {}) do
          if M.canStep(x, y, mv) then
            M.setPad({ [PRESS[mv]] = true })
            return
          end
        end
        M.setPad({})
      end),
    }, spec.what),
    M.call(function() M.setPad({}) end),
  }), init)
end

-- Step: a walk in legs with a care stop between them (M.settledCare): each
-- leg ends at done or after one battle (spec.afterBattle), up to spec.legs
-- legs (default 6), and the walk fails when done does not hold after them.
-- spec is M.tableWalk's (or M.followPath's with spec.target).
function M.walkWithCare(spec)
  local legs = {}
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.afterBattle = true
  local n = spec.legs or 6
  for i = 1, n do
    legs[#legs + 1] = M.cond(function() return not spec.done() end, {
      spec.target and M.followPath(spec.target[1], spec.target[2], s) or M.tableWalk(s),
      M.settledCare(string.format("%s, after leg %d", spec.what, i), spec.careThreshold),
    }, {})
  end
  legs[#legs + 1] = M.call(function()
    M.assertEq(spec.done() and true or false, true, string.format("%s: done within %d legs (one battle each)",
      spec.what, n))
  end)
  return M.seqStep(legs)
end

-- Step: walk to (tx, ty), or onto a door until the map reads spec.arriveMap,
-- re-planning M.wallFirstStep each aligned frame with spec.walls (a list of
-- { x, y }: the map's doors) as walls; each move is pressed only when
-- M.canStep allows it at the live z with bodies counted (dadaluma's
-- followPath pressed outright), so a body on the next tile releases the
-- press until it moves.  spec: what, walls, arriveMap, done, maxFrames,
-- fight, afterBattle.
function M.followPath(tx, ty, spec)
  local walls = {}
  for _, w in ipairs(spec.walls or {}) do walls[M.tileKey(w[1], w[2])] = true end
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.what = spec.what or string.format("followPath (%d,%d)", tx, ty)
  s.done = spec.done or function()
    if spec.arriveMap then return (M.mapId() & 0x1FF) == spec.arriveMap end
    return M.fieldX() == tx and M.fieldY() == ty and M.tileAligned()
  end
  s.dir = function(x, y)
    local mv = M.wallFirstStep(x, y, tx, ty, walls)
    return mv and { mv } or {}
  end
  return M.tableWalk(s)
end

-- Step: hold `spec.dir` across a jump row (221's building jumps, _ca95c6
-- and its kin: each fires under a held press facing across its gap, and a
-- held direction chains the row); done when spec.there() holds aligned for
-- 20 frames.  spec: what, dir, there, maxFrames, fight.
function M.jumpRow(spec)
  local st = {}
  local calm = 0
  local function init()
    st.hb, calm = 0, 0
    st.fights = M.climbFights(spec.what, spec.fight)
  end
  init()
  return M.withReset(M.seqStep({
    M.driveUntil(function()
      calm = (spec.there() and M.tileAligned() and not M.battleLoadStarted()) and calm + 1 or 0
      return calm >= 20
    end, spec.maxFrames or 9000, {
      M.call(function()
        st.hb = st.hb + 1
        if st.fights() then return end
        if M.eventRunning() or not M.hasControl() then M.setPad({}); return end
        M.setPad({ [spec.dir] = true })
      end),
    }, spec.what),
    M.call(function() M.setPad({}) end),
  }), init)
end

-- Every tile reachable on the live map from (sx, sy) at z-level sz (default
-- the party's tile and z), over stepAllowed edges plus `links`: a list of
-- { x, y, move, tx, ty [, cond] } tile events that carry the party (a
-- stepped-on trigger whose script moves it: the Phoenix Cave's rock jumps),
-- taken when (x, y) is entered by `move` and landing on (tx, ty), while
-- cond() (the switch the script tests, read live) holds.  For a split
-- dungeon's planning: which plates, doors and chests a party can reach
-- from where it stands, the other party's objects counted as walls.
-- Returns a set keyed (y << 8) | x.
-- With (tx, ty) given, returns instead the route there as legs: { walk =
-- {x, y} } to walk with navTo, and { link = {x, y, move, tx, ty} } to take
-- by stepping onto the event tile; nil when there is none.
function M.bfsReach(sx, sy, sz, links, tx, ty, avoid)
  sx, sy = sx or M.fieldX(), sy or M.fieldY()
  sz = sz or (M.readByte(0x00b2) & 0x03)
  local jump = {}
  for _, l in ipairs(links or {}) do
    jump[((l[2] & 0xFF) << 8 | (l[1] & 0xFF)) * 8 + MOVEIDX[l[3]]] = l
  end
  local av = {}
  for _, t in ipairs(avoid or {}) do av[((t[2] & 0xFF) << 8) | (t[1] & 0xFF)] = true end
  local function nkey(x, y, z) return (z << 16) | ((y & 0xFF) << 8) | (x & 0xFF) end
  local seen, out = { [nkey(sx, sy, sz)] = true }, { [((sy & 0xFF) << 8) | (sx & 0xFF)] = true }
  local parent = {}
  local q, qi = { { sx, sy, sz } }, 1
  while qi <= #q and qi <= 20000 do
    local x, y, z = q[qi][1], q[qi][2], q[qi][3]
    qi = qi + 1
    if tx and x == tx and y == ty then
      -- the edges from the start, then legs: a walk up to the tile each
      -- link is taken from, the link, and a last walk to the target
      local edges, k = {}, nkey(x, y, z)
      while parent[k] do
        table.insert(edges, 1, parent[k])
        k = parent[k].from
      end
      local legs, cx, cy = {}, sx, sy
      for _, e in ipairs(edges) do
        if e.link then
          local fx, fy = e.from & 0xFF, (e.from >> 8) & 0xFF
          if not (fx == cx and fy == cy) then legs[#legs + 1] = { walk = { fx, fy } } end
          legs[#legs + 1] = { link = e.link, from = { fx, fy } }
          cx, cy = e.link[4], e.link[5]
        end
      end
      if not (cx == x and cy == y) then legs[#legs + 1] = { walk = { x, y } } end
      return legs
    end
    local zn = zAfter(x, y, z)
    local function visit(nx, ny, link)
      local k = nkey(nx, ny, zn)
      if not seen[k] and not (av[(ny << 8) | nx] and not (nx == tx and ny == ty)) then
        seen[k] = true
        parent[k] = { from = nkey(x, y, z), link = link }
        out[(ny << 8) | nx] = true
        q[#q + 1] = { nx, ny, zn }
      end
    end
    -- standing on a link's tile, its press carries the party (the script
    -- re-runs under it every few frames and reads the facing)
    for _, dir in ipairs({ "up", "right", "down", "left" }) do
      local j = jump[((y << 8) | x) * 8 + MOVEIDX[dir]]
      if j and (j[6] == nil or j[6]()) then visit(j[4], j[5], j) end
    end
    for _, dir in ipairs(MOVES) do
      if stepAllowed(x, y, dir, z) then
        local d = DELTA[dir]
        local nx, ny = (x + d[1]) & 0xFF, (y + d[2]) & 0xFF
        local j = jump[((ny << 8) | nx) * 8 + MOVEIDX[dir]]
        local link = nil
        -- entered moving its way, the link's tile carries the party on
        if j and (PRESS[dir] == dir) and (j[6] == nil or j[6]()) then
          link = j
          nx, ny = j[4], j[5]
        end
        visit(nx, ny, link)
      end
    end
  end
  if tx then return nil end
  return out
end

-- The exit tiles of map m (default the live map): its short entrances and
-- every tile of its long ones (ShortEntrancePtrs / LongEntrancePtrs, the
-- reading of route_data.py `map`), as a list of { x, y } for an avoid list.
-- The floor's BFS walks onto them like any tile, and stepping on one leaves
-- the map.
function M.exitTiles(m)
  m = m or (M.mapId() & 0x1FF)
  local out = {}
  for _, t in ipairs({ { M.sym("ShortEntrancePtrs"), 6, false }, { M.sym("LongEntrancePtrs"), 7, true } }) do
    local base = t[1] & 0x3FFFFF
    local function w(o) return M.readRomByte(base + o) | (M.readRomByte(base + o + 1) << 8) end
    for o = w(m * 2), w(m * 2 + 2) - 1, t[2] do
      local x, y = M.readRomByte(base + o), M.readRomByte(base + o + 1)
      local len = t[3] and (M.readRomByte(base + o + 2) & 0x7F) or 0
      local vert = t[3] and (M.readRomByte(base + o + 2) & 0x80) ~= 0
      for i = 0, len do out[#out + 1] = { vert and x or x + i, vert and y + i or y } end
    end
  end
  return out
end

-- Step: walk to (tx, ty) over the map's tile-event links as well as its
-- floor (M.bfsReach's legs, planned where the party stands when the step
-- starts): each walk leg is a navTo (opts reach it: fight, playBattles,
-- avoid...), each link a held press onto its tile until the event has set
-- the party down on the link's landing with control.
function M.navLinks(tx, ty, links, opts)
  opts = opts or {}
  local what = opts.what or string.format("to (%d,%d) by the links", tx, ty)
  local tries = 0
  local build
  build = function()
    local legs = nil
    for _, z in ipairs({ false, 1, 2, 0, 3 }) do
      legs = M.bfsReach(nil, nil, z or nil, links, tx, ty, opts.avoid)
      if legs then break end
    end
    if not legs then
      -- a wandering NPC can stand in the only corridor for a while (navTo's
      -- own patience): idle 45 frames and plan again, opts.noPathRetries times
      tries = tries + 1
      if tries > (opts.noPathRetries or 20) then
        error(string.format("navLinks: no route (%d,%d)->(%d,%d) over the floor and %d link(s) [%d retries]",
          M.fieldX(), M.fieldY(), tx, ty, #(links or {}), tries - 1), 0)
      end
      M.log(string.format("[links] %s: no route (%d,%d)->(%d,%d); waiting (retry %d)", what, M.fieldX(), M.fieldY(),
        tx, ty, tries))
      return M.seqStep({ M.waitFrames(45), M.lazy(build) })
    end
    -- a walk leg's own plan must not step onto a link's tile (it would
    -- take the link where the plan meant to walk)
    local wopts = {}
    for k, v in pairs(opts) do wopts[k] = v end
    wopts.avoid = {}
    for _, t in ipairs(opts.avoid or {}) do wopts.avoid[#wopts.avoid + 1] = t end
    for _, L in ipairs(links or {}) do
      if L[6] == nil or L[6]() then wopts.avoid[#wopts.avoid + 1] = { L[1], L[2] } end
    end
    local desc, steps = {}, {}
    for i, l in ipairs(legs) do
      if l.walk then
        desc[#desc + 1] = string.format("walk (%d,%d)", l.walk[1], l.walk[2])
        -- a walk that ends on the next link's own tile (a door the party
        -- can only reach by a diagonal step, so no press is made onto it:
        -- Strago's house's (60,21)) is carried as it arrives; landing is
        -- arriving
        local nx = legs[i + 1] and legs[i + 1].link
        if nx and nx[1] == l.walk[1] and nx[2] == l.walk[2] then
          local fo = {}
          for k, v in pairs(wopts) do fo[k] = v end
          fo.arrive = function() return M.fieldX() == nx[4] and M.fieldY() == nx[5] end
          steps[#steps + 1] = M.navTo(l.walk[1], l.walk[2], fo)
        else
          steps[#steps + 1] = M.navTo(l.walk[1], l.walk[2], wopts)
        end
      else
        local L, F = l.link, l.from
        desc[#desc + 1] = string.format("%s from (%d,%d) by (%d,%d) -> (%d,%d)", L[3], F[1], F[2], L[1], L[2],
          L[4], L[5])
        -- to the tile the press is made from: the link's own tile (stood
        -- on, the press turns the party and the script reads the facing)
        -- or the one before it (the step onto it is the press); arriving
        -- carried already is arriving
        local fo = {}
        for k, v in pairs(wopts) do fo[k] = v end
        fo.arrive = function() return M.fieldX() == L[4] and M.fieldY() == L[5] end
        steps[#steps + 1] = M.navTo(F[1], F[2], fo)
        -- landed: on the landing tile at rest for 16 frames with control
        -- read on two of them (a landing that is itself a link's tile, the
        -- way back, re-runs its script under the party: control one frame
        -- in four)
        local n, ctl, bn = 0, 0, 0
        local drv = M.fightDriverFor("navLinks", { tactical = true, boost = true, items = true, healPercent = 55 },
          opts.fight)
        steps[#steps + 1] = M.withReset(M.driveUntil(function()
          if M.fieldX() == L[4] and M.fieldY() == L[5] and M.tileAligned() and not M.battleLoadStarted() then
            n = n + 1
            if M.hasControl() then ctl = ctl + 1 end
          else
            n, ctl = 0, 0
          end
          return n >= 16 and ctl >= 2
        end, 2400, {
          M.call(function()
            -- a battle under the jump is fought as the walks fight theirs
            bn = M.battleLoadStarted() and bn + 1 or 0
            if bn >= 3 then drv.frame(); return end
            if bn == 0 then drv.idle() end
            -- held while the party rests on the press's tile: a link's own
            -- tile has control one frame in four, and the field reads the
            -- pad on those
            local onStart = M.fieldX() == F[1] and M.fieldY() == F[2] and M.tileAligned()
              and not M.dialogWaiting()
            M.setPad(onStart and { [L[3]] = true } or {})
          end),
        }, string.format("%s: the link %s onto (%d,%d) lands on (%d,%d)", what, L[3], L[1], L[2], L[4], L[5])),
        function() n, ctl, bn = 0, 0, 0 end)
      end
    end
    M.log(string.format("[links] %s from (%d,%d): %s", what, M.fieldX(), M.fieldY(), table.concat(desc, "; ")))
    return M.seqStep(steps)
  end
  return M.withReset(M.lazy(function() return build() end), function() tries = 0 end)
end

-- ------------------------------------------------------- BFS navigation --
NAV = {}
function M.navReset()
  NAV = { blocked = {}, nblocked = 0, plan = 0, idx = 0, hb = 0 }
end
M.navReset()
function M.navDump()   -- debugging one-liner
  return string.format("bfs plan=%d idx=%d blocked=%d",
    NAV.plan or 0, NAV.idx or 0, NAV.nblocked or 0)
end

-- targets may be numbers or thunks (resolved each tick, so a route can
-- aim at a coord it only knows at runtime)
local function resolve(v) return type(v) == "function" and v() or v end

-- M.fightDriverFor(tag, base, fight): M.newFightDriver(tag, base merged
-- with fight).  Every walker in this file that builds a fight driver
-- (navTo, advanceStory, worldNavTo, phaseWalk, newWalkFighter, rideOut,
-- and through them crossDoor, the shop walk and fieldCare) takes a
-- `fight = { ... }` table and builds its driver here, so any driver option
-- (focus, keyed, tools, traceTgt, cure, spend, ...) reaches the driver
-- without the walker naming it.
--
-- Precedence: the walker's own named options (healPercent, bank, reserve,
-- healer, magic, summon, nuke, nukeLore, tool, blitz, and their defaults)
-- build `base` exactly as before; a key present in `fight` overrides that
-- key of `base`.  A `fight` that is not a table (fieldCare's own
-- `fight = false` switch) adds nothing.
--
-- A function-valued entry is a live option: it is called as fn(tag, memo)
-- before every F.frame() and its result is written to that key of the
-- options table the driver reads (nil clears it), so the value can follow
-- the stage frame by frame (a kill order recomputed from the live slots).
-- It reads nil until the driver's first frame.  `memo` is a table private
-- to this driver, emptied on every F.idle(), for a caller that wants
-- per-battle state (a log line said once per battle).
function M.fightDriverFor(tag, base, fight)
  local o, live = {}, nil
  for k, v in pairs(base or {}) do o[k] = v end
  if type(fight) == "table" then
    for k, v in pairs(fight) do
      if type(v) == "function" then
        live = live or {}
        live[k] = v
        o[k] = nil
      else
        o[k] = v
      end
    end
  end
  local F = M.newFightDriver(tag, o)
  if live then
    local memo = {}
    local frame, idle = F.frame, F.idle
    -- in a fixed order: the callbacks share memo, so one may see what an
    -- earlier one stored this frame
    local liveKeys = M.sortedKeys(live)
    F.frame = function(...)
      for _, k in ipairs(liveKeys) do o[k] = live[k](tag, memo) end
      return frame(...)
    end
    F.idle = function(...)
      for k in pairs(memo) do memo[k] = nil end
      return idle(...)
    end
  end
  return F
end

-- Walk to tile (tx,ty) on the current map: BFS a plan over the true
-- passability model, then execute it one verified step at a time.  Each
-- iteration (only when user-controlled and tile-aligned): press the step's
-- direction until the party is moving, release (a begun 16px step
-- always completes), wait for tile-alignment, and check the landing
-- against the plan.  A press that never moves us proves the model wrong
-- for that edge, so blocklist it (the entry persists across re-plans
-- within this navTo) and re-BFS.  Any deviation from the plan (event
-- force-moves, post-battle drift) also re-plans, because BFS is cheap.
-- Encounters that fire mid-walk are cleared inline by writing the
-- battle-clearing flag unless the formation matches opts.spare (the goal
-- fight, which is left alone so opts.arrive can see it).  Dialogs are
-- advanced with edge-pressed A; other control losses (events walking the
-- party) get a neutral pad.
--   opts.avoid     list of {x,y} the plan must never route through (a
--                  one-way entrance inside a walkable region); the goal
--                  tile itself is exempt
--   opts.arrive    extra terminator predicate (checked before everything)
--   opts.maxFrames frame budget -> error (default 20000)
--   opts.spare     list of formation species words never to clear by a
--                  flag write
--   opts.playBattles  clear mid-route battles by real play instead of the
--                  flag write.  Three spellings, with the same contract
--                  worldNavTo carries:
--                  true    auto-fight by edge-tapped A (opens the command
--                          list, confirms its first entry, default target);
--                  "tactical"  read the live command table and use Edgar's
--                          Tools, Sabin's Blitz, and Fight for everyone else,
--                          with the driver's own item medic line.  Tool is
--                          opts.tool (default H.AUTOCROSSBOW); heals at
--                          opts.healPercent (default 55);
--                  "flee"  hold L+R, the engine's own run mechanic.  A
--                          formation that has not released the party after
--                          M.FLEE_CAP consecutive battle frames is fought
--                          out by edge-tapped A instead of hanging the step.
--   opts.fight     a table merged over the tactical driver's options, key
--                  by key, after the named ones above (M.fightDriverFor:
--                  focus, keyed, tools, traceTgt, ...; function entries
--                  are re-read every battle frame)
--   opts.calmFrames  consecutive settled frames on the goal tile the
--                  terminator requires (default 16)
--   opts.noPathRetries  BFS-no-path retries, 45 idle frames apart, before
--                  erroring (default 20)
--
-- A step is held only until the party starts moving (the first frame
-- tileAligned() goes false), then released, rather than until the tile
-- coordinate changes -- the coordinate flips only on the final frame of a
-- rightward/downward step, one input poll too late, which would overshoot
-- by a tile.  The terminator requires calmFrames consecutive aligned frames
-- on the goal tile rather than hasControl(), since some goal tiles retrigger
-- control loss immediately on arrival (a step-on trigger, a scene); without
-- control the run required is three times calmFrames.  Battle and dialog
-- frames are excluded from the run.
-- Human players FIGHT.  The route beelined by fleeing every encounter
-- (playBattles="flee"), which pays ZERO xp and left the party badly
-- under-leveled -- the level gap the chart documents, and the root cause
-- of the fights that "needed" in-combat healing to scrape through.  With
-- this true (the default), a "flee" navigation FIGHTS the encounter
-- tactically instead -- leveling the party the way a person playing would
-- -- while the tactical driver the flee mode already builds wins it.  A
-- genuinely unwinnable encounter (a scripted set-piece that must be run)
-- opts back out with playBattles="mustflee".
M.FIGHT_NOT_FLEE = true
-- navTo keeps holding a pressed step through the control flicker of a
-- trigger that re-fires under the party (step 3a in navTo); a generator
-- whose maps have such tiles turns it on (gen_wor_terra: Mobliz's cellar)
M.NAV_REFIRE_HOLD = false
local function wantsFlee(mode)
  if mode == "mustflee" then return true end
  return mode == "flee" and not M.FIGHT_NOT_FLEE
end

function M.navTo(txIn, tyIn, opts)
  opts = opts or {}
  local maxFrames = opts.maxFrames or 20000
  -- The walk budget pays for WALKING.  A mid-walk battle's frames are the
  -- battle's own cost: measured (the Thamasa lab's deadboard probe,
  -- deleted in e1eb6313, last versions at 6f8382cb; the P5 Fire Rod
  -- spur), one 20000-frame walk drew three full Balloon fights -- ~18900
  -- battle frames -- and timed out ~110 frames AFTER the killing blow of
  -- a fight it had already won.  Battle frames and between-battles care
  -- frames no longer charge the walk budget; the driveUntil cap keeps a
  -- hard backstop (walk budget + 80000, everything included) so a
  -- genuinely hung battle still ends the ride.
  local walked = 0
  local arrive = opts.arrive
  local calmWant = opts.calmFrames or 16
  local spareSet = {}
  for _, w in ipairs(opts.spare or {}) do spareSet[w] = true end
  -- opts.avoid = { {x,y}, ... }: walkable tiles the plan must never route
  -- through (one-way entrances mid-region); see M.bfsPath.  A function
  -- returning that list is read at each plan, as txIn/tyIn are (a step
  -- built before the map it walks is known: T.trainLap)
  local function avoidTiles()
    local set, av = {}, opts.avoid
    if type(av) == "function" then av = av() end
    for _, t in ipairs(av or {}) do
      set[((t[2] & 0xFF) << 8) | (t[1] & 0xFF)] = true
    end
    return set
  end
  local avoidSet = type(opts.avoid) == "function" and {} or avoidTiles()
  M.navReset()
  local plan, idx = nil, 1
  local pend = nil          -- the in-flight/unverified step
  local aPhase = 0          -- edge-press phasing for A (4 on / 4 off)
  local calm = 0            -- consecutive settled frames on the goal tile
  local battN, dlgN, lostN = 0, 0, 0   -- debounce counters (see below)
  local noPathN, pause = 0, 0          -- no-path retry state
  -- opts.fleeSpecies, as worldNavTo's: a list of formation species words, or a function read at each battle's open
  -- and every 30 frames after, returning the list; a battle whose formation holds one is run from, the rest fought
  -- (Kefka's Tower's two Doom Dragons, gen_wor_kt_guardian)
  local fleeSt = { set = {}, from = nil }
  -- built for "tactical" and for "flee": the flee branch falls back to it
  -- once M.FLEE_CAP frames pass without the formation releasing the party
  --
  -- opts.wipeEndsRide: a party wipe ends this ride instead of raising, for a
  -- caller whose retry sweep reloads and retries.  Off by default.
  local wipeSeen = false
  local wipeCheck = wipeCanary("navTo", opts.wipeEndsRide)
  local tactical = (opts.playBattles == "tactical" or opts.playBattles == "flee" or opts.playBattles == "mustflee")
      and M.fightDriverFor("navTo",
        { tactical = true, boost = true, items = true,
          healPercent = opts.healPercent or 55,
          bank = opts.bank, reserve = opts.reserve,
          healer = opts.healer, magic = opts.magic,
          summon = opts.summon, nuke = opts.nuke, nukeLore = opts.nukeLore,
          tool = opts.tool, blitz = opts.blitz,
          cadence = opts.cadence }, opts.fight) or nil
  local flee = tactical and newFlee(opts, tactical) or nil
  -- the heal-after-every-battle directive: once a mid-walk battle
  -- resolves, run a between-battles care stop (M.newCareDriver, soft)
  -- before walking on, so the next fight starts whole.  opts.care=false
  -- opts out; a live event timer opts the scene out automatically.
  local careD, sawBattle, fought = nil, false, nil
  -- A battle the walk fought owes its care stop before the walk may end
  -- (#323): one that comes up on the goal tile itself ends the walk on
  -- the field's first controlled frame otherwise, because the terminator
  -- runs before the body's care block and the reload's quiet frames have
  -- already filled its calm count.  Bounded: a scene that keeps control
  -- for 600 frames after the battle lets the walk end as before.
  local owed, owedN = false, 0
  local function careOwed()
    return owed and opts.care ~= false and not M.eventTimerLive() and owedN < 600
  end
  local function drop(why)  -- discard the plan, logging why once, not per frame
    if plan or pend then
      M.log(string.format("nav: %s at (%d,%d); plan dropped", why,
        M.fieldX(), M.fieldY()))
    end
    plan, pend = nil, nil
    NAV.plan, NAV.idx = 0, 0
  end
  return M.withReset(M.driveUntil(function()
    -- never complete mid-care: arrive() can be map-based and go true while
    -- the care menu is still open (see advanceStory's identical guard)
    if careD then return false end
    local done
    if wipeSeen then
      done = true
    elseif careOwed() then
      done = false
    elseif arrive and arrive() then
      done = true
    else
      -- stopped on the goal tile, not passing through it.
      calm = (M.fieldX() == resolve(txIn) and M.fieldY() == resolve(tyIn)
          and M.tileAligned() and not M.battleLoadStarted()
          and not M.dialogWaiting()) and calm + 1 or 0
      done = calm >= calmWant and (M.hasControl() or calm >= calmWant * 3)
    end
    if done then M.setPad({}) end
    return done
  end, maxFrames + 80000, {
    M.call(function()
      aPhase = (aPhase + 1) % 8
      if not M.battleLoadStarted() and careD == nil then
        walked = walked + 1
        if walked > maxFrames then
          error(string.format("navTo: timeout after %d walk frames " ..
            "(battle and care frames excluded)%s", maxFrames,
            M.timeoutContext()), 0)
        end
      end
      if M.frame - NAV.hb >= 600 then
        NAV.hb = M.frame
        local t = M.sceneTimer()
        M.log(string.format("nav f%d (%d,%d) %s%s", M.frame, M.fieldX(),
          M.fieldY(), M.navDump(), t and (" | " .. M.sceneTimerStr(t)) or ""))
      end
      -- classify the frame, debounced: the battle/dialog signals live in
      -- RAM the field module also writes to, so require 3 consecutive
      -- frames before acting; a real battle or dialog persists for hundreds.
      -- Acting on a 1-frame ghost would tap A on the open field.
      if wipeCheck() then wipeSeen = true; M.setPad({}); return end
      -- a between-battles care stop in progress owns the pad
      if careD then
        if careD.done() then careD = nil; drop("cared")
        else careD.frame(); return end
      end
      battN = M.battleLoadStarted() and battN + 1 or 0
      if owed and battN == 0 then owedN = owedN + 1 end
      -- forensics (once per battle): the tile the party stood on when the
      -- battle came up, its props and its neighbours', and the event script
      -- pointer -- the shape of the $ca0029 stall (a battle starting while a
      -- step is resolving on z-flux tiles) is a black screen with the battle
      -- RAM populated, and these are what decide it (fire_out, run.IgBKYd89)
      if battN == 1 then
        local x, y = M.fieldX(), M.fieldY()
        local function pp(dx, dy)
          local t = M.maptile(x + dx, y + dy)
          return string.format("%02X/%02X", M.readByte(0x7E7600 + t), M.readByte(0x7E7700 + t))
        end
        M.log(string.format("nav: battle up at (%d,%d) $b2=%02X tile=%s N=%s S=%s W=%s E=%s evpc=%02X%02X%02X $57=%02X",
          x, y, M.readByte(0x00b2), pp(0, 0), pp(0, -1), pp(0, 1), pp(-1, 0), pp(1, 0),
          M.readByte(0x00e7), M.readByte(0x00e6), M.readByte(0x00e5), M.readByte(0x0057)))
      end
      dlgN  = M.dialogWaiting() and dlgN + 1 or 0
      -- diagnostic (once per episode): a dialog with monsters on screen and
      -- the battle detector DOWN is the shape of the regen's fire_out stall
      -- (a Balloon touch-battle A-tapped as a dialog, never fought)
      if dlgN == 3 and battN == 0 and M.monstersPresent() > 0 then
        M.log(string.format("nav: dialog with %d monster(s) present and battleLoadStarted()=false: hp=%d,%d,%d,%d $ba=%02X $d3=%02X",
          M.monstersPresent(), M.readWord(M.BATTLE_HP), M.readWord(M.BATTLE_HP + 2),
          M.readWord(M.BATTLE_HP + 4), M.readWord(M.BATTLE_HP + 6), M.readByte(0x00ba), M.readByte(0x00d3)))
      end
      -- control, and not inside LoadMap: the map being loaded is not yet
      -- the one BFS would read (#357, lib/ot6.lua M.mapLoading)
      lostN = (M.hasControl() and not M.mapLoading()) and 0 or lostN + 1
      if tactical and battN == 0 then tactical.idle() end
      -- 1. battle: clear it, but never the goal formation
      if battN >= 3 then
        sawBattle = true
        fought = M.readByte(0x1A6D) & 0x07
        drop("battle")
        if next(spareSet) and M.formationHas(spareSet) then
          M.setPad({})                 -- goal fight: left alone for arrive()
          return
        end
        owed, owedN = true, 0
        if opts.fleeSpecies then
          if battN == 3 then fleeSt.from = nil end
          if fleeSt.from == nil and (battN - 3) % 30 == 0 then
            fleeSt.set = {}
            local list = type(opts.fleeSpecies) == "function" and opts.fleeSpecies() or opts.fleeSpecies
            for _, w in ipairs(list or {}) do fleeSt.set[w] = true end
            if next(fleeSt.set) and M.formationHas(fleeSt.set) then fleeSt.from = battN end
          end
        end
        if wantsFlee(opts.playBattles) or (flee and fleeSt.from ~= nil) then
          flee(fleeSt.from and (battN - fleeSt.from + 3) or battN)
          return
        end
        if tactical then tactical.frame(); return end
        -- playBattles=true reaches here: the battle is cleared by blind
        -- A-taps, with no menu awareness, no items and no flee.
        if opts.playBattles == true and battN % 3600 == 3 then
          M.log('playBattles=true IS FIGHTING THIS BATTLE BY BLIND A-TAPS -- ' ..
            'no menus, no items, no flee.  If this step loses parties or ' ..
            'drags, convert it: playBattles="tactical" (or "mustflee" to run).')
        end
        if M.monstersPresent() > 0 and not opts.playBattles then
          for slot = 0, 5 do
            if M.readByte(0x3aa8 + slot * 2) % 2 == 1 then
              M.killbit(slot)
            end
          end
        end
        M.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      -- 2. dialog waiting for a keypress: edge-tap A through it
      if dlgN >= 3 then
        drop("dialog")
        M.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      -- 3. any other control loss (event walking the party, fades, or a
      --    yet-undebounced battle/dialog): neutral pad and wait, because
      --    jamming directions or A only corrupts state
      -- 3a. ...except a step already held on a tile whose trigger re-fires
      --     under the party: its event returns at once, but it runs again
      --     every few frames while the party stands there, so control reads
      --     lost on most frames although the field takes the press (Mobliz's
      --     cellar, 154 (52,58) and (50,53): held Up moves on the second
      --     frame, build/attempts/wt/v027-terra-route/cellar/probe3.log).
      --     The hold goes on; a real scene (a dialog, a battle, a long
      --     control loss) still takes the pad.  Opt-in (M.NAV_REFIRE_HOLD,
      --     or opts.refireHold): on by default it moved gen_whelk_poweron's
      --     play (PASS frame 36896 -> 36956) and with it every later draw.
      local refire = (opts.refireHold or M.NAV_REFIRE_HOLD) and pend and pend.holding and battN == 0 and dlgN == 0 and lostN > 0
        and lostN < 60 and M.tileAligned() and M.fieldX() == pend.x and M.fieldY() == pend.y
      if (lostN > 0 or battN > 0 or dlgN > 0) and not refire then
        if lostN >= 3 then drop("control lost") end
        M.setPad({})
        return
      end
      -- 3b. a battle just resolved and the field is back: recover OUTSIDE
      --     combat before walking on (the heal-after-every-battle
      --     directive).  Costs nothing when nobody needs care.
      if sawBattle then
        sawBattle, owed = false, false
        if opts.care ~= false and not M.eventTimerLive() then
          careD = M.newCareDriver({
            threshold = opts.careThreshold or M.careThreshold or 0.65, reserve = opts.reserve,
            mpBand = opts.careMpBand or M.careMpBand,
            party = fought, tag = "care after battle (navTo)" })
          careD.frame()
          if not careD.done() then return end
          careD = nil
        end
      end
      -- 4. a step is in flight: hold only until the party is moving (the
      --    first frame it is off tile-alignment), then release -- the tile
      --    coord changing is one input poll too late for right/down.
      if pend and pend.holding then
        -- the coord test is kept as a backstop rather than the primary rule:
        -- it is the only signal left if a map ever moved a full 16px in one
        -- frame (no unaligned frame to see), and it can only fire later than
        -- the alignment test, never earlier.
        if not M.tileAligned()
           or M.fieldX() ~= pend.x or M.fieldY() ~= pend.y then
          pend.holding = false         -- committed; it'll glide to rest
          M.setPad({})
          return
        end
        pend.held = pend.held + 1
        if pend.held > 30 then         -- never moved: the model was wrong
          NAV.blocked[edgeKey(pend.x, pend.y, pend.dir)] = true
          NAV.nblocked = NAV.nblocked + 1
          M.log(string.format("nav: edge (%d,%d)->%s blocked in reality; re-plan",
            pend.x, pend.y, pend.dir))
          plan, pend = nil, nil
          M.setPad({})
          return
        end
        M.setPad({ [PRESS[pend.dir]] = true })
        return
      end
      -- 5. between steps: position samples are only valid at rest on a tile
      if not M.tileAligned() then M.setPad({}); return end
      if pause > 0 then pause = pause - 1; M.setPad({}); return end
      local x, y = M.fieldX(), M.fieldY()
      -- 6. verify the landing of the last step against the plan
      if pend then
        if x == pend.tx and y == pend.ty then
          pend = nil                   -- clean step, plan still on track
        else
          -- Landed off-plan.  A slide further along the same move (the
          -- engine can carry more than one tile) leaves the edge itself
          -- proven good; anything else condemns it.  The test is that the
          -- displacement is a positive whole multiple of the move's
          -- delta, which holds for the diagonals too.  The old
          -- along/perp pair assumed a cardinal unit vector and would have
          -- condemned every correct diagonal step (delta (1,-1) scores
          -- along 2, perp -2).
          local d = DELTA[pend.dir]
          local dx, dy = x - pend.x, y - pend.y
          local k = math.max(math.abs(dx), math.abs(dy))
          if not (k > 0 and dx == d[1] * k and dy == d[2] * k) then
            NAV.blocked[edgeKey(pend.x, pend.y, pend.dir)] = true
            NAV.nblocked = NAV.nblocked + 1
          end                          -- (same-direction slide: edge was fine)
          M.log(string.format("nav: step (%d,%d)->%s landed (%d,%d); re-plan",
            pend.x, pend.y, pend.dir, x, y))
          plan, pend = nil, nil
        end
      end
      -- 7. (re)plan when we have no plan or it ran out
      if plan and idx > #plan then plan = nil end
      if not plan then
        if type(opts.avoid) == "function" then avoidSet = avoidTiles() end
        plan = M.bfsPath(resolve(txIn), resolve(tyIn), NAV.blocked, avoidSet)
        if not plan then
          -- the party's z-level ($b2) as the model reads it can disagree
          -- with where it stands: the Fanatics' Tower's outer stair, after a
          -- battle on (7,14), read 'no path (7,14)->(10,13)' twenty times
          -- with the six tiles back up the stair the only ones reachable
          -- (build/attempts/wt/v031-tower/lab/t1_relm_k1_wor_relm_s0).  A
          -- plan from another z-level is tried; a step it gets wrong is
          -- blocklisted like any other
          local live = M.readByte(0x00b2) & 0x03
          for _, z in ipairs({ 1, 2, 0, 3 }) do
            if z ~= live then
              plan = M.bfsPath(resolve(txIn), resolve(tyIn), NAV.blocked, avoidSet, z)
              if plan then
                M.log(string.format("nav: no path (%d,%d)->(%d,%d) at the live z-level %d; planned at z-level %d",
                  x, y, resolve(txIn), resolve(tyIn), live, z))
                break
              end
            end
          end
        end
        idx = 1
        if not plan then
          -- transient blockage patience: idle 45 frames and re-search.
          -- the blocklist is forgiven first (a condemned edge may be the
          -- only corridor once the blocker moves off it).
          noPathN = noPathN + 1
          if noPathN > (opts.noPathRetries or 20) then
            error(string.format(
              "navTo: no path (%d,%d)->(%d,%d) [%d edges blocklisted, %d retries]",
              x, y, resolve(txIn), resolve(tyIn), NAV.nblocked, noPathN - 1), 0)
          end
          if NAV.nblocked > 0 then NAV.blocked, NAV.nblocked = {}, 0 end
          M.log(string.format("nav: no path (%d,%d)->(%d,%d); waiting (retry %d)",
            x, y, resolve(txIn), resolve(tyIn), noPathN))
          pause = 45
          M.setPad({})
          return
        end
        noPathN = 0
        NAV.plan, NAV.idx = #plan, idx
        -- An empty plan means we are already standing on the goal and are
        -- only waiting out the terminator's calm frames, so idle without
        -- logging: logging (and re-BFSing) every frame buried the real
        -- plan lines under many "planned 0 steps" lines once the
        -- terminator started requiring the party to be stopped.
        if #plan == 0 then plan = nil; pause = 8; M.setPad({}); return end
        M.log(string.format("nav: planned %d steps from (%d,%d)", #plan, x, y))
      end
      -- 8. launch the next step
      local dir = plan[idx]
      idx = idx + 1
      NAV.idx = idx
      local d = DELTA[dir]
      pend = { x = x, y = y, dir = dir, tx = x + d[1], ty = y + d[2],
               held = 0, holding = true }
      M.setPad({ [PRESS[dir]] = true })   -- a diagonal is pressed left/right
    end),
  }, "navTo"), function()
    -- back to as-built (#196): a repeated navTo re-plans from where it
    -- stands with its whole walk budget, forgets a wipe or a care stop
    -- the last pass ended on, and starts the blocklist over as a fresh
    -- call would (M.navReset above).  The fight driver is kept: its
    -- per-battle state is its own, cleared through idle() between fights.
    M.navReset()
    walked, plan, idx, pend, aPhase, calm = 0, nil, 1, nil, 0, 0
    battN, dlgN, lostN, noPathN, pause = 0, 0, 0, 0, 0
    wipeSeen, careD, sawBattle, fought = false, nil, false, nil
    owed, owedN = false, 0
  end)
end

-- Ride out a non-interactive story stretch: long automatic events with
-- intermittent dialogs and scripted battles (the esper-scene class).  It is
-- the companion to navTo for stretches with no walking and no plan; it
-- keeps the story unstuck until pred() is truthy (checked every frame;
-- raises after maxFrames).
--   battle  -> flag-clear everything present + edge-tap A through the text
--              (with opts.playBattles, no flag write: the same edge-tapped A
--              auto-fights the encounter for real).  A formation matching
--              opts.spare is a scripted set-piece: never cleared by a flag
--              write, left alone for its first 300 frames, edge-tapped
--              after that;
--   dialog  -> edge-tap A;
--   anything else -> neutral pad.
-- The tactical driver's options are navTo's (healPercent, bank, ..., and
-- opts.fight merged over them: M.fightDriverFor).
function M.advanceStory(pred, maxFrames, opts)
  opts = opts or {}
  local spareSet = {}
  for _, w in ipairs(opts.spare or {}) do spareSet[w] = true end
  local aPhase = 0
  local battN, dlgN = 0, 0
  -- opts.wipeEndsRide: a wipe ends this ride instead of raising, for a
  -- caller that reloads and tries again.
  local wipeSeen = false
  local wipeCheck = wipeCanary("advanceStory", opts.wipeEndsRide)
  local tactical = (opts.playBattles == "tactical" or opts.playBattles == "flee" or opts.playBattles == "mustflee")
      and M.fightDriverFor("advanceStory",
        { tactical = true, boost = true, items = true,
          healPercent = opts.healPercent or 55,
          bank = opts.bank, reserve = opts.reserve,
          healer = opts.healer, magic = opts.magic,
          summon = opts.summon, nuke = opts.nuke, nukeLore = opts.nukeLore,
          tool = opts.tool, blitz = opts.blitz }, opts.fight) or nil
  local flee = tactical and newFlee(opts, tactical) or nil
  -- heal-after-every-battle: see navTo's care block; same contract here
  local careD, sawBattle, fought = nil, false, nil
  local hb = -600                      -- heartbeat: log immediately, then every 600
  return M.withReset(M.driveUntil(function()
    -- never complete mid-care: pred() can be map/switch-based and go true
    -- while the care menu is still open, which would end the step with
    -- the menu up and the next step pressing into it
    -- nor on the frame the care a fought battle owes is about to start
    -- (#323): pred() runs before the body, and a pred that reads "the
    -- battle is over and control is back" ended the ride on exactly the
    -- frame the care block below would have opened the menu
    local careDue = sawBattle and opts.care ~= false and not M.eventTimerLive()
      and M.hasControl() and M.tileAligned()
    local done = careD == nil and (wipeSeen or (not careDue and pred()))
    if done then M.setPad({}) end
    return done
  end, maxFrames or 20000, {
    M.call(function()
      aPhase = (aPhase + 1) % 8
      if M.frame - hb >= 600 then
        hb = M.frame
        -- on the world map (or in its transitions) the field objects are not the party's and may never have
        -- been written: no field position or alignment is read there (a power-on fill read 0,0 and true on a
        -- zeroed console and junk under rand:1, gen_vector_crash's airship crash, v0.48)
        local world = M.worldMode()
        M.log(string.format(
          "story f%d map=%d %s ctl=%s algn=%s dlg=%s batt=%s ev=%s%s",
          M.frame, M.mapId(), world and "(world)" or string.format("(%d,%d)", M.fieldX(), M.fieldY()),
          tostring(M.hasControl()), world and "-" or tostring(M.tileAligned()),
          tostring(M.dialogWaiting()), tostring(M.battleLoadStarted()),
          tostring(M.eventRunning()),
          M.sceneTimer() and (" | " .. M.sceneTimerStr()) or ""))
      end
      if wipeCheck() then wipeSeen = true; M.setPad({}); return end
      if careD then
        if careD.done() then careD = nil else careD.frame(); return end
      end
      battN = M.battleLoadStarted() and battN + 1 or 0
      dlgN  = M.dialogWaiting() and dlgN + 1 or 0
      if tactical and battN == 0 then tactical.idle() end
      if battN >= 3 then
        sawBattle = true
        if battN == 3 then             -- rising edge: name the fight once
          fought = M.readByte(0x1A6D) & 0x07
          local w = M.formationWords()
          M.log(string.format("story: battle up (%04X %04X %04X %04X %04X %04X)",
            w[1], w[2], w[3], w[4], w[5], w[6]))
        end
        if next(spareSet) and M.formationHas(spareSet) then
          M.setPad(battN > 300 and aPhase < 4 and { "a" } or {})
          return
        end
        -- same contract as navTo's, cap included.
        if wantsFlee(opts.playBattles) then
          flee(battN)
          return
        end
        if tactical then tactical.frame(); return end
        -- playBattles=true reaches here: the battle is cleared by blind
        -- A-taps, with no menu awareness, no items and no flee.
        if opts.playBattles == true and battN % 3600 == 3 then
          M.log('playBattles=true IS FIGHTING THIS BATTLE BY BLIND A-TAPS -- ' ..
            'no menus, no items, no flee.  If this step loses parties or ' ..
            'drags, convert it: playBattles="tactical" (or "mustflee" to run).')
        end
        if M.monstersPresent() > 0 and not opts.playBattles then
          for slot = 0, 5 do
            if M.readByte(0x3aa8 + slot * 2) % 2 == 1 then
              M.killbit(slot)
            end
          end
        end
        M.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      if dlgN >= 3 then
        M.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      -- a battle resolved earlier in the ride and control is back:
      -- recover OUTSIDE combat before riding on.  A ride whose scene
      -- never returns control leaves the flag armed; the caller's
      -- own care stop then owns it.
      if sawBattle and M.hasControl() and M.tileAligned() then
        sawBattle = false
        if opts.care ~= false and not M.eventTimerLive() then
          careD = M.newCareDriver({
            threshold = opts.careThreshold or M.careThreshold or 0.65, reserve = opts.reserve,
            mpBand = opts.careMpBand or M.careMpBand,
            party = fought, tag = "care after battle (advanceStory)" })
          careD.frame()
          if not careD.done() then return end
          careD = nil
        end
      end
      M.setPad({})
    end),
  }, "advanceStory"), function()
    -- as-built (#196): a wipe or a care stop the last pass ended on must
    -- not end the next pass on its first frame
    aPhase, battN, dlgN, hb = 0, 0, 0, -600
    wipeSeen, careD, sawBattle, fought = false, nil, false, nil
  end)
end

-- ------------------------------------------------------- world map nav --
-- The overworld is a separate engine (ff6/src/world/) with its own
-- position registers and a 1-bit passability rule; every field predicate
-- above is meaningless there.  The world module keeps DP=$0000, so these
-- are absolute zero-page addresses:
--   $E0/$E2  tile x/y, the high bytes of the 16-bit position words at
--            $DF/$E1 (word = tile*256 + fraction)
--   $DF/$E1  low bytes = sub-tile fraction; both zero <=> at rest.
--            Moving down/right the tile byte flips at step completion;
--            moving up/left it borrows through on the first frame, so
--            position samples gate on worldAligned()
--   $E3/$E5  16-bit velocity; GetPlayerInput zeroes both every aligned
--            frame, then sets +-$10 for a held passable direction
--   $F6     facing 0=up 1=right 2=down 3=left
--   $E7     bit0 = world event script running (Figaro/Narshe triggers)
--   $19     fade/exit trigger (nonzero = leaving the world map)
--   $E8     bit0 = menu opening, bit3 = once-per-tile event/battle
--            flag, bit4 = reload-world (battle return, zone eater)
--
-- Movement is latched to the step: input is gated on both fractions being
-- zero, so a begun step always continues to the next tile boundary; the
-- executor holds the planned direction whenever it is aligned, and
-- releases are never needed mid-step.

-- On the world map iff (word $1F64 & $3FF) < 3.  Raw compares are wrong
-- there, because entrance/parent records carry flag bits in the high byte.
function M.worldMode() return (M.readWord(0x1f64) & 0x3FF) < 3 end
-- Off the world map for a field map, as a trigger or a door takes the
-- party -- not into map 3, the Tent's interior, which the field care's
-- world-map Tent visits and returns from on the same tile ("[tiles] map=3
-- n=1 xy=8:8" between "plan: pitch a Tent" and "pitched a Tent").  A
-- walker that ends on "left the world" read the Tent as an arrival: the
-- policy chain's vector_entry stopped its walk at (125,187) mid-Tent and
-- failed "trigger approach x: got 125, want 124".
M.TENT_MAP = 3
function M.offWorld()
  return not M.worldMode() and (M.readWord(0x1f64) & 0x1FF) ~= M.TENT_MAP
end
-- which world: 0=WoB 1=WoR 2=Serpent Trench
function M.worldId() return M.readWord(0x1f64) & 0xFF end

function M.worldX() return M.readByte(0x00e0) end
function M.worldY() return M.readByte(0x00e2) end
function M.worldAligned()
  return M.readByte(0x00df) == 0 and M.readByte(0x00e1) == 0
end

-- WorldTileProp = $EE9B14 (world/tile_prop.asm:4) -> rom file $2E9B14;
-- 256 words per world, index = worldId*512 + tiletype*2.  Cached per
-- world id on first use (512 rom reads once, not per BFS node).
local WORLD_PROP_FILE = 0x2E9B14
local worldPropCache, worldPropWorld = nil, nil
function M.worldTileProp(x, y)
  local w = M.worldId()
  if worldPropWorld ~= w then
    worldPropCache, worldPropWorld = {}, w
    for t = 0, 255 do
      worldPropCache[t] = M.readRomWord(WORLD_PROP_FILE + w * 512 + t * 2)
    end
  end
  local t = M.readByte(0x7F0000 + (y & 0xFF) * 256 + (x & 0xFF))
  return worldPropCache[t]
end

-- A step onto (x,y) is legal on foot iff bit4 ($0010) of the destination
-- tile's property word is clear.  The engine checks nothing else: no
-- exit bits, no z-levels, no object map.  Other bits, informational: $20
-- forest (legal, sets the hidden flag), $40 random battles enabled here.
function M.worldPassable(x, y)
  return (M.worldTileProp(x, y) & 0x0010) == 0
end
function M.worldCanStep(x, y, dir)
  local d = DELTA[dir]
  return M.worldPassable(x + d[1], y + d[2])
end

-- ---- random-encounter pools ------------------------------------------
-- Which formation a random encounter deals is the engine's two-step
-- lookup (ff6/src/field/battle.asm):
--   group  a field map's is SubBattleGroup[map] (CheckBattleSub).  On the
--          world map it is WorldBattleGroup[world*256 + (zy & $E0) +
--          ((zx >> 3) & $1C) + BattleBGGroupTbl[bg]] (CheckBattleWorld),
--          from two DIFFERENT positions.  bg is the battle-background index
--          of the tile the step lands on: the high byte of its property
--          word, which world/move.asm stores to $11F9 just before the
--          check.  (zx,zy) -- the zone -- is NOT that tile: it is the saved
--          world position $1F60/$1F61 (field/battle.asm:123-126), which the
--          engine writes only when the party enters the world map, opens
--          the menu, boards the airship, or starts a battle (world/
--          move.asm:889-893 stores the battle's own tile AFTER the check
--          that fired it), never per step.  So an encounter rolls from the
--          zone of the last of those events, with the background of the
--          tile it fires on (M.worldEncounterGroup, M.worldCheckGroup).
--          Measured at the engine's own `lda f:WorldBattleGroup,x`: its X
--          matched the saved-position zone on all 93 and 85 checks of two
--          walks, and on the 9 and 10 of them where that zone and the
--          landed tile's differ, never the tile's (build/attempts/wt/
--          draw-budgets-fix/lab/worldzone/probe_zone_{camp,narshe}.log,
--          `[probe] TALLY`).
--          The zone also picks the rate (WorldBattleRate, 2 bits a
--          background; 3 = none).  A world group of $FF is a Veldt sector,
--          drawn by GetVeldtBattle and not modeled here.
--   word   RandBattleGroup[group*8 + 2*(slot-1)], the slot picked by one
--          UpdateBattleGrpRng draw v: 1 below $50, 2 below $A0, 3 below
--          $F0, else 4 -- 80, 80, 80 and 16 in 256.  A word with bit 15
--          set deals formation (word & $1FF) plus a battle-RNG 0..3
--          (battle_main.asm @30f3, after the CondBattle swaps).
-- UpdateBattleGrpRng steps a WRAM counter once per encounter:
--   $1fa2 += 1 (and on its wrap $1fa3 += $17); v = RNGTbl[$1fa2] + $1fa3.
-- Steps ($1fa1/$1fa4) decide only WHEN an encounter comes, never which,
-- and OT6_SEED_SHIFT (battle RNG $be) moves neither.  Where the counter
-- starts depends on how the run boots.  A savestate carries $1fa1-$1fa5
-- as they were.  A Continue does not use the saved counters at all: it
-- re-seeds them from SRAM's random seed $307ff1, which GameLoadMenu adds
-- 1 to (menu_common.asm @016f) and EventCmd_ab adds $0D to and copies
-- into $1f6d and all five of $1fa1-$1fa5 (event.asm @b91b).  So a
-- Continue's coming formations are fixed by that one SRAM byte, with
-- $1fa2 == $1fa3 at the first walk, and every regeneration of the chain
-- deals it different ones.  A test that must reach a formation budgets
-- its encounters over every counter state (M.worstCaseEncounters), not
-- the one its fixture happens to carry.  That bound is conservative
-- for a first walk after a Continue (only the $1fa2 == $1fa3 diagonal
-- occurs there: for battle_slotsboot's group 10 its worst is 15
-- encounters against 21 over all states), and it is the right one for
-- a later walk, which can stand anywhere on the counter's path.
M.ENCOUNTER_ODDS = { 80, 80, 80, 16 }     -- in 256, slots 1..4

function M.encounterSlot(v)
  if v < 0x50 then return 1 elseif v < 0xA0 then return 2
  elseif v < 0xF0 then return 3 end
  return 4
end

function M.fieldEncounterGroup(map)
  return M.readRomByte((M.sym("SubBattleGroup") & 0x3FFFFF) + (map & 0x3FF))
end

-- The saved world position CheckBattleWorld takes the zone from, $1F60
-- (x) and $1F61 (y): see the group line above for when it moves.
function M.worldZonePos() return M.readByte(0x1f60), M.readByte(0x1f61) end

-- The zone key of world position (x,y) on the current world, as
-- CheckBattleWorld builds it in $1E/$1F.
local function worldZone(x, y)
  return M.worldId() * 256 + (y & 0xE0) + ((x >> 3) & 0x1C)
end

-- The group zone `zone` (worldZone) deals on battle background `bg`, or
-- nil when that zone rolls none on it (rate 3).
local function worldZoneGroup(zone, bg)
  local rate = M.readRomByte((M.sym("WorldBattleRate") & 0x3FFFFF) + (zone >> 2))
  rate = (rate >> (2 * M.readRomByte((M.sym("BattleBGRateTbl") & 0x3FFFFF) + bg))) & 3
  if rate == 3 then return nil end
  return M.readRomByte((M.sym("WorldBattleGroup") & 0x3FFFFF) + zone
    + M.readRomByte((M.sym("BattleBGGroupTbl") & 0x3FFFFF) + bg))
end

-- The group a step onto world tile (x,y) of the current world rolls from
-- when the saved position is (zx,zy) -- by default the live $1F60/$1F61,
-- the input the NEXT check will read, so a caller asking about the tile
-- the party is about to step onto gets the engine's answer.  nil when
-- the tile rolls none (property bit 6 clear, which world/move.asm tests
-- on the landed tile) or the zone's rate for its background is 3.  NOT
-- the group of "the tile's own zone": the zone is the saved position's
-- (see the group line above), which lags the party by every step since
-- the last battle, menu or world entry.
function M.worldEncounterGroup(x, y, zx, zy)
  local prop = M.worldTileProp(x, y)
  if (prop & 0x0040) == 0 then return nil end
  if zx == nil then zx, zy = M.worldZonePos() end
  return worldZoneGroup(worldZone(zx, zy), (prop >> 8) & 7)
end

-- The group CheckBattleWorld is rolling from right now, from its own
-- inputs: the zone of the saved position and the landed tile's
-- background, $11F9 (which world/move.asm stores just before the check).
-- Exact at CheckBattleWorld's entry (an exec callback on
-- M.sym("CheckBattleWorld")); anywhere else $11F9 is the last check's.
function M.worldCheckGroup()
  local zx, zy = M.worldZonePos()
  return worldZoneGroup(worldZone(zx, zy), M.readByte(0x11F9) & 7)
end

-- A group's four words, decoded from the ROM: pool[slot] (slot 1..4) =
-- { word, odds (of 256), formations = { { id, species = { sp, ... } }, ... } }
-- with four formations for a +rand word and one otherwise.
function M.encounterPool(group)
  assert(group ~= 0xFF, "group $FF is a Veldt sector (GetVeldtBattle), not a four-word pool")
  local rbg = M.sym("RandBattleGroup") & 0x3FFFFF
  local bm = M.sym("BattleMonsters") & 0x3FFFFF
  local pool = { group = group }
  for slot = 1, 4 do
    local word = M.readRomWord(rbg + group * 8 + (slot - 1) * 2)
    local e = { slot = slot, word = word, odds = M.ENCOUNTER_ODDS[slot], formations = {} }
    for k = 0, ((word & 0x8000) ~= 0) and 3 or 0 do
      local id = (word & 0x1FF) + k
      local rec = M.formationRecord(function(i) return M.readRomByte(bm + id * 15 + i) end)
      local sp = {}
      for s = 0, 5 do
        if (rec.present >> s) & 1 == 1 and rec.species[s] then sp[#sp + 1] = rec.species[s] end
      end
      e.formations[#e.formations + 1] = { id = id, species = sp }
    end
    pool[slot] = e
  end
  return pool
end

-- The most encounters any encounter-counter state needs before a watch is
-- satisfied, over all 65536 ($1fa2, $1fa3) pairs.  newWatch() returns a
-- fresh function that is fed each draw's slot (1..4) in order and returns
-- true once satisfied.  Returns worst and hist, hist[n] = how many pairs
-- needed exactly n; a watch still unsatisfied after `cap` draws (default
-- 1024) stops there, so worst == cap says the watch can go unmet.
function M.worstCaseEncounters(newWatch, cap)
  cap = cap or 1024
  local base = M.sym("RNGTbl") & 0x3FFFFF
  local t, slotOf = {}, {}
  for i = 0, 255 do t[i] = M.readRomByte(base + i); slotOf[i] = M.encounterSlot(i) end
  local worst, hist = 0, {}
  for c = 0, 255 do
    for s = 0, 255 do
      local a, b, n, watch = s, c, 0, newWatch()
      repeat
        a = (a + 1) & 0xFF
        if a == 0 then b = (b + 0x17) & 0xFF end
        n = n + 1
      until watch(slotOf[(t[a] + b) & 0xFF]) or n >= cap
      hist[n] = (hist[n] or 0) + 1
      if n > worst then worst = n end
    end
  end
  return worst, hist
end

-- The share of counter states (0..1) a hist from M.worstCaseEncounters
-- satisfies within n encounters.
function M.encounterShare(hist, n)
  local k = 0
  for m, c in pairs(hist) do if m <= n then k = k + c end end
  return k / 65536
end

-- ---- pacing one pool's row on the world map (#306) ----------------------
-- A suite that walks for random encounters and budgets them from one pool
-- has to keep every encounter in that pool.  Alternating left and right on
-- the clock does not: each battle's length shifts the turns, and
-- battle_steal's walk drifted onto a grass tile of Narshe's pool ("[dbg]
-- check f22195 group=0 bg=00", build/attempts/wt/steal-evidence/lab/
-- dbg_k3_s13.log).  M.newPacer paces a stretch of the party's own row whose
-- every tile rolls one group, turning at its ends by position, and watches
-- the group CheckBattleWorld really rolls so each battle can assert it.
--
--   local P = H.newPacer({ width = 4, tag = "desert" })
--   H.call(P.plan)                   -- once, on the settled world map
--   ...every walking frame: H.setPad(P.pad())
--   ...in each battle: P.assertGroup("battle 2")
--
-- plan() reads the stretch from the tile the party stands on, out to
-- opts.width tiles each way along its row while the next tile is walkable
-- and rolls the same group; it asserts the stretch is at least two tiles
-- (Doma's plain at camp_escaped gives two: x 179..180 on row 71) and that
-- every pairing of a stretch tile with a saved position the walk
-- can leave (any stretch tile, where its battles happen, and the live one,
-- which the first encounter reads) rolls that one group.
--
-- opts.want(group) -> bool names the pools the caller can use (a pool that
-- can deal what the test needs within its budget); plan() asserts the
-- stretch's group is one.  When the party's own row has no such stretch,
-- P.findStart(radius) names the nearest walkable tile within radius whose
-- row gives one (two or more tiles of a wanted group), for the caller to
-- walk to before plan(): camp_escaped boots on Doma's x 179..180, group 1,
-- which never deals battle_assassinate's three-body formation ("group 1
-- deals a suitable formation within the 40 draws built (worst counter
-- state: 1024)"), with group 8 a tile away at x 181..
-- (build/attempts/wt/v026-pacer/).
function M.newPacer(opts)
  opts = opts or {}
  local width, tag = opts.width or 4, opts.tag or "pace"
  local P = { group = nil }
  local pace, rolled = nil, nil
  -- the stretch of row y through x: lo, hi and the group, or nil where the
  -- tile rolls nothing
  local function stretchAt(x, y)
    local function own(xx) return M.worldEncounterGroup(xx, y, xx, y) end
    local g = M.worldPassable(x, y) and own(x) or nil
    if g == nil then return nil end
    local lo, hi = x, x
    while lo > x - width and M.worldPassable(lo - 1, y) and own(lo - 1) == g do lo = lo - 1 end
    while hi < x + width and M.worldPassable(hi + 1, y) and own(hi + 1) == g do hi = hi + 1 end
    return lo, hi, g
  end
  function P.findStart(radius)
    local x0, y0 = M.worldX(), M.worldY()
    local cands = {}
    for dy = -radius, radius do
      for dx = -radius, radius do
        local x, y = x0 + dx, y0 + dy
        local lo, hi, g = stretchAt(x, y)
        if g ~= nil and hi - lo >= 1 and (not opts.want or opts.want(g)) then
          cands[#cands + 1] = { x = x, y = y, g = g, d = math.abs(dx) + math.abs(dy) }
        end
      end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    for _, c in ipairs(cands) do
      local path = c.d > 0 and M.worldBfs(c.x, c.y) or nil
      if c.d == 0 or (path and #path > 0) then
        M.log(string.format("[%s] start: (%d,%d), group %d, %d step(s) from (%d,%d)",
          tag, c.x, c.y, c.g, c.d, x0, y0))
        return c.x, c.y
      end
    end
    M.assertEq(false, true, string.format("[%s] a reachable tile within %d of (%d,%d) on a "
      .. "stretch of two or more tiles of a wanted group", tag, radius, x0, y0))
  end
  function P.plan()
    -- the watch is registered on every plan: a retried attempt replays its
    -- body and finds the last attempt's watch made inert (lib/ot6.lua, the
    -- callback-registration note)
    rolled = nil
    local check = M.sym("CheckBattleWorld")
    emu.addMemoryCallback(function() rolled = M.worldCheckGroup() end,
      emu.callbackType.exec, check, check)
    local x0, y0 = M.worldX(), M.worldY()
    local function own(x) return M.worldEncounterGroup(x, y0, x, y0) end
    -- the stretch's seed: the party's own tile, or where it rolls nothing,
    -- the nearest tile along the row that rolls something, reached over
    -- walkable tiles that roll nothing (so no battle comes on the way)
    local s = own(x0) ~= nil and x0 or nil
    for d = 1, width do
      if s then break end
      for _, sx in ipairs({ x0 - d, x0 + d }) do
        local step, clear = sx < x0 and -1 or 1, true
        for x = x0 + step, sx, step do
          if not M.worldPassable(x, y0) or (x ~= sx and own(x) ~= nil) then clear = false end
        end
        if not s and clear and own(sx) ~= nil then s = sx end
      end
    end
    M.assertEq(s ~= nil, true, string.format("[%s] the party's tile (%d,%d) or one "
      .. "within %d along its row rolls random battles", tag, x0, y0, width))
    local g = own(s)
    local lo, hi = s, s
    x0 = s
    while lo > x0 - width and M.worldPassable(lo - 1, y0) and own(lo - 1) == g do lo = lo - 1 end
    while hi < x0 + width and M.worldPassable(hi + 1, y0) and own(hi + 1) == g do hi = hi + 1 end
    local zx, zy = M.worldZonePos()
    local groups, list = {}, {}
    for x = lo, hi do
      for z = lo, hi do
        local gg = M.worldEncounterGroup(x, y0, z, y0)
        if gg ~= nil then groups[gg] = true end
      end
      local gg = M.worldEncounterGroup(x, y0, zx, zy)
      if gg ~= nil then groups[gg] = true end
    end
    for gg in pairs(groups) do list[#list + 1] = tostring(gg) end
    table.sort(list)
    M.log(string.format("[%s] pace: row %d, x %d..%d (from x %d, saved position "
      .. "(%d,%d)); the groups it can roll: %s", tag, y0, lo, hi, x0, zx, zy,
      table.concat(list, ",")))
    M.assertEq(hi - lo >= 1, true, string.format("[%s] the row gives a stretch of "
      .. "at least two tiles that roll group %d (x %d..%d)", tag, g, lo, hi))
    M.assertEq(#list == 1 and list[1] == tostring(g), true, string.format(
      "[%s] every encounter on the stretch rolls group %d, whatever the saved "
      .. "position (rolls %s)", tag, g, table.concat(list, ",")))
    if opts.want then
      M.assertEq(opts.want(g), true, string.format("[%s] group %d is one the caller "
        .. "can use (opts.want)", tag, g))
    end
    pace = { y = y0, lo = lo, hi = hi, dir = "left" }
    P.group = g
    return P
  end
  -- the pad for one walking frame: nothing while the world is not the
  -- party's, else the stretch's current direction, turned at its ends
  function P.pad()
    assert(pace, "newPacer: pad() before plan()")
    if not M.worldMode() or not M.worldHasControl() then return {} end
    if M.worldAligned() then
      local x = M.worldX()
      if x <= pace.lo then pace.dir = "right"
      elseif x >= pace.hi then pace.dir = "left" end
    end
    return { [pace.dir] = true }
  end
  -- the stretch: its row and its two end tiles (after plan()), for a
  -- caller that walks it with its own walker (battle_statuses' worldNavTo
  -- legs, which fight with the tactical driver and care after)
  function P.ends()
    assert(pace, "newPacer: ends() before plan()")
    return pace.lo, pace.hi, pace.y
  end
  -- the group the last CheckBattleWorld rolled (nil before any)
  function P.rolled() return rolled end
  function P.assertGroup(what)
    M.assertEq(rolled, P.group, string.format("[%s] %s was dealt by group %s, "
      .. "the paced stretch's", tag, what, tostring(P.group)))
  end
  return P
end

-- ---- statuses that take a member's command (the Slot suites) -----------
-- Every status that takes away a member's control of their own turn, as
-- the battle reads them ($3ee4/$3ee5/$3ef8/$3ef9 + entity*2): the engine
-- takes the window (Death, Petrify, Zombie, Sleep, Muddle, Berserk: the
-- @0941 list M.turnDenied describes), holds the gauge under a kept window
-- (Stop, Frozen), or greys every command but Fight/Item/Magic (Imp).
-- How a person standing beside the member gives the turn back: cure =
-- "hit", a plain physical hit (CalcMaxDmg @0c45 strips Sleep and Muddle
-- from a physically damaged target); or `items`, in order, of which the
-- first the bag holds and whose ItemProp cure byte carries the bit
-- (M.statusCure) is used -- Fenix Down for Death, Soft/Remedy for
-- Petrify, Revivify/Remedy for Zombie, Green Cherry/Remedy for Imp,
-- Remedy for Berserk (whose record does not carry it in this ROM, so
-- Berserk has none); neither = only time clears it.
M.CONTROL_STATUSES = {
  { byte = 1, bit = 0x80, name = "Death",   items = { 0xF0 } },
  { byte = 1, bit = 0x40, name = "Petrify", items = { 0xF4, 0xF5 } },
  { byte = 1, bit = 0x02, name = "Zombie",  items = { 0xF1, 0xF5 } },
  { byte = 1, bit = 0x20, name = "Imp",     items = { 0xF8, 0xF5 } },
  { byte = 2, bit = 0x80, name = "Sleep",   cure = "hit" },
  { byte = 2, bit = 0x20, name = "Muddle",  cure = "hit" },
  { byte = 2, bit = 0x10, name = "Berserk", items = { 0xF5 } },
  { byte = 3, bit = 0x10, name = "Stop" },
  { byte = 4, bit = 0x02, name = "Frozen" },
}
local CONTROL_ST = { 0x3EE4, 0x3EE5, 0x3EF8, 0x3EF9 }

-- The first control-taking status a party entity (0..3) carries, as its
-- M.CONTROL_STATUSES row, or nil.  A seated member at 0 HP reads as Death.
function M.controlTaken(e)
  for _, c in ipairs(M.CONTROL_STATUSES) do
    if (M.readByte(CONTROL_ST[c.byte] + e * 2) & c.bit) ~= 0 then return c end
  end
  if M.readWord(0x3C1C + e * 2) > 0 and M.readWord(0x3BF4 + e * 2) == 0 then
    return M.CONTROL_STATUSES[1]
  end
  return nil
end

-- The control-taking statuses one attack can inflict, by name: the
-- species' special ($EF; MonsterProp+31, a status index when its low six
-- bits are under $20) or a spell (MagicProp+10..13, the four status bytes
-- it sets, unless MagicProp+4 bit 2 says it removes them).  $EE (Battle)
-- and $FE (nothing) inflict none.
local function attackControl(attack, species)
  local out = {}
  if attack == 0xEE or attack == 0xFE then return out end
  if attack == 0xEF then
    local sp = M.readRomByte((M.sym("MonsterProp") & 0x3FFFFF) + species * 32 + 31) & 0x3F
    if sp < 0x20 then
      local byte, bit = (sp >> 3) + 1, 1 << (sp & 7)
      for _, c in ipairs(M.CONTROL_STATUSES) do
        if c.byte == byte and c.bit == bit then out[#out + 1] = c.name end
      end
    end
    return out
  end
  local mp = (M.sym("MagicProp") & 0x3FFFFF) + attack * 14
  if (M.readRomByte(mp + 4) & 0x04) ~= 0 then return out end
  for _, c in ipairs(M.CONTROL_STATUSES) do
    if (M.readRomByte(mp + 9 + c.byte) & c.bit) ~= 0 then out[#out + 1] = c.name end
  end
  return out
end

-- What in a species' AI script (AIScriptPtrs / AIScript, walked with
-- M.AI_OP_LEN as M.partRoles walks it) can take a member's control:
-- { { status, attack, anyTurn, counter } ... }.  An attack inside a block
-- that opens with conditions ($FC ... up to its $FE: the Iron Fist's
-- `if_num_monsters 1 / attack BATTLE, STONE, STONE`) has anyTurn false;
-- one outside any block can come on any of the monster's turns (the Mind
-- Candy's `attack BATTLE, BATTLE, SPECIAL`, SleepSting).  The second
-- section is the retaliation script (counter true).  ifMonsters is N when
-- the block's only condition is `if_num_monsters N`: the attack is live
-- once N or fewer monsters stand (M.newSpinnerCare's lost point).
local speciesControlCache = {}
function M.speciesControl(species)
  if speciesControlCache[species] then return speciesControlCache[species] end
  local r = M.speciesControlUncached(species)
  speciesControlCache[species] = r
  return r
end
function M.speciesControlUncached(species)
  local ptrs, base = M.sym("AIScriptPtrs") & 0x3FFFFF, M.sym("AIScript") & 0x3FFFFF
  local off = M.readRomWord(ptrs + species * 2)
  local function at(i) return M.readRomByte(base + off + i) end
  local out, seen = {}, {}
  local i, section, inBlock, conds = 0, 0, false, false
  local ifMonsters, otherConds = nil, false     -- the open block's conditions
  local function add(a)
    for _, name in ipairs(attackControl(a, species)) do
      local key = string.format("%s/%02X/%s/%d", name, a, tostring(not inBlock), section)
      if not seen[key] then
        seen[key] = true
        out[#out + 1] = { status = name, attack = a, anyTurn = not inBlock, counter = section == 1,
                          ifMonsters = inBlock and not otherConds and ifMonsters or nil }
      end
    end
  end
  while section < 2 and i < M.AI_SCRIPT_MAX do
    local op = at(i)
    local len = M.AI_OP_LEN[op] or 1
    if op == 0xFC then
      if not conds then conds, inBlock, ifMonsters, otherConds = true, true, nil, false end
      -- `if_num_monsters N` (FC 13 01 N, M.partRoles' lastStand): the
      -- block runs once N or fewer monsters stand; any other condition
      -- leaves the block's trigger unmodelled (ifMonsters nil)
      if at(i + 1) == 0x13 and at(i + 2) == 0x01 then ifMonsters = at(i + 3)
      else otherConds = true end
    else
      conds = false
      if op < 0xF0 then add(op)
      elseif op == 0xF0 then add(at(i + 1)); add(at(i + 2)); add(at(i + 3))
      elseif op == 0xFE then inBlock = false
      elseif op == 0xFF then section, inBlock = section + 1, false end
    end
    i = i + len
  end
  return out
end

-- A formation judged from the ROM for a fight a member must keep their
-- turns through: suits when it has at least minBodies bodies and minHp
-- max HP among them (MonsterProp+8) and no species can take a member's
-- control on any of its turns (M.speciesControl anyTurn).  Conditional
-- sources are let through and reported; answering them is the fight's
-- (battle_slotsboot cures with M.controlTaken / M.CONTROL_STATUSES).
-- Returns suits, hp, and a description of every control source.
function M.judgeFormation(species, minBodies, minHp)
  local hp, anyTurn, srcs = 0, false, {}
  local mp = M.sym("MonsterProp") & 0x3FFFFF
  local done = {}
  for _, sp in ipairs(species) do
    hp = hp + M.readRomWord(mp + sp * 32 + 8)
    if not done[sp] then
      done[sp] = true
      for _, c in ipairs(M.speciesControl(sp)) do
        anyTurn = anyTurn or c.anyTurn
        srcs[#srcs + 1] = string.format("%03X %s via $%02X%s%s", sp, c.status, c.attack,
          c.counter and " (counter)" or "", c.anyTurn and " ANY TURN" or " (conditional)")
      end
    end
  end
  return #species >= minBodies and hp >= minHp and not anyTurn, hp, srcs
end

-- ---- the party around a spinner (the Slot suites) ----------------------
-- M.newSpinnerCare(o): the other members' windows while one member (the
-- spinner: Setzer in battle_slotsboot and battle_slots) plays a command
-- the test is about.  Nobody but the spinner attacks: the formation has
-- to stand through it.  Each window, once, picks:
--   * the spinner's control taken (M.controlTaken): a Fenix Down on him
--     for Death; an ally's plain Fight on him for Sleep or Muddle (healed
--     first when the hit could drop him: under hitFloor % of his max HP,
--     the fight driver's unmeasured unmuddle floor, a quarter); the item
--     the ROM's records say cures Petrify, Zombie, Imp or Berserk; then
--     an ally asleep or muddled gets the same hit, and a Zombied ally its
--     cure (a Revivify; #433) -- a muddled or Zombied ally's own turns are
--     the engine's to aim, at the formation or the party;
--   * else a dead member raised with a Fenix Down;
--   * else a living member under carePct % gets a Potion (a Tonic
--     without), the spinner first, else the most hurt;
--   * else Defend.
-- A window open for a member whose own control is taken (a Muddle that
-- landed as it opened) is passed on with X, as the fight driver's
-- muddled actor defers (#170).  A confirmed action is in flight until it
-- lands, 900 frames pass, or what it answered is gone or has become
-- something else (a Fight on a muddled member who then falls leaves him
-- needing a Fenix Down).
-- C.watch(what) says when the spinner's control is taken and given back,
-- and fails at once, naming it, on a status whose cure is out of reach
-- (Berserk with no Remedy; an empty bag; a hit with no ally in control
-- holding a Fight row), or one still on him o.denyMax frames after it
-- landed; a status only time clears (Stop, Frozen) is waited out within
-- that.  C.lostPoint() (below) is when a fight is no longer one the
-- test can finish; the caller checks it before C.watch.
--   o.spinner()   the spinner's party entity (0..3), or nil
--   o.name        his name for the messages (default "SETZER")
--   o.carePct, o.hitFloor, o.denyMax   (50, 25, 6000)
--   o.cureAllies  also cure an ally's taken control the same way (a Petrify
--                 with a Soft in the bag), not only the spinner's, a
--                 Zombie's and a hit's (battle_shadowpin: Inferno's arms
--                 petrify the party while it Defends)
-- C.window() plays one frame of a window that is not the spinner's own
-- spin (MENU open); C.reset() forgets the window; C.taken = { since,
-- name, n }; C.cared = { heal, raise, cure, hit }; C.partyLine().
function M.newSpinnerCare(o)
  local C = { taken = { since = nil, name = nil, n = 0 },
              cared = { heal = 0, raise = 0, cure = 0, hit = 0 } }
  local NAME = o.name or "SETZER"
  local CARE_PCT, HIT_FLOOR = o.carePct or 50, o.hitFloor or 25
  local DENY_MAX = o.denyMax or 6000
  local MENU, ACTOR, MSTATE = 0x7BCA, 0x62CA, 0x7BC2
  local TONIC, POTION, FENIX = 0xE8, 0xE9, 0xF0
  local CMD_FIGHT, CMD_ITEM = 0x00, 0x01
  local ST_CMD, ST_ITEM, ST_TGT, ST_DEF = 0x05, 0x0A, 0x38, 0x27
  local BATTINV, ITEMSCR, ITEMROW = 0x2686, 0x8947, 0x894F
  local TGTCHARS, TGTMONS = 0x7B7D, 0x7B7E
  local inFlight, W = {}, { actor = nil, n = 0 }
  local taken, cared = C.taken, C.cared
  local function chid(s) return M.readByte(0x3ED8 + s * 2) end
  local function php(s) return M.readWord(0x3BF4 + s * 2) end
  local function pmax(s) return M.readWord(0x3C1C + s * 2) end
  local function seated(s) return chid(s) ~= 0xFF and pmax(s) > 0 end
  function C.partyLine()
    local t = {}
    for s = 0, 3 do
      if seated(s) then
        local c = M.controlTaken(s)
        t[#t + 1] = string.format("%02X:%d/%d bp%d%s", chid(s), php(s), pmax(s),
          M.readByte(0x3E9C + s * 2), c and (" " .. c.name) or "")
      end
    end
    return table.concat(t, " ")
  end
  local partyLine = C.partyLine
  local function invIdx(item)
    for i = 0, 251 do
      if M.readByte(BATTINV + i * 5) == item and M.readByte(BATTINV + i * 5 + 3) > 0 then
        return i
      end
    end
  end
  local function invCount(item)
    local i = invIdx(item)
    return i and M.readByte(BATTINV + i * 5 + 3) or 0
  end
  local function cmdCell(a, cmd)
    for r = 0, 3 do
      if M.readByte(0x202E + a * 12 + r * 3) == cmd then return r end
    end
  end
  C.cmdCell = cmdCell
  function C.spinnerTaken()
    local s = o.spinner()
    return s ~= nil and M.controlTaken(s) or nil
  end
  -- the members other than `but` whose control is their own
  local function inControl(but)
    local t = {}
    for s = 0, 3 do
      if s ~= but and seated(s) and M.controlTaken(s) == nil then t[#t + 1] = s end
    end
    return t
  end
  -- the cure in reach for a control-taking status on entity e: "hit" (an
  -- ally whose control is their own and who has a Fight row), an item id
  -- the bag holds, or nil
  local function cureOf(c, e)
    if c.cure == "hit" then
      for _, s in ipairs(inControl(e)) do
        if cmdCell(s, CMD_FIGHT) then return "hit" end
      end
      return nil
    end
    if c.items == nil then return nil end
    return M.statusCure({ byte = c.byte, bit = c.bit, items = c.items,
      has = function(item) return invIdx(item) ~= nil end })
  end

  -- a seated member other than the spinner Zombied, with its cure in the
  -- bag and none in flight: the spinner's caller lets care take the window
  -- (#433: a player cures the Zombie before the spinner's turn)
  function C.allyZombie()
    local sp = o.spinner()
    for s = 0, 3 do
      local c = s ~= sp and seated(s) and M.controlTaken(s) or nil
      if c and c.name == "Zombie" and inFlight[s] == nil and cureOf(c, s) then return s end
    end
    return nil
  end

  -- The lost point (review of 3c0d68d8: h3_k9_s15, one all-target Stone
  -- muddled three members, nobody attacked the lone 333-HP Iron Fist, and
  -- the party wiped with banks of 4, 2 and 5 standing): the moment the
  -- fight stops being one the spins can be played through.  Returns why,
  -- or nil:
  --   * the spinner fell (battle_slots' rule: a fall costs that battle;
  --     raising him in it burned the bag in the fellsetzer lab);
  --   * the formation is down to a monster whose conditional control
  --     attack is now live (M.speciesControl ifMonsters: the Iron Fist's
  --     `if_num_monsters 1 / Stone` once it stands alone);
  --   * two or more members have lost control (M.controlTaken);
  --   * no member but the spinner has control left.
  -- The caller marks the battle lost to the test and ends it with Fights
  -- (C.fightOut) rather than spin into it.
  -- lo.fell = false leaves the first rule out: a caller whose spinner is
  -- cured or raised by care in the battle (battle_setzeraim; a Zombie
  -- reads 0 HP) does not lose it to his fall.
  function C.lostPoint(lo)
    local spinner = o.spinner()
    if not (lo and lo.fell == false) and spinner ~= nil and seated(spinner) and php(spinner) == 0 then
      return NAME .. " fell"
    end
    local standing, species = 0, {}
    for m = 0, 5 do
      if (M.readByte(0x3AA8 + m * 2) & 1) == 1 and M.readWord(0x3BFC + m * 2) > 0 then
        standing = standing + 1
        species[#species + 1] = M.readWord(0x57C0 + m * 2)
      end
    end
    if standing > 0 then
      for _, sp in ipairs(species) do
        if sp < 0x180 then
          for _, c in ipairs(M.speciesControl(sp)) do
            if not c.anyTurn and not c.counter and c.ifMonsters and standing <= c.ifMonsters then
              return string.format("the formation is down to %d monster(s) and $%03X's %s "
                .. "($%02X, if_num_monsters %d) is live", standing, sp, c.status, c.attack,
                c.ifMonsters)
            end
          end
        end
      end
    end
    local lostN, names = 0, {}
    for s = 0, 3 do
      local c = seated(s) and M.controlTaken(s) or nil
      if c then lostN = lostN + 1; names[#names + 1] = string.format("%02X %s", chid(s), c.name) end
    end
    if lostN >= 2 then
      return string.format("%d members have lost control (%s)", lostN, table.concat(names, ", "))
    end
    local spin = o.spinner()
    if spin ~= nil and #inControl(spin) == 0 then
      return "no member but " .. NAME .. " has control left"
    end
    return nil
  end

  local function carePlan(a)
    local actor = o.spinner()
    if C.fightingOut then
      -- the battle is lost to the test: every member with control Fights
      -- the first monster standing (C.fightOut)
      local fightCell = cmdCell(a, CMD_FIGHT)
      for m = 0, 5 do
        if fightCell and (M.readByte(0x3AA8 + m * 2) & 1) == 1 and M.readWord(0x3BFC + m * 2) > 0 then
          return { plan = "kill", mon = m, tgt = a, cell = fightCell,
                   why = string.format("the battle is lost to the test: a Fight on monster slot %d", m) }
        end
      end
      return { plan = "defend" }
    end
    for e, h in pairs(inFlight) do
      local now = M.controlTaken(e)
      if M.frame - h.f > 900 or (h.kind == "heal" and php(e) > h.hp)
         or (h.kind ~= "heal" and (now == nil or now.name ~= h.st)) then
        inFlight[e] = nil
      end
    end
    local itemCell, fightCell = cmdCell(a, CMD_ITEM), cmdCell(a, CMD_FIGHT)
    local order = { actor }
    for s = 0, 3 do if s ~= actor then order[#order + 1] = s end end
    for _, e in ipairs(order) do
      local c = seated(e) and M.controlTaken(e) or nil
      if c and e ~= a and inFlight[e] == nil and (e == actor or c.cure == "hit" or c.name == "Zombie"
         or (o.cureAllies and c.name ~= "Death")) then
        local cure = cureOf(c, e)
        if c.name == "Death" and cure and itemCell then
          return { plan = "raise", tgt = e, idx = invIdx(cure), cell = itemCell, item = cure, why = c.name }
        elseif cure == "hit" and fightCell then
          if php(e) * 100 < pmax(e) * HIT_FLOOR and itemCell then
            local item = invIdx(POTION) and POTION or (invIdx(TONIC) and TONIC or nil)
            if item then
              return { plan = "heal", tgt = e, idx = invIdx(item), cell = itemCell, item = item,
                       why = c.name .. " (healed before the hit that cures it)" }
            end
          end
          return { plan = "hit", tgt = e, cell = fightCell, why = c.name }
        elseif cure and itemCell then
          return { plan = "cure", tgt = e, idx = invIdx(cure), cell = itemCell, item = cure, why = c.name }
        end
      end
    end
    if itemCell == nil then return { plan = "defend" } end
    if invIdx(FENIX) then
      for s = 0, 3 do
        if seated(s) and php(s) == 0 and inFlight[s] == nil and s ~= a then
          return { plan = "raise", tgt = s, idx = invIdx(FENIX), cell = itemCell, item = FENIX, why = "Death" }
        end
      end
    end
    local item = invIdx(POTION) and POTION or (invIdx(TONIC) and TONIC or nil)
    if item == nil then return { plan = "defend" } end
    local pick, pickPct = nil, nil
    for s = 0, 3 do
      local pct = seated(s) and php(s) * 100 // math.max(pmax(s), 1) or 100
      if seated(s) and php(s) > 0 and pct < CARE_PCT and inFlight[s] == nil then
        if pick == nil or (s == actor) or (pick ~= actor and pct < pickPct) then
          pick, pickPct = s, pct
        end
      end
    end
    if pick then
      return { plan = "heal", tgt = pick, idx = invIdx(item), cell = itemCell, item = item, why = "HP" }
    end
    return { plan = "defend" }
  end

  function C.window()
    local a = M.readByte(ACTOR) & 3
    if W.actor ~= a then
      W.actor, W.via, W.n = a, nil, 0
      W.p = carePlan(a)
      if W.p.plan ~= "defend" then
        M.log(string.format("[care] f%d actor %d (%02X): %s slot %d (%02X)%s for %s | party %s",
          M.frame, a, chid(a), W.p.plan, W.p.tgt, chid(W.p.tgt),
          W.p.item and string.format(" with $%02X (%d in the bag)", W.p.item, invCount(W.p.item)) or "",
          W.p.why, partyLine()))
      end
    end
    W.n = W.n + 1
    local ph = W.n % 10
    local st = M.readByte(MSTATE)
    local p = W.p
    local function tap(b) M.setPad(ph < 5 and { [b] = true } or {}) end
    local own = M.controlTaken(a)
    if own then
      if W.n == 1 then
        M.log(string.format("[care] f%d actor %d (%02X)'s window is open under %s: passed on (X)",
          M.frame, a, chid(a), own.name))
      end
      if st == ST_CMD then tap("x") else tap("b") end
      return
    end
    if p.plan == "defend" then
      if st == ST_CMD then
        if M.readByte(0x3E9D + a * 2) > 0 then tap("l") else tap("right") end
      elseif st == ST_DEF then tap("a")
      elseif st == 0x0A or st == 0x30 or st == 0x16 or st == 0x24 or st == 0x0E
          or st == ST_TGT or st == 0x08 then tap("b")
      else M.setPad({}) end
      return
    end
    if st == ST_CMD then
      local cur = M.readByte(0x890F + a)
      if cur ~= p.cell then tap(cur < p.cell and "down" or "up"); return end
      if M.readByte(0x3E9D + a * 2) > 0 then tap("l"); return end   -- care goes unboosted
      W.via = (p.plan == "hit" or p.plan == "kill") and "fight" or "cmd"
      tap("a")
    elseif st == ST_ITEM and p.idx then
      local cur = M.readByte(ITEMSCR + a) + M.readByte(ITEMROW + a)
      if cur ~= p.idx then tap(cur < p.idx and "down" or "up"); return end
      W.via = "item"
      tap("a")
    elseif st == ST_TGT and p.plan == "kill" then
      -- a Fight on a monster: the cursor walked onto its slot, then A
      if W.via ~= "fight" and W.via ~= "confirmed" then tap("b"); return end
      local mons, chars = M.readByte(TGTMONS), M.readByte(TGTCHARS)
      if chars ~= 0 or mons == 0 then tap(M.battleLayout().toMonsters[1]); return end
      if mons ~= (1 << p.mon) and W.n < 120 then
        local dirs = { "down", "up", "left", "right" }
        tap(dirs[1 + ((W.n // 10) % 4)])
        return
      end
      if ph < 5 and W.via == "fight" then
        W.via = "confirmed"
        M.log(string.format("[care] f%d actor %d confirms a Fight on monster slot %d (%s)",
          M.frame, a, p.mon, p.why))
      end
      tap("a")
    elseif st == ST_TGT then
      if W.via ~= "item" and W.via ~= "fight" and W.via ~= "confirmed" then tap("b"); return end
      local chars = M.readByte(TGTCHARS)
      if M.readByte(TGTMONS) ~= 0 or chars == 0 then
        tap(M.battleLayout().toChars[1])
        return
      end
      if chars ~= (1 << p.tgt) then
        local cur = 0
        for s = 3, 0, -1 do if chars & (1 << s) ~= 0 then cur = s end end
        tap(cur < p.tgt and "down" or "up")
        return
      end
      if ph < 5 and (W.via == "item" or W.via == "fight") then
        W.via = "confirmed"
        local now = M.controlTaken(p.tgt)
        inFlight[p.tgt] = { f = M.frame, kind = p.plan, hp = php(p.tgt), st = now and now.name }
        cared[p.plan] = (cared[p.plan] or 0) + 1
        M.log(string.format("[care] f%d actor %d confirms the %s on slot %d (%s; #%d)",
          M.frame, a, p.plan == "hit" and "Fight" or p.plan, p.tgt, p.why, cared[p.plan]))
      end
      tap("a")
    elseif st == 0x30 or st == 0x16 or st == 0x24 or st == 0x27 or st == 0x0E or st == 0x08 then
      tap("b")                                  -- a window care never means to be in
    else
      M.setPad({})
    end
  end
  function C.reset() W.actor, W.p = nil, nil end
  -- Whether care has something other than a Defend for seat a's window
  -- now (M.kitBattle asks before it lets care take the window, #470).
  function C.wants(a) return carePlan(a).plan ~= "defend" end

  -- A step that ends a battle lost to the test with Fights: every window
  -- whose member has control (the spinner's included) Fights the first
  -- monster standing; a member out of control is passed on (X); pages
  -- are turned with A.  Ends when the battle does.
  function C.fightOut(tag)
    return M.withReset(M.driveUntil(function()
      if not M.battleLoadStarted() then C.fightingOut = false; return true end
      return false
    end, 30000, {
      M.call(function()
        if not C.fightingOut then
          C.fightingOut = true
          C.reset()
          M.log(string.format("[%s] f%d the party Fights the battle out | party %s", tag,
            M.frame, partyLine()))
        end
        if M.readByte(MENU) == 0 then
          C.reset()
          M.setPad(M.frame % 8 < 4 and { a = true } or {})
        else
          C.window()
        end
      end),
    }, tag .. ": the lost battle fought out"), function() C.fightingOut = false; C.reset() end)
  end

  function C.watch(what)
    local c = C.spinnerTaken()
    if c then
      if taken.since == nil then
        taken.since, taken.name, taken.n = M.frame, c.name, taken.n + 1
        M.log(string.format("[control] f%d %s: %s cannot take a command: %s (#%d) | party %s",
          M.frame, what, NAME, c.name, taken.n, partyLine()))
      end
      -- a status only time clears (Stop, Frozen: no cure row) is waited
      -- out, as a player waits, within DENY_MAX below; failing at once
      -- failed battle_jackpot's search on v029's chain on a Frozen SETZER
      -- (Dullahan's ice; build/attempts/wt/v029-shield-grants/jackpot/)
      if cureOf(c, o.spinner()) == nil and (c.cure ~= nil or c.items ~= nil) then
        error(string.format("%s: %s cannot take a command: %s, and nothing in reach "
          .. "cures it (%s)", what, NAME, c.name, c.cure == "hit"
          and "no ally with control has a Fight row" or c.items
          and "none of its cure items in the bag" or "only time clears it"), 0)
      end
      if M.frame - taken.since > DENY_MAX then
        error(string.format("%s: %s cannot take a command: %s, still %d frames after it "
          .. "landed (cures confirmed: %d hit, %d item, %d raise)", what, NAME, c.name,
          M.frame - taken.since, cared.hit, cared.cure, cared.raise), 0)
      end
    elseif taken.since ~= nil then
      M.log(string.format("[control] f%d %s: %s's %s is gone after %d frames; resuming | party %s",
        M.frame, what, NAME, taken.name, M.frame - taken.since, partyLine()))
      taken.since, taken.name = nil, nil
    end
  end
  return C
end

-- ---- reaching a formation by its pool (the Slot suites) ----------------
-- M.newEncounterDraw(opts) paces a stretch of the world row the party
-- stands on whose every tile rolls one encounter group from any saved
-- position (as battle_steal's desert), and meets encounters until the
-- pool deals a formation M.judgeFormation accepts, budgeted over every
-- counter state (M.worstCaseEncounters) from the group CheckBattleWorld
-- really rolls.  Each encounter asserts the group rolled and the word the
-- counter chose, the word captured where CheckBattleWorld stores it
-- (`sta f:$0011e0`): LoadBattleProp rewrites $11e0 in battle (a
-- CondBattle swap, and bit 15's +Rand&3), so the battle's copy is the
-- formation, not the word.  Unsuitable encounters are run from, or fought
-- out when the pack cannot be run from (M.fleeBattle's onCantRun =
-- "fight": $b1 bit 1, a pincer, or the formation's no-run bit $2f4b
-- bit 0), with field care after each.
--   opts.tag        log tag
--   opts.minBodies, opts.minHp   the M.judgeFormation floors
--   opts.maxTries   encounters built (the budget must fit; default 24)
--   opts.pace       tiles each way from the start tile (default 4)
-- D.steps() returns the step list; afterwards D.suitable, D.n (encounters
-- met), D.group, D.budget, D.msPresent (the live monster slots).
function M.newEncounterDraw(opts)
  local D = { tag = opts.tag or "draw", maxTries = opts.maxTries or 24,
              pace = opts.pace or 4, n = 0, suitable = false }
  local CBW, CBW_END = M.sym("CheckBattleWorld"), M.sym("GetVeldtBattle")
  local RNG = M.sym("RNGTbl") & 0x3FFFFF
  local armed = false
  local function arm()
    if armed then return end
    armed = true
    emu.addMemoryCallback(function() D.worldGroup = M.worldCheckGroup() end,
      emu.callbackType.exec, CBW, CBW)
    -- CheckBattleWorld's own store of the word (16-bit, so the high byte
    -- is written second); a write from anywhere else (LoadBattleProp's
    -- rewrite, an event battle) is not it.  GetVeldtBattle follows
    -- CheckBattleWorld in the ROM, so it bounds the proc.
    for _, hi in ipairs({ 0x0011E1, 0x7E11E1 }) do
      emu.addMemoryCallback(function(_, v)
        local s = emu.getState()
        local pc = (s["cpu.k"] << 16) | s["cpu.pc"]
        if pc >= CBW and pc < CBW_END then
          D.storedWord = M.readByte(0x11E0) | (v << 8)
        end
      end, emu.callbackType.write, hi, hi)
    end
  end

  function D.planPace()
    local x0, y0 = M.worldX(), M.worldY()
    local function own(x) return M.worldEncounterGroup(x, y0, x, y0) end
    local g = own(x0)
    local lo, hi = x0, x0
    while lo > x0 - D.pace and M.worldPassable(lo - 1, y0) and own(lo - 1) == g do lo = lo - 1 end
    while hi < x0 + D.pace and M.worldPassable(hi + 1, y0) and own(hi + 1) == g do hi = hi + 1 end
    local zx, zy = M.worldZonePos()
    local groups = {}
    for x = lo, hi do
      for z = lo, hi do
        local gg = M.worldEncounterGroup(x, y0, z, y0)
        if gg ~= nil then groups[gg] = true end
      end
      local gg = M.worldEncounterGroup(x, y0, zx, zy)
      if gg ~= nil then groups[gg] = true end
    end
    local list = {}
    for gg in pairs(groups) do list[#list + 1] = tostring(gg) end
    table.sort(list)
    M.log(string.format("[%s] pace: row %d, x %d..%d (start x %d, saved position "
      .. "(%d,%d)); the groups it can roll: %s", D.tag, y0, lo, hi, x0, zx, zy,
      table.concat(list, ",")))
    M.assertEq(hi - lo >= 2, true, string.format("%s: the start row gives a stretch "
      .. "of at least three tiles that roll group %s (x %d..%d)", D.tag, tostring(g), lo, hi))
    M.assertEq(#list == 1 and list[1] == tostring(g), true, string.format("%s: every "
      .. "encounter on the stretch rolls group %s, whatever the saved position (rolls %s)",
      D.tag, tostring(g), table.concat(list, ",")))
    D.row, D.lo, D.hi, D.group, D.dir = y0, lo, hi, g, "left"
  end

  function D.planDraws()
    local pool = M.encounterPool(D.group)
    local ok, any, parts = {}, {}, {}
    for slot = 1, 4 do
      ok[slot], any[slot] = true, false
      local names = {}
      for _, f in ipairs(pool[slot].formations) do
        local suits, hp, srcs = M.judgeFormation(f.species, opts.minBodies, opts.minHp)
        f.suits = suits
        ok[slot] = ok[slot] and suits
        any[slot] = any[slot] or suits
        local sp = {}
        for _, s in ipairs(f.species) do sp[#sp + 1] = string.format("%03X", s) end
        names[#names + 1] = string.format("%d [%s] %d HP%s", f.id, table.concat(sp, " "),
          hp, #srcs > 0 and (" {" .. table.concat(srcs, "; ") .. "}") or "")
      end
      parts[#parts + 1] = string.format("slot %d (%d/256, $%04X) %s%s", slot,
        pool[slot].odds, pool[slot].word, table.concat(names, ", "), ok[slot] and " SUITS" or "")
    end
    local worst, hist = M.worstCaseEncounters(function()
      return function(slot) return ok[slot] end
    end)
    M.log(string.format("[%s] budget: group %d (floor %d bodies, %d max HP, no "
      .. "control-taking attack on any turn): %s -- the worst of the 65536 "
      .. "encounter-counter states needs %d encounter(s); %.1f%% need no more than 6",
      D.tag, D.group, opts.minBodies, opts.minHp, table.concat(parts, "; "), worst,
      100 * M.encounterShare(hist, 6)))
    M.assertEq(worst <= D.maxTries, true, string.format("%s: group %d deals a "
      .. "suitable formation within the %d encounters built (worst state: %d)",
      D.tag, D.group, D.maxTries, worst))
    local a, b = M.readByte(0x1FA2), M.readByte(0x1FA3)
    local seq, lo, hi = {}, nil, nil
    for n = 1, D.maxTries do
      a = (a + 1) & 0xFF                     -- UpdateBattleGrpRng
      if a == 0 then b = (b + 0x17) & 0xFF end
      seq[n] = M.encounterSlot((M.readRomByte(RNG + a) + b) & 0xFF)
      if lo == nil and any[seq[n]] then lo = n end
      if hi == nil and ok[seq[n]] then hi = n end
    end
    D.budget, D.pool, D.seq, D.n, D.suitable = worst, pool, seq, 0, false
    M.log(string.format("[%s] the counter ($1fa2=$%02X $1fa3=$%02X) deals slots %s: "
      .. "a suitable formation at encounter %s", D.tag, M.readByte(0x1FA2),
      M.readByte(0x1FA3), table.concat(seq, ","),
      lo == hi and tostring(lo) or (tostring(lo) .. ".." .. tostring(hi))))
  end

  local function paceWalk(what)
    return M.driveUntil(function() return M.battleLoadStarted() end, 25000, {
      M.call(function()
        if not M.worldMode() or not M.worldHasControl() then M.setPad({}); return end
        if M.worldAligned() then
          local x = M.worldX()
          if x <= D.lo then D.dir = "right" elseif x >= D.hi then D.dir = "left" end
        end
        M.setPad({ [D.dir] = true })
      end),
    }, what)
  end

  local survey = M.call(function()
    D.n = D.n + 1
    local n, slot = D.n, D.seq[D.n]
    local e = D.pool[slot]
    M.assertEq(D.worldGroup, D.group, string.format("%s: encounter %d was dealt by "
      .. "group %d, the pool its budget was decoded from", D.tag, n, D.group))
    M.assertEq(D.storedWord, e.word, string.format("%s: encounter %d dealt slot %d's "
      .. "word, as the counter said (the word CheckBattleWorld stored)", D.tag, n, slot))
    D.msPresent = {}
    for m = 0, 5 do
      if M.readByte(0x3AA8 + m * 2) % 2 == 1 then D.msPresent[#D.msPresent + 1] = m end
    end
    local live = {}
    for _, s in ipairs(M.formationSpecies()) do live[#live + 1] = s.species end
    local suits, _, srcs = M.judgeFormation(live, opts.minBodies, opts.minHp)
    local mhp = 0
    for _, m in ipairs(D.msPresent) do mhp = mhp + M.readWord(0x3BFC + m * 2) end
    D.suitable = suits and #D.msPresent >= opts.minBodies and mhp >= opts.minHp
    table.sort(live)
    local romSuits = nil
    for _, f in ipairs(e.formations) do
      local sp = {}
      for _, s in ipairs(f.species) do sp[#sp + 1] = s end
      table.sort(sp)
      if table.concat(sp, ",") == table.concat(live, ",") then romSuits = f.suits end
    end
    M.log(string.format("[%s] draw %d: slot %d $%04X (battle $11e0 $%04X), %d bodies, "
      .. "%d total max HP%s -> %s", D.tag, n, slot, e.word, M.readWord(0x11E0),
      #D.msPresent, mhp, #srcs > 0 and (" {" .. table.concat(srcs, "; ") .. "}") or "",
      D.suitable and "FIGHT" or "pass"))
    M.assertEq(romSuits, D.suitable, string.format("%s: encounter %d's live formation "
      .. "is one of slot %d's, judged as the ROM's data judged it", D.tag, n, slot))
  end)

  local function attempt(n)
    return M.cond(function() return not D.suitable and n <= D.budget end, {
      M.call(function() D.storedWord = nil end),
      paceWalk(D.tag .. ": a real world encounter fires (draw " .. n .. ")"),
      M.release(),
      M.waitUntil(function() return M.battleActive() end, 900,
        D.tag .. ": battle active (draw " .. n .. ")", 30),
      M.waitFrames(240),
      survey,
      M.cond(function() return not D.suitable end, {
        M.fleeBattle(9000, { onCantRun = "fight" }),
        M.call(function()
          M.log(string.format("[%s] draw %d: %s", D.tag, n, tostring(M.fleeOutcome)))
        end),
        M.waitUntil(function()
          return M.worldMode() and M.worldHasControl()
        end, 1200, D.tag .. ": back on the plain after draw " .. n, 10),
        M.waitFrames(30),
        M.careStop(D.tag .. ": care after draw " .. n),
      }, {}),
    }, {})
  end

  function D.steps()
    local steps = {
      M.waitUntil(function() return M.worldSettled() end, 1500,
        D.tag .. ": the world map settled", 5),
      M.call(function() arm(); D.planPace(); D.planDraws() end),
    }
    for n = 1, D.maxTries do steps[#steps + 1] = attempt(n) end
    steps[#steps + 1] = M.call(function()
      M.assertEq(D.suitable, true, string.format("%s: a suitable formation was "
        .. "dealt within %d encounters, the most any encounter-counter state needs "
        .. "from group %d", D.tag, D.budget, D.group))
    end)
    return steps
  end
  return D
end

local function worldEdgeKey(x, y, dir)
  return ((y & 0xFF) * 256 + (x & 0xFF)) * 4 + DIRIDX[dir]
end

-- BFS a path from the party's current world tile (or from (sx,sy) when
-- given) to (tx,ty).  The map wraps at 256 in both axes.  `blockedEdges`
-- (keys from worldEdgeKey) prunes edges the executor has proven wrong,
-- same contract as the field bfsPath.  The node cap is 60000 rather than
-- the field's 4096, since world segments can run over 100 tiles.
-- `avoid` is a set of tiles the path must never step onto, keyed
-- (y & $FF) * 256 + (x & $FF) (M.worldAvoidSet builds one from a list);
-- the goal tile itself is exempt, as navTo's avoid list is.  It is how a
-- walk stays off terrain whose encounter pool a party cannot take (Tzen's
-- desert, the Black Drgn's pool, for a solo CELES: #255).
function M.worldBfs(tx, ty, blockedEdges, sx, sy, avoid)
  blockedEdges = blockedEdges or {}
  sx, sy = sx or M.worldX(), sy or M.worldY()
  local function key(x, y) return (y & 0xFF) * 256 + (x & 0xFF) end
  local goalKey = key(tx, ty)
  local seen = { [key(sx, sy)] = true }
  local q, qi = { { sx, sy } }, 1
  local parent = {}
  while qi <= #q do
    local x, y = q[qi][1], q[qi][2]
    qi = qi + 1
    if x == tx and y == ty then
      local dirs, k = {}, key(x, y)
      while parent[k] do
        table.insert(dirs, 1, parent[k][2])
        k = parent[k][1]
      end
      return dirs
    end
    if qi > 60000 then return nil end
    for _, dir in ipairs(DIRS) do
      if not blockedEdges[worldEdgeKey(x, y, dir)] then
        local d = DELTA[dir]
        local nx, ny = (x + d[1]) & 0xFF, (y + d[2]) & 0xFF
        local k = key(nx, ny)
        if not seen[k] and M.worldPassable(nx, ny)
           and not (avoid and avoid[k] and k ~= goalKey) then
          seen[k] = true
          parent[k] = { key(x, y), dir }
          q[#q + 1] = { nx, ny }
        end
      end
    end
  end
  return nil
end

-- A world avoid set (M.worldBfs, M.worldPathGroups, M.worldNavTo's
-- opts.avoid) from a list of { x, y } tiles.
function M.worldAvoidSet(list)
  local set = {}
  for _, t in ipairs(list or {}) do set[((t[2] & 0xFF) << 8) | (t[1] & 0xFF)] = true end
  return set
end

-- The encounter groups a world walk through `waypoints` ({ {x,y}, ... },
-- each leg the M.worldBfs path from one to the next, as the walkers plan
-- it) can roll from.  An encounter pairs the background of the tile it
-- fires on with the zone of the saved position (M.worldEncounterGroup),
-- and on the walk that position is the tile of its last battle or menu:
-- so the walk's own groups are every pairing of a zone the walk stands in
-- (waypoints and every tile stepped onto) with a background of a tile it
-- steps onto that rolls battles.  That is a superset -- a pairing needs
-- the zone's tile met before the background's, which a walk that laps
-- meets both ways -- in first-met order.
-- The second result is the ENTRY groups: pairings of the live saved
-- position's zone (where the party last battled, opened the menu or
-- entered the world, before this walk) with the walk's backgrounds, not
-- already among the first result.  Only the walk's first encounter can
-- roll from one -- that battle saves a tile on the walk -- and none can
-- when the saved position is already in one of the walk's zones.
-- Needs the world map loaded and settled (M.worldSettled: the tilemap is
-- WRAM, rebuilt after every battle).  A leg with no path raises: a walk
-- that cannot be planned has no pool.  `avoid` (M.worldAvoidSet) plans
-- each leg the way M.worldNavTo does with the same set.
function M.worldPathGroups(waypoints, avoid)
  local zones, zoneSeen, bgs, bgSeen = {}, {}, {}, {}
  local function stand(x, y)
    local z = worldZone(x, y)
    if not zoneSeen[z] then zoneSeen[z] = true; zones[#zones + 1] = z end
  end
  local function step(x, y)
    stand(x, y)
    local prop = M.worldTileProp(x, y)
    if (prop & 0x0040) ~= 0 then
      local bg = (prop >> 8) & 7
      if not bgSeen[bg] then bgSeen[bg] = true; bgs[#bgs + 1] = bg end
    end
  end
  for i = 1, #waypoints - 1 do
    local x, y = waypoints[i][1], waypoints[i][2]
    stand(x, y)
    local tx, ty = waypoints[i + 1][1], waypoints[i + 1][2]
    local dirs = M.worldBfs(tx, ty, nil, x, y, avoid)
    assert(dirs, string.format("no world path from (%d,%d) to (%d,%d)", x, y, tx, ty))
    for _, d in ipairs(dirs) do
      x, y = (x + DELTA[d][1]) & 0xFF, (y + DELTA[d][2]) & 0xFF
      step(x, y)
    end
  end
  local seen, order, entry = {}, {}, {}
  local function pair(z, into)
    for _, bg in ipairs(bgs) do
      local g = worldZoneGroup(z, bg)
      if g ~= nil and not seen[g] then seen[g] = true; into[#into + 1] = g end
    end
  end
  for _, z in ipairs(zones) do pair(z, order) end
  local zx, zy = M.worldZonePos()
  if not zoneSeen[worldZone(zx, zy)] then pair(worldZone(zx, zy), entry) end
  return order, entry
end

-- true when the world engine will accept a step this frame: on the world
-- map, no world event script ($E7 bit0, which the Figaro/Narshe gate
-- events run through), not fading out to a field map ($19), and none of
-- $E8's takeover bits: bit0 menu opening, bit5 battle pending/running (set
-- as soon as the encounter roll wins, well before battleLoadStarted's
-- HP-table signal), bit4 reload-world (the post-battle fade/init).
-- battleLoadStarted is still checked for the battle interior itself.
--
-- It also requires the world module's own interrupt handler to be the one
-- installed (M.worldNmiInstalled), as M.hasControl requires the field's.
-- Each module installs its own NMI at $1500-$1503 and the world installs
-- WorldNMI (VehicleNMI aboard) last thing before WorldMain
-- (world/init.asm InitInterruptsWorld), so every flag above can read
-- "control" while another module still owns the machine.  Measured
-- (build/attempts/wt/walker-after-menu-review/, #357): with the main menu
-- up, "f1473 menu ... wctl=true $58=00 nmi=C3138D $26=05"; after it
-- closes, true from the menu's last frame for ~35 frames while the menu's
-- NMI was still installed ("f1523 close ... wctl=true ... nmi=C3138D" to
-- "f1558 after ... nmi=EEA728"); and through a field -> world handover with
-- the field's NMI still in ("f1391 walk wm=true ... wctl=true $58=00
-- nmi=C00182"), the window in which a single poll read world (0,0) and a
-- route planned from there (#343, gen_zozo2_arrival leaving Jidoor).
local NMI_JUMP = 0x1501
local function nmiJump() return M.readWord(NMI_JUMP) | (M.readByte(NMI_JUMP + 2) << 16) end
local worldNmis
function M.worldNmiInstalled()
  worldNmis = worldNmis or { [M.sym("WorldNMI")] = true, [M.sym("VehicleNMI")] = true }
  return worldNmis[nmiJump()] == true
end
-- The menu module is the one running: its NMI is installed (menu_common.asm
-- InitInterrupts, before its first state).  $26 is the menu's state only
-- while this holds; on a map it is RAM nobody keeps, and a value the last
-- menu left there (or a battle's) reads like a menu screen (#332).
local menuNmi
function M.menuRunning()
  menuNmi = menuNmi or M.sym("MenuNMI")
  return nmiJump() == menuNmi
end
-- The main menu is up: the menu module runs and sits on its main screen.
function M.mainMenuUp() return M.readByte(0x26) == 0x05 and M.menuRunning() end

function M.worldHasControl()
  return M.worldMode()
     and M.readByte(0x0019) == 0
     and (M.readByte(0x00e7) & 0x01) == 0
     and (M.readByte(0x00e8) & 0x31) == 0
     and not M.battleLoadStarted()
     and M.worldNmiInstalled()
end

-- The world map is loaded AND faded in.  M.worldHasControl() alone reads
-- true through the first frames of the post-battle reload, while world
-- init is still decompressing the tilemap into $7F0000: measured one
-- fight and one flee into battle_levelup's grass, the tiles at x=82
-- y=50..52 read 00 00 00 on the first frame of control and their real
-- 7D 1A 1A three frames later, with the screen at brightness 0 until
-- the fade-in reaches 15 some sixty frames on (build/attempts/wt/
-- draw-budgets/lab/draw-budgets/levelup/bfswatch2_f1_r1.log, f3702 and
-- f3705).  Anything that reads the tilemap (M.worldTileProp,
-- M.worldBfs, M.worldPathGroups) wants this instead.
function M.worldSettled()
  return M.worldHasControl() and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
end

-- Step: wait until the world map has held worldSettled(), tile-aligned,
-- with a live position, for n consecutive frames (default 30).  A single
-- poll is not enough after a field -> world load: one read inside the
-- town's fade-out saw the world flags up and $E0/$E2 still 0, and the
-- route then planned from world (0,0) (gen_zozo2_arrival leaving Jidoor,
-- build/attempts/wt/chain-cut/bootstrap/NOTES.txt).
function M.waitWorldSettled(what, maxFrames, n)
  local run = 0
  n = n or 30
  return M.withReset(M.waitUntil(function()
    local ok = M.worldSettled() and M.worldAligned()
       and (M.worldX() ~= 0 or M.worldY() ~= 0)
    run = ok and run + 1 or 0
    return run >= n
  end, maxFrames or 3000, what or "world settled", 1), function() run = 0 end)
end

-- ---- the airship (the Falcon; world/ctrl.asm GetVehicleInput) ------------
-- Aboard, $11FA reads 1 and the on-foot tile cells $E0/$E2 read 0; the
-- vehicle's position is $34/$38 in 1/16 tiles (LandAirship parks it at
-- ($34 >> 4, $38 >> 4)), its heading $73 in degrees (0..359), its forward
-- speed $26 (A adds $40 a frame up to $0800, released it loses $80 a
-- frame), its turn rate $29 (signed: Left adds $20 a frame up to +$200,
-- Right subtracts, released it decays by $10 a frame toward 0).  Measured
-- from the Falcon's first control (build/attempts/wt/wor-falcon/flight/
-- probe_flight.log): heading 316 flies north-east (+55, -57 in 1/16
-- tiles over 10 frames), 220 south-east (+51, +61), so the heading as a
-- compass-free math angle (x east, y north) is $73 - 270; Left turns it
-- counter-clockwise ($73 up), Right clockwise; at full speed it covers
-- about a third of a tile a frame and coasts about three tiles to a stop.
-- B over a tile whose property byte $C2 has bit 1 clear lands it
-- (LandAirship): the party steps off on that tile and the airship is
-- parked there ($1F62/$1F63).
-- $11FA's vehicle bits are the map LOAD's (field-ram.txt: "map startup
-- flags"): a load into the airship (the Falcon's rising, a battle's
-- return) sets 1, but boarding the parked airship on foot (A on its tile,
-- world/move.asm @204e) lifts off in place with no load, and $11FA keeps
-- the on-foot load's $80 the whole flight.  What both share is the vehicle
-- engine: VehicleNMI installed and the on-foot cells $E0/$E2 at 0
-- (measured boarding at (25,160): `$11FA=80 ... E0/E2=0,0 ... nmi=EEA509
-- (W EEA728 V EEA509)`, build/attempts/wt/v027-terra-route/board/).
local AIRSHIP_VEHICLE = 0x11FA
local vehicleNmi
function M.aboardAirship()
  if not M.worldMode() then return false end
  if M.readByte(AIRSHIP_VEHICLE) == 1 then return true end
  vehicleNmi = vehicleNmi or M.sym("VehicleNMI")
  return nmiJump() == vehicleNmi and (M.readByte(AIRSHIP_VEHICLE) & 0x03) ~= 2
    and M.readByte(0x00e0) == 0 and M.readByte(0x00e2) == 0
end
-- the pilot's: aboard, the world lit, no world or vehicle event script
-- running ($E7 bits 0 and 1; a scripted flight moves the airship itself)
function M.airshipControl()
  return M.aboardAirship() and M.worldHasControl()
     and (M.readByte(0x00e7) & 0x03) == 0
     and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
end
function M.airshipPos() return M.readWord(0x34) / 16, M.readWord(0x38) / 16 end
function M.airshipTile() return (M.readWord(0x34) >> 4) & 0xFF, (M.readWord(0x38) >> 4) & 0xFF end
function M.airshipCanLand() return (M.readByte(0x00c2) & 0x02) == 0 end
-- the same bit of a tile's property word (its low byte is what the world
-- engine copies to $C2 for the tile under the vehicle)
function M.airshipCanLandAt(x, y) return (M.worldTileProp(x, y) & 0x0002) == 0 end
local function s16(v) return v >= 0x8000 and v - 0x10000 or v end
local function wrapDelta(d) return ((d + 128) % 256) - 128 end
local function wrapAngle(a) return ((a + 180) % 360) - 180 end

-- Fly the airship to world tile (tx, ty) and land it there, with the
-- buttons a pilot has: steer with Left/Right toward the target's bearing
-- (letting go early enough that the turn's own momentum, $29^2/(2*$10)/256
-- degrees, carries it onto the bearing), hold A while the bearing is ahead
-- and the target farther than the airship coasts, let it coast to a stop,
-- and, stopped short, nudge it with A presses sized to the distance left.
-- Over the target tile and stopped, B lands; the step ends on foot, the
-- world settled, on (tx, ty).  The world wraps at 256 tiles, so the
-- bearing is taken the short way round.  opts.maxFrames (default 6000).
-- opts.entersMap: the landing tile starts an event that leaves the world
-- map (LandAirship, world/init.asm: a tile whose property word has bit
-- $4000 runs VehicleEvent_03, the Phoenix Cave; bit $8000 VehicleEvent_04,
-- Kefka's Tower); the step ends once a field map holds the screen, with
-- the event still running, rather than on foot.
function M.flyTo(tx, ty, opts)
  opts = opts or {}
  local what = opts.what or string.format("fly to (%d,%d) and land", tx, ty)
  local hb, pulse, landed, presses = -600, 0, false, 0
  local bn, flown, fought, offWorld = 0, 0, false, 0
  local drv = M.fightDriverFor("flyTo", { tactical = true, boost = true, items = true, healPercent = 55 }, opts.fight)
  local function heading() return M.readWord(0x73) - 270 end
  local function pressFor()
    local x, y = M.airshipPos()
    local dx, dy = wrapDelta(tx + 0.5 - x), wrapDelta(ty + 0.5 - y)
    local d = math.sqrt(dx * dx + dy * dy)
    local speed, rate = M.readWord(0x26), s16(M.readWord(0x29))
    local bearing = math.deg(math.atan(-dy, dx))
    local err = wrapAngle(bearing - heading())
    -- where the turn's momentum alone would carry the heading
    local coast = rate * math.abs(rate) / (2 * 16 * 256)
    local resid = wrapAngle(err - coast)
    local pad = {}
    local cx, cy = M.airshipTile()
    if not (cx == tx and cy == ty) and math.abs(resid) > 2 then pad[#pad + 1] = resid > 0 and "left" or "right" end
    -- the coast at this speed: $26 / ($80 a frame) frames at a mean of half
    -- the speed, in tiles (2048 covers ~5.5/16 tile a frame)
    local stopping = (speed / 128) * (speed / 2) / 372 / 16
    if M.frame - hb >= 60 then
      hb = M.frame
      M.log(string.format("[fly] f%d (%.2f,%.2f) tile (%d,%d) -> (%d,%d): %.1f tiles, bearing %.0f, heading %d "
        .. "(err %.0f, turn %d), speed %d (coasts %.1f)%s", M.frame, x, y, cx, cy, tx, ty, d, bearing,
        M.readWord(0x73), err, rate, speed, stopping, pulse > 0 and string.format(", a nudge of %d", pulse) or ""))
    end
    if cx == tx and cy == ty and speed == 0 and math.abs(rate) == 0 then
      -- over the target and still: land (B, edge-pressed)
      if not M.airshipCanLand() then
        error(string.format("%s: (%d,%d) is not a tile the airship can land on ($C2=%02X, bit 1 set)", what,
          tx, ty, M.readByte(0x00c2)), 0)
      end
      presses = presses + 1
      return (presses % 16) < 4 and { "b" } or {}
    end
    if pulse > 0 then
      pulse = pulse - 1
      pad[#pad + 1] = "a"
      return pad
    end
    if math.abs(err) < 20 and d - stopping > 1.5 then
      pad[#pad + 1] = "a"
    elseif speed == 0 and math.abs(err) < 6 and math.abs(rate) == 0 and not (cx == tx and cy == ty) then
      -- stopped short: a nudge whose run-up and coast cover what is left
      -- (about 0.13 n^2 sixteenths for n frames of A)
      pulse = math.max(1, math.min(30, math.floor(math.sqrt(d * 16 / 0.13) + 0.5)))
    end
    return pad
  end
  return M.withReset(M.seqStep({
    M.waitUntil(function() return M.airshipControl() end, 600, what .. ": the pilot's controls", 1),
    M.call(function()
      M.assertEq(M.airshipCanLandAt(tx, ty), true, string.format("%s: (%d,%d) is a tile the airship can land on "
        .. "(its property word $%04X, bit 1 clear)", what, tx, ty, M.worldTileProp(tx, ty)))
    end),
    -- A battle in the air (the World of Ruin's Doom Gaze, formation 463,
    -- met over the sea between Thamasa and the Phoenix Cave:
    -- build/attempts/wt/v032-splitparty/lab/g1, 'battle key be90-g01CF ...
    -- map 1') is fought with the walks' driver (opts.fight reaches it), and
    -- its frames are not the flight's: opts.maxFrames bounds the flying.
    -- Doom Gaze killed in the air plays its scene on the Falcon's deck (map
    -- 17, DoomGazeDefeated: Bahamut, then back aloft) before the flight
    -- goes on: a field map with no landing pressed yet is that scene, ridden
    -- with A on its dialogs, not the landing's event (lab/swp_k5_s0: the
    -- deck read as the cave's landing and the party menu never came)
    M.driveUntil(function()
      if opts.entersMap then
        landed = presses > 0 and not M.worldMode() and (M.readWord(0x1f64) & 0x1FF) ~= 3
      else
        landed = M.worldMode() and not M.aboardAirship() and M.worldHasControl()
      end
      return landed
    end, (opts.maxFrames or 6000) + 400000, {
      M.call(function()
        bn = M.battleLoadStarted() and bn + 1 or 0
        if bn >= 3 then
          if bn == 3 then
            local w = M.formationWords()
            M.log(string.format("[fly] %s: f%d a battle in the air (%04X %04X %04X %04X)", what, M.frame, w[1], w[2],
              w[3], w[4]))
          end
          fought = true
          drv.frame()
          return
        end
        if bn > 0 then M.setPad({}); return end
        if fought then fought = false; drv.idle() end
        if not M.worldMode() then
          -- the deck scene has its own small budget (opts.offWorldFrames,
          -- default 3000; the scene and its dialogs take about 600), so a
          -- stuck one fails here rather than at the flight's 400,000
          offWorld = offWorld + 1
          if offWorld > (opts.offWorldFrames or 3000) then
            error(string.format("%s: %d frames off the world map with no landing pressed (map %d)", what, offWorld,
              M.readWord(0x1f64) & 0x1FF), 0)
          end
          M.setPad((M.dialogWaiting() and M.frame % 8 < 4) and { "a" } or {})
          return
        end
        flown = flown + 1
        if flown > (opts.maxFrames or 6000) then
          error(string.format("%s: not landed after %d frames in the air (battles excluded)", what, flown), 0)
        end
        if not M.airshipControl() then M.setPad({}); return end
        M.setPad(pressFor())
      end),
    }, what),
    M.release(),
    M.cond(function() return opts.entersMap end, {
      M.call(function()
        M.log(string.format("[fly] %s: landed on (%d,%d); the landing's event has map %d", what, tx, ty,
          M.readWord(0x1f64) & 0x1FF))
      end),
    }, {
    M.waitWorldSettled(what .. ": on foot", 1200, 30),
    M.call(function()
      M.log(string.format("[fly] %s: on foot at (%d,%d), the airship parked at (%d,%d)", what, M.worldX(),
        M.worldY(), M.readByte(0x1F62), M.readByte(0x1F63)))
      M.assertEq(M.worldX() == tx and M.worldY() == ty, true, string.format("%s: landed on (%d,%d) "
        .. "(standing on (%d,%d))", what, tx, ty, M.worldX(), M.worldY()))
    end),
    }),
  }), function() hb, pulse, landed, presses, bn, flown, fought, offWorld = -600, 0, false, 0, 0, 0, false, 0 end)
end

-- Walk to world tile (tx,ty): the field navTo's verified-step loop on
-- the world engine.  Differences:
--  * hold-through: input is read only at tile boundaries, so the walker
--    holds the planned direction continuously; a landing is verified
--    when the fractions return to zero, and only then is the next
--    direction chosen (re-plan on any mismatch, blocklist an edge whose
--    press provably never moved us)
--  * battles reload the world: the walker clears non-spared battles
--    inline (flag write + edge-A) and stalls until the reload finishes
--    (aligned + full brightness) before planning again
--  * no dialog branch: world triggers run world event scripts, not the
--    field dialog engine
--   opts.arrive    extra terminator (checked first, every frame)
--   opts.maxFrames frame budget -> error (default 20000)
--   opts.spare     formation species words never to clear by a flag write
--   opts.playBattles  end mid-walk battles by real play instead of the
--                  flag write, the same opt-in contract navTo/advanceStory
--                  carry.
--                  true    = auto-fight by edge-tapped A;
--                  "tactical" = read the live command table and use Edgar's
--                            Tools (opts.tool, default H.AUTOCROSSBOW),
--                            Sabin's Blitz, and Fight for everyone else;
--                  "flee"  = hold L+R, the engine's own run mechanic; times
--                            out on unrunnable formations.  In both cases
--                            the post-battle world reload restores the
--                            pre-battle tile with the danger counter
--                            zeroed, and the walker re-plans from it.
--   opts.fight     the tactical driver's option table, merged over the
--                  named options (M.fightDriverFor), as navTo's.
--   opts.avoid     world tiles the plan never steps onto: a list of
--                  { x, y } or a set from M.worldAvoidSet (the goal tile
--                  is exempt), or a function returning either, read at
--                  every plan (a set built from the live tilemap once the
--                  run is under way).  A tile the party is knocked onto
--                  anyway (a battle never moves it, but an event could) is
--                  left by the next plan like any other.
function M.worldNavTo(txIn, tyIn, opts)
  opts = opts or {}
  local function avoidNow()
    local a = opts.avoid
    if type(a) == "function" then a = a() end
    if a ~= nil and type(a[1]) == "table" then a = M.worldAvoidSet(a) end
    return a
  end
  local maxFrames = opts.maxFrames or 20000
  local arrive = opts.arrive
  local spareSet = {}
  for _, w in ipairs(opts.spare or {}) do spareSet[w] = true end
  -- opts.fleeSpecies: a set of formation species words (M.formationHas's
  -- own convention) to FLEE specifically while otherwise fighting
  -- tactically.  Reuses newFlee's own cap + can't-run/pincer-refusal
  -- fallback, built below whenever `tactical` is.
  -- A function is read at each battle's open (battN == 3), and every 30
  -- frames after while the battle is fought, and returns the list for that
  -- battle: a run the policy decides from the live party (gen_wor_desert's
  -- Cactrot, run from when SHADOW cannot throw, or once he falls).
  local fleeSet, fleeFrom = {}, nil
  local fleeFn = type(opts.fleeSpecies) == "function" and opts.fleeSpecies or nil
  for _, w in ipairs(fleeFn and {} or opts.fleeSpecies or {}) do fleeSet[w] = true end
  local blocked, nblocked = {}, 0
  local plan, idx = nil, 1
  local pend = nil
  local aPhase = 0
  local battN = 0
  -- opts.wipeEndsRide: a party wipe ends this ride instead of raising, for
  -- a caller that reloads and retries.  Off by default.
  local wipeSeen = false
  local wipeCheck = wipeCanary("worldNavTo", opts.wipeEndsRide)
  local tactical = (opts.playBattles == "tactical" or opts.playBattles == "flee" or opts.playBattles == "mustflee")
      and M.fightDriverFor("worldNavTo",
        { tactical = true, boost = true, items = true,
          healPercent = opts.healPercent or 55,
          bank = opts.bank, reserve = opts.reserve,
          healer = opts.healer, magic = opts.magic,
          summon = opts.summon, nuke = opts.nuke, nukeLore = opts.nukeLore,
          tool = opts.tool, blitz = opts.blitz }, opts.fight) or nil
  local flee = tactical and newFlee(opts, tactical) or nil
  -- heal-after-every-battle: see navTo's care block; same contract here,
  -- run once the post-battle world reload has fully settled
  local careD, sawBattle = nil, false
  -- No owed-care gate as navTo has (#323): a battle on the world walk's
  -- goal tile was cared for before the walk ended with or without one
  -- (field_goalcare's world arm green on main's lib and with the gate cut,
  -- build/attempts/wt/v026-field/323/goalcare_mainlib.log, r2/
  -- goalcare_mut_worldgate.log), so it was dropped as unproven.
  -- walk-budget semantics shared with navTo: battle and care frames do
  -- not charge maxFrames (see navTo's measured note); the driveUntil cap
  -- is the hard backstop.
  local walked = 0
  local hb = -600
  local function resolveT(v) return type(v) == "function" and v() or v end
  return M.withReset(M.driveUntil(function()
    if careD then return false end
    local done
    if wipeSeen then
      done = true
    elseif arrive and arrive() then
      done = true
    else
      done = M.worldX() == resolveT(txIn) and M.worldY() == resolveT(tyIn)
         and M.worldHasControl() and M.worldAligned()
    end
    if done then M.setPad({}) end
    return done
  end, maxFrames + 80000, {
    M.call(function()
      aPhase = (aPhase + 1) % 8
      if not M.battleLoadStarted() and careD == nil then
        walked = walked + 1
        if walked > maxFrames then
          error(string.format("worldNavTo: timeout after %d walk frames " ..
            "(battle and care frames excluded)%s", maxFrames,
            M.timeoutContext()), 0)
        end
      end
      if M.frame - hb >= 600 then
        hb = M.frame
        M.log(string.format("wnav f%d (%d,%d) plan=%s idx=%d blocked=%d",
          M.frame, M.worldX(), M.worldY(),
          plan and tostring(#plan) or "-", idx, nblocked))
      end
      if wipeCheck() then wipeSeen = true; M.setPad({}); return end
      -- a between-battles care stop in progress owns the pad
      if careD then
        if careD.done() then careD = nil; plan, pend = nil, nil
        else careD.frame(); return end
      end
      battN = M.battleLoadStarted() and battN + 1 or 0
      if tactical and battN == 0 then tactical.idle() end
      -- 1. battle: clear it (never a spared formation), then let the
      --    world reload run out before touching the plan again
      if battN >= 3 then
        sawBattle = true
        plan, pend = nil, nil
        -- the function is read again every 30 frames while the battle is
        -- fought (a thrower who falls mid-battle: the run starts then, its
        -- frames counted from there), and once it says run, the run holds
        if fleeFn and battN == 3 then fleeFrom = nil end
        if fleeFn and fleeFrom == nil and (battN - 3) % 30 == 0 then
          fleeSet = {}
          for _, w in ipairs(fleeFn() or {}) do fleeSet[w] = true end
          if next(fleeSet) and M.formationHas(fleeSet) then fleeFrom = battN end
        end
        if next(spareSet) and M.formationHas(spareSet) then
          M.setPad({})
          return
        end
        if wantsFlee(opts.playBattles)
           or (flee and next(fleeSet) and M.formationHas(fleeSet)) then
          flee(fleeFrom and (battN - fleeFrom + 3) or battN)
          return
        end
        if tactical then tactical.frame(); return end
        -- playBattles=true reaches here: the battle is cleared by blind
        -- A-taps, with no menu awareness, no items and no flee.
        if opts.playBattles == true and battN % 3600 == 3 then
          M.log('playBattles=true IS FIGHTING THIS BATTLE BY BLIND A-TAPS -- ' ..
            'no menus, no items, no flee.  If this step loses parties or ' ..
            'drags, convert it: playBattles="tactical" (or "mustflee" to run).')
        end
        if M.monstersPresent() > 0 and not opts.playBattles then
          for slot = 0, 5 do
            if M.readByte(0x3aa8 + slot * 2) % 2 == 1 then
              M.killbit(slot)
            end
          end
        end
        M.setPad(aPhase < 4 and { "a" } or {})
        return
      end
      -- 2. anything that is not plain walkable control: no input (the
      --    post-battle reload, world event scripts, fades)
      if battN > 0 or not M.worldHasControl() then M.setPad({}); return end
      -- 3. mid-step: the engine's latch drives it; keep the pad as-is
      if not M.worldAligned() then return end
      -- 4. the reload's own fade ends before brightness is back; a step
      --    launched into the fade works but leaves position samples one
      --    frame stale, so wait it out (getState only runs
      --    at rest, not per frame)
      if (emu.getState()["ppu.screenBrightness"] or 0) < 15 then
        M.setPad({})
        return
      end
      -- 4b. a battle just resolved and the reload has settled: recover
      --     OUTSIDE combat before walking on (heal-after-every-battle).
      --     The world menu is safe here -- careClose's world-mode
      --     debounce owns the teardown.
      if sawBattle then
        sawBattle = false
        if opts.care ~= false and not M.eventTimerLive() then
          careD = M.newCareDriver({
            threshold = opts.careThreshold or M.careThreshold or 0.65, reserve = opts.reserve,
            mpBand = opts.careMpBand or M.careMpBand,
            tag = "care after battle (worldNavTo)" })
          careD.frame()
          if not careD.done() then return end
          careD = nil
        end
      end
      local x, y = M.worldX(), M.worldY()
      -- 5. verify the landing of the last step
      if pend then
        if x == pend.tx and y == pend.ty then
          pend = nil
        elseif x == pend.x and y == pend.y then
          -- still on the start tile.  1-2 aligned frames here are normal
          -- launch latency (the pad applies at the next input poll and
          -- velocity lands the frame after); a press that has not moved
          -- us in 10 is provably refused by the engine.
          pend.stall = pend.stall + 1
          if pend.stall > 10 then
            blocked[worldEdgeKey(pend.x, pend.y, pend.dir)] = true
            nblocked = nblocked + 1
            M.log(string.format("wnav: edge (%d,%d)->%s dead; re-plan",
              pend.x, pend.y, pend.dir))
            plan, pend = nil, nil
            M.setPad({})
            return
          end
          M.setPad({ [pend.dir] = true })
          return
        else
          M.log(string.format("wnav: step (%d,%d)->%s landed (%d,%d); re-plan",
            pend.x, pend.y, pend.dir, x, y))
          plan, pend = nil, nil
        end
      end
      -- 6. (re)plan.  If the blocklist made the target unreachable,
      -- forgive it once and re-search before giving up: some world
      -- corridors run one tile wide, so a single falsely-condemned edge
      -- there would otherwise be unrecoverable, while an edge that is
      -- actually dead is re-condemned on the next pass.
      if plan and idx > #plan then plan = nil end
      if not plan then
        local avoid = avoidNow()
        plan = M.worldBfs(resolveT(txIn), resolveT(tyIn), blocked, nil, nil, avoid)
        if not plan and nblocked > 0 then
          M.log(string.format(
            "wnav: no path with %d blocked edges; amnesty + re-plan", nblocked))
          blocked, nblocked = {}, 0
          plan = M.worldBfs(resolveT(txIn), resolveT(tyIn), blocked, nil, nil, avoid)
        end
        idx = 1
        if not plan then
          error(string.format(
            "worldNavTo: no path (%d,%d)->(%d,%d) [%d edges blocklisted%s]",
            x, y, resolveT(txIn), resolveT(tyIn), nblocked,
            avoid and ", avoid set in force" or ""), 0)
        end
        M.log(string.format("wnav: planned %d steps from (%d,%d)", #plan, x, y))
        if #plan == 0 then M.setPad({}); return end
      end
      -- 7. launch the next step and hold it
      local dir = plan[idx]
      idx = idx + 1
      local d = DELTA[dir]
      pend = { x = x, y = y, dir = dir,
               tx = (x + d[1]) & 0xFF, ty = (y + d[2]) & 0xFF, stall = 0 }
      M.setPad({ [dir] = true })
    end),
  }, "worldNavTo"), function()
    -- as-built (#196): see navTo's reset; the blocklist here is per call
    blocked, nblocked, plan, idx, pend = {}, 0, nil, 1, nil
    aPhase, battN, walked, hb = 0, 0, 0, -600
    wipeSeen, careD, sawBattle = false, nil, false
  end)
end

-- --------------------------------------- timed-tilemap (phase) rooms --
-- Some rooms are two complementary tilemaps swapped on an event timer,
-- and the reachable set inside either phase alone is a dead end; the
-- crossing exists only across the swaps.  navTo cannot drive such a room
-- (every edge is legitimately dead half the time and would be
-- condemned), so this walker plans over the union graph instead.
--
-- Each swap callback rewrites the tilemap before flipping the phase
-- switches, so there is a brief window where the next phase's floor is
-- in place while its hurt triggers still read the old phase; a step taken
-- during the window lands mid-step when the switches flip and so never
-- fires the trigger.  Hurt tiles are ordinary event triggers that
-- re-enter every frame, so every press there is unconditional.  Random
-- encounters preserve the phase switches and timers across the battle
-- round-trip but rebase the dead cycle's tilemap, so the walker
-- re-snapshots and re-plans afterward.
--
-- M.phaseWalk(tx, ty, spec) returns a step that walks the party to
-- (tx,ty) across the swaps.  spec (all fields required unless noted):
--   switches   = { a = 0x01F5, b = 0x01F6 }  -- the two phase switches;
--                edges on `b` are the clock (on 385 only the four timer
--                callbacks touch $01F6, so its edges are the swap
--                instants; pick the switch with that property)
--   period     = 158            -- frames between swaps
--   region     = { w = 17, h = 16 }
--   hurt       = { a = {{x,y},...},   -- tiles that hurt while switch a
--                  b = {{x,y},...},   -- ... while switch b is on
--                  always = {{x,y},...} }
--   avoid      = { {x,y}, ... } -- optional; tiles BFS must never use
--                (e.g. the other cycle's arming triggers, which would
--                re-arm it and freeze the half being crossed)
--   windowHold = 132            -- optional; fsf to start the window hold
--   segMargin  = 24             -- optional; frames of slack a k-step
--                               -- in-phase lane needs beyond 16k
--   maxFrames, what             -- optional; driveUntil internals
--   healPercent, fight          -- optional; the encounter driver's heal
--                               -- threshold (55) and an option table
--                               -- merged over it (M.fightDriverFor)
function M.phaseWalk(tx, ty, spec)
  local swA, swB = spec.switches.a, spec.switches.b
  local PERIOD = spec.period
  local WINDOW_HOLD = spec.windowHold or (PERIOD - 26)
  local SEG_MARGIN = spec.segMargin or 24
  local W, Hh = spec.region.w, spec.region.h
  local PDIRS = { "up", "right", "down", "left" }
  local PDX = { 0, 1, 0, -1 }
  local PDY = { -1, 0, 1, 0 }

  local function swv(id)
    return (M.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1
  end
  local function tkey(x, y) return y * 256 + x end
  local hurt = { a = {}, b = {} }
  local hurtAlways = {}
  for _, t in ipairs(spec.hurt.a or {}) do hurt.a[tkey(t[1], t[2])] = true end
  for _, t in ipairs(spec.hurt.b or {}) do hurt.b[tkey(t[1], t[2])] = true end
  for _, t in ipairs(spec.hurt.always or {}) do
    hurtAlways[tkey(t[1], t[2])] = true
  end
  local avoid = {}
  for _, t in ipairs(spec.avoid or {}) do avoid[tkey(t[1], t[2])] = true end

  local function prop(x, y) return M.readByte(0x7E7600 + M.maptile(x, y)) end
  local function hpsum()
    return M.readWord(0x1609) + M.readWord(0x1609 + 37)
         + M.readWord(0x1609 + 74) + M.readWord(0x1609 + 111)
  end

  local lastB, lastFlip = nil, nil
  local grids = {}                -- ["a"|"b"] = { step = {}, walk = {} }
  local plan, idx = nil, 1
  local begunSeg = -1
  local hp0, obsStart = nil, nil
  local hb = -300
  local battN, aPhase = 0, 0

  -- Encounters are fought by the library fighter (#183: they were fled
  -- with L+R, which the no-effect watchdog now names a stall -- the
  -- gate-cave regen spent two of three attempts on it), the party is
  -- healed outside battle once it stands on a safe tile, and a wipe is
  -- named a wipe.
  local wipeCheck = wipeCanary("phaseWalk")
  local tactical = M.fightDriverFor("phaseWalk",
    { tactical = true, boost = true, items = true,
      healPercent = spec.healPercent or 55 }, spec.fight)
  local sawBattle, careD = false, nil

  local function curPhase() return swv(swB) == 1 and "b" or "a" end
  local function otherOf(p) return p == "a" and "b" or "a" end
  local function fsf() return lastFlip and (M.frame - lastFlip) or -1 end
  local function skey(x, y, di) return tkey(x, y) * 4 + di end

  local function clockTick()
    local cur = swv(swB)
    if lastB ~= nil and cur ~= lastB then lastFlip = M.frame end
    lastB = cur
  end

  local function capture(p)
    local g = { step = {}, walk = {} }
    for y = 0, Hh - 1 do
      for x = 0, W - 1 do
        if (prop(x, y) & 7) ~= 7 then g.walk[tkey(x, y)] = true end
        for di = 1, 4 do
          if M.canStep(x, y, PDIRS[di]) then g.step[skey(x, y, di)] = true end
        end
      end
    end
    grids[p] = g
    M.log(string.format("[phaseWalk] captured phase-%s grid at f%d (fsf=%d)",
      p, M.frame, fsf()))
  end

  local function buildPlan(sx, sy, sp)
    local function nk(x, y, p)
      return (p == "b" and 0x10000 or 0) + tkey(x, y)
    end
    local start = nk(sx, sy, sp)
    local seen = { [start] = true }
    local parent = {}
    local q, qi = { { sx, sy, sp } }, 1
    local goal = nil
    while qi <= #q do
      local x, y, p = q[qi][1], q[qi][2], q[qi][3]
      qi = qi + 1
      if x == tx and y == ty then goal = nk(x, y, p); break end
      local o = otherOf(p)
      local function push(nx, ny, np, item)
        if nx < 0 or nx >= W or ny < 0 or ny >= Hh then return end
        if avoid[tkey(nx, ny)] then return end
        local k = nk(nx, ny, np)
        if seen[k] then return end
        seen[k] = true
        item.tox, item.toy = nx, ny
        parent[k] = { nk(x, y, p), item }
        q[#q + 1] = { nx, ny, np }
      end
      for di = 1, 4 do                                      -- move edges
        if grids[p].step[skey(x, y, di)] then
          push(x + PDX[di], y + PDY[di], p,
            { kind = "move", dir = PDIRS[di], phase = p })
        end
      end
      local k = tkey(x, y)                                  -- flip edge
      if grids[o].walk[k] and not hurt[o][k] and not hurtAlways[k] then
        push(x, y, o, { kind = "flip", phase = o })
      end
      for di = 1, 4 do                                      -- window edges
        if grids[o].step[skey(x, y, di)] then
          push(x + PDX[di], y + PDY[di], o,
            { kind = "window", dir = PDIRS[di], phase = o })
        end
      end
    end
    if not goal then
      error(string.format("phaseWalk: no union-graph path (%d,%d,%s) -> "
        .. "(%d,%d)", sx, sy, sp, tx, ty), 0)
    end
    local items, k2 = {}, goal
    while parent[k2] do
      table.insert(items, 1, parent[k2][2])
      k2 = parent[k2][1]
    end
    local i, seg = 1, 0
    while i <= #items do
      if items[i].kind == "move" then
        seg = seg + 1
        local j = i
        while j <= #items and items[j].kind == "move"
              and items[j].phase == items[i].phase do j = j + 1 end
        for m = i, j - 1 do
          items[m].seg = seg
          items[m].segHead = (m == i)
          items[m].segLen = j - i
        end
        i = j
      else
        i = i + 1
      end
    end
    local desc = {}
    for _, it in ipairs(items) do
      desc[#desc + 1] = string.format("%s%s->(%d,%d)%s", it.kind,
        it.dir and ("[" .. it.dir .. "]") or "", it.tox, it.toy, it.phase)
    end
    M.log(string.format("[phaseWalk] plan (%d items): %s", #items,
      table.concat(desc, " ")))
    plan = items
    idx = 1
  end

  return M.withReset(M.driveUntil(function()
    return not M.battleLoadStarted()
       and M.fieldX() == tx and M.fieldY() == ty and M.tileAligned()
  end, spec.maxFrames or 30000, {
    M.call(function()
      aPhase = (aPhase + 1) % 8
      wipeCheck()
      -- a between-battles care stop in progress owns the pad
      if careD then
        if careD.done() then
          careD = nil
          -- the menu stopped the field module: observe the clock afresh
          grids, lastFlip, lastB, hp0, obsStart = {}, nil, nil, nil, nil
        else
          careD.frame(); return
        end
      end
      battN = M.battleLoadStarted() and battN + 1 or 0
      if tactical and battN == 0 then tactical.idle() end
      if battN >= 3 then
        if plan or lastFlip then
          M.log(string.format("[phaseWalk] encounter at f%d -- fighting it, "
            .. "then re-observe", M.frame))
        end
        plan, grids, lastFlip, lastB = nil, {}, nil, nil
        begunSeg, hp0, obsStart = -1, nil, nil
        sawBattle = true
        tactical.frame()
        return
      end
      if battN > 0 then M.setPad({}); return end
      clockTick()
      if hp0 == nil then hp0 = hpsum(); obsStart = M.frame end
      if hpsum() < hp0 then
        error(string.format("phaseWalk: HURT fired at (%d,%d) fsf=%d -- "
          .. "hp %d -> %d", M.fieldX(), M.fieldY(), fsf(), hp0, hpsum()), 0)
      end
      if not plan then
        -- every read below (the hurt-tile step-off's M.canStep, a grid
        -- capture) is of the map, so none is made before the party can be
        -- walked: after a battle or the care stop's menu the field reloads
        -- the map, and until then the object map is the other module's
        if not (M.hasControl() and M.tileAligned()) then M.setPad({}); return end
        -- parked on a hurt-list tile (a battle return can leave the party
        -- there): step off before observing, because a swap would hurt
        local hk = tkey(M.fieldX(), M.fieldY())
        if hurt.a[hk] or hurt.b[hk] or hurtAlways[hk] then
          local x, y = M.fieldX(), M.fieldY()
          for pass = 1, 2 do
            for di = 1, 4 do
              local nk2 = tkey(x + PDX[di], y + PDY[di])
              local safe = not hurtAlways[nk2] and not avoid[nk2]
                and (pass == 2 or (not hurt.a[nk2] and not hurt.b[nk2]))
              if safe and M.canStep(x, y, PDIRS[di]) then
                M.setPad({ [PDIRS[di]] = true })
                return
              end
            end
          end
        end
        M.setPad({})
        -- a battle just ended and the party stands on a safe tile: recover
        -- OUTSIDE combat before re-observing (heal-after-every-battle).
        -- The menu stops the field module, so the tile clock does not run
        -- under it; the clock is observed afresh once the stop is done.
        if sawBattle then
          if not (M.hasControl() and M.tileAligned()) then return end
          sawBattle = false
          if spec.care ~= false and not M.eventTimerLive() then
            careD = M.newCareDriver({
              threshold = spec.careThreshold or 0.65, reserve = spec.reserve,
              tag = "care after battle (phaseWalk)" })
            careD.frame()
            if not careD.done() then return end
            careD = nil
            grids, lastFlip, lastB, hp0, obsStart = {}, nil, nil, nil, nil
            return
          end
        end
        if lastFlip and fsf() >= 25 and fsf() <= PERIOD - 38 then
          local p = curPhase()
          if not grids[p] then capture(p) end
          if grids.a and grids.b then
            buildPlan(M.fieldX(), M.fieldY(), p)
          end
        elseif not lastFlip and M.frame - obsStart > 3 * PERIOD + 30 then
          error("phaseWalk: no clock edge observed -- is a cycle armed?", 0)
        end
        return
      end
      while plan[idx] and plan[idx].kind ~= "flip"
            and M.fieldX() == plan[idx].tox
            and M.fieldY() == plan[idx].toy do
        idx = idx + 1
      end
      local item = plan[idx]
      if not item then M.setPad({}); return end
      if M.frame - hb >= 300 then
        hb = M.frame
        M.log(string.format("[phaseWalk] f%d (%d,%d) p%s fsf=%d item %d/%d "
          .. "%s%s", M.frame, M.fieldX(), M.fieldY(), curPhase(), fsf(),
          idx, #plan, item.kind, item.dir and ("[" .. item.dir .. "]") or ""))
      end
      if item.kind == "flip" then
        if curPhase() == item.phase then idx = idx + 1 end
        M.setPad({})
        return
      end
      if item.kind == "window" then
        if fsf() >= WINDOW_HOLD
           or M.canStep(M.fieldX(), M.fieldY(), item.dir) then
          M.setPad({ [item.dir] = true })
        else
          M.setPad({})
        end
        return
      end
      if item.segHead and begunSeg ~= item.seg then
        if curPhase() ~= item.phase or fsf() < 0
           or fsf() + 16 * item.segLen + SEG_MARGIN > PERIOD then
          M.setPad({})
          return
        end
        begunSeg = item.seg
      end
      M.setPad({ [item.dir] = true })
    end),
  }, spec.what or string.format("phaseWalk (%d,%d)", tx, ty)), function()
    -- as-built (#196): observe the clock afresh and re-plan; a repeated
    -- walk must not trust the last pass's grids, flip instant or HP mark
    lastB, lastFlip, grids, plan, idx = nil, nil, {}, nil, 1
    begunSeg, hp0, obsStart, hb = -1, nil, nil, -300
    battN, aPhase, sawBattle, careD = 0, 0, false, nil
  end)
end

-- --------------------------------------------------- NPC chase-talk --
-- Talk to a wandering NPC: re-plan the approach every aligned frame
-- (BFS one step toward any neighbor of the object's live tile), face it,
-- edge A+direction; plain dialogs advanced with edge-A; stops as soon as
-- a choice list is up ($056F >= 2) so a blind A can never answer it.
--   objIdx: the NPC's object index ($10 + record order in npc_prop)
--   opts.done (optional): custom terminator; the default is
--     "a choice dialog is up and waiting"
--   opts.avoid (optional): a tile set (keys ((y<<8)|x)) the approach must
--     never route through, for one-way entrances near the chase area
function M.chaseTalk(objIdx, maxFrames, what, opts)
  opts = opts or {}
  local ph = 0
  local done = opts.done or function()
    return M.readByte(0x056f) >= 2 and M.dialogWaiting()
  end
  local function objAt(idx)
    local off = 0x29 * idx
    return M.readWord(0x086a + off) >> 4, M.readWord(0x086d + off) >> 4
  end
  -- the only closure state is the A cadence phase, so the driveUntil's own
  -- reset (its frame count) is all a repeat needs (#196)
  return M.driveUntil(done, maxFrames or 9000, {
    M.call(function()
      ph = (ph + 1) % 8
      if M.battleLoadStarted() then
        for s = 0, 5 do
          if M.readByte(0x3aa8 + s * 2) % 2 == 1 then
            M.killbit(s)
          end
        end
        M.setPad(ph < 4 and { "a" } or {})
        return
      end
      if M.readByte(0x056f) >= 2 then M.setPad({}); return end
      if M.dialogWaiting() then M.setPad(ph < 4 and { "a" } or {}); return end
      if not (M.hasControl() and M.tileAligned()) then M.setPad({}); return end
      local ox, oy = objAt(objIdx)
      local px, py = M.fieldX(), M.fieldY()
      local dx, dy = ox - px, oy - py
      if math.abs(dx) + math.abs(dy) == 1 then
        local dir
        if dx == 1 then dir = "right" elseif dx == -1 then dir = "left"
        elseif dy == 1 then dir = "down" else dir = "up" end
        M.setPad(ph < 4 and { "a", [dir] = true } or { [dir] = true })
        return
      end
      local best
      for _, c in ipairs({ { ox, oy + 1 }, { ox - 1, oy },
                           { ox + 1, oy }, { ox, oy - 1 } }) do
        local p = M.bfsPath(c[1], c[2], nil, opts.avoid)
        if p and (not best or #p < #best) then best = p end
      end
      if best and #best > 0 then
        M.setPad({ [M.movePress(best[1])] = true })
      else
        M.setPad({})
      end
    end),
  }, what or string.format("chaseTalk obj %02X", objIdx))
end

-- ------------------------------------------------------- dialog choices --
-- A multiple-choice dialog, from the field's own cells (ff6/notes/
-- field-ram.txt:396-401, src/field/text.asm):
--   $056F  option count.  Built up as the text types out (text.asm:684
--          counts the choice indicators as they are drawn), so it is final
--          only once the dialog waits for a keypress ($D3=1, dialogWaiting);
--          zeroed by the A that confirms (text.asm:425).  Battle RAM
--          scribbles it, so it is not read while a battle is up.
--   $056E  cursor row, 0-based.  Moved only while the dialog waits; the
--          $056D flag lets a held direction move it one row, so steering
--          presses are edges.  The confirm leaves it alone; the event's
--          `choice` opcode (event.asm EventCmd_b6) branches on it and only
--          then clears it, which is after the window has closed.
--   $00D0  the dialog index (event.asm EventCmd_48/4b, already & $1FFF).
-- The row the engine took is the cursor on the last frame the window was
-- up: the A that confirms is handled after the direction branch in the
-- same frame (text.asm:368-425), and no steering press lands with an A.
--
-- M.newChoice(want, opts) -> C, the per-frame half, for a rider that
-- already owns its pad (dialog paging, battles, walking):
--   want  number                       every prompt takes that row
--         function(dlg, max, n) -> row decided live (n = 1-based prompt)
--         list                         prompt n takes want[n]: a row, or
--                                      { want = row, max = count, what = }
--                                      whose max is asserted once waiting
--   opts.extra  "error" (default): a prompt past the list raises;
--               "last": it takes the list's last entry
--   opts.ready  when the window owns the pad:
--               "waiting" (default)  from $056F >= min, pad empty until the
--                                    dialog waits, then steer
--               "count"              steer from $056F >= min (presses
--                                    before the wait are ignored by the
--                                    engine; the older generators did this)
--               "pass"               only while the dialog waits
--   opts.min      option count that means a window is up (default 2)
--   opts.inBattle gate predicate (default M.battleLoadStarted); false for
--                 none
--   opts.press(ph, kind) -> bool, kind "steer" or "confirm": the pulse
--                 (default ph < opts.on, on = 4)
--   opts.onUp(n, max, entry)  once per prompt, on its first waiting frame
--   opts.tag      prefix for error messages
-- C.frame(ph) polls and, when a window owns this frame, sets the pad and
-- returns true.  C.poll() is the observation half alone (idempotent per
-- frame): every prompt that was entered and has closed logs
--   [choice] dlg $XXXX: row N of M
-- (N 0-based, M the option count) and raises if N is not the wanted row.
-- C.n (prompts entered), C.resolved, C.last = { dlg, row, max, n }, and
-- C.history, every C.last in order.
function M.newChoice(want, opts)
  opts = opts or {}
  local tag = opts.tag or "choice"
  local ready = opts.ready or "waiting"
  assert(ready == "waiting" or ready == "count" or ready == "pass",
    "newChoice: opts.ready is waiting, count or pass")
  local minRows = opts.min or 2
  local gate = opts.inBattle
  if gate == nil then gate = M.battleLoadStarted end
  local on = opts.on or 4
  local press = opts.press or function(ph) return ph < on end
  local list = type(want) == "table" and want or nil
  local extra = opts.extra or "error"
  local C = { n = 0, resolved = 0, last = nil, history = {} }
  local up, entered, checked, seen = false, false, false, nil
  local cur, max, dlg, target, entry = 0, 0, 0, nil, nil

  local function entryFor(n, m)
    if not list then return nil end
    local e = list[n]
    if e == nil and extra == "last" then e = list[#list] end
    if e == nil then
      error(string.format("%s: unexpected choice prompt #%d (%d options, dlg $%04X) " ..
        "on map %d -- the route knows of only %d", tag, n, m,
        M.readWord(0x00D0), M.mapId() & 0x1ff, #list), 0)
    end
    return type(e) == "table" and e or { want = e }
  end
  local function rowNow()
    if list then return entry.want end
    if type(want) == "function" then return want(dlg, max, C.n) end
    return want
  end

  function C.poll()
    if seen == M.frame then return end
    seen = M.frame
    local m = (gate and gate()) and 0 or M.readByte(0x056F)
    up = m >= minRows
    if up then
      cur, max, dlg = M.readByte(0x056E), m, M.readWord(0x00D0)
      local waiting = M.dialogWaiting()
      if not entered and (ready == "count" or waiting) then
        entered, checked = true, false
        C.n = C.n + 1
        entry = entryFor(C.n, m)
      end
      if entered then
        target = rowNow()
        if waiting and not checked then
          checked = true
          if entry and entry.max then
            M.assertEq(m, entry.max, string.format("%s choice #%d option count (%s)",
              tag, C.n, tostring(entry.what)))
          end
          if target < 0 or target >= m then
            error(string.format("%s: choice #%d (dlg $%04X) wants row %d of %d",
              tag, C.n, dlg, target, m), 0)
          end
          if opts.onUp then opts.onUp(C.n, m, entry) end
        end
      end
    elseif entered then
      entered = false
      C.resolved = C.resolved + 1
      C.last = { dlg = dlg, row = cur, max = max, n = C.n }
      C.history[#C.history + 1] = C.last
      M.log(string.format("[choice] dlg $%04X: row %d of %d", dlg, cur, max))
      if cur ~= target then
        error(string.format("%s: choice #%d (dlg $%04X) landed on row %d of %d, " ..
          "wanted %d", tag, C.n, dlg, cur, max, target), 0)
      end
    end
  end

  function C.frame(ph)
    C.poll()
    if not up then return false end
    if not entered or (ready ~= "count" and not M.dialogWaiting()) then
      if ready == "pass" then return false end
      M.setPad({})
      return true
    end
    if cur < target then M.setPad(press(ph, "steer") and { "down" } or {})
    elseif cur > target then M.setPad(press(ph, "steer") and { "up" } or {})
    else M.setPad(press(ph, "confirm") and { "a" } or {}) end
    return true
  end

  function C.reset()
    C.n, C.resolved, C.last, C.history = 0, 0, nil, {}
    up, entered, checked, seen = false, false, false, nil
    cur, max, dlg, target, entry = 0, 0, 0, nil, nil
  end
  return C
end

-- M.dialogChoice(want, opts): the step.  Drives until opts.done(C) (default:
-- every prompt of `want` -- #want for a list, else one -- has closed and no
-- dialog waits), steering each choice window through M.newChoice (want and
-- the opts above) and, on every other frame:
--   opts.battle(ph)  while M.battleLoadStarted(), when given
--   opts.idle(ph)    otherwise (default: edge-A while a dialog waits)
-- ph is the step's own pulse, (ph + 1) % opts.period (default 8) per frame.
-- opts.maxFrames (default 6000), opts.what.  The step carries its C as
-- step.choice, for a caller that asserts on what landed.
function M.dialogChoice(want, opts)
  opts = opts or {}
  local C = M.newChoice(want, opts)
  local period, on = opts.period or 8, opts.on or 4
  local ph = 0
  local n = type(want) == "table" and #want or 1
  local done = opts.done or function(c)
    return c.resolved >= n and not M.dialogWaiting()
  end
  local idle = opts.idle or function(p)
    M.setPad(M.dialogWaiting() and p < on and { "a" } or {})
  end
  local step = M.withReset(M.driveUntil(function()
    C.poll()
    return done(C)
  end, opts.maxFrames or 6000, {
    M.call(function()
      ph = (ph + 1) % period
      if opts.battle and M.battleLoadStarted() then opts.battle(ph); return end
      if C.frame(ph) then return end
      idle(ph)
    end),
  }, opts.what or "dialog choice"), function()
    ph = 0
    C.reset()
  end)
  step.choice = C
  return step
end

-- ------------------------------------------- levers and re-entry escapes --
-- A lever tile: one 8-frame up+A tap fires the event and the switch flips
-- at the end of it (~70 frames); holding up with A released never
-- re-fires; a second A press on a toggle tile flips it back.  So tap
-- once, hold up, and wait for the flip.  Dialogs opened by the event are
-- advanced with edge-A; a battle that fires on the tile is cleared by a
-- flag write.
function M.tapLever(swId, maxFrames, what)
  local n = 0
  local function swv(id)
    return (M.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1
  end
  return M.withReset(M.driveUntil(function() return swv(swId) == 1 end, maxFrames, {
    M.call(function()
      n = n + 1
      if M.battleLoadStarted() then
        for s = 0, 5 do
          if M.readByte(0x3aa8 + s * 2) % 2 == 1 then
            M.killbit(s)
          end
        end
        M.setPad({ "a" }); return
      end
      if M.dialogWaiting() then M.setPad(n % 8 < 4 and { "a" } or {}); return end
      M.setPad(n <= 8 and { up = true, a = true } or { up = true })
    end),
  }, what), function()
    n = 0      -- the one A tap lives in frames 1..8 of the drive (#196)
  end)
end

-- Escape a stood-on re-entry trigger tile (the re-entry-trap class: the
-- trigger re-enters every frame, hasControl never settles, and only an
-- unconditional held press leaves).  Cycles dirs 40 frames each until the
-- party tile changes and settles 10 aligned quiet frames.
function M.stepOff(dirs, maxFrames, what)
  local x0, y0, moved, calm, n = nil, nil, false, 0, 0
  return M.withReset(M.driveUntil(function()
    if not x0 then return false end
    if M.fieldX() ~= x0 or M.fieldY() ~= y0 then moved = true end
    calm = (moved and M.tileAligned() and not M.dialogWaiting()
            and not M.battleLoadStarted()) and calm + 1 or 0
    return calm >= 10
  end, maxFrames, {
    M.call(function()
      if not x0 then x0, y0 = M.fieldX(), M.fieldY() end
      if M.battleLoadStarted() then
        for s = 0, 5 do
          if M.readByte(0x3aa8 + s * 2) % 2 == 1 then
            M.killbit(s)
          end
        end
        M.setPad({ "a" }); return
      end
      if M.dialogWaiting() then M.setPad({ "a" }); return end
      if moved then M.setPad({}); return end
      n = n + 1
      M.setPad({ [dirs[((n // 40) % #dirs) + 1]] = true })
    end),
  }, what), function()
    -- the origin is re-read where the next pass stands (#196): the last
    -- pass's "moved" would otherwise end this one on its first frame
    x0, y0, moved, calm, n = nil, nil, false, 0, 0
  end)
end

-- --------------------------------------------------------- field care --
-- M.fieldCare: open the field menu and revive, cure and heal the party with
-- real presses, then close it again.  The status pass is CARE_STATUS_CURES
-- below.
--
-- ZMENUSTATE = DP $26, and the shared list cursor is DP $4B.
-- Item path: $05 main menu (Item row 0) -A-> $08 item list ($4B is the
-- inventory slot) -A-> $19 slot picked up (A on a different slot swaps
-- them, A on the same slot uses it) -A-> $70 target select ($4B is the
-- menu slot 0..3, battle order, moved by up/down only) -A-> item applied,
-- window stays on $70.  B from $08 lands on the item options window $17,
-- then $04, then out.  Refusals start the mosaic task, which writes DP $B5
-- for eight frames without clearing it; the driver watches that byte's
-- high nibble and drops the plan rather than pressing into a refusal.
--
-- Owner guideline (#152): outside battle the party heals from the BAG --
-- Tonics first, then Potions -- and a cure is cast only when the bag has
-- nothing left to offer (every healing item at its reserve floor, or
-- refused for that target).  MP is the fight's resource; a Tonic is what a
-- person drinks between fights.  (An earlier order cast first, reasoning
-- that OT6's level-up refund makes MP the cheaper resource; measured, it
-- cast Cure three times with 84 Tonics in the bag.)
--
-- Magic path: $05 (Skills row 1) -A-> $06 character select ($4B copies
-- into zSelIndex $28) -A-> $0A skills options (Magic row 1, enabled only
-- when gate byte $7A reads $20) -A-> $1A spell list ($4B = 2*row+column;
-- a spell is castable when its colour byte at $7E9E09+i reads $20) -A->
-- $3B target select (up/down only) -A-> spell lands, window stays on $3B,
-- so the driver holds a caster until they hit their MP floor rather than
-- spreading the casts around.
--
-- opts.threshold  heal a living member below this fraction of max HP
--                 (default 0.55)
-- opts.magic      allow a cure to be CAST as the fallback when the bag has
--                 nothing for a target (default true).  The bag is always
--                 tried first; set false on a step that must keep every
--                 point of MP for the fight it is walking toward, and the
--                 target goes unhealed once the bag is empty.
--                 Revival is always a Fenix Down.
-- opts.castFirst  cast a cure before reaching for the bag (default false;
--                 M.careCastFirst for a whole run): where the party's MP is
--                 bought back with Tinctures and a cure heals more per gil
--                 than the bag (the Fanatics' Tower, gen_wor_tower: no Tent
--                 or inn inside, a Potion 300 GP for 250 HP, Cure 5 MP at
--                 30 GP an MP for some 700 HP).  The bag still serves a
--                 target no cure can reach (the casters at their floor).
-- opts.mpFloor    MP a caster keeps back: a fraction of their maximum below
--                 1, an absolute number at or above it (default 0.25).  A
--                 caster drained to zero in a corridor walks into the next
--                 fight with no Cure and no attack spell, and the fight
--                 driver's own in-battle heal has nothing to spend, so the
--                 floor is not zero.
-- opts.reserve    { [itemId] = n } -- keep n of that item unspent, so a step
--                 can hold Potions back for the fight it is walking toward
-- opts.reviveBorrow  a fallen member is raised with a Fenix Down past the
--                 reserve (a care right before a boss: another party's share
--                 of a split bag is still in it; wt/v052-tg-wob2)
-- opts.mpBand     a living member under this fraction of their max MP
--                 drinks a Tincture, and another if still under (default
--                 0.25; #231, docs/design/supply.md)
-- opts.tincture   false switches the Tincture arm off (default on)
-- opts.tent       false switches the Tent arm off (default on): where the
--                 item list offers a Tent -- a save point or the world map
--                 -- one is pitched instead of the items whenever a
--                 Tincture would be due for anyone, the heals the bag
--                 would spend on the party's HP hole cost at least a
--                 Tent's own price, or the bag cannot lift a member under
--                 the threshold (#278)
-- opts.statusTent true also pitches one for a status1 bit (Petrify, Imp,
--                 Poison, Zombie, Dark) the bag holds no cure for: the
--                 Tent's rest clears it (default off)
-- opts.maxFrames  budget for the whole visit (default 24000)
-- opts.maxTries   plans to attempt before giving up (default 48)
-- opts.tag        log prefix
--
-- It is a no-op, and does not even open the menu, when nobody needs
-- anything, so a route can call it after every step and pay only where
-- something is needed.
-- Both M.fieldCare and M.setRows can be called on a field map or on the
-- overworld, and "the menu is closed and the party has control again" is a
-- different question on each: the world module has its own position and
-- control registers and every field predicate is meaningless there.
--
-- On the world map the world control/alignment registers can hold
-- stale-live values during the menu module's teardown, so a single
-- satisfying frame can be a coincidence mid-handoff; the world close is
-- therefore debounced, requiring 30 consecutive frames before it is
-- believed.  On a field map hasControl() reads false for the entire menu
-- lifetime and becomes true only once the field module is back, so the
-- first true frame is correct there and debouncing it would hang instead
-- (every B tap the close driver sends drops control for that frame).
-- careClose() below carries that split; careBackOnMap() is the raw
-- predicate it and the setRows first stage build on.
local CARE_ZM, CARE_CUR, CARE_REFUSE = 0x26, 0x4b, 0xb5
local CARE_SEL, CARE_MAGIC_SEL = 0x28, 0x99   -- zSelIndex, chosen list index
local CARE_MAGIC_GATE = 0x7a                  -- zSkillsTextColor[1] = Magic
local CARE_TONIC, CARE_POTION, CARE_FENIX = 0xE8, 0xE9, 0xF0
local CARE_ANTIDOTE, CARE_SOFT, CARE_REMEDY = 0xF2, 0xF4, 0xF5
local CARE_CURES = { 0x2D, 0x2E, 0x2F }       -- Cure, Cure 2, Cure 3
CARE_CURES.life = 0x30                         -- Life (a revive cast where no Fenix Down is free; ipairs skips it)
-- The MP side (#231, docs/design/supply.md).  A Tincture is +50 MP for
-- 1500 and works anywhere; a Tent is the whole party's both pools for
-- 1200 and works only where the item list offers it: on a save point
-- (OpenMainMenu copies the save-enable bit $1EB7.7 into $0201.7,
-- field/menu.asm:229-235, and item.asm @84f8 greys the Tent off that bit)
-- or on the world map (the world module sets the same bit; measured by
-- gen_narshe_mission's Tent stops).  Elixirs, Ethers and X-Ethers are
-- deliberately not named here: they are never the field's to spend (the
-- owner's ruling on #231; a dry caster mid-fight is the fight driver's
-- call, tools/tests/lib/ot6.lua).
local CARE_TINCTURE, CARE_TENT = 0xEB, 0xF7
-- An item's field record, read from the ROM the way the field item routine
-- reads it (docs/design/supply.md): +$13 bit 3 restores HP, bit 7 makes
-- +$14 a count of sixteenths of the maximum instead of a flat amount; the
-- price is the word at +$1C.
local function careItemByte(id, off)
  return M.readRomByte((M.sym("ItemProp") & 0x3FFFFF) + id * 30 + off)
end
local function careItemPrice(id)
  return careItemByte(id, 0x1C) | (careItemByte(id, 0x1D) << 8)
end
-- HP one use of a healing item restores on a member with this maximum
-- (0 for an item that restores none)
local function careItemHp(id, maxHp)
  local f, amt = careItemByte(id, 0x13), careItemByte(id, 0x14)
  if (f & 0x08) == 0 then return 0 end
  if (f & 0x80) ~= 0 then return maxHp * amt // 16 end
  return amt
end

-- ---- clearing a status ----
--
-- Status byte 1: $80 wound, $40 petrify, $20 imp, $10 clear, $08 magitek,
-- $04 poison, $02 zombie, $01 dark.  Soft clears petrify, Green Cherry
-- imp, Antidote poison, Revivify zombie, Eyedrop dark, Remedy any of
-- petrify/imp/poison/dark at once; each item is refused on a target not
-- carrying its bit.  Poison is the only status that walking makes worse
-- (it drains max HP/32 every step, floored at 1).
--
-- Each row is an ORDERED list of items, tried in order and skipped when
-- the bag has none of that one: the single-purpose item first, Remedy as
-- the fallback, since without it a party holding Remedies and no Antidote
-- would carry the bit for the rest of the route.
local CARE_EYEDROP, CARE_REVIVIFY = 0xF3, 0xF1
local CARE_STATUS_CURES = {
  { bit = 0x40, items = { CARE_SOFT, CARE_REMEDY }, what = "petrify" },
  { bit = 0x04, items = { CARE_ANTIDOTE, CARE_REMEDY }, what = "poison", borrow = true },
  -- Dark (blind) persists out of battle and halves a fighter's hits; the
  -- FC descent delivered LOCKE to the alcove blind with three Remedies in
  -- the bag and nothing reaching for them
  { bit = 0x01, items = { CARE_EYEDROP, CARE_REMEDY }, what = "dark" },
  { bit = 0x20, items = { 0xF8, CARE_REMEDY }, what = "imp", borrow = true },   -- Green Cherry, else Remedy
  -- Zombie persists too, and Remedy's mask ($65, item.asm @8bb2) leaves it,
  -- so Revivify is the one field cure.  A zombied member walks into the
  -- next fight attacking the party, and the fight driver's raise rule spent
  -- eight Fenix Downs on two of them at the Vector crash site (#220)
  { bit = 0x02, items = { CARE_REVIVIFY }, what = "zombie" },
}
local MAGIC_LIST, MAGIC_COLOUR = 0x7E9D89, 0x7E9E09

-- The menu screens the drive can be parked on.  Every other value of $26 is
-- a fade ($00/$01/$02) or a one-frame init ($03/$04/$07/$09/$3A/$3C/$6F/$77)
-- that resolves on its own, and pressing anything during one is how a drive
-- loses a button.  Two things read this: the router presses B on any
-- screen that is not on the current plan's path, and the close predicate
-- treats "not on any of these" as the menu no longer being up.
local CARE_SCREENS = {
  [0x05] = "main", [0x06] = "char select", [0x08] = "item list",
  [0x0A] = "skills", [0x17] = "item options", [0x18] = "rare items",
  [0x19] = "item picked up", [0x1A] = "spell list",
  [0x3B] = "magic target", [0x3D] = "magic target (all)",
  [0x64] = "item details", [0x70] = "item target",
}

local function careBackOnMap()
  if M.worldMode() then return M.worldHasControl() and M.worldAligned() end
  return M.hasControl() and M.tileAligned()
end

-- careClose: the close predicate a care/rows drive waits on.  One
-- closure, deciding world vs field at runtime every frame (the step
-- table is built before H.run starts, so the mode cannot be resolved
-- when this is called).
--
--   World -> debounced (30 consecutive true frames) plus the
--   ZMENUSTATE-still-a-menu guard: the world menu module keeps $26 at
--   05 through the half-close, so a single satisfying frame can be a
--   stale-live coincidence mid-handoff, which is the bug this guard
--   exists for.
--   Field -> raw single frame plus the caller's own ZM guard: on the
--   field the control flags (M.fieldControl) read false for the entire
--   menu lifetime and become true when the field module is back, so the
--   first true frame is correct.  That is before the map has reloaded:
--   the next menu may open through the reload (a held X is read on the
--   field's first live frame), and the step runner's reload gate holds
--   anything else (M.menuStep).  Debouncing it hangs instead (every
--   B tap the close driver sends drops control for a frame; 4-of-12
--   tapping never leaves 30 clean frames in a row).
local function careClose(zmExtra)
  local calm = 0
  return function()
    if M.worldMode() then
      local zm = M.readByte(0x26)
      local ok = M.worldHasControl() and M.worldAligned()
             and not CARE_SCREENS[zm]
      calm = ok and calm + 1 or 0
      return calm >= 30
    end
    return M.fieldControl() and M.tileAligned()
       and (zmExtra == nil or zmExtra())
  end
end

-- The equip helpers' settle and back-out checks (M.equipEsper,
-- M.equipWeapon, M.equipKit, M.emptyEquip): on a field map, the field
-- module's own control, true the first frame the field is back
-- (M.hasControl, what these helpers always waited on); on the world map,
-- careClose's debounced world reading.  M.hasControl reads the field
-- party object, which the world map never hands back: measured on the
-- wor-start-v1 landing (build/attempts/wt/wor-tzen-door/lab/lab_kit.log),
-- `MADUIN -> CELES: verified: char 6 (pos 0) wears $06` and then "timeout
-- after 1200 frames driving toward MADUIN -> CELES: back out" with the
-- world map back under the menu.  menuBack() builds a fresh predicate per
-- step (careClose's world half counts calm frames); menuHome() is the
-- undebounced "the map has control" a session waits on before it opens.
--
-- On the field both read the control flags alone (M.fieldControl), not
-- the loaded map: a session closes, and the next one opens, through the
-- map reload, as a person holding X does; the gain is about 24 frames a
-- round trip (the IAF deck's between-wave kit, gen_fc_landing:
-- build/attempts/wt/walker-after-menu/merge-898a7e06/).  The helpers are
-- menu steps (M.menuStep, the end of this file), so nothing but another
-- menu starts after one before the map is loaded.
local function menuBack()
  local worldClosed = careClose()
  return function()
    if M.worldMode() then return worldClosed() end
    return M.fieldControl()
  end
end
local function menuHome()
  if M.worldMode() then return M.worldHasControl() and M.worldAligned() end
  return M.fieldControl()
end

-- The menu takes no input while zWaitCounter ($20) runs: WaitFrame
-- (menu_common.asm) clears the newly-pressed bits z08/z0a every frame the
-- counter is nonzero, after UpdateCtrlMenu has already moved the edge into
-- z0c, so a press polled then is consumed and lost.  A list scroll sets the
-- counter (TextScrollTask_02, item.asm: 3 frames) together with
-- zTextScrollRate ($41-$42), which it clears only once the counter is 0.
-- Measured on the relic list at wor_sabin: the 9th down scrolled the list,
-- the A held at f4289-f4290 was polled at f4290 with $41 = $04, z08 read
-- 0000 beside z04 = 0080, and the list stayed open on the Back Guard until
-- the 300-frame wait ran out (build/attempts/wt/walker-after-menu/
-- merge-1769662a/sabin/).  Both read 0: the next press is read.
function M.menuListSettled() return M.readWord(0x20) == 0 and M.readWord(0x41) == 0 end

-- M.confirmA: a step that presses A on a menu cursor on the first frame the
-- cursor is on its target and the menu takes input (onTarget() and
-- M.menuListSettled()), then watches for the press to take (accepted()),
-- and presses again if it did not within `window` frames (default 30), up
-- to opts.tries presses (default 4) before it raises.  The list helpers'
-- single-press confirms go through it: equipWeapon, equipKit, equipEsper,
-- emptyEquip and saveGame's Save row; the care kernel, bagArrange, setRows,
-- buyItem and saveGame's slot confirm re-press on a cadence until the
-- screen moves.
function M.confirmA(label, onTarget, accepted, opts)
  opts = opts or {}
  local tries, maxTries, window = 0, opts.tries or 4, opts.window or 30
  local phase, n = "settle", 0
  local function reset() tries, phase, n = 0, "settle", 0 end
  return M.withReset(M.driveUntil(function()
    if accepted() then M.setPad({}); return true end
    return false
  end, opts.maxFrames or 1200, {
    M.call(function()
      if phase == "settle" then
        if not (onTarget() and M.menuListSettled()) then M.setPad({}); return end
        if tries >= maxTries then
          error(string.format("%s: %d A presses on the target were not taken", label, tries), 0)
        end
        tries = tries + 1
        if tries > 1 then
          M.log(string.format("[confirm] %s: the A was not taken; press %d", label, tries))
        end
        -- pressed on this frame, the one that read the menu ready
        M.setPad({ "a" })
        phase, n = "press", 1
      elseif phase == "press" then
        n = n + 1
        M.setPad(n <= 2 and { "a" } or {})
        if n > 2 then phase, n = "wait", 0 end
      else                                   -- "wait": give the press its frames
        n = n + 1
        M.setPad({})
        if n >= window then phase, n = "settle", 0 end
      end
    end),
  }, label), reset)
end

function M.charHp(c) return M.readWord(0x1600 + 37 * c + 9) end

-- M.calcMaxHpMp: unpack one of the two `bbnnnnnn nnnnnnnn` words in a
-- character record into the effective maximum the menu draws and every
-- can-I-use-this check compares against.  The top two bits are a boost
-- code (0 +0%, 1 +25%, 2 +50%, 3 +12.5%) and the rest is the base.
-- `cap` is 9999 for max HP, 999 for max MP.
function M.calcMaxHpMp(w, cap)
  local base, code = w & 0x3fff, w >> 14
  local add = ({ [0] = 0, [1] = base // 4, [2] = base // 2,
                 [3] = base // 8 })[code]
  local v = base + add
  return v > cap and cap or v
end

function M.charMaxHp(c)
  return M.calcMaxHpMp(M.readWord(0x1600 + 37 * c + 11), 9999)
end

function M.charMp(c) return M.readWord(0x1600 + 37 * c + 13) end
function M.charMaxMp(c)
  return M.calcMaxHpMp(M.readWord(0x1600 + 37 * c + 15), 999)
end

-- Status byte 1: $80 wound, $40 petrify, $02 zombie (item.asm:2244,
-- ff6/notes/field-ram.txt:901-909).  `& $C2 == 0` is the gate both
-- CheckCanUseItem (item.asm:2249-2258) and CheckSkillValid
-- (field_menu.asm:722-731) apply, so it decides both "can be healed" and
-- "can be picked for Skills".
function M.charStatus1(c) return M.readByte(0x1600 + 37 * c + 20) end

-- The learn array is indexed by ACTOR, the byte at the top of the character
-- record, not by the character id (skills.asm:1030-1044).  They agree for
-- the World of Balance roster and stop agreeing later, so read it.
function M.charActor(c) return M.readByte(0x1600 + 37 * c) end

-- Can this character cast the spell from the field Magic menu?  $FF in the
-- learned table is permanent knowledge; an equipped esper's GenjuProp
-- spell ids are also live while worn, matching the battle list.  Read both
-- sources exactly as the game does so fieldCare will spend that granted MP
-- before drinking from the bag.  Unequipping removes the second source and
-- never writes the first.
function M.knowsSpell(c, spell)
  local actor = M.charActor(c)
  if M.readByte(0x1A6E + 54 * actor + spell) == 0xFF then return true end
  -- `c` selects the roster record; `actor` selects the learned table.  They
  -- agree in the World of Balance and are not an ABI synonym later.
  if M.itemGrants(c, spell) then return true end
  local esper = M.readByte(0x1600 + 37 * c + 0x1E)
  if esper >= 0x80 then return false end
  local row = (M.sym("GenjuProp") & 0x3FFFFF) + 11 * esper
  for _, off in ipairs({ 1, 3, 5, 7, 9 }) do
    if M.readRomByte(row + off) == spell then return true end
  end
  return false
end

-- Whether an item record `c` wears grants `spell` while worn, as the ROM's
-- Ot6ItemGrantTbl says ((item, spell) pairs ended by $ff; Ot6ItemGrants,
-- battle/ot6_progression.asm, #431): the elemental shields' Fire, Ice and
-- Bolt.  Absent from a ROM that predates the table: no item grants.
function M.itemGrants(c, spell)
  local ok, tbl = pcall(function() return M.sym("Ot6ItemGrantTbl") end)
  if not ok or not tbl then return false end
  tbl = tbl & 0x3FFFFF
  for k = 0, 63 do
    local item = M.readRomByte(tbl + 2 * k)
    if item == 0xFF then return false end
    if M.readRomByte(tbl + 2 * k + 1) == spell then
      for s = 0x1F, 0x24 do
        if M.readByte(0x1600 + 37 * c + s) == item then return true end
      end
    end
  end
  return false
end

-- MP cost of a spell, read from the ROM's own table (MagicProp+5).  The
-- field menu halves it for a Gold Hairpin or flattens it to 1 for an
-- Economizer; those two relics are not modelled here, so this over-states
-- the price for a character wearing one, which errs toward drinking a
-- Tonic when a cast would have been free.
function M.spellMpCost(spell)
  return M.readRomByte((M.sym("MagicProp") & 0x3fffff) + 14 * spell + 5)
end

function M.partyMembers()
  local out = {}
  for c = 0, 15 do
    if (M.readByte(0x1850 + c) & 0x07) ~= 0 then out[#out + 1] = c end
  end
  return out
end

-- ------------------------------------------------- the exit contract ------
-- A party member is "standing" (fit to ship in a saved fixture) when:
--   dead:       HP 0, or wound in status 1
--   petrified
--   or zombie:  the other two bits of $C2, the mask the game itself
--               applies when it asks whether a character can be healed or
--               picked for Skills
--   near fatal: HP at or below max HP / 8, the game's own threshold for
--               setting near-fatal status
--   poisoned:   $04 in status 1; DoPoisonDmg drains max HP/32 every step,
--               floored at 1, so a poisoned character arrives at any walk's
--               end at 1 HP regardless of what the record reads now
-- This is the FLOOR, not a readiness bar; some generators assert more
-- (e.g. half HP at their exits).
-- $C6, not $C2: the game's own can-be-healed mask is $C2 (wound, petrify,
-- zombie), and stays $C2 everywhere this file asks the game's own
-- question, because the menu serves a poisoned character perfectly well.
-- The exit contract asks a different question and poison fails it.
function M.standing(c)
  local hp, mx = M.charHp(c), M.charMaxHp(c)
  return hp > 0 and (M.charStatus1(c) & 0xC6) == 0 and hp > (mx >> 3)
end

-- Assert it for everyone assigned to a party, with the numbers in the
-- message so a failure names the casualty instead of just failing.  During
-- the three-scenario split that is all three parties at once rather than
-- only the one being steered, which is intended: a party queued behind the
-- same fight ships in the same fixture.
function M.assertPartyStanding(tag)
  for _, c in ipairs(M.partyMembers()) do
    M.assertEq(M.standing(c), true, string.format(
      "%s: char %d is on their feet (%d/%d hp, near fatal at or below %d, "
      .. "status1 %02X%s)", tag, c, M.charHp(c), M.charMaxHp(c),
      M.charMaxHp(c) >> 3, M.charStatus1(c),
      (M.charStatus1(c) & 0x04) ~= 0
        and " -- POISONED, and every step drains max/32" or ""))
  end
end

function M.invSlotOf(id)
  for i = 0, 255 do
    if M.readByte(0x1869 + i) == id and M.readByte(0x1969 + i) > 0 then
      return i
    end
  end
  return nil
end

function M.invCountOf(id)
  local s = M.invSlotOf(id)
  return s and M.readByte(0x1969 + s) or 0
end

-- Is treasure bit N (0..511, the global index audit_chests reports) set?
-- $1E40 is the 64-byte treasure bitfield (field-ram.txt:1035); the bit is
-- the unit the game tracks, so duplicate map copies share one.
function M.chestOpen(bit)
  return (M.readByte(0x1E40 + (bit >> 3)) & (1 << (bit & 7))) ~= 0
end

-- M.openChest: open one treasure chest through the real field interaction.
-- navTo the stand tile, face the chest (a short held press against its
-- solid tile turns without stepping), edge-A until the "Received!" dialog
-- answers (held directions starve CheckNPCs, so edge presses only),
-- dismiss it, and assert the game's own record -- the treasure bit.
--
-- Idempotent on the bit: duplicate map copies share one bit and different
-- contents, so a chest already opened -- including its twin on a copy map
-- -- is a logged no-op rather than a timeout against a chest that will
-- never answer.
--
--   H.openChest{ stand = {65,29}, face = "up", bit = 11,
--                what = "Fenix Down", item = 0xF0,     -- item: optional
--                nav = { playBattles = "flee" } }      -- navTo overrides
--
-- `item` adds a bag-delta assertion; gil and empty chests assert the bit
-- alone (the gil counter and the empty dialog are logged, not asserted).
function M.openChest(o)
  local tag = string.format("chest bit %d (%s)", o.bit, o.what or "?")
  local before
  local aPh = 0
  local nav = { maxFrames = 15000, playBattles = "tactical" }
  for k, v in pairs(o.nav or {}) do nav[k] = v end
  -- The turn is closed-loop: hold the direction until the facing byte
  -- ($087F,y) reads back the wanted value (a short fixed press can fail to
  -- set the byte at all).  The facing tile is the chest, which is solid,
  -- so the held direction can press but never step.
  local FACE_VAL = { up = 0, right = 1, down = 2, left = 3 }
  return M.cond(function()
    if M.chestOpen(o.bit) then
      M.log(string.format("[chest] %s: already open (shared bit or rerun), "
        .. "skipping", tag))
      return false
    end
    return true
  end, {
    M.navTo(o.stand[1], o.stand[2], nav),
    M.call(function()
      before = o.item and M.invCountOf(o.item) or nil
    end),
    M.driveUntil(function()
      return M.readByte(0x087f + M.readWord(0x0803)) == FACE_VAL[o.face]
    end, 300, {
      M.call(function() M.setPad({ [o.face] = true }) end),
    }, tag .. ": faced " .. o.face),
    M.release(), M.waitFrames(4),
    -- The answer is the BIT, not the dialog.  CheckTreasure sets the
    -- treasure bit and gives the item BEFORE it launches the "Received!"
    -- dialog event, and an A press still held when that dialog opens
    -- confirms it the same frame it appears -- this loop's own 4-on/8-off
    -- cadence can flash the dialog through faster than any per-frame
    -- dialogWaiting() sample can see it.  So accept either signal.
    M.driveUntil(function()
      return M.dialogWaiting() or M.chestOpen(o.bit)
    end, 6000, {
      M.call(function()
        aPh = (aPh + 1) % 12
        M.setPad(aPh < 4 and { a = true } or {})
      end),
    }, tag .. ": the chest answered"),
    -- The bit lands BEFORE the dialog event launches, so when the
    -- bit ended the wait above, the Received! window may still be a
    -- few frames out.  Linger at least 90 frames, dismissing whatever
    -- appears -- returning with a dialog pending starves the next step.
    (function()
      local dt = 0
      return M.withReset(M.driveUntil(function()
        dt = dt + 1
        return dt >= 90 and not M.dialogWaiting()
      end, 600, {
        M.call(function()
          aPh = (aPh + 1) % 8
          M.setPad(M.dialogWaiting() and aPh < 4 and { a = true } or {})
        end),
      }, tag .. ": dialog dismissed"), function() dt = 0 end)   -- the linger is per pass (#196)
    end)(),
    M.call(function()
      M.setPad({})
      M.assertEq(M.chestOpen(o.bit), true, tag .. ": treasure bit set")
      if o.item then
        local now = M.invCountOf(o.item)
        M.assertEq(now, before + 1,
          string.format("%s: bag %d -> %d of item $%02X", tag, before, now,
            o.item))
      end
      M.log(string.format("[chest] %s: OPENED", tag))
    end),
  }, {})
end

-- The shop table (#191).  ShopProp is shop_prop.dat spliced at shop.asm:
-- 128 records of 9 bytes, byte 0 = shop type in bits 0-2 (1 Weapon, 2
-- Armor, 3 Item, 4 Relics, 5 Vendor: ShopTypeTextTbl, shop.asm:1816-1822)
-- and the price adjustment in bits 3-5, bytes 1-8 = the eight rows' item
-- ids, $FF = empty.  The shop event command $9b parks the shop number at
-- $0201 (w0201, shop.asm:1794: DrawShopTypeText multiplies it by 9 into the
-- record), and the buy list is drawn from that record, row r's id landing
-- at $7E9D89+r (shop.asm:819-821).  So the ROM table says which row an
-- item is on, and the drawn list says what the menu actually put there.
local SHOP_TYPES = { [1] = "Weapon", [2] = "Armor", [3] = "Item",
                     [4] = "Relics", [5] = "Vendor" }
local SHOP_REC, SHOP_LIST = 9, 0x9D89
local function shopProp() return M.sym("ShopProp") & 0x3FFFFF end

-- the shop number the open counter parked at $0201
function M.shopId() return M.readByte(0x0201) end

-- the shop's type code (byte 0 & 7) and its name
function M.shopType(shop)
  local t = M.readRomByte(shopProp() + shop * SHOP_REC) & 0x07
  return t, SHOP_TYPES[t] or string.format("type %d", t)
end

-- the eight rows' item ids from the ROM table (nil for an empty $FF row)
function M.shopStock(shop)
  local rows = {}
  for r = 0, 7 do
    local id = M.readRomByte(shopProp() + shop * SHOP_REC + 1 + r)
    if id ~= 0xFF then rows[r] = id end
  end
  return rows
end

-- the row (0..7) shop `shop` sells item `id` on, or nil
function M.shopRowOf(shop, id)
  for r = 0, 7 do
    if M.readRomByte(shopProp() + shop * SHOP_REC + 1 + r) == id then return r end
  end
  return nil
end

local function shopStockText(shop)
  local out = {}
  for r = 0, 7 do
    local id = M.readRomByte(shopProp() + shop * SHOP_REC + 1 + r)
    out[#out + 1] = id == 0xFF and "--" or string.format("$%02X", id)
  end
  return table.concat(out, " ")
end

-- M.buyItem: buy `qtyFn()` more of item `id`, closed-loop, with the shop
-- already open at its options window (menu state $25).
--
--  * The row is the ROM shop table's, for the shop the counter opened
--    ($0201), resolved on the first frame; a caller that still passes one
--    (the old signature, kept) has it checked against the table, and a
--    wrong row is a failure before any money moves rather than a silent
--    purchase of whatever sat on that row.  `row` may be nil, or the
--    argument omitted altogether: M.buyItem(id, qtyFn, name).  `qtyFn`
--    may be a plain count.
--  * Before the confirm the drawn list is read too ($7E9D89+row must hold
--    the item), and the purchase line logs shop, type, row and id from
--    both sources.
--  * The list cursor row (DP $4E) and the quantity (zSelIndex, DP $28) are
--    read and steered, never press-counted, because menu direction holds
--    auto-repeat.  Widget deltas: right +1, left -1, up +10, down -10,
--    gil-clamped by the handler.
--  * The clamp reports how much gil is available: steering toward a
--    quantity the gil cannot cover pins qty at the affordable maximum.
--    After 240 frames with the quantity unmoving against the clamp, the
--    clamped qty is accepted and logged.  Order the buys so the marginal
--    item comes last and a small purse shorts it rather than the
--    essentials.
--  * Purchases are verified after the shop closes; mid-menu inventory
--    reads are wrong (the field bag does not update until the shop hands
--    RAM back).
function M.buyItem(id, row, qtyFn, name)
  if type(row) == "function" or type(row) == "string"
     or (type(row) == "number" and type(qtyFn) == "string") then
    -- the (id, qtyFn, name) form: no row asked for
    row, qtyFn, name = nil, row, qtyFn
  end
  if type(qtyFn) == "number" then
    local n = qtyFn
    qtyFn = function() return n end
  end
  name = name or string.format("item $%02X", id)
  local askedRow = row
  local phase = 0
  local seen27, bought = false, false
  local want = nil
  local lastQty, stall = nil, 0
  local shop, typeName, gil0, drawnOk = nil, nil, nil, false
  return M.withReset(M.driveUntil(function() return bought end, 20000, {
    M.call(function()
      phase = (phase + 1) % 8
      local st = M.readByte(0x0026)
      if want == nil then
        -- The row comes from the ROM table for the shop the counter opened
        -- (the shop event parked its number at $0201 before the options
        -- window came up), so a caller cannot buy the wrong thing by
        -- miscounting rows; a row it still passes is checked, not trusted.
        shop = M.shopId()
        local _
        _, typeName = M.shopType(shop)
        local romRow = M.shopRowOf(shop, id)
        if romRow == nil then
          error(string.format("[shop] %s: shop %d (%s) does not sell item $%02X " ..
            "-- its rows are %s", name, shop, typeName, id, shopStockText(shop)), 0)
        end
        if askedRow ~= nil and askedRow ~= romRow then
          error(string.format("[shop] %s: row %d was asked for, but shop %d (%s) " ..
            "sells $%02X on row %d (row %d holds %s) -- its rows are %s", name,
            askedRow, shop, typeName, id, romRow, askedRow,
            (M.shopStock(shop)[askedRow] and string.format("$%02X", M.shopStock(shop)[askedRow])
              or "nothing"), shopStockText(shop)), 0)
        end
        row = romRow
        want = qtyFn()
        gil0 = M.gil()
        if want < 1 then
          -- already at (or over) the target: nothing to buy, and no menu
          -- interaction -- the first cut clamped this to 1 and bought a
          -- Fenix Down the bag did not need (30 on a target of 25)
          M.log(string.format("[shop] %s: shop %d (%s) row %d = $%02X; already there " ..
            "(%d wanted); skipping", name, shop, typeName, row, id, want))
          bought = true; M.setPad({}); return
        end
        M.log(string.format("[shop] %s: shop %d (%s) row %d = $%02X on the ROM table%s; " ..
          "buying %d (gil %d)", name, shop, typeName, row, id,
          askedRow ~= nil and ", as asked" or "", want, gil0))
      end
      if st == 0x27 then
        seen27 = true
        local qty = M.readByte(0x0028)
        if qty == lastQty and qty < want then
          stall = stall + 1
          if stall > 240 then
            M.log(string.format(
              "[shop] %s: purse-clamped at %d (wanted %d) -- taking it",
              name, qty, want))
            want = qty
          end
        elseif qty ~= lastQty then
          stall = 0
        end
        lastQty = qty
        local btn = nil
        if qty < want then
          btn = (want - qty >= 10) and "up" or "right"
        elseif qty > want then
          btn = (qty - want >= 10) and "down" or "left"
        else
          btn = "a"
        end
        M.setPad(phase < 2 and { [btn] = true } or {})
      elseif seen27 then
        bought = true
        M.setPad({})
        M.log(string.format("[shop] %s: bought %d x $%02X from shop %d (%s) row %d; " ..
          "gil %d -> %d", name, lastQty or want, id, shop, typeName, row, gil0, M.gil()))
      elseif st == 0x25 then
        M.setPad(phase < 2 and { "a" } or {})
      elseif st == 0x26 then
        local cur = M.readByte(0x004E)
        if cur == row and not drawnOk then
          -- the list the menu drew is the game's own reading of the same
          -- record; check it once, before the A that opens the quantity
          local drawn = M.readByte(SHOP_LIST + row)
          if drawn ~= id then
            error(string.format("[shop] %s: the drawn list's row %d holds $%02X, " ..
              "not $%02X (shop %d, %s; ROM rows %s)", name, row, drawn, id, shop,
              typeName, shopStockText(shop)), 0)
          end
          drawnOk = true
          M.log(string.format("[shop] %s: the drawn list's row %d shows $%02X too", name, row, id))
        end
        local btn = cur < row and "down" or cur > row and "up" or "a"
        M.setPad(phase < 2 and { [btn] = true } or {})
      else
        M.setPad({})
      end
    end),
  }, "buy " .. name), function()
    -- as-built (#196): the row, the quantity and the "bought" flag are
    -- resolved again for the shop the NEXT pass finds open
    phase, seen27, bought, want = 0, false, false, nil
    lastQty, stall = nil, 0
    shop, typeName, gil0, drawnOk = nil, nil, nil, false
  end)
end

-- The event timers, $1188-$119F: four 6-byte records, flags at +0 and a
-- 16-bit frame counter at +1 (event.asm EventCmd_a0/a1).  A nonzero
-- counter means the block holds live data: the scene is time-limited
-- (the opera rafter chase, the banquet window, the aria's armed stretch),
-- menus tick the clock 1:1, and leftover menu-state writers corrupt the
-- block (the banquet-decode.md save-drive rule).  Care and every other
-- menu visit stays out while any counter is nonzero.
function M.eventTimerLive()
  for k = 0, 3 do
    if M.readWord(0x1189 + 6 * k) ~= 0 then return true end
  end
  return false
end

-- A timed scene's clock, read off the same records.  The flags byte at
-- +0 is the top byte of `start_timer`'s far address
-- (ff6/include/event_cmd.inc TIMER_FLAGS): bit 7 FIELD_ONLY (the clock
-- stands still in menus and battles: DecTimersMenuBattle,
-- field/event.asm:5562, skips it), bit 6 FIELD_VISIBLE, bit 5 BANQUET (at
-- 0 in a battle it sets $1DD1 bit 5 and CheckBattleEnd ends the battle on
-- the spot, battle_main.asm:12217), bit 4 MENU_BATTLE_VISIBLE.  The
-- counter at +1 counts down one a frame on the field (DecTimers) and,
-- without FIELD_ONLY, one a frame in menus and battles too.  Tzen's
-- collapsing house is `start_timer 0, 21600, _cc592e, {FIELD_VISIBLE,
-- BANQUET, MENU_BATTLE_VISIBLE}` (event_main.asm:90010): flags $72, 6:00
-- that no menu or battle stops (docs/design/route-wor-sabin.md 3.1).
M.TIMER_FIELD_ONLY, M.TIMER_BANQUET, M.TIMER_MENU_BATTLE_VISIBLE = 0x80, 0x20, 0x10
function M.sceneTimers()
  local t = {}
  for k = 0, 3 do
    local frames = M.readWord(0x1189 + 6 * k)
    if frames ~= 0 then
      local flags = M.readByte(0x1188 + 6 * k)
      t[#t + 1] = { slot = k, frames = frames, flags = flags,
                    runsInBattle = (flags & M.TIMER_FIELD_ONLY) == 0,
                    visibleInBattle = (flags & M.TIMER_MENU_BATTLE_VISIBLE) ~= 0,
                    endsBattle = (flags & M.TIMER_BANQUET) ~= 0 }
    end
  end
  return t
end
-- The live clock a person races: a timer that keeps running through menus
-- and battles AND is drawn there (MENU_BATTLE_VISIBLE), the one with the
-- fewest frames left; nil when none is.  A FIELD_ONLY clock (Cid's on the
-- Solitary Island) stands still in battle and is not a race; an invisible
-- timer is an event's own machinery a person never sees -- the Sealed
-- Gate cave's cycling puzzle timers (`start_timer 1, 144, _cb2c57`,
-- event_main.asm:44640-44858, flags $09) -- and hurrying for one is not
-- play (#250 review: before this check the driver's timed levers fired on
-- one in gen_gate_cave_save and every later battle diverged,
-- build/attempts/review-wor-sabin/gate_cave_ab.txt).  The route's visible
-- clocks: the opera's rafter chase (flags $70), the banquet and its
-- sparring window, the Floating Continent escape ($78), Tzen's house ($72).
function M.sceneTimer()
  local best = nil
  for _, t in ipairs(M.sceneTimers()) do
    if t.runsInBattle and t.visibleInBattle and (best == nil or t.frames < best.frames) then
      best = t
    end
  end
  return best
end
-- m:ss at 60 frames a second, as the game draws it
function M.clockStr(frames)
  local s = frames // 60
  return string.format("%d:%02d", s // 60, s % 60)
end
-- "timer 0 4:23 left (15811 frames; runs through menus and battles; its
-- expiry ends a battle)" for the log, or nil with no scene timer running
function M.sceneTimerStr(t)
  t = t or M.sceneTimer()
  if t == nil then return nil end
  return string.format("timer %d %s left (%d frames; flags $%02X: runs through menus and "
    .. "battles, drawn there%s)", t.slot, M.clockStr(t.frames), t.frames, t.flags,
    t.endsBattle and "; its expiry ends a battle" or "")
end

-- careKernel: the planning and menu-routing heart shared by M.fieldCare
-- (the step form) and M.newCareDriver (the per-frame form navigators run
-- between battles).  Works on a field map or the overworld alike --
-- careClose above carries the world/field close split, and gen_sabin_gau
-- has cared on the overworld all along.  (An older KNOWN-LIMIT note here
-- claimed world care was broken; careClose's world-mode debounce is what
-- fixed it.)
-- The kernel plans only for the ACTIVE party ($1A6D), not everyone
-- enrolled: during a multi-squad scene (the Moogle defense fields eleven)
-- M.partyMembers() returns every deployed squad, but the field menu shows
-- only the controlled party's four -- a plan for anyone else can never
-- find its menu slot, and each such plan burns its full 1200-frame stall
-- budget before dropping (measured killing moogle_cleared's advanceStory
-- inside its own budget the first day navigator care ran the early chain).
local function careParty()
  local active = M.readByte(0x1A6D) & 0x07
  local out = {}
  for _, c in ipairs(M.partyMembers()) do
    if (M.readByte(0x1850 + c) & 0x07) == active then out[#out + 1] = c end
  end
  return out
end

-- With two or more parties on the field, the walking party must also
-- stand on the save point: $01BF, which the save point's script sets,
-- outlives a Y switch, and the game then offers the Tent to a party far
-- from it (party 2 at the Phoenix Cave's lava switch pitched one in 9 of
-- 12 runs, build/attempts/wt/v032-splitparty/lab/swp2_*).  The harness
-- does not use that quirk (coordinator, 2026-10-19).  M.savePointAt is
-- the point M.stepOntoSavePoint last stood on.  M.tentOffered: whether the
-- care may use a Tent here (the world map, or a save point underfoot).
function M.tentOffered()
  if M.worldMode() then return true end
  if (M.readByte(0x1EB7) & 0x80) == 0 then return false end
  if M.partyNumbers and #M.partyNumbers() >= 2 then
    local s = M.savePointAt
    -- the save block's map and tile ($1F64, $1FC0/$1FC1): at rest they
    -- are the walking party's, and the field menu leaves them alone
    return s ~= nil and (M.readWord(0x1F64) & 0x1ff) == s.map and M.readByte(0x1FC0) == s.x
      and M.readByte(0x1FC1) == s.y
  end
  return true
end

local function careKernel(opts)
  opts = opts or {}
  local tag = opts.tag or "care"
  local thresh = opts.threshold or 0.55
  local reserve = opts.reserve or {}
  local budget = opts.maxFrames or 24000

  local useMagic = opts.magic ~= false
  local castFirst = opts.castFirst
  if castFirst == nil then castFirst = M.careCastFirst end
  local mpFloor = opts.mpFloor or 0.25
  local maxTries = opts.maxTries or 48
  -- The MP band (#231): a living member whose MP is under this fraction of
  -- their maximum drinks a Tincture, and another if still under.  Every
  -- member is a caster in OT6 (every verb but Fight costs MP), so there is
  -- no list of who qualifies.  opts.tincture = false and opts.tent = false
  -- switch each arm off for a step that wants neither.
  local mpBand = opts.mpBand or 0.25
  local useTincture = opts.tincture ~= false
  local useTent = opts.tent ~= false

  local function avail(id)
    return math.max(0, M.invCountOf(id) - (reserve[id] or 0))
  end

  -- alive, not petrified or zombie (the heals' own refusal mask), and
  -- under the MP band
  local function mpShort(c)
    local mp, mx = M.charMp(c), M.charMaxMp(c)
    return M.charHp(c) > 0 and (M.charStatus1(c) & 0xC2) == 0
       and mx > 0 and mp < mx * mpBand
  end

  -- what the whole party is missing, summed over the members a heal can
  -- reach
  local function partyShort()
    local hp, mp = 0, 0
    for _, c in ipairs(careParty()) do
      if M.charHp(c) > 0 and (M.charStatus1(c) & 0xC2) == 0 then
        hp = hp + M.charMaxHp(c) - M.charHp(c)
        mp = mp + M.charMaxMp(c) - M.charMp(c)
      end
    end
    return hp, mp
  end

  -- Where the item list offers a Tent: the world map, or a field map
  -- while the save-enable bit is up (it is set by the SavePoint script's
  -- sparkle and cleared again on the next orthogonal step).
  local function tentUsable() return M.tentOffered() end

  -- MP a caster keeps back.  Below 1 the option is a fraction of their own
  -- maximum, so one number suits a level 7 TERRA and a level 30 one; at or
  -- above 1 it is an absolute MP count.
  local function floorOf(c)
    if mpFloor < 1 then return math.floor(M.charMaxMp(c) * mpFloor) end
    return mpFloor
  end

  local failed = {}         -- plans the game refused, so they are not retried
  local tentWhy = nil       -- why pickTent last chose a Tent, for the plan line
  local function key(w)
    if w.kind == "cast" then
      return string.format("%d:cast:%d:%d", w.char, w.caster, w.spell)
    elseif w.kind == "tent" then
      return "tent"
    end
    return string.format("%d:item:%d", w.char, w.item)
  end

  local function planText(w)
    if w.kind == "cast" then
      return string.format("%s char %d by casting $%02X from char %d " ..
        "(%d/%d hp, caster %d/%d mp)", w.why, w.char, w.spell, w.caster,
        M.charHp(w.char), M.charMaxHp(w.char),
        M.charMp(w.caster), M.charMaxMp(w.caster))
    elseif w.kind == "tent" then
      local hp, mp = partyShort()
      return string.format("%s (the party %d hp and %d mp short, %d in the bag: %s)",
        w.why, hp, mp, M.invCountOf(CARE_TENT), tentWhy or "?")
    end
    return string.format("%s char %d with $%02X (%d/%d hp, %d/%d mp, status1 %02X)",
      w.why, w.char, w.item, M.charHp(w.char), M.charMaxHp(w.char),
      M.charMp(w.char), M.charMaxMp(w.char), M.charStatus1(w.char))
  end

  -- Whoever the drive last set the Skills screens up for stays the caster
  -- until they hit their floor.  Holding one caster is both what a player
  -- does and much the cheaper drive: a second cast for the same caster and
  -- spell never leaves $3B, while switching casters unwinds to $05 and
  -- walks $06/$0A/$1A again.
  local activeCaster = nil

  -- Can this character cast this spell on somebody right now?  Every clause
  -- is a gate the game itself applies, so failing one is a guaranteed
  -- refusal rather than a guess: alive and not petrified or zombie
  -- (CheckSkillValid, field_menu.asm:722-731), knows the spell outright,
  -- and has the MP with the floor still intact.
  local function canCast(c, spell)
    return M.charHp(c) > 0 and (M.charStatus1(c) & 0xC2) == 0
       and M.knowsSpell(c, spell)
       and M.charMp(c) - M.spellMpCost(spell) >= floorOf(c)
  end

  -- The cheapest cure the party can put on this target.  Cheapest rather
  -- than biggest: MP is the resource being rationed and the loop
  -- casts again if the target is still short, so two Cures beat one Cure 2
  -- wherever the prices are vanilla's.  Overshoot is wasted MP.
  local function pickCast(target)
    local order = {}
    for _, s in ipairs(CARE_CURES) do order[#order + 1] = s end
    table.sort(order, function(a, b)
      return M.spellMpCost(a) < M.spellMpCost(b)
    end)
    local casters = {}
    if activeCaster ~= nil then casters[1] = activeCaster end
    for _, c in ipairs(careParty()) do
      if c ~= activeCaster then casters[#casters + 1] = c end
    end
    for _, c in ipairs(casters) do
      for _, s in ipairs(order) do
        local w = { kind = "cast", char = target, caster = c, spell = s,
                    why = "heal" }
        if canCast(c, s) and not failed[key(w)] then return w end
      end
    end
    return nil
  end

  -- Everything the bag can do for this target.
  local function pickItem(target)
    -- Tonics first, whatever the hole: outside battle the menu pauses the
    -- clock, so a big hole costs Tonics, not turns, and the Potions are
    -- the combat heal (owner doctrine).  The first cut reached for a
    -- Potion at holes >= 120 and the IAF's between-wave care spent seven
    -- of the gauntlet's Potions with 99 Tonics untouched.
    local order = { CARE_TONIC, CARE_POTION }
    for _, id in ipairs(order) do
      local w = { kind = "item", char = target, item = id, why = "heal" }
      if avail(id) > 0 and not failed[key(w)] then return w end
    end
    return nil
  end

  -- Everything the bag can do about a status this character is carrying.
  -- Ordered before healing rather than after it, because poison drains on
  -- every step (player.asm:593-613): HP restored while the bit is still set
  -- starts draining again the moment the menu closes, so curing first is
  -- both what a player does and the cheaper order.  A dead target is
  -- skipped, because CheckCanUseItem's own first test is the wound branch
  -- (item.asm:2282-2286) and a Fenix Down is the only thing it accepts
  -- there; the revive pass above is what serves them.  Every other cure
  -- item checks its own bit and nothing else (@8b8e-@8bbb), so a petrified
  -- or zombied member is served here: the $C2 mask belongs to the heals,
  -- which the game refuses on them (@8bc4).
  local function pickStatusCure(target)
    -- A member the battle left zombied reads 0 HP with no Wound bit (measured
    -- north of Tzen: a Bloompire's Energy Sap, `c6 0/1396 hp status1=02`,
    -- the Fenix Down REFUSED by the game, route-wor-edgar 10).  Skipped
    -- here: the Wound bit, or 0 HP without the zombie bit (dead, the revive
    -- pass's business); a zombie at 0 HP is served like any other zombie.
    if (M.charStatus1(target) & 0x80) ~= 0
       or (M.charHp(target) == 0 and (M.charStatus1(target) & 0x02) == 0) then
      return nil
    end
    for _, cure in ipairs(CARE_STATUS_CURES) do
      if (M.charStatus1(target) & cure.bit) ~= 0 then
        for _, item in ipairs(cure.items) do
          local w = { kind = "item", char = target, item = item,
                      why = "cure " .. cure.what }
          if avail(item) > 0 and not failed[key(w)] then return w end
        end
        -- Poison and Imp (cure.borrow): every cure the reserve keeps (another party's share of a split bag,
        -- #330) is still in the bag, and walking on with them costs more than the item (#521: EDGAR walked on
        -- Poison and Imp from 334 to 352 with party 1's six Remedies spent and twelve in the bag, "status1=24 ...
        -- antidote=0 ... remedy=12", and fell to the poison's drain twice -- two Fenix Downs).  So that cure
        -- borrows one past the reserve; the other rows keep the caller's reserve (field_zombiecure's B)
        for _, item in ipairs(cure.borrow and cure.items or {}) do
          local w = { kind = "item", char = target, item = item,
                      why = "cure " .. cure.what .. " (past the reserve)" }
          if M.invCountOf(item) > 0 and not failed[key(w)] then return w end
        end
      end
    end
    return nil
  end

  -- What the bag would spend, in gil, filling every reachable member's HP
  -- hole with the heals pickItem reaches for, in its order (Tonics, then
  -- Potions), each one whole item at its ROM price and yield, within what
  -- the reserve leaves (#278).  Also returns whether the bag runs dry
  -- before a member the care would serve (under the threshold) is lifted
  -- to it, and a short "n x item" account for the plan line.
  local function bagHpCost()
    local left = { [CARE_TONIC] = avail(CARE_TONIC), [CARE_POTION] = avail(CARE_POTION) }
    local used = { [CARE_TONIC] = 0, [CARE_POTION] = 0 }
    local gil, stranded = 0, false
    for _, c in ipairs(careParty()) do
      if M.charHp(c) > 0 and (M.charStatus1(c) & 0xC2) == 0 then
        local hp, mx = M.charHp(c), M.charMaxHp(c)
        for _, id in ipairs({ CARE_TONIC, CARE_POTION }) do
          local y = careItemHp(id, mx)
          while hp < mx and y > 0 and left[id] > 0 do
            hp = math.min(mx, hp + y)
            left[id], used[id] = left[id] - 1, used[id] + 1
            gil = gil + careItemPrice(id)
          end
        end
        if mx > 0 and hp < mx * thresh then stranded = true end
      end
    end
    return gil, stranded, string.format("%d tonic + %d potion = %d gil",
      used[CARE_TONIC], used[CARE_POTION], gil)
  end

  -- A Tent where the item list offers one (a save point, the world map),
  -- when it is the cheaper answer: whenever a Tincture would otherwise be
  -- due for anyone (1200 for everything against 1500 for 50 MP), or the
  -- heals the bag would spend filling the party's HP hole cost at least
  -- the Tent's own price, or the bag cannot lift a member the care would
  -- serve.  Below that the items are cheaper and the Tent is kept
  -- (supply.md, the rule for each option).  The price is what the bag
  -- would actually spend (#278): the first cut priced the hole in Tonics
  -- (24 x 50 HP) and applied it after they ran out, so a party 1143 HP
  -- short with 0 Tonics drank five Potions (1500 gil) with ten Tents in
  -- the bag on the world map (build/attempts/wt/emptybag-anydraw/holes.txt).
  local function pickTent()
    if not useTent or not tentUsable() or avail(CARE_TENT) < 1 then return nil end
    local w = { kind = "tent", item = CARE_TENT, why = "pitch a Tent" }
    if failed[key(w)] then return nil end
    local price = careItemPrice(CARE_TENT)
    local gil, stranded, acct = bagHpCost()
    local why = nil
    if gil >= price then
      why = string.format("the heals would cost %s, the Tent %d", acct, price)
    elseif stranded then
      why = string.format("the bag cannot lift everyone (%s)", acct)
    end
    for _, c in ipairs(careParty()) do
      if why == nil and mpShort(c) then why = "a Tincture would be due" end
    end
    -- opts.statusTent (off by default, so the line's care is unchanged): the Tent's rest clears every status1
    -- bit but Magitek (_cacfbd's and_status), so it also answers a status the bag holds no cure for.  The
    -- status pass runs first, so a member whose status reaches here has nothing in the bag for it
    -- (water-rondo-v1 saved MOG an Imp: "status1=20 ... remedy=0", no Green Cherry)
    if why == nil and opts.statusTent then
      for _, c in ipairs(careParty()) do
        local s1 = M.charStatus1(c)
        if why == nil and (s1 & 0x80) == 0 and (s1 & 0x67) ~= 0 then
          why = string.format("char %d carries status1 $%02X and the bag has no cure for it", c, s1)
        end
      end
    end
    tentWhy = why
    return why and w or nil
  end

  -- A Tincture on the member furthest under the MP band; the loop picks
  -- again if they are still under it, so a deep hole gets two.
  local function pickTincture()
    if not useTincture then return nil end
    local dry = {}
    for _, c in ipairs(careParty()) do
      if mpShort(c) then
        dry[#dry + 1] = { c = c, r = M.charMp(c) / M.charMaxMp(c) }
      end
    end
    table.sort(dry, function(a, b) return a.r < b.r end)
    for _, d in ipairs(dry) do
      local w = { kind = "item", char = d.c, item = CARE_TINCTURE, why = "restore mp" }
      if avail(CARE_TINCTURE) > 0 and not failed[key(w)] then return w end
    end
    return nil
  end

  -- Pick in the order a player would: revive first, then clear a status the
  -- bag can clear, then a Tent if one is offered and worth it, then top up
  -- whoever is worst off, casting where the party can cast and reaching
  -- for the bag where it cannot, then a Tincture on whoever is under the
  -- MP band.  Members are tried worst-first rather than only the worst
  -- being tried, so one member nobody can help does not stop the rest
  -- from being served.
  local function pick()
    for _, c in ipairs(careParty()) do
      local w = { kind = "item", char = c, item = CARE_FENIX, why = "revive" }
      -- a zombie is not dead to the game (no Wound bit): its cure is the
      -- status pass's Revivify, never a Fenix Down
      if M.charHp(c) == 0 and (M.charStatus1(c) & 0x02) == 0 and avail(CARE_FENIX) > 0
         and not failed[key(w)] then
        return w
      end
      -- no Fenix Down the bag can give (none, or the split's reserve keeps
      -- the rest for the other parties): Life from a member who knows it,
      -- where the caller casts (#273: party 1 below the Goddess stood with
      -- EDGAR down and "fenix 16 in the bag" held for parties 2 and 3, TERRA
      -- knowing Life, and the Equip menu then refused him: "equip options:
      -- 4 A presses on the target were not taken")
      if M.charHp(c) == 0 and (M.charStatus1(c) & 0x02) == 0 and useMagic then
        for _, k in ipairs(careParty()) do
          local wl = { kind = "cast", char = c, caster = k, spell = CARE_CURES.life, why = "revive" }
          if k ~= c and canCast(k, CARE_CURES.life) and not failed[key(wl)] then return wl end
        end
      end
      -- opts.reviveBorrow (a care right before a boss): a fallen member is raised past the reserve -- another party's
      -- unspent share of a split bag is still in the bag, and a player does not send a member into a boss dead
      -- (wt/v052-tg-wob2's line: party 3 spent its eight Fenix Downs on its grind below Doom and met him with
      -- SHADOW down, "c3 0/4812 hp: down; fenix 11 in the bag", the eleven the other parties' shares)
      local wb = { kind = "item", char = c, item = CARE_FENIX, why = "revive (past the reserve)" }
      if opts.reviveBorrow and M.charHp(c) == 0 and (M.charStatus1(c) & 0x02) == 0
         and M.invCountOf(CARE_FENIX) > 0 and not failed[key(wb)] then
        return wb
      end
    end
    for _, c in ipairs(careParty()) do
      local w = pickStatusCure(c)
      if w ~= nil then return w end
    end
    local tent = pickTent()
    if tent ~= nil then return tent end
    local hurt = {}
    for _, c in ipairs(careParty()) do
      local hp, mx = M.charHp(c), M.charMaxHp(c)
      -- A petrified or zombie member is refused by CheckCanUseItem
      -- (item.asm:2249-2258) and by the spell check (field_menu.asm:3076
      -- -3081) alike, so proposing anything for them only burns attempts.
      -- A member at 0 HP without the Wound bit (a Zombie the battle's
      -- Revivify cured: #273, "c4 0/3475 hp ... status1 00", the Fenix
      -- Down and Life refused) is not dead to the game: a heal lifts him.
      if (hp > 0 or (M.charStatus1(c) & 0x80) == 0) and mx > 0 and hp < mx and hp < mx * thresh
         and (M.charStatus1(c) & 0xC2) == 0 then
        hurt[#hurt + 1] = { c = c, r = hp / mx }
      end
    end
    table.sort(hurt, function(a, b) return a.r < b.r end)
    for _, h in ipairs(hurt) do
      -- Bag first (owner guideline, #152: outside battle the party heals
      -- with Tonics, not by casting; Potions are the combat heal and MP is
      -- the fight's).  A cure is cast only when the bag has nothing to
      -- offer -- every healing item at its reserve floor or refused for
      -- this target -- and the caller has not switched casting off.
      -- Measured before this order: gen_esper_tubes' "care before battle
      -- 72" cast $2D three times with 84 Tonics in the bag.
      local w = nil
      if castFirst and useMagic then w = pickCast(h.c) end
      if w == nil then w = pickItem(h.c) end
      if w == nil and useMagic then w = pickCast(h.c) end
      if w ~= nil then return w end
    end
    local t = pickTincture()
    if t ~= nil then return t end
    -- opts.float (M.careFloat for a whole run): Float on every living
    -- member who lacks it (status 4 bit 7, the record's +$15), cast from
    -- the menu by whoever knows Float and can pay; it carries into battle,
    -- where Quake misses a floating member (the Fanatics' Tower's L.60
    -- Magic: two Quakes wiped the four, build/attempts/wt/v030-route/lab/
    -- tower/c8 'by slot 2 cmd $02 atk $15')
    if opts.float or M.careFloat then
      for _, target in ipairs(careParty()) do
        if M.charHp(target) > 0 and (M.readByte(0x1600 + 37 * target + 21) & 0x80) == 0 then
          for _, c in ipairs(careParty()) do
            local w = { kind = "cast", char = target, caster = c, spell = 0x22, why = "float" }
            if canCast(c, 0x22) and not failed[key(w)] then return w end
          end
        end
      end
    end
    return nil
  end

  local function anyNeed() return pick() ~= nil end

  -- Why the members still below the threshold are going unserved, for the
  -- roster line: "nothing to do" with somebody at 60% is a different fact
  -- from "nothing to do" with everyone whole, and #184 was filed reading
  -- the first as a refusal.  One clause per member nobody can help: each
  -- healing item's count against its floor (and whether the game refused
  -- it for this target), then the casters -- off, or each one's reason.
  local ITEM_NAMES = { [CARE_TONIC] = "tonic", [CARE_POTION] = "potion",
                       [CARE_FENIX] = "fenix", [CARE_REVIVIFY] = "revivify",
                       [CARE_ANTIDOTE] = "antidote", [CARE_EYEDROP] = "eyedrop",
                       [CARE_SOFT] = "soft", [CARE_REMEDY] = "remedy", [0xF8] = "green cherry",
                       [CARE_TINCTURE] = "tincture", [CARE_TENT] = "tent" }
  local function unserved()
    if pick() ~= nil then return "" end
    local out = {}
    for _, c in ipairs(careParty()) do
      local hp, mx = M.charHp(c), M.charMaxHp(c)
      local why = {}
      if hp == 0 and (M.charStatus1(c) & 0x02) == 0 then
        local w = { kind = "item", char = c, item = CARE_FENIX, why = "revive" }
        why[#why + 1] = string.format("down; fenix %d in the bag%s",
          M.invCountOf(CARE_FENIX), failed[key(w)] and ", refused" or "")
      elseif (M.charStatus1(c) & 0x42) ~= 0 then
        -- petrified or zombied: the heals are refused, only the cure's own
        -- row can serve them, and it did not
        for _, cure in ipairs(CARE_STATUS_CURES) do
          if (M.charStatus1(c) & cure.bit) ~= 0 then
            for _, item in ipairs(cure.items) do
              local w = { kind = "item", char = c, item = item,
                          why = "cure " .. cure.what }
              why[#why + 1] = string.format("%s: %s %d in the bag, floor %d%s",
                cure.what, ITEM_NAMES[item], M.invCountOf(item), reserve[item] or 0,
                failed[key(w)] and ", refused" or "")
            end
          end
        end
      elseif mx > 0 and hp < mx * thresh then
        for _, id in ipairs({ CARE_TONIC, CARE_POTION }) do
          local w = { kind = "item", char = c, item = id, why = "heal" }
          why[#why + 1] = string.format("%s %d in the bag, floor %d%s",
            ITEM_NAMES[id], M.invCountOf(id), reserve[id] or 0,
            failed[key(w)] and ", refused" or "")
        end
        if not useMagic then
          why[#why + 1] = "casting off"
        else
          for _, k in ipairs(careParty()) do
            local knows = false
            for _, s in ipairs(CARE_CURES) do
              if M.knowsSpell(k, s) then knows = true end
            end
            if M.charHp(k) == 0 or (M.charStatus1(k) & 0xC2) ~= 0 then
              why[#why + 1] = string.format("c%d cannot cast (hp %d, status1 $%02X)",
                k, M.charHp(k), M.charStatus1(k))
            elseif not knows then
              why[#why + 1] = string.format("c%d knows no cure", k)
            else
              why[#why + 1] = string.format("c%d mp %d, floor %d%s", k,
                M.charMp(k), floorOf(k),
                failed[key({ kind = "cast", char = c, caster = k,
                             spell = CARE_CURES[1] })] and ", refused" or "")
            end
          end
        end
      end
      if mpShort(c) then
        -- under the MP band and still there: the Tincture the bag would
        -- not offer, and the Tent the map would not
        local w = { kind = "item", char = c, item = CARE_TINCTURE, why = "restore mp" }
        why[#why + 1] = string.format("mp %d/%d under the band (%.2f): %s",
          M.charMp(c), M.charMaxMp(c), mpBand,
          not useTincture and "tinctures off"
          or string.format("tincture %d in the bag, floor %d%s",
               M.invCountOf(CARE_TINCTURE), reserve[CARE_TINCTURE] or 0,
               failed[key(w)] and ", refused" or ""))
      end
      if #why > 0 then
        out[#out + 1] = string.format("c%d %d/%d hp: %s", c, hp, mx,
          table.concat(why, "; "))
      end
    end
    if #out > 0 and M.invCountOf(CARE_TENT) > 0 then
      out[#out + 1] = string.format("tent %d in the bag, %s",
        M.invCountOf(CARE_TENT),
        not useTent and "tents off"
        or not tentUsable() and "no save point underfoot"
        or failed["tent"] and "refused"
        or string.format("floor %d", reserve[CARE_TENT] or 0))
    end
    if #out == 0 then return "" end
    return " -- nothing more can be done: " .. table.concat(out, " | ")
  end

  -- menu slot (the $70 and $3B cursor row) for a character id
  local function slotOf(c)
    for s = 0, 3 do
      if M.readByte(0x69 + s) == c then return s end
    end
    return nil
  end

  -- Who the Skills screens are currently showing, and which spell A in $1A
  -- committed to.  A in $06 copies the cursor into zSelIndex
  -- (field_menu.asm:644) and A in $1A copies it into $99
  -- (field_menu.asm:2836); GetSelMagic is $7E9D89[$99]
  -- (field_menu.asm:3208-3213).  Reading them back is how the router tells
  -- "this screen belongs to my plan" from "this screen belongs to the plan
  -- before it", which is what decides whether to press on or press B.
  local function menuCaster()
    local s = M.readByte(CARE_SEL)
    if s > 3 then return nil end
    local c = M.readByte(0x69 + s)
    return c ~= 0xFF and c or nil
  end
  local function menuSpell()
    return M.readByte(MAGIC_LIST + M.readByte(CARE_MAGIC_SEL))
  end

  -- List index of a spell in the field magic list.  CalcMagicOrder
  -- (skills.asm:734-747) lays every id down once, and only drawing blanks
  -- the ones this character cannot use (skills.asm:914-916), so a spell the
  -- caster knows is always findable here.  The list order is a Config
  -- setting ($1D54 bits 0-2), which is why this searches rather than
  -- assuming Cure is index 0.
  local function magicIndexOf(spell)
    for i = 0, 0x35 do
      if M.readByte(MAGIC_LIST + i) == spell then return i end
    end
    return nil
  end

  local phase, served, want, pending, tries = 0, false, nil, nil, 0
  local refuseArmed = true
  local yielded = false

  -- Per-plan stall watchdog.  A plan that neither lands nor is abandoned makes
  -- no forward progress, and without a backstop the drive presses at it for
  -- the whole 24000-frame budget.
  -- `stall` counts serveFrame calls since the last real progress -- a landing,
  -- a fresh plan, or an abandon.  Crossing the limit force-abandons the current
  -- plan (marking it failed so pick() moves on); when every plan is exhausted
  -- pick() returns nil and the visit exits cleanly.  A legitimate heal lands in
  -- a few hundred frames, well under this, so working care is never cut short.
  local STALL_LIMIT = 1200
  local stall = 0

  -- A cursor that comes closer to its row is progress, and resets the
  -- stall clock: the item list is one column of 256 rows walked a press at
  -- a time (12 frames a press), so a long walk is not a stall.  Without
  -- this, a Tent past row ~100 dropped as "stalled 1201 frames" mid-walk,
  -- and the Potion plan after it dropped walking back up (#449: battle_ragnarok
  -- rk2_k4_s0, 99 downs then 99 ups, build/attempts/wt/v032-narshe-locke-3/lab/).
  -- The best distance is kept per plan, screen and row, so a walk that
  -- loses ground (a cursor that does not answer) still stalls.
  local steerBest, steerFor = {}, nil
  local function steer(cur, wantRow)
    if cur == wantRow then return { "a" } end
    if steerFor ~= want then steerBest, steerFor = {}, want end
    local sk = M.readByte(CARE_ZM) .. ":" .. wantRow
    local d = math.abs(cur - wantRow)
    if steerBest[sk] == nil or d < steerBest[sk] then
      if steerBest[sk] ~= nil then stall = 0 end
      steerBest[sk] = d
    end
    return { [cur < wantRow and "down" or "up"] = true }
  end

  -- give up on this plan and let the next frame pick another
  local function abandon(w, why)
    M.log(string.format("[%s] dropping plan (%s): %s", tag, why, planText(w)))
    failed[key(w)] = true
    want, pending = nil, nil
    stall = 0
  end

  local function serveFrame()
    phase = (phase + 1) % 12
    stall = stall + 1
    local st = M.readByte(CARE_ZM)

    -- A battle can own the screen with every cell this kernel reads
    -- meaning something else: $26 and DP $B5 -- the menu-state byte and
    -- the mosaic byte the refusal test below reads -- are battle RAM
    -- there, and $26 can read 05 in a fight.  Measured (#184,
    -- gen_zozo2_arrival attempt 1, lap 52): a random opened on the world
    -- map under the X presses, "field menu open" was satisfied 129 frames
    -- later by a battle-side 05 in $26, the Potion plan was "REFUSED" one
    -- frame after it was made by $B5's battle value, the cast plan's
    -- presses walked the battle's Item list, and the close drive's B's
    -- went into the fight for 2400 frames.  (probe_care_race.lua, 2026-09-
    -- 16, deleted in bd50a973, last version at a30c21ad: with the care asked for 0..47 frames before the encounter step
    -- ends, $26 read $00/$01/$4C/$C0 through the fight's first 400
    -- frames; the 05 is not what a battle always shows, only what one
    -- can.)  So the kernel serves nothing while a battle is up: it logs
    -- once, releases the pad and reports itself yielded, and the caller
    -- plays the fight the way a walker plays what it meets.
    if M.battleLoadStarted() then
      if not yielded then
        yielded = true
        M.log(string.format("[%s] a battle owns the screen (menu state $%02X): " ..
          "the care yields to the fight", tag, st))
      end
      M.setPad({}); return
    end

    -- Refusal.  zMosaic is not a flag the game clears: MosaicTask writes
    -- the eight bytes $17 $27 $37 $47 $37 $27 $17 $07 and terminates
    -- (field_menu.asm:3820-3844), and nothing re-zeroes it after menu init
    -- (menu_init_2.asm:506).  So `$B5 ~= 0` stays true for the rest of the
    -- visit, and testing it that way reported every plan after the first
    -- refusal as refused too, without pressing anything, until the attempt
    -- cap gave up.  The high nibble is nonzero only while the animation
    -- runs, so that is the edge; re-arming when it clears keeps one
    -- refusal's tail from being charged to the next plan.
    -- The byte is only a refusal on a menu screen (the refusals come from
    -- $70 and $3B, both in CARE_SCREENS); read anywhere else it is some
    -- other module's cell.
    local mosaic = M.readByte(CARE_REFUSE) & 0xF0
    if mosaic == 0 then
      refuseArmed = true
    elseif want and refuseArmed and CARE_SCREENS[st] then
      refuseArmed = false
      M.log(string.format("[%s] REFUSED by the game: %s", tag, planText(want)))
      failed[key(want)] = true
      want, pending = nil, nil
      M.setPad({})
      return
    end

    -- check whether the last confirm landed.  An Antidote restores no HP, so
    -- the status byte is watched as well: without it the only evidence a
    -- status cure landed is the bag count, and a plan whose landing is read
    -- off one signal is a plan that hangs the moment that signal is the one
    -- the item does not move.
    if pending then
      local landed
      if pending.kind == "item" then
        landed = M.charHp(pending.char) ~= pending.hp
              or M.charMp(pending.char) ~= pending.mp
              or M.charStatus1(pending.char) ~= pending.st1
              or M.invCountOf(pending.item) < pending.qty
      elseif pending.kind == "tent" then
        -- The Tent leaves the menu on its own (the item menu answers it
        -- with return code $02 and terminates after its fade, item.asm
        -- @84f8) and the field or world module then runs the tent event,
        -- which is what restores the party; so the landing is the event's
        -- end -- the bag one lighter AND every reachable member whole --
        -- and the stall clock is held while the game is visibly doing the
        -- work (the count has already dropped).
        local used = M.invCountOf(CARE_TENT) < pending.qty
        if used then stall = 0 end
        local hp, mp = partyShort()
        -- The restore lands early in the event (measured on the Mt Kolts
        -- summit save point, probe_tent_summit: whole within 60 frames of
        -- the confirm) and the jingle plays on with control off, so the
        -- landing also waits for the map to have the party back -- once,
        -- not for a quiet run of frames: a party standing on a save point
        -- has the SavePoint script re-fire under it every ~30 frames
        -- (probe_tent_summit: `move=02 ev=CA:0000 hasControl=true` and
        -- `move=04 ev=CC:9AF3 hasControl=false` alternating for the whole
        -- 1500 frames watched), so control there is a flicker by the
        -- game's own doing and a debounce never lands.  "Whole" is what
        -- keeps the one frame honest: it cannot hold before the event's
        -- restore, so the first controlled frame after it is the tent's
        -- tail letting go.
        landed = used and hp == 0 and mp == 0 and careBackOnMap()
      else
        landed = M.charHp(pending.char) ~= pending.hp
              or M.charMp(pending.caster) ~= pending.mp
      end
      if landed then
        if pending.kind == "item" then
          M.log(string.format(
            "[%s] used $%02X on char %d: %d -> %d hp, %d -> %d mp, status1 %02X -> %02X, " ..
            "%d left",
            tag, pending.item, pending.char, pending.hp,
            M.charHp(pending.char), pending.mp, M.charMp(pending.char), pending.st1,
            M.charStatus1(pending.char), M.invCountOf(pending.item)))
        elseif pending.kind == "tent" then
          M.log(string.format(
            "[%s] pitched a Tent: the party whole in both pools, %d left (%d frames)",
            tag, M.invCountOf(CARE_TENT), M.frame - pending.frame))
        else
          M.log(string.format(
            "[%s] char %d cast $%02X on char %d: %d -> %d hp, caster %d -> %d mp",
            tag, pending.caster, pending.spell, pending.char, pending.hp,
            M.charHp(pending.char), pending.mp, M.charMp(pending.caster)))
        end
        want, pending = nil, nil
        stall = 0
      end
    end

    if want == nil then
      want = pick()
      if want == nil then served = true; M.setPad({}); return end
      tries = tries + 1
      stall = 0
      if tries > maxTries then
        M.log(string.format("[%s] giving up after %d attempts", tag, tries))
        served = true; M.setPad({}); return
      end
      if want.kind == "cast" then activeCaster = want.caster end
      M.log(string.format("[%s] plan: %s", tag, planText(want)))
    end

    -- Stall backstop: this plan has made no progress for STALL_LIMIT frames
    -- (a target/caster window that never populated, a confirm that never
    -- lands).  Abandon it so pick() can try another; the visit exits once
    -- every plan is exhausted rather than burning the whole budget.
    if stall > STALL_LIMIT then
      abandon(want, string.format("stalled %d frames without progress", stall))
      M.setPad({}); return
    end

    -- Route by state.  A screen that is not on the current plan's path gets
    -- a B, which unwinds to $05 from anywhere: B in $70 goes to $77 -> $08,
    -- in $08 to $17, in $17 to $05, in $1A to $0A, and in $0A straight to
    -- $05.
    local held = nil
    if want.kind == "tent" then
      -- $05 -> $08 -> $19 -> A on the same slot, and the menu leaves by
      -- itself; nothing is pressed once the bag count has dropped, and
      -- nothing is pressed on any screen the game shows while the tent
      -- event runs (the pending block above watches for its end).  The
      -- A is pressed on the 4-on/8-off cadence like every other press,
      -- so the confirm stays armed until the count moves.
      if pending and M.invCountOf(CARE_TENT) < pending.qty then M.setPad({}); return end
      if st == 0x05 then
        held = steer(M.readByte(CARE_CUR), 0)          -- Item is row 0
      elseif st == 0x08 then
        local slot = M.invSlotOf(CARE_TENT)
        if slot == nil then abandon(want, "not in the bag"); M.setPad({}); return end
        held = steer(M.readByte(CARE_CUR), slot)
      elseif st == 0x19 then
        local slot = M.invSlotOf(CARE_TENT)
        if slot and M.readByte(CARE_CUR) == slot then
          pending = pending or { kind = "tent", qty = M.invCountOf(CARE_TENT),
                                 frame = M.frame }
          held = { "a" }
        else
          held = { "b" }
        end
      elseif CARE_SCREENS[st] then
        held = { "b" }
      else
        M.setPad({}); return            -- fades and transients: hands off
      end
    elseif want.kind == "item" then
      if st == 0x05 then
        held = steer(M.readByte(CARE_CUR), 0)          -- Item is row 0
      elseif st == 0x08 then
        local slot = M.invSlotOf(want.item)
        if slot == nil then abandon(want, "not in the bag"); M.setPad({}); return end
        held = steer(M.readByte(CARE_CUR), slot)
      elseif st == 0x19 then
        -- A here only uses the item if the cursor is still on the slot it
        -- was picked up from; anywhere else it swaps two items instead
        local slot = M.invSlotOf(want.item)
        held = (slot and M.readByte(CARE_CUR) == slot) and { "a" } or { "b" }
      elseif st == 0x70 then
        -- A use leaves this window open holding the same item, so $70 is on
        -- the path only while the item it is holding is the one planned.
        if M.readByte(0x1869 + M.readByte(CARE_SEL)) ~= want.item then
          held = { "b" }
        else
          -- want.char is always a party member, so a nil slot is the target
          -- window not yet populated (a teardown transient), not an
          -- untargetable character.  Wait for it; the stall backstop guards a
          -- window that never fills.
          local slot = slotOf(want.char)
          if slot == nil then M.setPad({}); return end
          local cur = M.readByte(CARE_CUR)
          if cur == slot then
            pending = { kind = "item", char = want.char, item = want.item,
                        hp = M.charHp(want.char), mp = M.charMp(want.char),
                        st1 = M.charStatus1(want.char),
                        qty = M.invCountOf(want.item) }
            held = { "a" }
          else
            held = steer(cur, slot)
          end
        end
      elseif CARE_SCREENS[st] then
        held = { "b" }
      else
        M.setPad({}); return            -- fades and transients: hands off
      end
    else
      if st == 0x05 then
        held = steer(M.readByte(CARE_CUR), 1)          -- Skills is row 1
      elseif st == 0x06 then
        -- The caster is always a party member (pickCast only draws from
        -- partyMembers), so a nil slot here is never "not in the party" -- it
        -- is the on-screen list not yet populated, which is exactly what a
        -- battle-victory teardown transient looks like when the menu opens onto
        -- it.  Wait for it rather than permanently failing the plan; the stall
        -- backstop covers a list that never fills.
        local slot = slotOf(want.caster)
        if slot == nil then M.setPad({}); return end
        held = steer(M.readByte(CARE_CUR), slot)
      elseif st == 0x0A then
        if menuCaster() ~= want.caster then
          held = { "b" }
        elseif M.readByte(CARE_MAGIC_GATE) ~= 0x20 then
          abandon(want, "Magic is greyed out"); M.setPad({}); return
        else
          held = steer(M.readByte(CARE_CUR), 1)        -- Magic is row 1
        end
      elseif st == 0x1A then
        if menuCaster() ~= want.caster then
          held = { "b" }
        else
          local i = magicIndexOf(want.spell)
          if i == nil then abandon(want, "not in the spell list"); M.setPad({}); return end
          local cur = M.readByte(CARE_CUR)
          if cur == i then
            -- The colour is the game's own gate and A applies it, so read
            -- it rather than press into a refusal.  It is only current for
            -- rows that have been drawn, which the cursor's own page always
            -- has been.
            if M.readByte(MAGIC_COLOUR + i) ~= 0x20 then
              abandon(want, string.format("row colour $%02X, not castable",
                M.readByte(MAGIC_COLOUR + i)))
              M.setPad({}); return
            end
            held = { "a" }
          elseif (cur & 1) ~= (i & 1) then
            -- two columns: left and right move one entry, up and down two
            held = { [cur < i and "right" or "left"] = true }
          else
            held = { [cur < i and "down" or "up"] = true }
          end
        end
      elseif st == 0x3B then
        if menuCaster() ~= want.caster or menuSpell() ~= want.spell then
          held = { "b" }
        else
          -- want.char is always a party member (pick draws from
          -- partyMembers), so a nil slot is a not-yet-populated target window,
          -- not an untargetable character.  Wait; the stall backstop guards a
          -- window that never fills.
          local slot = slotOf(want.char)
          if slot == nil then M.setPad({}); return end
          local cur = M.readByte(CARE_CUR)
          if cur == slot then
            pending = { kind = "cast", char = want.char, caster = want.caster,
                        spell = want.spell, hp = M.charHp(want.char),
                        mp = M.charMp(want.caster) }
            held = { "a" }
          else
            -- up and down only here: left and right are the all-targets
            -- shortcut into $3D (field_menu.asm:2852-2874)
            held = steer(cur, slot)
          end
        end
      elseif CARE_SCREENS[st] then
        held = { "b" }
      else
        M.setPad({}); return            -- fades and transients: hands off
      end
    end
    -- 4-on / 8-off edges, so auto-repeat never runs the cursor past its row
    -- and the handler's one-frame cursor lag is always settled before the
    -- next read (menu_common.asm:273-283)
    M.setPad(phase < 4 and held or {})
  end

  -- The roster line carries MP as well as HP, since MP is what the policy
  -- spends, and status 1, since a poisoned character otherwise reads as a
  -- healthy one on an HP/MP line.  A zero status prints nothing.
  local function roster(what)
    local out = {}
    for _, c in ipairs(careParty()) do
      local st = M.charStatus1(c)
      out[#out + 1] = string.format("c%d %d/%d hp %d/%d mp%s", c, M.charHp(c),
        M.charMaxHp(c), M.charMp(c), M.charMaxMp(c),
        st ~= 0 and string.format(" status1=%02X", st) or "")
    end
    return string.format(
      "[%s] %s: %s | tonic=%d potion=%d fenix=%d antidote=%d soft=%d remedy=%d " ..
      "revivify=%d tincture=%d tent=%d%s",
      tag, what, table.concat(out, "  "), M.invCountOf(CARE_TONIC),
      M.invCountOf(CARE_POTION), M.invCountOf(CARE_FENIX),
      M.invCountOf(CARE_ANTIDOTE), M.invCountOf(CARE_SOFT),
      M.invCountOf(CARE_REMEDY), M.invCountOf(CARE_REVIVIFY),
      M.invCountOf(CARE_TINCTURE), M.invCountOf(CARE_TENT), unserved())
  end

  return {
    tag = tag, budget = budget,
    anyNeed = anyNeed,
    serveFrame = serveFrame,
    served = function() return served end,
    roster = roster,
  }
end

-- (the kernel by name, so a selftest can stand a fake in for it)
M.careKernel = careKernel

-- The care before a leg's first fights (#312, guideline "Heal outside
-- battles"): a person tops up before walking into a known danger zone,
-- not only below the after-battle fraction.  The World of Ruin legs'
-- boot care ran at fieldCare's default 0.55 and declined EDGAR at
-- 948/1600 ("[care at the boot] nothing to do: c4 948/1600 hp"), so the
-- Sand Horse sweep entered the desert with him at 59%; its two full-HP
-- entry snapshots lost nobody.  The World of Balance legs' pre-danger
-- cares sit at 0.85-0.95; this is that figure, named once.
M.CARE_BEFORE_FIGHTS = 0.9
-- The MP band of the after-battle care (careKernel's opts.mpBand, 0.25 when
-- nil) for a whole run: a leg whose fights are all spells (the Fanatics'
-- Tower: magic-only, gen_wor_tower) sets it higher, so the casters walk into
-- each fight with something to cast.  nil leaves every caller's default.
M.careMpBand = nil
-- Float kept on the party by the care (careKernel opts.float) for a whole run
M.careFloat = nil
-- The automatic post-battle care casts cures for a whole run (newCareDriver
-- otherwise never casts): a leg where the bag cannot keep up (the Fanatics'
-- Tower: Potions give 250 HP, its Tinctures refill the MP) sets it
M.careMagic = nil
-- The after-battle care's HP threshold for a whole run (0.65 when nil)
M.careThreshold = nil
-- The care casts a cure before it reaches for the bag (careKernel's
-- opts.castFirst) for a whole run: a leg whose MP is bought back with
-- Tinctures, where a cure is the cheaper heal (gen_wor_tower)
M.careCastFirst = nil

-- M.fieldCare: the step form -- behaviorally what it has always been
-- (open the menu, serve the plans, close, settle), built on careKernel.
-- A live event timer skips the visit outright (see M.eventTimerLive):
-- the three timed scenes are the one standing exemption to the
-- heal-after-every-battle directive, and the guard enforces it centrally
-- rather than trusting every call site to remember.
function M.fieldCare(opts)
  opts = opts or {}
  -- The reserve floor applies to EXPLICIT care too, not just the automatic
  -- post-battle path: a bare fieldCare() with no reserve spent the last
  -- Tonics to zero (measured: the pre-gate-cave care shipped an empty bag
  -- and a member the party then could not revive).  A caller that truly
  -- means to spend everything before a boss passes reserve = {}.
  -- In a split dungeon the floor is also the other parties' unspent
  -- shares (M.splitReserveFor), read when the care plans, not when the step
  -- is built: a script builds its steps before the split begins, and the
  -- floor taken then let party 2's care drink party 1's share
  -- (build/attempts/wt/v032-splitparty/lab/s1: 'E: party 2's care spent no
  -- Potion ... got 50, want 60')
  if opts.reserve == nil then
    opts.reserve = setmetatable({}, { __index = function(_, id)
      return (M.splitReserveFor(nil) or M.CARE_RESERVE)[id]
    end })
  end
  local K = M.careKernel(opts)
  local phase = 0
  -- A battle can open under the visit: a wandering NPC whose touch is an
  -- encounter (the burning house's flames, npc_prop map 351: RANDOM, SLOW)
  -- reaches the party on the frame the menu is asked for.  The battle
  -- module keeps $26 at 05, the byte the "menu open" read waits on, so
  -- without a guard the kernel drove menu presses into the fight for 5662
  -- frames while two members died, and the close drive's B tripped the
  -- no-effect watchdog (fire_out regeneration 2026-09-16, attempt 3).  So
  -- every drive here also ends on a live battle, the pad is released, and
  -- the fight is played the way a walker plays what it meets
  -- (M.newWalkFighter: boost-Fight, items, its own care stop after) unless
  -- the caller passes fight = false.  A `fight` table fights it too, and
  -- reaches that driver's options (M.newWalkFighter, M.fightDriverFor).
  local function battle() return M.battleLoadStarted() end
  local closed = careClose(function()
    return not CARE_SCREENS[M.readByte(CARE_ZM)]
  end)
  local W
  -- (#409) the kernel's latches -- `served`, the refused plans -- belong to
  -- one visit: a step a loop reuses is reset between visits, and the reset
  -- rebuilds the kernel, so a later visit with work to do cares again
  -- instead of reading "satisfied after 0 frames" (battle_hirecrew's party
  -- walked on with one member standing and wiped)
  local step = M.cond(function() return not M.eventTimerLive() end, {
    M.cond(function() return K.anyNeed() and not battle() end, {
      M.logStep(function() return K.roster("opening the menu") end),
      -- the menu's main screen, read only while the menu module runs:
      -- $26 alone is any byte the last menu or battle left on the map (#332)
      M.driveUntil(function()
        return battle() or M.mainMenuUp()
      end, 1800, {
        M.call(function()
          phase = (phase + 1) % 12
          M.setPad(phase < 4 and { "x" } or {})
        end),
      }, K.tag .. ": field menu open"),
      M.release(),
      M.waitFrames(10),
      M.driveUntil(function() return battle() or K.served() end, K.budget, {
        M.call(function() K.serveFrame() end),
      }, K.tag .. ": heal/revive through the field menu"),
      M.release(),
      M.driveUntil(function() return battle() or closed() end, 2400, {
        M.call(function()
          phase = (phase + 1) % 12
          M.setPad(phase < 4 and { "b" } or {})
        end),
      }, K.tag .. ": back to the field"),
      M.release(),
      M.waitFrames(30),
      M.logStep(function()
        return K.roster(battle() and "a battle opened under the care" or "done")
      end),
    }, {
      -- A care stop that does nothing still logs, so "no log" and "nothing
      -- needed" do not look the same.
      M.logStep(function() return K.roster("nothing to do") end),
    }),
    M.cond(function() return battle() and opts.fight ~= false end, {
      M.logStep(function()
        return string.format("[%s] a battle is up at the care stop: fighting it", K.tag)
      end),
      M.call(function()
        W = M.newWalkFighter(K.tag .. ": the battle at the care stop", opts)
      end),
      M.driveUntil(function() return not W.frame() end, 40000, {},
        K.tag .. ": the battle at the care stop, and the care after it"),
    }),
  }, {
    M.logStep(function()
      return K.roster("an event timer is live: no menu care here")
    end),
  })
  M.withReset(step, function() K, phase, W = M.careKernel(opts), 0, nil end)
  step.kernel = function() return K end   -- the visit's kernel, for field_care_selftest
  return step
end

-- M.newCareDriver: fieldCare's whole visit as a per-frame driver, for a
-- navigator to run between battles without leaving its own drive.  Soft
-- wherever the step form raises: a menu that will not open or close
-- inside its budget logs and gives up, because a mid-walk care stop must
-- never be the thing that kills a generator in an odd room.  Call
-- frame() every frame; done() reports completion (instantly true when
-- nobody needs care).
-- The default reserve for AUTOMATIC post-battle care (the navigator hooks
-- and M.careStop, which build their care through here): never spend the
-- last few healing consumables.  A human tops off after a fight but keeps
-- a cushion; without a floor, care at a 0.9 threshold in a no-healer
-- segment drank Tonics and Potions to ZERO, and every downstream fixture
-- and item-dependent test inherited an empty bag (measured 2026-08-27:
-- figaro_cleared shipped 0/0, reddening battle_steal/thief/stealmp).
-- Revival is deliberately NOT reserved (a dead member outweighs a thin
-- bag), so CARE_FENIX is absent here.  The floor is the between-shops
-- safety net; the route's shop restocks (owner guideline) are what keep
-- the bag actually stocked for the 0.9 top-off.  The last Tincture is
-- kept the same way (#231); Tents are not reserved, because the last one
-- at the last save point is the one that matters.
M.CARE_RESERVE = { [CARE_TONIC] = 4, [CARE_POTION] = 4, [CARE_TINCTURE] = 1 }

function M.newCareDriver(opts)
  opts = opts or {}
  -- (in a split dungeon the floor also keeps back the other parties'
  -- unspent shares of the bag: M.splitReserveFor, "split parties" below)
  if opts.reserve == nil then opts.reserve = M.splitReserveFor(opts.party) or M.CARE_RESERVE end
  -- Owner guideline: outside-battle care heals with TONICS (items), not by
  -- casting -- Tonics are cheap and everywhere, and casting cures drained
  -- MP over a grind badly enough to wipe (zozo_arrival, MP-starved with a
  -- full Tonic bag).  careKernel now tries the bag first on every path
  -- (#152); the automatic post-battle path additionally never casts, so a
  -- grind that empties the bag walks on rather than spending the fight's
  -- MP.  An explicit fieldCare keeps the cast fallback unless it passes
  -- magic=false.
  if opts.magic == nil then opts.magic = M.careMagic or false end
  local K = careKernel(opts)
  local mode, ph, n, idle = "start", 0, 0, 0
  local closed = careClose(function()
    return not CARE_SCREENS[M.readByte(CARE_ZM)]
  end)
  -- opts.party: the squad the care is for, on a map that holds several
  -- (the Moogle defense: a collision battle engages the squad it hits,
  -- not the one being walked, and the menu shows only the walked one).
  -- Y cycles the walked squad 1 -> 2 -> 3 -> 1 (ChangeParty, obj.asm,
  -- $1A6D), a press the game takes only with control, aligned and no
  -- event running; once the menu has closed the walk goes back to the
  -- squad it started from.
  local walked = M.readByte(0x1A6D) & 0x07
  local wanted = opts.party
  local switching = wanted ~= nil and wanted ~= walked
  if switching then mode = "switch" end
  local D = {}
  function D.done() return mode == "done" end
  function D.frame()
    ph = (ph + 1) % 12
    n = n + 1
    -- A battle under the stop (#184): every mode below reads menu cells
    -- that are battle RAM once a fight owns the screen.  Measured on the
    -- world map (probe_care_race.lua, deleted in bd50a973; the encounter
    -- step ending 0..47
    -- frames after the stop starts): the open wait pressed X into the
    -- fight until its 240-frame no-control cap gave the stop up, 378-512
    -- frames with the party idle in the battle; had $26 read 05 there,
    -- as it did in gen_zozo2_arrival lap 52, the serve and close modes
    -- would have pressed into the fight for another 2400 -- and the walk
    -- fighter that plays the battle waits on this driver either way.  A
    -- battle is a fight to play, not a menu to close: yield at once and
    -- the caller's own battle handling takes the frame.
    if mode ~= "done" and M.battleLoadStarted() then
      M.log(string.format("[%s] a battle opened under the care stop (while %s, " ..
        "%d frames in): yielding to the fight", K.tag, mode, n))
      mode = "done"; M.setPad({}); return
    end
    if mode == "switch" or mode == "switchback" then
      local p = mode == "switch" and wanted or walked
      if (M.readByte(0x1A6D) & 0x07) == p and M.hasControl() and M.tileAligned() then
        M.log(string.format("[%s] walking squad %d", K.tag, p))
        mode, n = (mode == "switch") and "start" or "done", 0
        M.setPad({}); return
      end
      if n > 1800 then
        M.log(string.format("[%s] the Y-switch to squad %d never landed; giving up on this care stop", K.tag, p))
        mode = "done"; M.setPad({}); return
      end
      M.setPad(n % 46 < 6 and { "y" } or {})
      return
    end
    if mode == "start" then
      if not K.anyNeed() then
        M.log(K.roster("nothing to do"))
        mode, n = switching and "switchback" or "done", 0
        M.setPad({}); return
      end
      M.log(K.roster("opening the menu"))
      mode, n = "open", 0
    end
    if mode == "open" then
      if M.mainMenuUp() then mode, n = "gap", 0; M.setPad({}); return end
      if n > 1800 then
        M.log(string.format("[%s] the menu never opened; giving up on this care stop", K.tag))
        mode = "done"; M.setPad({}); return
      end
      -- A scene that starts on the battle's last frame (the FlameEater's
      -- "RELM!!! Where are you?!" tail) owns the field: X there is a press
      -- the game never answers, and the no-effect watchdog trips on it
      -- (fire_out regeneration 2026-09-16, attempt 1).  A person cannot
      -- open the menu in a cutscene either; hold the pad empty while
      -- nothing is in control, and give the stop up after 240 such frames
      -- so the caller's own scene-riding step gets the field back.  The
      -- menu's own lifetime reads as no control too, so the wait applies
      -- only while no menu screen is up.
      local ctl = M.worldMode() and (M.worldHasControl() and M.worldAligned())
                  or (not M.worldMode() and M.hasControl())
      if not ctl and not CARE_SCREENS[M.readByte(CARE_ZM)] then
        idle = idle + 1
        if idle > 240 then
          M.log(string.format("[%s] a scene owns the field (no control for %d frames); giving up on this care stop", K.tag, idle))
          mode = "done"
        end
        M.setPad({})
        return
      end
      M.setPad(ph < 4 and { "x" } or {})
      return
    end
    if mode == "gap" then                -- the step form's 10-frame settle
      if n >= 10 then mode, n = "serve", 0 end
      M.setPad({})
      return
    end
    if mode == "serve" then
      if K.served() or n > K.budget then mode, n = "close", 0; M.setPad({}); return end
      K.serveFrame()
      return
    end
    if mode == "close" then
      if closed() then mode, n = "settle", 0; M.setPad({}); return end
      if n > 2400 then
        M.log(string.format("[%s] the menu never closed; pressing on regardless", K.tag))
        mode = "settle"; n = 0; M.setPad({}); return
      end
      M.setPad(ph < 4 and { "b" } or {})
      return
    end
    if mode == "settle" then             -- the step form's 30-frame settle
      if n >= 30 then
        M.log(K.roster("done"))
        mode, n = switching and "switchback" or "done", 0
      end
      M.setPad({})
      return
    end
    M.setPad({})
  end
  return D
end

-- M.careStop: the between-battles care stop as one reusable step -- the
-- driver above wrapped for a step list, timer-guarded and soft.  This is
-- what the battle-resolving steps append, and what a script drops after
-- its own hand-rolled battle handling.
function M.careStop(tag, opts)
  opts = opts or {}
  opts.tag = opts.tag or tag or "care after battle"
  -- 0.65, not 0.9: the fighting run meets several times the battles the
  -- flee route did, and topping to 90% after every one of them drank ~96
  -- Tonics by the Imperial Camp (measured; the bag hit the reserve floor
  -- with two scenarios still to go).  A person walks a little hurt and
  -- tops up before dangers -- the gens' explicit pre-boss cares at
  -- 0.9-0.95 are that, and they stay.
  if opts.threshold == nil then opts.threshold = 0.65 end
  local D
  return M.cond(function() return not M.eventTimerLive() end, {
    M.call(function() D = M.newCareDriver(opts) end),
    M.driveUntil(function() return D.done() end, 40000, {
      M.call(function() D.frame() end),
    }, opts.tag),
  }, {
    M.logStep(function()
      return string.format("[%s] an event timer is live: no menu care here",
        opts.tag)
    end),
  })
end

-- ------------------------------------------------------- doors, shops --
-- Promoted from gen_thamasa_fire.lua so the Floating Continent prep can shop
-- at Thamasa with the same measured mechanics (one implementation, not two).
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function mapLow() return M.mapId() & 0x1ff end
local DIAGSTAGE = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
  { -1, 1, "upright" }, { -1, -1, "downright" },
  { 1, -1, "downleft" }, { 1, 1, "upleft" },
}
local SHOP_CAND = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
  { 0, 2, "up" }, { 0, -2, "down" }, { -2, 0, "right" }, { 2, 0, "left" },
}
local FACE_VAL = { up = 0, right = 1, down = 2, left = 3 }

-- M.crossDoor: walk through the door at (sx,sy) and land on map dm at
-- (dx,dy).  Stages on a reachable neighbour, holds the direction into the
-- door tile through the transition, then waits for far-side control and the
-- fade-in.  opts.healer / opts.avoid / opts.fight pass to the walk.
function M.crossDoor(sx, sy, dm, dx, dy, what, opts)
  opts = opts or {}
  local pick, startMap
  -- The staging tile is picked once and kept, so it is picked only on a
  -- frame the party can be walked (M.hasControl: the map loaded); until
  -- then stage() is nil, which navTo reads as "not there yet" and never
  -- plans on (it plans only with control).  A pick made while the field
  -- reloads the map after a menu or a battle reads the stale object map
  -- (#352: the B2 hub's staging (37,23)).
  -- Frames (not calls: navTo resolves the goal two or more times a frame)
  -- with control and no pick.  With no neighbour reachable the fallback
  -- below is unreachable too, so the walk sits in navTo's no-path retries
  -- (45 frames apart) and raises its generic "no path" at the 21st, about
  -- 920 frames in; the bound sits under that so the error names the door.
  -- Measured: the three doors that started with no pick in the 9e46511d
  -- chain picked within 2-5 of those retries, so 230 frames at most
  -- (Jidoor item shop, Albrook inn, Nikeah cafe; build/attempts/wt/
  -- v026-field/final-9e46511d-px13/chain.log lines 15405, 35584, 37219);
  -- 600 is 2.6 times that.
  local NOPICK_FRAMES = 600
  local noPick, noPickFrame = 0, nil
  local function stage()
    if not pick and (not M.hasControl() or M.mapLoading()) then return nil end
    if not pick then
      for _, c in ipairs(DIAGSTAGE) do
        local cx, cy, move = sx + c[1], sy + c[2], c[3]
        local press = M.movePress(move)
        if M.bfsPath(cx, cy) and (press == move or M.canStep(cx, cy, move)) then
          pick = { cx, cy, press }; break
        end
      end
      -- No reachable neighbour yet: walk toward (sx, sy+1) meanwhile but
      -- do not keep it, and pick again every frame -- an NPC in the way
      -- moves on (gen_wor_south_figaro's Nikeah cafe door, (16,54) from
      -- (23,39), had none reachable on the first controlled frame and
      -- crossed once the walk got closer).  The old fallback was cached
      -- for good whether or not any walk reached it (#357); a door none
      -- of whose neighbours turns reachable for NOPICK_FRAMES controlled
      -- frames is a route error, said with the door, the party's tile and
      -- the map.
      if not pick then
        local first = noPickFrame ~= M.frame and noPick == 0
        if noPickFrame ~= M.frame then noPick, noPickFrame = noPick + 1, M.frame end
        if first then
          M.log(string.format("%s: no tile next to the door (%d,%d) is reachable from (%d,%d) "
            .. "yet; walking toward (%d,%d) and picking again", what, sx, sy,
            M.fieldX(), M.fieldY(), sx, sy + 1))
        end
        if noPick > NOPICK_FRAMES then
          error(string.format("%s: no tile next to the door (%d,%d) became reachable in %d "
            .. "controlled frames, from (%d,%d) on map %d (tried the four sides and four "
            .. "diagonals)", what, sx, sy, noPick - 1, M.fieldX(), M.fieldY(), mapLow()), 0)
        end
        return { sx, sy + 1, "up" }
      end
      M.log(string.format("%s: staging (%d,%d), hold %s into (%d,%d)",
        what, pick[1], pick[2], pick[3], sx, sy))
    end
    return pick
  end
  -- Far-side control: LoadMap has been over for 20 frames and the party
  -- stands with control.  Not 20 consecutive M.hasControl frames: every
  -- control flag reads true inside LoadMap (lib/ot6.lua M.mapLoading), so
  -- such a count was met inside the load, before the far map existed
  -- (#357); and a landing tile whose trigger drops control one frame in
  -- four after the load never gives 20 in a row (gen_edgar's Figaro
  -- courtyard door, build/attempts/wt/v026-field/chainfail/).
  local loadedN = 0
  local function settled()
    loadedN = M.mapLoading() and 0 or loadedN + 1
    return loadedN >= 20 and M.hasControl() and M.tileAligned()
  end
  -- restarted on every pass (#196): the count advances only while it is
  -- polled, so it would otherwise carry the last pass's run into the next
  local function settledAgain() loadedN = 0 end
  local aPhase = 0
  return M.seqStep({
    -- the first step is the reset (#196): the stage, the start map and
    -- the far-side settle count are all re-read where this pass stands
    M.call(function()
      pick, startMap, noPick, noPickFrame = nil, mapLow(), 0, nil
      settledAgain()
    end),
    M.navTo(function() local p = stage(); return p and p[1] end,
      function() local p = stage(); return p and p[2] end,
      { maxFrames = 9000, playBattles = "tactical", healer = opts.healer,
        bank = 3, items = true, avoid = opts.avoid, fight = opts.fight,
        arrive = function() return mapLow() ~= startMap end }),
    M.driveUntil(function()
      return mapLow() ~= startMap or (M.fieldX() == dx and M.fieldY() == dy)
    end, 1800, {
      M.call(function()
        aPhase = (aPhase + 1) % 8
        if M.dialogWaiting() then M.setPad(aPhase < 4 and { "a" } or {}); return end
        local p = stage()
        M.setPad(p and { [p[3]] = true } or {})
      end),
    }, what),
    M.release(),
    M.waitUntil(settled, 1800, what .. ": far-side control"),
    M.waitUntil(function() return bright() >= 15 end, 900, what .. ": fade-in", 10),
    M.waitFrames(30),
    M.call(function()
      M.assertEq(mapLow(), dm, what .. ": landed on the right map")
      M.log(string.format("[ot6] %s: DONE (%d,%d) frame=%d", what,
        M.fieldX(), M.fieldY(), M.frame))
    end),
  })
end

local function gilNow()
  return M.readByte(0x1860) + M.readByte(0x1861) * 256 + M.readByte(0x1862) * 65536
end
M.gil = gilNow

-- M.shopTalk: stand beside the shopkeeper at (nx,ny), face them, and A until
-- the shop's options window (menu state $25) is open -- M.buyItem's entry.
-- opts.healer / opts.fight pass to the walk.
function M.shopTalk(nx, ny, what, opts)
  opts = opts or {}
  local pick
  -- picked only with control, as M.crossDoor's staging tile
  local function stage()
    if not pick and (not M.hasControl() or M.mapLoading()) then return nil end
    if not pick then
      for _, c in ipairs(SHOP_CAND) do
        local sx, sy = nx + c[1], ny + c[2]
        if M.bfsPath(sx, sy) then pick = { sx, sy, c[3] }; break end
      end
      -- none reachable this frame (a town walker on the one street, #434's
      -- Nikeah stalls): head for the tile below and pick again next frame,
      -- as crossDoor does, rather than keep a fallback no walk can reach
      if not pick then return { nx, ny + 1, "up" } end
      M.log(string.format("[shop] %s: staging (%d,%d) face %s",
        what, pick[1], pick[2], pick[3]))
    end
    return pick
  end
  local aPh = 0
  return M.seqStep({
    -- the staging tile is picked afresh per pass (#196)
    M.call(function() pick = nil end),
    M.navTo(function() local p = stage(); return p and p[1] end,
      function() local p = stage(); return p and p[2] end,
      { maxFrames = 9000, playBattles = "tactical", healer = opts.healer,
        bank = 3, items = true, fight = opts.fight }),
    M.driveUntil(function()
      local p = stage()
      return p ~= nil and M.readByte(0x087f + M.readWord(0x0803)) == FACE_VAL[p[3]]
    end, 300, {
      M.call(function() local p = stage(); M.setPad(p and { [p[3]] = true } or {}) end),
    }, what .. ": faced"),
    M.release(), M.waitFrames(4),
    M.driveUntil(function() return M.readByte(0x0026) == 0x25 end, 3000, {
      M.call(function()
        aPh = (aPh + 1) % 12
        local p = stage()
        M.setPad((aPh < 4 and p) and { a = true, [p[3]] = true } or {})
      end),
    }, what .. ": shop opens"),
    M.call(function()
      M.log(string.format("[shop] %s: open at f%d, gil=%d", what, M.frame, gilNow()))
    end),
  })
end

-- M.shopClose: B out of the shop until field control returns.
function M.shopClose(what)
  local ph = 0
  return M.seqStep({
    M.driveUntil(function()
      local st = M.readByte(0x0026)
      return M.hasControl() and st ~= 0x25 and st ~= 0x26 and st ~= 0x27
    end, 1800, {
      M.call(function()
        ph = (ph + 1) % 8
        M.setPad(ph < 4 and { b = true } or {})
      end),
    }, what .. ": shop closed"),
    M.release(),
    M.waitFrames(30),
  })
end

-- M.innRest: a night at an inn through the real talk -- the whole party
-- to full HP and full MP with every status cleared, for the price the
-- keeper names (the rest routine _cacd3c; docs/design/supply.md lists the
-- route's inns: 80 at South Figaro up to 350, Thamasa's 1).  Promoted
-- from gen_kolts's innRest with the keeper's talk spot and the price as
-- arguments:
--
--   opts.spot   {x, y}: the tile the party stands on to talk
--   opts.face   the direction the keeper is in (default "up")
--   opts.price  the charge, asserted against the purse before the talk --
--               `take_gil` sets $01BE when the party cannot pay, the
--               keeper says "Not enough money" and nobody rests
--   opts.tag    log prefix
--   opts.nav    navTo overrides for the walk to the spot
--
-- The keeper's Yes/No is taken through M.newChoice (row 0 = Yes), the
-- night is ridden out until the party has control back, and every member
-- is asserted whole afterwards.
function M.innRest(opts)
  opts = opts or {}
  local what = opts.tag or "the inn"
  local face = opts.face or "up"
  local price = opts.price or 0
  local nav = { maxFrames = 20000, playBattles = "tactical" }
  for k, v in pairs(opts.nav or {}) do nav[k] = v end
  local ph, calm = 0, 0
  local C = M.newChoice(0, { tag = what, onUp = function(n, max)
    M.log(string.format("%s: choice #%d up (%d options) -- taking 0 (Yes)",
      what, n, max))
  end })
  local function partyLine(when)
    local t = {}
    for _, c in ipairs(M.partyMembers()) do
      t[#t + 1] = string.format("c%d %d/%d hp %d/%d mp", c, M.charHp(c),
        M.charMaxHp(c), M.charMp(c), M.charMaxMp(c))
    end
    return string.format("[%s] %s: %s | gil=%d", what, when,
      table.concat(t, "  "), M.gil())
  end
  return M.seqStep({
    M.call(function()
      M.assertEq(M.gil() >= price, true,
        string.format("%s: the party can pay the %d GP (gil %d)", what, price, M.gil()))
      M.log(partyLine("before the night"))
    end),
    M.navTo(opts.spot[1], opts.spot[2], nav),
    M.release(), M.waitFrames(20),
    M.call(function()
      M.assertEq(M.fieldX() == opts.spot[1] and M.fieldY() == opts.spot[2], true,
        string.format("%s: on the keeper's talk spot (%d,%d)", what,
          opts.spot[1], opts.spot[2]))
    end),
    M.driveUntil(function()
      return M.eventRunning() or M.dialogWaiting()
    end, 6000, {
      M.call(function()
        if not (M.hasControl() and M.tileAligned()) then M.setPad({}); return end
        if M.readByte(0x087f + M.readWord(0x0803)) ~= FACE_VAL[face] then
          M.setPad({ [face] = true }); return
        end
        M.setPad((M.frame % 8 < 4) and { "a" } or {})
      end),
    }, what .. ": engage the keeper"),
    M.release(),
    M.driveUntil(function()
      local ok = M.hasControl() and M.tileAligned() and bright() >= 15
             and not M.dialogWaiting() and not M.eventRunning()
      calm = ok and calm + 1 or 0
      return calm >= 30
    end, 30000, {
      M.call(function()
        ph = (ph + 1) % 8
        if C.frame(ph) then return end
        if M.hasControl() and not M.dialogWaiting() then M.setPad({}); return end
        M.setPad(ph < 4 and { "a" } or {})
      end),
    }, what .. ": the night passes"),
    M.release(), M.waitFrames(30),
    M.call(function()
      for _, c in ipairs(M.partyMembers()) do
        M.assertEq(M.charHp(c), M.charMaxHp(c),
          string.format("%s: char %d woke at full hp", what, c))
        M.assertEq(M.charMp(c), M.charMaxMp(c),
          string.format("%s: char %d woke at full mp", what, c))
      end
      M.log(partyLine("after the night"))
    end),
  })
end

-- M.bagArrange: put the listed items at bag slots 0, 1, 2, ... through the
-- real field Item menu, the way a person keeps the combat items on top so a
-- battle heal is one press away, not forty-three (the IAF gauntlet found
-- the Potion at row 43: 1300 frames of active-time menu per heal).
--
-- Mechanics, measured by the care kernel: in the list ($08) the cursor
-- (DP $4B) is the absolute bag slot; A picks the slot up ($19); A on a
-- DIFFERENT slot swaps the two and returns to $08 (A on the same slot would
-- use the item, so this driver never presses it there).  Direction is held,
-- not tapped: the field menu auto-repeats.  Reads and presses only; every
-- swap is verified in the bag ($1869 + slot) before the next.
function M.bagArrange(order, opts)
  opts = opts or {}
  local tag = opts.tag or "bag arrange"
  local ZM, CUR = 0x26, 0x4b
  local mode, n, ph, i = "start", 0, 0, 1
  local job = nil                 -- { id, tgt, from } for the swap in flight
  local swaps = 0
  local function nextJob()
    while i <= #order do
      local id, tgt = order[i], i - 1
      local s = M.invSlotOf(id)
      if s == nil then
        M.log(string.format("[%s] $%02X is not in the bag; skipping its slot", tag, id))
        i = i + 1
      elseif s == tgt then i = i + 1
      else return { id = id, tgt = tgt, from = s } end
    end
    return nil
  end
  local function done() return mode == "done" end
  local function frame()
    ph = (ph + 1) % 12
    n = n + 1
    local st = M.readByte(ZM)
    if mode == "start" then
      job = nextJob()
      if job == nil then
        M.log(string.format("[%s] already in order", tag))
        mode = "done"; M.setPad({}); return
      end
      mode, n = "open", 0
    end
    if mode == "open" then
      if M.mainMenuUp() then mode, n = "item", 0; M.setPad({}); return end
      if n > 1800 then error(string.format("[%s] the menu never opened", tag), 0) end
      M.setPad(ph < 4 and { "x" } or {}); return
    end
    if mode == "item" then                -- main menu row 0 is Item
      if st == 0x08 then mode, n = "pick", 0; M.setPad({}); return end
      if st == 0x05 then
        local cur = M.readByte(CUR)
        if cur == 0 then M.setPad(ph < 4 and { "a" } or {})
        else M.setPad({ [cur > 0 and "up" or "down"] = true }) end
        return
      end
      if n > 1800 then error(string.format("[%s] the Item list never opened (state $%02X)", tag, st), 0) end
      M.setPad(ph < 4 and { "b" } or {}); return
    end
    if mode == "pick" then                -- $08: cursor to the item, A -> $19
      if job == nil then job = nextJob() end
      if job == nil then mode, n = "close", 0; M.setPad({}); return end
      if st == 0x19 then mode, n = "drop", 0; M.setPad({}); return end
      if st ~= 0x08 then M.setPad(ph < 4 and { "b" } or {}); return end
      if n > 2400 then error(string.format("[%s] never picked up $%02X at slot %d", tag, job.id, job.from), 0) end
      local cur = M.readByte(CUR)
      if cur == job.from then M.setPad(ph < 4 and { "a" } or {})
      else M.setPad({ [cur < job.from and "down" or "up"] = true }) end
      return
    end
    if mode == "drop" then                -- $19: cursor to the target, A -> swap
      if st == 0x08 then
        local got = M.readByte(0x1869 + job.tgt)
        M.assertEq(got, job.id, string.format("[%s] $%02X moved to slot %d (from %d)", tag, job.id, job.tgt, job.from))
        swaps = swaps + 1
        job = nil
        mode, n = "pick", 0; M.setPad({}); return
      end
      if st ~= 0x19 then M.setPad({}); return end
      if n > 2400 then error(string.format("[%s] never dropped $%02X at slot %d", tag, job.id, job.tgt), 0) end
      local cur = M.readByte(CUR)
      if cur == job.tgt then M.setPad(ph < 4 and { "a" } or {})
      else M.setPad({ [cur < job.tgt and "down" or "up"] = true }) end
      return
    end
    if mode == "close" then
      if M.hasControl() and not CARE_SCREENS[st] then
        local top = {}
        for k = 0, math.max(#order, 1) - 1 do top[#top + 1] = string.format("$%02X", M.readByte(0x1869 + k)) end
        M.log(string.format("[%s] done: %d swap(s); slots 0..%d = %s", tag, swaps, #order - 1, table.concat(top, " ")))
        mode = "done"; M.setPad({}); return
      end
      if n > 2400 then error(string.format("[%s] the menu never closed", tag), 0) end
      M.setPad(ph < 4 and { "b" } or {}); return
    end
    M.setPad({})
  end
  return M.seqStep({
    M.withReset(
      M.driveUntil(done, opts.maxFrames or 24000, { M.call(frame) }, tag),
      function()   -- as-built (#196): the job list and "done" are per pass
        mode, n, ph, i, job, swaps = "start", 0, 0, 1, nil, 0
      end),
    -- settle the way shopClose does: the field drops a press for a few
    -- frames after the menu closes (gen_sabin_gau's inventory move tapped
    -- X 30 frames after this step and waited 600 for a menu that never
    -- opened, 3/3 seeds)
    M.release(),
    M.waitFrames(30),
  })
end

-- ---------------------------------------------------------------- rows --
-- M.setRows: put characters in the front or back row through the real Order
-- screen.  Reads and pad presses only.
--
-- ExecCmd sets $B3 = $FF at the top of every command, and bit $20 there
-- means "ignore attacker row", so no row penalty is the default; only the
-- weapon-swing setup clears it, and only when the main-hand weapon lacks
-- WEAPON_FLAG::BACK_ROW.  So a back-row character loses damage only on a
-- Fight; EDGAR's Tools, TERRA's Magic and SABIN's Blitz never reach that
-- code and cost nothing.  Damage taken is halved for physical attacks
-- either way.
--
-- The UI, including the two parts that are easy to get wrong:
--   * the Order screen has no main-menu row.  It is reached by pressing
--     left on the main menu ($05); the menu scrolls sideways ($65) to
--     reveal the word "Order", drawn off the visible edge.
--   * the toggle is A twice on the same slot.  MenuState_10 compares
--     zSelIndex ($28) to the cursor ($4B); a second A on a different slot
--     reorders the party instead of flipping a row.  So the cursor must
--     not move between the two presses, and this driver verifies $28
--     before the second press and treats state $11 (the swap) as an
--     error rather than something to recover from.
--   * the row bit is at $1850 + charIdx, bit $20, in the party/order byte
--     rather than the $1600 stat block.  The menu's working copy is
--     $75 + slot.
--
-- spec: { [charIdx] = true (back row) | false (front row) }
-- A no-op, with the menu never opened, when every listed character is
-- already in the right row.
function M.setRows(spec, opts)
  opts = opts or {}
  local tag = opts.tag or "rows"
  local ZM, CUR, SEL, ROWBIT = 0x26, 0x4b, 0x28, 0x20

  local function inParty(c) return (M.readByte(0x1850 + c) & 0x07) ~= 0 end
  local function isBack(c) return (M.readByte(0x1850 + c) & ROWBIT) ~= 0 end
  local function slotOf(c)
    for s = 0, 3 do
      if M.readByte(0x69 + s) == c then return s end
    end
    return nil
  end

  local skip = {}
  local function pick()
    for c, back in pairs(spec) do
      if inParty(c) and isBack(c) ~= back and not skip[c] then return c end
    end
    return nil
  end
  local function anyNeed() return pick() ~= nil end

  local function rowLine()
    local out = {}
    for _, c in ipairs(M.partyMembers()) do
      out[#out + 1] = string.format("c%d=%s", c, isBack(c) and "back" or "front")
    end
    return table.concat(out, " ")
  end

  local phase, done, want, before, tries, fieldZm = 0, false, nil, nil, 0, false

  local function serveFrame()
    phase = (phase + 1) % 12
    local st = M.readByte(ZM)

    if st == 0x11 then
      error(string.format("setRows: state $11 -- the second A landed on a " ..
        "DIFFERENT slot and reordered the party instead of flipping a row " ..
        "(%s)", rowLine()), 0)
    end

    if want ~= nil and isBack(want) ~= before then
      M.log(string.format("[%s] char %d -> %s row", tag, want,
        isBack(want) and "back" or "front"))
      want = nil
    end

    if want == nil then
      want = pick()
      if want == nil then done = true; M.setPad({}); return end
      tries = tries + 1
      if tries > 8 then
        M.log(string.format("[%s] giving up after %d toggles", tag, tries))
        done = true; M.setPad({}); return
      end
      before = isBack(want)
    end

    local slot = slotOf(want)
    if slot == nil then
      M.log(string.format("[%s] char %d has no order-screen slot " ..
        "(slots %d,%d,%d,%d) -- skipping", tag, want, M.readByte(0x69),
        M.readByte(0x6a), M.readByte(0x6b), M.readByte(0x6c)))
      skip[want] = true; want = nil; M.setPad({}); return
    end

    local held
    if st == 0x0f then
      local cur = M.readByte(CUR)
      held = (cur == slot) and { "a" }
          or { [cur < slot and "down" or "up"] = true }
    elseif st == 0x10 then
      -- if the pick-up did not land on the slot we aimed at, back out,
      -- because pressing A here would reorder the party
      held = (M.readByte(SEL) == slot) and { "a" } or { "b" }
    else
      M.setPad({}); return              -- $65 scroll, $12 portrait slide
    end
    M.setPad(phase < 4 and held or {})
  end

  return M.withReset(M.cond(anyNeed, {
    M.logStep(function()
      return string.format("[%s] opening the Order screen: %s", tag, rowLine())
    end),
    -- $26 is the menu's state only while the menu runs; on the map it is
    -- field RAM and can read $05, then $0F, with the party still walkable.
    -- Measured (#326, the fire-out-v1 re-cut, build/attempts/wt/recut/
    -- capture/fire-out-v1.fail1-setrows.log): X presses dropped after the Esper menu
    -- closed, "field menu open" was satisfied 14 frames later by the
    -- field's $05, the LEFT presses walked the map, "Order screen" by its
    -- $0F, the slot table read "0,0,0,208", and "back to the field" was
    -- satisfied after 0 frames.  So the menu counts as up only while the
    -- map has no control (careBackOnMap: false for the whole menu
    -- lifetime on a field map).
    M.driveUntil(function()
      local st = M.readByte(ZM)
      if st == 0x05 and careBackOnMap() and not fieldZm then
        fieldZm = true
        M.log(string.format("[%s] $26 reads $05 with the map in control: not the menu yet", tag))
      end
      return st == 0x05 and not careBackOnMap()
    end, 1800, {
      M.call(function()
        phase = (phase + 1) % 12
        M.setPad(phase < 4 and { "x" } or {})
      end),
    }, tag .. ": field menu open"),
    M.release(), M.waitFrames(10),
    M.driveUntil(function() return M.readByte(ZM) == 0x0f and not careBackOnMap() end, 1800, {
      M.call(function()
        phase = (phase + 1) % 12
        M.setPad(phase < 4 and { "left" } or {})
      end),
    }, tag .. ": LEFT scrolls to the Order screen"),
    M.release(), M.waitFrames(10),
    M.driveUntil(function() return done end, opts.maxFrames or 12000, {
      M.call(serveFrame),
    }, tag .. ": flip the rows that need flipping"),
    M.release(),
    M.driveUntil(function()
      return M.readByte(ZM) == 0x05 or careBackOnMap()
    end, 2400, {
      M.call(function()
        phase = (phase + 1) % 12
        M.setPad(phase < 4 and { "b" } or {})
      end),
    }, tag .. ": back to the main menu"),
    M.release(),
    M.driveUntil(careClose(function() return M.readByte(ZM) ~= 0x05 end),
      2400, {
      M.call(function()
        phase = (phase + 1) % 12
        M.setPad(phase < 4 and { "b" } or {})
      end),
    }, tag .. ": back to the field"),
    M.release(), M.waitFrames(30),
    M.logStep(function()
      return string.format("[%s] done: %s", tag, rowLine())
    end),
    M.call(function()
      for c, back in pairs(spec) do
        if inParty(c) then
          M.assertEq(isBack(c), back, string.format(
            "char %d is in the %s row", c, back and "back" or "front"))
        end
      end
    end),
  }, {
    M.logStep(function()
      return string.format("[%s] already set: %s", tag, rowLine())
    end),
  }), function()
    -- as-built (#196): "done" and the skip list would otherwise let a
    -- repeated pass open the Order screen and flip nothing
    skip, phase, done, want, before, tries, fieldZm = {}, 0, false, nil, nil, 0, false
  end)
end

-- M.equipEsper: equip a specific magicite on the character at char-select
-- position `pos`, through the real Skills -> Espers -> detail -> A walk.
-- Reads and pad presses only.  The list seek is against the live
-- $7e9d89 row->esper table; an esper the save does not own never appears
-- there, so the seek times out instead of equipping the wrong row.
-- `pos` may be a literal char-select row or a function returning one,
-- resolved live at the point the row is actually needed, for a caller
-- whose party order isn't pinned down until runtime.
--
-- The one-owner rule (#151).  The esper detail's A is refused when ANY
-- character wears the stone: _c35574 (skills.asm) scans all sixteen
-- $161E bytes and paints the row grey ($28), and MenuState_4d's A on a
-- grey row plays the invalid sound and shows the "already equipped"
-- message instead of writing the byte.  The first cut waited only for
-- the list to come back and reported "equipped" either way -- measured
-- on fc_landing: "SHIVA -> EDGAR: equipped, back on the list satisfied
-- after 30 frames" while EDGAR's +$1E stayed $FF and TERRA's stayed $02,
-- and every later fight logged "summon refused for char 4 ... stone=$FF".
-- So the stone is freed from its owner FIRST, in the owner's own list:
-- A on an empty row (a $7e9d89 entry of $FF) is the game's unequip
-- (MenuState_1e @2908 writes $FF to +$1E), and that is verified before
-- the target's walk begins.  After the target's walk the worn byte is
-- read back and a mismatch raises, naming what the byte says.  An owner
-- outside the active party cannot be reached through this menu, so that
-- raises too rather than walking a session that cannot succeed.
function M.equipEsper(pos, esperIdx, opts)
  opts = opts or {}
  local tag = opts.tag or ("equip esper " .. esperIdx)
  local ZM, CUR = 0x26, 0x4b
  local ST_MAIN, ST_CHAR, ST_SKILLS, ST_LIST, ST_DETAIL =
    0x05, 0x06, 0x0a, 0x1e, 0x4d
  local GENJULIST = 0x9d89
  -- $26 is the menu's state only while the menu module runs (M.menuRunning); in
  -- the field it is a countdown that passes through 05 (#446)
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function targetPos()
    return type(pos) == "function" and pos() or pos
  end
  local function worn(c) return M.readByte(0x1600 + 37 * c + 0x1E) end
  local function activeParty() return M.readByte(0x1A6D) & 0x07 end
  local function inActiveParty(c)
    local pb = M.readByte(0x1850 + c)
    return (pb & 0x07) ~= 0 and (pb & 0x07) == activeParty()
  end
  local function posOf(c) return (M.readByte(0x1850 + c) >> 3) & 0x03 end
  local function charAt(p)
    for c = 0, 15 do
      if inActiveParty(c) and posOf(c) == p then return c end
    end
    return nil
  end
  local function ownerOf(idx)
    for c = 0, 15 do
      if worn(c) == idx then return c end
    end
    return nil
  end

  -- the walk from the field to one character's esper list
  local function listWalk(what, posFn)
    return {
      M.driveUntil(function() return st() == ST_MAIN end, 1200,
        { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, what .. ": main menu"),
      M.waitFrames(20),
      M.driveUntil(function()
        return st() == ST_MAIN and M.readByte(CUR) == 1
      end, 900, { M.pressButtons({ "down" }, 2), M.waitFrames(10) },
        what .. ": cursor on Skills"),
      M.confirmA(what .. ": character select",
        function() return st() == ST_MAIN and M.readByte(CUR) == 1 end,
        function() return st() == ST_CHAR end),
      M.waitFrames(10),
      M.driveUntil(function()
        return st() == ST_CHAR and M.readByte(CUR) == posFn()
      end, 600, { M.pressButtons({ "down" }, 2), M.waitFrames(10) },
        what .. ": character cursor"),
      M.confirmA(what .. ": skills submenu",
        function() return st() == ST_CHAR and M.readByte(CUR) == posFn() end,
        function() return st() == ST_SKILLS end),
      M.waitFrames(10),
      M.driveUntil(function()
        return st() == ST_SKILLS and M.readByte(CUR) == 0
      end, 600, { M.pressButtons({ "up" }, 2), M.waitFrames(6) },
        what .. ": cursor to Espers"),
      M.confirmA(what .. ": esper list",
        function() return st() == ST_SKILLS and M.readByte(CUR) == 0 end,
        function() return st() == ST_LIST end),
      M.waitFrames(10),
    }
  end

  -- put the list cursor on the first row whose $7e9d89 entry is `value`
  -- (two columns: left/right move one row, up/down two)
  local function seekRow(what, value)
    local seek_ph = 0
    return M.driveUntil(function()
      return st() == ST_LIST and M.readByte(GENJULIST + M.readByte(CUR)) == value
    end, 3000, {
      M.call(function()
        seek_ph = (seek_ph + 1) % 8
        if seek_ph >= 4 then M.setPad({}); return end
        local target
        for r = 0, 26 do
          if M.readByte(GENJULIST + r) == value then target = r; break end
        end
        if not target then M.setPad({}); return end
        local row = M.readByte(CUR)
        local d = target - row
        if d % 2 ~= 0 then
          if row % 2 == 0 then
            M.setPad(row >= 26 and { up = true } or { right = true })
          else
            M.setPad({ left = true })
          end
        else
          M.setPad(d > 0 and { down = true } or { up = true })
        end
      end),
      M.waitFrames(1),
    }, what)
  end

  local function backOut(what)
    return {
      M.driveUntil(menuBack(), 1200,
        { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, what .. ": back out"),
      M.waitFrames(20),
    }
  end

  local owner, target = nil, nil
  local freeSteps = {
    M.logStep(function()
      return string.format("[%s] stone $%02X is worn by char %d (pos %d); " ..
        "freeing it there first (one-owner rule)", tag, esperIdx, owner, posOf(owner))
    end),
  }
  for _, s in ipairs(listWalk(tag .. " (free)", function() return posOf(owner) end)) do
    freeSteps[#freeSteps + 1] = s
  end
  freeSteps[#freeSteps + 1] = seekRow(tag .. " (free): list cursor on an empty row", 0xFF)
  freeSteps[#freeSteps + 1] = M.confirmA(tag .. " (free): unequip",   -- MenuState_1e @2908
    function() return st() == ST_LIST and M.readByte(GENJULIST + M.readByte(CUR)) == 0xFF end,
    function() return worn(owner) == 0xFF end)
  freeSteps[#freeSteps + 1] = M.waitFrames(20)
  freeSteps[#freeSteps + 1] = M.call(function()
    if worn(owner) ~= 0xFF then
      error(string.format("%s: freeing stone $%02X from char %d FAILED -- " ..
        "+$1E still reads $%02X after A on an empty row", tag, esperIdx,
        owner, worn(owner)), 0)
    end
    M.log(string.format("[%s] char %d freed: +$1E reads $FF", tag, owner))
  end)
  for _, s in ipairs(backOut(tag .. " (free)")) do freeSteps[#freeSteps + 1] = s end

  local equipSteps = {}
  for _, s in ipairs(listWalk(tag, targetPos)) do equipSteps[#equipSteps + 1] = s end
  equipSteps[#equipSteps + 1] = seekRow(tag .. ": list cursor on the stone", esperIdx)
  equipSteps[#equipSteps + 1] = M.confirmA(tag .. ": detail",
    function() return st() == ST_LIST and M.readByte(GENJULIST + M.readByte(CUR)) == esperIdx end,
    function() return st() == ST_DETAIL end)
  equipSteps[#equipSteps + 1] = M.waitFrames(20)
  equipSteps[#equipSteps + 1] = M.confirmA(tag .. ": back on the list",   -- MenuState_4d @5902: equip esper
    function() return st() == ST_DETAIL end,
    function() return st() == ST_LIST end)
  equipSteps[#equipSteps + 1] = M.waitFrames(10)
  equipSteps[#equipSteps + 1] = M.call(function()
    local got = worn(target)
    if got ~= esperIdx then
      local who = ownerOf(esperIdx)
      error(string.format("%s: char %d (pos %d) does NOT wear stone $%02X after " ..
        "the walk -- +$1E reads $%02X; the stone is %s.  The detail's A is " ..
        "refused for a stone anyone wears (skills.asm _c35574), and reports " ..
        "nothing else.", tag, target, targetPos(), esperIdx, got,
        who and ("worn by char " .. who) or "worn by nobody"), 0)
    end
    M.log(string.format("[%s] verified: char %d (pos %d) wears $%02X (+$1E)",
      tag, target, targetPos(), got))
  end)
  for _, s in ipairs(backOut(tag)) do equipSteps[#equipSteps + 1] = s end

  return M.seqStep({
    M.call(function()
      target = charAt(targetPos())
      if target == nil then
        error(string.format("%s: no active-party character at char-select " ..
          "position %d", tag, targetPos()), 0)
      end
      owner = ownerOf(esperIdx)
      if owner ~= nil and owner ~= target and not inActiveParty(owner) then
        error(string.format("%s: stone $%02X is worn by char %d, who is not " ..
          "in the active party; this menu cannot free it", tag, esperIdx, owner), 0)
      end
      -- The Skills menu will not open for a member whose status1 holds
      -- $C2 (wound, Petrify, Zombie): field_menu.asm:740-752, @1e9c's
      -- `lda a:$0014,x / and #$c2 / bne @1eb1`.  So neither the stone's
      -- owner (to free it) nor the member receiving it can be reached
      -- there (#406: TERRA, SHIVA's owner, down after IAF battle 1, gave
      -- "SHIVA -> EDGAR (free): skills submenu: 4 A presses on the target
      -- were not taken", build/attempts/wt/v026-driver2/402/ab/new_s28.log.gz).
      -- Say which by name; the caller raises or cures them first.
      for _, who in ipairs({ target, owner ~= target and owner or nil }) do
        local st1 = M.charStatus1(who)
        if (st1 & 0xC2) ~= 0 then
          error(string.format("%s: char %d (%s of stone $%02X) has status1 $%02X "
            .. "(wound/Petrify/Zombie), which the Skills menu refuses -- raise or cure "
            .. "them before moving the stone", tag, who, who == target and "receiving" or "owner",
            esperIdx, st1), 0)
        end
      end
    end),
    M.cond(function() return owner ~= nil and owner == target end, {
      M.logStep(function()
        return string.format("[%s] char %d (pos %d) already wears $%02X; nothing to do",
          tag, target, targetPos(), esperIdx)
      end),
    }, {
      M.cond(function() return owner ~= nil and owner ~= target end, freeSteps, {}),
      M.seqStep(equipSteps),
    }),
  })
end

-- M.loreLoadout(want, opts): put the lores `want` names (ids, most wanted first; a function returning them is read
-- when the step runs) into STRAGO's battle Lore list the way a player does (#512): X, Skills, STRAGO, Lore -- the
-- loadout page (MenuState $80, ot6_lore_page.asm) -- the cursor onto a slot (Up/Down) and R until the slot shows
-- the lore, then B out.  His battle list is his five slots plus Aqua Rake (M.loreList); under AUTO the five are the
-- first five he knows in id order, so a lore past them (GrandTrain at Kefka's Tower) is never offered until slotted.
-- M.loreLoadoutFor picks the slots: the list as it stands, each wanted lore put over the last slot holding no
-- wanted lore.  Nothing to move (every wanted lore he knows is offered) opens no menu.  A wanted lore he has not
-- learned is said and skipped: no page offers it.  Reads and pad presses only; the bytes are read back after.
function M.loreLoadout(want, opts)
  opts = opts or {}
  local tag = opts.tag or "lore loadout"
  local ZM, CUR, ROW = 0x26, 0x4b, 0x4e
  local ST_MAIN, ST_CHAR, ST_SKILLS, ST_LORE, SKILLS_LORE = 0x05, 0x06, 0x0a, 0x80, 4
  local STRAGO = M.STRAGO_ID
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function learned() return M.readByte(0x1D29) | (M.readByte(0x1D2A) << 8) | (M.readByte(0x1D2B) << 16) end
  local function load()
    local t = {}
    for i = 0, M.LORE_SLOTS - 1 do t[#t + 1] = M.readByte(0x1E27 + i) end
    return t
  end
  local function said(t)
    local s = {}
    for _, b in ipairs(t) do s[#s + 1] = b == 0 and "--" or string.format("%02X", b - 1) end
    return table.concat(s, " ")
  end
  local function pos() return (M.readByte(0x1850 + STRAGO) >> 3) & 0x03 end
  return M.lazy(function()
    local ids = type(want) == "function" and want() or want or {}
    local before = load()
    local slots, missing = M.loreLoadoutFor(learned(), before, ids)
    for _, id in ipairs(missing) do
      M.log(string.format("[%s] lore $%02X: STRAGO has not learned it -- no loadout offers it", tag, id))
    end
    if slots == nil then
      return M.logStep(string.format("[%s] every wanted lore he knows is in STRAGO's battle list (loadout %s)",
        tag, said(before)))
    end
    local pb = M.readByte(0x1850 + STRAGO)
    M.assertEq((pb & 0x07) ~= 0 and (pb & 0x07) == (M.readByte(0x1A6D) & 0x07), true,
      tag .. ": STRAGO is in the walking party (the Skills menu shows its own members)")
    M.assertEq(M.charStatus1(STRAGO) & 0xC2, 0, tag .. ": STRAGO stands (the Skills menu refuses a fallen, "
      .. "petrified or zombied member: field_menu.asm's $C2 test)")
    local steps = {
      M.logStep(string.format("[%s] STRAGO's loadout %s -> %s", tag, said(before), (function()
        local t = {}
        for i = 1, M.LORE_SLOTS do t[i] = slots[i] and slots[i] + 1 or 0 end
        return said(t)
      end)())),
      M.driveUntil(function() return st() == ST_MAIN end, 1200,
        { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, tag .. ": main menu"),
      M.waitFrames(20),
      M.driveUntil(function() return st() == ST_MAIN and M.readByte(CUR) == 1 end, 900,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": cursor on Skills"),
      M.confirmA(tag .. ": character select",
        function() return st() == ST_MAIN and M.readByte(CUR) == 1 end,
        function() return st() == ST_CHAR end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_CHAR and M.readByte(CUR) == pos() end, 600,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": cursor on STRAGO"),
      M.confirmA(tag .. ": skills submenu",
        function() return st() == ST_CHAR and M.readByte(CUR) == pos() end,
        function() return st() == ST_SKILLS end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_SKILLS and M.readByte(CUR) == SKILLS_LORE end, 900,
        { M.pressButtons({ "down" }, 2), M.waitFrames(6) }, tag .. ": cursor on Lore"),
      M.confirmA(tag .. ": the Lore page",
        function() return st() == ST_SKILLS and M.readByte(CUR) == SKILLS_LORE end,
        function() return st() == ST_LORE end),
      M.waitFrames(60),
    }
    for i = 1, M.LORE_SLOTS do
      local id = slots[i]
      local stored = before[i]
      local auto = true
      for _, b in ipairs(before) do if b ~= 0 then auto = false end end
      local shows = auto and (M.loreAuto(learned())[i]) or (stored ~= 0 and stored - 1 or nil)
      if id ~= nil and shows ~= id then
        steps[#steps + 1] = M.driveUntil(function() return st() == ST_LORE and M.readByte(ROW) == i - 1 end, 600,
          { M.pressButtons({ "down" }, 2), M.waitFrames(8) },   -- the page opens on slot 0 (Ot6LoreOpen); slots in order
          string.format("%s: cursor on slot %d", tag, i - 1))
        steps[#steps + 1] = M.driveUntil(function() return M.readByte(0x1E27 + i - 1) == id + 1 end, 2400,
          { M.pressButtons({ "r" }, 3), M.waitFrames(12) },
          string.format("%s: R until slot %d holds lore $%02X", tag, i - 1, id))
      end
    end
    steps[#steps + 1] = M.waitFrames(20)
    steps[#steps + 1] = M.driveUntil(menuBack(), 1200,
      { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, tag .. ": back out")
    steps[#steps + 1] = M.waitFrames(20)
    steps[#steps + 1] = M.call(function()
      local got = M.loreList(learned(), load())
      for _, id in ipairs(ids) do
        if (learned() >> id) & 1 == 1 then
          M.assertEq(got[id] == true, true, string.format("%s: lore $%02X in STRAGO's battle list after the page "
            .. "(loadout %s)", tag, id, said(load())))
        end
      end
      M.log(string.format("[%s] STRAGO's loadout now %s", tag, said(load())))
    end)
    return M.seqStep(steps)
  end)
end

-- M.equipWeapon: put a specific item in one gear slot of the character
-- at char-select position `pos`, through the real Equip menu.  States
-- (equip.asm): $36 options (cursor 0 = Equip) -> $55 slot select (default
-- slot 0 = R-Hand) -> $57 item select, whose list rows at $7e9d8a are bag
-- indexes into $1869 (MenuState_57 @992d reads that), so the seek
-- compares the item id under the cursor rather than guessing a row.  The
-- list is pre-filtered by GetValidEquip, so an un-equippable item makes
-- the seek time out rather than equip something else.
--
-- opts.slot names the slot, 0..5 = R-Hand, L-Hand, Helmet, Armor, Relic 1,
-- Relic 2, and it defaults to 0.  The slot list is one vertical column and
-- the cursor lands on row 0, so the seek is that many DOWN presses, read
-- back off the same cursor byte the character and item seeks use rather
-- than counted blind.  The name still says weapon because that is what it
-- is nearly always used for; the slot is the exception.
--
-- One hazard the slot opens up: when the Relic screen is backed out of
-- with the relics changed and a Genji Glove, Gauntlet or Merit Award in
-- the old or the new pair -- one that stays put beside the changed slot
-- included -- the game re-equips by Optimum on its own
-- (CheckReequipRelics, menu/equip.asm; measured on CELES's Genji pair,
-- her ThunderBlade became the Blizzard).  A caller changing relics on
-- such a character owes the deliberate re-equips afterwards
-- (M.dressRelics does them).
--
-- The game's own Optimum picks by attack power alone, with no element
-- awareness, so it can arm a character with a weapon whose element the
-- target absorbs.  An element-aware weapon swap is ordinary fight
-- preparation, and this function is where an input-driven route makes it.
function M.equipWeapon(pos, itemId, opts)
  opts = opts or {}
  local slot = opts.slot or 0
  local tag = opts.tag or string.format("equip %02X slot %d", itemId, slot)
  -- Two cursors, not one.  $4b carries the main menu, the character list and
  -- the item list; the SLOT list is its own cursor at $4e (MenuState_55 and
  -- MenuState_5a both save z4e into z5f, equip.asm:1758, :3005).  Reading
  -- $4b for the slot row is a seek that never arrives.
  local ZM, CUR, SLOTCUR = 0x26, 0x4b, 0x4e
  local ST_MAIN, ST_CHAR = 0x05, 0x06
  -- The Equip menu holds four slots and the two relic rows are a different
  -- menu with its own states, so which menu this walks is decided by the
  -- slot number.  EquipSlotCursorPos has exactly four entries
  -- (equip.asm:79-84) -- R-Hand, L-Hand, Helmet, Armor -- and the relics are
  -- main-menu row 3 (SelectMainMenuOptionTbl, field_menu.asm:3420-3428:
  -- Item, Skills, Equip, Relic, Status, Config, Save), whose Equip option is
  -- likewise cursor 0 (SelectRelicOptionTbl, equip.asm:2910-2912).  Past
  -- that the two walks are the same shape: options -> slot -> item, and the
  -- item list rows are bag indexes at $7e9d8a either way.
  local relic = slot >= 4
  local MAINROW = relic and 3 or 2
  local ST_OPT = relic and 0x59 or 0x36
  local ST_SLOT = relic and 0x5a or 0x55
  local ST_ITEM = relic and 0x5b or 0x57
  local slotRow = relic and (slot - 4) or slot
  -- $26 is the menu's state only while the menu module runs (M.menuRunning); in
  -- the field it is a countdown that passes through 05 (#446)
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function targetPos()
    return type(pos) == "function" and pos() or pos
  end
  local found, stuck, lastCur, ph = false, 0, nil, 0
  return M.seqStep({
    M.driveUntil(function() return st() == ST_MAIN end, 1200,
      { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, tag .. ": main menu"),
    M.waitFrames(20),
    M.driveUntil(function()
      return st() == ST_MAIN and M.readByte(CUR) == MAINROW
    end, 900, { M.pressButtons({ "down" }, 2), M.waitFrames(10) },
      tag .. ": cursor on the menu row"),
    M.confirmA(tag .. ": character select",
      function() return st() == ST_MAIN and M.readByte(CUR) == MAINROW end,
      function() return st() == ST_CHAR end),
    M.waitFrames(10),
    M.driveUntil(function()
      return st() == ST_CHAR and M.readByte(CUR) == targetPos()
    end, 600, { M.pressButtons({ "down" }, 2), M.waitFrames(10) },
      tag .. ": character cursor"),
    M.confirmA(tag .. ": equip options",
      function() return st() == ST_CHAR and M.readByte(CUR) == targetPos() end,
      function() return st() == ST_OPT end),
    M.waitFrames(10),
    M.driveUntil(function()
      return st() == ST_OPT and M.readByte(CUR) == 0
    end, 600, { M.pressButtons({ "left" }, 2), M.waitFrames(10) },
      tag .. ": cursor on the Equip option"),
    M.confirmA(tag .. ": slot select",
      function() return st() == ST_OPT and M.readByte(CUR) == 0 end,
      function() return st() == ST_SLOT end),
    M.waitFrames(10),
    M.driveUntil(function()
      return st() == ST_SLOT and M.readByte(SLOTCUR) == slotRow
    end, 600, { M.pressButtons({ "down" }, 2), M.waitFrames(10) },
      tag .. ": slot cursor"),
    M.confirmA(tag .. ": item list",
      function() return st() == ST_SLOT and M.readByte(SLOTCUR) == slotRow end,
      function() return st() == ST_ITEM end),
    M.waitFrames(10),
    -- The list holds only what this character can wear, so walk it until
    -- the item is under the cursor OR the cursor has stopped moving (the
    -- list's end): an item the character cannot equip never appears, and
    -- the old steer timed out on exactly that (EDGAR offered a Shadow-only
    -- blade at the FC landing, 1800 frames).  opts.result.found reports
    -- which it was, for a caller whose ladder may hold such rungs.
    M.call(function() found, stuck, lastCur, ph = false, 0, nil, 0 end),
    M.driveUntil(function()
      if st() ~= ST_ITEM then return false end
      if M.readByte(0x1869 + M.readByte(0x9d8a + M.readByte(CUR))) == itemId then
        found = true; return true
      end
      return stuck >= 8
    end, 1800, {
      M.call(function()
        -- one press per 12-frame cycle, and the cursor is sampled once per
        -- cycle AFTER the press has had its frames to land: "stuck" counts
        -- presses that moved nothing, never frames (the first cut sampled
        -- every frame and called any list exhausted 8 frames in)
        ph = (ph + 1) % 12
        if ph == 8 then
          local cur = M.readByte(CUR)
          stuck = (cur == lastCur) and stuck + 1 or 0
          lastCur = cur
        end
        M.setPad(ph < 2 and { "down" } or {})
      end),
    }, tag .. ": list cursor on the item (or the list's end)"),
    M.release(),
    M.cond(function() return found end, {
      opts.refusable and (function()
        -- opts.refusable: the game may refuse the item on A (CheckCanEquipItem,
        -- menu/equip.asm MenuState_57: a second weapon in the off hand without the
        -- Genji Glove's bit buzzes and the list stays up).  One A on the settled
        -- list, then up to 90 frames for the slot list; opts.result.refused says
        -- which it was.
        local n = 0
        return M.seqStep({
          M.driveUntil(function() return st() == ST_SLOT or n > 90 end, 600, {
            M.call(function()
              if n == 0 and not (st() == ST_ITEM and M.menuListSettled()) then M.setPad({}); return end
              n = n + 1
              M.setPad(n <= 2 and { "a" } or {})
            end),
          }, tag .. ": the A taken or refused"),
          M.release(),
          M.call(function()
            local refused = st() ~= ST_SLOT
            M.log(string.format("[%s] $%02X %s", tag, itemId, refused
              and "refused: the list stays up and the slot keeps what it had" or "taken: back on slots"))
            if opts.result then opts.result.refused = refused end
          end),
        })
      end)() or M.confirmA(tag .. ": equipped, back on slots",
        function()
          return st() == ST_ITEM and M.readByte(0x1869 + M.readByte(0x9d8a + M.readByte(CUR))) == itemId
        end,
        function() return st() == ST_SLOT end),
      M.call(function() if opts.result then opts.result.found = true end end),
    }, {
      M.call(function()
        M.log(string.format("[%s] $%02X is not in this character's list (unequippable); the slot keeps what it had", tag, itemId))
        if opts.result then opts.result.found = false end
      end),
    }),
    M.driveUntil(menuBack(), 1200,
      { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, tag .. ": back out"),
    M.waitFrames(20),
  })
end

-- M.removeEquip(charId, slot, opts): take what one gear slot (0..3: R-Hand,
-- L-Hand, Helmet, Armor) of an active-party member holds back to the bag,
-- through Equip -> Rmove (menu/equip.asm: options $36, column 2 Remove;
-- slot select $56, whose A puts the slot's item back through IncItemQty and
-- empties it).  A slot already empty is a no-op; the slot is asserted empty
-- after.  Reads and presses only.
function M.removeEquip(charId, slot, opts)
  opts = opts or {}
  local tag = opts.tag or string.format("remove slot %d", slot)
  local ZM, CUR, SLOTCUR = 0x26, 0x4b, 0x4e
  local ST_MAIN, ST_CHAR, ST_OPT, ST_SLOT = 0x05, 0x06, 0x36, 0x56
  local pos, base
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function held() return M.readByte(base + 0x1F + slot) end
  return M.seqStep({
    M.call(function()
      -- charId may be a function: a caller that picks the member from the live save
      if type(charId) == "function" then charId = charId() end
      base = 0x1600 + 37 * charId
      local partyByte = M.readByte(0x1850 + charId)
      M.assertEq(partyByte & 0x07, M.readByte(0x1A6D) & 0x07, tag .. ": character is in the active party")
      pos = (partyByte >> 3) & 0x03
      M.log(string.format("[%s] char=%d row=%d slot %d holds $%02X", tag, charId, pos, slot, held()))
    end),
    M.cond(function() return held() ~= 0xFF end, {
      M.driveUntil(function() return st() == ST_MAIN end, 1200,
        { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, tag .. ": main menu"),
      M.waitFrames(20),
      M.driveUntil(function() return st() == ST_MAIN and M.readByte(CUR) == 2 end, 900,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": cursor on the Equip row"),
      M.confirmA(tag .. ": character select",
        function() return st() == ST_MAIN and M.readByte(CUR) == 2 end,
        function() return st() == ST_CHAR end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_CHAR and M.readByte(CUR) == pos end, 600,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": character cursor"),
      M.confirmA(tag .. ": equip options",
        function() return st() == ST_CHAR and M.readByte(CUR) == pos end,
        function() return st() == ST_OPT end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_OPT and M.readByte(CUR) == 2 end, 600,
        { M.pressButtons({ "right" }, 2), M.waitFrames(10) }, tag .. ": cursor on the Rmove option"),
      M.confirmA(tag .. ": remove slot select",
        function() return st() == ST_OPT and M.readByte(CUR) == 2 end,
        function() return st() == ST_SLOT end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_SLOT and M.readByte(SLOTCUR) == slot end, 600,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": slot cursor"),
      M.confirmA(tag .. ": removed",
        function() return st() == ST_SLOT and M.readByte(SLOTCUR) == slot end,
        function() return held() == 0xFF end),
      M.driveUntil(menuBack(), 1200,
        { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, tag .. ": back out"),
      M.waitFrames(20),
    }, {}),
    M.call(function() M.assertEq(held(), 0xFF, string.format("%s: slot %d is empty", tag, slot)) end),
  })
end

-- M.equipLoadout: equip one named character by item, never by Optimum.
-- `items` is an ordered list of `{ slot, item }` pairs, where slot 0..5 is
-- R-Hand, L-Hand, Helmet, Armor, Relic 1, Relic 2.  The character-select
-- row is read from the live party record after the run starts, so callers
-- name the character rather than assuming a party order.  An item already
-- in its intended slot is a no-op; every other item must be in the bag or
-- the run fails before opening a menu whose list can never find it.
--
-- This is the deliberate counterpart to the game's own Equip -> Optimum.
-- A route states the loadout it wants and why at the call site; this helper
-- only makes that decision resilient to an upstream step having already
-- equipped part of it.
function M.equipLoadout(charId, items, opts)
  opts = opts or {}
  local tag = opts.tag or string.format("character %d loadout", charId)
  local base = 0x1600 + 37 * charId
  local pos
  local steps = {
    M.call(function()
      local partyByte = M.readByte(0x1850 + charId)
      local active = M.readByte(0x1A6D) & 0x07
      M.assertEq(partyByte & 0x07, active,
        tag .. ": character is in the active party")
      pos = (partyByte >> 3) & 0x03
      M.log(string.format("[%s] char=%d row=%d before=%02X %02X %02X %02X %02X %02X",
        tag, charId, pos, M.readByte(base + 0x1F), M.readByte(base + 0x20),
        M.readByte(base + 0x21), M.readByte(base + 0x22),
        M.readByte(base + 0x23), M.readByte(base + 0x24)))
    end),
  }
  -- opts.optional: a rung the character cannot wear (the Equip list never
  -- offers it) is logged and left, not asserted -- a kit LADDER names
  -- candidates, and which of them this character can wear is the game's
  -- call, read from its own list.
  local results = {}
  for _, spec in ipairs(items) do
    local slot, item = spec[1], spec[2]
    local res = { found = nil }
    results[#results + 1] = res
    steps[#steps + 1] = M.cond(function()
      if M.readByte(base + 0x1F + slot) == item then return false end
      M.assertEq(M.invCountOf(item) > 0, true, string.format(
        "%s: item $%02X for slot %d is in the bag", tag, item, slot))
      return true
    end, {
      M.equipWeapon(function() return pos end, item,
        { slot = slot, tag = string.format("%s slot %d item $%02X", tag, slot, item),
          result = res }),
    }, {})
  end
  steps[#steps + 1] = M.call(function()
    for i, spec in ipairs(items) do
      local slot, item = spec[1], spec[2]
      if opts.optional and results[i].found == false then
        M.log(string.format("[%s] slot %d: $%02X was not wearable; slot holds $%02X", tag, slot, item, M.readByte(base + 0x1F + slot)))
      else
        M.assertEq(M.readByte(base + 0x1F + slot), item, string.format(
          "%s: slot %d holds item $%02X", tag, slot, item))
      end
    end
    M.log(string.format("[%s] char=%d after=%02X %02X %02X %02X %02X %02X",
      tag, charId, M.readByte(base + 0x1F), M.readByte(base + 0x20),
      M.readByte(base + 0x21), M.readByte(base + 0x22),
      M.readByte(base + 0x23), M.readByte(base + 0x24)))
  end)
  return M.seqStep(steps)
end

-- M.equipKit: dress SEVERAL slots of one character in one Equip session
-- and one Relic session -- open the menu once, walk slot -> item -> back
-- on slots for each entry, B out once -- rather than M.equipLoadout's full
-- open/close per item.  Built for the IAF deck, where the only window a
-- benched-then-selected character can be dressed in is the short field
-- gap between two waves (the wave timers run while the menu is CLOSED and
-- pause while it is open, so what costs is the number of round trips).
--
-- `items` is an ordered list of { slot, item } with slot 0..5 as
-- equipLoadout's.  opts.ladder = true makes entries for the same slot
-- CANDIDATES in order (list the strongest first): once a slot holds one
-- of them, its later entries are skipped.  An item the character cannot
-- wear never appears in the game's list; that is detected as the list's
-- end (the per-press stuck counter, equipWeapon's) and logged, and the
-- slot keeps what it had.  Reads and presses only.
function M.equipKit(charId, items, opts)
  opts = opts or {}
  local tag = opts.tag or string.format("kit char %d", charId)
  local base = 0x1600 + 37 * charId
  local ZM, CUR, SLOTCUR = 0x26, 0x4b, 0x4e
  local ST_MAIN, ST_CHAR = 0x05, 0x06
  -- $26 is the menu's state only while the menu module runs (M.menuRunning); in
  -- the field it is a countdown that passes through 05 (#446)
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function slotByte(slot) return M.readByte(base + 0x1F + slot) end
  local pos
  local doneSlot = {}
  local function session(relic, list)
    if #list == 0 then return {} end
    local MAINROW = relic and 3 or 2
    local ST_OPT = relic and 0x59 or 0x36
    local ST_SLOT = relic and 0x5a or 0x55
    local ST_ITEM = relic and 0x5b or 0x57
    local stag = tag .. (relic and " (relics)" or " (gear)")
    local function anyToDo()
      for _, it in ipairs(list) do
        local slot, item = it[3], it[2]
        if not doneSlot[slot] and slotByte(slot) ~= item and M.invCountOf(item) > 0 then return true end
      end
      return false
    end
    local steps = {
      -- a session right after another menu (a care stop's close) must not
      -- read the closing menu's $05 as its own: settle in the field first
      -- (the escape's post-Atma kit saw "main menu" in 3 frames and then
      -- steered a cursor that was not there)
      M.waitUntil(function() return menuHome() and st() ~= ST_MAIN end, 600,
        stag .. ": field settled before the menu", 5),
      M.waitFrames(20),
      M.driveUntil(function() return st() == ST_MAIN end, 1200,
        { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, stag .. ": main menu"),
      M.waitFrames(20),
      M.driveUntil(function() return st() == ST_MAIN and M.readByte(CUR) == MAINROW end, 900,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, stag .. ": cursor on the menu row"),
      M.confirmA(stag .. ": character select",
        function() return st() == ST_MAIN and M.readByte(CUR) == MAINROW end,
        function() return st() == ST_CHAR end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_CHAR and M.readByte(CUR) == pos end, 600,
        { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, stag .. ": character cursor"),
      M.confirmA(stag .. ": equip options",
        function() return st() == ST_CHAR and M.readByte(CUR) == pos end,
        function() return st() == ST_OPT end),
      M.waitFrames(10),
      M.driveUntil(function() return st() == ST_OPT and M.readByte(CUR) == 0 end, 600,
        { M.pressButtons({ "left" }, 2), M.waitFrames(10) }, stag .. ": cursor on the Equip option"),
      M.confirmA(stag .. ": slot select",
        function() return st() == ST_OPT and M.readByte(CUR) == 0 end,
        function() return st() == ST_SLOT end),
      M.waitFrames(10),
    }
    for _, it in ipairs(list) do
      local slotRow, item, slot = it[1], it[2], it[3]
      local itag = string.format("%s slot %d item $%02X", stag, slot, item)
      local found, stuck, lastCur, ph = false, 0, nil, 0
      steps[#steps + 1] = M.cond(function()
        if doneSlot[slot] then return false end
        if slotByte(slot) == item then doneSlot[slot] = opts.ladder or nil; return false end
        if M.invCountOf(item) < 1 then
          M.log(string.format("[%s] $%02X is not in the bag; skipped", itag, item)); return false
        end
        return true
      end, {
        M.driveUntil(function() return st() == ST_SLOT and M.readByte(SLOTCUR) == slotRow end, 600,
          { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, itag .. ": slot cursor"),
        M.confirmA(itag .. ": item list",
          function() return st() == ST_SLOT and M.readByte(SLOTCUR) == slotRow end,
          function() return st() == ST_ITEM end),
        M.waitFrames(10),
        M.call(function() found, stuck, lastCur, ph = false, 0, nil, 0 end),
        M.driveUntil(function()
          if st() ~= ST_ITEM then return false end
          if M.readByte(0x1869 + M.readByte(0x9d8a + M.readByte(CUR))) == item then
            found = true; return true
          end
          return stuck >= 8
        end, 1800, {
          M.call(function()
            ph = (ph + 1) % 12
            if ph == 8 then
              local cur = M.readByte(CUR)
              stuck = (cur == lastCur) and stuck + 1 or 0
              lastCur = cur
            end
            M.setPad(ph < 2 and { "down" } or {})
          end),
        }, itag .. ": list cursor on the item (or the list's end)"),
        M.release(),
        M.cond(function() return found end, {
          M.confirmA(itag .. ": equipped, back on slots",
            function()
              return st() == ST_ITEM and M.readByte(0x1869 + M.readByte(0x9d8a + M.readByte(CUR))) == item
            end,
            function() return st() == ST_SLOT end),
          M.call(function()
            M.assertEq(slotByte(slot), item, itag .. ": the slot holds it")
            if opts.ladder then doneSlot[slot] = true end
            M.log(string.format("[%s] slot %d <- $%02X", stag, slot, item))
          end),
        }, {
          M.call(function()
            M.log(string.format("[%s] $%02X is not in this character's list (unequippable); slot %d keeps $%02X",
              stag, item, slot, slotByte(slot)))
          end),
          M.driveUntil(function() return st() == ST_SLOT end, 300,
            { M.pressButtons({ "b" }, 2), M.waitFrames(10) }, itag .. ": back to slots"),
        }),
        M.waitFrames(10),
      }, {})
    end
    steps[#steps + 1] = M.driveUntil(menuBack(), 1200,
      { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, stag .. ": back out")
    steps[#steps + 1] = M.waitFrames(20)
    -- the whole session is skipped when nothing in it is left to do
    return { M.cond(anyToDo, steps, { M.logStep(function() return "[" .. stag .. "] nothing to do" end) }) }
  end
  local gear, relics = {}, {}
  for _, spec in ipairs(items) do
    local slot, item = spec[1], spec[2]
    if slot >= 4 then relics[#relics + 1] = { slot - 4, item, slot }
    else gear[#gear + 1] = { slot, item, slot } end
  end
  local function six()
    return string.format("%02X %02X %02X %02X %02X %02X", slotByte(0), slotByte(1),
      slotByte(2), slotByte(3), slotByte(4), slotByte(5))
  end
  local steps = {
    M.call(function()
      local partyByte = M.readByte(0x1850 + charId)
      M.assertEq(partyByte & 0x07, M.readByte(0x1A6D) & 0x07, tag .. ": character is in the active party")
      -- the Equip and Relic menus refuse a member who is down, petrified or a zombie: the character select
      -- takes no A for them (#273: the Goddess's element dress on EDGAR at 0 HP, "equip options: 4 A presses
      -- on the target were not taken"); the caller revives first (M.fieldCare) or leaves them out
      M.assertEq(M.relicMenuRefuses(charId), false, string.format("%s: char %d is up for the Equip menu (HP %d, "
        .. "status1 $%02X)", tag, charId, M.charHp(charId), M.charStatus1(charId)))
      pos = (partyByte >> 3) & 0x03
      doneSlot = {}
      M.log(string.format("[%s] char=%d row=%d before=%s", tag, charId, pos, six()))
    end),
  }
  for _, s in ipairs(session(false, gear)) do steps[#steps + 1] = s end
  for _, s in ipairs(session(true, relics)) do steps[#steps + 1] = s end
  steps[#steps + 1] = M.call(function()
    M.log(string.format("[%s] char=%d after=%s", tag, charId, six()))
  end)
  -- opts.absorbs (#404): the species of the fights ahead (a list of
  -- species ids, or a function returning one).  The Relic menu re-equips
  -- by Optimum, element-blind, whenever a two-weapon relic is involved; a
  -- hand it (or the kit) left holding a weapon one of them absorbs is
  -- re-armed here, from the ROM, before the session counts as done.
  if opts.absorbs then
    steps[#steps + 1] = M.absorbSafeArms({ charId }, opts.absorbs, { tag = tag .. " (absorb-safe arms)" })
  end
  return M.seqStep(steps)
end

-- ---------------------------------------------------------- the gear policy --
-- Buy power with gil (#434; docs/guidelines.md "Buy power with gil"): at a
-- town with weapon and armor counters, upgrade the seated party the way a
-- player would, keeping the supply reserve, and put the upgrades on.  One
-- shared policy for every generator:
--
--   M.gearStop(opts)   standing on a town map with control: walk to each of
--                      the town's weapon and armor counters (GEAR_TOWNS,
--                      decoded from the map and event data), buy what the
--                      plan says, come back out, and dress the party.
--   M.gearBuy(opts)    with a weapon/armor/vendor counter open at its
--                      options window ($25, M.shopTalk's exit): plan from
--                      the live state and buy.
--   M.gearDress(opts)  equip each seated member from the bag where the bag
--                      holds a better piece than the one worn.
--
-- What it scores (M.gearValue), per character and slot, from ItemProp:
-- weapon power, defense and magic defense, evade and magic block (+26),
-- the stat bonuses (+16/+17), elemental halves/absorbs/nulls and
-- weaknesses (+15, +22..+24), status protection (+6/+7) and granted
-- statuses (+8); and OT6's break keys: a weapon's class (Ot6WeapClassTbl)
-- and its element are keys, so a weapon that brings a key nobody else in
-- the party holds is worth GEAR_KEY more for each, and one that drops a key
-- only it held is worth that much less (keep the pierce or the blunt
-- holder, and the bolt blade: the first cut counted the class alone and
-- traded solo CELES's ThunderBlade for a Morning Star, and wor_tzen_door
-- wiped twice, "class=worn down", against a run that never lost).  A weapon a
-- member's command needs keeps its property: Runic needs a runic blade,
-- SwdTech a swdtech one (ItemProp +19 bits 7 and 1).
--
-- What it leaves alone: the relic slots (the Ribbon, relic kits and
-- dressRelics own them), Espers, both hands of a member under a two-weapon
-- relic (a kit's pair; kitHand below), and any slot opts.keep names.  A route's
-- deliberate weapon (an element-safe swap, a Genji pair) is re-equipped by
-- its own kit step after this, as before.
--
-- The budget is the purse less the supply reserve: what the supply band
-- (tools/audit_supplies.py: Tonic ~5L cap 99, Potion ~1.5L min 10 cap 79,
-- Fenix ~L cap 20, Tincture ~L/4, Revivify 3) would cost to refill from the
-- bag at the party's level, plus an eighth of the whole band's price for
-- the legs' spend, plus opts.reserve.  (The first cut priced the band two
-- levels ahead plus a quarter, and left Mobliz's L14 party a budget of
-- -3594 on 10,331 gil: gau_joined "[gear Mobliz shop 9 (Weapon)] gil
-- 10331, reserve 13925".)

local GEAR_KEY = 30
M.GEAR_KEY = GEAR_KEY
local GEAR_NAMES = { [0] = "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR", "SABIN",
  "CELES", "STRAGO", "RELM", "SETZER", "MOG", "GAU", "GOGO", "UMARO" }
local GEAR_EVADE = { [0] = 0, 10, 20, 30, 40, 50, -10, -20, -30, -40, -50 }
-- slot -> the ItemProp type it takes (slot 1 takes a shield, or a weapon
-- under a two-weapon relic)
local GEAR_SLOT_TYPE = { [0] = 1, [1] = 3, [2] = 4, [3] = 2 }
local CMD_SWDTECH, CMD_RUNIC = 7, 11
local PROP_SWDTECH, PROP_RUNIC = 0x02, 0x80

local function gearRec(id) return (M.sym("ItemProp") & 0x3FFFFF) + id * 30 end
local function gearByte(id, off) return M.readRomByte(gearRec(id) + off) end
local function gearType(id)
  local t = gearByte(id, 0)
  if (t & 0x80) ~= 0 then return nil end
  return t & 0x07
end
local function bits(v) local n = 0; while v ~= 0 do n = n + (v & 1); v = v >> 1 end; return n end
local function gearName(id)
  if id == nil or id == 0xFF then return "(empty)" end
  return string.format("$%02X", id)
end
local function charRec(c) return 0x1600 + 37 * c end
local function gearWorn(c, slot) return M.readByte(charRec(c) + 0x1F + slot) end
-- M.equipWord(id): the item's equip word, ItemProp +$01, a 16-bit mask by
-- actor (the Dragoon Boots lent spears in v0.51-v0.56; #588 took that out).
function M.equipWord(id)
  if id == nil or id == 0xFF then return 0 end
  local ip = M.sym("ItemProp") & 0x3FFFFF
  return M.readRomByte(ip + id * 30 + 1) | (M.readRomByte(ip + id * 30 + 2) << 8)
end

-- M.canEquipNow(ch, id): character block ch may hold item id as the Equip
-- menu decides it today (GetCharEquipMask, menu/equip.asm): the actor's
-- bit, plus bit 15 under a Merit Award (relic +12 bit 5) or for the
-- revealed Leo (GOGO's slot once event switch $00E0 is set, #552), tested
-- against M.equipWord.
function M.canEquipNow(ch, id)
  if id == nil or id == 0xFF then return false end
  local actor = M.charActor(ch)
  if actor > 15 then return false end
  local mask = 1 << actor
  local ip = M.sym("ItemProp") & 0x3FFFFF
  for s = 0, 1 do
    local r = M.readByte(0x1600 + 37 * ch + 0x23 + s)
    if r ~= 0xFF and (M.readRomByte(ip + r * 30 + 12) & 0x20) ~= 0 then mask = mask | 0x8000 end
  end
  if actor == 12 and (M.readByte(0x1E80 + (0xE0 >> 3)) & (1 << (0xE0 & 7))) ~= 0 then mask = mask | 0x8000 end
  return (M.equipWord(id) & mask) ~= 0
end

local function wearable(c, id)
  if id == nil or id == 0xFF then return false end
  local mask = M.equipWord(id)
  if (gearByte(id, 2) & 0x40) ~= 0 then return false end    -- an Imp item
  return ((mask >> c) & 1) == 1
end
local function relicBits(c, off)
  local v = 0
  for s = 4, 5 do
    local r = gearWorn(c, s)
    if r ~= 0xFF then v = v | gearByte(r, off) end
  end
  return v
end
-- slot 1 takes a weapon under a Genji Glove (relic +12 bit 4), and is left
-- empty under a Gauntlet (bit 3) whose two-handed grip an empty hand buys
local function leftHand(c)
  local rb = relicBits(c, 12)
  if (rb & 0x10) ~= 0 then return "weapon" end
  if (rb & 0x08) ~= 0 and gearWorn(c, 1) == 0xFF then return "none" end
  return "shield"
end
-- A member under a two-weapon relic wears a pair the route chose (a kit's
-- Genji pair: SABIN's two Fire Knuckles, CELES's Blizzard and ThunderBlade),
-- so the policy leaves both hands to the kit, as it leaves the relics
-- (#434: qualification at ba554e0d traded one of SABIN's Fire Knuckles for a
-- Poison Claw and CELES's ThunderBlade for a second Enhancer before
-- Darill's Tomb, and battle_cointoss, battle_passside and battle_setzergrey
-- went red on the wor-tomb-v1 that made, where main's fresh play passes).
local function kitHand(c, slot)
  return slot <= 1 and (relicBits(c, 12) & 0x10) ~= 0
end

local function hasCommand(c, cmd)
  for k = 0, 3 do if M.readByte(charRec(c) + 0x16 + k) == cmd then return true end end
  return false
end
local function nib(v) if (v & 8) ~= 0 then return -(v & 7) end return v & 7 end

-- M.gearValue(c, id): what an item is worth on character c, before keys.
-- Points are battle/defense power; everything else is priced against them.
function M.gearValue(c, id)
  if id == nil or id == 0xFF then return 0 end
  local t = gearType(id)
  -- a weapon whose blow heals what it hits (ItemProp +27 high nibble $0C, battle_main.asm AttackerEffect_0c: the
  -- Heal Rod) is no weapon to fight with: the game's own Optimum skips it (equip.asm ImpItem), and RELM wearing it
  -- healed the White Drgn by every Fight (#485: the Tzen house's Heal Rod; build/attempts/wt/v038-wor-sweeps-a/
  -- chain/chain5.log.gz, wor_veldt's three wipes, the dragon's HP back at 18500)
  if t == 1 and M.weaponHeals(id) then return -1000 end
  local v = 0
  local stats = gearByte(id, 16) | (gearByte(id, 17) << 8)
  for k = 0, 3 do v = v + 3 * nib((stats >> (4 * k)) & 0x0F) end
  local prot = gearByte(id, 6) | (gearByte(id, 7) << 8)
  -- Death/Petrify/Zombie (status 1 bits 7, 6, 1) at double weight
  v = v + 4 * bits(prot) + 4 * bits(prot & 0xC2)
  v = v + 10 * bits(gearByte(id, 8))
  if t == 1 then
    v = v + gearByte(id, 20)
  else
    v = v + gearByte(id, 20) + gearByte(id, 21)
    local ev = gearByte(id, 26)
    v = v + ((GEAR_EVADE[ev & 0x0F] or 0) + (GEAR_EVADE[(ev >> 4) & 0x0F] or 0)) // 2
    v = v + 4 * bits(gearByte(id, 15)) + 8 * bits(gearByte(id, 22))
      + 6 * bits(gearByte(id, 23)) - 6 * bits(gearByte(id, 24))
  end
  return v
end

-- a weapon's break keys: its class (Ot6WeapClassTbl, bits 0-3) and its
-- element (ItemProp +15, bits 8-15) -- a weapon chips both
-- (docs/design/weapon-classes.md "Weapons as chip carriers")
local function weaponKeys(id)
  return M.weaponClass(id) | (gearByte(id, 15) << 8)
end
M.gearWeaponKeys = weaponKeys

-- the break keys the other hands hold: every weapon in a seated (or
-- planned) member's hands but (c, slot)'s, read through `wornOf`
local function keysElsewhere(members, wornOf, c, slot)
  local k = 0
  for _, m in ipairs(members) do
    for s = 0, 1 do
      if not (m == c and s == slot) then
        local id = wornOf(m, s)
        if id ~= 0xFF and gearType(id) == 1 then k = k | weaponKeys(id) end
      end
    end
  end
  return k
end

-- does item `id` fit character c's slot (type, mask, and what the slot's
-- command needs)?
local function fits(c, slot, id)
  if not wearable(c, id) then return false end
  local t = gearType(id)
  if slot == 1 then
    local lh = leftHand(c)
    if lh == "none" then return false end
    if t ~= (lh == "weapon" and 1 or 3) then return false end
  elseif t ~= GEAR_SLOT_TYPE[slot] then
    return false
  end
  if t == 1 and slot == 0 then
    local p = gearByte(id, 19)
    if hasCommand(c, CMD_RUNIC) and (p & PROP_RUNIC) == 0 then return false end
    if hasCommand(c, CMD_SWDTECH) and (p & PROP_SWDTECH) == 0 then return false end
  end
  return true
end

-- the score of `id` in (c, slot) given the other hands' keys
local function slotScore(c, slot, id, others)
  if id == 0xFF then return 0 end
  local v = M.gearValue(c, id)
  if gearType(id) == 1 then v = v + GEAR_KEY * bits(weaponKeys(id) & ~others) end
  return v
end

-- the bag, as id -> count
local function bagCounts()
  local out = {}
  for s = 0, 255 do
    local id, n = M.readByte(0x1869 + s), M.readByte(0x1969 + s)
    if id ~= 0xFF and n > 0 then out[id] = (out[id] or 0) + n end
  end
  return out
end

local function seated()
  local act, out = M.readByte(0x1A6D) & 0x07, {}
  for c = 0, 15 do
    if (M.readByte(0x1850 + c) & 0x07) == act then out[#out + 1] = c end
  end
  return out
end
M.seatedMembers = seated

-- M.gearReserve(opts): the gil the policy will not spend (the comment at
-- the top of this section), and a line saying how it was reached.
function M.gearReserve(opts)
  opts = opts or {}
  local lv = M.activeTopLevel()
  local ahead = lv
  local band = {
    { 0xE8, math.min(99, 5 * ahead) },                          -- Tonic
    { 0xE9, math.min(79, math.max(10, -(-3 * ahead // 2))) },   -- Potion
    { 0xF0, math.min(20, ahead) },                              -- Fenix Down
    { 0xEB, -(-ahead // 4) },                                   -- Tincture
    { 0xF1, 3 },                                                -- Revivify
  }
  local short, whole = 0, 0
  for _, b in ipairs(band) do
    local p = M.itemPrice(b[1])
    short = short + p * math.max(0, b[2] - M.invCountOf(b[1]))
    whole = whole + p * b[2]
  end
  local extra = opts.reserve or 0
  local r = short + whole // 8 + extra
  return r, string.format("reserve %d = band shortfall %d + an eighth of the L%d band %d + %d",
    r, short, ahead, whole, extra)
end

-- M.gearPlan(stock, opts): what to buy from `stock` (a list of item ids on
-- the open counter, with prices) for the seated party and opts.joining,
-- within the purse less the reserve (opts.pairs: plan the hands of a
-- two-weapon relic's wearer too, for a test of the weapon rules).  Returns a list of
-- { char, slot, item, gain, price } in buying order, and logs every pick.
function M.gearPlan(stock, opts)
  opts = opts or {}
  local tag = opts.tag or "gear"
  local members = seated()
  for _, j in ipairs(opts.joining or {}) do
    local dup = false
    for _, m in ipairs(members) do if m == j then dup = true end end
    if not dup then members[#members + 1] = j end
  end
  local keep = opts.keep or {}
  local bag = bagCounts()
  local planned = {}            -- c -> slot -> id (what the plan puts on)
  local function wornOf(c, s)
    if planned[c] and planned[c][s] then return planned[c][s] end
    return gearWorn(c, s)
  end
  local reserve, why = M.gearReserve(opts)
  local budget = M.gil() - reserve
  M.log(string.format("[%s] gil %d, %s: budget %d", tag, M.gil(), why, budget))
  -- every (member, slot) candidate: the best of the stock that beats both
  -- what is worn and the bag's best, scored against the other hands' keys
  -- as the plan so far leaves them.  One pick at a time, the biggest
  -- upgrade the budget still covers, and the rest scored again: a key the
  -- first pick brings is no longer new to the second (the first cut scored
  -- all at once and bought LOCKE two Full Moons at Narshe, each for the
  -- blunt key the other was bringing).
  local function candidates(decided)
    local cands = {}
    for _, c in ipairs(members) do
      for slot = 0, 3 do
        if not (keep[c] and keep[c][slot]) and (opts.pairs or not kitHand(c, slot))
            and not decided[c * 8 + slot] then
          local others = keysElsewhere(members, wornOf, c, slot)
          local cur = gearWorn(c, slot)
          local curScore = (cur == 0xFF or fits(c, slot, cur)) and slotScore(c, slot, cur, others) or 0
          local base = curScore
          for id, n in pairs(bag) do
            if n > 0 and fits(c, slot, id) then base = math.max(base, slotScore(c, slot, id, others)) end
          end
          local best, bestScore, bestPrice = nil, base, 0
          for _, it in ipairs(stock) do
            if fits(c, slot, it.id) then
              local s = slotScore(c, slot, it.id, others)
              if s > bestScore or (s == bestScore and best and it.price < bestPrice) then
                best, bestScore, bestPrice = it.id, s, it.price
              end
            end
          end
          if best then
            cands[#cands + 1] = { char = c, slot = slot, item = best, gain = bestScore - base,
              price = bestPrice, from = cur, fromScore = curScore, base = base, score = bestScore }
          end
        end
      end
    end
    table.sort(cands, function(a, b)
      if a.gain ~= b.gain then return a.gain > b.gain end
      if a.price ~= b.price then return a.price < b.price end
      if a.char ~= b.char then return a.char < b.char end
      return a.slot < b.slot
    end)
    return cands
  end
  local function say(k, verdict)
    M.log(string.format("[%s] %s slot %d: %s (score %d, bag best %d) -> %s score %d, gain %d, %d GP: %s",
      tag, GEAR_NAMES[k.char] or tostring(k.char), k.slot, gearName(k.from), k.fromScore, k.base,
      gearName(k.item), k.score, k.gain, k.price, verdict))
  end
  local out, decided = {}, {}
  while true do
    local cands, pick = candidates(decided), nil
    for _, k in ipairs(cands) do
      if k.price <= budget then pick = k; break end
    end
    if pick == nil then
      for _, k in ipairs(cands) do say(k, "over the budget " .. budget) end
      break
    end
    say(pick, "BUY")
    budget = budget - pick.price
    decided[pick.char * 8 + pick.slot] = true
    planned[pick.char] = planned[pick.char] or {}
    planned[pick.char][pick.slot] = pick.item
    out[#out + 1] = pick
  end
  return out
end

-- the open counter's stock, with the prices the menu will charge
-- (CalcShopPrice's adjustment, shop byte 0 bits 3-5: 0 none, 1 +50%,
-- 2 +100%, 3 -50%, 4-6 depend on who is shown and are budgeted at +50%)
local function gearStock(shop)
  local adj = (M.readRomByte((M.sym("ShopProp") & 0x3FFFFF) + shop * 9) >> 3) & 0x07
  local out = {}
  for _, id in pairs(M.shopStock(shop)) do
    local p = M.itemPrice(id)
    if adj == 2 then p = p * 2 elseif adj == 3 then p = p >> 1 elseif adj ~= 0 then p = p + (p >> 1) end
    local t = gearType(id)
    if t and t >= 1 and t <= 4 then out[#out + 1] = { id = id, price = p } end
  end
  return out
end

-- a step built when it is first reached (the plan needs the live state)
function M.lazy(build)
  local step = nil
  return {
    tick = function()
      if step == nil then step = build() end
      return step:tick()
    end,
    reset = function()
      if step and step.reset then step:reset() end
      step = nil
    end,
  }
end

M.gearLog = {}     -- every purchase this run: { shop, char, slot, item, price }

-- M.gearBuy(opts): the counter is open at its options window; plan and buy.
function M.gearBuy(opts)
  opts = opts or {}
  return M.lazy(function()
    local shop = M.shopId()
    local _, typeName = M.shopType(shop)
    local tag = (opts.tag or "gear") .. string.format(" shop %d (%s)", shop, typeName)
    local plan = M.gearPlan(gearStock(shop), { tag = tag, joining = opts.joining,
      keep = opts.keep, reserve = opts.reserve })
    local want = {}
    local order = {}
    for _, k in ipairs(plan) do
      if not want[k.item] then order[#order + 1] = k.item; want[k.item] = 0 end
      want[k.item] = want[k.item] + 1
    end
    local steps = {}
    local gil0
    steps[#steps + 1] = M.call(function() gil0 = M.gil() end)
    for _, id in ipairs(order) do
      local n = want[id]
      steps[#steps + 1] = M.buyItem(id, function() return n end,
        string.format("%s: %d x %s", tag, n, gearName(id)))
    end
    steps[#steps + 1] = M.call(function()
      for _, k in ipairs(plan) do
        M.gearLog[#M.gearLog + 1] = { shop = shop, char = k.char, slot = k.slot, item = k.item, price = k.price }
      end
      M.log(string.format("[%s] spent %d GP on %d piece(s); gil %d", tag, gil0 - M.gil(), #plan, M.gil()))
    end)
    if #plan == 0 then
      return M.logStep(string.format("[%s] nothing worth buying within the budget", tag))
    end
    return M.seqStep(steps)
  end)
end

-- ---- the area dress (#566) -----------------------------------------------
-- Under six classes a weapon is worth what it keys where the party is going, not what no other hand holds.
-- At each leg's dress the main-hand weapons are chosen together to maximise the share of the leg's dealt
-- species (M.LEG_SPECIES[leg], tools/six_classes/leg_species.py: the pools of the maps the leg walks and the
-- formations it meets, with the next leg's) that some hand in the party can chip -- by class
-- (H.handClass against the species' Ot6ShieldTbl row) or by the weapon's element (against its weak byte and
-- Ot6ElemAddTbl add) -- breaking ties by attack, and never giving up more than a quarter of a member's
-- attack for it (M.AREA_ATTACK_KEEP): a key is worth about that much.  A shielded body takes half damage
-- from an unkeyed hit, and a broken one double, so an unkeyed swing at 100 does what a keyed one at 50 does
-- before the break and a quarter of it after; a hand that keys at 75% gives up a quarter of its chip-free
-- damage and buys the break.  Below 75% (a Dirk for a Fire Knuckle), the lost damage outweighs what the
-- break returns on the route's measured 0.5-0.6 breaks a battle.  The leg is its generator, OT6_SCRIPT (the
-- composed preamble's); a suite, or a generator the table lacks, dresses by the old rule (a key no other hand holds).
M.AREA_ATTACK_KEEP = 0.75
-- BEGIN leg_species (tools/six_classes/leg_species.py build/states --union; do not edit by hand)
M.LEG_SPECIES = {   -- generator (OT6_SCRIPT) -> the species its legs and the next ones deal
  gen_arvis = { 0x013, 0x046, 0x04D, 0x100, 0x114, 0x134 },
  gen_banquet_done = { 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x05C, 0x05D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x081, 0x08C, 0x090, 0x096, 0x0A3, 0x0A8, 0x0C2, 0x0C7, 0x101, 0x135 },
  gen_battle2 = { 0x000, 0x013, 0x017, 0x019, 0x01B, 0x028, 0x04D, 0x100, 0x134 },
  gen_battle_state = { 0x000, 0x017, 0x019, 0x028 },
  gen_celes = { 0x011, 0x017, 0x028, 0x036, 0x071, 0x094, 0x0F5, 0x104 },
  gen_edgar = { 0x00B, 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02E, 0x032, 0x042, 0x05C, 0x05D, 0x062, 0x063, 0x06C, 0x076, 0x078, 0x07A, 0x086, 0x08C, 0x090, 0x096, 0x0A8, 0x101, 0x135 },
  gen_esper_mtn = { 0x012, 0x015, 0x017, 0x01D, 0x01F, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0B8, 0x0D0, 0x0D6, 0x0EB, 0x0EE, 0x101, 0x12E, 0x135 },
  gen_esper_tubes = { 0x017, 0x028, 0x02A, 0x06C, 0x075, 0x078, 0x088, 0x08C, 0x090, 0x10A },
  gen_fc_alcove = { 0x003, 0x00C, 0x012, 0x015, 0x017, 0x020, 0x028, 0x02A, 0x04A, 0x06C, 0x078, 0x083, 0x08C, 0x090, 0x0A4, 0x0A8, 0x0AE, 0x0D8 },
  gen_fc_escape = { 0x003, 0x00C, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x020, 0x028, 0x029, 0x02A, 0x02F, 0x04A, 0x06C, 0x076, 0x078, 0x083, 0x08C, 0x090, 0x096, 0x0A4, 0x0A8, 0x0D8, 0x117, 0x118, 0x169, 0x17B },
  gen_fc_landing = { 0x003, 0x00C, 0x012, 0x015, 0x017, 0x020, 0x028, 0x02A, 0x043, 0x04A, 0x06C, 0x078, 0x083, 0x08C, 0x090, 0x0A4, 0x0A8, 0x0D8, 0x0E3, 0x101, 0x113, 0x135, 0x145, 0x147, 0x168 },
  gen_figaro = { 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x042, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0E8, 0x101, 0x135 },
  gen_gate_cave_save = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x048, 0x05C, 0x05D, 0x06C, 0x06E, 0x076, 0x078, 0x082, 0x08C, 0x090, 0x096, 0x0A8, 0x0B3, 0x0E5, 0x101, 0x135, 0x17B },
  gen_ifrit_entry = { 0x017, 0x028, 0x02A, 0x041, 0x047, 0x06C, 0x078, 0x08C, 0x090, 0x0C7, 0x0CB, 0x109, 0x165 },
  gen_ifrit_magicite = { 0x017, 0x028, 0x02A, 0x02D, 0x041, 0x047, 0x066, 0x06C, 0x075, 0x078, 0x088, 0x08C, 0x090, 0x109 },
  gen_kefka_won = { 0x012, 0x013, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x046, 0x04D, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x101, 0x115, 0x135, 0x14A },
  gen_kolts = { 0x00B, 0x012, 0x015, 0x017, 0x01F, 0x028, 0x029, 0x02A, 0x02E, 0x032, 0x05D, 0x062, 0x063, 0x06C, 0x076, 0x078, 0x07A, 0x086, 0x08C, 0x090, 0x096, 0x0A8, 0x101, 0x135 },
  gen_kolts_cave = { 0x00B, 0x017, 0x028, 0x02A, 0x032, 0x06C, 0x078, 0x07A, 0x086, 0x08C, 0x090, 0x103, 0x14D },
  gen_kolts_pool = { 0x00B, 0x032, 0x07A, 0x086 },
  gen_lete = { 0x017, 0x022, 0x028, 0x038, 0x039, 0x12C },
  gen_massacre = { 0x003, 0x00C, 0x012, 0x015, 0x017, 0x020, 0x028, 0x02A, 0x043, 0x04A, 0x06C, 0x078, 0x083, 0x08C, 0x090, 0x0A4, 0x0A8, 0x0B8, 0x0D0, 0x0D6, 0x0D8, 0x0E3, 0x0EB, 0x0EE, 0x101, 0x113, 0x135, 0x145, 0x147, 0x168, 0x173, 0x17A, 0x17B },
  gen_minecart_entry = { 0x006, 0x017, 0x028, 0x02A, 0x041, 0x06C, 0x078, 0x08C, 0x090, 0x0A0, 0x0C7, 0x10B, 0x13F, 0x140 },
  gen_mines_chase = { 0x013, 0x019, 0x01B, 0x046, 0x04D, 0x064, 0x179 },
  gen_moogle = { 0x013, 0x017, 0x019, 0x01B, 0x01F, 0x023, 0x028, 0x02A, 0x046, 0x04D, 0x064, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0E8, 0x179 },
  gen_mrf_263 = { 0x041, 0x0C7, 0x0CB, 0x165 },
  gen_mrf_chute = { 0x041, 0x0C7, 0x0CB, 0x165 },
  gen_mrf_entry = { 0x041, 0x0C7, 0x0CB, 0x165 },
  gen_mrf_kefka = { 0x041, 0x047, 0x0C7, 0x0CB, 0x165 },
  gen_n024_entry = { 0x017, 0x028, 0x02A, 0x02D, 0x041, 0x047, 0x066, 0x06C, 0x075, 0x078, 0x088, 0x08C, 0x090, 0x10A },
  gen_n128 = { 0x006, 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x041, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A0, 0x0A8, 0x0C7, 0x0E8, 0x101, 0x10B, 0x135, 0x13F, 0x140 },
  gen_narshe_battle = { 0x012, 0x013, 0x015, 0x017, 0x01C, 0x01F, 0x023, 0x028, 0x02A, 0x03F, 0x046, 0x04D, 0x05C, 0x05D, 0x065, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x101, 0x115, 0x135, 0x14A },
  gen_narshe_escape = { 0x013, 0x046, 0x04D },
  gen_narshe_mission = { 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x04F, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A3, 0x0A8, 0x0AA, 0x0E8, 0x101, 0x135 },
  gen_opera1_entry = { 0x012, 0x015, 0x017, 0x01F, 0x028, 0x029, 0x02A, 0x04E, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0DF },
  gen_opera2_open = { 0x02A, 0x06C, 0x078, 0x08C, 0x090 },
  gen_opera5_dance = { 0x073, 0x0D1 },
  gen_opera6_rafter = { 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x06C, 0x073, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0D1, 0x0E8, 0x101, 0x12D, 0x135 },
  gen_opera7_blackjack = { 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x101, 0x12D, 0x135 },
  gen_rapids = { 0x017, 0x022, 0x023, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x0E8 },
  gen_returner = { 0x00B, 0x029, 0x02A, 0x032, 0x046, 0x076, 0x078, 0x07A, 0x086 },
  gen_sabin_camp = { 0x01A, 0x044, 0x14E },
  gen_sabin_doma = { 0x14F, 0x176 },
  gen_sabin_escape = { 0x001, 0x012, 0x015, 0x017, 0x018, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x042, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0A8, 0x101, 0x135, 0x14F, 0x176 },
  gen_sabin_falls = { 0x000, 0x001, 0x002, 0x015, 0x017, 0x018, 0x01F, 0x022, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x086, 0x08C, 0x090, 0x096, 0x154 },
  gen_sabin_forest = { 0x008, 0x00E, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x05A, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0A2, 0x0BA },
  gen_sabin_gau = { 0x000, 0x001, 0x002, 0x012, 0x015, 0x017, 0x01F, 0x022, 0x023, 0x028, 0x029, 0x02A, 0x03A, 0x059, 0x05C, 0x05D, 0x05E, 0x06C, 0x076, 0x078, 0x086, 0x08C, 0x090, 0x096, 0x0A8 },
  gen_sabin_kefka = { 0x001, 0x002 },
  gen_sabin_magitek = { 0x001, 0x008, 0x00E, 0x012, 0x015, 0x017, 0x018, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x042, 0x05A, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0A2, 0x0A8, 0x0BA, 0x101, 0x135 },
  gen_sabin_train = { 0x008, 0x00E, 0x00F, 0x017, 0x018, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x04F, 0x05A, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0BA, 0x106 },
  gen_sabin_trench = { 0x012, 0x015, 0x017, 0x01F, 0x022, 0x023, 0x028, 0x029, 0x02A, 0x03A, 0x059, 0x05C, 0x05D, 0x05E, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8 },
  gen_sabin_world = { 0x017, 0x018, 0x01A, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x14E },
  gen_scenario = { 0x017, 0x022, 0x028, 0x02A, 0x038, 0x039, 0x06C, 0x078, 0x08C, 0x090, 0x12C },
  gen_scenario_locke = { 0x017, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x13A },
  gen_sfigaro = { 0x13A },
  gen_terra_caves = { 0x012, 0x013, 0x015, 0x017, 0x028, 0x046, 0x04D, 0x0A8, 0x0EF, 0x0F4 },
  gen_terra_clifftop = { 0x012, 0x013, 0x015, 0x017, 0x028, 0x046, 0x04D, 0x0A8, 0x0EF, 0x0F4 },
  gen_terra_done = { 0x01C, 0x03F, 0x065, 0x14A },
  gen_terra_narshe = { 0x013, 0x023, 0x04D, 0x0E8 },
  gen_thamasa_arrive = { 0x017, 0x01D, 0x023, 0x028, 0x02A, 0x05C, 0x05D, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0DE, 0x101, 0x116, 0x135 },
  gen_thamasa_fire = { 0x017, 0x01D, 0x01F, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0B8, 0x0D0, 0x0D6, 0x0DE, 0x0EB, 0x0EE, 0x101, 0x116, 0x135 },
  gen_tomb_zombie = { 0x017, 0x028, 0x02A, 0x061, 0x06C, 0x06F, 0x078, 0x08C, 0x090, 0x091 },
  gen_tunnelarmr = { 0x011, 0x017, 0x018, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x036, 0x06C, 0x071, 0x076, 0x078, 0x08C, 0x090, 0x094, 0x096, 0x0F5, 0x104 },
  gen_ultros = { 0x012, 0x015, 0x017, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x0A8, 0x0B8, 0x0D0, 0x0D6, 0x0EB, 0x0EE, 0x12E },
  gen_vargas = { 0x00B, 0x017, 0x028, 0x029, 0x02A, 0x032, 0x046, 0x06C, 0x076, 0x078, 0x07A, 0x086, 0x08C, 0x090, 0x103, 0x14D },
  gen_vector_crash = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x048, 0x05C, 0x05D, 0x06B, 0x06C, 0x06E, 0x076, 0x078, 0x07B, 0x081, 0x082, 0x08C, 0x090, 0x096, 0x0A8, 0x0B3, 0x0C2, 0x0C7, 0x0E5, 0x101, 0x135, 0x17B },
  gen_vector_entry = { 0x012, 0x015, 0x017, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x03D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x081, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x101, 0x135 },
  gen_vector_sneak = { 0x041, 0x0C7, 0x0CB, 0x165 },
  gen_voyage = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x081, 0x08C, 0x090, 0x096, 0x0A3, 0x0A8, 0x101, 0x135 },
  gen_water_rondo = { 0x011, 0x012, 0x013, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x03A, 0x041, 0x04D, 0x059, 0x05C, 0x05D, 0x05E, 0x06C, 0x071, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x0EF, 0x101, 0x135 },
  gen_whelk_poweron = { 0x000, 0x013, 0x017, 0x019, 0x01B, 0x028, 0x046, 0x04D, 0x100, 0x114, 0x134 },
  gen_wob_airship_hunt = { 0x011, 0x012, 0x013, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x03A, 0x041, 0x04D, 0x04F, 0x059, 0x05C, 0x05D, 0x05E, 0x06C, 0x071, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A3, 0x0A8, 0x0AA, 0x0E8, 0x0EF, 0x101, 0x135 },
  gen_wob_auction = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x048, 0x06C, 0x06E, 0x076, 0x078, 0x082, 0x08C, 0x090, 0x096, 0x0A8, 0x0B3, 0x0E5, 0x0E8 },
  gen_wob_base_guards = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x03D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x08C, 0x090, 0x096, 0x0A8, 0x0C7, 0x0E8, 0x102, 0x165 },
  gen_wob_base_treasure = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x081, 0x08C, 0x090, 0x096, 0x0A8, 0x101, 0x135 },
  gen_wob_camp_telstar = { 0x001, 0x002, 0x044 },
  gen_wob_esper_mtn_hunt = { 0x012, 0x015, 0x017, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x0A8, 0x0B8, 0x0D0, 0x0D6, 0x0EB, 0x0EE, 0x101, 0x135, 0x173, 0x17A, 0x17B },
  gen_wob_fc_gigantos = { 0x003, 0x00C, 0x017, 0x020, 0x028, 0x02A, 0x04A, 0x06C, 0x078, 0x083, 0x08C, 0x090, 0x0A4, 0x0AE, 0x0D8, 0x117, 0x118, 0x169, 0x17B },
  gen_wob_forest_hunt = { 0x008, 0x00E, 0x00F, 0x017, 0x018, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x04F, 0x05A, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A2, 0x0BA, 0x106 },
  gen_wob_kohlingen = { 0x00B, 0x012, 0x015, 0x017, 0x01F, 0x028, 0x029, 0x02A, 0x04E, 0x053, 0x06C, 0x076, 0x078, 0x07A, 0x08C, 0x090, 0x096, 0x0A8, 0x0DF, 0x101, 0x135 },
  gen_wob_south_hunt = { 0x012, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x03D, 0x06B, 0x06C, 0x076, 0x078, 0x07B, 0x081, 0x08C, 0x090, 0x096, 0x0A8, 0x0C7, 0x0E8, 0x101, 0x102, 0x135, 0x165 },
  gen_wob_train_hunt = { 0x008, 0x00E, 0x04F, 0x0BA, 0x156 },
  gen_wob_train_specter = { 0x008, 0x00E, 0x017, 0x018, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x04F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0BA, 0x154, 0x156 },
  gen_wor_ancient = { 0x004, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01E, 0x028, 0x029, 0x02A, 0x02F, 0x045, 0x051, 0x057, 0x05C, 0x05D, 0x06C, 0x06D, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A6, 0x0A7, 0x0A8, 0x0BE, 0x0DB, 0x101, 0x135, 0x152 },
  gen_wor_ancient_boxes = { 0x004, 0x012, 0x015, 0x017, 0x018, 0x01E, 0x028, 0x029, 0x02A, 0x02F, 0x034, 0x03B, 0x045, 0x051, 0x057, 0x05B, 0x05C, 0x05D, 0x06C, 0x06D, 0x076, 0x078, 0x087, 0x08C, 0x090, 0x0A6, 0x0A8, 0x0B0, 0x0BE, 0x0D2, 0x0FF, 0x101, 0x124, 0x135, 0x138 },
  gen_wor_ancient_hunt = { 0x004, 0x01E, 0x045, 0x051, 0x057, 0x06D, 0x0A6, 0x0BE, 0x124, 0x138 },
  gen_wor_belly = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x067, 0x068, 0x06C, 0x076, 0x078, 0x07D, 0x08C, 0x090, 0x096, 0x0A8, 0x0DC, 0x0F0, 0x0FA, 0x101, 0x135, 0x171 },
  gen_wor_colosseum = { 0x012, 0x015, 0x017, 0x018, 0x023, 0x027, 0x028, 0x029, 0x02A, 0x02F, 0x034, 0x03B, 0x05B, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x087, 0x08C, 0x090, 0x0A8, 0x0B0, 0x0D2, 0x0E8, 0x0FF, 0x101, 0x135 },
  gen_wor_cyan = { 0x014, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x04E, 0x052, 0x053, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x08E, 0x090, 0x0C5, 0x0DD, 0x0DF, 0x0F2, 0x101, 0x135 },
  gen_wor_desert = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x03E, 0x04C, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x096, 0x0A8, 0x0B7, 0x0D9, 0x0E0, 0x0EA, 0x0FC, 0x101, 0x135 },
  gen_wor_dino = { 0x012, 0x015, 0x017, 0x018, 0x023, 0x027, 0x028, 0x029, 0x02A, 0x02F, 0x03E, 0x04C, 0x05B, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x087, 0x08C, 0x090, 0x0A8, 0x0B0, 0x0D2, 0x0E8, 0x101, 0x135 },
  gen_wor_doma = { 0x004, 0x00A, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01E, 0x028, 0x029, 0x02A, 0x02F, 0x045, 0x051, 0x057, 0x05C, 0x05D, 0x06C, 0x06D, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A6, 0x0A7, 0x0A8, 0x0AC, 0x0B1, 0x0BE, 0x0DB, 0x101, 0x122, 0x135, 0x152, 0x167 },
  gen_wor_doma_hunt = { 0x004, 0x00A, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01E, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0AC, 0x0B1, 0x0BE, 0x101, 0x122, 0x135, 0x167 },
  gen_wor_dream = { 0x004, 0x00A, 0x012, 0x015, 0x017, 0x018, 0x01E, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x085, 0x08C, 0x090, 0x095, 0x09D, 0x0A8, 0x0AB, 0x0AC, 0x0B1, 0x0BE, 0x0FE, 0x11F, 0x120, 0x121 },
  gen_wor_dream_cave_hunt = { 0x004, 0x00A, 0x017, 0x01E, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x095, 0x09D, 0x0AC, 0x0B1, 0x0BE, 0x0FE },
  gen_wor_dream_hunt = { 0x085, 0x095, 0x09D, 0x0AB, 0x0AC, 0x0B1, 0x0BE, 0x0FE },
  gen_wor_ebot = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x069, 0x06C, 0x070, 0x074, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x09A, 0x0A5, 0x0A8, 0x0B5, 0x0C8, 0x101, 0x123, 0x126, 0x135, 0x160, 0x161, 0x162 },
  gen_wor_ebot_hunt = { 0x069, 0x070, 0x074, 0x09A, 0x0A5, 0x0B5, 0x0C8 },
  gen_wor_ebot_rooms_hunt = { 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02B, 0x02F, 0x05C, 0x05D, 0x06C, 0x070, 0x076, 0x078, 0x08A, 0x08C, 0x090, 0x096, 0x0A5, 0x0B5, 0x0C8, 0x0D4 },
  gen_wor_edgar = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x049, 0x04B, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08B, 0x08C, 0x090, 0x096, 0x097, 0x0A8, 0x0A9, 0x0B9, 0x0C3, 0x0D7, 0x101, 0x11B, 0x135, 0x13C, 0x13D, 0x13E },
  gen_wor_falcon = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x061, 0x06C, 0x06F, 0x076, 0x078, 0x08C, 0x090, 0x091, 0x096, 0x0A8, 0x101, 0x11C, 0x135, 0x16A, 0x16B, 0x16C, 0x16D },
  gen_wor_figaro_desert = { 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x049, 0x04B, 0x05C, 0x05D, 0x05F, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x097, 0x0A8, 0x0A9, 0x0D7, 0x101, 0x135 },
  gen_wor_figaro_sweep = { 0x011, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x049, 0x04B, 0x05C, 0x05D, 0x06C, 0x071, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x097, 0x0A9, 0x0C3, 0x0D7, 0x101, 0x135 },
  gen_wor_gau = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x067, 0x068, 0x06C, 0x076, 0x078, 0x07D, 0x07E, 0x08C, 0x08F, 0x090, 0x096, 0x0A8, 0x0DC, 0x0F0, 0x0FA, 0x101, 0x119, 0x135, 0x171 },
  gen_wor_gogo = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x067, 0x068, 0x069, 0x06C, 0x070, 0x074, 0x076, 0x078, 0x07D, 0x08C, 0x090, 0x096, 0x09A, 0x0A5, 0x0A8, 0x0B5, 0x0C8, 0x0DC, 0x0F0, 0x0FA, 0x101, 0x123, 0x126, 0x135, 0x160, 0x161, 0x162 },
  gen_wor_island = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8 },
  gen_wor_island_plain = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x021, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x031, 0x04F, 0x05C, 0x05D, 0x06C, 0x072, 0x076, 0x078, 0x07C, 0x08C, 0x090, 0x096, 0x098, 0x0A8, 0x0AA, 0x0B2, 0x0CA, 0x0D5, 0x0E6 },
  gen_wor_kefka = { 0x017, 0x028, 0x02A, 0x05A, 0x06C, 0x078, 0x08C, 0x090, 0x0A2, 0x0D9, 0x0EA, 0x0FC, 0x12A, 0x157, 0x158, 0x159, 0x15A, 0x15B, 0x15C, 0x15D, 0x15E, 0x15F },
  gen_wor_kohlingen = { 0x005, 0x010, 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x049, 0x04B, 0x05C, 0x05D, 0x061, 0x06C, 0x06F, 0x076, 0x078, 0x08C, 0x090, 0x091, 0x0A8, 0x0A9, 0x0D7, 0x101, 0x135 },
  gen_wor_kohlingen_plain = { 0x005, 0x010, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x06F, 0x076, 0x078, 0x089, 0x08C, 0x090, 0x0A7, 0x0D3, 0x0DB },
  gen_wor_kt_atma = { 0x007, 0x00D, 0x017, 0x028, 0x02A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x0A1, 0x0B7, 0x0C1, 0x0D9, 0x0E0, 0x0EA, 0x0F6, 0x0FC, 0x105, 0x17D },
  gen_wor_kt_doom = { 0x017, 0x028, 0x02A, 0x06A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x0A1, 0x0B7, 0x0E0, 0x0F6, 0x0F9, 0x0FB, 0x127, 0x129 },
  gen_wor_kt_factory = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x096, 0x0A8, 0x0B7, 0x0D9, 0x0E0, 0x0EA, 0x0FC, 0x10C, 0x141, 0x142 },
  gen_wor_kt_gauntlet = { 0x007, 0x00D, 0x016, 0x017, 0x025, 0x028, 0x02A, 0x056, 0x06A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x09B, 0x0A1, 0x0B7, 0x0BD, 0x0C1, 0x0D9, 0x0E0, 0x0E4, 0x0EA, 0x0ED, 0x0F6, 0x0F9, 0x0FB, 0x0FC, 0x0FD, 0x105, 0x112, 0x150, 0x151 },
  gen_wor_kt_goddess = { 0x007, 0x00D, 0x017, 0x028, 0x02A, 0x06A, 0x06C, 0x078, 0x08C, 0x090, 0x0A1, 0x0BD, 0x0C1, 0x0F6, 0x0F9, 0x0FB, 0x128 },
  gen_wor_kt_guardian = { 0x007, 0x00D, 0x016, 0x017, 0x025, 0x028, 0x02A, 0x056, 0x06A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x09B, 0x0A1, 0x0B7, 0x0BD, 0x0C1, 0x0D9, 0x0E0, 0x0E4, 0x0EA, 0x0ED, 0x0F6, 0x0F9, 0x0FB, 0x0FC, 0x0FD, 0x105, 0x112, 0x127, 0x150, 0x151 },
  gen_wor_kt_inferno = { 0x007, 0x00D, 0x012, 0x015, 0x017, 0x028, 0x02A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x0A8, 0x0B7, 0x0C1, 0x0D9, 0x0E0, 0x0EA, 0x0FC, 0x10C, 0x141, 0x142, 0x17D },
  gen_wor_kt_plates = { 0x007, 0x00D, 0x017, 0x028, 0x02A, 0x05A, 0x06A, 0x06C, 0x078, 0x08C, 0x090, 0x0A1, 0x0A2, 0x0BD, 0x0C1, 0x0D9, 0x0EA, 0x0F6, 0x0FC, 0x12A, 0x157, 0x158, 0x159, 0x15A, 0x15B, 0x15C, 0x15D, 0x15E, 0x15F },
  gen_wor_kt_poltergeist = { 0x007, 0x00D, 0x017, 0x028, 0x02A, 0x06A, 0x06C, 0x078, 0x080, 0x084, 0x08C, 0x090, 0x0A1, 0x0B7, 0x0BD, 0x0C1, 0x0E0, 0x0F6, 0x0F9, 0x0FB, 0x128, 0x129 },
  gen_wor_leo = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8, 0x101, 0x11D, 0x135, 0x14C },
  gen_wor_locke = { 0x012, 0x015, 0x017, 0x018, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x089, 0x08C, 0x090, 0x093, 0x09C, 0x0A8, 0x0BC, 0x0BF, 0x0CE, 0x0E2, 0x0E9, 0x0EC, 0x0F1, 0x0F7, 0x0F8, 0x101, 0x135, 0x153 },
  gen_wor_mtzozo_hunt = { 0x014, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x08C, 0x08E, 0x090, 0x09C, 0x0C4, 0x0C5, 0x0CE, 0x0DA, 0x0DD, 0x0E7, 0x0F2, 0x0F3, 0x0F8, 0x149 },
  gen_wor_narshe = { 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x054, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x09C, 0x09E, 0x0A8, 0x0B4, 0x0C4, 0x0C6, 0x0C9, 0x0CD, 0x0CE, 0x0DA, 0x0E7, 0x0F3, 0x0F8, 0x101, 0x110, 0x135, 0x144, 0x149 },
  gen_wor_nikeah = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x021, 0x028, 0x029, 0x02A, 0x02F, 0x030, 0x031, 0x03C, 0x058, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0CA, 0x0E6, 0x101, 0x135 },
  gen_wor_nikeah_plain = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x030, 0x035, 0x03C, 0x049, 0x04B, 0x058, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08B, 0x08C, 0x090, 0x096, 0x097, 0x0A8, 0x0A9, 0x0B9, 0x0C3, 0x0D7, 0x101, 0x11B, 0x135, 0x13C, 0x13D, 0x13E },
  gen_wor_opera = { 0x004, 0x00A, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01E, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x085, 0x08C, 0x090, 0x095, 0x096, 0x09D, 0x0A8, 0x0AB, 0x0AC, 0x0B1, 0x0BE, 0x0E8, 0x0FE, 0x101, 0x11D, 0x11F, 0x120, 0x121, 0x135, 0x14C },
  gen_wor_owzer = { 0x009, 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x028, 0x029, 0x02A, 0x02F, 0x033, 0x03B, 0x050, 0x05B, 0x05C, 0x05D, 0x06C, 0x076, 0x077, 0x078, 0x087, 0x08C, 0x090, 0x092, 0x096, 0x099, 0x0A8, 0x0AD, 0x0B0, 0x0CC, 0x0D2, 0x101, 0x11D, 0x11E, 0x135 },
  gen_wor_passage_hunt = { 0x011, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x05F, 0x06C, 0x071, 0x076, 0x078, 0x08C, 0x090, 0x097 },
  gen_wor_phoenix = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x093, 0x096, 0x0A8, 0x0BC, 0x0BF, 0x0E2, 0x0E9, 0x0EC, 0x0F1, 0x0F7, 0x101, 0x135, 0x153 },
  gen_wor_ragnarok = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x024, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x07E, 0x089, 0x08C, 0x08F, 0x090, 0x096, 0x09C, 0x0A8, 0x0BB, 0x0CE, 0x0F8, 0x101, 0x135 },
  gen_wor_relm = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x024, 0x028, 0x029, 0x02A, 0x02F, 0x03B, 0x055, 0x05B, 0x05C, 0x05D, 0x06C, 0x076, 0x077, 0x078, 0x087, 0x08C, 0x090, 0x092, 0x096, 0x099, 0x0A8, 0x0AD, 0x0B0, 0x0CC, 0x0D2, 0x101, 0x11D, 0x11E, 0x125, 0x12B, 0x130, 0x132, 0x133, 0x135, 0x139, 0x143, 0x163, 0x164, 0x166 },
  gen_wor_sabin = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x021, 0x028, 0x029, 0x02A, 0x02C, 0x02F, 0x030, 0x031, 0x03C, 0x058, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0C0, 0x0CA, 0x0E1, 0x0E6, 0x101, 0x135 },
  gen_wor_south_figaro = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x07C, 0x08C, 0x090, 0x096, 0x098, 0x0A8, 0x0CA, 0x0E6, 0x101, 0x135 },
  gen_wor_start = { 0x017, 0x018, 0x01D, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x072, 0x076, 0x078, 0x08C, 0x090, 0x096 },
  gen_wor_storm = { 0x012, 0x014, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x04E, 0x052, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x08E, 0x090, 0x0A8, 0x0C5, 0x0DD, 0x0DF, 0x0F2, 0x101, 0x135, 0x14B },
  gen_wor_terra = { 0x012, 0x014, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02F, 0x04E, 0x052, 0x053, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x08E, 0x090, 0x096, 0x0A8, 0x0C5, 0x0DD, 0x0DF, 0x0F2, 0x101, 0x135, 0x16A, 0x16B, 0x16C, 0x16D },
  gen_wor_thamasa_plain = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02B, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08A, 0x08C, 0x090, 0x096, 0x0A8, 0x0D4, 0x101, 0x135 },
  gen_wor_tomb = { 0x005, 0x010, 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x061, 0x06C, 0x06F, 0x076, 0x078, 0x089, 0x08C, 0x090, 0x091, 0x0A7, 0x0A8, 0x0D3, 0x0DB },
  gen_wor_tomb_b1_hunt = { 0x005, 0x010, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x061, 0x06C, 0x06F, 0x076, 0x078, 0x08C, 0x090, 0x091 },
  gen_wor_tomb_hunt = { 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x061, 0x06C, 0x06F, 0x076, 0x078, 0x08C, 0x090, 0x091, 0x0A8, 0x101, 0x11C, 0x135 },
  gen_wor_tower = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x01F, 0x024, 0x028, 0x029, 0x02A, 0x02F, 0x055, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x093, 0x096, 0x0A8, 0x0BC, 0x0BF, 0x0E2, 0x0E9, 0x0EC, 0x0F1, 0x0F7, 0x101, 0x125, 0x12B, 0x130, 0x132, 0x133, 0x135, 0x139, 0x143, 0x163, 0x164, 0x166 },
  gen_wor_tritoch = { 0x012, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x054, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x09C, 0x09E, 0x0A8, 0x0B4, 0x0C4, 0x0C6, 0x0C9, 0x0CD, 0x0CE, 0x0DA, 0x0E7, 0x0F3, 0x0F8, 0x101, 0x110, 0x135, 0x144 },
  gen_wor_tzen_boxes = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02C, 0x02F, 0x030, 0x035, 0x03C, 0x058, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0C0, 0x0E1 },
  gen_wor_tzen_door = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x021, 0x028, 0x029, 0x02A, 0x02C, 0x02F, 0x031, 0x04F, 0x05C, 0x05D, 0x06C, 0x072, 0x076, 0x078, 0x07C, 0x08C, 0x090, 0x096, 0x098, 0x0A8, 0x0AA, 0x0B2, 0x0C0, 0x0CA, 0x0D5, 0x0E1, 0x0E6, 0x101, 0x135 },
  gen_wor_tzen_plain = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x028, 0x029, 0x02A, 0x02C, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x07C, 0x08C, 0x090, 0x096, 0x098, 0x0A8, 0x0C0, 0x0CA, 0x0E1, 0x0E6 },
  gen_wor_umaro_box = { 0x009, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x033, 0x050, 0x054, 0x06C, 0x076, 0x077, 0x078, 0x08C, 0x090, 0x092, 0x09E, 0x0AD, 0x0B4, 0x0C6, 0x0C9, 0x0CC, 0x0CD, 0x0FF },
  gen_wor_umaro_hunt = { 0x054, 0x09E, 0x0B4, 0x0C6, 0x0C9, 0x0CD, 0x0FF },
  gen_wor_veldt = { 0x012, 0x015, 0x017, 0x018, 0x01D, 0x024, 0x028, 0x029, 0x02A, 0x02F, 0x05C, 0x05D, 0x06C, 0x076, 0x078, 0x07E, 0x08C, 0x08F, 0x090, 0x096, 0x0A8, 0x0BB, 0x101, 0x119, 0x135 },
  gen_wor_zozo_hunt = { 0x04E, 0x052, 0x053, 0x0DF },
  gen_wor_zozo_north = { 0x012, 0x014, 0x015, 0x017, 0x018, 0x028, 0x029, 0x02A, 0x02F, 0x04E, 0x052, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x08E, 0x090, 0x0A8, 0x0C5, 0x0DD, 0x0DF, 0x0F2, 0x101, 0x135, 0x14B },
  gen_worldmap = { 0x017, 0x01F, 0x023, 0x028, 0x02A, 0x06C, 0x078, 0x08C, 0x090, 0x096, 0x0E8 },
  gen_zozo1_submerge = { 0x00B, 0x012, 0x015, 0x017, 0x018, 0x01F, 0x023, 0x028, 0x029, 0x02A, 0x02F, 0x06C, 0x076, 0x078, 0x07A, 0x08C, 0x090, 0x096, 0x0A8, 0x0E8 },
  gen_zozo2_arrival = { 0x012, 0x015, 0x017, 0x01F, 0x028, 0x029, 0x02A, 0x04E, 0x052, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0DF, 0x101, 0x135 },
  gen_zozo3_clock = { 0x017, 0x028, 0x029, 0x02A, 0x04E, 0x052, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0DF, 0x107 },
  gen_zozo4_dadaluma = { 0x017, 0x028, 0x029, 0x02A, 0x04E, 0x052, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x0DF, 0x107 },
  gen_zozo5_ramuh = { 0x012, 0x015, 0x017, 0x01F, 0x028, 0x029, 0x02A, 0x04E, 0x053, 0x06C, 0x076, 0x078, 0x08C, 0x090, 0x096, 0x0A8, 0x0DF },
}
-- END leg_species
function M.areaSpecies()
  local leg = OT6_SCRIPT     -- the composed preamble's (Mesen's sandbox has no os.getenv)
  return leg and M.LEG_SPECIES and M.LEG_SPECIES[leg] or nil, leg
end
-- the gauged species of a list, each { sp, row (classes), weak (elements, ElemAdd included) }
function M.areaInfo(list)
  local tbl = M.sym("Ot6ShieldTbl") & 0x3FFFFF
  local add = M.sym("Ot6ElemAddTbl") & 0x3FFFFF
  local prop = M.sym("MonsterProp") & 0x3FFFFF
  local rows, adds = {}, {}
  for i = 0, 1023 do
    local sp = M.readRomByte(tbl + i * 4) | (M.readRomByte(tbl + i * 4 + 1) << 8)
    if sp == 0xFFFF then break end
    if rows[sp] == nil then rows[sp] = { M.readRomByte(tbl + i * 4 + 2), M.readRomByte(tbl + i * 4 + 3) } end
  end
  for i = 0, 1023 do
    local sp = M.readRomByte(add + i * 4) | (M.readRomByte(add + i * 4 + 1) << 8)
    if sp == 0xFFFF then break end
    if adds[sp] == nil then adds[sp] = M.readRomByte(add + i * 4 + 2) end
  end
  local out = {}
  for _, sp in ipairs(list) do
    local r = rows[sp]
    local sh, row = r and r[1] or 1, r and r[2] or M.speciesClassRow(sp)
    local weak = M.readRomByte(prop + sp * 32 + 25) | (adds[sp] or 0)
    if sh > 0 and (row ~= 0 or weak ~= 0) then out[#out + 1] = { sp = sp, row = row, weak = weak } end
  end
  return out
end

-- M.gearDress(opts): put on whatever in the bag beats what each seated
-- member wears (the slots opts.keep names, and the relics, left alone).
-- One Equip session per member who changes.
-- M.gearDressPlan(opts) is the plan alone (reads only): { [c] = { {slot, id}, ... } } for the members who change,
-- empty when every slot already holds the best the bag offers by the rule (the gear baseline's check, #524).
-- opts.members (default the seated party) names whom to plan; a member the Equip menu refuses is left out:
-- UMARO and the guests (field_menu.asm: Equip is not valid for characters $0D and higher) and a member who is
-- down (M.relicMenuRefuses: the character select takes no A for him).
function M.gearDressPlan(opts)
  opts = opts or {}
  local tag = opts.tag or "gear dress"
    -- the keys are read off every seated member (UMARO's club included); the plan dresses those the menu takes
    local all = opts.members or seated()
    local members = {}
    for _, c in ipairs(all) do
      if M.charActor(c) <= 12 and not M.relicMenuRefuses(c) then members[#members + 1] = c end
    end
    local keep = opts.keep or {}
    local bag = bagCounts()
    local planned = {}
    -- opts.absorbs (#524): the species the arc ahead fights (ids); a weapon whose element one of them absorbs does
    -- not fit, and a hand holding one is planned even under a two-weapon relic (Kefka's tiers: the lady and the
    -- sleeper absorb holy, and the plates' save dressed two members in holy blades)
    local absorbMask = 0
    for _, sp in ipairs(opts.absorbs or {}) do absorbMask = absorbMask | M.monsterAbsorb(sp) end
    local function absorbed(id)
      return absorbMask ~= 0 and id ~= nil and id ~= 0xFF and gearType(id) == 1 and (M.weaponElement(id) & absorbMask) ~= 0
    end
    local function fitsHere(c, slot, id) return fits(c, slot, id) and not absorbed(id) end
    -- opts.mdefWeight: each point of an armor piece's magic defence counts
    -- this much more, on top of gearValue's one (mdefWeight 2 counts it
    -- three times): a fight of spells, the Fanatics' Tower
    -- opts.favor (#566): the class mask of the body the party is arming for (a boss the route walks up to, its
    -- row read from the ROM: what an informed player knows), or a function giving it; a weapon of one of its classes
    -- is worth two keys more
    local favor = opts.favor
    if type(favor) == "function" then favor = favor() end
    local function score(c, slot, id, others)
      local v = slotScore(c, slot, id, others)
      if favor and id ~= nil and id ~= 0xFF and gearType(id) == 1 and (M.weaponClass(id) & favor) ~= 0 then
        v = v + 2 * GEAR_KEY
      end
      if opts.mdefWeight and id ~= nil and id ~= 0xFF and gearType(id) ~= 1 then
        v = v + opts.mdefWeight * gearByte(id, 21)
      end
      return v
    end
    local function wornOf(c, s)
      if planned[c] and planned[c][s] then return planned[c][s] end
      return gearWorn(c, s)
    end
    local kits = {}
    for _, c in ipairs(members) do
      -- shields and armor first, the weapons last (their keys read the others)
      for _, slot in ipairs({ 3, 2, 1, 0 }) do
        if not (keep[c] and keep[c][slot]) and (not kitHand(c, slot) or absorbed(gearWorn(c, slot))) then
          local others = keysElsewhere(all, wornOf, c, slot)
          local cur = gearWorn(c, slot)
          local curScore = (cur == 0xFF or fitsHere(c, slot, cur)) and score(c, slot, cur, others) or (absorbed(cur) and -1000 or 0)
          local best, bestScore = nil, curScore
          for id, n in pairs(bag) do
            if n > 0 and (fitsHere(c, slot, id) or (kitHand(c, slot) and slot == 1 and wearable(c, id)
                and gearType(id) == 1 and not absorbed(id))) then
              local s = score(c, slot, id, others)
              if s > bestScore then best, bestScore = id, s end
            end
          end
          if best then
            bag[best] = bag[best] - 1
            if cur ~= 0xFF then bag[cur] = (bag[cur] or 0) + 1 end
            planned[c] = planned[c] or {}
            planned[c][slot] = best
            kits[c] = kits[c] or {}
            table.insert(kits[c], 1, { slot, best })
            if not opts.quiet then
              M.log(string.format("[%s] %s slot %d: %s (score %d) -> %s (score %d)", tag,
                GEAR_NAMES[c] or tostring(c), slot, gearName(cur), curScore, gearName(best), bestScore))
            end
          end
        end
      end
    end
    -- the area dress (#566, above): the main hands chosen together for the leg's dealt species
    local area, leg = nil, nil
    if opts.area ~= false and favor == nil then area, leg = M.areaSpecies() end
    local info = area and M.areaInfo(area) or {}
    if #info > 0 then
      local function power(id) return (id == nil or id == 0xFF) and 0 or gearByte(id, 20) end
      local function handOf(c, s)
        local id = wornOf(c, s)
        if s == 1 and (id == 0xFF or gearType(id) ~= 1) then return 0, 0 end
        if id ~= 0xFF and gearType(id) ~= 1 then return 0, 0 end
        return M.handClass(c, id, false), (id ~= 0xFF and M.weaponElement(id) or 0)
      end
      local function covered()
        local n = 0
        for _, b in ipairs(info) do
          local hit = false
          for _, c in ipairs(all) do
            for s = 0, 1 do
              local cls, el = handOf(c, s)
              if (b.row & cls) ~= 0 or (b.weak & el) ~= 0 then hit = true end
            end
          end
          if hit then n = n + 1 end
        end
        return n
      end
      local before = covered()
      local dress = {}
      for _, c in ipairs(members) do
        if not (keep[c] and keep[c][0]) and not kitHand(c, 0) then dress[#dress + 1] = c end
      end
      for _ = 1, 2 do
        for _, c in ipairs(dress) do
          local cur = wornOf(c, 0)
          local cands, seen = {}, {}
          local function cand(id)
            if id ~= nil and not seen[id] and (id == 0xFF or (fitsHere(c, 0, id) and gearType(id) == 1)) then
              seen[id] = true
              cands[#cands + 1] = id
            end
          end
          -- what c holds now in the plan, and what the bag still has: a piece another member's pick took is
          -- not c's to take back (wor_falcon on 59c1a825: two members planned the one Man Eater, and the
          -- gear baseline's equip found it gone, "SETZER slot 0 holds $06: got 80 ($50)")
          cand(cur)
          for id, n in pairs(bag) do if n > 0 then cand(id) end end
          local top = 0
          for _, id in ipairs(cands) do top = math.max(top, power(id)) end
          local best, bestCov, bestPow = cur, -1, -1
          planned[c] = planned[c] or {}
          for _, id in ipairs(cands) do
            if power(id) >= M.AREA_ATTACK_KEEP * top and not M.weaponHeals(id) then
              planned[c][0] = id
              local cov = covered()
              if cov > bestCov or (cov == bestCov and power(id) > bestPow) then
                best, bestCov, bestPow = id, cov, power(id)
              end
            end
          end
          planned[c][0] = best
          if best ~= cur then
            if best ~= 0xFF then bag[best] = (bag[best] or 0) - 1 end
            if cur ~= 0xFF then bag[cur] = (bag[cur] or 0) + 1 end
          end
        end
      end
      -- the kits' slot-0 entries follow the area's choice
      for _, c in ipairs(dress) do
        local worn, pick = gearWorn(c, 0), planned[c] and planned[c][0]
        local kit = kits[c] or {}
        for i = #kit, 1, -1 do if kit[i][1] == 0 then table.remove(kit, i) end end
        if pick ~= nil and pick ~= worn then table.insert(kit, 1, { 0, pick }) end
        kits[c] = (#kit > 0) and kit or nil
      end
      if not opts.quiet then
        M.log(string.format("[%s] area dress for %s: %d gauged species keyed by a hand %d -> %d", tag,
          tostring(leg), #info, before, covered()))
      end
    end
    return kits, members
end
function M.gearDress(opts)
  opts = opts or {}
  local tag = opts.tag or "gear dress"
  return M.lazy(function()
    local kits, members = M.gearDressPlan(opts)
    local steps = {}
    for _, c in ipairs(members) do
      if kits[c] then
        steps[#steps + 1] = M.equipKit(c, kits[c], { tag = tag .. " " .. (GEAR_NAMES[c] or tostring(c)) })
      end
    end
    steps[#steps + 1] = M.call(function()
      for c, kit in pairs(kits) do
        for _, e in ipairs(kit) do
          M.assertEq(gearWorn(c, e[1]), e[2], string.format("%s: %s slot %d holds %s", tag,
            GEAR_NAMES[c] or tostring(c), e[1], gearName(e[2])))
        end
      end
      local parts = {}
      for _, c in ipairs(members) do
        parts[#parts + 1] = string.format("%s %02X %02X %02X %02X", GEAR_NAMES[c] or tostring(c),
          gearWorn(c, 0), gearWorn(c, 1), gearWorn(c, 2), gearWorn(c, 3))
      end
      M.log(string.format("[%s] worn: %s", tag, table.concat(parts, "; ")))
    end)
    return M.seqStep(steps)
  end)
end

-- M.elementDress(mask, opts): dress the seated members against a boss whose
-- damage comes in the elements of `mask` (ItemProp's bit order: fire, ice,
-- bolt, poison, wind, pearl, earth, water), as a player who has read the
-- boss does: for each member, the shield slot (unless a two-weapon relic
-- holds that hand), the helmet and the armor take the bag piece that covers
-- the mask best (an element it absorbs 3, nulls 2, halves 1, is weak to -3;
-- ItemProp +22, +23, +15, +24), its defense and magic defense the
-- tie-break, wherever it covers more than what is worn.  One Equip session
-- per member who changes.  (#273: Doom's Ice 3, N. Cross and Absolute 0)
function M.elementDress(mask, opts)
  opts = opts or {}
  local tag = opts.tag or "element dress"
  local function cover(id)
    if id == nil or id == 0xFF then return 0 end
    local s = 0
    for b = 0, 7 do
      if (mask >> b) & 1 == 1 then
        if (gearByte(id, 22) >> b) & 1 == 1 then s = s + 3
        elseif (gearByte(id, 23) >> b) & 1 == 1 then s = s + 2
        elseif (gearByte(id, 15) >> b) & 1 == 1 then s = s + 1 end
        if (gearByte(id, 24) >> b) & 1 == 1 then s = s - 3 end
      end
    end
    return s * 1000 + gearByte(id, 20) + gearByte(id, 21)
  end
  return M.lazy(function()
    local steps, taken = {}, {}
    for _, c in ipairs(seated()) do
      if c <= 13 and M.relicMenuRefuses(c) then
        -- the Equip menu refuses a fallen member (M.equipKit): the care before the dress revives where the bag
        -- or a Life allows, and a member it could not revive goes into the fight as he stands
        M.log(string.format("[%s] %s is down (HP %d, status1 $%02X): the Equip menu refuses him; not dressed", tag,
          GEAR_NAMES[c] or tostring(c), M.charHp(c), M.charStatus1(c)))
      elseif c <= 13 then
        local kit = {}
        for slot = 1, 3 do
          if not (slot == 1 and leftHand(c) ~= "shield") then
            local worn = gearWorn(c, slot)
            local best, bs = nil, cover(worn)
            for id = 0, 0xFE do
              if M.invCountOf(id) - (taken[id] or 0) > 0 and gearType(id) == GEAR_SLOT_TYPE[slot] and wearable(c, id)
                 and cover(id) > bs then
                best, bs = id, cover(id)
              end
            end
            if best and bs // 1000 > cover(worn) // 1000 then
              kit[#kit + 1] = { slot, best }
              taken[best] = (taken[best] or 0) + 1
              M.log(string.format("[%s] %s slot %d $%02X -> $%02X (cover %d -> %d)", tag, GEAR_NAMES[c] or tostring(c),
                slot, worn, best, cover(worn) // 1000, bs // 1000))
            end
          end
        end
        if #kit > 0 then steps[#steps + 1] = M.equipKit(c, kit, { tag = tag .. ": " .. (GEAR_NAMES[c] or c) }) end
      end
    end
    if #steps == 0 then return M.logStep("[" .. tag .. "] nothing in the bag covers better") end
    -- an area overlay (#524): the gear rule takes it off at the save's baseline
    steps[#steps + 1] = M.overlayOn("element dress", tag)
    return M.seqStep(steps)
  end)
end

-- The towns' weapon and armor counters, decoded from the ROM's data
-- (route_data.py `map`: the town map's short entrances, the shop map's
-- shopkeeper NPC and the shop_menu its event runs, event_main.asm).  Each
-- entry: the town's door, the shop map and the tile the door lands on, the
-- keeper(s), and the way out (the landing tile, then DOWN onto the exit row
-- -- every one of these maps' exits sits under its landing).  A town whose
-- counters stand on the street (Nikeah) has keepers and no door.
local GEAR_TOWNS = {}
local function town(maps, counters)
  for _, m in ipairs(maps) do GEAR_TOWNS[m] = counters end
end
town({ 20, 32 }, {                                   -- Narshe
  { what = "weapon", door = { 32, 30 }, map = 24, land = { 25, 13 }, keeper = { 28, 10 } },
  { what = "armor", door = { 43, 11 }, map = 25, land = { 6, 14 }, keeper = { 6, 7 } },
})
town({ 74, 75 }, {                                   -- South Figaro's arsenal
  { what = "weapon", door = { 29, 17 }, map = 77, land = { 103, 16 }, keeper = { 103, 9 } },
  { what = "armor", door = { 35, 17 }, map = 77, land = { 114, 16 }, keeper = { 114, 10 } },
})
town({ 157 }, {                                      -- Mobliz's arsenal
  { what = "weapon", door = { 8, 29 }, map = 161, land = { 10, 47 }, keeper = { 11, 37 } },
  { what = "armor", door = { 12, 29 }, map = 161, land = { 23, 47 }, keeper = { 22, 37 } },
})
-- Nikeah (169) is left out: its weapon and armor keepers stand behind the
-- street's crates, and from the one reachable tile below the weapon keeper,
-- (17,44), A opened nothing in 3000 frames (sabin_done, three attempts:
-- "timeout after 3000 frames driving toward gear Nikeah: weapon counter:
-- shop opens").  A talk tile for them is a follow-up.
town({ 188, 189 }, {                                 -- Kohlingen's general store
  { what = "weapon", door = { 11, 11 }, map = 194, land = { 12, 39 }, keeper = { 9, 35 } },
  { what = "armor", door = { 11, 11 }, map = 194, land = { 12, 39 }, keeper = { 15, 35 } },
})
town({ 198 }, {                                      -- Jidoor
  { what = "weapon", door = { 16, 41 }, map = 204, land = { 39, 50 }, keeper = { 39, 43 } },
  { what = "armor", door = { 6, 56 }, map = 203, land = { 56, 51 }, keeper = { 58, 45 } },
})
town({ 242, 253 }, {                                 -- Vector
  { what = "weapon", door = { 11, 52 }, map = 246, land = { 27, 15 }, keeper = { 29, 10 } },
  { what = "armor", door = { 11, 41 }, map = 248, land = { 8, 14 }, keeper = { 8, 10 } },
})
town({ 284 }, {                                      -- Maranda
  { what = "weapon", door = { 18, 9 }, map = 289, land = { 54, 22 }, keeper = { 54, 16 } },
  { what = "armor", door = { 6, 12 }, map = 290, land = { 44, 13 }, keeper = { 44, 8 } },
})
town({ 305, 306 }, {                                 -- Tzen
  { what = "weapon", door = { 6, 22 }, map = 309, land = { 39, 50 }, keeper = { 38, 43 } },
  { what = "armor", door = { 8, 17 }, map = 310, land = { 56, 51 }, keeper = { 58, 45 } },
})
town({ 323, 324 }, {                                 -- Albrook
  { what = "weapon", door = { 23, 19 }, map = 326, land = { 4, 55 }, keeper = { 3, 51 } },
  { what = "armor", door = { 39, 19 }, map = 327, land = { 101, 23 }, keeper = { 102, 18 } },
})
town({ 340, 341, 343, 344 }, {                       -- Thamasa's arsenal
  { what = "weapon", door = { 14, 37 }, map = 345, land = { 10, 47 }, keeper = { 11, 37 } },
  { what = "armor", door = { 20, 37 }, map = 345, land = { 23, 47 }, keeper = { 22, 37 } },
})
M.GEAR_TOWNS = GEAR_TOWNS

local function gearSettled(m)
  return function()
    return mapLow() == m and M.hasControl() and M.tileAligned() and not M.dialogWaiting()
      and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
  end
end

-- M.gearStop(opts): the town stop.  Standing on a town map in GEAR_TOWNS
-- with control, visit its weapon and armor counters (opts.only = "weapon"
-- or "armor" for one), buy by the plan, and dress the seated party.
-- opts.joining, opts.keep, opts.reserve pass to the plan; opts.fight,
-- opts.healer and opts.avoid (tiles the town's walks keep off) to the walks.  Ends back on the town map, where it began.
function M.gearStop(opts)
  opts = opts or {}
  local tag = opts.tag or "gear"
  return M.lazy(function()
    local townMap = mapLow()
    local counters = GEAR_TOWNS[townMap]
    if counters == nil then
      error(string.format("[%s] map %d is not a town with weapon/armor counters in GEAR_TOWNS",
        tag, townMap), 0)
    end
    local gil0 = M.gil()
    local nav = { maxFrames = 9000, playBattles = "tactical", fight = opts.fight, healer = opts.healer,
      avoid = opts.avoid }
    local steps = { M.logStep(string.format("[%s] town map %d: %d counter(s), gil %d, f%d",
      tag, townMap, #counters, gil0, M.frame)) }
    for _, k in ipairs(counters) do
      if opts.only == nil or opts.only == k.what then
        local what = string.format("%s: %s counter", tag, k.what)
        if k.door then
          steps[#steps + 1] = M.crossDoor(k.door[1], k.door[2], k.map, k.land[1], k.land[2],
            string.format("%s door %d(%d,%d)->%d", what, townMap, k.door[1], k.door[2], k.map),
            { fight = opts.fight, avoid = opts.avoid })
        end
        steps[#steps + 1] = M.shopTalk(k.keeper[1], k.keeper[2], what, { fight = opts.fight, healer = opts.healer })
        steps[#steps + 1] = M.gearBuy({ tag = tag, joining = opts.joining, keep = opts.keep,
          reserve = opts.reserve })
        steps[#steps + 1] = M.shopClose(what)
        if k.door then
          steps[#steps + 1] = M.navTo(k.land[1], k.land[2], nav)
          local hb = 0
          steps[#steps + 1] = M.driveUntil(function() return mapLow() == townMap end, 900, {
            M.call(function()
              hb = hb + 1
              if M.dialogWaiting() then M.setPad(hb % 8 < 4 and { "a" } or {}); return end
              M.setPad({ down = true })
            end),
          }, what .. ": out to the street")
          steps[#steps + 1] = M.release()
          steps[#steps + 1] = M.waitUntil(gearSettled(townMap), 2400, what .. ": street control", 5)
          steps[#steps + 1] = M.waitFrames(20)
        end
      end
    end
    steps[#steps + 1] = M.gearDress({ tag = tag .. " dress", keep = opts.keep })
    steps[#steps + 1] = M.call(function()
      M.log(string.format("[%s] stop done: spent %d GP, gil %d, f%d", tag, gil0 - M.gil(), M.gil(), M.frame))
    end)
    return M.seqStep(steps)
  end)
end

-- M.activeTopLevel(): the highest level in the active party.
function M.activeTopLevel()
  local act, top = M.readByte(0x1A6D) & 0x07, 0
  for c = 0, 15 do
    if (M.readByte(0x1850 + c) & 0x07) == act then
      top = math.max(top, M.readByte(0x1600 + 37 * c + 8))
    end
  end
  return top
end

-- M.careStockPotions(level, opts): the Potion target at a counter that
-- sells no Tonics (#411; docs/design/supply.md "Field care where no Tonic
-- is sold").  The owner's rule (2026-10-06): top up to 99 Tonics at every
-- town shop that sells them -- and no World of Ruin counter does, nor
-- Jidoor's or Albrook's (shop_prop.dat: $E8 only in shops 3, 4, 8, 12, 15,
-- 35, 36, 39, 85).  Where none is sold the field care rides on Potions, so
-- a counter stocks:
--   the combat reserve (the Potion band, level x 1.5) at the level the
--     legs ahead reach (opts.ahead levels on, default 4),
-- + the field-care HP the 99 Tonics would have carried and the bag's
--     Tonics do not (4950 HP less 50 a Tonic held), in Potions at 250,
-- + opts.spend: the Potions the legs to the next counter measured spending.
-- opts.tonics: the Tonics the bag will hold leaving the counter (a counter
-- that sells them tops up to 99 after the Potions), else the bag's count.
-- The reserve stops at the Potion band's cap, 79 (audit_supplies.py
-- POTION_BAND_CAP: one 99-stack holds that reserve and the field care's 20
-- Potions, docs/design/level-curve.md "The World of Ruin"), and the target
-- at the stack's 99: past it the field care moves to Tents, inns and
-- boosted Cure.  #419: the target used to raise past 99, which the
-- look-ahead and a spend of 10 reach from about L43.
M.POTION_BAND_CAP = 79
function M.careStockPotions(level, opts)
  opts = opts or {}
  local ahead = opts.ahead or 4
  local reserve = math.min(M.POTION_BAND_CAP, math.ceil((level + ahead) * 1.5))
  local gap = math.max(0, 99 * 50 - 50 * (opts.tonics or M.invCountOf(0xE8)))
  local want = reserve + math.ceil(gap / 250) + (opts.spend or 0)
  -- not logged at frame 0: a generator's file scope can price its list
  -- before the game has loaded a party, from RAM nothing wrote yet
  if want > 99 then
    if M.frame > 0 then
      M.log(string.format("careStockPotions: L%d+%d wants %d Potions (reserve %d + field care %d + spend %d); "
        .. "the stack holds 99", level, ahead, want, reserve, math.ceil(gap / 250), opts.spend or 0))
    end
    want = 99
  end
  return want
end

-- M.weaponHeals(id): the weapon's blow heals what it hits (ItemProp +27
-- high nibble $0C, battle_main.asm AttackerEffect_0c: the Heal Rod).  No
-- weapon to fight with; the game's own Optimum skips it (equip.asm ImpItem).
function M.weaponHeals(id)
  if id == nil or id == 0xFF then return false end
  return (M.readRomByte((M.sym("ItemProp") & 0x3FFFFF) + id * 30 + 27) >> 4) == 0x0C
end

-- M.bagWeapons(c): the weapons in the bag ($1869 ids with a count), each
-- once, strongest first by the ROM's power byte (ItemProp +$14; the
-- record's type +$00 low bits = 1 is a weapon); with a character id, only
-- those its actor can equip (ItemProp +$01, a 16-bit mask by actor --
-- the list the Equip menu itself filters by).  A weapon whose blow heals
-- (M.weaponHeals: the Heal Rod, power 200, so first by power) is left out:
-- STRAGO re-armed with it for Hidon, and his Fight and GOGO's Mimic of it
-- healed Hidon 22424 -> 24440 until the 300000-frame cap (#485: the Tzen
-- house's Heal Rod; build/attempts/wt/v038-wor-sweeps-b4/hidon/).
function M.bagWeapons(c)
  local seen, out = {}, {}
  local ip = M.sym("ItemProp") & 0x3FFFFF
  for i = 0, 255 do
    local id = M.readByte(0x1869 + i)
    if id ~= 0xFF and M.readByte(0x1969 + i) > 0 and not seen[id] then
      local t = M.readRomByte(ip + id * 30)
      local wears = c == nil
        if not wears then
          wears = (M.equipWord(id) >> M.charActor(c)) & 1 == 1
        end
      if (t & 0x80) == 0 and (t & 0x07) == 1 and wears and not M.weaponHeals(id) then
        seen[id] = true
        out[#out + 1] = id
      end
    end
  end
  table.sort(out, function(a, b)
    local pa, pb = M.itemPower(a), M.itemPower(b)
    if pa ~= pb then return pa > pb end
    return a < b
  end)
  return out
end

-- M.poolSpecies(group): every species the encounter group can deal, as the
-- { {slot=, species=}, ... } list M.absorbClashesFor reads (#404).
function M.poolSpecies(group)
  local out, seen = {}, {}
  local pool = M.encounterPool(group)
  for slot = 1, 4 do
    for _, f in ipairs(pool[slot].formations) do
      for _, sp in ipairs(f.species) do
        if not seen[sp] then seen[sp] = true; out[#out + 1] = { slot = #out, species = sp } end
      end
    end
  end
  return out
end

-- M.absorbSafeArms(chars, species, opts): for each listed character (char
-- ids; nil = the active party), each hand whose weapon one of `species`
-- ABSORBS (M.absorbClashesFor, the absorb guard's own reads) takes the
-- strongest bag weapon none of them absorbs (M.bagWeapons, by the ROM's
-- power byte; what the hand can wear is the game's list, equipKit's
-- ladder).  Then it asserts no listed hand is left holding an absorbed
-- weapon.  `species` is a list of species ids or {slot=,species=} records,
-- or a function returning one (read when the step runs).  A party with no
-- clash opens no menu.
function M.absorbSafeArms(chars, species, opts)
  opts = opts or {}
  local tag = opts.tag or "absorb-safe arms"
  local function norm()
    local sp = type(species) == "function" and species() or species
    local out = {}
    for i, v in ipairs(sp) do
      out[#out + 1] = type(v) == "table" and v or { slot = i - 1, species = v }
    end
    return out
  end
  local function mine(w)
    if chars == nil then return true end
    for _, c in ipairs(chars) do if c == w.char then return true end end
    return false
  end
  local function clashes(sp)
    local out = {}
    for _, c in ipairs(M.absorbClashesFor(M.partyWeapons(), sp)) do
      if mine(c) then out[#out + 1] = c end
    end
    return out
  end
  local function armHand(c, sp)
    local steps = {}
    local slot = c.hand == "R" and 0 or 1
    local items = {}
    local bag = M.bagWeapons(c.char)
    for _, it in ipairs(bag) do
      if #M.absorbClashesFor({ { char = c.char, hand = c.hand, item = it } }, sp) == 0 then
        items[#items + 1] = { slot, it }
      end
    end
    M.log(string.format("[%s] %s -- re-arming from %d bag weapon(s), strongest first", tag,
      M.clashStr(c), #items))
    if #items > 0 then
      steps[#steps + 1] = M.equipKit(c.char, items,
        { tag = string.format("%s: char %d %s-hand", tag, c.char, c.hand), ladder = true })
      -- the hand holds the best absorb-safe weapon: the strongest by the
      -- ROM's power byte among every bag weapon this actor can equip that
      -- none of the fights ahead absorbs (a ladder that stopped early, or
      -- a pick by list order, fails here)
      local best, cc, hand = items[1][2], c.char, slot
      for _, it in ipairs(items) do
        if M.itemPower(it[2]) > M.itemPower(best) then best = it[2] end
      end
      steps[#steps + 1] = M.call(function()
        local got = M.readByte(0x1600 + 37 * cc + 0x1F + hand)
        M.assertEq(M.itemPower(got) >= M.itemPower(best), true, string.format(
          "%s: char %d's %s-hand took the best absorb-safe weapon ($%02X power %d; "
          .. "the best was $%02X power %d)", tag, cc, hand == 0 and "R" or "L", got,
          M.itemPower(got), best, M.itemPower(best)))
      end)
    end
    if #steps == 0 then steps[1] = M.call(function() end) end
    return steps
  end
  local function build()
    local sp = norm()
    local steps = {}
    -- each hand's bag is read when its step starts, not here: a hand re-armed
    -- before it may have taken the strongest piece out of the bag (#350's
    -- line, fc_landing: LOCKE's R-hand took the one $0F, and the L-hand's
    -- list, read before, still named it: "the best was $0F power 108")
    for _, c in ipairs(clashes(sp)) do
      steps[#steps + 1] = M.lazy(function() return M.seqStep(armHand(c, sp)) end)
    end
    steps[#steps + 1] = M.call(function()
      local left, lines = clashes(sp), {}
      for _, c in ipairs(left) do lines[#lines + 1] = M.clashStr(c) end
      M.assertEq(#left, 0, tag .. ": no hand holds a weapon the fights ahead absorb"
        .. (#left > 0 and (": " .. table.concat(lines, "; ")) or ""))
    end)
    return M.seqStep(steps)
  end
  return M.lazy(build)
end

-- ---- relics: who wears which ---------------------------------------------
-- M.relicPlan(members) decides the party's relic slots from the ROM's own
-- item records (ItemProp, 30 bytes), the way a person reading the relic
-- descriptions would, and M.dressRelics(members) puts the plan on through
-- the Relic menu (M.equipKit).  The rule (guidelines "Relics matter",
-- "Ribbons are worth going out of your way for"):
--   1. A worn two-weapon relic (Genji Glove, Gauntlet, Merit Award: +12
--      bits $38) stays where it is: it decides the hands.  A spare one in
--      the bag goes on the main boost-Fighter not wearing one (the highest
--      vigor), and the Relic menu's Optimum arms the second hand.  A worn
--      relic the rule does not rank (Coin Toss, Exp. Egg, ...) stays too.
--   2. The widest guard (status protection, +6/+7, and nothing else; the
--      Ribbon's ten statuses) goes next, to the party's caster: the member
--      with the most spells learned ($1A6E; characters 0-11 have a row).
--      Mute and Imp take a caster's Magic (and Imp her Runic) while the
--      others keep their verbs, and Sleep, Muddle and Zombie cost every
--      member alike.  When she cannot wear it or has no free slot it goes
--      to the next member by spells learned who can.
--   3. Then every other ranked relic, in rank order, each to a free slot
--      of the member it helps most:
--        a ward for this fight's damage (#351)     rank 6, the caster first
--          (Shell for threats.magic, Safe for threats.physical; auto,
--          +8 $20/$40, or near-fatal, +13 bits 0/1: the Czarina Ring);
--          a ward the fight does not call for is a spare (step 4 only)
--        Haste (+8 bit 3: RunningShoes)            rank 5, the slowest member
--        +25% physical and magic (+9 = $03: Hero Ring) rank 4, a fighter
--        vigor x1.5 (+11 bit 7: Hyper Wrist) or
--          +25% physical (+9 bit 0: Atlas Armlet)   rank 3, a fighter
--        counter (+12 bit 1: Black Belt)           rank 2, a fighter
--        +25% magic (+9 bit 1: Earrings)           rank 2, a caster only
--        a guard                                   rank 1, by the threatened
--                                                  statuses it covers
--      "A fighter" is a member whose Fight swings two weapons first (each
--      scaled swing lands twice), then by vigor (+$1A); "the slowest" by
--      speed (+$1B); "a caster" by magic (+$1D) among members with a spell
--      learned.  Ties go to the member already wearing the relic, then to
--      the order of `members`.
--   3b. The Exp. Egg (+13 bit 3) to the member furthest behind on levels,
--      in a free slot or in place of the lowest-ranked relic there that
--      is not threat-critical (a spare, a guard adding no threatened
--      status, then an acting relic by rank), never when arming for a
--      boss (threats.boss); opts.egg = false leaves it to step 4.
--   4. A slot nothing above took keeps what it holds, else the leftover
--      the member can wear, else it comes empty when what it held went to
--      another member above (the Relic menu's Remove).
-- Arm per fight (#351): a generator calls this before a fight with that
-- fight's threats (M.FIGHT_THREATS) and again after with the arc's.
-- The threatened statuses are opts.threats ({ s1 =, s2 = } STATUS1/2
-- masks: what the coming fights inflict, an informed reading the caller
-- states); without them every status counts.  A guard covering none of
-- them only fills a slot nothing else takes.
-- Acting relics outrank guards because a guard only matters when its
-- status lands, and the Ribbon (which covers every status the plain guards
-- do) is already on.  Reads only; the dressing is the Relic menu's presses.
-- The statuses an arc's coming fights inflict, for the rule's guards
-- (opts.threats), one entry per arc its generators share.
-- "wor-falcon": the Falcon arc (route-wor-falcon 3.5, 4.2, 6 and
-- 12.3-12.4, an informed reading): the tomb's Zombie, the Mad Oscar's Sour
-- Mouth (Imp, Poison, Dark; Sleep, Muddle, Mute), the Sap seen there, and
-- the monster chest's PetriBlast.  STATUS1 $67, STATUS2 $E8.
M.ARC_THREATS = {
  ["wor-falcon"] = { s1 = 0x67, s2 = 0xE8 },
}
-- The statuses and the kind of damage one fight deals, for the rule when a
-- generator arms per fight (#351) rather than per arc.  `magic` and
-- `physical` say which kind dominates the fight's damage: a Shell (Safe)
-- relic -- auto or near-fatal -- is ranked for a magic (physical) fight.
-- "dullahan": event battle 85, an informed reading of his actions in the
-- Falcon's lab (build/attempts/wt/wor-falcon/final/dull/, the [monact]
-- tallies): Ice 2, Ice 3, Pearl, L? Pearl and N. Cross carry his damage
-- (Pearl 1083-1086 a hit, Ice 2 to 623), his Battle 195-460; the only
-- status he landed in 80 runs was Frozen, twice, which no relic's
-- status-1/2 guard covers.  The Czarina Ring in place of CELES's Ribbon
-- cut Potions 37 -> 21 and Fenix Downs 2 -> 0 on the same four entry
-- states (dullczar/ against dull/, 32/32 won either way).
-- "tentacles": event battle 84 (Figaro's engine room), an informed reading
-- of the four Tentacles' scripts (route-wor-edgar 6, AIScript _283 and
-- _316-_318): Bio (power 53, Bio-sized hits of 525-535) and Poison are
-- magic and inflict Poison (STATUS1 $04); their Battle hits run 57-122;
-- Entwine's and the Special's Slow is STATUS3, which no relic guards.
-- "doomgaze": formation $1CF in the air, AIScript _285 (ai_script.asm): L5
-- Doom once, then {Battle, Doom, Ice 3}, {Doom, Aero, Aero}, {nothing,
-- Escape, Escape} round and round until it escapes.  Doom and L5 Doom
-- inflict Wound (STATUS1 $80) whatever the HP; the Safety Bit and the
-- Memento Ring guard it (ItemProp +6 $C2).  #504: Doom felled TERRA,
-- CELES and STRAGO at full HP on key be10-g01CF while RELM, in the
-- Memento Ring, fell only to a Battle
-- (build/attempts/wt/v038-phoenix-152/lab/logs/base_k4_s5.run.log.gz).
M.FIGHT_THREATS = {
  dullahan = { s1 = 0x00, s2 = 0x00, magic = true, boss = true },
  tentacles = { s1 = 0x04, s2 = 0x00, magic = true, boss = true },
  doomgaze = { s1 = 0x80, s2 = 0x00 },
}
local RELIC_NAMES = {
  [0xB0] = "Goggles", [0xB1] = "Star Pendant", [0xB2] = "Peace Ring", [0xB3] = "Amulet",
  [0xB5] = "Jewel Ring", [0xB7] = "Barrier Ring", [0xB8] = "MithrilGlove", [0xB9] = "Guard Ring",
  [0xBA] = "RunningShoes", [0xC1] = "Czarina Ring", [0xC3] = "Earrings", [0xC4] = "Atlas Armlet",
  [0xC8] = "Pod Bracelet", [0xC9] = "Hero Ring", [0xCA] = "Ribbon", [0xD1] = "Genji Glove",
  [0xD2] = "Hyper Wrist", [0xD5] = "Black Belt", [0xDB] = "Memento Ring", [0xDC] = "Safety Bit",
  [0xE0] = "Marvel Shoes", [0xE4] = "Exp. Egg",
  [0xFF] = "(empty)",
}
local function relicName(id)
  return string.format("%s $%02X", RELIC_NAMES[id] or "relic", id)
end
local RIBBON_ID = 0xCA
local function itemProp(id, off)
  return M.readRomByte((M.sym("ItemProp") & 0x3FFFFF) + id * 30 + off)
end
local function popcount(b)
  local n = 0
  while b > 0 do n, b = n + (b & 1), b >> 1 end
  return n
end
local RELIC_EFFECT_OFFS = { 5, 8, 9, 10, 11, 12, 13, 16, 17, 25, 26 }
-- the relic's class under the rule above: rank, affinity, and the statuses
-- it covers -- of `threats` ({ s1 = STATUS1 mask, s2 = STATUS2 mask }, the
-- statuses the coming fights inflict) when given, else of all of them
function M.relicClassRaw(id, threats)
  if id == 0xFF or (itemProp(id, 0) & 7) ~= 5 then return nil end
  local p1, p2 = itemProp(id, 6), itemProp(id, 7)
  local cover = threats and (popcount(p1 & (threats.s1 or 0)) + popcount(p2 & (threats.s2 or 0)))
    or (popcount(p1) + popcount(p2))
  if (itemProp(id, 12) & 0x38) ~= 0 then return { rank = 99, hands = true, cover = cover } end
  -- a ward (#351): Shell or Safe, auto (+8 bits $20/$40: Guard Ring,
  -- Pod Bracelet, Marvel Shoes) or cast once near death (+13 bits 0/1:
  -- Barrier Ring, MithrilGlove, Czarina Ring), ranked first when the
  -- coming fight's damage is of the kind it halves (threats.magic,
  -- threats.physical); otherwise ranked by its other effects as before
  local st3, nf = itemProp(id, 8), itemProp(id, 13)
  local shell = (st3 & 0x20) ~= 0 or (nf & 0x01) ~= 0
  local safe = (st3 & 0x40) ~= 0 or (nf & 0x02) ~= 0
  if threats and ((threats.magic and shell) or (threats.physical and safe)) then
    return { rank = 6, aff = "ward", cover = cover, shell = shell, safe = safe }
  end
  -- a ward this fight does not call for is a spare: off when a ranked
  -- relic wants its slot (the Ribbon back on CELES after Dullahan), kept
  -- where nothing does (step 4), never put on from the bag
  if (shell or safe) and (st3 & ~0x60) == 0 and (nf & ~0x03) == 0 then
    return { rank = 0, aff = "spare", cover = cover }
  end
  if (itemProp(id, 8) & 0x08) ~= 0 then return { rank = 5, aff = "slowest", cover = cover } end
  -- the Exp. Egg (+13 bit 3, double experience): to whoever is behind on
  -- levels, placed after the ranked relics and displacing nothing
  -- threat-critical (#351; relicPlan step 3b)
  if (nf & 0x08) ~= 0 then return { rank = 0, aff = "behind", cover = cover } end
  local dmg = itemProp(id, 9) & 0x03
  if dmg == 0x03 then return { rank = 4, aff = "fighter", cover = cover } end
  if (itemProp(id, 11) & 0x80) ~= 0 or dmg == 0x01 then return { rank = 3, aff = "fighter", cover = cover } end
  if (itemProp(id, 12) & 0x02) ~= 0 then return { rank = 2, aff = "fighter", cover = cover } end
  if dmg == 0x02 then return { rank = 2, aff = "caster", cover = cover } end
  if (p1 | p2) ~= 0 then
    for _, off in ipairs(RELIC_EFFECT_OFFS) do
      if itemProp(id, off) ~= 0 then return nil end
    end
    return { rank = 1, aff = "guard", cover = cover }
  end
  return nil
end

local function charByte(ch, off) return M.readByte(0x1600 + 37 * ch + off) end
-- the spell table ($1A6E, 54 bytes a character) has rows for characters
-- 0-11 only; GOGO's and UMARO's would read the Rage bytes after it
local function spellsLearned(ch)
  if ch > 11 then return 0 end
  local n = 0
  for i = 0, 53 do if M.readByte(0x1A6E + 54 * ch + i) == 0xFF then n = n + 1 end end
  return n
end
local function wearsItem(ch, id)
  return ((M.equipWord(id) >> ch) & 1) == 1
end
M.wearsItem = wearsItem                         -- (ItemProp +1/+2: the character's bit; gen_wor_kt_factory's guards)

-- members: { { charId, "NAME" }, ... }; those not in the active party are
-- left out.  Returns { { ch=, name=, want={ [4]=id, [5]=id }, changes={
-- {slot, id}, ... } }, ... } and logs every decision as a [relics] line.
-- Step 3b's one class test: the relic classes the Egg may take a slot from
-- (a guard or a spare ward, and an acting relic, the lowest rank first;
-- relicPlan then refuses any that is threat-critical), never a two-weapon
-- relic, a ward or another Egg.  A function of its own so field_relicplan's
-- mutants can switch it.
function M.eggMayDisplace(cl)
  return cl ~= nil and not cl.hands and cl.aff ~= "ward" and cl.aff ~= "behind"
end
-- The class, plus `ribbonless`: of the threatened statuses (only when the
-- caller names threats), how many this relic guards that a Ribbon does not
-- (#504 review: against Doom Gaze's Wound the Memento Ring and the Safety
-- Bit guard what the Ribbon cannot).
function M.relicClass(id, threats)
  local cl = M.relicClassRaw(id, threats)
  if cl and threats then
    local r1, r2 = itemProp(RIBBON_ID, 6), itemProp(RIBBON_ID, 7)
    cl.ribbonless = popcount(itemProp(id, 6) & (threats.s1 or 0) & ~r1)
      + popcount(itemProp(id, 7) & (threats.s2 or 0) & ~r2)
  elseif cl then
    cl.ribbonless = 0
  end
  return cl
end
-- Step 4b's class test, the same classes: a Ribbon left in the bag goes over
-- a guard, a spare ward or an acting relic, never a two-weapon relic, a ward
-- or the Exp. Egg (#495).  A function of its own so field_relicspare's mutants
-- can switch it (#499).
-- A relic guarding a threatened status the Ribbon does not (cl.ribbonless,
-- set only when the caller names threats) is threat-critical, as step 3b
-- holds for the Egg: the Ribbon never goes over it (#504 review: 4b put the
-- spare Ribbon over RELM's Memento Ring armed against Doom Gaze's Wound, and
-- Doom then killed her).
function M.ribbonMayDisplace(cl)
  return cl ~= nil and not cl.hands and cl.aff ~= "ward" and cl.aff ~= "behind" and (cl.ribbonless or 0) == 0
end
-- Step 4's choice between two leftovers the threats rank alike (the same
-- rank and threatened cover): x replaces best when it covers more of all the
-- statuses (#504 review: against Doom Gaze's Wound alone the Ribbon and a
-- Star Pendant both cover nothing, and the id order put the Star Pendant on
-- TERRA and left her Ribbon in the bag).  A function of its own so
-- field_relicspare's mutant can switch it.
function M.relicFillBetter(x, best, threats)
  local cx, cb = M.relicClass(x, threats), M.relicClass(best, threats)
  if cx == nil or cb == nil or cx.rank ~= cb.rank or cx.cover ~= cb.cover then return false end
  local ax, ab = M.relicClass(x), M.relicClass(best)
  return (ax and ax.cover or 0) > (ab and ab.cover or 0)
end
function M.relicPlan(members, opts)
  opts = opts or {}
  local tag = opts.tag or "relics"
  local active = M.readByte(0x1A6D) & 0x07
  local ms = {}
  for i, p in ipairs(members) do
    local ch = p[1]
    if (M.readByte(0x1850 + ch) & 0x07) == active and (M.readByte(0x1850 + ch) & 0x07) ~= 0 then
      -- opts.assume[ch] = { [4] = id, [5] = id }: plan as if the member wore
      -- these (a route's fixed kit, M.relicKit); the pool below accounts
      -- for the assumed relic leaving the bag and the real one entering it
      local real = { [4] = charByte(ch, 0x23), [5] = charByte(ch, 0x24) }
      local as = opts.assume and opts.assume[ch]
      local cur = { [4] = as and as[4] or real[4], [5] = as and as[5] or real[5] }
      local m = { ch = ch, name = p[2], order = i, cur = cur, real = real, want = {}, free = {},
        vigor = charByte(ch, 0x1A), speed = charByte(ch, 0x1B), magic = charByte(ch, 0x1D), level = charByte(ch, 8),
        spells = spellsLearned(ch), twoWeapons = false }
      for s = 4, 5 do
        local cl = M.relicClass(cur[s], opts.threats)
        if cl and cl.hands then m.twoWeapons = true end
        -- opts.pin[ch][s]: the slot is decided already and stays as it is (the gear baseline's prizes, #524)
        local pinned = opts.pin and opts.pin[ch] and opts.pin[ch][s]
        if pinned or (cur[s] ~= 0xFF and (cl == nil or cl.hands)) then m.want[s] = cur[s] else m.free[#m.free + 1] = s end
      end
      ms[#ms + 1] = m
    end
  end
  -- the pool: the bag's ranked relics and every worn one not kept in place;
  -- a spare two-weapon relic in the bag is planned apart (step 1)
  local count, ids, spareHands = {}, {}, {}
  -- opts.exclude[id]: a relic the plan never moves or puts on (the gear baseline's prizes, placed before it)
  local function add(id, n)
    if opts.exclude and opts.exclude[id] then return end
    if not count[id] then count[id] = 0; ids[#ids + 1] = id end
    count[id] = count[id] + n
  end
  for s = 0, 255 do
    local id, q = M.readByte(0x1869 + s), M.readByte(0x1969 + s)
    if id ~= 0xFF and q > 0 then
      local cl = M.relicClass(id, opts.threats)
      if cl and not cl.hands then add(id, q) end
      if cl and cl.hands then spareHands[#spareHands + 1] = { id = id, n = q } end
    end
  end
  -- an assumed relic is counted in the bag above but is worn in the plan,
  -- and the real one it replaces would come off into the bag
  for _, m in ipairs(ms) do
    for s = 4, 5 do
      if m.cur[s] ~= m.real[s] then
        local cl = M.relicClass(m.cur[s], opts.threats)
        if cl and not cl.hands and count[m.cur[s]] then count[m.cur[s]] = count[m.cur[s]] - 1 end
        if cl and cl.hands then
          for _, sp in ipairs(spareHands) do if sp.id == m.cur[s] and sp.n > 0 then sp.n = sp.n - 1 end end
        end
        local rl = m.real[s] ~= 0xFF and M.relicClass(m.real[s], opts.threats) or nil
        if rl and not rl.hands then add(m.real[s], 1) end
        if rl and rl.hands then spareHands[#spareHands + 1] = { id = m.real[s], n = 1 } end
      end
    end
  end
  for _, m in ipairs(ms) do
    for _, s in ipairs(m.free) do if m.cur[s] ~= 0xFF then add(m.cur[s], 1) end end
  end
  local lines = {}
  for _, m in ipairs(ms) do
    lines[#lines + 1] = string.format("%s (L%d, vigor %d, speed %d, magic %d, %d spells, %s) wears %s, %s; keeps %s",
      m.name, m.level, m.vigor, m.speed, m.magic, m.spells, m.twoWeapons and "two weapons" or "one weapon",
      relicName(m.cur[4]), relicName(m.cur[5]),
      (function()
        local t = {}
        for s = 4, 5 do if m.want[s] then t[#t + 1] = string.format("slot %d %s", s, relicName(m.want[s])) end end
        return #t > 0 and table.concat(t, ", ") or "nothing"
      end)())
  end
  local function take(m, id, why)
    -- the slot it already sits in, else the first free slot
    local slot = nil
    for _, s in ipairs(m.free) do if m.cur[s] == id and not m.want[s] then slot = s end end
    if not slot then for _, s in ipairs(m.free) do if not m.want[s] then slot = slot or s end end end
    m.want[slot] = id
    count[id] = count[id] - 1
    lines[#lines + 1] = string.format("%s goes to %s's slot %d (over %s): %s", relicName(id), m.name, slot,
      relicName(m.cur[slot]), why)
    return slot
  end
  local function hasFree(m)
    for _, s in ipairs(m.free) do if not m.want[s] then return true end end
    return false
  end
  local function wearing(m, id) return m.cur[4] == id or m.cur[5] == id end
  -- 1. a spare two-weapon relic in the bag (a Genji Glove, Gauntlet or
  -- Merit Award) goes on the main boost-Fighter not already wearing one:
  -- the highest vigor (guidelines "Relics matter, the Genji Glove
  -- especially").  The Relic menu's own Optimum then arms the second hand
  -- (dressRelics keeps that re-equip rather than putting the gear back).
  -- (opts.spareHands = false skips this step: M.relicKit, whose caller
  -- decides the hands with the gear)
  for _, sp in ipairs(opts.spareHands ~= false and spareHands or {}) do
    for _ = 1, sp.n do
      local best = nil
      for _, m in ipairs(ms) do
        if not m.twoWeapons and hasFree(m) and wearsItem(m.ch, sp.id)
            and (best == nil or m.vigor > best.vigor) then best = m end
      end
      if best then
        count[sp.id] = (count[sp.id] or 0) + 1
        take(best, sp.id, string.format("a spare two-weapon relic to the main boost-Fighter without one (vigor %d)",
          best.vigor))
        best.twoWeapons, best.handCome = true, true
      end
    end
  end
  -- 2. the widest guard to the caster (the most spells learned); when she
  -- cannot wear it or has no free slot, to the next member by spells
  -- learned (then the order of `members`) who can: never left in the bag
  -- (ties on the threatened statuses go to the guard covering more of all
  -- of them: a Ribbon over a Jewel Ring when the threat is Petrify alone)
  -- (guards tied on both covers are all the widest: the member the rule reaches first takes the one of them he
  -- wears, else the lowest id he can wear, so the plan reads the same after it is put on -- the gear baseline's
  -- check, #524, met the pool's order deciding the tie: wor-sabin-v1's Amulet gave way to a guard SABIN could not
  -- wear that stood first only because the Amulet, worn, joined the pool last; at wor-veldt-cave-v1 RELM's Memento
  -- Ring won the tie worn and the Amulet, worn after, won it back)
  local wcover, wall = 0, 0
  for _, id in ipairs(ids) do
    local cl = M.relicClass(id, opts.threats)
    local all = cl and M.relicClass(id).cover or 0
    if count[id] > 0 and cl.rank == 1 and (cl.cover > wcover or (cl.cover == wcover and all > wall)) then
      wcover, wall = cl.cover, all
    end
  end
  local tied = {}
  for _, id in ipairs(ids) do
    local cl = M.relicClass(id, opts.threats)
    if count[id] > 0 and cl.rank == 1 and wcover > 0 and cl.cover == wcover and M.relicClass(id).cover == wall then
      tied[#tied + 1] = id
    end
  end
  table.sort(tied)
  local function widestFor(m)
    local pick = nil
    for _, id in ipairs(tied) do
      if wearsItem(m.ch, id) and (pick == nil or (wearing(m, id) and not wearing(m, pick))) then pick = id end
    end
    return pick
  end
  -- opts.guardTo (a character id) names the widest guard's wearer instead:
  -- a lever for a lab comparing wearers, not the rule
  if opts.guardTo then
    local to = nil
    for _, m in ipairs(ms) do if m.ch == opts.guardTo then to = m end end
    local wide = to and widestFor(to)
    if wide and hasFree(to) then
      take(to, wide, string.format("the widest guard (%d of the threatened statuses) to %s: opts.guardTo, a lab's lever",
        wcover, to.name))
    end
  elseif #tied > 0 then
    local byspells = {}
    for _, m in ipairs(ms) do byspells[#byspells + 1] = m end
    table.sort(byspells, function(a, b)
      if a.spells ~= b.spells then return a.spells > b.spells end
      return a.order < b.order
    end)
    local others = {}
    for _, m in ipairs(byspells) do others[#others + 1] = string.format("%s %d", m.name, m.spells) end
    local first = byspells[1]
    for _, m in ipairs(byspells) do
      local wide = widestFor(m)
      if hasFree(m) and wide then
        if m == first and m.spells > 0 then
          take(m, wide, string.format("the widest guard (%d of the threatened statuses) to the party's caster "
            .. "(spells learned: %s): Mute and Imp take her Magic and Runic, Sleep, Muddle and Zombie every member's turns",
            wcover, table.concat(others, ", ")))
        else
          take(m, wide, string.format("the widest guard (%d of the threatened statuses) to %s, the first by spells "
            .. "learned (%s) who can wear it with a free slot", wcover, m.name, table.concat(others, ", ")))
        end
        break
      end
    end
  end
  -- 3. the rest, by rank
  local order = {}
  for _, id in ipairs(ids) do order[#order + 1] = id end
  -- (relics tied on rank and cover go in id order, not by how many are worn: the order must read the same after
  -- the plan is put on, and a count of wearers moves with it -- the gear baseline's check, #524, met CYAN's Atlas
  -- Armlet planned first, then both Hyper Wrists first once they were worn, at wor-narshe-cliffs-v1; the members
  -- each relic goes to still prefer its wearer)
  table.sort(order, function(a, b)
    local ca, cb = M.relicClass(a, opts.threats), M.relicClass(b, opts.threats)
    if ca.rank ~= cb.rank then return ca.rank > cb.rank end
    if ca.cover ~= cb.cover then return ca.cover > cb.cover end
    return a < b
  end)
  -- the threatened statuses a guard adds to what the member is planned to wear
  local function adds(m, id)
    local t = opts.threats or { s1 = 0xFF, s2 = 0xFF }
    local h1, h2 = 0, 0
    for s = 4, 5 do
      local w = m.want[s]
      if w then h1, h2 = h1 | itemProp(w, 6), h2 | itemProp(w, 7) end
    end
    return popcount(itemProp(id, 6) & (t.s1 or 0) & ~h1) + popcount(itemProp(id, 7) & (t.s2 or 0) & ~h2)
  end
  for _, id in ipairs(order) do
    local cl = M.relicClass(id, opts.threats)
    while count[id] > 0 and cl.aff ~= "behind" and cl.aff ~= "spare" do
      local cands = {}
      for _, m in ipairs(ms) do
        if hasFree(m) and wearsItem(m.ch, id) and (cl.aff ~= "caster" or m.spells > 0)
            and (cl.aff ~= "guard" or adds(m, id) > 0) then
          cands[#cands + 1] = m
        end
      end
      if #cands == 0 then break end
      table.sort(cands, function(a, b)
        if cl.aff == "fighter" then
          if a.twoWeapons ~= b.twoWeapons then return a.twoWeapons end
          if a.vigor ~= b.vigor then return a.vigor > b.vigor end
        elseif cl.aff == "slowest" then
          if a.speed ~= b.speed then return a.speed < b.speed end
        elseif cl.aff == "caster" then
          if a.magic ~= b.magic then return a.magic > b.magic end
        elseif cl.aff == "ward" then
          if a.spells ~= b.spells then return a.spells > b.spells end
        end
        local wa, wb = wearing(a, id), wearing(b, id)
        if wa ~= wb then return wa end
        return a.order < b.order
      end)
      local m = cands[1]
      local why = ({
        slowest = string.format("Haste, rank 5, to the slowest member with a free slot (speed %d)", m.speed),
        fighter = string.format("rank %d, to the member whose Fight it scales most (%s, vigor %d)", cl.rank,
          m.twoWeapons and "two weapons" or "one weapon", m.vigor),
        caster = string.format("+25%% magic, rank 2, to the caster (magic %d)", m.magic),
        guard = string.format("a guard (%d of the threatened statuses), rank 1, to a slot nothing better took", cl.cover),
        ward = string.format("a ward (%s) against the fight's %s damage, rank 6, to the party's caster first "
          .. "(%d spells learned)", (cl.shell and cl.safe) and "Shell and Safe" or cl.shell and "Shell" or "Safe",
          -- (a ward is ranked only for a fight's threats, but this table is
          -- built for every take, threats or none)
          (opts.threats and opts.threats.magic and opts.threats.physical) and "magic and physical"
          or (opts.threats and opts.threats.magic) and "magic" or "physical", m.spells),
      })[cl.aff]
      take(m, id, why)
    end
  end
  -- 3b. the Exp. Egg (#351): to the member furthest behind on levels
  -- (below the party's highest), "when no threat-critical relic is
  -- displaced" (the owner's ranking, v0.24 ombudsman C5): into a free slot,
  -- else in place of the lowest-ranked relic planned there that is not
  -- threat-critical -- a spare ward, a guard adding no threatened status
  -- the member would not otherwise have, then an acting relic by rank
  -- (counter or +25% magic 2, vigor 3, +25% both 4, Haste 5).  A guard
  -- that adds a threatened status, a ward this fight calls for and a
  -- two-weapon relic are threat-critical and never displaced.  Among the
  -- members tied furthest behind, the one whose displaced relic ranks
  -- lowest (one already wearing the Egg first).  Never when arming for a
  -- boss (threats.boss).  Nobody behind: step 4.
  -- History: the first cut (f8f9ad66) took SETZER's Black Belt in 11 of 13
  -- tomb runs and EDGAR's RunningShoes in 2; its review then barred every
  -- acting relic, after which the chain never wore the Egg at all
  -- ("[relics after Dullahan] SETZER: slot 4 Black Belt $D5, slot 5 Star
  -- Pendant $B1", build/attempts/wt/v026-field/351/).
  local function critical(m, s)
    local w = m.want[s]
    if w == nil then return false end
    local cl = M.relicClass(w, opts.threats)
    if cl == nil or cl.hands or cl.aff == "ward" then return cl ~= nil end
    if cl.aff == "guard" then
      local saved = m.want[s]
      m.want[s] = nil
      local a = adds(m, w)
      m.want[s] = saved
      return a > 0
    end
    return false
  end
  local top = 0
  for _, m in ipairs(ms) do if m.level > top then top = m.level end end
  for _, id in ipairs(order) do
    local cl = M.relicClass(id, opts.threats)
    if cl.aff == "behind" and opts.egg ~= false and not (opts.threats and opts.threats.boss) then
      while count[id] > 0 do
        local low = nil
        for _, m in ipairs(ms) do
          if m.level < top and wearsItem(m.ch, id) and m.want[4] ~= id and m.want[5] ~= id then
            low = (low == nil or m.level < low) and m.level or low
          end
        end
        if low == nil then break end
        local best = nil
        for _, m in ipairs(ms) do
          if m.level == low and wearsItem(m.ch, id) and m.want[4] ~= id and m.want[5] ~= id then
            for _, s in ipairs(m.free) do
              local w, key = m.want[s], nil
              if w == nil then key = -1
              elseif w ~= id and M.eggMayDisplace(M.relicClass(w, opts.threats)) and not critical(m, s) then
                key = M.relicClass(w, opts.threats).rank
              end
              if key ~= nil then
                local c = { m = m, s = s, key = key, wears = wearing(m, id) }
                if best == nil or c.key < best.key
                   or (c.key == best.key and c.wears and not best.wears)
                   or (c.key == best.key and c.wears == best.wears and m.order < best.m.order) then
                  best = c
                end
              end
            end
          end
        end
        if best == nil then
          lines[#lines + 1] = string.format("the Exp. Egg stays off: every slot of the members behind on levels "
            .. "(L%d, the party's highest L%d) holds a threat-critical relic", low, top)
          break
        end
        local m, w = best.m, best.m.want[best.s]
        if w ~= nil then
          m.want[best.s] = nil
          count[w] = count[w] + 1
        end
        take(m, id, w == nil
          and string.format("the Exp. Egg to the member furthest behind on levels (L%d, the party's highest "
            .. "L%d), a free slot", m.level, top)
          or string.format("the Exp. Egg to the member furthest behind on levels (L%d, the party's highest "
            .. "L%d), in place of %s, the lowest-ranked relic there that no threat needs (rank %d)",
            m.level, top, relicName(w), best.key))
      end
    end
  end
  -- 4. a slot nothing above took: what it holds, while nobody took that,
  -- else the leftover the member can wear with the most threatened cover
  for _, m in ipairs(ms) do
    for _, s in ipairs(m.free) do
      if not m.want[s] then
        -- arming for a boss, the Egg keeps a slot only when nothing else
        -- the member can wear is left (3b)
        local boss = opts.threats and opts.threats.boss
        local function egg(x) return x ~= 0xFF and M.relicClass(x, opts.threats) ~= nil
          and M.relicClass(x, opts.threats).aff == "behind" end
        local id = m.cur[s]
        -- a second Ribbon on a member already planned with one guards nothing more: it is left for step 4b to
        -- give a member without one (#486 review: the dream leg's "relics for Doma" put TERRA in two)
        local function second(x) return x == RIBBON_ID and m.want[s == 4 and 5 or 4] == RIBBON_ID end
        if id == 0xFF or (count[id] or 0) < 1 or (boss and egg(id)) or second(id) then
          local held = id ~= 0xFF and (count[id] or 0) >= 1 and not second(id) and id or nil
          id = nil
          for _, x in ipairs(order) do
            if count[x] > 0 and wearsItem(m.ch, x) and not (boss and egg(x)) and not second(x)
               and (id == nil or M.relicFillBetter(x, id, opts.threats)) then
              id = x
            end
          end
          id = id or held
        end
        if id then
          -- read by field_relicplan: a slot step 4 filled was open before it
          -- (keyed by slot, review of bcf5240f: a relic id can sit in both)
          m.filler = m.filler or {}
          m.filler[take(m, id, "a slot nothing above took: kept filled")] = true
        elseif m.cur[s] ~= 0xFF then
          -- what it held went to another member above and nothing is left
          -- that it can wear: the slot comes empty.  Leaving it as it is
          -- planned one relic on two members (wor_gogo on #475's chain:
          -- STRAGO kept the Star Pendant under his Ribbon while it also
          -- went to GOGO's empty slot, and the Relic menu, which equips
          -- only from the bag, had nothing to give him: "GOGO wants Star
          -- Pendant $B1 in slot 4 (not in the bag; held by (empty) $FF)",
          -- build/attempts/wt/v037-menu-race-3/wor_gogo.log)
          m.want[s] = 0xFF
          lines[#lines + 1] = string.format("%s's slot %d comes empty: %s went to another member above and nothing "
            .. "left in the pool is one %s can wear", m.name, s, relicName(m.cur[s]), m.name)
        end
      end
    end
  end
  -- 4b. a Ribbon the plan leaves in the bag goes on after all (guidelines: a Ribbon goes on the moment it's in
  -- the bag; #486 review: after the dream a Genji Glove took CYAN's Ribbon's slot and the Hyper Wrist his other,
  -- and the Ribbon sat in the bag through Doma: "Genji Glove $D1 goes to CYAN's slot 4 (over Ribbon $CA)",
  -- "Hyper Wrist $D2 goes to CYAN's slot 5"): on a member planned without one who can wear it, in place of the
  -- lowest-ranked relic planned in a slot the plan does not keep, never a two-weapon relic, a ward or the Exp.
  -- Egg (aff "behind", as M.eggMayDisplace: step 3b placed it on the member furthest behind; #495); among
  -- equals the member with the most spells learned (step 2's order).  Only the Ribbons after the first: the
  -- first is step 2's to place or leave (a fight whose threats no guard covers leaves its slot to the ward the
  -- fight calls for: field_relicplan's Dullahan case).  Arming for a boss too (#495: the exclusion had no play
  -- reason): the wards the boss kit puts on stay, as everywhere, and a Ribbon left in the bag goes over a
  -- lower-ranked relic (gen_wor_tritoch's Ice Dragon: TERRA's Ribbon gives way to the Barrier Ring and goes on
  -- MOG).  A plan that already wears them all is unchanged.  (opts.spareRibbon = false skips the step: the
  -- baseline field_relicspare reads 4b's promises against, #499)
  local ribbonsOn = 0
  for _, m in ipairs(ms) do
    for s = 4, 5 do if m.want[s] == RIBBON_ID then ribbonsOn = ribbonsOn + 1 end end
  end
  while opts.spareRibbon ~= false and ribbonsOn > 0 and (count[RIBBON_ID] or 0) > 0 do
    local best = nil
    for _, m in ipairs(ms) do
      if m.want[4] ~= RIBBON_ID and m.want[5] ~= RIBBON_ID and wearsItem(m.ch, RIBBON_ID) then
        for _, s in ipairs(m.free) do
          local w, key = m.want[s], nil
          if w == nil or w == 0xFF then key = -1
          else
            local cl = M.relicClass(w, opts.threats)
            if M.ribbonMayDisplace(cl) then key = cl.rank end
          end
          if key ~= nil and (best == nil or key < best.key or (key == best.key and m.spells > best.m.spells)) then
            best = { m = m, s = s, key = key }
          end
        end
      end
    end
    if best == nil then break end
    local m, w = best.m, best.m.want[best.s]
    m.want[best.s] = RIBBON_ID
    count[RIBBON_ID] = count[RIBBON_ID] - 1
    if w ~= nil and w ~= 0xFF then count[w] = (count[w] or 0) + 1 end
    if m.filler then m.filler[best.s] = nil end
    ribbonsOn = ribbonsOn + 1
    lines[#lines + 1] = string.format("%s goes to %s's slot %d (over %s, planned %s): a Ribbon the plan left in the "
      .. "bag goes on a member planned without one (step 4b)", relicName(RIBBON_ID), m.name, best.s,
      relicName(m.cur[best.s]), w and relicName(w) or "nothing")
  end
  -- The two relic slots are alike, so a relic the plan keeps on its wearer
  -- stays in the slot it sits in: a plan that moved the Egg from SETZER's
  -- slot 5 to slot 4 (the Star Pendant taking 5) asked the Relic menu for
  -- a relic not in the bag, and dressRelics refused it ("relics after
  -- Dullahan: a member's new relics are all in the bag (no swap
  -- deadlock)", the policy genlab's k0_s0).  Swapping the two planned
  -- slots back changes nothing a fight sees.
  for _, m in ipairs(ms) do
    for _, s in ipairs({ 4, 5 }) do
      local o = s == 4 and 5 or 4
      if m.want[s] ~= nil and m.want[s] ~= 0xFF and m.want[s] == m.cur[o] and m.want[o] ~= m.cur[o] then
        m.want[s], m.want[o] = m.want[o], m.want[s]
        if m.filler then m.filler[s], m.filler[o] = m.filler[o], m.filler[s] end
        lines[#lines + 1] = string.format("%s: %s stays in slot %d, where it sits (the two slots swapped in the plan)",
          m.name, relicName(m.cur[o]), o)
      end
    end
  end
  -- The plan wears no relic the party does not own: each relic is planned
  -- on no more slots than the bag holds plus the slots wearing it now (a
  -- relic the plan moves reaches the bag when its wearer's slot changes).
  local supply, demand = {}, {}
  for s = 0, 255 do
    local id, q = M.readByte(0x1869 + s), M.readByte(0x1969 + s)
    if id ~= 0xFF and q > 0 then supply[id] = (supply[id] or 0) + q end
  end
  for _, m in ipairs(ms) do
    for s = 4, 5 do
      if m.real[s] ~= 0xFF then supply[m.real[s]] = (supply[m.real[s]] or 0) + 1 end
      local w = m.want[s] or m.cur[s]
      if w ~= 0xFF then demand[w] = (demand[w] or 0) + 1 end
    end
  end
  if not opts.quiet then for _, l in ipairs(lines) do M.log(string.format("[%s] %s", tag, l)) end end
  lines = {}
  for id, n in pairs(demand) do
    M.assertEq(n <= (supply[id] or 0), true, string.format("%s: the plan puts %s on %d slot(s) and the party owns %d "
      .. "(the bag and the slots wearing it)", tag, relicName(id), n, supply[id] or 0))
  end
  local plan = {}
  for _, m in ipairs(ms) do
    local changes = {}
    for s = 4, 5 do
      if m.want[s] and m.want[s] ~= m.cur[s] then changes[#changes + 1] = { s, m.want[s] } end
    end
    lines[#lines + 1] = string.format("%s: slot 4 %s, slot 5 %s (%d change%s)", m.name,
      relicName(m.want[4] or m.cur[4]), relicName(m.want[5] or m.cur[5]), #changes, #changes == 1 and "" or "s")
    plan[#plan + 1] = { ch = m.ch, name = m.name, want = m.want, cur = m.cur, real = m.real, changes = changes,
      handCome = m.handCome, filler = m.filler or {} }
  end
  if not opts.quiet then for _, l in ipairs(lines) do M.log(string.format("[%s] %s", tag, l)) end end
  return plan
end

-- M.unequipRelics(charId, slots, opts): take the relics out of the named
-- slots (4 and/or 5) of one active-party member into the bag, through the
-- Relic menu's Remove option (menu/equip.asm: relic options $59, column 1
-- Remove, slot select $5c: A on a slot puts the relic back in the bag
-- through IncItemQty and empties the slot).  A slot already empty is
-- skipped; every named slot is asserted empty after.  One menu session.
-- Reads and presses only.
function M.unequipRelics(charId, slots, opts)
  opts = opts or {}
  local tag = opts.tag or string.format("unequip char %d", charId)
  local base = 0x1600 + 37 * charId
  local ZM, CUR, SLOTCUR = 0x26, 0x4b, 0x4b
  local ST_MAIN, ST_CHAR, ST_OPT, ST_SLOT = 0x05, 0x06, 0x59, 0x5c
  local MAINROW = 3
  local pos
  -- $26 is the menu's state only while the menu module runs (M.menuRunning); in
  -- the field it is a countdown that passes through 05 (#446)
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function slotByte(slot) return M.readByte(base + 0x1F + slot) end
  local function anyToDo()
    for _, slot in ipairs(slots) do if slotByte(slot) ~= 0xFF then return true end end
    return false
  end
  local steps = {
    M.waitUntil(function() return menuHome() and st() ~= ST_MAIN end, 600,
      tag .. ": field settled before the menu", 5),
    M.waitFrames(20),
    M.driveUntil(function() return st() == ST_MAIN end, 1200,
      { M.pressButtons({ "x" }, 4), M.waitFrames(30) }, tag .. ": main menu"),
    M.waitFrames(20),
    M.driveUntil(function() return st() == ST_MAIN and M.readByte(CUR) == MAINROW end, 900,
      { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": cursor on the Relic row"),
    M.confirmA(tag .. ": character select",
      function() return st() == ST_MAIN and M.readByte(CUR) == MAINROW end,
      function() return st() == ST_CHAR end),
    M.waitFrames(10),
    M.driveUntil(function() return st() == ST_CHAR and M.readByte(CUR) == pos end, 600,
      { M.pressButtons({ "down" }, 2), M.waitFrames(10) }, tag .. ": character cursor"),
    M.confirmA(tag .. ": relic options",
      function() return st() == ST_CHAR and M.readByte(CUR) == pos end,
      function() return st() == ST_OPT end),
    M.waitFrames(10),
    M.driveUntil(function() return st() == ST_OPT and M.readByte(CUR) == 1 end, 600,
      { M.pressButtons({ "right" }, 2), M.waitFrames(10) }, tag .. ": cursor on the Remove option"),
    M.confirmA(tag .. ": remove slot select",
      function() return st() == ST_OPT and M.readByte(CUR) == 1 end,
      function() return st() == ST_SLOT end),
    M.waitFrames(10),
  }
  for _, slot in ipairs(slots) do
    local row = slot - 4
    local held
    local itag = string.format("%s slot %d", tag, slot)
    steps[#steps + 1] = M.cond(function()
      held = slotByte(slot)
      return held ~= 0xFF
    end, {
      M.driveUntil(function() return st() == ST_SLOT and M.readByte(SLOTCUR) == row end, 600,
        { M.pressButtons({ row == 1 and "down" or "up" }, 2), M.waitFrames(10) }, itag .. ": slot cursor"),
      M.confirmA(itag .. ": removed",
        function() return st() == ST_SLOT and M.readByte(SLOTCUR) == row end,
        function() return slotByte(slot) == 0xFF end),
      M.call(function()
        M.log(string.format("[%s] slot %d: $%02X back in the bag (now %d)", tag, slot, held, M.invCountOf(held)))
      end),
    }, {})
  end
  steps[#steps + 1] = M.driveUntil(menuBack(), 1200,
    { M.pressButtons({ "b" }, 3), M.waitFrames(20) }, tag .. ": back out")
  steps[#steps + 1] = M.waitFrames(20)
  return M.seqStep({
    M.call(function()
      local partyByte = M.readByte(0x1850 + charId)
      M.assertEq(partyByte & 0x07, M.readByte(0x1A6D) & 0x07, tag .. ": character is in the active party")
      pos = (partyByte >> 3) & 0x03
      M.log(string.format("[%s] char=%d row=%d relics before=%02X %02X", tag, charId, pos, slotByte(4), slotByte(5)))
    end),
    M.cond(anyToDo, steps, { M.logStep(function() return "[" .. tag .. "] nothing to remove" end) }),
    M.call(function()
      for _, slot in ipairs(slots) do
        M.assertEq(slotByte(slot), 0xFF, string.format("%s: slot %d is empty", tag, slot))
      end
    end),
  })
end

-- M.dressRelics(members, opts): M.relicPlan at the moment it is reached,
-- then each member's changes through the Relic menu (M.equipKit), a member
-- whose new relics are all in the bag first (a relic moving from one member
-- to another reaches the bag when its first wearer takes his new one), and
-- every planned slot asserted after.
-- The member dressRelics dresses next: the first in `queue` whose new
-- relics are all in the bag, counted (have(id) -> how many the bag holds) --
-- a member taking two of one relic (two Hyper Wrists to CYAN, one still on
-- TERRA) waits until both are there (#350's line, wor_cyan: "CYAN's relic
-- slot 5 holds Hyper Wrist $D2: got 255").  nil when nobody can go.  A
-- function of its own so field_relicqueue can drive it on a stub queue.
function M.relicDressPick(queue, have)
  for i, p in ipairs(queue) do
    local ok, need = true, {}
    for _, c in ipairs(p.changes) do
      if c[2] ~= 0xFF then need[c[2]] = (need[c[2]] or 0) + 1 end
    end
    for id, n in pairs(need) do if have(id) < n then ok = false end end
    if ok then return i end
  end
  return nil
end
function M.dressRelics(members, opts)
  opts = opts or {}
  local tag = opts.tag or "relics"
  local plan, queue, cur, restore = nil, nil, nil, nil
  local removals = 0
  -- a member's changes through the Relic menu, and the gear the menu's
  -- Optimum re-equip moved put back after (a swap's stand-in too)
  local function relicStep(p, changes, label, remove)
          -- The Relic menu re-equips by Optimum on the way out whenever the
          -- relics changed and the old or new pair holds a Genji Glove,
          -- Gauntlet or Merit Award, one that stays put included
          -- (CheckReequipRelics, menu/equip.asm; measured: CELES's
          -- ThunderBlade became the Blizzard when her Jewel Ring gave way
          -- to the Ribbon beside her Genji Glove).  So the gear is noted
          -- here and put back after.
          local before = {}
          for s = 0, 3 do before[s] = charByte(p.ch, 0x1F + s) end
          return M.seqStep({
            remove and M.unequipRelics(p.ch, remove, { tag = label }) or M.equipKit(p.ch, changes, { tag = label }),
            {
              tick = function()
                if restore == nil and p.handCome then
                  M.log(string.format("[%s] %s: a two-weapon relic came on; the Relic menu's Optimum re-equip "
                    .. "stands (gear now %02X %02X %02X %02X)", tag, p.name, charByte(p.ch, 0x1F), charByte(p.ch, 0x20),
                    charByte(p.ch, 0x21), charByte(p.ch, 0x22)))
                  return "done"
                end
                if restore == nil then
                  local back = {}
                  for s = 0, 3 do
                    -- (only what he may hold with the relics he has on now: a
                    -- Merit Award that came off took its gear with it)
                    if charByte(p.ch, 0x1F + s) ~= before[s] and before[s] ~= 0xFF
                        and M.canEquipNow(p.ch, before[s]) then
                      M.log(string.format("[%s] %s: the Relic menu's re-equip moved slot %d $%02X -> $%02X; "
                        .. "putting it back", tag, p.name, s, before[s], charByte(p.ch, 0x1F + s)))
                      back[#back + 1] = { s, before[s] }
                    end
                  end
                  -- A re-equip that swapped the hands leaves each piece in
                  -- the other hand, not the bag, where the Equip list never
                  -- offers it (#434's qualification, wor_terra: CELES's
                  -- Morning Star and Enhancer traded hands, and "nothing to
                  -- do" put neither back).  Then empty the four slots
                  -- first and put all four back from the bag.
                  local swapped = false
                  for _, b in ipairs(back) do
                    if M.invCountOf(b[2]) < 1 then swapped = true end
                  end
                  if swapped then
                    local all = {}
                    for s = 0, 3 do if before[s] ~= 0xFF then all[#all + 1] = { s, before[s] } end end
                    M.log(string.format("[%s] %s: a piece to put back is in another slot, not the bag; "
                      .. "emptying the four slots and putting all back", tag, p.name))
                    restore = M.seqStep({
                      M.emptyEquip(p.ch, { tag = string.format("%s: %s emptied", tag, p.name) }),
                      M.equipKit(p.ch, all, { tag = string.format("%s: %s's gear back", tag, p.name) }),
                    })
                  else
                    restore = #back > 0 and M.equipKit(p.ch, back,
                      { tag = string.format("%s: %s's gear back", tag, p.name) }) or M.call(function() end)
                  end
                end
                local r = restore:tick()
                if r == "frame" then return "frame" end
                restore = nil
                for s = 0, 3 do
                  M.assertEq(charByte(p.ch, 0x1F + s), before[s], string.format(
                    "%s: %s's gear slot %d holds $%02X as before the relics", tag, p.name, s, before[s]))
                end
                return "done"
              end,
              reset = function() restore = nil end,
            },
          })
  end
  return {
    tick = function()
      if plan == nil then
        -- a KO'd, petrified or zombied member is left out: the Relic menu
        -- refuses the A on him (gen_wor_locke, a zombied STRAGO: '4 A presses
        -- on the target were not taken', build/attempts/wt/v032-splitparty/
        -- lab/swl2_k4_s7); a caller cares first so this is rare
        local fit = {}
        for _, m in ipairs(members) do
          if M.charHp(m[1]) > 0 and (M.charStatus1(m[1]) & 0xC2) == 0 then
            fit[#fit + 1] = m
          else
            M.log(string.format("[%s] %s is down (HP %d, status1 $%02X): the Relic menu will not take him; "
              .. "left out of the plan", tag, m[2] or tostring(m[1]), M.charHp(m[1]), M.charStatus1(m[1])))
          end
        end
        plan = M.relicPlan(fit, opts)
        queue = {}
        for _, p in ipairs(plan) do if #p.changes > 0 then queue[#queue + 1] = p end end
      end
      while true do
        if cur == nil then
          if #queue == 0 then
            for _, p in ipairs(plan) do
              for s = 4, 5 do
                if p.want[s] then
                  M.assertEq(charByte(p.ch, 0x1F + s), p.want[s], string.format(
                    "%s: %s's relic slot %d holds %s", tag, p.name, s, relicName(p.want[s])))
                end
              end
              M.log(string.format("[%s] %s wears %s, %s", tag, p.name, relicName(charByte(p.ch, 0x23)),
                relicName(charByte(p.ch, 0x24))))
            end
            return "done"
          end
          -- a change to $FF (a slot the plan empties) needs nothing from
          -- the bag: the Relic menu's Remove
          local function lacks(c) return c[2] ~= 0xFF and M.invCountOf(c[2]) < 1 end
          local pick = M.relicDressPick(queue, M.invCountOf)
          if pick == nil then
            -- A swap: each member wants a relic the other wears (main's
            -- wor_relm at the gear policy's levels: CYAN's Peace Ring is
            -- CELES's, CELES's Hyper Wrist is CYAN's, and "relics for
            -- Chadarnook: a member's new relics are all in the bag (no swap
            -- deadlock)").  The Relic menu has no Empty for one slot, so a
            -- spare relic from the bag stands in a wanted relic's slot for a
            -- moment: the relic it held reaches the bag, the other member
            -- takes it, and the queue moves.
            local ip = M.sym("ItemProp") & 0x3FFFFF
            for _, q in ipairs(queue) do
              for _, c in ipairs(q.changes) do
                if pick == nil and lacks(c) then
                  local held = charByte(q.ch, 0x1F + c[1])
                  local wanted = false
                  for _, o in ipairs(queue) do
                    for _, oc in ipairs(o.changes) do if o ~= q and held ~= 0xFF and oc[2] == held then wanted = true end end
                  end
                  if wanted then
                    local mask = 1 << M.charActor(q.ch)
                    for slot = 0, 255 do
                      local id, n = M.readByte(0x1869 + slot), M.readByte(0x1969 + slot)
                      -- (never a relic a member in the queue wants: the two
                      -- would trade places for ever)
                      local wantedSpare = false
                      for _, o in ipairs(queue) do
                        for _, oc in ipairs(o.changes) do if oc[2] == id then wantedSpare = true end end
                      end
                      if id ~= 0xFF and n > 0 and id ~= held and not wantedSpare and (M.readRomByte(ip + id * 30) & 7) == 5
                         and ((M.readRomByte(ip + id * 30 + 1) | (M.readRomByte(ip + id * 30 + 2) << 8)) & mask) ~= 0 then
                        M.log(string.format("[%s] %s: %s stands in slot %d so %s reaches the bag for another member "
                          .. "(a swap)", tag, q.name, relicName(id), c[1], relicName(held)))
                        local qq, slotN, spare = q, c[1], id
                        cur = M.seqStep({
                          relicStep({ ch = q.ch, name = q.name }, { { slotN, spare } }, string.format("%s: %s (a swap)", tag, q.name)),
                          M.waitFrames(40),
                          M.call(function() qq.cur[slotN] = spare end),
                        })
                        pick = -1
                        break
                      end
                    end
                  end
                end
              end
            end
            if pick == -1 then goto ticked end
          end
          if pick == nil then
            -- no spare relic stands in.  A cycle: each member waiting wants a relic another waiting
            -- member wears (wor_relm on the v031-robust chain: CYAN for
            -- CELES's Peace Ring, CELES for CYAN's Hyper Wrist), and the
            -- Relic menu equips only from the bag.  The unwind (#439): a
            -- member who wears a relic another waiting member wants takes
            -- it off into the bag (the Relic menu's Remove), which frees
            -- that member's change; his relic then reaches the bag when the
            -- other takes his new one, and the queue moves.  Any slot the
            -- plan changes counts, not only one whose new relic he lacks
            -- (#505, wor_tritoch at 61e1e189: MOG waited on UMARO's Ribbon
            -- for slot 4 while his slot 5, planned an Amulet from the bag,
            -- held the Hyper Wrist UMARO waited on; "UMARO wants Hyper Wrist
            -- $D2 in slot 5 ...; MOG wants Ribbon $CA in slot 4 ...").
            -- Nothing is left on a member the plan did not put there: a plan
            -- that cannot be met this way (a wanted relic neither in the bag
            -- nor worn by a waiting member) fails here, loudly.
            -- (the lacking slots first, as before; any changed slot only when
            -- none of those unwinds)
            for pass = 1, 2 do
            for _, q in ipairs(queue) do
              if pick == nil then
                local rm = {}
                for _, c in ipairs(q.changes) do
                  if (pass == 1 and lacks(c)) or (pass == 2 and c[2] ~= charByte(q.ch, 0x1F + c[1])) then
                    local held = charByte(q.ch, 0x1F + c[1])
                    for _, o in ipairs(queue) do
                      for _, oc in ipairs(o.changes) do
                        if o ~= q and held ~= 0xFF and oc[2] == held then rm[#rm + 1] = c[1]; break end
                      end
                      if #rm > 0 and rm[#rm] == c[1] then break end
                    end
                  end
                end
                if #rm > 0 then
                  removals = removals + #rm
                  if removals > 8 then
                    error(string.format("%s: relics taken off %d times; the swap does not unwind "
                      .. "(no swap deadlock)", tag, removals), 0)
                  end
                  local names = {}
                  for _, slotN in ipairs(rm) do names[#names + 1] = relicName(charByte(q.ch, 0x1F + slotN)) end
                  M.log(string.format("[%s] %s: takes off %s (slot%s %s) into the bag so the member who wants %s can "
                    .. "put it on (a swap with no spare relic in the bag)", tag, q.name, table.concat(names, ", "),
                    #rm == 1 and "" or "s", table.concat(rm, ", "), #rm == 1 and "it" or "them"))
                  local qq, slotsN = q, rm
                  cur = M.seqStep({
                    relicStep({ ch = q.ch, name = q.name }, {}, string.format("%s: %s (a swap, unwound)", tag, q.name), slotsN),
                    M.waitFrames(40),
                    M.call(function() for _, sl in ipairs(slotsN) do qq.cur[sl] = 0xFF end end),
                  })
                  pick = -1
                end
              end
            end
            end
            if pick == -1 then goto ticked end
            local lacking = {}
            for _, q in ipairs(queue) do
              for _, c in ipairs(q.changes) do
                if lacks(c) then
                  lacking[#lacking + 1] = string.format("%s wants %s in slot %d (not in the bag; held by %s)", q.name,
                    relicName(c[2]), c[1], relicName(charByte(q.ch, 0x1F + c[1])))
                end
              end
            end
            M.assertEq(false, true, string.format("%s: a member's new relics are all in the bag (no swap deadlock): %s",
              tag, table.concat(lacking, "; ")))
          end
          local p = table.remove(queue, pick)
          local put, empty = {}, {}
          for _, c in ipairs(p.changes) do
            if c[2] == 0xFF then empty[#empty + 1] = c[1] else put[#put + 1] = c end
          end
          if #empty == 0 then
            cur = relicStep(p, put, string.format("%s: %s", tag, p.name))
          else
            -- the slots the plan empties first (Remove), then the rest
            local steps = { relicStep(p, {}, string.format("%s: %s (emptied)", tag, p.name), empty) }
            if #put > 0 then
              steps[#steps + 1] = M.waitFrames(40)
              steps[#steps + 1] = relicStep(p, put, string.format("%s: %s", tag, p.name))
            end
            cur = M.seqStep(steps)
          end
        end
        ::ticked::
        local r = cur:tick()
        if r == "frame" then return "frame" end
        cur = nil
        ::continue::
      end
    end,
    reset = function() plan, queue, cur, restore, removals = nil, nil, nil, nil, 0 end,
  }
end

-- M.guardOn(ch, name, s1, s2, opts): a kit suite's setup.  The member whose
-- turns the suite plays wears the party's widest guard (relicPlan's step 2
-- with opts.guardTo = ch; the others' relics planned by the same rule
-- against opts.threats, default the statuses s1/s2), through the Relic menu
-- (M.dressRelics), and the precondition is asserted after: his two relic
-- slots block every STATUS1 bit of s1 and STATUS2 bit of s2 (ItemProp +6,
-- +7).  A person testing one character's commands in a room whose bodies
-- inflict those statuses gives that character the Ribbon first, so a turn
-- the status would take stays his.
local CHAR_NAMES = { "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR", "SABIN", "CELES", "STRAGO", "RELM", "SETZER",
  "MOG", "GAU", "GOGO", "UMARO" }
function M.guardOn(ch, name, s1, s2, opts)
  opts = opts or {}
  local tag = opts.tag or ("the guard on " .. name)
  local members = {}
  for c = 0, 13 do members[#members + 1] = { c, CHAR_NAMES[c + 1] } end
  return M.seqStep({
    M.dressRelics(members, { guardTo = ch, threats = opts.threats or { s1 = s1, s2 = s2 }, tag = tag }),
    M.call(function()
      local b1, b2, worn = 0, 0, {}
      for s = 4, 5 do
        local id = charByte(ch, 0x1F + s)
        worn[#worn + 1] = relicName(id)
        if id ~= 0xFF then b1, b2 = b1 | itemProp(id, 6), b2 | itemProp(id, 7) end
      end
      M.log(string.format("[%s] %s wears %s: STATUS1 blocked $%02X, STATUS2 $%02X (wanted $%02X, $%02X)", tag, name,
        table.concat(worn, ", "), b1, b2, s1, s2))
      M.assertEq((b1 & s1) == s1 and (b2 & s2) == s2, true, string.format("%s: %s's relics block STATUS1 $%02X and "
        .. "STATUS2 $%02X (he wears %s; a guard that covers them must be in the party's bag or on a member)", tag,
        name, s1, s2, table.concat(worn, ", ")))
    end),
  })
end

-- M.relicKit(ch, name, kit, opts): a route's fixed relics through the
-- relic rule.  kit = { [4] = id, [5] = id } (either may be left out: that
-- slot is planned from what is worn).  When the step is reached,
-- M.relicPlan runs for this member as if the kit were on (opts.assume), so
-- a relic in the bag the rule ranks above a kit choice takes its slot --
-- the widest guard (a Ribbon) before any other guard or acting relic, a
-- two-weapon relic never displaced -- and a kit choice nothing outranks
-- stays (step 4).  A two-weapon relic in the bag is not put on (step 1 is
-- skipped): it arms the second hand through the Relic menu's Optimum, a
-- gear decision the kit's caller makes with its gear (measured: the
-- Genji Glove on CELES in the FC escape kit had Optimum hand her a blade
-- the next fight's formation absorbs, and the absorb guard stopped the
-- run; build/attempts/wt/walker-after-menu/ribbon/).  The pair the plan wants goes on through the Relic menu
-- (M.equipKit), one session.  Guidelines: "Ribbons ... go on the moment
-- it's in the bag"; a person changing relics at this menu reads the bag.
-- opts.threats as M.relicPlan's; without them, the statuses the kit's own
-- guards cover (the route chose them for those), or every status when the
-- kit holds no guard -- and then only a guard may take a kit slot, never
-- an acting relic (the kit names no threat).  opts.tag.
function M.relicKit(ch, name, kit, opts)
  opts = opts or {}
  local tag = opts.tag or (name .. " relics")
  local step
  return {
    tick = function()
      if step == nil then
        local threats = opts.threats
        if threats == nil then
          local s1, s2 = 0, 0
          for s = 4, 5 do
            local cl = kit[s] and M.relicClass(kit[s]) or nil
            if cl and cl.aff == "guard" then s1, s2 = s1 | itemProp(kit[s], 6), s2 | itemProp(kit[s], 7) end
          end
          if s1 | s2 ~= 0 then threats = { s1 = s1, s2 = s2 } end
        end
        M.log(string.format("[%s] the relic rule over the kit (%s), threats %s", tag,
          (function()
            local t = {}
            for s = 4, 5 do if kit[s] then t[#t + 1] = string.format("slot %d %s", s, relicName(kit[s])) end end
            return table.concat(t, ", ")
          end)(), threats and string.format("STATUS1 $%02X STATUS2 $%02X", threats.s1 or 0, threats.s2 or 0) or "every status"))
        local plan = M.relicPlan({ { ch, name } }, { threats = threats, tag = tag,
          assume = { [ch] = kit }, spareHands = false })
        local p = plan[1]
        M.assertEq(p ~= nil, true, tag .. ": the member is in the active party")
        -- a kit that names no threats (none given, no guard in it) chose
        -- its relics for what they do, not for a status: the rule may put
        -- a guard (the widest first, a Ribbon) in a kit slot, never an
        -- acting relic.  Without a Ribbon in the bag the rule would put a
        -- Black Belt over wor_island's Czarina Ring, the route's chosen
        -- insurance for a solo ("slot 5: Black Belt $D5 in place of the
        -- kit's Czarina Ring $C1 (the relic rule)", chain_wor_island,
        -- build/attempts/wt/walker-after-menu/round4/chain_e67a14f6/).
        if threats == nil then
          for s = 4, 5 do
            local id = p.want[s]
            if kit[s] and id and id ~= kit[s] then
              local cl = id ~= 0xFF and M.relicClass(id) or nil
              if not (cl and cl.aff == "guard") then
                M.log(string.format("[%s] slot %d: %s stays -- the kit names no threat, so only a guard takes its "
                  .. "slot, not the rule's %s", tag, s, relicName(kit[s]), relicName(id)))
                p.want[s] = kit[s]
              end
            end
          end
        end
        -- the kit's guards were chosen for the threatened statuses they
        -- cover; the plan keeps that cover.  The rule ranks acting relics
        -- above guards because a Ribbon is assumed on (relicPlan's note);
        -- without one in the bag a Black Belt would take the slot of the
        -- only guard against the threat (measured: chain_wor_tzen_door,
        -- "slot 5: Black Belt $D5 in place of the kit's Jewel Ring $B5",
        -- then "relics protect STATUS1 $00" and the Petrify assert,
        -- build/attempts/wt/walker-after-menu/round4/).  A kit slot whose
        -- planned relic loses a threatened status the kit covered keeps the
        -- kit's relic; a Ribbon covers them, so it still goes on.
        local t1, t2 = threats and threats.s1 or 0xFF, threats and threats.s2 or 0xFF
        local function cover(ids)
          local c1, c2 = 0, 0
          for _, id in pairs(ids) do
            if id ~= 0xFF then c1, c2 = c1 | itemProp(id, 6), c2 | itemProp(id, 7) end
          end
          return c1 & t1, c2 & t2
        end
        local k1, k2 = cover({ kit[4] or 0xFF, kit[5] or 0xFF })
        for s = 4, 5 do
          local w = { p.want[4] or p.cur[4], p.want[5] or p.cur[5] }
          local w1, w2 = cover(w)
          local m1, m2 = k1 & ~w1, k2 & ~w2
          if kit[s] and w[s - 3] ~= kit[s] and (itemProp(kit[s], 6) & m1 | itemProp(kit[s], 7) & m2) ~= 0 then
            M.log(string.format("[%s] slot %d: %s stays -- %s in its place would leave STATUS1 $%02X STATUS2 $%02X "
              .. "of the threat uncovered", tag, s, relicName(kit[s]), relicName(w[s - 3]), m1, m2))
            p.want[s] = kit[s]
          end
        end
        -- a slot the kit leaves to the rule: while a threatened status is
        -- still uncovered, the guard covering most of it (then the most of
        -- every status), from the bag or worn now, takes that slot in place
        -- of the rule's pick -- never over a two-weapon relic (measured:
        -- chain_wor_sabin's house kit { [4] = Back Guard }, threats
        -- Petrify: "Black Belt $D5 goes to CELES's slot 5 (over Jewel Ring
        -- $B5)", then "a relic CELES wears guards Petrify" failed,
        -- build/attempts/wt/walker-after-menu/round4/)
        do
          local w = { p.want[4] or p.cur[4], p.want[5] or p.cur[5] }
          local w1, w2 = cover(w)
          local m1 = threats and ((threats.s1 or 0) & ~w1) or 0
          local m2 = threats and ((threats.s2 or 0) & ~w2) or 0
          if m1 | m2 ~= 0 then
            local avail, ids = {}, {}
            for i = 0, 255 do
              if M.readByte(0x1869 + i) ~= 0xFF and M.readByte(0x1969 + i) > 0 then avail[M.readByte(0x1869 + i)] = true end
            end
            for s = 4, 5 do if p.real[s] ~= 0xFF then avail[p.real[s]] = true end end
            for id in pairs(avail) do ids[#ids + 1] = id end
            table.sort(ids)
            local best, bc, ball = nil, 0, 0
            for _, id in ipairs(ids) do
              local cl = M.relicClass(id)
              if cl and cl.aff == "guard" and wearsItem(ch, id) then
                local c = popcount(itemProp(id, 6) & m1) + popcount(itemProp(id, 7) & m2)
                if c > bc or (c == bc and c > 0 and cl.cover > ball) then best, bc, ball = id, c, cl.cover end
              end
            end
            for s = 4, 5 do
              local cl = M.relicClass(w[s - 3])
              if best and not kit[s] and w[s - 3] ~= best and not (cl and cl.hands) then
                M.log(string.format("[%s] slot %d: %s in place of the rule's %s -- STATUS1 $%02X STATUS2 $%02X of the "
                  .. "threat uncovered, and it covers %d of them", tag, s, relicName(best), relicName(w[s - 3]), m1, m2, bc))
                p.want[s] = best
                break
              end
            end
          end
        end
        local items, wants = {}, {}
        for s = 4, 5 do
          local id = p.want[s] or p.cur[s]
          wants[#wants + 1] = relicName(id)
          if id ~= 0xFF and id ~= p.real[s] then items[#items + 1] = { s, id } end
          if kit[s] and id ~= kit[s] then
            M.log(string.format("[%s] slot %d: %s in place of the kit's %s (the relic rule)", tag, s,
              relicName(id), relicName(kit[s])))
          end
        end
        M.log(string.format("[%s] %s wears %s", tag, name, table.concat(wants, ", ")))
        step = #items > 0 and M.equipKit(ch, items, { tag = tag }) or M.call(function() end)
      end
      return step:tick()
    end,
    reset = function() step = nil end,
  }
end

-- M.emptyEquip: strip one character of the active party through Equip ->
-- Empty, then B out to the field.  Empty is EquipRemoveAll
-- (menu/equip.asm): the weapon, shield, helmet and armor slots go to the
-- bag through IncItemQty, which skips a slot that is already empty;
-- relics are the other menu and stay.  Written for the Moogle defense
-- (#143), where MOG leaves the party with whatever he still wears.  The
-- character's list row is read from $1850 at run time and the row under
-- the cursor is checked against the list's own $69+row before the
-- options open; after the press the four slot bytes are asserted empty,
-- then opts.check (if given) runs, for a caller asserting what the bag
-- gained, before the menu closes.  Reads and presses only.
function M.emptyEquip(charId, opts)
  opts = opts or {}
  local tag = opts.tag or string.format("empty char %d", charId)
  local base = 0x1600 + 37 * charId
  local ZM, CUR = 0x26, 0x4b
  local ST_MAIN, ST_CHAR, ST_OPT = 0x05, 0x06, 0x36
  local EQUIP_ROW, OPT_EMPTY = 2, 3
  local ph = 0
  -- $26 is the menu's state only while the menu module runs (M.menuRunning); in
  -- the field it is a countdown that passes through 05 (#446)
  local function st() return M.menuRunning() and M.readByte(ZM) or -1 end
  local function row() return (M.readByte(0x1850 + charId) >> 3) & 0x03 end
  local function four()
    return string.format("%02X %02X %02X %02X", M.readByte(base + 0x1F),
      M.readByte(base + 0x20), M.readByte(base + 0x21), M.readByte(base + 0x22))
  end
  local function tap(btn) ph = (ph + 1) % 12; M.setPad(ph < 4 and { btn } or {}) end
  local function seek(state, want, back, fwd, label)
    return M.driveUntil(function()
      return st() == state and M.readByte(CUR) == want()
    end, 1800, {
      M.call(function()
        if st() ~= state then M.setPad({}); return end
        ph = (ph + 1) % 12
        M.setPad(ph < 4 and { [M.readByte(CUR) < want() and fwd or back] = true } or {})
      end),
    }, tag .. ": " .. label)
  end
  local function press(state, label)
    return M.seqStep({
      M.driveUntil(function() return st() == state end, 1800, {
        M.call(function() tap("a") end),
      }, tag .. ": " .. label),
      M.release(), M.waitFrames(10),
    })
  end
  return M.seqStep({
    M.call(function()
      ph = 0
      M.assertEq(M.readByte(0x1850 + charId) & 0x07, M.readByte(0x1A6D) & 0x07,
        tag .. ": character is in the active party")
      M.log(string.format("[%s] char=%d row=%d before=%s", tag, charId, row(), four()))
    end),
    M.driveUntil(function() return st() == ST_MAIN end, 1800, {
      M.call(function() tap("x") end),
    }, tag .. ": main menu"),
    M.release(), M.waitFrames(10),
    seek(ST_MAIN, function() return EQUIP_ROW end, "up", "down", "cursor on Equip"),
    M.release(), M.waitFrames(10),
    press(ST_CHAR, "character list"),
    seek(ST_CHAR, row, "up", "down", "cursor on the character"),
    M.call(function()
      M.assertEq(M.readByte(0x69 + row()), charId,
        tag .. ": the list row under the cursor is the character")
    end),
    M.release(), M.waitFrames(10),
    press(ST_OPT, "options row"),
    seek(ST_OPT, function() return OPT_EMPTY end, "left", "right", "cursor on Empty"),
    M.release(),
    M.confirmA(tag .. ": Empty",
      function() return st() == ST_OPT and M.readByte(CUR) == OPT_EMPTY end,
      function() return four() == "FF FF FF FF" end),
    M.waitFrames(20),
    M.call(function()
      M.log(string.format("[%s] char=%d after=%s", tag, charId, four()))
      M.assertEq(four(), "FF FF FF FF", tag .. ": the four slots read empty")
      if opts.check then opts.check() end
    end),
    M.driveUntil(menuBack(), 2400, {
      M.call(function() tap("b") end),
    }, tag .. ": back out to the field"),
    M.release(), M.waitFrames(20),
  })
end

-- ------------------------------------------------- the party select --
-- M.newPartySelect(pick): a driver for the game's multi-party select
-- screen (menu states $2D character grid / $2E group slots), forming ONE
-- group of exactly the characters in `pick`.  Written for the Blackjack's
-- IAF launch (probe_iaf_fight3 / probe_fc_alcove2) and used by both FC
-- gens; the cursor's direction mapping is probed at run time because the
-- grid's row/column order is not the party-record order.  Reads and
-- presses only.  Call pulse() once per frame while a select screen is up.
function M.newPartySelect(pick)
  local ZM = 0x26
  local function rd(a) return emu.read(a, emu.memType.snesMemory) end
  local function midx() return M.readByte(0x4b) + M.readByte(0x4a) + M.readByte(0x5a) end
  local function charAt(i) return rd(0x7e9d89 + i) end
  local function firstEmptyGroupSlot()
    for _, i in ipairs({ 0x10, 0x11, 0x12, 0x13 }) do
      if charAt(i) == 0xFF then return i end
    end
  end
  local function inGroup(c)
    for i = 0, 3 do if rd(0x7e9d99 + i) == c then return true end end
    return false
  end
  local P = { ph = 0, dir = {}, lastIdx = nil, lastBtn = nil, probe = 0, probeN = 0 }
  function P.ready()
    for i = 0, 0x13 do
      local c = charAt(i)
      if c ~= 0xFF and c > 0x0F then return false end
    end
    return true
  end
  function P.complete()
    for _, c in ipairs(pick) do if not inGroup(c) then return false end end
    return true
  end
  function P.group()
    local g = {}
    for i = 0, 3 do local c = rd(0x7e9d99 + i); if c ~= 0xFF then g[#g + 1] = string.format("$%02x", c) end end
    return table.concat(g, " ")
  end
  function P.pulse()
    local ms = M.readByte(ZM)
    P.ph = (P.ph + 1) % 9
    local function tap(btn) M.setPad(P.ph < 3 and { btn } or {}) end
    if not P.ready() then M.setPad({}); return end
    if ms == 0x2d then
      if P.complete() then tap("start")
      elseif M.readByte(0x4a) ~= 0 then tap("up")
      else
        local tgt = nil
        for i = 0, 15 do
          local c = charAt(i)
          if c ~= 0xFF and not inGroup(c) and rd(0x7eac8d + i) < 0x80 then
            for _, w in ipairs(pick) do if c == w then tgt = i end end
            if tgt then break end
          end
        end
        local cur = midx()
        if not tgt then tap("b")
        elseif cur == tgt then tap("a")
        else
          local want = (cur < tgt) and "inc" or "dec"
          if P.lastIdx ~= nil and cur ~= P.lastIdx and P.lastBtn then
            P.dir[(cur > P.lastIdx) and "inc" or "dec"] = P.lastBtn
          end
          local btn = P.dir[want]
          if not btn then
            btn = ({ "down", "up", "right", "left" })[(P.probe % 4) + 1]
            P.probeN = P.probeN + 1
            if P.probeN % 14 == 0 then P.probe = P.probe + 1 end
          end
          P.lastIdx, P.lastBtn = cur, btn
          tap(btn)
        end
      end
    elseif ms == 0x2e then
      if M.readByte(0x4a) ~= 0x10 then tap("down")
      else
        local tgt = firstEmptyGroupSlot()
        if not tgt then tap("a")
        else
          local cc, cr = (midx() >> 1) & 1, midx() & 1
          local tc, tr = (tgt >> 1) & 1, tgt & 1
          if cc < tc then tap("right") elseif cc > tc then tap("left")
          elseif cr < tr then tap("down") elseif cr > tr then tap("up")
          else tap("a") end
        end
      end
    else tap("b") end
  end
  return P
end

-- M.partySelect(members, opts): the step form, for a party menu that owns
-- the frame (the menu the event's `party_menu` opens: Narshe's defense
-- split, the Blackjack's swap room, Kefka's aftermath, the Zozo gather
-- room).  Promoted from the state-fed driver those four generators each
-- carried.  The menu (field-ram / menu RAM, measured by those generators):
--   $26            pick state: $2D browsing, $2E carrying a character
--                  ($69 is the menu's own fade, no input taken)
--   $7E9D89+cell   the cell's character id, $FF empty.  Cells $00-$0F are
--                  the pool (two rows of eight: col = cell % 8, row = cell
--                  >= 8), cells $10+ the groups' seats, four per group
--                  (group g's seat s is $10 + 4(g-1) + s: col = b >> 1,
--                  row = b & 1 with b = cell - $10)
--   $4B+$4A+$5A    the cursor's cell
-- A is pick-up and drop, START commits.  Each member is found in the pool
-- at the moment it is seated and dropped into its group's lowest empty
-- seat; both cells are asserted afterwards (a cursor that wandered would
-- otherwise commit whoever it stood on).  Reads and presses only.
--   members  a list of character ids (one group), or a list of such lists
--            (group g = members[g]); ids are seated in the order given.
--            A member already seated in its group is left there.
--   opts.tag         log/step prefix (default "party")
--   opts.names       id -> name for the step names (default the cast)
--   opts.menuWait    frames each seat waits for $26=$2D (default 900)
--   opts.commit      false: leave the menu open (default: START, and wait
--                    for $0059 to read closed)
--   opts.commitWait  (default 600), opts.closeWait (default 1200)
-- M.newPartySelect above is the per-frame form for a rider that already
-- owns the pad (the Blackjack's IAF launch).
local PARTY_NAMES = { [0] = "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR",
  "SABIN", "CELES", "STRAGO", "RELM", "SETZER", "MOG", "GAU", "GOGO", "UMARO" }
function M.partySelect(members, opts)
  opts = opts or {}
  local tag = opts.tag or "party"
  local names = opts.names or PARTY_NAMES
  local groups = type(members[1]) == "table" and members or { members }
  local function mst() return M.readByte(0x0026) end
  local function cell(c) return M.readByte(0x7E9D89 + c) end
  local function cursorCell()
    return M.readByte(0x004b) + M.readByte(0x004a) + M.readByte(0x005a)
  end
  local function decode(c)
    if c < 0x10 then
      return { area = "pool", col = c % 8, row = c >= 8 and 1 or 0 }
    end
    local b = c - 0x10
    return { area = "party", col = b >> 1, row = b & 1 }
  end
  local function stepToward(cur, tgt)
    local c, t = decode(cur), decode(tgt)
    if c.area == "pool" and t.area == "party" then return "down"
    elseif c.area == "party" and t.area == "pool" then return "up"
    elseif c.area == "pool" then
      if c.row ~= t.row then return c.row < t.row and "down" or "up" end
      if c.col ~= t.col then return c.col < t.col and "right" or "left" end
    else
      if c.col ~= t.col then return c.col < t.col and "right" or "left" end
      if c.row ~= t.row then return c.row < t.row and "down" or "up" end
    end
    return nil
  end
  -- walk the cursor to tgt() and press btn until the pick state reaches
  -- doneState and holds there 8 frames with the cursor on tgt
  local function menuAct(tgt, btn, doneState, what)
    local phase, settled = 0, 0
    return M.withReset(M.driveUntil(function()
      return mst() == doneState and cursorCell() == tgt() and settled >= 8
    end, 4000, {
      M.call(function()
        phase = (phase + 1) % 10
        if mst() == doneState then settled = settled + 1; M.setPad({}); return end
        settled = 0
        if mst() == 0x69 then M.setPad({}); return end
        local cur = cursorCell()
        if cur ~= tgt() then
          local b = stepToward(cur, tgt())
          if not b then M.setPad({}); return end
          M.setPad(phase < 4 and { [b] = true } or {})
          return
        end
        M.setPad(phase < 4 and { [btn] = true } or {})
      end),
    }, what), function() phase, settled = 0, 0 end)
  end
  local function survey()
    local t = {}
    for c = 0x00, 0x1F do t[#t + 1] = string.format("%02X", cell(c)) end
    return table.concat(t, " ")
  end
  local steps = {
    M.call(function() M.log(string.format("[%s] cells $00-$1F: %s", tag, survey())) end),
  }
  for g, ids in ipairs(groups) do
    local base = 0x10 + 4 * (g - 1)
    for _, id in ipairs(ids) do
      local name = names[id] or string.format("$%02X", id)
      local what = string.format("%s: %s -> group %d", tag, name, g)
      local src, dst, seated
      steps[#steps + 1] = M.waitUntil(function() return mst() == 0x2d end,
        opts.menuWait or 900, what .. ": menu at $2d", 5)
      steps[#steps + 1] = M.call(function()
        src, dst, seated = nil, nil, false
        for c = base, base + 3 do if cell(c) == id then seated = true end end
        if seated then
          M.log(string.format("[%s] %s already seated in group %d", tag, name, g))
          return
        end
        for c = 0x00, 0x0F do if cell(c) == id then src = c; break end end
        for c = base, base + 3 do if cell(c) == 0xFF then dst = c; break end end
        M.assertEq(src ~= nil, true, what .. ": found in the pool")
        M.assertEq(dst ~= nil, true, what .. ": a free seat in the group")
        M.log(string.format("[%s] %s: pool cell $%02X -> seat $%02X", tag, name, src, dst))
      end)
      steps[#steps + 1] = M.cond(function() return not seated end, {
        menuAct(function() return src end, "a", 0x2e, what .. ": pick"),
        menuAct(function() return dst end, "a", 0x2d, what .. ": drop"),
        M.call(function()
          M.assertEq(cell(dst), id, what .. ": landed in the seat it was aimed at")
          M.assertEq(cell(src), 0xFF, what .. ": its pool cell is now empty")
        end),
      }, {})
    end
  end
  steps[#steps + 1] = M.call(function() M.log(string.format("[%s] seated: %s", tag, survey())) end)
  if opts.commit ~= false then
    steps[#steps + 1] = M.waitUntil(function() return mst() == 0x2d end,
      opts.commitWait or 600, tag .. ": menu at $2d for commit", 5)
    steps[#steps + 1] = M.pressButtons({ "start" }, 6)
    steps[#steps + 1] = M.waitUntil(function() return M.readByte(0x0059) == 0 end,
      opts.closeWait or 1200, tag .. ": menu closed", 5)
  end
  return M.seqStep(steps)
end

-- ------------------------------------------- Ribbons across a regroup --
-- A member the Falcon's cabin leaves behind keeps what he wears, and the
-- field menu reaches only the seated party, so a Ribbon on him is out of
-- play until a regroup seats him again (#505: at Maranda the v0.38 line's
-- three Ribbons were on TERRA, seated, and on LOCKE and RELM, left on the
-- Falcon at wor_veldt's and wor_colosseum's regroups; which members carried
-- them into the regroups moved with the draw, so the seated count read 3, 2
-- or 1 by the play).  A player takes the Ribbon off a member he is about to
-- leave behind and puts it on one who fights.
-- M.ribbonsOffLeavers(members): in the cabin, before "Change party
-- members?": every seated member not in `members` who wears a Ribbon takes
-- it off into the bag (M.unequipRelics, which asserts the slot empty).  A
-- leaver who is down is cared for first (M.fieldCare revives), since the
-- Relic menu refuses him.  It notes the party seated before the regroup
-- for M.ribbonsOnSeated's check (opts.noNote: not before a regroup -- a
-- split's party whose members a scene is about to leave on the Falcon, as
-- the Phoenix Cave's end leaves all but CELES, #506).
-- M.ribbonsOnSeated(opts): after the regroup, each Ribbon in the bag goes
-- onto the seated party (M.ribbonSeat's slot; opts.only, a list of
-- members, narrows it to those), moving no other relic: the leg's own dress
-- decides the rest, and a whole-party dress here moved CYAN's Atlas Armlet
-- at Owzer's (the first version's sweep).  A Ribbon with nowhere to go stays
-- in the bag.  Then it asserts that no member who is available and in no
-- party (waiting aboard) wears a Ribbon, and that a Ribbon still in the bag
-- has no seated member (of opts.only) to go on: none who can wear one, lacks
-- one and has a slot that is empty or holds a relic M.ribbonMayGoOver lets
-- it take.  (#506: the check was first on this regroup's leavers alone,
-- because the Phoenix Cave's end left STRAGO wearing the cave's Ribbon
-- aboard until wor_belly seated him; gen_wor_locke now takes the Ribbons off
-- the members its scene leaves, so every unseated member is checked.)
--
-- M.keepGear(ch, label, step): run a Relic-menu step for one member and put
-- back whatever the menu's Optimum re-equip moved (CheckReequipRelics,
-- menu/equip.asm: it re-equips the whole character when the old or new pair
-- holds a Genji Glove, Gauntlet or Merit Award; M.dressRelics's relicStep
-- does the same), then assert gear slots 0-3 as they were.
function M.keepGear(ch, label, step)
  local before = {}
  return M.seqStep({
    M.call(function() for g = 0, 3 do before[g] = charByte(ch, 0x1F + g) end end),
    step,
    M.lazy(function()
      local back, swapped = {}, false
      for g = 0, 3 do
        if charByte(ch, 0x1F + g) ~= before[g] and before[g] ~= 0xFF
            and M.canEquipNow(ch, before[g]) then   -- (not gear a Merit Award took with it)
          M.log(string.format("[ribbons] %s: the Relic menu's re-equip moved slot %d $%02X -> $%02X; putting it back",
            label, g, before[g], charByte(ch, 0x1F + g)))
          back[#back + 1] = { g, before[g] }
          if M.invCountOf(before[g]) < 1 then swapped = true end
        end
      end
      if #back == 0 then return M.call(function() end) end
      if swapped then
        local all = {}
        for g = 0, 3 do if before[g] ~= 0xFF then all[#all + 1] = { g, before[g] } end end
        return M.seqStep({
          M.emptyEquip(ch, { tag = label .. " emptied" }),
          M.equipKit(ch, all, { tag = label .. ": gear back" }),
        })
      end
      return M.equipKit(ch, back, { tag = label .. ": gear back" })
    end),
    M.call(function()
      for g = 0, 3 do
        M.assertEq(charByte(ch, 0x1F + g), before[g], string.format("%s: gear slot %d holds $%02X as before the relics",
          label, g, before[g]))
      end
    end),
  })
end
-- the note M.ribbonsOffLeavers leaves for M.ribbonsOnSeated: the members
-- seated before the regroup
M.ribbonsRegroupNote = nil
-- M.assertNoRibbonAboard(tag): no member who is available (event switch
-- $02F0 + c, the party menu's roster) and in no party ($1850 + c low bits
-- 0: waiting aboard, outside every party the field menu reaches) wears a
-- Ribbon (#506)
function M.assertNoRibbonAboard(tag)
  for ch = 0, 13 do
    local sw = 0x02F0 + ch
    local avail = (M.readByte(0x1E80 + (sw >> 3)) >> (sw & 7)) & 1 == 1
    if avail and (M.readByte(0x1850 + ch) & 0x07) == 0 then
      local wearing = charByte(ch, 0x23) == RIBBON_ID or charByte(ch, 0x24) == RIBBON_ID
      M.assertEq(wearing, false, string.format("%s: %s, who waits aboard in no party, wears no Ribbon",
        tag, M.SPLIT_NAMES[ch]))
    end
  end
end
-- a member the Relic menu refuses: KO'd, petrified or zombied (M.dressRelics)
function M.relicMenuRefuses(ch) return M.charHp(ch) == 0 or (M.charStatus1(ch) & 0xC2) ~= 0 end
function M.ribbonsOffLeavers(members, opts)
  opts = opts or {}
  local tag = opts.tag or "Ribbons off the members the regroup leaves"
  local keep = {}
  for _, ch in ipairs(members) do keep[ch] = true end
  local function leavers()
    local active = M.readByte(0x1A6D) & 0x07
    local out = {}
    for ch = 0, 13 do
      if not keep[ch] and active ~= 0 and (M.readByte(0x1850 + ch) & 0x07) == active then
        local slots = {}
        -- every prize (M.GEAR_PRIZES: the Ribbon, the Economizer, the Exp. Egg, #524) comes off a leaver
        for s = 4, 5 do if M.gearIsPrize(charByte(ch, 0x1F + s)) then slots[#slots + 1] = s end end
        if #slots > 0 then out[#out + 1] = { ch = ch, slots = slots, name = M.SPLIT_NAMES[ch] } end
      end
    end
    return out
  end
  return M.seqStep({
    M.call(function()
      if opts.noNote then return end
      local prev = {}
      for _, ch in ipairs(M.partyRoster(M.readByte(0x1A6D) & 0x07)) do prev[#prev + 1] = ch end
      M.ribbonsRegroupNote = { prev = prev }
    end),
    M.lazy(function()
      for _, l in ipairs(leavers()) do
        if M.relicMenuRefuses(l.ch) then
          M.log(string.format("[ribbons] %s leaves wearing a Ribbon and is down (HP %d, status1 $%02X): care first",
            l.name, M.charHp(l.ch), M.charStatus1(l.ch)))
          return M.fieldCare({ tag = tag .. ": revive " .. l.name })
        end
      end
      return M.call(function() end)
    end),
    M.lazy(function()
      local steps = {}
      for _, l in ipairs(leavers()) do
        M.assertEq(M.relicMenuRefuses(l.ch), false, string.format("%s: %s, who leaves wearing a Ribbon, is up for the Relic menu",
          tag, l.name))
        M.log(string.format("[ribbons] %s leaves the party wearing %d Ribbon(s) (slot(s) %s): off into the bag",
          l.name, #l.slots, table.concat(l.slots, ",")))
        local label = tag .. ": " .. l.name
        steps[#steps + 1] = M.keepGear(l.ch, label, M.unequipRelics(l.ch, l.slots, { tag = label }))
      end
      if #steps == 0 then return M.logStep("[ribbons] no member the regroup leaves wears a Ribbon") end
      return M.seqStep(steps)
    end),
  })
end
-- The relics a bag Ribbon may go over after a regroup: step 4b's class test
-- (M.ribbonMayDisplace: no ward, two-weapon relic or Exp. Egg; a "ward" is a
-- Shell/Safe relic the threats call for, so with no threats -- the cabin's
-- regroups pass none -- a Shell/Safe relic classes as a spare) and nothing
-- that acts: rank 1 (a guard) or below (a spare ward, rank 0).  A fighter's
-- or caster's relic (rank 2 and up) stays: at Owzer's the Ribbon over CELES's
-- Black Belt (61e1e189) lost $11C (SoulDancer x2, Crusher x2) on 6 of 28
-- distinct keys where main lost 1 of 29 (build/attempts/wt/v039-ribbons/
-- f11c.txt).  A function of its own so a mutant can switch it.
function M.ribbonMayGoOver(cl)
  return M.ribbonMayDisplace(cl) and cl.rank <= 1
end
-- The class a bag Ribbon reads a worn relic by: M.relicClass, and for a
-- relic it leaves unclassed whose only effect is on how battles open
-- (ItemProp +10 bits $01/$02: the Gale Hairpin's first strikes, the Back
-- Gauge's guard against back and pincer attacks), no status guarded, no
-- other effect byte set, a guard (rank 1): it guards no member against
-- anything.  #273: in Kefka's Tower party 2 wore the Back Gauge on LOCKE and
-- acting relics on the rest, so the Ribbon of 334 stayed in the bag ("no
-- seated member can take the bag's Ribbon") before the Poltergeist.
function M.ribbonSeatClass(id, threats)
  local cl = M.relicClass(id, threats)
  if cl ~= nil or id == 0xFF or (itemProp(id, 0) & 7) ~= 5 then return cl end
  if (itemProp(id, 6) | itemProp(id, 7)) ~= 0 or (itemProp(id, 10) & ~0x03) ~= 0 or itemProp(id, 10) == 0 then
    return nil
  end
  for _, off in ipairs(RELIC_EFFECT_OFFS) do
    if off ~= 10 and itemProp(id, off) ~= 0 then return nil end
  end
  return { rank = 1, aff = "guard", cover = 0, ribbonless = 0 }
end
-- The seated member and slot a bag Ribbon goes to: among the seated members
-- who can wear one, lack one and are not down, a slot that is empty or holds
-- a relic M.ribbonMayGoOver allows (classed against `threats`, the caller's,
-- nil for every status), the lowest rank first (empty before anything); ties
-- to the member with more spells, then seat order.  nil when there is none.
-- `only` (a list of members, or nil for all) narrows the seated members.
-- { ch, name, slot, cur, rank }
local function ribbonOnly(only)
  if only == nil then return nil end
  local t = {}
  for _, ch in ipairs(only) do t[ch] = true end
  return t
end
function M.ribbonSeat(threats, only)
  local best
  local okCh = ribbonOnly(only)
  for i, ch in ipairs(M.partyRoster(M.readByte(0x1A6D) & 0x07)) do
    local has = ch <= 13 and (charByte(ch, 0x23) == RIBBON_ID or charByte(ch, 0x24) == RIBBON_ID)
    if ch <= 13 and (okCh == nil or okCh[ch]) and not has and wearsItem(ch, RIBBON_ID)
       and not M.relicMenuRefuses(ch) then
      local sp = spellsLearned(ch)
      for s = 4, 5 do
        local cur = charByte(ch, 0x1F + s)
        local cl = cur ~= 0xFF and M.ribbonSeatClass(cur, threats) or nil
        local rank = cur == 0xFF and -1 or (M.ribbonMayGoOver(cl) and cl.rank or nil)
        if rank and (best == nil or rank < best.rank or (rank == best.rank and sp > best.spells)) then
          best = { ch = ch, name = M.SPLIT_NAMES[ch], slot = s, cur = cur, rank = rank, spells = sp, order = i }
        end
      end
    end
  end
  return best
end
function M.ribbonsOnSeated(opts)
  opts = opts or {}
  local tag = opts.tag or "relics after the regroup"
  local function placeOne()
    return M.lazy(function()
      if M.invCountOf(RIBBON_ID) < 1 then return M.logStep("[ribbons] the bag holds no Ribbon") end
      local t = M.ribbonSeat(opts.threats, opts.only)
      if t == nil then return M.logStep("[ribbons] no seated member can take the bag's Ribbon") end
      local label = string.format("%s: %s", tag, t.name)
      M.log(string.format("[ribbons] Ribbon $CA from the bag onto %s's slot %d (over %s, rank %d); no other relic moves",
        t.name, t.slot, t.cur == 0xFF and "(empty)" or string.format("$%02X", t.cur), t.rank))
      return M.seqStep({
        M.keepGear(t.ch, label, M.equipKit(t.ch, { { t.slot, RIBBON_ID } }, { tag = label })),
        M.call(function()
          M.assertEq(charByte(t.ch, 0x1F + t.slot), RIBBON_ID, string.format("%s: relic slot %d holds the Ribbon",
            label, t.slot))
        end),
      })
    end)
  end
  return M.seqStep({
    M.lazy(function()
      local n = M.invCountOf(RIBBON_ID)
      if n < 1 then return M.logStep("[ribbons] no Ribbon in the bag after the regroup") end
      M.log(string.format("[ribbons] %d Ribbon(s) in the bag after the regroup: onto the seated party", n))
      local steps = {}
      for _ = 1, math.min(n, 4) do steps[#steps + 1] = placeOne() end
      return M.seqStep(steps)
    end),
    M.call(function()
      -- opts.noRegroup: a Ribbon handed between split parties (Kefka's Tower's spread), no cabin regroup behind it
      local note = M.ribbonsRegroupNote
      M.ribbonsRegroupNote = nil
      if opts.noRegroup then
        M.assertEq(note, nil, tag .. ": no cabin regroup note is pending for a Ribbon handed between split parties")
        note = { prev = {} }
      end
      M.assertEq(note ~= nil, true, tag .. ": the cabin's Ribbon step (H.ribbonsOffLeavers) ran before this regroup")
      M.assertNoRibbonAboard(tag)
      local active = M.readByte(0x1A6D) & 0x07
      local n = M.invCountOf(RIBBON_ID)
      if n < 1 then return end
      local okCh = ribbonOnly(opts.only)
      for _, ch in ipairs(M.partyRoster(active)) do
        local has = ch <= 13 and (charByte(ch, 0x23) == RIBBON_ID or charByte(ch, 0x24) == RIBBON_ID)
        if ch <= 13 and (okCh == nil or okCh[ch]) and not has and wearsItem(ch, RIBBON_ID)
           and not M.relicMenuRefuses(ch) then
          for s = 4, 5 do
            local cur = charByte(ch, 0x1F + s)
            M.assertEq(cur ~= 0xFF and not M.ribbonMayGoOver(M.ribbonSeatClass(cur, opts.threats)), true, string.format(
              "%s: with %d Ribbon(s) in the bag, %s's relic slot %d ($%02X) is one a Ribbon may not take", tag, n,
              M.SPLIT_NAMES[ch], s, cur))
          end
        end
      end
      M.log(string.format("[ribbons] %d Ribbon(s) stay in the bag: no seated member can take one", n))
    end),
  })
end

-- ------------------------------------------------------ the gear baseline --
-- Every save holds the party in its baseline gear (#524, the owner's design): a route leg returns everyone to it
-- before it saves (M.saveGame runs M.gearBaseline first) and asserts it (M.assertGearBaseline).  Gear falls into
-- three layers:
--   1. Assigned prizes ("someone should wear this"): party-wide relics that are always on a seated member, never
--      in the bag and never on someone waiting aboard (M.GEAR_PRIZES: the Ribbon, the Economizer, the Exp. Egg).  The first
--      Ribbon goes on the party's healer (M.gearHealer: a seated member who can cast a Cure, the highest magic
--      first), so status cannot stop the one who fixes everyone else: a genre guideline, not an FF6 law, which a
--      measured reason may override (owner, 2026-11-11).  Further Ribbons go to whoever status hurts most
--      (M.gearStatusOrder: the larger of vigor and magic, since Muddle turns a member's own verb on the party and
--      Mute and Imp take a caster's Magic; then spells learned).  The Economizer goes on the heaviest MP spender
--      (M.gearMpOrder: the most MP of spells cast this run, else its wearer, else the main caster), the Exp. Egg on the member
--      furthest behind on levels (M.gearEggOrder, relicPlan step 3b's rule).  A prize takes the slot that holds
--      it already, else an empty one, else the slot whose relic ranks lowest, never a two-weapon relic or another
--      prize that stays (M.gearPrizeSlotKey).  A member leaving at a regroup takes every prize off
--      (M.ribbonsOffLeavers).
--   2. Each member's default loadout: the best of what is owned fills the slots left over, by the rules the
--      route already plays: the relics by M.relicPlan (the prize slots pinned, the prizes out of its pool), the
--      weapon, shield, helmet and armor by M.gearDressPlan (each slot the best-scoring piece the bag offers,
--      planned again until nothing changes).
--   3. Area overlays: gear a leg puts on for a stretch (M.GEAR_OVERLAYS: the Wall Rings, the Safety Bit, the
--      Guardian's Barrier Rings, an element dress) is declared with M.overlayOn and comes off at the area's exit
--      (M.overlayOff).  The baseline takes off whatever is still on: every overlay relic comes off (the relic
--      rule may put a ranked one back where it is the best left, as for any relic), and an element dress comes
--      off by the gear rule.
-- The assert holds the party to all three, read from the live state: no overlay open and no overlay relic the
-- relic rule does not rank (or ranks a spare) worn by a seated member; every owned prize on the seated member the
-- rule names (a prize stays in the bag only when no seated member can wear it, logged); nobody waiting aboard
-- (available, in no party) wearing a prize; and the relic and gear rules planning no change.  A violation fails
-- the leg.  A member the Equip and Relic menus refuse (down, petrified, a zombie) is left out of the dress and the
-- check, and logged; so are the guests, and UMARO from the Equip menu (field_menu.asm: Equip is not valid for
-- characters $0D and higher, Relic for $0E and higher).  Only the walking party is dressed; in a split dungeon
-- every other party's overlay relics come off too (that party walks for its Relic sessions, M.switchParty), the
-- check reads every party's members for them, and an overlay closes only once its relics are on no member.
M.GEAR_PRIZES = { 0xCA, 0xCE, 0xE4 }            -- placement order
M.GEAR_PRIZE_NAMES = { [0xCA] = "Ribbon", [0xCE] = "Economizer", [0xE4] = "Exp. Egg" }
-- name -> { items = the relic ids it puts on (off at the baseline), gear = true for an overlay of the weapon and
-- armor slots (the gear rule takes it off), where = the legs, why = the reason }
M.GEAR_OVERLAYS = {
  ["Wall Rings"] = { items = { 0xBB }, where = "gen_wor_dream (the dream's Barb-e groups), gen_wor_ancient, "
    .. "gen_wor_tower (the Fanatics' Tower), gen_wor_kt_poltergeist",
    why = "Reflect on the party where the enemies cast what Reflect turns back" },
  ["Safety Bit"] = { items = { 0xDC }, where = "gen_wor_tower, gen_wor_kt_factory (party 3's death guards)",
    why = "the L.20 Magic's X-Zone and the L.50's Doom (#521's Death guards); L.5 Doom in Kefka's Tower's factory" },
  ["Barrier Rings"] = { items = { 0xB7 }, where = "gen_wor_kt_guardian",
    why = "Shell near death on the Guardian's lane (route-wor-kefka-tower)" },
  ["element dress"] = { items = {}, gear = true, where = "M.elementDress (Kefka's Tower's Doom, Poltergeist, "
    .. "Goddess)", why = "armor that covers the boss's element" },
}
M.gearOverlaysOpen = {}                         -- name -> why, this run
-- A prize a split dungeon hands to another party through the bag (Kefka's Tower: a party's Ribbon off into the bag
-- for a party that is not seated) stays in the bag for it: M.reservePrize(id, n, why) holds n of them out of the
-- seated party's prizes until M.reservePrize(id, 0) (this run; the leg that hands it on puts it on).
M.gearPrizeReserved = {}                        -- id -> { n =, why = }
function M.reservePrize(id, n, why)
  return M.call(function()
    M.gearPrizeReserved[id] = n > 0 and { n = n, why = why } or nil
    M.log(string.format("[baseline] %d %s(s) held in the bag for another party%s", n, M.GEAR_PRIZE_NAMES[id] or "",
      why and (": " .. why) or ""))
  end)
end
function M.overlayOn(name, why)
  return M.call(function()
    M.assertEq(M.GEAR_OVERLAYS[name] ~= nil, true, string.format("the overlay %q is declared in M.GEAR_OVERLAYS", name))
    M.gearOverlaysOpen[name] = why or M.GEAR_OVERLAYS[name].why
    M.log(string.format("[baseline] overlay on: %s (%s)", name, M.gearOverlaysOpen[name]))
  end)
end
function M.overlayOff(name)
  return M.call(function()
    if M.gearOverlaysOpen[name] then M.log(string.format("[baseline] overlay off: %s", name)) end
    M.gearOverlaysOpen[name] = nil
  end)
end
-- M.wallRingsOn(chars, opts): the Wall Rings overlay on: each of `chars` who is seated, up and wears none takes
-- one from the bag while the bag has one, in relic slot 5, else 4, whichever holds no prize (M.GEAR_PRIZES) and
-- no two-weapon relic, the gear the Relic menu's re-equip moves put back (M.keepGear); opts.why names the reason
function M.wallRingsOn(chars, opts)
  opts = opts or {}
  local RING = 0xBB
  return M.seqStep({
    M.lazy(function()
      local steps, have = {}, M.invCountOf(RING)
      local active = M.readByte(0x1A6D) & 0x07
      for _, ch in ipairs(chars) do
        local slot = nil
        for _, s in ipairs({ 5, 4 }) do
          local cur = charByte(ch, 0x1F + s)
          local cl = cur ~= 0xFF and M.relicClass(cur) or nil
          if slot == nil and not M.gearIsPrize(cur) and not (cl and cl.hands) then slot = s end
        end
        if have > 0 and slot and (M.readByte(0x1850 + ch) & 0x07) == active and not M.relicMenuRefuses(ch)
           and charByte(ch, 0x23) ~= RING and charByte(ch, 0x24) ~= RING then
          have = have - 1
          local label = string.format("%s: a Wall Ring on %s", opts.tag or "Wall Rings", M.SPLIT_NAMES[ch])
          steps[#steps + 1] = M.keepGear(ch, label, M.equipKit(ch, { { slot, RING } }, { tag = label }))
        end
      end
      return M.seqStep(steps)
    end),
    M.overlayOn("Wall Rings", opts.why),
  })
end
function M.gearIsPrize(id)
  for _, p in ipairs(M.GEAR_PRIZES) do if p == id then return true end end
  return false
end
-- the overlay relics: every declared overlay's items
function M.gearOverlayItem(id)
  for _, o in pairs(M.GEAR_OVERLAYS) do
    for _, x in ipairs(o.items) do if x == id then return true end end
  end
  return false
end
-- The overlay relics worn by the members of every party but the active one, as { [party] = { { ch=, slots= } } }
-- (#524 review: in a split dungeon party 1's Barrier Rings stayed on through three saves while another party
-- walked; the menus reach a party only while it walks, M.switchParty)
function M.gearOverlaysElsewhere()
  local active, out = M.readByte(0x1A6D) & 0x07, {}
  for ch = 0, 13 do
    local p = M.readByte(0x1850 + ch) & 0x07
    if p ~= 0 and p ~= active then
      local slots = {}
      for s = 4, 5 do if M.gearOverlayItem(charByte(ch, 0x1F + s)) then slots[#slots + 1] = s end end
      if #slots > 0 then
        out[p] = out[p] or {}
        out[p][#out[p] + 1] = { ch = ch, slots = slots }
      end
    end
  end
  return out
end
-- is any of the overlay's relics worn by a member of any party?
function M.gearOverlayWorn(name)
  for _, id in ipairs(M.GEAR_OVERLAYS[name].items) do
    for ch = 0, 13 do
      if (M.readByte(0x1850 + ch) & 0x07) ~= 0 and (charByte(ch, 0x23) == id or charByte(ch, 0x24) == id) then
        return true
      end
    end
  end
  return false
end
-- the members the baseline dresses: the active party's characters the Relic menu takes ({ ch=, name=, order= })
function M.gearBaselineMembers(quiet)
  local out = {}
  for i, ch in ipairs(M.partyRoster(M.readByte(0x1A6D) & 0x07)) do
    -- (the menus read the record's actor: a guest's record can sit in a roster slot, hub-v1's in 13)
    if M.charActor(ch) <= 13 and not M.relicMenuRefuses(ch) then
      out[#out + 1] = { ch = ch, name = M.SPLIT_NAMES[ch], order = i }
    elseif M.charActor(ch) <= 13 and not quiet then
      M.log(string.format("[baseline] %s is down (HP %d, status1 $%02X): the menus refuse him; left out",
        M.SPLIT_NAMES[ch], M.charHp(ch), M.charStatus1(ch)))
    end
  end
  return out
end
-- the party's healer: a member who can cast a Cure now (M.knowsSpell: learned, or granted by the Esper or gear
-- worn), the highest magic first; nil when nobody can
function M.gearHealer(ms)
  local best
  for _, m in ipairs(ms) do
    if m.ch <= 11 then
      local cures = false
      for _, sp in ipairs(CARE_CURES) do if M.knowsSpell(m.ch, sp) then cures = true end end
      if cures and (best == nil or charByte(m.ch, 0x1D) > charByte(best.ch, 0x1D)) then best = m end
    end
  end
  return best
end
function M.gearSorted(ms, key)
  local out = {}
  for _, m in ipairs(ms) do out[#out + 1] = m end
  table.sort(out, function(a, b)
    local ka, kb = key(a), key(b)
    for i = 1, #ka do if ka[i] ~= kb[i] then return ka[i] > kb[i] end end
    return a.order < b.order
  end)
  return out
end
-- whoever status hurts most, first: the member whose own verb, turned on the party by Muddle or taken by Mute
-- and Imp, costs most -- the larger of vigor and magic -- then spells learned (#524 review: by spells learned, then
-- magic, the line's Ribbons left CYAN for SHADOW, and a muddled CYAN felled SHADOW from full HP by one Fight in
-- Kefka's Tower: "entity 1 char 3 from 4531/4531 by entity 0 char 2 cmd $00 atk $FF (an ally's action)"); the
-- member wearing one first among equals
local function wearsPrize(m, id) return charByte(m.ch, 0x23) == id or charByte(m.ch, 0x24) == id end
function M.gearStatusOrder(ms)
  return M.gearSorted(ms, function(m)
    return { math.max(charByte(m.ch, 0x1A), charByte(m.ch, 0x1D)), spellsLearned(m.ch), wearsPrize(m, RIBBON_ID) and 1 or 0 }
  end)
end
-- the heaviest MP spender first (owner, 2026-11-11: the Economizer makes every spell cost 1 MP, so it belongs on
-- whoever will spend the most -- casts most often and most expensively; a small pool may gain most -- not on the
-- largest pool).  Expected MP spent is read from recent play: the list price of the spells each member's pool
-- paid for this run (M.mpSpent, the ExecCmd/SaveForMimic observers: the price, not the charge, so the wearer's
-- own 1-MP casts count at full).  A run with no casts by a seated member (a leg booted from a save that has not
-- fought yet) keeps the relic on the seated member who wears it, the choice the last measured play made; and
-- with no wearer either (the relic just won, or its wearer gone at a regroup) it goes to the party's main
-- caster: a member with a spell, the highest magic, then spells learned.
M.gearSpellsLearned = spellsLearned
function M.gearMpSpent(ch) return (M.mpSpent or {})[M.charActor(ch)] or 0 end
function M.gearMpOrder(ms)
  return M.gearSorted(ms, function(m)
    local sp = spellsLearned(m.ch)
    return { M.gearMpSpent(m.ch), wearsPrize(m, 0xCE) and 1 or 0, sp > 0 and 1 or 0, charByte(m.ch, 0x1D), sp }
  end)
end
function M.gearMpWhy(m)
  local n = M.gearMpSpent(m.ch)
  if n > 0 then return string.format("the heaviest MP spender: %d MP of spells cast this run", n) end
  if wearsPrize(m, 0xCE) then return "the heaviest MP spender: no casts this run, the wearer kept" end
  return "the heaviest MP spender: no casts this run, the main caster (magic, spells)"
end
-- the Exp. Egg's wearer first: the member furthest behind on levels (relicPlan step 3b's rule)
function M.gearEggOrder(ms)
  return M.gearSorted(ms, function(m) return { -charByte(m.ch, 8), wearsPrize(m, 0xE4) and 1 or 0 } end)
end
-- The prize plan for the members `ms` (M.gearBaselineMembers): { targets = { { m=, slot=, id=, why= } },
-- moves = { { ch=, slot=, id= } } (every slot of theirs wearing a prize that is not that slot's target: off into
-- the bag first, so every target is equipped from the bag), owned = { [id] = n }, left = { [id] = n } }.  The
-- prizes counted are the bag's (less M.reservePrize's) and those these members wear.  A prize takes the slot that
-- holds it already, else an empty one or one whose prize moves away, else the lowest-ranked relic -- never a
-- two-weapon relic and never a slot where another prize stays (#524 review: keyed on rank alone, a Ribbon could
-- take the Exp. Egg's slot, rank 0, which ribbonMayDisplace forbids).  Which prizes stay is itself the plan's
-- answer, so the plan is read again with the slots it keeps until that set holds (it reads the same after it is
-- put on).  Reads only.
-- The key of a relic slot holding `cur` for prize `id` (lower first), or nil when the prize may not take it: a
-- two-weapon relic, or another prize that stays there (`stays`).  A function of its own for field_gearbaseline.
function M.gearPrizeSlotKey(cur, id, stays)
  local cl = cur ~= 0xFF and M.relicClass(cur) or nil
  if (cl and cl.hands) or (M.gearIsPrize(cur) and cur ~= id and stays) then return nil end
  if cur == id then return -3 end
  if cur == 0xFF or M.gearIsPrize(cur) then return -2 end
  return cl and cl.rank or 1.5
end
local function prizePlanWith(ms, stays)
  local plan = { targets = {}, moves = {}, owned = {}, left = {} }
  local reserved = {}                           -- ch * 8 + slot -> prize id
  local healer = M.gearHealer(ms)
  for _, id in ipairs(M.GEAR_PRIZES) do
    local held = M.gearPrizeReserved[id] and M.gearPrizeReserved[id].n or 0
    local n = math.max(0, M.invCountOf(id) - held)
    for _, m in ipairs(ms) do for s = 4, 5 do if charByte(m.ch, 0x1F + s) == id then n = n + 1 end end end
    plan.owned[id] = n
    local order, roles = {}, {}
    if id == RIBBON_ID then
      if healer then order[1] = healer; roles[healer] = "the party's healer: casts a Cure, the highest magic" end
      for _, m in ipairs(M.gearStatusOrder(ms)) do
        if m ~= healer then order[#order + 1] = m; roles[m] = "whom status hurts most: vigor or magic, spells" end
      end
    elseif id == 0xE4 then
      for _, m in ipairs(M.gearEggOrder(ms)) do order[#order + 1] = m; roles[m] = "furthest behind on levels" end
    else
      for _, m in ipairs(M.gearMpOrder(ms)) do order[#order + 1] = m; roles[m] = M.gearMpWhy(m) end
    end
    local placed = 0
    for _, m in ipairs(order) do
      if placed >= n then break end
      if wearsItem(m.ch, id) then
        local slot, key = nil, nil
        for s = 4, 5 do
          local k = M.gearPrizeSlotKey(charByte(m.ch, 0x1F + s), id, stays[m.ch * 8 + s])
          if not reserved[m.ch * 8 + s] and k ~= nil and (key == nil or k < key) then slot, key = s, k end
        end
        if slot then
          reserved[m.ch * 8 + slot] = id
          placed = placed + 1
          plan.targets[#plan.targets + 1] = { m = m, slot = slot, id = id, why = roles[m] }
        end
      end
    end
    plan.left[id] = n - placed
  end
  for _, m in ipairs(ms) do
    for s = 4, 5 do
      local cur = charByte(m.ch, 0x1F + s)
      if M.gearIsPrize(cur) and reserved[m.ch * 8 + s] ~= cur then
        plan.moves[#plan.moves + 1] = { ch = m.ch, slot = s, id = cur }
      end
    end
  end
  return plan
end
function M.gearPrizePlan(ms)
  -- first every worn prize stays put; then only those the plan keeps where they are
  local stays = {}
  for _, m in ipairs(ms) do
    for s = 4, 5 do if M.gearIsPrize(charByte(m.ch, 0x1F + s)) then stays[m.ch * 8 + s] = true end end
  end
  local plan
  for _ = 1, 6 do
    plan = prizePlanWith(ms, stays)
    local now = {}
    for _, t in ipairs(plan.targets) do
      if charByte(t.m.ch, 0x1F + t.slot) == t.id then now[t.m.ch * 8 + t.slot] = true end
    end
    local same = true
    for k in pairs(now) do if not stays[k] then same = false end end
    for k in pairs(stays) do if not now[k] then same = false end end
    if same then break end
    stays = now
  end
  return plan
end
function M.gearPrizeLine(t)
  return string.format("%s $%02X on %s's slot %d (%s)", M.GEAR_PRIZE_NAMES[t.id], t.id, t.m.name, t.slot, t.why)
end
-- The violations of the baseline in the live state, as lines (empty: the party is at its baseline), and the
-- prize plan.  opts.threats as M.gearBaseline's; opts.aboard(ch, slot) reads a relic slot of a member waiting
-- aboard (a selftest's reader; default the record).
function M.gearBaselineViolations(opts)
  opts = opts or {}
  local out = {}
  local function bad(fmt, ...) out[#out + 1] = string.format(fmt, ...) end
  local ms = M.gearBaselineMembers(true)
  for _, name in ipairs(M.sortedKeys(M.gearOverlaysOpen)) do bad("the overlay %s is still on", name) end
  for _, m in ipairs(ms) do
    for s = 4, 5 do
      local cur = charByte(m.ch, 0x1F + s)
      local cl = cur ~= 0xFF and M.relicClass(cur, opts.threats) or nil
      if M.gearOverlayItem(cur) and (cl == nil or cl.aff == "spare") then
        bad("%s wears the overlay relic $%02X in slot %d", m.name, cur, s)
      end
    end
  end
  -- every other party's members: no overlay relic at all (the dress takes them off, and nothing puts one back)
  for p, list in pairs(M.gearOverlaysElsewhere()) do
    for _, e in ipairs(list) do
      for _, s in ipairs(e.slots) do
        bad("%s, in party %d, wears the overlay relic $%02X in slot %d", M.SPLIT_NAMES[e.ch], p,
          charByte(e.ch, 0x1F + s), s)
      end
    end
  end
  local pp = M.gearPrizePlan(ms)
  local pin = {}
  for _, t in ipairs(pp.targets) do
    pin[t.m.ch] = pin[t.m.ch] or {}
    pin[t.m.ch][t.slot] = true
    if charByte(t.m.ch, 0x1F + t.slot) ~= t.id then bad("the rule puts the %s", M.gearPrizeLine(t)) end
  end
  for _, mv in ipairs(pp.moves) do
    if charByte(mv.ch, 0x1F + mv.slot) == mv.id and not (pin[mv.ch] and pin[mv.ch][mv.slot]) then
      bad("%s wears the %s in slot %d, which the rule gives to another member", M.SPLIT_NAMES[mv.ch],
        M.GEAR_PRIZE_NAMES[mv.id], mv.slot)
    end
  end
  -- "aboard": once the Falcon has risen ($00CC, _ca4502) a member who is available and in no party waits on it;
  -- before, a member in no party is out of the story's reach (the World of Balance's scenarios)
  local aboard = opts.aboard or function(ch, s) return charByte(ch, 0x1F + s) end
  local falcon = (M.readByte(0x1E80 + (0x00CC >> 3)) >> (0x00CC & 7)) & 1 == 1
  for ch = 0, (falcon or opts.aboard) and 13 or -1 do
    local sw = 0x02F0 + ch
    if (M.readByte(0x1E80 + (sw >> 3)) >> (sw & 7)) & 1 == 1 and (M.readByte(0x1850 + ch) & 0x07) == 0 then
      for s = 4, 5 do
        if M.gearIsPrize(aboard(ch, s)) then
          bad("%s, waiting aboard in no party, wears the %s", M.SPLIT_NAMES[ch], M.GEAR_PRIZE_NAMES[aboard(ch, s)])
        end
      end
    end
  end
  local members, exclude = {}, {}
  for _, m in ipairs(ms) do members[#members + 1] = { m.ch, m.name } end
  for _, id in ipairs(M.GEAR_PRIZES) do exclude[id] = true end
  for _, p in ipairs(M.relicPlan(members, { tag = "baseline check", threats = opts.threats, pin = pin,
      exclude = exclude, quiet = true })) do
    for _, c in ipairs(p.changes) do
      bad("the relic rule puts $%02X in %s's slot %d (wears $%02X)", c[2], p.name, c[1], p.cur[c[1]])
    end
  end
  local cs = {}
  for _, m in ipairs(ms) do cs[#cs + 1] = m.ch end
  local kits = M.gearDressPlan({ members = cs, quiet = true, absorbs = opts.absorbs })
  for c, kit in pairs(kits) do
    for _, e in ipairs(kit) do
      bad("the gear rule puts $%02X in %s's slot %d (wears $%02X)", e[2], M.SPLIT_NAMES[c], e[1],
        charByte(c, 0x1F + e[1]))
    end
  end
  return out, pp
end
function M.gearBaselineLine()
  local parts = {}
  for _, m in ipairs(M.gearBaselineMembers(true)) do
    parts[#parts + 1] = string.format("%s %02X %02X %02X %02X %02X %02X", m.name, charByte(m.ch, 0x1F),
      charByte(m.ch, 0x20), charByte(m.ch, 0x21), charByte(m.ch, 0x22), charByte(m.ch, 0x23), charByte(m.ch, 0x24))
  end
  return table.concat(parts, "; ")
end
function M.assertGearBaseline(tag, opts)
  local v, pp = M.gearBaselineViolations(opts)
  for _, t in ipairs(pp.targets) do M.log(string.format("[baseline] %s: %s", tag, M.gearPrizeLine(t))) end
  for _, id in ipairs(M.GEAR_PRIZES) do
    if pp.left[id] > 0 and M.invCountOf(id) > 0 then
      M.log(string.format("[baseline] %s: %d %s(s) stay in the bag: no seated member can wear one", tag,
        pp.left[id], M.GEAR_PRIZE_NAMES[id]))
    end
  end
  for _, l in ipairs(v) do M.log(string.format("[baseline] %s: VIOLATION %s", tag, l)) end
  if #v > 0 then
    -- the relic rule's reasons, for the failure's reader
    local members, pin, exclude = {}, {}, {}
    for _, m in ipairs(M.gearBaselineMembers(true)) do members[#members + 1] = { m.ch, m.name } end
    for _, t in ipairs(pp.targets) do pin[t.m.ch] = pin[t.m.ch] or {}; pin[t.m.ch][t.slot] = true end
    for _, id in ipairs(M.GEAR_PRIZES) do exclude[id] = true end
    M.relicPlan(members, { tag = tag .. ": the relic rule's check", threats = (opts or {}).threats, pin = pin,
      exclude = exclude })
  end
  M.assertEq(#v, 0, string.format("%s: the party is at its gear baseline (%s)", tag,
    #v > 0 and table.concat(v, "; ") or "no violation"))
  M.log(string.format("[baseline] %s: at the baseline: %s", tag, M.gearBaselineLine()))
end
-- M.gearBaseline(opts): return the active party to its baseline and assert it.  opts.tag; opts.threats (the
-- statuses the arc ahead inflicts, M.relicPlan's; default every status); opts.absorbs (the species the arc ahead
-- fights: no weapon one of them absorbs, M.gearDressPlan's).
function M.gearBaseline(opts)
  opts = opts or {}
  local tag = opts.tag or "gear baseline"
  local pin, exclude = {}, {}
  for _, id in ipairs(M.GEAR_PRIZES) do exclude[id] = true end
  local function gearPass(i)
    return M.lazy(function()
      local cs = {}
      for _, m in ipairs(M.gearBaselineMembers(true)) do cs[#cs + 1] = m.ch end
      if next((M.gearDressPlan({ members = cs, quiet = true, absorbs = opts.absorbs }))) == nil then
        return M.call(function() end)
      end
      return M.gearDress({ members = cs, absorbs = opts.absorbs, tag = string.format("%s: gear (pass %d)", tag, i) })
    end)
  end
  local ph = 0
  return M.seqStep({
    -- settled first: a dialog paged (the first save point's tutorial, $0133, runs as the party steps on it) and the
    -- field or world map lit and in hand (kolts-summit-v1 on the first replay: the Equip menu's wait for the field
    -- ran out on the save tile)
    M.withReset(M.driveUntil(function()
      return not M.dialogWaiting() and menuHome() and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
    end, 3000, {
      M.call(function()
        ph = (ph + 1) % 16
        M.setPad((M.dialogWaiting() and ph < 4) and { "a" } or {})
      end),
    }, tag .. ": settled before the dress"), function() ph = 0 end),
    M.release(),
    M.call(function() M.log(string.format("[baseline] %s: before: %s", tag, M.gearBaselineLine())) end),
    -- every other party's overlay relics off: that party walks for its Relic sessions, then the party that was
    -- walking walks again
    M.lazy(function()
      local elsewhere = M.gearOverlaysElsewhere()
      if next(elsewhere) == nil then return M.call(function() end) end
      local back = M.readByte(0x1A6D) & 0x07
      local steps = {}
      local ps = {}
      for p in pairs(elsewhere) do ps[#ps + 1] = p end
      table.sort(ps)
      for _, p in ipairs(ps) do
        steps[#steps + 1] = M.switchParty(p, { tag = string.format("%s: party %d walks for its overlay relics", tag, p) })
        for _, e in ipairs(elsewhere[p]) do
          local label = string.format("%s: %s's overlay relics off (party %d)", tag, M.SPLIT_NAMES[e.ch], p)
          M.log(string.format("[baseline] %s", label))
          steps[#steps + 1] = M.cond(function() return not M.relicMenuRefuses(e.ch) end,
            { M.keepGear(e.ch, label, M.unequipRelics(e.ch, e.slots, { tag = label })) },
            { M.logStep(string.format("[baseline] %s: %s is down; the Relic menu refuses him", label,
              M.SPLIT_NAMES[e.ch])) })
        end
      end
      steps[#steps + 1] = M.switchParty(back, { tag = string.format("%s: party %d walks again", tag, back) })
      return M.seqStep(steps)
    end),
    -- the overlay relics and every prize that moves come off into the bag, one Relic session a member
    M.lazy(function()
      local ms = M.gearBaselineMembers()
      local pp = M.gearPrizePlan(ms)
      local off = {}
      for _, mv in ipairs(pp.moves) do
        off[mv.ch] = off[mv.ch] or {}
        off[mv.ch][mv.slot] = true
        M.log(string.format("[baseline] %s: the %s off %s's slot %d (it goes elsewhere)", tag,
          M.GEAR_PRIZE_NAMES[mv.id], M.SPLIT_NAMES[mv.ch], mv.slot))
      end
      for _, m in ipairs(ms) do
        for s = 4, 5 do
          local cur = charByte(m.ch, 0x1F + s)
          if M.gearOverlayItem(cur) then
            off[m.ch] = off[m.ch] or {}
            off[m.ch][s] = true
            M.log(string.format("[baseline] %s: the overlay relic $%02X off %s's slot %d", tag, cur, m.name, s))
          end
        end
      end
      local steps = {}
      for _, m in ipairs(ms) do
        if off[m.ch] then
          local slots = {}
          for s = 4, 5 do if off[m.ch][s] then slots[#slots + 1] = s end end
          local label = string.format("%s: %s's relics off", tag, m.name)
          steps[#steps + 1] = M.keepGear(m.ch, label, M.unequipRelics(m.ch, slots, { tag = label }))
        end
      end
      return M.seqStep(steps)
    end),
    -- the prizes onto their members
    M.lazy(function()
      local pp = M.gearPrizePlan(M.gearBaselineMembers(true))
      local steps = {}
      for k in pairs(pin) do pin[k] = nil end
      for _, t in ipairs(pp.targets) do
        pin[t.m.ch] = pin[t.m.ch] or {}
        pin[t.m.ch][t.slot] = true
        if charByte(t.m.ch, 0x1F + t.slot) ~= t.id then
          M.log(string.format("[baseline] %s: the %s", tag, M.gearPrizeLine(t)))
          local label = string.format("%s: %s's %s", tag, t.m.name, M.GEAR_PRIZE_NAMES[t.id])
          steps[#steps + 1] = M.keepGear(t.m.ch, label, M.equipKit(t.m.ch, { { t.slot, t.id } }, { tag = label }))
        end
      end
      return M.seqStep(steps)
    end),
    -- the relics left over, by the relic rule
    M.lazy(function()
      local members = {}
      for _, m in ipairs(M.gearBaselineMembers(true)) do members[#members + 1] = { m.ch, m.name } end
      return M.dressRelics(members, { tag = tag .. ": relics", threats = opts.threats, pin = pin, exclude = exclude })
    end),
    -- the weapon and armor slots, by the gear rule, until it plans nothing
    gearPass(1), gearPass(2), gearPass(3),
    M.call(function()
      -- an overlay closes only once it is off: its relics on no party's member, and an overlay of the weapon and
      -- armor slots by the gear rule's passes above (whose check is the assert's)
      for _, name in ipairs(M.sortedKeys(M.gearOverlaysOpen)) do   -- (sorted: the lines below are logged)
        if M.GEAR_OVERLAYS[name].gear or not M.gearOverlayWorn(name) then
          M.log(string.format("[baseline] %s: the overlay %s comes off at the save", tag, name))
          M.gearOverlaysOpen[name] = nil
        else
          M.log(string.format("[baseline] %s: the overlay %s is still worn after the dress", tag, name))
        end
      end
      M.assertGearBaseline(tag, { threats = opts.threats, absorbs = opts.absorbs })
    end),
  })
end

-- ------------------------------------------------- split parties --
-- A split-party dungeon (the Phoenix Cave: `party_menu 2`, Kefka's Tower:
-- `party_menu 3`) keeps two or three parties on the field at once.  What
-- the engine keeps (field/obj.asm, menu/save.asm):
--   $1850+c     verbbppp: the low three bits are the party of character c
--               (0 none), bits 3-4 its battle order, bit 6 enabled
--   $1A6D       the party the pad walks (the "active" party)
--   $1EB9 & $40 party switching allowed (event switch $01CE)
--   $0867+$29c  character c's field object: bit 6 shown, low 3 bits its
--               party; $086A/$086D its pixel position, $088D its map
--   $1F81+2c    the map, $1FD3+2c / $1FD4+2c the tile, of character c's
--               object as PushPartyMap last pushed them (a menu open, a
--               party switch, a map change): inside $1600-$1FFF, so a save
--               keeps where every party stands
-- CheckChangeParty switches on Y, edge-triggered (Y seen up, then down),
-- with control, the party object on a tile and no event running;
-- ChangeParty steps $1A6D to the next party that has a shown member
-- (1 -> 2 -> 3 -> 1) and reloads the map (the same one, or that party's).
-- A battle is the active party's: the walking party's four are the ones
-- seated, the XP goes to them, and the bag (one for all parties) pays for
-- what any party spends.
--
-- M.split is the ledger while a split runs (M.splitBegin .. M.splitEnd):
-- every battle with the party that fought it, its formation, outcome and
-- each member's XP; every care item the bag lost, charged to the party
-- active when it went; and each party's share of the care stock the split
-- began with (the budget).  The after-battle care of one party keeps back
-- what the other parties have not yet spent of their shares
-- (M.splitReserveFor), so the first party to walk cannot drink the
-- second's Tonics.
M.split = nil
-- the care items the ledger counts (Tonic .. Green Cherry, Tent)
M.SPLIT_ITEMS = { 0xE8, 0xE9, 0xEA, 0xEB, 0xEC, 0xED, 0xEE, 0xEF, 0xF0, 0xF1, 0xF2, 0xF3, 0xF4, 0xF5, 0xF7, 0xF8 }
-- the items whose stock is shared out between the parties at the split
M.SPLIT_BUDGET_ITEMS = { 0xE8, 0xE9, 0xEB, 0xF0, 0xF5 }
M.SPLIT_NAMES = { [0] = "TERRA", "LOCKE", "CYAN", "SHADOW", "EDGAR", "SABIN", "CELES", "STRAGO", "RELM",
  "SETZER", "MOG", "GAU", "GOGO", "UMARO" }
do
  local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
  local function nameOf(c) return M.SPLIT_NAMES[c] or string.format("c%d", c) end

  function M.activeParty() return M.readByte(0x1A6D) & 0x07 end
  function M.partyOfChar(c) return M.readByte(0x1850 + c) & 0x07 end

  -- party p's members in battle order (the order bits, then the id)
  function M.partyRoster(p)
    local out = {}
    for c = 0, 15 do
      if (M.readByte(0x1850 + c) & 0x07) == p then out[#out + 1] = c end
    end
    table.sort(out, function(a, b)
      local oa, ob = (M.readByte(0x1850 + a) >> 3) & 3, (M.readByte(0x1850 + b) >> 3) & 3
      if oa ~= ob then return oa < ob end
      return a < b
    end)
    return out
  end

  -- the party numbers that have members, ascending
  function M.partyNumbers()
    local seen, out = {}, {}
    for c = 0, 15 do
      local p = M.readByte(0x1850 + c) & 0x07
      if p ~= 0 and not seen[p] then seen[p] = true; out[#out + 1] = p end
    end
    table.sort(out)
    return out
  end

  -- where party p stands: its leader's object (ChangeParty's pick, the
  -- shown member of party p with the lowest battle order), as map, x, y
  -- and the leader's id; nil when no member of p is shown
  function M.partyWhere(p)
    local best, bestOrd = nil, 99
    for c = 0, 15 do
      local b = M.readByte(0x0867 + 0x29 * c)
      if (b & 0x40) ~= 0 and (b & 0x07) == p and ((b >> 3) & 3) < bestOrd then
        best, bestOrd = c, (b >> 3) & 3
      end
    end
    if best == nil then return nil end
    local o = 0x29 * best
    return M.readWord(0x088D + o) & 0x1FF, M.readWord(0x086A + o) >> 4, M.readWord(0x086D + o) >> 4, best
  end

  -- one line naming every party: its members (level, HP), where it stands
  function M.partiesLine()
    local t = {}
    for _, p in ipairs(M.partyNumbers()) do
      local m = {}
      for _, c in ipairs(M.partyRoster(p)) do
        m[#m + 1] = string.format("%s L%d %d/%d", nameOf(c), M.readByte(0x1600 + 37 * c + 8), M.charHp(c),
          M.charMaxHp(c))
      end
      local mp, x, y = M.partyWhere(p)
      -- on the world map the field objects are not the party's: until a
      -- field map has loaded since power-on they hold whatever the field's
      -- init made of RAM it never wrote ($1FD3, field/obj.asm:3437)
      local where = (M.worldMode() and "the world map")
        or (mp and string.format("map %d (%d,%d)", mp, x, y)) or "(not shown)"
      t[#t + 1] = string.format("party %d%s at %s: %s", p, p == M.activeParty() and " (walking)" or "",
        where, table.concat(m, ", "))
    end
    return table.concat(t, "; ")
  end

  -- Step: make party p the walked party with Y, as a player switches.  Y is
  -- pressed only while the game takes it (control, on a tile, the screen
  -- lit), released between presses (the edge CheckChangeParty waits for),
  -- and after a press the step waits for the switch's reload before it
  -- judges again: pressing through the reload switched the two parties of
  -- the Phoenix Cave back and forth for 1,800 frames (build/attempts/wt/
  -- v032-splitparty/lab/phx1).  Done when $1A6D reads p with the party in
  -- control for 8 frames.
  function M.switchParty(p, opts)
    opts = opts or {}
    local tag = opts.tag or ("switch to party " .. p)
    local ph, calm, ctl, hold, presses = 0, 0, 0, 0, 0
    return M.withReset(M.seqStep({
      M.call(function()
        local has = false
        for _, q in ipairs(M.partyNumbers()) do if q == p then has = true end end
        M.assertEq(has, true, tag .. ": party " .. p .. " has members")
        if M.activeParty() ~= p then
          M.assertEq((M.readByte(0x1EB9) & 0x40) ~= 0, true, tag .. ": party switching is on ($1EB9 bit 6)")
        end
      end),
      -- arrived: party p walked, the map loaded and lit for 16 frames, with
      -- control read on at least two of them (a party left standing on a
      -- plate has control one frame in four: the Phoenix Cave's (35,52),
      -- lab/phx4)
      M.driveUntil(function()
        local ok = M.activeParty() == p and bright() >= 15 and M.mapLoaded() and not M.battleLoadStarted()
        if ok then
          calm = calm + 1
          if M.hasControl() and M.tileAligned() then ctl = ctl + 1 end
        else
          calm, ctl = 0, 0
        end
        return calm >= 16 and ctl >= 2
      end, opts.maxFrames or 2400, {
        M.call(function()
          if M.activeParty() == p or M.battleLoadStarted() then M.setPad({}); return end
          hold = hold + 1
          if hold % 300 == 0 then
            M.log(string.format("[split] %s: %d frames, $1A6D=%d control=%s event=%s ($E5=%02X%04X) $1EB9=%02X "
              .. "$0762=%02X $055E=%02X $0084=%02X aligned=%s", tag, hold, M.activeParty(), tostring(M.hasControl()),
              tostring(M.eventRunning()), M.readByte(0xE7), M.readWord(0xE5), M.readByte(0x1EB9),
              M.readByte(0x0762), M.readByte(0x055E), M.readByte(0x0084), tostring(M.tileAligned())))
          end
          -- A party standing on a plate (a trigger whose script re-runs
          -- every 4 frames, 3 of them with an event running) is in control
          -- one frame in four, and CheckChangeParty reads Y only on those:
          -- Y up on one, then Y down on a later one.  So Y is held 8 and
          -- released 8, which spans two of them either way, rather than
          -- pressed only on a frame that reads control (the Phoenix Cave's
          -- (35,52): 2,400 frames without a switch, lab/phx4).
          if bright() >= 15 and M.readByte(0x0059) == 0 and M.mapLoaded() then
            ph = ph + 1
            if ph == 1 then presses = presses + 1 end
            M.setPad(ph <= 8 and { "y" } or {})
            if ph >= 16 then ph = 0 end
            return
          end
          ph = 0
          M.setPad({})
        end),
      }, tag),
      M.call(function()
        M.log(string.format("[split] %s: walking party %d after %d Y press(es); %s", tag, p, presses,
          M.partiesLine()))
      end),
    }), function() ph, calm, ctl, hold, presses = 0, 0, 0, 0, 0 end)
  end

  local function bagCounts()
    local t = {}
    for _, id in ipairs(M.SPLIT_ITEMS) do t[id] = M.invCountOf(id) end
    return t
  end
  local function xpOf(c)
    local o = 0x1600 + 37 * c
    return M.readByte(o + 0x11) + M.readByte(o + 0x12) * 256 + M.readByte(o + 0x13) * 65536
  end

  -- the per-frame ledger: battles and bag spends, charged to $1A6D
  local function ledgerFrame()
    local S = M.split
    if S == nil or not S.on then return end
    local inB = M.battleLoadStarted()
    if inB then
      S.bn = S.bn + 1
      if S.bn == 3 and S.cur == nil then
        local p = M.activeParty()
        local rec = { n = #S.battles + 1, party = p, roster = M.partyRoster(p), seats = {}, xp0 = {},
          form = M.readWord(0x11E0), map = M.mapId() & 0x1FF, frame = M.frame, outcomes0 = #M.outcomes }
        for e = 0, 3 do
          local a = M.readByte(0x3ED8 + 2 * e)
          if a ~= 0xFF and (M.readByte(0x3AA0 + 2 * e) & 1) ~= 0 then rec.seats[#rec.seats + 1] = a end
        end
        for _, c in ipairs(rec.roster) do rec.xp0[c] = xpOf(c) end
        -- the battle's seats must be the walking party's members: the
        -- party the ledger charges is the party the engine seated
        local want = {}
        for _, c in ipairs(rec.roster) do want[M.charActor(c)] = true end
        rec.seatsMatch = #rec.seats > 0
        for _, a in ipairs(rec.seats) do if not want[a] then rec.seatsMatch = false end end
        S.cur = rec
        local nm = {}
        for _, c in ipairs(rec.roster) do nm[#nm + 1] = nameOf(c) end
        M.log(string.format("[split] battle %d opens: group %d on map %d, fought by party %d (%s); seats %s%s",
          rec.n, rec.form, rec.map, p, table.concat(nm, ", "), table.concat(rec.seats, ","),
          rec.seatsMatch and "" or " -- SEATS ARE NOT THE WALKING PARTY'S"))
      end
      return
    end
    S.bn = 0
    -- the bag is read only with the walking party in control and no menu
    -- up: a battle's items reach it as the battle hands back, and the Save
    -- menu's frames read as 78 Tinctures and 98 Potions gone
    -- (build/attempts/wt/v032-splitparty/lab/g1, the report after the save)
    if not (M.hasControl() or M.worldHasControl()) or M.readByte(0x0059) ~= 0 then return end
    local rec = nil
    if S.cur ~= nil then
      rec = S.cur
      S.cur = nil
      rec.xp = {}
      for _, c in ipairs(rec.roster) do rec.xp[c] = xpOf(c) - rec.xp0[c] end
      rec.kind = (#M.outcomes > rec.outcomes0 and M.outcomes[#M.outcomes].kind) or "unknown"
      rec.spent = {}
      S.battles[#S.battles + 1] = rec
    end
    -- a care item the bag lost is charged to the walking party (a battle's
    -- items reach the field bag as the battle hands back, $1A6D unchanged)
    local now = bagCounts()
    local p = M.activeParty()
    S.spent[p] = S.spent[p] or {}
    for id, n in pairs(now) do
      local was = S.last[id] or n
      if n < was then
        S.spent[p][id] = (S.spent[p][id] or 0) + (was - n)
        if rec then rec.spent[id] = (rec.spent[id] or 0) + (was - n) end
      end
    end
    S.last = now
    if rec then
      local t, sp = {}, {}
      for _, c in ipairs(rec.roster) do t[#t + 1] = string.format("%s +%d", nameOf(c), rec.xp[c]) end
      for id, v in pairs(rec.spent) do sp[#sp + 1] = string.format("$%02X x%d", id, v) end
      table.sort(sp)
      M.log(string.format("[split] battle %d (group %d) ends: party %d %s; XP %s; items %s", rec.n, rec.form,
        rec.party, rec.kind, table.concat(t, ", "), #sp > 0 and table.concat(sp, " ") or "none"))
    end
  end

  -- Step: begin the ledger for the parties now on the field.  opts.items:
  -- the budget items (default M.SPLIT_BUDGET_ITEMS); opts.shares: party ->
  -- weight (default each party's member count).  Logs each party and its
  -- budget.  Idempotent per run: a second begin restarts the ledger.
  function M.splitBegin(opts)
    opts = opts or {}
    return M.call(function()
      local parties = M.partyNumbers()
      M.assertEq(#parties >= 2, true, "splitBegin: two or more parties on the field")
      local stock = bagCounts()
      local w, total = {}, 0
      for _, p in ipairs(parties) do
        w[p] = (opts.shares and opts.shares[p]) or #M.partyRoster(p)
        total = total + w[p]
      end
      local budget = {}
      for _, p in ipairs(parties) do
        budget[p] = {}
        for _, id in ipairs(opts.items or M.SPLIT_BUDGET_ITEMS) do
          budget[p][id] = math.floor(stock[id] * w[p] / total)
        end
      end
      M.split = { on = true, parties = parties, budget = budget, spent = {}, battles = {}, last = stock, bn = 0,
        stock0 = stock }
      for _, p in ipairs(parties) do M.split.spent[p] = {} end
      if not M.splitHooked then
        M.splitHooked = true
        emu.addEventCallback(function() ledgerFrame() end, emu.eventType.startFrame)
      end
      for _, p in ipairs(parties) do
        local b = {}
        for _, id in ipairs(opts.items or M.SPLIT_BUDGET_ITEMS) do
          b[#b + 1] = string.format("$%02X x%d", id, budget[p][id])
        end
        M.log(string.format("[split] begin: party %d's share of the bag: %s", p, table.concat(b, " ")))
      end
      M.log("[split] begin: " .. M.partiesLine())
    end)
  end

  -- the reserve the care of party p keeps: `base` (default M.CARE_RESERVE)
  -- plus what every other party has not yet spent of its share; nil while
  -- no split runs (the caller's own default stands)
  function M.splitReserveFor(p, base)
    local S = M.split
    if S == nil or not S.on then return nil end
    p = p or M.activeParty()
    base = base or M.CARE_RESERVE or {}
    local r = {}
    for k, v in pairs(base) do r[k] = v end
    for _, q in ipairs(S.parties) do
      if q ~= p then
        for id, share in pairs(S.budget[q] or {}) do
          local left = share - ((S.spent[q] or {})[id] or 0)
          if left > 0 then r[id] = (r[id] or 0) + left end
        end
      end
    end
    return r
  end

  -- the ledger's summary, one line a party
  function M.splitReport()
    local S = M.split
    if S == nil then return { "[split] no split ran" } end
    local out = {}
    for _, p in ipairs(S.parties) do
      local n, won, lost, xp = 0, 0, 0, {}
      for _, b in ipairs(S.battles) do
        if b.party == p then
          n = n + 1
          if b.kind == "won" then won = won + 1 elseif b.kind == "lost" then lost = lost + 1 end
          for c, g in pairs(b.xp) do xp[c] = (xp[c] or 0) + g end
        end
      end
      local xs, sp = {}, {}
      for _, c in ipairs(M.partyRoster(p)) do xs[#xs + 1] = string.format("%s +%d", nameOf(c), xp[c] or 0) end
      for _, id in ipairs(M.SPLIT_ITEMS) do
        local v = (S.spent[p] or {})[id]
        if v and v > 0 then sp[#sp + 1] = string.format("$%02X x%d", id, v) end
      end
      out[#out + 1] = string.format("[split] party %d: %d battle(s), %d won, %d lost; XP %s; spent %s", p, n, won,
        lost, table.concat(xs, ", "), #sp > 0 and table.concat(sp, " ") or "nothing")
    end
    return out
  end

  -- Step: log the report and close the ledger
  function M.splitEnd()
    return M.call(function()
      for _, l in ipairs(M.splitReport()) do M.log(l) end
      if M.split then M.split.on = false end
    end)
  end

  -- Step: care for each party in turn (opts.parties, default all), each
  -- with its own field care (the menu serves only the walked party's
  -- four) and its split reserve, then walk the party opts.back (default
  -- the one walking now).  Other opts reach M.fieldCare.
  function M.splitCare(opts)
    opts = opts or {}
    local steps, back = {}, nil
    steps[#steps + 1] = M.call(function() back = opts.back or M.activeParty() end)
    for _, p in ipairs(opts.parties or { 1, 2, 3 }) do
      local co = {}
      for k, v in pairs(opts) do co[k] = v end
      co.parties, co.back = nil, nil
      co.tag = (opts.tag or "split care") .. ", party " .. p
      steps[#steps + 1] = M.cond(function()
        for _, q in ipairs(M.partyNumbers()) do if q == p then return true end end
        return false
      end, {
        M.switchParty(p, { tag = co.tag .. ": walk it" }),
        M.lazy(function()
          co.reserve = opts.reserve and M.splitReserveFor(p, opts.reserve) or M.splitReserveFor(p) or co.reserve
          return M.fieldCare(co)
        end),
      }, {})
    end
    steps[#steps + 1] = M.lazy(function() return M.switchParty(back, { tag = (opts.tag or "split care") .. ": back" }) end)
    return M.seqStep(steps)
  end
end

-- ------------------------------------------- South Figaro shared toolkit --
-- gen_sfigaro and gen_tunnelarmr both walk occupied South Figaro.

-- field object i's live tile (pixel coords >> 4, block stride $29), the
-- same read chaseTalk does internally; public because NPC positions are
-- route inputs (the gate soldier's post is the branch condition below)
function M.objX(i) return M.readWord(0x086a + 0x29 * i) >> 4 end
function M.objY(i) return M.readWord(0x086d + 0x29 * i) >> 4 end

-- party facing, through the party-object offset ($0803)
local function partyFacing() return M.readByte(0x087f + M.readWord(0x0803)) end
local TALK_FACE = { up = 0, right = 1, down = 2, left = 3 }
local TALK_NEIGHBOURS = {
  { 0, 1, "up" }, { 0, -1, "down" }, { -1, 0, "right" }, { 1, 0, "left" },
}
-- event switch id -> live bit (event bitfield base $1E80, bit = id & 7)
local function swv(id)
  return (M.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1
end
-- a bare step list cannot be spliced into a step list (Lua truncates a
-- non-final table.unpack to one value); M.cond with an always-true
-- predicate is the library's public way to wrap a list into one step
local function seq(steps) return M.cond(function() return true end, steps) end

-- "Face up and hold A": the examine action a trigger reads through the
-- field engine's live control byte.  $01B0-$01B7 alias $1EB6, which
-- UpdateCtrlFlags (field/event.asm:5415-5432) rewrites from the pad every
-- frame: bits 0-3 the party's facing one-hot (0 up, 1 right, 2 down, 3
-- left), bit 4 "A is held".  A step-on trigger guarded by `if_any $01B0=0
-- / $01B4=0` (facing up, A held) does nothing to a party that only walks
-- onto its tile: it runs, sees A up, and returns, every frame.  So the
-- party stands on the tile, turns to `dir` (a press toward a tile it
-- cannot walk into turns it in place), and edge-presses A (4 on, 4 off)
-- until `pred` holds.  The trigger re-reads A inside its own event a few
-- opcodes on, so the presses go on through the scene until `pred` -- a
-- switch the scene sets -- rather than stopping when the event starts
-- (gen_terra_caves' measurement: released at the event's start, the
-- scene's own `if_any $01B4=0` took EventReturn and the trigger looped).
-- The same presses page the scene's dialog.
--   gen_terra_caves  Narshe's secret wall at (15,57), facing up
--   gen_wor_sabin    the child in Tzen's collapsing house at (117,12)
-- The party must already stand on the tile.  A press toward a tile it
-- could walk into would walk instead of turning, so that is refused up
-- front, naming the tile.
function M.faceAndHoldA(dir, pred, maxFrames, what)
  local want = TALK_FACE[dir]
  assert(want ~= nil, "faceAndHoldA: dir is up/right/down/left, not " .. tostring(dir))
  local aPh = 0
  return M.withReset(M.seqStep({
    M.call(function()
      if partyFacing() ~= want then
        local x, y = M.fieldX(), M.fieldY()
        M.assertEq(M.canStep(x, y, dir), false, string.format("%s: the tile %s of (%d,%d), "
          .. "(%d,%d), is one the party cannot walk into, so a press %s turns it in place",
          what, dir, x, y, x + DELTA[dir][1], y + DELTA[dir][2], dir))
      end
    end),
    M.driveUntil(pred, maxFrames, {
      M.call(function()
        aPh = (aPh + 1) % 8
        if M.frame % 300 == 0 then
          M.log(string.format("examining: f%d (%d,%d) face=%d $1EB6=%02X " ..
            "($01B0=%d $01B4=%d) ctl=%s ev=%s dlg=%s", M.frame, M.fieldX(),
            M.fieldY(), partyFacing(), M.readByte(0x1EB6), swv(0x01B0), swv(0x01B4),
            tostring(M.hasControl()), tostring(M.eventRunning()),
            tostring(M.dialogWaiting())))
        end
        -- the direction is pressed only to turn, and only while the party
        -- is controllable and at rest; everything else is the A presses
        if M.hasControl() and M.tileAligned() and partyFacing() ~= want then
          M.setPad({ dir }); return
        end
        M.setPad(aPh < 4 and { "a" } or {})
      end),
    }, what),
  }), function() aPh = 0 end)
end

-- Talk to a posted NPC: approach re-resolved from live object coords (NPCs
-- wander), facing computed from the live delta, soft rounds before a hard
-- one.  CheckNPCs activates whatever the object map
-- holds one tile in the party's facing direction while A is held, and a
-- two-frame turn press does not set the facing byte, so the direction is
-- held until it reads back, and only then is A edge-tapped.
-- (M.chaseTalk above is the wandering-NPC variant with a choice-prompt
-- terminator; this one is for posted NPCs and terminates on engagement.)
-- done (optional): the talk's business is already settled, by another way
-- than the talk -- a wandering NPC whose touch runs its event (the Phoenix
-- Cave's Red Dragon met the party on the approach and was fought there,
-- then the poke waited on a hidden object: build/attempts/wt/
-- v032-splitparty/lab/swl2_k4_s0) -- and counts as engaged.
function M.talkToObj(obj, what, maxF, done)
  local engaged = false
  local function objAt() return M.objX(obj), M.objY(obj) end
  local function adjacent()
    local ox, oy = objAt()
    return math.abs(ox - M.fieldX()) + math.abs(oy - M.fieldY()) == 1
  end
  local apFrame, apPick = -1000, nil
  -- re-picked every 30 frames, and only on a frame the party can be walked
  -- (as M.crossDoor's staging tile)
  local function approach()
    if M.frame - apFrame >= 30 and M.hasControl() and not M.mapLoading() then
      apFrame = M.frame
      local ox, oy = objAt()
      apPick = { ox, oy + 1 }
      for _, c in ipairs(TALK_NEIGHBOURS) do
        local cx, cy = ox + c[1], oy + c[2]
        if M.bfsPath(cx, cy) then apPick = { cx, cy }; break end
      end
    end
    return apPick
  end
  local function walkStep()
    -- A battle on the approach is fought with the tactical driver (items,
    -- the heal policy, the kit) and cared for after, like any walk's: the
    -- blind A-taps of playBattles = true lost the Tentacles (#323,
    -- build/attempts/wt/wor-edgar/leg3/ed9.log).
    return M.navTo(function() local p = approach(); return p and p[1] end,
                   function() local p = approach(); return p and p[2] end, {
      maxFrames = maxF or 20000, playBattles = "tactical",
      arrive = function()
        if done and done() then engaged = true end
        return engaged or (adjacent() and M.hasControl() and M.tileAligned())
      end,
    })
  end
  local function pokeStep(round, budget, hard)
    local started, waited, aPh = 0, 0, 0
    return M.withReset(M.driveUntil(function()
      if engaged or (done and done()) then engaged = true; return true end
      started = (M.eventRunning() or M.dialogWaiting()) and started + 1 or 0
      if started >= 6 then engaged = true; return true end
      waited = waited + 1
      return not hard and waited > budget
    end, budget + 120, {
      M.call(function()
        aPh = (aPh + 1) % 8
        if not (M.hasControl() and M.tileAligned() and adjacent()) then
          M.setPad({}); return
        end
        local ox, oy = objAt()
        local dx, dy = ox - M.fieldX(), oy - M.fieldY()
        local dir = dx == 1 and "right" or dx == -1 and "left"
                 or dy == 1 and "down" or "up"
        if partyFacing() ~= TALK_FACE[dir] then
          M.setPad({ [dir] = true }); return
        end
        M.setPad(aPh < 4 and { "a" } or {})
      end),
    }, string.format("%s: activation round %d", what, round)), function()
      -- a soft round's own budget is per pass (#196): the last pass's
      -- spent `waited` would end this one on its first frame, unengaged
      started, waited, aPh = 0, 0, 0
    end)
  end
  return seq({
    M.call(function() engaged, apFrame, apPick = false, -1000, nil end),
    walkStep(), pokeStep(1, 600, false),
    -- two distinct rounds (a soft one, then a hard one), so written flat;
    -- since #196 a repeatN could replay these bodies, but they differ
    M.cond(function() return not engaged end,
      { walkStep(), pokeStep(2, 900, true) }, {}),
    M.release(),
  })
end

-- M.newWalkFighter (#183): fight-and-care for a generator's own walker.
-- A custom driveUntil walker (a held press onto a trigger tile, a
-- grind-and-replan world walk, a tap into a save tile) used to hold L+R
-- when a battle opened under it, which runs from the fight: no XP, and on
-- a pincer roll no escape at all (tools/audit_encounters.py).  The route
-- fights what it meets, so a walker asks this first on every frame:
--
--   local W = H.newWalkFighter("pressWalk " .. what)
--   H.call(function()
--     if W.frame() then plan = nil; return end   -- a battle, or its care, owned the frame
--     ...the walker's own pad...
--   end)
--
-- W.frame() sets the pad itself and returns true on every frame it owns:
-- while a battle is up (M.newFightDriver plays it: boost-Fight by default,
-- items, the heal policy), through the post-battle reload, and through the
-- care stop that heals OUTSIDE battle with Tonics/Potions once the field
-- or world is controllable again (M.newCareDriver: the heal-after-every-
-- battle directive; skipped under a live event timer, and given up after
-- 600 uncontrolled frames so a scripted stretch that never hands control
-- back still walks on).  A dialog during the reload is left to the walker,
-- whose own A-tap branch pages it.  A walker whose predicate fires mid-
-- care ends; driveUntil releases the pad.
--
-- opts: healPercent (45), careThreshold (0.7), care = false skips the
-- stop; healer/magic/summon/nuke/nukeLore/tool/blitz/bank/reserve pass to
-- the fight driver as worldNavTo passes them, and a `fight` table merges
-- over them (M.fightDriverFor).  W.fought() counts battles.
function M.newWalkFighter(tag, opts)
  opts = opts or {}
  local F = M.fightDriverFor(tag, {
    tactical = true, boost = true, items = true,
    healPercent = opts.healPercent or 45,
    bank = opts.bank, reserve = opts.reserve, healer = opts.healer,
    magic = opts.magic, summon = opts.summon, nuke = opts.nuke,
    nukeLore = opts.nukeLore, tool = opts.tool, blitz = opts.blitz }, opts.fight)
  local battN, fought, careD, settleN = 0, 0, nil, nil
  local function settled()
    if (emu.getState()["ppu.screenBrightness"] or 0) < 15 then return false end
    if M.worldMode() then return M.worldHasControl() and M.worldAligned() end
    return M.hasControl() and M.tileAligned() and not M.dialogWaiting()
  end
  local W = {}
  function W.fought() return fought end
  function W.frame()
    if careD then
      careD.frame()
      if careD.done() then careD = nil end
      return true
    end
    if M.battleLoadStarted() then
      battN = battN + 1
      if battN == 3 then
        local w = M.formationWords()
        M.log(string.format("[%s] battle up f%d (%04X %04X %04X %04X %04X %04X) -- fighting it",
          tag, M.frame, w[1], w[2], w[3], w[4], w[5], w[6]))
      end
      F.frame()
      return true
    end
    if battN > 0 then
      F.idle()
      battN, fought, settleN = 0, fought + 1, 0
      M.log(string.format("[%s] battle over f%d -- %d fought on this walk",
        tag, M.frame, fought))
    end
    if settleN then
      settleN = settleN + 1
      if not settled() then
        if M.dialogWaiting() then return false end
        if settleN > 600 then
          M.log(string.format("[%s] no control 600 frames after the battle; " ..
            "no care stop here", tag))
          settleN = nil
          return false
        end
        M.setPad({})
        return true
      end
      settleN = nil
      if opts.care ~= false and not M.eventTimerLive() then
        careD = M.newCareDriver({
          threshold = opts.careThreshold or 0.7, reserve = opts.reserve,
          tag = "care after battle (" .. tag .. ")" })
        careD.frame()
        if careD.done() then careD = nil; return false end
        return true
      end
    end
    return false
  end
  return W
end

-- Ride a scene out to a settled, controllable field, edge-tapping A on
-- every frame the party is not in control and fighting anything that comes
-- up by real input.  Battle frames drive gen_moogle's Marshal cycle: R
-- raises the active character's pending boost (Ot6InitBP; the R does
-- nothing on an empty bank), then three edge-tapped A's confirm the
-- boosted Fight and page victory text.
--
-- advanceStory does not work here: it taps A only while a battle is up or
-- M.dialogWaiting() is true, and holds the pad empty otherwise, but the
-- tail of a scripted battle can leave a menu module owning the CPU with
-- neither signal set, which advanceStory cannot see.  Tapping A whenever
-- there is no control clears it, and it cannot misfire on the open field
-- because the tap is gated on not having control.  (This must never meet
-- a choice prompt, because an A press always takes option 0, so every
-- prompt on a route is answered by a choice-steering rider instead.)
--
-- The fight itself reads the live command table (M.newFightDriver) rather
-- than driving a fixed button pattern, so it can boost, use items, and
-- decide per-turn whether a heal is worth the turn it costs
-- (M.healDecision) instead of always drinking.  opts.fight is merged over
-- the driver options below (M.fightDriverFor).
function M.rideOut(what, budget, dstMap, opts)
  opts = opts or {}
  local phase, calm = 0, 0
  local F = M.fightDriverFor(what or "rideOut",
    -- bank = 3: unboosted Fights until the actor has three BP, then spend
    -- them.  Shielded damage is halved and a broken monster takes 4x
    -- (Ot6ShieldedMulW, ot6_break.asm:1487-1497), so the fight is won by
    -- breaking the shield rather than by chipping, and a boosted Fight is
    -- what chips.
    { tactical = true, boost = true, bank = 3, items = true,
      healPercent = 60, cadence = 12 }, opts.fight)
  return seq({
    M.withReset(M.driveUntil(function()
      local ok = M.hasControl() and M.tileAligned()
             and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
             and not M.battleLoadStarted() and not M.dialogWaiting()
             and (dstMap == nil or (M.mapId() & 0x1ff) == dstMap)
      calm = ok and calm + 1 or 0
      return calm >= 20
    end, budget or 30000, {
      M.call(function()
        phase = (phase + 1) % 8
        if M.battleLoadStarted() then
          F.frame()
          return
        end
        F.idle()
        if M.hasControl() then M.setPad({}); return end
        M.setPad(phase < 4 and { "a" } or {})
      end),
    }, what), function() calm = 0 end),   -- 20 settled frames of THIS pass (#196)
    M.release(),
    M.waitFrames(30),
    -- heal-after-every-battle: rideOut exists to ride scripted battles, so
    -- its settle is the canonical place to recover before the next beat
    M.careStop("care after battle (" .. (what or "rideOut") .. ")"),
  })
end

-- The gate soldier comes back every time map 75 reloads: leaving town for
-- an interior and coming back re-runs InitNPCs and re-creates every npc
-- whose spawn switch still holds (his is $030C, and nothing in the
-- scenario clears it).  So (30,42), the only tile joining the SE quarter
-- to the rest of town, is blocked again on every return.  The branch is
-- gated on a symptom (a BFS probe to a tile on the far side) rather than
-- assumed, so if the respawn ever stops happening this reports it instead
-- of walking into a fight that is not there.
--
-- Every engagement is a retry sequence.  A lost battle 11 revives LOCKE on
-- (47,43) and clears both disguise switches, so each fight captures a blob
-- first, and a loss reloads it and re-engages on a different battle RNG
-- phase.  The seed is the game-time frame counter at battle init, so the
-- ladder is spread on that counter and reads back what each attempt drew
-- rather than trusting a frame offset to land somewhere new.  Success
-- means the party is not on the opening tile and the probe tile is
-- reachable; three losses fail generation.
--
-- The ladder is per call, not per run: gen_sfigaro crosses this boundary
-- three times and each crossing is its own three fights.
function M.clearGateSoldier(probeX, probeY, tag)
  local blob, won = nil, false
  local L = M.newSeedSweep((tag or "gate soldier") .. " battle 11")
  local function fightOnce(n)
    local loadReq
    return M.cond(function() return won end, {}, {
      M.logStep(function()
        return string.format("%s: battle 11 attempt %d at f%d", tag, n, M.frame)
      end),
      n > 1 and seq({
        M.call(function() loadReq = M.requestLoadState(blob) end),
        M.waitFrames(2),
        M.call(function() M.checkReq(loadReq, tag .. ": pre-fight reload") end),
        M.waitFrames(90),
      }) or seq({}),
      -- attempt 1 needs a phase of its own too, or it can land on attempt
      -- 2's seed
      L.spread(n),                       -- spread the battle RNG phase
      M.talkToObj(26, tag .. ": the gate soldier (battle 11)"),
      M.rideOut(tag .. ": ride battle 11 out", 30000, 75),
      M.call(function()
        -- The battle's own verdict, read directly.  Field byte $1DD1 bit 0
        -- = 1 means THIS battle was lost; position and the reachability
        -- probe are logged for the record but decide nothing.
        won = (M.readByte(0x1DD1) & 1) == 0
        M.log(string.format(
          "%s: attempt %d %s ($1DD1.0=%d) at (%d,%d) f%d, probe=%s",
          tag, n, won and "WON" or "LOST (scenario reset)",
          M.readByte(0x1DD1) & 1, M.fieldX(), M.fieldY(), M.frame,
          tostring(M.bfsPath(probeX, probeY) ~= nil)))
      end),
    })
  end
  -- He does not step off the choke point, so the fight is mandatory.
  --
  -- He blocks exactly one tile: npc 10 / obj 26 sits at {30,42},
  -- spawn switch $030C, and (30,42) is the only tile joining the starting
  -- pocket to the rest of town.  So the branch reads where he is.  Once
  -- beaten, the object is gone and this reads something other than his
  -- post; while he is standing there it reads {30,42} whatever the object
  -- map happens to be doing that frame.
  return M.cond(function() return M.objX(26) == 30 and M.objY(26) == 42 end, {
    M.logStep(function()
      return string.format("%s: the gate soldier is on his post (%d,%d) " ..
        "at f%d; fighting him", tag, M.objX(26), M.objY(26), M.frame)
    end),
    -- Heal first.  He respawns on every map-75 reload, so a route can
    -- fight him more than once, arriving at a later one with whatever HP
    -- the earlier fights left.  A no-op when he is already at full HP, and
    -- it never spends below the Potion floor the later beats need.
    M.fieldCare({ tag = "care before " .. tag, threshold = 0.95 }),
    (function()
      local req
      return seq({
        M.call(function() req = M.requestSaveState() end),
        M.waitFrames(2),
        M.call(function()
          M.checkReq(req, tag .. ": retry blob")
          blob = req.blob
        end),
      })
    end)(),
    L.watch(),
    fightOnce(1), fightOnce(2), fightOnce(3),
    -- ...and they were three DIFFERENT fights: distinct battle RNG seeds,
    -- read off the seeder itself.  "Three losses fail generation" only
    -- means something if the three were not one fight replayed.
    L.report(),
    M.call(function()
      M.assertEq(won, true,
        tag .. ": battle 11 won within 3 attempts (boosted Fights)")
      M.assertEq(M.bfsPath(probeX, probeY) ~= nil, true,
        tag .. ": the lane is open again")
    end),
  }, {
    M.logStep(function() return tag .. ": the lane is already open" end),
  })
end

-- ---------------------------------------------------------------- saveGame --
-- Save the game through the real Save UI, as a step: open the menu (X),
-- cursor to the Save row, pick a slot, confirm, verify with the
-- CopyGameDataToSRAM exec hook plus SRAM $307ff0, and close back out.
-- Works anywhere the game itself allows saving -- a save-point tile
-- ($01BF set by the shared SavePoint script) or the world map -- and
-- asserts $0201 bit7 (the menu's own save-enable) rather than guessing.
--
-- This exists so story generators can save at the save points they pass,
-- the way a person plays.  Battery SRAM rides inside .mss savestates, so
-- a later `gen_seed_*` cutter can boot the segment's state and let
-- run.sh's OT6_CAPTURE_SRM lift the battery -- the seed is the save made
-- here, with no replay and no navigation in the cutter.
--
-- opts: slot (1-3, default 3), tag, maxFrames (whole drive, default 4000).
-- Every save holds the party at its gear baseline (#524): M.gearBaseline runs
-- first and asserts it (opts.baseline = false: the caller ran it already, or
-- the save is a suite's, not the route's; "assert": the caller dressed the
-- party before walking onto the save point, and the save asserts it;
-- opts.threats is passed on).
function M.saveGame(opts)
  opts = opts or {}
  local slot = opts.slot or 3
  local tag = opts.tag or ("save slot " .. slot)
  local ZMENUSTATE, SAVE_SELECT = 0x26, 0x14
  local saveArg, hooked = nil, false
  local function menuOpen() return M.readByte(0x59) ~= 0 end
  return M.seqStep({
    (opts.baseline == "assert" and M.call(function() M.assertGearBaseline(tag .. ": gear baseline", opts) end))
      or (opts.baseline ~= false and M.gearBaseline({ tag = tag .. ": gear baseline", threats = opts.threats,
        absorbs = opts.absorbs }))
      or M.call(function() end),
    -- open the menu; on the world map $59 rides the same flow
    (function() local calm, ph = 0, 0
      return M.driveUntil(function()
        calm = (menuOpen() and M.readByte(ZMENUSTATE) == 0x05) and calm + 1 or 0
        return calm >= 20
      end, opts.maxFrames or 4000, {
        M.call(function()
          ph = (ph + 1) % 48
          -- the first save point a save ever meets runs the SavePoint
          -- tutorial dialog ($0133); page it before pressing X, or the
          -- press lands in a dialog and the menu never opens
          if M.dialogWaiting() then
            M.setPad(ph % 8 < 4 and { "a" } or {}); return
          end
          if menuOpen() then M.setPad({}); return end
          M.setPad(ph < 6 and { "x" } or {})
        end),
      }, tag .. ": main menu open")
    end)(),
    M.waitFrames(20),
    M.call(function()
      M.assertEq((M.readByte(0x0201) & 0x80) ~= 0, true,
        tag .. ": $0201 bit7 SET -- the game allows saving here")
      -- the hook's answer is per pass (#196): a repeated save must see
      -- CopyGameDataToSRAM run AGAIN, not the last pass's slot; the hook
      -- itself is installed once
      saveArg = nil
      if not hooked then
        hooked = true
        local entry = M.sym("CopyGameDataToSRAM")
        emu.addMemoryCallback(function()
          saveArg = emu.getState()["cpu.a"] & 0xff
        end, emu.callbackType.exec, entry, entry)
      end
    end),
    M.driveUntil(function()
      return M.readByte(ZMENUSTATE) == 0x05 and M.readByte(0x4b) == 6
    end, 600, {
      M.pressButtons({ "up" }, 4), M.waitFrames(16),
    }, tag .. ": cursor on Save"),
    M.confirmA(tag .. ": save-slot selection",
      function() return M.readByte(ZMENUSTATE) == 0x05 and M.readByte(0x4b) == 6 end,
      function() return M.readByte(ZMENUSTATE) == SAVE_SELECT end),
    M.driveUntil(function()
      return M.readByte(ZMENUSTATE) == SAVE_SELECT
         and M.readByte(0x4b) == slot - 1
    end, 600, {
      M.pressButtons({ "down" }, 4), M.waitFrames(16),
    }, tag .. ": cursor on the slot"),
    M.driveUntil(function()
      return saveArg == slot
         and emu.read(0x307ff0, emu.memType.snesMemory) == slot
    end, 1800, {
      M.pressButtons({ "a" }, 4), M.waitFrames(20),
    }, tag .. ": CopyGameDataToSRAM ran (exec hook + $307ff0)"),
    M.waitFrames(90),
    M.call(function()
      M.assertEq(emu.read(0x307ff0, emu.memType.snesMemory), slot,
        tag .. ": SRAM $307ff0 records the slot")
      M.assertEq(emu.read(0x316800 - 0xb00 * (3 - slot), emu.memType.snesMemory)
        ~= nil, true, tag .. ": slot region readable")
      M.log(string.format("[%s] real Save UI wrote slot %d", tag, slot))
    end),
    -- close the menu; field and world settle differently.  The world map
    -- is debounced (20 calm frames).  The field is not: one frame of
    -- H.hasControl, which reads true only once the map is reloaded (a save
    -- is not a menu step, so it waits for the loaded map itself), because
    -- a save point's tile re-fires the SavePoint script under the party
    -- every 4th frame and 20 calm frames there never come
    -- (build/attempts/wt/walker-after-menu/save_close/).  They used to
    -- come only from the reload itself, when hasControl read true through
    -- LoadMap.
    (function() local calm = 0
      return M.driveUntil(function()
        local closed = not menuOpen()
        if not M.worldMode() then
          return closed and M.hasControl() and M.tileAligned()
        end
        local settled = M.worldHasControl() or (M.hasControl() and M.tileAligned())
        calm = (closed and settled) and calm + 1 or 0
        return calm >= 20
      end, 1200, {
        M.pressButtons({ "b" }, 4), M.waitFrames(20),
      }, tag .. ": menu closed")
    end)(),
    M.waitFrames(30),
  })
end

-- The field-menu helpers are menu steps (lib/ot6.lua M.menuStep): one may
-- start while the map reloads after another, and each one that ends before
-- the map is loaded arms the reload gate, which holds the next step that
-- is not a menu helper (a walk, a BFS read in a test's own cond) until it
-- is.  The strict wait sits there, before anything plans a route.
for _, name in ipairs({ "fieldCare", "careStop", "bagArrange", "setRows", "equipEsper",
                        "equipWeapon", "equipLoadout", "equipKit", "unequipRelics", "dressRelics", "relicKit", "emptyEquip" }) do
  local build = M[name]
  M[name] = function(...)
    return M.menuStep(build(...), name)
  end
end

-- ---------------------------------------------------------- the Colosseum --
-- The World of Ruin Colosseum (map 413; docs/design/route-wor-colosseum.md).
-- Its guard (NPC_10, object $19, at (23,4): _cb78c3) asks "Care to fight in
-- the colosseum?"; row 0 opens the wager list (menu state $72: the bag's rows,
-- cursor $4B, the row's item into $0205 on A), which LoadColosseumProp turns
-- into the opponent ($0206), the prize ($0207) and the prize's hiding
-- ($0209), then the fighter (state $76: cursor $4B over the party's four
-- seats, zCharID $69-$6C, the pick into $0208).  The fight is the engine's
-- (formation $23F, or $23E for SHADOW's own: InitParty puts the fighter in
-- seat 0 and sets $3A97, and RandCharAction picks every command): nothing
-- is pressed in it.  A win adds the prize (WinBattle's colosseum branch); a
-- loss takes the wager and leaves the fighter down.  Colosseum battles pay
-- no experience (M.rewardDue).
--
-- M.colosseumFighter(): the seated member a player sends, read with full
-- power: the standing member of the highest level, then the most HP (the measured win rates are
-- in route-wor-colosseum.md).
local COL_MAP, COL_GUARD = 413, 0x19
M.colosseumLog = {}
function M.colosseumFighter()
  local act, best, bl, bh = M.readByte(0x1A6D) & 0x07, nil, -1, -1
  for c = 0, 13 do
    -- standing: a member down (no HP, or the Wound bit) is not sent
    local up = M.readWord(0x1600 + 37 * c + 9) > 0 and (M.readByte(0x1600 + 37 * c + 0x14) & 0x80) == 0
    if (M.readByte(0x1850 + c) & 0x07) == act and up then
      local l, h = M.readByte(0x1600 + 37 * c + 8), M.readWord(0x1600 + 37 * c + 11) & 0x3FFF
      if l > bl or (l == bl and h > bh) then best, bl, bh = c, l, h end
    end
  end
  return best
end
-- M.colosseumBet(item, opts): standing in the Colosseum with control, talk to
-- the guard, wager `item` and send opts.fighter (default
-- M.colosseumFighter()), let the fight run and the scene after it, and say
-- `[colosseum] wager $ii vs $ooo: <fighter> WON|LOST; prize $pp ...`.
-- opts.want = "won" raises on a loss (a wager whose loss the route cannot
-- take, the Striker); opts.wonIf() decides the win where the prize does not
-- (the Striker's fight is SHADOW's, and its win is his joining).  Each bet is appended to M.colosseumLog
-- { item, prize, opponent, fighter, won, frame }.
function M.colosseumBet(item, opts)
  opts = opts or {}
  local what = opts.what or string.format("the Colosseum: wager $%02X", item)
  local fighter, have, prize, prizeHad, opp = nil, 0, 0, 0, 0
  local mode, n, ph = "item", 0, 0
  local function settled()
    return (M.mapId() & 0x1FF) == COL_MAP and M.hasControl() and M.tileAligned() and not M.dialogWaiting()
      and (emu.getState()["ppu.screenBrightness"] or 0) >= 15
  end
  local menus = M.withReset(M.driveUntil(function() return mode == "done" end, 6000, {
    M.call(function()
      ph = (ph + 1) % 12
      n = n + 1
      local st = M.readByte(0x26)
      if mode == "item" then
        if st == 0x76 or st == 0x75 then mode, n = "char", 0; M.setPad({}); return end
        if st ~= 0x72 then M.setPad({}); return end
        local slot = M.invSlotOf(item)
        M.assertEq(slot ~= nil, true, string.format("%s: $%02X is in the bag", what, item))
        local cur = M.readByte(0x4B)
        if cur == slot then M.setPad(ph < 4 and { "a" } or {})
        else M.setPad({ [cur < slot and "down" or "up"] = true }) end
        return
      end
      if mode == "char" then
        if st ~= 0x76 then
          if n > 600 and st ~= 0x75 then mode = "done" end
          M.setPad({}); return
        end
        local want = nil
        for k = 0, 3 do if M.readByte(0x69 + k) == fighter then want = k end end
        M.assertEq(want ~= nil, true, string.format("%s: char %d is among the four seats", what, fighter))
        local cur = M.readByte(0x4B)
        if cur == want then M.setPad(ph < 4 and { "a" } or {})
        else M.setPad({ [cur < want and "right" or "left"] = true }) end
        return
      end
    end),
  }, what .. ": the wager and the fighter"), function() mode, n, ph = "item", 0, 0 end)
  return M.seqStep({
    M.call(function()
      M.assertEq(M.mapId() & 0x1FF, COL_MAP, what .. ": in the Colosseum (map 413)")
      fighter = opts.fighter or M.colosseumFighter()
      have = M.invCountOf(item)
      M.assertEq(have > 0, true, string.format("%s: $%02X is in the bag", what, item))
      M.assertEq(M.objX(COL_GUARD) == 23 and M.objY(COL_GUARD) == 4, true, what .. ": the guard stands at (23,4)")
    end),
    M.lazy(function() return M.talkToObj(COL_GUARD, what .. ": the guard (413 (23,4))") end),
    M.dialogChoice(0, { inBattle = false, what = what .. ": Care to fight in the colosseum? (With pleasure.)",
      maxFrames = 3000 }),
    menus,
    M.call(function()
      M.assertEq(M.readByte(0x0205), item, what .. ": the wager taken ($0205)")
      M.assertEq(M.readByte(0x0208), fighter, what .. ": the fighter sent ($0208)")
      prize, opp = M.readByte(0x0207), M.readByte(0x0206)
      prizeHad = M.invCountOf(prize)
      M.log(string.format("[colosseum] %s: wager $%02X (bag %d) vs opponent byte $%02X%s, prize $%02X%s; fighter char %d L%d",
        what, item, have, opp, M.readByte(0x0201) ~= 0 and " (SHADOW himself)" or "", prize,
        M.readByte(0x0209) ~= 0 and " (hidden)" or "", fighter, M.readByte(0x1600 + 37 * fighter + 8)))
    end),
    M.advanceStory(settled, opts.maxFrames or 200000, { playBattles = "tactical", fight = opts.fight }),
    M.call(function()
      local won
      if opts.wonIf then won = opts.wonIf()
      elseif prize == item then won = M.invCountOf(item) >= have
      else won = M.invCountOf(prize) > prizeHad end
      M.colosseumLog[#M.colosseumLog + 1] = { item = item, prize = prize, opponent = opp, fighter = fighter,
        won = won, frame = M.frame }
      M.log(string.format("[colosseum] %s: char %d %s; prize $%02X %d -> %d; wager $%02X %d -> %d", what, fighter,
        won and "WON" or "LOST", prize, prizeHad, M.invCountOf(prize), item, have, M.invCountOf(item)))
      if opts.want == "won" then
        M.assertEq(won, true, what .. ": the fight is won (a loss here costs what the route cannot do without)")
      end
    end),
  })
end

-- ------------------------------------------------ the World of Ruin legs' kit --
-- The Gau, Gogo and Dreams arcs' generators (gen_wor_gau, gen_wor_belly,
-- gen_wor_gogo, gen_wor_ebot, gen_wor_opera, gen_wor_dream, gen_wor_doma,
-- gen_wor_ancient) walk the same way: the Falcon's cabin and its wheel, the
-- world's doors and edges, chests, talks and step-on switches, the battle
-- key line and the supplies line.  Those helpers lived in each generator,
-- stamped from gen_wor_gau's by the arcs' leg builders (#456); this is
-- their one home.  A generator keeps its own route and constants and takes
-- the helpers from here:
--
--   local K = H.worLegKit({ fight = FIGHT, links = LINKS, names = NAMES })
--   local map, say, walk, regroup = K.map, K.say, K.walk, K.regroup
--
-- env.fight   the walks' fight table (the generator's FIGHT; read live, so
--             a later write to it reaches every walk)
-- env.links   { [map] = links } for the walks' planner (H.navLinks,
--             H.bfsReach); the generator's own table, so a map it adds
--             later is seen
-- env.names   { [char] = "NAME" } for the log lines and the regroup's
--             asserts
-- env.talkToObj  true: the cabin's regroup approaches the member it talks
--             to with H.talkToObj (gen_wor_gau's); else H.chaseTalk, which
--             re-plans every step, since the waiting members wander (lab go2
--             of the Gogo arc: talkToObj's approach timed out on SABIN)

-- (x, y, dx, dy) doors as the links of a walk's planner: each door taken by
-- a press in any direction
function M.doorLinks(doors)
  local out = {}
  for _, d in ipairs(doors) do
    for _, dir in ipairs({ "up", "down", "left", "right" }) do out[#out + 1] = { d[1], d[2], dir, d[3], d[4] } end
  end
  return out
end

function M.worLegKit(env)
  local FIGHT, LINKS, NAMES = env.fight, env.links or {}, env.names or {}
  local POTION, FENIX, REMEDY, TENT, TINCTURE, REVIVIFY = 0xE9, 0xF0, 0xF5, 0xF7, 0xEB, 0xF1
  local MAP_DECK, MAP_CABIN = 11, 12   -- the Falcon's deck and cabin
  local function map() return M.mapId() & 0x1ff end
  local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
  local function sw(id) return (M.readByte(0x1E80 + (id >> 3)) >> (id & 7)) & 1 end
  local function c(ch, off) return 0x1600 + 37 * ch + off end
  local function lv(ch) return M.readByte(c(ch, 8)) end
  local function partyOf(ch) return M.readByte(0x1850 + ch) & 7 end
  local function settled()
    return M.hasControl() and M.tileAligned() and bright() >= 15 and not M.dialogWaiting()
  end
  local function supplies()
    return string.format("potion=%d tincture=%d fenix=%d remedy=%d revivify=%d tent=%d gil=%d", M.invCountOf(POTION),
      M.invCountOf(TINCTURE), M.invCountOf(FENIX), M.invCountOf(REMEDY), M.invCountOf(REVIVIFY), M.invCountOf(TENT),
      M.gil())
  end
  local function say(tag, what)
    local pos = M.worldMode() and string.format("world (%d,%d)", M.worldX(), M.worldY())
      or string.format("map %d (%d,%d)", map(), M.fieldX(), M.fieldY())
    M.log(string.format("[%s] f%d %s %s; %s; %s", tag, M.frame, what, pos, M.partiesLine(), supplies()))
  end
  local function kitLine(members)
    local t = {}
    for _, ch in ipairs(members) do
      local g = {}
      for k = 0x1E, 0x24 do g[#g + 1] = string.format("%02X", M.readByte(c(ch, k))) end
      t[#t + 1] = string.format("%s L%d kit %s", NAMES[ch], lv(ch), table.concat(g, " "))
    end
    return table.concat(t, "; ")
  end
  -- walk onto (x, y) until the map reads dst (gen_wor_relm's)
  local function walkInto(x, y, dst, what, avoid)
    local function there() return map() == dst and M.hasControl() and M.tileAligned() and bright() >= 15 end
    return M.seqStep({
      M.repeatN(3, {
        M.cond(function() return not there() end, {
          M.navTo(x, y, { maxFrames = 12000, playBattles = "tactical", fight = FIGHT, avoid = avoid,
            arrive = function() return map() == dst end }),
          M.release(),
          M.waitUntil(function() return map() == dst end, 600, what .. ": onto map " .. dst, 5),
        }, {}),
      }),
      M.waitUntil(there, 1200, what .. ": control on map " .. dst, 1),
      M.call(function() say("route", what) end),
    })
  end
  -- off a field map's edge onto the world map (gen_wor_locke's outToWorld)
  local function outToWorld(dir, what)
    local n = 0
    return M.seqStep({
      M.driveUntil(function() return M.worldMode() end, 3000, { M.hold({ dir }) }, what),
      M.release(),
      M.withReset(M.waitUntil(function()
        local ok = M.worldSettled() and M.worldAligned() and M.worldPassable(M.worldX(), M.worldY())
        n = ok and n + 1 or 0
        return n >= 30
      end, 2400, what .. ": back on the World of Ruin map"), function() n = 0 end),
      M.call(function() say("wor", what) end),
    })
  end
  -- onto a world door until its field map holds the screen
  local function enterFrom(door, dst, what)
    return M.seqStep({
      M.worldNavTo(door[1], door[2], { maxFrames = 6000, playBattles = "tactical", fight = FIGHT,
        arrive = function() return map() == dst and not M.worldMode() end }),
      M.waitUntil(function() return map() == dst and settled() end, 2400, what .. ": map " .. dst, 1),
      M.call(function() say("route", what) end),
    })
  end
  -- boarding: on foot on the parked airship's tile, A boards (gen_wor_locke's)
  local function board()
    local n, ph = 0, 0
    local drv = M.fightDriverFor("board", { tactical = true, boost = true, items = true, healPercent = 55 }, FIGHT)
    local battleFrames = 0
    local function offTile()
      return not M.battleLoadStarted() and M.worldSettled() and not M.aboardAirship()
        and (M.worldX() ~= M.readByte(0x1F62) or M.worldY() ~= M.readByte(0x1F63))
    end
    return M.withReset(M.driveUntil(function()
      n = M.airshipControl() and n + 1 or 0
      return n >= 30
    end, 30000, {
      M.cond(offTile, {
        M.worldNavTo(function() return M.readByte(0x1F62) end, function() return M.readByte(0x1F63) end,
          { maxFrames = 6000, playBattles = "tactical", fight = FIGHT }),
      }, {}),
      M.call(function()
        if M.battleLoadStarted() then
          battleFrames = battleFrames + 1
          if battleFrames >= 3 then drv.frame() end
          return
        end
        if battleFrames > 0 then drv.idle() end
        ph = (ph + 1) % 16
        if M.aboardAirship() then M.setPad({}); return end
        M.setPad(ph < 4 and { "a" } or {})
      end),
    }, "board the Falcon"), function() n, ph, battleFrames = 0, 0, 0 end)
  end
  -- the cabin's waiting members (map 12) each ask "Change party members?"
  -- (_caf59d); NPC_n is object $10 + n - 1, shown by its switch
  -- (gen_wor_locke's regroup)
  local CABIN_NPCS = { { "TERRA", 0x10, 0x0388 }, { "CYAN", 0x12, 0x038B }, { "SABIN", 0x15, 0x038D },
    { "CELES", 0x16, 0x038E }, { "STRAGO", 0x17, 0x038F }, { "RELM", 0x18, 0x0390 }, { "MOG", 0x1A, 0x0392 },
    { "UMARO", 0x1D, 0x0395 }, { "EDGAR", 0x14, 0x038C }, { "SETZER", 0x19, 0x0391 } }
  local function regroup(members)
    local obj = nil
    local function pickTalker()
      obj = nil
      for _, n in ipairs(CABIN_NPCS) do
        local ox, oy = M.objX(n[2]), M.objY(n[2])
        local reach = M.bfsPath(ox, oy + 1) or M.bfsPath(ox - 1, oy) or M.bfsPath(ox + 1, oy) or M.bfsPath(ox, oy - 1)
        if obj == nil and sw(n[3]) == 1 and reach then obj = n end
      end
      return obj
    end
    return M.seqStep({
      board(),
      M.withReset((function()
        local ph = 0
        return M.driveUntil(function() return map() == MAP_DECK and settled() end, 2400, {
          M.call(function()
            ph = (ph + 1) % 16
            M.setPad((M.airshipControl() and ph < 4) and { "x" } or {})
          end),
        }, "X: to the Falcon's deck (map 11)")
      end)(), function() end),
      walkInto(24, 8, MAP_CABIN, "the deck -> the cabin (map 12)"),
      M.ribbonsOffLeavers(members),
      M.call(function() pickTalker() end),
      M.cond(function() return obj == nil end, {
        M.navTo(23, 44, { maxFrames = 3000, arrive = function() return M.fieldY() < 40 end }),
        M.waitUntil(function() return settled() and M.fieldY() < 40 end, 1200, "up the cabin's stairs", 1),
        M.call(function() pickTalker() end),
      }, {}),
      M.call(function()
        M.assertEq(obj ~= nil, true, "a member waits in the cabin to talk to")
        M.log(string.format("[regroup] talking to %s (obj $%02X, show-switch $%04X)", obj[1], obj[2], obj[3]))
      end),
      -- the waiting members wander: chaseTalk re-plans its approach every step and stops on the prompt
      -- (env.talkToObj: the fixed approach, gen_wor_gau's)
      M.lazy(function()
        if env.talkToObj then return M.talkToObj(obj[2], obj[1] .. " in the cabin") end
        return M.chaseTalk(obj[2], 6000, obj[1] .. " in the cabin")
      end),
      M.dialogChoice(1, { inBattle = false, what = "Change party members? Yes", tag = "the cabin" }),
      M.partySelect(members, { tag = "the Falcon's cabin" }),
      M.waitUntil(function() return map() == MAP_DECK and settled() end, 2400, "back on the deck after the menu", 5),
      M.call(function()
        local n = 0
        for ch = 0, 13 do if partyOf(ch) == 1 then n = n + 1 end end
        for _, ch in ipairs(members) do
          M.assertEq(partyOf(ch), 1, string.format("%s is in party 1 after the regroup", NAMES[ch]))
        end
        M.assertEq(n, #members, "party 1 holds exactly the regroup's members")
        say("regroup", "after the menu")
      end),
      M.ribbonsOnSeated(),
    })
  end
  -- lift off from the deck's wheel (_caf532: face left, A held on (15,8))
  local function liftOff()
    return M.seqStep({
      M.navTo(15, 8, { maxFrames = 3000 }),
      M.faceAndHoldA("left", function() return M.dialogWaiting() end, 1200, "the Falcon's wheel (11 (15,8)): face left, A"),
      M.release(),
      M.dialogChoice(0, { inBattle = false, what = "the wheel: (Lift-off)", tag = "the wheel" }),
    })
  end
  -- the key of every battle (reads only)
  local watchOn = false
  local function watches()
    return M.call(function()
      if watchOn then return end
      watchOn = true
      local addr = M.seedStoreAddr()
      emu.addMemoryCallback(function()
        M.log(string.format("[key] battle key be%02X-g%04X f%d map %d party %d", emu.getState()["cpu.a"] & 0xff,
          M.readWord(0x11e0), M.frame, map(), M.activeParty()))
      end, emu.callbackType.exec, addr, addr)
    end)
  end
  -- a walk over a map's floor and its doors
  local function walk(x, y, what, avoid, arrive)
    return M.seqStep({
      M.lazy(function()
        return M.navLinks(x, y, LINKS[map()] or {}, { what = what, maxFrames = 12000, playBattles = "tactical",
          fight = FIGHT, avoid = avoid, arrive = arrive })
      end),
      M.call(function() say("route", what) end),
    })
  end
  -- a chest from whichever side of it the party can reach (gen_wor_ragnarok's)
  local function chestAt(cx, cy, bit, what, item)
    return M.lazy(function()
      for _, o in ipairs({ { 0, 1, "up" }, { -1, 0, "right" }, { 1, 0, "left" }, { 0, -1, "down" } }) do
        local legs = M.bfsReach(nil, nil, nil, LINKS[map()] or {}, cx + o[1], cy + o[2])
        if legs then
          return M.seqStep({
            walk(cx + o[1], cy + o[2], what .. ": beside it"),
            M.openChest({ stand = { cx + o[1], cy + o[2] }, face = o[3], bit = bit, what = what, item = item,
              nav = { fight = FIGHT } }),
          })
        end
      end
      error(string.format("[chest] %s (%d,%d): no side of it is reachable from (%d,%d)", what, cx, cy,
        M.fieldX(), M.fieldY()))
    end)
  end
  -- Doom Gaze's two cells ($0B00..$0B07: x, y in four-tile cells, world/init.asm @86a6; ctrl.asm @6f1d
  -- checks the first two while A is held in the air) and whether it is beaten ($1DD2 bit 0) and its HP
  -- ($1DD3, the battle's $3EBE saved)
  local function doomLine()
    return string.format("Doom Gaze cells (%d,%d) (%d,%d) [tiles (%d,%d) (%d,%d)]; beaten $1DD2.0=%d; hp $1DD3=%d",
      M.readByte(0x0B00), M.readByte(0x0B02), M.readByte(0x0B04), M.readByte(0x0B06),
      M.readByte(0x0B00) * 4, M.readByte(0x0B02) * 4, M.readByte(0x0B04) * 4, M.readByte(0x0B06) * 4,
      M.readByte(0x1DD2) & 1, M.readWord(0x1DD3))
  end
  -- pace between the tile the party stands on and a passable neighbour until done(), the world walker
  -- playing the battles; spare: species words the walker leaves to the engine (no input).  opts.flee:
  -- species words the walker runs from (worldNavTo's fleeSpecies: L+R, fought out when the formation
  -- refuses the run); opts.pick(x, y): true for a neighbour the pacing may take (default any passable one)
  local function pace(done, budget, what, spare, opts)
    opts = opts or {}
    local A, B, n0 = nil, nil, nil
    return M.seqStep({
      M.call(function()
        local x, y = M.worldX(), M.worldY()
        A, B, n0 = { x, y }, nil, #M.outcomes
        for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
          local bx, by = x + d[1], y + d[2]
          if B == nil and M.worldPassable(bx, by) and (opts.pick == nil or opts.pick(bx, by)) then
            B = { bx, by }
          end
        end
        M.assertEq(B ~= nil, true, what .. ": a passable tile beside (" .. x .. "," .. y .. ")")
        M.log(string.format("[pace] %s: pacing (%d,%d) <-> (%d,%d)", what, A[1], A[2], B[1], B[2]))
      end),
      M.driveUntil(function()
        if done() then return true end
        if M.battleLoadStarted() or not M.worldMode() or not M.worldSettled() then return false end
        M.assertEq(#M.outcomes - n0 < budget, true, string.format("%s: done within %d battles", what, budget))
        return false
      end, 900000, {
        M.cond(function() return M.worldMode() and not done() end, {
          M.worldNavTo(function() return B[1] end, function() return B[2] end,
            { maxFrames = 20000, playBattles = "tactical", fight = FIGHT, spare = spare, fleeSpecies = opts.flee,
              arrive = function() return done() end }),
          M.call(function()
            A, B = B, A
            M.log(string.format("[pace] %s: %d battle(s)", what, #M.outcomes - n0))
          end),
        }, { M.call(function() M.setPad({}) end) }),
      }, what),
    })
  end
  -- hunt(spec): walk a lap of two tiles, the walker playing the battles and the field care after each, until
  -- every formation of the map's pool has been won (#486, the model #483's grind plains): spec.what, spec.lap =
  -- { { x, y }, { x, y } } on a field map, spec.forms ({ [id] = name }) the pool's formations, asserted at the
  -- start equal to the pool the ROM gives the map (SubBattleGroup, RandBattleGroup: one formation a slot),
  -- spec.won a table shared across hunts (formation -> true).  Two bounds, read from the ROM at the start and
  -- asserted loud:
  --   battles: the most picks, over every ($1FA2, $1FA3) the encounter counters can hold, until every slot of
  --     the pool has been drawn (M.worstCaseEncounters); the hunt fails at that many battles without every
  --     formation won.  A pick that is not a win (a fight lost, or left: Wart Puck's Sneeze takes the party out)
  --     uses the bound without a win, so the bound holds for a party that wins what it meets;
  --   steps: the most lap steps, over every ($1FA1, $1FA4), until a random battle opens, at the map's rate with
  --     and without a Charm Bangle (worstSteps); a hunt that steps that far with no battle has a pool the walk
  --     never meets.
  -- spec.budget and spec.steps override the two (a mutant's lever).
  local function huntLine(forms, won)
    local t = {}
    for f, name in pairs(forms) do t[#t + 1] = string.format("%d %s %s", f, name, won[f] and "won" or "-") end
    table.sort(t)
    return table.concat(t, "; ")
  end
  -- the most steps to a random battle on field map `mp`, over every ($1FA1, $1FA4): each step adds the rate
  -- table's increment for the map's code times Ot6DangerMulW (16ths) to the danger counter ($1F6E, capped at
  -- $FF00), and a battle opens when RNGTbl[++$1FA1] + $1FA4 is under its high byte (field/battle.asm
  -- CheckBattleSub, UpdateBattleRng: $1FA4 gains 17 when $1FA1 wraps); the rows without a relic and with a
  -- Charm Bangle, the larger.  nil when the map rolls no battles
  local function worstSteps(mp)
    local code = (M.readRomByte((M.sym("SubBattleRate") & 0x3FFFFF) + (mp >> 2)) >> ((mp & 3) * 2)) & 3
    local mul = M.readRomWord(M.sym("Ot6DangerMulW") & 0x3FFFFF) & 0xFF
    local base = M.sym("RNGTbl") & 0x3FFFFF
    local t = {}
    for i = 0, 255 do t[i] = M.readRomByte(base + i) end
    local worst = nil
    for row = 0, 1 do
      local inc = M.readRomWord((M.sym("SubBattleRateTbl") & 0x3FFFFF) + row * 8 + code * 2) * mul // 16
      if inc > 0 then
        for b0 = 0, 255 do
          for a0 = 0, 255 do
            local a, b, n, acc = a0, b0, 0, 0
            repeat
              n = n + 1
              acc = math.min(acc + inc, 0xFF00)
              a = (a + 1) & 0xFF
              if a == 0 then b = (b + 17) & 0xFF end
            until ((t[a] + b) & 0xFF) < (acc >> 8) or n >= 4096
            if worst == nil or n > worst then worst = n end
          end
        end
      end
    end
    return worst
  end
  -- spec.castFirst: the care between the hunt's battles casts its cures before it reaches for the bag
  -- (M.careMagic and M.careCastFirst while the hunt runs, as gen_wor_tower's): a hunt far from a counter keeps
  -- its Potions for the fights.  The leg's own values come back when the hunt ends, and at a retry's reload
  -- (M.onReplay), so an attempt that died in the hunt does not carry cures-first into the next
  local function hunt(spec)
    local won, wp, n0, seen = spec.won or {}, 1, nil, nil
    local saved, quietSaid, budget, stepCap, steps = nil, false, nil, nil, 0
    local function knobs(on)
      if not spec.castFirst then return end
      if on then
        if not saved then
          saved = { M.careMagic, M.careCastFirst }
          M.onReplay(function()
            if saved then M.careMagic, M.careCastFirst = saved[1], saved[2]; saved = nil end
          end)
        end
        M.careMagic, M.careCastFirst = true, true
      elseif saved then
        M.careMagic, M.careCastFirst = saved[1], saved[2]
        saved = nil
      end
    end
    local function done()
      for f in pairs(spec.forms) do if not won[f] then return false end end
      return true
    end
    local function still()
      if M.battleLoadStarted() then return false end
      return M.hasControl() and M.tileAligned()
    end
    -- the pool the ROM gives the map, against spec.forms, and the two bounds
    local function bounds()
      local mp = map()
      local g = M.fieldEncounterGroup(mp)
      local pool = M.encounterPool(g)
      -- a formation can fill two slots (Owzer's basement, group 157: 284 in slots 2 and 4): it is met when
      -- either is drawn
      local slotsOf, t = {}, {}
      for slot = 1, 4 do
        local fs = pool[slot].formations
        M.assertEq(#fs, 1, string.format("%s: map %d's pool (group %d) slot %d is one formation", spec.what, mp, g, slot))
        slotsOf[fs[1].id] = slotsOf[fs[1].id] or {}
        table.insert(slotsOf[fs[1].id], slot)
        t[#t + 1] = string.format("slot %d formation %d (%d/256)", slot, fs[1].id, pool[slot].odds)
      end
      for f in pairs(spec.forms) do
        M.assertEq(slotsOf[f] ~= nil, true, string.format("%s: formation %d is in map %d's pool (group %d: %s)",
          spec.what, f, mp, g, table.concat(t, ", ")))
      end
      for f in pairs(slotsOf) do
        M.assertEq(spec.forms[f] ~= nil, true, string.format("%s: map %d's pool formation %d is one it is walked for",
          spec.what, mp, f))
      end
      budget = spec.budget or M.worstCaseEncounters(function()
        local got = {}
        return function(slot)
          got[slot] = true
          for f in pairs(spec.forms) do
            local met = false
            for _, sl in ipairs(slotsOf[f]) do if got[sl] then met = true end end
            if not met then return false end
          end
          return true
        end
      end)
      stepCap = spec.steps or worstSteps(mp)
      M.assertEq(stepCap ~= nil, true, string.format("%s: map %d rolls random battles", spec.what, mp))
      M.log(string.format("[hunt] %s: map %d, group %d: %s; every slot drawn within %d battles, a battle within %d "
        .. "steps (the worst cases over the encounter counters)", spec.what, mp, g, table.concat(t, ", "), budget,
        stepCap))
    end
    return M.withReset(M.seqStep({
      M.call(function()
        n0, seen, wp, steps = #M.outcomes, #M.outcomes, 1, 0
        knobs(true)
        bounds()
        say("hunt", string.format("%s: lap (%d,%d) <-> (%d,%d); %s", spec.what, spec.lap[1][1], spec.lap[1][2],
          spec.lap[2][1], spec.lap[2][2], huntLine(spec.forms, won)))
      end),
      M.driveUntil(function()
        while seen < #M.outcomes do
          seen = seen + 1
          -- the battle opened inside a lap step whose count the body adds after the nav returns (#495): -1
          -- here leaves the count at 0 steps since the battle
          steps = -1
          local o = M.outcomes[seen]
          local f = o.form & 0x1FF
          if o.kind == "won" then won[f] = true end
          M.log(string.format("[hunt] %s: battle %d formation %d %s after %d ticks", spec.what, seen - n0, f, o.kind,
            o.tick or -1))
          -- the budget, asserted as each battle ends (the count moves only then): every formation won by the
          -- bound's battle at the latest
          M.assertEq((seen - n0 < budget) or done(), true, string.format("%s: every formation it is walked for won "
            .. "within %d battles (%s)", spec.what, budget, huntLine(spec.forms, won)))
        end
        if done() then return still() end
        return false
      end, spec.maxFrames or 3000000, {
        -- a lap of two tiles with no encounter repeats the last lap's frames, and the no-progress watchdog reads
        -- novelty (gen_n024_entry's grind laps): declared per step, the steps themselves bounded here
        M.call(function()
          M.assertEq(steps < stepCap, true, string.format("%s: a random battle within %d steps of the lap (%d "
            .. "since the last)", spec.what, stepCap, steps))
          M.watchQuiet(600, not quietSaid and "the hunt walks the same two tiles" or nil)
          quietSaid = true
        end),
        M.navTo(function() return spec.lap[wp][1] end, function() return spec.lap[wp][2] end,
          { maxFrames = 20000, playBattles = "tactical", fight = FIGHT, avoid = spec.avoid }),
        M.call(function() wp = wp % 2 + 1; steps = steps + 1 end),
        M.cond(function() return not M.battleLoadStarted() end, { M.fieldCare({ tag = "care on the hunt" }) }, {}),
      }, spec.what),
      M.call(function()
        knobs(false)
        say("hunt", string.format("%s: done after %d battles; %s", spec.what, #M.outcomes - n0,
          huntLine(spec.forms, won)))
        for f, name in pairs(spec.forms) do
          M.assertEq(won[f] == true, true, string.format("%s: formation %d (%s) won", spec.what, f, name))
        end
      end),
    }), function() n0, seen, wp, steps = nil, nil, 1, 0; knobs(false) end)
  end
  -- worldHunt(spec): hunt's World of Ruin map counterpart (#488, the early continent's draw gaps): walk a lap of
  -- two world tiles of one encounter group until every formation of the group's pool has been won.  spec.what,
  -- spec.lap = { { x, y }, { x, y } }, spec.forms ({ [id] = name }, asserted at the start to be the pool the ROM
  -- gives the lap's group, WorldBattleGroup -> RandBattleGroup; a formation in two slots is met by either),
  -- spec.won (a table shared across hunts), spec.avoid (worldNavTo's).  Both lap tiles are asserted to roll the
  -- group, so every battle of the lap is the pool's.  The battle bound is the pool's worst case over the
  -- encounter counters (M.worstCaseEncounters, as hunt's), asserted as each battle ends; spec.budget overrides
  -- it (a mutant's lever).  The walker plays the battles (FIGHT) and the field care runs after each lap, at
  -- spec.careThreshold when given (a solo member tops up to full).
  local function worldHunt(spec)
    local won, wp, n0, seen, budget = spec.won or {}, 1, nil, nil, nil
    local function done()
      for f in pairs(spec.forms) do if not won[f] then return false end end
      return true
    end
    local function bounds()
      local a, b = spec.lap[1], spec.lap[2]
      local g = M.worldEncounterGroup(a[1], a[2], a[1], a[2])
      M.assertEq(g ~= nil and M.worldEncounterGroup(b[1], b[2], b[1], b[2]) == g, true, string.format(
        "%s: both lap tiles (%d,%d) and (%d,%d) roll one group (%s)", spec.what, a[1], a[2], b[1], b[2], tostring(g)))
      local pool = M.encounterPool(g)
      local slotsOf, t = {}, {}
      for slot = 1, 4 do
        local fs = pool[slot].formations
        M.assertEq(#fs, 1, string.format("%s: world group %d's slot %d is one formation", spec.what, g, slot))
        slotsOf[fs[1].id] = slotsOf[fs[1].id] or {}
        table.insert(slotsOf[fs[1].id], slot)
        t[#t + 1] = string.format("slot %d formation %d (%d/256)", slot, fs[1].id, pool[slot].odds)
      end
      for f in pairs(spec.forms) do
        M.assertEq(slotsOf[f] ~= nil, true, string.format("%s: formation %d is in world group %d's pool (%s)",
          spec.what, f, g, table.concat(t, ", ")))
      end
      for f in pairs(slotsOf) do
        M.assertEq(spec.forms[f] ~= nil, true, string.format("%s: world group %d's pool formation %d is one it is "
          .. "walked for", spec.what, g, f))
      end
      budget = spec.budget or M.worstCaseEncounters(function()
        local got = {}
        return function(slot)
          got[slot] = true
          for f in pairs(spec.forms) do
            local met = false
            for _, sl in ipairs(slotsOf[f]) do if got[sl] then met = true end end
            if not met then return false end
          end
          return true
        end
      end)
      M.log(string.format("[hunt] %s: world group %d: %s; every slot drawn within %d battles (the worst case over "
        .. "the encounter counters)", spec.what, g, table.concat(t, ", "), budget))
    end
    return M.withReset(M.seqStep({
      M.call(function()
        n0, seen, wp = #M.outcomes, #M.outcomes, 1
        bounds()
        say("hunt", string.format("%s: lap (%d,%d) <-> (%d,%d); %s", spec.what, spec.lap[1][1], spec.lap[1][2],
          spec.lap[2][1], spec.lap[2][2], huntLine(spec.forms, won)))
      end),
      M.driveUntil(function()
        while seen < #M.outcomes do
          seen = seen + 1
          local o = M.outcomes[seen]
          local f = o.form & 0x1FF
          if o.kind == "won" then won[f] = true end
          M.log(string.format("[hunt] %s: battle %d formation %d %s after %d ticks", spec.what, seen - n0, f, o.kind,
            o.tick or -1))
          M.assertEq((seen - n0 < budget) or done(), true, string.format("%s: every formation it is walked for won "
            .. "within %d battles (%s)", spec.what, budget, huntLine(spec.forms, won)))
        end
        if done() then return not M.battleLoadStarted() and M.worldMode() and M.worldSettled() end
        return false
      end, spec.maxFrames or 3000000, {
        M.worldNavTo(function() return spec.lap[wp][1] end, function() return spec.lap[wp][2] end,
          { maxFrames = 20000, playBattles = "tactical", fight = FIGHT, avoid = spec.avoid }),
        M.call(function() wp = wp % 2 + 1 end),
        M.cond(function() return not M.battleLoadStarted() and M.worldMode() end,
          { M.fieldCare({ tag = "care on the hunt", threshold = spec.careThreshold }) }, {}),
      }, spec.what),
      M.call(function()
        say("hunt", string.format("%s: done after %d battles; %s", spec.what, #M.outcomes - n0,
          huntLine(spec.forms, won)))
        for f, name in pairs(spec.forms) do
          M.assertEq(won[f] == true, true, string.format("%s: formation %d (%s) won", spec.what, f, name))
        end
      end),
    }), function() n0, seen, wp = nil, nil, 1 end)
  end
  local function objLine(o0, o1)
    local t = {}
    for o = o0 or 0x10, o1 or 0x14 do t[#t + 1] = string.format("$%02X(%d,%d)", o, M.objX(o), M.objY(o)) end
    return table.concat(t, " ")
  end
  local function inParty(ch) return partyOf(ch) == 1 end
  local function partyCount()
    local n = 0
    for ch = 0, 13 do if partyOf(ch) == 1 then n = n + 1 end end
    return n
  end
  -- land the Falcon on the landable tile nearest (tx, ty) that a walk reaches it from (the world's own tile
  -- properties: M.airshipCanLandAt, M.worldPassable, M.worldBfs), read once the pilot has the controls
  local function landNear(tx, ty, what)
    return M.seqStep({
      M.waitUntil(function() return M.airshipControl() end, 3000, what .. ": the pilot's controls", 5),
      M.lazy(function()
        local best, bd = nil, 1e9
        for dy = -6, 6 do
          for dx = -6, 6 do
            local x, y = tx + dx, ty + dy
            if not (dx == 0 and dy == 0) and M.airshipCanLandAt(x, y) and M.worldPassable(x, y) then
              local d = dx * dx + dy * dy
              if d < bd and M.worldBfs(tx, ty, nil, x, y) then best, bd = { x, y }, d end
            end
          end
        end
        M.assertEq(best ~= nil, true, string.format("%s: a landable tile near (%d,%d) with a walk to it", what, tx, ty))
        M.log(string.format("[land] %s: landing on (%d,%d) for (%d,%d)", what, best[1], best[2], tx, ty))
        return M.flyTo(best[1], best[2], { what = what, fight = FIGHT })
      end),
    })
  end
  -- talk to object o from whichever side of it the party can reach, the walk playing its battles; done() ends it
  local function talkNpc(o, done, what)
    return M.seqStep({
      M.lazy(function()
        local ox, oy = M.objX(o), M.objY(o)
        for _, s in ipairs({ { 0, 1, "up" }, { -1, 0, "right" }, { 1, 0, "left" }, { 0, -1, "down" } }) do
          if M.bfsReach(nil, nil, nil, LINKS[map()] or {}, ox + s[1], oy + s[2]) then
            return M.seqStep({
              walk(ox + s[1], oy + s[2], what .. ": beside it"),
              M.faceAndHoldA(s[3], function() return done() or M.dialogWaiting() end, 900, what),
              M.release(),
            })
          end
        end
        error(string.format("[talk] %s: no side of obj $%02X (%d,%d) is reachable", what, o, ox, oy))
      end),
      M.advanceStory(function() return done() and settled() end, 6000, { playBattles = "tactical", fight = FIGHT }),
      M.call(function() say("story", what) end),
    })
  end
  -- stand on (x, y) and face up with A until done() (a step-on switch that reads the facing and the A button,
  -- $01B0 and $01B4)
  local function pressUp(x, y, done, what)
    return M.seqStep({
      M.cond(function() return not done() end, {
        walk(x, y, what .. ": onto (" .. x .. "," .. y .. ")"),
        M.faceAndHoldA("up", function() return done() end, 900, what),
        M.release(),
        M.advanceStory(function() return settled() end, 3000, { playBattles = "tactical", fight = FIGHT }),
      }, {}),
      M.call(function() say("story", what) end),
    })
  end
  -- the object standing on (x, y), or nil (an unshown object reads (0,0))
  local function objOn(x, y)
    for o = 0x10, 0x3F do
      if M.objX(o) == x and M.objY(o) == y then return o end
    end
    return nil
  end

  -- ---- Kohlingen: the Dreams arc's counter (gen_wor_dream, gen_wor_ancient) ----
  -- No town on the arc sells anything but Kohlingen, beside Figaro Castle's Kohlingen side: its general store
  -- (189 (11,11) -> 194 (12,39); the item counter's keeper (19,35), shop 67) tops the bag up to the band (guidelines
  -- "Supply band": Potions about level x 1.5 before a boss gauntlet and the field care's own, careStockPotions;
  -- Fenix Downs about the level, capped at 20; Remedies for the dream's Petrify and Sap), and its weapon and armor
  -- counters are the gear stop (M.gearStop, #434).  The town's south edge returns the party to the world.
  local MAP_KOHLINGEN, MAP_KSTORE, KOHLINGEN_DOOR, SHOP_KITEMS = 189, 194, { 38, 45 }, 67
  -- opts.fenix: the Fenix Downs to stock (default the level, capped at 20: the band); opts.potions: the Potions
  -- (default careStockPotions's band, 30 spent ahead).  A stop before a gauntlet with no shop in it (Kefka's Tower
  -- and Kefka, #274) stocks for the whole of it
  local function kohlingenStop(what, opts)
    opts = opts or {}
    return M.seqStep({
      M.waitUntil(function() return M.airshipControl() end, 3000, what .. ": the pilot's controls", 5),
      landNear(KOHLINGEN_DOOR[1], KOHLINGEN_DOOR[2], what .. ": the Falcon down by Kohlingen"),
      M.worldNavTo(KOHLINGEN_DOOR[1], KOHLINGEN_DOOR[2], { maxFrames = 6000, playBattles = "tactical", fight = FIGHT,
        arrive = function() return not M.worldMode() end }),
      M.waitUntil(function() return map() == MAP_KOHLINGEN and settled() end, 2400, what .. ": Kohlingen, map 189", 1),
      M.gearStop({ tag = what .. ": gear Kohlingen", fight = FIGHT }),
      M.crossDoor(11, 11, MAP_KSTORE, 12, 39, what .. ": Kohlingen's store 189 (11,11) -> 194", { fight = FIGHT }),
      M.shopTalk(19, 35, what .. ": Kohlingen's item counter", { fight = FIGHT }),
      M.call(function() M.assertEq(M.shopId(), SHOP_KITEMS, "the counter opened shop 67 ($0201)") end),
      M.buyItem(POTION, function() return math.max(0, (opts.potions or M.careStockPotions(M.activeTopLevel(),
        { spend = 30 })) - M.invCountOf(POTION)) end, "POTION to the band"),
      M.buyItem(REMEDY, function() return math.max(0, 20 - M.invCountOf(REMEDY)) end, "REMEDY to 20"),
      M.buyItem(FENIX, function() return math.max(0, (opts.fenix or math.min(20, M.activeTopLevel()))
        - M.invCountOf(FENIX)) end, "FENIX DOWN to the level, capped at 20 (or the stop's own count)"),
      M.shopClose(what .. ": Kohlingen's item counter"),
      M.bagArrange({ POTION, FENIX, REMEDY, TINCTURE }, { tag = what .. ": bag: combat items on top" }),
      M.call(function() say("shop", what .. ": Kohlingen") end),
      walkInto(12, 40, MAP_KOHLINGEN, what .. ": the store -> Kohlingen"),
      M.navTo(23, 29, { maxFrames = 6000, playBattles = "tactical", fight = FIGHT }),
      outToWorld("down", what .. ": out of Kohlingen by the south edge"),
      board(),
    })
  end
  -- ---- Thamasa's relic counter (gen_wor_relm's and gen_wor_tower's walk) ----
  -- The Falcon down by Thamasa (250,229), in at its door (251,230) to map 344, the relic shop's door (40,30) -> 350
  -- and its keeper (43,8), shop 75 (Barrier Ring 500, Fairy Ring, Wall Ring, Jewel Ring, Czarina Ring, Guard Ring,
  -- Peace Ring, Cure Ring), then out by the south edge (22,47) and aboard.  buys = { { item, want(), label }, ... }:
  -- each bought up to what want() returns (M.buyItem's count function).  (22,39) and (23,39) are the street's
  -- tile events, kept off.
  local MAP_THAMASA, MAP_THAMASA_RELICS, SHOP_TRELICS = 344, 350, 75
  local THAMASA_DOOR, THAMASA_LANDING, THAMASA_AVOID = { 251, 230 }, { 250, 229 }, { { 22, 39 }, { 23, 39 } }
  local function thamasaRelicStop(what, buys)
    local steps = {
      M.waitUntil(function() return M.airshipControl() end, 3000, what .. ": the pilot's controls", 5),
      M.flyTo(THAMASA_LANDING[1], THAMASA_LANDING[2], { what = what .. ": the Falcon to Thamasa", fight = FIGHT }),
      M.worldNavTo(THAMASA_DOOR[1], THAMASA_DOOR[2], { maxFrames = 6000, playBattles = "tactical", fight = FIGHT,
        arrive = function() return map() == MAP_THAMASA and not M.worldMode() end }),
      M.waitUntil(function() return map() == MAP_THAMASA and settled() end, 2400, what .. ": Thamasa, map 344", 1),
      M.crossDoor(40, 30, MAP_THAMASA_RELICS, 44, 13, what .. ": Thamasa's relic shop door 344 (40,30) -> 350",
        { fight = FIGHT, avoid = THAMASA_AVOID }),
      M.shopTalk(43, 8, what .. ": Thamasa's relic shop", { fight = FIGHT }),
      M.call(function() M.assertEq(M.shopId(), SHOP_TRELICS, "the counter opened shop 75 ($0201)") end),
    }
    for _, b in ipairs(buys) do steps[#steps + 1] = M.buyItem(b[1], b[2], b[3]) end
    for _, s in ipairs({
      M.shopClose(what .. ": Thamasa's relic shop"),
      M.call(function() say("shop", what .. ": Thamasa's relic counter") end),
      M.crossDoor(44, 14, MAP_THAMASA, 40, 32, what .. ": Thamasa's relic shop -> the street", { fight = FIGHT }),
      M.navTo(22, 47, { maxFrames = 12000, playBattles = "tactical", fight = FIGHT, avoid = THAMASA_AVOID }),
      outToWorld("down", what .. ": out of Thamasa by the south edge"),
      board(),
    }) do steps[#steps + 1] = s end
    return M.seqStep(steps)
  end
  -- A monster box (TreasureMonster: "Monster-in-a-box!", EventCmd_8e; a game over when lost, _ca5ea9), from
  -- whichever side of it the party can reach (#487): o = { x, y, bit, form, species, what, avoid = tiles,
  -- heals = the bag's battle heals on top }.  The walk, the arms against the body's absorbs (M.absorbSafeArms),
  -- the heals on top of the bag and care to full, then A on it and its battle played out by the tactical
  -- driver; after it its bit, its battle (the formation, won, said on its own end reading and paid as due) and,
  -- when both of the body's drop slots name one item (MonsterItems +2, +3), that item in the bag are asserted.
  -- o.done(line) gets "<form> won[, item $XX dropped]".
  local function monsterBox(o)
    local n0, drop, had
    local function sureDrop(sp)
      local a = (M.sym("MonsterItems") & 0x3FFFFF) + sp * 4
      local rare, common = M.readRomByte(a + 2), M.readRomByte(a + 3)
      return (rare == common and rare ~= 0xFF) and rare or nil
    end
    return M.lazy(function()
      for _, sd in ipairs({ { 0, 1, "up" }, { -1, 0, "right" }, { 1, 0, "left" }, { 0, -1, "down" } }) do
        if M.bfsReach(nil, nil, nil, LINKS[map()] or {}, o.x + sd[1], o.y + sd[2]) then
          return M.seqStep({
            walk(o.x + sd[1], o.y + sd[2], o.what .. ": beside it", o.avoid),
            M.absorbSafeArms(nil, { o.species }, { tag = "arms for " .. o.what }),
            M.bagArrange(o.heals or { POTION, FENIX, 0xEA, 0xEE, 0xEC, REMEDY, TINCTURE },
              { tag = "bag: the battle heals on top (" .. o.what .. ")" }),
            M.fieldCare({ threshold = 1.0, tag = "before " .. o.what }),
            M.call(function()
              M.assertEq(M.chestOpen(o.bit), false, o.what .. ": its bit " .. o.bit .. " is clear")
              n0 = #M.outcomes
              drop = sureDrop(o.species)
              had = drop and M.invCountOf(drop) or 0
              say("box", o.what .. ": opening")
            end),
            M.faceAndHoldA(sd[3], function() return M.battleLoadStarted() end, 3000,
              o.what .. ": face " .. sd[3] .. ", A (Monster-in-a-box!, EventCmd_8e)"),
            M.release(),
            M.advanceStory(function()
              return M.chestOpen(o.bit) and not M.battleLoadStarted() and settled()
            end, 600000, { playBattles = "tactical", fight = FIGHT }),
            M.call(function()
              M.assertEq(M.chestOpen(o.bit), true, string.format("%d: %s (bit %d) is open", map(), o.what, o.bit))
              local last = M.outcomes[#M.outcomes]
              M.assertEq(#M.outcomes > n0 and (last.form & 0x3FF) == o.form and last.kind == "won", true,
                string.format("%s: its battle (formation %d) was won", o.what, o.form))
              M.assertEq(last.atEnd and last.ok, true, string.format("%s: its battle was judged on its own end "
                .. "reading and paid as due", o.what))
              if drop then
                M.assertEq(M.invCountOf(drop), had + 1, string.format("%s: the bag holds its sure drop, item $%02X "
                  .. "(%d -> %d)", o.what, drop, had, M.invCountOf(drop)))
              end
              local line = string.format("%d won%s", o.form, drop and string.format(", item $%02X dropped", drop) or "")
              if o.done then o.done(line) end
              M.log(string.format("[chest] chest bit %d (%s): OPENED, formation %d won", o.bit, o.what, o.form))
              say("box", o.what .. ": won")
            end),
            M.fieldCare({ threshold = 1.0, tag = "after " .. o.what }),
          })
        end
      end
      error(string.format("[box] %s (%d,%d): no side of it is reachable from (%d,%d)", o.what, o.x, o.y,
        M.fieldX(), M.fieldY()))
    end)
  end
  return {
    map = map, bright = bright, sw = sw, c = c, lv = lv, partyOf = partyOf, settled = settled,
    supplies = supplies, say = say, kitLine = kitLine, walkInto = walkInto, outToWorld = outToWorld,
    enterFrom = enterFrom, board = board, regroup = regroup, liftOff = liftOff, watches = watches,
    walk = walk, chestAt = chestAt, monsterBox = monsterBox, doomLine = doomLine, pace = pace, hunt = hunt, huntLine = huntLine, worldHunt = worldHunt,
    objLine = objLine, worstSteps = worstSteps,
    inParty = inParty, partyCount = partyCount, landNear = landNear, talkNpc = talkNpc,
    pressUp = pressUp, objOn = objOn, kohlingenStop = kohlingenStop, thamasaRelicStop = thamasaRelicStop,
  }
end

-- M.kefkaTowerKit(K, fight): Kefka's Tower's walking pieces, for its legs (docs/design/route-wor-kefka-tower.md
-- sections 1-2), on a worLegKit K (its map, settled and say):
--   links, avoid  the tower's tile events that carry a party, by map ({ x, y, move, tx, ty }: entering (x, y)
--                 moving `move` lands on (tx, ty)), and the tiles a walk never steps on;
--   walk(x, y, what [, arrive])   navLinks over the floor and the links, the avoid tiles kept off;
--   door(x, y, dst, what)         through an exit to map dst; an exit tile the floor's BFS does not enter (334
--                                 (48,36): the doorway's own tile reads impassable) is pressed into from beside;
--   chest(cx, cy, bit, what)      a chest from whichever side of it the party reaches, a line when none is;
--   reachDump(tx, ty, what)       with the global KT_DEBUG (a lab's), the walking party's reach drawn in the log.
-- Ladders (_cc1008.._cc1046): one column carries a party the way it was entered, the column beside it pushes a
-- party entering the wrong way back a tile (avoided).  The six crane tiles of 334 (_cc0fc3/_cc0fd4/_cc0fe5,
-- _ca03ba/_ca03c9/_ca03d8) ride the party out of the tower on A only, so they are walked over (334 (57,44) is the
-- only way down the east side) and no chest or talk is made from one.
function M.kefkaTowerKit(K, fight)
  local T = {}
  T.links = {
    [334] = {
      { 6, 20, "down", 6, 22 }, { 7, 21, "up", 7, 19 }, { 16, 42, "down", 16, 45 }, { 11, 50, "up", 11, 44 },
      { 55, 24, "down", 55, 29 }, { 56, 28, "up", 56, 23 }, { 34, 51, "up", 34, 49 }, { 39, 43, "up", 39, 41 },
    },
    -- the hop at (8,14), entered facing up (_cc1398): a jump through 410 (36,46) to (48,24)
    [410] = { { 8, 14, "up", 48, 24 } },
    -- the climbs (_cc1803 up 2 facing up, _cc1815 down 2 facing down)
    [409] = { { 5, 12, "up", 5, 10 }, { 8, 11, "up", 8, 9 }, { 5, 10, "down", 5, 12 }, { 8, 9, "down", 8, 11 } },
    [355] = { { 64, 10, "up", 64, 8 }, { 64, 8, "down", 64, 10 } },
    [303] = { { 7, 16, "down", 7, 19 }, { 12, 19, "up", 12, 16 } },
    [287] = { { 36, 28, "down", 36, 30 } },
  }
  -- the exits that lead to another part of the same map (route_data's same-map links), entered from any side
  for m, exits in pairs({
    [354] = { { 87, 31, 67, 44 }, { 67, 45, 87, 32 } },
    [338] = { { 5, 52, 58, 33 }, { 58, 34, 5, 54 } },
  }) do
    T.links[m] = T.links[m] or {}
    for _, e in ipairs(exits) do
      for _, d in ipairs({ "up", "down", "left", "right" }) do
        T.links[m][#T.links[m] + 1] = { e[1], e[2], d, e[3], e[4] }
      end
    end
  end
  T.avoid = {
    [334] = { { 6, 21 }, { 7, 20 }, { 16, 44 }, { 11, 45 }, { 55, 28 }, { 56, 24 }, { 34, 50 }, { 39, 42 } },
    [410] = { { 31, 18 } },                          -- Inferno's trigger (_cc1872)
    [303] = { { 7, 18 }, { 12, 17 } },
    [287] = { { 36, 29 } },
  }
  local function L() return T.links[K.map()] or {} end
  -- Inferno's trigger is kept off only while he stands ($00BD, _cc1872): after him the walk west from the save
  -- point crosses it (gen_wor_kt_guardian's first play: "neither the exit (29,28) nor a side of it is reachable
  -- from (37,17)")
  local function A()
    if K.map() == 410 and K.sw(0x00BD) == 1 then return {} end
    return T.avoid[K.map()]
  end
  function T.walk(x, y, what, arrive)
    return M.seqStep({
      M.lazy(function()
        return M.navLinks(x, y, L(), { what = what, maxFrames = 12000, playBattles = "tactical", fight = fight,
          avoid = A(), arrive = arrive })
      end),
      M.call(function() K.say("route", what) end),
    })
  end
  function T.reachDump(tx, ty, what)
    if not rawget(_G, "KT_DEBUG") then return M.call(function() end) end
    return M.call(function()
      local set = {}
      for _, z in ipairs({ false, 0, 1, 2, 3 }) do
        for k in pairs(M.bfsReach(nil, nil, z or nil, L(), nil, nil, A())) do set[k] = true end
      end
      local x0, y0 = M.fieldX(), M.fieldY()
      M.log(string.format("[reach] %s: map %d from (%d,%d), target (%d,%d) %s", what, K.map(), x0, y0, tx, ty,
        set[(ty << 8) | tx] and "REACHED" or "not reached"))
      for y = 0, 63 do
        local row = {}
        for x = 0, 95 do
          row[#row + 1] = (x == x0 and y == y0) and "@" or (x == tx and y == ty) and "X"
            or set[(y << 8) | x] and "#" or "."
        end
        local s = table.concat(row)
        if s:find("[#@X]") then M.log(string.format("[reach] %2d %s", y, s)) end
      end
    end)
  end
  local SIDES = { { 0, 1, "up" }, { -1, 0, "right" }, { 1, 0, "left" }, { 0, -1, "down" } }
  function T.door(x, y, dst, what)
    local function arrived() return K.map() == dst end
    return M.seqStep({
      T.reachDump(x, y, what),
      M.lazy(function()
        if M.bfsReach(nil, nil, nil, L(), x, y, A()) then return T.walk(x, y, what, arrived) end
        for _, o in ipairs(SIDES) do
          if M.bfsReach(nil, nil, nil, L(), x + o[1], y + o[2], A()) then
            return M.seqStep({
              T.walk(x + o[1], y + o[2], what .. ": beside it", arrived),
              M.driveUntil(arrived, 600, { M.hold({ o[3] }), M.waitFrames(2) }, what .. ": pressing " .. o[3]),
              M.release(),
            })
          end
        end
        error(string.format("%s: neither the exit (%d,%d) nor a side of it is reachable from (%d,%d)", what, x, y,
          M.fieldX(), M.fieldY()), 0)
      end),
      M.waitUntil(function() return K.map() == dst and K.settled() end, 1200, what .. ": on map " .. dst, 1),
      M.call(function() K.say("route", what) end),
    })
  end
  -- a boss the party touches (an NPC standing on (x, y) of map mapId): the talk and the fight, until done() reads
  -- true.  A random battle can open on the step the talk takes (gen_wor_kt_atma's first graph play: "battle $1AA
  -- WON ... killed s0:$007 s1:$007 s2:$00D" in place of Atma, the talk's wait satisfied by it), so the talk is made
  -- again while the boss still stands, at most four times.
  -- every member of the given parties (default the walking one) stands: HP above 0, no Wound, Petrify or Zombie
  -- (#513: the care before a statue revives the fallen, and the dress skips a fallen member with a log line, so a
  -- care that could not revive would otherwise meet the boss a member short)
  function T.standing(what, parties)
    return M.call(function()
      local down = {}
      for _, p in ipairs(parties or { M.activeParty() }) do
        for _, ch in ipairs(M.partyRoster(p)) do
          if M.charHp(ch) == 0 or (M.charStatus1(ch) & 0xC2) ~= 0 then
            down[#down + 1] = string.format("%s %d/%d status $%02X", M.SPLIT_NAMES[ch], M.charHp(ch),
              M.charMaxHp(ch), M.charStatus1(ch))
          end
        end
      end
      M.assertEq(#down == 0 and "every member" or table.concat(down, ", "), "every member", what .. ": who stands")
    end)
  end
  function T.touchBoss(x, y, mapId, done, what, bossFight, tries)
    tries = tries or 0
    return M.lazy(function()
      if done() then return M.call(function() K.say("boss", what .. " beaten") end) end
      M.assertEq(tries < 4, true, what .. ": the talk opened its fight within four tries")
      local o = nil
      for ob = 0x10, 0x3F do
        if M.objX(ob) == x and M.objY(ob) == y then o = ob; break end
      end
      M.assertEq(o ~= nil, true, string.format("%s's object stands on %d (%d,%d)", what, mapId, x, y))
      return M.seqStep({
        M.talkToObj(o, what, nil, function() return M.battleLoadStarted() end),
        M.advanceStory(function() return not M.battleLoadStarted() and K.map() == mapId and K.settled() end, 300000,
          { playBattles = "tactical", fight = bossFight }),
        T.touchBoss(x, y, mapId, done, what, bossFight, tries + 1),
      })
    end)
  end
  -- the walking party levels on its lane's own floor before a statue (the owner: the bench levels in the tower): a
  -- lap between the tile it stands on and the first of (x, y-2), (x, y+2), (x-2, y), (x+2, y), then the four
  -- neighbours, that the floor reaches, the walker fighting what comes and the care after each battle, until every
  -- member stands at `level` and none answers opts.also(ch) (a member to level on past, #521: L.5 Doom's fives) (and
  -- opts.min battles are fought; opts.burn battles more once the level stands: a
  -- lab's encounter history), at most opts.cap battles (default 60).  Asserts the level at the end: a lane whose
  -- floor cannot raise the party fails here, not at the statue.  The steps between two battles are bounded by the
  -- map's own rate (K.worstSteps, the hunt's bound: the most steps to a random battle over every encounter counter,
  -- with and without a Charm Bangle; opts.stepCap overrides it, a mutant's lever), and the lap's walk keeps off the
  -- map's push-back tiles (T.avoid) and its exits (M.exitTiles).
  function T.trainLap(what, level, opts)
    opts = opts or {}
    local cap, min, burn = opts.cap or 60, opts.min or 0, opts.burn or 0
    local P, Q, n0, wp = nil, nil, 0, 1
    local function low()
      local t = {}
      for _, ch in ipairs(M.partyRoster(M.activeParty())) do
        if M.readByte(0x1600 + 37 * ch + 8) < level or (opts.also and opts.also(ch)) then
          t[#t + 1] = M.SPLIT_NAMES[ch]
        end
      end
      return t
    end
    local function levels()
      local t = {}
      for _, ch in ipairs(M.partyRoster(M.activeParty())) do
        t[#t + 1] = string.format("%s L%d", M.SPLIT_NAMES[ch], M.readByte(0x1600 + 37 * ch + 8))
      end
      return table.concat(t, ", ")
    end
    return M.seqStep({
      M.call(function()
        local m, x, y = K.map(), M.fieldX(), M.fieldY()
        P, Q, n0, wp = { x, y, m = m }, nil, #M.outcomes, 2
        -- off the lap: the push-back tiles and the map's exits (a lap tile on an exit leaves the map at its first
        -- step: gen_wor_kt_guardian on 292, "lap 292 (81,7) <-> (80,7)", the exit to 334 (6,48), then "navTo: no
        -- path (6,48)->(80,7)")
        P.avoid, P.off = {}, {}
        for _, t in ipairs(A() or {}) do P.avoid[#P.avoid + 1] = t end
        for _, t in ipairs(M.exitTiles(m)) do P.avoid[#P.avoid + 1] = t end
        for _, t in ipairs(P.avoid) do P.off[t[1] .. "," .. t[2]] = true end
        for _, d in ipairs({ { 0, -2 }, { 0, 2 }, { -2, 0 }, { 2, 0 }, { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
          local qx, qy = x + d[1], y + d[2]
          -- bfsReach lets its target stand on an avoided tile, so an avoided candidate is skipped here
          if Q == nil and not P.off[qx .. "," .. qy] and M.bfsReach(nil, nil, nil, L(), qx, qy, P.avoid) then
            Q = { qx, qy }
          end
        end
        -- none of the eight off the exits (292 (81,7): its only orthogonal neighbour the floor reaches is the exit
        -- (80,7)): the nearest tile the floor reaches, off the exits (ties to the smaller y, then the smaller x)
        if Q == nil then
          local best = nil
          for k in pairs(M.bfsReach(nil, nil, nil, L(), nil, nil, P.avoid)) do
            local qx, qy = k & 0xFF, (k >> 8) & 0xFF
            local d = math.abs(qx - x) + math.abs(qy - y)
            if d > 0 and not P.off[qx .. "," .. qy] and (best == nil or d < best[3]
                or (d == best[3] and (qy < best[2] or (qy == best[2] and qx < best[1])))) then
              best = { qx, qy, d }
            end
          end
          if best then Q = { best[1], best[2] } end
        end
        M.assertEq(Q ~= nil, true, string.format("%s: a lap tile the floor reaches from %d (%d,%d)", what, m, x, y))
        P.cap = opts.stepCap or K.worstSteps(m)
        M.assertEq(P.cap ~= nil, true, string.format("%s: map %d rolls random battles", what, m))
        K.say("train", string.format("%s: lap %d (%d,%d) <-> (%d,%d) until L%d (at least %d, at most %d battles, %d "
          .. "more once there; a battle within %d steps): %s", what, m, x, y, Q[1], Q[2], level, min, cap, burn, P.cap,
          levels()))
      end),
      M.driveUntil(function()
        local calm = not M.battleLoadStarted() and M.hasControl() and M.tileAligned()
        local n = #M.outcomes - n0
        if P.at == nil and n >= min and #low() == 0 then P.at = n end
        return calm and ((P.at ~= nil and n >= P.at + burn) or n >= cap)
      end, 6000000, {
        -- a lap of two tiles with no encounter repeats the last lap's frames, and the no-progress watchdog reads
        -- novelty (the hunt's rule, K.hunt): declared per step, and the steps between two battles bounded (a seed
        -- shift does not re-draw encounters: gen_wor_kt_doom's first play tripped the watchdog 2,300 frames into
        -- a dry stretch, the same one at every retry)
        M.call(function()
          if #M.outcomes ~= (P.seen or -1) then P.seen, P.steps = #M.outcomes, 0 end
          M.assertEq(P.steps < P.cap, true, string.format("%s: a random battle within %d steps of the lap (%d since "
            .. "the last)", what, P.cap, P.steps))
          M.watchQuiet(600, P.quietSaid == nil and "the lap walks the same two tiles" or nil)
          P.quietSaid = true
        end),
        -- (opts.fleeSpecies: navTo's, the formations the lap runs from)
        M.navTo(function() return (wp == 1 and P or Q)[1] end, function() return (wp == 1 and P or Q)[2] end,
          { maxFrames = 20000, playBattles = "tactical", fight = fight, avoid = function() return P.avoid end,
            fleeSpecies = opts.fleeSpecies }),
        M.call(function()
          M.assertEq(K.map(), P.m, what .. ": the lap stays on its map")
          wp = wp % 2 + 1
          P.steps = (P.steps or 0) + 1
        end),
        M.cond(function() return not M.battleLoadStarted() end, { M.fieldCare({ tag = "care on the lap" }),
          -- opts.between: the caller's step after the care (gen_wor_kt_guardian: a death guard onto a member a
          -- battle left at L.5 Doom's five)
          opts.between and M.lazy(opts.between) or M.call(function() end) }, {}),
      }, what),
      M.call(function()
        K.say("train", string.format("%s: after %d battles: %s", what, #M.outcomes - n0, levels()))
        M.assertEq(#low(), 0, string.format("%s: every member at L%d within %d battles (below: %s)", what, level, cap,
          table.concat(low(), ", ")))
      end),
    })
  end
  -- required: the leg needs this chest (an assertion when no side of it is reachable); an optional chest logs it
  function T.chest(cx, cy, bit, what, required)
    return M.lazy(function()
      if M.chestOpen(bit) then return M.logStep(string.format("[chest] %s: already open", what)) end
      for _, o in ipairs(SIDES) do
        if M.bfsReach(nil, nil, nil, L(), cx + o[1], cy + o[2], A()) then
          return M.seqStep({
            T.walk(cx + o[1], cy + o[2], what .. ": beside it"),
            M.openChest({ stand = { cx + o[1], cy + o[2] }, face = o[3], bit = bit, what = what,
              nav = { fight = fight, playBattles = "tactical" } }),
          })
        end
      end
      if required then
        error(string.format("[chest] %s (%d,%d): the leg requires it, and no side of it is reachable from (%d,%d)",
          what, cx, cy, M.fieldX(), M.fieldY()), 0)
      end
      return M.logStep(string.format("[chest] %s (%d,%d): no side of it is reachable from (%d,%d)", what, cx, cy,
        M.fieldX(), M.fieldY()))
    end)
  end
  return T
end

-- M.touchWanderer(o, maxFrames, what): (gen_wor_ancient's, moved here for battle_bluedrgn) walk to a wandering object
-- (the Blue Dragon) and touch it (A, facing it, from a neighbouring tile) until its battle opens: each
-- aligned frame the way to a tile beside it is planned again from its live tile; when no tile beside it can be
-- reached (it stands in a nook), the party waits on the reachable tile nearest it until it steps out
function M.touchWanderer(o, maxFrames, what)
  local ph, said = 0, -1000
  return M.withReset(M.driveUntil(function() return M.battleLoadStarted() end, maxFrames, {
    M.call(function()
      ph = (ph + 1) % 8
      if M.dialogWaiting() then M.setPad(ph < 4 and { "a" } or {}); return end
      if not (M.hasControl() and M.tileAligned()) then M.setPad({}); return end
      local ox, oy, px, py = M.objX(o), M.objY(o), M.fieldX(), M.fieldY()
      local dx, dy = ox - px, oy - py
      if M.frame - said >= 240 then
        said = M.frame
        M.log(string.format("[dragon] %s: f%d it stands at (%d,%d), the party at (%d,%d)", what, M.frame, ox, oy, px, py))
      end
      if math.abs(dx) + math.abs(dy) == 1 then
        local dir = dx == 1 and "right" or dx == -1 and "left" or dy == 1 and "down" or "up"
        M.setPad(ph < 4 and { "a", dir } or { dir })
        return
      end
      local best
      for _, n in ipairs({ { ox, oy + 1 }, { ox - 1, oy }, { ox + 1, oy }, { ox, oy - 1 } }) do
        local p = M.bfsPath(n[1], n[2])
        if p and (best == nil or #p < #best) then best = p end
      end
      if best == nil then
        local reach, bt, bd, bk = M.bfsReach(nil, nil, nil, {}), nil, 1e9, nil
        for k in pairs(reach) do
          local x, y = k & 0xFF, k >> 8
          local d = math.abs(x - ox) + math.abs(y - oy)
          -- a tie goes to the smaller y, then x (k = y << 8 | x), not to pairs()'s order
          if d < bd or (d == bd and k < bk) then bt, bd, bk = { x, y }, d, k end
        end
        if bt and not (bt[1] == px and bt[2] == py) then best = M.bfsPath(bt[1], bt[2]) end
      end
      if best and #best > 0 then M.setPad({ [M.movePress(best[1])] = true }) else M.setPad({}) end
    end),
  }, what), function() ph, said = 0, -1000 end)
end
