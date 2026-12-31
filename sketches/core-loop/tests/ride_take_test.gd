extends SceneTree
# guards: src/presentation/launch_take.gd _process _rested
# guards: src/core/flow.gd _play_ride_take
# smoke: fixed-fps=60 timeout=300s
# The way from a fallen boss into the next world is covered by the picture that covers the way between two parks.
# - It starts only when the win is over and its words are said, and one time only.
# - It closes over the last moment of the win, so the next park comes when it would come without it.
# - World 1's win says SHIFT COMPLETE in the hall it was won in, before the picture comes.
# - The next park comes under the full cover. Whoever goes to the title before that stays there.
# - The way to the last boss is covered too. A bot has no picture and goes on in the tick it always did.
# PLANT --plant-open-ride -> [after the boss of park 2: the next park comes under the full cover], [the last boss comes under the full cover]
# PLANT --plant-late-picture -> [the next park comes no later for the picture]
# PLANT --plant-talks-over -> [after the boss of park 2: the picture waits for the last word]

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
	await _says_it()
	flow.victory_waits = func() -> bool: return _talks and not T.plant_active("--plant-talks-over")
	flow.before_ride = Callable()
	for stage: int in AFTER:
		await _rides(stage)
	await _keeps_time()
	await _leaves()
	await _bot()
	await _last_boss()
	_game.free()
	quit(_t.verdict())


# The words of the win as the player gets them: nothing here stands in for them.
func _says_it() -> void:
	var flow = _game.flow
	var take = _game.launch_take
	var player = _game.presentation.flourish
	take.force_live = true
	await _win(2)
	var said := false
	var hung_over := false
	for i in 1500:
		await process_frame
		var stamps: Array = player.live_nodes().filter(func(node: Node) -> bool:
			return String(node.get_meta("flourish_kind", "")) == "stamp" and node is Control and node.is_visible_in_tree())
		said = said or player.id == "spillway_clear" and not stamps.is_empty() and flow.state_name() == "victory" and _game.run.stage == 2 and not take.busy()
		hung_over = hung_over or _game.run.stage != 2 and not stamps.is_empty()
		if _game.run.stage != 2 and not take.busy():
			break
	_t.check("World 1's win says SHIFT COMPLETE before the picture comes", said, "last %s in %s" % [player.id, flow.state_name()])
	_t.check("and it does not hang over World 2", _game.run.stage == 3 and not hung_over)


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
	var ticks := [0]
	var count := func() -> void: ticks[0] += 1
	physics_frame.connect(count)
	var changed := 0
	for i in 400:
		await process_frame
		if take.busy() and not was:
			starts += 1
			_t.eq("%s: it shows the next park" % what, take.leads_to(), AFTER[stage])
		was = take.busy()
		if _game.run.stage != stage and not covered:
			changed = ticks[0]
			covered = take.covering() and take.progress() >= 1.0
			open += int(not covered)
		if _game.run.stage != stage and not was:
			break
	physics_frame.disconnect(count)
	_t.check("%s: the next park comes under the full cover" % what, covered and open == 0)
	_t.check("%s: and soon after the last word" % what, changed <= ceili((flow.RIDE_LATE + 0.05) * Engine.physics_ticks_per_second), "%d ticks" % changed)
	_t.eq("%s: the picture comes one time" % what, starts, 1)
	_t.check("%s: the ball is the player's again" % what, flow.in_stage() and _game.run.stage == stage + 1 and not take.busy(), flow.state_name())


# A win that is told in its own time: the picture closes over the end of that time and adds nothing to it.
func _keeps_time() -> void:
	var flow = _game.flow
	var take = _game.launch_take
	take.force_live = true
	flow.victory_plan = Callable()
	flow.enter_stage(2, Vector3.ZERO, false)
	flow.enter_boss(Vector3.ZERO)
	await physics_frame
	var ticks := [0]
	var count := func() -> void: ticks[0] += 1
	_game.events.boss_defeated.emit()
	physics_frame.connect(count)
	var long: float = flow.VICTORY_SECONDS
	flow.victory_waits = func() -> bool: return T.plant_active("--plant-late-picture") and ticks[0] < long * Engine.physics_ticks_per_second
	var began := -1
	while _game.run.stage == 2 and ticks[0] < 20 * Engine.physics_ticks_per_second:
		if take.busy() and began < 0:
			began = ticks[0]
		await process_frame
	physics_frame.disconnect(count)
	var second := float(Engine.physics_ticks_per_second)
	_t.check("the picture leaves the win its moment", began / second > long - flow.RIDE_FLIGHT - 0.05, "%.2f of %.2f s" % [began / second, long])
	_t.check("the next park comes no later for the picture", ticks[0] / second < long + 0.05, "%.2f of %.2f s" % [ticks[0] / second, long])
	while take.busy():
		await process_frame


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
