-- nyancat [-q]: a pop-tart cat flies through space on a rainbow, among
-- twinkling stars, to an original chiptune (-q: without sound). Any key
-- quits.
--
-- The video card draws it all: the cat, the rainbow and the stars are
-- sprites of the isometric engine (termina.iso), loaded once into the card's
-- store, with colors of their own. Each frame, the ESP32 only sends where
-- they are. The engine draws people diagonal by diagonal, so each sprite
-- has its foot FOOT dots below its top, and its depth (the diagonal) says
-- which layer it is drawn in: stars, then the rainbow, then the cat.
local iso, key, sys = termina.iso, termina.key, termina.sys
local tune = require "nyancat.tune"

local FRAME_MS = 70

-- The colors, 1 to 15 of the engine's 127.
local COLORS = {
  {"sky", 0x0d3466}, {"white", 0xffffff}, {"black", 0x000000}, {"red", 0xff1a1a},
  {"orange", 0xff9900}, {"yellow", 0xffee00}, {"green", 0x33ee00}, {"blue", 0x0099ff},
  {"violet", 0x6a3dff}, {"crust", 0xffcc99}, {"frosting", 0xff99ee}, {"sprinkle", 0xff3399},
  {"fur", 0x999999}, {"cheek", 0xff9999}, {"dim", 0x7f9fcf},
}
local C = {}
for i, c in ipairs(COLORS) do C[c[1]] = i end

-- ---------------------------------------------------------------- art

-- A grid of colors, rows of columns, nil where clear.
local INK = {k = C.black, c = C.crust, p = C.frosting, m = C.sprinkle, g = C.fur,
             w = C.white, r = C.cheek}

local function art(rows)
  local g = {w = 0, h = #rows}
  for y, row in ipairs(rows) do
    g[y] = {}
    for x = 1, #row do g[y][x] = INK[row:sub(x, x)] end
    if #row > g.w then g.w = #row end
  end
  return g
end

-- The pastry: 23x17, a black outline, a crust and pink frosting with
-- sprinkles.
local BODY_W, BODY_H = 23, 17
local SPRINKLES = {{5, 3}, {11, 4}, {16, 3}, {3, 7}, {8, 6}, {14, 8}, {18, 5},
                   {6, 10}, {11, 11}, {4, 13}, {16, 12}, {9, 9}, {13, 2}}
local function body()
  local g = {w = BODY_W, h = BODY_H}
  local sprinkle = {}
  for _, p in ipairs(SPRINKLES) do sprinkle[p[2] * BODY_W + p[1]] = true end
  local R, B = BODY_W - 1, BODY_H - 1
  for y = 0, B do
    g[y + 1] = {}
    for x = 0, R do
      local edgeX, edgeY = x == 0 or x == R, y == 0 or y == B
      local c
      if edgeX and edgeY then
        c = nil  -- rounded corners
      elseif edgeX or edgeY then
        c = C.black
      elseif x == 1 or x == R - 1 or y == 1 or y == B - 1
          or ((x == 2 or x == R - 2) and (y == 2 or y == B - 2)) then
        c = C.crust
      elseif sprinkle[y * BODY_W + x] then
        c = C.sprinkle
      else
        c = C.frosting
      end
      g[y + 1][x + 1] = c
    end
  end
  return g
end

local HEAD = art {
  "..kk.......kk...",
  ".kggk.....kggk..",
  ".kgggk...kgggk..",
  ".kggggkkkggggk..",
  "kgggggggggggggk.",
  "kggwkgggggwkggk.",
  "kggkkggkggkkggk.",
  "krrgggggggggrrk.",
  "kggggkgkgkggggk.",
  ".kgggggggggggk..",
  "..kkkkkkkkkkk...",
}

local LEG = art {"kggk", ".kk."}

local TAILS = {
  art {"kkk...", "kgggkk", ".kkggg", "...kkk"},
  art {"...kkk", ".kkggg", "kgggkk", "kkk..."},
}

-- A piece of the trail: 8 wide, 3 rows a color.
local BAND = 3
local RAINBOW = {C.red, C.orange, C.yellow, C.green, C.blue, C.violet}
local function segment()
  local g = {w = 8, h = BAND * #RAINBOW}
  for y = 1, g.h do
    g[y] = {}
    local c = RAINBOW[(y - 1) // BAND + 1]
    for x = 1, 8 do g[y][x] = c end
  end
  return g
end

-- The stars' six shapes, from a dot to a burst and back, 7x7.
local STARS = {
  {{0, 0}},
  {{0, 0}, {-1, 0}, {1, 0}, {0, -1}, {0, 1}},
  {{-1, 0}, {1, 0}, {0, -1}, {0, 1}, {-2, 0}, {2, 0}, {0, -2}, {0, 2}},
  {{-2, 0}, {2, 0}, {0, -2}, {0, 2}, {-3, 0}, {3, 0}, {0, -3}, {0, 3}},
  {{-3, 0}, {3, 0}, {0, -3}, {0, 3}, {-2, -2}, {2, -2}, {-2, 2}, {2, 2}},
  {{-1, -1}, {1, -1}, {-1, 1}, {1, 1}},
}
local function star(shape)
  local g = {w = 7, h = 7}
  for y = 1, 7 do g[y] = {} end
  for _, d in ipairs(shape) do g[d[2] + 4][d[1] + 4] = C.white end
  return g
end

-- ---------------------------------------------------------------- store

local FOOT = 255  -- dots from a sprite's top to its foot
local TILE = 64   -- ground diamond height: 32 dots a diagonal

-- Sprite ids.
local S_BODY, S_HEAD, S_TAIL, S_LEG, S_RAINBOW, S_STAR = 0, 1, 2, 4, 5, 6

local function u24(n) return string.char(n & 255, n >> 8 & 255, n >> 16 & 255) end

-- Loads the colors and the sprites, each art pixel scale x scale dots.
local function load(scale)
  for i, c in ipairs(COLORS) do iso.color(i, c[2]) end
  local grids = {[S_BODY] = body(), [S_HEAD] = HEAD, [S_TAIL] = TAILS[1],
                 [S_TAIL + 1] = TAILS[2], [S_LEG] = LEG, [S_RAINBOW] = segment()}
  for i, shape in ipairs(STARS) do grids[S_STAR + i - 1] = star(shape) end
  local info = iso.info()
  local table64 = {}
  local pixels, at = {}, info.pixels
  for id = 0, 63 do
    local g = grids[id]
    if g then
      local w, h = g.w * scale, g.h * scale
      local rows = {}
      for y = 1, g.h do
        local line = {}
        for x = 1, g.w do line[x] = string.rep(string.char(g[y][x] or 0), scale) end
        local s = table.concat(line)
        for _ = 1, scale do rows[#rows + 1] = s end
      end
      local px = table.concat(rows)
      table64[#table64 + 1] = string.char(w, h, 0, FOOT) .. u24(at) .. "\0"
      pixels[#pixels + 1] = px
      at = at + #px
    else
      table64[#table64 + 1] = string.rep("\0", 8)
    end
  end
  iso.load(table.concat(table64), 256)
  iso.load(string.rep("\0", 8 * 64), info.sprites64)  -- sprites 64-127: none
  iso.load(table.concat(pixels), info.pixels)
  iso.map(16, 16, string.rep("\255", 2 * 16 * 16))     -- empty: deep space
end

-- ---------------------------------------------------------------- scene

local W, VH = iso.open()
local S = W >= 240 and 3 or 2  -- dots per art pixel
load(S)

local catX = (W - 31 * S) // 2 + 2 * S
local catY = (VH - BODY_H * S) // 2

local function depth(top, layer)
  local d = (top + FOOT) // (TILE // 2) - layer
  return d < 0 and 0 or d
end

-- Layers: the higher, the later drawn.
local L_STAR, L_RAINBOW, L_TAIL, L_CAT, L_HEAD = -5, -2, -1, 0, 1

local function person(people, sprite, x, top, layer)
  people[#people + 1] = {sprite = sprite, x = x, y = top + FOOT, depth = depth(top, -layer)}
end

local stars = {}
local function newStar(x)
  return {x = x or W + sys.random(20 * S), y = sys.random(VH) - 4 * S,
          phase = sys.random(#STARS) - 1, speed = (1 + sys.random(2)) * S}
end
for _ = 1, 40 do stars[#stars + 1] = newStar(sys.random(W + 4 * S) - 4 * S) end

-- The six frames of the flight: the body bobs, the head nods, the legs
-- paddle and the tail wags.
local BOB = {0, 0, -1, -1, -1, 0}
local NOD = {0, 1, 1, 0, 0, 0}
local PADDLE = {0, 1, 1, 0, -1, -1}
local LEGS_X = {1, 5, 14, 18}
local WAVE = 8 * S  -- width of a piece of the trail

local function scene(n)
  local people = {}
  local phase = n % 6 + 1
  for _, st in ipairs(stars) do
    person(people, S_STAR + st.phase, st.x - 3 * S, st.y - 3 * S, L_STAR)
  end
  -- The trail, from the cat back to the left edge: its pieces one dot
  -- apart, alternating, swapping every other frame.
  local tick = n // 2
  local i, right = 0, catX + 4 * S
  while right > 0 do
    local wave = (i + tick) % 2
    person(people, S_RAINBOW, right - WAVE, catY + S + wave * S, L_RAINBOW)
    right, i = right - WAVE, i + 1
  end
  local y = catY + BOB[phase] * S
  person(people, S_TAIL + tick % 2, catX - 5 * S, y + 8 * S, L_TAIL)
  person(people, S_BODY, catX, y, L_CAT)
  for k, lx in ipairs(LEGS_X) do
    person(people, S_LEG, catX + (lx + PADDLE[(phase + k) % 6 + 1]) * S,
           catY + (BODY_H - 1) * S, L_CAT)
  end
  person(people, S_HEAD, catX + (15 + NOD[phase]) * S, y + 6 * S, L_HEAD)
  return people
end

local function move()
  for i, st in ipairs(stars) do
    st.x = st.x - st.speed
    st.phase = (st.phase + 1) % #STARS
    if st.x < -4 * S then stars[i] = newStar() end
  end
end

-- ---------------------------------------------------------------- main

local quiet = arg[1] == "-q"
local music
local mouse = termina.mouse
local ok, err = pcall(function()
  sys.saver(false)
  if mouse then mouse.show(false) end
  if not quiet then music = tune.start(termina.synth, sys.millis) end
  local t0 = sys.millis()
  local n = 0
  while true do
    local start = sys.millis()
    local e = key.poll()
    if e and (e.type == "char" or e.type == "key" or (e.type == "mouse" and e.down)) then return end
    if music then music.tick() end
    iso.frame {
      tile = TILE, deep = C.sky, text = C.dim, bg = C.sky,
      status = string.format("You have flown for %d seconds", (start - t0) // 1000),
      people = scene(n),
    }
    move()
    n = n + 1
    local left = FRAME_MS - (sys.millis() - start)
    sys.sleep(left > 5 and left or 5)
  end
end)

if music then pcall(music.stop) end
iso.close()
if mouse then mouse.show(true) end
if not ok then error(err, 0) end
