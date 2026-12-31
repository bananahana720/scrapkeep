extends RefCounted

# The short search for a road (src/world/road_within.gd) says the same as the graph's own, in every park as it is baked:
# from places the ball can stand on to others 30 to 300 m off, with the limit the goal lamp asks for.
#
# PLANT --plant-tight-limit -> [park_dam: the short search says the same as the long one]

const LockRows := preload("res://src/world/lock_rows.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const RoadWithin := preload("res://src/world/road_within.gd")
const T := preload("res://tests/support/t.gd")

const SEED := 2081
const STARTS := 8
const GOALS := 60
# Of the goals of one start, no more than this many with the same answer are asked for.
const ALIKE := 9
const NEAR_M := 30.0
# As src/world/park_lead.gd asks. To load that file here would load the whole game with it.
const FAR_M := 300.0
const SHARE := 1.6
const MORE_M := 20.0
# At least this many pairs must be near by road, and as many a long way round.
const LEAST := 100


func run(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var near := 0
	var round_about := 0
	for id: String in LockRows.ROWS:
		if LockRows.park_first(id).is_empty():
			continue
		var graph: ParkGraph = ParkGraph.read("res://assets/park/%s/graph.bin" % id)
		var wrong := []
		for start in STARTS:
			var from := _place(graph, rng, Vector2.ZERO, ParkGraph.HALF_M)
			# One long search answers for all goals of this start.
			var road := graph.search(PackedInt32Array([graph.nearest(from)]), false, _limit(FAR_M))
			var asked := {true: 0, false: 0}
			for goal in GOALS:
				var to := _place(graph, rng, from, FAR_M)
				var most := _limit(from.distance_to(to))
				var want := road[graph.nearest(to)] <= most
				if asked[want] == ALIKE:
					continue
				asked[want] += 1
				near += int(want)
				round_about += int(not want)
				if RoadWithin.holds(graph, from, to, most * (0.8 if T.plant_active("--plant-tight-limit") else 1.0)) != want:
					wrong.append("%s to %s: %.2f m, limit %.2f" % [from, to, road[graph.nearest(to)], most])
		@warning_ignore("return_value_discarded")
		t.eq(id + ": the short search says the same as the long one", wrong, [])
	@warning_ignore("return_value_discarded")
	t.check("both answers come often", mini(near, round_about) >= LEAST, "%d near, %d a long way round" % [near, round_about])


static func _limit(straight: float) -> float:
	return straight * SHARE + MORE_M


# A place that the ball can come to from the arrival, this far from `middle` at most and not close to it.
static func _place(graph: ParkGraph, rng: RandomNumberGenerator, middle: Vector2, far: float) -> Vector2:
	while true:
		var at := middle + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(NEAR_M, far)
		if absf(at.x) < ParkGraph.HALF_M and absf(at.y) < ParkGraph.HALF_M and is_finite(graph.d_spawn(at)):
			return at
	return middle
