shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Ground-conformed painted/dusted landing target ring.
// Scuffed double-edge contrast (dark outer scuff + light inner stencil + radial notches)
// reads clearly in greyscale on red sand, dark basalt, and pale cloud deck.
uniform vec4 chalk_color : source_color = vec4(0.95, 0.91, 0.80, 1.0);
uniform vec4 scuff_color : source_color = vec4(0.14, 0.13, 0.12, 1.0);
uniform float pulse_phase = 0.0;
uniform float pulse_amp = 1.0;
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
	// UV.x is normalized angle [0..1), UV.y is normalized radius [0..1] (center -> outer edge).
	float r = UV.y;
	float angle = UV.x * 6.2831853;
	float grit = noise(vec2(cos(angle) * 5.0, sin(angle) * 5.0) * 1.4 + r * 6.0);
	float scuff = smoothstep(0.18, 0.72, grit);
	// Outer painted stencil ring with 8 radial crosshair notches (shape carrier for CVD/greyscale).
	float notch = smoothstep(0.15, 0.45, abs(sin(angle * 4.0)));
	float outer_band = smoothstep(0.60, 0.66, r) * (1.0 - smoothstep(0.84, 0.90, r));
	float outer_paint = outer_band * mix(0.45, 1.0, notch) * mix(0.62, 1.0, scuff);
	// Dark contrast rim directly outside and inside the stencil so it pops on pale cloud deck too.
	float dark_rim = (smoothstep(0.85, 0.90, r) * (1.0 - smoothstep(0.95, 1.0, r))
		+ smoothstep(0.55, 0.60, r) * (1.0 - smoothstep(0.63, 0.67, r))) * mix(0.55, 0.95, scuff);
	// Slow inward-running dust/paint ripple from outer ring to bullseye.
	float wave_r = fract(r * 1.2 + pulse_phase);
	float ripple = smoothstep(0.10, 0.25, wave_r) * (1.0 - smoothstep(0.25, 0.52, wave_r))
		* (1.0 - smoothstep(0.68, 0.85, r)) * smoothstep(0.06, 0.16, r) * pulse_amp;
	// Subtle swept centre dot.
	float bull = (1.0 - smoothstep(0.10, 0.20, r)) * mix(0.55, 0.95, scuff);
	float chalk_a = clamp(outer_paint + ripple * 0.55 + bull * 0.65, 0.0, 1.0);
	float dark_a = clamp(dark_rim * 0.75 + (1.0 - smoothstep(0.18, 0.26, r)) * 0.35 * (1.0 - bull), 0.0, 1.0);
	float a = max(chalk_a, dark_a);
	vec3 col = mix(scuff_color.rgb, chalk_color.rgb, clamp(chalk_a / max(a, 0.001), 0.0, 1.0));
	ALBEDO = col;
	float cone_keep = chase_coverage(v_eye, VIEW_MATRIX);
	ALPHA = clamp(a * opacity * cone_keep, 0.0, 0.92);
}
