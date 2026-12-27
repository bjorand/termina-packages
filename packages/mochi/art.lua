-- mochi art: colors, tiles and sprites, drawn at start-up into the video
-- card's iso store. Round things are shaded blobs (a ramp of colors, dithered)
-- with a dark outline; faces and small things are pixel art, one letter a dot.
local things = require "mochi.things"
local M = {}

-- ---------------------------------------------------------------- colors

-- Colors with a name; the ones of the sky, the fur and the stars are set
-- while the program runs (look.lua).
local COLORS = {
  {"ink", 0x4a3040}, {"white", 0xffffff}, {"pink", 0xff9fb0}, {"pinkDk", 0xf07890},
  {"eye", 0x38243a}, {"tongue", 0xff7f8f}, {"text", 0xfff6e4}, {"bar", 0x4a3040},
  {"fur1", 0}, {"fur2", 0}, {"fur3", 0}, {"fur4", 0},
  {"leaf1", 0x3f8f4f}, {"leaf2", 0x5fb55a}, {"leaf3", 0x8ed66e}, {"leaf4", 0xbdec8c},
  {"grass1", 0x6cc067}, {"grass2", 0x7fce70}, {"grass3", 0x97dc7c},
  {"hillA1", 0x82c9a0}, {"hillA2", 0x98d8ac}, {"hillA3", 0xb0e4ba},
  {"hillB1", 0x5fb57c}, {"hillB2", 0x74c688}, {"hillB3", 0x8cd596},
  {"wood1", 0x7a4a38}, {"wood2", 0xa86c48}, {"wood3", 0xcb8f5c}, {"wood4", 0xe6b47c},
  {"red1", 0xb83a4c}, {"red2", 0xe2565c}, {"red3", 0xf77f74}, {"red4", 0xffae9a},
  {"wall1", 0xd8bd98}, {"wall2", 0xf2dfba}, {"wall3", 0xfff4d8},
  {"glow1", 0xffc85a}, {"glow2", 0xffe89a}, {"iron", 0x5c5068},
  {"cloud1", 0xd6e6f6}, {"cloud2", 0xffffff},
  {"sun1", 0xffc94d}, {"sun2", 0xffe27a}, {"moon1", 0xe8dcb4}, {"moon2", 0xfff8dc},
  {"star1", 0}, {"star2", 0}, {"star3", 0}, {"star4", 0},
  {"plate1", 0xe4bf94}, {"plate2", 0xfbe6c4}, {"plate3", 0xfff6e2},
  {"sel", 0xff8ba0}, {"empty", 0xd9bb9a},
  {"blue1", 0x4f8fd0}, {"blue2", 0x7ab8ec}, {"blue3", 0xb8e2ff},
  {"lilac1", 0x9a78d0}, {"lilac2", 0xc4a4f0},
}
M.SKY = 8  -- colors of the sky, from the top to the horizon
for i = 1, M.SKY do COLORS[#COLORS + 1] = {"sky" .. i, 0} end

M.C, M.BASE = {}, {}
for i, c in ipairs(COLORS) do
  M.C[c[1]] = i
  M.BASE[i] = c[2]
end
local C = M.C

local SHADOW = 0xFF  -- darkens what is under it
local INK = {
  k = C.ink, w = C.white, p = C.pink, P = C.pinkDk, e = C.eye, t = C.tongue,
  a = C.leaf1, b = C.leaf2, c = C.leaf3, d = C.leaf4,
  r = C.red2, R = C.red1, s = C.red3, y = C.glow1, Y = C.glow2,
  o = C.wood3, O = C.wood2, n = C.wood1, m = C.wood4,
  B = C.blue1, u = C.blue2, U = C.blue3, l = C.lilac2, L = C.lilac1,
  f = C.fur3, F = C.fur2, g = C.fur1, h = C.fur4, x = C.empty,
  v = C.wall2, V = C.wall3, i = C.iron,
}

-- ---------------------------------------------------------------- canvas

local BAYER = {[0] = 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5}
local function bayer(x, y) return (BAYER[(y % 4) * 4 + x % 4] + 0.5) / 16 end

local Canvas = {}
Canvas.__index = Canvas
local function canvas(w, h) return setmetatable({w = w, h = h}, Canvas) end

function Canvas:set(x, y, c)
  if x >= 0 and y >= 0 and x < self.w and y < self.h then self[y * self.w + x] = c end
end
function Canvas:get(x, y)
  if x >= 0 and y >= 0 and x < self.w and y < self.h then return self[y * self.w + x] or 0 end
  return 0
end

function Canvas:rect(x0, y0, w, h, c)
  for y = y0, y0 + h - 1 do
    for x = x0, x0 + w - 1 do self:set(x, y, c) end
  end
end

-- A shaded blob: ramp from dark to light, the light from above, a little
-- from the side (side: 0 keeps it symmetrical). power 2 is an ellipse, more
-- is squarer; pear widens the bottom. only: paint over these dots alone.
function Canvas:blob(cx, cy, rx, ry, ramp, o)
  o = o or {}
  local pow, pear, side = o.power or 2, o.pear or 0, o.side or 0
  local n = #ramp
  for y = math.max(0, math.floor(cy - ry)), math.min(self.h - 1, math.ceil(cy + ry)) do
    local dy = (y + 0.5 - cy) / ry
    if dy > -1 and dy < 1 then
      local half = rx * (1 - math.abs(dy) ^ pow) ^ (1 / pow) * (1 + pear * dy)
      for x = math.max(0, math.floor(cx - half)), math.min(self.w - 1, math.ceil(cx + half)) do
        local dx = (x + 0.5 - cx) / half
        if dx > -1 and dx < 1 and not (o.over and self:get(x, y) == 0) then
          local e = dx * half / rx
          local z = 1 - e * e - dy * dy
          z = z > 0 and z ^ 0.5 or 0
          local l = 0.42 + 0.5 * z - 0.42 * dy - side * e + (o.lift or 0)
          local k = math.floor(l * n + (bayer(x, y) - 0.5) * (o.dither or 0.6)) + 1
          self[y * self.w + x] = ramp[k < 1 and 1 or k > n and n or k]
        end
      end
    end
  end
  return self
end

-- A one-dot outline around what is drawn.
function Canvas:outline(c)
  local add = {}
  for y = 0, self.h - 1 do
    for x = 0, self.w - 1 do
      if self:get(x, y) == 0 and (self:get(x - 1, y) > 0 or self:get(x + 1, y) > 0
          or self:get(x, y - 1) > 0 or self:get(x, y + 1) > 0) then
        add[#add + 1] = y * self.w + x
      end
    end
  end
  for _, i in ipairs(add) do self[i] = c end
  return self
end

-- Pixel art over the canvas, its top left corner at (x, y).
function Canvas:art(x, y, rows)
  for j, r in ipairs(rows) do
    for i = 1, #r do
      local c = INK[r:sub(i, i)]
      if c then self:set(x + i - 1, y + j - 1, c) end
    end
  end
  return self
end

local function drawn(rows)
  local w = 0
  for _, r in ipairs(rows) do w = math.max(w, #r) end
  return canvas(w, #rows):art(0, 0, rows)
end

-- ---------------------------------------------------------------- store

local function rawPixels(c, w)
  local rows = {}
  for y = 0, c.h - 1 do
    local r = {}
    for x = 0, w - 1 do r[x + 1] = c[y * c.w + x] or 0 end
    rows[y + 1] = string.char(table.unpack(r))
  end
  return table.concat(rows)
end

-- Run-length pixels (see sandtower's art.lua): row offsets, then runs of
-- clear dots (n < 128: n + 1 of them) or of colors (n >= 128: n - 127).
local function rlePixels(c, w)
  local offs, rows, at = {}, {}, 2 * (c.h + 1)
  for y = 0, c.h - 1 do
    local out, x, row = {}, 0, y * c.w
    while x < w do
      local n = 0
      while x + n < w and n < 128 and (c[row + x + n] or 0) == 0 do n = n + 1 end
      if n > 0 then
        out[#out + 1] = string.char(n - 1)
        x = x + n
      else
        local px = {}
        while x < w and #px < 128 and (c[row + x] or 0) ~= 0 do
          px[#px + 1] = c[row + x]
          x = x + 1
        end
        out[#out + 1] = string.char(127 + #px, table.unpack(px))
      end
    end
    offs[#offs + 1] = string.pack("<I2", at)
    rows[#rows + 1] = table.concat(out)
    at = at + #rows[#rows]
  end
  offs[#offs + 1] = string.pack("<I2", at)
  return table.concat(offs) .. table.concat(rows)
end

local max = math.max

local function newStore(info, mapBytes)
  local S = {entries = {}, n = 0, used = 0}
  -- Pixels go in the pixel area and in what the map leaves of its own.
  S.regions = {{at = info.pixels, stop = info.dark}, {at = info.map + mapBytes, stop = info.sprites64}}
  for _, r in ipairs(S.regions) do r.start, r.blobs = r.at, {} end

  -- Room for n bytes: their offset in the store, and the region.
  local function room(n)
    for _, r in ipairs(S.regions) do
      if r.at + n <= r.stop then
        r.at, S.used = r.at + n, S.used + n
        return r.at - n, r
      end
    end
    error("mochi: the art does not fit in the card's store at " .. S.used)
  end

  local function entry(c, ax, ay, w, at, flags)
    local id = S.n
    assert(id < 128, "too many sprites")
    S.n = id + 1
    S.entries[id] = string.pack("<BBBBI3B", w, c.h, ax or 0, ay or 0, at, flags)
    return id
  end

  -- The pixels of canvas c (its first w columns), run-length if shorter.
  local function pixels(c, w, raw)
    local data = rawPixels(c, w)
    if not raw then
      local rle = rlePixels(c, w)
      if #rle < #data then return rle, 1 end
    end
    return data, 0
  end

  -- Adds canvas c, its foot at (ax, ay).
  function S.add(c, ax, ay, w, raw)
    w = w or c.w
    local data, flags = pixels(c, w, raw)
    local at, r = room(#data)
    r.blobs[#r.blobs + 1] = data
    return entry(c, ax, ay, w, at, flags), at
  end

  -- A sprite whose pixels come later, and again whenever they change: put
  -- them, one after the other from S.rewind(), in the room nothing else took.
  function S.slot()
    S.n = S.n + 1
    assert(S.n <= 128, "too many sprites")
    S.entries[S.n - 1] = string.rep("\0", 8)
    return S.n - 1
  end
  function S.rewind()
    for _, r in ipairs(S.regions) do
      r.free = r.free or r.at
      S.used, r.at = S.used - (r.at - r.free), r.free
    end
  end
  function S.pixels(iso, data)
    local at = room(#data)
    iso.load(data, at)
    return at
  end
  function S.set(iso, id, w, h, ax, ay, at, flags)
    iso.load(string.pack("<BBBBI3B", w, h, ax, ay, at, flags),
             id < 64 and info.map - 8 * (64 - id) or info.sprites64 + 8 * (id - 64))
  end
  function S.put(iso, id, c, ax, ay, w)
    w = w or c.w
    local data, flags = pixels(c, w)
    S.set(iso, id, w, c.h, ax, ay, S.pixels(iso, data), flags)
  end
  -- The pixels of sprite id, anchored elsewhere.
  function S.anchored(iso, id, ax, ay)
    local new = S.slot()
    local w, h, _, _, at, flags = string.unpack("<BBBBI3B", S.entries[id])
    S.set(iso, new, w, h, ax, ay, at, flags)
    return new
  end

  -- The same pixels with another foot.
  function S.again(c, ax, ay, at) return entry(c, ax, ay, c.w, at, 0) end

  -- Sets of sprites that take turns in the same room, and under the same
  -- ids, for things never shown together: sets[name] is a list of {canvas,
  -- ax, ay, w}. Returns their ids, and the function show(iso, name) that
  -- loads a set (and, without arguments, tells which one is there).
  function S.share(sets)
    local ids, big, most, turns, shown = {}, 0, 0, {}, nil
    for name, list in pairs(sets) do
      local t = {n = 0}
      for i, e in ipairs(list) do
        local w = e[4] or e[1].w
        local data, flags = pixels(e[1], w)
        t[i], t.n = data, t.n + #data
        t[-i] = {w, e[1].h, e[2], e[3], t.n - #data, flags}
        e[1] = nil  -- a canvas is big
      end
      collectgarbage()
      turns[name], big, most = t, max(big, t.n), max(most, #list)
    end
    local base, reg = room(big)
    reg.blobs[#reg.blobs + 1] = string.rep("\0", big)
    local slots = {}
    for i = 1, most do slots[i] = S.slot() end
    for name, t in pairs(turns) do
      ids[name] = {}
      t.data = table.concat(t)
      for i = 1, #t do ids[name][i], t[i] = slots[i], t[-i] end  -- only the entries stay
    end
    return ids, function(iso, name)
      if name and shown ~= name then
        shown = name
        local t = turns[name]
        iso.load(t.data, base)
        for i = 1, #t do
          local e = t[i]
          S.set(iso, slots[i], e[1], e[2], e[3], e[4], base + e[5], e[6])
        end
      end
      return shown
    end
  end

  function S.load(iso)
    local t = {}
    for id = 0, 127 do t[id + 1] = S.entries[id] or string.rep("\0", 8) end
    iso.load(table.concat(t, "", 1, 64), info.map - 8 * 64)
    iso.load(table.concat(t, "", 65, 128), info.sprites64)
    for _, r in ipairs(S.regions) do
      if #r.blobs > 0 then iso.load(table.concat(r.blobs), r.start) end
      r.blobs = nil
    end
  end
  return S
end

-- ---------------------------------------------------------------- pixel art

local EYES = {
  open = {
    "..eeee..",
    ".eeeeee.",
    "eewwweee",
    "eewwweee",
    "eewwweee",
    "eeeeeeee",
    "eeeeeeee",
    "eeeeewee",
    "eeeeewee",
    ".eeeeee.",
    "..eeee..",
  },
  blink = {
    "e......e",
    "ee....ee",
    ".eeeeee.",
    "..eeee..",
  },
  happy = {
    "...ee...",
    "..eeee..",
    ".ee..ee.",
    "ee....ee",
    "e......e",
  },
}

local MOUTHS = {
  smile = {
    "e...e...e",
    "e...e...e",
    ".eee.eee.",
  },
  open = {
    "eeeeeeeee",
    "ettttttte",
    "ettppptte",
    ".etppptt.",
    ".eetttee.",
    "...eee...",
  },
  small = {
    "e...e",
    ".eee.",
  },
  oh = {
    ".eee.",
    "ettte",
    "ettte",
    ".eee.",
  },
}

-- What grows on Mochi's head: a leaf, a bud, a flower.
local SPROUTS = {
  {
    "................",
    ".kkkk.....kkkk..",
    "kdccckk.kkcccdk.",
    "kcccccckccccccak",
    ".kbbbbbkbbbbbak.",
    "..kkkkkbkkkkkk..",
    "......kbk.......",
    "......kbk.......",
    "......kbk.......",
  },
  {
    "......kkk.......",
    ".....kpppk......",
    "....kpwppPk.....",
    "....kppppPk.....",
    "....kpppPPk.....",
    ".kkk.kPPPk.kkk..",
    "kdcckkkbkkkccdk.",
    "kcccccckccccccak",
    ".kkbbbbkbbbbkkk.",
    "...kkkkbkkkk....",
    "......kbk.......",
    "......kbk.......",
  },
  {
    ".....kkkkk......",
    "....kpwwppk.....",
    "..kkkpwpppkkk...",
    ".kpppkpppkpppk..",
    "kpwppkkkkkppwpk.",
    "kpppkyYYyykpppk.",
    "kPppkYYyyykppPk.",
    ".kPPkyyyyokPPk..",
    "..kkpkyookpkk...",
    "..kpppkkkpppk...",
    "..kPPPPkPPPPk...",
    "...kkkkbkkkk....",
    ".kkk..kbk..kkk..",
    "kdcckkkbkkkccdk.",
    ".kbbbbbkbbbbbk..",
    "..kkkkkbkkkkk...",
    "......kbk.......",
  },
}

local ICONS = {
  -- strawberry
  {
    "........k...k.......",
    ".......kakkkak......",
    "....kkkkcackakkkk...",
    "...kbcccccccccbbak..",
    "...kkkabcccccbakkk..",
    "..krsskkabbbakkrrRk.",
    "..kssssrkaakrrrrrRk.",
    "..ksssrrrkkrrYrrrRk.",
    "..kssYrrrrrrrrrrrRk.",
    "..ksrrrrrYrrrrrrRRk.",
    "...krrrrrrrrrYrrRk..",
    "...krrYrrrrrrrrRRk..",
    "....krrrrYrrrrRRk...",
    "....kkrrrrrrYRRkk...",
    "......krrrrrRRk.....",
    ".......kkRRRkk......",
    ".........kkk........",
  },
  -- ball
  {
    "......kkkkkkk.......",
    "....kkssssurukk.....",
    "...kwwsssruuuUUk....",
    "..kwwwwssruuUUUUk...",
    ".kvwwwwwsruUUUUuuk..",
    ".kvwwwwwYYYUUuuuuk..",
    "kvvvwwwwYYYuuuuuuBk.",
    "kvvvvvvyYYyuuuuuBBk.",
    "ksssssrrrkppppPPPPk.",
    "ksssrrrryyyppppPPPk.",
    "krrrrrryyyyyppPPPPk.",
    ".krrrryyyyyyyPPPPk..",
    ".kRrrryyyyyyyPPPPk..",
    "..kRryyyyyyyyyPPk...",
    "...kyyyyyyyyyooPk...",
    "....kkooooooookk....",
    "......kkkkkkk.......",
  },
  -- bath: a tub and its bubbles
  {
    "......kk............",
    ".....kwUk...kkk.....",
    ".....kUuk..kwUUk....",
    "......kk...kUUuk....",
    "..kkk.......kkk.....",
    ".kwUUk.kkkk....kk...",
    ".kUUUukwwUUkkkkwUk..",
    "..kwwwwwUUwwwwwUuk..",
    "kkkwwUwwwwwwUUwwkkk.",
    "kmmmmmmmmmmmmmmmmmk.",
    "kkkkkkkkkkkkkkkkkkk.",
    ".kmmoomoooomoooooOk.",
    ".kmoooomoooomooooOk.",
    ".knnnnnnnnnnnnnnnnk.",
    "..kmooomoooomoooOk..",
    "..kkooomoooomooOkk..",
    "..kk.kkkkkkkkkk.kk..",
  },
  -- bed: a moon and a star
  {
    ".......kkkkk........",
    ".....kkYYYYk........",
    "....kYYYYkk....k....",
    "...kYYYYk.....kYk...",
    "..kYYYYk....kkYYYkk.",
    "..kYYYk......kYYyk..",
    ".kYYYYk......kYkyk..",
    ".kYYYYk.......k.k...",
    ".kYYYYk.............",
    ".kYYYYYk............",
    ".kyYYYYYk.......k...",
    "..kYYYYYYkk...kkYk..",
    "..kyYYYYYYYkkkYYyk..",
    "...kyYYYYYYYYYYyk...",
    "....kyyYYYYYYyyk....",
    ".....kkyyyyyykk.....",
    ".......kkkkkk.......",
  },
  -- cuddle: a heart
  {
    "....................",
    "...kkkkk...kkkkk....",
    "..kpppppk.kpppppk...",
    ".kpwwpppPkpppppPPk..",
    "kpwwppppppppppppPPk.",
    "kpwpppppppppppppPPk.",
    "kpppppppppppppppPPk.",
    "kpppppppppppppppPPk.",
    "kPppppppppppppPPPPk.",
    ".kPpppppppppppPPPk..",
    "..kPpppppppppPPPk...",
    "...kPPppppppPPPk....",
    "....kPPpppPPPPk.....",
    ".....kPPPPPPPk......",
    "......kPPPPPk.......",
    ".......kPPPk........",
    "........kkk.........",
  },
}

local CARROT = {
  "............k..kk...",
  "...........kck.kck..",
  "......kk...kcckcck..",
  ".....kcckk.kbcbbk...",
  "......kccckkbbbk....",
  ".......kkbbbbak.....",
  ".......kkyybkkkkk...",
  "......kyYyyoYkbbbk..",
  ".....kyYyyyyyykkkk..",
  "....kyYykyyyyok.....",
  "...kyYyyykyyok......",
  "..kyYyyyyyyok.......",
  "..kyyykyyyok........",
  ".kyyyyykook.........",
  ".kyyyyook...........",
  ".kyoookk............",
  "..kkkk..............",
}
local CAKE = {
  ".........kk.........",
  "........krsk........",
  ".......krssrk.......",
  "......kkrrrRkk......",
  "....kkwwkRRkwwkk....",
  "...kwwwwwkkwwwwVk...",
  "..kwwwwwwwwwwwwwVk..",
  "..kppwwppwwwppwwpk..",
  "..kppppppppppppPPk..",
  "..kmmpPmmppPmmpPok..",
  "..kmmmmmmmmmmmmook..",
  "..kwwwwwwwwwwwwVVk..",
  "..kpppppppppppPPPk..",
  "..kmmmmmmmmmmmoook..",
  "..kmmmmmmmmmmmoook..",
  "...kooooooooooook...",
  "....kkkkkkkkkkkk....",
}

local HEART = {
  ".kk.kk..",
  "kwpkppk.",
  "kpppppPk",
  "kppppPPk",
  ".kppPPk.",
  "..kPPk..",
  "...kk...",
}
local ZED = {
  "kkkkkkk",
  "kwwwwwk",
  "kkkkwwk",
  ".kkwwk.",
  "kwwkkkk",
  "kwwwwwk",
  "kkkkkkk",
}
local NOTE = {
  "...kkkk.",
  "...klllk",
  "...kLklk",
  "...kLkk.",
  ".kkkLk..",
  "klllLk..",
  "klLLLk..",
  ".kkkk...",
}
local BUTTERFLY = {
  {
    "kkk...kkk",
    "kllk.kllk",
    "klllkkllk",
    ".kLlklLk.",
    ".kLLkLLk.",
    "..kk.kk..",
  },
  {
    "...k.k...",
    "...klk...",
    "...klk...",
    "...kLk...",
    "...kLk...",
    "....k....",
  },
}
local FLOWERS = {
  { -- a sprout, before it blooms
    "..kk.kk...",
    ".kcdkdck..",
    ".kbcccbk..",
    "..kkbkk...",
    "...kbk....",
  },
  { -- tulip
    "..k.k.k...",
    ".kskrkrk..",
    ".ksrrrrk..",
    ".ksrrrRk..",
    ".krrrRRk..",
    "..kkRkk...",
    "....a.....",
    ".kk.a.kk..",
    ".kckakck..",
    ".kbcacbk..",
    "..kbabk...",
    "...kak....",
  },
  { -- daisy
    "...kkkk...",
    ".kkwwwwkk.",
    "kwwkwwkwwk",
    "kwwwyyoowk",
    "kwwwyyoowk",
    "kwwkwwkwwk",
    ".kkwwwwkk.",
    "...kkkk...",
    "....a.....",
    ".kk.a.....",
    ".kckakk...",
    "..kbacck..",
    "...kakk...",
  },
  { -- bluebell
    "...kkkk...",
    "..kUuuBk..",
    ".kUuuuuBk.",
    ".kUuuuuBk.",
    ".kukuBkBk.",
    "..k.kk.k..",
    "....a.....",
    "....a.kk..",
    ".kkkakck..",
    ".kccacbk..",
    "..kkabk...",
    "....a.....",
  },
}

-- ---------------------------------------------------------------- build

-- The sizes of Mochi's body: half width, half height, face scale.
M.ROUND = 10  -- the roundest Mochi gets
M.PLUMP = 4   -- from there on it is a giant, up to
M.GIANT = {116, 92}  -- four times the size it was born with
local FILLS = 8  -- sprites for the inside of a giant
M.BODY = {{29, 23}, {35, 29}, {41, 34}}

-- Everything the scene needs, for a pet of this stage (0: still an egg).
-- mapBytes: what the map takes.
function M.build(info, mapBytes, stage)
  local S = newStore(info, mapBytes)
  local A = {store = S}
  local function add(...) return (S.add(...)) end
  local FUR = {C.fur1, C.fur2, C.fur3, C.fur3, C.fur4}

  -- Two sprites that draw nothing: with their reach the card draws every
  -- row's sprites whatever their depth (see flit).
  local thin = canvas(1, 255)
  local _, thinAt = S.add(thin, 0, 0, 1, true)
  S.again(thin, 0, 255, thinAt)

  -- Sky tiles: 32 x 8 bricks (a ground sprite may be any shape), a plain
  -- one for each color, and one dithered toward the next.
  A.sky, A.skyMix, A.skyStar = {}, {}, {}
  for i = 1, M.SKY do
    local c = C["sky" .. i]
    local t = canvas(32, 8)
    t:rect(0, 0, 32, 8, c)
    A.sky[i] = add(t, 0, 0, 32, true)
    if i < M.SKY then
      local m = canvas(32, 8)
      for y = 0, 7 do
        for x = 0, 31 do m:set(x, y, bayer(x, y) < (y + 0.5) / 8 and c + 1 or c) end
      end
      A.skyMix[i] = add(m, 0, 0, 32, true)
    end
    if i <= 4 then
      -- Stars: by day, the color of the sky they are in.
      local st = C["star" .. i]
      t:set(5 + 5 * i % 13, i % 5 + 1, st)
      local x, y = 17 + 7 * i % 12, 3 + i % 3
      t:set(x, y, st)
      if i % 2 == 0 then
        t:set(x - 1, y, st) t:set(x + 1, y, st) t:set(x, y - 1, st) t:set(x, y + 1, st)
      end
      A.skyStar[i] = add(t, 0, 0, 32, true)
    end
  end

  -- The meadow: plain, tufts, daisies; and the sandy path.
  A.grass = {}
  for i = 1, 4 do
    local t = canvas(32, 8)
    t:rect(0, 0, 32, 8, C.grass2)
    if i >= 2 then
      local x = 5 * i % 17 + 2
      t:art(x, 2, {"b.b..", ".b...", "....."})
      t:set(x, 2, C.grass1) t:set(x + 2, 1, C.grass1) t:set(x + 1, 3, C.grass1)
      t:set(x + 14, 5, C.grass3) t:set(x + 15, 4, C.grass3) t:set(x + 16, 5, C.grass3)
    end
    if i == 4 then
      t:set(24, 2, C.white) t:set(23, 3, C.white) t:set(25, 3, C.white)
      t:set(24, 4, C.white) t:set(24, 3, C.glow1)
    end
    A.grass[i] = add(t, 0, 0, 32, true)
  end

  -- Hills, a far and a near one, their feet flat: left halves.
  local function hill(w, h, k, below)
    local c = canvas(w, h)
    c:blob(w / 2, h, w / 2, h - 1, {C[k .. 1], C[k .. 2], C[k .. 3]}, {lift = -0.45, dither = 1})
    return add(c, w // 2, h - 1 - below, w // 2 + 1)
  end
  A.hillFar, A.hillNear = hill(151, 44, "hillA", 0), hill(119, 26, "hillB", 0)

  -- Clouds, sun and moon.
  local cl = canvas(58, 24)
  local puffs = {C.cloud1, C.cloud2, C.cloud2}
  for _, p in ipairs {{13, 15, 11, 8}, {45, 16, 11, 7}, {28, 11, 14, 10}, {29, 18, 25, 5}} do
    cl:blob(p[1], p[2], p[3], p[4], puffs)
  end
  A.cloud = add(cl, 29, 12)
  A.sun = add(canvas(30, 30):blob(15, 15, 14, 14, {C.sun1, C.sun2}), 15, 15)
  local mo = canvas(28, 28):blob(14, 14, 13, 13, {C.moon1, C.moon2, C.moon2})
  mo:blob(9, 11, 3, 3, {C.moon1}, {over = true}) mo:blob(18, 17, 4, 3, {C.moon1}, {over = true})
  mo:blob(17, 7, 2, 2, {C.moon1}, {over = true})
  A.moon = add(mo, 14, 14)

  -- A tree, in three tufts.
  local tr = canvas(66, 84)
  tr:rect(28, 50, 11, 32, C.wood2) tr:rect(28, 50, 4, 32, C.wood3) tr:rect(36, 50, 3, 32, C.wood1)
  tr:blob(33, 81, 11, 4, {C.wood1, C.wood2, C.wood3})
  local leaves = {C.leaf1, C.leaf2, C.leaf2, C.leaf3, C.leaf4}
  tr:blob(18, 40, 17, 15, leaves, {side = 0.15}) tr:blob(48, 41, 17, 15, leaves, {side = 0.15})
  tr:blob(33, 24, 22, 23, leaves, {side = 0.15})
  for _, a in ipairs {{20, 38}, {45, 44}, {37, 20}, {26, 26}} do
    tr:blob(a[1], a[2], 3.4, 3.4, {C.red1, C.red2, C.red3})
  end
  A.tree = add(tr:outline(C.ink), 33, 82)

  -- Mochi's house: a mushroom.
  local hs = canvas(84, 80)
  hs:blob(42, 58, 27, 23, {C.wall1, C.wall2, C.wall3}, {power = 3, side = 0.2})
  hs:blob(42, 66, 9.5, 16, {C.wood1}) hs:blob(42, 67, 8, 14, {C.wood2, C.wood3, C.wood4})
  hs:set(47, 67, C.glow2) hs:set(48, 67, C.glow2) hs:set(47, 68, C.glow1)
  hs:rect(28, 78, 28, 2, 0)
  hs:blob(61, 58, 5.5, 5.5, {C.wood1}) hs:blob(61, 58, 4, 4, {C.glow1, C.glow2})
  hs:rect(60, 54, 1, 8, C.wood1) hs:rect(57, 57, 8, 1, C.wood1)
  -- Its cap: a dome with a straight edge.
  local cap = canvas(84, 80):blob(42, 40, 41, 38, {C.red1, C.red2, C.red2, C.red3, C.red4},
                                  {power = 2.1, side = 0.15})
  for y = 0, 45 do
    for x = 0, 83 do
      local c = cap:get(x, y)
      if c > 0 and y < 42 + 3 * math.sin(math.pi * x / 83) then hs:set(x, y, c) end
    end
  end
  for _, d in ipairs {{22, 26, 6, 5}, {46, 13, 7, 5}, {64, 28, 6, 5}, {42, 33, 5, 4}, {8, 38, 3, 3}, {76, 38, 3, 3}} do
    hs:blob(d[1], d[2], d[3], d[4], {C.wall1, C.wall3, C.white}, {over = true})
  end
  A.house = add(hs:outline(C.ink), 42, 78)

  -- A lantern, a name board and a bush.
  local la = canvas(16, 44)
  la:rect(7, 14, 3, 29, C.wood2) la:rect(7, 14, 1, 29, C.wood3)
  la:rect(3, 3, 11, 12, C.iron) la:rect(5, 5, 7, 8, C.glow1) la:rect(6, 6, 4, 5, C.glow2)
  la:rect(5, 1, 7, 2, C.iron)
  A.lantern = add(la:outline(C.ink), 8, 42)
  local si = canvas(60, 30)
  si:rect(11, 16, 4, 13, C.wood2) si:rect(45, 16, 4, 13, C.wood2)
  si:rect(2, 2, 56, 17, C.wood3) si:rect(2, 2, 56, 2, C.wood4) si:rect(2, 17, 56, 2, C.wood2)
  A.sign = add(si:outline(C.ink), 30, 28)
  A.mark = add(canvas(1, 1), 0, 0)  -- carries the name

  A.flower = {}
  for i, f in ipairs(FLOWERS) do A.flower[i] = add(drawn(f), 5, #f - 1) end

  -- The buttons' plate and icons, their needs in hearts, the hand.
  local pl = canvas(54, 48)
  pl:blob(27, 24, 26, 23, {C.plate2}, {power = 6})
  for x = 0, 53 do
    for y = 0, 47 do
      if pl:get(x, y) > 0 then
        if pl:get(x, y - 1) == 0 or pl:get(x, y - 2) == 0 then pl:set(x, y, C.plate3) end
        if y > 42 then pl:set(x, y, C.plate1) end
      end
    end
  end
  A.plate = add(pl:outline(C.ink), 26, 0, 27)  -- its left half: mirrored for the right
  local ring = canvas(58, 52):blob(29, 26, 28.5, 25.5, {C.sel}, {power = 6})
  ring:blob(29, 26, 26, 23, {0}, {power = 6})
  A.ring = add(ring, 28, 2, 29)
  -- Sprite id on the foot dx, dy further from its own; one entry for each.
  local moved = {}
  function A.moved(iso, id, dx, dy)
    local key = id .. " " .. dx .. " " .. dy
    if not moved[key] then
      local _, _, ax, ay = string.unpack("<BBBB", S.entries[id])
      moved[key] = S.anchored(iso, id, ax + dx, ay + dy)
    end
    return moved[key]
  end
  -- The icons of the pages take turns; so do the hats.
  local more, acts, hats, arrow, games = things.draw(canvas, drawn, C)
  local needs = {}
  for i, rows in ipairs(ICONS) do needs[i] = {drawn(rows), 10, 8} end
  A.icon, A.showIcons = S.share {needs, more, games}
  A.hat, A.showHat = S.share(hats)
  A.arrow = add(arrow, 5, 5)
  A.pips = {}
  for n = 0, 4 do
    local p = canvas(28, 6)
    for i = 0, 3 do
      local ch = i < n and "P" or "x"
      local wide, dips = (ch):rep(5), "." .. ch .. "." .. ch .. "."
      p:art(i * 7, 0, {dips, wide, wide, "." .. ch:rep(3) .. ".", ".." .. ch .. ".."})
    end
    A.pips[n] = add(p, 14, 0)
  end

  -- Small things that float about.
  A.heart, A.zed, A.note = add(drawn(HEART), 4, 3), add(drawn(ZED), 3, 3), add(drawn(NOTE), 4, 4)
  A.butterfly = {add(drawn(BUTTERFLY[1]), 4, 3), add(drawn(BUTTERFLY[2]), 4, 3)}
  A.bubble = {}
  for i, r in ipairs {3, 5} do
    local b = canvas(2 * r + 1, 2 * r + 1)
    for y = 0, 2 * r do
      for x = 0, 2 * r do
        local d = ((x - r) ^ 2 + (y - r) ^ 2) ^ 0.5
        if d <= r + 0.3 and d > r - 0.8 then b:set(x, y, C.blue3) end
      end
    end
    b:set(r - r // 2, r - r // 2, C.white) b:set(r - r // 2 + 1, r - r // 2, C.white)
    A.bubble[i] = add(b, r, r)
  end

  if stage == 0 then
    -- The egg, whole and cracked.
    local function egg(cracks)
      local c = canvas(54, 64)
      c:blob(27, 33, 24, 29, FUR, {pear = 0.12, side = 0.1})
      for _, d in ipairs {{16, 24, 6, 5}, {36, 16, 5, 5}, {38, 38, 7, 6}, {18, 46, 6, 5}} do
        c:blob(d[1], d[2], d[3], d[4], {C.pinkDk, C.pink}, {over = true})
      end
      if cracks then
        local y = 30
        for x = 4, 50 do
          y = y + ((x // 4) % 2 == 0 and 1 or -1)
          if c:get(x, y) > 0 then c:set(x, y, C.ink) c:set(x, y + 1, C.ink) end
        end
      end
      return add(c:outline(C.ink), 27, 62)
    end
    A.egg = {egg(false), egg(true)}
    return A
  end

  -- Mochi: half bodies, mirrored for the other side, in three shapes (at
  -- rest, squashed, stretched), drawn by A.shape; then ears, paws and faces.
  local rx, ry = M.BODY[stage][1], M.BODY[stage][2]
  A.body, A.shadow = {}, {}
  for i = 1, 3 do A.body[i] = {id = S.slot()} end
  for i = 1, 2 do A.shadow[i] = S.slot() end
  local squashed, stretched, farShadow = A.body[2], A.body[3], A.shadow[2]
  A.fill = {}
  for i = 1, FILLS do A.fill[i] = S.slot() end

  -- The half body of a big Mochi, bx by by: only its outline and its shaded
  -- edge are pixels. The plain inside is bands of one color, all from the
  -- same few bytes. Worked out row by row, without a canvas: there is no
  -- memory for one. Returns what drawMochi needs.
  local function giant(iso, bx, by)
    local P, F4 = 2.35, C.fur4
    local ramp = {F4, C.fur3, C.fur2, C.fur1}
    local n = 2 * by + 2
    local half, inner, most = {}, {}, 0
    for y = 0, n - 1 do
      local dy = (y - by - 0.5) / by
      local a = dy > -1 and dy < 1 and math.abs(dy) ^ P or 1
      local wide = bx * (1 + 0.09 * dy)
      half[y] = math.floor(wide * (1 - a) ^ (1 / P) + 0.5)
      local flat = 0.83 - 0.12 * dy - a
      inner[y] = flat > 0 and math.floor(wide * flat ^ (1 / P)) or 0
      most = max(most, half[y])
    end
    half[-1], half[n] = 0, 0
    -- The bands: the one above and its mirror below share a sprite. They
    -- are thinner at the ends, where the body narrows fast.
    local y0, y1 = 0, n - 1
    while inner[y0] < 12 do y0 = y0 + 1 end
    while inner[y1] < 12 do y1 = y1 - 1 end
    local count = 2 * FILLS - 1
    local mid = math.ceil((y1 - y0 + 1) / (count - 1.8))
    local tops, high, y = {}, {}, y0
    for j = 1, count do
      local i = math.min(j, count + 1 - j)
      high[j] = i == 1 and mid * 2 // 5 or i == 2 and mid * 7 // 10 or mid
      tops[j], y = y, y + high[j]
    end
    for j = 1, count do tops[j] = tops[j] - (y - y1) // 2 end  -- what is over, on both sides
    local widths, cover, solid = {}, {}, 0
    for i = 1, FILLS do
      local w = 255
      for _, j in ipairs {i, count + 1 - i} do
        for v = tops[j], tops[j] + high[j] - 1 do w = math.min(w, 2 * (inner[v] or 0) - 1) end
      end
      widths[i], solid = max(1, w), max(solid, w * high[i])
    end
    local solidAt = S.pixels(iso, string.char(F4):rep(solid))
    local fills = {}
    for j = 1, count do
      local i = math.min(j, count + 1 - j)
      if j == i then S.set(iso, A.fill[i], widths[i], high[i], widths[i] // 2, 0, solidAt, 0) end
      fills[j] = {A.fill[i], n - 1 - tops[j]}
      for v = tops[j], tops[j] + high[j] - 1 do cover[v] = widths[i] // 2 end
    end
    -- The edge, as run-length rows; column hw - 1 is the middle.
    local hw = most + 2
    local rows = {}
    for y = 0, n - 1 do
      local h = half[y]
      local out = max(h + 1, half[y - 1], half[y + 1])  -- with the outline
      local dy = (y - by - 0.5) / by
      local a, wide = math.abs(dy) ^ P, bx * (1 + 0.09 * dy)
      local px, stop = {}, (cover[y] or -1) + 1
      for u = out - 1, stop, -1 do
        if u >= h then px[#px + 1] = C.ink
        else
          local v = (u / wide) ^ P + a + 0.12 * dy + (bayer(u, y) - 0.5) * 0.05
          px[#px + 1] = ramp[v > 1.04 and 4 or v > 0.95 and 3 or v > 0.86 and 2 or 1]
        end
      end
      local t = {}
      local function skip(k)
        while k > 0 do
          local m = math.min(k, 128)
          t[#t + 1] = string.char(m - 1)
          k = k - m
        end
      end
      skip(hw - out)
      for i = 1, #px, 100 do
        local j = math.min(#px, i + 99)
        t[#t + 1] = string.char(127 + j - i + 1, table.unpack(px, i, j))
      end
      skip(stop)
      rows[y] = table.concat(t)
    end
    -- In four pieces, which fit where one would not.
    local ids = {A.body[1].id, squashed.id, stretched.id, farShadow}
    local cuts = {0, n // 8, n // 2, n * 7 // 8, n}
    for i = 1, 4 do
      local a, b = cuts[i], cuts[i + 1]
      local offs, pos = {}, 2 * (b - a + 1)
      for y = a, b - 1 do
        offs[#offs + 1] = string.pack("<I2", pos)
        pos = pos + #rows[y]
      end
      offs[#offs + 1] = string.pack("<I2", pos)
      local data = table.concat(offs) .. table.concat(rows, "", a, b - 1)
      S.set(iso, ids[i], hw, b - a, hw - 1, n - 1 - a, S.pixels(iso, data), 1)
    end
    local B = A.body[1]
    B.h, B.w, B.fills, B.edges = n - 1, bx, fills, ids
  end

  -- Draws the bodies and their shadows for how round Mochi is (0 to
  -- M.ROUND) and sends them to the card: the rest of the art stays there.
  -- Up to M.PLUMP they are whole sprites, then a giant.
  function A.shape(iso, round)
    local plump = math.min(round, M.PLUMP)
    local fx, fy = rx + 2 * plump, ry + 2 * plump
    S.rewind()
    -- Once rounder, it does not stretch (the store has no room either).
    A.body[3] = round < 1 and stretched or A.body[1]
    A.body[2] = squashed
    if round > plump then
      local k = (round - plump) / (M.ROUND - M.PLUMP)
      fx = math.floor(fx + (M.GIANT[1] - fx) * k + 0.5)
      fy = math.floor(fy + (M.GIANT[2] - fy) * k + 0.5)
      A.body[2] = A.body[1]
      giant(iso, fx, fy)
    else
      for i, d in ipairs {{0, 0}, {2, -3}, round < 1 and {-2, 4} or nil} do
        local bx, by = fx + d[1], fy + d[2]
        local w, h = 2 * bx + 7, 2 * by + 3
        local c = canvas(w, h)
        c:blob(w / 2, h / 2, bx, by, FUR, {power = 2.35, pear = 0.09})
        c:blob(w / 2, h * 0.76, bx * 0.55, by * 0.42, {C.fur4}, {over = true})
        c:outline(C.ink)
        S.put(iso, A.body[i].id, c, w // 2, h - 2, w // 2 + 1)
        A.body[i].h, A.body[i].w, A.body[i].fills = h - 2, bx, nil
      end
    end
    A.shadow[2] = round > plump and A.shadow[1] or farShadow
    for i, w in ipairs {fx + 2, round <= plump and fx - 6 or nil} do  -- left halves
      S.put(iso, A.shadow[i], canvas(w, 9):blob(w, 4.5, w, 4.5, {SHADOW}), w - 1, 4)
    end
  end
  local function part(w, h, brx, bry, ramp, inner)
    local c = canvas(w, h):blob(w / 2, h / 2, brx, bry, ramp or FUR, {side = 0.1})
    if inner then c:blob(w / 2, h / 2 + 2, brx * 0.55, bry * 0.6, {C.pinkDk, C.pink, C.pink}) end
    return c:outline(C.ink)
  end
  local e = 8.5 + stage * 1.5
  A.ear = add(part(2 * e // 1 + 3, 2 * e // 1 + 5, e, e + 1, FUR, true), e // 1 + 1, 2 * e // 1 + 3)
  A.foot = add(part(17, 11, 7.2, 4.2), 8, 9)
  A.paw = add(part(11, 13, 4.2, 5.2), 5, 2)
  A.cheek = add(canvas(11, 6):blob(5.5, 3, 5.4, 3, {C.pink}), 5, 3)
  A.eyes, A.mouth = {}, {}
  for k, rows in pairs(EYES) do A.eyes[k] = add(drawn(rows), 4, #rows // 2) end
  for k, rows in pairs(MOUTHS) do A.mouth[k] = add(drawn(rows), #rows[1] // 2, 0) end
  A.sprout = add(drawn(SPROUTS[stage]), 7, #SPROUTS[stage] - 1)

  -- What Mochi eats: whole, then bitten twice from the side.
  local eat = {}
  for _, rows in ipairs {ICONS[1], CARROT, CAKE} do
    for bite = 0, 2 do
      local c = drawn(rows)
      if bite > 0 then
        -- Tooth marks from the top, where the mouth is, with an
        -- outline of their own.
        local cut, deep = {}, bite == 1 and 5 or 9
        for y = 0, c.h - 1 do
          for x = 0, c.w - 1 do
            if y < deep + ({0, 1, 1, 1, 0})[x % 5 + 1] then
              cut[y * c.w + x] = true
              c:set(x, y, 0)
            end
          end
        end
        for y = 0, c.h - 1 do
          for x = 0, c.w - 1 do
            if c:get(x, y) > 0 and cut[(y - 1) * c.w + x] then
              c:set(x, y, C.ink)
            end
          end
        end
      end
      eat[#eat + 1] = {c, 10, 16}
    end
  end

  -- The tub: its front half hides Mochi's feet.
  local tw = 2 * rx + 26
  local tb = canvas(tw, 34)
  for y = 6, 31 do
    local inset = 1 + (y - 6) // 5
    for x = inset, tw - 1 - inset do
      local u = (x - tw / 2) / (tw / 2 - inset)
      local k = math.floor((0.5 - 0.42 * u) * 3 + bayer(x, y) * 0.8)
      tb:set(x, y, (x - tw // 2) % 13 == 0 and C.wood1 or ({C.wood2, C.wood3, C.wood4})[math.max(1, math.min(3, k + 1))])
    end
  end
  tb:rect(4, 13, tw - 8, 3, C.iron) tb:rect(6, 25, tw - 12, 3, C.iron)
  tb:rect(0, 2, tw, 5, C.wood4) tb:rect(1, 6, tw - 2, 1, C.wood1)
  tb = tb:outline(C.ink)
  local fo = canvas(24, 13)
  fo:blob(7, 7, 6, 5, puffs) fo:blob(17, 7, 6, 5, puffs) fo:blob(12, 5, 6, 5, puffs)
  acts.eat, acts.bath = eat, {{tb, tw // 2, 31, tw // 2 + 1}, {fo, 12, 10}}
  acts.play = {{drawn(ICONS[2]), 10, 8}}
  local ids
  ids, A.showAct = S.share(acts)
  A.cake, A.candle, A.blown = ids.party[1], ids.party[2], ids.party[3]
  A.duck, A.duckling, A.balloon = {ids.visit[1], ids.visit[2]}, ids.visit[3], ids.visit[4]
  A.ball, A.box, A.lid, A.rainbow = ids.play[1], ids.gift[1], ids.gift[2], ids.rain[1]
  A.mushroom, A.bottle, A.dizzy = {ids.forage[1], ids.forage[2], ids.forage[3]}, ids.forage[4], ids.forage[5]
  A.bigBall, A.star, A.noStar = ids.balance[1], ids.balance[2], ids.balance[3]
  A.cardBack, A.cardEdge = ids.memory[1], ids.memory[2]
  A.net, A.post, A.bar, A.football = ids.goal[1], ids.goal[2], ids.goal[3], ids.goal[4]
  A.tub, A.foam = ids.bath[1], ids.bath[2]
  A.food = {}
  for i = 1, #eat, 3 do A.food[#A.food + 1] = {ids.eat[i], ids.eat[i + 1], ids.eat[i + 2]} end
  return A
end

return M
