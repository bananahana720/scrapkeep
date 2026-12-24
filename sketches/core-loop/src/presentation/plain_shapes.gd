extends RefCounted

# Things made of plain round and square pieces, for what neighbours hold and stand beside.

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")


static func rod(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	return mesh


static func ring(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 20
	mesh.ring_segments = 8
	return mesh


static func box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


static func coat(colour: Color) -> Material:
	return PropMeshes.weathered_material(colour, 0.45, 0.3, 0.0, "", false)


static func piece(mesh: Mesh, colour: Color, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = coat(colour)
	view.position = at
	view.rotation = turn
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# Which way is up from the ground at a spot. floor_at: its height at (x, z).
static func normal(floor_at: Callable, at: Vector3) -> Vector3:
	var over_x: float = floor_at.call(at.x + 0.5, at.z) - floor_at.call(at.x - 0.5, at.z)
	var over_z: float = floor_at.call(at.x, at.z + 0.5) - floor_at.call(at.x, at.z - 0.5)
	return Vector3(-over_x, 1.0, -over_z).normalized()


# How far a body reaches below and above its own middle, unscaled.
static func span(body: Node3D) -> Vector2:
	var low := INF
	var high := -INF
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		var at := Transform3D.IDENTITY
		var node: Node = view
		while node != body and node is Node3D:
			at = (node as Node3D).transform * at
			node = node.get_parent()
		var bounds := at * view.mesh.get_aabb()
		low = minf(low, bounds.position.y)
		high = maxf(high, bounds.end.y)
	return Vector2(low, high) if low < high else Vector2(0.0, 1.0)
