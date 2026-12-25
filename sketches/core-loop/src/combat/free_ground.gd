extends RefCounted

# Shapes of ground that machines keep clear, seen from above. Heights do not count.
# A strip runs along `points`, `half` metres to each side, and begins square at the first point:
#   {"points": [Vector3, ...], "half": 5.0}
# A sector opens from `centre` towards `toward`, `angle_deg` wide in all and `reach` metres deep:
#   {"centre": Vector3, "toward": Vector3, "angle_deg": 90.0, "reach": 60.0}

const SAMPLE_M := 1.0


# How many metres a point is outside the shape, below zero inside it.
static func outside(shape: Dictionary, point: Vector3) -> float:
	var at := Vector2(point.x, point.z)
	if shape.has("points"):
		return _nearest(shape, at).outside
	var out := at - _flat(shape.centre)
	var far := out.length()
	var half := deg_to_rad(float(shape.angle_deg)) * 0.5
	var off := absf(_flat(shape.toward).angle_to(out)) if far > 0.001 else 0.0
	var past_edge := far * sin(clampf(off - half, -PI * 0.5, PI * 0.5))
	return maxf(past_edge, far - float(shape.reach))


# The ways out from a point, shortest first: which one it is, where it leads and how many metres it takes.
# A way keeps its number while the shape moves.
static func ways_out(shape: Dictionary, point: Vector3) -> Array[Dictionary]:
	var at := Vector2(point.x, point.z)
	var out: Array[Dictionary] = []
	if shape.has("points"):
		var near := _nearest(shape, at)
		var side: Vector2 = near.side
		for number: int in [1, -1]:
			out.append(_way(number, side * number, float(shape.half) - float(near.across) * number))
	else:
		var from := at - _flat(shape.centre)
		var far := from.length()
		var toward := _flat(shape.toward).normalized()
		var half := deg_to_rad(float(shape.angle_deg)) * 0.5
		var off := toward.angle_to(from) if far > 0.001 else 0.0
		for number: int in [1, -1]:
			var edge := toward.rotated(half * number)
			out.append(_way(number, edge.orthogonal() * -number, far * sin(clampf(half - off * number, 0.0, PI * 0.5))))
		out.append(_way(0, from / far if far > 0.001 else toward, float(shape.reach) - far))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.metres < b.metres if not is_equal_approx(a.metres, b.metres) else a.number > b.number)
	return out


# Whether the straight way from one point to another goes through the shape.
static func crossed(shape: Dictionary, from: Vector3, to: Vector3) -> bool:
	var steps := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / SAMPLE_M))
	for i in steps + 1:
		if outside(shape, from.lerp(to, float(i) / steps)) < 0.0:
			return true
	return false


static func _way(number: int, way: Vector2, metres: float) -> Dictionary:
	return {"number": number, "way": Vector3(way.x, 0.0, way.y), "metres": metres}


# The stretch of a strip nearest to a point: metres outside, metres across it, and the side that counts as plus.
static func _nearest(shape: Dictionary, at: Vector2) -> Dictionary:
	var best := {"outside": INF, "across": 0.0, "side": Vector2.RIGHT}
	var points: Array = shape.points
	for i in range(1, points.size()):
		var from := _flat(points[i - 1])
		var line := _flat(points[i]) - from
		var length := line.length()
		if length < 0.01:
			continue
		var on := line / length
		var side := on.orthogonal()
		var along := (at - from).dot(on)
		var across := (at - from).dot(side)
		var past := along - length
		var metres := absf(across) - float(shape.half)
		if i == 1 and along < 0.0:
			metres = Vector2(-along, maxf(0.0, metres)).length()
		elif past > 0.0 or along < 0.0:
			metres = Vector2(past if past > 0.0 else -along, across).length() - float(shape.half)
		if metres < float(best.outside):
			best = {"outside": metres, "across": across, "side": side}
	return best


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
