shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, blend_mix;

// A thread of water off a shelf half a kilometre away. It holds together at the lip, tears into plumes that overtake each
// other and is only drizzle where the cloud takes it. The mesh is a line, spread here across the view.
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/far_pillar.gdshaderinc"
#include "res://assets/shaders/bank_within.gdshaderinc"

// Half its width at the brow and what each metre of fall adds.
const float WIDE = 0.75;
const float SPREAD = 0.022;
const float SPEED = 17.0;
// The sheet is this many times as wide as the water: beside it the rock is wet and dark.
const float WET = 3.4;

varying vec3 place;
varying float cover;
varying float wide;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fallen = UV.y;
	// The wind leans on it more the farther it has come.
	middle.xz += normalize(sea_wind) * 2.6 * smoothstep(20.0, 150.0, fallen) * sin(TIME * 0.31 - fallen * 0.021);
	vec3 toward = CAMERA_POSITION_WORLD - middle;
	float pixel = length(toward) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	wide = WIDE + SPREAD * fallen;
	// Never thinner than a pixel and a half: what is missing in width is taken from how thick it lies.
	float drawn = max(wide * 1.6, 0.75 * abs(pixel));
	cover = wide * 1.6 / drawn;
	place = middle + normalize(cross(vec3(0.0, 1.0, 0.0), toward)) * UV.x * drawn * WET;
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	float fallen = UV.y;
	float across = UV.x * WET;
	float torn = smoothstep(2.0, 30.0, fallen);
	// Veils: each hangs a little to one side and drops at its own pace, so gaps open and close between them.
	float body = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float run = fallen - SPEED * (1.0 - 0.17 * k) * TIME;
		float lean = torn * (1.5 * (world_patch(vec2(run / 19.0 + 7.0 * k, 3.0 + k)) - 0.5) + 0.35 * (k - 1.0));
		float slim = mix(0.80, 0.50, torn);
		float off = (across - lean) / slim;
		float thick = world_patch(vec2(run / 10.0, 11.0 + 5.0 * k + 0.5 * across)) * 0.6 + world_patch(vec2(run / 3.1, 23.0 + k + 1.5 * across)) * 0.4;
		// A plume has a sharp head and trails off upward.
		float veil = max(1.0 - off * off, 0.0) * mix(1.0, smoothstep(0.42, 0.60, thick), torn);
		body = 1.0 - (1.0 - body) * (1.0 - clamp(veil, 0.0, 1.0) * (1.0 - 0.25 * k));
	}
	body *= mix(1.0, 0.65, smoothstep(15.0, 75.0, fallen)) * cover * smoothstep(0.0, 1.0, fallen);
	float ragged = 0.55 + 0.45 * world_patch(vec2(fallen / 6.0, 41.0 + sign(across)));
	float wet = 0.5 * (1.0 - smoothstep(0.45 * ragged, ragged, abs(UV.x))) * smoothstep(0.0, 6.0, fallen);
	// Water lets light through, so with the sun behind it, it is as bright as in front of it.
	float through = 0.55 + 0.35 * pow(max(dot(-VIEW, (VIEW_MATRIX * vec4(sun_way, 0.0)).xyz), 0.0), 4.0);
	vec3 white = 0.88 * (sun_colour * sun_energy * through + 0.8 * open_light(vec3(0.0, 1.0, 0.0)));
	vec3 rock = vec3(0.045, 0.043, 0.038) * open_light(vec3(0.0, 1.0, 0.0));
	float all = body + wet * (1.0 - body);
	ALBEDO = seen_from_afar(mix(rock, white, body / max(all, 0.001)), place, CAMERA_POSITION_WORLD, TIME);
	ALPHA = clamp(all, 0.0, 1.0);
	ALBEDO = behind_bank(ALBEDO, (VIEW_MATRIX * vec4(place, 1.0)).xyz, INV_VIEW_MATRIX);
}
