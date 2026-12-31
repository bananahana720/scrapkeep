# smoke: fixed-fps=60
extends "res://tests/support/stay_rig.gd"
# guards: src/world/activities.gd _pickup_lift _watch_pickup _finish

# The prize of a broken camp hangs over its wreck. However tall the wreck is, a ball that rolls through on the ground
# takes the prize, and one that passes high over it does not.

const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const PlayerTuning := preload("res://src/movement/tuning.gd")

const CROWN := 6
const RUN_UP_M := 5.0
const ROLL_MPS := 14.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("camp_prize_reach_test")
	g.run.set_max_hp(99999.0)
	var tried := 0
	await _enter(CROWN, false)
	var rows: Array = g.world.activities.sites.filter(func(s) -> bool: return s.id == "enemy_camp" and s.camp_piece_id.begins_with("camp_")).map(func(s) -> String: return s.row_id)
	t.check("the Crown pays for its camps", rows.size() >= 3, str(rows))
	for row: String in rows:
		await _enter(CROWN, false)
		await _roll_through(row)
		tried += 1
	t.eq("every camp was tried", tried, rows.size())
	quit(t.verdict())


func _site(row: String):
	for s in g.world.activities.sites:
		if s.row_id == row:
			return s
	return null


func _roll_through(row: String) -> void:
	var site = _site(row)
	var kind: String = site.camp_enemy_kind
	var away: Vector3 = _on_ground([site.global_position.x + 40.0, site.global_position.z]) + Vector3.UP * 50.0
	g.player.reset_to(away, Vector3.ZERO)
	g.ctx.destructibles.settle_broken(site.camp_piece_id)
	await physics_frame
	await physics_frame
	if not t.check("%s: a broken camp lays its prize" % row, site.pickup != null, kind):
		return
	var at: Vector3 = site.pickup.global_position
	var floor_y: float = g.ctx.terrain.height(at.x, at.z)
	# Far over the wreck: nothing is taken.
	g.player.reset_to(Vector3(at.x, at.y + 8.0, at.z), Vector3.ZERO)
	await physics_frame
	t.check("%s: a ball high over it leaves it there" % row, not site.pickup_taken, "")
	# The straight way through the wreck, from a side where the ground is level.
	var way := _level_way(Vector3(at.x, floor_y, at.z))
	if not t.check("%s: there is a level way to it" % row, way != Vector3.ZERO, ""):
		return
	var from := _on_ground([at.x - way.x * RUN_UP_M, at.z - way.z * RUN_UP_M]) + Vector3.UP * PlayerTuning.RADIUS
	g.player.reset_to(from, way * ROLL_MPS)
	var nearest := INF
	var highest := -INF
	for i in 120:
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		var off := Vector2(ball.x - at.x, ball.z - at.z).length()
		nearest = minf(nearest, off)
		if off < 2.0:
			highest = maxf(highest, ball.y - floor_y)
		if site.pickup_taken:
			break
	t.check("%s: a ball that rolls through the wreck takes the prize" % row, site.pickup_taken,
		"%s: prize %.2f m over the floor, ball %.2f m from it and %.2f m up" % [kind, at.y - floor_y, nearest, highest])


func _level_way(at: Vector3) -> Vector3:
	for k in 16:
		var way := Vector3(cos(TAU * k / 16.0), 0.0, sin(TAU * k / 16.0))
		var level := true
		for d in range(-ceili(RUN_UP_M) - 1, 3):
			var spot := at + way * d
			level = level and absf(g.ctx.terrain.height(spot.x, spot.z) - at.y) < 0.5
		if level:
			return way
	return Vector3.ZERO
