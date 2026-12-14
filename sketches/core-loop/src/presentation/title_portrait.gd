extends SkeletonModifier3D

const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const BACKLIGHT := """shader_type canvas_item;
render_mode unshaded;
uniform float strength;
uniform vec2 focus = vec2(0.36, -0.063);
void fragment() {
	vec2 offset = (UV - 0.5) * vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0) - focus;
	float shade = smoothstep(0.126, 0.41, length(offset)) * strength;
	float sunset = smoothstep(0.0, 0.18, COLOR.r - COLOR.b) * (1.0 - smoothstep(0.1, 0.46, UV.y));
	vec3 shadow = COLOR.rgb * vec3(0.54 + sunset * 0.37, 0.67, 0.69) + vec3(0.003, 0.028, 0.042);
	COLOR.rgb = mix(COLOR.rgb, shadow, shade);
}
"""

const INK := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D portrait : source_color, filter_linear, repeat_disable;
uniform bool printed;
uniform mat4 to_head;
uniform vec3 bridge;
uniform float glance;
uniform float blink;
uniform float coverage;
varying float inked;
varying vec2 face;

void vertex() {
	if (printed) {
		vec3 skull = (to_head * vec4(VERTEX, 1.0)).xyz;
		bool glove = abs(VERTEX.x) > 0.20 && VERTEX.z < -0.28;
		inked = (skull.z > -0.18 && !glove) ? 1.0 : 0.0;
		vec3 pivot = (MODELVIEW_MATRIX * vec4(bridge, 1.0)).xyz;
		vec3 point = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		face = (point.xy * (pivot.z / point.z) - pivot.xy) / length(MODELVIEW_MATRIX[0].xyz);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.78;
	if (!printed) {
		float light = dot(NORMAL, vec3(-0.56, 0.69, 0.45));
		vec3 tint = mix(vec3(0.41, 0.57, 0.69), vec3(1.15, 0.95, 0.71), smoothstep(-0.05, 0.04, light));
		float edge = smoothstep(0.09, 0.22, abs(dot(NORMAL, VIEW)));
		vec3 sun = vec3(0.55, 0.28, 0.08) * smoothstep(0.74, 0.9, light);
		ALBEDO *= mix(1.0, 0.31 * edge, coverage);
		EMISSION = mix(vec3(0.004, 0.012, 0.02), COLOR.rgb * tint + sun, edge) * coverage;
	} else if (inked > 0.5) {
		vec2 paper = vec2(969.0 + face.x * 708.0, 448.0 - face.y * 827.0);
		paper.y -= 35.0 * smoothstep(0.1, 0.26, face.y);
		paper.x += mix(-15.0, 62.0, smoothstep(0.0, 0.18, face.x)) * smoothstep(0.22, 0.45, face.y);
		paper.x += 27.0 * smoothstep(0.13, 0.36, face.x);
		float near_eye = 1.0 - smoothstep(22.0, 51.0, distance(paper, vec2(991.0, 427.0)));
		float far_eye = 1.0 - smoothstep(9.0, 22.0, distance(paper, vec2(874.0, 429.0)));
		paper += vec2(18.0, -8.0) * (glance - 0.74) * (near_eye + 0.46 * far_eye);
		float jaw = 529.0 + max(0.0, paper.x - 853.0) * 0.65;
		if (paper.x < 923.0 && paper.y > jaw && coverage > 0.98) discard;
		vec4 paint = texture(portrait, (paper - vec2(600.0, 0.0)) / vec2(1000.0, 900.0));
		vec3 trim = vec3(0.005, 0.012, 0.019);
		vec3 dye = paint.rgb * (0.82 + 1.65 * paint.g);
		float lid = paper.y + (paper.x - 991.0) * 0.22 * near_eye;
		if (lid < 392.0 + blink * 60.0 && near_eye + far_eye > 0.1 && blink > 0.0) dye = trim;
		if (paper.x < 918.0 && paper.y > jaw - 7.0) dye = trim;
		ALBEDO *= 1.0 - coverage;
		SPECULAR = 0.5 * (1.0 - coverage);
		EMISSION = mix(trim, dye, paint.a) * coverage;
	}
}
"""

var facing := PI
var printed := false
var _cant := 0.0
var _body: MeshInstance3D
var _original: Material
var _ink: ShaderMaterial
var _clock := 0.0
var _turn := 0.0


static func backlight() -> ShaderMaterial:
	var shade := ShaderMaterial.new()
	shade.shader = Shader.new()
	shade.shader.code = BACKLIGHT
	return shade


func fit(pilot: Node, pilot_id: String) -> void:
	active = false
	name = "TitlePortrait"
	var style := TitleIntros.portrait(pilot_id)
	facing += float(style.get("yaw", -0.41))
	_cant = float(style.get("cant", 0.0))
	printed = style.has("print")
	var meshes := PilotReactions.collect_morph_meshes(pilot)
	if meshes.is_empty():
		return
	_body = meshes[0]
	_original = _body.material_override
	_ink = ShaderMaterial.new()
	_ink.shader = Shader.new()
	_ink.shader.code = INK
	_ink.set_shader_parameter("printed", printed)
	if printed:
		_ink.set_shader_parameter("portrait", load(style.print))


func pose(on: bool) -> void:
	active = on
	advance(0.0, false, 0.0)


func advance(delta: float, moving: bool, orbit: float) -> void:
	if _body == null:
		return
	var surface := _ink if active and orbit < 0.45 else _original
	if _body.material_override != surface:
		_body.material_override = surface
	_clock = fmod(_clock + delta, 7.0) if active and moving and orbit <= 0.0 else 0.0
	var glance := smoothstep(0.52, 0.65, _clock) - smoothstep(1.62, 1.87, _clock)
	_turn = smoothstep(0.6, 0.99, _clock) - smoothstep(1.72, 2.23, _clock)
	if printed:
		_ink.set_shader_parameter("glance", glance)
		_ink.set_shader_parameter("blink", 1.0 - smoothstep(0.01, 0.09, absf(_clock - 1.76)))
	_ink.set_shader_parameter("coverage", 1.0 - smoothstep(0.0, 0.45, orbit))


func _process_modification() -> void:
	var rig := get_skeleton()
	var neck := rig.find_bone("neck")
	var head := rig.find_bone("head")
	if neck < 0 or head < 0:
		return
	if not printed:
		_tip(rig, head, Quaternion(Vector3.UP, -0.16 * _turn) * Quaternion(Vector3.BACK, _cant) * Quaternion(Vector3.RIGHT, 0.08 - _turn * 0.1))
		rig.set_bone_pose_scale(head, Vector3.ONE * 1.09)
		return
	_tip(rig, neck, Quaternion(Vector3.RIGHT, -0.34))
	_tip(rig, head, Quaternion(Vector3.UP, -0.12 - _turn * 0.065) * Quaternion(Vector3.BACK, _cant) * Quaternion(Vector3.RIGHT, 0.45 - _turn * 0.05))
	var ear := rig.find_bone("ear.L")
	if ear >= 0:
		_tip(rig, ear, Quaternion(Vector3.BACK, 0.14 * (1.0 - smoothstep(0.0, 0.21, absf(_clock - 0.86)))))
	rig.set_bone_pose_scale(head, Vector3.ONE * 1.13)
	if _ink != null:
		var skull := rig.get_bone_global_pose(head)
		_ink.set_shader_parameter("to_head", skull.affine_inverse())
		_ink.set_shader_parameter("bridge", skull * Vector3(0.0, 0.08, 0.0))


func _tip(rig: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, parent.inverse() * turn * parent * rig.get_bone_pose_rotation(bone))
