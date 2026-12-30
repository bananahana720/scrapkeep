# smoke: solo fixed-fps=15 timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Events := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

var t
var game
var samples: Array = []
var writes := 0
# The ball never comes nearer than this to the flare pipe on the crest.
const PIPE_GAP_M := 1.0
const PICKUP_MS := 10.0
var crest := Vector3.ZERO
var crest_at := Vector3.ZERO
var aim := Vector2.ZERO
var flare
var gap := INF
var lens_gap := INF


func _initialize() -> void:
	t = T.new("dam_ride_test")
	if t.refused:
		return
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.player.body().velocity_setting.connect(func(): writes += 1)
	game.events.launched.connect(func(v: Vector3):
		crest = v
		crest_at = game.player.shown_position()
		aim = Vector2(game.camera.yaw, game.camera.pitch))
	var args := OS.get_cmdline_user_args()
	var checker: T = t
	var _wired := checker.check("the racks tell the flow whether a piece is in reach", game.flow.piece_in_reach == game.build.racks.in_reach)
	var rates := [60, 90, 120]
	for arg in args:
		if arg.begins_with("--rate="):
			rates = [int(arg.trim_prefix("--rate="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		if "--lines" in args:
			# The left, the middle and the right line over the crest, as fast as a ball comes. The rock on the left takes speed
			# from it, so only the river's own pace is asked for.
			for lane in [-38, 0, 38]:
				await _ride(hz, lane, 34, false, false, 0)
		elif "--matrix" in args:
			await _ride(hz, 0, 8, false, true)
			if hz == 90:
				await _ride(hz, 0, 0, true)
		else:
			await _ride(hz, -16 if hz == 60 else 16, 30 if hz == 120 else 10)
			if hz == 90:
				await _ride(hz, 0, 0, true)
	game.free()
	quit(t.verdict())


func _ride(hz: int, lane: int, speed: int, idle := false, matrix := false, kept := speed) -> void:
	var player = game.player
	var terrain = game.ctx.terrain
	if game.run.stage != 1:
		game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var z := 540.0 if idle else (544.0 if matrix else 581.0)
	var at: Vector3 = terrain.drop_point(lane, z, player.tuning.RADIUS + 0.05)
	game.flow.unseal()
	flare = terrain.geometry_root(1).get_node("WardenSmoke").flare
	gap = INF
	lens_gap = INF
	var came := 0
	var hangs := false
	# Off it goes just before the water comes, or the water takes it from rest.
	for i in floori(DamRide.STILL * hz) - 2:
		player.reset_to(at)
		await physics_frame
	player.reset_to(at, Vector3.BACK * speed)
	if matrix:
		_seed_lanes(terrain)
	writes = 0
	crest = Vector3.ZERO
	crest_at = Vector3.ZERO
	if not idle and not matrix:
		game.build.gates.close()
		game.events.reward_chosen.emit("")
	if T.plant_active("--plant-velocity"):
		player.set_velocity_now(player.state.velocity)
	var rig = terrain.park_rows(1).landmark.get_node_or_null("DamRig")
	var label := "%d Hz lane %d foot %d" % [hz, lane, speed]
	var peak := 0.0
	var high := 0.0
	var ticks := 0
	var climbing := 0
	var held := 0
	var card_ms := 0.0
	while game.run.stage == 1 and ticks < hz * (44 if idle else 14):
		if matrix:
			_step_lanes(hz)
		await physics_frame
		ticks += 1
		peak = maxf(peak, player.state.velocity.y)
		high = maxf(high, player.shown_position().y)
		if game.run.stage == 1:
			_past_the_pipe(player.shown_position())
			lens_gap = minf(lens_gap, _to_towers(game.camera.cam.global_position))
			if came == 0 and player.shown_position().y > 100.0:
				came = ticks
				hangs = flare.turned == flare.HANG
		if game.run.stage == 1 and player.shown_position().y > at.y + 10.0:
			climbing += 1
			held += int(game.flow.ride_carrying() and game.ctx.screen_busy.held_back())
		if idle and card_ms == 0.0 and game.flow.state == game.flow.LAUNCH:
			card_ms = player.state.velocity.length()
		if idle and ticks == 18 * hz and T.plant_active("--plant-early"):
			game.build.gates.close()
			game.events.reward_chosen.emit("")
		if ticks == 5 * hz:
			if T.plant_active("--plant-shut"):
				rig.reset_gates()
			t.check(label + " holds both gates open", rig != null and rig.openness == 1.0 and
				not rig.leaves[0].transform.is_equal_approx(rig.rests[0]) and not rig.leaves[1].transform.is_equal_approx(rig.rests[1]))
		if idle and ticks == 19 * hz:
			t.check("still choosing before pickup", game.flow.state == game.flow.GATES and player.shown_position().distance_to(at) < 2.0)
		if T.plant_active("--trace") and ticks % (hz / 2) == 0:
			print("ride ", game.flow.state_name(), " ", player.shown_position(), " ", player.state.velocity)
	if idle:
		t.check("dry yard waits for idle pickup", ticks >= hz * 20)
		# The pickup alone pushes at up to PICKUP_MS. Through the arch the river itself has the ball.
		t.check("after the idle pickup the river takes the ball through the arch", card_ms > PICKUP_MS + 2.0, "%.1f m/s at the card" % card_ms)
	if matrix:
		_finish_lanes(hz)
	if T.plant_active("--plant-cut"):
		crest_at.z = 620.0
		game.camera.yaw += 0.5
		player.reset_to(terrain.spawn_point(2), player.state.velocity)
	var arrived: float = player.state.velocity.length()
	if T.plant_active("--plant-lost-speed"):
		player.reset_to(player.shown_position())
		arrived = player.state.velocity.length()
	print("RIVER %d %d %d %.2f %.2f %.2f %.2f %s" % [hz, lane, speed, peak, crest.length(), arrived, float(ticks) / hz, crest_at])
	t.check(label + " is a ride all the way up, so no card opens on it", climbing > 0 and held == climbing, "%d of %d ticks" % [held, climbing])
	t.check(label + " finds the flare pipe out of its way", hangs and gap > PIPE_GAP_M,
		"%.1f m, near it %.2f s after the water starts" % [gap, float(came) / hz])
	print("LENS %s nearest to the hoist house and its towers %.1f m" % [label, lens_gap])
	t.check(label + " force only", writes == 0, str(writes))
	t.check(label + " clears the parapet", game.run.stage == 2 and high > 141.0 and crest_at.z >= 701.0 and peak >= 35.0,
		str([player.shown_position(), high, peak, game.flow.state_name()]))
	t.check(label + " carries speed", crest.length() >= maxf(17.0, kept - 2.0) and absf(arrived - crest.length()) <= 2.0, str([crest.length(), arrived]))
	var turn := Vector3(crest.x, 0.0, crest.z).signed_angle_to(terrain.entry_heading(2), Vector3.UP)
	var error := wrapf(game.camera.yaw - aim.x - turn, -PI, PI)
	t.check(label + " keeps relative aim", absf(error) < 0.001 and is_equal_approx(aim.y, game.camera.pitch), str([aim, game.camera.yaw, game.camera.pitch]))
	t.check(label + " still falling", player.shown_position().y > terrain.spawn_point(2).y + 24.0 and absf(player.state.velocity.y - crest.y) < 1.0)


# How near the ball's skin comes to the pipe, over the whole length it hangs or stands.
func _past_the_pipe(at: Vector3) -> void:
	if absf(at.z - flare.global_position.z) > 40.0 or at.y < 60.0:
		return
	if T.plant_active("--plant-pipe"):
		flare.mast.rotation = Vector3.ZERO
	var from: Vector3 = flare.mast.global_position
	var to: Vector3 = flare.mast.global_transform * Vector3(0.0, flare.tall - flare.BEND_M, 0.0)
	gap = minf(gap, at.distance_to(Geometry3D.get_closest_point_to_segment(at, from, to)) - flare.CUP_M - game.player.tuning.RADIUS)


# The hoist house and the two towers beside it, read off the model: 54 m wide, up to 141 m.
func _to_towers(at: Vector3) -> float:
	var box := AABB(Vector3(-27.0, 122.0, 635.0), Vector3(54.0, 19.0, 15.0))
	return at.distance_to(at.clamp(box.position, box.end))


# The balls share a single baked Dam and stage swap. Layer 2 never hits
# layer 2. The regular player starts behind them and trips the real join.
func _seed_lanes(terrain) -> void:
	for lane in [-40, -35, -30, -25, -20, -15, -10, -5, 0, 5, 10, 15, 20, 25, 30, 35, 40]:
		for speed in [8, 14, 34, 0, 10, 30]:
			if speed in [0, 10, 30] and lane not in [-40, -25, -10, 10, 25, 40]:
				continue
			var ball := PlayerBall.new()
			root.add_child(ball)
			var events := Events.new()
			ball.add_child(events)
			var at: Vector3 = terrain.drop_point(lane, 581.0 if speed in [0, 10, 30] else 554.0, game.player.tuning.RADIUS + 0.05)
			ball.setup(game.player.tuning, events, at)
			ball.reset_to(at, Vector3.BACK * speed)
			ball.body().velocity_setting.connect(func(): writes += 1)
			var ride = terrain.map().exit_ride(null, ball.tuning.f("cruise"), terrain.entry_heading(2))
			samples.append({"ball": ball, "ride": ride, "lane": lane, "foot": speed, "peak": 0.0, "crest": Vector3.ZERO})


func _step_lanes(hz: int) -> void:
	for trial in samples:
		if trial.crest != Vector3.ZERO:
			continue
		var ball = trial.ball
		trial.peak = maxf(trial.peak, ball.state.velocity.y)
		_past_the_pipe(ball.shown_position())
		if trial.ride.step(1.0 / hz, ball, [], false):
			trial.crest = ball.state.velocity
			trial.at = ball.shown_position()
			ball.set_frozen(true)


func _finish_lanes(hz: int) -> void:
	for trial in samples:
		var ball = trial.ball
		var v: Vector3 = game.flow.arrival_velocity(2, trial.crest)
		if T.plant_active("--plant-slow") and trial.foot == 30:
			v = v.normalized() * 19.0
		ball.set_frozen(false)
		ball.reset_to(game.player.shown_position(), v)
		var arrival: float = ball.body().linear_velocity.length()
		var speed: float = trial.crest.length()
		print("LANE %d %d %d %.2f %.2f %.2f %s" % [hz, trial.lane, trial.foot, trial.peak, speed, arrival, trial.get("at", "miss")])
		t.check("lane cleared with speed", game.run.stage == 2 and trial.peak > 35.0 and speed >= maxf(17.0, trial.foot - 2.0) and absf(speed - arrival) <= 2.0)
		ball.free()
	samples.clear()
