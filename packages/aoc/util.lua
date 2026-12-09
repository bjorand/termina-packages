-- aoc.util: helpers for puzzle solutions, local u = require "aoc.util".
-- Meant for lua64 (64-bit integers), but runs on the 32-bit lua too.
local M = {}

-- Lines of a file, without line ends; the last empty line dropped.
function M.lines(path)
  local f = assert(io.open(path, "r"))
  local text = f:read("a")
  f:close()
  local t = {}
  for line in (text:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do t[#t + 1] = line end
  if t[#t] == "" then t[#t] = nil end
  return t
end

-- Whole text of a file, without the final line end.
function M.read(path)
  local f = assert(io.open(path, "r"))
  local text = f:read("a"):gsub("\r", ""):gsub("\n$", "")
  f:close()
  return text
end

-- Paragraphs of a text (blocks separated by empty lines), each a list of lines.
function M.blocks(text)
  local out, cur = {}, {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line == "" then
      if #cur > 0 then out[#out + 1] = cur end
      cur = {}
    else
      cur[#cur + 1] = line
    end
  end
  if #cur > 0 then out[#out + 1] = cur end
  return out
end

-- Signed integers found in a string: "x=-3, y=12" -> {-3, 12}.
function M.ints(s)
  local t = {}
  for n in s:gmatch("%-?%d+") do t[#t + 1] = math.tointeger(tonumber(n)) or tonumber(n) end
  return t
end

-- Pieces of s between separators (a plain string, not a pattern).
function M.split(s, sep)
  local t, from = {}, 1
  sep = sep or " "
  while true do
    local a, b = s:find(sep, from, true)
    if not a then t[#t + 1] = s:sub(from) break end
    t[#t + 1] = s:sub(from, a - 1)
    from = b + 1
  end
  return t
end

-- Characters of a string as a list.
function M.chars(s)
  local t = {}
  for i = 1, #s do t[i] = s:sub(i, i) end
  return t
end

-- Grid of characters: g[r][c], g.h rows, g.w columns, from a list of lines.
-- g:get(r, c) is nil outside; g:find(ch) -> r, c of the first ch.
local Grid = {}
Grid.__index = Grid

function M.grid(lines)
  local g = setmetatable({ h = #lines, w = #(lines[1] or "") }, Grid)
  for r, line in ipairs(lines) do g[r] = M.chars(line) end
  return g
end

function Grid:get(r, c)
  local row = self[r]
  return row and row[c]
end

function Grid:find(ch)
  for r = 1, self.h do
    for c = 1, self.w do
      if self[r][c] == ch then return r, c end
    end
  end
end

function Grid:print()
  for r = 1, self.h do print(table.concat(self[r])) end
end

-- The 4 and 8 neighbour directions, as {dr, dc}.
M.DIR4 = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
M.DIR8 = { { -1, -1 }, { -1, 0 }, { -1, 1 }, { 0, -1 }, { 0, 1 }, { 1, -1 }, { 1, 0 }, { 1, 1 } }

-- One integer for a position, as a table key (|r|, |c| < 2^20).
function M.key(r, c) return (r + 0x80000) * 0x100000 + (c + 0x80000) end
function M.unkey(k) return k // 0x100000 - 0x80000, k % 0x100000 - 0x80000 end

-- Binary min-heap of (priority, value): h:push(p, v), h:pop() -> p, v.
local Heap = {}
Heap.__index = Heap

function M.heap() return setmetatable({ n = 0, p = {}, v = {} }, Heap) end

function Heap:push(prio, value)
  local p, v = self.p, self.v
  local i = self.n + 1
  self.n = i
  while i > 1 do
    local parent = i // 2
    if p[parent] <= prio then break end
    p[i], v[i] = p[parent], v[parent]
    i = parent
  end
  p[i], v[i] = prio, value
end

function Heap:pop()
  local n = self.n
  if n == 0 then return nil end
  local p, v = self.p, self.v
  local topP, topV = p[1], v[1]
  local lastP, lastV = p[n], v[n]
  p[n], v[n] = nil, nil
  n = n - 1
  self.n = n
  local i = 1
  while true do
    local child = i * 2
    if child > n then break end
    if child < n and p[child + 1] < p[child] then child = child + 1 end
    if lastP <= p[child] then break end
    p[i], v[i] = p[child], v[child]
    i = child
  end
  if n > 0 then p[i], v[i] = lastP, lastV end
  return topP, topV
end

function Heap:empty() return self.n == 0 end

function M.gcd(a, b)
  while b ~= 0 do a, b = b, a % b end
  return a < 0 and -a or a
end

function M.lcm(a, b) return a // M.gcd(a, b) * b end

-- f memoized on its arguments (numbers or strings, joined into one key).
function M.memo(f)
  local cache = {}
  return function(...)
    local k = table.concat({ ... }, ",")
    local v = cache[k]
    if v == nil then
      v = f(...)
      cache[k] = v
    end
    return v
  end
end

function M.sum(t)
  local s = 0
  for _, x in ipairs(t) do s = s + x end
  return s
end

function M.map(t, f)
  local out = {}
  for i, x in ipairs(t) do out[i] = f(x) end
  return out
end

-- Number of keys of a table.
function M.count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

return M
