extends SceneTree

# The Dam's ground may not hold a pit a ball cannot roll out of. Stamps add, so two banks that nearly meet leave a
# gully with no way out, and nothing on screen says so until a player is in it.
#
# Water poured on the baked ground from the dam's toe shows it: the fill enters every cell at the lowest lip on the way
# in, and a cell's depth under that level is the climb a ball needs to get out. Every cell inside the play rect north of
# the toe that the stage graph can roll or fall into from the drop-in must be at most CLIMB_M deep. The two rim benches are the deepest places by design, bowls CLIMB_M covers.
#
# Planted: a 4 m gully behind the start, a 12 m wide, 9 m deep pit cut into the canal floor, and a ridge across the canal's mouth, must both fail.
# Evidence limit: the ground alone. It does not know models that stand on it, and it does not roll a ball.

const GraphTool := preload("res://tools/park_graph.gd")
const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

const MAP := "park_dam"
const TOE_Z := 468.0
const CLIMB_M := 4.5
const STEP_M := 0.05

var t := T.new("park_dam_traps_test")


func _initialize() -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % MAP)
	var side: int = ParkTerrain.SIDE
	var heights: PackedFloat32Array = GraphTool.load_bake(ParkTerrain.bake_dir(MAP))["ground"]
	if not t.check("the park and its baked ground load", map.ok and heights.size() == side * side):
		quit(t.verdict())
		return
	var graph = ParkGraph.read(ParkMap.graph_path_for(MAP + ".json"))
	var spawn: Array = map.park.spawn.at
	var open: PackedByteArray = graph.reach(PackedInt32Array([graph.nearest(Vector2(spawn[0], spawn[1]))]))
	var worst := deepest(heights, map.play_rect, open)
	t.check("no place north of the toe is more than %.1f m below its way out" % CLIMB_M, worst.depth <= CLIMB_M,
		"deepest %.1f m at %s" % [worst.depth, worst.at])
	var gully := heights.duplicate()
	_raise(gully, Rect2(116, -486, 32, 4), -20.0)
	t.check("planted: a 4 m gully behind the start, between two graph nodes, is found", deepest(gully, map.play_rect, open).depth > CLIMB_M)
	var canal := Vector2(map.park.park_rows.filter(func(r): return r.id == "headrace")[0].at[0], -20.0)
	var pit := heights.duplicate()
	_raise(pit, Rect2(canal - Vector2(6, 6), Vector2(12, 12)), -9.0)
	t.check("planted: a pit in the canal floor is found", deepest(pit, map.play_rect, open).depth > CLIMB_M)
	var dyke := heights.duplicate()
	_raise(dyke, Rect2(-790, 440, 1580, 6), 60.0)
	t.check("planted: a ridge across the way out is found", deepest(dyke, map.play_rect, open).depth > CLIMB_M)
	quit(t.verdict())


static func _raise(heights: PackedFloat32Array, box: Rect2, by: float) -> void:
	for z in range(int(box.position.y), int(box.end.y) + 1, 2):
		for x in range(int(box.position.x), int(box.end.x) + 1, 2):
			heights[_cell(x, z)] += by


static func _cell(x: float, z: float) -> int:
	return roundi((z + 800.0) / 2.0) * ParkTerrain.SIDE + roundi((x + 800.0) / 2.0)


# Any graph node a ball can reach within one 8 m step: a gully narrower than the graph's step has no node of its own.
static func _beside_open(open: PackedByteArray, at: Vector2) -> bool:
	for dz in [-8.0, 0.0, 8.0]:
		for dx in [-8.0, 0.0, 8.0]:
			if open[ParkGraph.lattice_index(at.x + dx, at.y + dz)] == 1:
				return true
	return false


# {depth, at}: the cell of `rect` north of the toe, beside a graph node set in `open`, that lies furthest below the lowest lip on its way to the toe.
static func deepest(heights: PackedFloat32Array, rect: Rect2, open: PackedByteArray) -> Dictionary:
	var side: int = ParkTerrain.SIDE
	var x0 := ceili((rect.position.x + 800.0) / 2.0)
	var x1 := floori((rect.end.x + 800.0) / 2.0)
	var z0 := ceili((rect.position.y + 800.0) / 2.0)
	var z1 := floori((TOE_Z + 800.0) / 2.0)
	var low := INF
	var high := -INF
	for h in heights:
		low = minf(low, h)
		high = maxf(high, h)
	var queues: Array[PackedInt32Array] = []
	queues.resize(int((high - low) / STEP_M) + 2)
	var seen := PackedByteArray()
	seen.resize(heights.size())
	for x in range(x0, x1 + 1):
		var c := z1 * side + x
		seen[c] = 1
		queues[int((heights[c] - low) / STEP_M)].append(c)
	var worst := {"depth": 0.0, "at": Vector2.ZERO}
	for level in queues.size():
		var i := 0
		# A cell below the level joins the queue being read, so its size is asked each time.
		while i < queues[level].size():
			var c := queues[level][i]
			i += 1
			var depth := low + level * STEP_M - heights[c]
			var x := c % side
			var z := c / side
			var at := Vector2(x, z) * 2.0 - Vector2(800, 800)
			if depth > worst.depth and _beside_open(open, at):
				worst = {"depth": depth, "at": at}
			for dz in range(maxi(z - 1, z0), mini(z + 1, z1) + 1):
				for dx in range(maxi(x - 1, x0), mini(x + 1, x1) + 1):
					var n := dz * side + dx
					# Sideways or ahead only: two walls that touch at a corner leave no room for a ball.
					if (dx == x or dz == z) and seen[n] == 0:
						seen[n] = 1
						queues[maxi(level, int((heights[n] - low) / STEP_M))].append(n)
	return worst
