extends RefCounted

const Bodies := preload("res://src/world/enemy_camp_bodies.gd")

# Only drawn Crown stages open these scenes. GLBs stand on the deck,
# whereas Destructibles locates both states at the live box centre.
static func model(part: String) -> Node3D:
	var scene := load("res://assets/models/world_three/crown_%s.glb" % part) as PackedScene
	var root := scene.instantiate() as Node3D
	Bodies.apply_surfaces(root, 3, false)
	return root


static func centred(part: String, half_height: float) -> Node3D:
	var pivot := Node3D.new()
	var mesh := model(part)
	mesh.position.y = -half_height
	pivot.add_child(mesh)
	return pivot


static func dress(row: Dictionary) -> void:
	var half_height: float = row.size[1] * 0.5
	row.visual = centred(row.family, half_height)
	row.remains = centred(row.family + "_broken", half_height)
