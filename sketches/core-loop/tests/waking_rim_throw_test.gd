extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-weak-way-back -> [a ball that is led back keeps its speed, 34 m/s]
# PLANT --plant-rope-pushed -> [a ball on its rope is left alone]

# A ball thrown out over the rim of the Waking is led back in by a push, the same on its way out and back.
# It is thrown from the air over the highest floor, straight and slanting, at three clock rates.
# Its speed over the ground where it comes in again is held against the speed it went out with, at the same distance.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [20.0, 34.0, 45.0]
const SLANTS := [0.0, 20.0, 40.0]
const KEEPS := 0.05

var t := T.new("waking_rim_throw_test")
var game
var boss
var ball


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	var shares := {}
	var farthest := 0.0
	for hz: int in [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for slant: float in SLANTS:
				var way := await _throw(speed, slant)
				print("throw %3d Hz %2d m/s %2d deg: out with %.1f m/s, in with %.1f m/s, farthest %.1f m" % [hz, speed, slant, way.x, way.y, way.z])
				shares.get_or_add(speed, []).append(way.y / way.x if way.x > 0.0 else 0.0)
				farthest = maxf(farthest, way.z)
	Engine.physics_ticks_per_second = 90
	for speed: float in SPEEDS:
		t.check("a ball that is led back keeps its speed, %d m/s" % speed, shares[speed].all(func(s): return absf(s - 1.0) <= KEEPS),
			" ".join(shares[speed].map(func(s): return "%.3f" % s)))
	t.check("no thrown ball gets beyond the rim", farthest < Waking.PAD_RADIUS + 1.0, "%.1f m" % farthest)
	ball.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + 16.0) + Vector3.BACK * 32.0, Vector3.BACK * 20.0)
	for i in 3:
		await physics_frame
	ball.kit.hooked = not T.plant_active("--plant-rope-pushed")
	boss.lead_back(Vector3.BACK * 33.0, 16.0)
	t.check("a ball on its rope is left alone", ball.body().external_accel == Vector3.ZERO, str(ball.body().external_accel))
	ball.kit.hooked = false
	game.free()
	quit(t.verdict())


# The speed over the ground on the way out and in where the push begins, and how far out it came.
func _throw(speed: float, slant: float) -> Vector3:
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(slant)) * speed
	var deck: float = boss.floors.floor_height(boss.phase)
	ball.reset_to(boss.arena_center() + Vector3.UP * (deck + 16.0) + Vector3.BACK * 24.0, way + Vector3.UP * 14.0)
	var out := Vector3.ZERO
	var was := 24.0
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		var far: float = ((ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)).length()
		out.z = maxf(out.z, far)
		if was < boss.rim.FROM and far >= boss.rim.FROM and out.x == 0.0:
			out.x = ball.planar_velocity().length()
		elif out.x > 0.0 and far < boss.rim.FROM:
			out.y = ball.planar_velocity().length()
			break
		if T.plant_active("--plant-weak-way-back") and far < was:
			boss.rim.let_go()
			ball.add_external_accel(Vector3.BACK * 40.0)
		was = far
	return out
