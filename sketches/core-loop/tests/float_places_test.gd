extends SceneTree

# Where the Dam lets its tank floats go (ambient.json): the two quiet stretches of the canal and the ends of their way,
# measured against the park's own layout, so that neither moves without the other.

const T := preload("res://tests/support/t.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const LAYOUT := "res://src/world/park/park_dam.json"
const CANAL := [112.0, 144.0]
const QUIET := [[-335.0, -100.0], [-45.0, 34.0]]


func _initialize() -> void:
	var t := T.new("float_places_test")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var behind := AmbientKinds.floats_behind("park_dam")
	var ends := AmbientKinds.floats_end("park_dam")
	for stretch: Array in QUIET:
		var open := 0
		for z in range(int(stretch[0]) + 1, int(stretch[1])):
			for x: float in CANAL:
				open += 0 if _in(behind, x, z) else 1
		t.eq("z %d to %d is a quiet stretch over the whole width" % stretch, open, 0)
	for row: Dictionary in layout["stoplog_rows"]:
		var pond: Array = row["pond"]
		var dry := 0
		for x in range(int(pond[0]), int(pond[0] + pond[2])):
			for z in range(int(pond[1]), int(pond[1] + pond[3]) + 6):
				dry += 0 if _in(ends, x, z) else 1
		t.eq("%s: neither the pond nor the timbers are theirs" % row["id"], dry, 0)
		t.check("%s: they still come up to it" % row["id"], not _in(ends, row["at"][0], pond[1] - 1.0))
	var yard: Array = layout["landmark"]["warden"]["anchor"]
	t.check("nor is the first Warden's yard", _in(ends, yard[0], yard[2]) and _in(ends, yard[0], yard[2] - 120.0))
	for row: Dictionary in AmbientKinds.floats_in("park_dam"):
		t.check("%s: does not wait on forbidden ground" % row["id"], not _in(ends, row["at"][0], row["at"][1]))
	quit(t.verdict())


func _in(places: Array[Rect2], x: float, z: float) -> bool:
	return places.any(func(place: Rect2) -> bool: return place.has_point(Vector2(x, z)))
