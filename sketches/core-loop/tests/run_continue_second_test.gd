extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const Panels := preload("res://src/build/panels.gd")
const Progress := preload("res://src/core/progress.gd")
const T := preload("res://tests/support/t.gd")

# A run ends, by death or by the ending, and the next one is begun, closed and continued. What comes back is the second
# run alone: nothing the first one earned, opened or beat.

var _t := T.new("run_continue_second_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_second_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for ending in ["death", "win"]:
		await _twice(ending)
	_c.close()
	quit(_t.verdict())


func _twice(ending: String) -> void:
	var game = _c.game
	# A pilot let out in the first run never sits in the cage again, and the parks have no neighbour for it yet. This one
	# takes the seat, so that the second run has a cage that must be shut.
	game.world.rescue.guests = func(_map: String) -> Dictionary: return {"kind": "weir_keeper", "who": "dam_judge"}
	await _c.built()
	game.run.add_cogs(1756)
	game.run.add_part("boost_coil", "test")
	game.run.add_panel(Panels.ROWS.keys()[0], Vector3.ZERO)
	var site = _c.site("cracked_cache", func(s): return s.wall != null)
	_t.check("%s: a cache waits in the first run" % ending, site != null)
	if site != null:
		game.world.activities.carve_near(site.global_position, 0.5)
	for cage in game.world.rescue.cages:
		game.world.rescue.complete(cage.quest)
	game.flow.unseal()
	await _c.ticks(3)
	game.flow.keep_now()
	var first: String = game.run.run_id
	var of_first: PackedByteArray = FileAccess.get_file_as_bytes(_c.path + ".park")
	_t.check("%s: the first run has given things" % ending, game.ctx.given.ids().size() >= 3, str(game.ctx.given.ids()))
	if ending == "death":
		game.run.damage(99999.0, "test")
	else:
		game.flow.end_run_summary(true)
	await _c.frames(2)
	_t.check("%s: the first run is over" % ending, game.run.over)

	game.flow.new_run()
	await _c.frames(3)
	await _c.built()
	game.run.add_cogs(7)
	_fresh(game, ending, "the new run", first)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	var second: String = game.run.run_id
	# The first run's file under the second one's name.
	if T.plant_active("--plant-first-runs-file"):
		_c.put_file(_c.path + ".park", of_first)
		_c.change_progress(func(doc):
			doc.run_id = second
			doc.now.run.run_id = second)
	_t.check("%s: Continue goes on with the new run" % ending, await _c.again())
	game = _c.game
	# Continue copies into the run what the profile was ever paid, so that nothing pays twice.
	for id in game.ctx.profile.settled_ids():
		if not String(id).begins_with(Progress.SHIFT_RECEIPT) and not id in before.run.settled:
			before.run.settled.append(id)
	_t.eq("%s: it is as it was" % ending, _c.difference(before, _c.held()), "")
	await _c.built()
	_fresh(game, ending, "the continued run", first)


func _fresh(game, ending: String, who: String, first: String) -> void:
	var label := "%s, %s: " % [ending, who]
	_t.check(label + "is another run", game.run.run_id != first)
	_t.eq(label + "has its own cogs", game.run.cogs, 7)
	_t.check(label + "has no part or panel of the first", not "boost_coil" in game.run.parts and game.run.panels.is_empty(), "%s %s" % [game.run.parts, game.run.panels])
	_t.eq(label + "has been given nothing", game.ctx.given.ids(), [])
	var open: Array = game.world.rescue.cages.filter(func(c): return c.spent).map(func(c): return "cage " + c.quest)
	open.append_array(game.world.activities.sites.filter(func(s): return s.done).map(func(s): return "site " + s.id))
	_t.eq(label + "finds nothing opened", open, [])
	# A neighbour may sit in that cage now, the pilot may not.
	var empty: Array = game.world.rescue.cages.filter(func(c): return c.guest == "").map(func(c): return c.quest)
	_t.eq(label + "stands no cage with the pilot who was let out in the run before", empty, [])
	_t.check(label + "has a Warden to beat", game.flow.sealed and is_instance_valid(game.flow.warden) and not game.flow.run_won and not game.flow.supper_due)
