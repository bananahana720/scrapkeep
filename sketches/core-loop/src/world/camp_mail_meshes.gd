extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const POPPY := Color("ec4e31")
const BLUE := Color("115c76")
const HEMP := Color("c2824b")
const LIGHT := Color(2.2, 1.39, 0.48)
const HAVENS := [
	[Vector3(77, 0, -52), -78, POPPY, 1.1], [Vector3(19, 0, -183), -13, BLUE, 1.4],
	[Vector3(-98, 0, -99), 99, BLUE, 1.2], [Vector3(-53, 0, 39), -76, ENAMEL, 0.91],
	[Vector3(-19, 0, 117), 193, POPPY, 1.32], [Vector3(53, 0, 66), 84, BRASS, 1.04],
]


func resident(parent: Node3D, label: String, mesh: ArrayMesh) -> MeshInstance3D:
	var view := _mount(parent, label, mesh)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 104.0
	view.visibility_range_end_margin = 6.0
	return view


func build(parent: Node3D, points: Array[Vector3], bird: ArrayMesh) -> void:
	_begin()
	for index in points.size():
		var start := points[index] + Vector3.UP * 0.012
		var end := points[(index + 1) % points.size()] + Vector3.UP * 0.012
		var side := start.direction_to(end).cross(Vector3.UP)
		var ink := HEMP.lightened(0.13 + 0.046 * sin(index * 3.72))
		var width := side * (3.26 + 0.19 * sin(index * 0.83))
		var last := start - (end - start) * 0.17
		_panel(last - width, last + width, end + width, end - width, ink, HEMP)
		for sign_x: float in [-1.0, 1.0]:
			var toe := start + side * sign_x * 2.91 + Vector3.UP * 0.031
			var trim := side * sign_x * 0.34
			var edge := toe.lerp(toe + end - start, 0.91) + trim * 0.39
			var colour := CREAM if index % 2 else BLUE if sign_x > 0 else POPPY
			_panel(toe, toe + trim, edge + trim, edge, colour, colour)
			if index % 9 == 0:
				var tuft := toe + trim * 3.1
				for blade in 7:
					var reach := side.rotated(Vector3.UP, 2.4 * blade + index)
					_leaf(tuft, reach * 1.63, 1.24 + 0.67 * sin(blade + index), 0.37, LEAVES[blade % 4])
		if index % 6 == 0:
			var tip := end + Vector3.UP * 0.053
			for sign_x: float in [-1.0, 1.0]:
				var wing := tip + side * sign_x * 1.28 + (start - end) * 0.62
				var rear := (start - end) * 0.32
				_panel(tip, wing, wing + rear, tip + rear, CREAM, BRASS)
	for road: Array in Layout.MAIL_ROADS:
		var at: Vector3 = road[0]
		_turned(at, Basis.IDENTITY, [[0.07, 4.19, INK], [0.11, 3.98, BRASS], [0.11, 3.72, CREAM],
			[0.11, 3.54, BLUE], [0.11, 3.04, BLUE], [0.11, 2.94, ENAMEL], [0.11, 0, BLUE]], 28)
		_envelope(at + Vector3.UP * 0.14, Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * 1.56))
		for edge in 14:
			var angle := TAU * edge / 14.0
			_oval(at + Vector3.BACK.rotated(Vector3.UP, angle) * 3.84 + Vector3.UP * 0.14, Vector3(0.21, 0.09, 0.21), CREAM, 5)
		_basket(at + Vector3(5.42, 0, -1.67), 1.43, POPPY)
		_basket(at + Vector3(5.24, 0, 1.58), 1.1, BLUE)
	for row: Array in HAVENS:
		var pose := Layout.place(row[0], deg_to_rad(row[1])).scaled_local(Vector3.ONE * row[3])
		_shelter(pose, row[2])
		var porter := resident(parent, "Porter", bird)
		porter.transform = pose.translated_local(Vector3(-1.38, 0.21, 0.44)).rotated_local(Vector3.UP, 0.74)
	var coast := _mount(parent, "PostalTrail", _finish())
	coast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_begin()
	for row: Array in HAVENS:
		var pose := Layout.place(row[0], deg_to_rad(row[1])).scaled_local(Vector3.ONE * row[3])
		for side: float in [-1.0, 1.0]:
			_turned(pose * Vector3(side * 2.67, 3.4, 1.9), pose.basis, [[0, 0.21, POPPY], [0.23, 0.45, LIGHT],
				[0.91, 0.4, LIGHT], [1.07, 0.19, BRASS]], 7)
	for index in range(0, points.size(), 12):
		var light := points[index] + points[index].direction_to(points[(index + 1) % points.size()]).cross(Vector3.UP) * 3.57
		_turned(light, Basis.IDENTITY, [[0, 0.24, LEATHER], [0.6, 0.21, INK], [0.65, 0.16, LIGHT], [1, 0.16, LIGHT], [1.18, 0, POPPY]], 6)
	_glow(parent, "PostalLights")


func _shelter(pose: Transform3D, ink: Color) -> void:
	_turned(pose.origin, pose.basis, [[-0.08, 5.56, LEATHER], [0.19, 4.18, HEMP], [0.21, 0, BRASS]], 12)
	for side: float in [-1.0, 1.0]:
		var column := pose * Vector3(side * 3.4, 0, 0)
		_turned(column, pose.basis, [[0, 0.31, LEATHER], [0.66, 0.36, BLUE], [0.72, 0.18, BRASS], [4.68, 0.13, LEATHER]], 7)
		_basket(pose * Vector3(2, 0.19, 1.28 * side), 1.65, ink)
		for blade in 10:
			var reach := pose.basis.x.rotated(Vector3.UP, 2.4 * blade) * 2.11
			_leaf(column + pose.basis.x * side, reach, 1.64 + 0.8 * sin(5.66 * blade), 0.47, LEAVES[blade % 4])
	for edge in 16:
		var near := pose * Vector3(4.81 * sin(TAU * edge / 16), 4.42, 3.18 * cos(TAU * edge / 16))
		var far := pose * Vector3(4.81 * sin(TAU * (edge + 1) / 16), 4.42, 3.18 * cos(TAU * (edge + 1) / 16))
		var peak := pose * Vector3(-1.06, 7.88, -0.3)
		var stripe := ink if edge % 3 else CREAM
		var middle := near.lerp(peak, 0.42) - pose.basis.y * 0.82
		var next := far.lerp(peak, 0.42) - pose.basis.y * 0.82
		_panel(near, far, next, middle, stripe, stripe.darkened(0.29))
		_panel(middle, next, peak, peak, stripe.darkened(0.29), stripe)
		var fringe := near.lerp(far, 0.5) - pose.basis.y * 0.62
		_panel(near, far, fringe, fringe, stripe, BRASS)
	_turned(pose.origin, pose.basis, [[0.22, 0.67, LEATHER], [1.11, 0.52, INK], [1.24, 0.95, BRASS], [1.31, 0, HEMP]], 10)
	_envelope(pose * Vector3(0, 1.41, 0), pose.basis.scaled(Vector3.ONE * 0.57) * Basis(Vector3.RIGHT, -PI / 2))


func _basket(at: Vector3, height: float, ink: Color) -> void:
	_turned(at, Basis.from_scale(Vector3(1, height, 1)), [[0, 0.77, LEATHER], [0.13, 0.83, BRASS], [0.22, 0.82, ink],
		[0.74, 0.87, ink], [0.84, 0.93, CREAM], [0.93, 0.91, ink], [1, 0, INK]], 9)
	for index in 3:
		var axle := Basis(Vector3.RIGHT, 1.48 + index * 0.42)
		_turned(at + Vector3(index * 0.42 - 0.42, height, 0), axle, [[-0.2, 0.43, INK], [0.21, 0.44, HEMP],
			[0.24, 0.39, BRASS], [0.24, 0.27, LEATHER], [-0.2, 0.27, INK]], 9)


func skiff() -> ArrayMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.from_scale(Vector3(1, 1, 1.74)), [[-0.43, 0, INK], [-0.37, 0.64, BLUE], [-0.19, 0.89, ENAMEL],
		[0, 1.08, INK], [0.31, 1.15, POPPY], [0.41, 1.14, BRASS], [0.43, 0, LEATHER]], 12)
	_basket(Vector3(0, 0.38, -0.92), 1.03, BLUE)
	for side: float in [-1.0, 1.0]:
		_turned(Vector3(side * 0.94, 0.22, -0.25), Basis(Vector3.RIGHT, PI / 2), [[-1.33, 0, ENAMEL], [-1.32, 0.32, BRASS],
			[-1.11, 0.34, LEATHER], [0.57, 0.32, BLUE], [1.35, 0.14, CREAM], [1.52, 0, POPPY]], 8)
		var tip := Vector3(side * 1.46, 2.45, -2.25)
		_panel(Vector3(0, 1.29, -0.84), tip, tip, Vector3(0, 3.51, -1.35), POPPY, BRASS)
	_turned(Vector3(0, 0, -1.42), Basis.IDENTITY, [[0, 0.082, INK], [3.52, 0.08, BRASS]], 5)
	return _finish()


func _envelope(at: Vector3, axes: Basis) -> void:
	for layer in 2:
		var half := axes.x * (1.15 - layer * 0.09)
		var high := axes.y * (0.8 - layer * 0.09)
		var centre := at + axes.z * layer * 0.018
		_panel(centre - half - high, centre + half - high, centre + half + high, centre - half + high,
			BRASS if layer else INK, CREAM if layer else INK)
	var face := at + axes.z * 0.046
	for side: float in [-1.0, 1.0]:
		var corner := face + axes * Vector3(side * 1.06, 0.71, 0)
		var base := face - axes.y * 0.21
		_panel(corner, base, base - axes.y * 0.16, corner - axes.y * 0.16, BLUE, BLUE)
	_turned(face - axes.y * 0.18, axes * Basis(Vector3.RIGHT, PI / 2), [[0, 0.24, POPPY], [0.08, 0, POPPY]], 8)


func _glow(parent: Node3D, label: String) -> MeshInstance3D:
	var light := _mount(parent, label, _finish())
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(light.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return light


func letter(parent: Node3D, label: String, size: float) -> MeshInstance3D:
	_begin()
	_envelope(Vector3.ZERO, Basis.from_scale(Vector3.ONE * size))
	var view := _glow(parent, label)
	(view.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	view.visibility_range_end = 68.0
	view.visibility_range_end_margin = 6.0
	return view


func arrow(parent: Node3D) -> MeshInstance3D:
	_begin()
	for side: float in [-1.0, 1.0]:
		var wing := Vector3(0.78 * side, 0.11, 1.41)
		var tip := Vector3(0, 0.14, 2.77)
		var centre := Vector3(0, 0.54, 1.87)
		_panel(tip, wing, centre, centre, CREAM, BRASS)
		_panel(wing, tip, Vector3(0, -0.12, 1.88), wing, BLUE, POPPY)
	return _glow(parent, "MailArrow")


func seal(parent: Node3D) -> MeshInstance3D:
	_begin()
	_oval(Vector3.ZERO, Vector3.ONE * 0.17, LIGHT, 6)
	return _glow(parent, "Stamp")
