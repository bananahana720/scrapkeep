extends RefCounted

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const EDGE := preload("res://src/world/park/dam_edge.gdshader")
const EDGE_ALPHA := 0.55


# The share of its own movement a sheet of water keeps under the player's settings.
static func motion() -> float:
	return 0.0 if MotionPrefs.reduced_motion or FlashGuard.on else 1.0


static func river_material(length_m := 0.0, breadth := 84.0, flooded := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform float motion = 1.0;
uniform float front = 0.0;
uniform float breadth;
uniform float sheet_length;
uniform bool flooded;
uniform float keep_center = 0.0;
uniform float roll_over;
varying float run;
void vertex() {
	run = VERTEX.z;
}
uniform vec3 deep : source_color = vec3(0.07, 0.31, 0.35);
uniform vec3 crest : source_color = vec3(0.82, 0.94, 0.90);
void fragment() {
	float s = flooded ? UV.y * sheet_length : UV.y;
	float x = (UV.x - 0.5) * breadth;
	float t = TIME * motion;
	float direction = s < 0.0 && front < 140.0 ? -1.0 : 1.0;
	float h = s - t * (flooded ? 2.0 : 16.0 * direction);
	float w = sin(x * 1.35 + sin(h * 0.15 - t) * 0.45);
	float runnel = sin(x * 3.1 + w + 0.55 * sin(h * 0.31));
	float ripple = sin(x * 0.65 + h * 0.54 + 1.65 * runnel);
	float cap = sin(h * 1.55 + runnel + w * 2.0);
	float lip = smoothstep(0.38, 0.50, abs(UV.x - 0.5));
	float froth = smoothstep(1.22, 1.58, ripple * 0.80 + cap * 0.4 + runnel * 0.6 + w * 0.4 + lip);
	float white = sin(x * 7.2 + h * 1.15 + runnel * 2.3) * sin(h * 3.2 - 3.0 * w);
	float glint = smoothstep(0.84, 0.99, runnel) * smoothstep(-0.1, 0.6, white + ripple * 0.48);
	froth = smoothstep(0.30, 0.85, froth + white * 0.41);
	vec3 water = mix(deep, vec3(0.12, 0.47, 0.48), 0.45 + w * 0.25 + ripple * 0.20);
	float rim = sheet_length > 0.0 ? 1.0 - smoothstep(0.0, 3.5, min(s, sheet_length - s)) : 1.0;
	if (flooded) { rim = 0.0; }
	ALBEDO = mix(water, crest, rim * min(1.0, froth + glint * 0.54 + lip * 0.24));
	float flow = 1.0 - smoothstep(front - 5.0, front + 1.0, abs(s) + 2.0 * w + runnel);
	// The race fans out into the reservoir. Leave a broken ribbon of foam.
	float pool = smoothstep(roll_over, roll_over + 30.0, run);
	float body = mix(0.61, 0.08, pool);
	ALPHA = flow * (flooded ? 0.48 : body + froth * 0.32) * mix(chase_coverage(VERTEX, VIEW_MATRIX), 1.0, keep_center);
}"""
	if length_m > 0.0:
		mat.set_shader_parameter("sheet_length", length_m)
		mat.set_shader_parameter("breadth", breadth)
		mat.set_shader_parameter("front", length_m + 10.0)
		mat.set_shader_parameter("roll_over", length_m)
		mat.set_shader_parameter("flooded", flooded)
	mat.set_shader_parameter("motion", motion())
	return mat


# The broken edge of the running water. The dam makes it while the game still loads, so it stands in a file that is read
# by then: whoever loads a script that is being read on a worker stands still until that is done.
static func edge_material(alpha := EDGE_ALPHA, is_live := true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = EDGE
	mat.set_shader_parameter("opacity", clampf(alpha + (0.22 if is_live else 0.08), 0.0, 0.92))
	mat.set_shader_parameter("live", 1.0 if is_live else 0.0)
	mat.set_shader_parameter("motion", motion())
	return mat
