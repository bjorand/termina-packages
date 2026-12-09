-- ncdu: disk usage browser, after the NCurses Disk Usage of Unix.
--   ncdu [-x] [dir]   scans dir (the current directory by default), then
--                     shows what it holds, the biggest first
--   -x                stays on one filesystem: the flash or the SD card
--                     (/mnt/sd), the other one is left out
-- Keys: Up/Down select, Enter or Right opens a directory, Left or Backspace
-- goes back up, s/n/C sort by size, name or items (again: reverse), t puts
-- the directories first, g switches the graph and the percentages,
-- i details, d deletes, r scans the directory again, ? help, q quits.
-- Sizes are those of the files' contents (apparent sizes).
local term, key, fs, sys = termina.term, termina.key, termina.fs, termina.sys

local VERSION = "1.0.0"
local USAGE = "usage: ncdu [-x] [dir]"
local SD = "/mnt/sd"

-- ------------------------------------------------------------- arguments

local oneFs, rootArg = false, nil
for _, a in ipairs(arg) do
  if a == "-x" then
    oneFs = true
  elseif a == "-h" or a == "--help" then
    print(USAGE)
    print("  -x  stay on one filesystem (the flash or the SD card)")
    return
  elseif a:sub(1, 1) == "-" or rootArg then
    print(USAGE)
    os.exit(1)
  else
    rootArg = a
  end
end

-- "/a/./b/../c" or "c" (from the current directory) -> "/a/c"
local function normalize(p)
  if p:sub(1, 1) ~= "/" then p = fs.cwd() .. "/" .. p end
  local parts = {}
  for part in p:gmatch("[^/]+") do
    if part == ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return "/" .. table.concat(parts, "/")
end

local function join(dir, name)
  if dir == "/" then return "/" .. name end
  return dir .. "/" .. name
end

local function onCard(p) return p == SD or p:sub(1, #SD + 1) == SD .. "/" end

local rootPath = normalize(rootArg or fs.cwd())
if not fs.isdir(rootPath) then
  print("ncdu: " .. rootPath .. ": not a directory")
  os.exit(1)
end

-- A big SD card has many files: take the room of the built-in programs.
if sys.memlimit then pcall(sys.memlimit, 2 * 1024 * 1024) end

-- ----------------------------------------------------------------- helpers

local COLS, ROWS = term.cols(), term.rows()
local HEAD = 0x1F                 -- header and footer: white on blue
local TEXT, DIM, BRIGHT = 0x07, 0x08, 0x0F
local SEL = 0x70                  -- the selected row: black on light gray
local GREEN, YELLOW, RED, CYAN = 0x0A, 0x0E, 0x0C, 0x0B

-- Numbers have 32 bits: a total past 2 GB (an SD card) goes on as a float.
local function add(a, b)
  if math.type(a) == "integer" and math.type(b) == "integer" and b > 0 and a > math.maxinteger - b then
    return (a + 0.0) + b
  end
  return a + b
end

local UNITS = {"KiB", "MiB", "GiB", "TiB"}

-- 9 cells: "  123.0 B", " 12.3 KiB"
local function human(n)
  if n < 1000 then return string.format("%5d   B", math.floor(n)) end
  local u = 0
  repeat
    n = n / 1024
    u = u + 1
  until n < 1000 or u == #UNITS
  return string.format("%5.1f %s", n, UNITS[u])
end

-- "12.3 KiB", "100 B"
local function short(n) return (human(n):gsub("^ +", ""):gsub("  +", " ")) end

-- 1234567 -> "1,234,567" (floats have 24 bits: integers stay integers)
local function exact(n)
  local s = math.type(n) == "integer" and string.format("%d", n) or string.format("%.0f", n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local function len(s) return utf8.len(s) or #s end

-- s cut or padded to exactly w cells
local function fit(s, w)
  if w <= 0 then return "" end
  local n = len(s)
  if n > w then return s:sub(1, (utf8.offset(s, w) or #s + 1) - 1) .. "…" end
  return s .. string.rep(" ", w - n)
end

local function put(x, y, s, attr) return term.put(x, y, s, attr or TEXT) or len(s) end

-- A rounded frame with a title, cleared inside.
local function box(x, y, w, h, title, attr)
  attr = attr or BRIGHT
  put(x, y, "╭" .. string.rep("─", w - 2) .. "╮", attr)
  for i = 1, h - 2 do
    put(x, y + i, "│" .. string.rep(" ", w - 2) .. "│", attr)
  end
  put(x, y + h - 1, "╰" .. string.rep("─", w - 2) .. "╯", attr)
  if title then put(x + 2, y, " " .. title .. " ", BRIGHT) end
end

-- A frame of h rows in the middle of the screen -> x, y of its inside.
local function dialog(w, h, title)
  w = math.min(w, COLS - 2)
  local x, y = (COLS - w) // 2, math.max(2, (ROWS - h) // 2)
  box(x, y, w, h, title)
  return x + 2, y + 1, w - 4
end

-- ------------------------------------------------------------------ the tree
-- A node: {name, dir, size, items (everything below it), children, parent,
-- excluded (another filesystem, with -x)}.

local function pathOf(node)
  if not node.parent then return rootPath end
  return join(pathOf(node.parent), node.name)
end

local scanned, lastDraw, aborted = 0, 0, false

local function progress(path)
  if sys.millis() - lastDraw < 120 then return end
  lastDraw = sys.millis()
  local x, y, w = dialog(60, 6, "Scanning")
  put(x, y, fit("Items  " .. exact(scanned), w), BRIGHT)
  put(x, y + 1, fit(path, w), TEXT)
  put(x, y + 3, fit("q to stop", w), DIM)
  local e = key.poll()
  while e do
    local k = e.type == "char" and e.ch:lower() or e.type == "key" and e.key
    if k == "q" or k == "esc" or (e.ctrl and k == "c") then aborted = true end
    e = key.poll()
  end
  sys.yield()
end

-- Fills node with what path holds, its children scanned in turn.
local function scanDir(node, path)
  node.children, node.size, node.items = {}, 0, 0
  for _, e in ipairs(fs.dir(path)) do
    local name = e.name:match("[^/]+$") or e.name
    local child = {name = name, dir = e.dir, size = e.size or 0, items = 0, parent = node}
    scanned = scanned + 1
    if e.dir then
      local p = join(path, name)
      if oneFs and onCard(p) ~= onCard(rootPath) then
        child.excluded = true
      else
        scanDir(child, p)
      end
    end
    node.children[#node.children + 1] = child
    node.size = add(node.size, child.size)
    node.items = node.items + 1 + child.items
    if aborted then return end
    progress(path)
  end
end

-- size and items changed by these amounts in node: its parents follow.
local function propagate(node, dsize, ditems)
  local p = node.parent
  while p do
    p.size = add(p.size, dsize)
    p.items = p.items + ditems
    p = p.parent
  end
end

-- ------------------------------------------------------------------ the view

local root = {name = rootPath, dir = true, size = 0, items = 0}
local cur = root
local sel, top = 1, 1
local rows = {}                  -- what the list shows: nodes, or {up = true}
local sortBy, desc, dirsFirst = "size", true, false
local graph = 1                  -- 0 none, 1 graph, 2 percent, 3 both
local message, messageAttr = nil, TEXT

local LIST_Y = 3
local function listRows() return ROWS - 1 - LIST_Y end

local function less(a, b)
  if dirsFirst and a.dir ~= b.dir then return a.dir end
  local x, y
  if sortBy == "name" then
    x, y = a.name:lower(), b.name:lower()
  elseif sortBy == "items" then
    x, y = a.items, b.items
  else
    x, y = a.size, b.size
  end
  if x == y then return a.name < b.name end
  if desc then return x > y end
  return x < y
end

-- The rows of cur, sorted; keeps the selection on the same node.
local function rebuild()
  local chosen = rows[sel]
  table.sort(cur.children, less)
  rows = {}
  if cur.parent then rows[1] = {up = true} end
  for _, c in ipairs(cur.children) do rows[#rows + 1] = c end
  sel = math.max(1, math.min(sel, #rows))
  for i, r in ipairs(rows) do
    if r == chosen then sel = i end
  end
end

local function clamp()
  sel = math.max(1, math.min(sel, #rows))
  if sel < top then top = sel end
  if sel >= top + listRows() then top = sel - listRows() + 1 end
  top = math.max(1, math.min(top, math.max(1, #rows - listRows() + 1)))
end

local EIGHTHS = {"▏", "▎", "▍", "▌", "▋", "▊", "▉"}

-- w cells of bar for part of whole
local function bar(part, whole, w)
  local n = whole > 0 and math.floor(part / whole * w * 8 + 0.5) or 0
  local s = string.rep("█", n // 8)
  if n % 8 > 0 then s = s .. EIGHTHS[n % 8] end
  return s .. string.rep(" ", w - len(s))
end

local function header()
  term.fill(1, " ", HEAD)
  put(1, 1, "ncdu " .. VERSION .. " ~ arrow keys to move, ? for help", HEAD)
  local order = ({size = "size", name = "name", items = "items"})[sortBy] .. (desc and " ↓" or " ↑")
  put(COLS - 1 - len(order), 1, order, HEAD)
  term.fill(2, " ", TEXT)
  local path = pathOf(cur)
  local x = put(0, 2, "─── ", DIM)
  if len(path) > COLS - 10 then path = fit(path, COLS - 10) end
  x = x + put(x, 2, path, BRIGHT)
  put(x, 2, " " .. string.rep("─", COLS - x - 1), DIM)
end

local function footer()
  term.fill(ROWS - 1, " ", HEAD)
  if message then
    put(1, ROWS - 1, fit(message, COLS - 2), (messageAttr & 0x0F) | 0x10)
    return
  end
  local x = put(1, ROWS - 1, "Total ", HEAD)
  x = 1 + x + put(1 + x, ROWS - 1, short(cur.size), 0x1E)
  x = x + put(x, ROWS - 1, "   Items ", HEAD)
  x = x + put(x, ROWS - 1, exact(cur.items), 0x1E)
  local total, used = fs.info(pathOf(cur))
  if total and used then
    local free = short(total - used) .. " free of " .. short(total)
    put(COLS - 1 - len(free), ROWS - 1, free, HEAD)
  end
end

local function drawRow(i)
  local y = LIST_Y + i - top
  local r = rows[i]
  term.fill(y, " ", TEXT)
  if not r then return end
  local chosen = i == sel
  if chosen then term.fill(y, " ", SEL) end
  local function a(attr) return chosen and SEL or attr end
  if r.up then
    local nameX = 11 + ((graph == 2 or graph == 3) and 7 or 0) + ((graph == 1 or graph == 3) and 13 or 0)
    put(nameX, y, "/..", a(BRIGHT))
    return
  end
  local flag = r.excluded and "<" or (r.dir and #(r.children or {}) == 0) and "e" or " "
  local x = put(0, y, flag, a(r.excluded and YELLOW or DIM))
  x = x + put(x, y, human(r.size) .. " ", a(TEXT))
  if graph == 2 or graph == 3 then
    local pct = cur.size > 0 and r.size / cur.size * 100 or 0
    x = x + put(x, y, string.format("%5.1f%% ", pct), a(TEXT))
  end
  if graph == 1 or graph == 3 then
    local biggest = 0
    for _, c in ipairs(cur.children) do
      if c.size > biggest then biggest = c.size end
    end
    x = x + put(x, y, "[", a(DIM))
    x = x + put(x, y, bar(r.size, biggest, 10), a(CYAN))
    x = x + put(x, y, "] ", a(DIM))
  end
  if r.dir then
    put(x, y, fit("/" .. r.name, COLS - x - 1), a(BRIGHT))
  else
    put(x, y, fit(r.name, COLS - x - 1), a(TEXT))
  end
end

local function list()
  clamp()
  for i = top, top + listRows() - 1 do drawRow(i) end
  if #rows == 0 then put(2, LIST_Y, "Empty directory", DIM) end
end

local function draw()
  term.attr(TEXT)
  term.cls()
  header()
  list()
  footer()
end

local function show(msg, attr)
  message, messageAttr = msg, attr or TEXT
  footer()
end

-- Waits for a key; true for y.
local function confirm()
  while true do
    local e = key.wait()
    if e.type == "char" then
      local c = e.ch:lower()
      if c == "y" then return true end
      if c == "n" or c == "q" then return false end
    elseif e.type == "key" and (e.key == "esc" or e.key == "enter") then
      return false
    end
  end
end

local function anyKey()
  repeat
    local e = key.wait()
  until e.type == "char" or e.type == "key" or (e.type == "mouse" and e.down)
end

-- ----------------------------------------------------------------- actions

local function open(r)
  if not r then return end
  if r.up then
    if not cur.parent then return end
    local from = cur
    cur = cur.parent
    sel, top = 1, 1
    rows = {}
    rebuild()
    for i, n in ipairs(rows) do
      if n == from then sel = i end
    end
    draw()
  elseif r.dir and not r.excluded then
    cur = r
    sel, top = 1, 1
    rows = {}
    rebuild()
    if #rows > 1 then sel = 2 end  -- the first entry, not /..
    draw()
  end
end

local function back() if cur.parent then open({up = true}) end end

local function info(r)
  if not r or r.up then return end
  local _, y, w = dialog(64, 9, "Item info")
  local x = (COLS - math.min(64, COLS - 2)) // 2 + 2
  local function line(dy, label, value)
    put(x, y + dy, label, DIM)
    put(x + 8, y + dy, fit(value, w - 8), BRIGHT)
  end
  line(0, "Name", r.name)
  line(1, "Path", pathOf(r))
  line(2, "Type", r.excluded and "directory (other filesystem, not scanned)" or r.dir and "directory" or "file")
  line(3, "Size", short(r.size) .. " (" .. exact(r.size) .. " bytes)")
  if r.dir then line(4, "Items", exact(r.items)) end
  put(x, y + 6, "any key to close", DIM)
  anyKey()
  draw()
end

local function delete(r)
  if not r or r.up then return end
  local path = pathOf(r)
  local x, y, w = dialog(64, 7, "Delete")
  put(x, y, fit((r.dir and "Delete the directory " or "Delete the file ") .. path, w), BRIGHT)
  if r.dir then
    put(x, y + 1, fit("and the " .. exact(r.items) .. " items in it (" .. short(r.size) .. ")?", w), YELLOW)
  else
    put(x, y + 1, fit(exact(r.size) .. " bytes?", w), YELLOW)
  end
  put(x, y + 3, "y: delete   n or Esc: keep it", DIM)
  if not confirm() then
    draw()
    return
  end
  local ok
  if r.dir then ok = fs.rmtree(path) else ok = fs.remove(path) end
  if ok then
    for i, c in ipairs(cur.children) do
      if c == r then table.remove(cur.children, i) break end
    end
    cur.size = add(cur.size, -r.size)
    cur.items = cur.items - 1 - r.items
    propagate(cur, -r.size, -1 - r.items)
    rows = {}
    rebuild()
    draw()
    show("✓ Deleted " .. path, GREEN)
  elseif r.dir and fs.isdir(path) then
    -- part of it may be gone: scan it again to show what is left
    draw()
    show("✗ Could not delete everything in " .. path, RED)
  else
    draw()
    show("✗ Could not delete " .. path, RED)
  end
end

local function refresh()
  local size, items = cur.size, cur.items
  scanned, aborted = 0, false
  scanDir(cur, pathOf(cur))
  propagate(cur, cur.size - size, cur.items - items)
  rows = {}
  rebuild()
  draw()
  if aborted then
    show("Scan stopped: this directory is only partly counted", YELLOW)
    aborted = false
  end
end

local HELP = {
  {"↑ ↓ PgUp PgDn", "select"},
  {"Enter →", "open the directory"},
  {"← Backspace", "back to the parent"},
  {"s n C", "sort by size, name, items (again: reverse)"},
  {"t", "directories first, or mixed"},
  {"g", "graph, percent, both or none"},
  {"i", "details of the item"},
  {"d", "delete the item (asks first)"},
  {"r", "scan this directory again"},
  {"q Esc", "quit"},
}

local function help()
  local x, y = dialog(62, #HELP + 6, "ncdu " .. VERSION)
  for i, h in ipairs(HELP) do
    put(x, y + i - 1, h[1], YELLOW)
    put(x + 16, y + i - 1, h[2], TEXT)
  end
  put(x, y + #HELP + 1, "Flags: e empty directory, < other filesystem (-x)", DIM)
  put(x, y + #HELP + 2, "Sizes are those of the contents (apparent sizes).", DIM)
  anyKey()
  draw()
end

local function sortKey(by)
  if sortBy == by then
    desc = not desc
  else
    sortBy, desc = by, by ~= "name"
  end
  rebuild()
  header()
  list()
end

-- ---------------------------------------------------------------- the loop

local saved = term.attr()
term.showcursor(false)
term.attr(TEXT)
term.cls()

local t0 = sys.millis()
scanDir(root, rootPath)
if aborted then
  term.attr(saved)
  term.cls()
  term.showcursor(true)
  print("ncdu: scan stopped")
  return
end
rebuild()
draw()
show(string.format("Scanned %s items in %.1f s", exact(scanned), (sys.millis() - t0) / 1000), TEXT)

while true do
  local e = key.wait()
  local k
  if e.type == "char" then
    k = e.ch
  elseif e.type == "key" then
    k = e.key
    if e.ctrl and k == "c" then k = "q" end
  end
  if message and (k or (e.type == "mouse" and e.down)) then
    message = nil
    footer()
  end
  if k == "q" or k == "Q" or k == "esc" then break
  elseif k == "up" or k == "k" then sel = sel - 1
  elseif k == "down" or k == "j" then sel = sel + 1
  elseif k == "pgup" then sel = sel - listRows()
  elseif k == "pgdn" then sel = sel + listRows()
  elseif k == "home" then sel = 1
  elseif k == "end" then sel = #rows
  elseif k == "enter" or k == "right" or k == "l" then open(rows[sel])
  elseif k == "left" or k == "backspace" or k == "h" or k == "<" then back()
  elseif k == "s" then sortKey("size")
  elseif k == "n" then sortKey("name")
  elseif k == "C" then sortKey("items")
  elseif k == "t" then
    dirsFirst = not dirsFirst
    rebuild()
    show(dirsFirst and "Directories first" or "Directories and files mixed", TEXT)
  elseif k == "g" then
    graph = (graph + 1) % 4
  elseif k == "i" then info(rows[sel])
  elseif k == "d" or k == "delete" then delete(rows[sel])
  elseif k == "r" then refresh()
  elseif k == "?" then help()
  elseif e.type == "wheel" then
    sel = sel - e.n
  elseif e.type == "mouse" and e.down then
    local i = top + e.y - LIST_Y
    if e.y >= LIST_Y and e.y < LIST_Y + listRows() and rows[i] then
      if i == sel then open(rows[i]) else sel = i end
    end
  end
  list()
end

term.attr(saved)
term.cls()
term.showcursor(true)
