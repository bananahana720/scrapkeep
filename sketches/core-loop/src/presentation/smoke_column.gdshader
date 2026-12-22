shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

// A baked gas simulation (tools/smoke/column.cu) drawn on one card that stands on the column's foot,
// turns to the eye about its own axis and leans with the wind higher up. The flipbook holds the
// smoke lit from six sides; the sun picks its share of those by where it stands. It takes its own
// cool haze with distance: the parks' warm ground fog would paint the whole column red.

uniform sampler2D alpha_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D lit_a : filter_linear_mipmap, repeat_disable; // right, top, back
uniform sampler2D lit_b : filter_linear_mipmap, repeat_disable; // left, bottom, front
uniform sampler2D motion_atlas : filter_linear, repeat_disable; // red right, green down, per frame
uniform vec3 shade : source_color;
uniform vec3 light_side : source_color;
uniform vec3 foot : source_color;
uniform vec3 to_sun;
uniform vec3 wind;
uniform float width = 1.0;
uniform float tall = 1.0;
uniform float travel; // where in the flipbook's loop, 0 to 1
uniform float pressure; // the Warden awake
uniform float release; // the Warden beaten: the fire is out and the last of it leaves as steam
uniform float lightning;
uniform float flicker = 1.0;
uniform float motion = 1.0;
uniform float strength = 1.0;

// The frame the flipbook was baked into; column.cu holds the same numbers.
const float CARD_M = 520.0;
const float FOOT_HALF_M = 52.0;
const float SPREAD = 0.27;
const float FRAMES = 64.0;
const float ATLAS = 8.0; // frames across and down
const float MOTION_MAX = 0.02;
const float CALM_M = 60.0; // the wind has no hold below this
const vec3 HAZE = vec3(0.34, 0.45, 0.57);

varying flat vec3 sun;
varying float rise;
varying flat float away;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	float shrunk = length(MODEL_MATRIX[0].xyz);
	vec2 to_eye = INV_VIEW_MATRIX[3].xz - home.xz;
	away = length(to_eye);
	vec3 face = away > 0.01 ? vec3(to_eye.x, 0.0, to_eye.y) / away : vec3(0.0, 0.0, 1.0);
	vec3 right = vec3(face.z, 0.0, -face.x);
	rise = 1.0 - UV.y;
	float high = rise * CARD_M * tall;
	float half_width = (FOOT_HALF_M + SPREAD * rise * CARD_M) * width;
	float bent = max(high - CALM_M, 0.0) / (CARD_M * tall - CALM_M);
	VERTEX = home + shrunk * (right * (UV.x * 2.0 - 1.0) * half_width
			+ vec3(0.0, high + release * motion * 90.0, 0.0) + wind * bent * bent * (1.0 + release * 0.5));
	sun = vec3(dot(to_sun, right), to_sun.y, dot(to_sun, face));
}

vec2 cell(float frame, vec2 on_card) {
	return (clamp(on_card, vec2(0.002), vec2(0.998)) + vec2(mod(frame, ATLAS), floor(frame / ATLAS))) / ATLAS;
}

void fragment() {
	float at = travel * FRAMES;
	float first = mod(floor(at), FRAMES);
	float share = fract(at);
	float next = mod(first + 1.0, FRAMES);
	// Each frame is carried along its own motion to meet the other, so billows roll and never pop.
	vec2 here = UV - (texture(motion_atlas, cell(first, UV)).rg - 0.5) * 2.0 * MOTION_MAX * share;
	vec2 there = UV + (texture(motion_atlas, cell(next, UV)).rg - 0.5) * 2.0 * MOTION_MAX * (1.0 - share);
	float body = mix(texture(alpha_atlas, cell(first, here)).r, texture(alpha_atlas, cell(next, there)).r, share);
	vec3 rtb = mix(texture(lit_a, cell(first, here)).rgb, texture(lit_a, cell(next, there)).rgb, share);
	vec3 lbf = mix(texture(lit_b, cell(first, here)).rgb, texture(lit_b, cell(next, there)).rgb, share);
	float lit = (sun.x > 0.0 ? rtb.x : lbf.x) * sun.x * sun.x
			+ (sun.y > 0.0 ? rtb.y : lbf.y) * sun.y * sun.y
			+ (sun.z > 0.0 ? lbf.z : rtb.z) * sun.z * sun.z;

	// Near black over the fire, dark warm grey above it; the sun side clearly lighter, the shade
	// side cool and open to the sky.
	vec3 dark = shade * mix(0.3, 1.0, smoothstep(0.06, 0.3, rise)) * (0.6 + 0.9 * rtb.y);
	vec3 bright = light_side * mix(0.4, 1.0, smoothstep(0.1, 0.4, rise));
	vec3 colour = mix(dark, bright, smoothstep(0.08, 0.8, lit));
	float steam = smoothstep(rise, rise + 0.14, release * 2.7);
	colour = mix(colour, mix(vec3(0.25, 0.33, 0.45), vec3(0.92, 0.94, 0.97), max(lit, rtb.y * 0.7)), steam);
	float far = smoothstep(250.0, 1800.0, away) * 0.5;
	float thinned = smoothstep(0.45, 0.85, rise);
	colour = mix(colour, HAZE, max(far, thinned * 0.55));

	// Fire sits in the first few metres, under the billows, and flickers there.
	float high = rise * CARD_M * tall;
	float tongues = 0.7 + 0.3 * sin(UV.x * 61.0 + travel * 190.0) * sin(UV.x * 23.0 - travel * 120.0);
	float glow = (1.0 - smoothstep(2.0, 16.0, high / tongues)) * body * body;
	colour += foot * glow * (0.12 + pressure * 1.6) * flicker * (1.0 - smoothstep(0.0, 0.2, release));
	float charged = smoothstep(0.18, 0.5, rise) * (1.0 - smoothstep(0.5, 0.85, rise));
	colour += vec3(0.48, 0.74, 1.0) * lightning * body * charged;

	float alpha = body * strength * (0.9 + 0.1 * pressure) * (1.0 - smoothstep(0.55, 0.92, rise));
	alpha *= smoothstep(release * 0.75 - 0.12, release * 0.75 + 0.08, rise) * (1.0 - smoothstep(0.25, 1.0, release));
	// Up close the card gives way: soft where it nears the eye, gone when the eye is inside it.
	alpha *= smoothstep(12.0, 80.0, length(VERTEX)) * smoothstep(15.0, 55.0, away);
	// A grain at the rim breaks the steps of a soft edge stored in eight bits.
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	alpha += (grain - 0.5) * 0.06 * smoothstep(0.0, 0.12, alpha) * (1.0 - smoothstep(0.3, 0.8, alpha));
	ALBEDO = colour;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
