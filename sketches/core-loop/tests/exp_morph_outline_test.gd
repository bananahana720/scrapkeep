extends SceneTree

# A1: Morph-safe InkOutline._weld() and BakeLook.tangent_safe() verification.
# Verifies >= 5 blend shapes, seam-vertex welding, tangent repair, and outward outline normals.

const T := preload("res://tests/support/t.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const Palette := preload("res://src/core/palette.gd")

const MORPH_NAMES := [
	&"blink",
	&"wince_squint",
	&"cheer_grin",
	&"brace_grimace",
	&"shout_open",
	&"species_quirk",
]

var _t := T.new("exp_morph_outline_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	InkOutline.reset_for_tests()
	_test_unskinned_morph_weld_and_apply()
	_test_skinned_morph_weld()
	_test_bake_look_tangent_safe_relative()
	_test_bake_look_tangent_safe_missing_tangents()
	_test_bake_look_tangent_safe_normalized()
	_test_dress_and_outline_pipeline()
	_test_seam_drift_welded()
	InkOutline.reset_for_tests()
	quit(_t.verdict())


func _morphed_cube(
	skinned := false,
	bad_tangents := false,
	drop_tangents := false,
	mode := Mesh.BLEND_SHAPE_MODE_RELATIVE,
	seam_drift := false
) -> ArrayMesh:
	var base := BoxMesh.new().surface_get_arrays(0)
	var points: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
	var vcount := points.size()

	var uv2 := PackedVector2Array()
	uv2.resize(vcount)
	for v in vcount:
		uv2[v] = Vector2(0.85, 0.5)
	base[Mesh.ARRAY_TEX_UV2] = uv2

	if bad_tangents:
		var uvs := PackedVector2Array()
		uvs.resize(vcount)
		for v in vcount:
			uvs[v] = Vector2.ZERO
		base[Mesh.ARRAY_TEX_UV] = uvs
		var bad_t := PackedFloat32Array()
		bad_t.resize(vcount * 4)
		for v in vcount:
			var n := normals[v]
			bad_t[v * 4] = n.x
			bad_t[v * 4 + 1] = n.y
			bad_t[v * 4 + 2] = n.z
			bad_t[v * 4 + 3] = 1.0
		base[Mesh.ARRAY_TANGENT] = bad_t
	elif drop_tangents:
		base[Mesh.ARRAY_TEX_UV] = null
		base[Mesh.ARRAY_TANGENT] = null

	if skinned:
		var ids := PackedInt32Array()
		var weights := PackedFloat32Array()
		for v in vcount:
			ids.append_array([0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
		base[Mesh.ARRAY_BONES] = ids
		base[Mesh.ARRAY_WEIGHTS] = weights

	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = mode
	for shape_name in MORPH_NAMES:
		mesh.add_blend_shape(shape_name)

	var blend_shapes := []
	for k in MORPH_NAMES.size():
		var bs := []
		bs.resize(Mesh.ARRAY_MAX)
		var bs_verts := PackedVector3Array()
		bs_verts.resize(vcount)
		var bs_normals := PackedVector3Array()
		bs_normals.resize(vcount)
		var scale := 0.08 + float(k) * 0.025
		for v in vcount:
			var radial := points[v].normalized()
			var delta := radial * scale
			if seam_drift and k == 0 and (v % 3 == 0):
				delta += Vector3(0.03, -0.02, 0.01)
			bs_verts[v] = points[v] + delta if mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else delta
			bs_normals[v] = normals[v]
		bs[Mesh.ARRAY_VERTEX] = bs_verts
		bs[Mesh.ARRAY_NORMAL] = bs_normals
		if not drop_tangents:
			var base_tan: PackedFloat32Array = base[Mesh.ARRAY_TANGENT]
			bs[Mesh.ARRAY_TANGENT] = base_tan.duplicate()
		blend_shapes.append(bs)

	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, blend_shapes)
	mesh.surface_set_name(0, "pilot_head")
	return mesh


func _reconstructed_outline_dir(arrays: Array, bs_arrays: Array, v: int, _mode: Mesh.BlendShapeMode) -> Vector3:
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var c := Vector3(custom[v * 4], custom[v * 4 + 1], custom[v * 4 + 2])
	var frame: float = custom[v * 4 + 3]
	if frame < 0.5:
		return c
	var base_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bs_n = bs_arrays[Mesh.ARRAY_NORMAL]
	var n: Vector3 = bs_n[v] if bs_n is PackedVector3Array else base_n[v]
	n = n.normalized()
	var base_t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var bs_t = bs_arrays[Mesh.ARRAY_TANGENT]
	var t := Vector3(base_t[v * 4], base_t[v * 4 + 1], base_t[v * 4 + 2])
	if bs_t is PackedFloat32Array:
		t = Vector3(bs_t[v * 4], bs_t[v * 4 + 1], bs_t[v * 4 + 2])
	t = (t - n * n.dot(t))
	t = t.normalized() if t.length_squared() > 1e-8 else n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	return (t * c.x + n.cross(t) * c.y + n * c.z).normalized()


func _check_blend_shape_metadata(got: ArrayMesh, want: ArrayMesh, label: String) -> void:
	_t.check("%s preserves >= 5 blend shapes and exact count" % label,
		got != null and got.get_blend_shape_count() == want.get_blend_shape_count() and got.get_blend_shape_count() >= 5,
		"got %d, want %d" % [got.get_blend_shape_count() if got != null else -1, want.get_blend_shape_count()])
	if got == null:
		return
	_t.eq("%s preserves blend_shape_mode" % label, got.blend_shape_mode, want.blend_shape_mode)
	var names_ok := got.get_blend_shape_count() == want.get_blend_shape_count()
	for k in mini(got.get_blend_shape_count(), want.get_blend_shape_count()):
		if got.get_blend_shape_name(k) != want.get_blend_shape_name(k):
			names_ok = false
	_t.check("%s preserves all blend shape names" % label, names_ok)


func _verify_morphed_outline_outward_and_seams(hull: ArrayMesh, label: String) -> void:
	var arrays := hull.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bs_all: Array = hull.surface_get_blend_shape_arrays(0)
	var total := 0
	var outward := 0
	var seam_ok := true
	for k in bs_all.size():
		var bs: Array = bs_all[k]
		var bs_verts: PackedVector3Array = bs[Mesh.ARRAY_VERTEX]
		var corners := {}
		for v in points.size():
			var morphed_pos := bs_verts[v] if hull.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else points[v] + bs_verts[v]
			var out_dir := _reconstructed_outline_dir(arrays, bs, v, hull.blend_shape_mode)
			total += 1
			if is_finite(out_dir.x) and is_finite(out_dir.y) and is_finite(out_dir.z) \
					and out_dir.length_squared() > 0.98 and out_dir.dot(morphed_pos.normalized()) > 0.5:
				outward += 1
			var key := points[v].snappedf(InkOutline.WELD)
			if corners.has(key):
				var prev: Dictionary = corners[key]
				if not (prev.pos as Vector3).is_equal_approx(morphed_pos):
					seam_ok = false
				if (prev.dir as Vector3).dot(out_dir) < 0.9999:
					seam_ok = false
			else:
				corners[key] = {"pos": morphed_pos, "dir": out_dir}
	var ratio := float(outward) / float(maxi(total, 1))
	_t.check("%s morphed outline outward_ratio >= 0.995" % label, ratio >= 0.995, "%.4f (%d/%d)" % [ratio, outward, total])
	_t.check("%s welded seam vertices move together with matching outline normals" % label, seam_ok)


func _test_unskinned_morph_weld_and_apply() -> void:
	var src := _morphed_cube(false)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Palette.RUST
	src.surface_set_material(0, mat)

	var welded := InkOutline.hull(src) as ArrayMesh
	_t.check("InkOutline.hull returns non-null for morphed mesh", welded != null and welded != src)
	_check_blend_shape_metadata(welded, src, "InkOutline.hull unskinned")
	if welded != null:
		_verify_morphed_outline_outward_and_seams(welded, "unskinned welded")

	var view := MeshInstance3D.new()
	view.mesh = src
	var lined := InkOutline.apply(view, "pilot")
	_t.eq("InkOutline.apply lines morphed pilot mesh", lined, 1)
	var hull_mesh := view.mesh as ArrayMesh
	_check_blend_shape_metadata(hull_mesh, src, "InkOutline.apply unskinned")
	_t.check("MeshInstance3D accepts blend shape weights on welded mesh",
		view.get_blend_shape_count() == MORPH_NAMES.size())
	view.set_blend_shape_value(0, 1.0)
	view.set_blend_shape_value(4, 0.5)
	_t.near("blend shape weight 0 retained on welded MeshInstance3D", view.get_blend_shape_value(0), 1.0)
	_t.near("blend shape weight 4 retained on welded MeshInstance3D", view.get_blend_shape_value(4), 0.5)
	var active_mat := view.get_active_material(0)
	_t.check("pilot outline pass attached", active_mat != null and active_mat.next_pass == InkOutline.ink("pilot"))
	view.free()


func _test_skinned_morph_weld() -> void:
	var src := _morphed_cube(true)
	var hull := InkOutline.hull(src) as ArrayMesh
	_t.check("InkOutline.hull returns non-null for skinned morphed mesh", hull != null)
	_check_blend_shape_metadata(hull, src, "InkOutline.hull skinned")
	if hull != null:
		var arrays := hull.surface_get_arrays(0)
		_t.check("skinned morphed hull keeps bone weights", arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_WEIGHTS] != null)
		_verify_morphed_outline_outward_and_seams(hull, "skinned welded")


func _test_bake_look_tangent_safe_relative() -> void:
	var src := _morphed_cube(true, true, false, Mesh.BLEND_SHAPE_MODE_RELATIVE)
	var safe := BakeLook.tangent_safe(src) as ArrayMesh
	_t.check("BakeLook.tangent_safe rebuilds morphed mesh with bad tangents", safe != null and safe != src)
	_check_blend_shape_metadata(safe, src, "BakeLook.tangent_safe relative")
	if safe != null:
		var arrays := safe.surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var ok := tangents != null and tangents.size() == normals.size() * 4
		if ok:
			for v in normals.size():
				var t := Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])
				if absf(t.length() - 1.0) > 0.01 or absf(t.dot(normals[v])) > 0.01:
					ok = false
					break
		_t.check("BakeLook.tangent_safe produces orthogonal unit tangents on morphed mesh", ok)
		_t.eq("BakeLook.tangent_safe preserves surface_get_blend_shape_arrays count",
			safe.surface_get_blend_shape_arrays(0).size(), MORPH_NAMES.size())


func _test_bake_look_tangent_safe_missing_tangents() -> void:
	var src := _morphed_cube(false, false, true, Mesh.BLEND_SHAPE_MODE_RELATIVE)
	var safe := BakeLook.tangent_safe(src) as ArrayMesh
	_t.check("BakeLook.tangent_safe populates missing tangents on morphed mesh",
		safe != null and safe != src and (safe.surface_get_format(0) & Mesh.ARRAY_FORMAT_TANGENT) != 0)
	_check_blend_shape_metadata(safe, src, "BakeLook.tangent_safe missing tangents")


func _test_bake_look_tangent_safe_normalized() -> void:
	var src := _morphed_cube(false, true, false, Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	var safe := BakeLook.tangent_safe(src) as ArrayMesh
	_t.check("BakeLook.tangent_safe rebuilds BLEND_SHAPE_MODE_NORMALIZED morphed mesh", safe != null and safe != src)
	_check_blend_shape_metadata(safe, src, "BakeLook.tangent_safe normalized")
	if safe != null:
		var bs_all: Array = safe.surface_get_blend_shape_arrays(0)
		var bs_n: PackedVector3Array = bs_all[0][Mesh.ARRAY_NORMAL]
		var bs_t: PackedFloat32Array = bs_all[0][Mesh.ARRAY_TANGENT]
		var ok := true
		for v in bs_n.size():
			var t := Vector3(bs_t[v * 4], bs_t[v * 4 + 1], bs_t[v * 4 + 2])
			if absf(t.length() - 1.0) > 0.01 or absf(t.dot(bs_n[v])) > 0.01:
				ok = false
				break
		_t.check("normalized blend shape tangents are repaired orthogonal to blend normals", ok)


func _test_dress_and_outline_pipeline() -> void:
	var src := _morphed_cube(true, true, false)
	var mat := Palette.solid(Palette.SAND)
	src.surface_set_material(0, mat)
	var view := MeshInstance3D.new()
	view.mesh = src
	var dressed := BakeLook.dress(view)
	var lined := InkOutline.apply(view, "pilot")
	_t.eq("BakeLook.dress dresses morphed mesh surface", dressed, 1)
	_t.eq("InkOutline.apply lines dressed morphed mesh", lined, 1)
	var final_mesh := view.mesh as ArrayMesh
	_check_blend_shape_metadata(final_mesh, src, "BakeLook.dress + InkOutline.apply")
	_t.check("dressed+lined morphed hull keeps bake_tangents_ok and CUSTOM0",
		bool(final_mesh.get_meta("bake_tangents_ok", false))
		and (final_mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0)
	_verify_morphed_outline_outward_and_seams(final_mesh, "dressed+lined skinned")
	view.free()


func _test_seam_drift_welded() -> void:
	var src := _morphed_cube(false, false, false, Mesh.BLEND_SHAPE_MODE_RELATIVE, true)
	var hull := InkOutline.hull(src) as ArrayMesh
	_t.check("seam-perturbed morphed mesh welds non-null", hull != null)
	if hull != null:
		_verify_morphed_outline_outward_and_seams(hull, "seam-drift welded")
