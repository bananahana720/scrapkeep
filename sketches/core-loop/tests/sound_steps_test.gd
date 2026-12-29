extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Foley := preload("res://src/presentation/foley_audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const T := preload("res://tests/support/t.gd")

# Rule: nothing the game does to a sound that already plays is a step in its wave, which is heard as a click.
# The engine turns a bus's fader, a flat voice's level and a filter's switch at once, and starts a player at full level
# wherever its recording stands. The bus's amplifier and the level of a player of its own glide.
# - A looped recording loops as a whole.
# - The game's mix moves the amplifier of a bus, never its fader.
# - The filters on the music stay switched on, and glide every picture, also in a crowd, where the mix asks twice a second.
# - A low-pass on the music or on a player of the band never opens in one jump, and never stands so high that it rings.
# - A flat voice is turned down and up in small steps, and arrives.
# - A player of the band that starts inside its song starts unheard, and is at its voice's level right after.

const WORKS := ["works_channel_hum", "works_channel_rush"]
# The sound that makes room, and one that gives it.
const ROOM_FOR := ["hurt", "class_up"]
const STEP_DB := 1.1
const UNHEARD_DB := -60.0
# A player this close to the start of its recording begins with it.
const HEAD_S := 0.002
# How often the mix asks the music's filters to move in a crowded fight.
const CROWD_S := 0.5
# How long a voice may be due before its player is heard: one picture for a section known in time, two otherwise.
const LATE_PICTURES := 2

# Up to this place a low-pass can open cleanly, and never above this share of the device's mix rate.
const OPEN_MAX_HZ := 20500.0
const OPEN_MAX_OF_RATE := 0.4651
# The fastest clean way up, in octaves a second.
const OPEN_OCTAVES := 22.3
# The filters a section of the band may ask for, from the darkest to one hardly heard.
const DARK_HZ := [300.0, 900.0, 2500.0, 12000.0]

# A Warden's fight brings the drums in from this dark at the most (warden_music.gd).
const DARKENED_HZ := 3000.0

var t := T.new("sound_steps_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	_loops()
	for hz in [60, 90, 120]:
		var game := _boot()
		_mix(game.presentation.audio, hz)
		_filters_in_a_crowd(game.presentation.audio.music_dsp, hz)
		_band_filters(game.presentation.audio, hz)
		_flat_voices(game.presentation.audio, hz)
		game.queue_free()
		await process_frame
		game = _boot_band()
		_band(game.presentation.audio, hz)
		game.queue_free()
		await process_frame
	quit(t.verdict())


func _boot() -> Node:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var audio = game.presentation.audio
	audio.live_output = true
	audio.bake_now()
	audio.set_process(false)
	return game


func _boot_band() -> Node:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	audio.stand_in_device()
	return game


func _loops() -> void:
	var paths := WORKS.map(func(id): return WorldSound.DIR + id + ".wav")
	for key: String in Specs.SOUNDS:
		if Specs.SOUNDS[key]["play"] == "loop" and not WorldSound.path(key) in paths:
			paths.append(WorldSound.path(key))
	var cut := []
	for path: String in paths:
		var loop := Foley.looped_wav(path, true)
		var whole := roundi(loop.get_length() * loop.mix_rate) if loop != null else -1
		if loop == null or loop.loop_begin != 0 or absi(loop.loop_end - whole) > 1:
			cut.append("%s: %d of %d frames" % [path.get_file(), loop.loop_end if loop != null else -1, whole])
	t.check("%d looped recordings of the world loop as a whole" % paths.size(), paths.size() > WORKS.size() and cut.is_empty(), "; ".join(cut))


func _mix(audio, hz: int) -> void:
	var dt := 1.0 / hz
	var moved := []
	var off := []
	var spans := {}
	var faders := {}
	for bus: String in MixRows.GLIDED:
		faders[bus] = _fader(bus)
		spans[bus] = [INF, -INF]
	for busy: bool in [true, false]:
		for i in hz * 4:
			for bus in ["Music", "Ambient"]:
				audio.mix_db[bus] = MixRows.glide(audio.mix_db.get(bus, 0.0), -6.0 if busy else 0.0, dt)
			audio.set_muted(false)
			audio.tend_fight_room("combat" if busy else "roam", dt * 4.0)
			audio.music_dsp.step(dt, {"slowed": busy, "build_tension": 1.0 if busy else 0.0})
			for bus: String in faders:
				spans[bus] = [minf(spans[bus][0], MixRows.bus_level(bus)), maxf(spans[bus][1], MixRows.bus_level(bus))]
				if _fader(bus) != faders[bus] and not bus in moved:
					moved.append(bus)
			for bus: String in ["Music"] + audio.ACE_STEM_BUSES.values():
				var at := AudioServer.get_bus_index(bus)
				for effect in AudioServer.get_bus_effect_count(at):
					if not AudioServer.is_bus_effect_enabled(at, effect):
						off.append("%s/%d" % [bus, effect])
	t.check("%d Hz: the mix moves these buses" % hz, spans.values().all(func(span): return span[1] > span[0] * 1.1), str(spans))
	t.check("%d Hz: and never by their faders" % hz, moved.is_empty(), str(moved))
	t.check("%d Hz: no filter on the music is ever switched off" % hz, off.is_empty(), str(off.slice(0, 4)))


func _filters_in_a_crowd(dsp, hz: int) -> void:
	dsp.reset()
	var fastest := log(MusicDsp.LPF_REST_HZ / MusicDsp.HPF_REST_HZ) / MusicDsp.GLIDE_DOWN_S / hz
	var jumps := []
	var opened := []
	var closed := []
	for busy: bool in [false, true, false, false]:
		# The mix's own call counts too: the pictures before it have gone its way already.
		for i in ceili(hz * CROWD_S) + 1:
			var was := [dsp.lpf_hz, dsp.hpf_hz]
			var before := _low_pass("Music").cutoff_hz
			if i == 0:
				dsp.step(CROWD_S, {"slowed": busy, "build_tension": 1.0 if busy else 0.0})
			else:
				dsp.step_moments(1.0 / hz)
			for hop: float in [absf(log(dsp.lpf_hz / was[0])), absf(log(dsp.hpf_hz / was[1]))]:
				if hop > fastest * 1.01:
					jumps.append(snappedf(hop, 0.01))
			_note_opening(opened, "Music", before, hz)
		closed.append([dsp.lpf_hz, dsp.hpf_hz])
	var rest := [MusicDsp.LPF_REST_HZ, MusicDsp.HPF_REST_HZ]
	t.check("%d Hz: in a crowd the music's filters go all their way, and back" % hz,
		closed == [rest, [MusicDsp.LPF_SLOW_HZ, MusicDsp.HPF_BUILD_MAX_HZ], rest, rest], str(closed))
	t.check("%d Hz: and never in one jump" % hz, jumps.is_empty(), str(jumps.slice(0, 4)))
	t.check("%d Hz: and the low-pass on the bus opens no faster than it can without a click" % hz, opened.is_empty(), str(opened.slice(0, 4)))


func _low_pass(bus: String) -> AudioEffectLowPassFilter:
	return MixRows.effect_of(bus, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter


func _note_opening(opened: Array, bus: String, before: float, hz: int) -> void:
	var now := _low_pass(bus).cutoff_hz
	if log(now / before) / log(2.0) > OPEN_OCTAVES / hz * 1.01 or now > _open_max():
		opened.append("%s from %.0f to %.0f Hz" % [bus, before, now])


func _open_max() -> float:
	return minf(OPEN_MAX_HZ, AudioServer.get_mix_rate() * OPEN_MAX_OF_RATE)


func _band_filters(audio, hz: int) -> void:
	var opened := []
	var slow := []
	var stuck := []
	for stem: String in audio.ACE_STEM_BUSES:
		var bus: String = audio.ACE_STEM_BUSES[stem]
		for dark: float in DARK_HZ:
			audio.filter_stem(stem, dark)
			if not is_equal_approx(_low_pass(bus).cutoff_hz, dark):
				slow.append("%s at %.0f of %.0f Hz" % [bus, _low_pass(bus).cutoff_hz, dark])
			var before := _low_pass(bus).cutoff_hz
			audio.filter_stem(stem, MusicDsp.LPF_REST_HZ)
			_note_opening(opened, bus, before, hz)
			for i in ceili(hz * 0.35):
				before = _low_pass(bus).cutoff_hz
				# One picture in the middle takes as long as six.
				audio.step_stem_filters((6.0 if i == 3 else 1.0) / hz)
				_note_opening(opened, bus, before, mini(hz, 60) if i == 3 else hz)
			if absf(_low_pass(bus).cutoff_hz / _open_max() - 1.0) > 0.001:
				stuck.append("%s at %.0f Hz" % [bus, _low_pass(bus).cutoff_hz])
	t.check("%d Hz: a filter of the band closes at once" % hz, slow.is_empty(), str(slow.slice(0, 4)))
	t.check("%d Hz: it opens no faster than it can without a click" % hz, opened.is_empty(), "%d: %s" % [opened.size(), opened.slice(0, 4)])
	t.check("%d Hz: and is open within 0.35 s" % hz, stuck.is_empty(), str(stuck.slice(0, 4)))


func _fader(bus: String) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


func _flat_voices(audio, hz: int) -> void:
	audio.clear_sound_gap()
	audio.play("class_up", 0.0, 1.0, "SFX", ROOM_FOR[1])
	var before: Dictionary = audio.pump_telemetry()["voice_levels"]
	audio.play("player_hit", 0.0, 1.0, "SFX", ROOM_FOR[0])
	var row: Dictionary = MixRows.MAKE_ROOM[ROOM_FOR[0]]
	if not t.check("%d Hz: a flat voice plays" % hz, before.size() == 1, str(before)):
		return
	var id: int = before.keys()[0]
	var largest := 0.0
	var last: float = before[id]
	for i in ceili(hz * 0.25):
		audio.step_voice_levels(1.0 / hz)
		var now: float = audio.pump_telemetry()["voice_levels"].get(id, last)
		largest = maxf(largest, absf(now - last))
		last = now
	t.check("%d Hz: it makes room in steps of at most %.1f dB, and all of it" % [hz, STEP_DB],
		largest > 0.0 and largest <= STEP_DB and is_equal_approx(last - before[id], row["db"]), "largest %.2f dB, %.1f of %.1f dB" % [largest, last - before[id], row["db"]])


func _band(audio, hz: int) -> void:
	var tick := 1000000 / hz
	var due := {}
	var stepped := []
	var late := []
	var inside := 0
	var opened := []
	var darkest := INF
	for i in hz * 40:
		if i == hz * 6:
			audio.radio_play("miniboss", "miniboss", false)
		elif i == hz * 9:
			audio.radio_release()
		elif i == hz * 12:
			audio.ace.commit_warden()
		elif i == hz * 28:
			audio.ace.set_warden_state("open")
		elif i == hz * 32:
			audio.ace.warden_broken()
		var before := {}
		for bus: String in audio.ACE_STEM_BUSES.values():
			before[bus] = _low_pass(bus).cutoff_hz
		audio.step_stem_filters(1.0 / hz)
		audio.advance_device(tick)
		for bus: String in before:
			darkest = minf(darkest, _low_pass(bus).cutoff_hz)
			_note_opening(opened, bus, before[bus], hz)
		var levels: Dictionary = audio.pump_telemetry()["band_levels"]
		for vid: int in levels:
			var player: Dictionary = levels[vid]
			if not due.has(vid):
				due[vid] = 0
				if player["at_s"] > HEAD_S:
					inside += 1
					if player["db"] > UNHEARD_DB:
						stepped.append("%.3f s in at %.1f dB" % [player["at_s"], player["db"]])
			if player["voice_db"] > UNHEARD_DB:
				due[vid] += 1
				if due[vid] == LATE_PICTURES and absf(player["db"] - player["voice_db"]) > 0.1:
					late.append("%.1f of %.1f dB" % [player["db"], player["voice_db"]])
	t.check("%d Hz: players of the band start inside their songs" % hz, inside > 0, "%d players, %d inside" % [due.size(), inside])
	t.check("%d Hz: such a player starts unheard" % hz, stepped.is_empty(), "%d: %s" % [stepped.size(), stepped.slice(0, 3)])
	t.check("%d Hz: and is at its voice's level right after" % hz, late.is_empty(), "%d: %s" % [late.size(), late.slice(0, 3)])
	t.check("%d Hz: a filter of the band closes as a Warden's fight plays" % hz, darkest < DARKENED_HZ, "darkest %.0f Hz, now in %s" % [darkest, audio.ace.section])
	t.check("%d Hz: as it plays, its filters open no faster than they can without a click" % hz, opened.is_empty(), "%d, darkest %.0f Hz: %s" % [opened.size(), darkest, opened.slice(0, 3)])
