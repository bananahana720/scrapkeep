# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/boom_tender.gd _wants_attack
# guards: src/combat/counter.gd _wants_attack
# guards: src/combat/lobber.gd _step_attack

# In a big crowd a new machine starts in the middle rank, which is moved without a physics sweep. A lobber that came
# in like that never counted as standing on the floor: it stood there in full view and did not fire a single shot.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# So many are nearer to the ball that the lobbers are in the middle rank, and so many farther off that it is a crowd.
const NEARER := 27
const FARTHER := 14
const WAIT_S := 25.0

const RATES := [60, 90, 120]

var _t := T.new("crowd_lobber_fires_test")
var _game
var _ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _at(turn: float, out: float) -> Vector3:
	return _game.ctx.terrain.drop_point(_ball.x + cos(turn) * out, _ball.z + sin(turn) * out, 2.1)


func _lobber(turn: float, out: float) -> Node3D:
	var unit = _game.combat.spawn_enemy("lobber", _at(turn, out))
	unit.hp = 1000000.0
	return unit


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	var beacon: Vector3 = _game.flow.beacon.global_position
	_ball = _game.ctx.terrain.drop_point(beacon.x, beacon.z - 125.0, 1.05)
	await _frames(6)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var landed = _lobber(PI * 1.5, 18.0)
	await _frames(30)
	# The crowd stands round the ball and attacks nobody.
	for i in NEARER:
		var mate = _game.combat.spawn_enemy("chaser", _at(TAU * i / NEARER, 9.0))
		mate.hp = 1000000.0
		mate.set_meta("clocked_out_until", 1 << 40)
	for i in FARTHER:
		_lobber(TAU * i / FARTHER, 58.0)
	await _frames(2)
	var late = _lobber(PI * 1.4, 18.0)
	var ranks := {}
	for tick in int(WAIT_S * Engine.physics_ticks_per_second):
		await _frames(1)
		ranks[late.lod_tier] = int(ranks.get(late.lod_tier, 0)) + 1
	_t.check(rate + "the late lobber stood in the middle rank", int(ranks.get(1, 0)) > int(ranks.get(0, 0)) + int(ranks.get(2, 0)), str(ranks))
	_t.check(rate + "the lobber that was there before the crowd fires", landed.shots > 0, "%d shots" % landed.shots)
	_t.check(rate + "so does the one that came into the crowd", late.shots > 0, "%d shots" % late.shots)
