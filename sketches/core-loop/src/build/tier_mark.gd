extends RefCounted

const ItemGen := preload("res://src/build/item_gen.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const SHAPES := {"common": "bar", "rare": "diamond", "relic": "star", "evolved": "crown"}
const CROWN_POINTS := 5
# A rare part's strap reaches past the widest part and ends in two diamond nuts, so the diamonds show and the pilot does too.
const STRAP_REACH := 0.31
const STRAP_WIDE := 0.04
const NUT := Vector2(0.10, 0.07)


static func reset_for_tests() -> void:
	PropMeshes.reset_for_tests()


static func shape_of(rarity: String) -> String:
	var id := ItemGen.resolve_rarity(rarity)
	return SHAPES[id if id != "" else "common"]


static func mark(rarity: String, mat: Material, size := 1.0) -> Node3D:
	var shape := shape_of(rarity)
	var body := _sculpted(mat)
	var ink := _bezel()
	var root := Node3D.new()
	root.name = "Tier_" + shape
	match shape:
		"bar":
			_add(root, _box(Vector3(1.1, 0.3, 0.3) * size), body)
			for side in [-1.0, 1.0]:
				_add(root, _box(Vector3(0.11, 0.34, 0.34) * size), ink, Vector3(side * 0.51 * size, 0.0, 0.0))
		"diamond":
			_add(root, _rhombus(0.45 * size, 0.9 * size), body)
			_add(root, _torus(0.42 * size, 0.045 * size), ink)
		"star":
			_add(root, _rhombus(0.24 * size, 1.5 * size), body)
			_add(root, _rhombus(0.62 * size, 0.24 * size), body)
			_add(root, _torus(0.32 * size, 0.045 * size), ink)
			_add(root, _sphere(0.3 * size), Palette.solid(Palette.ARC, 1.0))
		"crown":
			_crown(root, 0.42 * size, 0.6 * size, 0.07 * size, body, Vector3.UP * -0.2 * size)
			_add(root, _torus(0.42 * size, 0.085 * size), ink, Vector3.UP * -0.28 * size)
	return root


static func foot(rarity: String, mat: Material, size := 1.0) -> Node3D:
	var shape := shape_of(rarity)
	if shape == "bar":
		return null
	var body := _sculpted(mat)
	var ink := _bezel()
	var root := Node3D.new()
	root.name = "Foot_" + shape
	var key := "tier_foot:%s:%.3f" % [shape, size]
	var mi := MeshInstance3D.new()
	mi.mesh = PropMeshes.cached_mesh(key, func(): return _build_foot_mesh(shape, size))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_surface_override_material(0, body)
	mi.set_surface_override_material(1, ink)
	if shape == "star":
		mi.set_surface_override_material(2, PropMeshes.cached_material("tier_bolt", func(): return Palette.solid(Palette.ARC, 1.35)))
	root.add_child(mi)
	return root


static func _append_surface(st: SurfaceTool, mesh: ArrayMesh, xf := Transform3D.IDENTITY) -> void:
	st.append_from(mesh, 0, xf)


static func _build_foot_mesh(shape: String, size: float) -> ArrayMesh:
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ink := SurfaceTool.new()
	st_ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bolt: SurfaceTool = null
	match shape:
		"diamond":
			for side: float in [-1.0, 1.0]:
				# The strap follows a shell one metre in radius.
				var bend := asin(STRAP_REACH) * side
				var end := Vector3(sin(bend), cos(bend) - 1.0, 0.0) * size
				var half := _box(Vector3(end.length(), 0.03 * size, STRAP_WIDE * size))
				_append_surface(st_ink, half, Transform3D(Basis(Vector3.BACK, -bend * 0.5), end * 0.5))
				_append_surface(st_body, _nut(size), Transform3D(Basis(Vector3.BACK, -bend), end))
		"star":
			var arm_m := _plate(0.56 * size, 0.06 * size)
			var rim_m := _plate(0.61 * size, 0.035 * size)
			for yaw in [0.0, PI * 0.5]:
				_append_surface(st_body, arm_m, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.0, 1.0, 0.3)), Vector3.ZERO))
				_append_surface(st_ink, rim_m, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.0, 1.0, 0.36)), Vector3.DOWN * 0.02 * size))
			st_bolt = SurfaceTool.new()
			st_bolt.begin(Mesh.PRIMITIVE_TRIANGLES)
			var sph := _sphere(0.07 * size)
			for k in 4:
				var a := PI * 0.25 + PI * 0.5 * k
				_append_surface(st_bolt, sph, Transform3D(Basis.IDENTITY, Vector3(cos(a), 0.4, sin(a)) * 0.24 * size))
		"crown":
			_append_surface(st_body, _torus(0.36 * size, 0.04 * size))
			var spire_m := _spire_mesh(0.04 * size * 2.2, 0.26 * size)
			for k in CROWN_POINTS:
				var a := TAU * k / CROWN_POINTS
				var at := Vector3(cos(a) * 0.36 * size, 0.26 * size * 0.5, sin(a) * 0.36 * size)
				_append_surface(st_body, spire_m, Transform3D(Basis.IDENTITY, at))
			_append_surface(st_ink, _torus(0.36 * size, 0.055 * size), Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.025 * size))
	var out := st_body.commit()
	st_ink.commit(out)
	if st_bolt != null:
		st_bolt.commit(out)
	return out


static func _sculpted(mat: Material) -> Material:
	if not mat is StandardMaterial3D:
		return mat
	var key := "tier_sculpt:%s" % str(mat.get_rid())
	return PropMeshes.cached_material(key, func():
		var sculpted := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		sculpted.roughness = 0.36
		sculpted.metallic = 0.32
		sculpted.rim_enabled = true
		sculpted.rim = 0.5
		sculpted.rim_tint = 0.35
		if sculpted.emission_enabled:
			sculpted.emission_energy_multiplier = FlashGuard.emit(minf(sculpted.emission_energy_multiplier, 0.65))
		return sculpted)


static func _bezel() -> StandardMaterial3D:
	return PropMeshes.cached_material("tier_bezel", func():
		var ink := Palette.solid(Palette.CHARCOAL, 0.0, false)
		ink.roughness = 0.65
		ink.metallic = 0.25
		return ink) as StandardMaterial3D


static func _torus(radius: float, band: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 16
	var r_mid := maxf(0.02, radius)
	var thick := maxf(0.01, band * 2.0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var am := (a0 + a1) * 0.5
		var arc_len := (a1 - a0) * r_mid * 1.04
		var xf := Transform3D(Basis(Vector3.UP, -am), Vector3(cos(am) * r_mid, 0.0, sin(am) * r_mid))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(thick, thick, arc_len), band * 0.4, 1.0, xf)
	st.generate_tangents()
	return st.commit()


static func _spire_mesh(base_r: float, tall: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := tall * 0.5
	PropMeshes.bevel_cyl(st, Vector3(0.0, -hh + tall * 0.14, 0.0), base_r * 1.12, base_r * 0.96, tall * 0.28, 6, base_r * 0.15, 1.0)
	PropMeshes.bevel_cyl(st, Vector3(0.0, tall * 0.12, 0.0), base_r * 0.88, 0.008, tall * 0.76, 6, 0.004, 1.0)
	st.generate_tangents()
	return st.commit()


static func _crown(root: Node3D, radius: float, tall: float, band: float, mat: Material, base: Vector3) -> void:
	_add(root, _torus(radius, band), mat, base)
	var spire_mesh := _spire_mesh(band * 2.2, tall)
	for k in CROWN_POINTS:
		var a := TAU * k / CROWN_POINTS
		var at := base + Vector3(cos(a) * radius, tall * 0.5, sin(a) * radius)
		_add(root, spire_mesh, mat, at)
		var proxy := CylinderMesh.new()
		proxy.top_radius = 0.0
		proxy.bottom_radius = band * 2.2
		proxy.height = tall
		proxy.radial_segments = 6
		var anchor := _add(root, proxy, mat, at)
		anchor.visible = false
		anchor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add(root: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	root.add_child(node)
	return node


static func _box(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bev := minf(size.x, minf(size.y, size.z)) * 0.22
	PropMeshes.bevel_box(st, Vector3.ZERO, size, bev, 1.0)
	st.generate_tangents()
	return st.commit()


static func _rhombus(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := height * 0.5
	var girdle := height * 0.14
	PropMeshes.bevel_cyl(st, Vector3(0.0, (hh + girdle * 0.5) * 0.5, 0.0), radius, 0.012, hh - girdle * 0.5, 6, 0.006, 1.0)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius * 1.04, radius * 1.04, girdle, 6, girdle * 0.25, 1.0)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -(hh + girdle * 0.5) * 0.5, 0.0), 0.012, radius, hh - girdle * 0.5, 6, 0.006, 1.0)
	st.generate_tangents()
	return st.commit()


static func _sphere(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3(0.0, radius * 0.55, 0.0), radius * 0.86, radius * 0.36, radius * 0.72, 8, radius * 0.08, 1.0)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, radius * 0.52, 8, radius * 0.08, 1.0)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -radius * 0.55, 0.0), radius * 0.36, radius * 0.86, radius * 0.72, 8, radius * 0.08, 1.0)
	st.generate_tangents()
	return st.commit()


# Four sides, longer along the strap than across it.
static func _nut(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long := Basis.from_scale(Vector3(1.0, 1.0, NUT.y / NUT.x))
	PropMeshes.bevel_cyl(st, Vector3.ZERO, NUT.x * size, NUT.x * size * 0.86, 0.07 * size, 4, 0.012 * size, 1.0, Transform3D(long, Vector3.ZERO))
	st.generate_tangents()
	return st.commit()


static func _plate(radius: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bev := minf(thick * 0.32, radius * 0.14)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius * 0.92, thick, 8, bev, 1.0)
	st.generate_tangents()
	return st.commit()
