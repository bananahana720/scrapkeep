extends SceneTree

# Grey test for the Loom warp curtain at (0, 36), yaw 0 on park_islands (stage 5).
# Headless mode verifies: opening >= 8.0 m, zero thread collider, 2 solid post colliders,
# exact-digit ball position/velocity parity with vs without the curtain at 10/20/30 m/s,
# post break dropping bar + threads, and step() CPU cost <= 0.3 ms.
# Drawn mode (env CURTAIN_OUT=<dir>) also saves stills from the ball's rear camera.

const WarpCurtain := preload("res://src/presentation/warp_curtain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

const SPOT_XZ := Vector2(0.0, 36.0)
const BALL_R := 1.05
const SPEEDS := [10.0, 20.0, 30.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := OS.get_environment("CURTAIN_OUT")
	var draw := not out_dir.is_empty() and DisplayServer.get_name() != "headless"
	var map := ParkMap.load_map("park_islands")
	var ground_y := 72.0
	if map.ok:
		var pt := ParkTerrain.new()
		pt.setup(map)
		ground_y = float(pt.height_at(SPOT_XZ.x, SPOT_XZ.y))
	var origin := Vector3(SPOT_XZ.x, ground_y, SPOT_XZ.y)
	print("CURTAIN origin=%s (park_islands ok=%s)" % [str(origin), str(map.ok)])

	var stage := Node3D.new()
	stage.name = "Stage"
	root.add_child(stage)

	# Flat ground slab matching deck height at (0, 36) for exact-digit rolling parity check.
	var deck_body := StaticBody3D.new()
	deck_body.collision_layer = 1
	var deck_shape := CollisionShape3D.new()
	var dbox := BoxShape3D.new()
	dbox.size = Vector3(40.0, 2.0, 180.0)
	deck_shape.shape = dbox
	deck_body.position = Vector3(0.0, ground_y - 1.0, 36.0)
	deck_body.add_child(deck_shape)
	stage.add_child(deck_body)

	var ok := true
	var curtain := WarpCurtain.new()
	curtain.name = "WarpCurtain"
	stage.add_child(curtain)
	curtain.setup(origin, 0.0, true)

	print("CURTAIN clear_opening_m=%.2f strand_count=%d thread_col=%s post_cols=%d" % [
		curtain.clear_opening_m(), curtain.strand_count(), str(curtain.has_thread_collider()), curtain.post_collider_count()
	])
	if curtain.clear_opening_m() < 8.0 or curtain.has_thread_collider() or curtain.post_collider_count() != 2:
		ok = false
		print("CURTAIN FAIL structural invariants")

	# 1. Exact-digit ball velocity & position parity with vs without the curtain at 10/20/30 m/s.
	for spd: float in SPEEDS:
		var a := await _roll_trial(stage, origin, spd, false, null)
		var b := await _roll_trial(stage, origin, spd, true, curtain)
		var dp: Vector3 = (b["pos"] as Vector3) - (a["pos"] as Vector3)
		var dv: Vector3 = (b["vel"] as Vector3) - (a["vel"] as Vector3)
		var exact := dp == Vector3.ZERO and dv == Vector3.ZERO
		print("CURTAIN parity %.0fm/s exact=%s dp=%s dv=%s vel_no=%s vel_with=%s" % [
			spd, str(exact), str(dp), str(dv), str(a["vel"]), str(b["vel"])
		])
		if not exact:
			ok = false

	# 2. CPU cost of step() across 300 frames crossing through the curtain.
	curtain.reset()
	var sum_us := 0
	var max_us := 0
	for i in 300:
		var t := float(i) / 60.0
		var bp := origin + Vector3(0.0, BALL_R, -12.0 + t * 20.0)
		var bv := Vector3(0.0, 0.0, 20.0)
		var cp := bp + Vector3(0.0, 3.6, -11.0)
		curtain.step(1.0 / 60.0, bp, bv, cp)
		var u := curtain.last_step_usec()
		sum_us += u
		max_us = maxi(max_us, u)
	var avg_ms := float(sum_us) / 300.0 / 1000.0
	var max_ms := float(max_us) / 1000.0
	print("CURTAIN cost_ms avg=%.4f max=%.4f budget=0.3000" % [avg_ms, max_ms])
	if avg_ms > 0.3 or max_ms > 0.3:
		ok = false
		print("CURTAIN FAIL cost exceeded 0.3 ms")

	# 3. Post collider hit & break behavior.
	curtain.reset()
	var space := root.world_3d.direct_space_state
	var q_mid := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, 2.0, -5.0), origin + Vector3(0.0, 2.0, 5.0))
	var hit_mid := space.intersect_ray(q_mid)
	var q_post := PhysicsRayQueryParameters3D.create(origin + Vector3(-4.65, 2.0, -5.0), origin + Vector3(-4.65, 2.0, 5.0))
	var hit_post := space.intersect_ray(q_post)
	var mid_clear := hit_mid.is_empty()
	var post_solid := not hit_post.is_empty() and bool((hit_post["collider"] as Node).get_meta("warp_curtain_post", false))
	curtain.break_post(-1, Vector3.BACK)
	for i in 45:
		curtain.step(1.0 / 60.0, origin + Vector3(0.0, 1.0, 20.0), Vector3.ZERO, origin + Vector3(0.0, 4.0, -10.0))
	await physics_frame
	var hit_after := space.intersect_ray(q_post)
	var broke_ok := not curtain.is_standing() and curtain.post_collider_count() == 1 and hit_after.is_empty()
	print("CURTAIN rays mid_clear=%s post_solid=%s broke_ok=%s post_cols_after=%d" % [
		str(mid_clear), str(post_solid), str(broke_ok), curtain.post_collider_count()
	])
	if not (mid_clear and post_solid and broke_ok):
		ok = false

	if draw:
		await _capture_stills(stage, origin, curtain, out_dir)

	print("warp_curtain_grey_check: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _roll_trial(stage: Node3D, origin: Vector3, spd: float, with_curtain: bool, curtain: Node3D) -> Dictionary:
	if curtain != null:
		curtain.visible = with_curtain
		curtain.reset()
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
	ball.position = origin + Vector3(0.0, BALL_R, -12.0)
	stage.add_child(ball)
	await physics_frame
	ball.linear_velocity = Vector3(0.0, 0.0, spd)
	var steps := int(ceil(28.0 / spd * 60.0))
	for i in steps:
		if with_curtain and curtain != null:
			curtain.step(1.0 / 60.0, ball.global_position, ball.linear_velocity, ball.global_position + Vector3(0.0, 3.6, -11.0))
		await physics_frame
	var res := {"pos": ball.global_position, "vel": ball.linear_velocity}
	ball.queue_free()
	await physics_frame
	return res


func _capture_stills(stage: Node3D, origin: Vector3, curtain: Node3D, out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.76, 0.72, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.80, 0.72)
	env.environment.ambient_light_energy = 0.7
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	sun.light_energy = 1.6
	stage.add_child(sun)

	var deck_vis := MeshInstance3D.new()
	var dbox := BoxMesh.new()
	dbox.size = Vector3(40.0, 0.2, 180.0)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.46, 0.44, 0.40)
	dmat.roughness = 0.92
	deck_vis.mesh = dbox
	deck_vis.material_override = dmat
	deck_vis.position = origin + Vector3(0.0, -0.1, 0.0)
	stage.add_child(deck_vis)

	var road := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(6.5, 0.04, 160.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.56, 0.47, 0.34)
	road.mesh = rbox
	road.material_override = rmat
	road.position = origin + Vector3(0.0, 0.02, 0.0)
	stage.add_child(road)

	var enemy := MeshInstance3D.new()
	var ecyl := CylinderMesh.new()
	ecyl.top_radius = 1.1
	ecyl.bottom_radius = 1.4
	ecyl.height = 2.8
	var emat := StandardMaterial3D.new()
	emat.albedo_color = Color(0.24, 0.28, 0.34)
	enemy.mesh = ecyl
	enemy.material_override = emat
	enemy.position = origin + Vector3(0.0, 1.4, 22.0)
	stage.add_child(enemy)

	var ball_vis := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = BALL_R
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.22, 0.24, 0.26)
	ball_vis.mesh = bsph
	ball_vis.material_override = bmat
	stage.add_child(ball_vis)

	var cam := Camera3D.new()
	cam.fov = 68.0
	stage.add_child(cam)
	cam.make_current()

	var shots := [
		["curtain_60m.jpg", Vector3(0.0, BALL_R, -49.0), Vector3(0.0, 4.6, -60.0), Vector3(0.0, 2.2, 0.0), 0],
		["curtain_25m.jpg", Vector3(0.0, BALL_R, -14.0), Vector3(0.0, 4.6, -25.0), Vector3(0.0, 2.2, 0.0), 0],
		["curtain_pass_10.jpg", Vector3(0.0, BALL_R, 0.2), Vector3(0.0, 4.4, -10.8), Vector3(0.0, 2.0, 4.0), 10],
		["curtain_pass_20.jpg", Vector3(0.0, BALL_R, 0.2), Vector3(0.0, 4.4, -10.8), Vector3(0.0, 2.0, 4.0), 20],
		["curtain_pass_30.jpg", Vector3(0.0, BALL_R, 0.2), Vector3(0.0, 4.4, -10.8), Vector3(0.0, 2.0, 4.0), 30],
		["curtain_swing_05s.jpg", Vector3(0.0, BALL_R, 10.0), Vector3(0.0, 4.4, -1.0), Vector3(0.0, 2.0, 12.0), -20],
		["curtain_settled_10s.jpg", Vector3(0.0, BALL_R, 20.0), Vector3(0.0, 4.4, 9.0), Vector3(0.0, 2.0, 22.0), -30],
	]
	for sh: Array in shots:
		curtain.reset()
		var bp: Vector3 = origin + (sh[1] as Vector3)
		var cp: Vector3 = origin + (sh[2] as Vector3)
		var tgt: Vector3 = origin + (sh[3] as Vector3)
		var mode := int(sh[4])
		ball_vis.position = bp
		cam.position = cp
		cam.look_at(tgt, Vector3.UP)
		if mode > 0:
			for k in 12:
				var frac := float(k) / 11.0
				var p_step := origin + Vector3(0.0, BALL_R, lerpf(-3.0, 0.2, frac))
				curtain.step(0.016, p_step, Vector3(0.0, 0.0, float(mode)), cp)
		elif mode < 0:
			var wait_s := 0.5 if mode == -20 else 1.0
			curtain.step(0.016, origin + Vector3(0.0, BALL_R, -0.5), Vector3(0.0, 0.0, 20.0), cp)
			curtain.step(0.016, origin + Vector3(0.0, BALL_R, 0.5), Vector3(0.0, 0.0, 20.0), cp)
			var n := int(round(wait_s * 60.0))
			for k in n:
				curtain.step(1.0 / 60.0, bp, Vector3(0.0, 0.0, 20.0), cp)
		else:
			curtain.step(0.016, bp, Vector3(0.0, 0.0, 20.0), cp)
		for f in 4:
			await process_frame
		root.get_texture().get_image().save_jpg(out_dir.path_join(String(sh[0])), 0.9)

	curtain.reset()
	curtain.break_post(-1, Vector3.BACK)
	cam.position = origin + Vector3(-2.0, 5.2, -13.0)
	cam.look_at(origin + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	ball_vis.position = origin + Vector3(-4.65, BALL_R, 2.5)
	for k in 45:
		curtain.step(1.0 / 60.0, ball_vis.position, Vector3(0.0, 0.0, 18.0), cam.position)
	for f in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(out_dir.path_join("curtain_broken.jpg"), 0.9)
