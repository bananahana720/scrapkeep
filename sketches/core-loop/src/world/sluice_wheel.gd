extends RefCounted

# The model world_one/overtime_sluice_wheel is one mesh, stand and wheel together, with its zero at the foot. Turned as it
# is, it would swing through the ground. This takes the wheel off its stand, so that it alone turns, round its own axle.
# All lengths are the model's own metres.

const AXLE := Vector3(0.0, 2.95, 0.58)
# The base plate of the stand reaches to 0.46, the wheel begins at 0.48.
const WHEEL_FROM_Z := 0.47


# The model keeps its stand. What comes back sits on it at the axle: turn it with rotate_z. Nothing comes back for a
# model without a wheel of that name: then nothing turns.
static func take_off(model: MeshInstance3D) -> Node3D:
	if model == null:
		push_warning("sluice wheel: the model has no mesh named Wheel, so nothing turns")
		return null
	var axle := Node3D.new()
	axle.name = "Axle"
	axle.position = AXLE
	var stand := ArrayMesh.new()
	var wheel := ArrayMesh.new()
	for surface in model.mesh.get_surface_count():
		var arrays := model.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var parts := [PackedInt32Array(), PackedInt32Array()]
		for i in range(0, corners.size(), 3):
			var front := points[corners[i]].z > WHEEL_FROM_Z and points[corners[i + 1]].z > WHEEL_FROM_Z and points[corners[i + 2]].z > WHEEL_FROM_Z
			parts[int(front)].append_array(corners.slice(i, i + 3))
		for part in 2:
			if parts[part].is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = parts[part]
			var into: ArrayMesh = [stand, wheel][part]
			into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			into.surface_set_material(into.get_surface_count() - 1, model.get_active_material(surface))
	for surface in model.mesh.get_surface_count():
		model.set_surface_override_material(surface, null)
	model.mesh = stand
	var view := MeshInstance3D.new()
	view.mesh = wheel
	view.position = -AXLE
	axle.add_child(view)
	model.add_child(axle)
	return axle
