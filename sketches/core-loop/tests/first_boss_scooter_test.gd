extends SceneTree
# smoke: boss timeout=480s
# When the first big boss's scooter spins out beside the ball, no end of it comes round faster than a machine may strike
# the ball (SolidWatch.LIMIT_MPS), so it stays solid all the time and never throws the ball. A ball that bumps it keeps
# its speed. brindle_scooter_turn_test.gd measures the turn itself.
# --plant=fast-turn gives it the old quick turn. --plant=slow-ball brakes the ball at the bump.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const FastSolids := preload("res://src/movement/fast_solids.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const T := preload("res://tests/support/t.gd")

# The scooter turns for the slower one. From the faster one it flees too fast to turn.
const SPEEDS := [24.0, 38.0]
const BUMPS := [14.0, 24.0, 38.0]
const KEEPS := 0.95

var _t := T.new("first_boss_scooter_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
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
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			var worst := {"touch": 0.0, "swings": 0.0, "gains": 0.0}
			var passed := 0
			for bearing in range(0, 360, 20):
				var got := await _spin(hz, bearing, speed)
				for key in worst:
					worst[key] = maxf(worst[key], got[key])
				passed += int(got.lent)
			var label := "%d Hz, ball at %.0f m/s: " % [hz, speed]
			_t.check(label + "no end of it is faster than it may strike, so it stays solid", worst.swings > 0.0 and worst.swings <= SolidWatch.MOST_MPS and passed == 0,
				"%.0f m/s, let the ball pass %d of 18 times" % [worst.swings, passed])
			_t.check(label + "it never touches the ball too fast", worst.touch <= SolidWatch.LIMIT_MPS, "%.1f m/s" % worst.touch)
			_t.check(label + "and never throws it", worst.gains <= SolidWatch.THROWS_MPS, "%.1f m/s" % worst.gains)
		for speed: float in BUMPS:
			for side: float in [-1.0, 1.0] if speed > 20.0 else [-1.0]:
				await _bumped(hz, speed, side)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _spin(hz: int, bearing: int, speed: float) -> Dictionary:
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
	Harness.put_ball(_game, at, ahead * speed)
	_boss.scooter_flees()
	var got := {"touch": 0.0, "swings": 0.0, "gains": 0.0, "lent": false}
	var body: RigidBody3D = _game.player.body()
	var was: Transform3D = _boss.scooter.global_transform
	for i in hz:
		_boss.advance(1.0 / hz)
		if T.plant_active("--plant=fast-turn"):
			_boss.scooter.rotate_y(TAU * (1.0 - pow(1.0 - minf((i + 1.0) / hz / 0.7, 1.0), 2.0)))
		var now: Transform3D = _boss.scooter.global_transform
		# By the rule's own measure, at the ball.
		var beside: bool = _game.player.exceptions.way_out_of(_boss.scooter, 0.5) != Vector3.ZERO
		if beside:
			got.swings = maxf(got.swings, FastSolids.stride_at(body.global_position, was, now) * hz)
		was = now
		await physics_frame
		# A ball farther off is not asked: the rule measures the turn at any distance.
		got.lent = got.lent or (beside and _game.player.exceptions.lent(_boss.scooter))
		got.gains = maxf(got.gains, body.linear_velocity.length() - speed)
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		for c in state.get_contact_count():
			if state.get_contact_collider_object(c) == _boss.scooter:
				got.touch = maxf(got.touch, state.get_contact_collider_velocity_at_position(c).length())
	return got


# The ball rolls into it along its ring, from ahead (-1) or behind, and it flees. In that tick and the next the ball
# still has its speed, and for a quarter of a second the scooter does not touch it again. What it loses later it loses
# to the ground it climbs.
func _bumped(hz: int, speed: float, side: float) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	var arena = _boss.arena
	Harness.put_ball(_game, arena.point_at(0.5, 20.0, 1.05))
	# With a stolen case on board a bump costs it the case, and not the fight.
	for crane_load in _boss.works.loads:
		crane_load.stolen = 2
	_boss.jump_to_phase(4)
	for i in 4 * hz:
		_boss.advance(1.0 / hz)
		if _boss.scooter_landed():
			break
	var before: Vector3 = _boss.scooter.global_position
	for i in 5:
		_boss.advance(1.0 / hz)
	var at: Vector3 = _boss.scooter.global_position
	var way := signf(arena.tangent(arena.angle_of(at)).dot(at - before))
	var there: float = arena.angle_of(at) - way * side * 0.13
	Harness.put_ball(_game, arena.point_at(there, Rules.SCOOTER_RING, 1.05), arena.tangent(there) * way * side * speed)
	var body: RigidBody3D = _game.player.body()
	var came := speed
	var least := INF
	var most := 0.0
	var touches := 0
	var left := -1
	for i in 2 * hz:
		_boss.advance(1.0 / hz)
		await physics_frame
		var now: float = _game.player.planar_velocity().length()
		if left >= 0:
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			for c in state.get_contact_count():
				touches += int(state.get_contact_collider_object(c) == _boss.scooter)
			left -= 1
			if left == 0:
				break
		elif _boss.scooter_landed() and _boss.scooter_speed() > Works.FLEE_SPEED * 0.9:
			left = hz / 4
			if T.plant_active("--plant=slow-ball"):
				body.linear_velocity *= 0.8
				now *= 0.8
		else:
			came = now
			continue
		@warning_ignore("integer_division")
		if left >= hz / 4 - 1:
			least = minf(least, now)
			most = maxf(most, now)
	_t.check("%d Hz: a ball that bumps it at %.0f m/s from %s keeps its speed" % [hz, speed, "behind" if side > 0.0 else "ahead"],
		least >= came * KEEPS and least < INF and most <= came + SolidWatch.THROWS_MPS and touches <= 1, "%.1f m/s before, %.1f to %.1f m/s, touched %d times more" % [came, least, most, touches])
