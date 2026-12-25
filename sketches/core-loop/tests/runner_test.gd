extends SceneTree

# The machine that runs off (runner.gd) in the real parks, with the real ball, at 60, 90 and 120 Hz.
# (a) it stands until the ball is in sight, then runs its road at its own pace, whatever the ball does;
# (b) a ball that keeps to 25 m/s rams it three times and ends the chase; the first ram pays scrap, the second a panel;
# (c) missed, it turns round at the end of its road and comes back over the level part of it, for as long as it takes;
# (d) the ball keeps its speed: at 14, 25 and 40 m/s it rolls through the machine exactly as it rolls without it;
# (e) beaten, it drives off and is gone;
# (f) a player who only rolls, and never boosts, gets the first ram.
# Planted: given a body it does change the ball's speed; at 30 m/s nobody catches it, at 16 m/s nobody who only rolls.
# smoke: solo timeout=900s

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Runner := preload("res://src/world/runner.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")
const RunnerChase := preload("res://tests/support/runner_chase.gd")

const RATES := [60, 90, 120]
const CHASE_MPS := 25.0
const CHASE_S := 90.0
const ROLL_MPS := 14.0
const ROLL_S := 45.0
# Nobody waits beside the road: so far back along the way in, at the first place this clear of it.
const WAITS := [-25.0, -90.0]
const CLEAR_M := 20.0
const SPEEDS := [14.0, 25.0, 40.0]
# How far behind the machine the ball starts to roll at it, and for how long it is watched.
const BEHIND_M := 14.0
const THROUGH_S := 1.5
const SAME_MPS := 0.05
const TOO_FAST := 30.0
const OLD_PACE := 16.0
const PLANT_AHEAD_M := 30.0
# Before it turns round at the end of its road and comes back at the ball.
const PLANT_S := 8.0

var _t := preload("res://tests/support/t.gd").new("runner_test")
var _game
var _rider: RunnerChase
var _panels := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_rider = RunnerChase.new(_game)
	_game.events.panel_gained.connect(func(_id: String, _count: int, _at: Vector3, _jackpot: bool): _panels += 1)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	_game.ctx.calm = true
	var hz := Engine.physics_ticks_per_second
	for stage in range(1, ParkDefs.COUNT + 1):
		var map = _game.ctx.terrain.map_for(stage)
		if map == null or not "park" in map:
			continue
		for row: Dictionary in RunnerRows.of(String(map.park.map)):
			for rate: int in RATES:
				Engine.physics_ticks_per_second = rate
				await _chased(row, stage, rate)
				await _rolled(row, stage, rate)
				await _missed(row, stage, rate)
				await _untouched(row, stage, rate)
			Engine.physics_ticks_per_second = RATES[0]
			await _planted(row, stage)
	Engine.physics_ticks_per_second = hz
	_game.free()
	quit(_t.verdict())


func _enter(row: Dictionary, stage: int) -> Runner:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	# The throw into the park has to be over, or it takes the ball along.
	await _ticks(Engine.physics_ticks_per_second)
	_game.run.stage_time = Runner.PARK_S
	return _game.world.get_node("Runner_" + String(row.id))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# In sight of the machine and off its road, where the main way comes in.
func _come(row: Dictionary) -> void:
	var road := RunnerRows.road(row)
	_rider.place(road[1] + Vector2(0, -40), road[1], CHASE_MPS)


func _chased(row: Dictionary, stage: int, rate: int) -> void:
	var label := "%s at %d Hz" % [row.id, rate]
	var runner := await _enter(row, stage)
	_t.eq(label + " stands while nobody is near", runner.state, Runner.STANDING)
	var scrap: int = _game.run.scrap
	_come(row)
	await _ticks(3)
	_t.eq(label + " runs when the ball comes in sight", runner.state, Runner.RUNNING)
	var won := await _rider.chase(runner, RunnerRows.road(row), CHASE_MPS, CHASE_S, func(): return runner.rams >= 1)
	var first := _rider.seconds
	_t.check(label + " is rammed once", won, "%.1f s" % first)
	_t.check(label + " pays scrap for it", _game.run.scrap >= scrap + Runner.SCRAP, "%d, then %d" % [scrap, _game.run.scrap])
	# The panel drops where the ball is, so the ball has it in the same moment.
	var had := [0]
	won = await _rider.chase(runner, RunnerRows.road(row), CHASE_MPS, CHASE_S, func():
		if runner.rams < 2:
			had[0] = _panels
		return runner.rams >= 2)
	var second := _rider.seconds
	await _ticks(3)
	_t.check(label + " pays a panel at the second", won and _panels == had[0] + 1, "%d, then %d" % [had[0], _panels])
	won = await _rider.chase(runner, RunnerRows.road(row), CHASE_MPS, CHASE_S, func(): return runner.rams >= 3)
	_t.check(label + " is beaten by the third", won and runner.state == Runner.LEAVING)
	print("  %s: from its start to the win %.1f s (%.1f, %.1f, %.1f), at %s" % [label, first + second + _rider.seconds, first, second, _rider.seconds,
		runner.global_position.snapped(Vector3.ONE)])
	await _ticks(int(rate * (Runner.AWAY_MOST_S + 0.5)))
	_t.check(label + " is gone after that", runner.state == Runner.GONE and not runner.visible)


func _rolled(row: Dictionary, stage: int, rate: int) -> void:
	var runner := await _enter(row, stage)
	var road := RunnerRows.road(row)
	_rider.place(road[1] + Vector2(0, -40), road[1], ROLL_MPS)
	_rider.boosts = false
	var won := await _rider.chase(runner, road, ROLL_MPS, ROLL_S, func(): return runner.rams >= 1)
	_rider.boosts = true
	_t.check("%s is rammed once by a ball that never boosts, at %d Hz" % [row.id, rate], won, "%.1f s" % _rider.seconds)
	print("  %s rammed by a ball that only rolls after %.1f s at %d Hz" % [row.id, _rider.seconds, rate])


# Nobody follows it. Its place on the road is asked for, not what the code thinks its place is.
func _missed(row: Dictionary, stage: int, rate: int) -> void:
	var label := "%s, missed, at %d Hz" % [row.id, rate]
	var road := RunnerRows.road(row)
	var route := preload("res://src/world/route.gd").new(road)
	var runner := await _enter(row, stage)
	_come(row)
	await _ticks(3)
	var wait: Vector2 = WAITS.map(func(back: float): return road[1] + Vector2(0.0, back)).filter(func(at: Vector2):
		return at.distance_to(route.at(route.project(at).x)) >= CLEAR_M)[0]
	var lies: Vector3 = _game.ctx.terrain.drop_point(wait.x, wait.y, 1.2)
	var end_s := 0.0
	var back_s := 0.0
	var clock := 0.0
	var steepest := 0.0
	var home := road[int(row.home)]
	var level: float = route.total - route.lengths[int(row.home)]
	var before := runner.global_position
	# The road may cross itself near that point, so it is looked for only when the machine can be there.
	while clock < 150.0 and back_s == 0.0:
		# It lies still: left alone it would roll down the slope and off the deck.
		_game.player.reset_to(lies)
		await physics_frame
		clock += 1.0 / rate
		var at := Vector2(runner.global_position.x, runner.global_position.z)
		if clock > 1.0:
			steepest = maxf(steepest, (runner.global_position.y - before.y) * rate)
		before = runner.global_position
		if end_s == 0.0 and at.distance_to(road[-1]) < 8.0:
			end_s = clock
		if end_s > 0.0 and at.distance_to(home) < 8.0 and clock > end_s + level / Runner.PACE[0] * 0.8:
			back_s = clock
	_t.check(label + " reaches the end of its road in the time its pace gives", absf(end_s - route.total / Runner.PACE[0]) < 2.0,
		"%.1f s for %.0f m" % [end_s, route.total])
	_t.check(label + " comes back", absf(back_s - end_s - level / Runner.PACE[0]) < 2.0, "%.1f s for %.0f m" % [back_s - end_s, level])
	_t.check(label + " climbs no wall", steepest < 12.0, "%.1f m/s up" % steepest)
	_t.eq(label + " was never rammed", runner.rams, 0)


func _untouched(row: Dictionary, stage: int, rate: int) -> void:
	for speed: float in SPEEDS:
		var without := await _through(row, stage, speed, false, false)
		var with := await _through(row, stage, speed, true, false)
		_t.check("%s leaves a ball at %.0f m/s alone at %d Hz" % [row.id, speed, rate], with.rams >= 1 and _apart(with, without) <= SAME_MPS,
			"%d rams, at most %.3f m/s apart" % [with.rams, _apart(with, without)])


# The ball rolls through the machine's place on the level part of the road. Its speeds, tick by tick.
func _through(row: Dictionary, stage: int, speed: float, there: bool, body: bool) -> Dictionary:
	var runner := await _enter(row, stage)
	var road := RunnerRows.road(row)
	var leg: int = int(row.home) + 2
	var way := (road[leg + 1] - road[leg]).normalized()
	var from := road[leg] + way * 5.0
	var route := preload("res://src/world/route.gd").new(road)
	runner.pace = [0.0, 0.0, 0.0]
	runner.set_off(route.lengths[leg] + 5.0 + BEHIND_M)
	if body:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(2.7, 6.0, 2.0 * Runner.RAM_M + 2.0)
		wall.add_child(shape)
		runner.add_child(wall)
	if not there:
		runner.get_parent().remove_child(runner)
	_rider.place(from, road[leg + 1], speed)
	var out := {"speeds": [], "rams": 0}
	for i in int(Engine.physics_ticks_per_second * THROUGH_S):
		await physics_frame
		out.speeds.append(_game.player.state.velocity.length())
	out.rams = runner.rams
	if not there:
		_game.world.add_child(runner)
	return out


func _apart(a: Dictionary, b: Dictionary) -> float:
	var most := 0.0
	for i in a.speeds.size():
		most = maxf(most, absf(a.speeds[i] - b.speeds[i]))
	return most


func _planted(row: Dictionary, stage: int) -> void:
	var without := await _through(row, stage, 25.0, false, false)
	var solid := await _through(row, stage, 25.0, true, true)
	_t.check("%s with a body is felt" % row.id, _apart(solid, without) > 1.0, "%.1f m/s apart" % _apart(solid, without))
	var runner := await _enter(row, stage)
	runner.pace = [TOO_FAST, TOO_FAST, TOO_FAST]
	var road := RunnerRows.road(row)
	var from: float = preload("res://src/world/route.gd").new(road).lengths[int(row.home)]
	runner.set_off(from + PLANT_AHEAD_M)
	_rider.place(road[int(row.home)], road[int(row.home) + 1], CHASE_MPS)
	var caught := await _rider.chase(runner, RunnerRows.road(row), CHASE_MPS, PLANT_S, func(): return runner.rams >= 1)
	_t.check("%s at %.0f m/s is not caught" % [row.id, TOO_FAST], not caught, "after %.1f s" % _rider.seconds)
	runner = await _enter(row, stage)
	runner.pace = [OLD_PACE, OLD_PACE, OLD_PACE]
	runner.set_off(from + PLANT_AHEAD_M)
	_rider.place(road[int(row.home)], road[int(row.home) + 1], ROLL_MPS)
	_rider.boosts = false
	caught = await _rider.chase(runner, road, ROLL_MPS, PLANT_S, func(): return runner.rams >= 1)
	_rider.boosts = true
	_t.check("%s at %.0f m/s is not caught by a ball that only rolls" % [row.id, OLD_PACE], not caught, "after %.1f s" % _rider.seconds)
