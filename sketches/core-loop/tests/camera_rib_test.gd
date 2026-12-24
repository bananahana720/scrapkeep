extends SceneTree

# A ball that rolls out past the end of a wall leaves the wall's last rib between itself and the lens. A picture is bad
# when the ball is not in it, or when a wall's rock nearer than the ball covers the crosshair or more than half of it.
# One exception: rock over more than half of the picture is no fault while the whole ball and the crosshair are free. The
# ball then rolls close along a wall that stands beside the view, and the player loses neither the ball nor the aim. That
# lasts for as long as the wall does. More than three fifths of the picture are too much for longer than a blink even so.
# Here: such pictures never last, the lens never jumps on its way past, and the rib opens only where it has to.
# The ball itself always has its window in rock and ground, see cliff_lens.gdshaderinc.
# PLANT --plant-whole-rib -> [the Flume, 60 Hz: no bad picture lasts]
# PLANT --plant-forgets -> [the Flume, 60 Hz: no bad picture lasts]
# PLANT --plant-open-ground -> [a bank of 30 degrees never opens]
# PLANT --plant-late-cut -> [the stone behind an open rib is there from its first picture]
# PLANT --plant-all-open -> [only rock and steep ground open]
# PLANT --plant-shut-rock -> [every kind of rock opens]
# PLANT --plant-wide-wall -> [the Pit, 60 Hz: a wall beside a free ball never takes more than three fifths of the picture for long]
# PLANT --plant-half-ball -> [a ball with a wall before one side of it is not free]
const T := preload("res://tests/support/t.gd")
const Walk := preload("res://tools/support/camera_walk.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
# The high parks have no such corner among their first places, and of the Dam only the roll below counts.
const PARKS := {"park_dam": ["the Dam", [60]], "park_flume": ["the Flume", [60, 120]], "park_pit": ["the Pit", [60, 90]], "park_sinkhole": ["the Sinkhole", [60]]}
# Every kind of rock a wall is drawn in.
const ROCKS := ["res://assets/park/cliff_rock.gdshader", "res://assets/park/crag_rock.gdshader"]
const PLACES := 10
const ALONE := "park_dam"
const LOOKS := [0.0, 45.0, 315.0]
# Two long rolls from further down the list. In the Pit half of the picture is wall for as long as the wall lasts, at the
# Dam a corner of it comes nearer than anywhere else.
const ALSO := {
	"park_pit": [{"at": Vector3(-550.0, 23.3, 423.0), "wall": Vector3.FORWARD, "look": 270.0, "speed": 24.0, "lasts": 4.0}],
	"park_dam": [{"at": Vector3(-199.0, 0.0, 612.0), "wall": Vector3.LEFT, "look": 270.0, "speed": 24.0, "lasts": 4.0}],
}
const LASTS_S := 0.2
const JUMP_M := 1.5
# Metres a second between the lens and the ball: a jump of a metre and a half at 60 Hz has 90.
const PACE := 45.0
const OPENS := ["res://assets/park/cliff_lens.gdshaderinc", "res://src/world/park/park_terrain.gd"]


class Eye extends "res://tools/support/camera_walk.gd":
	const WIDE := 8
	const HIGH := 5
	# The window of rib_window.gdshaderinc, a little smaller than where it begins to close.
	const WINDOW := Vector2(0.67, 0.97)
	const REACHES := 0.92
	const FOOT := 0.9
	const STEEP := 0.7
	const BALL_SIDE := 0.8
	const TOO_MUCH := 0.6
	var hz := 60
	var whole := false
	var late := false
	var centre_only := false
	var bad := 0
	var longest := 0
	# How long a wall takes more than this share of the picture while the ball and the crosshair are free.
	var flanked := 0
	var any_wall := false
	var most := 0.0
	var opened := 0
	var uncut := 0
	var where := ""
	var _run := 0
	var _flanked := 0
	var _cut := false

	# Whether the ball is free for an eye behind it, with nothing on the way but what the test put there.
	func ball_free(ball: Vector3) -> bool:
		_ball.at = ball
		rig.cam.global_transform = Transform3D(Basis.IDENTITY, ball + Vector3(0.0, 1.0, 8.0))
		return _ball_free(rig.cam.global_position, rig.cam.to_local(ball))

	func _judge(_out: Dictionary, before: Vector3, local: Vector3, _seen: Vector3, _tick: int, name: String) -> void:
		var eye := rig.cam.global_position
		var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
		var axes := rig.cam.global_basis
		var covered := 0
		for y in HIGH:
			for x in WIDE:
				covered += int(_rock_before(eye, axes * Vector3(((x + 0.5) * 2.0 / WIDE - 1.0) * half * ASPECT, ((y + 0.5) * 2.0 / HIGH - 1.0) * half, -1.0), -local.z))
		var framed := local.z < -1.0 and absf(local.y) < -local.z * half and absf(local.x) < -local.z * half * ASPECT
		var fine := framed and not _rock_before(eye, -axes.z, -local.z)
		var filled := covered > (0.0 if any_wall else TOO_MUCH * WIDE * HIGH)
		_run = 0 if fine and (covered * 2 <= WIDE * HIGH or _ball_free(eye, local)) else _run + 1
		_flanked = _flanked + 1 if filled and _run == 0 else 0
		flanked = maxi(flanked, _flanked)
		bad += int(_run > 0)
		if _run > longest:
			longest = _run
			where = name
		most = maxf(most, local.distance_to(before))
		opened += int(rig.passes_rib() > 0.0)
		uncut += int(rig.passes_rib() > 0.0 and not _cut)
		_cut = false

	func _on_cut(eye: Vector3, at: Vector3, depth: float) -> void:
		super(eye, at, depth)
		_cut = _cut or depth - (0.3 if late else 0.0) >= -0.05

	# Whether no rock stands before the middle of the ball nor before any of its four sides.
	func _ball_free(eye: Vector3, local: Vector3) -> bool:
		for side: Vector2 in [Vector2.ZERO] if centre_only else [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to := local + Vector3(side.x, side.y, 0.0) * BALL_SIDE
			if _rock_before(eye, rig.cam.global_basis * to / maxf(-local.z, 0.01), -local.z):
				return false
		return true

	# Whether a wall's rock that is drawn stands nearer than the ball on this line.
	func _rock_before(eye: Vector3, way: Vector3, depth: float) -> bool:
		if depth <= 0.0:
			return false
		var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
		var ball := rig.cam.global_basis.inverse() * (_ball.at - eye)
		var local := rig.cam.global_basis.inverse() * way
		var spot := Vector2((local.x / -local.z - 0.5 * ball.x / depth) / half / ASPECT, local.y / -local.z / half + 0.05)
		var window := (spot / WINDOW).length() < 1.0 and rig.passes_rib() > 0.5 and not whole
		_ray.to = eye + way * depth * 0.97
		_ray.from = eye
		for i in 5:
			var hit := space.intersect_ray(_ray)
			if hit.is_empty():
				return false
			var at: Vector3 = hit.position
			var part := (at - eye).dot(way) / way.length_squared() / depth
			var steep: bool = (hit.normal as Vector3).y < STEEP
			if not (rig.passes_ground() > 0.5 and part < 0.82) \
					and not (window and steep and part < REACHES and at.y - lerpf(eye.y, _ball.at.y, part) > -FOOT):
				return steep
			_ray.from = at + way.normalized() * 0.05
		return false


var t := T.new("camera_rib_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	ParkTerrain.draw_regions = false
	await _open_ground()
	await _free_ball()
	for row: Dictionary in ParkDefs.DEFS:
		if PARKS.has(row.map):
			await _park(row)
	_only_rock_opens()
	quit(t.verdict())


func _eye(ground: Callable, hz: int) -> Eye:
	var walk := Eye.new(world, ground)
	walk.hz = hz
	walk.whole = T.plant_active("--plant-whole-rib")
	walk.no_ease = T.plant_active("--plant-forgets")
	walk.late = T.plant_active("--plant-late-cut")
	walk.centre_only = T.plant_active("--plant-half-ball")
	walk.any_wall = T.plant_active("--plant-wide-wall")
	return walk


# Level ground, a bank and the view along a wall have nothing before the ball, so nothing may open there.
func _open_ground() -> void:
	for steep: float in [0.0, 30.0]:
		var land := Walk.valley(world, 30.0, steep if steep > 0.0 else 0.01, 2.0)
		var height: Callable = land.ground
		if T.plant_active("--plant-open-ground"):
			height = _post(land.body, height)
		await physics_frame
		var opened := 0
		for look: float in [0.0, 90.0, 180.0, 270.0]:
			for pitch: float in [-0.5, -0.05, 0.4]:
				var walk := _eye(height, 60)
				walk.pass_by(walk.rest_on(Walk.beside(land.ground, 30.0)), Vector3.RIGHT, deg_to_rad(look), pitch, 60, 14.0, Walk.tally())
				opened += walk.opened
				walk.rig.free()
		t.check("%s never opens" % ("level ground" if steep == 0.0 else "a bank of 30 degrees"), opened == 0, "%d pictures" % opened)
		land.body.free()


# What may excuse a wall over most of the picture: the whole ball in sight, not only its middle.
func _free_ball() -> void:
	var free := []
	for edge: float in [-1.5, -0.3]:
		var wall := StaticBody3D.new()
		var part := CollisionShape3D.new()
		part.shape = BoxShape3D.new()
		part.shape.size = Vector3(20.0, 30.0, 1.0)
		wall.add_child(part)
		wall.position = Vector3(edge - 10.0, 200.0, 4.0)
		world.add_child(wall)
		await physics_frame
		await physics_frame
		var walk := _eye(func(_x: float, _z: float) -> float: return 0.0, 60)
		free.append(walk.ball_free(Vector3(0.0, 200.0, 0.0)))
		walk.rig.free()
		wall.free()
	t.check("a ball beside a wall is free", free[0])
	t.check("a ball with a wall before one side of it is not free", not free[1])


# A rib of rock on the open ground, for the ball to roll past.
func _post(body: StaticBody3D, ground: Callable) -> Callable:
	var part := CollisionShape3D.new()
	part.shape = BoxShape3D.new()
	part.shape.size = Vector3(2.0, 16.0, 3.0)
	part.position = Vector3(17.0, 0.0, 0.0)
	body.add_child(part)
	return func(x: float, z: float) -> float: return maxf(ground.call(x, z), 8.0 if absf(x - 17.0) < 1.0 and absf(z) < 1.5 else 0.0)


func _park(row: Dictionary) -> void:
	var ground := ParkTerrain.new()
	root.add_child(ground)
	ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
	var rolls: Array = ALSO.get(row.map, []).duplicate()
	for place: Dictionary in Sites.find(ground, PLACES) if row.map != ALONE else []:
		for look: float in LOOKS:
			rolls.append({"at": place.at, "wall": place.wall, "look": look, "speed": 14.0, "lasts": 1.2})
	for hz: int in PARKS[row.map][1]:
		var bad := 0
		var longest := 0
		var most := 0.0
		var uncut := 0
		var flanked := 0
		var where := ""
		for roll: Dictionary in rolls:
			var walk := _eye(height, hz)
			walk.roll_s = roll.lasts
			walk.pass_by(walk.rest_on(roll.at + Vector3.UP), roll.wall, deg_to_rad(roll.look), -0.05, hz, roll.speed, Walk.tally())
			bad += walk.bad
			uncut += walk.uncut
			flanked = maxi(flanked, walk.flanked)
			most = maxf(most, walk.most)
			if walk.longest > longest:
				longest = walk.longest
				where = walk.where
			walk.rig.free()
		var name := "%s, %d Hz" % [PARKS[row.map][0], hz]
		t.check("%s: no bad picture lasts" % name, longest <= LASTS_S * hz, "%.2f s, %.2f s in all, %s" % [float(longest) / hz, float(bad) / hz, where])
		t.check("%s: a wall beside a free ball never takes more than three fifths of the picture for long" % name, flanked <= LASTS_S * hz, "%.2f s" % (float(flanked) / hz))
		t.check("%s: the lens never jumps" % name, most <= JUMP_M and most * hz <= PACE, "%.2f m from one picture to the next" % most)
		t.check("%s: the stone behind an open rib is there from its first picture" % name, uncut == 0, "%d pictures" % uncut)
	ground.free()


# The floor, machines, warnings and things stay as they are.
func _only_rock_opens() -> void:
	var others := PackedStringArray()
	var paths := PackedStringArray([OPENS[0]] if T.plant_active("--plant-all-open") else [])
	for folder: String in ["res://assets/shaders", "res://src/combat", "res://src/boss", "res://src/world", "res://src/presentation"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() in ["gdshader", "gdshaderinc"] and file != "rib_window.gdshaderinc":
				paths.append(folder.path_join(file))
	for path: String in paths:
		var code := FileAccess.get_file_as_string(path)
		if code.contains("rib_pass") or code.contains("rib_window"):
			others.append(path.get_file())
	var both := OPENS.all(func(path: String) -> bool: return FileAccess.get_file_as_string(path).contains("rib_open("))
	t.check("only rock and steep ground open", others.is_empty() and both, ", ".join(others))
	var shut := ROCKS.filter(func(path: String) -> bool: return T.plant_active("--plant-shut-rock") or not FileAccess.get_file_as_string(path).contains("rock_opens("))
	t.check("every kind of rock opens", shut.is_empty(), ", ".join(PackedStringArray(shut)))
