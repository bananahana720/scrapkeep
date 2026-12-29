shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The slope behind the Dam Warden's middle gate (tools/blender/park/sluice_mouth.py). The ball rides up it, so all of it
// lies on the ground and nothing on it is one large bright surface: joints across the way show the speed, the light sits
// in lamps on the frame. UV.x is the layer, UV.y what the piece is.

#include "res://assets/shaders/world_concrete.gdshaderinc"

// 1 with the lamps on its frame burning, 0 with them out and the paint in the dull light of the yard.
instance uniform float lit : hint_range(0.0, 1.0) = 1.0;

const float SLOPE = 1.562;
const float JOINT_M = 4.0;
const vec3 LAMP = vec3(1.0, 0.83, 0.60);

varying vec3 world;
varying vec3 world_normal;
varying flat int kind;

void vertex() {
	kind = int(UV.y + 0.5);
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Up close it lies 5 cm over the ground. The dam's coarser models stand further out, so far off it does too.
	float off = distance(world, CAMERA_POSITION_WORLD);
	VERTEX += NORMAL * (0.045 + max(off - 60.0, 0.0) * 0.004 + UV.x * (0.006 + off * 0.0004));
}

// Metres from here to the lamps at the side and to those at the top.
vec2 to_lamps(vec3 at) {
	float half_wide = mix(16.2, 9.8, clamp((at.z - 614.0) / 18.0, 0.0, 1.0));
	return vec2(half_wide + 0.6 - abs(at.x), (632.4 - at.z) * SLOPE);
}

void fragment() {
	vec3 n = normalize(world_normal);
	Pour s = world_concrete(world, n);
	float grain = clamp(dot(s.albedo, vec3(0.2126, 0.7152, 0.0722)) / 0.40, 0.55, 1.35);
	float along = world.z < 616.0 ? world.z - 616.0 : (world.z - 616.0) * SLOPE;
	vec2 lamps = to_lamps(world);
	vec3 albedo;
	vec3 glow = vec3(0.0);
	float rough = s.roughness;
	float metal = 0.0;
	if (kind == 0) {
		albedo = vec3(0.27, 0.268, 0.262) * grain;
		// Wet in the middle, in narrow broken tracks further out.
		float track = world_patch(vec2(world.x * 0.9, along * 0.035)) * 0.6 + world_patch(vec2(world.x * 2.7 + 7.0, along * 0.09)) * 0.4;
		float wet = smoothstep(0.42, 0.66, track + 0.34 * (1.0 - smoothstep(1.5, 9.0, abs(world.x))) - 0.10);
		albedo *= mix(1.0, 0.56, wet);
		rough = mix(rough, 0.24, wet);
		float in_bay = fract(along / JOINT_M) * JOINT_M;
		float joint = concrete_line(min(in_bay, JOINT_M - in_bay), 0.16, s.pixel);
		// Lime has run out of every joint and dried below it.
		float lime = smoothstep(JOINT_M - 0.75, JOINT_M - 0.1, in_bay) * smoothstep(0.35, 0.75, world_patch(vec2(world.x * 1.6, floor(along / JOINT_M) * 5.0)));
		albedo = mix(albedo, vec3(0.50, 0.49, 0.46) * grain, lime * 0.55);
		albedo *= 1.0 - 0.78 * joint;
		// The lamps' light on it. It leaves the upper floor clearly lighter than a dark machine in front of it.
		float side = exp(-max(lamps.x, 0.0) / 3.2);
		float top = exp(-max(lamps.y, 0.0) / 9.0);
		glow = albedo * LAMP * (0.9 * side * smoothstep(614.5, 618.0, world.z) + 1.5 * top);
	} else if (kind == 3) {
		albedo = mix(vec3(0.10, 0.105, 0.10), LAMP, lit);
		glow = LAMP * 3.2;
	} else {
		vec3 paint = vec3(0.055, 0.075, 0.078);
		if (kind == 2) { paint = vec3(0.52, 0.16, 0.035) * mix(0.4, 1.0, lit); }
		if (kind == 4) { paint = vec3(0.21, 0.085, 0.035); }
		if (kind == 5) { paint = vec3(0.55, 0.50, 0.43); }
		if (kind == 6) { paint = vec3(0.018, 0.022, 0.026); }
		float flake = smoothstep(0.60, 0.74, world_patch(world.xy * 1.9) * 0.7 + world_patch(world.xy * 6.1) * 0.3);
		albedo = mix(paint * mix(1.0, grain, 0.6), vec3(0.17, 0.075, 0.035), kind == 2 ? flake * 0.8 : 0.0);
		rough = kind == 5 ? 0.35 : 0.62;
		metal = kind == 5 ? 0.6 : 0.15;
		glow = albedo * LAMP * 0.7 * exp(-min(abs(lamps.x), max(abs(lamps.y), 0.4)) / 1.6);
	}
	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(kind == 0 ? s.normal : n, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.4;
	EMISSION = glow * lit;
}
