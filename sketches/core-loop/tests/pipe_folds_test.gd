# smoke: timeout=60s
extends SceneTree

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")
const T := preload("res://tests/support/t.gd")

# A ball that rolls along a ramp or a chute (`pipe_rows`) meets no kink inside a plate. A plate on a twisting floor
# folds along its diagonal, and at 50 m/s a fold of 7 degrees throws the ball off the road, twice in every metre.

const PARKS: Array[String] = ["dam", "flume", "pit", "sinkhole", "islands", "crown", "kilns"]
const JUMP_DEG := 1.3
## How far what a ball rides on may lie from what the player sees.
const APART_M := 0.3
const SAME_SPOT_M := 0.00001

var _t := T.new("pipe_folds_test")


func _initialize() -> void:
	var rows := 0
	var worst := 0.0
	var apart := 0.0
	var torn := 0
	for park in PARKS:
		var file := "res://src/world/park/park_%s.json" % park
		for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(file)).get("pipe_rows", []):
			if row.has("legs"):
				rows += 1
				var planted := _row("%s %s" % [park, row["id"]], row)
				worst = maxf(worst, planted.x)
				apart = maxf(apart, planted.y)
				torn = maxi(torn, _torn(row))
	_t.check("there are rows to read", rows > 0, "%d" % rows)
	_t.check("planted: plates in one piece kick", worst > JUMP_DEG, "%.1f degrees" % worst)
	_t.check("planted: plates in one piece lie beside what is drawn", apart > APART_M, "%.2f m" % apart)
	_t.check("planted: strips that meet a plate in one piece leave a loose edge", torn > 0, "%d m" % torn)
	quit(_t.verdict())


## With every plate of the row in one piece: the worst jump, and how far they lie from what is drawn.
func _row(named: String, row: Dictionary) -> Vector2:
	var path := PipeSweep.frames(row)
	var cut := PipeSweep.surface(path)
	var whole := _whole(path)
	var before := _worst(whole, path)
	var after := _worst(cut, path)
	_t.check("%s has no kink" % named, after <= JUMP_DEG, "%.2f degrees, %.1f in one piece" % [after, before])
	print("  %s: %d triangles, %d in one piece" % [named, cut.size(), whole.size()])
	if before <= PipeSweep.JUMP_DEG * 0.99:
		_t.check("%s was flat and stays as it is" % named, cut == whole)
	var loose := _loose(cut)
	_t.check("%s has no loose edge" % named, loose == _loose(whole), "%d, %d in one piece" % [loose, _loose(whole)])
	# A kicker shows its solid face itself.
	if row["kind"] != "channel":
		return Vector2(before, 0.0)
	var look := PipeLook.new()
	var drawn := look.ridden_faces(row)
	look.free()
	var off := _apart(cut, drawn)
	var off_whole := _apart(whole, drawn)
	_t.check("%s is ridden where it is drawn" % named, off.x <= APART_M,
		"%.3f m after %.0f m, %.3f in one piece" % [off.x, off.y, off_whole.x])
	return Vector2(before, off_whole.x)


## How many metres of loose edge more a row has whose first half stays in one piece while the second is cut.
static func _torn(row: Dictionary) -> int:
	var path := PipeSweep.frames(row)
	var half: float = path[path.size() / 2].run
	var whole := _whole(path)
	var tris := whole.filter(func(t: Array) -> bool: return t[3] < half)
	tris.append_array(PipeSweep.surface(path).filter(func(t: Array) -> bool: return t[3] >= half))
	return _loose(tris) - _loose(whole)


static func _whole(path: Array) -> Array:
	var out := []
	for i in path.size() - 1:
		var near := PipeSweep.section(path[i])
		var far := PipeSweep.section(path[i + 1])
		for k in near.size() - 1:
			out.append([near[k], far[k], far[k + 1], path[i].run])
			out.append([near[k], far[k + 1], near[k + 1], path[i].run])
	return out.filter(func(t): return (t[1] - t[0]).cross(t[2] - t[0]).length_squared() > 0.000001)


## The biggest jump in slope that a ball meets on its way along the path, between two faces of one step.
static func _worst(tris: Array, path: Array) -> float:
	var out := 0.0
	var at := 0
	for i in tris.size() - 1:
		var one: Array = tris[i]
		var two: Array = tris[i + 1]
		if one[3] != two[3]:
			continue
		var shared := one.slice(0, 3).filter(func(p: Vector3) -> bool: return two.slice(0, 3).has(p))
		if shared.size() < 2:
			continue
		while path[at].run != one[3]:
			at += 1
		var middle: Vector3 = (shared[0] + shared[1]) * 0.5
		var way := _way(path[at], path[at + 1], middle)
		# Pieces of a rounded wall meet in an edge that runs along the travel, and a ball never crosses it.
		if absf((shared[1] - shared[0]).normalized().dot(way)) < 0.9999:
			out = maxf(out, absf(_slope(one, way) - _slope(two, way)))
	return rad_to_deg(out)


## Which way the surface carries a ball that passes `p`, from the nearest piece of the two outlines.
static func _way(near: PipeSweep.Frame, far: PipeSweep.Frame, p: Vector3) -> Vector3:
	var a := PipeSweep.section(near)
	var b := PipeSweep.section(far)
	var best := INF
	var out := near.forward
	for k in a.size() - 1:
		var left := (a[k] + b[k]) * 0.5
		var across := (a[k + 1] + b[k + 1]) * 0.5 - left
		if across.length_squared() < 0.000001:
			continue
		var share := clampf((p - left).dot(across) / across.length_squared(), 0.0, 1.0)
		var off := p.distance_squared_to(left + across * share)
		if off < best:
			best = off
			out = b[k].lerp(b[k + 1], share) - a[k].lerp(a[k + 1], share)
	return out.normalized()


static func _slope(tri: Array, way: Vector3) -> float:
	return asin(clampf((tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized().dot(way), -1.0, 1.0))


## How far the corners and the middles of the ridden faces lie at most from the drawn ones beside them, and after how
## many metres of the way.
static func _apart(ridden: Array, drawn: Dictionary) -> Vector2:
	var starts := drawn.keys()
	var at := 0
	var out := Vector2.ZERO
	for t: Array in ridden:
		while at < starts.size() - 1 and starts[at + 1] <= t[3]:
			at += 1
		for p: Vector3 in [t[0], (t[0] + t[1]) * 0.5, (t[1] + t[2]) * 0.5, (t[2] + t[0]) * 0.5]:
			var off := INF
			for face: PackedVector3Array in drawn[starts[at]]:
				off = minf(off, _off(p, face))
				if off < SAME_SPOT_M:
					break
			if off > out.x:
				out = Vector2(off, t[3])
	return out


static func _off(p: Vector3, corners: PackedVector3Array) -> float:
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	var on := p - normal * (p - corners[0]).dot(normal)
	var inside := true
	var out := INF
	for k in 3:
		var next := corners[(k + 1) % 3]
		inside = inside and (next - corners[k]).cross(on - corners[k]).dot(normal) >= 0.0
		out = minf(out, p.distance_to(Geometry3D.get_closest_point_to_segment(p, corners[k], next)))
	return p.distance_to(on) if inside else out


## Edges with a face on one side only, as metres: the rim of the row. A corner that a neighbour does not share adds to it.
static func _loose(tris: Array) -> int:
	var seen := {}
	for t: Array in tris:
		for k in 3:
			var a: Vector3 = t[k].snappedf(0.001)
			var b: Vector3 = t[(k + 1) % 3].snappedf(0.001)
			if a == b:
				continue
			var key := [a, b] if a < b else [b, a]
			seen[key] = not seen.get(key, false)
	var out := 0.0
	for key: Array in seen:
		if seen[key]:
			out += key[0].distance_to(key[1])
	return roundi(out)
