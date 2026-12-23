extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# One park of each later world: every walled cache and every cage is opened, the game is closed and continued.

var _t := T.new("run_continue_worlds_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_worlds_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for stage in [3, 5]:
		await _park(stage)
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	game.run.add_cogs(500 + stage)
	game.run.add_scrap(20, Vector3.ZERO)
	var names := {}
	for s in game.world.activities.sites:
		names[s.given_id] = int(names.get(s.given_id, 0)) + 1
	_t.eq("%d: every job has a name of its own" % stage, names.keys().filter(func(id): return id == "" or names[id] > 1), [])
	names = {}
	for device in game.world.interact.devices:
		names[device.id] = int(names.get(device.id, 0)) + 1
	_t.eq("%d: every device has a name of its own" % stage, names.keys().filter(func(id): return id != "" and names[id] > 1), [])
	var opened := 0
	for s in game.world.activities.sites:
		if s.wall != null and not s.done:
			game.world.activities.carve_near(s.global_position, 0.5)
			opened += 1
	for cage in game.world.rescue.waiting():
		game.world.rescue.complete(cage.quest)
		opened += 1
	await _c.ticks(3)
	_t.check("%d: something was opened" % stage, opened > 0, "%d" % opened)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("%d: Continue goes on" % stage, await _c.again())
	game = _c.game
	_t.eq("%d: the run is as it was" % stage, _c.difference(before, _c.held()), "")
	_t.eq("%d: the park is the same" % stage, game.run.stage, stage)
	await _c.built()
	before = _c.held()
	for s in game.world.activities.sites:
		if s.wall != null:
			_t.check("%d: %s stays open" % [stage, s.given_id], s.done)
			game.world.activities.carve_near(s.global_position, 0.5)
	_t.check("%d: no cage waits" % stage, game.world.rescue.waiting().is_empty())
	await _c.ticks(3)
	_t.eq("%d: nothing pays twice" % stage, _c.difference(before, _c.held()), "")
