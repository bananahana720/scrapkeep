extends SceneTree

# The roads in runner_rows.gd, ridden by the real ball in the real park, at 60, 90 and 120 Hz.
# (a) the ball reaches every point in order at 18 and at 25 m/s, and never stops on the way;
# (b) it rides the level part back as well, for a machine that turned round;
# (c) the stretch before the road, where the machine looks for the ball, is ridden like that too;
# (d) the road keeps clear of the Warden: nobody wakes it by chasing;
# (e) no stall, room or cache that a shift may draw stands on it.
# Planted: a road with one point moved 40 m off its ground is not ridden.
# smoke: solo timeout=900s

const Game := preload("res://src/game.gd")
const Activities := preload("res://src/world/activities.gd")
const PocketLibrary := preload("res://src/world/pockets/pocket_library.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RunnerRows := preload("res://src/world/runner_rows.gd")
const Route := preload("res://src/world/route.gd")
const RoadRider := preload("res://tests/support/road_rider.gd")

const RATES := [60, 90, 120]
const PACES := [18.0, 25.0]
# The slowest a ride may get, in a bend.
const ROLLS_MPS := 5.0
const RIDE_S := 90.0
const WARDEN_M := 150.0
# Half as wide as the machine.
const BESIDE_M := 3.0
# By road: which point is moved, and where to. Into the wall of the pit, and out over the edge of the deck.
const PLANTED := {"bench_cart": [13, Vector2(226, 12)], "deck_bucket": [12, Vector2(162, 24)]}
# Longer than the whole ride takes, or the clock alone would end it.
const PLANTED_S := 45.0

var _t := preload("res://tests/support/t.gd").new("runner_way_test")
var _game
var _rider: RoadRider


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_rider = RoadRider.new(_game)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	var hz := Engine.physics_ticks_per_second
	var seen := 0
	for stage in range(1, ParkDefs.COUNT + 1):
		var map = _game.ctx.terrain.map_for(stage)
		if map == null or not "park" in map:
			continue
		for row: Dictionary in RunnerRows.of(String(map.park.map)):
			seen += 1
			await _road(row, stage)
	Engine.physics_ticks_per_second = hz
	_t.eq("every road lies in a park that is played", seen, RunnerRows.ROWS.values().reduce(func(sum, rows): return sum + rows.size(), 0))
	_game.free()
	quit(_t.verdict())


func _road(row: Dictionary, stage: int) -> void:
	var id := String(row.id)
	var road := RunnerRows.road(row)
	var lead := RunnerRows.lead(row) + road.slice(0, 1)
	var back := road.slice(int(row.home))
	back.reverse()
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 20:
		await physics_frame
	var goal: Vector3 = _game.ctx.terrain.beacon_point(stage)
	var nearest := INF
	for i in range(1, road.size()):
		var spot := Geometry2D.get_closest_point_to_segment(Vector2(goal.x, goal.z), road[i - 1], road[i])
		nearest = minf(nearest, spot.distance_to(Vector2(goal.x, goal.z)))
	_t.check("%s keeps clear of the Warden" % id, nearest >= WARDEN_M, "%.0f m" % nearest)
	_drawn(id, _game.ctx.terrain.map(), lead + road.slice(1))
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for pace: float in PACES:
			await _ride("%s at %.0f m/s and %d Hz" % [id, pace, rate], road, pace)
			await _ride("%s back at %.0f m/s and %d Hz" % [id, pace, rate], back, pace)
			await _ride("%s, the stretch before its road, at %.0f m/s and %d Hz" % [id, pace, rate], lead, pace)
	Engine.physics_ticks_per_second = RATES[0]
	var plant: Array = PLANTED[id]
	road[plant[0]] = plant[1]
	var done := await _rider.ride(road, PACES[1], PLANTED_S)
	_t.check("%s with point %d moved off its ground is ridden up to there and no further" % [id, plant[0]], not done and _rider.reached == plant[0] - 1,
		"point %d after %.1f s" % [_rider.reached, _rider.seconds])


func _drawn(id: String, map, way: PackedVector2Array) -> void:
	var data := Activities.prepare_data(Activities.graph_path(String(map.park.map)), map, true)
	var squares: Array[Rect2] = []
	for node: int in data.pool:
		var at: Vector3 = data.graph.position(node)
		squares.append(_square(Vector2(at.x, at.z), PocketLibrary.FOOTPRINTS.large))
	for anchor: Dictionary in data.layout.anchors:
		for size: String in data.layout.fits[anchor.node]:
			squares.append(_square(anchor.at, PocketLibrary.FOOTPRINTS[size]))
	for anchor: Dictionary in data.layout.vertical_anchors:
		squares.append(_square(anchor.at, PocketDraw.CACHE_HALF * 2.0))
	var route := Route.new(way)
	var spots: Array = range(0, int(route.total), 2).map(func(d): return route.at(d))
	var on := squares.filter(func(square: Rect2): return spots.any(square.has_point))
	_t.check("%s: no stall, room or cache can be drawn on its road" % id, not squares.is_empty() and on.is_empty(), "%d of %d, the first %s" % [on.size(), squares.size(), on.slice(0, 1)])


func _square(at: Vector2, side: float) -> Rect2:
	return Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side).grow(BESIDE_M)


func _ride(label: String, road: PackedVector2Array, pace: float) -> void:
	var done := await _rider.ride(road, pace, RIDE_S)
	_t.check(label + " reaches every point", done, "point %d of %d after %.1f s" % [_rider.reached, road.size() - 1, _rider.seconds])
	_t.check(label + " never stops", _rider.slowest >= ROLLS_MPS, "%.1f m/s at %s" % [_rider.slowest, _rider.slowest_at.snapped(Vector3.ONE)])
	print("  %s: %.1f s, slowest %.1f m/s" % [label, _rider.seconds, _rider.slowest])
