extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# An ultimate that is still in flight when a Warden engages keeps the music until it lands: the
# recorded band stays off through its build, its drop plays, and then the stage's band comes back
# into the fight on the engine's bar lines. It goes the same way from the stage and from a radio
# record that gives the music back at the engage.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds.

const MAX_OFF_BAR_MS := 5.0

var t: T
var _commits: Array[int] = []


# "" is the stage itself, with no record. Each case boots a game per rate, so each record runs as
# its own slice: warden_ultimate_engage_roam_test.gd and warden_ultimate_engage_miniboss_test.gd.
func _records() -> Array:
	return [""]


func _suite() -> String:
	return "warden_ultimate_engage_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for record in _records():
			await _cross(hz, record)
	quit(t.verdict())


func _cross(hz: int, record: String) -> void:
	var label := "%d Hz, %s" % [hz, "from the stage" if record == "" else "from the %s record" % record]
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
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.3)
	if record != "":
		t.check("%s: the record plays" % label, audio.radio_play(record, record, false))
		_pump(audio, frame, 2.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 2.2)
	t.check("%s: the band stays off while the ultimate is in flight" % label, not audio.ace_playing() and audio.radio_hold == "",
		"band %s, radio %s" % [audio.ace_playing(), audio.radio_hold])
	engine.parameter_commit.connect(func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason == "":
			_commits.append(at))
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_pump(audio, frame, 10.0)
	var ace = audio.ace
	t.check("%s: after the ultimate's drop the stage's band plays the fight" % label,
		audio.ace_playing() and ace.mode == "warden" and engine.track == "warden",
		"band %s, mode %s, section %s, engine %s/%s" % [audio.ace_playing(), ace.mode, ace.section, engine.track, engine.section])
	_commits.clear()
	var until: int = engine.clock + ace.grid_bar * 8 * 2 + frame
	while engine.clock < until:
		audio.advance_music(mini(frame, until - engine.clock))
	var worst := 0.0
	for at in _commits:
		var into := posmod(at - int(ace.origin), int(ace.grid_bar))
		worst = maxf(worst, minf(into, ace.grid_bar - into) * 1000.0 / 44100.0)
	t.check("%s: phrase commits land on the band's bar lines through the fight" % label, _commits.size() >= 2 and worst <= MAX_OFF_BAR_MS,
		"%d commits, worst %.1f ms off the band's bar" % [_commits.size(), worst])
	_commits.clear()
	game.queue_free()
	await process_frame


func _pump(audio, frame: int, seconds: float) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
