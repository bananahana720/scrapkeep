extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# Behind the curved wall of the powerhouse's channel there is no hollow that holds the ball: the solid back stands where
# the wall is drawn, a ball beside it rolls out of the hall by itself, and one that comes down the slide keeps its speed.

# PLANTS --plant-hollow -> red: the channels stand without their upright faces. --plant-no-floor -> red: the sloping
# floor is gone.

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const PARK := "res://src/world/park/park_dam.json"
const ROWS := ["hall_race", "grate_slide"]
# How far the face may stand from the lip.
const OFF_M := 0.1
# The sloping floor beside the first channel's wall: a ball that missed the slide lands on it, anywhere, and rolls back
# over the wall into the channel and out of the hall, with no key held.
const LANDS := [Vector2(120.0, 495.0), Vector2(120.0, 507.0), Vector2(124.0, 501.0), Vector2(126.5, 494.5), Vector2(126.5, 509.0),
	Vector2(130.0, 500.5), Vector2(138.6, 500.5), Vector2(138.6, 503.0)]
const ROLLS := [0.0, 4.0, 14.0]
const DROP_M := 6.0
const LEAVE_S := 15.0
const OUT_X := 98.0
const CEILING := 18.0
# Down the second channel along the edge that the first one's wall runs beside.
const RIDES := [14.0, 26.0]
const RIDE_FROM := 12.0
const RIDE_TO := 44.0
const EDGE_M := 1.3


func _suite() -> String:
	return "channel_back_test"


func _all() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var rows: Array = park.pipe_rows.filter(func(row): return row.id in ROWS)
	for i in rows.size():
		_back_is_flat(rows[i])
	if T.plant_active("--plant-no-floor"):
		_game.world.pipe_works.get_node("hall_apron").free()
		await physics_frame
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed in ROLLS:
			await _comes_back(speed, hz)
		for speed in RIDES:
			await _rides_past(rows[1], speed, hz)


# Looked at level from outside, at every step and every height up to the lip.
func _back_is_flat(row: Dictionary) -> void:
	var path := PipeSweep.frames(row)
	var body: Node3D = _game.world.pipe_works.get_node(String(row.id))
	var shape: ConcavePolygonShape3D = (body.get_child(0) as CollisionShape3D).shape
	if T.plant_active("--plant-hollow"):
		shape.set_faces(_without_back(shape.get_faces()))
	var faces := shape.get_faces()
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
	var slowest := INF
	var run := f.run
	var ticks := 0
	while run < RIDE_TO and ticks < 6 * hz:
		await physics_frame
		ticks += 1
		var at: Vector3 = _game.player.ball_position()
		if ticks > 2:
			slowest = minf(slowest, at.distance_to(last) * hz)
		last = at
		for one in path:
			if absf((at - one.at).dot(one.forward)) < PipeSweep.STEP_M and at.distance_to(one.at) < one.half + 3.0:
				run = maxf(run, one.run)
	print("RIDE %d Hz %.0f m/s slowest %.1f at run %.0f after %.1f s, ball %s" % [hz, speed, slowest, run, float(ticks) / hz, last])
	_t.check("%d Hz, down the slide at %.0f m/s: it is not held" % [hz, speed], run >= RIDE_TO and slowest > speed * 0.95, "slowest %.1f m/s, came to %.0f m" % [slowest, run])


func _comes_back(speed: float, hz: int) -> void:
	var stayed := []
	var longest := 0.0
	for land: Vector2 in LANDS:
		for turn in (1 if speed == 0.0 else 4):
			for enemy in get_nodes_in_group("enemy"):
				enemy.free()
			var way := Vector3.LEFT.rotated(Vector3.UP, TAU * turn / 4.0)
			var on := _top(Vector3(land.x, CEILING, land.y))
			_game.player.source.hold = {}
			_game.player.reset_to(on + Vector3.UP * (Tuning.RADIUS + (DROP_M if speed == 0.0 else 0.05)), way * speed)
			var ticks := 0
			while ticks < LEAVE_S * hz and _game.player.ball_position().x > OUT_X:
				await physics_frame
				ticks += 1
			var at: Vector3 = _game.player.ball_position()
			longest = maxf(longest, float(ticks) / hz)
			if at.x > OUT_X:
				stayed.append(at.snapped(Vector3.ONE * 0.1))
			print("BACK %d Hz %.0f m/s from %s way %s: %.1f s, ends at %s with %.1f m/s" % [hz, speed, on, way.snapped(Vector3.ONE), float(ticks) / hz, at, _game.player.planar_velocity().length()])
	_t.check("%d Hz, on the floor beside the slide at %.0f m/s: it rolls out of the hall" % [hz, speed], stayed.is_empty(), "%d stayed %s, longest %.1f s" % [stayed.size(), stayed, longest])
