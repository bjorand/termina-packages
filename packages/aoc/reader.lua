-- aoc.reader: a puzzle page, full screen, in the colors of the site.
--   local reader = require "aoc.reader"
--   reader.show(html, {year = 2015, day = 1})
-- Keys: Up/Down (j/k), PgUp/PgDn (Space/b), Home/End (g/G), 2 jumps to
-- part two, the mouse wheel scrolls, q or Esc quits.
local term, key = termina.term, termina.key

local M = {}

-- Attributes: background * 16 + foreground, in the 16 colors of the theme.
local TEXT = 0x07     -- the story
local EM = 0x0F       -- <em>: what matters, bright white as on the site
local STAR = 0x0E     -- <em class="star">, the stars and answers
local CODE = 0x0B     -- <code> and the examples
local CODE_EM = 0x8F  -- highlighted parts of an example: white on dark gray
local LINK = 0x0A     -- links, bullets, the site's green
local TITLE = 0x0A    -- --- Day 1: ... ---
local DIM = 0x08
local BAR = 0x70      -- footer: black on light gray

local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'", nbsp = " " }

local function entities(s)
  return (s:gsub("&(#?x?)(%w+);", function(kind, name)
    if kind == "#" then return utf8.char(tonumber(name)) end
    if kind == "#x" then return utf8.char(tonumber(name, 16)) end
    return ENTITIES[name]
  end))
end

local function len(s) return utf8.len(s) or #s end

-- ------------------------------------------------------------------ parsing

-- Runs {text, attr} of an HTML fragment: em, code and a change the color.
-- keepSpace: the whitespace of <pre> stays as it is.
local function runs(html, base, keepSpace)
  local out = {}
  local stack = { base }
  local pos = 1
  local function text(s)
    s = entities(s)
    if not keepSpace then s = s:gsub("%s+", " ") end
    if s ~= "" then out[#out + 1] = { s, stack[#stack] } end
  end
  while pos <= #html do
    local s, e, closing, tag, attrs = html:find("<(/?)(%a%w*)([^>]*)>", pos)
    if not s then
      text(html:sub(pos))
      break
    end
    if s > pos then text(html:sub(pos, s - 1)) end
    tag = tag:lower()
    local styled = tag == "em" or tag == "code" or tag == "a" or tag == "span" or tag == "b" or tag == "strong"
    if tag == "br" then
      out[#out + 1] = { "\n", stack[#stack] }
    elseif styled and closing == "/" then
      if #stack > 1 then stack[#stack] = nil end
    elseif styled then
      local cur, attr = stack[#stack], stack[#stack]
      if tag == "em" or tag == "b" or tag == "strong" then
        if attrs:find("star") then attr = STAR
        elseif cur == CODE then attr = CODE_EM
        else attr = EM end
      elseif tag == "code" then
        attr = (cur == STAR or cur == DIM) and STAR or CODE
      elseif tag == "a" then
        attr = LINK
      end
      stack[#stack + 1] = attr
    end
    pos = e + 1
  end
  return out
end

-- Lines of runs, runs wrapped at width after prefix (runs of the first line)
-- and indent (the next ones).
local function wrap(rs, width, prefix, indent, out)
  -- Words: pieces of runs between spaces, a word may change color.
  local words, word = {}, nil
  for _, r in ipairs(rs) do
    for sp, w in r[1]:gmatch("(%s*)(%S*)") do
      if sp ~= "" then word = nil end
      if w ~= "" then
        if not word then
          word = { n = 0 }
          words[#words + 1] = word
        end
        word[#word + 1] = { w, r[2] }
        word.n = word.n + len(w)
      end
    end
  end
  local line, used = {}, 0
  for _, p in ipairs(prefix) do
    line[#line + 1] = p
    used = used + len(p[1])
  end
  local start = used
  for _, w in ipairs(words) do
    if used > start and used + 1 + w.n > width then
      out[#out + 1] = line
      line, used = {}, 0
      for _, p in ipairs(indent) do
        line[#line + 1] = p
        used = used + len(p[1])
      end
      start = used
    end
    if used > start then
      -- The space takes the color of the word before, never a background.
      line[#line + 1] = { " ", line[#line][2] & 0x0F }
      used = used + 1
    end
    for _, piece in ipairs(w) do line[#line + 1] = piece end
    used = used + w.n
  end
  if used > start then out[#out + 1] = line end
end

-- The puzzle of a day's page as lines of runs, the title of part one, the
-- line where part two starts (nil before part one is solved) and the stars.
function M.parse(html, width)
  local main = html:match("<main>(.*)</main>") or html
  main = main:gsub("<script.-</script>", "")
  local lines, title, part2, stars = {}, nil, nil, 0
  local pos = 1
  local inArticle = false
  while true do
    local s, e, closing, tag, attrs = main:find("<(/?)(%a%w*)([^>]*)>", pos)
    if not s then break end
    tag = tag:lower()
    pos = e + 1
    if tag == "article" then
      inArticle = closing ~= "/"
    elseif closing == "" and (tag == "h2" or tag == "p" or tag == "pre" or tag == "li") then
      local close = main:find("</" .. tag .. ">", e + 1, true)
      if not close then break end
      local inner = main:sub(e + 1, close - 1)
      pos = close + #tag + 3
      if tag == "h2" and inArticle then
        local t = entities(inner:gsub("<[^>]*>", "")):gsub("^%-+%s*", ""):gsub("%s*%-+$", "")
        if not attrs:find('id="part2"') then title = title or t end
        if #lines > 0 then lines[#lines + 1] = {} end
        if attrs:find('id="part2"') then part2 = #lines + 1 end
        lines[#lines + 1] = { { "─── ", DIM }, { t, TITLE }, { " " .. string.rep("─", math.max(0, width - len(t) - 5)), DIM } }
        lines[#lines + 1] = {}
      elseif tag == "pre" and inArticle then
        local rs = runs(inner, CODE, true)
        local line = { { "│ ", DIM } }
        local used = 2
        for _, r in ipairs(rs) do
          for piece, nl in r[1]:gmatch("([^\n]*)(\n?)") do
            if piece ~= "" then
              local room = width - used
              if room > 0 then
                if len(piece) > room then piece = piece:sub(1, (utf8.offset(piece, room) or #piece + 1) - 1) .. "→" end
                line[#line + 1] = { piece, r[2] }
                used = used + len(piece)
              end
            end
            if nl ~= "" then
              lines[#lines + 1] = line
              line, used = { { "│ ", DIM } }, 2
            end
          end
        end
        if #line > 1 then lines[#lines + 1] = line end
        lines[#lines + 1] = {}
      elseif tag == "li" and inArticle then
        wrap(runs(inner, TEXT), width, { { "  • ", LINK } }, { { "    ", TEXT } }, lines)
        if main:find("^%s*</ul>", pos) then lines[#lines + 1] = {} end
      elseif tag == "p" and inArticle then
        wrap(runs(inner, TEXT), width, {}, {}, lines)
        lines[#lines + 1] = {}
      elseif tag == "p" and inner:find("Your puzzle answer was") then
        stars = stars + 1
        wrap(runs(inner, DIM), width, { { "* ", STAR } }, { { "  ", DIM } }, lines)
        lines[#lines + 1] = {}
      end
    end
  end
  while #lines > 0 and #lines[#lines] == 0 do lines[#lines] = nil end
  return lines, title, part2, stars
end

-- ------------------------------------------------------------------ the view

function M.show(html, info)
  local COLS, ROWS = term.cols(), term.rows()
  local width = math.min(COLS - 4, 88)
  local left = (COLS - width) // 2
  local lines, title, part2, stars = M.parse(html, width)
  local TOP, BOTTOM = 3, ROWS - 2          -- rows of the text
  local height = BOTTOM - TOP + 1
  local top = 1
  local maxTop = math.max(1, #lines - height + 1)

  local function put(x, y, s, attr) return term.put(x, y, s, attr) or len(s) end

  local function header()
    term.fill(1, " ", TEXT)
    local x = 1 + put(1, 1, "Advent of Code", LINK)
    x = x + put(x, 1, " " .. info.year .. " ", DIM)
    if title then put(x + 1, 1, title, EM) end
    local s = stars > 0 and string.rep("*", stars) or "no stars yet"
    put(COLS - 1 - len(s), 1, s, stars > 0 and STAR or DIM)
    term.fill(2, " ", TEXT)
  end

  local function footer()
    term.fill(ROWS - 1, " ", BAR)
    local keys = part2 and " ↑↓ PgUp PgDn scroll  2 part two  q quit" or " ↑↓ PgUp PgDn scroll  q quit"
    put(0, ROWS - 1, keys, BAR)
    local where
    if #lines <= height then where = "All"
    elseif top == 1 then where = "Top"
    elseif top >= maxTop then where = "End"
    else where = string.format("%d%%", (top - 1) * 100 // (maxTop - 1)) end
    put(COLS - 1 - len(where), ROWS - 1, where, BAR)
  end

  local function body()
    for row = 0, height - 1 do
      local y = TOP + row
      term.fill(y, " ", TEXT)
      local line = lines[top + row]
      if line then
        local x = left
        for _, r in ipairs(line) do x = x + put(x, y, r[1], r[2]) end
      end
    end
    -- Scroll bar on the right edge.
    if #lines > height then
      local size = math.max(1, height * height // #lines)
      local at = (top - 1) * (height - size) // (maxTop - 1)
      for row = 0, height - 1 do
        local on = row >= at and row < at + size
        put(COLS - 1, TOP + row, on and "┃" or "│", on and LINK or DIM)
      end
    end
  end

  local saved = term.attr()
  term.showcursor(false)
  term.attr(TEXT)
  term.cls()
  header()
  body()
  footer()
  while true do
    local e = key.wait()
    local k
    if e.type == "char" then k = e.ch
    elseif e.type == "key" then
      k = e.key
      if e.ctrl and k == "c" then k = "q" end
    end
    local was = top
    if k == "q" or k == "Q" or k == "esc" then break
    elseif k == "down" or k == "j" or k == "enter" then top = top + 1
    elseif k == "up" or k == "k" then top = top - 1
    elseif k == "pgdn" or k == " " then top = top + height - 1
    elseif k == "pgup" or k == "b" then top = top - (height - 1)
    elseif k == "home" or k == "g" then top = 1
    elseif k == "end" or k == "G" then top = maxTop
    elseif k == "2" and part2 then top = part2
    elseif e.type == "wheel" then top = top - 3 * e.n
    end
    top = math.max(1, math.min(maxTop, top))
    if top ~= was then
      body()
      footer()
    end
  end
  term.attr(saved)
  term.cls()
  term.showcursor(true)
end

return M
