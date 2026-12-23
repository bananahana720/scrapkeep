shader_type spatial;
render_mode cull_back;

// The canyon wall behind Camp: assets/park/cliff_rock.gdshader with Camp's own place and its last sun.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/camp/camp_light.gdshaderinc"

// The beds are stained by the red dust of the canyon, most where no rain runs.
uniform vec3 rock_tint = vec3(1.14, 0.90, 0.78);
// The canyon floor's own soil, as in camp_ground.gdshader.
uniform vec3 soil_tint = vec3(1.25, 1.36, 1.60);

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - home;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	face *= sign(dot(face, VIEW));
	vec3 lie = normalize(mix(face, NORMAL, smoothstep(0.80, 0.94, dot(face, NORMAL))));
	float drift = world_patch(place.xz * 0.7) + 0.5 * world_patch(place.xz * 2.3) - 0.75;
	vec4 paint = paint_in_range(COLOR);
	float cover = 0.85 * smoothstep(0.02, 0.38, 1.0 - paint.r + 0.45 * drift);
	Surface rock = world_rock(place, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), cover, 0.0);
	rock.albedo *= rock_tint;
	// Sand blown up from the ground beside it (COLOR.g, tools/camp_cliff_bake.gd), in tongues and never on steep rock.
	float sand = COLOR.g * smoothstep(0.30, 0.62, (INV_VIEW_MATRIX * vec4(lie, 0.0)).y);
	vec2 p = place.xz;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	if (sand > 0.05) {
		float wide = world_patch(p / 29.0);
		float mid = world_patch(p / 5.7 + 4.1);
		float ragged = 0.62 * world_patch(p * 0.43) + 0.30 * world_patch(p * 1.3) + 0.14 * world_patch(p * 4.7);
		WorldScan soil = world_scatter(world_floor_layers.x, p, dx, dy, 1.9);
		soil.ah.rgb *= soil_tint * (0.76 + 0.42 * wide) * (0.90 + 0.20 * mid);
		Surface floor_like = world_finish(soil, place, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), max(length(dx), length(dy)), 0.0);
		float drifted = smoothstep(0.0, 0.20, sand * 1.3 - ragged);
		rock.albedo = mix(rock.albedo, floor_like.albedo, drifted);
		rock.normal = normalize(mix(rock.normal, floor_like.normal, drifted));
		rock.roughness = mix(rock.roughness, floor_like.roughness, drifted);
		rock.occlusion = mix(rock.occlusion, floor_like.occlusion, drifted);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	ALBEDO = rock.albedo * mix(0.5, 1.0, paint.r);
	AO = rock.occlusion * paint.r;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
	// Straight evening light washes the red out of the stone a little.
	EMISSION = mix(vec3(dot(rock.albedo, vec3(0.30, 0.59, 0.11))), rock.albedo, 0.80) * last_sun(place, rock.normal, paint.r * paint.r);
}
