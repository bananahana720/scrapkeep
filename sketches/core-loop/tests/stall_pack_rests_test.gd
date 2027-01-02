# smoke: fixed-fps=90 timeout=180s
extends SceneTree
# guards: src/combat/enemy.gd _round_block _own_place

# By the quiet stall the machines make room and come to rest. One that meets a wall on its way out keeps to the side
# that leads out. One right behind another steps aside at once. Before, one walked up and down a wall for ten seconds,
# came free late and shoved the whole pack along.
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const Combat := preload("res://src/combat/combat.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Terrain := preload("res://src/world/terrain.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 90
const FROM_M := 9.0
const WALL_M := 12.5
# So far from square that the wrong side leads back in, and still square enough to go round it.
const SLANT_DEG := -15.0
const WALKS_S := 5
const BACK_M := 0.2
const OUTER_M := 17.0
const ASIDE_M := 0.05
const RESTS_S := 2.6
const CREEPS_MPS := 0.5

var t := T.new("stall_pack_rests_test")
var game: Game
var ground: Terrain
var combat: Combat
var ball: PlayerBall
var spot := Vector3.ZERO
var held := false


func _initialize() -> void:
	if t.refused:
		return
	Engine.physics_ticks_per_second = HZ
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	var flow: Flow = game.flow
	combat = game.combat
	ball = game.player
	ball.source = Intent.Scripted.new()
	ground = game.ctx.terrain
	combat.stall_near = func(_at: Vector3, _reach: float) -> Vector3: return spot
	flow.press_start()
	flow.choose_class(1)
	await _wait(0.5)
	flow.unseal()
	await _wait(2.0)
	spot = ball.ball_position()
	held = true
	for turn in 2:
		await _past_a_wall(turn)
	await _past_another()
	game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * HZ):
		await _tick()


# The ball rests beside the stall.
func _tick() -> void:
	if held:
		ball.reset_to(spot, Vector3.ZERO)
	await physics_frame


func _machine(kind: String, x: float, z: float) -> EnemyBase:
	var one: EnemyBase = combat.spawn_enemy(kind, ground.drop_point(x, z, 1.5))
	one.max_hp = 1.0e6
	one.hp = 1.0e6
	return one


func _far(one: EnemyBase) -> float:
	return Vector2(one.global_position.x - spot.x, one.global_position.z - spot.z).length()


# The outer one stands still, as one that a wall holds does.
func _past_another() -> void:
	AttackBudget.make_peace(60.0)
	var outer := _machine("chaser", spot.x - OUTER_M, spot.z)
	outer.set_physics_process(false)
	var inner := _machine("chaser", spot.x - FROM_M, spot.z + ASIDE_M)
	await _wait(RESTS_S)
	var from := inner.global_position
	await _wait(1.0)
	var moved := ((inner.global_position - from) * Vector3(1, 0, 1)).length()
	var gap := ((inner.global_position - outer.global_position) * Vector3(1, 0, 1)).length()
	_check("it goes round another that cannot give way", gap > inner.quiet_hull() + outer.quiet_hull(), "%.1f m" % gap)
	_check("and then it stands still", moved < CREEPS_MPS, "%.2f m/s" % moved)
	inner.queue_free()
	outer.queue_free()
	await _wait(0.1)


# Every second machine turns the other way at a wall.
func _past_a_wall(turn: int) -> void:
	AttackBudget.make_peace(60.0)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 30.0, 8.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(spot.x - WALL_M, spot.y, spot.z)
	wall.rotation_degrees.y = SLANT_DEG
	var one := _machine("chaser", spot.x - FROM_M, spot.z)
	var far := 0.0
	var back := 0.0
	for tick in WALKS_S * HZ:
		await _tick()
		far = maxf(far, _far(one))
		back = maxf(back, far - _far(one))
	_check("past a wall it never walks back to the stall, %d" % turn, back < BACK_M, "%.1f m back, %.1f m out" % [back, _far(one)])
	one.queue_free()
	wall.queue_free()
	await _wait(0.1)


func _check(what: String, good: bool, note := "") -> void:
	var _passed := t.check(what, good, note)
