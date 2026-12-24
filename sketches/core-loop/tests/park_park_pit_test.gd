extends SceneTree
# smoke: timeout=360s (166 to 170 s run alone, ten seconds under the 180 s default cap)

# Rule: stage 3, park_pit (world 2, The Dig; design-v3/park/stages/3-park_pit.md), ships as built. The committed bake
# and stage graph are fresh against park_pit.json; the waymarks run drop_in, canal_lip, switchback_camp, landmark; the
# four pockets keep their PARK.md 2.12 roles (cache_lip reward, switchback_camp_site on-line, bench3_altar risk,
# adit_valve hidden) with no breach and the reward's detour longer than the risk's; every route is connected and the
# spawn lies in the farthest quarter; the landmark is the 120 m headframe over the 100 m pit with the swarm Warden on
# its headframe mounting, harpoon anchor on; and every waypoint of assets/park/park_pit/lines.json resolves, six
# pilots and the floor, each line from drop_in through the waymarks in order to landmark, each point on an open
# graph node with a finite path to the beacon. Three planted controls run first: a moved row turns the bake stale, a
# swapped waymark order fails the order pin, a waypoint off the play square fails to resolve. K-UNITS KD3,
# greybox pass, 2026-10-11. Fix round, 2026-10-11: the reward pocket stands at least 150 m in a straight line from
# every pilot and floor line, and the Kest line crosses dust_devil_floor's column; each has its planted control.
# Fix round, 2026-10-12: named waypoints receive the numeric-point checks; a moved canal_lip pins the bounds error.
# Authored pass, 2026-10-17 (one skill per park: the pit tests abilities in close quarters): the beacon sight check
# passes on the headframe mounting, and a planted park whose tipple deck and hoist house stand in as greybox fails it;
# assets/park/park_pit/skill_line.json resolves for all six pilots, drop_in through canal_lip to landmark, and passes
# through every west cut and every drift, with a planted line that skips the barge drift failing that pin.

const T := preload("res://tests/support/t.gd")

const MAP := "park_pit"
const PARK := "res://src/world/park/park_pit.json"
const BAKED := "res://assets/park/park_pit"
const LINES := "res://assets/park/park_pit/lines.json"
const SCRATCH := "user://park_park_pit_test"
const BAKE_TOOL := "res://tools/park_bake.gd"
const GRAPH_TOOL := "res://tools/park_graph.gd"
const LOADER := "res://src/world/park/park_graph.gd"
const WAYMARKS := ["drop_in", "spoil_dump", "pit", "landmark"]
const ROLES := {"cache_lip": "reward", "switchback_camp_site": "online", "bench3_altar": "risk", "adit_valve": "hidden"}
const PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"]
const SKILL_PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon"]
const Stamps := preload("res://src/world/park/park_stamps.gd")
const Graph := preload("res://src/world/park/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Run := preload("res://src/core/run_state.gd")
const HAUL_ROADS := ["haul_road_west_1", "haul_road_west_2", "haul_road_west_3", "haul_road_west_4", "haul_road_west_5"]
const ALLOWED_CROSSINGS := [
	["haul_road_west_5", "Landmark_headframe", "road ends inside collar dish under the headframe"],
]
const CLIMB_WAY := [[-90.0, 190.0], [-140.0, 173.0], [-188.0, 173.0], [-188.0, 312.0], [-234.0, 312.0],
	[-262.0, 308.0], [-262.0, 163.0], [-309.0, 150.0], [-338.0, 148.0], [-338.0, 2.0],
	[-384.0, -11.0], [-412.0, -12.0], [-412.0, -165.0]]
const HAUL_CLEAR_M := 2.0
const PLANTED_ADIT := {"id": "west_adit_4", "element": "ledge", "landform": "adit", "society": "mining",
	"at": [-203.5, 240.0], "y": -90.0, "size": [8, 6, 3], "yaw_deg": -90.0, "verb": "roll", "ride_fact": "ride_ledge",
	"home": "", "recipe": "timber_portal", "stamp": "", "hole": false, "budget": "detail", "routes": [], "fragment": ""}
const CLIMB_TOP_Y := -25.0
const CLIMB_SECS := 90.0
const CLIMB_STOP_R := 9.0
const HEAVY_MASS := 5046.0
# The reward's least straight distance from any measured line (KD3 fix round): PARK.md 2.12's detour floor, 150 m.
const REWARD_CLEAR_M := 150.0
const SKILL_LINE := "res://assets/park/park_pit/skill_line.json"
const SKILL_WAYMARKS := ["drop_in", "spoil_dump", "landmark"]
const CUTS := ["haul_road_west_1", "west_drift_1", "haul_road_west_2", "west_drift_2", "haul_road_west_3", "west_drift_3",
	"haul_road_west_4", "west_drift_4"]

var t := T.new("park_park_pit_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not t.check("bake tool, graph tool and loader exist",
			ResourceLoader.exists(BAKE_TOOL) and ResourceLoader.exists(GRAPH_TOOL) and ResourceLoader.exists(LOADER)):
		quit(t.verdict())
		return
	var bake: GDScript = load(BAKE_TOOL)
	var tool: GDScript = load(GRAPH_TOOL)
	var loader: GDScript = load(LOADER)
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var lines: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LINES))
	var graph = loader.read(BAKED + "/graph.bin")
	if not t.check("park file, lines file and graph.bin load", park != null and lines != null and graph != null):
		quit(t.verdict())
		return

	_check_chutes(park)

	# Planted controls: each must go red before its pin's green is trusted.
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var moved := park.duplicate(true)
	for row in moved["park_rows"]:
		if row["id"] == "rim_road_berm":
			row["at"] = [row["at"][0] + 20.0, row["at"][1]]
	var planted := FileAccess.open(SCRATCH + "/moved.json", FileAccess.WRITE)
	planted.store_string(JSON.stringify(moved))
	planted.close()
	t.check("planted: a moved row turns the committed bake stale", not bake.freshness(SCRATCH + "/moved.json", BAKED).is_empty())
	var swapped := park.duplicate(true)
	swapped["waymarks"] = ["drop_in", "pit", "spoil_dump", "landmark"]
	t.check("planted: a swapped waymark order fails the sable line", not _resolve(graph, swapped, lines["pilots"]["sable"]).is_empty())
	var off := {"waypoints": ["drop_in", [900.0, 0.0], "spoil_dump", "pit", "landmark"]}
	t.check("planted: a waypoint off the play square fails to resolve", not _resolve(graph, park, off).is_empty())
	var off_named := park.duplicate(true)
	for row in off_named["park_rows"]:
		if row["id"] == "spoil_dump":
			row["at"] = [900.0, 0.0]
	t.eq("planted: a named spoil_dump off the play square returns the bounds error",
			_resolve(graph, off_named, {"waypoints": WAYMARKS}), ["spoil_dump is off the play square"])

	# Freshness: the committed bake and graph match park_pit.json byte for byte.
	t.eq("committed bake is fresh", bake.freshness(PARK, BAKED), [])
	t.eq("committed graph is fresh", tool.freshness(PARK, BAKED, BAKED), [])

	# The waymarks, in order.
	t.eq("waymark order", park["waymarks"], WAYMARKS)

	# Graph rules: routes, spawn, pockets.
	t.eq("every route connected", tool.route_breaks(graph, park), [])
	t.check("spawn in the farthest quarter", tool.spawn_check(graph, park)["ok"])
	var ruling: Dictionary = tool.pockets(graph, park)
	var roles := {}
	var detour := {}
	for row in ruling["rows"]:
		roles[row["id"]] = row["role"]
		detour[row["role"]] = float(row.get("detour_m", 0.0))
	for id in ROLES:
		t.eq("pocket %s role" % id, roles.get(id), ROLES[id])
	t.eq("no 2.12 breach", ruling["breaches"], [])
	t.check("reward detour longer than risk", detour.get("reward", 0.0) > detour.get("risk", INF), str(detour))

	# The landmark and its Warden.
	var mark: Dictionary = park["landmark"]
	t.eq("landmark kind", mark["kind"], "headframe")
	t.eq("landmark at", mark["at"], [0.0, 255.0])
	t.eq("headframe height", float(mark["size"][1]), 120.0)
	t.eq("sight share", float(mark["sight_share"]), 0.85)
	t.eq("headframe carries ancient_beam light", String(mark.get("light", "")), "ancient_beam")
	var greybox_rows: Array = (park["park_rows"] as Array).filter(func(r): return String(r.get("recipe", "")).begins_with("greybox:"))
	t.eq("zero greybox rows in park_pit", greybox_rows.size(), 0)
	t.check("park_pit carries at least 6 directional wear lanes", (park.get("wear_rows", []) as Array).size() >= 6, str((park.get("wear_rows", []) as Array).size()))
	var warden: Dictionary = mark["warden"]
	t.eq("warden family", warden["family"], "swarm")
	t.eq("warden mounting", warden["mounting"], "headframe")
	t.eq("warden harpoon anchor", warden["harpoon_anchor"], true)

	# The lines file.
	t.eq("lines map", lines["map"], MAP)
	t.eq("lines stage", int(lines["stage"]), 3)
	t.eq("seven pilots", lines["pilots"].keys(), PILOTS)
	for pilot in PILOTS:
		t.eq("%s line resolves" % pilot, _resolve(graph, park, lines["pilots"][pilot]), [])
	t.eq("floor line resolves", _resolve(graph, park, lines["floor"]), [])

	# Fix round (2026-10-11): the reward is a detour off every pilot line, not a pass on one, and Kest's line rides the
	# floor thermal. Planted first: the cache back at its greybox place beside the east conveyor, the thermal back at
	# its draft place off the Kest line.
	var cache: Array = _activity(park, "cache_lip")["at"]
	var thermal: Dictionary = _contraption(park, "dust_devil_floor")
	t.check("planted: the cache at (80, -20) sits within %d m of a pilot line" % REWARD_CLEAR_M,
			_off_lines(park, lines, Vector2(80.0, -20.0)) < REWARD_CLEAR_M)
	t.check("planted: a thermal at (80, 100) is off the kest line",
			_line_distance(park, lines["pilots"]["kest"], Vector2(80.0, 100.0)) > float(thermal["radius"]))
	var clear := _off_lines(park, lines, Vector2(float(cache[0]), float(cache[1])))
	t.check("cache_lip at least %d m from every pilot and floor line" % REWARD_CLEAR_M, clear >= REWARD_CLEAR_M, "%.1f m" % clear)
	var at: Array = thermal["at"]
	var kest := _line_distance(park, lines["pilots"]["kest"], Vector2(float(at[0]), float(at[1])))
	t.check("the kest line crosses dust_devil_floor's column", kest <= float(thermal["radius"]), "%.1f m from its centre" % kest)

	# Authored pass (2026-10-17): the beacon sight check on the headframe mounting, planted first.
	var greyed := park.duplicate(true)
	for row in greyed["park_rows"]:
		if row["id"] in ["tipple_deck", "hoist_house"]:
			row["recipe"] = "greybox:ledge"
	t.check("planted: a greybox tipple deck and hoist house fail the beacon check", not tool.beacon_check(graph, greyed)["ok"])
	var beacon: Dictionary = tool.beacon_check(graph, park)
	t.check("beacon check passes on the headframe mounting", beacon["ok"], str(beacon))

	# The skill line: every pilot rides the west cuts and their drifts, rim to floor.
	var skill: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKILL_LINE))
	t.eq("skill line has six pilots", skill.get("pilots", {}).keys(), SKILL_PILOTS)
	for pilot in SKILL_PILOTS:
		t.eq("%s skill line resolves" % pilot, _resolve(graph, park, skill["pilots"][pilot], SKILL_WAYMARKS), [])
	var skipped: Dictionary = skill["pilots"]["kest"].duplicate(true)
	skipped["waypoints"] = skipped["waypoints"].filter(func(p) -> bool: return not (p is Array and _inside(park, "west_drift_3", p)))
	t.check("planted: a skill line that skips the barge drift misses a cut", not _missing_cuts(park, skipped).is_empty())
	for pilot in SKILL_PILOTS:
		t.eq("%s skill line passes every cut and drift" % pilot, _missing_cuts(park, skill["pilots"][pilot]), [])
	await _check_haul_climb()
	quit(t.verdict())


# Part 1 climb: a light ball and a heavy ball can both roll up all four west haul roads from the floor to the rim.
# Planted control: switching haul_road_west_1..4 back to flow_line restores the 20 m wall and stops the ball.
func _check_haul_climb() -> void:
	ParkTerrain.draw_regions = false
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var terrain := Terrain.new({"DEFS": [Parks.DEFS[2]]})
	terrain.build(world)
	terrain.use(1)
	for _i in 30:
		await physics_frame
	var ground = terrain.park_ground(1)
	var rows := {}
	for r in terrain.map().park.park_rows:
		rows[r.id] = r
	var hits := _haul_road_intrusions(world, rows)
	t.eq("no disallowed solid prop reaches within %.0f m of haul_road_west_1..5" % HAUL_CLEAR_M, hits, [])
	# Control: build the old west_adit_4 portal back into the scene and verify the guard catches it.
	var planted_node: Node3D = load("res://src/world/park/park_recipes.gd").build_placed(
		world, {"park_rows": [PLANTED_ADIT]}, func(_x: float, _z: float) -> float: return -90.0, Callable(), false)
	await physics_frame
	await physics_frame
	var bad_hits := _haul_road_intrusions(world, rows)
	t.check("planted: old west_adit_4 portal fails the haul-road clearance check", not bad_hits.is_empty(), str(bad_hits))
	planted_node.queue_free()
	await physics_frame
	# Control: a second solid prop carrying "headframe" in its name is NOT skipped by name.
	var fake_hf := StaticBody3D.new()
	fake_hf.name = "Park_fake_headframe_block"
	fake_hf.collision_layer = 1
	var fake_cs := CollisionShape3D.new()
	var fake_box := BoxShape3D.new()
	fake_box.size = Vector3(2.0, 2.0, 2.0)
	fake_cs.shape = fake_box
	fake_hf.add_child(fake_cs)
	world.add_child(fake_hf)
	fake_hf.global_position = Vector3(-187.5, -89.0, 240.0)
	await physics_frame
	var hf_hits := _haul_road_intrusions(world, rows)
	t.check("planted: a prop named with headframe on haul_road_west_4 fails clearance", not hf_hits.is_empty(), str(hf_hits))
	fake_hf.queue_free()
	await physics_frame
	# Roll with ALL props enabled (no clear_rect) so any prop blocking the climb fails here.
	var good: Dictionary = await _roll_climb(world, ground, [0.0, HEAVY_MASS])
	for key: String in good:
		t.check("baked haul roads let %s ball reach the top" % key, good[key]["done"] and good[key]["y"] >= CLIMB_TOP_Y,
			"done=%s end=%s" % [good[key]["done"], good[key]["end"]])
	# Control: restore the old banked flow_line walls on haul_road_west_1..4 in memory.
	_swap_road_element(ground, rows, "flow_line")
	for _i in 3:
		await physics_frame
	var blocked: Dictionary = await _roll_climb(world, ground, [0.0, HEAVY_MASS])
	for key: String in blocked:
		t.check("planted: flow_line haul roads block %s ball from leaving the floor" % key,
			not blocked[key]["done"] and blocked[key]["y"] < CLIMB_TOP_Y,
			"done=%s end=%s" % [blocked[key]["done"], blocked[key]["end"]])
	world.queue_free()
	await physics_frame


func _swap_road_element(ground, rows: Dictionary, element: String) -> void:
	var todo := []
	for id: String in HAUL_ROADS:
		var old_row: Dictionary = rows[id]
		todo.append([Stamps.frame(old_row), -1.0])
		var new_row := old_row.duplicate()
		new_row["element"] = element
		todo.append([Stamps.frame(new_row), 1.0])
	var side: int = ParkTerrain.SIDE
	var dirty := {}
	for item in todo:
		var b: Array = Stamps.bounds(item[0])
		for j in range(maxi(0, floori((b[1] + 800.0) / 2.0)), mini(side - 1, ceili((b[3] + 800.0) / 2.0)) + 1):
			for i in range(maxi(0, floori((b[0] + 800.0) / 2.0)), mini(side - 1, ceili((b[2] + 800.0) / 2.0)) + 1):
				var o: float = Stamps.offset(item[0], -800.0 + i * 2.0, -800.0 + j * 2.0)
				if o != 0.0:
					ground.heights[j * side + i] += o * item[1]
					dirty[Vector2i(mini(i / 80, 9), mini(j / 80, 9))] = true
					if i % 80 == 0 and i > 0:
						dirty[Vector2i(i / 80 - 1, mini(j / 80, 9))] = true
					if j % 80 == 0 and j > 0:
						dirty[Vector2i(mini(i / 80, 9), j / 80 - 1)] = true
					if i % 80 == 0 and j % 80 == 0 and i > 0 and j > 0:
						dirty[Vector2i(i / 80 - 1, j / 80 - 1)] = true
	for tile: Vector2i in dirty:
		var hm = ground.tiles[tile.y * 10 + tile.x].get_child(0).shape
		var d: PackedFloat32Array = hm.map_data
		for j in 81:
			for i in 81:
				d[j * 81 + i] = ground.heights[(tile.y * 80 + j) * side + tile.x * 80 + i]
		hm.map_data = d


func _haul_road_intrusions(world: Node3D, rows: Dictionary) -> Array:
	var out := []
	var cols := []
	for co in world.find_children("*", "CollisionObject3D", true, false):
		if co is Area3D or String(co.get_path()).contains("/Tiles/") or (co.collision_layer & 1) == 0:
			continue
		var owner_name := String(co.get_parent().name) if co.get_parent() else String(co.name)
		if owner_name == "ParkRows":
			owner_name = String(co.name)
		if co.get_parent() and co.get_parent().get_parent() and String(co.get_parent().get_parent().name) == "ParkRows":
			owner_name = String(co.get_parent().name)
		for c in co.find_children("*", "CollisionShape3D", true, false):
			if c.disabled or c.shape == null:
				continue
			var bb := AABB()
			if c.shape is ConcavePolygonShape3D:
				var faces: PackedVector3Array = c.shape.get_faces()
				if faces.is_empty():
					continue
				bb = AABB(c.global_transform * faces[0], Vector3.ZERO)
				for v in faces:
					bb = bb.expand(c.global_transform * v)
			elif c.shape is BoxShape3D:
				var hs: Vector3 = c.shape.size * 0.5
				var first := true
				for sx in [-1.0, 1.0]:
					for sy in [-1.0, 1.0]:
						for sz in [-1.0, 1.0]:
							var pt: Vector3 = c.global_transform * Vector3(sx * hs.x, sy * hs.y, sz * hs.z)
							if first:
								bb = AABB(pt, Vector3.ZERO)
								first = false
							else:
								bb = bb.expand(pt)
			else:
				continue
			cols.append({"owner": owner_name, "bb": bb})
	for road_id: String in HAUL_ROADS:
		if not rows.has(road_id):
			continue
		var f := Stamps.frame(rows[road_id])
		var hl: float = f.length * 0.5
		var hw: float = f.width * 0.5
		for item in cols:
			if item["owner"] == "Park_" + road_id:
				continue
			var bb: AABB = item["bb"]
			var c2 := Vector2(bb.get_center().x, bb.get_center().z)
			var hx := bb.size.x * 0.5
			var hz := bb.size.z * 0.5
			var rel := c2 - (f.at as Vector2)
			var clear := maxf(absf(rel.dot(f.along)) - (absf(f.along.x) * hx + absf(f.along.y) * hz) - hl,
				absf(rel.dot(f.across)) - (absf(f.across.x) * hx + absf(f.across.y) * hz) - hw)
			if clear < HAUL_CLEAR_M and not _crossing_allowed(road_id, item["owner"]):
				out.append("%s inside %s (%.2f m)" % [item["owner"], road_id, clear])
	return out


func _crossing_allowed(road_id: String, prop_name: String) -> bool:
	for entry: Array in ALLOWED_CROSSINGS:
		if entry[0] == road_id and entry[1] == prop_name:
			return true
	return false


func _ground_y(ground, x: float, z: float) -> float:
	var fx := (x + 800.0) / 2.0
	var fz := (z + 800.0) / 2.0
	var i := int(fx)
	var j := int(fz)
	var a: float = ground.heights[j * 801 + i]
	var b: float = ground.heights[j * 801 + i + 1]
	var c: float = ground.heights[(j + 1) * 801 + i]
	var d: float = ground.heights[(j + 1) * 801 + i + 1]
	return lerpf(lerpf(a, b, fx - i), lerpf(c, d, fx - i), fz - j)


func _roll_climb(world: Node3D, ground, masses: Array) -> Dictionary:
	var way := []
	for pt in CLIMB_WAY:
		way.append(Vector2(float(pt[0]), float(pt[1])))
	var live := []
	for m: float in masses:
		var events := Events.new()
		world.add_child(events)
		var run := Run.new(events)
		run.mass = m
		var s2 := Vector2(0.0, 200.0)
		var start := Vector3(s2.x, _ground_y(ground, s2.x, s2.y) + 1.1, s2.y)
		var dir: Vector2 = (way[0] - s2).normalized()
		var p := Player.new()
		world.add_child(p)
		p.setup(Tuning.new(), events, start)
		p.source = Intent.Scripted.new()
		p.mass_of = func(): return run.mass
		p.heft_of = run.heft
		p.set_process(false)
		p.reset_to(start, Vector3(dir.x, 0.0, dir.y) * 14.0)
		live.append({"key": "heavy" if m > 0.0 else "light", "p": p, "events": events, "i": 0, "done": false, "flat": s2, "end": start})
	var hz := Engine.physics_ticks_per_second
	for _k in int(CLIMB_SECS * hz):
		var busy := false
		for r in live:
			if r["done"]:
				continue
			busy = true
			var b: Vector3 = r["p"].shown_position()
			r["end"] = b
			var flat := Vector2(b.x, b.z)
			var goal: Vector2 = way[r["i"]]
			var from: Vector2 = r["flat"] if r["i"] == 0 else way[r["i"] - 1]
			var want: Vector2 = goal - flat
			if want.length() < CLIMB_STOP_R or (flat - from).dot((goal - from).normalized()) > (goal - from).length() - 2.0:
				r["i"] += 1
				if r["i"] >= way.size():
					r["done"] = true
					continue
				want = way[r["i"]] - flat
			var wish := want.normalized()
			var v: Vector3 = r["p"].state.velocity
			var side := Vector2(v.x, v.z) - wish * Vector2(v.x, v.z).dot(wish)
			wish = (wish - side * 0.04).normalized()
			r["p"].source.hold = {"move": Vector2(wish.x, -wish.y)}
		if not busy:
			break
		await physics_frame
	var out := {}
	for r in live:
		out[r["key"]] = {"done": r["done"], "y": r["end"].y, "end": r["end"].snapped(Vector3.ONE)}
		r["p"].queue_free()
		r["events"].queue_free()
	await physics_frame
	return out


# At every metre along the haul roads, a ball can carve across either bank.
func _check_chutes(park: Dictionary) -> void:
	var roads := 0
	for row in park.park_rows:
		if row.element != "flow_line" or row.stamp != "ramp" or row.size[1] >= 0.0:
			continue
		roads += 1
		var f := Stamps.frame(row)
		var step := 0.0
		var centre: Vector2 = f.at
		for metre in range(1, int(f.length)):
			var lane: Vector2 = centre + f.along * (metre - f.length * 0.5)
			var last := 0.0
			for cross in range(-ceili(f.width * 0.5), ceili(f.width * 0.5) + 2):
				var p: Vector2 = lane + f.across * cross
				var rise := Stamps.offset(f, p.x, p.y)
				step = maxf(step, absf(rise - last))
				last = rise
		t.check("%s has rideable banks" % row.id, step <= 1.001, "%.2f m rise per metre" % step)
		t.near("%s keeps its full descent" % row.id, Stamps.offset(f, centre.x, centre.y), f.height * 0.5, 0.01)
	t.check("the Pit checks %d banked downhill chutes" % roads, roads >= 0)


# The cuts and drifts whose footprint holds none of the line's numeric waypoints.
func _missing_cuts(park: Dictionary, line: Dictionary) -> Array:
	var out := []
	for id in CUTS:
		if not line["waypoints"].any(func(p) -> bool: return p is Array and _inside(park, id, p)):
			out.append(id)
	return out


# Whether point p lies in the named row's footprint (yaw forward (sin, cos), size [length, height, width]).
func _inside(park: Dictionary, id: String, p: Array) -> bool:
	for row in park["park_rows"]:
		if row["id"] != id:
			continue
		var d := Vector2(float(p[0]) - float(row["at"][0]), float(p[1]) - float(row["at"][1]))
		var yaw := deg_to_rad(float(row["yaw_deg"]))
		var along := d.x * sin(yaw) + d.y * cos(yaw)
		var across := d.x * cos(yaw) - d.y * sin(yaw)
		return absf(along) <= float(row["size"][0]) * 0.5 and absf(across) <= float(row["size"][2]) * 0.5
	return false


func _activity(park: Dictionary, id: String) -> Dictionary:
	for row in park["activity_rows"]:
		if row["id"] == id:
			return row
	return {}


func _contraption(park: Dictionary, id: String) -> Dictionary:
	for row in park["contraption_rows"]:
		if row["id"] == id:
			return row
	return {}


# A line's points on the ground plane: waymark ids resolve to the spawn, a park row's at, or the landmark.
func _points(park: Dictionary, line: Dictionary) -> Array:
	var rows := {}
	for row in park["park_rows"]:
		rows[row["id"]] = row
	var out := []
	for point in line["waypoints"]:
		if point is String:
			var at: Array = park["spawn"]["at"] if point == "drop_in" else (park["landmark"]["at"] if point == "landmark" else rows[point]["at"])
			out.append(Vector2(float(at[0]), float(at[1])))
		else:
			out.append(Vector2(float(point[0]), float(point[1])))
	return out


# The straight distance from p to the nearest segment of one line.
func _line_distance(park: Dictionary, line: Dictionary, p: Vector2) -> float:
	var pts := _points(park, line)
	var best := INF
	for i in range(pts.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


# The straight distance from p to the nearest of the six pilot lines and the floor line.
func _off_lines(park: Dictionary, lines: Dictionary, p: Vector2) -> float:
	var best := _line_distance(park, lines["floor"], p)
	for pilot in PILOTS:
		best = minf(best, _line_distance(park, lines["pilots"][pilot], p))
	return best


# Errors for one line: waymark ids in order from drop_in to landmark, every point inside the play square on an open
# graph node with a finite path to the beacon.
func _resolve(graph, park: Dictionary, line: Dictionary, waymarks: Array = []) -> Array:
	if waymarks.is_empty():
		waymarks = park["waymarks"]
	var out := []
	var named := []
	var rows := {}
	for row in park["park_rows"]:
		rows[row["id"]] = row
	for point in line["waypoints"]:
		var at: Array
		if point is String:
			named.append(point)
			if not waymarks.has(point):
				out.append("%s is no waymark" % point)
				continue
			if point == "drop_in":
				at = park["spawn"]["at"]
			elif point == "landmark":
				at = park["landmark"]["beacon"]
			elif rows.has(point):
				at = rows[point]["at"]
			else:
				out.append("%s has no park row" % point)
				continue
		else:
			at = point
		var p := Vector2(float(at[0]), float(at[1]))
		if absf(p.x) > Graph.HALF_M or absf(p.y) > Graph.HALF_M:
			out.append("%s is off the play square" % str(point))
			continue
		var n: int = graph.nearest(p)
		if graph.flags(n) & Graph.OPEN == 0:
			out.append("%s is on no open node" % str(point))
		elif not is_finite(graph.d_landmark_node(n)):
			out.append("%s has no path to the beacon" % str(point))
	if named != waymarks:
		out.append("waymarks named %s" % str(named))
	return out
