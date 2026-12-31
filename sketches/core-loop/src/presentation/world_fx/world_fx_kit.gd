extends RefCounted

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

const SEED := 917
const CLEAR_RADIUS := 7.0
const SHAPES := ["dot", "streak", "paper", "ring", "glint", "arc"]

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, %s;
// 0 dot, 1 streak, 2 paper, 3 ring, 4 glint, 5 arc
uniform int shape = 0;
// 0 camera billboard, 1 axis billboard along the particle's Y (its velocity), 2 none, 3 flat
uniform int facing = 0;
// 0 tiny ambient midges, 1 a ripple on water, 2 powerhouse/camp steam/smoke, 3 molten ember/sparks/relay, 4 highdraft wind/sky, 5 dig volcanic smoke/grit, 6 ochre dust squall, 7 gentle falls mist, 8 distant atmospheric camera haze, 9 water thrown up, in the colour its row names
uniform int style = 0;
uniform float ink = 0.0;
uniform vec3 ink_colour : source_color = vec3(0.07, 0.07, 0.08);
uniform bool clear_zone = false;
uniform vec3 clear_center = vec3(0.0, -10000.0, 0.0);
uniform float clear_radius = 7.0;
uniform float near_fade = 2.5;
global uniform sampler2D water_foam : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D radial_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D wind_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
instance uniform vec4 tint : source_color = vec4(1.0);
varying vec3 centre;
varying vec3 v_world;
varying float v_life;
varying float v_seed;

float seed_of(int id) {
	return fract(sin(float(id) * 12.9898 + 78.233) * 43758.5453);
}

// Water in the air tears into clots and drops, thick in the middle and full of holes at its rim. x: what is there, y: how
// thick, 0 to 1.
vec2 torn_water(vec2 p, vec2 repeats, float luck, float age) {
	float web = texture(water_foam, p * repeats + vec2(luck * 7.1, luck * 3.7)).r;
	float field = web * 0.62 + (1.0 - dot(p, p)) * 0.70;
	float aa = clamp(fwidth(field), 0.02, 0.12);
	float thresh = mix(0.74, 1.12, age * age);
	return vec2(smoothstep(thresh - aa, thresh + aa, field), smoothstep(thresh, thresh + 0.34, field));
}

void vertex() {
	centre = MODEL_MATRIX[3].xyz;
	v_life = INSTANCE_CUSTOM.y;
	v_seed = seed_of(INSTANCE_ID);
	if (facing == 0) {
		mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		float a = INSTANCE_CUSTOM.x;
		mat4 rot = mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		mat4 sc = mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * bb * rot * sc;
	} else if (facing == 1) {
		vec3 up = MODEL_MATRIX[1].xyz;
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - centre);
		vec3 side = cross(normalize(up), to_cam);
		side = length(side) < 0.001 ? MODEL_MATRIX[0].xyz : normalize(side) * length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(up, 0.0), vec4(to_cam, 0.0), MODEL_MATRIX[3]);
	}
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_world = (INV_VIEW_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0))).xyz;
}

void fragment() {
	vec2 uv_p = vec2(v_seed > 0.5 ? (1.0 - UV.x) : UV.x, UV.y);
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 0.0;
	float rim = 0.0;
	vec3 col = COLOR.rgb * tint.rgb;
	vec3 contour_ink = ink_colour;
	float edge_weight = ink;
	float cut = mix(0.14, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.3));
	if (shape == 0) {
		if (ink > 0.0) {
			float puff = texture(radial_mask, uv_p).r;
			float aa = max(fwidth(puff), 0.015);
			float thresh = mix(0.14, 0.78, pow(clamp(v_life, 0.0, 1.0), 1.3));
			a = smoothstep(thresh - aa, thresh + aa, puff);
			rim = 1.0 - smoothstep(0.0, max(0.11, aa * 1.4), max(puff - thresh, 0.0));
		} else if (style == 3) {
			// True-linear incandescent molten ember / furnace spark (#D96E2C -> #F09736 -> #F4C155 -> #FDEF98)!
			float ember = texture(radial_mask, uv_p).b;
			float drop = 1.0 - smoothstep(0.28, 0.90, r);
			float field = max(ember, drop * 0.88);
			float aa = max(fwidth(field), 0.015);
			float band = field - cut * 0.78;
			a = smoothstep(-aa, aa * 1.2, band);
			float gold_t = smoothstep(0.14 - aa, 0.28 + aa, max(band, 0.0));
			float core_t = smoothstep(0.32 - aa, 0.48 + aa, max(band, 0.0));
			col = mix(vec3(0.720, 0.145, 0.022), vec3(0.905, 0.520, 0.085), gold_t);
			col = mix(col, vec3(0.980, 0.840, 0.280), core_t * 0.85);
			rim = 1.0 - smoothstep(0.0, max(0.08, aa * 1.4), max(band, 0.0));
			contour_ink = vec3(0.280, 0.055, 0.012);
			edge_weight = 0.58;
		} else if (style == 8) {
			// Distant atmospheric camera haze (`spill_mist`, `dig_haze`): ultra-subtle far mist (ZERO bokeh orbs or telegraph occlusion!).
			float soft = pow(max(0.0, 1.0 - r), 3.0);
			a = soft * 0.04 * smoothstep(14.0, 26.0, distance(centre, CAMERA_POSITION_WORLD));
			rim = 0.0;
			edge_weight = 0.0;
		} else if (style == 10) {
			// Spray so fine that it hangs as a veil: soft, torn into wisps, in its own colour.
			vec2 bent = p + 0.09 * vec2(sin(p.y * 4.0 + v_seed * 31.0), sin(p.x * 5.0 + v_seed * 17.0));
			a = pow(1.0 - smoothstep(0.0, 0.92, length(bent * vec2(0.9, 1.25))), 1.5) * smoothstep(1.0, 0.8, r) * sin(clamp(v_life * 0.85 + 0.15, 0.0, 1.0) * 3.14159);
			col *= mix(0.74, 1.08, smoothstep(-0.5, 0.5, -p.y));
		} else if (style == 7) {
			// Gentle Spillway waterfall mist: compressed vertically inside quad + world-height soft floor fade (ZERO sky cloud or water-plane cut!).
			float rad_lobe = texture(radial_mask, uv_p).r;
			float foam = texture(wind_mask, uv_p * 1.1 + vec2(v_seed * 0.61, v_seed * 0.37)).g;
			float top_soft = smoothstep(0.24, 0.50, UV.y);
			float bot_soft = 1.0 - smoothstep(0.42, 0.68, UV.y);
			float floor_soft = smoothstep(0.24, 0.95, v_world.y);
			float field = rad_lobe * (0.46 + 0.54 * foam) * top_soft * bot_soft * floor_soft;
			float aa = clamp(fwidth(field), 0.015, 0.055);
			float thresh = mix(0.26, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.35));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.1, band);
			float hi = smoothstep(0.14 - aa, 0.26 + aa, max(band, 0.0));
			col = mix(vec3(0.16, 0.44, 0.43), vec3(0.765, 0.805, 0.655), hi);
			rim = 1.0 - smoothstep(0.04, max(0.10, aa * 1.6), max(band, 0.0));
			contour_ink = vec3(0.028, 0.044, 0.050);
			edge_weight = 0.84;
		} else if (style == 1) {
			// Spillway scalloped cel foam & spray: high-opacity #E2E7D4 cream -> #5BA19C seafoam -> solid-plateau #343E41 ink!
			float rad_lobe = texture(radial_mask, uv_p).r;
			float foam = texture(wind_mask, uv_p * 1.05 + vec2(v_seed * 0.61, v_seed * 0.37)).g;
			float bot_soft = (1.0 - smoothstep(0.58, 0.92, UV.y)) * smoothstep(0.14, 0.52, v_world.y);
			float field = rad_lobe * (0.45 + 0.65 * foam) * bot_soft;
			float aa = clamp(fwidth(field), 0.015, 0.055);
			float thresh = mix(0.20, 0.78, pow(clamp(v_life, 0.0, 1.0), 1.35));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float hi = smoothstep(0.16 - aa, 0.28 + aa, max(band, 0.0));
			col = mix(vec3(0.120, 0.365, 0.340), vec3(0.765, 0.805, 0.655), hi);
			rim = 1.0 - smoothstep(0.055, max(0.115, aa * 1.8), max(band, 0.0));
			contour_ink = vec3(0.028, 0.044, 0.050);
			edge_weight = 0.94;
		} else if (style == 9) {
			vec2 torn = torn_water(p, vec2(0.09), v_seed, v_life);
			a = torn.x;
			col *= mix(vec3(0.58, 0.56, 0.53), vec3(1.0), torn.y);
		} else if (style == 4) {
			// Highdraft soft atmospheric cloud wisps: smooth elliptical falloff (no spotted radial_mask holes or 2D sticker edge).
			float ell = length(vec2(p.x * 0.78, p.y * 1.45));
			float wisp = texture(erosion_mask, uv_p * 0.65 + vec2(v_seed * 0.53, v_seed * 0.29)).r;
			float edge_soft = pow(1.0 - smoothstep(0.05, 0.96, ell), 1.8);
			float life_fade = sin(clamp(v_life, 0.0, 1.0) * 3.14159);
			a = edge_soft * (0.72 + 0.28 * wisp) * (0.30 + 0.70 * life_fade) * 0.48;
			float lit = smoothstep(-0.30, 0.40, -p.y);
			col = mix(vec3(0.68, 0.64, 0.58), vec3(0.84, 0.80, 0.72), lit);
			rim = 0.0;
			edge_weight = 0.0;
		} else if (style == 5) {
			// Dig volcanic basalt smoke, vent plume & drill grit: soft atmospheric soot + warm under-lit embers.
			float rad_lobe = texture(radial_mask, uv_p).r;
			float smoke = texture(erosion_mask, uv_p * 0.85 + vec2(v_seed * 0.73, v_seed * 0.41)).r;
			float field = rad_lobe * (0.58 + 0.44 * smoke);
			float aa = clamp(fwidth(field), 0.025, 0.08);
			float thresh = mix(0.16, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.3));
			float band = field - thresh;
			a = smoothstep(-aa - 0.05, aa * 1.4 + 0.10, band) * (1.0 - smoothstep(0.65, 1.0, r));
			float under_lit = smoothstep(0.22, -0.50, p.y);
			float ember_band = smoothstep(0.06, 0.22, max(band, 0.0)) * (1.0 - smoothstep(0.22, 0.44, max(band, 0.0)));
			vec3 soot = mix(vec3(0.055, 0.038, 0.030), vec3(0.110, 0.070, 0.050), smoothstep(-0.2, 0.35, -p.y));
			soot = mix(soot, vec3(0.360, 0.110, 0.030), under_lit * 0.82);
			col = mix(soot, vec3(0.920, 0.310, 0.035), ember_band * under_lit * 0.75);
			rim = 1.0 - smoothstep(0.06, max(0.14, aa * 1.8), max(band, 0.0));
			contour_ink = vec3(0.020, 0.014, 0.012);
			edge_weight = 0.18;
		} else if (style == 2) {
			// Powerhouse / vent steam & smoke (soft layered wisp, no stacked pancake outline).
			float rad_lobe = texture(radial_mask, uv_p).r;
			float smoke = texture(erosion_mask, uv_p * 0.85 + vec2(v_seed * 0.73, v_seed * 0.41)).r;
			float field = rad_lobe * (0.60 + 0.40 * smoke);
			float aa = clamp(fwidth(field), 0.025, 0.08);
			float thresh = mix(0.16, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.3));
			float band = field - thresh;
			a = smoothstep(-aa - 0.05, aa * 1.4 + 0.10, band) * (1.0 - smoothstep(0.65, 1.0, r));
			float lit = smoothstep(-0.18, 0.30, -p.y * 0.85 - p.x * 0.45);
			col = mix(col * vec3(0.58, 0.56, 0.56), col * 0.96, lit);
			rim = 1.0 - smoothstep(0.06, max(0.14, aa * 1.8), max(band, 0.0));
			contour_ink = vec3(0.030, 0.028, 0.026);
			edge_weight = 0.18;
		} else {
			// Crisp tiny ambient insects/midges (`spill_midges`, `alpha == 1.0`).
			a = 1.0 - smoothstep(0.55, 0.78, r);
			rim = 0.0;
			edge_weight = 0.0;
		}
	} else if (shape == 1) {
		// Directional streaks: Highdraft wind ribbons, Spillway spray crests, Dig sparks, Dust squalls.
		if (style == 4) {
			// Highdraft soft gossamer wind ribbon (feathered cross-section & ends, zero 2D black outline).
			float bend = sin(p.y * 3.14159) * 0.22 * (v_seed > 0.5 ? 1.0 : -1.0);
			float along = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
			float half_w = max(0.04, 0.38 * pow(along, 0.85));
			float across_d = 1.0 - clamp(abs(p.x - bend) / half_w, 0.0, 1.0);
			float lane = floor(v_seed * 4.0) * 0.24 + 0.03;
			float rib = texture(wind_mask, vec2(lane + UV.x * 0.20, uv_p.y)).r;
			float field = (0.52 * across_d * across_d + 0.48 * rib * across_d) * smoothstep(0.0, 0.24, along);
			float band = field - mix(0.22, 0.72, pow(clamp(v_life, 0.0, 1.0), 1.25));
			a = smoothstep(-0.14, 0.24, band) * smoothstep(0.0, 0.22, along);
			float face = smoothstep(-0.12, 0.28, p.x - bend);
			col = mix(vec3(0.68, 0.75, 0.79), vec3(0.88, 0.88, 0.84), face);
			rim = 0.0;
			edge_weight = 0.0;
		} else if (style == 9) {
			vec2 torn = torn_water(vec2(p.x * 1.15, p.y), vec2(0.03, 0.11), v_seed, v_life);
			a = torn.x;
			col *= mix(vec3(0.58, 0.56, 0.53), vec3(1.0), torn.y);
		} else if (style == 10) {
			// Drops torn off the water, a few to a quad, drawn out along their flight. They shrink as they fall apart.
			for (int i = 0; i < 4; i++) {
				vec3 luck = fract(sin((floor(v_seed * 61.0 + 0.5) + float(i)) * vec3(12.9898, 78.233, 37.719)) * 43758.5453);
				float reach = mix(0.10, 0.34, luck.z * luck.z);
				vec2 off = (p - vec2(luck.x - 0.5, (luck.y - 0.5) * 1.2)) / vec2(reach * 0.42, reach);
				off.x *= 1.0 + 0.6 * off.y;
				a = max(a, 1.0 - smoothstep(0.55, 1.0, length(off) + 0.7 * v_life * v_life));
			}
			col *= mix(0.72, 1.08, smoothstep(0.5, -0.5, p.x));
		} else if (style == 3) {
			// Dig drill sparks & relay bursts: true-linear incandescent #D96E2C -> #F4C155 -> #FDEF98 needle spears!
			float spark = texture(radial_mask, uv_p).b;
			float aa = clamp(fwidth(spark), 0.015, 0.055);
			float band = spark - mix(0.06, 0.68, v_life);
			a = smoothstep(-aa, aa * 1.1, band);
			float gold_t = smoothstep(0.12 - aa, 0.26 + aa, max(band, 0.0));
			float core = smoothstep(0.28 - aa, 0.44 + aa, max(band, 0.0));
			col = mix(vec3(0.720, 0.145, 0.022), vec3(0.905, 0.520, 0.085), gold_t);
			col = mix(col, vec3(0.980, 0.840, 0.280), core * 0.85);
		} else {
			// Sleek organic S-curved calligraphic ochre dust squall whip-ribbons (ZERO bloated blimps or comb-teeth!).
			float bend = sin(p.y * 3.14159 + v_seed * 2.4) * 0.24 * (v_seed > 0.5 ? 1.0 : -1.0);
			float along = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
			float half_w = max(0.035, 0.32 * pow(along, 0.82));
			float across_d = 1.0 - clamp(abs(p.x - bend) / half_w, 0.0, 1.0);
			float lane = floor(v_seed * 4.0) * 0.24 + 0.03;
			float whip = texture(wind_mask, vec2(lane + UV.x * 0.20, uv_p.y * 0.90)).r;
			float field = across_d * (0.64 + 0.38 * whip) * smoothstep(0.0, 0.14, along);
			float aa = clamp(fwidth(field), 0.015, 0.055);
			float band = field - mix(0.16, 0.64, v_life);
			a = smoothstep(-aa, aa * 1.1, band);
			float hi = smoothstep(0.16 - aa, 0.21 + aa, max(band, 0.0));
			col = mix(vec3(0.280, 0.140, 0.055), vec3(0.680, 0.420, 0.165), hi);
			rim = 1.0 - smoothstep(0.065, max(0.135, aa * 1.8), max(band, 0.0));
			contour_ink = vec3(0.035, 0.018, 0.010);
			edge_weight = 0.95;
		}
	} else if (shape == 2) {
		// A torn flake: a bent, lopsided oval with a ragged edge. Nothing in the air shows a corner.
		float grit = texture(erosion_mask, uv_p * 1.6 + vec2(v_seed * 0.47, v_seed * 0.83)).g;
		vec2 q = vec2(p.x * 1.4 + (v_seed - 0.5) * 0.5 * p.y + 0.2 * (p.y * p.y - 0.3), p.y);
		float chip = length(q) - (grit - 0.5) * 0.3;
		a = smoothstep(0.90, 0.76, chip) * smoothstep(1.0, 0.92, r);
		rim = ink > 0.0 ? smoothstep(0.64, 0.82, chip) : 0.0;
		col *= FRONT_FACING ? 1.0 : 0.72;
	} else if (shape == 3) {
		// Ripples and foam lying on water, or serrated shockwave and relay rings.
		if (style == 1) {
			// A ripple is only bent water: the slope that leans towards the eye shows the dark depth, the one that leans
			// away the sky. So a ring stays thin and whole, and is gone where the water is flat again.
			float age = clamp(v_life, 0.0, 1.0);
			float wide = max(mix(0.075, 0.035, age), fwidth(r) * 1.2);
			// No two drops are the same size, and none is quite round.
			float turn = atan(p.y, p.x);
			float ring = 0.58 + 0.16 * fract(v_seed * 7.31) + 0.040 * sin(turn * 2.0 + v_seed * 6.283185) + 0.022 * sin(turn * 3.0 - v_seed * 17.0);
			float off = (r - ring) / wide;
			float lean = sin(off * 2.4) * exp(-off * off * 0.55);
			vec2 out_way = normalize(v_world.xz - centre.xz + vec2(1e-5));
			vec2 eye_way = normalize(CAMERA_POSITION_WORLD.xz - centre.xz + vec2(1e-5));
			float to_eye = lean * dot(out_way, eye_way);
			float dark = smoothstep(-0.25, 0.25, to_eye);
			col = mix(vec3(0.46, 0.58, 0.63), vec3(0.020, 0.045, 0.038), dark);
			a = (abs(to_eye) * mix(0.42, 0.55, dark) + abs(lean) * 0.12) * pow(1.0 - age, 1.4) * smoothstep(1.0, 0.94, r);
		} else if (style == 9) {
			// Rafts of foam, never a hoop.
			vec2 torn = torn_water(p, vec2(0.22), v_seed, v_life);
			a = torn.x;
			col *= mix(0.72, 1.0, torn.y);
		} else {
			float shock = texture(wind_mask, uv_p).b;
			float aa = max(fwidth(shock), 0.015);
			float thresh = mix(0.10, 0.72, pow(clamp(v_life, 0.0, 1.0), 1.2));
			float band = shock - thresh;
			a = smoothstep(-aa, aa * 1.3, band);
			float core = smoothstep(0.16 - aa, 0.30 + aa, max(band, 0.0));
			col = mix(col * 0.90, mix(col * 1.22, vec3(0.99, 0.94, 0.72), 0.45), core);
		}
	} else if (shape == 4) {
		// Four thin rays round a round core.
		vec2 q = abs(p);
		float d_star = min(q.x * 4.8 + q.y * 0.95, q.y * 4.8 + q.x * 0.95);
		float d_core = r * 2.2;
		float shape_d = min(d_star, d_core);
		float aa = max(fwidth(shape_d), 0.018);
		a = 1.0 - smoothstep(0.88 - aa, 0.96 + aa, shape_d);
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.32, 0.55, shape_d));
	} else {
		// Sunlit mist-scattered rainbow: soft pastel prism fading delicately into aerated spray.
		float band = (r - 0.60) / 0.34;
		float arch = pow(max(sin(clamp(band, 0.0, 1.0) * 3.14159), 0.0), 1.65);
		float rise = smoothstep(0.0, -0.22, p.y);
		a = step(0.0, band) * step(band, 1.0) * arch * rise * 0.44;
		vec3 hue = clamp(abs(fract(vec3(band * 0.78) + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
		vec3 mist_prism = mix(vec3(0.90, 0.95, 0.96), hue, 0.42);
		col = mix(col, mist_prism, 0.58);
	}
	col = mix(col, contour_ink, rim * edge_weight);
	float cam_d = distance(centre, CAMERA_POSITION_WORLD);
	float fade = smoothstep(near_fade * 0.4, near_fade, cam_d);
	if (style == 6) {
		// Prevent giant near-camera dust squall streaks from photobombing right across the lens!
		fade *= smoothstep(6.5, 13.0, cam_d);
	}
	if (style == 4) {
		// Keep Highdraft wind ribbons from crossing right in front of the lens or shed foreground.
		fade *= smoothstep(10.0, 22.0, cam_d);
	}
	if (clear_zone) {
		fade *= smoothstep(clear_radius * 0.55, clear_radius, distance(centre, clear_center));
	}
	// Keep cel-inked splash/foam crisp while atmospheric clouds/wind (style 4) and steam/smoke (2, 5) respect translucent alpha.
	float life_a = smoothstep(0.0, (style == 6) ? 0.015 : 0.22, COLOR.a);
	float cel_boost = (style == 1 || style == 6 || style == 7 || style == 9) ? max(tint.a, 0.88) * life_a
		: ((style == 2 || style == 5) ? max(tint.a, 0.42) * life_a : COLOR.a * tint.a * life_a);
	ALBEDO = col;
	ALPHA = clamp(a * cel_boost * fade, 0.0, 0.96);
}
"""

static var _shaders: Dictionary[bool, Shader] = {}
static var _materials := {}
static var _quad_meshes := {}
static var _anchor_processes := {}


static func reset_for_tests() -> void:
	_shaders.clear()
	_materials.clear()
	_quad_meshes.clear()
	_anchor_processes.clear()
	reduced_motion = false


static func facing_of(shape: String) -> int:
	match shape:
		"streak":
			return 1
		"paper":
			return 2
		"ring":
			return 3
	return 0


static func style_of(id: String) -> int:
	if id in ["spill_surge_plume", "spill_bridge_dust"]:
		return 4
	if id in ["spill_mist", "dig_haze"]:
		return 8
	if id == "spill_midges":
		return 0
	if id in ["spill_falls_mist", "lm_dam_foot_mist"]:
		return 7
	if id in ["spill_surge_veil", "spill_surge_mist", "spill_surge_spray", "spill_surge_foot"]:
		return 10
	if id == "weather_dust_streaks":
		return 6
	if id in ["dig_rockfall_dust", "dig_vent_steam", "dig_drill_grit"]:
		return 5
	if id.begins_with("spill_powerhouse") or id.begins_with("lm_penstock") or id in ["lm_island_dust_trail", "mod_hidden_haze", "drum_smoke"]:
		return 2
	if id in ["spill_ripples", "spill_splash_ring", "spill_wake_foam"]:
		return 1
	if id.begins_with("spill_") or id.begins_with("lm_dam"):
		return 9
	if id.begins_with("relay_") or id in ["dig_lamp_specks", "dig_drill_sparks", "lm_headframe_beam_dust",
			"lm_headframe_sheave_sparks", "lm_island_tether_sparks", "camp_fire_embers", "drum_fire", "drum_sparks"]:
		return 3
	if id.begins_with("hd_") or id.begins_with("lm_spire") or id == "weather_storm_rain":
		return 4
	return 0


static func material(shape: String, blend: String, ambient := false, ink := 0.0, near_m := 2.5, style := 0) -> ShaderMaterial:
	var key := "%s|%s|%s|%.2f|%.1f|%d" % [shape, blend, ambient, ink, near_m, style]
	if _materials.has(key):
		return _materials[key]
	var additive := blend == "add"
	if not _shaders.has(additive):
		var shader := Shader.new()
		shader.code = _SHADER % ("blend_add, depth_draw_never" if additive else "blend_mix, depth_draw_never")
		_shaders[additive] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[additive]
	mat.set_shader_parameter("shape", SHAPES.find(shape))
	mat.set_shader_parameter("facing", facing_of(shape))
	mat.set_shader_parameter("style", style)
	mat.set_shader_parameter("ink", ink)
	mat.set_shader_parameter("clear_zone", ambient)
	mat.set_shader_parameter("clear_radius", CLEAR_RADIUS)
	mat.set_shader_parameter("near_fade", near_m)
	var atlas := FxLibrary.erosion_atlas()
	if atlas != null:
		mat.set_shader_parameter("erosion_mask", atlas)
	var rad := FxLibrary.radial_masks()
	if rad != null:
		mat.set_shader_parameter("radial_mask", rad)
	var wind := FxLibrary.wind_ribbon()
	if wind != null:
		mat.set_shader_parameter("wind_mask", wind)
	mat.render_priority = int(additive)
	_materials[key] = mat
	return mat


static func set_clear(center: Vector3) -> void:
	for key in _materials:
		var mat: ShaderMaterial = _materials[key]
		if mat.get_shader_parameter("clear_zone"):
			mat.set_shader_parameter("clear_center", center)


static func ambient_materials() -> Array:
	return _materials.values().filter(func(m): return m.get_shader_parameter("clear_zone"))


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for pt in points:
		c.add_point(pt)
	var tex := CurveTexture.new()
	tex.curve = c
	return tex


static func _gradient(colours: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colours.size():
		offsets.append(float(i) / maxf(1.0, colours.size() - 1.0))
		cols.append(colours[i])
	g.offsets = offsets
	g.colors = cols
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


static func _scale_curve(kind: String) -> CurveTexture:
	match kind:
		"grow":
			return _curve([Vector2(0.0, 0.35), Vector2(1.0, 1.0)])
		"puff":
			return _curve([Vector2(0.0, 0.25), Vector2(0.3, 0.85), Vector2(1.0, 1.0)])
		"const":
			return _curve([Vector2(0.0, 1.0), Vector2(1.0, 1.0)])
	return _curve([Vector2(0.0, 1.0), Vector2(1.0, 0.2)])


static func _alpha_curve(burst: bool) -> CurveTexture:
	if burst:
		return _curve([Vector2(0.0, 1.0), Vector2(0.6, 0.8), Vector2(1.0, 0.0)])
	return _curve([Vector2(0.0, 0.0), Vector2(0.2, 1.0), Vector2(0.75, 1.0), Vector2(1.0, 0.0)])


static func _emission(pm: ParticleProcessMaterial, s: Dictionary) -> void:
	var emit: Dictionary = s.get("emit", {})
	if emit.has("box"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = emit["box"]
	elif emit.has("sphere"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = emit["sphere"]
	elif emit.has("ring"):
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = emit["ring"]
		pm.emission_ring_inner_radius = emit["ring"] * emit.get("inner", 0.9)
		pm.emission_ring_height = emit.get("height", 0.0)
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
	if s["attach"] != "camera" and s["attach"] != "ball":
		pm.emission_shape_offset = s.get("offset", Vector3.ZERO)


# Releasing a waterfall or flood material can invalidate the transforms
# of a live column or mist in Godot 4.7. Reuse each anchor's material only
# after its owner is gone. Live anchors need independent grain and bounds.
static func _anchor_process(id: String, owner: GPUParticles3D) -> ParticleProcessMaterial:
	var slots: Array = _anchor_processes.get_or_add(id, [])
	for slot in slots:
		if slot.owner.get_ref() == null:
			slot.owner = weakref(owner)
			return slot.material
	var pm := ParticleProcessMaterial.new()
	slots.append({"owner": weakref(owner), "material": pm})
	return pm


static func build(id: String) -> GPUParticles3D:
	var s: Dictionary = Specs.SPECS[id]
	var burst: bool = s["attach"] == "burst"
	var p := GPUParticles3D.new()
	var pm := _anchor_process(id, p) if s["attach"] == "anchor" else ParticleProcessMaterial.new()
	pm.direction = s.get("dir", Vector3.UP)
	pm.spread = s.get("spread", 180.0)
	pm.initial_velocity_min = s["speed"][0]
	pm.initial_velocity_max = s["speed"][1]
	var g = s.get("gravity", 0.0)
	pm.gravity = g if g is Vector3 else Vector3(0.0, float(g), 0.0)
	if s.has("damping"):
		pm.damping_min = s["damping"][0]
		pm.damping_max = s["damping"][1]
	if s.has("radial"):
		pm.radial_velocity_min = s["radial"][0]
		pm.radial_velocity_max = s["radial"][1]
	if s.has("orbit"):
		pm.orbit_velocity_min = s["orbit"][0]
		pm.orbit_velocity_max = s["orbit"][1]
	if s.has("turb"):
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = s["turb"][0]
		pm.turbulence_noise_scale = s["turb"][1]
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
	if s.has("spin"):
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -float(s["spin"])
		pm.angular_velocity_max = float(s["spin"])
	elif s["shape"] == "dot" or s["shape"] == "glint":
		pm.angle_min = -180.0
		pm.angle_max = 180.0
	pm.particle_flag_align_y = s["shape"] == "streak"
	pm.particle_flag_rotate_y = s["shape"] == "paper"
	pm.scale_min = s["size"][0]
	pm.scale_max = s["size"][1]
	pm.scale_curve = _scale_curve(s.get("grow", "fade" if burst else "const"))
	pm.alpha_curve = _alpha_curve(burst)
	_emission(pm, s)
	var colour = s.get("colour", "SAND")
	var glow: float = s.get("glow", 1.0)
	if colour is Array:
		var ramp: Array = colour.map(func(c): return Specs.colour(c))
		if s.get("pick", "life") == "random":
			pm.color_initial_ramp = _gradient(ramp)
		else:
			pm.color_ramp = _gradient(ramp)
		pm.color = Color(glow, glow, glow, float(s.get("alpha", 1.0)))
	else:
		var c: Color = Specs.colour(colour)
		pm.color = Color(c.r * glow, c.g * glow, c.b * glow, float(s.get("alpha", 1.0)))
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	if s["shape"] == "ring":
		mesh.orientation = PlaneMesh.FACE_Y
	if s["shape"] == "streak":
		mesh.size = Vector2(s.get("width", 0.08) * 1.45, 1.0)
	mesh.material = material(s["shape"], s.get("blend", "mix"), s.get("ambient", false), s.get("ink", 0.0), s.get("near_m", 2.5), style_of(id))
	p.name = "WorldFx_%s" % id
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.amount = int(s["max"])
	p.lifetime = s["life"]
	p.one_shot = burst
	p.explosiveness = s.get("explosive", 1.0 if burst else 0.0)
	p.randomness = 0.3 if not burst else 0.0
	p.local_coords = false
	p.emitting = false
	p.preprocess = float(s["life"]) if s.get("warm", not burst) else 0.0
	p.use_fixed_seed = true
	p.seed = SEED
	p.fixed_fps = 30
	p.interpolate = true
	p.visibility_aabb = s.get("aabb", AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60)))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_instance_shader_parameter("tint", Color.WHITE)
	p.set_meta("world_fx", id)
	return p


static func _quad_mesh(size: Vector2) -> ArrayMesh:
	var key := "%.3f:%.3f" % [size.x, size.y]
	if _quad_meshes.has(key):
		return _quad_meshes[key]
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tl := Vector3(-hw, hh, 0.0)
	var bl := Vector3(-hw, -hh, 0.0)
	var br := Vector3(hw, -hh, 0.0)
	var tr := Vector3(hw, hh, 0.0)
	for vert in [[tl, Vector2(0.0, 0.0)], [tr, Vector2(1.0, 0.0)], [br, Vector2(1.0, 1.0)],
		[tl, Vector2(0.0, 0.0)], [br, Vector2(1.0, 1.0)], [bl, Vector2(0.0, 1.0)]]:
		st.set_normal(Vector3.BACK)
		st.set_uv(vert[1])
		st.add_vertex(vert[0])
	var mesh: ArrayMesh = st.commit()
	_quad_meshes[key] = mesh
	return mesh


static func quad(shape: String, size: Vector2, colour: Color, blend := "mix", alpha := 1.0, near_m := 2.5) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _quad_mesh(size)
	view.material_override = material(shape, blend, false, 0.0, near_m, 1 if shape == "dot" else 0)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.set_instance_shader_parameter("tint", Color(colour.r, colour.g, colour.b, alpha))
	return view


static func share(s: Dictionary, low: bool, reduced: bool) -> float:
	var r := float(s.get("low", 0.5)) if low else 1.0
	if reduced:
		r = 0.0 if not s.get("motion", true) else r * 0.5
	return r


static var reduced_motion := false


static func low_preset() -> bool:
	return String(load("res://src/presentation/graphics_preset.gd").current) == "low"


static func dressing_share(id: String, low := false, reduced := false) -> float:
	var row: Dictionary = Specs.DRESSING[id]
	return (float(row.get("low", 1.0)) if low else 1.0) * (float(row.get("reduced", 1.0)) if reduced else 1.0)


static func dressing_count(id: String, full: int, low := false, reduced := false) -> int:
	return int(floor(full * dressing_share(id, low, reduced) + 0.000001))


static func dressing_shown(id: String) -> bool:
	var flag := String(Specs.DRESSING[id].get("preset", ""))
	if flag == "":
		return true
	var preset = load("res://src/presentation/graphics_preset.gd")
	return bool(preset.PRESETS[preset.current].get(flag, true))


static func dressing_colour(id: String) -> Color:
	return Specs.colour(String(Specs.DRESSING[id].get("colour", "SAND")))


static func dressing_alpha(id: String) -> float:
	return float(Specs.DRESSING[id].get("alpha", 1.0))


static func follow_quality(host: Node) -> void:
	load("res://src/presentation/graphics_preset.gd").register_dressing_host(host)


static func cost(id: String, low := false, reduced := false) -> int:
	return int(round(float(Specs.SPECS[id]["max"]) * share(Specs.SPECS[id], low, reduced)))
