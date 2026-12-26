extends SceneTree
# After a crash he stands in the wall long enough to be read, then he is gone from it. He backs out the
# way he came and the whole hull is on the flat floor 3 s after the crash. A ball that lies behind him
# holds him up, but not for good: 5 s after the crash he is off the wall by another way. He never
# touches the ball on the way, not even one that keeps rolling into it: that one he goes over.
# He never rolls through a mast or into a ramp, and the pause is as long
# as it was.
# PLANT --plant-stays -> [60 Hz with the way free he is off the wall 3 s after the crash]
# PLANT --plant-restless -> [60 Hz he stands in the wall long enough to be read]
# PLANT --plant-waits -> [60 Hz a ball lying behind him holds him no longer than 5 s]
# PLANT --plant-dogged -> [60 Hz a ball that keeps rolling behind him holds him no longer than 5 s]
# PLANT --plant-pushes -> [60 Hz he never touches a ball behind him]
# PLANT --plant-crawl -> [60 Hz rammed with the ball behind him he stands on the floor again within 4 s]
# PLANT --plant-long-pause -> [60 Hz the pause is as long as it was]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Backout := preload("res://src/boss/brindle_backout.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const HALF := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
const BEARINGS := 36
# Where the ball lies: metres behind his stern and across it. INF: far away. Right behind him, at both rear
# corners, further down his way, and against the wall beside him, on either side.
const FREE := Vector2(INF, 0.0)
const LYING := [Vector2(1.3, 0.0), Vector2(0.4, 4.5), Vector2(0.4, -4.5), Vector2(9.0, 0.0), Vector2(4.0, -3.0), Vector2(-9.0, 6.4), Vector2(-9.0, -6.4)]

var _t := T.new("brindle_backout_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await physics_frame
	for hz in [60, 90, 120]:
		_rate(hz)
		_rammed(hz)
	_game.free()
	quit(_t.verdict())


# A run into the wall at this bearing, as the fight itself makes it. False when none ends there.
func _crash(bearing: float, hz: int) -> bool:
	_boss.jump_to_phase(3)
	_boss.works.hits = 0
	var spot: Vector3 = _boss.arena.point_at(bearing, 53.0, 1.05)
	_game.player.intent.move = Vector2.ZERO
	for i in 14 * hz:
		Harness.put_ball(_game, spot)
		_game.run.heal(1000.0)
		_boss.advance(1.0 / hz)
		if _boss.stunned():
			return true
		if _boss.charging():
			# He has left. The player gets the ball out of his way, so that the run ends in the wall.
			_game.player.intent.move = Vector2.UP
			spot = _boss.arena.global_position + Vector3.UP * 40.0
	return false


func _rate(hz: int) -> void:
	var early := 0
	var free_worst := 0.0
	var held_worst := 0.0
	var nearest := INF
	var blocked := []
	var pauses := []
	var free := 0
	var held := 0
	var dogged := 0
	var dogged_worst := 0.0
	var landed := 0.0
	for k in BEARINGS:
		var where: Vector2 = FREE if k % 3 == 0 else LYING[k % LYING.size()]
		if not _crash(TAU * k / BEARINGS + 0.05, hz):
			continue
		var from: Vector3 = _boss.ship.global_position
		var heading: Vector3 = _boss.ship.heading
		var side := heading.cross(Vector3.UP).normalized()
		var ball: Vector3 = _boss.arena.global_position + Vector3.UP * 40.0
		if where != FREE:
			ball = from - heading * (HALF.y + Tuning.RADIUS + where.x) + side * where.y
			ball.y = _boss.arena.ground(ball) + Tuning.RADIUS
		# Every other lying ball does not lie: it stays right behind his stern wherever he goes.
		var dogs: bool = where != FREE and k % 6 == 1
		var t := 0.0
		var off := INF
		var pause := 0.0
		for i in 8 * hz:
			if dogs:
				var stern: Vector3 = _boss.ship.global_position - heading * (HALF.y + Tuning.RADIUS + 1.3)
				ball = stern + side * where.y * 0.5
				ball.y = _boss.arena.ground(ball) + Tuning.RADIUS
			var put := ball
			if T.plant_active("--plant-pushes") and hz == 60:
				put = _boss.arena.global_position + Vector3.UP * 40.0
			Harness.put_ball(_game, put)
			_game.run.heal(1000.0)
			_boss.advance(1.0 / hz)
			t += 1.0 / hz
			var at: Vector3 = _boss.ship.global_position
			if T.plant_active("--plant-stays") and hz == 60 and where == FREE or T.plant_active("--plant-waits") and hz == 60 and where != FREE and not dogs \
					or T.plant_active("--plant-dogged") and hz == 60 and dogs:
				at = from
			if T.plant_active("--plant-restless") and hz == 60:
				at -= heading * 0.2
			if t < Backout.HOLD_S - 1.5 / hz and at.slide(Vector3.UP).distance_to(from.slide(Vector3.UP)) > 0.02:
				early += 1
			if where != FREE:
				nearest = minf(nearest, _gap(at, heading, ball))
			landed = at.y - _boss.arena.ground(at)
			if off == INF and Backout.off_wall(_boss.arena, at, heading, HALF):
				off = t
			if _boss.stunned():
				pause = t
			elif off < INF and landed < 0.01:
				break
		if where == FREE:
			free += 1
			free_worst = maxf(free_worst, off)
			pauses.append(pause + (0.5 if T.plant_active("--plant-long-pause") and hz == 60 else 0.0))
		elif dogs:
			dogged += 1
			dogged_worst = maxf(dogged_worst, off)
		else:
			held += 1
			held_worst = maxf(held_worst, off)
		if landed > 0.01 or not _boss.arena.stands_clear(_boss.ship.global_position, heading, HALF):
			blocked.append(k)
	_t.check("%d Hz he stands in the wall long enough to be read" % hz, free + held + dogged >= BEARINGS * 0.6 and early == 0, "%d crashes, %d early steps" % [free + held + dogged, early])
	_t.check("%d Hz with the way free he is off the wall 3 s after the crash" % hz, free >= 4 and free_worst <= 3.0, "%d crashes, slowest %.2f s" % [free, free_worst])
	_t.check("%d Hz a ball lying behind him holds him no longer than 5 s" % hz, held >= 8 and held_worst <= 5.0, "%d crashes, slowest %.2f s" % [held, held_worst])
	_t.check("%d Hz a ball that keeps rolling behind him holds him no longer than 5 s" % hz, dogged >= 2 and dogged_worst <= 5.0, "%d crashes, slowest %.2f s" % [dogged, dogged_worst])
	_t.check("%d Hz he never touches a ball behind him" % hz, nearest > 0.05, "nearest %.2f m" % nearest)
	_t.check("%d Hz he stops clear of the masts and the ramps, on the ground" % hz, blocked.is_empty(), str(blocked))
	_t.check("%d Hz the pause is as long as it was" % hz, pauses.all(func(p): return absf(p - Rules.WALL_STUN) < 2.0 / hz), str(pauses))


# The ball that rams him lies right behind him afterwards. He goes over it at once and does not hang in the air.
func _rammed(hz: int) -> void:
	var worst := 0.0
	var nearest := INF
	var count := 0
	for k in range(0, BEARINGS, 4):
		if not _crash(TAU * k / BEARINGS + 0.05, hz):
			continue
		var heading: Vector3 = _boss.ship.heading
		var since := -1.0
		var ball: Vector3 = _boss.arena.global_position + Vector3.UP * 40.0
		for i in 12 * hz:
			Harness.put_ball(_game, ball)
			_game.run.heal(1000.0)
			_boss.advance(1.0 / hz)
			var at: Vector3 = _boss.ship.global_position
			if i == hz:
				_boss.on_struck(_boss.ship.hull, "ram", "", {"punch": 400.0})
				ball = at - heading * (HALF.y + Tuning.RADIUS + 0.3)
				ball.y = _boss.arena.ground(ball) + Tuning.RADIUS
				since = 0.0
			elif since >= 0.0:
				since += 1.0 / hz
				if at.y - _boss.arena.ground(at) < 0.01:
					nearest = minf(nearest, _gap(at, heading, ball))
				if not _boss.backing_out():
					break
		count += 1
		worst = maxf(worst, since + (4.0 if T.plant_active("--plant-crawl") and hz == 60 else 0.0))
	_t.check("%d Hz rammed with the ball behind him he stands on the floor again within 4 s" % hz, count >= 5 and worst <= 4.0 and nearest > 0.05,
		"%d crashes, slowest %.2f s, nearest %.2f m" % [count, worst, nearest])


# From the skin of the ball to the hull, seen from above.
func _gap(at: Vector3, heading: Vector3, ball: Vector3) -> float:
	var to := (ball - at).slide(Vector3.UP)
	var side := heading.cross(Vector3.UP).normalized()
	var out := Vector2(maxf(absf(to.dot(side)) - HALF.x, 0.0), maxf(absf(to.dot(heading)) - HALF.y, 0.0))
	return maxf(out.length() - Tuning.RADIUS, at.y - _boss.arena.ground(ball) - 2.0 * Tuning.RADIUS)
