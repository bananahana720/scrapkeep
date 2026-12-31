extends SceneTree

# A ball close along the Dam's sheer rock with the view away from it: there is no room behind the ball, so the lens stands
# in the rock, and the rock is not drawn from there. Two things gave that away. The land outside the park showed through
# the ground, and the stones that hang on the wall floated in the air without it.
# PLANT --plant-thin-air -> [the land outside the park is never seen through the ground]
# PLANT --plant-stones-stay -> [no stone hangs in the air without the wall that carries it]
# PLANT --plant-all-go -> [what stands on the ground before the wall stays]
# PLANT --plant-bare-paint -> [every stone and plant asks for the wall that carries it]
# PLANT --plant-one-limit -> [a lens about as deep as a wall begins does not make it a wall and a bank by turns]
# PLANT --plant-shadow-goes -> [a plant or stone that goes keeps its shadow]
const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const WITHIN := "res://assets/shaders/bank_within.gdshaderinc"
const CARRIES := "res://assets/shaders/wall_carries.gdshaderinc"
const ASKS := ["res://assets/park/rubble.gdshader", "res://assets/shaders/flora.gdshaderinc"]
const RATES := [60, 90, 120]
# The ball's way, how fast it goes, the way it looks, how far the view turns in a second, and how high it looks.
const RUNS := {"park_dam": [
	{"path": [Vector3(199.0, 7.5, 406.1), Vector3(199.0, 6.8, 410.9), Vector3(199.0, 4.9, 415.6), Vector3(199.0, 2.1, 420.4), Vector3(199.0, 1.3, 425.0),
		Vector3(199.0, 1.0, 432.4), Vector3(198.9, 0.9, 443.7)], "speed": 24.0, "look": Vector3.LEFT, "turn": 0.0, "up": [0.0, 15.0, 30.0]},
	{"path": [Vector3(81.0, 2.3, 420.0)], "speed": 0.0, "look": Vector3(0.96, 0.0, 0.27), "turn": 40.0, "up": [0.0, 15.0]},
]}
# Less than this share of the picture is a crack at the end of a line, and no longer than this is a blink.
const ABROAD := 0.02
const BLINK_S := 0.1
const NEAR_M := 45.0
# Between the two depths where a bank becomes a wall and a wall a bank.
const DEEP_M := 3.5
# What is no higher than this over level ground beside it stands on it.
const FOOT_M := 1.5
const BESIDE_M := 2.0
const LEVEL := 0.7


class Wall extends "res://tools/support/camera_walk.gd":
	const WIDE := 20
	const HIGH := 12
	const REACH := 900.0
	# A stone may lie half in its wall, so the look for that wall begins so far before it.
	const LEAN_M := 1.5
	const FOOT_M := 1.5
	const LEVEL_M := 0.4
	var within := {}
	var carries := {}
	var stones: Array = []
	var bare := false
	var stay := false
	var all_go := false
	var in_wall := 0
	var abroad := 0.0
	var dark_s := 0.0
	var dark_where := ""
	# How long one and the same stone hung in the air, all its pictures of the run together, so a flicker counts too. A
	# stone on a slope does for a picture or two, while the lens sees it along its ground.
	var floats_s := 0.0
	var float_at := ""
	var _floats := {}
	var _step := 0.0
	var hung := 0
	var stands := 0
	var lost := 0
	var where := ""
	# How deep the lens stood, and whether that was a wall.
	var deep := PackedFloat64Array()
	var walls: Array[bool] = []
	var _cut := 0.0
	var _abroad := 0.0
	var _dark := 0.0
	var _look := PhysicsRayQueryParameters3D.new()

	func along(path: Array, speed: float, look: Vector3, turn: float, pitch: float, hz: int) -> void:
		_look.collision_mask = 1
		_look.hit_back_faces = false
		_ball.at = path[0]
		_ball.state.velocity = ((path[1] as Vector3) - path[0]).normalized() * speed if path.size() > 1 else Vector3.ZERO
		_ball.state.grounded = true
		rig.snap(look, pitch)
		var step := 1.0 / hz
		var physics := 1.0
		var shown := Vector3.INF
		var part := 0
		for tick in int((WARM_S + (1.3 if speed == 0.0 else (path[0] as Vector3).distance_to(path[-1]) / speed)) * hz):
			var left := speed * step if tick * step > WARM_S else 0.0
			while part < path.size() - 1 and left > 0.0:
				var goal: Vector3 = path[part + 1]
				var far := _ball.at.distance_to(goal)
				_ball.at = _ball.at.move_toward(goal, left)
				left -= far
				part += int(left >= 0.0)
			rig.yaw -= turn * step
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			_cut = 0.0
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			shown = rig.cam.global_position - _ball.at
			if tick * step > WARM_S:
				_measure(step, "ball %s, %d Hz" % [_ball.at.snappedf(0.1), hz])

	# Two seconds along a bank, up and down it by a quarter of a metre twice a second.
	func weave(at: Vector3, look: Vector3, hz: int) -> void:
		_ball.at = at
		_ball.state.velocity = Vector3.BACK * 8.0
		_ball.state.grounded = true
		rig.snap(look, 0.0)
		var step := 1.0 / hz
		var physics := 1.0
		var shown := Vector3.INF
		for tick in int(2.5 * hz):
			var now := tick * step
			var spot := at + Vector3.BACK * 8.0 * (now - 1.25) + look * 0.25 * sin(TAU * 2.0 * now)
			_ball.at = _on_ground(spot, _ball.at.y)
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			shown = rig.cam.global_position - _ball.at
			if now > 0.5:
				deep.append(float(floor_at.call(rig.cam.global_position.x, rig.cam.global_position.z)) - rig.cam.global_position.y)
				walls.append(rig.stands_in_wall())

	func _on_cut(eye: Vector3, at: Vector3, depth: float) -> void:
		super(eye, at, depth)
		_cut = smoothstep(-0.3, -0.05, depth)

	func _measure(step: float, name: String) -> void:
		var eye := rig.cam.global_position
		if _over_heights(eye) >= 0.0 or _cut < 1.0:
			_abroad = 0.0
			_dark = 0.0
			return
		in_wall += 1
		var stone := 0.0 if bare else rig.stone_behind()
		var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
		var top := Vector3(eye.x, float(floor_at.call(eye.x, eye.z)) + rig.CAM_FLOOR_CLEARANCE, eye.z)
		var out := 0.0
		var sky := 0.0
		for j in HIGH:
			for i in WIDE:
				var way := (rig.cam.global_basis * Vector3(((i + 0.5) * 2.0 / WIDE - 1.0) * half * ASPECT, (1.0 - (j + 0.5) * 2.0 / HIGH) * half, -1.0)).normalized()
				if not _open(eye, eye + way * REACH):
					continue
				# Where the ball itself has ground before it, ground belongs in the picture. Where it has open air, the player
				# looks out past the wall, and that is what the lens in the rock is for.
				var dark := stone * _behind_bank(eye, top, way)
				if _open(_ball.at, _ball.at + way * REACH):
					sky += dark
				else:
					out += 1.0 - dark
		_abroad = _abroad + step if out > ABROAD * WIDE * HIGH else 0.0
		if _abroad > abroad:
			abroad = _abroad
			where = name
		_dark = _dark + step if sky > ABROAD * WIDE * HIGH else 0.0
		if _dark > dark_s:
			dark_s = _dark
			dark_where = name
		_step = step
		var was := floats_s
		for thing: Dictionary in stones:
			_judge_stone(thing, eye, half, stone > 0.0)
		if floats_s > was:
			float_at += ", " + name

	func _judge_stone(thing: Dictionary, eye: Vector3, half: float, holds: bool) -> void:
		var home: Vector3 = thing.at
		var local := rig.cam.global_basis.inverse() * (home - eye)
		if local.z > -0.5 or absf(local.y) > -local.z * half or absf(local.x) > -local.z * half * ASPECT or not _open(eye, home):
			return
		var gone := (holds and _carried(home, eye) or all_go) and not stay
		# From the stone its wall, or the ground under it, stands before the lens: the rock that would be seen from behind.
		var way := (eye - home).normalized()
		var shut := not _open(home - way * LEAN_M, home + way * LEAN_M * 2.0)
		if thing.stands and eye.y > home.y - FOOT_M:
			# At the foot of its wall a stone may go or stay, and a lens a little lower than it sees it along its ground.
			if not shut and eye.y > home.y - LEVEL_M:
				stands += 1
				lost += int(gone)
		elif shut:
			hung += 1
			if not gone:
				_floats[home] = _step + float(_floats.get(home, 0.0))
				if _floats[home] > floats_s:
					floats_s = _floats[home]
					float_at = "%s from %s" % [home.snappedf(0.1), eye.snappedf(0.1)]

	func _open(from: Vector3, to: Vector3) -> bool:
		_look.from = from
		_look.to = to
		return space.intersect_ray(_look).is_empty()

	# The same sum as bank_within() in the shader.
	func _behind_bank(eye: Vector3, top: Vector3, way: Vector3) -> float:
		var over := -INF
		for k in range(1, int(within["WITHIN_STEPS"]) + 1):
			over = maxf(over, _over_heights(eye + way * (within["WITHIN_M"] / within["WITHIN_STEPS"] * k)))
			if over >= 0.0:
				return 0.0
		if rig.stands_in_wall():
			top = _ball.at
		var clear := INF
		var far: float = within["TOP_FIRST_M"]
		for k in int(within["TOP_STEPS"]):
			if clear <= 0.0:
				break
			clear = minf(clear, _over_heights(top + way * far))
			far = far * within["TOP_GROWS"] + within["TOP_ADDS_M"]
		return smoothstep(0.0, within["WITHIN_EDGE_M"], -over) * (1.0 - smoothstep(0.0, within["TOP_EDGE_M"], clear))

	# The same sum as wall_carries() in the shader.
	func _carried(home: Vector3, eye: Vector3) -> bool:
		var over := -INF
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			over = maxf(over, _over_heights(home + side * carries["BESIDE_M"]))
		var way := eye - home
		var far := way.length()
		way /= maxf(far, 0.01)
		return (over > carries["STANDS_M"] or eye.y < home.y - carries["LOWER_M"]) and _over_heights(home + way * minf(2.5, far * 0.6)) < 0.0 \
				and _over_heights(home + way * minf(8.0, far * 0.9)) < -carries["IN_ROCK_M"]

	# The shader has the heights every 2 m and draws straight lines between them.
	func _over_heights(at: Vector3) -> float:
		var x := floorf(at.x * 0.5) * 2.0
		var z := floorf(at.z * 0.5) * 2.0
		var share := (at.x - x) * 0.5
		var near := lerpf(floor_at.call(x, z), floor_at.call(x + 2.0, z), share)
		return at.y - lerpf(near, lerpf(floor_at.call(x, z + 2.0), floor_at.call(x + 2.0, z + 2.0), share), (at.z - z) * 0.5)


var t := T.new("camera_dam_wall_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	ParkTerrain.draw_regions = false
	for row: Dictionary in ParkDefs.DEFS:
		if RUNS.has(row.map):
			await _park(row)
	var deaf := ASKS.filter(func(path: String) -> bool:
		return T.plant_active("--plant-bare-paint") or not FileAccess.get_file_as_string(path).contains("wall_carries("))
	t.check("every stone and plant asks for the wall that carries it", deaf.is_empty(), ", ".join(PackedStringArray(deaf)))
	var cast := ASKS.filter(func(path: String) -> bool:
		var code := FileAccess.get_file_as_string(path)
		var asked := code.substr(code.find("wall_carries(")).get_slice("\n", 0)
		return T.plant_active("--plant-shadow-goes") or asked.contains("VERTEX") or asked.contains("if") or not (code.contains("!shadow && (gone > 0.5") or code.contains("!IN_SHADOW_PASS && (v_gone > 0.5")))
	t.check("a plant or stone that goes keeps its shadow", cast.is_empty(), ", ".join(PackedStringArray(cast)))
	await _hovers()
	quit(t.verdict())


# A wall is looked past from the ball and a bank from its top, so a lens between the two would see stone come and go.
func _hovers() -> void:
	var most := 0
	var where := ""
	var crossed := 0
	for steep: float in [58.0, 60.0, 62.0]:
		var rock := Wall.valley(world, 30.0, steep, 2.0)
		await physics_frame
		await physics_frame
		for up in range(2):
			for hz: int in [60, 120]:
				var walk := Wall.new(world, rock.ground)
				walk.weave(Wall.beside(rock.ground, 30.0, up), Vector3.LEFT, hz)
				var over := walk.deep.duplicate()
				var changes := 0
				var through := 0
				for i in range(1, over.size()):
					changes += int((over[i] >= DEEP_M) != (over[i - 1] >= DEEP_M) if T.plant_active("--plant-one-limit") else walk.walls[i] != walk.walls[i - 1])
					through += int((over[i] >= DEEP_M) != (over[i - 1] >= DEEP_M))
				crossed = maxi(crossed, through)
				if changes > most:
					most = changes
					where = "%d degrees, %d m up, %d Hz, %.1f to %.1f m deep" % [steep, up, hz, Array(over).min(), Array(over).max()]
				walk.rig.free()
		rock.body.free()
	t.check("some lens here goes through that depth again and again", crossed > 4, "%d times in 2 s" % crossed)
	t.check("a lens about as deep as a wall begins does not make it a wall and a bank by turns", most <= 4, "%d times in 2 s, %s" % [most, where])


func _park(row: Dictionary) -> void:
	var ground := ParkTerrain.new()
	root.add_child(ground)
	ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
	var within := _numbers(WITHIN, ["WITHIN_M", "WITHIN_STEPS", "WITHIN_EDGE_M", "TOP_STEPS", "TOP_FIRST_M", "TOP_GROWS", "TOP_ADDS_M", "TOP_EDGE_M"])
	var carries := _numbers(CARRIES, ["STANDS_M", "BESIDE_M", "IN_ROCK_M", "LOWER_M"])
	var all := Rubble.read_stones("res://assets/park/%s/rubble.bin" % row.map)
	var sum := {"in_wall": 0, "hung": 0, "stands": 0, "lost": 0}
	var abroad := 0.0
	var floats := 0.0
	var float_at := ""
	var where := ""
	var dark := 0.0
	var dark_where := ""
	for run: Dictionary in RUNS[row.map]:
		var stones := _near(all, run.path)
		for up: float in run.up:
			for hz: int in RATES:
				var walk := Wall.new(world, height)
				walk.within = within
				walk.carries = carries
				walk.stones = stones
				walk.bare = T.plant_active("--plant-thin-air")
				walk.stay = T.plant_active("--plant-stones-stay")
				walk.all_go = T.plant_active("--plant-all-go")
				walk.along(run.path, run.speed, run.look, deg_to_rad(run.turn), deg_to_rad(up), hz)
				for what: String in sum:
					sum[what] += walk.get(what)
				if walk.floats_s > floats:
					floats = walk.floats_s
					float_at = "%d up, %s" % [up, walk.float_at]
				if walk.abroad > abroad:
					abroad = walk.abroad
					where = "%d up, %s" % [up, walk.where]
				if walk.dark_s > dark:
					dark = walk.dark_s
					dark_where = "%d up, %s" % [up, walk.dark_where]
				walk.rig.free()
	t.check("the lens stands in the rock here", sum.in_wall > 0, "%d pictures" % sum.in_wall)
	t.check("the land outside the park is never seen through the ground", abroad <= BLINK_S, "%.2f s, %s" % [abroad, where])
	t.check("no stone covers open sky or land past the wall", dark <= BLINK_S, "%.2f s, %s" % [dark, dark_where])
	t.check("no stone hangs in the air without the wall that carries it", sum.hung > 0 and floats <= BLINK_S, "%.3f s, %d sights of a stone, %s" % [floats, sum.hung, float_at])
	t.check("what stands on the ground before the wall stays", sum.stands > 0 and sum.lost == 0, "%d of %d sights of a stone" % [sum.lost, sum.stands])
	ground.free()


# The stones near the ball's way, and which of them stand on level ground.
func _near(all: Array[Dictionary], path: Array) -> Array:
	var out := []
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for stone: Dictionary in all:
		var at := Vector3(stone.x, stone.y, stone.z)
		if not path.any(func(spot: Vector3) -> bool: return spot.distance_to(at) < NEAR_M):
			continue
		# A stone at the foot of its wall leans on it and stands on the ground beside it.
		var stands := false
		for side: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			ray.from = at + side * BESIDE_M + Vector3.UP * 0.3
			ray.to = at + side * BESIDE_M + Vector3.DOWN * FOOT_M
			var foot := world.get_world_3d().direct_space_state.intersect_ray(ray)
			stands = stands or not foot.is_empty() and (foot.normal as Vector3).y > LEVEL
		out.append({"at": at, "stands": stands})
	return out


func _numbers(path: String, names: Array) -> Dictionary:
	var code := FileAccess.get_file_as_string(path)
	var out := {}
	for called: String in names:
		var at := code.find(called + " = ")
		out[called] = float(code.substr(at + called.length() + 3).get_slice(";", 0)) if at >= 0 else 0.0
	return out
