extends RefCounted


static func part(parent: Node3D, mesh: Mesh, paint: Material, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = paint
	view.position = at
	parent.add_child(view)
	return view
