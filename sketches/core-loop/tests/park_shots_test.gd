# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends SceneTree

# A park that plays as a pinball table (docs/DESIGN.md, "The park as a table"). The rules alone: a chain grows by
# different shots only, pays only for machines beaten in it, starts a mode at three shots and a peak at six machines.
# The rows: every shot named for a park stands in it, with three of them near enough for one chain. In the game: a
# fast ball through a shot makes it, a slow one does not, a thrown machine does, three call the horde, the ball keeps its speed, and with the dial at 0 there is no table.
# Evidence limit: whether the lights can be read and whether it is fun is for a drawn run and a player.

const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const TableRows := preload("res://src/world/table_rows.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const STAGE := 1
# What a ball rolls at when it presses on, for the way between two shots. Estimate, kept low.
const CRUISE_MPS := 18.0
const TURN_M := 20.0

var t := T.new("park_shots_test")
var g
var told: Array = []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rules()
	for map_id: String in TableRows.tables():
		_rows(map_id)
	await _in_park()
	quit(t.verdict())


func _rules() -> void:
	var r := TableRules.new(["a", "b", "c", "d", "e"])
	r.wreck(10.0)
	t.check("a machine beaten outside a chain pays nothing", r.pot == 0.0)
	t.check("a shot starts a chain, the same one again adds nothing", r.shoot("a") and not r.shoot("a") and r.mult == 1)
	t.check("an unknown place is no shot", not r.shoot("x"))
	r.wreck(10.0)
	t.check("at x1 a machine pays no more than ever", r.pot == 0.0)
	t.check("two shots are no mode yet", r.shoot("b") and r.phase == TableRules.NONE)
	t.check("three are", r.shoot("c") and r.phase == TableRules.MODE)
	t.check("the chain holds while the mode runs", r.tick(TableRules.LINK_S + 1.0) == 0.0 and r.mult == 3)
	r.wreck(10.0)
	t.check("a machine beaten counts for the pay", r.pot > 0.0)
	for i in TableRules.PEAK_WRECKS - 2:
		r.wreck(10.0)
	t.check("one machine short of the peak", r.phase == TableRules.MODE)
	r.wreck(10.0)
	t.check("the sixth machine starts it", r.phase == TableRules.PEAK)
	r.shoot("d")
	r.shoot("e")
	t.check("with all shots made the others light again and the chain goes on", r.mult == 5 and r.lit("a") and not r.lit("e") and r.all_made())
	r.shoot("a")
	t.check("the chain stops at x5", r.mult == TableRules.MOST)
	var owed := r.pot
	t.check("a chain that ends pays once, and every light is on", is_equal_approx(r.tick(TableRules.PEAK_S), owed) and r.pot == 0.0 and r.mult == 0 and r.lit("a"))
	r.shoot("b")
	r.tick(5.0)
	r.wreck(10.0)
	t.check("a machine beaten gives a second back", is_equal_approx(r.left_s, TableRules.LINK_S - 4.0))
	r.wreck(1.0, 0.5)
	t.check("a light machine gives its share", is_equal_approx(r.left_s, TableRules.LINK_S - 3.5))
	r.shoot("c")
	r.wreck(10.0)
	t.check("two shots without a mode run out by themselves", r.phase == TableRules.NONE and r.tick(TableRules.LINK_S) > 0.0 and r.mult == 0)
	var alone := TableRules.new(["a", "b", "c", "d", "e"])
	for id: String in alone.ids:
		alone.shoot(id)
	t.check("shots without a fight pay nothing", alone.tick(TableRules.MODE_S) == 0.0 and alone.mult == 0)


func _rows(map_id: String) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	var shots := TableRows.shots_of(park)
	t.eq("%s: every shot it names stands in the park" % map_id, shots.size(), TableRows.of(map_id).size())
	t.check("%s: five to eight shots" % map_id, shots.size() >= 5 and shots.size() <= 8, str(shots.size()))
	var kinds := {}
	var nearest := INF
	var most_together := 0
	for a in shots:
		kinds[a.kind] = true
		var near := 0
		for b in shots:
			if a.id != b.id:
				nearest = minf(nearest, a.at.distance_to(b.at))
				near += int(a.at.distance_to(b.at) <= CRUISE_MPS * TableRules.LINK_S)
		most_together = maxi(most_together, near + 1)
	var warden := Vector2(park.landmark.beacon[0], park.landmark.beacon[1])
	for shot in shots:
		t.check("%s %s: a ball that made it has a second to turn before the Warden's ring" % [map_id, shot.id],
			shot.at.distance_to(warden) - ParkTable.REACH_M - float(park.landmark.reach_m) >= TURN_M, "%.0f m" % shot.at.distance_to(warden))
	for row: Dictionary in park.contraption_rows:
		if row.has("target") and shots.any(func(s): return s.id == row.id):
			t.check("%s %s: it throws the ball clear of the Warden's ring" % [map_id, row.id],
				Vector2(row.target[0], row.target[2]).distance_to(warden) > float(park.landmark.reach_m))
	t.check("%s: two kinds or more" % map_id, kinds.size() >= 2)
	t.check("%s: no two shots share ground" % map_id, nearest > ParkTable.REACH_M * 2.0, "%.0f m" % nearest)
	t.check("%s: three within one chain of each other" % map_id, most_together >= TableRules.MODE_SHOTS, str(most_together))


func _in_park() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	ChallengeDials.set_overrides({ParkTable.DIAL: 0.0})
	await _enter()
	t.check("with the dial at 0 there is no table", _table() == null)
	ChallengeDials.set_overrides({ParkTable.DIAL: 1.0})
	await _enter()
	var table := _table()
	if not t.check("with the dial at 1 the park has one", table != null):
		return
	for shot in table.shots():
		var drop: Vector3 = g.ctx.terrain.drop_point(shot.at.x, shot.at.z, 1.0)
		t.check("%s: a ball can stand in the middle" % shot.id, ParkTable.within(shot.at, drop), "%s against %s" % [shot.at, drop])
	g.events.table_shot.connect(func(id: String, _at: Vector3, mult: int): told.append([id, mult]))
	var shot: Dictionary = table.shots()[3]
	await _roll_through(shot.at, 13.0)
	t.eq("a slow ball makes no shot", told, [])
	await _enter()
	table = _table()
	var kept := await _roll_through(shot.at, 30.0)
	t.eq("a fast one does, once", told, [[shot.id, 1]])
	var other: Dictionary = table.shots()[4]
	var high: Vector3 = other.at + Vector3.UP * 3.0
	table.thrown(high + Vector3.LEFT * 20.0, high + Vector3.LEFT * 10.0)
	table.thrown(high + Vector3.LEFT * 10.0, high + Vector3.RIGHT * 10.0)
	t.eq("a thrown machine that flies through makes the next one", told, [[shot.id, 1], [other.id, 2]])
	g.ctx.calm = false
	for i in 3:
		await physics_frame
	var called: Array = []
	g.world.horde.horde_called.connect(func(_at: Vector3, asked: bool): called.append(asked))
	table.rules.left_s = TableRules.LINK_S
	var third: Vector3 = table.shots()[0].at + Vector3.UP * 3.0
	table.thrown(third + Vector3.LEFT * 10.0, third + Vector3.RIGHT * 10.0)
	for i in 10:
		await physics_frame
	t.eq("the third shot of a chain starts the mode and calls the horde", [table.rules.phase, called], [TableRules.MODE, [true]])
	g.ctx.calm = true
	ChallengeDials.set_overrides({ParkTable.DIAL: 0.0})
	await _enter()
	told.clear()
	var bare := await _roll_through(shot.at, 30.0)
	t.check("the ball rolls on as it does without a table", kept.is_equal_approx(bare), "%s against %s" % [kept, bare])
	g.free()


func _enter() -> void:
	g.flow.enter_stage(STAGE, Vector3.ZERO, true)
	for i in 5:
		await physics_frame


func _table() -> ParkTable:
	for child in g.world.get_children():
		if child is ParkTable and not child.is_queued_for_deletion():
			return child
	return null


# Rolls the ball across the middle of a shot and says how fast it is after it.
func _roll_through(at: Vector3, mps: float) -> Vector3:
	var from := at + Vector3.LEFT * 13.0
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.2
	g.player.reset_to(from, Vector3.RIGHT * mps)
	for i in 50:
		await physics_frame
	return g.player.state.velocity
