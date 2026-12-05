extends SceneTree
# smoke: timeout=360s (215-218 s alone on the w29 and w31 gate boxes, 278-280 s on w30's, where 240 s killed it)

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const REST := Vector3(98.0, 103.2, 136.6)
const GOAL := Vector3(5.0, 103.0, 566.0)
const FACE_Z := 138.0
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
	var to_goal := Vector3(GOAL.x - REST.x, 0.0, GOAL.z - REST.z).normalized()
	var shots := {
		"square": Vector3(0.0, 0.0, 1.0),
		"goal": to_goal,
		"east": to_goal.rotated(Vector3.UP, 1.5),
		"west": to_goal.rotated(Vector3.UP, -1.5),
		"back": -to_goal,
	}
	var out := {}
	for name: String in shots:
		out[name] = await _shot(shots[name])
		print("  %s: end=%s moved=%.1f m max_z=%.2f" % [name, out[name]["end"], out[name]["moved"], out[name]["max_z"]])
	t.check("square: the ball meets the fin face", out["square"]["max_z"] >= FACE_Z - Tuning.RADIUS - CONTACT_SLACK_M,
			"max z %.2f" % out["square"]["max_z"])
	t.check("square: the ball stays south of the face", out["square"]["max_z"] < FACE_Z, "max z %.2f" % out["square"]["max_z"])
	t.check("square: the face holds it (control)", out["square"]["moved"] < LEAVE_M, "moved %.1f m" % out["square"]["moved"])
	for name in ["goal", "east", "west", "back"]:
		t.check("%s: rolls out of the foot" % name, out[name]["moved"] >= LEAVE_M, "moved %.1f m in %.0f s" % [out[name]["moved"], SHOT_S])
	game.free()
	quit(t.verdict())


func _shot(want: Vector3) -> Dictionary:
	var player = game.player
	player.reset_to(REST)
	source.hold = {}
	await physics_frame
	var max_z := -INF
	for tick in int(SHOT_S * Engine.physics_ticks_per_second):
		var yaw: float = game.camera.yaw
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		source.hold = {"move": Vector2(want.dot(right), want.dot(forward)).normalized()}
		await physics_frame
		max_z = maxf(max_z, player.ball_position().z)
	source.hold = {}
	var end: Vector3 = player.ball_position()
	return {"end": end, "moved": Vector2(end.x - REST.x, end.z - REST.z).length(), "max_z": max_z}
