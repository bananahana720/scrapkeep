# PLANT --plant-no-place -> [out of the picture the place has the lamp at the edge toward it, and the machine no head]
# PLANT --plant-no-water -> [a place out of the picture has a wave at the edge toward it]
extends SceneTree

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const WardenDam := preload("res://src/combat/warden_dam.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# PLANT --plant-ball-unseen -> [behind the ball its head stands beside it]
# PLANT --plant-shut -> [standing open its head has the second shape]
# PLANT --plant-ball-elsewhere -> [the head at the edge never lies on the ball]
# In a fight there is no goal lamp: the way to go is the machine. While it is in the picture nothing
# points at it. Once it has left the picture its own head stands at the edge, and stays until the
# machine is well back inside. A fight may hand over one place, "where now": it is marked in the picture
# and has one sign at the edge outside it, a wave where the fight sends the ball to its water, else the lamp.
# The machine's head stays away until the fight names none, or the machine lies open.
# Near the Warden nothing else is offered either, nor a side place far behind the ball.

const SIZE := Vector2(1280.0, 720.0)

var _t := T.new("ui_fight_point_test")
var _cam := Camera3D.new()
var _marks := Marks.new()
var _size := SIZE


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

	var goal_sign := ""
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
	var at := Vector3(0.0, 1.0, 0.0)

	func shown_position() -> Vector3:
		return at


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	_run.call_deferred()


func _shown(warden: Node3D, engaged := true, row := "find_warden", ball_at := Vector3(0.0, 1.0, 0.0)) -> Array:
	var flow := Flow.new()
	var ball := Ball.new()
	ball.at = ball_at
	flow.warden = warden
	_marks.game = {"flow": flow, "player": ball, "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
	_marks.engaged = engaged
	_marks.foe = warden if engaged else null
	_marks.objective_id = row
	return _marks.markers(_size)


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
	warden.goal_sign = "bolt"
	shown = _shown(warden)
	_t.check("a place with a sign of its own carries it at the edge, and no lamp", shown.size() == 1 and shown[0].get("head", "") == "bolt" and shown[0].dir.x > 0.0, str(shown))
	warden.goal_sign = ""
	warden.runs = false
	warden.place = null
	shown = _shown(warden)
	_t.check("with no place named the head leads to the machine", shown.size() == 1 and shown[0].get("head", "") == "reactor" and shown[0].dir.x < 0.0, str(shown))
	warden.place = _cam.project_position(Vector2(SIZE.x - EdgeMarkers.EDGE_HIDE_INSET * 0.5, SIZE.y * 0.5), 40.0) - Vector3.UP * EdgeMarkers.WHERE_LIFT_M
	shown = _shown(warden)
	_t.check("a place just inside the border, where its mark has no room, has the wave", shown.size() == 1 and shown[0].get("head", "") == EdgeMarkers.WAVE, str(shown))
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
	shown = _shown(warden)
	_t.check("a place in the picture under a plate has the lamp at the edge toward it", shown.size() == 1 and _lamps(shown), str(shown))
	_marks.covered = []
	warden.place = border
	shown = _shown(warden)
	_t.check("at the border, where the mark has no room, the lamp takes over at once", shown.size() == 1 and _lamps(shown), str(shown))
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
		_behind_the_ball(plain, hz)
	_stands_open(plain)
	for hz: int in [60, 90, 120]:
		_over(plain, hz)
		_high_behind(plain, hz)
		_no_gap(warden, hz)
	_own_sides()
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
	_past_a_sign(plain)
	for hz: int in [60, 90, 120]:
		_dial(hz)
	_marks.point_out = false


func _disc_of(mark: Dictionary) -> Vector2:
	return mark.at - mark.dir * (EdgeMarkers.HEAD_DISC + (EdgeMarkers.OPEN_POINT if mark.open else EdgeMarkers.HEAD_POINT))


# How far the nearest part of a head, its point included, is from the ball's rim. Below nothing: it lies on the ball.
func _clear_of_ball(mark: Dictionary) -> float:
	var ball := Ball.new().at
	var middle := _cam.unproject_position(ball)
	return minf(_disc_of(mark).distance_to(middle) - EdgeMarkers.HEAD_DISC, mark.at.distance_to(middle)) \
		- middle.distance_to(_cam.unproject_position(ball + _cam.global_basis.x * EdgeMarkers.Tuning.RADIUS))


# Rolling at the machine the ball hides it: its head stands beside the ball then, and goes once the machine is out from behind it.
func _behind_the_ball(plain: Node3D, hz: int) -> void:
	var ball := Ball.new().at
	var beyond := func(aside: float) -> Vector3:
		return _cam.project_position(_cam.unproject_position(ball) + Vector2(aside, 0.0), 70.0) - Vector3.UP * EdgeMarkers.HEAD_LIFT_M
	var rim := _cam.unproject_position(ball).distance_to(_cam.unproject_position(ball + _cam.global_basis.x * EdgeMarkers.Tuning.RADIUS))
	_marks.foe_open = T.plant_active("--plant-ball-unseen")
	var changes := 0
	var least := INF
	var there := false
	var seen := []
	# From well beside the ball to right behind it, and back.
	for i in hz * 4 + 1:
		plain.global_position = beyond.call(rim * 2.5 * absf(cos(float(i) / hz * PI * 0.25)))
		var shown := _shown(plain)
		if i in [0, hz * 2, hz * 4]:
			seen.append(shown.size())
		changes += int(shown.is_empty() == there)
		there = not shown.is_empty()
		for mark: Dictionary in shown:
			least = minf(least, _clear_of_ball(mark))
	_t.check("%d Hz: behind the ball its head stands beside it" % hz, seen == [0, 1, 0], "%s at the side, behind, at the side" % [seen])
	_t.check("%d Hz: never on the ball" % hz, least > 0.0 and is_finite(least), "%.0f px" % least)
	_t.eq("%d Hz: coming once and going once" % hz, changes, 2)
	# To and fro over the place where it comes, and over the one where it goes.
	for border: float in [0.85, 1.15]:
		var turns := 0
		there = not _shown(plain).is_empty()
		for i in hz * 2:
			plain.global_position = beyond.call(rim * (border + 0.06 * sin(float(i) / hz * TAU * 3.0)))
			var now := not _shown(plain).is_empty()
			turns += int(now != there)
			there = now
		_t.check("%d Hz: at %.2f of the ball's rim it does not flicker" % [hz, border], turns <= 1, "%d times" % turns)
	plain.global_position = Vector3(0.0, 0.0, 6.0)
	_t.eq("%d Hz: a machine before the ball is not behind it" % hz, _shown(plain).size(), 0)
	_marks.foe_open = true
	plain.global_position = beyond.call(0.0)
	_t.eq("%d Hz: with the mark on the open machine up it needs no head" % hz, _shown(plain).size(), 0)
	_marks.foe_open = false


# Open or shut is a shape. And however low the lens has the ball, the head at the edge makes way for it.
func _stands_open(plain: Node3D) -> void:
	plain.global_position = Vector3(-200.0, 20.0, 30.0)
	_marks.foe_stands_open = false
	var shut: Dictionary = _shown(plain)[0]
	_marks.foe_stands_open = not T.plant_active("--plant-shut")
	var open: Dictionary = _shown(plain)[0]
	_t.check("standing open its head has the second shape, on the same point of the edge", open.open and not shut.open and open.at == shut.at
		and is_equal_approx(_disc_of(open).distance_to(open.at) - _disc_of(shut).distance_to(shut.at), EdgeMarkers.OPEN_POINT - EdgeMarkers.HEAD_POINT), "%s, %s" % [shut, open])
	var lens := _cam.global_transform
	var least := INF
	var near_ball := 0
	# The lens sees the whole viewport, which is larger than SIZE here.
	_size = _cam.get_viewport().get_visible_rect().size
	for low: float in [0.2, 0.28, 0.36, 0.44]:
		# The ball this share of the picture's height under its middle.
		_cam.look_at_from_position(Vector3(0.0, 4.0, 10.0), Vector3(0.0, 1.0, 0.0))
		_cam.rotate_object_local(Vector3.RIGHT, atan(low * 2.0 * tan(deg_to_rad(_cam.fov * 0.5))))
		for deg in range(0, 360, 2):
			var turn := deg_to_rad(deg)
			plain.global_position = _cam.global_position - _cam.global_basis.z * 20.0 + (_cam.global_basis.x * cos(turn) + _cam.global_basis.y * sin(turn)) * 200.0
			for stands_open: bool in [false, true]:
				_marks.foe_stands_open = stands_open
				for mark: Dictionary in _shown(plain, true, "find_warden", Vector3(0.0, 1.0, 900.0) if T.plant_active("--plant-ball-elsewhere") else Ball.new().at):
					least = minf(least, _clear_of_ball(mark))
					near_ball += int(_clear_of_ball(mark) < 60.0)
	_t.check("the head at the edge never lies on the ball", least >= 0.0 and near_ball > 20, "nearest %.0f px, %d near it" % [least, near_ball])
	_shown(plain)
	_marks.foe = null
	_t.eq("a fight whose machine is gone already has no head", _marks.markers(_size).size(), 0)
	_marks.foe_stands_open = false
	_size = SIZE
	_cam.global_transform = lens


# All round the picture's edge, a sign lies where the machine's head would stand. The head makes way for it, and
# never onto the gauge or the tools.
func _past_a_sign(plain: Node3D) -> void:
	_marks.corner_rects.assign([Rect2(16.0, 516.0, 188.0, 188.0), Rect2(216.0, 592.0, 270.0, 100.0)])
	var close := 0
	var moved := 0
	for deg in range(0, 360, 2):
		var turn := deg_to_rad(deg)
		plain.global_position = _cam.global_position - _cam.global_basis.z * 20.0 + (_cam.global_basis.x * cos(turn) + _cam.global_basis.y * sin(turn)) * 200.0
		_marks.sign_rects.clear()
		var free: Vector2 = _shown(plain)[0].at
		for aside: Vector2 in [Vector2(0.0, -30.0), Vector2(0.0, 30.0), Vector2(-30.0, 0.0), Vector2(30.0, 0.0)]:
			_marks.sign_rects.assign([Rect2(free + aside, Vector2.ZERO).grow(50.0)])
			var head: Dictionary = _shown(plain)[0]
			var body := Rect2(head.at - head.dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT), Vector2.ZERO).grow(EdgeMarkers.HEAD_DISC).expand(head.at)
			moved += int(head.at.distance_to(free) > 1.0)
			close += int(_marks.corner_rects.any(func(piece: Rect2): return piece.grow(EdgeMarkers.CORNER_ROOM - 0.5).intersects(body)))
	_t.check("a head makes way for a sign at the edge", moved > 100, "%d times" % moved)
	_t.eq("and keeps %d px of air from the gauge and the tools as it does" % EdgeMarkers.CORNER_ROOM, close, 0)
	# A tool that comes up right beside a head which has made way sends it on.
	_marks.corner_rects.clear()
	_marks.sign_rects.clear()
	plain.global_position = _cam.global_position - _cam.global_basis.z * 20.0 - _cam.global_basis.y * 200.0
	var below: Vector2 = _shown(plain)[0].at
	_marks.sign_rects.assign([Rect2(below + Vector2(4.0, 0.0), Vector2.ZERO).grow(20.0)])
	var beside: Vector2 = _shown(plain)[0].at
	_marks.corner_rects.assign([Rect2(beside.x - EdgeMarkers.HEAD_DISC - 5.0 - 120.0, below.y - 90.0, 120.0, 90.0)])
	var sent: Vector2 = _shown(plain)[0].at
	_t.check("a tool coming up 5 px beside such a head gets its %d px too" % EdgeMarkers.CORNER_ROOM, beside.x < below.x - 1.0
		and sent.x - _marks.corner_rects[0].end.x >= EdgeMarkers.HEAD_DISC + EdgeMarkers.CORNER_ROOM - 0.5, "%s, then %s, then %s" % [below, beside, sent])
	_marks.sign_rects.clear()
	_marks.corner_rects.clear()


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
func _edges(plain: Node3D, path: Array, hz: int, engaged := true) -> Dictionary:
	var out := {"changes": 0, "bottom": 0, "top": 0, "jump": 0.0, "missing": 0}
	var before := {}
	for leg in path.size() - 1:
		var steps := maxi(1, ceili(path[leg].distance_to(path[leg + 1]) / 8.0 * hz))
		for i in steps:
			plain.global_position = path[leg].lerp(path[leg + 1], float(i) / steps)
			var shown := _shown(plain, engaged)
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


# What the lens has passed is behind the player and stands at the bottom, however high it hangs, and it goes there once.
func _over(plain: Node3D, hz: int) -> void:
	var lens := _cam.global_position
	var lift := EdgeMarkers.HEAD_LIFT_M
	# Fifteen metres over the ball, from right over it to 3.5 m past the lens and back.
	var high := Vector3(0.4, 16.0 - lift, lens.z)
	var over_ball := Vector3(high.x, high.y, 0.0)
	var over := _edges(plain, [over_ball, high + Vector3.BACK * 3.5, over_ball], hz)
	_t.check("%d Hz: passing under a machine sends its head to the bottom once and back once" % hz, over.changes == 2 and over.missing == 0, str(over))
	var low := Vector3(0.0, 1.0 - lift, lens.z + 16.0)
	for place: Array in [["straight behind", low], ["on a high ledge close behind", high + Vector3.BACK * 2.0], ["on a high ledge far behind", high + Vector3.BACK * 40.0]]:
		var from: Vector3 = place[1]
		var behind := _edges(plain, [from + Vector3.LEFT, from + Vector3.RIGHT, from + Vector3.LEFT], hz)
		_t.check("%d Hz: %s it stays at the bottom" % [hz, place[0]], behind.top == 0 and behind.missing == 0, str(behind))
		_t.check("%d Hz: %s it does not jump sideways" % [hz, place[0]], behind.jump < SIZE.x * 0.02, str(behind))
	var away := _edges(plain, [high + Vector3.BACK, high + Vector3.BACK * 24.0, high + Vector3.BACK], hz)
	_t.eq("%d Hz: on its way off and back it stays at the bottom" % hz, away.top, 0)
	# To and fro over the border itself, which a lens tilted down has ahead of it for a high thing.
	var game_lens := _cam.global_transform
	for pitch: float in [-0.3, 0.0, 0.3]:
		_cam.global_basis = Basis(Vector3.RIGHT, pitch)
		var back := _cam.global_basis.z
		var border := high + Vector3.FORWARD * maxf(0.0, (high.y + lift - lens.y) * back.y / back.z)
		var wobble := [border + Vector3.FORWARD * 0.6, border + Vector3.BACK * 0.6]
		var still := _edges(plain, wobble + wobble + wobble, hz)
		_t.check("%d Hz: at the border, lens tilted %.1f, it does not flicker" % [hz, pitch], still.changes <= 1 and still.bottom > 0 and still.missing == 0, str(still))
	_cam.global_transform = game_lens


# The place goes out over each of the four edges and comes in again, in the open and under a plate: in every frame it
# has one sign, the mark or the one at the edge, and it changes from one to the other once each way.
func _no_gap(warden, hz: int) -> void:
	var was: Array = [warden.place, warden.runs]
	warden.runs = false
	var lift := Vector3.UP * EdgeMarkers.WHERE_LIFT_M
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		for plate: bool in [false, true]:
			var plates: Array[Rect2] = []
			if plate:
				plates.append(Rect2(SIZE * 0.5 + way * SIZE * 0.42, Vector2.ZERO).grow(70.0))
			_marks.covered = plates
			var none := 0
			var both := 0
			var changes := 0
			var before := ""
			for i in hz * 4:
				# From well inside the picture to well outside it.
				var out := lerpf(0.1, 0.7, 1.0 - absf(1.0 - i / (hz * 2.0)))
				warden.place = _cam.project_position(SIZE * 0.5 + way * SIZE * out, 40.0) - lift
				var shown := _shown(warden)
				var marks := shown.filter(func(m): return m.has("box")).size()
				var edge := shown.filter(func(m): return m.has("dir")).size()
				none += int(marks + edge == 0)
				both += int(marks + edge > 1)
				var now := "mark" if marks > 0 else "edge"
				changes += int(before != "" and now != before)
				before = now
			_t.check("%d Hz: over the edge %s%s the place has one sign in every frame" % [hz, way, " under a plate" if plate else ""], none == 0 and both == 0, "%d without, %d with two" % [none, both])
			_t.eq("%d Hz: over the edge %s%s it changes once each way" % [hz, way, " under a plate" if plate else ""], changes, 2)
	_marks.covered = []
	warden.place = was[0]
	warden.runs = was[1]


# A machine on a high ledge, its head 14 m over the ball, while the ball rolls away from it: behind is
# behind, near and far, and looking up does not throw the head to the other edge.
func _high_behind(plain: Node3D, hz: int) -> void:
	var game_lens := _cam.global_transform
	var ball := Vector3(0.0, 1.0, 0.0)
	var top := ball.y + 14.0 - EdgeMarkers.HEAD_LIFT_M
	for pitch: float in [-0.30, 0.0, 0.5]:
		var back := Vector3.BACK * cos(pitch) + Vector3.DOWN * sin(pitch)
		_cam.look_at_from_position(ball + Vector3.UP * 2.0 + back * 7.5, ball + Vector3.UP * 2.0)
		for aside: float in [0.0, 15.0]:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(aside))
			var path := [way * 16.0 + Vector3.UP * top, way * 26.0 + Vector3.UP * top, way * 16.0 + Vector3.UP * top]
			for engaged: bool in [true, false]:
				var seen := _edges(plain, path, hz, engaged)
				_t.check("%d Hz: 14 m up, 16 to 26 m behind, %d degrees aside, lens tilted %.1f, %s: always at the bottom" % [hz, aside, pitch, "its head" if engaged else "the goal lamp"],
					seen.top == 0 and seen.missing == 0, str(seen))
		var overhead := ball + Vector3.UP * (14.0 - EdgeMarkers.HEAD_LIFT_M)
		var hangs := _edges(plain, [overhead + Vector3.LEFT, overhead + Vector3.RIGHT], hz)
		_t.check("%d Hz: right over the ball, lens tilted %.1f, it is never at the bottom" % [hz, pitch], hangs.bottom == 0 and (hangs.top > 0 or pitch > 0.0), str(hangs))
	# Standing still under it and looking up from the ground to nearly overhead and down again.
	plain.global_position = Vector3(0.0, top, 16.0)
	var tilted := {"top": 0, "bottom": 0}
	for i in hz * 2:
		var pitch := lerpf(-0.3, 1.2, pingpong(float(i) / hz, 1.0))
		_cam.look_at_from_position(ball + Vector3.UP * 2.0 + (Vector3.BACK * cos(pitch) + Vector3.DOWN * sin(pitch)) * 7.5, ball + Vector3.UP * 2.0)
		for mark: Dictionary in _shown(plain):
			tilted["bottom" if mark.dir.y > 0.0 else "top"] += 1
	_t.check("%d Hz: looking up does not throw it to the top" % hz, tilted.top == 0 and tilted.bottom > hz, str(tilted))
	_cam.global_transform = game_lens


class Two:
	extends EdgeMarkers
	var rows: Array[Dictionary] = []

	func targets() -> Array[Dictionary]:
		return rows.duplicate()

	# The nearer one leads at once: how long a lead is held is not asked here.
	func _one_lead(away: Array[Dictionary], ball: Vector3) -> Dictionary:
		return away[0] if away.size() == 1 or ball.distance_to(away[0].at) < ball.distance_to(away[1].at) else away[1]


class Roller:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


# Two places the lens has passed, one right over it and one far behind. The ball goes from one to the other, so the lamp
# shows them in turn: each at the bottom and on its own side, whichever of them is asked first.
func _own_sides() -> void:
	var lens := _cam.global_position
	for swapped: bool in [false, true]:
		var marks := Two.new()
		var ball := Roller.new()
		root.add_child(marks)
		marks.game = {"flow": Flow.new(), "player": ball, "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
		var left := {"kind": "warden_engaged", "icon": "obj_warden", "at": lens + Vector3(-30.0, 10.0, 0.5)}
		var right := {"kind": "beacon_charge_changed", "icon": "obj_beacon", "at": lens + Vector3(30.0, 10.0, 10.0)}
		marks.rows.assign([right, left] if swapped else [left, right])
		var wrong := 0
		for i in 6:
			for place: Dictionary in [left, right]:
				ball.at = place.at
				var shown: Array = marks.markers(SIZE).filter(func(mark): return mark.has("dir"))
				wrong += int(shown.size() != 1 or shown[0].dir.y <= 0.0 or signf(shown[0].dir.x) != signf(place.at.x))
		_t.eq("each of two places behind the lens stands at the bottom on its own side, asked %s" % ("right first" if swapped else "left first"), wrong, 0)
		marks.free()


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
