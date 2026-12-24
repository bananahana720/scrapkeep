shader_type spatial;
render_mode cull_back;
// No mark is lit on this: it is not ground a ball rides (ground_light.gdshader).
stencil_mode write, 128;

#include "res://assets/park/cliff_lens.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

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
	Surface rock = world_rock(v_world, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), cover, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	// Where a panel came off the rock is young, paler and has no dark varnish yet.
	vec3 young = mix(rock.albedo, vec3(0.46, 0.29, 0.20), 0.55);
	ALBEDO = mix(rock.albedo, young, paint.g) * mix(0.5, 1.0, paint.r);
	AO = rock.occlusion * paint.r;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
