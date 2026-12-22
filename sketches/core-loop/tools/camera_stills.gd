extends SceneTree

# Stills and a short film of the chase camera in the running game: the Dam's foot and the first drop of the Pit's
# road, looking up, and a ball knocked back to a wall. Draws in a window: --stills-out=/absolute/path.
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const Game := preload("res://src/game.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const Intent := preload("res://src/movement/intent.gd")
# Name, place, speed, metres to roll in, degrees up.
const DAM := Vector2(0, 545)
const DROP := Vector2(0, -264)
const EDGE := Vector2(0, -272)
const SHOTS := {
	1: [["dam-still-00", DAM, 0.0, 0.0, 0.0], ["dam-still-17", DAM, 0.0, 0.0, 17.0], ["dam-still-45", DAM, 0.0, 0.0, 45.0], ["dam-still-80", DAM, 0.0, 0.0, 80.0],
		["dam-fast-00", DAM, 25.0, 30.0, 0.0], ["dam-fast-17", DAM, 25.0, 30.0, 17.0], ["dam-fast-45", DAM, 25.0, 30.0, 45.0], ["dam-fast-80", DAM, 25.0, 30.0, 80.0]],
	3: [["drop-still-00", EDGE, 0.0, 0.0, 0.0], ["drop-still-17", EDGE, 0.0, 0.0, 17.0], ["drop-slow-00", EDGE, 8.0, 12.0, 0.0], ["drop-slow-17", EDGE, 8.0, 12.0, 17.0],
		["drop-fast-00", DROP, 24.0, 30.0, 0.0], ["drop-fast-17", DROP, 24.0, 30.0, 17.0]],
}
var game
var out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stills-out="):
			out = arg.trim_prefix("--stills-out=")
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	Highdraft.hook(game.ctx, false)
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	seed(16427)
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage: int in SHOTS:
		if stage != 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		var terrain = game.ctx.terrain
		var waited := 0
		while not (terrain.is_ready(stage) and terrain.rows_ready(stage)) and waited < 900:
			await process_frame
			waited += 1
		for shot: Array in SHOTS[stage]:
			await _still(shot[0], shot[1], shot[2], shot[3], shot[4])
		if stage == 1:
			await _knocked()
			await _film()
	quit()


# A ball that rests at `at`, or rolls in from `run` metres before it at `speed`, taken as it passes.
func _still(name: String, at: Vector2, speed: float, run: float, degrees: float) -> void:
	var rolls := speed > 0.0
	var from := Vector3(at.x, game.ctx.terrain.floor_height(at.x, at.y - run) + 1.0, at.y - run)
	game.player.body().freeze = not rolls
	game.player.reset_to(from, Vector3.BACK * speed)
	game.camera.snap(Vector3.BACK, deg_to_rad(degrees))
	for tick in 240:
		if rolls:
			game.player.source.hold.move = Vector2(0, 1) if game.player.state.velocity.z < speed else Vector2.ZERO
		await process_frame
		if tick > 60 and not rolls or rolls and game.player.shown_position().z >= at.y:
			break
	await RenderingServer.frame_post_draw
	game.player.source.hold.clear()
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	_tell("STILL " + name)


# A ball knocked back towards a sheer wall, with the view away from it.
func _knocked() -> void:
	var site: Dictionary = Sites.find(game.ctx.terrain.park_ground(1))[0]
	var wall: Vector3 = site.wall
	var from: Vector3 = site.at - wall * 9.0
	from.y = game.ctx.terrain.floor_height(from.x, from.z) + 1.0
	game.player.body().freeze = false
	game.player.reset_to(from, wall * 10.0)
	game.camera.snap(-wall, 0.0)
	for tick in 76:
		await process_frame
		if tick % 15 == 0:
			await RenderingServer.frame_post_draw
			var name := "wall-back-%02d" % tick
			root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
			_tell("STILL " + name)


# Ten seconds at the Dam's foot: the view goes slowly up from 10 degrees down to 80 up, and back.
func _film() -> void:
	var at := Vector2(0, 545)
	game.player.body().freeze = true
	game.player.reset_to(Vector3(at.x, game.ctx.terrain.floor_height(at.x, at.y) + 1.0, at.y), Vector3.ZERO)
	game.camera.snap(Vector3.BACK, deg_to_rad(-10.0))
	DirAccess.make_dir_recursive_absolute(out.path_join("film"))
	for tick in 60:
		await process_frame
	for tick in 600:
		game.camera.pitch = deg_to_rad(-10.0 + 90.0 * (0.5 - 0.5 * cos(TAU * tick / 600.0)))
		await process_frame
		if tick % 2 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("film/%04d.jpg" % (tick / 2)), 0.88)
		if tick % 30 == 0:
			_tell("FILM %.1f s" % (tick / 60.0))


func _tell(label: String) -> void:
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	var eye := cam.global_position
	var frame := root.get_visible_rect()
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var seen := 0
	var clear := 0
	var drawn := 0
	var total := 0
	for ring: float in [0.0, 0.35, 0.65, 0.9]:
		for k in (1 if ring == 0.0 else 12):
			total += 1
			var side := (eye - ball).cross(Vector3.UP).normalized()
			var up := side.cross(eye - ball).normalized()
			var spot := ball + (side * cos(TAU * k / 12.0) + up * sin(TAU * k / 12.0)) * ring
			if cam.is_position_behind(spot) or not frame.has_point(cam.unproject_position(spot)):
				continue
			drawn += 1
			ray.from = eye
			ray.to = spot
			# The game does not draw rock from behind: a lens in the rock sees through it.
			ray.hit_back_faces = false
			if cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				seen += 1
			ray.hit_back_faces = true
			if cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				clear += 1
	print("%s up=%.0f speed=%.0f lens over ground=%.2f picture=%.0f ball in frame=%d%% player sees=%d%% nothing between=%d%%" % [label, rad_to_deg(game.camera.pitch),
		game.player.state.velocity.length(), eye.y - game.ctx.terrain.floor_height(eye.x, eye.z), cam.fov, drawn * 100 / total, seen * 100 / total, clear * 100 / total])
