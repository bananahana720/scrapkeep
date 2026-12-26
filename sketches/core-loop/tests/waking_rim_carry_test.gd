extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-bend-eats -> [25 m/s: a ball that rolls into the rim comes back with its speed]
# PLANT --plant-gives-more -> [47 m/s: and never with more]
# PLANT --plant-brake-fought -> [a ball that brakes is left alone]

# A ball that nobody steers rolls into the rim of the Waking and comes back with the speed it had,
# straight and slanting, at three clock rates. What the height of the rim costs it does not count.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const Rim := preload("res://src/boss/waking_rim.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# Above 47 m/s the engine lets no ball of this size roll, so the level deck takes speed too.
const SPEEDS := [25.0, 36.0, 47.0]
const SLANTS := [0.0, 35.0]
const WAYS := 8
const KEEPS := 0.95
const MORE := 1.01


class Slack extends Rim:
	func carry(_flat: Vector3, _height: float, _velocity: Vector3, _gravity: float, _delta: float) -> Vector3:
		return Vector3.ZERO


class Greedy extends Rim:
	func carry(flat: Vector3, height: float, velocity: Vector3, gravity: float, delta: float) -> Vector3:
		return super(flat, height, velocity, gravity, delta) + (velocity * 0.5 if flat.length() > BANK_IN else Vector3.ZERO)


var t := T.new("waking_rim_carry_test")
var game
var boss
var ball


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	ball.source = Intent.Scripted.new()
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	if T.plant_active("--plant-bend-eats"):
		boss.rim = Slack.new()
	if T.plant_active("--plant-gives-more"):
		boss.rim = Greedy.new()
	var usual := Engine.physics_ticks_per_second
	for speed: float in SPEEDS:
		var kept := []
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for slant: float in SLANTS:
				for k in WAYS:
					# Each starts another part of a tick's way further in, so that it meets the bend at another place.
					kept.append(await _rolled(TAU * (k + 0.3) / WAYS, 26.0 - speed / hz * k / WAYS, slant, speed))
		var least: float = kept.min()
		var most: float = kept.max()
		print("%d m/s: %.3f to %.3f of the speed it had" % [speed, least, most])
		t.check("%d m/s: a ball that rolls into the rim comes back with its speed" % speed, least >= KEEPS, "%.3f" % least)
		t.check("%d m/s: and never with more" % speed, most <= MORE, "%.3f" % most)
	Engine.physics_ticks_per_second = usual
	await _braking()
	game.free()
	quit(t.verdict())


func _braking() -> void:
	var out := Vector3.BACK * 33.0
	boss.rim.carry(out, 1.0, Vector3.BACK * 40.0, 26.0, 0.01)
	ball.state.velocity = Vector3.BACK * 20.0
	ball.body().external_accel = Vector3.ZERO
	ball.intent.brake_held = not T.plant_active("--plant-brake-fought")
	boss.lead_back(out, 1.0)
	t.check("a ball that brakes is left alone", ball.body().external_accel == Vector3.ZERO, str(ball.body().external_accel))
	ball.intent.brake_held = false


# The share of its speed a ball has when it comes back in over the foot of the rim. Its height there counts as speed.
func _rolled(way: float, far_out: float, slant: float, speed: float) -> float:
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	var out := Vector3(sin(way), 0.0, cos(way))
	var deck: Vector3 = boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + ball.Tuning.RADIUS)
	ball.reset_to(deck + Vector3.UP * 0.02 + out * far_out, out.rotated(Vector3.UP, deg_to_rad(slant)) * speed)
	var had := 0.0
	var went := false
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var at: Vector3 = ball.body().global_position - deck
		var far := Vector2(at.x, at.z).length()
		var now: float = ball.body().linear_velocity.length()
		if far > Waking.BANK_IN + 0.5:
			went = true
		elif not went:
			had = now
		elif far < Waking.BANK_IN - 0.5:
			return sqrt(now * now + 2.0 * ball.tuning.f("gravity") * maxf(0.0, at.y)) / had
	return 0.0
