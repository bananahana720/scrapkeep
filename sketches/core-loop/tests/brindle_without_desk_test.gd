# Brindle's furniture loads with everything it needs, and he still stands there when a piece of it does not load
extends SceneTree

const AtWork := preload("res://src/presentation/brindle_at_work.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Figure := preload("res://src/presentation/brindle_figure.gd")
const Jobs := preload("res://src/core/brindle_jobs.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_without_desk_test")
var _failed_load


class Events:
	signal stage_entered(stage: int, retry: bool)
	signal stage_content_cleared(reason: String)


class Ground:
	var stage := 0

	func is_ready(_stage: int) -> bool:
		return false

	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, up: float): return Vector3(x, up, z)


class Context:
	var events := Events.new()
	var terrain := Ground.new()
	var run = null
	var profile = null


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	BackgroundLoads.request("res://tests/no_such_file.res")
	_failed_load = BackgroundLoads.take("res://tests/no_such_file.res")
	_t.check("a failed load is not what Array.has(null) looks for", _failed_load == null and not [_failed_load].has(null))
	for map in Jobs.ROWS:
		var whole := _files(map)
		for path in whole:
			_t.check("%s loads" % path.get_file(), whole[path] != null)
		var at_work := _at_work()
		at_work.put_to_work(Jobs.row(map), whole)
		if _t.check("%s: he has his furniture and his lantern" % map, at_work.mind != null and _lantern_burns(at_work)):
			_t.eq("%s: he does his own job" % map, at_work.mind.moves, Jobs.JOBS[Jobs.row(map).job].hooked)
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
	var seen := []
	for i in 90 * 12:
		var before: float = 5.0 - i / 90.0
		var move: String = at_work.mind.step(1.0 / 90.0, maxf(0.0, before), 10.0, absf(before) * 20.0 + 10.0)
		if move != "":
			at_work.figure.play(move)
			seen.append(move)
	_t.check("and salutes once as you go by", seen.count("desk_salute") == 1, str(seen))
	at_work.free()


func _at_work() -> AtWork:
	var at_work := AtWork.new()
	root.add_child(at_work)
	at_work.setup(Context.new())
	return at_work


func _lantern_burns(at_work: AtWork) -> bool:
	var lanterns := at_work.get_children().filter(func(child: Node): return child is OmniLight3D)
	return lanterns.size() == 1 and lanterns[0].visible


func _files(map: String) -> Dictionary:
	var out := {}
	for path in AtWork.files(Jobs.row(map)):
		BackgroundLoads.request(path)
		out[path] = BackgroundLoads.take(path)
	return out
