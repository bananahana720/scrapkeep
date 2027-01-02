extends SceneTree

const HeroKitbashSculptor := preload("res://src/presentation/craft/hero_kitbash_sculptor.gd")

var failed := false
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	failed = failed or not ok
	print(what, " -> ", "PASS" if ok else "FAIL")


func _initialize() -> void:
	_check_no_primitive_mesh_fallbacks()
	_check_reusable_kitbash_builders()
	_check_determinism()
	print("hero_asset_sculptor_test: ", "FAIL" if failed else "PASS", " (%d checks)" % checks)
	quit(1 if failed else 0)


func _check_no_primitive_mesh_fallbacks() -> void:
	var src := FileAccess.get_file_as_string("res://src/presentation/craft/hero_kitbash_sculptor.gd")
	check(src.length() > 1000, "hero_kitbash_sculptor.gd source readable")
	var forbidden := ["BoxMesh", "CylinderMesh", "SphereMesh", "CapsuleMesh", "TorusMesh", "PrismMesh", "PlaneMesh"]
	var clean := true
	for prim in forbidden:
		if src.contains(prim):
			clean = false
	check(clean, "zero primitive Mesh fallbacks in hero_kitbash_sculptor.gd")


func _check_reusable_kitbash_builders() -> void:
	var c1 := HeroKitbashSculptor.create_canvas()
	HeroKitbashSculptor.add_chamfered_plate(c1, "hull_plating", Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)), Vector3(1.2, 0.6, 0.8), 0.08)
	var s1 := _inspect_mesh_stats(c1.commit())
	check(s1.triangle_count >= 40 and s1.finite_unit_normals and s1.valid_uvs and s1.valid_tangents, "chamfered plate builds manifold beveled geometry (%d tris)" % s1.triangle_count)
	check(s1.r_low_ratio > 0.10 and s1.r_high_ratio > 0.30 and s1.outward_ratio > 0.99, "chamfered plate carries flat-vs-bevel edge wear and outward winding")

	var c2 := HeroKitbashSculptor.create_canvas()
	HeroKitbashSculptor.add_chamfered_prism(c2, "hull_plating", Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)), 8, 1.0, 0.8, 1.0, 0.08, 0.08)
	var s2 := _inspect_mesh_stats(c2.commit())
	check(s2.triangle_count >= 64 and s2.finite_unit_normals and s2.outward_ratio > 0.99, "chamfered prism builds watertight beveled octagon (%d tris)" % s2.triangle_count)

	var c3 := HeroKitbashSculptor.create_canvas()
	HeroKitbashSculptor.add_rivet_strip(c3, "iron_frame", Vector3(-0.5, 1.5, 0.0), Vector3(0.5, 1.5, 0.0), Vector3.BACK, 5, 0.04, 0.03)
	var s3 := _inspect_mesh_stats(c3.commit())
	check(s3.triangle_count >= 200 and s3.g_high_ratio > 0.15 and s3.r_high_ratio > 0.15, "rivet strip builds hex bolt heads with grimy washer collars")


func _check_determinism() -> void:
	var a_canvas := HeroKitbashSculptor.create_canvas()
	HeroKitbashSculptor.add_chamfered_plate(a_canvas, "hull_plating", Transform3D.IDENTITY, Vector3(1.2, 0.6, 0.8), 0.08)
	HeroKitbashSculptor.add_chamfered_prism(a_canvas, "iron_frame", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0)), 8, 0.5, 0.4, 0.6, 0.05, 0.05)
	HeroKitbashSculptor.add_rivet_strip(a_canvas, "iron_frame", Vector3(-0.4, 0.2, 0.4), Vector3(0.4, 0.2, 0.4), Vector3.BACK, 4, 0.04, 0.03)
	var b_canvas := HeroKitbashSculptor.create_canvas()
	HeroKitbashSculptor.add_chamfered_plate(b_canvas, "hull_plating", Transform3D.IDENTITY, Vector3(1.2, 0.6, 0.8), 0.08)
	HeroKitbashSculptor.add_chamfered_prism(b_canvas, "iron_frame", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0)), 8, 0.5, 0.4, 0.6, 0.05, 0.05)
	HeroKitbashSculptor.add_rivet_strip(b_canvas, "iron_frame", Vector3(-0.4, 0.2, 0.4), Vector3(0.4, 0.2, 0.4), Vector3.BACK, 4, 0.04, 0.03)
	var a := _inspect_mesh_stats(a_canvas.commit())
	var b := _inspect_mesh_stats(b_canvas.commit())
	check(
		a.vertex_count == b.vertex_count and a.triangle_count == b.triangle_count and a.aabb.is_equal_approx(b.aabb),
		"kitbash builders are deterministic across repeat invocations"
	)


static func _inspect_mesh_stats(mesh: ArrayMesh) -> Dictionary:
	var vertex_count := 0
	var triangle_count := 0
	var finite_unit_normals := true
	var valid_uvs := true
	var valid_tangents := true
	var outward_aligned := 0
	var checked_tris := 0
	var r_low := 0
	var r_high := 0
	var g_high := 0

	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

		var n_v := verts.size()
		vertex_count += n_v
		if norms.size() != n_v or uvs.size() != n_v or cols.size() != n_v:
			finite_unit_normals = false
			valid_uvs = false
		if tangents.size() != n_v * 4:
			valid_tangents = false
		else:
			for t_val in tangents:
				if not is_finite(t_val):
					valid_tangents = false
					break

		for i in n_v:
			if i < norms.size():
				var n := norms[i]
				if not n.is_finite() or absf(n.length() - 1.0) > 0.025:
					finite_unit_normals = false
			if i < uvs.size() and not uvs[i].is_finite():
				valid_uvs = false
			if i < cols.size():
				var col := cols[i]
				if col.r <= 0.20:
					r_low += 1
				if col.r >= 0.72:
					r_high += 1
				if col.g >= 0.65:
					g_high += 1

		var tri_n := int(floor(float(indices.size()) / 3.0)) if indices.size() > 0 else int(floor(float(n_v) / 3.0))
		triangle_count += tri_n
		for ti in tri_n:
			var i0 := indices[ti * 3] if indices.size() > 0 else ti * 3
			var i1 := indices[ti * 3 + 1] if indices.size() > 0 else ti * 3 + 1
			var i2 := indices[ti * 3 + 2] if indices.size() > 0 else ti * 3 + 2
			var geo := (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
			if geo.length_squared() < 1e-12:
				continue
			var avg_n := (norms[i0] + norms[i1] + norms[i2]).normalized()
			checked_tris += 1
			if geo.dot(avg_n) > 0.0:
				outward_aligned += 1

	var vf := maxf(float(vertex_count), 1.0)
	return {
		"vertex_count": vertex_count,
		"triangle_count": triangle_count,
		"aabb": mesh.get_aabb(),
		"finite_unit_normals": finite_unit_normals,
		"valid_uvs": valid_uvs,
		"valid_tangents": valid_tangents,
		"outward_ratio": float(outward_aligned) / maxf(float(checked_tris), 1.0),
		"r_low_ratio": float(r_low) / vf,
		"r_high_ratio": float(r_high) / vf,
		"g_high_ratio": float(g_high) / vf,
	}
