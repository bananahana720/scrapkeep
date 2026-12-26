extends SceneTree

const T := preload("res://tests/support/t.gd")
const NeutralWorks := preload("res://src/world/neutral_works.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkGraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")

# No works truck, its round or its blow reaches into the ground of a landmark's fight, in any park, on any seed:
# (a) the ground is held against each circle by itself: reach_m round the beacon and round every place the boss stands,
#     and out to the dock and the gates;
# (b) every park keeps its trucks, and the same seed puts them on the same places;
# (c) a park with hardly any room puts them where the search below the tries finds some, and one with none has none.

const PARK_DIR := "res://src/world/park"
const BAKE_DIR := "res://assets/park/%s"
const SEEDS := 200
const LEAST_M := 28.0
const HARM_M := NeutralWorks.PATROL_RADIUS + NeutralWorks.SURGE_RADIUS
const SLACK_M := 0.01
const FAR := Vector3(9000.0, 0.0, 9000.0)

var t := T.new("neutral_works_fight_clear_test")
var _works: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_works = NeutralWorks.new()
	root.add_child(_works)
	var parks := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		if not file.begins_with("park_") or not file.ends_with(".json"):
			continue
		var map := ParkMap.new("%s/%s" % [PARK_DIR, file])
		if map.ok and map.park.has("landmark"):
			parks += 1
			_check_park(map)
	t.check("there are parks to judge", parks >= 6, str(parks))
	_check_little_room()
	_works.free()
	quit(t.verdict())


func _check_park(map) -> void:
	var id: String = map.title
	var mark: Dictionary = map.park["landmark"]
	t.check("%s says how far its fight reaches" % id, float(mark.get("reach_m", 0.0)) > 0.0)
	var bake: Dictionary = ParkGraphTool.load_bake(BAKE_DIR % id)
	if not t.check("%s has its ground" % id, bake["errors"].is_empty(), str(bake["errors"])):
		return
	var ground: PackedFloat32Array = bake["ground"]
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground, x, z)
	var stage := int(ParkSchema.map_stage().get(id, 1))
	var circles := _circles(mark)
	var counts := {}
	var in_fight := 0
	var nearest := INF
	var first: Array = []
	for run_seed in SEEDS:
		var at := _places(run_seed, stage, map, height)
		first.append(at)
		counts[at.size()] = int(counts.get(at.size(), 0)) + 1
		for spot in at:
			nearest = minf(nearest, spot.distance_to(map.beacon))
			if _in_fight(spot, circles):
				in_fight += 1
	t.check("%s: no truck, round or blow in the fight" % id, in_fight == 0,
		"%d trucks inside, nearest %.1f m, trucks by seeds %s" % [in_fight, nearest, counts])
	t.check("%s keeps two or three trucks on every seed" % id,
		counts.keys().all(func(n: int) -> bool: return n >= NeutralWorks.MIN_COUNT and n <= NeutralWorks.MAX_COUNT), str(counts))
	var same := true
	for run_seed in range(SEEDS - 1, -1, -20):
		same = same and _places(run_seed, stage, map, height) == first[run_seed]
	t.check("%s: a seed has its places" % id, same)
	_check_round(id, map, circles, height, stage)
	# Planted: a truck where the old 28 m allowed one.
	var old: Vector2 = map.beacon + Vector2(0.0, -LEAST_M - 0.5)
	t.check("%s planted: a truck 28.5 m from the beacon is caught" % id, _in_fight(old, circles))


# Driven round once, a truck's blow never crosses the line either.
func _check_round(id: String, map, circles: Array, height: Callable, stage: int) -> void:
	_works.build(0, stage, map, {"height": height, "no_visuals": true})
	var least := INF
	for _i in 170:
		_works.step(0.1, FAR, Vector3.ZERO, 14.0)
		for i in _works.hauler_count():
			var at: Vector3 = _works.hauler_position(i)
			for circle: Array in circles:
				least = minf(least, Vector2(at.x, at.z).distance_to(circle[0]) - circle[1] - NeutralWorks.SURGE_RADIUS)
	t.check("%s: a truck on its round keeps its blow out" % id, least >= -SLACK_M, "%.2f m to spare" % least)


# In a square park the fight leaves only the corners, so the tries alone often miss them.
func _check_little_room() -> void:
	var most := 0
	var few := 0
	var in_fight := 0
	for reach: float in [87.0, 200.0]:
		var mark := {"beacon": [0.0, 0.0], "reach_m": reach}
		var map := {"park": {"spawn": {"at": [500.0, 500.0]}, "landmark": mark}, "play_rect": Rect2(-100.0, -100.0, 200.0, 200.0)}
		for run_seed in SEEDS:
			var at := _places(run_seed, 1, map, func(_x: float, _z: float) -> float: return 0.0)
			for spot in at:
				if _in_fight(spot, _circles(mark)):
					in_fight += 1
			if reach > 100.0:
				most = maxi(most, at.size())
			elif at.size() < NeutralWorks.MIN_COUNT:
				few += 1
	t.eq("little room: no truck in the fight", in_fight, 0)
	t.eq("little room: the corners still take two trucks on every seed", few, 0)
	t.eq("no room: no truck", most, 0)


# Each place with how far the fight reaches from it.
func _circles(mark: Dictionary) -> Array:
	var beacon := Vector2(mark["beacon"][0], mark["beacon"][1])
	var reach := float(mark["reach_m"])
	var out := [[beacon, maxf(LEAST_M, reach)]]
	var warden: Dictionary = mark.get("warden", {})
	for post: Array in [warden.get("anchor", [])] + (warden.get("path", []) as Array):
		if not post.is_empty():
			out.append([Vector2(post[0], post[2]), reach])
	for place: Dictionary in [mark.get("bay_dock", {})] + (mark.get("gate_slots", []) as Array):
		if place.has("at"):
			out.append([beacon, beacon.distance_to(Vector2(place["at"][0], place["at"][1]))])
	return out


func _in_fight(at: Vector2, circles: Array) -> bool:
	return circles.any(func(circle: Array) -> bool: return at.distance_to(circle[0]) < circle[1] + HARM_M - SLACK_M)


func _places(run_seed: int, stage: int, map: Variant, height: Callable) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in _works.build(run_seed, stage, map, {"height": height, "no_visuals": true}):
		var at: Vector3 = _works.hauler_position(i)
		out.append(Vector2(at.x, at.z))
	return out
