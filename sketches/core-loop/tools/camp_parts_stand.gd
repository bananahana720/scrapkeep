extends "res://tools/camp_look.gd"

# Stands one or more Camp GLBs on Camp's real ground beside the table, dresses their
# `camp_*` slots with `CampKit.material(key)` and any `world_rock*` slots with `WorldSurface.dress`,
# and shoots front stills at 12 m, 4 m, and 1 m plus one view with a 2.1 m ball beside each part.
#
# Run (through macq on macOS with --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks):
#   godot --path sketches/core-loop --script res://tools/camp_parts_stand.gd -- \
#     --out=/abs/out --glb=res://assets/models/camp/fire_boiler.glb,/abs/other.glb \
#     [--spot=-5.5,-2.5] [--gap=8.0] [--distances=12,4,1] [--size=1280x720] [--back=0]

const CampKit := preload("res://src/world/camp_kit.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const BALL_DIAMETER := 2.1
const DEFAULT_SPOT := Vector2(-3.5, 4.0)

var glb_paths: PackedStringArray = PackedStringArray()
var stand_spot := DEFAULT_SPOT
var stand_gap := 8.0
var distances := PackedFloat32Array([12.0, 4.0, 1.0])
var want_back := false
var want_ball := true
var same_spot := false
var shot_size := Vector2i(1280, 720)


func _tool_tag() -> String:
	return "camp_parts_stand"


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		var key := arg.get_slice("=", 0)
		var val := arg.get_slice("=", 1)
		match key:
			"--glb":
				glb_paths = val.split(",", false)
			"--spot":
				var parts := val.split_floats(",")
				if parts.size() >= 2:
					stand_spot = Vector2(parts[0], parts[1])
			"--gap":
				stand_gap = maxf(2.0, val.to_float())
			"--distances":
				var ds := PackedFloat32Array()
				for s in val.split(",", false):
					ds.append(s.to_float())
				if not ds.is_empty():
					distances = ds
			"--back":
				want_back = val != "0" and val != "false"
			"--ball":
				want_ball = val != "0" and val != "false"
			"--same-spot":
				same_spot = val != "0" and val != "false"
			"--size":
				shot_size = Vector2i(val.get_slice("x", 0).to_int(), val.get_slice("x", 1).to_int())
	if not _require_out_dir():
		return
	if glb_paths.is_empty():
		_fail("pass --glb=<path[,path...]>")
		return
	root.size = shot_size
	root.content_scale_size = shot_size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _load_glb(raw_path: String) -> Node3D:
	var full := raw_path.strip_edges()
	var fs_path := ProjectSettings.globalize_path(full) if full.begins_with("res://") else full
	if FileAccess.file_exists(fs_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(fs_path, state)
		if err == OK:
			var built := doc.generate_scene(state) as Node3D
			if built != null:
				return built
	if full.begins_with("res://") and ResourceLoader.exists(full):
		var packed := load(full) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D
	return null


func _slot_key(mat: Material) -> String:
	if mat == null:
		return ""
	var raw := mat.resource_name.get_slice(".", 0)
	if raw.begins_with("camp_"):
		return raw.trim_prefix("camp_")
	return ""


func _dress_node(node: Node, dressed: Array[String]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if "-colonly" in String(mi.name) or String(mi.name).ends_with("-col"):
			mi.visible = false
			return
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var cur := mi.get_active_material(s)
				var key := _slot_key(cur)
				if not key.is_empty() and (CampKit.MATERIALS.has(key) or CampKit.GLOW.has(key)):
					mi.set_surface_override_material(s, CampKit.material(key))
					var tag := "camp_" + key
					if not dressed.has(tag):
						dressed.append(tag)
	for child in node.get_children():
		_dress_node(child, dressed)


func _visible_aabb(node: Node, inv_root: Transform3D, has_box: Array, acc: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and not ("-colonly" in String(mi.name)):
			var box := mi.mesh.get_aabb()
			var rel := inv_root * mi.global_transform
			for corner in 8:
				var pt := rel * box.get_endpoint(corner)
				if not has_box[0]:
					acc[0] = AABB(pt, Vector3.ZERO)
					has_box[0] = true
				else:
					acc[0] = acc[0].expand(pt)
	for child in node.get_children():
		_visible_aabb(child, inv_root, has_box, acc)


func _make_scale_ball(diameter: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "ScaleBall"
	var sphere := SphereMesh.new()
	sphere.radius = diameter * 0.5
	sphere.height = diameter
	sphere.radial_segments = 24
	sphere.rings = 16
	mi.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.78, 0.64)
	mat.roughness = 0.45
	mat.metallic = 0.15
	mi.material_override = mat
	return mi


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)


func _snap(path: String) -> void:
	await _frames(4)
	var img := root.get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)


func _run() -> void:
	seed(1)
	game = Game.new()
	root.add_child(game)
	for i in WAIT_TICKS:
		await process_frame
		if game.flow != null and game.gameplay_ready():
			break
	game.run_menu_modules()
	game.player.source = Intent.Scripted.new()
	game.screens.toggle_camp()
	var hub = game.camp_hub
	if not hub.walking:
		_fail("Camp never opened")
		return
	for i in WAIT_TICKS:
		var far: Node = hub.root.get_node_or_null("FarLand")
		if far == null or far.is_ready():
			break
		await process_frame
	await _frames(45)
	_hide_ui(game)

	var stand := Node3D.new()
	stand.name = "PartsStand"
	hub.root.add_child(stand)

	var free_cam := Camera3D.new()
	free_cam.name = "PartsStandCam"
	free_cam.fov = 48.0
	free_cam.near = 0.1
	free_cam.far = 2000.0
	root.add_child(free_cam)
	free_cam.make_current()

	var scale_ball := _make_scale_ball(BALL_DIAMETER)
	stand.add_child(scale_ball)
	scale_ball.visible = false

	var manifest := []
	for idx in glb_paths.size():
		var raw := glb_paths[idx].strip_edges()
		var stem := raw.get_file().get_basename()
		var inst := _load_glb(raw)
		if inst == null:
			print("camp_parts_stand: FAIL load %s" % raw)
			manifest.append({"glb": raw, "ok": false})
			continue
		stand.add_child(inst)
		var local_x := stand_spot.x if same_spot else stand_spot.x + float(idx) * stand_gap
		var local_z := stand_spot.y
		var gy: float = hub.land.height(local_x, local_z)
		inst.position = Vector3(local_x, gy, local_z)

		var dressed: Array[String] = []
		_dress_node(inst, dressed)
		WorldSurface.dress(inst)
		await _frames(3)

		var has_box := [false]
		var acc := [AABB()]
		_visible_aabb(inst, inst.global_transform.affine_inverse(), has_box, acc)
		var bounds: AABB = acc[0] if has_box[0] else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))
		var center_local := bounds.get_center()
		var target := inst.global_position + center_local
		var front_z := bounds.end.z
		var size_max := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))

		var shots := []
		for d in distances:
			var elev := maxf(0.35, minf(2.4, d * 0.14 + bounds.size.y * 0.12))
			var cam_pos := Vector3(target.x, maxf(inst.global_position.y + 0.55, target.y + elev * 0.55), inst.global_position.z + front_z + d)
			free_cam.global_position = cam_pos
			free_cam.look_at(target, Vector3.UP)
			var fname := "%s_%dm.png" % [stem, int(round(d))]
			await _snap(out.path_join(fname))
			shots.append(fname)

		if want_back:
			free_cam.global_position = Vector3(target.x, maxf(inst.global_position.y + 0.85, target.y + 0.45), inst.global_position.z + bounds.position.z - 4.0)
			free_cam.look_at(target, Vector3.UP)
			var bname := "%s_back_4m.png" % stem
			await _snap(out.path_join(bname))
			shots.append(bname)

		if want_ball:
			var bx := local_x + bounds.end.x + BALL_DIAMETER * 0.5 + 0.85
			var bz := local_z - 0.15
			var by: float = hub.land.height(bx, bz) + BALL_DIAMETER * 0.5
			scale_ball.position = Vector3(bx, by, bz)
			scale_ball.visible = true
			var s_target := target.lerp(scale_ball.global_position, 0.36)
			var sd := maxf(5.8, (bounds.size.x + BALL_DIAMETER + 1.4) * 1.45)
			free_cam.global_position = s_target + Vector3(sd * 0.25, maxf(1.35, bounds.size.y * 0.42), sd * 0.96)
			free_cam.look_at(s_target, Vector3.UP)
			var sname := "%s_scale.png" % stem
			await _snap(out.path_join(sname))
			shots.append(sname)
			scale_ball.visible = false

		print("camp_parts_stand: %s bounds=%s dressed=%s shots=%s" % [stem, str(bounds), str(dressed), str(shots)])
		manifest.append({
			"glb": raw,
			"ok": true,
			"spot": [local_x, gy, local_z],
			"size": [bounds.size.x, bounds.size.y, bounds.size.z],
			"dressed": dressed,
			"shots": shots,
		})
		inst.visible = false

	var mf := FileAccess.open(out.path_join("manifest.json"), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  "))
	free_cam.queue_free()
	stand.queue_free()
	game.queue_free()
	await _frames(4)
	quit()
