-- The nyancat tune: an original 8-bar chiptune loop (D, A, Bm, G) for the
-- four voices of the sound card, played ahead of time by the sequencer
-- (synth.at), so that drawing never makes it stumble.
local M = {}

local STEP = 100   -- ms per 16th note: 150 BPM
local AHEAD = 400  -- ms of music queued ahead

-- One token per 16th: a note, "-" holds the previous one, "_" is a rest.
local LEAD = table.concat({
  "F#5 - A5 - D6 - A5 - B5 A5 F#5 - E5 - D5 -",
  "E5 - A5 - C#6 - A5 - B5 - A5 - E5 - C#5 -",
  "D5 - F#5 - B5 - F#5 - A5 B5 A5 F#5 D5 - F#5 -",
  "G5 - B5 - D6 - B5 - A5 - G5 - F#5 - E5 -",
  "D6 - - C#6 D6 - A5 - F#5 - A5 - D6 - E6 -",
  "C#6 - - B5 A5 - E5 - C#5 - E5 - A5 - B5 -",
  "B5 - A5 - F#5 - D5 - F#5 - B5 - D6 - C#6 -",
  "B5 - G5 - D5 - G5 - A5 - C#6 - E6 - - -",
}, " ")

-- One chord per half bar: root, third, fifth (octave 3 for the bass).
local CHORDS = {
  {"D", "F#", "A"}, {"D", "F#", "A"}, {"A", "C#", "E"}, {"A", "C#", "E"},
  {"B", "D", "F#"}, {"B", "D", "F#"}, {"G", "B", "D"}, {"G", "B", "D"},
  {"D", "F#", "A"}, {"D", "F#", "A"}, {"A", "C#", "E"}, {"A", "C#", "E"},
  {"B", "D", "F#"}, {"B", "D", "F#"}, {"G", "B", "D"}, {"A", "C#", "E"},
}

local SEMI = {C = 0, ["C#"] = 1, D = 2, ["D#"] = 3, E = 4, F = 5, ["F#"] = 6, G = 7,
              ["G#"] = 8, A = 9, ["A#"] = 10, B = 11}

local function hz(name, octave)
  if not octave then name, octave = name:match("^(%u#?)(%d)$") end
  local n = SEMI[name] + (tonumber(octave) + 1) * 12  -- MIDI number
  return math.floor(440 * 2 ^ ((n - 69) / 12) + 0.5)
end

-- The lead as {step, hz, steps}.
local function parseLead()
  local notes, steps = {}, 0
  for tok in LEAD:gmatch("%S+") do
    if tok == "-" then
      if #notes > 0 then notes[#notes][3] = notes[#notes][3] + 1 end
    elseif tok == "_" then
      notes[#notes + 1] = {steps, 0, 1}
    else
      notes[#notes + 1] = {steps, hz(tok), 1}
    end
    steps = steps + 1
  end
  return notes, steps
end

local lead, LOOP = parseLead()

-- Every event of the loop, sorted by step: {step, voice, hz, ms}.
local function build()
  local ev = {}
  local function add(step, v, f, ms) ev[#ev + 1] = {step, v, f, ms} end
  for _, n in ipairs(lead) do
    if n[2] > 0 then add(n[1], 1, n[2], n[3] * STEP - 20) end
  end
  for half, ch in ipairs(CHORDS) do
    local s0 = (half - 1) * 8
    -- Bass: the root bouncing between two octaves, in 8ths.
    for k = 0, 3 do add(s0 + k * 2, 2, hz(ch[1], k % 2 == 0 and 2 or 3), STEP * 2 - 30) end
    -- Arpeggio: the chord tones in 16ths, quiet, under the lead.
    local arp = {ch[1], ch[2], ch[3], ch[2]}
    for k = 0, 7 do add(s0 + k, 3, hz(arp[k % 4 + 1], 4), STEP - 30) end
    -- Drums: a hat on the off-beats, a snare on beats 2 and 4.
    for k = 0, 3 do
      local s = s0 + k * 2
      if k % 2 == 1 then add(s, 4, 1800, 90) end
      add(s + 1, 4, 7000, 25)
    end
  end
  table.sort(ev, function(a, b) return a[1] < b[1] end)
  return ev
end

local events = build()

-- Starts the tune; returns a player with tick() and stop(), or nil without
-- a sound card.
function M.start(synth, millis)
  if not (synth and synth.present and synth.present() and synth.at) then return nil end
  synth.master(12)
  synth.voice(1, {wave = "pulse", duty = 64, vol = 11, attack = 0, decay = 4, sustain = 10, release = 2})
  synth.voice(2, {wave = "triangle", vol = 15, attack = 0, decay = 3, sustain = 12, release = 1})
  synth.voice(3, {wave = "pulse", duty = 32, vol = 4, attack = 0, decay = 2, sustain = 6, release = 1})
  synth.voice(4, {wave = "noise", vol = 7, attack = 0, decay = 2, sustain = 0, release = 1})
  local p = {t0 = millis() + 100, i = 1, loop = 0}

  -- Queues the events due within AHEAD ms.
  function p.tick()
    local now = millis()
    -- Held up past the queued music (a long pause): start the loop again
    -- rather than rushing the missed notes.
    local function at(e) return p.t0 + (p.loop * LOOP + e[1]) * STEP end
    if at(events[p.i]) < now - STEP then
      p.t0, p.i, p.loop = now + 100, 1, 0
    end
    while at(events[p.i]) < now + AHEAD do
      local e = events[p.i]
      if not synth.at(at(e), "note", e[2], e[3], e[4]) then return end  -- queue full
      p.i = p.i + 1
      if p.i > #events then p.i, p.loop = 1, p.loop + 1 end
    end
  end

  function p.stop()
    synth.clear()
    synth.off()
  end

  return p
end

return M
