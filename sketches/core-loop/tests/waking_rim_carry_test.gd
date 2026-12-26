extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-bend-eats -> [25 m/s: a ball that rolls into the rim comes back with its speed]
# PLANT --plant-gives-more -> [47 m/s: and never with more]
# PLANT --plant-no-end -> [90 Hz: who rides round in it and boosts is given nothing after the first pass]
# PLANT --plant-no-end -> [90 Hz: who rides round in it with no key held gets no faster]
# PLANT --plant-no-end -> [90 Hz: who steers back is slowed as on any ground]
# PLANT --plant-no-end -> [90 Hz: what a blow takes stays lost]
# PLANT --plant-boost-unheard -> [a boost ends what the rim gives back]
# PLANT --plant-brake-fought -> [a ball that brakes is left alone]

# A ball that nobody steers rolls into the rim of the Waking and comes back with the speed it had,
# straight and slanting, at three clock rates. What the height of the rim costs it does not count.
# It gives back once, on one pass. Boosts, the player's own steering and blows count as on any ground.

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
const RIDES_S := 6.0
const RIDES_MPS := 25.0
const BACK_MPS := 35.0
const BACK_S := 1.0
const BLOW_AT_S := 0.15
const BLOW := 0.7
const BLOW_S := 1.5


# It writes down what it gives, in metres a second.
class Counted extends Rim:
	var given := 0.0

	func carry(flat: Vector3, height: float, velocity: Vector3, wish: Vector3, gravity: float, delta: float) -> Vector3:
		var push := super(flat, height, velocity, wish, gravity, delta)
		given += push.length() * delta
		return push


class Slack extends Counted:
	func carry(_flat: Vector3, _height: float, _velocity: Vector3, _wish: Vector3, _gravity: float, _delta: float) -> Vector3:
		return Vector3.ZERO


class Greedy extends Counted:
	func carry(flat: Vector3, height: float, velocity: Vector3, wish: Vector3, gravity: float, delta: float) -> Vector3:
		return super(flat, height, velocity, wish, gravity, delta) + (velocity * 0.5 if flat.length() > BANK_IN else Vector3.ZERO)


# It never ends the pass and takes the most the ball ever had in it for what it brought in.
class Endless extends Counted:
	var _most := 0.0

	func carry(flat: Vector3, height: float, velocity: Vector3, _wish: Vector3, gravity: float, delta: float) -> Vector3:
		if flat.length() < BANK_IN or height > above:
			_most = 0.0
			return Vector3.ZERO
		var speed := velocity.length()
		_most = maxf(_most, speed * speed * 0.5 + gravity * height)
		var short := maxf(0.0, sqrt(maxf(0.0, 2.0 * (_most - gravity * height))) - speed) * 0.5
		given += short
		return velocity.normalized() * short / delta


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
	if T.plant_active("--plant-no-end"):
		boss.rim = Endless.new()
	elif not boss.rim is Counted:
		boss.rim = Counted.new()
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
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _ridden("%d Hz: " % hz)
	Engine.physics_ticks_per_second = usual
	await _braking()
	game.free()
	quit(t.verdict())


func _ridden(says: String) -> void:
	var round_it := Vector3(0.2, 0.0, 1.0).normalized() * RIDES_MPS
	var given := [boss.rim.given]
	await _ride(Vector3(29.0, 0.0, 0.0), round_it, RIDES_S, func(i: int, hz: int):
		_look_along()
		ball.source.hold = {"move": Vector2(0, 1), "boost_held": true}
		if i % hz == 0:
			ball.source.press = {"boost_pressed": true}
		if i == roundi(Rim.PASS_S * hz) + 1:
			given.append(boss.rim.given))
	given.append(boss.rim.given)
	t.check(says + "who rides round in it and boosts is given nothing after the first pass", given[2] - given[1] < 0.1,
		"%.1f m/s in the first pass, %.1f after it" % [given[1] - given[0], given[2] - given[1]])
	var idle: Array = await _ride(Vector3(29.0, 0.0, 0.0), round_it, RIDES_S, func(_i: int, _hz: int): ball.source.hold = {})
	t.check(says + "who rides round in it with no key held gets no faster", idle.max() <= RIDES_MPS * MORE and idle[-1] < RIDES_MPS * 0.9,
		"at most %.1f m/s, %.1f at the end" % [idle.max(), idle[-1]])
	var back: Array = await _ride(Vector3(31.0, 0.3, 0.0), Vector3(0.1, 0.0, 1.0).normalized() * BACK_MPS, BACK_S, func(_i: int, _hz: int):
		_look_along()
		ball.source.hold = {"move": Vector2(0, -1)})
	t.check(says + "who steers back is slowed as on any ground", back[-1] < BACK_MPS * 0.5, "%.1f m/s left" % back[-1])
	var struck := []
	var after: Array = await _ride(Vector3(29.0, 0.0, 0.0), Vector3(1.0, 0.0, 1.0).normalized() * BACK_MPS, BLOW_S, func(i: int, hz: int):
		ball.source.hold = {}
		if i == roundi(BLOW_AT_S * hz):
			ball.add_velocity(-ball.body().linear_velocity * BLOW)
			struck.append(i))
	var left: float = after[struck[0] + 3]
	t.check(says + "what a blow takes stays lost", left < BACK_MPS * 0.6 and after.slice(struck[0] + 3).max() <= left + 0.5,
		"%.1f m/s after it, then up to %.1f" % [left, after.slice(struck[0] + 3).max()])
	ball.source.hold = {}


func _look_along() -> void:
	var way: Vector3 = ball.body().linear_velocity
	game.ctx.camera.yaw = atan2(-way.x, -way.z)


# The speed of a ridden ball in every step. Its height counts as speed.
func _ride(from: Vector3, velocity: Vector3, seconds: float, steers: Callable) -> Array:
	ball.source.hold = {}
	var deck: Vector3 = boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + ball.Tuning.RADIUS)
	ball.reset_to(deck + Vector3.UP * 0.02, Vector3.ZERO)
	await physics_frame
	await physics_frame
	ball.reset_to(deck + Vector3.UP * 0.02 + from, velocity)
	var speeds := []
	var hz := Engine.physics_ticks_per_second
	for i in roundi(seconds * hz):
		boss.floors.next_attack = boss.floors.age + 1000.0
		boss.floors.age = minf(boss.floors.age, 1.0)
		steers.call(i, hz)
		await physics_frame
		var high: float = ball.body().global_position.y - deck.y
		speeds.append(sqrt(maxf(0.0, ball.body().linear_velocity.length_squared() + 2.0 * ball.tuning.f("gravity") * high)))
	return speeds


func _braking() -> void:
	ball.intent.brake_held = not T.plant_active("--plant-brake-fought")
	t.check("a ball that brakes is left alone", _given_after(func() -> void: pass) == Vector3.ZERO)
	ball.intent.brake_held = false
	t.check("a ball that only lost speed in the bend gets it back", _given_after(func() -> void: pass) != Vector3.ZERO)
	var boost := func() -> void:
		if not T.plant_active("--plant-boost-unheard"):
			game.events.boosted.emit(Vector3.BACK)
	t.check("a boost ends what the rim gives back", _given_after(boost) == Vector3.ZERO)


# What a ball in the bend is given that came in with 40 m/s and has 38.5 left, if this happens in between.
func _given_after(happens: Callable) -> Vector3:
	var out := Vector3.BACK * 33.0
	boss.rim = Rim.new()
	boss.rim.carry(out, 1.0, Vector3.BACK * 40.0, Vector3.ZERO, 26.0, 0.01)
	happens.call()
	ball.state.velocity = Vector3.BACK * 38.5
	ball.body().external_accel = Vector3.ZERO
	boss.lead_back(out, 1.0)
	return ball.body().external_accel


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
