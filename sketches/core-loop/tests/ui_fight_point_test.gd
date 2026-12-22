extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

# A fight hands the display one place, "where now". The amber goal lamp stands over that place while
# it is in the picture, and at the edge with its arrow while it is not. Nothing else in the fight
# gets a goal mark then. A fight that names no place keeps its own marks.

const SIZE := Vector2(1280.0, 720.0)

var _t := preload("res://tests/support/t.gd").new("ui_fight_point_test")
var _cam := Camera3D.new()
var _marks = EdgeMarkers.new()


class Plain:
	extends Node3D


class Guided:
	extends Node3D
	var place = null

	func where_now():
		return place


class Flow:
	var warden: Node3D
	var sealed := true

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "beacon"


class Ball:
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	_run.call_deferred()


func _shown(warden: Node3D, engaged := true) -> Array:
	var flow := Flow.new()
	flow.warden = warden
	_marks.game = {"flow": flow, "player": Ball.new(), "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
	_marks.engaged = engaged
	_marks.objective_id = "find_warden"
	return _marks.markers(SIZE)


func _run() -> void:
	var warden := Guided.new()
	root.add_child(warden)
	warden.global_position = Vector3(-200.0, 20.0, 30.0)

	warden.place = Vector3(6.0, 0.0, -20.0)
	var shown := _shown(warden)
	var over := _cam.unproject_position(warden.place + Vector3.UP * EdgeMarkers.WHERE_LIFT_M)
	_t.check("in the picture one lamp stands over the place itself", shown.size() == 1 and shown[0].get("on_it", false)
		and absf(shown[0].lamp.x - over.x) < 1.0 and shown[0].lamp.y < over.y and over.y - shown[0].lamp.y < 60.0, "%s, place at %s" % [shown, over])

	warden.place = Vector3(60.0, 0.0, 0.0)
	shown = _shown(warden)
	_t.check("out of the picture one lamp waits at the edge toward it", shown.size() == 1 and not shown[0].has("on_it")
		and shown[0].dir.x > 0.9 and shown[0].at.x > SIZE.x * 0.8, str(shown))
	_t.check("and it is the place's lamp, not the Warden's", shown.size() == 1 and shown[0].dir.x > 0.0, str(shown))

	warden.place = Vector3.INF
	_t.eq("nowhere right now: no goal mark at all", _shown(warden).size(), 0)

	warden.place = null
	shown = _shown(warden)
	_t.check("a fight that names no place still points at the Warden", shown.size() == 1 and shown[0].dir.x < 0.0, str(shown))
	var plain := Plain.new()
	root.add_child(plain)
	plain.global_position = warden.global_position
	var old := _shown(plain)
	_t.check("the same for a body that knows nothing of it", old.size() == 1 and old[0].dir.x < 0.0, str(old))

	warden.place = Vector3(6.0, 0.0, -20.0)
	shown = _shown(warden, false)
	_t.check("before the fight the place is not given away", shown.size() == 1 and shown[0].dir.x < 0.0, str(shown))
	_marks.free()
	quit(_t.verdict())
