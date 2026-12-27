-- mochi look: the colors of the hour. The sky goes from night to dawn, day
-- and dusk; the rest of the world takes the light's tint. At night the card
-- keeps the plain colors around the lamps (its night colors elsewhere), so
-- changing the hour only sends two sets of colors: nothing is drawn again.
local M = {}

M.FURS = {
  {0xd29a78, 0xf0c8a0, 0xfce4c4, 0xfff6e4},  -- cream
  {0xd87894, 0xf4a8bc, 0xfdd0da, 0xffecf0},  -- pink
  {0x68b49c, 0x98dcc0, 0xc8f4e0, 0xeefff8},  -- mint
  {0x9880c8, 0xc0a8e8, 0xe0d0fa, 0xf6f0ff},  -- lilac
  {0x689ccc, 0x9cc8f0, 0xcce8fc, 0xf0faff},  -- sky blue
  {0xd8a840, 0xf8d468, 0xffeca0, 0xfffbdc},  -- lemon
  {0xe07c58, 0xffac88, 0xffd2b8, 0xffefe4},  -- peach
  {0x84ac50, 0xb4d878, 0xdcf0a8, 0xf8ffe0},  -- lime
}

-- hour, sky at the top, in the middle, at the horizon, tint (% r, g, b),
-- stars (0 to 1)
local HOURS = {
  {0, {0x181c4a, 0x2c3674, 0x5a609c}, {42, 46, 80}, 1},
  {5.5, {0x1c2254, 0x3c4484, 0x7a74a8}, {46, 50, 82}, 1},
  {7, {0x7a9ad8, 0xf4b8c0, 0xffe0b0}, {92, 84, 88}, 0},
  {9, {0x6cb8f0, 0xa4dcfa, 0xe4f6ff}, {100, 100, 100}, 0},
  {17, {0x6cb8f0, 0xa4dcfa, 0xe4f6ff}, {100, 100, 100}, 0},
  {19, {0x7478c8, 0xf49ca4, 0xffd490}, {98, 84, 80}, 0},
  {20.5, {0x2c3070, 0x6c5898, 0xd08ca0}, {62, 58, 82}, 0.6},
  {22, {0x181c4a, 0x2c3674, 0x5a609c}, {42, 46, 80}, 1},
  {24, {0x181c4a, 0x2c3674, 0x5a609c}, {42, 46, 80}, 1},
}

-- After a bad mushroom.
local SICK = {0x3c8a44, 0x5cb450, 0x88d468, 0xb0ec90}

local function mix(a, b, t)
  local out = 0
  for s = 16, 0, -8 do
    local x, y = a >> s & 255, b >> s & 255
    out = out | math.floor(x + (y - x) * t + 0.5) << s
  end
  return out
end
M.mix = mix

local function at(hour)
  hour = hour % 24
  local i = 1
  while HOURS[i + 1][1] <= hour do i = i + 1 end
  local a, b = HOURS[i], HOURS[i + 1]
  local t = (hour - a[1]) / (b[1] - a[1])
  local sky, tint = {}, {}
  for k = 1, 3 do
    sky[k] = mix(a[2][k], b[2][k], t)
    tint[k] = a[3][k] + (b[3][k] - a[3][k]) * t
  end
  return sky, tint, a[4] + (b[4] - a[4]) * t
end

local function c565(c) return (c >> 19 & 31) << 11 | (c >> 10 & 63) << 5 | (c >> 3 & 31) end

-- The two sets of colors for this hour. sleep (0 to 1) brings the night in,
-- whatever the hour; twinkle (0 to 1) moves the stars; flash whitens all;
-- sick (0 to 1) turns the fur green.
-- Returns the plain set, the night set (128 colors as the card stores them)
-- and whether it is dark enough for the lamps.
function M.colors(art, fur, hour, sleep, twinkle, flash, sick)
  local sky, tint, stars = at(hour)
  if sleep > 0 then
    local s2, t2, st2 = at(23)
    for k = 1, 3 do
      sky[k] = mix(sky[k], s2[k], sleep)
      tint[k] = tint[k] + (t2[k] - tint[k]) * sleep
    end
    stars = stars + (st2 - stars) * sleep
  end
  local C, n = art.C, art.SKY
  local base = {}
  for i, c in ipairs(art.BASE) do base[i] = c end
  for i = 1, 4 do base[C.fur1 + i - 1] = mix(M.FURS[fur][i], SICK[i], sick or 0) end
  local own = {}  -- colors the tint leaves alone
  for i = 0, n - 1 do
    local p = i * 2 / (n - 1)
    local c = p < 1 and mix(sky[1], sky[2], p) or mix(sky[2], sky[3], p - 1)
    base[C.sky1 + i], own[C.sky1 + i] = c, true
  end
  for i = 1, 4 do
    local shine = i % 2 == 0 and 0.45 + 0.5 * twinkle or 0.95 - 0.5 * twinkle
    base[C["star" .. i]] = mix(base[C.sky1 + i - 1], 0xfff8e0, stars * shine)
    own[C["star" .. i]] = true
  end
  for _, k in ipairs {"moon1", "moon2", "glow1", "glow2", "text", "bar", "plate1", "plate2", "plate3",
                    "sel", "empty"} do
    own[C[k]] = true
  end
  local dark = math.min(tint[1], tint[2], tint[3]) < 99
  local day, night = {string.pack("<I2", 0)}, {string.pack("<I2", 0)}
  for i = 1, 127 do
    local c = base[i] or 0
    local d = c
    if not own[i] then
      d = (c >> 16) * tint[1] // 100 << 16 | (c >> 8 & 255) * tint[2] // 100 << 8
        | (c & 255) * tint[3] // 100
    end
    -- Lamplight: warm, and only as strong as the dark around it.
    if not own[i] and dark then
      local warm = (c >> 16) << 16 | (c >> 8 & 255) * 90 // 100 << 8 | (c & 255) * 72 // 100
      c = mix(d, warm, 0.75)
    end
    if flash > 0 then c, d = mix(c, 0xffffff, flash), mix(d, 0xffffff, flash) end
    day[i + 1], night[i + 1] = string.pack("<I2", c565(c)), string.pack("<I2", c565(d))
  end
  return table.concat(day), table.concat(night), dark
end

return M
