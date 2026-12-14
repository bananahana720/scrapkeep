extends MeshInstance3D

const Scorch := preload("res://src/boss/crane_scorch.gdshader")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const COOL_SECONDS := 1.45
const SLICES := 48

var _stroke := 0
var _time := 0.0
var _duration := 0.0
var _front := 0.0


func _init() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := ShaderMaterial.new()
	surface.shader = Scorch
	surface.render_priority = Threat.LINE_UNDER_PRIORITY - 1
	material_override = surface


static func build(st: SurfaceTool) -> void:
	# Three narrow strips in one surface. Vertex Y identifies the pole of the magnet.
	for pole in [-1.0, 0.0, 1.0]:
		for j in SLICES:
			var a := float(j) / SLICES
			var b := float(j + 1) / SLICES
			for uv in [Vector2(0, a), Vector2(1, a), Vector2(1, b), Vector2(0, a), Vector2(1, b), Vector2(0, b)]:
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x, pole, uv.y))


func trace(hazard, delta: float) -> void:
	# A spent track stays on the floor while the crane retracts or loads another attack.
	if is_instance_valid(hazard) and hazard.is_live():
		if not visible or _stroke != hazard.get_instance_id():
			_start(hazard)
		_time = hazard.age - hazard.warn_seconds
		_front = hazard.live_fraction()
	elif visible:
		_time += delta
		if is_instance_valid(hazard) and hazard.get_instance_id() == _stroke and hazard.age >= hazard.warn_seconds + _duration:
			_front = 1.0
		if _time >= _duration + COOL_SECONDS:
			visible = false
	if visible:
		set_instance_shader_parameter("passage", Vector4(_time, _front, COOL_SECONDS, FlashGuard.spike(0.5, 1.0)))


func _start(hazard) -> void:
	_stroke = hazard.get_instance_id()
	_duration = hazard.live_seconds
	var a: float = hazard.a_from
	var ray := Vector3(cos(a), 0.0, sin(a))
	# The crane's entire reach lies on the flat steel inside the bowl's bank.
	global_transform = Transform3D(Basis(ray, Vector3.UP, ray.cross(Vector3.UP)), hazard.centre + Vector3.UP * 0.045)
	var r: float = hazard.r_out
	custom_aabb = AABB(Vector3(-r, -0.1, -r), Vector3(2.0 * r, 0.2, 2.0 * r))
	set_instance_shader_parameter("sector", Vector4(hazard.r_in, r, hazard.a_to - a, _duration))
	visible = true
