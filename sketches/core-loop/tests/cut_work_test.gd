extends SceneTree

# A cut over rugged ground is worked out beside the game: the asker is never kept waiting, and the
# shared work gives the very cells that one carver gives.

const T := preload("res://tests/support/t.gd")
const CutWork := preload("res://src/combat/cut_work.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")

const ORIGIN := Vector3(0.0, 1.5, 0.0)

var _t: T = T.new("cut_work_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded")
func _run() -> void:
	var sector := SectorCarver.sector_cells({"origin": ORIGIN, "dir": Vector3.RIGHT, "reach": 30.0, "half": PI / 4.0, "width": 2.5})
	var cells: Array = sector["cells"]
	var hull: Array = sector["hull"]
	var ground := _rugged()
	var shadows: Array = []
	var plain := SectorCarver.new().carve(ORIGIN, cells, shadows, hull, {"faces": ground})
	_t.check("the ground shades the cut", plain.size() > cells.size(), "%d cells of %d" % [plain.size(), cells.size()])

	var work := CutWork.new(ORIGIN, cells, hull, {"faces": ground})
	_t.check("it is not done at once, and the asker goes on", not work.done(false))
	# The same work over again passes the time: at least one worker is as fast as this thread.
	for _i: int in 30:
		if work.done(false):
			break
		SectorCarver.new().carve(ORIGIN, cells, [], hull, {"faces": ground})
	_t.check("asked now and then, it gets done", work.done(false))
	_t.check("the same cells as one carver gives", var_to_str(work.lit_cells()) == var_to_str(plain))
	_t.check("and the same shadows", var_to_str(work.shadows) == var_to_str(shadows))

	var waited := CutWork.new(ORIGIN, cells, hull, {"faces": ground})
	_t.check("who waits has it at once", waited.done(true))
	_t.check("with the same cells", var_to_str(waited.lit_cells()) == var_to_str(plain))

	var blind := CutWork.new(ORIGIN, cells, hull, {"faces": ground, "unreadable": true})
	blind.done(true)
	_t.check("ground that cannot be read leaves nothing lit", blind.lit_cells().is_empty())
	var dropped := CutWork.new(ORIGIN, cells, hull, {"faces": ground})
	dropped.stop()
	_t.check("a stopped one ends with nothing", dropped.done(true) and dropped.lit_cells().is_empty())

	# The engine asks the same workers what a picture shows, and the main thread waits for the answer.
	var busy := CutWork.new(ORIGIN, cells, hull, {"faces": _rugged(26)})
	busy.done(false)
	for _i: int in 400:
		if not busy.lit.is_empty():
			break
		SectorCarver.new().carve(ORIGIN, cells, [], hull, {"faces": ground})
		busy.done(false)
	var urgent := WorkerThreadPool.add_group_task(func(_index: int) -> void: pass, 64, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(urgent)
	var left := busy.lit.filter(func(parts: Variant) -> bool: return not parts is Array).size()
	_t.check("urgent work of the engine goes before it", left > 12, "%d of %d cells left" % [left, cells.size()])
	busy.stop()
	busy.done(true)
	quit(_t.verdict())


# Steep little slopes, each on a plane of its own.
func _rugged(side := 14) -> Array:
	var faces: Array = []
	for x: int in side:
		for z: int in side:
			var at := Vector3(4.0 + x * 25.2 / side, 0.0, -12.6 + z * 25.2 / side)
			var peak := 0.6 + fmod(x * 0.37 + z * 0.61, 1.0) * 1.6
			faces.append([at, at + Vector3(12.6 / side, peak, 12.6 / side), at + Vector3(25.2 / side, 0.0, 0.1 * (z % 3))])
	return faces
