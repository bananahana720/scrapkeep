# smoke: solo fixed-fps=60 timeout=600s
extends SceneTree

# Once the Warden has fallen, the river comes for a ball whose player touches no key. While a piece hangs within that
# ball's reach its time rests: whoever stops at the stall reads it for as long as they like. Out of reach the time runs
# on from where it was, and the river still comes. A pickup that has begun is not broken off by a piece it passes.
# `--rate=60` plays at one tick rate only.
# PLANT --plant-no-rest -> [the ball still lies at the stall long after the river's time], [the river has not come for it]
# PLANT --plant-no-river -> [out of reach the river comes for it after all]
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
# The river's own time is 20 s.
const READS_S := 30.0
const COMES_S := 24.0
const BEFORE_STALL_M := 4.0
const LAY_STILL_M := 3.0
const FETCHED_M := 6.0

var t := T.new("river_waits_at_the_stall_test")
var game: Game
var flow: Flow
var run: RunState
var ground: Terrain
var racks: HookRacks
var source := Intent.Scripted.new()


func _initialize() -> void:
	if t.refused:
		return
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	var rates := RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			rates = [int(arg.trim_prefix("--rate="))]
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		_open()
		await _rests(hz)
		game.free()
	quit(t.verdict())


func _open() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = source
	flow = game.flow
	flow.press_start()
	flow.choose_class(1)
	run = game.run
	ground = game.ctx.terrain
	racks = game.build.racks


func _check(what: String, good: bool, note := "") -> void:
	var _passed := t.check(what, good, note)


func _rests(hz: int) -> void:
	print("RATE ", hz)
	await _wait(hz, 0.5)
	# While the first pick still hangs there the stall sells nothing.
	if run.start_pick_pending():
		_check("the first pick is taken", run.take_hung_gift(run.start_pick_options()[0]))
	await _wait(hz, 2.0)
	flow.unseal()
	await _wait(hz, DamRide.STILL + 3.0)
	for foe in get_nodes_in_group("enemy"):
		foe.queue_free()
	var ball: PlayerBall = game.player
	# A stall is put up when the ball comes near.
	var spot := _nearest([""])
	ball.reset_to(ground.drop_point(spot.x, spot.z - 20.0, ball.tuning.RADIUS + 0.05))
	await _wait(hz, 3.0)
	var stall := _nearest(["part"])
	var at: Vector3 = ground.drop_point(stall.x, stall.z - BEFORE_STALL_M, ball.tuning.RADIUS + 0.05)
	ball.reset_to(at)
	await _wait(hz, 1.0)
	var lay := ball.shown_position()
	var reached := 0
	var ticks := roundi(READS_S * hz)
	for i in ticks:
		if T.plant_active("--plant-no-rest"):
			for rack: HookRacks.Rack in racks.racks:
				for hook: HookRacks.Hook in rack.hooks:
					hook.spent = true
		reached += int(racks.in_reach())
		await physics_frame
	_check("the ball lies at the stall", reached > 0 or T.plant_active("--plant-no-rest"), "%d of %d ticks in reach" % [reached, ticks])
	var moved := ball.shown_position().distance_to(lay)
	_check("the ball still lies at the stall long after the river's time", moved < LAY_STILL_M, "%.1f m" % moved)
	_check("the river has not come for it", flow.state_name() == "gates" and run.stage == 1, flow.state_name())
	if run.stage != 1:
		return
	# Nothing hangs here, and no key is touched.
	ball.reset_to(ground.drop_point(0.0, 480.0, ball.tuning.RADIUS + 0.05))
	await _wait(hz, 1.0)
	lay = ball.shown_position()
	var fetched := false
	for i in roundi(COMES_S * hz):
		if T.plant_active("--plant-no-river"):
			ball.reset_to(lay)
		await physics_frame
		if run.stage != 1 or ball.shown_position().distance_to(lay) > FETCHED_M:
			fetched = true
			break
	_check("out of reach the river comes for it after all", fetched, "%.1f m" % ball.shown_position().distance_to(lay))


func _nearest(kinds: Array[String]) -> Vector3:
	var gates: Vector3 = game.build.gates.offers[0]["at"]
	var best := Vector3.INF
	for ware: Dictionary in racks.wares():
		var at: Vector3 = ware["at"]
		if ware["kind"] in kinds and (best == Vector3.INF or at.distance_to(gates) < best.distance_to(gates)):
			best = at
	return best


func _wait(hz: int, seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame
