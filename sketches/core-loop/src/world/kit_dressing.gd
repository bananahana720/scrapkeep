extends Node3D

# Long kit models that finish ground already there, such as a wall's poured lining: shape only, nothing to run into.
# One dressing_rows entry of a park file places one: its length runs from one point to the other along the ground, its
# face looks to the right of that way, and it leans back to lie on the wall behind it.

const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const MODEL_PATH := "res://assets/models/%s.glb"


static func rows_in(park: Dictionary) -> Array:
	return park.get("dressing_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Dressing_" + String(row.id)
	top_level = true
	if not draw:
		return
	var view: Node3D = load(MODEL_PATH % String(row.model)).instantiate()
	PieceSurfaces.dress(view)
	add_child(view)
	transform = place(row, ctx_ref.terrain)


static func place(row: Dictionary, ground) -> Transform3D:
	var from := Vector3(row.from[0], ground.height(row.from[0], row.from[1]), row.from[1])
	var to := Vector3(row.to[0], ground.height(row.to[0], row.to[1]), row.to[1])
	var along := (to - from).normalized()
	var back := along.cross(Vector3.UP).normalized()
	return Transform3D(Basis(along, deg_to_rad(float(row.lean_deg))) * Basis(along, back.cross(along), back), (from + to) * 0.5)
