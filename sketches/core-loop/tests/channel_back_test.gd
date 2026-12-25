extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# Behind the curved wall of the powerhouse's channel there is no hollow that holds the ball: the solid back stands where
# the wall is drawn, a ball rolled at it stays outside, and one that comes down the channel beside it keeps its speed.

# With --plant-hollow the channels stand without their upright faces.
# PLANT --plant-hollow

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const PARK := "res://src/world/park/park_dam.json"
const ROWS := ["hall_race", "grate_slide"]
# How far the face may stand from the lip.
const OFF_M := 0.1
# Rolled at the back of the first channel's wall from the open side of the hall, square and slanting, with the keys held
# on toward the way out behind it.
const FROM_Z := [496.0, 500.0, 504.0, 508.0]
const FROM_X := 124.0
const SLANTS := [0.0, 0.5, 1.0]
const ROLLS := [10.0, 18.0]
const ROLL_S := 3.0
# Then the keys away from the wall, and how far that has to bring it.
const AWAY_S := 1.5
const AWAY_M := 3.0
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
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed in ROLLS:
			await _stays_out(rows[0], speed, hz)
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


func _stays_out(row: Dictionary, speed: float, hz: int) -> void:
	var path := PipeSweep.frames(row)
	var into := 0
	var caught := 0
	var held := 0
	var tries := 0
	for z: float in FROM_Z:
		for slant: float in SLANTS:
			for enemy in get_nodes_in_group("enemy"):
				enemy.free()
			var way := Vector3(-1.0, 0.0, slant).normalized()
			_game.player.reset_to(Vector3(FROM_X, Tuning.RADIUS + 0.05, z), way * speed)
			var inside := 0
			for i in int(ROLL_S * hz):
				_hold(way)
				await physics_frame
				inside += int(_behind(path, _game.player.ball_position()))
			var stood: Vector3 = _game.player.ball_position()
			for i in int(AWAY_S * hz):
				_hold(Vector3.RIGHT)
				await physics_frame
			var left: float = _game.player.ball_position().distance_to(stood)
			held += int(left < AWAY_M)
			tries += 1
			into += int(inside > 0)
			caught += int(_behind(path, stood))
			print("ROLL %d Hz %.0f m/s z=%.0f slant=%.1f behind the wall %.2f s, comes to %s, then %.1f m away" % [hz, speed, z, slant, float(inside) / hz, stood, left])
	_game.player.source.hold = {}
	_t.check("%d Hz, rolled at the back of the wall at %.0f m/s: it stays outside" % [hz, speed], into == 0, "in the hollow %d of %d times, still there after %.0f s %d times" % [into, tries, ROLL_S, caught])
	_t.check("%d Hz, after %.0f m/s: keys away from the wall bring it out" % [hz, speed], held == 0, "held %d of %d times" % [held, tries])


func _hold(way: Vector3) -> void:
	var seen: Basis = _game.player.drive_basis
	_game.player.source.hold = {"move": Vector2(way.dot(seen.x), -way.dot(seen.z))}


# Under the curved wall, between its foot and its lip.
func _behind(path: Array[PipeSweep.Frame], at: Vector3) -> bool:
	for f in path:
		var rel := at - f.at
		if absf(rel.dot(f.forward)) > PipeSweep.STEP_M:
			continue
		var across := rel.dot(f.right)
		if across > PipeSweep.flat(f, 1.0) and across < f.half and rel.dot(f.up) < PipeSweep.rise(f, across):
			return true
	return false
