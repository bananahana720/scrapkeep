extends SceneTree

# A double beat that is announced and then dropped leaves nothing behind in the park's tick. The opening beat falls
# by itself in the running game, and before its first blow the player leaves for another stage, tries the stage
# again, or pauses. After a pause the beat falls anew, and the tick it gave way to comes late once more, not later.
# In the last boss's fight a beat falls only when the fight asks for it, and the tick gives way to that one too.
# PLANT --plant-booked -> [another stage: the tick runs as in a stage that never had that beat], [the stage again: the tick runs as in a stage that never had that beat]: whatever was put off for the beat stays put off
# PLANT --plant-deaf -> [a pause: the beat ends the late tick], [a boss fight: the late tick ends within two frames]: the tick is not told of the beat
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const LateSight := preload("res://src/world/late_sight.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 90.0
const ISLANDS := 5
const CROWN := 6
const AHEAD_S := 40.0

var t := T.new("work_tick_dropped_test")
var g
var said := {"falls": 0, "dropped": 0, "blows": 0}


# The player always sees the machine, so only the beat keeps a late tick away.
class AllEyes extends LateSight:
	func step(_delta: float, _ctx, _camera: Camera3D) -> bool:
		return true


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = int(HZ)
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	g.world.tick_watch.sight = AllEyes.new()
	var beat = g.ctx.deep_beat
	beat.falls.connect(func(_beat: Dictionary): said["falls"] += 1)
	beat.struck.connect(func(_blow: int, _beat: Dictionary): said["blows"] += 1)
	beat.dropped.connect(func(_beat: Dictionary):
		said["dropped"] += 1
		if T.plant_active("--plant-booked"):
			g.ctx.work_tick.put_off(60.0))
	await _leave("another stage", CROWN, false)
	await _leave("the stage again", ISLANDS, true)
	await _pause()
	await _boss()
	g.free()
	quit(t.verdict())


# The Islands up to the moment their opening beat is announced.
func _announced() -> void:
	g.flow.enter_stage(ISLANDS, Vector3.ZERO, false)
	await physics_frame
	for key: String in said:
		said[key] = 0
	var i := 0
	while not g.ctx.deep_beat.falling() and i < HZ * 20.0:
		await physics_frame
		i += 1


# What a tick does from here on: every turn and every hold, with the moment.
static func _ahead(tick: WorkTick) -> Array:
	var out := []
	var now := [0.0]
	var on_tick := func(turn: int, late: bool): out.append([turn, late, snappedf(now[0], 0.001)])
	var on_hold := func(turn: int): out.append([turn, "held", snappedf(now[0], 0.001)])
	tick.struck.connect(on_tick)
	tick.held.connect(on_hold)
	while now[0] < AHEAD_S:
		now[0] += 1.0 / HZ
		tick.step(1.0 / HZ)
	tick.struck.disconnect(on_tick)
	tick.held.disconnect(on_hold)
	return out


func _leave(where: String, stage: int, retry: bool) -> void:
	await _announced()
	g.flow.enter_stage(stage, Vector3.ZERO, retry)
	await physics_frame
	await physics_frame
	t.check("%s: the announced beat is dropped once and never strikes" % where,
		said["dropped"] == 1 and said["blows"] == 0 and not g.ctx.deep_beat.falling(), str(said))
	var tick: WorkTick = g.ctx.work_tick
	var fresh := WorkTick.new()
	fresh.start(int(g.ctx.run.run_seed), stage)
	while fresh.work() < tick.work() - 0.0001:
		fresh.step(1.0 / HZ)
	var want := _ahead(fresh)
	t.check("%s: its first late tick lies within these seconds" % where, want.any(func(row): return row[1] is String))
	t.eq("%s: the tick runs as in a stage that never had that beat" % where, _ahead(tick), want)


func _pause() -> void:
	await _announced()
	var tick: WorkTick = g.ctx.work_tick
	# Give the beat a late tick to end: only the tick is wound forward.
	while not tick.holding():
		tick.step(1.0 / 30.0)
	g.world.tick_watch.set_physics_process(not T.plant_active("--plant-deaf"))
	await physics_frame
	await physics_frame
	t.check("a pause: the beat ends the late tick", not tick.holding())
	paused = true
	var stood := tick.work()
	for i in 30:
		await physics_frame
	t.check("a pause: beat dropped, tick stands", said["dropped"] == 1 and said["blows"] == 0 and tick.work() == stood, str(said))
	paused = false
	var ticks := []
	var holds := []
	var now := [0.0]
	var on_tick := func(_turn: int, _late: bool): ticks.append(now[0])
	var on_hold := func(_turn: int): holds.append(now[0])
	tick.struck.connect(on_tick)
	tick.held.connect(on_hold)
	var free_until := 0.0
	while now[0] < 9.0 and holds.is_empty():
		await physics_frame
		now[0] += 1.0 / HZ
		if g.ctx.deep_beat.falling() or g.ctx.deep_beat.is_loose():
			free_until = now[0]
	g.world.tick_watch.set_physics_process(true)
	tick.struck.disconnect(on_tick)
	tick.held.disconnect(on_hold)
	t.check("a pause: the beat falls anew with both blows", said["falls"] == 2 and said["blows"] == 2
		and free_until > DeepBeat.GAP_S + DeepBeat.LOOSE_S, str(said))
	var gaps := range(1, ticks.size()).map(func(k): return ticks[k] - ticks[k - 1])
	t.check("a pause: the tick keeps its rhythm", gaps.size() >= 6
		and gaps.all(func(gap): return absf(gap - WorkTick.PERIOD_S) <= 1.5 / HZ), str(gaps))
	var wait: float = holds[0] - free_until if not holds.is_empty() else INF
	t.check("a pause: the late tick comes after the usual quiet, not later",
		wait >= WorkTick.CLEAR_S - 2.0 / HZ and wait <= WorkTick.CLEAR_S + WorkTick.PERIOD_S * 2.0, "%.2f s after the free second" % wait)


func _boss() -> void:
	g.flow.enter_stage(CROWN, Vector3.ZERO, false)
	await physics_frame
	g.flow.enter_boss(Vector3.ZERO)
	for i in 30:
		await physics_frame
	var tick: WorkTick = g.ctx.work_tick
	t.check("a boss fight: it runs, and the park's tick goes on in it", not g.flow.in_stage() and g.flow.in_play() and tick.going(), str(g.flow.state))
	while not tick.holding():
		tick.step(1.0 / 30.0)
	for key: String in said:
		said[key] = 0
	var ticks := []
	var holds := [0]
	var now := [0.0]
	var on_tick := func(_turn: int, _late: bool): ticks.append(now[0])
	var on_hold := func(_turn: int): holds[0] += 1
	tick.struck.connect(on_tick)
	tick.held.connect(on_hold)
	g.world.tick_watch.set_physics_process(not T.plant_active("--plant-deaf"))
	t.check("a boss fight: the beat it asks for falls", g.ctx.deep_beat.fall("hall"))
	var ended := INF
	while now[0] < 4.0:
		await physics_frame
		now[0] += 1.0 / HZ
		if T.plant_active("--plant-deaf"):
			tick.step(1.0 / HZ)
		if ended == INF and not tick.holding():
			ended = now[0]
	g.world.tick_watch.set_physics_process(true)
	tick.struck.disconnect(on_tick)
	tick.held.disconnect(on_hold)
	t.check("a boss fight: the late tick ends within two frames", ended <= 2.01 / HZ, "%.3f s" % ended)
	var gaps := range(1, ticks.size()).map(func(k): return ticks[k] - ticks[k - 1])
	t.check("a boss fight: both blows fall, and the tick goes on steadily", said["blows"] == 2 and holds[0] == 0 and gaps.size() >= 3
		and gaps.all(func(gap): return absf(gap - WorkTick.PERIOD_S) <= 1.5 / HZ), "%s %s" % [said, gaps])
