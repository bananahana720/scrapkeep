# smoke: solo timeout=360s
extends SceneTree

# The gate crane gives way to a rolling ball and to nothing else that a ball does to it. At 60, 90 and 120 Hz,
# the running game and the real ball: a hook smash from 15 m bounces off it as it does off any heavy machine; a
# line hooked from inside it lands at once; a stomp from above still leaves upward; a sprint goes through and
# counts; a second ram straight after the first counts too.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SEED := 31
const RATES := [60, 90, 120]
const OPEN_AT := Vector2(230.0, 480.0)
const FROM_M := 15.0
const PARK_M := 40.0
const LANDS_S := 0.3

var _game
var _crane_node
var _smashes := 0
var _rebounds := 0
var _t := preload("res://tests/support/t.gd").new("crane_smash_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.ctx.calm = true
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	_game.player.events.harpoon_smashed.connect(func(body, _where, _speed): _smashes += int(body == _crane_node))
	_game.player.events.enemy_rebounded.connect(func(body, _speed): _rebounds += int(body == _crane_node))
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for i in 3:
			await physics_frame
		await _smash_from_far(hz)
		await _smash_from_inside(hz)
		await _stomp(hz)
		await _sprint(hz)
		await _twice(hz)
	Engine.physics_ticks_per_second = usual
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _at() -> Vector3:
	return _game.ctx.terrain.drop_point(OPEN_AT.x, OPEN_AT.y, 0.0)


# Put down with the ball far off: the tick that moves it here sweeps its parts round at a great speed.
func _crane() -> void:
	_game.player.reset_to(_at() + Vector3(0.0, 1.05, -PARK_M), Vector3.ZERO)
	var rogue = _game.ctx.spawner.spawn_enemy("rogue_crane", _at() + Vector3.UP * 4.0)
	rogue.set_physics_process(false)
	rogue.meet(1)
	rogue.global_position = _at() + Vector3.UP * (rogue.half_height + 0.05)
	# The box on its hook hangs off to the side the ball does not come by.
	rogue.rotation.y = PI * 0.5
	_crane_node = rogue
	for i in 2:
		await physics_frame
	_smashes = 0
	_rebounds = 0
	_game.player.source.hold = {}


func _done() -> void:
	_game.player.reset_to(_at() + Vector3(0.0, 1.05, -PARK_M), Vector3.ZERO)
	await physics_frame
	_crane_node.free()


func _tick() -> void:
	_crane_node.judge_afresh()
	await physics_frame


# How far the ball is beyond the crane's middle, along +Z.
func _along() -> float:
	return _game.player.ball_position().z - _crane_node.global_position.z


func _place(back: float, speed: float) -> void:
	_game.player.reset_to(_at() + Vector3(0.0, 1.05, -back), Vector3.BACK * speed)
	_game.camera.snap(Vector3.BACK)


func _hook_and_smash() -> void:
	_game.player.grapple_to(_crane_node.global_position, Vector3.FORWARD, _crane_node)
	_game.player.source.hold = {"harpoon_held": true, "winch_held": true}
	await _tick()
	_game.player.source.hold = {}


func _smash_from_far(hz: int) -> void:
	await _crane()
	_place(FROM_M, 0.0)
	for i in 5:
		await _tick()
	var hp: float = _crane_node.hp
	await _hook_and_smash()
	var ticks := 0
	while _smashes == 0 and ticks < hz * 3:
		await _tick()
		ticks += 1
	var beyond := -INF
	for i in int(0.4 * hz):
		await _tick()
		beyond = maxf(beyond, _along())
	_t.check("%d Hz, a hook smash from %.0f m: it lands once and hurts (%d, %.0f of %.0f left)" % [hz, FROM_M, _smashes, _crane_node.hp, hp], _smashes == 1 and _crane_node.hp < hp)
	_t.check("%d Hz, the smash bounces off as before (%d rebounds, %.1f m past its middle at most)" % [hz, _rebounds, beyond], _rebounds == 1 and beyond < _crane_node.radius)
	await _done()


func _smash_from_inside(hz: int) -> void:
	await _crane()
	_place(8.0, 5.0)
	var ticks := 0
	while ticks < hz * 4 and not (_along() > -_crane_node.radius and _game.player.exceptions.releasing(_crane_node)):
		await _tick()
		ticks += 1
	_t.check("%d Hz, (control) a slow ball gets inside it (%.1f m from its middle)" % [hz, -_along()], _game.player.exceptions.releasing(_crane_node))
	_smashes = 0
	await _hook_and_smash()
	var after := 1.0 / hz
	while _smashes == 0 and after < LANDS_S:
		await _tick()
		after += 1.0 / hz
	for i in int(0.6 * hz):
		await _tick()
	_t.check("%d Hz, hooked from inside: the smash lands within %.1f s, once (%d after %.2f s)" % [hz, LANDS_S, _smashes, after], _smashes == 1 and after <= LANDS_S)
	await _done()


func _stomp(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	_game.player.reset_to(_at() + Vector3.UP * (_crane_node.half_height * 2.0 + 3.0), Vector3.DOWN * 14.0)
	var ticks := 0
	while _crane_node.hp >= hp and ticks < hz * 2:
		await _tick()
		ticks += 1
	for i in 2:
		await _tick()
	var up: float = _game.player.body().linear_velocity.y
	_t.check("%d Hz, a stomp from above hurts and leaves upward (%.0f of %.0f left, %.1f m/s up)" % [hz, _crane_node.hp, hp, up], _crane_node.hp < hp and up > 0.0)
	await _done()


func _sprint(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	_place(12.0, 20.0)
	_game.player.kit.sprint_left = 99.0
	var ticks := 0
	while _along() < 9.0 and ticks < hz * 2:
		await _tick()
		ticks += 1
	var speed: float = _game.player.planar_velocity().length()
	_t.check("%d Hz, a sprint goes through and counts (%.1f m past, %.1f m/s, %.0f of %.0f left)" % [hz, _along(), speed, _crane_node.hp, hp], _along() >= 9.0 and speed >= 16.0 and _crane_node.hp < hp)
	_game.player.kit.sprint_left = 0.0
	await _done()


func _twice(hz: int) -> void:
	await _crane()
	var left: Array[float] = [_crane_node.hp]
	for pass_of in 2:
		_place(10.0, 20.0)
		var ticks := 0
		while _along() < 8.0 and ticks < hz * 2:
			await _tick()
			ticks += 1
		left.append(_crane_node.hp)
	_t.check("%d Hz, a second ram straight after the first counts (%.0f, %.0f, %.0f left, %d good)" % [hz, left[0], left[1], left[2], _crane_node.good_rams], left[1] < left[0] and left[2] < left[1] and _crane_node.good_rams == 2)
	await _done()
