# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-no-memory -> [Continue: a second bolt from the road pays nothing]
# PLANT --plant-loud -> [the marks hide while a warning lies near the ball]
extends SceneTree

# The road to the Crown's summit for a ball with a bolt on it. The marks alone: which jars they show, that they are
# cream, and that they hide for a warning, at 60, 90 and 120 steps a second. Then the whole road in the real game, from
# the needle before the drum to the first post, by a ball that only goes where the marks and the bolt's arm lead:
# the thrower leaves it the bolt, it is his first hit, and the scrap for it comes once in a run, also after Continue.
# Nothing in it slows the ball: the marks have no body.

const Continued := preload("res://tests/support/continued_run.gd")
const StormRun := preload("res://src/world/events/storm_run.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const EAST := Vector3(43, 0, 140)
const WEST := Vector3(-50, 0, 205)
const NEEDLE := Vector3(5, 0, 150)
const PACE := 25.0
const PUSH := 60.0

var _t := T.new("storm_run_test")
var _c
var _game
# The scrap that came in since the last fight began.
var _paid: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_marks(hz)
	_c = Continued.new(self, "storm_run_test")
	await _c.start(CROWN)
	_take()
	await _ride("the first time")
	_t.check("the scrap for it is paid", _paid.count(StormRun.SCRAP) == 1, str(_paid))
	_t.check("and the run knows it", RunFacts.happened(_game.run, StormRun.FACT))
	if T.plant_active("--plant-no-memory"):
		_game.run.extra.erase(RunFacts.KEY)
	_game.ctx.calm = false
	_game.flow.keep_now()
	_t.check("the run continues", await _c.again())
	_take()
	await _ride("after Continue")
	_t.check("Continue: a second bolt from the road pays nothing", _paid.is_empty(), str(_paid))
	_c.close()
	quit(_t.verdict())


func _marks(hz: int) -> void:
	var road := StormRun.new()
	root.add_child(road)
	var jars: Array[Vector3] = []
	for middle: Vector3 in [EAST, WEST]:
		for corner in [Vector3(-2, 0, -3), Vector3(-2, 0, 3), Vector3(2, 0, -3), Vector3(2, 0, 3)]:
			jars.append(middle + corner)
	road.setup(jars)
	var dt := 1.0 / hz
	var none: Array[Vector3] = []
	road.step(dt, NEEDLE, false, none)
	_t.check("a ball without a bolt sees no mark, %d Hz" % hz, not road.visible and not road.leads())
	road.step(dt, NEEDLE, true, none)
	_t.check("the nearest jars show themselves, %d Hz" % hz, road.visible and road.goal.is_equal_approx(EAST), str(road.goal))
	var paints := road.find_children("*", "MeshInstance3D", true, false).map(func(part): return part.material_override).filter(func(paint): return paint is StandardMaterial3D)
	_t.check("in cream, %d Hz" % hz, not paints.is_empty() and paints.all(func(paint): return paint.albedo_color.is_equal_approx(Color(StormRun.EyeLight.CREAM, paint.albedo_color.a))))
	_t.check("and with nothing a ball could touch, %d Hz" % hz, road.find_children("*", "CollisionObject3D", true, false).is_empty())
	var warned: Array[Vector3] = [NEEDLE + Vector3(6, 0, 0)]
	if not T.plant_active("--plant-loud"):
		road.step(dt, NEEDLE, true, warned)
	_t.check("the marks hide while a warning lies near the ball, %d Hz" % hz, not road.visible and road.leads() and not road.goal.is_finite())
	var after := 0.0
	while not road.visible and after < 3.0:
		road.step(dt, NEEDLE, true, none)
		after += dt
	_t.near("and are back this long after it, %d Hz" % hz, after, StormRun.CLEAR_S, dt * 1.5)
	road.jar_gone(EAST + Vector3(-2, 0, 3))
	road.step(dt, EAST, true, none)
	_t.check("then the next ones, %d Hz" % hz, road.goal.is_equal_approx(WEST), str(road.goal))
	road.step(dt, Vector3(0, 0, 350), true, none)
	_t.check("and none that lie behind the ball, %d Hz" % hz, not road.leads() and not road.visible)
	road.free()


func _take() -> void:
	_game = _c.game
	_game.run.set_max_hp(99999.0)


# From the needle to the summit, only by what is shown.
func _ride(when: String) -> void:
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	_game.ctx.calm = true
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	_paid.clear()
	var field = _game.world.strike_field()
	var hand = _game.flow.warden
	var pieces: int = hand.chunks_left()
	_game.player.reset_to(_game.ctx.terrain.drop_point(NEEDLE.x, NEEDLE.z, 1.05))
	await physics_frame
	field.carry.spend()
	field.carry.take()
	var seen: Array[Vector3] = []
	var in_air := false
	var lost := false
	for i in 90 * 25:
		var ball: Vector3 = _game.player.ball_position()
		if hand.chunks_left() < pieces:
			break
		lost = lost or field.carry.burnt_out > 0
		in_air = in_air or field.carry.rests()
		if field.road.goal.is_finite() and not seen.has(field.road.goal):
			seen.append(field.road.goal)
		var goal: Vector3 = field.leads_to(_game.world.strike_target())
		if field.relay != null and not _game.events.scrap_collected.is_connected(_count_scrap):
			_game.events.scrap_collected.connect(_count_scrap)
		var body: RigidBody3D = _game.player.body()
		var to := Vector3(goal.x - ball.x, 0.0, goal.z - ball.z) if goal.is_finite() else Vector3.ZERO
		if _game.world.ride == null and _game.player.state.grounded and to.length() > 1.0:
			var way := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z).move_toward(to.normalized() * PACE, PUSH / 90.0)
			body.linear_velocity = Vector3(way.x, body.linear_velocity.y, way.z)
		await physics_frame
	for i in 10:
		await physics_frame
	if _game.events.scrap_collected.is_connected(_count_scrap):
		_game.events.scrap_collected.disconnect(_count_scrap)
	_t.check("both groups of jars show themselves in turn, " + when, seen.size() == 2 and seen[0].x > 0.0 and seen[1].x < 0.0, str(seen))
	_t.check("the thrower leaves it the bolt, " + when, in_air and not lost)
	_t.check("and it is his first hit, " + when, hand.chunks_left() == pieces - 1, "%d of %d" % [hand.chunks_left(), pieces])


func _count_scrap(amount: int, _at: Vector3, _all: int) -> void:
	_paid.append(amount)
