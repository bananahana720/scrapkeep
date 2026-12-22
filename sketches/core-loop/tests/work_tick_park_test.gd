extends SceneTree

# The tick in the real parks: who has one, that every machine's parts move on it, stand still through a late
# one and stay put once it is silent, that the Crown's needles strike on it, and what may never change.
# Plants, each must turn this red: --plant-own-clock (one machine keeps turning by itself),
# --plant-early-needle (needles pick their moment without asking).
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 90.0
const ISLANDS := 5
const CROWN := 6

var t := T.new("work_tick_park_test")
var g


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
	await _enter(1)
	t.check("the first park has no tick", not g.ctx.work_tick.kept() and not g.ctx.work_tick.going())
	await _enter(ISLANDS)
	await _machines("the Islands")
	g.ctx.events.beacon_unsealed.emit(ISLANDS)
	await _silent("the Islands after their Warden")
	await _enter(CROWN)
	t.check("the next park ticks again", g.ctx.work_tick.going())
	await _machines("the Crown")
	_needles()
	g.ctx.events.beacon_unsealed.emit(CROWN)
	t.check("the Crown's Warden does not end the tick", g.ctx.work_tick.going())
	g.ctx.work_tick.stop()
	await _silent("the Crown when the clock is beaten")
	await _enter(CROWN)
	t.check("it does not start again in this run", g.ctx.work_tick.kept() and not g.ctx.work_tick.going())
	g.ctx.events.run_started.emit("sable")
	await _enter(CROWN)
	t.check("a new run has it back", g.ctx.work_tick.going())
	g.free()
	quit(t.verdict())


func _enter(stage: int) -> void:
	g.ctx.calm = true
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	await physics_frame
	await physics_frame


# The moving parts of every machine at work, by its id.
func _parts() -> Dictionary:
	var out := {}
	var pieces = g.ctx.destructibles
	for home in g.world.director.homes:
		var id := "camp_" + String(home.id)
		if pieces.has_piece(id):
			out[id] = pieces.parts_at_work(id)
	return out


func _poses(parts: Dictionary) -> Dictionary:
	var out := {}
	for id in parts:
		out[id] = parts[id].map(func(node: Node3D) -> Transform3D: return node.transform)
	return out


func _step(seconds: float) -> void:
	g.ctx.work_tick.step(seconds)
	g.ctx.work_tick.step(0.0)
	g.ctx.destructibles.step_fx(0.0)
	if T.plant_active("--plant-own-clock"):
		for nodes in _parts().values():
			nodes[0].rotate_x(seconds)
			break


func _machines(place: String) -> void:
	var tick: WorkTick = g.ctx.work_tick
	var parts := _parts()
	t.check(place + " have their machines at work", parts.size() >= 5 and parts.values().all(func(nodes): return nodes.size() >= 2),
		str(parts.keys().map(func(id): return "%s:%d" % [id, parts[id].size()])))
	var moved := {}
	var ticked := [0]
	var on_tick := func(_turn: int, _late: bool): ticked[0] += 1
	tick.struck.connect(on_tick)
	var ball: Vector3 = g.player.ball_position()
	var shapes := _shapes()
	for i in 90:
		var before := _poses(parts)
		_step(1.0 / 30.0)
		var after := _poses(parts)
		for id in parts:
			moved[id] = int(moved.get(id, 0)) + int(before[id] != after[id])
	t.check(place + ": every machine moves with the tick", ticked[0] >= 4 and moved.values().all(func(n): return n > 60), str(moved))
	var i := 0
	while not tick.holding() and i < 3000:
		_step(1.0 / 30.0)
		i += 1
	_step(WorkTick.HOLD_S / 20.0)
	var stood := _poses(parts)
	ticked[0] = 0
	for k in 8:
		_step(WorkTick.HOLD_S / 10.0)
	t.check(place + ": a late tick stops every one of them", tick.holding() and ticked[0] == 0 and _poses(parts) == stood, "holding %s after %d" % [tick.holding(), i])
	_step(0.2)
	t.check(place + ": and all go on together", ticked[0] == 1 and range(parts.size()).all(func(k): return _poses(parts).values()[k] != stood.values()[k]))
	tick.struck.disconnect(on_tick)
	t.eq(place + ": the ball is where it was", g.player.ball_position(), ball)
	t.eq(place + ": nothing solid moved", _shapes(), shapes)


func _shapes() -> Array:
	return g.ctx.destructibles.find_children("*", "CollisionShape3D", true, false).map(
		func(node: CollisionShape3D) -> Transform3D: return node.global_transform)


func _silent(what: String) -> void:
	var parts := _parts()
	_step(0.01)
	var stood := _poses(parts)
	var ticked := [0]
	var on_tick := func(_turn: int, _late: bool): ticked[0] += 1
	g.ctx.work_tick.struck.connect(on_tick)
	for i in 60:
		_step(1.0 / 30.0)
	g.ctx.work_tick.struck.disconnect(on_tick)
	t.check(what + ": silence, and every machine stands", ticked[0] == 0 and _poses(parts) == stood and not g.ctx.work_tick.going())


# Every needle hums its full second and strikes with a tick. The carried strike keeps its nine.
func _needles() -> void:
	var tick := WorkTick.new()
	var points: Array[Vector3] = [Vector3(10, 0, 0), Vector3(20, 0, 0)]
	for hz: int in [60, 90, 120]:
		tick.start(3, CROWN)
		var carry := Strike.new(points)
		if not T.plant_active("--plant-early-needle"):
			carry.on_tick = func(hum_s: float) -> bool: return tick.until(hum_s) < hum_s + 1.0 / hz
		var ticks := []
		var now := [0.0]
		var on_tick := func(_turn: int, _late: bool): ticks.append(now[0])
		tick.struck.connect(on_tick)
		var strikes := []
		var hums := []
		var began := INF
		var was := false
		for i in 40 * hz:
			now[0] += 1.0 / hz
			tick.step(1.0 / hz)
			carry.step(1.0 / hz, Vector3(-30, 0, 0), Vector3(12, 0, 0))
			if carry.needle().is_finite() and began == INF:
				began = now[0]
			elif not carry.needle().is_finite():
				began = INF
			if carry.live() and not was:
				strikes.append(now[0])
				hums.append(now[0] - began)
			was = carry.live()
		tick.struck.disconnect(on_tick)
		var off := 0.0
		for at: float in strikes:
			off = maxf(off, ticks.map(func(tock): return absf(tock - at)).min())
		t.check("needles strike on the tick at %d Hz" % hz, strikes.size() >= 7 and off <= 2.01 / hz, "%d strikes, %.3f s off" % [strikes.size(), off])
		t.check("after a hum as long as ever", hums.all(func(hum): return absf(hum - Strike.HUM_S) <= 1.5 / hz), str(hums))
	t.eq("the fuse is as long as ever", Strike.FUSE_S, 9.0)
