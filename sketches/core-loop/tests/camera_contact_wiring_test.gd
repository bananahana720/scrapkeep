# smoke: fixed-fps=90 (one physics tick a frame: a slow frame must not let the ball roll off before the camera settles)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# The chase camera lifts its arm near Brindle's ship only while that fight is on.
# Seen through the camera's arm angle in the real game: lifted when the ball is close to the body, level again once
# the arena is left or Brindle is beaten.

# The arm is raised more than this over the player's pitch when the contact lift is on (it reaches
# ChaseCamera.CONTACT_LIFT_MAX) and less when it is off. The ball falls out of the freed arena, and the camera's
# "falling" row tips the arm by 0.21 with no lift, so the line sits between that and the lift.
const LIFT_SEEN := 0.3
const SETTLE_FRAMES := 90
# PLANT --plant-lost-ship -> [W3 entering again lifts the arm again]

var _t := T.new("camera_contact_wiring_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _brindle()
	quit(_t.verdict())


func _settle(_game: Variant) -> void:
	for i in SETTLE_FRAMES:
		await physics_frame
		await process_frame


# The ship sails round its bowl. The ball keeps beside it for as long as the arm takes to settle.
func _settle_beside(game) -> void:
	for i in SETTLE_FRAMES:
		Harness.put_ball(game, game.boss.ship.global_position + Vector3(0.0, 2.0, 6.0))
		await physics_frame
		await process_frame


# How far the arm is raised over the player's own pitch.
func _raised(game) -> float:
	var cam = game.ctx.camera
	return cam.pitch - cam.arm.rotation.x


func _brindle() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	# The ball brakes all the time. Rolling away from the ship it would reach the lift's edge on some runs.
	game.player.source.hold = {"brake_held": true}
	Harness.start_run(game)
	Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var boss = game.boss
	game.ctx.calm = true
	game.ctx.camera.snap(Vector3.FORWARD)
	await _settle_beside(game)
	_t.check("W1 in Brindle's arena the arm lifts when the ball is near the ship", _raised(game) > LIFT_SEEN, "raised %.3f rad" % _raised(game))
	boss.exit_arena()
	await _settle(game)
	_t.check("W2 leaving the arena puts the arm back", _raised(game) < LIFT_SEEN, "raised %.3f rad" % _raised(game))
	Harness.enter(game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	if T.plant_active("--plant-lost-ship"):
		game.ctx.camera.clear_contact_subject(boss.ship)
	game.ctx.camera.snap(Vector3.FORWARD)
	await _settle_beside(game)
	_t.check("W3 entering again lifts the arm again", _raised(game) > LIFT_SEEN, "raised %.3f rad" % _raised(game))
	Harness.defeat(game)
	await _settle(game)
	_t.check("W4 beating Brindle puts the arm back", _raised(game) < LIFT_SEEN, "raised %.3f rad" % _raised(game))
	game.free()
