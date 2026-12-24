extends RefCounted
# What a bank pour's sheet shows, read from the numbers it is drawn with.


# Whether the lit front has surely passed this point.
static func over(pour: Node3D, point: Vector3) -> bool:
	var iron := pour.get_node("MoltenIron") as MeshInstance3D
	if not iron.visible:
		return false
	var sheet := iron.material_override as ShaderMaterial
	var off := point - (pour.get("centre") as Vector3)
	var drop: float = sheet.get_shader_parameter("rim") - Vector2(off.x, off.z).length()
	return sheet.get_shader_parameter("seconds") * sheet.get_shader_parameter("front_mps") - drop \
			>= sheet.get_shader_parameter("front_jag")
