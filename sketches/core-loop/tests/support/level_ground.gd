extends RefCounted
# Level ground on the course below a stage's spawn: a ball put down there stays where it is, and
# an enemy set down `radius` metres away stands at about the same height.

const STEP_M := 4.0
const SAMPLE_M := 2
# A two degree lean over the whole patch; a ball left on it barely creeps.
const RISE_M := 1.0
# Higher ground, or further to the side, is the valley's walls and not the course.
const ABOVE_SPAWN_M := 1.0
const ASIDE_M := 24.0


static func near_spawn(terrain, stage := 1, radius := 12) -> Vector3:
	var spawn: Vector3 = terrain.spawn_point(stage)
	var top: float = terrain.height(spawn.x, spawn.z) + ABOVE_SPAWN_M
	for ring in 60:
		var spots := maxi(1, ring * 6)
		for i in spots:
			var at := spawn + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / spots) * (ring * STEP_M)
			if absf(at.x - spawn.x) <= ASIDE_M and terrain.height(at.x, at.z) <= top and _level(terrain, at, radius):
				return terrain.drop_point(at.x, at.z, 1.05)
	push_error("no level ground of radius %d near the spawn of stage %d" % [radius, stage])
	return terrain.drop_point(spawn.x, spawn.z, 1.05)


static func _level(terrain, at: Vector3, radius: int) -> bool:
	var low := INF
	var high := -INF
	for x in range(-radius, radius + 1, SAMPLE_M):
		for z in range(-radius, radius + 1, SAMPLE_M):
			var height: float = terrain.height(at.x + x, at.z + z)
			low = minf(low, height)
			high = maxf(high, height)
			if high - low > RISE_M:
				return false
	return true
