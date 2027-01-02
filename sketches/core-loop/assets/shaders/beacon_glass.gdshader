shader_type spatial;
stencil_mode write, compare_always, 128;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// The round glass of a big lamp, with its bulb and wire inside (tools/blender/rogues/crane_lamp.py). Out, it is clear glass that
// the day lights. Burning, it only gives light: paint or a reflection on top of the red would wash it out to pink.
#include "res://assets/shaders/ball_sight.gdshaderinc"

uniform vec3 warning : source_color = vec3(1.0, 0.204, 0.125);
// The bulb: its middle in the model, and its radius.
uniform vec3 bulb = vec3(0.0, 5.10, 0.40);
uniform float bulb_radius = 0.21;
// Where its neck comes out of the foot.
uniform float foot = 4.72;
// 0 is out, 1 burns.
instance uniform float inst_lamp : instance_index(3) = 0.0;

varying vec3 spot;
varying vec3 eye;
varying flat vec3 ball_view;

void vertex() {
	spot = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

// How near the line of sight passes to the stretch from a to b.
float passes(vec3 from, vec3 way, vec3 a, vec3 b) {
	vec3 along = b - a;
	vec3 off = from - a;
	float wa = dot(way, along);
	float aa = dot(along, along);
	float t = clamp((dot(off, along) - dot(off, way) * wa) / max(aa - wa * wa, 1e-5), 0.0, 1.0);
	vec3 gap = off - along * t;
	return length(gap - way * dot(gap, way));
}

void fragment() {
	if (!IN_SHADOW_PASS && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, 1.0)) {
		discard;
	}
	vec3 way = normalize(spot - eye);
	float soft = fwidth(spot.x) + fwidth(spot.y) + fwidth(spot.z);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float burn = clamp(inst_lamp, 0.0, 1.0);
	// Rings pressed into the glass over and under a clear band. Far away they are too fine to draw.
	float ringed = smoothstep(0.17, 0.21, abs(spot.y - bulb.y)) * (1.0 - smoothstep(0.012, 0.035, soft));
	float ring = sin(spot.y * TAU / 0.062) * ringed;

	float near_bulb = passes(spot, way, bulb, bulb + vec3(0.0, 0.001, 0.0));
	float neck = passes(spot, way, vec3(bulb.x, foot, bulb.z), bulb);
	float in_ball = 1.0 - smoothstep(bulb_radius - soft, bulb_radius + soft, near_bulb);
	float in_neck = 1.0 - smoothstep(0.095 - soft, 0.095 + soft, neck);
	float in_bulb = max(in_ball, in_neck);
	float wall = in_ball * smoothstep(bulb_radius * 0.80, bulb_radius * 0.97, near_bulb);
	// The brass socket the bulb is screwed into.
	float hit_height = bulb.y + dot(spot - bulb, vec3(0.0, 1.0, 0.0)) + way.y * dot(bulb - spot, way);
	float socket = (1.0 - smoothstep(0.115 - soft, 0.115 + soft, neck)) * (1.0 - smoothstep(-soft, soft, hit_height - bulb.y + bulb_radius));

	// Two posts and the wire bent between them. They turn with the eye, so that the bend is seen from every side.
	vec3 side = normalize(vec3(eye.z - bulb.z, 0.0, bulb.x - eye.x));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 l1 = bulb - side * 0.085 + up * 0.01;
	vec3 l2 = bulb - side * 0.050 + up * 0.085;
	vec3 r2 = bulb + side * 0.050 + up * 0.085;
	vec3 r1 = bulb + side * 0.085 + up * 0.01;
	float wire = min(passes(spot, way, l1, l2), min(passes(spot, way, l2, r2), passes(spot, way, r2, r1)));
	float posts = min(passes(spot, way, bulb - side * 0.03 - up * 0.17, l1), passes(spot, way, bulb + side * 0.03 - up * 0.17, r1));
	float on_wire = in_ball * (1.0 - smoothstep(0.011, 0.017 + soft, wire));
	float on_posts = in_ball * (1.0 - smoothstep(0.006, 0.011 + soft, posts));

	vec3 cold = mix(vec3(0.15, 0.175, 0.165), vec3(0.25, 0.285, 0.27), in_bulb);
	cold = mix(cold, vec3(0.62, 0.68, 0.65), wall * 0.8);
	cold *= 1.0 + 0.35 * ring;
	cold = mix(cold, vec3(0.30, 0.20, 0.08), socket);
	cold = mix(cold, vec3(0.05, 0.045, 0.04), max(on_wire, on_posts));
	// The thick rim of the glass catches the sky.
	cold = mix(vec3(0.46, 0.51, 0.49), cold, smoothstep(0.0, 0.5, facing));

	// Burning, the light falls off from the bulb to the rim, and the rings break it up.
	float reach = 1.0 - smoothstep(bulb_radius * 0.7, bulb_radius * 2.3, near_bulb);
	vec3 hot = warning * mix(0.50, 1.05, reach) * (1.0 + 0.22 * ring);
	hot = mix(hot, warning * 0.62, wall * 0.6);
	hot = mix(hot, warning * 0.30, socket);
	hot = mix(hot, warning * 0.35, on_posts);
	hot = mix(hot, vec3(1.0, 0.66, 0.40), on_wire);

	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * cos(spot.y * TAU / 0.062) * ringed * 0.35);
	ALBEDO = cold * (1.0 - burn);
	EMISSION = hot * burn;
	ROUGHNESS = mix(0.07, 1.0, burn);
	SPECULAR = 0.8 * (1.0 - burn);
	METALLIC = 0.0;
}
