extends SceneTree
# A ball that comes in at 67 m/s and rolls on by itself, filmed in a real park: 3 s on flat ground in the Pit, or 3 s down
# a gentle slope at the Dam. It is there to see what the spin limit in project.godot does to a fast ball.
#   HOME=<empty absolute folder> SHOTS=<absolute folder that exists> godot --path sketches/core-loop --resolution 1280x720 \
#     --fixed-fps 60 --script res://tools/fast_ball_film.gd -- --table=park --ride=flat    (or --ride=slope)
# (Linux: XDG_DATA_HOME in place of HOME.) Pictures need a drawn game: offscreen, but not --headless. 180 frames are named
# <ride>_0000.jpg and on. For the ball as it was before, put a file override.cfg beside project.godot for that run, with
#   [physics]
#   jolt_physics_3d/limits/max_angular_velocity=47.1239
# and delete it afterwards. The last line tells how fast the ball was each half second.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

# Stage, where the ball starts and which way it rolls. Both ways are straight and free for 200 m.
const RIDES := {
	"flat": [3, Vector2(-80.0, 160.0), Vector3(1.0, 0.0, 0.0)],
	"slope": [1, Vector2(-138.0, -388.0), Vector3(0.0, 0.0, 1.0)],
}
const SPEED := 67.0
const FRAMES := 180
const SETTLE := 120

var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_environment("SHOTS")
	var ride := "flat"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ride="):
			ride = arg.trim_prefix("--ride=")
	var way: Vector3 = RIDES[ride][2]
	var from: Vector2 = RIDES[ride][1]
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 3:
		await physics_frame
	game.flow.enter_stage(RIDES[ride][0], Vector3.ZERO, false)
	var start: Vector3 = game.ctx.terrain.drop_point(from.x, from.y, 1.05)
	for i in SETTLE:
		await physics_frame
		game.player.reset_to(start, Vector3.ZERO)
		game.camera.snap(way)
	start = game.ctx.terrain.drop_point(from.x, from.y, 1.05)
	game.player.reset_to(start, way * SPEED)
	game.camera.snap(way)
	var speeds := []
	for k in FRAMES:
		await process_frame
		if folder != "":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%s_%04d.jpg" % [folder, ride, k], 0.92)
		if k % 30 == 29:
			speeds.append(snappedf(game.player.planar_velocity().length(), 0.1))
	var gone: Vector3 = game.player.ball_position() - start
	print("FILM %s limit %.0f speeds %s, %.0f m along, %.0f m aside" % [ride, ProjectSettings.get_setting("physics/jolt_physics_3d/limits/max_angular_velocity"), speeds, gone.dot(way), gone.cross(way).length()])
	quit()
