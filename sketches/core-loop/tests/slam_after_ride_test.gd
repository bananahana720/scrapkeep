extends SceneTree
# smoke: timeout=300s fixed-fps=60

# The slam's key on a ride (world.gd, player_ball.gd ride_on), with the real game and a cable high over the first park,
# at 60, 90 and 120 Hz.
#   - Pressed on the ride and still held at its end, the ball slams as the ride lets go of it, and not before: the ride
#     itself goes on as if nobody had pressed.
#   - Let go before the end, it is forgotten. Held since before the ride, it is spent, as after any throw.
#   - A jump off the cable with the key held slams too.
#   - A ride that ends on the ground makes no slam of it.
#   - All of it goes for a launch too, which holds the ball on its own way.
# And a ball that is put elsewhere is off its ride.
# guards: src/world/world.gd let_ride_go _hold_ride
# guards: src/core/flow.gd _rescue_if_fallen
# PLANT --plant-launch -> [90 Hz: pressed on a launch and held, it slams when the launch lets go]
# PLANT --plant-dropped -> [90 Hz: pressed on the ride and held, it slams when the ride ends]
# PLANT --plant-any-press -> [90 Hz: held since before the ride, it does not slam]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const World := preload("res://src/world/world.gd")

# The line that remembers a press on the ride.
const RULE := "if pressed and ridden:"
# The line that tells the ball a launch has it.
const LAUNCH_RULE := "player.ride_on()\n			player.set_velocity_now(rail)"
const RATES: Array[int] = [60, 90, 120]
const UP := 60.0
const LONG_M := 12.0
const MPS := 12.0
const PRESS_S := 0.4
const LET_GO_S := 0.7
const SOON_S := 0.05
const LAUNCH_S := 1.0
const LAUNCH_MPS := Vector3(0.0, 14.0, -20.0)
const AFTER_S := 0.3
const APART_MPS := 0.5
const PULL := 20.0

var t := T.new("slam_after_ride_test")
var game
var player


func _initialize() -> void:
	for plant: Array in [["--plant-dropped", PlayerBall, RULE, "if false:"], ["--plant-any-press", PlayerBall, RULE, "if ridden:"],
			["--plant-launch", World, LAUNCH_RULE, LAUNCH_RULE.replace("ride_on", "end_smash")]]:
		if T.plant_active(plant[0]):
			var script: GDScript = plant[1]
			t.check("the plant finds its place", script.source_code.count(plant[2]) == 1)
			script.source_code = script.source_code.replace(plant[2], plant[3])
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
	await _put_elsewhere()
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
		var thrown: Dictionary = await _launch(INF)
		t.check("%d Hz: nobody presses, nothing slams on a launch" % hz, thrown.slam_s == INF and not thrown.grounded, str(thrown))
		var kept: Dictionary = await _launch(PRESS_S)
		t.check("%d Hz: pressed on a launch and held, it slams when the launch lets go" % hz, kept.slam_s <= SOON_S and not kept.on_ride, "%.3f s after it" % kept.slam_s)
		t.check("%d Hz: pressed on a launch and held, the launch goes on as without it" % hz, kept.end.distance_to(thrown.end) <= 0.5,
			"ends %.2f m apart" % kept.end.distance_to(thrown.end))
		var early: Dictionary = await _launch(0.0)
		t.check("%d Hz: held since before the launch, it does not slam" % hz, early.slam_s == INF and not early.on_ride, str(early.slam_s))
	quit(t.verdict())


# A Warden's rescue, a respawn and a fall put the ball elsewhere. What carried it until then has no hold on it there.
func _put_elsewhere() -> void:
	var ball: PlayerBall = player
	var world: World = game.world
	var at := Vector3(0.0, 400.0, 0.0)
	ball.reset_to(at, Vector3.ZERO)
	world.ride = RideRail.arc("geyser", at, at + Vector3(60.0, 20.0, 60.0), 0.0, MPS, 2.0, PULL)
	for i in 3:
		await physics_frame
	var thrown := ball.planar_velocity().length()
	ball.reset_to(at, Vector3.ZERO)
	await physics_frame
	await physics_frame
	var after := ball.planar_velocity().length()
	@warning_ignore("return_value_discarded")
	t.check("a ball put elsewhere leaves the ride that had it", thrown > MPS * 0.5 and after < 1.0, "%.1f m/s on the ride, %.1f after" % [thrown, after])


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
	await _slams_after(out)
	return out


# The same on a launch that lets go after LAUNCH_S, high over the ground.
func _launch(press: float) -> Dictionary:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var source = player.source
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	source.hold = {}
	player.reset_to(Vector3(spawn.x, game.ctx.terrain.height(spawn.x, spawn.z) + UP, spawn.z), Vector3.ZERO)
	await physics_frame
	if press <= 0.0:
		source.hold = {"brake_held": true}
		await physics_frame
	var launch = game.world.launch
	launch.fire(player.ball_position(), LAUNCH_MPS, LAUNCH_MPS)
	var out := {"slam_s": INF, "on_ride": false, "end": Vector3.INF, "grounded": false}
	for i in roundi(LAUNCH_S / tick):
		if press > 0.0 and i * tick >= press:
			source.hold = {"brake_held": true}
		await physics_frame
		out.on_ride = out.on_ride or player.kit.slamming
	launch.stop()
	await _slams_after(out)
	return out


func _slams_after(out: Dictionary) -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	out.end = player.ball_position()
	out.grounded = player.state.grounded
	var after := 0.0
	while after < AFTER_S:
		if player.kit.slamming:
			out.slam_s = minf(out.slam_s, after)
		await physics_frame
		after += tick
	player.source.hold = {}
