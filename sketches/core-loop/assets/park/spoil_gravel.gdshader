shader_type spatial;

// A spoil heap of crushed rock, in the gravel of the ground it stands on.
// COLOR.r tells stones apart, COLOR.g is the height up the heap, COLOR.b marks loose stones.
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
	vec2 dx = dFdx(v_world.xz);
	vec2 dy = dFdy(v_world.xz);
	WorldScan s = world_gravel(v_world.xz, dx, dy, 0.0);
	// Coarse stones have rolled to the foot; the fresh fines on top are paler.
	float tone = mix(0.84, 1.14, COLOR.g) * mix(1.0, 0.82 + 0.36 * COLOR.r, mix(0.35, 1.0, COLOR.b));
	s.ah.rgb *= vec3(1.89, 1.36, 1.12) * tone;
	Surface g = world_finish(s, v_world, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz),
			max(length(dx), length(dy)), 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(g.normal, 0.0)).xyz);
	ALBEDO = g.albedo;
	AO = g.occlusion;
	ROUGHNESS = g.roughness;
	SPECULAR = 0.3;
}
