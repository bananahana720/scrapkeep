extends SceneTree

# Reusable multi-angle and multi-world verification wrapper for Scrapkeep's
# Nano Banana 3 visual overhaul. Reuses existing capture engines:
# - tools/capture_cameras.gd (viewport size, clip planes, camera aiming)
# - tools/asset_capture.gd (live Godot lit/silhouette asset captures)
# - tools/anim_clip_capture.gd (key-pose animation sequence captures)
# - tools/blender/glb_stills.py (4-angle Cycles GLB turnaround stills)
# - tools/nano_banana/compose_sheets.py (2x2 grids & BEFORE/Reference/AFTER sheets)

const Cams := preload("res://tools/capture_cameras.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CampHub := preload("res://src/world/camp_hub.gd")

const SEED := 280928
const SETTLE_FRAMES := 45
const DRAW_FRAMES := 16
const READY_MAX_FRAMES := 480
const MIN_COLOURS := 12

var _out := ""
var _slice := "all_worlds"
var _dry_baseline := false
var _ref_dir := ""
var _before_dir := ""
var _glb := ""
var _model_name := ""
var _views := "front,three-quarter,side,rear"
var _mount := ""
var _asset_subject := ""
var _anim_glb := ""
var _anim_seq := ""
var _include_ui := false
var _class_index := 0

var _game
var _camera: Camera3D
var _records: Array = []
var _errors: Array = []
var _hidden_ui: Array = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--dry-baseline":
			_dry_baseline = true
		elif arg == "--include-ui":
			_include_ui = true
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--slice="):
			_slice = arg.trim_prefix("--slice=")
		elif arg.begins_with("--ref-dir="):
			_ref_dir = arg.trim_prefix("--ref-dir=")
		elif arg.begins_with("--before-dir="):
			_before_dir = arg.trim_prefix("--before-dir=")
		elif arg.begins_with("--glb="):
			_glb = arg.trim_prefix("--glb=")
		elif arg.begins_with("--model-name="):
			_model_name = arg.trim_prefix("--model-name=")
		elif arg.begins_with("--views="):
			_views = arg.trim_prefix("--views=")
		elif arg.begins_with("--mount="):
			_mount = arg.trim_prefix("--mount=")
		elif arg.begins_with("--asset-subject="):
			_asset_subject = arg.trim_prefix("--asset-subject=")
		elif arg.begins_with("--anim-glb="):
			_anim_glb = arg.trim_prefix("--anim-glb=")
		elif arg.begins_with("--anim-seq="):
			_anim_seq = arg.trim_prefix("--anim-seq=")
		elif arg.begins_with("--class="):
			_class_index = int(arg.trim_prefix("--class="))

	if _ref_dir.is_empty():
		var env_ref := OS.get_environment("SCRAPKEEP_NB3_REF_DIR")
		_ref_dir = env_ref if not env_ref.is_empty() else _sketch_root().get_base_dir().get_base_dir().path_join("artifacts/local/nb3_references")
	if _out.is_empty():
		_out = _ref_dir.path_join("before/worlds" if _dry_baseline else "verify/" + _slice)
	DirAccess.make_dir_recursive_absolute(_out)

	if not _glb.is_empty():
		var code := _run_glb_turnaround()
		quit(code)
		return

	if not _asset_subject.is_empty():
		var code := _delegate_asset_capture()
		quit(code)
		return

	if not _anim_glb.is_empty() and not _anim_seq.is_empty():
		var code := _delegate_anim_capture()
		quit(code)
		return

	if DisplayServer.get_name() == "headless":
		printerr("nb3_verify_sheet: live world capture requires gamescope headless Vulkan display, not --headless")
		quit(2)
		return

	root.size = Cams.SIZE
	root.content_scale_size = Cams.SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run_live.call_deferred()


func _sketch_root() -> String:
	return ProjectSettings.globalize_path("res://").rstrip("/")


func _compose_script() -> String:
	return _sketch_root().path_join("tools/nano_banana/compose_sheets.py")


func _resolve_glb_path(raw: String) -> String:
	if raw.begins_with("res://"):
		return ProjectSettings.globalize_path(raw)
	if raw.is_absolute_path():
		return raw
	var in_sketch := _sketch_root().path_join(raw)
	if FileAccess.file_exists(in_sketch):
		return in_sketch
	var in_repo := _sketch_root().get_base_dir().get_base_dir().path_join(raw)
	if FileAccess.file_exists(in_repo):
		return in_repo
	return raw


const FIT_TALL_EXPR := "import bpy,math;from mathutils import Vector\n@bpy.app.handlers.persistent\ndef _nb3_fit_tall(scene,*_):\n cam=scene.camera\n if not cam or cam.type!='CAMERA':return\n lo=Vector((math.inf,)*3);hi=Vector((-math.inf,)*3)\n for o in scene.objects:\n  if o.type!='MESH' or o.name=='Ground' or o.name.endswith('-col'):continue\n  for c in o.bound_box:\n   p=o.matrix_world@Vector(c);lo=Vector(map(min,lo,p));hi=Vector(map(max,hi,p))\n if not math.isfinite(lo.z):return\n span=hi-lo;horiz=max(span.x,span.y,0.1)\n if span.z/horiz<1.35:return\n centre=(lo+hi)/2.0;vec=cam.location-centre;dist=vec.length\n if dist<1e-4:return\n fov_v=2.0*math.atan((cam.data.sensor_width*0.75*0.5)/cam.data.lens)\n need=(span.z*0.5*1.42)/max(math.tan(fov_v*0.5),1e-4)\n if need>dist:\n  cam.location=centre+vec.normalized()*need\n  cam.rotation_euler=(centre-cam.location).to_track_quat('-Z','Y').to_euler()\nbpy.app.handlers.render_pre.append(_nb3_fit_tall)\n"


func _run_glb_turnaround() -> int:
	var glb_path := _resolve_glb_path(_glb)
	if not FileAccess.file_exists(glb_path):
		printerr("nb3_verify_sheet: glb not found: ", glb_path)
		return 2
	var name := _model_name if not _model_name.is_empty() else glb_path.get_file().get_basename()
	var stills_dir := _out.path_join(name)
	DirAccess.make_dir_recursive_absolute(stills_dir)
	var script_path := _sketch_root().path_join("tools/blender/glb_stills.py")
	var args := PackedStringArray([
		"-b", "--threads", "2", "--python-exit-code", "1",
		"--python-expr", FIT_TALL_EXPR,
		"-P", script_path, "--",
		"--glb", glb_path, "--out", stills_dir, "--name", name,
		"--size", "768", "--samples", "24", "--views", _views,
	])
	if not _mount.is_empty():
		args.append("--mount")
		args.append(_mount)
	var out_lines := []
	var code := OS.execute("blender", args, out_lines, true)
	if code != 0:
		printerr("nb3_verify_sheet: glb_stills failed (%d): %s" % [code, "\n".join(out_lines)])
		return code
	var grid_path := _out.path_join("%s_2x2.png" % name)
	var grid_args := PackedStringArray([
		_compose_script(), "grid2x2",
		"--front", stills_dir.path_join("%s-front.png" % name),
		"--three-quarter", stills_dir.path_join("%s-three-quarter.png" % name),
		"--side", stills_dir.path_join("%s-side.png" % name),
		"--rear", stills_dir.path_join("%s-rear.png" % name),
		"--out", grid_path,
	])
	var grid_out := []
	var gcode := OS.execute("python3", grid_args, grid_out, true)
	if gcode != 0:
		printerr("nb3_verify_sheet: compose grid2x2 failed (%d): %s" % [gcode, "\n".join(grid_out)])
		return gcode
	print("nb3_verify_sheet: 4-angle grid -> ", grid_path)
	var ref_path := _ref_dir.path_join("models_4angle/%s_ref.png" % name)
	var before_path := _before_dir.path_join("models_4angle/%s_before_2x2.png" % name) if not _before_dir.is_empty() else _ref_dir.path_join("before/models_4angle/%s_before_2x2.png" % name)
	if FileAccess.file_exists(ref_path) or FileAccess.file_exists(before_path):
		var cmp_path := _out.path_join("sheet_%s.png" % name)
		var ccode := _compose_compare(before_path if FileAccess.file_exists(before_path) else "", ref_path if FileAccess.file_exists(ref_path) else "", grid_path, name + " 4-angle turnaround", cmp_path, 768, 576)
		if ccode != 0:
			return ccode
	return 0


func _delegate_asset_capture() -> int:
	var godot_bin := OS.get_executable_path()
	var args := PackedStringArray([
		"--path", _sketch_root(), "--script", "res://tools/asset_capture.gd", "--",
		"--out=" + _out,
		"--subject=" + _asset_subject,
		"--mode=lit,subject-black",
		"--class=" + str(_class_index),
	])
	var lines := []
	var code := OS.execute(godot_bin, args, lines, true)
	if code != 0:
		printerr("nb3_verify_sheet: asset_capture failed (%d): %s" % [code, "\n".join(lines)])
	else:
		print("nb3_verify_sheet: asset_capture ok -> ", _out)
	return code


func _delegate_anim_capture() -> int:
	var godot_bin := OS.get_executable_path()
	var args := PackedStringArray([
		"--path", _sketch_root(), "--script", "res://tools/anim_clip_capture.gd", "--",
		"--glb=" + _anim_glb,
		"--seq=" + _anim_seq,
	])
	var lines := []
	var code := OS.execute(godot_bin, args, lines, true)
	if code != 0:
		printerr("nb3_verify_sheet: anim_clip_capture failed (%d): %s" % [code, "\n".join(lines)])
	else:
		print("nb3_verify_sheet: anim_clip_capture ok -> ", _anim_glb)
	return code


func _compose_compare(before: String, ref: String, after: String, title: String, out_path: String, tile_w := 960, tile_h := 540) -> int:
	var args := PackedStringArray([
		_compose_script(), "compare",
		"--title", title,
		"--tile-w", str(tile_w),
		"--tile-h", str(tile_h),
		"--out", out_path,
	])
	if not before.is_empty() and FileAccess.file_exists(before):
		args.append("--before")
		args.append(before)
	if not ref.is_empty() and FileAccess.file_exists(ref):
		args.append("--ref")
		args.append(ref)
	if not after.is_empty() and FileAccess.file_exists(after):
		args.append("--after")
		args.append(after)
	var lines := []
	var code := OS.execute("python3", args, lines, true)
	if code == 0:
		print("nb3_verify_sheet: sheet -> ", out_path)
	else:
		var msg := "sheet compose failed for %s (%d): %s" % [title, code, "\n".join(lines)]
		printerr("nb3_verify_sheet: ", msg)
		_errors.append(msg)
	return code


func _run_live() -> void:
	seed(SEED)
	_game = Game.new()
	_game.name = "Game"
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await _wait_frames(20)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(_class_index)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	await _wait_stage_ready(1)

	_camera = Camera3D.new()
	_camera.near = Cams.NEAR
	_camera.far = Cams.FAR
	_game.add_child(_camera)

	var slices := _expand_slices(_slice)
	for s in slices:
		match s:
			"w1_spillway":
				await _capture_world_stage(1, "w1_spillway_vista", "w1_spillway_combat", 12.0, 22.0, 50.0, -0.05)
				await _capture_world_stage(2, "w1_flume_vista", "", 14.0, 26.0, 56.0, -0.05)
			"w2_dig":
				await _capture_world_stage(3, "w2_dig_vista", "w2_dig_combat", 16.0, 18.0, 56.0, -0.22)
				await _capture_world_stage(4, "w2_dig_sinkhole", "", 22.0, 22.0, 60.0, -0.30)
			"w3_highdraft":
				await _capture_world_stage(5, "w3_highdraft_vista", "w3_highdraft_combat", 16.0, 26.0, 60.0, -0.08)
				await _capture_world_stage(6, "w3_highdraft_crown", "", 18.0, 26.0, 60.0, -0.10)
			"camp_hub":
				await _capture_camp_hub()
			"ui_baseline":
				await _capture_ui_baseline()
			_:
				_errors.append("unknown slice: " + s)

	if _include_ui and not slices.has("ui_baseline"):
		await _capture_ui_baseline()

	var doc := {
		"tool": "nb3_verify_sheet.gd",
		"slice": _slice,
		"dry_baseline": _dry_baseline,
		"seed": SEED,
		"size": [Cams.SIZE.x, Cams.SIZE.y],
		"adapter": RenderingServer.get_video_adapter_name(),
		"frames": _records,
		"errors": _errors,
	}
	var mf := FileAccess.open(_out.path_join("verify_sheet_manifest.json"), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(doc, "\t") + "\n")
		mf.close()

	if not _dry_baseline:
		for rec in _records:
			var fid: String = rec["id"]
			var ref_png := _ref_dir.path_join("worlds/%s_ref.png" % fid)
			var before_png := _before_dir.path_join("worlds/%s.png" % fid) if not _before_dir.is_empty() else _ref_dir.path_join("before/worlds/%s.png" % fid)
			if FileAccess.file_exists(ref_png) or FileAccess.file_exists(before_png):
				_compose_compare(
					before_png if FileAccess.file_exists(before_png) else "",
					ref_png if FileAccess.file_exists(ref_png) else "",
					String(rec["path"]),
					fid,
					_out.path_join("sheet_%s.png" % fid),
				)

	if not _errors.is_empty():
		for err in _errors:
			printerr("nb3_verify_sheet ERROR: ", err)
		quit(1)
		return
	print("nb3_verify_sheet: PASS (%d captures in %s)" % [_records.size(), _out])
	quit(0)


func _expand_slices(name: String) -> Array:
	if name == "all_worlds":
		return ["w1_spillway", "w2_dig", "w3_highdraft", "camp_hub"]
	return Array(name.split(",", false))


func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame


func _wait_stage_ready(stage_index: int) -> void:
	var terrain = _game.ctx.terrain
	for _i in READY_MAX_FRAMES:
		var root_node: Node = terrain.geometry_root(stage_index)
		var scatter: Node = root_node.get_node_or_null("GroundScatter") if root_node != null else null
		var scatter_ok: bool = scatter == null or not scatter.has_method("is_ready") or scatter.is_ready()
		if terrain.is_ready(stage_index) and terrain.rows_ready(stage_index) and scatter_ok:
			break
		await process_frame
	await _wait_frames(SETTLE_FRAMES)


func _hide_all_overlays() -> void:
	for node in root.find_children("*", "CanvasLayer", true, false):
		if node.visible:
			_hidden_ui.append(node)
			node.visible = false
	for node in root.find_children("*", "CanvasItem", true, false):
		if node.visible:
			_hidden_ui.append(node)
			node.visible = false
	for label in root.find_children("*", "Label3D", true, false):
		if label.visible:
			_hidden_ui.append(label)
			label.visible = false
	for sprite in root.find_children("*", "Sprite3D", true, false):
		if sprite.visible:
			_hidden_ui.append(sprite)
			sprite.visible = false


func _restore_overlays() -> void:
	for node in _hidden_ui:
		if is_instance_valid(node):
			node.visible = true
	_hidden_ui.clear()


func _safe_ground_point(terrain, xz: Vector2, lift: float) -> Vector3:
	var y: float = terrain.height(xz.x, xz.y)
	if is_nan(y) or is_inf(y):
		y = 0.0
	return Vector3(xz.x, y + lift, xz.y)


func _capture_world_stage(stage_index: int, vista_id: String, combat_id: String, cam_h: float, cam_back: float, fov: float, pitch_bias := -0.05) -> void:
	if _game.run.stage != stage_index:
		_game.flow.enter_stage(stage_index, Vector3.ZERO, false)
	await _wait_stage_ready(stage_index)
	_game.player.body().freeze = true
	_camera.current = true

	var terrain = _game.ctx.terrain
	var spawn: Vector3 = terrain.spawn_point(stage_index)
	var heading: Vector3 = terrain.entry_heading(stage_index)
	var beacon: Vector3 = terrain.beacon_point(stage_index)
	var landmark: Vector3 = terrain.landmark_point(stage_index)
	var focus: Vector3 = landmark if landmark != Vector3.INF else beacon
	var flat_dir := Vector3(focus.x - spawn.x, 0.0, focus.z - spawn.z)
	if flat_dir.length() < 1.0:
		flat_dir = Vector3(heading.x, 0.0, heading.z)
	flat_dir = flat_dir.normalized()

	# Vista camera: elevated overlook along the stage approach toward the hero landmark.
	var vista_anchor := spawn.lerp(beacon, 0.55)
	var vista_ground := _safe_ground_point(terrain, Vector2(vista_anchor.x, vista_anchor.z), 0.0)
	var vista_eye := vista_ground - flat_dir * cam_back + Vector3.UP * cam_h
	var eye_floor := _safe_ground_point(terrain, Vector2(vista_eye.x, vista_eye.z), 6.0).y
	vista_eye.y = maxf(vista_eye.y, eye_floor)
	var focus_ground := _safe_ground_point(terrain, Vector2(focus.x, focus.z), 0.0).y
	var look_dist := Vector2(focus.x - vista_eye.x, focus.z - vista_eye.z).length()
	var vista_target := Vector3(focus.x, focus_ground + 6.0 + pitch_bias * minf(look_dist, 120.0), focus.z)
	_game.player.reset_to(terrain.drop_point(vista_anchor.x, vista_anchor.z, 1.4))
	_game.player.visual_root().global_position = _game.player.shown_position()
	await _save_shot(vista_id, vista_eye, vista_target, fov, stage_index, true)

	if combat_id.is_empty():
		return

	# Combat camera: closer behind player ball near beacon/approach looking toward landmark + enemies.
	var combat_xz := Vector2(beacon.x - flat_dir.x * 46.0, beacon.z - flat_dir.z * 46.0)
	var ball_at: Vector3 = terrain.drop_point(combat_xz.x, combat_xz.y, 1.4)
	_game.player.reset_to(ball_at)
	_game.player.visual_root().global_position = ball_at
	for i in 4:
		var ang := -0.45 + 0.3 * float(i)
		var dir := flat_dir.rotated(Vector3.UP, ang)
		var ep := ball_at + dir * (16.0 + float(i % 2) * 6.0)
		_game.ctx.spawner.spawn_enemy("lobber" if i % 2 == 0 else "chaser", terrain.drop_point(ep.x, ep.z, 1.2))
	var combat_eye := ball_at - flat_dir * 13.0 + Vector3.UP * 6.5
	var c_floor := _safe_ground_point(terrain, Vector2(combat_eye.x, combat_eye.z), 3.0).y
	combat_eye.y = maxf(combat_eye.y, c_floor)
	var combat_target := ball_at + flat_dir * 26.0 + Vector3.UP * 2.0
	await _save_shot(combat_id, combat_eye, combat_target, 62.0, stage_index, true)


func _capture_camp_hub() -> void:
	_restore_overlays()
	_game.flow.show_title()
	await _wait_frames(20)
	_game.screens.toggle_camp()
	for _i in 240:
		if _game.screens.walk_live():
			break
		await process_frame
	await _wait_frames(SETTLE_FRAMES)
	_camera.current = true
	var hub: Vector3 = CampHub.HUB_ORIGIN
	# Plaza overview framing Launch Gate ahead, the jukebox to left, campfire & crew in mid-ground.
	await _save_shot("camp_hub_plaza", hub + Vector3(26.0, 16.0, 44.0), hub + Vector3(-12.0, 5.0, -24.0), 56.0, 0, true)
	# Camp angle framing the jukebox, crates, and warm lanterns.
	await _save_shot("camp_hub_workshop", hub + Vector3(-14.0, 8.5, 36.0), hub + Vector3(-42.0, 3.5, 14.0), 54.0, 0, true)
	_game.screens.toggle_camp()
	await _wait_frames(15)


func _capture_ui_baseline() -> void:
	_restore_overlays()
	_camera.current = false
	if _game.camera != null and _game.camera.get("camera") is Camera3D:
		(_game.camera.camera as Camera3D).current = true
	_game.flow.show_title()
	await _wait_frames(20)
	_game.bot_driven = true
	_game.get_node("Workshop").armed = true
	_game.flow.press_start()
	await _wait_frames(10)
	_game.flow.choose_class(_class_index)
	await _wait_stage_ready(1)
	if _game.camera != null and _game.camera.get("camera") is Camera3D:
		(_game.camera.camera as Camera3D).current = true
	_game.hud.visible = true
	var ws = _game.get_node("Workshop")
	while ws.pick.is_open():
		ws.choose(0)
		await _wait_frames(15)
	_game.hud.toast_kind("world_entered", {"world": 1})
	await _wait_frames(25)
	await _save_current_viewport("ui_before_hud", 1)

	ws.close_all()
	await _wait_frames(10)
	_game.run.cogs = 300
	_game.world.activities.finish_build()
	_game.player.reset_to(_game.world.activities.sites[0].global_position + Vector3.UP)
	await _wait_frames(8)
	await _save_current_viewport("ui_station", 1)
	ws.close_all()


func _save_shot(id: String, eye: Vector3, target: Vector3, fov: float, stage_index: int, hide_ui := false) -> void:
	Cams.aim(_camera, eye, target, fov)
	for _i in DRAW_FRAMES:
		await RenderingServer.frame_post_draw
	if hide_ui:
		_hide_all_overlays()
		await RenderingServer.frame_post_draw
	await _save_current_viewport(id, stage_index, eye, target, fov)


func _save_current_viewport(id: String, stage_index: int, eye := Vector3.ZERO, target := Vector3.ZERO, fov := 0.0) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var png_path := _out.path_join(id + ".png")
	if image.save_png(png_path) != OK:
		_errors.append("failed saving " + png_path)
		return
	var seen := {}
	for y in range(0, image.get_height(), 32):
		for x in range(0, image.get_width(), 32):
			seen[image.get_pixel(x, y).to_html(false)] = true
	var non_blank := seen.size() >= MIN_COLOURS
	if not non_blank:
		_errors.append("%s appears blank (%d unique sampled colours)" % [id, seen.size()])
	var rec := {
		"id": id,
		"stage": stage_index,
		"path": png_path,
		"size": [image.get_width(), image.get_height()],
		"sampled_colours": seen.size(),
		"non_blank": non_blank,
		"eye": [eye.x, eye.y, eye.z],
		"target": [target.x, target.y, target.z],
		"fov": fov,
		"sha256": FileAccess.get_sha256(png_path),
	}
	_records.append(rec)
	print("nb3_verify_sheet: captured %s (%dx%d, colours=%d) -> %s" % [id, image.get_width(), image.get_height(), seen.size(), png_path])
