extends RefCounted

# Lifts a machine that was set down inside something solid until it is free of it. One that stands free stays put.
# A machine that begins inside the ground is pushed out of it first, and a test then measures that push.

const STEP_M := 0.05
const HIGHEST_M := 20.0


# At the ground's own height first: a machine under a hill touches nothing there and would read as free.
static func stand(machine: CharacterBody3D, terrain) -> void:
	var at := machine.global_position
	at.y = terrain.height(at.x, at.z) + machine.half_height
	machine.global_position = at
	lift(machine)


static func lift(machine: CharacterBody3D) -> void:
	var space := machine.get_world_3d().direct_space_state
	var from := machine.global_position
	for i in int(HIGHEST_M / STEP_M):
		if _free(machine, space):
			if i > 0:
				print("LIFTED %s at (%.1f, %.1f) by %.2f m out of something solid" % [machine.get("kind"), from.x, from.z, STEP_M * i])
			return
		machine.global_position = from + Vector3.UP * STEP_M * (i + 1)
	push_error("%s finds no free height at %s" % [machine.name, from])


# The low parts of a wide machine (enemy_footprint.gd) belong to the body and have no node of their own.
static func _free(machine: CharacterBody3D, space: PhysicsDirectSpaceState3D) -> bool:
	for id in machine.get_shape_owners():
		for i in machine.shape_owner_get_shape_count(id):
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = machine.shape_owner_get_shape(id, i)
			query.transform = machine.global_transform * machine.shape_owner_get_transform(id)
			query.margin = STEP_M
			query.collision_mask = 1
			query.exclude = [machine.get_rid()]
			if not space.intersect_shape(query, 1).is_empty():
				return false
	return true
