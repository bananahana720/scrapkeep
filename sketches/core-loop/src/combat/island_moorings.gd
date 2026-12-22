extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Strands := preload("res://src/combat/island_strands.gd")
const Braid := preload("res://assets/shaders/island_braid.gdshader")

const MODEL := "res://assets/models/world_three/iw_%s.glb"

var eye: Node3D
var _shapes := {}
var _iron := _dye(Color.WHITE)
var _rims: Array[MeshInstance3D] = []
var _ropes: Array[Node3D] = []
var _lines: Array[MeshInstance3D] = []
var _strands: Array[Strands] = []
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


# Single-mesh pieces share their geometry. The jointed winch and ballast
# keep their authored hierarchy, including the two separate teeth.
func _shape(key: String) -> Mesh:
	if not _shapes.has(key):
		var scene := load(MODEL % key) as PackedScene
		var model := scene.instantiate()
		var pieces := model.find_children("*", "MeshInstance3D", true, false)
		_shapes[key] = pieces[0].mesh
		model.free()
	return _shapes[key]


func _hardware(key: String) -> Node3D:
	var scene := load(MODEL % key) as PackedScene
	var model := scene.instantiate() as Node3D
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _iron
	return model


func build(terrain, feet: Array, tops: Array) -> void:
	name = "Moorings"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_tops = tops
	for cord in Strands.CORDS:
		for suffix in ["", "_lod1", "_lod2"]:
			_shape("strand_" + cord + suffix)
	for i in feet.size():
		var foot: Vector3 = feet[i]
		var deck: float = terrain.height(foot.x, foot.z)
		var on_deck := deck > foot.y - 8.0
		if on_deck:
			foot.y = deck
		var rope := Node3D.new()
		rope.name = "Braid%d" % (i + 1)
		add_child(rope)
		_ropes.append(rope)
		var cords := Strands.new()
		cords.name = "Cords"
		rope.add_child(cords)
		cords.build(foot, tops[i], _shapes)
		_strands.append(cords)
		_lines.append(_mesh(rope, _shape("tie"), _iron, "Tie"))
		var drum := _hardware("winch")
		drum.name = "Winch"
		rope.add_child(drum)
		drum.position = foot + Vector3.UP * 2.0
		# A rope that comes up out of the cloud is tied somewhere below it.
		drum.visible = on_deck
		_winches.append(drum)
	_lash = _mesh(self, _shape("whip"), _iron, "Whip")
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
		var diameter := 26 - 4 * i
		var metal := _dye(Color.WHITE)
		metal.set_shader_parameter("eye_radius", diameter * 0.5)
		var rim := _mesh(eye, _shape("eye_ring_%d" % diameter), metal, "Iris")
		rim.position.z = i * 0.9
		_rims.append(rim)


func pose(point: Vector3, ball: Vector3, gone: Array[bool], hits: int, opened: bool, rig) -> void:
	eye.global_position = point
	var aim := ball - point
	if aim.cross(Vector3.UP).length() > 0.1:
		eye.look_at(point + aim, Vector3.UP, true)
	for i in _ropes.size():
		_rims[i].visible = i >= hits
		var light := (1.9 if opened else 0.45) if i == hits else 0.0
		_rims[i].material_override.set_shader_parameter("inner_light", light)
		if _ropes[i].visible:
			_strands[i].detail(ball)
			if is_instance_valid(rig):
				_span(_lines[i], _tops[i], rig.tie_point(_tops[i]), 9.0)


func updraft(ball: Vector3, active: bool, clock: float) -> void:
	_wind.visible = active
	if active:
		_wind.position = ball
		for i in 6:
			var streak := _wind.get_child(i) as Node3D
			streak.position = Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6.0 + clock) * 8.0
			streak.position.y = fposmod(clock * 16.0 + 7.0 * i, 24.0) - 4.0


func loosen(index: int) -> void:
	_swap_winch(index, "winch_one_broken")


func _swap_winch(index: int, key: String) -> void:
	var old := _winches[index]
	var drum := _hardware(key)
	drum.position = old.position
	drum.visible = old.visible
	old.free()
	drum.name = "Winch"
	_ropes[index].add_child(drum)
	_winches[index] = drum


func pluck(index: int, direction: Vector3, progress: float) -> void:
	var pull := sin(PI * progress) * cos(TAU * progress)
	_strands[index].bend(direction * pull * 12.0)
	_winches[index].rotation.x = pull * 0.26


func part_braid(index: int, height: float) -> void:
	_swap_winch(index, "winch_both_broken")
	_strands[index].cut(height, _shape("strand_torn"))


func fray(index: int, t: float, base: Vector3, direction: Vector3, reach: float) -> void:
	_lash.visible = t > 0.55 and t < 1.0
	if _lash.visible:
		var angle := (1.0 - smoothstep(0.55, 1.0, t)) * PI * 0.5
		_span(_lash, base, base + (Vector3.UP * sin(angle) + direction * cos(angle)) * reach, 165.0)
		_lash.position = base
	_strands[index].spread(smoothstep(0.0, 0.55, t))
	_ropes[index].visible = t < 1.0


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
	var stone := _hardware("ballast")
	add_child(stone)
	return stone


static func _span(part: MeshInstance3D, a: Vector3, b: Vector3, length: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	part.transform = Transform3D(Basis(x, (b - a) / length, x.cross(y)), a.lerp(b, 0.5))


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
