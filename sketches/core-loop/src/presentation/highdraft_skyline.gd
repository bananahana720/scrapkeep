extends RefCounted

const SANDSTONE := preload("res://assets/materials/highdraft/wind_mesa.gdshader")
const CUMULUS := preload("res://assets/materials/highdraft/wind_bank.gdshader")
const WINDWORK := preload("res://assets/materials/highdraft/wind_fleet.gdshader")
const STRATA := "res://assets/textures/sandstone-strata.webp"
const CLOUDS := "res://assets/textures/highdraft_clouds.png"

# The first tier brackets the two downhill lines. The next one opens onto the
# central landmark. Beyond the park real land and a sea of cloud take over (far_land.gd).
# Centre at the keel, width scale, height scale, yaw in degrees.
const MESAS := [
	[Vector3(279, 277, -282), 1.18, 0.71, 27],
	[Vector3(-334, 245, -165), 1.22, 1.0, -115],
	[Vector3(325, 220, -20), 0.87, 0.69, 192],
	[Vector3(-435, 247, 630), 1.04, 1.34, 61],
]
const NEEDLES := [
	[Vector3(-242, 282, -459), 1.06, 0.86, 30],
	[Vector3(153, 238, -213), 0.64, 0.8, -66],
	[Vector3(-189, 240, 57), 1.01, 0.55, -10],
	[Vector3(532, 260, 80), 1.55, 1.24, 110],
	[Vector3(-772, 150, -160), 2.07, 1.66, 180],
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
	[Vector3(-268, 289, -357), 177, 21, 0.71],
	[Vector3(301, 308, -194), 231, 26, 0.54],
	[Vector3(173, 256, -108), 167, 17, 0.63],
	[Vector3(-486, 373, 501), 434, 99, 0.80],
	[Vector3(197, 193, -309), 237, 97, 0.92],
	[Vector3(-250, 202, -389), 238, 83, 0.89],
]


static func build(parent: Node3D, light: Dictionary, formations: Node, horizon: Node, gusts := PackedVector3Array(), high_banks := true) -> ShaderMaterial:
	if formations != null:
		var rock := ShaderMaterial.new()
		rock.shader = SANDSTONE
		rock.set_shader_parameter("strata", load(STRATA))
		rock.set_shader_parameter("skylight", light.shadow)
		rock.set_shader_parameter("sunlight", light.sunlight)
		rock.set_shader_parameter("mist_level", light.get("mist_level", 190.0))
		var far := horizon if horizon != null else formations
		var clear_x := float(light.get("clear_corridor_x", 0.0))
		var drop_y := float(light.get("mist_y_shift", 0.0))
		for spec in [["Mesa", "HangingMesas", MESAS, "mesas"], ["Needle", "WindNeedles", NEEDLES, "needles"]]:
			var group := Node3D.new()
			group.name = spec[1]
			parent.add_child(group)
			var distant := far.find_child(spec[0], true, false) as MeshInstance3D
			var base_rows := []
			for r in _lowered(spec[2], float(light.get("lower_m", 0.0))):
				var pos: Vector3 = r[0]
				if clear_x > 0.0 and absf(pos.x) < clear_x and pos.z < 520.0:
					continue
				if drop_y != 0.0:
					base_rows.append([pos + Vector3(0.0, drop_y * 0.65, 0.0), r[1], r[2], r[3]])
				else:
					base_rows.append(r)
			var fringe: Array = base_rows + light.get("spurs", []) if spec[0] == "Needle" else base_rows
			_outcrops(group, distant, rock, fringe, horizon != null)
			_outcrops(group, formations.find_child(spec[0], true, false), rock, light.get(spec[3], []))
	var cloud := ShaderMaterial.new()
	cloud.shader = CUMULUS
	cloud.set_shader_parameter("billows", load(CLOUDS))
	cloud.set_shader_parameter("sunlight", light.sunlight)
	cloud.set_shader_parameter("shadow", light.shadow)
	cloud.set_shader_parameter("flight_line", light.get("flight_line", Vector4.ZERO))
	cloud.set_shader_parameter("bend", light.get("bend", Vector3.ZERO))
	_banks(parent, cloud, light, gusts, BANKS if high_banks else [])
	return cloud


static func _lowered(rows: Array, by_m: float) -> Array:
	return rows.map(func(row: Array) -> Array: return [row[0] + Vector3.DOWN * by_m] + row.slice(1))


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
	var spin_a := paint.duplicate() as ShaderMaterial
	spin_a.set_shader_parameter("spinning", true)
	spin_a.set_shader_parameter("hub_y", 38.0)
	var spin_b := paint.duplicate() as ShaderMaterial
	spin_b.set_shader_parameter("spinning", true)
	spin_b.set_shader_parameter("hub_y", 42.0)
	var rows_a_near: Array = []
	var rows_a_far: Array = []
	var rows_b_near: Array = []
	var rows_b_far: Array = []
	var deck_rects: Array = light.get("deck_rects", [])
	for i in light.collectors.size():
		var row: Array = light.collectors[i]
		var pos: Vector3 = row[0]
		var dist_xz := _nearest_deck_dist(Vector2(pos.x, pos.z), deck_rects)
		var is_far := dist_xz >= 680.0
		var entry := [row, i]
		if i % 2 == 0:
			if is_far:
				rows_a_far.append(entry)
			else:
				rows_a_near.append(entry)
		else:
			if is_far:
				rows_b_far.append(entry)
			else:
				rows_b_near.append(entry)
	var loaded_harps: Array[Node] = []
	for spec in [
		["wind_harp_a.glb", "WindHarpA_Tower", "WindHarpA_Rotor", spin_a, rows_a_near, "A_Near"],
		["wind_harp_a_far.glb", "WindHarpA_Far_Tower", "WindHarpA_Far_Rotor", spin_a, rows_a_far, "A_Far"],
		["wind_harp_b.glb", "WindHarpB_Tower", "WindHarpB_Rotor", spin_b, rows_b_near, "B_Near"],
		["wind_harp_b_far.glb", "WindHarpB_Far_Tower", "WindHarpB_Far_Rotor", spin_b, rows_b_far, "B_Far"],
	]:
		var src_root: Node = models
		if models.find_child(String(spec[1]), true, false) == null:
			var hpath := "res://assets/models/highdraft/" + String(spec[0])
			if ResourceLoader.exists(hpath):
				var hsc := (load(hpath) as PackedScene).instantiate()
				loaded_harps.append(hsc)
				src_root = hsc
		_collector_batch(mills, src_root, String(spec[1]), String(spec[2]), paint, spec[3], spec[4], String(spec[5]))
	for hnode in loaded_harps:
		hnode.free()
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
	var collectors_out := [spin_a, spin_b]
	canvas.set_meta("collector_mats", collectors_out)
	return canvas


static func _collector_batch(parent: Node3D, models: Node, tower_name: String, wheel_name: String, tower_mat: Material, wheel_mat: Material, entries: Array, tag: String) -> void:
	if entries.is_empty():
		return
	var tower_src := models.find_child(tower_name, true, false) as MeshInstance3D
	var wheel_src := models.find_child(wheel_name, true, false) as MeshInstance3D
	var placements: Array = []
	for entry in entries:
		var row: Array = entry[0]
		var basis := Basis(Vector3.UP, deg_to_rad(row[3])).scaled(Vector3(row[1], row[2], row[1]))
		placements.append(Transform3D(basis, row[0]))
	if tower_src != null:
		var tb := MultiMesh.new()
		tb.transform_format = MultiMesh.TRANSFORM_3D
		tb.mesh = tower_src.mesh
		tb.instance_count = placements.size()
		for i in placements.size():
			tb.set_instance_transform(i, placements[i])
		var tv := _draw(parent, "Tower_%s" % tag, tb, tower_mat)
		tv.extra_cull_margin = 64.0
		tv.set_meta("placements", placements)
	if wheel_src != null:
		var wb := MultiMesh.new()
		wb.transform_format = MultiMesh.TRANSFORM_3D
		wb.use_custom_data = true
		wb.mesh = wheel_src.mesh
		wb.instance_count = placements.size()
		for i in placements.size():
			var idx: int = entry_idx(entries[i])
			var speed := 0.055 + 0.022 * float(idx % 5)
			var phase := 0.9 * float(idx)
			var dir_sign := 1.0 if idx % 2 == 0 else -1.0
			wb.set_instance_transform(i, placements[i])
			wb.set_instance_custom_data(i, Color(speed, phase, dir_sign, 1.0))
		var wv := _draw(parent, "Rotor_%s" % tag, wb, wheel_mat)
		wv.extra_cull_margin = 64.0
		wv.set_meta("placements", placements)


static func entry_idx(entry: Array) -> int:
	return int(entry[1])


static func _nearest_deck_dist(p: Vector2, rects: Array) -> float:
	if rects.is_empty():
		return p.length()
	var best := INF
	for rect in rects:
		var r: Rect2 = rect
		var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
		best = minf(best, sqrt(dx * dx + dz * dz))
	return best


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


static func _banks(parent: Node3D, material: Material, light: Dictionary, gusts: PackedVector3Array, high: Array) -> void:
	var drop_y := float(light.get("mist_y_shift", 0.0))
	var rows := []
	for r in _lowered(high, float(light.get("lower_m", 0.0))):
		if drop_y != 0.0:
			rows.append([r[0] + Vector3(0.0, drop_y, 0.0), r[1], r[2], r[3]])
		else:
			rows.append(r)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19373
	var run: Array = light.get("cloud_run", [])
	var veil := -1
	if not run.is_empty():
		veil = rows.size()
		rows.append([run[0].lerp(run[1], 0.5), 125, 1, 0.97])
	var first_pool := rows.size()
	rows.append_array(light.get("banks", []) if light.get("pools", true) else [])
	var first_shelf := rows.size()
	var wisps: Array = light.get("wisps", []).duplicate()
	# A shoulder below the lip, a broken upper collar and spindrift at
	# flight height. These heights belong to the ledge, not to the camera.
	for ledge in light.shelves:
		var lip: Vector3 = ledge[0]
		var across: float = ledge[1]
		var fall: float = ledge[2]
		if light.get("pools", true):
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
