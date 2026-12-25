extends SceneTree
# smoke: timeout=180s
# The wall of the Sinkhole's hole is a model that stands in for the solid ground and is drawn from both sides. With the
# wall at the player's back the lens stands in the rock behind it, and after the win the back of that wall filled the
# picture. The way of a player who rolled along it, every look, against the model itself.
# PLANT --plant-wall-stays -> [the wall before the lens is gone]
# PLANT --plant-wall-goes -> [a wall seen across open air stays]
# PLANT --plant-bare-paint -> [the wall and the stone at it ask for the rock]

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const MODEL := "res://assets/models/park/landmark_sinkhole.glb"
const MIDDLE := Vector3(0.0, 0.0, 350.0)
const RULE := "res://assets/shaders/wall_carries.gdshaderinc"
const PAINTS: Array[String] = ["res://assets/materials/dig_stone/hole_rock.gdshader", "res://assets/materials/dig_stone/stone.tres"]
# Seconds and places of the ball.
const WAY := [[0.0, Vector3(14.69, -98.96, 413.88)], [0.4, Vector3(13.0, -99.0, 414.97)], [0.6, Vector3(12.2, -99.0, 414.92)],
	[0.8, Vector3(11.42, -99.0, 414.85)], [1.0, Vector3(10.52, -99.0, 414.31)], [1.4, Vector3(8.44, -99.0, 411.12)]]
const LEAD_S := 0.5
const RATES: Array[int] = [30, 60, 90, 120]
# The wall is looked at this often a second.
const LOOKS_HZ := 5
# How much of the picture before the ball the back of the wall may still cover.
const MOST := 0.1
const IN_ROCK_M := 1.0


class Walk extends "res://tools/support/camera_walk.gd":
	var rule := {}
	var rock: TriangleMesh
	var back := 0
	var open_air := 0
	var lost := 0
	var worst := 0.0
	var worst_at := ""
	var _cut := 0.0

	# As presentation.gd tells the shaders.
	func _on_cut(eye: Vector3, at: Vector3, depth: float) -> void:
		super(eye, at, depth)
		_cut = smoothstep(-0.3, -0.05, depth)

	func along(look: float, pitch: float, hz: int) -> void:
		rig.snap(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(look)), pitch)
		var step := 1.0 / hz
		var owed := 1.0
		var shown := Vector3.INF
		var next := 0.0
		for k in int((WAY[-1][0] + LEAD_S) * hz):
			var now := maxf(0.0, k * step - LEAD_S)
			var i := 0
			while i < WAY.size() - 2 and WAY[i + 1][0] <= now:
				i += 1
			var from: Array = WAY[i]
			var to: Array = WAY[i + 1]
			_ball.at = from[1].lerp(to[1], (now - from[0]) / (to[0] - from[0]))
			_ball.state.velocity = (to[1] - from[1]) / (to[0] - from[0])
			_ball.state.grounded = true
			owed += step * PHYSICS_HZ
			while owed >= 1.0:
				owed -= 1.0
				_tick_arm()
			rig._process(step)
			_cut = 0.0
			rig.frame_pod(_told, _on_cut, shown)
			shown = rig.cam.global_position - _ball.at
			if k * step >= LEAD_S and now >= next:
				next = now + 1.0 / LOOKS_HZ
				_look("%d degrees, %.1f up, %d Hz, %.1f s" % [look, pitch, hz, now])

	func _look(at: String) -> void:
		var eye: Vector3 = rig.cam.global_position
		var ground: float = floor_at.call(eye.x, eye.z)
		var inside := ground - eye.y > IN_ROCK_M
		var bank: float = eye.y - 1.0 if rig.stands_in_wall() else maxf(eye.y, ground + rig.CAM_FLOOR_CLEARANCE)
		var far := eye.distance_to(_ball.at)
		var shut := 0
		var all := 0
		for x: float in [-0.9, -0.6, -0.3, 0.0, 0.3, 0.6, 0.9]:
			for y: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var way: Vector3 = (rig.cam.global_basis * Vector3(x, y, -1.0)).normalized()
				all += 1
				var hit := rock.intersect_ray(eye - MIDDLE, way)
				if hit.is_empty():
					continue
				var home: Vector3 = hit["position"] + MIDDLE
				if inside and home.distance_to(eye) < far:
					shut += int(not _through_rock(home, Vector3(eye.x, bank, eye.z), rig.stone_behind()))
				elif ground <= eye.y:
					open_air += 1
					lost += int(_through_rock(home, Vector3(eye.x, bank, eye.z), rig.stone_behind()))
		if inside:
			back += 1
			if float(shut) / all > worst:
				worst = float(shut) / all
				worst_at = at

	# The same sum as through_rock() in the shader.
	func _through_rock(home: Vector3, eye: Vector3, stone: float) -> bool:
		if T.plant_active("--plant-wall-goes"):
			return true
		if T.plant_active("--plant-wall-stays") or _cut <= 0.0 or stone <= 0.0:
			return false
		var way := eye - home
		var far := way.length()
		way /= maxf(far, 0.01)
		return _over_heights(home + way * minf(2.5, far * 0.6)) < 0.0 and _over_heights(home + way * minf(8.0, far * 0.9)) < -rule["IN_ROCK_M"]

	# The shader has the heights every 2 m and draws straight lines between them.
	func _over_heights(at: Vector3) -> float:
		var x := floorf(at.x * 0.5) * 2.0
		var z := floorf(at.z * 0.5) * 2.0
		var share := (at.x - x) * 0.5
		var near := lerpf(floor_at.call(x, z), floor_at.call(x + 2.0, z), share)
		return at.y - lerpf(near, lerpf(floor_at.call(x, z + 2.0), floor_at.call(x + 2.0, z + 2.0), share), (at.z - z) * 0.5)


var t := T.new("camera_sinkhole_wall_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var drawn := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	var row: Dictionary = ParkDefs.DEFS.filter(func(def: Dictionary) -> bool: return def.map == "park_sinkhole")[0]
	var park := ParkTerrain.new()
	root.add_child(park)
	park.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	await physics_frame
	var heights := func(x: float, z: float) -> float: return Terrain.grid_height(park.heights, x, z, park.holes, park.under)
	var code := FileAccess.get_file_as_string(RULE)
	var deep := RegEx.create_from_string("IN_ROCK_M = ([0-9.]+)").search(code)
	var model: Node3D = load(MODEL).instantiate()
	var rock: TriangleMesh = (model.find_child("landmark_sinkhole_rock", true, false) as MeshInstance3D).mesh.generate_triangle_mesh()
	model.free()
	var back := 0
	var worst := 0.0
	var at := ""
	var open_air := 0
	var lost := 0
	for hz in RATES:
		for look in range(0, 360, 30):
			for pitch: float in [-0.3, 0.0]:
				var walk := Walk.new(world, heights)
				walk.rule = {"IN_ROCK_M": float(deep.get_string(1))}
				walk.rock = rock
				walk.along(look, pitch, hz)
				walk.rig.free()
				back += walk.back
				open_air += walk.open_air
				lost += walk.lost
				if walk.worst > worst:
					worst = walk.worst
					at = walk.worst_at
	t.check("the lens gets behind the wall on this way", back > 50, "%d pictures" % back)
	t.check("the wall before the lens is gone", worst <= MOST, "%.0f %% of the picture, %s" % [worst * 100.0, at])
	t.check("a wall seen across open air stays", lost == 0 and open_air > 1000, "%d of %d rays go through" % [lost, open_air])
	var deaf := PAINTS.filter(func(path: String) -> bool:
		var paint := FileAccess.get_file_as_string(path)
		return T.plant_active("--plant-bare-paint") or not paint.contains("through_rock(") or not paint.contains("!IN_SHADOW_PASS && (chase_cut"))
	t.check("the wall and the stone at it ask for the rock", deaf.is_empty(), ", ".join(PackedStringArray(deaf)))
	park.queue_free()
	ParkTerrain.draw_regions = drawn
	quit(t.verdict())
