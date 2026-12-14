extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_layout.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")

const PETROL := Color("206168")
const OXIDE := Color("a34c2d")
const BONE := Color("e7d8ae")
const STEEL := Color("334252")
const JADE := Color("4aba93")
const CROWN := 18.2
const BURIAL := 0.14
const OPTIC_SPAN := 16
const FACE_ARC := 9

const PLATES := [
	[-37, 0, 0.42, 0, OXIDE], [-34, 0.52, 0.47, 0, PETROL], [-30, 2.9, 0.59, 1, PETROL],
	[-26, 6.8, 0.71, 2, BRASS], [-25, 7.8, 0.74, 2, INK], [-24, 8.8, 0.77, 2, STEEL],
	[-22, 10.8, 0.81, 2, INK], [-21, 11.8, 0.83, 2, STEEL], [-19, 13.8, 0.87, 2, INK],
	[-18, 14.76, 0.9, 1.8, OXIDE], [-17.4, 15.3, 0.91, 1.7, BONE], [-14, 17.3, 0.98, 1, BONE],
	[-11, 18, 1, 0.3, STEEL], [-10.6, 18.05, 1, 0.25, BRASS], [-9, CROWN, 1, 0, PETROL],
	[-8, CROWN, 1, 0, INK], [-7.7, CROWN, 1, 0, PETROL], [7.7, CROWN, 1, 0, INK],
	[8, CROWN, 1, 0, PETROL], [9, CROWN, 1, 0, BRASS], [10.6, 18.08, 1, 0.4, STEEL],
	[11, 18, 1, 0.5, BONE], [14, 16.86, 0.98, 1.2, BONE], [17, 14.42, 0.92, 2.6, OXIDE],
	[18, 13.3, 0.89, 3.2, INK], [19, 12.2, 0.87, 3.8, STEEL], [21, 10.1, 0.81, 5, INK],
	[22, 9.3, 0.78, 5.6, OXIDE], [23, 8.78, 0.75, 6.2, PETROL], [26, 8.4, 0.68, 7.8, PETROL],
	[29, 9.25, 0.62, 9, BRASS], [30, 9.35, 0.6, 9.5, STEEL], [31, 9.28, 0.58, 10, PETROL],
	[34, 7.77, 0.53, 11, PETROL], [39, 2.1, 0.41, 12, OXIDE], [42, 0.39, 0.36, 12, STEEL],
	[45, 0, 0.31, 12, INK],
]
const ARCH := [
	[-23, 0], [-21, 0.034], [-17, 0.194], [-11, 0.53], [-7, 0.754], [-4, 0.91],
	[0, 1], [2, 0.98], [4, 0.916], [5.5, 0.844], [16.5, 0.184], [18, 0.108], [21, 0.024], [23, 0],
]


func build(root: Node3D, pen: Transform3D) -> void:
	var wreck := StaticBody3D.new()
	wreck.name = "SleepingEngine"
	wreck.transform = pen.translated_local(Layout.WRECK_FROM_PEN)
	wreck.collision_layer = 0
	wreck.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	wreck.collision_mask = 0
	root.add_child(wreck)
	_begin()
	for span in PLATES.size() - 1:
		var paintwork: Color = PLATES[span][4]
		for arc in ARCH.size() - 1:
			var rear_left := _point(span, arc)
			var rear_right := _point(span + 1, arc)
			var front_right := _point(span + 1, arc + 1)
			var front_left := _point(span, arc + 1)
			var colour := _finish_plate(paintwork, span, arc)
			_panel(rear_left, rear_right, front_right, front_left, colour, colour.darkened(0.09))
	var shell := _mount(wreck, "RollableShell", _finish(), false)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(shell.mesh.get_faces())
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wreck.add_child(collision)
	_begin()
	_optic()
	for span in PLATES.size() - 1:
		if PLATES[span][4] == BONE:
			_louvres(span)
		elif PLATES[span + 1][0] - PLATES[span][0] > 2:
			_wear(span)
	for seam in [5, 7, 12, 16, 18, 25, 29, 33]:
		_overgrowth(seam)
	_mount(wreck, "Salvage", _finish())


func _point(span: int, arc: int) -> Vector3:
	var plate: Array = PLATES[span]
	var profile: Array = ARCH[arc]
	return Vector3(plate[0], plate[1] * profile[1] - BURIAL, plate[2] * profile[0] + plate[3])


func _finish_plate(base: Color, span: int, arc: int) -> Color:
	if arc == 0 or arc == ARCH.size() - 2:
		return LEATHER
	if arc == 1 or arc == ARCH.size() - 3:
		return OXIDE if span % 4 else STEEL
	if arc == 2 or arc == ARCH.size() - 4:
		return INK if span % 3 else PETROL
	if arc == 8 and base == PETROL:
		return JADE
	if arc == 5 and base != INK:
		return base.darkened(0.26)
	return base.lightened(0.045 * ((span * 19 + arc * 7) % 3))


func _skin(span: int, arc: int, across: float, down: float) -> Vector3:
	var rear := _point(span, arc)
	var front := _point(span + 1, arc + 1)
	if across > down:
		return rear * (1.0 - across) + _point(span + 1, arc) * (across - down) + front * down
	return rear * (1.0 - down) + _point(span, arc + 1) * (down - across) + front * across


func _louvres(span: int) -> void:
	var lift := Vector3.UP * 0.09
	for slot in 6:
		var start := 0.11 + slot * 0.105
		var left := _skin(span, FACE_ARC, 0.13, start) + lift
		var right := _skin(span, FACE_ARC, 0.87, start) + lift
		var lip := _skin(span, FACE_ARC, 0.87, start + 0.07) + lift
		var sill := _skin(span, FACE_ARC, 0.13, start + 0.07) + lift
		_panel(left, right, lip, sill, INK, STEEL)
		_panel(lip, sill, sill + lift * 1.7, lip + lift * 1.7, OXIDE, BRASS)
	for edge: float in [0.16, 0.84]:
		var bolt := _skin(span, FACE_ARC, edge, 0.87)
		_oval(bolt, Vector3(0.22, 0.22, 0.22), STEEL, 6)
	_wear(span)


func _wear(span: int) -> void:
	var lift := Vector3.UP * 0.05
	var offset := 0.12 / float(PLATES[span + 1][0] - PLATES[span][0])
	for arc in range(4, 12):
		var start := _point(span, arc) + lift
		var end := _point(span, arc + 1) + lift
		_panel(start, end, _skin(span, arc, offset, 1) + lift, _skin(span, arc, offset, 0) + lift, INK, LEATHER)
		for chip in 5:
			var along := fposmod(span * 0.734 + arc * 0.177 + chip * 0.412, 0.92)
			var width := offset * (0.85 + 3.5 * absf(sin(span + chip * 1.19)))
			var root := start.lerp(end, along)
			var tip := _skin(span, arc, width, along + 0.05) + lift
			_panel(root, start.lerp(end, along + 0.08), tip, tip, OXIDE, STEEL)


func _optic() -> void:
	var top := _skin(OPTIC_SPAN, FACE_ARC, 0.5, 0.0)
	var bottom := _skin(OPTIC_SPAN, FACE_ARC, 0.5, 1.0)
	var centre := top.lerp(bottom, 0.5)
	var face := Basis(Vector3.RIGHT, atan2(top.y - bottom.y, bottom.z - top.z))
	_turned(centre, face, [[-0.1, 7.38, INK], [0.07, 7.28, INK], [0.19, 7.08, STEEL],
		[0.23, 6.75, BONE], [0.26, 6.52, CREAM], [0.2, 6.48, OXIDE], [0.2, 5.61, OXIDE],
		[0.28, 5.46, BRASS], [0.3, 5.3, BRASS], [0.08, 5.14, INK], [0.06, 4.14, INK],
		[0.15, 3.94, STEEL], [0.21, 3.82, PETROL], [0.22, 3.57, ENAMEL], [0.24, 3.32, INK],
		[0.32, 2.5, INK], [0.38, 1.95, ENAMEL], [0.48, 1.23, Color("adffe1")], [0.51, 0, CREAM]], 40)
	for index in 24:
		var radial := face * Basis(Vector3.UP, TAU * index / 24.0)
		if index % 2 == 0:
			_turned(centre + radial.x * 6.07, face, [[0.18, 0.28, INK], [0.29, 0.24, STEEL], [0.3, 0, BONE]], 6)
		var start := centre + face.y * 0.1 + radial.x * 4.24
		var end := start + radial.x * 0.82 + radial.z * 0.25
		_panel(start, start + radial.z * 0.46, end + radial.z * 0.61, end, STEEL, PETROL)
	_turned(centre - face.x * 1.19 - face.z * 1.35, face, [[0.43, 0.48, CREAM], [0.46, 0, Color.WHITE]], 9)


func _overgrowth(seam: int) -> void:
	var last := 9 + seam % 4
	for arc in range(5, last + 1):
		var anchor := _point(seam, arc)
		var next := _point(seam, arc + 1)
		var width := Vector3.RIGHT * 0.25
		var lift := Vector3.UP * 0.13
		_panel(anchor - width + lift, anchor + width + lift, next + width + lift, next - width + lift, LEAVES[2], INK)
		var density := 4 if arc < 9 else 13
		for index in density:
			var angle := (arc * density + index + seam) * 2.4
			var start := anchor.lerp(next, float(index) / density) + lift
			var length := 1.61 + sin(angle * 1.63)
			var reach := Vector3(cos(angle), 0, sin(angle) + 1.0) * length
			_leaf(start, reach, length * (1.36 if arc < 9 else 0.23), 0.48 * length, LEAVES[(seam + index) % LEAVES.size()])
