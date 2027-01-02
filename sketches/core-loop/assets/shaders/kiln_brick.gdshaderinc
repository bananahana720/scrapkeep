// What the kilns are built of. The mesh brings UVs in metres, so a course runs level round a wall however it bends, and its
// colours say what the years left there: red ash, green wet or glazed, blue soot. One shader, a material for each stuff.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
// Broken in three sizes: it frays every edge of soot and ash.
uniform sampler2D crust : filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
// One tile of the scan in metres.
uniform float tile_m = 16.0;
uniform float relief = 1.6;
uniform float metal;
uniform float rough = 1.0;
// How much of the scan's own colour is left under a glaze.
uniform float scan = 1.0;
uniform vec3 ember : source_color = vec3(1.0, 0.36, 0.07);
// Its light at rest and how much more when the kiln is fired. A lining burns from the foot up.
uniform vec2 glow = vec2(0.0);
uniform float lit_up_m;
uniform float foot_m = 13.0;
// 0 at rest, 1 fired. Only so many meshes in a park can have a number of their own, so only what is fired has one.
#ifdef FIRED
instance uniform float heat = 0.0;
#else
const float heat = 0.0;
#endif

varying float up;

void vertex() {
	up = VERTEX.y;
}

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}
	vec2 at = UV / tile_m;
	vec3 fray = texture(crust, UV / 5.3).rgb;
	vec3 broad = texture(crust, UV / 23.0 + 0.37).rgb;
	float ragged = fray.g * 0.6 + broad.g * 0.4 - 0.5;
	vec3 base = mix(vec3(1.0), texture(pigment, at).rgb, scan) * tint * (0.78 + 0.5 * broad.r);
	float soot = smoothstep(0.35, 1.0, COLOR.b + ragged * 0.75);
	float ash = smoothstep(0.35, 0.8, COLOR.r + ragged * 0.6) * (1.0 - 0.6 * COLOR.g);
	base = mix(base, vec3(0.018, 0.017, 0.019), soot * 0.8);
	base = mix(base, vec3(0.36, 0.345, 0.33), ash * 0.7);
	ALBEDO = base;
	METALLIC = metal * (1.0 - ash);
	ROUGHNESS = clamp(texture(grain, at).r * rough + 0.25 * soot + 0.3 * ash, 0.06, 1.0);
	NORMAL_MAP = texture(bumps, at).rgb;
	NORMAL_MAP_DEPTH = relief * (1.0 - 0.45 * ash);
	float burns = glow.x + glow.y * heat;
	if (burns > 0.0) {
		// The foot of a kiln lies half its height under its middle.
		float share = lit_up_m > 0.0 ? 1.0 - (up + foot_m) / (lit_up_m * (1.0 + heat)) : 1.0;
		float low = clamp(share, 0.0, 1.0) * clamp(share, 0.0, 1.0);
		EMISSION = ember * burns * low * (0.45 + 0.9 * broad.r * fray.r + 0.3 * fray.b);
	}
}
