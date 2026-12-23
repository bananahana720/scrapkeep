extends SceneTree
# Islands anchor posts (#241 ruling 6330671507 item 2): clear_zones skips a footprint that spans the park
# (park_recipes.gd spans_park: park_map.gd mesa_edge's rule, a stamped terrain/coping band with no y whose size[2] reaches the
# play rect's extent on its cross axis), and keeps every route lane.
# (a) islands, whose decks stand apart over open sky, plants no loose posts: every post is the one post of a row that
#     names it, it stands whole on a deck, and no such row is silently cleared away by a route or a footprint (three
#     planted faults: a row over the open sky, a row grown into a field, a row on a route). No full-width band is left;
# (b) in every park no post obstructs a route, none is missing where the ground is clear, and every row of a single post
#     plants it: a named post that never stands is a mistake in the layout;
# (c) a full-width row's route lanes still clear a post;
# (d) the cross axis on a non-square rect at yaw 0 and 90, and a full-width built solid (no stamp, or a y) keeps out.
# Evidence limit: placement data only.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

const ParkDefs := preload("res://src/core/park_defs.gd")

const DECK_RISE_M := 40.0
const OPEN_SKY := [160, 220]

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


# A deck is a raised block of ground, not a pad or a bank laid on one.
func _decks(park: Dictionary) -> Array:
	var out := []
	for row: Dictionary in park["park_rows"]:
		if row["element"] in ["ground", "sky_island"] and String(row.get("stamp", "")) in ["plateau", "butte"] and float(row["size"][1]) >= DECK_RISE_M:
			out.append({"at": Vector2(row["at"][0], row["at"][1]), "size": Vector2(row["size"][0], row["size"][2]), "yaw": deg_to_rad(float(row["yaw_deg"]))})
	return out


func _loose_posts(park: Dictionary) -> Array:
	var zones := ParkRecipes.clear_zones(park)
	var decks := _decks(park)
	var errors := []
	for row: Dictionary in ParkRecipes.placed_rows(park):
		if not ParkRecipes.is_anchor_field(row):
			continue
		var posts := ParkRecipes.anchor_posts(row, zones)
		if posts.size() != 1:
			errors.append([row["id"], "names one post, plants %d" % posts.size()])
		for post in posts:
			if not ParkRecipes.in_clear(decks, post, -ParkRecipes.ANCHOR_POST_M * 0.5):
				errors.append([row["id"], "stands on no deck", post])
	return errors


func _missing_posts(park: Dictionary) -> Array:
	var zones := ParkRecipes.clear_zones(park)
	return ParkRecipes.placed_rows(park).filter(func(row: Dictionary) -> bool:
		return ParkRecipes.is_anchor_field(row) and maxf(row["size"][0], row["size"][2]) < ParkRecipes.ANCHOR_PITCH_M \
			and ParkRecipes.anchor_posts(row, zones).is_empty()).map(func(row: Dictionary) -> String: return row["id"])


# The park with its first standing post's row changed: one more error than before proves the check sees it.
func _loose_after(park: Dictionary, change: Dictionary) -> int:
	var planted: Dictionary = park.duplicate(true)
	var zones := ParkRecipes.clear_zones(park)
	for row: Dictionary in planted["park_rows"]:
		if ParkRecipes.is_anchor_field(row) and ParkRecipes.anchor_posts(row, zones).size() == 1:
			row.merge(change, true)
			break
	return _loose_posts(planted).size()


func _run() -> void:
	var islands := _park("park_islands")
	var loose := _loose_posts(islands)
	_t.check("(a) islands: each post stands on a deck and is the one post its row names", loose.is_empty(), str(loose))
	_t.check("(a) islands has posts to look at (%d)" % _posts(islands), _posts(islands) > 0)
	_t.eq("(a) planted: a post over the open sky is found", _loose_after(islands, {"at": OPEN_SKY}), loose.size() + 1)
	_t.check("(a) planted: a row grown into a field is found", _loose_after(islands, {"size": [120, 16, 120]}) > loose.size())
	var hidden: Dictionary = islands.duplicate(true)
	hidden["park_rows"].append({"id": "planted_hidden", "element": "anchor_field", "landform": "sky_island", "at": islands["spawn"]["at"], "y": null, "size": [8, 16, 8], "yaw_deg": 0, "recipe": "anchor_cairn"})
	_t.check("(b) planted: a single post on a route is named as missing", _missing_posts(hidden).has("planted_hidden"))
	_t.eq("(a) planted: a post on a route, which is never planted, is found", _loose_after(islands, {"at": islands["spawn"]["at"]}), loose.size() + 1)
	_t.check("(a) no islands row spans the park", not islands["park_rows"].any(func(row: Dictionary) -> bool: return ParkRecipes.spans_park(row, islands)))
	var footprints := ParkRecipes.clear_zones(islands).filter(func(z: Dictionary) -> bool: return not z.has("a"))
	_t.check("(a) no footprint zone is 1,600 m across", footprints.all(func(z: Dictionary) -> bool: return (z["size"] as Vector2).y < 1600.0))
	for stage in ParkDefs.DEFS:
		var missing := _missing_posts(_park(stage.map))
		_t.check("(b) %s: every row of a single post plants it" % stage.map, missing.is_empty(), str(missing))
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
