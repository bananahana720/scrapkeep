extends "res://src/world/camp_salvage_mesh.gd"

const CLAY := Color("c07640")
const DUST := Color("f4bd74")
const CLOVER := Color("9cbb45")
const JADE := Color("26714d")
const TEAL := Color("105065")
const EDGE := 56
const BANDS := [[0, CLAY], [2.7, DUST], [3.7, CLOVER], [4.4, CLOVER], [4.83, CLAY],
	[5.35, DUST], [6.37, DUST], [6.93, CLAY], [7.34, CLOVER], [8.75, JADE], [9.71, JADE]]


func invitation(parent: Node3D) -> MeshInstance3D:
	_begin()
	for layer in 2:
		var ink := CREAM if layer else INK
		var depth := 0.025 * layer
		var size := 1.0 - 0.092 * layer
		var shape := Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3(1.18, 1, 0.72))
		_turned(Vector3(0, 0, depth), shape, [[0, size, ink], [0, 0, ink]], 24)
		var tip := Vector3(0.49, -1.08 + 0.12 * layer, depth)
		_panel(tip, tip, Vector3(0.39 * size, -0.5, depth), Vector3(-0.15 * size, -0.5, depth), ink, ink)
	var ball := Vector3(-0.43, -0.057, 0.069)
	_turned(ball, Basis(Vector3.RIGHT, PI / 2), [[0, 0.435, INK], [0, 0, INK]], 20)
	_turned(ball, Basis(Vector3.BACK, -0.53), [[-0.395, 0, TEAL], [-0.27, 0.29, TEAL],
		[-0.26, 0.3, CREAM], [-0.17, 0.36, CREAM], [-0.16, 0.37, BRASS], [-0.05, 0.395, BRASS],
		[-0.045, 0.4, TEAL], [0.045, 0.4, TEAL], [0.05, 0.395, BRASS], [0.16, 0.37, BRASS],
		[0.17, 0.36, CREAM], [0.26, 0.3, CREAM], [0.27, 0.29, TEAL], [0.395, 0, TEAL]], 14)
	var arrow := Color("d93528")
	for index in 3:
		_oval(Vector3(0.02 + index * 0.19, 0.22 + 0.105 * sin(index * 1.26), 0.08), Vector3.ONE * 0.078, arrow)
	var point := Vector3(0.87, -0.21, 0.08)
	_panel(point, point, Vector3(0.84, 0.34, 0.08), Vector3(0.35, 0, 0.08), arrow, arrow)
	var bubble := _mount(parent, "PlayFetch", _finish())
	bubble.scale = Vector3.ONE * 0.61
	var paper := bubble.material_override as StandardMaterial3D
	paper.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paper.billboard_keep_scale = true
	paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
	paper.distance_fade_min_distance = 4.0
	paper.distance_fade_max_distance = 6.0
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bubble


func build(pen: Node3D) -> void:
	_begin()
	for edge in EDGE:
		var angle := TAU * edge / EDGE
		var next := TAU * (edge + 1) / EDGE
		for band in BANDS.size() - 1:
			var base := _rim(angle, band)
			var end := _rim(angle, band + 1)
			var shade := 0.046 * (1.0 + sin(4.57 * edge + band))
			var entry := smoothstep(0.86, 0.974, cos(angle))
			var tone := (BANDS[band][1] as Color).lerp(DUST, entry)
			var lip := (BANDS[band + 1][1] as Color).lerp(DUST, entry)
			_panel(base, _rim(next, band), _rim(next, band + 1), end, tone.darkened(shade), lip)
		if cos(angle) < 0.855:
			var rock := _rim(angle, 9) * 0.93
			_oval(rock, Vector3(0.49, 0.115, 0.36), Color("796550").lightened(0.16 * sin(angle * 14)), 6)
			for stem in 4:
				var reach := Vector3.BACK.rotated(Vector3.UP, angle + stem * 1.84)
				_leaf(rock + Vector3(sin(angle), 0, cos(angle)) * 0.52, reach * 0.55, 0.47 + stem * 0.08, 0.135, LEAVES[stem])
		if edge % 3 == 0 and edge > 4:
			var foot := Vector3(sin(angle), 0, cos(angle)) * (5.85 + 0.28 * sin(edge * 1.4))
			_paw(foot + Vector3.UP * 0.157, Basis(Vector3.UP, angle - PI / 2).scaled(Vector3.ONE * 0.61))
	_threshold()
	var yard := _mount(pen, "FetchYard", _finish())
	yard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _rim(angle: float, band: int) -> Vector3:
	var radius: float = BANDS[band][0]
	radius += 4.96 * smoothstep(0.845, 0.953, cos(angle)) * smoothstep(7.3, 8.75, radius)
	var wear := 0.041 * sin(7 * angle) + 0.025 * cos(11 * angle) + 0.033 * sin(3 * angle + band * 0.4)
	var height := 0.142 if band < BANDS.size() - 1 else -0.047
	return Vector3(sin(angle), 0, cos(angle)) * radius * (1.0 + wear) + Vector3.UP * height


func _threshold() -> void:
	var bed_dark := Color("3b291f")
	var bed_mid := Color("664530")
	_panel(Vector3(-4.62, 0.08, 6.26), Vector3(-4.62, 0.08, 9.28),
		Vector3(4.52, 0.08, 9.28), Vector3(4.52, 0.08, 6.26), bed_dark, bed_mid)
	for plank in 11:
		var left := Vector3((plank - 5.5) * 0.76, 0.17, 6.53 + 0.13 * cos(plank * 1.38))
		var end := left + Vector3.BACK * (2.28 + 0.22 * sin(plank * 4.2))
		var width := Vector3.RIGHT * 0.74
		var oak := Color("aa6133").lightened(0.071 * (plank % 4))
		var rim := oak.darkened(0.38)
		_panel(left, end, end + width, left + width, oak, oak.darkened(0.27))
		_panel(end, end + Vector3.DOWN * 0.1, end + width + Vector3.DOWN * 0.1, end + width, rim, bed_dark)
		_panel(left + width, end + width, end + width + Vector3.DOWN * 0.1, left + width + Vector3.DOWN * 0.1, rim, bed_dark)
		_panel(left, left + Vector3.DOWN * 0.1, end + Vector3.DOWN * 0.1, end, rim, bed_dark)
		for corner: Vector3 in [left + Vector3.BACK * 0.19, end + Vector3.FORWARD * 0.19]:
			_turned(corner + width * 0.5, Basis.IDENTITY, [[0.003, 0.067, INK], [0.024, 0, BRASS]], 6)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var edge := Vector3(side * (4.42 + 0.18 * (i % 2)), 0.1, 6.6 + i * 0.78)
			_oval(edge, Vector3(0.36, 0.09, 0.28), Color("6e5a49").lightened(0.1 * float(i % 2)), 6)
			for stem in 2:
				var reach := Vector3.BACK.rotated(Vector3.UP, side * 1.2 + stem * 1.6)
				_leaf(edge, reach * 0.38, 0.34 + 0.08 * stem, 0.12, LEAVES[stem])
	for step in 8:
		var foot := Vector3(0.5 * cos(step * 2.8) - step * 0.23, 0.18, 10.7 - step * 1.42)
		_paw(foot, Basis(Vector3.UP, 0.25 + 0.2 * sin(step * 2.4)).scaled(Vector3.ONE * 0.83))
