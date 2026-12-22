-- sandcastle.sky: the time of day. From a time t (0 midnight, 0.5 noon,
-- 1 midnight again), the light on the beach (a tint), the sky's colors and
-- where the sun (or at night the moon) shines from, for terrain.colors.
local M = {}

-- Times of day and their light: tint, sky from its top down.
local KEYS = {
  {t = 0.00, tint = 0x46548E, sky = {0x040818, 0x16224A}},
  {t = 0.20, tint = 0x46548E, sky = {0x040818, 0x16224A}},
  {t = 0.26, tint = 0xF6BCA8, sky = {0x34508C, 0xFFAE7C}},
  {t = 0.34, tint = 0xFFFFFF, sky = {0x5D9CDB, 0xD8ECF4}},
  {t = 0.66, tint = 0xFFFFFF, sky = {0x5D9CDB, 0xD8ECF4}},
  {t = 0.74, tint = 0xFFB09C, sky = {0x2C3A76, 0xFF8A4C}},
  {t = 0.80, tint = 0x46548E, sky = {0x040818, 0x16224A}},
  {t = 1.00, tint = 0x46548E, sky = {0x040818, 0x16224A}},
}

local function mix(a, b, f)
  local out = 0
  for s = 0, 16, 8 do
    local x = ((a >> s) & 0xFF) * (1 - f) + ((b >> s) & 0xFF) * f
    out = out | (math.floor(x + 0.5) << s)
  end
  return out
end

-- tint, skyTop, skyBottom, sun {x, y, z}, night (true from dusk to dawn).
function M.at(t)
  t = t % 1
  local a, b = KEYS[1], KEYS[2]
  for k = 1, #KEYS - 1 do
    if t >= KEYS[k].t and t <= KEYS[k + 1].t then a, b = KEYS[k], KEYS[k + 1]; break end
  end
  local f = b.t > a.t and (t - a.t) / (b.t - a.t) or 0
  local tint = mix(a.tint, b.tint, f)
  local top, bottom = mix(a.sky[1], b.sky[1], f), mix(a.sky[2], b.sky[2], f)
  -- The sun rises on the right at 6:00, is overhead at noon and sets on
  -- the left at 18:00; the moon does the same at night.
  local day = t >= 0.25 and t < 0.75
  local angle = ((day and t or t + 0.5) - 0.25) * 2 * math.pi
  local sun = {x = math.cos(angle), y = 0.3, z = math.max(0.12, math.sin(angle))}
  return tint, top, bottom, sun, t < 0.23 or t > 0.77
end

-- "14:05".
function M.clock(t)
  local m = math.floor((t % 1) * 24 * 60)
  return string.format("%02d:%02d", m // 60, m % 60)
end

return M
