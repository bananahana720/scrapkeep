extends Node3D
# Lamps on both sides of the last climb, the same as along the sidings of the round below. Every arch the great ball has broken
# open lights its share of them, one in three, so all three together make two rows without a gap.

const GreatStone := preload("res://src/presentation/great_stone.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const BellView := preload("res://src/presentation/bell_view.gd")
const PARTS: PackedScene = preload("res://assets/models/world_four/track_points.glb")

const FROM_M := 108.0
const TO_M := 400.0
const PAIRS := 18
const BESIDE_M := 18.0
const FLAME_AT_M := 5.0
const SEEN_M := 520.0

var burning := 0


# `height` is the ground's at x, z beside this node. `open` says for each siding whether its arch is open.
func stand(height: Callable, open: Array[bool]) -> void:
	var rods: Array[Vector3] = []
	var flames: Array[Vector3] = []
	for i in PAIRS:
		var z := lerpf(FROM_M, TO_M, float(i) / (PAIRS - 1))
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * BESIDE_M, 0.0, z)
			at.y = height.call(at.x, at.z)
			rods.append(at)
			if not open.is_empty() and open[i % open.size()]:
				flames.append(at + Vector3.UP * FLAME_AT_M)
	burning = flames.size()
	var parts: Node = PARTS.instantiate()
	var _rods := _many(parts, "Lamp", rods)
	var burns := _many(parts, "Flame", flames)
	burns.material_override = HeatView.paint(BellView.LAMP, BellView.LAMP_LIT)
	parts.free()


func _many(parts: Node, part: String, places: Array[Vector3]) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = (parts.get_node(part) as MeshInstance3D).mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, places[i]))
	out.multimesh = many
	out.material_override = GreatStone.FINISH
	out.visibility_range_end = SEEN_M
	add_child(out)
	return out
