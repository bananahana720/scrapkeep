class_name World23ChunkCraft
extends RefCounted

const HeroSculptor := preload("res://src/presentation/craft/hero_kitbash_sculptor.gd")
const Lookdev := preload("res://src/presentation/craft/craft_lookdev.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const DETAIL_TEX_PATH := "res://assets/textures/craft/oxidized_iron_detail.png"


class LegacyMaterialArrayMesh extends ArrayMesh:
	var material: Material = null


static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _cloud_shader: Shader = null
static var _bolt_shader: Shader = null
static var _wake_shader: Shader = null
static var _aura_shader: Shader = null
static var _micro_normal_tex: ImageTexture = null
static var _detail_tex: Texture2D = null


static func _reset() -> void:
	reset_for_tests()


static func reset_for_tests() -> void:
	_mesh_cache.clear()
	_mat_cache.clear()
	_cloud_shader = null
	_bolt_shader = null
	_wake_shader = null
	_aura_shader = null
	_micro_normal_tex = null
	_detail_tex = null


static func warm_shaders() -> void:
	for slot: String in [
		"orbital_verdigris", "orbital_charcoal", "orbital_copper", "orbital_brass",
		"orbital_ice_arc", "orbital_kindness_plate", "orbital_hazard_glow",
	]:
		get_material(slot)
	build_lightning_bolt_material()
	build_slipstream_wake_material(Palette.ICE)
	build_electric_aura_material(Palette.ICE)


static func apply_surface_materials_to_mesh(am: ArrayMesh) -> void:
	if am == null:
		return
	for i in am.get_surface_count():
		var slot := am.surface_get_name(i)
		var mat := get_material(slot)
		if mat != null:
			am.surface_set_material(i, mat)


static func detail_texture() -> Texture2D:
	if _detail_tex != null:
		return _detail_tex
	if ResourceLoader.exists(DETAIL_TEX_PATH):
		_detail_tex = load(DETAIL_TEX_PATH) as Texture2D
	if _detail_tex == null:
		_detail_tex = Palette.painted_texture(256)
	return _detail_tex


static func micro_normal_texture() -> ImageTexture:
	if _micro_normal_tex != null:
		return _micro_normal_tex
	var sz := 128
	var noise := FastNoiseLite.new()
	noise.seed = 40731
	noise.frequency = 0.09
	noise.fractal_octaves = 3
	var h := noise.get_seamless_image(sz, sz)
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGB8)
	for y in sz:
		var ym := (y - 1 + sz) % sz
		var yp := (y + 1) % sz
		for x in sz:
			var xm := (x - 1 + sz) % sz
			var xp := (x + 1) % sz
			var dx := (h.get_pixel(xp, y).r - h.get_pixel(xm, y).r) * 2.2
			var dy := (h.get_pixel(x, yp).r - h.get_pixel(x, ym).r) * 2.2
			var n := Vector3(-dx, -dy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	img.generate_mipmaps()
	_micro_normal_tex = ImageTexture.create_from_image(img)
	return _micro_normal_tex


static func make_weathered_pbr(
	albedo: Color,
	roughness: float = 0.72,
	metallic: float = 0.24,
	emit_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	emit_energy: float = 0.0,
	triplanar_scale: float = 0.35,
	normal_scale: float = 0.42
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.albedo_texture = Palette.painted_texture(256)
	mat.roughness = roughness
	mat.roughness_texture = Palette.painted_texture(256)
	mat.metallic = metallic
	mat.normal_enabled = true
	mat.normal_texture = micro_normal_texture()
	mat.normal_scale = normal_scale
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * triplanar_scale
	if emit_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emit_color
		mat.emission_energy_multiplier = FlashGuard.emit(emit_energy)
	return mat


static func enrich_standard_pbr(mat: StandardMaterial3D, normal_scale: float = 0.38, triplanar_scale: float = 0.22) -> StandardMaterial3D:
	if mat == null:
		return null
	if mat.albedo_texture == null:
		mat.albedo_texture = Palette.painted_texture(256)
	if mat.roughness_texture == null:
		mat.roughness_texture = Palette.painted_texture(256)
	mat.normal_enabled = true
	if mat.normal_texture == null:
		mat.normal_texture = micro_normal_texture()
	mat.normal_scale = normal_scale
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * triplanar_scale
	return mat


static func get_material(slot: String) -> Material:
	if slot == "hazard_stripe" or slot == "dig_hazard_stripe":
		return Palette.hazard_stripe()
	if _mat_cache.has(slot):
		var cached := _mat_cache[slot] as ShaderMaterial
		if cached != null and cached.shader != null and cached.shader.resource_path == Lookdev.MASTER_SHADER_PATH:
			cached.set_shader_parameter("reduce_flashes", FlashGuard.on)
		return cached

	var mat: ShaderMaterial = null
	match slot:
		"orbital_rib_hull":
			mat = _dup_preset("oxidized_hull_plating", "orbital_rib_hull")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Color(0.56, 0.54, 0.47, 1.0))
				mat.set_shader_parameter("secondary_albedo", Color(0.44, 0.43, 0.38, 1.0))
				mat.set_shader_parameter("base_metallic", 0.36)
				mat.set_shader_parameter("base_roughness", 0.62)
				mat.set_shader_parameter("edge_wear_albedo", Color(0.76, 0.74, 0.68, 1.0))
				mat.set_shader_parameter("edge_wear_strength", 0.68)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_verdigris":
			mat = _dup_preset("oxidized_hull_plating", "orbital_verdigris")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Palette.OLD_VERDIGRIS)
				mat.set_shader_parameter("secondary_albedo", Palette.VERDIGRIS)
				mat.set_shader_parameter("base_metallic", 0.34)
				mat.set_shader_parameter("base_roughness", 0.62)
				mat.set_shader_parameter("edge_wear_albedo", Color(0.68, 0.76, 0.72, 1.0))
				mat.set_shader_parameter("edge_wear_strength", 0.65)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_charcoal":
			mat = _dup_preset("oil_slicked_iron", "orbital_charcoal")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Palette.CHARCOAL.lightened(0.06))
				mat.set_shader_parameter("secondary_albedo", Palette.CHARCOAL)
				mat.set_shader_parameter("base_metallic", 0.42)
				mat.set_shader_parameter("base_roughness", 0.56)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_copper":
			mat = _dup_preset("oxidized_hull_plating", "orbital_copper")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Palette.COPPER)
				mat.set_shader_parameter("secondary_albedo", Palette.COPPER.darkened(0.24))
				mat.set_shader_parameter("base_metallic", 0.72)
				mat.set_shader_parameter("base_roughness", 0.38)
				mat.set_shader_parameter("edge_wear_albedo", Color("e4bc8a"))
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_brass":
			mat = _dup_preset("oxidized_hull_plating", "orbital_brass")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Palette.BRASS)
				mat.set_shader_parameter("secondary_albedo", Palette.BRASS.darkened(0.24))
				mat.set_shader_parameter("base_metallic", 0.68)
				mat.set_shader_parameter("base_roughness", 0.38)
				mat.set_shader_parameter("edge_wear_albedo", Color("f2dc9a"))
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_ice_arc":
			mat = _dup_preset("plasma_conduit_core", "orbital_ice_arc")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Color(0.24, 0.44, 0.48, 1.0))
				mat.set_shader_parameter("secondary_albedo", Color(0.18, 0.34, 0.39, 1.0))
				mat.set_shader_parameter("emissive_color", Palette.ICE)
				mat.set_shader_parameter("emissive_secondary_color", Palette.ARC)
				mat.set_shader_parameter("emissive_energy", 2.8)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_kindness_plate":
			mat = _dup_preset("plasma_conduit_core", "orbital_kindness_plate")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Palette.KINDNESS.darkened(0.22))
				mat.set_shader_parameter("secondary_albedo", Palette.KINDNESS.darkened(0.38))
				mat.set_shader_parameter("base_roughness", 0.28)
				mat.set_shader_parameter("base_metallic", 0.18)
				mat.set_shader_parameter("emissive_color", Palette.KINDNESS)
				mat.set_shader_parameter("emissive_secondary_color", Palette.KINDNESS.lightened(0.18))
				mat.set_shader_parameter("emissive_gradient_mix", 0.28)
				mat.set_shader_parameter("emissive_energy", 2.1)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		"orbital_hazard_glow":
			mat = _dup_preset("plasma_conduit_core", "orbital_hazard_glow")
			if mat != null:
				mat.set_shader_parameter("base_albedo", Color(0.24, 0.12, 0.10, 1.0))
				mat.set_shader_parameter("secondary_albedo", Color(0.18, 0.09, 0.08, 1.0))
				mat.set_shader_parameter("emissive_color", Palette.HAZARD)
				mat.set_shader_parameter("emissive_secondary_color", Palette.AMBER)
				mat.set_shader_parameter("emissive_energy", 3.2)
				mat.set_shader_parameter("foot_grime_height", 0.0)
		_:
			mat = _dup_preset("oil_slicked_iron", "world23_default_iron")
			if mat != null:
				mat.set_shader_parameter("foot_grime_height", 0.0)

	if mat != null:
		if mat.shader != null and mat.shader.resource_path == Lookdev.MASTER_SHADER_PATH:
			mat.set_shader_parameter("reduce_flashes", FlashGuard.on)
		_mat_cache[slot] = mat
	return mat


static func build_cloud_sea_material(base_tex: Texture2D, cloud_col: Color, fill_col: Color) -> ShaderMaterial:
	if _cloud_shader == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D cloud_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 cloud_tint : source_color = vec3(0.95, 0.91, 0.85);
uniform vec3 shadow_tint : source_color = vec3(0.58, 0.68, 0.78);
uniform vec3 horizon_tint : source_color = vec3(0.84, 0.87, 0.92);
uniform float tile_scale = 8.0;
uniform float fade_radius = 740.0;
uniform bool reduce_flashes = false;

global uniform vec4 cliff_cut;
varying vec3 cloud_world_pos;

float cloud_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(cloud_hash(i), cloud_hash(i + vec2(1.0, 0.0)), u.x),
		mix(cloud_hash(i + vec2(0.0, 1.0)), cloud_hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	// The cloud sea is below the ground and would cover the cut rock.
	if (cliff_cut.w > 0.0) {
		VERTEX = vec3(0.0);
	}
	cloud_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float drift_speed = reduce_flashes ? 0.0 : 0.0028;
	vec2 uv_a = UV * tile_scale + vec2(TIME * drift_speed, TIME * drift_speed * 0.45);
	vec2 uv_b = UV * (tile_scale * 1.85) - vec2(TIME * drift_speed * 0.65, TIME * drift_speed * 0.30);
	vec3 tex_a = texture(cloud_tex, uv_a).rgb;
	vec3 tex_b = texture(cloud_tex, uv_b).rgb;
	float wisp = cloud_noise(cloud_world_pos.xz * 0.012 + vec2(TIME * drift_speed * 8.0, 0.0));
	float billow = clamp(dot(tex_a, vec3(0.333)) * 0.62 + dot(tex_b, vec3(0.333)) * 0.26 + wisp * 0.22, 0.0, 1.0);
	float ridge = smoothstep(0.28, 0.78, billow);
	vec3 col = mix(shadow_tint, cloud_tint, ridge);
	float dist_norm = clamp(length(cloud_world_pos.xz) / max(fade_radius, 100.0), 0.0, 1.0);
	float h_mix = smoothstep(0.45, 0.98, dist_norm);
	col = mix(col, horizon_tint, h_mix * 0.62);
	float bump_h = ridge * 0.06;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 n_soft = normalize(NORMAL - normalize(cross(dpdy, NORMAL)) * dFdx(bump_h) * 1.4 - normalize(cross(NORMAL, dpdx)) * dFdy(bump_h) * 1.4);
	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.84, ridge);
	METALLIC = 0.0;
	SPECULAR = 0.15;
	NORMAL = n_soft;
	EMISSION = col * (0.14 + ridge * 0.08);
}
"""
		_cloud_shader = sh
	var mat := ShaderMaterial.new()
	mat.resource_name = "highdraft_cloud_sea_shader"
	mat.shader = _cloud_shader
	if base_tex != null:
		mat.set_shader_parameter("cloud_tex", base_tex)
	mat.set_shader_parameter("cloud_tint", cloud_col)
	mat.set_shader_parameter("shadow_tint", cloud_col.lerp(fill_col, 0.58))
	mat.set_shader_parameter("horizon_tint", cloud_col.lerp(fill_col, 0.24))
	mat.set_shader_parameter("reduce_flashes", FlashGuard.on)
	return mat


static func build_lightning_bolt_material() -> ShaderMaterial:
	if _bolt_shader == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 core_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 arc_color : source_color = vec3(0.55, 0.94, 0.85);
uniform float fade_alpha = 1.0;
uniform float energy = 3.2;

void fragment() {
	float pulse = 0.86 + 0.14 * sin(TIME * 28.0 + UV.y * 18.0);
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	vec3 col = mix(arc_color, core_color, smoothstep(0.15, 0.85, edge));
	ALBEDO = col * energy * pulse;
	ALPHA = clamp(fade_alpha * (0.55 + 0.45 * edge), 0.0, 1.0);
}
"""
		_bolt_shader = sh
	var mat := ShaderMaterial.new()
	mat.resource_name = "highdraft_lightning_bolt_shader"
	mat.shader = _bolt_shader
	mat.set_shader_parameter("fade_alpha", 1.0)
	return mat


static func build_slipstream_wake_material(tint: Color) -> ShaderMaterial:
	if _wake_shader == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 wake_color : source_color = vec4(0.78, 0.94, 1.0, 0.34);
uniform bool reduce_flashes = false;

void fragment() {
	float spd = reduce_flashes ? 0.4 : 2.6;
	float streak = 0.55 + 0.45 * sin((UV.y * 12.0 - TIME * spd) * 3.14159);
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float fresnel = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.2);
	ALBEDO = wake_color.rgb * (0.95 + 0.35 * streak);
	ALPHA = clamp(wake_color.a * (0.45 + 0.55 * streak) * (0.35 + 0.65 * edge + fresnel * 0.25), 0.0, 0.85);
}
"""
		_wake_shader = sh
	var mat := ShaderMaterial.new()
	mat.resource_name = "kite_slipstream_wake_shader"
	mat.shader = _wake_shader
	mat.set_shader_parameter("wake_color", Color(tint.r, tint.g, tint.b, tint.a if tint.a < 0.99 else 0.34))
	mat.set_shader_parameter("reduce_flashes", FlashGuard.on)
	return mat


static func build_electric_aura_material(tint: Color) -> ShaderMaterial:
	if _aura_shader == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 arc_color : source_color = vec3(0.78, 0.94, 1.0);
uniform vec3 body_color : source_color = vec3(0.18, 0.32, 0.36);
uniform float emissive_energy = 2.4;
uniform bool reduce_flashes = false;

void fragment() {
	float spd = reduce_flashes ? 1.2 : 7.5;
	float wave = 0.68 + 0.32 * sin(UV.x * 25.13 + TIME * spd);
	ALBEDO = body_color;
	ROUGHNESS = 0.34;
	METALLIC = 0.58;
	EMISSION = arc_color * emissive_energy * wave;
}
"""
		_aura_shader = sh
	var mat := ShaderMaterial.new()
	mat.resource_name = "gap_net_electric_aura_shader"
	mat.shader = _aura_shader
	mat.set_shader_parameter("arc_color", tint)
	mat.set_shader_parameter("reduce_flashes", FlashGuard.on)
	return mat


static func _dup_preset(preset_id: String, res_name: String) -> ShaderMaterial:
	var base := Lookdev.preset_material(preset_id)
	if base == null:
		return null
	var copy := base.duplicate(false) as ShaderMaterial
	copy.resource_name = res_name
	return copy


static func _new_canvas() -> HeroSculptor.KitbashCanvas:
	var canvas := HeroSculptor.create_canvas()
	canvas.ground_foot_grime = false
	return canvas


static func _vc(wear: float, grime: float, emissive: float = 0.0) -> Color:
	return Color(clampf(wear, 0.0, 1.0), clampf(grime, 0.0, 1.0), clampf(emissive, 0.0, 1.0), 1.0)


static func _add_beveled_annulus(
	canvas: HeroSculptor.KitbashCanvas,
	slot: String,
	xform: Transform3D,
	sides: int,
	r_in: float,
	r_out_top: float,
	r_out_bot: float,
	height: float,
	base_wear: float = 0.14,
	base_grime: float = 0.34,
	emissive: float = 0.0,
	edge_wear: float = 0.82
) -> void:
	var n := maxi(sides, 6)
	var hy := height * 0.5
	var bev_y := minf(height * 0.24, 0.08)
	var r_in_top := r_in + minf((r_out_top - r_in) * 0.12, 0.10)
	var flat_inset := minf((r_out_top - r_in_top) * 0.14, 0.12)
	var r_in_flat := r_in_top + flat_inset
	var r_out_flat := r_out_top - flat_inset
	var profile: Array[Vector2] = []
	var pcols: Array[Color] = []
	var c_crest := _vc(edge_wear if emissive < 0.5 else 0.3, minf(base_grime, 0.22), emissive)
	var c_flat := _vc(base_wear, base_grime, emissive)
	profile.append(Vector2(r_in, -hy))
	pcols.append(_vc(base_wear, maxf(base_grime, 0.72), emissive))
	profile.append(Vector2(r_in, hy - bev_y))
	pcols.append(_vc(base_wear, base_grime, emissive))
	profile.append(Vector2(r_in_top, hy))
	pcols.append(c_crest)
	if r_out_flat > r_in_flat + 0.02:
		profile.append(Vector2(r_in_flat, hy))
		pcols.append(c_flat)
		profile.append(Vector2(r_out_flat, hy))
		pcols.append(c_flat)
	profile.append(Vector2(r_out_top, hy))
	pcols.append(c_crest)
	profile.append(Vector2(r_out_bot, -hy + bev_y))
	pcols.append(_vc(base_wear, maxf(base_grime, 0.52), emissive))
	profile.append(Vector2(r_out_bot, -hy))
	pcols.append(_vc(base_wear, maxf(base_grime, 0.76), emissive))
	var pcount := profile.size()
	var rings: Array = []
	for pi in pcount:
		var row: Array[Vector3] = []
		var rp: Vector2 = profile[pi]
		for si in n:
			var ang := TAU * float(si) / float(n)
			row.append(xform * Vector3(cos(ang) * rp.x, rp.y, sin(ang) * rp.x))
		rings.append(row)

	for si in n:
		var nsi := (si + 1) % n
		var mid_ang := TAU * (float(si) + 0.5) / float(n)
		var rad := Vector3(cos(mid_ang), 0.0, sin(mid_ang))
		for pi in pcount:
			var npi := (pi + 1) % pcount
			var d2: Vector2 = profile[npi] - profile[pi]
			var out2 := Vector2(-d2.y, d2.x).normalized()
			var local_n := Vector3(rad.x * out2.x, out2.y, rad.z * out2.x)
			var world_n := (xform.basis * local_n).normalized()
			canvas.add_quad(
				slot,
				rings[pi][si], rings[pi][nsi], rings[npi][nsi], rings[npi][si],
				world_n, pcols[pi], pcols[pi], pcols[npi], pcols[npi]
			)


static func _add_closed_torus(
	canvas: HeroSculptor.KitbashCanvas,
	slot: String,
	xform: Transform3D,
	major_r: float,
	minor_r: float,
	segs: int = 24,
	sides: int = 8,
	wear: float = 0.28,
	grime: float = 0.24,
	emissive: float = 0.0
) -> void:
	var n_seg := maxi(segs, 8)
	var n_side := maxi(sides, 5)
	var rings: Array = []
	var centers: Array[Vector3] = []
	for i in n_seg:
		var ang := TAU * float(i) / float(n_seg)
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		centers.append(xform * (radial * major_r))
		var row: Array[Vector3] = []
		for j in n_side:
			var phi := TAU * float(j) / float(n_side)
			var local_off := radial * (cos(phi) * minor_r) + Vector3(0.0, sin(phi) * minor_r, 0.0)
			row.append(xform * (radial * major_r + local_off))
		rings.append(row)
	var c_out := _vc(wear, grime, emissive)
	for i in n_seg:
		var ni := (i + 1) % n_seg
		for j in n_side:
			var nj := (j + 1) % n_side
			var p00: Vector3 = rings[i][j]
			var p01: Vector3 = rings[i][nj]
			var p11: Vector3 = rings[ni][nj]
			var p10: Vector3 = rings[ni][j]
			var out_n := ((p00 + p01 + p11 + p10) * 0.25 - (centers[i] + centers[ni]) * 0.5).normalized()
			canvas.add_quad(
				slot, p00, p01, p11, p10, out_n, c_out, c_out, c_out, c_out,
				(p00 - centers[i]).normalized(), (p01 - centers[i]).normalized(),
				(p11 - centers[ni]).normalized(), (p10 - centers[ni]).normalized()
			)


static func _add_faceted_orb(
	canvas: HeroSculptor.KitbashCanvas,
	slot: String,
	xform: Transform3D,
	radius: float,
	sides: int = 12,
	wear: float = 0.22,
	grime: float = 0.16,
	emissive: float = 0.0
) -> void:
	var r := maxf(radius, 0.02)
	var n := maxi(sides, 6)
	HeroSculptor.add_chamfered_prism(
		canvas, slot, xform,
		n, r, r, r * 1.16, r * 0.44, r * 0.44, wear, grime, emissive, 0.0, 0.45
	)


static func get_quiet_gun_cradle_mesh() -> ArrayMesh:
	var key := "w3:quiet_gun_cradle"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D.IDENTITY,
		16, 1.48, 1.38, 0.28, 0.05, 0.05, 0.14, 0.54, 0.0, 0.0, 0.82
	)
	_add_beveled_annulus(
		canvas, "orbital_verdigris", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)),
		16, 0.98, 1.24, 1.32, 0.16, 0.18, 0.42, 0.0, 0.86
	)
	for side in [-1.0, 1.0]:
		HeroSculptor.add_chamfered_plate(
			canvas, "orbital_copper",
			Transform3D(Basis.IDENTITY, Vector3(side * 1.10, 0.16, 0.0)),
			Vector3(0.28, 0.30, 0.78), 0.04, 0.20, 0.36, 0.0, 0.88
		)
	var mesh := canvas.commit({"asset_kind": "quiet_gun_cradle"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_quiet_gun_barrel_mesh() -> LegacyMaterialArrayMesh:
	var key := "w3:quiet_gun_barrel"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as LegacyMaterialArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "barrel_body", Transform3D.IDENTITY,
		16, 1.14, 1.04, 3.0, 0.08, 0.08, 0.16, 0.44, 0.0, 0.0, 0.84
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "barrel_body", Transform3D(Basis.IDENTITY, Vector3(0.0, -1.24, 0.0)),
		16, 1.28, 1.22, 0.42, 0.06, 0.06, 0.18, 0.56, 0.0, 0.0, 0.88
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "barrel_body", Transform3D(Basis.IDENTITY, Vector3(0.0, 1.32, 0.0)),
		16, 1.18, 1.12, 0.32, 0.05, 0.05, 0.22, 0.38, 0.0, 0.0, 0.90
	)
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var b := Basis(Vector3.UP, -ang)
		var pos := Vector3(cos(ang) * 1.09, 0.0, sin(ang) * 1.09)
		HeroSculptor.add_chamfered_plate(
			canvas, "barrel_body", Transform3D(b, pos),
			Vector3(0.16, 2.24, 0.18), 0.03, 0.22, 0.48, 0.0, 0.86
		)
	var built := canvas.commit({"asset_kind": "quiet_gun_barrel"})
	var wrapped := LegacyMaterialArrayMesh.new()
	var mat := make_weathered_pbr(Palette.VERDIGRIS, 0.62, 0.34, Color.BLACK, 0.0, 0.42, 0.44)
	wrapped.material = mat
	for s in built.get_surface_count():
		wrapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built.surface_get_arrays(s))
		wrapped.surface_set_name(s, built.surface_get_name(s))
		wrapped.surface_set_material(s, mat)
	_mesh_cache[key] = wrapped
	return wrapped


static func get_quiet_gun_band_mesh(lit: bool, radius: float = 1.16) -> ArrayMesh:
	var key := "w3:quiet_gun_band:%s:%.2f" % [str(lit), radius]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	if not lit:
		_add_beveled_annulus(
			canvas, "band_cold", Transform3D.IDENTITY,
			20, radius - 0.10, radius + 0.02, radius + 0.03, 0.22, 0.16, 0.52, 0.0, 0.80
		)
		var cold_mesh := canvas.commit({"asset_kind": "quiet_gun_band_cold"})
		var cold_mat := make_weathered_pbr(Palette.CHARCOAL.lightened(0.08), 0.62, 0.40, Color.BLACK, 0.0, 0.5, 0.40)
		cold_mesh.surface_set_material(0, cold_mat)
		_mesh_cache[key] = cold_mesh
		return cold_mesh
	var dashes := 12
	var seg_arc := TAU / float(dashes)
	var arc_w := radius * seg_arc * 0.64
	for i in dashes:
		var ang := seg_arc * float(i)
		var b := Basis(Vector3.UP, -ang)
		var pos := Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		HeroSculptor.add_chamfered_plate(
			canvas, "band_lit", Transform3D(b, pos),
			Vector3(0.14, 0.22, arc_w), 0.025, 0.26, 0.10, 1.0, 0.60
		)
	var lit_mesh := canvas.commit({"asset_kind": "quiet_gun_band_lit"})
	var lit_mat := make_weathered_pbr(Palette.ANCIENT, 0.36, 0.22, Palette.ANCIENT, 2.2, 0.65, 0.24)
	lit_mesh.surface_set_material(0, lit_mat)
	_mesh_cache[key] = lit_mesh
	return lit_mesh


static func get_quiet_gun_plug_mesh() -> ArrayMesh:
	var key := "w3:quiet_gun_plug"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_brass", Transform3D.IDENTITY,
		16, 0.82, 0.72, 0.38, 0.05, 0.05, 0.20, 0.32, 0.0, 0.0, 0.88
	)
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_copper", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.26, 0.0)),
		Vector3(0.86, 0.14, 0.18), 0.03, 0.24, 0.28, 0.0, 0.90
	)
	var mesh := canvas.commit({"asset_kind": "quiet_gun_plug"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_takeover_bezel_mesh() -> ArrayMesh:
	var key := "w3:takeover_bezel"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_charcoal", Transform3D.IDENTITY,
		Vector3(4.36, 1.92, 0.20), 0.06, 0.14, 0.44, 0.0, 0.86
	)
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_verdigris", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98, 0.12)),
		Vector3(4.24, 0.16, 0.34), 0.04, 0.18, 0.36, 0.0, 0.88
	)
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_verdigris", Transform3D(Basis.IDENTITY, Vector3(0.0, -0.96, 0.08)),
		Vector3(4.12, 0.16, 0.26), 0.04, 0.18, 0.46, 0.0, 0.84
	)
	for sx in [-1.0, 1.0]:
		HeroSculptor.add_chamfered_plate(
			canvas, "orbital_copper", Transform3D(Basis.IDENTITY, Vector3(sx * 2.18, 0.0, 0.04)),
			Vector3(0.22, 1.72, 0.26), 0.04, 0.20, 0.38, 0.0, 0.88
		)
		HeroSculptor.add_rivet_strip(
			canvas, "orbital_brass",
			Vector3(sx * 2.18, -0.68, 0.18), Vector3(sx * 2.18, 0.68, 0.18),
			Vector3.BACK, 4, 0.045, 0.035
		)
	var mesh := canvas.commit({"asset_kind": "takeover_bezel"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_takeover_plate_mesh() -> ArrayMesh:
	var key := "w3:takeover_plate"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_kindness_plate", Transform3D.IDENTITY,
		Vector3(3.86, 1.42, 0.14), 0.04, 0.14, 0.10, 1.0, 0.42
	)
	var mesh := canvas.commit({"asset_kind": "takeover_plate"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_cloud_sea_mesh(span: float = 1600.0) -> ArrayMesh:
	var key := "w3:cloud_sea:%.0f" % span
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	var n := 16
	var half := span * 0.5
	var thickness := 6.0
	var top_grid: Array = []
	var bot_grid: Array = []
	var col := _vc(0.05, 0.05, 0.0)
	for gz in n + 1:
		var row_t: Array[Vector3] = []
		var row_b: Array[Vector3] = []
		var vz := lerpf(-half, half, float(gz) / float(n))
		for gx in n + 1:
			var vx := lerpf(-half, half, float(gx) / float(n))
			row_t.append(Vector3(vx, 0.0, vz))
			row_b.append(Vector3(vx, -thickness, vz))
		top_grid.append(row_t)
		bot_grid.append(row_b)
	for gz in n:
		for gx in n:
			canvas.add_quad(
				"cloud_sea",
				top_grid[gz][gx], top_grid[gz][gx + 1], top_grid[gz + 1][gx + 1], top_grid[gz + 1][gx],
				Vector3.UP, col, col, col, col, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
			)
			canvas.add_quad(
				"cloud_sea",
				bot_grid[gz][gx + 1], bot_grid[gz][gx], bot_grid[gz + 1][gx], bot_grid[gz + 1][gx + 1],
				Vector3.DOWN, col, col, col, col, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN
			)
	for gx in n:
		canvas.add_quad("cloud_sea", top_grid[0][gx + 1], top_grid[0][gx], bot_grid[0][gx], bot_grid[0][gx + 1], Vector3.FORWARD, col, col, col, col)
		canvas.add_quad("cloud_sea", top_grid[n][gx], top_grid[n][gx + 1], bot_grid[n][gx + 1], bot_grid[n][gx], Vector3.BACK, col, col, col, col)
	for gz in n:
		canvas.add_quad("cloud_sea", top_grid[gz][0], top_grid[gz + 1][0], bot_grid[gz + 1][0], bot_grid[gz][0], Vector3.LEFT, col, col, col, col)
		canvas.add_quad("cloud_sea", top_grid[gz + 1][n], top_grid[gz][n], bot_grid[gz][n], bot_grid[gz + 1][n], Vector3.RIGHT, col, col, col, col)
	var mesh := canvas.commit({"asset_kind": "highdraft_cloud_sea"})
	_mesh_cache[key] = mesh
	return mesh


# A dry leaf the updraft has picked up: 6.5 cm long, pointed, a few millimetres thick.
static func get_thermal_mote_mesh() -> ArrayMesh:
	var key := "w3:thermal_mote"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var rim: Array[Vector3] = []
	for at: Vector2 in [Vector2(0, -0.033), Vector2(0.012, -0.022), Vector2(0.018, -0.006), Vector2(0.014, 0.014),
			Vector2(0, 0.033), Vector2(-0.015, 0.012), Vector2(-0.017, -0.009), Vector2(-0.01, -0.024)]:
		rim.append(Vector3(at.x, 0.0, at.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var crown := Vector3(0.0, 0.0015 * side, 0.0)
		for k in rim.size():
			var a := rim[k]
			var b := rim[(k + 1) % rim.size()]
			# Front faces wind clockwise, so the normal is (c - a) x (b - a).
			var face: Array[Vector3] = [crown, a, b]
			if (b - crown).cross(a - crown).y * side < 0.0:
				face = [crown, b, a]
			var normal := (face[2] - face[0]).cross(face[1] - face[0]).normalized()
			for vertex in face:
				st.set_normal(normal)
				st.add_vertex(vertex)
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func get_mind_hand_foot_mesh() -> ArrayMesh:
	var key := "w3:mind_hand_foot"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D.IDENTITY,
		12, 0.40, 0.34, 0.24, 0.04, 0.04, 0.18, 0.52, 0.0, 0.0, 0.84
	)
	_add_beveled_annulus(
		canvas, "orbital_copper", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)),
		12, 0.22, 0.32, 0.36, 0.10, 0.20, 0.36, 0.0, 0.88
	)
	var mesh := canvas.commit({"asset_kind": "mind_hand_foot"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_mind_hand_rod_mesh(top_r: float, bot_r: float, height: float) -> ArrayMesh:
	var key := "w3:mind_hand_rod:%.2f:%.2f:%.2f" % [top_r, bot_r, height]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_verdigris", Transform3D.IDENTITY,
		10, bot_r, top_r, height, 0.03, 0.03, 0.18, 0.42, 0.0, 0.0, 0.84
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D(Basis.IDENTITY, Vector3(0.0, -height * 0.36, 0.0)),
		10, bot_r * 1.18, bot_r * 1.12, height * 0.18, 0.02, 0.02, 0.20, 0.50, 0.0, 0.0, 0.86
	)
	var mesh := canvas.commit({"asset_kind": "mind_hand_rod"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_mind_hand_lens_mesh(radius: float = 0.22) -> ArrayMesh:
	var key := "w3:mind_hand_lens:%.2f" % radius
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	_add_faceted_orb(canvas, "lens_core", Transform3D.IDENTITY, radius, 12, 0.18, 0.08, 1.0)
	var mesh := canvas.commit({"asset_kind": "mind_hand_lens"})
	_mesh_cache[key] = mesh
	return mesh


static func get_kite_chassis_mesh() -> ArrayMesh:
	var key := "w3:kite_chassis"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_rib_hull", Transform3D.IDENTITY,
		Vector3(2.8, 0.18, 1.2), 0.04, 0.16, 0.34, 0.0, 0.86
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D(Basis.IDENTITY, Vector3(0.0, -0.34, 0.0)),
		10, 0.26, 0.34, 0.56, 0.04, 0.04, 0.18, 0.48, 0.0, 0.0, 0.86
	)
	for sx in [-1.0, 1.0]:
		HeroSculptor.add_chamfered_plate(
			canvas, "orbital_copper", Transform3D(Basis.IDENTITY, Vector3(sx * 1.32, 0.04, 0.0)),
			Vector3(0.24, 0.26, 1.04), 0.03, 0.22, 0.32, 0.0, 0.88
		)
	var mesh := canvas.commit({"asset_kind": "kite_chassis"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_kite_wake_mesh(length: float = 1.0) -> ArrayMesh:
	var key := "w3:kite_wake:%.2f" % length
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_plate(
		canvas, "wake_fin", Transform3D.IDENTITY,
		Vector3(0.46, 0.06, maxf(length, 0.2)), 0.02, 0.18, 0.08, 0.6, 0.40
	)
	HeroSculptor.add_chamfered_plate(
		canvas, "wake_fin", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.10, 0.0)),
		Vector3(0.08, 0.18, maxf(length, 0.2) * 0.92), 0.02, 0.18, 0.08, 0.6, 0.40
	)
	var mesh := canvas.commit({"asset_kind": "kite_wake"})
	_mesh_cache[key] = mesh
	return mesh


static func get_gap_net_aura_mesh(radius: float = 0.88) -> ArrayMesh:
	var key := "w3:gap_net_aura:%.2f" % radius
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	_add_closed_torus(canvas, "aura_coil", Transform3D.IDENTITY, radius, 0.065, 24, 8, 0.24, 0.12, 1.0)
	for i in 4:
		var ang := TAU * float(i) / 4.0
		var b := Basis(Vector3.UP, -ang)
		var pos := Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		HeroSculptor.add_chamfered_plate(
			canvas, "aura_coil", Transform3D(b, pos),
			Vector3(0.18, 0.18, 0.14), 0.03, 0.28, 0.18, 1.0, 0.72
		)
	var mesh := canvas.commit({"asset_kind": "gap_net_aura"})
	_mesh_cache[key] = mesh
	return mesh


static func get_gap_net_post_mesh(height: float = 3.2) -> ArrayMesh:
	var key := "w3:gap_net_post:%.2f" % height
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var h := maxf(height, 0.8)
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D.IDENTITY,
		10, 0.28, 0.22, h, 0.04, 0.04, 0.16, 0.48, 0.0, 0.0, 0.84
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_verdigris", Transform3D(Basis.IDENTITY, Vector3(0.0, -h * 0.44, 0.0)),
		10, 0.46, 0.36, 0.32, 0.04, 0.04, 0.18, 0.56, 0.0, 0.0, 0.86
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_copper", Transform3D(Basis.IDENTITY, Vector3(0.0, h * 0.42, 0.0)),
		10, 0.34, 0.30, 0.26, 0.04, 0.04, 0.22, 0.30, 0.0, 0.0, 0.90
	)
	var mesh := canvas.commit({"asset_kind": "gap_net_post"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_gap_net_panel_mesh(width: float, height: float) -> ArrayMesh:
	var key := "w3:gap_net_panel:%.2f:%.2f" % [width, height]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_plate(
		canvas, "orbital_ice_arc", Transform3D.IDENTITY,
		Vector3(maxf(width, 0.4), maxf(height, 0.4), 0.10), 0.02, 0.14, 0.16, 0.85, 0.50
	)
	var mesh := canvas.commit({"asset_kind": "gap_net_panel"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_gyro_jammer_chassis_mesh() -> ArrayMesh:
	var key := "w3:gyro_jammer_chassis"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_charcoal", Transform3D.IDENTITY,
		10, 0.24, 0.14, 2.5, 0.04, 0.04, 0.18, 0.52, 0.0, 0.0, 0.84
	)
	HeroSculptor.add_chamfered_prism(
		canvas, "orbital_verdigris", Transform3D(Basis.IDENTITY, Vector3(0.0, -1.10, 0.0)),
		10, 0.56, 0.42, 0.34, 0.05, 0.05, 0.18, 0.58, 0.0, 0.0, 0.86
	)
	var heights := [0.20, 0.72, 1.18]
	var radii := [0.84, 0.56, 0.34]
	for i in 3:
		_add_closed_torus(
			canvas, "orbital_hazard_glow",
			Transform3D(Basis.IDENTITY, Vector3(0.0, heights[i], 0.0)),
			radii[i], 0.065, 20, 6, 0.26, 0.18, 1.0
		)
	var mesh := canvas.commit({"asset_kind": "gyro_jammer_chassis"})
	apply_surface_materials_to_mesh(mesh)
	_mesh_cache[key] = mesh
	return mesh


static func get_deflector_vault_rim_mesh(radius: float = 1.60, tube: float = 0.09) -> ArrayMesh:
	var key := "w3:deflector_vault_rim:%.2f:%.3f" % [radius, tube]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var canvas := _new_canvas()
	_add_closed_torus(canvas, "vault_rim", Transform3D.IDENTITY, radius, tube, 24, 8, 0.26, 0.16, 1.0)
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var b := Basis(Vector3.UP, -ang)
		var pos := Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		HeroSculptor.add_chamfered_plate(
			canvas, "vault_rim", Transform3D(b, pos),
			Vector3(tube * 2.5, tube * 2.3, tube * 3.0), tube * 0.32, 0.26, 0.16, 1.0, 0.72
		)
	var mesh := canvas.commit({"asset_kind": "deflector_vault_rim"})
	_mesh_cache[key] = mesh
	return mesh


