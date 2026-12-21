extends "res://src/combat/salvage_cast.gd"

const BLUE := 11
const EDGE := 12
const HULL_GLOW := 0.12
const SPENT_GLASS := Color("182434")
const PAINT := {
	BLUE: Color("409eff"), EDGE: Color("a8f3ff"), IRON: Color("303357"), RUBBER: Color("100f1e"),
	BRASS: Color("ffce37"), OCHRE: Color("fc6920"), BONE: Color("fff5cd"), STEEL: Color("c8ebff"),
	GLASS: Color("ffea54"),
}


static func finish_rows() -> ImageTexture:
	var count := EDGE + 1
	var image := Image.create_empty(1, count, false, Image.FORMAT_RGBA8)
	for index in count:
		var rough := 0.48
		var metal := 0.08
		if index < FINISHES.size():
			rough = float(FINISHES[index].rough)
			metal = float(FINISHES[index].metal)
		elif index == BLUE:
			rough = 0.46
			metal = 0.10
		elif index == EDGE:
			rough = 0.34
			metal = 0.24
		image.set_pixel(0, index, Color(0.0, rough, metal, 1.0))
	return ImageTexture.create_from_image(image)


static func parts(steel: ShaderMaterial) -> Array:
	var ears: ArrayMesh = new()._dishes()
	var claws: ArrayMesh = new()._claws()
	var boot: ArrayMesh = new()._boot()
	for mesh in [ears, claws, boot]:
		mesh.surface_set_material(0, steel)
	return [
		{"name": "ChaserBody", "mesh": new()._hull(), "xform": Transform3D.IDENTITY, "body": 0},
		{"name": "ChaserFin", "mesh": ears, "xform": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.57, 0.08)), "body": -1},
		{"name": "ChaserClaws", "mesh": claws, "xform": Transform3D.IDENTITY, "body": -1, "boot": boot},
	]


func _hull() -> ArrayMesh:
	_cast([Vector2(-0.51, 0.29), Vector2(0.51, 0.29), Vector2(0.58, -0.24), Vector2(0.32, -0.61),
		Vector2(-0.32, -0.61), Vector2(-0.58, -0.24)], -0.76, 0.4, IRON, 0.15, RUBBER)
	_cast([Vector2(-0.43, 0.68), Vector2(0.43, 0.68), Vector2(0.51, 0.58), Vector2(0.46, -0.16),
		Vector2(-0.46, -0.16), Vector2(-0.51, 0.58)], -0.85, -0.34, OCHRE, 0.14, BRASS)
	_cast([Vector2(-0.34, 0.87), Vector2(0.34, 0.87), Vector2(0.64, 0.56), Vector2(0.69, 0.07),
		Vector2(0.39, -0.28), Vector2(-0.39, -0.28), Vector2(-0.69, 0.07), Vector2(-0.64, 0.56)],
		-0.47, 0.66, BLUE, 0.18, EDGE)
	_mask(true)
	return _mesh()


func _mask(frame: bool) -> void:
	_cast([Vector2(-0.61, 0.56), Vector2(0.61, 0.56), Vector2(0.56, 0.07), Vector2(0.26, -0.12),
		Vector2(-0.26, -0.12), Vector2(-0.56, 0.07)], 0.52, 0.73, RUBBER, 0.08, IRON)
	for side in [-1.0, 1.0]:
		_side = side
		_cast([Vector2(0.08, 0.34), Vector2(0.55, 0.48), Vector2(0.48, 0.1), Vector2(0.23, 0.06),
			Vector2(0.12, 0.15)], 0.7, 0.76, GLASS, 0.21, BRASS if frame else IRON)
		if frame:
			_cast(_ring(0.27, 0.234, 0.057, 0.119, 6), 0.75, 0.78, RUBBER)
		_cast(_ring(0.32, 0.29, 0.054, 0.046, 6), 0.755, 0.80, BONE)
		_cast([Vector2(0.025, 0.58), Vector2(0.57, 0.74), Vector2(0.62, 0.49), Vector2(0.09, 0.31)],
			0.43, 0.76, BLUE, 0.19, EDGE)
		_cast([Vector2(0.04, 0.01), Vector2(0.48, 0.1), Vector2(0.41, -0.16), Vector2(0.18, -0.23)],
			0.56, 0.84, STEEL, 0.23, BONE)
		_cast([Vector2(0.035, -0.13), Vector2(0.18, -0.15), Vector2(0.135, -0.405), Vector2(0.02, -0.37)],
			0.69, 0.84, BONE, 0.12, STEEL)
		_cast([Vector2(0.38, 0.04), Vector2(0.78, 0.22), Vector2(0.73, 0.08), Vector2(0.4, -0.06)],
			0.46, 0.59, BRASS)
		if frame:
			_cast([Vector2(0.2, 0.7), Vector2(0.35, 0.7), Vector2(0.33, -0.26), Vector2(0.22, -0.26)],
				-0.88, -0.38, IRON)
	_side = 1.0
	_cast([Vector2(-0.25, 0.14), Vector2(0.25, 0.14), Vector2(0.22, -0.06), Vector2(0.0, -0.21),
		Vector2(-0.22, -0.06)], 0.7, 0.96, BLUE, 0.25, EDGE)
	_cast([Vector2(-0.16, 0.08), Vector2(0.16, 0.08), Vector2(0.12, -0.055), Vector2(0.0, -0.14),
		Vector2(-0.12, -0.055)], 0.91, 0.98, RUBBER, 0.27, IRON)


func _dishes() -> ArrayMesh:
	for side in [-1.0, 1.0]:
		_dish(side)
	return _mesh()


func _dish(side: float) -> void:
	_side = side
	_cast(_ring(0.615, 0.34, 0.363, 0.416, 10), -0.12, 0.27, BLUE, 0.2, EDGE)
	_cast(_ring(0.615, 0.34, 0.306, 0.348, 10), 0.26, 0.285, IRON, 0.16, BRASS)
	_cast(_ring(0.615, 0.34, 0.225, 0.255, 8), 0.28, 0.325, RUBBER, 0.29, OCHRE)
	_cast(_ring(0.576, 0.31, 0.091, 0.107, 6), 0.31, 0.37, BRASS, 0.27, BONE)


# Cut the same visor, cheek plates, teeth and antenna dishes free of their
# mountings. A centred axle lets each piece turn about its own mass.
static func wreck_piece(piece: String) -> ArrayMesh:
	return new()._cut(piece)


func _cut(piece: String) -> ArrayMesh:
	if piece == "RatFace":
		_mask(false)
		# The live glass carries full emission in vertex alpha. Cut the power
		# on this piece only, retaining the cut of the lenses and cheek plates.
		var dark := Color(SPENT_GLASS.srgb_to_linear(), 0.0)
		for i in _colors.size():
			if _colors[i].a == 1.0:
				_colors[i] = dark
	else:
		_dish(1.0 if piece == "LeftEar" else -1.0)
	var bounds := AABB(_points[0], Vector3.ZERO)
	for point: Vector3 in _points:
		bounds = bounds.expand(point)
	var offset := bounds.get_center()
	for i in _points.size():
		_points[i] -= offset
	return _mesh()


func _claws() -> ArrayMesh:
	_cast([Vector2(-0.24, 0.22), Vector2(0.24, 0.22), Vector2(0.29, -0.36), Vector2(-0.29, -0.36)],
		-0.58, 0.03, IRON, 0.18, STEEL)
	for height in [-0.21, -0.04, 0.13]:
		_cast(_ring(0.0, height, 0.31, 0.084), -0.56, 0.12, OCHRE, 0.18, BRASS)
	_cast(_ring(0.0, -0.43, 0.61, 0.31), -0.42, 0.41, RUBBER, 0.22, IRON)
	# Fold the cable up the back so its cap stays inside the one-metre contact radius.
	_side = 1.0
	_cast(_ring(0.0, -0.42, 0.13, 0.13, 6), -0.89, -0.34, IRON)
	_cast(_ring(0.0, -0.42, 0.15, 0.15, 6), -0.90, -0.73, BRASS)
	var cable := _points.size()
	_cast(_ring(0.0, -0.42, 0.082, 0.082, 6), -1.53, -0.86, STEEL)
	_cast(_ring(0.0, -0.42, 0.115, 0.115, 6), -1.62, -1.40, OCHRE, 0.18, BRASS)
	var joint := Vector3(0.0, -0.42, 0.86)
	var bend := Basis(Vector3.RIGHT, -PI * 0.5)
	for index in range(cable, _points.size()):
		_points[index] = joint + bend * (_points[index] - joint)
		_normals[index] = bend * _normals[index]
	var shoulders := _points.size()
	for side in [-1.0, 1.0]:
		_side = side
		_cast([Vector2(0.44, -0.08), Vector2(0.88, -0.19), Vector2(0.8, -0.65),
			Vector2(0.47, -0.58)], -0.35, 0.34, BLUE, 0.26, EDGE)
		_cast(_ring(0.685, -0.46, 0.185, 0.235, 7), -0.15, 0.45, IRON, 0.17, BRASS)
		_cast([Vector2(0.56, -0.44), Vector2(0.79, -0.5), Vector2(0.62, -0.82),
			Vector2(0.49, -0.68)], 0.26, 0.54, STEEL, 0.18, BONE)
	return _mesh(PackedInt32Array(), PackedFloat32Array(), {
		"ReachLeft": _reach(shoulders, -1.0), "ReachRight": _reach(shoulders, 1.0)})


func _reach(shoulders: int, lead: float) -> Array:
	var points := _points.duplicate()
	var normals := _normals.duplicate()
	for index in range(shoulders, points.size()):
		var side := signf(points[index].x)
		var direction := side * lead
		var pivot := Vector3(0.61 * side, -0.12, 0.0)
		var swing := Basis(Vector3.RIGHT, 1.08 * direction)
		points[index] = pivot + swing * (points[index] - pivot) + Vector3(0.23 * side, 0.22 * direction, -0.22 * direction)
		normals[index] = swing * normals[index]
	return _expression(points, normals)


func _boot() -> ArrayMesh:
	_cast([Vector2(-0.155, 1.15), Vector2(0.155, 1.15), Vector2(0.13, 0.15), Vector2(-0.13, 0.15)],
		-0.13, 0.12, RUBBER, 0.16, STEEL)
	_cast(_ring(0.0, 0.66, 0.197, 0.2, 6), -0.21, 0.21, IRON, 0.24, BRASS)
	_cast([Vector2(-0.18, 0.5), Vector2(0.18, 0.5), Vector2(0.27, 0.15), Vector2(0.22, 0.015),
		Vector2(-0.22, 0.015), Vector2(-0.27, 0.15)], -0.31, 0.43, BLUE, 0.22, EDGE)
	_cast([Vector2(-0.26, 0.16), Vector2(0.26, 0.16), Vector2(0.22, 0.0), Vector2(-0.22, 0.0)],
		-0.33, 0.49, IRON, 0.12, BRASS)
	for toe in [-0.12, 0.12]:
		_cast([Vector2(toe - 0.08, 0.26), Vector2(toe + 0.08, 0.26), Vector2(toe + 0.09, 0.015),
			Vector2(toe - 0.09, 0.015)], 0.33, 0.56, BONE, 0.24, STEEL)
	return _mesh()


func _face(points: PackedVector3Array, paint: int) -> void:
	var start := _points.size()
	super(points, paint)
	var color: Color = PAINT[paint].srgb_to_linear()
	color.a = 1.0 if paint == GLASS else (HULL_GLOW if paint == BLUE else 0.0)
	for index in range(start, _points.size()):
		_points[index] *= Vector3(-1.0, 1.0, -1.0)
		_normals[index] *= Vector3(-1.0, 1.0, -1.0)
		var value := 1.0 if paint == GLASS else clampf(0.42 + 2.2 * _uvs[index].x, 0.45, 1.35)
		_colors[index] = Color(color * value, color.a)
