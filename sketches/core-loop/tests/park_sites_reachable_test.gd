extends SceneTree

# Verifies that every cache, relay, ward, crate, risk site (relic spot), activity and secret in a
# park stands on ground that stays (inside play_rect, not on a hole cell) and can be reached by
# rolling (an open node in graph.bin within REACH_RADIUS_M with finite distance from spawn), in all
# six parks, and that every ward names a row of a park in its own world.
# Planted: a point outside the play area and a point under a rim wall.
# Every contraption a ball has to get to (KINDS, and each strip of a glaze) is held to more, in all six parks: its start must be met by a ball
# without a hook, in plan and in height. A ball meets a start when it
#   - rolls or jumps into it from ground or a row the graph reaches, or drops onto it from reached ground above;
#   - is handed to it by a lift, a launcher's landing, an updraft or a cable's end that is itself met.
# UNMET names the starts no ball meets today, each with who fixes it. It is printed on every run and can only
# shrink: a start that is not on it fails, and so does a name on it that is met again.

const T := preload("res://tests/support/t.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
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
const KINDS := ["cable", "launcher", "lift", "thermal"]
const JUMP_M := 3.25
const BALL_R := 1.0
const NODE_GAP_M := 6.0
const DROP_FROM_M := 12.0
const DROP_MAX_M := 14.0
const UNMET := {
	"park_dam/intake_domes_zip": "the Dam's builder",
	"park_flume/bend_zip": "the Flume's builder",
	"park_flume/salvage_overlook_zip": "the Flume's builder",
	"park_flume/penstock_sky_zip": "the Flume's builder",
	"park_islands/roost_thermal": "the Islands' builder",
	"park_islands/roost_line": "the Islands' builder",
	"park_islands/fin_thermal_tram": "the Islands' builder",
	"park_islands/mooring_anvil_tram": "the Islands' builder",
	"park_islands/lens_dunk_cable": "the Islands' builder",
	"park_islands/west_wing_signal_cable": "the Islands' builder",
	"park_crown/gauntlet_updraft": "the Crown's builder",
	"park_crown/signal_wire": "the Crown's builder",
	"park_crown/hoodoo_thermal_wire": "the Crown's builder",
	"park_crown/needle_thermal_wire": "the Crown's builder",
	"park_crown/gauntlet_dunk_wire": "the Crown's builder",
}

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

	_audit_starts()
	quit(t.verdict())


func _audit_starts() -> void:
	var listed := UNMET.keys()
	for map_id in PARKS:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var unmet := unmet_starts(park, map_id)
		var fresh := []
		for id: String in unmet:
			var key := "%s/%s" % [map_id, id]
			if UNMET.has(key):
				listed.erase(key)
				print("park_sites_reachable_test: known, %s: %s (%s)" % [UNMET[key], key, unmet[id]])
			else:
				fresh.append("%s %s" % [id, unmet[id]])
		t.check("%s: a ball meets the start of every contraption" % map_id, fresh.is_empty(), "\n".join(fresh))
	t.check("every name on the known list is still unmet", listed.is_empty(), "take off: %s" % str(listed))

	var sink: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var rows: Array = sink["contraption_rows"]
	var plants := {
		"planted_caisson_gallery_zip": [130.0, 2.5, 310.0],
		"planted_too_high": [0.0, -75.0, -20.0],
		"planted_under_ground": [0.0, -110.0, -20.0],
	}
	for id: String in plants:
		rows.append({"id": id, "kind": "cable", "from": plants[id], "to": [46.0, -97.0, 315.0], "radius": 4.0})
	rows.append({"id": "planted_pinnacle_lift", "kind": "lift", "at": [130.0, 310.0], "radius": 4.5, "rise": 20.0})
	var caught := unmet_starts(sink, "park_sinkhole")
	for id in plants.keys() + ["planted_pinnacle_lift"]:
		t.check("plant: %s is unmet" % id, caught.has(id), str(caught.get(id, "met")))


static func unmet_starts(park: Dictionary, map_id: String) -> Dictionary:
	var graph = GraphLoader.read("res://assets/park/%s/graph.bin" % map_id)
	var ground: Callable = ParkGround.ground(map_id)
	var pr: Array = park["play_rect"]
	var rect := Rect2(pr[0], pr[1], pr[2], pr[3])
	var waiting := {}
	var hands := []
	for row: Dictionary in park["contraption_rows"]:
		if row["kind"] == "glaze":
			for i in (row["strips"] as Array).size():
				var strip: Array = row["strips"][i]
				waiting["%s[%d]" % [row["id"], i]] = [{"kind": "glaze", "radius": float(strip[5])},
					Vector3(strip[0], float(ground.call(strip[0], strip[1])) + BALL_R, strip[1])]
		if not KINDS.has(row["kind"]):
			continue
		var at: Array = row.get("from", row.get("at"))
		var flat := Vector2(at[0], at[at.size() - 1])
		var start := Vector3(flat.x, at[1] if at.size() == 3 else float(ground.call(flat.x, flat.y)) + BALL_R, flat.y)
		waiting[row["id"]] = [row, start]
	for id: String in waiting:
		var start: Vector3 = waiting[id][1]
		if rect.has_point(Vector2(start.x, start.z)) and _rolls_in(graph, start, float(waiting[id][0]["radius"])):
			hands.append(id)
	var met := {}
	while not hands.is_empty():
		var id: String = hands.pop_back()
		if met.has(id):
			continue
		met[id] = true
		for other: String in waiting:
			if not met.has(other) and rect.has_point(Vector2(waiting[other][1].x, waiting[other][1].z)) \
				and _hands_over(waiting[id][0], waiting[id][1], waiting[other][1], float(waiting[other][0]["radius"])):
				hands.append(other)
	var out := {}
	for id: String in waiting:
		if not met.has(id):
			out[id] = _how_far(graph, waiting[id][1])
	return out


static func _rolls_in(graph, start: Vector3, radius: float) -> bool:
	for node: int in graph.disc_nodes(Vector2(start.x, start.z), radius + DROP_FROM_M):
		if not _reached(graph, node):
			continue
		var ball: Vector3 = graph.position(node) + Vector3.UP * BALL_R
		var flat := Vector2(ball.x - start.x, ball.z - start.z).length()
		var up := start.y - ball.y
		if flat <= radius + NODE_GAP_M and up >= -radius and up <= radius + JUMP_M:
			return true
		if up < 0.0 and up >= -DROP_MAX_M and flat <= radius + DROP_FROM_M:
			return true
	return false


# What a met contraption carries a ball to: a lift's column, an updraft's column, a launcher's or a cable's landing.
static func _hands_over(row: Dictionary, start: Vector3, to: Vector3, radius: float) -> bool:
	var flat := Vector2(to.x - start.x, to.z - start.z).length()
	match row["kind"]:
		"glaze":
			return false
		"lift":
			return flat <= float(row["radius"]) + radius and to.y >= start.y and to.y <= start.y + float(row["rise"]) + radius
		"thermal":
			return flat <= float(row["radius"]) + radius and to.y >= start.y and to.y <= start.y + float(row["height"]) + radius
	var end: Array = row["target"] if row["kind"] == "launcher" else row["to"]
	return Vector3(end[0], end[1], end[2]).distance_to(to) <= radius + NODE_GAP_M


static func _reached(graph, node: int) -> bool:
	var from_spawn: float = graph.d_spawn_node(node)
	return is_finite(from_spawn) and from_spawn >= 0.0


static func _how_far(graph, start: Vector3) -> String:
	var best := INF
	var near := Vector3.ZERO
	for node: int in graph.disc_nodes(Vector2(start.x, start.z), REACH_RADIUS_M):
		var at: Vector3 = graph.position(node)
		if _reached(graph, node) and at.distance_to(start) < best:
			best = at.distance_to(start)
			near = at
	return "starts at %s, no reached ground within %.0f m" % [start, REACH_RADIUS_M] if best == INF \
		else "starts at %s, %.1f m over the nearest reached ground, %.1f m to the side" % [start, start.y - near.y, Vector2(near.x - start.x, near.z - start.z).length()]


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
