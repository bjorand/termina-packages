-- mochi things: the art of the second page of buttons: its icons, the hats,
-- the present and the rainbow. art.lua lends its canvas and its colors.
local M = {}

local ICONS = {
  -- dance: two notes
  {
    "........kkkkkkkk....",
    ".......kllllllllk...",
    ".......kllllllllk...",
    ".......kLkkkkkkLk...",
    ".......kLk....kLk...",
    ".......kLk....kLk...",
    ".......kLk....kLk...",
    ".......kLk....kLk...",
    ".......kLk....kLk...",
    "...kkkkkLk.kkkkLk...",
    "..kwlllLLkkwlllLk...",
    ".kwllllLLkwllllLk...",
    ".kllllLLkkllllLLk...",
    ".kLLLLLk.kLLLLLk....",
    "..kkkkk...kkkkk.....",
  },
  -- hide and seek: ears behind a bush
  {
    "...kkk......kkk.....",
    "..khhhk....khhhk....",
    "..khpphk..khpphk....",
    "..khpphk..khpphk....",
    "..kfpphkkkkfpphk....",
    "..kffkkdddckkffk....",
    "..kkkddccccdckkkk...",
    ".kddkccccccccckddk..",
    "kdccccdcccccdccccck.",
    "kcccccccccccccccccbk",
    "kcccdcccccccccdcccbk",
    "kccccccccdccccccccbk",
    "kbccccccccccccccccbk",
    "kbbcccbbccccbbcccbbk",
    ".kbbbbbbbbbbbbbbbbk.",
    "..kkkkkkkkkkkkkkkk..",
  },
  -- dress up: a bow
  {
    "....................",
    ".kkkk..........kkkk.",
    "kppppkk......kkppppk",
    "kpwwpppkk..kkppwwppk",
    "kpwpppppPkkPpppppppk",
    "kpppppPPkppkPPpppppk",
    "kppppPPPkwpkPPPppppk",
    "kpppppPPkppkPPpppppk",
    "kppppppPkPPkPppppppk",
    "kpppPPkkkkkkkkPPpppk",
    "kPPPkk.kPkkPk.kkPPPk",
    ".kkk..kPPkkPPk..kkk.",
    ".....kpppkkpppk.....",
    ".....kppk..kppk.....",
    "......kk....kk......",
  },
  -- paint: a pot and its brush
  {
    "...............kkk..",
    "..............kyyok.",
    ".............kyyok..",
    "............kyyok...",
    "...........kyyok....",
    "..kkkkkkkkkkkokkk...",
    ".kuuupppyyyikccllk..",
    ".kkuuuppyyyccclkkk..",
    ".kwkkkkkkkkkkkkkwk..",
    ".kwupwwyywwccwllwk..",
    ".kwupwwwywwwcwwlwk..",
    ".kwuwwwwwwwwcwwwwk..",
    ".kwwwwwwwwwwwwwwvk..",
    ".kwwwwwwwwwwwwwvvk..",
    "..kvwwwwwwwwwvvvk...",
    "...kkkkkkkkkkkkk....",
  },
  -- rain and rainbow
  {
    "......kkkkkkkk......",
    "....kkrrrrrrrrkk....",
    "...krryyyyyyyyrrk...",
    "..kryyccccccccyyrk..",
    ".kryccuuuuuuuuccyrk.",
    ".krycuukkkkkkuucyrk.",
    "kryckkkk....kkuucyrk",
    "krykwwwwk....kuucyrk",
    "krkwwwwwwkk..kkkkyrk",
    "kkwwwwwwwwwkkwwwwkkk",
    "kwwwwwwwwwwkwwwwwwwk",
    "kUUwwwwwwUUkUwwwwwUk",
    ".kkkkkkkkkk.kkkkkkk.",
    "..kuk.kuk.kuk.kuk...",
    "...k...k...k...k....",
  },
}

-- The icon of the memory game: two cards, a heart on the one in front.
local CARDS = {
  ".kkkkkkk.........",
  "kllllllkkkkkkkkk.",
  "klLLLLkwwwwwwwwwk",
  "klLLLLkwppwwwppwk",
  "klLLLLkppppwppppk",
  "klLLLLkpppppppppk",
  "klLLLLkpppppppppk",
  "klLLLLkwpppppppwk",
  "klLLLLkwwpppppwwk",
  "klLLLLkwwwpppwwwk",
  "klllllkwwwwpwwwwk",
  ".kkkkkkwwwwwwwwwk",
  ".......kkkkkkkkk.",
}

local BOW = {
  ".kkkk........kkkk.",
  "krrrrkk....kkrrrrk",
  "krssrrrkkkkrrssrrk",
  "krsrrrRksrkRrrrrrk",
  "krrrrRRkrrkRRrrrrk",
  "krrrrrRkRRkRrrrrrk",
  "kRRrrrkkkkkkrrrRRk",
  ".kkkkk......kkkkk.",
}
local CROWN = {
  "....k........kk........k....",
  "...kyk......kppk......kyk...",
  "...kyk......kPPk......kyk...",
  "..kYyyk....kyyyyk....kYyyk..",
  "..kYyyyk..kYyyyyyk..kYyyyk..",
  "..kYyyyykkYyyyyyyykkYyyyok..",
  "..kYyyyyyyyyyyyyyyyyyyyyok..",
  "..kYyyyyyyyyyyyyyyyyyyyyok..",
  "..kYyuuyyyyyrryyyyyuuyyyok..",
  "..kYyuByyyyyrRyyyyyuByyook..",
  "..kyyyyyyyyyyyyyyyyyyyyook..",
  "..kooooooooooooooooooooook..",
  "...kkkkkkkkkkkkkkkkkkkkkk...",
}
local LENS = {  -- one round lens, drawn once over each eye
  "....kkkkkk....",
  "..kkPPPPPPkk..",
  ".kPPk....kPPk.",
  ".kPk......kPk.",
  "kPk........kPk",
  "kPk........kPk",
  "kPk........kPk",
  "kPk........kPk",
  "kPk........kPk",
  "kPk........kPk",
  ".kPk......kPk.",
  ".kPPk....kPPk.",
  "..kkPPPPPPkk..",
  "....kkkkkk....",
}
local ARROW = {
  "..kkkkkkk..",
  ".kVVVVVVVk.",
  "kVVVpVVVVVk",
  "kVVVppVVVVk",
  "kVVVpppVVVk",
  "kVVVppppVVk",
  "kVVVpppVVVk",
  "kVVVppVVVVk",
  "kvVVpVVVVvk",
  ".kvvvvvvvk.",
  "..kkkkkkk..",
}

local DUCK = {
  {
    "...........kkkk...",
    "..........kwwwwk..",
    ".........kwwwewk..",
    ".........kwwwwkkkk",
    ".........kwwwwyyyk",
    ".k.......kwwwwkkk.",
    "kwkkkkkkkwwwwwk...",
    "kwwwwwwwwwwwwwk...",
    "kwwwwUUUUwwwwwk...",
    "kvwwwwUUUUwwwwk...",
    ".kvwwwwwwwwwwk....",
    "..kvvwwwwwwvk.....",
    "...kkkkkkkkk......",
    ".....yk.yk........",
    "....yyy.yyy.......",
  },
  {
    "..................",
    "...........kkkk...",
    "..........kwwwwk..",
    ".........kwwwewk..",
    ".........kwwwwkkkk",
    ".k.......kwwwwyyyk",
    "kwkkkkkkkwwwwwkkk.",
    "kwwwwwwwwwwwwwk...",
    "kwwwwUUUUwwwwwk...",
    "kvwwwwUUUUwwwwk...",
    ".kvwwwwwwwwwwk....",
    "..kvvwwwwwwvk.....",
    "...kkkkkkkkk......",
    "......yy.yk.......",
    ".....yyy.yyy......",
  },
}
local DUCKLING = {
  ".....kkk..",
  "....kYYYk.",
  "....kYeYkk",
  ".k..kYYYyk",
  "kYkkYYYYk.",
  "kYYYYYYYk.",
  "kyYYYYYyk.",
  ".kkkkkkk..",
  "...y.y....",
}
local DIZZY = {
  ".kkkkk...",
  "k.....k..",
  "k..kk..k.",
  "k.k..k.k.",
  "k.k.kk.k.",
  "k..k...k.",
  ".k....k..",
  "..kkkk...",
}
local CANDLE = {
  "..y..",
  ".yYy.",
  ".yYy.",
  "..Y..",
  "..k..",
  ".kPk.",
  ".kwk.",
  ".kPk.",
  ".kwk.",
  ".kPk.",
  ".kwk.",
  ".kPk.",
  ".kkk.",
}
local BLOWN = {
  ".....", ".....", ".....", ".....", "..k..", ".kPk.", ".kwk.", ".kPk.", ".kwk.", ".kPk.", ".kwk.", ".kPk.", ".kkk.",
}

-- What the hats are called, in the order they are given; where: on top of
-- the head (the sprout goes under), on an ear, over the eyes.
M.HATS = {
  {"a red bow", "ear"}, {"a party hat", "top"}, {"round glasses", "eyes"},
  {"a straw hat", "top"}, {"a magic hat", "top"}, {"a golden crown", "top"},
}

-- Returns the icons, the sets of the activities, those of the hats, and the
-- arrow: lists of {canvas, ax, ay, w} as art.lua's S.share takes them.
function M.draw(canvas, drawn, C)
  local icons = {}
  for i, rows in ipairs(ICONS) do icons[i] = {drawn(rows), 10, 8} end

  -- A present: the box, and its lid apart to fly off.
  local box = canvas(30, 22)
  box:rect(2, 1, 26, 20, C.blue2) box:rect(2, 1, 4, 20, C.blue3) box:rect(24, 1, 4, 20, C.blue1)
  box:rect(12, 1, 6, 20, C.pink) box:rect(16, 1, 2, 20, C.pinkDk)
  local lid = canvas(34, 17)
  lid:rect(1, 9, 32, 7, C.blue2) lid:rect(1, 9, 32, 2, C.blue3) lid:rect(1, 14, 32, 2, C.blue1)
  lid:rect(14, 9, 6, 7, C.pink)
  lid:blob(11, 5.5, 6, 4, {C.pinkDk, C.pink}) lid:blob(23, 5.5, 6, 4, {C.pinkDk, C.pink})
  lid:blob(17, 7, 3, 3, {C.pinkDk})

  -- The left half of a rainbow.
  local r = 112
  local bow = canvas(r, r)
  local bands = {C.lilac2, C.blue2, C.leaf3, C.glow2, C.glow1, C.red3}
  for y = 0, r - 1 do
    for x = 0, r - 1 do
      local d = ((r - x - 0.5) ^ 2 + (r - y - 0.5) ^ 2) ^ 0.5
      local k = math.floor((d - (r - 13)) / 2) + 1
      if bands[k] then bow:set(x, y, bands[k]) end
    end
  end
  local balloon = canvas(21, 42)
  balloon:blob(10.5, 12.5, 9, 11, {C.red1, C.red2, C.red3, C.red4}, {side = 0.25, pear = -0.12})
  balloon:rect(9, 24, 3, 2, C.red1)
  for y = 26, 40 do balloon:set(10 + math.floor(1.5 * math.sin(y / 2.5) + 0.5), y, C.ink) end

  -- The birthday cake: two tiers, icing that drips, a plate.
  local cake = canvas(64, 34)
  cake:blob(32, 30, 31, 2.8, {C.blue2, C.blue3, C.white})
  local function tier(x, y, w, h)
    cake:rect(x, y, w, h, C.wood4)
    cake:rect(x + w - 5, y, 5, h, C.wood3)
    cake:rect(x, y + h // 2, w, 2, C.pinkDk)
    for i = 0, w - 1 do
      local drip = 4 + math.floor(1.6 * math.sin(i * 0.9) + 0.5)
      cake:rect(x + i, y, 1, drip, i > w - 5 and C.pink or C.white)
    end
  end
  tier(7, 14, 50, 16)
  tier(15, 2, 34, 12)
  for i = 0, 5 do cake:rect(11 + 8 * i, 25, 2, 2, ({C.red2, C.blue2, C.lilac1})[i % 3 + 1]) end

  -- Mushrooms, in the two reds that iso.frame can turn into another color:
  -- with dots, with stripes, and one with a pointed cap.
  local function mushroom(kind)
    local c = canvas(32, 30)
    c:blob(16, 21, 6.5, 8, {C.wall1, C.wall2, C.wall3}, {side = 0.2})
    c:rect(13, 20, 2, 3, C.eye) c:rect(18, 20, 2, 3, C.eye)
    for y = 1, 16 do
      local k = (y - 0.5) / 16
      local half = kind == 3 and 1 + 12.5 * k ^ 1.3 or 14 * (1 - (1 - k) ^ 2.2) ^ 0.5
      for x = 0, 31 do
        local dx = x + 0.5 - 16
        if dx > -half and dx < half then
          local shade = y > 14 or dx > half * 0.72
          local mark = kind == 2 and math.floor(dx / 4 + 0.5) % 2 == 1
          c:set(x, y, mark and C.white or shade and C.red2 or C.red3)
        end
      end
    end
    if kind == 1 then
      for _, d in ipairs {{16, 6, 3}, {8, 11, 2.2}, {24, 11, 2.2}, {16, 14, 1.6}} do
        c:blob(d[1], d[2], d[3], d[3] * 0.85, {C.white})
      end
    end
    return c:outline(C.ink)
  end
  -- A bottle of medicine, its syrup in the same two reds.
  local bottle = canvas(24, 32)
  bottle:rect(8, 1, 8, 5, C.wood3) bottle:rect(8, 1, 3, 5, C.wood4)
  bottle:rect(9, 6, 6, 4, C.blue3)
  bottle:blob(12, 20, 10, 10.5, {C.red2, C.red3, C.red3}, {power = 3.5, side = 0.2})
  bottle:rect(6, 15, 12, 11, C.white)
  bottle:rect(11, 17, 2, 7, C.pinkDk) bottle:rect(8, 19, 8, 3, C.pinkDk)

  -- Balance: a big ball to stand on, and the stars to win.
  local function star(r, light, dark)
    local c = canvas(2 * r + 3, 2 * r + 3)
    local m = r + 1.5
    for y = 0, c.h - 1 do
      for x = 0, c.w - 1 do
        local dx, dy = x + 0.5 - m, y + 0.5 - m
        -- How far the edge of a five-pointed star is, this way.
        local a = math.abs((math.atan(dx, -dy) / (2 * math.pi) * 5 + 0.5) % 1 - 0.5) * 2
        if (dx * dx + dy * dy) ^ 0.5 < r * (1 - 0.52 * a) then
          c:set(x, y, dy > r * 0.25 and dark or light)
        end
      end
    end
    return c:outline(C.ink)
  end
  local function bigBall(r)
    local c = canvas(2 * r + 3, 2 * r + 3)
    local m = r + 1.5
    c:blob(m, m, r, r, {C.blue1, C.blue2, C.blue2, C.blue3})
    for y = 0, c.h - 1 do
      local k = math.abs(y + 0.5 - m) / r
      if k < 0.32 then
        for x = 0, c.w - 1 do
          if c:get(x, y) > 0 then c:set(x, y, k > 0.24 and C.white or x > m + r * 0.5 and C.red2 or C.red3) end
        end
      end
    end
    return c:outline(C.ink)
  end

  -- Football: a piece of the net (4 by 2 of them), a post, half of the bar, the ball.
  local net = canvas(65, 42)
  for y = 0, 41 do
    for x = 0, 64 do
      if x % 13 == 6 and y % 3 == 0 or y % 14 == 13 and x % 3 == 0 then net:set(x, y, C.cloud1) end
    end
  end
  local post = canvas(7, 92)
  post:rect(1, 1, 5, 90, C.white) post:rect(4, 1, 2, 90, C.cloud1)
  local bar = canvas(132, 7)
  bar:rect(0, 1, 132, 5, C.white) bar:rect(0, 4, 132, 2, C.cloud1)
  bar:rect(0, 0, 132, 1, C.ink) bar:rect(0, 6, 132, 1, C.ink)
  local function football(k)
    local c = canvas(24 * k // 1, 24 * k // 1)
    c:blob(12 * k, 12 * k, 10.5 * k, 10.5 * k, {C.blue3, C.cloud1, C.white, C.white})
    for _, d in ipairs {{12, 12, 3.2}, {12, 2.5, 2.4}, {3, 9, 2.2}, {21, 9, 2.2}, {6, 19.5, 2.2}, {18, 19.5, 2.2}} do
      c:blob(d[1] * k, d[2] * k, d[3] * k, d[3] * k, {C.ink}, {over = true})
    end
    return c:outline(C.ink)
  end

  -- Memory: the back of a card, and a card seen from the side; its face is
  -- a button's plate.
  local function card(w, edge, fill)
    local c = canvas(w, 46)
    local function plate(x, y, pw, ph, color)
      c:rect(x + 1, y, pw - 2, ph, color) c:rect(x, y + 1, pw, ph - 2, color)
    end
    plate(1, 1, w - 2, 44, edge)
    if fill then plate(4, 4, w - 8, 38, fill) end
    return c
  end
  local back = card(50, C.white, C.lilac1)
  back:blob(20, 19.5, 6.5, 6, {C.lilac2}) back:blob(30, 19.5, 6.5, 6, {C.lilac2})
  for i = 0, 11 do back:rect(14 + i, 21 + i, 22 - 2 * i, 1, C.lilac2) end

  local acts = {
    memory = {{back:outline(C.ink), 25, 23}, {card(5, C.lilac2):outline(C.ink), 2, 23}},
    balance = {{bigBall(20), 21, 42}, {star(10, C.glow2, C.glow1), 11, 11}, {star(10, C.plate2, C.plate1), 11, 11}},
    goal = {{net, 0, 41}, {post:outline(C.ink), 3, 91}, {bar, 131, 3}, {football(1), 12, 12}},
    forage = {{mushroom(1), 16, 28}, {mushroom(2), 16, 28}, {mushroom(3), 16, 28},
              {bottle:outline(C.ink), 12, 30}, {drawn(DIZZY), 4, 4}},
    gift = {{box:outline(C.ink), 15, 20}, {lid:outline(C.ink), 17, 15}},
    rain = {{bow, r - 1, r - 1}},
    visit = {{drawn(DUCK[1]), 9, 14}, {drawn(DUCK[2]), 9, 14}, {drawn(DUCKLING), 5, 8},
             {balloon:outline(C.ink), 10, 13}},
    party = {{cake:outline(C.ink), 32, 32}, {drawn(CANDLE), 2, 12}, {drawn(BLOWN), 2, 12}},
  }

  local party = canvas(30, 32)
  for y = 5, 30 do
    local half = (y - 4) * 13 / 26
    for x = 0, 29 do
      local dx = x + 0.5 - 15
      if dx > -half and dx < half then
        local s = (x + y) % 10 < 5
        party:set(x, y, dx > half * 0.55 and (s and C.lilac1 or C.pinkDk) or s and C.lilac2 or C.glow2)
      end
    end
  end
  party:blob(15, 4, 3.5, 3.5, {C.pinkDk, C.pink, C.white})
  local straw = canvas(54, 25)
  straw:blob(27, 19, 25.5, 4.6, {C.wood3, C.glow1, C.glow2, C.glow2})
  straw:blob(27, 13, 15, 11.5, {C.wood3, C.glow1, C.glow2, C.glow2}, {power = 2.6})
  for x = 12, 42 do
    for y = 14, 17 do
      if straw:get(x, y) > 0 then straw:set(x, y, y == 17 and C.red1 or C.red2) end
    end
  end
  for x = 3, 50, 4 do straw:set(x, 20, C.wood4) straw:set(x + 1, 21, C.wood4) end
  local magic = canvas(42, 36)
  for y = 2, 30 do
    local half = 1 + (y - 2) * 13 / 30
    local mid = 21 + (y < 14 and (14 - y) * 0.5 or 0)  -- its tip leans
    for x = 0, 41 do
      local dx = x + 0.5 - mid
      if dx > -half and dx < half then magic:set(x, y, dx < -half * 0.3 and C.lilac2 or C.lilac1) end
    end
  end
  magic:blob(21, 30.5, 19, 4, {C.lilac1, C.lilac2, C.lilac2})
  for _, s in ipairs {{22, 12}, {16, 21}, {26, 23}} do
    magic:rect(s[1] - 1, s[2], 3, 1, C.glow2) magic:rect(s[1], s[2] - 1, 1, 3, C.glow2)
  end
  local hats = {
    {{drawn(BOW), 9, 5}}, {{party:outline(C.ink), 15, 28}}, {{drawn(LENS), 7, 7}},
    {{straw:outline(C.ink), 27, 18}}, {{magic:outline(C.ink), 21, 29}}, {{drawn(CROWN), 14, 9}},
  }
  return icons, acts, hats, drawn(ARROW), {{mushroom(1), 16, 15}, {bigBall(9), 10, 10}, {football(0.75), 9, 9},
                                        {drawn(CARDS), 8, 6}}
end

return M
