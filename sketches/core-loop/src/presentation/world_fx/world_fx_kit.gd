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
// 0 generic, 1 spillway water/foam, 2 steam/smoke/dust/soot, 3 molten ember/sparks/relay, 4 highdraft wind/sky/ice, 5 dig volcanic smoke/vent
uniform int style = 0;
uniform float ink = 0.0;
uniform vec3 ink_colour : source_color = vec3(0.07, 0.07, 0.08);
uniform bool clear_zone = false;
uniform vec3 clear_center = vec3(0.0, -10000.0, 0.0);
uniform float clear_radius = 7.0;
uniform float near_fade = 2.5;
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D radial_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D wind_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
instance uniform vec4 tint : source_color = vec4(1.0);
varying vec3 centre;
varying float v_life;
varying float v_seed;

float seed_of(int id) {
	return fract(sin(float(id) * 12.9898 + 78.233) * 43758.5453);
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
		} else if (style == 1) {
			// Spillway scalloped cel foam & spray: high-opacity #E2E7D4 cream -> #5BA19C seafoam -> #343E41 slate-teal keyline!
			float rad_lobe = texture(radial_mask, uv_p).r;
			float foam = texture(wind_mask, uv_p * 1.05 + vec2(v_seed * 0.61, v_seed * 0.37)).g;
			float field = rad_lobe * (0.45 + 0.65 * foam);
			float aa = max(fwidth(field), 0.015);
			float thresh = mix(0.18, 0.78, pow(clamp(v_life, 0.0, 1.0), 1.35));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float hi = smoothstep(0.16 - aa, 0.28 + aa, max(band, 0.0));
			col = mix(vec3(0.120, 0.365, 0.340), vec3(0.765, 0.805, 0.655), hi);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.032, 0.048, 0.055);
			edge_weight = 0.90;
		} else if (style == 4) {
			// Highdraft stylized sunlit cloud wisps: true-linear #E3E1CD ivory / #ABC1C8 sky + #3A444B slate-ink outline.
			float rad_lobe = texture(radial_mask, uv_p).r;
			float aa = max(fwidth(rad_lobe), 0.015);
			float thresh = mix(0.18, 0.74, pow(clamp(v_life, 0.0, 1.0), 1.4));
			float band = rad_lobe - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float lit = smoothstep(-0.18, 0.30, -p.y - p.x * 0.3);
			col = mix(vec3(0.407, 0.533, 0.578), vec3(0.768, 0.753, 0.610), lit);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.042, 0.058, 0.070);
			edge_weight = 0.88;
		} else if (style == 5) {
			// Dig volcanic basalt smoke & vent plume: true-linear #352B25/#4C372B charcoal soot + #9A5931 rust under-lit + #2B1F19 ink!
			float rad_lobe = texture(radial_mask, uv_p).r;
			float smoke = texture(erosion_mask, uv_p * 0.85 + vec2(v_seed * 0.73, v_seed * 0.41)).r;
			float field = rad_lobe * (0.58 + 0.44 * smoke);
			float aa = max(fwidth(field), 0.015);
			float thresh = mix(0.16, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.3));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float under_lit = smoothstep(0.22, -0.50, p.y);
			float ember_band = smoothstep(0.06, 0.22, max(band, 0.0)) * (1.0 - smoothstep(0.22, 0.44, max(band, 0.0)));
			vec3 soot = mix(vec3(0.042, 0.026, 0.019), vec3(0.105, 0.056, 0.036), smoothstep(-0.2, 0.35, -p.y));
			soot = mix(soot, vec3(0.323, 0.100, 0.030), under_lit * 0.85);
			col = mix(soot, vec3(0.870, 0.285, 0.035), ember_band * under_lit * 0.78);
			rim = 1.0 - smoothstep(0.0, max(0.10, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.018, 0.011, 0.008);
			edge_weight = 0.94;
		} else {
			// Billowy gouache smoke, powerhouse steam, camp smoke (Swiss-cheese erosion + bold dark contour!).
			float rad_lobe = texture(radial_mask, uv_p).r;
			float smoke = texture(erosion_mask, uv_p * 0.85 + vec2(v_seed * 0.73, v_seed * 0.41)).r;
			float field = rad_lobe * (0.60 + 0.40 * smoke);
			float aa = max(fwidth(field), 0.015);
			float thresh = mix(0.16, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.3));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float lit = smoothstep(-0.18, 0.30, -p.y * 0.85 - p.x * 0.45);
			col = mix(col * vec3(0.68, 0.65, 0.66), col * 1.10, lit);
			rim = 1.0 - smoothstep(0.0, max(0.10, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.08, 0.075, 0.07);
			edge_weight = 0.86;
		}
	} else if (shape == 1) {
		// Directional streaks: Highdraft wind ribbons, Spillway spray crests, Dig sparks, Dust squalls.
		if (style == 4) {
			float rib = texture(wind_mask, vec2(uv_p.x * 0.45 + v_seed * 0.8, uv_p.y)).r;
			float along = smoothstep(-1.0, -0.30, p.y) * smoothstep(1.0, 0.40, p.y);
			float across = 1.0 - smoothstep(0.60, 1.0, abs(p.x));
			float field = rib * along * across;
			float aa = max(fwidth(field), 0.015);
			float band = field - mix(0.08, 0.52, v_life);
			a = smoothstep(-aa, aa * 1.2, band);
			float face = smoothstep(-0.1, 0.30, p.x);
			col = mix(vec3(0.67, 0.76, 0.78), vec3(0.89, 0.88, 0.80), face);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.20, 0.25, 0.28);
			edge_weight = 0.82;
		} else if (style == 1) {
			// Spillway curling water spray & splash crown: crisp opaque #E2E7D4 cream crest -> #5BA19C teal -> #343E41 ink!
			float spray = texture(radial_mask, uv_p).b;
			float foam = texture(wind_mask, uv_p * vec2(1.1, 1.4) + vec2(v_seed * 0.5, 0.0)).g;
			float field = spray * (0.62 + 0.45 * foam);
			float aa = max(fwidth(field), 0.015);
			float band = field - mix(0.10, 0.68, v_life);
			a = smoothstep(-aa, aa * 1.2, band);
			float crest = smoothstep(0.14 - aa, 0.26 + aa, max(band, 0.0));
			col = mix(vec3(0.36, 0.63, 0.61), vec3(0.89, 0.91, 0.83), crest);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.16, 0.21, 0.23);
			edge_weight = 0.88;
		} else if (style == 3) {
			// Dig drill sparks & relay bursts: true-linear incandescent #D96E2C -> #F4C155 -> #FDEF98 needle spears!
			float spark = texture(radial_mask, uv_p).b;
			float aa = max(fwidth(spark), 0.015);
			float band = spark - mix(0.06, 0.68, v_life);
			a = smoothstep(-aa, aa * 1.1, band);
			float gold_t = smoothstep(0.12 - aa, 0.26 + aa, max(band, 0.0));
			float core = smoothstep(0.28 - aa, 0.44 + aa, max(band, 0.0));
			col = mix(vec3(0.720, 0.145, 0.022), vec3(0.905, 0.520, 0.085), gold_t);
			col = mix(col, vec3(0.980, 0.840, 0.280), core * 0.85);
		} else {
			// Dust squall / vortex gouache sweep streaks: crisp ochre-sandstone cel band + dark umber rim!
			float sweep = texture(erosion_mask, vec2(uv_p.x * 0.9 + v_seed * 0.7, uv_p.y * 0.85)).a;
			float taper = (1.0 - smoothstep(0.40, 1.0, abs(p.x))) * smoothstep(-1.0, -0.2, p.y) * smoothstep(1.0, 0.45, p.y);
			float field = sweep * taper;
			float aa = max(fwidth(field), 0.015);
			float band = field - mix(0.08, 0.58, v_life);
			a = smoothstep(-aa, aa * 1.2, band);
			float hi = smoothstep(0.14 - aa, 0.28 + aa, max(band, 0.0));
			col = mix(vec3(0.58, 0.40, 0.24), vec3(0.86, 0.70, 0.44), hi);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.20, 0.14, 0.10);
			edge_weight = 0.82;
		}
	} else if (shape == 2) {
		vec2 q = abs(p);
		a = step(max(q.x, q.y), 0.96);
		rim = ink > 0.0 ? step(0.8, max(q.x, q.y)) : 0.0;
		col *= FRONT_FACING ? 1.0 : 0.72;
	} else if (shape == 3) {
		// Scalloped hand-painted Spillway foam rings OR serrated shockwave/relay rings!
		float ang = atan(p.y, p.x) / 6.283185 + 0.5;
		if (style == 1) {
			float foam = texture(wind_mask, vec2(ang * 2.0 + v_seed * 0.7, r * 1.4 + v_life * 0.3)).g;
			float ring_band = 1.0 - smoothstep(0.04, 0.20, abs(r - 0.78));
			float field = ring_band * (0.44 + 0.74 * foam) * step(r, 1.0);
			float aa = max(fwidth(field), 0.015);
			float thresh = mix(0.18, 0.74, pow(clamp(v_life, 0.0, 1.0), 1.25));
			float band = field - thresh;
			a = smoothstep(-aa, aa * 1.2, band);
			float hi = smoothstep(0.14 - aa, 0.26 + aa, max(band, 0.0));
			col = mix(vec3(0.36, 0.63, 0.61), vec3(0.89, 0.91, 0.83), hi);
			rim = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), max(band, 0.0));
			contour_ink = vec3(0.16, 0.21, 0.23);
			edge_weight = 0.88;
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
		// Faceted 4-point comic diamond glint (zero blurry cross).
		vec2 q = abs(p);
		float d_star = min(q.x * 4.8 + q.y * 0.95, q.y * 4.8 + q.x * 0.95);
		float d_core = (q.x + q.y) * 1.7;
		float shape_d = min(d_star, d_core);
		float aa = max(fwidth(shape_d), 0.018);
		a = 1.0 - smoothstep(0.88 - aa, 0.96 + aa, shape_d);
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.32, 0.55, shape_d));
	} else {
		// A rainbow: the upper half of a band, hue running red outside to violet inside.
		float band = (r - 0.62) / 0.3;
		a = step(0.0, band) * step(band, 1.0) * step(p.y, 0.0) * sin(clamp(band, 0.0, 1.0) * 3.14159);
		vec3 hue = clamp(abs(fract(vec3(band * 0.8) + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
		col = mix(col, hue, 0.85);
	}
	col = mix(col, contour_ink, rim * edge_weight);
	float fade = smoothstep(near_fade * 0.4, near_fade, distance(centre, CAMERA_POSITION_WORLD));
	if (clear_zone) {
		fade *= smoothstep(clear_radius * 0.55, clear_radius, distance(centre, clear_center));
	}
	// Keep cel-inked illustrated particles bold and graphic instead of washing out to faint haze.
	float life_a = smoothstep(0.0, 0.16, COLOR.a);
	float cel_boost = (style == 1 || style == 2 || style == 4 || style == 5) ? max(tint.a, 0.82) * life_a : COLOR.a * tint.a;
	ALBEDO = col;
	ALPHA = clamp(a * cel_boost * fade, 0.0, 0.96);
}
"""

static var _materials := {}
static var _quad_meshes := {}


static func reset_for_tests() -> void:
	_materials.clear()
	_quad_meshes.clear()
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
	if id in ["dig_haze", "dig_rockfall_dust", "dig_vent_steam"]:
		return 5
	if id.begins_with("spill_powerhouse") or id.begins_with("lm_penstock") or id.begins_with("camp_fire_smoke") \
			or id.begins_with("camp_kettle") or id in ["lm_island_dust_trail", "mod_hidden_haze",
			"weather_dust_streaks", "lm_sinkhole_vortex"]:
		return 2
	if id.begins_with("spill_") or id.begins_with("lm_dam"):
		return 1
	if id.begins_with("relay_") or id in ["dig_lamp_specks", "dig_drill_sparks", "lm_headframe_beam_dust",
			"lm_headframe_sheave_sparks", "lm_island_tether_sparks", "camp_fire_embers", "camp_fireflies"]:
		return 3
	if id.begins_with("hd_") or id.begins_with("lm_spire") or id == "weather_storm_rain":
		return 4
	return 0


static func material(shape: String, blend: String, ambient := false, ink := 0.0, near_m := 2.5, style := 0) -> ShaderMaterial:
	var key := "%s|%s|%s|%.2f|%.1f|%d" % [shape, blend, ambient, ink, near_m, style]
	if _materials.has(key):
		return _materials[key]
	var shader := Shader.new()
	shader.code = _SHADER % ("blend_add, depth_draw_never" if blend == "add" else "blend_mix, depth_draw_never")
	var mat := ShaderMaterial.new()
	mat.shader = shader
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
	mat.render_priority = 1 if blend == "add" else 0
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


static func build(id: String) -> GPUParticles3D:
	var s: Dictionary = Specs.SPECS[id]
	var burst: bool = s["attach"] == "burst"
	var pm := ParticleProcessMaterial.new()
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
	var p := GPUParticles3D.new()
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
