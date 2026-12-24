shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/trough_bow.gdshaderinc"

// The trough's staves, laid out here in metres. Each layer of the sheet is one scanned board, 2 m long and one stave
// wide. The gaps, the butt joints, the iron and the stains are where a crew would have put them.
// UV.x is metres down the trough. UV2 is metres along the wall from the middle of the floor, and metres over the line
// the old water left.
uniform float front_m = -10000.0;
uniform float body_m = 300.0;
// The bowl, and how deep the flood stands at its crest and behind it: trough_water.gdshader draws the same.
uniform float radius_m = 7.0;
uniform float flat_m = 2.0;
uniform float crest_deep_m = 4.6;
uniform float body_deep_m = 2.6;
uniform sampler2DArray boards_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray boards_nr : filter_linear_mipmap_anisotropic, repeat_enable;

// Some metres ahead of the water its spray has wetted the boards as high as the water behind this much of its front will stand.
const float WETS_AS_M = 3.0;
const float SPRAY_M = 26.0;
const float STAVE_M = 0.2;
const float BOARD_M = 2.0;
const vec2 LENGTHS_M = vec2(3.2, 6.0);
const float WOODS = 7.0;
const float IRON_LAYER = 7.0;
const float GAP_M = 0.005;
const float HOOP_EVERY_M = 3.0;
const float HOOP_HALF_M = 0.06;
const float BOLT_EVERY_M = 0.8;
const float BOLT_M = 0.032;
const vec2 PATCH_CELL_M = vec2(2.4, 11.0);
const float PATCHED = 0.3;

// How far this piece has sagged, and how far its edge has tipped up, 0 to 1.
instance uniform vec2 bow = vec2(0.0);

// One leak at most in each stretch of LEAK_CELL_M: metres down the trough, negative on its left side, 0 for none.
uniform float leaks[90];
const float LEAK_CELL_M = 12.0;
// How far up the outside wall the fast water leans, at the start of each of the same stretches.
uniform float leans[90];
// The sheet's edge meets the wall at this share of the depth in the middle.
const float EDGE_SHARE = 0.75;
// Boards stay wet this far over the water, and where the crest has just been until this far behind it.
const float WET_OVER_M = 1.3;
const vec2 DRIES_M = vec2(14.0, 80.0);

varying float ahead_m;
varying vec2 at_m;
varying float over_line_m;

// Metres the flood has left wet over this point of the wall, below 0 where it is dry. `behind` is metres behind the front.
float wet_over(float arc, float along, float behind) {
	float cell = clamp(along / LEAK_CELL_M, 0.0, 88.99);
	float leaned = mix(leans[int(cell)], leans[int(cell) + 1], fract(cell)) * mix(1.0, 0.2, smoothstep(8.0, 40.0, behind));
	float turned = sign(arc) * max(abs(arc) - flat_m * 0.5, 0.0) / radius_m - leaned;
	float stands = EDGE_SHARE * mix(crest_deep_m * smoothstep(0.0, 5.0, behind), body_deep_m, smoothstep(5.0, 26.0, behind));
	float was = mix(EDGE_SHARE * crest_deep_m + 0.6, 0.0, smoothstep(DRIES_M.x, DRIES_M.y, behind));
	return max(stands + WET_OVER_M, was) - radius_m * (1.0 - cos(turned));
}

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(cell), dice(cell + vec2(1.0, 0.0)), f.x), mix(dice(cell + vec2(0.0, 1.0)), dice(cell + vec2(1.0)), f.x), f.y);
}

// How much of a pixel a line covers. Thinner than a pixel it pales, so it never flickers.
float drawn(float off, float half_m, float pixel) {
	return (1.0 - smoothstep(half_m, half_m + pixel, off)) * min(1.0, half_m * 2.0 / pixel);
}

// x: which board of this stave, y: metres to its lower end, z: its length.
vec3 board_at(float stave, float along) {
	float long_m = mix(LENGTHS_M.x, LENGTHS_M.y, dice(vec2(stave, 3.0)));
	float run = along / long_m + dice(vec2(stave, 11.0)) * 7.0;
	return vec3(floor(run), fract(run) * long_m, long_m);
}

void vertex() {
	VERTEX.y += bow_up(UV.x, bow);
	ahead_m = UV.x - front_m;
	at_m = vec2(UV2.x, UV.x);
	over_line_m = UV2.y;
}

void fragment() {
	// Fronts face out. Only a wall between the camera and the ball fades, never the one being ridden.
	if (FRONT_FACING && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 px = max(fwidth(at_m), vec2(0.0004));
	float close = 1.0 - smoothstep(0.03, 0.12, max(px.x, px.y * 0.5));

	float stave = floor(at_m.x / STAVE_M);
	float in_x = fract(at_m.x / STAVE_M);
	vec3 board = board_at(stave, at_m.y);
	float luck = dice(vec2(stave, board.x));
	float luck_b = dice(vec2(board.x + 5.0, stave * 1.7));
	float turn = luck_b > 0.5 ? 1.0 : -1.0;
	vec2 grain = vec2(mix(0.5, in_x, 0.94 * turn), at_m.y / BOARD_M + luck_b * 9.0);
	vec2 grain_m = vec2(0.94 * turn / STAVE_M, 1.0 / BOARD_M);
	vec2 dx = dFdx(at_m);
	vec2 dy = dFdy(at_m);
	float layer = floor(luck * WOODS);
	vec4 ah = textureGrad(boards_ah, vec3(grain, layer), dx * grain_m, dy * grain_m);
	vec4 nr = textureGrad(boards_nr, vec3(grain, layer), dx * grain_m, dy * grain_m);
	vec2 bump = (nr.xy * 2.0 - 1.0) * vec2(turn, -1.0);

	// Dry boards bleach to silver, each in its own grey.
	float light = dot(ah.rgb, vec3(0.3, 0.59, 0.11));
	float tone = mix(0.62, 1.35, dice(vec2(stave * 3.1, board.x + 2.0)));
	vec3 dry = mix(vec3(light), ah.rgb, 0.22) * vec3(0.92, 0.98, 1.05) * 1.2 * tone;
	// Below the old water line the wood is dark and slick. A green rim and a white crust mark the line itself.
	float line = over_line_m + (cloud(vec2(at_m.y * 0.7, 2.0)) - 0.5) * 0.45 + (luck - 0.5) * 0.1;
	float soaked = 1.0 - smoothstep(-0.25, 0.12, line);
	float mottled = cloud(at_m * vec2(9.0, 2.2));
	float green = smoothstep(-1.5, -0.2, line) * (1.0 - smoothstep(-0.1, 0.12, line)) * smoothstep(0.25, 0.75, mottled);
	float crust = exp(-pow((line - 0.16) / 0.19, 2.0)) * smoothstep(0.2, 0.7, cloud(at_m * vec2(14.0, 3.0)));
	float splash = smoothstep(1.4, 0.0, line) * (1.0 - soaked) * 0.35;
	if (FRONT_FACING) {
		soaked = 0.0;
		green = 0.0;
		crust = 0.0;
		splash = 0.0;
	}
	vec3 wood = mix(dry * (1.0 - splash), mix(vec3(light), ah.rgb, 0.45) * vec3(0.145, 0.142, 0.13) * mix(0.75, 1.3, luck), soaked);
	wood = mix(wood, vec3(0.085, 0.115, 0.035) * (0.5 + light * 2.0), green * 0.75);
	wood = mix(wood, vec3(0.80, 0.80, 0.74) * (0.6 + light), crust * 0.85);

	// What seeps through the butt joints above runs down the wall over the staves below.
	float seep = 0.0;
	float up = at_m.x < 0.0 ? -1.0 : 1.0;
	for (float j = 0.0; j < 4.0; j += 1.0) {
		float above = stave + up * j;
		vec3 other = board_at(above, at_m.y);
		float off = min(other.y, other.z - other.y);
		float wide = 0.015 + 0.03 * cloud(vec2(at_m.x * 9.0, above));
		seep = max(seep, drawn(off, wide, px.y) * (1.0 - j / 4.0) * step(0.45, dice(vec2(above, floor(at_m.y / 3.0)))));
	}
	wood = mix(wood, wood * vec3(0.42, 0.38, 0.33), seep * 0.8);

	float leak_wet = 0.0;
	if (FRONT_FACING) {
		float leak = leaks[clamp(int((at_m.y - 1.4) / LEAK_CELL_M), 0, 89)];
		leak = leak != 0.0 ? leak : leaks[clamp(int((at_m.y + 1.4) / LEAK_CELL_M), 0, 89)];
		float down = 7.6 - at_m.x * sign(leak);
		float off = abs(at_m.y - abs(leak) + (cloud(vec2(down * 0.5, leak)) - 0.5) * 0.7);
		float wide = mix(0.25, 1.0, smoothstep(0.0, 5.0, down)) * mix(0.7, 1.3, cloud(vec2(down * 1.3, leak + 7.0)));
		leak_wet = step(0.5, abs(leak)) * smoothstep(0.0, 0.3, down) * (1.0 - smoothstep(8.0, 9.4, down)) * (1.0 - smoothstep(wide * 0.75, wide, off));
		float slime = leak_wet * smoothstep(wide * 0.4, wide * 0.8, off) * smoothstep(0.35, 0.7, mottled);
		wood = mix(wood * mix(1.0, 0.26, leak_wet), vec3(0.040, 0.062, 0.022) * (0.5 + light * 1.5), slime * 0.5);
	}

	// The staves' edges are rounded, and between them it is dark, or stopped with pale oakum.
	float side = in_x - 0.5;
	float edge = (0.5 - abs(side)) * STAVE_M;
	float seam_luck = dice(vec2(floor(at_m.x / STAVE_M + 0.5), 31.0));
	float gap = drawn(edge, GAP_M * mix(0.6, 1.7, seam_luck), px.x);
	float butt = drawn(min(board.y, board.z - board.y), GAP_M, px.y);
	float caulk = step(0.8, seam_luck) * step(0.35, cloud(vec2(at_m.y * 0.8, seam_luck * 90.0)));
	bump.x += sign(side) * smoothstep(0.034, 0.004, edge) * 0.75;
	wood = mix(wood, mix(vec3(0.012, 0.010, 0.008), vec3(0.13, 0.11, 0.08), caulk * 0.7), max(gap, butt) * 0.92);
	float rough = mix(nr.a * 0.35 + 0.62, 0.16 + mottled * 0.20, soaked);

	// Sheet iron nailed over a leak.
	vec2 cell = floor(at_m / PATCH_CELL_M);
	vec2 in_patch = at_m - (cell + 0.5 + (vec2(dice(cell), dice(cell + 40.0)) - 0.5) * vec2(0.5, 0.8)) * PATCH_CELL_M;
	vec2 half_patch = mix(vec2(0.22, 0.30), vec2(0.42, 0.75), vec2(dice(cell + 7.0), dice(cell + 19.0)));
	float inside = min(half_patch.x - abs(in_patch.x), half_patch.y - abs(in_patch.y));
	float patched = step(dice(cell + 71.0), PATCHED);
	vec2 sheet_m = vec2(1.0, 0.5);
	vec4 iron_ah = textureGrad(boards_ah, vec3(at_m * sheet_m, IRON_LAYER), dx * sheet_m, dy * sheet_m);
	vec4 iron_nr = textureGrad(boards_nr, vec3(at_m * sheet_m, IRON_LAYER), dx * sheet_m, dy * sheet_m);
	float plate = patched * smoothstep(0.0, max(px.x, 0.004), inside);
	float below = -in_patch.x * up - half_patch.x;
	float weeps = patched * step(0.0, below) * smoothstep(0.8, 0.0, below) * step(abs(in_patch.y), half_patch.y)
		* smoothstep(0.35, 0.8, cloud(at_m * vec2(1.5, 26.0)));

	// The hoops, their bolts, and the rust that runs from them.
	float to_hoop = mod(at_m.y, HOOP_EVERY_M) - HOOP_EVERY_M * 0.5;
	float hoop = drawn(abs(to_hoop), HOOP_HALF_M, px.y);
	float from_iron = max(abs(to_hoop) - HOOP_HALF_M, 0.0);
	float bleeds = exp(-from_iron / 0.10) * smoothstep(0.30, 0.75, cloud(vec2(at_m.x * 2.2, at_m.y * 24.0))) * (1.0 - hoop);
	wood = mix(wood, vec3(0.17, 0.070, 0.028) * (0.5 + light), max(bleeds * 0.65, weeps * 0.6));
	vec2 to_bolt = vec2(mod(at_m.x, BOLT_EVERY_M) - BOLT_EVERY_M * 0.5, to_hoop);
	float bolt = drawn(length(to_bolt), BOLT_M, max(px.x, px.y));
	float shade = drawn(from_iron, 0.012, px.y) * (1.0 - hoop) * 0.6;
	wood *= 1.0 - shade;
	float iron = max(hoop, plate);
	vec3 iron_tint = mix(iron_ah.rgb * vec3(0.46, 0.44, 0.44), iron_ah.rgb * vec3(0.20, 0.17, 0.155), hoop) * mix(1.0, 0.55, soaked);
	vec2 iron_bump = (iron_nr.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	iron_bump.y += sign(to_hoop) * smoothstep(HOOP_HALF_M - 0.014, HOOP_HALF_M, abs(to_hoop)) * hoop * 0.8;
	iron_bump += to_bolt / BOLT_M * bolt * 0.9;
	float rim = plate * (1.0 - hoop) * (1.0 - smoothstep(0.0, 0.02, inside));
	vec2 nail_at = vec2(mod(at_m.x, 0.11) - 0.055, mod(at_m.y, 0.11) - 0.055);
	float nail = plate * (1.0 - hoop) * step(abs(inside - 0.045), 0.05) * drawn(length(nail_at), 0.011, max(px.x, px.y));
	iron_tint *= 1.0 - max(rim * 0.55, nail * 0.6);
	bump = mix(bump, iron_bump, iron);

	// Today's flood: a dark wet strip over its edge, torn along the top, with runs hanging down out of it. Spray darkens the
	// boards in drops before it arrives.
	float reached = ahead_m - (cloud(at_m * vec2(1.7, 0.6)) - 0.5) * 9.0;
	float drops = smoothstep(0.55, 0.62, cloud(at_m * vec2(11.0, 8.0)) + 0.35 * (1.0 - smoothstep(4.0, SPRAY_M, reached))) * (1.0 - smoothstep(SPRAY_M * 0.6, SPRAY_M, reached)) * smoothstep(-12.0, 0.0, reached);
	float torn = (cloud(vec2(at_m.y * 0.55, 5.0)) - 0.5) * 1.3 + (cloud(vec2(at_m.y * 3.7, at_m.x * 0.8)) - 0.5) * 0.7;
	float strip = smoothstep(-0.08, 0.08, wet_over(at_m.x, at_m.y, max(-ahead_m, WETS_AS_M)) + torn);
	float wet = max((1.0 - smoothstep(3.0, 9.0, reached)) * strip, drops * 0.8) * (1.0 - smoothstep(body_m, body_m + 200.0, -ahead_m));
	wet *= FRONT_FACING ? 0.0 : 1.0;
	vec3 colour = mix(wood, iron_tint, iron);
	rough = mix(rough, 0.55 + iron_nr.a * 0.3, iron);

	vec3 n = normalize(NORMAL);
	n = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 px_x = cross(dFdy(VERTEX), n);
	vec3 px_y = cross(n, dFdx(VERTEX));
	vec3 across = px_x * dx.x + px_y * dy.x;
	vec3 along = px_x * dx.y + px_y * dy.y;
	float scale = inversesqrt(max(max(dot(across, across), dot(along, along)), 1e-12));
	NORMAL = normalize(n + (across * bump.x + along * bump.y) * scale * close);

	ALBEDO = colour * mix(1.0, 0.28, wet * (1.0 - soaked * 0.6));
	ROUGHNESS = mix(rough, 0.16, max(max(wet, leak_wet * 0.8), seep * 0.4) * (1.0 - iron * 0.5));
	METALLIC = iron * 0.35;
	SPECULAR = 0.4;
}
