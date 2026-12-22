# smoke: solo timeout=240s
extends SceneTree

# The beaten pump and its half second of silence belong to the Flume. Both must be gone after
# every way out of the park, and the wreck must still stand while the player rides out.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
const IN_THE_SILENCE_S := 0.45
var t := T.new("flume_pump_leaves_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(3)
	await _leave("a retry", func(): game.flow.retry_stage())
	await _leave("the next park", func(): game.flow.enter_stage(3, Vector3.ZERO, false))
	await _leave("the end of the run", func(): game.flow.end_run_summary(false))
	await _leave("the title", func(): game.flow.show_title())
	await _leave("Brindle's arena", func(): game.flow.enter_boss(Vector3.ZERO))
	quit(t.verdict())


func _leave(way: String, go: Callable) -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(4)
	var w = game.flow.warden
	var view := View.new()
	w.add_child(view)
	view.build(w)
	var before := _mix()
	view.break_span(3, w.world_root)
	await _frames(roundi(Engine.physics_ticks_per_second * IN_THE_SILENCE_S))
	var added := _mix().filter(func(effect): return effect not in before)
	t.eq("%s: the silence is on when the player leaves" % way, added.size(), 1)
	t.check("%s: the wreck still stands on the ride out" % way, is_instance_valid(view) and view.is_visible_in_tree())
	go.call()
	await _frames(3)
	t.check("%s: the wreck is gone" % way, not is_instance_valid(view))
	t.check("%s: the sound is back" % way, not added.any(func(effect): return effect in _mix()))
	if is_instance_valid(view):
		view.free()


func _mix() -> Array:
	return range(AudioServer.get_bus_effect_count(0)).map(func(i): return AudioServer.get_bus_effect(0, i))
