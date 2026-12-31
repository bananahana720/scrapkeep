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
var _told := true
var _cam := Camera3D.new()
var _marks := Marks.new()
var _ball := Ball.new()


class Marks:
	extends EdgeMarkers
	var places: Array[Dictionary] = []

	func targets() -> Array[Dictionary]:
		return places

	func wait(seconds: float) -> void:
		_clock_s += seconds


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


class Park:
	var horde := {}

	func coming_horde() -> Dictionary:
		return horde


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	_run.call_deferred()


func _gate(x: float) -> Dictionary:
	return {"at": Vector3(x, 1.0, 0.0), "kind": "reward_offered", "icon": "obj_gate"}


# A horde out of the picture is a danger: red at the edge beside the goal's lamp, never the cream mark of a place to go to.
func _horde() -> void:
	var park := Park.new()
	_marks.game.world = park
	_marks.places = [_gate(120.0)]
	for x: float in [-60.0, 90.0]:
		park.horde = {"at": Vector3(x, 1.0, 0.0), "share": 0.5}
		var red := _marks.markers(SIZE).filter(func(mark: Dictionary) -> bool: return mark.get("head", "") == EdgeMarkers.BLOW)
		_told = _t.check("a horde from x %.0f has one red mark on its side, half full" % x, red.size() == 1 and signf(red[0].dir.x) == signf(x) and is_equal_approx(red[0].share, 0.5), str(red))
	park.horde = {"at": Vector3(1.0, 1.0, -5.0), "share": 0.5}
	_told = _t.eq("in the picture its mast says it, and no mark", _marks.markers(SIZE).size(), 1)
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(20.0, 20.0, 1.0)
	wall.add_child(box)
	wall.position = Vector3(0.0, 1.0, 5.0)
	root.add_child(wall)
	await _seconds(0.1)
	var _first := _marks.markers(SIZE)
	_marks.wait(EdgeMarkers.DIM_AFTER_S * 0.5)
	_told = _t.eq("what covers the sign for a moment does not count", _marks.markers(SIZE).size(), 1)
	_marks.wait(EdgeMarkers.DIM_AFTER_S)
	_told = _t.eq("behind a wall the red mark stays, though the place is in the picture", _marks.markers(SIZE).size(), 2)
	wall.free()
	await _seconds(0.1)
	_first = _marks.markers(SIZE)
	_marks.wait(EdgeMarkers.FULL_AFTER_S + 0.1)
	_told = _t.eq("and with the wall gone the mast says it again", _marks.markers(SIZE).size(), 1)
	_marks.note_incoming(EdgeMarkers.HORDE, 3.0, Vector3(1.0, 1.0, -5.0))
	_told = _t.eq("and it is no place to go to", _marks.incoming_targets().size(), 0)
	park.horde = {}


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
	await _horde()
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
