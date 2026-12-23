extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# The line cutter goes for lines. A ball that only stands there gets its boomerang after a while, also as the
# first attack of all. A ball rolling by without a line is none of its business.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-45.0, -40.0)
const AWAY := 14.0
const SPEED := 16.0
const ROUND := 8.0
const LIMIT_S := 5.0

var t := T.new("cutter_first_throw_test")
var game


class YardGame extends Game:
	func _chosen_table():
		return YardTable


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


# In a circle about the start, so it stays in reach of the machine and on the floor.
func _roll_on() -> void:
	var out: Vector3 = game.player.ball_position() - Vector3(START.x, 0.0, START.y)
	out.y = 0.0
	out = out.normalized()
	var way := out.cross(Vector3.UP)
	var off: float = Vector2(game.player.ball_position().x - START.x, game.player.ball_position().z - START.y).length() - ROUND
	game.player.set_velocity_now((way - out * clampf(off * 0.3, -0.6, 0.6)).normalized() * SPEED)


func _meets(hz: int, rolling: bool) -> void:
	Engine.physics_ticks_per_second = hz
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.player.reset_to(game.ctx.terrain.drop_point(START.x + ROUND, START.y, 1.05))
	# On the move first, so that the wait begins with the test.
	for tick in hz:
		_roll_on()
		await physics_frame
	if not rolling:
		game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05))
	var at: Vector3 = game.ctx.terrain.drop_point(START.x, START.y + AWAY, 1.25)
	var cutter = game.combat.spawn_enemy("line_cutter", at)
	cutter.prime_attack()
	var red_after := -1.0
	var in_the_air := 0
	for tick in roundi(LIMIT_S * hz):
		if rolling:
			_roll_on()
		await physics_frame
		in_the_air += 0 if game.player.state.on_floor() else 1
		if cutter.phase == cutter.Phase.WARN:
			red_after = float(tick + 1) / hz
			break
	var facts := "red after %.2f s; ball %.1f m/s, %d ticks off the floor, slow %s; machine %.1f m away, on the floor %s, recovering %s, stunned %s" % [
		red_after, game.player.planar_velocity().length(), in_the_air, LandingBook.slow(),
		cutter.global_position.distance_to(game.player.ball_position()), cutter.is_on_floor(), cutter.recovering(), cutter.stunned()]
	if rolling:
		t.check("%d Hz: a ball rolling by without a line is left alone" % hz, red_after < 0.0 and in_the_air == 0, facts)
		return
	var mark = cutter.telegraph()
	t.check("%d Hz: a ball that stands there is attacked within five seconds, not at once" % hz, red_after >= cutter.IDLE_BALL_S, facts)
	t.check("%d Hz: with the boomerang" % hz, mark != null and mark.type == Threat.Type.LANE and cutter.aim == "boomerang", cutter.aim)


func _run() -> void:
	await _boot()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _meets(hz, false)
		await _meets(hz, true)
	Engine.physics_ticks_per_second = rate
	game.free()
	quit(t.verdict())
