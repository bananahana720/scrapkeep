# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/chaser.gd knockdown

# A chaser thrown down in its wind-up has called its attack off: the lane it had marked goes, and so does its
# place among the attackers. Before this guard the lane stayed lit on the ground and the place stayed taken.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]

var _t := T.new("chaser_knockdown_clear_test")
var _game
var _ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	var beacon: Vector3 = _game.flow.beacon.global_position
	_ball = _game.ctx.terrain.drop_point(beacon.x, beacon.z - 125.0, 1.05)
	await _frames(6)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var unit = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(_ball.x + 5.0, _ball.z, 1.8))
	unit.hp = 100000.0
	var ticks := 0
	while unit.state_name() != "windup" and ticks < 7 * Engine.physics_ticks_per_second:
		await _frames(1)
		ticks += 1
	_t.eq(rate + "the chaser winds up", unit.state_name(), "windup")
	_t.check(rate + "with its lane on the ground", unit.telegraph() != null, "")
	unit.knockdown(1.5)
	_t.check(rate + "thrown down, its lane is gone", unit.telegraph() == null, "")
	_t.check(rate + "and it is no longer counted as attacking", not unit.is_in_group(AttackBudget.ATTACKING), "")
	_t.check(rate + "nor is a blow still booked for it", LandingBook.entry_of(unit).is_empty(), "")
	ticks = 0
	while unit.state_name() != "windup" and ticks < 10 * Engine.physics_ticks_per_second:
		await _frames(1)
		ticks += 1
	_t.eq(rate + "and it attacks again once it is up", unit.state_name(), "windup")
