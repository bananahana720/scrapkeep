extends SceneTree

# The chase camera looking north over the places where a ground border crosses the view.
# Draws with no window. On Linux put `gamescope --backend headless -W 1600 -H 900 --` in front and drop
# the flags up to --audio-driver. Set XDG_DATA_HOME (and on macOS HOME) to a folder under artifacts/local/.
# On macOS:
#   godot --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks \
#     --audio-driver Dummy --resolution 1600x900 --path sketches/core-loop \
#     --script res://tools/ground_seam_stills.gd -- --out=/absolute/path
# --measure also times a frame at each place.
# --top also draws each place from straight above, 60 m across, north up.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
# Name, stage, place.
const SPOTS := [
	["dam", 1, Vector2(0, 545)],
	["pit-175", 3, Vector2(0, -175)],
	["pit-090", 3, Vector2(0, -90)],
	["pit-005", 3, Vector2(0, -5)],
	["pit+080", 3, Vector2(0, 80)],
	["crown", 6, Vector2(0, -195)],
]
const PAIRS := 25
const BATCH := 20

var game
var out := ""
var measure := false
var top := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		measure = measure or arg == "--measure"
		top = top or arg == "--top"
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	StageLocks.active = false
	seed(16427)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	Highdraft.hook(game.ctx, false)
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var stage := 1
	for spot: Array in SPOTS:
		if spot[1] != stage:
			stage = spot[1]
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		var terrain = game.ctx.terrain
		for i in 900:
			await process_frame
			if terrain.is_ready(stage) and terrain.rows_ready(stage):
				break
		await _spot(spot[0], spot[2])
	quit()


func _spot(label: String, at: Vector2) -> void:
	game.player.body().freeze = true
	game.player.reset_to(Vector3(at.x, game.ctx.terrain.floor_height(at.x, at.y) + 1.0, at.y), Vector3.ZERO)
	game.camera.snap(Vector3.BACK)
	for i in 120:
		await process_frame
	await _save(label)
	if measure:
		_measure(label)
	if top:
		var chase := root.get_camera_3d()
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 60.0
		cam.far = 3000.0
		root.add_child(cam)
		var y: float = game.ctx.terrain.floor_height(at.x, at.y + 30.0)
		cam.look_at_from_position(Vector3(at.x, y + 200.0, at.y + 30.0), Vector3(at.x, y, at.y + 30.0), Vector3.BACK)
		cam.make_current()
		for i in 30:
			await process_frame
		await _save(label + "-top")
		cam.queue_free()
		chase.make_current()


# Frame time with the frames drawn back to back at twice the resolution each way, so the pixels set the pace.
# A shader that declares seam_off is timed with it off and on in turns, in pairs.
func _measure(label: String) -> void:
	var material: Object = root.find_children("*", "Terrain3D", true, false)[0].material
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.scaling_3d_scale = 2.0
	var times := [[], []]
	var pairs: Array[float] = []
	for round in PAIRS:
		var pair := [0.0, 0.0]
		for k in 2:
			var off := (round + k) % 2
			material.set_shader_param("seam_off", float(off))
			for i in 4:
				RenderingServer.force_draw(false)
			var from := Time.get_ticks_usec()
			for i in BATCH:
				RenderingServer.force_draw(false)
			RenderingServer.force_sync()
			pair[off] = (Time.get_ticks_usec() - from) / 1000.0 / BATCH
			times[off].append(pair[off])
		pairs.append(pair[0] - pair[1])
	root.scaling_3d_scale = 1.0
	material.set_shader_param("seam_off", 0.0)
	pairs.sort()
	times[0].sort()
	times[1].sort()
	print("TIME %s on %.3f off %.3f ms, median pair difference %+.3f ms (quartiles %+.3f %+.3f)" % [
			label, times[0][PAIRS / 2], times[1][PAIRS / 2], pairs[PAIRS / 2], pairs[PAIRS / 4], pairs[PAIRS * 3 / 4]])


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	print("STILL " + label)
