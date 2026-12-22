extends SceneTree

# The ground-trace watcher (src/core/trace_watch.gd) on the Islands' committed trace rows: a ball
# that saw a trace coming and passes it is told of it once per run, at any speed and tick rate.
const T := preload("res://tests/support/t.gd")
const TraceWatch := preload("res://src/core/trace_watch.gd")

var t := T.new("trace_watch_test")


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_islands.json"))
	var rows: Array = park.get("trace_rows", [])
	t.check("the Islands have traces to pass", rows.size() >= 5, "%d rows" % rows.size())
	_speeds(park, rows[1])
	_runs(park, rows[1])
	_line()
	quit(t.verdict())


# Rolls straight along +z from `from_m` before the trace to `to_m` past it, `off` metres to its side,
# and returns what was told.
func _roll(watch: TraceWatch, at: Array, speed: float, hz: int, off: float, from_m := 90.0, to_m := 40.0) -> Array:
	var told := []
	var ball := Vector2(float(at[0]) + off, float(at[1]) - from_m)
	while ball.y < float(at[1]) + to_m:
		ball.y += speed / hz
		told.append_array(watch.step(1.0 / hz, ball, Vector2(0.0, speed)))
	return told


func _speeds(park: Dictionary, row: Dictionary) -> void:
	for hz: int in [60, 90, 120]:
		for speed: float in [10.0, 24.0, 40.0]:
			var watch := TraceWatch.new()
			watch.enter(park)
			var told := _roll(watch, row["at"], speed, hz, 11.0)
			t.check("%d m/s at %d Hz: passing 11 m off is told once" % [speed, hz], told.size() == 1 and told[0]["id"] == row["id"], str(told))
			watch = TraceWatch.new()
			watch.enter(park)
			told = _roll(watch, row["at"], speed, hz, 15.0)
			t.check("%d m/s at %d Hz: passing 15 m off is not" % [speed, hz], told.is_empty(), str(told))
			watch = TraceWatch.new()
			watch.enter(park)
			told = _roll(watch, row["at"], speed, hz, 3.0, -1.0, 60.0)
			t.check("%d m/s at %d Hz: a trace already behind the ball is not told" % [speed, hz], told.is_empty(), str(told))


func _runs(park: Dictionary, row: Dictionary) -> void:
	var watch := TraceWatch.new()
	watch.enter(park)
	var told := _roll(watch, row["at"], 24.0, 90, 0.5)
	t.check("a told trace carries its kind, what stands beside it and its id",
		told == [{"by": String(row["kind"]), "beside": String(row.get("beside", "")), "id": String(row["id"])}], str(told))
	told = _roll(watch, row["at"], 24.0, 90, 0.5)
	watch.enter(park)
	told.append_array(_roll(watch, row["at"], 24.0, 90, 0.5))
	t.check("a second pass in the same run is not told, nor after a retry of the stage", told.is_empty(), str(told))
	watch.new_run()
	watch.enter(park)
	t.check("a new run is told again", _roll(watch, row["at"], 24.0, 90, 0.5).size() == 1, "")


func _line() -> void:
	var park := {"map": "stand_in", "trace_rows": [{"id": "track", "kind": "dent", "beside": "mast", "points": [[-200, 0], [200, 0]]}]}
	var watch := TraceWatch.new()
	watch.enter(park)
	var told := _roll(watch, [130, 0], 24.0, 90, 0.0)
	t.check("a line is met at its nearest point, far from both its ends", told == [{"by": "dent", "beside": "mast", "id": "track"}], str(told))
