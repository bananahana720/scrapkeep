shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The Dam: World 1's concrete (world_concrete.gdshaderinc) with the history of this wall on it. Water runs
// from under the road ledge, the crest and every outlet sill; the scuppers, gate lips and jib pads bleed
// rust. White vertex colour is bare concrete (times its baked shade); any other colour is paint on it.
// The numbers are those of landmark_dam in tools/blender/park/landmarks.py.

#include "res://assets/shaders/world_concrete.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The wall faces away from the afternoon sun; what the sky and the canyon floor throw back.
uniform float shade_fill = 0.16;

// x of the mouth's centre, sill height, half width.
const vec3 OUTLETS[4] = { vec3(-91.0, 42.0, 6.0), vec3(-25.5, 32.0, 7.5), vec3(31.0, 34.0, 13.0), vec3(117.5, 47.0, 10.0) };
const float SCUPPER_Y = 72.0;
const float SCUPPER_PITCH = 24.0;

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
	float chroma = max(COLOR.r, max(COLOR.g, COLOR.b)) - min(COLOR.r, min(COLOR.g, COLOR.b));
	bool paint = chroma > 0.05 * max(COLOR.r, max(COLOR.g, COLOR.b));
	// The dark of an opening is a hole, not paint: no pour shows through it.
	bool hollow = paint && max(COLOR.r, COLOR.g) < 0.06;
	if (hollow) {
		s.albedo = COLOR.rgb;
		s.normal = n;
		s.roughness = 0.9;
	} else if (paint) {
		// Sprayed on: the joints and runs of the wall still read through it, and it has flaked.
		float grain = dot(s.albedo, vec3(0.2126, 0.7152, 0.0722)) / 0.44;
		float flake = smoothstep(0.74, 0.82, world_patch(world.xy * 1.7) * 0.6 + world_patch(world.xy * 0.31) * 0.5);
		s.albedo = mix(COLOR.rgb * mix(1.0, clamp(grain, 0.55, 1.3), 0.7), s.albedo, flake * 0.8);
	}
	if (abs(n.y) < 0.72) {
		concrete_streak(s, 98.8, 9.0, 0.95);
		concrete_streak(s, 95.6, 16.0, 0.55);
		concrete_streak(s, 119.6, 5.0, 0.8);
		concrete_streak(s, 104.6, 3.0, 0.6);
		for (int i = 0; i < 4; i++) {
			vec3 mouth = OUTLETS[i];
			float off = abs(world.x - mouth.x);
			float down = mouth.y - world.y;
			if (down > 0.0 && off < mouth.z + 14.0) {
				// The plume widens below the sill. Lime dries at its outer edge.
				float wash = world_patch(world.xy * vec2(0.31, 0.13));
				float runs = world_patch(world.xy * vec2(2.4, 0.28));
				float edge = off - mouth.z - min(down * 0.38, 10.0) + 3.6 * (wash - 0.5) + runs;
				float wet = (1.0 - smoothstep(-1.5, 1.0, edge)) * smoothstep(0.0, 2.0, down);
				concrete_streak(s, mouth.y - 1.8, 14.0, wet);
				s.albedo *= mix(vec3(1.0), vec3(0.28, 0.33, 0.31), wet);
				s.roughness = mix(s.roughness, 0.26, wet);
				float lime = concrete_line(abs(edge - 0.75), 0.48, s.pixel);
				s.albedo = mix(s.albedo, vec3(0.8, 0.76, 0.64), lime * runs * smoothstep(0.0, 4.0, down));
			}
			concrete_rust(s, mouth.x - mouth.z * 0.7, mouth.y - 1.8, 0.45, 5.0);
			concrete_rust(s, mouth.x + mouth.z * 0.55, mouth.y - 1.8, 0.3, 7.0);
		}
		float scupper = -192.0 + SCUPPER_PITCH * floor((world.x + 192.0) / SCUPPER_PITCH + 0.5);
		if (abs(scupper) > 30.0) {
			concrete_streak(s, SCUPPER_Y - 0.2, 8.0, 1.0 - smoothstep(0.3, 2.5, abs(world.x - scupper)));
			concrete_rust(s, scupper, SCUPPER_Y - 0.4, 0.5, 4.0 + 5.0 * world_grain(vec2(scupper, 3.0)));
		}
		concrete_rust(s, -22.0, 49.0, 1.4, 7.0);
		concrete_rust(s, 22.0, 49.0, 1.4, 9.0);
		concrete_rust(s, -6.0, 37.3, 4.0, 3.5);
		concrete_rust(s, 6.0, 37.3, 4.0, 3.5);
	}
	// The foot stands in the spray of the outlets.
	float damp = 1.0 - smoothstep(30.0, 34.0 + 6.0 * world_patch(world.xz / 9.0), world.y);
	damp *= step(0.0, 0.72 - abs(n.y));
	s.albedo *= 1.0 - 0.35 * damp;
	s.roughness = mix(s.roughness, 0.45, damp);
	ALBEDO = s.albedo * min(1.0, max(COLOR.r, 0.35) + (paint ? 1.0 : 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(s.normal, 0.0)).xyz);
	ROUGHNESS = s.roughness;
	SPECULAR = 0.3;
	AO = s.occlusion;
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = ALBEDO * shade_fill * s.occlusion;
}
