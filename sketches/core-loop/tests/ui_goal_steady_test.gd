extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")

# The goal lamp at the edge of the picture keeps one goal: it does not flicker between two that are
# about as far, does not turn back to a place the ball has just rolled past, and an announced event
# never takes it. The goal line waits while nobody can see it, and is not read twice for one goal.
#
# PLANT --plant-says-it-twice -> [the same goal behind a card is no news]

const SIZE := Vector2(1280.0, 720.0)

var _t := preload("res://tests/support/t.gd").new("ui_goal_steady_test")
var _cam := Camera3D.new()
var _marks := Marks.new()
var _ball := Ball.new()


class Marks:
	extends EdgeMarkers
	var places: Array[Dictionary] = []

	func targets() -> Array[Dictionary]:
		return places


class Flow:
	func in_play() -> bool:
		return true


class Ball:
	var at := Vector3(0.0, 1.0, 0.0)
	var rolling := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return rolling


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	_run.call_deferred()


func _gate(x: float) -> Dictionary:
	return {"at": Vector3(x, 1.0, 0.0), "kind": "reward_offered", "icon": "obj_gate"}


# Which way the one lamp points: 1 right, -1 left, 0 when there is not exactly one.
func _way() -> int:
	var shown := _marks.markers(SIZE)
	return int(signf(shown[0].dir.x)) if shown.size() == 1 and shown[0].has("dir") else 0


func _seconds(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	_marks.game = {"flow": Flow.new(), "player": _ball, "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
	await _seconds(0.1)
	_marks.places = [_gate(80.0), _gate(-90.0)]
	_t.eq("of two goals the nearer one has the lamp", _way(), 1)
	_marks.places = [_gate(80.0), _gate(-60.0)]
	_t.eq("one that comes a little nearer does not take it", _way(), 1)
	_marks.places = [_gate(80.0), _gate(-40.0)]
	_t.eq("nor one clearly nearer, in the first two seconds", _way(), 1)
	await _seconds(EdgeMarkers.LEAD_S + 0.1)
	_marks.places = [_gate(80.0), _gate(-60.0)]
	_t.eq("later a little nearer is still not enough", _way(), 1)
	_marks.places = [_gate(80.0), _gate(-40.0)]
	_t.eq("clearly nearer is", _way(), -1)

	_marks.places = [_gate(120.0)]
	_t.eq("a goal that is gone gives the lamp up at once", _way(), 1)
	_ball.rolling = Vector3(20.0, 0.0, 0.0)
	await _seconds(EdgeMarkers.LEAD_S + 0.1)
	_marks.places = [_gate(120.0), _gate(-45.0)]
	_t.eq("at speed it does not point back at what the ball has passed", _way(), 1)
	_ball.rolling = Vector3.ZERO
	_t.eq("standing still it does", _way(), -1)

	await _seconds(EdgeMarkers.LEAD_S + 0.1)
	_marks.places = [_gate(120.0), {"at": Vector3(-40.0, 1.0, 0.0), "kind": "event_announced", "icon": "obj_event", "mark": true}]
	_t.eq("an announced event never takes the lamp", _way(), 1)
	_marks.free()

	var line := ObjectiveView.new()
	root.add_child(line)
	line.set_objective("", "Find the Warden", Color.WHITE)
	line.unseen = true
	line._process(60.0)
	_t.check("the goal line waits while nobody can see it", line.saying())
	line.unseen = false
	line._process(ObjectiveView.SAY_S + ObjectiveView.FADE_S)
	_t.check("and goes once it has been read", not line.saying())
	# A card takes the line away for two seconds and gives the same goal back.
	line.remembers = "--plant-says-it-twice" not in OS.get_cmdline_user_args()
	line.set_objective("", "", Color.WHITE)
	line.set_objective("", "Find the Warden", Color.WHITE)
	@warning_ignore("return_value_discarded")
	_t.check("the same goal behind a card is no news", not line.saying())
	line.set_objective("", "Clear the outpost", Color.WHITE)
	line._process(1.0)
	line.set_objective("", "", Color.WHITE)
	line._process(60.0)
	line.set_objective("", "Clear the outpost", Color.WHITE)
	line._process(ObjectiveView.SAY_S - 1.5)
	var rest := line.saying()
	line._process(ObjectiveView.FADE_S + 0.6)
	@warning_ignore("return_value_discarded")
	_t.eq("one cut off by a card is read to its end, and no longer", [rest, line.saying()], [true, false])
	line.set_objective("", "", Color.WHITE)
	line.forget()
	line.set_objective("", "Clear the outpost", Color.WHITE)
	@warning_ignore("return_value_discarded")
	_t.check("in the next park it is said again", line.saying())
	line.free()
	quit(_t.verdict())
