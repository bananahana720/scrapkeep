extends RefCounted

# The few solid bits a hung piece is put together from. All bits of one material end up as one surface.

const SIDES := 20
# Copper that has hung outdoors for years. Bright copper turns orange red in the low sun, and that is danger's colour.
const OLD_COPPER := Color("7d6350")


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
