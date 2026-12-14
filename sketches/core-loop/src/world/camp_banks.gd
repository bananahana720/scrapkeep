extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_layout.gd")
const Palette := preload("res://src/core/palette.gd")
const ROCK := Color("bc7448")
const OCHRE := Color("d59154")
const PATH := Color("edbe82")
const TURF := Color("8ac542")
const MOSS := Color("3a9147")
const TRACK := Layout.TRACK
const SPRING := Layout.SPRING
const REAR := Vector3(0.8, 0.0, -45.8)
const PALMS := [
	[TRACK + Vector3(-3.55, 0, -3.1), 1.13, -0.39], [TRACK + Vector3(-2.6, 0, -3.8), 0.66, 0.26],
	[SPRING + Vector3(3.44, 0, -2.7), 0.75, 0.31], [REAR + Vector3(-4, 5.4, 0), 1.6, -0.28],
	[REAR + Vector3(7, 5.4, 1), 1.26, 0.39], [REAR + Vector3(5, 5.4, 2), 0.83, 0.16],
	[REAR + Vector3(12, 5.4, 3.1), 0.88, 0.47], [REAR + Vector3(11, 5.4, 3.2), 0.57, -0.34],
]
const CROSS := [
	[-20.9, 0, 0.51], [-19, 0.36, 0.7], [-17.5, 1.54, 0.86], [-16.4, 2.65, 0.94],
	[-15.45, TRACK.y, 0.99], [-13.5, TRACK.y, 1.04], [-10, TRACK.y, 1], [-7.6, TRACK.y, 0.93],
	[-6.6, 3.08, 0.88], [-5.6, 2.28, 0.89], [-4.6, 1.89, 0.94], [-3.5, 1.82, 1],
	[0, 1.82, 1], [3.5, 1.82, 1], [4.55, 1.89, 1], [5.6, 2.06, 1.04], [6.8, 2.67, 1.02],
	[7.8, SPRING.y, 1.04], [11, SPRING.y, 1], [13, SPRING.y, 0.97], [15.5, SPRING.y, 0.94],
	[16.8, 2.43, 0.89], [18, 1.34, 0.75], [20, 0.32, 0.66], [22, 0, 0.55],
]
const RIDGE := [
	[-11.7, 0], [-10, 0.103], [-8.6, 0.34], [-7.9, 0.52], [-7.5, 0.62], [-6.45, 0.84],
	[-5.5, 0.96], [-4.6, 1], [-1, 1], [2.8, 1], [4.6, 1], [5.54, 0.96], [6.3, 0.87],
	[6.9, 0.75], [7.6, 0.55], [7.99, 0.45], [8.85, 0.26], [10.4, 0.074], [12.5, 0],
]
const OUTCROP := [
	[0, 5.4, TURF, 0], [0.41, 5.4, TURF, 0], [0.51, 5.07, MOSS, 0.2], [0.54, 4.81, MOSS, 0.32],
	[0.58, 4.13, ROCK, 0.4], [0.69, 2.68, OCHRE, 0.51], [0.72, 2.45, ROCK, 0.51],
	[0.84, 0.72, ROCK, 0.28], [1, -0.17, OCHRE, 0],
]


func build(root: Node3D) -> void:
	_begin()
	for span in CROSS.size() - 1:
		for row in RIDGE.size() - 1:
			var colour := _stratum(span, row)
			_panel(_point(span, row), _point(span + 1, row), _point(span + 1, row + 1), _point(span, row + 1),
				colour, colour.darkened(0.04))
	_outcrop()
	var surface := _finish()
	var earth := paint()
	earth.albedo_texture = Palette.painted_texture(256)
	earth.uv1_triplanar = true
	earth.uv1_scale = Vector3(0.15, 0.24, 0.15)
	var ridge := _ride(root, "PlayRidge", Layout.ridge(), surface, earth)
	_begin()
	_circuit()
	_trail()
	for palm: Array in PALMS:
		_palm(palm[0], palm[1], palm[2])
	for span in range(3, CROSS.size() - 3):
		if absf(CROSS[span][0]) < 5.0:
			continue
		for row in [5, 12, 13]:
			var base := _point(span, row)
			_tuft(base, 0.44 + 0.27 * sin(span * 7.9 + row))
	for edge in 24:
		_tuft(_rim(edge, 2), 1.2 + 0.64 * sin(edge * 2.9))
		if edge % 4 != 0:
			_tuft(_rim(edge, 6), 0.86 + 0.31 * cos(edge * 4.6))
	for span in range(3, CROSS.size() - 3):
		if absf(CROSS[span][0]) <= 3.5:
			continue
		for row in [4, 6, 11, 14]:
			_meadow(_point(span, row), span * 3.15 + row)
	_mount(ridge, "Canopy", _finish())


func _point(span: int, row: int) -> Vector3:
	var section: Array = CROSS[span]
	var profile: Array = RIDGE[row]
	var across: float = section[0]
	var rough := smoothstep(3.5, 7.0, absf(across))
	var high: float = section[1] * profile[1]
	var burial := 0.16 * (1.0 - smoothstep(0.0, 0.6, high))
	var lateral := 0.18 * sin(span * 1.52 + row * 0.18) * rough
	if absf(across) == 3.5:
		lateral = 0.29 * sin(row * 1.15 + across * 0.5) - 0.21 * signf(across)
	var along := 0.06 * cos(span * 1.25 + row * 1.9) * rough
	return Vector3(across + lateral, high - burial, profile[0] * section[2] + along)


func _stratum(span: int, row: int) -> Color:
	var across: float = absf((CROSS[span][0] + CROSS[span + 1][0]) * 0.5)
	var wear := 0.06 * (1.0 + sin(span * 5.66 + row * 13.92))
	if across < 3.5:
		return PATH.darkened(wear * 0.6)
	if row >= 5 and row <= 12 and across < 16.8:
		return TURF.lerp(MOSS, wear * 4.0 + (0.35 if row == 12 or row == 5 else 0.0))
	if row == 3 or row == 14:
		return PATH.darkened(0.14 + wear)
	return (ROCK if row % 3 else OCHRE).darkened(wear)


func _rim(edge: int, layer: int) -> Vector3:
	var angle := TAU * (edge % 24) / 24.0
	var shelf := smoothstep(0.55, 1.0, cos(angle - 0.38))
	var radius: float = OUTCROP[layer][0] * (1.0 + 0.093 * sin(angle * 5.0) + 0.075 * cos(angle * 7.0) + shelf * 0.76)
	var erosion: float = sin(angle * 4.0) * OUTCROP[layer][3]
	return REAR + Vector3(21 * radius * cos(angle), OUTCROP[layer][1] + erosion, 13 * radius * sin(angle))


func _outcrop() -> void:
	for edge in 24:
		for layer in OUTCROP.size() - 1:
			var tint: Color = OUTCROP[layer][2]
			_panel(_rim(edge, layer), _rim(edge, layer + 1), _rim(edge + 1, layer + 1), _rim(edge + 1, layer),
				tint.darkened(0.06 * (1.0 + sin(edge + layer))), tint)


func _circuit() -> void:
	var paint := [Color("ff5935"), CREAM, Color("ffb81a"), Color("ee6537"), CREAM, ENAMEL]
	var rings := [0, 1.28, 1.45, 2.42, 3.5, 3.68, 3.81]
	for edge in 36:
		var start := Vector3.RIGHT.rotated(Vector3.UP, -TAU * edge / 36.0)
		var end := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (edge + 1) / 36.0)
		var hub := TRACK + Vector3.UP * 0.027
		for band in paint.size():
			var ink: Color = CREAM if band == 3 and edge % 3 == 0 else paint[band]
			_panel(hub + start * rings[band], hub + start * rings[band + 1], hub + end * rings[band + 1],
				hub + end * rings[band], ink, ink)


func _trail() -> void:
	var pads := [Vector3(0, 0.37, 0.12), Vector3(-0.38, 0.14, -0.15), Vector3(-0.15, 0.15, -0.37),
		Vector3(0.15, 0.15, -0.37), Vector3(0.38, 0.14, -0.15)]
	var strides := [[16, 0.5], [13, 0.5], [10, 0.5], [9, 0.45], [8, 0.84], [8, 0.29], [7, 0.62], [5, 0.52], [2, 0.03]]
	for index in strides.size():
		var row: int = strides[index][0]
		var rear := _point(12, row)
		var front := _point(12, row + 1)
		var along := rear.direction_to(front)
		var normal := along.cross(Vector3.RIGHT)
		var step := -0.49 if index % 2 else 0.49
		var centre := rear.lerp(front, strides[index][1]) + Vector3.RIGHT * (step + sin(0.72 * index)) + normal * 0.028
		var axes := Basis(Vector3.RIGHT, normal, along).rotated(normal, step * 0.49)
		for pad: Vector3 in pads:
			var middle := centre + axes * Vector3(pad.x, 0, pad.z)
			var ring := axes.scaled_local(Vector3(pad.y, 1, pad.y * 0.89))
			_turned(middle, ring, [[0, 1, ROCK], [0.005, 0, LEATHER]], 8)


func _meadow(at: Vector3, phase: float) -> void:
	for blade in 19:
		var angle := phase + blade * 2.4
		var width := 0.09 + 0.042 * sin(phase * blade)
		var foot := at + Vector3(0.72 * sin(angle), -0.14, 0.27 * cos(angle)) * (1.0 - 0.05 * blade)
		var offset := Vector3(width, 0, 0).rotated(Vector3.UP, angle)
		var tip := foot + offset * 2.8 + Vector3.UP * (0.34 + width * 2.3)
		_panel(foot - offset, foot + offset, tip, tip, MOSS.darkened(0.3), TURF.lightened(width * 3.0))
		if blade == 4 or blade == 13:
			_oval(tip, Vector3(0.085, 0.14, 0.085), BRASS if blade == 4 else CREAM, 5)


func _tuft(base: Vector3, size: float) -> void:
	for blade in 11:
		var reach := Vector3.BACK.rotated(Vector3.UP, blade * 2.4 + base.x) * (size * (1.64 - blade * 0.084))
		_leaf(base - Vector3.UP * 0.12, reach, size * (0.84 + 0.104 * blade), size * 0.32, LEAVES[blade % 4])


func _palm(at: Vector3, size: float, lean: float) -> void:
	var trunk := Basis(Vector3.BACK, -lean) * Basis.from_scale(Vector3.ONE * size)
	var rings := [[-0.4, 0.62, LEATHER], [0.44, 0.46, ROCK]]
	for section in 8:
		var height := 0.97 + 0.67 * section
		rings.append([height, 0.37, LEATHER])
		rings.append([height + 0.08, 0.43, OCHRE])
		rings.append([height + 0.2, 0.39, ROCK])
	_turned(at, trunk, rings, 8)
	var crown := at + trunk.y * 5.88
	for blade in 14:
		var direction := Vector3.BACK.rotated(Vector3.UP, blade * 2.4 + lean)
		var reach := direction * size * (5.4 - blade * 0.22)
		var side := direction.cross(Vector3.UP) * size
		var colour: Color = LEAVES[blade % 4]
		var fold := crown
		var fringe := Vector3.ZERO
		var droop := Vector3.ZERO
		for joint in 6:
			var part := (joint + 1) / 6.0
			var next := crown + reach * part + Vector3.UP * size * part * (4.4 + 0.26 * blade - 6.35 * part)
			var width := sin(part * PI) * 1.06
			var spread := side * width
			var slope := (direction * 0.47 - Vector3.UP * 0.41) * width * size
			_panel(fold, fold + droop + fringe, next + slope + spread, next, colour.darkened(0.32), colour.darkened(0.15))
			_panel(fold, next, next + slope - spread, fold + droop - fringe, colour.darkened(0.1), colour)
			fold = next
			fringe = spread * 0.61
			droop = slope * 0.69
	for nut in 3:
		var offset := Vector3(0, -0.27, 0.46).rotated(Vector3.UP, nut * 2.1)
		_oval(crown + offset * size, Vector3.ONE * size * 0.39, BRASS, 6)
	_tuft(at, size * 1.2)
