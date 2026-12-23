extends SceneTree

const Clear := preload("res://tools/flora_clear.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Rows := preload("res://src/world/flora_rows.gd")
const T := preload("res://tests/support/t.gd")

# No trunk or crown within reach of a low trough, and nothing at all in front of a start.

var _t := T.new("flora_clearance_test")


func _initialize() -> void:
	(func() -> void:
		for map: String in Clear.MAPS:
			var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Clear.LAYOUT % map))
			var troughs := Clear.bands(layout, ParkProps.world_for(map)["ground"])
			var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(Rows.STANDS_FILE % map))
			var bad := Clear.blocked(map, layout, troughs, stands)
			var shown := Array(bad.slice(0, 4)).map(func(i: int) -> Array: return stands[i])
			_t.check("%s: no plant stands where a ball rides or looks ahead" % map, bad.is_empty(), "%d, such as %s" % [bad.size(), shown])
			# Planted: a tree under the first low stretch of trough and grass at the start are both caught.
			var spawn: Array = layout.spawn.at
			var planted := [["bunchgrass", spawn[0], spawn[1], 0.0, 1.0]]
			if not troughs.is_empty():
				planted.append(["juniper", troughs[0][0].x, troughs[0][0].y, 0.0, 1.0])
				planted.append(["bunchgrass", troughs[0][0].x, troughs[0][0].y, 0.0, 1.0])
			var caught := Clear.blocked(map, layout, troughs, planted)
			_t.check("%s: a planted tree under a trough and grass at the start are caught, grass under a trough is not" % map,
					caught.has(0) and (troughs.is_empty() or (caught.has(1) and (not caught.has(2) or troughs[0][0].distance_to(Vector2(spawn[0], spawn[1])) < Clear.AHEAD_M))))
		quit(_t.verdict())).call_deferred()
