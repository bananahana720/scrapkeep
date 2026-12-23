extends MeshInstance3D

const Scorch := preload("res://src/boss/crane_scorch.gdshader")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const COOL_SECONDS := 1.45
const SLICES := 48
const CHIPS := 120
const CHIP_CORNERS := 4

var _stroke := 0
var _time := 0.0
var _duration := 0.0
var _front := 0.0
var _debris := false
var _quench := 1.0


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
				st.set_normal(Vector3.UP)
				st.set_uv(uv)
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(Vector3(uv.x, pole, uv.y))
	# Each chip is a jagged lump of floor slag and carries the precise fraction of the arc that ejects it.
	# UV and UV2.x are a corner's place on the lump; UV2.y marks the sharp edge round its middle.
	for i in CHIPS:
		var ring: Array[Vector3] = []
		for k in CHIP_CORNERS:
			var reach := 0.55 + 0.45 * fposmod(i * 0.618034 + k * 0.414214, 1.0)
			var at := Vector2.from_angle(TAU * k / CHIP_CORNERS) * reach
			ring.append(Vector3(at.x, at.y, 0.0))
		for k in CHIP_CORNERS:
			for tip: Vector3 in [Vector3(0, 0, 0.55), Vector3(0, 0, -0.4)]:
				var face: Array[Vector3] = [tip, ring[k], ring[(k + 1) % CHIP_CORNERS]]
				var out := (face[1] - tip).cross(face[2] - tip).normalized()
				for corner: Vector3 in face:
					st.set_normal(out)
					st.set_uv(Vector2(corner.x, corner.y))
					st.set_uv2(Vector2(corner.z, 0.0 if corner == tip else 1.0))
					st.add_vertex(Vector3((i + 0.5) / CHIPS, 2.0, i))


func trace(hazard, delta: float, calm := false) -> void:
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
		if _debris == calm:
			_debris = not calm
			set_instance_shader_parameter("debris", _debris)
		set_instance_shader_parameter("passage", Vector4(_time, _front, COOL_SECONDS, FlashGuard.spike(0.5, 1.0)))


func quench() -> void:
	_quench = 0.0
	if visible:
		set_instance_shader_parameter("quench", _quench)


func _start(hazard) -> void:
	_stroke = hazard.get_instance_id()
	_duration = hazard.live_seconds
	_quench = 1.0
	var a: float = hazard.a_from
	var ray := Vector3(cos(a), 0.0, sin(a))
	# The crane's entire reach lies on the flat steel inside the bowl's bank.
	global_transform = Transform3D(Basis(ray, Vector3.UP, ray.cross(Vector3.UP)), hazard.centre + Vector3.UP * 0.045)
	var bounds: float = hazard.r_out + 3.5
	custom_aabb = AABB(Vector3(-bounds, -0.65, -bounds), Vector3(2.0 * bounds, 5.5, 2.0 * bounds))
	set_instance_shader_parameter("sector", Vector4(hazard.r_in, hazard.r_out, hazard.a_to - a, _duration))
	set_instance_shader_parameter("quench", _quench)
	visible = true
