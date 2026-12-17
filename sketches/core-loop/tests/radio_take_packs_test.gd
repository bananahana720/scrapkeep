extends SceneTree

const AceStub := preload("res://tests/support/ace_stub.gd")
const Game := preload("res://src/game.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# A radio take sounds as itself: with the recorded music on, every catalogue take put on the air
# plays its own pack, never its parent record's pack and never the synth band, whatever the
# parent's source (zone, lounge, miniboss, Warden, boss or menu), on the real game at the title.
# The take Oggs are gitignored; a checkout without them runs on the stub tone tree.

var _t := T.new("radio_take_packs_test")
var _game


func _initialize() -> void:
	if _oggs_in("res://assets/music_ace/take_brindle_afterburner") == 0:
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	await _frames(3)
	var audio = _game.presentation.audio
	audio.bake_now()
	await _frames(2)
	_game.tuning.set_option(Tuning.MUSIC_KEY, "ace")
	var ids := RadioTakes.take_ids()
	var off_air := []
	var wrong := []
	for id in ids:
		if not audio.radio_play(id, RadioTakes.record_of(id)):
			off_air.append(id)
			continue
		var heard := _sounding(audio)
		if heard != id:
			wrong.append("%s plays %s" % [id, heard])
	_t.eq("the catalogue holds 81 takes", ids.size(), 81)
	_t.eq("every take goes on the air", off_air, [])
	_t.eq("every take plays its own pack", wrong, [])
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
