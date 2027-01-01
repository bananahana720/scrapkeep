extends RefCounted


static func part(parent: Node3D, mesh: Mesh, paint: Material, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = paint
	view.position = at
	parent.add_child(view)
	return view


static func words(parent: Node3D, text: String, at: Vector3, pixel: float, ink: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 128
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = ink
	label.position = at
	parent.add_child(label)
	return label
