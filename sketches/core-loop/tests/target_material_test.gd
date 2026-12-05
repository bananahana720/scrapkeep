extends SceneTree

const Game := preload("res://src/game.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")
const Capture := preload("res://tools/target_capture.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("target_material_test")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_t.check("source scan rejects signed and exponential colour literals", not _colour_source_valid("ALBEDO = vec3(-0.1, 1e-2, 0.5);"))
	_t.check("source scan permits uniform defaults", _colour_source_valid("uniform vec4 base : source_color = vec4(1.0);"))
	_t.check("target shaders contain no colour literals outside uniform defaults", _shader_colour_scan())
	var kit := (load("res://assets/models/world_one/clutter_kit.glb") as PackedScene).instantiate()
	var kit_ok := true
	var kit_surfaces := 0
	for view: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			var original := view.mesh.surface_get_material(surface)
			var copy := PaletteMaterials.target_clutter_material(original)
			kit_surfaces += 1
			kit_ok = kit_ok and copy != original and copy == PaletteMaterials.target_clutter_material(original) \
				and copy.shader.resource_path == "res://src/presentation/clutter.gdshader" \
				and copy.get_shader_parameter("albedo") == (original as StandardMaterial3D).albedo_color \
				and copy.resource_name == original.resource_name \
				and copy.shader.get_shader_uniform_list().any(func(row): return row.name == "protected_rects")
	_t.check("target clutter material is the clutter shader with the slot's albedo and protection, keeps its slot name and leaves the kit's own resources alone: " + str(kit_surfaces) + " surfaces", kit_ok and kit_surfaces >= 10)
	kit.free()
	Preset.apply("high")
	var game := Game.new()
	game.test_mode = true
	game.table = "default"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	game.ctx.spawner.spawn_enemy("chaser", game.ctx.terrain.drop_point(-70, -90, 1.2))
	for i in 120:
		await physics_frame
	paused = true
	Preset.apply("low")
	var views := game.find_children("*", "MeshInstance3D", true, false)
	var before := []
	var surface_count := 0
	for view: MeshInstance3D in views:
		if view.mesh == null:
			continue
		var materials := []
		var material_values := []
		for i in view.mesh.get_surface_count():
			var material := view.get_active_material(i)
			materials.append(material)
			material_values.append(_values(material))
			surface_count += 1
		before.append({"view": view, "mesh": view.mesh, "cast_shadow": view.cast_shadow,
			"materials": materials, "values": material_values})
	_t.check("low keeps every active material and its values", Preset.apply("low") and _matches(before))
	_t.check("target applies to the built game", Preset.apply("target"))
	var roles := {"ground": 0, "rock": 0, "dam": 0}
	for binding in Preset._materials:
		var view := binding.view.get_ref() as MeshInstance3D
		if view == null:
			continue
		for i in view.mesh.get_surface_count():
			var material := view.get_active_material(i) as ShaderMaterial
			var slot_role: bool = binding.role in ["ground", "rock"]
			var expected_name: String = binding.role if slot_role else "target_" + binding.role
			_t.check("target binds " + binding.role + " on " + str(view.name), material != null and material.resource_name == expected_name)
			if material != null:
				if slot_role:
					_t.check("w12 VX-SURF: shipped " + binding.role + " is the sandstone slot material", material.shader.resource_path == "res://src/presentation/sandstone.gdshader" and material == PaletteMaterials.slot_material(binding.role))
					_t.check("w12 VX-SURF: " + binding.role + " slot carries its cliff flag and the strata map", material.get_shader_parameter("cliff_only") == (binding.role == "rock") and material.get_shader_parameter("strata_map") != null)
				else:
					_t.check("target base uniform matches high palette/source colour for " + binding.role, material.get_shader_parameter("base_color") == binding.originals[i].albedo_color)
					_t.check("dam keeps high source map and its rust hue", material.get_shader_parameter("base_map") == binding.originals[i].albedo_texture)
					_t.check("target detail and relief enabled", material.get_shader_parameter("detail_enabled") == true and material.get_shader_parameter("relief_enabled") == true)
					var parameters := material.shader.get_shader_uniform_list()
					_t.check("engine parses target shader uniforms and include", parameters.any(func(p): return p.name == "detail_enabled"))
				roles[binding.role] += 1
	var built := 0
	for i in game.ctx.terrain.maps.size():
		if game.ctx.terrain.is_built(i + 1):
			built += 1
	_t.check("every built alpha terrain ground (%d built, %s), rock and merged/imported dam surfaces use target materials" % [built, roles],
		built >= 2 and roles.ground == built and roles.rock >= 1 and roles.dam >= 4)
	for row in before:
		_t.check("target keeps mesh and shadow-caster state for " + str(row.view.name), row.view.mesh == row.mesh and row.view.cast_shadow == row.cast_shadow)
		if not Preset._materials.any(func(binding): return binding.view.get_ref() == row.view):
			_t.check("target keeps actor, prop and effect materials for " + str(row.view.name), _matches([row]))
	var bound := []
	for binding in Preset._materials:
		var view := binding.view.get_ref() as MeshInstance3D
		if view != null:
			bound.append([view, view.get_active_material(0)])
	_t.check("shipped high binds the same surfaces as target", Preset.apply("high") and bound.all(func(row): return row[0].get_active_material(0) == row[1]))
	_t.check("high to low restores every original material resource and value", Preset.apply("low") and _matches(before))
	_t.check("target to low restores every original material resource and value", Preset.apply("target") and Preset.apply("low") and _matches(before))
	_t.check("repeated target preserves original material bindings", Preset.apply("target") and Preset.apply("target") and Preset.apply("high") and Preset.apply("low") and _matches(before))
	_t.check("established ground construction remains original", PaletteMaterials.ground_material().shader.resource_path == "res://src/presentation/sandstone.gdshader")
	var layer := CanvasLayer.new()
	var label := WorldPrompt.new()
	var spatial := Label3D.new()
	root.add_child(layer)
	root.add_child(label)
	root.add_child(spatial)
	label.visible = true
	Capture.hide_labels(root)
	_t.check("capture hides standalone WorldPrompt, HUD layers and Label3D", not layer.visible and layer.process_mode == Node.PROCESS_MODE_DISABLED and not label.visible and not spatial.visible)
	var samples: Array[float] = []
	for i in 240:
		samples.append(float(240 - i))
	var summary := Capture._summary(samples)
	_t.check("render-time summary uses median and nearest-rank p95 over 240 samples", summary.sample_count == 240 and summary.median_ms == 120.5 and summary.p95_ms == 228.0)
	var unavailable := Capture._summary([0.0, 0.0])
	_t.check("zero engine timestamps are marked unavailable", not unavailable.available)
	layer.free()
	label.free()
	spatial.free()
	game.free()
	Preset.apply("high")
	print("Checked ", before.size(), " mesh instances and ", surface_count, " active material slots")
	quit(_t.verdict())

func _values(material: Material) -> Dictionary:
	var values := {}
	if material == null:
		return values
	for property in material.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE:
			values[property.name] = material.get(property.name)
	return values

func _matches(before: Array) -> bool:
	for row in before:
		var view: MeshInstance3D = row.view
		if view.mesh != row.mesh:
			return false
		for i in row.materials.size():
			var material := view.get_active_material(i)
			if material != row.materials[i] or _values(material) != row.values[i]:
				return false
	return true


func _shader_colour_scan() -> bool:
	for file in DirAccess.get_files_at("res://assets/shaders"):
		if not file.begins_with("target_") or not (file.ends_with(".gdshader") or file.ends_with(".gdshaderinc")):
			continue
		if not _colour_source_valid(FileAccess.get_file_as_string("res://assets/shaders/" + file)):
			print("Colour literal outside uniform: ", file)
			return false
	return true

func _colour_source_valid(source: String) -> bool:
	var vector := RegEx.new()
	vector.compile("vec[34]\\([^)]*\\)")
	for line in source.split("\n"):
		var code := line.split("//")[0].strip_edges()
		for match in vector.search_all(code):
			var body: String = match.get_string().split("(")[1].trim_suffix(")")
			var numeric := true
			for token in body.split(","):
				numeric = numeric and token.strip_edges().is_valid_float()
			if numeric and not (code.begins_with("uniform ") and code.contains("=")):
				return false
	return true
