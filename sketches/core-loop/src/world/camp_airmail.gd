extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const CANVAS := Color("ffac51")
const BERRY := Color("dc3b54")
const OCEAN := Color("116575")
const GORES := 16
const PROFILE := [[3.93, 1.27], [5.3, 2.75], [7.3, 4.35], [8.3, 4.97], [9.8, 5.45],
	[11.42, 5.45], [13.24, 4.9], [14.8, 3.48], [15.61, 1.8], [15.78, 0]]

var _airship: MeshInstance3D
var _home := Layout.place(Layout.POST, Layout.yaw_to_centre(Layout.POST.x, Layout.POST.z))
var _lift := 0.0


func build(parent: Node3D) -> void:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.34, 0, INK], [-0.28, 1.1, LEATHER], [0, 1.6, BRASS],
		[0.25, 1.63, INK], [0.28, 1.64, OCEAN], [1.31, 1.98, ENAMEL], [1.35, 2, BRASS],
		[1.54, 2, BRASS], [1.58, 1.88, LEATHER], [1.57, 0, INK]], 14)
	for corner in 6:
		var radial := Vector3.BACK.rotated(Vector3.UP, TAU * corner / 6)
		_turned(radial * 1.87, Basis.IDENTITY, [[1.39, 0.12, BRASS], [1.78, 0.135, BRASS],
			[1.86, 0.072, INK], [4.95, 0.074, LEATHER]], 5)
		_oval(radial * 1.8 + Vector3.UP * 0.68, Vector3(0.29, 0.6, 0.31), CANVAS)
	_turned(Vector3.ZERO, Basis.IDENTITY, [[3.62, 0, BERRY], [3.62, 1.35, INK], [3.73, 1.45, BRASS],
		[4.0, 1.42, INK], [4.26, 1.66, OCEAN]], 16)
	_airship = _mount(parent, "AirPost", _finish())
	_begin()
	for gore in GORES:
		for row in PROFILE.size() - 1:
			var ink := BERRY if gore % 2 else CANVAS
			if row == 3 or row == 4:
				ink = CREAM if row == 3 else OCEAN
			var shade := ink.darkened(0.53 - 0.046 * row)
			for part in 2:
				var edge := gore * 2 + part
				_panel(_seam(row, edge), _seam(row, edge + 1), _seam(row + 1, edge + 1), _seam(row + 1, edge),
					shade, shade.lightened(0.17 if part == 0 else 0.04))
	for side: float in [-1.0, 1.0]:
		var ear := Vector3(3.09 * side, 14.0, 0.0)
		_turned(ear, Basis(Vector3.BACK, -0.42 * side), [[-0.6, 1.68, OCEAN], [0.87, 1.27, OCEAN],
			[1.12, 1.15, CANVAS], [2.99, 0.07, BERRY]], 7)
		_oval(Vector3(side * 1.69, 11.56, 5.24), Vector3(0.53, 0.81, 0.26), INK, 8)
		_oval(Vector3(side * 1.69 - 0.08, 11.78, 5.44), Vector3.ONE * 0.21, CREAM)
		_oval(Vector3(side * 0.57, 10.55, 5.52), Vector3(0.93, 0.63, 0.42), CREAM, 9)
	_oval(Vector3(0, 10.93, 5.98), Vector3(0.49, 0.29, 0.36), INK)
	var silk := _mount(_airship, "Silk", _finish())
	(silk.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	step(0.0, 0.0, Vector3.INF, false)


func _seam(row: int, edge: int) -> Vector3:
	var angle := PI * (edge % (2 * GORES)) / GORES
	var radius: float = PROFILE[row][1] * (1.036 if edge % 2 else 1.0)
	return Vector3(radius * cos(angle), PROFILE[row][0], radius * sin(angle))


func step(delta: float, time: float, visitor: Vector3, motion: bool) -> void:
	var distance := _home.origin.distance_to(visitor)
	var approach := 1.0 - smoothstep(6.0, 22.0, distance)
	_lift = move_toward(_lift, approach, delta * 0.83) if motion else 0.0
	var sway := sin(time * 1.14) if motion else 0.0
	var rise := 5.65 + sway * 0.63 + 7.0 * smoothstep(0.0, 1.0, _lift)
	_airship.transform = _home.translated_local(Vector3.UP * rise).rotated_local(Vector3.UP, -0.36 + sway * 0.19).scaled_local(Vector3.ONE * 0.76)
	_airship.rotate_object_local(Vector3.BACK, sway * 0.065)
