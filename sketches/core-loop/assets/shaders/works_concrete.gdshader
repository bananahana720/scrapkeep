shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Poured concrete of the old works, one panel at a time (src/presentation/riveted_iron.gd carries the panels).
// The scans are assets/textures/surfaces/works_*; everything a tile cannot know comes from the panel's place:
// one tone per pour, lift lines, tie holes, rain streaks from the top edge, red sand splashed up the foot,
// chipped edges, and on a deck the paint and the lane that balls keep clean. Metres throughout.
//
// UV      place on the panel, along and up (or along and across a deck)
// UV2     size of the panel
// COLOR   r a number of its own, g which scan / 8 (and SHELL more for the narrow side of a buttress), b how open to
//         the sky, a 0 plain, 1/8 a deck with paint
// CUSTOM0 on a deck: along the ramp, across it from the middle, 1, unused
// CUSTOM1 on a deck: where the kept lane lies, its half width, half the deck's width, unused

uniform sampler2DArray surface_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// Metres across one tile of each scan, from surfaces.json.
uniform vec4 scan_metres = vec4(3.0, 2.0, 2.3, 2.0);
// Brings the four casts to nearly one tone, so that they differ in grain and not in grey.
uniform vec4 scan_gain = vec4(1.0, 1.04, 0.74, 1.30);
uniform vec3 cream : source_color = vec3(0.71, 0.66, 0.57);
uniform vec3 paint_light : source_color = vec3(0.86, 0.82, 0.72);
uniform vec3 paint_dark : source_color = vec3(0.24, 0.52, 0.50);
uniform vec3 sand : source_color = vec3(0.60, 0.36, 0.24);
uniform float foot_y = 0.0;
uniform float flood_m = 3.85;
uniform vec3 ground_light : source_color = vec3(0.60, 0.47, 0.37);
uniform vec3 sky_light : source_color = vec3(0.60, 0.57, 0.52);
uniform float shade_fill = 0.34;

const float LIFT = 1.5;
const float SHELL = 4.0;
const float SCAN_LUM = 0.205;

varying flat vec2 size;
varying flat vec4 panel;
varying vec4 way;
varying vec4 lane;
varying vec3 world;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/works_hall.gdshaderinc"
#include "res://assets/shaders/pbr_pom.gdshaderinc"

void vertex() {
	size = UV2;
	panel = COLOR;
	way = CUSTOM0;
	lane = CUSTOM1;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(float n) {
	return fract(sin(n * 91.17) * 43758.55);
}

void fragment() {
	float scan = round(panel.g * 8.0);
	bool narrow = scan >= SHELL;
	scan -= narrow ? SHELL : 0.0;
	// The narrow side of a buttress looks along its wall and so never hides the ball by itself. It opens with the wall,
	// whose outward way is this face's binormal, and like the wall it has no back to be seen from.
	if (!IN_SHADOW_PASS && (chase_cut_ridden(VERTEX, narrow ? BINORMAL : NORMAL, VIEW_MATRIX, FRAGCOORD.xy)
			|| narrow && dot(VERTEX, BINORMAL) > 0.0)) {
		discard;
	}
	vec2 pom_uv_dx = dFdx(UV);
	vec2 pom_uv_dy = dFdy(UV);
	vec2 p = UV;
	float seed = panel.r;
	bool deck = panel.a > 0.06;
	float metres = scan_metres[int(scan)];
	float pixel = max(length(pom_uv_dx), length(pom_uv_dy));

	vec3 fall = (VIEW_MATRIX * vec4(0.0, -1.0, 0.0, 0.0)).xyz;
	float steep = length(vec2(dot(fall, TANGENT), dot(fall, BINORMAL)));
	vec4 broad = texture(wear_tex, (p + seed * vec2(97.0, 31.0)) / 23.0);
	vec4 mid = texture(wear_tex, (p + seed * vec2(13.0, 57.0)) / 6.0);

	// Two placings of the scan, swapped where the noise says, so no tile shows twice in a row.
	vec2 a_at = (p + seed * vec2(37.0, 71.0)) / metres;
	// Boards lie the same way in both.
	bool level = steep > 0.7 || scan == 2.0;
	vec2 b_at = ((level ? p * vec2(-1.0, 1.0) : p.yx * vec2(1.0, -1.0)) + seed * vec2(53.0, 19.0)) / (metres * 1.31);
	vec2 pom_a_dx = pom_uv_dx / metres;
	vec2 pom_a_dy = pom_uv_dy / metres;
	vec2 pom_b_dx = (level ? pom_uv_dx * vec2(-1.0, 1.0) : pom_uv_dx.yx * vec2(1.0, -1.0)) / (metres * 1.31);
	vec2 pom_b_dy = (level ? pom_uv_dy * vec2(-1.0, 1.0) : pom_uv_dy.yx * vec2(1.0, -1.0)) / (metres * 1.31);

	float pom_shadow = 1.0;
	float pom_fade = 0.0;
	if (!IN_SHADOW_PASS && pom_quality > 0) {
		float pom_w = pom_distance_fade(length(VERTEX), 18.0, 46.0) * pom_footprint_fade(pixel, 0.012, 0.048);
		if (pom_w > 0.01) {
			vec3 pom_nv = normalize(NORMAL);
			vec3 pom_tv = normalize(TANGENT);
			vec3 pom_bv = normalize(BINORMAL);
			vec3 pom_v_ts = pom_project_dir(normalize(VIEW), pom_tv, pom_bv, pom_nv);
			vec3 pom_sun_v = normalize(mat3(VIEW_MATRIX) * normalize(pom_sun_dir));
			vec3 pom_l_ts = pom_project_dir(pom_sun_v, pom_tv, pom_bv, pom_nv);
			PomHit pom_hit = pom_march_array(surface_ah, scan, a_at, pom_a_dx, pom_a_dy, pom_v_ts, pom_l_ts, 0.036, pom_w, 8, 20, 4, 0.72);
			vec2 pom_dp = (pom_hit.uv - a_at) * metres;
			a_at = pom_hit.uv;
			b_at += (level ? pom_dp * vec2(-1.0, 1.0) : pom_dp.yx * vec2(1.0, -1.0)) / (metres * 1.31);
			pom_shadow = pom_hit.shadow;
			pom_fade = pom_hit.fade;
		}
	}

	vec4 a = textureGrad(surface_ah, vec3(a_at, scan), pom_a_dx, pom_a_dy);
	vec4 b = textureGrad(surface_ah, vec3(b_at, scan), pom_b_dx, pom_b_dy);
	float pick = smoothstep(0.42, 0.58, broad.g + (a.a - b.a) * 0.35);
	vec4 ah = mix(a, b, pick);
	vec4 nr = mix(textureGrad(surface_nr, vec3(a_at, scan), pom_a_dx, pom_a_dy),
			textureGrad(surface_nr, vec3(b_at, scan), pom_b_dx, pom_b_dy), pick);
	vec2 lean = nr.xy * 2.0 - 1.0;
	float still = 0.0;
	if (pick > 0.5) {
		lean = level ? vec2(-lean.x, lean.y) : vec2(-lean.y, lean.x);
	}
	vec3 col = ah.rgb * scan_gain[int(scan)];
	float rough = mix(0.72, 1.0, nr.a);
	// The dam's own concrete (world_concrete.gdshaderinc): its cream, and as much of the scan's contrast.
	float grey = dot(col, vec3(0.3, 0.55, 0.15));
	col = cream * max(0.45, 1.0 + 0.62 * (grey / SCAN_LUM - 1.0)) * (deck ? 0.58 : 1.0);

	vec2 rim = min(p, size - p);
	float edge = min(rim.x, rim.y);
	float joint = (1.0 - smoothstep(0.006, 0.014 + pixel, edge)) * min(1.0, 0.022 / max(pixel, 0.001));
	float chip = 1.0 - smoothstep(0.0, 0.09, edge - 0.07 * smoothstep(0.62, 0.95, mid.g));

	if (!deck) {
		float lift = world.y / LIFT;
		float pour = hash(floor(lift) + floor(seed * 40.0));
		col *= 0.88 + 0.22 * pour;
		float line = abs(fract(lift) - 0.5) * LIFT;
		float seam = smoothstep(LIFT * 0.5 - 0.012 - pixel, LIFT * 0.5 - 0.004, line + (mid.r - 0.5) * 0.012) * min(1.0, 0.03 / max(pixel, 0.001));
		col *= 1.0 - seam * 0.55;
		// Holes of the form ties, two to a lift, each weeping a little rust.
		vec2 cell = vec2(1.6, LIFT);
		vec2 at = vec2(p.x - size.x * 0.5, world.y);
		vec2 off = (fract(at / cell) - 0.5) * cell;
		float seen = 1.0 - smoothstep(0.012, 0.05, pixel);
		float hole = (1.0 - smoothstep(0.024, 0.032, length(off))) * seen;
		float weep = (1.0 - smoothstep(0.0, 0.9, -off.y)) * step(off.y, 0.0) * (1.0 - smoothstep(0.015, 0.05, abs(off.x) + 0.02 * mid.r)) * seen
			* step(0.55, hash(floor(at.x / cell.x) * 7.0 + floor(at.y / cell.y) * 3.0));
		col *= 1.0 - hole * 0.8;
		col = mix(col, vec3(0.26, 0.12, 0.05), weep * 0.45);
		// Rain runs from the top edge down, dark where it is wet longest.
		float down = size.y - p.y;
		float runs = texture(wear_tex, vec2(p.x / 5.0 + seed * 9.0, p.y / 26.0)).a;
		float fine = texture(wear_tex, vec2(p.x / 1.7 + seed * 5.0, p.y / 11.0)).a;
		float reach = 1.2 + 9.0 * texture(wear_tex, vec2(p.x / 9.0 + seed * 3.0, seed)).g;
		float streak = smoothstep(0.42, 0.95, runs * 0.75 + fine * 0.30) * exp(-down / reach) * steep;
		col = mix(col, col * vec3(0.46, 0.43, 0.40), streak * 0.8);
		// Lime weeps out of some lift lines and dries in white teeth, as on the dam.
		float row = floor(lift);
		float leak = smoothstep(0.55, 0.72, texture(wear_tex, vec2((p.x + seed * 60.0) / 19.0, row * 0.37)).r);
		float tooth = texture(wear_tex, vec2((p.x + seed * 60.0) / 2.6, row * 0.19)).g;
		float crust = leak * (1.0 - smoothstep(0.04, 0.12 + 0.9 * tooth * tooth, LIFT * (1.0 - fract(lift)))) * steep;
		col = mix(col, vec3(0.74, 0.71, 0.64), crust * (0.45 + 0.4 * mid.g));
		float splash = 1.0 - smoothstep(0.2, 2.6 + 2.0 * broad.g, world.y - foot_y + mid.r);
		col = mix(col, sand * (0.55 + 0.5 * grey), splash * 0.65);
		// The river stood in the hall once: silt up to a line, and a pale rim where it dried.
		float indoors = 1.0 - smoothstep(0.44, 0.54, panel.b);
		float over = world.y - foot_y - flood_m - (mid.r - 0.5) * 0.10;
		float silt = (1.0 - smoothstep(-0.02, 0.05, over)) * indoors * steep;
		col = mix(col, col * vec3(0.62, 0.50, 0.38), silt * (0.55 + 0.45 * broad.g));
		col = mix(col, vec3(0.62, 0.55, 0.44), indoors * steep * exp(-pow(over / 0.07, 2.0)) * smoothstep(0.25, 0.6, mid.g) * 0.75);
		// The hall's floor: oil where machines dripped, black arcs of rolling balls, and water that came in and lies
		// in the low places, as dark as what it mirrors.
		float trodden = indoors * smoothstep(0.8, 0.95, dot(NORMAL, -fall));
		vec4 wide = texture(wear_tex, world.xz / 17.0);
		vec4 small = texture(wear_tex, world.zx / 5.3 + 0.4);
		float oil = smoothstep(0.52, 0.95, wide.b * 0.65 + small.r * 0.42) * trodden;
		float bend = length(world.xz - vec2(70.0, 470.0));
		float arcs = smoothstep(0.74, 0.90, texture(wear_tex, vec2(bend / 2.3, atan(world.z - 470.0, world.x - 70.0) * 2.0)).b) * trodden;
		col *= 1.0 - 0.42 * oil;
		col *= 1.0 - 0.28 * arcs * smoothstep(0.35, 0.6, wide.g);
		rough = mix(rough, 0.42, oil * 0.8);
		// Water draws a smooth line round a low place; only the damp beyond it is ragged.
		float low = textureLod(wear_tex, world.xz / 17.0, 4.5).r * 0.85 + textureLod(wear_tex, world.zx / 5.3 + 0.4, 4.5).g * 0.15;
		float puddle = smoothstep(0.555, 0.562 + pixel, low + (0.5 - ah.a) * 0.012) * trodden;
		float shore = smoothstep(0.49, 0.555, low + (small.g - 0.5) * 0.06) * trodden;
		col *= 1.0 - 0.42 * shore;
		rough = mix(rough, 0.012, puddle);
		lean *= 1.0 - puddle;
		still = puddle;
		// A roof under the open sky: the red dust of the canyon in drifts, and dark rings where rain stood.
		float roof = (1.0 - indoors) * smoothstep(0.8, 0.95, dot(NORMAL, -fall)) * step(8.0, world.y);
		float drift = smoothstep(0.34, 0.74, wide.r * 0.7 + small.g * 0.3);
		float pool = wide.b * 0.8 + small.r * 0.2;
		float ring = smoothstep(0.52, 0.60, pool) * (1.0 - 0.6 * smoothstep(0.60, 0.72, pool));
		col = mix(col, sand * (0.62 + 0.6 * grey), roof * (0.18 + 0.62 * drift));
		col *= 1.0 - 0.42 * ring * roof;
	} else {
		float run = way.x;
		float s = way.y;
		float half_wide = lane.z;
		float kept = exp(-pow((s - lane.x) / max(lane.y, 0.1), 2.0));
		// Broad arrows that point the way, between blocks along both edges.
		float t = (run + abs(s) * 0.62) / 9.0;
		float soft = clamp(fwidth(t), 0.0005, 0.2);
		float tri = abs(fract(t) - 0.5);
		float arrow = 1.0 - smoothstep(0.215 - soft, 0.215 + soft, tri);
		float side = half_wide - abs(s);
		float border = 1.0 - smoothstep(1.4 - pixel, 1.4 + pixel, side);
		float gap = smoothstep(1.4, 1.42 + pixel, side) * (1.0 - smoothstep(1.8 - pixel, 1.8, side));
		float block = step(0.5, fract(run / 12.0));
		float laid = max(border, arrow * (1.0 - border) * (1.0 - gap));
		vec3 paint = mix(paint_light, paint_dark, border * block);
		float worn = 0.05 + 0.24 * kept + 0.26 * smoothstep(0.55, 0.9, broad.r) + chip * 0.3 - ah.a * 0.22;
		float held = laid * smoothstep(worn - 0.05, worn + 0.05, mid.g * 0.65 + texture(wear_tex, p / 1.9).g * 0.35);
		col = mix(col, col * vec3(0.62, 0.60, 0.58), kept * 0.45);
		rough = mix(rough, 0.55, kept * 0.6);
		col = mix(col, paint * (0.95 + 0.5 * grey), held * 0.96);
		rough = mix(rough, 0.62, held);
		// Black rubber and iron dust along the way balls take, sand where nobody comes.
		float marks = smoothstep(0.72, 0.98, texture(wear_tex, vec2(run / 9.0, s / 3.0)).b) * kept;
		col *= 1.0 - marks * 0.45;
		float dust = smoothstep(0.5, 0.8, broad.r * 0.6 + mid.r * 0.5) * (1.0 - kept);
		col = mix(col, sand * 0.8, dust * 0.5);
	}
	col = mix(col, col * 1.3 + 0.03, chip * 0.5);
	col *= 1.0 - joint * 0.8;

	float pom_ns = mix(0.9, 1.12, pom_fade);
	NORMAL = normalize(NORMAL + TANGENT * lean.x * pom_ns + BINORMAL * lean.y * pom_ns);
	ALBEDO = col * mix(1.0, pom_shadow, 0.32 * (1.0 - still));
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.75, still) * mix(0.35, 1.0, mix(pom_shadow, 1.0, still));
	float pom_base_ao = panel.b * mix(0.75, 1.0, ah.a);
	AO = clamp(pom_base_ao * mix(1.0, pom_shadow, 0.72 * (1.0 - still)), 0.12, 1.0);
	float pom_base_affect = mix(0.95, 0.2, smoothstep(0.35, 0.7, panel.b));
	AO_LIGHT_AFFECT = clamp(mix(pom_base_affect, 0.92, (1.0 - pom_shadow) * (1.0 - still)), pom_base_affect, 0.94);
	float skyward = dot(NORMAL, -fall) * 0.5 + 0.5;
	EMISSION = col * mix(ground_light, sky_light, skyward) * shade_fill * panel.b;
	vec3 spot = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += col * hall_firelight(spot, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	EMISSION += hall_mirror(spot, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz,
		(INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz, ROUGHNESS);
	vec4 walls = vec4(hall_ambient, hall_dim(spot));
	RADIANCE = walls;
	IRRADIANCE = walls;
}
