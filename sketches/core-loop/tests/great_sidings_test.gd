extends SceneTree

# PLANT --plant-light -> [a soft touch sets nothing]
# PLANT --plant-iron -> [the great ball breaks the wall as it reaches it]
# PLANT --plant-first -> [the bell that was rung last counts]
# PLANT --plant-sudden -> [whoever stands on the siding knows of it so long before]
# PLANT --plant-forgets -> [an arch that was opened before in this run stays open]
# PLANT --plant-still -> [an open siding draws a ball along it]

# Ring for it and the great ball comes: a bell sets the points for as long as it was hit hard, the great ball goes in, breaks the
# wall, comes back to its round, and what lay behind the wall is there from then on. By the clock alone.
# guards: src/world/great_sidings.gd src/world/arch_prize.gd src/world/great_ways.gd src/world/great_rows.gd

const GreatRound := preload("res://src/world/great_round.gd")
const GreatSidings := preload("res://src/world/great_sidings.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const GreatWays := preload("res://src/world/great_ways.gd")
const ArchPrize := preload("res://src/world/arch_prize.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const PARK := "res://src/world/park/park_track.json"

var tick := 1.0 / Engine.physics_ticks_per_second
var t := T.new("great_sidings_test")
var given: Array[String] = []
var paid: Array[String] = []


class Ball:
	extends "res://src/movement/player_ball.gd"
	var at := Vector3.INF
	var pushed := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func add_external_accel(accel: Vector3) -> void:
		pushed += accel


func _flat(_x: float, _z: float) -> float:
	return 40.0


func _had(id: String) -> bool:
	return given.has(id) and not T.plant_active("--plant-forgets")


func _keep(id: String) -> void:
	given.append(id)


func _laid(ball: Ball) -> GreatSidings:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var row: Dictionary = GreatRows.of("park_track").ball
	var stone := GreatRound.new()
	stone.ways = GreatRound.ways_of(park, row)
	stone.path = stone.ways
	root.add_child(stone)
	stone.put(ball)
	stone.set_physics_process(false)
	var out := GreatSidings.new()
	stone.add_child(out)
	out.lay(stone, row.sidings, _flat, _had, _keep)
	out.set_physics_process(false)
	return out


func _roll(on: GreatSidings, seconds: float, each := Callable()) -> void:
	for i in roundi(seconds / tick):
		on.stone.clock += tick
		on.stone.now = on.stone.path.where(on.stone.clock)
		on.step()
		if each.is_valid():
			each.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ball := Ball.new()
	ball.tuning = Tuning.new()
	var lap := 0.0
	for which in 3:
		given.clear()
		var on := _laid(ball)
		lap = on.stone.path.lap_s()
		var id: String = on.sidings[which].id
		on.ring(id, 0.5 if T.plant_active("--plant-light") else 0.2)
		var _c1 := t.check("a soft touch sets nothing", on.set_now() == -1 and not on.lies_for(which))
		on.ring(id, 0.4)
		var soft := on.left_s(which)
		on.ring(id, 1.0)
		var _c2 := t.check("the harder the hit, the longer it holds", soft >= 20.0 and on.left_s(which) > soft * 2.0, "%.0f and %.0f s" % [soft, on.left_s(which)])
		var _c3 := t.check("its tongue lies for it, and no other", range(3).all(func(i: int) -> bool: return on.lies_for(i) == (i == which)))
		if T.plant_active("--plant-iron"):
			on.sidings[which].row = on.sidings[which].row.merged({"wall_m": 9999.0}, true)
		var broke: Array[Dictionary] = []
		var _b := on.broke.connect(func(i: int, at: Vector3, way: Vector3, speed: float) -> void:
			broke.append({"which": i, "front": at.distance_to(on.stone.now.at) - GreatRound.RADIUS, "ahead": way.dot(on.sidings[i].way), "speed": speed}))
		_roll(on, 75.0)
		var hit: bool = broke.size() == 1 and broke[0].which == which and absf(broke[0].front) < 1.0 and broke[0].ahead > 0.95 and broke[0].speed > 25.0
		var _c4 := t.check("the great ball breaks the wall as it reaches it", hit, str(broke))
		var _c5 := t.check("nothing of it stays in the way, and the run remembers", on.sidings[which].wall == null and given == [GreatSidings.name_of(id)] and _open_count(on) == 1)
		var _c6 := t.check("then it is back on its round", on.stone.ways.on(on.stone.clock)[0] == -1)
		on.stone.free()
		var again := _laid(ball)
		var _c7 := t.check("an arch that was opened before in this run stays open", again.sidings[which].open and _open_count(again) == 1)
		again.stone.free()

	given.clear()
	_last_counts(_laid(ball))
	given.clear()
	_runs_out(_laid(ball), lap)
	_told_before()
	given.clear()
	_draws(ball)
	_drops(ball)
	ball.free()
	quit(t.verdict())


func _open_count(on: GreatSidings) -> int:
	return on.sidings.filter(func(one: GreatSidings.Place) -> bool: return one.open).size()


func _last_counts(on: GreatSidings) -> void:
	var fell: Array[int] = []
	var _f := on.fell_back.connect(func(which: int) -> void: fell.append(which))
	on.ring("water", 1.0)
	if not T.plant_active("--plant-first"):
		on.ring("hoist", 1.0)
	_roll(on, 80.0)
	var _c8 := t.check("the bell that was rung last counts", on.sidings.map(func(one: GreatSidings.Place) -> bool: return one.open) == [false, false, true] and fell == [1], str(fell))
	on.stone.free()


func _runs_out(on: GreatSidings, lap: float) -> void:
	on.ring("hoist", 0.3)
	_roll(on, 21.0)
	var _c9 := t.check("when its time is over the points go back", on.set_now() == -1 and not on.lies_for(2))
	_roll(on, lap)
	var _c10 := t.check("and the great ball rolls on by", _open_count(on) == 0)
	on.stone.free()


# Rung ever later before it comes to the points: from the moment the siding is the way it goes, it is so far off.
func _told_before() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var least := INF
	var took := 0
	for i in 30:
		var ways := GreatRound.ways_of(park, GreatRows.of("park_track").ball)
		var at_points := ways.time_at(ways.sidings[1].from)
		var clock := at_points - i * 0.25
		ways.set_points(1, clock + 60.0, clock)
		if T.plant_active("--plant-sudden"):
			# Looks only when the great ball is that much nearer.
			clock += 3.0
		var wait := ways.wait_on_lap(ways.sidings[1].mark + 60.0, clock)
		if wait < ways.lap_s() * 0.5:
			took += 1
			least = minf(least, wait)
	var _c11 := t.check("whoever stands on the siding knows of it so long before", took > 10 and least > GreatWays.SETTLED_S, "%.1f s, %d of 30" % [least, took])


func _draws(ball: Ball) -> void:
	var on := _laid(ball)
	for which: int in [0, 2]:
		var works := HeatWorks.new()
		root.add_child(works)
		works.setup(ball, on.draughts(which) if not T.plant_active("--plant-still") else [])
		works.set_physics_process(false)
		var row: Dictionary = on.sidings[which].row.draught
		var line := on.stone.ways.sidings[which].line
		var sense := signf(float(row.to_m) - float(row.from_m))
		var worst := INF
		for i in 40:
			var spot := line.along(lerpf(float(row.from_m), float(row.to_m), (i + 0.5) / 40.0))
			ball.at = on.stone.to_global(spot.at) + Vector3.UP
			ball.pushed = Vector3.ZERO
			ball.state.velocity = spot.way * sense * 20.0
			works.step(tick)
			worst = minf(worst, ball.pushed.dot(spot.way * sense) / float(row.push))
		var _c12 := t.check("an open siding draws a ball along it", worst > 0.9, "%s: %.2f of its push at least" % [on.sidings[which].id, worst])
		ball.pushed = Vector3.ZERO
		ball.state.velocity = -ball.state.velocity
		works.step(tick)
		var _c13 := t.check("and does not hold back one that comes the other way", ball.pushed == Vector3.ZERO, str(ball.pushed))
		works.free()
	on.stone.free()


func _pay(id: String, _at: Vector3, _rarities: Array) -> void:
	paid.append(id)


func _never(_id: String) -> bool:
	return false


func _drops(ball: Ball) -> void:
	var on := _laid(ball)
	var prizes := ArchPrize.new()
	on.add_child(prizes)
	prizes.hang(ball, on, _never, _pay)
	prizes.set_physics_process(false)
	var _c14 := t.check("a prize hangs over the great ball", prizes.prizes.size() == 1 and prizes.prizes[0].at.y - on.sidings[1].at.y > GreatRound.RADIUS * 2.0)
	ball.at = on.stone.to_global(on.sidings[1].at) + Vector3.UP * 1.1
	prizes.step(1.0)
	on.ring("water", 1.0)
	_roll(on, 26.0)
	var _c15 := t.check("nobody has it while the wall stands", paid.is_empty() and prizes.prizes[0].left == 1)
	_roll(on, 30.0, prizes.step.bind(tick))
	var _c16 := t.check("then it drops, and whoever rolls through has it, once", paid == ["arch_water"], str(paid))
	on.stone.free()
