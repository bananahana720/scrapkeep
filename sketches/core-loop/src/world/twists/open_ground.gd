extends RefCounted
# Finds ground the ball can roll: no step, no wall, nothing solid, nothing hanging low over it. A way is a row of points
# STEP apart that may bend a little from each to the next, so it follows a valley as a road does.

const Posts := preload("res://src/world/survey_posts.gd")

const TURNS: Array[float] = [0.0, 10.0, -10.0, 20.0, -20.0, 35.0, -35.0, 50.0, -50.0, 75.0, -75.0, 105.0, -105.0, 140.0, -140.0, 180.0]
const BENDS: Array[float] = [0.0, 7.0, -7.0, 14.0, -14.0, 24.0, -24.0]
# So many stretches are looked at in each direction before the search tries the next: it runs within one frame.
const MOST_LOOKS := 24
const LOOK_M := 4.5
const NEAR_TURN := 40.0
const SLOPE := 0.38
const SIDE_SLOPE := 0.4
const BUMP_M := 0.8
const OVER_M := 1.9
const WORLD_MASK := 1
const BETWEEN_LOOKS := 3
const EDGE_M := 12.0
const LANE_HALF_M := 2.0
# Sites get less room than a thing that always stands there keeps: this one goes away again.
const SITE_M := 24.0


# `need`: gap_m from point to point, `lead` points before the first one that counts, `count` of those or at any rate `least`, and side_m: so far
# beside each of them there is open ground too, on both sides if `both`, else on one, by turns where it can be.
# With `between` the ground beside the way is open from point to point too, for a ball that leaves it anywhere.
# Returns [{at, way, side}], the lead first, or nothing. `side` is 1 to the right and -1 to the left.
static func ahead(host: Node3D, terrain, from: Vector3, way: Vector3, need: Dictionary) -> Array[Dictionary]:
	var flat := Vector3(way.x, 0.0, way.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var space := host.get_world_3d().direct_space_state
	var taken := _taken(terrain.map())
	var best: Array[Dictionary] = []
	for turn in TURNS:
		# Far round the ball only when nothing lies in front of it.
		if absf(turn) > NEAR_TURN and not best.is_empty():
			break
		var found := _extend(space, terrain, _floor(terrain, from), flat.rotated(Vector3.UP, deg_to_rad(turn)), need, taken, 0, [0])
		if found.size() >= need.lead + need.least and found.size() > best.size():
			best = found
		if best.size() == need.lead + need.count:
			break
	return best


# The point so many metres along a line of points.
static func along(points: PackedVector2Array, metres: float) -> Dictionary:
	var left := metres
	for i in range(1, points.size()):
		var leg := points[i] - points[i - 1]
		if left <= leg.length() and leg.length() > 0.01:
			return {"at": points[i - 1] + leg.normalized() * left, "way": leg.normalized()}
		left -= leg.length()
	return {}


# The longest rest of the way from here.
static func _extend(space: PhysicsDirectSpaceState3D, terrain, from: Vector3, way: Vector3, need: Dictionary, taken: Array, made: int, looks: Array, last_side := -1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bend in BENDS:
		if looks[0] >= MOST_LOOKS:
			return out
		looks[0] += 1
		var heading := way.rotated(Vector3.UP, deg_to_rad(bend))
		var to := _floor(terrain, from + heading * float(need.gap_m))
		var side := -last_side
		if made >= need.lead:
			if taken.any(func(row: Dictionary) -> bool: return Posts.near(row, Vector2(to.x, to.z))):
				continue
			side = _open_side(space, terrain, to, heading, need, side)
			if side == 0.0 or need.get("between", false) and not _open_between(space, terrain, to, heading, need):
				continue
		if not _rolls(space, terrain, from, heading, need.gap_m):
			continue
		var on: Array[Dictionary] = [{"at": to, "way": heading, "side": side}]
		if made + 1 < need.lead + need.count:
			on.append_array(_extend(space, terrain, to, heading, need, taken, made + 1, looks, side))
		if on.size() > out.size():
			out = on
		if made + out.size() == need.lead + need.count:
			return out
	return out


# The side with open ground beside a point: `first` if it has, else the other, 0 for neither.
static func _open_side(space: PhysicsDirectSpaceState3D, terrain, at: Vector3, way: Vector3, need: Dictionary, first: float) -> float:
	var open := []
	for side: float in [first, -first]:
		var there := _floor(terrain, at + way.cross(Vector3.UP) * side * float(need.side_m))
		if absf(there.y - at.y) < SIDE_SLOPE * float(need.side_m) and _stands(space, there) and not _blocked(space, at, there):
			open.append(side)
	if open.is_empty() or need.both and open.size() < 2:
		return 0.0
	return open[0]


# Whether a ball can roll off to either side anywhere on the last stretch up to a point.
static func _open_between(space: PhysicsDirectSpaceState3D, terrain, to: Vector3, way: Vector3, need: Dictionary) -> bool:
	for back in range(1, BETWEEN_LOOKS + 1):
		if _open_side(space, terrain, _floor(terrain, to - way * float(need.gap_m) * back / (BETWEEN_LOOKS + 1)), way, need, 1.0) == 0.0:
			return false
	return true


# Fights, sites and the lanes that machines run over.
static func _taken(map) -> Array:
	var out: Array = Posts.keep_clear(map).map(func(row: Dictionary) -> Dictionary: return row.merged({"r": minf(row.r, SITE_M)}, true))
	return out + Posts.machine_lanes(map.park) if "park" in map else out


static func _floor(terrain, at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.height(at.x, at.z), at.z)


static func _rolls(space: PhysicsDirectSpaceState3D, terrain, from: Vector3, heading: Vector3, length: float) -> bool:
	var side := heading.cross(Vector3.UP)
	var inside: Rect2 = terrain.map().play_rect.grow(-EDGE_M)
	var sky: float = terrain.map().sky_below()
	var last: Array[Vector3] = []
	var rows: Array[Array] = []
	var steps := ceili(length / LOOK_M)
	for step in steps + 1:
		var here: Array[Vector3] = []
		for s: float in [-1.0, 0.0, 1.0]:
			var at := _floor(terrain, from + heading * length * step / steps + side * LANE_HALF_M * s)
			if not inside.has_point(Vector2(at.x, at.z)) or not is_finite(at.y) or at.y <= sky:
				return false
			here.append(at)
		if absf(here[0].y - here[2].y) > SIDE_SLOPE * LANE_HALF_M * 2.0 or absf(here[1].y - (here[0].y + here[2].y) * 0.5) > BUMP_M:
			return false
		for i in last.size():
			if absf(here[i].y - last[i].y) > SLOPE * length / steps:
				return false
		rows.append(here)
		last = here
	# What needs the physics is asked last: most ground is out before that.
	for step in rows.size():
		if not _stands(space, rows[step][1]):
			return false
		for i in 3 if step > 0 else 0:
			if _blocked(space, rows[step - 1][i], rows[step][i]):
				return false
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
