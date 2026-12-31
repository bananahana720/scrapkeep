extends SceneTree
# smoke: timeout=360s (215-218 s alone on the w29 and w31 gate boxes, 278-280 s on w30's, where 240 s killed it)

# Forced-contact probe for the dam's eye_fin_east foot (red team on cf07ff61, random seed 2867 runner_gunner on the park
# table: the bot sat at (98, 103, 137) on "roll to spillway sheet" from 76 s to the 240 s stall cap; #456 met the same
# point at (100, 103, 137)). A per-tick contact read there found only the ground heightfield: a floor at 102.1 m and the
# fin's south face rising from z 138, uniform along x. So the stall was the bot's wall steering (bot_driver.gd
# _around_walls, now holding its side), and this test proves a player's ball there is not wedged.
#
# The real Game on the park table (stage 1, park_dam, calm, no Warden), the real ball and its scripted stick, set in the
# camera's frame each tick as a person's keys are. Each shot resets the ball at REST, just off the face, and holds one
# stick heading for SHOT_S:
#   square   due north, square into the face: the control. The ball meets the face and stays at its foot, so the probe
#            really is at the wall.
#   goal     straight at the gap under the Eye, 30 degrees off square: a player holding toward the way through slides
#            west along the foot to it.
#   east     the goal turned 1.5 rad toward +x, the bot's held east side: rolls along the foot into the corner where the
#            canal's west bank meets the fin.
#   corner   from where east stopped, back along the foot toward the Eye's mouth: the corner holds no wedge.
#   west     the goal turned 1.5 rad toward -x, toward the Eye's mouth.
#   back     straight away from the face.
# Gate: every shot but square and east leaves its start by at least LEAVE_M (planar), square touches the face (its centre
# reaches FACE_Z less one radius and CONTACT_SLACK_M) without passing it (z under FACE_Z), and east reaches the corner
# on its way (its centre at its farthest within a radius and half a 2 m ground cell of BANK_X, as the bank's face starts mid cell).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# Clear of the loose stones that lie on the foot round x 38.
const REST := Vector3(50.0, 103.2, 136.6)
const GOAL := Vector3(0.0, 103.0, 205.0)
const FACE_Z := 138.0
const BANK_X := 59.0
const SHOT_S := 4.0
const LEAVE_M := 20.0
const CONTACT_SLACK_M := 0.1

var t := T.new("park_dam_fin_foot_probe_test")
var game
var source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	t.eq("real Game plays the dam on the park table", game.ctx.terrain.map().title, "park_dam")
	var land: Object = game.ctx.terrain
	var floor_y: float = land.call("height", REST.x, REST.z)
	var _starts := t.check("the ball starts on the ground, not in it", REST.y - floor_y >= Tuning.RADIUS - 0.05 and REST.y - floor_y < Tuning.RADIUS + 0.5, "%.2f m over it" % (REST.y - floor_y))
	var to_goal := Vector3(GOAL.x - REST.x, 0.0, GOAL.z - REST.z).normalized()
	var shots := {
		"square": Vector3(0.0, 0.0, 1.0),
		"goal": to_goal,
		"east": to_goal.rotated(Vector3.UP, 1.5),
		"west": to_goal.rotated(Vector3.UP, -1.5),
		"back": -to_goal,
	}
	var out := {}
	shots["corner"] = to_goal.rotated(Vector3.UP, -1.5)
	for name: String in shots:
		out[name] = await _shot(shots[name], out["east"]["corner"] if name == "corner" else _on_ground(REST))
		print("  %s: end=%s moved=%.1f m max_z=%.2f" % [name, out[name]["end"], out[name]["moved"], out[name]["max_z"]])
	t.check("square: the ball meets the fin face", out["square"]["max_z"] >= FACE_Z - Tuning.RADIUS - CONTACT_SLACK_M,
			"max z %.2f" % out["square"]["max_z"])
	t.check("square: the ball stays south of the face", out["square"]["max_z"] < FACE_Z, "max z %.2f" % out["square"]["max_z"])
	t.check("square: the face holds it (control)", out["square"]["moved"] < LEAVE_M, "moved %.1f m" % out["square"]["moved"])
	var _corner := t.check("east: the ball reaches the corner the bank makes with the fin", absf(out["east"]["max_x"] - BANK_X) < Tuning.RADIUS + 1.0,
			"max x %.2f, end %s" % [out["east"]["max_x"], out["east"]["end"]])
	for name in ["goal", "west", "back", "corner"]:
		t.check("%s: rolls out of the foot" % name, out[name]["moved"] >= LEAVE_M, "moved %.1f m in %.0f s" % [out[name]["moved"], SHOT_S])
	game.free()
	quit(t.verdict())


# On top of what is solid there: the rock's foot has grown over the baked ground.
func _on_ground(at: Vector3) -> Vector3:
	var player: PlayerBall = game.player
	var own: CollisionObject3D = player.body()
	var space := own.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5.0, at + Vector3.DOWN * 5.0, 0xFFFFFFFF, [own.get_rid()])
	return space.intersect_ray(ray)["position"] + Vector3.UP * (Tuning.RADIUS + 0.1)


func _shot(want: Vector3, from: Vector3) -> Dictionary:
	var player = game.player
	var roller: Node = player
	player.reset_to(from)
	source.hold = {}
	await physics_frame
	var max_z := -INF
	var max_x := -INF
	var corner := from
	for tick in int(SHOT_S * Engine.physics_ticks_per_second):
		var yaw: float = game.camera.yaw
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		source.hold = {"move": Vector2(want.dot(right), want.dot(forward)).normalized()}
		await physics_frame
		max_z = maxf(max_z, player.ball_position().z)
		var at: Vector3 = roller.call("ball_position")
		if at.x > max_x:
			max_x = at.x
			corner = at
	source.hold = {}
	var end: Vector3 = player.ball_position()
	return {"end": end, "moved": Vector2(end.x - from.x, end.z - from.z).length(), "max_z": max_z, "max_x": max_x, "corner": corner}
