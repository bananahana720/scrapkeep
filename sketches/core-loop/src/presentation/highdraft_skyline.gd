extends RefCounted

const WorldSurface := preload("res://src/presentation/world_surface.gd")
const SANDSTONE := preload("res://assets/materials/highdraft/wind_mesa.gdshader")
const CUMULUS := preload("res://assets/materials/highdraft/wind_bank.gdshader")
const WINDWORK := preload("res://assets/materials/highdraft/wind_fleet.gdshader")
const STRATA := "res://assets/textures/sandstone-strata.webp"
const CLOUDS := "res://assets/textures/highdraft_clouds.png"
const ROCK_DIR := "res://assets/models/highdraft/"

# Standing jointed sandstone formations rising out of the cloud sea.
# Every row is: [foot_point, uniform_scale (0.8..1.25), yaw_deg, variant].
# Feet sit below cloud level so no stone ever floats.
const MESAS := [
	[Vector3(395, 58, -325), 1.08, 27, "hr_block_a"],
	[Vector3(-345, 58, -195), 1.15, -115, "hr_block_b"],
	[Vector3(345, 42, -30), 0.96, 192, "hr_block_c"],
	[Vector3(-445, 38, 620), 1.12, 61, "hr_block_a"],
	[Vector3(878, 28, 392), 1.24, 96, "hr_block_b"],
	[Vector3(-913, 24, 638), 1.22, -25, "hr_block_c"],
	[Vector3(-484, 30, 1110), 1.25, 245, "hr_block_a"],
	[Vector3(384, 24, 1200), 1.24, 3, "hr_block_b"],
	[Vector3(525, 22, -1070), 1.25, 164, "hr_block_c"],
	[Vector3(-280, 32, -1230), 1.22, 92, "hr_block_a"],
]
const NEEDLES := [
	[Vector3(-248, 68, -468), 1.06, 30, "hr_group_a"],
	[Vector3(268, 48, -262), 0.88, -66, "hr_pillar_b"],
	[Vector3(-212, 48, 64), 0.96, -10, "hr_pillar_c"],
	[Vector3(625, 34, 80), 1.18, 110, "hr_group_b"],
	[Vector3(-772, 24, -160), 1.22, 180, "hr_group_a"],
	[Vector3(926, 26, -388), 1.24, 36, "hr_group_b"],
	[Vector3(540, 22, 893), 1.20, -140, "hr_pillar_d"],
	[Vector3(-272, 20, 983), 1.18, 86, "hr_group_a"],
	[Vector3(960, 22, 956), 1.25, 48, "hr_group_b"],
	[Vector3(-1149, 20, 228), 1.22, 92, "hr_pillar_b"],
	[Vector3(-820, 20, -624), 1.24, 230, "hr_group_a"],
	[Vector3(152, 22, -1044), 1.16, 87, "hr_pillar_c"],
]
const BANKS := [
	[Vector3(307, 214, -257), 428, 103, 0.90],
	[Vector3(-345, 205, -75), 492, 164, 0.95],
	[Vector3(-377, 270, -243), 221, 37, 0.68],
	[Vector3(412, 206, 53), 474, 125, 0.88],
	[Vector3(275, 161, 237), 378, 91, 0.92],
	[Vector3(-289, 165, 126), 387, 138, 0.95],
	[Vector3(-479, 233, 490), 421, 66, 0.8],
	[Vector3(443, 167, 482), 428, 117, 0.92],
	[Vector3(-181, 154, 715), 667, 175, 0.94],
	[Vector3(265, 145, 810), 703, 197, 0.96],
	[Vector3(45, 72, 1210), 940, 295, 0.98],
	[Vector3(-268, 289, -357), 177, 21, 0.71],
	[Vector3(301, 308, -194), 231, 26, 0.54],
	[Vector3(173, 256, -108), 167, 17, 0.63],
	[Vector3(-486, 373, 501), 434, 99, 0.80],
	[Vector3(787, 286, 890), 520, 176, 0.94],
	[Vector3(-367, 292, 1310), 625, 247, 0.92],
	[Vector3(-994, 315, 346), 675, 177, 0.88],
	[Vector3(197, 193, -309), 237, 97, 0.92],
	[Vector3(-250, 202, -389), 238, 83, 0.89],
]


static func build(parent: Node3D, light: Dictionary, formations: Node, horizon: Node, gusts := PackedVector3Array()) -> ShaderMaterial:
	var has_rocks := ResourceLoader.exists(ROCK_DIR + "hr_pillar_a.glb")
	if has_rocks:
		var meshes := {}
		var flora_sites := {"pines": [], "bushes": [], "grass": []}
		var ledge_cache := {}
		for spec in [["HangingMesas", MESAS, "mesas"], ["WindNeedles", NEEDLES, "needles"]]:
			var group := Node3D.new()
			group.name = spec[0]
			parent.add_child(group)
			var fringe: Array = spec[1] + light.get("spurs", []) if spec[0] == "WindNeedles" else spec[1]
			_place_rocks(group, meshes, fringe, true, flora_sites, ledge_cache)
			_place_rocks(group, meshes, light.get(spec[2], []), false, flora_sites, ledge_cache)
			WorldSurface.dress(group)
		_place_flora(parent, meshes, flora_sites)
	elif formations != null:
		var rock := ShaderMaterial.new()
		rock.shader = SANDSTONE
		rock.set_shader_parameter("strata", load(STRATA))
		rock.set_shader_parameter("skylight", light.shadow)
		rock.set_shader_parameter("sunlight", light.sunlight)
		rock.set_shader_parameter("mist_level", light.get("mist_level", 190.0))
		var far := horizon if horizon != null else formations
		for spec in [["Mesa", "HangingMesas", MESAS, "mesas"], ["Needle", "WindNeedles", NEEDLES, "needles"]]:
			var group := Node3D.new()
			group.name = spec[1]
			parent.add_child(group)
			var distant := far.find_child(spec[0], true, false) as MeshInstance3D
			var fringe: Array = spec[2] + light.get("spurs", []) if spec[0] == "Needle" else spec[2]
			_outcrops(group, distant, rock, fringe, horizon != null)
			_outcrops(group, formations.find_child(spec[0], true, false), rock, light.get(spec[3], []))
	var cloud := ShaderMaterial.new()
	cloud.shader = CUMULUS
	cloud.set_shader_parameter("billows", load(CLOUDS))
	cloud.set_shader_parameter("sunlight", light.sunlight)
	cloud.set_shader_parameter("shadow", light.shadow)
	cloud.set_shader_parameter("flight_line", light.get("flight_line", Vector4.ZERO))
	cloud.set_shader_parameter("bend", light.get("bend", Vector3.ZERO))
	_banks(parent, cloud, light, gusts)
	return cloud


static func fleet(parent: Node3D, light: Dictionary, models: Node) -> ShaderMaterial:
	if models == null:
		return null
	var paint := ShaderMaterial.new()
	paint.shader = WINDWORK
	paint.set_shader_parameter("sunlight", light.sunlight)
	paint.set_shader_parameter("shadow", light.shadow)
	var mills := Node3D.new()
	mills.name = "WindCollectors"
	parent.add_child(mills)
	_outcrops(mills, models.find_child("WindHarp", true, false), paint, light.collectors, true)
	var tug := models.find_child("Salvager", true, false) as MeshInstance3D
	if tug == null:
		return null
	var canvas := paint.duplicate() as ShaderMaterial
	canvas.set_shader_parameter("flying", true)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = tug.mesh
	batch.instance_count = light.traffic.size()
	var sweep := 0.0
	for i in batch.instance_count:
		var row: Array = light.traffic[i]
		var orbit: Vector4 = row[2]
		sweep = maxf(sweep, maxf(orbit.x, orbit.y))
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * row[1]), row[0]))
		batch.set_instance_custom_data(i, Color(orbit.x, orbit.y, orbit.z, orbit.w))
	_draw(parent, "SalvageFlight", batch, canvas).extra_cull_margin = sweep + 30.0
	return canvas


static func _load_rock_mesh(cache: Dictionary, variant: String, suffix: String) -> Mesh:
	var key := variant + suffix
	if cache.has(key):
		return cache[key]
	var path := ROCK_DIR + key + ".glb"
	if not ResourceLoader.exists(path):
		cache[key] = null
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var mi := scene.find_child("*", true, false) as MeshInstance3D
	var mesh: Mesh = mi.mesh if mi != null else null
	scene.free()
	cache[key] = mesh
	return mesh


static func _ledge_points(cache: Dictionary, variant: String, mesh: Mesh) -> Array[Vector3]:
	if cache.has(variant):
		return cache[variant]
	var pts: Array[Vector3] = []
	if mesh == null or mesh.get_surface_count() == 0:
		cache[variant] = pts
		return pts
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bounds := mesh.get_aabb()
	var y_min := bounds.position.y + bounds.size.y * 0.42
	for i in range(0, verts.size(), 1):
		var v := verts[i]
		if v.y < y_min or norms[i].y < 0.72:
			continue
		var too_close := false
		for kept in pts:
			if kept.distance_squared_to(v) < 64.0:
				too_close = true
				break
		if not too_close:
			pts.append(v)
			if pts.size() >= 22:
				break
	cache[variant] = pts
	return pts


static func _place_rocks(parent: Node3D, cache: Dictionary, rows: Array, distant: bool, flora_sites := {}, ledge_cache := {}) -> void:
	var batches := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 41923 + (17 if distant else 3)
	for row in rows:
		var foot: Vector3 = row[0]
		var variant: String = row[3] if row[3] is String else "hr_pillar_a"
		var scale_u: float = clampf(float(row[1]), 0.8, 1.25)
		var yaw_rad := deg_to_rad(float(row[2] if row[3] is String else row[3]))
		var pose := Transform3D(Basis(Vector3.UP, yaw_rad).scaled(Vector3.ONE * scale_u), foot)
		if distant:
			var bkey := variant
			if not batches.has(bkey):
				batches[bkey] = {"variant": variant, "poses": []}
			batches[bkey].poses.append(pose)
			continue
		var mesh := _load_rock_mesh(cache, variant, "")
		if mesh == null:
			continue
		var rock := MeshInstance3D.new()
		rock.name = variant
		rock.mesh = mesh
		rock.transform = pose
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Vector2(foot.x, foot.z).length() <= 680.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rock)
		if not flora_sites.is_empty():
			var spots: Array[Vector3] = _ledge_points(ledge_cache, variant, mesh)
			var top_y := mesh.get_aabb().end.y
			for sp in spots:
				var wp: Vector3 = pose * sp - Vector3(0, 0.35, 0)
				var is_crown := sp.y >= top_y - 16.0
				var yaw_f := rng.randf() * TAU
				if is_crown and rng.randf() < 0.72:
					var ps := rng.randf_range(0.58, 0.96)
					flora_sites.pines.append(Transform3D(Basis(Vector3.UP, yaw_f).scaled(Vector3.ONE * ps), wp))
				elif rng.randf() < 0.65:
					var bs := rng.randf_range(1.1, 2.2)
					flora_sites.bushes.append(Transform3D(Basis(Vector3.UP, yaw_f).scaled(Vector3.ONE * bs), wp))
				else:
					var gs := rng.randf_range(1.6, 2.8)
					flora_sites.grass.append(Transform3D(Basis(Vector3.UP, yaw_f).scaled(Vector3.ONE * gs), wp))
	for bkey in batches:
		var entry: Dictionary = batches[bkey]
		var far_mesh := _load_rock_mesh(cache, entry.variant, "_far")
		if far_mesh == null:
			continue
		var placements: Array = entry.poses
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = far_mesh
		batch.instance_count = placements.size()
		for i in placements.size():
			batch.set_instance_transform(i, placements[i])
		var view := _draw(parent, "Horizon_%s" % entry.variant, batch, null)
		view.set_meta("placements", placements)


static func _place_flora(parent: Node3D, cache: Dictionary, flora_sites: Dictionary) -> void:
	var flora_root := Node3D.new()
	flora_root.name = "LedgeFlora"
	parent.add_child(flora_root)
	var specs := [
		["pines", "hr_pine_bent", "LedgePines"],
		["bushes", "hr_ledge_bush", "LedgeBushes"],
		["grass", "hr_ledge_grass", "LedgeGrass"],
	]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for spec in specs:
		var poses: Array = flora_sites.get(spec[0], [])
		if poses.is_empty():
			continue
		var mesh := _load_rock_mesh(cache, spec[1], "")
		if mesh == null:
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = poses.size()
		for i in poses.size():
			batch.set_instance_transform(i, poses[i])
		_draw(flora_root, spec[2], batch, mat)


static func _outcrops(parent: Node3D, source: MeshInstance3D, material: Material, rows: Array, distant := false) -> void:
	if source == null:
		return
	# The simplified silhouettes can share one draw per stretch of valley.
	# Keep fine fluting on individual bounds for close-up culling and LOD.
	var stretches := {}
	for row in rows:
		var basis := Basis(Vector3.UP, deg_to_rad(row[3])).scaled(Vector3(row[1], row[2], row[1]))
		var pose := Transform3D(basis, row[0])
		if distant:
			var belt := floori(pose.origin.z / 480.0)
			if not stretches.has(belt):
				stretches[belt] = []
			stretches[belt].append(pose)
			continue
		var rock := MeshInstance3D.new()
		rock.mesh = source.mesh
		rock.transform = pose
		rock.material_override = material
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rock)
	for belt in stretches:
		var placements: Array = stretches[belt]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = source.mesh
		batch.instance_count = placements.size()
		for i in placements.size():
			batch.set_instance_transform(i, placements[i])
		var view := _draw(parent, "Horizon%d" % belt, batch, material)
		view.set_meta("placements", placements)


static func _banks(parent: Node3D, material: Material, light: Dictionary, gusts: PackedVector3Array) -> void:
	var rows := BANKS.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19373
	for i in 23:
		var angle := TAU * i / 23.0
		var center := Vector3(cos(angle) * 1150, rng.randf_range(115, 203), sin(angle) * 1320)
		rows.append([center, rng.randf_range(595, 905), rng.randf_range(145, 280), 0.94])
	var run: Array = light.get("cloud_run", [])
	var veil := -1
	if not run.is_empty():
		veil = rows.size()
		rows.append([run[0].lerp(run[1], 0.5), 125, 1, 0.97])
	var first_pool := rows.size()
	rows.append_array(light.get("banks", []))
	var first_shelf := rows.size()
	var wisps: Array = light.get("wisps", []).duplicate()
	# A shoulder below the lip, a broken upper collar and spindrift at
	# flight height. These heights belong to the ledge, not to the camera.
	for ledge in light.shelves:
		var lip: Vector3 = ledge[0]
		var across: float = ledge[1]
		var fall: float = ledge[2]
		var foot := lip + Vector3(across, -fall, 0)
		rows.append([foot, 1.75 * absf(across), fall * 0.76, 0.85])
		rows.append([foot + Vector3(-0.21 * across, fall * 0.62, -11), 1.32 * absf(across), fall * 0.29, 0.71])
		rows.append([lip + Vector3(-across * 0.86, -fall * 0.61, 22), 1.54 * absf(across), fall * 0.85, 0.86])
		wisps.append([lip + Vector3(0, 3, 0), 32, 1.82, 0.73])
		wisps.append([lip + Vector3(across * 0.61, -fall * 0.24, 5), 35, 2.4, 0.67])
	for point in gusts:
		wisps.append([point, rng.randf_range(18, 31), rng.randf_range(1.1, 2.3), 0.71])
	var first_wisp := rows.size()
	rows.append_array(wisps)
	var batch := _wind_batch(rows.size(), 7)
	for i in rows.size():
		var row: Array = rows[i]
		var basis := Basis.from_scale(Vector3(row[1], row[2], 1.0))
		var bank := 0.0
		if i >= first_wisp:
			bank = 2.0
		elif i >= first_shelf:
			bank = 0.75
		elif i >= first_pool:
			bank = 1.0
		elif i == veil:
			basis = Basis(basis.x, run[1] - run[0], Vector3.DOWN)
			bank = -1.0
		batch.set_instance_transform(i, Transform3D(basis, row[0]))
		batch.set_instance_custom_data(i, Color(i % 4, row[3], rng.randf() * TAU, bank))
	_draw(parent, "WindBanks", batch, material).extra_cull_margin = 475.0
	if wisps.is_empty():
		return
	# A folded leaf needs two quads, while a cloud needs eight to trim the
	# empty corners of the atlas. Keep the larger mesh out of the leaf draw.
	var leaves := _wind_batch(wisps.size() * 3, 1)
	for i in leaves.instance_count:
		var offset := Vector3(rng.randf_range(-7, 7), rng.randf_range(-2, 3), rng.randf_range(-4, 4))
		var length := rng.randf_range(0.22, 0.51)
		var basis := Basis.from_scale(Vector3(length, length * 0.48, 1.0))
		leaves.set_instance_transform(i, Transform3D(basis, wisps[i % wisps.size()][0] + offset))
		leaves.set_instance_custom_data(i, Color(i % 4, 1.0, rng.randf() * TAU, 3.0))
	_draw(parent, "WindLeaves", leaves, material).extra_cull_margin = 32.0


static func keel_mist(material: ShaderMaterial, collars: Array) -> MultiMeshInstance3D:
	# Relative to the island tip. Wisps shear off each collar in world space
	# even as the island rolls on its tether.
	var batch := _wind_batch(collars.size() * 2, 7)
	for i in collars.size():
		var row: Array = collars[i]
		var at: Vector3 = row[0]
		var basis := Basis.from_scale(Vector3(row[1], row[2], 1))
		batch.set_instance_transform(i*2, Transform3D(basis, at))
		batch.set_instance_custom_data(i*2, Color(i % 4, row[3], i * 2.39, 0.75))
		var tuft := Basis.from_scale(Vector3(row[1] * 0.74, 2.5, 1))
		batch.set_instance_transform(i*2 + 1, Transform3D(tuft, at + Vector3(-8, 4, 0)))
		batch.set_instance_custom_data(i*2 + 1, Color(i % 4, 0.68, i * 1.37, 2.0))
	var view := _view("KeelMist", batch, material)
	view.extra_cull_margin = 55.0
	return view


static func _wind_batch(count: int, subdivisions: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.subdivide_width = subdivisions
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = count
	return batch


static func _draw(parent: Node3D, label: String, batch: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var view := _view(label, batch, material)
	parent.add_child(view)
	return view


static func _view(label: String, batch: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view
