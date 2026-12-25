# smoke: solo fixed-fps=60 timeout=300s
extends SceneTree

# In the corners beside the gates of the Dam's Warden and right under their frame the lens never sits on the ball, whichever
# way the player looks.
# PLANT --plant-short-arm -> [90 Hz, left corner, looks 180, up: the lens keeps off the ball]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# The ball itself is 1 m round its middle. Nearer than this it fills the picture.
const OFF_M := 3.0
const SPOTS := [["left corner", -22.0, 606.0], ["left corner, at the gate", -22.0, 613.5], ["right corner", 22.0, 606.0],
	["right corner, at the gate", 22.0, 613.5], ["under the frame", 0.0, 613.5]]
const TILTS := [["level", 0.0], ["up", 18.0], ["down", -15.0]]

var t := T.new("camera_dam_gate_test")
var game
var eye := Eye.new()


class Eye extends Node:
	var game
	var near := INF
	var out := 0
	var at := ""
	var plant := false

	func _init() -> void:
		process_priority = 4096

	func clear() -> void:
		near = INF
		out = 0

	func _process(_delta: float) -> void:
		if game == null:
			return
		var cam: Camera3D = game.camera.cam
		var ball: Vector3 = game.player.shown_position()
		if plant:
			cam.global_position = ball.lerp(cam.global_position, 0.35)
		out += int(not cam.is_position_in_frustum(ball))
		if cam.global_position.distance_to(ball) < near:
			near = cam.global_position.distance_to(ball)
			at = "ball %s lens %s" % [ball.snappedf(0.1), cam.global_position.snappedf(0.1)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	eye.plant = T.plant_active("--plant-short-arm")
	root.add_child(eye)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		game = Game.new()
		game.test_mode = true
		game.table = "park"
		root.add_child(game)
		game.ctx.calm = true
		game.flow.force_warden = true
		game.player.source = Intent.Scripted.new()
		game.flow.press_start()
		game.flow.choose_class(0)
		game.run.set_max_hp(99999.0)
		for i in 9:
			await physics_frame
		game.ctx.spawner.strike(game.flow.warden, "ram", 1.0)
		eye.game = game
		for spot: Array in SPOTS:
			for tilt: Array in TILTS:
				for heading in range(0, 360, 45):
					await _stand(hz, spot, tilt, heading)
		eye.game = null
		game.free()
		await physics_frame
	eye.free()
	quit(t.verdict())


func _stand(hz: int, spot: Array, tilt: Array, heading: int) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(spot[1], spot[2], 1.05), Vector3.ZERO)
	game.camera.snap(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(heading)), deg_to_rad(tilt[1]))
	eye.clear()
	for tick in hz / 2:
		# The last lamp never comes on, so no water moves the ball.
		game.flow.warden.mount_driver.count.time = -2.0
		await physics_frame
	var label := "%d Hz, %s, looks %d, %s" % [hz, spot[0], heading, tilt[0]]
	t.check(label + ": the lens keeps off the ball", eye.near >= OFF_M, "%.2f m, %s" % [eye.near, eye.at])
	t.eq(label + ": the ball is in the picture", eye.out, 0)
