extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# audio.advance_music(frames) lets a caller without live output drive the music transport: one
# call renders all the frames it is given, however many, the way that many frames of play would.
# Frame sizes for 60, 90 and 120 Hz, then a second and more in one call.

var t := T.new("audio_advance_music_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	for frames in [735, 490, 367, 44100, 100000]:
		var from: int = audio.engine.clock
		audio.advance_music(frames)
		t.check("one call advances the music by %d frames" % frames, audio.engine.clock - from == frames, "advanced %d" % (audio.engine.clock - from))
	game.queue_free()
	await process_frame
	quit(t.verdict())
