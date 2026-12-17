extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const Activities := preload("res://src/world/activities.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# The stand-in device is the door headless tests take to the live game's music paths. Opened next to a
# park's landmark, with its hum playing and the recorded band leading, it starts the music ring and the
# stinger ring holding the same number of frames, with no script error. Its first step then moves the
# music clock on by that step, at 60, 90 and 120 Hz, with the band's clock alongside the engine's.
# The Oggs are gitignored, so a cloud checkout plays the stub tone tree: this proves timing, never sound.

var t := T.new("music_stand_in_door_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _door_by_the_landmark(hz)
	quit(t.verdict())


func _door_by_the_landmark(hz: int) -> void:
	var label := "%d Hz, the door opened by a landmark" % hz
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
	var engine = audio.engine
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % game.flow.stage_def().get("map", ""))
	if not t.check("%s: the stage is a park with a landmark" % label, graph != null):
		game.queue_free()
		await process_frame
		return
	game.player.reset_to(graph.position(graph.beacon_node))
	var phrase: int = engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	var until: int = engine.clock + phrase * 2
	while engine.clock < until and not engine.landmark_live():
		audio.advance_music(mini(int(44100.0 / hz), until - engine.clock))
	t.check("%s: the landmark hums under the recorded band" % label, engine.landmark_live() and audio.ace_playing() and engine.band_muted,
		"hum %s, band %s, synth muted %s" % [engine.landmark_live(), audio.ace_playing(), engine.band_muted])
	audio.stand_in_device()
	var rings: Dictionary = audio.pump_telemetry()
	t.check("%s: the music and stinger rings start holding the same frames" % label,
		int(rings["music_queued"]) > 0 and rings["music_queued"] == rings["stinger_queued"],
		"music ring %d frames, stinger ring %d" % [rings["music_queued"], rings["stinger_queued"]])
	var usec := 1000000 / hz
	var before: int = engine.clock
	audio.advance_device(usec)
	var step := int(usec * Harmony.RATE / 1000000)
	t.check("%s: the first step moves the music clock on by one step" % label, engine.clock - before == step and bool(audio.pump_telemetry()["native_ace"]),
		"moved %d frames, want %d; live path %s" % [engine.clock - before, step, audio.pump_telemetry()["native_ace"]])
	t.check("%s: the band's clock stays on the engine's" % label, audio.ace.clock == engine.clock, "band %d, engine %d" % [audio.ace.clock, engine.clock])
	game.queue_free()
	await process_frame
