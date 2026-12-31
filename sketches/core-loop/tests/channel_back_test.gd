extends "res://tests/machine_falls_on_ball_test.gd"
# guards: src/world/park/pipe_sweep.gd lip skirt rail
# smoke: solo fixed-fps=60 timeout=300s

# Behind the curved wall of the powerhouse's channel there is no hollow that holds the ball: the solid back stands where
# the wall is drawn, a ball beside it rolls out of the hall by itself, and one that comes down the slide keeps its speed.

# With --plant-hollow the channels stand without their upright faces, with --plant-no-floor the sloping floors are gone.
# PLANT --hz=60 --plant-hollow -> [hall_race: the back of its wall is closed]
# PLANT --hz=60 --plant-no-floor -> [60 Hz, on the floor beside the slide at 0 m/s: it comes out of the hall]

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const PARK := "res://src/world/park/park_dam.json"
const ROWS := ["hall_race", "grate_slide"]
# How far the face may stand from the lip.
const OFF_M := 0.1
# The sloping floors beside the first channel's wall and between two boilers: a ball that missed the slide lands on one,
# anywhere, and rolls back over the wall into the channel or onto the slide, with no key held.
const LANDS := [Vector2(120.0, 495.0), Vector2(120.0, 507.0), Vector2(124.0, 501.0), Vector2(126.5, 494.5), Vector2(126.5, 509.0),
	Vector2(130.0, 500.5), Vector2(138.6, 500.5), Vector2(138.6, 503.0), Vector2(129.5, 517.5), Vector2(133.0, 517.0), Vector2(138.0, 516.5)]
const ROLLS := [0.0, 4.0, 14.0]
# What runs without --full: one place on each floor and the far corner of the first, dropped and fast.
const FEW_LANDS := [Vector2(120.0, 507.0), Vector2(138.6, 503.0), Vector2(133.0, 517.0)]
const FEW_ROLLS := [0.0, 14.0]
const DROP_M := 6.0
const LEAVE_S := 15.0
# A ball that has lain still for so long has stopped for good.
const REST_S := 1.0
const OUT_X := 98.0
# A fast ball may roll right across the channel and stop on the open floor by the west wall. From there one key held
# along the channel is enough.
const ACROSS_X := 108.0
const KEY_S := 5.0
const CEILING := 18.0
# Down the second channel along the edge that the first one's wall runs beside.
const RIDES := [14.0, 26.0]
const RIDE_FROM := 12.0
const RIDE_TO := 44.0
# In the step in which a fast ball meets a face it is set down at the face, short of its way, and goes on at full speed.
# So its way is read over this long; a ball that is held stands still for longer.
const RIDE_OVER_S := 0.05
const EDGE_M := 1.3


func _suite() -> String:
	return "channel_back_test"


func _all() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var rows: Array = park.pipe_rows.filter(func(row): return row.id in ROWS)
	for i in rows.size():
		_back_is_flat(rows[i])
	if T.plant_active("--plant-no-floor"):
		for floor_id in ["hall_apron", "boiler_apron"]:
			_game.world.pipe_works.get_node(floor_id).free()
		await physics_frame
	var full := "--full" in OS.get_cmdline_user_args()
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed in ROLLS if full else FEW_ROLLS:
			await _comes_back(speed, hz, LANDS if full else FEW_LANDS)
		for speed in RIDES:
			await _rides_past(rows[1], speed, hz)


# Looked at level from outside, at every step and every height up to the lip.
func _back_is_flat(row: Dictionary) -> void:
	var path := PipeSweep.frames(row)
	var body: Node3D = _game.world.pipe_works.get_node(String(row.id))
	var faces := PackedVector3Array()
	for solid: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		var shape := solid.shape as ConcavePolygonShape3D
		if T.plant_active("--plant-hollow"):
			shape.set_faces(_without_back(shape.get_faces()))
		faces.append_array(shape.get_faces())
	var hollow := 0
	var seen := 0
	for i in range(1, path.size() - 1):
		var f := path[i]
		if PipeSweep.foot(f, 1.0) < 0.3:
			continue
		var lip := f.at + f.right * f.half + f.up * PipeSweep.rise(f, f.half)
		var out := Vector3(f.right.x, 0.0, f.right.z).normalized()
		for share in [0.2, 0.5, 0.8]:
			var at := Vector3(lip.x, lerpf(maxf(0.1, float(row.skirt_to)), lip.y, share), lip.z)
			var gap := INF
			for k in range(0, faces.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(at + out * 3.0, -out, faces[k], faces[k + 1], faces[k + 2])
				if hit != null:
					gap = minf(gap, absf(3.0 - (at + out * 3.0).distance_to(hit)))
			seen += 1
			hollow += int(gap > OFF_M)
	_t.check("%s: the back of its wall is closed" % row.id, seen > 20 and hollow == 0, "%d of %d places open" % [hollow, seen])


func _without_back(faces: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in range(0, faces.size(), 3):
		var normal := (faces[k + 1] - faces[k]).cross(faces[k + 2] - faces[k]).normalized()
		if absf(normal.y) > 0.01:
			out.append_array([faces[k], faces[k + 1], faces[k + 2]])
	return out


# How much of its speed a ball keeps on the way past the first channel's wall.
func _rides_past(row: Dictionary, speed: float, hz: int) -> void:
	var path := PipeSweep.frames(row)
	var f: PipeSweep.Frame = path.filter(func(one): return one.run >= RIDE_FROM)[0]
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.player.source.hold = {}
	var last: Vector3 = f.at - f.right * (f.half - EDGE_M) + f.up * (Tuning.RADIUS + 0.05)
	_game.player.reset_to(last, f.forward * speed)
	var span := ceili(RIDE_OVER_S * hz)
	var ways := PackedFloat32Array()
	var slowest := INF
	var run := f.run
	var ticks := 0
	while run < RIDE_TO and ticks < 6 * hz:
		await physics_frame
		ticks += 1
		var at: Vector3 = _game.player.ball_position()
		if ticks > 2:
			ways.append(at.distance_to(last))
		if ways.size() >= span:
			var gone := 0.0
			for way in ways.slice(-span):
				gone += way
			slowest = minf(slowest, gone * hz / span)
		last = at
		for one in path:
			if absf((at - one.at).dot(one.forward)) < PipeSweep.STEP_M and at.distance_to(one.at) < one.half + 3.0:
				run = maxf(run, one.run)
	print("RIDE %d Hz %.0f m/s slowest %.1f at run %.0f after %.1f s, ball %s" % [hz, speed, slowest, run, float(ticks) / hz, last])
	_t.check("%d Hz, down the slide at %.0f m/s: it is not held" % [hz, speed], run >= RIDE_TO and slowest > speed * 0.95, "slowest %.1f m/s, came to %.0f m" % [slowest, run])


func _comes_back(speed: float, hz: int, lands: Array) -> void:
	var stayed := []
	var longest := 0.0
	var crossed := 0
	for land: Vector2 in lands:
		for turn in (1 if speed == 0.0 else 4):
			for enemy in get_nodes_in_group("enemy"):
				enemy.free()
			var way := Vector3.LEFT.rotated(Vector3.UP, TAU * turn / 4.0)
			var on := _top(Vector3(land.x, CEILING, land.y))
			_game.player.source.hold = {}
			_game.player.reset_to(on + Vector3.UP * (Tuning.RADIUS + (DROP_M if speed == 0.0 else 0.05)), way * speed)
			var ticks := 0
			var still := 0
			var last: Vector3 = _game.player.ball_position()
			while ticks < LEAVE_S * hz and still < REST_S * hz and _game.player.ball_position().x > OUT_X:
				await physics_frame
				ticks += 1
				var now: Vector3 = _game.player.ball_position()
				still = still + 1 if now.distance_to(last) * hz < 0.05 else 0
				last = now
			longest = maxf(longest, float(ticks) / hz)
			var rested: Vector3 = _game.player.ball_position()
			if rested.x > OUT_X and rested.x < ACROSS_X:
				crossed += 1
				for tick in int(KEY_S * hz):
					var seen: Basis = _game.player.drive_basis
					_game.player.source.hold = {"move": Vector2(Vector3.BACK.dot(seen.x), -Vector3.BACK.dot(seen.z))}
					await physics_frame
					if _game.player.ball_position().x <= OUT_X:
						break
				_game.player.source.hold = {}
			var at: Vector3 = _game.player.ball_position()
			if at.x > OUT_X:
				stayed.append(at.snapped(Vector3.ONE * 0.1))
			print("BACK %d Hz %.0f m/s from %s way %s: %.1f s, ends at %s with %.1f m/s" % [hz, speed, on, way.snapped(Vector3.ONE), float(ticks) / hz, at, _game.player.planar_velocity().length()])
	_t.check("%d Hz, on the floor beside the slide at %.0f m/s: it comes out of the hall" % [hz, speed], stayed.is_empty(), "%d stayed %s, %d needed the key, longest %.1f s" % [stayed.size(), stayed, crossed, longest])
