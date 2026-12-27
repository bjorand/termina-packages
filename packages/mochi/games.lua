-- mochi games: the games of the third page of buttons. A game is a state of
-- mochi.lua (G.state), with what is going on in G.game; mochi.lua draws it.
-- The names that are not local here are looked up in what mochi.lua gives.
return function(_ENV)

local floor, sin, pi, min, max = math.floor, math.sin, math.pi, math.min, math.max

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
-- Left alone for a minute, a game ends (and a rest cures Mochi too).
local function leave()
  if G.frame - G.touched > 25 * 60 then
    G.sick = 0
    enter("idle")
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
        hush(150, 400)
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
  leave()
end

-- Balance: Mochi stands on a big ball, and leans more and more to a side; an
-- arrow key brings it back. A star every few seconds. When it leans too far
-- it hops off, laughing, and climbs up again: the stars stay.
local STARS, STAR_FRAMES, TOO_FAR = 5, 90, 0.5
local BALL_H = 38
local function climb()
  local g = G.game
  g.lean, g.v = (random(2) * 2 - 3) * 0.05, 0
  g.ox, g.oy = 0, -BALL_H
  phase("up")
end
local function lean(way)
  local g = G.game
  if g.phase ~= "up" then return end
  -- As strong as it takes to come back, and a little over.
  g.v = way * (0.004 + math.abs(g.lean) * g.pull)
  hush(1500, 30)
end
local function stepBalance()
  local g = G.game
  g.t = g.t + 1
  g.pull = max(0.02, 0.026 + 0.002 * g.n - 0.003 * g.falls)
  if g.phase == "hop" then
    -- Up on the ball: from the ground beside it, or from the middle.
    local k = min(1, g.t / 14)
    g.lean, g.ox, g.oy = 0, g.from * (1 - k), -BALL_H * k - 34 * sin(pi * k)
    if k >= 1 then climb() end
  elseif g.phase == "up" then
    g.v = g.v + g.lean * g.pull * g.pull
    g.lean = g.lean + g.v
    g.ox = sin(g.lean) * HEAD * 0.4
    g.held = g.held + 1
    if g.held >= STAR_FRAMES then
      g.held, g.n = 0, g.n + 1
      hearts(2)
      beep(72 + 3 * g.n, 150)
      if g.n >= STARS then
        g.lean = 0
        confetti(G.x, GROUND - HEAD - BALL_H)
        chime(72, 76, 79, 84, 88)
        phase("won")
      end
    elseif math.abs(g.lean) > TOO_FAR then
      g.falls, g.held = g.falls + 1, 0
      g.side = g.lean > 0 and 1 or -1
      g.at = g.ox
      phase("off")
      chime(76, 72)
    end
  elseif g.phase == "off" then
    local k = min(1, g.t / 12)
    g.lean = g.side * TOO_FAR * (1 - k)
    g.from = g.side * (24 + min(26, A.body[1].w * 0.5))
    g.ox, g.oy = g.at + (g.from - g.at) * k, -BALL_H * (1 - k) - 16 * sin(pi * k)
    if g.t == 12 then hush(500, 70) end
    if g.t > 45 then phase("hop") end
  elseif g.phase == "won" then
    g.ox, g.oy = 0, -BALL_H - math.abs(12 * sin(g.t / 5))
    if g.t > 60 then
      done("fun", 2)
      G.say, G.sayUntil = "What an acrobat!", G.frame + 100
    end
  end
  leave()
end

-- Football: Mochi keeps the goal, and rolls over to get there.
local SAVES, SPOT_Y = 5, 456
local function lanes()  -- how far Mochi goes to a side, and the ball
  local w = A.body[1].w
  local far = max(12, min(80, 130 - w))
  return far, far + w * 0.85
end
local function roll(lane)
  local g = G.game
  if g.roll or lane == g.lane or lane < 1 or lane > 3 then return end
  g.lane = lane
  g.roll = {t = 0, from = G.x, to = HOME_X + (lane - 2) * lanes()}
  hush(1000, 90)
end
local function stepGoal()
  local g = G.game
  g.t = g.t + 1
  local _, wide = lanes()
  if g.roll then
    local r = g.roll
    r.t = r.t + 1
    G.x = r.from + (r.to - r.from) * r.t / 10
    if r.t >= 10 then g.roll = nil end
  end
  g.spin = 0
  if g.phase == "ready" then
    g.bx, g.by = HOME_X, SPOT_Y
    if g.t == 20 then beep(91, 200) end
    if g.t >= 32 then
      hush(900, 70)
      beep(45, 70)
      phase("shot")
    end
  elseif g.phase == "shot" then
    -- Quicker with each save, slower after a goal.
    local k = g.t / max(26, 46 - 4 * g.n + 4 * (g.goals or 0))
    g.bx = HOME_X + (g.to - 2) * wide * k
    g.by = SPOT_Y + (GROUND - 24 - SPOT_Y) * k - 26 * sin(pi * k)
    if k >= 1 then
      if math.abs(g.bx - G.x) <= A.body[1].w * 0.9 + 6 then
        g.n = g.n + 1
        phase("saved")
        g.vx = g.bx > G.x and 3 or g.bx < G.x and -3 or random(2) * 6 - 9
        hearts(4)
        chime(72, 76, 79, g.n >= SAVES and 84 or nil)
        if g.n >= SAVES then confetti(G.x, GROUND - HEAD) end
      else
        g.goals = (g.goals or 0) + 1
        phase("goal")
        chime(67, 64, 60)
      end
    end
  elseif g.phase == "saved" then
    g.bx, g.by = g.bx + g.vx, g.by + 0.5 * g.t - 5
  elseif g.phase == "goal" and g.t < 8 then g.by = g.by - 1.5 end
  if (g.phase == "saved" or g.phase == "goal") and g.t > 40 and not g.roll then
    if g.n >= SAVES then
      G.x = HOME_X
      done("fun", 2)
      G.say, G.sayUntil = "What a goalkeeper!", G.frame + 100
    elseif g.lane ~= 2 then roll(2)  -- back to the middle
    else
      local before = g.to
      repeat g.to = random(3) until g.to ~= before or random(3) == 1
      phase("ready")
    end
  end
  leave()
end

-- Memory: cards in the sky, face down, two of each picture. Turn two over: the
-- same, and they stay; not the same, and they turn back. More cards after
-- each board won. After a few misses in a row Mochi helps: once a card is
-- up, the other one wiggles.
local BOARDS = {{3, 2}, {4, 2}, {4, 3}}  -- columns, rows
local HELP_AFTER = 4
local function nearest(x, y)  -- the closest card still face down
  local best, least
  for i, c in ipairs(G.game.cards) do
    local d = (c.x - x) ^ 2 + (c.y - y) ^ 2
    if c.want == 0 and not c.found and (not least or d < least) then best, least = i, d end
  end
  return best
end
local function turn(i)
  local g, c = G.game, G.game.cards[i]
  if g.phase ~= "play" or not c or c.found or c.want == 1 then return end
  g.pick, c.want = i, 1
  hush(2500, 30)
  beep(70 + 2 * c.kind, 90)
  if not g.first then g.first, g.t = c, 0
  else
    g.second = c
    phase("look")
  end
end
local function stepMemory()
  local g = G.game
  g.t = g.t + 1
  for _, c in ipairs(g.cards) do
    c.f = c.want > c.f and min(1, c.f + 0.2) or max(c.want, c.f - 0.2)
    if c.found then c.found = c.found + 1 end
  end
  local at = g.cards[g.pick]
  G.lookX = max(-3, min(3, floor((at.x - HOME_X) / 30 + 0.5)))
  if g.phase == "look" then
    local a, b = g.first, g.second
    if a.kind == b.kind and g.t == 10 then
      a.found, b.found = 0, 0
      g.n, g.misses = g.n + 1, 0
      for _, c in ipairs {a, b} do
        for i = -1, 1 do bit(A.heart, c.x + 14 * i, c.y, 0, -0.7, 30, 1) end
      end
      chime(72, 76, 79, g.n >= g.pairs and 84 or nil)
      startHop(0, 12)
    elseif a.kind == b.kind and g.t > 24 then
      g.first, g.second = nil, nil
      if g.n >= g.pairs then
        confetti(HOME_X, 120)
        phase("won")
      else
        g.pick = nearest(at.x, at.y)
        phase("play")
      end
    elseif a.kind ~= b.kind and g.t > 38 then
      a.want, b.want = 0, 0
      g.first, g.second = nil, nil
      g.misses = g.misses + 1
      beep(64, 60)
      phase("play")
    end
  elseif g.phase == "won" and g.t > 50 then
    G.board = min(#BOARDS, (G.board or 1) + 1)
    done("fun", 2)
    G.say, G.sayUntil = "What a good memory!", G.frame + 100
  end
  leave()
end
local function helped(c)  -- the card Mochi points at
  local g = G.game
  return g.phase == "play" and g.first and g.misses >= HELP_AFTER and g.t > 12
    and c ~= g.first and c.kind == g.first.kind
end
local function toCard(way, down)
  local g = G.game
  if g.phase ~= "play" then return end
  if down then
    local from = g.cards[g.pick]
    for i = 1, g.rows - 1 do
      local row = (from.row + down * i) % g.rows
      local best, least
      for j, c in ipairs(g.cards) do
        local d = math.abs(c.x - from.x)
        if c.row == row and not c.found and (not least or d < least) then best, least = j, d end
      end
      if best then g.pick = best return end
    end
  else
    repeat g.pick = (g.pick - 1 + way) % #g.cards + 1 until not g.cards[g.pick].found
  end
end

-- ---------------------------------------------------------------- for mochi.lua

local start = {}
function start.forage()
  G.game, G.lookX = {n = 0}, 0
  chime(72, 76, 79)
  newMushrooms()
end
function start.balance()
  G.game, G.lookX, G.x = {n = 0, falls = 0, held = 0, lean = 0, v = 0, from = 0, ox = 0, oy = 0,
                          pull = 0.026, phase = "hop", t = 0}, 0, HOME_X
  chime(67, 72, 79)
end
function start.goal()
  G.game, G.lookX, G.x = {n = 0, lane = 2, phase = "ready", t = 0, to = random(3)}, 0, HOME_X
  chime(67, 67, 72)
end
function start.memory()
  local cols, rows = table.unpack(BOARDS[G.board or 1])
  local kinds, deck, cards = others(6), {}, {}
  for i = 1, cols * rows do deck[i] = kinds[(i + 1) // 2] end
  shuffled(deck)
  for i, kind in ipairs(deck) do
    local col, row = (i - 1) % cols, (i - 1) // cols
    cards[i] = {kind = kind, row = row, x = HOME_X + (col - (cols - 1) / 2) * 60,
                y = (rows == 3 and 29 or 52) + 53 * row, f = 0, want = 0}
  end
  G.game = {n = 0, misses = 0, pairs = cols * rows // 2, rows = rows, cards = cards, pick = 1,
            page = random(2), phase = "play", t = 0}
  G.x = HOME_X
  A.showIcons(iso, G.game.page)
  chime(72, 79, 76, 84)
end

local M = {TINTS = TINTS, STARS = STARS, STAR_FRAMES = STAR_FRAMES, SPOT_Y = SPOT_Y, start = start,
           step = {forage = stepForage, balance = stepBalance, goal = stepGoal, memory = stepMemory}}

-- The i-th of three things or places; Space; an arrow key.
function M.pick(i)
  if G.state == "forage" then choose(i) elseif G.state == "goal" then roll(i)
  elseif G.state == "balance" and i ~= 2 then lean(i - 2) end
end
function M.press()
  if G.state == "forage" then choose(G.game.pick)
  elseif G.state == "memory" then turn(G.game.pick) end
end
function M.click(x, y)
  if G.state == "goal" then roll(x < 105 and 1 or x < 195 and 2 or 3)
  elseif G.state == "balance" then lean(x < HOME_X and -1 or 1)
  elseif G.state == "memory" then
    for i, c in ipairs(G.game.cards) do
      if math.abs(x - c.x) < 29 and math.abs(y - c.y) < 26 then turn(i) end
    end
  end
end
function M.move(way, down)  -- down: a row down (1) or up (-1), or nil
  local g = G.game
  if G.state == "goal" then roll(g.lane + way)
  elseif G.state == "balance" then lean(way)
  elseif G.state == "memory" then toCard(way, down)
  elseif G.state == "forage" then
    repeat g.pick = (g.pick - 1 + way) % 3 + 1 until not g.gone[g.pick]
  end
end

function M.status()
  if G.state == "forage" then
    local g = G.game
    if g.phase == "pick" then return "Find the same one!  < > Space   " .. g.n .. "/" .. MUSHROOMS
    elseif g.phase == "eat" then return "Munch, munch..."
    elseif g.phase == "drink" then return "Glug, glug..."
    elseif g.phase == "cure" then
      return g.yuck and "Yuck! Try another medicine" or "Sick! Medicine of the same color?"
    end
    return g.cured and "All better!" or "Yummy!   " .. g.n .. "/" .. MUSHROOMS
  elseif G.state == "balance" then
    local p = G.game.phase
    return p == "won" and "Bravo!" or p == "off" and "Hee hee! Again!" or "< > Keep the balance!"
  elseif G.state == "goal" then
    local g = G.game
    if g.phase == "saved" then return "Saved!   " .. g.n .. "/" .. SAVES
    elseif g.phase == "goal" then return "Goal! Next time..." end
    return "< > Roll to the ball!   " .. g.n .. "/" .. SAVES
  elseif G.state == "memory" then
    local g = G.game
    if g.phase == "won" then return "Bravo! All the pairs!"
    elseif g.phase == "look" and g.t >= 10 then
      return g.first.kind == g.second.kind and "The same! Yay!" or "Not the same... remember them!"
    elseif g.first then return g.misses >= HELP_AFTER and "Psst! Look, one is wiggling!" or "Where is the other one?" end
    return "Turn two cards! Space   " .. g.n .. "/" .. g.pairs
  end
end

-- The cards: what was found stays in the sky without its card.
function M.draw(put)
  local g = G.game
  for i, c in ipairs(g.cards) do
    local x, y = c.x, c.y
    if helped(c) then x = x + 2.5 * sin(g.t / 2) end
    if i == g.pick and g.phase == "play" then
      put(A.ring, x, y - 24)
      put(A.ring, x, y - 24, true)
    end
    local shown = c.f > 0.6
    if not c.found and not shown then put(c.f > 0.3 and A.cardEdge or A.cardBack, x, y)
    elseif not c.found then
      put(A.plate, x, y - 24)
      put(A.plate, x, y - 24, true)
    elseif c.found < 20 then y = y - 8 * sin(pi * c.found / 20) end
    if shown then put(c.kind == 6 and A.sun or A.icon[g.page][c.kind], x, y) end
  end
end
-- How Mochi looks at them: happy, surprised, or nil.
function M.mood()
  local g = G.game
  if g.phase == "won" then return "happy" end
  if g.phase == "look" and g.t >= 10 then return g.first.kind == g.second.kind and "happy" or "oh" end
end

-- The LED's color and strength.
function M.led(k)
  local st, c = G.state, nil
  if st == "forage" then
    if G.game.ill then c, k = {40, 255, 0}, 0.2 + 0.15 * sin(G.frame / 6)
    elseif G.game.phase == "next" then c, k = {255, 170, 40}, 0.5
    else c = {255, 90, 20} end
  elseif st == "balance" or st == "goal" then
    local p = G.game.phase
    if p == "won" or p == "saved" then c, k = hue(G.frame / 45), 0.45
    elseif p == "goal" then c, k = {255, 20, 0}, G.game.t < 12 and 0.6 or 0.15
    else c = st == "goal" and {40, 255, 40} or {255, 150, 0} end
  elseif st == "memory" then
    local mood = M.mood()
    if mood == "happy" then c, k = hue(G.frame / 45), 0.45
    else c = {150, 60, 255} end
  end
  return c, k
end

return M
end
