# smoke: fixed-fps=60
extends SceneTree

# No ball stays under a low tube. Every 2 m along each tube of the Sinkhole, from both sides, a real ball is put as far in
# under the edge as it fits and is rolled in at three speeds, hands off and with the keys: pushed in with the jump, then
# pushed back out. It is also rolled along the tube into both ends of every low stretch. None of them ends under the low
# wall. Nothing of the rock that fills the space reaches into the bore. The named places let a ball out too.
# `--tube ID`, `--speeds 0,5` and `--modes hands` cut the run down.

const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const EVERY_M := 2.0
const SPEEDS := [0.0, 5.0, 15.0, 25.0]
const OUT_S := 5.0
# The wall is low where less than this is free below it: a ball is 2.1 m thick.
const LOW_M := 2.5
const FROM_M := 9.0
const PUSH_S := 3.0
const JUMP_EVERY_S := 0.7
const MODES := ["hands", "keys"]
# Where a ball was seen or feared stuck by a ring mouth.
const PLACES := [Vector2(-45.0, 318.0), Vector2(-43.0, 318.0), Vector2(-43.0, 320.0), Vector2(-41.0, 320.0),
		Vector2(-46.0, 304.0), Vector2(-37.0, 328.0)]
const CELL_M := 0.5
const OPEN_M := 14.0


var t := T.new("tube_skirt_test")
var world: Node3D
var terrain
var ball: PlayerBall
var tuning := Tuning.new()
var _tubes: Array[WaterTube] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	var events := GameEvents.new()
	world.add_child(events)
	ball = PlayerBall.new()
	world.add_child(ball)
	ball.setup(tuning, events, Vector3(0.0, 500.0, 0.0))
	ball.set_process(false)
	ball.source = Intent.Scripted.new()
	var only := _arg("--tube")
	var speeds: Array = SPEEDS
	if _arg("--speeds") != "":
		speeds = Array(_arg("--speeds").split(",")).map(func(v: String) -> float: return v.to_float())
	var modes: Array = MODES if _arg("--modes") == "" else Array(_arg("--modes").split(","))
	for spec: Dictionary in terrain.map().contraptions:
		if spec["kind"] != WaterTube.KIND or (only != "" and spec["id"] != only):
			continue
		var tube := WaterTube.new()
		world.add_child(tube)
		tube.plan(spec, terrain.ground_callable(1))
		while not tube.planned():
			await physics_frame
		tube.build()
		_tubes.append(tube)
	await physics_frame
	await physics_frame
	for tube in _tubes:
		_bore(tube)
		await _under(tube, speeds, modes)
	# The named places lie by the third ring tube.
	if only == "" or only == "ring_tube_3":
		await _places()
	for tube in _tubes:
		tube.free()
	ball.free()
	world.free()
	quit(t.verdict())


func _arg(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


func _bore(tube: WaterTube) -> void:
	var way = tube.course
	var space := world.get_world_3d().direct_space_state
	var found: Array[String] = []
	for s: float in WaterTube.Course.stations(0.0, way.total - way.return_m):
		var middle: Vector3 = way.frame(s).origin + Vector3(0.0, way.lift(s), 0.0)
		for point: Vector3 in way.ring(s, -0.3):
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle, point, Augments.WORLD_MASK))
			if not hit.is_empty() and found.size() < 5:
				found.append("s %.0f at %s" % [s, str(Vector3i((hit.position as Vector3).round()))])
	t.check("%s: nothing solid in the bore" % tube.name, found.is_empty(), str(found))


func _under(tube: WaterTube, speeds: Array, modes: Array) -> void:
	var way = tube.course
	var trials := 0
	var no_room := 0
	var held: Array[String] = []
	var was_low := false
	var s: float = way.throat()
	while s <= way.straight + 8.0:
		var f: Transform3D = way.frame(s)
		var side := f.basis.x
		var low := _low(way, s)
		var tries: Array[Dictionary] = []
		if low:
			for turn: float in [-1.0, 1.0]:
				for speed: float in speeds:
					tries.append({"s": s, "turn": turn, "out": way.half(s).x + FROM_M if speed > 0.0 else 0.0,
							"way": -side * turn, "speed": speed, "label": "s %.0f side %+d" % [s, int(turn)]})
		# An end of a low stretch: roll into it along the tube from the open side.
		if low != was_low and s > way.throat():
			var open_s := s + (4.0 if was_low else -EVERY_M - 4.0)
			var along: Vector3 = way.frame(open_s).basis.z * (-1.0 if was_low else 1.0)
			for turn: float in [-1.0, 1.0]:
				for across: float in [1.0, 3.5]:
					for speed: float in speeds:
						if speed > 0.0:
							tries.append({"s": open_s, "turn": turn, "out": across, "way": along, "speed": speed,
									"label": "along into the end at s %.0f, %.1f m %+d" % [s, across, int(turn)]})
		was_low = low
		for one in tries:
			for mode: String in modes:
				var from := _room(way, one.s, one.turn, one.out)
				if from == Vector3.INF:
					no_room += 1
					continue
				trials += 1
				var end := await _trial(way, from, one.way * one.speed, one.way, mode)
				if _trapped(way, end):
					held.append("%s at %d m/s, %s, ends %s" % [one.label, int(one.speed), mode, str(end.snappedf(0.1))])
		s += EVERY_M
	print("UNDER %s: %d balls, %d with no room, %d still under" % [tube.name, trials, no_room, held.size()])
	for line in held.slice(0, 12):
		print("HELD %s %s" % [tube.name, line])
	t.check("%s: balls were tried" % tube.name, trials > 40 or not spec_is_low(tube), str(trials))
	t.check("%s: no ball stays under the tube" % tube.name, held.is_empty(), "%d of %d, %s" % [held.size(), trials, str(held.slice(0, 4))])


# From each named place a ball gets five metres away on every one of eight keys, pushed back the other way if the first
# push meets a wall. A place with no room for a ball, or with none open to the ground around it, holds nobody.
func _places() -> void:
	for place: Vector2 in PLACES:
		var at := _set_down(place)
		if at == Vector3.INF or not _open(at):
			print("PLACE %s: no room for a ball there" % str(place))
			continue
		var got := 0
		for k in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
			ball.reset_to(at)
			var most := 0.0
			for way_now: Vector3 in [way, -way]:
				for tick in int(Engine.physics_ticks_per_second * PUSH_S):
					_keys(way_now, tick)
					await physics_frame
					var off := ball.shown_position() - at
					most = maxf(most, Vector2(off.x, off.z).length())
				if most >= 5.0:
					break
			if most >= 5.0:
				got += 1
		ball.source.hold = {}
		print("PLACE %s: %d of 8 pushed balls got away, set %.1f m over the ground" % [str(place), got,
				at.y - _ground(at) - Tuning.RADIUS])
		t.check("the place %s lets a ball out" % str(place), got == 8, "%d of 8" % got)


# The lowest free place for a ball over a spot, outside every bore. INF if there is none within four metres.
func _set_down(place: Vector2) -> Vector3:
	var floor_y := _ground(Vector3(place.x, 0.0, place.y))
	var lift := 0.05
	while lift < 4.0:
		var at := Vector3(place.x, floor_y + Tuning.RADIUS + lift, place.y)
		if _free(at) and not _tubes.any(func(one: WaterTube) -> bool: return one.course.contains(at)):
			return at
		lift += 0.1
	return Vector3.INF


func _free(at: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS - 0.03
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	probe.transform = Transform3D(Basis.IDENTITY, at)
	return world.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty()


# Whether a ball could get from here to open ground, step by step over what lies there.
func _open(from: Vector3) -> bool:
	var todo: Array[Vector3] = [from]
	var seen := {Vector2i.ZERO: true}
	while not todo.is_empty():
		var at: Vector3 = todo.pop_back()
		if Vector2(at.x - from.x, at.z - from.z).length() > OPEN_M:
			return true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var cell := Vector2i(roundi((at.x - from.x) / CELL_M), roundi((at.z - from.z) / CELL_M)) + step
			if seen.has(cell):
				continue
			var x := from.x + cell.x * CELL_M
			var z := from.z + cell.y * CELL_M
			for rise: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var next := Vector3(x, maxf(at.y + rise, _ground(Vector3(x, 0.0, z)) + Tuning.RADIUS + 0.05), z)
				if _free(next):
					seen[cell] = true
					todo.append(next)
					break
	return false


func _keys(way: Vector3, tick: int) -> void:
	ball.drive_basis = Basis.looking_at(way)
	ball.source.hold = {"move": Vector2(0, 1)}
	if tick % int(Engine.physics_ticks_per_second * JUMP_EVERY_S) == 0:
		ball.source.press = {"jump_pressed": true, "jump_held": true}


# Only a tube that comes back over itself lies low.
func spec_is_low(tube: WaterTube) -> bool:
	return tube.spec.has("return_m")


func _low(way, s: float) -> bool:
	var floor_y := _ground(way.frame(s).origin)
	var low := INF
	for point: Vector3 in way.ring(s):
		low = minf(low, point.y - floor_y)
	return low < LOW_M


# Still in the space under a low wall: within the tube's width, below its middle and where the wall is low.
func _trapped(way, at: Vector3) -> bool:
	var place: Vector3 = way.locate(at)
	var s := place.x
	if s < way.throat() - 2.0 or s > way.straight + 8.0:
		return false
	var f: Transform3D = way.frame(s)
	return absf((at - f.origin).dot(f.basis.x)) < way.half(s).x and at.y < f.origin.y and _low(way, s) \
		and not way.contains(at)


func _ground(at: Vector3) -> float:
	return terrain.height(at.x, at.z)


# Where a ball rests `out` metres or more to one side of the middle line with nothing in it: from there outward in
# small steps, so at 0 it is put as far under as it goes. INF if there is no such place.
func _room(way, s: float, turn: float, out: float) -> Vector3:
	var f: Transform3D = way.frame(s)
	var space := world.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	var bottom := INF
	for point: Vector3 in way.ring(s):
		bottom = minf(bottom, point.y)
	var across := out
	while across < way.half(s).x + FROM_M + 4.0:
		var flat := f.origin + f.basis.x * across * turn
		var floor_y := _ground(flat)
		var from := Vector3(flat.x, maxf(bottom - 0.05, floor_y + 0.2), flat.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, Augments.WORLD_MASK))
		var rests: float = maxf(floor_y, (hit.position as Vector3).y if not hit.is_empty() else floor_y)
		var lift := 0.05
		while lift < 0.8:
			var at := Vector3(flat.x, rests + Tuning.RADIUS + lift, flat.z)
			probe.transform = Transform3D(Basis.IDENTITY, at)
			# Never in the bore: the ball starts outside the tube.
			if not way.contains(at) and space.intersect_shape(probe, 1).is_empty():
				return at
			lift += 0.1
		across += 0.25
	return Vector3.INF


# Where a ball ends. Hands off it is left for OUT_S; with the keys it is pushed on the way it came for PUSH_S and then
# back the other way.
func _trial(way, from: Vector3, velocity: Vector3, heading: Vector3, mode: String) -> Vector3:
	ball.source.hold = {}
	ball.source.press = {}
	ball.reset_to(from, velocity)
	var hz := Engine.physics_ticks_per_second
	var at := from
	for tick in int(hz * OUT_S):
		if mode == "keys":
			_keys(heading if tick < hz * PUSH_S else -heading, tick)
		await physics_frame
		at = ball.shown_position()
		var f: Transform3D = way.frame(way.locate(at).x)
		# Well away and past the first second, there is no way back.
		if mode == "hands" and tick > hz and absf((at - f.origin).dot(f.basis.x)) > way.half(way.locate(at).x).x + 5.0:
			break
	ball.source.hold = {}
	return at
