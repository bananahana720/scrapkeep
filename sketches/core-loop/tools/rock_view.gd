extends SceneTree

# Drawn companion to camera_rock_test.gd. Pass --rock-out=/absolute/path
# for stills, plus --rock-film at --fixed-fps 30 for the two 10 s tracks.
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
var game
var out := ""
var film := false
var failures := 0
var saved := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rock-out="):
			out = arg.trim_prefix("--rock-out=")
		elif arg == "--rock-film":
			film = true
	if DisplayServer.get_name() == "headless" or (out != "" and DirAccess.make_dir_recursive_absolute(out) != OK):
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	# Jumping straight from stage four to five skips the normal gate
	# warmup. Start the cloud worker ahead of the synchronous build.
	Highdraft.hook(game.ctx, false)
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	seed(16427)
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage in range(1, Parks.COUNT + 1):
		if stage != 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		var terrain = game.ctx.terrain
		var waited := 0
		while not (terrain.is_ready(stage) and terrain.rows_ready(stage)) and waited < 600:
			await process_frame
			waited += 1
		if waited == 600:
			printerr("Missing ground at stage ", stage)
			quit(2)
			return
		game.player.body().freeze = true
		var id: String = Parks.of(stage).map
		var ground = terrain.park_ground(stage)
		var sites := Sites.find(ground)
		if sites.is_empty():
			printerr("Missing cliff at ", id)
			quit(2)
			return
		for k in mini(3, sites.size()):
			var at: Vector3 = sites[k].at
			var wall: Vector3 = sites[k].wall
			game.player.reset_to(_place(at))
			game.camera.snap(-wall)
			for tick in 12:
				await process_frame
			await _sample(id, k)
		if film and id in ["park_flume", "park_pit"]:
			await _track(id)
		game.player.body().freeze = false
	print("rock_view: %d failures, %d samples" % [failures, saved])
	quit(1 if failures or saved != Parks.COUNT * 3 else 0)


func _place(at: Vector3) -> Vector3:
	at.y = game.ctx.terrain.floor_height(at.x, at.z) + Tuning.RADIUS
	return at


func _track(id: String) -> void:
	game.ctx.calm = false
	game.player.body().freeze = false
	var previous := Vector3.ZERO
	var peak := 0.0
	var worst := 0
	for tick in range(-20, 300):
		var u := maxf(tick / 299.0, 0.0)
		# Same Pit bench as the cable-run film, then the sloping eastern
		# Flume canyon. Only drive the ball and yaw, never the lens.
		var at := Vector3(147.0 + 2.0 * sin(u * PI), 0.0, lerpf(250.0, 362.0, u))
		var along := Vector3.BACK
		if id == "park_flume":
			var z := lerpf(230.0, 320.0, u)
			at = Vector3(329.0 + (z - 230.0) * 0.67, 0.0, z)
			along = Vector3(0.67, 0.0, 1.0).normalized()
		var look := along.rotated(Vector3.UP, -smoothstep(0.05, 0.95, u) * PI)
		if tick == -20:
			game.player.reset_to(_place(at), along * 11.2)
			game.camera.snap(look)
		game.camera.yaw = atan2(-look.x, -look.z)
		var right := along.cross(Vector3.UP)
		var error: float = (at - game.player.shown_position()).dot(right)
		var velocity: Vector3 = game.player.state.velocity
		var turn := clampf(error * 2.0 - velocity.dot(right), -1.0, 1.0)
		var drive := along * clampf(11.2 - velocity.dot(along), 0.0, 1.0) + right * turn
		var local: Vector3 = game.camera.yaw_basis().inverse() * drive
		game.player.source.hold.move = Vector2(local.x, -local.z).limit_length()
		await process_frame
		await RenderingServer.frame_post_draw
		if tick < 0:
			continue
		var n := tick + (300 if id == "park_flume" else 0)
		var eye: Vector3 = game.camera.cam.global_position
		var ball: Vector3 = game.player.shown_position()
		var offset := eye - ball
		if tick > 0 and offset.distance_to(previous) > peak:
			peak = offset.distance_to(previous)
			worst = n
		previous = offset
		if out != "":
			root.get_texture().get_image().save_jpg(out.path_join("%04d.jpg" % n), 0.93)
			print("TRACK ", n, " ", ball, " ", eye, " ", game.ctx.terrain.floor_height(eye.x, eye.z) - eye.y)
	print("PAN ", id, " peak=%.3f m frame=%d" % [peak, worst])
	# A one-frame jump of a ball radius is visible even at 30 Hz.
	if peak > Tuning.RADIUS:
		failures += 1
	game.player.source.hold.clear()
	game.ctx.calm = true


func _sample(id: String, index: int) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if out != "":
		frame.save_png(out.path_join("%s-%d.png" % [id, index]))
	var eye: Vector3 = game.camera.cam.global_position
	var depth: float = game.ctx.terrain.floor_height(eye.x, eye.z) - eye.y
	# Paired draw on the same tick. Brighten only the panorama and
	# count the lower pixels that change. This sees through distant haze.
	await process_frame
	var sky: Sky = game.ctx.terrain.environment.sky
	var material := sky.sky_material as ShaderMaterial if sky != null else null
	if material == null or material.get_shader_parameter("energy") == null:
		printerr("Missing graded sky in ", id)
		failures += 1
		return
	var energy = material.get_shader_parameter("energy")
	RenderingServer.force_draw(false, 0.0)
	var normal := root.get_texture().get_image()
	material.set_shader_parameter("energy", 16.0)
	RenderingServer.force_draw(false, 0.0)
	var bright := root.get_texture().get_image()
	material.set_shader_parameter("energy", energy)
	normal.resize(160, 90)
	bright.resize(160, 90)
	var sky_pixels := 0
	for y in range(54, 90):
		for x in 160:
			var c := bright.get_pixel(x, y) - normal.get_pixel(x, y)
			if maxf(c.r, maxf(c.g, c.b)) > 0.09:
				sky_pixels += 1
	var fraction := sky_pixels / (160.0 * 36.0)
	var bad := depth > 0.35 and fraction > 0.10
	print("SKY ", id, " ", index, " depth=%.2f lower=%.3f failed=%s" % [depth, fraction, bad])
	saved += 1
	if bad:
		failures += 1
