extends SceneTree

# Pictures of the Flume's first trough and its run of slabs, from the real game.
#   -- --out=<absolute dir>   four stills
#   -- --drive                for --write-movie: one drive from the weir to the yard, then a cut to the climb up the
#                             fallen last slab to the ledge
# Needs a rendered display.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const DominoFall := preload("res://src/world/domino_fall.gd")

const SIZE := Vector2i(1600, 900)
const STAGE := 2
const ENTRY_M := 6.0
const ENTRY_MPS := 14.0
const DRIVE_S := 36.0
const AFTER_FALL_S := 3.0
const CLIMB_S := 14.0
const LOOK_ASIDE := deg_to_rad(55.0)
const MID_FALL := deg_to_rad(40.0)
const CLIMB_FROM_M := 40.0
const CLIMB_AIM_M := 14.0
const CLIMB_MPS := 14.0
const LINED_UP_M := 9.0
const CRATES_AT := Vector3(-308.4, 72.0, -211.4)
const AHEAD_M := 14.0
const YARD_AT := Vector3(-258.0, 48.0, -290.0)


# Holds the stick toward a point, whichever way the camera looks.
class Steer extends Intent.Source:
	var player: Node3D
	var target := Vector3.ZERO

	func poll(out) -> void:
		out.clear()
		var way: Vector3 = target - player.shown_position()
		way.y = 0.0
		way = way.normalized()
		var basis: Basis = player.drive_basis
		out.move = Vector2(way.dot(basis.x), -way.dot(basis.z))


var _out := ""
var _drive := false
var _game


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--drive":
			_drive = true
	if (_out.is_empty() and not _drive) or DisplayServer.get_name() == "headless":
		printerr("flume_domino_capture: needs a rendered display and -- --out=<absolute dir> or -- --drive")
		quit(2)
		return
	root.size = SIZE
	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_main.call_deferred()


func _main() -> void:
	seed(280928)
	GraphicsPreset.apply("high")
	await _enter()
	if _drive:
		await _film()
	else:
		DirAccess.make_dir_recursive_absolute(_out)
		await _stills()
	quit(0)


func _enter() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 900:
		await process_frame
		if _game.ctx.terrain.is_ready(STAGE) and _game.flow.in_play() and i > 120:
			break
	if _game.world.domino_runs.is_empty():
		printerr("flume_domino_capture: this stage has no run of slabs")
		quit(1)


func _line() -> Variant:
	return (_game.ctx.root.get_node("FlumeChute")).trough.line


func _film() -> void:
	var line = _line()
	var run = _game.world.domino_runs[0]
	var at: Vector3 = line.at(ENTRY_M) + Vector3.UP * 1.05
	var steer := Steer.new()
	steer.player = _game.player
	steer.target = line.at(ENTRY_M + AHEAD_M)
	_game.player.reset_to(at, line.tangent(ENTRY_M) * ENTRY_MPS)
	_game.player.source = steer
	_game.ctx.camera.snap(line.tangent(ENTRY_M))
	print("DRIVE_STARTS frame=%d" % Engine.get_process_frames())
	var time := 0.0
	var said := 0
	var all_down := 0.0
	while time < DRIVE_S and all_down < AFTER_FALL_S:
		await process_frame
		var step := root.get_process_delta_time()
		time += step
		if run.lying() == run.count():
			all_down += step
		var ball: Vector3 = _game.player.shown_position()
		var d: float = line.locate(ball).x
		steer.target = line.at(d + AHEAD_M) if d < line.total - AHEAD_M else YARD_AT
		var way: Vector3 = steer.target - ball
		# While the row is going over the player turns to watch the one that is falling; the stick still follows the trough.
		if run.knocked() and run.lying() < run.count():
			way = _turned(way, run.transform_of(run.lying()) * Vector3(0.0, DominoFall.HEIGHT_M * 0.5, 0.0) - ball)
		_look(way, step)
		if int(time) > said:
			said = int(time)
			print("DRIVE t=%d d=%.0f at=(%.0f,%.0f,%.0f) v=%.1f slabs_down=%d" % [said, d, ball.x, ball.y, ball.z,
				_game.player.state.velocity.length(), run.lying()])
	await _climb(steer, run)


func _look(way: Vector3, step: float) -> void:
	_game.ctx.camera.yaw = lerp_angle(_game.ctx.camera.yaw, atan2(-way.x, -way.z), 1.0 - exp(-2.5 * step))


# `way` swung toward `seen`, no further than a player glances aside while rolling.
func _turned(way: Vector3, seen: Vector3) -> Vector3:
	var flat := Vector2(way.x, way.z)
	flat = flat.rotated(clampf(flat.angle_to(Vector2(seen.x, seen.z)), -LOOK_ASIDE, LOOK_ASIDE))
	return Vector3(flat.x, 0.0, flat.y)


# The cut: the ball rolls at the fallen last slab, up it, and into what stands on the ledge.
func _climb(steer: Steer, run: Node) -> void:
	while run.lying() < run.count():
		await process_frame
	var last: int = run.count() - 1
	var lies: Transform3D = run.transform_of(last)
	var axis := Vector3(-lies.basis.z.x, 0.0, -lies.basis.z.z).normalized()
	var foot: Vector3 = run.fall.slabs[last].pivot
	var top: Vector3 = lies * Vector3(0.0, DominoFall.HEIGHT_M, DominoFall.THICK_M)
	var start := foot - axis * CLIMB_FROM_M
	start.y = _game.ctx.terrain.height(start.x, start.z) + 1.4
	steer.target = foot - axis * CLIMB_AIM_M
	_game.player.reset_to(start, axis * CLIMB_MPS)
	_game.ctx.camera.snap(axis)
	print("CLIMB_STARTS frame=%d" % Engine.get_process_frames())
	var lined_up := false
	var up := false
	var time := 0.0
	var said := 0
	while time < CLIMB_S:
		await process_frame
		var step := root.get_process_delta_time()
		time += step
		var ball: Vector3 = _game.player.shown_position()
		if not lined_up and Vector2(ball.x - steer.target.x, ball.z - steer.target.z).length() < LINED_UP_M:
			lined_up = true
		up = up or ball.y > top.y - 0.5
		steer.target = CRATES_AT if up else (top + axis * 8.0 if lined_up else foot - axis * CLIMB_AIM_M)
		_look(steer.target - ball, step)
		if int(time) > said:
			said = int(time)
			print("CLIMB t=%d at=(%.0f,%.0f,%.0f) v=%.1f up=%s" % [said, ball.x, ball.y, ball.z,
				_game.player.state.velocity.length(), up])


func _stills() -> void:
	var line = _line()
	var run = _game.world.domino_runs[0]
	_game.player.set_frozen(true)
	_game.player.body().global_position = Vector3(-700, 400, 700)
	_game.presentation.hide_ui()
	var cam := Camera3D.new()
	cam.near = 0.5
	cam.far = 2000.0
	_game.add_child(cam)
	cam.make_current()
	for terrain in root.find_children("*", "Terrain3D", true, false):
		terrain.set_camera(cam)
	# The row, from over the head gate.
	await _shot(cam, "1_row_from_head_gate", line.at(45.0) + Vector3.UP * 13.0, run.fall.slabs[3].pivot + Vector3.UP * 20.0, 55.0)
	var wedge: Vector3 = run.wedge_at()
	var near: float = line.locate(wedge).x - 20.0
	await _shot(cam, "2_wedge_from_20m", line.at(near) + line.side(near) * -2.0 + Vector3.UP * 3.0, wedge + Vector3.UP * 3.0, 65.0)
	run.knock(20.0)
	# Aimed first, taken when the fourth slab is halfway over.
	var ride: float = line.locate(wedge).x + 45.0
	var from: Vector3 = line.at(ride) + Vector3.UP * 9.0
	var toward: Vector3 = run.fall.slabs[4].pivot + Vector3.UP * 22.0
	cam.fov = 65.0
	cam.global_position = from
	cam.look_at(toward)
	while run.angle_of(3) < MID_FALL:
		await process_frame
	await _shot(cam, "3_the_fall", from, toward, 65.0, 2)
	while run.lying() < run.count():
		await process_frame
	var last: Vector3 = run.fall.slabs[run.count() - 1].pivot
	var ledge := Vector3(-308.5, 76.0, -205.6)
	var eye: Vector3 = ledge.lerp(last, 1.2) + Vector3(20.0, 0.0, 0.0)
	eye.y = ledge.y + 14.0
	await _shot(cam, "4_last_slab_and_window", eye, ledge.lerp(last, 0.35), 60.0)


func _shot(cam: Camera3D, id: String, eye: Vector3, at: Vector3, fov: float, frames := 30) -> void:
	cam.fov = fov
	cam.global_position = eye
	cam.look_at(at)
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(id + ".png"))
	print("SHOT %s eye=%s at=%s" % [id, eye, at])
