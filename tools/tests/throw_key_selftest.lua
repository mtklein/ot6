-- @manual standalone: lua tools/tests/throw_key_selftest.lua
-- throw_key_selftest.lua -- what the fight driver throws as a key (#565, M.throwKeyPick): a star or a skean that answers
-- a body's revealed cells, against hand-built bags.  Pure function, no ROM, no emulator, no gameplay claim (the played
-- evidence is the Tower's legs, build/attempts/wt/v058-tests/).  Every check runs twice: against the lib as it is (it
-- must hold) and against a mutant of the function's own source, one edit, under which it must fail.
emu = {
  eventType = { inputPolled = 1, startFrame = 2 },
  callbackType = { exec = 1, read = 2, write = 3 },
  memType = { snesWorkRam = 1, snesPrgRom = 2 },
  addEventCallback = function() return 1 end,
  removeEventCallback = function() end,
  addMemoryCallback = function() return 1 end,
  read = function() return 0 end,
  readWord = function() return 0 end,
  write = function() end,
  writeWord = function() end,
  setInput = function() end,
  getState = function() return {} end,
  getMemorySize = function() return 0 end,
}
OT6_SYMS = setmetatable({}, { __index = function() return 0 end })
local rawPrint = print
print = function() end
local f = assert(io.open("tools/tests/lib/ot6.lua", "rb"))
local lib = f:read("a")
f:close()
local H = dofile("tools/tests/lib/ot6.lua")
local a = assert(lib:find("\nfunction M.throwKeyPick(", 1, true), "M.throwKeyPick in the lib")
local src = lib:sub(a + 1, lib:find("\nend\n", a, true) + 4)

local RANGED, FIRE, SWORD = 0x08, 0x01, 0x10
local STAR = { id = 0x41, price = 30, sold = true, spare = true, class = RANGED, elem = 0 }
local NINJA = { id = 0x42, price = 500, sold = true, spare = true, class = RANGED, elem = 0 }
local SKEAN = { id = 0xAB, price = 500, sold = true, spare = true, class = RANGED, elem = FIRE }
local function with(t, k, v)
  local o = {}
  for i, x in pairs(t) do o[i] = x end
  o[k] = v
  return o
end
local n = 0
local function check(what, from, to, o, want)
  n = n + 1
  assert(H.throwKeyPick(o) == want, string.format("%s: got %s, want %s", what, tostring(H.throwKeyPick(o)), tostring(want)))
  local i, j = src:find(from, 1, true)
  assert(i and not src:find(from, j + 1, true), what .. ": the mutant's text occurs once")
  local M = {}
  assert(load("local M = ...\n" .. src:sub(1, i - 1) .. to .. src:sub(j + 1)))(M)
  assert(M.throwKeyPick(o) ~= want, what .. ": the mutant must fail")
end
check("a revealed Ranged takes the cheapest star", "it.price < best.price", "it.price > best.price",
  { items = { SKEAN, NINJA, STAR }, rvClass = RANGED, rvElem = 0, random = false, gil = 100000 }, 0x41)
check("an unrevealed weakness is no key", "(it.class & o.rvClass) ~= 0", "true",
  { items = { STAR, SKEAN }, rvClass = SWORD, rvElem = 0, random = false, gil = 100000 }, nil)
check("a revealed element takes the skean", "(it.elem & o.rvElem) ~= 0", "false",
  { items = { STAR, SKEAN }, rvClass = 0, rvElem = FIRE, random = false, gil = 100000 }, 0xAB)
check("nothing below the bag's reserve", "it.spare and", "",
  { items = { with(STAR, "spare", false), NINJA }, rvClass = RANGED, rvElem = 0, random = false, gil = 100000 }, 0x42)
check("nothing no shop sells", "it.sold and", "",
  { items = { with(STAR, "sold", false), NINJA }, rvClass = RANGED, rvElem = 0, random = false, gil = 100000 }, 0x42)
check("a dear one is kept from a random battle", "not o.random or", "true or",
  { items = { NINJA }, rvClass = RANGED, rvElem = 0, random = true, gil = 20000 }, nil)
check("and thrown at a boss whatever the purse", "not o.random or", "",
  { items = { NINJA }, rvClass = RANGED, rvElem = 0, random = false, gil = 20000 }, 0x42)
local CHEAP = with(SKEAN, "price", 400)
check("a skean the body absorbs is no key, whatever its class", "(it.elem & (o.absorb or 0)) == 0", "true",
  { items = { CHEAP, NINJA }, rvClass = RANGED, rvElem = 0, absorb = FIRE, null = 0, random = false, gil = 100000 }, 0x42)
check("nor one it nulls", "(it.elem & (o.null or 0)) ~= it.elem", "true",
  { items = { CHEAP, NINJA }, rvClass = RANGED, rvElem = 0, absorb = 0, null = FIRE, random = false, gil = 100000 }, 0x42)
print = rawPrint
print(string.format("throw_key_selftest: %d checks, each with its mutant red", n))
