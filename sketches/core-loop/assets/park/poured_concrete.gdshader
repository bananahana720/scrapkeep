shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 1's concrete (world_concrete.gdshaderinc) for the built pieces that carry their tones in vertex
// colour: abutments, ledges, training walls, tunnel mouths, halls. Grey vertex colour sets how light the
// pour is; a saturated one is paint on it. Water runs down the upright faces and dry silt lies on the flats.
// A piece that stands on level ground gives its foot height, and its foot is splashed and sanded there.

#include "res://assets/shaders/world_concrete.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Camp pieces copy this material and darken or light their copy through it.
uniform vec4 tint_color : source_color = vec4(1.0);
instance uniform float foot_y = -100000.0;
// Off for a piece whose slabs are cast with joints of their own, at their own angle.
uniform float slab_joints = 1.0;

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	Pour s = world_concrete(world, n);

	float high = max(COLOR.r, max(COLOR.g, COLOR.b));
	float sat = (high - min(COLOR.r, min(COLOR.g, COLOR.b))) / max(high, 0.001);
	float plain = 1.0 - smoothstep(0.22, 0.45, sat);
	float lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	float grain = clamp(dot(s.albedo, vec3(0.2126, 0.7152, 0.0722)) / 0.40, 0.55, 1.35);
	vec3 poured = s.albedo * min(lum / 0.36, 1.25);
	vec3 paint = COLOR.rgb * mix(1.0, grain, 0.7);
	vec3 albedo = mix(paint, poured, plain * 0.85);

	float upright = 1.0 - smoothstep(0.5, 0.8, abs(n.y));
	float along = abs(n.x) > abs(n.z) ? world.z : world.x;
	float run = smoothstep(0.58, 0.82, world_patch(vec2(along * 1.3, world.y * 0.05)) * 0.65 + world_patch(vec2(along * 0.21, 4.0)) * 0.5);
	albedo = mix(albedo, albedo * vec3(0.5, 0.45, 0.38), upright * run * plain * 0.8);
	// The pour brings its own joints to upright faces; a flat slab gets them here.
	vec2 bay = fract(world.xz / 6.0) * 6.0;
	vec2 to_joint = min(bay, 6.0 - bay);
	float joint = concrete_line(min(to_joint.x, to_joint.y), 0.09, s.pixel) * smoothstep(0.85, 0.93, abs(n.y));
	albedo *= 1.0 - 0.45 * slab_joints * joint * plain;
	float silt = smoothstep(0.93, 0.99, n.y) * smoothstep(0.5, 0.75, world_patch(world.xz / 5.0) + 0.2 * (world_patch(world.xz * 1.3) - 0.5));
	albedo = mix(albedo, vec3(0.33, 0.25, 0.16), silt * plain * 0.5);
	// Rain splash has stained the foot, and the wind has banked sand against it.
	float above = world.y - foot_y + 0.5 * (world_patch(vec2(along * 0.9, 3.0)) - 0.5) + 0.14 * (world_patch(vec2(along * 5.0, 9.0)) - 0.5);
	float splash = (1.0 - smoothstep(0.2, 1.6, above)) * upright;
	float sand = (1.0 - smoothstep(0.2, 0.55, above)) * upright;
	albedo = mix(albedo, albedo * vec3(0.68, 0.54, 0.42), splash * 0.75);
	albedo = mix(albedo, vec3(0.39, 0.215, 0.11) * (0.85 + 0.3 * world_patch(world.xz * 4.0 + world.y)), sand * 0.9);

	ALBEDO = albedo * tint_color.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(s.normal, 0.0)).xyz);
	ROUGHNESS = mix(s.roughness, 0.98, max(silt, sand));
	SPECULAR = 0.3;
	AO = s.occlusion;
	AO_LIGHT_AFFECT = 0.3;
}
