extends SceneTree

# The one number every lamp of a run is multiplied with: full until the Mind falls, a notch less until the run is over,
# kept through a save, and full again in the next run.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunLamps := preload("res://src/core/run_lamps.gd")
const RunStore := preload("res://src/core/run_store.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://run_lamps_test/"
const PATH := DIR + "run.json"
const NOTCH := 0.7
const FADE := 0.3

var _t := T.new("run_lamps_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_clean()
	_run.call_deferred()


func _clean() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _run() -> void:
	for hz in [60, 90, 120]:
		_fade(hz)
	await _saves()
	_clean()
	quit(_t.verdict())


func _fade(hz: int) -> void:
	var lamps := RunLamps.new()
	var told: Array[float] = []
	lamps.changed.connect(func(share: float): told.append(share))
	lamps.step(1.0 / hz)
	_t.check("%d Hz: before the fall every lamp is full and nothing is told" % hz, lamps.share() == 1.0 and told.is_empty())
	lamps.owe(NOTCH)
	lamps.step(1.0 / hz)
	_t.check("%d Hz: what is owed is kept but not seen yet" % hz, lamps.share() == 1.0 and lamps.kept() == NOTCH and told.is_empty())
	var ticks := 0
	var middle := 1.0
	while lamps.share() > NOTCH and ticks < hz:
		lamps.sink(FADE)
		lamps.step(1.0 / hz)
		ticks += 1
		if ticks == roundi(FADE * hz * 0.5):
			middle = lamps.share()
	_t.check("%d Hz: it takes the time asked for, though it is asked for on every tick" % hz, absf(ticks - FADE * hz) <= 1.0, "%d ticks" % ticks)
	_t.check("%d Hz: half way through it is half way down" % hz, absf(middle - lerpf(1.0, NOTCH, 0.5)) < 0.01, "%.3f" % middle)
	_t.check("%d Hz: every step is told, always downwards, to the notch exactly" % hz, told.size() == ticks and told[-1] == NOTCH
		and range(1, told.size()).all(func(k): return told[k] < told[k - 1]), "%s" % [told])
	lamps.sink(FADE)
	lamps.step(1.0)
	_t.check("%d Hz: it goes down once" % hz, lamps.share() == NOTCH and told.size() == ticks)
	lamps.begin()
	_t.check("%d Hz: the next run is full, and is told so" % hz, lamps.share() == 1.0 and lamps.kept() == 1.0 and told[-1] == 1.0)


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = PATH
	root.add_child(game)
	game.player.source = Intent.Scripted.new()
	return game


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _saves() -> void:
	var game = _boot()
	await _frames(2)
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(5)
	_t.eq("a run begins full", game.ctx.lamps.share(), 1.0)
	_t.check("a run that never lost its lamps writes nothing about them", not RunStore.new(PATH).load().is_empty() and not RunStore.new(PATH).load().has("lamps"))
	game.free()

	game = _boot()
	await _frames(2)
	_t.check("a save without the number is continued full", game.flow.resume_run() and game.ctx.lamps.share() == 1.0)
	game.ctx.lamps.owe(NOTCH)
	_t.eq("owed, and still full", game.ctx.lamps.share(), 1.0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(2)
	game.free()

	game = _boot()
	await _frames(2)
	_t.check("a run saved before the notch was seen is continued with it", game.flow.resume_run() and game.ctx.lamps.share() == NOTCH,
		"%.2f" % game.ctx.lamps.share())
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await _frames(2)
	_t.eq("and it stays down in the next stage", game.ctx.lamps.share(), NOTCH)
	game.free()

	game = _boot()
	await _frames(2)
	_t.check("and through a second save", game.flow.resume_run() and game.ctx.lamps.share() == NOTCH)
	game.free()

	game = _boot()
	await _frames(2)
	game.ctx.lamps.begin(NOTCH)
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(2)
	_t.eq("a new run is full again", game.ctx.lamps.share(), 1.0)
	game.free()
