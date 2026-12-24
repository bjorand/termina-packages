-- sandcastle: a beach, the sea, and all the time in the world. Pile up
-- wet sand, dig moats, pat the walls smooth, stamp towers with a bucket,
-- plant flags and torches, put a boat to sea, and watch the waves come up
-- the beach, soak the foot of the walls and wash the castle away, a little
-- more with each wave. Fish jump, gulls go by (and drop what gulls drop),
-- the day goes by: dawn, noon, dusk, then the night and its stars.
--
--   Mouse: left button uses the tool, right button digs, wheel sizes it.
--   Without a mouse: arrows move, Space uses the tool, [ and ] size it.
--   1 sand  2 dig  3 pat  4 tower  5 wall  6 water
--   7 shell  8 flag  9 torch  B boat  0 takes a thing away  (Tab: next)
--   W calm, gentle, rough or stormy sea   T the tide comes and goes
--   Y the day goes by or stands still   C a castle to start from
--   S saves the beach, L loads it back   N a new beach   M sound on/off
--   D shows the time the simulation and the link take   Q quits
--
-- The firmware simulates the sand and the water (termina.terrain: shallow
-- water, erosion, sand that holds steep walls while it is damp and slumps
-- where the water soaks it); the video card draws the beach in relief, lit
-- by the sun of the hour, with the things standing on it. Spray, embers and
-- stars come from its particles (termina.fx), the surf and the gulls from
-- the sound card.
local terrain, key, sys, mouse = termina.terrain, termina.key, termina.sys, termina.mouse
local fx, synth, fs = termina.fx, termina.synth, termina.fs

if not (terrain and terrain.available and terrain.available()) then
  print("sandcastle: needs TERMINA 9.27 or later and its video card (flash video/ too)")
  return
end

local art = require "sandcastle.art"
local sky = require "sandcastle.sky"
local S = art.S

local COLORS = {
  sand = 0xEBD3A0, wet = 0xB59565, shallow = 0x42C2B8, deep = 0x1A5490,
  foam = 0xF6FBF8, sky = {0x5D9CDB, 0xD8ECF4},
  bar = 0x1E2C3C, text = 0xF2E8D2, rule = 0x5A6E84, cursor = 0xFF6048,
  props = art.COLORS, glow = art.GLOW,
}

local W, H, CELL, OX, TOP, VIEW
do
  local cell, w, h = 4, 75, 118
  local view = 512 - 16
  -- The near edge of the beach (about 22 dots high) at the bottom of the view.
  W, H, CELL, OX, TOP, VIEW = terrain.open{w = w, h = h, cell = cell,
                                           top = view - h * cell + 22, colors = COLORS}
end
terrain.sprites(art.SPRITES)
sys.saver(false)

local SEA_LEVEL = 12
local SEAS = {
  {name = "calm", waves = 1.4, period = 8.5},
  {name = "gentle", waves = 3.0, period = 7.0},
  {name = "rough", waves = 5.0, period = 6.0},
  {name = "stormy", waves = 7.5, period = 5.2},
}
local TOOLS = {"sand", "dig", "pat", "tower", "wall", "water", "shell", "flag", "torch", "take",
               "boat"}
local SAVE_DIR, SAVE = "/sandcastle", "/sandcastle/beach.sav"
local DAY_SECONDS = 480  -- a whole day, dawn to dawn

local seaIx, toolIx, size = 2, 1, 3.0
local tideOn, tideT = false, 0
local soundOn = synth and synth.present and synth.present()
local dayT, dayOn = 0.36, true  -- 8:38 in the morning
local message, messageUntil = nil, 0

local function say(text)
  message, messageUntil = text, sys.millis() + 2500
end

-- ---------------------------------------------------------------- props

-- Things standing on the sand or floating: {kind, x, y (cells), ...}, the
-- gulls that landed among them. The card shows 32 at most: 22 for these,
-- 10 for the life going by (life: fish, gulls flying, what they drop).
local props = {}
local life = {}
local MAX_PROPS = 22

local function sandAt(x, y)
  local i = math.max(0, math.min(W - 1, math.floor(x + 0.5)))
  local j = math.max(0, math.min(H - 1, math.floor(y + 0.5)))
  return terrain.get(i, j)
end

local function place(kind, x, y)
  if #props >= MAX_PROPS then
    say("No room for more things")
    return
  end
  local p = {kind = kind, x = x, y = y, z0 = sandAt(x, y), phase = math.random(0, 7),
             flip = math.random() < 0.5}
  if kind == "shell" then
    local r = math.random(3)
    p.kind = r == 1 and "shell" or r == 2 and "scallop" or "starfish"
  elseif kind == "flag" then
    p.blue = math.random() < 0.5
  elseif kind == "boat" then
    p.vx, p.vy, p.lastD = (math.random() - 0.5) * 0.6, 0, select(2, sandAt(x, y))
  end
  props[#props + 1] = p
  return p
end

local function nearest(x, y, r, pred)
  local best, bd
  for k, p in ipairs(props) do
    local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
    if d <= r * r and (not pred or pred(p)) and (not bd or d < bd) then best, bd = k, d end
  end
  return best
end

local function scatterShells(n)
  for _ = 1, n do
    for _ = 1, 20 do
      local x, y = math.random(2, W - 3), math.random(math.floor(H * 0.45), H - 4)
      local s, d = terrain.get(x, y)
      if d == 0 and s > SEA_LEVEL + 0.5 then
        place("shell", x + math.random() - 0.5, y + math.random() - 0.5)
        break
      end
    end
  end
end

-- ---------------------------------------------------------------- beach

local function newBeach()
  local seed = sys.millis()
  math.randomseed(seed)
  local shore = 43 + math.random(0, 7)
  local p1, p2, p3, p4 = math.random() * 6.28, math.random() * 6.28, math.random() * 6.28,
    math.random() * 6.28
  local bar = shore * (0.35 + math.random() * 0.15)
  for j = 0, H - 1 do
    local base
    if j < shore then
      base = 1 + (SEA_LEVEL - 1) * (j / shore) ^ 2.2
    else
      base = SEA_LEVEL + (j - shore) * 0.16
    end
    -- A sand bar offshore.
    base = base + 1.2 * math.exp(-((j - bar) / 5) ^ 2)
    local cusp = math.exp(-((j - shore) / 11) ^ 2)
    for i = 0, W - 1 do
      local s = base
        + 1.3 * cusp * math.sin(i * 0.11 + p1)
        + 0.45 * math.sin(i * 0.3 + j * 0.09 + p2)
        + 0.3 * math.sin(i * 0.07 - j * 0.17 + p3)
        + 0.2 * math.sin(i * 0.8 + j * 0.7 + p4)
      local wet = j < shore + 9 and 255 or math.max(0, 255 - (j - shore - 9) * 14)
      terrain.set(i, j, s, wet)
      terrain.water(i, j, 0)
    end
  end
  props = {}
  life = {}
  scatterShells(10)
end

-- ---------------------------------------------------------------- saving

-- The sand (half dots), its wetness, then the things: a file of bytes.
local KINDS = {"shell", "scallop", "starfish", "flag", "bflag", "torch", "boat"}

local function save()
  local sand, wet = {}, {}
  for j = 0, H - 1 do
    for i = 0, W - 1 do
      local s, _, w = terrain.get(i, j)
      sand[#sand + 1] = string.char(math.min(255, math.floor(s * 2 + 0.5)))
      wet[#wet + 1] = string.char(w)
    end
  end
  local out = {"SANDCASTLE1", string.pack("<I2I2", W, H), table.concat(sand), table.concat(wet)}
  local things = {}
  for _, p in ipairs(props) do
    local kind = p.kind == "flag" and p.blue and "bflag" or p.kind
    for k, name in ipairs(KINDS) do
      if name == kind then
        things[#things + 1] = string.pack("<i2i2B", math.floor(p.x * 16), math.floor(p.y * 16), k)
      end
    end
  end
  out[#out + 1] = string.pack("<B", #things) .. table.concat(things)
  if not fs.isdir(SAVE_DIR) then fs.mkdir(SAVE_DIR) end
  if fs.write(SAVE, table.concat(out)) then say("Beach saved") else say("Cannot write " .. SAVE) end
end

local function load()
  local data = fs.exists(SAVE) and fs.read(SAVE)
  if not data or data:sub(1, 11) ~= "SANDCASTLE1" then
    say("No beach saved yet (S saves one)")
    return
  end
  local w, h, at = string.unpack("<I2I2", data, 12)
  if w ~= W or h ~= H or #data < at - 1 + 2 * w * h + 1 then
    say("That beach is not of this size")
    return
  end
  local n = w * h
  for c = 0, n - 1 do
    local i, j = c % w, c // w
    terrain.set(i, j, data:byte(at + c) / 2, data:byte(at + n + c))
    terrain.water(i, j, 0)
  end
  at = at + 2 * n
  props = {}
  life = {}
  local count = data:byte(at)
  at = at + 1
  for _ = 1, count do
    local x, y, k
    x, y, k, at = string.unpack("<i2i2B", data, at)
    local kind = KINDS[k]
    if kind then
      local p = place(kind == "bflag" and "flag" or kind, x / 16, y / 16)
      if p then
        p.kind = kind == "bflag" and "flag" or kind
        p.blue = kind == "bflag"
      end
    end
  end
  say("Beach loaded")
end

-- ---------------------------------------------------------------- tools

-- The highest sand within r of (x, y).
local function highest(x, y, r)
  local top = 0
  for j = math.floor(y - r), math.ceil(y + r) do
    for i = math.floor(x - r), math.ceil(x + r) do
      if i >= 0 and j >= 0 and i < W and j < H and (i - x) ^ 2 + (j - y) ^ 2 <= r * r then
        local s = terrain.get(i, j)
        if s > top then top = s end
      end
    end
  end
  return top
end

-- Raises the cells within r of (x, y) to at least z, packed and soaked.
local function raise(x, y, r, z, merlons)
  for j = math.floor(y - r), math.ceil(y + r) do
    for i = math.floor(x - r), math.ceil(x + r) do
      local d = math.sqrt((i - x) ^ 2 + (j - y) ^ 2)
      if i >= 0 and j >= 0 and i < W and j < H and d <= r then
        local h = z
        -- Merlons on the rim, one segment in two.
        if merlons and d > r - 1 then
          local a = math.atan(j - y, i - x)
          if math.floor((a / (2 * math.pi) + 1) * merlons) % 2 == 0 then h = z + 4 end
        end
        local s = terrain.get(i, j)
        if s < h then terrain.set(i, j, h, 255) end
      end
    end
  end
end

-- A bucket turned over: a round tower, its rim crenellated.
local function tower(x, y)
  local r = math.max(2, size)
  local z = highest(x, y, r) + 12 + r * 2
  raise(x, y, r, z, 2 * math.max(2, math.floor(r * 0.8)))
end

local wallTop

-- A castle to start from, centered at (x, y): a moat, four walls, four
-- towers at the corners and a keep with its flag.
local function castle(x, y)
  local saved = size
  local g = highest(x, y, 9)
  for a = 0, 39 do
    local t = a / 40 * 2 * math.pi
    terrain.add(x + 12 * math.cos(t), y + 10 * math.sin(t), 1.8, -8)
  end
  local z = g + 9
  for k = -7, 7, 0.5 do
    raise(x + k, y - 6, 1.3, z)
    raise(x + k, y + 6, 1.3, z)
    if k >= -6 and k <= 6 then
      raise(x - 7, y + k, 1.3, z)
      raise(x + 7, y + k, 1.3, z)
    end
  end
  size = 2.5
  for _, c in ipairs{{-7, -6}, {7, -6}, {-7, 6}, {7, 6}} do tower(x + c[1], y + c[2]) end
  size = 3.5
  tower(x, y)
  size = saved
  place("flag", x, y)
  place("torch", x - 7, y + 6)
  place("torch", x + 7, y + 6)
end

-- ---------------------------------------------------------------- sound

if soundOn then
  synth.voice(1, {wave = "triangle", vol = 7, attack = 2, decay = 6, sustain = 0, release = 4})
  synth.voice(2, {wave = "noise", vol = 6, attack = 9, decay = 9, sustain = 4, release = 10})
  synth.voice(3, {wave = "noise", vol = 8, attack = 0, decay = 5, sustain = 0, release = 4})
end
local function surf(strength)
  if soundOn then synth.note(2, 1200 + math.random(0, 600), 500 + math.floor(strength * 120)) end
end
local function splashSound()
  if soundOn then synth.note(3, 3000 + math.random(0, 2000), 90) end
end
local cry
local function startCry(now)
  cry = {at = now, n = math.random(2, 3), k = 0}
end
local function cries(now)
  if not soundOn or not cry then return end
  local t = now - cry.at
  if t >= cry.k * 260 then
    if cry.k >= cry.n then
      cry = nil
    else
      synth.note(1, 2300 - cry.k * 120, 180)
      cry.k = cry.k + 1
    end
  elseif t % 260 > 40 then
    synth.freq(1, 2300 - cry.k * 120 - (t % 260) * 3)
  end
end

-- ---------------------------------------------------------------- particles

local hasFx = fx and fx.available and fx.available()
local function emitter(t)
  if not hasFx then return nil end
  local ok, e = pcall(fx.emitter, t)
  return ok and e or nil
end
local spray = emitter{count = 0, shape = "block", size = 2, gravity = 420,
                      vx = {-70, 70}, vy = {-200, -70}, life = 650,
                      color = "#ffffff", color2 = "#bfe8f0", twinkle = 120}
local stars
local embers = {}  -- per torch, at night

-- Where cell (x, y) shows, in output pixels (those of fx), raised by up dots.
local function screenOf(x, y, up)
  local s, d = sandAt(x, y)
  return math.floor((OX + (x + 0.5) * CELL) * 2),
    math.floor((TOP + (y + 0.5) * CELL - s - d - (up or 0)) * 2)
end

local function puff(x, y, n)
  if spray then
    local px, py = screenOf(x, y, 3)
    pcall(spray.burst, spray, n, px, py)
  end
end

-- ---------------------------------------------------------------- the day

local lastSun, lastTint
local night = false

local function daylight(force)
  local tint, top, bottom, sun, isNight = sky.at(dayT)
  local key = string.format("%d %d %d", math.floor(sun.x * 60), math.floor(sun.z * 60), tint)
  if force or key ~= lastSun then
    lastSun = key
    local c = {}
    for k, v in pairs(COLORS) do c[k] = v end
    c.tint, c.sky, c.sun = tint, {top, bottom}, sun
    terrain.colors(c)
  end
  if isNight ~= night then
    night = isNight
    if night and not stars then
      -- Over the sky, above the sea's far edge.
      stars = emitter{count = 45, shape = "dot", x = 0, y = 0, w = 600, h = (TOP - 15) * 2,
                      vx = 0, vy = 0, life = 0,
                      color = "#ffffff", color2 = "#7080a0", twinkle = 1800}
    elseif not night and stars then
      pcall(stars.remove, stars)
      stars = nil
    end
  end
end

-- Embers over the torches at night (4 at most), again when one moved.
local emberKey = ""
local function updateEmbers()
  local spots = {}
  if night then
    for _, p in ipairs(props) do
      local _, d = sandAt(p.x, p.y)
      if p.kind == "torch" and d < 1.5 and #spots < 4 then
        local x, y = screenOf(p.x, p.y, 8)
        spots[#spots + 1] = {x, y}
      end
    end
  end
  local keys = {}
  for _, s in ipairs(spots) do keys[#keys + 1] = s[1] .. "," .. s[2] end
  local k = table.concat(keys, " ")
  if k == emberKey then return end
  emberKey = k
  for _, e in ipairs(embers) do pcall(e.remove, e) end
  embers = {}
  for _, s in ipairs(spots) do
    embers[#embers + 1] = emitter{count = 6, shape = "dot", x = s[1] - 2, y = s[2] - 2, w = 4,
                                  h = 3, vx = {-10, 10}, vy = {-45, -20}, life = 550,
                                  color = "#ffd048", color2 = "#ff6a10", twinkle = 90}
  end
end

-- ---------------------------------------------------------------- gulls

local nextGull = sys.millis() + 20000

local function gulls(now, dt, cx, cy)
  -- One lands now and then by day, on dry sand away from the hand.
  if now >= nextGull then
    nextGull = now + math.random(30000, 70000)
    local count = 0
    for _, p in ipairs(props) do if p.kind == "gull" then count = count + 1 end end
    if not night and count < 2 then
      for _ = 1, 20 do
        local x, y = math.random(3, W - 4), math.random(math.floor(H * 0.5), H - 6)
        local s, d = terrain.get(x, y)
        if d == 0 and s > SEA_LEVEL + 1 and (x - cx) ^ 2 + (y - cy) ^ 2 > 200 then
          local g = {kind = "gull", x = x, y = y, z0 = s, phase = 0, flip = math.random() < 0.5,
                     leave = now + math.random(20000, 45000), act = now + 800, peck = 0}
          table.insert(props, g)
          startCry(now)
          break
        end
      end
    end
  end
  for k = #props, 1, -1 do
    local g = props[k]
    if g.kind == "gull" then
      local _, d = sandAt(g.x, g.y)
      if now >= g.leave or d > 0.3 or night or (g.x - cx) ^ 2 + (g.y - cy) ^ 2 < 40 then
        table.remove(props, k)
        puff(g.x, g.y, 10)
        startCry(now)
      elseif now >= g.act then
        -- A few steps, or a peck at the sand.
        g.act = now + math.random(500, 1500)
        if math.random() < 0.4 then
          g.peck = now + 400
        else
          local step = (g.flip and -1 or 1) * 0.6
          if math.random() < 0.25 then g.flip = not g.flip; step = -step end
          local nx = g.x + step
          if nx > 2 and nx < W - 3 then g.x = nx end
          g.y = math.max(H * 0.45, math.min(H - 5, g.y + (math.random() - 0.5) * 0.6))
        end
      end
    end
  end
end

-- ---------------------------------------------------------------- loop

newBeach()
if arg[1] == "-c" then castle(W / 2, H * 0.74) end
if arg[2] then dayT = tonumber(arg[2]) or dayT end
local function applySea()
  local s = SEAS[seaIx]
  terrain.sea{level = SEA_LEVEL, waves = s.waves, period = s.period}
end
applySea()
daylight(true)
updateEmbers()

local HINTS = {
  "Left: build  Right: dig  Wheel: size",
  "1-6 sand dig pat tower wall water",
  "7 shell 8 flag 9 torch B boat 0 take",
  "W waves T tide Y day S save L load",
  "C castle  N new beach  M sound  Q quits",
}
local started = sys.millis()
local cx, cy = W / 2, H * 0.72      -- the cursor, cells
local mx, my = mouse.pos()
local wasDown = false
local last = sys.millis()
local foamWas, surfAt = 0, 0
local frameNo = 0
local quit = false
local debug = false
local emberAt = 0

local function handleKey(e)
  local k = e.type == "char" and e.ch:lower() or e.key
  if k == "q" or k == "esc" then quit = true
  elseif k and k:match("^[0-9]$") then toolIx = k == "0" and 10 or tonumber(k)
  elseif k == "b" then toolIx = 11
  elseif k == "tab" then toolIx = toolIx % #TOOLS + 1
  elseif k == "w" then seaIx = seaIx % #SEAS + 1; applySea()
  elseif k == "t" then tideOn = not tideOn; say(tideOn and "The tide comes and goes" or "The tide stays")
  elseif k == "y" then dayOn = not dayOn; say(dayOn and "The day goes by" or "The hour stands still")
  elseif k == "n" then newBeach(); updateEmbers()
  elseif k == "c" then castle(cx, cy); updateEmbers()
  elseif k == "s" then save()
  elseif k == "l" then load(); updateEmbers()
  elseif k == "d" then debug = not debug
  elseif k == "m" then
    soundOn = not soundOn and synth and synth.present and synth.present()
    if not soundOn and synth then synth.off() end
  elseif k == "[" then size = math.max(1.5, size - 0.5)
  elseif k == "]" then size = math.min(9, size + 0.5)
  end
end

-- The props as the card wants them, their sprites by kind and time.
local function propList(now)
  local list = {}
  for _, p in ipairs(props) do
    local sp
    local tick = now // 300 + p.phase
    if p.kind == "flag" then
      if p.fallen then sp = p.blue and S.bfallen or S.fallen
      else sp = (p.blue and (tick % 2 == 0 and S.bflag1 or S.bflag2))
                or (tick % 2 == 0 and S.flag1 or S.flag2) end
    elseif p.kind == "torch" then
      sp = (now // 150 + p.phase) % 2 == 0 and S.torch1 or S.torch2
    elseif p.kind == "gull" then
      sp = now < p.peck and S.peck or S.gull
    elseif p.kind == "boat" then
      if p.beached then sp = S.beached
      else sp = (now // 700 + p.phase) % 2 == 0 and S.boat1 or S.boat2 end
    else
      sp = S[p.kind]
    end
    local floats = p.kind == "boat" and not p.beached
    list[#list + 1] = {x = p.x, y = p.y, sprite = sp, flip = p.flip, float = floats,
                       alt = floats and (now // 700 + p.phase) % 2 or nil}
  end
  for _, c in ipairs(life) do
    if #list >= 32 then break end
    list[#list + 1] = {x = c.x, y = c.y, sprite = c.sprite, flip = c.flip, float = c.float,
                       alt = c.alt and math.max(0, math.floor(c.alt + 0.5)) or nil}
  end
  return list
end

-- ---------------------------------------------------------------- life

local function count(list, kind)
  local n = 0
  for _, c in ipairs(list) do if c.kind == kind then n = n + 1 end end
  return n
end

local function plop()
  if soundOn then synth.note(1, 260 + math.random(0, 60), 70) end
end

-- Boats: carried toward the shore when a wave lifts them, drawn back a
-- little as it goes, drifting along; aground where the water is too thin.
local function sail(dt)
  for _, p in ipairs(props) do
    if p.kind == "boat" then
      local _, d = sandAt(p.x, p.y)
      local rise = d - (p.lastD or d)
      p.lastD = d
      if d < 1 then
        p.beached = true
      else
        if p.beached then p.vy = 0 end
        p.beached = false
        p.vy = p.vy + (rise > 0 and rise * 6 or rise * 2.5)
        p.vy = p.vy * (1 - math.min(1, 1.5 * dt))
        p.vx = p.vx + (math.random() - 0.5) * dt * 0.8
        p.vx = math.max(-0.6, math.min(0.6, p.vx))
        p.x = math.max(1, math.min(W - 2, p.x + p.vx * dt))
        p.y = math.max(1, math.min(H - 2, p.y + p.vy * dt))
        if math.abs(p.vx) > 0.1 then p.flip = p.vx < 0 end
      end
    end
  end
end

local nextFish, nextFly
local function lively(now, dt)
  nextFish = nextFish or now + 3000
  nextFly = nextFly or now + 9000
  -- A fish jumps out of deep enough water now and then.
  if now >= nextFish then
    nextFish = now + math.random(2500, 7000)
    if count(life, "fish") < 2 then
      for _ = 1, 15 do
        local x, y = math.random(3, W - 4), math.random(4, math.floor(H * 0.38))
        local _, d = terrain.get(x, y)
        if d > 4 then
          life[#life + 1] = {kind = "fish", x = x, y = y, float = true, alt = 0, t = 0,
                             dur = 0.7 + math.random() * 0.4, high = 7 + math.random(0, 6),
                             flip = math.random() < 0.5, run = 1.2 + math.random()}
          puff(x, y, 4)
          break
        end
      end
    end
  end
  -- A gull goes by, high over the beach, by day.
  if now >= nextFly then
    nextFly = now + math.random(9000, 25000)
    if not night and count(life, "fly") < 2 then
      local left = math.random() < 0.5
      local y = math.random(math.floor(H * 0.3), H - 12)
      life[#life + 1] = {kind = "fly", x = left and -4 or W + 3, y = y, alt = 80 + math.random(0, 36),
                         vx = (left and 1 or -1) * (6 + math.random() * 4),
                         vy = (math.random() - 0.5) * 2, flip = not left, phase = math.random(0, 3),
                         dropAt = math.random() < 0.7 and math.random(8, W - 8) or nil}
      startCry(now)
    end
  end
  for k = #life, 1, -1 do
    local c = life[k]
    local gone = false
    if c.kind == "fish" then
      c.t = c.t + dt
      local u = c.t / c.dur
      c.alt = c.high * math.sin(math.pi * math.min(1, u))
      c.x = c.x + (c.flip and -1 or 1) * c.run * dt
      c.sprite = u < 0.35 and S.fishup or u < 0.65 and S.fishtop or S.fishdown
      if u >= 1 then
        gone = true
        puff(c.x, c.y, 5)
      end
    elseif c.kind == "fly" then
      c.x = c.x + c.vx * dt
      c.y = c.y + c.vy * dt
      c.sprite = (now // 220 + c.phase) % 2 == 0 and S.fly1 or S.fly2
      if c.dropAt and math.abs(c.x - c.dropAt) < 1 and count(life, "drop") < 2 then
        c.dropAt = nil
        life[#life + 1] = {kind = "drop", x = c.x, y = c.y, alt = c.alt - 3, vz = 0,
                           sprite = S.drop}
      end
      gone = c.x < -6 or c.x > W + 5
    elseif c.kind == "drop" then
      c.vz = c.vz + 160 * dt
      c.alt = c.alt - c.vz * dt
      local s, d = sandAt(c.x, c.y)
      if c.alt <= s + d then
        gone = true
        if d > 0.5 then
          puff(c.x, c.y, 3)
        else
          plop()
          if count(life, "splat") >= 3 then
            for _, o in ipairs(life) do  -- the oldest goes (below k: its turn comes)
              if o.kind == "splat" and o.until_ > 0 then o.until_ = 0; break end
            end
          end
          table.insert(life, {kind = "splat", x = c.x, y = c.y, sprite = S.splat,
                              flip = math.random() < 0.5, until_ = now + 90000})
          if s > SEA_LEVEL + 14 then say("Splat! Right on the castle")
          elseif (c.x - cx) ^ 2 + (c.y - cy) ^ 2 < 9 then say("Splat! That was close") end
        end
      end
    elseif c.kind == "splat" then
      local _, d = sandAt(c.x, c.y)
      gone = d > 0.3 or now > c.until_
    end
    if gone then table.remove(life, k) end
  end
end

-- What the sea does to the things: flags and torches fall with the sand
-- under them, shells roll in the foam and the waves take them.
local function weather()
  for k = #props, 1, -1 do
    local p = props[k]
    local s, d, _, f = sandAt(p.x, p.y)
    if (p.kind == "flag" or p.kind == "torch") and not p.fallen and s < p.z0 - 5 then
      if p.kind == "torch" then
        table.remove(props, k)
        puff(p.x, p.y, 6)
      else
        p.fallen = true
      end
    elseif (p.kind == "shell" or p.kind == "scallop" or p.kind == "starfish") and d > 0.4
      and f > 110 then
      p.x = math.max(1, math.min(W - 2, p.x + (math.random() - 0.5) * 1.2))
      p.y = math.max(1, math.min(H - 2, p.y + (math.random() - 0.5) * 1.2))
    end
  end
end

while not quit do
  local now = sys.millis()
  local dt = math.min(100, now - last) / 1000
  last = now
  frameNo = frameNo + 1

  -- Input: the mouse when it moves or a button is down, else the keys.
  local useKeys = false
  local clicked
  while true do
    local e = key.poll()
    if not e then break end
    if e.type == "mouse" and e.down then
      clicked = e.button  -- a click shorter than a frame still counts
    elseif e.type == "wheel" then
      size = math.max(1.5, math.min(9, size - e.n * 0.5))
    elseif e.type == "char" or e.type == "key" then
      handleKey(e)
    end
  end
  local kx = (key.held("right") and 1 or 0) - (key.held("left") and 1 or 0)
  local ky = (key.held("down") and 1 or 0) - (key.held("up") and 1 or 0)
  if kx ~= 0 or ky ~= 0 then
    cx = math.max(0, math.min(W - 1, cx + kx * 30 * dt))
    cy = math.max(0, math.min(H - 1, cy + ky * 30 * dt))
    useKeys = true
  end
  local nx, ny = mouse.pos()
  local left, right = mouse.down(0) or clicked == 0, mouse.down(1) or clicked == 1
  if (nx ~= mx or ny ~= my or left or right) and not useKeys then
    mx, my = nx, ny
    local px, py = terrain.pick(mx, my)
    if px then cx, cy = px, py end
  end
  local using = left or key.held("space")
  local tool = right and "dig" or TOOLS[toolIx]
  local pressed = (using or right) and not wasDown
  wasDown = using or right

  if using or right then
    if tool == "sand" then terrain.add(cx, cy, size, 22 * dt, 255)
    elseif tool == "dig" then terrain.add(cx, cy, size, -22 * dt)
    elseif tool == "pat" then terrain.smooth(cx, cy, size, math.min(1, 5 * dt))
    elseif tool == "water" then terrain.pour(cx, cy, size, 14 * dt)
    elseif tool == "tower" then if pressed then tower(cx, cy) end
    elseif tool == "wall" then
      if pressed then wallTop = highest(cx, cy, size) + 7 end
      raise(cx, cy, math.max(1, size * 0.6), wallTop or 20)
    elseif pressed and tool == "boat" then
      local _, d = sandAt(cx, cy)
      if d < 1.5 then say("A boat needs deeper water") else place("boat", cx, cy) end
    elseif pressed and (tool == "shell" or tool == "flag" or tool == "torch") then
      place(tool, cx, cy)
      if tool == "torch" then updateEmbers() end
    elseif pressed and tool == "take" then
      local k = nearest(cx, cy, math.max(2, size), function(p) return p.kind ~= "gull" end)
      if k then
        table.remove(props, k)
        updateEmbers()
      else
        for j, c in ipairs(life) do
          if c.kind == "splat" and (c.x - cx) ^ 2 + (c.y - cy) ^ 2 <= math.max(2, size) ^ 2 then
            table.remove(life, j)
            break
          end
        end
      end
    end
  end

  -- The sea, and the tide over four minutes when it is on.
  if tideOn then
    tideT = tideT + dt
    terrain.sea{tide = 5 * math.sin(tideT * 2 * math.pi / 240)}
  end
  terrain.step(dt * 1000)

  -- Spray where the waves hit the walls.
  local hits = terrain.splashes()
  local splashed = false
  for k = 1, math.min(#hits, 4) do
    local h = hits[k]
    if spray then
      local x, y = screenOf(h.x, h.y)
      pcall(spray.burst, spray, math.min(24, math.floor(h.power * 2)), x, y)
    end
    splashed = true
  end
  if splashed and frameNo % 3 == 0 then splashSound() end

  -- The surf: a wash of noise when foam builds up along the shore.
  if frameNo % 5 == 0 then
    local foam = 0
    for i = 4, W - 4, 8 do
      for j = 30, H - 1, 6 do
        local _, d, _, f = terrain.get(i, j)
        if d > 0 then foam = foam + f end
      end
    end
    if foam > foamWas * 1.3 + 400 and now - surfAt > 2500 then
      surf(math.min(8, foam / 600))
      surfAt = now
    end
    foamWas = foam
  end

  -- The day goes by; the things on the beach live their lives.
  if dayOn then dayT = (dayT + dt / DAY_SECONDS) % 1 end
  if frameNo % 15 == 0 then
    local wasNight = night
    daylight()
    if night ~= wasNight then updateEmbers() end
  end
  if frameNo % 10 == 0 then weather() end
  if now - emberAt > 1000 then
    emberAt = now
    updateEmbers()
  end
  gulls(now, dt, cx, cy)
  sail(dt)
  lively(now, dt)
  cries(now)

  local status
  if debug then
    local st = terrain.stats()
    status = string.format("step %dus send %dus %dB %d fps", st.step_us, st.send_us, st.bytes,
      math.floor(1 / math.max(dt, 0.001) + 0.5))
  elseif message and now < messageUntil then
    status = message
  elseif now - started < 15000 then
    status = HINTS[(now - started) // 3000 + 1]
  else
    status = string.format("%-6s %-3s %-6s tide %-3s %s", TOOLS[toolIx]:upper(),
      string.format("%g", size), SEAS[seaIx].name, tideOn and "on" or "off", sky.clock(dayT))
  end
  terrain.frame{status = status, cursor = {x = cx, y = cy, r = size}, props = propList(now)}

  local spent = sys.millis() - now
  sys.sleep(math.max(1, 33 - spent))
end

for _, e in ipairs(embers) do pcall(e.remove, e) end
if stars then pcall(stars.remove, stars) end
if spray then pcall(spray.remove, spray) end
if synth and soundOn then synth.off() end
terrain.close()
