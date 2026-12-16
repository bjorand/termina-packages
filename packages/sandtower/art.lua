-- sandtower art: the colors, the tiles and the thief, built at start-up
-- into the video card's iso store. The thief is drawn from a little
-- skeleton: each pose is a set of angles for the torso and the limbs, so
-- that the animation frames come out of a few numbers.
local M = {}

-- ---------------------------------------------------------------- colors

local COLORS = {
  {"wallA", 0x2e2219}, {"wallB", 0x3a2b1f}, {"mortar", 0x1e150f},
  {"slabTop", 0xd2ad72}, {"slabFront", 0x8e6c45}, {"slabEdge", 0x4a3626},
  {"brick", 0xa07c4f}, {"brickLine", 0x5e4631}, {"brickHi", 0xbe9860},
  {"metal", 0xd8d8e0}, {"metalDk", 0x6c6c7c}, {"iron", 0x34343c}, {"ironHi", 0x7c7c8c},
  {"doorDark", 0x120a06}, {"wood", 0x6a4424}, {"woodDk", 0x4a2e16},
  {"flask", 0xe0304a}, {"glass", 0xf0d0d8}, {"cork", 0x8a5a2a}, {"bracket", 0x3c2a1a},
  {"outline", 0x120c08}, {"skin", 0xc88a5a}, {"skinDk", 0x9a6440},
  {"vest", 0x2e4c8c}, {"vestDk", 0x223a6c}, {"pants", 0xe8dcc0}, {"pantsDk", 0xb4a68a},
  {"sash", 0xd8a030}, {"hair", 0x1c1410}, {"shoe", 0x5a3a20},
  {"plateTop", 0xe6c48a}, {"loose", 0xb8925a}, {"crack", 0x5a4028}, {"rubble", 0x7a5c3c},
  {"text", 0xf0e0c0}, {"band", 0x120c08},
  {"gvest", 0x8a2a24}, {"gvestDk", 0x641c18}, {"gpants", 0x3c3654}, {"gpantsDk", 0x2a263e},
  {"gsash", 0x1e1a24}, {"turban", 0xdcd4c4}, {"blade", 0xe8ecf4}, {"hilt", 0xc89a3a},
}
M.C = {}
M.PALETTE = {}
for i, c in ipairs(COLORS) do
  M.C[c[1]] = i
  M.PALETTE[i] = c[2]
end
local C = M.C

-- ---------------------------------------------------------------- store

-- Raw pixels of a w x h sprite from dot(x, y) (nil or 0: clear).
local function rawPixels(w, h, dot)
  local rows = {}
  for y = 0, h - 1 do
    local r = {}
    for x = 0, w - 1 do r[x + 1] = dot(x, y) or 0 end
    rows[y + 1] = string.char(table.unpack(r))
  end
  return table.concat(rows)
end

-- Run-length pixels: h + 1 row offsets, then per row runs of clear dots
-- (n < 128: n + 1 of them) or of colored ones (n >= 128: n - 127 colors).
local function rlePixels(w, h, dot)
  local offs, rows = {}, {}
  local at = 2 * (h + 1)
  for y = 0, h - 1 do
    local out, x = {}, 0
    while x < w do
      local n = 0
      while x + n < w and n < 128 and (dot(x + n, y) or 0) == 0 do n = n + 1 end
      if n > 0 then
        out[#out + 1] = string.char(n - 1)
        x = x + n
      else
        local px = {}
        while x < w and #px < 128 do
          local c = dot(x, y) or 0
          if c == 0 then break end
          px[#px + 1] = c
          x = x + 1
        end
        out[#out + 1] = string.char(127 + #px, table.unpack(px))
      end
    end
    local s = table.concat(out)
    offs[#offs + 1] = string.pack("<I2", at)
    rows[#rows + 1] = s
    at = at + #s
  end
  offs[#offs + 1] = string.pack("<I2", at)
  return table.concat(offs) .. table.concat(rows)
end

-- The pixels go where the store has room: its pixel area, and the end of
-- the map area that the map (mapBytes) leaves. The second table of
-- sprites (ids 64 to 127) stays empty: the card measures every sprite.
local function newStore(info, mapBytes)
  local S = {entries = {}, n = 0,
             regions = {{at = info.pixels, stop = info.dark, blobs = {}, start = info.pixels},
                        {at = info.map + mapBytes, stop = info.sprites64, blobs = {},
                         start = info.map + mapBytes}}}
  -- Room for data: its offset in the store.
  local function place(data)
    for _, R in ipairs(S.regions) do
      if R.at + #data <= R.stop then
        local at = R.at
        R.blobs[#R.blobs + 1] = data
        R.at = R.at + #data
        return at
      end
    end
    error("the art does not fit in the store")
  end
  -- A sprite whose pixels are at offset at; (ax, ay) is its foot.
  function S.entry(w, h, ax, ay, at, rle)
    local id = S.n
    assert(id < 64, "too many sprites")
    S.n = id + 1
    S.entries[id] = string.pack("<BBBBI3B", w, h, ax, ay, at, rle and 1 or 0)
    return id
  end
  -- A sprite drawn by dot(x, y). Returns its id and its pixels' offset.
  function S.add(w, h, ax, ay, dot, rle)
    local at = place(rle and rlePixels(w, h, dot) or rawPixels(w, h, dot))
    return S.entry(w, h, ax, ay, at, rle), at
  end
  return S
end

-- ---------------------------------------------------------------- people

local CANW, CANH, AX, AY = 96, 112, 48, 82
local sin, cos, rad = math.sin, math.cos, math.rad

-- The point len away from (x, y) at angle a: 0 straight down, 90 forward.
local function seg(x, y, a, len)
  return x + len * sin(rad(a)), y + len * cos(rad(a))
end

-- The thief's colors and the guards'.
local THIEF = {vest = C.vest, vestDk = C.vestDk, pants = C.pants, pantsDk = C.pantsDk,
               sash = C.sash, hair = C.hair}
local GUARD = {vest = C.gvest, vestDk = C.gvestDk, pants = C.gpants, pantsDk = C.gpantsDk,
               sash = C.gsash, turban = C.turban}

-- Draws pose p (angles in degrees, facing right) in colors k into a
-- canvas; returns the canvas (y * CANW + x -> color) and the near hand.
-- p.sword: the blade's angle when the near hand holds one.
local function figure(p, k)
  local hx, hy = 0, 0
  local t = p.t or 0
  local sx, sy = hx + 17 * sin(rad(t)), hy - 17 * cos(rad(t))      -- shoulders
  local headX, headY = sx + 6 * sin(rad(t)), sy - 6 * cos(rad(t))
  local function leg(th, sh)
    local kx, ky = seg(hx, hy, th, 13)
    local fx, fy = seg(kx, ky, sh, 13)
    local tx, ty = seg(fx, fy, 90 + sh * 0.3, 4)
    return kx, ky, fx, fy, tx, ty
  end
  local function arm(u, f)
    local ex, ey = seg(sx, sy, u, 10)
    local wx, wy = seg(ex, ey, f, 10)
    return ex, ey, wx, wy
  end
  local nk = {leg(p.ft or 0, p.fs or 0)}
  local fk = {leg(p.bt or 0, p.bs or 0)}
  local na = {arm(p.fu or 0, p.ff or 0)}
  local fa = {arm(p.bu or 0, p.bf or 0)}
  -- Where the hip goes: given, or so that the lowest point is on the ground.
  local oy
  if p.hip then
    oy = AY - p.hip
  else
    local low = math.max(hy, nk[4], nk[6], fk[4], fk[6], headY + 4, sy, na[4], fa[4])
    oy = AY - low
  end
  local ox = AX
  local cv = {}
  local function stamp(x, y, r, c)
    x, y = x + ox, y + oy
    for yy = math.floor(y - r), math.ceil(y + r) do
      for xx = math.floor(x - r), math.ceil(x + r) do
        if xx >= 0 and xx < CANW and yy >= 0 and yy < CANH and (xx - x) ^ 2 + (yy - y) ^ 2 <= r * r then
          cv[yy * CANW + xx] = c
        end
      end
    end
  end
  local function line(x0, y0, x1, y1, r, c)
    local n = math.ceil(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) * 2) + 1
    for i = 0, n do
      local k = i / n
      stamp(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k, r, c)
    end
  end
  -- Far arm and leg, darker; the torso; the near leg, the head, the near arm.
  line(sx, sy, fa[1], fa[2], 1.6, k.vestDk)
  line(fa[1], fa[2], fa[3], fa[4], 1.3, C.skinDk)
  stamp(fa[3], fa[4], 1.6, C.skinDk)
  line(hx, hy, fk[1], fk[2], 2.2, k.pantsDk)
  line(fk[1], fk[2], fk[3], fk[4], 1.8, k.pantsDk)
  line(fk[3], fk[4], fk[5], fk[6], 1.3, C.shoe)
  line(hx, hy, sx, sy, 3.4, k.vest)
  line(hx, hy, hx + 3 * sin(rad(t)), hy - 3 * cos(rad(t)), 3.3, k.sash)
  line(hx, hy, nk[1], nk[2], 2.3, k.pants)
  line(nk[1], nk[2], nk[3], nk[4], 1.9, k.pants)
  line(nk[3], nk[4], nk[5], nk[6], 1.3, C.shoe)
  stamp(headX, headY, 4.2, C.skin)
  if k.turban then
    stamp(headX - 0.6, headY - 2.4, 4.0, k.turban)
    stamp(headX - 3.6, headY - 0.6, 1.6, k.turban)
  else
    stamp(headX - 1.6, headY - 1.8, 3.6, k.hair)
  end
  line(sx, sy, na[1], na[2], 1.7, k.vest)
  line(na[1], na[2], na[3], na[4], 1.4, C.skin)
  if p.sword then
    -- A curved blade: two straight halves, the tip bent back a little.
    local mx, my = seg(na[3], na[4], p.sword, 11)
    local tx, ty = seg(mx, my, p.sword + 14, 9)
    line(na[3], na[4], mx, my, 0.8, C.blade)
    line(mx, my, tx, ty, 0.6, C.blade)
    local gx, gy = seg(na[3], na[4], p.sword + 90, 2.5)
    local hx2, hy2 = seg(na[3], na[4], p.sword - 90, 2.5)
    line(gx, gy, hx2, hy2, 0.7, C.hilt)
  end
  stamp(na[3], na[4], 1.7, C.skin)
  -- A dark outline around it all.
  local out = {}
  for y = 0, CANH - 1 do
    for x = 0, CANW - 1 do
      local k = y * CANW + x
      if not cv[k] then
        if (x > 0 and cv[k - 1]) or (x < CANW - 1 and cv[k + 1]) or cv[k - CANW] or cv[k + CANW] then
          out[k] = C.outline
        end
      end
    end
  end
  for k, c in pairs(out) do cv[k] = c end
  return cv, na[3] + ox - AX, na[4] + oy - AY
end

-- The poses, facing right. Angles: 0 points down, 90 forward, 180 up.
local POSES = {
  stand = {t = 3, ft = 4, fs = 0, bt = -4, bs = 0, fu = 8, ff = 14, bu = -6, bf = 2},
  stop = {t = -12, ft = 28, fs = 24, bt = -8, bs = -28, fu = 30, ff = 60, bu = 10, bf = 40},
  crouch = {t = 35, ft = 75, fs = -50, bt = 55, bs = -75, fu = 45, ff = 70, bu = 30, bf = 55},
  reach = {t = 0, ft = 2, fs = -2, bt = -6, bs = -8, fu = 172, ff = 178, bu = 168, bf = 176},
  hang = {t = 2, ft = 6, fs = 0, bt = -6, bs = -12, fu = 178, ff = 180, bu = 176, bf = 180, hip = 42},
  climb1 = {t = 8, ft = 10, fs = 0, bt = -10, bs = -20, fu = 165, ff = 95, bu = 160, bf = 95, hip = 42},
  climb2 = {t = 70, ft = 95, fs = -10, bt = 10, bs = -40, fu = 40, ff = 20, bu = 30, bf = 15, hip = 0},
  jump1 = {t = 28, ft = 55, fs = 20, bt = -35, bs = -30, fu = 110, ff = 130, bu = 70, bf = 95},
  jump2 = {t = 18, ft = 85, fs = -25, bt = 30, bs = -70, fu = 95, ff = 120, bu = 75, bf = 105},
  fall = {t = -4, ft = 25, fs = -15, bt = -20, bs = -40, fu = 150, ff = 175, bu = -140, bf = -165},
  dead = {t = 88, ft = -88, fs = -90, bt = -84, bs = -86, fu = 95, ff = 100, bu = 70, bf = 80},
  drink = {t = 0, ft = 4, fs = 0, bt = -4, bs = 0, fu = 150, ff = -130, bu = -4, bf = 4},
  step = {t = 4, ft = 22, fs = 8, bt = -10, bs = -6, fu = 4, ff = 10, bu = -4, bf = 0},
}
-- The run: three poses with one leg in front, then the same with the other.
local HALF = {
  {a = 28, as = 8, b = -26, bs = -38, t = 12},
  {a = 8, as = -6, b = 2, bs = -85, t = 14},
  {a = -24, as = -55, b = 38, bs = 12, t = 12},
}
-- With the sword drawn: en garde, a step, the swing back and the cut, the
-- parry; the guards also reel and fall.
local FIGHT = {
  fstand = {t = 6, ft = 24, fs = 8, bt = -20, bs = -12, fu = 55, ff = 95, bu = -30, bf = 10, sword = 112},
  fstrike1 = {t = -6, ft = 24, fs = 8, bt = -20, bs = -12, fu = 150, ff = 175, bu = -40, bf = 0, sword = 200},
  fstrike2 = {t = 22, ft = 42, fs = 18, bt = -32, bs = -20, fu = 82, ff = 88, bu = -60, bf = -30, sword = 92},
  fparry = {t = 0, ft = 20, fs = 6, bt = -18, bs = -10, fu = 100, ff = 150, bu = -30, bf = 10, sword = 172},
}
local GUARD_ONLY = {
  fhurt = {t = -20, ft = 10, fs = 0, bt = -16, bs = -6, fu = 20, ff = 50, bu = 40, bf = 80, sword = 60},
  dead = POSES.dead,
}

for k = 1, 6 do
  local h = HALF[(k - 1) % 3 + 1]
  local ft, fs, bt, bs = h.a, h.as, h.b, h.bs
  if k > 3 then ft, fs, bt, bs = h.b, h.bs, h.a, h.as end
  POSES["run" .. k] = {t = h.t, ft = ft, fs = fs, bt = bt, bs = bs,
                       fu = -ft * 0.9, ff = -ft * 0.9 + 55, bu = -bt * 0.9, bf = -bt * 0.9 + 55}
end

-- ---------------------------------------------------------------- tiles

M.CW, M.RH = 30, 120   -- a cell; a floor slab is 12 tall at its bottom
local SLAB = 12

local function slabDot(w)
  return function(x, y)
    if y < 2 then return C.slabTop end
    if y < 4 then return (x % 30 == 0) and C.slabFront or C.slabTop end
    if y == SLAB - 1 then return C.slabEdge end
    if x % 30 == 0 or x % 30 == 29 then return C.slabEdge end
    return C.slabFront
  end
end

-- Builds everything; returns the sprites and the frames of the thief.
function M.build(info, mapBytes)
  local S = newStore(info, mapBytes)
  local A = {}
  -- The back wall: diamonds of two stones with mortar between, as map tiles.
  for i, c in ipairs({C.wallA, C.wallB}) do
    A["wall" .. i] = S.add(32, 16, 0, 0, function(x, y)
      local hw = y < 8 and (y + 1) * 2 or (16 - y) * 2
      if x >= 16 - hw and x < 16 + hw then
        if x == 16 - hw or y == 0 or y == 15 then return C.mortar end
        return c
      end
    end, true)
  end
  -- Two sprites that draw nothing, for their reach (see the main file).
  -- sharing their clear pixels.
  local _, zero = S.add(1, 255, 0, 0, function() return 0 end)
  S.entry(1, 255, 0, 255, zero)
  -- Floor slabs one and two cells wide.
  A.slab = {}
  for _, n in ipairs({1, 2}) do A.slab[n] = S.add(30 * n, SLAB, 0, 0, slabDot(30 * n)) end
  A.loose = S.add(30, SLAB, 0, 0, function(x, y)
    if (x == 9 + y or x == 20 - y // 2) and y < 6 then return C.crack end
    if y < 4 then return C.loose end
    return slabDot(30)(x, y)
  end)
  A.rubble = S.add(30, 6, 0, 0, function(x, y)
    local h = 2 + (x * 7 % 5)
    if 6 - y <= h and (x * 13 + y * 7) % 9 ~= 0 then return (x + y) % 3 == 0 and C.crack or C.rubble end
  end, true)
  -- Pressure plates, up and down, over a slab: 3 dots of plate above it.
  for k, h in ipairs({3, 1}) do
    A["plate" .. k] = S.add(30, SLAB + 3, 0, 0, function(x, y)
      if y < 3 then
        if y >= 3 - h and x >= 5 and x < 25 then return y == 3 - h and C.plateTop or C.slabFront end
        return 0
      end
      return slabDot(30)(x, y - 3)
    end)
  end
  -- Spikes out and in, standing on a slab.
  for k, tall in ipairs({18, 4}) do
    A["spikes" .. k] = S.add(30, SLAB + 18, 0, 0, function(x, y)
      if y < 18 then
        local u = x % 7
        local half = 3 - math.abs(u - 3)
        local top = 18 - tall + (3 - half) * tall // 4
        if u >= 1 and u <= 5 and y >= top and x >= 1 and x < 29 then
          return u <= 3 and C.metal or C.metalDk
        end
        return 0
      end
      return slabDot(30)(x, y - 18)
    end, true)
  end
  -- A block of masonry, a whole cell.
  A.block = S.add(30, M.RH, 0, 0, function(x, y)
    local row = y // 15
    local bx = (x + (row % 2) * 15) % 30
    if y % 15 == 14 or bx == 29 then return C.brickLine end
    if y % 15 == 0 or bx == 0 then return C.brickHi end
    return C.brick
  end)
  -- A portcullis, closed to almost open: the bottom rises. The smaller
  -- ones are the bottom of the whole one, its pixels.
  A.gate = {}
  local GH = 104
  local at
  A.gate[1], at = S.add(16, GH, 0, 0, function(x, y)
    if x == 1 or x == 2 or x == 7 or x == 8 or x == 13 or x == 14 then
      return (x % 6 == 1) and C.ironHi or C.iron
    end
    if y % 14 == 6 or y == GH - 1 then return y % 14 == 6 and C.iron or C.ironHi end
  end)
  for k, h in ipairs({72, 40, 10}) do A.gate[k + 1] = S.entry(16, h, 0, 0, at + (GH - h) * 16) end
  -- The way out: an arch over a dark doorway, and its door that slides up.
  A.arch = S.add(30, 84, 0, 0, function(x, y)
    local inside = x >= 5 and x < 25 and (y >= 14 or (x - 15) ^ 2 + (y - 14) ^ 2 < 100)
    if inside then return C.doorDark end
    if x >= 1 and x < 29 and (y >= 10 or (x - 15) ^ 2 + (y - 14) ^ 2 < 196) then
      return ((x // 5 + y // 7) % 2 == 0) and C.brick or C.brickHi
    end
  end)
  -- The door, and its bottom as it slides up.
  A.door = {}
  A.door[1], at = S.add(20, 70, 0, 0, function(x, y)
    if x % 5 == 4 or y == 69 then return C.woodDk end
    return C.wood
  end)
  for k, h in ipairs({46, 22}) do A.door[k + 1] = S.entry(20, h, 0, 0, at + (70 - h) * 20) end
  A.flask = S.add(8, 12, 0, 0, function(x, y)
    if y < 2 then return (x >= 3 and x < 5) and C.cork or 0 end
    if y < 5 then return (x >= 3 and x < 5) and C.glass or 0 end
    if x >= 1 and x < 7 then return (x == 2 and y < 9) and C.glass or C.flask end
  end, true)
  A.bracket = S.add(8, 14, 0, 0, function(x, y)
    if y < 4 then return (x >= 1 and x < 7) and C.wood or 0 end
    if x >= 3 and x < 5 then return C.bracket end
  end, true)
  -- The thief and the guards: each frame cut to its size, its foot on the
  -- ground under the hip; hx, hy: its near hand from the foot. The
  -- guards' frames are named "g_" and the pose.
  A.frames = {}
  local todo = {}
  for name, p in pairs(POSES) do todo[name] = {p, THIEF} end
  for name, p in pairs(FIGHT) do todo[name] = {p, THIEF}; todo["g_" .. name] = {p, GUARD} end
  for name, p in pairs(GUARD_ONLY) do todo["g_" .. name] = {p, GUARD} end
  local names = {}
  for name in pairs(todo) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local cv, hx, hy = figure(todo[name][1], todo[name][2])
    local x0, y0, x1, y1 = CANW, CANH, -1, -1
    for k in pairs(cv) do
      local x, y = k % CANW, k // CANW
      if x < x0 then x0 = x end
      if x > x1 then x1 = x end
      if y < y0 then y0 = y end
      if y > y1 then y1 = y end
    end
    local id = S.add(x1 - x0 + 1, y1 - y0 + 1, AX - x0, AY - y0, function(x, y)
      return cv[(y + y0) * CANW + x + x0]
    end, true)
    A.frames[name] = {id = id, hx = hx, hy = hy}
  end
  A.store = S
  return A
end

-- Sends the art to the card: colors, sprite tables, pixels.
function M.load(iso, info, A)
  for i, c in ipairs(M.PALETTE) do iso.color(i, c) end
  local S = A.store
  local tbl = {}
  for id = 0, 63 do tbl[id + 1] = S.entries[id] or string.rep("\0", 8) end
  iso.load(table.concat(tbl), info.map - 8 * 64)
  iso.load(string.rep("\0", 8 * 64), info.sprites64)
  for _, R in ipairs(S.regions) do
    if #R.blobs > 0 then iso.load(table.concat(R.blobs), R.start) end
  end
end

return M
