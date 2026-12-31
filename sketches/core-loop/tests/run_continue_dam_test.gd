extends SceneTree
# guards: src/core/flow.gd _mark_start enter_stage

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


func _roll(way: Array) -> void:
	for at in way:
		await _c.roll_to(at + Vector3.UP * 0.3)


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
	_t.check("the Dam has a second walled cache", waiting != null)
	var waiting_id: String = waiting.given_id
	game.world.activities.carve_near(waiting.global_position, 0.5)
	var lies: Vector3 = waiting.pickup.global_position
	var taken_id: String = taken.given_id

	var cages: Array = game.world.rescue.cages.filter(func(c) -> bool: return not c.spent)
	_t.check("the Dam has a cage", not cages.is_empty())
	var quest: String = cages[0].quest
	game.world.rescue.complete(quest)

	var chest = null
	for device in game.world.interact.devices:
		if device.get("offers") is Array and not device.spent and not device.spec.has("risk"):
			chest = device
			break
	_t.check("the Dam has a chest with cards", chest != null)
	var chest_id: String = chest.id
	chest.fire()
	chest.take(0)

	# Loose scrap, twice over the same way, and a part and a repair from the rack.
	var way: Array = game.build.scrap.resting_places().slice(0, 20)
	var scrap: int = run.scrap
	await _roll(way)
	await _roll(way)
	_t.check("loose scrap was picked up", run.scrap > scrap, "%d, was %d" % [run.scrap, scrap])
	run.add_cogs(5000)
	run.hp = run.max_hp * 0.5
	var rack = await _c.selling()
	_t.check("the Dam has a rack that sells", rack != null)
	for i in [0, 2]:
		await _c.ram(rack.hooks[i])
	_t.eq("the rack sold a part and a repair", rack.hooks.map(func(hook) -> bool: return hook.part == null or hook.spent), [true, false, true])
	_t.eq("and counted both", rack.purchases, 2)
	_t.check("the run goes on from the rack", game.ctx.given.taken(game.flow.START_AT))

	# Out of everything's way, so that only the clock runs.
	game.player.reset_to(game.ctx.terrain.spawn_point(1) + Vector3.UP * 2.0)
	game.player.set_frozen(true)
	await _c.ticks(20)

	# The last write is at most two seconds old. Nothing says goodbye to the game.
	var costs := []
	for i in 7:
		await _c.ticks(200)
		costs.append(game.flow.last_keep_usec)
	costs.sort()
	_t.check("writing costs under a millisecond", costs[0] > 0 and costs[3] < 1000, "median of %s us" % [costs])
	var before: Dictionary = _c.held()
	var hp: float = run.hp
	var ids: Array = game.ctx.given.ids()
	var shelves: Dictionary = _c.shelves()
	var laid: int = game.build.scrap.resting_places().size()
	await _c.ticks(200)
	_t.eq("standing still changed nothing", _c.difference(before, _c.held()), "")
	_t.check("Continue goes on", await _c.again_at_once())
	game = _c.game
	run = game.run
	_t.eq("the run is as it was", _c.difference(before, _c.held()), "")
	_t.check("health is as it was", absf(run.hp - hp) < 5.0, "%.1f, was %.1f" % [run.hp, hp])
	_t.check("the park remembers", ids.all(func(id): return game.ctx.given.taken(id)), str(ids))
	await _c.built()
	before = _c.held()
	_t.eq("as much loose scrap lies there", game.build.scrap.resting_places().size(), laid)
	# The two broken walls earned the Long Look, so a rack farther off may have come up as well.
	var now: Dictionary = _c.shelves()
	_t.eq("the racks ask and show what they did", shelves.keys().map(func(at): return now.get(at)), shelves.values())

	var found := 0
	for s in game.world.activities.sites:
		if s.given_id == taken_id:
			found += 1
			_t.check("the emptied cache is open and empty", s.done and s.pickup == null and not s.wall.visible)
		if s.given_id == waiting_id:
			found += 1
			_t.check("the part still lies there", s.done and s.pickup != null and s.pickup.global_position.distance_to(lies) < 0.1)
	_t.eq("both caches are found again", found, 2)
	var cage = game.world.rescue.cage(quest)
	_t.check("the cage stands there, open", cage != null and cage.spent and game.world.rescue.is_done(quest))
	for s in game.world.activities.sites.duplicate():
		if s.given_id == taken_id:
			game.world.activities.carve_near(s.global_position, 0.5)
			await _c.roll_to(s.pedestal + Vector3(40, 10, 0))
			await _c.roll_to(s.pedestal)
	game.world.rescue.complete(quest)
	if cage != null:
		cage.fire()
	var chests := 0
	for device in game.world.interact.devices:
		if device.id == chest_id:
			chests += 1
			_t.check("the chest is empty", device.spent and not device.ready_now())
			device.fire()
			device.take(0)
	_t.eq("the chest is found again", chests, 1)
	await _roll(way)
	run.hp = run.max_hp * 0.5
	rack = await _c.selling()
	for i in [0, 2]:
		await _c.ram(rack.hooks[i])
	var here: Array = _c.racks("part").filter(func(other) -> bool: return other.global_position.distance_to(rack.global_position) < 1.0)
	_t.eq("the empty hooks sell nothing more", [rack.purchases, here.size()], [2, 1])
	await _c.ticks(30)
	_t.eq("nothing pays twice", _c.difference(before, _c.held()), "")
	var parts: int = run.parts.size()
	var gained := []
	game.ctx.events.part_gained.connect(func(part: String, source: String) -> void: gained.append("%s from %s" % [part, source]))
	await _c.roll_to(lies + Vector3(40, 10, 0))
	await _c.roll_to(lies)
	_t.check("the part that was left pays once", run.parts.size() == parts + 1, "%d, was %d, gained %s" % [run.parts.size(), parts, gained])
	_c.close()
	quit(_t.verdict())
