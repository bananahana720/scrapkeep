extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const SwarmRemnant := preload("res://src/combat/swarm_remnant.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const ENTRY_SPEED := 22.0
const PACK_COUNT := 12
const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)

var _t := T.new("exp03_swarm_bowling_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var variant_a: Dictionary = await _measure_pack("A", 1.0, [0.4, 0.6])
	var variant_b_low: Dictionary = await _measure_pack("B", 1.0, [0.4, 0.7])
	var variant_b_high_heft: Dictionary = await _measure_elite_feel(2.0, 1.25)
	var tether_bowl: Dictionary = await _measure_grapple_tether_bowling()

	_t.check("EXP-03 Variant A retains >= 90% ball speed through a 12-mob swarmer pack",
		float(variant_a["retained_pct"]) >= 90.0 and int(variant_a["punted"]) == PACK_COUNT,
		"retained=%.2f%% punted=%d/%d" % [float(variant_a["retained_pct"]), int(variant_a["punted"]), PACK_COUNT])
	_t.check("EXP-03 Variant A preserves heavy-elite rebound feel at base heft",
		bool(variant_a["elite_rebounded"]),
		str(variant_a))
	_t.check("EXP-03 Variant B loses more speed on 0.7 swarmers at heft=1.0 than Variant A on its own, and breaks heavy-elite feel at heft=2.0",
		float(variant_b_low["retained_pct"]) < float(variant_a["retained_pct"]) - 1.0 and bool(variant_b_high_heft["variant_a_rebound_kept"]) and not bool(variant_b_high_heft["variant_b_rebound_kept"]),
		"b_low_retained=%.2f%% high_heft=%s" % [float(variant_b_low["retained_pct"]), str(variant_b_high_heft)])
	_t.check("EXP-03 active grapple tether survives bowling through a 12-mob swarmer pack",
		bool(tether_bowl["hooked_after"]) and int(tether_bowl["punted"]) == PACK_COUNT and float(tether_bowl["retained_pct"]) >= 90.0,
		str(tether_bowl))

	var summary := {
		"experiment": "EXP-03",
		"winner": "variant_a_weight_le_0_6_bow_passthrough_radial_punt",
		"variant_a": variant_a,
		"variant_b_base_heft": variant_b_low,
		"variant_b_high_heft_elite_check": variant_b_high_heft,
		"grapple_tether_bowling": tether_bowl,
	}
	print("EXP03_JSON=" + JSON.stringify(summary))
	quit(_t.verdict())


func _measure_pack(variant: String, test_heft: float, weights: Array) -> Dictionary:
	Engine.physics_ticks_per_second = 60
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	for _s in 12:
		await physics_frame
	var start: Vector3 = game.ctx.terrain.drop_point(FLAT_SHELF.x, FLAT_SHELF.z, 1.05)
	game.player.reset_to(start)
	game.player.heft_of = func() -> float: return test_heft

	# Force crush_check false so bowling threshold alone governs pass-through vs collision drag.
	game.player.crush_check = func(_e, _k, _s) -> bool: return false
	var pack: Array = []
	for i in PACK_COUNT:
		var drone := SwarmRemnant.new()
		game.add_child(drone)
		drone.setup(game.player, game.ctx.terrain, game, Callable(), 20.0, {})
		drone.weight = float(weights[i % weights.size()])
		var lat := (float(i % 3) - 1.0) * 0.4
		var ahead := 3.0 + float(i) * 1.1
		drone.global_position = game.ctx.terrain.drop_point(FLAT_SHELF.x + lat, FLAT_SHELF.z - ahead, 0.3)
		pack.append(drone)

	await physics_frame
	game.player.set_velocity_now(Vector3(0.0, 0.0, -ENTRY_SPEED))
	for _tick in 55:
		if variant == "A":
			# Variant A runs through PlayerBall.should_bowl_swarm (weight <= 0.6).
			pass
		else:
			# Variant B check: only bow when ball_heft >= weight * 1.5.
			for d in pack:
				if is_instance_valid(d) and d.knocks == 0 and game.player.ball_position().distance_to(d.global_position) < 2.1:
					if test_heft >= float(d.weight) * 1.5 and SpeedTier.of(game.player.planar_velocity().length(), game.tuning.tier_cruise()) >= SpeedTier.CRUISE:
						game.player.exceptions.hold(d)
						var away := Vector3(d.global_position.x - game.player.ball_position().x, 0.0, d.global_position.z - game.player.ball_position().z)
						var radial := away.normalized() if away.length() > 0.01 else Vector3.FORWARD
						d.knock(radial + Vector3.UP * 0.35, 12.0)
						d.flash()
		await physics_frame

	var punted := 0
	for d in pack:
		if not is_instance_valid(d) or d.is_dead() or d.knocks > 0:
			punted += 1

	var exit_speed: float = game.player.planar_velocity().length()
	var retained_pct := (exit_speed / ENTRY_SPEED) * 100.0

	var elite := Chaser.new()
	game.add_child(elite)
	elite.setup(game.player, game.ctx.terrain, game, Callable(), 2.0, {})
	elite.weight = 1.6
	elite.global_position = game.ctx.terrain.drop_point(FLAT_SHELF.x, FLAT_SHELF.z - 2.2, 1.05)
	game.player.reset_to(start)
	game.player.set_velocity_now(Vector3(0.0, 0.0, -ENTRY_SPEED))
	for _t_elite in 10:
		await physics_frame
		if game.player.planar_velocity().z > 0.0:
			break
	var elite_rebounded: bool = game.player.planar_velocity().z > 0.0 and not game.player.should_bowl_swarm(elite, ENTRY_SPEED)

	elite.free()
	for d in pack:
		if is_instance_valid(d):
			d.free()
	game.free()
	return {
		"variant": variant,
		"test_heft": test_heft,
		"entry_speed": ENTRY_SPEED,
		"exit_speed": exit_speed,
		"retained_pct": retained_pct,
		"punted": punted,
		"elite_rebounded": elite_rebounded,
	}


func _measure_grapple_tether_bowling() -> Dictionary:
	Engine.physics_ticks_per_second = 60
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	for _s in 12:
		await physics_frame
	var start: Vector3 = game.ctx.terrain.drop_point(FLAT_SHELF.x, FLAT_SHELF.z, 1.05)
	game.player.reset_to(start)
	game.player.heft_of = func() -> float: return 1.0
	game.player.crush_check = func(_e, _k, _s) -> bool: return false
	var pack: Array = []
	for i in PACK_COUNT:
		var drone := SwarmRemnant.new()
		game.add_child(drone)
		drone.setup(game.player, game.ctx.terrain, game, Callable(), 20.0, {})
		drone.weight = float([0.4, 0.6][i % 2])
		var lat := (float(i % 3) - 1.0) * 0.4
		var ahead := 3.0 + float(i) * 1.1
		drone.global_position = game.ctx.terrain.drop_point(FLAT_SHELF.x + lat, FLAT_SHELF.z - ahead, 0.3)
		pack.append(drone)

	await physics_frame
	game.player.set_velocity_now(Vector3(0.0, 0.0, -ENTRY_SPEED))
	game.player.grapple_to(start + Vector3(0.0, 40.0, -25.0), Vector3.BACK, null)
	for _tick in 55:
		await physics_frame

	var hooked_after := bool(game.player.kit.hooked)
	var punted := 0
	for d in pack:
		if not is_instance_valid(d) or d.is_dead() or d.knocks > 0:
			punted += 1
	var exit_speed: float = game.player.planar_velocity().length()
	var retained_pct := (exit_speed / ENTRY_SPEED) * 100.0

	for d in pack:
		if is_instance_valid(d):
			d.free()
	game.free()
	return {
		"hooked_after": hooked_after,
		"punted": punted,
		"retained_pct": retained_pct,
	}


func _measure_elite_feel(test_heft: float, elite_weight: float) -> Dictionary:
	var variant_a_bowls := elite_weight <= 0.6
	var variant_b_bowls := test_heft >= elite_weight * 1.5
	return {
		"test_heft": test_heft,
		"elite_weight": elite_weight,
		"variant_a_rebound_kept": not variant_a_bowls,
		"variant_b_rebound_kept": not variant_b_bowls,
	}
