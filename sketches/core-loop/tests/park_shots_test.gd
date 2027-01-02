# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends SceneTree
# guards: src/combat/combat.gd thrown_flown
# guards: src/combat/machine_throw.gd flown

# A park that plays as a pinball table (docs/DESIGN.md, "The park as a table"). The rules alone: a chain grows by
# different shots only, pays only for machines beaten in it, starts a mode at three shots and a peak at six machines.
# The rows: every shot named for a park stands in it, with three of them near enough for one chain. In the game: a
# fast ball through a shot makes it, a slow one does not, a thrown machine does, three call the horde, the ball keeps its speed, and with the dial at 0 there is no table.
# Evidence limit: whether the lights can be read and whether it is fun is for a drawn run and a player.

const Game := preload("res://src/game.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Director := preload("res://src/world/director.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Horde := preload("res://src/world/horde.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const TableRows := preload("res://src/world/table_rows.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const STAGE := 1
# What a ball rolls at when it presses on, for the way between two shots. Estimate, kept low.
const CRUISE_MPS := 18.0
const TURN_M := 20.0
# Two shots this near, in a straight line, give the ball a next one from most places. All but one shot of a park has them:
# a wide park with seven had two or three that did not.
const NEAR_M := 150.0
# These are still too wide for that. Each says how many of its shots have two others near today: fewer is a loss. A park
# where all but one have them leaves the list. In park_flume two lie alone on purpose: they give the long road to the
# Warden something to play with (park-road-play.test.mjs).
const STILL_WIDE: Dictionary[String, int] = {"park_flume": 7, "park_kilns": 7, "park_track": 0}

var t := T.new("park_shots_test")
var g: Game
var told: Array = []
var _ok := true
var _paid := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rules()
	_ok = t.check("every park of the first two worlds is a table",
		["park_dam", "park_flume", "park_pit", "park_sinkhole"].all(func(id: String) -> bool: return id in TableRows.tables()))
	for map_id: String in TableRows.tables():
		_rows(map_id)
	await _in_park()
	quit(t.verdict())


func _rules() -> void:
	var r := TableRules.new(["a", "b", "c", "d", "e"])
	r.wreck(10.0)
	_ok = t.check("a machine beaten outside a chain pays nothing", r.pot == 0.0)
	_ok = t.check("a shot starts a chain, the same one again adds nothing", r.shoot("a") and not r.shoot("a") and r.mult == 1)
	_ok = t.check("an unknown place is no shot", not r.shoot("x"))
	r.wreck(10.0)
	_ok = t.check("at x1 a machine claims the pay of the shot and no more", is_equal_approx(r.pot, TableRules.SHOT_PAY))
	r.wreck(10.0)
	_ok = t.check("the second one finds nothing left to claim", is_equal_approx(r.pot, TableRules.SHOT_PAY))
	_ok = t.check("two shots are no mode yet", r.shoot("b") and r.phase == TableRules.NONE)
	_ok = t.check("three are", r.shoot("c") and r.phase == TableRules.MODE)
	_ok = t.check("the chain holds while the mode runs", r.tick(TableRules.LINK_S + 1.0) == 0.0 and r.mult == 3)
	r.wreck(10.0)
	_ok = t.check("a machine beaten counts for the pay", r.pot > 0.0)
	for _i in TableRules.PEAK_WRECKS - 2:
		r.wreck(10.0)
	_ok = t.check("one machine short of the peak", r.phase == TableRules.MODE)
	r.wreck(10.0)
	_ok = t.check("the sixth machine starts it", r.phase == TableRules.PEAK)
	_ok = r.shoot("d")
	_ok = r.shoot("e")
	_ok = t.check("with all shots made the others light again and the chain goes on", r.mult == 5 and r.lit("a") and not r.lit("e") and r.all_made())
	_ok = r.shoot("a")
	_ok = t.check("the chain stops at x5", r.mult == TableRules.MOST)
	var owed := r.pot
	_ok = t.check("a chain that ends pays once, and every light is on", is_equal_approx(r.tick(TableRules.PEAK_S), owed) and r.pot == 0.0 and r.mult == 0 and r.lit("a"))
	_ok = t.check("without a chain its time is whole", is_equal_approx(r.time_share(), 1.0))
	_ok = r.shoot("b")
	_paid = r.tick(TableRules.LINK_S * 0.5)
	_ok = t.check("half its time later half is left", is_equal_approx(r.time_share(), 0.5))
	_paid = r.tick(TableRules.LINK_S, true)
	_ok = t.check("a flight takes no time from it", is_equal_approx(r.time_share(), 0.5) and r.mult == 1)
	r.left_s = TableRules.LINK_S
	_paid = r.tick(5.0)
	r.wreck(10.0)
	_ok = t.check("a machine beaten gives a second back", is_equal_approx(r.left_s, TableRules.LINK_S - 4.0))
	r.wreck(1.0, 0.5)
	_ok = t.check("a light machine gives its share", is_equal_approx(r.left_s, TableRules.LINK_S - 3.5))
	_ok = r.shoot("c")
	r.wreck(10.0)
	_ok = t.check("two shots without a mode run out by themselves", r.phase == TableRules.NONE and r.tick(TableRules.LINK_S) > 0.0 and r.mult == 0)
	var alone := TableRules.new(["a", "b", "c", "d", "e"])
	for id: String in alone.ids:
		_ok = alone.shoot(id)
	_ok = t.check("shots without a fight pay nothing", alone.tick(TableRules.MODE_S) == 0.0 and alone.mult == 0)
	_ok = alone.shoot("a")
	alone.wreck(0.0)
	_ok = t.check("what a chain left behind is not claimed in the next one", is_equal_approx(alone.pot, TableRules.SHOT_PAY))
	var all := TableRules.new(["a", "b", "c", "d", "e"])
	for id: String in all.ids:
		_ok = all.shoot(id)
	all.wreck(0.0)
	_ok = t.check("each step of a chain makes its shot worth more", is_equal_approx(all.pot, TableRules.SHOT_PAY * 15.0))
	var picks := TableRules.new(["a", "b", "c", "d", "e"])
	_ok = picks.shoot("a")
	_ok = t.check("the second shot does not decide yet", not picks.decides("b") and picks.offers("b") and not picks.offers("a"))
	_ok = picks.shoot("b", true)
	_ok = t.check("a throw makes the shot", picks.mult == 2)
	_ok = t.check("it pays twice as much", is_equal_approx(picks.thrown_pay(), TableRules.SHOT_PAY * 2.0 * 2.0))
	_ok = t.check("and nothing waits for a machine", is_equal_approx(picks.waits, TableRules.SHOT_PAY))
	_ok = t.check("the third one decides, whichever it is", picks.decides("d") and picks.decides("e") and not picks.decides("a"))
	_ok = picks.shoot("d")
	_ok = picks.shoot("e")
	_ok = t.check("the one that started the mode stays the choice", picks.closed_by == "d" and picks.offers("d") and not picks.offers("c"))
	_paid = picks.end()
	_ok = t.check("the next chain chooses again", picks.closed_by == "" and picks.offers("d"))


func _rows(map_id: String) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	var shots := TableRows.shots_of(park)
	_ok = t.eq("%s: every shot it names stands in the park" % map_id, shots.size(), TableRows.of(map_id).size())
	_ok = t.check("%s: five to ten shots" % map_id, shots.size() >= 5 and shots.size() <= 10, str(shots.size()))
	var kinds := {}
	var nearest := INF
	var most_together := 0
	var close := 0
	for a: Dictionary in shots:
		kinds[a.kind] = true
		var here: Vector2 = a.at
		var near := 0
		for b: Dictionary in shots:
			var there: Vector2 = b.at
			if a.id != b.id:
				nearest = minf(nearest, here.distance_to(there))
				near += int(here.distance_to(there) <= CRUISE_MPS * TableRules.LINK_S)
		most_together = maxi(most_together, near + 1)
		close += int(shots.filter(func(b: Dictionary) -> bool: return a.id != b.id and here.distance_to(b.at) <= NEAR_M).size() >= 2)
	var full := close >= shots.size() - 1
	if map_id in STILL_WIDE:
		_ok = t.check("%s: too wide still, and %d shots or more have two others within %.0f m" % [map_id, STILL_WIDE[map_id], NEAR_M],
			close >= STILL_WIDE[map_id] and not full, "%d of %d" % [close, shots.size()])
	else:
		_ok = t.check("%s: all shots but one have two others within %.0f m" % [map_id, NEAR_M], full, "%d of %d" % [close, shots.size()])
	var warden := Vector2(park.landmark.beacon[0], park.landmark.beacon[1])
	for shot: Dictionary in shots:
		var spot: Vector2 = shot.at
		_ok = t.check("%s %s: a ball that made it has a second to turn before the Warden's ring" % [map_id, shot.id],
			spot.distance_to(warden) - ParkTable.REACH_M - float(park.landmark.reach_m) >= TURN_M, "%.0f m" % spot.distance_to(warden))
	for row: Dictionary in park.contraption_rows:
		if row.has("target") and shots.any(func(s: Dictionary) -> bool: return s.id == row.id):
			_ok = t.check("%s %s: it throws the ball clear of the Warden's ring" % [map_id, row.id],
				Vector2(row.target[0], row.target[2]).distance_to(warden) > float(park.landmark.reach_m))
	_ok = t.check("%s: two kinds or more" % map_id, kinds.size() >= 2)
	_ok = t.check("%s: no two shots share ground" % map_id, nearest > ParkTable.REACH_M * 2.0, "%.0f m" % nearest)
	_ok = t.check("%s: three within one chain of each other" % map_id, most_together >= TableRules.MODE_SHOTS, str(most_together))


func _in_park() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	var _a: Variant = _flow().call(&"press_start")
	_a = _flow().call(&"choose_class", 0)
	await physics_frame
	ChallengeDials.set_overrides({ParkTable.DIAL: 0.0})
	await _enter()
	_ok = t.check("with the dial at 0 there is no table", _table() == null)
	ChallengeDials.set_overrides({ParkTable.DIAL: 1.0})
	await _enter()
	var table := _table()
	if not t.check("with the dial at 1 the park has one", table != null):
		return
	var crowd: Director = _world().get(&"director")
	_ok = t.check("the park's crowd knows which mouths are lit", crowd.lit_shots.is_valid() and crowd.lit_shots.call() == table.lit_places())
	for shot in table.shots():
		var drop: Vector3 = _ground().call(&"drop_point", shot.at.x, shot.at.z, 1.0)
		_ok = t.check("%s: a ball can stand in the middle" % shot.id, ParkTable.within(shot.at, drop), "%s against %s" % [shot.at, drop])
	var bus: GameEvents = g.events
	var _b := bus.table_shot.connect(func(id: String, _at: Vector3, mult: int) -> void: told.append([id, mult]))
	var shot := table.shots()[3]
	# From the edge of the mouth, or it would stop before it and prove nothing.
	var edge := shot.at + Vector3.LEFT * (ParkTable.REACH_M + 1.0)
	edge.y = _ground().call(&"height", edge.x, edge.z)
	edge.y += 1.2
	var slow: PlayerBall = g.player
	slow.reset_to(edge, Vector3.RIGHT * 14.0)
	var came_in := false
	for _k in 40:
		await physics_frame
		came_in = came_in or ParkTable.within(shot.at, slow.shown_position())
	_ok = t.check("the slow ball rolls into the mouth", came_in)
	_ok = t.eq("a slow ball makes no shot", told, [])
	await _enter()
	table = _table()
	var kept := await _roll_through(shot.at, 30.0)
	_ok = t.eq("a fast one does, once", told, [[shot.id, 1]])
	_paid = table.rules.end()
	await _thrower(table)
	_paid = table.rules.end()
	told.assign([[shot.id, 1]])
	_ok = table.rules.shoot(shot.id)
	var other := table.shots()[4]
	var high: Vector3 = other.at + Vector3.UP * 3.0
	table.thrown(high + Vector3.LEFT * 20.0, high + Vector3.LEFT * 10.0)
	table.thrown(high + Vector3.LEFT * 10.0, high + Vector3.RIGHT * 10.0)
	_ok = t.eq("a thrown machine that flies through makes the next one", told, [[shot.id, 1], [other.id, 2]])
	_paid = table.rules.end()
	var fifth := table.shots()[5]
	var mid: Vector3 = fifth.at + Vector3.UP * 3.0
	var combat: Node = g.ctx.spawner
	var hulks: Array = combat.get(&"_hulks")
	hulks.append({"at": mid + Vector3.LEFT * 12.0, "vel": Vector3.RIGHT * 40.0, "radius": 1.0, "left": 1.1, "hit": {}, "mult": 1.0, "thrown": true, "heft": 1.0, "bounced": false, "skips": 0, "whole": true, "once": true})
	for _i in 30:
		await physics_frame
	_ok = t.eq("the table sees a thrown wreck fly", told.size(), 3)
	var build: Node = g.ctx.build
	var cogs: int = build.call(&"give_cogs", shot.at, TableRules.SHOT_PAY * 15.0)
	_ok = t.check("five shots pay about 45 cogs here", absi(cogs - 45) <= 1, "%d" % cogs)
	_paid = table.rules.end()
	await _throws_a_live_one(table)
	_paid = table.rules.end()
	_ok = table.rules.shoot(shot.id) and table.rules.shoot(other.id)
	g.ctx.calm = false
	for _i in 3:
		await physics_frame
	var called: Array = []
	var horde: Horde = _world().get(&"horde")
	var _c := horde.horde_called.connect(func(_at: Vector3, asked: bool) -> void: called.append(asked))
	table.rules.left_s = TableRules.LINK_S
	var third: Vector3 = table.shots()[0].at + Vector3.UP * 3.0
	table.thrown(third + Vector3.LEFT * 10.0, third + Vector3.RIGHT * 10.0)
	for _i in 10:
		await physics_frame
	_ok = t.eq("the third shot of a chain starts the mode and calls the horde", [table.rules.phase, called], [TableRules.MODE, [true]])
	g.ctx.calm = true
	await _choice(table)
	ChallengeDials.set_overrides({ParkTable.DIAL: 0.0})
	await _enter()
	told.clear()
	var bare := await _roll_through(shot.at, 30.0)
	_ok = t.check("the ball rolls on as it does without a table", kept.is_equal_approx(bare), "%s against %s" % [kept, bare])
	g.free()


# The whole way: the ball has a live machine, the player looks at a shot and presses, and what flies through makes it.
# Until then the ball is far too slow to make one itself.
func _throws_a_live_one(table: ParkTable) -> void:
	var shot := table.shots()[3]
	var combat: Node = g.ctx.spawner
	var throws: RefCounted = combat.get(&"machine_throw")
	var from := shot.at + Vector3.LEFT * (ParkTable.REACH_M + 8.0)
	from.y = float(_ground().call(&"height", from.x, from.z)) + 1.2
	var hands: Intent.Scripted = g.player.source
	var ball: PlayerBall = g.player
	ball.reset_to(from, Vector3.RIGHT * 4.0)
	var camera: ChaseCamera = g.camera
	camera.snap(Vector3.RIGHT)
	var machine: Node3D = combat.call(&"spawn_enemy", "chaser", from + Vector3.RIGHT * 3.0)
	machine.set(&"max_hp", 1000.0)
	machine.set(&"hp", 1000.0)
	await physics_frame
	told.clear()
	throws.call(&"rammed", machine)
	for _i in 15:
		await physics_frame
	_ok = t.eq("a machine that only rides before the ball makes no shot", told, [])
	hands.press = {"fire_pressed": true}
	for _i in 60:
		await physics_frame
	_ok = t.eq("a live machine that the player throws through makes the shot", told, [[shot.id, 1]])
	if is_instance_valid(machine):
		machine.queue_free()


# A geyser that is a shot throws the ball for seconds. The chain still has its time when the ball comes down.
func _thrower(table: ParkTable) -> void:
	var geyser: ParkTable.Shot = table.shots().filter(func(s: ParkTable.Shot) -> bool: return s.id == "haul_geyser")[0]
	# A park that has just been entered charges its geysers first.
	for _i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
	var _v := await _roll_through(geyser.at, 30.0)
	_ok = t.check("the geyser makes its shot and throws the ball", table.rules.mult == 1 and bool(_world().call(&"is_thrown")))
	var flew := 0
	while bool(_world().call(&"is_thrown")) and flew < 900:
		await physics_frame
		flew += 1
	_ok = t.check("it flies for two seconds or more", flew >= 2 * Engine.physics_ticks_per_second, "%d steps" % flew)
	_ok = t.check("the chain's time stood still meanwhile", table.rules.left_s > TableRules.LINK_S - 1.0, "%.1f s left" % table.rules.left_s)
	_world().set(&"ride", RideRail.line("cable", Vector3.ZERO, Vector3.RIGHT * 10.0, 10.0, 10.0))
	_ok = t.check("a cable's pull is no throw", not bool(_world().call(&"is_thrown")))
	_world().set(&"ride", null)


# The mode runs: the first shot started it. Beating the machines brings what it showed to a far one, the ball or a machine thrown through that one drops it (last: machines may drop some of their own), and then every shot holds another. One that nobody fetches is offered again.
func _choice(table: ParkTable) -> void:
	var chosen: ParkTable.Shot = table.shots()[0]
	var shown: Array[String] = []
	for shot in table.shots():
		shown.append(shot.piece)
	var single := {}
	for id in shown:
		single[id] = true
	_ok = t.check("every shot holds a piece, no two alike", single.size() == shown.size() and not "" in shown, str(shown))
	_ok = t.eq("the first shot started the mode", table.rules.closed_by, chosen.id)
	var build: Node = g.ctx.build
	var bus: GameEvents = g.events
	var field: Object = build.get(&"scrap")
	var wanted := chosen.piece
	var given: ParkGiven = g.ctx.given
	var fetched: Array[String] = []
	var _p := bus.table_piece_paid.connect(func() -> void: fetched.append(table.rules.phase))
	for peak in TableRules.PIECES:
		var before := _panels_lying(field)
		for _i in TableRules.PEAK_WRECKS:
			bus.enemy_killed.emit("test", chosen.at, 0)
		var at_start := _panels_lying(field)
		_ok = t.check("peak %d: the piece waits" % (peak + 1), not given.taken(ParkTable.PIECE % (peak + 1)))
		var far := _holder(table)
		var gained: Array[String] = []
		if not t.check("one open shot holds it, and it is the farthest in reach", far != null and table.rules.lit(far.id) and far.piece == wanted and _farthest(table) == far):
			return
		if peak == 0:
			for _i in int(TableRules.PEAK_S + 1.0) * Engine.physics_ticks_per_second:
				await physics_frame
			_ok = t.eq("a piece nobody fetched: every shot holds again what it held", [table.rules.phase, _panels_lying(field).size(), table.shots().map(func(s: ParkTable.Shot) -> String: return s.piece)], ["", at_start.size(), shown])
			for i: int in [1, 2, 0]:
				_ok = table.rules.shoot(table.shots()[i].id)
			for _i in TableRules.PEAK_WRECKS:
				bus.enemy_killed.emit("test", chosen.at, 0)
			far = _holder(table)
		if peak == 0:
			var hear := func(id: String, _count: int, _at: Vector3, _jackpot: bool) -> void: gained.append(id)
			var _h := bus.panel_gained.connect(hear)
			var _v := await _roll_through(far.at, 30.0)
			bus.panel_gained.disconnect(hear)
		else:
			var over := far.at + Vector3.UP * 3.0
			table.thrown(over + Vector3.LEFT * 10.0, over + Vector3.RIGHT * 10.0)
		_ok = t.eq("it is fetched once", table.rules.prize, "")
		_ok = t.eq("and told, while the peak still runs", fetched.size() if fetched.all(func(at: String) -> bool: return at == TableRules.PEAK) else -1, peak + 1)
		var after := _panels_lying(field)
		_ok = t.check("peak %d drops the piece it showed, and a ball that rolls on has it" % (peak + 1), wanted in gained or (after.size() > before.size() and after.back() == wanted), "%s, then %s, for %s" % [before, after, wanted])
		_paid = table.rules.end()
		for i: int in [1, 2, 3]:
			_ok = table.rules.shoot(table.shots()[i].id)
		wanted = table.shots()[3].piece
	_ok = t.check("a park that has dropped all its pieces shows none", table.shots().all(func(s: ParkTable.Shot) -> bool: return s.piece == ""))


func _holder(table: ParkTable) -> ParkTable.Shot:
	for shot in table.shots():
		if shot.id == table.rules.prize:
			return shot
	return null


func _farthest(table: ParkTable) -> ParkTable.Shot:
	var roller: PlayerBall = g.player
	var ball := roller.shown_position()
	var best: ParkTable.Shot = null
	var most := 0.0
	for shot in table.shots():
		var away := Vector2(shot.at.x - ball.x, shot.at.z - ball.z).length()
		if away <= ParkTable.PRIZE_FAR_M and away > most:
			most = away
			best = shot
	return best


func _panels_lying(field: Object) -> Array[String]:
	var out: Array[String] = []
	var panels: Dictionary = field.get(&"_panels")
	for item: Variant in panels:
		out.append(String(panels[item].id))
	return out


func _flow() -> Node:
	return g.flow


func _world() -> Node:
	return g.world


func _ground() -> Object:
	return _world().get(&"terrain")


func _enter() -> void:
	var _in: Variant = _flow().call(&"enter_stage", STAGE, Vector3.ZERO, true)
	for _i in 5:
		await physics_frame


func _table() -> ParkTable:
	for child: Node in _world().get_children():
		if child is ParkTable and not child.is_queued_for_deletion():
			return child
	return null


# Rolls the ball across the middle of a shot and says how fast it is after it.
func _roll_through(at: Vector3, mps: float) -> Vector3:
	var from := at + Vector3.LEFT * 13.0
	from.y = _ground().call(&"height", from.x, from.z)
	from.y += 1.2
	var ball: PlayerBall = g.player
	ball.reset_to(from, Vector3.RIGHT * mps)
	for _i in 50:
		await physics_frame
	return ball.state.velocity
