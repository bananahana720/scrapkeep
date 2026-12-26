# smoke: fixed-fps=90 timeout=300s args=--table=park
extends "res://tests/support/stay_rig.gd"

# Whoever outruns the flood in the Flume is told what that has won: the crew's words stand on the screen soon after, for a
# ball that rolls on and for one that is in the Warden's fight by then. Once he is beaten nobody says it any more, and it is
# said once.

const LoreRows := preload("res://src/core/lore_rows.gd")

const FLUME := 2
const RIDES_MPS := 40.0
const SOON_S := 15.0

var _said: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("flume_reward_said_test")
	await _enter(FLUME, false)
	await _until(func() -> bool: return _bubble() != null and not _bubble().visible and g.world.activities.site("surge_run").course.ready_to_ride(), 60.0)
	var won := [false]
	g.events.activity_done.connect(func(id: String, _at: Vector3): won[0] = won[0] or id == "surge_run")
	await _ride(won)
	t.check("the race is ridden and won", won[0])
	var after := await _told(SOON_S)
	t.check("after the race the crew says what it has won", after >= 0.0, "%.1f s, %s" % [after, _said])
	await _until(func() -> bool: return not _bubble().visible, 20.0)
	t.check("and says it once", await _told(25.0) < 0.0)

	await _anew()
	g.ctx.spawner.strike(g.flow.warden, "ram", 1.0)
	await _until(g.flow.engaged, 2.0)
	g.events.activity_done.emit("surge_run", Vector3.ZERO)
	after = await _told(SOON_S)
	t.check("in his fight it is said too", after >= 0.0 and g.flow.engaged(), "%.1f s, %s" % [after, _said])

	await _anew()
	g.flow.unseal()
	g.events.activity_done.emit("surge_run", Vector3.ZERO)
	t.check("once he is beaten nobody says it", await _told(SOON_S) < 0.0)
	g.free()
	quit(t.verdict())


# As a new run would have it: nothing is said yet, and the first words are over.
func _anew() -> void:
	g.events.run_started.emit(g.run.class_id())
	await _enter(FLUME, false)
	await _until(func() -> bool: return _bubble().visible, 10.0)
	_bubble().dismiss_exchange()
	await _until(func() -> bool: return not _bubble().visible and g.flow.presenting_gates() and not (g.opening != null and g.opening.live), 60.0)


func _bubble() -> Control:
	for node in g.find_children("*", "Control", true, false):
		if node.has_method("call_caused"):
			return node
	return null


# The ball goes the whole way through the trough, faster than the water.
func _ride(won: Array) -> void:
	var model = g.world.activities.site("surge_run").course.model
	var line = model.trough.line
	var way: float = model.trough.mouth_m - 20.0
	while way < line.total + 40.0 and not won[0]:
		way += RIDES_MPS / _hz()
		var on := minf(way, line.total - 0.1)
		var along: Vector3 = (line.at(minf(on + 1.0, line.total)) - line.at(on - 1.0)).normalized()
		g.player.reset_to(line.at(on) + Vector3.UP * 1.1, along * RIDES_MPS)
		await physics_frame


# The seconds until one of the crew's lines is on the screen, or -1.
func _told(most_s: float) -> float:
	var lines: Array = LoreRows.WORLD_CALLS.filter(func(row: Dictionary) -> bool: return row.id == "call.spillway.surge")[0].text
	_said.clear()
	for tick in roundi(most_s * _hz()):
		await physics_frame
		g.run.hp = g.run.max_hp
		if not _bubble().visible:
			continue
		var words: String = _bubble().text
		if not words in _said:
			_said.append(words)
		if lines.any(func(line: String) -> bool: return words.contains(line)):
			return float(tick) / _hz()
	return -1.0


func _until(done: Callable, most_s: float) -> void:
	for tick in roundi(most_s * _hz()):
		if done.call():
			return
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second
