extends SceneTree

const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const T := preload("res://tests/support/t.gd")

# Sable's fourth turn, both sides, each with both first turns, on a flat floor in the real game.
# - "the whole yard": a hook into the park leaves a pole there, up to six, one near an old pole does not,
#   a machine does not, and none can be thrown any more;
# - "be the storm": at top speed the ball goes through a machine and keeps its speed, a discharge reaches
#   the ones beside it and the hook is refused; slowing down ends it.
# - the door of the last fight opens the card itself, and the choice made on it is the one played.
# PLANT --plant-no-turn -> [a hook leaves a pole, turn_s_pass at 60 Hz], [a hook leaves a pole, turn_s_standing at 60 Hz]: both sides are played without the turn
# PLANT --plant-shut-door -> [the card is on the screen]: the door never asks for the turn

const SABLE := "pylon_engineer"
const STANDING := "turn_s_standing"
const PASS := "turn_s_pass"
const FENCE := "turn_s_fence"
const HOME := "turn_s_home"
const YARD := "turn_s_yard"
const STORM := "turn_s_storm"
const START := Vector3(0.0, 401.5, 0.0)
const LAST_WORLD := 4


# The same stages, all in the world of the last door.
class LastWorld:
	extends "res://src/core/stage_defs.gd"

	static func world_of(_stage: int) -> int:
		return LAST_WORLD


var _t := T.new("craft_turn_sable_four_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(SABLE)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(SABLE)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Sable is owed three turns in world 4", CraftTurns.due(SABLE, 4), 3)
	_t.eq("and the fourth at the last door", CraftTurns.due(SABLE, 4, CraftTurns.ROWS, true), 4)
	await _door()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for first in [STANDING, PASS]:
			await _yard(hz, first)
			await _storm(hz, first)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(first: String, turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [first, FENCE, HOME, turn])
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _hook(at: Vector3, body: Node3D = null) -> void:
	_player.grapple_to(at, Vector3.ZERO if body != null else Vector3.BACK, body)
	await _wait(0.1)
	_player.release_grapple()
	await _wait(0.05)


# From the door to the card on the screen to the turn in the hand, for both sides.
func _door() -> void:
	var shop = _game.get_node("Workshop")
	var stages = _game.ctx.stages
	_game.ctx.stages = LastWorld
	var stage: int = _game.run.stage
	for side in 2:
		# A park gives one turn, so the other side is taken in the next one.
		_game.run.stage = stage + side
		_player.tree.restore_turns([STANDING, FENCE, HOME])
		_player.reset_to(START)
		shop.armed = true
		for i in 2 * Engine.physics_ticks_per_second:
			if _player.state.grounded and _game.flow.slow():
				break
			await physics_frame
		_t.check("no last turn before its door", not _player.tree.turn_pending() and not shop.pick.is_open())
		if not T.plant_active("--plant-shut-door"):
			_t.check("the door has one to give", _game.world.offer_last_turn())
		_game.flow.choice_wait.step(ChoiceWait.STEERED_S, true, 1.0, true)
		for i in 15 * Engine.physics_ticks_per_second:
			if shop.pick.is_open():
				break
			await physics_frame
		_t.check("the card is on the screen", shop.pick.is_open() and shop.pick.visible and shop.pick.depth == -4, "depth %d" % shop.pick.depth)
		_t.check("and holds the game", shop.held())
		shop.choose(side)
		await physics_frame
		_t.eq("the choice is the turn", _player.tree.turns.back(), [YARD, STORM][side])
		_t.check("its rule is on", _player.tree.knob(["yard_poles", "be_storm"][side]))
		_t.check("the card is gone and the game runs", not shop.pick.is_open() and not shop.held())
		_t.check("the door has no second one", not _game.world.offer_last_turn())
		shop.close_all()
		shop.armed = false
	_game.run.stage = stage
	_game.ctx.stages = stages


func _yard(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, YARD)
	_combat.poles.fold()
	await _roll(20.0)
	await _hook(START + Vector3(0.0, 20.0, -30.0))
	_t.eq("a hook leaves a pole, %s" % named, _combat.sable.places().size(), 1)
	await _hook(START + Vector3(3.0, 20.0, -30.0))
	_t.eq("one beside it does not, %s" % named, _combat.sable.places().size(), 1)
	var target := _machine(START + Vector3(0.0, -0.5, -45.0))
	await _hook(target.global_position, target)
	_t.eq("nor does a machine, %s" % named, _combat.sable.places().size(), 1)
	for i in 7:
		await _hook(START + Vector3(20.0 * (i + 1), 20.0, -30.0))
	_t.eq("six can stand, %s" % named, _combat.sable.places().size(), 6)
	_t.eq("and none is left to throw, %s" % named, _combat.poles.left(), 0)
	_player.release_grapple()


func _storm(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, STORM)
	_combat.poles.fold()
	await _roll(20.0)
	_t.check("not at 20 m/s, %s" % named, not _player.storming())
	await _roll(40.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _wait(0.1)
	_t.check("but at 40, %s" % named, _player.storming())
	var ahead := _machine(_player.ball_position() + Vector3(0.0, 0.5, -16.0))
	var beside := _machine(_player.ball_position() + Vector3(7.0, 0.5, -16.0))
	var speed: float = _player.planar_velocity().length()
	var player: PlayerBall = _player
	var stood := ahead.global_position.z
	await _wait(0.8)
	var ball := player.ball_position()
	_t.check("it goes through a machine, %s" % named, ball.z < stood - 4.0 and player.planar_velocity().length() > speed - 8.0,
		"%.1f from %.1f, %.1f m past the place" % [player.planar_velocity().length(), speed, stood - ball.z])
	_t.check("which is hurt, and the one beside it, %s" % named, ahead.hp < ahead.max_hp and beside.hp < beside.max_hp)
	# As any machine that was rammed it rides before the ball for a moment, to be thrown. Nobody throws it here.
	for i in 3 * Engine.physics_ticks_per_second:
		ball = player.ball_position()
		if ball.z < ahead.global_position.z - 4.0:
			break
		await physics_frame
	var _left := _t.check("and leaves it behind, %s" % named, ball.z < ahead.global_position.z - 4.0 and player.planar_velocity().length() > speed - 8.0,
		"%.1f from %.1f, %.1f m past it" % [player.planar_velocity().length(), speed, ahead.global_position.z - ball.z])
	_source.hold = {}
	await _roll(40.0)
	await _wait(0.1)
	_player.set_velocity_now(Vector3.FORWARD * 29.0)
	await _wait(0.1)
	_t.check("it holds a little below, %s" % named, _player.storming())
	await _roll(15.0)
	await _wait(0.1)
	_t.check("slow, it is over, %s" % named, not _player.storming())
