# smoke: solo timeout=300s
extends SceneTree

# Several steps of the game can lie between two pictures. What the hook would take is looked for once for each picture,
# not in every step. A press still gets the look of its own step.
# PLANT --plant-every -> [1 steps: between two pictures nobody looks again], [2 steps: between two pictures nobody looks again], [3 steps: between two pictures nobody looks again], [4 steps: between two pictures nobody looks again]: (1) somebody asks in every step
# PLANT --plant-old -> [1 steps: a press gets the look of its own step], [2 steps: a press gets the look of its own step], [3 steps: a press gets the look of its own step], [4 steps: a press gets the look of its own step]: (2) the press takes the last picture's look

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const PICTURES := 90
const STEPS_EACH := [1, 2, 3, 4]
const PRESSES := 6


# Runs after the ball and everything else in a step, and before the picture.
class Probe extends Node:
	var game
	var waits := false
	var look := {}

	func _init() -> void:
		process_physics_priority = 1000

	func _physics_process(_delta: float) -> void:
		if waits:
			waits = false
			look = game.player.kit.view_aim


var _t := T.new("hook_look_once_test")
var _game
var _probe := Probe.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	while not _game.flow.hands_on() or not _game.player.kit.on(Augments.GRAPPLE):
		await physics_frame
	_probe.game = _game
	root.add_child(_probe)
	if T.plant_active("--plant-old"):
		_game.player.look_for_aim = Callable()
	if T.plant_active("--plant-every"):
		physics_frame.connect(func(): _game.player.aim_now())
	var before := Engine.physics_ticks_per_second
	for each: int in STEPS_EACH:
		Engine.physics_ticks_per_second = PICTURES * each
		await _press(each)
		await _roll(each)
	Engine.physics_ticks_per_second = before
	_probe.free()
	_game.free()
	quit(_t.verdict())


func _roll(each: int) -> void:
	var kit = _game.player.kit
	_game.player.source.hold = {"move": Vector2(0.0, -1.0)}
	_game.player.source.press = {"harpoon_released": true}
	await _steps(each * 4)
	_game.player.release_grapple()
	while kit.empty_age >= 0.0:
		await physics_frame
	await _steps(each * 4)
	var picture := Engine.get_process_frames()
	var last: Dictionary = kit.aim
	var between := 0
	var again := 0
	var pictures := 0
	var fresh := 0
	for i in each * 40:
		await physics_frame
		if Engine.get_process_frames() == picture:
			between += 1
			again += int(not is_same(kit.aim, last))
		else:
			pictures += 1
			fresh += int(not is_same(kit.aim, last))
		picture = Engine.get_process_frames()
		last = kit.aim
	_t.check("%d steps: the ride has the steps between two pictures it should have" % each, between >= pictures * (each - 1), "%d between, %d pictures" % [between, pictures])
	_t.check("%d steps: between two pictures nobody looks again" % each, again == 0, "%d of %d" % [again, between])
	_t.check("%d steps: each picture has its own look" % each, fresh == pictures, "%d of %d" % [fresh, pictures])


func _press(each: int) -> void:
	var player = _game.player
	var right := 0
	for i in PRESSES:
		player.source.press = {"harpoon_released": true}
		await _steps(each * 20 + i)
		player.release_grapple()
		await _steps(each * 6)
		await physics_frame
		var old: Dictionary = player.kit.aim
		player.source.press = {"harpoon_pressed": true}
		_probe.waits = true
		await physics_frame
		right += int(not is_same(_probe.look, old))
	_t.check("%d steps: a press gets the look of its own step" % each, right == PRESSES, "%d of %d" % [right, PRESSES])


func _steps(n: int) -> void:
	for i in n:
		await physics_frame
