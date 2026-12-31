extends SceneTree
# smoke: fixed-fps=60
# A plant right before the lens is not drawn, and from 3 m on nothing about it changes. Headless this looks at what
# every plant is painted with. Drawn, it compares each plant with and without the rule.
# PLANT --plant=bare -> [The shared rule fades a plant at the lens]: the rule is taken out

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Flora := preload("res://src/world/flora.gd")
const LitterKits := preload("res://src/presentation/litter_kits.gd")
const SHARED := "res://assets/shaders/flora.gdshaderinc"
const LENS := "res://assets/shaders/plant_lens.gdshaderinc"
const RULE := "smoothstep(PLANT_LENS_M.x, PLANT_LENS_M.y, length(eye))"
const REEDS := preload("res://assets/park/spillway_rosette.tres")
const BANK := "res://assets/models/park/spillway_apron_banks.glb"
const SKY := Color(1.0, 0.0, 1.0)

var _t := T.new("flora_lens_test")
var _bare := {}
var _room: SubViewport
var _view: Camera3D
var _plant: MeshInstance3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rule: String = (load(LENS) as ShaderInclude).code
	if T.plant_active("--plant=bare"):
		rule = rule.replace(RULE, "1.0")
	_t.check("The shared rule fades a plant at the lens", rule.contains(RULE))
	_t.check("It leaves the shadow alone", rule.contains("if (shadow) {\n\t\treturn false;"))
	_t.check("Planted and loose plants follow it", (load(SHARED) as ShaderInclude).code.contains("|| plant_in_the_way(eye, view, pixel, shadow)"))
	_t.check("So do the reeds of the banks", REEDS.shader.code.contains(LENS) and REEDS.shader.code.contains("if (plant_in_the_way(VERTEX, VIEW_MATRIX, FRAGCOORD.xy, IN_SHADOW_PASS)) {\n\t\tdiscard;"))
	var meshes := {}
	for species: String in Flora.Rows.SPECIES:
		meshes[species] = Flora.plant_mesh(species, 0)
	for world: int in LitterKits.WORLDS:
		for id: String in LitterKits.WORLDS[world].tufts:
			meshes["loose " + id] = LitterKits.load_mesh(id)
	var other := []
	for who: String in meshes:
		for i in meshes[who].get_surface_count():
			var paint := meshes[who].surface_get_material(i) as ShaderMaterial
			if paint == null or not paint.shader.code.contains(SHARED) or not paint.shader.code.contains("plant_hidden(VERTEX, VIEW_MATRIX, FRAGCOORD.xy, IN_SHADOW_PASS)"):
				other.append(who)
	_t.check("All %d plants, planted and loose, are painted by it" % meshes.size(), other.is_empty() and meshes.size() > 10, str(other))
	if AppShell.headless():
		print("headless: the plants themselves are not drawn")
	else:
		await _draw(meshes)
	quit(_t.verdict())


func _draw(meshes: Dictionary) -> void:
	_room = SubViewport.new()
	_room.own_world_3d = true
	_room.size = Vector2i(480, 270)
	_room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_room)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = SKY
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color.WHITE
	_room.add_child(air)
	_view = Camera3D.new()
	_view.near = 0.05
	_room.add_child(_view)
	_view.make_current()
	_plant = MeshInstance3D.new()
	_room.add_child(_plant)
	for who: String in ["loose w1_bunchgrass_a", "loose w1_sagebrush_a", "pine", "cottonwood", "juniper", "fern"]:
		_wear(meshes[who])
		var box: AABB = meshes[who].get_aabb()
		var out := maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
		# Level with the thick of a low plant, at a trunk's height for a tree.
		var high := minf(box.end.y * 0.5, 1.2)
		var near := await _pair(Vector3(0.0, high, 1.0))
		_t.check("%s at 1 m: it no longer fills the picture" % who, near[0] > 0.03 and near[1] < near[0] * 0.75, "covers %.0f %%, without the rule %.0f %%" % [near[1] * 100.0, near[0] * 100.0])
		var far := await _pair(Vector3(0.0, high, out + 3.1))
		_t.check("%s from 3 m on: the same picture to the last dot" % who, far[0] > 0.0 and far[2] == 0, "%d dots differ, covers %.1f %%" % [far[2], far[0] * 100.0])
	await _reeds()
	await _shadow(meshes["loose w1_bunchgrass_a"])
	_room.queue_free()


# The bank is one long mesh, so it is looked at from beside one of its leaves.
func _reeds() -> void:
	# The wind would move the leaves between two pictures.
	RenderingServer.global_shader_parameter_set("water_flow_scale", 0.0)
	var packed: PackedScene = load(BANK)
	var bank := packed.instantiate()
	var part: MeshInstance3D = bank.find_children("*", "MeshInstance3D", true, false)[0]
	var leaves := ArrayMesh.new()
	for i in part.mesh.get_surface_count():
		if part.mesh.surface_get_material(i).resource_name == "SeepGarden":
			leaves.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.mesh.surface_get_arrays(i))
			leaves.surface_set_material(0, REEDS)
	bank.free()
	_wear(leaves)
	var lines := leaves.surface_get_arrays(0)
	var grown := PackedVector3Array()
	for i in lines[Mesh.ARRAY_VERTEX].size():
		if lines[Mesh.ARRAY_COLOR][i].a > 0.5 and lines[Mesh.ARRAY_TEX_UV][i].x < 1.5:
			grown.append(lines[Mesh.ARRAY_VERTEX][i])
	# One metre before the thickest tuft, and from outside the whole bank.
	var thick := grown[0]
	var most := 0
	var edge := -INF
	for i in range(0, grown.size(), 16):
		var count := 0
		for at in grown:
			count += int(at.distance_squared_to(grown[i]) < 0.36)
		if count > most:
			most = count
			thick = grown[i]
	for at in grown:
		if absf(at.x - thick.x) < 8.0:
			edge = maxf(edge, at.z)
	var near := await _pair(thick + Vector3(0.0, 0.0, 1.0))
	_t.check("the reeds at 1 m: they no longer fill the picture", near[0] > 0.03 and near[1] < near[0] * 0.75, "cover %.0f %%, without the rule %.0f %%" % [near[1] * 100.0, near[0] * 100.0])
	var far := await _pair(Vector3(thick.x, thick.y, edge + 3.1))
	_t.check("the reeds from 3 m on: the same picture to the last dot", far[0] > 0.0 and far[2] == 0, "%d dots differ, cover %.1f %%" % [far[2], far[0] * 100.0])


# Share covered without the rule, share covered with it, dots that differ.
func _pair(from: Vector3) -> Array:
	_view.position = from
	_view.rotation = Vector3.ZERO
	_rule(false)
	var bare := await _shot()
	_rule(not T.plant_active("--plant=bare"))
	var now := await _shot()
	var covered := [0, 0, 0]
	for y in bare.get_height():
		for x in bare.get_width():
			var a := bare.get_pixel(x, y)
			var b := now.get_pixel(x, y)
			covered[0] += int(not _is_sky(a))
			covered[1] += int(not _is_sky(b))
			covered[2] += int(a != b)
	var all := float(bare.get_width() * bare.get_height())
	return [covered[0] / all, covered[1] / all, covered[2]]


# The tuft is nearer than the rule draws, so all that is left of it is its shadow on the ground.
func _shadow(mesh: Mesh) -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(8.0, 8.0)
	_room.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.8, 0.6, 0.0)
	_room.add_child(sun)
	_wear(mesh)
	_plant.scale = Vector3.ONE * 0.6
	_rule(true)
	_view.position = Vector3(0.0, 0.55, 0.45)
	_view.rotation = Vector3(-0.9, 0.0, 0.0)
	_plant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var with := await _shot()
	_plant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var without := await _shot()
	var darker := 0
	for y in with.get_height():
		for x in with.get_width():
			darker += int(with.get_pixel(x, y).get_luminance() < without.get_pixel(x, y).get_luminance() - 0.05)
	_t.check("A plant that is not drawn still throws its shadow", darker > 200, "%d dots of shade" % darker)


# The plant stands still, so that two pictures of it can be compared.
func _wear(mesh: Mesh) -> void:
	_plant.mesh = mesh
	for i in mesh.get_surface_count():
		var paint := (mesh.surface_get_material(i) as ShaderMaterial).duplicate() as ShaderMaterial
		for wind: String in ["sway", "flutter", "bend"]:
			paint.set_shader_parameter(wind, 0.0)
		paint.set_meta("whole", paint.shader)
		_plant.set_surface_override_material(i, paint)


func _rule(on: bool) -> void:
	for i in _plant.get_surface_override_material_count():
		var paint := _plant.get_surface_override_material(i) as ShaderMaterial
		var whole: Shader = paint.get_meta("whole")
		if not _bare.has(whole):
			var bare := Shader.new()
			var lens := "#include \"%s\"" % LENS
			bare.code = whole.code.replace("#include \"%s\"" % SHARED, (load(SHARED) as ShaderInclude).code)
			bare.code = bare.code.replace(lens, (load(LENS) as ShaderInclude).code.replace(RULE, "1.0"))
			_bare[whole] = bare
		paint.shader = whole if on else _bare[whole]


func _shot() -> Image:
	for i in 3:
		await process_frame
	return _room.get_texture().get_image()


func _is_sky(dot: Color) -> bool:
	return dot.r > 0.9 and dot.g < 0.1 and dot.b > 0.9
