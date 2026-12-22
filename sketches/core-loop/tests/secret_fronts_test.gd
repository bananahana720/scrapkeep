extends SceneTree

const SecretFronts := preload("res://src/world/secret_fronts.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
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
	_check_own_front()
	_check_ordinary_cache_untouched()
	_check_row_front_propagation()
	_check_planted_faults()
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
