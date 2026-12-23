extends SceneTree

# Headless contract test for the Loom warp curtain (`res://src/world/warp_curtain.gd`).
# Verifies:
#   1. Exact-digit ball position and velocity parity with vs without the curtain at 10, 20 and 30 m/s
#      across 60, 90 and 120 Hz physics rates.
#   2. Opening width is at least 8 m, cords carry zero collision, and both posts carry solid colliders.
#   3. After either post breaks (-1 or +1), within 1 s the broken post and crossbar lie flat outside
#      x = -6..6 with no solid or drawn piece left across that side of the road and the post body gone.
#
# PLANT --plant-cord-collider -> [cords have no collision and posts have one]
# PLANT --plant-bar-in-road -> [broken post and bar stay outside x -6 to 6]

const T := preload("res://tests/support/t.gd")
const WarpCurtain := preload("res://src/world/warp_curtain.gd")

const BALL_R := 1.05
const RATES := [60, 90, 120]
const SPEEDS := [10.0, 20.0, 30.0]
const ROAD_HALF_W := 6.0
const MIN_OPENING_M := 8.0
const MAX_FALLEN_Y := 0.65

var t := T.new("warp_curtain_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return

	var prev_hz := Engine.physics_ticks_per_second
	var plant_cord := T.plant_active("--plant-cord-collider")
	var plant_bar := T.plant_active("--plant-bar-in-road")

	var stage := Node3D.new()
	stage.name = "Stage"
	root.add_child(stage)

	var deck := StaticBody3D.new()
	deck.collision_layer = 1
	deck.collision_mask = 0
	var dshape := CollisionShape3D.new()
	var dbox := BoxShape3D.new()
	dbox.size = Vector3(40.0, 2.0, 120.0)
	dshape.shape = dbox
	deck.position = Vector3(0.0, -1.0, 0.0)
	deck.add_child(dshape)
	stage.add_child(deck)

	var curtain := WarpCurtain.new()
	curtain.name = "WarpCurtain"
	stage.add_child(curtain)
	curtain.setup(Vector3.ZERO, 0.0, true)

	if plant_cord:
		_plant_cord_collider(curtain)

	await physics_frame

	# 2. Opening width >= 8 m, cords carry no collision, both posts carry solid colliders.
	t.check(
		"opening between posts is at least 8 m wide",
		curtain.clear_opening_m() >= MIN_OPENING_M,
		"clear_opening_m=%.2f" % curtain.clear_opening_m()
	)
	_check_cords_and_posts(curtain)

	# 1. Identical ball path and speed with vs without the curtain at 10/20/30 m/s, 60/90/120 Hz.
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		# Wait for Main::iteration() to pick up the new fixed physics step before spawning any ball.
		var want_dt := 1.0 / float(hz)
		for _w in 12:
			await process_frame
			await physics_frame
			if _w >= 1 and absf(root.get_physics_process_delta_time() - want_dt) < 0.0001:
				break
		for spd: float in SPEEDS:
			var a := await _roll_trial(stage, hz, spd, false, curtain)
			var b := await _roll_trial(stage, hz, spd, true, curtain)
			var dp: Vector3 = (b["pos"] as Vector3) - (a["pos"] as Vector3)
			var dv: Vector3 = (b["vel"] as Vector3) - (a["vel"] as Vector3)
			var detail := "%d Hz %.0f m/s dp=%s dv=%s" % [hz, spd, str(dp), str(dv)]
			if dp != Vector3.ZERO or dv != Vector3.ZERO:
				detail += " a_vel=%s b_vel=%s a_pos=%s b_pos=%s a_dt=%.5f b_dt=%.5f a_f=%d b_f=%d" % [
					str(a["vel"]), str(b["vel"]), str(a["pos"]), str(b["pos"]),
					float(a["max_dt"]), float(b["max_dt"]), int(a["frames"]), int(b["frames"])
				]
			t.check(
				"ball path and speed match with and without curtain",
				dp == Vector3.ZERO and dv == Vector3.ZERO,
				detail
			)

	# 3. After either post breaks, within 1 s nothing solid or drawn remains in the cleared road
	#    (broken post + crossbar outside x = -6..6, flat, and the broken post body is gone).
	Engine.physics_ticks_per_second = 60
	var break_ticks := Engine.physics_ticks_per_second
	var break_dt := 1.0 / float(break_ticks)
	for side: int in [-1, 1]:
		curtain.reset()
		await physics_frame
		curtain.break_post(side, Vector3.BACK)
		for _i in break_ticks:
			curtain.step(break_dt, Vector3(0.0, BALL_R, 20.0), Vector3.ZERO, Vector3(0.0, 4.0, -10.0))
		if plant_bar:
			var bar := curtain.get_node("Crossbar") as Node3D
			bar.position = Vector3(0.0, 0.17, 4.0)
			bar.rotation = Vector3.ZERO
		await physics_frame
		_check_broken_clear(curtain, side)

	# Breaking the second post clears both post bodies and the entire x = -6..6 corridor.
	curtain.break_post(-1, Vector3.BACK)
	for _i in break_ticks:
		curtain.step(break_dt, Vector3(0.0, BALL_R, 20.0), Vector3.ZERO, Vector3(0.0, 4.0, -10.0))
	await physics_frame
	var space := root.world_3d.direct_space_state
	var all_clear := true
	var hit_at := ""
	for x: float in [-5.9, -4.65, -3.0, 0.0, 3.0, 4.65, 5.9]:
		for y: float in [0.5, 2.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, -12.0), Vector3(x, y, 12.0))
			if not space.intersect_ray(q).is_empty():
				all_clear = false
				hit_at = "(%.2f, %.2f)" % [x, y]
				break
		if not all_clear:
			break
	t.check(
		"both posts broken leaves zero bodies across x -6 to 6",
		curtain.post_collider_count() == 0 and all_clear,
		"post_cols=%d hit=%s" % [curtain.post_collider_count(), hit_at]
	)
	var high := 0.0
	for post_name: String in ["PostL", "PostR"]:
		var post := curtain.get_node(post_name) as Node3D
		for view: MeshInstance3D in post.find_children("*", "MeshInstance3D", true, false):
			high = maxf(high, (view.global_transform * view.mesh.get_aabb()).end.y)
	t.check("a second broken post lies down like the first", high <= MAX_FALLEN_Y, "%.2f m high" % high)

	stage.queue_free()
	await physics_frame
	Engine.physics_ticks_per_second = prev_hz
	quit(t.verdict())


func _plant_cord_collider(curtain: Node3D) -> void:
	var threads := curtain.get_node("WarpThreads") as Node3D
	var body := StaticBody3D.new()
	body.name = "PlantedCordCol"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 5.0, 0.25)
	cs.shape = box
	body.position = Vector3(0.0, -3.0, 0.0)
	body.add_child(cs)
	threads.add_child(body)


func _check_cords_and_posts(curtain: Node3D) -> void:
	var space := root.world_3d.direct_space_state
	var threads := curtain.get_node("WarpThreads") as Node3D
	var cord_bodies := threads.find_children("*", "CollisionObject3D", true, false)
	var opening_clear := true
	var cord_hit := ""
	for x: float in [-3.8, -1.9, 0.0, 1.9, 3.8]:
		for y: float in [1.0, 2.5, 4.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, -5.0), Vector3(x, y, 5.0))
			if not space.intersect_ray(q).is_empty():
				opening_clear = false
				cord_hit = "(%.2f, %.2f)" % [x, y]
				break
		if not opening_clear:
			break
	var posts_solid := true
	for sx: float in [-4.65, 4.65]:
		var qp := PhysicsRayQueryParameters3D.create(Vector3(sx, 2.0, -5.0), Vector3(sx, 2.0, 5.0))
		var hit := space.intersect_ray(qp)
		if hit.is_empty() or not bool((hit["collider"] as Node).get_meta("warp_curtain_post", false)):
			posts_solid = false
	var ok: bool = not curtain.has_thread_collider() and cord_bodies.is_empty() and opening_clear and posts_solid and curtain.post_collider_count() == 2
	t.check(
		"cords have no collision and posts have one",
		ok,
		"thread_col=%s cord_bodies=%d opening_clear=%s hit=%s posts_solid=%s post_cols=%d" % [
			str(curtain.has_thread_collider()), cord_bodies.size(), str(opening_clear), cord_hit, str(posts_solid), curtain.post_collider_count()
		]
	)


func _check_broken_clear(curtain: Node3D, side: int) -> void:
	var fb: Dictionary = curtain.fallen_bounds_local()
	var outside := (float(fb["post_max_x"]) <= -ROAD_HALF_W and float(fb["bar_max_x"]) <= -ROAD_HALF_W) \
		if side < 0 else (float(fb["post_min_x"]) >= ROAD_HALF_W and float(fb["bar_min_x"]) >= ROAD_HALF_W)
	var flat := float(fb["post_max_y"]) <= MAX_FALLEN_Y and float(fb["bar_max_y"]) <= MAX_FALLEN_Y
	var space := root.world_3d.direct_space_state
	var xs: Array[float] = []
	if side < 0:
		xs = [-5.9, -4.65, -3.0, -1.5, 0.0, 1.5, 3.0, 4.0]
	else:
		xs = [-4.0, -3.0, -1.5, 0.0, 1.5, 3.0, 4.65, 5.9]
	var road_clear := true
	var hit_at := ""
	for x: float in xs:
		for y: float in [0.5, 2.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, -12.0), Vector3(x, y, 12.0))
			if not space.intersect_ray(q).is_empty():
				road_clear = false
				hit_at = "(%.2f, %.2f)" % [x, y]
				break
		if not road_clear:
			break
	var post_gone: bool = curtain.post_collider_count() == 1
	var ok: bool = outside and flat and road_clear and post_gone
	t.check(
		"broken post and bar stay outside x -6 to 6",
		ok,
		"side=%d outside=%s flat=%s road_clear=%s hit=%s post_cols=%d bounds=%s" % [
			side, str(outside), str(flat), str(road_clear), hit_at, curtain.post_collider_count(), str(fb)
		]
	)


func _roll_trial(stage: Node3D, hz: int, spd: float, with_curtain: bool, curtain: Node3D) -> Dictionary:
	curtain.visible = with_curtain
	curtain.call("reset")
	curtain.process_mode = Node.PROCESS_MODE_INHERIT if with_curtain else Node.PROCESS_MODE_DISABLED
	var ball := RigidBody3D.new()
	ball.mass = 1.0
	ball.linear_damp = 0.0
	ball.angular_damp = 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.0
	ball.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = BALL_R
	cs.shape = sph
	ball.add_child(cs)
	ball.position = Vector3(0.0, BALL_R, -12.0)
	stage.add_child(ball)
	await physics_frame
	ball.linear_velocity = Vector3(0.0, 0.0, spd)
	var dt := 1.0 / float(hz)
	var steps := int(ceil(28.0 / spd * float(hz)))
	var f0 := Engine.get_physics_frames()
	var max_dt := 0.0
	for _i in steps:
		if with_curtain:
			curtain.call("step", dt, ball.global_position, ball.linear_velocity, ball.global_position + Vector3(0.0, 3.6, -11.0))
		await physics_frame
		max_dt = maxf(max_dt, root.get_physics_process_delta_time())
	var res := {"pos": ball.global_position, "vel": ball.linear_velocity, "max_dt": max_dt, "frames": Engine.get_physics_frames() - f0}
	ball.queue_free()
	await physics_frame
	return res
