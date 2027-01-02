extends SceneTree

## In-engine visual render capture tool for ParametricArena scenes.
## Renders overview, chase-camera height, and close-up greeble/PBR shots per seed.

const DEFAULT_SCENE := "res://src/dev/scrapyard_ambush_arena.tscn"
const SETTLE_FRAMES := 6


func _initialize() -> void:
	_run.call_deferred()


func _parse_args() -> Dictionary:
	var scene_path: String = DEFAULT_SCENE
	var out_dir: String = ""
	var seeds: Array[int] = [270927, 104729, 88412]
	var parsed_seeds: Array[int] = []
	for raw_arg: String in OS.get_cmdline_user_args():
		if raw_arg.begins_with("--scene="):
			scene_path = raw_arg.trim_prefix("--scene=").strip_edges()
		elif raw_arg.begins_with("--out-dir="):
			out_dir = raw_arg.trim_prefix("--out-dir=").strip_edges()
		elif raw_arg.begins_with("--seeds="):
			var csv: String = raw_arg.trim_prefix("--seeds=").strip_edges()
			for part: String in csv.split(",", false):
				var tok: String = part.strip_edges()
				if tok.is_valid_int():
					parsed_seeds.append(tok.to_int())
	if not parsed_seeds.is_empty():
		seeds = parsed_seeds
	return {"scene": scene_path, "out_dir": out_dir, "seeds": seeds}


func _run() -> void:
	var opts: Dictionary = _parse_args()
	var scene_path: String = String(opts["scene"])
	var out_dir: String = String(opts["out_dir"])
	var seeds: Array[int] = []
	seeds.assign(opts["seeds"])

	if DisplayServer.get_name() == "headless":
		printerr("capture_parametric_arena requires a rendered display (use xvfb-run).")
		quit(2)
		return
	if out_dir == "":
		printerr("Missing --out-dir=<absolute directory>")
		quit(2)
		return
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(out_dir)
	if mk_err != OK:
		printerr("Failed to create out_dir: %s (err %d)" % [out_dir, mk_err])
		quit(2)
		return

	root.size = Vector2i(1280, 720)
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		printerr("Failed to load scene: " + scene_path)
		quit(2)
		return

	var arena: ParametricArena = packed.instantiate() as ParametricArena
	arena.auto_solve_on_ready = false
	root.add_child(arena)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.1
	cam.far = 250.0
	root.add_child(cam)
	cam.current = true

	await physics_frame
	await physics_frame

	var any_failed: bool = false
	for s_val: int in seeds:
		arena.arena_seed = s_val
		var report: Dictionary = arena.solve()
		print("capture seed=%d passed=%s min_corridor=%s max_cover_h=%s draw_calls=%s instances=%s tris=%s" % [
			s_val,
			str(report.get("passed", false)),
			str(report.get("min_measured_corridor", 0.0)),
			str(report.get("max_measured_interior_height", 0.0)),
			str(report.get("greeble_draw_calls", 0)),
			str(report.get("greeble_instance_count", 0)),
			str(report.get("greeble_triangle_count", 0)),
		])

		# 1. Tactical 3/4 overview from north-east showing full curb and CrusherIntakeChute + support strut.
		if not await _snap(cam, Vector3(18.0, 31.0, -38.0), Vector3(0.0, 0.6, 2.2), out_dir.path_join("seed_%d_overview.png" % s_val)):
			any_failed = true

		# 2. Ball-height chase camera across interior cover toward center crusher.
		var chase_from: Vector3 = _pick_chase_origin(arena)
		if not await _snap(cam, chase_from, Vector3(0.0, 1.65, 0.0), out_dir.path_join("seed_%d_chase.png" % s_val)):
			any_failed = true

		# 3. Close-up oblique hero shot on the greebled cover front/side showing vents, rivets, conduits, and PBR layers.
		var cover_target: ParametricElement = _pick_closeup_cover(arena)
		if cover_target != null:
			var cp: Vector3 = cover_target.global_position
			var fwd_dir: Vector3 = (cover_target.global_basis * Vector3.BACK).normalized()
			var right_dir: Vector3 = (cover_target.global_basis * Vector3.RIGHT).normalized()
			var cam_pos: Vector3 = cp + fwd_dir * 3.8 + right_dir * 2.4 + Vector3.UP * 2.0
			if not await _snap(cam, cam_pos, cp + Vector3.UP * 1.15, out_dir.path_join("seed_%d_closeup.png" % s_val)):
				any_failed = true

	root.remove_child(cam)
	cam.free()
	root.remove_child(arena)
	arena.free()
	quit(1 if any_failed else 0)


func _pick_chase_origin(arena: ParametricArena) -> Vector3:
	var best: Vector3 = Vector3(0.0, 3.55, 23.8)
	for elem: ParametricElement in arena.collect_elements():
		if elem.role == ParametricElement.Role.INTERIOR_COVER:
			var dir: Vector3 = Vector3(elem.global_position.x, 0.0, elem.global_position.z)
			if dir.length_squared() > 1.0:
				var u: Vector3 = dir.normalized()
				best = u * 23.8 + Vector3.UP * 3.55
				break
	return best


func _pick_closeup_cover(arena: ParametricArena) -> ParametricElement:
	var first_cover: ParametricElement = null
	for elem: ParametricElement in arena.collect_elements():
		if String(elem.name) == "CoverConduitBank":
			return elem
		if elem.role == ParametricElement.Role.INTERIOR_COVER and first_cover == null:
			first_cover = elem
	return first_cover


func _snap(cam: Camera3D, from_pt: Vector3, look_pt: Vector3, file_path: String) -> bool:
	cam.global_position = from_pt
	cam.look_at(look_pt, Vector3.UP)
	for _i: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		printerr("get_image returned null for %s" % file_path)
		return false
	var save_err: Error = img.save_png(file_path)
	if save_err != OK:
		printerr("save_png failed for %s (err %d)" % [file_path, save_err])
		return false
	print("saved: " + file_path)
	return true
