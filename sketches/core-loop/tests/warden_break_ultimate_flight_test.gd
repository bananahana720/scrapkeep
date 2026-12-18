extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A Warden that breaks while an ultimate is in flight. The break plays its drop and its kill cadence,
# which take the music back to the stage's track at the stage's tempo; the ultimate's landing lands
# inside that drop and takes nothing away from it, whether it lands as the drop begins or well inside
# it, from the stage and from a radio record that gave the music back at the engage.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves the music's state, never how it sounds.

const AFTER_BREAK := 24.0

var t := T.new("warden_break_ultimate_flight_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _break_in_flight(hz, "", 0.3)
		await _break_in_flight(hz, "", 4.0)
		await _break_in_flight(hz, "roam-1-2", 0.3)
	quit(t.verdict())


func _break_in_flight(hz: int, record: String, land_after: float) -> void:
	var label := "%d Hz, %s, landing %.1f s after the break" % [hz, "from the stage" if record == "" else "from the %s record" % record, land_after]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	var stage_step: int = engine.step_len
	_pump(audio, frame, 3.3)
	if record != "":
		t.check("%s: the record plays" % label, audio.radio_play(record, record, false))
		_pump(audio, frame, 2.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.0)
	t.check("%s: the Warden's fight plays when it breaks" % label, engine.track == "warden", "engine %s/%s" % [engine.track, engine.section])
	var broke: int = engine.clock
	game.events.beacon_unsealed.emit(1)
	_pump(audio, frame, land_after)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 1.0)
	var dropped: bool = engine.events_log.any(func(e): return e[0] == "drop_end" and int(e[1]) > broke) or engine.in_drop()
	t.check("%s: the break plays its drop" % label, dropped and engine.track == "warden", "engine %s/%s, in a drop %s" % [engine.track, engine.section, engine.in_drop()])
	_pump(audio, frame, AFTER_BREAK)
	t.check("%s: the music is back on the stage's track at the stage's tempo" % label, engine.track == "level" and engine.step_len == stage_step,
		"engine %s/%s, step %d (the stage's %d)" % [engine.track, engine.section, engine.step_len, stage_step])
	t.check("%s: the ultimate's lift is over" % label, not engine.ultimate_lift, "lift %s" % engine.ultimate_lift)
	game.queue_free()
	await process_frame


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
	return game


func _pump(audio, frame: int, seconds: float) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
