-- flit: flap a little bird through the gaps between crystal pillars.
-- Space, Up or a click flaps; Q or Esc quits. The best score is kept.
--
-- The video card draws it all from a list of shapes (termina.gpu): the sky,
-- the hills and the pillars are boxes and polygons, the bird, the clouds and
-- the ground sprites, kept in the card's memory. Each frame lists the
-- whole picture again, and only the list goes to the card.
local key, sys, store, gpu = termina.key, termina.sys, termina.store, termina.gpu
local synth = termina.synth

if not (gpu and gpu.sprite and gpu.available()) then
  print("flit: needs TERMINA 9.29 or later, and its video card up to date")
  return
end

local floor, sin, min, max = math.floor, math.sin, math.min, math.max
local W, H = 300, 512

-- ---------------------------------------------------------------- colors

local FAR, NEAR = 6, 7
local DARK, BODY, LIGHT = 8, 9, 10
local DIRT, STRIPE, GRASS, GRASS2 = 11, 12, 13, 14
local RED, YELLOW, WHITE, BLACK = 15, 16, 17, 18
local CLOUD, CLOUD2 = 19, 20
local SUN, GLOW, GLOW2 = 21, 22, 23
local SKY, BANDS = 32, 32  -- the sky's colors, top to horizon
local COLORS = {
  [FAR] = 0x7a4466, [NEAR] = 0x3b2a4a,
  [DARK] = 0x1d5c5a, [BODY] = 0x2fa58f, [LIGHT] = 0x8ee6c9,
  [DIRT] = 0x6b4a2b, [STRIPE] = 0x8a6236, [GRASS] = 0x5fbf4a, [GRASS2] = 0x3f8f34,
  [RED] = 0xff5a3c, [YELLOW] = 0xffd23f, [WHITE] = 0xffffff, [BLACK] = 0x101018,
  [CLOUD] = 0xf9c9b0, [CLOUD2] = 0xd9958f,
  [SUN] = 0xfff0b8, [GLOW] = 0xfcc87c, [GLOW2] = 0xf4a066,
}
do
  local stops = {0x2b1b4f, 0x56306e, 0xa8436f, 0xe8735a, 0xf7b267}
  for i = 0, BANDS - 1 do
    local t = i * (#stops - 1) / (BANDS - 1)
    local k = min(floor(t), #stops - 2)
    local a, b, c = stops[k + 1], stops[k + 2], 0
    for shift = 0, 16, 8 do
      local u, v = a >> shift & 255, b >> shift & 255
      c = c | floor(u + (v - u) * (t - k) + 0.5) << shift
    end
    COLORS[SKY + i] = c
  end
end

-- ---------------------------------------------------------------- sprites

-- Pixels of a w x h sprite from dot(x, y) (0: clear), row by row.
local function raw(w, h, dot)
  local rows = {}
  for y = 0, h - 1 do
    local r = {}
    for x = 0, w - 1 do r[x + 1] = dot(x, y) or 0 end
    rows[y + 1] = string.char(table.unpack(r))
  end
  return table.concat(rows)
end

local sprites = {}
local function addSprite(w, h, dot)
  sprites[#sprites + 1] = {w = w, h = h, px = raw(w, h, dot)}
  return #sprites
end

-- The bird, 13x8 art drawn at three times its size.
local INK = {k = BLACK, r = RED, y = YELLOW, w = WHITE}
local function art(rows)
  return addSprite(#rows[1], #rows, function(x, y) return INK[rows[y + 1]:sub(x + 1, x + 1)] end)
end
local BIRD = {
  art {
    "...kkkkk.....",
    "..krrrrwwk...",
    ".kkkrrrwkwk..",
    "kwwwkrrrrkkk.",
    "kwwwkrrrkyyyk",
    ".kkkyyyykkkk.",
    "..kyyyyyk....",
    "...kkkkk.....",
  },
  art {
    "...kkkkk.....",
    "..krrrrwwk...",
    ".krrrrrwkwk..",
    "krrrrrrrrkkk.",
    "kkkkkrrrkyyyk",
    "kwwwwkyykkkk.",
    ".kkkkyyyk....",
    "...kkkkk.....",
  },
}
local BIRD_W, BIRD_H = 39, 24

-- The ground: grass over dirt in diagonal stripes, 64 wide, repeated.
local GW, GH = 64, 40
local GROUND = addSprite(GW, GH, function(x, y)
  if y < 4 then return GRASS end
  if y < 6 then return GRASS2 end
  return ((x + y) // 8) % 2 == 0 and DIRT or STRIPE
end)

-- A cloud: three puffs on a flat base, shaded underneath.
local CW, CH = 48, 18
local CLOUDSPR = addSprite(CW, CH, function(x, y)
  local function puff(cx, cy, r) return (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r end
  if y < CH - 2 and (puff(14, 10, 8) or puff(26, 8, 8) or puff(36, 11, 7)) then
    return y >= CH - 6 and CLOUD2 or CLOUD
  end
end)

-- ---------------------------------------------------------------- scenery

local GROUND_Y = H - GH
local FH = GROUND_Y  -- the sky over the ground

-- A ridge: its height every STEP dots, HILL_LOOP dots of it, repeated.
local STEP, HILL_LOOP = 12, 384
local function ridge(a, b, c, phase)
  local t = {}
  for i = 0, HILL_LOOP // STEP - 1 do
    local u = i * STEP * 2 * math.pi / HILL_LOOP
    t[i] = floor(a + b * sin(2 * u + phase) + c * sin(5 * u + 1 + phase) + 0.5)
  end
  return t
end
local RIDGE_FAR, RIDGE_NEAR = ridge(62, 14, 7, 2), ridge(30, 9, 5, 0)

local corners = {}
local function hills(heights, off, color)
  local n = HILL_LOOP // STEP
  local first = floor(off) // STEP
  local x, k = first * STEP - floor(off), 0
  while true do
    corners[k + 1], corners[k + 2] = x, GROUND_Y - heights[(first + k // 2) % n]
    k = k + 2
    if x >= W then break end
    x = x + STEP
  end
  corners[k + 1], corners[k + 2] = x, GROUND_Y
  corners[k + 3], corners[k + 4] = corners[1], GROUND_Y
  for i = #corners, k + 5, -1 do corners[i] = nil end
  gpu.poly(corners, color)
end

-- A length of pillar, w dots wide.
local function shaft(x, y, w, h)
  gpu.box(x, y, w, h, DARK)
  gpu.box(x + 2, y, w - 5, h, BODY)
  gpu.box(x + 4, y, 6, h, LIGHT)
  gpu.box(x + w - 6, y, 1, h, DARK)
end

local PW, CAPW, CAPH = 36, 42, 14
local function cap(x, y)
  shaft(x, y, CAPW, CAPH)
  gpu.box(x, y, CAPW, 2, DARK)
  gpu.box(x, y + CAPH - 2, CAPW, 2, DARK)
end

-- ---------------------------------------------------------------- sound

local snd = synth and synth.present and synth.present()
if snd then
  synth.voice(1, {wave = "pulse", duty = 96, vol = 9, attack = 0, decay = 3, sustain = 0, release = 1})
  synth.voice(2, {wave = "pulse", duty = 128, vol = 8, attack = 0, decay = 5, sustain = 0, release = 2})
  synth.voice(3, {wave = "noise", vol = 12, attack = 0, decay = 6, sustain = 0, release = 3})
end
local function beep(v, hz, ms) if snd then synth.note(v, hz, ms) end end

-- ---------------------------------------------------------------- game

-- Speeds are in dots per TICK, the length of a step in ms.
local TICK = 1000 / 60
local GAP, SPACING = 127, 200
local BIRD_X = 70
local GRAVITY, FLAP, FALL_MAX, SPEED = 0.2375, -4.75, 6, 1.5

local G = {}
local best = store.get("flit.best", 0)
local clouds = {}
local dist = 0  -- flown so far: the hills and the ground follow it

local function reset()
  G.state = "ready"   -- ready, play, fall, over
  G.y, G.v = FH // 2 - BIRD_H // 2, 0
  G.pillars = {}      -- x: on the screen
  G.shards = {}
  G.score = 0
  G.frame = 0
  G.wing = 1
  G.overAt = 0
  G.record = false
end

local function newPillar(x)
  local lo, hi = CAPH + 20, FH - GAP - CAPH - 20
  G.pillars[#G.pillars + 1] = {x = x, gap = lo + sys.random(max(1, hi - lo + 1)) - 1}
end

local function hit()
  local x0, y0 = BIRD_X + 3, G.y + 3
  local x1, y1 = BIRD_X + BIRD_W - 4, G.y + BIRD_H - 3
  if y1 >= FH then return true end
  for _, p in ipairs(G.pillars) do
    if x1 >= p.x - 3 and x0 <= p.x + PW + 2 then
      if y0 < p.gap or y1 >= p.gap + GAP then return true end
    end
  end
  return false
end

-- The world goes by; the clouds more slowly.
local function fly()
  dist = dist + SPEED
  for _, c in ipairs(clouds) do
    c.x = c.x - c.speed
    if c.x < -CW * c.scale then
      c.x = W + sys.random(80)
      c.y = 10 + sys.random(FH // 3)
    end
  end
end

local function shatter()
  for i = 1, 16 do
    G.shards[i] = {x = BIRD_X + BIRD_W / 2, y = G.y + BIRD_H / 2, vx = (sys.random(100) - 50) / 16,
                   vy = -sys.random(100) / 20, size = 2 + sys.random(4),
                   color = i % 3 == 0 and YELLOW or i % 3 == 1 and RED or WHITE}
  end
end

local function step()
  G.frame = G.frame + 1
  for i = #G.shards, 1, -1 do
    local s = G.shards[i]
    s.x, s.y, s.vy = s.x + s.vx, s.y + s.vy, s.vy + GRAVITY
    if s.y > H then table.remove(G.shards, i) end
  end
  if G.state == "ready" then
    G.y = FH // 2 - BIRD_H // 2 + 6 * sin(G.frame / 16)
    G.wing = (G.frame // 10) % 2 + 1
    fly()
    return
  end
  if G.state == "over" then return end
  G.v = min(G.v + GRAVITY, FALL_MAX)
  G.y = max(-BIRD_H // 2, G.y + G.v)
  G.wing = G.v < 0 and (G.frame // 6) % 2 + 1 or 2
  if G.state == "fall" then
    if G.y + BIRD_H >= FH + 4 then
      G.y = FH + 4 - BIRD_H
      G.state, G.overAt = "over", sys.millis()
    end
    return
  end
  fly()
  for _, p in ipairs(G.pillars) do
    p.x = p.x - SPEED
    if not p.passed and p.x + PW < BIRD_X then
      p.passed = true
      G.score = G.score + 1
      beep(2, 1568, 90)
    end
  end
  if G.pillars[1] and G.pillars[1].x + CAPW < 0 then table.remove(G.pillars, 1) end
  local last = G.pillars[#G.pillars]
  if not last or last.x < W - SPACING then newPillar(last and last.x + SPACING or W + 20) end
  if hit() then
    beep(3, 900, 250)
    G.state = "fall"
    G.v = min(G.v, 0)
    shatter()
    if G.score > best then
      best, G.record = G.score, true
      store.set("flit.best", best)
    end
  end
end

-- ---------------------------------------------------------------- picture

-- Text centered on the screen, with its shadow.
local function title(y, s, color, scale)
  local x = (W - #s * 6 * scale + scale) // 2
  local d = min(scale, 2)
  gpu.text(x + d, y + d, s, BLACK, scale)
  gpu.text(x, y, s, color, scale)
end

local function draw()
  gpu.cls(SKY)
  for i = 1, BANDS - 1 do gpu.box(0, i * FH // BANDS, W, FH // BANDS + 1, SKY + i) end
  gpu.disc(215, 385, 46, GLOW2)
  gpu.disc(215, 385, 36, GLOW)
  gpu.disc(215, 385, 27, SUN)
  hills(RIDGE_FAR, dist * 0.15, FAR)
  for _, c in ipairs(clouds) do gpu.sprite(CLOUDSPR, c.x, c.y, c.scale) end
  hills(RIDGE_NEAR, dist * 0.4, NEAR)
  for _, p in ipairs(G.pillars) do
    local x, bottom = floor(p.x), p.gap + GAP
    shaft(x, 0, PW, p.gap - CAPH)
    cap(x - 3, p.gap - CAPH)
    shaft(x, bottom + CAPH, PW, GROUND_Y - bottom - CAPH)
    cap(x - 3, bottom)
  end
  -- Upside down once it hit something.
  local down = G.state == "fall" or G.state == "over"
  gpu.sprite(BIRD[G.wing], BIRD_X, G.y + 0.5, 3, false, down)
  for x = -(floor(dist) % GW), W, GW do gpu.sprite(GROUND, x, GROUND_Y) end
  for _, s in ipairs(G.shards) do gpu.box(s.x, s.y, s.size, s.size, s.color) end
  if G.state == "ready" then
    title(90, "FLIT", YELLOW, 8)
    title(300, "Space, Up or click to flap", WHITE, 1)
    title(316, "Q quits", WHITE, 1)
    title(335, "Best " .. best, WHITE, 2)
  elseif G.state == "over" then
    title(120, "GAME OVER", RED, 4)
    title(175, "Score " .. G.score, WHITE, 3)
    title(210, G.record and "New best!" or "Best " .. best, YELLOW, 2)
    title(300, "Space: again   Q: quit", WHITE, 1)
  else
    title(30, tostring(G.score), WHITE, 6)
  end
  gpu.show()
end

-- ---------------------------------------------------------------- main

-- What a key event means: "flap", "quit" or nil.
local function action(e)
  if e.type == "char" then
    local ch = e.ch:lower()
    if ch == "q" or ch == "\27" then return "quit" end
    if ch == " " or ch == "w" or ch == "z" then return "flap" end
  elseif e.type == "key" then
    if e.key == "esc" then return "quit" end
    if e.key == "up" or e.key == "space" or e.key == "enter" then return "flap" end
  elseif e.type == "mouse" and e.down then
    return "flap"
  end
end

local shown, t0 = 0, 0  -- pictures, and since when

local ok, err = pcall(function()
  gpu.open{colors = COLORS}
  gpu.sprites(sprites)
  for i = 1, 4 do
    clouds[i] = {x = sys.random(W), y = 10 + sys.random(FH // 3), speed = 0.1 + i * 0.1,
                 scale = i > 2 and 2 or 1}
  end
  sys.saver(false)
  reset()
  t0 = sys.millis()
  local at = t0  -- when the next step is due
  while true do
    local e = key.poll()
    while e do
      local a = action(e)
      if a == "quit" then return end
      if a == "flap" then
        if G.state == "ready" or G.state == "play" then
          G.state = "play"
          G.v = FLAP
          beep(1, 520, 70)
        elseif G.state == "over" and sys.millis() - G.overAt > 500 then
          reset()
        end
      end
      e = key.poll()
    end
    -- The steps due by now, so that the game keeps its pace whatever the
    -- time a picture takes; after a long stop it goes on from where it was.
    local now = sys.millis()
    if now - at > 100 then at = now end
    while at <= now do
      step()
      at = at + TICK
    end
    draw()
    shown = shown + 1
    sys.sleep(max(1, math.ceil(at - sys.millis())))
  end
end)

if snd then pcall(synth.off) end
pcall(gpu.close)
if not ok then error(err, 0) end
sys.log(("flit: %.1f pictures a second"):format(shown * 1000 / max(1, sys.millis() - t0)))
