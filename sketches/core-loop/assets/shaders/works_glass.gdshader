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
uniform vec3 horizon : source_color = vec3(0.86, 0.80, 0.70);
uniform vec3 zenith : source_color = vec3(0.42, 0.62, 0.78);
uniform vec3 ground : source_color = vec3(0.52, 0.26, 0.16);

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void vertex() {
	size = UV2;
	seed = COLOR.r;
	lit = COLOR.g;
	// No two panes sit quite the same in their putty, so each mirrors another piece of sky.
	NORMAL = normalize(NORMAL + (vec3(fract(seed * 17.3), fract(seed * 41.7), fract(seed * 73.1)) - 0.5) * 0.30);
}

void fragment() {
	// A stone went through some panes: a star of cracks with teeth left in the putty.
	float broken = step(0.72, fract(seed * 53.9));
	vec2 from_hit = UV - size * (0.35 + 0.3 * vec2(fract(seed * 11.3), fract(seed * 29.1)));
	// Straight cuts between points that lie at any distance, at uneven angles.
	const float RAYS = 9.0;
	float turn = (atan(from_hit.y, from_hit.x) / TAU + 0.5) * RAYS;
	turn += 0.38 * sin(turn * TAU / RAYS * 2.0 + seed * 71.0) + 0.24 * sin(turn * TAU / RAYS * 5.0 + seed * 37.0);
	turn = mod(turn, RAYS);
	float ray = floor(turn);
	vec2 tips = vec2(ray, mod(ray + 1.0, RAYS));
	tips = 0.30 + 1.15 * fract(sin((tips + seed * 90.0) * 12.9) * 4375.5);
	float step_angle = TAU / RAYS;
	float past = fract(turn) * step_angle;
	float jag = sin(step_angle) / (sin(step_angle - past) / tips.x + sin(past) / tips.y);
	float gone = min(size.x, size.y) * (0.38 + 0.4 * fract(seed * 87.1)) * jag * broken - length(from_hit);
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || (gone > 0.0 && lit < 0.5)) {
		discard;
	}
	vec4 wear = texture(wear_tex, UV / 2.3 + seed * vec2(31.0, 17.0));
	vec4 wave = texture(wear_tex, UV / 7.0 + seed * vec2(5.0, 11.0));
	NORMAL = normalize(NORMAL + vec3(wave.r - 0.5, wave.g - 0.5, 0.0) * 0.35);
	vec2 rim = min(UV, size - UV);
	float edge = min(rim.x, rim.y);
	// Dirt gathers in the corners and along the lower bar, more on some panes than on others.
	float thick = 0.03 + 0.22 * pow(fract(seed * 23.9), 2.0);
	float caked = (1.0 - smoothstep(0.0, thick, edge - 0.5 * thick * (wear.r - 0.3))) * (0.35 + 0.65 * smoothstep(size.y * 0.7, 0.0, UV.y));
	float film = (0.04 + 0.60 * pow(fract(seed * 9.7), 3.0)) * (0.5 + 0.5 * wear.a);
	vec2 net = abs(fract(UV * mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) / 0.09) - 0.5);
	float pixel = length(fwidth(UV)) / 0.09;
	float wire = smoothstep(0.46 - pixel, 0.48, max(net.x, net.y)) * (1.0 - smoothstep(0.3, 1.2, pixel));
	float dust = clamp(caked + film, 0.0, 1.0);
	ALBEDO = mix(vec3(0.05, 0.10, 0.09), vec3(0.36, 0.30, 0.23), dust);
	ALBEDO = mix(ALBEDO, vec3(0.08), wire * 0.35);
	ROUGHNESS = mix(0.06, 0.8, dust);
	SPECULAR = 0.6;
	float grazing = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	// What a dark pane shows from outside: a piece of sky or of the red ground, stronger the flatter one looks at it.
	vec3 back = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec3 mirrored = back.y > 0.0 ? mix(horizon, zenith, sqrt(back.y)) : mix(horizon * 0.7, ground, smoothstep(0.0, 0.15, -back.y));
	EMISSION = (1.0 - lit) * mirrored * mix(0.10 + 0.38 * pow(fract(seed * 61.3), 2.0), 0.9, grazing) * (1.0 - 0.8 * dust);
	EMISSION += lit * day * mix(vec3(0.62, 0.86, 0.74), vec3(0.92, 0.66, 0.42), dust) * (1.0 - 0.55 * dust) * (1.0 - wire * 0.45) * 1.35;
	float cut = broken * (1.0 - smoothstep(0.0, 0.018, -gone));
	EMISSION += cut * vec3(0.12, 0.19, 0.17);
	EMISSION = mix(EMISSION, day * 1.6, step(0.0, gone));
	ALPHA = clamp(lit + 0.62 + dust * 0.4 + wire * 0.1 + grazing * 0.4, 0.0, 1.0);
}
