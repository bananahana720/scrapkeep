extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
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
			await _dive(trial, hz)
	Engine.physics_ticks_per_second = original
	_t.eq("all live dives completed", _completed, RATES.size() * CASES.size())
	_game.free()
	quit(_t.verdict())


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
	_t.eq("moving away stays free", kite.flight_endpoint(edge, outside), outside)
	_t.eq("a tangent path stays free", kite.flight_endpoint(edge - tangent, edge + tangent), edge + tangent)
	_t.eq("an overlapping kite can leave", kite.flight_endpoint(inside, outside), outside)
	_t.eq("an overlapping kite cannot cross through the ball", kite.flight_endpoint(inside, far_side), inside)


func _dive(trial: String, hz: int) -> void:
	var player = _game.player
	player.reset_to(_ball)
	_game.combat.last_player_hit = {}
	var kite = _game.combat.spawn_enemy("kite_drone", _ball + Vector3(12.0, 6.0, 0.0))
	kite.next_attack = "dive"
	kite.hp = 100000.0
	var start := Vector3.ZERO
	var goal := Vector3.ZERO
	for i in 6 * hz:
		player.reset_to(_ball)
		await physics_frame
		if not is_instance_valid(kite):
			break
		if start == Vector3.ZERO and kite.state_name() == "warn":
			start = kite.global_position
			goal = kite.telegraph().center + Vector3.UP * 0.5
		if kite.state_name() == "live":
			break
	var label := "%s at %d Hz" % [trial, hz]
	if not is_instance_valid(kite) or start == Vector3.ZERO or kite.state_name() != "live":
		_t.check("kite commits a dive " + label, false)
		if is_instance_valid(kite):
			kite.free()
		return
	if _completed == 0:
		_geometry(kite)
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
	var launch := roundi(0.2 * ticks)
	for i in ticks + 3:
		if trial == "blocked" and i <= 0.52 * duration * hz:
			player.reset_to(contact)
		elif trial == "moving" and i == launch:
			# One release. The ball crosses the flight path under its own momentum.
			var time := 0.55 * duration - float(i) / hz
			player.reset_to(contact - across * speed * time, across * speed + Vector3.UP * gravity * time * 0.5)
		await physics_frame
		var velocity: Vector3 = player.state.velocity
		peak = maxf(peak, velocity.length())
		if trial == "moving" and i > launch:
			travel += velocity.dot(across) / hz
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
	_t.check("kite reaches the crossing " + label, met and last >= ceili(0.8 * ticks), detail)
	if trial == "ring":
		_t.eq("the ring still deals damage " + label, _game.combat.last_player_hit.get("source", ""), "kite_drone")
	elif trial == "blocked":
		_t.check("a blocked dive cannot skip through the ball " + label, longest <= step + 0.01, detail)
		_t.check("the resting ball falls without a launch " + label, peak <= gravity * duration, detail)
	else:
		_t.check("the moving ball keeps crossing without a launch " + label, travel > speed * duration * 0.3 and peak <= speed + gravity * duration, detail)
	if is_instance_valid(kite):
		kite.free()
	_completed += 1
