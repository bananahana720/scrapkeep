extends RefCounted

# Finds places on a park's baked ground that let a ball in and not out, on the ground's own 2 m grid. The park graph
# stands its nodes 8 m apart, so a pit narrower than that holds one node or none and looks like the foot of a wall.
# CLIMB is 50 degrees. From standing the real ball rolls up a plane of 55, but out of ten corners whose gentlest side
# was 51 to 54 it found a way on 9 of 32 headings only, and a player who does not search is stuck there.
# A ball gets in from every node the graph reaches, and is out again on any node with a way on, or on a contraption that
# lifts it. Under open sky the net takes a ball that falls that far, so all below it is a way out. Solids that stand on
# the ground are not in the grid.

const GraphTool := preload("res://tools/park_graph.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")

const LIFTS := ["lift", "launcher", "thermal", "cable"]
const SIDE := 801
const STEP := 2.0
const HALF := 800.0
const CLIMB := 1.19
const NODE_OFF_M := 1.5
const HOPS := [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]


# A park's own baked ground and rows.
static func of_park(map_id: String) -> Dictionary:
	var bake := GraphTool.load_bake("res://assets/park/%s" % map_id)
	var holes: PackedByteArray = bake["holes"]
	var floors := PackedFloat32Array()
	floors.resize(SIDE * SIDE)
	floors.fill(INF)
	var n := 0
	for k in holes.size():
		if holes[k] == 1:
			floors[(k / (SIDE - 1)) * SIDE + k % (SIDE - 1)] = bake["under"][n]
			n += 1
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	var play: Array = park["play_rect"]
	var ways_out: Array[Vector3] = []
	for row: Dictionary in park["contraption_rows"]:
		if row["kind"] in LIFTS:
			var at: Array = row.get("from", row.get("at"))
			ways_out.append(Vector3(at[0], at[-1], row["radius"]))
	return {"net_y": float(park.get("air", {}).get("net_y", -INF)), "heights": bake["ground"], "floors": floors, "graph": GraphLoader.read("res://assets/park/%s/graph.bin" % map_id),
		"rect": Rect2(play[0], play[1], play[2], play[3]), "ways_out": ways_out}


# Every trap in what of_park() gives, as {"cells", "at" (its lowest point), "from", "to" (its box in x and z)}, the largest first.
static func find(land: Dictionary) -> Array:
	var y: PackedFloat32Array = land["heights"].duplicate()
	var floors: PackedFloat32Array = land["floors"]
	var graph = land["graph"]
	var rect: Rect2 = land["rect"]
	for k in floors.size():
		if is_finite(floors[k]):
			y[k] = floors[k]
	var inside := PackedByteArray()
	inside.resize(SIDE * SIDE)
	for j in range(maxi(1, int((rect.position.y + HALF) / STEP)), mini(SIDE - 1, int((rect.end.y + HALF) / STEP))):
		for i in range(maxi(1, int((rect.position.x + HALF) / STEP)), mini(SIDE - 1, int((rect.end.x + HALF) / STEP))):
			inside[j * SIDE + i] = 1
	var ins := PackedInt32Array()
	var outs := PackedInt32Array()
	for n in graph.node_count():
		var at: Vector3 = graph.position(n)
		var k := roundi((at.z + HALF) / STEP) * SIDE + roundi((at.x + HALF) / STEP)
		if graph.flags(n) & GraphLoader.OPEN == 0 or inside[k] == 0 or absf(y[k] - at.y) > NODE_OFF_M:
			continue
		if is_finite(graph.d_from[n]):
			ins.append(k)
		if is_finite(graph.d_land[n]):
			outs.append(k)
	for way: Vector3 in land["ways_out"]:
		var reach := ceili(way.z / STEP)
		for dj in range(-reach, reach + 1):
			for di in range(-reach, reach + 1):
				outs.append((roundi((way.y + HALF) / STEP) + dj) * SIDE + roundi((way.x + HALF) / STEP) + di)
	for k in y.size():
		if inside[k] == 1 and y[k] < land["net_y"]:
			outs.append(k)
	var reached := _spread(y, inside, ins, 1.0)
	var leaves := _spread(y, inside, outs, -1.0)
	var held := PackedByteArray()
	held.resize(SIDE * SIDE)
	for k in held.size():
		held[k] = int(reached[k] == 1 and leaves[k] == 0)
	return _pools(y, held)


# With way 1 every cell a ball gets to from `open`, with way -1 every cell it gets to `open` from.
static func _spread(y: PackedFloat32Array, inside: PackedByteArray, open: PackedInt32Array, way: float) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(SIDE * SIDE)
	for k in open:
		seen[k] = 1
	var hops := PackedInt32Array()
	var rises := PackedFloat32Array()
	for hop in HOPS:
		hops.append(hop[1] * SIDE + hop[0])
		rises.append(CLIMB * STEP * Vector2(hop[0], hop[1]).length())
	while not open.is_empty():
		var next := PackedInt32Array()
		for k in open:
			for h in 8:
				var to := k + hops[h]
				if seen[to] == 0 and inside[to] == 1 and (y[to] - y[k]) * way <= rises[h]:
					seen[to] = 1
					next.append(to)
		open = next
	return seen


static func _pools(y: PackedFloat32Array, held: PackedByteArray) -> Array:
	var out := []
	for first in held.size():
		if held[first] == 0:
			continue
		held[first] = 0
		var pool := PackedInt32Array([first])
		var low := first
		var box := Rect2(_flat(first), Vector2.ZERO)
		var i := 0
		while i < pool.size():
			var k := pool[i]
			i += 1
			box = box.expand(_flat(k))
			if y[k] < y[low]:
				low = k
			for hop in HOPS:
				var to: int = k + hop[1] * SIDE + hop[0]
				if held[to] == 1:
					held[to] = 0
					pool.append(to)
		out.append({"cells": pool.size(), "at": Vector3(_flat(low).x, y[low], _flat(low).y), "from": box.position, "to": box.end})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cells"] > b["cells"])
	return out


static func _flat(k: int) -> Vector2:
	return Vector2((k % SIDE) * STEP - HALF, floorf(k / float(SIDE)) * STEP - HALF)
