extends RefCounted
# Ground that is one piece instead of stamps beside each other: a valley that follows a way, a hill, a level place, a
# road cut and filled through all of it. A park's `land_rows` are read from top to bottom and each one changes what
# the rows before it left. Its stamps come on top. Every row works on one point alone, so height() answers for any
# spot and lay() may ask for whole lines at once, on as many threads as there are.
#
# `way_rows` hold the lines something rolls along: [x, z, y] or [x, z, y, speed]. The bake cuts the ground for them
# and the game rolls on them, so the two cannot disagree.

const OPS := {
	"valley": {"way": "s", "soft_m": "n"},
	"wall": {"way": "s", "from_m": "n", "over_m": "n", "rise": "n"},
	"hill": {"at": "v2", "up_m": "n", "radius_m": "n"},
	"pad": {"at": "v2", "y": "n", "radius_m": "n", "soft_m": "n"},
	"road": {"half_m": "n", "bank": "n", "dish_m": "n"},
}
const WAY_FIELDS := {"id": "s", "points": "a"}
# Between two given points a way has this many steps on a smooth curve.
const STEPS := 12
# A row looks no further than this from its line.
const REACH_M := 320.0

var _rows := []


func _init(park: Dictionary) -> void:
	for row in park.get("land_rows", []):
		var op := {"op": row["op"], "row": row}
		if row.has("at"):
			op["at"] = Vector2(row["at"][0], row["at"][1])
		if row.has("way") or row.has("points"):
			var line: Array = way(park, row["way"]) if row.has("way") else row["points"]
			var every := int(row.get("every", 1))
			var points := []
			for i in range(0, line.size(), every):
				points.append(line[i])
			if (line.size() - 1) % every != 0 and row["op"] != "valley":
				points.append(line[-1])
			op["points"] = points
		_rows.append(op)


# The smooth curve through a way's points. The speed, if it has one, goes along with it.
static func way(park: Dictionary, id: String) -> Array:
	for row in park.get("way_rows", []):
		if row["id"] == id:
			return smooth(row["points"])
	return []


static func smooth(given: Array) -> Array:
	var last := given.size() - 1
	var round: bool = given[0] == given[last]
	var out := []
	for i in last:
		var a: Array = given[i - 1] if i > 0 else (given[last - 1] if round else _beyond(given[0], given[1]))
		var d: Array = given[i + 2] if i + 2 <= last else (given[1] if round else _beyond(given[last], given[last - 1]))
		for step in STEPS:
			var t := float(step) / STEPS
			var at := []
			for k in given[i].size():
				at.append(cubic_interpolate(float(given[i][k]), float(given[i + 1][k]), float(a[k]), float(d[k]), t))
			out.append(at)
	out.append(given[last].map(func(v): return float(v)))
	return out


static func _beyond(end: Array, before: Array) -> Array:
	var out := []
	for k in end.size():
		out.append(2.0 * float(end[k]) - float(before[k]))
	return out


func empty() -> bool:
	return _rows.is_empty()


func height(x: float, z: float) -> float:
	return line(z, x, 1.0, 1)[0]


# The heights of a whole square, row after row.
func lay(from: float, step: float, side: int) -> PackedFloat32Array:
	var lines := []
	lines.resize(side)
	var task := WorkerThreadPool.add_group_task(func(j: int): lines[j] = line(from + step * j, from, step, side), side, -1, true, "park land")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var out := PackedFloat32Array()
	for l in lines:
		out.append_array(l)
	return out


# `count` heights along x at one z.
func line(z: float, from: float, step: float, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	for op in _rows:
		var row: Dictionary = op.row
		match String(op.op):
			"valley":
				_valley(out, op.points, float(row.soft_m), z, from, step)
			"wall":
				_wall(out, op.points, row, z, from, step)
			"hill":
				for i in count:
					var off: float = op.at.distance_to(Vector2(from + step * i, z))
					out[i] += float(row.up_m) * (1.0 - smoothstep(0.0, float(row.radius_m), off))
			"pad":
				var edge := float(row.radius_m)
				for i in count:
					var off: float = op.at.distance_to(Vector2(from + step * i, z))
					out[i] = lerpf(out[i], float(row.y), 1.0 - smoothstep(edge, edge + float(row.soft_m), off))
			"road":
				var half := float(row.half_m)
				var near := _near(op.points, z, from, step, count)
				for i in count:
					var off := near[0][i]
					if off < REACH_M * 2.0:
						var y: float = near[1][i] + float(row.dish_m) * pow(clampf(off / half, 0.0, 1.0), 2.0)
						var free := maxf(0.0, off - half) * float(row.bank)
						out[i] = clampf(out[i], y - free, y + free)
	return out


# A soft surface through every point's height.
static func _valley(out: PackedFloat32Array, points: Array, soft_m: float, z: float, from: float, step: float) -> void:
	var soft := soft_m * soft_m
	var sum := PackedFloat64Array()
	sum.resize(out.size())
	var all := sum.duplicate()
	for p in points:
		var dz := (z - float(p[1])) * (z - float(p[1])) + soft
		var px := float(p[0])
		var y := float(p[2])
		for i in out.size():
			var dx := from + step * i - px
			var w := 1.0 / (dx * dx + dz)
			all[i] += w
			sum[i] += w * y
	for i in out.size():
		out[i] = sum[i] / all[i]


# Outside a closed way the ground rises, from a distance on and over a distance.
static func _wall(out: PackedFloat32Array, points: Array, row: Dictionary, z: float, from: float, step: float) -> void:
	var cuts := PackedFloat64Array()
	for i in points.size() - 1:
		var a: Array = points[i]
		var b: Array = points[i + 1]
		if (float(a[1]) > z) != (float(b[1]) > z):
			cuts.append(float(a[0]) + (float(b[0]) - float(a[0])) * (z - float(a[1])) / (float(b[1]) - float(a[1])))
	cuts.sort()
	var near := _near(points, z, from, step, out.size())
	for i in out.size():
		if (cuts.bsearch(from + step * i, false) & 1) == 0:
			out[i] += clampf(near[0][i] - float(row.from_m), 0.0, float(row.over_m)) * float(row.rise)


# For each spot how far the line is, and its height there. Spots out of reach say 1e9.
static func _near(points: Array, z: float, from: float, step: float, count: int) -> Array[PackedFloat64Array]:
	var far := PackedFloat64Array()
	far.resize(count)
	far.fill(1e9)
	var tall := PackedFloat64Array()
	tall.resize(count)
	for k in points.size() - 1:
		var x0 := float(points[k][0])
		var z0 := float(points[k][1])
		var y0 := float(points[k][2])
		var dx := float(points[k + 1][0]) - x0
		var dz := float(points[k + 1][1]) - z0
		var dy := float(points[k + 1][2]) - y0
		var long := dx * dx + dz * dz
		if long <= 0.0 or z < minf(z0, z0 + dz) - REACH_M or z > maxf(z0, z0 + dz) + REACH_M:
			continue
		var first := maxi(0, ceili((minf(x0, x0 + dx) - REACH_M - from) / step))
		var last := mini(count - 1, floori((maxf(x0, x0 + dx) + REACH_M - from) / step))
		for i in range(first, last + 1):
			var x := from + step * i
			var t := clampf(((x - x0) * dx + (z - z0) * dz) / long, 0.0, 1.0)
			var ex := x - x0 - t * dx
			var ez := z - z0 - t * dz
			var d := sqrt(ex * ex + ez * ez)
			if d < far[i]:
				far[i] = d
				tall[i] = y0 + dy * t
	return [far, tall]
