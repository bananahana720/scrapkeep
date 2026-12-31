extends SceneTree
# guards: src/movement/player_ball.gd end_smash
# guards: src/world/world.gd _lay_heat _roll_great_ball

# A smash ends when something else takes the ball over. A launcher's ring, the steam of a kiln pan and the big move each
# throw the ball in the real game, once rolling free and once with the smash key held on the way down: both arrive.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Augments := preload("res://src/movement/augments.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const KILNS := "park_kilns"
const PAN := Vector2(0.0, -384.0)
const RING := "pool_geyser"
const SHELF := Vector2(-45.0, 6.0)
const SMASH := {"brake_held": true}

var _t := T.new("thrown_mid_smash_test")
var _g
var _source := Intent.Scripted.new()
var _steam := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	ParkDefs.reset(ParkDefs.PARKS, true)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	await _ticks(40)
	_g.run.set_max_hp(99999.0)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _launcher(hz)
		await _big_move(hz)
	_g.flow.enter_stage(ParkDefs.ALL.filter(func(row): return row.map == KILNS)[0].stage, Vector3.ZERO, false)
	Engine.physics_ticks_per_second = 60
	await _ticks(120)
	_g.world.heat_works.thrown.connect(func(_at, _heat, _v): _steam += 1)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pan(hz)
	ParkDefs.reset()
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _g.ctx.terrain.height(at.x, at.y) + 1.0, at.y)


func _place(at: Vector3) -> void:
	_source.hold = {}
	_g.player.reset_to(at)
	await _ticks(2)


func _launcher(hz: int) -> void:
	var stage: int = _g.flow.stage()
	var rings: Array = _g.world.contraptions[stage].launchers.filter(func(l): return l.spec["id"] == RING)
	_t.check("the park has the launcher", not rings.is_empty())
	if rings.is_empty():
		return
	var mouth: Vector3 = rings[0].mouth
	var missed := {}
	for held: Dictionary in [{}, SMASH]:
		while _g.world.ride != null or rings[0].cycle.phase != SteamCycle.READY:
			await physics_frame
		await _place(mouth + Vector3.UP * 9.0)
		_source.hold = held
		var target := Vector3.INF
		for i in 3 * hz:
			await physics_frame
			if _g.world.ride != null:
				target = _g.world.ride.target
				break
		_t.check("%d Hz: the ring takes the ball" % hz, target != Vector3.INF)
		while _g.world.ride != null:
			await physics_frame
		missed[held.size()] = _g.player.ball_position().distance_to(target)
	_t.check("%d Hz: a launcher throws a smashing ball all the way" % hz, missed[1] < missed[0] + 1.0,
		"%.1f m short, %.1f m without the smash" % [missed[1], missed[0]])


func _big_move(hz: int) -> void:
	var ult = _g.combat.ultimate
	for up: float in [6.0, 10.0, 16.0, 24.0]:
		var missed := {}
		for held: Dictionary in [{}, SMASH]:
			while ult.phase() != "idle":
				await physics_frame
			ult.meter.locked = false
			ult.meter.refund(ult.meter.CAP)
			await _place(_ground(SHELF) + Vector3.UP * up)
			_source.hold = held
			await _ticks(3)
			var to := _ground(SHELF + Vector2(20.0, 0.0))
			var from: Vector3 = _g.player.ball_position() + Vector3.UP * 2.0
			ult.press({"origin": from, "forward": (to - from).normalized(), "harpoon": {"state": Augments.AIM_NONE}})
			to = ult.last_plan["to"]
			while ult.phase() in ["windup", "flight"]:
				await physics_frame
			missed[held.size()] = _g.player.ball_position().distance_to(to)
		_t.check("%d Hz: the big move lands where it was aimed from %d m up" % [hz, up], missed[1] < missed[0] + 1.5,
			"%.1f m off, %.1f m without the smash" % [missed[1], missed[0]])


func _pan(hz: int) -> void:
	var high := {}
	for held: Dictionary in [{}, SMASH]:
		await _ticks(hz)
		var from := _ground(PAN)
		await _place(from + Vector3.UP * 12.0)
		_g.world.heat_works.glow.value = 1.0
		_steam = 0
		_source.hold = held
		high[held.size()] = 0.0
		for i in 4 * hz:
			await physics_frame
			if _steam > 0:
				high[held.size()] = maxf(high[held.size()], _g.player.ball_position().y - from.y)
		_t.check("%d Hz: the pan throws the ball" % hz, _steam > 0)
	_t.check("%d Hz: steam lifts a smashing ball higher than a falling one" % hz, high[1] > high[0],
		"%.1f m, %.1f m without the smash" % [high[1], high[0]])
