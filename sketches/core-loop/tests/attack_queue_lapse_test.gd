# smoke: fixed-fps=90
extends SceneTree

# One that waits for its turn to attack and then stops asking may not hold up the rest. A foreman asks for
# overtime while its crew is hurt. When the last of that crew falls first, it never asks again, and before this
# guard every other machine in the fight stood round the ball without a single attack until the foreman was dead.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const TURN_S := 6.0

const RATES := [60, 90, 120]

var _t := T.new("attack_queue_lapse_test")
var _game
var _ball := Vector3.ZERO
# Before a ball that stands, blows are booked and nobody queues. This one keeps its speed on the spot.
var _speed := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, _speed)
		await physics_frame


func _at(dx: float, dz: float) -> Vector3:
	return _game.ctx.terrain.drop_point(_ball.x + dx, _ball.z + dz, 1.8)


func _boot() -> void:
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
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


# Ticks until `unit` winds up, or -1.
func _first_attack(unit: Node3D) -> int:
	for tick in int(TURN_S * Engine.physics_ticks_per_second):
		await _frames(1)
		if not is_instance_valid(unit) or unit.is_dead():
			return -1
		if unit.is_in_group(AttackBudget.ATTACKING):
			return tick
	return -1


func _run() -> void:
	await _boot()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_speed = Vector3.ZERO
	var alone = _game.combat.spawn_enemy("chaser", _at(5.0, 0.0))
	var control: int = await _first_attack(alone)
	_t.check(rate + "a lone chaser beside the ball attacks", control >= 0, "%d ticks" % control)
	alone.free()

	_speed = Vector3(0.0, 0.0, -22.0)
	var foreman = _game.combat.spawn_enemy("foreman", _at(0.0, 16.0))
	var hand = _game.combat.spawn_enemy("chaser", _at(3.0, 20.0))
	foreman.set_meta(AttackBudget.PACK_META, 901)
	hand.set_meta(AttackBudget.PACK_META, 901)
	await _frames(3)
	hand.hp = hand.max_hp * 0.2
	# Another machine has only just begun its attack, so the foreman has to wait for its turn.
	for i in 90:
		root.set_meta(AttackBudget.LAST_META, Engine.get_physics_frames())
		await _frames(1)
		if foreman.is_in_group(AttackBudget.WAITING):
			break
	_t.check(rate + "the foreman of a hurt crew waits for its turn", foreman.is_in_group(AttackBudget.WAITING), "")
	hand.take_damage(9999.0)
	_t.check(rate + "its last hand is down", not is_instance_valid(hand) or hand.is_dead(), "")
	await _frames(2)
	var other = _game.combat.spawn_enemy("chaser", _at(5.0, 0.0))
	var turn: int = await _first_attack(other)
	_t.check(rate + "a chaser of another crew still gets its turn", turn >= 0, "%d ticks, foreman waiting %s" % [turn, foreman.is_in_group(AttackBudget.WAITING)])
