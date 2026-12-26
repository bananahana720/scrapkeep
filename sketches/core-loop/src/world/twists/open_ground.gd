extends RefCounted
# Finds ground the ball can roll: no step, no wall, nothing solid, nothing hanging low over it. A way is a row of points
# STEP apart that may bend a little from each to the next, so it follows a valley as a road does.

const Posts := preload("res://src/world/survey_posts.gd")

const TURNS: Array[float] = [0.0, 10.0, -10.0, 20.0, -20.0, 35.0, -35.0, 50.0, -50.0, 75.0, -75.0, 105.0, -105.0, 140.0, -140.0, 180.0]
const BENDS: Array[float] = [0.0, 7.0, -7.0, 14.0, -14.0]
# So many stretches are looked at before the search gives up: it runs within one frame.
const MOST_LOOKS := 260
const LOOK_M := 4.5
const SLOPE := 0.34
const SIDE_SLOPE := 0.4
const BUMP_M := 1.2
const OVER_M := 1.9
const WORLD_MASK := 1
const EDGE_M := 12.0
const LEAD_HALF_M := 2.0
# Sites get less room than a thing that always stands there keeps: this one goes away again.
const SITE_M := 24.0


# `need`: gap_m from point to point, lead points before the first one that counts, count of those, and half_m of free
# ground to each side of them. Returns [{at, way}], the lead first, or nothing.
static func ahead(host: Node3D, terrain, from: Vector3, way: Vector3, need: Dictionary) -> Array[Dictionary]:
	var flat := Vector3(way.x, 0.0, way.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var looks := [0]
	var space := host.get_world_3d().direct_space_state
	var taken := _taken(terrain.map())
	for turn in TURNS:
		var found := _extend(space, terrain, _floor(terrain, from), flat.rotated(Vector3.UP, deg_to_rad(turn)), need, taken, 0, looks, turn == 0.0)
		if not found.is_empty():
			return found
		if looks[0] >= MOST_LOOKS:
			break
	return []


# The point so many metres along a line of points.
static func along(points: PackedVector2Array, metres: float) -> Dictionary:
	var left := metres
	for i in range(1, points.size()):
		var leg := points[i] - points[i - 1]
		if left <= leg.length() and leg.length() > 0.01:
			return {"at": points[i - 1] + leg.normalized() * left, "way": leg.normalized()}
		left -= leg.length()
	return {}


# The rest of the way from here, or nothing when it ends too soon.
static func _extend(space: PhysicsDirectSpaceState3D, terrain, from: Vector3, way: Vector3, need: Dictionary, taken: Array, made: int, looks: Array, bends := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bend: float in BENDS if bends else [0.0]:
		if looks[0] >= MOST_LOOKS:
			return out
		looks[0] += 1
		var heading := way.rotated(Vector3.UP, deg_to_rad(bend))
		var half: float = need.half_m if made >= need.lead else LEAD_HALF_M
		if not _rolls(space, terrain, from, heading, need.gap_m, half):
			continue
		var to := _floor(terrain, from + heading * float(need.gap_m))
		if made >= need.lead and taken.any(func(row: Dictionary) -> bool: return Posts.near(row, Vector2(to.x, to.z))):
			continue
		var rest: Array[Dictionary] = []
		if made + 1 < need.lead + need.count:
			rest = _extend(space, terrain, to, heading, need, taken, made + 1, looks)
			if rest.is_empty():
				continue
		out.append({"at": to, "way": heading})
		out.append_array(rest)
		return out
	return out


# Fights, sites and the lanes that machines run over.
static func _taken(map) -> Array:
	var out: Array = Posts.keep_clear(map).map(func(row: Dictionary) -> Dictionary: return row.merged({"r": minf(row.r, SITE_M)}, true))
	return out + Posts.machine_lanes(map.park) if "park" in map else out


static func _floor(terrain, at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.height(at.x, at.z), at.z)


static func _rolls(space: PhysicsDirectSpaceState3D, terrain, from: Vector3, heading: Vector3, length: float, half: float) -> bool:
	var side := heading.cross(Vector3.UP)
	var inside: Rect2 = terrain.map().play_rect.grow(-EDGE_M)
	var sky: float = terrain.map().sky_below()
	var last: Array[Vector3] = []
	var steps := ceili(length / LOOK_M)
	for step in steps + 1:
		var here: Array[Vector3] = []
		for s: float in [-1.0, 0.0, 1.0]:
			var at := _floor(terrain, from + heading * length * step / steps + side * half * s)
			if not inside.has_point(Vector2(at.x, at.z)) or not is_finite(at.y) or at.y <= sky:
				return false
			here.append(at)
		if absf(here[0].y - here[2].y) > SIDE_SLOPE * half * 2.0 or absf(here[1].y - (here[0].y + here[2].y) * 0.5) > BUMP_M:
			return false
		for i in last.size():
			if absf(here[i].y - last[i].y) > SLOPE * length / steps or _blocked(space, last[i], here[i]):
				return false
		if not _stands(space, here[1]):
			return false
		last = here
	return true


static func _blocked(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a + Vector3.UP * OVER_M, b + Vector3.UP * OVER_M, WORLD_MASK)
	ray.hit_from_inside = true
	return not space.intersect_ray(ray).is_empty()


# The height the map gives and the floor the ball meets are the same thing here, and no water or gap lies between.
static func _stands(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 1.5, WORLD_MASK)
	var hit := space.intersect_ray(ray)
	return not hit.is_empty() and absf(hit.position.y - at.y) < 0.6
