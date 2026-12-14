extends RefCounted

const SANDSTONE := preload("res://assets/materials/highdraft/wind_mesa.gdshader")
const CUMULUS := preload("res://assets/materials/highdraft/wind_bank.gdshader")
const STRATA := "res://assets/textures/sandstone-strata.webp"
const CLOUDS := "res://assets/textures/highdraft_clouds.png"

# The first tier brackets the two downhill lines. The next one opens onto the
# central landmark. Only the far rim rises out of the cloud sea beyond the park.
# Centre at the keel, width scale, height scale, yaw in degrees.
const MESAS := [
	[Vector3(279, 277, -282), 1.18, 0.71, 27],
	[Vector3(-334, 245, -165), 1.22, 1.0, -115],
	[Vector3(325, 220, -20), 0.87, 0.69, 192],
	[Vector3(-435, 247, 630), 1.04, 1.34, 61],
	[Vector3(878, 85, 392), 2.18, 1.68, 96],
	[Vector3(-913, 47, 638), 2.25, 2.1, -25],
	[Vector3(-484, 96, 1110), 2.28, 2.02, 245],
	[Vector3(384, 68, 1200), 2.47, 2.12, 3],
	[Vector3(525, 56, -1070), 2.6, 2.2, 164],
	[Vector3(-280, 172, -1230), 2.36, 2.0, 92],
]
const NEEDLES := [
	[Vector3(-242, 282, -459), 1.06, 0.86, 30],
	[Vector3(153, 238, -213), 0.64, 0.8, -66],
	[Vector3(-189, 240, 57), 1.01, 0.55, -10],
	[Vector3(532, 260, 80), 1.55, 1.24, 110],
	[Vector3(-772, 150, -160), 2.07, 1.66, 180],
	[Vector3(926, 116, -388), 2.1, 2.4, 36],
	[Vector3(540, 115, 893), 1.74, 2.11, -140],
	[Vector3(-272, 98, 983), 2.07, 1.72, 86],
	[Vector3(960, 117, 956), 3.2, 2.92, 48],
	[Vector3(-1149, 95, 228), 2.6, 2.1, 92],
	[Vector3(-820, 85, -624), 2.9, 2.24, 230],
	[Vector3(152, 141, -1044), 1.3, 1.74, 87],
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


static func build(parent: Node3D, light: Dictionary, formations: Node, horizon: Node) -> ShaderMaterial:
	if formations != null:
		var rock := ShaderMaterial.new()
		rock.shader = SANDSTONE
		rock.set_shader_parameter("strata", load(STRATA))
		rock.set_shader_parameter("skylight", light.shadow)
		rock.set_shader_parameter("sunlight", light.sunlight)
		var far := horizon if horizon != null else formations
		for spec in [["Mesa", "HangingMesas", MESAS, "mesas"], ["Needle", "WindNeedles", NEEDLES, "needles"]]:
			var group := Node3D.new()
			group.name = spec[1]
			parent.add_child(group)
			_outcrops(group, far.find_child(spec[0], true, false), rock, spec[2])
			_outcrops(group, formations.find_child(spec[0], true, false), rock, light.get(spec[3], []))
	var cloud := ShaderMaterial.new()
	cloud.shader = CUMULUS
	cloud.set_shader_parameter("billows", load(CLOUDS))
	cloud.set_shader_parameter("sunlight", light.sunlight)
	cloud.set_shader_parameter("shadow", light.shadow)
	cloud.set_shader_parameter("flight_line", light.get("flight_line", Vector4.ZERO))
	cloud.set_shader_parameter("bend", light.get("bend", Vector3.ZERO))
	_banks(parent, cloud, light.get("cloud_run", []), light.get("wisps", []))
	return cloud


static func _outcrops(parent: Node3D, source: MeshInstance3D, material: Material, rows: Array) -> void:
	if source == null:
		return
	# A single batch spanning the entire park keeps even the cliffs behind
	# the camera at the nearest cliff's detail. Give each its own bounds.
	for row in rows:
		var basis := Basis(Vector3.UP, deg_to_rad(row[3])).scaled(Vector3(row[1], row[2], row[1]))
		var rock := MeshInstance3D.new()
		rock.mesh = source.mesh
		rock.transform = Transform3D(basis, row[0])
		rock.material_override = material
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rock)


static func _banks(parent: Node3D, material: Material, run: Array, wisps: Array) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.subdivide_width = 7
	var rows := BANKS.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19373
	for i in 23:
		var angle := TAU * i / 23.0
		var center := Vector3(cos(angle) * 1150, rng.randf_range(115, 203), sin(angle) * 1320)
		rows.append([center, rng.randf_range(595, 905), rng.randf_range(145, 280), 0.94])
	var distant := rows.size()
	if not run.is_empty():
		# A low, sloping veil joins the billows beneath the crossings.
		rows.append([run[0].lerp(run[1], 0.5) - Vector3.UP * 1.8, 105, 1, 0.98])
		# Stagger banks on the descent. Leave the gap over the centre lower than
		# the billows on either side, so the landing stays in sight.
		var intervals := ceili(run[0].distance_to(run[1]) / 22.0)
		for j in intervals + 1:
			var at: Vector3 = run[0].lerp(run[1], float(j) / intervals)
			for side in [-1, 1]:
				var offset := Vector3(side * rng.randf_range(23, 34), rng.randf_range(2, 7), rng.randf_range(-7, 7))
				rows.append([at + offset, rng.randf_range(52, 73), rng.randf_range(17, 27), 0.97])
			if j % 3 == 2:
				var center := at + Vector3(rng.randf_range(-6, 6), rng.randf_range(-1, 1), rng.randf_range(-4, 4))
				rows.append([center, 52, rng.randf_range(13, 17), 0.98])
	var first_wisp := rows.size()
	rows.append_array(wisps)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = rows.size()
	for i in rows.size():
		var row: Array = rows[i]
		var basis := Basis.from_scale(Vector3(row[1], row[2], 1.0))
		var bank := 0.0
		if i >= first_wisp:
			bank = 2.0
		elif i == distant:
			basis = Basis(basis.x, run[1] - run[0], Vector3.DOWN)
			bank = -1.0
		elif i > distant:
			bank = 1.0
		batch.set_instance_transform(i, Transform3D(basis, row[0]))
		batch.set_instance_custom_data(i, Color(i % 4, row[3], rng.randf() * TAU, bank))
	_draw(parent, "WindBanks", batch, material).extra_cull_margin = 475.0


static func _draw(parent: Node3D, label: String, batch: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view
