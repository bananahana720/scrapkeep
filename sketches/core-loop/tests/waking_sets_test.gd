extends SceneTree
# guards: src/boss/waking_floors.gd tick follows end_set shoot_crew
# guards: src/boss/waking.gd _shot _catch objective_text

# The Waking fights in sets a player can learn: the first blow of a floor comes alone, then every set is as long as the
# floor says, with room for a turn between its blows and a rest after them. A blow that hits ends its set. The crew mends quickly, and a shot sets it back.
# slow: the true fight is played until its blows have hit three times, 18 s of game
# PLANT --plant-lone-blows -> [the first floor bites once, then in twos]
# PLANT --plant-no-mercy -> [a blow that hits ends its set, floor 1]
# PLANT --plant-deaf-crew -> [a shot through a cart costs the crew its time]

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Waking := preload("res://src/boss/waking.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

var t: T
var _hz := float(Engine.physics_ticks_per_second)


func _initialize() -> void:
	t = T.new("waking_sets_test")
	if t.refused:
		return
	_sets()
	_mercy()
	_crew()
	_run.call_deferred()


func _run() -> void:
	await _fired()
	var _all := t.check("every check was reached", t.checks == 17, "%d of 17" % t.checks)
	quit(t.verdict())


# The seconds at which blows land on a floor nobody touches.
func _landings(k: int, seconds: float, gone := Floors.PAIRS_FROM) -> Array[float]:
	var f := _on_floor(k, gone)
	var out: Array[float] = []
	for i in roundi(seconds * _hz):
		if T.plant_active("--plant-lone-blows"):
			f.bites = 0
		if f.tick(1.0 / _hz, Vector3.BACK * 10.0) == "bite":
			out.append(i / _hz)
	return out


# The second floor with so many plates gone for good.
func _on_floor(k: int, gone := Floors.PAIRS_FROM) -> Floors:
	var f := Floors.new()
	if k > 1:
		f.descend(k - 1)
		for i in gone:
			f.leaves[i * 2] = Floors.TORN
	return f


# How many blows each set has: a gap longer than 3 s is a rest.
func _in_sets(at: Array[float]) -> Array[int]:
	var out: Array[int] = [1]
	for i in range(1, at.size()):
		if at[i] - at[i - 1] > 3.0:
			out.append(1)
		else:
			out[-1] += 1
	return out


func _sets() -> void:
	for want: Array in [[1, [1, 2, 2], "the first floor bites once, then in twos"], [2, [1, 2, 2], "the second strikes once, then in twos once two plates are gone"]]:
		var at := _landings(want[0], 45.0)
		var sets := _in_sets(at)
		var _a := t.check(want[2], sets.slice(0, 3) == want[1], str(sets))
		var least := INF
		var rest := INF
		for i in range(1, at.size()):
			var gap := at[i] - at[i - 1]
			least = minf(least, gap)
			if gap > 3.0:
				rest = minf(rest, gap)
		var _b := t.check("and leaves room for a turn between two blows, floor %d" % want[0], least >= 2.0, "%.2f s" % least)
		var _c := t.check("and rests long enough for a ram, floor %d" % want[0], rest >= 4.0 and rest < 6.5, "%.2f s" % rest)


# The first blow of a set hits somebody: the next one comes after the rest, on both floors.
func _mercy() -> void:
	var whole := _in_sets(_landings(2, 40.0, Floors.PAIRS_FROM - 1))
	var _w := t.check("with fewer plates gone the second strikes singly", whole.max() == 1, str(whole))
	for k: int in [1, 2]:
		var f := _on_floor(k)
		var at: Array[float] = []
		for i in roundi(30.0 * _hz):
			if f.tick(1.0 / _hz, Vector3.BACK * 10.0) == "bite":
				at.append(i / _hz)
				if at.size() == 2 and not T.plant_active("--plant-no-mercy"):
					f.end_set()
		var _a := t.check("a blow that hits ends its set, floor %d" % k, at.size() > 3 and at[2] - at[1] >= 4.0 and at[2] - at[1] < 6.5, str(at.slice(0, 4)))


func _crew() -> void:
	var f := _mending()
	var before := f.fitted
	var cart: Vector3 = f.brood[0]
	var _a := t.check("a shot beside the carts does nothing", not f.shoot_crew(Vector3(0, 9, 0), Vector3(1, 12, 0)) and f.fitted == before)
	if not T.plant_active("--plant-deaf-crew"):
		var _hit := f.shoot_crew(cart + Vector3(12, 1, 0), cart)
	var _b := t.near("a shot through a cart costs the crew its time", before - f.fitted, Floors.SHOT_SETS_BACK, 0.001)
	var held := _mending()
	var left := _mending()
	for i in 20 * int(_hz):
		for crew: Floors in [held, left]:
			var _cue := crew.tick(1.0 / _hz, Vector3.BACK * 10.0)
		if i % roundi(_hz * 0.75) == 0:
			var at: Vector3 = held.brood[0]
			var _hit := held.shoot_crew(at + Vector3(12, 1, 0), at)
	var _c := t.eq("a crew under fire mends nothing", held.repaired, 0)
	var _d := t.check("one that is left alone does", left.repaired > 0)


# The second floor with one plate gone and the crew three seconds at it.
func _mending() -> Floors:
	var f := Floors.new()
	f.descend(1)
	f.crew_shown = true
	for tap in 2:
		var _hit := f.strike(f.target(1), true, 0.0)
	for i in 3 * int(_hz):
		var _cue := f.tick(1.0 / _hz, Vector3.BACK * 10.0)
	return f


# In the true fight: the words come in time, and the player's own shots are what counts.
func _fired() -> void:
	var game: Game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss: Waking = Harness.module(game, 2)
	boss.enter_arena(Vector3.ZERO)
	boss.jump_to_phase(2)
	var f: Floors = boss.floors
	f.crew_shown = true
	for tap in 2:
		var _hit := f.strike(f.target(1), true, 0.0)
	var _a := t.eq("at first the plate names the job of the floor", String(boss.objective_text()), "Break five floor plates")
	for i in roundi(f.mend_time() * 0.6 * _hz):
		var _cue := f.tick(1.0 / _hz, Vector3.BACK * 10.0)
	var _b := t.eq("nearly mended, it says who to shoot", String(boss.objective_text()), "Shoot the repair crew")
	var was := f.fitted
	var middle: Vector3 = boss.arena_center()
	var deck: float = boss.ground_height_at(middle)
	var at := Vector3(middle.x, deck, middle.z) + f.brood[0]
	var events: GameEvents = game.events
	events.shot_fired.emit("test", at + Vector3(10, 1, 0), at)
	var _c := t.check("the player's shot sets the crew back", f.fitted < was, "%.2f to %.2f" % [was, f.fitted])
	# The true fight tells its floors who was hit: a ball that never moves is hit by the first blow of each set only.
	var run: RunState = game.run
	run.set_max_hp(100000.0)
	f.repairs.clear()
	for i in Floors.PAIRS_FROM:
		f.leaves[i * 2] = Floors.TORN
	var hits: Array[float] = []
	var _told := events.player_hit.connect(func(_amount: float, source: String) -> void:
		if source == "waking_bite":
			hits.append(f.age))
	var spot := Vector3(middle.x + 4.0, deck + game.tuning.RADIUS, middle.z + 14.0)
	var ball: PlayerBall = game.player
	for i in roundi(26.0 * _hz):
		if hits.size() == 3:
			break
		ball.reset_to(spot, Vector3.ZERO)
		await physics_frame
	var least := INF
	for i in range(1, hits.size()):
		least = minf(least, hits[i] - hits[i - 1])
	var _d := t.check("whoever is hit has the rest to get away in", hits.size() >= 3 and least >= 4.0, str(hits))
	game.free()
