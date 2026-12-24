# smoke: solo timeout=360s
extends SceneTree

# The gate crane answers a ball that comes by in three ways, each once, at 60, 90 and 120 Hz: a near miss (its
# signal `missed`, nothing lost), a graze too slow to be a blow (`grazed`, nothing lost) and a ram (counted and
# felt). Whatever hurts it is a blow: a graze is only a touch that takes nothing off its bar, open or shut. A blow
# is never held back: one just after a graze counts in full. The fastest the ball comes counts into an open one too.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SEED := 31
const RATES := [60, 90, 120]
# Flat ground with nothing on it, 45 m before and 25 m after, 6 m to each side.
const OPEN_AT := Vector2(210.0, 400.0)
const RUN_UP_M := 12.0
# Short enough that the second pass comes inside the quiet time after the first.
const AGAIN_RUN_UP_M := 5.0
const PARK_M := 40.0
const RAM_RUN_UP_M := 7.0
const PAST_M := 9.0
const MISS_GAP_M := 0.8
const MISS_MPS := 15.0
const GRAZE_MPS := 5.0
# Just over the ball's ram speed, and short of a good ram.
const RAM_MPS := 8.3
const HIT_MPS := 20.0
# What a swing on its hook throws the ball by at.
const FAST_MPS := 36.0

var _game
var _crane_node
var _missed := 0
var _grazed := 0
var _t := preload("res://tests/support/t.gd").new("crane_pass_test")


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
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for i in 3:
			await physics_frame
		await _miss(hz)
		await _graze(hz)
		await _slow_ram(hz, false)
		await _slow_ram(hz, true)
		await _hit(hz)
		await _graze_then_hit(hz)
		await _fast_into_open(hz)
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
	rogue.missed.connect(func(_where: Vector3, _speed: float, _gap: float): _missed += 1)
	rogue.grazed.connect(func(_where: Vector3, _speed: float): _grazed += 1)
	_crane_node = rogue
	for i in 2:
		await physics_frame
	_missed = 0
	_grazed = 0


# The ball runs past the crane along +Z, `aside` metres beside its middle.
func _ride(speed: float, aside: float, ticks: int = -1, run_up: float = RUN_UP_M) -> void:
	var from := _at() + Vector3(aside, 1.05, -run_up)
	_game.player.reset_to(from, Vector3.BACK * speed)
	_game.camera.snap(Vector3.BACK)
	var left := ticks if ticks >= 0 else int(4.0 * Engine.physics_ticks_per_second)
	while left > 0 and (ticks >= 0 or _game.player.ball_position().z < OPEN_AT.y + PAST_M):
		await _tick()
		left -= 1


func _tick() -> void:
	_crane_node.judge_afresh()
	_crane_node.watch_pass(1.0 / Engine.physics_ticks_per_second)
	await physics_frame


func _beside() -> float:
	return _crane_node.radius + Tuning.RADIUS + MISS_GAP_M


func _answers(hz: int, label: String, misses: int, grazes: int, rams: int, hp: float, hurt: bool = rams > 0) -> void:
	_t.check("%d Hz, %s: it answers %d miss, %d graze, %d blow (%d, %d, %d)" % [hz, label, misses, grazes, rams, _missed, _grazed, _crane_node.good_rams],
		_missed == misses and _grazed == grazes and _crane_node.good_rams == rams)
	_t.check("%d Hz, %s: it %s (%.0f of %.0f left)" % [hz, label, "is hurt" if hurt else "loses nothing", _crane_node.hp, hp],
		(_crane_node.hp < hp) == hurt)


func _miss(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	await _ride(MISS_MPS, _beside())
	_answers(hz, "a near miss", 1, 0, 0, hp)
	await _ride(MISS_MPS, _beside(), -1, AGAIN_RUN_UP_M)
	_answers(hz, "a second one straight after", 1, 0, 0, hp)
	_crane_node.free()


func _graze(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	await _ride(GRAZE_MPS, 1.0)
	_answers(hz, "a slow touch", 0, 1, 0, hp)
	_crane_node.free()


func _slow_ram(hz: int, open: bool) -> void:
	await _crane()
	if open:
		_crane_node.begin_act(_crane_node.Act.OPEN)
	var hp: float = _crane_node.hp
	await _ride(RAM_MPS, 1.0, -1, RAM_RUN_UP_M)
	_answers(hz, "%.1f m/s while it is %s" % [RAM_MPS, "open" if open else "shut"], 0, 0, 0, hp, true)
	_crane_node.free()


func _hit(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	await _ride(HIT_MPS, 1.0)
	_answers(hz, "a ram", 0, 0, 1, hp)
	_crane_node.free()


func _fast_into_open(hz: int) -> void:
	await _crane()
	_crane_node.begin_act(_crane_node.Act.OPEN)
	var hp: float = _crane_node.hp
	await _ride(FAST_MPS, 0.0)
	_answers(hz, "%.0f m/s while it is open" % FAST_MPS, 0, 0, 1, hp)
	_crane_node.free()


func _graze_then_hit(hz: int) -> void:
	await _crane()
	var hp: float = _crane_node.hp
	# Until the graze is answered, and 0.3 s on; then a short run-up, well inside the quiet time.
	var from := _at() + Vector3(1.0, 1.05, -RAM_RUN_UP_M)
	_game.player.reset_to(from, Vector3.BACK * GRAZE_MPS)
	_game.camera.snap(Vector3.BACK)
	var left := 4 * hz
	while _grazed == 0 and left > 0:
		await _tick()
		left -= 1
	for i in int(0.3 * hz):
		await _tick()
	await _ride(HIT_MPS, 1.0, -1, RAM_RUN_UP_M)
	_answers(hz, "a graze, then a ram just after", 0, 1, 1, hp)
	_crane_node.free()
