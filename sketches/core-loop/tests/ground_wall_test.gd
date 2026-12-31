extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=90 timeout=1200s

# The rock walls of a park are part of its ground. A ball that rolls or jumps into one comes back as it does off usual
# ground, slow and fast, in all six parks.
# PLANT --plant-dead-walls -> [90 Hz, park_dam, a wall at 30 m/s]: the ground never gives its bounce back

const GroundTouch := preload("res://src/movement/ground_touch.gd")
const STAGES := {1: "park_dam", 2: "park_flume", 3: "park_pit", 4: "park_sinkhole", 5: "park_islands", 6: "park_crown"}
const WALLS := 2
const CANDIDATES := 80
# The ball starts from each of these distances, as at one alone it can happen to stick to any ground.
const STARTS: Array[float] = [0.0, 0.13, 0.31]
const RUN_M := 9.0
const ON_THE_WAY_S := 0.3
const INSIDE_M := 40.0
# How far the way back may differ, in m/s.
const NEAR_MPS := 0.4

var _stages := STAGES.keys()


func _suite() -> String:
	return "ground_wall_test"


func _all() -> void:
	# All six parks at three rates take too long for one run: --hz= asks for another one.
	if not Array(OS.get_cmdline_user_args()).any(func(w: String) -> bool: return w.begins_with("--hz=")):
		rates = [90]
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--stages="):
			_stages = Array(word.trim_prefix("--stages=").split(",")).map(func(s: String) -> int: return int(s))
	for stage: int in _stages:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 60:
			await physics_frame
		# Below the last park's decks the net would carry the ball off before it reaches the rock.
		_game.world.catch_net = null
		Engine.physics_ticks_per_second = rates[0]
		var walls := await _good_walls(stage)
		_t.check("%s has walls to roll into" % STAGES[stage], walls.size() == WALLS, str(walls))
		for hz in rates:
			Engine.physics_ticks_per_second = hz
			for wall: Array in walls:
				for speed: float in [8.0, 14.0, 30.0]:
					for jumps: bool in [false, true]:
						await _against(wall, speed, jumps, "%d Hz, %s, %s at %.0f m/s" % [hz, STAGES[stage], "a jump into a wall" if jumps else "a wall", speed])


func _ground_bodies() -> Array:
	return root.find_children("*", "StaticBody3D", true, false).filter(func(b) -> bool: return b.physics_material_override == GroundTouch.material())


# Off the same wall with ground of the usual kind.
func _usual(wall: Array, speed: float, jumps: bool) -> float:
	var grounds := _ground_bodies()
	for body in grounds:
		body.physics_material_override = null
	var back := await _back(wall, speed, jumps)
	# A park may take a piece of its ground away during the ride.
	for body in grounds.filter(func(b) -> bool: return is_instance_valid(b)):
		body.physics_material_override = GroundTouch.material()
	return back


func _against(wall: Array, speed: float, jumps: bool, label: String) -> void:
	var usual := await _usual(wall, speed, jumps)
	var ours := await _back(wall, speed, jumps)
	_t.check(label, absf(ours - usual) <= NEAR_MPS, "back at %.1f m/s, usual %.1f" % [ours, usual])


# The most speed with which the ball leaves the wall in the tenth of a second after it met it.
func _back(wall: Array, speed: float, jumps: bool) -> float:
	var most := 0.0
	# A slow ball starts closer, so that each is on its way for the same time.
	var near := maxf(0.0, RUN_M - Tuning.RADIUS - speed * ON_THE_WAY_S)
	for start in STARTS:
		most = maxf(most, await _back_from(wall[0] + wall[1] * (near - start), wall[1], speed, jumps))
	return most


func _back_from(from: Vector3, way: Vector3, speed: float, jumps: bool) -> float:
	_game.player.reset_to(from, way * speed + (Vector3.UP * 5.0 if jumps else Vector3.ZERO))
	var most := 0.0
	var met := -1
	for i in 3 * Engine.physics_ticks_per_second:
		for enemy in get_nodes_in_group("enemy"):
			enemy.free()
		await physics_frame
		if T.plant_active("--plant-dead-walls"):
			GroundTouch.material().bounce = GroundTouch.ABSORBS
		var v: float = _game.player.state.velocity.dot(way)
		if met < 0 and v < speed * 0.4:
			met = i
		if met >= 0:
			most = maxf(most, -v)
			@warning_ignore("integer_division")
			if i > met + Engine.physics_ticks_per_second / 10:
				break
	return most


# The first walls off which a ball comes back by its bounce alone: other places in a park push it as well.
func _good_walls(stage: int) -> Array:
	var good := []
	for wall: Array in _walls(stage):
		var back := await _usual(wall, 26.0, false)
		if back > 26.0 * 0.07 and back < 26.0 * 0.3 and await _usual(wall, 30.0, true) < 30.0 * 0.4 and good.all(func(w: Array) -> bool: return w[0].distance_to(wall[0]) > 20.0):
			good.append(wall)
			if good.size() == WALLS:
				break
	return good


# Level ways that end square on a steep face of the ground itself: [start, direction].
func _walls(stage: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = stage
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	# Outside the play area the game puts the ball back into the park.
	var inside: Rect2 = _game.ctx.terrain.map().play_rect.grow(-INSIDE_M)
	var found := []
	for attempt in 150000:
		var x := rng.randf_range(inside.position.x, inside.end.x)
		var z := rng.randf_range(inside.position.y, inside.end.y)
		var from := _floor(space, x, z)
		if from == Vector3.INF:
			continue
		var way := Vector3.FORWARD.rotated(Vector3.UP, rng.randf_range(0.0, TAU))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 30.0, 1))
		if hit.is_empty() or not String(hit.collider.name).begins_with("Tile") or absf(hit.normal.y) > 0.3:
			continue
		way = -(hit.normal as Vector3).slide(Vector3.UP).normalized()
		var start: Vector3 = hit.position - way * RUN_M
		var level := true
		for k in 9:
			var p := _floor(space, start.x + way.x * k * 0.9, start.z + way.z * k * 0.9)
			if p == Vector3.INF or absf(p.y - hit.position.y) > 1.2:
				level = false
				break
		# The face stands as high as a jump reaches, and as wide as the ball.
		for off: Vector3 in [Vector3.UP * 2.5, way.cross(Vector3.UP), -way.cross(Vector3.UP)]:
			var at := space.intersect_ray(PhysicsRayQueryParameters3D.create(start + off, start + off + way * 12.0, 1))
			level = level and not at.is_empty() and absf(at.normal.y) < 0.4 and at.normal.dot(way) < -0.8 and absf(at.position.distance_to(start + off) - RUN_M) < 1.6
		if level:
			if not inside.has_point(Vector2(start.x, start.z)) or not inside.has_point(Vector2(hit.position.x, hit.position.z)):
				continue
			found.append([_floor(space, start.x, start.z), way])
			if found.size() == CANDIDATES:
				break
	return found


# A ball's height over the ground there.
func _floor(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -250.0, z), 1))
	if hit.is_empty() or not String(hit.collider.name).begins_with("Tile") or hit.normal.y < 0.93:
		return Vector3.INF
	return hit.position + Vector3.UP * (Tuning.RADIUS + 0.02)
