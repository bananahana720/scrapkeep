extends RefCounted

# The two finds that change a throw, by the rules of shop_shapes.gd.

@warning_ignore_start("return_value_discarded")
const Kit := preload("res://src/build/shape_kit.gd")


static func add(piece: Node3D, id: String, own: Material, brass: Material, cream: Material, dark: Material) -> void:
	match id:
		"cushion_rail":
			# The corner of a billiard table, and a ball that comes off its cushion.
			Kit.box(piece, Vector3(4.2, 0.7, 1.3), Vector3(0.0, -1.75, 0.0), dark)
			Kit.box(piece, Vector3(4.0, 0.6, 0.9), Vector3(0.0, -1.15, 0.0), own)
			for x: float in [-1.4, 0.0, 1.4]:
				Kit.ball(piece, 0.17, Vector3(x, -1.75, 0.65), cream)
			var met := Vector3(-0.3, -0.75, 0.0)
			Kit.rod(piece, met + Vector3(-1.5, 2.2, 0.0), met, 0.12, 0.2, brass, 8)
			Kit.rod(piece, met, met + Vector3(1.2, 1.5, 0.0), 0.2, 0.2, brass, 8)
			Kit.ball(piece, 0.78, met + Vector3(1.6, 2.1, 0.0), cream)
		"yo_yo_reel":
			# A yo-yo on its string, with the loop for the finger.
			for z: float in [-0.42, 0.42]:
				Kit.rod(piece, Vector3(0.0, -0.75, z - 0.26), Vector3(0.0, -0.75, z + 0.26), 1.45, 1.45, own)
			Kit.rod(piece, Vector3(0.0, -0.75, -0.75), Vector3(0.0, -0.75, 0.75), 0.62, 0.62, brass)
			Kit.rod(piece, Vector3(0.0, -0.75, -0.2), Vector3(0.0, -0.75, 0.2), 1.0, 1.0, dark)
			Kit.rod(piece, Vector3(0.95, -0.75, 0.0), Vector3(0.95, 1.5, 0.0), 0.13, 0.13, cream, 8)
			Kit.ring(piece, 0.45, 0.13, Vector3(0.95, 1.85, 0.0), cream)
