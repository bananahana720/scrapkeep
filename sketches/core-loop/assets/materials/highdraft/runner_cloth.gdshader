shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/materials/highdraft/tick_whip.gdshaderinc"

// A long cloth that shows a way on, and the flags at its end. UV is metres across (0 is the middle) and along the way.
// Every way has its own mark as well as its own colour. COLOR.r is how far a point hangs free, as on the sailcloth.
uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 cloth : source_color = vec3(0.66, 0.24, 0.15);
uniform vec3 pale : source_color = vec3(0.98, 0.90, 0.72);
uniform float half_width = 4.0;
uniform float mark_step = 9.0;
// 0 chevrons, 1 diamonds, 2 bars.
uniform int mark = 0;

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
	VERTEX += NORMAL * loose * loose * sway * 0.6 + tick_whip(NORMAL, loose);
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
	float hem = smoothstep(half_width * 0.84 - blur, half_width * 0.84 + blur, abs(UV.x)) * (1.0 - smoothstep(half_width * 0.93 - blur, half_width * 0.93 + blur, abs(UV.x)));
	float worn = soft(UV * vec2(1.3, 0.22)) * 0.6 + soft(UV * 0.5) * 0.4;
	vec3 colour = mix(cloth, pale, max(print, hem) * mix(0.72, 1.0, worn));
	colour *= mix(0.80, 1.08, worn);
	colour *= mix(vec3(1.0), texture(weave, UV * 0.25).rgb * 1.22, 0.5 * (1.0 - smoothstep(0.25, 1.2, blur)));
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
