extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A radio record the player pinned keeps the music through a Warden's engage. A sectioned record, one
# whose band plays the stage's sections, keeps playing them as it was: it never pivots into its own
# Warden fight, and the record stays held.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves the band's state, never how it sounds.

const RECORD := "roam-1-2"

var t := T.new("warden_radio_pinned_engage_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _pinned_through_the_engage(hz)
	quit(t.verdict())


func _pinned_through_the_engage(hz: int) -> void:
	var label := "%d Hz, the %s record pinned" % [hz, RECORD]
	var game := _boot()
	var audio = game.presentation.audio
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.0)
	t.check("%s: the record plays" % label, audio.radio_play(RECORD, RECORD, true) and audio.radio_pinned)
	_pump(audio, frame, 2.0)
	var ace = audio.ace
	var mode: String = ace.mode
	t.check("%s: its band plays the stage's sections" % label, audio.ace_playing() and mode == "level", "band %s, mode %s, section %s" % [audio.ace_playing(), mode, ace.section])
	game.events.warden_engaged.emit(1)
	t.check("%s: the engage plans no pivot for the record's band" % label, ace.pending.get("section", "") != "pivot",
		"pending %s" % ace.pending.get("section", ""))
	_pump(audio, frame, 3.0)
	ace = audio.ace
	t.check("%s: the record is still held" % label, audio.radio_hold == RECORD and audio.radio_pinned, "radio %s, pinned %s" % [audio.radio_hold, audio.radio_pinned])
	t.check("%s: its band plays on as it was" % label, audio.ace_playing() and ace.mode == mode and ace.section not in ["pivot", "build"],
		"band %s, mode %s (was %s), section %s" % [audio.ace_playing(), ace.mode, mode, ace.section])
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
