extends MeshInstance3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")

## The leap reached a machine. The mark there is the hit ring, drawn by whoever owns it.
signal landed(target: Node3D)

const FLIGHT := 0.12
const STRIKE := 0.13
const MAX_CONTACTS := 3
const RIBBON_STEPS := 40
const BRANCHES := 5
const BRANCH_STEPS := 10
## What crosses the gap: lightning forks and jumps, cold flies as a needle, fire as a jet, a blow as a tracer.
const STYLES := {"arc": 0, "frost": 1, "heat": 2, "kinetic": 3}
## Lightning crackles this many times a second along a course that stays where it struck.
const CRACKLE_HZ := 30.0
const LIGHT_M := 6.0
const LIGHT_ENERGY := 5.0
const RELAY := preload("res://src/presentation/active_fx_relay.gdshader")

var _contacts: Array[Vector3] = []
var _ids: Array[int] = []
var _tick := -1
var _kind := ""
var _hop := -1
var _targets: Array[WeakRef] = []
var _told := -1
var _focus := Vector3.INF
# What the arc throws on the machine it bites: that tells the blow better than any glow round the arc.
var _light := OmniLight3D.new()


func _init() -> void:
	name = "VaneRelay"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = _relay_material()
	_light.name = "Bite"
	_light.omni_range = LIGHT_M
	_light.omni_attenuation = 1.4
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)


static func _relay_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = RELAY
	return material


static func warm_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _strand_mesh()
	view.material_override = _relay_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# One mesh for every leap: the strand, its branches, and a flare at each end. The shader lays them along the gap.
# x: how far along its strand, y: which edge, z: the strand (0 the leap, then its branches), or -1 and -2 for the flares.
static func _strand_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in BRANCHES + 1:
		var steps := RIBBON_STEPS if strand == 0 else BRANCH_STEPS
		for segment in steps:
			for corner: int in [0, 1, 2, 2, 1, 3]:
				surface.add_vertex(Vector3((segment + float(corner >> 1)) / steps, 2.0 * (corner % 2) - 1.0, strand))
	for flare in 2:
		for corner: int in [0, 1, 2, 2, 1, 3]:
			surface.add_vertex(Vector3(2.0 * (corner >> 1) - 1.0, 2.0 * (corner % 2) - 1.0, -1.0 - flare))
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


func full() -> bool:
	return _contacts.size() >= MAX_CONTACTS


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
		if mesh == null:
			mesh = _strand_mesh()
		global_position = tip if hop == 0 else _contacts[hop - 1]
		var span := _contacts[hop] - global_position
		custom_aabb = AABB().expand(span).grow(5.0)
		set_instance_shader_parameter(&"span", span)
		set_instance_shader_parameter(&"enamel", tint)
		set_instance_shader_parameter(&"style", STYLES[form])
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
	# The course is this leap's own; with flashes reduced it does not crackle.
	var course := fposmod(_contacts[hop].x * 3.7 + _contacts[hop].z * 1.9, 61.0) + hop
	set_instance_shader_parameter(&"chance", Vector3(course, floorf(age * CRACKLE_HZ) if FlashGuard.whiten(1.0) >= 1.0 else 0.0, FlashGuard.whiten(1.0)))
	_light.visible = form == "arc" and flight >= 1.0 and strike < 0.86
	if _light.visible:
		var dips := FlashGuard.whiten(1.0) >= 1.0 and strike > 0.32 and strike < 0.5
		# On the near side of the machine, or it would shine inside it.
		_light.global_position = _contacts[hop] + (global_position - _contacts[hop]).normalized() * 1.5
		_light.light_color = tint
		_light.light_energy = FlashGuard.spike(0.0, LIGHT_ENERGY) * (0.4 if dips else 1.0)
	if center != _focus:
		_focus = center
		set_instance_shader_parameter(&"focus_ball", Vector4(center.x, center.y, center.z, Tuning.RADIUS))
