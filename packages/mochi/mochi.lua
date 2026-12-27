-- mochi: a little round creature to care for, in a quiet meadow.
--
--   mochi            your Mochi
--   mochi <name>     another one, so that everyone has their own
--   mochi -h <0-23>  the meadow at this hour (default: the clock's)
--   mochi -b         a birthday party right now
--   mochi -s <name>  a surprise right now: sneeze, ducks, balloon, snow,
--                    petals, star, fireworks
--
--   Left/Right and Space (or 1 to 5, or a click on a button):
--     feed, ball, bath, bed, cuddle; then, on the second page (6 to 0):
--     dance, hide and seek, dress up, paint, rain and its rainbow
--   Space or a click in time sends the ball back up
--   M music on/off    Esc or Q quits (everything is saved)
--
-- Nothing bad can happen here: needs go down slowly, never to nothing, and
-- Mochi never falls ill or dies. Each time one is met, Mochi grows a little
-- (the sprout on its head buds, then blooms) and so does the garden. Meals
-- make it rounder, up to a point; playing ball and time make it slimmer.
-- Games are on the third page of buttons.
-- It has a birthday every week, which is a year for a Mochi (YEAR), and small
-- surprises come by. Now and then a present falls from the sky: a hat to wear. The console's
-- RGB LED, if there is one, glows with Mochi's mood.
--
-- The video card draws it all with its iso engine used as a 2D sprite engine
-- (see flit and sandtower): the sky and the meadow are the map, made of 32x8
-- bricks; the house, the hills and the flowers are the map's objects, which
-- cost nothing once drawn; what moves is "people".
local key, sys, store, iso = termina.key, termina.sys, termina.store, termina.iso
local synth, fx, mouse = termina.synth, termina.fx, termina.mouse

if not (iso and iso.info and iso.info()) then
  print("mochi: needs the video card's iso engine (TERMINA 8 or later)")
  return
end
local info = iso.info()
local art = require "mochi.art"
local look = require "mochi.look"
local things = require "mochi.things"
local C = art.C
local floor, sin, pi = math.floor, math.sin, math.pi
local min, max = math.min, math.max
local random = sys.random  -- random(n): 1 to n

local FRAME_MS = 40
local MAPN, CAMX, CAMY = 44, -134, 88
local HORIZON = 42         -- first map row of the meadow (y = 248)
local HOME_X, GROUND = 150, 366
local PANEL = 72  -- the depth of the icons, over their plates (near the bottom
                  -- of the view the card draws depths that far)
local W, VIEWH, NEAR, FAR  -- the view; the depths of what is near, far

local forced, profile, party, surprise
do
  local i = 1
  while arg[i] do
    if arg[i] == "-h" then
      forced = tonumber(arg[i + 1])
      i = i + 1
    elseif arg[i] == "-b" then party = true
    elseif arg[i] == "-s" then
      surprise = arg[i + 1]
      i = i + 1
    else
      profile = arg[i]:lower():gsub("%W", ""):sub(1, 8)
    end
    i = i + 1
  end
end
local SAVE = "mochi." .. (profile or "me")

-- ---------------------------------------------------------------- pet

-- The needs, from 0 to 4 hearts, in the order of the buttons; what they
-- lose in an hour.
local NEEDS = {"food", "fun", "clean", "energy", "love"}
local FADE = {food = 0.35, fun = 0.4, clean = 0.2, energy = 0.3, love = 0.25}
local LOWEST = 0.6        -- while playing
local LOWEST_AWAY = 1.2   -- after a time away
local GROW = {20, 60}     -- care points to reach stages 2 and 3
local MEAL = 0.4          -- how much rounder a meal makes Mochi (art.ROUND at most)
local SLIM = 0.15         -- and how much slimmer an hour
local GIFT = 8            -- care points between two presents
local YEAR = 7 * 86400     -- seconds in a year of Mochi's life
local GARDEN = 4          -- care points for each step of the garden

local pet

local function save()
  local v = {}
  for i, n in ipairs(NEEDS) do v[i] = string.format("%.2f", pet[n]) end
  v[#v + 1] = string.format("%.2f", pet.round)
  for _, n in ipairs {pet.hat, pet.gifts, pet.birth, pet.party} do v[#v + 1] = n end
  store.set(SAVE, table.concat({"1", pet.name, pet.fur, pet.stage, pet.care,
                                sys.epoch() or 0, table.concat(v, " ")}, "|"))
end

local function newPet()
  pet = {name = "", fur = random(#look.FURS), stage = 0, care = 0, round = 0,
         hat = 0, gifts = 0, birth = 0, party = 0}
  for _, n in ipairs(NEEDS) do pet[n] = 2.5 end
end

local function loadPet()
  newPet()
  local s = store.get(SAVE, "")
  local name, fur, stage, care, when, needs = tostring(s):match("^1|([^|]*)|(%d+)|(%d+)|(%d+)|(%-?%d+)|(.*)$")
  if not name then return end
  pet.name = name
  pet.fur = max(1, min(#look.FURS, floor(tonumber(fur))))
  pet.stage, pet.care = min(3, floor(tonumber(stage))), floor(tonumber(care))
  local now = sys.epoch()
  when = tonumber(when)
  local hours = now and when > 0 and now > when and (now - when) / 3600 or 0
  local i = 0
  for v in needs:gmatch("%S+") do
    i = i + 1
    local n = NEEDS[i]
    if n then
      v = tonumber(v) or 2
      -- Asleep while nobody was there: rested, a little hungry.
      if n == "energy" then v = min(4, v + hours / 2)
      else v = max(min(v, LOWEST_AWAY), v - FADE[n] * hours) end
      pet[n] = v
    elseif i == #NEEDS + 1 then
      pet.round = max(0, min(art.ROUND, (tonumber(v) or 0) - SLIM * hours))
    elseif i == #NEEDS + 2 then pet.hat = max(0, floor(tonumber(v) or 0))
    elseif i == #NEEDS + 3 then pet.gifts = max(0, min(#things.HATS, floor(tonumber(v) or 0)))
    elseif i == #NEEDS + 4 then pet.birth = tonumber(v) or 0
    elseif i == #NEEDS + 5 then pet.party = tonumber(v) or 0
    end
  end
  -- Born before Mochis had an age: on the day it was last seen.
  if pet.birth == 0 and pet.stage > 0 then pet.birth = when end
end

-- Mochi's age: years, and days; nil while the clock is not set.
local function age()
  local now = sys.epoch()
  if not now or now < 1600000000 or pet.stage == 0 then return nil end
  if pet.birth <= 0 or pet.birth > now then pet.birth = now end
  local s = now - pet.birth
  return s // YEAR, s // 86400
end
local function count(n, what) return n .. " " .. what .. (n == 1 and "" or "s") end
local function ageText()
  local years, days = age()
  if not years then return nil end
  return years > 0 and count(years, "year") or days > 0 and count(days, "day") or "new!"
end

-- ---------------------------------------------------------------- sound

local snd = synth and synth.present and synth.present()
local music = store.get("mochi.music", 1) == 1
if snd then
  synth.voice(1, {wave = "triangle", vol = 8, attack = 0, decay = 9, sustain = 0, release = 6})
  synth.voice(2, {wave = "triangle", vol = 7, attack = 3, decay = 10, sustain = 4, release = 9})
  synth.voice(3, {wave = "pulse", duty = 128, vol = 6, attack = 0, decay = 5, sustain = 0, release = 3})
  synth.voice(4, {wave = "noise", vol = 4, attack = 1, decay = 4, sustain = 0, release = 2})
end
local function hz(midi) return floor(440 * 2 ^ ((midi - 69) / 12) + 0.5) end
local function beep(m, ms) if snd then synth.note(3, hz(m), ms or 80) end end
local function hush(f, ms) if snd then synth.note(4, f, ms or 60) end end
local function chime(...)
  if not snd then return end
  local t = sys.millis()
  for i, m in ipairs {...} do synth.at(t + (i - 1) * 90, "note", 3, hz(m), 120) end
end

-- A music box that makes up its tune: a walk on five notes over four soft
-- chords. At night it is slower and leaves more silence.
local CHORDS = {{48, 64, 67}, {45, 60, 64}, {41, 60, 65}, {43, 62, 67}}
local SCALE = {72, 74, 76, 79, 81, 84, 86, 88}
local tune = {step = 0, at = 0, i = 3}
local function playMusic(now, night)
  if not (snd and music) then return end
  if tune.at < now then tune.at = now + 100 end
  while tune.at < now + 600 do
    local step = tune.step
    local chord = CHORDS[step // 8 % 4 + 1]
    if step % 8 == 0 then synth.at(tune.at, "note", 2, hz(chord[1]), 1100)
    elseif step % 8 == 4 then synth.at(tune.at, "note", 2, hz(chord[2] - 12), 700) end
    if random(100) <= (step % 2 == 0 and (night and 45 or 70) or (night and 8 or 25)) then
      tune.i = max(1, min(#SCALE, tune.i + random(5) - 3))
      local m = SCALE[tune.i]
      if step % 8 == 0 then m = chord[3] + 12 end
      synth.at(tune.at, "note", 1, hz(night and m - 12 or m), 350)
    end
    tune.step = step + 1
    tune.at = tune.at + (night and 420 or 300)
  end
end

-- ---------------------------------------------------------------- scene

local G         -- what is going on (below)
local BUTTONS = {30, 90, 150, 210, 270}
local BUTTON_Y = 436
-- The buttons shown: a page of five, the page of games, three things to
-- choose from in a game, or none.
local GAMES, CHOICE, NONE = {150}, {90, 150, 210}, {}
local function panel()
  if pet.stage == 0 or G.state == "name" or G.state == "party" then return NONE end
  if G.state == "forage" then return CHOICE end
  return G.sel > 10 and GAMES or BUTTONS
end
local A         -- the art, for the pet's stage
local people, np = {}, 0
local function put(sprite, x, y, flip, depth, name, color)
  if np >= 64 then return end
  np = np + 1
  local p = people[np]
  if not p then p = {}; people[np] = p end
  p.sprite, p.x, p.y = sprite, floor(x + 0.5) + CAMX, floor(y + 0.5) + CAMY
  p.flip, p.depth, p.name, p.tunic = flip, depth or NEAR, name, color or art.C.red2
end

-- Where the garden's flowers grow, around Mochi's clearing.
local BEDS = {
  {34, 408}, {266, 408}, {82, 416}, {218, 416}, {18, 376}, {284, 376},
  {146, 416}, {50, 392}, {242, 392}, {114, 408}, {186, 408}, {16, 344},
}

-- The map: bricks for the sky and the meadow, objects standing on it.
local function buildMap()
  local ground, object = {}, {}
  for y = 0, MAPN - 1 do
    for x = 0, MAPN - 1 do
      local d, k = x + y, y * MAPN + x + 1
      local t
      if d < HORIZON then
        local r = max(0, d - 11)
        local rows = HORIZON - 11
        local i = r * art.SKY // rows + 1
        local last = (r + 1) * art.SKY // rows + 1 > i
        if last and A.skyMix[i] then t = A.skyMix[i]
        elseif A.skyStar[i] and (x * 7 + y * 3) % 5 < 2 then t = A.skyStar[i]
        else t = A.sky[i] end
      else
        t = A.grass[({1, 2, 1, 3, 1, 4, 1})[(x * 5 + y * 3 + x * y) % 7 + 1]]
      end
      ground[k], object[k] = t, 0xFF
    end
  end
  -- Object sprite with its foot near (vx, vy) of the view.
  local function stand(sprite, vx, vy, flip)
    local d = (vy + CAMY - 8) // 8
    local x = floor(((vx + CAMX - 16) / 16 + d) / 2 + 0.5)
    local y = d - x
    if x < 0 or y < 0 or x >= MAPN or y >= MAPN then return vx, vy end
    object[y * MAPN + x + 1] = sprite | (flip and 0x80 or 0)
    return (2 * x - d) * 16 + 16 - CAMX, d * 8 + 8 - CAMY
  end
  -- The hills, two far and two near: a half and its mirror on two tiles of
  -- the same row.
  for i, vx in ipairs {50, 216, 142, 288} do
    local id, d = i <= 2 and A.hillFar or A.hillNear, i <= 2 and 40 or 41
    local x, dy = floor(((vx + CAMX - 16) / 16 + d) / 2 + 0.5), d * 8 + 8 - CAMY - 247
    object[(d - x) * MAPN + x + 1] = A.moved(iso, id, 0, dy)
    object[(d - x - 1) * MAPN + x + 2] = A.moved(iso, id, -32, dy) | 0x80
  end
  A.houseX, A.houseY = stand(A.house, 64, 272)
  stand(A.tree, 248, 264)
  A.lanternX, A.lanternY = stand(A.lantern, 268, 336)
  A.signX, A.signY = stand(A.sign, 42, 328)
  for i, b in ipairs(BEDS) do
    local n = pet.care // GARDEN - (i - 1)
    if n >= 1 then stand(A.flower[n < 3 and 1 or 2 + (i - 1) % 3], b[1], b[2]) end
  end
  -- The buttons' plates: each half on a free tile near its place, with an
  -- anchor of its own. Objects, they leave the "people" to what moves.
  G.panel = panel()
  do
    for _, cx in ipairs(G.panel) do
      for side = 0, 1 do
        local placed
        for d = 66, 69 do
          for x = d - MAPN + 1, MAPN - 1 do
            local k, fx = (d - x) * MAPN + x + 1, (2 * x - d) * 16 + 16 - CAMX
            local ax = side == 0 and fx - (cx - 26) or 26 - (fx - cx)
            if not placed and object[k] == 0xFF and ax >= 0 and ax <= 26 then
              placed = true
              object[k] = A.moved(iso, A.plate, ax - 26, d * 8 + 8 - CAMY - BUTTON_Y)
                          | (side == 1 and 0x80 or 0)
            end
          end
        end
      end
    end
  end
  local t = {}
  for i = 1, #ground do t[i] = string.char(ground[i], object[i]) end
  iso.map(MAPN, MAPN, table.concat(t))
end

local garden = -1  -- the garden's step on the screen
local function build()
  A = nil
  collectgarbage()
  A = art.build(info, 2 * MAPN * MAPN, pet.stage)
  A.store.load(iso)
  G.round = floor(pet.round)
  collectgarbage()
  if A.shape then A.shape(iso, G.round) end
  buildMap()
  garden = pet.care // GARDEN
  collectgarbage()
end

-- ---------------------------------------------------------------- state

G = {
  state = "idle",   -- idle, eat, play, bath, sleep, cuddle, grow; egg, name
  t = 0,            -- frames in this state
  frame = 0,
  sel = 1,
  x = HOME_X, dir = 1, hop = nil,
  sick = 0,         -- how green Mochi is, 0 to 1
  sleep = 0,        -- how far the night was brought in, 0 to 1
  flash = 0,
  blink = 60, lookX = 0,
  warmth = 0,
  idleSince = 0,
  food = 0,
  rainbow = 0,      -- frames it still shows
  touched = 0,      -- frame of the last key
  surpriseAt = 25 * 20,
  round = 0,
}
local bits = {}  -- hearts, bubbles... : {sprite, x, y, vx, vy, life, swing}

local function bit(sprite, x, y, vx, vy, life, swing)
  if #bits < 16 then
    bits[#bits + 1] = {s = sprite, x = x, y = y, vx = vx, vy = vy, n = life, sw = swing or 0, t = random(60)}
  end
end
local function hearts(n)
  for _ = 1, n do
    bit(A.heart, G.x + random(61) - 31, GROUND - 30 - random(30), 0, -0.7 - random(8) / 10, 30 + random(20), 1)
  end
end

local function enter(state)
  G.state, G.t = state, 0
  G.idleSince = G.frame
end

-- A need is met by v hearts. Care counts when Mochi wanted it.
local function give(need, v)
  local before = pet[need]
  pet[need] = min(4, before + v)
  if before < 3.5 then
    pet.care = pet.care + 1
    return true
  end
end
local function take(need, v) pet[need] = max(LOWEST, pet[need] - v) end

local function startHop(dx, high)
  if not G.hop then G.hop = {t = 0, dx = dx or 0, h = high or 14} end
end

local HEAD = 0  -- the top of Mochi's head, above the ground

-- Little squares of all colors, thrown in the air by the card.
local paper = {}
local function confetti(x, y)
  if not (fx and fx.available and fx.available()) then return end
  for i, c in ipairs {"#FF8BA0", "#FFE070", "#8CD0FF"} do
    local e = paper[i] or fx.emitter {count = 0, shape = "block", size = 6, life = 1600, gravity = 420,
                                      vx = {-190, 190}, vy = {-420, -140}, color = c, color2 = c}
    paper[i] = e
    if e then e:burst(14, floor(2 * x), floor(2 * y)) end
  end
end

-- The dance: a cheerful tune, 32 steps, queued at once.
local DANCE_MS, DANCE_FRAMES = 190, 160
local DANCE = {72, 76, 79, 76, 77, 0, 77, 81, 79, 76, 72, 76, 74, 0, 74, 0,
               72, 76, 79, 76, 77, 0, 77, 81, 79, 77, 76, 74, 72, 0, 84, 0}
local function danceTune()
  if not snd then return end
  synth.clear()
  local t = sys.millis() + 40
  for i, m in ipairs(DANCE) do
    local at = t + (i - 1) * DANCE_MS
    if m > 0 then synth.at(at, "note", 1, hz(m), 150) end
    if i % 2 == 1 then
      synth.at(at, "note", 2, hz(({48, 53, 48, 55})[(i - 1) // 4 % 4 + 1] + (i % 4 == 3 and 7 or 0)), 120)
    end
  end
  tune.at = t + #DANCE * DANCE_MS + 400
end

-- Hide and seek: over the house, the hill or the tree, two ears peek.
local SPOTS = {{x = 64, y = 197, drop = 30}, {x = 142, y = 226, drop = 22}, {x = 248, y = 184, drop = 30}}
local function hideAway()
  local h = G.hide
  local before = h.spot
  repeat h.spot = random(3) until h.spot ~= before
  h.t, h.found = 0, nil
end
local function guess(i)
  local h = G.hide
  h.pick = i
  if h.found or h.t < 12 then return end
  if i == h.spot then
    h.found, h.n = 0, h.n + 1
    confetti(SPOTS[i].x, SPOTS[i].y)
    chime(76, 79, 84)
    for _ = 1, 4 do bit(A.heart, SPOTS[i].x + random(41) - 21, SPOTS[i].y - 8, 0, -0.9, 35, 1) end
  else
    -- Not there: Mochi giggles, and shows its ears again.
    bit(A.bubble[2], SPOTS[i].x, SPOTS[i].y, 0, -0.8, 30, 2)
    beep(64, 60)
    h.t = 12
  end
end

-- The birthday: one candle a year (8 at most), to blow one by one.
local BIRTHDAY = {{67, 3}, {67, 1}, {69, 4}, {67, 4}, {72, 4}, {71, 8}, {67, 3}, {67, 1}, {69, 4}, {67, 4},
                  {74, 4}, {72, 8}, {67, 3}, {67, 1}, {79, 4}, {76, 4}, {72, 4}, {71, 4}, {69, 6},
                  {77, 3}, {77, 1}, {76, 4}, {72, 4}, {74, 4}, {72, 10}}
local function startParty(years)
  enter("party")
  A.showAct(iso, "party")
  G.sur, G.rainbow, G.hop = nil, 0, nil
  local n = max(1, min(8, years))
  G.candles, G.years, G.blown = {all = n, lit = n}, max(1, years), nil
  if not snd then return end
  synth.clear()
  local at = sys.millis() + 300
  for _, b in ipairs(BIRTHDAY) do
    synth.at(at, "note", 1, hz(b[1]), b[2] * 100)
    if b[2] >= 4 then synth.at(at, "note", 2, hz(b[1] - 12), b[2] * 90) end
    at = at + b[2] * 125
  end
  tune.at = at + 500
end
local function blow()
  local c = G.candles
  if c.lit == 0 or G.t < 15 then return end
  bit(A.bubble[1], G.x + (c.lit - (c.all + 1) / 2) * 4.4, GROUND - 24, 0, -0.9, 30, 1)
  c.lit = c.lit - 1
  hush(2500, 120)
  if c.lit == 0 then
    G.blown = 0
    pet.party = max(pet.party, age() or 0)
    pet.care = pet.care + 2
    for _, n in ipairs(NEEDS) do pet[n] = 4 end
    chime(72, 76, 79, 84, 88)
    hearts(8)
    startHop(0, 20)
    save()
  end
end

-- Surprises: every minute or so, when nothing else is going on.
local WORDS = {
  sneeze = "Atchoo!", ducks = "Quack quack! Hello ducks!", balloon = "A balloon! Space: pop!",
  snow = "It is snowing!", petals = "The flowers are flying!", star = "A shooting star! Make a wish",
  fireworks = "Fireworks!",
}
local function nextSurprise() G.surpriseAt = G.frame + 25 * (35 + random(50)) end
local function startSurprise(kind)
  if not kind then
    local list = {"sneeze", "ducks", "ducks", "balloon", "balloon"}
    if G.dark then for _, k in ipairs {"star", "star", "fireworks"} do list[#list + 1] = k end end
    local month = select(5, sys.time())
    list[#list + 1] = month and (month == 12 or month <= 2) and "snow" or "petals"
    repeat kind = list[random(#list)] until kind ~= G.lastSurprise
  end
  if not WORDS[kind] then return end
  G.lastSurprise = kind
  local s = {kind = kind, t = 0, last = 100}
  if kind == "ducks" then
    s.v = random(2) == 1 and 1 or -1
    s.x, s.last = s.v > 0 and -20 or W + 20, 420
    beep(70, 60)
  elseif kind == "balloon" then
    s.x, s.y, s.last = random(2) == 1 and 56 or W - 56, 440, 480
    chime(76, 81)
  elseif kind == "snow" or kind == "petals" then
    s.last = 25 * 25
    chime(88, 84, 81, 79)
  elseif kind == "sneeze" then s.last = 40
  elseif kind == "fireworks" then s.last = 170 end
  if kind == "ducks" or kind == "balloon" then A.showAct(iso, "visit") end
  G.sur = s
  G.say, G.sayUntil = WORDS[kind], G.frame + min(s.last, 130)
end
local shooting
local function stepSurprise()
  local s = G.sur
  s.t = s.t + 1
  if s.kind == "ducks" then
    s.x = s.x + s.v
    if s.t % 60 < 1 or s.t % 60 == 5 then beep(66 + random(4), 50) end
  elseif s.kind == "balloon" then
    s.y = s.y - 1.05
    s.x = s.x + 0.5 * sin(s.t / 16)
  elseif s.kind == "sneeze" then
    if s.t == 18 then
      startHop(0, 12)
      hush(3500, 200)
      beep(80, 60)
      for _ = 1, 3 do bit(A.bubble[1], G.x + random(21) - 11, GROUND - HEAD / 2, 0, -0.6, 25, 3) end
    end
  elseif s.kind == "star" then
    if s.t % 30 == 5 and fx and fx.available and fx.available() then
      shooting = shooting or fx.emitter {count = 0, shape = "streak", size = 32, life = 1300,
                                         vx = {420, 480}, vy = {130, 170}, color = "#FFFFFF", color2 = "#8CA8FF"}
      if shooting then shooting:burst(1, random(200), 40 + random(160)) end
      chime(96, 93, 91, 88)
    end
  elseif s.kind == "fireworks" and s.t % 16 == 4 then
    confetti(40 + random(220), 50 + random(110))
    hush(900, 150)
    beep(84 + random(8), 60)
  end
  if s.t >= s.last or (s.kind == "ducks" or s.kind == "balloon") and A.showAct() ~= "visit" then
    G.sur = nil
    nextSurprise()
  end
end
local function popBalloon()
  confetti(G.sur.x, G.sur.y)
  hush(1500, 90)
  chime(79, 84, 88)
  give("fun", 0.4)
  startHop(0, 14)
  G.say, G.sayUntil = "Pop!", G.frame + 50
  G.sur = nil
  nextSurprise()
end

-- The mushroom game. Mochi thinks of a mushroom: which of the three is the
-- same? After a wrong one it is all green, until it gets the medicine of the
-- color of what it ate; a wrong medicine only tastes bad. Five to find.
local MUSHROOMS = 5
local TINTS = {C.red2, C.blue1, C.lilac1, C.glow1, C.leaf2}  -- dark, light next to it
local function shuffled(t)
  for i = #t, 2, -1 do
    local j = random(i)
    t[i], t[j] = t[j], t[i]
  end
  return t
end
local function others(n, except)  -- 1 to n, shuffled, without one of them
  local t = {}
  for i = 1, n do if i ~= except then t[#t + 1] = i end end
  return shuffled(t)
end
local function phase(name)
  local g = G.game
  g.phase, g.t = name, 0
end
-- Three things to choose from, good among them.
local function offer(name, good, a, b)
  local g = G.game
  g.items, g.good, g.gone, g.pick = shuffled {good, a, b}, good, {}, 2
  phase(name)
end
local function newMushrooms()
  local g = G.game
  local kind
  repeat kind = random(3) until kind ~= g.kind or random(4) == 1
  local tint = others(#TINTS, g.tint)[1]
  g.kind, g.tint = kind, tint
  local kinds, tints = others(3, kind), others(#TINTS, tint)
  local good = {kind = kind, tint = tint}
  g.wish = good
  -- First by color, then by shape, then by both.
  if g.n == 0 then
    offer("pick", good, {kind = kind, tint = tints[1]}, {kind = kind, tint = tints[2]})
  elseif g.n == 1 then
    offer("pick", good, {kind = kinds[1], tint = tint}, {kind = kinds[2], tint = tint})
  else
    offer("pick", good, {kind = kind, tint = tints[1]}, {kind = kinds[1], tint = tint})
  end
  beep(79)
end
local function choose(i)
  local g = G.game
  if g.t < 8 or g.gone[i] then return end
  if g.phase == "pick" or g.phase == "cure" then
    g.pick, g.taken = i, g.items[i]
    phase(g.phase == "pick" and "eat" or "drink")
    beep(74)
  end
end
local function stepForage()
  local g = G.game
  g.t = g.t + 1
  G.sick = g.ill and min(1, G.sick + 0.04) or max(0, G.sick - 0.04)
  local t, right = g.t, g.taken == g.good
  if g.phase == "eat" then
    if t == 14 or t == 26 then hush(1800, 50) beep(60 + random(4), 40) end
    if t == 38 then
      if right then
        g.n = g.n + 1
        give("food", 0.4)
        pet.round = min(art.ROUND, pet.round + 0.15)
        hearts(4)
        chime(72, 76, 79, g.n >= MUSHROOMS and 84 or nil)
        startHop(0, 14)
        phase("next")
      else
        g.ill, g.wish = true, g.taken
        if snd then synth.note(4, 150, 400) end
        local tints = others(#TINTS, g.taken.tint)
        offer("cure", {tint = g.taken.tint}, {tint = tints[1]}, {tint = tints[2]})
      end
    end
  elseif g.phase == "cure" then
    if t % 22 == 0 then bit(A.bubble[random(2)], G.x + random(61) - 31, GROUND - HEAD, 0, -0.6, 35, 2) end
  elseif g.phase == "drink" then
    if t == 10 or t == 18 then beep(55 + t, 60) end  -- glug
    if t == 28 then
      if right then
        g.ill, g.cured = false, true
        G.flash = 0.4
        hearts(5)
        confetti(G.x, GROUND - HEAD)
        chime(72, 79, 84, 88)
        startHop(0, 16)
        phase("next")
      else
        g.gone[g.pick] = true
        repeat g.pick = g.pick % 3 + 1 until not g.gone[g.pick]
        startHop(0, 5)
        beep(50, 160)
        phase("cure")
        g.yuck = true
      end
    end
  elseif g.phase == "next" and t > 45 then
    g.cured, g.yuck = nil, nil
    if g.n >= MUSHROOMS then
      confetti(G.x, GROUND - HEAD)
      G.sick = 0
      done("fun", 2)
      G.say, G.sayUntil = "Real mushrooms: ask a grown-up first!", G.frame + 150
    else newMushrooms() end
  end
  -- Left alone for a minute: a rest does it good too.
  if G.frame - G.touched > 25 * 60 then
    G.sick = 0
    enter("idle")
  end
end

local ACTIONS = {"eat", "play", "bath", "sleep", "cuddle", "dance", "hide", "dress", "paint", "rain", "forage"}
local function act(i)
  if G.state == "party" then blow() return end
  if G.state == "hide" then
    if i <= 3 then guess(i) end
    return
  end
  if G.state == "forage" then
    if i <= 3 then choose(i) end
    return
  end
  G.sel = i
  local a = ACTIONS[i]
  if G.state == "sleep" then
    if G.t > 20 then
      enter("idle")
      chime(72, 76, 79)
    end
    return
  end
  if G.state == "play" then G.pressed = G.frame return end
  if G.state == "bath" and a == "bath" then
    for _ = 1, 3 do
      bit(A.bubble[random(2)], G.x + random(71) - 36, GROUND - 26, 0, -0.6 - random(8) / 10, 60, 2)
    end
    hush(4000 + random(3000), 50)
    return
  end
  if G.state == "dance" and a == "dance" then
    startHop(0, 20)
    bit(A.note, G.x + random(81) - 41, GROUND - HEAD, 0, -0.9, 40, 2)
    confetti(G.x, GROUND - HEAD)
    return
  end
  if G.state ~= "idle" then return end
  if a == "dress" then
    -- The next hat, then none.
    if pet.gifts == 0 then
      G.say, G.sayUntil = "A present will come soon!", G.frame + 75
      beep(67)
      return
    end
    pet.hat = (pet.hat + 1) % (pet.gifts + 1)
    startHop(0, 10)
    chime(74, 81)
    G.say, G.sayUntil = pet.hat > 0 and "Oh, " .. things.HATS[pet.hat][1] .. "!" or "No hat", G.frame + 75
    G.idleSince = G.frame
    return
  elseif a == "paint" then
    pet.fur = pet.fur % #look.FURS + 1
    G.flash = 0.35
    startHop(0, 10)
    confetti(G.x, GROUND - 40)
    chime(72 + pet.fur, 79 + pet.fur)
    G.say, G.sayUntil = "A new color!", G.frame + 75
    G.idleSince = G.frame
    return
  end
  G.hop = nil
  enter(a)
  if a == "eat" or a == "bath" or a == "play" or a == "rain" or a == "forage" then A.showAct(iso, a) end
  if a == "eat" then
    G.food = G.food % #A.food + 1
    beep(76)
  elseif a == "play" then
    G.ball = {x = G.x - 90, y = GROUND - max(150, HEAD + 60), vy = 0, hits = 0, misses = 0, first = true}
    G.pressed = -100
    chime(67, 72)
  elseif a == "bath" then
    hush(900, 250)
  elseif a == "sleep" then
    chime(79, 76, 72, 67)
  elseif a == "cuddle" then
    hearts(4)
    chime(76, 79, 84)
    startHop(0, 6)
  elseif a == "dance" then
    danceTune()
  elseif a == "hide" then
    G.hide = {pick = 2, n = 0}
    hideAway()
    chime(84, 79, 76)
  elseif a == "forage" then
    G.game, G.lookX = {n = 0}, 0
    chime(72, 76, 79)
    newMushrooms()
  elseif a == "rain" then
    G.rainbow = 0
    hush(5000, 400)
  end
end

local function done(need, v)
  if give(need, v) then chime(79, 84) end
  hearts(3)
  save()
  enter("idle")
end

-- ---------------------------------------------------------------- step

local BALL_G = 0.42

local function step()
  G.frame, G.t = G.frame + 1, G.t + 1
  local t = G.t
  for i = #bits, 1, -1 do
    local b = bits[i]
    b.t, b.n = b.t + 1, b.n - 1
    b.x, b.y = b.x + b.vx, b.y + b.vy
    if b.n <= 0 then table.remove(bits, i) end
  end
  G.flash = max(0, G.flash - 0.06)
  if G.rainbow > 0 then G.rainbow = G.rainbow - 1 end
  if G.sur then stepSurprise() end
  local want = G.state == "sleep" and 1 or 0
  if G.sleep < want then G.sleep = min(1, G.sleep + 0.025)
  elseif G.sleep > want then G.sleep = max(0, G.sleep - 0.04) end

  if G.state == "egg" then
    if G.warmth > 0 and G.wiggle and G.wiggle > 0 then G.wiggle = G.wiggle - 1 end
    return
  end
  if G.state == "name" then return end

  HEAD = A.body[1].h
  if G.frame % 25 == 0 then
    pet.round = max(0, pet.round - SLIM / 3600)
    for n, v in pairs(FADE) do
      if not (n == "energy" and G.state == "sleep") then take(n, v / 3600) end
    end
  end
  if G.hop then
    local h = G.hop
    h.t = h.t + 1
    if h.t > 3 and h.t <= 13 then G.x = G.x + h.dx / 10 end
    -- A giant makes the ground tremble, a little.
    if h.t == 14 and G.round >= 6 then
      if fx and fx.shake then pcall(fx.shake, G.round >= 8 and 3 or 2, 180) end
      if snd then synth.note(3, hz(36), 90) end
    end
    if h.t >= 17 then G.hop = nil end
  end
  local room = max(0, 34 - max(0, A.body[1].w - 49) * 0.6)
  G.x = max(HOME_X - room, min(HOME_X + room, G.x))
  G.blink = G.blink - 1
  if G.blink < -3 then G.blink = 40 + random(90) end

  if G.state == "idle" then
    if t % 45 == 0 and not G.hop then
      local r = random(10)
      if r <= 3 then
        G.lookX = random(5) - 3
      elseif r <= 6 and pet.energy > 1 then
        -- A hop, rather toward the middle.
        local dx = (8 + random(14)) * (random(100) <= 50 + (HOME_X - G.x) and 1 or -1)
        G.dir = dx > 0 and 1 or -1
        G.lookX = G.dir * 2
        startHop(dx)
        hush(1200, 30)
      elseif r == 7 and pet.fun > 2 then
        bit(A.note, G.x + 28, GROUND - HEAD, 0.3, -0.6, 45, 2)
      end
    end
    -- Late, left alone or worn out: Mochi goes to bed by itself.
    if G.frame - G.idleSince > 25 * 90 and (G.night or pet.energy < 1) then enter("sleep") end
    if t > 40 and pet.stage < 3 and pet.care >= GROW[pet.stage] then
      enter("grow")
    elseif t > 40 and pet.gifts < #things.HATS and pet.care >= pet.gifts * GIFT + 1 then
      enter("gift")
      A.showAct(iso, "gift")
      G.hop = nil
      chime(84, 81, 77, 74)
    end
    if t > 40 and G.state == "idle" then
      local years = age()
      if party or years and years > pet.party then
        party = nil
        startParty(years or 1)
      elseif not G.sur and G.rainbow == 0 and (surprise or G.frame >= G.surpriseAt) then
        startSurprise(surprise)
        surprise = nil
      end
    end
    -- Left alone, the first page comes back: it tells what Mochi needs.
    if G.sel > 5 and G.frame - G.touched > 25 * 25 then G.sel = 1 end
    -- Rounder, or slimmer: with some slack, so as not to waver.
    if pet.round >= G.round + 1 or pet.round < G.round - 0.3 then
      G.round = floor(pet.round)
      A.shape(iso, G.round)
      startHop(0, 8)
      hush(700, 120)
    end
    if garden ~= pet.care // GARDEN then
      garden = pet.care // GARDEN
      buildMap()
    end
  elseif G.state == "eat" then
    if t == 22 or t == 44 or t == 66 then
      hush(1800, 50)
      beep(60 + random(4), 40)
    end
    if t == 80 then
      take("clean", 0.25)
      pet.round = min(art.ROUND, pet.round + MEAL)
      done("food", 1.4)
    end
  elseif G.state == "play" then
    local b = G.ball
    -- Gently brought over Mochi's head.
    b.x = b.x + (G.x - b.x) * 0.08
    b.vy = b.vy + BALL_G
    b.y = b.y + b.vy
    local top = GROUND - HEAD - 16
    if b.vy > 0 and b.y >= top - 14 and not G.hop then startHop(0, 10) end
    if b.y >= top and b.vy > 0 then
      b.y = top
      local good = G.frame - G.pressed < 12
      if good then
        b.hits, b.misses = b.hits + 1, 0
        hearts(1)
        beep(67 + ({0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 24})[min(12, b.hits)], 120)
      else
        b.misses = b.misses + 1
        beep(62, 60)
      end
      b.vy = good and -9.6 or -7.4
      if b.hits >= 10 or b.misses >= 4 then
        take("energy", 0.5) take("food", 0.3) take("clean", 0.4)
        if b.hits >= 10 then hearts(8) chime(72, 76, 79, 84, 88) end
        pet.round = max(0, pet.round - max(0.4 + b.hits * 0.08, pet.round * 0.15))
        done("fun", 1 + b.hits * 0.3)
      end
    end
  elseif G.state == "bath" then
    if t % 7 == 0 then
      bit(A.bubble[random(2)], G.x + random(71) - 36, GROUND - 26, 0, -0.5 - random(8) / 10, 60, 2)
    end
    if t % 30 == 0 then hush(3000 + random(3000), 60) end
    if t == 160 then done("clean", 4) end
  elseif G.state == "sleep" then
    if t % 40 == 20 then
      bit(A.zed, G.x + 26, GROUND - HEAD + 4, 0.35, -0.55, 60, 2)
    end
    if t % 25 == 0 then pet.energy = min(4, pet.energy + 0.2) end
    if t == 25 * 8 then
      pet.care = pet.care + 1
      save()
    end
    -- By day, a nap; at night, until someone comes.
    if pet.energy >= 4 and not G.night and t > 25 * 12 then
      enter("idle")
      chime(72, 76, 79)
    end
  elseif G.state == "cuddle" then
    if t % 14 == 0 then hearts(1) end
    if t % 10 == 0 and snd then synth.note(4, 180, 120) end  -- purring
    if t == 60 then done("love", 1.2) end
  elseif G.state == "party" then
    if t % 60 == 0 and not G.blown then confetti(G.x + random(121) - 61, GROUND - HEAD) end
    -- Nobody blows? Mochi does, after its song.
    if t > 420 and t % 30 == 0 then blow() end
    if G.blown then
      G.blown = G.blown + 1
      if G.blown % 18 == 1 then confetti(30 + random(240), 60 + random(120)) end
      if G.blown == 40 then startHop(0, 16) end
      if G.blown > 100 then
        enter("idle")
      end
    end
  elseif G.state == "gift" then
    if t == 24 or t == 34 then hush(500, 60) end
    if t > 40 and t < 66 and t % 8 == 0 then beep(60 + t // 8, 40) end
    if t == 68 then
      pet.gifts = pet.gifts + 1
      pet.hat = pet.gifts
      confetti(G.x + 58, GROUND - 24)
      chime(72, 76, 79, 84, 88)
      startHop(0, 20)
      hearts(5)
      save()
    end
    if t == 130 then enter("idle") end
  elseif G.state == "dance" then
    -- Hops from side to side, on the beat.
    if not G.hop then
      local side = t // 19 % 2 == 0 and 1 or -1
      G.dir, G.lookX = side, 3 * side
      startHop(18 * side, 12)
    end
    if t % 12 == 0 then bit(A.note, G.x + random(101) - 51, GROUND - HEAD + 10, 0, -0.8, 40, 2) end
    if t % 50 == 25 then confetti(G.x, GROUND - HEAD) end
    if t >= DANCE_FRAMES then
      G.lookX = 0
      pet.round = max(0, pet.round - 0.2)
      take("energy", 0.2)
      done("fun", 1.5)
    end
  elseif G.state == "hide" then
    local h = G.hide
    h.t = h.t + 1
    if h.found then
      h.found = h.found + 1
      if h.found > 34 then
        if h.n >= 3 then
          G.x = HOME_X
          startHop(0, 24)
          confetti(G.x, GROUND - HEAD)
          done("fun", 2)
        else hideAway() end
      end
    elseif h.t % 55 == 15 then hush(2600, 40) beep(86, 40) end
  elseif G.state == "forage" then stepForage()
  elseif G.state == "rain" then
    if t % 9 == 0 and t < 130 then hush(4000 + random(3000), 40) end
    if t == 140 then
      G.rainbow = 25 * 25
      chime(72, 74, 76, 79, 81, 84)
      done("love", 0.5)
    end
  elseif G.state == "grow" then
    if t == 1 then chime(60, 64, 67, 72, 76, 79, 84) end
    G.flash = min(1, t / 25)
    if t == 28 then G.rebuild = pet.stage + 1 end
    if t > 30 then
      G.flash = 1
      hearts(12)
      startHop(0, 24)
      save()
      enter("idle")
    end
  end
end

-- ---------------------------------------------------------------- drawing

local function drawMochi()
  local x, y, st, t = G.x, GROUND, G.state, G.t
  local asleep = st == "sleep"
  local game = st == "forage" and G.game
  if game and game.ill then x = x + 2 * sin(G.frame / 6) end  -- its head is spinning
  -- The body's shape: it breathes; a hop squashes, stretches, lands.
  local shape, up = 1, 0
  if G.hop then
    local h = G.hop
    if h.t <= 3 or h.t >= 14 then shape = 2
    else
      up = floor(h.h * sin(pi * (h.t - 3) / 11) + 0.5)
      shape = h.t < 11 and 3 or 1
    end
  elseif G.frame % (asleep and 70 or 44) < (asleep and 35 or 18) then
    shape = 2
  end
  if st == "bath" then y = y - 8 end
  local B = A.body[shape]
  local shade = A.shadow[up > 6 and 2 or 1]
  put(shade, x, GROUND + 1)
  put(shade, x, GROUND + 1, true)
  y = y - up
  local big = B.fills ~= nil
  local top = y - B.h + (big and shape == 2 and 1 or 0)
  local droop = asleep and 3 or 0
  local swing = G.hop and (shape == 3 and 3 or -1) or 0
  -- Behind: the ears; then the body, the feet, the paws.
  -- On a giant they stay on the top of the head, where the curve is.
  local k = big and 0.36 + 8 / B.w or 0.62
  local ex = B.w * k
  local ey = top + 4 + B.h / 2 * (1 - (1 - k ^ 2.35) ^ (1 / 2.35)) + droop + swing
  put(A.ear, x - ex, ey)
  put(A.ear, x + ex, ey, true)
  if big then
    for _, f in ipairs(B.fills) do put(f[1], x, y - f[2]) end
  end
  for _, id in ipairs(B.edges and big and B.edges or {B.id}) do
    put(id, x, y)
    put(id, x, y, true)
  end
  if st ~= "bath" then
    local fx = B.w * (big and 0.3 or 0.46)
    put(A.foot, x - fx, y + 3)
    put(A.foot, x + fx, y + 3, true)
  end
  local lx = asleep and 0 or G.lookX
  local fy = floor(top + B.h * 0.44)            -- the eyes' height
  local sep = floor(min(B.w * 0.40, 15 + B.w * 0.13) + 0.5)
  local eyes = "open"
  if asleep or G.blink <= 0 then eyes = "blink" end
  if st == "cuddle" or st == "bath" or st == "dance" or st == "gift" and t > 66 or st == "rain" or st == "party" or (st == "idle" and t < 40 and G.frame > 60 and not G.fresh)
     or (st == "play" and up > 2) then eyes = "happy" end
  if game and game.phase == "next" then eyes = "happy" end
  local mouth = "smile"
  if game and (game.phase == "eat" or game.phase == "drink") then
    mouth = game.t < 10 and "oh" or game.t % 8 < 4 and "open" or "small"
  elseif game and game.ill then mouth = "oh"
  elseif asleep then mouth = "small"
  elseif st == "eat" then mouth = t < 14 and "oh" or t % 8 < 4 and "open" or "small"
  elseif st == "gift" and t < 66 then mouth = "oh"
  elseif st == "play" or st == "cuddle" or st == "dance" then mouth = "open"
  elseif eyes == "happy" then mouth = "open" end
  local eye = game and game.ill and A.dizzy or A.eyes[eyes]
  put(eye, x - sep + lx, fy)
  put(eye, x + sep + lx, fy, eye == A.dizzy)
  put(A.cheek, x - sep - 5 + lx, fy + 9)
  put(A.cheek, x + sep + 5 + lx, fy + 9, true)
  put(A.mouth[mouth], x + lx, fy + 6)
  local worn = st == "party" and 2 or pet.hat  -- a party hat for everyone
  local hat = things.HATS[worn]
  local where = hat and hat[2]
  if where ~= "top" then put(A.sprout, x, top + 1) end
  if hat then
    A.showHat(iso, worn)
    local id = A.hat[worn][1]
    if where == "top" then put(id, x, top + 5)
    elseif where == "ear" then put(id, x + ex - 2, ey - 6)
    else
      put(id, x - sep + lx, fy)
      put(id, x + sep + lx, fy)
    end
  end
  -- Paws: down, raised to play and to eat.
  local py = y - B.h * 0.29
  if st == "play" and up > 2 then py = py - 12 end
  if st == "gift" and t > 66 then py = py - 12 end
  local pl, pr = py, py
  if st == "dance" then
    if t // 19 % 2 == 0 then pr = pr - 16 else pl = pl - 16 end
  end
  local reach = 0.84
  if game and (game.phase == "eat" or game.phase == "drink") then
    -- What was chosen comes up from its button, and goes.
    pl, pr = min(pl, fy + 18), min(pr, fy + 18)
    reach = 17 / B.w
    local k, it = min(1, game.t / 9), game.taken
    local gone = game.phase == "eat" and 32 or 24
    if game.t < gone then
      local x0, y0 = CHOICE[game.pick], BUTTON_Y + 41
      put(it.kind and A.mushroom[it.kind] or A.bottle, x0 + (x - x0) * k,
          y0 + (fy + 40 - y0) * k - (k == 1 and game.t % 8 < 4 and 2 or 0), false, k < 1 and PANEL or NEAR,
          nil, TINTS[it.tint])
    end
  elseif st == "eat" then
    pl, pr = min(pl, fy + 14), min(pr, fy + 14)
    reach = 13 / B.w  -- held in both paws
    local bite = t < 22 and 1 or t < 44 and 2 or t < 66 and 3
    if bite then
      local fall = t < 10 and (10 - t) ^ 2 * 1.2 or 0
      put(A.food[G.food][bite], x + lx, fy + 28 - fall - (t > 10 and t % 8 < 4 and 2 or 0))
    end
  elseif st == "bath" then
    if where ~= "top" then put(A.foam, x - 4, top + 6) end
    put(A.tub, x, GROUND + 6)
    put(A.tub, x, GROUND + 6, true)
    put(A.foam, x - 30, GROUND - 22) put(A.foam, x + 26, GROUND - 21, true)
  elseif st == "play" then
    put(A.ball, G.ball.x, G.ball.y)
  end
  if st ~= "bath" then
    put(A.paw, x - B.w * reach, pl)
    put(A.paw, x + B.w * reach, pr, true)
  end
  if st == "gift" and t < 68 then
    -- The present comes down, bounces, then wants to open.
    local gx, gy = G.x + 58, GROUND + 4
    if t < 24 then gy = gy - (24 - t) ^ 2 * 0.55
    elseif t < 34 then gy = gy - 10 * sin(pi * (t - 24) / 10)
    elseif t > 40 then gx = gx + (t % 4 < 2 and -1 or 1) end
    put(A.box, gx, gy)
    put(A.lid, gx, gy - 18 - (t > 40 and t % 8 < 4 and 2 or 0))
  elseif st == "gift" then
    put(A.box, G.x + 58, GROUND + 4)
    local d = t - 68
    if d < 40 then put(A.lid, G.x + 58 + d * 1.6, GROUND - 14 - d * 5 + d * d * 0.16) end
  end
  if st == "party" then
    local cy = GROUND + 18
    put(A.cake, x, cy)
    for i = 1, G.candles.all do
      local lit = i <= G.candles.lit
      put(lit and A.candle or A.blown, x + (i - (G.candles.all + 1) / 2) * 4.4,
          cy - 28 + (lit and (G.frame // 4 + i) % 3 == 0 and -1 or 0))
    end
  end
  if game and game.phase ~= "next" and game.phase ~= "eat" then
    -- The mushroom it wants, or the one that made it sick.
    local w, up = game.wish, sin(G.frame / 12) * 1.5
    put(A.bubble[1], x + 34, top - 2)
    put(A.bubble[2], x + 43, top - 13)
    put(A.cloud, x + 62, top - 36 + up)
    put(A.mushroom[w.kind], x + 62, top - 24 + up, false, NEAR, nil, TINTS[w.tint])
  end
  -- What Mochi would like, in a thought.
  if st == "idle" and G.sel <= 5 and t > 60 and not G.hop and not G.sur then
    local low, least = nil, 2
    for i, n in ipairs(NEEDS) do
      if pet[n] < least then low, least = i, pet[n] end
    end
    if low and G.frame % 200 < 130 then
      put(A.bubble[1], x + 34, top - 2)
      put(A.bubble[2], x + 43, top - 13)
      put(A.cloud, x + 62, top - 34 + sin(G.frame / 12) * 1.5)
      put(A.icon[1][low], x + 62, top - 35 + sin(G.frame / 12) * 1.5)
    end
  end
end

local clouds = {{x = 40, y = 52, v = 0.12}, {x = 170, y = 92, v = 0.08}, {x = 260, y = 34, v = 0.16}}
local flutter = {x = 80, y = 300}

local function scene(hour)
  np = 0
  if panel() ~= G.panel then buildMap() end
  -- The sun and the moon cross the sky; bedtime swaps them.
  local function arc(s, from, len, shift)
    local p = ((hour - from) % 24) / len
    if p < 1 or shift < 0 then
      p = min(p, 1)
      local y = 150 - 105 * sin(pi * p) + max(0, shift) * 260
      if y < 262 then put(s, 24 + 252 * p, y, false, FAR) end
    end
  end
  if G.sleep < 1 then arc(A.sun, 6.5, 13.5, G.sleep) end
  local isNight = hour < 6.5 or hour >= 20
  if isNight then arc(A.moon, 20, 10.5, 0)
  elseif G.sleep > 0 then put(A.moon, 214, 60 + (1 - G.sleep) * 160, false, FAR) end
  if G.rainbow > 0 and A.showAct() == "rain" then
    -- It rises from behind the hills, and goes back down.
    local y = 247 + 1.8 * max(0, 60 - G.rainbow, G.rainbow - (25 * 25 - 60))
    put(A.rainbow, HOME_X, y, false, FAR)
    put(A.rainbow, HOME_X, y, true, FAR)
  end
  local function ears()
    local h = G.hide
    local s, up = SPOTS[h.spot], 0
    if h.found then up = min(1, h.found / 5)
    else
      -- A look now and then, longer than a blink.
      local k = h.t % 55
      if k >= 12 and k < 40 then up = min(1, (k - 12) / 6, (40 - k) / 6) * 0.8 end
    end
    if up > 0 then
      local y = s.y + 8 + (1 - up) * s.drop
      -- Behind the hill, or in front of the hills but behind the rest.
      local depth = h.spot == 2 and FAR or FAR + 3
      put(A.ear, s.x - 13, y, false, depth)
      put(A.ear, s.x + 13, y, true, depth)
    end
  end
  for _, c in ipairs(clouds) do
    c.x = c.x + c.v
    if c.x > W + 40 then c.x = -40 end
    put(A.cloud, c.x, c.y, false, FAR)
  end
  if G.state == "hide" then ears() end
  put(A.mark, A.signX, A.signY - 7, false, NEAR, pet.name ~= "" and pet.name or nil)
  if pet.name ~= "" then put(A.mark, A.signX, A.signY + 9, false, NEAR, ageText()) end
  local sur = G.sur
  if sur and A.showAct() == "visit" then
    if sur.kind == "balloon" then put(A.balloon, sur.x, sur.y)
    elseif sur.kind == "ducks" then
      local back = sur.v < 0
      local f = G.frame // 5
      put(A.duck[f % 2 + 1], sur.x, 410, back)
      for i = 1, 3 do
        put(A.duckling, sur.x - (12 + 13 * i) * (back and -1 or 1), 410 - (f + i) % 2, back)
      end
    end
  end
  if pet.stage == 0 then
    local w = (G.wiggle or 0) > 0 and sin(G.wiggle * 1.3) * min(4, G.wiggle / 3) or 0
    put(A.egg[G.warmth >= 4 and 2 or 1], HOME_X + w, GROUND - (G.frame % 50 < 25 and 0 or 1))
  else
    if not G.dark and G.state ~= "party" and G.round <= art.PLUMP then
      local f = G.frame
      local s = 1 + G.sleep
      flutter.x = 150 + 118 * sin(f / 170) + 14 * sin(f / 23)
      flutter.y = 296 + 30 * sin(f / 97) + 8 * sin(f / 11) - 20 * s
      put(A.butterfly[f // 4 % 2 + 1], flutter.x, flutter.y)
    end
    if G.state ~= "hide" then drawMochi()
    else
      -- A heart over the place picked.
      local s = SPOTS[G.hide.pick]
      put(A.heart, s.x, s.y - 34 + 3 * sin(G.frame / 5))
    end
  end
  if G.panel == CHOICE then
    local g = G.game
    local choosing = g.phase == "pick" or g.phase == "cure"
    for i, x in ipairs(CHOICE) do
      if choosing and g.pick == i then
        put(A.ring, x, BUTTON_Y, false, PANEL)
        put(A.ring, x, BUTTON_Y, true, PANEL)
      end
      local it = g.items[i]
      if not g.gone[i] and (choosing or g.pick ~= i) then
        put(it.kind and A.mushroom[it.kind] or A.bottle, x,
            BUTTON_Y + 41 - (choosing and g.pick == i and G.frame % 30 < 15 and 1 or 0), false, PANEL,
            nil, TINTS[it.tint])
      end
    end
  elseif G.panel ~= NONE then
    local page = (G.sel - 1) // 5
    A.showIcons(iso, page + 1)
    -- The arrows to the other pages.
    local ax = 1.5 * sin(G.frame / 8)
    if page < 2 then put(A.arrow, 288 + ax, BUTTON_Y - 11) end
    if page > 0 then put(A.arrow, 12 - ax, BUTTON_Y - 11, true) end
    for i, x in ipairs(G.panel) do
      local n = i + 5 * page
      if G.sel == n then
        put(A.ring, x, BUTTON_Y, false, PANEL)
        put(A.ring, x, BUTTON_Y, true, PANEL)
      end
      put(A.icon[page + 1][i], x, BUTTON_Y + (page == 0 and 15 or page == 1 and 20 or 23) - (G.sel == n and G.frame % 30 < 15 and 1 or 0), false, PANEL)
      if page == 0 then put(A.pips[max(0, min(4, floor(pet[NEEDS[i]] + 0.5)))], x, BUTTON_Y + 33, false, PANEL) end
    end
  end
  for _, b in ipairs(bits) do put(b.s, b.x + b.sw * sin(b.t / 7), b.y) end
  G.crowd = max(G.crowd or 0, np)
  for i = #people, np + 1, -1 do people[i] = nil end
end

local HELP = {"Feed", "Play ball", "Bath time", "Good night", "Cuddle",
              "Dance", "Hide and seek", "Dress up", "Paint", "Rain", "Mushrooms"}
local function status()
  if G.state == "egg" then
    return ({[0] = "An egg! Press Space to keep it warm", "It moved...", "Something is in there",
             "Tap, tap, tap...", "It is hatching!"})[G.warmth] or ""
  elseif G.state == "name" then
    return "What is its name? " .. pet.name .. (G.frame % 24 < 12 and "_" or " ") .. "  (Enter)"
  end
  local n = pet.name
  if G.state == "play" then return "Space when the ball comes down!   " .. G.ball.hits .. "/10"
  elseif G.state == "sleep" then return "Shhh... " .. n .. " is asleep"
  elseif G.state == "eat" then
    return pet.round >= art.ROUND and "Yum yum! " .. n .. " is a giant!"
      or pet.round >= art.PLUMP and "Yum yum! " .. n .. " is round as a balloon!" or "Yum yum!"
  elseif G.state == "bath" then return "Splish splash! Space: more bubbles"
  elseif G.state == "cuddle" then return n .. " loves you"
  elseif G.state == "dance" then return "La la la! Space: jump!"
  elseif G.state == "hide" then
    if G.hide.found then return "Found! " .. G.hide.n .. "/3" end
    return "Where is " .. n .. "?   < > then Space"
  elseif G.state == "forage" then
    local g = G.game
    if g.phase == "pick" then return "Find the same one!  < > Space   " .. g.n .. "/" .. MUSHROOMS
    elseif g.phase == "eat" then return "Munch, munch..."
    elseif g.phase == "drink" then return "Glug, glug..."
    elseif g.phase == "cure" then
      return g.yuck and "Yuck! Try another medicine" or "Sick! Medicine of the same color?"
    end
    return g.cured and "All better!" or "Yummy!   " .. g.n .. "/" .. MUSHROOMS
  elseif G.state == "party" then
    if G.blown then return "Hurray! " .. n .. " is " .. count(G.years, "year") .. " old!" end
    return G.t < 90 and "Happy birthday " .. n .. "!" or "Blow the candles! Space"
  elseif G.state == "gift" then
    return G.t < 68 and "A present!" or "Oh, " .. things.HATS[pet.hat][1] .. "!"
  elseif G.state == "rain" then return "Plip plop! The flowers are happy"
  elseif G.say and G.frame < G.sayUntil then return G.say
  elseif G.state == "grow" then return "Oh! " .. n .. " is growing!" end
  return string.format("%s < > Space", (HELP[G.sel] .. "                    "):sub(1, 14))
end

-- ---------------------------------------------------------------- lights

local lights, sent, wasDark = {}, nil, nil
local function light(hour)
  local twinkle = floor((sin(G.frame / 20) + 1) * 4) / 8
  local id = string.format("%.2f %.2f %.1f %.2f %d %.2f", hour, G.sleep, twinkle, G.flash, pet.fur, G.sick)
  if id ~= sent then
    sent = id
    local day, night
    day, night, G.dark = look.colors(art, pet.fur, hour, G.sleep, twinkle, G.flash, G.sick)
    iso.load(G.dark and day or night, 0)
    iso.load(night, info.dark)
  end
  lights = {}
  if not G.dark then return end
  local function lamp(x, y, r) lights[#lights + 1] = {x = floor(x) + CAMX, y = floor(y) + CAMY, r = floor(r)} end
  lamp(A.lanternX, A.lanternY - 32, 58 + 2 * sin(G.frame / 9))
  lamp(A.houseX + 19, A.houseY - 20, 26)
  if G.state ~= "hide" then lamp(G.x, GROUND - max(30, HEAD / 2), max(68, A.body and A.body[1].w and A.body[1].w * 1.65 or 0) - 6 * G.sleep) end
  for _, x in ipairs(panel()) do lamp(x, BUTTON_Y + 23, 23) end
end

-- Petals by day, fireflies at night: the card moves them on its own.
local air, airKind
local function drift()
  if not (fx and fx.available and fx.available()) then return end
  local sur = G.sur and (G.sur.kind == "snow" or G.sur.kind == "petals") and G.sur.kind
  local kind = G.state == "rain" and G.t < 130 and "rain" or sur or G.dark and "night" or "day"
  if air and airKind == kind then return end
  airKind = kind
  if air then air:remove() end
  if kind == "rain" then
    air = fx.emitter {count = 110, shape = "streak", size = 14, x = 0, y = 0, w = 600, h = 40,
                      vx = {-30, -20}, vy = {620, 860}, prefill = true, color = "#DDF2FF", color2 = "#7AB8EC"}
  elseif kind == "snow" then
    air = fx.emitter {count = 120, shape = "block", size = 5, x = 0, y = 0, w = 600, h = 20,
                      vx = {-12, 22}, vy = {60, 130}, wobble = 16, wobble_ms = 2400,
                      color = "#FFFFFF", color2 = "#DCECFF"}
  elseif kind == "petals" then
    air = fx.emitter {count = 90, shape = "block", size = 6, x = 0, y = 0, w = 600, h = 20,
                      vx = {10, 60}, vy = {60, 120}, wobble = 26, wobble_ms = 2600,
                      color = "#FF9FBC", color2 = "#FFE08C", twinkle = 1800}
  elseif kind == "night" then
    air = fx.emitter {count = 14, shape = "block", size = 4, x = 0, y = 480, w = 600, h = 340,
                      vx = {-14, 14}, vy = {-12, 6}, wobble = 14, wobble_ms = 2600, life = 5000,
                      color = "#FFF6A0", color2 = "#5C7A50", twinkle = 1500}
  else
    air = fx.emitter {count = 9, shape = "block", size = 5, x = 0, y = 0, w = 600, h = 200,
                      vx = {8, 30}, vy = {26, 48}, wobble = 22, wobble_ms = 3200, life = 18000,
                      color = "#FFC4D4", color2 = "#FFE4EC", twinkle = 2400}
  end
end

-- ---------------------------------------------------------------- lamp

-- The console's RGB LED follows Mochi: it breathes in the color of its fur,
-- beats like a heart during a cuddle, goes through the rainbow to dance. In
-- hide and seek it is a secret hint: warm over the right place, else cold.
local led = termina.led
local ledBefore = led and {led.get()}
local ledNow, ledSent = {0, 0, 0}, nil

local function hue(h)  -- 0 to 1
  local function part(o)
    local v = math.abs((h + o) % 1 * 6 - 3) - 1
    return 255 * max(0, min(1, v))
  end
  return {part(0), part(2 / 3), part(1 / 3)}
end

local LED = {
  eat = {90, 255, 40}, play = {255, 170, 0}, bath = {0, 190, 255}, sleep = {30, 30, 255},
  cuddle = {255, 30, 70}, egg = {255, 110, 20}, name = {255, 170, 60}, grow = {255, 240, 200},
}
local function glow()
  if not led or G.frame % 2 == 1 then return end
  local st, t = G.state, G.t
  local c, k = LED[st], 0.3 + 0.15 * sin(G.frame / 14)
  if st == "dance" or st == "party" and G.blown or G.sur and st == "idle" or G.rainbow > 0 and st == "idle" or st == "gift" and t >= 68
     or st == "hide" and G.hide.found then
    c, k = hue(G.frame / (st == "idle" and 150 or 45)), 0.45
  elseif st == "forage" then
    if G.game.ill then c, k = {40, 255, 0}, 0.2 + 0.15 * sin(G.frame / 6)
    elseif G.game.phase == "next" then c, k = {255, 170, 40}, 0.5
    else c = {255, 90, 20} end
  elseif st == "gift" then c, k = {255, 190, 40}, t % 10 < 5 and 0.45 or 0.1
  elseif st == "party" then c, k = {255, 120, 10}, 0.3 + random(20) / 100  -- candlelight
  elseif st == "rain" then c, k = {20, 90, 255}, 0.15 + random(25) / 100
  elseif st == "hide" then
    c = G.hide.pick == G.hide.spot and {255, 90, 0} or {0, 60, 255}
  elseif st == "sleep" then k = 0.09 + 0.06 * sin(G.frame / 28)
  elseif st == "cuddle" or st == "egg" then
    -- Two beats, then a rest; the egg's grow stronger.
    local b = G.frame % 28
    k = (b < 4 or b >= 8 and b < 12) and 0.55 or 0.12
    if st == "egg" then k = k * (0.4 + 0.12 * G.warmth) end
  elseif not c then
    -- The fur's color, without its white: a LED mixes light, not paint.
    local f = look.FURS[pet.fur][1]
    local x, y, z = f >> 16, f >> 8 & 255, f & 255
    local low = min(x, y, z) * 0.85
    local top = max(x, y, z) - low
    c = {(x - low) * 255 / top, (y - low) * 255 / top, (z - low) * 255 / top}
    if G.night then k = k * 0.4 end
  end
  for i = 1, 3 do ledNow[i] = ledNow[i] + (c[i] * k - ledNow[i]) * 0.45 end
  local v = floor(ledNow[1]) << 16 | floor(ledNow[2]) << 8 | floor(ledNow[3])
  if v ~= ledSent then
    ledSent = v
    led.set(v)
  end
end

-- ---------------------------------------------------------------- input

-- Letters with accents, as the card's font (CP437) has them.
local CP437 = {["é"] = 0x82, ["è"] = 0x8A, ["ê"] = 0x88, ["ë"] = 0x89, ["à"] = 0x85, ["â"] = 0x83,
               ["ä"] = 0x84, ["ç"] = 0x87, ["î"] = 0x8C, ["ï"] = 0x8B, ["ô"] = 0x93, ["ö"] = 0x94,
               ["ù"] = 0x97, ["û"] = 0x96, ["ü"] = 0x81, ["É"] = 0x90, ["ñ"] = 0xA4}

local function typeName(e)
  if e.type == "key" and e.key == "enter" or e.type == "char" and (e.ch == "\n" or e.ch == "\r") then
    if pet.name == "" then pet.name = "Mochi" end
    pet.birth = sys.epoch() or 0
    save()
    enter("idle")
    startHop(0, 18)
    hearts(6)
    chime(72, 76, 79, 84)
  elseif e.type == "key" and e.key == "backspace" or e.type == "char" and e.ch == "\b" then
    pet.name = pet.name:sub(1, -2)
  elseif e.type == "char" and #pet.name < 8 then
    local c = CP437[e.ch] and string.char(CP437[e.ch]) or e.ch:match("^[%w%-']$")
    if c then
      pet.name = pet.name .. c
      beep(72 + #pet.name, 40)
    end
  end
end

local function warm()
  if (G.wiggle or 0) > 6 then return end
  G.warmth, G.wiggle = G.warmth + 1, 24
  beep(60 + G.warmth * 3, 100)
  bit(A.heart, HOME_X + random(41) - 21, GROUND - 60, 0, -0.9, 35, 1)
  if G.warmth >= 5 then
    G.flash = 1
    G.rebuild = 1
    chime(60, 67, 72, 76, 79, 84)
  end
end

local function press()
  if G.state == "egg" then warm()
  elseif G.state == "hide" then guess(G.hide.pick)
  elseif G.state == "forage" then choose(G.game.pick)
  elseif G.state == "idle" and G.sur and G.sur.kind == "balloon" then popBalloon()
  else act(G.sel) end
end

-- true to quit
local function handle(e)
  local k = e.type == "key" and e.key
  local ch = e.type == "char" and e.ch:lower()
  if k == "esc" or ch == "\27" then return true end
  if G.state == "name" then typeName(e) return end
  if ch == "q" then return true end
  G.touched = G.frame
  local hiding = G.state == "hide"
  if ch == "m" then
    music = not music
    store.set("mochi.music", music and 1 or 0)
    if snd and not music then synth.clear() synth.off() end
  elseif hiding and (k == "left" or k == "right") then
    G.hide.pick = max(1, min(3, G.hide.pick + (k == "left" and -1 or 1)))
  elseif G.state == "forage" and (k == "left" or k == "right") then
    local g = G.game
    repeat g.pick = (g.pick + (k == "left" and 1 or 3)) % 3 + 1 until not g.gone[g.pick]
  elseif k == "left" then G.sel = (G.sel - 2) % #ACTIONS + 1
  elseif k == "right" then G.sel = G.sel % #ACTIONS + 1
  elseif k == "enter" or k == "space" or k == "up" or ch == " " or ch == "\n" or ch == "\r" then press()
  elseif ch and ch:match("^%d$") and G.state ~= "egg" then act(ch == "0" and 10 or tonumber(ch))
  elseif e.type == "mouse" and e.down then
    local x, y = mouse.pos()
    local page = (G.sel - 1) // 5
    if hiding then
      if y < 290 then guess(x < 105 and 1 or x < 195 and 2 or 3) end
    elseif G.panel ~= NONE and y >= BUTTON_Y and y < BUTTON_Y + 50 then
      for i, cx in ipairs(G.panel) do
        if math.abs(x - cx) < 30 then act(i + (G.panel == CHOICE and 0 or 5 * page)) break end
      end
    elseif G.state == "forage" then return
    elseif G.state ~= "egg" and y >= BUTTON_Y - 26 and y < BUTTON_Y and (page < 2 and x > 268 or page > 0 and x < 32) then
      G.sel = 5 * (page + (x < 32 and -1 or 1)) + 1
    elseif G.state == "egg" or G.state == "play" or G.state == "party" then press()
    elseif G.state == "idle" and G.sur and G.sur.kind == "balloon"
           and math.abs(x - G.sur.x) < 18 and math.abs(y - G.sur.y) < 24 then popBalloon()
    elseif G.state == "idle" and G.sur and G.sur.kind == "ducks"
           and math.abs(y - 402) < 14 and math.abs(x - G.sur.x) < 60 then
      beep(68, 60)
      bit(A.heart, G.sur.x, 390, 0, -0.8, 30, 1)
    elseif math.abs(x - G.x) < max(45, HEAD * 0.6) and y > GROUND - max(90, HEAD) and y < GROUND + 15 then
      act(G.state == "bath" and 3 or 5)  -- stroking Mochi
    end
  end
end

-- ---------------------------------------------------------------- main

local function clock()
  if forced then return forced end
  local h, m = sys.time()
  if not h then return 11 end
  return h + m / 60
end

print("Waking the meadow...")
if sys.memlimit then pcall(sys.memlimit, 4 * 1024 * 1024) end  -- drawing takes a lot for a moment
local ok, err = pcall(function()
  loadPet()
  W, VIEWH = iso.open()
  -- Depths the card draws in every row (see flit).
  FAR = (CAMY + VIEWH - 1 - 255 - 8) // 8 - 1
  NEAR = (CAMY + 1 + 255) // 8 + 1
  local t0 = sys.millis()
  build()
  sys.log(string.format("mochi: art built in %d ms, %d bytes, %d sprites", sys.millis() - t0,
                        A.store.used, A.store.n))
  sys.saver(false)
  enter(pet.stage == 0 and "egg" or pet.name == "" and "name" or "idle")
  local saved = sys.millis()
  while true do
    local start = sys.millis()
    local e = key.poll()
    while e do
      if handle(e) then return end
      e = key.poll()
    end
    step()
    if G.rebuild then
      -- Hatched, or grown: other sprites, behind the flash.
      pet.stage, G.rebuild = G.rebuild, nil
      bits = {}
      build()
      if pet.name == "" then enter("name") end
    end
    local hour = clock()
    G.night = hour >= 21 or hour < 6.5
    light(hour)
    drift()
    glow()
    scene(hour)
    iso.frame {x = CAMX, y = CAMY, deep = C.grass2, recolor = C.red2, tile = 16, people = people, status = status(),
               text = C.text, fg = C.text, bg = C.bar, line = C.ink, night = G.dark, lights = lights}
    playMusic(start, G.night or G.state == "sleep")
    if start - saved > 60000 and pet.stage > 0 then
      saved = start
      save()
    end
    local left = FRAME_MS - (sys.millis() - start)
    sys.sleep(left > 2 and left or 2)
  end
end)

if pet and pet.stage > 0 then pcall(save) end
sys.log("mochi: at most " .. (G.crowd or 0) .. " sprites on the screen")
if snd then pcall(synth.clear) pcall(synth.off) end
if air then pcall(air.remove, air) end
if shooting then pcall(shooting.remove, shooting) end
for _, e in ipairs(paper) do pcall(e.remove, e) end
if led then pcall(led.set, table.unpack(ledBefore)) end
pcall(iso.close)
if not ok then error(err, 0) end
