# old map: it stands on the claw's own test, whose flat shelf leaves the ball free of slopes.
extends "res://tests/tarn_set_piece_test.gd"

# An enemy in Tarn's claw flies faster than 60 m/s, and a body that moves itself has unlimited force: the ball must
# not feel it. It is solid for the ball again as soon as it is let go and clear.
# --measure prints what the ball gets and judges nothing. --plant-solid takes the rule away, and
# --plant-forget forgets to let go of what was carried.

const Fleet := preload("res://src/combat/fleet.gd")
const Roster := preload("res://src/combat/roster.gd")
const RATES := [60, 90, 120]
const ROLL := 12.0
const FEEL := 0.6
const CARRIED_KINDS := 31

var _plant := false
var _measure := false
var _forget := false


func _initialize() -> void:
	_plant = "--plant-solid" in OS.get_cmdline_user_args()
	_forget = "--plant-forget" in OS.get_cmdline_user_args()
	_measure = "--measure" in OS.get_cmdline_user_args()
	super._initialize()
	_t = T.new("tarn_claw_ball_free_test")
	_expected_checks = 66


func _flight(id: String, way: Vector3) -> void:
	_piece(id, _player.ball_position(), _player.ball_position() + way)


func _snatch(id: String) -> void:
	for beat in [0, 1]:
		_tech(id, beat, _player.ball_position())
	if _plant:
		for enemy in _claw.tow + _claw.hurls.map(func(h): return h["enemy"]):
			enemy.ride_past_ball(false)


# The ball on the shelf, on its own feet, with this speed along +x.
func _ball(speed: float) -> void:
	await _fresh()
	_player.reset_to(Vector3(-45.0, 120.0 + 1.0, 6.0))
	_player.body().freeze = false
	await _sim(0.4)
	_player.set_velocity_now(Vector3.RIGHT * speed, "test")
	await physics_frame


# How far the ball's speed strays in these seconds, a tick's own change of a free ball taken off.
func _strays(seconds: float, carry := true, each := Callable()) -> float:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var before: Vector3 = _player.body().linear_velocity
	var worst := 0.0
	for i in roundi(seconds / dt):
		if carry:
			_claw.step(dt)
		if each.is_valid():
			each.call()
		await physics_frame
		worst = maxf(worst, (_player.body().linear_velocity - before).length())
	return worst


func _says(what: String, worst: float, limit := FEEL) -> void:
	print("BALL %d Hz %s: %.2f m/s" % [Engine.physics_ticks_per_second, what, worst])
	if not _measure:
		_t.check("%d Hz: %s leaves the ball alone" % [Engine.physics_ticks_per_second, what], worst <= limit, "%.2f m/s" % worst)


func _asks(what: String, holds: bool, detail := "") -> void:
	if not _measure:
		_t.check("%d Hz: %s" % [Engine.physics_ticks_per_second, what], holds, detail)


func _held(enemy) -> bool:
	return _player.exceptions.holding(enemy)


func _cases(speed: float) -> void:
	var name := "a ball at %d m/s" % roundi(speed)
	await _ball(speed)
	var free: float = await _strays(0.4)
	print("BALL free %.2f" % free)
	var limit := free + FEEL

	await _ball(speed)
	var aim: Vector3 = _combat.flat_aim()
	var side := Vector3(-aim.z, 0.0, aim.x)
	var ahead := _enemy_at(aim * 8.0)
	_flight("redjaw_rend", aim * 25.0)
	_snatch("redjaw_rend")
	_asks("%s: the claw holds the one ahead" % name, _claw.tow == [ahead])
	_says("%s, one dragged from ahead" % name, await _strays(0.4), limit)

	await _ball(speed)
	var two := [_enemy_at(aim * 7.0 + side * 0.6), _enemy_at(aim * 9.0 - side * 0.6)]
	_flight("redjaw_rend", aim * 25.0)
	_snatch("redjaw_rend")
	_asks("%s: the claw holds both" % name, two.all(func(e): return _claw.tow.has(e)))
	_says("%s, two dragged from ahead" % name, await _strays(0.4), limit)

	await _ball(speed)
	_enemy_at(aim * 5.0)
	_flight("vice_leap", -aim * 200.0)
	_snatch("vice_leap")
	_asks("%s: the claw hurls it" % name, _claw.hurls.size() == 1)
	_says("%s, one hurled across it" % name, await _strays(0.3), limit)


func _enemy_at(off: Vector3) -> Node3D:
	var enemy := _enemy("chaser", off.x, off.z)
	return enemy


func _ends(cut: Callable, name: String) -> void:
	await _ball(0.0)
	var aim: Vector3 = _combat.flat_aim()
	var enemy := _enemy_at(aim * 6.0)
	_flight("redjaw_rend", aim * 25.0)
	_snatch("redjaw_rend")
	# Cut just where it lies over the ball.
	enemy.global_position = _player.ball_position() + aim * 0.5
	cut.call(enemy)
	_says("%s over the ball" % name, await _strays(0.5, true), FEEL)
	if is_instance_valid(enemy) and not enemy.is_dead():
		await _strays(1.5)
		_asks("%s: it is solid again when it is clear" % name, not _held(enemy) and enemy.collision_layer != 0,
			"held %s, %.1f m off" % [_held(enemy), enemy.global_position.distance_to(_player.ball_position())])


func _meets_again() -> void:
	await _ball(0.0)
	var aim: Vector3 = _combat.flat_aim()
	var enemy := _enemy_at(aim * 6.0)
	_flight("redjaw_rend", aim * 25.0)
	_snatch("redjaw_rend")
	await _strays(0.2)
	_game.events.ultimate_cancelled.emit("redjaw_rend", "test", false)
	var ball: Vector3 = _player.ball_position()
	enemy.global_position = ball - aim * 6.0
	enemy.velocity = Vector3.ZERO
	await physics_frame
	await physics_frame
	_asks("let go away from the ball it is solid at once", not _held(enemy))
	_player.set_velocity_now(-aim * 6.0, "test")
	var met := [false]
	var worst := await _strays(1.6, true, func(): met[0] = met[0] or _player.touches(enemy) or _held(enemy))
	_asks("a ball rolling at it meets it", met[0])
	_asks("and is not thrown by it", _player.body().linear_velocity.length() < 12.0 and worst < 14.0, "%.2f m/s" % worst)


# Some kinds move by their own functions and never look for the ball. Whatever the claw can carry is solid again.
func _every_kind() -> void:
	var carried := []
	var passable := []
	for kind: String in _kinds():
		await _ball(0.0)
		_game.run.mass = 100000.0
		var aim: Vector3 = _combat.flat_aim()
		var enemy := _enemy(kind, aim.x * 6.0, aim.z * 6.0)
		if enemy.get("weight") == null or enemy.collision_layer == 0:
			continue
		_flight("redjaw_rend", aim * 25.0)
		_snatch("redjaw_rend")
		if not _claw.tow.has(enemy):
			continue
		carried.append(kind)
		await _strays(0.3)
		_game.events.ultimate_cancelled.emit("redjaw_rend", "test", false)
		if _forget:
			_player.exceptions.hold(enemy)
		_player.reset_to(_player.ball_position() - aim * 9.0)
		await _strays(0.5)
		if is_instance_valid(enemy) and _held(enemy):
			passable.append(kind)
	print("CARRIED ", carried.size(), " ", carried)
	_asks("every kind the claw can carry is tried", carried.size() >= CARRIED_KINDS, str(carried.size()))
	_asks("and is solid again once the ball is away", passable.is_empty(), str(passable))


func _kinds() -> Array:
	return ["chaser", "lobber"] + Fleet.SCRIPTS.keys() + Fleet.LAZY_SCRIPTS.keys() + Roster.ROWS.keys().filter(func(kind): return Roster.ROWS[kind].has("script"))


func _run() -> void:
	await _boot()
	_player.set_physics_process(true)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _cases(0.0)
		await _cases(ROLL)
		if _measure:
			continue
		await _ends(func(_e): _game.events.player_died.emit(), "a claw that ends early")
		await _ends(func(_e): _game.events.ultimate_cancelled.emit("redjaw_rend", "test", false), "a cancelled move")
		await _ends(func(e): e.take_damage(1.0e6), "one that dies in the claw")
		await _ends(func(e): e.queue_free(), "one that is freed in the claw")
		await _meets_again()
	Engine.physics_ticks_per_second = 90
	if not _measure:
		await _every_kind()
	if _measure:
		_expected_checks = 1
	_finish()
