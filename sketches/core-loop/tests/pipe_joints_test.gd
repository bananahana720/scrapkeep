# smoke: timeout=60s
extends SceneTree

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const T := preload("res://tests/support/t.gd")

# Where a ball rolls from one ramp or chute (`pipe_rows`) onto another, neither row leaves an edge across the way on the
# other's floor. At the end of the Dam's red ramp such an edge stood 3 mm high, and it threw 10 of 12 balls at 15 m/s
# into the air.

const PARKS: Array[String] = ["dam", "flume", "pit", "sinkhole", "islands", "crown", "kilns"]
## An edge this far under a floor is out of a ball's reach, and one this far over it belongs to another storey.
const UNDER_M := 0.02
const OVER_M := 0.3
## An edge along the way is harmless; one that slants more than this (a sine, 17 degrees) is met.
const SLANT := 0.3
## Where such an edge is left: the last metre of the slide's wall, which runs out over the hall's channel, 2 cm up from the
## slide onto the side of that channel, and 2 cm up onto the kicker.
const LEFT: Array[String] = ["dam grate_slide on hall_race", "dam hall_race on grate_slide", "dam high_kick on red_ramp"]
const MM := 0.001
## The ends that go on as a tongue under another floor. Look at a new one before you add it: it is solid and not drawn.
const TONGUES: Array[String] = ["dam red_ramp end", "dam spill_chute start"]
## A tongue starts at its row's end, which may stand this far over the other floor, and is under that floor a metre on.
const STEP_M := 0.005
const SUNK_AFTER_M := 1.0
const SAMPLES := 24

var _t := T.new("pipe_joints_test")


func _initialize() -> void:
	var left: Array[String] = []
	var named_ends: Array[String] = []
	for park in PARKS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_%s.json" % park))
		var paths := {}
		for row: Dictionary in data.get("pipe_rows", []):
			if row.has("legs"):
				paths[row["id"]] = PipeSweep.frames(row)
		var tongues := PipeSweep.tongues(paths)
		print("  %s: %d rows, tongues %s" % [park, paths.size(), tongues])
		for id: String in tongues:
			for end: String in tongues[id]:
				named_ends.append("%s %s %s" % [park, id, end])
			var seen := _shows(id, paths, tongues[id])
			_t.check("%s: the tongue of %s stays under a floor" % [park, id], seen == "", seen)
		left.append_array(_edges(park, paths, tongues))
		if park == "dam":
			var wide := _shows("spill_chute", paths, {"start": Vector2(0.0, 1.0)})
			_t.check("planted: a tongue as wide as the roof way lies beside the ramp", wide.contains("beside"), wide)
			var bare := _edges(park, paths, {})
			for named: String in ["dam spill_chute on red_ramp", "dam red_ramp on spill_chute"]:
				_t.check("planted: without its tongue %s leaves an edge" % named, bare.has(named), str(bare))
	left.sort()
	named_ends.sort()
	_t.eq("row ends with a tongue", named_ends, TONGUES)
	_t.eq("edges across the way on another floor", left, LEFT)
	quit(_t.verdict())


## Where a row's tongues stand over every other floor or lie beside them all; "" when nowhere.
static func _shows(id: String, paths: Dictionary, own: Dictionary) -> String:
	var path: Array[PipeSweep.Frame] = paths[id]
	var first := path[0]
	var last := path[path.size() - 1]
	var found := 0
	for t: Array in PipeSweep.surface(path, own):
		var past := func(p: Vector3) -> float: return maxf((first.at - p).dot(first.forward), (p - last.at).dot(last.forward))
		if maxf(past.call(t[0]), maxf(past.call(t[1]), past.call(t[2]))) < SUNK_AFTER_M:
			continue
		found += 1
		for i in SAMPLES + 1:
			for k in SAMPLES + 1 - i:
				var p: Vector3 = t[0] + (t[1] - t[0]) * i / SAMPLES + (t[2] - t[0]) * k / SAMPLES
				var over := INF
				for other: String in paths:
					if other != id:
						var here := PipeSweep.over_floor(paths[other], p)
						over = here if absf(here) < absf(over) else over
				if over == INF:
					return "beside every floor at %s" % p
				if over > (0.0 if past.call(p) > SUNK_AFTER_M else STEP_M):
					return "%.4f m over the floor at %s" % [over, p]
	return "" if found > 0 else "no tongue found"


static func _edges(park: String, paths: Dictionary, tongues: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in paths:
		var free := _free(PipeSweep.surface(paths[id], tongues.get(id, {})))
		for other: String in paths:
			if other != id and free.any(func(e: Array) -> bool: return _met(e, paths[id], paths[other])):
				out.append("%s %s on %s" % [park, id, other])
	return out


## Whether an edge of one row lies in a ball's reach on the floor of another, slanting to the way of either.
static func _met(edge: Array, own: Array[PipeSweep.Frame], other: Array[PipeSweep.Frame]) -> bool:
	var over := PipeSweep.over_floor(other, edge[0])
	return over > -UNDER_M and over < OVER_M and maxf(_slant(edge, own), _slant(edge, other)) > SLANT


static func _slant(edge: Array, path: Array[PipeSweep.Frame]) -> float:
	var nearest := path[0]
	for f in path:
		if f.at.distance_squared_to(edge[0]) < nearest.at.distance_squared_to(edge[0]):
			nearest = f
	return (edge[1] as Vector3).cross(nearest.forward).length()


## Places every half metre along the edges that have a face on one side only, each with the edge's direction.
static func _free(faces: Array) -> Array:
	var ends := {}
	for t: Array in faces:
		for k in 3:
			var a: Vector3 = (t[k] as Vector3).snappedf(MM)
			var b: Vector3 = (t[(k + 1) % 3] as Vector3).snappedf(MM)
			if a != b:
				var key := [a, b] if a < b else [b, a]
				ends[key] = not ends.has(key)
	var out := []
	for key: Array in ends:
		if ends[key]:
			var edge: Vector3 = key[1] - key[0]
			var count := maxi(1, ceili(edge.length() * 2.0))
			for i in count:
				out.append([(key[0] as Vector3).lerp(key[1], (i + 0.5) / count), edge.normalized()])
	return out
