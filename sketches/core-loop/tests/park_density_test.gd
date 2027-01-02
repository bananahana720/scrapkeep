extends SceneTree

# Rule (design-v3/PARK.md section 8, "Two more stage tests"): no open play cell lies more than
# 80 m from a park row's footprint (start).
#
# Every baked park file runs: each src/world/park/<map_id>.json whose assets/park/<map_id>/
# bake.json and graph.bin exist. The open play cells are the graph's open nodes (graph.bin, the
# OPEN flag of src/world/park/park_graph.gd), decks included. Only nodes with finite distance from
# spawn are playable, even inside the rectangle. Count excluded open nodes separately. For each, the planar distance to
# the nearest park row footprint is taken: 0 inside, the rectangle or the inscribed ellipse of
# src/world/park/park_stamps.gd frame(), turned by yaw. A `ground` element row is the stage's
# canvas, not a park piece (PARK.md:82, "a plain ground row"); counting it would let the base
# plain, which covers the whole square, pass every stage, so ground rows are not counted.
# A stretch is empty when a ball finds nothing to do there. So the things it can ram, break, ride or
# fight that other tables hold (HIT_TABLES) count too, each as a point. Rock shapes, wear and props do not.
# The map fails when any open node lies farther than DENSITY_M; the worst node is printed.
#
# LEFT_ALONE names the places that stay empty on purpose, each with its reason. A name that holds no empty node is out
# of date and fails.
#
# Planted, on park_test: the same graph with only the first half of the counted rows fails.

const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")
const Stamps := preload("res://src/world/park/park_stamps.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")

const PARK_DIR := "res://src/world/park"
const OUT_DIR := "res://assets/park"
const FIXTURE := "park_test"

const DENSITY_M := 80.0    # PARK.md:529, "no open play cell lies more than 80 m from a park row's footprint (start)"
const CANVAS_ELEMENT := "ground"
const ELLIPSE_SAMPLES := 256
# The park whose middle has crates and caches where no park row stands.
const WITH_THINGS := "park_flume"
const HIT_TABLES: Array[String] = ["contraption_rows", "activity_rows", "destructible_rows"]
# Each `rect` is [west, north, width, depth] in the map's metres.
const LEFT_ALONE := {
	"park_dam": [{"rect": [260, 508, 16, 24], "why": "one corner above the crest, 5 m too far"}],
	"park_flume": [
		{"rect": [-524, -788, 128, 40], "why": "the bench behind the start: no robot ball comes within 100 m"},
		{"rect": [-292, -788, 72, 96], "why": "the bench behind the weir: no robot ball comes within 100 m"},
		{"rect": [-36, -316, 32, 32], "why": "the top of the rock wall over the trestles: no road leads up"},
		{"rect": [84, -172, 16, 24], "why": "the rim of the same wall"},
		{"rect": [500, 580, 24, 40], "why": "the corner behind the head house: no robot ball comes within 100 m"},
		{"rect": [316, 588, 64, 32], "why": "the map's edge behind the head house: robot balls pass 20 m off, higher up"},
	],
}

var t := T.new("park_density_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var maps := baked_maps()
	t.check("baked park files found", maps.size() > 0, "%d: %s" % [maps.size(), ", ".join(maps)])
	var played := range(1, ParkDefs.COUNT + 1).map(func(stage: int) -> String: return String(ParkDefs.of(stage)["map"]))
	for map_id in maps:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [PARK_DIR, map_id]))
		var graph = ParkGraph.read("%s/%s/graph.bin" % [OUT_DIR, map_id])
		if not t.check("%s graph.bin loads" % map_id, graph != null):
			continue
		var rows := counted_rows(park)
		# A park of land alone has nothing to be near to. None that is played may be one.
		if rows.is_empty():
			@warning_ignore("return_value_discarded")
			t.check("%s has only land, and no stage plays it" % map_id, not played.has(map_id))
			continue
		var left: Array = LEFT_ALONE.get(map_id, [])
		var things := hit_points(park)
		var r := measure(graph, rows, things, left)
		print("[density] map %s open %d (unreachable from spawn, left out: %d; left alone: %s) rows %d worst %.1f m at node %d (%.0f, %.1f, %.0f) nearest %s; over %.0f m: %d" % [
			map_id, r["open"], r["left_out"], r["alone"], rows.size(), r["worst"], r["node"], r["at"].x, r["at"].y, r["at"].z,
			r["nearest"], DENSITY_M, r["over"]])
		t.check("%s has open nodes" % map_id, r["open"] > 0, "%d" % r["open"])
		t.check("%s every open node within %.0f m of something to ride, hit or aim for" % [map_id, DENSITY_M], r["worst"] <= DENSITY_M,
			"worst %.1f m, %d nodes over" % [r["worst"], r["over"]])
		if map_id == WITH_THINGS:
			@warning_ignore("return_value_discarded")
			t.check("planted: %s without the things to hit has an empty stretch" % map_id, measure(graph, rows, PackedVector2Array(), left)["over"] > r["over"])
		for i in left.size():
			@warning_ignore("return_value_discarded")
			t.check("%s left alone: %s: still empty" % [map_id, left[i]["why"]], r["alone"][i] > 0)
		if map_id == FIXTURE:
			var half := rows.slice(0, rows.size() / 2)
			var p := measure(graph, half)
			print("[planted] %s with %d of %d rows: worst %.1f m at node %d, over %d" % [FIXTURE, half.size(), rows.size(), p["worst"], p["node"], p["over"]])
			t.check("planted half-row park fails the density rule", p["worst"] > DENSITY_M, "%.1f m" % p["worst"])
			var start: Vector3 = graph.position(graph.spawn_node)
			var sparse := rows.filter(func(row): return distance(row.frame, start.x, start.z) > DENSITY_M + 30.0)
			var empty := measure(graph, sparse)
			t.check("planted: a reachable empty stretch at spawn fails density", not sparse.is_empty()
				and empty.open == r.open and empty.over > 0 and empty.worst > DENSITY_M
				and is_finite(graph.d_spawn_node(empty.node)), "%.1f m at %s" % [empty.worst, empty.at])
	quit(t.verdict())


static func baked_maps() -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(PARK_DIR):
		if not name.ends_with(".json"):
			continue
		var map_id := name.get_basename()
		var dir := "%s/%s" % [OUT_DIR, map_id]
		if FileAccess.file_exists(dir + "/bake.json") and FileAccess.file_exists(dir + "/graph.bin"):
			out.append(map_id)
	out.sort()
	return out


# [{id, frame}] for every park row that is not the canvas.
static func counted_rows(park: Dictionary) -> Array:
	var out := []
	for row in park["park_rows"]:
		if String(row["element"]) == CANVAS_ELEMENT:
			continue
		out.append({"id": String(row["id"]), "frame": Stamps.frame(row)})
	return out


# Where a ball finds something of HIT_TABLES, seen from above.
static func hit_points(park: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for table in HIT_TABLES:
		for row: Dictionary in park.get(table, []):
			# A cable, a rail or a vent's run has its ends in park rows or in its own points.
			if not row.has("at"):
				continue
			var at: Array = row["at"]
			@warning_ignore("return_value_discarded")
			out.append(Vector2(float(at[0]), float(at[-1])))
	return out


# {open, left_out, alone, worst, node, at, nearest, over} over the graph's open play cells. `alone` counts the empty nodes
# of each place in `left`; they are not in `worst` and `over`.
static func measure(graph, rows: Array, things := PackedVector2Array(), left: Array = []) -> Dictionary:
	var r := {"open": 0, "left_out": 0, "worst": 0.0, "node": -1, "at": Vector3.ZERO, "nearest": "", "over": 0, "alone": left.map(func(_l: Dictionary) -> int: return 0)}
	var places := left.map(func(l: Dictionary) -> Rect2: return Rect2(l["rect"][0], l["rect"][1], l["rect"][2], l["rect"][3]))
	for n in graph.node_count():
		if graph.flags(n) & ParkGraph.OPEN == 0:
			continue
		var p: Vector3 = graph.position(n)
		if not is_finite(graph.d_spawn_node(n)):
			r["left_out"] += 1
			continue
		r["open"] += 1
		var best := INF
		var best_id := ""
		for row in rows:
			var d := distance(row["frame"], p.x, p.z, best)
			if d < best:
				best = d
				best_id = row["id"]
				if best == 0.0:
					break
		for thing in things:
			var d := thing.distance_to(Vector2(p.x, p.z))
			if d < best:
				best = d
				best_id = "a thing to hit at %s" % thing
		if best > DENSITY_M:
			var place := places.find_custom(func(rect: Rect2) -> bool: return rect.has_point(Vector2(p.x, p.z)))
			if place >= 0:
				r["alone"][place] += 1
				continue
			r["over"] += 1
		if best > r["worst"] or r["node"] < 0:
			r["worst"] = best
			r["node"] = n
			r["at"] = p
			r["nearest"] = best_id
	return r


# Planar distance from (x, z) to the footprint, 0 inside. `beat` skips the ellipse search when
# the rectangle that holds it is already no nearer.
static func distance(f: Dictionary, x: float, z: float, beat := INF) -> float:
	if Stamps.inside(f, x, z):
		return 0.0
	var rel: Vector2 = Vector2(x, z) - (f["at"] as Vector2)
	var u := rel.dot(f["along"])
	var v := rel.dot(f["across"])
	var hl: float = f["length"] * 0.5
	var hw: float = f["width"] * 0.5
	var box := Vector2(maxf(absf(u) - hl, 0.0), maxf(absf(v) - hw, 0.0)).length()
	if not f["ellipse"] or box >= beat:
		return box
	# The ellipse's nearest rim point, sampled: never nearer than the true distance.
	var best := INF
	for k in ELLIPSE_SAMPLES:
		var a := TAU * k / ELLIPSE_SAMPLES
		var d := Vector2(absf(u) - hl * cos(a), absf(v) - hw * sin(a)).length()
		best = minf(best, d)
	return best
