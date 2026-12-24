# smoke: timeout=60s
extends SceneTree

const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const T := preload("res://tests/support/t.gd")

# The plates of every ramp and chute (`pipe_rows`) lie flat enough for a fast ball. A plate on a twisting floor folds
# along its diagonal, and at 50 m/s a fold of 7 degrees throws the ball off the road, twice in every metre.

const PARKS: Array[String] = ["dam", "flume", "pit", "sinkhole", "islands", "crown", "kilns"]
const FOLD_DEG := 1.05

var _t := T.new("pipe_folds_test")


func _initialize() -> void:
	var rows := 0
	var worst_uncut := 0.0
	for park in PARKS:
		var file := "res://src/world/park/park_%s.json" % park
		for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(file)).get("pipe_rows", []):
			if row.has("legs"):
				rows += 1
				worst_uncut = maxf(worst_uncut, _row("%s %s" % [park, row["id"]], row))
	_t.check("there are rows to read", rows > 0, "%d" % rows)
	_t.check("planted: plates in one piece across fold", worst_uncut > FOLD_DEG, "%.1f degrees" % worst_uncut)
	quit(_t.verdict())


## The worst fold of the row with every plate in one piece across.
func _row(named: String, row: Dictionary) -> float:
	var path := PipeSweep.frames(row)
	var cut := PipeSweep.surface(path)
	var uncut := _uncut(path)
	var before := _worst(uncut)
	var after := _worst(cut)
	_t.check("%s lies flat" % named, after <= FOLD_DEG, "%.2f degrees, %.1f in one piece; %d triangles, %d in one piece" % [
		after, before, cut.size(), uncut.size()])
	if before <= PipeSweep.FOLD_DEG:
		_t.check("%s was flat and stays as it is" % named, cut == uncut)
	return before


static func _uncut(path: Array) -> Array:
	var out := []
	for i in path.size() - 1:
		var near := PipeSweep.section(path[i])
		var far := PipeSweep.section(path[i + 1])
		for k in near.size() - 1:
			out.append([near[k], far[k], far[k + 1], path[i].run])
			out.append([near[k], far[k + 1], near[k + 1], path[i].run])
	return out.filter(func(t): return (t[1] - t[0]).cross(t[2] - t[0]).length_squared() > 0.000001)


## The two triangles of a plate share its diagonal and follow each other.
static func _worst(tris: Array) -> float:
	var out := 0.0
	for i in tris.size() - 1:
		var one: Array = tris[i]
		var two: Array = tris[i + 1]
		if one[0] == two[0] and one[2] == two[1]:
			out = maxf(out, rad_to_deg(PipeSweep.fold(one[0], one[1], one[2], two[2])))
	return out
