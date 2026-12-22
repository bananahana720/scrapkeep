extends RefCounted

# Drives a ball through the Dam's powerhouse hall on the real park and reports its speeds. Shared by live_hall_test and
# tools/qa/hall_table.gd. The ball is placed once, then only real inputs reach it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const DOOR := Vector3(0.0, 1.25, 474.0)
const LIP_Z := 215.0
const STAIR_Z := 404.0
const LIP_SPEED := 14.0
const PLAYER_TURN_DEG_S := 180.0
const HARD_HIT_MPS := 6.0
const REACH_M := 1.6
# The inside of the building, and how far beyond it a ball counts as gone.
const FOOTPRINT := Rect2(101.0, 486.0, 38.0, 70.0)
const LEFT_M := 6.0

var game
var hall


func boot(tree: SceneTree) -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	tree.root.add_child(game)
	await tree.process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 120:
		await tree.physics_frame
	game.ctx.calm = true
	game.run.set_max_hp(99999.0)
	hall = game.world.live_halls[0]


# Every breakable part and the boiler back as they were.
func fresh(tree: SceneTree, wall: String) -> void:
	var world = game.world
	world.rebuild_breakables()
	hall = world.live_halls[0]
	hall.use_wall(wall)
	await tree.physics_frame


func from_door(tree: SceneTree, x: float, speed: float, hands: String, o := {}) -> Dictionary:
	var into := Vector3.BACK.rotated(Vector3.UP, -deg_to_rad(float(o.get("west_deg", 0.0))))
	return await _go(tree, Vector3(x, DOOR.y, DOOR.z), into * speed, hands, o)


func from_lip(tree: SceneTree, x: float, hands: String, o := {}) -> Dictionary:
	var ground: float = game.ctx.terrain.height(x, LIP_Z)
	return await _go(tree, Vector3(x, ground + 1.1, LIP_Z), Vector3(0.0, 0.0, LIP_SPEED), hands, o)


# From the foot of the long stair, up it and over the roof.
func from_stair(tree: SceneTree, x: float, speed: float, hands: String, o := {}) -> Dictionary:
	return await _go(tree, Vector3(x, game.ctx.terrain.height(x, STAIR_Z) + 1.1, STAIR_Z), Vector3(0.0, 0.0, speed), hands, o)


# From any place in the yard towards another, until the ball has been in the building and left it by whatever side.
func through(tree: SceneTree, from: Vector2, toward: Vector2, speed: float, hands: String, o := {}) -> Dictionary:
	var ground: float = game.ctx.terrain.height(from.x, from.y)
	var into := (toward - from).normalized() * speed
	o["until_left"] = true
	return await _go(tree, Vector3(from.x, ground + 1.1, from.y), Vector3(into.x, 0.0, into.y), hands, o)


# `hands` is what the driver does once inside: forward, climb, inside, follow, brake, jump, boost. The camera turns after
# the ball at the rate a player's hand would, never faster.
func _go(tree: SceneTree, at: Vector3, velocity: Vector3, hands: String, o: Dictionary) -> Dictionary:
	var player = game.player
	player.source.hold = {}
	player.reset_to(at, velocity)
	game.camera.snap(velocity.normalized())
	var out := {"in": 0.0, "turn": 0.0, "mouth": 0.0, "way_out": 0.0, "way_out_m": 0.0, "centre": 0.0, "centre_z": 0.0, "ride_m": 0.0, "slowest": 999.0,
		"seconds": 0.0, "arm_m": 99.0, "top_mps": 0.0, "mouth_m": 0.0, "went_in": 0.0, "left": 0.0, "end": Vector3.ZERO, "track": [], "hits": []}
	var pressed := false
	var last_speed := velocity.length()
	var t := 0.0
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	var ticks := 0
	while t < float(o.get("limit_s", 7.0)):
		var ball: Vector3 = player.shown_position()
		var v: Vector3 = player.state.velocity
		if not o.get("still_view", false) and Vector2(v.x, v.z).length() > 2.0:
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(PLAYER_TURN_DEG_S) * tick)
		player.source.hold = _hands(hands, ball, v, float(o.get("aim_x", INF)))
		if not pressed and ball.z > 530.0 and hands in ["jump", "boost"]:
			pressed = true
			player.source.press = {"jump_pressed": true} if hands == "jump" else {"boost_pressed": true, "shift_pressed": true}
		await tree.physics_frame
		t += tick
		ticks += 1
		ball = player.shown_position()
		v = player.state.velocity
		var speed := v.length()
		if speed < last_speed - HARD_HIT_MPS:
			out.hits.append("%.0f lost at %s on %s | near: %s" % [last_speed - speed, ball.round(), ", ".join(_touching(ball)), ", ".join(enemies_near(tree, ball, 14.0))])
		last_speed = speed
		out.slowest = minf(out.slowest, speed)
		out.top_mps = maxf(out.top_mps, speed)
		if ball.x > 100.0 and ball.z > 520.0:
			out.ride_m = maxf(out.ride_m, ball.y - 1.0)
		if ball.z > 485.0:
			var cam: Camera3D = tree.root.get_viewport().get_camera_3d()
			if cam != null:
				out.arm_m = minf(out.arm_m, cam.global_position.distance_to(ball))
		if out["in"] == 0.0 and ball.z > 485.0:
			out["in"] = speed
		if out.turn == 0.0 and ball.z > 535.0 and ball.x > 100.0:
			out.turn = speed
		if out.mouth == 0.0 and ball.x < 100.0 and ball.z > 485.0:
			out.mouth = speed
			out.mouth_m = ball.y - 1.0
		if out.way_out == 0.0 and ball.x < 60.0:
			out.way_out = speed
			out.way_out_m = ball.y - 1.0
		if o.has("trace") and ticks % int(o.trace) == 0:
			out.track.append("(%.0f,%.1f,%.1f)%.0f v(%.0f,%.0f,%.0f)n(%.1f,%.1f,%.1f)" % [ball.x, ball.y, ball.z, speed, v.x, v.y, v.z,
				player.state.contact_normal.x, player.state.contact_normal.y, player.state.contact_normal.z] if ball.x < float(o.get("trace_x", 999.0)) else "")
		out.end = ball
		out.seconds = t
		var ground := Vector2(ball.x, ball.z)
		if out.went_in == 0.0 and FOOTPRINT.has_point(ground):
			out.went_in = speed
		if o.has("until_left") and out.went_in > 0.0 and not FOOTPRINT.grow(LEFT_M).has_point(ground):
			out.left = speed
			break
		if ball.x <= float(o.get("stop_x", -INF)):
			break
		if ball.x <= 0.0:
			out.centre = speed
			out.centre_z = ball.z
			break
	return out


func enemies_near(tree: SceneTree, at: Vector3, reach: float) -> Array[String]:
	var out: Array[String] = []
	for enemy in tree.get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.is_inside_tree() and enemy.global_position.distance_to(at) <= reach:
			out.append("%s %s" % [String(enemy.get_script().resource_path).get_file().get_basename(), enemy.global_position.round()])
	return out


# What stands against the ball, by name, so a drive that dies says what killed it.
func _touching(ball: Vector3) -> Array[String]:
	var ask := PhysicsShapeQueryParameters3D.new()
	var reach := SphereShape3D.new()
	reach.radius = REACH_M
	ask.shape = reach
	ask.transform.origin = ball
	ask.exclude = [game.player.body().get_rid()]
	var out: Array[String] = []
	for hit: Dictionary in game.player.body().get_world_3d().direct_space_state.intersect_shape(ask, 8):
		out.append(String(hit.collider.get_path()).right(60))
	return out


func _hands(hands: String, ball: Vector3, v: Vector3, aim_x: float) -> Dictionary:
	var ahead := {"move": Vector2(0.0, 1.0)}
	var inside: bool = ball.z > 486.0 and ball.x > 100.0
	if not inside:
		# Coming down the canyon the driver keeps to a line: a sideways press whenever the ball will miss it.
		var miss := aim_x - ball.x - v.x * 0.6
		return {"move": Vector2(-signf(miss), 0.0)} if is_finite(aim_x) and ball.z < 486.0 and absf(miss) > 1.0 else ahead
	match hands:
		"climb":
			return {"move": Vector2(-1.0, 0.0)} if ball.z < 540.0 else ahead
		"late climb":
			return {"move": Vector2(-1.0, 0.0)} if ball.z > 520.0 else ahead
		"inside":
			return {"move": Vector2(1.0, 0.0)} if ball.z > 505.0 and ball.x > 118.0 else ahead
		"brake":
			return {"move": Vector2(0.0, 1.0), "brake_held": true} if ball.z > 520.0 else ahead
		"follow":
			var at: Dictionary = hall.wall().locate(ball)
			if at.is_empty():
				return {"move": Vector2(-1.0, 0.0)} if ball.x > 120.0 and ball.z < 535.0 else ahead
			if not at.live:
				return ahead
			var span: Vector2 = hall.wall().fastest_span(at.along_m)
			var want: float = (span.x + span.y) * 0.5 - ball.y - 0.15 * v.y
			return {"move": Vector2(-signf(want), 0.0)} if absf(want) > 0.25 else ahead
	return ahead
