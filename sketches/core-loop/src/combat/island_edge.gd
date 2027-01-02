extends RefCounted

const STEP := 1.5
const DIRECTIONS := 16
const BREAK_SLOPE := 1.2


static func rims(terrain, at: Vector3, reach: float, drop: float) -> Array:
	var out: Array = []
	if terrain == null:
		return out
	var base: float = terrain.height(at.x, at.z)
	for i in DIRECTIONS:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS)
		var d := STEP
		while d <= reach:
			var p := at + dir * d
			if terrain.height(p.x, p.z) < base - drop:
				var rim := at + dir * (d - STEP)
				out.append({"at": Vector3(rim.x, base, rim.z), "dir": dir, "dist": d - STEP})
				break
			d += STEP
	out.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	return out


static func nearest_rim(terrain, at: Vector3, reach: float, drop: float) -> Dictionary:
	var found := rims(terrain, at, reach, drop)
	return found[0] if not found.is_empty() else {}


# The nearest place where the ground breaks off. A slope that only runs down `drop` metres is no edge: what is
# thrown there lands on it again. An edge the way to which rises no more than `drop`
# comes before a nearer one up a hill or a cliff, which a heavy machine may never get to.
static func nearest_break(terrain, at: Vector3, reach: float, drop: float) -> Dictionary:
	return best_break(look_for_breaks(terrain, at, reach, drop, 0, DIRECTIONS, {}))


# One part of that look, over the directions from `first` up to `last`. `seen` is what the parts before it gave back.
static func look_for_breaks(terrain: Variant, at: Vector3, reach: float, drop: float, first: int, last: int, seen: Dictionary) -> Dictionary:
	var out := seen.duplicate()
	if terrain == null:
		return out
	var base: float = terrain.height(at.x, at.z)
	for i in range(first, last):
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS)
		var before := at
		before.y = base
		var top := base
		var d := STEP
		while d <= reach:
			var p := at + dir * d
			p.y = terrain.height(p.x, p.z)
			if p.y < base - drop and before.y - p.y > STEP * BREAK_SLOPE:
				var edge := {"at": before, "dir": dir, "dist": d - STEP}
				if not out.has("near") or d - STEP < float(out.near.dist):
					out["near"] = edge
				if top <= base + drop and (not out.has("level") or d - STEP < float(out.level.dist)):
					out["level"] = edge
				break
			top = maxf(top, p.y)
			before = p
			d += STEP
	return out


static func best_break(seen: Dictionary) -> Dictionary:
	return seen.get("level", seen.get("near", {}))


# How much ground lies inland of a rim before it breaks off again, looked at no farther than `reach`.
static func depth(terrain, rim: Dictionary, reach: float, drop: float) -> float:
	var d := STEP
	while d < reach:
		var p: Vector3 = rim.at - rim.dir * d
		if terrain.height(p.x, p.z) < rim.at.y - drop:
			return d
		d += STEP
	return reach


# How far in from a break the ground is level enough: `near`, or farther where it still rises inland by more than `slope`.
static func level_from(terrain, rim: Dictionary, near: float, far: float, slope: float) -> float:
	var d := near
	while d < far:
		var here: Vector3 = rim.at - rim.dir * d
		var inland: Vector3 = here - rim.dir * STEP
		if terrain.height(inland.x, inland.z) - terrain.height(here.x, here.z) <= STEP * slope:
			break
		d += STEP
	return minf(d, far)


static func far_rim(terrain, rim: Vector3, dir: Vector3, span: float, level: float, rise: float) -> Vector3:
	if terrain == null:
		return Vector3.INF
	var d := STEP
	while d <= span:
		var p := rim + dir * d
		var h: float = terrain.height(p.x, p.z)
		if h >= level - rise:
			return Vector3(p.x, h, p.z)
		d += STEP
	return Vector3.INF


static func falls_ahead(terrain, at: Vector3, dir: Vector3, ahead: float, drop: float) -> bool:
	if terrain == null or dir.length_squared() < 0.0001:
		return false
	var p := at + Vector3(dir.x, 0.0, dir.z).normalized() * ahead
	return terrain.height(p.x, p.z) < terrain.height(at.x, at.z) - drop
