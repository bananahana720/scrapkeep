extends RefCounted

# The drawn twisted rope and end tie-down clamp of a cable ride. Drawing only; the ride keeps its straight line and anchors.

const GuideMarks := preload("res://src/world/guide_marks.gd")
const SHADER := preload("res://src/world/steel_rope.gdshader")
const RADIUS_M := 0.065
const SIDES := 8
const STEP_M := 4.0

# World-matched rope finishes driven by spec["finish"] (never map IDs).
# All stay strictly within pale granite / hemp / ash / iron + cream wear; zero emission.
const FINISHES := {
	"wind": {
		"steel": Color(0.56, 0.46, 0.32),
		"groove": Color(0.18, 0.14, 0.09),
		"wear": Color(0.84, 0.78, 0.65),
		"lay_m": 0.48,
		"strands": 4.0,
		"rope_rough": 0.86,
		"rope_metal": 0.0,
		"rope_spec": 0.26,
		"wear_rough": 0.90,
		"wear_strength": 0.82,
		"strand_relief": 0.68,
		"clamp": Color(0.82, 0.78, 0.72),
		"pin": Color(1.0, 0.86, 0.58),
	},
	"sluice": {
		"steel": Color(0.36, 0.39, 0.43),
		"groove": Color(0.10, 0.11, 0.13),
		"wear": Color(0.82, 0.84, 0.85),
		"lay_m": 0.55,
		"strands": 6.0,
		"rope_rough": 0.44,
		"rope_metal": 0.55,
		"rope_spec": 0.55,
		"wear_rough": 0.62,
		"wear_strength": 0.78,
		"strand_relief": 0.58,
		"clamp": Color(0.78, 0.82, 0.86),
		"pin": Color(0.98, 1.0, 1.0),
	},
	"bore": {
		"steel": Color(0.44, 0.45, 0.47),
		"groove": Color(0.10, 0.10, 0.12),
		"wear": Color(0.90, 0.85, 0.75),
		"lay_m": 0.55,
		"strands": 6.0,
		"rope_rough": 0.38,
		"rope_metal": 0.42,
		"rope_spec": 0.62,
		"wear_rough": 0.52,
		"wear_strength": 0.92,
		"strand_relief": 0.62,
		"clamp": Color(0.86, 0.88, 0.90),
		"pin": Color(1.0, 0.95, 0.82),
	},
	"default": {
		"steel": Color(0.39, 0.41, 0.43),
		"groove": Color(0.11, 0.12, 0.14),
		"wear": Color(0.86, 0.81, 0.70),
		"lay_m": 0.55,
		"strands": 6.0,
		"rope_rough": 0.46,
		"rope_metal": 0.45,
		"rope_spec": 0.50,
		"wear_rough": 0.66,
		"wear_strength": 0.82,
		"strand_relief": 0.58,
		"clamp": Color(0.82, 0.84, 0.86),
		"pin": Color(0.98, 0.94, 0.84),
	},
}

static var _rope_mats := {}
static var _clamp_mats := {}
static var _clamp_meshes := {}


static func reset_for_tests() -> void:
	_rope_mats.clear()
	_clamp_mats.clear()
	_clamp_meshes.clear()


static func _preset_key(finish: String) -> String:
	return finish if FINISHES.has(finish) else "default"


static func _rope_material(finish: String) -> ShaderMaterial:
	var key := _preset_key(finish)
	if _rope_mats.has(key) and is_instance_valid(_rope_mats[key]):
		return _rope_mats[key]
	var p: Dictionary = FINISHES[key]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("radius_m", RADIUS_M)
	mat.set_shader_parameter("steel", p["steel"])
	mat.set_shader_parameter("groove", p["groove"])
	mat.set_shader_parameter("wear", p["wear"])
	mat.set_shader_parameter("lay_m", p["lay_m"])
	mat.set_shader_parameter("strands", p["strands"])
	mat.set_shader_parameter("rope_rough", p["rope_rough"])
	mat.set_shader_parameter("rope_metal", p["rope_metal"])
	mat.set_shader_parameter("rope_spec", p["rope_spec"])
	mat.set_shader_parameter("wear_rough", p["wear_rough"])
	mat.set_shader_parameter("wear_strength", p["wear_strength"])
	mat.set_shader_parameter("strand_relief", p["strand_relief"])
	_rope_mats[key] = mat
	return mat


static func _clamp_material(finish: String) -> StandardMaterial3D:
	var key := _preset_key(finish)
	if _clamp_mats.has(key) and is_instance_valid(_clamp_mats[key]):
		return _clamp_mats[key]
	# Reuse scanned iron PBR (quarry iron for bore, sluice iron elsewhere) so clamps show real metal relief, not flat colour.
	var pbr_world := 2 if key == "bore" else 1
	var mat := GuideMarks.make_world_pbr_material(pbr_world, Color.WHITE, 0.62, 0.48, 0.9)
	mat.vertex_color_use_as_albedo = true
	_clamp_mats[key] = mat
	return mat


# Where the rope is at `u`, 0 at its start and 1 at its end.
static func at(from: Vector3, to: Vector3, sag_m: float, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3.DOWN * sag_m * 4.0 * u * (1.0 - u)


static func build(from: Vector3, to: Vector3, sag_m: float, finish := "") -> MeshInstance3D:
	var rings := maxi(2, ceili(from.distance_to(to) / STEP_M)) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var faces := PackedInt32Array()
	var along := 0.0
	for r in rings:
		var u := r / float(rings - 1)
		var here := at(from, to, sag_m, u)
		if r > 0:
			along += here.distance_to(at(from, to, sag_m, (r - 1) / float(rings - 1)))
		var way := (at(from, to, sag_m, u + 0.01) - at(from, to, sag_m, u - 0.01)).normalized()
		var side := (way.cross(Vector3.UP) if absf(way.y) < 0.999 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		for s in SIDES + 1:
			var turn := s / float(SIDES)
			var out := side * cos(turn * TAU) + up * sin(turn * TAU)
			points.append(here - from + out * RADIUS_M)
			normals.append(out)
			tangents.append_array([way.x, way.y, way.z, 1.0])
			uvs.append(Vector2(along, turn))
			if r > 0 and s > 0:
				var k := r * (SIDES + 1) + s
				faces.append_array([k - 1, k - SIDES - 1, k, k - 1, k - SIDES - 2, k - SIDES - 1])
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TANGENT] = tangents
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _rope_material(finish)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = from
	return view


# Compact forged tie-down fitting (socket sleeve, twin bolted U-clamps, mast saddle strap, and eye/pin) at `to`.
# Visual only (zero collision), never blocks the ball, aligned along the arriving rope tangent.
static func build_end_clamp(from: Vector3, to: Vector3, sag_m: float, finish := "", has_arrival_bell := false) -> MeshInstance3D:
	var way := (at(from, to, sag_m, 1.0) - at(from, to, sag_m, 0.98)).normalized()
	if way.length_squared() < 0.001:
		way = Vector3.FORWARD
	var up := Vector3.UP if absf(way.y) < 0.96 else Vector3.RIGHT
	var key := "%s:%d" % [_preset_key(finish), 1 if has_arrival_bell else 0]
	var mesh: ArrayMesh
	if _clamp_meshes.has(key) and is_instance_valid(_clamp_meshes[key]):
		mesh = _clamp_meshes[key]
	else:
		mesh = _make_end_clamp_mesh(finish, has_arrival_bell)
		_clamp_meshes[key] = mesh
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _clamp_material(finish)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = to
	# Basis.looking_at maps -Z to `way`, so +Z runs back along the arriving rope toward `from`.
	view.basis = Basis.looking_at(way, up)
	return view


static func _make_end_clamp_mesh(finish: String, has_arrival_bell: bool) -> ArrayMesh:
	var p: Dictionary = FINISHES[_preset_key(finish)]
	var iron: Color = p["clamp"]
	var iron_dark := iron.darkened(0.28)
	var pin_col: Color = p["pin"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Solid saddle strap tying the fitting down onto the MastTo top socket (anchor.y - 0.18).
	var strap_z := 0.12 if has_arrival_bell else 0.0
	_add_box(st, Vector3(0.0, -0.14, strap_z), Vector3(0.24, 0.24, 0.20), iron_dark)
	_add_box(st, Vector3(0.0, -0.25, strap_z), Vector3(0.34, 0.05, 0.28), iron)

	var z0 := 0.42 if has_arrival_bell else 0.08
	if not has_arrival_bell:
		# Forged eye loop + cross clevis pin holding the rope end where no arrival bell sits.
		_add_torus_x(st, Vector3(0.0, 0.0, -0.05), 0.15, 0.05, 12, 6, iron)
		_add_cyl(st, Vector3(0.0, 0.0, -0.05), 0.048, 0.048, 0.34, 8, Vector3(0.0, 0.0, PI * 0.5), pin_col)
		_add_cyl(st, Vector3(-0.17, 0.0, -0.05), 0.072, 0.072, 0.04, 6, Vector3(0.0, 0.0, PI * 0.5), iron_dark)
		_add_cyl(st, Vector3(0.17, 0.0, -0.05), 0.072, 0.072, 0.04, 6, Vector3(0.0, 0.0, PI * 0.5), iron.lightened(0.18))
	else:
		# Side tie-down ears + retaining bolt caps just behind the bell rear collar.
		_add_box(st, Vector3(-0.22, -0.02, 0.36), Vector3(0.06, 0.18, 0.16), iron)
		_add_box(st, Vector3(0.22, -0.02, 0.36), Vector3(0.06, 0.18, 0.16), iron)
		_add_cyl(st, Vector3(-0.27, -0.02, 0.36), 0.055, 0.055, 0.05, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)
		_add_cyl(st, Vector3(0.27, -0.02, 0.36), 0.055, 0.055, 0.05, 6, Vector3(0.0, 0.0, PI * 0.5), pin_col)

	# Tapered wire-rope socket / ferrule sleeve gripping the arriving rope.
	_add_cyl(st, Vector3(0.0, 0.0, z0 + 0.19), 0.098, 0.142, 0.38, 10, Vector3(PI * 0.5, 0.0, 0.0), iron)
	_add_cyl(st, Vector3(0.0, 0.0, z0 + 0.02), 0.155, 0.155, 0.05, 10, Vector3(PI * 0.5, 0.0, 0.0), iron_dark)

	# Twin bolted U-clamp saddles behind the socket so the tie-down silhouette reads clearly up close.
	for off in [0.54, 0.80]:
		var cz := z0 + float(off)
		_add_cyl(st, Vector3(0.0, 0.0, cz), 0.105, 0.105, 0.11, 8, Vector3(PI * 0.5, 0.0, 0.0), iron_dark)
		_add_box(st, Vector3(0.0, 0.105, cz), Vector3(0.26, 0.06, 0.12), iron)
		_add_cyl(st, Vector3(-0.095, 0.15, cz), 0.036, 0.036, 0.06, 6, Vector3.ZERO, pin_col)
		_add_cyl(st, Vector3(0.095, 0.15, cz), 0.036, 0.036, 0.06, 6, Vector3.ZERO, pin_col)

	return st.commit()


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for f in [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD],
		[5, 1, 2, 6, Vector3.RIGHT], [0, 4, 7, 3, Vector3.LEFT],
		[7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]:
		var n: Vector3 = f[4]
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(c[idx])


static func _add_cyl(st: SurfaceTool, center: Vector3, r0: float, r1: float, length: float, segs: int, rot: Vector3, col: Color) -> void:
	var basis := Basis.from_euler(rot)
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var p01 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var p10 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var p11 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var n := (p01 - p00).cross(p10 - p00).normalized()
		for v in [p00, p01, p11, p00, p11, p10]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v)
	var c0 := center + basis * Vector3(0.0, -h, 0.0)
	var c1 := center + basis * Vector3(0.0, h, 0.0)
	var n0 := basis * Vector3.DOWN
	var n1 := basis * Vector3.UP
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var b1 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var t0 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for v in [c0, b1, b0]:
			st.set_normal(n0)
			st.set_color(col)
			st.add_vertex(v)
		for v in [c1, t0, t1]:
			st.set_normal(n1)
			st.set_color(col)
			st.add_vertex(v)


static func _add_torus_x(st: SurfaceTool, center: Vector3, major_r: float, minor_r: float, segs: int, sides: int, col: Color) -> void:
	for i in segs:
		var u0 := TAU * float(i) / float(segs)
		var u1 := TAU * float(i + 1) / float(segs)
		for j in sides:
			var v0 := TAU * float(j) / float(sides)
			var v1 := TAU * float(j + 1) / float(sides)
			var p00 := _torus_pt(center, major_r, minor_r, u0, v0)
			var p10 := _torus_pt(center, major_r, minor_r, u1, v0)
			var p11 := _torus_pt(center, major_r, minor_r, u1, v1)
			var p01 := _torus_pt(center, major_r, minor_r, u0, v1)
			var n := (p10 - p00).cross(p01 - p00).normalized()
			for v in [p00, p10, p11, p00, p11, p01]:
				st.set_normal(n)
				st.set_color(col)
				st.add_vertex(v)


static func _torus_pt(center: Vector3, major_r: float, minor_r: float, u: float, v: float) -> Vector3:
	var rad := major_r + cos(v) * minor_r
	return center + Vector3(sin(v) * minor_r, cos(u) * rad, sin(u) * rad)
