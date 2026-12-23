extends RefCounted

# What a dear piece looks like on its hook. Each one says what it does by its outline alone, so it can be told from the
# others across a yard, and none of them glows: the amber lamp is the goal's. About 4.4 m tall, middle at the origin.

const FUSE := "fuse"
const PAIR := "pair"
const CROWN := "crown"
const SHAPES := {"quick_fuse": FUSE, "spare_cell": PAIR, "crown_cell": CROWN}

const SIDES := 20
const CORD := [Vector3(0.0, -0.95, 0.0), Vector3(-0.8, -0.5, 0.1), Vector3(-0.45, 0.2, 0.0), Vector3(0.25, 0.1, -0.1), Vector3(0.7, 0.6, 0.0)]
const CORD_R := 0.26
const CORD_STEPS := 24
# From this share of the cord on, it has burnt.
const BURNT := 0.7
const SPIKES := 13
const SPIKE_M := 1.1
const POINTS := 6


# Null for a relic that has no shape of its own yet.
static func build(relic_id: String, brass: Material, cream: Material, dark: Material) -> Node3D:
	if not SHAPES.has(relic_id):
		return null
	var piece := Node3D.new()
	match SHAPES[relic_id]:
		FUSE:
			_fuse(piece, brass, cream, dark)
		PAIR:
			_pair(piece, brass, cream, dark)
		CROWN:
			_crown(piece, brass, cream, dark)
	var welded := _weld(piece)
	piece.free()
	return welded


# All bits of one material become one surface, so a cord of many links costs no more to draw than a box.
static func _weld(piece: Node3D) -> MeshInstance3D:
	var skins := {}
	for bit: MeshInstance3D in piece.get_children():
		if not skins.has(bit.material_override):
			skins[bit.material_override] = SurfaceTool.new()
		skins[bit.material_override].append_from(bit.mesh, 0, bit.transform)
	var one := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	for skin: Material in skins:
		skins[skin].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, skin)
	one.mesh = mesh
	return one


# Something burning down: a keg, a thick cord that curls out of it, and the burst at the cord's end.
static func _fuse(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	_tin(piece, 1.2, 1.2, 1.2, Vector3(0.0, -1.6, 0.0), brass)
	for y: float in [-1.95, -1.25]:
		_tin(piece, 1.28, 1.28, 0.28, Vector3(0.0, y, 0.0), cream)
	_tin(piece, 0.42, 0.55, 0.35, Vector3(0.0, -0.9, 0.0), dark)
	var way := Curve3D.new()
	for i in CORD.size():
		var lean: Vector3 = (CORD[mini(i + 1, CORD.size() - 1)] - CORD[maxi(i - 1, 0)]) / 6.0
		way.add_point(CORD[i], -lean, lean)
	var burnt := int(CORD_STEPS * BURNT)
	_cord(piece, way, 0, burnt, brass)
	_cord(piece, way, burnt, CORD_STEPS, dark)
	var end: Vector3 = CORD[-1] + Vector3(0.1, 0.2, 0.0)
	_ball(piece, 0.55, end, dark)
	for i in SPIKES:
		# Spread evenly over a ball, long and pale and short and dark in turn: one of the two stands out on any ground.
		var up := 1.0 - 2.0 * (i + 0.5) / SPIKES
		var turn := i * PI * (3.0 - sqrt(5.0))
		var out := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		var far := i % 2 == 0
		var long := SPIKE_M if far else SPIKE_M * 0.75
		var spike := _tin(piece, 0.02, 0.36, long, end + out * (0.4 + long * 0.5), cream if far else dark)
		spike.basis = Basis(Quaternion(Vector3.UP, out))


# A second cell beside the first, the same as the first, in one strap.
static func _pair(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * 1.12
		_tin(piece, 0.86, 0.86, 3.1, Vector3(x, -0.25, 0.0), brass)
		_tin(piece, 0.94, 0.94, 0.4, Vector3(x, -1.75, 0.0), cream)
		_tin(piece, 0.94, 0.94, 0.4, Vector3(x, 1.2, 0.0), cream)
		_tin(piece, 0.36, 0.42, 0.6, Vector3(x, 1.65, 0.0), dark)
		_tin(piece, 0.48, 0.48, 0.16, Vector3(x, 1.98, 0.0), brass)
	for z: float in [-0.95, 0.95]:
		var strap := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(2.6, 0.5, 0.14)
		strap.mesh = plate
		strap.position = Vector3(0.0, -0.3, z)
		strap.material_override = dark
		piece.add_child(strap)


# A crown of cells: they stand round a low drum and lean outward, each with a ball on its tip.
static func _crown(piece: Node3D, brass: Material, cream: Material, dark: Material) -> void:
	_tin(piece, 1.5, 1.35, 0.9, Vector3(0.0, -1.6, 0.0), brass)
	_tin(piece, 1.62, 1.62, 0.3, Vector3(0.0, -1.2, 0.0), cream)
	_tin(piece, 1.45, 1.45, 0.2, Vector3(0.0, -2.1, 0.0), dark)
	for i in POINTS:
		var turn := TAU * i / POINTS
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var long := 2.6 if i % 2 == 0 else 1.9
		var lean := (Vector3.UP + out * 0.32).normalized()
		var foot := out * 1.15 + Vector3.DOWN * 1.2
		var cell := _tin(piece, 0.36, 0.36, long, foot + lean * long * 0.5, brass)
		cell.basis = Basis(Quaternion(Vector3.UP, lean))
		_ball(piece, 0.46, foot + lean * (long + 0.2), cream)


static func _tin(piece: Node3D, top: float, bottom: float, tall: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var tin := CylinderMesh.new()
	tin.top_radius = top
	tin.bottom_radius = bottom
	tin.height = tall
	tin.radial_segments = SIDES if bottom > 0.3 else 6
	tin.rings = 1
	node.mesh = tin
	node.position = at
	node.material_override = mat
	piece.add_child(node)
	return node


static func _ball(piece: Node3D, radius: float, at: Vector3, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 14
	ball.rings = 7
	node.mesh = ball
	node.position = at
	node.material_override = mat
	piece.add_child(node)


static func _cord(piece: Node3D, way: Curve3D, first: int, last: int, mat: Material) -> void:
	var long := way.get_baked_length()
	for i in range(first, last):
		var from := way.sample_baked(long * i / CORD_STEPS)
		var to := way.sample_baked(long * (i + 1) / CORD_STEPS)
		var link := _tin(piece, CORD_R, CORD_R, from.distance_to(to) * 1.25, (from + to) * 0.5, mat)
		link.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))
