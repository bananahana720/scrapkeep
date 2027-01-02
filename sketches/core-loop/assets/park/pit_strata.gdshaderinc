#include "res://assets/park/far_walls.gdshaderinc"
vec3 p = v_vertex;
// The sliding tailings have no such rim, nor its names.
#ifdef FRAGMENT_PASS
// A bench does not end along a ruler: stones have broken out of its rim. The rock lies on under the ground there. At
// the foot of a wall, where the ground stands steep, it does not, so nothing breaks out.
float rim = textureLod(cliff_mask, on_mask, 0.0).r * 255.0;
if (rim > 90.0 && lies > 0.8) {
	float stone = textureLod(world_ah, vec3(p.xz / 4.2, world_floor_layers.z), log2(float(textureSize(world_ah, 0).x)) - 8.0).a;
	float gone = 0.55 * world_patch(p.xz * 0.55 + 6.0) + 0.75 * stone;
	if (rim > 220.0 - 62.0 * smoothstep(0.35, 1.0, gone)) { discard; }
}
#endif
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 field = world_deposit_at(p);
vec4 masks = world_deposit_masks(p, field, 0.0);
// The incline's rails run on the falls only. On the flat a road is what the park file draws. Wheels carry
// both over the kink where a fall begins, here a few metres and there not at all.
vec2 dragged = vec2(world_patch(p.xz * 0.19 + 5.0), world_patch(p.xz * 0.19 + 27.0)) - 0.5;
dragged += 0.3 * (vec2(world_patch(p.xz * 0.87 + 1.0), world_patch(p.xz * 0.87 + 14.0)) - 0.5);
vec4 there = world_deposit_at(p + vec3(dragged.x, 0.0, dragged.y) * 14.0);
float fall = there.b;
// Under a haul road that comes down to a fall they lead on in under its gravel. Where one passes in front of the foot
// they run out on to it.
float brow = masks.r > 0.0 ? mine_brow(p, field.r) : 0.0;
float bed = masks.r;
// A road that only passes by a fall has no rails to bring along from it.
masks.r *= max(smoothstep(0.10, 0.24, fall) * (1.0 - smoothstep(3.0, 6.0, there.r - field.r) * (1.0 - smoothstep(0.05, 0.15, field.b))), smoothstep(0.08, 0.45, brow));
vec2 run_out = mine_run_out(p, field);
if (run_out.x < 10.0) {
	brow = 0.0;
	// quarry_ground() heaps a ridge between 4.1 and 8.6 metres from a road. Nobody graded this stretch, so it has none:
	// the distance stops short of the ridge, and further out it comes back to what the ground there has.
	float ridge = field.r < 6.0 ? field.r : mix(6.0, 4.0, smoothstep(6.1, 8.6, field.r));
	field.r = mix(min(run_out.x, 4.0), ridge, smoothstep(6.5, 10.0, run_out.x));
	float frayed = run_out.x + 3.2 * (world_patch(p.xz * 0.31 + 3.7) - 0.5) + 1.9 * (world_patch(p.xz * 1.1 + 9.0) - 0.5)
			+ 1.3 * (world_patch(p.xz * 3.1 + 17.0) - 0.5);
	masks.r = mix(bed, (1.0 - smoothstep(2.6, 6.8, frayed)) * run_out.y, smoothstep(0.0, 3.0, field.g));
}
Surface loose = world_unseen(face);
vec4 shine = vec4(0.0);
if (world_soil_shows(facet.y, 0.47, 0.24)) {
	loose = mine_ground(quarry_ground(p, face, masks, field, 0.0), p, face, fall, field.r, brow);
	loose = mine_pool(loose, p, face, normalize(CAMERA_POSITION_WORLD - p), shine);
}
Surface cut = world_unseen(face);
if (world_rock_shows(facet.y, 0.75, 0.24, loose.occlusion)) {
	cut = world_rock(p, face, 0.62, 0.0);
}
float rock = 1.0 - smoothstep(0.47, 0.75, facet.y + 0.24 * (loose.occlusion - cut.occlusion));
float copper = smoothstep(0.04, 0.23, color_map.g - color_map.r);
vec3 ore = mix(cut.albedo, vec3(0.083, 0.185, 0.158), copper * (1.0 - cut.occlusion));
ALBEDO = mix(loose.albedo, ore, rock);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(loose.normal, cut.normal, rock));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(loose.roughness, cut.roughness, rock);
SPECULAR = mix(0.26, 0.62, shine.w * (1.0 - rock));
EMISSION = shine.rgb * (1.0 - rock);
AO = mix(loose.occlusion, cut.occlusion, rock);
AO_LIGHT_AFFECT = 0.46 * (1.0 - shine.w);
// A pool mirrors the sky by the plain face and roughness, see GROUND_ONCE in park_terrain.gd.
#define GROUND_MIRROR(n, roughness) mine_pool_mirror(p, n, roughness)
