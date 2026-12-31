# smoke: solo fixed-fps=15 timeout=240s
extends SceneTree
# guards: src/presentation/destructible_visuals.gd build _local_mesh_aabb
# guards: src/world/park/dam_ride.gd sample_path

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

var t
var game
var writes := 0
var exit_v := Vector3.ZERO
var exit_at := Vector3.ZERO


func _initialize() -> void:
	t = T.new("flume_exit_test")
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
		exit_v = v
		exit_at = game.player.shown_position())
	Engine.physics_ticks_per_second = 90
	await _check_pre_win_dry()
	# Review #1: dry drum approach (along < 0) never brakes or steers vs river switched off.
	for speed in [14, 20, 27]:
		for deg in [0.0, 25.0, -25.0]:
			await _check_approach_vs_off(speed, deg)
	# 9 rides: 14, 20, 27 m/s x 3 lanes (-5, 0, +5 m off channel centre z=480)
	for speed in [14, 20, 27]:
		for lane in [-5, 0, 5]:
			await _ride(lane, speed, false, false)
	# Review #2: outer gates (z = 466, 480, 494) at 14, 20, 27 m/s, zero steering.
	for speed in [14, 20, 27]:
		for gate_z in [466.0, 480.0, 494.0]:
			await _check_gate_ride(gate_z, speed)
	# Standing still at channel mouth
	await _ride(0, 0, true, false)
	# Unsteered from inside the drum approach
	await _ride(0, 0, false, true)
	# Banked wall check: push laterally onto the bank and confirm gravity returns the ball
	await _check_bank_return()
	game.free()
	quit(t.verdict())


func _check_approach_vs_off(speed: int, angle_deg: float) -> void:
	var heading := Vector3(cos(deg_to_rad(angle_deg)), 0.0, sin(deg_to_rad(angle_deg)))
	var off := await _sample_approach(speed, heading, false)
	var on := await _sample_approach(speed, heading, true)
	var off_v: Vector3 = off["v"]
	var on_v: Vector3 = on["v"]
	var off_spd := Vector2(off_v.x, off_v.z).length()
	var on_spd := Vector2(on_v.x, on_v.z).length()
	var turn_deg := rad_to_deg(absf(Vector2(off_v.x, off_v.z).angle_to(Vector2(on_v.x, on_v.z))))
	var label := "approach %d m/s %.0f deg" % [speed, angle_deg]
	print("FLUME_APPROACH %s -> on=%.2f off=%.2f turn=%.2f deg at=%s" % [label, on_spd, off_spd, turn_deg, on["at"]])
	t.check(label + " not slower than no river", on_spd >= off_spd - 0.05, "on=%.2f off=%.2f" % [on_spd, off_spd])
	t.check(label + " turn <= 1.0 deg", turn_deg <= 1.0, "turn=%.2f deg" % turn_deg)


func _sample_approach(speed: int, heading: Vector3, river_on: bool) -> Dictionary:
	await _enter_flume()
	var player = game.player
	var terrain = game.ctx.terrain
	var start_x := 196.0
	var start_z := 480.0
	var at: Vector3 = terrain.drop_point(start_x, start_z, player.tuning.RADIUS + 0.05)
	player.source.hold.move = Vector2.ZERO
	player.reset_to(at, heading * float(speed))
	if river_on:
		game.flow.unseal()
		game.build.gates.close()
		game.events.reward_chosen.emit("")
	# When river_on is false, stay in STAGE so exit_ride never steps (zero river force).
	# Stay inside along < 0 on the flat drum floor (x < 260).
	var ticks := int(0.6 * Engine.physics_ticks_per_second)
	for _i in ticks:
		await physics_frame
		if player.shown_position().x >= 260.0:
			break
	return {"v": player.state.velocity, "at": player.shown_position()}


func _check_gate_ride(gate_z: float, speed: int) -> void:
	await _enter_flume()
	var player = game.player
	var terrain = game.ctx.terrain
	var at: Vector3 = terrain.drop_point(300.0, gate_z, player.tuning.RADIUS + 0.05)
	player.source.hold.move = Vector2.ZERO
	player.reset_to(at, Vector3.RIGHT * float(speed))
	game.flow.unseal()
	writes = 0
	exit_v = Vector3.ZERO
	exit_at = Vector3.ZERO
	game.build.gates.close()
	game.events.reward_chosen.emit("")
	var min_spd := float(speed)
	var min_at := at
	var ticks := 0
	var max_ticks := 90 * 16
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and ticks < max_ticks:
		await physics_frame
		ticks += 1
		if game.flow.state not in [game.flow.GATES, game.flow.LAUNCH]:
			break
		var spd := Vector2(player.state.velocity.x, player.state.velocity.z).length()
		if spd < min_spd:
			min_spd = spd
			min_at = player.shown_position()
	var label := "gate z=%.0f speed %d" % [gate_z, speed]
	var reached_boss: bool = game.flow.state == game.flow.BOSS
	print("FLUME_GATE %s -> state=%s min=%.2f@(%0.1f,%0.1f) out=%.2f at=%s t=%.2fs writes=%d" % [label, game.flow.state_name(), min_spd, min_at.x, min_at.z, exit_v.length(), exit_at, float(ticks) / 90.0, writes])
	t.check(label + " force only (zero velocity writes)", writes == 0, str(writes))
	t.check(label + " reaches x=450 into Brindle", reached_boss and exit_at.x >= 449.5, str([game.flow.state_name(), exit_at, player.shown_position()]))
	t.check(label + " never drops below gate speed", min_spd >= float(speed) - 0.1, "min=%.2f < %.2f" % [min_spd, float(speed)])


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
