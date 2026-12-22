extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

# In a fight there is no goal lamp: the way to go is the machine. While it is in the picture nothing
# points at it. Once it has left the picture its own head stands at the edge, and stays until the
# machine is well back inside. A fight may hand over one place, "where now", and marks it.
# Near the Warden nothing else is offered either, nor a side place far behind the ball.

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
	_marks.foe = warden if engaged else null
	_marks.objective_id = "find_warden"
	return _marks.markers(SIZE)


func _lamps(shown: Array) -> bool:
	return shown.any(func(m): return not m.has("box") and not m.has("head"))


func _run() -> void:
	var warden := Guided.new()
	root.add_child(warden)
	warden.global_position = Vector3(-200.0, 20.0, 30.0)

	var away := warden.global_position
	warden.place = Vector3(6.0, 0.0, -20.0)
	var shown := _shown(warden)
	var over := _cam.unproject_position(warden.place + Vector3.UP * EdgeMarkers.WHERE_LIFT_M)
	_t.check("the place is marked where it is, and nothing in a fight is a lamp", shown.filter(func(m): return m.has("box") and m.box.has_point(over)).size() == 1
		and not _lamps(shown), "%s, place at %s" % [shown, over])

	warden.place = Vector3(60.0, 0.0, 0.0)
	shown = _shown(warden)
	_t.check("a place out of the picture gets no mark, only the machine does", shown.size() == 1 and shown[0].get("head", "") == "reactor" and shown[0].dir.x < 0.0, str(shown))

	warden.place = null
	var plain := Plain.new()
	root.add_child(plain)
	plain.global_position = away
	plain.set_meta("head", "dam")
	shown = _shown(plain)
	_t.check("out of the picture its own head stands at the edge toward it", shown.size() == 1 and shown[0].get("head", "") == "dam"
		and shown[0].dir.x < -0.5 and shown[0].at.x < SIZE.x * 0.2, str(shown))

	plain.global_position = Vector3(0.0, 0.0, -10.0)
	_t.eq("in the picture nothing points at it", _shown(plain).size(), 0)

	# Just inside the border: a head already there stays, one not there does not come.
	var rim := _cam.project_position(Vector2(SIZE.x - EdgeMarkers.EDGE_HIDE_INSET * 0.5, SIZE.y * 0.5), 40.0) - Vector3.UP * EdgeMarkers.HEAD_LIFT_M
	plain.global_position = rim
	_t.eq("at the border no head comes", _shown(plain).size(), 0)
	plain.global_position = away
	_shown(plain)
	plain.global_position = rim
	_t.eq("at the border the head that is there stays", _shown(plain).size(), 1)

	plain.global_position = Vector3(0.4, 0.0, 60.0)
	shown = _shown(plain)
	_t.check("straight behind it stands at the bottom", shown.size() == 1 and shown[0].dir.y > 0.8, str(shown))

	shown = _shown(plain, false)
	_t.check("before the fight the amber lamp shows the way", shown.size() == 1 and not shown[0].has("head"), str(shown))
	for id in ["reactor", "swarm", "mind"]:
		_t.check("the family %s has a head" % id, EdgeMarkers.HEADS.has(EdgeMarkers.Roster.WARDEN_HEADS[id]))
	_offers(plain)
	_marks.free()
	quit(_t.verdict())


func _offers(warden: Node3D) -> void:
	var calls := func(distance: float, event: Vector3) -> bool:
		warden.global_position = Vector3(0.0, 1.0, -distance)
		_shown(warden, false)
		_marks.note_incoming("rockfall", 5.0, event)
		return _marks.targets().any(func(t): return t.kind == "event_announced")
	var ahead := Vector3(40.0, 1.0, -400.0)
	_t.check("far from the Warden an event is shown", calls.call(500.0, ahead))
	_t.check("near it nothing else calls", not calls.call(190.0, ahead))
	_t.check("nor a little further out again", not calls.call(230.0, ahead))
	_t.check("well away from it the event is back", calls.call(250.0, ahead))
	_t.check("a place far behind is not offered", not calls.call(500.0, Vector3(0.0, 1.0, 310.0)))
	_t.check("nor a little nearer", not calls.call(500.0, Vector3(0.0, 1.0, 280.0)))
	_t.check("one nearer behind is", calls.call(500.0, Vector3(0.0, 1.0, 250.0)))
	_t.check("and stays when it falls back a little", calls.call(500.0, Vector3(0.0, 1.0, 280.0)))
