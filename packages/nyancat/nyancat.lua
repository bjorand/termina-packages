-- nyancat [-q]: a pop-tart cat flies through space on a rainbow, among
-- twinkling stars, to an original chiptune (-q: without sound). Any key
-- quits.
--
-- The picture is drawn in text cells, two pixels a cell with the upper half
-- block: its foreground is the top pixel, its background the bottom one. The
-- 16 theme colors are swapped for the cat's own while it runs (the theme
-- comes back at the end), and only the cells that change are drawn again.
local term, key, sys, palette = termina.term, termina.key, termina.sys, termina.palette
local tune = require "nyancat.tune"

local FRAME_MS = 70
local HALF = 223  -- CP437 upper half block

-- The 16 colors while the cat flies, by name.
local COLORS = {
  {"sky", 0x0d3466}, {"white", 0xffffff}, {"black", 0x000000}, {"red", 0xff1a1a},
  {"orange", 0xff9900}, {"yellow", 0xffee00}, {"green", 0x33ee00}, {"blue", 0x0099ff},
  {"violet", 0x6a3dff}, {"crust", 0xffcc99}, {"frosting", 0xff99ee}, {"sprinkle", 0xff3399},
  {"fur", 0x999999}, {"cheek", 0xff9999}, {"dim", 0x7f9fcf}, {"spare", 0xcccccc},
}
local C, rgb = {}, {}
for i, c in ipairs(COLORS) do C[c[1]] = i - 1; rgb[i] = c[2] end
local SKY = C.sky

local W, H = term.cols(), (term.rows() - 1) * 2  -- the bottom row holds the counter
local TEXT_Y = term.rows() - 1

-- ---------------------------------------------------------------- sprites

-- Art: one character a pixel, "." transparent.
local INK = {k = C.black, c = C.crust, p = C.frosting, m = C.sprinkle, g = C.fur,
             w = C.white, r = C.cheek}

local function compile(rows)
  local s = {}
  for y, row in ipairs(rows) do
    for x = 1, #row do
      local ink = INK[row:sub(x, x)]
      if ink then s[#s + 1] = {x - 1, y - 1, ink} end
    end
  end
  return s
end

-- The pastry: 23x17, a black outline, a crust and pink frosting with
-- sprinkles.
local BODY_W, BODY_H = 23, 17
local SPRINKLES = {{5, 3}, {11, 4}, {16, 3}, {3, 7}, {8, 6}, {14, 8}, {18, 5},
                   {6, 10}, {11, 11}, {4, 13}, {16, 12}, {9, 9}, {13, 2}}
local function makeBody()
  local s, sprinkle = {}, {}
  for _, p in ipairs(SPRINKLES) do sprinkle[p[2] * BODY_W + p[1]] = true end
  local R, B = BODY_W - 1, BODY_H - 1
  for y = 0, B do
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
      if c then s[#s + 1] = {x, y, c} end
    end
  end
  return s
end
local BODY = makeBody()

local HEAD = compile {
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

local LEG = compile {"kggk", ".kk."}

local TAIL = {
  compile {"kkk...", "kgggkk", ".kkggg", "...kkk"},
  compile {"...kkk", ".kkggg", "kgggkk", "kkk..."},
}

-- The six frames of the flight: the body bobs, the head nods, the legs
-- paddle and the tail wags.
local BOB = {0, 0, -1, -1, -1, 0}
local NOD = {0, 1, 1, 0, 0, 0}
local PADDLE = {0, 1, 1, 0, -1, -1}
local LEGS_X = {1, 5, 14, 18}

-- The stars' six shapes, from a dot to a burst and back, as offsets.
local STAR = {
  {{0, 0}},
  {{0, 0}, {-1, 0}, {1, 0}, {0, -1}, {0, 1}},
  {{-1, 0}, {1, 0}, {0, -1}, {0, 1}, {-2, 0}, {2, 0}, {0, -2}, {0, 2}},
  {{-2, 0}, {2, 0}, {0, -2}, {0, 2}, {-3, 0}, {3, 0}, {0, -3}, {0, 3}},
  {{-3, 0}, {3, 0}, {0, -3}, {0, 3}, {-2, -2}, {2, -2}, {-2, 2}, {2, 2}},
  {{-1, -1}, {1, -1}, {-1, 1}, {1, 1}},
}

local RAINBOW = {C.red, C.orange, C.yellow, C.green, C.blue, C.violet}
local BAND = 3   -- pixels per color
local WAVE = 8   -- pixels per segment of the trail

-- ---------------------------------------------------------------- frame

-- Where the cat flies: its body a little left of the middle.
local catX = (W - 31) // 2 + 2
local catY = H // 2 - BODY_H // 2

local stars = {}
local function newStar(x)
  return {x = x or W + sys.random(20), y = sys.random(H - 4) + 1,
          phase = sys.random(#STAR) - 1, speed = 2 + sys.random(2) - 1}
end
for _ = 1, math.max(8, W * H // 320) do stars[#stars + 1] = newStar(sys.random(W) - 1) end

local px     -- this frame's pixels: y * W + x -> color, the sky left out
local function plot(x, y, c)
  if x >= 0 and x < W and y >= 0 and y < H then px[y * W + x] = c end
end
local function sprite(s, ox, oy)
  for i = 1, #s do
    local p = s[i]
    plot(ox + p[1], oy + p[2], p[3])
  end
end

local function draw(n)
  px = {}
  local phase = n % 6 + 1
  for _, st in ipairs(stars) do
    local shape = STAR[st.phase + 1]
    for i = 1, #shape do plot(st.x + shape[i][1], st.y + shape[i][2], C.white) end
  end
  -- The rainbow: segments shifted by one pixel, alternating, which swap
  -- every other frame.
  local top = catY + 1
  local tick = n // 2
  for x = 0, catX + 3 do
    local wave = ((catX - x) // WAVE + tick) % 2
    for b = 1, #RAINBOW do
      local y0 = top + wave + (b - 1) * BAND
      for j = 0, BAND - 1 do plot(x, y0 + j, RAINBOW[b]) end
    end
  end
  local bob = BOB[phase]
  sprite(TAIL[(n // 2) % 2 + 1], catX - 5, catY + bob + 8)
  sprite(BODY, catX, catY + bob)
  for i, lx in ipairs(LEGS_X) do
    sprite(LEG, catX + lx + PADDLE[(phase + i) % 6 + 1], catY + BODY_H - 1)
  end
  sprite(HEAD, catX + 15 + NOD[phase], catY + bob + 6)
end

-- The cells on screen: y * W + x -> attribute; only changes are drawn.
local shown = {}
local SKY_ATTR = SKY | SKY << 4
local function flush()
  local cells = {}
  for k in pairs(px) do
    local y, x = k // W, k % W
    cells[(y // 2) * W + x] = true
  end
  for k in pairs(cells) do
    local cy, x = k // W, k % W
    local top = px[cy * 2 * W + x] or SKY
    local bottom = px[(cy * 2 + 1) * W + x] or SKY
    local a = top | bottom << 4
    if shown[k] ~= a then term.cell(x, cy, HALF, a) end
    cells[k] = a
  end
  for k in pairs(shown) do
    if not cells[k] then term.cell(k % W, k // W, HALF, SKY_ATTR) end
  end
  shown = cells
end

local function move()
  for i, st in ipairs(stars) do
    st.x = st.x - st.speed
    st.phase = (st.phase + 1) % #STAR
    if st.x < -4 then stars[i] = newStar() end
  end
end

local function counter(ms)
  local s = string.format(" You have flown for %d seconds ", ms // 1000)
  term.put((W - #s) // 2, TEXT_Y, s, C.dim | SKY << 4)
end

-- ---------------------------------------------------------------- main

local quiet = arg[1] == "-q"

local before = palette.get()
local restore = before.tint ~= 0 and {name = before.name, tint = before.tint}
  or {name = before.name, colors = before.colors}
local savedAttr = term.attr()

-- Ctrl+C becomes a key like the others, so that the theme always comes back.
local okSys, system = pcall(require, "system")
local termios
if okSys and system.tcgetattr then
  termios = system.tcgetattr(io.stdin)
  if termios and termios.lflag then
    -- lflag is a set of flags: "-" clears one.
    pcall(function()
      system.tcsetattr(io.stdin, system.TCSANOW, {lflag = termios.lflag - system.L_ISIG})
    end)
  end
end

local music
local ok, err = pcall(function()
  palette.preview {name = "nyancat", colors = rgb}
  term.showcursor(false)
  sys.saver(false)
  term.attr(SKY_ATTR)
  term.cls()
  for y = 0, term.rows() - 1 do term.fill(y, " ", SKY_ATTR) end
  if not quiet then music = tune.start(termina.synth, sys.millis) end
  local t0 = sys.millis()
  local n = 0
  while true do
    local start = sys.millis()
    local e = key.poll()
    if e and (e.type == "char" or e.type == "key" or (e.type == "mouse" and e.down)) then return end
    if music then music.tick() end
    draw(n)
    flush()
    counter(start - t0)
    move()
    n = n + 1
    local left = FRAME_MS - (sys.millis() - start)
    sys.sleep(left > 5 and left or 5)
  end
end)

if music then pcall(music.stop) end
if termios then pcall(system.tcsetattr, io.stdin, system.TCSANOW, termios) end
palette.preview(restore)
term.attr(savedAttr)
term.cls()
term.showcursor(true)
if not ok then error(err, 0) end
