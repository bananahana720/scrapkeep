extends SceneTree

const Tuning := preload("res://src/movement/tuning.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Contraptions := preload("res://src/world/contraptions.gd")

const DEFAULT_BALL_OFFSETS := [Vector3(0, 0, 4.0)]


class ContraptionMapStub extends RefCounted:
	var contraptions: Array = []


func _extra_args() -> Dictionary:
	return {}


func _default_subject() -> String:
	return ""


func _sun_rotation(_subject: String) -> Vector3:
	return Vector3(-50, 35, 0)


func _slots_on_today(_subject: String) -> bool:
	return true


func _layer_cast_shadow(_subject: String) -> bool:
	return true


func _layer_scale(_subject: String) -> float:
	return 1.0


func _transform_layer_piece(_subject: String, _part: String, _key: String, piece: Node3D, _args: Dictionary) -> Node3D:
	return piece


func _after_slots(_subject: String, _fresh: Node3D) -> void:
	pass


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(-gap + 4.0, 0, 6.0)),
	]


func _extra_side_shots(_subject: String, _cam: Camera3D, _today: Node3D, _fresh: Node3D, _ref: Image, _heroes: Array, _balls: Array[MeshInstance3D], _view: Dictionary, _out: String, _tag: String) -> void:
	await process_frame


func _build_subject(_subject: String, _today: Node3D, _fresh: Node3D, _args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	return -1


func _contraptions(parent: Node3D, specs: Array, height_3d := true) -> Node:
	var map := ContraptionMapStub.new()
	map.contraptions = specs
	var c := Contraptions.new()
	parent.add_child(c)
	if height_3d:
		c.setup(map, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z), 14.0, 26.0)
	else:
		c.setup(map, func(_at: Vector3) -> float: return 0.0, 14.0, 26.0)
	c.set_process(false)
	c.set_physics_process(false)
	return c


func _launcher_rig(parent: Node3D, base_spec: Dictionary, style: String) -> Node:
	var spec: Dictionary = base_spec.duplicate()
	spec["style"] = style
	spec["at"] = Vector2.ZERO
	spec["target"] = Vector3(0, 0, 60)
	return _contraptions(parent, [spec])


func _slots(node: Node, side: String) -> void:
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or view.mesh.get_surface_count() == 0:
			continue
		var source := view.mesh.surface_get_material(0)
		var slot := String(source.resource_name) if source != null else ""
		var hit: bool = DigScenery.SLOTS.has(slot)
		if hit:
			view.material_override = load(DigScenery.SLOTS[slot])
		var arrays := view.mesh.surface_get_arrays(0)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		print("W12_RC_SLOT side=", side, " node=", view.name, " slot=", slot, " applied=", hit,
			" vertex_colours=", arrays[Mesh.ARRAY_COLOR] != null, " tris=", index.size() / 3,
			" verts=", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())


func _glb(path: String) -> Node3D:
	if path == "":
		push_error("w12_side_rig: empty glb path")
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("w12_side_rig: cannot read %s" % path)
		return null
	return doc.generate_scene(state)


func _add_glbs(fresh: Node3D, args: Dictionary, keys: Array) -> int:
	var count := 0
	for key: String in keys:
		var part := _glb(String(args.get(key, "")))
		if part == null:
			return -1
		fresh.add_child(part)
		count += 1
	return count


func _ball(scene_root: Node, at: Vector3) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = Tuning.RADIUS
	sphere.height = Tuning.RADIUS * 2.0
	ball.mesh = sphere
	ball.position = at + Vector3(0, Tuning.RADIUS, 0)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("e6d9b8")
	ball.material_override = bm
	scene_root.add_child(ball)
	return ball


func _shot(cam: Camera3D, eye: Vector3, target: Vector3, path: String) -> Image:
	cam.look_at_from_position(eye, target)
	for i in 8:
		await process_frame
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		await RenderingServer.frame_post_draw
	var tex := get_root().get_texture() if not headless else null
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		img = Image.create_empty(maxi(get_root().size.x, 64), maxi(get_root().size.y, 64), false, Image.FORMAT_RGBA8)
	img.save_png(path)
	return img


func _sheet(images: Array, path: String, height: int) -> void:
	var width := 0
	var scaled: Array[Image] = []
	for source: Image in images:
		if source == null or source.is_empty():
			continue
		var img := source.duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
		img.resize(maxi(1, int(round(float(img.get_width()) * height / maxi(img.get_height(), 1)))), height, Image.INTERPOLATE_LANCZOS)
		scaled.append(img)
		width += img.get_width()
	if scaled.is_empty():
		return
	var sheet := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	var x := 0
	for img in scaled:
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, 0))
		x += img.get_width()
	sheet.save_png(path)


func _show(layers: Array[Node3D], count: int) -> void:
	for i in layers.size():
		layers[i].visible = i < count


func _bbox(cam: Camera3D, subject: Node3D, layers: Array[Node3D], tag: String) -> void:
	var box := AABB()
	var first := true
	for view: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		var world := view.global_transform * view.get_aabb()
		box = world if first else box.merge(world)
		first = false
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for k in 8:
		var p := cam.unproject_position(box.get_endpoint(k))
		lo = lo.min(p)
		hi = hi.max(p)
	var vis := get_root().get_visible_rect().size
	var px := Vector2(get_root().size) / vis if vis.x > 0.0 and vis.y > 0.0 else Vector2.ONE
	lo *= px
	hi *= px
	var to_layers := ""
	for layer in layers:
		for view: MeshInstance3D in layer.find_children("*", "MeshInstance3D", true, false):
			var centre := (view.global_transform * view.get_aabb()).get_center()
			to_layers += " %s_centre=%.2f" % [layer.name, cam.global_position.distance_to(centre)]
	print("W12_DC_BBOX ", tag, " ", int(floor(lo.x)), " ", int(floor(lo.y)), " ", int(ceil(hi.x)), " ", int(ceil(hi.y)),
		" eye_to_origin=", snappedf(cam.global_position.distance_to(subject.global_position), 0.01), to_layers)


func _local(socket: Node3D, top: Node3D) -> Vector3:
	var at := Vector3.ZERO
	var node: Node = socket
	while node != null and node != top:
		at = (node as Node3D).transform * at
		node = node.get_parent()
	return at


func _state(node: Node, id: String) -> void:
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.material_override is ShaderMaterial and String(view.material_override.resource_name) == "steel":
			view.set_instance_shader_parameter("state_tint", EventKinds.state_color(id))
			print("W12_RC_STATE node=", view.name, " state=", id, " tint=", EventKinds.state_color(id).to_html(false))


func _role(node: Node, role: String) -> void:
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.material_override is ShaderMaterial and String(view.material_override.resource_name) == "steel":
			view.set_instance_shader_parameter("state_tint", EventKinds.role_color(role))
			print("W12_RC_STATE node=", view.name, " role=", role, " tint=", EventKinds.role_color(role).to_html(false))


func _layers(fresh: Node3D, args: Dictionary, subject: String) -> Array[Node3D]:
	var layers: Array[Node3D] = []
	var range_map: Dictionary = get("LAYER_RANGE")
	var rows: Array = range_map[subject]
	var scale_factor := _layer_scale(subject)
	var cast_shadows := _layer_cast_shadow(subject)
	var range_off := String(args.get("range_off", "")) != ""
	for i in 2:
		var key := "detail%d" % (i + 1)
		var main_path := String(args.get(key, ""))
		var mount_path := String(args.get(key + "m", ""))
		if main_path == "" and mount_path == "":
			break
		var shell: Node3D
		if mount_path != "":
			shell = Node3D.new()
			shell.name = key
			fresh.add_child(shell)
			for part in [key, key + "m"]:
				var p_path := String(args.get(part, ""))
				if p_path == "":
					continue
				var piece := _glb(p_path)
				if piece == null:
					return []
				piece.scale = Vector3.ONE * scale_factor
				piece = _transform_layer_piece(subject, part, key, piece, args)
				shell.add_child(piece)
		else:
			shell = _glb(main_path)
			if shell == null:
				return []
			shell.name = key
			shell.scale = Vector3.ONE * scale_factor
			shell = _transform_layer_piece(subject, key, key, shell, args)
			fresh.add_child(shell)
		for view: GeometryInstance3D in shell.find_children("*", "GeometryInstance3D", true, false):
			view.visibility_range_end = 0.0 if range_off else float(rows[i][0])
			view.visibility_range_end_margin = float(rows[i][1])
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if not cast_shadows:
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		print("W12_DC_LAYER ", subject, " ", key, " end=", rows[i][0], " margin=", rows[i][1])
		layers.append(shell)
	return layers


func _detail(cam: Camera3D, fresh: Node3D, layers: Array[Node3D], ref: Image, out: String, tag: String, mode: String, subject: String) -> void:
	var n := layers.size()
	var views_map: Dictionary = get("VIEWS")
	var view: Dictionary = views_map[subject]
	var hero: Array = view["hero"]
	var arena: Array = view["arena"]
	if mode == "ranges":
		var target: Vector3 = fresh.position + hero[1]
		var dir: Vector3 = (hero[0] - hero[1]).normalized()
		var range_map: Dictionary = get("RANGE_DISTANCES")
		var fade_map: Dictionary = get("FADE_DISTANCES")
		var toggle_map: Dictionary = get("TOGGLE_DISTANCE")
		var fade2_val = get("FADE2_DISTANCES")
		var fade2_map: Dictionary = fade2_val if fade2_val is Dictionary else {}
		var distances: Array = range_map[subject]
		var frames: Array = []
		var fades: Array = []
		for d: float in fade_map.get(subject, []):
			for k in [n, 0]:
				_show(layers, k)
				var shot_name := "%s_fade_%s_%dm" % [tag, "full" if k == n else "base", int(d)]
				var img: Image = await _shot(cam, target + dir * d, target, out.path_join(shot_name + ".png"))
				_bbox(cam, fresh, layers, shot_name)
				if k == n:
					fades.append(img)
		for d: float in fade2_map.get(subject, []):
			for k in [n, n - 1]:
				_show(layers, k)
				var shot_name := "%s_fade2_%s_%dm" % [tag, "full" if k == n else "minus", int(d)]
				await _shot(cam, target + dir * d, target, out.path_join(shot_name + ".png"))
				_bbox(cam, fresh, layers, shot_name)
		_show(layers, n)
		for d: float in distances:
			var shot_name := "%s_range_full_%dm" % [tag, int(d)]
			frames.append(await _shot(cam, target + dir * d, target, out.path_join(shot_name + ".png")))
			_bbox(cam, fresh, layers, shot_name)
		var far: float = distances[distances.size() - 1]
		_show(layers, 0)
		frames.append(await _shot(cam, target + dir * far, target, out.path_join("%s_range_base_%dm.png" % [tag, int(far)])))
		_bbox(cam, fresh, layers, "%s_range_base_%dm" % [tag, int(far)])
		var mid: float = toggle_map[subject]
		_show(layers, n)
		await _shot(cam, target + dir * mid, target, out.path_join("%s_toggle_full_%dm" % [tag, int(mid)]))
		_bbox(cam, fresh, layers, "%s_toggle_full_%dm" % [tag, int(mid)])
		for i in n:
			_show(layers, n)
			layers[i].visible = false
			var shot_name := "%s_range_no_d%d_%dm" % [tag, i + 1, int(mid)]
			await _shot(cam, target + dir * mid, target, out.path_join(shot_name + ".png"))
			_bbox(cam, fresh, layers, shot_name)
		_show(layers, n)
		_sheet(frames, out.path_join("%s_sheet_ranges.png" % tag), 540)
		if not fades.is_empty():
			_sheet(fades, out.path_join("%s_sheet_fade.png" % tag), 540)
		return
	var views := {
		"arena": [arena[0], arena[1]],
		"near": [arena[0] * 0.45 + Vector3(0, 1, 0), arena[1]],
		"hero": [fresh.position + hero[0], fresh.position + hero[1]],
	}
	if view.has("rear"):
		views["rear"] = [fresh.position + view["rear"][0], fresh.position + view["rear"][1]]
	for v: String in views:
		var shots: Array = [ref]
		var counts := [n, n - 1, 0] if n > 1 else [n, 0]
		var names := ["full", "minus", "base"] if n > 1 else ["full", "base"]
		for k in counts.size():
			_show(layers, counts[k])
			shots.append(await _shot(cam, views[v][0], views[v][1], out.path_join("%s_%s_%s.png" % [tag, v, names[k]])))
		_show(layers, n)
		_sheet(shots, out.path_join("%s_sheet_%s.png" % [tag, v]), 540)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := {"out": "", "body": "", "wheel": "", "lens": "", "ref": "", "tag": "ore_cart",
		"subject": _default_subject(), "detail1": "", "detail2": "", "mode": "side"}
	args.merge(_extra_args(), true)
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2 and args.has(kv[0]):
			args[kv[0]] = kv[1]
	var out: String = args["out"]
	var tag: String = args["tag"]
	var subject: String = args["subject"]
	var views_map: Dictionary = get("VIEWS")
	if out == "" or not views_map.has(subject):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var scene_root := Node3D.new()
	get_root().add_child(scene_root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb0b8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.58)
	scene_root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = _sun_rotation(subject)
	sun.shadow_enabled = true
	scene_root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("c6a274")
	ground.material_override = gm
	scene_root.add_child(ground)

	var view: Dictionary = views_map[subject]
	var gap: float = view["gap"]
	var today := Node3D.new()
	today.position = Vector3(-gap, 0, 0)
	scene_root.add_child(today)
	var fresh := Node3D.new()
	fresh.position = Vector3(gap, 0, 0)
	scene_root.add_child(fresh)
	var sockets := _build_subject(subject, today, fresh, args, scene_root, gap)
	if sockets < 0:
		quit(1)
		return
	var layers := _layers(fresh, args, subject)
	if (args["detail1"] != "" or String(args.get("detail1m", "")) != "") and layers.is_empty():
		quit(1)
		return
	if _slots_on_today(subject):
		_slots(today, "today")
	_slots(fresh, subject)
	_after_slots(subject, fresh)
	var balls := _place_balls(subject, scene_root, fresh, gap)

	var ref := Image.load_from_file(args["ref"]) if args["ref"] != "" and FileAccess.file_exists(args["ref"]) else null
	if ref == null or ref.is_empty():
		ref = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var cam := Camera3D.new()
	cam.fov = 60.0
	scene_root.add_child(cam)
	cam.current = true
	if not layers.is_empty():
		await _detail(cam, fresh, layers, ref, out, tag, args["mode"], subject)
		print("W12_RC_SIDE ", subject, " ", tag, " sockets=", sockets, " layers=", layers.size(), " ball_radius=", Tuning.RADIUS)
		quit(0)
		return
	var arena_cam: Array = view["arena"]
	var hero: Array = view["hero"]
	var arena: Image = await _shot(cam, arena_cam[0], arena_cam[1], out.path_join("%s_arena.png" % tag))
	var near: Image = await _shot(cam, arena_cam[0] * 0.45 + Vector3(0, 1, 0), arena_cam[1], out.path_join("%s_near.png" % tag))
	var hero_new: Image = await _shot(cam, fresh.position + hero[0], fresh.position + hero[1], out.path_join("%s_hero_new.png" % tag))
	var hero_today: Image = await _shot(cam, today.position + hero[0], today.position + hero[1], out.path_join("%s_hero_today.png" % tag))
	var heroes := [ref, hero_new, hero_today]
	if view.has("rear"):
		var rear: Array = view["rear"]
		var rear_new: Image = await _shot(cam, fresh.position + rear[0], fresh.position + rear[1], out.path_join("%s_rear_new.png" % tag))
		var rear_today: Image = await _shot(cam, today.position + rear[0], today.position + rear[1], out.path_join("%s_rear_today.png" % tag))
		_sheet([ref, rear_new, rear_today], out.path_join("%s_sheet_rear.png" % tag), 540)
	await _extra_side_shots(subject, cam, today, fresh, ref, heroes, balls, view, out, tag)
	_sheet([ref, arena], out.path_join("%s_sheet_arena.png" % tag), 540)
	_sheet([ref, near], out.path_join("%s_sheet_near.png" % tag), 540)
	_sheet(heroes, out.path_join("%s_sheet_hero.png" % tag), 540)
	print("W12_RC_SIDE ", subject, " ", tag, " sockets=", sockets, " ball_radius=", Tuning.RADIUS)
	quit(0)
