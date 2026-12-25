extends SceneTree

# Rule: no loose stone is solid, so a stone over 0.35 m may only lie where the wall
# already stops a ball, or sunk until no more than that is left to see, and never on a
# line the map is built around. Measured on the baked stones. A big stone moved 4 m out
# onto the floor, a sunk one lifted by 0.4 m and one put on a line must be caught.
# A park with "wall_stands" has slabs on posts along its walls, no two alike near each other and not in step;
# any other park has none.
# A park with "road_stones" has gravel along most of its roads' edges, with gaps, and all of it is small.
# None may lie under a model that lines the ground either, it would stick out through it.

const T := preload("res://tests/support/t.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const ParkRubble := preload("res://tools/park_rubble.gd")
const ParkSpill := preload("res://src/world/park/park_spill.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const FROM_M := 0.35
# How far a big stone may reach out over the floor before the wall.
const REACH_M := 1.0
const LINE_M := 3.0
# Above every ball and its camera arm's foot.
const SHELF_LEAST_M := 4.0
const ALIKE_M := 60.0
# Every place on a road's edge should have a stone this near, except in the gaps.
const GRAVEL_NEAR_M := 1.5

var t := T.new("rubble_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	t.check("a row's length runs along z", ParkRecipes.floor_of({"size": [476, 8, 46]}) == Vector2(46, 476))
	for map_id: String in ParkBake.ALL_MAPS:
		if not CliffSkin.has_bake(map_id):
			continue
		var dir := "res://assets/park/" + map_id
		var ground := Bake.read_ground(dir)
		var lines := _lines(dir + "/graph.bin")
		var stones := Rubble.read_stones(dir + "/rubble.bin")
		var bad := stones.filter(func(stone: Dictionary) -> bool: return stone.size >= FROM_M and not _may_lie(ground, lines, map_id, stone))
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		# Over open sky the walls have no foot, stones lie only on the few steps of the decks.
		var in_the_sky: bool = park.has("air")
		t.check("%s: big stones stay at a wall's foot and off the lines" % map_id, stones.size() > (300 if in_the_sky else 1000) and bad.is_empty(),
			"%d stones, %d wrong %s" % [stones.size(), bad.size(), bad.slice(0, 2)])
		_stands(map_id, stones, Rubble.has_stands(park))
		if park.get("road_stones", false):
			_gravel(map_id, ground, ParkRubble.roads_of(dir), stones)
		var linings: Array = park.park_rows.filter(ParkRecipes.lines_ground)
		var under := stones.filter(func(stone: Dictionary) -> bool: return _is_under(linings, Vector2(stone.x, stone.z)))
		t.check("%s: models line the ground in every park that has one" % map_id, in_the_sky or not linings.is_empty())
		if not linings.is_empty():
			t.check("%s: no stone lies under a model that lines the ground" % map_id, under.is_empty(), "%d models, stones %s" % [linings.size(), under.slice(0, 2)])
			t.check("%s: a stone under a lining is caught" % map_id, _is_under(linings, Vector2(linings[0].at[0], linings[0].at[1])))
		var big: Array = stones.filter(func(stone: Dictionary) -> bool: return stone.size >= 1.0 and _to_wall(ground, Vector2(stone.x, stone.z)) <= 0.0).slice(0, 200)
		var moved := 0
		for stone: Dictionary in big:
			var k := roundi((stone.z + CliffShape.HALF) / 2.0) * CliffShape.SIDE + roundi((stone.x + CliffShape.HALF) / 2.0)
			var out := -Vector2(ground.gx[k], ground.gz[k]).normalized() * 4.0
			if not _may_lie(ground, lines, map_id, {"x": stone.x + out.x, "y": stone.y, "z": stone.z + out.y, "size": stone.size, "kind": stone.kind}):
				moved += 1
		t.check("%s: stones moved 4 m out are caught" % map_id, moved > big.size() * 0.7, "%d of %d" % [moved, big.size()])
		var sunk: Array = stones.filter(func(stone: Dictionary) -> bool: return stone.size >= 1.0 and stone.kind < Rubble.STONES and _to_wall(ground, Vector2(stone.x, stone.z)) > REACH_M).slice(0, 200)
		var lifted := 0
		for stone: Dictionary in sunk:
			stone.y += 0.4
			if not _may_lie(ground, lines, map_id, stone):
				lifted += 1
		t.check("%s: sunk blocks lifted by 0.4 m are caught" % map_id, lifted > (5 if in_the_sky else 20) and lifted == sunk.size(), "%d of %d" % [lifted, sunk.size()])
		var on_line: Vector2 = lines.keys()[0]
		t.check("%s: a stone on a line is caught" % map_id, not _may_lie(ground, lines, map_id, {"x": on_line.x * LINE_M, "y": 0.0, "z": on_line.y * LINE_M, "size": 1.0, "kind": 0}))
	quit(t.verdict())


func _stands(map_id: String, stones: Array, wanted: bool) -> void:
	var shelves := stones.filter(func(stone: Dictionary) -> bool: return Rubble.SHELVES.has(int(stone.kind)))
	var posts := stones.filter(func(stone: Dictionary) -> bool: return stone.kind == Rubble.POST)
	if not wanted:
		t.check("%s: no slab on posts" % map_id, shelves.is_empty() and posts.is_empty(), "%d slabs" % shelves.size())
		return
	var gaps := shelves.map(func(a: Dictionary) -> int: return roundi(shelves.reduce(func(best: float, b: Dictionary) -> float: return best if is_same(a, b) else minf(best, _apart(a, b)), INF)))
	t.check("%s: slabs of one model stand %d m apart" % [map_id, ALIKE_M], shelves.size() > 10 and _alike(shelves) == 0, "%d slabs" % shelves.size())
	t.check("%s: slabs do not stand in step" % map_id, gaps.max() - gaps.min() > 20, str(gaps))
	t.check("%s: every slab has two posts or more" % map_id, shelves.all(func(a: Dictionary) -> bool: return posts.filter(func(b: Dictionary) -> bool: return _apart(a, b) < 5.0).size() >= 2))
	var same := shelves.map(func(stone: Dictionary) -> Dictionary: return stone.merged({"kind": Rubble.SHELVES[0]}, true))
	t.check("%s: slabs all of one model are caught" % map_id, _alike(same) > 0)


func _gravel(map_id: String, ground: CliffShape.Ground, roads: PackedFloat32Array, stones: Array) -> void:
	var small := stones.filter(func(stone: Dictionary) -> bool: return stone.size < FROM_M)
	var off_road := small.filter(func(stone: Dictionary) -> bool: return ParkSpill.height(roads, Vector2(stone.x, stone.z)) > ParkRubble.EDGE_M.w)
	var share := _lined(ground, roads, small)
	var bare := _lined(ground, roads, off_road)
	t.check("%s: gravel lies along the roads' edges, with gaps" % map_id, share > 0.4 and share < 0.95, "%.2f of the edge" % share)
	t.check("%s: edges without their gravel are caught" % map_id, bare < 0.4, "%.2f of the edge" % bare)


# The share of the roads' edges, away from any wall, that has a stone near.
func _lined(ground: CliffShape.Ground, roads: PackedFloat32Array, stones: Array) -> float:
	var near := {}
	for stone: Dictionary in stones:
		near[Vector2i((Vector2(stone.x, stone.z) / GRAVEL_NEAR_M).floor())] = true
	var edge := 0
	var lined := 0
	for k in range(0, roads.size(), 7):
		var at := Vector2(k % CliffShape.SIDE, k / CliffShape.SIDE) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF
		if roads[k] < ParkRubble.EDGE_M.y or roads[k] > ParkRubble.EDGE_M.z or absf(at.x) > 780.0 or absf(at.y) > 780.0 or _to_wall(ground, at) < INF:
			continue
		edge += 1
		var cell := Vector2i((at / GRAVEL_NEAR_M).floor())
		for dz in range(-1, 2):
			if range(-1, 2).any(func(dx: int) -> bool: return near.has(cell + Vector2i(dx, dz))):
				lined += 1
				break
	return float(lined) / maxf(edge, 1.0)


func _apart(a: Dictionary, b: Dictionary) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _alike(shelves: Array) -> int:
	var out := 0
	for n in shelves.size():
		for k in n:
			if shelves[n].kind == shelves[k].kind and _apart(shelves[n], shelves[k]) < ALIKE_M:
				out += 1
	return out


func _lines(path: String) -> Dictionary:
	var out := {}
	var graph = ParkGraph.read(path)
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.LINE != 0:
			var at: Vector3 = graph.position(node)
			out[Vector2(roundf(at.x / LINE_M), roundf(at.z / LINE_M))] = true
	return out


func _may_lie(ground: CliffShape.Ground, lines: Dictionary, map_id: String, stone: Dictionary) -> bool:
	if lines.has(Vector2(roundf(stone.x / LINE_M), roundf(stone.z / LINE_M))):
		return false
	if Rubble.SHELVES.has(int(stone.kind)):
		return stone.y - ParkSpill.height(ground.heights, Vector2(stone.x, stone.z)) > SHELF_LEAST_M or _to_wall(ground, Vector2(stone.x, stone.z)) <= 0.0
	# A heap is as deep as 0.65 of its length, any other stone may lie any way round.
	var half: float = stone.size * (0.06 if stone.kind == Rubble.POST else 0.32 if stone.kind >= Rubble.SCREE else 0.5)
	return _to_wall(ground, Vector2(stone.x, stone.z)) <= maxf(REACH_M - half, 0.05) or stone.kind < Rubble.STONES and _shows(ground, map_id, stone) <= FROM_M


func _is_under(linings: Array, at: Vector2) -> bool:
	for row: Dictionary in linings:
		var off := (at - Vector2(row.at[0], row.at[1])).rotated(deg_to_rad(row.yaw_deg)).abs()
		var half := ParkRecipes.floor_of(row) * 0.5
		if off.x < half.x and off.y < half.y:
			return true
	return false


# How far a block stands out of the ground on its lower side.
func _shows(ground: CliffShape.Ground, map_id: String, stone: Dictionary) -> float:
	var at := Vector2(stone.x, stone.z)
	var low := INF
	for turn in 8:
		low = minf(low, ParkSpill.height(ground.heights, at + Vector2.from_angle(turn * PI / 4.0) * stone.size * 0.4))
	return stone.y + stone.size * Rubble.rise_of(map_id, stone.kind) - low


# Metres over the floor to the nearest steep cell, below zero on the wall itself.
func _to_wall(ground: CliffShape.Ground, at: Vector2) -> float:
	var cell := Vector2i(((at + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).floor())
	var best := INF
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var k := (cell.y + dz) * CliffShape.SIDE + cell.x + dx
			if ground.hem[k] != CliffShape.ON_WALL or ground.hem[k + 1] != CliffShape.ON_WALL \
					or ground.hem[k + CliffShape.SIDE] != CliffShape.ON_WALL or ground.hem[k + CliffShape.SIDE + 1] != CliffShape.ON_WALL:
				continue
			var low := Vector2(cell + Vector2i(dx, dz)) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF
			var near := at.clamp(low, low + Vector2.ONE * CliffShape.STEP)
			if near == at:
				return -at.distance_to(low + Vector2.ONE * CliffShape.STEP * 0.5)
			best = minf(best, near.distance_to(at))
	return best
