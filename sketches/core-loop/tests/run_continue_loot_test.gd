extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const Panels := preload("res://src/build/panels.gd")
const T := preload("res://tests/support/t.gd")

# What lies about in a park, stands to be smashed or is sold in a ring: after Continue none of it pays twice, and the
# luck of the next drop is the one that was coming.

var _t := T.new("run_continue_loot_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_loot_test")
	_run.call_deferred()


func _streams(build) -> Array:
	return [build.loot_rng, build.panel_rng, build.scrap_rng, build.chain_rng].map(func(rng): return rng.state)


# By kind, amount and the metre they lie on: they bob.
func _lying(game) -> Array:
	var out: Array = game.build.scrap.lying().map(func(row): return "%s %s %d %d" % [row[0], row[4], roundi(row[1]), roundi(row[3])])
	for drop in game.combat.consumables.live_drops():
		out.append("%s %d %d" % [drop.consumable_id, roundi(drop.global_position.x), roundi(drop.global_position.z)])
	out.sort()
	return out


func _run() -> void:
	await _c.start(1)
	var game = _c.game
	game.run.add_cogs(5000)

	# Roll through some laid scrap.
	var laid: Array = game.build.scrap.resting_places()
	var scrap: int = game.run.scrap
	for i in 3:
		await _c.roll_to(laid[i * 7], 12)
	_t.check("laid scrap was picked up", game.run.scrap > scrap and not game.build.scrap.laid_gone().is_empty(), "%d pieces" % game.build.scrap.laid_gone().size())
	game.player.reset_to(game.ctx.terrain.spawn_point(1) + Vector3.UP * 2.0)
	await _c.ticks(20)
	var gone: Array = game.build.scrap.laid_gone()

	# Some things fall and are not picked up.
	var aside: Vector3 = laid[laid.size() - 1] + Vector3(0.0, 0.0, 40.0)
	game.build.scrap.drop(aside, 5, game.build.scrap_rng)
	game.build.scrap.drop_cogs(aside, 4)
	game.build.scrap.drop_panel(aside, Panels.ROWS.keys()[0])
	game.ctx.spawner.drop_consumable("consumable_nitro_siphon", aside)
	await _c.ticks(2)

	# Smash the best paying piece.
	var pieces = game.ctx.destructibles
	var smashed := ""
	for id in pieces.ids():
		var was: Dictionary = pieces.loot()
		pieces.hit_piece(id, "slam", 1.0e6, pieces.bounds_of(id).get_center(), Vector3.DOWN, 60.0, true)
		if pieces.loot() != was:
			smashed = id
			break
	_t.check("something smashed paid", smashed != "", smashed)
	var paid: Dictionary = pieces.loot()

	# One ring sells.
	var ring: Dictionary = {}
	for fab in game.build.fabricators.records():
		if fab.kind == "line":
			ring = fab
			break
	if not ring.is_empty():
		game.build.fabricators.sold(ring)
	var price: int = game.build.fabricators.price_of(ring, game.run.parts) if not ring.is_empty() else 0
	var ring_at: Vector3 = ring.get("at", Vector3.ZERO)

	game.world.activities.pay_find("a_find", Vector3.ZERO, ["common"])
	game.world.rogue_plan = {}
	game.ctx.given.take("rogue")
	game.world.director.stage_time = 321.0
	game.build.loot_rng.randf()
	game.build.panel_rng.randf()
	game.build.dropper.dry = 9
	var active: String = game.combat.actives.active_id if game.combat.get("actives") != null else ""
	game.flow.keep_now()
	var streams := _streams(game.build)
	var lying := _lying(game)
	_t.check("things lie about", lying.size() >= 11, str(lying))
	var before: Dictionary = _c.held()
	_t.check("Continue goes on", await _c.again_at_once())
	game = _c.game
	_t.eq("the run is as it was", _c.difference(before, _c.held()), "")
	_t.eq("the streams of luck go on", _streams(game.build), streams)
	_t.eq("the dry spell goes on", game.build.dropper.dry, 9)
	_t.check("the park is as hard as it was", game.world.director.stage_time >= 321.0, "%.1f" % game.world.director.stage_time)
	_t.check("the rogue stays beaten", game.world.rogue_plan.is_empty())
	var now: Array = game.build.scrap.laid_gone()
	now.sort()
	gone.sort()
	_t.eq("the scrap that was picked up is gone", now, gone)
	if not ring.is_empty():
		for fab in game.build.fabricators.records():
			if fab.at.is_equal_approx(ring_at):
				_t.eq("the ring asks its new price", game.build.fabricators.price_of(fab, game.run.parts), price)
	_t.eq("what lay about lies there", _lying(game), lying)
	await _c.built()
	pieces = game.ctx.destructibles
	_t.eq("the piles have paid what they paid", pieces.loot(), paid)
	pieces.hit_piece(smashed, "slam", 1.0e6, pieces.bounds_of(smashed).get_center(), Vector3.DOWN, 60.0, true)
	_t.eq("the same pile pays nothing", pieces.loot(), paid)
	var once := {}
	for id in pieces.paid().ids:
		once[id] = true
	_t.eq("the list of what has paid names each piece once", pieces.paid().ids.size(), once.size())
	var parts: int = game.run.parts.size()
	game.world.activities.pay_find("a_find", Vector3.ZERO, ["common"])
	_t.eq("the same find pays nothing", game.run.parts.size(), parts)
	if active != "":
		_t.eq("the tool is in its slot", game.combat.actives.active_id, active)
	_c.close()
	quit(_t.verdict())
