extends SceneTree
# guards: src/world/world.gd _held_at _publish
# guards: src/world/safe_ground.gd roll
# smoke: timeout=300s fixed-fps=90 --table=park (the real parks, 60, 90 and 120 Hz)

# Behind the Flume's ridges lies wide land inside the play area that no way leads back from. The game fetches a ball that
# got there (lost_land.gd), five seconds after it is slow and nothing has the player there.
# - Only the Flume has such land. In the other five parks no place counts, so a ball is never fetched from inside them.
# - Nothing a park offers lies on such land.
# - A ball that rests or rolls there below PURPOSE_MPS is lost after five seconds. A faster one never is, nor one in a
#   fight, nor one in the valley, on the start's plateau or on the Islands' high decks.
# - In the running game, entered at the Dam as a run is, the ball is back in the park once, when the player has let go or pushes and gets nowhere. It stays
#   while they steer, brake, aim, look about or fight, or a machine comes nearer or strikes. The wind rises for seconds before, and the picture is dark.
# PLANT --plant-any-land -> [60 Hz: on the Islands' high decks never]: any place without a way back counts, however small

const Activities := preload("res://src/world/activities.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LostLand := preload("res://src/world/lost_land.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const WITH_LAND := "park_flume"
const OFFERS := ["home_rows", "activity_rows", "rescue_rows", "contraption_rows", "event_rows", "survival_rows"]
# Every one of these many places is asked about: neighbours give the same answer.
const EVERY := 37
const BEHIND := [Vector2(-432, 312), Vector2(312, -392), Vector2(0, -776)]
const PARK := [Vector2(-544, -600), Vector2(-215, -600), Vector2(-300, -740)]
const DECKS := [Vector2(40, -280), Vector2(40, -176)]
const LIMIT_S := 12.0
const FAST := 20.0

var _t := T.new("lost_land_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in PARKS:
		_land(id)
	_keeper()
	await _game_fetches()
	quit(_t.verdict())


func _open(id: String) -> Array:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % id))
	var r: Array = park["play_rect"]
	return [park, Rect2(r[0], r[1], r[2], r[3]), Activities.shared_graph("res://assets/park/%s/graph.bin" % id)]


func _counts(graph, node: int) -> bool:
	if T.plant_active("--plant-any-land"):
		return not is_finite(graph.d_land[node]) and graph.node_flags[node] & ParkGraph.OPEN != 0
	return LostLand.is_part(graph, node)


func _land(id: String) -> void:
	var park: Dictionary
	var rect: Rect2
	var graph
	var opened := _open(id)
	park = opened[0]
	rect = opened[1]
	graph = opened[2]
	var lost := 0
	var none := range(ParkGraph.SIDE * ParkGraph.SIDE).filter(func(n: int) -> bool:
		return not is_finite(graph.d_land[n]) and graph.node_flags[n] & ParkGraph.OPEN != 0 and rect.has_point(Vector2(graph.px[n], graph.pz[n])))
	for k in range(0, none.size(), EVERY if id == WITH_LAND else 1):
		lost += int(_counts(graph, none[k]))
	_t.check("%s: %s" % [id, "wide land without a way back counts" if id == WITH_LAND else "a ball is never fetched from inside"], (lost > 0) == (id == WITH_LAND), "%d places, %d without a way back" % [lost, none.size()])
	var offers := []
	for key: String in OFFERS:
		for row: Dictionary in park.get(key, []):
			for field: String in ["at", "target", "to"]:
				var at = row.get(field)
				if at is Array and at.size() >= 2 and _counts(graph, ParkGraph.lattice_index(at[0], at[-1])):
					offers.append("%s %s" % [row.id, field])
	_t.eq("%s: nothing it offers lies on such land" % id, offers, [])


# Seconds until a ball that stays at `at` and rolls at `speed` is lost, LIMIT_S for never.
func _lost_after(hz: int, id: String, at: Vector2, speed: float, held: bool) -> float:
	var opened := _open(id)
	var graph = opened[2]
	var keeper := LostLand.new(graph)
	var ball := Vector3(at.x, graph.py[ParkGraph.lattice_index(at.x, at.y)] + 1.0, at.y)
	var ticks := 0
	while keeper.share() < 1.0 and ticks < LIMIT_S * hz:
		keeper.roll(1.0 / hz, ball, Vector3.RIGHT * speed, true, func(_at: Vector3) -> bool: return held, func(_at: Vector3) -> Dictionary: return {"off": INF, "strikes": false})
		ticks += 1
	return roundf(10.0 * ticks / hz) / 10.0


func _keeper() -> void:
	for hz: int in [60, 90, 120]:
		for row: Array in [["rests", 0.0, false, 5.0], ["rolls slowly", 13.0, false, 5.0], ["rolls fast", FAST, false, LIMIT_S], ["is in a fight", 0.0, true, LIMIT_S]]:
			_t.eq("%d Hz: behind the ridges a ball that %s" % [hz, row[0]], BEHIND.map(func(at: Vector2) -> float: return _lost_after(hz, WITH_LAND, at, row[1], row[2])), [row[3], row[3], row[3]])
		_t.eq("%d Hz: in the valley and at the start never" % hz, PARK.map(func(at: Vector2) -> float: return _lost_after(hz, WITH_LAND, at, 0.0, false)), [LIMIT_S, LIMIT_S, LIMIT_S])
		_t.eq("%d Hz: on the Islands' high decks never" % hz, DECKS.map(func(at: Vector2) -> float: return _lost_after(hz, "park_islands", at, 0.0, false)), [LIMIT_S, LIMIT_S])


func _game_fetches() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	# The parks one after the other, as in a run: each has its own land.
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _settle()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _settle()
	# Each row: what the player does there, the ball's speed kept up meanwhile (below 0: left alone), the keys held.
	for row: Array in [
			["rolls on at 2 m/s", 2.5, {"move": Vector2(0.0, 0.4)}],
			["rolls on at 10 m/s", 10.0, {"move": Vector2(0.0, 1.0)}],
			["stands and brakes", 0.0, {"brake_held": true}],
			["stands and aims a shot", 0.0, {"fire_held": true}],
			["stands and looks about", 0.0, {}]]:
		var seen: Dictionary = await _stay(game, row[1], row[2], row[0] == "stands and looks about")
		_t.check("in the game a player who %s is left there" % row[0], seen.backs == 0 and seen.wind == 0.0, str(seen))
	# Each row: where the machines stand, what they do, and whether the ball is set back in the end.
	for row: Array in [
			["a machine 12 m away that cannot get to it", [12.0], "", true],
			["three machines 45 m away that only wait", [45.0, 47.0, 49.0], "", true],
			["a machine that comes nearer", [50.0], "nearer", false],
			["a machine that strikes now and then", [20.0], "strikes", false],
			["a fight in which a machine strikes", [20.0], "strikes", false],
			["a fight whose machine cannot get to it", [20.0], "", true]]:
		var fight: bool = row[0].begins_with("a fight")
		if fight:
			game.ctx.events.fight_phase_changed.emit("somebody", 1, 2)
		var foes: Array = row[1].map(func(off: float): return game.ctx.spawner.spawn_enemy("chaser", game.ctx.terrain.drop_point(BEHIND[0].x + off, BEHIND[0].y, 1.0)))
		var seen: Dictionary = await _stay(game, -1.0, {}, false, foes, row[2])
		_t.check("the machines are still there: %s" % row[0], foes.all(func(foe) -> bool: return is_instance_valid(foe) and not foe.is_dead()))
		if row[3]:
			_t.check("a ball beside %s is set back once, after eleven seconds" % row[0], seen.backs == 1 and seen.after > 10.0 and seen.after < 12.5, str(seen))
		else:
			_t.check("a ball beside %s is left there" % row[0], seen.backs == 0 and seen.wind == 0.0, str(seen))
		for foe in foes:
			if is_instance_valid(foe):
				foe.free()
		if fight:
			game.ctx.screen_busy.fight_over()
	for row: Array in [["has let go", -1.0, {}], ["pushes and gets nowhere", 0.0, {"move": Vector2(0.0, 1.0)}]]:
		var seen: Dictionary = await _stay(game, row[1], row[2], false)
		_t.check("one who %s is back in the park once, after five seconds" % row[0], seen.backs == 1 and seen.after > 4.5 and seen.after < 6.5, str(seen))
		_t.check("%s: the wind rises for seconds before, and the picture is dark when the ball goes" % row[0], seen.warned > 3.0 and seen.dark > 0.9, str(seen))
		var graph = _open(WITH_LAND)[2]
		_t.check("%s: a way leads on from there" % row[0], is_finite(graph.d_land[ParkGraph.lattice_index(seen.at.x, seen.at.z)]), str(seen.at))
	game.flow.enter_stage(5, Vector3.ZERO, false)
	await _settle()
	var isles = _open("park_islands")[2]
	var flume = _open(WITH_LAND)[2]
	var both := range(ParkGraph.SIDE * ParkGraph.SIDE).filter(func(n: int) -> bool:
		return is_finite(isles.d_land[n]) and isles.node_flags[n] & ParkGraph.OPEN != 0 and absf(isles.py[n] - flume.py[n]) < 3.0 and not is_finite(flume.d_land[n]) and flume.node_flags[n] & ParkGraph.OPEN != 0)
	both = both.filter(func(n: int) -> bool: return LostLand.is_part(flume, n))
	if _t.check("the Islands have good ground where the Flume's is lost", not both.is_empty(), str(both.size())):
		@warning_ignore("integer_division")
		var n: int = both[both.size() / 2]
		var seen: Dictionary = await _stay(game, -1.0, {}, false, [], "", Vector2(isles.px[n], isles.pz[n]))
		_t.check("on the Islands after the Flume a ball on good ground is left alone", seen.backs == 0 and seen.wind == 0.0, str(seen))
	game.free()


func _settle() -> void:
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame


# Nine seconds behind the ridges, with machines near fourteen: how often the ball was set back and when, and what was heard and seen before that.
func _stay(game, speed: float, keys: Dictionary, looks: bool, foes := [], do := "", at: Vector2 = BEHIND[0]) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var start: Vector3 = game.ctx.terrain.drop_point(at.x, at.y, 1.1)
	game.player.reset_to(start, Vector3.ZERO)
	game.world.ball_set_back()
	game.player.source.hold = keys
	var before: Vector3 = game.player.ball_position()
	var seen := {"backs": 0, "after": -1.0, "wind": 0.0, "warned": 0.0, "dark": 0.0, "at": before}
	for foe in foes:
		foe.set_physics_process(false)
	for i in (9 if foes.is_empty() else 14) * hz:
		if speed >= 0.0 and seen.backs == 0:
			# It rolls to and fro, so that it stays on the same land.
			@warning_ignore("integer_division")
			game.player.set_velocity_now(Vector3(speed if i / hz % 2 == 0 else -speed, minf(game.player.state.velocity.y, 0.0), 0.0))
		if i % (4 * hz) == 0:
			for foe in foes:
				if do == "nearer":
					foe.global_position += (before - foe.global_position).limit_length(4.0)
				elif do == "strikes":
					foe.add_to_group(AttackBudget.ATTACKING)
		elif do == "strikes" and i % (4 * hz) == int(hz * 0.5):
			for foe in foes:
				foe.remove_from_group(AttackBudget.ATTACKING)
		@warning_ignore("integer_division")
		if looks and i % (hz / 2) == 0:
			game.camera.look(Vector2(3.0, 0.0))
		await physics_frame
		var ball: Vector3 = game.player.ball_position()
		if ball.distance_to(before) > 8.0:
			seen.backs += 1
			if seen.after < 0.0:
				seen.after = float(i) / hz
				seen.at = ball.round()
				game.player.source.hold = {}
		elif seen.backs == 0:
			seen.wind = maxf(seen.wind, game.flow.fall.wind)
			seen.warned += float(game.flow.fall.wind > 0.05) / hz
		seen.dark = maxf(seen.dark, game.flow.fall.dark)
		before = ball
	game.player.source.hold = {}
	return seen
