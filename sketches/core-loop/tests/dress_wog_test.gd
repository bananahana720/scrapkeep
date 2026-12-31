extends "res://tests/dress_material_test.gd"
# guards: src/world/contraptions.gd step_sightline_motion begin
# guards: src/world/hoop_fade.gd _compute_alpha

const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const Reach := preload("res://src/world/map_reach.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const RisingAir := preload("res://src/world/rising_air.gdshader")
const SteelRope := preload("res://src/world/steel_rope.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
# 9d13fc6fe / 8d9e1e9e6 added convex grapple targets for the Reach cable, wall and valve.
# 49fd9ae2f isolates them from the ball. All prior rows survive, with shifted child indices.
const PHYSICS_BASELINE := "res://tests/fixtures/dress_wog_physics.json"


func _boot() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	for tick in 600:
		if game.flow != null:
			break
		await physics_frame
	_require(game.flow != null, "game initializes")
	if game.flow != null:
		game.process_mode = Node.PROCESS_MODE_DISABLED
		game.ctx.calm = true
		game.flow.press_start()
		game.flow.choose_class(0)


func _run() -> void:
	await _boot()
	var physics := []
	if game.flow != null:
		for stage in [1, 2]:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
			await process_frame
			var stage_root: Node3D = game.ctx.terrain.geometry_root(stage)
			_require(stage_root != null and stage_root.visible, "Stage%d is built and visible" % stage)
			var counts := _counts(stage_root, stage)
			_require(counts.meshes > 0 and counts.greybox == 0 and counts.white == 0,
				"Stage%d has no material offenders: %s" % [stage, counts])
			_snapshot(stage_root, "Stage%d" % stage, physics)
			_signals(stage_root, stage)
			if stage == 2:
				game.world.contraptions[2].reset()
				counts = _counts(stage_root, stage)
				_require(counts.greybox == 0 and counts.white == 0, "reset cache walls stay dressed")
		if OS.get_environment("WOG_RECORD_BASELINE") == "1":
			var file := FileAccess.open(PHYSICS_BASELINE, FileAccess.WRITE)
			file.store_string(JSON.stringify(physics, "\t") + "\n")
		else:
			var expected = JSON.parse_string(FileAccess.get_file_as_string(PHYSICS_BASELINE))
			_require(expected is Array and not expected.is_empty(), "original physics fixture exists")
			_require(JSON.parse_string(JSON.stringify(physics)) == expected, "ordered bodies, shapes, layers and transforms match the reviewed fixture")
		print("wog physics: %d ordered collision nodes inspected" % physics.size())
	_require(error_log.errors == 0, "no engine or script errors")
	game.free()
	OS.remove_logger(error_log)
	print("dress_wog_test: " + ("PASS" if failures.is_empty() else "FAIL"))
	quit(0 if failures.is_empty() else 1)


func _counts(stage_root: Node3D, stage: int) -> Dictionary:
	var counts := {"white": 0, "greybox": 0, "striped": 0, "solid_box": 0, "meshes": 0, "surfaces": 0}
	_walk(stage_root, "wog/%d" % stage, counts)
	print("wog Stage%d: white=%d greybox=%d meshes=%d surfaces=%d" % [stage, counts.white, counts.greybox, counts.meshes, counts.surfaces])
	return counts


func _finish(view: MeshInstance3D, role: String, color: Color, second: Color, emission := 0.0) -> void:
	var mat := view.material_override as ShaderMaterial
	_require(mat != null, "%s has a dressed material" % role)
	if mat == null:
		return
	_require(mat.get_shader_parameter("base_color") == color, "%s keeps authored colour %s" % [role, color.to_html()])
	if mat.shader.resource_path == Scenery.prop_shader_path:
		_require(mat.get_shader_parameter("secondary_color") == second, role + " keeps its second colour")
		_require(is_equal_approx(float(mat.get_shader_parameter("emission_energy")), emission), role + " keeps its emission")
		_require(mat.shader.get_shader_uniform_list().size() == 5, "Godot parses signal finish uniforms")


func _check_ring(view: MeshInstance3D, anchor: Vector3) -> void:
	var ring := view.find_parent("grapple_line_ShackleRing") as Node3D
	_require(ring != null and ring.position.is_equal_approx(anchor) and view.is_visible_in_tree(),
		"cable ring is visible at the grapple point")
	var energy := FlashGuard.info(2.1) if FlashGuard.on else 2.1
	var slots := []
	# 07da11545e wraps the Reach shackle ring in ClearViewProps.PAINT so it opens around the ball.
	for surface in view.mesh.get_surface_count():
		var active := view.get_active_material(surface)
		var mat := active as StandardMaterial3D
		var clear := active as ShaderMaterial
		if mat == null and (clear == null or clear.shader != ClearViewProps.PAINT):
			continue
		slots.append(active.resource_name)
		if active.resource_name == "zip_glow":
			var arc_glow := Palette.ARC.lerp(Color.WHITE, 0.25)
			if mat != null:
				_require(mat.emission_enabled and mat.emission == arc_glow
					and is_equal_approx(mat.emission_energy_multiplier, energy), "cable hook keeps arc glow")
			else:
				_require(clear.get_shader_parameter("glow") == arc_glow
					and is_equal_approx(float(clear.get_shader_parameter("energy")), energy), "cable hook keeps arc glow")
		if active.resource_name == "zip_metal":
			if mat != null:
				_require(mat.rim_enabled and is_equal_approx(mat.rim, 0.65), "cable hook keeps metal rim")
			else:
				_require(is_equal_approx(float(clear.get_shader_parameter("rim")), 0.65)
					and is_equal_approx(float(clear.get_shader_parameter("rim_tint")), 0.65), "cable hook keeps metal rim")
	_require(slots.has("zip_glow") and slots.has("zip_metal"), "cable hook has both signal materials")


func _signals(stage_root: Node3D, stage: int) -> void:
	var pylons := 0
	var ancient := 0
	var caps := 0
	var pads := 0
	var shafts := 0
	for view: MeshInstance3D in stage_root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh is BoxMesh and is_equal_approx(view.mesh.size.z, 1.6) and view.get_parent() is StaticBody3D:
			_finish(view, "pylon-biteable face", Palette.VERDIGRIS, Palette.CHARCOAL)
			pylons += 1
		if stage != 2:
			continue
		if view.mesh is BoxMesh and view.mesh.size == Vector3(18, 1, 10):
			_require(view.material_override is StandardMaterial3D and (view.material_override as StandardMaterial3D).albedo_color == Palette.VERDIGRIS,
				"spawn pad is plain verdigris deck")
			pads += 1
		if (view.mesh is BoxMesh and view.mesh.size == Vector3(0.18, 0.06, 8.0)) or view.name == "SpawnSeamGlow":
			_require(view.material_override is StandardMaterial3D and (view.material_override as StandardMaterial3D).albedo_color == Reach.ANCIENT,
				"spawn deck carries the world's ancient-blue seam")
		if (view.mesh is BoxMesh and is_equal_approx(view.mesh.size.x, 0.35)) or (view.mesh is SphereMesh and is_equal_approx(view.mesh.radius, 3.2)):
			_finish(view, "ancient seam or landmark beacon", Palette.ANCIENT, Palette.CHARCOAL, 2.4)
			ancient += 1
		elif view.mesh is ArrayMesh and (view.name.begins_with("PillarSeamGlow") or view.name.begins_with("TowerBeaconCore")):
			var m := view.material_override as StandardMaterial3D
			_require(m != null and m.albedo_color == Palette.ANCIENT and m.emission_enabled and is_equal_approx(m.emission_energy_multiplier, 2.4),
				"crafted ancient seam or landmark beacon keeps ancient emit=2.4")
			ancient += 1
		if view.mesh is SphereMesh and is_equal_approx(view.mesh.radius, 1.4):
			_finish(view, "grapple cap", Palette.AMBER, Palette.CHARCOAL, 1.2)
			caps += 1
		elif view.mesh is ArrayMesh and view.name.begins_with("GrappleCapLens"):
			var m := view.material_override as StandardMaterial3D
			_require(m != null and m.albedo_color == Palette.AMBER and m.emission_enabled and is_equal_approx(m.emission_energy_multiplier, 1.2),
				"crafted grapple cap keeps amber emit=1.2")
			caps += 1
		if view.mesh is CylinderMesh and is_equal_approx(view.mesh.top_radius, 0.9) and view.get_parent() is StaticBody3D:
			_finish(view, "grapple mast", Palette.COPPER, Palette.CHARCOAL)
			shafts += 1
		elif view.mesh is ArrayMesh and view.name == "GrappleMastMesh" and view.get_parent() is StaticBody3D:
			var m := view.material_override as StandardMaterial3D
			_require(m != null and m.albedo_color == Palette.COPPER, "crafted grapple mast keeps copper finish")
			shafts += 1
	_require(pylons == (4 if stage == 1 else 2), "all pylon faces checked")
	print("wog signal Stage%d: %d pylon faces verdigris #365754" % [stage, pylons])
	if stage == 1:
		return
	_require(ancient == 13 and caps == Reach.POSTS.size() and shafts == caps and pads == 1, "all ancient lenses, copper masts, grapple caps and spawn pad checked")
	var lamps := stage_root.find_children("*", "OmniLight3D", true, false)
	_require(lamps.size() == 1 and lamps[0].light_color == Palette.ANCIENT and is_equal_approx(lamps[0].light_energy, 3.0), "landmark's blue light retains its hue and energy")
	var devices = game.world.contraptions[2]
	var grates := 0
	var safety := 0
	var dark_cracks := 0
	var plumes := 0
	var hooks := 0
	var cable_spans := 0
	var wheels := 0
	for view: MeshInstance3D in devices.find_children("*", "MeshInstance3D", true, false):
		var role: String = view.get_meta("spillway_finish", "")
		var std_mat := view.material_override as StandardMaterial3D
		if role == "grate":
			_finish(view, "thermal grate", Palette.COPPER, Palette.CHARCOAL)
			grates += 1
		elif view.mesh is ArrayMesh and std_mat != null and std_mat.resource_name == "craft_thermal_grate":
			_require(std_mat.albedo_color == Palette.COPPER and not view.has_meta("spillway_finish"), "thermal grate keeps copper finish")
			grates += 1
		elif role == "safety":
			_finish(view, "valve stem", Palette.AMBER, Palette.CHARCOAL)
			safety += 1
		elif role == "recess" and view.mesh is BoxMesh:
			_finish(view, "wall crack or valve spoke", Palette.CHARCOAL, Palette.CHARCOAL)
			dark_cracks += 1
		var air := view.material_override as ShaderMaterial
		if air != null and air.shader == RisingAir:
			_require(is_equal_approx(view.mesh.get_aabb().size.y, 40.0), "thermal air rises the full 40 m")
			_require(air.get_shader_parameter("tint").s < 0.1 and air.get_shader_parameter("alpha") <= 0.5,
				"thermal air stays pale and see-through, harmless")
			plumes += 1
		if view.name == &"ShackleRing":
			_check_ring(view, devices.cables[0]["from"])
			hooks += 1
		elif view.mesh is TorusMesh and role == "lens":
			_finish(view, "cable hook", Palette.AMBER, Palette.CHARCOAL, 1.2)
			hooks += 1
		elif view.mesh is ArrayMesh and view.get_node_or_null("GrappleShackle") != null and std_mat != null:
			_require(std_mat.albedo_color == Palette.AMBER and std_mat.emission_enabled and is_equal_approx(std_mat.emission_energy_multiplier, 1.2), "cable hook keeps amber emit=1.2")
			hooks += 1
		var clear_mat := view.material_override as ShaderMaterial
		if view.mesh is CylinderMesh and is_equal_approx(view.mesh.top_radius, 0.18):
			_finish(view, "cable span", Palette.CHARCOAL, Palette.CHARCOAL)
			cable_spans += 1
		elif view.material_override is ShaderMaterial and (view.material_override as ShaderMaterial).shader == SteelRope.SHADER:
			var rmat := view.material_override as ShaderMaterial
			_require(not view.has_meta("spillway_finish"), "steel rope is left untouched by greybox finish")
			for param in ["steel", "groove", "top_wear_col", "far_edge_col"]:
				_require(rmat.get_shader_parameter(param) != Palette.HAZARD, "steel rope %s does not acquire hostile red" % param)
			cable_spans += 1
		elif view.mesh is ArrayMesh and std_mat != null and std_mat.albedo_color == Palette.CHARCOAL and not std_mat.emission_enabled and view.mesh.get_aabb().size.y > 5.0:
			_require(std_mat.albedo_color == Palette.CHARCOAL and not view.has_meta("spillway_finish"), "cable span keeps charcoal finish")
			cable_spans += 1
		# 07da11545e wraps the Reach cable span in ClearViewProps.PAINT so it opens around the ball.
		elif view.mesh is ArrayMesh and clear_mat != null and clear_mat.shader == ClearViewProps.PAINT \
				and clear_mat.get_shader_parameter("paint") == Palette.CHARCOAL \
				and is_equal_approx(float(clear_mat.get_shader_parameter("energy")), 0.0) \
				and view.mesh.get_aabb().size.y > 5.0:
			_require(not view.has_meta("spillway_finish"), "cable span keeps charcoal finish")
			cable_spans += 1
		if view.mesh is TorusMesh and is_equal_approx(view.mesh.outer_radius, 1.9):
			_finish(view, "valve wheel", Palette.RUST, Palette.CHARCOAL)
			wheels += 1
		var mat := view.material_override as ShaderMaterial
		if mat != null:
			_require(mat.get_shader_parameter("base_color") != Palette.HAZARD, "harmless Reach devices do not acquire hostile red")
	var door: StaticBody3D = devices.valves[0].door
	# W1-23: the cache door is the valve door model, whose own ribs the greybox finish leaves alone.
	var door_view := door.get_child(1) as MeshInstance3D
	_require(door_view.name == "ValveDoor" and not door_view.mesh is PrimitiveMesh and not door_view.has_meta("spillway_finish"),
		"cache door is the riveted valve door model, left to its own finish")
	var wall: StaticBody3D = devices.walls[0].body
	# W1-23: the breakable wall is two cracked-cache fracture panels, left to their own finish.
	var wall_views := wall.find_children("CacheWall*", "MeshInstance3D", false, false)
	_require(wall_views.size() == 2 and wall_views.all(func(v): return not v.has_meta("spillway_finish")),
		"breakable wall wears the fracture panel on both faces")
	print("wog device counts: grates=%d safety=%d cracks=%d plumes=%d hooks=%d cable_spans=%d wheels=%d" % [grates, safety, dark_cracks, plumes, hooks, cable_spans, wheels])
	# 2026-10-09 swap-wave 12-F: the valve's torus wheel, amber stem and charcoal spoke are the authored recipe views
	# now (contraptions.gd _build_valve), which the greybox finish skips: wheels 1 -> 0, safety 1 -> 0, cracks 4 -> 3.
	# W1-23: the breakable wall's three crack boxes gave way to its fracture panels' modelled fault line: cracks 3 -> 0.
	_require(grates == 2 and safety == 0 and dark_cracks == 0 and plumes == 2 and hooks == 1 and cable_spans == 1 and wheels == 0, "all Reach contraption signals checked")
	var valve_views: Array = (devices.valves[0]["wheel"] as Node3D).find_children("valve_wheel_*", "MeshInstance3D", false, false)
	_require(valve_views.size() == 2 and valve_views.all(func(v): return v.material_override == null and not v.has_meta("spillway_finish")),
		"the valve wheel is the recipe's two base views, left to their slot materials")
	print("wog signal Stage2: spawn/valve amber #e5a044 + charcoal; 14 grapple caps amber emit=1.2; one cable hook; 13 ancient lenses blue #3d8bff emit=2.4")
	print("wog signal contraptions: 2 copper/charcoal grates; copper shutter; sandstone/verdigris wall; two fracture panels; 2 columns of pale rising air; no hostile red")


# The path counts only children that hold collision, so a drawn node more or less beside them changes nothing.
func _snapshot(node: Node, at: String, rows: Array) -> void:
	if node is CollisionObject3D or node is CollisionShape3D:
		var row := {"path": at, "type": node.get_class(), "transform": var_to_str(node.transform)}
		if node is CollisionObject3D:
			row["layer"] = node.collision_layer
			row["mask"] = node.collision_mask
		if node is CollisionShape3D:
			row["disabled"] = node.disabled
			row["shape"] = node.shape.get_class()
			row["vertices"] = str(hash(node.shape.get_debug_mesh().get_faces()))
		rows.append(row)
	var place := 0
	for child in node.get_children():
		var before := rows.size()
		_snapshot(child, at + "/" + str(place), rows)
		if rows.size() > before:
			place += 1
