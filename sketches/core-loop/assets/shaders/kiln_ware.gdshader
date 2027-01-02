shader_type spatial;
render_mode diffuse_burley;

// Brick, iron, wood and salt of the glass places. The scan is laid on from three sides in the piece's own metres, and the
// mesh's colours say what lies on it: red ash and dust, blue soot. One shader, a material for each stuff.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

uniform sampler2D pigment : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dust : source_color = vec3(0.42, 0.40, 0.38);
uniform float per_metre = 0.4;
uniform float relief = 1.0;
uniform float metal;
uniform float rough = 1.0;
uniform float dusty = 0.55;
uniform float sooty = 0.8;
uniform vec3 glow : source_color = vec3(0.0);

varying vec3 at;
varying vec3 weights;

void vertex() {
	at = VERTEX * per_metre;
	weights = pow(abs(NORMAL), vec3(4.0));
	weights /= dot(weights, vec3(1.0));
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * weights.x + vec3(1.0, 0.0, 0.0) * (weights.y + weights.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * (weights.x + weights.z) + vec3(0.0, 0.0, -1.0) * weights.y);
}

vec3 laid(sampler2D scan) {
	return texture(scan, at.xy * vec2(1.0, -1.0)).rgb * weights.z + texture(scan, at.xz).rgb * weights.y + texture(scan, at.zy * vec2(-1.0, -1.0)).rgb * weights.x;
}

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}
	vec3 scan = laid(pigment);
	float ragged = scan.g - 0.4;
	float soot = smoothstep(0.35, 0.9, COLOR.b + ragged * 0.6);
	float ash = smoothstep(0.35, 0.95, COLOR.r + ragged * 0.7);
	vec3 base = mix(scan * tint, vec3(0.022, 0.020, 0.021), soot * sooty);
	ALBEDO = mix(base, dust, ash * dusty);
	METALLIC = metal * (1.0 - ash * dusty);
	ROUGHNESS = clamp(laid(grain).r * rough + 0.25 * soot, 0.08, 1.0);
	NORMAL_MAP = laid(bumps);
	NORMAL_MAP_DEPTH = relief;
	EMISSION = glow;
}
