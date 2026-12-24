# smoke: solo timeout=360s fixed-fps=60 (18,000 physics steps; the scripted feeds are in music_params_release_game_test)
extends SceneTree

const Game := preload("res://src/game.gd")
const Bot := preload("res://tools/bot_driver.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Music := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("music_params_trace_game_test")
var engaged := false
var broke := false


class PhysicsProbe extends Node:
	var frames := 0
	var seconds := 0.0
	var wrong_step := 0
	# The first few off-step frames and what the engine was set to then. Godot 4.7.2 passes
	# physics_step * Engine.time_scale, exact even through 250 ms stalls, so an off step
	# means something scaled time (a hit stop); the detail names it.
	var wrong_seen: Array = []
	func _physics_process(delta: float) -> void:
		frames += 1
		seconds += delta
		if absf(delta - 1.0 / 60.0) > 0.000001:
			wrong_step += 1
			if wrong_seen.size() < 5:
				wrong_seen.append({"frame": frames, "delta": delta, "time_scale": Engine.time_scale, "ticks": Engine.physics_ticks_per_second})


func _initialize() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	_run.call_deferred()


func _run() -> void:
	_output_fixture()
	if OS.get_environment("KE10_OUTPUT_ONLY") == "1":
		quit(t.verdict())
		return
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.presentation.juice.hit_stop_sink = Callable()
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	if not t.check("Game parameter feed exists", audio.has_method("sample_run_parameters")):
		game.queue_free()
		await process_frame
		quit(t.verdict())
		return
	var bot := Bot.new(game, "skipper", 5)
	game.events.warden_engaged.connect(func(_stage): engaged = true)
	game.events.beacon_unsealed.connect(func(_stage): broke = true)
	bot.start()
	var physics := PhysicsProbe.new()
	root.add_child(physics)
	# The screens feed no parameter, and they take about a tenth of each frame.
	for screen in [game.hud, game.screens, game.notes, game.panel]:
		screen.process_mode = Node.PROCESS_MODE_DISABLED
	var engine = audio.engine
	# A clamp names its feed and raw value: the one red so far (w33 gate, under load) left only a count.
	var feed: Callable = engine.parameter_source
	var out_of_range := []
	engine.parameter_source = func():
		var raw: Dictionary = feed.call()
		for id in raw:
			var value := float(raw[id])
			if out_of_range.size() < 8 and (not is_finite(value) or value < 0.0 or value > 1.0):
				out_of_range.append("%s %s at clock %d" % [id, value, engine.clock])
		return raw
	for frame in 18000:
		bot.tick(1.0 / 60.0)
		await physics_frame
		audio._flush_flow()
		audio._follow_warden()
		audio._follow_escalation()
		audio._pump(Harmony.RATE / 60)
		if frame % 1800 == 0:
			var progress := FileAccess.open(_trace_path("ke10-trace-progress.txt"), FileAccess.WRITE)
			progress.store_string("frame=%d clock=%d engaged=%s broke=%s clamps=%d" % [frame, engine.clock, engaged, broke, engine.parameter_clamps])
			progress.close()
	await process_frame
	var samples: Array = engine.parameter_sample_log
	var changes: Array = engine.parameter_layer_log
	var record := {"schema": "scrapkeep-music-parameters/1", "stage": "park_dam", "physics_hz": 60,
		"physics_frames": physics.frames, "seconds": physics.seconds, "wrong_physics_steps": physics.wrong_step,
		"hit_stop": false, "policy": "skipper", "seed": 5,
		"engaged": engaged, "broke": broke, "sample_count": engine.parameter_sample_count,
		"transport_samples": engine.clock, "transport_steps": engine._parameter_step,
		"run_seconds": game.run.run_time, "bot_outcome": bot.outcome,
		"clamps": engine.parameter_clamps, "samples": samples, "layer_changes": changes,
		"ace_manifest": audio.ace.manifest_source if audio.ace != null else "",
		"ace_layer_changes": audio.ace.parameter_layer_log if audio.ace != null else [], "band_muted": engine.band_muted}
	var trace_path := _trace_path("ke10-park-dam-trace.json")
	var file := FileAccess.open(trace_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(record))
	file.close()
	t.eq("trace runs 18000 actual physics steps", physics.frames, 18000)
	t.check("trace has no scaled physics steps", physics.wrong_step == 0, "%d off-step frames, first %s" % [physics.wrong_step, str(physics.wrong_seen)])
	t.near("trace covers 300 simulation seconds", physics.seconds, 300.0, 0.000001)
	t.check("five-minute trace is recorded", FileAccess.file_exists(trace_path) and not samples.is_empty(), trace_path)
	t.check("trace sampler clamps zero values", engine.parameter_clamps == 0, "%d clamps, first %s" % [engine.parameter_clamps, out_of_range])
	engine.parameter_source = feed
	t.eq("trace records every transport sample", samples.size(), ceili(float(engine._parameter_step) / (Harmony.STEPS_PER_BAR / Music.PARAMETER_SAMPLES_PER_BAR)))
	t.check("trace values stay in range", samples.all(func(s): return s.values.values().all(func(v): return v >= 0.0 and v <= 1.0)))
	t.check("trace has no unflagged mid-phrase changes", changes.all(func(c): return (c.phrase and c.phrase_step % (Harmony.PHRASE_BARS * Harmony.STEPS_PER_BAR) == 0) or MusicRows.danger(c.danger) or (c.get("ultimate", false) and c.phrase_step % Harmony.STEPS_PER_BAR == 0)), str(changes.size()))
	t.check("trace bot engages the dam Warden", engaged, "engaged=%s broke=%s" % [engaged, broke])
	var performing: Array = record.ace_layer_changes
	t.check("performing ACE changes obey phrase danger or ultimate boundary", performing.all(func(c): return c.timing.is_empty() or (c.timing.phrase and c.timing.phrase_step % (Harmony.PHRASE_BARS * Harmony.STEPS_PER_BAR) == 0) or MusicRows.danger(c.danger) or ((c.ultimate or c.get("speed", false)) and c.timing.phrase_step % Harmony.STEPS_PER_BAR == 0)), str(performing.size()))
	print("KE10_TRACE %s samples=%d changes=%d engaged=%s broke=%s" % [trace_path, samples.size(), changes.size(), engaged, broke])
	physics.queue_free()
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _trace_path(filename: String) -> String:
	return ProjectSettings.globalize_path("user://".path_join(filename))


func _output_fixture() -> void:
	var user_dir := ProjectSettings.globalize_path("user://")
	for filename in ["ke10-park-dam-trace.json", "ke10-trace-progress.txt"]:
		var path := _trace_path(filename)
		t.check("trace output stays under user data: %s" % filename, path.is_absolute_path() and path.begins_with(user_dir), path)
