shader_type spatial;
render_mode cull_back;
#define ROCK_DEPTH
// The bake puts this skin up to 0.3 m behind its solid. A third of the rock's 0.3 m keeps both within the 0.4 m of docs/DESIGN.md.
#define DEPTH_MOVED 0.33

#include "res://assets/park/cliff_lens.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/calm_rock.gdshaderinc"
#include "res://assets/shaders/stone_light.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && rock_opens(CAMERA_POSITION_WORLD, v_world, VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, SCREEN_UV, FRAGCOORD.xy)) {
		discard;
	}
	vec3 lie = rock_lie(VERTEX, NORMAL, VIEW);
	// Sand lies deep in the sheltered back of a ledge and thins out unevenly towards its edge.
	float drift = world_patch(v_world.xz * 0.7) + 0.5 * world_patch(v_world.xz * 2.3) - 0.75;
	vec4 paint = paint_in_range(COLOR);
	float cover = 0.85 * smoothstep(0.02, 0.38, 1.0 - paint.r + 0.45 * drift);
	vec3 face = normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz);
	float calm = calm_share(-VERTEX.z);
	vec3 across = dFdx(v_world);
	vec3 upward = dFdy(v_world);
	Surface rock = Surface(vec3(0.2), face, 0.95, 1.0);
	vec2 shade = vec2(1.0);
	// Where nothing of the near rock is left, it is not worked out either.
	if (calm < 1.0) {
		rock = world_rock(v_world, face, cover, 0.0, v_world, IN_SHADOW_PASS ? vec3(0.0) : v_world - CAMERA_POSITION_WORLD, shade);
	}
	if (calm > 0.0) {
		vec3 flows = calm_layers(v_world, max(length(across), length(upward)), vec3(0.285, 0.255, 0.245), vec3(0.135, 0.125, 0.135));
		rock = Surface(mix(rock.albedo, flows, calm), normalize(mix(rock.normal, face, calm)), mix(rock.roughness, 0.95, calm), mix(rock.occlusion, 1.0, calm));
	}
	// Where a panel came off the rock is young, paler and has no dark varnish yet.
	vec3 young = mix(rock.albedo, vec3(0.46, 0.29, 0.20), 0.55);
	rock.albedo = mix(rock.albedo, young, paint.g) * mix(0.5, 1.0, paint.r);
	rock.occlusion *= paint.r;
	// The top of a mine's bench is the ground beside it. It breaks off in lumps where it falls away.
	float flat_up = world_facet(v_world, face).y;
	vec2 dx = dFdx(v_world.xz);
	vec2 dy = dFdy(v_world.xz);
	// The mine's scans are cut for walls of twenty metres. Up close a block at a bench's edge needs stone of its own size.
	float close = 1.0 - smoothstep(0.008, 0.020, max(length(across), length(upward)));
	if (world_excavation.z > 0.0 && close > 0.0) {
		vec3 facet = world_facet(v_world, face);
		bool east = abs(facet.x) > abs(facet.z);
		vec2 at = vec2(east ? v_world.z : v_world.x, -v_world.y) / 1.7;
		WorldScan chip = world_plane(world_beds.z, at, vec2(east ? across.z : across.x, -across.y) / 1.7, vec2(east ? upward.z : upward.x, -upward.y) / 1.7,
				east ? WORLD_Z : WORLD_X, -WORLD_Y);
		float grain = clamp(dot(chip.ah.rgb, vec3(0.23, 0.68, 0.09)) / 0.19, 0.40, 1.60);
		rock.albedo *= mix(1.0, grain, 0.80 * close);
		rock.normal = normalize(rock.normal + 0.7 * close * (chip.slope - face * dot(face, chip.slope)));
	}
	if (world_excavation.z > 0.0 && flat_up > 0.4) {
		// One scan in the bench's own colour: the strip is a few metres wide, and the full ground costs ten times this.
		WorldScan dirt = world_flat(world_floor_layers.x, v_world.xz, dx, dy, 2.0);
		float lies = smoothstep(0.45, 0.78, flat_up + 0.3 * drift + 0.24 * (dirt.ah.a - rock.occlusion));
		float value = dot(dirt.ah.rgb, vec3(0.23, 0.68, 0.09)) / 0.055;
		float near = 1.0 - smoothstep(0.03, 0.20, max(length(dx), length(dy)));
		rock.albedo = mix(rock.albedo, mine_bench_tone(v_world.y) * clamp(0.93 * value, 0.42, 1.45) * (1.0 + 0.2 * drift), lies);
		rock.normal = normalize(mix(rock.normal, normalize(face + dirt.slope * mix(0.22, 0.84, near)), lies));
		rock.roughness = mix(rock.roughness, 0.92, lies);
		rock.occlusion = mix(rock.occlusion, 0.72 + 0.28 * dirt.ah.a, lies);
	}
	ALBEDO = rock.albedo;
	AO = rock.occlusion;
	NORMAL = lie;
	ROUGHNESS = mix(STONE_PLAIN_ROUGH, 0.32, water_marks(v_world).x);
	stone_face = NORMAL;
	stone_lean = (VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz - NORMAL;
	stone_rougher = rock.roughness - ROUGHNESS;
	SPECULAR = 0.3;
	depth_shade(shade.x, shade.y, AO, AO_LIGHT_AFFECT);
}
