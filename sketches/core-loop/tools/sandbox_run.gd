extends SceneTree

# Plays the test room's prototypes by itself and prints what each one did. Headless, or drawn with --write-movie.
#   --yard=sandbox --proto=<number> --sandbox-play=<wall|pot|bounce> [--sandbox-seconds=20] [--sandbox-hz=90] [--sandbox-off]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const LEAST_SPEED := 14.0
# This tool's own launch flags, with what holds when one is not given.
const OWN_FLAGS := {"sandbox-seconds": "20", "sandbox-play": "wall", "sandbox-hz": "90"}

var _game
var _yard
var _room
var _source := Intent.Scripted.new()
var _left := 20.0
var _play := "wall"
var _clock := 0.0
var _goal := 1.0
var _air_for := 0.0
var _slowed := 0
var _hits_taken := 0
var _tops := {"ball_up": 0.0, "machine_up": 0.0, "ball_speed": 0.0, "pot": 0.0, "pot_speed": 0.0, "falling": 0, "in_air": 0, "throws": 0}
var _walled := 0
var _killed := 0
var _worst_step_us := 0
var _steps: Array[int] = []


func _initialize() -> void:
	SimClock.ticks = true
	_left = float(_own("sandbox-seconds"))
	_play = _own("sandbox-play")
	Engine.physics_ticks_per_second = int(_own("sandbox-hz"))
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)


func _own(flag: String) -> String:
	return AppShell.flag_value("--%s=" % flag, OWN_FLAGS[flag], true)


func _physics_process(delta: float) -> bool:
	if _yard == null:
		_yard = Yard.open(_game)
		if _yard != null:
			_game.player.source = _source
			_room = _game.get_node("SandboxRoom")
			_game.events.enemy_walled.connect(func(_e, _a, _n, _s): _walled += 1)
			_game.events.enemy_killed.connect(func(_k, _a, _s): _killed += 1)
			_game.events.player_hit.connect(func(_a, _s): _hits_taken += 1)
		return false
	if _room.at < 0 or not _room.ready_to_play():
		return false
	if _clock == 0.0 and AppShell.has_flag("--sandbox-off"):
		_room.switch_off()
	_clock += delta
	if _clock > _left:
		_finish()
		return true
	_drive(delta)
	_measure()
	return false


func _drive(delta: float) -> void:
	var ball: Vector3 = _game.player.ball_position()
	match _play:
		"wall":
			# To and fro between the far wall and the near one, always at a run.
			if ball.z > 26.0 and _goal > 0.0 or ball.z < -38.0 and _goal < 0.0:
				_goal = -_goal
			_steer(Vector3(-ball.x * 0.02, 0.0, _goal))
			_run()
		"pot":
			var pot = _room.entry().fitted
			var to := Vector3(0, 0, 1)
			if is_instance_valid(pot) and pot.worth > 0:
				to = pot.position_now() - ball
			elif not _nearest(ball).is_empty():
				to = _nearest(ball)[0]
			if to.length() < 4.0 and _goal > 0.0:
				_goal = -1.2
			if _goal < 0.0:
				_goal += delta
				to = _game.player.planar_velocity()
				if _goal >= 0.0:
					_goal = 1.0
			_steer(to)
			_run()
		"bounce":
			var near := _nearest(ball)
			_steer(near[0] if not near.is_empty() else Vector3(0, 0, 1))
			var state = _game.player.state
			_air_for = 0.0 if state.grounded else _air_for + delta
			_source.hold["brake_held"] = _air_for > 0.75
			if state.grounded:
				_source.press["jump_pressed"] = true


func _run() -> void:
	if _game.player.planar_velocity().length() < LEAST_SPEED + 6.0:
		_source.press["shift_pressed"] = true


func _nearest(ball: Vector3) -> Array:
	var best := []
	for enemy in get_nodes_in_group("enemy"):
		if enemy.is_queued_for_deletion() or enemy.is_dead():
			continue
		var to: Vector3 = enemy.global_position - ball
		to.y = 0.0
		if best.is_empty() or to.length() < best[0].length():
			best = [to]
	return best


func _steer(way: Vector3) -> void:
	way.y = 0.0
	way = way.normalized()
	var basis: Basis = _game.camera.yaw_basis()
	_source.hold = {"move": Vector2(way.dot(basis.x), way.dot(-basis.z))}


func _measure() -> void:
	var ball: Vector3 = _game.player.ball_position()
	_tops.ball_up = maxf(_tops.ball_up, ball.y)
	_tops.ball_speed = maxf(_tops.ball_speed, _game.player.planar_velocity().length())
	for enemy in get_nodes_in_group("enemy"):
		_tops.machine_up = maxf(_tops.machine_up, enemy.global_position.y)
	var it = _room.entry().get("fitted")
	if is_instance_valid(it):
		if "worth" in it:
			_tops.pot = maxf(_tops.pot, it.worth)
			_tops.pot_speed = maxf(_tops.pot_speed, Vector2(it.speed.x, it.speed.z).length())
		if it.has_method("falling"):
			_tops.falling = maxi(_tops.falling, it.falling().size())
		if it.has_method("in_air"):
			_tops.in_air = maxi(_tops.in_air, it.in_air().size())
			_tops.throws = maxi(_tops.throws, it.throws)
	_steps.append(int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000.0))


func _finish() -> void:
	_steps.sort()
	print("sandbox %s %s %d Hz %.0f s: walled %d, beaten %d, blows taken %d, scrap %d, tops %s, step p99 %d us" % [
		_room.entry().title, "on" if _room.on else "off", Engine.physics_ticks_per_second, _clock, _walled, _killed,
		_hits_taken, _game.run.scrap, _tops, _steps[int(_steps.size() * 0.99)] if not _steps.is_empty() else 0])
	quit(0)
