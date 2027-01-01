extends SceneTree
# guards: src/world/neutral_works.gd _on_deck _pick_park_spots
# guards: src/presentation/spillway_scenery.gd _crossings _place_relief
# guards: src/world/director.gd _over_sky

# Verifies that every cache, relay, ward, crate, risk site (relic spot), activity and secret in a
# park stands on ground that stays (inside play_rect, not on a hole cell) and can be reached by
# rolling (an open node in graph.bin within REACH_RADIUS_M with finite distance from spawn), in all
# six parks, and that every ward names a row of a park in its own world.
# In a park with open sky a ball reaches most places on its sail, so the graph's glide edges must be flights a ball can
# make: a glide row starts on a deck's lip or at the end of a cable, and its far end is a deck no higher than the sail
# still holds there (SAIL_SINK measured over 71, 145 and 237 m from a 20 m/s start; AIR_JUMP_M is the jump that opens it).
# Planted too: glides no ball can make. Such a park is asked at the ground's own height, and for its homes, events and
# cages too; the other parks print what that question finds.
# Secrets and wards also stand off the road (tests/support/off_road.gd), a secret with its face turned
# to where a ball comes from and its foot on the floor and not up in a wall, and every field note of a park's zone has
# a row that carries its plate.
# A park's reachable land stays under its cap, so no gap in its walls opens onto empty ground, and every place a ball
# can roll or drop to has a way on to the landmark.
# A cable takes every ball that comes near its start, so no stand, cache, parts rack or vent stands that near to it or in the
# way of the ball it carries (ZIP_GRAB_M, ZIP_SIDE_M).
# Planted: a point outside the play area, a point under a rim wall, a secret and a ward on a line, a
# secret turned away from the road, one up in a wall, a note whose row lost its fragment, a cap the land exceeds, a hollow
# without a way on, a stand at a cable's start and one under its line.
#
# Every contraption a ball has to get to (KINDS, and each strip of a glaze) is held to more, in all six
# parks: its start must be met by a ball without a hook, in plan and in height. A ball meets a start when it
#   - rolls or jumps into it from ground or a row the graph reaches, or drops onto it from reached ground above;
#   - rolls or jumps into it from the floor of a channel (pipe_rows, which the graph does not hold). A channel counts
#     only when a ball gets onto its first metre from reached ground or from another channel that counts;
#   - is handed to it by a lift, a launcher's landing, an updraft or a cable's end that is itself met.
# UNMET names the starts no ball meets today, each with who fixes it. It is printed on every run and can only
# shrink: a start that is not on it fails, and so does a name on it that is met again.

const T := preload("res://tests/support/t.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const RiskSites := preload("res://src/world/park/risk_sites.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")
const OffRoad := preload("res://tests/support/off_road.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const Contraptions := preload("res://src/world/contraptions.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown", "park_kilns", "park_track"]
const REACH_RADIUS_M := 28.0
const STEP := 2.0
const CELLS := 800
const HALF := 800.0
const SAIL_SINK := 0.135
const AIR_JUMP_M := 4.0
const CABLE_END_M := 12.0
const KINDS := ["cable", "launcher", "lift", "thermal"]
const JUMP_M := 3.25
const BALL_R := 1.0
const NODE_GAP_M := 6.0
# A hook let go this near a cable's start still takes the cable (Contraptions.cables).
const ZIP_GRAB_M := 12.0
# Half a cache (6 m), the ball and a hand's width; a stand is as tall as a cache (CrackedCache.HEIGHT).
const ZIP_SIDE_M := 8.0
const STAND_TALL_M := 6.0
const VENT_KINDS := ["thermal", "launcher"]
const DROP_FROM_M := 12.0
const DROP_MAX_M := 14.0
# "park/row": who puts it right. A start nobody can meet yet stands here, and comes off once it is met.
const UNMET := {}
# "park/stand": who puts it right. A stand a cable's rider meets today, held to the same rule as UNMET.
const ON_A_CABLE := {}

const WORLD_OF := {"park_dam": 1, "park_flume": 1, "park_pit": 2, "park_sinkhole": 2, "park_islands": 3, "park_crown": 3, "park_kilns": 4, "park_track": 4}
const ZONE_OF := {"park_dam": "1-1", "park_flume": "1-2", "park_pit": "2-1", "park_sinkhole": "2-2", "park_islands": "3-1", "park_crown": "3-2", "park_kilns": "4-1", "park_track": "4-2"}
# Reachable land cap in km2 (nodes with finite d_land, 8 m x 8 m = 64 m2 each).
const MAX_LAND_KM2 := {
	"park_dam": 0.42,
	"park_flume": 0.50,
	"park_pit": 0.62,
	"park_sinkhole": 0.62,
	# 0.263 of decks and 0.013 of the two landing curves in front of the Yard and the Drum.
	"park_crown": 0.29,
}
const NODE_AREA_KM2 := 64.0 / 1000000.0
# Nodes stand 8 m apart. One alone is the foot of a steep wall, two or more are ground that holds a ball.
const LONE_NODES := 1
const HOLLOW_STEP_M := 12.0
const DECK_KERB_M := 1.0

var t := T.new("park_sites_reachable_test")
var _wards_placed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id in PARKS:
		var issues := _audit_park(map_id)
		# Only a park with sails has glides. Over the Crown's net the throwers carry the ball.
		if bool(ParkMap.new("res://src/world/park/%s.json" % map_id).air().get("sail", false)):
			_glides(map_id)
		t.check("%s: every cache/relay/ward/crate/relic/secret stands on reachable ground" % map_id,
			issues.is_empty(), "\n".join(issues))
		if MAX_LAND_KM2.has(map_id):
			var land_err := _check_land_cap(map_id, float(MAX_LAND_KM2[map_id]))
			t.check("%s: reachable land with a way on stays within %.2f km2" % [map_id, float(MAX_LAND_KM2[map_id])],
				land_err.is_empty(), land_err)
		var sky: float = ParkMap.new("res://src/world/park/%s.json" % map_id).sky_below()
		var hollows := _hollows(GraphLoader.read("res://assets/park/%s/graph.bin" % map_id), sky)
		t.check("%s: every place a ball can reach has a way on" % map_id, hollows.is_empty(), "\n".join(hollows))
	for wid in Secrets.WARDS:
		t.check("ward %s stands at a row of its world" % wid, _wards_placed.has(wid), str(Secrets.WARDS[wid]["site"]))

	# Planted faults on park_sinkhole: one outside/buried point and one cut-off point must fail.
	var sink_park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var sink_graph = GraphLoader.read("res://assets/park/park_sinkhole/graph.bin")
	var sink_holes := FileAccess.get_file_as_bytes("res://assets/park/park_sinkhole/holes.bin")
	var sink_ground := ParkGround.ground("park_sinkhole")
	var outside_err := _check_point("planted_outside", Vector2(-600, -700), sink_park, sink_graph, sink_holes, sink_ground)
	t.check("plant: a buried/outside site fails", not outside_err.is_empty(), outside_err)
	var rim_err := _check_point("planted_buried_rim", Vector2(0, -730), sink_park, sink_graph, sink_holes, sink_ground)
	t.check("plant: a site buried under rim_wall_north fails", not rim_err.is_empty(), rim_err)
	_planted_off_road(sink_park, sink_graph)
	var in_rock := OffRoad.up_in_rock("planted_find", Vector2(-112, 126), Vector2.RIGHT, sink_ground)
	t.check("plant: a find up in the flank of the rock fails", in_rock != "", in_rock)
	var cap_err := _check_land_cap("park_flume", 0.05)
	t.check("plant: exceeding reachable land cap fails", not cap_err.is_empty(), cap_err)
	var hollow_graph = GraphLoader.read("res://assets/park/park_sinkhole/graph.bin")
	var start: Vector3 = hollow_graph.position(hollow_graph.spawn_node)
	for n in hollow_graph.disc_nodes(Vector2(start.x, start.z), 20.0):
		hollow_graph.d_land[n] = INF
	t.check("plant: a hollow without a way on fails", not _hollows(hollow_graph).is_empty(), str(start))

	_audit_cables()
	_audit_starts()
	quit(t.verdict())


func _audit_cables() -> void:
	var listed := ON_A_CABLE.keys()
	for map_id in PARKS:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var blocked := _on_a_cable(park, _stands(map_id, park), ParkGround.ground(map_id))
		var fresh := []
		for label: String in blocked:
			var key := "%s/%s" % [map_id, label]
			if ON_A_CABLE.has(key):
				listed.erase(key)
				print("park_sites_reachable_test: known, %s: %s %s" % [ON_A_CABLE[key], key, blocked[label]])
			else:
				fresh.append("%s %s" % [label, blocked[label]])
		t.check("%s: no stand, cache, parts rack or vent in the way of a zip line" % map_id, fresh.is_empty(), "\n".join(fresh))
	t.check("every stand on the known list is still on a cable", listed.is_empty(),
		"clear of the cable now, so its name must go from ON_A_CABLE: %s" % ", ".join(listed))

	var flume: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	for planted: Vector2 in [Vector2(124, 330), Vector2(140, 362)]:
		t.check("plant: a stand at %s, on the forecourt's zip line, fails" % planted,
			_on_a_cable(flume, [["planted", planted]], ParkGround.ground("park_flume")).has("planted"))
	flume["ring_rows"].append({"id": "planted", "at": [124, 330]})
	t.check("plant: a parts rack at the start of the forecourt's zip line fails",
		_on_a_cable(flume, _stands("park_flume", flume), ParkGround.ground("park_flume")).has("rack:planted"))


# What a ball rolls up to in a park: every site the audit asks about, the cages, the parts racks and the vents.
func _stands(map_id: String, park: Dictionary) -> Array:
	var out := _sites(map_id, park)
	for cage in park.get("rescue_rows", []):
		out.append(["rescue:" + String(cage["id"]), Vector2(float(cage["at"][0]), float(cage["at"][1]))])
	for rack in park.get("ring_rows", []):
		out.append(["rack:" + String(rack["id"]), Vector2(float(rack["at"][0]), float(rack["at"][1]))])
	for row in park.get("contraption_rows", []):
		if row["kind"] in VENT_KINDS:
			out.append(["vent:" + String(row["id"]), Vector2(float(row["at"][0]), float(row["at"][-1]))])
	return out


func _on_a_cable(park: Dictionary, stands: Array, ground: Callable) -> Dictionary:
	var out := {}
	for row in park.get("contraption_rows", []):
		if row["kind"] != "cable":
			continue
		var from := Vector3(row["from"][0], row["from"][1], row["from"][2])
		var to := Vector3(row["to"][0], row["to"][1], row["to"][2])
		var steps := ceili(from.distance_to(to))
		for stand in stands:
			var at: Vector2 = stand[1]
			var foot: float = ground.call(at.x, at.y)
			var start := from.distance_to(Vector3(at.x, clampf(from.y, foot, foot + STAND_TALL_M), at.y))
			var side := INF
			for i in steps + 1:
				var p := from.lerp(to, float(i) / steps)
				if p.y - Contraptions.CABLE_HANG - BALL_R < foot + STAND_TALL_M and p.y > foot:
					side = minf(side, Vector2(p.x, p.z).distance_to(at))
			if start < ZIP_GRAB_M or side < ZIP_SIDE_M:
				out[stand[0]] = "at %s is %.1f m from the start of %s and %.1f m beside its line" % [
					at, start, row["id"], side]
	return out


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
	_planted_channels()


# One cable over a channel's floor, asked with the channel as it is, with the cable too high, and with a channel no road
# leads onto.
func _planted_channels() -> void:
	var dam: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var deck: Array = dam["spawn"]["at"]
	var foot: float = ParkGround.ground("park_dam").call(deck[0], deck[1])
	var road := {"id": "planted_road", "kind": "channel", "at": [deck[0], foot, deck[1]], "half": 5, "pitch_deg": 45, "legs": [[80, 0, 45]]}
	var over := Vector3(deck[0], foot + 40.0 + 6.0, deck[1] + 40.0)
	var asked := func(rise: float, channel: Dictionary) -> bool:
		dam["pipe_rows"] = [channel]
		dam["contraption_rows"] = [{"id": "planted_ring", "kind": "cable", "from": [over.x, over.y + rise, over.z], "to": [0.0, 0.0, 0.0], "radius": 3.0}]
		return not unmet_starts(dam, "park_dam").has("planted_ring")
	t.check("plant: a cable within a jump over a channel's floor is met", asked.call(0.0, road))
	t.check("plant: a cable 6 m higher is unmet", not asked.call(6.0, road))
	var adrift := road.merged({"at": [deck[0], foot + 20.0, deck[1] + 20.0], "legs": [[50, 0, 45]]}, true)
	t.check("plant: a cable over a channel no road leads onto is unmet", not asked.call(0.0, adrift))


static func unmet_starts(park: Dictionary, map_id: String) -> Dictionary:
	var graph = GraphLoader.read("res://assets/park/%s/graph.bin" % map_id)
	var ground: Callable = ParkGround.ground(map_id)
	var pr: Array = park["play_rect"]
	var rect := Rect2(pr[0], pr[1], pr[2], pr[3])
	var channels := _ridden_channels(graph, park.get("pipe_rows", []))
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
		if rect.has_point(Vector2(start.x, start.z)) and (_rolls_in(graph, start, float(waiting[id][0]["radius"])) \
			or _rolls_in_from(channels, start, float(waiting[id][0]["radius"]))):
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


# The channels a ball gets onto at their first metre, each as its frames.
static func _ridden_channels(graph, rows: Array) -> Array:
	var left := rows.filter(func(row): return row["kind"] == "channel").map(func(row): return PipeSweep.frames(row))
	var out := []
	var found := true
	while found:
		found = false
		for path in left.duplicate():
			var first: PipeSweep.Frame = path[0]
			if _ground_meets(graph, first) or out.any(func(other): return _channel_meets(other, first)):
				out.append(path)
				left.erase(path)
				found = true
	return out


static func _ground_meets(graph, first: PipeSweep.Frame) -> bool:
	for node: int in graph.disc_nodes(Vector2(first.at.x, first.at.z), first.half + NODE_GAP_M):
		if _reached(graph, node) and absf(first.at.y - graph.position(node).y) <= JUMP_M:
			return true
	return false


static func _channel_meets(path: Array, first: PipeSweep.Frame) -> bool:
	return path.any(func(f: PipeSweep.Frame) -> bool:
		var up := first.at.y - f.at.y
		return Vector2(first.at.x - f.at.x, first.at.z - f.at.z).length() <= first.half and up <= JUMP_M and up >= -DROP_MAX_M)


static func _rolls_in_from(channels: Array, start: Vector3, radius: float) -> bool:
	for path: Array in channels:
		for f: PipeSweep.Frame in path:
			var across := clampf((start - f.at).dot(f.right), -f.half, f.half)
			var ball := f.at + f.right * across + Vector3.UP * BALL_R
			var up := start.y - ball.y
			if Vector2(ball.x - start.x, ball.z - start.z).length() <= radius and up >= -radius and up <= radius + JUMP_M:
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


func _planted_off_road(park: Dictionary, graph) -> void:
	var off := OffRoad.from_lines(graph)
	var on_line := Vector2.ZERO
	for n in graph.node_count():
		if graph.flags(n) & GraphLoader.LINE != 0:
			on_line = Vector2(graph.position(n).x, graph.position(n).z)
			break
	t.check("plant: a secret on a line fails", OffRoad.too_close("planted", on_line, OffRoad.FIND_M, graph, off) != "", str(on_line))
	t.check("plant: a ward on a line fails", OffRoad.too_close("planted", on_line, OffRoad.WARD_M, graph, off) != "", str(on_line))
	var ward: Array = Secrets.WARDS["sinkhole_cone_ward"]["at"]
	var at := Vector2(float(ward[0]), float(ward[1]))
	var away := Vector2.RIGHT
	for i in 16:
		var face := Vector2.RIGHT.rotated(TAU * i / 16.0)
		if off[graph.nearest(at + face * OffRoad.FACE_LOOK_M)] > off[graph.nearest(at + away * OffRoad.FACE_LOOK_M)]:
			away = face
	t.check("plant: a secret turned away from the road fails", OffRoad.turned_away("planted", at, away, graph, off) != "", str(away))
	t.check("plant: the same secret turned round passes", OffRoad.turned_away("planted", at, -away, graph, off) == "", str(-away))
	var bare: Dictionary = park.duplicate(true)
	for row: Dictionary in bare["park_rows"]:
		row["fragment"] = ""
	t.check("plant: a note whose row lost its fragment fails", _notes_without_a_plate("park_sinkhole", bare) != [], "")


# The field notes of this park's zone that no row carries: a player can never find them.
func _notes_without_a_plate(map_id: String, park: Dictionary) -> Array:
	var carried := Secrets.plate_sites(park).map(func(p: Dictionary) -> String: return p["note"])
	var out := []
	for note: Dictionary in LoreRows.ROWS:
		if note.has("fragment") and note.get("zone", "") == ZONE_OF[map_id] and not note["id"] in carried:
			out.append("note %s (%s) has no row that carries its plate" % [note["id"], note["fragment"]])
	return out


func _check_land_cap(map_id: String, cap_km2: float) -> String:
	var graph = GraphLoader.read("res://assets/park/%s/graph.bin" % map_id)
	if graph == null:
		return "%s: failed to load graph.bin" % map_id
	var nodes := 0
	for n in graph.node_count():
		if graph.flags(n) & GraphLoader.OPEN != 0 and is_finite(graph.d_from[n]) and is_finite(graph.d_land[n]):
			nodes += 1
	var km2 := float(nodes) * NODE_AREA_KM2
	if km2 > cap_km2:
		return "%s: %.3f km2 reachable with a way on (> %.2f km2 cap)" % [map_id, km2, cap_km2]
	print("%s: reachable land %.3f / %.2f km2" % [map_id, km2, cap_km2])
	return ""


# Ground a ball can reach from the start with no way from there to the landmark, neighbouring nodes as one hollow.
# Under a park's net no ball lies: the net throws it back.
func _hollows(graph, sky := -INF) -> Array[String]:
	var held := {}
	for n in graph.node_count():
		if graph.flags(n) & GraphLoader.OPEN != 0 and graph.position(n).y >= sky and is_finite(graph.d_from[n]) and not is_finite(graph.d_land[n]) \
				and not _rolls_off(graph, n):
			held[n] = false
	var out: Array[String] = []
	for first: int in held:
		if held[first]:
			continue
		held[first] = true
		var hollow := [first]
		var i := 0
		while i < hollow.size():
			var at: Vector3 = graph.position(hollow[i])
			for near: int in graph.disc_nodes(Vector2(at.x, at.z), HOLLOW_STEP_M):
				if held.get(near, true) == false:
					held[near] = true
					hollow.append(near)
			i += 1
		if hollow.size() > LONE_NODES:
			out.append("%d nodes at %s row '%s' hold a ball" % [
				hollow.size(), graph.position(first).round(), graph.node_row(first)])
	return out


# The graph has no edge from a deck to the ground right beside it. A ball just rolls over the kerb.
func _rolls_off(graph, n: int) -> bool:
	if graph.flags(n) & GraphLoader.DECK == 0:
		return false
	var at: Vector3 = graph.position(n)
	for near: int in graph.disc_nodes(Vector2(at.x, at.z), HOLLOW_STEP_M):
		if is_finite(graph.d_land[near]) and graph.position(near).y <= at.y + DECK_KERB_M:
			return true
	return false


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

	var off := OffRoad.from_lines(graph)
	out.append_array(_notes_without_a_plate(map_id, park))
	var sites := _sites(map_id, park)
	var posts := []
	for cage in park.get("rescue_rows", []):
		posts.append(["rescue:" + String(cage["id"]), Vector2(float(cage["at"][0]), float(cage["at"][1]))])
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
			posts.append(["%s:%s" % [table, row["id"]], Vector2(float(at[0]), float(at[1]))])
	var ground := ParkGround.ground(map_id)
	var finds := Secrets.all_finds()
	for fid in finds:
		var f: Dictionary = finds[fid]
		if f.get("map") == map_id:
			for i in (f.get("spots", []) as Array).size():
				var sp: Dictionary = f["spots"][i]
				var label := "find:%s[%d]" % [fid, i]
				var at := Vector2(float(sp["at"][0]), float(sp["at"][1]))
				out.append(OffRoad.too_close(label, at, OffRoad.FIND_M, graph, off))
				var face := Vector2(float(sp["face"][0]), float(sp["face"][1]))
				out.append(OffRoad.turned_away(label, at, face, graph, off))
				out.append(OffRoad.up_in_rock(label, at, face, ground))
	for ward: Dictionary in Secrets.ward_sites(park):
		if ward["world"] == WORLD_OF[map_id]:
			_wards_placed[ward["id"]] = true
			out.append(OffRoad.too_close("ward:" + String(ward["id"]), ward["at"], OffRoad.WARD_M, graph, off))

	if ParkMap.new(park_path).sky_below() > -INF:
		for item in sites + posts:
			out.append(_check_point(item[0], item[1], park, graph, holes, ground))
	else:
		for item in sites:
			out.append(_check_point(item[0], item[1], park, graph, holes))
		for item in sites + posts:
			var at_ground := _check_point(item[0], item[1], park, graph, holes, ground)
			if at_ground != "":
				print("%s, asked at the ground's height: %s" % [map_id, at_ground])
	return out.filter(func(line: String) -> bool: return line != "")


# Every activity, camp, crate, cache, secret, note, prize and ward of a park, each as [label, Vector2].
func _sites(map_id: String, park: Dictionary) -> Array:
	var sites := []
	for act in park.get("activity_rows", []):
		sites.append(["activity:" + String(act["id"]), Vector2(float(act["at"][0]), float(act["at"][1]))])
	for surv in park.get("survival_rows", []):
		sites.append(["survival:" + String(surv["id"]), Vector2(float(surv["at"][0]), float(surv["at"][1]))])
	for place in ParkDefs.PARK_PLACEMENTS.get(map_id, []):
		sites.append(["placement:" + String(place["id"]), place["at"] as Vector2])
	if ParkDefs.PARK_RELIC_SPOTS.has(map_id):
		sites.append(["relic_spot", ParkDefs.PARK_RELIC_SPOTS[map_id] as Vector2])
	var finds := Secrets.all_finds()
	for fid in finds:
		var f: Dictionary = finds[fid]
		if f.get("map") == map_id:
			for i in (f.get("spots", []) as Array).size():
				var at: Array = f["spots"][i]["at"]
				sites.append(["find:%s[%d]" % [fid, i], Vector2(float(at[0]), float(at[1]))])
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
			sites.append(["ward:" + String(ward["id"]), ward["at"]])
	return sites


func _check_point(label: String, at: Vector2, park: Dictionary, graph, holes: PackedByteArray, ground := Callable()) -> String:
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
	# The ground the site stands on, or else the lowest open ground beside it, for a site on a ledge over the road. On a
	# deck over open sky the lowest neighbour is the ground under the net, so the site's own ground is asked first.
	var node: int = graph.nearest(Vector3(at.x, ground.call(at.x, at.y), at.y)) if ground.is_valid() else graph.nearest(at)
	if not is_finite(graph.d_spawn_node(node)):
		node = graph.nearest(Vector3(at.x, 0.0, at.y))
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
