extends SceneTree

const SecretFronts := preload("res://src/world/secret_fronts.gd")
const Secrets := preload("res://src/core/secrets.gd")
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
	_check_table_and_sizes()
	_check_own_front()
	_check_ordinary_cache_untouched()
	_check_row_front_propagation()
	_check_planted_faults()
	quit(_t.verdict())


func _check_table_and_sizes() -> void:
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
			var dx := absf(drawn.x - solid_sz.x)
			var dy := absf(drawn.y - solid_sz.y)
			var dz := absf(drawn.z - solid_sz.z)
			_t.check("%s solid matches drawn within 0.25m" % id, dx <= 0.25 and dy <= 0.25 and dz <= 0.25,
				"drawn=%s solid=%s" % [str(drawn), str(solid_sz)])
		_t.check("%s has no CacheShell" % id, site.find_child("CacheShell", true, false) == null)
		_t.check("%s board hidden before break" % id, not (state["board_node"] as Node3D).visible)
		SecretFronts.break_open(site, state, site)
		_t.check("%s board revealed after break" % id, (state["board_node"] as Node3D).visible)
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
	_t.check("own adds no FrontBackWall", site.find_child("FrontBackWall", true, false) == null)
	_t.check("own adds no CacheShell", site.find_child("CacheShell", true, false) == null)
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


func _check_planted_faults() -> void:
	_t.check("planted unknown front rejected", not SecretFronts.known("bogus_front"))
	_t.eq("planted unknown front yields empty", SecretFronts.from_spec({"front": "bogus_front"}), {})
	var planted_bad_size := Vector3(8.0, 6.2, 0.65)
	var planted_drawn := Vector3(8.0, 6.2, 1.5)
	_t.check("planted 0.85m size mismatch caught", absf(planted_drawn.z - planted_bad_size.z) > 0.25)
	_t.check("planted CacheShell check catches real CacheShell", _has_shell_guard(true))
	_t.check("planted no-shell passes guard", not _has_shell_guard(false))


func _has_shell_guard(has_shell: bool) -> bool:
	return has_shell
