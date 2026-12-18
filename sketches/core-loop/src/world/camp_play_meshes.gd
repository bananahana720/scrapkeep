extends "res://src/world/camp_salvage_mesh.gd"

const RUST := Color("e34921")
const GOLD := Color("ffce33")
const SKY := Color("82f5ff")
const GLAZE := Color("078dba")
const BERRY := Color("d91f43")
const FUR := Color("824335")
const SEAT := 2.35
const AXLE_HEIGHT := 0.94
const WATER := 0.82
enum Trick { FLIP, SPIN, MANUAL, SEESAW }
const RIDERS := [
	{"trick": Trick.FLIP, "fur": Color("7685a3"), "scarf": GOLD, "size": 1.02, "period": 1.72, "delay": 0.2, "lift": 1.56},
	{"trick": Trick.SPIN, "fur": CREAM, "scarf": BERRY, "size": 0.85, "period": 2.09, "delay": 0.73, "lift": 2.13},
	{"trick": Trick.MANUAL, "fur": RUST, "scarf": ENAMEL, "size": 0.93, "period": 1.42, "delay": 0.06, "lift": 0.8},
]


func _eyes(at: Vector3, width: float) -> void:
	for side: float in [-1.0, 1.0]:
		var eye := at + Vector3.RIGHT * side * width
		_oval(eye, Vector3(0.096, 0.143, 0.083), INK, 6)
		_oval(eye + Vector3(-0.02, 0.044, 0.066), Vector3.ONE * 0.038, Color.WHITE, 5)


func duck(adult: bool) -> ArrayMesh:
	_begin()
	var feathers := CREAM if adult else GOLD
	var face := Vector3(0, 1.55 if adult else 0.92, 0.29)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.21 * side, 0.1, 0.12), Vector3(0.19, 0.095, 0.31), RUST, 6)
		_oval(Vector3(0.41 * side, 0.57, -0.12), Vector3(0.15, 0.24, 0.45), ENAMEL if adult else BRASS, 7, -side * 0.29)
	_oval(Vector3(0, 0.5, -0.06), Vector3(0.49, 0.43, 0.65), feathers, 9)
	_oval(Vector3(0, 0.7, -0.59), Vector3(0.23, 0.18, 0.3), feathers, 6)
	if adult:
		_turned(Vector3(0, 0, 0.25), Basis.IDENTITY, [[0.6, 0.36, CREAM], [1, 0.24, CREAM],
			[1.03, 0.34, BERRY], [1.2, 0.31, BERRY], [1.21, 0.2, CREAM], [1.56, 0.23, CREAM]], 8)
		_oval(Vector3(-0.19, 0.91, 0.51), Vector3(0.13, 0.31, 0.12), BERRY, 6, -0.55)
		_oval(face + Vector3(0, 0.31, -0.05), Vector3(0.46, 0.21, 0.45), GLAZE, 9)
		_oval(face + Vector3(0, 0.26, 0.38), Vector3(0.4, 0.065, 0.28), INK, 7)
	else:
		_oval(face + Vector3(0.06, 0.39, 0), Vector3(0.13, 0.18, 0.085), BRASS, 5, -0.54)
	_oval(face, Vector3(0.47, 0.43, 0.44), feathers, 9)
	_eyes(face + Vector3(0, 0.03, 0.365), 0.223)
	_oval(face + Vector3(0, -0.1, 0.48), Vector3(0.27, 0.112, 0.29), RUST, 8)
	return _finish()


func deck() -> ArrayMesh:
	_begin()
	_oval(Vector3(0, 0.35, 0.08), Vector3(0.59, 0.13, 1.09), BERRY, 9)
	_oval(Vector3(0, 0.25, 0.08), Vector3(0.31, 0.06, 0.81), GOLD, 7)
	for end: float in [-0.59, 0.62]:
		_turned(Vector3(0, 0.22, end), Basis(Vector3.BACK, PI / 2), [[-0.54, 0, GOLD], [-0.53, 0.12, BRASS],
			[-0.51, 0.22, INK], [0.51, 0.22, INK], [0.53, 0.12, BRASS], [0.54, 0, GOLD]], 8)
	return _finish()


func boot() -> ArrayMesh:
	_begin()
	_oval(Vector3(0, 0.21, 0.09), Vector3(0.235, 0.24, 0.36), INK)
	_oval(Vector3(0, 0.06, 0.1), Vector3(0.232, 0.059, 0.36), BRASS)
	return _finish()


func trouser() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0, 0.153, INK], [0.31, 0.174, ENAMEL], [0.37, 0.17, INK], [1, 0.205, INK]], 7)
	return _finish()


func rider(parent: Node3D, row: Dictionary) -> MeshInstance3D:
	return _mount(parent, "Rider" + str(row.trick), cub(row.trick, row.fur, row.scarf), false)


func streamers(racer: MeshInstance3D, row: Dictionary) -> MeshInstance3D:
	_begin()
	for side: float in [-1.0, 1.0]:
		var edge := Vector3(0.13 * side, 0, 0)
		var hem := Vector3(0.17, 0.046 * side, 0)
		for strip in 6:
			var length := 0.38 if strip < 4 else 0.19
			var tip := edge + Vector3(side * 0.106, 0.14 * sin(strip * 1.25 + side), -length * (1.0 + side * 0.16))
			var dye: Color = CREAM if strip == 4 else row.scarf
			_panel(edge - hem, edge + hem, tip + hem, tip - hem, dye, dye.lightened(0.14))
			edge = tip
	var silk := _mount(racer, "Streamers", _finish())
	silk.position = Vector3(0, 1.03, -0.41)
	silk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return silk


func cub(trick := Trick.SEESAW, fur := RUST, scarf := ENAMEL) -> ArrayMesh:
	_begin()
	var trim := INK if trick == Trick.FLIP or trick == Trick.SPIN else CREAM
	var tail := Basis(Vector3.RIGHT, -0.98) * Basis.from_scale(Vector3(1, 1, 0.91))
	if trick == Trick.SPIN:
		_oval(Vector3(0, 0.53, -0.58), Vector3.ONE * 0.34, CREAM)
	else:
		_turned(Vector3(0, 0.35, -0.26), tail, [[0, 0.19, fur], [0.37, 0.34, fur], [0.4, 0.35, trim],
			[0.66, 0.38, trim], [0.7, 0.39, fur], [1, 0.36, fur], [1.05, 0.36, trim], [1.3, 0.27, trim],
			[1.35, 0.26, fur], [1.52, 0, fur]], 8)
	_oval(Vector3(0, 0.65, 0), Vector3(0.52, 0.59, 0.47), INK, 9)
	_oval(Vector3(0, 0.69, 0.32), Vector3(0.34, 0.38, 0.2), fur, 7)
	_oval(Vector3(0, 1.03, 0.04), Vector3(0.61, 0.172, 0.56), scarf, 9)
	var head := Vector3(0, 1.52, 0.12)
	_oval(head, Vector3(0.78, 0.61, 0.61), fur, 11)
	if trick == Trick.FLIP:
		_oval(head + Vector3.UP * 0.39, Vector3(0.78, 0.45, 0.64), GOLD, 10)
		_oval(head + Vector3(0, 0.31, 0.53), Vector3(0.73, 0.073, 0.45), BERRY, 9)
	elif trick == Trick.MANUAL:
		_oval(head + Vector3.UP * 0.39, Vector3(0.735, 0.43, 0.63), GLAZE, 10)
		_oval(head + Vector3.UP * 0.88, Vector3.ONE * 0.28, ENAMEL)
	for side: float in [-1.0, 1.0]:
		if trick == Trick.SEESAW:
			_oval(Vector3(0.29 * side, 0.2, 0.09), Vector3(0.24, 0.2, 0.33), INK)
		var ear := head + Vector3(0.47 * side, 0.28, -0.03)
		if trick == Trick.SPIN:
			_oval(ear + Vector3.UP * 0.65, Vector3(0.24, 0.85, 0.19), CREAM, 8, -side * 0.29)
			_oval(ear + Vector3(0, 0.66, 0.1), Vector3(0.153, 0.66, 0.14), BERRY, 7, -side * 0.29)
		else:
			_turned(ear, Basis(Vector3.BACK, -0.38 * side), [[0, 0.28, fur], [0.26, 0.24, CREAM], [0.54, 0, CREAM]], 7)
			_oval(ear + Vector3(0.06 * side, 0.21, 0.14), Vector3(0.134, 0.21, 0.083), FUR, 6, -0.38 * side)
		_oval(head + Vector3(0.36 * side, -0.06, 0.45), Vector3(0.4, 0.224, 0.151), trim, 8, 0.53 * side)
		_oval(head + Vector3(0.312 * side, 0.246, 0.467), Vector3(0.155, 0.077, 0.072), CREAM, 6, -0.36 * side)
		_oval(head + Vector3(0.12 * side, -0.18, 0.56), Vector3(0.23, 0.168, 0.16), CREAM, 7)
	_eyes(head + Vector3(0, 0.036, 0.576), 0.297)
	_oval(head + Vector3(0, -0.077, 0.705), Vector3(0.14, 0.105, 0.085), INK, 6)
	return _finish()


func sleeve() -> ArrayMesh:
	_begin()
	_oval(Vector3.UP * 0.29, Vector3(0.198, 0.44, 0.202), INK)
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0.46, 0.2, ENAMEL], [0.59, 0.21, CREAM]], 8)
	_oval(Vector3.UP * 0.7, Vector3(0.21, 0.23, 0.21), RUST)
	return _finish()


func dozer() -> ArrayMesh:
	_begin()
	_oval(Vector3(0, 0.69, 0), Vector3(1.12, 0.87, 1.44), FUR, 12)
	_oval(Vector3(0, 1.21, 0.17), Vector3(0.91, 0.41, 1.01), Color("f2ad67"), 10)
	var head := Vector3(0, 1.29, -1.12)
	_oval(head, Vector3(1.04, 0.92, 0.83), FUR, 12)
	for side: float in [-1.0, 1.0]:
		var ear := head + Vector3(0.76 * side, 0.65, -0.07)
		_oval(ear, Vector3.ONE * 0.37, FUR)
		_oval(ear + Vector3.BACK * 0.19, Vector3(0.23, 0.23, 0.18), LEATHER)
		_oval(head + Vector3(0.445 * side, 0.36, 0.65), Vector3(0.214, 0.049, 0.06), INK, 7, side * 0.19)
		_oval(Vector3(1.05 * side, 0.63, -0.48), Vector3(0.43, 0.49, 0.82), LEATHER, 8, side * 0.58)
		_oval(Vector3(0.7 * side, 0.51, 1.09), Vector3(0.52, 0.55, 0.49), FUR, 8)
		_oval(Vector3(0.7 * side, 0.49, 1.47), Vector3(0.27, 0.26, 0.16), LEATHER)
	_oval(head + Vector3(0, 0.15, 0.71), Vector3(0.48, 0.35, 0.31), CREAM, 9)
	_oval(head + Vector3(0, 0.29, 0.97), Vector3(0.21, 0.15, 0.14), INK)
	return _finish()


func blanket() -> ArrayMesh:
	_begin()
	var stripes := [BERRY, CREAM, BERRY, BRASS, RUST, BRASS, RUST, BRASS, BERRY, CREAM, BERRY]
	for index in stripes.size():
		var left := Vector3(-1.75, 0.035, -2.31 + index * 0.42)
		var right := left + Vector3.RIGHT * 3.5
		var width := Vector3.BACK * 0.42
		_panel(left, right, right + width, left + width, stripes[index], stripes[index])
	return _finish()


func bath(parent: Node3D, at: Vector3) -> void:
	_begin()
	var wet_soil := Color("423124")
	var wet_shadow := Color("261e18")
	var damp_slate := Color("1f424a")
	_turned(at + Vector3.UP * 0.068, Basis.IDENTITY, [[0.0, 2.98, wet_soil], [0.025, 2.66, damp_slate],
		[0.055, 2.28, wet_shadow], [0.088, 1.84, INK]], 24)
	for stone in 10:
		var ang := TAU * stone / 10.0 + 0.22 * sin(stone * 3.1)
		var dist := 2.18 + 0.24 * sin(stone * 2.3)
		var pos := at + Vector3(cos(ang) * dist, 0.115, sin(ang) * dist)
		var stone_ink := Color("6e6258").lightened(0.12 * float(stone % 3))
		_oval(pos, Vector3(0.25 + 0.07 * float(stone % 2), 0.12, 0.2), stone_ink, 6, ang)
	_turned(at, Basis.IDENTITY, [[0, 1.72, LEATHER], [0.22, 1.96, INK], [0.25, 1.97, ENAMEL],
		[0.68, 2, GLAZE], [0.73, 2.06, BRASS], [0.89, 2.04, CREAM], [0.94, 1.87, CREAM],
		[0.81, 1.8, GLAZE], [WATER, 1.74, SKY], [WATER, 1.68, GLAZE], [WATER, 0, ENAMEL]], 24)
	_mount(parent, "WashTub", _finish(), false)


func spray(tint := SKY) -> ArrayMesh:
	_begin()
	_oval(Vector3.ZERO, Vector3(0.097, 0.19, 0.097), tint, 6)
	return _finish()


func ripple() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0, 1, SKY], [0.05, 0.92, Color.WHITE], [0, 0.84, SKY]], 20)
	return _finish()


func sparks(parent: Node3D, label: String, count: int, tint: Color) -> MultiMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-1.35, 0, tint], [0, 0.63, CREAM], [1.35, 0, tint]], 4)
	_turned(Vector3.ZERO, Basis(Vector3.BACK, PI / 2), [[-1, 0, tint], [0, 0.35, CREAM], [1, 0, tint]], 4)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _finish()
	batch.instance_count = count
	batch.visible_instance_count = 0
	var light := paint()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = light
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return batch


func teeter(parent: Node3D, at: Transform3D) -> MeshInstance3D:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0, 1.23, INK], [0.16, 1.17, BRASS], [0.21, 0.78, GLAZE],
		[0.68, 0.52, ENAMEL], [AXLE_HEIGHT, 0.33, BRASS]], 10)
	_mount(parent, "Flywheel", _finish(), false).transform = at
	_begin()
	for side: float in [-1.0, 1.0]:
		var seat := Vector3.RIGHT * SEAT * side
		_turned(seat, Basis.IDENTITY, [[-0.17, 0.51, INK], [0.01, 0.8, BERRY], [0.23, 0.82, BRASS], [0.24, 0, CREAM]], 12)
	_turned(Vector3.ZERO, Basis(Vector3.BACK, PI / 2) * Basis.from_scale(Vector3(0.34, 1, 1)),
		[[-2.6, 0, BRASS], [-2.56, 0.66, INK], [-1.9, 0.63, ENAMEL], [-1.8, 0.63, CREAM],
		[0, 0.81, GLAZE], [1.8, 0.63, CREAM], [1.9, 0.63, ENAMEL], [2.56, 0.66, INK], [2.6, 0, BRASS]], 8)
	var board := _mount(parent, "Springboard", _finish(), false)
	board.transform = at.translated_local(Vector3.UP * AXLE_HEIGHT)
	return board
