-- aoc: Advent of Code from the prompt.
--   aoc login [cookie | file]    keep the session cookie of adventofcode.com
--   aoc logout                   forget it
--   aoc whoami                   who the kept cookie belongs to
-- The cookie is kept in the settings (termina.store, NVS), not in a file:
-- "share on" serves the whole filesystem to the network.
--   aoc get [day] [year]         download the input, create solve.lua
--   aoc read [day] [year]        show the puzzle (part 2 once part 1 is solved)
--   aoc test [day] [year]        run solve.lua on the puzzle's example
--   aoc status [year]            your stars, day by day, in a table
--   aoc run [day] [year]         run solve.lua on lua64 (64-bit integers)
--   aoc submit <day> <1|2> <answer> [year]
-- Day and year default to today's puzzle in December, and to the last one
-- fetched otherwise. Each day lives in /aoc/<year>/dayNN/.
--
-- Requests go to adventofcode.com only, with the certificate checked, and
-- carry the session cookie and a User-Agent naming this tool, as the site
-- asks of automated clients. Inputs are downloaded once and kept; answers
-- already tried are never sent again.
local net, store, sys, term = termina.net, termina.store, termina.sys, termina.term

local SITE = "https://adventofcode.com"
local AGENT = "termina-aoc/1.0 (+https://github.com/bjorand/termina-packages/tree/main/packages/aoc)"
local ROOT = "/aoc"
local KEY = "aoc.session"   -- termina.store (15 characters at most)
local LAST = "aoc.last"     -- "year day" of the last puzzle used

-- ------------------------------------------------------------------ helpers

local function fail(msg)
  io.stderr:write("aoc: ", msg, "\n")
  os.exit(1)
end

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close() return true end
  return false
end

local function readFile(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

local function writeFile(path, s)
  local f = assert(io.open(path, "w"))
  f:write(s)
  f:close()
end

local function mkdirs(path)
  local fs = termina.fs
  local at = ""
  for part in path:gmatch("[^/]+") do
    at = at .. "/" .. part
    if not fs.exists(at) then fs.mkdir(at) end
  end
end

local function dayDir(year, day)
  return string.format("%s/%d/day%02d", ROOT, year, day)
end

-- Days since 1970-01-01 of a date (proleptic Gregorian), for UTC times
-- without os.time, whose result depends on the time zone.
local function daysFromCivil(y, m, d)
  y = m <= 2 and y - 1 or y
  local era = (y >= 0 and y or y - 399) // 400
  local yoe = y - era * 400
  local doy = (153 * (m + (m > 2 and -3 or 9)) + 2) // 5 + d - 1
  local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
  return era * 146097 + doe - 719468
end

-- Puzzle day D unlocks at midnight in New York (UTC-5 in December): 05:00 UTC.
local function unlockTime(year, day)
  return daysFromCivil(year, 12, day) * 86400 + 5 * 3600
end

-- Now in UTC seconds, or nil while the clock is not set.
local function now()
  local t = sys.epoch()
  return t
end

-- Today's puzzle in New York, if it is December there.
local function today()
  local t = now()
  if not t then return nil end
  local ny = os.date("!*t", t - 5 * 3600)
  return ny.year, ny.month, ny.day
end

-- year, day from the arguments (strings, may be nil); the defaults are
-- today's puzzle in December, else the last one used.
local function pick(dayArg, yearArg)
  local day, year = tonumber(dayArg), tonumber(yearArg)
  if dayArg and not day then fail("not a day: " .. dayArg) end
  if yearArg and not year then fail("not a year: " .. yearArg) end
  local ly, ld = (store.get(LAST) or ""):match("^(%d+) (%d+)$")
  local ty, tm, td = today()
  if not year then
    if day and ty then year = tm == 12 and ty or ty - 1
    elseif tm == 12 then year = ty
    elseif ly then year = tonumber(ly)
    elseif ty then year = ty - 1 end
  end
  if not day then
    if tm == 12 and year == ty then day = td
    elseif ly and tonumber(ly) == year then day = tonumber(ld) end
  end
  if not year or not day then fail("which day? aoc help") end
  if day < 1 or day > 25 then fail("days go from 1 to 25") end
  store.set(LAST, year .. " " .. day)
  return year, day
end

-- ------------------------------------------------------------------ network

local function session()
  local s = store.get(KEY)
  if not s or s == "" then fail("not logged in: aoc login (see aoc help)") end
  return s
end

-- GET or POST on the site -> code, body. form: fields, already encoded.
-- cookie: the session to send; false for none (public pages), nil for the
-- one kept by aoc login.
local function request(path, form, cookie)
  local parts = {}
  if cookie == nil then cookie = session() end
  local headers = { ["User-Agent"] = AGENT, ["Cookie"] = cookie and "session=" .. cookie or nil }
  local req = { url = SITE .. path, headers = headers, verify = true,
                sink = function(chunk) parts[#parts + 1] = chunk end }
  if form then
    req.method = "POST"
    req.body = form
    headers["Content-Type"] = "application/x-www-form-urlencoded"
  end
  sys.yield()
  local code, err = net.request(req)
  if not code then fail(err) end
  -- The site answers an unknown session cookie with an error 500.
  if code == 500 and cookie then fail("adventofcode.com refused the session cookie: aoc login again") end
  return code, table.concat(parts)
end

local function urlencode(s)
  return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- ------------------------------------------------------------------ HTML

local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'", nbsp = " " }

local function entities(s)
  return (s:gsub("&(#?x?)(%w+);", function(kind, name)
    if kind == "#" then return utf8.char(tonumber(name)) end
    if kind == "#x" then return utf8.char(tonumber(name, 16)) end
    return ENTITIES[name]
  end))
end

-- Words of text wrapped at width columns, after indent.
local function wrap(text, width, indent, out)
  local line = indent
  for word in text:gmatch("%S+") do
    if #line > #indent and #line + 1 + utf8.len(word) > width then
      out[#out + 1] = line
      line = indent .. word
    elseif #line > #indent then
      line = line .. " " .. word
    else
      line = line .. word
    end
  end
  if #line > #indent then out[#out + 1] = line end
end

-- The puzzle text of a day's page: its <article> blocks and the "Your
-- puzzle answer was" lines, as plain text wrapped at width.
local function puzzleText(html, width)
  local out = {}
  local main = html:match("<main>(.*)</main>") or html
  main = main:gsub("<script.-</script>", "")
  -- Only the puzzle: its articles and the answers already given.
  local keep, at = {}, 1
  while true do
    local a = main:find("<article", at, true)
    local b = main:find("<p>Your puzzle answer", at, true)
    local s = (a and b) and math.min(a, b) or a or b
    if not s then break end
    local close = s == a and "</article>" or "</p>"
    local e = main:find(close, s, true)
    if not e then break end
    keep[#keep + 1] = main:sub(s, e + #close - 1)
    at = e + #close
  end
  if #keep > 0 then main = table.concat(keep, "\n") end
  -- Blocks in order: h2, p, pre, li.
  local pos = 1
  while true do
    local s, e, tag = main:find("<(%a%w*)[^>]*>", pos)
    if not s then break end
    tag = tag:lower()
    if tag == "pre" or tag == "h2" or tag == "p" or tag == "li" then
      local close = main:find("</" .. tag .. ">", e + 1, true)
      if not close then break end
      local inner = main:sub(e + 1, close - 1)
      if tag == "pre" then
        local text = entities(inner:gsub("<[^>]*>", ""))
        for l in (text:gsub("\n$", "") .. "\n"):gmatch("(.-)\n") do out[#out + 1] = "    " .. l end
        out[#out + 1] = ""
      else
        local text = entities((inner:gsub("<[^>]*>", "")))
        if tag == "h2" then
          out[#out + 1] = text
        elseif tag == "li" then
          wrap(text, width, "  - ", out)
          if main:find("^%s*</ul>", close + 5) then out[#out + 1] = "" end
        else
          wrap(text, width, "", out)
          out[#out + 1] = ""
        end
      end
      pos = close + #tag + 3
    else
      pos = e + 1
    end
  end
  return table.concat(out, "\n") .. "\n"
end

-- The example of each part of a day's page: { [1] = {input=, answer=},
-- [2] = ... }. A part's example is the first <pre><code> block of its
-- article and its answer the last highlighted <code><em> in it, as the
-- puzzles usually go. Part 2 often has no block of its own: then it has an
-- answer and no input, and is tested on the input of part 1.
local function examples(html)
  local parts = {}
  for article in html:gmatch("<article.-</article>") do
    local ex = {}
    local pre = article:match("<pre><code>(.-)</code></pre>")
    if pre then ex.input = entities((pre:gsub("<[^>]*>", ""))) end
    for a in article:gmatch("<code><em>(.-)</em></code>") do ex.answer = a end
    for a in article:gmatch("<em><code>(.-)</code></em>") do ex.answer = ex.answer or a end
    if ex.answer then ex.answer = entities((ex.answer:gsub("<[^>]*>", ""))) end
    parts[#parts + 1] = ex
  end
  return parts
end

-- Writes the examples of a day's page next to its input, without touching
-- what is already there (you can fix a wrong guess by editing the files):
-- example.txt, example2.txt when part 2 has its own, and expected.txt with
-- one "<part> <answer>" line per part. Returns the number of parts found.
local function saveExamples(dir, html)
  local parts = examples(html)
  local p1, p2 = parts[1], parts[2]
  if p1 and p1.input and not exists(dir .. "/example.txt") then
    writeFile(dir .. "/example.txt", p1.input)
  end
  if p2 and p2.input and not exists(dir .. "/example2.txt") then
    writeFile(dir .. "/example2.txt", p2.input)
  end
  local expected, changed = {}, false
  for line in (readFile(dir .. "/expected.txt") or ""):gmatch("[^\n]+") do
    local part, answer = line:match("^(%d)%s+(.-)%s*$")
    if part then expected[tonumber(part)] = answer end
  end
  for part = 1, 2 do
    if parts[part] and parts[part].answer and not expected[part] then
      expected[part] = parts[part].answer
      changed = true
    end
  end
  if changed then
    local out = {}
    for part = 1, 2 do
      if expected[part] then out[#out + 1] = part .. " " .. expected[part] end
    end
    writeFile(dir .. "/expected.txt", table.concat(out, "\n") .. "\n")
  end
  return #parts
end

-- The message of a page answering a submission, as plain text.
local function articleText(html)
  local a = html:match("<article>(.-)</article>") or html
  return entities((a:gsub("<[^>]*>", ""))):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
end

-- ------------------------------------------------------------------ commands

local TEMPLATE = [[
-- Advent of Code %d, day %d. Try it on the example with "aoc test %d %d",
-- then on your input with "aoc run %d %d" (lua64: 64-bit integers).
-- Keep the "part N:" lines: aoc test reads the answers from them.
local u = require "aoc.util"

local lines = u.lines(arg[1] or "input.txt")

local function part1()
  local total = 0
  for _, line in ipairs(lines) do
    for _, n in ipairs(u.ints(line)) do total = total + n end
  end
  return total
end

local function part2()
  return nil
end

print("part 1:", part1())
print("part 2:", part2())
]]

local function cmdLogin(arg1)
  local cookie = arg1
  if cookie and exists(cookie) then cookie = readFile(cookie) end
  if not cookie then
    local clip = sys.clipboard and sys.clipboard() or ""
    if clip:match("^%s*%x+%s*$") and #clip:match("%x+") >= 64 then
      cookie = clip
      print("Using the session cookie from the clipboard.")
    elseif exists(ROOT .. "/session.txt") then
      cookie = readFile(ROOT .. "/session.txt")
      print("Using " .. ROOT .. "/session.txt.")
    else
      print("Paste or type the 'session' cookie of adventofcode.com:")
      cookie = io.read("l")
    end
  end
  cookie = (cookie or ""):gsub("^%s*session=", ""):match("^%s*(%x+)%s*$")
  if not cookie then fail("that does not look like a session cookie (hexadecimal digits)") end
  local _, body = request("/", nil, cookie)
  local user = body:match('<div class="user">(.-)<')
  if not user then fail("adventofcode.com did not accept this cookie (expired?)") end
  store.set(KEY, cookie)
  print("Logged in as " .. entities(user):gsub("%s+$", "") .. ".")
  if exists(ROOT .. "/session.txt") then
    os.remove(ROOT .. "/session.txt")
    print("Removed " .. ROOT .. "/session.txt: the cookie is now kept in the settings.")
  end
end

-- Who the kept session cookie belongs to, asked to the site.
local function cmdWhoami()
  local s = store.get(KEY)
  if not s or s == "" then
    print("Not logged in: aoc login (see aoc help)")
    os.exit(1)
  end
  local _, body = request("/", nil, s)
  local name, stars = require("aoc.calendar").user(body)
  if not name then fail("adventofcode.com did not accept the session cookie: aoc login again") end
  print(string.format("Logged in as %s (%d stars in all).", name, stars))
end

local function cmdLogout()
  store.set(KEY, "")
  print("Session cookie forgotten.")
end

local function cmdGet(d, y)
  local year, day = pick(d, y)
  local t = now()
  if not t then fail("the clock is not set yet (network time)") end
  local wait = unlockTime(year, day) - t
  if wait > 0 then
    fail(string.format("day %d unlocks in %dh%02dm", day, wait // 3600, wait % 3600 // 60))
  end
  local dir = dayDir(year, day)
  mkdirs(dir)
  local input = dir .. "/input.txt"
  if exists(input) then
    print("Input already here: " .. input)
  else
    local code, body = request(string.format("/%d/day/%d/input", year, day))
    if code ~= 200 then fail("HTTP " .. code .. ": " .. body:sub(1, 200):gsub("%s+$", "")) end
    writeFile(input, body)
    local n = select(2, body:gsub("\n", ""))
    print(string.format("Input saved: %s (%d lines, %d bytes)", input, n, #body))
  end
  if not exists(dir .. "/expected.txt") then
    local code, body = request(string.format("/%d/day/%d", year, day))
    if code == 200 and saveExamples(dir, body) > 0 and exists(dir .. "/expected.txt") then
      print("Example saved: " .. dir .. "/example.txt, expected.txt (aoc test)")
    end
  end
  local solve = dir .. "/solve.lua"
  if not exists(solve) then
    writeFile(solve, string.format(TEMPLATE, year, day, day, year, day, year))
    print("Created " .. solve)
  end
end

local function cmdRead(d, y)
  local year, day = pick(d, y)
  -- Public without a session: then only part 1 shows.
  local s = store.get(KEY)
  local code, body = request(string.format("/%d/day/%d", year, day), nil, s ~= "" and s or false)
  if code == 404 then fail("day " .. day .. " of " .. year .. " is not unlocked") end
  if code ~= 200 then fail("HTTP " .. code) end
  local dir = dayDir(year, day)
  mkdirs(dir)
  local width = math.min((term.cols and term.cols() or 80) - 1, 100)
  local file = dir .. "/puzzle.txt"
  writeFile(file, puzzleText(body, width))
  saveExamples(dir, body)
  require("aoc.reader").show(body, { year = year, day = day })
end

-- What happened on a day here: input fetched, answers tried and how many
-- were wrong, from the files of /aoc/<year>/dayNN/.
local function localState(year, day)
  local dir = dayDir(year, day)
  local tried, wrong = 0, 0
  for line in (readFile(dir .. "/answers.txt") or ""):gmatch("[^\n]+") do
    tried = tried + 1
    if line:find(" wrong") then wrong = wrong + 1 end
  end
  return exists(dir .. "/input.txt"), tried, wrong
end

-- The year at a glance: one line per day, with your stars.
local function cmdStatus(y)
  local year = tonumber(y)
  if y and not year then fail("not a year: " .. y) end
  if not year then
    local ty, tm = today()
    local ly = (store.get(LAST) or ""):match("^(%d+) ")
    year = (tm == 12 and ty) or tonumber(ly) or (ty and ty - 1)
    if not year then fail("which year? aoc status <year>") end
  end
  local s = store.get(KEY)
  local code, body = request("/" .. year, nil, s ~= "" and s or false)
  if code == 404 then fail(year .. " has no calendar yet") end
  if code ~= 200 then fail("HTTP " .. code) end
  local calendar = require "aoc.calendar"
  local days, last = calendar.days(body)
  if last == 0 then fail("no calendar found on the page of " .. year) end
  local name, total = calendar.user(body)

  local YELLOW, GRAY, RESET = "\27[93m", "\27[90m", "\27[0m"
  local stars = 0
  for _, n in pairs(days) do stars = stars + n end
  if name then
    print(string.format("Advent of Code %d: %s%d/%d stars%s  (%s, %d in all)",
                        year, YELLOW, stars, 2 * last, RESET, name, total))
  else
    print(string.format("Advent of Code %d: not logged in (aoc login)", year))
  end
  print()
  print("Day  Stars  Input  Answers")
  for day = 1, last do
    local n = days[day]
    local input, tried, wrong = localState(year, day)
    local starCol
    if not n then starCol = GRAY .. "locked" .. RESET
    elseif n == 0 then starCol = GRAY .. "--    " .. RESET
    else starCol = YELLOW .. string.rep("*", n) .. string.rep(" ", 6 - n) .. RESET end
    local answers = ""
    if tried > 0 then
      answers = tried .. " sent" .. (wrong > 0 and string.format(", %d wrong", wrong) or "")
    end
    print(string.format("%3d  %s %-5s  %s", day, starCol, input and "yes" or (n and "-" or ""), answers))
  end
end

local function cmdRun(d, y)
  local year, day = pick(d, y)
  local dir = dayDir(year, day)
  if not exists(dir .. "/solve.lua") then fail("no " .. dir .. "/solve.lua: aoc get " .. day .. " " .. year) end
  if not exists(dir .. "/input.txt") then fail("no input: aoc get " .. day .. " " .. year) end
  local t0 = os.time()
  local ok = os.execute(string.format("lua64 %s/solve.lua %s/input.txt", dir, dir))
  if ok then
    print(string.format("(%ds) To submit: aoc submit %d <1|2> <answer> %d", os.time() - t0, day, year))
  end
end

-- Runs solve.lua on a file -> its output and the answers it printed
-- ("part 1: <answer>" lines, as the template prints them).
local function solveOn(dir, input)
  local p = io.popen(string.format("lua64 %s/solve.lua %s", dir, input))
  local out = p:read("a")
  local ok = p:close()
  local answers = {}
  for part, value in out:gmatch("part (%d):%s*([^\n]-)%s*\n") do
    answers[tonumber(part)] = value
  end
  return ok, out, answers
end

-- Runs solve.lua on the example of the puzzle and checks its answers
-- against expected.txt.
local function cmdTest(d, y)
  local year, day = pick(d, y)
  local dir = dayDir(year, day)
  if not exists(dir .. "/solve.lua") then fail("no " .. dir .. "/solve.lua: aoc get " .. day .. " " .. year) end
  if not exists(dir .. "/expected.txt") then
    -- Made by aoc get or aoc read; fetch the page if neither ran yet.
    local s = store.get(KEY)
    local code, body = request(string.format("/%d/day/%d", year, day), nil, s ~= "" and s or false)
    if code == 200 then saveExamples(dir, body) end
  end
  local expected = {}
  for line in (readFile(dir .. "/expected.txt") or ""):gmatch("[^\n]+") do
    local part, answer = line:match("^(%d)%s+(.-)%s*$")
    if part then expected[tonumber(part)] = answer end
  end
  if not exists(dir .. "/example.txt") or not next(expected) then
    fail("no example found on the puzzle page: write " .. dir ..
         "/example.txt and expected.txt (lines \"1 <answer>\", \"2 <answer>\")")
  end
  local GREEN, RED, GRAY, RESET = "\27[92m", "\27[91m", "\27[90m", "\27[0m"
  local results, failed = {}, false
  local ok, out, answers = solveOn(dir, dir .. "/example.txt")
  io.write(out)
  if not ok then os.exit(1) end
  results[1], results[2] = answers[1], answers[2]
  if expected[2] and exists(dir .. "/example2.txt") then
    print("-- part 2 on example2.txt")
    ok, out, answers = solveOn(dir, dir .. "/example2.txt")
    io.write(out)
    if not ok then os.exit(1) end
    results[2] = answers[2]
  end
  print()
  for part = 1, 2 do
    local want, got = expected[part], results[part]
    if want then
      if got == nil or got == "nil" then
        print(string.format("part %d: %snot done%s (expected %s)", part, GRAY, RESET, want))
      elseif got == want then
        print(string.format("part %d: %sOK%s  %s", part, GREEN, RESET, got))
      else
        failed = true
        print(string.format("part %d: %sFAIL%s got %s, expected %s", part, RED, RESET, got, want))
      end
    end
  end
  if failed then os.exit(1) end
  print(string.format("Now the real input: aoc run %d %d", day, year))
end

local function cmdSubmit(d, level, answer, y)
  if not d or not level or not answer then fail("usage: aoc submit <day> <1|2> <answer> [year]") end
  if level ~= "1" and level ~= "2" then fail("the part is 1 or 2") end
  local year, day = pick(d, y)
  local dir = dayDir(year, day)
  mkdirs(dir)
  local log = dir .. "/answers.txt"
  for line in (readFile(log) or ""):gmatch("[^\n]+") do
    local l, a, verdict = line:match("^(%d) (%S+) (.*)$")
    if l == level and a == answer then
      fail("already tried for part " .. level .. ": " .. verdict)
    end
  end
  local code, body = request(string.format("/%d/day/%d/answer", year, day),
                             "level=" .. level .. "&answer=" .. urlencode(answer))
  if code ~= 200 then fail("HTTP " .. code) end
  local msg = articleText(body)
  local verdict
  if msg:find("That's the right answer") then
    verdict = "right"
  elseif msg:find("not the right answer") then
    verdict = "wrong"
    if msg:find("too high") then verdict = "wrong (too high)"
    elseif msg:find("too low") then verdict = "wrong (too low)" end
  elseif msg:find("answer too recently") then
    print(msg:match("You have [^.]*%.") or msg)
    os.exit(1)
  elseif msg:find("right level") then
    print("Part " .. level .. " is already solved, or not unlocked yet.")
    os.exit(1)
  else
    print(msg)
    os.exit(1)
  end
  local f = io.open(log, "a")
  f:write(level, " ", answer, " ", verdict, "\n")
  f:close()
  if verdict == "right" then
    print("* Right answer! *" .. (level == "1" and "  Part 2: aoc read" or ""))
  else
    print(verdict:sub(1, 1):upper() .. verdict:sub(2) .. ". " .. (msg:match("[Pp]lease wait [^.]*%.") or ""))
  end
end

local HELP = [[
aoc: Advent of Code from the prompt
  aoc login [cookie | file]   keep your adventofcode.com session cookie
  aoc logout                  forget it
  aoc whoami                  who you are logged in as
  aoc get [day] [year]        download the input, create solve.lua
  aoc read [day] [year]       read the puzzle, full screen (q quits)
  aoc test [day] [year]       run solve.lua on the example, check its answers
  aoc status [year]           your stars, day by day
  aoc run [day] [year]        run solve.lua on lua64 (64-bit integers)
  aoc submit <day> <1|2> <answer> [year]
Files: /aoc/<year>/dayNN/ (input.txt, solve.lua, puzzle.txt, answers.txt,
example.txt, example2.txt and expected.txt: fix them if the guess is wrong)

Logging in: adventofcode.com signs you in through GitHub, Google or
Reddit, which TERMINA cannot do. Sign in on a computer, open the browser's
developer tools (F12), then Storage (Firefox) or Application (Chrome) >
Cookies > adventofcode.com, and copy the value of "session". Then on
TERMINA: "aoc login <value>", or upload it as /aoc/session.txt with
"share on" and run "aoc login". It lasts about a month.]]

local cmd = arg[1]
if cmd == "login" then cmdLogin(arg[2])
elseif cmd == "logout" then cmdLogout()
elseif cmd == "whoami" then cmdWhoami()
elseif cmd == "get" then cmdGet(arg[2], arg[3])
elseif cmd == "read" then cmdRead(arg[2], arg[3])
elseif cmd == "status" then cmdStatus(arg[2])
elseif cmd == "run" then cmdRun(arg[2], arg[3])
elseif cmd == "test" then cmdTest(arg[2], arg[3])
elseif cmd == "submit" then cmdSubmit(arg[2], arg[3], arg[4], arg[5])
else
  print(HELP)
  if cmd and cmd ~= "help" then os.exit(1) end
end
