-- gen_wob_opera_gameover.lua -- a branch beside the Opera (coverage-v064 gap 8): boot `opera_stage` and miss the
-- aria four times, each a different way, until the Impresario gives up.  Miss 1: the first lyric wrong; miss 2:
-- the first right, the second wrong; miss 3: two right, the third wrong (each "Something's wrong...eh? Oops...
-- sorry!", the reset to the world map below the opera house, and the retry: back in, the IMPRESARIO's "3 more
-- chances" / "2 more chances" / "1 more chance", the intro, backstage, the stage, CELES).  Miss 4: the lyrics
-- right, then the dance's clock (timer 0, _cabd21) left to run out, standing at the basin's foot; with
-- $0115 set, _cabdba loads map 3 for the verdict ("You don't have enough acting ability to convince your own
-- mama!") and calls GameOver (map 5, then restore_save).  The run shoots every screen on the way and saves its
-- state on whatever the game shows after the game over.  No leg boots it.  The navigation is
-- gen_wob_opera_miss's (gen_opera2..5's).

local H = dofile("tools/tests/lib/ot6.lua")
local function map() return H.mapId() & 0x1ff end
local function bright() return emu.getState()["ppu.screenBrightness"] or 0 end
local function sw(id) return (H.readByte(0x1E80 + math.floor(id/8)) >> (id%8)) & 1 end
local function facing() return H.readByte(0x087f + H.readWord(0x0803)) end
local function menuOpen() return H.readByte(0x0059) ~= 0 end
local function settled()
  return H.hasControl() and H.tileAligned() and bright()>=15
     and not H.dialogWaiting() and not H.battleLoadStarted() and not H.worldMode()
end
local STRIDE=0x29
local function ovis(i) return H.readByte(0x0867 + i*STRIDE) end
local function ox(i) return H.readWord(0x086a + i*STRIDE) >> 4 end
local function oy(i) return H.readWord(0x086d + i*STRIDE) >> 4 end
local DELTA={up={0,-1},down={0,1},left={-1,0},right={1,0},upright={1,-1},upleft={-1,-1},downright={1,1},downleft={-1,1}}
local MOVES={"up","upleft","upright","left","right","downleft","downright","down"}
local function key(x,y) return y*256+x end
local function dumpsw(tag)
  H.log(string.format("[%s] f%d map=%d (%d,%d) world=%s | 55=%d 56=%d 57=%d 111=%d 113=%d 114=%d 115=%d",
    tag, H.frame, map(), H.fieldX(), H.fieldY(), tostring(H.worldMode()),
    sw(0x0055), sw(0x0056), sw(0x0057), sw(0x0111), sw(0x0113), sw(0x0114), sw(0x0115)))
end

-- ride a cutscene (gen_opera3_backstage's rider): edge-A through dialog, START through a menu, A/START on a
-- control-less stall
local function rideOpen(pred, maxFrames, what)
  local aPh,sPh,stallN,lx,ly = 0,0,0,-1,-1
  return H.driveUntil(function() local d=pred(); if d then H.setPad({}) end; return d end,
    maxFrames, { H.call(function()
      aPh=(aPh+1)%8; sPh=(sPh+1)%16
      local x,y=H.fieldX(),H.fieldY(); local moving=(x~=lx or y~=ly); lx,ly=x,y
      if H.battleLoadStarted() then stallN=0; H.setPad(aPh<4 and {"a"} or {}); return end
      if menuOpen() then stallN=0; H.setPad(sPh<6 and {"start"} or {}); return end
      if H.dialogWaiting() then stallN=0; H.setPad(aPh<4 and {"a"} or {}); return end
      if not moving and not H.hasControl() then stallN=stallN+1 else stallN=0 end
      if stallN>=180 then
        if (aPh%2)==0 then H.setPad(aPh<4 and {"a"} or {}) else H.setPad(sPh<6 and {"start"} or {}) end
        return
      end
      H.setPad({})
    end) }, what)
end

-- wait (hands off) for the next dialog that waits on a press, then shoot it once its text is drawn
local function shootDialog(tag, maxFrames)
  return H.seqStep({
    H.driveUntil(function() return H.dialogWaiting() end, maxFrames, { H.call(function() H.setPad({}) end) }, tag),
    H.waitFrames(20),
    H.call(function() dumpsw(tag); H.screenshot(tag) end),
  })
end

local function toDoor(tx,ty,bumpDir,destMap,what)
  return H.seqStep({
    H.navTo(tx, ty, { maxFrames=24000, playBattles="tactical", arrive=function() return map()==destMap end }),
    (function() local hb=0
      return H.driveUntil(function() return map()==destMap end, 4000, {
        H.call(function() hb=hb+1
          if H.battleLoadStarted() then H.setPad(hb%8<4 and {"a"} or {}); return end
          if H.dialogWaiting() then H.setPad(hb%8<4 and {"a"} or {}); return end
          if not H.hasControl() then H.setPad({}); return end
          if hb%16<10 then H.setPad({[bumpDir]=true}) elseif hb%16<13 then H.setPad({"a"}) else H.setPad({}) end
        end) }, what) end)(),
    H.waitUntil(function() return map()==destMap and settled() end, 3000, what.." settled", 5),
    H.waitFrames(60),
  })
end

-- an aria fork, steered to idx (gen_opera5_dance's)
local function ariaFork(idx, what)
  return H.dialogChoice(idx, {
    ready = "count", on = 3, maxFrames = 15000, what = what, tag = what,
    done = function(c)
      if c.resolved >= 1 and not H.dialogWaiting() then return true end
      return sw(0x0111)==1 or (map()~=236 and map()~=238)
    end,
    idle = function(ph) H.setPad(ph<4 and {"a"} or {}) end,
  })
end

-- the miss: after a wrong lyric, the "Oops" dialog, the reset, and the world map below the opera house
local function rideMiss(n, tag)
  return H.seqStep({
    shootDialog(tag .. "_oops", 3000),
    rideOpen(function() return H.worldMode() and H.worldHasControl() and H.worldAligned() and bright()>=15 end,
      20000, "miss " .. n .. " -> the world map"),
    H.waitFrames(30),
    H.call(function()
      dumpsw("MISS " .. n)
      H.screenshot(tag .. "_world")
      H.assertEq(H.worldMode(), true, "miss " .. n .. ": put out on the world map")
      H.assertEq(H.worldX()==45 and H.worldY()==155, true, "miss " .. n .. ": below the opera house (45,155)")
      H.assertEq(sw(0x0111), 0, "the aria is not solved")
      H.assertEq(sw(0x0056), 0, "$0056 cleared by the reset")
      H.assertEq(sw(0x0113), 1, "$0113 SET (a miss counted)")
      H.assertEq(sw(0x0114), n >= 2 and 1 or 0, "$0114 after miss " .. n)
      H.assertEq(sw(0x0115), n >= 3 and 1 or 0, "$0115 after miss " .. n)
    end),
  })
end

-- the retry: back into the house, the IMPRESARIO's "N more chances", the intro, backstage, the stage, CELES
local function retryToStage(n, tag)
  return H.seqStep({
    (function() local hb=0
      return H.driveUntil(function() return not H.worldMode() and map()==237 end, 4000, {
        H.call(function() hb=hb+1
          if H.battleLoadStarted() then H.setPad(hb%8<4 and {"a"} or {}); return end
          if not H.worldHasControl() then H.setPad({}); return end
          H.setPad(hb%16<10 and { up=true } or {}) end) }, "into the opera house (map 237)") end)(),
    H.waitUntil(function() return map()==237 and settled() end, 2400, "opera foyer control", 5),
    H.waitFrames(60),
    H.call(function() dumpsw("[237 retry " .. n .. "]") end),
    H.navTo(60, 49, { maxFrames=9000, playBattles="tactical" }),
    H.hold({"up"}), H.waitFrames(8), H.release(), H.waitFrames(6),
    H.call(function()
      H.assertEq(H.fieldX()==60 and H.fieldY()==49, true, "below the IMPRESARIO (60,49)")
    end),
    (function() local aPh=0
      return H.driveUntil(function() return H.dialogWaiting() end, 4000, {
        H.call(function() aPh=(aPh+1)%8; H.setPad(aPh<4 and {"a","up"} or {}) end) }, "talk the IMPRESARIO") end)(),
    H.release(), H.waitFrames(20),
    H.call(function() dumpsw(tag .. "_impresario"); H.screenshot(tag .. "_impresario") end),
    (function() local calm,last=0,-1
      return rideOpen(function()
        if map()~=last then last=map(); H.log(string.format("[intro %d] f%d -> map %d (%d,%d) $0055=%d", n, H.frame,
          map(), H.fieldX(), H.fieldY(), sw(0x0055))) end
        local ok = settled() and map()~=237
        calm = ok and calm+1 or 0
        return calm>=30
      end, 90000, "ride the intro to backstage control (retry " .. n .. ")")
    end)(),
    H.waitUntil(function() return map()==234 and settled() end, 4000, "backstage control", 5),
    H.waitFrames(60),
    H.call(function()
      H.assertEq(map(), 234, "backstage on map 234 (theater)")
      H.assertEq(sw(0x0055), 1, "$0055 SET -- the performance underway again")
      dumpsw("backstage " .. n)
    end),
    toDoor(25, 49, "down", 237, "234(25,49) -> 237"),
    toDoor(82, 32, "up", 238, "237(82,32) -> 238 stage"),
    H.navTo(99, 21, { maxFrames=12000, playBattles="tactical" }),
    (function() local hb=0
      return H.driveUntil(function() return sw(0x0056)==1 or H.dialogWaiting() end, 4000, {
        H.call(function() hb=hb+1
          if H.dialogWaiting() then H.setPad(hb%8<4 and {"a"} or {}); return end
          if not H.hasControl() then H.setPad({}); return end
          if hb%12<6 then H.setPad({"up","a"}) else H.setPad({}) end
        end) }, "talk CELES -> $0056=1") end)(),
    (function() local hb=0
      return H.driveUntil(function() return sw(0x0056)==1 and settled() end, 8000, {
        H.call(function() hb=hb+1
          if H.dialogWaiting() then H.setPad(hb%8<4 and {"a"} or {}); return end
          H.setPad({})
        end) }, "settle after CELES") end)(),
    H.waitFrames(30),
    H.call(function()
      H.assertEq(map(), 238, "on the stage (map 238)")
      H.assertEq(sw(0x0056), 1, "$0056 SET -- the aria armed again")
      H.assertEq(sw(0x0111), 0, "$0111 CLEAR")
      dumpsw("stage " .. n)
    end),
  })
end

-- the aria's start: the trigger {97,7} -> map 236
local function toAria()
  return H.seqStep({
    H.navTo(97, 7, { maxFrames=8000, playBattles="tactical", arrive=function() return map()~=238 end }),
    H.waitUntil(function() return map()==236 end, 6000, "aria loads map 236", 10),
  })
end

-- the flower dance, as gen_opera5_dance dances it
local function activeObjs()
  local t={}
  for i=0,31 do
    local x,y=ox(i),oy(i)
    if i~=6 and (ovis(i)&0x80)~=0 and x>=3 and x<=16 and y>=5 and y<=28 then t[#t+1]={i=i,x=x,y=y} end
  end
  return t
end
local function corridor(TBL, tx, ty, maxF, doneFn, what)
  local hb=0
  return H.driveUntil(function()
    if doneFn and doneFn() then return true end
    return H.fieldX()==tx and H.fieldY()==ty and H.hasControl() and H.tileAligned()
  end, maxF, { H.call(function() hb=hb+1
    if hb%120==0 then dumpsw("["..what.."]") end
    if H.battleLoadStarted() then H.setPad(hb%8<4 and {"a"} or {}); return end
    if H.dialogWaiting() then H.setPad(hb%8<4 and {"a"} or {}); return end
    if not H.hasControl() then H.setPad({}); return end
    if not H.tileAligned() then H.setPad({}); return end
    local x,y=H.fieldX(),H.fieldY()
    for _,mv in ipairs(TBL[key(x,y)] or {}) do
      if H.canStep(x,y,mv) then H.setPad({[H.movePress(mv)]=true}); return end
    end
    H.setPad({})
  end) }, what)
end
local function waltz(maxF)
  local ph,hb=0,0
  return H.driveUntil(function() return sw(0x0057)==1 or sw(0x0111)==1 or map()~=236 end, maxF, {
    H.call(function() ph=(ph+1)%6; hb=hb+1
      if hb%120==0 then dumpsw("[waltz]") end
      if H.dialogWaiting() then H.setPad(ph<3 and {"a"} or {}); return end
      if not H.hasControl() then H.setPad({}); return end
      if not H.tileAligned() then H.setPad({}); return end
      local x,y=H.fieldX(),H.fieldY()
      local objs=activeObjs()
      if #objs>0 then
        local best,bd=nil,1e9
        for _,o in ipairs(objs) do local d=math.abs(o.x-x)+math.abs(o.y-y); if d<bd then bd=d; best=o end end
        if bd<=1 then
          local dx,dy=best.x-x,best.y-y
          local fdir=(math.abs(dx)>=math.abs(dy)) and (dx<0 and "left" or "right") or (dy<0 and "up" or "down")
          H.setPad(ph<3 and {fdir} or {fdir,"a"}); return
        end
        local bm,bmd=nil,1e9
        for _,mv in ipairs(MOVES) do if H.canStep(x,y,mv) then
          local dd=DELTA[mv]; local dist=math.abs(x+dd[1]-best.x)+math.abs(y+dd[2]-best.y)
          if dist<bmd then bmd=dist; bm=mv end end end
        if bm then H.setPad({[H.movePress(bm)]=true}); return end
      end
      H.setPad(ph<3 and {"right"} or {"right","a"})
    end) }, "waltz")
end
local CLIMB={}
local function c(x,y,d) CLIMB[key(x,y)]=d end
c(5,21,{"right"}); c(6,21,{"right"}); c(7,21,{"right"}); c(8,21,{"right"}); c(9,21,{"right"})
c(10,21,{"right"}); c(11,21,{"up"}); c(11,20,{"up"})
local BAL={}
local function b(x,y,d) BAL[key(x,y)]=d end
b(11,19,{"right"}); b(12,19,{"up"}); b(12,18,{"up"}); b(12,17,{"up"}); b(12,16,{"up"}); b(12,15,{"up"})
b(12,14,{"right"}); b(13,14,{"right"}); b(14,14,{"up"}); b(14,13,{"up"}); b(14,12,{"up"}); b(14,11,{"up"})
b(14,10,{"left"}); b(13,10,{"left"}); b(12,10,{"left"}); b(11,10,{"up"}); b(11,9,{"left"}); b(10,9,{"left"}); b(9,9,{"left"})

-- after the last miss there is no world map: the stage's script loads map 3 for the Impresario's verdict
-- ("You don't have enough acting ability to convince your own mama!") and calls GameOver (map 5, the fallen
-- leader, dlg $06D5), whose restore_save hands the game to the save screen.  Each screen is shot as it comes up.
local GO = { shots = {}, seen = {} }
local function watchGameOver()
  return H.call(function()
    emu.addEventCallback(function()
      local m = map()
      if not GO.seen[m] and H.frame >= (GO.armed or 0) then
        GO.seen[m] = H.frame
        H.log(string.format("[gameover] f%d map %d (%d,%d) bright %d menu %d", H.frame, m, H.fieldX(), H.fieldY(),
          bright(), H.readByte(0x0059)))
      end
      for i = #GO.shots, 1, -1 do
        if H.frame >= GO.shots[i].f then H.screenshot(GO.shots[i].tag); table.remove(GO.shots, i) end
      end
    end, emu.eventType.endFrame)
  end)
end

-- page every dialog with edge-A, shooting each new one 20 frames after it waits, until pred
local function rideShooting(pred, maxFrames, tag, what)
  local ph, n, waitAt = 0, 0, nil
  return H.driveUntil(function() local d = pred(); if d then H.setPad({}) end; return d end, maxFrames, {
    H.call(function()
      ph = (ph + 1) % 8
      if H.dialogWaiting() then
        if not waitAt then waitAt = H.frame end
        if H.frame - waitAt == 20 then
          n = n + 1
          H.log(string.format("[%s] dialog %d at f%d map %d", tag, n, H.frame, map()))
          H.screenshot(string.format("%s_dlg%d", tag, n))
        end
        if H.frame - waitAt > 24 then H.setPad(ph < 4 and { "a" } or {}) else H.setPad({}) end
        return
      end
      waitAt = nil
      H.setPad({})
    end) }, what)
end

local function correctForks(upto)
  local want = { 0, 1, 0 }
  local t = {}
  for i = 1, upto do t[#t + 1] = ariaFork(want[i], string.format("fork%d (%d)", i, want[i])) end
  return H.seqStep(t)
end

H.run({ maxFrames = 300000 }, {
  H.loadState("build/states/opera_stage.mss.lua"),
  H.waitFrames(60),
  H.call(function()
    H.assertEq(map(), 238, "boot on the stage (map 238; gen_opera4_stage's opera_stage)")
    H.assertEq(sw(0x0056), 1, "$0056 SET -- the aria is ARMED")
    H.assertEq(sw(0x0111), 0, "$0111 CLEAR -- aria not yet solved")
    H.assertEq(sw(0x0113) + sw(0x0114) + sw(0x0115), 0, "no miss yet ($0113-$0115 clear)")
    dumpsw("boot")
  end),
  -- @@setup-end

  -- @@stage miss1: the first lyric wrong
  toAria(),
  ariaFork(1, "fork1 WRONG (1)"),
  rideMiss(1, "wob_opera_gameover_miss1"),
  -- @@stage miss2: the first right, the second wrong
  retryToStage(1, "wob_opera_gameover_retry1"),
  toAria(),
  correctForks(1),
  ariaFork(0, "fork2 WRONG (0)"),
  rideMiss(2, "wob_opera_gameover_miss2"),
  -- @@stage miss3: two right, the third wrong
  retryToStage(2, "wob_opera_gameover_retry2"),
  toAria(),
  correctForks(2),
  ariaFork(1, "fork3 WRONG (1)"),
  rideMiss(3, "wob_opera_gameover_miss3"),
  -- @@stage miss4: the lyrics right, and the dance's clock left to run out on the castle stage
  retryToStage(3, "wob_opera_gameover_retry3"),
  toAria(),
  correctForks(3),
  H.waitUntil(function() return map()==236 and H.hasControl() and H.tileAligned() end, 6000, "control on 236", 5),
  H.call(function()
    H.assertEq(H.fieldX()==5 and H.fieldY()==21, true, "postfork at (5,21), the dance's clock running")
    H.assertEq(H.readByte(0x1188) ~= 0, true, "a timer is live ($1188) -- the dance's clock")
    dumpsw("POSTFORK (waiting)"); H.screenshot("wob_opera_gameover_waiting")
    GO.armed = H.frame
  end),
  watchGameOver(),
  -- stand at the basin's foot, hands off, until the clock's dialog (a player who has not found the dance); the
  -- run's no-progress watchdog is told this stillness is meant
  H.call(function() H.watchQuiet(6000, "waiting out the dance's clock (timer 0, 2336) on purpose") end),
  H.setAllowGameOver(true, "the fourth miss is meant to end in the opera's game over"),
  H.driveUntil(function() return H.dialogWaiting() end, 6000, { H.call(function() H.setPad({}) end) },
    "the dance's clock runs out"),
  H.call(function() dumpsw("TIME UP") end),
  rideShooting(function() return map() == 5 end, 30000, "wob_opera_gameover_verdict", "the verdict -> GameOver (map 5)"),
  H.call(function()
    dumpsw("GAMEOVER map 5")
    H.assertEq(sw(0x0115), 1, "$0115 SET: the fourth miss was a game over")
  end),
  rideShooting(function() return map() ~= 5 or H.readByte(0x0059) ~= 0 end, 20000, "wob_opera_gameover_fallen",
    "GameOver's scene -> restore_save"),
  H.call(function()
    dumpsw("AFTER GAMEOVER")
    local f = H.frame
    for _, d in ipairs({ 30, 120, 300, 600 }) do
      GO.shots[#GO.shots + 1] = { f = f + d, tag = string.format("wob_opera_gameover_after_f%d", d) }
    end
  end),
  H.waitFrames(660),
  H.call(function() dumpsw("SAVE SCREEN?") end),
  H.saveState("wob_opera_gameover.mss"),
  H.logStep(function()
    return string.format("wob_opera_gameover generated at frame %d: three misses, then the clock run out -- "
      .. "the game over, map %d after it", H.frame, map())
  end),
})
