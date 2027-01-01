extends SceneTree

# Stage 6, park_crown: climbing canopy terraces from y=46 to y=128 via three throwers,
# three side rafts and a cable, and the summit bowl + spire raised +140 m (bowl_floor 128).
#
# Pins:
#   freshness   bake.json and graph.json match park_crown.json, tools and outputs.
#   ruling      graph.json has no line errors and no pocket breach but the kite crew's missing sight ray (their
#               raft hangs 265 m off the road), the beacon and spawn rules run and pass, every route is connected.
#   pockets     every crew, find, bounty and locker is there in its role with its pay, and the reward's detour
#               is longer than the risk's.
#   density     from everywhere a ball can stand, something to hook, hit, open or fight is within THINGS_M.
#   floor       the summit is one gentle bowl: a step in it or a steeper bowl fails the beacon rule.
#   waymarks    drop_in, yard, drum, landmark, in that order.
#   landmark    crown_spire, beacon [0, 470], reach_m 120, mind Warden on spires mounting at
#               bowl_floor 128 (anchor [0, 158, 515], 3-perch path +140 m from legacy datum).
#   climb       nine canopy rows, none ending in greybox (Landing, Yard, Drum, three rafts and their ramps), three single-row
#               throwers (thrower_landing, thrower_yard, thrower_drum) firing immediately (charge 0),
#               one raft cable (raft_line), zero greybox recipes.
#   events      kept events (needle_strikes, gauntlet_dropship, collector_burst) with resolving
#               music cues and lightning runtime states.
#   perches     physical perch_spire_1/2/3 centres match mind.md's triangle with 12 m-above-orbit tops
#               (y 152 on bowl_floor 128; height-only mutation must fail).
#   lines       all 7 pilots + floor resolve on park_crown.json, start at drop_in, end at landmark.
#
# Planted controls: swapped waymarks, wrong Warden mounting, missing thrower, greybox recipe,
# unknown landing music cue, height-only perch mutation, and stale copy written to user://.

const T := preload("res://tests/support/t.gd")
const SmashFeet := preload("res://tests/support/smash_feet.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ParkBake := preload("res://tools/park_bake.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")

const PARK_PATH := "res://src/world/park/park_crown.json"
const BAKE_DIR := "res://assets/park/park_crown"
const LINES_PATH := "res://assets/park/park_crown/lines.json"
const PLANT_PATH := "user://park_crown_plant.json"

const WAYMARKS := ["drop_in", "yard", "drum", "landmark"]
const CANOPY_ROWS := ["landing", "yard", "drum", "storm_raft", "storm_raft_ramp", "kite_raft", "kite_raft_ramp", "drum_raft", "drum_raft_ramp"]
const THROWERS := ["thrower_landing", "thrower_yard", "thrower_drum"]
const KEPT_EVENTS := ["needle_strikes", "gauntlet_dropship", "collector_burst"]
const LANDMARK_ID := "crown_spire"
const BEACON := [0, 470]
const BOWL_FLOOR := 128.0
const WARDEN := {
	"family": "mind",
	"mounting": "spires",
	"harpoon_anchor": true,
	"bowl_floor": 128.0,
}
# The first two posts stand left and right of the way in, so the spire hides neither the Warden nor the first carry.
const WARDEN_ANCHOR := [39.0, 158.0, 447.5]
const WARDEN_PATH := [[39.0, 158.0, 447.5], [-39.0, 158.0, 447.5], [0.0, 158.0, 515.0]]
const POCKETS := {
	"free_the_sheet": ["online", ["common"]],
	"ground_the_kites": ["crew", ["rare"]],
	"cut_the_ballast": ["crew", ["rare"]],
	"break_the_loom": ["crew", ["rare"]],
	"storm_raft_cache": ["reward", ["rare"]],
	"drum_raft_bounty": ["risk", ["common", "rare"]],
	"drum_locker": ["hidden", []],
}
const CAMP_THINGS := 4
const CAMP_THINGS_M := 32.0
const OUT_OF_SIGHT := ["ground_the_kites"]
const THINGS_M := 80.0
const SUMMIT_M := 137.0
const PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"]
const PERCH_XZ := [[0.0, 515.0], [39.0, 447.5], [-39.0, 447.5]]
const PERCH_TOP_M := 152.0

var t := T.new("park_park_crown_test")


class EventMap:
	extends RefCounted
	var park := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park = JSON.parse_string(FileAccess.get_file_as_string(PARK_PATH))
	if not t.check("park_crown.json parses", park is Dictionary):
		quit(t.verdict())
		return
	var bake_stale: Array = ParkBake.freshness(PARK_PATH, BAKE_DIR)
	t.check("the bake is fresh", bake_stale.is_empty(), "; ".join(bake_stale))
	var graph_stale: Array = GraphTool.freshness(PARK_PATH, BAKE_DIR, BAKE_DIR)
	t.check("the graph is fresh", graph_stale.is_empty(), "; ".join(graph_stale))

	var info = JSON.parse_string(FileAccess.get_file_as_string(BAKE_DIR + "/graph.json"))
	if t.check("graph.json parses", info is Dictionary):
		t.check("no line errors", info["line_errors"].is_empty(), str(info["line_errors"]))
		var ruling := ruling_failures(info, park)
		t.check("the graph's ruling holds", ruling.is_empty(), "; ".join(ruling))
		for plant in planted_rulings(info):
			t.eq("planted: %s breaks the ruling" % plant[0], ruling_failures(plant[1], park).size(), 1)
		var graph = GraphLoader.read(BAKE_DIR + "/graph.bin")
		if t.check("graph.bin loads", graph != null):
			for row in park.contraption_rows:
				if row.kind != "cable":
					continue
				t.check(row.id + " catches a rolling ball on the deck", cable_reachable(graph, park.air.net_y, row))
				var lifted: Dictionary = row.duplicate(true)
				lifted.from[1] += 40.0
				t.check(row.id + " fails with a floating start", not cable_reachable(graph, park.air.net_y, lifted))
			_check_floor(graph, park)
			var far := farthest_from_things(graph, park)
			print("[things] farthest open spot %.1f m at (%.0f, %.0f), %d of %d over %.0f m" % [far["worst"], far["at"].x, far["at"].y, far["over"], far["open"], THINGS_M])
			t.check("something to do is within %.0f m of every open spot" % THINGS_M, far["open"] > 0 and far["over"] == 0, str(far))
			var bare: Dictionary = park.duplicate(true)
			bare["park_rows"] = bare["park_rows"].filter(func(row: Dictionary) -> bool: return not String(row["id"]).begins_with("landing_"))
			t.check("planted: a Landing without its posts is too empty", farthest_from_things(graph, bare)["over"] > 0)

	var fails := pin_failures(park)
	t.check("the stage's pins hold on the committed file", fails.is_empty(), "; ".join(fails))
	var thin := camps_without_things(park)
	var _full: bool = t.check("each camp has at least %d things to smash" % CAMP_THINGS, thin.is_empty(), "; ".join(thin))
	var laid: Dictionary = park
	var swept := laid.duplicate(true)
	swept["smash_rows"] = []
	var _bare: bool = t.check("planted: without its groups a camp is bare", not camps_without_things(swept).is_empty())
	var event_failures := lightning_failures(park)
	t.check("needle_strikes registers supported runtime event states", event_failures.is_empty(), "; ".join(event_failures))
	var cue_failures := music_cue_failures(park)
	t.check("every authored Crown telegraph and landing music cue resolves", cue_failures.is_empty(), "; ".join(cue_failures))
	var unknown_cue: Dictionary = park.duplicate(true)
	unknown_cue["event_rows"][0]["music_cue"]["land"] = "crown_unknown_cue_negative_control"
	t.eq("an unknown landing cue fails music resolution", music_cue_failures(unknown_cue).size(), 1)

	t.eq("the authored engage ring stays 120 m", float(park["landmark"]["reach_m"]), 120.0)
	t.eq("the Warden anchor stands +140 m on bowl_floor 128", park["landmark"]["warden"]["anchor"], WARDEN_ANCHOR)
	t.eq("the Warden flight path stays raised +140 m", park["landmark"]["warden"]["path"], WARDEN_PATH)

	var by_row := {}
	for row in park["park_rows"]:
		by_row[String(row["id"])] = row
	t.eq("the summit bowl keeps its 8 m depth", float(by_row["crown_bowl"]["size"][1]), 8.0)

	var heights := ParkTerrain._read_zstd(BAKE_DIR + "/ground.bin", ParkTerrain.SIDE * ParkTerrain.SIDE * 4).to_float32_array()
	var ground := func(x: float, z: float) -> float: return Terrain.grid_height(heights, x, z)
	var off := SmashFeet.off_ground(laid, ground)
	var _flat: bool = t.check("the things to smash stand on the ground", off.is_empty(), "; ".join(off))
	swept["smash_rows"] = [{"id": "tilted", "piece": "walk_rail", "at": [[-14, -616, 0]]}]
	var _tilt: bool = t.check("planted: a rail down the slope floats", SmashFeet.off_ground(swept, ground).size() == 1)
	t.near("bowl floor at beacon is 128 m", float(ground.call(0.0, 470.0)), BOWL_FLOOR, 0.05)

	var holder := Node3D.new()
	root.add_child(holder)
	var perch_failures := physical_perch_failures(park, holder, ground)
	t.check("physical perch centres and tops sit on bowl_floor 128 triangle", perch_failures.is_empty(), "; ".join(perch_failures))
	var tall_perch: Dictionary = park.duplicate(true)
	for row in tall_perch["park_rows"]:
		if row["id"] == "perch_spire_1":
			row["size"][1] += 3.0
	t.check("height-only perch mutation breaks physical mounting", not physical_perch_failures(tall_perch, holder, ground).is_empty())
	holder.free()

	var lines = JSON.parse_string(FileAccess.get_file_as_string(LINES_PATH))
	if t.check("the lines file parses", lines is Dictionary):
		var bad := line_failures(park, lines)
		t.check("every line's named waypoints resolve, start at drop_in and end at the landmark", bad.is_empty(), "; ".join(bad))

	# Planted: three pinned facts changed in a copy.
	var plant: Dictionary = park.duplicate(true)
	plant["waymarks"] = ["drop_in", "drum", "yard", "landmark"]
	plant["landmark"]["warden"]["mounting"] = "island"
	plant["contraption_rows"] = plant["contraption_rows"].filter(func(c: Dictionary) -> bool: return c["id"] != "thrower_yard")
	var planted := pin_failures(plant)
	print("[planted] %s" % "; ".join(planted))
	t.eq("planted copy breaks three pins", planted.size(), 3)

	var ramp_plant: Dictionary = park.duplicate(true)
	ramp_plant["park_rows"] = ramp_plant["park_rows"].filter(func(row): return row["id"] != "storm_raft_ramp")
	t.eq("missing east ramp breaks the canopy pin", pin_failures(ramp_plant), ["canopy row storm_raft_ramp missing or wrong stamp"])

	var gb_plant: Dictionary = park.duplicate(true)
	for r in gb_plant["park_rows"]:
		if String(r["id"]) == "landing":
			r["recipe"] = ParkRecipes.GREYBOX + "sky_island"
	t.check("planted greybox row breaks pins", not pin_failures(gb_plant).is_empty())

	var f := FileAccess.open(PLANT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(plant, " "))
	f.close()
	var plant_stale: Array = ParkBake.freshness(PLANT_PATH, BAKE_DIR)
	t.check("planted copy is stale against the committed bake", not plant_stale.is_empty(), "%d reasons" % plant_stale.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLANT_PATH))
	quit(t.verdict())


func _check_floor(graph, park: Dictionary) -> void:
	var beacon: Dictionary = GraphTool.beacon_check(graph, park)
	print("[beacon_ok] %s rise %.2f m on %s: %s" % [beacon["ok"], beacon["rise_m"], beacon["bowl"], "; ".join(beacon["reasons"])])
	t.check("the fight floor is one open bowl", beacon["ok"] and beacon["bowl"] == "crown_bowl", str(beacon["reasons"]))
	var steep: Dictionary = park.duplicate(true)
	for row in steep["park_rows"]:
		if row["id"] == "crown_bowl":
			row["size"][1] = 14
	t.check("planted: a bowl twice as steep is no fight floor", not GraphTool.beacon_check(graph, steep)["ok"])
	var stepped = GraphLoader.read(BAKE_DIR + "/graph.bin")
	stepped.py[GraphLoader.lattice_index(64.0, 470.0)] += 3.0
	t.check("planted: a 3 m step in the bowl fails the beacon rule", not GraphTool.beacon_check(stepped, park)["ok"])


static func camps_without_things(park: Dictionary) -> Array:
	var spots := []
	for row: Dictionary in park.get("smash_rows", []):
		for at: Array in row["at"]:
			spots.append(Vector2(at[0], at[1]))
	for row: Dictionary in park["destructible_rows"]:
		spots.append(Vector2(row["at"][0], row["at"][2]))
	var out := []
	for home: Dictionary in park["home_rows"]:
		var post := Vector2(home["post"]["at"][0], home["post"]["at"][1])
		var near: int = spots.filter(func(at: Vector2) -> bool: return at.distance_to(post) < CAMP_THINGS_M).size()
		if near < CAMP_THINGS:
			out.append("%d at %s" % [near, home["id"]])
	return out


static func ruling_failures(info: Dictionary, park: Dictionary) -> Array:
	var out := []
	for breach in info["breaches"]:
		if breach["rule"] != "sight" or not OUT_OF_SIGHT.has(breach["pocket"]):
			out.append("breach %s" % breach)
	if info["beacon_ok"] != true:
		out.append("beacon rule failed (%s)" % info["first_failed"])
	if info["spawn"].get("run") != true or info["spawn"].get("ok") != true:
		out.append("spawn rule %s" % info["spawn"])
	if info["routes"].size() != park["routes"].size():
		out.append("%d routes ruled, the park has %d" % [info["routes"].size(), park["routes"].size()])
	for id in info["routes"]:
		if not info["routes"][id].is_empty():
			out.append("route %s breaks: %s" % [id, info["routes"][id]])
	var by_id := {}
	for pocket in info["pockets"]:
		by_id[String(pocket["id"])] = pocket
	if by_id.size() != POCKETS.size():
		out.append("pockets %s" % [by_id.keys()])
	for id in POCKETS:
		if not by_id.has(id):
			out.append("pocket %s missing" % id)
		elif String(by_id[id]["role"]) != POCKETS[id][0] or by_id[id]["pay_rarities"] != POCKETS[id][1]:
			out.append("pocket %s is %s paying %s" % [id, by_id[id]["role"], by_id[id]["pay_rarities"]])
	if by_id.has("storm_raft_cache") and by_id.has("drum_raft_bounty") and by_id["storm_raft_cache"]["detour_m"] <= by_id["drum_raft_bounty"]["detour_m"]:
		out.append("the cache's detour is not longer than the bounty's")
	return out


static func planted_rulings(info: Dictionary) -> Array:
	var broken: Dictionary = info.duplicate(true)
	broken["routes"]["side_raft"] = ["storm_raft -> yard: no path"]
	var no_spawn: Dictionary = info.duplicate(true)
	no_spawn["spawn"] = {"run": false, "ok": false}
	var moved: Dictionary = info.duplicate(true)
	moved["breaches"].append({"pocket": "drum_locker", "rule": "clear_ring", "action": "move"})
	var cheap: Dictionary = info.duplicate(true)
	for pocket in cheap["pockets"]:
		if pocket["id"] == "storm_raft_cache":
			pocket["detour_m"] = 100
	return [["a broken route", broken], ["a spawn rule that never ran", no_spawn], ["a pocket that must move", moved], ["a cache by the road", cheap]]


# The open graph spot off the summit's fight floor, which stays clear on purpose, farthest from anything a player can hook, hit, open or fight.
static func farthest_from_things(graph, park: Dictionary) -> Dictionary:
	var things := PackedVector2Array()
	var summit := Vector2(BEACON[0], BEACON[1])
	var zones := ParkRecipes.clear_zones(park)
	for row: Dictionary in park["park_rows"]:
		if ParkRecipes.is_anchor_field(row):
			for post in ParkRecipes.anchor_posts(row, zones):
				things.append(Vector2(post.x, post.y))
	for row: Dictionary in park["contraption_rows"]:
		var at: Array = row.get("at", row.get("from"))
		things.append(Vector2(at[0], at[at.size() - 1]))
	for row: Dictionary in park["destructible_rows"]:
		things.append(Vector2(row["at"][0], row["at"][2]))
	for row: Dictionary in park["activity_rows"]:
		things.append(Vector2(row["at"][0], row["at"][1]))
	var out := {"open": 0, "over": 0, "worst": 0.0, "at": Vector2.ZERO}
	for node in graph.node_count():
		if graph.node_flags[node] & GraphLoader.OPEN == 0 or not is_finite(graph.d_spawn_node(node)):
			continue
		var here := Vector2(graph.px[node], graph.pz[node])
		if here.distance_to(summit) <= SUMMIT_M:
			continue
		out["open"] += 1
		var best := INF
		for thing in things:
			best = minf(best, here.distance_to(thing))
		if best > THINGS_M:
			out["over"] += 1
		if best > out["worst"]:
			out["worst"] = best
			out["at"] = here
	return out


static func cable_reachable(graph, net_y: float, cable: Dictionary) -> bool:
	var start := Vector3(cable.from[0], cable.from[1], cable.from[2])
	for node in graph.disc_nodes(Vector2(start.x, start.z), cable.radius):
		var floor_at: Vector3 = graph.position(node)
		if floor_at.y < net_y or not is_finite(graph.d_spawn_node(node)) or not is_finite(graph.d_landmark_node(node)):
			continue
		if start.distance_to(floor_at + Vector3.UP * Tuning.RADIUS) <= cable.radius:
			return true
	return false


static func lightning_failures(park: Dictionary) -> Array:
	var out := []
	var map := EventMap.new()
	map.park = park
	var director := EventDirector.new(813, {}, map, 14.0, func(_x, _z): return 0.0)
	var matches := []
	for state in director._park_states:
		if state.row.id == "needle_strikes":
			matches.append(state)
	if matches.size() != 1:
		return ["needle_strikes registered %d times, want 1" % matches.size()]
	var form := str(matches[0].row.telegraph.form)
	var landed := str(EventDirector.PARK_LAND_FACTS.get(form, ""))
	if form != "lightning_mark" or landed != "lightning_mark_landed" or EventKinds.world_row(form).is_empty() or EventKinds.world_row(landed).is_empty():
		out.append("needle_strikes unsupported owner records %s/%s" % [form, landed])
	return out


static func music_cue_failures(park: Dictionary, owner = MusicRows) -> Array:
	var out := []
	for row: Dictionary in park["event_rows"]:
		var context := {"theme": 2, "motif": "sable",
			"ancient": MusicRows.ANCIENT_VOICES.get(row["effect"].get("miniboss", ""), "reactor")}
		for phase in ["telegraph", "land"]:
			var id := str(row["music_cue"][phase])
			var cue: Dictionary = owner.cue(id, context)
			if cue.is_empty() or str(cue.get("family", "")) == "" or str(cue.get("voice", "")) == "" or cue.get("notes", []).is_empty() or bool(cue.get("rise", false)) != (phase == "telegraph"):
				out.append("%s %s cue %s does not resolve for its phase" % [row["id"], phase, id])
	return out


static func pin_failures(park: Dictionary) -> Array:
	var out := []
	if Array(park["waymarks"]) != WAYMARKS:
		out.append("waymarks %s, want %s" % [park["waymarks"], WAYMARKS])
	var lm: Dictionary = park["landmark"]
	if String(lm["id"]) != LANDMARK_ID or int(lm["beacon"][0]) != BEACON[0] or int(lm["beacon"][1]) != BEACON[1]:
		out.append("landmark %s at %s, want %s at %s" % [lm["id"], lm["beacon"], LANDMARK_ID, BEACON])
	var w: Dictionary = lm["warden"]
	for k in WARDEN:
		if w.get(k) != WARDEN[k]:
			out.append("warden %s %s, want %s" % [k, w.get(k), WARDEN[k]])
	var rows := {}
	for r in park["park_rows"]:
		var id := String(r["id"])
		rows[id] = r
		if String(r["recipe"]).begins_with(ParkRecipes.GREYBOX):
			out.append("%s carries greybox recipe %s" % [id, r["recipe"]])
	for id in CANOPY_ROWS:
		if not rows.has(id) or String(rows[id]["stamp"]) != "canopy":
			out.append("canopy row %s missing or wrong stamp" % id)
	var by_contraption := {}
	for c in park["contraption_rows"]:
		by_contraption[String(c["id"])] = c
	for id in THROWERS:
		if not by_contraption.has(id) or String(by_contraption[id]["kind"]) != "launcher":
			out.append("thrower %s missing or not a launcher" % id)
	if not by_contraption.has("raft_line") or String(by_contraption["raft_line"]["kind"]) != "cable":
		out.append("raft_line cable missing")
	var evs := {}
	for e in park["event_rows"]:
		evs[String(e["id"])] = true
	for id in KEPT_EVENTS:
		if not evs.has(id):
			out.append("kept event %s missing" % id)
	return out


static func line_failures(park: Dictionary, lines: Dictionary) -> Array:
	var out := []
	var names := {"drop_in": true, "landmark": true}
	for w in park["waymarks"]:
		names[String(w)] = true
	for r in park["park_rows"]:
		names[String(r["id"])] = true
	for a in park["activity_rows"]:
		names[String(a["id"])] = true
	var all := {}
	for key in PILOTS:
		if not lines["pilots"].has(key):
			out.append("pilot %s missing" % key)
			continue
		all[key] = lines["pilots"][key]["waypoints"]
	if not lines.has("floor"):
		out.append("floor line missing")
	else:
		all["floor"] = lines["floor"]["waypoints"]
	for key in all:
		var pts: Array = all[key]
		for p in pts:
			if p is String and not names.has(p):
				out.append("%s: %s does not resolve" % [key, p])
		if pts.is_empty() or pts[-1] != "landmark":
			out.append("%s does not end at the landmark" % key)
		if pts.is_empty() or pts[0] != "drop_in":
			out.append("%s does not start at drop_in" % key)
	return out


static func physical_perch_failures(park: Dictionary, parent: Node3D, ground: Callable) -> Array:
	var out := []
	var zones := ParkRecipes.clear_zones(park)
	for i in PERCH_XZ.size():
		var id := "perch_spire_%d" % (i + 1)
		var rows: Array = park["park_rows"].filter(func(row: Dictionary) -> bool: return row["id"] == id)
		if rows.size() != 1:
			out.append("%s missing" % id)
			continue
		var row: Dictionary = rows[0]
		if row["at"] != PERCH_XZ[i] or row["stamp"] != "" or not ParkRecipes.is_anchor_field(row):
			out.append("%s placement changed" % id)
		var node := ParkRecipes.place_anchor_field(row, parent, ground, zones)
		var shapes := ParkRecipes.collider_shapes(node)
		if int(node.get_meta("anchor_posts", 0)) != 1:
			out.append("%s has %d posts, want one" % [id, node.get_meta("anchor_posts", 0)])
		if ParkRecipes.anchor_fit_boxes(row).is_empty():
			out.append("%s is a plain block, not the rock that is drawn" % id)
		var top := -INF
		for shape: Dictionary in shapes:
			var foot: Vector3 = shape.global_transform.origin
			if shape.shape is ConvexPolygonShape3D:
				for p: Vector3 in shape.shape.points:
					top = maxf(top, (shape.global_transform * p).y)
				if Vector2(foot.x, foot.z).distance_to(Vector2(PERCH_XZ[i][0], PERCH_XZ[i][1])) > 0.01:
					out.append("%s stands at %s, want %s" % [id, foot, PERCH_XZ[i]])
			else:
				top = maxf(top, foot.y + (shape.shape as BoxShape3D).size.y * 0.5)
		print("[physical_perch] %s top %.6f" % [id, top])
		if absf(top - PERCH_TOP_M) > 0.05:
			out.append("%s top %.3f, want %.1f" % [id, top, PERCH_TOP_M])
		node.free()
	return out
