# smoke: fixed-fps=15
extends SceneTree
# A smash into the scooter bursts a barrel, and the ball goes on along the bank with the speed it had.
# It stays inside the bowl and low enough that the barrel bursts in the picture.
# PLANT --plant-over-the-rim -> [90 Hz a smash never carries the ball over the rim]
# PLANT --plant-dead-stop -> [90 Hz a smash keeps the speed the ball came in with]
# PLANT --plant-high-throw -> [90 Hz a smash throws the ball low]
# PLANT --plant-bent-roll -> [without a direction a ball rolls through as it came]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
# Where the ball hangs on the line: degrees round the bowl from him, radius, height over the ground.
const FROM := [[0.0, 36.0, 1.05], [-22.0, 50.0, 1.05], [14.0, 46.0, 4.0], [-10.0, 40.0, 7.0]]
const SPEEDS := [20.0, 32.0, 42.0]
const AFTER_S := 2.0
const LOW := 4.5

var _t
var _game
var _boss


func _initialize() -> void:
	_t = T.new("brindle_smash_test")
	if _t.refused:
		return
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
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _smashes(hz)
	Engine.physics_ticks_per_second = original
	await _through()
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 90 and T.plant_active(flag)


func _land(hz: int) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	Harness.put_ball(_game, _boss.arena.point_at(0.5, 20.0, 1.05))
	_boss.jump_to_phase(4)
	for i in 4 * hz:
		_boss.advance(1.0 / hz)
		if _boss.scooter_landed():
			break
	await physics_frame


func _smashes(hz: int) -> void:
	var met := 0
	var tried := 0
	var out := []
	var slow := []
	var high := []
	var gone := []
	for row in FROM:
		for speed in SPEEDS:
			tried += 1
			await _land(hz)
			var arena: Node3D = _boss.arena
			var him: Vector3 = _boss.scooter.global_position
			var at: Vector3 = arena.point_at(arena.angle_of(him) + deg_to_rad(row[0]), row[1], row[2])
			Harness.put_ball(_game, at, at.direction_to(him) * speed)
			_game.player.grapple_to(him, Vector3.ZERO, _boss.scooter)
			Augments.commit_smash(_game.player.kit, _game.player.tuning, at.direction_to(him) * speed)
			var before := 0.0
			var hit := false
			for i in 3 * hz:
				before = maxf(_game.player.state.velocity.length(), _game.player.pre_contact_velocity().length())
				_boss.advance(1.0 / hz)
				await physics_frame
				if _game.player.kit.line_state != Augments.LINE_SMASH:
					hit = is_instance_valid(_boss.scooter) and _boss.scooter_speed() > Works.FLEE_SPEED * 0.7
					if not is_instance_valid(_boss.scooter):
						gone.append([row, speed, _boss.state_name()])
					break
			if not hit:
				continue
			met += 1
			await physics_frame
			var after: float = _game.player.state.velocity.length()
			if _planted(hz, "--plant-dead-stop"):
				after *= 0.5
			if after < before - 2.0:
				slow.append([row, speed, snappedf(before, 0.1), snappedf(after, 0.1)])
			if _planted(hz, "--plant-over-the-rim"):
				_game.player.add_velocity(arena.dir(arena.angle_of(_game.player.ball_position())) * 45.0 + Vector3.UP * 14.0)
			if _planted(hz, "--plant-high-throw"):
				_game.player.add_velocity(Vector3.UP * 18.0)
			var far := 0.0
			var rise := 0.0
			for i in roundi(AFTER_S * hz):
				_boss.advance(1.0 / hz)
				await physics_frame
				var ball: Vector3 = _game.player.ball_position()
				far = maxf(far, arena.radius_of(ball))
				rise = maxf(rise, ball.y - arena.ground(ball))
			if far > arena.BANK_R - 0.5:
				out.append([row, speed, snappedf(far, 0.1)])
			if rise > LOW:
				high.append([row, speed, snappedf(rise, 0.1)])
	_t.check("%d Hz the line brings the ball to him" % hz, met * 4 >= tried * 3, "%d of %d, gone %s" % [met, tried, gone])
	_t.check("%d Hz a smash never carries the ball over the rim" % hz, met > 0 and out.is_empty(), "%s" % [out])
	_t.check("%d Hz a smash keeps the speed the ball came in with" % hz, met > 0 and slow.is_empty(), "%s" % [slow])
	_t.check("%d Hz a smash throws the ball low" % hz, met > 0 and high.is_empty(), "%s" % [high])


# Nobody who names no direction gets another line: a slowed ball takes its old velocity back, whole, and a
# ball that lost nothing is left alone. With a direction only the line changes.
func _through() -> void:
	await _land(Engine.physics_ticks_per_second)
	var player = _game.player
	var came := Vector3(18.0, -3.0, 7.0)
	var bent := Vector3.FORWARD if T.plant_active("--plant-bent-roll") else Vector3.ZERO
	var got := []
	for now: Vector3 in [Vector3(2.0, 1.0, 0.0), Vector3(18.0, 5.0, 7.0), Vector3(0.0, 0.0, -30.0)]:
		player.set_velocity_now(now)
		player.body().contact_velocity = came
		player.roll_through(_boss.scooter, bent)
		got.append(player.state.velocity)
	_t.eq("without a direction a ball rolls through as it came", got, [came, Vector3(18.0, 5.0, 7.0), Vector3(0.0, 0.0, -30.0)])
	player.set_velocity_now(Vector3(2.0, 1.0, 0.0))
	player.roll_through(_boss.scooter, Vector3.RIGHT * 3.0)
	_t.check("with a direction it keeps all its speed on the new line", player.state.velocity.is_equal_approx(Vector3.RIGHT * came.length()), "%s" % player.state.velocity)
	player.body().contact_velocity = Vector3.INF
