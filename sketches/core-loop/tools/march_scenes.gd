extends SceneTree

# The marching crowd in a real run, headless: how often it is called, whether it finds room, and what a ball that reads the
# blades pays. `--scene=fight` is the first park from its start, `--scene=horde` calls its horde, `--scene=boss` its boss.
# godot --headless --fixed-fps 60 --path . --script res://tools/march_scenes.gd -- --tune=patterns.system=3 --scene=boss --seconds=30

const Danger := preload("res://src/combat/patterns/danger.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const Game := preload("res://src/game.gd")
const GameContext := preload("res://src/core/context.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const MarchHost := preload("res://src/combat/patterns/march/march_host.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const SPEED := 24.0
const SEEK_M := 9.0
const RING_M := 36.0

var _settings: Dictionary[String, String] = {"scene": "fight", "seconds": "30"}
var _game: Game
var _ctx: GameContext
var _player: PlayerBall
var _camera: ChaseCamera
var _run_state: RunState
var _source := Intent.Scripted.new()


func _initialize() -> void:
	SimClock.ticks = true
	for said in OS.get_cmdline_user_args():
		var pair := said.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			_settings[pair[0]] = pair[1]
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	var flow: Node = _game.flow
	flow.call(&"press_start")
	flow.call(&"choose_class", 1)
	flow.call(&"enter_stage", 1, Vector3.ZERO, false)
	for i: int in 30:
		await physics_frame
	_ctx = _game.ctx
	_player = _ctx.player
	_camera = _ctx.camera
	_run_state = _ctx.run
	_player.source = _source
	_run_state.set_max_hp(99999.0)
	_run_state.hp = 99999.0
	if _settings["scene"] == "boss":
		flow.call(&"enter_boss", Vector3.ZERO)
	var host: MarchHost = _game.find_child("MarchHost", true, false)
	var hz := Engine.physics_ticks_per_second
	var on := 0
	var seen := 0
	var called := 0
	var worst := 0.0
	var hurt := 0.0
	var was: float = _run_state.hp
	for i: int in int(float(_settings["seconds"]) * hz):
		await physics_frame
		if _settings["scene"] == "horde" and i % hz == 0:
			var world: Object = _game.world
			var horde: Object = world.get(&"horde")
			horde.call(&"call_horde", _player.ball_position() + _player.state.velocity)
		_drive(host)
		# The park sets the most health anew once, which is no blow.
		if _run_state.hp < was and was - _run_state.hp < 1000.0:
			hurt += was - _run_state.hp
		was = _run_state.hp
		if host.crowd.is_on():
			on += 1
			worst = maxf(worst, float(host.crowd.alive()))
		if host.called > called:
			called = host.called
			print("SCENE %s %.1f s: %s with %d machines, %.0f m off, leader %s" % [_settings["scene"], float(i) / hz, Figures.NAMES[(called - 1) % 4],
				host.crowd.alive(), host.crowd.middle().distance_to(_player.ball_position()), host.crowd.leader != null])
		seen += host.dangers(0.5).size()
	print("SCENE %s: %d figures, one on for %.0f of %s s, most machines %.0f, leaders down %d, health lost %.0f, blades told %d" % [_settings["scene"], called,
		float(on) / hz, _settings["seconds"], worst, host.leaders_down, hurt, seen])
	quit()


# Goes for the figure, or round the ring, or to the nearest machine, and holds the drive.
func _drive(host: MarchHost) -> void:
	var ball: Vector3 = _player.ball_position()
	var goal := host.crowd.middle() if host.crowd.is_on() else Vector3.INF
	if _settings["scene"] == "boss" and not host.crowd.is_on():
		# Round the ring, near its rim, as a player runs it.
		var arena: Node3D = _ctx.boss.get(&"arena")
		var middle := arena.global_position
		var off := (ball - middle).slide(Vector3.UP)
		goal = middle + (off.normalized() if off.length() > 1.0 else Vector3.RIGHT).rotated(Vector3.UP, 0.5) * RING_M
	elif goal == Vector3.INF or goal.distance_to(ball) < SEEK_M:
		var near := INF
		for node in get_nodes_in_group("enemy"):
			var one := node as Node3D
			if one != null and one.global_position.distance_to(ball) < near and one.global_position.distance_to(ball) > SEEK_M:
				near = one.global_position.distance_to(ball)
				goal = one.global_position
	if goal != Vector3.INF:
		var way := (goal - ball).slide(Vector3.UP)
		_camera.yaw = atan2(-way.x, -way.z)
	_source.hold = {"move": Vector2(0.0, 1.0)}
