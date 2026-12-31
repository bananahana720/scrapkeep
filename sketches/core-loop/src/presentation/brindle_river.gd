extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# Keep the last wet seam inside the marked runoff at 41.75 m.
const WATER_EDGE := 41.5
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const Parts := preload("res://src/presentation/brindle_parts.gd")
const Perch := preload("res://src/presentation/brindle_perch.gd")
var chair := Perch.new()
var _river: Array[MeshInstance3D] = []
var _iron: Material
var _water: Material
var _exhaust: GPUParticles3D


# The shared sandstone shader cuts away scenery near the chase lens.
# The bank has open sky beneath it, so expose stone under that cut.
static func line_bank(bank: MeshInstance3D) -> void:
	var lining := MeshInstance3D.new()
	lining.name = "BankLining"
	# A second copy of the sloping surface clips the near plane on a
	# tight bank turn. Keep the backing below even the lowest lens.
	lining.mesh = EnemyBossCraft.bowl_bank_lining(bank.mesh.get_aabb().size.x * 1.25)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("77716c")
	stone.roughness = 0.96
	stone.albedo_texture = load("res://assets/textures/pbr/w1_brick_albedo.png")
	stone.uv1_triplanar = true
	stone.uv1_world_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.4
	lining.material_override = stone
	lining.position.y = -0.16
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank.add_child(lining)


# Made with the bowl while the loading cover is up.
func build(arena: Node3D) -> void:
	name = "RiverIntake"
	arena.add_child(self)
	_iron = Spillway.w1_pbr_material("sluice_iron")
	_water = Spillway.w1_pbr_material("spillway_water")
	# Leave a widening trail over the tracks. The plume stays in world
	# space when the carriage rushes forward.
	_exhaust = Fx.build("steam_jet")
	var soot := _exhaust.process_material.duplicate() as ParticleProcessMaterial
	soot.initial_velocity_max = 11.0
	soot.initial_velocity_min = 8.5
	soot.scale_max = 6.0
	soot.scale_min = 3.8
	_exhaust.process_material = soot
	_exhaust.lifetime = 1.9
	_exhaust.amount = 23
	_exhaust.visibility_aabb = AABB(Vector3(-56, -3, -56), Vector3(112, 32, 112))
	_exhaust.set_instance_shader_parameter("tint", Color("53413b"))
	add_child(_exhaust)
	add_child(chair)
	# Replace the striped sandstone strip with the unified cinder-and-desert foundry ground shader.
	var far_mat := ShaderMaterial.new()
	far_mat.shader = load("res://assets/shaders/foundry_bowl.gdshader")
	far_mat.set_shader_parameter("foundry_ah", BackgroundLoads.scan("res://assets/textures/surfaces/foundry_ah.webp"))
	far_mat.set_shader_parameter("foundry_nr", BackgroundLoads.scan("res://assets/textures/surfaces/foundry_nr.webp"))
	far_mat.set_shader_parameter("surface_mode", 4)
	_strip(self, [Vector2(59, 7), Vector2(82, 4), Vector2(109, 5), Vector2(131, 0),
		Vector2(153, -3), Vector2(168, 5), Vector2(195, 10), Vector2(325, -8)],
		0.0, TAU, far_mat, true)
	for i in 4:
		var arc := _strip(self, [Vector2(14.5, 0.08), Vector2(21, 0.10), Vector2(30, 0.08),
			Vector2(37.5, 0.10), Vector2(WATER_EDGE, 0.06)], i * PI / 2.0, PI / 2.0, _water)
		arc.name = "Tailwater%d" % i
		arc.hide()
		_river.append(arc)


func dress_part(model: Node3D) -> void:
	Parts.dress(model)


func refuse(vent: Node3D) -> void:
	for arrow in vent.find_children("Chevron*", "MeshInstance3D", false, false):
		var pulse := arrow.create_tween()
		pulse.tween_property(arrow, "scale", Vector3.ONE * 1.55, 0.09)
		pulse.parallel().tween_property(arrow.material_override, "albedo_color", Palette.SAND, 0.09)
		pulse.tween_property(arrow, "scale", Vector3.ONE, 0.28)
		pulse.parallel().tween_property(arrow.material_override, "albedo_color", Palette.ARC, 0.28)


func fit(mouth: Node3D, vents: Array[Node3D]) -> void:
	# The swivel sits behind the mouth. Keep its foot on the deck as it turns.
	var support := _strip(mouth.get_parent(), [Vector2(2.5, 4.5), Vector2(2.5, 5.3),
		Vector2(1.6, 5.7), Vector2(1.6, 7.6), Vector2(2.1, 7.75), Vector2(2.1, 8.15),
		Vector2(0.15, 8.15)], 0.0, TAU, _iron)
	support.position.z = mouth.position.z + 1.42
	_exhaust.reparent(mouth.get_parent(), false)
	_exhaust.position = Vector3(0, 10.2, -3.4)
	chair.build(get_parent(), mouth.get_parent(), _iron)
	for vent in vents:
		# Painted faded arrows flush along the water feed pipe leading to the handwheel.
		for j in 7:
			for side in [-1.0, 1.0]:
				var arrow_mat := StandardMaterial3D.new()
				arrow_mat.albedo_color = Color("a6b4aa")
				arrow_mat.roughness = 0.68
				arrow_mat.metallic = 0.12
				var arrow := _box(vent, Vector3(0.32, 2.2, 0.04), arrow_mat)
				arrow.name = "Chevron%d_%d" % [j, side]
				arrow.position = Vector3(side * 0.85, -5.0 - j * 4.0, 2.22)
				arrow.rotation.z = side * 0.85


func stoke(charging: bool) -> void:
	_exhaust.visible = charging
	_exhaust.emitting = charging and not MotionPrefs.reduced_motion


func flood(index: int) -> void:
	var arc := _river[index]
	arc.show()
	if not MotionPrefs.reduced_motion:
		arc.position.y = -0.1
		arc.create_tween().tween_property(arc, "position:y", 0.0, 0.38)


func _box(parent: Node3D, size: Vector3, mat: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mount(parent, shape, mat)


func _mount(parent: Node3D, shape: Mesh, mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = shape
	view.material_override = mat
	parent.add_child(view)
	return view


func _strip(parent: Node3D, profile: Array, start: float, span: float, mat: Material, rock := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili(16 * span)
	for j in profile.size() - 1:
		for i in steps:
			for k in ([0, 2, 1, 2, 3, 1] if parent == self else [0, 1, 2, 2, 1, 3]):
				var a: float = start + span * (i + (k & 1)) / steps
				var point: Vector2 = profile[j + (k >> 1)]
				var rise := point.y
				if rock:
					rise += smoothstep(74.0, 180.0, point.x) * (8.0 * sin(7.0 * a) + 6.0 * cos(13.0 * a + point.x * 0.1))
				st.set_uv(Vector2(a, point.x))
				st.add_vertex(Vector3(cos(a) * point.x, rise, sin(a) * point.x))
	st.generate_normals()
	return _mount(parent, st.commit(), mat)
