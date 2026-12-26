extends SceneTree
# smoke: timeout=360s

# Planted by hand: contraptions.gd names no tube -> [park_sinkhole: no piece lies in the rock under a water tube].
# The scrap trail on the real dam and flume, pit and sinkhole (ruling cd; the lay-out rules are scrap_trail_test's). The real Game on the
# park table, calm, no Warden; each of stages 1 and 2 entered and left to build its park rows, then read:
#   field     on entry the scrap field holds the pieces the lay-out rule gives and nothing else: no gears, no panels;
#   racks     a ball that comes by every rack spot of the park's file puts up one rack for each, on the shoulder beside it,
#             none missing and none besides;
#   count     80 to 130 pieces (96 on the dam and 106 on the flume when written: 1.38 km and 1.71 km of line);
#   seated    every piece floats 1.4 m over the surface a ray finds under it (the ground: a kicker ramp built over the
#             ground is a gap in the trail), and no collider but the ground's own lip reaches into it;
#   planted   one rack more, one less or one out of its place is found; on the flume, the same read on a trail with its gaps
#             taken out finds the pieces a plate kicker buries, so the gaps are what keeps them out (the dam's kickers are
#             stamped ground and its trail has no gaps).

const Game := preload("res://src/game.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const T := preload("res://tests/support/t.gd")

const OVER := ScrapField.TRAIL_OVER_GROUND
const SEAT_SLACK_M := 0.5
const PIECE_RADIUS_M := 0.6
const FEWEST := {"park_pit": 60}
const UNDER_TUBE_M := 4.0
const BUILD_TICKS := 900
# A rack stands on the first free shoulder: so far beside its row and so far along the road at most.
const RACK_OFF_M := 22.0
const COMES_M := 40.0
const RACK_TICKS := 90

var t := T.new("park_scrap_trail_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.flow.press_start()
	game.flow.choose_class(1)
	for stage in _stages():
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		var terrain = game.ctx.terrain
		var field = game.build.scrap
		var title: String = terrain.map_for(stage).title
		var trail: Dictionary = terrain.scrap_trail(stage)
		var ground := func(x: float, z: float) -> float: return terrain.height(x, z)
		# Read on entry, before a tick can take a piece: build.gd keeps spots within HookRacks.CLEAR_M of a rack clear.
		var laid: Array[Vector3] = field.trail_points()
		var spots := ScrapField.trail_spots(trail, ground)
		var racks_at: Array = game.build.racks.on_the_road()
		var tubes: PackedVector3Array = Contraptions.bare_places(terrain.map_for(stage))
		var kept: Array[Vector3] = []
		for spot in spots:
			if not racks_at.any(func(at: Vector2) -> bool: return Vector2(spot.x, spot.z).distance_to(at) < HookRacks.CLEAR_M) \
					and not Array(tubes).any(func(at: Vector3) -> bool: return Vector2(spot.x - at.x, spot.z - at.z).length() < at.y):
				kept.append(spot)
		var cleared := spots.size() - kept.size()
		var diffs := _trail_diffs(laid, kept)
		var order_diffs := _index_order_diffs(laid, kept)
		if not order_diffs.is_empty():
			print("INFO %s index-order diffs (%d): %s" % [title, order_diffs.size(), ", ".join(order_diffs.slice(0, 8))])
		t.check("%s: the build laid the trail's pieces, each 1.4 m over its spot" % title, diffs.is_empty() and not laid.is_empty(),
			"%d laid for %d kept (%d of %d cleared by racks)%s" % [laid.size(), kept.size(), cleared, spots.size(),
				"" if diffs.is_empty() else "; off: " + ", ".join(diffs.slice(0, 8))])
		t.check("%s: planted, one more piece missing is found" % title,
			not _trail_matches(laid.slice(0, maxi(0, laid.size() - 1)), kept),
			"%d laid vs %d kept" % [maxi(0, laid.size() - 1), kept.size()])
		t.check("%s: the field holds the trail and nothing else" % title,
			field.count() == laid.size() and field.cog_count() == 0 and field.panel_count() == 0,
			"%d pieces for %d laid, %d gears" % [field.count(), laid.size(), field.cog_count()])
		for i in BUILD_TICKS:
			await physics_frame
			if i > 30 and terrain.rows_ready(stage):
				break
		if not t.check("%s: the park rows are built" % title, terrain.rows_ready(stage)):
			continue
		await _racks(title, terrain, terrain.map_for(stage).path)
		# The Pit's way down is the shortest of the four.
		var fewest: int = FEWEST.get(title, 80)
		t.check("%s: %d to 130 pieces" % [title, fewest], spots.size() >= fewest and spots.size() <= 130, str(spots.size()))
		t.eq("%s: no piece lies in the rock under a water tube" % title, _under_tubes(laid, terrain.map_for(stage)), [])
		t.eq("%s: every piece is seated on open ground" % title, _unseated(laid), [])
		if (trail["gaps"] as Array).is_empty():
			continue
		var bare := trail.duplicate()
		bare["gaps"] = []
		var planted: Array[Vector3] = []
		for spot in ScrapField.trail_spots(bare, ground):
			planted.append(spot + Vector3.UP * OVER)
		var buried := _unseated(planted)
		t.check("%s: planted, a trail with no gaps buries pieces in a kicker" % title,
			buried.any(func(row: String) -> bool: return row.contains("kicker")), str(buried))
	quit(t.verdict())


# A tube's rock is built when the ball comes near, so the line down its middle is read here instead.
func _under_tubes(laid: Array[Vector3], map) -> Array:
	var out := []
	for row: Dictionary in map.park.contraption_rows.filter(func(r: Dictionary) -> bool: return r.kind == "water_tube"):
		var course := WaterTube.Course.new(row)
		for at in laid:
			for s in range(int(-course.mouth_m), int(course.total) + 1, 2):
				var over: Vector3 = course.frame(s).origin
				if Vector2(over.x - at.x, over.z - at.z).length() < UNDER_TUBE_M:
					out.append("(%.0f, %.0f) under %s" % [at.x, at.z, row.id])
					break
	return out


# `-- --stage=4` reads one park.
func _stages() -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			return [int(arg.trim_prefix("--stage="))]
	return [1, 2, 3, 4]


func _trail_matches(laid: Array, kept: Array[Vector3]) -> bool:
	return _trail_diffs(laid, kept).is_empty()


# Match each laid piece to its nearest unused kept spot (strict 1-to-1, exact is_equal_approx tolerance).
func _trail_diffs(laid: Array, kept: Array[Vector3]) -> Array[String]:
	if laid.size() != kept.size():
		return ["count %d laid vs %d kept" % [laid.size(), kept.size()]]
	var used: Array[bool] = []
	used.resize(kept.size())
	used.fill(false)
	var out: Array[String] = []
	for i in laid.size():
		var piece: Vector3 = laid[i]
		var best_j := -1
		var best_d := INF
		for j in kept.size():
			if used[j]:
				continue
			var d := piece.distance_to(kept[j] + Vector3.UP * OVER)
			if d < best_d:
				best_d = d
				best_j = j
		if best_j < 0:
			out.append("piece %d %s unmatched" % [i, piece])
			continue
		used[best_j] = true
		var want := kept[best_j] + Vector3.UP * OVER
		if not piece.is_equal_approx(want):
			out.append("piece %d %s vs nearest kept %d %s (%.3f m)" % [i, piece.snapped(Vector3(0.01, 0.01, 0.01)), best_j, want.snapped(Vector3(0.01, 0.01, 0.01)), best_d])
	return out


func _index_order_diffs(laid: Array, kept: Array[Vector3]) -> Array[String]:
	var out: Array[String] = []
	for i in mini(laid.size(), kept.size()):
		var want := kept[i] + Vector3.UP * OVER
		if not laid[i].is_equal_approx(want):
			out.append("idx %d off %.2f m (%s vs %s)" % [i, laid[i].distance_to(want), laid[i].snapped(Vector3(0.1, 0.1, 0.1)), want.snapped(Vector3(0.1, 0.1, 0.1))])
	return out


func _racks(title: String, terrain, park_file: String) -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(park_file))["ring_rows"]
	# The gift hangs only while there is one.
	if not game.run.start_pick_pending():
		rows = rows.filter(func(row: Dictionary) -> bool: return row["kind"] != HookRacks.GIFT)
	var from: Vector3 = game.player.ball_position()
	for row: Dictionary in rows:
		var beside: Vector3 = terrain.drop_point(float(row["at"][0]), float(row["at"][1]) - COMES_M, 1.5)
		game.player.reset_to(beside, Vector3.ZERO)
		for i in RACK_TICKS:
			await physics_frame
	game.player.reset_to(from, Vector3.ZERO)
	await physics_frame
	var stand := []
	for rack in game.build.racks.racks:
		stand.append({"spot": rack.spot, "at": rack.global_position})
	t.check("%s: the park's file has a place for a rack" % title, not rows.is_empty(), str(rows.size()))
	t.eq("%s: the racks that stand are those of the park's file" % title, _rack_faults(stand, rows), [])
	if stand.is_empty():
		return
	var besides := stand.duplicate(true)
	besides.append({"spot": "", "at": stand[0]["at"] + Vector3(5.0, 0.0, 0.0)})
	t.eq("%s: planted, a rack too many is found" % title, _rack_faults(besides, rows).size(), 1)
	t.eq("%s: planted, a missing rack is found" % title, _rack_faults(stand.slice(1), rows).size(), 1)
	var moved := stand.duplicate(true)
	moved[0]["at"] += Vector3(RACK_OFF_M * 2.0, 0.0, 0.0)
	t.eq("%s: planted, a rack out of its place is found, and its spot is empty" % title, _rack_faults(moved, rows).size(), 2)


# Rows of the park's file with no rack of their own beside them, and racks that no row asks for.
func _rack_faults(stand: Array, rows: Array) -> Array:
	var left := stand.duplicate()
	var out := []
	for row: Dictionary in rows:
		var at := Vector2(float(row["at"][0]), float(row["at"][1]))
		var here := left.filter(func(rack: Dictionary) -> bool: return rack["spot"] == row["id"] and Vector2(rack["at"].x, rack["at"].z).distance_to(at) <= RACK_OFF_M)
		if here.is_empty():
			out.append("%s has no rack at %s" % [row["id"], at])
		else:
			left.erase(here[0])
	for rack: Dictionary in left:
		out.append("no row asks for the rack '%s' at %s" % [rack["spot"], rack["at"].round()])
	return out


# The pieces (where each floats) that are not 1.4 m over the surface under them, or that a built collider reaches into:
# "(x, z) why".
func _unseated(pieces: Array[Vector3]) -> Array:
	var space := root.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = PIECE_RADIUS_M
	var out := []
	for at in pieces:
		var where := "(%.0f, %.0f)" % [at.x, at.z]
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * (OVER + 6.0)))
		if under.is_empty():
			out.append(where + " no surface under it")
		elif absf(at.y - under["position"].y - OVER) > SEAT_SLACK_M:
			out.append("%s %.1f m over %s" % [where, at.y - under["position"].y, under["collider"].get_parent().name])
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = ball
		query.transform = Transform3D(Basis(), at)
		for hit in space.intersect_shape(query, 4):
			out.append("%s inside %s" % [where, hit["collider"].get_parent().name])
	return out
