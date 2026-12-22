extends Node3D

# A wedge in a corner that would hold a ball (park file `hall_rows`, `guides`), whose skin moves out of it: `from` and `to`
# are the ends of its long face and `corner` the point behind it. It stands `height_m` tall at the long face and
# `back_m` at the corner, so a ball that comes down on top rolls off it too. The skin travels from `from` to `to` at
# `speed_mps` with `grip`; a ball is moved by touching it and by nothing else.

var _strips: Array[Dictionary] = []


func build(row: Dictionary) -> void:
	var from := _ground(row.from)
	var to := _ground(row.to)
	var corner := _ground(row.corner)
	var low := Vector3.UP * float(row.height_m)
	var tall := Vector3.UP * float(row.back_m)
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([from, to, corner, from + low, to + low, corner + tall])
	shape.shape = hull
	var body := StaticBody3D.new()
	body.add_child(shape)
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = float(row.grip)
	body.constant_linear_velocity = (to - from).normalized() * float(row.speed_mps)
	add_child(body)
	var length := from.distance_to(to)
	var high := float(row.height_m)
	_strips = [
		{"faces": PackedVector3Array([from, to, to + low, from, to + low, from + low]), "speed_mps": float(row.speed_mps),
			"uvs": PackedVector2Array([Vector2.ZERO, Vector2(length, 0.0), Vector2(length, high), Vector2.ZERO, Vector2(length, high), Vector2(0.0, high)])},
		{"faces": PackedVector3Array([from + low, to + low, corner + tall]), "speed_mps": float(row.speed_mps),
			"uvs": PackedVector2Array([Vector2.ZERO, Vector2(length, 0.0), Vector2(length, corner.distance_to(to))])}]


# What to draw: {faces, uvs, speed_mps}, as LiveWall gives its own.
func strips() -> Array[Dictionary]:
	return _strips


static func _ground(at: Array) -> Vector3:
	return Vector3(float(at[0]), 0.0, float(at[1]))
