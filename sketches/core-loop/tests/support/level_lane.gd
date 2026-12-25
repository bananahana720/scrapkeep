extends RefCounted

# A place in the first park with level, solid floor ahead of it, for a test that fires along the ground. A lane does not
# climb a wall or a ledge (combat/reach.gd), so a target stood on one is out of its way.

const NEAR_M := 72
const GRID_M := 9
const STEP_M := 2.0
# The most the ground may rise or fall along the way.
const LEVEL_M := 0.5


# Where to stand and which way to look: {"at", "dir"}, the nearest such place to the start. Empty when there is none.
static func find(game, ahead_m: float) -> Dictionary:
	var from: Vector3 = game.ctx.terrain.spawn_point(1)
	var places := []
	for x in range(-NEAR_M, NEAR_M + 1, GRID_M):
		for z in range(-NEAR_M, NEAR_M + 1, GRID_M):
			places.append(from + Vector3(x, 0.0, z))
	places.sort_custom(func(a, b): return a.distance_squared_to(from) < b.distance_squared_to(from))
	for at: Vector3 in places:
		for turn in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 8.0)
			if _level(game, at, dir, ahead_m):
				return {"at": Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + 1.0, at.z), "dir": dir}
	return {}


static func _level(game, at: Vector3, dir: Vector3, ahead_m: float) -> bool:
	var space: PhysicsDirectSpaceState3D = game.ctx.root.get_world_3d().direct_space_state
	var floor_y: float = game.ctx.terrain.height(at.x, at.z)
	for i in ceili(ahead_m / STEP_M) + 1:
		var p := at + dir * i * STEP_M
		var y: float = game.ctx.terrain.height(p.x, p.z)
		if absf(y - floor_y) > LEVEL_M:
			return false
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 12.0, p.z), Vector3(p.x, y - 2.0, p.z), 1))
		if hit.is_empty() or absf(hit["position"].y - y) > 0.3:
			return false
	return true
