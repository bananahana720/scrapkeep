extends "res://src/world/camp_salvage_mesh.gd"

const SHOULDER := Vector3(0.38, 0.89, 0.12)
const SPIT := Vector3(-0.1, 0.06, 0.54)
const SKEWER_YAW := -0.53
const AXLE := Vector3(0.0, 4.8, 0.65)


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


func tender(floppy: bool, cook := false) -> ArrayMesh:
	_begin()
	var fur := Color("925148") if floppy else Color("414663")
	var scarf := Color("ff4455") if floppy or cook else ENAMEL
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
	if cook:
		_turned(Vector3(0, 2.01, 0), Basis.IDENTITY, [[0, 0.38, LEATHER], [0.2, 0.36, CREAM],
			[0.38, 0.39, CREAM], [0.54, 0.48, Color.WHITE], [0.55, 0, CREAM]], 9)
		for puff in 6:
			var angle := TAU * puff / 6.0
			_oval(Vector3(0.31 * cos(angle), 2.56, 0.31 * sin(angle)), Vector3(0.3, 0.29, 0.3), CREAM)
		_oval(Vector3(0, 2.65, 0), Vector3(0.43, 0.31, 0.43), Color.WHITE)
		_oval(Vector3(0, 0.64, 0.35), Vector3(0.34, 0.42, 0.13), CREAM, 9)
		for side: float in [-1.0, 1.0]:
			_oval(Vector3(0.22 * side, 0.7, -0.66), Vector3(0.29, 0.16, 0.12), Color("ed372c"), 7, side * 0.42)
			_oval(Vector3(0.19 * side, 0.46, -0.63), Vector3(0.112, 0.37, 0.09), CREAM, 6, side * 0.36)
		_oval(Vector3(0, 0.67, -0.73), Vector3.ONE * 0.145, BRASS)
	return _finish()


func cook_at(parent: Node3D, fire: Transform3D) -> MeshInstance3D:
	var chef := _mount(parent, "Cook", tender(false, true), false)
	chef.transform = fire.translated_local(Vector3(-2.38, 0, 0.41)).rotated_local(Vector3.UP, deg_to_rad(119.0))
	_begin()
	_oval(Vector3(-0.04, 0, 0.24), Vector3(0.18, 0.16, 0.37), BRASS)
	_oval(SPIT, Vector3(0.22, 0.21, 0.23), INK)
	var rod := Basis(Vector3.UP, SKEWER_YAW) * Basis(Vector3.RIGHT, PI / 2)
	_turned(SPIT, rod, [[-0.42, 0, INK], [-0.39, 0.11, BRASS], [0.24, 0.1, LEATHER],
		[0.32, 0.07, BRASS], [1.96, 0.04, INK], [2.04, 0, BRASS]], 7)
	for index in 5:
		var food := SPIT + rod.y * (0.53 + index * 0.28)
		var glazes := [LEAVES[1], Color("ec4934"), BRASS, LEAVES[1], Color("ec4934")]
		_turned(food, rod, [[-0.13, 0, LEATHER], [-0.11, 0.17, glazes[index]],
			[0, 0.21, glazes[index]], [0.13, 0.16, glazes[index]], [0.14, 0, LEATHER]], 6)
	var spit := _mount(chef, "Skewer", _finish(), false)
	spit.position = SHOULDER
	return spit


func supper() -> ArrayMesh:
	_begin()
	var rind := Color("f2612f")
	_oval(Vector3.ZERO, Vector3(0.88, 0.42, 0.33), rind, 10)
	_oval(Vector3(0, -0.15, 0), Vector3(0.75, 0.31, 0.32), BRASS, 9)
	for side: float in [-1.0, 1.0]:
		var fin := Vector3(-0.91, side * 0.18, 0)
		_oval(fin, Vector3(0.4, 0.145, 0.17), rind, 6, -side * 0.65)
		var eye := Vector3(0.5, 0.07, 0.24 * side)
		_oval(eye, Vector3(0.14, 0.14, 0.066), CREAM)
		_oval(eye + Vector3.BACK * 0.06 * side, Vector3.ONE * 0.078, INK)
		for stripe in 3:
			_oval(Vector3(-0.38 + 0.24 * stripe, 0.07, 0.31 * side), Vector3(0.052, 0.21, 0.049), LEATHER, 5, -0.47)
	_oval(Vector3(-0.09, 0.36, 0), Vector3(0.29, 0.15, 0.079), BRASS, 7, -0.3)
	return _finish()


func flying_disc(parent: Node3D) -> MeshInstance3D:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.08, 0, LEATHER], [-0.08, 0.43, BRASS],
		[-0.1, 0.53, Color("ed1043")], [-0.02, 0.56, Color("ed1043")], [0.04, 0.54, CREAM],
		[0.12, 0.41, CREAM], [0.13, 0.35, BRASS], [0.14, 0.26, Color("ed1043")], [0.14, 0, Color("ed1043")]], 16)
	return _mount(parent, "FlyingDisc", _finish(), false)


func mitten() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.09, 0.11, LEATHER], [0.03, 0.19, BRASS],
		[0.31, 0.15, BRASS], [0.33, 0.17, CREAM], [0.4, 0.17, CREAM]], 7)
	_oval(Vector3(0, 0.51, 0), Vector3(0.18, 0.21, 0.15), INK)
	_oval(Vector3(-0.15, 0.49, 0.03), Vector3(0.09, 0.14, 0.09), LEATHER, 6, 0.48)
	return _finish()
