shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Old wired roof glass: green in the thickness, sand caked against the bars, a wire net cast into it.
// UV is the place on the pane in metres, UV2 its size, COLOR.r a number of its own, COLOR.g 1 where one looks
// from a dark room out into the day.

uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying flat vec2 size;
varying flat float seed;
varying flat float lit;
uniform vec3 day : source_color = vec3(0.80, 0.86, 0.88);

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void vertex() {
	size = UV2;
	seed = COLOR.r;
	lit = COLOR.g;
	// No two panes sit quite the same in their putty, so each mirrors another piece of sky.
	NORMAL = normalize(NORMAL + (vec3(fract(seed * 17.3), fract(seed * 41.7), fract(seed * 73.1)) - 0.5) * 0.16);
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec4 wear = texture(wear_tex, UV / 2.3 + seed * vec2(31.0, 17.0));
	vec2 rim = min(UV, size - UV);
	float edge = min(rim.x, rim.y);
	float caked = 1.0 - smoothstep(0.0, 0.32, edge - 0.22 * (wear.r - 0.3));
	float film = (0.10 + 0.55 * fract(seed * 9.7)) * (0.5 + 0.5 * wear.a);
	vec2 net = abs(fract(UV * mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) / 0.09) - 0.5);
	float pixel = length(fwidth(UV)) / 0.09;
	float wire = smoothstep(0.46 - pixel, 0.48, max(net.x, net.y)) * (1.0 - smoothstep(0.3, 1.2, pixel));
	float dust = clamp(caked + film, 0.0, 1.0);
	ALBEDO = mix(vec3(0.10, 0.22, 0.19), vec3(0.42, 0.31, 0.22), dust);
	ALBEDO = mix(ALBEDO, vec3(0.08), wire * 0.7);
	ROUGHNESS = mix(0.06, 0.8, dust);
	SPECULAR = 0.6;
	float grazing = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	EMISSION = lit * day * mix(vec3(0.62, 0.86, 0.74), vec3(0.92, 0.66, 0.42), dust) * (1.0 - 0.55 * dust) * (1.0 - wire * 0.6) * 1.35;
	ALPHA = clamp(lit + 0.42 + dust * 0.5 + wire * 0.4 + grazing * 0.4, 0.0, 1.0);
}
