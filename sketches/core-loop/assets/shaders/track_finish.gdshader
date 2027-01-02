shader_type spatial;
// What the great track is made of: old stone, pale clay, cast bronze, timber and glaze, all in one material, so a piece of
// several is one draw. COLOR.g says which it is. COLOR.r is wear and shade from the model: low in corners, high where something
// rubs. The grain is the piece's own, so it turns with a ball that rolls.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

const int FINISHES = 7;
// Stone, clay, bronze, timber, glaze, lamp, dark: in the order of tools/blender/track/build_track_parts.py. Linear colours.
const vec3 BODY[FINISHES] = { vec3(0.420, 0.350, 0.270), vec3(0.480, 0.370, 0.258), vec3(0.400, 0.190, 0.055), vec3(0.185, 0.105, 0.055), vec3(0.090, 0.265, 0.180), vec3(0.600, 0.540, 0.390), vec3(0.012, 0.011, 0.009) };
const vec3 MOTTLE[FINISHES] = { vec3(0.285, 0.232, 0.180), vec3(0.320, 0.235, 0.160), vec3(0.210, 0.110, 0.042), vec3(0.090, 0.052, 0.030), vec3(0.042, 0.158, 0.120), vec3(0.450, 0.390, 0.285), vec3(0.008, 0.007, 0.006) };
// What sits in the corners, and what shows where it is rubbed.
const vec3 CRUST[FINISHES] = { vec3(0.075, 0.062, 0.050), vec3(0.090, 0.068, 0.050), vec3(0.050, 0.105, 0.072), vec3(0.022, 0.017, 0.013), vec3(0.018, 0.030, 0.023), vec3(0.130, 0.105, 0.075), vec3(0.004, 0.004, 0.003) };
const vec3 RUBBED[FINISHES] = { vec3(0.620, 0.540, 0.420), vec3(0.700, 0.600, 0.440), vec3(0.760, 0.430, 0.130), vec3(0.300, 0.180, 0.095), vec3(0.340, 0.570, 0.420), vec3(0.840, 0.800, 0.600), vec3(0.014, 0.013, 0.010) };
// Metal, rough, rough where rubbed, how strong the grain is.
const vec4 SKIN[FINISHES] = { vec4(0.0, 0.90, 0.42, 0.34), vec4(0.0, 0.90, 0.60, 0.16), vec4(0.45, 0.55, 0.30, 0.20), vec4(0.0, 0.85, 0.60, 0.30), vec4(0.0, 0.26, 0.16, 0.08), vec4(0.0, 0.50, 0.40, 0.05), vec4(0.0, 0.95, 0.95, 0.05) };
// Metres of a patch.
const float PATCH_M[FINISHES] = { 2.4, 2.0, 0.9, 0.5, 1.3, 0.5, 1.0 };
const int GLAZE = 4;
// Pale marks and flames keep a little light of their own, so that they are read at night.
const int LAMP = 5;
const float LAMP_KEEPS = 0.45;
// danger: the great stone while it is hot and rolls at the ball
const vec3 GLOW = vec3(1.0, 0.13, 0.01);

instance uniform float heat = 0.0;
instance uniform float loose = 0.0;

varying vec3 at;
varying flat int finish;

void vertex() {
	// A wall that comes apart carries where each spot was at rest, so that the grain goes with its lump (tools/blender/one_skin.py).
	at = UV2.y > 1.5 ? vec3(UV, UV2.x) : VERTEX;
	// Two models in one: what the colour of this instance does not ask for shrinks to a point (presentation/great_place.gd).
	VERTEX *= step(0.5, COLOR.a + COLOR.b);
	finish = clamp(int(COLOR.g * 8.0), 0, FINISHES - 1);
}

float dice(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float grain(vec3 p) {
	vec3 c = floor(p);
	vec3 n = floor(p + 1.0);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(dice(c), dice(vec3(n.x, c.y, c.z)), f.x), mix(dice(vec3(c.x, n.y, c.z)), dice(vec3(n.x, n.y, c.z)), f.x), f.y),
		mix(mix(dice(vec3(c.x, c.y, n.z)), dice(vec3(n.x, c.y, n.z)), f.x), mix(dice(vec3(c.x, n.y, n.z)), dice(n), f.x), f.y), f.z);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 p = at / PATCH_M[finish];
	vec4 skin = SKIN[finish];
	vec3 crust = CRUST[finish];
	vec3 rubbed = RUBBED[finish];
	// Detail finer than a pixel would only flicker.
	float pixel = max(length(dFdx(at)), length(dFdy(at)));
	float fine = 1.0 - smoothstep(0.03, 0.12, pixel);
	float broad = grain(p) * 0.6 + grain(p * 2.7 + 5.1) * 0.4;
	float small = mix(0.5, grain(p * 14.0 + 2.7), fine);
	float shade = COLOR.r;
	vec3 look = mix(MOTTLE[finish], BODY[finish], smoothstep(0.25, 0.75, broad));
	look *= 1.0 + skin.w * (small - 0.5) * 2.0;
	float corner = 1.0 - smoothstep(0.35, 0.80, shade + 0.25 * (small - 0.5));
	look = mix(look, crust, corner * 0.85);
	float worn = smoothstep(0.88, 1.0, shade + 0.10 * (broad - 0.5));
	look = mix(look, rubbed, worn * 0.8);
	// A glaze is full of fine cracks.
	if (finish == GLAZE && fine > 0.0) {
		float lines = min(abs(grain(p * 5.0) - 0.5), abs(grain(p * 5.0 + 17.0) - 0.5));
		look = mix(look, crust, 0.55 * fine * (1.0 - smoothstep(0.0, 0.035, lines)));
	}
	ALBEDO = look * mix(0.60, 1.0, smoothstep(0.0, 0.7, shade));
	METALLIC = skin.x * (1.0 - 0.8 * corner);
	ROUGHNESS = clamp(mix(skin.y, skin.z, worn) + 0.18 * (small - 0.5), 0.05, 1.0);
	SPECULAR = 0.4;
	EMISSION = GLOW * heat * (1.3 + 1.6 * corner) + rubbed * loose * 0.55;
	if (finish == LAMP) {
		EMISSION += look * LAMP_KEEPS;
	}
}
