extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const WardenDam := preload("res://src/combat/warden_dam.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# In a fight there is no goal lamp: the way to go is the machine. While it is in the picture nothing
# points at it. Once it has left the picture its own head stands at the edge, and stays until the
# machine is well back inside. A fight may hand over one place, "where now", and marks it. While it does,
# the edge leads there as well, under a wave, and the machine's head means only the machine.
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

	var runs := false

	func where_now():
		return place

	func where_open() -> bool:
		return runs


class Rigged:
	extends Node3D
	var mount_driver = Driver.new()
	var hp := 1.0


class Driver:
	var places := []

	func plate_targets(_warden) -> Array:
		return places.map(func(at): return {"at": at, "what": "ram"})


# A boss that still names its last place after its fall.
class Arena:
	var fights := true

	func active() -> bool:
		return fights

	func plate_targets() -> Array:
		return [{"at": Vector3(8.0, 1.0, -14.0), "what": "scooter"}]


class Flow:
	var warden: Node3D
	var sealed := true
	var state := "beacon"

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return state


class Ball:
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	_run.call_deferred()


func _shown(warden: Node3D, engaged := true, row := "find_warden") -> Array:
	var flow := Flow.new()
	flow.warden = warden
	_marks.game = {"flow": flow, "player": Ball.new(), "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
	_marks.engaged = engaged
	_marks.foe = warden if engaged else null
	_marks.objective_id = row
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
	_t.check("and the machine beside the picture does not call away from it", not shown.any(func(m): return m.has("head")), str(shown))

	warden.place = Vector3(60.0, 0.0, 0.0)
	shown = _shown(warden)
	_t.check("a place out of the picture has a wave at the edge toward it", shown.size() == 1 and shown[0].get("head", "") == EdgeMarkers.WAVE and shown[0].dir.x > 0.0, str(shown))
	warden.place = null
	shown = _shown(warden)
	_t.check("with no place named the head leads to the machine", shown.size() == 1 and shown[0].get("head", "") == "reactor" and shown[0].dir.x < 0.0, str(shown))
	warden.place = _cam.project_position(Vector2(SIZE.x - EdgeMarkers.EDGE_HIDE_INSET * 0.5, SIZE.y * 0.5), 40.0) - Vector3.UP * EdgeMarkers.WHERE_LIFT_M
	_t.check("a place just inside the border has no wave", not _shown(warden).any(func(m): return m.has("head")))
	var rim_place: Vector3 = warden.place
	warden.place = Vector3(60.0, 0.0, 0.0)
	_shown(warden)
	warden.place = rim_place
	_t.check("but a wave that is there stays", _shown(warden).any(func(m): return m.get("head", "") == EdgeMarkers.WAVE))
	await _calls(warden)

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
	_beside(plain)
	_aims(warden)
	_offers(plain)
	_marks.free()
	quit(_t.verdict())


# Water that starts to run out of the picture swells its sign once. In the picture it needs no call.
func _calls(warden) -> void:
	var clock := [SimClock.ticks, SimClock.movie_input]
	SimClock.ticks = true
	SimClock.movie_input = true
	for place in [Vector3(60.0, 0.0, 0.0), Vector3(6.0, 0.0, -20.0)]:
		warden.place = place
		warden.runs = false
		_shown(warden)
		warden.runs = true
		var sizes := []
		for pause in 24:
			sizes.append_array(_shown(warden).filter(func(m): return m.has("head")).map(func(m): return m.swell))
			for i in 2:
				await physics_frame
		if place.x > 50.0:
			var top: float = sizes.max()
			var peak := sizes.find(top)
			_t.check("water that starts beside the picture swells its sign once", top > 1.35 and sizes[-1] == 1.0
				and range(1, sizes.size()).all(func(i): return sizes[i] >= sizes[i - 1] if i <= peak else sizes[i] <= sizes[i - 1]), str(sizes))
		else:
			_t.eq("water that starts in the picture has no sign at the edge", sizes, [])
	warden.runs = false
	SimClock.ticks = clock[0]
	SimClock.movie_input = clock[1]


# While a picture explains it, the machine in plain sight wears its head beside it, off the ball.
func _beside(plain: Node3D) -> void:
	plain.global_position = Vector3(3.0, 1.0, -20.0)
	_t.eq("in plain sight it has no head", _shown(plain).size(), 0)
	_marks.point_out = true
	for at in [Vector3(3.0, 1.0, -20.0), Vector3(0.0, 1.0, -4.0), Vector3(-16.0, 6.0, -20.0)]:
		plain.global_position = at
		var shown := _shown(plain)
		_t.check("explained by a picture it has, at %s" % at, shown.size() == 1 and shown[0].get("head", "") != "", str(shown))
		if shown.size() != 1:
			continue
		var machine := _cam.unproject_position(at + Vector3.UP * EdgeMarkers.HEAD_LIFT_M)
		var tip: Vector2 = shown[0].at
		_t.check("and it points at the machine", tip.direction_to(machine).dot(shown[0].dir) > 0.99, str(shown))
		var disc: Vector2 = tip - shown[0].dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT)
		_t.check("clear of the ball", disc.distance_to(_cam.unproject_position(Vector3(0.0, 1.0, 0.0))) > EdgeMarkers.HEAD_DISC + 40.0, str(disc))
	plain.global_position = Vector3(0.4, 0.0, 60.0)
	_t.eq("out of the picture it is one head at the edge, not two", _shown(plain).size(), 1)
	_marks.point_out = false


# What the fight wants hit now: one ring on it, as on an open boss, and only in the picture.
func _aims(guided: Node3D) -> void:
	var warden := Rigged.new()
	root.add_child(warden)
	warden.global_position = Vector3(0.0, 0.0, -30.0)
	var near := Vector3(8.0, 1.0, -14.0)
	var far := Vector3(-14.0, 1.0, -30.0)
	warden.mount_driver.places = [far, near]
	var shown := _shown(warden, true, "slam_skip")
	_t.check("of two things to hit the nearer has the one mark", shown.size() == 1 and shown[0].get("here", false)
		and shown[0].box.has_point(_cam.unproject_position(near)), str(shown))
	_t.check("far off it stands in a ring", shown[0].ring)
	var ball := Ball.new().shown_position()
	var rings := []
	for metres: float in [9.0, 7.0, 9.0, 11.0]:
		warden.mount_driver.places = [ball + Vector3(0.0, 0.0, -metres)]
		rings.append_array(_shown(warden, true, "slam_skip").map(func(m): return m.ring))
	_t.eq("near, the arrowheads alone mark it, and the ring comes back with room to spare", rings, [true, false, false, true])
	warden.mount_driver.places = [far, near]
	_marks.foe_open = true
	_t.eq("an open boss carries the mark itself", _shown(warden, true, "slam_skip").size(), 0)
	_marks.foe_open = false

	warden.mount_driver.places = [Vector3(0.0, 1.0, -0.5)]
	shown = _shown(warden, true, "slam_skip")
	var middle := _cam.unproject_position(Ball.new().shown_position())
	var edge := middle.distance_to(_cam.unproject_position(Ball.new().shown_position() + Vector3.RIGHT * EdgeMarkers.Tuning.RADIUS))
	_t.check("the mark never covers the ball", shown.size() == 1
		and shown[0].box.get_center().distance_to(middle) >= edge + shown[0].box.size.x * 0.5, str(shown))

	warden.mount_driver.places = [near]
	warden.hp = 0.0
	_t.eq("a beaten Warden has nothing left to hit, whatever its machine still names", _shown(warden, true, "slam_skip").filter(func(m): return m.has("box")).size(), 0)
	warden.hp = 1.0
	_t.check("the same machine with health has its mark", _shown(warden, true, "slam_skip").any(func(m): return m.get("here", false)))

	var arena := Arena.new()
	_shown(warden)
	_marks.game.flow.state = "boss"
	_marks.game.ctx = {"boss": arena}
	_marks.objective_id = "ram_scooter"
	_t.eq("a boss in its fight names its place", _marks.targets().size(), 1)
	arena.fights = false
	_t.eq("a fallen boss names none", _marks.targets().size(), 0)

	warden.mount_driver.places = [Vector3(60.0, 0.0, 0.0)]
	_t.eq("out of the picture a thing to hit has no mark", _shown(warden, true, "slam_skip").size(), 0)
	guided.place = Vector3(6.0, 0.0, -20.0)
	_t.check("a place to go to is not a thing to hit", not _shown(guided).any(func(m): return m.get("here", false)))

	var dam := WardenDam.new()
	dam.count.time = dam.count.COUNT + 0.1
	_t.eq("the dam's drum cannot be reached from beside the falling water", dam.plate_targets(Core.new()).size(), 0)
	dam.riding = true
	_t.check("on the falling water the drum is the thing to hit", dam.sheet_live()
		and dam.plate_targets(Core.new()).map(func(t): return t.at) == [Vector3(1.0, 2.0, 3.0)])
	var broken := Core.new()
	broken.hp = 0.0
	_t.eq("after the last piece the clock stands still and the drum is no target", [dam.sheet_live(), dam.plate_targets(broken).size()], [true, 0])


class Core:
	var hp := 1.0

	func family_point_at() -> Vector3:
		return Vector3(1.0, 2.0, 3.0)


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
