	ardour {
	["type"] = "EditorAction",
	name = "Generate new bassline",
	author      = "Justin Ehrlichman",
description = [[
Ask for a genre, then replace the selected MIDI region with a generated bassline
]]
}

-- ===== Helper Functions =====
function routeSelect(r, scrollIntoView, unhide)
  if r:is_hidden() then
    if unhide ~= nil and unhide ~= true then return end
    Editor:show_track_in_display(routeToTav(r), true)
  end

  Editor:access_action("Mixer", "select-none")

  repeat
    Editor:access_action("Editor", "select-next-route")
  until r:is_selected()

  if scrollIntoView == nil or scrollIntoView == true then
    routeScrollIntoView(r)
  end
end

function routeScrollIntoView(r, unhide)
  if r:is_hidden() then
    if unhide ~= nil and unhide ~= true then return end
    Editor:show_track_in_display(routeToTav(r), true)
  end

  for i = 1, Session:get_stripables():size() do
    Editor:access_action("Mixer", "scroll-left")
  end

  local pos = routePosition(r)
  local numVisibleBeforeThis = 0

  for r2 in Session:get_routes():iter() do
    if routePosition(r2) < pos and not r2:is_hidden() then
      numVisibleBeforeThis = numVisibleBeforeThis + 1
    end
  end

  for i = 1, numVisibleBeforeThis do
    Editor:access_action("Mixer", "scroll-right")
  end
end

function routeToTav(r)
  return Editor:rtav_from_route(r):to_timeaxisview()
end

function routePosition(r)
  return r:presentation_info_ptr():order()
end

function factory () return function (signal, ...)

local selection = Editor:get_selection()
local region_list = selection.regions:regionlist()

if region_list:empty() then
  LuaDialog.Message("Bassline Generator",
                    "No regions are currently selected.",
                    LuaDialog.MessageType.Warning,
                    LuaDialog.ButtonType.Ok):run()
  return
end

local to_remove = {}
local last_route_name = nil

for region in region_list:iter() do
  if not region:to_midiregion():isnil() then
    table.insert(to_remove, region)
    last_route_name = region:playlist():name()
  end
end

if #to_remove == 0 then
  LuaDialog.Message("Bassline Generator",
                    "No MIDI regions among the selected items.",
                    LuaDialog.MessageType.Warning,
                    LuaDialog.ButtonType.Ok):run()
  return
end

local target_route = nil
for r in Session:get_routes():iter() do
  if r:name() == last_route_name then
    target_route = r
    break
  end
end

if target_route then
  routeSelect(target_route, true, true)
else
  print("Track '" .. (last_route_name or "nil") .. "' not found")
end

local sespath = Session:path()
local key_file_path = sespath .. "/key.txt"
local file = io.open(key_file_path, "r")
local file_content = "No key set"
if file then
  file_content = file:read("*a")
  file:close()
else
  print("Warning: Could not open file for reading at " .. key_file_path)
end

local genres_path = "/opt/LogicalArdour/genres.json"
local browser = "/opt/LogicalArdour/genre-browser"
local browser_file = io.open(browser, "rb")
if not browser_file then
  LuaDialog.Message("Bassline Generator", "Could not start the genre browser:\n" .. browser, LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end
browser_file:close()

local current_key = (file_content or ""):gsub("%s+$", "")
local command = string.format(
  "%q --genres %q --current-key %q --title %q",
  browser,
  genres_path,
  current_key,
  "Bassline Genre"
)
local handle = io.popen(command)
local picked = ""
if handle then
  picked = handle:read("*a") or ""
  handle:close()
else
  LuaDialog.Message("Bassline Generator", "Could not start the genre browser:\n" .. browser, LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end
if picked == "" then
  print("Dialog was canceled.")
  return
end

local genre_id, genre_name, skey, bars_text = picked:match("^([^\r\n]*)\r?\n([^\r\n]*)\r?\n([^\r\n]*)\r?\n([^\r\n]*)")
if not genre_id or genre_id == "" or not genre_name or genre_name == "" or not skey or skey == "" then
  LuaDialog.Message("Bassline Generator", "The genre browser did not return a genre.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end

local scale = ""
if skey:match("^Set to current project key:") then
  if file_content:match("No key set") then
    print("No key is set in the file. Exiting the script.")
    return
  end
  skey = file_content:match("^%a#?b?m?")
end
if not skey or skey == "" then
  LuaDialog.Message("Bassline Generator", "No key selected.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end

if skey:find("m") then
  scale = "minor"
else
  scale = "major"
end

print("Key: " .. skey .. " Scale: " .. scale)

if skey:sub(-1) == "m" then
  skey = skey:sub(1, -2)
end

print("Key without 'm': " .. skey)
local desired_key = skey

local bar_count = tonumber(bars_text)
if not bar_count or bar_count < 1 or bar_count ~= math.floor(bar_count) then
  LuaDialog.Message("Bassline Generator", "Number of bars must be a whole number of at least 1.", LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end
bar_count = math.floor(bar_count)
print("Genre: " .. genre_id .. " Bars: " .. bar_count)

local tm = Temporal.TempoMap.read()
local tempo = tm:tempo_at(Temporal.timepos_t(0))
local bpm = math.floor(tempo:note_types_per_minute() + 0.5)

local filepath = "/tmp/bassline" .. desired_key .. scale .. ".mid"
local quotedfilepath = '"' .. filepath .. '"'
local command = "/opt/LogicalArdour/bassline_generator --key \""
  .. desired_key .. "\" --scale " .. scale .. " --genre \"" .. genre_id
  .. "\" --bars " .. bar_count .. " --tempo " .. bpm
  .. " --output " .. quotedfilepath

local handle = io.popen(command .. " 2>&1")
local output = ""
if handle then
  output = handle:read("*a") or ""
  handle:close()
else
  os.execute(command)
end
if output ~= "" then
  print(output)
end

local midi_file = io.open(filepath, "rb")
if not midi_file then
  local detail = output
  if detail == "" then
    detail = "The bassline generator did not write a MIDI file."
  end
  LuaDialog.Message("Bassline Generator", detail, LuaDialog.MessageType.Error, LuaDialog.ButtonType.Close):run()
  return
end
midi_file:close()

Session:begin_reversible_command("Remove selected MIDI region(s)")
local removed = false
for _, region in ipairs(to_remove) do
  print("Removing region from:", last_route_name)
  region:playlist():remove_region(region)
  removed = true
end
if removed then
  Session:commit_reversible_command(nil)
else
  Session:abort_reversible_command()
  os.remove(filepath)
  return
end

if target_route then
  routeSelect(target_route, true, true)
end

local files = C.StringVector()
files:push_back(filepath)
local pos = Temporal.timepos_t(0)
Editor:do_import(files,
  Editing.ImportDistinctFiles, Editing.ImportToTrack, ARDOUR.SrcQuality.SrcBest,
  ARDOUR.MidiTrackNameSource.SMFFileAndTrackName, ARDOUR.MidiTempoMapDisposition.SMFTempoIgnore,
  pos, ARDOUR.PluginInfo(), ARDOUR.Track(), false)

os.remove(filepath)
end end
