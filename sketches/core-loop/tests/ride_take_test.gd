extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# The way from a fallen boss into the next world is covered by the picture that covers the way between two parks.
# - It starts only when the win is over and its words are said, and one time only.
# - The next park comes under the full cover. Whoever goes to the title before that stays there.
# - The way to the last boss is covered too. A bot has no picture and goes on in the tick it always did.
# PLANT --plant-open-ride -> [under the full cover]
# PLANT --plant-talks-over -> [waits for the last word]

const Game := preload("res://src/game.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const T := preload("res://tests/support/t.gd")
const AFTER := {2: "park_pit", 4: "park_islands"}

var _t := T.new("ride_take_test")
var _game
var _talks := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	var flow = _game.flow
	_game.launch_straight()
	await process_frame
	flow.victory_waits = func() -> bool: return _talks and not T.plant_active("--plant-talks-over")
	flow.before_ride = Callable()
	for stage: int in AFTER:
		await _rides(stage)
	await _leaves()
	await _bot()
	await _last_boss()
	_game.free()
	quit(_t.verdict())


func _win(stage: int) -> void:
	var flow = _game.flow
	flow.enter_stage(stage, Vector3.ZERO, false)
	flow.enter_boss(Vector3.ZERO)
	await physics_frame
	_game.events.boss_defeated.emit()
	flow.end_play_out()
	await process_frame


func _rides(stage: int) -> void:
	var flow = _game.flow
	var take = _game.launch_take
	take.force_live = not T.plant_active("--plant-open-ride")
	var what := "after the boss of park %d" % stage
	_talks = true
	await _win(stage)
	_t.eq("%s: the win stands" % what, flow.state_name(), "victory")
	for i in ceili(flow.VICTORY_SECONDS * 1.5 * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("%s: the picture waits for the last word" % what, not take.busy() and _game.run.stage == stage)
	_talks = false
	var starts := 0
	var was := false
	var open := 0
	var covered := false
	for i in 400:
		await process_frame
		if take.busy() and not was:
			starts += 1
			_t.eq("%s: it shows the next park" % what, take.leads_to(), AFTER[stage])
		was = take.busy()
		if _game.run.stage != stage and not covered:
			covered = take.covering() and take.progress() >= 1.0
			open += int(not covered)
		if _game.run.stage != stage and not was:
			break
	_t.check("%s: the next park comes under the full cover" % what, covered and open == 0)
	_t.eq("%s: the picture comes one time" % what, starts, 1)
	_t.check("%s: the ball is the player's again" % what, flow.in_stage() and _game.run.stage == stage + 1 and not take.busy(), flow.state_name())


func _leaves() -> void:
	var take = _game.launch_take
	take.force_live = true
	await _win(2)
	while not take.busy() and _game.flow.state_name() == "victory" and _game.run.stage == 2:
		await process_frame
	_game.flow.show_title()
	for i in 120:
		await process_frame
	_t.check("to the title while the picture closes: it stays the title", _game.flow.state_name() == "title" and not take.busy(), _game.flow.state_name())


func _bot() -> void:
	var take = _game.launch_take
	take.force_live = false
	_game.launch_straight()
	await _win(2)
	_game.flow.physics_step(_game.flow.VICTORY_SECONDS)
	_t.check("a bot goes on at once, without a picture", _game.run.stage == 3 and not take.busy(), "stage %d" % _game.run.stage)


func _last_boss() -> void:
	var flow = _game.flow
	var take = _game.launch_take
	flow.enter_stage(6, Vector3.ZERO, false)
	await physics_frame
	take.force_live = not T.plant_active("--plant-open-ride")
	flow.unseal()
	_game.events.launched.emit(Vector3(0.0, 12.0, 30.0))
	_t.eq("the way to the last boss has its picture", take.leads_to(), "mind")
	var covered := false
	for i in 200:
		await process_frame
		if flow.state_name() == "boss":
			covered = take.phase == LaunchTake.HOLD and take.progress() >= 1.0
			break
	_t.check("the last boss comes under the full cover", covered, flow.state_name())
