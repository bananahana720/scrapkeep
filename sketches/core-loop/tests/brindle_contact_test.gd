extends SceneTree
# guards: src/movement/exception_hold.gd clear_of _shapes
# guards: src/movement/player_ball.gd touches
# guards: src/movement/rigid_ball.gd touching
# guards: src/boss/boss.gd _step_scooter
# Every real contact with the scooter counts, and nothing else does. The solver says what met what:
# a corner of the long box meets the ball 3.58 m from its centre, a wheel pushed at matching speed
# makes no ram at all, and a blast from two metres away is not a catch.
# PLANT --plant-soft-scooter -> [90 Hz every side of the scooter is a catch]
# PLANT --plant-bowled-through -> [90 Hz a hard ram never bowls through him]
# PLANT --plant-far-catch -> [a blow without contact never catches him]
# PLANT --plant-kept-hold -> [the ball lets go of a scooter that has left the bowl]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")
const STEP := 15
const CLOSING := 10.0
# Fast enough that the ball bowls light bodies over and rolls on through them. He is not one.
const HARD := 26.0

var _t := T.new("brindle_contact_test")
var _game
var _boss
var _defeats := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_game.events.boss_defeated.connect(func(): _defeats += 1)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var missed := []
		# The full circle once, the four corners at every rate.
		var bearings: Array = range(0, 360, STEP) if hz == 90 else [30, 150, 210, 315, 330]
		for bearing in bearings:
			if not await _ram(hz, bearing):
				missed.append(bearing)
		_t.check("%d Hz every side of the scooter is a catch" % hz, missed.is_empty(),
			"%d bearings, missed %s" % [bearings.size(), missed])
		var through := []
		for bearing in [0, 90, 180, 270]:
			if not await _ram(hz, bearing, HARD):
				through.append(bearing)
		_t.check("%d Hz a hard ram never bowls through him" % hz, through.is_empty(), "missed %s" % [through])
	Engine.physics_ticks_per_second = 90
	_t.check("riding on his tyre without a ram is a catch", await _ride(90), "")
	await _far()
	await _gone()
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _land() -> void:
	_defeats = 0
	# The victory of the last catch leaves the bowl on its own clock.
	if _game.flow.state_name() != "boss":
		Harness.start_run(_game)
		Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	Harness.put_ball(_game, _boss.arena.point_at(0.5, 20.0, 1.02))
	_boss.jump_to_phase(4)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(4.0 / dt):
		_boss.advance(dt)
		if _boss.scooter_landed():
			break
	if T.plant_active("--plant-soft-scooter"):
		_boss.scooter.set_solid(false)
	await physics_frame


func _ahead() -> Vector3:
	return (-_boss.scooter.global_basis.z).slide(Vector3.UP).normalized()


func _put(off: Vector3, velocity: Vector3) -> void:
	var at: Vector3 = _boss.scooter.global_position + off
	at.y = _boss.arena.ground(at) + 1.02
	Harness.put_ball(_game, at, velocity)


func _caught() -> bool:
	return _defeats > 0


func _ram(hz: int, bearing: int, closing := CLOSING) -> bool:
	await _land()
	var off := _ahead().rotated(Vector3.UP, deg_to_rad(bearing))
	_put(off * 5.0, _ahead() * _boss.scooter_speed() - off * closing)
	if closing == HARD and T.plant_active("--plant-bowled-through"):
		_game.player.exceptions.hold(_boss.scooter)
	for i in roundi(1.2 * hz):
		if not is_instance_valid(_boss.scooter):
			# The victory of an earlier bearing closed the arena. Ram this one again.
			return await _ram(hz, bearing, closing)
		var toward: Vector3 = (_boss.scooter.global_position - _game.player.ball_position()).slide(Vector3.UP).normalized()
		var v: Vector3 = _ahead() * _boss.scooter_speed() + toward * closing
		v.y = _game.player.state.velocity.y
		_game.player.body().set_live_velocity(v)
		_boss.advance(1.0 / hz)
		if _caught():
			return true
		await physics_frame
		if _caught():
			return true
	return false


# Creep up on him: far below ram speed relative to the ground cannot happen on the bank, so hold the
# ball on the tyre with no approach of its own.
func _ride(hz: int) -> bool:
	await _land()
	_put(-_ahead() * 3.4, _ahead() * _boss.scooter_speed())
	for i in hz:
		var v: Vector3 = _ahead() * (_boss.scooter_speed() + 1.0)
		v.y = _game.player.state.velocity.y
		_game.player.body().set_live_velocity(v)
		_boss.advance(1.0 / hz)
		if _caught():
			return true
		await physics_frame
	return _caught()


func _far() -> void:
	await _land()
	_put(_ahead().cross(Vector3.UP) * (2.0 if T.plant_active("--plant-far-catch") else 3.2), Vector3.ZERO)
	await physics_frame
	for kind in Rules.CONTACT_KINDS:
		_game.events.enemy_struck.emit(_boss.scooter, kind, 80.0)
	_t.check("a blow without contact never catches him", not _caught(),
		"%.2f m away" % _game.player.ball_position().distance_to(_boss.scooter.global_position))


# He is taken out with the bowl while the ball still rolls through him.
func _gone() -> void:
	await _land()
	_put(Vector3.ZERO, Vector3.ZERO)
	_game.player.exceptions.hold(_boss.scooter)
	_game.player.exceptions.release(_boss.scooter)
	var held: bool = _game.player.exceptions.releasing(_boss.scooter)
	var him: Node3D = _boss.scooter
	him.get_parent().remove_child(him)
	if not T.plant_active("--plant-kept-hold"):
		_game.player.exceptions.step(1.0 / Engine.physics_ticks_per_second)
	_t.check("the ball lets go of a scooter that has left the bowl", held and not _game.player.exceptions.holding(him), "held before: %s" % held)
	him.queue_free()
