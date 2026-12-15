extends Node3D

const H := preload("res://src/world/salvage_hardware.gd")
const Works := preload("res://src/world/salvage_works.gd")
const Shower := preload("res://src/world/salvage_shower.gd")
const Craft := preload("res://src/core/craft_prop_meshes.gd")
const Flash := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")

var _jaws: Array[MeshInstance3D] = []
var _grates: Array[MeshInstance3D] = []
var _spray: Shower
var _side := 1.0
var _st: SurfaceTool


static func mount(works: Works, spent: bool) -> void:
	var crew := new()
	crew.name = "PumpCrew"
	works.add_child(crew)
	crew.set_physics_process(false)
	H.part(crew, "PumpTools", crew.tools, 105.0, true)
	for i in 2:
		var boot := H.part(crew, "WorkBoot", crew.boot, 90.0, true)
		boot.position = Vector3(4.55 + i * 1.16, 0, 5.3 - i * 0.36)
		boot.rotation.y = -0.58 + i * 0.52
	if spent:
		return
	for key in ["PressureJaw", "ReturnJaw"]:
		var jaw := works.get_node(key) as MeshInstance3D
		crew._jaws.append(jaw)
		var grate := H.part(jaw, "Firebox", crew.firebox, 140.0)
		grate.set_instance_shader_parameter("motion", 0.0)
		grate.hide()
		crew._grates.append(grate)
	works.child_entered_tree.connect(crew._on_child)


func _on_child(child: Node) -> void:
	if child is Shower:
		_spray = child
		_side = signf(_spray.position.z)
		_spray.hide()
		_spray.process_mode = Node.PROCESS_MODE_DISABLED
		set_physics_process(true)


func _physics_process(_delta: float) -> void:
	sync_opening()


# Use the crosshead travel as the clock, so pausing the lock also holds its spray.
func sync_opening() -> void:
	var travel := _jaws[0].position.x / Works.TRAVEL_M
	var heat: float = _jaws[0].get_instance_shader_parameter("lit")
	var swing := smoothstep(0.04, 0.60, travel) * _side * 1.18
	for i in 2:
		_jaws[i].rotation.y = swing if i == 0 else -swing
		_grates[i].visible = travel > 0.04
		_grates[i].set_instance_shader_parameter("lit", Flash.spike(0.0, heat))
	if _spray != null and (travel >= 0.92 or Motion.reduced_motion):
		_spray.process_mode = Node.PROCESS_MODE_INHERIT
		_spray.visible = not Motion.reduced_motion
		_spray = null
	if heat < 0.05:
		set_physics_process(false)


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _box(at: Vector3, size: Vector3, color: Color, light := 0.0, turn := Basis.IDENTITY) -> void:
	_st.set_color(color.srgb_to_linear())
	_st.set_uv2(Vector2(light, 0))
	Craft.bevel_box(_st, Vector3.ZERO, size, 0.08, 1.0, Transform3D(turn, at))


func _pipe(a: Vector3, b: Vector3, radius: float, color: Color, light := 0.0) -> void:
	_st.set_color(color.srgb_to_linear())
	_st.set_uv2(Vector2(light, 0))
	var axis := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	Craft.bevel_cyl(_st, Vector3.ZERO, radius, radius, a.distance_to(b), 10, 0.015, 1.0, Transform3D(axis, (a + b) / 2.0))


func firebox() -> ArrayMesh:
	_begin()
	_box(Vector3.ZERO, Vector3(0.15, 5.52, 3.74), H.IRON)
	_box(Vector3(-0.09, 0, 0), Vector3(0.12, 4.85, 3.2), H.ORANGE, 1.5)
	for i in range(-2, 3):
		_box(Vector3(-0.18, i * 0.92, 0), Vector3(0.15, 0.48, 2.8), H.LAMP, 2.5)
	for z: float in [-1.54, 1.54]:
		_box(Vector3(-0.22, 0, z), Vector3(0.24, 5.2, 0.22), H.OXIDE)
	return _st.commit()


func boot() -> ArrayMesh:
	_begin()
	_box(Vector3(0, 0.14, 0.26), Vector3(0.94, 0.26, 1.68), H.IRON)
	_box(Vector3(0, 0.44, 0.29), Vector3(0.87, 0.52, 1.52), H.OXIDE)
	_box(Vector3(0, 0.44, 0.87), Vector3(0.9, 0.48, 0.52), H.IRON)
	_pipe(Vector3.UP * 0.42, Vector3.UP * 1.65, 0.48, H.GOLD)
	_pipe(Vector3.UP * 1.36, Vector3.UP * 1.52, 0.49, H.CREAM)
	_pipe(Vector3.UP * 1.6, Vector3.UP * 1.74, 0.54, H.OXIDE)
	_pipe(Vector3.UP * 1.73, Vector3.UP * 1.76, 0.42, H.IRON)
	for i in 3:
		_box(Vector3(0, 0.78 + i * 0.18, 0.46), Vector3(0.51, 0.07, 0.09), H.IRON)
	return _st.commit()


func tools() -> ArrayMesh:
	_begin()
	# A chalk wheel above the catch on the crew's enamel tool chest.
	_box(Vector3(5.34, 0.69, 3.0), Vector3(3.1, 1.38, 1.62), H.OXIDE)
	_box(Vector3(5.34, 1.34, 3.0), Vector3(3.22, 0.26, 1.72), H.ORANGE)
	_box(Vector3(5.34, 1.16, 3.89), Vector3(0.44, 0.56, 0.16), H.CREAM)
	var hub := Vector3(5.86, 2.42, 3.68)
	_box(hub, Vector3(1.94, 1.92, 0.16), H.IRON)
	hub.z += 0.1
	for i in 12:
		var angle := TAU * i / 12.0
		var turn := Basis(Vector3.BACK, angle)
		_box(hub + turn.y * 0.68, Vector3(0.39, 0.085, 0.05), H.CREAM, 0.35, turn)
		if i % 4 == 0:
			_box(hub + turn.y * 0.33, Vector3(0.09, 0.69, 0.06), H.CREAM, 0.35, turn)
	for at: Vector3 in [Vector3(4.35, 1.47, 3.1), Vector3(-5.74, 0, 5.35)]:
		_pipe(at, at + Vector3.UP * 0.24, 0.56, H.IRON)
		_pipe(at + Vector3.UP * 0.2, at + Vector3.UP * 1.22, 0.4, H.LAMP, 1.25)
		_pipe(at + Vector3.UP * 1.2, at + Vector3.UP * 1.44, 0.56, H.OXIDE)
		for s: float in [-1, 1]:
			var p := at + Vector3.RIGHT * s * 0.43
			_pipe(p, p + Vector3.UP * 1.48, 0.075, H.IRON)
			_pipe(p + Vector3.UP * 1.44, at + Vector3.UP * 1.98, 0.065, H.IRON)
	var end := Vector3(-3.38, 0.16, 3.1)
	for i in range(1, 49):
		var angle := i * TAU / 16.0
		var point := Vector3(-4.85 + 1.47 * cos(angle), 0.16 + i * 0.019, 3.1 + 1.47 * sin(angle))
		_pipe(end, point + (point - end) * 0.12, 0.17, H.BLUE)
		end = point
	_pipe(end, end + Vector3(0, -0.86, 2.18), 0.17, H.BLUE)
	_pipe(end + Vector3(0, -0.74, 1.88), end + Vector3(0, -0.93, 2.45), 0.24, H.GOLD)
	return _st.commit()
