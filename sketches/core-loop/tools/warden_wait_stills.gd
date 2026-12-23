extends "res://tools/capture_rig.gd"

# What the player sees when a woken Warden waits over the ball and the ball has to roll out (world/warden_release.gd):
# the biggest Warden there is, with the ball at rest under it, by the game's own camera. The jobs that wake a Warden
# stand only in the test park so far, so that park takes the place of stages 2 to 6. A line for each Warden says how
# wide it is and how far down it reaches; the line of the picture says where the camera and the ball are.
#   godot --path sketches/core-loop --script res://tools/warden_wait_stills.gd -- --out=<dir>

const ParkMap := preload("res://src/world/park/park_map.gd")
const WardenRelease := preload("res://src/world/warden_release.gd")
const STAGES := [2, 3, 4, 5, 6]
const DOWN_S := 6.0
const ROLL := Vector3(48, 0, 0)


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	_set_viewport_1080p()
	_run.call_deferred()


func _run() -> void:
	if not await _boot_park():
		quit(1)
		return
	for stage in STAGES:
		game.ctx.terrain.maps[stage - 1] = ParkMap.new()
	var biggest := 0
	var most := 0.0
	for stage in STAGES:
		await _enter(stage)
		var warden: Node3D = game.flow.warden
		var box := _aabb(warden.get_node("HeroWarden"))
		var wide := maxf(box.size.x, box.size.z)
		print("WARDEN stage=%d %s wide=%.1f tall=%.1f reaches_down=%.1f reckoned=%.1f" % [stage, warden.family, wide, box.size.y,
			warden.global_position.y - box.position.y, warden.foot_drop()])
		if wide > most:
			most = wide
			biggest = stage
	await _enter(biggest)
	var pieces = game.ctx.destructibles
	pieces.hit_piece("job_drum_west", "slam", 9999.0, pieces.bounds_of("job_drum_west").get_center(), Vector3.FORWARD, 40.0)
	game.player.body().freeze = false
	game.player.reset_to(Vector3(-192, _gh(-192, 210) + 1.2, 210), ROLL)
	await _ticks(20)
	var work: Node3D
	for child in game.world.get_children():
		if child is WardenRelease and not child.is_queued_for_deletion():
			work = child
	var warden: Node3D = game.flow.warden
	var stand := Vector3(warden.home.x, _gh(warden.home.x, warden.home.z), warden.home.z)
	# As in a real park: the test park's own stand lies far below its ground.
	warden.home.y = stand.y + warden.half_height
	await _place(stand + Vector3.UP * 1.2, Vector3.FORWARD)
	await _ticks(int(DOWN_S * Engine.physics_ticks_per_second))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("warden_waits.png"))
	var eye: Vector3 = root.get_camera_3d().global_position
	var ball: Vector3 = game.player.shown_position()
	var box := _aabb(warden.get_node("HeroWarden"))
	print("WAITS stage=%d awake=%s mark=%.1f ball=%s eye=%s foot=%.1f top_of_ball=%.1f eye_in_its_box=%s ball_on_screen=%s" % [biggest, work.is_awake(), work.mark(),
		ball, eye, box.position.y, ball.y + 1.0, box.has_point(eye), root.get_camera_3d().unproject_position(ball)])
	quit(0)


func _enter(stage: int) -> void:
	game.ctx.calm = false
	game.flow.enter_stage(stage, Vector3.ZERO, true)
	game.ctx.calm = true
	await _ticks(30)
