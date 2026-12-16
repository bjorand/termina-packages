-- sandtower: a thief escapes a desert tower, room by room. Run, jump,
-- hang from the ledges, mind the spikes and the floors that give way, and
-- find the plates that open the gates.
--   Left/Right run (turn around first)   Up jump: up to a ledge, or forward
--   with Left/Right, farther when running   Up when hanging: climb
--   Down: crouch, climb down an edge, let go, drink a flask
--   Space with Left/Right: a careful step (spikes do not hurt then)
--   Up at the open way out: next level      Q or Esc quits
--
-- The video card draws it all with its iso engine, used as a 2D sprite
-- engine (see flit): the back wall is the map, everything else is a
-- "person", a sprite whose depth picks its layer. The card draws a
-- rectangle of world rows [top, bottom) with the depths from
-- (top - reachDown - 8) // 8 - 1 to (bottom + reachUp) // 8 + 1, reach
-- being the tallest sprite below and above its foot. Two sprites that draw
-- nothing make both reaches 255, so that a few depths are drawn in every
-- row of the view, even a rectangle of one row: three of them serve as
-- layers, the wall decorations behind, then the thief, then the floors in
-- front of his feet. A room stays still: the card only draws what moves.
local key, sys, iso, synth, fx = termina.key, termina.sys, termina.iso, termina.synth, termina.fx

if not (iso and iso.info and iso.info()) then
  print("sandtower: needs the video card's iso engine (TERMINA 8 or later)")
  return
end
local info = iso.info()
local art = require "sandtower.art"
local LEVELS = require "sandtower.levels"

print("Building the tower...")
local A = art.build(info)
local F = A.frames

local FRAME_MS = 40
local CW, RH, COLS, ROWS = art.CW, art.RH, 10, 4
local L_BACK, L_THIEF, L_FRONT   -- the layers' depths, once the view is known
local MAPN, CAMX, CAMY = 44, 16 - 150, 88
local RUN, JUMP_DX, RUNJUMP_DX = 3, 52, 84
local HALFW = 7  -- half the thief's width, for the walls

local W, VIEWH, TOP

local function floorY(r) return TOP + (r + 1) * RH - 12 end

-- ---------------------------------------------------------------- sound

local snd = synth and synth.present and synth.present()
if snd then
  synth.voice(1, {wave = "pulse", duty = 64, vol = 9, attack = 0, decay = 4, sustain = 0, release = 2})
  synth.voice(2, {wave = "noise", vol = 10, attack = 0, decay = 5, sustain = 0, release = 3})
  synth.voice(3, {wave = "triangle", vol = 13, attack = 0, decay = 6, sustain = 0, release = 3})
end
local function note(v, hz, ms) if snd then synth.note(v, hz, ms) end end
local SOUND = {
  jump = function() note(2, 3000, 60) end,
  land = function() note(3, 110, 90) end,
  grab = function() note(1, 880, 40) end,
  hurt = function() note(3, 90, 250) end,
  spikes = function() note(2, 6000, 120) end,
  crash = function() note(2, 700, 300) end,
  gate = function() note(2, 300, 500) end,
  drink = function() note(1, 660, 80); note(3, 990, 160) end,
  die = function() note(3, 65, 600) end,
  win = function() note(1, 1320, 300); note(3, 660, 300) end,
}

-- ---------------------------------------------------------------- level

local G = {}   -- level number, rooms, gates, timers
local P = {}   -- the thief

local function loadLevel(n)
  local L = LEVELS[n]
  G.level, G.def = n, L
  G.rooms = {}
  for i, R in ipairs(L.rooms) do
    local rows = {}
    for r = 0, ROWS - 1 do
      rows[r] = {}
      local s = R.rows[r + 1]
      for c = 0, COLS - 1 do rows[r][c] = s:sub(c + 1, c + 1) end
    end
    G.rooms[i] = {rows = rows, left = R.left, right = R.right, down = R.down, rubble = {}}
  end
  G.gates = {[1] = {open = 0, want = 0}, [2] = {open = 0, want = 0}}
  G.loose = {}     -- "room:c:r" -> frames since it was stepped on
  G.fallers = {}   -- loose floors falling
  -- The thief at S.
  for i, R in ipairs(G.rooms) do
    for r = 0, ROWS - 1 do
      for c = 0, COLS - 1 do
        if R.rows[r][c] == "S" then
          P.room, P.r, P.x, P.dir = i, r, c * CW + CW // 2, 1
        end
      end
    end
  end
  P.y = floorY(P.r)
  P.state, P.t = "stand", 0
  P.life, P.maxLife = 3, 3
  P.vx, P.vy = 0, 0
  P.dead, P.blocked = nil, nil
  G.message, G.messageUntil = string.format("Level %d - %s", n, L.name), sys.millis() + 3500
end

-- The cell at column c, row r of room i, through the links; nil when there
-- is no room there.
local function cell(i, c, r)
  local R = G.rooms[i]
  while R and c < 0 do R = G.rooms[R.left or -1]; c = c + COLS end
  while R and c >= COLS do R = G.rooms[R.right or -1]; c = c - COLS end
  while R and r >= ROWS do R = G.rooms[R.down or -1]; r = r - ROWS end
  if not R or r < 0 then return nil end
  return R.rows[r][c]
end

local GATE = {a = 1, b = 2}
local PLATE = {["1"] = 1, ["2"] = 2}

local function hasFloor(ch) return ch ~= nil and ch ~= " " end
local function solid(ch) return ch == nil or ch == "#" end
local function gateShut(ch) return GATE[ch] and G.gates[GATE[ch]].open < 0.8 end
local function col(x) return math.floor(x / CW) end

-- ---------------------------------------------------------------- moves

local function setState(s)
  P.state, P.t = s, 0
end

-- Whether the thief may stand at x on row r: something under him.
local function floorAt(x, r)
  local ch = cell(P.room, col(x), r)
  return hasFloor(ch) and not solid(ch), ch
end

-- Moves the thief by dx on his row, stopping at walls and shut gates, and
-- through the rooms' sides. Returns true when he hit something.
local function move(dx)
  if dx == 0 then return false end
  local d = dx > 0 and 1 or -1
  local nx = P.x + dx
  local probe = nx + d * HALFW
  local c = col(probe)
  local ch = cell(P.room, c, P.r)
  local hit = false
  if solid(ch) then
    nx = d > 0 and c * CW - HALFW - 0.01 or (c + 1) * CW + HALFW
    hit = true
  end
  -- A shut gate stands in the middle of its cell.
  for _, cc in ipairs({col(P.x), c}) do
    if gateShut(cell(P.room, cc, P.r)) then
      local gx = cc * CW + CW // 2
      if d > 0 and P.x <= gx - HALFW and nx > gx - HALFW then nx = gx - HALFW; hit = true end
      if d < 0 and P.x >= gx + HALFW and nx < gx + HALFW then nx = gx + HALFW; hit = true end
    end
  end
  P.x = nx
  -- Into the next room.
  local R = G.rooms[P.room]
  if P.x < 0 and R.left then
    P.room, P.x = R.left, P.x + COLS * CW
    G.newRoom = true
  elseif P.x >= COLS * CW and R.right then
    P.room, P.x = R.right, P.x - COLS * CW
    G.newRoom = true
  end
  return hit
end

local function hurt(n)
  P.life = P.life - n
  SOUND.hurt()
  if fx and fx.shake then pcall(fx.shake, 4, 200) end
end

local function die(how)
  P.life = 0
  P.dead = how
  setState("dead")
  SOUND.die()
end

local function startFall(vx)
  P.vx, P.vy = vx or 0, 0
  P.fallFrom = P.y
  setState("fall")
end

-- The thief stands on cell ch: plates, loose floors.
local function onGround()
  local c = col(P.x)
  local ch = cell(P.room, c, P.r)
  if PLATE[ch] then
    local g = G.gates[PLATE[ch]]
    if g.want == 0 then g.want = 1; SOUND.gate() end
  end
  if ch == "~" then
    local k = P.room .. ":" .. c .. ":" .. P.r
    if not G.loose[k] then G.loose[k] = 0 end
  end
end

-- Lands at row r after a fall or a jump: hurt, killed or fine.
local function land(r, fromY)
  P.r, P.y = r, floorY(r)
  local _, ch = floorAt(P.x, r)
  local drop = P.y - (fromY or P.y)
  if ch == "^" then
    SOUND.spikes()
    die("spikes")
    return
  end
  if drop > 2.2 * RH then
    die("fall")
    return
  end
  SOUND.land()
  if drop > 1.2 * RH then
    hurt(1)
    if P.life <= 0 then die("fall"); return end
    setState("hurt")
  else
    setState("land")
  end
  onGround()
end

-- Where the hands are on a ledge (edge x, its floor y), facing f.
local function hangAt(name, ex, ly, f)
  local fr = F[name]
  return ex - fr.hx * f, ly - fr.hy
end

-- The ledge one floor up, in front of the thief or else behind him: its
-- edge and the way he faces to hang from it, or nil.
local function ledgeAbove()
  if P.r == 0 then return nil end
  local c = col(P.x)
  if hasFloor(cell(P.room, c, P.r - 1)) then return nil end   -- a ceiling
  for _, d in ipairs({P.dir, -P.dir}) do
    local side = cell(P.room, c + d, P.r - 1)
    if hasFloor(side) and not solid(side) then
      return d > 0 and (c + 1) * CW or c * CW, d
    end
  end
  return nil
end

-- The drop in front of the thief, on his row: its edge, or nil.
local function edgeAhead()
  if P.r >= ROWS - 1 then return nil end
  local c = col(P.x)
  local d = P.dir
  local front = cell(P.room, c + d, P.r)
  if hasFloor(front) or solid(front) then return nil end
  local ex = d > 0 and (c + 1) * CW or c * CW
  if math.abs(ex - P.x) > 20 then return nil end
  return ex
end

local IN = {}   -- the keys this frame

local function dirKey()
  if IN.left and not IN.right then return -1 end
  if IN.right and not IN.left then return 1 end
  return nil
end

local GROUNDED = {stand = true, run = true, start = true, stop = true, turn = true, step = true,
                  crouch = true, drink = true, land = true, hurt = true}

local function update()
  local s = P.state
  P.t = P.t + 1
  local t = P.t
  local d = dirKey()

  -- Standing things fall when the floor goes.
  if GROUNDED[s] then
    if not floorAt(P.x, P.r) then
      startFall(s == "run" and P.dir * RUN * 0.7 or P.dir * 0.5)
      return
    end
    onGround()
  end

  if s == "stand" then
    P.frame = "stand"
    local c = col(P.x)
    if IN.up and cell(P.room, c, P.r) == "E" and G.gates[G.def.door].open >= 0.9 then
      setState("exit")
      SOUND.win()
    elseif IN.up then
      if d then P.dir = d; setState("jump"); SOUND.jump() else setState("jumpup") end
    elseif IN.down then
      local ex = edgeAhead()
      if ex then
        P.ledgeX, P.ledgeY, P.ledgeRow = ex, floorY(P.r), P.r
        P.dir = -P.dir
        setState("climbdown")
      elseif cell(P.room, c, P.r) == "f" then
        setState("drink")
      else
        setState("crouch")
      end
    elseif d and d ~= P.dir then
      setState("turn")
    elseif d and IN.space then
      setState("step")
    elseif d then
      setState("start")
    end

  elseif s == "turn" then
    P.frame = "stop"
    if t == 1 then P.dir = -P.dir end
    if t >= 4 then setState("stand") end

  elseif s == "start" then
    P.frame = "start"
    if move(P.dir * 1.5) then setState("stand") end
    if t >= 4 then setState("run") end

  elseif s == "run" then
    P.runPhase = (P.runPhase or 0) + 1
    P.frame = "run" .. ((P.runPhase // 2) % 6 + 1)
    if move(P.dir * RUN) then setState("stand"); return end
    if cell(P.room, col(P.x), P.r) == "^" then SOUND.spikes(); die("spikes"); return end
    if IN.up then setState("runjump"); SOUND.jump()
    elseif d ~= P.dir then setState("stop") end

  elseif s == "stop" then
    P.frame = "stop"
    if move(P.dir * RUN * (5 - t) / 6) then setState("stand") end
    if t >= 5 then setState("stand") end

  elseif s == "step" then
    P.frame = t < 6 and "step" or "stand"
    if t <= 8 then
      -- Never over the edge.
      local nx = P.x + P.dir * 1.5
      if floorAt(nx + P.dir * 4, P.r) then move(P.dir * 1.5) end
    end
    if t >= 10 then setState("stand") end

  elseif s == "crouch" then
    P.frame = "crouch"
    if not IN.down and t > 4 then setState("stand") end

  elseif s == "land" or s == "hurt" then
    P.frame = "crouch"
    if t >= (s == "hurt" and 14 or 5) then setState("stand") end

  elseif s == "drink" then
    P.frame = t < 20 and "drink" or "stand"
    if t == 12 then
      G.rooms[P.room].rows[P.r][col(P.x)] = "_"
      P.maxLife = P.life >= P.maxLife and P.maxLife + 1 or P.maxLife
      P.life = P.maxLife
      SOUND.drink()
      G.message, G.messageUntil = "You feel stronger", sys.millis() + 2000
    end
    if t >= 24 then setState("stand") end

  elseif s == "jumpup" then
    local lift = 0
    if t <= 3 then P.frame = "crouch"
    else
      P.frame = "reach"
      lift = math.floor(16 * math.sin(math.pi * (t - 3) / 11) + 0.5)
    end
    P.y = floorY(P.r) - lift
    if t == 7 then
      local ex, d = ledgeAbove()
      if ex then
        P.dir = d
        P.ledgeX, P.ledgeY, P.ledgeRow = ex, floorY(P.r - 1), P.r - 1
        setState("hang")
        SOUND.grab()
        return
      end
    end
    if t >= 14 then P.y = floorY(P.r); setState("land") end

  elseif s == "hang" then
    P.frame = "hang"
    P.x, P.y = hangAt("hang", P.ledgeX, P.ledgeY, P.dir)
    P.r = P.ledgeRow + 1
    if IN.up and t > 3 then setState("climb")
    elseif IN.down and t > 3 then startFall(0) end

  elseif s == "climb" or s == "climbdown" then
    -- Up: hanging, elbows on the ledge, knee on it, crouching on top.
    local k = s == "climb" and t or 16 - t
    local ex, ly, f = P.ledgeX, P.ledgeY, P.dir
    if s == "climbdown" then f = P.dir end
    if k <= 5 then
      P.frame = "climb1"
      P.x, P.y = hangAt("climb1", ex, ly, f)
      P.y = P.y - (k - 1)
    elseif k <= 10 then
      P.frame = "climb2"
      P.x, P.y = ex + 2 * f, ly
    else
      P.frame = "crouch"
      P.x, P.y = ex + 10 * f, ly
    end
    if s == "climb" and t >= 15 then
      P.r, P.x, P.y = P.ledgeRow, ex + 10 * f, ly
      setState("stand")
    elseif s == "climbdown" and t >= 15 then
      setState("hang")
    end

  elseif s == "jump" or s == "runjump" then
    local run = s == "runjump"
    local up, air, total = run and 2 or 3, run and 12 or 10, run and 18 or 16
    local dx = (run and RUNJUMP_DX or JUMP_DX) / air
    if t <= up then
      P.frame = "jump1"
      if run then move(P.dir * RUN) end
    elseif t <= up + air then
      P.frame = "jump2"
      if not P.blocked and move(P.dir * dx) then P.blocked = true end
      local k = (t - up) / air
      P.y = floorY(P.r) - (run and 20 or 16) * math.sin(math.pi * k)
    else
      P.y = floorY(P.r)
      P.blocked = nil
      if not floorAt(P.x, P.r) then startFall(0); return end
      land(P.r, P.y)
      return
    end
    if G.newRoom then return end

  elseif s == "fall" then
    P.frame = "fall"
    P.vy = math.min(P.vy + 1.1, 14)
    local y0 = P.y
    P.y = P.y + P.vy
    if P.vx ~= 0 and move(P.vx) then P.vx = 0 end
    P.vx = P.vx * 0.96
    -- Crossed a floor: land on it, or on a block below it.
    local c = col(P.x)
    for r = 0, ROWS - 1 do
      local fy = floorY(r)
      if y0 <= fy and P.y >= fy then
        local ch = cell(P.room, c, r)
        if not solid(ch) and (hasFloor(ch) or cell(P.room, c, r + 1) == "#") then
          land(r, P.fallFrom)
          return
        end
      end
    end
    -- Out at the bottom: the room below, or the pit.
    if P.y > TOP + ROWS * RH + 20 then
      local R = G.rooms[P.room]
      if R.down then
        P.room = R.down
        P.y, P.fallFrom = P.y - ROWS * RH, P.fallFrom - ROWS * RH
        G.newRoom = true
      else
        die("pit")
      end
    end

  elseif s == "dead" then
    P.frame = P.dead == "pit" and "fall" or "dead"
    if P.dead == "pit" then P.y = P.y + 10 end
    if t == 1 then G.message, G.messageUntil = "You died - the tower starts again", sys.millis() + 2500 end
    if t >= 70 then
      local life = P.maxLife
      loadLevel(G.level)
      P.maxLife, P.life = life, life
      G.newRoom = true
    end

  elseif s == "exit" then
    P.frame = "stand"
    if t >= 30 then
      if G.level < #LEVELS then
        loadLevel(G.level + 1)
        G.newRoom = true
      else
        G.won = true
      end
    end
  end
end

-- The world around the thief: gates, loose floors, falling floors.
local function world()
  for _, g in pairs(G.gates) do
    if g.open < g.want then g.open = math.min(g.want, g.open + 0.03) end
  end
  for k, n in pairs(G.loose) do
    G.loose[k] = n + 1
    if n + 1 == 10 then
      local room, c, r = k:match("(%d+):(%-?%d+):(%d+)")
      room, c, r = tonumber(room), tonumber(c), tonumber(r)
      G.rooms[room].rows[r][c] = " "
      G.fallers[#G.fallers + 1] = {room = room, c = c, y = floorY(r), vy = 0, r = r}
      G.loose[k] = nil
    end
  end
  for i = #G.fallers, 1, -1 do
    local f = G.fallers[i]
    local y0 = f.y
    f.vy = math.min(f.vy + 1.2, 14)
    f.y = f.y + f.vy
    local stop
    for r = f.r + 1, ROWS - 1 do
      local fy = floorY(r)
      local ch = G.rooms[f.room].rows[r][f.c]
      if solid(ch) and y0 <= floorY(r - 1) + 1 then stop = floorY(r - 1); break end
      if y0 <= fy and f.y >= fy and hasFloor(ch) then stop = fy; break end
    end
    if stop then
      table.remove(G.fallers, i)
      table.insert(G.rooms[f.room].rubble, {c = f.c, y = stop})
      SOUND.crash()
      if f.room == P.room then
        if G.dust then pcall(G.dust.burst, G.dust, 24, (f.c * CW + 15) * 2, stop * 2) end
        if fx and fx.shake then pcall(fx.shake, 3, 150) end
      end
    elseif f.y > TOP + ROWS * RH + 40 then
      table.remove(G.fallers, i)
    end
  end
end

-- ---------------------------------------------------------------- drawing

local people, np = {}, 0
local function put(sprite, x, y, depth, flip)
  np = np + 1
  local p = people[np]
  if not p then p = {}; people[np] = p end
  p.sprite, p.x, p.y, p.depth, p.flip = sprite, math.floor(x + 0.5) + CAMX, math.floor(y + 0.5) + CAMY,
    depth, flip or false
end

local FLOORISH = {["_"] = true, S = true, t = true, f = true, E = true, a = true, b = true}

local torches = {}
local function lightTorches()
  for _, e in ipairs(torches) do pcall(e.remove, e) end
  torches = {}
  if not (fx and fx.available and fx.available()) then return end
  local R = G.rooms[P.room]
  for r = 0, ROWS - 1 do
    for c = 0, COLS - 1 do
      if R.rows[r][c] == "t" and #torches < 6 then
        local x, y = c * CW + 12, floorY(r) - 66
        local e = fx.emitter {count = 14, shape = "block", size = 2, x = (x + 1) * 2, y = (y - 4) * 2,
                              w = 10, h = 6, vx = {-12, 12}, vy = {-70, -30}, life = 320,
                              color = 208, color2 = 226, twinkle = 90}
        if e then torches[#torches + 1] = e end
      end
    end
  end
end

local function scene()
  np = 0
  local R = G.rooms[P.room]
  local spikesOut = {}
  -- Behind: torches' brackets, the way out.
  for r = 0, ROWS - 1 do
    for c = 0, COLS - 1 do
      local ch = R.rows[r][c]
      local x, fy = c * CW, floorY(r)
      if ch == "t" then put(A.bracket, x + 11, fy - 66, L_BACK) end
      if ch == "E" then
        put(A.arch, x, fy - 84, L_BACK)
        local open = G.gates[G.def.door].open
        local k = open >= 0.9 and nil or open >= 0.6 and 3 or open >= 0.3 and 2 or 1
        if k then put(A.door[k], x + 5, fy - 70, L_BACK) end
      end
      if ch == "f" then put(A.flask, x + 11, fy - 12, L_BACK) end
    end
  end
  -- In front of the thief's feet: gates, floors, blocks, spikes.
  for r = 0, ROWS - 1 do
    for c = 0, COLS - 1 do
      local ch = R.rows[r][c]
      if GATE[ch] then
        local open = G.gates[GATE[ch]].open
        local k = open >= 0.95 and 4 or open >= 0.6 and 3 or open >= 0.3 and 2 or 1
        put(A.gate[k], c * CW + 7, floorY(r - 1) + 12, L_FRONT)
      end
    end
  end
  for r = 0, ROWS - 1 do
    local fy = floorY(r)
    local c = 0
    while c < COLS do
      local ch = R.rows[r][c]
      if FLOORISH[ch] then
        -- Plain floor: the longest slab that fits.
        local n = 1
        while c + n < COLS and n < 4 and FLOORISH[R.rows[r][c + n]] do n = n + 1 end
        if n == 3 then n = 2 end
        put(A.slab[n], c * CW, fy, L_FRONT)
        c = c + n
      else
        local x = c * CW
        if ch == "#" then put(A.block, x, TOP + r * RH, L_FRONT)
        elseif ch == "~" then
          local k = P.room .. ":" .. c .. ":" .. r
          local shake = G.loose[k] and (G.loose[k] % 2) or 0
          put(A.loose, x, fy - shake, L_FRONT)
        elseif PLATE[ch] then
          local down = P.room and GROUNDED[P.state] and P.r == r and col(P.x) == c
          put(down and A.plate2 or A.plate1, x, fy - 3, L_FRONT)
        elseif ch == "^" then
          local near = P.r == r and math.abs(P.x - (x + 15)) < 45
          put(near and A.spikes1 or A.spikes2, x, fy - 18, L_FRONT)
        end
        c = c + 1
      end
    end
  end
  for _, rb in ipairs(R.rubble) do put(A.rubble, rb.c * CW, rb.y - 4, L_FRONT) end
  for _, f in ipairs(G.fallers) do
    if f.room == P.room then put(A.loose, f.c * CW, f.y, L_FRONT) end
  end
  -- The thief.
  local fr = F[P.frame or "stand"]
  put(fr.id, P.x, P.y, L_THIEF, P.dir < 0)
  for i = #people, np + 1, -1 do people[i] = nil end
end

local function wallMap()
  local t = {}
  for y = 0, MAPN - 1 do
    for x = 0, MAPN - 1 do t[#t + 1] = string.char(((x + y) % 2 == 0) and A.wall1 or A.wall2, 0xFF) end
  end
  return table.concat(t)
end

local function status(now)
  if G.won then
    return string.format("You escaped the tower in %s! Any key", G.clock)
  end
  local s = (now - G.t0) // 1000
  G.clock = string.format("%02d:%02d", s // 60, s % 60)
  local life = string.rep("*", math.max(0, P.life)) .. string.rep("-", math.max(0, P.maxLife - P.life))
  if G.message and now < G.messageUntil then
    return string.format("%s  %s", life, G.message)
  end
  return string.format("Life %s     Level %d     %s", life, G.level, G.clock)
end

-- ---------------------------------------------------------------- main

local function readKeys()
  IN.left, IN.right = key.held("left"), key.held("right")
  IN.up, IN.down, IN.space = key.held("up"), key.held("down"), key.held("space")
  local e = key.poll()
  while e do
    if e.type == "char" then
      local ch = e.ch:lower()
      if ch == "q" or ch == "\27" then return "quit" end
      if ch == " " then IN.space = true end
      if G.won then return "quit" end
    elseif e.type == "key" then
      if e.key == "esc" then return "quit" end
      -- A tap too short for held() still counts once.
      if e.key == "left" then IN.left = true
      elseif e.key == "right" then IN.right = true
      elseif e.key == "up" then IN.up = true
      elseif e.key == "down" then IN.down = true end
      if G.won then return "quit" end
    end
    e = key.poll()
  end
end

local ok, err = pcall(function()
  W, VIEWH = iso.open()
  TOP = VIEWH - ROWS * RH
  -- The depths drawn in every row: the narrowest bounds are those of the
  -- last row of the view for the first, of the first row for the second.
  local lo = (CAMY + VIEWH - 1 - 255 - 8) // 8 - 1
  local hi = (CAMY + 1 + 255) // 8 + 1
  assert(lo + 2 <= hi, "sandtower: the view is too tall for the card's depths")
  L_BACK, L_THIEF, L_FRONT = lo, lo + 1, lo + 2
  art.load(iso, info, A)
  iso.map(MAPN, MAPN, wallMap())
  if fx and fx.available and fx.available() then
    G.dust = fx.emitter {count = 0, shape = "block", size = 2, vx = {-70, 70}, vy = {-90, -20},
                         gravity = 260, life = 700, color = 180, color2 = 137}
  end
  sys.saver(false)
  loadLevel(rawget(_G, "SANDTOWER_LEVEL") or 1)  -- a test driver may pick the level
  G.t0 = sys.millis()
  G.newRoom = true
  while true do
    local start = sys.millis()
    if readKeys() == "quit" then return end
    -- A test driver may press the keys (it sets the global SANDTOWER_BOT).
    local bot = rawget(_G, "SANDTOWER_BOT")
    if bot and bot(P, G, IN) == "quit" then return end
    if not G.won then
      update()
      world()
    end
    if G.newRoom then
      G.newRoom = false
      lightTorches()
    end
    scene()
    iso.frame {x = CAMX, y = CAMY, deep = art.C.wallA, tile = 16, people = people,
               status = status(start), text = art.C.text, fg = art.C.text, bg = art.C.band,
               line = art.C.slabEdge}
    local left = FRAME_MS - (sys.millis() - start)
    sys.sleep(left > 2 and left or 2)
  end
end)

for _, e in ipairs(torches) do pcall(e.remove, e) end
if G.dust then pcall(G.dust.remove, G.dust) end
if snd then pcall(synth.off) end
pcall(iso.close)
if not ok then error(err, 0) end
