# smoke: solo timeout=1500s fixed-fps=90
# PLANT --plant-straight -> [follows the lamp to an arch gets there]
extends SceneTree

# After the win the lamp leads by a way a ball can roll. In the islands the fallen mountain lies before the arches: a ball
# that is steered straight at whatever the lamp hangs over, from places all round it, comes to an arch and does not stick in
# the rock, and the lamp does not go to and fro between two places. The real islands with the mountain down.
# `--rate=60|90|120`, `--stage=1..6` to ride in another park, `--print` for each ride.
# Evidence limit: the Warden is made to give out and a ball that rolls by a plain rule stands for the player.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# Starts, as metres before the arches' line and to the side of their middle.
const BACK := [130.0, 95.0, 70.0, 45.0]
const ASIDE := [-55.0, -36.0, -19.0, -8.0, 8.0, 19.0, 36.0, 55.0]
const RIDE_S := 25.0
const THERE_M := 9.0
# Once it rolls, slower than this it has run into something.
const SPEEDS_UP_S := 2.0
const SLOW_MPS := 5.0
const CHANGES_MOST := 3
# Back where it was so soon, it went to and fro.
const BACK_S := 3.0

var t := T.new("lamp_way_to_arches_test")
var game
var hz := 90
var prints := false


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var stage := 5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		elif arg == "--print":
			prints = true
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _park(stage)
	game.free()
	quit(t.verdict())


func _park(stage: int) -> void:
	var label := "stage %d, %d Hz: " % [stage, hz]
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _pass(1.0)
	game.run.set_max_hp(100000.0)
	if not t.check(label + "a Warden holds the park", is_instance_valid(game.flow.warden)):
		return
	var slots: Array = game.ctx.terrain.map().gate_slots
	var middle := Vector2.ZERO
	for slot in slots:
		middle += slot.at / slots.size()
	var facing: Vector3 = slots[0].facing
	var on := Vector2(facing.x, facing.z).normalized()
	var side := Vector2(-on.y, on.x)
	# Before the arches and not among them, where the mountain finds the ball on its way out.
	game.player.reset_to(_drop(middle - on * 130.0), Vector3.ZERO)
	game.flow.warden.give_out()
	var rig := get_first_node_in_group("island_rig")
	if rig != null:
		rig.bring_to(rig.LANDED, game.ctx.terrain, game.player)
	await _pass(2.5)
	if not t.check(label + "the win opens the way out", game.flow.state_name() == "gates", game.flow.state_name()):
		return
	var stuck := []
	var restless := []
	var bumped := []
	var led := 0
	var rides := 0
	for back: float in BACK:
		for aside: float in ASIDE:
			var from := _drop(middle - on * back + side * aside)
			if not _open_above(from):
				continue
			var ride := await _ride(from)
			rides += 1
			if prints:
				print("RIDE %s%.0f back %.0f aside: %s" % [label, back, aside, ride])
			led += int(ride.stop)
			if not ride.there:
				stuck.append([back, aside, ride.at])
			elif ride.slowest < SLOW_MPS:
				bumped.append([back, aside, ride.slowest])
			if ride.changes > CHANGES_MOST or ride.fro:
				restless.append([back, aside, ride.changes, ride.fro])
	t.eq(label + "a ball that follows the lamp to an arch gets there", stuck, [])
	t.eq(label + "and runs into nothing on the way", bumped, [])
	t.eq(label + "the lamp keeps to its place", restless, [])
	t.check(label + "from most places there is a ride", rides >= 24, str(rides))
	print("LED ROUND %s%d of %d rides" % [label, led, rides])


# No ball starts inside the rock or under it.
func _open_above(at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 80.0, at + Vector3.DOWN * 4.0, 1, [game.player.active_body().get_rid()])
	var hit: Dictionary = game.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.position.y < at.y


func _ride(from: Vector3) -> Dictionary:
	var player = game.player
	var marks = game.hud.edge_markers
	player.source.hold = {}
	player.reset_to(from, Vector3.ZERO)
	await _pass(1.5)
	var out := {"there": false, "changes": 0, "stop": false, "fro": false, "slowest": INF}
	var last := Vector3.INF
	var before := Vector3.INF
	var left_at := 0
	for i in _ticks(RIDE_S):
		var ball: Vector3 = player.ball_position()
		out.at = ball.round()
		out.s = snappedf(float(i) / hz, 0.1)
		if marks.gate_points.any(func(at: Vector3) -> bool: return _flat(at - ball).length() < THERE_M):
			out.there = true
			break
		if i > _ticks(SPEEDS_UP_S):
			out.slowest = minf(out.slowest, snappedf(player.planar_velocity().length(), 0.1))
		var goal := _goal(marks, ball)
		if last.is_finite() and goal.distance_to(last) > 1.0:
			out.changes += 1
			# From a place it came to it may go on to where it pointed before.
			out.fro = out.fro or before.is_finite() and goal.distance_to(before) < 1.0 and i - left_at < _ticks(BACK_S) and _flat(last - ball).length() > THERE_M
			before = last
			left_at = i
			if prints:
				print("  now %.0v from %.0v, %.1f s" % [goal, ball, float(i) / hz])
		last = goal
		out.stop = out.stop or not marks.gate_points.has(goal)
		player.source.hold = _stick(_flat(goal - ball))
		await physics_frame
	player.source.hold = {}
	return out


# What the one lamp stands for in this frame. Beside an arch it is out: then the ball goes on to the arch nearest to it.
func _goal(marks, ball: Vector3) -> Vector3:
	var places: Array = marks.gate_points
	if not T.plant_active("--plant-straight"):
		for mark: Dictionary in marks.markers(marks.size):
			if mark.has("of") and not mark.has("box"):
				return mark.of
		places = marks.arch_leads()
	return places.reduce(func(a: Vector3, b: Vector3) -> Vector3: return a if _flat(a - ball).length() <= _flat(b - ball).length() else b)


func _stick(way: Vector3) -> Dictionary:
	var yaw: float = game.camera.yaw
	way = way.normalized()
	return {"move": Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}


func _drop(at: Vector2) -> Vector3:
	return game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05)


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame
