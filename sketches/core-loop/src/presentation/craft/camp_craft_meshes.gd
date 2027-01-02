class_name CampCraftMeshes
extends RefCounted

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftLookdev := preload("res://src/presentation/craft/craft_lookdev.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func reset_for_tests() -> void:
	_mesh_cache.clear()
	_mat_cache.clear()


static func _vc(wear: float, grime: float, emissive := 0.0) -> Color:
	return Color(clampf(wear, 0.0, 1.0), clampf(grime, 0.0, 1.0), clampf(emissive, 0.0, 1.0), 1.0)


static func _add_lathe(st: SurfaceTool, profile: Array, segments: int, uv_scale: float, xf: Transform3D) -> void:
	var rings := profile.size()
	for r_idx in range(rings - 1):
		var p0: Array = profile[r_idx]
		var p1: Array = profile[r_idx + 1]
		var y0: float = float(p0[0])
		var rad0: float = float(p0[1])
		var col0: Color = p0[2]
		var y1: float = float(p1[0])
		var rad1: float = float(p1[1])
		var col1: Color = p1[2]
		for s in segments:
			var a0 := TAU * float(s) / float(segments)
			var a1 := TAU * float((s + 1) % segments) / float(segments)
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)
			var v00 := xf * Vector3(c0 * rad0, y0, s0 * rad0)
			var v10 := xf * Vector3(c1 * rad0, y0, s1 * rad0)
			var v11 := xf * Vector3(c1 * rad1, y1, s1 * rad1)
			var v01 := xf * Vector3(c0 * rad1, y1, s0 * rad1)
			var am := 0.5 * (a0 + a1)
			var radial := Vector3(cos(am), 0.0, sin(am))
			var dy := y1 - y0
			var dr := rad1 - rad0
			var out_n := Vector3(radial.x * dy, -dr, radial.z * dy)
			if out_n.length_squared() < 1e-8:
				out_n = Vector3.UP if y1 >= y0 else Vector3.DOWN
			out_n = (xf.basis * out_n).normalized()
			if rad0 < 1e-5 and rad1 >= 1e-5:
				PropMeshes.tri(st, v00, v01, v11, out_n, uv_scale, col0, col1, col1)
			elif rad1 < 1e-5 and rad0 >= 1e-5:
				PropMeshes.tri(st, v00, v01, v10, out_n, uv_scale, col0, col1, col0)
			elif rad0 >= 1e-5 and rad1 >= 1e-5:
				PropMeshes.quad(st, v00, v10, v11, v01, out_n, uv_scale, col0, col1)


static func _commit_surfaces(surfaces: Dictionary, order: Array[String]) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for slot in order:
		var st: SurfaceTool = surfaces[slot]
		st.generate_tangents()
		var idx := mesh.get_surface_count()
		st.commit(mesh)
		mesh.surface_set_name(idx, slot)
	return mesh


static func turntable_pedestal_mesh(top_r: float, bottom_r: float, height: float, segments := 48) -> ArrayMesh:
	var key := "turntable_%.2f_%.2f_%.2f_%d" % [top_r, bottom_r, height, segments]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := height * 0.5
	var bevel := minf(0.06, height * 0.25)
	var lip := half_h - bevel * 1.6
	var profile := [
		[-half_h, 0.0, _vc(0.06, 0.78)],
		[-half_h, bottom_r - bevel, _vc(0.10, 0.74)],
		[-half_h + bevel, bottom_r, _vc(0.62, 0.30)],
		[lip - bevel, top_r + bevel * 0.5, _vc(0.22, 0.46)],
		[lip, top_r + bevel, _vc(0.70, 0.18)],
		[half_h - bevel, top_r, _vc(0.58, 0.16)],
		[half_h, top_r - bevel, _vc(0.66, 0.12)],
		[half_h, 0.0, _vc(0.18, 0.20)],
	]
	_add_lathe(st, profile, segments, 0.6, Transform3D.IDENTITY)
	var mesh := _commit_surfaces({"turntable_pedestal": st}, ["turntable_pedestal"])
	_mesh_cache[key] = mesh
	return mesh


static func turntable_material() -> ShaderMaterial:
	return _sandstone_shader_mat(
		"customize_turntable",
		Palette.RUST.darkened(0.35),
		Palette.CHARCOAL.lerp(Palette.RUST, 0.3),
		1.4,
		0.08,
	)


static func _sandstone_shader_mat(key: String, base_col: Color, secondary_col: Color, tile_m: float, foot_h: float) -> ShaderMaterial:
	if _mat_cache.has(key):
		var cached := _mat_cache[key] as ShaderMaterial
		cached.set_shader_parameter("reduce_flashes", FlashGuard.on)
		return cached
	var preset := CraftLookdev.preset_material("scorched_concrete")
	var mat := preset.duplicate(false) as ShaderMaterial
	mat.resource_name = key
	mat.set_shader_parameter("base_albedo", Vector3(base_col.r, base_col.g, base_col.b))
	mat.set_shader_parameter("secondary_albedo", Vector3(secondary_col.r, secondary_col.g, secondary_col.b))
	mat.set_shader_parameter("macro_color_mix", 0.18)
	mat.set_shader_parameter("base_roughness", 0.92)
	mat.set_shader_parameter("base_metallic", 0.0)
	mat.set_shader_parameter("edge_wear_albedo", Vector3(Palette.LEDGER.r, Palette.LEDGER.g, Palette.LEDGER.b))
	mat.set_shader_parameter("edge_wear_strength", 0.65)
	mat.set_shader_parameter("edge_wear_metallic", 0.02)
	mat.set_shader_parameter("edge_wear_roughness", 0.82)
	mat.set_shader_parameter("grime_strength", 0.62)
	mat.set_shader_parameter("rust_mix", 0.25)
	mat.set_shader_parameter("foot_grime_height", foot_h)
	mat.set_shader_parameter("foot_grime_strength", 0.35)
	mat.set_shader_parameter("detail_tile_metres", tile_m)
	mat.set_shader_parameter("normal_relief", 0.42)
	mat.set_shader_parameter("emissive_energy", 0.0)
	mat.set_shader_parameter("reduce_flashes", FlashGuard.on)
	_mat_cache[key] = mat
	return mat
