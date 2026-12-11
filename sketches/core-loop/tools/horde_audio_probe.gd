# Use a real audio driver, an isolated profile and the headless display driver.
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const WINDOW_USEC := 2500000
const CROWD := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		push_error("The horde audio probe needs a running audio device.")
		quit(2)
		return
	Engine.max_fps = 60
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.tuning.set_option("music", "synth")
	var audio = game.presentation.audio
	audio.bake_now()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	var ball: Vector3 = game.player.shown_position()
	for i in CROWD:
		var at := ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / CROWD) * 20.0
		game.combat.spawn_enemy("chaser", at).set_hitstop_frozen(true)
	var bus := AudioServer.get_bus_index("Music")
	var tap := AudioEffectCapture.new()
	tap.buffer_length = 4.0
	AudioServer.add_bus_effect(bus, tap)
	var ok := true
	for rate in [60, 90, 120]:
		var passed: bool = await _record(game, tap, rate)
		ok = ok and passed
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	game.free()
	await process_frame
	quit(0 if ok else 1)


func _record(game, tap: AudioEffectCapture, rate: int) -> bool:
	Engine.max_fps = rate
	for i in 55:
		await process_frame
	tap.clear_buffer()
	var audio = game.presentation.audio
	var playback := audio.get_node("MusicStream").get_stream_playback() as AudioStreamGeneratorPlayback
	var hits := audio.get_node("StingerStream").get_stream_playback() as AudioStreamGeneratorPlayback
	var start_sample: int = audio.engine.clock
	var start_skips := playback.get_skips()
	var start_hits := hits.get_skips()
	var frames := 0
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < WINDOW_USEC:
		await process_frame
		frames += 1
	var duration := (Time.get_ticks_usec() - start) * 0.000001
	var lost := playback.get_skips() - start_skips
	var missed := hits.get_skips() - start_hits
	var written: int = audio.engine.clock - start_sample
	var data := tap.get_buffer(tap.get_frames_available())
	var peak := 0.0
	var power := 0.0
	var flat := 0
	var longest := 0
	for sample in data:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		power += sample.length_squared()
		flat = flat + 1 if sample == Vector2.ZERO else 0
		longest = maxi(longest, flat)
	var ratio := float(written) / (duration * Harmony.RATE)
	var output_hz := AudioServer.get_mix_rate()
	var crowd: int = game.combat.spatial_hash.size()
	var ace_live: bool = audio.ace != null and audio.ace.active()
	var fps := frames / duration
	print("MUSIC_PUMP ", JSON.stringify({
		"rate": rate, "wall_fps": fps, "server": AudioServer.get_driver_name(),
		"output_hz": output_hz, "engine_hz": Harmony.RATE, "samples": written, "speed": ratio,
		"skips": lost, "stinger_skips": missed, "peak": peak, "rms": sqrt(power / maxi(2, data.size() * 2)),
		"longest_zero": longest, "frames": data.size(), "ace_live": ace_live, "crowd": crowd,
	}))
	return lost == 0 and missed == 0 and not ace_live and absf(ratio - 1.0) <= 0.04 \
		and peak >= 0.001 and peak < 1.0 and data.size() >= output_hz * duration * 0.95 \
		and crowd >= CROWD and absf(fps / rate - 1.0) <= 0.05
