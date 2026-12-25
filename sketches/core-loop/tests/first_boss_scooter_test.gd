extends SceneTree
# smoke: boss timeout=240s
# When the first big boss's scooter spins out, its ends come round faster than a machine may strike the ball. It lets the
# ball beside it pass: no contact is faster than SolidWatch.LIMIT_MPS, where a headless game ends, and none throws it.
# --plant=off takes the rule away (fast_solids.gd): the game then ends in the middle of the test.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const FastSolids := preload("res://src/movement/fast_solids.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")

const FAST := 38.0

var _t := T.new("first_boss_scooter_test")
var _game
var _boss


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
	if T.plant_active("--plant=off"):
		for child in _game.player.get_children():
			if child is FastSolids:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var worst := {"touch": 0.0, "swings": 0.0, "gains": 0.0}
		var passed := 0
		for bearing in range(0, 360, 20):
			var got := await _spin(hz, bearing)
			for key in worst:
				worst[key] = maxf(worst[key], got[key])
			passed += int(got.lent)
		_t.check("%d Hz: beside the ball it swings faster than it may strike, and lets the ball pass" % hz, worst.swings > SolidWatch.LIMIT_MPS and passed > 0,
			"%.0f m/s, %d of 18 times" % [worst.swings, passed])
		_t.check("%d Hz: it never touches the ball too fast" % hz, worst.touch <= SolidWatch.LIMIT_MPS, "%.1f m/s" % worst.touch)
		_t.check("%d Hz: and never throws it" % hz, worst.gains <= SolidWatch.THROWS_MPS, "%.1f m/s" % worst.gains)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _spin(hz: int, bearing: int) -> Dictionary:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	Harness.put_ball(_game, _boss.arena.point_at(0.5, 20.0, 1.02))
	_boss.jump_to_phase(4)
	for i in 4 * hz:
		_boss.advance(1.0 / hz)
		if _boss.scooter_landed():
			break
	await physics_frame
	var ahead: Vector3 = (-_boss.scooter.global_basis.z).slide(Vector3.UP).normalized()
	var at: Vector3 = _boss.scooter.global_position + ahead.rotated(Vector3.UP, deg_to_rad(bearing)) * 4.4
	at.y = _boss.arena.ground(at) + 1.02
	# A ball that came fast makes him flee faster still.
	Harness.put_ball(_game, at, ahead * FAST)
	_boss._eject["flee"] = FAST + 4.0
	_boss._eject["boost_until"] = _boss.clock + 1.0
	_boss._eject["spun_at"] = _boss.clock
	var got := {"touch": 0.0, "swings": 0.0, "gains": 0.0, "lent": false}
	var body: RigidBody3D = _game.player.body()
	var was: Transform3D = _boss.scooter.global_transform
	for i in hz / 3:
		_boss.advance(1.0 / hz)
		var now: Transform3D = _boss.scooter.global_transform
		# By the rule's own measure, at the ball.
		if _game.player.exceptions.way_out_of(_boss.scooter, 0.5) != Vector3.ZERO:
			got.swings = maxf(got.swings, FastSolids.stride_at(body.global_position, was, now) * hz)
		was = now
		await physics_frame
		got.lent = got.lent or _game.player.exceptions.lent(_boss.scooter)
		got.gains = maxf(got.gains, body.linear_velocity.length() - FAST)
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		for c in state.get_contact_count():
			if state.get_contact_collider_object(c) == _boss.scooter:
				got.touch = maxf(got.touch, state.get_contact_collider_velocity_at_position(c).length())
	return got
