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
const RELAY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 focus_ball;
instance uniform vec3 span;
instance uniform vec3 beat;
varying flat vec3 ball_view;
varying float fade;
varying float band;
varying float shine;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
    vec3 path = mat3(VIEW_MATRIX) * span;
    vec3 origin = MODELVIEW_MATRIX[3].xyz;
    float lift = clamp(length(path) * 0.34, 1.95, 3.6);
    float flight = beat.x;
    float hit = beat.y;
    float part = VERTEX.z;
    vec2 profile = VERTEX.xy;
    band = UV.y;
    shine = UV.x;
    fade = beat.z;
    if (hit >= 0.70) {
        VERTEX = origin;
    } else {
        float travel = part < 0.5 ? profile.x : flight;
        vec2 tangent = path.xy + vec2(0.0, 4.0 * lift * (1.0 - 2.0 * travel));
        vec2 axis = length(tangent) > 0.001 ? normalize(tangent) : vec2(1.0, 0.0);
        vec2 side = vec2(-axis.y, axis.x);
        VERTEX = origin + path * travel;
        VERTEX.y += 4.0 * lift * travel * (1.0 - travel);
        if (part < 0.5) {
            float wake = flight - travel + hit * 0.92;
            fade *= step(0.001, dot(span, span));
            float kink = sin(travel * TAU * 3.0) * sin(travel * PI) * 0.15;
            VERTEX.xy += side * (profile.y * 0.21 + kink);
            fade *= (1.0 - smoothstep(0.06, 0.72, wake)) * step(0.0, wake);
            band = profile.y;
        } else {
            VERTEX.xy += mat2(axis, side) * (profile - vec2(0.58, 0.03)) * 1.45;
            fade *= 1.0 - step(1.0, flight);
        }
    }
}

void fragment() {
    vec3 offset = ball_view - VIEW * dot(ball_view, VIEW);
    float clear = smoothstep(1.36, 2.25, dot(offset, offset) / (focus_ball.w * focus_ball.w));
    float edge = abs(band);
    float white = shine * (1.0 - smoothstep(0.08, 0.30, edge));
    float pulse = 0.78 + 0.22 * smoothstep(0.0, 0.25, shine);
    vec3 metal = mix(enamel.rgb * 1.72 * pulse, vec3(2.15, 2.25, 2.10), white);
    ALBEDO = mix(metal, vec3(0.015, 0.028, 0.082), smoothstep(0.66, 0.84, edge));
    ALPHA = clear * fade * smoothstep(1.2, 3.4, -VERTEX.z) * (1.0 - smoothstep(0.86, 1.0, edge));
}
"""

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
	material.shader = Shader.new()
	material.shader.code = RELAY_SHADER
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
