shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// A roof of old window glass, seen from above and from below: sheets that lap over each other like tiles, drawn by hand, so each
// is wavy, seamed and full of small bubbles, and green where one looks along it. The mesh lies about its own middle in metres.
#include "res://assets/shaders/world_patch.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec2 half_m = vec2(39.0, 11.4);
uniform vec2 sheet_m = vec2(2.6, 5.7);
uniform vec3 green : source_color = vec3(0.34, 0.50, 0.44);
uniform vec3 salt : source_color = vec3(0.50, 0.53, 0.54);
uniform vec3 moonlit : source_color = vec3(0.20, 0.34, 0.42);
uniform vec3 ember : source_color = vec3(1.0, 0.42, 0.08);
// 0 while it holds. Then it runs to 1: from `hole` outward the glass glows, and sags in a bag that gives way under the ball at
// `TEARS`. Then it runs open. The hem that hangs on the frame is the last to go, and goes dark first.
instance uniform float gone = 0.0;
instance uniform vec2 hole = vec2(0.0);

varying vec2 at;
varying float soft;

const float TEARS = 0.30;

float opened() {
	return max(0.0, gone - TEARS) / (1.0 - TEARS) * 46.0;
}

// How far the glass has let go of the frame it lies in: 0 at the frame while the hem still hangs there.
float hem_held() {
	vec2 to_frame = half_m - abs(at);
	return (1.0 - smoothstep(0.3, 1.5, min(to_frame.x, to_frame.y))) * (1.0 - smoothstep(0.86, 1.0, gone));
}

void vertex() {
	at = VERTEX.xz;
	float off = distance(at, hole);
	soft = gone > 0.0 ? 1.0 - smoothstep(0.0, 6.0, off - gone * 14.0 - opened()) : 0.0;
	// As deep as whatever fell on it has come, until it tears.
	float bag = min(gone / TEARS, 1.0);
	float held = 1.0 - hem_held();
	VERTEX.y -= bag * bag * 1.9 * exp(-off * off / 5.5) + held * (smoothstep(0.0, 4.0, opened() + 4.0 - off) * step(TEARS, gone) * 1.6 + gone * gone * 3.5);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float torn = distance(at, hole) + 2.2 * (world_patch(at * 1.1) - 0.5) - opened() + 1.5 + 60.0 * hem_held();
	if (gone > TEARS && torn < 0.0) {
		discard;
	}
	vec2 cell = floor((at + half_m) / sheet_m);
	vec2 own = vec2(world_grain(cell), world_grain(cell + 31.7));
	vec2 in_m = (at + half_m) - cell * sheet_m;
	vec2 to_edge = min(in_m, sheet_m - in_m);
	float edge_m = min(to_edge.x, to_edge.y);
	float fine = 1.0 - smoothstep(0.02, 0.12, max(fwidth(at.x), fwidth(at.y)));
	// Drawn out along its length: long shallow waves across, a slower swell along it. No two sheets lie quite alike.
	vec2 p = in_m + own * 40.0;
	float wave = 0.09 * cos(p.x * 7.0 + 2.2 * world_patch(p * vec2(0.8, 0.35))) + 0.05 * cos(p.x * 17.0 + p.y * 0.9);
	float swell = 0.07 * (world_patch(p * vec2(1.3, 0.7)) - 0.5);
	vec3 up = normalize(vec3((own.x - 0.5) * 0.10 + wave * mix(0.35, 1.0, fine), 1.0, (own.y - 0.5) * 0.10 + swell));
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * up) * (FRONT_FACING ? 1.0 : -1.0);
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float along = 1.0 - facing;
	// Bubbles that were blown long with the sheet, and one seam across some of them.
	vec2 b = p * vec2(3.2, 1.7);
	vec2 bc = floor(b);
	float d = length((fract(b) - 0.3 - 0.4 * vec2(world_grain(bc), world_grain(bc + 5.1))) / vec2(1.0, 1.6));
	float r = 0.05 + 0.10 * world_grain(bc + 9.3);
	float bubble = step(0.55, world_grain(bc + 17.0)) * (smoothstep(r, r * 0.7, d) - 0.7 * smoothstep(r * 0.75, r * 0.45, d)) * fine;
	float seam = step(0.6, own.x) * (1.0 - smoothstep(0.0, 0.035, abs(in_m.x - sheet_m.x * (0.3 + 0.4 * own.y) - 0.08 * sin(in_m.y * 1.7)))) * fine;
	// The lap: two sheets thick, and a hem of blown salt against every bar.
	float lap = 1.0 - smoothstep(0.10, 0.16, in_m.y);
	float hem = (1.0 - smoothstep(0.0, 0.26, edge_m)) * smoothstep(0.35, 0.8, world_patch(at * 2.3) * 0.7 + 0.5 * world_patch(at * 0.35));
	vec3 base = green * (0.55 + 0.35 * own.y);
	base = mix(base, green * 0.45, lap * 0.8);
	base = mix(base, vec3(0.70, 0.84, 0.78), clamp(bubble + 0.6 * seam, 0.0, 1.0) * 0.7);
	base = mix(base, salt, hem * 0.5);
	ALBEDO = base;
	ROUGHNESS = mix(0.10, 0.9, hem);
	SPECULAR = 0.6 * (1.0 - 0.9 * hem);
	// From below the night stands behind it: paler than the iron, and no two sheets let the same through.
	EMISSION = (FRONT_FACING ? base * 0.05 : moonlit * (0.55 + 0.4 * own.y) * (1.0 - 0.6 * lap)) + ember * (soft * soft * (1.0 + 0.8 * exp(-torn * torn * 0.06)) + (gone > TEARS ? 1.2 * (1.0 - smoothstep(0.0, 0.8, torn)) : 0.0)) * (1.0 - smoothstep(0.55, 0.95, gone));
	ALPHA = clamp(mix(0.24 + 0.10 * own.x, 0.90, pow(along, 1.6)) + 0.30 * lap + 0.45 * hem + 0.30 * bubble + 0.25 * seam + 0.5 * soft, 0.0, 0.97);
}
