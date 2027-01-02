extends SceneTree
# Where the plates of the pump's broken core fly, with and without a way for the ball to be rolling.
# guards: src/presentation/flume_pump.gd stave_way
# PLANT --plant-old-way -> [a core broken at rest throws each plate its own way], [and logs no engine error]

const FlumePump := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
const PLATES := 12
var t := T.new("flume_core_plates_test")


# An engine error is no script error, so the verdict alone would let it pass.
class EngineErrors:
	extends Logger
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


func _initialize() -> void:
	var errors := EngineErrors.new()
	OS.add_logger(errors)
	var way := Vector3(0.6, 0.0, -0.8)
	var spread := 0
	var forward := 0
	var sideways := 0
	for i in PLATES:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / PLATES)
		spread += int(_way_of(out, Vector3.ZERO).is_equal_approx(out))
		var rolled := _way_of(out, way)
		forward += int(is_equal_approx(rolled.dot(way), absf(out.dot(way))))
		sideways += int(rolled.slide(way).is_equal_approx(out.slide(way)))
	OS.remove_logger(errors)
	var _r1 := t.eq("a core broken at rest throws each plate its own way", spread, PLATES)
	var _r2 := t.eq("a rolling ball throws every plate on ahead of it", forward, PLATES)
	var _r3 := t.eq("and each plate keeps its sideways part", sideways, PLATES)
	var _r4 := t.eq("and logs no engine error", errors.count, 0)
	quit(t.verdict())


func _way_of(out: Vector3, way: Vector3) -> Vector3:
	if T.plant_active("--plant-old-way"):
		return out.slide(way) + way * absf(out.dot(way))
	return FlumePump.stave_way(out, way)
