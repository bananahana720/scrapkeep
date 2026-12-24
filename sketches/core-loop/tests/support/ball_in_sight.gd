extends RefCounted

# How much of the ball's round picture is to be seen past some parts, from 0 to 1. `glass` says how see-through a part is.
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
				passes *= pow(glass.call(part), _walls(part, lens, at))
			sum += passes
	return sum / spots


# How many walls of the part stand on the way: a pipe has two.
func _walls(part: MeshInstance3D, from: Vector3, to: Vector3) -> int:
	var into := part.global_transform.affine_inverse()
	var a := into * from
	var b := into * to
	if not part.get_aabb().intersects_segment(a, b):
		return 0
	if not _shapes.has(part.mesh):
		_shapes[part.mesh] = part.mesh.generate_triangle_mesh()
	var shape := _shapes[part.mesh]
	var walls := 0
	while shape != null and walls < 6:
		var hit := shape.intersect_segment(a, b)
		if hit.is_empty():
			break
		walls += 1
		a = (hit.position as Vector3) + a.direction_to(b) * 0.02
	return walls
