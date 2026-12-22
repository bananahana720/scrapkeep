shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	// Broken edges stay hard. Faces that lie almost alike flow into each other.
	vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	face *= sign(dot(face, VIEW));
	vec3 lie = normalize(mix(face, NORMAL, smoothstep(0.80, 0.94, dot(face, NORMAL))));
	// Sand lies deep in the sheltered back of a ledge and thins out unevenly towards its edge.
	float drift = world_patch(v_world.xz * 0.7) + 0.5 * world_patch(v_world.xz * 2.3) - 0.75;
	float cover = 0.85 * smoothstep(0.02, 0.38, 1.0 - COLOR.r + 0.45 * drift);
	Surface rock = world_rock(v_world, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), cover, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	ALBEDO = rock.albedo * mix(0.5, 1.0, COLOR.r);
	AO = rock.occlusion * COLOR.r;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
