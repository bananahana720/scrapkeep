extends SceneTree

# Rule: stage 5, the Highdraft's sky islands (park_islands), ships as its park file says. The committed bake and stage
# graph are fresh against the park file and the tools; the waymarks run drop_in, tram_halt, loom_deck, landmark; the
# graph's ruling (graph.json, written by tools/park_graph.gd) has every route connected and the spawn in the farthest
# quarter; the four pockets stand in their roles; the landmark is the Hanging Isle with the mind Warden hung under it as a
# harpoon anchor; and every named waypoint of the pilot and floor lines (assets/park/park_islands/lines.json) resolves on
# the park file. Each fact is checked by a function that a planted copy must fail, so a pin that cannot go red is caught
# here (the plants are the positive controls).
#
# The decks stand apart over open sky, so two of the graph's pocket rules bend here, for the two side decks and no other
# pocket: their doors lie farther than the tool's 240 m from the main line, across a glide; and one deck cannot be left
# for another and come back to, so no path visits every pocket. Everything else in the ruling holds.
# sight_share 0.85 is the stage page's own landmark row.

const T := preload("res://tests/support/t.gd")
const SmashFeet := preload("res://tests/support/smash_feet.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const Stamps := preload("res://src/world/park/park_stamps.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Traversal := preload("res://tools/traversal_line.gd")
const SmashGroups := preload("res://src/world/smash_groups.gd")
const GraphTool := preload("res://tools/park_graph.gd")

const MAP := "park_islands"
const PARK := "res://src/world/park/park_islands.json"
const DIR := "res://assets/park/park_islands"
const LINES := "res://assets/park/park_islands/lines.json"
const BAKE_TOOL := "res://tools/park_bake.gd"
const GRAPH_TOOL := "res://tools/park_graph.gd"

const WAYMARKS := ["drop_in", "tram_halt", "loom_deck", "landmark"]
const POCKETS := {"online": "camp_anvil", "reward": "cache_east_wing", "risk": "bounty_ore_bench", "hidden": "saddle_seam"}
const PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"]
const SIDE_DECKS := ["cache_east_wing", "bounty_ore_bench"]
const ROUTES := ["east", "long", "main", "west"]
const DOOR_TO_LINE_M := GraphTool.SIGHT_M
const SPAWN_M := GraphTool.DOOR_SPAWN_M
const BEACON_M := GraphTool.DOOR_BEACON_M
const DOOR_TO_DOOR_M := GraphTool.DOOR_DOOR_M
const DETOUR_M := [GraphTool.DETOUR_MIN_M, GraphTool.DETOUR_MAX_M]

# The first two gaps are for a ball that only rolls, and slowly. The one behind the halt is too wide for any.
const LOOKOUT_LIP_Z := -610.0
const STONE_LIP_Z := -550.0
const HALT_LIP_Z := -386.0
const SLOW_ROLL := 20.0
const FAST_ROLL := 40.0
const GRAVITY := 26.0
# The road gap on the loom deck, the ledge a landing ball still climbs, and the deck's floor on the way round it.
const ROAD_LIP_Z := -78.0
const LIP_CATCH_M := 1.5
# Its far edge, its two ends, and half the width of the lane the jump takes.
const ROAD_FAR_Z := -58.0
const ROAD_GAP_X := [-42.0, 24.5]
const JUMP_HALF_M := 9.0
const DECK_M := 75.0
const CAMP_THINGS := 4
const CAMP_THINGS_M := 32.0
# A basket half over a step in the deck.
const TILTED := [{"id": "tilted", "piece": "stone_basket", "at": [[52, -411, 5]]}]

var t := T.new("park_park_islands_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bake: GDScript = load(BAKE_TOOL)
	var graph_tool: GDScript = load(GRAPH_TOOL)
	var bake_stale: Array = bake.freshness(PARK, DIR)
	t.check("the bake is fresh", bake_stale.is_empty(), str(bake_stale))
	var graph_stale: Array = graph_tool.freshness(PARK, DIR, DIR)
	t.check("the stage graph is fresh", graph_stale.is_empty(), str(graph_stale))

	var read := ParkSchema.load_park(PARK)
	if not t.check("the park file passes the schema", read["errors"].is_empty(), ParkSchema.describe(read["errors"])):
		quit(t.verdict())
		return
	var park: Dictionary = read["data"]
	var collapse_rows: Array = park["event_rows"].filter(func(row): return row["id"] == "fin_rim_collapse")
	t.check("the fin collapse lands immediately after its six-second mark", collapse_rows.size() == 1 and collapse_rows[0]["effect"].get("fill_s") == 0.0)
	var info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/graph.json"))
	if not t.check("graph.json parses", info is Dictionary):
		quit(t.verdict())
		return
	var lines = JSON.parse_string(FileAccess.get_file_as_string(LINES))
	if not t.check("the lines file parses", lines is Dictionary):
		quit(t.verdict())
		return

	_pin("waymarks", _waymarks(park), _waymarks(_planted(park, "waymarks", ["drop_in", "loom_deck", "tram_halt", "landmark"])))
	_pin("landmark and Warden", _landmark(park), _landmark(_planted_warden(park)))
	_check_hoodoos(park)
	_pin("zero greybox rows", _zero_greybox(park), _zero_greybox(_planted_greybox(park)))
	_pin("open sky between the decks", _open_sky(park), _open_sky(_planted(park, "air", {"sail": true, "net_y": 90.0, "throw_up": 60.0, "throw_out": 24.0})))
	_pin("the first gaps are rolled over, the next one is not", _rolled_gaps(ParkGround.ground(MAP)), _rolled_gaps(func(x: float, z: float) -> float:
		return 0.0 if z > -600.0 and z < -545.0 else ParkGround.ground(MAP).call(x, z)))
	var road := ParkGround.ground(MAP)
	_pin("the road gap is jumped fast and fallen into slow", _road_gap(road), _road_gap(func(x: float, z: float) -> float:
		return 81.0 if z > -77.0 and z < -58.0 else road.call(x, z)))
	_pin("the way round the road gap is whole", _way_round(road), _way_round(func(x: float, z: float) -> float:
		return 0.0 if z > -70.0 and z < -66.0 else road.call(x, z)))
	_pin("the road gap is marked", _gap_marks(park), _gap_marks(_planted(park, "smash_rows", [])))
	_pin("each camp has things to smash", _camp_things(park), _camp_things(_planted(park, "smash_rows", [])))
	_pin("the things to smash stand on the ground", SmashFeet.off_ground(park, ParkGround.ground(MAP)), SmashFeet.off_ground(_planted(park, "smash_rows", TILTED), ParkGround.ground(MAP)))
	_pin("graph ruling", _ruling(info), _ruling(_planted_ruling(info)))
	_pin("pocket roles and distances", _pockets(info), _pockets(_planted_pocket(info)))
	_pin("pilot lines resolve", _lines(lines, park), _lines(_planted_lines(lines), park))
	quit(t.verdict())


# A pin passes on the shipped file and must fail on its plant.
func _pin(name: String, shipped: Array, planted: Array) -> void:
	t.check(name + " hold on the shipped stage", shipped.is_empty(), "; ".join(shipped))
	t.check(name + " fail on the plant (positive control)", not planted.is_empty())


func _check_hoodoos(park: Dictionary) -> void:
	var zones := Recipes.clear_zones(park)
	var missing := 0
	var raised := 0
	for row in park.park_rows:
		if row.recipe != "anchor_hoodoo" or maxf(row.size[0], row.size[2]) >= Recipes.ANCHOR_PITCH_M:
			continue
		if Recipes.anchor_posts(row, zones).is_empty():
			missing += 1
		if Stamps.offset(Stamps.frame(row), row.at[0], row.at[1]) > 0.0:
			raised += 1
	t.eq("every lone hoodoo stands outside the riding lanes", missing, 0)
	t.eq("the deck stays level under each hoodoo base", raised, 0)


func _waymarks(park: Dictionary) -> Array:
	var out := []
	if park["waymarks"] != WAYMARKS:
		out.append("waymarks %s, want %s" % [park["waymarks"], WAYMARKS])
	if String(park["map"]) != MAP:
		out.append("map %s" % park["map"])
	return out


func _landmark(park: Dictionary) -> Array:
	var out := []
	var mark: Dictionary = park["landmark"]
	if String(mark["id"]) != "hanging_isle" or String(mark["kind"]) != "sky_island":
		out.append("landmark %s %s" % [mark["id"], mark["kind"]])
	if absf(float(mark.get("sight_share", 0.0)) - 0.85) > 0.001:
		out.append("sight_share %s" % mark.get("sight_share"))
	var warden: Dictionary = mark.get("warden", {})
	if String(warden.get("family", "")) != "mind" or String(warden.get("mounting", "")) != "under_island" \
			or warden.get("harpoon_anchor") != true:
		out.append("warden %s" % warden)
	return out


# Every deck the player stands on is over the net, and nothing but the decks is.
func _open_sky(park: Dictionary) -> Array:
	var out := []
	if park["air"]["sail"] != true:
		out.append("the park gives no sail")
	var ground := ParkGround.ground(MAP)
	for id in ["lookout_mesa", "tram_halt", "loom_deck", "mooring_mesa", "kite_roost", "net_bowl"]:
		var at := ParkMap.place_of(park, id)
		if ground.call(at.x, at.y) < float(park["air"]["net_y"]) + 10.0:
			out.append("%s stands at %.1f, too near the net" % [id, ground.call(at.x, at.y)])
	for gap in [Vector2(0, -545), Vector2(0, -300), Vector2(0, 230), Vector2(-187, -30), Vector2(185, -30)]:
		if ground.call(gap.x, gap.y) >= float(park["air"]["net_y"]):
			out.append("ground at %s, where the sky should be open" % gap)
	return out


# A ball that rolls straight off a deck and touches no key. Where it comes down on the next one, or INF in the net.
func _comes_down(ground: Callable, lip_z: float, speed: float) -> float:
	var slope: float = (ground.call(0.0, lip_z) - ground.call(0.0, lip_z - 8.0)) / 8.0
	var at := Vector2(lip_z, ground.call(0.0, lip_z))
	var going := Vector2(1.0, slope).normalized() * speed
	while at.y > 30.0:
		going.y -= GRAVITY * 0.02
		at += going * 0.02
		if at.x > lip_z + 4.0 and float(ground.call(0.0, at.x)) >= at.y:
			# A ball that meets a far edge well under its top has hit the face.
			return at.x if float(ground.call(0.0, at.x + 2.0)) - at.y < LIP_CATCH_M else INF
	return INF


func _road_gap(ground: Callable) -> Array:
	var out := []
	if _comes_down(ground, ROAD_LIP_Z, 30.0) == INF:
		out.append("a ball at 30 m/s falls into the road gap")
	if _comes_down(ground, ROAD_LIP_Z, 20.0) != INF:
		out.append("a ball at 20 m/s gets over the road gap")
	return out


func _way_round(ground: Callable) -> Array:
	for x: float in [36.0, 40.0, 44.0]:
		for z in range(-120, -39, 2):
			if float(ground.call(x, z)) < DECK_M:
				return ["the deck breaks at x %.0f, z %d" % [x, z]]
	return []


func _gap_marks(park: Dictionary) -> Array:
	var tall := {}
	var edges := {}
	var out := []
	for row: Dictionary in park.get("smash_rows", []):
		var half: float = SmashGroups.PIECES[String(row["piece"])]["size"].x * 0.5
		for at: Array in row["at"]:
			var x := float(at[0])
			var z := float(at[1])
			if absf(x) < JUMP_HALF_M and z > ROAD_LIP_Z - 6.0 and z < ROAD_FAR_Z + 6.0:
				out.append("%s stands in the jump lane at x %.1f, z %.1f" % [row["id"], x, z])
			if x < ROAD_GAP_X[0] or x > ROAD_GAP_X[1]:
				continue
			if z >= ROAD_FAR_Z and z <= ROAD_FAR_Z + 4.0:
				edges["south"] = true
			if z <= ROAD_LIP_Z and z >= ROAD_LIP_Z - 4.0:
				edges["north"] = true
				if row["piece"] == "wind_screen" and absf(x) >= JUMP_HALF_M + half and absf(x) <= 20.0:
					tall[signf(x)] = true
	if tall.size() < 2:
		out.append("the north edge lacks a tall mark on both sides of the lip")
	for edge: String in ["north", "south"]:
		if not edges.has(edge):
			out.append("the %s edge has no mark" % edge)
	return out


func _rolled_gaps(ground: Callable) -> Array:
	var out := []
	for lip: float in [LOOKOUT_LIP_Z, STONE_LIP_Z]:
		if _comes_down(ground, lip, SLOW_ROLL) == INF:
			out.append("a ball at %.0f m/s falls short after z %.0f" % [SLOW_ROLL, lip])
	if _comes_down(ground, HALT_LIP_Z, FAST_ROLL) != INF:
		out.append("the gap after the halt asks for no sail")
	return out


func _camp_things(park: Dictionary) -> Array:
	var spots := []
	for row: Dictionary in park.get("smash_rows", []):
		for at: Array in row["at"]:
			spots.append(Vector2(at[0], at[1]))
	var out := []
	for home: Dictionary in park["home_rows"]:
		if home["dormant"]:
			continue
		var post := ParkMap.place_of(park, home["site"])
		if home.has("post"):
			post = Vector2(home["post"]["at"][0], home["post"]["at"][1])
		var near: int = spots.filter(func(at: Vector2) -> bool: return at.distance_to(post) < CAMP_THINGS_M).size()
		if near < CAMP_THINGS:
			out.append("%d things to smash at %s" % [near, home["id"]])
	return out


func _ruling(info: Dictionary) -> Array:
	var out := []
	for breach: Dictionary in info.get("breaches", [{}]):
		if breach.get("rule") != "sight" or not breach.get("pocket") in SIDE_DECKS:
			out.append("breach %s" % breach)
	if info.get("beacon_ok") != true:
		out.append("beacon_ok %s" % [info.get("beacon_ok")])
	var routes: Dictionary = info.get("routes", {})
	var names := routes.keys()
	names.sort()
	if names != ROUTES:
		out.append("routes %s, want %s" % [names, ROUTES])
	for id in routes:
		if not (routes[id] as Array).is_empty():
			out.append("route %s breaks: %s" % [id, routes[id]])
	if info.get("spawn", {}).get("ok") != true:
		out.append("spawn %s" % info.get("spawn"))
	return out


func _pockets(info: Dictionary) -> Array:
	var out := []
	var by_role := {}
	for row in info.get("pockets", []):
		by_role[String(row["role"])] = row
	for role in POCKETS:
		if not by_role.has(role) or String(by_role[role]["id"]) != POCKETS[role]:
			out.append("%s pocket is %s, want %s" % [role, by_role.get(role, {}).get("id"), POCKETS[role]])
			continue
		var row: Dictionary = by_role[role]
		if not row["id"] in SIDE_DECKS and (row["sight_ok"] != true or int(row["door_m"]) > DOOR_TO_LINE_M):
			out.append("%s door %s m from the line, sight %s" % [role, row["door_m"], row["sight_ok"]])
		if int(row["d_spawn"]) < SPAWN_M or int(row["d_landmark"]) < BEACON_M:
			out.append("%s door %s m from spawn, %s m from the beacon" % [role, row["d_spawn"], row["d_landmark"]])
		if role != "online":
			if int(row["detour_m"]) < DETOUR_M[0] or int(row["detour_m"]) > DETOUR_M[1]:
				out.append("%s detour %s m" % [role, row["detour_m"]])
			if row["nearest_door"] != null and int(row["nearest_door"]) < DOOR_TO_DOOR_M:
				out.append("%s door %s m from %s" % [role, row["nearest_door"], row["nearest_door_id"]])
		if not (row["clear_ring"] as Array).is_empty():
			out.append("%s ring %s" % [role, row["clear_ring"]])
	if by_role.has("reward") and by_role.has("risk") and int(by_role["reward"]["detour_m"]) <= int(by_role["risk"]["detour_m"]):
		out.append("reward detour %s m is not larger than risk %s m" % [by_role["reward"]["detour_m"], by_role["risk"]["detour_m"]])
	return out


func _lines(lines: Dictionary, park: Dictionary) -> Array:
	var out := []
	for key in PILOTS + ["floor"]:
		var line: Dictionary = lines.get("floor", {}) if key == "floor" else lines.get("pilots", {}).get(key, {})
		var points: Array = line.get("waypoints", [])
		if points.is_empty():
			out.append("%s has no waypoints" % key)
			continue
		var named := []
		for point in points:
			if point is String:
				if Traversal.place_of(park, point) == Vector2.INF:
					out.append("%s waypoint %s does not resolve" % [key, point])
				named.append(point)
		if named != WAYMARKS:
			out.append("%s waymarks %s" % [key, named])
	return out


func _zero_greybox(park: Dictionary) -> Array:
	var out := []
	for row in park["park_rows"]:
		var rec := String(row.get("recipe", ""))
		if rec.begins_with(ParkSchema.GREYBOX):
			out.append("%s carries greybox recipe %s" % [row["id"], rec])
	return out


func _planted_greybox(park: Dictionary) -> Dictionary:
	var copy := park.duplicate(true)
	copy["park_rows"][0]["recipe"] = ParkSchema.GREYBOX + "sky_island"
	return copy


func _planted(park: Dictionary, key: String, value) -> Dictionary:
	var copy := park.duplicate(true)
	copy[key] = value
	return copy


func _planted_warden(park: Dictionary) -> Dictionary:
	var copy := park.duplicate(true)
	copy["landmark"]["warden"]["family"] = "reactor"
	return copy


func _planted_ruling(info: Dictionary) -> Dictionary:
	var copy: Dictionary = info.duplicate(true)
	copy["routes"]["main"] = ["loom_deck -> glide_bowl: no path"]
	return copy


func _planted_pocket(info: Dictionary) -> Dictionary:
	var copy: Dictionary = info.duplicate(true)
	for row in copy["pockets"]:
		if row["role"] == "reward":
			row["detour_m"] = 120
	return copy


func _planted_lines(lines: Dictionary) -> Dictionary:
	var copy: Dictionary = lines.duplicate(true)
	copy["pilots"]["rivet"]["waypoints"][3] = "altar_anvil"
	return copy
