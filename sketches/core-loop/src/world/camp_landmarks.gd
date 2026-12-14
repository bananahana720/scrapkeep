extends "res://src/world/camp_salvage_mesh.gd"

const Yard := preload("res://src/world/camp_dog_yard.gd")
const VERMILION := Color("cf352e")
const WINE := Color("732339")
const TEAL := Color("125b68")
const MINT := Color("a0ffdf")


func build(hub) -> void:
	var pen: Node3D = hub.piece("camp_pet_pen")
	if pen != null and hub.has_socket("camp_pet_pen", "kennel"):
		Yard.new().build(pen)
		var canopy := _mount(pen, "BoneCanopy", _kennel())
		canopy.position = pen.to_local(hub.socket("camp_pet_pen", "kennel").origin) - Vector3(0, 1, 1.8)
	var gate: Node3D = hub.piece("camp_launch_gate")
	if gate != null:
		_mount(gate, "LaunchWings", _wings())
	var fire: Node3D = hub.piece("camp_fire_pit")
	if fire != null:
		_mount(fire, "Stockpot", _stockpot()).position = Vector3(0, 0, -0.12)


func _stockpot() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0.98, 0, INK], [1.0, 0.57, INK], [1.14, 0.73, WINE],
		[1.24, 0.82, VERMILION], [1.55, 0.86, VERMILION], [1.56, 0.87, CREAM], [1.65, 0.87, CREAM],
		[1.66, 0.86, VERMILION], [1.83, 0.86, VERMILION], [1.84, 0.89, INK], [1.9, 0.89, INK],
		[1.91, 0.93, BRASS], [1.98, 0.93, BRASS], [2.04, 0.81, LEATHER], [2.18, 0.47, BRASS],
		[2.19, 0.18, BRASS], [2.2, 0.18, INK], [2.3, 0.14, INK], [2.31, 0, INK]], 16)
	for side: float in [-1.0, 1.0]:
		var handle := Vector3(side * 1.03, 1.69, 0)
		var axes := Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3(1.36, 1, 0.8))
		_turned(handle, axes, [[-0.1, 0.17, LEATHER], [-0.1, 0.3, BRASS], [0.1, 0.3, BRASS],
			[0.1, 0.17, LEATHER], [-0.1, 0.17, INK]], 9)
	return _finish()


func _kennel() -> ArrayMesh:
	_begin()
	for side: float in [-1.0, 1.0]:
		for brace: float in [-0.8, 0.8]:
			var foot := Vector3(0.95 * side, 0, brace)
			_turned(foot, Basis.IDENTITY, [[0, 0.25, INK], [0.36, 0.21, LEATHER], [0.4, 0.18, BRASS],
				[0.52, 0.17, BRASS], [0.57, 0.16, TEAL], [2.45, 0.17, TEAL], [2.5, 0.21, BRASS],
				[2.76, 0.21, BRASS], [2.8, 0.17, LEATHER], [5.01, 0.16, LEATHER]], 8)
			_turned(foot + Vector3.UP * 2.46, Basis(Vector3.BACK, -side * 0.99),
				[[0, 0.15, INK], [1.82, 0.13, LEATHER], [1.84, 0.16, BRASS], [2.24, 0.16, BRASS]], 7)
		var ridge := Vector3(0, 5.75, 1.73)
		var eave := Vector3(side * 3.48, 3.48, 1.73)
		var depth := Vector3.FORWARD * 3.76
		for tile in 7:
			var near := ridge + depth * (tile / 7.0)
			var far := eave + depth * (tile / 7.0)
			var strip := depth / 7.0
			var paintwork := VERMILION.lightened(0.085 * (tile % 3))
			_panel(near, far, far + strip, near + strip, paintwork, paintwork.darkened(0.2))
			_panel(far, far + strip, far + strip + Vector3.DOWN * 0.24, far + Vector3.DOWN * 0.24, CREAM, BRASS)
		var apron := Vector3.DOWN * 0.32
		_panel(ridge, ridge + apron, eave + apron, eave, CREAM, BRASS)
		for inset: float in [0.22, 3.62]:
			var peak := ridge + Vector3.FORWARD * inset
			var corner := eave + Vector3.FORWARD * inset
			_panel(peak, corner, Vector3(2.53 * side, 3.02, corner.z), Vector3(0, 2.9, corner.z), VERMILION, WINE)
		for bolt in 4:
			var tack := ridge.lerp(eave, 0.19 + bolt * 0.23) + apron * 0.5
			_oval(tack, Vector3(0.07, 0.07, 0.05), LEATHER, 5)
		var bell := eave + Vector3(-side * 0.49, 0, -0.45)
		_turned(bell, Basis.IDENTITY, [[-1.19, 0, INK], [-1.12, 0.24, WINE], [-1.03, 0.29, BRASS],
			[-0.83, 0.34, CREAM], [-0.59, 0.34, CREAM], [-0.49, 0.22, BRASS], [-0.44, 0.05, INK], [0.12, 0.05, INK]], 9)
		for end: float in [-1.0, 1.0]:
			_oval(Vector3(1.07 * side, 3.86 + end * 0.25, 1.84), Vector3(0.36, 0.36, 0.2), CREAM, 10)
	var bone := Basis(Vector3.BACK, PI / 2) * Basis.from_scale(Vector3(1, 1, 0.61))
	_turned(Vector3(0, 3.06, 1.41), bone, [[-2.59, 0, INK], [-2.55, 0.18, BRASS],
		[-2.1, 0.17, LEATHER], [2.1, 0.17, LEATHER], [2.55, 0.18, BRASS], [2.59, 0, INK]], 8)
	_turned(Vector3(0, 3.86, 1.84), bone, [[-1.14, 0.32, CREAM], [0, 0.22, CREAM], [1.14, 0.32, CREAM]], 10)
	_turned(Vector3(0, 5.75, 0), Basis(Vector3.RIGHT, PI / 2), [[-2.1, 0, INK], [-2.09, 0.13, WINE],
		[1.68, 0.14, VERMILION], [1.74, 0.22, WINE], [1.82, 0.19, BRASS], [1.85, 0, BRASS]], 8)
	return _finish()


func _wings() -> ArrayMesh:
	_begin()
	for side: float in [-1.0, 1.0]:
		for vane in 3:
			var base := Vector3(side * 7.35, 11.45 - 2.2 * vane, -0.48 * vane)
			var span := Vector3(side * (10.3 - vane * 1.66), 7.2 - vane * 1.1, -3.0)
			var lower := base + Vector3.DOWN * 1.66
			var upper := base + Vector3.UP * 1.15
			for band: Array in [[0.28, 1.0, TEAL], [0.67, 0.95, ENAMEL], [0.74, 0.86, CREAM],
				[0.84, 0.66, ENAMEL], [0.91, 0.48, BRASS], [1.0, 0.02, CREAM]]:
				var centre: Vector3 = base + span * band[0]
				var tip: Vector3 = centre + Vector3.UP * band[1]
				var heel: Vector3 = centre - Vector3.UP * 1.74 * band[1]
				_panel(lower, heel, tip, upper, band[2].darkened(0.38), band[2])
				_panel(lower, lower + Vector3.FORWARD, heel + Vector3.FORWARD, heel, INK, TEAL)
				lower = heel
				upper = tip
		var crown := Vector3(side * 7.3, 12.36, 0)
		_turned(crown, Basis.IDENTITY, [[0, 1.48, INK], [0.35, 1.41, BRASS], [0.7, 1.24, TEAL],
			[1.06, 1.31, MINT], [3.45, 0.98, ENAMEL], [3.54, 1.03, CREAM], [3.89, 0.91, CREAM],
			[4.7, 0.62, TEAL], [6.06, 0, MINT]], 10)
	return _finish()
