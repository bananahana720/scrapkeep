shader_type spatial;

// Copper cladding and glazed ceramic aprons. Keep seams in each flume's
// own frame, so that a run of inclined spans reads as one pressure line.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool gallery = false;
varying vec3 local;
varying vec3 axis;
varying vec3 world;

void vertex() {
	local = VERTEX;
	axis = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 side = abs(normalize(axis));
	vec2 uv = side.y > 0.7 ? local.xz : (side.x > side.z ? local.zy : local.xy);
	vec2 rain = vec2(world.x * 0.77 + world.z, world.y + 0.16 * world.x);
	vec3 runoff = texture(erosion, rain * vec2(0.19, 0.037)).rgb;
	vec3 scratches = texture(erosion, uv * vec2(0.84, 0.46) + 0.21 * runoff.rb).rgb;
	vec3 scale = texture(erosion, uv * 0.095).rgb;
	float patina = smoothstep(0.33, 0.63, 0.42 * runoff.g + 0.25 * scale.g + 0.33 * scratches.g);
	float fade = 1.0 - smoothstep(60.0, 211.0, length(VERTEX));
	float upright = 1.0 - smoothstep(0.41, 0.76, side.y);
	vec2 size = gallery ? vec2(3.0, 4.0) : vec2(4.0, 2.0);
	vec2 seam = abs(fract(uv / size + 0.5) - 0.5) * size;
	float edge = min(seam.x, seam.y);
	float lip = (1.0 - smoothstep(0.033, 0.11, abs(edge - 0.12))) * fade;
	float joint = (1.0 - smoothstep(0.008, 0.069, edge)) * fade;
	float peg = (1.0 - smoothstep(0.034, 0.101, length(seam - vec2(0.185)))) * fade;
	float trim = 1.0 - smoothstep(0.118, 0.29, abs(fract((local.z + 0.25) / 10.0 + 0.5) - 0.5) * 10.0);
	float rail = 1.0 - smoothstep(0.08, 0.19, abs(local.y - 7.67));
	float stripe = clamp(rail + trim, 0.0, 1.0);
	float glass = 0.0;
	float band = 0.0;
	vec3 clay = mix(vec3(0.192, 0.057, 0.028), vec3(0.624, 0.298, 0.092), scale.r);
	vec3 verdigris = mix(vec3(0.027, 0.087, 0.114), vec3(0.052, 0.345, 0.337), patina);
	vec3 base = mix(clay, verdigris, 0.78 + 0.15 * patina);
	if (gallery) {
		// Air slots below the overhanging eaves and a salt-bleached sill.
		float high = abs(local.y - 5.46);
		glass = (1.0 - smoothstep(0.64, 0.74, high)) * smoothstep(0.20, 0.33, seam.x) * upright;
		band = (1.0 - smoothstep(1.03, 1.19, high)) * upright;
		stripe = (1.0 - smoothstep(0.06, 0.19, abs(high - 1.10))) * upright;
		vec3 plaster = mix(vec3(0.34, 0.235, 0.149), vec3(0.86, 0.691, 0.445), scale.g);
		base = mix(verdigris, plaster, smoothstep(1.1, 1.32, local.y));
		base = mix(base, verdigris, band);
		base = mix(base, vec3(0.024, 0.071, 0.088), glass);
	} else {
		// Exposed ribs at the neck of the open flume.
		base = mix(base, clay, smoothstep(4.74, 5.0, local.y) * upright);
		base = mix(base, vec3(0.348, 0.223, 0.106), 0.52 * smoothstep(0.66, 0.94, axis.y));
	}
	vec3 hot_edge = vec3(0.94, 0.498, 0.158);
	base = mix(base, hot_edge, min(1.0, stripe + 0.77 * peg));
	float scratch = smoothstep(0.64, 0.815, 0.77 * scratches.g + 0.23 * runoff.r);
	base = mix(base, clay, 0.65 * scratch);
	// Smaller embossed fittings in these models have hand-painted faces.
	float paint = smoothstep(0.10, 0.26, max(COLOR.r, max(COLOR.g, COLOR.b)));
	base = mix(base, COLOR.rgb, paint * 0.72);
	base *= 0.69 + 0.59 * runoff.g + 0.27 * scratches.r;
	base *= 1.0 - 0.72 * joint + 0.46 * lip;
	ALBEDO = base;
	EMISSION = base * (vec3(0.32, 0.26, 0.21) + vec3(0.25, 0.14, 0.063) * stripe)
			+ vec3(0.038, 0.115, 0.146) * glass * (0.66 + 0.37 * runoff.g);
	ROUGHNESS = clamp(0.41 + 0.23 * patina + 0.16 * scratches.r - 0.27 * glass - 0.24 * stripe, 0.24, 0.86);
	METALLIC = (gallery ? 0.12 : 0.46) + 0.18 * stripe - 0.08 * patina;
	AO = 1.0 - 0.37 * joint - 0.24 * band;
	AO_LIGHT_AFFECT = 0.57;
}
