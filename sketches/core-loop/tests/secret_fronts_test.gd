extends SceneTree

const SecretFronts := preload("res://src/world/secret_fronts.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("secret_fronts_test")


func _make_wall(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _initialize() -> void:
	_check_table_natural_sizes_and_recess()
	_check_housings()
	_check_fitted_mouth()
	_check_housing_assignments_and_lines()
	_check_own_front()
	_check_ordinary_cache_untouched()
	_check_row_front_propagation()
	_check_planted_faults()
	await _check_left_half_made()
	quit(_t.verdict())


func _check_table_natural_sizes_and_recess() -> void:
	for id in SecretFronts.FRONTS:
		var row: Dictionary = SecretFronts.FRONTS[id]
		var whole_path := String(row.get("whole", ""))
		_t.check("%s whole loads" % id, whole_path != "" and ResourceLoader.exists(whole_path), whole_path)
		for opt_key in ["broken", "loose", "ring"]:
			var p := String(row.get(opt_key, ""))
			if p != "":
				_t.check("%s %s loads" % [id, opt_key], ResourceLoader.exists(p), p)
		var site := Node3D.new()
		root.add_child(site)
		var info := SecretFronts.from_spec({"front": id})
		var state := SecretFronts.build(site, info, Callable(self, "_make_wall"))
		var wall: StaticBody3D = state["wall"]
		var shape := wall.get_child(0) as CollisionShape3D
		var solid_sz := (shape.shape as BoxShape3D).size
		var whole_node: Node3D = state["whole"]
		_t.check("%s builds FrontWhole" % id, whole_node != null)
		if whole_node != null:
			var drawn := SecretFronts.local_aabb(whole_node).size
			_t.check("%s natural drawn size matches solid within 0.25m" % id,
				SecretFronts.check_size(drawn, solid_sz),
				"drawn=%s solid=%s" % [str(drawn), str(solid_sz)])
		_t.check("%s has no CacheShell" % id, not SecretFronts.has_legacy_cache(site))
		_t.check("%s has recessed room (not bare slab)" % id, site.find_child("FrontRecess", true, false) != null)
		_t.check("%s board hidden before break" % id, not (state["board_node"] as Node3D).visible)
		SecretFronts.break_open(site, state, site, Callable(), Vector3(0.0, 0.0, -20.0))
		_t.check("%s board revealed after break" % id, (state["board_node"] as Node3D).visible)
		var has_after: bool = (
			site.find_child("FrontBroken", true, false) != null
			or site.find_child("FrontLoose", true, false) != null
			or site.find_child("FrontSwungDoor", true, false) != null
		)
		_t.check("%s leaves broken, loose, or swung piece" % id, has_after)
		site.free()


func _check_own_front() -> void:
	var site := Node3D.new()
	root.add_child(site)
	var info := SecretFronts.from_spec({"front": "own", "size": [7.5, 5.2, 2.0]})
	_t.eq("own front id", String(info.get("front", "")), "own")
	var state := SecretFronts.build(site, info, Callable(self, "_make_wall"))
	var wall: StaticBody3D = state["wall"]
	var bs := (wall.get_child(0) as CollisionShape3D).shape as BoxShape3D
	_t.eq("own solid size", bs.size, Vector3(7.5, 5.2, 2.0))
	_t.check("own adds no FrontWhole", state["whole"] == null)
	_t.check("own adds no FrontRecess", site.find_child("FrontRecess", true, false) == null)
	_t.check("own has no CacheShell", not SecretFronts.has_legacy_cache(site))
	_t.check("own board hidden before break", not (state["board_node"] as Node3D).visible)
	SecretFronts.break_open(site, state, site)
	_t.check("own board revealed after break", (state["board_node"] as Node3D).visible)
	site.free()


# A park that is left while a front still makes its pieces leaves none of them behind.
func _check_left_half_made() -> void:
	await process_frame
	var park := Node3D.new()
	root.add_child(park)
	var site := Node3D.new()
	park.add_child(site)
	var state := SecretFronts.build(site, SecretFronts.from_spec({"front": "vault_shutter", "size": [6.0, 5.0, 1.0]}), _make_wall)
	# The steps are made by hand here, one at a time.
	var queue: SecretFronts.FrontPrepQueue = park.get_meta("secret_front_prep")
	queue.process_mode = Node.PROCESS_MODE_DISABLED
	var views: Array[MeshInstance3D] = []
	for i in 600:
		queue.step_fn.call(site, state, 0)
		for part: Dictionary in state["prep_job"].get("parts", []):
			views.append_array(part["views"])
		if not views.is_empty() or state["prep_done"]:
			break
		await process_frame
	_t.check("the front is left half made", not views.is_empty() and not state["prep_done"])
	park.free()
	_t.eq("and no piece of it stays behind", views.filter(func(view) -> bool: return is_instance_valid(view)).size(), 0)


func _check_ordinary_cache_untouched() -> void:
	_t.eq("no front field returns empty", SecretFronts.from_spec({"id": "cracked_cache"}), {})


func _check_row_front_propagation() -> void:
	var rows := {
		"test_find": {"world": 1, "map": "park_test_front", "kind": "crack", "front": "brick_infill",
			"spots": [{"site": "test_site", "at": [10, 20], "face": [1, 0]}]},
		"test_own": {"world": 3, "map": "park_test_front", "kind": "crack", "front": "own", "size": [4, 5, 2],
			"spots": [{"site": "test_site", "at": [30, 40], "face": [0, 1]}]},
	}
	var built_all := Secrets.find_sites("park_test_front", 1, rows)
	_t.eq("find_sites returns 2 synthetic rows", built_all.size(), 2)
	var by_id := {}
	for entry in built_all:
		by_id[String(entry.get("row", ""))] = entry
	_t.eq("find copies front", String(by_id["test_find"].get("front", "")), "brick_infill")
	_t.eq("own copies size", by_id["test_own"].get("size", []), [4, 5, 2])
	for id in Secrets.all_rooms():
		var r: Dictionary = Secrets.all_rooms()[id]
		if r.has("front"):
			_t.check("room %s front known" % id, SecretFronts.known(String(r["front"])), String(r["front"]))
	for id in Secrets.all_finds():
		var f: Dictionary = Secrets.all_finds()[id]
		if f.has("front"):
			_t.check("find %s front known" % id, SecretFronts.known(String(f["front"])), String(f["front"]))
		for sp in f.get("spots", []):
			if (sp as Dictionary).has("front"):
				_t.check("find %s spot front known" % id, SecretFronts.known(String(sp["front"])), String(sp["front"]))
	var trail: Dictionary = PilotStory.PATCH_TRAIL
	for node_id in trail:
		var node: Dictionary = trail[node_id]
		var spots_by_map: Dictionary = node.get("spots", {})
		for map_id in spots_by_map:
			for sp in spots_by_map[map_id]:
				if (sp as Dictionary).has("front"):
					_t.check("trail %s/%s front known" % [node_id, map_id], SecretFronts.known(String(sp["front"])), String(sp["front"]))


func _check_planted_faults() -> void:
	# 1. Planted wrong size on a real table entry run through the real check_size() guard.
	var brick_site := Node3D.new()
	root.add_child(brick_site)
	var brick_state := SecretFronts.build(brick_site, SecretFronts.from_spec({"front": "brick_infill"}), Callable(self, "_make_wall"))
	var real_drawn := SecretFronts.local_aabb(brick_state["whole"]).size
	var bad_solid := real_drawn + Vector3(0.85, 0.0, 0.0)
	_t.check("planted bad row size fails check_size", not SecretFronts.check_size(real_drawn, bad_solid))
	brick_site.free()

	# 2. Planted CacheShell attached onto a front site run through the real has_legacy_cache() guard.
	var leaked_site := Node3D.new()
	root.add_child(leaked_site)
	SecretFronts.build(leaked_site, SecretFronts.from_spec({"front": "brick_infill"}), Callable(self, "_make_wall"))
	var leaked_shell := CrackedCache.model_part("CacheShell", leaked_site)
	_t.check("planted real CacheShell built on front site", leaked_shell != null)
	_t.check("planted CacheShell caught by has_legacy_cache", SecretFronts.has_legacy_cache(leaked_site))
	leaked_site.free()

	# 3. Planted unknown front routed through Secrets.find_sites -> SecretFronts.validate_spec().
	var bad_rows := {
		"planted_bad": {"world": 1, "map": "park_planted", "kind": "crack", "front": "bogus_front",
			"spots": [{"site": "test_site", "at": [10, 20], "face": [1, 0]}]},
	}
	var bad_entries := Secrets.find_sites("park_planted", 1, bad_rows)
	_t.eq("planted bad row returned by Secrets.find_sites", bad_entries.size(), 1)
	var errs := SecretFronts.validate_spec(bad_entries[0])
	_t.check("planted unknown front caught by validate_spec", not errs.is_empty(), str(errs))

	# 4. Planted blocker 10 m in front of a housing opening caught by opening_clear().
	var h_site := Node3D.new()
	root.add_child(h_site)
	var h_state := SecretFronts.build(h_site, SecretFronts.from_spec({"front": "brick_infill", "housing": "w1_fin_cave"}), Callable(self, "_make_wall"))
	var blocked_open := h_state.duplicate()
	var open_solids: Array[AABB] = (h_state["housing_solids"] as Array[AABB]).duplicate()
	open_solids.append(AABB(Vector3(-2.0, 0.5, 9.0), Vector3(4.0, 4.0, 2.0)))
	blocked_open["housing_solids"] = open_solids
	_t.check("planted opening blocker fails opening_clear", not SecretFronts.opening_clear(blocked_open, 25.0))

	# 5. Planted blocker inside room path caught by reward_passable().
	var blocked_rew := h_state.duplicate()
	var rew_solids: Array[AABB] = (h_state["housing_solids"] as Array[AABB]).duplicate()
	rew_solids.append(AABB(Vector3(-1.5, 0.0, -3.5), Vector3(3.0, 4.0, 2.0)))
	blocked_rew["housing_solids"] = rew_solids
	_t.check("planted reward path blocker fails reward_passable", not SecretFronts.reward_passable(blocked_rew, 2.2))

	# 6. Planted road line point inside housing solid caught by solid_clear_of_point().
	var sp_pos := Vector3(100.0, 0.0, 200.0)
	var sp_basis := Basis(Vector3.UP, atan2(1.0, 0.0))
	var inside_world := sp_pos + sp_basis * Vector3(0.0, 0.0, -5.0)
	_t.check("planted line point inside housing fails solid_clear_of_point",
		not SecretFronts.solid_clear_of_point(sp_pos, sp_basis, "w1_fin_cave", Vector2(inside_world.x, inside_world.z)))
	h_site.free()


func _check_housings() -> void:
	for h_id in SecretFronts.HOUSINGS:
		var h: Dictionary = SecretFronts.HOUSINGS[h_id]
		_t.eq("housing %s solid name" % h_id, String(h["solid"]), "%s_solid" % h_id)
		var rsz: Vector3 = h["room_size"]
		_t.check("housing %s room width 8..13.5m" % h_id, rsz.x >= 8.0 and rsz.x <= 13.5, str(rsz))
		_t.check("housing %s room depth 7..11m" % h_id, rsz.z >= 7.0 and rsz.z <= 11.0, str(rsz))
		var site := Node3D.new()
		root.add_child(site)
		var info := SecretFronts.from_spec({"front": "brick_infill", "housing": h_id})
		var state := SecretFronts.build(site, info, Callable(self, "_make_wall"))
		_t.check("housing %s builds root" % h_id, site.find_child("SecretHousing_" + h_id, true, false) != null)
		_t.check("housing %s loads real HousingModel" % h_id, site.find_child("HousingModel", true, false) != null)
		_t.check("housing %s loads real solid body %s" % [h_id, h["solid"]], site.find_child(String(h["solid"]), true, false) != null)
		_t.check("housing %s skips procedural FrontRecess" % h_id, site.find_child("FrontRecess", true, false) == null)
		_t.check("housing %s has no CacheShell" % h_id, not SecretFronts.has_legacy_cache(site))
		var prims := 0
		for n in site.find_children("*", "MeshInstance3D", true, false):
			if (n as MeshInstance3D).mesh is PrimitiveMesh:
				prims += 1
		_t.eq("housing %s zero PrimitiveMesh" % h_id, prims, 0)
		_t.check("housing %s opening clear 25m" % h_id, SecretFronts.opening_clear(state, 25.0))
		_t.check("housing %s reward passable" % h_id, SecretFronts.reward_passable(state, 2.2))
		site.free()


# The brick wall is larger than the pump hut's mouth: there it is shrunk to stand in it, drawn and solid
# alike, and everywhere else it keeps its size.
func _check_fitted_mouth() -> void:
	var whole: Vector3 = SecretFronts.FRONTS["brick_infill"]["size"]
	for h_id: String in ["w1_pump_hut", "w1_fin_cave"]:
		var mouth: Vector2 = SecretFronts.HOUSINGS[h_id]["opening"]
		var site := Node3D.new()
		root.add_child(site)
		var state := SecretFronts.build(site, SecretFronts.from_spec({"front": "brick_infill", "housing": h_id}),
			Callable(self, "_make_wall"))
		var solid := (((state["wall"] as Node).get_child(0) as CollisionShape3D).shape as BoxShape3D).size
		_t.check("brick wall stands inside the mouth of %s" % h_id, solid.x <= mouth.x and solid.y <= mouth.y,
			"%s in %s" % [str(solid), str(mouth)])
		var whole_node: Node3D = state["whole"]
		var drawn: AABB = whole_node.transform * SecretFronts.local_aabb(whole_node)
		_t.check("brick wall in %s is drawn where it is solid" % h_id, SecretFronts.check_size(drawn.size, solid),
			"drawn=%s solid=%s" % [str(drawn.size), str(solid)])
		if h_id == "w1_fin_cave":
			_t.eq("a mouth that is wide enough leaves the wall alone", solid, whole)
		site.free()


func _collect_housed_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var rooms := Secrets.all_rooms()
	for id in rooms:
		var r: Dictionary = rooms[id]
		if r.has("housing"):
			entries.append({"id": "room:" + id, "map": String(r["map"]), "housing": String(r["housing"]),
				"spots": [{"at": r["at"], "face": r.get("face", [0, 1])}]})
	var door_row: Dictionary = Secrets.DOOR
	if door_row.has("housing"):
		entries.append({"id": "door", "map": String(door_row["map"]), "housing": String(door_row["housing"]),
			"spots": [{"at": door_row["at"], "face": door_row.get("face", [0, 1])}]})
	var finds := Secrets.all_finds()
	for id in finds:
		var f: Dictionary = finds[id]
		if f.has("housing"):
			entries.append({"id": "find:" + id, "map": String(f["map"]), "housing": String(f["housing"]),
				"spots": f.get("spots", [])})
	for node_id in PilotStory.PATCH_TRAIL:
		var node: Dictionary = PilotStory.PATCH_TRAIL[node_id]
		var spots_by_map: Dictionary = node.get("spots", {})
		for map_id in spots_by_map:
			for sp in spots_by_map[map_id]:
				if (sp as Dictionary).has("housing"):
					entries.append({"id": "%s/%s" % [node_id, map_id], "map": String(map_id),
						"housing": String(sp["housing"]), "spots": [sp]})
	return entries


# Chosen, not missed: the Dam's two brick rooms stand in the pump hut that its radio room also uses.
func _chosen_repeat(entry: Dictionary, housing_id: String) -> bool:
	return housing_id == "w1_pump_hut" and entry["id"] == "patch.wire.w1/park_dam" \
		and String((entry["spots"] as Array)[0].get("site", "")) in ["powerhouse", "west_rim_bench"]


func _check_housing_assignments_and_lines() -> void:
	var entries := _collect_housed_entries()
	_t.check("at least one secret has a housing", entries.size() >= 10, str(entries.size()))
	var per_park := {}
	var per_game := {}
	var graphs := {}
	for e in entries:
		var h_id := String(e["housing"])
		var map_id := String(e["map"])
		var eid := String(e["id"])
		_t.check("%s housing %s known" % [eid, h_id], SecretFronts.known_housing(h_id), h_id)
		if not per_park.has(map_id):
			per_park[map_id] = {}
		# Deduplicate multiple spots of the same kettle room entry on one map.
		if not per_park[map_id].has(h_id):
			per_park[map_id][h_id] = eid
			per_game[h_id] = int(per_game.get(h_id, 0)) + 1
		elif String(per_park[map_id][h_id]) != eid and not _chosen_repeat(e, h_id):
			_t.check("%s duplicate housing %s in %s" % [eid, h_id, map_id], false, "already used by %s" % per_park[map_id][h_id])
		# Load baked graph for line-clearance check.
		if not graphs.has(map_id):
			var gp := "res://assets/park/%s/graph.bin" % map_id
			graphs[map_id] = ParkGraph.read(gp) if ResourceLoader.exists(gp) or FileAccess.file_exists(gp) else null
		var graph = graphs[map_id]
		if graph == null:
			continue
		var line_pts: Array[Vector2] = []
		for n in graph.node_count():
			if graph.flags(n) & ParkGraph.LINE != 0:
				var gp3: Vector3 = graph.position(n)
				line_pts.append(Vector2(gp3.x, gp3.z))
		for i in (e["spots"] as Array).size():
			var sp: Dictionary = e["spots"][i]
			var at_arr: Array = sp["at"]
			var face_arr: Array = sp.get("face", [0, 1])
			var pos := Vector3(float(at_arr[0]), 0.0, float(at_arr[1]))
			var basis := Basis(Vector3.UP, atan2(float(face_arr[0]), float(face_arr[1])))
			# Activities shifts non-own front sites forward along face by CACHE_LANE_OFFSET (6 m).
			var placed_pos := pos + basis.z * 6.0
			var hit := false
			var min_d := INF
			var sp_at := Vector2(placed_pos.x, placed_pos.z)
			for lp in line_pts:
				var d := sp_at.distance_to(lp)
				if d < min_d:
					min_d = d
				if not SecretFronts.solid_clear_of_point(placed_pos, basis, h_id, lp, 0.0):
					hit = true
					break
			_t.check("%s[%d] housing %s clear of ParkGraph.LINE (min %.1fm)" % [eid, i, h_id, min_d], not hit,
				"at=%s placed=%s face=%s" % [str(at_arr), str(sp_at), str(face_arr)])
	for h_id in per_game:
		var count := int(per_game[h_id])
		_t.check("housing %s used <= 3 times across game (got %d)" % [h_id, count], count <= 3, str(count))
