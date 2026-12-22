# smoke: solo timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("flume_exit_test")
var game
var writes := 0
var exit_v := Vector3.ZERO
var exit_at := Vector3.ZERO


func _initialize() -> void:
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
		exit_v = v
		exit_at = game.player.shown_position())
	Engine.physics_ticks_per_second = 90
	await _check_pre_win_dry()
	# 9 rides: 14, 20, 27 m/s x 3 lanes (-5, 0, +5 m off channel centre z=480)
	for speed in [14, 20, 27]:
		for lane in [-5, 0, 5]:
			await _ride(lane, speed, false, false)
	# Standing still at channel mouth
	await _ride(0, 0, true, false)
	# Unsteered from inside the drum approach
	await _ride(0, 0, false, true)
	# Banked wall check: push laterally onto the bank and confirm gravity returns the ball
	await _check_bank_return()
	game.free()
	quit(t.verdict())


func _enter_flume() -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	await physics_frame


func _check_pre_win_dry() -> void:
	await _enter_flume()
	var rig = game.ctx.terrain.park_rows(2).landmark.get_node_or_null("DamRig")
	t.check("flume landmark attaches DamRig with two gate leaves", rig != null and rig.leaves.size() == 2)
	if rig != null:
		t.near("gates stay shut and dry before win", rig.openness, 0.0, 0.001)


func _ride(lane: int, speed: int, idle: bool, unsteered: bool) -> void:
	await _enter_flume()
	var player = game.player
	var terrain = game.ctx.terrain
	var start_x := 294.0 if idle else 272.0
	var start_z := 480.0 + float(lane)
	var at: Vector3 = terrain.drop_point(start_x, start_z, player.tuning.RADIUS + 0.05)
	player.source.hold.move = Vector2.ZERO
	player.reset_to(at, Vector3.RIGHT * float(speed))
	game.flow.unseal()
	writes = 0
	exit_v = Vector3.ZERO
	exit_at = Vector3.ZERO
	if not idle:
		game.build.gates.close()
		game.events.reward_chosen.emit("")
	var rig = terrain.park_rows(2).landmark.get_node_or_null("DamRig")
	var label := "lane %d speed %d%s%s" % [lane, speed, " idle" if idle else "", " unsteered" if unsteered else ""]
	var ticks := 0
	var max_ticks := 90 * (45 if idle else 16)
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and ticks < max_ticks:
		await physics_frame
		ticks += 1
		if ticks == 3 * 90 and not idle:
			t.check(label + " opens both gates", rig != null and rig.openness == 1.0 and
				not rig.leaves[0].transform.is_equal_approx(rig.rests[0]) and not rig.leaves[1].transform.is_equal_approx(rig.rests[1]))
	var out_speed := exit_v.length()
	var reached_boss: bool = game.flow.state == game.flow.BOSS
	print("FLUME_EXIT %s -> state=%s out=%.2f at=%s t=%.2fs writes=%d" % [label, game.flow.state_name(), out_speed, exit_at, float(ticks) / 90.0, writes])
	t.check(label + " force only (zero velocity writes)", writes == 0, str(writes))
	t.check(label + " exits east past x=450 into Brindle", reached_boss and exit_at.x >= 449.5, str([game.flow.state_name(), exit_at]))
	var floor_speed := float(speed) if speed > 0 else 20.0
	t.check(label + " keeps or raises speed", out_speed >= floor_speed - 0.1, "%.2f < %.2f" % [out_speed, floor_speed])


func _check_bank_return() -> void:
	await _enter_flume()
	var player = game.player
	var terrain = game.ctx.terrain
	var at: Vector3 = terrain.drop_point(360.0, 480.0, player.tuning.RADIUS + 0.05)
	player.reset_to(at, Vector3(0.0, 0.0, 12.0))
	var max_z := 480.0
	var end_z := 480.0
	for i in 90 * 4:
		await physics_frame
		var z: float = player.shown_position().z
		max_z = maxf(max_z, z)
		end_z = z
	t.check("south bank deflects ball up and rolls it back toward centre", max_z > 484.0 and end_z < max_z - 1.5,
		"max_z=%.2f end_z=%.2f" % [max_z, end_z])
