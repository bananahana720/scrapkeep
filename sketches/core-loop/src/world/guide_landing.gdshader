shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, blend_mix, specular_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Old lime paint where a launch comes down, or around a launcher's mouth: a ring with eight
// gaps and a middle spot, flaked, with two ruts where wheels have run through it. Lit like the
// ground it lies on, so it never glows.
uniform vec4 chalk_color : source_color = vec4(0.85, 0.82, 0.71, 1.0);
uniform vec4 scuff_color : source_color = vec4(0.14, 0.13, 0.12, 1.0);
uniform vec2 run_dir = vec2(0.0, 1.0);
uniform float opacity = 0.88;

varying vec3 v_eye;

void vertex() {
	v_eye = (VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	// UV.x is the angle and UV.y the distance from the middle, both from 0 to 1.
	float r = UV.y;
	float angle = UV.x * 6.2831853;
	vec2 p = vec2(cos(angle), sin(angle)) * r;
	float flake = smoothstep(0.22, 0.5, noise(p * 11.0) * 0.6 + noise(p * 27.0) * 0.4);
	float notch = smoothstep(0.15, 0.45, abs(sin(angle * 4.0)));
	float ring = smoothstep(0.62, 0.67, r) * (1.0 - smoothstep(0.83, 0.88, r)) * notch;
	float spot = 1.0 - smoothstep(0.12, 0.18, r);
	float edge = smoothstep(0.86, 0.9, r) * (1.0 - smoothstep(0.95, 1.0, r)) * 0.55;
	float across = dot(p, vec2(-run_dir.y, run_dir.x));
	float wobble = noise(p * 4.0) * 0.06;
	float rut = 1.0 - smoothstep(0.07, 0.11, abs(abs(across) - 0.3 + wobble));
	float paint = max(ring, spot);
	ALBEDO = mix(scuff_color.rgb, chalk_color.rgb, step(edge, paint));
	ROUGHNESS = 1.0;
	float worn = max(paint, edge) * mix(0.3, 1.0, flake) * (1.0 - rut * 0.9);
	ALPHA = clamp(worn * opacity * chase_coverage(v_eye, VIEW_MATRIX), 0.0, 0.92);
}
