extends SceneTree
# smoke: timeout=360s

# The scrap trail on the real dam and flume (ruling cd; the lay-out rules are scrap_trail_test's). The real Game on the
# park table, calm, no Warden; each of stages 1 and 2 entered and left to build its park rows, then read:
#   field     on entry the scrap field holds the pieces the lay-out rule gives and nothing else: no gears, no panels;
#   rings     the fabricator rings that stand are those the park's file places: each within 1 m of its row and of its
#             kind, none missing and none besides;
#   count     80 to 130 pieces (96 on the dam and 106 on the flume when written: 1.38 km and 1.71 km of line);
#   seated    every piece floats 1.4 m over the surface a ray finds under it (the ground: a kicker ramp built over the
#             ground is a gap in the trail), and no collider but the ground's own lip reaches into it;
#   planted   one ring more, one less or one out of its place is found; on the flume, the same read on a trail with its gaps taken out finds the pieces a plate kicker buries, so
#             the gaps are what keeps them out (the dam's kickers are stamped ground and its trail has no gaps).

const Game := preload("res://src/game.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")

const OVER := ScrapField.TRAIL_OVER_GROUND
const SEAT_SLACK_M := 0.5
const PIECE_RADIUS_M := 0.6
const BUILD_TICKS := 900
const RING_OFF_M := 1.0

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
	for stage in [1, 2]:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		var terrain = game.ctx.terrain
		var field = game.build.scrap
		var title: String = terrain.map_for(stage).title
		var trail: Dictionary = terrain.scrap_trail(stage)
		var ground := func(x: float, z: float) -> float: return terrain.height(x, z)
		# Read on entry, before a tick can take a piece: what the build laid, against the lay-out rule.
		var laid: Array[Vector3] = field.trail_points()
		var spots := ScrapField.trail_spots(trail, ground)
		var same := laid.size() == spots.size()
		for i in mini(laid.size(), spots.size()):
			same = same and laid[i].is_equal_approx(spots[i] + Vector3.UP * OVER)
		t.check("%s: the build laid the trail's pieces, each 1.4 m over its spot" % title, same and not laid.is_empty(),
			"%d laid for %d spots" % [laid.size(), spots.size()])
		t.check("%s: the field holds the trail and nothing else" % title,
			field.count() == laid.size() and field.cog_count() == 0 and field.panel_count() == 0,
			"%d pieces for %d laid, %d gears" % [field.count(), laid.size(), field.cog_count()])
		for i in BUILD_TICKS:
			await physics_frame
			if i > 30 and terrain.rows_ready(stage):
				break
		if not t.check("%s: the park rows are built" % title, terrain.rows_ready(stage)):
			continue
		_rings(title, terrain, terrain.map_for(stage).path)
		t.check("%s: 80 to 130 pieces" % title, spots.size() >= 80 and spots.size() <= 130, str(spots.size()))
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


func _rings(title: String, terrain, park_file: String) -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(park_file))["ring_rows"]
	var stand := []
	for ring in game.build.fabricators.records():
		stand.append({"kind": ring["kind"], "at": ring["node"].global_position})
	t.check("%s: the park's file places rings" % title, not rows.is_empty(), str(rows.size()))
	t.eq("%s: the rings that stand are those the park's file places" % title, _ring_faults(stand, rows, terrain), [])
	if stand.is_empty():
		return
	var besides := stand.duplicate(true)
	besides.append({"kind": stand[0]["kind"], "at": stand[0]["at"] + Vector3(30.0, 0.0, 0.0)})
	t.eq("%s: planted, a ring too many is found" % title, _ring_faults(besides, rows, terrain).size(), 1)
	t.eq("%s: planted, a missing ring is found" % title, _ring_faults(stand.slice(1), rows, terrain).size(), 1)
	var moved := stand.duplicate(true)
	moved[0]["at"] += Vector3(RING_OFF_M * 1.5, 0.0, 0.0)
	t.eq("%s: planted, a ring out of its place is found, and its row is empty" % title, _ring_faults(moved, rows, terrain).size(), 2)


# Rows of the park's file with no ring of their kind in their place, and rings that no row places.
func _ring_faults(stand: Array, rows: Array, terrain) -> Array:
	var left := stand.duplicate()
	var out := []
	for row: Dictionary in rows:
		var x := float(row["at"][0])
		var z := float(row["at"][1])
		var at := Vector3(x, float(row.get("y", terrain.height(x, z))), z)
		var here := left.filter(func(ring: Dictionary) -> bool: return ring["kind"] == row["kind"] and ring["at"].distance_to(at) <= RING_OFF_M)
		if here.is_empty():
			out.append("%s is not at %s" % [row["id"], at.round()])
		else:
			left.erase(here[0])
	for ring: Dictionary in left:
		out.append("no row places the %s ring at %s" % [ring["kind"], ring["at"].round()])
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
