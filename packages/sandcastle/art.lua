-- sandcastle.art: the props' colors and sprites (termina.terrain.sprites).
-- A sprite is drawn as rows of characters: "." clear, "1" to "9" and "a"
-- to "z" the props colors 1 to 35. Its foot (the dot that stands on the
-- sand) is x, y, by default the middle of its last row.
local M = {}

M.COLORS = {
  0xF6EEE2, -- 1 shell
  0xEBA6A2, -- 2 pink shell
  0xB88E7C, -- 3 shell's shade
  0xEA7A32, -- 4 starfish
  0xA84A1C, -- 5 starfish's shade
  0x6C4A2A, -- 6 wood
  0xDC322E, -- 7 red flag
  0x8C1C1C, -- 8 red flag's shade
  0xFFE468, -- 9 flame
  0xFF8424, -- a flame's heart
  0xFAFAFA, -- b gull
  0xA2AAB4, -- c gull's wing
  0x2C2C30, -- d gull's eye and legs
  0xF2C23E, -- e beak
  0x3456C8, -- f blue flag
  0x1C2C74, -- g blue flag's shade
  0xB4DCEC, -- h fish
  0x4E6E98, -- i fish's back
  0x8E5A34, -- j hull
  0xE4E0D4, -- k sail's shade
}
-- Colors that the night does not darken: the flames.
M.GLOW = {9, 10}

local function sprite(rows, x, y)
  local w, h = #rows[1], #rows
  local px = {}
  for r = 1, h do
    local row = rows[r]
    for c = 1, w do
      local ch = row:sub(c, c)
      local v = ch == "." and 0 or tonumber(ch, 36) or 0
      px[#px + 1] = string.char(v)
    end
  end
  return {w = w, h = h, x = x or w // 2, y = y or h - 1, px = table.concat(px)}
end

-- Names to sprite numbers (from 0, as terrain.frame wants them).
M.S = {}
local list = {}
local function add(name, s)
  list[#list + 1] = s
  M.S[name] = #list - 1
end

add("shell", sprite{
  ".111.",
  "13131",
  ".333.",
})
add("scallop", sprite{
  "..2..",
  ".222.",
  "22322",
  ".232.",
})
add("starfish", sprite{
  "..4..",
  ".444.",
  "44544",
  ".4.4.",
  "4...4",
})
add("flag1", sprite({
  "67777..",
  "677778.",
  "6777778",
  "67777..",
  "678....",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
}, 0))
add("flag2", sprite({
  "6.777..",
  "6777778",
  "677778.",
  "6777...",
  "68.....",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
}, 0))
add("bflag1", sprite({
  "6ffff..",
  "6ffffg.",
  "6fffffg",
  "6ffff..",
  "6fg....",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
}, 0))
add("bflag2", sprite({
  "6.fff..",
  "6fffffg",
  "6ffffg.",
  "6fff...",
  "6g.....",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
  "6......",
}, 0))
add("fallen", sprite{
  "....778..",
  "666666666",
  "....87...",
})
add("bfallen", sprite{
  "....ffg..",
  "666666666",
  "....gf...",
})
add("torch1", sprite{
  ".9.",
  "9a9",
  ".a.",
  "666",
  ".6.",
  ".6.",
  ".6.",
  ".6.",
})
add("torch2", sprite{
  "..9",
  ".9a",
  ".a9",
  "666",
  ".6.",
  ".6.",
  ".6.",
  ".6.",
})
add("gull", sprite{
  "...bb..",
  "..bbde.",
  "cbbbb..",
  ".cccb..",
  "..d.d..",
})
add("peck", sprite{
  ".......",
  "...bb..",
  "cbbbbb.",
  ".cccbde",
  "..d.d..",
})

-- The boat: rocking on the water, then lying on the sand.
add("boat1", sprite{
  "....1......",
  "....11.....",
  "....1k1....",
  "....1k11...",
  "....1kk11..",
  "....6......",
  "j7777777777",
  ".jjjjjjjjj.",
  "..jjjjjjj..",
})
add("boat2", sprite{
  "...1.......",
  "...11......",
  "...1k1.....",
  "...1k11....",
  "...1kk11...",
  "....6......",
  "77777777j..",
  ".jjjjjjjjj.",
  "..jjjjjjjj.",
})
add("beached", sprite{
  "......1....",
  ".....11....",
  "....1k1....",
  "...1k11....",
  "..6........",
  "77777777j..",
  ".jjjjjjjjjj",
})
-- A fish jumping: going up, at the top, coming down.
add("fishup", sprite({
  "....h",
  "...hd",
  "..hi.",
  ".ii..",
  "i.i..",
}, 1, 4))
add("fishtop", sprite{
  "i.hhh.",
  ".ihhhd",
  "i.iii.",
})
add("fishdown", sprite({
  "i.i..",
  ".ii..",
  "..hi.",
  "...hd",
  "....h",
}, 1, 4))
-- A gull going by, wings up and down.
add("fly1", sprite{
  "dc.........cd",
  ".cc.......cc.",
  "..cbb...bbc..",
  "....bbbbbde..",
})
add("fly2", sprite{
  "....bbbbbde..",
  "..cbb...bbc..",
  ".cc.......cc.",
  "dc.........cd",
})
-- What it drops, and where that lands.
add("drop", sprite{
  "b",
  "b",
})
add("splat", sprite{
  ".b..b",
  "bbcbb",
  ".bb..",
})

M.SPRITES = list

return M
