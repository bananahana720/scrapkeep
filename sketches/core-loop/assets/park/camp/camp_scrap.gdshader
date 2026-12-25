shader_type spatial;
render_mode cull_back;

// Iron, plate, timber and stone.
#include "res://assets/park/camp/camp_scrap.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

void vertex() {
	vec3 n = abs(NORMAL);
	TANGENT = normalize(vec3(n.y + n.z, 0.0, -n.x));
	BINORMAL = normalize(vec3(0.0, n.x + n.z, -n.y));
	share = pow(n, vec3(6.0));
	share /= share.x + share.y + share.z;
	lie = VERTEX / tile_m * vec3(1.0, -1.0, 1.0);
}

void fragment() {
	// The tarp and the pipes open when they come between the lens and the ball.
	if (!carried && !IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || (!IN_SHADOW_PASS && lens_cut(VERTEX, FRAGCOORD.xy))) {
		discard;
	}
	vec3 dirt = COLOR.rgb * weathered;
	float grit = world_patch(lie.xz * tile_m * 3.1 + lie.y * 5.0) - 0.5;
	float rust = smoothstep(0.15, 0.85, dirt.b + 0.5 * grit * step(0.02, dirt.b)) * 0.72;
	float dust = smoothstep(0.10, 0.95, dirt.r + 0.8 * grit * step(0.02, dirt.r)) * 0.66;
	vec3 base = three_sides(look).rgb * tint;
	base = mix(base, stain * (0.7 + 0.6 * dot(base, vec3(1.0))), rust);
	base *= mix(1.0, 0.42, dirt.g);
	ALBEDO = mix(base, DUST, dust);
	METALLIC = metal * (1.0 - rust) * (1.0 - dust);
	ROUGHNESS = mix(three_sides(rough).g * roughness, 0.95, max(dust, rust * 0.7)) * mix(1.0, 0.45, dirt.g * (1.0 - dust));
	NORMAL_MAP = three_sides(relief).xyz;
	NORMAL_MAP_DEPTH = 1.0 - 0.5 * dust;
}
