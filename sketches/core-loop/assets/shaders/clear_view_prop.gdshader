shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Posts, catwalk and ladders lean in over the bowl's lip. They open with the wall behind them.
#define CHASE_LIP_INSET 1.8
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

instance uniform float rout_fade = 0.0;
// Nothing of this body is drawn nearer to the lens than this.
uniform float clear_m;
// A post beside the ball stays whole. It opens only where it hides the ball itself.
uniform bool slender;
uniform vec4 paint : source_color = vec4(1.0);
uniform vec3 glow : source_color;
uniform float energy;
uniform float rough;
uniform float metal;
uniform float rim;
uniform float rim_tint;
uniform float relief;
uniform bool vertex_paint;
// The mesh's own colours are screen colours and have to be made linear first.
uniform bool vertex_srgb;
uniform bool triplanar;
uniform bool double_sided;
uniform bool unlit;
uniform vec3 tile;
uniform vec3 offset;
uniform sampler2D pigment : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
varying vec3 point;
varying vec3 weights;

void vertex() {
	UV = UV * tile.xy + offset.xy;
	if (triplanar) {
		point = VERTEX * tile + offset;
		point.y *= -1.0;
		weights = abs(NORMAL);
		weights /= dot(weights, vec3(1.0));
		TANGENT = normalize(vec3(0., 0., -1.) * weights.x + vec3(1., 0., 0.) * (weights.y + weights.z));
		BINORMAL = normalize(vec3(0., -1., 0.) * (weights.x + weights.z) + vec3(0., 0., 1.) * weights.y);
	}
}

vec3 mesh_tone(vec3 tone) {
	return vertex_srgb ? mix(pow((tone + 0.055) / 1.055, vec3(2.4)), tone / 12.92, lessThan(tone, vec3(0.04045))) : tone;
}

vec3 sample_paint(sampler2D tex, vec2 uv) {
	if (!triplanar) { return texture(tex, uv).rgb; }
	return texture(tex, point.xy).rgb * weights.z + texture(tex, point.xz).rgb * weights.y
		+ texture(tex, point.zy * vec2(-1., 1.)).rgb * weights.x;
}

bool hides_ball(vec3 eye, mat4 view, vec2 pixel) {
	vec3 ball = (view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (horde_sight_ball.w <= 0.0 || ball.z >= -0.1 || eye.z <= ball.z) { return false; }
	float share = eye.z / ball.z;
	float off = length(eye.xy - ball.xy * share) / (share * horde_sight_ball.w);
	return smoothstep(1.1, 1.5, off) <= fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}

void fragment() {
	if (!IN_SHADOW_PASS && (length(VERTEX) < clear_m || lens_cut(VERTEX, FRAGCOORD.xy) || (!FRONT_FACING && !double_sided)
			|| (slender ? hides_ball(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) : chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)))) { discard; }
	if (!IN_SHADOW_PASS && rout_fade > 0.0 && fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) < rout_fade) { discard; }
	// NORMAL already faces the lens on both sides: the engine turns it for back faces in a cull_disabled shader.
	vec3 base = paint.rgb * sample_paint(pigment, UV) * (vertex_paint ? mesh_tone(COLOR.rgb) : vec3(1.0));
	ALBEDO = unlit ? vec3(0.0) : base;
	EMISSION = unlit ? base : glow * energy;
	ROUGHNESS = rough * sample_paint(grain, UV).r;
	METALLIC = metal;
	if (rim > 0.0) {
		RIM = rim;
		RIM_TINT = rim_tint;
	}
	if (relief > 0.0) {
		NORMAL_MAP = sample_paint(bumps, UV);
		NORMAL_MAP_DEPTH = relief;
	}
}
