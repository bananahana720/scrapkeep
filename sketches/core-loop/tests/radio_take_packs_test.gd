extends SceneTree

const Game := preload("res://src/game.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# A radio take sounds as itself: with the recorded music on, a take put on the air plays its own
# pack, never its parent record's pack and never the synth band, whatever the parent's source.
# One take under a menu record and one under a boss record, on the real game at the title.
# Needs the take Oggs (gitignored); without them it is skipped.

var _t := T.new("radio_take_packs_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	await _frames(3)
	var audio = _game.presentation.audio
	audio.bake_now()
	await _frames(2)
	if _oggs_in("res://assets/music_ace/take_brindle_afterburner") == 0:
		_t.skip("every take plays its own pack", "no take Oggs under res://assets/music_ace")
		quit(_t.verdict())
		return
	_game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	for id in ["take-lights-on-late-set", "take-brindle-afterburner"]:
		_t.check("%s goes on the air" % id, audio.radio_play(id, RadioTakes.record_of(id)))
		_t.eq("%s plays its own pack" % id, _sounding(audio), id)
	quit(_t.verdict())


func _sounding(audio) -> String:
	if audio.ace_playing():
		return String(audio.music_state()["pack"])
	return "synth %s" % audio.engine.track


func _oggs_in(dir: String) -> int:
	var n := 0
	for file in DirAccess.get_files_at(dir):
		n += 1 if file.ends_with(".ogg") else 0
	return n


func _frames(n: int) -> void:
	for i in n:
		await process_frame
