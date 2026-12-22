extends Node3D

# Kit models that finish ground already there, such as a wall's poured lining, a lantern or a wire from rock to rock:
# nothing the ball can run into. One dressing_rows entry of a park file places one: its length runs from one point to
# the other along the ground, its face looks to the right of that way, and it leans back to lie on the wall behind it.
# An empty named "bite_0" in the model takes a grapple.

const Augments := preload("res://src/movement/augments.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const MODEL_PATH := "res://assets/models/%s.glb"
const BITE := "bite_0"
const BITE_M := 1.8


# What a grapple holds: only its rays meet it, and the line runs to its middle.
class Bite extends StaticBody3D:
	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position


static func rows_in(park: Dictionary) -> Array:
	return park.get("dressing_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Dressing_" + String(row.id)
	top_level = true
	transform = place(row, ctx_ref.terrain)
	var view: Node3D = load(MODEL_PATH % String(row.model)).instantiate()
	var bite: Node3D = view.find_child(BITE, true, false)
	if bite != null:
		_add_bite(bite.position)
	if not draw:
		view.free()
		return
	PieceSurfaces.dress(view)
	add_child(view)


static func place(row: Dictionary, ground) -> Transform3D:
	var from := Vector3(row.from[0], ground.height(row.from[0], row.from[1]), row.from[1])
	var to := Vector3(row.to[0], ground.height(row.to[0], row.to[1]), row.to[1])
	var along := (to - from).normalized()
	var back := along.cross(Vector3.UP).normalized()
	return Transform3D(Basis(along, deg_to_rad(float(row.lean_deg))) * Basis(along, back.cross(along), back), (from + to) * 0.5)


func _add_bite(at: Vector3) -> void:
	var body := Bite.new()
	body.name = "Bite"
	body.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	body.collision_mask = 0
	body.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	body.add_to_group(Augments.ANCHOR_GROUP)
	body.position = at
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BITE_M
	shape.shape = ball
	body.add_child(shape)
	add_child(body)
