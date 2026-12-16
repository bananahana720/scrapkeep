# smoke: solo timeout=120s
extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# Frame cap rather than a wall clock (sketch-lint L1); headless frames run unpaced.
const WAIT_FRAMES := 6000

var _t := T.new("ace_band_prewarm_test")
var _saved_stem_dir := ""


func _initialize() -> void:
	_saved_stem_dir = MusicRows.stem_dir
	_run.call_deferred()


func _run() -> void:
	_check_muted_short_circuit()
	_check_cue_mix()
	_check_band_return()
	await _check_ace_prewarm_lifecycle()
	MusicRows.stem_dir = _saved_stem_dir
	Audio.reset_for_tests()
	_t.check("ABP-6 teardown clears band tasks and scope",
		not Audio.band_bakes()["held"]
		and int(Audio.band_bakes()["scope"]) == 0
		and int(Audio.band_bakes()["want"]) == 0
		and not SfxBank.bake_cancel,
		"bakes=%s cancel=%s" % [Audio.band_bakes(), SfxBank.bake_cancel])
	quit(_t.verdict())


func _check_cue_mix() -> void:
	# A loud reward can coincide with a beacon while recorded music owns the band.
	var both := MusicEngine.new()
	var reward := MusicEngine.new()
	var beacon := MusicEngine.new()
	for engine: MusicEngine in [both, reward, beacon]:
		engine.band_muted = true
		if engine != reward:
			engine.set_parameter_source(func(): return {"approach": 1.0})
		engine.force_track("level", 2)
		# Keep the same split in the gain ramp on the silent reference.
		engine.schedule_stinger_at("class_up", 83, -120.0 if engine == beacon else 24.0)
	var centred := true
	var isolated := true
	var peak := 0.0
	var overlap := false
	for frames in [511, 1, 2048, 71, 4096, 8191, 1024]:
		both.render(frames)
		reward.render(frames)
		beacon.render(frames)
		isolated = isolated and both.out_stinger == reward.out_stinger and both.out_landmark == beacon.out_landmark
		for i in frames:
			var cue := both.out_stinger[i]
			var hum := both.out_landmark[i]
			centred = centred and cue.x == cue.y and hum.x == hum.y
			peak = maxf(peak, absf(cue.x))
			overlap = overlap or (cue.x != 0.0 and hum.x != 0.0)
	_t.check("Overlapping reward and beacon stay centred and independent through the limiter",
		centred and isolated and overlap and peak > 0.75 and peak <= 1.0,
		"centred=%s isolated=%s overlap=%s peak=%.3f" % [centred, isolated, overlap, peak])


func _check_band_return() -> void:
	# Keep the melody and bass in time. Drum hits that fell under the other track stay there.
	for theme in [0, 1, 2]:
		for offset in [Harmony.BEAT - 441, Harmony.BEAT, Harmony.BEAT * 2 + 777]:
			var steady := MusicEngine.new()
			var returning := MusicEngine.new()
			for engine: MusicEngine in [steady, returning]:
				engine.force_track("level", theme)
				engine.set_pressure(0.25 if theme == 1 else 0.0)
				engine.solo = [MusicEngine.KEYS, MusicEngine.SUB, MusicEngine.REESE, MusicEngine.LEAD,
					MusicEngine.ARP, MusicEngine.WARM, MusicEngine.WOB, MusicEngine.PAD,
					MusicEngine.CHOIR, MusicEngine.COUNTER, MusicEngine.FLEET]
			returning.band_muted = true
			_render_chunks(steady, offset)
			_render_chunks(returning, offset)
			returning.band_muted = false
			steady.render(384)
			returning.render(384)
			var error := 0.0
			for i in range(256, 384):
				error = maxf(error, steady.out_music[i].distance_to(returning.out_music[i]))
			_t.check("theme %d returns in phase at sample %d" % [theme, offset],
				_peak(steady.out_music) > 0.01 and error < 0.01, "sample error %.5f" % error)


func _check_muted_short_circuit() -> void:
	# The gameplay stinger is audible even with the band muted. Its ten notes belong to the cue.
	SfxBank.samples_at("class_up", Harmony.STEP, 0, 2)
	Synth.clear_note_cache()
	var engine := MusicEngine.new()
	engine.band_muted = true
	var params := {"approach": 1.0, "threat": 0.0, "armour": 1.0, "speed": 0.6}
	engine.set_parameter_source(func() -> Dictionary:
		return params)
	engine.force_track("level", 2)
	engine.render(1)
	params["threat"] = 0.9
	engine.set_pressure(0.9)
	var sting_at := engine.next_beat()
	engine.schedule_stinger_at("class_up", sting_at)
	var peak_stinger := 0.0
	var peak_landmark := 0.0
	var peaks := _render_chunks(engine, engine.bar_len() * 10)
	peak_stinger = maxf(peak_stinger, float(peaks["stinger"]))
	peak_landmark = maxf(peak_landmark, float(peaks["landmark"]))
	engine.force_track("brindle", 2, "2", true)
	var drop_at := engine.drop_now(1, 1.0)
	_render_chunks(engine, engine.bar_len() * 2)
	var hit_at := engine.death_break()
	_render_chunks(engine, engine.bar_len())
	var muted_keys := Synth.cached_note_keys()
	var has_drop_end := engine.events_log.any(func(e: Array) -> bool: return e[0] == "drop_end")
	var has_hit := engine.events_log.any(func(e: Array) -> bool: return e[0] == "hit" and int(e[1]) == hit_at)
	var has_gameplay_sting := engine.stinger_starts.any(func(s: Array) -> bool: return s[0] == "class_up" and int(s[1]) == sting_at)
	var has_music_sting := engine.stinger_starts.any(func(s: Array) -> bool: return s[0] == "music_pressure")
	var hum_sound := String(EventKinds.world_row("landmark_hum").get("sound", ""))
	_t.check("ABP-1 muted band renders zero Synth keys while preserving drops, hits, stingers, and landmark hum",
		muted_keys.is_empty()
		and drop_at >= 0 and has_drop_end and has_hit
		and has_gameplay_sting and has_music_sting
		and peak_stinger > 0.001
		and (hum_sound.is_empty() or peak_landmark > 0.001),
		"keys=%d drop_end=%s hit=%s sting=%s music_sting=%s stinger_peak=%.4f landmark_peak=%.4f" % [
			muted_keys.size(), has_drop_end, has_hit, has_gameplay_sting, has_music_sting, peak_stinger, peak_landmark])

	# Planted falsifier: unmuting the same engine immediately renders cold organ/pad keys.
	engine.band_muted = false
	engine.force_track("brindle", 2, "2", true)
	engine.render(engine.bar_len() * 2)
	var unmuted_keys := Synth.cached_note_keys()
	var has_organ := unmuted_keys.any(func(k: String) -> bool: return k.begins_with("organ:"))
	var has_pad := unmuted_keys.any(func(k: String) -> bool: return k.begins_with("pad:"))
	_t.check("ABP-1 falsifier: unmuting renders organ and pad keys on demand",
		has_organ and has_pad,
		"keys=%d organ=%s pad=%s" % [unmuted_keys.size(), has_organ, has_pad])


func _check_ace_prewarm_lifecycle() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	var audio = game.audio()

	# Start clean with bakes_ahead enabled so the verified-ACE title boot runs under the new contract:
	# pre-baked SFX/stingers load without starting procedural Synth band bakes.
	Audio.reset_for_tests()
	Synth.clear_note_cache()
	audio.bakes_ahead = true
	audio.sound_ready = false
	var ready := await _wait_ready(audio)
	var title_bakes := Audio.band_bakes()
	_t.check("ABP-2 verified ACE title prewarm skips Synth band bake",
		ready and audio.ace_verified()
		and not bool(title_bakes["held"])
		and int(title_bakes["scope"]) == 0
		and int(title_bakes["want"]) == 0,
		"ready=%s verified=%s bakes=%s" % [ready, audio.ace_verified(), title_bakes])

	var ace_keys := Synth.cached_note_keys()
	var stingers_warm := SfxBank.cached_at("synergy_fanfare", Harmony.BOSS_STEP) \
		and SfxBank.cached_at("class_up", Harmony.BOSS_STEP) \
		and SfxBank.cached_at("boss_phase", Harmony.BOSS_STEP) \
		and SfxBank.cached_at("build_riser", Harmony.BOSS_STEP)
	_t.check("ABP-2 verified ACE skips procedural Synth keys while keeping boss-step stingers warm",
		ace_keys.is_empty() and stingers_warm,
		"keys=%d stingers_warm=%s" % [ace_keys.size(), stingers_warm])

	# ABP-3: Forced skip into Stage 1 + Stage 1 Warden keeps ACE active, skips Synth band bakes, and preserves mute/SFX.
	game.events.run_started.emit("sable")
	game.events.stage_entered.emit(1, false)
	for _i in 6:
		await process_frame
	game.events.warden_engaged.emit(1)
	await process_frame
	var warden_bakes := Audio.band_bakes()
	var warden_skips_band: bool = not bool(warden_bakes["held"]) and int(warden_bakes["scope"]) == 0 and int(warden_bakes["want"]) == 0 and not bool(warden_bakes["running"])
	var sfx_before: int = audio.cue_log_total
	audio.play("ui_click")
	var sfx_ok: bool = int(audio.cue_log_total) > sfx_before and SfxBank.stream("ui_click") != null
	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	audio.muted = true
	audio.set_volume("Music", audio.volumes["Music"])
	var muted_ok := AudioServer.is_bus_mute(music_bus) and AudioServer.is_bus_mute(sfx_bus)
	audio.muted = false
	audio.set_volume("Music", audio.volumes["Music"])
	var unmuted_ok := not AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(sfx_bus)
	_t.check("ABP-3 forced skip + Stage 1 Warden keep ACE, skip Synth band, and preserve mute/SFX",
		bool(audio.ace_playing()) and warden_skips_band and sfx_ok and muted_ok and unmuted_ok and Synth.cached_note_keys().is_empty(),
		"ace=%s warden_bakes=%s sfx=%s mute=%s/%s keys=%d" % [audio.ace_playing(), warden_bakes, sfx_ok, muted_ok, unmuted_ok, Synth.cached_note_keys().size()])

	# ABP-4: Entering a world-last stage under verified ACE still skips Synth band bakes while keeping ACE active.
	game.events.stage_entered.emit(2, false)
	await process_frame
	var stage2_bakes := Audio.band_bakes()
	_t.check("ABP-4 world-last stage under verified ACE keeps Synth band unbaked",
		bool(audio.ace_playing()) and not bool(stage2_bakes["held"]) and int(stage2_bakes["scope"]) == 0
		and int(stage2_bakes["want"]) == 0 and Synth.cached_note_keys().is_empty(),
		"ace=%s bakes=%s keys=%d" % [audio.ace_playing(), stage2_bakes, Synth.cached_note_keys().size()])

	# ABP-5a: Runtime ace -> synth switch triggers the full Synth band bake, switches cached roam spin,
	# and completes with warm Highdraft/Mind cues, Stage 1/2 accents, and Weir/Brindle organs/pads/wobbles.
	Audio.reset_for_tests()
	Synth.clear_note_cache()
	audio.sound_ready = false
	await _wait_ready(audio)
	var bakes_before_switch := Audio.band_bakes()
	var keys_before_switch := Synth.cached_note_keys().size()
	var spun_ace: bool = audio.spin("roam-1-1")
	await process_frame
	var ace_before_switch: bool = bool(audio.ace_playing())
	game.tuning.set_option(Tuning.MUSIC_KEY, "synth")
	await process_frame
	var switch_bakes := Audio.band_bakes()
	var spun_synth: bool = audio.spin("roam-1-1")
	await process_frame
	audio.engine.render(4096)
	var switch_peak := _peak(audio.engine.out_music)
	var switch_spin_ok: bool = spun_ace and ace_before_switch and spun_synth \
		and not bool(audio.ace_playing()) and not bool(audio.engine.band_muted) and switch_peak > 0.01
	_t.check("ABP-5 runtime ace-to-synth switch requests full band immediately and switches cached roam spin",
		not bool(bakes_before_switch["held"]) and int(bakes_before_switch["scope"]) == 0 and keys_before_switch == 0
		and not bool(audio.ace_verified()) and bool(switch_bakes["held"]) and int(switch_bakes["want"]) == 2 and switch_spin_ok,
		"before=%s keys=%d verified=%s after=%s spin_ok=%s peak=%.4f" % [bakes_before_switch, keys_before_switch, audio.ace_verified(), switch_bakes, switch_spin_ok, switch_peak])
	audio.stop_spin()
	Audio.reset_band_tasks()
	var after_bakes := Audio.band_bakes()
	_t.check("Highdraft reward and Mind phase cues are ready after switching to synth",
		SfxBank.cached_at("class_up", Harmony.STEP, 5, 2)
		and SfxBank.cached_at("synergy_fanfare", Harmony.BOSS_STEP, 5, 2)
		and SfxBank.cached_at("boss_phase", MusicEngine.PHASE3_STEP, 5, 2))
	var before_synth_drive := _key_set(Synth.cached_note_keys())
	_drive_stage_accents()
	_drive_weir_and_brindle()
	var after_synth_keys := Synth.cached_note_keys()
	var cold_stage_chords := _new_chord_keys(before_synth_drive, after_synth_keys)
	var cold_late := _new_late_keys(before_synth_drive, after_synth_keys)
	_t.check("ABP-5 runtime ace-to-synth bake completes full band with zero cold accents, organs, pads, or wobbles",
		int(after_bakes["scope"]) == 2 and not bool(after_bakes["running"]) and cold_stage_chords.is_empty() and cold_late.is_empty(),
		"after=%s cold_stage=%s cold_late=%s" % [after_bakes, cold_stage_chords.slice(0, 6), cold_late.slice(0, 6)])

	# ABP-5b: Missing ACE stems bypass stage-only scope, start full band immediately, and cover Stage 1/2 accents cold.
	game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	MusicRows.stem_dir = "user://ace_band_prewarm_missing"
	Audio.reset_for_tests()
	Synth.clear_note_cache()
	audio.sound_ready = false
	await _wait_ready(audio)
	var missing_bakes := Audio.band_bakes()
	Audio.reset_band_tasks()
	var before_full_stage := _key_set(Synth.cached_note_keys())
	_drive_stage_accents()
	var cold_full_stage := _new_chord_keys(before_full_stage, Synth.cached_note_keys())
	_t.check("ABP-5 missing ACE stems start full band immediately and cover Stage 1/2 accents with zero cold chords",
		not bool(audio.ace_verified()) and int(missing_bakes["scope"]) == 2 and int(missing_bakes["want"]) == 2 and cold_full_stage.is_empty(),
		"verified=%s bakes=%s cold=%s" % [audio.ace_verified(), missing_bakes, cold_full_stage.slice(0, 6)])

	root.remove_child(game)
	game.free()


func _wait_ready(audio) -> bool:
	for _i in WAIT_FRAMES:
		if audio.sound_ready:
			return true
		await process_frame
	return bool(audio.sound_ready)


func _drive_stage_accents() -> void:
	for theme in [0, 1]:
		var e := MusicEngine.new()
		e.force_track("level", theme)
		e.set_pressure(0.85)
		e.render(e.bar_len() * 4)
		e.start_build(1.5, true)
		e.render(e.bar_len() * 2)
		e.drop_now(2, 0.9, {}, theme)
		e.render(e.bar_len() * 3)
		e.force_track("warden", theme, "open", true)
		e.hold_dominant(true)
		e.render(e.bar_len() * 2)
		e.hold_dominant(false)
		e.force_track("warden", theme, "lift", true)
		e.drop_now(2, 0.9, {}, -1, {"key": 1})
		e.render(e.bar_len() * 3)
		e.force_track("warden", theme, "break", true)
		e.render(e.bar_len() * 2)
		e.force_track("miniboss", theme)
		e.set_pressure(0.85)
		e.drop_now(4, 0.9, {}, -1, {"key": 1})
		e.render(e.bar_len() * 5)
		e.death_break()
		e.render(e.bar_len())
		e.schedule_cadence(e.clock)
		e.render(e.bar_len() * 2)


func _drive_weir_and_brindle() -> void:
	var weir := MusicEngine.new()
	weir.force_track("level", 2)
	weir.set_pressure(0.9)
	weir.render(weir.bar_len() * 8)
	weir.force_track("warden", 2, "lift", true)
	weir.drop_now(2, 0.9, {}, -1, {"key": 1})
	weir.render(weir.bar_len() * 4)
	weir.force_track("miniboss", 2)
	weir.drop_now(4, 0.9, {}, -1, {"key": 1})
	weir.render(weir.bar_len() * 5)
	for section in ["1", "2", "3", "chase"]:
		var b := MusicEngine.new()
		b.force_track("brindle", 0, section, true)
		b.render(1)
		b.render(b.bar_len() * 4)
		for step in [[0.6, false, 0.0], [1.0, true, 0.2], [1.0, true, 0.6], [1.0, true, 1.0]]:
			if section == "chase":
				b.chase(step[0])
			else:
				b.brindle_hp(step[0], step[1], step[2])
			b.render(b.bar_len() * 4)
		b.victory()
		b.render(b.bar_len() * 8)


func _key_set(keys: Array) -> Dictionary:
	var set := {}
	for k in keys:
		set[k] = true
	return set


func _new_chord_keys(before: Dictionary, after: Array) -> Array:
	var cold: Array = []
	for k in after:
		var ks := String(k)
		if not before.has(ks) and (ks.begins_with("chord:") or ks.begins_with("pad:")
				or ks.begins_with("stabB:") or ks.begins_with("stabD:")
				or ks.begins_with("organ:") or ks.begins_with("wob:")):
			cold.append(ks)
	return cold


func _new_late_keys(before: Dictionary, after: Array) -> Array:
	var cold: Array = []
	for k in after:
		var ks := String(k)
		if not before.has(ks) and (ks.begins_with("organ:") or ks.begins_with("pad:")
				or ks.begins_with("wob:") or ks.begins_with("chord:")
				or ks.begins_with("stabB:") or ks.begins_with("stabD:")):
			cold.append(ks)
	return cold


func _render_chunks(engine: MusicEngine, total_frames: int) -> Dictionary:
	var peak_stinger := 0.0
	var peak_landmark := 0.0
	var done := 0
	while done < total_frames:
		var n := mini(4096, total_frames - done)
		engine.render(n)
		done += n
		peak_stinger = maxf(peak_stinger, _peak(engine.out_stinger))
		peak_landmark = maxf(peak_landmark, _peak(engine.out_landmark))
	return {"stinger": peak_stinger, "landmark": peak_landmark}


func _peak(buf: PackedVector2Array) -> float:
	var best := 0.0
	for s in buf:
		best = maxf(best, maxf(absf(s.x), absf(s.y)))
	return best
