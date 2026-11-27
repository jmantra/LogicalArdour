ardour {
  ["type"] = "EditorAction",
  name = "Audio to MIDI",
  license = "MIT",
  author = "Ardour Team (Modified by Justin Ehrlichman)",
  description = [[
Analyze audio from the selected audio region to a selected MIDI region.

A MIDI region on the target track will have to be created first (use the pen tool).

Monophonic and Polyphonic use the Polyphonic Transcription VAMP plugin from Queen Mary Univ, London.
That plugin works best at 44.1KHz input sample rate, and is tuned for piano and guitar music. Velocity is not estimated.

Drum loop uses the bundled percussion onset detector, then classifies each hit
(kick, snare, tom, closed hat, open hat) from its spectrum. Velocity follows onset strength.
]]
}


function factory() return function()

  local NOTE_KICK = 36
  local NOTE_SNARE = 38
  local NOTE_TOM = 41
  local NOTE_HAT = 42
  local NOTE_OPEN = 46
  local FFT_SIZE = 2048

  local dialog_options = {
    {
      type = "dropdown", key = "dropdown", title = "Choose type of MIDI Transcription", values =
      {
        ["Monophonic (Best for voice to MIDI)"] = 1,
        ["Polyphonic"] = 2,
        ["Drum loop"] = 3
      },
      default = "Monophonic (Best for voice to MIDI)"
    }
  }

  local od = LuaDialog.Dialog("Choose MIDI Transcription Type", dialog_options)
  local rv = od:run()
  if not rv then
    return
  end

  local mode = rv["dropdown"]
  if mode ~= 1 and mode ~= 2 and mode ~= 3 then
    return
  end

  local titles = {
    [1] = "Monophonic Audio to MIDI",
    [2] = "Polyphonic Audio to MIDI",
    [3] = "Drum Loop Audio to MIDI"
  }

  local function prepare_selection(title)
    local sel = Editor:get_selection()
    local sr = Session:nominal_sample_rate()
    local tm = Temporal.TempoMap.read()
    local midi_region = nil
    local audio_regions = {}
    local start_time = Session:current_end_sample()
    local end_time = Session:current_start_sample()
    local max_pos = 0

    for r in sel.regions:regionlist():iter() do
      local ar = r:to_audioregion()
      if not ar:isnil() then
        local st = r:position():samples()
        local ln = r:length():samples()
        local et = st + ln
        if st < start_time then
          start_time = st
        end
        if et > end_time then
          end_time = et
        end
        table.insert(audio_regions, ar)
        max_pos = max_pos + ar:to_readable():readable_length()
      else
        midi_region = r:to_midiregion()
      end
    end

    if #audio_regions == 0 then
      LuaDialog.Message(title,
        "No source audio region(s) selected.\nAt least one audio-region to be analyzed needs to be selected.",
        LuaDialog.MessageType.Error,
        LuaDialog.ButtonType.Close
      ):run()
      return nil
    end

    if not midi_region then
      LuaDialog.Message(title,
        "No target MIDI region selected.\nA MIDI region, ideally empty, and extending beyond the selected audio-region(s) needs to be selected.",
        LuaDialog.MessageType.Error,
        LuaDialog.ButtonType.Close
      ):run()
      return nil
    end

    midi_region:set_initial_position(Temporal.timepos_t(start_time))
    midi_region:set_length(Temporal.timecnt_t(end_time - start_time))

    return {
      sr = sr,
      tm = tm,
      midi_region = midi_region,
      audio_regions = audio_regions,
      max_pos = max_pos
    }
  end

  local function add_note(midi_command, tm, a_off, b_off, frame, dur_samples, pitch, velocity)
    local ft = Temporal.timecnt_t(frame)
    local fd = Temporal.timecnt_t(dur_samples)
    local bs = tm:quarters_at(a_off + ft, 0)
    local be = tm:quarters_at(a_off + ft + fd, 0)
    local note = ARDOUR.LuaAPI.new_noteptr(0, bs - b_off, be - bs, pitch, velocity)
    midi_command:add(note)
  end

  local function transcribe_pitched(ctx, monophonic)
    local vamp = ARDOUR.LuaAPI.Vamp("libardourvampplugins:qm-transcription", ctx.sr)
    local pdialog = LuaDialog.ProgressWindow("Audio to MIDI", true)
    local cur_pos = 0

    local function progress(_, pos)
      return pdialog:progress((cur_pos + pos) / ctx.max_pos, "Analyzing")
    end

    for _, ar in ipairs(ctx.audio_regions) do
      local a_off = ar:position()
      local b_off = ctx.tm:quarters_at(ctx.midi_region:position())

      vamp:analyze(ar:to_readable(), 0, progress)

      if pdialog:canceled() then
        break
      end

      cur_pos = cur_pos + ar:to_readable():readable_length()
      pdialog:progress(cur_pos / ctx.max_pos, "Generating MIDI")

      local fl = vamp:plugin():getRemainingFeatures():at(0)
      if fl and fl:size() > 0 then
        local mm = ctx.midi_region:midi_source(0):model()
        local midi_command = mm:new_note_diff_command("Audio2Midi")
        local last_timestamp = -1

        for f in fl:iter() do
          local ft_samples = Vamp.RealTime.realTime2Frame(f.timestamp, ctx.sr)
          local fd_samples = Vamp.RealTime.realTime2Frame(f.duration, ctx.sr)
          local fn = f.values:at(0)
          local accept = true

          if monophonic then
            if ft_samples == last_timestamp then
              accept = false
            else
              last_timestamp = ft_samples
            end
          end

          if accept then
            local ft = Temporal.timecnt_t(ft_samples)
            local fd = Temporal.timecnt_t(fd_samples)
            local bs = ctx.tm:quarters_at(a_off + ft, 0)
            local be = ctx.tm:quarters_at(a_off + ft + fd, 0)
            if not monophonic then
              print("N", bs, be, fn + 1)
            end
            local note = ARDOUR.LuaAPI.new_noteptr(0, bs - b_off, be - bs, fn + 1, 0x7f)
            midi_command:add(note)
          end
        end
        mm:apply_command(Session, midi_command)
      end

      vamp:reset()
    end

    pdialog:done()
  end

  -- Mean linear power per bin. Bands are disjoint so a kick's body is not
  -- also counted as a tom, and a tom's body is not also counted as a snare.
  -- Low 40-150 Hz is kick, low-mid 150-400 Hz is tom, mid 400-2000 Hz is
  -- snare, high 4-12 kHz is hat.
  local function band_means(spec)
    local function mean(f0, f1)
      local energy = 0
      local count = 0
      for bin = 1, 1022 do
        local freq = spec:freq_at_bin(bin)
        if freq >= f1 then
          break
        end
        if freq >= f0 then
          local db = spec:power_at_bin(bin, 1, false)
          if db > -120 then
            energy = energy + (10 ^ (db / 10))
          end
          count = count + 1
        end
      end
      if count == 0 then
        return 0
      end
      return energy / count
    end

    return {
      sub = mean(40, 150),
      lowmid = mean(150, 400),
      mid = mean(400, 2000),
      high = mean(4000, 12000)
    }
  end

  local function spectrum_at(readable, spec, cmem, frame, region_len)
    if frame < 0 then
      frame = 0
    end
    if frame >= region_len then
      return nil
    end
    cmem:clear()
    local n = readable:read(cmem:to_float(0), frame, FFT_SIZE, 0)
    if not n or n <= 0 then
      return nil
    end
    spec:set_data_hann(cmem:to_float(0), FFT_SIZE, 0)
    spec:execute()
    return band_means(spec)
  end

  local function pitches_for(bands, open_hat)
    local peak = math.max(bands.sub, bands.lowmid, bands.mid, bands.high)
    if peak <= 0 then
      return {}
    end

    local function strong(energy)
      return energy >= peak * 0.35
    end

    local pitches = {}
    -- Tom only when the low-mid band leads and the sub does not.
    local tom = strong(bands.lowmid) and bands.lowmid > bands.sub * 1.5 and bands.lowmid >= bands.mid and not strong(bands.sub)
    if tom then
      table.insert(pitches, NOTE_TOM)
    elseif strong(bands.sub) then
      table.insert(pitches, NOTE_KICK)
    end
    if strong(bands.mid) and not tom then
      table.insert(pitches, NOTE_SNARE)
    end
    -- High must clearly beat the snare band, so a bright snare does not also become a hat.
    if strong(bands.high) and bands.high > bands.mid * 0.8 then
      if open_hat then
        table.insert(pitches, NOTE_OPEN)
      else
        table.insert(pitches, NOTE_HAT)
      end
    end

    if #pitches == 0 then
      if bands.sub >= bands.lowmid and bands.sub >= bands.mid and bands.sub >= bands.high then
        table.insert(pitches, NOTE_KICK)
      elseif bands.lowmid >= bands.mid and bands.lowmid >= bands.high then
        table.insert(pitches, NOTE_TOM)
      elseif bands.mid >= bands.high then
        table.insert(pitches, NOTE_SNARE)
      elseif open_hat then
        table.insert(pitches, NOTE_OPEN)
      else
        table.insert(pitches, NOTE_HAT)
      end
    end

    return pitches
  end

  local function hat_is_open(readable, spec, cmem, frame, next_frame, region_len, attack_high, sr)
    if attack_high <= 0 then
      return false
    end
    local gap_end = next_frame or region_len
    if not gap_end or (gap_end - frame) <= sr * 0.12 then
      return false
    end
    -- Window ends just before the next hit, so the next attack is not measured as sustain.
    local start = gap_end - math.floor(sr * 0.02) - FFT_SIZE
    local earliest = frame + math.floor(sr * 0.06)
    if start < earliest then
      start = earliest
    end
    if start + 256 >= gap_end then
      return false
    end
    local later = spectrum_at(readable, spec, cmem, start, region_len)
    if not later then
      return false
    end
    return later.high > attack_high * 0.25
  end

  -- The onset detector's closest real peaks are two steps apart, about 45 ms.
  -- A kick or snare often peaks twice (beater, then body). Drop the later
  -- note when it is the same pitch inside 60 ms, which is still shorter
  -- than a 16th note. A kick and a hat on neighboring steps are kept.
  local function suppress_close_notes(notes, min_gap)
    table.sort(notes, function(a, b)
      if a.pitch == b.pitch then
        if a.frame == b.frame then
          return a.velocity > b.velocity
        end
        return a.frame < b.frame
      end
      return a.pitch < b.pitch
    end)

    local kept = {}
    local last_by_pitch = {}
    for _, note in ipairs(notes) do
      local prev = last_by_pitch[note.pitch]
      if prev and (note.frame - prev.frame) < min_gap then
        if note.velocity > prev.velocity then
          prev.velocity = note.velocity
        end
      else
        table.insert(kept, note)
        last_by_pitch[note.pitch] = note
      end
    end
    return kept
  end

  local function transcribe_drums(ctx)
    local vamp = ARDOUR.LuaAPI.Vamp("libardourvampplugins:percussiononsets", ctx.sr)
    -- Onsets are emitted from process(). getRemainingFeatures() is empty for this plugin.
    vamp:plugin():setParameter("threshold", 3)
    vamp:plugin():setParameter("sensitivity", 70)

    local spec = ARDOUR.DSP.FFTSpectrum(FFT_SIZE, ctx.sr)
    local cmem = ARDOUR.DSP.DspShm(FFT_SIZE)
    local pdialog = LuaDialog.ProgressWindow("Audio to MIDI", true)
    local cur_pos = 0

    for _, ar in ipairs(ctx.audio_regions) do
      local readable = ar:to_readable()
      local region_len = readable:readable_length()
      local a_off = ar:position()
      local b_off = ctx.tm:quarters_at(ctx.midi_region:position())
      local hits = {}
      local prev_df = 0

      local function collect(features, pos)
        if pdialog:progress((cur_pos + pos) / ctx.max_pos, "Analyzing") then
          return true
        end

        local onset_list = nil
        local current_df = prev_df
        if features then
          for id, featlist in features:iter() do
            if id == 0 and featlist and featlist:size() > 0 then
              onset_list = featlist
            elseif id == 1 and featlist and featlist:size() > 0 then
              local values = featlist:at(0).values
              if values and values:size() > 0 then
                current_df = values:at(0)
              end
            end
          end
        end

        -- The onset peak is the previous step's detection-function count.
        if onset_list then
          for f in onset_list:iter() do
            local frame = 0
            if f.hasTimestamp then
              frame = tonumber(Vamp.RealTime.realTime2Frame(f.timestamp, ctx.sr)) or 0
            end
            if frame < 0 then
              frame = 0
            end
            table.insert(hits, { frame = frame, strength = prev_df })
          end
        end

        prev_df = current_df
        return false
      end

      vamp:analyze(readable, 0, collect)

      if pdialog:canceled() then
        break
      end

      cur_pos = cur_pos + region_len
      pdialog:progress(cur_pos / ctx.max_pos, "Generating MIDI")

      table.sort(hits, function(a, b)
        if a.frame == b.frame then
          return a.strength > b.strength
        end
        return a.frame < b.frame
      end)

      local unique = {}
      for _, hit in ipairs(hits) do
        if #unique == 0 or unique[#unique].frame ~= hit.frame then
          table.insert(unique, hit)
        end
      end

      local max_strength = 1
      for _, hit in ipairs(unique) do
        if hit.strength > max_strength then
          max_strength = hit.strength
        end
      end

      local notes = {}
      for i, hit in ipairs(unique) do
        local bands = spectrum_at(readable, spec, cmem, hit.frame, region_len)
        if bands then
          local next_frame = nil
          if unique[i + 1] then
            next_frame = unique[i + 1].frame
          end
          local open_hat = hat_is_open(readable, spec, cmem, hit.frame, next_frame, region_len, bands.high, ctx.sr)
          local pitches = pitches_for(bands, open_hat)
          local velocity = math.floor((1 + (hit.strength / max_strength) * 126) + 0.5)
          if velocity < 1 then
            velocity = 1
          elseif velocity > 127 then
            velocity = 127
          end

          for _, pitch in ipairs(pitches) do
            local dur = math.floor(ctx.sr * 0.08)
            if pitch == NOTE_OPEN then
              if next_frame and next_frame > hit.frame then
                dur = next_frame - hit.frame
              else
                dur = math.floor(ctx.sr * 0.4)
              end
            end
            local remain = region_len - hit.frame
            if dur > remain then
              dur = remain
            end
            if dur < 1 then
              dur = 1
            end
            table.insert(notes, {
              frame = hit.frame,
              dur = dur,
              pitch = pitch,
              velocity = velocity
            })
          end
        end
      end

      if #notes > 0 then
        notes = suppress_close_notes(notes, math.floor(ctx.sr * 0.06))
        local mm = ctx.midi_region:midi_source(0):model()
        local midi_command = mm:new_note_diff_command("Audio2Midi")
        for _, note in ipairs(notes) do
          add_note(midi_command, ctx.tm, a_off, b_off, note.frame, note.dur, note.pitch, note.velocity)
        end
        mm:apply_command(Session, midi_command)
      end

      vamp:reset()
    end

    pdialog:done()
  end

  local ctx = prepare_selection(titles[mode])
  if not ctx then
    return
  end

  if mode == 3 then
    transcribe_drums(ctx)
  else
    transcribe_pitched(ctx, mode == 1)
  end

end end
