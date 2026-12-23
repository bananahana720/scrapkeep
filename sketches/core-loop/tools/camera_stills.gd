extends SceneTree

# Stills and a short film of the chase camera in the running game: the Dam's foot and the first drop of the Pit's
# road, looking up, and a ball knocked back to a wall. Draws in a window: --stills-out=/absolute/path.
# One part alone: --only=edge (the rim of the drop, 17 degrees up), --only=seam (into a slope between ground and
# wall and back) or --only=fall (a minute of rolling in the Flume, the end of the long fall drawn).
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
# The pictures of the minute in the Flume that are drawn.
const FALL := Vector2i(740, 774)
var game
var only := ""
var out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stills-out="):
			out = arg.trim_prefix("--stills-out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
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
	match only:
		"edge":
			await _enter(3)
			for name: String in ["drop-still-17", "drop-slow-17"]:
				for shot: Array in SHOTS[3]:
					if shot[0] == name:
						await _still(shot[0], shot[1], shot[2], shot[3], shot[4])
		"seam":
			await _enter(1)
			await _seam()
		"fall":
			await _enter(2)
			await _fall()
	for stage: int in (SHOTS if only == "" else {}):
		await _enter(stage)
		for shot: Array in SHOTS[stage]:
			await _still(shot[0], shot[1], shot[2], shot[3], shot[4])
		if stage == 1:
			await _knocked()
			await _film()
	quit()


func _enter(stage: int) -> void:
	if stage != 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	var waited := 0
	while not (terrain.is_ready(stage) and terrain.rows_ready(stage)) and waited < 900:
		await process_frame
		waited += 1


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


# The slope of 53 to 62 degrees with the most level foot in the Dam. The ball rolls from 12 m off up to it and,
# thrown back, away again. The view looks away from the slope.
func _seam() -> void:
	var terrain = game.ctx.terrain
	var best := {}
	for zi in range(-190, 190):
		for xi in range(-190, 190):
			var x := xi * 4.0
			var z := zi * 4.0
			var here: float = terrain.floor_height(x, z)
			for k in 8:
				var wall := Vector3.BACK.rotated(Vector3.UP, TAU * k / 8.0)
				var up: float = terrain.floor_height(x + wall.x * 4.0, z + wall.z * 4.0) - here
				var mid: float = terrain.floor_height(x + wall.x * 2.0, z + wall.z * 2.0) - here
				if up < 5.3 or up > 7.5 or absf(mid - up * 0.5) > 0.35:
					continue
				var rough := 0.0
				for m in range(1, 15):
					rough = maxf(rough, absf(terrain.floor_height(x - wall.x * m, z - wall.z * m) - here))
				if best.is_empty() or rough < best.rough:
					best = {"at": Vector3(x, here, z), "wall": wall, "rough": rough, "steep": rad_to_deg(atan(up / 4.0))}
	print("SEAM %s" % best)
	for degrees: float in [0.0, 17.0]:
		var name := "seam-%02d" % int(degrees)
		DirAccess.make_dir_recursive_absolute(out.path_join(name))
		var from: Vector3 = best.at - best.wall * 12.0
		from.y = terrain.floor_height(from.x, from.z) + 1.0
		game.player.body().freeze = false
		game.player.reset_to(from, best.wall * 9.0)
		game.camera.snap(-best.wall, deg_to_rad(degrees))
		for tick in 150:
			game.player.source.hold.move = Vector2(0, -1) if tick < 75 else Vector2(0, 1)
			await process_frame
			if tick % 2 == 0:
				await _picture("%s/%04d" % [name, tick / 2])
		game.player.source.hold.clear()


# The ball rolls ahead on its own, the view turning after it. Past the end of a long fall it lands before a wall.
func _fall() -> void:
	DirAccess.make_dir_recursive_absolute(out.path_join("fall"))
	for tick in 60:
		await process_frame
	var still := 0
	var aside := 0.0
	for tick in FALL.y + 1:
		var speed: Vector3 = game.player.state.velocity
		var flat := Vector3(speed.x, 0.0, speed.z)
		still = still + 1 if flat.length() < 2.0 else 0
		if still > 45:
			aside = 1.6
			still = 0
		if aside > 0.0:
			aside -= 0.03
			game.camera.yaw += 0.03
		elif flat.length() > 4.0:
			game.camera.yaw = lerp_angle(game.camera.yaw, atan2(-flat.x, -flat.z), 0.04)
		game.camera.pitch = -0.2 + 0.15 * sin(tick / 240.0)
		game.player.source.hold.move = Vector2(0, 1)
		await process_frame
		if tick >= FALL.x:
			await _picture("fall/%04d" % tick)


func _picture(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.88)
	_tell("PICTURE " + name)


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
