extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const SongMissing := preload("res://tests/support/song_missing.gd")
const T := preload("res://tests/support/t.gd")

# In the live game a stalled frame gets a cushion of music as soon as the game notices it, before the
# frame draws: while a burst of new nodes joins the tree, and at a stage's entrance. While a record
# whose recording is missing has turned the recorded band off, the synth plays the ring and the band keeps time silently; each
# cushion moves both on together, and a stage's entrance also warms the next pumps.
#
# A stand-in device steps the music clock at 60, 90 and 120 Hz and stalls one frame where the game
# would notice it. The Oggs are gitignored, so a cloud checkout plays the stub tone tree: this proves
# timing, never how it sounds.

const STALL_USEC := 300000
const NODE_BURST := 16
const STAGE_WARM_PUMPS := 8

var t := T.new("music_native_stall_cushion_entry_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	SongMissing.without("miniboss")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _cushions(hz)
	quit(t.verdict())


func _cushions(hz: int) -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	t.check("%d Hz: the miniboss record turns the band off" % hz, audio.radio_play("miniboss", "miniboss", false) and not audio.ace_playing(),
		"radio %s, band %s" % [audio.radio_hold, audio.ace_playing()])
	_pump(audio, tick, 2.0)
	var label := "%d Hz, a stalled frame while %d nodes join the tree" % [hz, NODE_BURST]
	_band_off(label, audio)
	audio.advance_device(STALL_USEC, false)
	var before: int = engine.clock
	var burst: Array[Node] = []
	for i in NODE_BURST:
		var node := Node.new()
		burst.append(node)
		game.add_child(node)
	_cushioned(label, audio, before)
	for node in burst:
		node.queue_free()
	_pump(audio, tick, 1.0)
	label = "%d Hz, a stalled frame at a stage's entrance" % hz
	_band_off(label, audio)
	audio.advance_device(STALL_USEC, false)
	before = engine.clock
	game.flow.retry_stage()
	_cushioned(label, audio, before)
	t.check("%s: the entrance warms the next pumps" % label, int(audio.pump_telemetry()["warm_pumps"]) == STAGE_WARM_PUMPS,
		"warm pumps %d, want %d" % [int(audio.pump_telemetry()["warm_pumps"]), STAGE_WARM_PUMPS])
	game.queue_free()
	await process_frame


func _band_off(label: String, audio) -> void:
	t.check("%s: the band is off as the frame stalls" % label, not audio.ace_playing(), "radio %s, band %s" % [audio.radio_hold, audio.ace_playing()])


func _cushioned(label: String, audio, before: int) -> void:
	var moved: int = audio.engine.clock - before
	t.check("%s: a cushion of music is rendered before the frame draws" % label, moved > 0, "the music moved %d frames" % moved)
	t.check("%s: the silent band moves with the engine" % label, audio.ace.clock == audio.engine.clock,
		"engine %d, band %d" % [audio.engine.clock, audio.ace.clock])


func _boot() -> Game:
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


func _pump(audio, tick: int, seconds: float) -> void:
	for i in roundi(seconds * 1000000.0 / tick):
		audio.advance_device(tick)
