shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/wall_carries.gdshaderinc"

// The inside of a lava tube: dark glazed rock whose old flow marks run level along the walls,
// broken beds where the roof fell, ochre and grey where water has run down from the land above.
// The beds have the same tilt and the same rust as those in the walls, see basalt_surface.gdshaderinc.
const vec2 BED_DIP = vec2(0.062, -0.081);
const vec3 BED_RUST = vec3(1.72, 1.27, 0.88);
const float BED_M = 2.9;

// The roof itself, which has rock between it and the sun everywhere. The walls of its openings do get sun.
uniform bool roofed = false;

varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	// The roof's curtain hangs far into the walls. A lens in a wall's rock would have it right before it.
	if (!IN_SHADOW_PASS && lies_in_rock(world)) {
		discard;
	}
	vec3 n = normalize(face);
	vec3 w = max(pow(abs(n), vec3(5.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	vec3 dx = dFdx(world);
	vec3 dy = dFdy(world);
	float pixel = max(length(dx), length(dy));
	float fold = world_patch(world.xz / 21.0);
	float cut = world_patch(vec2(world.x - world.z, world.y) / 6.0);

	// Big shapes from one scan, the grain from the tube wall's own.
	WorldScan broad = world_stone(world_beds.z, world, dx, dy, w, 19.0, fold);
	WorldScan skin = world_stone(world_beds.y, world, dx, dy, w, 5.2, cut);
	WorldScan s = world_blend(skin, broad, 0.30 + 0.35 * fold);
	float grey = dot(s.ah.rgb, vec3(0.30, 0.59, 0.11));
	vec3 rock = mix(vec3(grey), s.ah.rgb, 0.45) * vec3(1.02, 0.93, 0.84);

	// The lava stood at many levels on its way out and left a line at each.
	float level = world.y * 1.15 + 1.1 * (fold - 0.5) + 0.5 * cut;
	float line = world_patch(vec2(level * 1.6, dot(world.xz, vec2(0.021, 0.017))));
	float upright = 1.0 - smoothstep(0.45, 0.85, abs(n.y));
	rock *= mix(1.0, 0.72 + 0.62 * line, upright * (1.0 - smoothstep(0.35, 1.2, pixel)));

	// Every bed has rust at its foot, cut off sharp below and fading upward, broken where the roof fell. Lying nearly flat
	// a bed shows wide, on a ledge's face it is a hand high.
	float lie = (world.y + dot(world.xz, BED_DIP) + 1.2 * (fold - 0.5) + 0.34 * (cut - 0.5) + 0.26 * (broad.ah.a - 0.5)) / BED_M;
	float bed = floor(lie);
	float over = fract(lie) * BED_M;
	float soft = clamp(fwidth(lie) * BED_M, 0.01, 1.0);
	float thick = mix(0.10, 0.42, world_grain(vec2(bed, 5.3)));
	float whole = smoothstep(0.40, 0.56, world_patch(vec2(dot(world.xz, vec2(0.79, 0.61)) / 37.0 + 3.7 * bed, dot(world.xz, vec2(-0.61, 0.79)) / 37.0)) + 0.18 * (cut - 0.5));
	float rust = smoothstep(0.0, soft, over) * (1.0 - smoothstep(0.35 * thick, thick + soft, over)) * whole;
	float shade = smoothstep(BED_M - 0.30 - soft, BED_M, over) * whole;
	rock *= mix(vec3(1.0), BED_RUST * 1.12, rust) * (1.0 - 0.34 * shade);

	// Runs of iron and lime below cracks, only where the rock is steep enough for water to run.
	float run = world_patch(vec2((world.x + world.z) * 0.33, world.y * 0.045 + fold * 3.0));
	float ochre = smoothstep(0.60, 0.84, run);
	float lime = smoothstep(0.76, 0.92, world_patch(vec2((world.x - world.z) * 0.41, world.y * 0.06 + 9.0)));
	rock = mix(rock, rock * vec3(1.75, 1.20, 0.72) + vec3(0.020, 0.010, 0.002), ochre * 0.75 * upright);
	rock = mix(rock, rock * 1.25 + vec3(0.050, 0.046, 0.040), lime * 0.5 * upright);

	vec3 slope = s.slope - n * dot(n, s.slope) + 0.8 * (broad.slope - n * dot(n, broad.slope));
	float fine = 1.0 - smoothstep(0.03, 0.30, pixel);
	ALBEDO = rock;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + slope * mix(0.35, 0.95, fine)));
	ROUGHNESS = mix(0.86, s.roughness * 0.8, fine);
	SPECULAR = 0.35;
	AO = 1.0 - 0.5 * (1.0 - smoothstep(0.05, 0.5, broad.ah.a));
	AO_LIGHT_AFFECT = 0.5;
}

// The upper side of a ledge seen from far below is a line a few pixels high. In full sun it read as a pale scratch on the
// rock, so the sun lets go of a face as the eye comes level with it.
const vec2 EDGE_ON = vec2(0.05, 0.26);

// Two things let the sun draw white splinters on this rock: its shadow begins a little behind what casts it, so the upper
// edge of every ledge was lit through the roof, and bumps on a face that is turned away from the sun still caught it.
void light() {
	float open = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		if (roofed && (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y > 0.0) {
			open = 0.0;
		}
		vec3 flat_face = normalize(mat3(VIEW_MATRIX) * face);
		open *= smoothstep(0.0, 0.25, dot(flat_face, LIGHT));
		open *= smoothstep(EDGE_ON.x, EDGE_ON.y, abs(dot(flat_face, VIEW)));
	}
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * open;
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	// GGX without its shadowing term, which this rough rock does not show.
	vec3 between = normalize(VIEW + LIGHT);
	float rough = max(ROUGHNESS * ROUGHNESS, 0.01);
	float near = clamp(dot(NORMAL, between), 0.0, 1.0);
	float spread = near * near * (rough * rough - 1.0) + 1.0;
	SPECULAR_LIGHT += lit * LIGHT_COLOR / PI * 0.04 * rough * rough / (4.0 * spread * spread) * SPECULAR_AMOUNT;
}
