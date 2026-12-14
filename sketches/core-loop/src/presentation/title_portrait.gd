extends SkeletonModifier3D

const BallLooks := preload("res://src/presentation/ball_looks.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const CONTOUR_PX := 3.2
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

const PRINT_MASK := """uniform mat4 to_head;
varying float inked;

float on_print(vec3 point) {
	vec3 skull = (to_head * vec4(point, 1.0)).xyz;
	bool glove = abs(point.x) > 0.20 && point.z < -0.28;
	return (skull.z > -0.18 && !glove) ? 1.0 : 0.0;
}
"""
const INK := """shader_type spatial;
render_mode cull_disabled;
""" + PRINT_MASK + """
uniform sampler2D portrait : source_color, filter_linear, repeat_disable;
uniform bool printed;
uniform bool control;
uniform float lean;
uniform vec3 bridge;
uniform float glance;
uniform float blink;
uniform float coverage;
uniform float poster_match;
uniform float warmth;
uniform float signal_light;
varying vec2 face;
varying vec3 panel;

void vertex() {
	panel = VERTEX;
	inked = 0.0;
	if (printed) {
		inked = on_print(VERTEX);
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
		float rim = smoothstep(0.83, 0.87, light);
		float facing = abs(dot(NORMAL, VIEW));
		float edge = control ? smoothstep(0.16, 0.23, facing) : smoothstep(0.24, 0.3, facing);
		vec3 paint;
		if (control) {
			float key = smoothstep(-0.04, 0.01, light);
			bool dash = panel.z < -0.54 && abs(panel.x) < 0.255 && panel.y > -0.22;
			float brass = step(dash ? -0.04 : 0.058, panel.y) * key;
			float cut = panel.x - panel.y * 0.46 - mix(-0.22, 0.24, lean);
			float flash = (1.0 - smoothstep(0.006, 0.018, abs(cut))) * lean * (1.0 - lean) * 4.0;
			vec3 steel = mix(trim, vec3(0.027, 0.074, 0.088), key);
			paint = mix(steel, vec3(0.67, 0.18, 0.024), brass);
			paint += vec3(0.46, 0.24, 0.07) * rim + vec3(1.9, 1.36, 0.62) * flash * brass;
			paint += vec3(0.04, 0.66, 0.54) * step(0.9, COLOR.b) * (1.0 + signal_light);
			if (dash && panel.y < -0.056 && panel.y > -0.158) {
				float arrow = panel.x + 0.76 * abs(panel.y + 0.107);
				float pulse = 1.0 + signal_light * (arrow < 0.02 ? 3.0 : 1.5);
				paint += vec3(0.018, 0.19, 0.18) * pulse * (1.0 - smoothstep(0.008, 0.012, abs(abs(arrow - 0.02) - 0.031)));
			}
			ALBEDO = paint;
		} else {
			vec3 shade = COLOR.rgb * vec3(0.23, 0.19, 0.4) + trim;
			vec3 bounce = COLOR.rgb * vec3(0.91, 0.48, 0.36) + vec3(0.012, 0.008, 0.009);
			vec3 sun = COLOR.rgb * vec3(1.73, 1.12, 0.73) + vec3(0.03, 0.017, 0.005);
			paint = mix(shade, bounce, smoothstep(-0.36, -0.32, light));
			paint = mix(paint, sun, smoothstep(0.13, 0.17, light)) + vec3(0.84, 0.48, 0.14) * rim;
		}
		ALBEDO *= mix(1.0, 0.1 * edge, coverage);
		paint += vec3(0.32, 0.13, 0.025) * warmth * smoothstep(0.34, 0.95, light);
		EMISSION = mix(trim, paint, edge) * coverage;
	} else {
		vec2 paper = vec2(969.0 + face.x * 708.0, 448.0 - face.y * 827.0);
		paper.y -= 35.0 * smoothstep(0.1, 0.26, face.y);
		paper.x += mix(-15.0, 62.0, smoothstep(0.0, 0.18, face.x)) * smoothstep(0.22, 0.45, face.y);
		paper.x += 48.0 * smoothstep(0.13, 0.36, face.x);
		float near_eye = 1.0 - smoothstep(22.0, 51.0, distance(paper, vec2(991.0, 427.0)));
		float far_eye = 1.0 - smoothstep(9.0, 22.0, distance(paper, vec2(874.0, 429.0)));
		paper += vec2(18.0, -8.0) * (glance - 0.74) * (near_eye + 0.46 * far_eye);
		paper = mix(paper, SCREEN_UV * vec2(1600.0, 900.0), poster_match);
		float jaw = 529.0 + max(0.0, paper.x - 853.0) * 0.65;
		float grain = 1.0 - smoothstep(1.4, 2.5, fwidth(paper.x));
		if (paper.x < 923.0 && paper.y > jaw && coverage > 0.98) discard;
		vec4 paint = texture(portrait, (paper - vec2(600.0, 0.0)) / vec2(1000.0, 900.0));
		vec3 dye = paint.rgb * (0.94 + 0.55 * paint.g);
		float cheek = paper.y + (paper.x - 1000.0) * 0.51;
		float notch = max(0.0, 22.0 - abs(paper.x - 1120.0) * 0.7);
		dye *= mix(vec3(1.0), vec3(0.77, 0.52, 0.39), smoothstep(537.0, 540.0, cheek - notch));
		float glimmer = 1.0 - smoothstep(0.0, 105.0, abs(paper.x + paper.y * 0.45 - 1060.0 - 270.0 * warmth));
		dye += vec3(0.42, 0.20, 0.045) * warmth * (glimmer + 0.28) * paint.g;
		dye = mix(dye, paint.rgb, poster_match);
		vec2 dot_grid = fract(vec2(paper.x + paper.y, paper.x - paper.y) / 9.0) - 0.5;
		float dots = 1.0 - smoothstep(0.035, 0.095, dot(dot_grid, dot_grid));
		dye *= 1.0 - 0.31 * dots * grain * (1.0 - smoothstep(0.32, 0.8, paint.g));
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
var _breath := 0.0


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
		var contour := InkOutline.ink("pilot").duplicate() as ShaderMaterial
		contour.set_shader_parameter("ink", Color("0b1b25"))
		contour.set_shader_parameter("width_px", CONTOUR_PX)
		_cloth.next_pass = contour
	if printed:
		_ink = ShaderMaterial.new()
		_ink.shader = _cloth.shader
		if _cloth.next_pass != null:
			var outline := _cloth.next_pass.duplicate() as ShaderMaterial
			outline.shader = Shader.new()
			outline.shader.code = InkOutline.SHADER % [PRINT_MASK, "inked = on_print(VERTEX);", "", "if (inked >= 0.5) discard;"]
			_ink.next_pass = outline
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


func match_poster(weight: float) -> void:
	if _ink != null:
		_ink.set_shader_parameter("poster_match", weight)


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
		var phase := _clock * TAU / 7.0
		_breath = sin(phase * 2.0)
		var warmth := 0.5 - 0.5 * cos(phase * 3.0)
		for finish in [_ink, _cloth, _metal]:
			finish.set_shader_parameter("warmth", warmth)
		_metal.set_shader_parameter("signal_light", pow(0.5 - 0.5 * cos(phase * 6.0), 4.0))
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
	_tip(rig, neck, Quaternion(Vector3.RIGHT, -0.34 + 0.055 * _breath) * Quaternion(Vector3.BACK, 0.035 * _breath))
	_tip(rig, head, Quaternion(Vector3.UP, -0.12 - _turn * 0.065) * Quaternion(Vector3.BACK, _cant) * Quaternion(Vector3.RIGHT, 0.45 - _turn * 0.05))
	var wrist := rig.find_bone("hand.L")
	if wrist >= 0:
		_tip(rig, wrist, Quaternion(Vector3.UP, 0.085 * _breath))
	for side in [-1, 1]:
		var ear := rig.find_bone("ear.L" if side == 1 else "ear.R")
		if ear >= 0:
			var beat := fmod(_clock, 3.5) - (0.86 if side == 1 else 2.37)
			var flick := 1.0 - smoothstep(0.0, 0.22, absf(beat))
			var rebound := 1.0 - smoothstep(0.0, 0.14, absf(beat - 0.25))
			_tip(rig, ear, Quaternion(Vector3.BACK, side * (0.24 * flick - 0.09 * rebound + 0.035 * _breath)))
	rig.set_bone_pose_scale(head, Vector3.ONE * 1.13)
	if _ink != null:
		var skull := rig.get_bone_global_pose(head)
		var to_head := skull.affine_inverse()
		_ink.set_shader_parameter("to_head", to_head)
		if _ink.next_pass != null:
			(_ink.next_pass as ShaderMaterial).set_shader_parameter("to_head", to_head)
		_ink.set_shader_parameter("bridge", skull * Vector3(0.0, 0.08, 0.0))


func _tip(rig: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, parent.inverse() * turn * parent * rig.get_bone_pose_rotation(bone))
