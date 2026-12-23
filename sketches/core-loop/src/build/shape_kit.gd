extends RefCounted

# The few solid bits a hung piece is put together from. All bits of one material end up as one surface.

const SIDES := 20
# Copper that has hung outdoors for years. Bright copper turns orange red in the low sun, and that is danger's colour.
const OLD_COPPER := Color("7d6350")
const FLAME := [Vector2(0.1, 2.2), Vector2(-0.45, 1.1), Vector2(-0.95, 1.45), Vector2(-1.45, 0.1), Vector2(-1.35, -1.1), Vector2(-0.7, -1.9),
	Vector2(0.0, -2.1), Vector2(0.7, -1.9), Vector2(1.35, -1.1), Vector2(1.45, 0.0), Vector2(1.0, 0.95), Vector2(0.65, 0.6)]
const BOLT := [Vector2(0.55, 2.1), Vector2(-1.25, -0.25), Vector2(-0.15, -0.25), Vector2(-0.65, -2.1), Vector2(1.25, 0.45), Vector2(0.15, 0.45)]


static func tin(piece: Node3D, top: float, bottom: float, tall: float, at: Vector3, mat: Material, sides := SIDES) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = tall
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(piece, mesh, at, mat)


# A tin whose axis runs from one place to another, `head` thick at its far end.
static func rod(piece: Node3D, from: Vector3, to: Vector3, foot: float, head: float, mat: Material, sides := SIDES) -> MeshInstance3D:
	var bit := tin(piece, head, foot, from.distance_to(to), (from + to) * 0.5, mat, sides)
	bit.basis = _along((to - from).normalized())
	return bit


static func ball(piece: Node3D, radius: float, at: Vector3, mat: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var bit := _add(piece, mesh, at, mat)
	bit.scale = squash
	return bit


# Half a ball, flat side down.
static func dome(piece: Node3D, radius: float, tall: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = tall
	mesh.is_hemisphere = true
	mesh.radial_segments = SIDES
	mesh.rings = 8
	return _add(piece, mesh, at, mat)


static func box(piece: Node3D, size: Vector3, at: Vector3, mat: Material, roll := 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var bit := _add(piece, mesh, at, mat)
	bit.rotation.z = roll
	return bit


# A flat plate cut to an outline, the same from both sides.
static func slab(piece: Node3D, outline: PackedVector2Array, deep: float, at: Vector3, mat: Material, roll := 0.0) -> MeshInstance3D:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := outline.duplicate()
	if not Geometry2D.is_polygon_clockwise(line):
		line.reverse()
	var faces := Geometry2D.triangulate_polygon(line)
	for side: float in [1.0, -1.0]:
		for i in range(0, faces.size(), 3):
			var three := [line[faces[i]], line[faces[i + 1]], line[faces[i + 2]]]
			if Geometry2D.is_polygon_clockwise(PackedVector2Array(three)) != (side > 0.0):
				three.reverse()
			for dot: Vector2 in three:
				_dot(skin, Vector3(dot.x, dot.y, side * deep * 0.5), Vector3.BACK * side, dot)
	for i in line.size():
		var from := line[i]
		var to := line[(i + 1) % line.size()]
		var out := (to - from).orthogonal().normalized()
		var edge := Vector3(-out.x, -out.y, 0.0)
		for dot: Array in [[from, 1.0], [from, -1.0], [to, 1.0], [to, 1.0], [from, -1.0], [to, -1.0]]:
			_dot(skin, Vector3(dot[0].x, dot[0].y, dot[1] * deep * 0.5), edge, dot[0] + Vector2.ONE * dot[1] * deep * 0.5)
	# Without an index a plate is lost when it is welded to bits that have one.
	skin.index()
	skin.generate_tangents()
	var bit := _add(piece, skin.commit(), at, mat)
	bit.rotation.z = roll
	return bit


static func _dot(skin: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2) -> void:
	skin.set_normal(normal)
	skin.set_uv(uv * 0.25)
	skin.add_vertex(at)


# A ring that faces the coming ball.
static func ring(piece: Node3D, radius: float, thick: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius + thick
	mesh.rings = 28
	mesh.ring_segments = 10
	var bit := _add(piece, mesh, at, mat)
	bit.rotation.x = PI * 0.5
	return bit


# A coil spring that stands upright.
static func coil(piece: Node3D, wide: float, low: float, high: float, turns: float, thick: float, mat: Material) -> void:
	cord(piece, func(share: float) -> Vector3:
		return Vector3(cos(share * TAU * turns) * wide, lerpf(low, high, share), sin(share * TAU * turns) * wide), roundi(turns * 14.0), thick, mat)


# The outline of a heart, to cut a slab to.
static func heart(size: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in 28:
		var turn := TAU * i / 28.0
		line.append(Vector2(16.0 * pow(sin(turn), 3.0), 13.0 * cos(turn) - 5.0 * cos(2.0 * turn) - 2.0 * cos(3.0 * turn) - cos(4.0 * turn) + 2.5) * size)
	return line


# A thick cord along `way`, which gives a place for every share from 0 to 1.
static func cord(piece: Node3D, way: Callable, steps: int, thick: float, mat: Material) -> void:
	for i in steps:
		var from: Vector3 = way.call(float(i) / steps)
		var to: Vector3 = way.call(float(i + 1) / steps)
		var bit := tin(piece, thick, thick, from.distance_to(to) * 1.25, (from + to) * 0.5, mat, 12)
		bit.basis = _along((to - from).normalized())


# A cord with a rim of another colour on both its sides, the same from the front and from behind: a dark one is lost in
# brown light without it.
static func rimmed_cord(piece: Node3D, way: Callable, steps: int, thick: float, mat: Material, rim: Material) -> void:
	cord(piece, way, steps, thick * 1.55, rim)
	for side: float in [-1.0, 1.0]:
		cord(piece, func(share: float) -> Vector3: return way.call(share) + Vector3.BACK * side * thick * 0.95, steps, thick, mat)


# A short round bolt head or plug that faces the coming ball.
static func stud(piece: Node3D, radius: float, deep: float, at: Vector3, mat: Material) -> MeshInstance3D:
	return rod(piece, at + Vector3.BACK * deep * 0.5, at + Vector3.FORWARD * deep * 0.5, radius, radius, mat)


# A plate with a rim of another colour round it: a pale one is lost against a pale wall without it.
static func edged(piece: Node3D, outline: PackedVector2Array, deep: float, at: Vector3, mat: Material, rim: Material, wide: float) -> void:
	slab(piece, outline, deep, at, mat)
	for line: PackedVector2Array in Geometry2D.offset_polygon(outline, wide, Geometry2D.JOIN_MITER):
		slab(piece, line, deep * 0.6, at, rim)


# The outline of a bolt, about 4.2 tall at size 1.
static func bolt(size: float) -> PackedVector2Array:
	return Transform2D.IDENTITY.scaled(Vector2.ONE * size) * PackedVector2Array(BOLT)


static func flame(size: float) -> PackedVector2Array:
	return Transform2D.IDENTITY.scaled(Vector2.ONE * size) * PackedVector2Array(FLAME)


# Warm air that stands over something hot.
static func wave(piece: Node3D, at: Vector3, tall: float, wide: float, thick: float, mat: Material) -> void:
	cord(piece, func(share: float) -> Vector3: return at + Vector3(sin(share * TAU) * wide, share * tall, 0.0), 14, thick, mat)


# Links along `way`, one flat and one on edge in turn.
static func chain(piece: Node3D, way: Callable, links: int, size: float, mat: Material) -> void:
	for i in links:
		var from: Vector3 = way.call(float(i) / links)
		var to: Vector3 = way.call(float(i + 1) / links)
		if i % 2 == 1:
			rod(piece, from.lerp(to, -0.2), from.lerp(to, 1.2), size * 0.42, size * 0.42, mat, 8)
			continue
		var link := ring(piece, size, size * 0.36, (from + to) * 0.5, mat)
		link.basis = _along((to - from).normalized()) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 1.35))


# A place on the belt round two wheels that stand `apart` to each side, both `far` in radius.
static func track(share: float, apart: float, far: float) -> Vector3:
	var straight := apart * 2.0
	var bend := PI * far
	var on := share * 2.0 * (straight + bend)
	var side := 1.0
	if on >= straight + bend:
		on -= straight + bend
		side = -1.0
	if on < straight:
		return Vector3(side * (on - apart), side * far, 0.0)
	var turn := PI * 0.5 - (on - straight) / far
	return Vector3(side * (apart + cos(turn) * far), side * sin(turn) * far, 0.0)


# A burst, long and short in turn.
static func star(piece: Node3D, at: Vector3, far: float, points: int, mat: Material, core: Material) -> void:
	ball(piece, far * 0.42, at, core)
	for i in points:
		var way := Vector3.UP.rotated(Vector3.BACK, TAU * i / points)
		rod(piece, at + way * far * 0.3, at + way * far * (1.0 if i % 2 == 0 else 0.75), far * 0.26, 0.02, mat, 8)


# An open jaw with teeth, its hinge at `at`; it bites towards `side`.
static func jaw(piece: Node3D, at: Vector3, side: float, mat: Material, teeth: Material, pin: Material, size := 1.0, gape := 0.42) -> void:
	for half: float in [-1.0, 1.0]:
		var way := Vector3(side, half * gape, 0.0).normalized()
		var up := Vector3(-way.y * side, way.x * side, 0.0) * half
		var far := at + way * 3.5 * size
		rod(piece, at, far, 0.42 * size, 0.3 * size, mat, 8)
		rod(piece, far - way * 0.2 * size, far - up * 1.15 * size, 0.34 * size, 0.02, teeth, 8)
		for i in 3:
			var from := at + way * (1.3 + 0.62 * i) * size
			rod(piece, from, from - up * 0.75 * size, 0.27 * size, 0.02, teeth, 8)
	stud(piece, 0.62 * size, 1.0 * size, at, teeth)
	stud(piece, 0.3 * size, 1.15 * size, at, pin)


static func weld(piece: Node3D) -> MeshInstance3D:
	var skins := {}
	for bit: MeshInstance3D in piece.get_children():
		if not skins.has(bit.material_override):
			skins[bit.material_override] = SurfaceTool.new()
		skins[bit.material_override].append_from(bit.mesh, 0, bit.transform)
	piece.free()
	var one := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	for skin: Material in skins:
		skins[skin].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, skin)
	one.mesh = mesh
	return one


static func _along(way: Vector3) -> Basis:
	return Basis(Vector3.RIGHT, PI) if way.y < -0.999 else Basis(Quaternion(Vector3.UP, way))


static func _add(piece: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var bit := MeshInstance3D.new()
	bit.mesh = mesh
	bit.position = at
	bit.material_override = mat
	piece.add_child(bit)
	return bit
