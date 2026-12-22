extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# The real Dam: earn, open a cache, free a cage, close the game, continue. Everything is there and nothing pays twice.

var _t := T.new("run_continue_dam_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_dam_test")
	_run.call_deferred()


func _wall(s) -> bool:
	return s.wall != null


func _run() -> void:
	await _c.start(1)
	var game = _c.game
	var run = game.run
	run.add_cogs(1234)
	run.add_scrap(80, Vector3.ZERO)
	run.add_core("test", Vector3.ZERO)
	for part in ["boost_coil", "boost_coil"]:
		run.add_part(part, "test")
	run.kills += 17
	run.damage(10.0, "test")

	# A walled cache whose part is taken, and one whose part still lies there.
	var taken = _c.site("cracked_cache", _wall)
	_t.check("the Dam has a walled cache", taken != null)
	game.world.activities.carve_near(taken.global_position, 0.5)
	await _c.roll_to(taken.pickup.global_position + Vector3(40, 10, 0))
	await _c.roll_to(taken.pickup.global_position)
	_t.check("its part was picked up", taken.pickup_taken, str(run.parts))
	var waiting = _c.site("cracked_cache", _wall)
	var waiting_id := ""
	var lies := Vector3.INF
	if waiting != null:
		waiting_id = waiting.given_id
		game.world.activities.carve_near(waiting.global_position, 0.5)
		lies = waiting.pickup.global_position
	var taken_id: String = taken.given_id

	var cages: Array = game.world.rescue.waiting()
	_t.check("the Dam has a cage", not cages.is_empty())
	var quest: String = cages[0].quest
	game.world.rescue.complete(quest)

	var chest = null
	for device in game.world.interact.devices:
		if device.get("offers") is Array and not device.spent and not device.spec.has("risk"):
			chest = device
			break
	var chest_id := ""
	if chest != null:
		chest_id = chest.id
		chest.fire()
		chest.take(0)

	# The last write is at most two seconds old. Nothing says goodbye to the game.
	await _c.ticks(200)
	_t.check("writing costs under a millisecond", game.flow.last_keep_usec < 1000, "%d us" % game.flow.last_keep_usec)
	var before: Dictionary = _c.held()
	var hp: float = run.hp
	var ids: Array = game.ctx.given.ids()
	await _c.ticks(200)
	_t.eq("standing still changed nothing", _c.difference(before, _c.held()), "")
	_t.check("Continue goes on", await _c.again())
	game = _c.game
	run = game.run
	_t.eq("the run is as it was", _c.difference(before, _c.held()), "")
	_t.check("health is as it was", absf(run.hp - hp) < 5.0, "%.1f, was %.1f" % [run.hp, hp])
	_t.check("the park remembers", ids.all(func(id): return game.ctx.given.taken(id)), str(ids))
	await _c.built()
	before = _c.held()

	for s in game.world.activities.sites:
		if s.given_id == taken_id:
			_t.check("the emptied cache is open and empty", s.done and s.pickup == null and not s.wall.visible)
		if s.given_id == waiting_id:
			_t.check("the part still lies there", s.done and s.pickup != null and s.pickup.global_position.distance_to(lies) < 0.1)
	_t.check("the cage is open", game.world.rescue.is_done(quest) and game.world.rescue.cage(quest).spent)
	for s in game.world.activities.sites.duplicate():
		if s.given_id == taken_id:
			game.world.activities.carve_near(s.global_position, 0.5)
			await _c.roll_to(s.pedestal + Vector3(40, 10, 0))
			await _c.roll_to(s.pedestal)
	game.world.rescue.complete(quest)
	game.world.rescue.cage(quest).fire()
	for device in game.world.interact.devices:
		if device.id == chest_id and chest_id != "":
			_t.check("the chest is empty", device.spent and not device.ready_now())
			device.fire()
			device.take(0)
	await _c.ticks(30)
	_t.eq("nothing pays twice", _c.difference(before, _c.held()), "")
	if waiting_id != "":
		var parts: int = run.parts.size()
		await _c.roll_to(lies + Vector3(40, 10, 0))
		await _c.roll_to(lies)
		_t.eq("the part that was left pays once", run.parts.size(), parts + 1)
	_c.close()
	quit(_t.verdict())
