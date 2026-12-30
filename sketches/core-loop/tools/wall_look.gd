extends SceneTree
## The outside of a tube that stands free, seen by a player who leans on it. Every picture is taken twice of one frozen
## moment: with the outside drawn (`cured`) and without it (`before`). For looking; never to be joined.
##   -- --out=<absolute folder> [--cloud]

const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const Lens := preload("res://src/movement/chase_camera.gd")
const Intent := preload("res://src/movement/intent.gd")
const START := Vector3(66.0, -98.9, 321.0)
const TUBE := "ring_tube_2"
# When (s), from where: "back" is the player's own lens, the others stand beside the ball.
const SHOTS: Array[Array] = [[0.3, "back"], [1.2, "back"], [4.0, "back"], [4.0, "front"], [4.0, "side"], [5.8, "back"], [7.0, "back"]]
const STANDS: Dictionary[String, Vector3] = {"front": Vector3(14.0, 7.0, -14.0), "side": Vector3(6.0, 6.0, 20.0)}

var _out := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	@warning_ignore("return_value_discarded")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var small := OS.get_cmdline_user_args().has("--cloud")
	if small:
		RenderingServer.render_loop_enabled = false
	var game: Game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	var player: Ball = game.player
	var flow: Flow = game.flow
	var lens: Lens = game.camera
	var source := Intent.Scripted.new()
	player.source = source
	game.ctx.calm = true
	flow.press_start()
	flow.choose_class(2)
	flow.enter_stage(4, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	flow.unseal()
	for i in 270:
		await physics_frame
	var tube: Node = root.find_child(TUBE, true, false)
	var outside: MeshInstance3D = tube.find_child("Outside", true, false)
	print("LOOK outside %s" % outside)
	player.reset_to(START, Vector3.LEFT * 14.0)
	lens.snap(Vector3.LEFT)
	var hz := Engine.physics_ticks_per_second
	var next := 0
	for i in hz * 8:
		var way: Vector3 = player.drive_basis.inverse() * (Vector3.LEFT if i < hz * 5 else Vector3.ZERO)
		source.hold = {"move": Vector2(way.x, -way.z).limit_length(1.0)}
		await physics_frame
		while next < SHOTS.size() and i >= int(float(SHOTS[next][0]) * hz):
			await _shoot(next, player, lens, outside, small)
			next += 1
		if next == SHOTS.size():
			break
	print("LOOK DONE %d of %d" % [next, SHOTS.size()])
	game.free()
	quit()


func _shoot(n: int, player: Ball, lens: Lens, outside: MeshInstance3D, small: bool) -> void:
	paused = true
	var ball: Vector3 = player.shown_position()
	var from: String = SHOTS[n][1]
	var cam: Camera3D = lens.cam
	if STANDS.has(from):
		cam = Camera3D.new()
		root.add_child(cam)
		cam.fov = 60.0
		cam.far = lens.cam.far
		cam.global_position = ball + STANDS[from]
		cam.look_at(ball)
		cam.make_current()
	for ground: Terrain3D in root.find_children("*", "Terrain3D", true, false):
		ground.process_mode = Node.PROCESS_MODE_ALWAYS
		ground.set_camera(cam)
		ground.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	for kind: String in ["cured", "before"]:
		outside.visible = kind == "cured"
		RenderingServer.render_loop_enabled = true
		for k in 12 if not small else 3:
			await process_frame
		await RenderingServer.frame_post_draw
		@warning_ignore("return_value_discarded")
		root.get_texture().get_image().save_png("%s/wall_%d_%s_%s.png" % [_out, n, from, kind])
		if small:
			RenderingServer.render_loop_enabled = false
	outside.visible = true
	print("LOOK %d %s, ball %s" % [n, from, ball.snapped(Vector3.ONE * 0.1)])
	if cam != lens.cam:
		lens.cam.make_current()
		cam.queue_free()
	paused = false
