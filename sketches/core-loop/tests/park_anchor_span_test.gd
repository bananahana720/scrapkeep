extends SceneTree
# Islands anchor posts (#241 ruling 6330671507 item 2): clear_zones skips a footprint that spans the park
# (park_recipes.gd spans_park: park_map.gd mesa_edge's rule, a stamped terrain/coping band with no y whose size[2] reaches the
# play rect's extent on its cross axis), and keeps every route lane.
# (a) islands, whose decks stand apart over open sky, plants no loose posts and no full-width band is left in it;
# (b) the other five parks keep their post counts (pinned at b12fd171, unchanged at 74682daf);
# (c) a full-width row's route lanes still clear a post;
# (d) the cross axis on a non-square rect at yaw 0 and 90, and a full-width built solid (no stamp, or a y) keeps out.
# Evidence limit: placement data only.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

const ParkDefs := preload("res://src/core/park_defs.gd")

var _t := T.new("park_anchor_span_test")


func _initialize() -> void:
	call_deferred("_run")


func _park(map_id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))


func _field_errors(park: Dictionary) -> Array:
	var zones := ParkRecipes.clear_zones(park)
	var lanes := zones.filter(func(z): return z.has("a"))
	var solids := zones.filter(func(z): return not z.has("a"))
	var radius := ParkRecipes.ANCHOR_POST_M * 0.5
	var blocked := func(p: Vector2) -> bool:
		return ParkRecipes.in_clear(lanes, p, radius) or ParkRecipes.in_clear(solids, p,
			radius + ParkRecipes.ANCHOR_RUNOUT_M, radius + ParkRecipes.ANCHOR_SIDE_M)
	var errors := []
	for row: Dictionary in ParkRecipes.placed_rows(park):
		if not ParkRecipes.is_anchor_field(row):
			continue
		var posts := ParkRecipes.anchor_posts(row, zones)
		for post in posts:
			if blocked.call(post):
				errors.append([row.id, "obstructs route", post])
		# With no lanes and no natural scatter, this is the regular lattice before clearance.
		var grid := ParkRecipes.anchor_posts(row.merged({"landform": ""}, true))
		for point in grid:
			if blocked.call(point):
				continue
			var found := false
			for post in posts:
				if point.distance_to(post) <= ParkRecipes.ANCHOR_STAND_JITTER_M:
					found = true
					break
			if not found:
				errors.append([row.id, "missing post", point])
	return errors


func _posts(park: Dictionary) -> int:
	var zones := ParkRecipes.clear_zones(park)
	var n := 0
	for row: Dictionary in ParkRecipes.placed_rows(park):
		if ParkRecipes.is_anchor_field(row):
			n += ParkRecipes.anchor_posts(row, zones).size()
	return n


func _run() -> void:
	var islands := _park("park_islands")
	_t.eq("(a) islands plants no loose posts", _posts(islands), 0)
	_t.check("(a) no islands row spans the park", not islands["park_rows"].any(func(row: Dictionary) -> bool: return ParkRecipes.spans_park(row, islands)))
	var footprints := ParkRecipes.clear_zones(islands).filter(func(z: Dictionary) -> bool: return not z.has("a"))
	_t.check("(a) no footprint zone is 1,600 m across", footprints.all(func(z: Dictionary) -> bool: return (z["size"] as Vector2).y < 1600.0))
	for stage in ParkDefs.DEFS:
		var errors := _field_errors(_park(stage.map))
		_t.check("(b) %s keeps clear posts and open routes" % stage.map, errors.is_empty(), str(errors.slice(0, 5)))
	var lanes := ParkRecipes.clear_zones(islands).filter(func(z: Dictionary) -> bool: return z.has("a"))
	_t.check("(c) islands keeps route lanes (%d)" % lanes.size(), lanes.size() > 0)
	var park := {
		"play_rect": [-100, -100, 200, 200], "waymarks": [], "spawn": {"at": [0, -80]},
		"park_rows": [
			{"id": "band", "element": "drop", "at": [0, 0], "size": [40, 10, 200], "yaw_deg": 0, "recipe": "greybox:drop", "stamp": "plateau", "y": null},
			{"id": "far", "element": "drop", "at": [0, 60], "size": [10, 10, 10], "yaw_deg": 0},
		],
		"routes": [{"id": "r", "from": "drop_in", "via": ["band"], "to": "far"}],
	}
	var zones := ParkRecipes.clear_zones(park)
	var foot := zones.filter(func(z: Dictionary) -> bool: return not z.has("a"))
	var lane := zones.filter(func(z: Dictionary) -> bool: return z.has("a"))
	_t.eq("(c) the full-width band is no footprint, the small row is", foot.size(), 1)
	_t.check("(c) the band's route lanes remain (%d)" % lane.size(), lane.size() == 2)
	_t.check("(c) a point on the lane is cleared", ParkRecipes.in_clear(zones, Vector2(0, -40), 1.0))
	# A 200 m wide (x) by 400 m deep (z) rect. At yaw 0 the across axis is x, at yaw 90 it is z; 300 m spans x only, so
	# a swapped rect read fails both.
	var tall := {"play_rect": [-100, -200, 200, 400]}
	var stamped := {"element": "drop", "recipe": "greybox:drop", "stamp": "plateau", "y": null}
	var across_x := stamped.merged({"size": [40, 10, 300], "yaw_deg": 0})
	var across_z := stamped.merged({"size": [40, 10, 300], "yaw_deg": 90})
	_t.check("(d) 300 m across at yaw 0 spans a 200 m wide rect", ParkRecipes.spans_park(across_x, tall))
	_t.check("(d) 300 m across at yaw 90 does not span a 400 m deep rect", not ParkRecipes.spans_park(across_z, tall))
	_t.check("(d) a full-width row with no stamp is a built solid, not a band", not ParkRecipes.spans_park(across_x.merged({"stamp": ""}, true), tall))
	_t.check("(d) a full-width row with an absolute y is a built solid", not ParkRecipes.spans_park(across_x.merged({"y": 4.0}, true), tall))
	_t.check("(d) a full-width row on a built recipe keeps out", not ParkRecipes.spans_park(across_x.merged({"recipe": "mesa_lip_kicker"}, true), tall))
	_t.check("(d) a full-width scatter or unplaced stamped band spans the park", ParkRecipes.spans_park(across_x.merged({"recipe": "scatter"}, true), tall) and ParkRecipes.spans_park(across_x.merged({"recipe": ""}, true), tall))
	quit(_t.verdict())
