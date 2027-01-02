@tool
class_name ParametricGreebler
extends RefCounted

## Visual-only procedural micro-greeble generator for ParametricArena.
## Scatters rivets, weld seams, ribbed armor plates, conduit pipes, louvered vents,
## sheared rebar stubs, and bolted corner trim strictly within each element's
## clearance envelope and height cap. Batches output into 3 low-overhead draw calls:
##   1. GreebleRivetsMultiMesh   (MultiMeshInstance3D)
##   2. GreebleHardwareMultiMesh (MultiMeshInstance3D)
##   3. GreebleStructuralMesh    (merged single-surface ArrayMesh via SurfaceTool)

const BATCH_ROOT_NAME := "ArenaGreebleBatches"
const RIVET_NODE_NAME := "GreebleRivetsMultiMesh"
const HARDWARE_NODE_NAME := "GreebleHardwareMultiMesh"
const STRUCTURAL_NODE_NAME := "GreebleStructuralMesh"
const GREEBLE_META := &"parametric_greeble"
const ENVELOPES_META := &"element_greeble_envelopes"
const DEFAULT_SHADER_PATH := "res://assets/shaders/scrapyard_layered_pbr.gdshader"

# Vertex color convention consumed by scrapyard_layered_pbr.gdshader:
#   r = edge wear boost, g = cavity AO, b = plate tint, a = bare metal override.
const COL_ARMOR_PLATE := Color(0.58, 0.22, 0.30, 0.0)
const COL_ARMOR_RIB := Color(0.84, 0.32, 0.65, 0.48)
const COL_WELD_SEAM := Color(0.62, 0.72, 0.42, 0.36)
const COL_CORNER_TRIM := Color(0.90, 0.28, 0.54, 0.78)
const COL_VENT_FRAME := Color(0.80, 0.38, 0.48, 0.35)
const COL_VENT_RECESS := Color(0.05, 0.96, 0.20, 0.0)
const COL_VENT_SLAT := Color(0.84, 0.50, 0.56, 0.62)
const COL_CONDUIT := Color(0.72, 0.28, 0.76, 0.88)
const COL_REBAR := Color(0.56, 0.46, 0.28, 0.95)
const COL_RIVET := Color(0.76, 0.22, 0.54, 0.68)
const COL_HARDWARE := Color(0.84, 0.32, 0.66, 0.86)


class BatchState:
	var arena_inv: Transform3D = Transform3D.IDENTITY
	var st: SurfaceTool = SurfaceTool.new()
	var rivet_xfs: Array[Transform3D] = []
	var rivet_cols: Array[Color] = []
	var hardware_xfs: Array[Transform3D] = []
	var hardware_cols: Array[Color] = []
	var struct_tris: Array[int] = [0]
	var envelopes: Dictionary = {}


static func clear_arena_greebles(arena: Node3D) -> void:
	var existing: Node = arena.get_node_or_null(NodePath(BATCH_ROOT_NAME))
	if existing != null:
		arena.remove_child(existing)
		existing.free()


static func rebuild_arena_greebles(
	arena: Node3D,
	elements: Array[ParametricElement],
	arena_seed: int,
	floor_y: float,
	max_interior_height: float
) -> Dictionary:
	clear_arena_greebles(arena)

	var batch_root: Node3D = Node3D.new()
	batch_root.name = BATCH_ROOT_NAME
	batch_root.set_meta(GREEBLE_META, true)
	arena.add_child(batch_root)

	var state: BatchState = BatchState.new()
	state.arena_inv = arena.global_transform.affine_inverse()
	state.st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for elem_idx: int in range(elements.size()):
		_greeble_single_element(state, elements[elem_idx], elem_idx, arena_seed, max_interior_height)

	batch_root.set_meta(ENVELOPES_META, state.envelopes)
	var draw_calls: int = _mount_greeble_batches(batch_root, state, floor_y)
	var rivet_count: int = state.rivet_xfs.size()
	var hardware_count: int = state.hardware_xfs.size()
	var tris: int = state.struct_tris[0]

	return {
		"draw_calls": draw_calls,
		"instance_count": rivet_count + hardware_count,
		"rivet_count": rivet_count,
		"hardware_count": hardware_count,
		"structural_triangles": tris,
	}


static func _greeble_single_element(
	state: BatchState,
	elem: ParametricElement,
	elem_idx: int,
	arena_seed: int,
	max_interior_height: float
) -> void:
	if not elem.enable_greebles or elem.greeble_density <= 0.01:
		return
	var ext: float = elem.clamped_extrusion()
	if ext <= 0.004:
		return

	var elem_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	elem_rng.seed = int(arena_seed) ^ ((elem_idx + 1) * 73856093) ^ String(elem.name).hash()
	var base_world_y: float = elem.world_visual_aabb().position.y
	var y_cap_world: float = (
		base_world_y + max_interior_height - 0.01
		if elem.role == ParametricElement.Role.INTERIOR_COVER
		else INF
	)
	var xz_scale: float = maxf(absf(elem.scale.x), absf(elem.scale.z))
	var env_state: Dictionary = {
		"max_protrusion": 0.0,
		"max_world_y": -INF,
		"allowed_extrusion": ext * xz_scale,
		"xz_scale": xz_scale,
	}
	var elem_to_arena: Transform3D = state.arena_inv * elem.global_transform

	_emit_element_socket_greebles(
		elem, state.st, state.struct_tris, state.rivet_xfs, state.rivet_cols, env_state, elem_to_arena, ext, y_cap_world
	)
	var primary_done: bool = false
	var gsocks: Array[Dictionary] = elem.greeble_sockets()
	var surfaces: Array[Dictionary] = elem.macro_surfaces()
	for surf_idx: int in range(surfaces.size()):
		var surf: Dictionary = surfaces[surf_idx]
		var kind: String = String(surf.get("kind", ""))
		if kind == "box":
			var box_sz: Vector3 = surf["size"]
			var box_xf: Transform3D = surf["local_transform"]
			_greeble_box_surface(
				state.st, state.struct_tris, state.rivet_xfs, state.rivet_cols, state.hardware_xfs, state.hardware_cols, env_state,
				elem, elem_rng, elem.global_transform, elem_to_arena,
				box_xf, box_sz, ext, y_cap_world,
				not primary_done, surf_idx == 0, gsocks
			)
			if box_sz.y >= 1.0 and maxf(box_sz.x, box_sz.z) >= 1.2:
				primary_done = true
		elif kind == "cylinder":
			var cyl_xf: Transform3D = surf["local_transform"]
			_greeble_cylinder_surface(
				state.st, state.struct_tris, state.rivet_xfs, state.rivet_cols, state.hardware_xfs, state.hardware_cols, env_state,
				elem, elem_rng, elem.global_transform, elem_to_arena,
				cyl_xf,
				float(surf.get("top_radius", 0.5)), float(surf.get("bottom_radius", 0.5)),
				float(surf.get("height", 1.0)), ext, y_cap_world
			)
	state.envelopes[String(elem.name)] = env_state


static func _emit_element_socket_greebles(
	elem: ParametricElement,
	st: SurfaceTool,
	struct_tris: Array[int],
	rivet_xfs: Array[Transform3D],
	rivet_cols: Array[Color],
	env_state: Dictionary,
	elem_to_arena: Transform3D,
	ext: float,
	y_cap_world: float
) -> void:
	for gsock: Dictionary in elem.greeble_sockets():
		var sock_xf: Transform3D = gsock["local_transform"]
		var raw_n: Vector3 = gsock["local_normal"]
		var sock_n: Vector3 = raw_n.normalized()
		var sock_frame: Transform3D = _basis_from_normal(sock_n, Vector3.UP, sock_xf.origin + sock_n * 0.004)
		_add_louver_vent(
			st, struct_tris, env_state, elem.global_transform, elem_to_arena,
			sock_frame, 0.78, 0.60, minf(ext - 0.004, 0.088), ext - 0.004, y_cap_world
		)
		_add_rivet_pair_frame(
			rivet_xfs, rivet_cols, env_state, elem.global_transform, elem_to_arena,
			sock_frame, 0.90, 0.70, minf(ext * 0.65, 0.045), ext - 0.004, y_cap_world
		)


static func _mount_greeble_batches(batch_root: Node3D, state: BatchState, floor_y: float) -> int:
	var mat: ShaderMaterial = _make_greeble_material(floor_y)
	var draw_calls: int = 0

	if not state.rivet_xfs.is_empty():
		batch_root.add_child(_build_multimesh_node(
			RIVET_NODE_NAME, _get_rivet_mesh(), mat, state.rivet_xfs, state.rivet_cols,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 110.0
		))
		draw_calls += 1
	if not state.hardware_xfs.is_empty():
		batch_root.add_child(_build_multimesh_node(
			HARDWARE_NODE_NAME, _get_hardware_mesh(), mat, state.hardware_xfs, state.hardware_cols,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 150.0
		))
		draw_calls += 1
	if state.struct_tris[0] > 0:
		state.st.generate_tangents()
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = STRUCTURAL_NODE_NAME
		mi.mesh = state.st.commit()
		mi.material_override = mat
		mi.visibility_range_end = 180.0
		mi.visibility_range_end_margin = 16.0
		mi.set_meta(GREEBLE_META, true)
		batch_root.add_child(mi)
		draw_calls += 1
	return draw_calls


static func _make_greeble_material(floor_y: float) -> ShaderMaterial:
	var sh: Shader = load(DEFAULT_SHADER_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("u_paint_albedo", Color(0.24, 0.35, 0.34, 1.0))
	mat.set_shader_parameter("u_paint_secondary", Color(0.30, 0.35, 0.39, 1.0))
	mat.set_shader_parameter("u_steel_albedo", Color(0.48, 0.50, 0.49, 1.0))
	mat.set_shader_parameter("u_rust_albedo", Color(0.33, 0.19, 0.13, 1.0))
	mat.set_shader_parameter("u_dust_albedo", Color(0.44, 0.40, 0.35, 1.0))
	mat.set_shader_parameter("u_grime_albedo", Color(0.18, 0.19, 0.18, 1.0))
	mat.set_shader_parameter("u_ground_y", floor_y)
	mat.set_shader_parameter("u_edge_wear_amount", 0.72)
	mat.set_shader_parameter("u_rust_amount", 0.56)
	mat.set_shader_parameter("u_dust_amount", 0.58)
	mat.set_shader_parameter("u_panel_seam_strength", 0.04)
	return mat


static func _build_multimesh_node(
	node_name: String,
	unit_mesh: ArrayMesh,
	mat: ShaderMaterial,
	transforms: Array[Transform3D],
	colors: Array[Color],
	shadow_mode: GeometryInstance3D.ShadowCastingSetting,
	vis_end: float
) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = unit_mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = shadow_mode
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 14.0
	mmi.set_meta(GREEBLE_META, true)
	return mmi


static func _get_rivet_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dummy_tris: Array[int] = [0]
	_emit_hex_prism(st, dummy_tris, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 0.030, 0.022, 6, Color(1.0, 1.0, 1.0, 1.0))
	st.generate_tangents()
	return st.commit()


static func _get_hardware_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dummy_tris: Array[int] = [0]
	_emit_box_raw(st, dummy_tris, Transform3D.IDENTITY, Vector3(0.11, 0.055, 0.055), Color(1.0, 1.0, 1.0, 1.0))
	st.generate_tangents()
	return st.commit()


static func _greeble_box_surface(
	st: SurfaceTool,
	struct_tris: Array[int],
	rivet_xfs: Array[Transform3D],
	rivet_cols: Array[Color],
	hardware_xfs: Array[Transform3D],
	hardware_cols: Array[Color],
	env_state: Dictionary,
	elem: ParametricElement,
	rng: RandomNumberGenerator,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	box_xf: Transform3D,
	box_sz: Vector3,
	ext: float,
	y_cap_world: float,
	allow_hero_detail: bool,
	include_base_rebar: bool,
	gsocks: Array[Dictionary]
) -> void:
	const FACE_BIAS := 0.004
	var hx: float = box_sz.x * 0.5
	var hz: float = box_sz.z * 0.5
	var face_ext: float = maxf(ext - FACE_BIAS, 0.01)
	var faces: Array[Dictionary] = [
		{"n": Vector3.BACK, "w": box_sz.x, "h": box_sz.y, "d": hz},
		{"n": Vector3.FORWARD, "w": box_sz.x, "h": box_sz.y, "d": hz},
		{"n": Vector3.RIGHT, "w": box_sz.z, "h": box_sz.y, "d": hx},
		{"n": Vector3.LEFT, "w": box_sz.z, "h": box_sz.y, "d": hx},
	]
	for fi: int in range(faces.size()):
		var fdata: Dictionary = faces[fi]
		var fw: float = float(fdata["w"])
		var fh: float = float(fdata["h"])
		if fw < 0.7 or fh < 0.35:
			continue
		var ln: Vector3 = fdata["n"]
		var face_local: Transform3D = box_xf * _basis_from_normal(ln, Vector3.UP, ln * (float(fdata["d"]) + FACE_BIAS))
		var eff_h: float = fh * maxf(absf(elem.scale.y), 0.1)
		_emit_box_rivet_strips(rivet_xfs, rivet_cols, env_state, elem_world, elem_to_arena, face_local, fw, fh, eff_h, elem.greeble_density, face_ext, FACE_BIAS, ext, y_cap_world)
		if not _face_has_greeble_socket((box_xf.basis * ln).normalized(), face_local, fw, fh, gsocks):
			_emit_box_hero_attachment(st, struct_tris, hardware_xfs, hardware_cols, env_state, elem, rng, elem_world, elem_to_arena, face_local, fi, fw, fh, eff_h, face_ext, FACE_BIAS, ext, y_cap_world, allow_hero_detail)
		if include_base_rebar and fi % 2 == 0:
			_emit_box_rebar_stubs(st, struct_tris, env_state, elem_world, elem_to_arena, face_local, fw, fh, eff_h, face_ext, FACE_BIAS, ext, y_cap_world)
	_emit_box_edge_trim(st, struct_tris, env_state, elem_world, elem_to_arena, box_xf, box_sz, face_ext, FACE_BIAS, ext, y_cap_world)


static func _face_has_greeble_socket(
	face_n: Vector3,
	face_local: Transform3D,
	fw: float,
	fh: float,
	gsocks: Array[Dictionary]
) -> bool:
	var inv_face: Transform3D = face_local.affine_inverse()
	for gsock: Dictionary in gsocks:
		var raw_n: Vector3 = gsock["local_normal"]
		if face_n.dot(raw_n.normalized()) <= 0.82:
			continue
		var sock_xf: Transform3D = gsock["local_transform"]
		var rel_p: Vector3 = inv_face * sock_xf.origin
		if absf(rel_p.x) <= fw * 0.5 + 0.25 and absf(rel_p.y) <= fh * 0.5 + 0.25 and absf(rel_p.z) <= 0.35:
			return true
	return false


static func _emit_box_rivet_strips(
	rivet_xfs: Array[Transform3D],
	rivet_cols: Array[Color],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	fw: float,
	fh: float,
	eff_h: float,
	density: float,
	face_ext: float,
	face_bias: float,
	ext: float,
	y_cap_world: float
) -> void:
	if fw < 0.9 or eff_h < 0.45:
		return
	var r_count_x: int = clampi(int(round(fw / 0.58 * density)), 3, 7)
	var y_top: float = fh * 0.5 - minf(0.11, fh * 0.18)
	var y_bot: float = -fh * 0.5 + minf(0.13, fh * 0.18)
	var r_depth: float = minf(face_ext * 0.45, 0.022)
	for ri: int in range(r_count_x):
		var t: float = float(ri) / float(max(r_count_x - 1, 1))
		var rx: float = lerpf(-fw * 0.5 + 0.12, fw * 0.5 - 0.12, t)
		for ry: float in [y_top, y_bot]:
			_push_multimesh_on_face(
				rivet_xfs, rivet_cols, env_state, elem_world, elem_to_arena,
				face_local, Vector3(rx, ry, r_depth * 0.5), Vector3.ONE,
				r_depth + face_bias, ext, y_cap_world, COL_RIVET
			)


static func _emit_box_weld_seam(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	rng: RandomNumberGenerator,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	fw: float,
	fh: float,
	eff_h: float,
	face_ext: float,
	face_bias: float,
	ext: float,
	y_cap_world: float
) -> void:
	if fw < 1.1 or eff_h < 0.8:
		return
	var seam_y: float = (rng.randf() - 0.5) * fh * 0.16
	var seam_d: float = minf(face_ext * 0.35, 0.028)
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(0.0, seam_y, seam_d * 0.5),
		Vector3(fw * 0.86, 0.042, seam_d), seam_d + face_bias, ext, y_cap_world, COL_WELD_SEAM
	)


static func _emit_box_hero_attachment(
	st: SurfaceTool,
	struct_tris: Array[int],
	hardware_xfs: Array[Transform3D],
	hardware_cols: Array[Color],
	env_state: Dictionary,
	elem: ParametricElement,
	rng: RandomNumberGenerator,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	fi: int,
	fw: float,
	fh: float,
	eff_h: float,
	face_ext: float,
	face_bias: float,
	ext: float,
	y_cap_world: float,
	allow_hero_detail: bool
) -> void:
	if eff_h >= 0.75:
		match elem.greeble_style:
			ParametricElement.GreebleStyle.ARMOR_BULKHEAD:
				if fi % 2 == 0 and fw >= 1.2:
					_add_ribbed_armor_plate(st, struct_tris, env_state, elem_world, elem_to_arena, face_local, minf(fw * 0.72, 2.2), minf(fh * 0.62, 1.45), minf(face_ext * 0.82, 0.080), face_ext, y_cap_world)
					return
				if allow_hero_detail and fi == 1 and fw >= 1.0:
					_add_louver_vent(st, struct_tris, env_state, elem_world, elem_to_arena, face_local, minf(fw * 0.44, 0.92), minf(fh * 0.42, 0.64), minf(face_ext * 0.86, 0.082), face_ext, y_cap_world)
					return
			ParametricElement.GreebleStyle.CONDUIT_MACHINERY:
				if fi % 2 == 0 and fw >= 1.0:
					_add_conduit_run(st, struct_tris, hardware_xfs, hardware_cols, env_state, elem_world, elem_to_arena, face_local, fw, fh, minf(face_ext * 0.85, 0.082), face_ext, y_cap_world)
					return
				if fw >= 0.95:
					_add_louver_vent(st, struct_tris, env_state, elem_world, elem_to_arena, face_local, minf(fw * 0.50, 0.88), minf(fh * 0.44, 0.62), minf(face_ext * 0.84, 0.080), face_ext, y_cap_world)
					return
			_:
				if fw >= 0.95:
					_add_vertical_ribs(st, struct_tris, env_state, elem_world, elem_to_arena, face_local, fw * 0.76, fh * 0.74, minf(face_ext * 0.84, 0.082), face_ext, y_cap_world)
					return
	_emit_box_weld_seam(st, struct_tris, env_state, rng, elem_world, elem_to_arena, face_local, fw, fh, eff_h, face_ext, face_bias, ext, y_cap_world)


static func _emit_box_rebar_stubs(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	fw: float,
	fh: float,
	eff_h: float,
	face_ext: float,
	face_bias: float,
	ext: float,
	y_cap_world: float
) -> void:
	if fw < 1.1 or eff_h < 0.55:
		return
	var stub_d: float = minf(face_ext * 0.78, 0.070)
	var stub_y: float = -fh * 0.5 + minf(0.16, fh * 0.14)
	for side: float in [-1.0, 1.0]:
		var sx: float = side * minf(fw * 0.34, fw * 0.5 - 0.16)
		var rebar_local: Transform3D = face_local * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx, stub_y, stub_d * 0.5))
		_emit_face_hex(st, struct_tris, env_state, elem_world, elem_to_arena, rebar_local, 0.015, stub_d, 6, stub_d + face_bias, ext, y_cap_world, COL_REBAR)


static func _emit_box_edge_trim(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	box_xf: Transform3D,
	box_sz: Vector3,
	face_ext: float,
	face_bias: float,
	ext: float,
	y_cap_world: float
) -> void:
	if box_sz.y < 0.6 or minf(box_sz.x, box_sz.z) < 0.55:
		return
	var hx: float = box_sz.x * 0.5
	var hy: float = box_sz.y * 0.5
	var hz: float = box_sz.z * 0.5
	var trim_d: float = minf(face_ext * 0.42, 0.038)
	var trim_w: float = 0.068
	var vert_h: float = maxf(box_sz.y - trim_d * 1.4, 0.2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner_pos: Vector3 = Vector3(sx * (hx + face_bias + trim_d * 0.5), -trim_d * 0.5, sz * (hz - trim_w * 0.4))
			var trim_xf: Transform3D = box_xf * _basis_from_normal(Vector3(sx, 0.0, 0.0), Vector3.UP, corner_pos)
			_emit_face_box(st, struct_tris, env_state, elem_world, elem_to_arena, trim_xf, Vector3.ZERO, Vector3(trim_w, vert_h, trim_d), trim_d + face_bias, ext, y_cap_world, COL_CORNER_TRIM)
	var top_y_off: float = hy + face_bias * 0.5
	for side_s: float in [-1.0, 1.0]:
		var bar_xf_z: Transform3D = box_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, top_y_off, side_s * (hz - trim_w * 0.35)))
		_emit_face_box(st, struct_tris, env_state, elem_world, elem_to_arena, bar_xf_z, Vector3.ZERO, Vector3(box_sz.x + trim_d * 0.8, trim_d, trim_w), trim_d + face_bias, ext, y_cap_world, COL_CORNER_TRIM)
		var bar_xf_x: Transform3D = box_xf * Transform3D(Basis.IDENTITY, Vector3(side_s * (hx - trim_w * 0.35), top_y_off, 0.0))
		_emit_face_box(st, struct_tris, env_state, elem_world, elem_to_arena, bar_xf_x, Vector3.ZERO, Vector3(trim_w, trim_d, maxf(box_sz.z - trim_w * 1.85, 0.16)), trim_d + face_bias, ext, y_cap_world, COL_CORNER_TRIM)


static func _greeble_cylinder_surface(
	st: SurfaceTool,
	struct_tris: Array[int],
	rivet_xfs: Array[Transform3D],
	rivet_cols: Array[Color],
	hardware_xfs: Array[Transform3D],
	hardware_cols: Array[Color],
	env_state: Dictionary,
	elem: ParametricElement,
	_rng: RandomNumberGenerator,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	cyl_xf: Transform3D,
	top_r: float,
	bot_r: float,
	cyl_h: float,
	ext: float,
	y_cap_world: float
) -> void:
	var r_mid: float = (top_r + bot_r) * 0.5
	if r_mid < 0.25 or cyl_h < 0.4:
		return
	var ring_count: int = clampi(int(round(TAU * r_mid / 0.65 * elem.greeble_density)), 6, 14)
	var clamp_d: float = minf(ext * 0.55, 0.05)
	var band_y_list: Array[float] = [-cyl_h * 0.32, cyl_h * 0.32]
	if cyl_h >= 2.2:
		band_y_list.append(0.0)

	for by: float in band_y_list:
		var t_h: float = (by / maxf(cyl_h, 0.001)) + 0.5
		var rad: float = lerpf(bot_r, top_r, clampf(t_h, 0.0, 1.0))
		for i: int in range(ring_count):
			var ang: float = TAU * float(i) / float(ring_count)
			var normal_local: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
			var pos_local: Vector3 = Vector3(normal_local.x * rad, by, normal_local.z * rad)
			var pt_frame: Transform3D = cyl_xf * _basis_from_normal(normal_local, Vector3.UP, pos_local)
			if i % 2 == 0:
				_push_multimesh_on_face(
					hardware_xfs, hardware_cols, env_state, elem_world, elem_to_arena,
					pt_frame, Vector3(0.0, 0.0, clamp_d * 0.45), Vector3(0.95, 0.9, clamp_d / 0.055),
					clamp_d, ext, y_cap_world, COL_HARDWARE
				)
			else:
				_push_multimesh_on_face(
					rivet_xfs, rivet_cols, env_state, elem_world, elem_to_arena,
					pt_frame, Vector3(0.0, 0.0, minf(ext * 0.42, 0.022) * 0.5), Vector3.ONE,
					minf(ext * 0.42, 0.022), ext, y_cap_world, COL_RIVET
				)

	if cyl_h >= 1.2:
		_emit_cylinder_conduit_spine(st, struct_tris, hardware_xfs, hardware_cols, env_state, elem_world, elem_to_arena, cyl_xf, top_r, bot_r, cyl_h, ext, y_cap_world)


static func _emit_cylinder_conduit_spine(
	st: SurfaceTool,
	struct_tris: Array[int],
	hardware_xfs: Array[Transform3D],
	hardware_cols: Array[Color],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	cyl_xf: Transform3D,
	top_r: float,
	bot_r: float,
	cyl_h: float,
	ext: float,
	y_cap_world: float
) -> void:
	var span_h: float = cyl_h * 0.78
	var r_mid: float = (top_r + bot_r) * 0.5
	var dr: float = top_r - bot_r
	var tilt_ang: float = atan2(dr, cyl_h)
	var sloped_len: float = sqrt(span_h * span_h + (dr * 0.78) * (dr * 0.78))
	var pipe_d: float = minf(ext * 0.78, 0.07)
	var pipe_r: float = minf(pipe_d * 0.45, 0.032)
	var slope_basis: Basis = Basis(Vector3.RIGHT, tilt_ang)
	var spine_frame: Transform3D = cyl_xf * Transform3D(slope_basis, Vector3(0.0, 0.0, r_mid))
	_emit_face_hex(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		spine_frame * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, pipe_r * 0.90)),
		pipe_r, sloped_len, 6, pipe_r * 1.9, ext, y_cap_world, COL_CONDUIT
	)
	var clamp_d: float = minf(ext * 0.72, 0.064)
	for y_frac: float in [-0.28, 0.28]:
		var rad_c: float = lerpf(bot_r, top_r, y_frac + 0.5)
		var clamp_frame: Transform3D = cyl_xf * Transform3D(slope_basis, Vector3(0.0, cyl_h * y_frac, rad_c))
		_push_multimesh_on_face(
			hardware_xfs, hardware_cols, env_state, elem_world, elem_to_arena,
			clamp_frame, Vector3(0.0, 0.0, clamp_d * 0.42),
			Vector3(1.15, 1.0, clamp_d / 0.055),
			clamp_d, ext, y_cap_world, COL_HARDWARE
		)


static func _add_ribbed_armor_plate(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	pw: float,
	ph: float,
	depth: float,
	ext: float,
	y_cap_world: float
) -> void:
	var base_d: float = depth * 0.36
	var rib_d: float = depth * 0.64
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(0.0, 0.0, base_d * 0.5),
		Vector3(pw, ph, base_d), base_d, ext, y_cap_world, COL_ARMOR_PLATE
	)
	var rib_count: int = clampi(int(round(ph / 0.28)), 3, 5)
	for ri: int in range(rib_count):
		var t: float = float(ri) / float(max(rib_count - 1, 1))
		var ry: float = lerpf(-ph * 0.38, ph * 0.38, t)
		_emit_face_box(
			st, struct_tris, env_state, elem_world, elem_to_arena,
			face_local, Vector3(0.0, ry, base_d + rib_d * 0.5),
			Vector3(pw * 0.92, 0.052, rib_d), base_d + rib_d, ext, y_cap_world, COL_ARMOR_RIB
		)


static func _add_vertical_ribs(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	span_w: float,
	rib_h: float,
	depth: float,
	ext: float,
	y_cap_world: float
) -> void:
	var rib_count: int = clampi(int(round(span_w / 0.55)), 3, 5)
	for ri: int in range(rib_count):
		var t: float = float(ri) / float(max(rib_count - 1, 1))
		var rx: float = lerpf(-span_w * 0.5, span_w * 0.5, t)
		_emit_face_box(
			st, struct_tris, env_state, elem_world, elem_to_arena,
			face_local, Vector3(rx, 0.0, depth * 0.5),
			Vector3(0.078, rib_h, depth), depth, ext, y_cap_world, COL_ARMOR_RIB
		)


static func _add_louver_vent(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	vw: float,
	vh: float,
	depth: float,
	ext: float,
	y_cap_world: float
) -> void:
	var back_d: float = depth * 0.25
	var rim_t: float = 0.055
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(0.0, 0.0, back_d * 0.5),
		Vector3(vw - rim_t, vh - rim_t, back_d), back_d, ext, y_cap_world, COL_VENT_RECESS
	)
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(0.0, vh * 0.5 - rim_t * 0.5, depth * 0.5),
		Vector3(vw, rim_t, depth), depth, ext, y_cap_world, COL_VENT_FRAME
	)
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(0.0, -vh * 0.5 + rim_t * 0.5, depth * 0.5),
		Vector3(vw, rim_t, depth), depth, ext, y_cap_world, COL_VENT_FRAME
	)
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(-vw * 0.5 + rim_t * 0.5, 0.0, depth * 0.5),
		Vector3(rim_t, vh, depth), depth, ext, y_cap_world, COL_VENT_FRAME
	)
	_emit_face_box(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local, Vector3(vw * 0.5 - rim_t * 0.5, 0.0, depth * 0.5),
		Vector3(rim_t, vh, depth), depth, ext, y_cap_world, COL_VENT_FRAME
	)
	var slat_count: int = 4
	var slat_d: float = depth * 0.62
	for si: int in range(slat_count):
		var t: float = (float(si) + 0.5) / float(slat_count)
		var sy: float = lerpf(-vh * 0.36, vh * 0.36, t)
		var slat_xf: Transform3D = face_local * Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0.0, sy, back_d + slat_d * 0.42))
		_emit_face_box(
			st, struct_tris, env_state, elem_world, elem_to_arena,
			slat_xf, Vector3.ZERO, Vector3(vw - rim_t * 2.0, 0.032, slat_d * 0.72),
			back_d + slat_d, ext, y_cap_world, COL_VENT_SLAT
		)


static func _add_conduit_run(
	st: SurfaceTool,
	struct_tris: Array[int],
	hardware_xfs: Array[Transform3D],
	hardware_cols: Array[Color],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	fw: float,
	fh: float,
	depth: float,
	ext: float,
	y_cap_world: float
) -> void:
	var pipe_r: float = minf(depth * 0.36, 0.030)
	var z_off: float = minf(pipe_r + 0.012, depth - pipe_r)
	var pipe_len: float = fh * 0.80
	for px_sign: float in [-1.0, 1.0]:
		var px: float = px_sign * minf(fw * 0.28, 0.42)
		var pipe_xf: Transform3D = face_local * Transform3D(Basis.IDENTITY, Vector3(px, 0.0, z_off))
		_emit_face_hex(
			st, struct_tris, env_state, elem_world, elem_to_arena,
			pipe_xf, pipe_r, pipe_len, 6, z_off + pipe_r, ext, y_cap_world, COL_CONDUIT
		)
		for cy_sign: float in [-0.30, 0.30]:
			_push_multimesh_on_face(
				hardware_xfs, hardware_cols, env_state, elem_world, elem_to_arena,
				face_local, Vector3(px, pipe_len * cy_sign, z_off * 0.55),
				Vector3(1.15, 1.0, minf(depth, 0.065) / 0.055),
				depth, ext, y_cap_world, COL_HARDWARE
			)
	# Cross manifold bar connecting the two vertical conduits.
	_emit_face_hex(
		st, struct_tris, env_state, elem_world, elem_to_arena,
		face_local * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, fh * 0.22, z_off)),
		pipe_r * 0.85, minf(fw * 0.56, 0.84), 6, z_off + pipe_r, ext, y_cap_world, COL_CONDUIT
	)


static func _add_rivet_pair_frame(
	rivet_xfs: Array[Transform3D],
	rivet_cols: Array[Color],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	span_w: float,
	span_h: float,
	depth: float,
	ext: float,
	y_cap_world: float
) -> void:
	for sx: float in [-0.5, 0.5]:
		for sy: float in [-0.5, 0.5]:
			_push_multimesh_on_face(
				rivet_xfs, rivet_cols, env_state, elem_world, elem_to_arena,
				face_local, Vector3(sx * span_w, sy * span_h, depth * 0.5),
				Vector3.ONE, depth, ext, y_cap_world, COL_RIVET
			)


static func _basis_from_normal(normal_vec: Vector3, up_hint: Vector3, origin_pt: Vector3) -> Transform3D:
	var z_axis: Vector3 = normal_vec.normalized()
	var ref_up: Vector3 = up_hint if absf(z_axis.dot(up_hint)) < 0.94 else Vector3.FORWARD
	var x_axis: Vector3 = ref_up.cross(z_axis).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	return Transform3D(Basis(x_axis, y_axis, z_axis), origin_pt)


static func _record_envelope(env_state: Dictionary, protrusion: float, world_y: float) -> void:
	var scaled_p: float = protrusion * float(env_state.get("xz_scale", 1.0))
	var cur_p: float = float(env_state["max_protrusion"])
	if scaled_p > cur_p:
		env_state["max_protrusion"] = scaled_p
	var cur_y: float = float(env_state["max_world_y"])
	if world_y > cur_y:
		env_state["max_world_y"] = world_y


static func _push_multimesh_on_face(
	xfs: Array[Transform3D],
	cols: Array[Color],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	offset: Vector3,
	inst_scale: Vector3,
	protrusion: float,
	max_ext: float,
	y_cap_world: float,
	col: Color
) -> void:
	if protrusion > max_ext + 0.0005:
		return
	var local_pt: Transform3D = face_local * Transform3D(Basis.from_scale(inst_scale), offset)
	var world_pt: Vector3 = elem_world * local_pt.origin
	if world_pt.y + 0.03 > y_cap_world:
		return
	var arena_xf: Transform3D = elem_to_arena * local_pt
	xfs.append(arena_xf)
	cols.append(col)
	_record_envelope(env_state, protrusion, world_pt.y + 0.02)


static func _emit_face_box(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	face_local: Transform3D,
	center_offset: Vector3,
	box_size: Vector3,
	protrusion: float,
	max_ext: float,
	y_cap_world: float,
	col: Color
) -> void:
	if protrusion > max_ext + 0.0005:
		return
	var local_xf: Transform3D = face_local * Transform3D(Basis.IDENTITY, center_offset)
	var arena_xf: Transform3D = elem_to_arena * local_xf
	var top_y: float = _max_box_world_y(elem_world * local_xf, box_size)
	if top_y > y_cap_world:
		return
	_emit_box_raw(st, struct_tris, arena_xf, box_size, col)
	_record_envelope(env_state, protrusion, top_y)


static func _emit_face_hex(
	st: SurfaceTool,
	struct_tris: Array[int],
	env_state: Dictionary,
	elem_world: Transform3D,
	elem_to_arena: Transform3D,
	local_xf: Transform3D,
	radius: float,
	length: float,
	segs: int,
	protrusion: float,
	max_ext: float,
	y_cap_world: float,
	col: Color
) -> void:
	if protrusion > max_ext + 0.0005:
		return
	var box_est: Vector3 = Vector3(radius * 2.0, length, radius * 2.0)
	var top_y: float = _max_box_world_y(elem_world * local_xf, box_est)
	if top_y > y_cap_world:
		return
	var arena_xf: Transform3D = elem_to_arena * local_xf
	_emit_hex_prism(st, struct_tris, arena_xf, radius, length, segs, col)
	_record_envelope(env_state, protrusion, top_y)


static func _max_box_world_y(world_xf: Transform3D, sz: Vector3) -> float:
	var half: Vector3 = sz * 0.5
	var max_y: float = -INF
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz_s: float in [-1.0, 1.0]:
				var py: float = (world_xf * Vector3(sx * half.x, sy * half.y, sz_s * half.z)).y
				if py > max_y:
					max_y = py
	return max_y


static func _emit_box_raw(st: SurfaceTool, tris: Array[int], xf: Transform3D, sz: Vector3, col: Color) -> void:
	var h: Vector3 = sz * 0.5
	var corners: Array[Vector3] = [
		Vector3(-h.x, -h.y, h.z),
		Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z),
		Vector3(-h.x, h.y, h.z),
		Vector3(-h.x, -h.y, -h.z),
		Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z),
		Vector3(-h.x, h.y, -h.z),
	]
	var quads: Array[Array] = [
		[0, 1, 2, 3, Vector3.BACK],
		[5, 4, 7, 6, Vector3.FORWARD],
		[1, 5, 6, 2, Vector3.RIGHT],
		[4, 0, 3, 7, Vector3.LEFT],
		[3, 2, 6, 7, Vector3.UP],
		[4, 5, 1, 0, Vector3.DOWN],
	]
	for q: Array in quads:
		var a: Vector3 = xf * corners[int(q[0])]
		var b: Vector3 = xf * corners[int(q[1])]
		var c: Vector3 = xf * corners[int(q[2])]
		var d: Vector3 = xf * corners[int(q[3])]
		var q_n: Vector3 = q[4]
		var n: Vector3 = (xf.basis * q_n).normalized()
		_emit_tri(st, tris, a, b, c, n, col)
		_emit_tri(st, tris, a, c, d, n, col)


static func _emit_hex_prism(
	st: SurfaceTool,
	tris: Array[int],
	xf: Transform3D,
	radius: float,
	height: float,
	segs: int,
	col: Color
) -> void:
	var hh: float = height * 0.5
	var top_c: Vector3 = xf * Vector3(0.0, hh, 0.0)
	var bot_c: Vector3 = xf * Vector3(0.0, -hh, 0.0)
	var up_n: Vector3 = (xf.basis * Vector3.UP).normalized()
	var dn_n: Vector3 = -up_n
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0: Vector3 = Vector3(cos(a0) * radius, -hh, sin(a0) * radius)
		var p1: Vector3 = Vector3(cos(a1) * radius, -hh, sin(a1) * radius)
		var p2: Vector3 = Vector3(cos(a1) * radius, hh, sin(a1) * radius)
		var p3: Vector3 = Vector3(cos(a0) * radius, hh, sin(a0) * radius)
		var side_n: Vector3 = (xf.basis * Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))).normalized()
		_emit_tri(st, tris, xf * p0, xf * p1, xf * p2, side_n, col)
		_emit_tri(st, tris, xf * p0, xf * p2, xf * p3, side_n, col)
		_emit_tri(st, tris, top_c, xf * p3, xf * p2, up_n, col)
		_emit_tri(st, tris, bot_c, xf * p1, xf * p0, dn_n, col)


static func _emit_tri(
	st: SurfaceTool,
	tris: Array[int],
	a: Vector3,
	b: Vector3,
	c: Vector3,
	n: Vector3,
	col: Color
) -> void:
	var p1: Vector3 = b
	var p2: Vector3 = c
	if (p1 - a).cross(p2 - a).dot(n) < 0.0:
		var tmp: Vector3 = p1
		p1 = p2
		p2 = tmp
	var an: Vector3 = Vector3(absf(n.x), absf(n.y), absf(n.z))
	for v: Vector3 in [a, p1, p2]:
		st.set_normal(n)
		st.set_color(col)
		if an.y >= an.x and an.y >= an.z:
			st.set_uv(Vector2(v.x, v.z) * 0.5)
		elif an.x >= an.z:
			st.set_uv(Vector2(v.z, v.y) * 0.5)
		else:
			st.set_uv(Vector2(v.x, v.y) * 0.5)
		st.add_vertex(v)
	tris[0] += 1
