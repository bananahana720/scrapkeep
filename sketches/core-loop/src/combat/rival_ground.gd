extends RefCounted

# Whether a ball can roll to a place: straight, or round something small that stands in between.
# The ground may fall as it likes on the way, but it climbs no steeper than a ball gets up.

const Hitscan := preload("res://src/combat/hitscan.gd")

const STEP := 3.0
const CLIMB := 1.9
const OVER_GROUND := 1.3
const ROUND := 12.0


static func can_roll(terrain, space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if _clear(terrain, space, from, to):
		return true
	var side := way.normalized().cross(Vector3.UP) * ROUND
	for bend in [side, -side]:
		var middle: Vector3 = from + way * 0.5 + bend
		if _clear(terrain, space, from, middle) and _clear(terrain, space, middle, to):
			return true
	return false


static func _clear(terrain, space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var steps := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / STEP))
	var last := Vector3(from.x, terrain.height(from.x, from.z), from.z)
	for k in range(1, steps + 1):
		var next := from.lerp(to, float(k) / steps)
		next.y = terrain.height(next.x, next.z)
		if next.y - last.y > CLIMB:
			return false
		var up := Vector3.UP * OVER_GROUND
		if space != null and not space.intersect_ray(PhysicsRayQueryParameters3D.create(last + up, next + up, Hitscan.WORLD)).is_empty():
			return false
		last = next
	return true
