shader_type spatial;
render_mode cull_back;

// The granite pillars of World 3, baked by tools/park_cliff_bake.gd and carved by tools/park_crags.py.
#include "res://assets/park/cliff_lens.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/sun_floor.gdshaderinc"
#include "res://assets/shaders/stone_light.gdshaderinc"

// The brightest of TONES in tools/park_crags.py, and STREAK_MOST of tools/cliff_mesher.gd.
const float TONE_MOST = 1.2;
const float STREAK_MOST = 0.45;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (IN_SHADOW_PASS) {
		// The rim and the ledges are floor. The walls stay where they stand.
		float level = smoothstep(0.6, 0.85, normalize(mat3(MODEL_MATRIX) * NORMAL).y);
		VERTEX -= inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[2].xyz * sun_floor_drop(PROJECTION_MATRIX, INV_VIEW_MATRIX) * level;
	}
}

void fragment() {
	if (!IN_SHADOW_PASS && rock_opens(CAMERA_POSITION_WORLD, v_world, VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, SCREEN_UV, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(rock_lie(VERTEX, NORMAL, VIEW), 0.0)).xyz);
	float shut = 1.0 - COLOR.r;
	// Green says where soil lies on a ledge.
	Surface rock = high_rock(v_world, n, max(COLOR.g, 0.35 + 0.65 * smoothstep(0.05, 0.4, shut)), 0.0, v_world);
	// Every pillar weathered in its own way. Down some of them water runs from the rim, black with lichen or brown with iron.
	rock.albedo *= TONE_MOST * COLOR.a;
	float wet = COLOR.b / STREAK_MOST;
	if (wet > 0.01) {
		float along = v_world.x + v_world.z;
		wet = smoothstep(0.22, 0.62, wet * (0.55 + 0.9 * world_patch(vec2(along * 1.1, v_world.y / 13.0))));
		vec3 rust = mix(vec3(0.40, 0.40, 0.41), vec3(0.74, 0.52, 0.36), smoothstep(0.45, 0.55, world_patch(vec2(along / 41.0, 3.7))));
		rock.albedo *= mix(vec3(1.0), rust, wet);
	}
	// The rim is the edge of the ground and wears its paint.
	float top = smoothstep(0.62, 0.84, n.y + 0.1 * (rock.occlusion - 0.86)) * (1.0 - smoothstep(0.25, 0.6, shut)) * (1.0 - COLOR.g);
	if (top > 0.0) {
		Surface ground = high_ground(v_world, n);
		rock.albedo = mix(rock.albedo, ground.albedo, top);
		rock.normal = mix(rock.normal, ground.normal, top);
		rock.roughness = mix(rock.roughness, ground.roughness, top);
		rock.occlusion = mix(rock.occlusion, ground.occlusion, top);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = STONE_PLAIN_ROUGH;
	stone_face = NORMAL;
	stone_lean = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz) - NORMAL;
	stone_rougher = rock.roughness - ROUGHNESS;
	ALBEDO = rock.albedo * mix(0.42, 1.0, COLOR.r);
	AO = rock.occlusion * COLOR.r;
	AO_LIGHT_AFFECT = 0.3;
	SPECULAR = 0.3;
}
