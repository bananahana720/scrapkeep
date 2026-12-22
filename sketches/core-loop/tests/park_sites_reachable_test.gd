extends SceneTree

# Verifies that every cache, relay, ward, crate, risk site (relic spot), activity and secret in a
# park stands on ground that stays (inside play_rect, not on a hole cell) and can be reached by
# rolling (an open node in graph.bin within REACH_RADIUS_M with finite distance from spawn), in all
# six parks, and that every ward names a row of a park in its own world.
# Planted: a point outside the play area and a point under a rim wall.

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const RiskSites := preload("res://src/world/park/risk_sites.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const REACH_RADIUS_M := 28.0
const STEP := 2.0
const CELLS := 800
const HALF := 800.0

const WORLD_OF := {"park_dam": 1, "park_flume": 1, "park_pit": 2, "park_sinkhole": 2, "park_islands": 3, "park_crown": 3}

var t := T.new("park_sites_reachable_test")
var _wards_placed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id in PARKS:
		var issues := _audit_park(map_id)
		t.check("%s: every cache/relay/ward/crate/relic/secret stands on reachable ground" % map_id,
			issues.is_empty(), "\n".join(issues))
	for wid in Secrets.WARDS:
		t.check("ward %s stands at a row of its world" % wid, _wards_placed.has(wid), str(Secrets.WARDS[wid]["site"]))

	# Planted faults on park_sinkhole: one outside/buried point and one cut-off point must fail.
	var sink_park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var sink_graph = GraphLoader.read("res://assets/park/park_sinkhole/graph.bin")
	var sink_holes := FileAccess.get_file_as_bytes("res://assets/park/park_sinkhole/holes.bin")
	var outside_err := _check_point("planted_outside", Vector2(-600, -700), sink_park, sink_graph, sink_holes)
	t.check("plant: a buried/outside site fails", not outside_err.is_empty(), outside_err)
	var rim_err := _check_point("planted_buried_rim", Vector2(0, -730), sink_park, sink_graph, sink_holes)
	t.check("plant: a site buried under rim_wall_north fails", not rim_err.is_empty(), rim_err)

	quit(t.verdict())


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
	var rooms := Secrets.all_rooms()
	rooms["clock_door"] = Secrets.DOOR
	for rid in rooms:
		var rm: Dictionary = rooms[rid]
		if rm.get("map") == map_id:
			sites.append(["secret_room:" + rid, Vector2(float(rm["at"][0]), float(rm["at"][1]))])
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		var trail: Array = node["spots"].get(map_id, []) if node.has("spots") else []
		for i in trail.size():
			sites.append(["trail:%s[%d]" % [node["id"], i], Vector2(float(trail[i]["at"][0]), float(trail[i]["at"][1]))])
	for payload: Dictionary in RiskSites.risk_payloads(map_id, park):
		sites.append(["risk:" + String(payload["id"]), payload["at"]])
	for ward: Dictionary in Secrets.ward_sites(park):
		if ward["world"] == WORLD_OF[map_id]:
			_wards_placed[ward["id"]] = true
			sites.append(["ward:" + String(ward["id"]), ward["at"]])

	for item in sites:
		var err := _check_point(item[0], item[1], park, graph, holes)
		if not err.is_empty():
			out.append(err)
	return out


func _check_point(label: String, at: Vector2, park: Dictionary, graph, holes: PackedByteArray) -> String:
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
	var node: int = graph.nearest(Vector3(at.x, 0.0, at.y))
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
