extends SceneTree

# Verification & capture script for the Loom warp curtain at (0, 36), yaw 0 on park_islands (stage 5).
# Headless mode verifies:
#   - 8.8 m clear opening, 40 pale thin round strands, zero thread collider, 2 solid post colliders
#   - Exact-digit ball position/velocity parity with vs without the curtain at 10/20/30 m/s
#   - Soft brush sound (`res://assets/audio/baked_sfx/near_whoosh.wav`) louder with speed
#   - After break_post(-1) and break_post(+1) within 1.0 s: post & crossbar both lie flat outside x=-6..6
#   - CPU step() cost: reports avg, p99, max against unchanged 0.3000 ms budget
# Drawn mode (env CURTAIN_OUT=<dir>) mounts the curtain in the real stage 5 park and saves 9 views.

const WarpCurtain := preload("res://src/presentation/warp_curtain.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")

const SPOT_XZ := Vector2(0.0, 36.0)
const BALL_R := 1.05
const SPEEDS := [10.0, 20.0, 30.0]
const COST_BUDGET_MS := 0.3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := OS.get_environment("CURTAIN_OUT")
	var draw := not out_dir.is_empty() and DisplayServer.get_name() != "headless"
	var ok := true

	var world: Dictionary = ParkProps.world_for("park_islands")
	var map = world["map"]
	var ground: Callable = world["ground"]
	var origin: Vector3 = ground.call(SPOT_XZ.x, SPOT_XZ.y, 0.0)
	var ground_y: float = origin.y
	print("CURTAIN origin=%s (park_islands ok=%s)" % [str(origin), str(map.ok)])

	var stage := Node3D.new()
	stage.name = "Stage"
	root.add_child(stage)

	var deck_body := StaticBody3D.new()
	deck_body.collision_layer = 1
	var deck_shape := CollisionShape3D.new()
	var dbox := BoxShape3D.new()
	dbox.size = Vector3(40.0, 2.0, 180.0)
	deck_shape.shape = dbox
	deck_body.position = Vector3(0.0, ground_y - 1.0, 36.0)
	deck_body.add_child(deck_shape)
	stage.add_child(deck_body)

	var curtain := WarpCurtain.new()
	curtain.name = "WarpCurtain"
	stage.add_child(curtain)
	curtain.setup(origin, 0.0, true)

	print("CURTAIN clear_opening_m=%.2f strand_count=%d thread_col=%s post_cols=%d sound=%s" % [
		curtain.clear_opening_m(), curtain.strand_count(), str(curtain.has_thread_collider()),
		curtain.post_collider_count(), curtain.brush_sound_path()
	])
	if curtain.clear_opening_m() < 8.0 or curtain.strand_count() < 36 or curtain.has_thread_collider() or curtain.post_collider_count() != 2:
		ok = false
		print("CURTAIN FAIL structural invariants")

	# 1. Exact-digit ball velocity & position parity + speed-scaled rope brush SFX.
	var brush_dbs: Array[float] = []
	for spd: float in SPEEDS:
		var a := await _roll_trial(stage, origin, spd, false, null)
		var b := await _roll_trial(stage, origin, spd, true, curtain)
		var dp: Vector3 = (b["pos"] as Vector3) - (a["pos"] as Vector3)
		var dv: Vector3 = (b["vel"] as Vector3) - (a["vel"] as Vector3)
		var exact := dp == Vector3.ZERO and dv == Vector3.ZERO
		brush_dbs.append(float(b["brush_db"]))
		print("CURTAIN parity %.0fm/s exact=%s dp=%s dv=%s vel_no=%s vel_with=%s brush_n=%d brush_db=%.2f" % [
			spd, str(exact), str(dp), str(dv), str(a["vel"]), str(b["vel"]), int(b["brush_n"]), float(b["brush_db"])
		])
		if not exact or int(b["brush_n"]) < 1:
			ok = false
	var sfx_scales := brush_dbs.size() == 3 and brush_dbs[2] > brush_dbs[1] and brush_dbs[1] > brush_dbs[0]
	print("CURTAIN sfx_scales_with_speed=%s dbs=%s" % [str(sfx_scales), str(brush_dbs)])
	if not sfx_scales:
		ok = false

	# 2. CPU cost (avg, p99, max) across 500 frames crossing through the curtain (limit stays 0.3 ms).
	curtain.reset()
	var times_us: Array[int] = []
	var sum_us := 0
	for i in 500:
		var t := float(i) / 60.0
		var bp := origin + Vector3(0.0, BALL_R, -12.0 + t * 20.0)
		var bv := Vector3(0.0, 0.0, 20.0)
		var cp := bp + Vector3(0.0, 3.6, -11.0)
		curtain.step(1.0 / 60.0, bp, bv, cp)
		var u := curtain.last_step_usec()
		times_us.append(u)
		sum_us += u
	times_us.sort()
	var avg_ms := float(sum_us) / float(times_us.size()) / 1000.0
	var p99_ms := float(times_us[int(float(times_us.size() - 1) * 0.99)]) / 1000.0
	var max_ms := float(times_us[times_us.size() - 1]) / 1000.0
	print("CURTAIN cost_ms avg=%.4f p99=%.4f max=%.4f budget=%.4f" % [avg_ms, p99_ms, max_ms, COST_BUDGET_MS])
	if avg_ms > COST_BUDGET_MS or p99_ms > COST_BUDGET_MS or max_ms > COST_BUDGET_MS:
		ok = false
		print("CURTAIN FAIL cost exceeded %.4f ms" % COST_BUDGET_MS)

	# 3. Rays + both left/right post breaks clear x=-6..6 completely within 1.0 s.
	var space := root.world_3d.direct_space_state
	curtain.reset()
	var q_mid := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, 2.0, -5.0), origin + Vector3(0.0, 2.0, 5.0))
	var mid_clear := space.intersect_ray(q_mid).is_empty()
	var q_post := PhysicsRayQueryParameters3D.create(origin + Vector3(-4.65, 2.0, -5.0), origin + Vector3(-4.65, 2.0, 5.0))
	var hit_post := space.intersect_ray(q_post)
	var post_solid := not hit_post.is_empty() and bool((hit_post["collider"] as Node).get_meta("warp_curtain_post", false))
	print("CURTAIN rays mid_clear=%s post_solid=%s" % [str(mid_clear), str(post_solid)])
	if not (mid_clear and post_solid):
		ok = false

	for side: int in [-1, 1]:
		curtain.reset()
		curtain.break_post(side, Vector3.BACK)
		for i in 60:
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, 1.0, 20.0), Vector3.ZERO, origin + Vector3(0.0, 4.0, -10.0))
		await physics_frame
		var fb := curtain.fallen_bounds_local()
		var outside := (float(fb["post_max_x"]) <= -6.0 and float(fb["bar_max_x"]) <= -6.0) if side < 0 else (float(fb["post_min_x"]) >= 6.0 and float(fb["bar_min_x"]) >= 6.0)
		var flat := float(fb["post_max_y"]) <= 0.65 and float(fb["bar_max_y"]) <= 0.65
		var q_s := PhysicsRayQueryParameters3D.create(origin + Vector3(float(side) * 4.65, 2.0, -5.0), origin + Vector3(float(side) * 4.65, 2.0, 5.0))
		var col_gone := space.intersect_ray(q_s).is_empty()
		print("CURTAIN break side=%d outside_road=%s flat=%s col_gone=%s bounds=%s" % [
			side, str(outside), str(flat), str(col_gone), str(fb)
		])
		if not (outside and flat and col_gone and curtain.post_collider_count() == 1):
			ok = false

	stage.queue_free()
	await physics_frame

	if draw:
		await _capture_in_real_park(out_dir)

	print("warp_curtain_grey_check: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _roll_trial(stage: Node3D, origin: Vector3, spd: float, with_curtain: bool, curtain: Node3D) -> Dictionary:
	if curtain != null:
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
	ball.position = origin + Vector3(0.0, BALL_R, -12.0)
	stage.add_child(ball)
	await physics_frame
	ball.linear_velocity = Vector3(0.0, 0.0, spd)
	var steps := int(ceil(28.0 / spd * 60.0))
	for i in steps:
		if with_curtain and curtain != null:
			curtain.call("step", 1.0 / 60.0, ball.global_position, ball.linear_velocity, ball.global_position + Vector3(0.0, 3.6, -11.0))
		await physics_frame
	var res := {
		"pos": ball.global_position,
		"vel": ball.linear_velocity,
		"brush_n": int(curtain.call("brush_count")) if with_curtain and curtain != null else 0,
		"brush_db": float(curtain.call("last_brush_db")) if with_curtain and curtain != null else -80.0,
	}
	ball.queue_free()
	await physics_frame
	return res


func _capture_in_real_park(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	game.flow.enter_stage(5, Vector3.ZERO, false)
	await physics_frame
	var stage_root: Node3D = game.ctx.terrain.geometry_root(5)
	for _i in 360:
		var far = stage_root.get_node_or_null("FarLand")
		var far_done: bool = far == null or not far.has_method("is_ready") or bool(far.call("is_ready"))
		if Spillway.is_park_built(stage_root) and far_done:
			break
		await process_frame

	var ground: Callable = game.ctx.terrain.ground_callable(5)
	var origin: Vector3 = ground.call(SPOT_XZ.x, SPOT_XZ.y, 0.0)
	var curtain := WarpCurtain.new()
	curtain.name = "WarpCurtainRealPark"
	stage_root.add_child(curtain)
	curtain.setup(origin, 0.0, true)

	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.far = 3000.0
	stage_root.add_child(cam)
	cam.make_current()

	var ball_node: Node3D = game.player
	# Capture one frame with intact loom_frames at z=-34..29 to document real approach occlusion.
	cam.position = origin + Vector3(0.0, 4.6, -25.0)
	cam.look_at(origin + Vector3(0.0, 2.4, 0.0), Vector3.UP)
	ball_node.call("reset_to", origin + Vector3(0.0, BALL_R, -14.0))
	curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, -14.0), Vector3(0.0, 0.0, 10.0), cam.position)
	for f in 5:
		await process_frame
	root.get_texture().get_image().save_jpg(out_dir.path_join("curtain_25m_with_frames.jpg"), 0.9)

	# Hide intact loom_frames north of (0, 36) to simulate approaching after smashing through them.
	# SmashShow attaches each piece's pivot (with Base + Threads children) directly under Destructibles.
	var hidden_frames := 0
	for n: Node in root.find_children("*", "Node3D", true, false):
		var nd := n as Node3D
		if nd == null or nd == curtain or curtain.is_ancestor_of(nd):
			continue
		var nm := String(nd.name)
		if nm == "HdWarpFrames":
			nd.visible = false
			hidden_frames += 1
		elif nd.get_child_count() > 0 and nd.get_child(0).get_node_or_null("Base") != null and nd.get_child(0).get_node_or_null("Threads") != null:
			var gp := nd.global_position
			if absf(gp.x) < 6.0 and gp.z >= -38.0 and gp.z <= 33.0:
				nd.visible = false
				hidden_frames += 1
				print("CURTAIN hid frame %s at %s" % [nm, str(gp)])
	# Also hide the SmashGroups loom_frames yarn lines if present.
	for n: Node in root.find_children("Yarn*", "Node3D", true, false):
		(n as Node3D).visible = false
	print("CURTAIN hidden_warp_frames=%d" % hidden_frames)

	# Also verify with a real clear 3/4 side angle so forward whip (+Z) and lift (+Y) show cleanly.
	var shots: Array = [
		["curtain_60m.jpg", "idle", 0.0, Vector3(0.0, BALL_R, -49.0), Vector3(0.0, 4.6, -60.0), Vector3(0.0, 2.4, 0.0)],
		["curtain_25m.jpg", "idle", 0.0, Vector3(0.0, BALL_R, -14.0), Vector3(0.0, 4.6, -25.0), Vector3(0.0, 2.4, 0.0)],
		["curtain_pass_10.jpg", "pass", 10.0, Vector3(0.0, BALL_R, 0.8), Vector3(-5.2, 3.8, -10.2), Vector3(0.4, 2.5, 1.8)],
		["curtain_pass_20.jpg", "pass", 20.0, Vector3(0.0, BALL_R, 0.8), Vector3(-5.2, 3.8, -10.2), Vector3(0.4, 2.5, 1.8)],
		["curtain_pass_30.jpg", "pass", 30.0, Vector3(0.0, BALL_R, 0.8), Vector3(-5.2, 3.8, -10.2), Vector3(0.4, 2.5, 1.8)],
		["curtain_30m_after_1s.jpg", "after_1s", 30.0, Vector3(0.0, BALL_R, 12.0), Vector3(-5.2, 3.8, -10.2), Vector3(0.4, 2.5, 1.8)],
		["curtain_swing_05s.jpg", "close", 25.0, Vector3(0.0, BALL_R, 9.0), Vector3(0.0, 4.1, -1.6), Vector3(0.0, 2.2, 12.0)],
		["curtain_settled_10s.jpg", "settled", 20.0, Vector3(0.0, BALL_R, 20.0), Vector3(-2.8, 4.2, -10.5), Vector3(0.0, 2.4, 0.0)],
	]

	for sh: Array in shots:
		curtain.reset()
		var mode := String(sh[1])
		var spd := float(sh[2])
		var bp: Vector3 = origin + (sh[3] as Vector3)
		var cp: Vector3 = origin + (sh[4] as Vector3)
		var tgt: Vector3 = origin + (sh[5] as Vector3)
		ball_node.call("reset_to", bp)
		cam.position = cp
		cam.look_at(tgt, Vector3.UP)
		if mode == "idle":
			curtain.step(1.0 / 60.0, bp, Vector3(0.0, 0.0, 10.0), cp)
		elif mode == "pass":
			var z_start := -4.0
			var z_end := 0.8
			var steps := maxi(6, int(round((z_end - z_start) / spd * 60.0)))
			for k in steps:
				var f := float(k) / float(maxi(1, steps - 1))
				curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, lerpf(z_start, z_end, f)), Vector3(0.0, 0.0, spd), cp)
		elif mode == "after_1s":
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, -0.5), Vector3(0.0, 0.0, spd), cp)
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, 0.5), Vector3(0.0, 0.0, spd), cp)
			for k in 60:
				curtain.step(1.0 / 60.0, bp, Vector3(0.0, 0.0, spd), cp)
		elif mode == "close":
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, -0.5), Vector3(0.0, 0.0, spd), cp)
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, 0.5), Vector3(0.0, 0.0, spd), cp)
			for k in 24:
				curtain.step(1.0 / 60.0, bp, Vector3(0.0, 0.0, spd), cp)
		elif mode == "settled":
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, -0.5), Vector3(0.0, 0.0, spd), cp)
			curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, 0.5), Vector3(0.0, 0.0, spd), cp)
			for k in 60:
				curtain.step(1.0 / 60.0, bp, Vector3(0.0, 0.0, spd), cp)
		for f in 5:
			await process_frame
		root.get_texture().get_image().save_jpg(out_dir.path_join(String(sh[0])), 0.9)

	# 9. Broken post (1.0 s later: fallen post & bar lie completely outside x = -6..6).
	var gy0: float = (ground.call(SPOT_XZ.x, SPOT_XZ.y, 0.0) as Vector3).y
	var gy_bar: float = (ground.call(-7.35, SPOT_XZ.y + 5.6, 0.0) as Vector3).y
	var gy_tip: float = (ground.call(-9.5, SPOT_XZ.y + 5.6, 0.0) as Vector3).y
	print("CURTAIN break_ground_dy origin=%.3f bar=%.3f tip=%.3f" % [0.0, gy_bar - gy0, gy_tip - gy0])
	curtain.reset()
	curtain.break_post(-1, Vector3.BACK)
	cam.position = origin + Vector3(-2.2, 6.2, -10.5)
	cam.look_at(origin + Vector3(-6.2, 0.4, 4.5), Vector3.UP)
	ball_node.call("reset_to", origin + Vector3(0.0, BALL_R, 2.0))
	for k in 60:
		curtain.step(1.0 / 60.0, origin + Vector3(0.0, BALL_R, 2.0), Vector3(0.0, 0.0, 20.0), cam.position)
	for f in 5:
		await process_frame
	root.get_texture().get_image().save_jpg(out_dir.path_join("curtain_broken.jpg"), 0.9)

	game.queue_free()
	await physics_frame
