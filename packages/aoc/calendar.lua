-- aoc.calendar: what a year's page tells about you: the stars of each day
-- and the name and star count of the header.
local M = {}

local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'", nbsp = " " }

local function entities(s)
  return (s:gsub("&(#?x?)(%w+);", function(kind, name)
    if kind == "#" then return utf8.char(tonumber(name)) end
    if kind == "#x" then return utf8.char(tonumber(name, 16)) end
    return ENTITIES[name]
  end))
end

-- The days of the calendar: {[day] = stars (0, 1 or 2)} for the unlocked
-- ones (a link each), and the last day of the year (12 or 25).
function M.days(html)
  local days, last = {}, 0
  for attrs in html:gmatch("<a ([^>]*calendar%-day%d+[^>]*)>") do
    local day = tonumber(attrs:match("calendar%-day(%d+)"))
    local stars = 0
    if attrs:find("calendar%-verycomplete") then stars = 2
    elseif attrs:find("calendar%-complete") then stars = 1 end
    days[day] = stars
  end
  for d in html:gmatch('class="calendar%-day(%d+)') do last = math.max(last, tonumber(d)) end
  for d in html:gmatch('<span class="calendar%-day">%s*(%d+)</span>') do last = math.max(last, tonumber(d)) end
  return days, last
end

-- The name and star count of the header; nil when logged out.
function M.user(html)
  local div = html:match('<div class="user">(.-)</div>')
  if not div then return nil end
  local stars = div:match('<span class="star%-count">(%d+)%*</span>')
  local name = entities((div:gsub("<span.-</span>", ""):gsub("<[^>]*>", ""))):match("^%s*(.-)%s*$")
  return name, tonumber(stars) or 0
end

return M
