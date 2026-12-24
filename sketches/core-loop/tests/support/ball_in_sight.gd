extends RefCounted

# How much of the ball's round picture is to be seen past some parts, from 0 to 1. `glass` says how see-through a part is.
# Glass is drawn as a grid of dots that hangs on the screen, so parts one behind the other leave the same dots free and the
# least see-through one counts.
const Tuning := preload("res://src/movement/tuning.gd")

var _shapes: Dictionary[Mesh, TriangleMesh] = {}


func share(lens: Vector3, ball: Vector3, parts: Array, glass: Callable) -> float:
	var seen := Basis.looking_at(ball - lens)
	var sum := 0.0
	var spots := 0
	for x in range(-3, 4):
		for y in range(-3, 4):
			var spot := Vector2(x, y) / 3.0
			if spot.length() > 1.0:
				continue
			spots += 1
			var at := ball + (seen.x * spot.x + seen.y * spot.y) * Tuning.RADIUS
			var passes := 1.0
			for part: MeshInstance3D in parts:
				if part.mesh == null or not part.is_visible_in_tree():
					continue
				if _stands_before(part, lens, at):
					passes = minf(passes, glass.call(part))
			sum += passes
	return sum / spots


func _stands_before(part: MeshInstance3D, from: Vector3, to: Vector3) -> bool:
	var into := part.global_transform.affine_inverse()
	if not part.get_aabb().intersects_segment(into * from, into * to):
		return false
	if not _shapes.has(part.mesh):
		_shapes[part.mesh] = part.mesh.generate_triangle_mesh()
	return _shapes[part.mesh] != null and not _shapes[part.mesh].intersect_segment(into * from, into * to).is_empty()
