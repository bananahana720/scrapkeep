extends SceneTree
# smoke: timeout=300s fixed-fps=90 --table=park (the real parks, 60, 90 and 120 Hz)

# Behind the Flume's ridges lies wide land inside the play area that no way leads back from. The game fetches a ball that
# got there (safe_ground.gd), five seconds after it is slow and nothing has the player there.
# - Only the Flume has such land. In the other five parks no place counts, so a ball is never fetched from inside them.
# - Nothing a park offers lies on such land.
# - A ball that rests or rolls there below PURPOSE_MPS is lost after five seconds. A faster one never is, nor one in a
#   fight, nor one in the valley, on the start's plateau or on the Islands' high decks.
# - In the running game the ball is back in the park once, and stays while a fight is on.
# PLANT --plant-any-land -> any place without a way back counts, however small: the Islands' high decks take the ball away.

const Activities := preload("res://src/world/activities.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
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
	return SafeGround.behind(graph, node)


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
	var keeper := SafeGround.new(graph, opened[1], Vector2.ZERO, Vector3.BACK, func(_at: Vector2, _way: Vector3) -> bool: return true)
	var ball := Vector3(at.x, graph.py[ParkGraph.lattice_index(at.x, at.y)] + 1.0, at.y)
	var ticks := 0
	while not keeper.strayed() and ticks < LIMIT_S * hz:
		keeper.roll(1.0 / hz, ball, Vector3.RIGHT * speed, true, held)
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
	game.flow.enter_stage(2, Vector3.ZERO, false)
	var hz := Engine.physics_ticks_per_second
	for i in 3 * hz:
		await physics_frame
	for fight: bool in [true, false]:
		if fight:
			game.ctx.events.fight_phase_changed.emit("somebody", 1, 2)
		else:
			game.ctx.screen_busy.fight_over()
		var at: Vector2 = BEHIND[0]
		game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.y, 1.1), Vector3.ZERO)
		var before: Vector3 = game.player.ball_position()
		var after := -1.0
		var backs := 0
		for i in 9 * hz:
			await physics_frame
			var ball: Vector3 = game.player.ball_position()
			if ball.distance_to(before) > 8.0:
				backs += 1
				after = float(i) / hz if after < 0.0 else after
			before = ball
		if fight:
			_t.check("in a fight the ball stays where it is", backs == 0, "%d times, after %.1f s" % [backs, after])
		else:
			_t.check("without one it is back in the park once, after five seconds", backs == 1 and after > 4.5 and after < 6.5, "%d times, after %.1f s, now at %s" % [backs, after, before.round()])
			var graph = _open(WITH_LAND)[2]
			_t.check("and a way leads on from there", is_finite(graph.d_land[ParkGraph.lattice_index(before.x, before.z)]), str(before.round()))
	game.free()
	await process_frame
