# PLANT --plant-no-place -> [out of the picture the place has the lamp at the edge toward it, and the machine no head]
# PLANT --plant-no-water -> [a place out of the picture has a wave at the edge toward it]
extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const WardenDam := preload("res://src/combat/warden_dam.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# In a fight there is no goal lamp: the way to go is the machine. While it is in the picture nothing
# points at it. Once it has left the picture its own head stands at the edge, and stays until the
# machine is well back inside. A fight may hand over one place, "where now": it is marked in the picture
# and has one sign at the edge outside it, a wave where the fight sends the ball to its water, else the lamp.
# The machine's head stays away until the fight names none, or the machine lies open.
# Near the Warden nothing else is offered either, nor a side place far behind the ball.

const SIZE := Vector2(1280.0, 720.0)

var _t := preload("res://tests/support/t.gd").new("ui_fight_point_test")
var _cam := Camera3D.new()
var _marks := Marks.new()


class Marks:
	extends EdgeMarkers
	var covered: Array[Rect2] = []
	var lose_place := "--plant-no-place" in OS.get_cmdline_user_args()

	func avoid_rects() -> Array[Rect2]:
		return covered

	func targets() -> Array[Dictionary]:
		var out := super.targets()
		if lose_place:
			for target in out:
				target.erase("go")
		return out


class Plain:
	extends Node3D


# A drum on a rope: what has to be struck hangs well under the machine's own place.
class Drum:
	extends Node3D

	func family_point_at() -> Vector3:
		return global_position + Vector3.DOWN * 3.0


class Guided:
	extends Node3D
	var place = null

	# Null in a fight without water.
	var runs = false

	func where_now():
		return place

	func where_open():
		return null if "--plant-no-water" in OS.get_cmdline_user_args() else runs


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
	_marks.point_out = true
	shown = _shown(warden)
	_t.check("nor a head or a lamp with it while a picture explains the machine", shown.size() == 1 and shown[0].get("head", "") == EdgeMarkers.WAVE, str(shown))
	_marks.point_out = false
	warden.runs = null
	shown = _shown(warden)
	_t.check("in a fight without water there is no wave", shown.size() == 1 and _lamps(shown), str(shown))
	warden.runs = false
	warden.place = null
	shown = _shown(warden)
	_t.check("with no place named the head leads to the machine", shown.size() == 1 and shown[0].get("head", "") == "reactor" and shown[0].dir.x < 0.0, str(shown))
	warden.place = _cam.project_position(Vector2(SIZE.x - EdgeMarkers.EDGE_HIDE_INSET * 0.5, SIZE.y * 0.5), 40.0) - Vector3.UP * EdgeMarkers.WHERE_LIFT_M
	_t.check("a place just inside the border has no wave", not _shown(warden).any(func(m): return m.has("head")))
	var rim_place: Vector3 = warden.place
	warden.place = Vector3(60.0, 0.0, 0.0)
	_shown(warden)
	warden.place = rim_place
	shown = _shown(warden)
	_t.check("but a wave that is there stays", shown.any(func(m): return m.get("head", "") == EdgeMarkers.WAVE))
	_t.eq("and is the one sign of its place", shown.size(), 1)
	await _calls(warden)

	warden.runs = null
	warden.place = Vector3(60.0, 0.0, 0.0)
	shown = _shown(warden)
	_t.check("out of the picture the place has the lamp at the edge toward it, and the machine no head", shown.size() == 1 and _lamps(shown)
		and shown[0].dir.x > 0.5 and shown[0].at.x > SIZE.x * 0.8, str(shown))
	_marks.point_out = true
	shown = _shown(warden)
	_t.check("nor a head beside it while a picture explains it", shown.size() == 1 and _lamps(shown), str(shown))
	warden.global_position = Vector3(3.0, 1.0, -20.0)
	shown = _shown(warden)
	_t.check("nor beside a machine in the picture while the place is out of it", shown.size() == 1 and _lamps(shown), str(shown))
	warden.global_position = away
	_marks.point_out = false
	_marks.foe_open = true
	shown = _shown(warden)
	_t.check("a machine that lies open out of the picture has its head at the edge, and no lamp", shown.size() == 1 and shown[0].get("head", "") == "reactor", str(shown))
	_marks.foe_open = false
	_t.check("and once it is shut again the lamp is back", _lamps(_shown(warden)))
	var lift := Vector3.UP * EdgeMarkers.WHERE_LIFT_M
	var border := _cam.project_position(Vector2(SIZE.x - EdgeMarkers.EDGE_HIDE_INSET * 0.5, SIZE.y * 0.5), 40.0) - lift
	warden.place = border
	_t.check("at the border the lamp that is there stays", _lamps(_shown(warden)))
	warden.place = Vector3(6.0, 0.0, -20.0)
	_t.check("well inside it is the mark again", not _lamps(_shown(warden)))
	_marks.covered = [Rect2(over, Vector2.ZERO).grow(120.0)]
	_t.eq("a place in the picture under a plate has no lamp at the edge", _shown(warden), [])
	_marks.covered = []
	warden.place = border
	_t.check("at the border the mark that is there stays", not _lamps(_shown(warden)))
	warden.place = Vector3.INF
	shown = _shown(warden)
	_t.check("while the fight names no place the head is back", shown.size() == 1 and shown[0].get("head", "") == "reactor" and shown[0].dir.x < 0.0, str(shown))
	warden.runs = false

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
		_t.check("the family %s has a head" % id, FoeShapes.PICTURES.has(FoeShapes.Roster.WARDEN_HEADS[id]))
	_beside(plain)
	for hz: int in [60, 90, 120]:
		_over(plain, hz)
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
			var top: float = sizes.max() if not sizes.is_empty() else 0.0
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
	for hz: int in [60, 90, 120]:
		_dial(hz)
	_marks.point_out = false


# The part to strike is what the player reads: while it swings, near, far and at the upper edge of the
# picture, the head stands clear of it, on one side, and goes along without a jump.
func _dial(hz: int) -> void:
	var drum := Drum.new()
	root.add_child(drum)
	for swing: Array in [["far", Vector3(-3.0, 9.0, -40.0)], ["near", Vector3(2.0, 12.0, -16.0)], ["at the upper edge", Vector3(0.0, 16.0, -22.0)]]:
		var on_dial := 0
		var missing := 0
		var jump := 0.0
		var moved := 0.0
		var before := {}
		var stood := Vector2.ZERO
		for i in hz * 4:
			drum.global_position = swing[1] + Vector3(sin(float(i) / hz * PI) * 5.0, absf(cos(float(i) / hz * PI)), 0.0)
			var at := drum.family_point_at()
			var middle := _cam.unproject_position(at)
			var shown := _shown(drum)
			if shown.size() != 1:
				missing += 1
				continue
			var disc: Vector2 = shown[0].at - shown[0].dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT)
			var dial := middle.distance_to(_cam.unproject_position(at + _cam.global_basis.x * WardenDam.CORE_RADIUS))
			on_dial += int(disc.distance_to(middle) < dial + EdgeMarkers.HEAD_DISC or shown[0].at.distance_to(middle) < dial)
			if not before.is_empty():
				jump = maxf(jump, disc.distance_to(before.disc))
				moved = maxf(moved, middle.distance_to(before.middle))
			before = {"disc": disc, "middle": middle}
			stood = disc
		_t.check("%d Hz: a drum swinging %s has its head beside it, never on its dial" % [hz, swing[0]], missing == 0 and on_dial == 0, "%d frames without, %d on the dial, last at %s" % [missing, on_dial, stood])
		_t.check("%d Hz: and %s it goes along without a jump" % [hz, swing[0]], jump <= moved * 1.5 + 3.0, "%.1f px in a frame, the drum %.1f" % [jump, moved])
	# Up and out over the upper edge and back: whichever head is shown, beside it or at the edge, is clear of the dial.
	var covered := 0
	var none := 0
	for i in hz * 4:
		drum.global_position = Vector3(1.0, 20.0 - 8.0 * cos(float(i) / hz * PI * 0.5), -22.0)
		var at := drum.family_point_at()
		var middle := _cam.unproject_position(at)
		var shown := _shown(drum)
		none += int(shown.is_empty())
		for mark: Dictionary in shown:
			var disc: Vector2 = mark.at - mark.dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT)
			covered += int(disc.distance_to(middle) < middle.distance_to(_cam.unproject_position(at + _cam.global_basis.x * WardenDam.CORE_RADIUS)) + EdgeMarkers.HEAD_DISC)
	_t.check("%d Hz: a drum swinging out over the upper edge and back always has a head, never on its dial" % hz, covered == 0 and none == 0, "%d frames on the dial, %d without" % [covered, none])
	drum.free()


# Which edge its head stands at while the machine moves along `path` at 8 m/s: how often that changes,
# whether it was ever at the bottom, and the farthest it went sideways in one frame.
func _edges(plain: Node3D, path: Array, hz: int) -> Dictionary:
	var out := {"changes": 0, "bottom": 0, "top": 0, "jump": 0.0, "missing": 0}
	var before := {}
	for leg in path.size() - 1:
		var steps := maxi(1, ceili(path[leg].distance_to(path[leg + 1]) / 8.0 * hz))
		for i in steps:
			plain.global_position = path[leg].lerp(path[leg + 1], float(i) / steps)
			var shown := _shown(plain)
			if shown.size() != 1:
				out.missing += 1
				continue
			var mark: Dictionary = shown[0]
			out["bottom" if mark.dir.y > 0.0 else "top"] += 1
			if not before.is_empty():
				out.changes += int(signf(mark.dir.y) != signf(before.dir.y))
				if signf(mark.dir.y) == signf(before.dir.y):
					out.jump = maxf(out.jump, absf(mark.at.x - before.at.x))
			before = mark
	return out


# A machine hanging over the player stays at the top when the lens has passed under it. One behind
# the player stays at the bottom.
func _over(plain: Node3D, hz: int) -> void:
	var lens := _cam.global_position
	var lift := EdgeMarkers.HEAD_LIFT_M
	var high := Vector3(0.4, 16.0 - lift, lens.z)
	var over := _edges(plain, [high + Vector3.FORWARD * 5.0, high + Vector3.BACK * 5.0, high + Vector3.FORWARD * 5.0], hz)
	_t.check("%d Hz: fifteen metres over the ball it never drops to the bottom" % hz, over.bottom == 0 and over.missing == 0, str(over))
	var low := Vector3(0.0, 1.0 - lift, lens.z + 16.0)
	var behind := _edges(plain, [low + Vector3.LEFT * 0.5, low + Vector3.RIGHT * 0.5, low + Vector3.LEFT * 0.5], hz)
	_t.check("%d Hz: straight behind it stays at the bottom" % hz, behind.top == 0 and behind.missing == 0, str(behind))
	_t.check("%d Hz: and does not jump sideways" % hz, behind.jump < SIZE.x * 0.02, str(behind))
	var away := _edges(plain, [high + Vector3.BACK, high + Vector3.BACK * 24.0, high + Vector3.BACK], hz)
	_t.eq("%d Hz: on its way off and back it changes once each way" % hz, away.changes, 2)
	# At each of the two borders: where it goes to the bottom, and where it comes back.
	for border: float in [EdgeMarkers.OVER_UNTIL, EdgeMarkers.OVER_FROM]:
		var rim := (high.y + lift - lens.y) / border
		var wobble := [high + Vector3.BACK * rim * 0.95, high + Vector3.BACK * rim * 1.05]
		var still := _edges(plain, wobble + wobble + wobble, hz)
		_t.check("%d Hz: at the border %.1f it does not flicker" % [hz, border], still.changes <= 1, str(still))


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
	# A find's words at the gates: the mark gives way, and comes back only well clear of them.
	var words: Array[Rect2] = []
	_marks.find_words = func() -> Array[Rect2]: return words
	warden.mount_driver.places = [near]
	shown = _shown(warden, true, "slam_skip")
	var room: Rect2 = EdgeMarkers.BossSpot.room_of(shown[0].box.get_center(), shown[0].box.size.x * 0.5)
	var there := []
	for gap: float in [40.0, -4.0, 6.0, 40.0, 6.0]:
		words.assign([Rect2(room.end.x + gap, room.position.y, 300.0, 90.0)])
		there.append(_shown(warden, true, "slam_skip").any(func(m): return m.get("here", false)))
	_t.eq("over a find's words it waits, and does not flicker beside them", there, [true, false, false, true, true])
	_marks.find_words = Callable()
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
