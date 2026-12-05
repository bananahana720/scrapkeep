extends SceneTree

const Game := preload("res://src/game.gd")
const Field := preload("res://src/build/scrap_field.gd")
const Palette := preload("res://src/core/palette.gd")
const GLB := "res://assets/models/world_one/scrap_pickups.glb"
const NAMES := ["BentPlate", "GearSegment", "PipeStub", "BoltCluster"]
const COG := "Cog"
const PanelShell := preload("res://src/build/panel_shell.gd")
const LOGIC_SHA := "76454afb6bbaf0444d5a8d9e15300656005df4d89a0e3a68b98b3ba97af8e45e"
const T := preload("res://tests/support/t.gd")

var _t := T.new("scrap_pickup_asset_test")
var game
var asset_meshes := {}


func _initialize() -> void:
	_run.call_deferred()


func _asset() -> void:
	var packed := load(GLB) as PackedScene if ResourceLoader.exists(GLB) else null
	_t.check("GLB loads", packed != null)
	if packed == null:
		return
	var scene := packed.instantiate()
	var names: Array[String] = []
	var total_tris := 0
	var total_vertices := 0
	for found in scene.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		names.append(String(part.name))
		_t.check(String(part.name) + " identity origin, opaque vertex colours and prop budget", Field._valid_pickup(part))
		if not part.mesh is ArrayMesh or part.mesh.get_surface_count() != 1:
			continue
		asset_meshes[String(part.name)] = part.mesh
		var arrays := part.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var tris: int = (indices.size() if indices != null else vs.size()) / 3
		_t.check(String(part.name) + " independent 270 T / 610 V / 1 D cap", tris > 12 and tris <= 270 and vs.size() <= 610)
		var colors = arrays[Mesh.ARRAY_COLOR]
		_t.check(String(part.name) + " exported colour attribute", colors != null and colors.size() == vs.size())
		total_tris += tris
		total_vertices += vs.size()
		print("scrap variant %s: %d T / %d V / 1 D" % [part.name, tris, vs.size()])
	var expected := NAMES.duplicate()
	expected.append(COG)
	expected.sort()
	names.sort()
	_t.check("exact four variant names and the cog", names == expected)
	_t.check("aggregate five-prop budget", total_tris <= 1350 and total_vertices <= 3050)
	_t.check("GLB contains no physics bodies", scene.find_children("*", "CollisionObject3D", true, false).is_empty())
	_t.check("GLB contains no collision shapes", scene.find_children("*", "CollisionShape3D", true, false).is_empty())
	print("scrap kit: %d T / %d V / %d D" % [total_tris, total_vertices, names.size()])
	scene.free()


func _draws(field, recovery := false) -> Dictionary:
	var variants := {}
	for item in field._items:
		if field._cogs.has(item):
			continue
		var variant: String = item.get_meta("scrap_variant", "")
		_t.check("real spawn has a named GLB variant, never a fallback box", NAMES.has(variant))
		_t.check("real spawn draws GLB geometry", item.mesh is ArrayMesh and not item.mesh is PrimitiveMesh)
		var material := item.material_override as ShaderMaterial
		_t.check("real spawn enables opaque vertex-colour albedo", material != null and material.shader.resource_path == "res://assets/shaders/pickup.gdshader"
			and material.shader.code.contains("ALBEDO = COLOR.rgb;")
			and not material.shader.code.contains("ALPHA"))
		if material != null:
			var color := Palette.AMBER if recovery else Palette.ARC
			_t.check("palette glow confined to bounded rim", material.resource_name == "field" and material.get_shader_parameter("glow_color") == color
				and is_equal_approx(material.get_shader_parameter("face_energy"), 0.06)
				and is_equal_approx(material.get_shader_parameter("rim_energy"), 1.25)
				and is_equal_approx(material.get_shader_parameter("emission_ceiling"), 1.35))
		_t.check("no pickup physics bodies", item.find_children("*", "CollisionObject3D", true, false).is_empty())
		if not asset_meshes.has(variant):
			continue
		var asset: Mesh = asset_meshes[variant]
		if not recovery:
			_t.check("real spawn uses exact imported shared mesh", item.mesh == asset)
		else:
			_t.check("recovery retains 1.4 / 0.8 size ratio", item.mesh.get_aabb().size.is_equal_approx(asset.get_aabb().size * 1.75))
			var original := asset.surface_get_arrays(0)
			var enlarged: Array = item.mesh.surface_get_arrays(0)
			_t.check("recovery retains GLB topology and vertex colours", enlarged[Mesh.ARRAY_INDEX] == original[Mesh.ARRAY_INDEX]
				and enlarged[Mesh.ARRAY_COLOR] == original[Mesh.ARRAY_COLOR])
			var original_vertices: PackedVector3Array = original[Mesh.ARRAY_VERTEX]
			var enlarged_vertices: PackedVector3Array = enlarged[Mesh.ARRAY_VERTEX]
			_t.check("recovery retains GLB vertex count", original_vertices.size() == enlarged_vertices.size())
			if original_vertices.size() == enlarged_vertices.size():
				var bad := -1
				for i in original_vertices.size():
					if not enlarged_vertices[i].is_equal_approx(original_vertices[i] * 1.75):
						bad = i
						break
				_t.check("recovery draws enlarged GLB vertices", bad < 0 and not original_vertices.is_empty(), "first failing vertex %d" % bad if bad >= 0 else "")
		if variants.has(variant):
			_t.check("instances share variant mesh", variants[variant] == item.mesh)
		variants[variant] = item.mesh
	return variants


func _cogs_and_panels(field) -> void:
	field.clear()
	field.drop_cogs(Vector3.ZERO, 5)
	_t.check("cog count and value unchanged", field.cog_count() == 5 and field.cog_value() == 5)
	for item in field._items:
		_t.check("a cog draws the kit's Cog mesh", item.mesh == asset_meshes.get(COG))
		_t.check("a cog is no primitive", not item.mesh is PrimitiveMesh)
		var material := item.material_override as ShaderMaterial
		_t.check("a cog glows bone, not brass", material != null and material.get_shader_parameter("glow_color") == Palette.SAND)
	field.clear()
	field.drop_panel(Vector3.ZERO, "fin_plate")
	field.drop_panel(Vector3(4, 0, 0), "no_such_panel", false, true)
	_t.check("panel and cache counts unchanged", field.panel_count() == 2 and field.cache_count() == 1)
	for item in field._items:
		_t.check("a dropped panel draws its kit plate with its own materials", not item.mesh is PrimitiveMesh and item.material_override == null)
	var fin: Mesh = field._items[0].mesh
	var source := PanelShell.plate_mesh("fin")
	_t.check("the fin plate, GROUND_PLATE times larger", fin.get_surface_count() == source.get_surface_count()
		and fin.get_aabb().size.is_equal_approx(source.get_aabb().size * Field.GROUND_PLATE))
	_t.check("an unknown panel lies down as the tile plate", field._items[1].mesh == Field.ground_plate("hull_tile"))
	field.clear()


func _run() -> void:
	_asset()
	game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var field = game.ctx.build.scrap
	_t.check("real Build.setup field path", field.get_parent() == game and field.name == "Scrap")
	var stage_rng := RandomNumberGenerator.new()
	stage_rng.seed = 18421
	for stage in range(1, 7):
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		field.drop(Vector3.ZERO, 4, stage_rng)
		_t.check("stage %d real enemy-drop path spawns scrap" % stage, field.count() >= 4)
		_draws(field)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 76183
	field.lay_out(game.ctx.terrain, game.ctx.terrain.scrap_lines(1), 1.0, rng)
	var first: Array = []
	for item in field._items:
		first.append([item.position, item.get_meta("scrap_variant", "cog")])
	rng.seed = 76183
	field.lay_out(game.ctx.terrain, game.ctx.terrain.scrap_lines(1), 1.0, rng)
	var second: Array = []
	for item in field._items:
		second.append([item.position, item.get_meta("scrap_variant", "cog")])
	_t.check("retry retains seeded positions and variants", first == second)
	field.clear()
	var state: int = rng.state
	for i in 200:
		field._add(Vector3(i * 1.37, 1.4, i * .41))
	var variants := _draws(field)
	_t.check("200 real pickups share four meshes", variants.size() == 4 and field.count() == 200)
	_t.check("visual spawn consumes no RNG", rng.state == state)
	print("scrap 200 pickups: 200 base-pass draws / %d shared meshes / 1 shared material" % variants.size())
	field.clear()
	field.drop_line(Vector3.ZERO, Vector3.FORWARD, 40.0, 10, rng)
	_t.check("drop_line value/count unchanged", field.count() == 10)
	_draws(field)
	field.drop(Vector3.ONE, 3, rng)
	_t.check("enemy drop value/count unchanged", field.count() == 13)
	_draws(field)
	field.clear()
	field.drop_recovery(null, Vector3.ZERO, Vector3.FORWARD, 19, 6, rng)
	_t.check("recovery count and value unchanged", field.recovery_count() == 6 and field.recovery_value() == 19)
	_draws(field, true)
	field.step(Vector3(1000, 0, 1000), 0.0, .1)
	_draws(field, true)
	_cogs_and_panels(field)
	var source := FileAccess.get_file_as_string("res://src/build/scrap_field.gd")
	var start := source.find("func lay_out(")
	var end := source.find("func _add(at:")
	_t.check("all layout, magnet, collection, value, timing, spin and seeded gameplay source unchanged",
		start >= 0 and end > start and source.substr(start, end - start).sha256_text() == LOGIC_SHA)
	game.free()
	quit(_t.verdict())
