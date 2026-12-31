extends SceneTree
# guards: src/world/trough.gd Line.locate_anywhere

# A ball anywhere in the park asks many times a step where on the water channel it is. The quick search looks only at
# the pieces that can be the nearest, and answers to the last digit what a search of every piece answers.
#   far     spots all over the park and far outside it
#   close   spots beside, over and under the line, in its bends too
#   ties    the line's own points, where two pieces are equally near
#   later   still after the heights of the line have changed
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_cast")

const Trough := preload("res://src/world/trough.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const SPOTS := 3000
const FAR_M := 900.0

var t := preload("res://tests/support/t.gd").new("trough_search_test")


func _initialize() -> void:
	for park: String in ["park_flume", "park_dam", "park_islands", "park_pit"]:
		var data: Dictionary = ParkSchema.read_file("res://src/world/park/%s.json" % park).data
		for row: Dictionary in data.get("trough_rows", []):
			var trough := Trough.from_row(row)
			_line("%s %s" % [park, row["id"]], trough.line)
			_line("%s %s on the ground" % [park, row["id"]], trough.ground_line)
			trough.line.step_down(100.0, 160.0, 12.0)
			trough.ground_line.lie_on(func(x: float, z: float) -> float: return sin(x * 0.05) * 6.0 + cos(z * 0.03) * 9.0, 0.0)
			_line("%s %s, later" % [park, row["id"]], trough.line)
			_line("%s %s on the ground, later" % [park, row["id"]], trough.ground_line)
	t.check("there was a channel to ask", t.checks > 0)
	quit(t.verdict())


func _line(label: String, line: Trough.Line) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots: Array[Vector3] = []
	for p in line.points:
		spots.append(p)
	for i in SPOTS:
		var on := line.at(rng.randf() * line.total)
		if i % 2 == 0:
			spots.append(on + Vector3(rng.randfn(0.0, 25.0), rng.randfn(0.0, 25.0), rng.randfn(0.0, 25.0)))
		else:
			spots.append(Vector3(rng.randf_range(-FAR_M, FAR_M), rng.randf_range(-50.0, 200.0), rng.randf_range(-FAR_M, FAR_M)))
	var wrong := 0
	for spot in spots:
		wrong += int(line.locate_anywhere(spot) != _every_piece(line, spot))
	t.check("%s: the same place, %d pieces" % [label, line.points.size() - 1], wrong == 0, "%d of %d differ" % [wrong, spots.size()])


func _every_piece(line: Trough.Line, p: Vector3) -> Vector3:
	var best := INF
	var out := Vector3.ZERO
	for i in line.points.size() - 1:
		var a := line.points[i]
		var b := line.points[i + 1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var share := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var off := ap - ab * share
		if off.length_squared() < best:
			best = off.length_squared()
			out = Vector3(lerpf(line.runs[i], line.runs[i + 1], share), signf(ab.cross(ap)) * off.length(), p.y - lerpf(a.y, b.y, share))
	return out
