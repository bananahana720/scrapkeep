extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const SHALE := Color("323e55")
const PATINA := Color("26827c")
const LIMESTONE := Color("bc9577")
const FOREST := Color("11504a")
const STACKS := [
	[-34, 87, -0.22], [-28, 51, -0.22], [-13, 42, 0.07], [15, 65, 0.27], [23, 47, 0.32],
	[49, 68, -0.33], [54, 95, -0.33], [83, 57, 0.21], [100, 99, 0.13], [107, 75, 0.15],
	[126, 56, -0.28], [152, 81, -0.31], [159, 50, -0.31], [187, 88, 0.07], [220, 61, 0.37],
	[231, 116, 0.36], [260, 71, -0.16], [283, 98, -0.21], [292, 77, -0.15], [299, 53, -0.18],
]


func build(parent: Node3D, radius: float) -> void:
	_begin()
	for far in [false, true]:
		var distance := radius + (218.0 if far else 31.0)
		var previous := Vector3.ZERO
		for step in 145:
			var angle := TAU * (step % 144) / 144.0
			var broken := sin(7 * angle) * 0.28 + sin(13 * angle) * 0.24 + cos(37 * angle) * 0.18 + sin(61 * angle) * 0.14
			var top := (67.0 if far else 23.0) * (1.0 + (-broken if far else broken))
			var crest := Layout.at(rad_to_deg(angle), distance + 13 * sin(17 * angle)) + Vector3.UP * top
			if step > 0:
				var lip := Vector3.DOWN * (4.5 if far else 2.7)
				_panel(previous + Vector3.DOWN * 160, crest + Vector3.DOWN * 160, crest + lip, previous + lip, INK, SHALE)
				_panel(previous + lip, crest + lip, crest, previous, FOREST, PATINA)
			if not far:
				for index in 4:
					var reach := Vector3.RIGHT.rotated(Vector3.UP, step * 2.4 + index * 1.55)
					_leaf(crest + Vector3.DOWN, reach * (8 + index), top * (0.46 + index * 0.13), 4.6, LEAVES[index].darkened(0.33))
			previous = crest
	for row: Array in STACKS:
		var base := Layout.at(row[0], radius + 77.0)
		var axes := Basis(Vector3.UP, -deg_to_rad(row[0])) * Basis(Vector3.BACK, row[2])
		_stack(base, axes.scaled_local(Vector3.ONE * (row[1] / 85.0)))
	for bearing: float in [67.0, 173.0, 250.0, 321.0]:
		var arc := Layout.place(Layout.at(bearing, radius + 130), -deg_to_rad(bearing))
		_broken_rotor(arc.rotated_local(Vector3.RIGHT, -0.39))
	var horizon := _mount(parent, "OvergrownFoundry", _finish())
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _stack(base: Vector3, axes: Basis) -> void:
	_turned(base, axes, [[-5, 22, INK], [49, 17, SHALE], [51, 16, LIMESTONE], [54, 16, LIMESTONE],
		[55, 15, INK], [69, 15, PATINA], [70, 16, INK], [74, 16, INK], [75, 17, LIMESTONE],
		[80, 17, SHALE], [81, 18, FOREST], [85, 16, PATINA], [85, 0, FOREST]], 10)
	for index in 8:
		var bearing := TAU * index / 8
		var radial := axes * Vector3(cos(bearing), 0, sin(bearing))
		var lip := base + axes.y * 81 + radial * 14
		var reach := radial * 9 - axes.y * (12 + 9 * sin(index * 2.4))
		_leaf(lip, reach, 3.8, 4.1, FOREST)
		_leaf(lip, radial * 10, 11 + 8 * cos(index * 3.7), 4.9, PATINA)
		if index % 3 == 0:
			_turned(lip - radial * 5, axes, [[0, 2.5, INK], [16 - index, 2.1, SHALE], [17 - index, 1.9, LIMESTONE]], 5)


func _broken_rotor(arc: Transform3D) -> void:
	for edge in 32:
		if edge in [12, 13, 14, 23]:
			continue
		var start := arc.basis * Vector3.RIGHT.rotated(Vector3.BACK, PI * edge / 32.0)
		var end := arc.basis * Vector3.RIGHT.rotated(Vector3.BACK, PI * (edge + 0.97) / 32.0)
		var face := arc.origin + arc.basis.z * 9.0
		var ink := LIMESTONE if edge % 4 == 0 else PATINA
		_panel(face + start * 83, face + end * 83, face + end * 101, face + start * 101, SHALE, ink)
		_panel(face + start * 83, face + end * 83, arc.origin + end * 83, arc.origin + start * 83, INK, SHALE)
		if edge % 3 != 0:
			var tip := 51 + 7 * sin(edge * 2.6)
			_panel(arc.origin + start * 83, arc.origin + end * 83, arc.origin + start * tip,
				arc.origin + (start * 2 - end) * tip, PATINA, INK)
