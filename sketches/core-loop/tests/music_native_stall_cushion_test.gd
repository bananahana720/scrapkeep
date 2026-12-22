extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Flight := preload("res://tests/support/band_flight.gd")
const T := preload("res://tests/support/t.gd")

# In the live game a frame that stalls gets a cushion of music rendered before it draws. While an
# ultimate's flight has turned the recorded band off, the synth plays and the band keeps time
# silently; the cushion moves both on together, so when the Warden engages, the band comes back and
# pivots into the fight on the engine's bar lines.
#
# A stand-in device steps the music clock at 60, 90 and 120 Hz and stalls one frame where the
# renderer would cushion it, so the live path runs headless. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds.

const STALL_USEC := 300000
const MAX_OFF_BAR_MS := 5.0

var t := T.new("music_native_stall_cushion_test")
var _commits: Array[int] = []


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _stall(hz)
	quit(t.verdict())


func _stall(hz: int) -> void:
	var label := "%d Hz" % hz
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
	var engine = audio.engine
	var tick := 1000000 / hz
	_pump(audio, tick, 3.3)
	Flight.take_off(game)
	t.check("%s: an ultimate's flight turns the band off" % label, not audio.ace_playing() and not engine.band_muted,
		"band %s, synth muted %s" % [audio.ace_playing(), engine.band_muted])
	_pump(audio, tick, 2.0)
	t.check("%s: the silent band keeps the engine's clock through the flight" % label, audio.ace.clock == engine.clock,
		"engine %d, band %d" % [engine.clock, audio.ace.clock])
	var before := "engine %d, band %d" % [engine.clock, audio.ace.clock]
	audio.advance_device(STALL_USEC, false)
	audio.begin_render_draw_window()
	audio.end_render_draw_window()
	var cushioned: int = engine.clock - int(before.split(",")[0].split(" ")[1])
	t.check("%s: the stalled frame's cushion moves the silent band with the engine" % label, cushioned > 0 and audio.ace.clock == engine.clock,
		"before the stall %s; after it engine %d (+%d), band %d" % [before, engine.clock, cushioned, audio.ace.clock])
	_pump(audio, tick, 0.5)
	engine.parameter_commit.connect(func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason == "":
			_commits.append(at))
	game.events.warden_engaged.emit(1)
	# The flight ends with the fight on, so the music it hands back is the Warden's.
	Flight.recall(game)
	_pump(audio, tick, 4.0)
	var ace = audio.ace
	t.check("%s: the stage's band has pivoted into the fight" % label, audio.ace_playing() and ace.mode == "warden" and ace.section not in ["", "calm", "travel", "pivot"],
		"band %s, mode %s, section %s" % [audio.ace_playing(), ace.mode, ace.section])
	_commits.clear()
	var until: int = engine.clock + ace.grid_bar * 8 * 2
	while engine.clock < until:
		audio.advance_device(tick)
	var worst := 0.0
	for at in _commits:
		var into := posmod(at - int(ace.origin), int(ace.grid_bar))
		worst = maxf(worst, minf(into, ace.grid_bar - into) * 1000.0 / 44100.0)
	t.check("%s: phrase commits land on the band's bar lines through the fight" % label, _commits.size() >= 2 and worst <= MAX_OFF_BAR_MS,
		"%d commits, worst %.1f ms off the band's bar" % [_commits.size(), worst])
	t.check("%s: the band keeps the engine's clock through the fight" % label, ace.clock == engine.clock, "engine %d, band %d" % [engine.clock, ace.clock])
	_commits.clear()
	game.queue_free()
	await process_frame


func _pump(audio, tick: int, seconds: float) -> void:
	for i in roundi(seconds * 1000000.0 / tick):
		audio.advance_device(tick)
