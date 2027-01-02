shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/materials/highdraft/tick_whip.gdshaderinc"

// A long cloth that shows a way on, and the flags at its end. UV is metres across (0 is the middle) and along the way.
// Every way has its own weave, border, and mark. COLOR.r is how far a point hangs free, as on the sailcloth.
uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 cloth : source_color = vec3(0.77, 0.65, 0.46);
uniform vec3 pale : source_color = vec3(0.91, 0.85, 0.72);
uniform vec3 thread : source_color = vec3(0.42, 0.34, 0.25);
uniform float half_width = 4.0;
uniform float mark_step = 9.0;
// 0 chevrons, 1 diamonds, 2 bars.
uniform int mark = 0;

// 0 with "Less motion" on: the cloth hangs still (game.gd).
global uniform float cloth_sway;

varying float loose;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	loose = COLOR.r;
	float sway = sin(TIME * 1.3 + UV.y * 0.6 + VERTEX.z * 0.1) + 0.5 * sin(TIME * 2.7 + UV.y * 1.1);
	VERTEX += NORMAL * loose * loose * sway * 0.6 * cloth_sway + tick_whip(NORMAL, loose);
}

void fragment() {
	vec2 px = max(fwidth(UV), vec2(0.0001));
	float out_to = abs(UV.x) / half_width;
	float at = (fract(UV.y / mark_step) - 0.5) * mark_step;
	float d;
	if (mark == 0) {
		d = abs(at + abs(UV.x) * 0.8 - half_width * 0.4) - 0.75;
	} else if (mark == 1) {
		d = abs(at) * 0.75 + abs(UV.x) - half_width * 0.62;
	} else {
		d = abs(at) - 0.85;
	}
	d = max(d, abs(UV.x) - half_width * 0.68);
	float blur = max(px.x, px.y);
	float print = 1.0 - smoothstep(-blur, blur, d);
	// Distinct weave and border per runner so they read apart without hue (0 basket+double hem, 1 twill+ticked hem, 2 rib+wide border).
	float weave_grain = 0.0;
	float border_dark = 0.0;
	float border_cream = 0.0;
	if (mark == 0) {
		weave_grain = sin(UV.x * 16.0) * sin(UV.y * 16.0) * 0.085;
		float h1 = smoothstep(half_width * 0.81 - blur, half_width * 0.81 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.86 - blur, half_width * 0.86 + blur, abs(UV.x)));
		float h2 = smoothstep(half_width * 0.90 - blur, half_width * 0.90 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.94 - blur, half_width * 0.94 + blur, abs(UV.x)));
		border_cream = max(h1, h2);
		border_dark = smoothstep(half_width * 0.86 - blur, half_width * 0.86 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.90 - blur, half_width * 0.90 + blur, abs(UV.x)));
	} else if (mark == 1) {
		weave_grain = sin((UV.x + UV.y) * 18.0) * 0.08;
		float band = smoothstep(half_width * 0.82 - blur, half_width * 0.82 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.93 - blur, half_width * 0.93 + blur, abs(UV.x)));
		float ticks = step(0.45, fract(UV.y * 0.85));
		border_dark = band * (0.45 + 0.55 * ticks);
		border_cream = band * (1.0 - ticks) * 0.6;
	} else {
		weave_grain = sin(UV.x * 22.0) * 0.095;
		border_dark = smoothstep(half_width * 0.78 - blur, half_width * 0.78 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.93 - blur, half_width * 0.93 + blur, abs(UV.x)));
		border_cream = smoothstep(half_width * 0.74 - blur, half_width * 0.74 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.78 - blur, half_width * 0.78 + blur, abs(UV.x)));
	}
	float worn = soft(UV * vec2(1.3, 0.22)) * 0.6 + soft(UV * 0.5) * 0.4;
	float near = 1.0 - smoothstep(0.25, 1.2, blur);
	vec3 colour = cloth * (1.0 + weave_grain * near);
	colour = mix(colour, thread, border_dark * mix(0.60, 0.88, worn));
	colour = mix(colour, pale, max(print * mix(0.48, 0.86, worn), border_cream * mix(0.55, 0.88, worn)));
	colour *= mix(0.80, 1.06, worn);
	colour *= mix(vec3(1.0), texture(weave, UV * 0.25).rgb * 1.20, 0.55 * near);
	// The frayed edge.
	float ragged = 1.0 - 0.06 * soft(vec2(UV.y * 2.3, sign(UV.x) * 3.0)) * (1.0 - loose);
	if (out_to > ragged) {
		discard;
	}
	ALBEDO = colour;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	EMISSION = colour * mix(0.07, 0.24, loose);
}
