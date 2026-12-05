extends SceneTree
# smoke: timeout=360s

const Game := preload("res://src/game.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")

const OVER := ScrapField.TRAIL_OVER_GROUND
const SEAT_SLACK_M := 0.5
const PIECE_RADIUS_M := 0.6
const BUILD_TICKS := 900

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
		t.eq("%s: no fabricator hoop stands" % title, game.build.fabricators.records().size(), 0)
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
