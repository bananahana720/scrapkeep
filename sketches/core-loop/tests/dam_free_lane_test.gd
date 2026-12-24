# smoke: solo timeout=300s fixed-fps=90
extends SceneTree

# While the water stands before the Dam's Warden, the way from the ball to its foot and up the ramp is free: whoever
# waits for a turn waits beside it. Nine machines begin in a ring round the ball, some of them in the way.
# The way is called free from the first lamp until the water has stopped, also when a ball that comes in fast or a
# jammed gate brings the water early. A ball between the water and the gates is sent back first: no way is kept for it.
# Plants, each must turn this red: --plant-no-lane (the Warden's row does not ask for a free lane), --plant-late-call
# (the way is called free only once the water stands), --plant-behind (it is called free for a ball behind the water too).

const HandsOff := preload("res://tests/support/hands_off.gd")
const Count := preload("res://src/combat/dam_count.gd")
const T := preload("res://tests/support/t.gd")

# From the middle of the way to the middle of a machine: the ball, half a machine and a hand's breadth.
const BESIDE_M := 3.5
const BEGINS_M := 26.0
# Machines in the way get this long to walk off.
const LEAVE_S := 2.5
const STANDS_S := 10.0

var _t := T.new("dam_free_lane_test")
var _yard := HandsOff.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	for hz in [60, 90, 120]:
		await _stands(hz)
		await _called(hz, "a ball that comes in fast", func(w):
			var foot: Vector3 = w.where_now()
			_yard.game.player.reset_to(_yard.game.ctx.terrain.drop_point(foot.x, foot.z - BEGINS_M - 20.0, 1.05), Vector3.BACK * 28.0))
		await _called(hz, "a jammed gate", func(w):
			w.mount_driver.count.time = -3.0
			w.mount_driver.jam_gates(3.0))
		await _behind(hz)
	_yard.game.free()
	quit(_t.verdict())


func _stands(hz: int) -> void:
	await _yard.begin(hz, true)
	var game = _yard.game
	var w = game.flow.warden
	var rule: Dictionary = w.spec.get("crowd", {})
	_t.check("%d Hz: the Dam's row asks for a free lane, one attacker and one big machine" % hz,
		rule.get("lane", false) and rule.get("attackers", 0) == 1 and rule.get("large_max", 0) == 1, str(rule))
	_t.eq("%d Hz: and for the whole ramp: as long and as wide as the water" % hz, rule.get("lane_on", []).map(func(m): return float(m)), [0.0, Count.RUN, Count.SPAN])
	game.world.director.near_warden(w.spec, 0.0)
	if T.plant_active("--plant-no-lane"):
		game.world.director.crowd = rule.merged({"lane": false}, true)
	var count: Count = w.mount_driver.count
	count.time = Count.COUNT
	count.duration = LEAVE_S + STANDS_S + 1.0
	var foot: Vector3 = w.where_now()
	var ball: Vector3 = game.ctx.terrain.drop_point(foot.x, foot.z - BEGINS_M, 1.05)
	game.player.reset_to(ball)
	await physics_frame
	for enemy in _yard.pack:
		_yard.put_off(enemy, HandsOff.ARRIVE_M)
	var began := 0
	var worst := 0
	var ticks_blocked := 0
	var who := {}
	var open := true
	for tick in roundi((LEAVE_S + STANDS_S) * hz):
		game.player.reset_to(ball)
		await _yard.tick()
		open = open and w.where_open()
		var there: Array = _yard.pack.filter(func(enemy): return _in_the_way(enemy, ball, w.where_now(), w.mount_driver.crest(w).z))
		began = maxi(began, there.size()) if tick < LEAVE_S * hz else began
		if tick >= LEAVE_S * hz and not there.is_empty():
			ticks_blocked += 1
			worst = maxi(worst, there.size())
			for enemy in there:
				who[enemy.kind] = who.get(enemy.kind, 0) + 1
	_t.check("%d Hz: the water stands all along, and some machine stood in the way at first" % hz, open and began > 0, str([open, began]))
	_t.check("%d Hz: after that nobody does" % hz, ticks_blocked == 0, "%d at once, %.1f s in all: %s" % [worst, float(ticks_blocked) / hz, who])


# On the straight way from the ball to the foot, or on the ramp behind it.
func _in_the_way(enemy, ball: Vector3, foot: Vector3, crest_z: float) -> bool:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return false
	var at := Vector2(enemy.global_position.x, enemy.global_position.z)
	var near := Geometry2D.get_closest_point_to_segment(at, Vector2(ball.x, ball.z), Vector2(foot.x, foot.z))
	return at.distance_to(near) < BESIDE_M or (at.y > foot.z and at.y < crest_z and absf(at.x - foot.x) < Count.SPAN)


func _called(hz: int, what: String, starts: Callable) -> void:
	await _yard.begin(hz, true)
	var w = _yard.game.flow.warden
	starts.call(w)
	var called := 0
	var stood := 0
	var uncalled := 0
	var late := 0
	var stopped := false
	for tick in 12 * hz:
		await _yard.tick()
		var count: Count = w.mount_driver.count
		var calls: bool = w.where_open() if T.plant_active("--plant-late-call") else w.where_clears()
		if w.mount_driver.sheet_live():
			stood += 1
			uncalled += int(not calls)
		elif stood > 0:
			stopped = true
			late += int(calls and count.time < 0.0)
			break
		elif calls:
			called += 1
	_t.check("%d Hz: %s: the way is called free before the water stands" % [hz, what], called > 0, "%.2f s before" % (float(called) / hz))
	_t.check("%d Hz: %s: all the time it stands, and no longer" % [hz, what], stopped and uncalled == 0 and late == 0, str([stopped, uncalled, late]))


func _behind(hz: int) -> void:
	await _yard.begin(hz, true)
	var game = _yard.game
	var w = game.flow.warden
	var d = w.mount_driver
	var crest: Vector3 = d.crest(w)
	var calls := []
	for z in [crest.z + 6.0, d.run_up(w).z]:
		var ball: Vector3 = game.ctx.terrain.drop_point(crest.x, z, 1.05)
		for tick in 3:
			d.count.time = 1.0
			game.player.reset_to(ball)
			await _yard.tick()
		calls.append(d.count.time >= 0.0 if T.plant_active("--plant-behind") else w.where_clears())
	_t.eq("%d Hz: lamps on: no way is kept for a ball behind the water, and one for the same ball at the run-up" % hz, calls, [false, true])
