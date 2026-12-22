extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Braid := preload("res://assets/shaders/island_braid.gdshader")

var eye: Node3D
var _rims: Array[MeshInstance3D] = []
var _ropes: Array[Node3D] = []
var _lines: Array[MeshInstance3D] = []
var _dyes: Array = []
var _braids: Array = []
var _knot := 0
var _cord_radius := 0.0
var _tail: Array[MeshInstance3D] = []
var _winches: Array[Node3D] = []
var _tops: Array = []
var _wind: Node3D
var _lash: MeshInstance3D
var _dark := _dye(Palette.CHARCOAL)
var _gold := _dye(Palette.AMBER)
var _shine := _dye(Palette.ANCIENT)


static func _dye(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Braid
	mat.set_shader_parameter("dye", color)
	return mat


func build(terrain, feet: Array, tops: Array, radius: float, aperture: float) -> void:
	name = "Moorings"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_tops = tops
	_cord_radius = radius * 0.48
	for i in feet.size():
		var foot: Vector3 = feet[i]
		foot.y = terrain.height(foot.x, foot.z)
		var rope := Node3D.new()
		rope.name = "Braid%d" % (i + 1)
		add_child(rope)
		_ropes.append(rope)
		var dyes := [_dye(Palette.CHARCOAL), _dye(Palette.SAND), _dye(Palette.AMBER)]
		_dyes.append(dyes)
		var braid := []
		_braids.append(braid)
		for j in 3:
			var strand_points := PackedVector3Array([foot])
			braid.append(strand_points)
			var prev := foot
			for k in range(1, 13):
				var angle := TAU * (float(j) / 3.0 + k / 8.0)
				var end := foot.lerp(tops[i], k / 12.0)
				end += Vector3(cos(angle), 0, sin(angle)) * radius * 0.52
				var strand := _mesh(rope, CylinderMesh.new(), dyes[j], "Strand")
				_span(strand, prev, end, _cord_radius)
				strand_points.append(end)
				prev = end
		_lines.append(_mesh(rope, CylinderMesh.new(), dyes[1], "Tie"))
		var drum := _mesh(rope, CylinderMesh.new(), _dark, "Winch")
		drum.position = foot + Vector3.UP * 2.0
		drum.scale = Vector3(radius, 2.5, radius)
		_winches.append(drum)
		for j in 2:
			var band := _ring(drum, 1.12, 0.9, _gold, "Tooth")
			band.position.y = j * 1.2 - 0.5
	_lash = _mesh(self, CylinderMesh.new(), _dye(Color.WHITE), "Whip")
	_lash.visible = false
	_wind = Node3D.new()
	_wind.name = "Updraft"
	add_child(_wind)
	_wind.visible = false
	for i in 6:
		var streak := _mesh(_wind, CylinderMesh.new(), _shine, "Stream")
		streak.scale = Vector3(0.12, 3.5, 0.12)
	eye = Node3D.new()
	eye.name = "Eye"
	add_child(eye)
	for i in 3:
		var rim := _ring(eye, aperture - i * 2.0, aperture - i * 2.0 - 1.5, _dark, "Iris")
		rim.rotation.x = PI / 2
		rim.position.z = i * 0.9
		_rims.append(rim)


func pose(point: Vector3, ball: Vector3, index: int, opened: bool, stamp: float, rig) -> void:
	eye.global_position = point
	var aim := ball - point
	if aim.cross(Vector3.UP).length() > 0.1:
		eye.look_at(point + aim, Vector3.UP, true)
	eye.rotate_object_local(Vector3.UP, PI * smoothstep(0.0, 0.5, stamp))
	for i in _ropes.size():
		_rims[i].visible = i >= index
		_rims[i].material_override = (_shine if opened else _gold) if i == index else _dark
		if _ropes[i].visible and is_instance_valid(rig):
			_span(_lines[i], _tops[i], rig.tie_point(_tops[i]), 4.5)


func updraft(ball: Vector3, active: bool, clock: float) -> void:
	_wind.visible = active
	if active:
		_wind.position = ball
		for i in 6:
			var streak := _wind.get_child(i) as Node3D
			streak.position = Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6.0 + clock) * 8.0
			streak.position.y = fposmod(clock * 16.0 + 7.0 * i, 24.0) - 4.0


func loosen(index: int) -> void:
	_winches[index].get_child(1).visible = false
	_winches[index].rotation.z = 0.35


func part_braid(index: int, height: float) -> void:
	var path: PackedVector3Array = _braids[index][0]
	_knot = clampi(roundi(inverse_lerp(path[0].y, path[12].y, height) * 12.0), 2, 10)


func _petal(path: PackedVector3Array, joint: int, upper: bool, spread: Vector3, amount: float) -> Vector3:
	# Pinned ends and two free tips per strand. Both tips curl toward the anchor
	# as they fan out, leaving the path through the impact point empty.
	var length := 12 - _knot if upper else _knot
	var u := 1.0 - absf(joint - _knot) / length
	var back := (path[12 if upper else 0] - path[_knot]).normalized()
	return path[joint] + (spread * 18.0 + back * (u * 13.0)) * u * u * amount


func fray(index: int, t: float, base: Vector3, direction: Vector3, reach: float) -> void:
	_lash.visible = t > 0.55 and t < 1.0
	if _lash.visible:
		var angle := (1.0 - smoothstep(0.55, 1.0, t)) * PI * 0.5
		_span(_lash, base, base + (Vector3.UP * sin(angle) + direction * cos(angle)) * reach, 2.8)
	var rope := _ropes[index]
	for dye in _dyes[index]:
		dye.set_shader_parameter("fray", smoothstep(0.0, 0.35, t))
	var amount := smoothstep(0.0, 0.55, t)
	for j in 3:
		var path: PackedVector3Array = _braids[index][j]
		var spread := (path[_knot] - path[0].lerp(path[12], _knot / 12.0)).slide(Vector3.UP).normalized()
		for k in 12:
			var strand := rope.get_child(j * 12 + k) as MeshInstance3D
			var start := _petal(path, k, k >= _knot, spread, amount)
			var end := _petal(path, k + 1, k >= _knot, spread, amount)
			_span(strand, start, end, _cord_radius)
	rope.visible = t < 1.0


func break_chain(at: Vector3) -> void:
	_wind.visible = false
	_lash.visible = false
	for rope in _ropes:
		rope.visible = false
	for i in 15:
		var link := _ring(self, 1.65, 1.05, _gold if i % 4 == 0 else _dark, "LooseLink")
		link.position = at
		_tail.append(link)


func tumble(point: Vector3, t: float) -> void:
	var previous := eye.global_position
	eye.global_position = point
	eye.rotation = Vector3(-TAU * t, 0.0, PI * t)
	eye.scale = Vector3.ONE * (1.0 - 0.6 * smoothstep(0.08, 0.8, t))
	# Pay out the links in sequence. A stretched link follows its neighbour,
	# while a slack one drops into the cloud.
	var anchor := point
	for i in _tail.size():
		var link := _tail[i]
		var old := link.position
		var slack := Vector3.UP * (1.0 - smoothstep(0.0, 0.32, t)) * 3.0
		var axis := (old - anchor + slack + Vector3.DOWN * 0.06).normalized()
		if axis.length_squared() < 0.5:
			axis = (previous - point).normalized()
		if axis.length_squared() < 0.5:
			axis = Vector3.UP
		link.position = anchor + axis * 2.0
		var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
		var normal := side.rotated(axis, PI * 0.5 * (i % 2))
		link.basis = Basis(axis * 1.55, normal, axis.cross(normal))
		anchor += axis * 4.0


func weight() -> Node3D:
	var stone := _mesh(self, CylinderMesh.new(), _dark, "Ballast")
	stone.scale = Vector3(3.5, 2.5, 3.5)
	_ring(stone, 1.1, 0.85, _gold, "Band")
	return stone


static func _span(part: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	part.transform = Transform3D(Basis(x * radius, (b - a) * 0.55, x.cross(y) * radius), a.lerp(b, 0.5))


static func _ring(parent: Node, outer: float, inner: float, mat: Material, label: String) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.outer_radius = outer
	ring.inner_radius = inner
	ring.rings = 32
	ring.ring_segments = 8
	return _mesh(parent, ring, mat, label)


static func _mesh(parent: Node, shape: Mesh, mat: Material, label: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	if shape is CylinderMesh:
		shape.top_radius = 1.0
		shape.bottom_radius = 1.0
		shape.radial_segments = 8
	piece.mesh = shape
	piece.material_override = mat
	parent.add_child(piece, true)
	return piece
