extends SceneTree

# No ground stands inside a water tube: in every park the baked ground stays outside the bore of every row of kind
# water_tube, all round it and from the start of the full bore to the way out. Ground in there stops a ball dead in the ride.
# Planted: a ridge across each tube, and a wall that only reaches over its floor, are found. So is the park's own rock
# where the room cut out of it for a tube is left out.

const T := preload("res://tests/support/t.gd")
const Traps := preload("res://tests/support/ground_traps.gd")
const ParkRock := preload("res://src/world/park/park_rock.gd")
const WaterTube := preload("res://src/world/water_tube.gd")

const PARK_DIR := "res://src/world/park"
# The bore's own wall may lie this deep in the ground.
const SKIN_M := 0.25
const SILL_M := 1.0
const RIDGE_M := 40.0
const RIDGE_CELLS := 5

var _t := T.new("water_tube_ground_test")


func _initialize() -> void:
	var tubes := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		var park = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [PARK_DIR, file])) if file.begins_with("park_") and file.ends_with(".json") else null
		if not park is Dictionary or not park.has("contraption_rows"):
			continue
		var rows: Array = park["contraption_rows"].filter(func(row: Dictionary) -> bool: return row["kind"] == WaterTube.KIND)
		if rows.is_empty():
			continue
		var heights: PackedFloat32Array = Traps.of_park(park["map"])["heights"]
		_uncut(park, rows, heights)
		for row: Dictionary in rows:
			tubes += 1
			var course := WaterTube.Course.new(row)
			var name := "%s, %s" % [park["map"], row["id"]]
			var found := inside(course, heights)
			_t.check("%s: no ground in the bore" % name, found.is_empty(), "ground stands in it at %d places, the worst %s" % [found.size(), _worst(found)])
			var middle := course.frame(course.straight * 0.5).origin
			_t.check("PLANTED: %s, a ridge across it is found" % name, not inside(course, _with(heights, middle, middle.y + RIDGE_M)).is_empty())
			_t.check("PLANTED: %s, a sill on its floor is found" % name, not inside(course, _with(heights, middle, _floor(course) + SILL_M)).is_empty())
	_t.check("there are water tubes", tubes > 0, str(tubes))
	quit(_t.verdict())


func _uncut(park: Dictionary, rows: Array, heights: PackedFloat32Array) -> void:
	var rocks: Array = park.get("rock_rows", []).duplicate(true)
	var niches := 0
	for rock: Dictionary in rocks:
		niches += rock.get("niches", []).size()
		rock.erase("niches")
	if niches == 0:
		return
	var solid := heights.duplicate()
	ParkRock.lay(solid, park.merged({"rock_rows": rocks}, true))
	var hit := rows.filter(func(row: Dictionary) -> bool: return not inside(WaterTube.Course.new(row), solid).is_empty())
	_t.check("PLANTED: %s, the rock without its %d niches fills a tube" % [park["map"], niches], not hit.is_empty(),
			", ".join(hit.map(func(row: Dictionary) -> String: return row["id"])))


# Every place on the bore's wall that the ground is higher than: {s: metres down the tube, at, deep: metres of ground over it}.
static func inside(course: WaterTube.Course, heights: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in WaterTube.Course.stations(0.0, course.total):
		for at in course.ring(s, -SKIN_M):
			var deep := _height(heights, at.x, at.z) - at.y
			if deep > 0.0:
				out.append({"s": roundf(s), "at": at.round(), "deep": snappedf(deep, 0.1)})
	return out


static func _worst(found: Array[Dictionary]) -> Dictionary:
	var worst := {}
	for one in found:
		if worst.is_empty() or one["deep"] > worst["deep"]:
			worst = one
	return worst


static func _floor(course: WaterTube.Course) -> float:
	var low := INF
	for at in course.ring(course.straight * 0.5, -SKIN_M):
		low = minf(low, at.y)
	return low


static func _height(heights: PackedFloat32Array, x: float, z: float) -> float:
	var p := (Vector2(x, z) + Vector2.ONE * Traps.HALF) / Traps.STEP
	var i := clampi(int(p.x), 0, Traps.SIDE - 2)
	var j := clampi(int(p.y), 0, Traps.SIDE - 2)
	var k := j * Traps.SIDE + i
	return lerpf(lerpf(heights[k], heights[k + 1], p.x - i), lerpf(heights[k + Traps.SIDE], heights[k + Traps.SIDE + 1], p.x - i), p.y - j)


static func _with(heights: PackedFloat32Array, middle: Vector3, to: float) -> PackedFloat32Array:
	var out := heights.duplicate()
	var at := Vector2i((Vector2(middle.x, middle.z) + Vector2.ONE * Traps.HALF) / Traps.STEP)
	for j in range(-RIDGE_CELLS, RIDGE_CELLS + 1):
		for i in range(-RIDGE_CELLS, RIDGE_CELLS + 1):
			out[(at.y + j) * Traps.SIDE + at.x + i] = to
	return out
