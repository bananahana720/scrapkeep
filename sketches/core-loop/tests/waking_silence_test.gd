extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const T := preload("res://tests/support/t.gd")

# The quiet scene after the win over the Waking is silent: music and room tone are off while it plays, and they
# come back when it is over, when the player goes out in the middle of it.
#
# Evidence limit: the mute of the two buses, not what a speaker gives.

var t := T.new("waking_silence_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _scene()
	t.check("the music plays in the fight", not _silent() and not _muted("Music") and not _muted("Ambient"))
	game.events.quiet_scene.emit(true)
	t.check("quiet_scene(true) takes music and room tone away", _silent() and _muted("Music") and _muted("Ambient") and not _muted("SFX"))
	game.events.quiet_scene.emit(false)
	t.check("quiet_scene(false) brings them back", not _silent() and not _muted("Music") and not _muted("Ambient"))
	for way: Array in [["goes to the title", func(): game.flow.show_title()],
			["starts another run", func(): game.events.run_started.emit("")], ["leaves by the way out", func(): game.flow.end_play_out(true)]]:
		await _scene()
		Harness.module(game, 2).seat_bolt()
		while Harness.module(game, 2).seating() < Finale.PLACE + 0.3:
			await physics_frame
		var quiet := _silent() and _muted("Music")
		way[1].call()
		for i in 3:
			await physics_frame
		t.check("the quiet scene silences the music, and it is back when the player %s" % way[0], quiet and not _silent() and not _muted("Music") and not _muted("Ambient"),
			"silent in the scene %s, after it %s" % [quiet, _silent()])
	t.check("every check was reached", t.checks == 6, "%d of 6" % t.checks)
	game.free()
	quit(t.verdict())


func _scene() -> void:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	Harness.module(game, 2).jump_to_phase(4)
	for i in 30:
		await physics_frame


func _silent() -> bool:
	return game.presentation.audio.stillness


func _muted(bus: String) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))
