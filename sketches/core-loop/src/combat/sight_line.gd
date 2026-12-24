extends RefCounted
# What the fixed world hides: ground, walls and roofs. Machines and loose things
# are looked past.

const SOLID_MASK := 1
# Loose things a look may pass before it gives up and calls the view clear.
const PASSED := 8


# The first solid hit from `from` to `to`, as intersect_ray gives it; empty when
# nothing fixed stands between.
static func first_solid(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		skip: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, SOLID_MASK)
	var passed := skip.duplicate()
	for i in PASSED:
		query.exclude = passed
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit.collider is RigidBody3D or hit.collider is CharacterBody3D):
			return hit
		passed.append(hit.rid)
	return {}


static func clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID] = []) -> bool:
	return first_solid(space, from, to, skip).is_empty()
