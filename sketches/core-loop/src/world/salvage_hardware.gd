extends RefCounted

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const Enamel := preload("res://src/world/salvage_enamel.gdshader")

const IRON := Color("172732")
const BLUE := Color("16626b")
const TRIM := Color("52b6ac")
const OXIDE := Color("a84322")
const ORANGE := Color("e97432")
const CREAM := Color("ffe0a3")
const GOLD := Color("ffad39")
const LAMP := Color("ffcf6b")
const PEARL := Color("fff3c3")
const GLASS := Color("64f1d8")
const CENTRE := Vector3(0, 7.15, 0)
const CHANNEL_X := 8.0
const X_AXIS := Vector3.RIGHT
const Z_AXIS := Vector3.BACK

var _st := SurfaceTool.new()


static func material() -> Material:
	return Craft.cached_material("salvage_enamel", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = Enamel
		return mat)


static func part(parent: Node3D, key: String, maker: Callable, far := 220.0, shadows := false) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = key
	view.mesh = Craft.cached_mesh("salvage_" + key, maker)
	view.material_override = material()
	view.visibility_range_end = far
	view.visibility_range_end_margin = 15.0
	if not shadows:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


# The pictures on the signs that a seal says in fewer strokes.
const SEAL_OF := {"mast": "radio", "flood": "chevron"}


static func badge(parent: Node3D, picture: String, far := 160.0) -> MeshInstance3D:
	var shape: String = SEAL_OF.get(picture, picture)
	return part(parent, "Seal_" + shape, func() -> ArrayMesh: return new().seal(shape), far)


func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> ArrayMesh:
	_st.index()
	return _st.commit()


func _finish_arrays() -> Array:
	_st.index()
	return _st.commit_to_arrays()


static func build_all_arrays() -> Dictionary:
	var out := {}
	var a := new()
	a._build_arch()
	out["salvage_PenstockArch"] = a._finish_arrays()
	var r := new()
	r._build_race()
	out["salvage_PressureRace"] = r._finish_arrays()
	var j := new()
	j._build_jaw()
	out["salvage_PressureJaw"] = j._finish_arrays()
	for shape: String in ["diamond", "chevron", "radio", "cross", "star", "ring"]:
		var s := new()
		s._build_seal(shape)
		out["salvage_Seal_" + shape] = s._finish_arrays()
	return out


static func commit_arrays(arrays_map: Dictionary) -> void:
	for key: String in arrays_map:
		if Craft.has_cached_mesh(key):
			continue
		var arr: Array = arrays_map[key]
		if arr.is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		Craft.put_cached_mesh(key, mesh)


func _paint(tint: Color, power := 0.0, phase := 0.0) -> void:
	_st.set_color(tint.srgb_to_linear())
	_st.set_uv2(Vector2(power, phase))


func _box(at: Vector3, size: Vector3, tint: Color, bevel := 0.04, turn := Basis.IDENTITY, power := 0.0, phase := 0.0) -> void:
	_paint(tint, power, phase)
	Craft.bevel_box(_st, Vector3.ZERO, size, bevel, 1.0, Transform3D(turn, at))


func _drum(at: Vector3, radius: float, length: float, tint: Color, power := 0.0, phase := 0.0, sides := 12, turn := Basis(X_AXIS, PI * 0.5)) -> void:
	_paint(tint, power, phase)
	Craft.bevel_cyl(_st, Vector3.ZERO, radius, radius, length, sides, minf(radius * 0.12, 0.08), 1.0, Transform3D(turn, at))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_st.set_normal(normal)
	var verts := [a, b, c, a, c, d] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, d, c]
	for v: Vector3 in verts:
		_st.set_uv(Vector2(v.x + v.z, v.y))
		_st.add_vertex(v)


# Deep cast segments with real inner walls, readable from either mouth of a lock.
func _arc(at: Vector3, inner: float, outer: float, depth: float, start: float, end: float, count: int,
		tint: Color, power := 0.0, phase := 0.0) -> void:
	_paint(tint, power, phase)
	var z := Z_AXIS * depth * 0.5
	var u := Vector3(cos(start), sin(start), 0.0)
	for i in count:
		var angle := lerpf(start, end, float(i + 1) / count)
		var v := Vector3(cos(angle), sin(angle), 0.0)
		var out := (u + v).normalized()
		var a := at + u * inner
		var b := at + u * outer
		var c := at + v * outer
		var d := at + v * inner
		_quad(a + z, b + z, c + z, d + z, Z_AXIS)
		_quad(a - z, b - z, c - z, d - z, -Z_AXIS)
		_quad(a + z, a - z, d - z, d + z, -out)
		_quad(b + z, b - z, c - z, c + z, out)
		if i == 0:
			_quad(a + z, a - z, b - z, b + z, u.cross(Z_AXIS))
		if i == count - 1:
			_quad(c + z, c - z, d - z, d + z, Z_AXIS.cross(v))
		u = v


func arch() -> ArrayMesh:
	_build_arch()
	return _finish()


func _build_arch() -> void:
	var hub := Vector3.UP * 0.45
	_arc(hub, 8.6, 12.0, 2.75, 0.0, PI, 40, IRON)
	_arc(hub, 11.8, 12.4, 3.05, 0.0, PI, 40, OXIDE)
	_arc(hub, 8.4, 8.88, 3.1, 0.0, PI, 40, BLUE)
	_arc(hub, 8.9, 9.08, 3.12, 0.0, PI, 40, GLASS, 0.9)
	for i in 18:
		var a := PI * i / 18.0
		var r := a + PI / 36.0
		var ray := Vector3(cos(r), sin(r), 0.0)
		_arc(hub, 9.25, 11.67, 2.95, a + 0.009, a + PI / 18.0 - 0.009, 3, CREAM if i in [2, 3, 14, 15] else ORANGE)
		_arc(hub, 9.62, 11.35, 3.06, a + 0.024, a + PI / 18.0 - 0.024, 3, BLUE)
		_drum(hub + ray * 10.45, 0.48, 3.26, IRON, 0.0, 0.0, 8)
		_drum(hub + ray * 10.45, 0.33, 3.37, LAMP, 1.65, absf(i - 8.5) * -0.115, 8)
		if (i & 1) == 0:
			_box(hub + ray * 12.46, Vector3(0.78, 1.22, 2.68), BLUE, 0.09, Basis(Z_AXIS, r))
	for side: float in [-1.0, 1.0]:
		var x := 10.6 * side
		_box(Vector3(x, 0.55, 0), Vector3(5.4, 1.35, 5.8), IRON, 0.18)
		_box(Vector3(x, 1.4, 0), Vector3(4.65, 0.55, 5.3), ORANGE, 0.12)
		_box(Vector3(x, 2.4, 0), Vector3(3.85, 1.65, 4.5), BLUE, 0.14)
		_box(Vector3(x, 2.82, 0), Vector3(3.98, 0.34, 4.64), CREAM)
		_box(Vector3(x, 3.5, 0), Vector3(3.58, 0.44, 4.75), IRON, 0.08)
		# The upright pressure accumulators sit outboard of the open lane.
		var tank := Vector3(13.35 * side, 0, 0)
		_drum(tank + Vector3.UP * 3.9, 1.22, 7.8, BLUE, 0, 0, 14, Basis.IDENTITY)
		for y: float in [0.45, 1.9, 6.95, 7.62]:
			_drum(tank + Vector3.UP * y, 1.4, 0.44, ORANGE, 0, 0, 14, Basis.IDENTITY)
		_drum(tank + Vector3.UP * 8.13, 0.93, 0.73, LAMP, 1.25, 0.4, 12, Basis.IDENTITY)
		_drum(tank + Vector3.UP * 8.65, 1.12, 0.33, IRON, 0, 0, 12, Basis.IDENTITY)
		_drum(tank + Vector3.UP * 9.5, 0.48, 1.6, OXIDE, 0, 0, 10, Basis.IDENTITY)
		for face: float in [-1.0, 1.0]:
			var at := Vector3(x, 2.17, 2.58 * face)
			_drum(at, 1.05, 0.62, OXIDE)
			_drum(at + Z_AXIS * 0.3 * face, 0.78, 0.26, IRON)
			_drum(at + Z_AXIS * 0.5 * face, 0.5, 0.3, GOLD, 1.15)
	# The two clamps slide on the same crosshead.
	_box(Vector3.UP * 9.37, Vector3(13.5, 0.64, 2.65), IRON, 0.10)
	_box(Vector3.UP * 9.42, Vector3(12.95, 0.22, 2.78), OXIDE)
	_box(Vector3.UP * 11.3, Vector3(3.2, 2.2, 3.65), IRON, 0.16)
	_box(Vector3.UP * 12.45, Vector3(2.45, 0.85, 3.95), CREAM, 0.14)
	_box(Vector3.UP * 13.15, Vector3(1.65, 0.8, 3.4), ORANGE, 0.08)


func jaw() -> ArrayMesh:
	_build_jaw()
	return _finish()


func _build_jaw() -> void:
	# One half of the pressure vessel. The other is turned over about its axle.
	for row in [[0.06, 3.4, 3.8, IRON], [0.18, 3.18, 4.02, BLUE], [2.86, 3.13, 4.18, ORANGE],
			[1.76, 1.95, 4.25, CREAM], [3.26, 3.42, 3.92, TRIM]]:
		_arc(Vector3.ZERO, row[0], row[1], row[2], -1.56, 1.56, 20, row[3])
	for i in range(-3, 4):
		var r := i * 0.43
		_arc(Vector3.ZERO, 2.04, 2.69, 4.14, r - 0.165, r + 0.165, 3, GOLD, 1.0, 0.1 * i)
		_drum(Vector3(cos(r), sin(r), 0) * 3.02, 0.106, 4.3, CREAM, 0, 0, 6)
	_box(Vector3(0.14, 0, 0), Vector3(0.22, 5.9, 4.25), ORANGE)


func seal(shape: String) -> ArrayMesh:
	_build_seal(shape)
	return _finish()


func _build_seal(shape: String) -> void:
	_drum(Vector3.ZERO, 0.91, 0.13, IRON, 0.0, 0.0, 16)
	_arc(Vector3.ZERO, 0.82, 1.07, 0.24, 0, TAU, 24, IRON)
	_arc(Vector3.ZERO, 0.9, 1.01, 0.29, 0, TAU, 24, GOLD, 1.3)
	for i in 8:
		var r := TAU * i / 8.0
		var dir := Vector3(cos(r), sin(r), 0)
		_box(dir * 1.14, Vector3(0.33, 0.16, 0.2), CREAM, 0.02, Basis(Z_AXIS, r), 0.65, i * 0.125)
	match shape:
		"chevron":
			for side: float in [-1.0, 1.0]:
				_box(Vector3(side * 0.31, 0.0, 0.0), Vector3(0.98, 0.31, 0.37), PEARL, 0.04, Basis(Z_AXIS, -side * 0.76), 1.45)
		"radio":
			_drum(Vector3.ZERO, 0.15, 0.36, GLASS, 1.6, 0, 8)
			for r: float in [0.0, PI]:
				for radius: float in [0.31, 0.61]:
					_arc(Vector3.ZERO, radius, radius + 0.14, 0.36, r - 0.87, r + 0.87, 6, PEARL, 1.35)
		"cross":
			for r: float in [-PI / 4, PI / 4]:
				_box(Vector3.ZERO, Vector3(1.6, 0.32, 0.38), ORANGE, 0.04, Basis(Z_AXIS, r), 1.35)
		"star":
			for i in 3:
				_box(Vector3.ZERO, Vector3(1.48, 0.25, 0.44), PEARL, 0.04, Basis(Z_AXIS, PI * i / 3), 1.3)
		"ring":
			_arc(Vector3.ZERO, 0.36, 0.66, 0.4, 0, TAU, 16, GLASS, 1.45)
		_:
			_arc(Vector3.ZERO, 0.37, 0.83, 0.42, 0, TAU, 4, PEARL, 1.35)
			_drum(Vector3.ZERO, 0.23, 0.37, GLASS, 1.8, 0, 4)


func race() -> ArrayMesh:
	_build_race()
	return _finish()


func _build_race() -> void:
	# Flush channels point back to the pressure tower. The lamp relay runs into the lock.
	for side: float in [-1.0, 1.0]:
		var x := CHANNEL_X * side
		for run: Vector2 in [Vector2(1, 51), Vector2(-29, -1)]:
			var mid := (run.x + run.y) * 0.5
			var span := run.y - run.x
			_box(Vector3(x, 0, mid), Vector3(2.4, 0.13, span), IRON)
			_box(Vector3(x, 0.018, mid), Vector3(1.45, 0.14, span), BLUE)
			for lip: float in [-1.0, 1.0]:
				_box(Vector3(x + lip * 0.95, 0.085, mid), Vector3(0.19, 0.16, span), OXIDE)
			for i in int(span / 2.5):
				var z := run.x + 1.25 + 2.5 * i
				_box(Vector3(x, 0.09, z), Vector3(1.8, 0.1, 0.13), TRIM, 0.0)
				_box(Vector3(x, 0.108, z + 1.15), Vector3(0.38, 0.05, 1.62), LAMP, 0.0, Basis.IDENTITY, 1.45, -absf(z) / 12.5)
		for z: float in [-29, 51]:
			_box(Vector3(x, 0.086, z), Vector3(2.65, 0.32, 1.1), BLUE, 0.08)
			_box(Vector3(x, 0.24, z), Vector3(2.1, 0.12, 0.54), GOLD, 0.04)
		for z: float in [-26, -14, 12, 24, 36, 48]:
			var anchor := Vector3(x, 0, z)
			_box(anchor + Vector3.UP * 0.21, Vector3(2.66, 0.55, 1.85), IRON, 0.09)
			_box(anchor + Vector3.UP * 0.56, Vector3(2.23, 0.25, 1.4), ORANGE, 0.06)
			var post := anchor + Vector3(side * 0.6, 0.67, 0)
			_drum(post + Vector3.UP * 0.94, 0.39, 2, BLUE, 0, 0, 8, Basis.IDENTITY)
			_drum(post + Vector3.UP * 1.59, 0.58, 0.33, OXIDE, 0, 0, 8, Basis.IDENTITY)
			_drum(post + Vector3.UP * 2.14, 0.37, 0.83, LAMP, 1.3, -absf(z) / 12.5, 8, Basis.IDENTITY)
			_drum(post + Vector3.UP * 2.65, 0.51, 0.23, IRON, 0, 0, 8, Basis.IDENTITY)
			# Worn paired chevrons stop short of the player's silhouette.
			for i in 2:
				_box(Vector3(side * 5.5, 0.025, z + i * signf(z) * 1.02), Vector3(1.9, 0.042, 0.47),
					CREAM, 0.0, Basis(Vector3.UP, -0.54 * side * signf(z)), 0.32)
