-- @suite savestate=thamasa_night
-- field_zombiecure.lua -- #190: field care cures Zombie with a Revivify.
--
-- Zombie ($02 in status 1) persists out of battle and Remedy's mask leaves
-- it (item.asm @8bb2: $65), and CARE_STATUS_CURES had no row for it, so a
-- zombied member walked from care stop to care stop untouched and into the
-- next fight attacking the party; the Vector crash site's fight driver then
-- spent eight Fenix Downs on two of them that never raised (#220).  The row
-- is Revivify, and the status pass now skips only the dead, which is
-- CheckCanUseItem's own shape: the wound branch takes a Fenix Down and
-- nothing else, every other cure item checks its own bit (item.asm
-- @8b8e-@8bbb), and the $C2 mask belongs to the heals (@8bc4).  The old
-- pass skipped every $C2 member, so its petrify row could never fire
-- either; branch C is that row, now live.
--
-- The fixture is thamasa_night: the world tile outside Thamasa, TERRA LOCKE
-- SHADOW, and two Revivifies already in the bag (the route never bought
-- one and no care stop ever reached for one).
--
-- WHAT IS STAGED, AND IT IS ONE BYTE.  A Zombie is a monster special's roll
-- (special $41, monster_prop.dat +$1F: Orog, Osteosaur, FossilFang,
-- Bloompire, Ogor, Zombone, Exoray, Uroburos, Wizard, Black Drgn,
-- Necromancr, Tiger, Hidonite; of the 164 field maps the seeded route
-- walked, only the Sealed Gate cave's 384 and 385 pool one, Zombone); it
-- cannot be had on cue, and no shipped fixture carries one because the
-- exit contract refuses it (M.standing).  The bit is written onto LOCKE's
-- status 1 once per branch, from the boot snapshot, and nothing else in
-- this file writes emulated state: the plan, the menu walk, the item's
-- acceptance, the bag delta and the cleared bit are the game's, read back.
--
-- The branches, each from the snapshot:
--   A. Zombie, Revivify in the bag: the visit plans "cure zombie" for LOCKE
--      before anything else, the game accepts the Revivify, the bit clears,
--      the bag drops by one, and no Fenix Down moves.
--   B. Zombie, the Revivifies reserved away (opts.reserve): nothing is
--      spent, the bit stays, and the roster line names the cure the bag
--      would not offer -- a zombie is never a Fenix Down's business.
--   C. Petrify, Soft in the bag: the petrify row fires the same way.
--   D. Zombie at 0 HP, the shape a battle leaves it in (measured north of
--      Tzen: a Bloompire's Energy Sap left `c6 0/1396 hp status1=02`, no
--      Wound bit, and the old care took the 0 HP for dead, planned a Fenix
--      Down the game refused and walked on with the zombie --
--      build/attempts/wt/wor-edgar/leg1/var1/k5_s0.log): the visit cures it
--      with a Revivify and plans no revive.  Two more staged bytes, the HP
--      word, in the same quarantine.
--   E. Poison, every Antidote and Remedy reserved away (opts.reserve, the shape a split bag's other parties' shares
--      take, #521): the visit cures it past the reserve ("cure poison (past the reserve)"), the bit clears and one
--      of them is spent, where the care before #521 planned nothing and the member walked on draining.
--   F. B's Zombie with no option set (#565): the bag will give no cure, so the visit pitches a Tent, whose rest
--      clears it; no Revivify and no Fenix Down moves.
local H = dofile("tools/tests/lib/ot6.lua")

local LOCKE = 0x01
local REVIVIFY, SOFT, FENIX, ANTIDOTE, REMEDY = 0xF1, 0xF4, 0xF0, 0xF2, 0xF5
local ZOMBIE, PETRIFY, POISON = 0x02, 0x40, 0x04
local TENT = 0xF7

-- every line the lib logs, for assertions on what the visit said
local lines = {}
local rawLog = H.log
H.log = function(msg)
  lines[#lines + 1] = tostring(msg)
  return rawLog(msg)
end
local function said(pat)
  for _, l in ipairs(lines) do if l:find(pat, 1, true) then return true end end
  return false
end
local function forget() lines = {} end

local function statusAddr(c) return 0x1600 + 37 * c + 20 end
local function hpAddr(c) return 0x1600 + 37 * c + 9 end

-- the one staged byte: `bit` onto LOCKE's status 1
local function stage(bit, what)
  return H.call(function()
    local st = H.charStatus1(LOCKE)
    H.assertEq(st & bit, 0, what .. ": LOCKE does not carry the bit before the write")
    H.writeByte(statusAddr(LOCKE), st | bit)
    H.assertEq(H.charStatus1(LOCKE), st | bit, what .. ": the bit is set")
    H.log(string.format("[%s] staged: char %d status1 %02X -> %02X", what,
      LOCKE, st, H.charStatus1(LOCKE)))
  end)
end

local blob, req, before
local function remember()
  return H.call(function()
    before = { revivify = H.invCountOf(REVIVIFY), soft = H.invCountOf(SOFT),
               fenix = H.invCountOf(FENIX), hp = H.charHp(LOCKE) }
    forget()
  end)
end
local function reload(what)
  return H.cond(function() return true end, {
    H.call(function() req = H.requestLoadState(blob) end),
    H.waitFrames(2),
    H.call(function() H.checkReq(req, what) end),
  })
end
local RESERVE_B = {}   -- filled once the bag is read: every Revivify held back
local RESERVE_E = {}   -- every Antidote and Remedy held back

-- (whole, DECLARED: the party begins with full HP and MP and no status, whatever its play left; #569)

H.run({ whole = function(a, v) H.writeByte(a, v) end, maxFrames = 60000 }, {
  H.loadState("build/states/thamasa_night.mss.lua"),
  H.waitFrames(30),
  H.call(function()
    H.assertEq(H.worldMode(), true, "booted on the world map outside Thamasa")
    H.assertEq(H.worldX(), 249, "world x")
    H.assertEq(H.worldY(), 128, "world y")
    H.assertEq(H.invCountOf(REVIVIFY) >= 1, true, "Revivify in the bag")
    H.assertEq(H.invCountOf(SOFT) >= 1, true, "Soft in the bag")
    H.assertEq(H.invCountOf(TENT) >= 1, true, "Tent in the bag")
    for _, c in ipairs(H.partyMembers()) do
      H.assertEq(H.charStatus1(c) & (ZOMBIE | PETRIFY), 0,
        string.format("char %d carries neither bit at boot", c))
    end
    RESERVE_B[REVIVIFY] = H.invCountOf(REVIVIFY)
    H.assertEq(H.invCountOf(ANTIDOTE) + H.invCountOf(REMEDY) >= 1, true, "an Antidote or a Remedy in the bag")
    RESERVE_E[ANTIDOTE], RESERVE_E[REMEDY] = H.invCountOf(ANTIDOTE), H.invCountOf(REMEDY)
    H.log(string.format("[boot] revivify=%d soft=%d fenix=%d", H.invCountOf(REVIVIFY),
      H.invCountOf(SOFT), H.invCountOf(FENIX)))
    req = H.requestSaveState()
  end),
  H.waitFrames(2),
  H.call(function() H.checkReq(req, "boot snapshot"); blob = req.blob end),

  -- A
  stage(ZOMBIE, "A"),
  remember(),
  H.fieldCare({ tag = "A" }),
  H.call(function()
    H.assertEq(said("[A] plan: cure zombie char 1 with $F1"), true,
      "A: the visit plans the cure")
    H.assertEq(said("[A] used $F1 on char 1"), true,
      "A: the game accepted the Revivify")
    H.assertEq(H.charStatus1(LOCKE) & ZOMBIE, 0, "A: the Zombie bit is cleared")
    H.assertEq(H.invCountOf(REVIVIFY), before.revivify - 1, "A: one Revivify spent")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "A: no Fenix Down spent")
    H.assertEq(said("[A] plan: revive"), false, "A: no revive was planned")
    H.log(string.format("[A] LOCKE %d -> %d hp across the cure", before.hp, H.charHp(LOCKE)))
  end),

  -- B
  reload("boot snapshot reload for B"),
  stage(ZOMBIE, "B"),
  remember(),
  -- (statusTent off: since v0.58 care pitches a Tent for a Zombie the bag cannot cure, #565; B is the reserve's rule)
  H.fieldCare({ tag = "B", reserve = RESERVE_B, statusTent = false }),
  H.call(function()
    H.assertEq(said("[B] plan:"), false, "B: nothing planned")
    H.assertEq(said(string.format("zombie: revivify %d in the bag, floor %d",
      before.revivify, before.revivify)), true,
      "B: the roster names the cure the bag would not offer")
    H.assertEq(H.charStatus1(LOCKE) & ZOMBIE, ZOMBIE, "B: the Zombie bit stays")
    H.assertEq(H.invCountOf(REVIVIFY), before.revivify, "B: no Revivify spent")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "B: no Fenix Down spent")
  end),

  -- C
  reload("boot snapshot reload for C"),
  stage(PETRIFY, "C"),
  remember(),
  H.fieldCare({ tag = "C" }),
  H.call(function()
    H.assertEq(said("[C] plan: cure petrify char 1 with $F4"), true,
      "C: the visit plans the cure")
    H.assertEq(said("[C] used $F4 on char 1"), true, "C: the game accepted the Soft")
    H.assertEq(H.charStatus1(LOCKE) & PETRIFY, 0, "C: the Petrify bit is cleared")
    H.assertEq(H.invCountOf(SOFT), before.soft - 1, "C: one Soft spent")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "C: no Fenix Down spent")
  end),

  -- D
  reload("boot snapshot reload for D"),
  stage(ZOMBIE, "D"),
  H.call(function()
    H.writeByte(hpAddr(LOCKE), 0)
    H.writeByte(hpAddr(LOCKE) + 1, 0)
    H.assertEq(H.charHp(LOCKE), 0, "D: LOCKE reads 0 HP")
    H.assertEq(H.charStatus1(LOCKE) & 0x80, 0, "D: no Wound bit")
    H.log(string.format("[D] staged: char %d at 0 HP, status1 %02X", LOCKE, H.charStatus1(LOCKE)))
  end),
  remember(),
  H.fieldCare({ tag = "D" }),
  H.call(function()
    H.assertEq(said("[D] plan: cure zombie char 1 with $F1"), true,
      "D: the visit plans the Revivify for the zombie at 0 HP")
    H.assertEq(said("[D] used $F1 on char 1"), true, "D: the game accepted the Revivify")
    H.assertEq(said("[D] plan: revive"), false, "D: no Fenix Down planned for a zombie")
    H.assertEq(H.charStatus1(LOCKE) & ZOMBIE, 0, "D: the Zombie bit is cleared")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "D: no Fenix Down spent")
    H.log(string.format("[D] LOCKE 0 -> %d hp across the cure", H.charHp(LOCKE)))
  end),

  -- E
  reload("boot snapshot reload for E"),
  stage(POISON, "E"),
  remember(),
  H.call(function() before.cures = H.invCountOf(ANTIDOTE) + H.invCountOf(REMEDY) end),
  H.fieldCare({ tag = "E", reserve = RESERVE_E }),
  H.call(function()
    H.assertEq(said("[E] plan: cure poison (past the reserve) char 1"), true,
      "E: the visit cures the poison past the reserve")
    H.assertEq(H.charStatus1(LOCKE) & POISON, 0, "E: the Poison bit is cleared")
    H.assertEq(H.invCountOf(ANTIDOTE) + H.invCountOf(REMEDY), before.cures - 1, "E: one Antidote or Remedy spent")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "E: no Fenix Down spent")
  end),

  -- F
  reload("boot snapshot reload for F"),
  stage(ZOMBIE, "F"),
  remember(),
  H.call(function() before.tent = H.invCountOf(TENT) end),
  H.fieldCare({ tag = "F", reserve = RESERVE_B }),
  H.call(function()
    H.assertEq(said("char 1 carries status1 $02 and the bag has no cure for it"), true,
      "F: the visit pitches a Tent for the Zombie, by default")
    H.assertEq(H.charStatus1(LOCKE) & ZOMBIE, 0, "F: the Zombie bit is cleared")
    H.assertEq(H.invCountOf(TENT), before.tent - 1, "F: one Tent spent")
    H.assertEq(H.invCountOf(REVIVIFY), before.revivify, "F: no Revivify spent")
    H.assertEq(H.invCountOf(FENIX), before.fenix, "F: no Fenix Down spent")
  end),
})
