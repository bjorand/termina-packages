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

-- Archery: the bow slides to and fro under Mochi, who has an apple on its
-- head. The arrows have a sucker for a tip: on Mochi's head, it says ouch.
local APPLES, BOW_Y = 5, 452
local function shoot()
  local g = G.game
  if g.phase ~= "aim" or g.t < 12 then return end
  g.x, g.y = g.bow, BOW_Y - 32
  phase("fly")
  local dx, w = math.abs(g.x - G.x), A.body[1].w
  local top = GROUND - HEAD
  if dx <= 13 then g.what, g.stop = "hit", top - 10
  elseif dx < w * 0.95 then
    -- Where the curve of the head is, there.
    g.what = "ouch"
    g.stop = top + 8 + HEAD / 2 * (1 - (1 - (dx / w) ^ 2.35) ^ (1 / 2.35))
  else g.what, g.stop = "far", -50 end
  hush(3000, 60)
  beep(55, 60)
end
local function stepArchery()
  local g = G.game
  g.t = g.t + 1
  if g.phase == "aim" then
    -- Faster with each apple, slower after each miss.
    g.p = g.p + max(0.028, 0.04 + 0.006 * g.n - 0.004 * g.misses)
    g.bow = HOME_X + 62 * sin(g.p)
  elseif g.phase == "fly" then
    g.y = max(g.stop, g.y - 20)
    if g.y <= g.stop then
      phase(g.what)
      if g.what == "hit" then
        g.n = g.n + 1
        confetti(G.x, g.y)
        hearts(3)
        chime(72, 76, 79, g.n >= APPLES and 84 or nil)
      else
        g.misses = g.misses + 1
        if g.what == "ouch" then
          beep(48, 140)
          hush(700, 80)
        end
      end
    end
  elseif g.t > 42 then
    if g.n >= APPLES then
      confetti(G.x, GROUND - HEAD)
      done("fun", 2)
      G.say, G.sayUntil = "What an archer!", G.frame + 100
    else phase("aim") end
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

-- ---------------------------------------------------------------- for mochi.lua

local start = {}
function start.forage()
  G.game, G.lookX = {n = 0}, 0
  chime(72, 76, 79)
  newMushrooms()
end
function start.archery()
  G.game, G.lookX, G.x = {n = 0, misses = 0, p = 0, phase = "aim", t = 0}, 0, HOME_X
  chime(67, 72, 79)
end
function start.goal()
  G.game, G.lookX, G.x = {n = 0, lane = 2, phase = "ready", t = 0, to = random(3)}, 0, HOME_X
  chime(67, 67, 72)
end

local M = {TINTS = TINTS, BOW_Y = BOW_Y, SPOT_Y = SPOT_Y, start = start,
           step = {forage = stepForage, archery = stepArchery, goal = stepGoal}}

-- The i-th of three things or places; Space; an arrow key.
function M.pick(i)
  if G.state == "forage" then choose(i) elseif G.state == "goal" then roll(i) else shoot() end
end
function M.press()
  if G.state == "forage" then choose(G.game.pick) elseif G.state == "archery" then shoot() end
end
function M.move(way)
  local g = G.game
  if G.state == "goal" then roll(g.lane + way)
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
  elseif G.state == "archery" then
    local g = G.game
    if g.phase == "hit" then return "Bravo!   " .. g.n .. "/" .. APPLES
    elseif g.phase == "ouch" then return "Ouch!"
    elseif g.phase == "far" then return "Whoosh! Too far" end
    return "Space under the apple!   " .. g.n .. "/" .. APPLES
  elseif G.state == "goal" then
    local g = G.game
    if g.phase == "saved" then return "Saved!   " .. g.n .. "/" .. SAVES
    elseif g.phase == "goal" then return "Goal! Next time..." end
    return "< > Roll to the ball!   " .. g.n .. "/" .. SAVES
  end
end

-- The LED's color and strength.
function M.led(k)
  local st, c = G.state, nil
  if st == "forage" then
    if G.game.ill then c, k = {40, 255, 0}, 0.2 + 0.15 * sin(G.frame / 6)
    elseif G.game.phase == "next" then c, k = {255, 170, 40}, 0.5
    else c = {255, 90, 20} end
  elseif st == "archery" or st == "goal" then
    local p = G.game.phase
    if p == "hit" or p == "saved" then c, k = hue(G.frame / 45), 0.45
    elseif p == "ouch" or p == "goal" then c, k = {255, 20, 0}, G.game.t < 12 and 0.6 or 0.15
    else c = st == "goal" and {40, 255, 40} or {255, 150, 0} end
  end
  return c, k
end

return M
end
