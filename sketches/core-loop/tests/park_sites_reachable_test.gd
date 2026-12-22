extends SceneTree

# Verifies that every cache, relay, ward, crate, risk site (relic spot), activity and secret in a
# park stands on ground that stays (inside play_rect, not on a hole cell) and can be reached by
# rolling (an open node in graph.bin within REACH_RADIUS_M with finite distance from spawn).
# In a park with open sky a ball reaches most places on its sail, so the graph's glide edges must be flights a ball can
# make: a glide row starts on a deck's lip or at the end of a cable, and its far end is a deck no higher than the sail
# still holds there (SAIL_SINK measured over 71, 145 and 237 m from a 20 m/s start; AIR_JUMP_M is the jump that opens it).
# Fails on planted buried/outside and cut-off points, and on planted glides no ball can make. Asserts park_sinkhole and
# every park with open sky strictly and prints any failures in the others.

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Secrets := preload("res://src/core/secrets.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const REACH_RADIUS_M := 28.0
const STEP := 2.0
const CELLS := 800
const HALF := 800.0
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const SAIL_SINK := 0.135
const AIR_JUMP_M := 4.0
const CABLE_END_M := 12.0

var t := T.new("park_sites_reachable_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id in PARKS:
		var issues := _audit_park(map_id)
		var sky: bool = ParkMap.new("res://src/world/park/%s.json" % map_id).sky_below() > -INF
		if sky:
			_glides(map_id)
		if map_id == "park_sinkhole" or sky:
			t.check("%s: every cache/relay/ward/crate/relic/secret stands on reachable ground" % map_id,
				issues.is_empty(), "\n".join(issues))
		else:
			if issues.is_empty():
				print("park_sites_reachable_test: %s OK (0 issues)" % map_id)
			else:
				print("park_sites_reachable_test: %s HAS %d ISSUES (listed only):" % [map_id, issues.size()])
				for line in issues:
					print("  - " + line)

	# Planted faults on park_sinkhole: one outside/buried point and one cut-off point must fail.
	var sink_park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var sink_graph = GraphLoader.read("res://assets/park/park_sinkhole/graph.bin")
	var sink_holes := FileAccess.get_file_as_bytes("res://assets/park/park_sinkhole/holes.bin")
	var sink_ground := ParkGround.ground("park_sinkhole")
	var outside_err := _check_point("planted_outside", Vector2(-600, -700), sink_park, sink_graph, sink_holes, sink_ground)
	t.check("plant: a buried/outside site fails", not outside_err.is_empty(), outside_err)
	var rim_err := _check_point("planted_buried_rim", Vector2(0, -730), sink_park, sink_graph, sink_holes, sink_ground)
	t.check("plant: a site buried under rim_wall_north fails", not rim_err.is_empty(), rim_err)

	quit(t.verdict())


func _glides(map_id: String) -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
	var ground := ParkGround.ground(map_id)
	var glides: Array = map.park["park_rows"].filter(func(row: Dictionary) -> bool: return row["verb"] == "glide")
	t.check("%s: its open sky has glides" % map_id, not glides.is_empty())
	for row: Dictionary in glides:
		var why := _glide_error(row, map, ground)
		t.check("%s: %s is a flight a ball can make" % [map_id, row["id"]], why == "", why)
	var long: Dictionary = glides[0].duplicate(true)
	long["size"][0] = float(long["size"][0]) + 400.0
	t.check("plant: a glide that ends over open sky fails", _glide_error(long, map, ground) != "")
	var back: Dictionary = glides[0].duplicate(true)
	back["yaw_deg"] = float(back["yaw_deg"]) + 180.0
	t.check("plant: a glide up to a higher deck fails", _glide_error(back, map, ground) != "")
	var adrift: Dictionary = glides[0].duplicate(true)
	adrift["at"][0] = float(adrift["at"][0]) + 150.0
	t.check("plant: a glide that starts over open sky fails", _glide_error(adrift, map, ground) != "")


func _glide_error(row: Dictionary, map, ground: Callable) -> String:
	var way: Vector3 = ParkMap.facing(float(row["yaw_deg"]))
	var half := Vector2(way.x, way.z) * float(row["size"][0]) * 0.5
	var from: Vector2 = _at(row) - half
	var to: Vector2 = _at(row) + half
	var start := float(ground.call(from.x, from.y))
	if start < map.sky_below():
		start = -INF
		for line in map.contraptions:
			if line["kind"] == "cable" and Vector2(line["to"].x, line["to"].z).distance_to(from) <= CABLE_END_M:
				start = maxf(start, line["to"].y)
		if start == -INF:
			return "starts at %s over open sky, with no cable end there" % from
	var end := float(ground.call(to.x, to.y))
	if end < map.sky_below():
		return "ends at %s over open sky" % to
	var held := start + AIR_JUMP_M - half.length() * 2.0 * SAIL_SINK
	return "" if end <= held else "ends on a deck at %.1f, and the sail is down to %.1f there" % [end, held]


static func _at(row: Dictionary) -> Vector2:
	return Vector2(float(row["at"][0]), float(row["at"][1]))


func _audit_park(map_id: String) -> Array[String]:
	var park_path := "res://src/world/park/%s.json" % map_id
	var baked := "res://assets/park/%s" % map_id
	var park = JSON.parse_string(FileAccess.get_file_as_string(park_path))
	var graph = GraphLoader.read(baked + "/graph.bin")
	var holes := FileAccess.get_file_as_bytes(baked + "/holes.bin")
	var out: Array[String] = []
	if not (park is Dictionary) or graph == null or holes.size() != CELLS * CELLS:
		out.append("%s: failed to load park/graph/holes" % map_id)
		return out

	var sites := []
	for act in park.get("activity_rows", []):
		sites.append(["activity:" + String(act["id"]), Vector2(float(act["at"][0]), float(act["at"][1]))])
	for surv in park.get("survival_rows", []):
		sites.append(["survival:" + String(surv["id"]), Vector2(float(surv["at"][0]), float(surv["at"][1]))])
	for room_id in Secrets.ROOMS:
		var room: Dictionary = Secrets.ROOMS[room_id]
		if room["map"] == map_id:
			sites.append(["room:" + room_id, Vector2(room["at"][0], room["at"][1])])
	for cage in park.get("rescue_rows", []):
		sites.append(["rescue:" + String(cage["id"]), Vector2(float(cage["at"][0]), float(cage["at"][1]))])
	var rows := {}
	for row in park["park_rows"]:
		rows[String(row["id"])] = row
	for table in ["event_rows", "home_rows"]:
		for row in park.get(table, []):
			if row.get("kind") == "cave_in":
				continue  # the event digs the hole its site is
			if not rows.has(String(row["site"])):
				out.append("%s %s names no park row: %s" % [table, row["id"], row["site"]])
				continue
			var at: Array = row.get("post", rows[String(row["site"])])["at"]
			if row.get("kind") == "collapse":
				at = row["effect"]["face"]["at"]  # the fall itself makes the way up to its site
			sites.append(["%s:%s" % [table, row["id"]], Vector2(float(at[0]), float(at[1]))])
	for place in ParkDefs.PARK_PLACEMENTS.get(map_id, []):
		sites.append(["placement:" + String(place["id"]), place["at"] as Vector2])
	if ParkDefs.PARK_RELIC_SPOTS.has(map_id):
		sites.append(["relic_spot", ParkDefs.PARK_RELIC_SPOTS[map_id] as Vector2])
	for fid in ParkDefs.WORLD_FINDS:
		var f: Dictionary = ParkDefs.WORLD_FINDS[fid]
		if f.get("map") == map_id:
			for i in (f.get("spots", []) as Array).size():
				var sp: Dictionary = f["spots"][i]
				sites.append(["find:%s[%d]" % [fid, i], Vector2(float(sp["at"][0]), float(sp["at"][1]))])
	for fid in Secrets.FINDS:
		var f: Dictionary = Secrets.FINDS[fid]
		if f.get("map") == map_id:
			for i in (f.get("spots", []) as Array).size():
				var sp: Dictionary = f["spots"][i]
				sites.append(["find:%s[%d]" % [fid, i], Vector2(float(sp["at"][0]), float(sp["at"][1]))])
	for rid in Secrets.STAGE_ROOMS:
		var rm: Dictionary = Secrets.STAGE_ROOMS[rid]
		if rm.get("map") == map_id:
			sites.append(["secret_room:" + rid, Vector2(float(rm["at"][0]), float(rm["at"][1]))])
	for wid in Secrets.WARDS:
		var w: Dictionary = Secrets.WARDS[wid]
		var world_for := {"park_dam": 1, "park_flume": 1, "park_pit": 2, "park_sinkhole": 2, "park_islands": 3, "park_crown": 3}
		if int(w.get("world", 0)) == int(world_for.get(map_id, -1)):
			# Check only if its site belongs to this park.
			var has_site := false
			for pr in park.get("park_rows", []):
				if String(pr["id"]) == String(w["site"]):
					has_site = true
					break
			if has_site:
				sites.append(["ward:" + wid, Vector2(float(w["at"][0]), float(w["at"][1]))])
			elif map_id == "park_sinkhole" and wid == "sinkhole_cone_ward":
				out.append("ward:%s references missing site %s" % [wid, w["site"]])

	var ground := ParkGround.ground(map_id)
	for item in sites:
		var err := _check_point(item[0], item[1], park, graph, holes, ground)
		if not err.is_empty():
			out.append(err)
	return out


func _check_point(label: String, at: Vector2, park: Dictionary, graph, holes: PackedByteArray, ground: Callable) -> String:
	var pr: Array = park["play_rect"]
	var rect := Rect2(float(pr[0]), float(pr[1]), float(pr[2]), float(pr[3]))
	if not rect.has_point(at):
		return "%s at %s is outside play_rect %s" % [label, at, rect]
	var cx := int(floor((at.x + HALF) / STEP))
	var cz := int(floor((at.y + HALF) / STEP))
	if cx < 0 or cx >= CELLS or cz < 0 or cz >= CELLS:
		return "%s at %s is outside terrain grid" % [label, at]
	if holes[cz * CELLS + cx] != 0:
		return "%s at %s sits on a hole cell" % [label, at]
	# Asked at the ground's own height: beside a cliff the nearest node to height 0 is the one at its foot.
	var node: int = graph.nearest(Vector3(at.x, float(ground.call(at.x, at.y)), at.y))
	if node < 0:
		return "%s at %s has no graph node" % [label, at]
	var np: Vector3 = graph.position(node)
	var dist_xz := Vector2(np.x, np.z).distance_to(at)
	if dist_xz > REACH_RADIUS_M:
		return "%s at %s nearest open node is %.1f m away (> %.1f m)" % [label, at, dist_xz, REACH_RADIUS_M]
	var d_spawn: float = graph.d_spawn_node(node)
	if not is_finite(d_spawn) or d_spawn < 0.0:
		return "%s at %s is unreachable from spawn (d_spawn=%s)" % [label, at, str(d_spawn)]
	return ""
