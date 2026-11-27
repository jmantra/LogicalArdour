ardour {
 ["type"] = "EditorAction",
 name = "Instrument - Change Instrument Plugin",
 author      = "Justin Ehrlichman",
description = [[
Replace Instrument Plugin on currently selected track, or shape a generated melody or bassline when a MIDI region is selected
]]
}

function factory () return function (signal, ...)

 local function playlist_id(playlist)
  if not playlist or (playlist.isnil and playlist:isnil()) then
    return nil
  end
  local ok, text = pcall(function()
    return playlist:id():to_s()
  end)
  if ok and text and text ~= "" then
    return text
  end
  return nil
 end

 local function same_playlist(left, right)
  local left_id = playlist_id(left)
  local right_id = playlist_id(right)
  if left_id and right_id then
    return left_id == right_id
  end
  local ok, equal = pcall(function()
    return left and right and not left:isnil() and not right:isnil() and left:name() == right:name()
  end)
  return ok and equal == true
 end

 local function route_for_region(region)
  if not region or (region.isnil and region:isnil()) then
    return nil
  end
  local playlist_ok, playlist = pcall(function()
    return region:playlist()
  end)
  if not playlist_ok or not playlist or (playlist.isnil and playlist:isnil()) then
    return nil
  end
  for route in Session:get_routes():iter() do
    local track_ok, track = pcall(function()
      return route:to_track()
    end)
    if track_ok and track and not track:isnil() then
      local track_playlist_ok, track_playlist = pcall(function()
        return track:playlist()
      end)
      if track_playlist_ok and same_playlist(track_playlist, playlist) then
        return route
      end
    end
  end
  return nil
 end

 local function is_bass_route(route)
  if not route or (route.isnil and route:isnil()) then
    return false
  end
  local ok, comment = pcall(function()
    return route:comment()
  end)
  if not ok or type(comment) ~= "string" then
    return false
  end
  return comment:lower():find("bassline", 1, true) ~= nil
 end

 local sel = Editor:get_selection ()

 local count = 0
 local is_midi_region = false

 for r in sel.regions:regionlist():iter() do
    count = count + 1
    if r:to_midiregion():isnil() then
     is_midi_region = false
    else
        is_midi_region = true
    end
 end

 if count > 1 then
    local md = LuaDialog.Message("Instrument", "Please select exactly 1 MIDI region", LuaDialog.MessageType.Info, LuaDialog.ButtonType.Close)
    print(md:run())
    md = nil
    collectgarbage()
    return
 end

 if is_midi_region == true then
    local region = nil
    for r in sel.regions:regionlist():iter() do
      region = r
    end
    local slot = "script-18"
    if is_bass_route(route_for_region(region)) then
      slot = "script-19"
    end
    Editor:access_action("LuaAction", slot)
    return
 else

  -- Check if no track is selected
  if sel:empty() or sel.tracks:routelist():empty() then
    LuaDialog.Message("Error", "No track selected. Please select a track to continue.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.OK):run()
    return
  end

  -- Check if more than one track is selected
  if sel.tracks:routelist():size() > 1 then
    LuaDialog.Message("Error", "More than one track selected. Please select only one track to continue.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.OK):run()
    return
  end


     midiTrackFound = false -- Flag to check if any MIDI track is selected

    -- for each selected track/bus
    for r in sel.tracks:routelist():iter() do
      if not r:to_track():isnil() and not r:to_track():to_midi_track():isnil() then
       midiTrackFound = true
       print("is a midi track")
      end
    end

       if  midiTrackFound == false then
      LuaDialog.Message("Error", "No MIDI track selected. Please select a MIDI track.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
      return
    end


    for r in sel.tracks:routelist():iter() do

    local proc = r:nth_plugin(0) -- for every plugin
    if proc:isnil() then break end
    local pi = proc:to_insert()
    local plugin_name = pi:plugin(0):name()
    if plugin_name == "Arpeggiator" then

       LuaDialog.Message("Error", "The currently selected track is a Session Player track, please select an instrument track.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
      return

    end

       local proc2 = r:nth_plugin(1) -- for every plugin
    if proc2:isnil() then break end
    local pi2 = proc2:to_insert()
    local plugin_name2 = pi2:plugin(1):name()
    if plugin_name2 == "MIDI Strum" then
LuaDialog.Message("Error", "The currently selected track is a Session Player track, please select an instrument track).", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
      return
    end
 end

    for r in sel.tracks:routelist():iter() do

    local proc = r:nth_plugin(0) -- for every plugin
    if proc:isnil() then break end
    local pi = proc:to_insert()
    local plugin_name = pi:plugin(0):name()
    if plugin_name == "Ripchord" then

       LuaDialog.Message("Error", "The currently selected track is a Ripchord track, please select an instrument track.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
      return

    end end
--MIDI Step Sequencer8x8

   for r in sel.tracks:routelist():iter() do

    local proc = r:nth_plugin(0) -- for every plugin
    if proc:isnil() then break end
    local pi = proc:to_insert()
    local plugin_name = pi:plugin(0):name()
    if plugin_name == "MIDI Step Sequencer8x8" then

       LuaDialog.Message("Error", "The currently selected track is a Step Sequencer track, please select an instrument track.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
      return

    end end





local dialog_options = {
  {
   type = "dropdown", key = "dropdown", title = "Choose Instrument Plugin", values =
   {
    ["Choose Instrument Plugin"] = 1, ["ACE Fluid Synth"] = 2,
    ["Yoshimi"] = 3,
    ["Surge XT"] = 4,
    ["Samplv1 Sampler"] = 5,
     ["Connect Ripchord"] = 6

   },
   default = "Choose Instrument Plugin"
  }
 }

 local od = LuaDialog.Dialog ("Choose Instrument Plugin", dialog_options)
 local rv = od:run()

 local plugin_name = nil
 ripchord = "not set" -- will be set to "set" if we decided to connect Ripchord

if rv and rv["dropdown"] == 2 then
		print("ACE Fluid Synth")
		plugin_name = "ACE Fluid Synth"
		track_name = plugin_name

	 new = ARDOUR.LuaAPI.new_plugin(Session, plugin_name, ARDOUR.PluginType.LV2, "")
	 if not new or new:isnil() then
		LuaDialog.Message("Error", "Could not create ACE Fluid Synth.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
		return
	 end

	 local sel = Editor:get_selection()
	 for r in sel.tracks:routelist():iter() do
		if not r:to_track():isnil() then
			local old = r:nth_plugin(0)
			if old:isnil() then
				LuaDialog.Message("Error", "The selected track has no instrument plugin to replace.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
				return
			end
			r:replace_processor(old, new, nil)
			r:set_name(track_name, nil)
		end
	 end

     Editor:access_action("LuaAction", "script-15")
     return  -- stop further processing
	 end





 	if rv and rv["dropdown"] == 3 then
		print("You Chose Yoshimi")
		plugin_name = "Yoshimi"
		track_name = plugin_name

	 new = ARDOUR.LuaAPI.new_plugin(Session, plugin_name, ARDOUR.PluginType.LV2, "")
	 end


 	if rv and rv["dropdown"] == 4 then
		print("You Chose Surge XT")

		plugin_name = "Surge XT"
		track_name = plugin_name

	 new = ARDOUR.LuaAPI.new_plugin(Session, plugin_name, ARDOUR.PluginType.VST3, "")
	 end

	  	if rv and rv["dropdown"] == 5 then
		print("You Chose Samplv1")

		plugin_name = "samplv1"
		track_name = "Samplv1 Sampler"

	 new = ARDOUR.LuaAPI.new_plugin(Session, plugin_name, ARDOUR.PluginType.LV2, "")
	 end

	 	  	 	 	   	if rv and rv["dropdown"] == 6 then
		print("Ripchord")
		plugin_name = "Ripchord"
		ripchord = "set"
			  local sel = Editor:get_selection()
  the_name = nil
  for r in sel.tracks:routelist():iter() do
    the_name = r:name()
    print(the_name)
  end

		if the_name == nil then
			print("Ripchord: select an instrument track first")
			return
		end

  	-- Fetch the user config directory
local user_config_directory = ARDOUR.user_config_directory(-1) -- running config (honors XDG_CONFIG_HOME)

print(user_config_directory)

local subdir = "route_templates"

-- Concatenate the config directory with the subdirectory
local full_path = user_config_directory .. "/" .. subdir
		 local template_path = full_path .. "/Ripchord.template"

		-- Replace "Track Name" with the name you want for your new track
		local track_name = "Ripchord "..the_name

		Session:new_route_from_template (1, ARDOUR.PresentationInfo.max_order, template_path, track_name, ARDOUR.PlaylistDisposition.NewPlaylist)

		local route = Session:route_by_name(track_name)
		if route:isnil() then
			print("Ripchord: the new track was not created")
			return
		end

		local function preset_label_for_session()
			local key_file = io.open(Session:path() .. "/key.txt", "r")
			if key_file == nil then
				print("Ripchord: no key.txt for this session")
				return nil
			end
			local content = key_file:read("*a") or ""
			key_file:close()

			local token, scale = content:match("^(%a#?b?m?)%s+(%a+)")
			if token == nil or (scale ~= "major" and scale ~= "minor") then
				print("Ripchord: key.txt does not contain a key and scale")
				return nil
			end
			if token:sub(-1) == "m" then
				token = token:sub(1, -2)
			end
			if token == "A#" then token = "Bb" end
			if token == "D#" then token = "Eb" end

			local preset_dir = os.getenv("HOME") .. "/.local/share/Trackbout/Ripchord/Presets"
			local handle = io.popen('find "' .. preset_dir .. '" -maxdepth 1 -type f -name "*.rpc" -printf "%f\\n" 2>/dev/null')
			if handle == nil then
				print("Ripchord: could not list presets")
				return nil
			end

			local pattern = "^" .. token:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1") .. " %- .*_" .. scale .. "%.rpc$"
			local matches = {}
			for name in handle:lines() do
				if name:match(pattern) then
					matches[#matches + 1] = name
				end
			end
			handle:close()

			if #matches == 0 then
				print("Ripchord: no preset for " .. token .. " " .. scale)
				return nil
			end

			math.randomseed(os.time())
			local chosen = matches[math.random(#matches)]
			print("Ripchord: preset " .. chosen .. " for " .. token .. " " .. scale)
			return chosen:gsub("%.rpc$", "")
		end

		local new_plugin = ARDOUR.LuaAPI.new_plugin(Session, "Ripchord", ARDOUR.PluginType.LV2, "")
		if new_plugin == nil or new_plugin:isnil() then
			print("Ripchord: LV2 plugin was not found")
		else
			local old = route:nth_plugin(0)
			if not old:isnil() then
				route:replace_processor(old, new_plugin, nil)
			end

			local label = preset_label_for_session()
			if label == nil then
				print("Ripchord: no matching preset was loaded")
			else
				local proc = route:nth_plugin(0):to_insert():plugin(0)
				local preset = proc:preset_by_label(label)
				if preset and preset.valid then
					proc:load_preset(preset)
					print("Ripchord: loaded " .. label)
				else
					print("Ripchord: preset not found in the LV2 bundle: " .. label)
				end
			end
		end

		route:output():midi(0):connect(the_name .. "/midi_in 1")
		return

	 end




local sel = Editor:get_selection ()
if not sel:empty () and not sel.tracks:routelist ():empty ()  then
  -- for each selected track
  for r in sel.tracks:routelist ():iter () do
    if not r:to_track ():isnil () then
    old = r:nth_plugin(0)
    --  assert (not new:isnil())
      r:replace_processor (old, new, nil)
        r:set_name(track_name, nil)

 if plugin_name == "ACE Fluid Synth" then


local proc = Session:route_by_name(track_name):to_track():nth_plugin(0):to_insert():plugin(0)

-- Get the preset
local preset = proc:preset_by_label(preset_name)

-- Load the preset
proc:load_preset(preset)

end


    end
  end
end

-- Check for ripchord
if ripchord == "not set" then -- make sure we didn't already select the option to connect Ripchord
local a = Session:engine()

_, t = a:get_ports(ARDOUR.DataType("midi"), ARDOUR.PortList())

local port_name = nil
for p in t[2]:iter() do
    local name = p:name()
    -- print(name)

    local sel = Editor:get_selection()
    -- for each selected track/bus
    for r in sel.tracks:routelist():iter() do
        local current_track = r:name()
        -- print(current_track)
        if not r:to_track():isnil() and not r:to_track():to_midi_track():isnil() then
            local inputmidiport = r:input():midi(0)
            if inputmidiport:connected_to(name) == true then
                if name:find("/midi_out 1") then
                    correct_name = name:match("(.+)/midi_out 1")
                    print("Correct name is " .. correct_name)
                end
            end
        end
    end
end

if correct_name == nil then
    print("No connected MIDI output port found")
    return
end

local track = Session:route_by_name(correct_name):to_track()
if not track:isnil() then
    local i = 0
    local found_ripchord = false
    repeat -- iterate over all plugins/processors
        local proc = track:nth_processor(i)
        if not proc:isnil() then
            local proc_name = proc:display_name()
           -- print(proc_name)
            if proc_name == "Ripchord" then
               -- print("Ripchord true")
                found_ripchord = true
                track:set_name("Ripchord "..track_name)
            end
        end
        i = i + 1
    until proc:isnil()

    if not found_ripchord then
        print("Ripchord not found")
    end
else
    print("Track '" .. correct_name .. "' not found")
end end
end
end end






