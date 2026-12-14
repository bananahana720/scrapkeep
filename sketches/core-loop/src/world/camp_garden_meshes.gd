extends RefCounted

const INK := Color("182033")
const LEATHER := Color("5d3430")
const BRASS := Color("ffb53d")
const CREAM := Color("fff3cb")
const ENAMEL := Color("21c5b5")
const SHOULDER := Vector3(0.38, 0.89, 0.12)
const AXLE := Vector3(0.0, 4.8, 0.65)
const LEAVES := [Color("188353"), Color("59ad3e"), Color("127269"), Color("97c444")]

var _tool := SurfaceTool.new()


func _begin() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_smooth_group(-1)


func _finish() -> ArrayMesh:
	_tool.generate_normals()
	_tool.index()
	return _tool.commit()


func _vertex(point: Vector3, ink: Color) -> void:
	_tool.set_color(ink)
	_tool.add_vertex(point)


func _panel(bottom_left: Vector3, bottom_right: Vector3, top_right: Vector3, top_left: Vector3, lower: Color, upper: Color) -> void:
	if bottom_left != bottom_right:
		_vertex(bottom_left, lower)
		_vertex(bottom_right, lower)
		_vertex(top_right, upper)
	if top_left != top_right:
		_vertex(bottom_left, lower)
		_vertex(top_right, upper)
		_vertex(top_left, upper)


func _turned(at: Vector3, axes: Basis, rings: Array, sides: int) -> void:
	var last := PackedVector3Array()
	var previous := INK
	for ring: Array in rings:
		var points := PackedVector3Array()
		for edge in sides:
			var angle := TAU * edge / sides
			points.append(at + axes * Vector3(cos(angle) * ring[1], ring[0], sin(angle) * ring[1]))
		if not last.is_empty():
			for edge in sides:
				var next := (edge + 1) % sides
				_panel(last[edge], last[next], points[next], points[edge], previous, ring[2])
		last = points
		previous = ring[2]


func _oval(at: Vector3, radii: Vector3, ink: Color, sides := 7, lean := 0.0) -> void:
	var axes := Basis(Vector3.BACK, lean) * Basis.from_scale(radii)
	_turned(at, axes, [[-1, 0, ink.darkened(0.28)], [-0.52, 0.86, ink.darkened(0.14)],
		[0.24, 1, ink], [0.8, 0.64, ink], [1, 0, ink.lightened(0.12)]], sides)


func _leaf(base: Vector3, reach: Vector3, height: float, width: float, ink: Color) -> void:
	var side := reach.cross(Vector3.UP).normalized() * width
	var belly := base + reach * 0.41 + Vector3.UP * height * 0.77
	var fold := belly + Vector3.UP * width * 0.37
	var bend := base + reach * 0.76 + Vector3.UP * height * 0.91
	var tip := base + reach + Vector3.UP * height * 0.73
	var root := Color("052f36")
	var half := side * 0.61
	_panel(base, base, fold, belly - side, root, ink.darkened(0.18))
	_panel(base, base, belly + side, fold, root, ink.darkened(0.4))
	_panel(belly - side, fold, bend, bend - half, ink.darkened(0.18), ink)
	_panel(fold, belly + side, bend + half, bend, ink.darkened(0.4), ink.darkened(0.19))
	_panel(bend - half, bend + half, tip, tip, ink, ink.lightened(0.15))


func bed() -> ArrayMesh:
	_begin()
	for tuft in 23:
		var angle := tuft * 2.4
		var radius := sqrt(tuft / 23.0)
		var base := Vector3(2.85 * cos(angle) * radius, -0.08, 1.55 * sin(angle) * radius)
		var height := 1.41 - radius + 0.24 * sin(tuft * 17.0)
		for blade in 6:
			var bearing := angle + blade * 2.4
			var outward := Vector3(cos(bearing), 0, sin(bearing))
			_leaf(base, outward * (0.55 + blade * 0.16), height * (1.45 - blade * 0.19), 0.28, LEAVES[(blade + tuft) % LEAVES.size()])
		if tuft % 3 == 1:
			var flower := base + Vector3.UP * (height * 1.36 + 0.14)
			_turned(base, Basis.IDENTITY, [[0, 0.055, INK], [flower.y - base.y, 0.04, LEAVES[1]]], 4)
			var petals := CREAM if tuft % 4 == 0 else Color("ed1043")
			for petal in 6:
				var rotation := Basis(Vector3.UP, TAU * petal / 6.0)
				var centre := flower + rotation.z * 0.25
				_panel(flower, flower, centre + rotation.x * 0.17, centre - rotation.x * 0.17, BRASS, petals)
				var lip := centre + rotation.z * 0.15 + Vector3.UP * 0.16
				_panel(centre - rotation.x * 0.17, centre + rotation.x * 0.17, lip + rotation.x * 0.08, lip - rotation.x * 0.08, petals, petals.lightened(0.3))
			_turned(flower, Basis.IDENTITY, [[0, 0.19, LEATHER], [0.18, 0.13, BRASS], [0.21, 0, CREAM]], 6)
	return _finish()


func stem() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.1, 0.31, INK], [1.35, 0.19, Color("226550")],
		[3.1, 0.12, Color("76b044")], [4.45, 0.11, ENAMEL], [4.48, 0.19, LEATHER], [4.89, 0.22, BRASS]], 7)
	for blade in 7:
		var angle := blade * 2.4
		var reach := Vector3(cos(angle), 0.0, sin(angle)) * (2.1 - blade * 0.13)
		_leaf(Vector3.UP * (blade * 0.33), reach, 1.97 - blade * 0.12, 0.53 - blade * 0.024, LEAVES[blade % LEAVES.size()])
	_turned(AXLE, Basis(Vector3.RIGHT, PI / 2), [[-1.2, 0, INK], [-0.92, 0.36, LEATHER],
		[-0.86, 0.39, BRASS], [-0.37, 0.39, ENAMEL], [-0.33, 0.27, INK], [0, 0.27, INK]], 10)
	return _finish()


func fan_guard() -> ArrayMesh:
	_begin()
	var copper := Color("bd6334")
	var oxide := Color("1e6c72")
	var face := Basis(Vector3.RIGHT, PI / 2)
	_turned(Vector3.ZERO, face, [[-0.62, 2.24, INK], [-0.62, 2.51, copper], [-0.54, 2.59, oxide],
		[-0.06, 2.59, oxide], [-0.05, 2.63, INK], [0.12, 2.63, INK], [0.16, 2.56, copper],
		[0.16, 2.4, oxide], [0.14, 2.36, CREAM], [0.14, 2.29, CREAM], [0.09, 2.24, INK], [-0.62, 2.24, INK]], 32)
	for spoke in 8:
		var axes := Basis(Vector3.BACK, TAU * spoke / 8.0)
		_turned(axes.y * 2.48, face, [[0.14, 0.083, INK], [0.22, 0.076, BRASS], [0.22, 0, BRASS]], 6)
		if spoke % 2 == 1:
			_turned(Vector3.FORWARD * 0.43, axes, [[0.24, 0.13, INK], [2.3, 0.09, LEATHER]], 5)
	return _finish()


func rotor() -> ArrayMesh:
	_begin()
	for blade in 9:
		var rotation := Basis(Vector3.BACK, TAU * blade / 9.0)
		var paint := Color("da401a") if blade % 3 == 0 else Color("f2951c")
		var rim := [Vector3(-0.12, 0.38, 0), Vector3(0.11, 0.38, 0.03)]
		for row: Array in [[0.77, 0.17, 0.04, LEATHER], [1.63, 0.41, 0.28, paint],
			[1.79, 0.4, 0.33, CREAM], [2.0, 0.27, 0.43, paint], [2.13, 0, 0.49, paint]]:
			var left := Vector3(row[2] - row[1], row[0], -row[1] * 0.38)
			var right := Vector3(row[2] + row[1], row[0], row[1] * 0.38)
			_panel(rotation * rim[1], rotation * rim[0], rotation * left, rotation * right, row[3], row[3].lightened(0.13))
			rim = [left, right]
	_turned(Vector3.ZERO, Basis(Vector3.RIGHT, PI / 2), [[-0.15, 0, INK], [-0.14, 0.58, LEATHER],
		[0.13, 0.61, INK], [0.19, 0.58, BRASS], [0.2, 0.5, BRASS], [0.21, 0.49, INK],
		[0.23, 0.27, INK], [0.31, 0.24, ENAMEL], [0.38, 0, CREAM]], 14)
	return _finish()


func tender(floppy: bool) -> ArrayMesh:
	_begin()
	var fur := Color("925148") if floppy else Color("414663")
	var scarf := Color("ff4455") if floppy else ENAMEL
	var coat := Color("188b89") if floppy else Color("ef841d")
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.23 * side, 0.17, 0.09), Vector3(0.24, 0.18, 0.35), INK)
		var ear := Vector3(0.28 * side, 1.76, -0.06)
		var tilt := -side * (1.04 if floppy and side < 0.0 else 0.23)
		var axes := Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3(1, 1, 0.62))
		_turned(ear, axes, [[0, 0.09, fur], [0.51, 0.2, fur], [0.69, 0.19, CREAM],
			[0.77, 0.17, CREAM], [0.82, 0.16, fur], [0.98, 0, fur]], 7)
		_oval(ear + axes.y * 0.46 + Vector3.BACK * 0.08, Vector3(0.115, 0.36, 0.063), Color("ff866b"), 6, tilt)
	_turned(Vector3.ZERO, Basis.from_scale(Vector3(1, 1, 0.87)), [[0.19, 0.31, INK], [0.37, 0.46, coat],
		[0.57, 0.47, coat], [0.6, 0.48, LEATHER], [0.74, 0.46, INK], [0.75, 0.45, coat], [1.1, 0.33, coat]], 10)
	_oval(Vector3(0, 0.41, -0.44), Vector3(0.23, 0.22, 0.23), CREAM)
	_oval(Vector3(0, 0.83, -0.4), Vector3(0.41, 0.32, 0.23), LEATHER)
	_oval(Vector3(0, 0.89, -0.57), Vector3(0.28, 0.1, 0.08), BRASS)
	_oval(Vector3(-0.42, 0.77, 0.22), Vector3(0.16, 0.29, 0.19), coat, 6, -0.37)
	_oval(Vector3(-0.47, 0.62, 0.39), Vector3(0.17, 0.16, 0.19), INK)
	_oval(Vector3(0, 1.07, 0), Vector3(0.54, 0.17, 0.54), scarf, 10)
	_oval(Vector3(-0.19, 0.96, 0.4), Vector3(0.13, 0.32, 0.09), scarf, 6, -0.54)
	_oval(Vector3(0, 1.56, 0), Vector3(0.65, 0.54, 0.52), fur, 12)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.15 * side, 1.39, 0.41), Vector3(0.235, 0.17, 0.18), CREAM)
		_oval(Vector3(0.28 * side, 1.64, 0.435), Vector3(0.14, 0.18, 0.085), INK)
		_oval(Vector3(0.26 * side, 1.71, 0.51), Vector3(0.053, 0.057, 0.037), Color.WHITE, 5)
		_oval(Vector3(0.24 * side, 1.98, 0.28), Vector3(0.225, 0.19, 0.12), BRASS, 8)
		_oval(Vector3(0.24 * side, 1.99, 0.34), Vector3(0.18, 0.15, 0.1), INK, 8)
		_oval(Vector3(0.24 * side, 2.02, 0.41), Vector3(0.11, 0.076, 0.055), ENAMEL)
	_oval(Vector3(0, 1.48, 0.59), Vector3(0.104, 0.07, 0.05), INK, 5)
	return _finish()


func mitten() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.09, 0.11, LEATHER], [0.03, 0.19, BRASS],
		[0.31, 0.15, BRASS], [0.33, 0.17, CREAM], [0.4, 0.17, CREAM]], 7)
	_oval(Vector3(0, 0.51, 0), Vector3(0.18, 0.21, 0.15), INK)
	_oval(Vector3(-0.15, 0.49, 0.03), Vector3(0.09, 0.14, 0.09), LEATHER, 6, 0.48)
	return _finish()
