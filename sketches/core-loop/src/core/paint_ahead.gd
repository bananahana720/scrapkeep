extends RefCounted

# A part that changes its paint in the middle of a fight, such as a lamp that lights up: the engine makes a paint ready
# for a mesh only when it first stands in the park on it. An unseen twin wears the other paint from the start, and the
# picture does not wait when the part puts it on.


static func on(view: MeshInstance3D, paint: Material, mesh: Mesh = null) -> void:
	var twin := MeshInstance3D.new()
	twin.name = "PaintAhead"
	twin.mesh = mesh if mesh != null else view.mesh
	twin.material_override = paint
	twin.cast_shadow = view.cast_shadow
	twin.visible = false
	# What is to leave the part alone, such as the ink, leaves the twin alone too.
	for mark in view.get_meta_list():
		twin.set_meta(mark, view.get_meta(mark))
	view.add_child(twin)


# For a paint whose own light goes on and off: the twin has it the other way round.
static func glow(view: MeshInstance3D, paint: StandardMaterial3D) -> void:
	var other := paint.duplicate() as StandardMaterial3D
	other.emission_enabled = not other.emission_enabled
	on(view, other)
