extends SceneTree
# guards: src/world/lamp_fade.gd _show_thin
# smoke: fixed-fps=60 timeout=600s
# What the lens is far from does no work: of the cables of the Islands and of every other park only those near the lens, or
# between it and the ball, look for themselves. And what they put on near the lens is compiled before: drawn, the renderer
# compiles nothing when the lens comes up to a hoop, a mast and a rope for the first time. Headless that is not counted.
# PLANT --plant-all-awake -> [far cables rest]
# PLANT --plant-cold -> [nothing is compiled when the lens comes near]

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PARKS := ["park_islands", "park_pit", "park_dam"]
const Terrain := preload("res://src/world/terrain.gd")
const COUNTS := [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW]


class ErrorLog extends Logger:
	var said: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			said.append("%s:%d %s" % [file.get_file(), line, rationale if rationale else code])


var t := T.new("lens_watch_test")
var lens := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	HoopFade.reset_for_tests()
	root.add_child(lens)
	lens.make_current()
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	for park: String in PARKS:
		await _park(park)
	await _taken_apart()
	sun.free()
	lens.free()
	HoopFade.reset_for_tests()
	quit(t.verdict())


func _park(park: String) -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % park)
	var built := Contraptions.new()
	root.add_child(built)
	# The ground lies 12 m under each cable's ends.
	var cables: Array = map.contraptions.filter(func(row: Dictionary) -> bool: return row.kind == "cable")
	var ground := func(x: float, z: float, _lift := 0.0) -> Vector3:
		var y := 0.0
		for row: Dictionary in cables:
			for end: Vector3 in [row.from, row.to]:
				if Vector2(x - end.x, z - end.z).length() < 1.0:
					y = end.y - 12.0
		return Vector3(x, y, z)
	map.contraptions = cables
	built.setup(map, ground, 14.0, 26.0)
	if T.plant_active("--plant-cold"):
		var watch: GDScript = LensWatch
		for view: Node in watch.get(&"_the_one").get_children():
			view.free()
	var row: Dictionary = cables[0]
	var aside: Vector3 = (row.to - row.from).normalized().cross(Vector3.UP)
	await _look(row.from + Vector3.UP * 900.0, row.from)
	var all := LensWatch.count().y
	t.check("%s: each cable has a hoop, masts and a rope that watch the lens" % park, all >= cables.size() * 2, "%d for %d cables" % [all, cables.size()])
	t.eq("%s: far from everything nothing wakes" % park, _awake(built), 0)
	# As in play: the ball 9 m before the lens, in the middle of the cable, and at its hoop.
	var ways := {"beside its hoop": row.from, "at its end": row.to}
	for where: String in ways:
		await _look(ways[where] + aside * (float(row.radius) + 6.0), ways[where] - aside * 3.0)
		var near := _awake(built)
		var said := "%d of %d fades awake, %s hear the watch" % [near, _fades(built).size(), LensWatch.count()]
		t.check("%s %s: the near ones wake" % [park, where], near >= 1, said)
		t.check("%s %s: far cables rest" % [park, where], near <= 6 and near < _fades(built).size(), said)
		print("%s %s: %s" % [park, where, said])
	if not AppShell.headless():
		await _compiles(park, built, row, aside)
	built.free()
	await process_frame
	t.eq("%s: a park that has gone is watched no more" % park, LensWatch.count().y, 0)


# A park that is left goes leaf by leaf, the last one first, also while the lens is still among a cable's lamps.
func _taken_apart() -> void:
	var from := Vector3(0.0, 12.0, 0.0)
	var to := Vector3(0.0, 12.0, 60.0)
	var park := Node3D.new()
	root.add_child(park)
	var marks := GuideMarks.new()
	park.add_child(marks)
	marks.setup(func(x: float, z: float, _lift := 0.0) -> Vector3: return Vector3(x, 0.0, z), 3)
	marks.cable("left", from, to)
	var lamps := park.find_child("LampFade", true, false)
	var middle := from.lerp(to, 0.5)
	await _look(middle + Vector3(1.0, 0.0, 0.0), middle)
	t.check("a park that is left: the lens is among the lamps", lamps != null and lamps.is_processing() and lamps.get_child_count() > 0)
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	Terrain.Reaper.take(park)
	for k in 120:
		if not is_instance_valid(park):
			break
		await process_frame
	OS.remove_logger(errors)
	t.check("a park that is left: it has gone", not is_instance_valid(park))
	t.eq("a park that is left: its lamps are asked for nothing they no longer have", errors.said, [] as Array[String])
	t.eq("a park that is left: nothing of it is watched", LensWatch.count().y, 0)


# How often the renderer compiled something while the lens came up to each thing for the first time.
func _compiles(park: String, built: Node3D, row: Dictionary, aside: Vector3) -> void:
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	var from: Vector3 = row.from
	var to: Vector3 = row.to
	# Everything is seen whole first.
	for at: Vector3 in [from, to]:
		await _look(at + aside * (float(row.radius) + 25.0), at, 30)
	var before := _compiled()
	for at: Vector3 in [from + aside * (float(row.radius) + 3.0), from.lerp(to, 0.5) + aside * 0.8, to + aside * 3.6]:
		await _look(at, at - aside * 6.0, 20)
	HoopFade.darken(built.find_child(String(row.id) + "_ShackleRing", true, false), true)
	await _look(from + aside * (float(row.radius) + 25.0), from, 20)
	await _look(from + aside * (float(row.radius) + 3.0), from, 20)
	var more := _compiled() - before
	print("%s: compiled %d while the lens came near" % [park, more])
	t.eq("%s: nothing is compiled when the lens comes near" % park, more, 0)


static func _compiled() -> int:
	return COUNTS.reduce(func(sum: int, which: int) -> int: return sum + int(Performance.get_monitor(which)), 0)


func _look(eye: Vector3, at: Vector3, pictures := 3) -> void:
	lens.look_at_from_position(eye, at, Vector3.UP if absf((at - eye).normalized().y) < 0.9 else Vector3.RIGHT)
	for k in pictures:
		await process_frame


static func _fades(built: Node3D) -> Array:
	return built.find_children("HoopFade", "", true, false) + built.find_children("PostFade", "", true, false)


static func _awake(built: Node3D) -> int:
	var fades := _fades(built)
	if T.plant_active("--plant-all-awake"):
		return fades.size()
	return fades.filter(func(node: Node) -> bool: return node.is_processing()).size()
