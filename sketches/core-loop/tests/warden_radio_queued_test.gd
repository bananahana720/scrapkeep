extends SceneTree

const Game := preload("res://src/game.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A radio record queues its own changes to the music: the title record turns the synth to its
# menu groove, the lounge record softens it at the next bar. When the record gives the music
# back, at a Warden's engage or when the player turns the radio off, those changes go with it,
# and what play has queued still plays.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves state and timing, never how it sounds.

var t: T


# Each case boots a game per rate, so turning the radio off runs as its own slice,
# radio_release_queued_test.gd.
func _cases() -> Array:
	return [_title_then_engage, _lounge_then_engage]


func _suite() -> String:
	return "warden_radio_queued_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for case: Callable in _cases():
			await case.call(hz)
	quit(t.verdict())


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


func _title_then_engage(hz: int) -> void:
	var label := "%d Hz, the title record and the Warden's engage in one frame" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	t.check("%s: the record plays" % label, audio.radio_play("title", "title", false))
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, 4.0)
	t.check("%s: the synth plays the fight, not the menu" % label, engine.mode == MusicEngine.PLAY and engine.track == "warden",
		"mode %s, track %s" % [MusicEngine.MODE_NAMES[engine.mode], engine.track])
	t.check("%s: on-beat hits are graded through the fight" % label, is_finite(audio.beat_offset_s()), "beat offset %s" % audio.beat_offset_s())
	game.queue_free()
	await process_frame


func _lounge_then_engage(hz: int) -> void:
	var label := "%d Hz, the lounge record and the Warden's engage in one frame" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	t.check("%s: the record plays" % label, audio.radio_play("lounge", "lounge", false))
	game.events.warden_engaged.emit(1)
	var lounge_from := -1
	var until: int = engine.clock + 44100 * 4
	while engine.clock < until:
		audio.advance_music(mini(frame, until - engine.clock))
		if engine.lounge and lounge_from < 0:
			lounge_from = engine.clock
	t.check("%s: no moment of the fight is played as the lounge" % label, lounge_from < 0 and engine.track == "warden",
		"lounge from frame %d, track %s" % [lounge_from, engine.track])
	game.queue_free()
	await process_frame


func _release_keeps_play(hz: int) -> void:
	var label := "%d Hz, the radio turned off with a stinger queued" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 2.0)
	t.check("%s: the record plays" % label, audio.radio_play("roam-1-2", "roam-1-2", false))
	_pump(audio, frame, 2.0)
	var due: int = engine.schedule_stinger("stage_entered")
	audio.radio_release()
	_pump(audio, frame, 2.0)
	t.check("%s: the stinger still plays" % label, engine.stinger_starts.any(func(s): return s[0] == "stage_entered" and int(s[1]) >= due),
		"due at %d; stingers since: %s" % [due, engine.stinger_starts.filter(func(s): return int(s[1]) >= due)])
	t.check("%s: the stage's band is back" % label, audio.radio_hold == "" and audio.ace_playing() and engine.mode == MusicEngine.PLAY,
		"radio %s, band %s, mode %s" % [audio.radio_hold, audio.ace_playing(), MusicEngine.MODE_NAMES[engine.mode]])
	game.queue_free()
	await process_frame


func _pump(audio, frame: int, seconds: float) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
