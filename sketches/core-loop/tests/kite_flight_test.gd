extends SceneTree
# A kite drone's dive stops at the ball, at a wall and at a floor, and never makes up lost way in one step.
# guards: src/combat/kite_drone.gd flight_endpoint _short_of_built
# PLANT --plant-hurts-through -> [behind a wall the ball is safe at 90 Hz]
# PLANT --plant-hurts-through -> [under a roof the ball is safe at 90 Hz]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const KiteDrone := preload("res://src/combat/kite_drone.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const RATES := [90, 60, 120]
const CASES := ["ring", "blocked", "moving"]

var _game
var _t := T.new("kite_flight_test")
var _ball := Vector3.ZERO
var _completed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	if T.plant_active("--plant-hurts-through"):
		_plant("if ring.contains(ball) and _met(global_position, ball).is_empty():", "if ring.contains(ball):")
	var original := Engine.physics_ticks_per_second
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_ball = _game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for trial in CASES:
			await _flight(trial, hz)
		await _past_a_wall(hz, false)
		await _past_a_wall(hz, true)
		await _over_a_roof(hz)
	Engine.physics_ticks_per_second = 90
	await _flight("swoop", 90)
	Engine.physics_ticks_per_second = original
	_t.eq("all live flights completed", _completed, RATES.size() * CASES.size() + 1)
	_game.free()
	quit(_t.verdict())


func _plant(line: String, fault: String) -> void:
	var script: GDScript = KiteDrone
	var planted := script.source_code.replace(line, fault)
	var _told := _t.check("the fault is planted", planted != script.source_code)
	script.source_code = planted
	var _made := script.reload()


func _geometry(kite) -> void:
	var centre: Vector3 = _game.player.ball_position()
	var reach: float = Tuning.RADIUS + kite.radius
	var edge := centre + Vector3.RIGHT * reach
	var inside := centre + Vector3.RIGHT * (0.5 * reach)
	var outside := centre + Vector3.RIGHT * (2.0 * reach)
	var far_side := centre + Vector3.LEFT * (2.0 * reach)
	var tangent := Vector3.FORWARD * reach
	var first: Vector3 = kite.flight_endpoint(outside, far_side)
	_t.check("a clear endpoint beyond the ball stops at the near surface", first.distance_to(edge) < 0.001, str(first))
	var small_step: Vector3 = kite.flight_endpoint(edge + Vector3.RIGHT * 0.001, edge - Vector3.RIGHT * 0.001)
	_t.check("a millimetre-scale step stops at the surface", small_step.distance_to(edge) < 0.0001, str(small_step))
	var skim := centre + Vector3.RIGHT * (reach - 0.001)
	var dx := skim.x - centre.x
	var chord := sqrt(reach * reach - dx * dx)
	var hit: Vector3 = kite.flight_endpoint(skim - tangent, skim + tangent)
	_t.check("a skim stops at the near chord", hit.distance_to(skim - Vector3.FORWARD * chord) < 0.00025, str(hit))
	_t.eq("moving away stays free", kite.flight_endpoint(edge, outside), outside)
	_t.eq("a tangent path stays free", kite.flight_endpoint(edge - tangent, edge + tangent), edge + tangent)
	_t.eq("an overlapping kite can leave", kite.flight_endpoint(inside, outside), outside)
	_t.eq("an overlapping kite cannot cross through the ball", kite.flight_endpoint(inside, far_side), inside)


func _flight(trial: String, hz: int) -> void:
	var player = _game.player
	# Give the airborne trajectories room above the platform beside the stage entrance.
	var entry := _ball + Vector3.UP * 6.0 if trial in ["moving", "swoop"] else _ball
	player.reset_to(entry)
	_game.combat.last_player_hit = {}
	var kite = _game.combat.spawn_enemy("kite_drone", entry + Vector3(12.0, 6.0, 0.0))
	kite.next_attack = "slipstream" if trial == "swoop" else "dive"
	kite.hp = 100000.0
	var start := Vector3.ZERO
	var goal := Vector3.ZERO
	for i in 6 * hz:
		player.reset_to(entry)
		await physics_frame
		if not is_instance_valid(kite):
			break
		if start == Vector3.ZERO and kite.state_name() == "warn":
			start = kite.global_position
			goal = kite.telegraph().center + Vector3.UP * 0.5
		if kite.state_name() == "live":
			break
	if not is_instance_valid(kite) or start == Vector3.ZERO or kite.state_name() != "live":
		_t.check("kite commits %s at %d Hz" % [trial, hz], false)
	elif trial == "swoop":
		await _swoop(kite, hz)
	else:
		if _completed == 0:
			_geometry(kite)
		await _dive(kite, trial, hz, start, goal)
	if is_instance_valid(kite):
		kite.free()


func _dive(kite, trial: String, hz: int, start: Vector3, goal: Vector3) -> void:
	var player = _game.player
	var duration: float = kite.DIVE
	var ticks := ceili(duration * hz)
	var step := start.distance_to(goal) / (duration * hz)
	var contact := start.lerp(goal, 0.55)
	var across := (goal - start).cross(Vector3.UP).normalized()
	var speed: float = player.tuning.f("cruise") * 0.5
	var gravity: float = player.tuning.f("gravity")
	var previous: Vector3 = kite.global_position
	var met := false
	var peak := 0.0
	var longest := 0.0
	var last := -1
	var travel := 0.0
	var clear := true
	var launch_at := Vector3.ZERO
	var launch := roundi(0.2 * ticks)
	for i in ticks + 3:
		if trial == "blocked" and i <= 0.52 * duration * hz:
			player.reset_to(contact)
		elif trial == "moving" and i == launch:
			# One release. The ball crosses the flight path under its own momentum.
			var time := 0.55 * duration - float(i) / hz
			launch_at = contact - across * speed * time
			player.reset_to(launch_at, across * speed + Vector3.UP * gravity * time * 0.5)
		await physics_frame
		var velocity: Vector3 = player.state.velocity
		peak = maxf(peak, velocity.length())
		if trial == "moving" and i > launch:
			var at: Vector3 = player.ball_position()
			travel = (at - launch_at).dot(across)
			if not met:
				for body in player.body().get_colliding_bodies():
					if body is StaticBody3D:
						clear = false
		if not is_instance_valid(kite):
			continue
		last = i
		var here: Vector3 = kite.global_position
		if i > 0 and i < ticks:
			longest = maxf(longest, previous.distance_to(here))
		var near: float = kite.half_height + Tuning.RADIUS + 0.15
		if trial == "moving":
			met = met or (i > launch and here.distance_to(player.ball_position()) <= near and velocity.dot(across) > 0.5 * speed)
		else:
			met = met or here.distance_to(contact) <= near
		previous = here
	var detail := "last %d/%d, step %.3f/%.3f, peak %.3f, travel %.3f" % [last, ticks, longest, step, peak, travel]
	_t.check("kite reaches the crossing for %s at %d Hz" % [trial, hz], met and last >= ceili(0.8 * ticks), detail)
	if trial == "ring":
		_t.eq("the ring still deals damage at %d Hz" % hz, _game.combat.last_player_hit.get("source", ""), "kite_drone")
	elif trial == "blocked":
		_t.check("a blocked dive cannot skip through the ball at %d Hz" % hz, longest <= step + 0.01, detail)
		_t.check("the resting ball avoids a launch at %d Hz" % hz, peak <= gravity * duration, detail)
	else:
		_t.check("the free flight reaches the kite without hitting the stage at %d Hz" % hz, clear, detail)
		_t.check("the ball keeps crossing without a launch at %d Hz" % hz, travel > speed * duration * 0.3 and peak <= speed + gravity * duration, detail)
	_completed += 1


func _swoop(kite, hz: int) -> void:
	var player = _game.player
	var duration: float = kite.SWOOP_LIVE
	var ticks := roundi(duration * hz)
	var launch := roundi(0.2 * ticks)
	var gravity: float = player.tuning.f("gravity")
	var mid: Vector3 = kite.slipstream_origin + kite.slipstream_dir * kite.SWOOP_LENGTH * 0.5 - Vector3.UP * 2.5
	var direction: Vector3 = kite.slipstream_dir
	var nearest := INF
	var peak := 0.0
	var furthest := -INF
	var wake: bool = kite.slipstream_active and kite.swoops == 1
	# A single jump meets the low point. By 70% of its flight the kite aims past the ball.
	for i in roundi(0.7 * ticks):
		if i == launch:
			var rise := duration * 0.5 - float(i) / hz
			player.reset_to(mid - Vector3.UP * gravity * rise * rise * 0.5, Vector3.UP * gravity * rise)
		await physics_frame
		if i <= launch or not is_instance_valid(kite):
			continue
		var offset: Vector3 = kite.global_position - player.ball_position()
		nearest = minf(nearest, offset.length())
		furthest = maxf(furthest, offset.dot(direction))
		peak = maxf(peak, player.state.velocity.length())
	var detail := "gap %.3f m, beyond %.3f m, peak %.3f m/s" % [nearest, furthest, peak]
	_t.check("a jumping ball meets a live swoop with its wake", wake and is_instance_valid(kite) and nearest <= 2.25, detail)
	_t.check("the swoop stays on the approach side of the ball", furthest < 0.0 and peak < gravity * duration, detail)
	_completed += 1


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")


# A dive strikes the ball in the open. With a wall between them it ends at the wall and hurts nobody.
func _past_a_wall(hz: int, walled: bool) -> void:
	_game.player.reset_to(_ball)
	_game.combat.last_player_hit = {}
	var kite: KiteDrone = _game.combat.spawn_enemy("kite_drone", _ball + Vector3(12.0, 6.0, 0.0))
	kite.next_attack = "dive"
	kite.hp = 100000.0
	var wall := _slab(Vector3(0.6, 40.0, 40.0))
	var nearest := INF
	var struck := false
	for i in 6 * hz:
		_game.player.reset_to(_ball)
		await physics_frame
		if walled and not wall.is_inside_tree() and kite.state_name() == "warn":
			root.add_child(wall)
			wall.global_position = _ball + Vector3.RIGHT * 5.0
		nearest = minf(nearest, kite.global_position.x - _ball.x)
		struck = struck or String(_game.combat.last_player_hit.get("kind", _game.combat.last_player_hit.get("source", ""))).contains("kite")
		if kite.dives > 0 and kite.state_name() != "live":
			break
	_t.check("the dive %s at %d Hz" % ["ends at a wall" if walled else "comes down on the ball", hz], kite.dives > 0 and (nearest > 5.3) == walled, "nearest %.1f m" % nearest)
	_t.check("%s at %d Hz" % ["behind a wall the ball is safe" if walled else "in the open the dive hurts", hz], struck != walled, str(_game.combat.last_player_hit))
	wall.free()
	kite.free()


func _slab(size: Vector3) -> StaticBody3D:
	var slab := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	plate.shape = box
	slab.add_child(plate)
	return slab


func _over_a_roof(hz: int) -> void:
	_game.player.reset_to(_ball)
	_game.combat.last_player_hit = {}
	var roof := _slab(Vector3(40.0, 0.4, 40.0))
	root.add_child(roof)
	roof.global_position = _ball + Vector3.UP * 2.4
	var kite: KiteDrone = _game.combat.spawn_enemy("kite_drone", _ball + Vector3(12.0, 6.5, 0.0))
	kite.next_attack = "dive"
	kite.hp = 100000.0
	var lowest := INF
	for i in 6 * hz:
		_game.player.reset_to(_ball)
		await physics_frame
		lowest = minf(lowest, kite.global_position.y - _ball.y)
		if kite.dives > 0 and kite.state_name() != "live":
			break
	_t.check("the dive ends on the roof at %d Hz" % hz, kite.dives > 0 and lowest > 2.6, "lowest %.1f m" % lowest)
	_t.check("under a roof the ball is safe at %d Hz" % hz, not String(_game.combat.last_player_hit.get("source", "")).contains("kite"))
	roof.free()
	kite.free()
