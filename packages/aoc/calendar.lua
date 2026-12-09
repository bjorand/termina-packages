-- aoc.calendar: the ASCII-art calendar of a year's page, in color.
--
-- The site draws it as a <pre class="calendar"> of <a> (one per day) and
-- <span> elements, colored by CSS: rules of its style sheet (BASE below)
-- and those of the year, in a <style> of the page. This applies them with a
-- small CSS engine: selectors made of tags and classes with the descendant
-- and child combinators, and the color and visibility properties. Colors go
-- to the terminal as the nearest of the 256 xterm colors.
local M = {}

-- The calendar rules of https://adventofcode.com/static/style.css.
local BASE = [[
.calendar { color: #cccccc; }
.calendar > span { color: #333333; }
.calendar > a { color: #666666; }
.calendar .calendar-day { color: #666666; }
.calendar a .calendar-day { color: #cccccc; }
.calendar a .calendar-mark-complete,
.calendar a .calendar-mark-verycomplete { visibility: hidden; }
.calendar a.calendar-complete     .calendar-mark-complete,
.calendar a.calendar-verycomplete .calendar-mark-complete { visibility: visible; color: #ffff66; }
.calendar a.calendar-verycomplete .calendar-mark-verycomplete { visibility: visible; color: #ffff66; }
]]

local NAMED = {
  black = "#000000", white = "#ffffff", red = "#ff0000", green = "#008000", lime = "#00ff00",
  blue = "#0000ff", yellow = "#ffff00", orange = "#ffa500", gray = "#808080", grey = "#808080",
  silver = "#c0c0c0", purple = "#800080", cyan = "#00ffff", magenta = "#ff00ff",
}

local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'", nbsp = " " }

local function entities(s)
  return (s:gsub("&(#?x?)(%w+);", function(kind, name)
    if kind == "#" then return utf8.char(tonumber(name)) end
    if kind == "#x" then return utf8.char(tonumber(name, 16)) end
    return ENTITIES[name]
  end))
end

-- ------------------------------------------------------------------ colors

-- "#rgb", "#rrggbb", rgb(r, g, b) or a name -> r, g, b; nil otherwise.
local function parseColor(v)
  v = NAMED[v] or v
  local r, g, b = v:match("^#(%x)(%x)(%x)$")
  if r then return tonumber(r, 16) * 17, tonumber(g, 16) * 17, tonumber(b, 16) * 17 end
  r, g, b = v:match("^#(%x%x)(%x%x)(%x%x)$")
  if r then return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) end
  r, g, b = v:match("^rgba?%(%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
  if r then return tonumber(r), tonumber(g), tonumber(b) end
end

local LEVELS = { 0, 95, 135, 175, 215, 255 }

-- Nearest of the 256 xterm colors: the 6x6x6 cube or the 24 grays.
local function xterm(r, g, b)
  local function level(v)
    if v < 48 then return 0 elseif v < 115 then return 1 end
    return math.min(5, (v - 35) // 40)
  end
  local function dist(r2, g2, b2) return (r - r2) ^ 2 + (g - g2) ^ 2 + (b - b2) ^ 2 end
  local cr, cg, cb = level(r), level(g), level(b)
  local cube = 16 + 36 * cr + 6 * cg + cb
  local dc = dist(LEVELS[cr + 1], LEVELS[cg + 1], LEVELS[cb + 1])
  local avg = (r + g + b) // 3
  local gi = math.max(0, math.min(23, (avg - 3) // 10))
  local gv = 8 + 10 * gi
  if dist(gv, gv, gv) < dc then return 232 + gi end
  return cube
end

-- ------------------------------------------------------------------ CSS

-- A compound selector: {tag = "a" or nil, classes = {...}, child = true when
-- reached from the previous one by ">"}.
local function parseSelector(sel)
  local parts, child = {}, false
  for tok in sel:gmatch("%S+") do
    if tok == ">" then
      child = true
    else
      if tok:find("[:%[#*+~]") then return nil end  -- not supported: skip the rule
      local tag = tok:match("^(%a[%w-]*)")
      local classes = {}
      for c in tok:gmatch("%.([%w_-]+)") do classes[#classes + 1] = c end
      parts[#parts + 1] = { tag = tag, classes = classes, child = child }
      child = false
    end
  end
  if #parts == 0 then return nil end
  return parts
end

local function specificity(parts)
  local n = 0
  for _, p in ipairs(parts) do n = n + #p.classes * 100 + (p.tag and 1 or 0) end
  return n
end

-- Rules of a style sheet, appended to rules: {parts, spec, order, decl}.
local function parseRules(css, rules)
  css = css:gsub("/%*.-%*/", "")
  for selectors, body in css:gmatch("([^{}]+){([^{}]*)}") do
    local decl = {}
    for prop, value in body:gmatch("([%w-]+)%s*:%s*([^;]+)") do
      decl[prop:lower()] = value:gsub("%s*!important", ""):match("^%s*(.-)%s*$")
    end
    if decl.color or decl.visibility then
      for sel in selectors:gmatch("[^,]+") do
        local parts = parseSelector(sel)
        if parts then
          rules[#rules + 1] = { parts = parts, spec = specificity(parts), order = #rules, decl = decl }
        end
      end
    end
  end
end

local function compoundMatches(p, el)
  if p.tag and p.tag ~= el.tag then return false end
  for _, c in ipairs(p.classes) do
    if not el.classes[c] then return false end
  end
  return true
end

-- Whether parts[1..i] matches the element chain[1..j], parts[i] on chain[j].
local function matches(parts, i, chain, j)
  if not compoundMatches(parts[i], chain[j]) then return false end
  if i == 1 then return true end
  if parts[i].child then return j > 1 and matches(parts, i - 1, chain, j - 1) end
  for k = j - 1, 1, -1 do
    if matches(parts, i - 1, chain, k) then return true end
  end
  return false
end

-- Computed color ({r, g, b} or the parent's) and visibility of chain[#chain].
local function style(rules, chain, parent)
  local best = {}
  for _, rule in ipairs(rules) do
    if matches(rule.parts, #rule.parts, chain, #chain) then
      for prop, value in pairs(rule.decl) do
        local b = best[prop]
        if not b or rule.spec > b.spec or (rule.spec == b.spec and rule.order > b.order) then
          best[prop] = { spec = rule.spec, order = rule.order, value = value }
        end
      end
    end
  end
  local color, visible = parent.color, parent.visible
  if best.color then
    local r, g, b = parseColor(best.color.value:lower())
    if r then color = xterm(r, g, b) end
  end
  if best.visibility then visible = best.visibility.value ~= "hidden" end
  return color, visible
end

-- ------------------------------------------------------------------ render

local function classSet(attrs)
  local set = {}
  for c in (attrs:match('class="([^"]*)"') or ""):gmatch("%S+") do set[c] = true end
  return set
end

-- The calendar of a year's page as text with color escape codes, or nil.
function M.render(html)
  local preAttrs, inner = html:match('<pre([^>]*class="calendar[^"]*"[^>]*)>(.-)</pre>')
  if not inner then return nil end
  local rules = {}
  parseRules(BASE, rules)
  for css in html:gmatch("<style[^>]*>(.-)</style>") do parseRules(css, rules) end

  local root = { tag = "pre", classes = classSet(preAttrs) }
  local chain = { root }
  local color, visible = style(rules, chain, { color = xterm(204, 204, 204), visible = true })
  local stack = { { color = color, visible = visible } }
  local out, shown = {}, nil
  local function emit(text)
    local top = stack[#stack]
    text = entities(text)
    if not top.visible then
      out[#out + 1] = (text:gsub("[^\n]", " "))
      return
    end
    if top.color ~= shown then
      out[#out + 1] = "\27[38;5;" .. top.color .. "m"
      shown = top.color
    end
    out[#out + 1] = text
  end

  local pos = 1
  while pos <= #inner do
    local s, e, closing, tag, attrs = inner:find("<(/?)(%a%w*)([^>]*)>", pos)
    if not s then
      emit(inner:sub(pos))
      break
    end
    if s > pos then emit(inner:sub(pos, s - 1)) end
    if closing == "/" then
      if #chain > 1 then
        chain[#chain] = nil
        stack[#stack] = nil
      end
    elseif not attrs:find("/$") then
      chain[#chain + 1] = { tag = tag:lower(), classes = classSet(attrs) }
      local c, v = style(rules, chain, stack[#stack])
      stack[#stack + 1] = { color = c, visible = v }
    end
    pos = e + 1
  end
  out[#out + 1] = "\27[0m"
  return (table.concat(out):gsub("%s+\27%[0m$", "\27[0m"))
end

-- The name and star count of the header ("" and nil when logged out).
function M.user(html)
  local div = html:match('<div class="user">(.-)</div>')
  if not div then return nil end
  local stars = div:match('<span class="star%-count">(%d+)%*</span>')
  local name = entities((div:gsub("<span.-</span>", ""):gsub("<[^>]*>", ""))):match("^%s*(.-)%s*$")
  return name, tonumber(stars) or 0
end

return M
