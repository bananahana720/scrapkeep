# The box of a part as the game built it, in the part's own space. `get_aabb()` of a batch asks the drawing, and with the
# drawing on its own core the game would wait there until every earlier order is done. So who builds a batch that the game
# measures in play gives it its `custom_aabb`, or a `box()` if its pieces move.
extends RefCounted


static func of(part: GeometryInstance3D) -> AABB:
	var batch := part as MultiMeshInstance3D
	if batch == null or batch.multimesh == null:
		return part.get_aabb()
	if batch.has_method(&"box"):
		return batch.call(&"box")
	var told := batch.multimesh.custom_aabb
	return told if told != AABB() else part.get_aabb()


# Where one piece of a batch lies, asked of the drawing only if the batch does not know it itself.
static func place_of(batch: MultiMeshInstance3D, index: int) -> Transform3D:
	return batch.call(&"pose", index) if batch.has_method(&"pose") else batch.multimesh.get_instance_transform(index)


# The box round one mesh at each of these places.
static func round_all(mesh: Mesh, places: Array[Transform3D]) -> AABB:
	var own := mesh.get_aabb()
	var box := AABB()
	for i in places.size():
		box = places[i] * own if i == 0 else box.merge(places[i] * own)
	return box
