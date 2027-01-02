# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
# guards: src/world/park_table.gd _judge
# guards: src/world/park_table.gd _hear_moves
# PLANT --plant-left-behind -> [a throw asks no table that is gone]
extends SceneTree

# The ball's own moves in the chain of a park's table (docs/DESIGN.md, "The park as a table"). The rules alone: each kind
# once, no pay and no mode from moves, a hit takes them, a throw spends them. In the park: a long flight counts after
# its landing, a plain jump does not, a flight into a wall takes the moves, and the ball rolls as it does without them.
# Evidence limit: whether a player can read or enjoy it is for a player.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const MPS := 24.0


# Leaves a lambda behind when it goes.
class Lambda extends Node:
	var moves: Array[String] = []

	func asks() -> Callable:
		return func() -> int: return moves.size()


var t := T.new("table_moves_test")
var g: Game
var told: Array = []
var _ok := true


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	seed(5)
	_rules()
	await _in_park()
	quit(t.verdict())


func _rules() -> void:
	var r := TableRules.new(["a", "b", "c", "d"])
	_ok = t.check("a move counts once", r.move("air") and not r.move("air") and r.steps() == 1)
	_ok = t.check("another kind adds to it", r.move("miss") and r.move("hook") and r.steps() == 3)
	r.wreck(10.0)
	_ok = t.check("moves alone pay nothing and start no mode", r.pot == 0.0 and r.phase == TableRules.NONE)
	_ok = t.check("a shot then pays for every step", r.shoot("a") and r.phase == TableRules.NONE)
	r.wreck(10.0)
	_ok = t.check("three moves and a shot pay as the fourth step", is_equal_approx(r.pot, 10.0 * TableRules.STEP_PAY * 3.0 + TableRules.SHOT_PAY), str(r.pot))
	_ok = t.check("a hit takes the moves and leaves the shot", r.spoil() and r.steps() == 1 and not r.spoil())
	_ok = r.move("air") and r.move("wall")
	_ok = t.check("a throw takes them along", r.spend() == 2 and r.steps() == 1 and r.move("air"))
	var _pay := r.end()
	_ok = r.move("air")
	_pay = r.tick(TableRules.LINK_S - 0.1)
	_ok = t.check("a move holds for its time", r.steps() == 1)
	_pay = r.tick(0.2)
	_ok = t.check("and is gone after it", r.steps() == 0)


func _in_park() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	var _a: Variant = g.flow.call(&"press_start")
	_a = g.flow.call(&"choose_class", 0)
	_a = g.events.table_move.connect(func(kind: String, steps: int) -> void: told.append([kind, steps]))
	var with_moves := await _flights()
	told.clear()
	await _put_back()
	var throws: MachineThrow = g.combat.machine_throw
	var asked := throws.sends_next()
	ChallengeDials.set_overrides({"park.moves": 0.0})
	told.clear()
	var without := await _fly(18.0)
	if T.plant_active("--plant-left-behind"):
		var gone := Lambda.new()
		throws.fly_on = gone.asks()
		gone.free()
	# A lambda of a node that is gone reads freed memory, so whether it still counts as valid is luck. A method of the node never does.
	var plain := throws.fly_on.is_standard() and throws.take_fly_on.is_standard()
	_ok = t.check("a throw asks no table that is gone", asked == 1 and plain and not throws.fly_on.is_valid() and throws.sends_next() == 0,
		"%d before, %s" % [asked, "a method" if plain else "a lambda"])
	_ok = t.eq("with the dial at 0 nothing counts", told, [])
	_ok = t.check("the ball rolls as it does without them", with_moves.is_equal_approx(without), "%s against %s" % [with_moves, without])
	g.free()


func _flights() -> Vector3:
	var out := await _fly(18.0)
	_ok = t.eq("a long flight that lands at speed counts", told, [["air", 1]])
	g.events.near_miss.emit("test", Vector3.ZERO)
	_ok = t.eq("a near miss at speed adds to it", told.back(), ["miss", 2])
	_ok = t.check("the chain can be read from 0 to 1", is_equal_approx(_table().line_share(), 0.4))
	g.events.player_hit.emit(1.0, "test")
	_ok = t.eq("a hit takes the moves", told.back(), ["", 0])
	told.clear()
	var _jump := await _fly(13.0)
	_ok = t.eq("a plain jump is no long flight", told, [])
	g.player.reset_to(g.player.ball_position())
	await physics_frame
	g.events.near_miss.emit("test", Vector3.ZERO)
	_ok = t.eq("nothing counts for a ball that stands", told, [])
	return out


# A ball that is put elsewhere in the middle of a long flight has not landed poorly.
func _put_back() -> void:
	var _up := await _fly(24.0, 20)
	g.events.near_miss.emit("test", Vector3.ZERO)
	# Long enough in the air for a long flight, and not down yet.
	for _i in 95:
		await physics_frame
	_ok = t.check("it is still in the air", not g.player.state.grounded)
	var ground: Object = g.world.get(&"terrain")
	var place: Vector3 = ground.call(&"drop_point", 120.0, 444.0, 1.2)
	g.player.reset_to(place)
	for _i in 60:
		await physics_frame
	_ok = t.eq("a ball that is put back keeps its moves", told, [["miss", 1]])


# One flight over the flat yard of a park entered afresh, and the ball's speed after it.
func _fly(up: float, steps := 150) -> Vector3:
	var _in: Variant = g.flow.call(&"enter_stage", 1, Vector3.ZERO, true)
	for _i in 5:
		await physics_frame
	var ground: Object = g.world.get(&"terrain")
	var from: Vector3 = ground.call(&"drop_point", 120.0, 444.0, 1.2)
	g.player.reset_to(from, Vector3(0.0, up, MPS))
	for _i in steps:
		await physics_frame
	return g.player.state.velocity


func _table() -> ParkTable:
	for child: Node in g.world.get_children():
		if child is ParkTable and not child.is_queued_for_deletion():
			return child
	return null
