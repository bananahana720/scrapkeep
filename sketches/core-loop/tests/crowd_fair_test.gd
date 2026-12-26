# smoke: timeout=90s fixed-fps=90
extends SceneTree

# Three things a crowd owes a ball that stands, at 60, 90 and 120 ticks a second:
#   booking   a thrower that has clocked out neither waits for a place nor holds one, and strikes once it is back
#   elite     one whose own strike goes round itself books no blow it is too far off to land, and strikes once it is near;
#             one that leaves its reach gives its booking back
#   climb     a machine that stands 1 m deep in the ground climbs out no faster than its own speed allows, so it never
#             throws the ball it touches; and it does get out
# --plant=free lets the sweep lift it out at once: the climb must then be red.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const LEAD := 0.6
const PATIENCE_S := 20.0
const DEEP_M := 1.0
const WALK := Vector3(4.0, 0.0, 0.0)


# As much of a machine as the queue asks for.
class Machine extends Node3D:
	var kind := "lobber"


class Ball extends Node3D:
	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Level:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP


class Elite extends EnemyBase:
	func start(ball: Node3D, stand: Node3D) -> void:
		set_physics_process(false)
		target = ball
		world_root = stand
		terrain = Level.new()
		strikes_with("cave_tremor")

	func strikes_with(affix_id: String) -> void:
		_elite_attack = EliteAffixes.row(affix_id)
		_elite_rest = 0.0
		_clear_elite_warning()

	func turn() -> void:
		_step_elite_attack(1.0 / Engine.physics_ticks_per_second)


class Freed extends EnemyBase:
	func _slide_body() -> void:
		move_and_slide()


var _t := T.new("crowd_fair_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await physics_frame
	var before := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _clocked_out("%d Hz" % rate)
		await _elite_out_of_reach("%d Hz" % rate)
		await _climbs_out("%d Hz" % rate)
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _clocked_out(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var unit := Machine.new()
	root.add_child(unit)
	AttackBudget.clock_out(unit, 1.0)
	var held := 0
	for i in Engine.physics_ticks_per_second / 2:
		AttackBudget.ask_if_slow(unit, LEAD)
		held += int(LandingBook.pending() > 0 or unit.is_in_group(AttackBudget.WAITING))
		await _stand(0.0)
	_t.eq(label + ", clocked out: ticks it waits for a place or holds one", held, 0)
	var began := false
	for i in ceili(PATIENCE_S * Engine.physics_ticks_per_second):
		began = AttackBudget.ask_if_slow(unit, LEAD)
		if began:
			break
		await _stand(0.0)
	_t.check(label + ", back at work: it strikes", began)
	AttackBudget.reset_tree(self)
	unit.free()


func _elite_out_of_reach(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var ball := Ball.new()
	root.add_child(ball)
	var stand := Node3D.new()
	root.add_child(stand)
	var unit := Elite.new()
	stand.add_child(unit)
	unit.start(ball, stand)
	var held := 0
	unit.global_position = Vector3(12.0, 0.0, 0.0)
	for i in Engine.physics_ticks_per_second * 2:
		unit.turn()
		held += int(LandingBook.pending() > 0 or unit.elite_warning())
		await _stand(0.0)
	_t.eq(label + ", an elite 12 m off that strikes 4.8 m round itself: ticks it books a blow or warns", held, 0)
	unit.global_position = Vector3(3.0, 0.0, 0.0)
	var warned := false
	for i in ceili(3.0 * Engine.physics_ticks_per_second):
		unit.turn()
		warned = warned or unit.elite_warning()
		await _stand(0.0)
	_t.check(label + ", 3 m off: it strikes", warned)
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	unit.strikes_with("burrow_ambush")
	unit.global_position = Vector3(EnemyBase.ELITE_STRIKE_M - 1.0, 0.0, 0.0)
	unit.turn()
	var booked := [LandingBook.pending()]
	for off: float in [EnemyBase.ELITE_STRIKE_M + 1.0, EnemyBase.ELITE_KEEP_M + 1.0]:
		unit.global_position.x = off
		unit.turn()
		booked.append(LandingBook.pending())
	_t.eq(label + ", one that strikes at the ball: booked while near enough, kept a step further off, then gone away", booked, [1, 1, 0])
	AttackBudget.reset_tree(self)
	stand.free()
	ball.free()


func _climbs_out(label: String) -> void:
	var ground := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(40.0, 4.0, 40.0)
	slab.position.y = -2.0
	ground.add_child(slab)
	root.add_child(ground)
	var unit: EnemyBase = Freed.new() if "--plant=free" in OS.get_cmdline_user_args() else EnemyBase.new()
	var body := CollisionShape3D.new()
	body.shape = CapsuleShape3D.new()
	body.shape.radius = 0.8
	body.shape.height = 2.2
	unit.add_child(body)
	root.add_child(unit)
	unit.set_process(false)
	unit.set_physics_process(false)
	unit.collision_layer = 0
	unit.collision_mask = 1
	unit.global_position = Vector3(-10.0, 1.1 - DEEP_M, 0.0)
	await physics_frame
	var fastest := 0.0
	for i in Engine.physics_ticks_per_second:
		var was := unit.global_position
		unit.velocity = WALK
		unit._slide_body()
		fastest = maxf(fastest, unit.global_position.distance_to(was) * Engine.physics_ticks_per_second)
		await physics_frame
	_t.check(label + ": a buried machine climbs out slower than anything solid may touch the ball", fastest < SolidWatch.LIMIT_MPS * 0.5, "%.0f m/s" % fastest)
	_t.check(label + ": it does get out", unit.global_position.y > 1.0, "%.2f m high" % unit.global_position.y)
	_t.check(label + ": and walks on", unit.global_position.x > -8.0, "%.1f m on" % (unit.global_position.x + 10.0))
	unit.free()
	ground.free()


func _stand(seconds: float) -> void:
	for i in maxi(1, ceili(seconds * Engine.physics_ticks_per_second)):
		await physics_frame
		LandingBook.watch(Vector3.ZERO, 0.0, false, 1)
