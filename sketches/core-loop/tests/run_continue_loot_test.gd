extends SceneTree
# guards: src/build/scrap_field.gd lying _waiting

const Continued := preload("res://tests/support/continued_run.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const Panels := preload("res://src/build/panels.gd")
const RunState := preload("res://src/core/run_state.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")

# What lies about in a park, stands to be smashed or hangs on a rack: after Continue none of it pays twice, and the
# luck of the next drop is the one that was coming.
# This file plays the first park; run_continue_loot_parks_test.gd plays the others, for together they take too long for one test.
# The ball is healed every step: one that dies in the middle would fail every later check for no fault of Continue.
# PLANT --plant-killed -> [the ball lives to the end]

const BURSTS := 4
const BURST_PIECES := 30

var _t := T.new(_own_name())
var _c: Continued
var _died := PackedStringArray()


func _own_name() -> String:
	return "run_continue_loot_test"


func _initialize() -> void:
	_c = Continued.new(self, _own_name())
	var _booted := _c.booted.connect(_watch)
	var _stepped := physics_frame.connect(_heal)
	_run.call_deferred()


func _watch(game: Game) -> void:
	var events: GameEvents = game.ctx.events
	var _heard := events.player_died.connect(func() -> void: var _full := _died.append("in park %d" % game.run.stage))


func _heal() -> void:
	var game: Game = _c.game
	if game != null and not T.plant_active("--plant-killed"):
		game.run.hp = game.run.max_hp


func _kill(game: Game) -> void:
	var run: RunState = game.run
	run.damage(1.0e6, "plant")


func _finish() -> void:
	var _lives := _t.check("the ball lives to the end", _died.is_empty(), ", ".join(_died))
	_c.close()
	quit(_t.verdict())


func _streams(build) -> Array:
	return [build.loot_rng, build.panel_rng, build.scrap_rng, build.chain_rng].map(func(rng): return rng.state)


# By kind, amount and the metre they lie on: they bob.
func _lying(game) -> Array:
	var out: Array = game.build.scrap.lying().map(func(row): return "%s %s %d %d" % [row[0], row[4], roundi(row[1]), roundi(row[3])])
	for drop in game.combat.consumables.live_drops():
		out.append("%s %d %d" % [drop.consumable_id, roundi(drop.global_position.x), roundi(drop.global_position.z)])
	out.sort()
	return out


func _scrap_lying(field: ScrapField) -> int:
	var total := 0
	for row: Array in field.lying():
		total += int(row[4]) if row[0] == "scrap" else 0
	return total


func _scribble(value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_scribble(value[key])
		value["scribble"] = true
	elif value is Array and not value.is_read_only():
		for one in value:
			_scribble(one)
		if not value.is_typed():
			value.append("scribble")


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

	# The rack sells one part.
	var rack = await _c.selling()
	var first: int = rack.price(rack.hooks[1].row)
	await _c.ram(rack.hooks[0])
	_t.check("the next piece is dearer", rack.price(rack.hooks[1].row) > first, "%d, was %d" % [rack.price(rack.hooks[1].row), first])
	var shelves: Dictionary = _c.shelves()
	game.player.reset_to(game.ctx.terrain.spawn_point(1) + Vector3.UP * 2.0)
	await _c.ticks(20)

	game.world.activities.pay_find("a_find", Vector3.ZERO, ["common"])
	game.world.rogue_plan = {}
	game.ctx.given.take("rogue")
	game.world.director.stage_time = 321.0
	game.build.loot_rng.randf()
	game.build.panel_rng.randf()
	game.build.dropper.dry = 9
	var active: String = game.combat.actives.active_id if game.combat.get("actives") != null else ""
	# And a crowd bursts in the very moment of the save: most of it has not come out yet.
	var field: ScrapField = game.build.scrap
	var luck: RandomNumberGenerator = game.build.scrap_rng
	var full := _scrap_lying(field)
	var out := field.pieces_out()
	for i in BURSTS:
		field.drop(aside + Vector3(i * 6.0, 0.0, 12.0), BURST_PIECES, luck, true)
	var _whole := _t.eq("all that a crowd drops is saved", _scrap_lying(field) - full, BURSTS * BURST_PIECES)
	game.flow.keep_now()
	var _still := _t.eq("and the save does not bring it out at once", field.pieces_out(), out)
	var streams := _streams(game.build)
	var lying := _lying(game)
	_t.check("things lie about", lying.size() >= 11, str(lying))
	var before: Dictionary = _c.held()
	_t.check("Continue goes on", await _c.again_at_once())
	game = _c.game
	# A worker reads the document while the game goes on, so no list in it may be one the game still holds.
	var given := JSON.stringify(game.ctx.given.to_doc())
	_scribble(game.ctx.given.to_doc())
	_t.check("the document is a copy to the last list", JSON.stringify(game.ctx.given.to_doc()) == given)
	_t.eq("the run is as it was", Continued.difference(before, _c.held()), "")
	_t.eq("the streams of luck go on", _streams(game.build), streams)
	_t.eq("the dry spell goes on", game.build.dropper.dry, 9)
	_t.check("the park is as hard as it was", game.world.director.stage_time >= 321.0, "%.1f" % game.world.director.stage_time)
	_t.check("the rogue stays beaten", game.world.rogue_plan.is_empty())
	var now: Array = game.build.scrap.laid_gone()
	now.sort()
	gone.sort()
	_t.eq("the scrap that was picked up is gone", now, gone)
	_t.eq("the rack asks its new price for the same pieces", _c.shelves(), shelves)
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
	await _laid_once(1)
	await _hidden_elsewhere(1)
	_finish()


# The spots of all pieces on the field, to the tenth of a metre.
func _spots(game) -> Array:
	var out: Array = game.build.scrap.resting_places().map(func(at): return Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0)))
	out.sort()
	return out


# A piece the ball has drawn flies after it until it is taken, so the field is compared once nothing flies any more.
# The ball is set back to the start from up to 450 m away, and a piece drawn at the last moment needs 20 s for that.
func _at_rest(game) -> bool:
	var was := []
	for i in 120:
		await _c.ticks(30)
		var now := _spots(game)
		if now == was:
			return true
		was = now
	return false


# Where the caches lie, to the tenth of a metre, and what is in them.
func _caches(game: Game) -> Array:
	var field: ScrapField = game.build.scrap
	var out: Array = field.caches().map(func(cache: Dictionary) -> Array: return [Vector3(cache["foot"]).snappedf(0.1), cache["id"]])
	out.sort()
	return out


# A run from a version that hid them elsewhere: its caches stay in their old places, and none is lost.
func _hidden_elsewhere(stage: int) -> void:
	# A ball that died left no run to continue. The last check says so, and it is red.
	if not _died.is_empty():
		return
	var game: Game = _c.game
	var places := _caches(game).map(func(row: Array) -> Vector3: return row[0] + Vector3(30.0, 0.0, 0.0))
	_c.change_progress(func(doc: Dictionary) -> void: doc.given.kept.loot.caches = places.map(ParkGiven.spot))
	for time: String in ["once", "twice"]:
		var _on := _t.check("%d, hidden elsewhere, %s: Continue goes on" % [stage, time], await _c.again())
		game = _c.game
		await _c.built()
		await _c.ticks(90)
		var _kept := _t.eq("%d, hidden elsewhere, %s: they lie where the run left them" % [stage, time], _caches(game).map(func(row: Array) -> Vector3: return row[0]), places)
		var flow: Flow = game.flow
		flow.keep_now()


# What a park lays out pays once, in both parks of the first world and one park of each of the next two: Continue twice
# in a row, and what was picked up and what still lies there stay the same.
func _laid_once(stage: int) -> void:
	var game = _c.game
	game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	if T.plant_active("--plant-killed"):
		_kill(game)
	var trail: Array = game.build.scrap.trail_points()
	_t.eq("%d: the first two worlds lay a trail, and nothing is laid by luck" % stage, [not trail.is_empty(), game.ctx.terrain.scrap_lines(stage)], [stage <= 4, []])
	await _c.ticks(90)
	var caches: Array = game.build.scrap.caches()
	_t.check("%d: caches lie at the ribs" % stage, not caches.is_empty(), "%d" % caches.size())
	var scrap: int = game.run.scrap
	for i in mini(5, trail.size()):
		await _c.roll_to(trail[i * (trail.size() / 5)], 12)
	var panels: int = game.run.panels.size()
	await _c.roll_to(caches[0].at, 30)
	game.player.reset_to(game.ctx.terrain.spawn_point(stage) + Vector3.UP * 2.0)
	_t.check("%d: every piece the ball drew has reached it" % stage, await _at_rest(game))
	var gone: Array = game.build.scrap.laid_gone()
	_t.check("%d: pieces of the trail were picked up" % stage, trail.is_empty() or (game.run.scrap > scrap and gone.size() >= 5), "%d of %d" % [gone.size(), trail.size()])
	_t.eq("%d: a cache was picked up" % stage, [game.run.panels.size(), game.build.scrap.caches().size()], [panels + 1, caches.size() - 1])
	gone.sort()
	var lie := _spots(game)
	var hidden := _caches(game)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	for time in ["once", "twice"]:
		if T.plant_active("--plant-moved-spots"):
			_c.change_progress(func(doc): doc.given.kept.laid_scrap = doc.given.kept.laid_scrap.map(func(spot): return "%d_0" % int(spot)))
		_t.check("%d, %s: Continue goes on" % [stage, time], await _c.again())
		game = _c.game
		await _c.built()
		await _c.ticks(90)
		_t.eq("%d, %s: the total stays" % [stage, time], Continued.difference(before, _c.held()), "")
		var now: Array = game.build.scrap.laid_gone()
		now.sort()
		_t.eq("%d, %s: what was picked up is gone" % [stage, time], now, gone)
		var _same := _t.eq("%d, %s: the caches left lie where they lay, with the same parts" % [stage, time], _caches(game), hidden)
		_t.eq("%d, %s: no piece more and none less lies there" % [stage, time], _spots(game), lie)
		game.flow.keep_now()
