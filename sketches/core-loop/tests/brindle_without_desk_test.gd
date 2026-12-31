# Brindle's furniture loads with everything it needs, and he still stands there when a piece of it does not load
extends SceneTree

const AtWork := preload("res://src/presentation/brindle_at_work.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Figure := preload("res://src/presentation/brindle_figure.gd")
const Jobs := preload("res://src/core/brindle_jobs.gd")
const T := preload("res://tests/support/t.gd")
const PLAIN_NULL = null

var _t := T.new("brindle_without_desk_test")
var _failed_load
var _kept := []


class Events:
	signal stage_entered(stage: int, retry: bool)
	signal stage_content_cleared(reason: String)


class Ground:
	var stage := 0

	func is_ready(_stage: int) -> bool:
		return false

	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, up: float): return Vector3(x, up, z)


class Flow:
	func in_play() -> bool:
		return true


# A ball so far away that he goes on with his work.
class Ball:
	func shown_position() -> Vector3:
		return Vector3(0.0, 0.0, 5000.0)

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Context:
	var events := Events.new()
	var flow := Flow.new()
	var player := Ball.new()
	var terrain := Ground.new()
	var run = null
	var profile = null


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	BackgroundLoads.request("res://tests/no_such_file.res")
	Engine.print_error_messages = false
	_failed_load = BackgroundLoads.take("res://tests/no_such_file.res")
	Engine.print_error_messages = true
	_t.check("Array.has passes over a failed load when it looks for null", _failed_load == null and not [_failed_load].has(PLAIN_NULL))
	for map in Jobs.ROWS:
		var whole := _files(map)
		for path in whole:
			_t.check("%s loads" % path.get_file(), whole[path] != null)
		var at_work := _at_work()
		at_work.put_to_work(Jobs.row(map), whole)
		if _t.check("%s: he has his furniture and his lantern" % map, at_work.mind != null and _lantern_burns(at_work)):
			_t.eq("%s: he does his own job" % map, at_work.mind.moves, Jobs.JOBS[Jobs.row(map).job].hooked)
			if Jobs.row(map).has("walks_to"):
				var way := _walks(at_work)
				_t.check("%s: he goes along his way" % map, way > 1.0, "%.2f m" % way)
		at_work.free()
		for path in whole:
			_stands_without(map, whole, path)
	quit(_t.verdict())


# One file at a time is a load that really failed. It is an empty object, and Array.has(null) does not find it
# the way it finds a plain null.
func _stands_without(map: String, whole: Dictionary, path: String) -> void:
	var got := whole.duplicate()
	got[path] = _failed_load
	var at_work := _at_work()
	at_work.put_to_work(Jobs.row(map), got)
	if path in Figure.files():
		_t.check("%s without %s: nobody stands there" % [map, path.get_file()], at_work.figure == null and at_work.mind == null)
		at_work.free()
		return
	if not _t.check("%s without %s: he stands there" % [map, path.get_file()], at_work.figure != null and at_work.mind != null):
		at_work.free()
		return
	_t.check("and no lantern hangs in the air", not _lantern_burns(at_work))
	_t.eq("and nothing of his furniture stands around", at_work.get_children().filter(func(child: Node): return child is not OmniLight3D), [at_work.figure])
	var seen := []
	for i in 90 * 12:
		var before: float = 5.0 - i / 90.0
		var move: String = at_work.mind.step(1.0 / 90.0, maxf(0.0, before), 10.0, absf(before) * 20.0 + 10.0)
		if move != "":
			at_work.figure.play(move)
			seen.append(move)
	_t.check("and salutes once as you go by", seen.count("desk_salute") == 1, str(seen))
	_t.eq("and does not walk off", _walks(at_work), 0.0)
	_keep_paint(at_work)
	at_work.free()


# The renderer still asks for a figure's materials while it is being freed.
func _keep_paint(at_work: AtWork) -> void:
	for view: MeshInstance3D in at_work.find_children("*", "MeshInstance3D", true, false):
		_kept.append_array([view.mesh, view.material_override, view.material_overlay])
		for i in view.get_surface_override_material_count():
			_kept.append(view.get_active_material(i))


func _at_work() -> AtWork:
	var at_work := AtWork.new()
	root.add_child(at_work)
	at_work.setup(Context.new())
	return at_work


# How far he gets in three seconds.
func _walks(at_work: AtWork) -> float:
	var from := at_work.figure.global_position
	for i in 30:
		at_work._process(0.1)
	return from.distance_to(at_work.figure.global_position)


func _lantern_burns(at_work: AtWork) -> bool:
	var lanterns := at_work.get_children().filter(func(child: Node): return child is OmniLight3D)
	return lanterns.size() == 1 and lanterns[0].visible


func _files(map: String) -> Dictionary:
	var out := {}
	for path in AtWork.files(Jobs.row(map)):
		BackgroundLoads.request(path)
		out[path] = BackgroundLoads.take(path)
	return out
