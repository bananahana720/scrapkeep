extends MeshInstance3D

const Gear := preload("res://src/build/crafted_ball_gear.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")

## The leap reached a machine. The mark there is the hit ring, drawn by whoever owns it.
signal landed(target: Node3D)

const FLIGHT := 0.12
const STRIKE := 0.13
const MAX_CONTACTS := 3
const RIBBON_STEPS := 24
const RELAY := preload("res://src/presentation/active_fx_relay.gdshader")

var _meshes := {}
var _contacts: Array[Vector3] = []
var _ids: Array[int] = []
var _tick := -1
var _kind := ""
var _hop := -1
var _targets: Array[WeakRef] = []
var _told := -1
var _focus := Vector3.INF


func _init() -> void:
	name = "VaneRelay"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = _relay_material()


static func _relay_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = RELAY
	return material


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _profile_mesh("arc")
	view.material_override = _relay_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


static func _profile_mesh(form: String) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_uv(Vector2.RIGHT)
	for segment in RIBBON_STEPS:
		for corner in [0, 1, 2, 2, 1, 3]:
			var along := (segment + float(corner >> 1)) / RIBBON_STEPS
			surface.add_vertex(Vector3(along, 2.0 * (corner % 2) - 1.0, 0.0))
	var profile: Array = Gear.VANE_TIPS[form]
	var spine: Vector2 = profile[0].lerp(profile[1], 0.55)
	# The leading tip is part 1; the ribbon behind it is part 0.
	for face in 2:
		for point: Vector2 in [Vector2.ZERO, profile[face], spine, spine, profile[face], profile[2]]:
			surface.set_uv(Vector2(0.92 if face == 0 else 0.0, 1.0 if point == profile[face] else 0.0))
			surface.add_vertex(Vector3(point.x, point.y, 1.0))
	surface.index()
	return surface.commit()


func clear() -> void:
	_contacts.clear()
	_ids.clear()
	_targets.clear()
	_hop = -1
	_told = -1
	visible = false


func busy() -> bool:
	return not _contacts.is_empty()


func contact(kind: String, target: Node3D, at: Vector3) -> void:
	var tick := Engine.get_physics_frames()
	if not busy():
		_tick = tick
		_kind = kind
	elif _tick != tick or _kind != kind or _contacts.size() >= MAX_CONTACTS:
		return
	var id := target.get_instance_id()
	if id not in _ids:
		_ids.append(id)
		_targets.append(weakref(target))
		_contacts.append(at + Vector3.UP * 0.65)


func step(age: float, tip: Vector3, form: String, tint: Color, center: Vector3) -> void:
	var hop := floori(age / (FLIGHT + STRIKE))
	if hop >= _contacts.size() or MotionPrefs.reduced_motion:
		clear()
		return
	if hop != _hop:
		_hop = hop
		if not _meshes.has(form):
			_meshes[form] = _profile_mesh(form)
		if mesh != _meshes[form]:
			mesh = _meshes[form]
		global_position = tip if hop == 0 else _contacts[hop - 1]
		var span := _contacts[hop] - global_position
		custom_aabb = AABB().expand(span).grow(5.0)
		set_instance_shader_parameter(&"span", span)
		set_instance_shader_parameter(&"enamel", tint)
		visible = true
	var elapsed := age - hop * (FLIGHT + STRIKE)
	var flight := minf(elapsed / FLIGHT, 1.0)
	var strike := maxf(0.0, (elapsed - FLIGHT) / STRIKE)
	if flight >= 1.0 and _told != hop:
		_told = hop
		var reached: Node3D = _targets[hop].get_ref()
		if reached != null:
			landed.emit(reached)
	set_instance_shader_parameter(&"beat", Vector3(flight, strike, FlashGuard.info(1.0)))
	if center != _focus:
		_focus = center
		set_instance_shader_parameter(&"focus_ball", Vector4(center.x, center.y, center.z, Tuning.RADIUS))
