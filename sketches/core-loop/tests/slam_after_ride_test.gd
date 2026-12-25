extends SceneTree
# smoke: timeout=300s fixed-fps=60

# The slam's key on a ride (world.gd, player_ball.gd ride_on), with the real game and a cable high over the first park,
# at 60, 90 and 120 Hz.
#   - Pressed on the ride and still held at its end, the ball slams as the ride lets go of it, and not before: the ride
#     itself goes on as if nobody had pressed.
#   - Let go before the end, it is forgotten. Held since before the ride, it is spent, as after any throw.
#   - A jump off the cable with the key held slams too.
#   - A ride that ends on the ground makes no slam of it.
# PLANT --plant-dropped -> [90 Hz: pressed on the ride and held, it slams when the ride ends]
# PLANT --plant-any-press -> [90 Hz: held since before the ride, it does not slam]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# The line that remembers a press on the ride.
const RULE := "if pressed and ridden:"
const RATES: Array[int] = [60, 90, 120]
const UP := 60.0
const LONG_M := 12.0
const MPS := 12.0
const PRESS_S := 0.4
const LET_GO_S := 0.7
const SOON_S := 0.05
const AFTER_S := 0.3
const APART_MPS := 0.5

var t := T.new("slam_after_ride_test")
var game
var player


func _initialize() -> void:
	for plant: Array in [["--plant-dropped", "if false:"], ["--plant-any-press", "if ridden:"]]:
		if T.plant_active(plant[0]):
			var script: GDScript = PlayerBall
			t.check("the plant finds its place", script.source_code.count(RULE) == 1)
			script.source_code = script.source_code.replace(RULE, plant[1])
			script.reload()
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		var free: Dictionary = await _ride(INF, INF)
		t.check("%d Hz: nobody presses, nothing slams" % hz, free.slam_s == INF and free.ridden_s > 0.8, str(free.slam_s))
		var held: Dictionary = await _ride(PRESS_S, INF)
		t.check("%d Hz: pressed on the ride and held, it slams when the ride ends" % hz, held.slam_s <= SOON_S, "%.3f s after it" % held.slam_s)
		t.check("%d Hz: pressed on the ride and held, the ride goes on as without it" % hz,
			not held.on_ride and absf(held.ridden_s - free.ridden_s) <= 1.5 / hz and held.end.distance_to(free.end) <= 0.5,
			"%.2f s, without %.2f; ends %.2f m apart" % [held.ridden_s, free.ridden_s, held.end.distance_to(free.end)])
		var brief: Dictionary = await _ride(PRESS_S, LET_GO_S)
		t.check("%d Hz: let go before the end, it is forgotten" % hz, brief.slam_s == INF and not brief.on_ride, str(brief.slam_s))
		var before: Dictionary = await _ride(0.0, INF)
		t.check("%d Hz: held since before the ride, it does not slam" % hz, before.slam_s == INF and not before.on_ride, str(before.slam_s))
		var jumped: Dictionary = await _ride(PRESS_S, INF, LET_GO_S)
		t.check("%d Hz: a jump off with the key held slams" % hz, jumped.slam_s <= SOON_S and jumped.ridden_s < free.ridden_s - 0.1,
			"%.3f s after it, ridden %.2f s" % [jumped.slam_s, jumped.ridden_s])
		var low: Dictionary = await _ride(PRESS_S, INF, INF, Tuning.RADIUS + 0.02)
		t.check("%d Hz: a ride that ends on the ground makes no slam" % hz, low.slam_s == INF and low.grounded, str(low))
	quit(t.verdict())


# One ride of LONG_M. The key goes down after `press` seconds, 0 is before the ride, and up after `let_go`.
# {"slam_s": from the end of the ride to the slam, "on_ride": a slam or another speed during it, "ridden_s", "end", "grounded"}
func _ride(press: float, let_go: float, jump := INF, up := UP) -> Dictionary:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var source = player.source
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	var from := Vector3(spawn.x, game.ctx.terrain.height(spawn.x, spawn.z) + up, spawn.z)
	source.hold = {}
	player.reset_to(from, Vector3.ZERO)
	await physics_frame
	var to := from + Vector3.FORWARD * LONG_M
	if up < UP:
		to.y = game.ctx.terrain.height(to.x, to.z) + up
	game.world.ride = RideRail.line("cable", from, to, MPS, MPS)
	var out := {"slam_s": INF, "on_ride": false, "ridden_s": 0.0, "end": Vector3.INF, "grounded": false}
	if press <= 0.0:
		source.hold = {"brake_held": true}
	var clock := 0.0
	while game.world.ride != null and clock < 5.0:
		if press > 0.0 and clock >= press:
			source.hold = {"brake_held": clock < let_go}
		if clock >= jump:
			source.press["jump_pressed"] = true
		await physics_frame
		clock += tick
		if game.world.ride != null:
			out.on_ride = out.on_ride or player.kit.slamming
	out.ridden_s = clock
	out.end = player.ball_position()
	out.grounded = player.state.grounded
	var after := 0.0
	while after < AFTER_S:
		if player.kit.slamming:
			out.slam_s = minf(out.slam_s, after)
		await physics_frame
		after += tick
	source.hold = {}
	return out
