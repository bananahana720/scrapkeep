extends RefCounted
# Ground laid to a height of its own, where the other stamps add to what is there: a crater, a terraced hill, a ring,
# a cut road, a level yard. A park row with the stamp "lay" says how in its "lay" field:
#   path      [[x, z, y], ...]. One point is a round place, more are a line.
#   ring_m    distances are taken from a circle this wide round a one-point path, not from the point.
#   half_m, dish_m, bank   a road: how far it reaches to each side, how much higher its edge lies than its middle, and
#             the rise over run of the cut or fill beside it, as far as it takes to meet the ground.
#   section, blend_m   instead of a road: [[distance, height above the path], ...]. It replaces the ground out to its
#             last distance and fades into it over blend_m.
#   sector    [from, to, blend] in degrees, 0 is +z and 90 is +x: only this slice round a one-point path.
#   square    a line of two points ends straight instead of round.
#   ease_m    rounds every corner of the section and of the line's heights over this far to each side.

const FIELDS := {"path": "a"}
const NUMBERS := ["ring_m", "half_m", "dish_m", "bank", "blend_m", "ease_m"]
const TABLE_M := 0.5
const EASE_STEPS := 4
# A cut or fill is followed this far up or down.
const BANK_RISE_M := 160.0


static func problem(lay: Dictionary) -> String:
	for key in lay:
		if key not in NUMBERS and key not in ["path", "section", "sector", "square"]:
			return "unknown lay field %s" % key
		if key in NUMBERS and (not (lay[key] is float or lay[key] is int) or lay[key] < 0.0):
			return "lay.%s must be a number from 0" % key
	if not _tuples(lay.path, 3) or lay.path.is_empty():
		return "lay.path must be one or more [x, z, y]"
	if lay.has("section") == (lay.has("half_m") and lay.get("bank", 0.0) > 0.0):
		return "a lay row is a section, or a half_m with a bank above 0"
	if lay.has("section") and (not _tuples(lay.section, 2) or lay.section.size() < 2):
		return "lay.section must be two or more [distance, height]"
	if (lay.has("sector") or lay.has("ring_m")) and lay.path.size() != 1:
		return "sector and ring_m belong to a one-point path"
	if lay.has("sector") and not _tuples([lay.sector], 3):
		return "lay.sector must be [from, to, blend]"
	if lay.get("square", false) and lay.path.size() != 2:
		return "square belongs to a line of two points"
	return ""


static func _tuples(rows, size: int) -> bool:
	return rows is Array and rows.all(func(row) -> bool:
		return row is Array and row.size() == size and row.all(func(v) -> bool: return v is float or v is int))


static func prepare(lay: Dictionary) -> Dictionary:
	var points := PackedVector2Array()
	var heights := []
	var starts := PackedFloat32Array()
	var long := 0.0
	for p in lay.path:
		var at := Vector2(p[0], p[1])
		if not points.is_empty():
			long += points[-1].distance_to(at)
		points.append(at)
		starts.append(long)
		heights.append([long, float(p[2])])
	var ease_m := float(lay.get("ease_m", 0.0))
	var out := {"points": points, "starts": starts, "ring": float(lay.get("ring_m", 0.0)), "heights": _table(heights, ease_m),
		"half": float(lay.get("half_m", 0.0)), "dish": float(lay.get("dish_m", 0.0)), "bank": float(lay.get("bank", 0.0)),
		"blend": float(lay.get("blend_m", 0.0)), "section": PackedFloat32Array(), "square": bool(lay.get("square", false)),
		"sector": lay.get("sector", [])}
	if lay.has("section"):
		out.section = _table(lay.section, ease_m)
		out.half = float(lay.section[-1][0])
	var bank := float(out.bank)
	out["reach"] = float(out.ring) + float(out.half) + (BANK_RISE_M / bank if bank > 0.0 else float(out.blend))
	return out


static func bounds(lay: Dictionary) -> Array:
	var box := Rect2(lay.points[0], Vector2.ZERO)
	for p in lay.points:
		box = box.expand(p)
	# The corners of a square reach further than its sides.
	box = box.grow(float(lay.reach) * (sqrt(2.0) if lay.square else 1.0))
	return [box.position.x, box.position.y, box.end.x, box.end.y]


static func inside(lay: Dictionary, x: float, z: float) -> bool:
	return _near(lay, x, z).x <= float(lay.half) and _share(lay, x, z) >= 0.5


# The ground at (x, z) once this row is laid over `ground`.
static func height(lay: Dictionary, x: float, z: float, ground: float) -> float:
	var share := _share(lay, x, z)
	if share <= 0.0:
		return ground
	var near := _near(lay, x, z)
	if lay.bank > 0.0:
		var edge := clampf(near.x / maxf(lay.half, 0.001), 0.0, 1.0)
		var level: float = near.y + lay.dish * edge * edge
		var give: float = maxf(0.0, near.x - lay.half) * lay.bank
		return lerpf(ground, clampf(ground, level - give, level + give), share)
	if near.x > lay.half + lay.blend:
		return ground
	if near.x > lay.half:
		share *= 1.0 - smoothstep(0.0, lay.blend, near.x - lay.half)
	return lerpf(ground, near.y + _read(lay.section, near.x), share)


static func _share(lay: Dictionary, x: float, z: float) -> float:
	var sector: Array = lay.sector
	if sector.is_empty():
		return 1.0
	var from := float(sector[0])
	var fade := float(sector[2])
	var way := Vector2(x, z) - (lay.points as PackedVector2Array)[0]
	var half := (float(sector[1]) - from) * 0.5
	var off := absf(wrapf(rad_to_deg(atan2(way.x, way.y)) - from - half, -180.0, 180.0))
	return float(off <= half) if fade <= 0.0 else 1.0 - smoothstep(half, half + fade, off)


# x: how far this place is from the line. y: the line's height there.
static func _near(lay: Dictionary, x: float, z: float) -> Vector2:
	var at := Vector2(x, z)
	var points: PackedVector2Array = lay.points
	if points.size() == 1:
		return Vector2(absf(at.distance_to(points[0]) - float(lay.ring)), lay.heights[0])
	var best := INF
	var along := 0.0
	for i in range(1, points.size()):
		var a := points[i - 1]
		var way := points[i] - a
		var long := way.length()
		if long <= 0.0:
			continue
		way /= long
		var run := (at - a).dot(way)
		var on := clampf(run, 0.0, long)
		var far := at.distance_to(a + way * on)
		if lay.square:
			far = maxf(absf((at - a).cross(way)), absf(run - on))
		if far < best:
			best = far
			along = float(lay.starts[i - 1]) + on
	return Vector2(best, _read(lay.heights, along))


static func _table(line: Array, ease_m: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in ceili(float(line[-1][0]) / TABLE_M) + 1:
		var sum := 0.0
		for k in range(-EASE_STEPS, EASE_STEPS + 1):
			sum += _along(line, i * TABLE_M + ease_m * k / EASE_STEPS)
		out.append(sum / (2 * EASE_STEPS + 1))
	return out


static func _along(line: Array, at: float) -> float:
	for i in range(1, line.size()):
		if at < float(line[i][0]):
			return lerpf(line[i - 1][1], line[i][1], clampf(inverse_lerp(line[i - 1][0], line[i][0], at), 0.0, 1.0))
	return line[-1][1]


static func _read(table: PackedFloat32Array, at: float) -> float:
	var i := clampf(at / TABLE_M, 0.0, table.size() - 1)
	return lerpf(table[int(i)], table[mini(int(i) + 1, table.size() - 1)], i - int(i))
