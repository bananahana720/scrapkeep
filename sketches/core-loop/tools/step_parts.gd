extends SceneTree

# How long a step takes with a crowd round the ball, without drawing: our script, the physics engine, and the script
# each picture needs on top. The same seed gives the same fight.
# --stage=1 --count=60 --secs=9 --seed=1 --out=<empty folder>

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")

const NEAR_M := 14.0
const FAR_M := 45.0

var _game
var _times := {"script": [], "physics": [], "step": [], "picture": []}
var _recording := false
var _step_from := 0
var _script_to := 0
var _physics_from := 0
var _picture_from := 0


# Stands before or after every other node, in the step and in the picture.
class Edge extends Node:
	var tell: Callable
	var picture_over: Callable

	func _init(told: Callable, last: bool, over := Callable()) -> void:
		tell = told
		picture_over = over
		process_priority = 2147483647 if last else -2147483648
		process_physics_priority = process_priority

	func _physics_process(_delta: float) -> void:
		tell.call()

	func _process(_delta: float) -> void:
		if picture_over.is_valid():
			picture_over.call()


func _initialize() -> void:
	root.add_child(Edge.new(_step_begins, false))
	root.add_child(Edge.new(_script_ends, true, _picture_ends))
	process_frame.connect(_step_ends)
	_ride.call_deferred()


func _step_begins() -> void:
	_step_from = Time.get_ticks_usec()


func _script_ends() -> void:
	_script_to = Time.get_ticks_usec()
	_physics_begins.call_deferred()


func _physics_begins() -> void:
	_physics_from = Time.get_ticks_usec()


func _step_ends() -> void:
	if _script_to == 0 or _physics_from == 0:
		return
	var now := Time.get_ticks_usec()
	if _recording:
		_times.script.append(_script_to - _step_from)
		_times.physics.append(now - _physics_from)
		_times.step.append(now - _step_from)
	_picture_from = now
	_script_to = 0
	_physics_from = 0


func _picture_ends() -> void:
	if _recording and _picture_from > 0:
		_times.picture.append(Time.get_ticks_usec() - _picture_from)
	_picture_from = 0


func _asked(key: String, otherwise: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % key):
			return word.get_slice("=", 1)
	return otherwise


func _ride() -> void:
	var stage := int(_asked("stage", "1"))
	var hz := Engine.physics_ticks_per_second
	seed(int(_asked("seed", "1")))
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = _asked("out", "user://").path_join("entrance.json")
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	if stage != 1:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(stage):
			break
	_game.run.set_max_hp(1.0e9)
	for i in 2 * hz:
		await physics_frame
	_game.world.director.paused = true
	for enemy in get_nodes_in_group("enemy"):
		if enemy is Enemy and enemy.kind != "warden":
			enemy.queue_free()
	await physics_frame
	print("machines ", _crowd(int(_asked("count", "60"))))
	for i in hz:
		await physics_frame
	_recording = true
	for i in int(float(_asked("secs", "9")) * hz):
		await physics_frame
		if i % hz == 0:
			_game.player.source.hold = {"move": Vector2(sin(i / float(hz) * 0.7), -1.0)}
	_recording = false
	for part: String in _times:
		var all: Array = _times[part]
		all.sort()
		@warning_ignore("integer_division")
		print("%-8s median %.2f  slowest 1 %% from %.2f ms" % [part, all[all.size() / 2] / 1000.0, all[int(all.size() * 0.99)] / 1000.0])
	print("ball at the end ", _game.player.ball_position())
	quit()


func _crowd(most: int) -> Dictionary:
	var director = _game.world.director
	var chance := RandomNumberGenerator.new()
	chance.seed = int(_asked("seed", "1"))
	var ball: Vector3 = _game.player.ball_position()
	var kinds := {}
	var made := 0
	for tries in 4000:
		for of in director.compose():
			if made >= most:
				return kinds
			var kind: String = of if of is String else director.KIND_NAMES[int(of)]
			var way := chance.randf() * TAU
			var far := lerpf(NEAR_M, FAR_M, sqrt(chance.randf()))
			var enemy = _game.ctx.spawner.spawn_enemy(kind, _game.ctx.terrain.drop_point(ball.x + cos(way) * far, ball.z + sin(way) * far, 1.5))
			if enemy is Enemy:
				made += 1
				kinds[kind] = int(kinds.get(kind, 0)) + 1
	return kinds
