# smoke: solo timeout=1500s fixed-fps=60
extends SceneTree

# The outside of a low tube leads a ball along, it does not hold it. Real balls are rolled against the Sinkhole's three
# ring tubes on a flat floor, at 60, 90 and 120 steps a second: every 6 m along both sides, at 4 to 60 m/s, from six
# directions, with the stick held the way they roll or held at the mouth. None stays on one spot for a second, but for
# one that is pushed square at a side, to within SQUARE_DEG: a push like that has no way along. One that only grazes
# the side keeps 95 % of its level speed against a ball on the bare floor, up to the next thing it meets.
# PLANT --plant-running-side -> [ring_tube_1, 60 a second: no ball is held]
# PLANT --plant-rough-side -> [ring_tube_1, 60 a second: a ball that grazes the side keeps its speed]
# Evidence limit: the park's own ground and what stands round the tubes are not here; tube_skirt_test has the park.

const T := preload("res://tests/support/t.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")
const Intent := preload("res://src/movement/intent.gd")

const PARK := "res://src/world/park/park_sinkhole.json"
const RATES := [60, 90, 120]
const SPEEDS := [4.0, 15.0, 30.0, 60.0]
const ANGLES := [-80, -50, -20, 10, 40, 70]
const EVERY_M := 6
const OUT_M := 12.0
const RUN_S := 4.0
const LANES := 120
const HELD_S := 1.0
const SPOT_M := 0.5
const SQUARE_DEG := 10.0
# Up on the back of a bank the slope takes part of the push.
const SQUARE_ON_BANK_DEG := 18.0
const FLOOR_M := 0.05
const GRAZE_DEG := 12.0
const OTHER_DEG := 8.0
const GRAZE_S := 0.4
const KEPT := 0.95

var t := T.new("tube_side_test")
var world: Node3D
var _floor := 0.0
var _tubes: Array[WaterTube] = []


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(PARK)).contraption_rows
	rows = rows.filter(func(row: Dictionary) -> bool: return row.kind == WaterTube.KIND and row.has("return_m"))
	_floor = float(rows[0].bank_y) - 0.05
	var ground := StaticBody3D.new()
	ground.collision_layer = Augments.WORLD_MASK
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(900.0, 4.0, 900.0)
	ground.add_child(slab)
	ground.position = Vector3(0.0, _floor - 2.0, 340.0)
	world.add_child(ground)
	for row: Dictionary in rows:
		var tube := WaterTube.new()
		world.add_child(tube)
		tube.plan(row, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, _floor, z))
		while not tube.planned():
			await physics_frame
		tube.build()
		var side: StaticBody3D = tube.get_node("Skirt")
		if T.plant_active("--plant-running-side"):
			side.constant_linear_velocity = tube.course.first.z * tube.course.water
			side.physics_material_override.friction = float(row.grip)
		if T.plant_active("--plant-rough-side"):
			side.physics_material_override.friction = 1.0
		_tubes.append(tube)
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for tube in _tubes:
			await _roll(tube, rate)
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _roll(tube: WaterTube, rate: int) -> void:
	var todo := _starts(tube)
	var bare := await _bare()
	var held: Array[String] = []
	var slowed: Array[String] = []
	var square := 0
	var grazed := 0
	var count := todo.size()
	while not todo.is_empty():
		var lot := todo.slice(0, LANES)
		todo = todo.slice(LANES)
		await _ride(tube, lot)
		for one in lot:
			var line := "%s from %s on (%.2f, %.2f) at %d m/s" % ["the stick at the mouth," if one.to_mouth else "straight on",
					str((one.from as Vector3).round()), one.way.x, one.way.z, int(one.speed)]
			var most_off := SQUARE_DEG if one.spot.y < _floor + Tuning.RADIUS + FLOOR_M else SQUARE_ON_BANK_DEG
			if one.most > HELD_S and one.off <= most_off:
				square += 1
			elif one.most > HELD_S:
				held.append("%s: %.1f s at %s, %d degrees off square" % [line, one.most, str((one.spot as Vector3).snappedf(0.1)), int(one.off)])
			if one.met > 0 and one.graze <= GRAZE_DEG and not one.to_mouth:
				grazed += 1
				var after: float = INF
				# From the step before it touched: what a bank took on the way there is not the side's doing.
				var came: float = one.speeds[one.met - 1] / bare[one.speed][one.met - 1]
				for k in range(one.met, one.speeds.size()):
					after = minf(after, one.speeds[k] / bare[one.speed][k] / came)
				if after < KEPT:
					slowed.append("%s: %.0f %%, %d degrees" % [line, after * 100.0, int(one.graze)])
	print("SIDE %s at %d: %d balls, %d held, %d square on, %d grazed, %d slowed" % [tube.name, rate, count, held.size(), square, grazed, slowed.size()])
	for line in held.slice(0, 8) + slowed.slice(0, 8):
		print("  ", line)
	var label := "%s, %d a second: " % [tube.name, rate]
	t.check(label + "no ball is held", held.is_empty(), "%d of %d, %s" % [held.size(), count, str(held.slice(0, 3))])
	t.check(label + "a ball that grazes the side keeps its speed", slowed.is_empty(), "%d of %d, %s" % [slowed.size(), grazed, str(slowed.slice(0, 3))])
	t.check(label + "enough balls grazed it", grazed >= 8, str(grazed))


func _starts(tube: WaterTube) -> Array[Dictionary]:
	var way = tube.course
	var out: Array[Dictionary] = []
	for s in range(-12, int(way.straight) + 8, EVERY_M):
		var f: Transform3D = way.frame(minf(s, way.straight))
		for hand: float in [-1.0, 1.0]:
			var side := f.basis.x * hand
			var aim := f.origin + side * way.half(s).x
			for angle: int in ANGLES:
				var to := -side.rotated(Vector3.UP, deg_to_rad(angle))
				var from := aim - to * OUT_M
				from.y = _floor + Tuning.RADIUS + 0.1
				if not _free(from) or _tubes.any(func(one: WaterTube) -> bool: return one.course.contains(from)):
					continue
				for speed: float in SPEEDS:
					for to_mouth: bool in [false, true]:
						out.append({"from": from, "way": to, "speed": speed, "to_mouth": to_mouth})
	return out


# What a ball on the bare floor has left, step by step.
func _bare() -> Dictionary:
	var lot: Array[Dictionary] = []
	for speed: float in SPEEDS:
		lot.append({"from": Vector3(0.0, _floor + Tuning.RADIUS + 0.1, 640.0 + speed), "way": Vector3.RIGHT, "speed": speed, "to_mouth": false})
	await _ride(null, lot)
	var out := {}
	for one in lot:
		out[one.speed] = one.speeds
	return out


func _ride(tube: WaterTube, lot: Array[Dictionary]) -> void:
	var hz := Engine.physics_ticks_per_second
	var mouth := Vector3.ZERO if tube == null else tube.course.frame(-tube.course.mouth_m).origin
	for one in lot:
		var events := GameEvents.new()
		world.add_child(events)
		var ball := PlayerBall.new()
		world.add_child(ball)
		ball.setup(Tuning.new(), events, one.from)
		ball.source = Intent.Scripted.new()
		ball.source.hold = {"move": Vector2(0, 1)}
		ball.drive_basis = Basis.looking_at(one.way)
		ball.set_process(false)
		ball.reset_to(one.from, one.way * one.speed)
		ball.body().collision_layer = 0
		one.merge({"ball": ball, "events": events, "at": one.from, "since": 0, "most": 0.0, "spot": Vector3.ZERO,
				"off": 180.0, "now": 180.0, "met": -1, "graze": 90.0, "speeds": PackedFloat32Array(), "last": one.way * one.speed, "side": Vector3.ZERO, "past": false})
	for tick in int(RUN_S * hz):
		await physics_frame
		for one in lot:
			_read(tube, one, tick, hz)
			var at: Vector3 = one.ball.ball_position()
			if one.to_mouth and not tube.contains(at):
				one.ball.drive_basis = Basis.looking_at(((mouth - at) * Vector3(1, 0, 1)).normalized())
			for other in _tubes:
				if other.contains(at):
					one.ball.add_external_accel(other.push(at, one.ball.state.velocity, Vector3.ZERO))
	for one in lot:
		one.ball.queue_free()
		one.events.queue_free()
	await physics_frame


func _read(tube: WaterTube, one: Dictionary, tick: int, hz: int) -> void:
	var at: Vector3 = one.ball.ball_position()
	var velocity: Vector3 = one.ball.state.velocity
	if at.distance_to(one.at) > SPOT_M or (tube != null and tube.contains(at)):
		one.at = at
		one.since = tick
		one.now = 180.0
	var still := float(tick - one.since) / hz
	if still > one.most:
		one.most = still
		one.spot = at
		one.off = one.now
	if tube != null:
		var state := PhysicsServer3D.body_get_direct_state(one.ball.body().get_rid())
		var more := false
		for i in state.get_contact_count():
			var other := state.get_contact_collider_object(i) as Node
			var normal := state.get_contact_local_normal(i)
			if other == null or other.get_parent() != tube:
				continue
			# The next piece of rock, or the back of a bank, is another hit.
			more = more or other.name != "Skirt" or (one.met >= 0 and rad_to_deg(normal.angle_to(one.side)) > OTHER_DEG)
			if absf(normal.y) > 0.6:
				continue
			if one.met < 0:
				one.met = tick
				one.side = normal
				# From the floor: on a bank a ball also pays for the climb.
				if other.name == "Skirt" and at.y < _floor + Tuning.RADIUS + FLOOR_M:
					one.graze = 90.0 - rad_to_deg((one.last as Vector3).angle_to(-normal))
			normal.y = 0.0
			one.now = minf(one.now, rad_to_deg((-one.ball.drive_basis.z).angle_to(-normal)))
		one.past = one.past or (more and one.met >= 0)
		if one.past and one.met == tick:
			one.graze = 90.0
	if one.met < 0 or (not one.past and tick <= one.met + GRAZE_S * hz):
		one.speeds.append(Vector2(velocity.x, velocity.z).length())
	one.last = velocity


func _free(at: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = Augments.WORLD_MASK
	probe.transform = Transform3D(Basis.IDENTITY, at)
	return world.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty()
