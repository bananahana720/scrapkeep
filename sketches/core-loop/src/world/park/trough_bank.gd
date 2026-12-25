extends RefCounted

# The tops of the walls of a trough that sticks out over a drop. A ball that crosses it from the yard flies over the
# channel and sinks: 0.3 m at 26 m/s. A far wall as high as the near one stops it with its rim. So the far wall lies lower
# and slopes down to the channel a little: the ball lands on it and rolls on. Beyond that wall is only air. The near wall
# does the same at its outer edge, where the cliff leaves a gap between it and the yard. Where a wall leaves the yard it
# is as high as the yard. Solid and drawing are bent alike.

# How far a wall's top lies under the yard, at its edge away from the channel (x) and at the channel (y).
const FAR_M := Vector2(0.6, 0.85)
const NEAR_M := Vector2(0.55, 0.2)
# Along the trough, in metres from its upper end, a wall goes down between these two.
const FAR_ALONG_M := Vector2(5.0, 9.0)
const NEAR_ALONG_M := Vector2(8.5, 11.5)


# A point of the model in the model's own frame. The tops of its walls reach across from `crest_in` to `crest_out`, the far
# one on the side of -x, and up from `bed` to `top`. `shrink` is what the model's height is multiplied with after this.
static func bend(p: Vector3, crest_out: float, crest_in: float, bed: float, top: float, shrink: float) -> Vector3:
	if absf(p.x) < crest_in * 0.8 or p.y <= bed:
		return p
	var depth := FAR_M if p.x < 0.0 else NEAR_M
	var along := FAR_ALONG_M if p.x < 0.0 else NEAR_ALONG_M
	var inward := clampf((crest_out - absf(p.x)) / (crest_out - crest_in), 0.0, 1.0)
	var down := lerpf(depth.x, depth.y, inward) * clampf((p.z - along.x) / (along.y - along.x), 0.0, 1.0)
	return p + Vector3.DOWN * down / shrink * (p.y - bed) / (top - bed)


static func bent_mesh(mesh: Mesh, by: Callable) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		arrays[Mesh.ARRAY_VERTEX] = bent(arrays[Mesh.ARRAY_VERTEX], by)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


static func bent(points: PackedVector3Array, by: Callable) -> PackedVector3Array:
	var out := points.duplicate()
	for k in out.size():
		out[k] = by.call(out[k])
	return out
