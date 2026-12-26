# smoke: timeout=90s fixed-fps=90
extends SceneTree

# Two things a crowd owes a ball that stands, at 60, 90 and 120 ticks a second:
#   booking   a thrower that has clocked out neither waits for a place nor holds one, and strikes once it is back
#   climb     a machine that stands 1 m deep in the ground climbs out no faster than its own speed allows, so it never
#             throws the ball it touches; and it does get out
# --plant=free lets the sweep lift it out at once: the climb must then be red.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const LEAD := 0.6
const PATIENCE_S := 20.0
const DEEP_M := 1.0
const WALK := Vector3(4.0, 0.0, 0.0)


# As much of a machine as the queue asks for.
class Machine extends Node3D:
	var kind := "lobber"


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
