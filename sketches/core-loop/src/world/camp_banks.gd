extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const Palette := preload("res://src/core/palette.gd")
const ROCK := Color("bc7448")
const OCHRE := Color("d59154")
const PATH := Color("edbe82")
const TURF := Color("8ac542")
const MOSS := Color("3a9147")
const TRACK := Layout.TRACK
const SPRING := Layout.SPRING
const REAR := Vector3(0.8, 0.0, -45.8)
const BOWL := [[193, 0, ROCK], [198, 0.07, OCHRE], [207, 0.58, ROCK], [211, 0.86, MOSS],
	[215, 1, TURF], [218, 1, PATH], [223, 1, PATH], [226, 0.95, MOSS], [234, 0.47, ROCK], [242, 0.06, OCHRE], [247, 0, ROCK]]
const SECTORS := 128
const PALMS := [
	[Vector3(-19, 0, -41), 1.37, -0.56], [Vector3(36, 0, -22), 1.29, 0.51],
	[SPRING + Vector3(3.44, 0, -2.7), 0.75, 0.31], [REAR + Vector3(-4, 5.4, 0), 1.6, -0.28],
	[REAR + Vector3(7, 5.4, 1), 1.26, 0.39], [REAR + Vector3(5, 5.4, 2), 0.83, 0.16],
	[REAR + Vector3(12, 5.4, 3.1), 0.88, 0.47], [REAR + Vector3(11, 5.4, 3.2), 0.57, -0.34],
]
const CROSS := [
	[-20.9, 0, 0.51], [-19, 0.36, 0.7], [-17.5, 1.54, 0.86], [-16.4, 2.65, 0.94],
	[-15.45, TRACK.y, 0.99], [-13.5, TRACK.y, 1.04], [-10, TRACK.y, 1], [-7.6, TRACK.y, 1],
	[-6.05, TRACK.y, 1.03], [-5.25, 3.05, 1], [-4.25, 2.12, 1], [-3.5, 1.82, 1],
	[0, 1.82, 1], [3.5, 1.82, 1], [4.32, 1.96, 1], [5.24, 2.56, 1.04], [6.0, SPRING.y, 1.02],
	[8.7, SPRING.y, 1.04], [11, SPRING.y, 1], [13, SPRING.y, 0.97], [15.5, SPRING.y, 0.94],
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

var _water: ShaderMaterial


static func tea_gardens() -> Array[Transform3D]:
	var height: float = OUTCROP[0][1]
	var gardens: Array[Transform3D] = [Layout.ridge().translated_local(REAR + Vector3(-5.7, height, 2.55)).rotated_local(Vector3.UP, 0.32)]
	for index in [1, 4, 7, 10]:
		var terrace: Array = Layout.TERRACES[index]
		var summit: Vector3 = terrace[0] + Vector3.UP * height * terrace[2].y
		gardens.append(Layout.place(summit, Layout.yaw_to_centre(summit.x, summit.z)))
	return gardens


func build(root: Node3D) -> void:
	_begin()
	for span in CROSS.size() - 1:
		for row in RIDGE.size() - 1:
			var wear := 0.048 * (1.0 + sin(span * 5.66 + row * 13.92))
			for corner: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.ZERO, Vector2i.ONE, Vector2i.DOWN]:
				var point := _point(span + corner.x, row + corner.y)
				_vertex(point, _ground_cover(point, row + corner.y).darkened(wear))
	_outcrop(Transform3D.IDENTITY)
	var bank := Layout.ridge().affine_inverse() * Transform3D(Basis.from_scale(Vector3(1.31, 1.12, 1.09)), Layout.FERN_BANK)
	bank = bank.translated_local(-REAR)
	_outcrop(bank)
	var surface := _finish()
	var earth := paint()
	earth.albedo_texture = Palette.painted_texture(256)
	earth.uv1_triplanar = true
	earth.uv1_scale = Vector3(0.15, 0.24, 0.15)
	var ridge := _ride(root, "PlayRidge", Layout.ridge(), surface, earth)
	_begin()
	_circuit()
	_forks()
	_trail()
	for palm: Array in PALMS:
		_palm(palm[0], palm[1], palm[2])
	_palm(_rim(2, 4), 1.47, -0.39)
	_palm(_rim(2, 5), 0.87, 0.26)
	for span in range(3, CROSS.size() - 3):
		if absf(CROSS[span][0]) < 5.0:
			continue
		for row in [5, 12, 13]:
			var base := _point(span, row)
			_tuft(base, 0.44 + 0.27 * sin(span * 7.9 + row))
	for edge in 24:
		_tuft(_rim(edge, 2), 1.2 + 0.64 * sin(edge * 2.9))
		_tuft(bank * _rim(edge, 3), 2.14 + 0.82 * cos(edge * 2.7))
		if edge % 3 == 1:
			_tuft(bank * _rim(edge, 6), 2.71 + 0.7 * sin(edge * 1.88))
		if edge % 4 != 0:
			_tuft(_rim(edge, 6), 0.86 + 0.31 * cos(edge * 4.6))
	for span in range(3, CROSS.size() - 3):
		if absf(CROSS[span][0]) <= 3.5:
			continue
		for row in [2, 4, 6, 11, 14, 16]:
			_meadow(_point(span, row), span * 3.15 + row)
	for side in [11, 13]:
		for row in range(1, RIDGE.size() - 1):
			var foot := _point(side, row)
			var scatter := sin(foot.x * 7.4 + row * 23.1)
			var stone := Vector3(0.23 + 0.12 * scatter, 0.088, 0.32 + 0.11 * scatter)
			_oval(foot, stone, OCHRE.lerp(PATH, 0.47 + scatter * 0.44), 6)
			if scatter > -0.2:
				_meadow(foot.lerp(_point(side, row + 1), 0.4), row * 1.56)
	_mount(ridge, "Canopy", _finish())
	_perimeter(root, earth)
	_tool.clear()


func _perimeter(root: Node3D, earth: Material) -> void:
	_begin()
	var islands: Array[Transform3D] = []
	for row: Array in Layout.TERRACES:
		var island := Layout.place(row[0], deg_to_rad(row[1])).scaled_local(row[2]).translated_local(-REAR)
		_outcrop(island)
		islands.append(island)
	var last := _section(0)
	for index in range(1, SECTORS + 1):
		var next := _section(index % SECTORS)
		for layer in BOWL.size() - 1:
			var ink: Color = BOWL[layer][2]
			_panel(last[layer], last[layer + 1], next[layer + 1], next[layer], ink.darkened(0.09), ink)
		last = next
	var circuit := _ride(root, "OuterCircuit", Transform3D.IDENTITY, _finish(), earth)
	_begin()
	for index in islands.size():
		var island := islands[index]
		for edge in range(index % 3, 24, 3):
			_tuft(island * _rim(edge, 2 if edge % 2 else 5), 2.15 + sin(edge * 2.9 + index))
		for tree in 1 + index % 3:
			var base := island * _rim((index * 7 + tree * 2) % 24, 1)
			_palm(base, 1.75 + 0.68 * cos(index + tree * 2.4), sin(index + tree * 3.47) * 0.41)
	for index in SECTORS:
		var points := _section(index)
		for layer in [3, 8]:
			if (index + layer) % 3 == 0:
				_tuft(points[layer], 3.7 + 1.54 * cos(index * 4.1 + layer))
	var orchard := _mount(circuit, "Orchard", _finish())
	orchard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _section(index: int) -> PackedVector3Array:
	var angle := TAU * index / SECTORS
	var crest := 8.6 + 2.0 * cos(7 * angle) + 1.4 * sin(12 * angle)
	var bend := sin(5 * angle) * 3.8 + cos(9 * angle) * 1.7
	var points := PackedVector3Array()
	for layer: Array in BOWL:
		points.append(Layout.at(rad_to_deg(angle), layer[0] + bend) + Vector3.UP * (crest * layer[1] - 0.13))
	return points


func build_spillway(parent: Node3D) -> void:
	var ridge := Layout.ridge()
	var pond := Vector3(52.35, 0.018, -22.8)
	var spill := ridge * _rim(4, 1).lerp(_rim(5, 1), 0.5)
	var pipe := Basis.looking_at(pond - spill, Vector3.UP) * Basis(Vector3.RIGHT, -PI / 2.0)
	_begin()
	_turned(spill + Vector3.UP * 0.52, pipe, [[-5.4, 1.51, INK], [-3.6, 1.53, LEATHER], [-3.46, 1.68, BRASS],
		[-3.17, 1.68, ROCK], [-3.08, 1.47, INK], [-0.39, 1.49, ENAMEL], [-0.35, 1.67, BRASS],
		[0, 1.67, LEATHER], [0, 1.34, BRASS], [-0.41, 1.26, INK], [-0.44, 0.0, INK]], 16)
	for edge in [4, 5]:
		for layer in [2, 4, 6, 7]:
			_tuft(ridge * _rim(edge, layer), 0.84 + 0.39 * cos(edge * 2.4 + layer))
	for index in 17:
		var stone := pond + Vector3(4.2 * cos(index * 2.4), 0, 4.75 * sin(index * 2.4))
		_oval(stone, Vector3(0.67, 0.27 + 0.12 * sin(index), 0.54), INK.lerp(ROCK, 0.25), 6)
		if index % 3 == 1:
			_tuft(stone, 0.71)
	_mount(parent, "Intake", _finish())
	_begin()
	for layer in range(1, OUTCROP.size() - 1):
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
			var row := layer + corner.y
			var point := ridge * _rim(4 + corner.x, row) + Vector3.UP * 0.052
			point.y = maxf(0.04, point.y)
			_tool.set_uv(Vector2(corner.x * 2 - 1, 1.0 - point.y / 5.5))
			_vertex(point, Color.WHITE)
	for index in 32:
		for edge: int in [index, index + 1, -1]:
			var angle := TAU * edge / 32.0
			var ray := Vector2(cos(angle), sin(angle)) if edge >= 0 else Vector2.ZERO
			_tool.set_uv(ray)
			_vertex(pond + Vector3(4.3 * ray.x, 0, 4.82 * ray.y), Color.BLACK)
	var flow := _mount(parent, "Spillway", _finish())
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water = ShaderMaterial.new()
	_water.shader = preload("res://src/world/camp_spillway.gdshader")
	flow.material_override = _water


func flow_water(clock: float) -> void:
	_water.set_shader_parameter("clock", clock)


static func trail_height(along: float) -> float:
	for row in RIDGE.size() - 1:
		if along >= RIDGE[row][0] and along <= RIDGE[row + 1][0]:
			var fraction := inverse_lerp(RIDGE[row][0], RIDGE[row + 1][0], along)
			return maxf(0.1, lerpf(_point(12, row).y, _point(12, row + 1).y, fraction))
	return 0.1


static func _point(span: int, row: int) -> Vector3:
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
	var offset := TRACK.z if across < 0.0 else SPRING.z
	return Vector3(across + lateral, high - burial, profile[0] * section[2] + along + offset * smoothstep(3.5, 9.7, absf(across)))


func _ground_cover(point: Vector3, row: int) -> Color:
	var scatter := sin(point.x * 2.31 + point.z * 1.77)
	var slope := minf(RIDGE[row][1], point.y * 0.55)
	var grass := MOSS.lerp(TURF, clampf(slope * 0.86 + scatter * 0.26, 0.0, 1.0))
	var loam := OCHRE.lerp(grass, smoothstep(-0.11, 0.54, slope + scatter * 0.18))
	return PATH.lerp(loam, smoothstep(2.7, 5.05, absf(point.x) + 0.49 * scatter))


func _rim(edge: int, layer: int) -> Vector3:
	var angle := TAU * (edge % 24) / 24.0
	var shelf := smoothstep(0.55, 1.0, cos(angle - 0.38))
	var radius: float = OUTCROP[layer][0] * (1.0 + 0.093 * sin(angle * 5.0) + 0.075 * cos(angle * 7.0) + shelf * 0.76)
	var erosion: float = sin(angle * 4.0) * OUTCROP[layer][3]
	return REAR + Vector3(21 * radius * cos(angle), OUTCROP[layer][1] + erosion, 13 * radius * sin(angle))


func _outcrop(pose: Transform3D) -> void:
	for edge in 24:
		for layer in OUTCROP.size() - 1:
			var tint: Color = OUTCROP[layer][2]
			_panel(pose * _rim(edge, layer), pose * _rim(edge, layer + 1), pose * _rim(edge + 1, layer + 1), pose * _rim(edge + 1, layer),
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


func _forks() -> void:
	for span in [8, 9, 10, 13, 14, 15, 16]:
		var left := _point(span, 8) + Vector3.UP * 0.042
		var right := _point(span + 1, 8) + Vector3.UP * 0.042
		var down := _point(span, 9) - _point(span, 8)
		var far := _point(span + 1, 9) - _point(span + 1, 8)
		if span < 11:
			for stripe in 5:
				var ink := CREAM if (stripe + span) % 2 else Color("e75720")
				var start := 0.21 + stripe * 0.148
				_panel(left + down * start, right + far * start, right + far * (start + 0.148), left + down * (start + 0.148), ink, ink)
		else:
			for side: float in [-1.0, 1.0]:
				var tip := right + far * 0.55
				var wing := left.lerp(right, 0.34) + down.lerp(far, 0.34) * (0.55 + 0.36 * side)
				var back := (left - right) * 0.34
				_panel(tip, wing, wing + back, tip + back, CREAM, ENAMEL)


func _trail() -> void:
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
		_paw(centre, axes)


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
