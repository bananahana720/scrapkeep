extends SceneTree

# The world announces what comes, by sound and light. The display writes no line about it: a place
# gets its mark, and what has no place gets nothing.

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("ui_event_line_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _announce(id: String, lead: float, at: Vector3) -> String:
	var hud = _game.hud
	hud.clear_toasts()
	_game.events.event_announced.emit(id, lead, at)
	var said: String = hud.toast_on_screen()
	for i in 240:
		await process_frame
		if said == "":
			said = hud.toast_on_screen()
	return said


func _run() -> void:
	for i in 5:
		await process_frame
	var marks = _game.hud.edge_markers
	for id in ["dome_lightning", "powerhouse_boiler", "stocktake_muster", "surge_run"]:
		_t.eq("%s with no place says no word" % id, await _announce(id, 9.0, Vector3.INF), "")
		_t.eq("and has no mark", marks.incoming_targets().size(), 0)
	_t.eq("an event with a place says no word either", await _announce("dome_lightning", 9.0, Vector3(40.0, 3.0, -12.0)), "")
	_t.eq("its place has a mark", marks.incoming_targets().map(func(mark): return mark["at"]), [Vector3(40.0, 3.0, -12.0)])
	_game.events.event_started.emit("dome_lightning")
	_t.eq("and the mark goes when it lands", marks.incoming_targets().size(), 0)
	_game.hud.toast("Core banked")
	_t.eq("planted: a line that is written is seen by this test", _game.hud.toast_on_screen(), "Core banked")
	_game.queue_free()
	quit(_t.verdict())
