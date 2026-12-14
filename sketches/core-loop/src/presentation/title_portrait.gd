extends SkeletonModifier3D

const BallLooks := preload("res://src/presentation/ball_looks.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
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
uniform bool control;
uniform float lean;
uniform mat4 to_head;
uniform vec3 bridge;
uniform float glance;
uniform float blink;
uniform float coverage;
varying float inked;
varying vec2 face;
varying vec3 panel;

void vertex() {
	panel = VERTEX;
	inked = 0.0;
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
	SPECULAR = 0.5 * (1.0 - coverage);
	vec3 trim = vec3(0.005, 0.012, 0.019);
	if (inked < 0.5) {
		float light = dot(NORMAL, vec3(-0.63, 0.71, 0.31));
		float key = smoothstep(-0.04, 0.01, light);
		float rim = smoothstep(0.83, 0.87, light);
		float edge = smoothstep(0.16, 0.23, abs(dot(NORMAL, VIEW)));
		vec3 shade = COLOR.rgb * vec3(0.39, 0.42, 0.65) + trim;
		vec3 sun = COLOR.rgb * vec3(1.58, 1.06, 0.89) + vec3(0.025, 0.014, 0.005);
		vec3 paint = mix(shade, sun, key) + vec3(0.74, 0.34, 0.095) * rim;
		if (control) {
			bool dash = panel.z < -0.54 && abs(panel.x) < 0.255 && panel.y > -0.22;
			float brass = step(dash ? -0.04 : 0.058, panel.y) * key;
			float cut = panel.x - panel.y * 0.46 - mix(-0.22, 0.24, lean);
			float flash = (1.0 - smoothstep(0.006, 0.018, abs(cut))) * lean * (1.0 - lean) * 4.0;
			vec3 steel = mix(trim, vec3(0.027, 0.074, 0.088), key);
			paint = mix(steel, vec3(0.67, 0.18, 0.024), brass);
			paint += vec3(0.46, 0.24, 0.07) * rim + vec3(1.9, 1.36, 0.62) * flash * brass;
			paint += vec3(0.04, 0.66, 0.54) * step(0.9, COLOR.b);
			if (dash && panel.y < -0.056 && panel.y > -0.158) {
				float arrow = panel.x + 0.76 * abs(panel.y + 0.107);
				paint += vec3(0.018, 0.19, 0.18) * (1.0 - smoothstep(0.008, 0.012, abs(abs(arrow - 0.02) - 0.031)));
			}
			ALBEDO = paint;
		}
		ALBEDO *= mix(1.0, 0.1 * edge, coverage);
		EMISSION = mix(trim, paint, edge) * coverage;
	} else {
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
		vec3 dye = paint.rgb * (0.82 + 1.65 * paint.g);
		float lid = paper.y + (paper.x - 991.0) * 0.22 * near_eye;
		if (lid < 392.0 + blink * 60.0 && near_eye + far_eye > 0.1 && blink > 0.0) dye = trim;
		if (paper.x < 918.0 && paper.y > jaw - 7.0) dye = trim;
		ALBEDO *= 1.0 - coverage;
		EMISSION = mix(trim, dye, paint.a) * coverage;
	}
}
"""

var facing := PI
var printed := false
var _cant := 0.0
var _originals: Dictionary[MeshInstance3D, Material] = {}
var _finishes: Dictionary[MeshInstance3D, ShaderMaterial] = {}
var _dressed := false
var _ink: ShaderMaterial
var _cloth: ShaderMaterial
var _metal: ShaderMaterial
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
	_cloth = ShaderMaterial.new()
	_cloth.shader = Shader.new()
	_cloth.shader.code = INK
	if InkOutline.enabled:
		_cloth.next_pass = InkOutline.ink("pilot")
	if printed:
		_ink = ShaderMaterial.new()
		_ink.shader = _cloth.shader
		_ink.set_shader_parameter("printed", true)
		_ink.set_shader_parameter("portrait", load(style.print))
	for part: MeshInstance3D in pilot.find_children("*", "MeshInstance3D", true, false):
		_finishes[part] = _ink if printed and part == meshes[0] else _cloth
	_metal = ShaderMaterial.new()
	_metal.shader = _cloth.shader
	_metal.set_shader_parameter("control", true)
	var pod := pilot.get_parent()
	for slot in [BallLooks.COCKPIT_NODE, BallLooks.COCKPIT_RIG_NODE + "/YokeRig", BallLooks.COCKPIT_RIG_NODE + "/GaugeCluster"]:
		var grip := pod.get_node_or_null(slot) as MeshInstance3D
		if grip != null:
			_finishes[grip] = _metal
	for part in _finishes:
		_originals[part] = part.material_override


func pose(on: bool) -> void:
	active = on
	advance(0.0, false, 0.0)


func advance(delta: float, moving: bool, orbit: float) -> void:
	if _finishes.is_empty():
		return
	var dressed := active and orbit < 0.45
	if _dressed != dressed:
		_dressed = dressed
		for part in _finishes:
			part.material_override = _finishes[part] if dressed else _originals[part]
	_clock = fmod(_clock + delta, 7.0) if active and moving and orbit <= 0.0 else 0.0
	var glance := smoothstep(0.52, 0.65, _clock) - smoothstep(1.62, 1.87, _clock)
	_turn = smoothstep(0.6, 0.99, _clock) - smoothstep(1.72, 2.23, _clock)
	var coverage := 1.0 - smoothstep(0.0, 0.45, orbit)
	_metal.set_shader_parameter("lean", _turn)
	_metal.set_shader_parameter("coverage", coverage)
	_cloth.set_shader_parameter("coverage", coverage)
	if printed:
		_ink.set_shader_parameter("coverage", coverage)
		_ink.set_shader_parameter("glance", glance)
		_ink.set_shader_parameter("blink", 1.0 - smoothstep(0.01, 0.09, absf(_clock - 1.76)))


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
