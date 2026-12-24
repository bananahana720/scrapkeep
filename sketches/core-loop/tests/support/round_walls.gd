extends RefCounted
# The steering of a player who sees a wall and goes round it, for tests that send a ball somewhere.

const SEES_M := 30.0
# A slope whose face looks up at least this much is ground to roll over, not a wall.
const WALL_UP := 0.4
const TURN := PI / 36.0
const TURNS := 19
# The ball's middle and both its sides must pass.
const EDGES: Array[float] = [-1.2, 0.0, 1.2]


# The way nearest to `to` on which no wall stands in sight of a ball at `from`. `ball` is the body the look goes through.
static func way(space: PhysicsDirectSpaceState3D, from: Vector3, ball: RID, to: Vector3) -> Vector3:
	var sees := minf(to.length(), SEES_M)
	for turn in TURNS:
		for hand: float in [1.0, -1.0]:
			var on := to.normalized().rotated(Vector3.UP, hand * turn * TURN)
			if _is_free(space, from, ball, on, sees):
				return on
	return to.normalized()


static func _is_free(space: PhysicsDirectSpaceState3D, from: Vector3, ball: RID, on: Vector3, sees: float) -> bool:
	for edge in EDGES:
		var ray := PhysicsRayQueryParameters3D.create(from, from + on.cross(Vector3.UP) * edge + on * sees)
		ray.exclude = [ball]
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and absf(hit.normal.y) < WALL_UP:
			return false
	return true
