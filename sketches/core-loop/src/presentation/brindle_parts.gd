extends RefCounted

const Spillway := preload("res://src/presentation/spillway_scenery.gd")


# Preserve the artist's local pivots. Only the order lamps change colour
# at runtime, so all other surfaces can share the park materials.
static func mount(host: Node3D, scene: PackedScene, lamp: Material = null) -> Node3D:
	var model := scene.instantiate() as Node3D
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var slot := part.mesh.surface_get_material(i).resource_name
			var mat := lamp if slot == "lamp" and lamp != null else Spillway.w1_pbr_material(slot)
			part.set_surface_override_material(i, mat)
	host.add_child(model)
	return model
