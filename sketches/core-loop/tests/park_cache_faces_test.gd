extends SceneTree

# Every park cracked_cache opens onto ground a ball can reach, and no cliff can drop a ball into it:
#   face  the ground out from its open face rises no more than RISE_M within NEAR_M, so a cliff never
#         stands across its mouth (a long slope up the run-up is fine).
#   back  the ground behind its back wall rises no more than RISE_M within BACK_M, so a ball rolling
#         off a ledge above never lands inside the open-topped room, where its walls box it in.
# The flume's bend_cache failed both (24 Oct): it took the rule's north face into a 15 m cliff 4 m
# away, and then, faced south, still stood at that cliff's foot, so explorer bots that rolled off
# the top landed in the room at y 30. Its row now faces south (activity_rows "face", park_map.gd)
# and stands at [42, -96], beyond the reach of a ball launched off the cliff top at speed.
#
# Secret spots (secrets.gd all_finds(), DOOR and ROOMS, pilot_story.gd PATCH_TRAIL) are checked spot by spot from
# the tables, not only the ones this run drew, and on top of the two checks above:
#   mouth the ground out to RUN_M in front of the face never lies more than CLIMB_M below the room's
#         floor, so a ball rolled at the face neither falls into a slot on the way nor climbs to it.
#         Two dam spots failed it (26 Oct): the radio's service_ledge face looked across a 24 m slot,
#         so a roll at it fell in 0 of 6 times and only a jump broke it; the turbine seep's powerhouse
#         face stood atop an 18 degree ramp, 5.3 m over 16 m, and a boosted roll up it reached the face
#         under cruise and broke it 0 of 18 times. The seep now stands mid-deck (120, 530) facing north.
#   back  as above, but also behind both side walls (the first-win rooms keep the centreline). A find in a housing
#         with a solid roof is built into the rock on purpose and nothing falls into it, so it skips this one.
#
# road  In the Sinkhole, the one park with a list of roads, no room stands in one (ROAD_M): a cache moved out from under a cliff once
#       narrowed the Sinkhole's road out, and a ball in its lane fell from 20 to 3 m/s on the side wall.
#
# Planted: two faces on the edge of a drop fail the mouth check; the radio's first slot_fin_far draft, square
# north beside the fin, fails the side-wall back check; a hidden room on the Dam's west rim that faced
# the canyon, its back to the rim wall, fails the back check; so does a face under one of the Flume's cliffs, and one
# turned to a cliff fails the face check.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Secrets := preload("res://src/core/secrets.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")

const NEAR_M := 8.0
const RISE_M := 4.0
const BACK_M := 20.0
const RUN_M := 16.0
const CLIMB_M := 2.0
# How far a room's corner may reach over the edge of a road, where the floor already curves up to the wall.
const ROAD_M := 1.0
# A road opens into a hall at its ends, and a room may stand there: nobody rolls on past it.
const ROAD_END_M := 12.0
# A cache as it once stood in a bend of the Sinkhole's road out.
const OLD_BALCONY := Vector2(71.0, 222.0)
const OLD_ROAD := {"points": [[73.1, 191.6], [78.4, 231.9], [56.2, 264.9]], "half_m": 14}
# Faces that must fail, in the ground as it is: two on the edge of a drop, one under a cliff, one before a cliff.
const EDGES: Array[Vector2] = [Vector2(-260.0, -500.0), Vector2(-240.0, 80.0)]
const UNDER_CLIFF := Vector2(-300.0, -180.0)
const AT_CLIFF := Vector2(-280.0, -120.0)
# The radio's first slot_fin_far draft, its east wall under the fin's crest.
const FIN_DRAFT := {"at": [44, -243], "face": [0, -1]}
# The west rim's room across the shelf, 18 m from the canyon's edge.
const OLD_RIM := {"at": [-224, 304], "face": [1, 0]}

var _roofs := {}
var _t := T.new("park_cache_faces_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	var caches := 0
	var spots := 0
	for i in game.ctx.terrain.maps.size():
		var m = game.ctx.terrain.maps[i]
		if not "park" in m:
			continue
		var map_id := String(m.park.get("map", ""))
		game.flow.enter_stage(i + 1, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		for s: Activities.Site in game.world.activities.sites:
			# A field find stands at one of its spots, another in every run. All of them are judged below, so here it
			# only has to stand at one. Other caches draw their spots per run.
			if not is_instance_valid(s) or s.id != "cracked_cache":
				continue
			if s.has_meta("find"):
				caches += 1
				_t.check("%s %s stands at one of its spots" % [map_id, s.get_meta("find")], _at_a_spot(s), "%s" % s.global_position)
				continue
			var row := _authored(m, s)
			if row.is_empty():
				continue
			caches += 1
			var face: Vector2 = s.rule["face"]
			var at := Vector2(s.global_position.x, s.global_position.z)
			var rise := _rise(game, at, face)
			_t.check("%s %s opens onto reachable ground" % [map_id, row["row"]], rise <= RISE_M,
				"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
			_clear_of_roads(m.park, "%s %s" % [map_id, row["row"]], at, face)
			var back := _back_rise(game, at, face)
			_t.check("%s %s stands clear of a ledge above" % [map_id, row["row"]], back <= RISE_M,
				"ground rises %.1f m within %.0f m behind its back wall" % [back, BACK_M])
		spots += _secret_spots(game, map_id, m.park)
		if map_id == "park_dam":
			for edge in EDGES:
				var drop := _drop(game, edge, Vector2(0.0, 1.0))
				_t.check("planted: a face on the edge of a drop at %s fails the mouth check" % edge, drop > CLIMB_M, "%.1f m" % drop)
			var fin := _back_rise(game, _front(FIN_DRAFT), _face(FIN_DRAFT), true)
			_t.check("planted: the radio's slot_fin_far draft fails the side-wall back check", fin > RISE_M, "%.1f m" % fin)
			var rim := _back_rise(game, _front(OLD_RIM), _face(OLD_RIM), true)
			_t.check("planted: the west rim's room facing the canyon fails the back check", rim > RISE_M, "%.1f m" % rim)
		if map_id == "park_flume":
			var north := _rise(game, AT_CLIFF, Vector2(0.0, -1.0))
			_t.check("planted: a face turned to a cliff fails", north > RISE_M, "%.1f m" % north)
			var under := _back_rise(game, UNDER_CLIFF, Vector2(0.0, 1.0))
			_t.check("planted: a face under a cliff fails", under > RISE_M, "%.1f m" % under)
	_t.check("park caches found", caches >= 8, "%d" % caches)
	var want := Secrets.ROOMS.size() + 1
	for find: Dictionary in Secrets.all_finds().values():
		want += (find["spots"] as Array).size()
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for map_id in node.get("spots", {}):
			want += (node["spots"][map_id] as Array).size()
	_t.eq("every secret spot checked", spots, want)
	var over := _over_road(OLD_ROAD, OLD_BALCONY, Vector2(1.0, -1.0).normalized())
	var _red := _t.check("planted: a cache in the bend of a road fails the road check", over > ROAD_M, "%.1f m" % over)
	var _closed := _t.check("every housing has a roof", not _roofs.values().has(false) and _roofs.size() >= 4, "%s" % [_roofs])
	quit(_t.verdict())


func _rise(game, at: Vector2, face: Vector2) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var top := -INF
	for d in [2.0, 4.0, 6.0, NEAR_M]:
		var p: Vector2 = at + face * d
		top = maxf(top, game.ctx.terrain.height(p.x, p.y) - y0)
	return top


# The rise behind the back wall, from the room's floor at its face: on the centreline, and with
# `sides` behind both side walls too (a ridge running past one side drops a ball onto that wall as
# surely as one behind; the radio's first slot_fin_far draft stood 6 m off the fin's 20 m crest).
func _back_rise(game, at: Vector2, face: Vector2, sides := false) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var wall := at - face * (Activities.WALL_DEPTH + 0.5)
	var side := Vector2(-face.y, face.x)
	var top := -INF
	for lane in ([-Activities.WALL_HALF_W, 0.0, Activities.WALL_HALF_W] if sides else [0.0]):
		for d in [0.0, 4.0, 8.0, 12.0, 16.0, BACK_M]:
			var p: Vector2 = wall - face * d + side * lane
			top = maxf(top, game.ctx.terrain.height(p.x, p.y) - y0)
	return top


# Every secret spot on this park from the tables: each find's spots, the timed door and the first-win
# rooms (a room has no face of its own, so it takes the cache rule's).
func _secret_spots(game, map_id: String, park: Dictionary) -> int:
	var rows := []
	var finds := Secrets.all_finds()
	for id: String in finds:
		var f: Dictionary = finds[id]
		if f["map"] == map_id:
			for spot: Dictionary in f["spots"]:
				rows.append({"name": "%s at %s" % [id, spot["site"]], "at": spot["at"], "face": spot["face"],
					"own": f.get("front", "") == "own", "housing": spot.get("housing", f.get("housing", ""))})
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for spot: Dictionary in node.get("spots", {}).get(map_id, []):
			rows.append({"name": "%s at %s" % [node["id"], spot["site"]], "at": spot["at"], "face": spot["face"],
				"housing": spot.get("housing", node.get("housing", ""))})
	if Secrets.DOOR["map"] == map_id:
		rows.append({"name": "timed door", "at": Secrets.DOOR["at"], "face": Secrets.DOOR["face"]})
	var rule_face: Vector2 = Activities.RULES["cracked_cache"]["face"]
	# The first-win rooms keep the centreline back check: the islands' highdraft_lookout has 5-9 m rock
	# teeth beside its west wall (7.4 m on that lane, 26 Oct), a world 3 look owed after world 1.
	for id in Secrets.ROOMS:
		if Secrets.ROOMS[id]["map"] == map_id:
			rows.append({"name": id, "at": Secrets.ROOMS[id]["at"], "face": [rule_face.x, rule_face.y], "room": true})
	for row: Dictionary in rows:
		var at := _front(row)
		var face := _face(row)
		var rise := _rise(game, at, face)
		_t.check("%s %s opens onto reachable ground" % [map_id, row["name"]], rise <= RISE_M,
			"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
		var drop := _drop(game, at, face)
		_t.check("%s %s has a level run-up" % [map_id, row["name"]], drop <= CLIMB_M,
			"ground lies %.1f m below its floor within %.0f m of its face %s" % [drop, RUN_M, face])
		var housing: String = row.get("housing", "")
		_clear_of_roads(park, "%s %s" % [map_id, row["name"]], at, face, housing)
		if _roofed(housing):
			continue
		var back := _back_rise(game, at, face, not row.get("room", false))
		_t.check("%s %s stands clear of a ledge above" % [map_id, row["name"]], back <= RISE_M,
			"ground rises %.1f m within %.0f m behind its back wall" % [back, BACK_M])
	return rows.size()


func _clear_of_roads(park: Dictionary, what: String, at: Vector2, face: Vector2, housing := "") -> void:
	var over := _over_road(park, at, face, housing)
	if over > -INF:
		var _beside := _t.check("%s stands beside the roads" % what, over <= ROAD_M, "%.1f m over the edge" % over)


# How far the room with its face at `at` reaches over the edge of the nearest road; -INF where the park lists none.
# A housing is measured at its own size, which is up to twice that of a walled room.
func _over_road(park: Dictionary, at: Vector2, face: Vector2, housing := "") -> float:
	var half := Activities.WALL_HALF_W
	var behind := Activities.WALL_DEPTH
	var before := 0.0
	if housing != "":
		var built: Dictionary = SecretFronts.HOUSINGS[housing]
		var low: Vector3 = built["solid_min"]
		var high: Vector3 = built["solid_max"]
		half = high.x
		behind = -low.z
		before = high.z
	var side := Vector2(-face.y, face.x)
	var over := -INF
	for road: Dictionary in _roads(park):
		var points: Array = road["points"]
		var start := Vector2(points[0][0], points[0][1])
		var end := Vector2(points[-1][0], points[-1][1])
		for i in points.size() - 1:
			var from := Vector2(points[i][0], points[i][1])
			var to := Vector2(points[i + 1][0], points[i + 1][1])
			for deep: float in [-before, behind * 0.5, behind]:
				for lane: float in [-half, 0.0, half]:
					var p := at - face * deep + side * lane
					if minf(p.distance_to(start), p.distance_to(end)) < ROAD_END_M:
						continue
					over = maxf(over, float(road["half_m"]) - p.distance_to(Geometry2D.get_closest_point_to_segment(p, from, to)))
	return over


# Whether the solid of a housing closes over the middle of its room, so that nothing can fall in from above.
func _roofed(housing: String) -> bool:
	if housing == "":
		return false
	if _roofs.has(housing):
		return _roofs[housing]
	var built: Dictionary = SecretFronts.HOUSINGS[housing]
	var inside: Vector3 = built["reward_at"]
	var turned := Basis(Vector3.UP, deg_to_rad(float(built["yaw_deg"])))
	var packed := load(String(built["solid_path"])) as PackedScene
	var model := packed.instantiate() as Node3D
	root.add_child(model)
	var closed := false
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var corners := view.mesh.get_faces()
		for i in range(0, corners.size(), 3):
			var a := turned * (view.global_transform * corners[i])
			var b := turned * (view.global_transform * corners[i + 1])
			var c := turned * (view.global_transform * corners[i + 2])
			closed = closed or Geometry3D.ray_intersects_triangle(inside + Vector3.UP, Vector3.UP, a, b, c) != null
	model.queue_free()
	_roofs[housing] = closed
	return closed


func _roads(node: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if node is Dictionary:
		var row: Dictionary = node
		if row.has("half_m") and row.has("points"):
			out.append(row)
		for key: Variant in row:
			out.append_array(_roads(row[key]))
	elif node is Array:
		var items: Array = node
		for item: Variant in items:
			out.append_array(_roads(item))
	return out


# Where the room's face stands: the spot moved CACHE_LANE_OFFSET out along its face (activities.gd).
# A find that brings its own front stands on the spot itself.
func _front(row: Dictionary) -> Vector2:
	var at := Vector2(float(row["at"][0]), float(row["at"][1]))
	return at if row.get("own", false) else at + _face(row) * Activities.CACHE_LANE_OFFSET


func _face(row: Dictionary) -> Vector2:
	return Vector2(float(row["face"][0]), float(row["face"][1])).normalized()


# How far the run-up lies below the room's floor at its lowest, on three lanes across the face.
func _drop(game, at: Vector2, face: Vector2) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var side := Vector2(-face.y, face.x)
	var deepest := -INF
	for lane in [-Activities.WALL_HALF_W * 0.5, 0.0, Activities.WALL_HALF_W * 0.5]:
		for d in range(2, int(RUN_M) + 1, 2):
			var p: Vector2 = at + face * float(d) + side * lane
			deepest = maxf(deepest, y0 - game.ctx.terrain.height(p.x, p.y))
	return deepest


# The park's own row for this cache, empty when it has none.
func _authored(m, s) -> Dictionary:
	var at := Vector2(s.global_position.x, s.global_position.z)
	for row: Dictionary in m.activity_sites:
		if String(row["id"]) == "cracked_cache" and Vector2(row["at"]).distance_to(at) < 10.0:
			return row
	return {}


func _at_a_spot(s: Node3D) -> bool:
	var at := Vector2(s.global_position.x, s.global_position.z)
	var find := Secrets.find_entry(s.get_meta("find"))
	var own: bool = find.get("front", "") == "own"
	var spots: Array = find["spots"]
	return spots.any(func(spot: Dictionary) -> bool:
		return _front({"at": spot["at"], "face": spot["face"], "own": own}).distance_to(at) < 0.5)
