extends SceneTree

# One thing at a time in a park with a machine that runs off (runner.gd), in the real parks.
# (a) it does not start in the first ten seconds, in a named fight, while a card, a shop or a choice is up, also in an
#     exchange of blows, or while the rival is there; an ordinary exchange of blows does not keep it,
#     nor does a ride on a cable;
# (b) the park's rival waits while it is chased, and comes when the ball rolls on; it leaves the machine the first turn, for ten
#     seconds at most;
# (c) when the Warden wakes it drives off in view, and is gone soon after;
# (d) a ball that never turns after it loses nothing: it stays at its own pace and nothing is taken or given.
# (e) won in the middle of an exchange of blows it brings no card up that the same place does not bring up without it.
# Planted: a machine that says nobody chases it lets the rival come at once.
# smoke: solo timeout=600s fixed-fps=60

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Runner := preload("res://src/world/runner.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")

const NEAR_M := 30.0
const EXCHANGE_S := 6.0

var _t := preload("res://tests/support/t.gd").new("runner_calm_test")
var _game
var _card := false


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.screen_busy.add_source(func(): return _card)
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage in range(1, ParkDefs.COUNT + 1):
		for row: Dictionary in RunnerRows.of(String(ParkDefs.DEFS[stage - 1].get("map", ""))):
			await _without(row, stage)
			await _starts(row, stage)
			await _rides(row, stage)
			await _rival(row, stage)
			await _first(row, stage)
			await _warden(row, stage)
	_t.check("machines were met", _t.checks > 0)
	_game.free()
	quit(_t.verdict())


func _enter(row: Dictionary, stage: int) -> Runner:
	_game.ctx.calm = true
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await physics_frame
	return _game.world.get_node("Runner_" + String(row.id))


func _ticks(seconds: float) -> int:
	return int(seconds * Engine.physics_ticks_per_second)


# The ball lies beside the machine for so long.
func _beside(runner: Runner, seconds: float) -> void:
	for i in _ticks(seconds):
		_hold(runner.global_position)
		await physics_frame


func _hold(machine: Vector3) -> void:
	var at := machine + Vector3(0, 0, -NEAR_M)
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05))


# The same place in an exchange of blows, but no machine: the welcome to a new world and the first sight of the Warden come
# up here for every ball, once in a run. Whatever comes up after this is the machine's doing.
func _without(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	var foe := MachineNear.stand(_game)
	foe.fight(true)
	var cards := []
	for i in _ticks(EXCHANGE_S * 2.0):
		_game.player.reset_to(runner.global_position + Vector3.UP)
		await physics_frame
		var card: String = _game.ctx.screen_busy.showing()
		if card != "" and not cards.has(card):
			cards.append(card)
	print("  %s: without the machine this place brings up %s" % [row.id, cards])
	foe.free()
	_game.ctx.screen_busy.fight_over()


func _starts(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	await _beside(runner, Runner.PARK_S - 1.0)
	_t.eq("%s stands for the first ten seconds" % row.id, runner.state, Runner.STANDING)
	var busy = _game.ctx.screen_busy
	_game.events.fight_phase_changed.emit("test_fight", 2, 3)
	await _beside(runner, 3.0)
	_t.eq("%s stands while there is a fight" % row.id, [runner.state, busy.named_fight()], [Runner.STANDING, true])
	busy.fight_over()
	var foe := MachineNear.stand(_game)
	foe.fight(true)
	_card = true
	await _beside(runner, 1.0)
	_t.eq("%s stands while a card is open in an exchange of blows" % row.id, [runner.state, busy.fighting(), busy.named_fight()], [Runner.STANDING, true, false])
	foe.free()
	busy.fight_over()
	await _beside(runner, 1.0)
	_t.eq("%s stands while a card is open" % row.id, [runner.state, busy.busy()], [Runner.STANDING, true])
	_card = false
	await _exchange(row, runner)


func _rides(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	_game.ctx.carry.ride("test_line", true)
	await _beside(runner, Runner.PARK_S + 1.0)
	_t.eq("%s runs from a ball on a cable" % row.id, [runner.state, _game.ctx.screen_busy.riding()], [Runner.RUNNING, true])
	_game.ctx.carry.ride("test_line", false)


# An ordinary machine strikes at the ball all the time; the ball rams the other one three times.
func _exchange(row: Dictionary, runner: Runner) -> void:
	var busy = _game.ctx.screen_busy
	var foe := MachineNear.stand(_game)
	foe.fight(true)
	await _beside(runner, 1.0)
	_t.eq("%s runs although an ordinary machine strikes" % row.id, [runner.state, busy.fighting(), busy.named_fight()], [Runner.RUNNING, true, false])
	var parts: int = _game.run.parts.size()
	var up := {busy.showing(): true}
	var news := []
	for i in _ticks(EXCHANGE_S):
		_game.player.reset_to(runner.global_position + Vector3.UP if runner.rams < Runner.RAMS else _game.player.shown_position())
		await physics_frame
		var card: String = busy.showing()
		if card == "" or up.has(card):
			continue
		up[card] = true
		news.append(card)
	_t.eq("%s is won in an exchange of blows" % row.id, [runner.rams, _game.run.parts.size(), busy.fighting()], [Runner.RAMS, parts + 1, true])
	_t.eq("%s brings no card up in it" % row.id, news, [])
	foe.free()
	busy.fight_over()


# The rival's own place is taken from its plan; the machine passes it with the ball close behind.
func _rival(row: Dictionary, stage: int) -> void:
	for chased: bool in [true, false]:
		var runner := await _enter(row, stage)
		var plan: Dictionary = _game.world.rogue_plan
		if not _t.check("%s has a rival in its park" % row.id, not plan.is_empty()):
			return
		_game.run.stage_time = Runner.PARK_S
		runner.set_off(0.0)
		runner.pace = [0.0, 0.0, 0.0]
		var place := _game.ctx.terrain.drop_point(plan.at.x, plan.at.y, 1.05) as Vector3
		runner.global_position = place
		if not chased:
			runner.state = Runner.GONE
			runner.process_mode = Node.PROCESS_MODE_DISABLED
		_game.ctx.calm = false
		for i in _ticks(Runner.DECIDE_S + 1.0):
			_game.player.reset_to(place + Vector3(0, 0, -NEAR_M))
			runner.global_position = place
			await physics_frame
		if not chased:
			_t.check("planted: %s says nobody chases it, and the rival comes" % row.id, _game.world.rogue != null)
			return
		runner.global_position = place
		_t.check("%s is chased and the rival waits" % row.id, runner.chased() and _game.world.rogue == null)
		for i in _ticks(1.0):
			_game.player.reset_to(place + Vector3(0, 0, -(Runner.CHASED_M + 5.0)))
			runner.global_position = place
			await physics_frame
		runner.global_position = place
		_t.check("%s is left behind and the rival comes" % row.id, not runner.chased() and _game.world.rogue != null)


# The machine stands out of the ball's sight and the ball lies at the rival's place: the rival waits, but not for ever.
func _first(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	var plan: Dictionary = _game.world.rogue_plan
	var place := _game.ctx.terrain.drop_point(plan.at.x, plan.at.y, 1.05) as Vector3
	runner.global_position = place + Vector3(0, -40, 20)
	_card = true
	_game.ctx.calm = false
	for i in _ticks(Runner.FIRST_S - 1.0):
		_game.player.reset_to(place)
		await physics_frame
	_t.eq("%s has not run yet and the rival waits" % row.id, [runner.state, _game.world.rogue], [Runner.STANDING, null])
	for i in _ticks(2.0):
		_game.player.reset_to(place)
		await physics_frame
	_card = false
	_t.check("%s was not found and the rival comes" % row.id, _game.world.rogue != null)


func _warden(row: Dictionary, stage: int) -> void:
	var runner := await _enter(row, stage)
	_game.run.stage_time = Runner.PARK_S
	await _beside(runner, 1.0)
	var parts: Array = _game.run.parts.duplicate()
	_game.flow.begin_fight()
	await physics_frame
	_t.eq("%s drives off when the Warden wakes" % row.id, [runner.state, runner.visible], [Runner.LEAVING, true])
	var from := runner.global_position
	for i in _ticks(1.0):
		await physics_frame
	_t.check("%s is seen to go" % row.id, runner.visible and runner.global_position.distance_to(from) > Runner.AWAY_MPS * 0.5)
	for i in _ticks(Runner.AWAY_MOST_S):
		await physics_frame
	_t.eq("%s is gone soon after, with its part" % row.id, [runner.state, _game.run.parts], [Runner.GONE, parts])
