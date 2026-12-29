extends "res://tests/tube_mouth_test.gd"
# smoke: fixed-fps=90

# The water's draw before the mouth of park_sinkhole's first tube (water_tube.gd _mouth_pull), at 60, 90
# and 120 ticks a second. Rules:
# - a ball at rest against the west wall goes in with the stick ahead, ahead and right, or ahead and left
# - so does one that runs into that wall with ahead and right held
# - a ball that passes before the mouth or leaves it at 5, 11 or 20 m/s keeps its speed and direction
# - a ball at rest before this mouth or a ring tube's, with no key or with a key to the side or back,
#   moves as it does without the draw
# Plant: without the draw, a ball held into the wall stays out.

const REST_Z := [-320.0, -317.0, -314.0, -311.0, -308.0]
const AHEAD := Vector2(0, 1)
const RIGHT := Vector2(0.7, 0.7)
const LEFT := Vector2(-0.7, 0.7)
const INTO_WALL_X := [-20.0, -15.0, -10.0, -5.0]
const INTO_WALL_SPEEDS := [5.0, 14.0]
const GO_S := 12.0
# Balls before the mouth: where from (x, z) and which way, passing across it or leaving it.
# A ball that crosses has the stick ahead, toward the mouth, so only its speed keeps the draw off it.
const PASSES := [["across from the west", Vector2(-14, -303), Vector3(1, 0, 0), AHEAD], ["across from the east", Vector2(14, -303), Vector3(-1, 0, 0), AHEAD],
	["across further out", Vector2(-8, -315), Vector3(1, 0, 0), AHEAD], ["out of the mouth", Vector2(0, -291), Vector3(0, 0, -1), Vector2.ZERO],
	["out of the mouth aslant", Vector2(4, -292), Vector3(0.45, 0, -0.9), Vector2.ZERO]]
const PASS_SPEEDS := [5.0, 11.0, 20.0]
const PASS_S := 1.5
# Both balls of a pair are compared while the one without the draw is at least this fast.
const COMPARED := 4.5
const SAME_MPS := 0.05
const SAME_DEG := 0.5
const LEFT_ALONE := [["no key", Vector2.ZERO], ["back", Vector2(0, -1)], ["left", Vector2(-1, 0)], ["right", Vector2(1, 0)]]
# Where a waiting ball is put down: the share of the mouth's half width to the side, and of the apron's length out.
const WAITS := [Vector2(0.0, 0.15), Vector2(0.6, 0.15), Vector2(-0.4, 0.6)]
const WAIT_S := 5.0
const SAME_M := 0.05
const RING := "ring_tube_1"

var tube


func _run() -> void:
	t = T.new("mouth_pull_test")
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		var rig := Contraptions.new()
		world.add_child(rig)
		rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
		tube = rig.tubes[0]["tube"]
		for i in 2:
			await physics_frame
		await _rest(hz)
		await _into_the_wall(hz)
		await _passing(hz)
		await _left_alone(hz, "corkscrew_1")
		tube = rig.tubes.filter(func(row): return row["spec"]["id"] == RING)[0]["tube"]
		await _left_alone(hz, RING)
		rig.free()
		await physics_frame
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _rest(hz: int) -> void:
	var places := []
	for z: float in REST_Z:
		var place := _against_the_wall(z)
		t.check("%d Hz: the west wall is found at z %.0f" % [hz, z], place.is_finite(), str(place))
		if place.is_finite():
			places.append(place)
	for stick: Vector2 in [AHEAD, RIGHT, LEFT]:
		var rides := places.map(func(p: Vector3): return _placed(p, Vector3.ZERO, stick))
		await _go(rides, hz)
		var out := rides.filter(func(r): return r.in_s < 0.0)
		t.check("%d Hz: from rest at the wall, stick %s, every ball goes in" % [hz, stick], out.is_empty() and rides.size() == REST_Z.size(), str(out.map(_told)))
		_drop(rides)
	tube.set("pull_off", true)
	var held := places.map(func(p: Vector3): return _placed(p, Vector3.ZERO, RIGHT))
	await _go(held, hz)
	t.check("%d Hz plant: without the draw a ball held into the wall stays out" % hz, held.any(func(r): return r.in_s < 0.0), "all went in")
	_drop(held)
	tube.set("pull_off", false)


func _into_the_wall(hz: int) -> void:
	var rides := []
	for speed: float in INTO_WALL_SPEEDS:
		for x: float in INTO_WALL_X:
			rides.append(_ball(x, speed, RIGHT))
	await _go(rides, hz)
	var out := rides.filter(func(r): return r.in_s < 0.0)
	t.check("%d Hz: a ball run into the wall with ahead and right held goes in" % hz, out.is_empty(), str(out.map(_told)))
	_drop(rides)


func _passing(hz: int) -> void:
	for row: Array in PASSES:
		for speed: float in PASS_SPEEDS:
			var from := Vector3(row[1].x, 0.0, row[1].y)
			from.y = _under(from) + Tuning.RADIUS + 0.05
			var way: Vector3 = row[2].normalized()
			var fresh := _placed(from, way * speed, row[3])
			var old := _placed(from, way * speed, row[3])
			var ticks := 0
			var most_mps := 0.0
			var most_deg := 0.0
			for k in int(PASS_S * hz):
				_drive(fresh)
				tube.set("pull_off", true)
				_drive(old)
				tube.set("pull_off", false)
				await physics_frame
				var a: Vector3 = fresh.ball.state.velocity
				var b: Vector3 = old.ball.state.velocity
				if b.length() < COMPARED:
					break
				ticks += 1
				most_mps = maxf(most_mps, absf(a.length() - b.length()))
				most_deg = maxf(most_deg, rad_to_deg(a.angle_to(b)))
			var end: Vector3 = old.ball.state.velocity
			print("PASS %d Hz %s at %.0f: compared %.2f s, end %.2f m/s without, %.2f with; most apart %.3f m/s, %.2f deg" % [hz, row[0], speed,
				float(ticks) / hz, end.length(), fresh.ball.state.velocity.length(), most_mps, most_deg])
			t.check("%d Hz: %s at %.0f m/s keeps speed and direction" % [hz, row[0], speed], ticks >= hz / 8 and most_mps <= SAME_MPS and most_deg <= SAME_DEG,
				"%.3f m/s, %.2f deg over %d ticks" % [most_mps, most_deg, ticks])
			_drop([fresh, old])


func _left_alone(hz: int, id: String) -> void:
	var way = tube.course
	var ahead: Vector3 = way.first.z
	for spot: Vector2 in WAITS:
		var from: Vector3 = way.start - ahead * (way.mouth_m + way.apron_m * spot.y) + way.first.x * (way.mouth.x * spot.x)
		from.y = _under(from) + Tuning.RADIUS + 0.05
		for row: Array in LEFT_ALONE:
			var fresh := _placed(from, Vector3.ZERO, row[1])
			var old := _placed(from, Vector3.ZERO, row[1])
			for ride: Dictionary in [fresh, old]:
				ride.ball.drive_basis = Basis(Vector3.UP, atan2(-ahead.x, -ahead.z))
			for k in int(WAIT_S * hz):
				_drive(fresh)
				tube.set("pull_off", true)
				_drive(old)
				tube.set("pull_off", false)
				await physics_frame
			var a: Vector3 = fresh.ball.ball_position()
			var b: Vector3 = old.ball.ball_position()
			print("WAIT %d Hz %s %s from %s: moved %.2f m without the draw, %.2f with, apart %.3f" % [hz, id, row[0], from.round(),
				b.distance_to(from), a.distance_to(from), a.distance_to(b)])
			t.check("%d Hz: %s, %s before the mouth, a waiting ball moves as without the draw (%s)" % [hz, id, row[0], spot], a.distance_to(b) <= SAME_M, "%.3f m apart" % a.distance_to(b))
			_drop([fresh, old])


# Where a ball touches the west wall at z, coming from the middle: the first place from x -12 outward
# with something steep a ball's radius to the west.
func _against_the_wall(z: float) -> Vector3:
	var space := root.get_world_3d().direct_space_state
	for i in 100:
		var at := Vector3(-12.0 - 0.25 * i, 0.0, z)
		at.y = _under(at) + Tuning.RADIUS + 0.05
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3(-Tuning.RADIUS - 0.25, 0, 0), 1))
		if not hit.is_empty() and hit.normal.y < 0.5:
			return Vector3(hit.position.x + Tuning.RADIUS + 0.05, at.y, z)
	return Vector3.INF


# The height of what lies under a place, apron or ground.
func _under(at: Vector3) -> float:
	var top: float = tube.course.start.y
	var hit := root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(at.x, top, at.z), Vector3(at.x, top - 30.0, at.z), 1))
	return terrain.height(at.x, at.z) if hit.is_empty() else maxf(hit.position.y, terrain.height(at.x, at.z))


func _placed(at: Vector3, velocity: Vector3, stick: Vector2) -> Dictionary:
	var ride := _ball(at.x, 0.0, stick)
	ride.ball.reset_to(at, velocity)
	ride.from = at
	return ride


func _drive(ride: Dictionary) -> void:
	var b = ride.ball
	var at: Vector3 = b.ball_position()
	var v: Vector3 = b.state.velocity
	b.add_external_accel(tube.push(at, v, b.held_heading()) + tube.steer(at, v, b.held_heading()))
	if tube.steers(at):
		b.steered_by_ground()


func _go(rides: Array, hz: int) -> void:
	for k in int(GO_S * hz):
		for ride in rides.filter(func(r): return r.in_s < 0.0):
			_drive(ride)
		await physics_frame
		for ride in rides.filter(func(r): return r.in_s < 0.0):
			var at: Vector3 = ride.ball.ball_position()
			ride.where = at.round()
			if tube.course.locate(at).x > 0.0 and tube.contains(at):
				ride.in_s = float(k) / hz
		if rides.all(func(r): return r.in_s >= 0.0):
			return


func _told(ride: Dictionary) -> String:
	return "x %.0f v %.0f from %s ended %s" % [ride.x, ride.speed, ride.get("from", "far"), ride.where]


func _drop(rides: Array) -> void:
	for ride in rides:
		ride.ball.queue_free()
		ride.events.queue_free()
