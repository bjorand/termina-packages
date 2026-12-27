-- mochi: a little round creature to care for, in a quiet meadow.
--
--   mochi            your Mochi
--   mochi <name>     another one, so that everyone has their own
--   mochi -h <0-23>  the meadow at this hour (default: the clock's)
--
--   Left/Right and Space (or 1 to 5, or a click on a button):
--     feed, ball, bath, bed, cuddle
--   Space or a click in time sends the ball back up
--   M music on/off    Esc or Q quits (everything is saved)
--
-- Nothing bad can happen here: needs go down slowly, never to nothing, and
-- Mochi never falls ill or dies. Each time one is met, Mochi grows a little
-- (the sprout on its head buds, then blooms) and so does the garden. Meals
-- make it rounder, up to a point; playing ball and time make it slimmer.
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
local C = art.C
local floor, sin, pi = math.floor, math.sin, math.pi
local min, max = math.min, math.max
local random = sys.random  -- random(n): 1 to n

local FRAME_MS = 40
local MAPN, CAMX, CAMY = 44, -134, 88
local HORIZON = 42         -- first map row of the meadow (y = 248)
local HOME_X, GROUND = 150, 366
local W, VIEWH, NEAR, FAR  -- the view; the depths of what is near, far

local forced, profile
do
  local i = 1
  while arg[i] do
    if arg[i] == "-h" then
      forced = tonumber(arg[i + 1])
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
local GARDEN = 4          -- care points for each step of the garden

local pet

local function save()
  local v = {}
  for i, n in ipairs(NEEDS) do v[i] = string.format("%.2f", pet[n]) end
  v[#v + 1] = string.format("%.2f", pet.round)
  store.set(SAVE, table.concat({"1", pet.name, pet.fur, pet.stage, pet.care,
                                sys.epoch() or 0, table.concat(v, " ")}, "|"))
end

local function newPet()
  pet = {name = "", fur = random(#look.FURS), stage = 0, care = 0, round = 0}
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
    end
  end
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
local A         -- the art, for the pet's stage
local people, np = {}, 0
local function put(sprite, x, y, flip, depth, name)
  if np >= 64 then return end
  np = np + 1
  local p = people[np]
  if not p then p = {}; people[np] = p end
  p.sprite, p.x, p.y = sprite, floor(x + 0.5) + CAMX, floor(y + 0.5) + CAMY
  p.flip, p.depth, p.name = flip, depth or NEAR, name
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
  A.houseX, A.houseY = stand(A.house, 64, 272)
  stand(A.tree, 248, 264)
  A.lanternX, A.lanternY = stand(A.lantern, 268, 336)
  A.signX, A.signY = stand(A.sign, 42, 328)
  for i, b in ipairs(BEDS) do
    local n = pet.care // GARDEN - (i - 1)
    if n >= 1 then stand(A.flower[n < 3 and 1 or 2 + (i - 1) % 3], b[1], b[2]) end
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
  sleep = 0,        -- how far the night was brought in, 0 to 1
  flash = 0,
  blink = 60, lookX = 0,
  warmth = 0,
  idleSince = 0,
  food = 0,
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

local ACTIONS = {"eat", "play", "bath", "sleep", "cuddle"}
local function act(i)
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
  if G.state ~= "idle" then return end
  G.hop = nil
  enter(a)
  if a == "eat" or a == "bath" then A.store.show(iso, a) end
  if a == "eat" then
    G.food = G.food % #A.food + 1
    beep(76)
  elseif a == "play" then
    G.ball = {x = G.x - 90, y = GROUND - 150, vy = 0, hits = 0, misses = 0, first = true}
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
local HEAD = 0  -- the top of Mochi's head, above the ground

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
    if h.t > 3 and h.t <= 13 then G.x = max(116, min(184, G.x + h.dx / 10)) end
    if h.t >= 17 then G.hop = nil end
  end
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
    if t > 40 and pet.stage < 3 and pet.care >= GROW[pet.stage] then enter("grow") end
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
        pet.round = max(0, pet.round - 0.4 - b.hits * 0.08)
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
  put(A.shadow[up > 6 and 2 or 1], x, GROUND + 1)
  y = y - up
  local top = y - B.h
  local droop = asleep and 3 or 0
  local swing = G.hop and (shape == 3 and 3 or -1) or 0
  -- Behind: the ears; then the body, the feet, the paws.
  local ex = B.w * 0.62
  put(A.ear, x - ex, top + 9 + droop + swing)
  put(A.ear, x + ex, top + 9 + droop + swing, true)
  put(A.body[shape].id, x, y)
  put(A.body[shape].id, x, y, true)
  if st ~= "bath" then
    put(A.foot, x - B.w * 0.46, y + 3)
    put(A.foot, x + B.w * 0.46, y + 3, true)
  end
  local lx = asleep and 0 or G.lookX
  local fy = floor(top + B.h * 0.44)            -- the eyes' height
  local sep = floor(B.w * 0.40 + 0.5)
  local eyes = "open"
  if asleep or G.blink <= 0 then eyes = "blink" end
  if st == "cuddle" or st == "bath" or (st == "idle" and t < 40 and G.frame > 60 and not G.fresh)
     or (st == "play" and up > 2) then eyes = "happy" end
  local mouth = "smile"
  if asleep then mouth = "small"
  elseif st == "eat" then mouth = t < 14 and "oh" or t % 8 < 4 and "open" or "small"
  elseif st == "play" or st == "cuddle" then mouth = "open"
  elseif eyes == "happy" then mouth = "open" end
  put(A.eyes[eyes], x - sep + lx, fy)
  put(A.eyes[eyes], x + sep + lx, fy)
  put(A.cheek, x - sep - 5 + lx, fy + 9)
  put(A.cheek, x + sep + 5 + lx, fy + 9, true)
  put(A.mouth[mouth], x + lx, fy + 6)
  put(A.sprout, x, top + 1)
  -- Paws: down, raised to play and to eat.
  local py = y - B.h * 0.29
  if st == "play" and up > 2 then py = py - 12 end
  local reach = 0.84
  if st == "eat" then
    reach = 13 / B.w  -- held in both paws
    local bite = t < 22 and 1 or t < 44 and 2 or t < 66 and 3
    if bite then
      local fall = t < 10 and (10 - t) ^ 2 * 1.2 or 0
      put(A.food[G.food][bite], x + lx, fy + 28 - fall - (t > 10 and t % 8 < 4 and 2 or 0))
    end
  elseif st == "bath" then
    put(A.foam, x - 4, top + 6)
    put(A.tub, x, GROUND + 6)
    put(A.tub, x, GROUND + 6, true)
    put(A.foam, x - 30, GROUND - 22) put(A.foam, x + 26, GROUND - 21, true)
  elseif st == "play" then
    put(A.ball, G.ball.x, G.ball.y)
  end
  if st ~= "bath" then
    put(A.paw, x - B.w * reach, py)
    put(A.paw, x + B.w * reach, py, true)
  end
  -- What Mochi would like, in a thought.
  if st == "idle" and t > 60 and not G.hop then
    local low, least = nil, 2
    for i, n in ipairs(NEEDS) do
      if pet[n] < least then low, least = i, pet[n] end
    end
    if low and G.frame % 200 < 130 then
      put(A.bubble[1], x + 34, top - 2)
      put(A.bubble[2], x + 43, top - 13)
      put(A.cloud, x + 62, top - 34 + sin(G.frame / 12) * 1.5)
      put(A.icon[low], x + 62, top - 35 + sin(G.frame / 12) * 1.5)
    end
  end
end

local clouds = {{x = 40, y = 52, v = 0.12}, {x = 170, y = 92, v = 0.08}, {x = 260, y = 34, v = 0.16}}
local HILLS = {50, 216, 142, 288}  -- two far, two near
local flutter = {x = 80, y = 300}
local BUTTONS = {30, 90, 150, 210, 270}
local BUTTON_Y = 436

local function scene(hour)
  np = 0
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
  for i, h in ipairs(HILLS) do
    local s = i <= 2 and A.hillFar or A.hillNear
    put(s, h, 247, false, FAR)
    put(s, h, 247, true, FAR)
  end
  for _, c in ipairs(clouds) do
    c.x = c.x + c.v
    if c.x > W + 40 then c.x = -40 end
    put(A.cloud, c.x, c.y, false, FAR)
  end
  put(A.mark, A.signX, A.signY - 7, false, NEAR, pet.name ~= "" and pet.name or nil)
  if pet.stage == 0 then
    local w = (G.wiggle or 0) > 0 and sin(G.wiggle * 1.3) * min(4, G.wiggle / 3) or 0
    put(A.egg[G.warmth >= 4 and 2 or 1], HOME_X + w, GROUND - (G.frame % 50 < 25 and 0 or 1))
  else
    if not G.dark then
      local f = G.frame
      local s = 1 + G.sleep
      flutter.x = 150 + 118 * sin(f / 170) + 14 * sin(f / 23)
      flutter.y = 296 + 30 * sin(f / 97) + 8 * sin(f / 11) - 20 * s
      put(A.butterfly[f // 4 % 2 + 1], flutter.x, flutter.y)
    end
    drawMochi()
  end
  if pet.stage > 0 and G.state ~= "name" then
    for i, x in ipairs(BUTTONS) do
      if G.sel == i then
        put(A.ring, x, BUTTON_Y)
        put(A.ring, x, BUTTON_Y, true)
      end
      put(A.plate, x, BUTTON_Y)
      put(A.plate, x, BUTTON_Y, true)
      put(A.icon[i], x, BUTTON_Y + 15 - (G.sel == i and G.frame % 30 < 15 and 1 or 0))
      put(A.pips[max(0, min(4, floor(pet[NEEDS[i]] + 0.5)))], x, BUTTON_Y + 33)
    end
  end
  for _, b in ipairs(bits) do put(b.s, b.x + b.sw * sin(b.t / 7), b.y) end
  for i = #people, np + 1, -1 do people[i] = nil end
end

local HELP = {"Feed", "Play ball", "Bath time", "Good night", "Cuddle"}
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
    return pet.round >= art.ROUND and "Yum yum! " .. n .. " is round as a balloon!" or "Yum yum!"
  elseif G.state == "bath" then return "Splish splash! Space: more bubbles"
  elseif G.state == "cuddle" then return n .. " loves you"
  elseif G.state == "grow" then return "Oh! " .. n .. " is growing!" end
  return string.format("%s < > Space", (HELP[G.sel] .. "                    "):sub(1, 14))
end

-- ---------------------------------------------------------------- lights

local lights, sent, wasDark = {}, nil, nil
local function light(hour)
  local twinkle = floor((sin(G.frame / 20) + 1) * 4) / 8
  local id = string.format("%.2f %.2f %.1f %.2f", hour, G.sleep, twinkle, G.flash)
  if id ~= sent then
    sent = id
    local day, night
    day, night, G.dark = look.colors(art, pet.fur, hour, G.sleep, twinkle, G.flash)
    iso.load(G.dark and day or night, 0)
    iso.load(night, info.dark)
  end
  lights = {}
  if not G.dark then return end
  local function lamp(x, y, r) lights[#lights + 1] = {x = floor(x) + CAMX, y = floor(y) + CAMY, r = floor(r)} end
  lamp(A.lanternX, A.lanternY - 32, 58 + 2 * sin(G.frame / 9))
  lamp(A.houseX + 19, A.houseY - 20, 26)
  lamp(G.x, GROUND - 30, 68 - 6 * G.sleep)
  if pet.stage > 0 then
    for _, x in ipairs(BUTTONS) do lamp(x, BUTTON_Y + 23, 23) end
  end
end

-- Petals by day, fireflies at night: the card moves them on its own.
local air, airNight
local function drift()
  if not (fx and fx.available and fx.available()) then return end
  if air and airNight == G.dark then return end
  airNight = G.dark
  if air then air:remove() end
  if G.dark then
    air = fx.emitter {count = 14, shape = "block", size = 4, x = 0, y = 480, w = 600, h = 340,
                      vx = {-14, 14}, vy = {-12, 6}, wobble = 14, wobble_ms = 2600, life = 5000,
                      color = "#FFF6A0", color2 = "#5C7A50", twinkle = 1500}
  else
    air = fx.emitter {count = 9, shape = "block", size = 5, x = 0, y = 0, w = 600, h = 200,
                      vx = {8, 30}, vy = {26, 48}, wobble = 22, wobble_ms = 3200, life = 18000,
                      color = "#FFC4D4", color2 = "#FFE4EC", twinkle = 2400}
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
  if G.state == "egg" then warm() else act(G.sel) end
end

-- true to quit
local function handle(e)
  local k = e.type == "key" and e.key
  local ch = e.type == "char" and e.ch:lower()
  if k == "esc" or ch == "\27" then return true end
  if G.state == "name" then typeName(e) return end
  if ch == "q" then return true end
  if ch == "m" then
    music = not music
    store.set("mochi.music", music and 1 or 0)
    if snd and not music then synth.clear() synth.off() end
  elseif k == "left" then G.sel = (G.sel - 2) % 5 + 1
  elseif k == "right" then G.sel = G.sel % 5 + 1
  elseif k == "enter" or k == "space" or k == "up" or ch == " " or ch == "\n" or ch == "\r" then press()
  elseif ch and ch:match("^[1-5]$") and G.state ~= "egg" then act(tonumber(ch))
  elseif e.type == "mouse" and e.down then
    local x, y = mouse.pos()
    if G.state ~= "egg" and y >= BUTTON_Y and y < BUTTON_Y + 50 then act(min(5, x // 60 + 1))
    elseif G.state == "egg" or G.state == "play" then press()
    elseif math.abs(x - G.x) < 45 and y > GROUND - 90 and y < GROUND + 15 then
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
    scene(hour)
    iso.frame {x = CAMX, y = CAMY, deep = C.grass2, tile = 16, people = people, status = status(),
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
if snd then pcall(synth.clear) pcall(synth.off) end
if air then pcall(air.remove, air) end
pcall(iso.close)
if not ok then error(err, 0) end
