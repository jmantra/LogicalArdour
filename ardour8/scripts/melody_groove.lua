ardour {
	["type"] = "EditorAction",
	name = "Melody Groove",
	author = "Justin Ehrlichman",
	description = [[
Shapes a generated melody MIDI region: complexity, intensity, fills, swing, feel, dynamics, humanize, and half-time or double-time.
Assign this script to Lua action slot 18. The Instrument script calls that slot when one MIDI region is selected.
]]
}

function factory()
MelodyGroove = {}

MelodyGroove.defaults = {
	complexity = 50,
	intensity = 50,
	fill_amount = 0,
	fill_complexity = 50,
	swing = 0,
	swing_grid = "eighth",
	feel = 50,
	humanize = 0,
	dynamics = 50,
	tempo = "straight",
}

MelodyGroove.KEY_PITCH = {
	C = 0, ["C#"] = 1, Db = 1, D = 2, ["D#"] = 3, Eb = 3,
	E = 4, F = 5, ["F#"] = 6, Gb = 6, G = 7, ["G#"] = 8, Ab = 8,
	A = 9, ["A#"] = 10, Bb = 10, B = 11,
}

local SCALE_STEPS = {
	major = {0, 2, 4, 5, 7, 9, 11},
	minor = {0, 2, 3, 5, 7, 8, 10},
}

local function copy_settings(settings)
	local values = {}
	for key, fallback in pairs(MelodyGroove.defaults) do
		values[key] = fallback
	end
	if settings then
		for key, fallback in pairs(MelodyGroove.defaults) do
			if settings[key] ~= nil then
				values[key] = settings[key]
			else
				values[key] = fallback
			end
		end
	end
	return values
end

local function clone_note(note, time, length)
	return {
		channel = note.channel or 0,
		time = time or note.time or 0,
		length = length or note.length or 0,
		pitch = note.pitch or 60,
		velocity = note.velocity or 80,
	}
end

local function copy_notes(notes)
	local copied = {}
	for index, note in ipairs(notes or {}) do
		copied[index] = clone_note(note)
	end
	return copied
end

local function sort_notes(notes)
	table.sort(notes, function(a, b)
		if a.time == b.time then
			if a.pitch == b.pitch then
				return a.velocity < b.velocity
			end
			return a.pitch < b.pitch
		end
		return a.time < b.time
	end)
	return notes
end

local function clamp(value, low, high)
	if value < low then
		return low
	end
	if value > high then
		return high
	end
	return value
end

local function round_int(value)
	return math.floor((tonumber(value) or 0) + 0.5)
end

local function slider_value(value, fallback)
	local number = tonumber(value)
	if not number then
		return fallback
	end
	return clamp(round_int(number), 0, 100)
end

function MelodyGroove.normalize_tempo(value)
	if value == "half" or value == "Half-time" or value == 2 then
		return "half"
	end
	if value == "double" or value == "Double-time" or value == 3 then
		return "double"
	end
	if value == "automatic" or value == "Automatic" or value == 4 then
		return "automatic"
	end
	return "straight"
end

function MelodyGroove.normalize_grid(value)
	if value == "sixteenth" or value == "Sixteenth notes" or value == 2 then
		return "sixteenth"
	end
	return "eighth"
end

function MelodyGroove.normalize_action(value)
	if value == "reset" or value == "Reset to the generated melody" then
		return "reset"
	end
	if value == "shape" or value == "Shape the melody" then
		return "shape"
	end
	return nil
end

function MelodyGroove.prepare_settings(settings)
	local values = copy_settings(settings)
	values.complexity = slider_value(values.complexity, 50)
	values.intensity = slider_value(values.intensity, 50)
	values.fill_amount = slider_value(values.fill_amount, 0)
	values.fill_complexity = slider_value(values.fill_complexity, 50)
	values.swing = slider_value(values.swing, 0)
	values.feel = slider_value(values.feel, 50)
	values.humanize = slider_value(values.humanize, 0)
	values.dynamics = slider_value(values.dynamics, 50)
	values.swing_grid = MelodyGroove.normalize_grid(values.swing_grid)
	values.tempo = MelodyGroove.normalize_tempo(values.tempo)
	return values
end

function MelodyGroove.settings_are_neutral(settings)
	local values = MelodyGroove.prepare_settings(settings)
	for key, fallback in pairs(MelodyGroove.defaults) do
		if values[key] ~= fallback then
			return false
		end
	end
	return true
end

function MelodyGroove.parse_region_name(name)
	if type(name) ~= "string" then
		return nil
	end
	local trimmed = name:gsub("^%s+", ""):gsub("%s+$", "")
	local genre, key, scale = trimmed:match("^(.+) ([A-G][#b]?) (%a+)$")
	if scale ~= "major" and scale ~= "minor" then
		return nil
	end
	if not genre or not MelodyGroove.KEY_PITCH[key] then
		return nil
	end
	return {
		genre = genre,
		key = key,
		scale = scale,
		key_root = MelodyGroove.KEY_PITCH[key],
	}
end

function MelodyGroove.genre_tempo(json_text, genre_name)
	if type(json_text) ~= "string" or type(genre_name) ~= "string" or genre_name == "" then
		return nil
	end
	local needle = '"displayName"%s*:%s*"' .. genre_name:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1") .. '"'
	local from = 1
	while true do
		local start_at, finish_at = json_text:find(needle, from)
		if not start_at then
			return nil
		end
		local found = json_text:match('"displayName"%s*:%s*"(.-)"', start_at)
		if found == genre_name then
			local window = json_text:sub(finish_at, finish_at + 500)
			local bpm = window:match('"defaultBpm"%s*:%s*(%d+)')
			local bpm_min = window:match('"bpmMin"%s*:%s*(%d+)')
			local bpm_max = window:match('"bpmMax"%s*:%s*(%d+)')
			if bpm and bpm_min and bpm_max then
				return {
					default_bpm = tonumber(bpm),
					bpm_min = tonumber(bpm_min),
					bpm_max = tonumber(bpm_max),
				}
			end
			return nil
		end
		from = finish_at + 1
	end
end

local function hash_text(text)
	local hash = 2166136261
	local source = tostring(text or "")
	for index = 1, #source do
		hash = (hash * 16777619 + source:byte(index)) % 4294967296
	end
	return hash
end

local function signed_unit(seed, index, salt)
	local hash = (seed + index * 2246822519 + salt * 3266489917) % 4294967296
	hash = (hash * 1664525 + 1013904223) % 4294967296
	return ((hash % 10001) / 10000) * 2 - 1
end

local function scale_steps_for(scale)
	return SCALE_STEPS[scale] or SCALE_STEPS.major
end

local function pitch_class(pitch, root)
	local class = (pitch - root) % 12
	if class < 0 then
		class = class + 12
	end
	return class
end

local function on_scale(pitch, root, steps)
	local class = pitch_class(pitch, root)
	for _, step in ipairs(steps) do
		if step == class then
			return true
		end
	end
	return false
end

local function melody_scale(notes)
	local weights = {}
	for class = 0, 11 do
		weights[class] = 0
	end
	local seen = {}
	local classes = {}
	for _, note in ipairs(notes or {}) do
		local pitch = tonumber(note.pitch)
		if pitch then
			local class = math.floor(pitch) % 12
			if class < 0 then
				class = class + 12
			end
			local length = tonumber(note.length) or 1
			if length <= 0 then
				length = 1
			end
			weights[class] = weights[class] + length
			if not seen[class] then
				seen[class] = true
				classes[#classes + 1] = class
			end
		end
	end
	if #classes == 0 then
		return 0, SCALE_STEPS.major
	end
	table.sort(classes)
	local tonic = classes[1]
	local best_weight = weights[tonic]
	for _, class in ipairs(classes) do
		if weights[class] > best_weight then
			best_weight = weights[class]
			tonic = class
		end
	end
	local steps = {}
	for _, class in ipairs(classes) do
		local degree = class - tonic
		if degree < 0 then
			degree = degree + 12
		end
		steps[#steps + 1] = degree
	end
	table.sort(steps)
	return tonic, steps
end

local function nearest_degree(pitch, root, steps)
	local class = pitch_class(pitch, root)
	local best_index = 1
	local best_distance = 99
	for index, step in ipairs(steps) do
		local up = (class - step) % 12
		local down = (step - class) % 12
		local distance = up
		if down < up then
			distance = down
		end
		if distance < best_distance then
			best_distance = distance
			best_index = index
		end
	end
	return best_index
end

local function snap_to_scale(pitch, root, steps, low, high)
	low = math.floor(low)
	high = math.ceil(high)
	if low > high then
		low, high = high, low
	end
	local best = nil
	local best_distance = nil
	local function consider(candidate)
		if candidate < 0 or candidate > 127 then
			return
		end
		if not on_scale(candidate, root, steps) then
			return
		end
		local distance = math.abs(candidate - pitch)
		if best_distance == nil or distance < best_distance or (distance == best_distance and candidate < best) then
			best = candidate
			best_distance = distance
		end
	end
	for candidate = low, high do
		consider(candidate)
	end
	if best == nil then
		local start_pitch = math.floor(pitch - 12)
		local end_pitch = math.floor(pitch + 12)
		if start_pitch < 0 then
			start_pitch = 0
		end
		if end_pitch > 127 then
			end_pitch = 127
		end
		for candidate = start_pitch, end_pitch do
			consider(candidate)
		end
	end
	if best == nil then
		for candidate = 0, 127 do
			consider(candidate)
		end
	end
	return best or 60
end

local function move_degree(pitch, delta, root, steps, low, high)
	local index = nearest_degree(pitch, root, steps)
	local octave = math.floor((pitch - root) / 12)
	index = index + delta
	while index < 1 do
		index = index + #steps
		octave = octave - 1
	end
	while index > #steps do
		index = index - #steps
		octave = octave + 1
	end
	local result = root + octave * 12 + steps[index]
	return snap_to_scale(result, root, steps, low, high)
end

local function move_within(pitch, direction, leap, root, steps, low, high)
	local step = leap
	while step >= 1 do
		local moved = move_degree(pitch, direction * step, root, steps, low, high)
		if moved ~= pitch then
			return moved
		end
		step = step - 1
	end
	return pitch
end

local function register_of(notes)
	local low = 127
	local high = 0
	for _, note in ipairs(notes) do
		if note.pitch < low then
			low = note.pitch
		end
		if note.pitch > high then
			high = note.pitch
		end
	end
	if low > high then
		return 60, 72
	end
	return low, high
end

local function resolve_tempo(settings, context)
	if settings.tempo ~= "automatic" then
		return settings.tempo
	end
	if context.bpm and context.bpm_min and context.bpm_max then
		if context.bpm > context.bpm_max then
			return "half"
		end
		if context.bpm < context.bpm_min then
			return "double"
		end
	end
	return "straight"
end

local function apply_tempo(notes, mode, length)
	if mode == "half" then
		local stretched = {}
		for _, note in ipairs(notes) do
			local time = note.time * 2
			if time < length then
				stretched[#stretched + 1] = clone_note(note, time, note.length * 2)
			end
		end
		return stretched
	end
	if mode == "double" then
		local doubled = {}
		local half = length / 2
		for _, note in ipairs(notes) do
			local time = note.time / 2
			local note_length = note.length / 2
			if time < half then
				doubled[#doubled + 1] = clone_note(note, time, note_length)
				local repeat_time = time + half
				if repeat_time < length then
					doubled[#doubled + 1] = clone_note(note, repeat_time, note_length)
				end
			end
		end
		return doubled
	end
	return copy_notes(notes)
end

local function is_downbeat(time, quarters_per_bar)
	local position = time % quarters_per_bar
	return position <= 0.03 or position >= quarters_per_bar - 0.03
end

local function note_score(note, quarters_per_bar)
	local score = math.min(40, note.length * 40)
	local beat = note.time % 1
	if beat <= 0.03 or beat >= 0.97 then
		score = score + 40
	end
	if is_downbeat(note.time, quarters_per_bar) then
		score = score + 100
	end
	return score
end

local function must_keep_note(note, index, count, quarters_per_bar)
	if index == 1 or index == count then
		return true
	end
	if is_downbeat(note.time, quarters_per_bar) then
		return true
	end
	if note.length >= 1 then
		return true
	end
	return false
end

local function passing_pitch(left, right, root, steps, low, high)
	local lower = math.min(left, right)
	local upper = math.max(left, right)
	local target = (left + right) / 2
	if upper - lower >= 2 then
		local best = nil
		local best_distance = 99
		for pitch = lower + 1, upper - 1 do
			if pitch >= low and pitch <= high and on_scale(pitch, root, steps) then
				local distance = math.abs(pitch - target)
				if distance < best_distance then
					best = pitch
					best_distance = distance
				end
			end
		end
		if best then
			return best
		end
	end
	local direction = 1
	if right < left then
		direction = -1
	end
	return move_degree(left, direction, root, steps, low, high)
end

local function apply_complexity(notes, complexity, context)
	sort_notes(notes)
	if #notes == 0 then
		return notes
	end
	local quarters_per_bar = context.quarters_per_bar
	local kept = {}
	local optional = {}
	if complexity >= 50 or #notes == 1 then
		kept = copy_notes(notes)
	else
		for index, note in ipairs(notes) do
			if must_keep_note(note, index, #notes, quarters_per_bar) then
				kept[#kept + 1] = clone_note(note)
			else
				optional[#optional + 1] = note
			end
		end
		table.sort(optional, function(a, b)
			return note_score(a, quarters_per_bar) > note_score(b, quarters_per_bar)
		end)
		local target = round_int(#notes * (complexity / 50))
		local extras = target - #kept
		if extras < 0 then
			extras = 0
		end
		for index = 1, math.min(extras, #optional) do
			kept[#kept + 1] = clone_note(optional[index])
		end
	end
	sort_notes(kept)
	if complexity <= 50 or #kept < 2 then
		return kept
	end
	local steps = context.steps or scale_steps_for(context.scale)
	local low, high = register_of(kept)
	local gaps = {}
	for index = 1, #kept - 1 do
		local gap = kept[index + 1].time - kept[index].time
		if gap >= 0.5 - 0.000001 then
			gaps[#gaps + 1] = { index = index, gap = gap }
		end
	end
	table.sort(gaps, function(a, b)
		if a.gap == b.gap then
			return a.index < b.index
		end
		return a.gap > b.gap
	end)
	local insertions = round_int(#gaps * ((complexity - 50) / 50))
	if insertions > #gaps then
		insertions = #gaps
	end
	for index = 1, insertions do
		local gap = gaps[index]
		local left = kept[gap.index]
		local right = kept[gap.index + 1]
		local time = (left.time + right.time) / 2
		local room = right.time - time
		if room >= 0.05 then
			local pitch = passing_pitch(left.pitch, right.pitch, context.key_root or 0, steps, low, high)
			pitch = snap_to_scale(pitch, context.key_root or 0, steps, low, high)
			kept[#kept + 1] = {
				channel = left.channel,
				time = time,
				length = math.min(0.45, room),
				pitch = pitch,
				velocity = (left.velocity + right.velocity) / 2,
			}
		end
	end
	return sort_notes(kept)
end

local function bar_count(length, quarters_per_bar)
	if quarters_per_bar <= 0 then
		return 1
	end
	return math.max(1, math.floor(length / quarters_per_bar + 0.000001))
end

local function nearest_root_pitch(pitch, root, low, high)
	local class = root % 12
	local best = clamp(pitch, low, high)
	local best_distance = 99
	for candidate = low, high do
		if candidate % 12 == class then
			local distance = math.abs(candidate - pitch)
			if distance < best_distance then
				best = candidate
				best_distance = distance
			end
		end
	end
	return best
end

local function apply_fills(notes, settings, context)
	if settings.fill_amount <= 0 or #notes == 0 then
		return notes
	end
	local length = context.length
	local quarters_per_bar = context.quarters_per_bar
	local beats = context.beats_per_bar
	if not beats or beats <= 0 then
		beats = quarters_per_bar
	end
	local beat_length = quarters_per_bar / beats
	local half_bar = quarters_per_bar / 2
	local coverage = beat_length + (half_bar - beat_length) * (settings.fill_amount / 100)
	if coverage < 0.25 then
		coverage = 0.25
	end
	local bars = bar_count(length, quarters_per_bar)
	local fills = round_int(bars * (settings.fill_amount / 100))
	if fills < 1 then
		fills = 1
	end
	if fills > bars then
		fills = bars
	end
	local windows = {}
	for bar = bars - fills + 1, bars do
		local bar_start = (bar - 1) * quarters_per_bar
		local bar_end = math.min(bar * quarters_per_bar, length)
		local window = math.min(coverage, bar_end - bar_start)
		local window_start = bar_end - window
		if window_start < bar_start then
			window_start = bar_start
		end
		if bar_end - window_start >= 0.2 then
			windows[#windows + 1] = { start_time = window_start, end_time = bar_end }
		end
	end
	if #windows == 0 then
		return notes
	end
	sort_notes(notes)
	local kept = {}
	for _, note in ipairs(notes) do
		local copy = clone_note(note)
		local drop = false
		for _, window in ipairs(windows) do
			local ends = copy.time + copy.length
			local overlaps = copy.time < window.end_time - 0.000001 and ends > window.start_time + 0.000001
			if overlaps then
				if copy.time >= window.start_time - 0.000001 then
					drop = true
				elseif ends > window.start_time then
					copy.length = window.start_time - copy.time
				end
			end
		end
		if not drop and copy.length > 0.01 then
			kept[#kept + 1] = copy
		end
	end
	local steps = context.steps or scale_steps_for(context.scale)
	local low, high = register_of(notes)
	local leap = 1 + math.floor((settings.fill_complexity / 100) * 3 + 0.000001)
	for _, window in ipairs(windows) do
		local slots = math.max(1, math.floor((window.end_time - window.start_time) / 0.25 + 0.000001))
		local count = round_int(2 + (slots - 2) * (settings.fill_complexity / 100))
		if count < 1 then
			count = 1
		end
		if count > slots then
			count = slots
		end
		local run_start = window.end_time - count * 0.25
		if run_start < window.start_time then
			run_start = window.start_time
		end
		local previous = nil
		local following = nil
		for _, note in ipairs(kept) do
			if note.time < window.start_time then
				previous = note
			elseif not following and note.time >= window.end_time - 0.000001 then
				following = note
			end
		end
		if not previous then
			previous = notes[1]
		end
		local target = nearest_root_pitch(previous.pitch, context.key_root or 0, low, high)
		if following then
			target = following.pitch
		end
		local pitch = previous.pitch
		local velocity = previous.velocity or 90
		for index = 0, count - 1 do
			local direction = 1
			if target < pitch then
				direction = -1
			elseif target == pitch then
				direction = (index % 2 == 0) and 1 or -1
			end
			pitch = move_within(pitch, direction, leap, context.key_root or 0, steps, low, high)
			pitch = snap_to_scale(pitch, context.key_root or 0, steps, low, high)
			local time = run_start + index * 0.25
			local note_length = 0.25
			if time + note_length > window.end_time then
				note_length = window.end_time - time
			end
			if time < window.end_time and note_length > 0.01 then
				kept[#kept + 1] = {
					channel = previous.channel or 0,
					time = time,
					length = note_length,
					pitch = pitch,
					velocity = velocity,
				}
			end
		end
	end
	return sort_notes(kept)
end

local function beat_phase(time)
	local phase = time % 1
	if phase < 0 then
		phase = phase + 1
	end
	return phase
end

local function near(value, target, tolerance)
	return math.abs(value - target) <= tolerance
end

local function apply_swing(notes, settings)
	if settings.swing <= 0 then
		return notes
	end
	local amount = settings.swing / 100
	for _, note in ipairs(notes) do
		local phase = beat_phase(note.time)
		local delay = 0
		if settings.swing_grid == "sixteenth" then
			if near(phase, 0.25, 0.06) or near(phase, 0.75, 0.06) then
				delay = amount * (1 / 12)
			end
		elseif near(phase, 0.5, 0.06) then
			delay = amount * (1 / 6)
		end
		note.time = note.time + delay
	end
	return notes
end

local function apply_feel(notes, feel)
	local shift = (feel - 50) / 50 * 0.25
	if shift == 0 then
		return notes
	end
	for _, note in ipairs(notes) do
		note.time = note.time + shift
	end
	return notes
end

local function apply_humanize(notes, humanize, seed_text)
	if humanize <= 0 then
		return notes
	end
	local seed = hash_text(seed_text)
	local amount = humanize / 100
	for index, note in ipairs(notes) do
		note.time = note.time + signed_unit(seed, index, 1) * 0.125 * amount
		note.velocity = note.velocity + signed_unit(seed, index, 2) * 8 * amount
	end
	return notes
end

local function apply_dynamics(notes, dynamics)
	if #notes == 0 or dynamics == 50 then
		return notes
	end
	local total = 0
	for _, note in ipairs(notes) do
		total = total + note.velocity
	end
	local mean = total / #notes
	local factor = dynamics / 50
	for _, note in ipairs(notes) do
		note.velocity = mean + (note.velocity - mean) * factor
	end
	return notes
end

local function apply_intensity(notes, intensity)
	if intensity == 50 then
		return notes
	end
	local pull
	local target
	if intensity > 50 then
		pull = (intensity - 50) / 50
		target = 127
	else
		pull = (50 - intensity) / 50
		target = 40
	end
	pull = clamp(pull, 0, 1)
	for _, note in ipairs(notes) do
		note.velocity = note.velocity + (target - note.velocity) * pull
	end
	return notes
end

local function clamp_velocity(value)
	return clamp(round_int(value), 1, 127)
end

local function finish_line(notes, length)
	-- Keep notes that share a start or overlap. Only pull a note back inside
	-- the region when feel, swing, or humanize shifted it past either end.
	sort_notes(notes)
	local kept = {}
	for _, note in ipairs(notes) do
		local time = note.time
		local note_length = note.length
		local ending = time + note_length
		if ending > 0 and time < length - 0.000001 then
			if time < 0 then
				note_length = ending
				time = 0
			end
			if time + note_length > length then
				note_length = length - time
			end
			if note_length > 0.005 then
				kept[#kept + 1] = clone_note(note, time, note_length)
				kept[#kept].velocity = clamp_velocity(note.velocity)
			end
		end
	end
	return kept
end

function MelodyGroove.apply(notes, settings, context)
	local values = MelodyGroove.prepare_settings(settings)
	local info = context or {}
	local length = tonumber(info.length) or 0
	if length <= 0 then
		length = 4
	end
	local quarters_per_bar = tonumber(info.quarters_per_bar) or 4
	if quarters_per_bar <= 0 then
		quarters_per_bar = 4
	end
	local key_root, steps = melody_scale(notes)
	local musical = {
		length = length,
		quarters_per_bar = quarters_per_bar,
		beats_per_bar = tonumber(info.beats_per_bar) or quarters_per_bar,
		key_root = key_root,
		steps = steps,
		scale = "major",
		bpm = tonumber(info.bpm),
		bpm_min = tonumber(info.bpm_min),
		bpm_max = tonumber(info.bpm_max),
		seed = tostring(info.seed or ""),
	}
	local working = sort_notes(copy_notes(notes))
	working = apply_tempo(working, resolve_tempo(values, musical), length)
	working = apply_complexity(working, values.complexity, musical)
	working = apply_fills(working, values, musical)
	working = apply_swing(working, values)
	working = apply_feel(working, values.feel)
	working = apply_humanize(working, values.humanize, musical.seed)
	working = apply_dynamics(working, values.dynamics)
	working = apply_intensity(working, values.intensity)
	return finish_line(working, length)
end

function MelodyGroove.encode_state(notes, settings)
	local values = MelodyGroove.prepare_settings(settings)
	local encoded_notes = {}
	for _, note in ipairs(notes or {}) do
		encoded_notes[#encoded_notes + 1] = string.format(
			'{"channel":%d,"time":%.10f,"length":%.10f,"pitch":%d,"velocity":%d}',
			note.channel or 0,
			note.time or 0,
			note.length or 0,
			round_int(note.pitch or 60),
			clamp_velocity(note.velocity or 80)
		)
	end
	return "{"
		.. '"notes":[' .. table.concat(encoded_notes, ",") .. "],"
		.. string.format(
			'"settings":{"complexity":%d,"intensity":%d,"fill_amount":%d,"fill_complexity":%d,"swing":%d,"swing_grid":"%s","feel":%d,"humanize":%d,"dynamics":%d,"tempo":"%s"}',
			values.complexity,
			values.intensity,
			values.fill_amount,
			values.fill_complexity,
			values.swing,
			values.swing_grid,
			values.feel,
			values.humanize,
			values.dynamics,
			values.tempo
		)
		.. "}"
end

function MelodyGroove.decode_state(text)
	if type(text) ~= "string" then
		return nil
	end
	local notes = {}
	for channel, time, length, pitch, velocity in text:gmatch(
		'{"channel":(%d+),"time":([%d%.%-]+),"length":([%d%.%-]+),"pitch":(%d+),"velocity":(%d+)}'
	) do
		notes[#notes + 1] = {
			channel = tonumber(channel),
			time = tonumber(time),
			length = tonumber(length),
			pitch = tonumber(pitch),
			velocity = tonumber(velocity),
		}
	end
	if #notes == 0 then
		return nil
	end
	local settings = copy_settings(nil)
	local body = text:match('"settings":%s*(%b{})')
	if body then
		for key, value in body:gmatch('"([%w_]+)":(%d+)') do
			if settings[key] ~= nil then
				settings[key] = tonumber(value)
			end
		end
		local grid = body:match('"swing_grid":"([^"]+)"')
		local tempo = body:match('"tempo":"([^"]+)"')
		if grid then
			settings.swing_grid = grid
		end
		if tempo then
			settings.tempo = tempo
		end
	end
	return { notes = notes, settings = MelodyGroove.prepare_settings(settings) }
end

local function shell_quote(text)
	return "'" .. tostring(text):gsub("'", "'\\''") .. "'"
end

local function read_file(path)
	local handle = io.open(path, "r")
	if not handle then
		return nil
	end
	local text = handle:read("*a")
	handle:close()
	return text
end

local function write_file(path, text)
	local handle = io.open(path, "w")
	if not handle then
		return false
	end
	handle:write(text)
	handle:close()
	return true
end

local function safe_source_name(name)
	local safe = tostring(name or "melody"):gsub("[^%w%-]+", "_")
	if safe == "" then
		return "melody"
	end
	return safe
end

local function to_quarters(value)
	if type(value) == "number" then
		return value
	end
	if value == nil then
		return 0
	end
	local ok, ticks = pcall(function()
		return value:to_ticks()
	end)
	if ok and type(ticks) == "number" and Temporal and Temporal.ticks_per_beat and Temporal.ticks_per_beat ~= 0 then
		return ticks / Temporal.ticks_per_beat
	end
	return 0
end

local function beats_from_quarters(quarters)
	if not Temporal or not Temporal.Beats then
		return nil
	end
	local value = tonumber(quarters) or 0
	local ok, beats = pcall(function()
		return Temporal.Beats.from_double(value)
	end)
	if ok and beats ~= nil then
		return beats
	end
	if not Temporal.ticks_per_beat or Temporal.ticks_per_beat == 0 then
		return nil
	end
	local tick_count = math.floor(value * Temporal.ticks_per_beat + 0.5)
	ok, beats = pcall(function()
		return Temporal.Beats.ticks(tick_count)
	end)
	if ok and beats ~= nil then
		return beats
	end
	local whole = math.floor(tick_count / Temporal.ticks_per_beat)
	local remain = tick_count - whole * Temporal.ticks_per_beat
	ok, beats = pcall(function()
		local base = Temporal.Beats.beats(whole)
		if remain == 0 then
			return base
		end
		return base + Temporal.Beats.ticks(remain)
	end)
	if ok and beats ~= nil then
		return beats
	end
	return nil
end

local function selected_midi_region()
	local selection = Editor:get_selection()
	local found = nil
	local count = 0
	for region in selection.regions:regionlist():iter() do
		count = count + 1
		local midi = region:to_midiregion()
		if midi and not midi:isnil() then
			found = midi
		else
			found = nil
		end
	end
	return found, count
end

local function read_model_notes(region)
	local notes = {}
	local ok, model = pcall(function()
		return region:midi_source(0):model()
	end)
	if not ok or not model or (model.isnil and model:isnil()) then
		return nil, nil
	end
	local list_ok, list = pcall(function()
		return ARDOUR.LuaAPI.note_list(model)
	end)
	if not list_ok or not list then
		return nil, model
	end
	for note in list:iter() do
		notes[#notes + 1] = {
			channel = note:channel() or 0,
			time = to_quarters(note:time()),
			length = to_quarters(note:length()),
			pitch = note:note() or 60,
			velocity = note:velocity() or 80,
		}
	end
	return notes, model
end

local function source_name_of(region)
	local ok, name = pcall(function()
		return region:midi_source(0):name()
	end)
	if ok and name and name ~= "" then
		return name
	end
	return region:name()
end

local function region_context(region, parsed, genre_info, seed)
	local length = 4
	local quarters_per_bar = 4
	local beats_per_bar = 4
	local bpm = nil
	if Temporal and Temporal.TempoMap then
		local map = Temporal.TempoMap.read()
		local region_start = region:position()
		local region_end = region_start + region:length()
		local origin = to_quarters(map:quarters_at(region_start))
		local finish = to_quarters(map:quarters_at(region_end))
		if finish > origin then
			length = finish - origin
		end
		local meter_ok, meter = pcall(function()
			return map:meter_at(region_start)
		end)
		if meter_ok and meter then
			local divisions_ok, divisions = pcall(function()
				return meter:divisions_per_bar()
			end)
			local value_ok, note_value = pcall(function()
				return meter:note_value()
			end)
			if divisions_ok and tonumber(divisions) and tonumber(divisions) > 0 then
				beats_per_bar = tonumber(divisions)
				quarters_per_bar = beats_per_bar
				if value_ok and tonumber(note_value) and tonumber(note_value) > 0 then
					quarters_per_bar = beats_per_bar * 4 / tonumber(note_value)
				end
			end
		end
		local tempo_ok, tempo = pcall(function()
			return map:tempo_at(region_start)
		end)
		if tempo_ok and tempo then
			local bpm_ok, value = pcall(function()
				return tempo:note_types_per_minute()
			end)
			if bpm_ok then
				bpm = tonumber(value)
			end
		end
	end
	return {
		length = length,
		quarters_per_bar = quarters_per_bar,
		beats_per_bar = beats_per_bar,
		key_root = parsed.key_root,
		scale = parsed.scale,
		bpm = bpm,
		bpm_min = genre_info and genre_info.bpm_min or nil,
		bpm_max = genre_info and genre_info.bpm_max or nil,
		seed = seed,
	}
end

local function replace_notes(model, notes, command_name)
	-- apply_command starts and commits one undo step itself. Passing the
	-- diff command to commit_reversible_command as well asks Lua for a
	-- Command object and fails.
	local command = model:new_note_diff_command(command_name or "Melody Groove")
	local existing_ok, existing = pcall(function()
		return ARDOUR.LuaAPI.note_list(model)
	end)
	if not existing_ok or not existing then
		return false, "The MIDI notes in this region could not be read."
	end
	for note in existing:iter() do
		command:remove(note)
	end
	for _, note in ipairs(notes) do
		local onset = beats_from_quarters(note.time)
		local note_length = beats_from_quarters(note.length)
		if not onset or not note_length then
			return false, "This version of Ardour could not build a note time."
		end
		command:add(ARDOUR.LuaAPI.new_noteptr(
			note.channel or 0,
			onset,
			note_length,
			note.pitch,
			note.velocity
		))
	end
	model:apply_command(Session, command)
	return true
end

local function message(text, kind)
	LuaDialog.Message("Melody Groove", text, kind or LuaDialog.MessageType.Info, LuaDialog.ButtonType.Close):run()
end

local function snapshot_path(seed)
	local directory = Session:path() .. "/melody-groove"
	os.execute("mkdir -p " .. shell_quote(directory))
	return directory .. "/" .. safe_source_name(seed) .. ".json"
end

local function load_or_create_snapshot(path, current_notes)
	local existing = MelodyGroove.decode_state(read_file(path))
	if existing then
		return existing
	end
	local created = {
		notes = copy_notes(current_notes),
		settings = MelodyGroove.prepare_settings(nil),
	}
	if not write_file(path, MelodyGroove.encode_state(created.notes, created.settings)) then
		return nil
	end
	return created
end

local function groove_dialog(settings)
	local values = MelodyGroove.prepare_settings(settings)
	local tempo_labels = {
		straight = "Straight",
		half = "Half-time",
		double = "Double-time",
		automatic = "Automatic",
	}
	local grid_labels = {
		eighth = "Eighth notes",
		sixteenth = "Sixteenth notes",
	}
	local dialog = LuaDialog.Dialog("Melody Groove", {
		{ type = "label", title = "How the part sits in the groove" },
		{ type = "slider", key = "complexity", title = "Complexity", min = 0, max = 100, step = 1, digits = 0, default = values.complexity },
		{ type = "slider", key = "intensity", title = "Intensity", min = 0, max = 100, step = 1, digits = 0, default = values.intensity },
		{ type = "slider", key = "fill_amount", title = "Fill amount", min = 0, max = 100, step = 1, digits = 0, default = values.fill_amount },
		{ type = "slider", key = "fill_complexity", title = "Fill complexity", min = 0, max = 100, step = 1, digits = 0, default = values.fill_complexity },
		{ type = "slider", key = "swing", title = "Swing", min = 0, max = 100, step = 1, digits = 0, default = values.swing },
		{
			type = "radio",
			key = "swing_grid",
			title = "Swing grid",
			values = { ["Eighth notes"] = "eighth", ["Sixteenth notes"] = "sixteenth" },
			default = grid_labels[values.swing_grid] or "Eighth notes",
		},
		{ type = "slider", key = "feel", title = "Feel (50 is on the beat, below plays ahead, above lays back)", min = 0, max = 100, step = 1, digits = 0, default = values.feel },
		{ type = "slider", key = "dynamics", title = "Dynamics", min = 0, max = 100, step = 1, digits = 0, default = values.dynamics },
		{ type = "slider", key = "humanize", title = "Humanize", min = 0, max = 100, step = 1, digits = 0, default = values.humanize },
		{
			type = "dropdown",
			key = "tempo",
			title = "Tempo",
			values = { ["Straight"] = "straight", ["Half-time"] = "half", ["Double-time"] = "double", ["Automatic"] = "automatic" },
			default = tempo_labels[values.tempo] or "Straight",
		},
	})
	local result = dialog:run()
	if not result then
		return nil
	end
	return MelodyGroove.prepare_settings(result)
end

	return function()
		local region, count = selected_midi_region()
		if count ~= 1 or not region then
			message("Select one MIDI region.", LuaDialog.MessageType.Error)
			return
		end
		local current_notes, model = read_model_notes(region)
		if not current_notes or not model then
			message("The MIDI notes in this region could not be read.", LuaDialog.MessageType.Error)
			return
		end
		if #current_notes == 0 then
			message("The selected melody region has no notes.", LuaDialog.MessageType.Info)
			return
		end

		local seed = source_name_of(region)
		local path = snapshot_path(seed)
		local snapshot = load_or_create_snapshot(path, current_notes)
		if not snapshot then
			message("The original melody could not be saved in the session.", LuaDialog.MessageType.Error)
			return
		end

		local opener_ok, opener = pcall(function()
			return LuaDialog.Dialog("Melody Groove", {
				{ type = "label", title = "Melody Groove" },
				{
					type = "radio",
					key = "action",
					title = "What do you want to do?",
					values = {
						["Shape the melody"] = "shape",
						["Reset to the generated melody"] = "reset",
					},
					default = "Shape the melody",
				},
			})
		end)
		if not opener_ok then
			message(tostring(opener), LuaDialog.MessageType.Error)
			return
		end
		local opened = opener:run()
		if not opened then
			return
		end
		local action = MelodyGroove.normalize_action(opened["action"])
		if action == "reset" then
			local replaced, err = replace_notes(model, snapshot.notes, "Reset Melody Groove")
			if not replaced then
				message(err, LuaDialog.MessageType.Error)
				return
			end
			write_file(path, MelodyGroove.encode_state(snapshot.notes, nil))
			return
		end
		if action ~= "shape" then
			return
		end

		local dialog_ok, settings_or_err = pcall(function()
			return groove_dialog(snapshot.settings)
		end)
		if not dialog_ok then
			message(tostring(settings_or_err), LuaDialog.MessageType.Error)
			return
		end
		if not settings_or_err then
			return
		end
		local settings = settings_or_err
		if MelodyGroove.settings_are_neutral(settings) then
			return
		end
		local parsed = {
			key_root = 0,
			scale = "major",
		}
		local context = region_context(region, parsed, nil, seed)
		local shaped = MelodyGroove.apply(snapshot.notes, settings, context)

		local replaced, err = replace_notes(model, shaped, "Melody Groove")
		if not replaced then
			message(err, LuaDialog.MessageType.Error)
			return
		end
		write_file(path, MelodyGroove.encode_state(snapshot.notes, settings))
	end
end
