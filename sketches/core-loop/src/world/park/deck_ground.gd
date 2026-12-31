extends RefCounted

# The ground of a high deck without the terraces that stand on it, for what is laid on the deck and ends at a terrace:
# it runs on into the foot of the wall instead of up its side.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")

const STAMPS := ["plateau", "butte"]
# A plateau this high on another deck is a terrace.
const TERRACE_LEAST_M := 1.0
# The ground begins to climb this far before the wall.
const WALL_FOOT_M := 2.0


# The terraces among a park's rows, as frames.
static func terraces(rows: Array) -> Array:
	var raised := rows.filter(func(row: Dictionary) -> bool: return row["stamp"] in STAMPS and float(row["size"][1]) > TERRACE_LEAST_M).map(ParkStamps.frame)
	return raised.filter(func(f: Dictionary) -> bool:
		return raised.any(func(deck: Dictionary) -> bool: return deck != f and ParkStamps.inside(deck, f["at"].x, f["at"].y)))


# `ground` and what comes back are the scenery's height call: (x, z, lift) -> Vector3.
static func without_terraces(rows: Array, ground: Callable) -> Callable:
	var standing := terraces(rows)
	return func(x: float, z: float, lift: float) -> Vector3:
		var from := Vector2(x, z)
		for f: Dictionary in standing:
			from = _beside(f, from)
		var at: Vector3 = ground.call(from.x, from.y, lift)
		return Vector3(x, at.y, z)


# A place on or close to a terrace moves out to the deck beside its nearest wall.
static func _beside(f: Dictionary, p: Vector2) -> Vector2:
	var off: Vector2 = p - f["at"]
	var u := off.dot(f["along"])
	var v := off.dot(f["across"])
	var out_u: float = f["length"] * 0.5 + WALL_FOOT_M - absf(u)
	var out_v: float = f["width"] * 0.5 + WALL_FOOT_M - absf(v)
	if out_u <= 0.0 or out_v <= 0.0:
		return p
	if out_u < out_v:
		return p + f["along"] * (out_u if u > 0.0 else -out_u)
	return p + f["across"] * (out_v if v > 0.0 else -out_v)


# Whether a road laid by hand runs within `room` of this spot. No rim, wall or mast stands across a road.
static func on_road(roads: Array, at: Vector2, room: float) -> bool:
	for row: Dictionary in roads:
		var path: Array = row["lay"]["path"]
		for i in path.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(at, Vector2(path[i][0], path[i][1]), Vector2(path[i + 1][0], path[i + 1][1]))
			if at.distance_to(near) < float(row["size"][2]) * 0.5 + room:
				return true
	return false
