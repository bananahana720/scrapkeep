extends SceneTree
# The scooter goes round the wreck with room for the ball behind him, turns about where the gap is
# shut, and never drives through iron. The hull itself goes through ramps and kickers, which stay
# down, and never through a mast.
# PLANT --plant-old-ring -> [his ring keeps clear of the wreck and the scenery]
# PLANT --plant-tight-gap -> [the ball that follows him fits through]
# PLANT --plant-iron-ramp -> [a ramp under his hull goes down and stays down]
# PLANT --plant-blind-lane -> [no run goes through a mast]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Route := preload("res://src/boss/scooter_route.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_route_test")
var _game
var _boss
var _half := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5


func _initialize() -> void:
	_game = Game.new()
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
	_masts()
	_rings()
	for hz in [60, 90, 120]:
		await _rides(hz)
	await _ramps()
	_game.free()
	quit(_t.verdict())


func _gap(at: Vector3, wreck: Vector3, heading: Vector3) -> float:
	var off := at - wreck
	return Vector2(maxf(absf(off.dot(heading.cross(Vector3.UP))) - _half.x, 0.0), maxf(absf(off.dot(heading)) - _half.y, 0.0)).length()


# Wrecks all round the wall and leaning up to 50 degrees, every ring looked at every two degrees.
func _rings() -> void:
	var arena = _boss.arena
	var route := Route.new()
	var bad := 0
	var narrow := INF
	var steepest := 0.0
	var turns := 0
	var rings := 0
	for a in range(0, 360, 10):
		for lean in [-50.0, -20.0, 0.0, 25.0, 50.0]:
			var out: Vector3 = arena.dir(deg_to_rad(a))
			var heading := out.rotated(Vector3.UP, deg_to_rad(lean))
			var wreck: Vector3 = arena.point_at(deg_to_rad(a), Rules.CHARGE_STOP_R + 1.0)
			if not T.plant_active("--plant-old-ring"):
				route.plan(arena, wreck, heading, _half)
			rings += 1
			var shut := false
			for d in range(0, 360, 2):
				var angle := deg_to_rad(d)
				if route.shut(angle):
					shut = true
					continue
				var at: Vector3 = arena.point_at(angle, route.radius(angle))
				var gap := _gap(at, wreck, heading)
				if gap < Route.HALF.x or not arena.stands_clear(at, arena.tangent(angle), Route.HALF * 0.8):
					bad += 1
				narrow = minf(narrow, gap)
				steepest = maxf(steepest, absf(route.radius(angle + 0.02) - route.radius(angle)) / (0.02 * Rules.SCOOTER_RING))
			turns += 1 if shut else 0
	_t.check("his ring keeps clear of the wreck and the scenery", bad == 0 and turns < rings / 2, "%d bad places on %d rings, %d of them shut somewhere" % [bad, rings, turns])
	if T.plant_active("--plant-tight-gap"):
		narrow = 1.0
	_t.check("the ball that follows him fits through", narrow >= Tuning.RADIUS * 2.0, "narrowest %.1f m" % narrow)
	_t.check("he leans into the bend", steepest <= Route.LEAN * 1.3, "%.2f m in for each metre along" % steepest)


# The real chase past the real wreck.
func _rides(hz: int) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	var heading: Vector3 = _boss.arena.dir(2.7)
	_boss.ship.move_to(_boss.arena.point_at(2.4, Rules.CHARGE_STOP_R), heading)
	_boss.jump_to_phase(4)
	var closest := INF
	var past := 0.0
	var jump := 0.0
	var dt := 1.0 / hz
	var last := Vector3.INF
	for i in roundi(40.0 * hz):
		# A ball that keeps rolling, far off, so he only rides.
		var spin: float = _boss.clock * 0.7
		Harness.put_ball(_game, _boss.arena.point_at(spin, 20.0, 1.05))
		_game.player.state.velocity = _boss.arena.tangent(spin) * 14.0
		_game.run.heal(1000.0)
		_boss.advance(dt)
		if not _boss.scooter_landed():
			continue
		var at: Vector3 = _boss.scooter.global_position
		closest = minf(closest, _gap(at, _boss.ship.global_position, heading))
		if last != Vector3.INF:
			past += at.distance_to(last)
			jump = maxf(jump, at.distance_to(last) / dt)
		last = at
	_t.check("%d Hz he rides past his wreck, never through it" % hz, closest >= Route.HALF.x and past > 200.0 and jump < 40.0,
		"closest %.1f m, %.0f m ridden, fastest %.0f m/s" % [closest, past, jump])


func _masts() -> void:
	var arena = _boss.arena
	var hit := 0
	var runs := 0
	var swung := 0.0
	for r in [0.0, 10.0, 20.0, 36.0, 49.0]:
		for a in range(0, 360, 20):
			for b in range(0, 360, 10):
				var from: Vector3 = arena.point_at(deg_to_rad(a), r)
				var way: Vector3 = (arena.point_at(deg_to_rad(b), 40.0) - from).slide(Vector3.UP)
				if way.length() < 14.0 or not arena.lane_misses_masts(from, way.normalized(), 0.0, _half):
					continue
				var wall: float = Works.travel_to_rim(arena, from, way.normalized())
				if wall < 16.0:
					continue
				var length := minf(way.length() + 10.0, wall)
				var run := Works.wall_run(arena, from, way.normalized(), from + way, _half)
				if run.is_empty():
					run = Works.short_run(arena, from, way.normalized(), length, _half, 4.0)
				if T.plant_active("--plant-blind-lane"):
					run = {"heading": way.normalized(), "length": length}
				runs += 1
				swung = maxf(swung, rad_to_deg(way.normalized().angle_to(run.heading)))
				if not arena.lane_misses_masts(from, run.heading, run.length, _half):
					hit += 1
	_t.check("no run goes through a mast", hit == 0 and runs > 500, "%d of %d, swung up to %.0f degrees" % [hit, runs, swung])


func _ramps() -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	var arena = _boss.arena
	var before: int = arena.wedges_standing()
	var foot: Vector3 = arena.point_at(0.0, 33.0)
	var shapes := func() -> int: return arena.get_node("Bowl").get_children().filter(func(s): return s is CollisionShape3D and s.disabled).size()
	if not T.plant_active("--plant-iron-ramp"):
		_boss.works.plough(foot, Vector3.BACK, _half.y, _half.x)
	var ramps: Array = arena.get_children().filter(func(n): return n.get_meta("bowl_surface", "") == "Ramp" and not n.visible)
	await physics_frame
	_t.check("a ramp under his hull goes down and stays down",
		before == 4 and arena.wedges_standing() == 3 and shapes.call() == 1 and ramps.size() == 1 and arena.stands_clear(foot, Vector3.BACK, _half),
		"%d of %d stand, %d hidden" % [arena.wedges_standing(), before, ramps.size()])
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	_t.check("a new try stands them up again", _boss.arena.wedges_standing() == 4)
