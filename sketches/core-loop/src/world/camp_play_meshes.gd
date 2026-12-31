extends "res://src/world/camp_salvage_mesh.gd"

const SKY := Color("82f5ff")


func sparks(parent: Node3D, label: String, count: int, tint: Color) -> MultiMesh:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-1.35, 0, tint], [0, 0.63, CREAM], [1.35, 0, tint]], 4)
	_turned(Vector3.ZERO, Basis(Vector3.BACK, PI / 2), [[-1, 0, tint], [0, 0.35, CREAM], [1, 0, tint]], 4)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _finish()
	batch.instance_count = count
	batch.visible_instance_count = 0
	var light := paint()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = light
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return batch
