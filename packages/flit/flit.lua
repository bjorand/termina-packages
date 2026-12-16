-- flit: flap a little bird through the gaps between crystal pillars.
-- Space, Up or a click flaps; Q or Esc quits. The best score is kept.
--
-- The video card draws everything (termina.iso, used as a 2D sprite
-- engine): the art goes to its store once, then each frame only sends
-- where the sprites are. The sky is the map: diamond tiles of five dusk
-- colors, dithered where two meet. Hills, clouds, pillars, the ground and
-- the bird are "people", sprites whose foot is their top left corner. The
-- theme's colors are not touched.
--
-- The world stands still and the camera flies right: the card then moves
-- the picture it has and draws only the column that comes into view, the
-- bird and the clouds, instead of the whole screen each frame. The sky and
-- the ground repeat every LOOP dots, so that every LOOP dots the camera and
-- the world go back by as much without anything changing on the screen.
-- The card has one framebuffer: it moves the picture at once, then draws
-- what changed strip by strip, while the screen shows it. A short step
-- back would move the bird and the clouds for a moment before they are
-- drawn again where they belong, a flash. LOOP is more than half the screen
-- wide: the card then draws the whole picture again in place, the same
-- picture, and nothing shows.
local key, sys, store, iso = termina.key, termina.sys, termina.store, termina.iso
local synth = termina.synth

if not (iso and iso.info and iso.info()) then
  print("flit: needs the video card's iso engine (TERMINA 8 or later)")
  return
end
local info = iso.info()

local FRAME_MS = 33
local SPRITES = info.map - 8 * 64  -- the table of sprites 0-63 (VLINK_ISO_SPRITES)

-- ---------------------------------------------------------------- colors

local PALETTE = {
  0x2b1b4f, 0x56306e, 0xa8436f, 0xe8735a, 0xf7b267,  -- 1-5 sky, top to horizon
  0x7a4466, 0x3b2a4a,                                -- 6-7 far and near hills
  0x1d5c5a, 0x2fa58f, 0x8ee6c9,                      -- 8-10 pillar: dark, body, light
  0x6b4a2b, 0x8a6236, 0x5fbf4a, 0x3f8f34,            -- 11-14 dirt, stripe, grass, dark grass
  0xff5a3c, 0xffd23f, 0xffffff, 0x101018,            -- 15-18 bird, beak, white, black
  0xf9c9b0, 0xd9958f,                                -- 19-20 cloud, its shade
}
local FAR, NEAR = 6, 7
local DARK, BODY, LIGHT = 8, 9, 10
local DIRT, STRIPE, GRASS, GRASS2 = 11, 12, 13, 14
local RED, YELLOW, WHITE, BLACK = 15, 16, 17, 18
local CLOUD, CLOUD2 = 19, 20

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

local entries, pixels, nextAt = {}, {}, info.pixels
local function addSprite(id, w, h, dot, ax, ay)
  local data = raw(w, h, dot)
  entries[id] = string.pack("<BBBBI3B", w, h, ax or 0, ay or 0, nextAt, 0)
  pixels[#pixels + 1] = data
  nextAt = nextAt + #data
  return id
end

-- Sky tiles: a 32x16 diamond in each of the five colors.
local SKY = {}
for i = 1, 5 do
  SKY[i] = addSprite(i - 1, 32, 16, function(x, y)
    local hw = y < 8 and (y + 1) * 2 or (16 - y) * 2
    if x >= 16 - hw and x < 16 + hw then return i end
  end)
end

-- Two sprites that draw nothing, kept for their size: the card draws a
-- sprite only in the screen rows its depth may reach, which depends on the
-- tallest sprite above and below its foot. With these, a few depths reach
-- every row of the view (DEPTH, worked out once the view's height is
-- known). Every sprite takes that depth, and the card draws sprites of the
-- same depth in the order they come: the hills and clouds, the pillars,
-- the bird, the ground.
local REACH = 255
addSprite(5, 1, REACH, function() return 0 end, 0, 0)
addSprite(6, 1, REACH, function() return 0 end, 0, REACH)
local DEPTH

-- The bird, from 13x8 art drawn at three times its size.
local INK = {k = BLACK, r = RED, y = YELLOW, w = WHITE}
local function art(rows, scale)
  local w = 0
  for _, r in ipairs(rows) do w = math.max(w, #r) end
  return w * scale, #rows * scale, function(x, y)
    local row = rows[y // scale + 1]
    local ch = row:sub(x // scale + 1, x // scale + 1)
    return INK[ch]
  end
end
local BIRD = {
  addSprite(7, art({
    "...kkkkk.....",
    "..krrrrwwk...",
    ".kkkrrrwkwk..",
    "kwwwkrrrrkkk.",
    "kwwwkrrrkyyyk",
    ".kkkyyyykkkk.",
    "..kyyyyyk....",
    "...kkkkk.....",
  }, 3)),
  addSprite(8, art({
    "...kkkkk.....",
    "..krrrrwwk...",
    ".krrrrrwkwk..",
    "krrrrrrrrkkk.",
    "kkkkkrrrkyyyk",
    "kwwwwkyykkkk.",
    ".kkkkyyyk....",
    "...kkkkk.....",
  }, 3)),
}
local BIRD_W, BIRD_H = 39, 24

-- Pillars: a 36-dot body, 128 tall, stacked as needed; a wider cap.
local PW, SEG, CAPW, CAPH = 36, 128, 42, 14
local function pillarShade(u, w)
  if u <= 1 or u >= w - 3 then return DARK end
  if u >= 4 and u <= 9 then return LIGHT end
  if u == w - 6 then return DARK end
  return BODY
end
local PILLAR = addSprite(9, PW, SEG, function(x) return pillarShade(x, PW) end)
local CAP = addSprite(10, CAPW, CAPH, function(x, y)
  if y <= 1 or y >= CAPH - 2 then return DARK end
  return pillarShade(x, CAPW)
end)

-- The ground: grass over dirt in diagonal stripes, 64 wide, repeated.
local GW, GH = 64, 40
local GROUND = addSprite(11, GW, GH, function(x, y)
  if y < 4 then return GRASS end
  if y < 6 then return GRASS2 end
  return ((x + y) // 8) % 2 == 0 and DIRT or STRIPE
end)

-- Hills: two halves of a 2 * HW loop, a far ridge behind a near one.
local HW, HH = 192, 56  -- HILL_LOOP: twice LOOP
local HILL_LOOP = 2 * HW
local function ridge(x, a, b, c)
  local t = x * 2 * math.pi / HILL_LOOP
  return a + b * math.sin(2 * t) + c * math.sin(5 * t + 1)
end
local HILLS = {}
for i = 1, 2 do
  HILLS[i] = addSprite(11 + i, HW, HH, function(x, y)
    local gx = x + (i - 1) * HW
    if y >= HH - ridge(gx, 22, 7, 4) then return NEAR end
    if y >= HH - ridge(gx, 40, 9, 5) then return FAR end
  end)
end

-- A cloud: three puffs on a flat base, shaded underneath.
local CW, CH = 48, 18
local CLOUDSPR = addSprite(14, CW, CH, function(x, y)
  local function puff(cx, cy, r) return (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r end
  if y < CH - 2 and (puff(14, 10, 8) or puff(26, 8, 8) or puff(36, 11, 7)) then
    return y >= CH - 6 and CLOUD2 or CLOUD
  end
end)

-- ---------------------------------------------------------------- screen

local W, VIEWH
local GROUND_Y          -- top of the ground
local FH                -- the sky over it
local GAP, SPACING = 0, 200
local BIRD_X = 70
local GRAVITY, FLAP, FALL_MAX, SPEED = 0.95, -9.5, 12, 3

-- The map: the sky. Diagonal d of tiles (x + y = d) lies at screen row
-- d * 8 - CAMY; columns x - y = k at 16 k + 16 - camera x. A 52x52 map,
-- seen from diagonal 18 to 84, has columns -18 to 18 there: they cover
-- the screen for camera x from CAMX to CAMX + LOOP.
local MAPN, CAMX, CAMY = 52, -230, 152
local LOOP = 192  -- the sky (64) and the ground (16) repeat within it
local OFF = 0     -- the camera: CAMX + OFF, OFF from 0 to LOOP - 1
local wraps = 0   -- how many times the camera went back by LOOP

local function skyMap()
  local t = {}
  local first, last = 18, 84
  local function band(d)
    return math.max(0, math.min(4, (d - first) * 5 // (last - first)))
  end
  for y = 0, MAPN - 1 do
    for x = 0, MAPN - 1 do
      local d = x + y
      local b = band(d)
      -- The last row of diamonds of a band takes the next one's color one
      -- in two.
      if band(d + 1) > b and x % 2 == 0 then b = b + 1 end
      t[#t + 1] = string.char(SKY[b + 1], 0xFF)
    end
  end
  return table.concat(t)
end

-- A person at world position (wx, sy), its top left corner: on the screen
-- at wx - OFF, sy.
local people, np = {}, 0
local function put(sprite, wx, sy)
  np = np + 1
  local p = people[np]
  if not p then p = {}; people[np] = p end
  p.sprite, p.x, p.y, p.depth = sprite, wx + CAMX, sy + CAMY, DEPTH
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

local G = {}
local best = store.get("flit.best", 0)
local clouds = {}

local function reset()
  G.state = "ready"   -- ready, play, fall, over
  G.y, G.v = FH // 2 - BIRD_H // 2, 0
  G.pillars = {}  -- in world x: on the screen at x - OFF
  G.score = 0
  G.frame = 0
  G.wing = 1
  G.overAt = 0
end

local function newPillar(x)
  local lo, hi = CAPH + 20, FH - GAP - CAPH - 20
  G.pillars[#G.pillars + 1] = {x = x, gap = lo + sys.random(math.max(1, hi - lo + 1)) - 1}
end

local function hit()
  local x0, y0 = BIRD_X + 3, G.y + 3
  local x1, y1 = BIRD_X + BIRD_W - 4, G.y + BIRD_H - 3
  if y1 >= FH then return true end
  for _, p in ipairs(G.pillars) do
    local px = p.x - OFF
    if x1 >= px - 3 and x0 <= px + PW + 2 then
      if y0 < p.gap or y1 >= p.gap + GAP then return true end
    end
  end
  return false
end

-- The camera flies on by SPEED; the clouds drift back more slowly.
local function fly()
  OFF = OFF + SPEED
  for _, c in ipairs(clouds) do
    c.x = c.x + SPEED - c.speed
    if c.x - OFF < -CW then c.x = OFF + W + sys.random(80); c.y = 10 + sys.random(FH // 3) end
  end
  if OFF >= LOOP then
    -- Back by LOOP, the world with it: the screen does not change.
    OFF = OFF - LOOP
    wraps = wraps + 1
    for _, p in ipairs(G.pillars) do p.x = p.x - LOOP end
    for _, c in ipairs(clouds) do c.x = c.x - LOOP end
  end
end

local function step()
  G.frame = G.frame + 1
  if G.state == "ready" then
    G.y = FH // 2 - BIRD_H // 2 + math.floor(6 * math.sin(G.frame / 8) + 0.5)
    G.wing = (G.frame // 5) % 2 + 1
    fly()
    return
  end
  if G.state == "over" then return end
  G.v = math.min(G.v + GRAVITY, FALL_MAX)
  G.y = math.max(-BIRD_H // 2, G.y + G.v)
  G.wing = G.v < 0 and (G.frame // 3) % 2 + 1 or 2
  if G.state == "fall" then
    if G.y + BIRD_H >= FH + 4 then
      G.y = FH + 4 - BIRD_H
      G.state, G.overAt = "over", sys.millis()
    end
    return
  end
  -- Playing: the camera flies on.
  fly()
  for _, p in ipairs(G.pillars) do
    if not p.passed and p.x - OFF + PW < BIRD_X then
      p.passed = true
      G.score = G.score + 1
      beep(2, 1568, 90)
    end
  end
  if G.pillars[1] and G.pillars[1].x - OFF + CAPW < 0 then table.remove(G.pillars, 1) end
  local last = G.pillars[#G.pillars]
  if not last or last.x - OFF < W - SPACING then
    newPillar(last and last.x + SPACING or OFF + W + 20)
  end
  if hit() then
    beep(3, 900, 250)
    G.state = "fall"
    G.v = math.min(G.v, 0)
    if G.score > best then
      best = G.score
      store.set("flit.best", best)
    end
  end
end

-- The sprites of this frame.
local function scene()
  np = 0
  -- The hills stand at multiples of HW in the world before the wraps:
  -- here they start at hx, a multiple of HILL_LOOP back, so that the halves
  -- keep their order.
  local hx = -((wraps * LOOP) % HILL_LOOP)
  for i = 0, 3 do put(HILLS[i % 2 + 1], hx + i * HW, GROUND_Y - HH + 2) end
  for _, c in ipairs(clouds) do put(CLOUDSPR, math.floor(c.x), c.y) end
  for _, p in ipairs(G.pillars) do
    local top, bottom = p.gap, p.gap + GAP
    put(CAP, p.x - 3, top - CAPH)
    local y = top - CAPH - SEG
    while y > -SEG do put(PILLAR, p.x, y); y = y - SEG end
    put(CAP, p.x - 3, bottom)
    y = bottom + CAPH
    while y < GROUND_Y do put(PILLAR, p.x, y); y = y + SEG end
  end
  put(BIRD[G.wing], OFF + BIRD_X, math.floor(G.y + 0.5))
  -- The ground's stripes repeat every 16 dots: it stays where it is.
  for i = 0, (W + LOOP) // GW + 1 do put(GROUND, i * GW, GROUND_Y) end
  for i = #people, np + 1, -1 do people[i] = nil end
end

local function status()
  if G.state == "ready" then
    return string.format("Space, Up or click to flap - Q quits      Best %d", best)
  elseif G.state == "over" then
    return string.format("Game over! Score %d, best %d - Space: again", G.score, best)
  end
  return string.format("Score %d                                  Best %d", G.score, best)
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

local ok, err = pcall(function()
  W, VIEWH = iso.open()
  -- The card draws a rectangle of world rows [top, bottom) with the depths
  -- from (top - REACH - 8) // 8 - 1 to (bottom + REACH) // 8 + 1 (8: half a
  -- tile). The narrowest choice is that of one row: the last of the view
  -- for the first bound, the first for the second.
  local lo = (CAMY + VIEWH - 1 - REACH - 8) // 8 - 1
  local hi = (CAMY + 1 + REACH) // 8 + 1
  assert(lo <= hi, "flit: the view is too tall for the card's depths")
  DEPTH = hi
  GROUND_Y = VIEWH - GH
  FH = GROUND_Y
  GAP = math.max(110, FH * 27 // 100)
  -- The art: colors, an empty sprite table with ours, the sky, the pixels.
  for i, c in ipairs(PALETTE) do iso.color(i, c) end
  local tbl = {}
  for id = 0, 63 do tbl[id + 1] = entries[id] or string.rep("\0", 8) end
  iso.load(table.concat(tbl), SPRITES)
  iso.load(string.rep("\0", 8 * 64), info.sprites64)
  assert(nextAt <= info.dark, "flit: the art does not fit in the card's store")
  iso.load(table.concat(pixels), info.pixels)
  iso.map(MAPN, MAPN, skyMap())
  for i = 1, 3 do
    clouds[i] = {x = sys.random(W), y = 10 + sys.random(FH // 3), speed = 0.4 + i * 0.2}
  end
  sys.saver(false)
  reset()
  while true do
    local start = sys.millis()
    local e = key.poll()
    while e do
      local a = action(e)
      if a == "quit" then return end
      if a == "flap" then
        if G.state == "ready" then
          G.state = "play"
          G.v = FLAP
          beep(1, 520, 70)
        elseif G.state == "play" then
          G.v = FLAP
          beep(1, 520, 70)
        elseif G.state == "over" and start - G.overAt > 500 then
          reset()
        end
      end
      e = key.poll()
    end
    step()
    scene()
    iso.frame {x = CAMX + OFF, y = CAMY, deep = 1, tile = 16, people = people, status = status(),
               text = WHITE, fg = WHITE, bg = BLACK, line = DARK}
    local left = FRAME_MS - (sys.millis() - start)
    sys.sleep(left > 2 and left or 2)
  end
end)

if snd then pcall(synth.off) end
pcall(iso.close)
if not ok then error(err, 0) end
