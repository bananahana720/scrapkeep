extends RefCounted

const Spillway := preload("res://src/presentation/spillway_scenery.gd")


# Preserve the artist's local pivots. Only the order lamps change colour
# at runtime, so all other surfaces can share the park materials.
static func mount(host: Node3D, scene: PackedScene, lamp: Material = null) -> Node3D:
	var model := scene.instantiate() as Node3D
	dress(model, lamp)
	host.add_child(model)
	return model


static func dress(model: Node3D, lamp: Material = null) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var worn := part.mesh.surface_get_material(i)
			if worn is BaseMaterial3D and (worn as BaseMaterial3D).albedo_texture != null:
				continue  # It brings pictures of its own.
			var slot := worn.resource_name
			var mat := lamp if slot == "lamp" and lamp != null else Spillway.w1_pbr_material(slot)
			part.set_surface_override_material(i, mat)


# A bridge and rail are two repeated single-mesh bays. Batch each bay
# instead of adding a separate draw for every plank and fishplate.
static func repeat_bay(host: Node3D, scene: PackedScene, frames: Array[Transform3D]) -> void:
	var source := mount(host, scene)
	var view := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := view.mesh.duplicate() as Mesh
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, view.get_surface_override_material(i))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = frames.size()
	for i in frames.size():
		batch.set_instance_transform(i, frames[i] * source.global_transform.affine_inverse() * view.global_transform)
	var bays := MultiMeshInstance3D.new()
	bays.multimesh = batch
	host.add_child(bays)
	source.free()
