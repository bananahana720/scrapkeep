extends RefCounted

# The few solid bits a hung piece is put together from. All bits of one material end up as one surface.

const SIDES := 20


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
