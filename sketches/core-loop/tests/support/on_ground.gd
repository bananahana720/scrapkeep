extends RefCounted

# Stands a machine on what is under it: the ground's height, and higher where its body would still be in something solid.
# A machine that begins inside the ground is pushed out of it first, and a test then measures that push.

const STEP_M := 0.05
const HIGHEST_M := 20.0


static func stand(machine: CharacterBody3D, terrain, over_m := 0.0) -> void:
	var at := machine.global_position
	at.y = terrain.height(at.x, at.z) + machine.half_height + over_m
	machine.global_position = at
	lift(machine)


static func lift(machine: CharacterBody3D) -> void:
	var space := machine.get_world_3d().direct_space_state
	var from := machine.global_position
	for i in int(HIGHEST_M / STEP_M):
		if _free(machine, space):
			return
		machine.global_position = from + Vector3.UP * STEP_M * (i + 1)
	push_error("%s finds no free height at %s" % [machine.name, from])


static func _free(machine: CharacterBody3D, space: PhysicsDirectSpaceState3D) -> bool:
	for node: CollisionShape3D in machine.find_children("*", "CollisionShape3D", true, false):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = node.shape
		query.transform = node.global_transform
		query.margin = STEP_M
		query.collision_mask = 1
		query.exclude = [machine.get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return true
