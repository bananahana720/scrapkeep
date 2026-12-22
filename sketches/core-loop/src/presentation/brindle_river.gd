extends Node3D

const Spillway := preload("res://src/presentation/spillway_scenery.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const Perch := preload("res://src/presentation/brindle_perch.gd")
var chair := Perch.new()
var _river: Array[MeshInstance3D] = []
var _shutters: Array[MeshInstance3D] = []
var _heat: Material
var _throat: Node3D
var _core: MeshInstance3D
var _iron: Material
var _teal: Material
var _water: Material
var _exhaust: GPUParticles3D


# The shared sandstone shader cuts away scenery near the chase lens.
# The bank has open sky beneath it, so expose stone under that cut.
static func line_bank(bank: MeshInstance3D) -> void:
	var lining := MeshInstance3D.new()
	lining.name = "BankLining"
	lining.mesh = bank.mesh
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = Spillway.w1_pbr_texture("canyon_curb", "albedo")
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE / 8.5
	lining.material_override = stone
	lining.position.y = -0.16
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank.add_child(lining)


# Made with the bowl while the loading cover is up.
func build(arena: Node3D) -> void:
	name = "RiverIntake"
	arena.add_child(self)
	_iron = Spillway.w1_pbr_material("sluice_iron")
	_teal = Spillway.w1_pbr_material("teal_paint")
	_water = Spillway.w1_pbr_material("spillway_water")
	_heat = Palette.unshaded(Color("ffbf45"))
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
	# The raised arena sits above the stage terrain. Continue its sandstone
	# terraces out to the haze so flying over a bank never reveals that seam.
	_strip(self, [Vector2(59, 7), Vector2(82, 4), Vector2(109, 5), Vector2(131, 0),
		Vector2(153, -3), Vector2(168, 5), Vector2(195, 10), Vector2(325, -8)],
		0.0, TAU, Spillway.w1_pbr_material("canyon_curb"), true)
	for i in 4:
		var arc := _strip(self, [Vector2(14.5, 0.08), Vector2(21, 0.10), Vector2(30, 0.08),
			Vector2(37.5, 0.10), Vector2(43.8, 0.06)], i * PI / 2.0, PI / 2.0, _water)
		arc.name = "Tailwater%d" % i
		arc.hide()
		_river.append(arc)
	_throat = Node3D.new()
	add_child(_throat)
	# A flared, iron-lined cupola with four independently buckling doors.
	_strip(_throat, [Vector2(2.1, -3.8), Vector2(3.0, -0.8), Vector2(3.1, 0.0),
		Vector2(2.25, 0.0), Vector2(1.9, -1.3)], 0.0, TAU, Spillway.w1_pbr_material("penstock_iron"))
	_core = _disc(_throat, 2.2, 0.3, -0.35, _heat)
	for i in 4:
		var shutter := _strip(_throat, [Vector2(2.9, -2.0), Vector2(3.25, -0.9),
			Vector2(3.25, -0.25)], i * PI / 2.0 + 0.045, PI / 2.0 - 0.09, _teal)
		_shutters.append(shutter)
		for j in 3:
			var bar := _box(shutter, Vector3(0.32, 1.8, 0.46), _iron)
			bar.rotation.y = PI / 2.0 - (i * 3 + j + 0.5) * TAU / 12.0
			bar.position = bar.basis.z * 3.12 + Vector3.DOWN * 1.05


func fit(mouth: MeshInstance3D, vents: Array[Node3D]) -> void:
	_exhaust.reparent(mouth.get_parent(), false)
	_exhaust.position = Vector3(0, 10.2, -3.4)
	_throat.reparent(mouth, false)
	chair.build(get_parent(), mouth.get_parent(), _iron)
	var swivel := _disc(mouth.get_parent(), 1.78, 6.8, 8.4, _iron)
	swivel.position.z = mouth.position.z
	_disc(swivel, 2.1, 0.65, 1.68, _teal)
	_core.material_override = mouth.material_override
	for vent in vents:
		_disc(vent, 0.73, 0.92, 0.0, _iron)
		_disc(vent, 0.48, 1.04, 0.0, _teal)
		# The feeder's raised chevrons point at the side that releases the pawl.
		for j in 7:
			for side in [-1.0, 1.0]:
				var arrow := _box(vent, Vector3(0.38, 2.6, 0.11), Palette.unshaded(Palette.ARC))
				arrow.position = Vector3(side * 0.9, -5.0 - j * 4.0, 2.28)
				arrow.rotation.z = side * 0.85
		var hub := Node3D.new()
		hub.name = "Spokes"
		vent.add_child(hub)
		for i in 4:
			var spoke := _box(hub, Vector3(0.34, 0.44, 4.25), _teal)
			spoke.rotation.y = i * PI / 4.0
			var handle := _box(hub, Vector3(0.54, 1.12, 0.52), _iron)
			handle.rotation.y = i * PI / 2.0
			handle.position = handle.basis.z * 2.19


func stoke(charging: bool) -> void:
	_exhaust.visible = charging
	_exhaust.emitting = charging and not MotionPrefs.reduced_motion


func flood(index: int) -> void:
	var arc := _river[index]
	arc.show()
	if not MotionPrefs.reduced_motion:
		arc.position.y = -0.1
		arc.create_tween().tween_property(arc, "position:y", 0.0, 0.38)


func fracture(count: int) -> void:
	var door := _shutters[count - 1]
	var out := Vector3.RIGHT.rotated(Vector3.UP, -(count - 0.5) * PI / 2.0)
	var tween := door.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(door, "position", out * 0.64 + Vector3.DOWN * 1.45, 0.32)
	tween.tween_property(door, "rotation", Vector3.UP.cross(out) * 0.38, 0.42)


func quench() -> void:
	_core.material_override = _iron
	(_throat.get_parent() as MeshInstance3D).material_override = _iron


func _disc(parent: Node3D, radius: float, depth: float, height: float, mat: Material) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = depth
	var view := _mount(parent, shape, mat)
	view.position.y = height
	return view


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
